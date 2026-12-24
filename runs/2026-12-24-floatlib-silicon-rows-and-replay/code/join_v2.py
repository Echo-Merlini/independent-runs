#!/usr/bin/env python3
"""Add a native column to RowDump rows, using lean-hardware-float's own hardware drivers.

Written by Echo-Merlini for an independent check (CC0-1.0).

usage: join.py sse|a64 DRIVER ROWS.tsv OUT.tsv SUMMARY.json

Input rows (RowDump.lean): fmt, hw, op, operands (hex, comma-separated), FloatLib bits, FloatLib
status, lean-hardware-float bits, lean-hardware-float flags, CallAgrees (0/1). Status and flags use
the MXCSR bit order: IE=1 DE=2 ZE=4 OE=8 UE=16 PE=32 (FloatLib has no DE).

Only rows this CPU can execute natively get a native column:
  sse  binary32/binary64, hw "x86 <mode>" for nearest, down, up, towardZero; nearestAway is a mode
       the SSE unit does not have, so those rows are counted as not executable.
  a64  binary16/binary32/binary64, hw "AArch64 <mode>"; binary16 needs FEAT_FP16 (the driver
       answers U no-fp16 otherwise, counted as not covered).
Each native call runs with every exception masked, flush-to-zero and denormals-are-zero off
(SSE) or FZ, FZ16, DN, AHP off (A64), and the sticky flags cleared before the instruction.

Output rows: the input row, then native bits, native flags (MXCSR order), control before, control
after (the MXCSR or FPSR the driver reports), and three verdicts:
  strict_lhf     native bits == lean-hardware-float bits and native flags == its flags
  strict_fl      native bits == FloatLib bits and native flags without DE == FloatLib status
  nan_payload_only  the bits differ, both are NaNs, and the flags agree (the case where FloatLib's
                 Agrees relation, which compares NaNs as a class, accepts and bit equality does not)
"""
import json
import subprocess
import sys

SSE_RC = {"nearest": 0, "down": 1, "up": 2, "towardZero": 3}
A64_RMODE = {"nearest": 0, "up": 1, "down": 2, "towardZero": 3}
SSE_OP = {"add": "add{}", "sub": "sub{}", "mul": "mul{}", "div": "div{}", "sqrt": "sqrt{}",
          "fma": "vfmadd213{}"}
A64_OP = {"add": "fadd_{}", "sub": "fsub_{}", "mul": "fmul_{}", "div": "fdiv_{}",
          "sqrt": "fsqrt_{}", "fma": "fmadd_{}"}
SSE_SUFFIX = {"binary32": "ss", "binary64": "sd"}
A64_SUFFIX = {"binary16": "h", "binary32": "s", "binary64": "d"}
WIDTH = {"binary16": (5, 10), "binary32": (8, 23), "binary64": (11, 52)}


def is_nan(fmt, bits):
    e, f = WIDTH[fmt]
    return (bits >> f) & ((1 << e) - 1) == (1 << e) - 1 and bits & ((1 << f) - 1) != 0


def fpsr_to_mxcsr_order(fpsr):
    # FPSR: IOC=1 DZC=2 OFC=4 UFC=8 IXC=16 IDC=128  ->  IE=1 ZE=4 OE=8 UE=16 PE=32 DE=2
    m = 0
    if fpsr & 1: m |= 1
    if fpsr & 2: m |= 4
    if fpsr & 4: m |= 8
    if fpsr & 8: m |= 16
    if fpsr & 16: m |= 32
    if fpsr & 128: m |= 2
    return m


def command(kind, fmt, hw, op, ops):
    arch, mode = hw.split(" ", 1)
    a = ops + ["0"] * (3 - len(ops))
    if kind == "sse":
        if arch != "x86" or fmt not in SSE_SUFFIX:
            return None, "other-arch-or-format"
        if mode not in SSE_RC:
            return None, "mode-not-in-hardware"
        mxcsr = 0x1F80 | (SSE_RC[mode] << 13)
        if op == "fma":
            # v2 (hypothesis under test): vfmadd213 (Intel a, b, c) computes b * a + c. In 2371217 (v1, x -> a)
            # the CPU returned y's NaN where lean-hardware-float's generic fma x * y + z returned x's, in 7,440
            # rows per format. v2 sends x -> b, y -> a; if the hypothesis holds, those rows match.
            return "%s %x %s %s %s" % (SSE_OP[op].format(SSE_SUFFIX[fmt]), mxcsr, a[1], a[0], a[2]), mxcsr
        return "%s %x %s %s %s" % (SSE_OP[op].format(SSE_SUFFIX[fmt]), mxcsr, a[0], a[1], a[2]), mxcsr
    if arch != "AArch64" or fmt not in A64_SUFFIX:
        return None, "other-arch-or-format"
    if mode not in A64_RMODE:
        return None, "mode-not-in-hardware"
    fpcr = A64_RMODE[mode] << 22
    # fmadd d0, d1, d2, d3 = c + a * b with a = Vn, b = Vm, c = Va
    return "%s %x %s %s %s" % (A64_OP[op].format(A64_SUFFIX[fmt]), fpcr, a[0], a[1], a[2]), fpcr


def main():
    kind, driver, rows_path, out_path, summary_path = sys.argv[1:6]
    width_mask = {"binary16": 0xFFFF, "binary32": 0xFFFFFFFF, "binary64": 0xFFFFFFFFFFFFFFFF}
    # Their drivers answer exactly one line per command but do not flush after each result (the x86
    # driver flushes only cpu/ops/errors), so run them in batch: all commands in, all replies out.
    plan = []          # (row fields, command, control) for the rows that run natively
    counts = {"rows": 0, "native": 0, "not_executable": {}, "not_covered": 0, "errors": 0,
              "strict_lhf": 0, "strict_fl": 0, "agrees_lean": 0, "nan_payload_only_lhf": 0,
              "nan_payload_only_fl": 0, "mismatch_lhf": 0, "mismatch_fl": 0}
    examples = {"mismatch_lhf": [], "mismatch_fl": [], "nan_payload_only_lhf": [],
                "nan_payload_only_fl": [], "error": []}
    with open(rows_path) as rows:
        for line in rows:
            f = line.rstrip("\n").split("\t")
            if len(f) != 9:
                counts["errors"] += 1
                continue
            counts["rows"] += 1
            counts["agrees_lean"] += f[8] == "1"
            cmd, ctl = command(kind, f[0], f[1], f[2], f[3].split(","))
            if cmd is None:
                counts["not_executable"][ctl] = counts["not_executable"].get(ctl, 0) + 1
                continue
            plan.append((f, cmd, ctl))
    stdin = "cpu\n" + "".join(c + "\n" for _, c, _ in plan)
    res = subprocess.run([driver], input=stdin, capture_output=True, text=True)
    replies = res.stdout.splitlines()
    err = res.stderr
    cpu = replies[0] if replies else ""
    replies = replies[1:]
    if len(replies) != len(plan):
        counts["errors"] += 1
        examples["error"].append(["reply count", "%d replies for %d commands, driver exit %d"
                                  % (len(replies), len(plan), res.returncode)])
    with open(out_path, "w") as out:
        for (f, cmd, ctl), rep in zip(plan, replies):
            fmt, hw, op, ops, fl_bits, fl_st, lhf_bits, lhf_fl, ag = f
            reply = rep.split()
            if not reply or reply[0] != "R":
                if reply and reply[0] == "U":
                    counts["not_covered"] += 1
                else:
                    counts["errors"] += 1
                    if len(examples["error"]) < 20:
                        examples["error"].append([cmd, rep])
                continue
            nbits = int(reply[1], 16) & width_mask[fmt]
            after = int(reply[2], 16)
            nflags = (after & 0x3F) if kind == "sse" else fpsr_to_mxcsr_order(after)
            counts["native"] += 1
            lb, lf = int(lhf_bits, 16), int(lhf_fl, 16)
            fb, fs = int(fl_bits, 16), int(fl_st, 16)
            s_lhf = nbits == lb and nflags == lf
            s_fl = nbits == fb and (nflags & ~2) == fs
            counts["strict_lhf"] += s_lhf
            counts["strict_fl"] += s_fl
            row = f + ["%x" % nbits, "%x" % nflags, "%x" % ctl, "%x" % after,
                       str(int(s_lhf)), str(int(s_fl))]
            for name, ok, bits, flags_ok in (("lhf", s_lhf, lb, nflags == lf),
                                             ("fl", s_fl, fb, (nflags & ~2) == fs)):
                if ok:
                    continue
                if flags_ok and is_nan(fmt, nbits) and is_nan(fmt, bits):
                    counts["nan_payload_only_" + name] += 1
                    if len(examples["nan_payload_only_" + name]) < 20:
                        examples["nan_payload_only_" + name].append(row)
                else:
                    counts["mismatch_" + name] += 1
                    if len(examples["mismatch_" + name]) < 20:
                        examples["mismatch_" + name].append(row)
            out.write("\t".join(row) + "\n")
    json.dump({"cpu": cpu, "driver_stderr": err[-4000:], "counts": counts, "examples": examples},
              open(summary_path, "w"), indent=1)
    print(json.dumps(counts))
    return 0 if counts["errors"] == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
