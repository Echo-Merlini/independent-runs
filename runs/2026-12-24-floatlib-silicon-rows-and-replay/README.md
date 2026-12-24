# FloatLib on x86_64 and aarch64: kernel replay, and the formal float model checked against real CPUs

Deucalion, 23–24 Dec 2026. lean-dojo/FloatLib `fdbbf094` (4.6.0) with its `third_party/HardwareFloat` adapter to Kim Morrison's lean-hardware-float `1863eea3`. CPUs: AMD EPYC 7742 (Zen 2) and Fujitsu A64FX.

## Limits first

- FloatLib's own `hardwareFloatCheck` compares FloatLib with lean-hardware-float's **model**: no CPU instruction runs in it (their README says so). The real-CPU column below is ours. It uses lean-hardware-float's **own** hardware drivers (`tests/hw`, `tests/hw/a64`), not code of ours.
- Native rows cover the formats and modes the CPU has: binary32/binary64 on SSE (round-to-nearest-even, up, down, toward zero), and binary16/32/64 on A64. Not covered:
  - x86 ties-away rows (SSE has no such mode), counted as not executable;
  - bfloat16 and binary128 (no native arithmetic on either CPU);
  - x87, because lean-hardware-float's x87 driver has no arithmetic stubs.
- The rows and build trees are archived (Hugging Face `Vertice-Criativo/lean-proof-replays` and our NAS, with hashes). This folder has the code, the per-format summaries and the step logs.

## Results

**Kernel replay (x86_64, job 2369368).** recompute-kit's replay: 1,966 of 1,966 modules, negative control rejected. FloatLib's `tests/verify.sh`, with both opt-ins:
- their kernel replay: 1,966 modules, 69,303 constants;
- their checks pass;
- their opt-in exhaustive test `tests/FloatLibTests/Exhaustive/ZetaThrough.lean` fails on Lean 4.37: `decide` does not reduce at lines 48 and 55, so `zeta_checked_e4m3` depends on `sorryAx`. Their CI does not run that test.

**`hardwareFloatCheck`** (model against model): 0 failed in all seven formats on both CPUs (x86 job 2368796, aarch64 job 2368824), the same case counts on both.

**Real CPU against the model.** Operands are exactly `hardwareFloatCheck`'s (all boundary words plus 2,000 random rounds, seed 1), produced by our `code/RowDump.lean`, whose helpers are copied unchanged from their file:

| CPU | format | native instructions | = lean-hardware-float model (bits + flags) | = FloatLib (bits + flags) | NaN payload only | flag differences |
|---|---|---|---|---|---|---|
| EPYC 7742 | binary32 | 1,095,064 | 1,095,064 | 1,081,024 | 13,912 | 128 |
| EPYC 7742 | binary64 | 1,095,064 | 1,095,064 | 1,081,084 | 13,852 | 128 |
| A64FX | binary16 | 1,095,064 | 1,095,064 | 1,085,972 | 8,164 | 928 |
| A64FX | binary32 | 1,095,064 | 1,095,064 | 1,085,932 | 8,028 | 1,104 |
| A64FX | binary64 | 1,095,064 | 1,095,064 | 1,085,944 | 8,016 | 1,104 |

Every row satisfies FloatLib's `CallAgrees`.

- **NaN payload.** FloatLib's NaN differs in payload from the CPU's (for example, 0/0 on SSE gives `0xFFC00000`, the x86 default NaN, and FloatLib gives `0x7FC00000`). Their `Agrees` relation compares NaNs as a class, so these pass it and fail strict bit equality.
- **Flag differences.** Two IEEE 754 implementation choices, both covered by name in `Agrees`:
  - `fma(0, ∞, quiet NaN)` raising invalid: FloatLib does, SSE doesn't;
  - tininess detected before rounding on A64: underflow is raised on results that round up to the smallest normal.

The x86 figures come from `code/join_v2.py`. Our first pass (`code/join.py`) sent the `fma` operands to `vfmadd213` in the wrong order, which showed 7,440 NaN-payload rows per format against the model; with the order fixed they match.

**lean-hardware-float's own tests on these CPUs:**
- **EPYC 7742:**
  - `scripts/hw-tests.sh ci` passed: 235,169,468 comparisons, 0 failures.
  - `x87-hw-tests.sh ci` passed.
- **A64FX:** their driver aborted at the first trapped-exception case. Every trapped FP exception arrives as `FPE_FLTUNK` (14), as `summaries/a64fx-trapprobe.txt` shows (from our `code/trapprobe.c`), and glibc 2.28 doesn't define that name. Their comparisons without traps: 1,520,932,426 checks, 0 failures.
  - Our fix, `code/fltunk-main.patch`, is [kim-em/lean-hardware-float#114](https://github.com/kim-em/lean-hardware-float/pull/114). With it, their full `a64-hw-tests.sh ci` on their `main` passes: 1,753,695,530 checks, 0 failures; the 4 trap cases are reported as not covered.

## Files

- `code/RowDump.lean`: one row per call and hardware mode. CC0, apart from the helpers copied from FloatLib, which are MIT, FloatLib Team.
- `code/join.py`, `code/join_v2.py`: they add the native column through their driver.
- `code/trapprobe.c`: the trap-cause probe.
- `code/fltunk-main.patch`: the fix.
- `summaries/*.json`: per-format counts and up to 20 example rows per class.
- `summaries/*steps.txt`: the step logs of the hardware jobs and the fix validation.

Thanks: FloatLib Team, Kim Morrison / Lean FRO (lean-hardware-float), and Pavlo (pipavlo82) for the NaN-payload control idea.

Compute for this work was provided on Deucalion (CNCA/FCCN) under project 2026.00071.INOVIA.VERTICECRIATIVO, awarded by FCT through the BSC AI Factory.

License: CC0-1.0 for our code and text.
