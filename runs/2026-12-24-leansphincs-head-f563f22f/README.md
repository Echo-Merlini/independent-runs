# leanSPHINCS at its latest HEAD, `f563f22f`: 1,623 of 1,623 modules re-checked (x86_64)

ethereum/lean-sphincs `f563f22f` (23 Dec 2026), `formal/`. That's 20 commits after `d06a1ad1`, which we re-checked on 17–18 Dec; #162 pruned 151 proof modules in between. Deucalion x86_64 (AMD EPYC 7742), Lean 4.36.0, Clang 18. The aarch64 run is in progress and will be added here.

## Limits first

- Only the build and the kernel re-check: the theorems' statements are not reviewed.
- `lake-manifest.json`, `lakefile.lean` and `lean-toolchain` are unchanged since `d06a1ad1`. `lakefile.toml` only adds the opt-in `Challenge` library (#71: headline statements with `sorry`, not a default target), which is not replayed.
- Logs and the full evidence are on Hugging Face (`Vertice-Criativo/lean-proof-replays`, `evidence/lean-sphincs-f563f22f-x86_64/`).

## Result

- Build from source: exit 0, 1,942 jobs, 10 min; all 13 dependencies at their manifest revisions.
- leanchecker (job 2370979): negative control rejected; **1,617 of 1,623** modules re-accepted, 0 rejected, 0 over a 900 s budget. On the other 6, leanchecker itself crashes (core dump). These are the same 6 parent modules as at `d06a1ad1`, the known leanchecker issue lean4#17082. The `replay.sh` copy used here counted those crashes as "failed to replay"; they are crashes of the checker, not verdicts of the kernel.
- leanVM's single-module `KernelReplay.lean` (job 2371048): negative control rejected; 3 children that leanchecker accepted are accepted again (positive controls); **all 6 parents accepted**.
- **1,623 of 1,623 re-accepted. Nothing to report upstream.**

## Files

- `x86-steps.txt`, `x86-env.txt`, `x86-leanchecker-crashed.txt`: the leanchecker run.
- `x86-kernelreplay-steps.txt`: the single-module replay of the 6.
- `lsph-head-prep-login.sh`, `lsph-head-x86.sbatch`, `lsph-head-krepl-x86.sbatch`: the scripts as they ran.

Compute for this work was provided on Deucalion (CNCA/FCCN) under project 2026.00071.INOVIA.VERTICECRIATIVO, awarded by FCT through the BSC AI Factory.

License: CC0-1.0 for our scripts and text.
