# SPDX-License-Identifier: CC0-1.0
"""ERC-8373 lean_sphincs.v1, phase 2 stage C: the second producer.

The same requests and output as the Rust wrapper `erc8373-lsp-gen` (stages A-B3), with EthLib's own Python
bindings (`ethlib.cryptography.sphincs`: key_gen, sign, verify) instead of the leanVM crate. Its stdout must be
byte-identical to the Rust wrapper's for the same requests file. It holds no ERC logic.

Requests file, one request per line (blank lines and lines starting with # are ignored):
  count <n>                                   required, first request: the number of requests after it
  keygen <label> <seed>                       -> keygen <label> pk=<hex>
  keygen-expect <label> <seed> <pk>           as keygen, and fails unless pk equals <pk>
  sign <label> <seed> <msg>                   -> sign <label> sig_len=<n> sig=<hex> self_verify=true
  sign-expect <label> <seed> <msg> <sig>      as sign, and fails unless sig equals <sig>
  verify <label> <pk> <msg> <sig>             -> verify <label> result=true|false|wrong_length(<n>)
  verify-expect <label> <pk> <msg> <sig> <r>  as verify, and fails unless result equals <r>
seed, msg and pk are exactly 32 bytes; every value is lowercase hex without 0x.
Exit 1 on the first malformed line, count mismatch, expectation mismatch, or a signature that does not verify
under its own key. Exit 2 on usage errors.

    uv run --no-sync python -I lsp_producer.py requests.txt > out.txt 2> err.txt
"""
import re
import sys

from ethlib.cryptography import sphincs

SIG_LEN = 7740
HEX = re.compile(r"[0-9a-f]*")


def die(n, msg):
    sys.stdout.flush()
    print(f"line {n}: {msg}", file=sys.stderr)
    sys.exit(1)


def unhex(n, s):
    if len(s) % 2 != 0 or not HEX.fullmatch(s):
        die(n, f"not lowercase hex of even length: {s[:16]}...")
    return bytes.fromhex(s)


def fixed32(n, what, s):
    v = unhex(n, s)
    if len(v) != 32:
        die(n, f"{what} must be 32 bytes, got {len(v)}")
    return v


def verify_bytes(n, pk, msg, sig):
    # EthLib raises ValueError (or RuntimeError) for an input of the wrong length, instead of returning False.
    # Only a signature of the wrong length may take that path; any other exception stops the run.
    try:
        ok = sphincs.verify(pk, msg, sig)
    except (ValueError, RuntimeError) as e:
        if len(sig) != SIG_LEN:
            return f"wrong_length({len(sig)})"
        die(n, f"verify raised on a {len(sig)}-byte signature: {type(e).__name__}: {e}")
    if len(sig) != SIG_LEN:
        die(n, f"verify returned {ok!r} for a {len(sig)}-byte signature instead of refusing it")
    if ok is not True and ok is not False:
        die(n, f"verify returned {ok!r}, not a bool")
    return "true" if ok else "false"


def main():
    if len(sys.argv) != 2:
        print("usage: lsp_producer.py <requests.txt>", file=sys.stderr)
        sys.exit(2)
    path = sys.argv[1]
    try:
        raw = open(path, "rb").read()
    except OSError as e:
        print(f"{path}: {e}", file=sys.stderr)
        sys.exit(2)
    # Splitting text would hide a \r, so check the raw bytes first.
    if b"\r" in raw:
        print(f"{path}: carriage return found: copy the requests file with LF line endings", file=sys.stderr)
        sys.exit(1)
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        print(f"{path}: not UTF-8", file=sys.stderr)
        sys.exit(1)
    if sphincs.SIG_SIZE != SIG_LEN or sphincs.PUB_KEY_SIZE != 32 or sphincs.SEED_LEN != 32 or sphincs.MESSAGE_LEN != 32:
        print(f"unexpected EthLib sizes: sig {sphincs.SIG_SIZE}, pk {sphincs.PUB_KEY_SIZE}, seed {sphincs.SEED_LEN}, msg {sphincs.MESSAGE_LEN}", file=sys.stderr)
        sys.exit(1)

    expected = None
    done = 0
    for i, line in enumerate(text.split("\n")):
        n = i + 1
        t = line.strip()
        if not t or t.startswith("#"):
            continue
        f = t.split()
        if expected is None:
            if len(f) != 2 or f[0] != "count":
                die(n, "the first request must be: count <n>")
            if not f[1].isdigit():
                die(n, "count is not a number")
            expected = int(f[1])
            continue

        def want(k):
            if len(f) != k:
                die(n, f"{f[0]} needs {k} fields, got {len(f)}")

        if f[0] in ("keygen", "keygen-expect"):
            want(3 if f[0] == "keygen" else 4)
            pk = sphincs.key_gen(fixed32(n, "seed", f[2]))
            if f[0] == "keygen-expect" and pk.hex() != f[3]:
                die(n, f"{f[1]}: pk {pk.hex()} differs from expected {f[3]}")
            out = f"{f[0]} {f[1]} pk={pk.hex()}"
        elif f[0] in ("sign", "sign-expect"):
            want(4 if f[0] == "sign" else 5)
            seed = fixed32(n, "seed", f[2])
            msg = fixed32(n, "msg", f[3])
            sig = sphincs.sign(seed, msg)
            pk = sphincs.key_gen(seed)
            self_ok = verify_bytes(n, pk, msg, sig)
            if self_ok != "true":
                die(n, f"{f[1]}: own signature does not verify ({self_ok})")
            if f[0] == "sign-expect" and sig.hex() != f[4]:
                die(n, f"{f[1]}: signature differs from expected")
            out = f"{f[0]} {f[1]} sig_len={len(sig)} sig={sig.hex()} self_verify=true"
        elif f[0] in ("verify", "verify-expect"):
            want(5 if f[0] == "verify" else 6)
            pk = fixed32(n, "pk", f[2])
            msg = fixed32(n, "msg", f[3])
            sig = unhex(n, f[4])
            r = verify_bytes(n, pk, msg, sig)
            if f[0] == "verify-expect" and r != f[5]:
                die(n, f"{f[1]}: result {r} differs from expected {f[5]}")
            out = f"{f[0]} {f[1]} result={r}"
        else:
            die(n, f"unknown request: {f[0]}")
        sys.stdout.write(out + "\n")
        done += 1

    if expected is None:
        print("empty requests file", file=sys.stderr)
        sys.exit(1)
    if expected != done:
        print(f"count mismatch: file says {expected}, ran {done}", file=sys.stderr)
        sys.exit(1)
    sys.stdout.write(f"done {done}\n")


if __name__ == "__main__":
    main()
