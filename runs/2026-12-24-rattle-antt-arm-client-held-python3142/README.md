# Rattle / AnTT on aarch64: `client` and `held`, and the Python 3.14.2 cause behind #1542

Two Deucalion jobs on Fujitsu A64FX (aarch64, 48 cores, 30 GB), 23–24 Dec 2026. Their checks, unchanged; our job scripts are in this folder.

## Limits first

- **Pins.** anthropics/rattle `3237c149`, grh-lean `72fead10`, Lean 4.35.0. Mathlib was built from source each time, not from Mathlib's public cache ([#385](https://github.com/anthropics/rattle/issues/385)).
- **Scope.** These are their `tools/run.sh` targets `client` and `held`, compared with our x86_64 runs of the same targets (WP1c/WP1d, 20 Dec) and with their published table. They are not a proof of GRH; this re-runs their checks.
- **Not republished here.** The logs, the translated trees and the build trees are kept on our archive, with hashes. This folder holds the step logs, the probe output and the scripts.

## Results

| Run | Python | `check.py` | Result | x86_64 / published |
|---|---|---|---|---|
| R2 `client` (job 2368782) | 3.12.3, `fork` | unmodified | **PASSED 57,964 of 57,964**, each kernel 1,086,413 items | the same (WP1d) |
| R1 `held` leg a (job 2368781) | **3.14.2**, `forkserver` | unmodified | **FAILED**: 4,830 self-imports in the translated tree, antt refuses | n/a |
| R1 `held` leg b | 3.14.2, `forkserver` | with [#1554](https://github.com/anthropics/rattle/pull/1554) | **PASSED 562,741 of 562,741**, each kernel 2,923,024 items, 0 self-imports | the same (WP1c), = their 562,741 |
| R1 `held` leg c | **3.14.11**, `forkserver` | unmodified | **PASSED 562,741 of 562,741**, 2,923,024 items, 0 self-imports | the same |

In every leg the roots file is 582,526 lines, with sha256 `0aad476f7afdd4c4…`. That's theirs, and our x86_64 runs give the same. grh-lean + Mathlib from source: 9,834 build jobs (R2), the same count as on x86_64. Mathlib for R1: 9,031 jobs.

## The cause, measured

`argv-probe.txt` shows what a multiprocessing worker sees in `sys.argv` while `__main__` is imported. The parent was started with `argv_probe.py --marker xyz`:

- 3.14.2 `forkserver`: `['/tmp/…/argv_probe.py']`. **The arguments are gone.**
- 3.14.11 `forkserver`: `['/tmp/…/argv_probe.py', '--marker', 'xyz']`. The arguments are kept.

(`spawn` shows the absolute path with the arguments on both versions. Only the path form differs, not the arguments.)

This matches CPython [gh-143706](https://docs.python.org/3.14/whatsnew/changelog.html#python-3-14-3-final): the regression came in 3.13.8 and 3.14.1 and was fixed in 3.14.3. It is the narrower cause in our [22 Dec correction](../../README.md#reports-filed-upstream-and-corrections). So #1542 needs Python 3.14.2 (or another version inside that window) with `forkserver`. Either #1554 or a Python outside the window fixes it.

## Files

- `r1-steps.txt`, `r2-steps.txt`: the jobs' step logs (timestamps, exits, counts, hashes).
- `argv-probe.txt`: the probe output above.
- `r1-held-python-arm.sbatch`, `r1-prep-login.sh`, `r2-client-arm.sbatch`: the scripts exactly as they ran. In `r2-client-arm.sbatch` the build-tree save tested the wrong folder. That doesn't touch the result; a separate rebuild (job 2370978) saves the tree.
- The `SHA256SUMS` of the run folders on Deucalion:
  - R1: `e3abd82a9265b2d0d45986afcd45b63ded176ffafd407a7a3beb0f1c80b30eb8`
  - R2: `9509a2e8da0ce436e8563e3ebe74915ba8b6bde5fdf83724aefcda2ea54f91e9`

Compute for this work was provided on Deucalion (CNCA/FCCN) under project 2026.00071.INOVIA.VERTICECRIATIVO, awarded by FCT through the BSC AI Factory.

License: CC0-1.0 (our scripts and text).
