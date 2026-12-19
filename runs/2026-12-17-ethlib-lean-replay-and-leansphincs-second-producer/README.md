# EthLib proof replay and a second leanSPHINCS producer for ERC-8373 `lean_sphincs.v1` (2026-12-17)

Two runs at ethereum/EthLib `c4474ed422d83b6b735ef802ee43960abe1b788f`:

1. **Proof replay.** EthLib built from source, then Lean's independent checker re-accepting every module.
2. **Second producer.** EthLib's Python bindings regenerate every leanSPHINCS key, signature and verify result of the
   ERC-8373 `lean_sphincs.v1` vectors ([ethereum/ERCs#2379](https://github.com/ethereum/ERCs/pull/2379) at `827feb89`),
   compared byte for byte with the leanVM `lean_sphincs` producer (`92a97c91`).

Compute for this work was provided on Deucalion (CNCA/FCCN) under project 2026.00071.INOVIA.VERTICECRIATIVO, awarded by FCT through the BSC AI Factory.

## 1. Proof replay: 2,329 of 2,413 modules replayed, 0 failed, 0 over budget

Job `2357483`, x86_64 Linux (Rocky Linux 8.10), one 128-core node, toolchain and checkout copied to node memory first.

| Step | Result |
|---|---|
| Pin | HEAD `c4474ed4`, checkout clean before and after |
| Toolchain | Lean 4.35.0 (`eb6cafb7`), Lake 5.0.0; C compiler, linker path and archiver from the host's Clang 18.1.8 (Rocky 8 has glibc 2.28) |
| Build | `lake build --wfail`: **7,802 jobs, completed**, 6 min 38 s |
| Negative control | `leanchecker rejects the unchecked fixture theorem` (EthLib's own fixture) |
| Replay | EthLib's `scripts/replay.sh`, unchanged, 32 at a time, 300 s budget per module: **2,329 replayed, 0 failed, 0 over budget**, 10 min 21 s; peak 5.7 GB for one replay |
| Not replayed | 84 modules that declare nothing (imports and re-exports only), skipped by EthLib's own script |

Evidence: `evidence/replay-2357483/` (`replay.log` has one line per module with its time, `SHA256SUMS` covers the run folder).

**What a PASS means here:** the Lean kernel re-accepted every declaration built from that commit. It does not review what
the theorems state.

**Lessons, for anyone repeating this on an HPC cluster:** loading the built proof files from a network filesystem made one
module about 10× slower (31.7 s vs 3.1 s), and 32 at once all ran past the budget; copying to node-local memory fixed it.
On glibc 2.28, set the C compiler, `LIBRARY_PATH` and the archiver explicitly; the bundled clang needs a newer glibc.

## 2. Second leanSPHINCS producer: byte-identical on every output

EthLib's Python bindings (`ethlib.cryptography.sphincs`, built from the same Lean source) through `inputs/lsp_producer.py`,
Python 3.12 via uv 0.13.6, offline. The request files are the ones the leanVM producer ran.

| Request file | Output | SHA-256 (both producers) |
|---|---|---|
| `requests-stage-a.txt` (keys) | out-a1 | `c3e4a865ddce4aac443a9dbe74a3701089da4e3b5c04f3dccb3e90956af6ec71` |
| `requests-stage-b.txt` (signatures) | out-b1 | `a8d0840f3a6ca27688b6e92700cc5a675056dbf7715b8ab8557ff6e93882664f` |
| `requests-stage-b2.txt` (verify) | out-b2v | `4b5273ede9300356ff51e4cd2635370c1b2725b3780d7cb26eeed663ca6fd504` |
| `requests-stage-b3.txt` (verify) | out-b3 | `1c5d583952be5bc99e3e81307a8210c0e6d51fa280ceb9b081940f8b7f82cffc` |
| `requests-stage-b4.txt` (message-derivation mutants, 45 checks) | out-b4 | `6dedaf34a788340599e69b3e5242ac623b8abc751cc6ef6019421f9b48880273` |

- EthLib's own SPHINCS vector tests: **39 passed**, checkout clean after (`evidence/stage-c-2357480/`).
- Every producer run exited 0 with nothing on stderr.
- **Negative controls:** one expected result flipped in a copy of the request file must fail, and does:
  `line 5: role-A0-genesis-possession: result true differs from expected false` (stage C, job `2357480`) and
  `line 5: mut-msg-as-64-character-hex-text-A0-genesis-possession: result false differs from expected true` (stage C2, job `2357991`).

On #2379 this made EthLib the second named verifier on all 95 recorded results and pinned the profile's §6 vectors digest
(`lean_sphincs.v1.vectors.json`, SHA-256 `1441e563de912671a1e666601bf803ff60e85f307bf4c57d2e1969fb1a1bc4b7`).

## Files

- `inputs/`: the five request files and `lsp_producer.py`.
- `jobs/`: the Slurm scripts (`prep.sbatch`, `replay-local.sbatch`, `prep-login.sh`, `stagec.sbatch`, `stagec2.sbatch`).
- `evidence/`: the three run folders as written by the jobs.
- `SHA256SUMS`: every file here.

The full runs, including the build trees and the pinned toolchain, are archived with checksums taken on both ends of
the copy. The EthLib build tree is public, with an aarch64 build of the same commit:
[huggingface.co/datasets/Vertice-Criativo/lean-proof-replays](https://huggingface.co/datasets/Vertice-Criativo/lean-proof-replays).

## Independent replay of #2379 at `827feb89`

Pavlo (pipavlo82) replayed the checker and the mutation check independently: 26/26 cases, 5/5 controls, 16/17 mutants
killed on a verdict and one reason-only, all five oracle-binding negatives, the §6 digest, and both verifier revisions
on all 95 recorded results. He derived the 19 baseline requests and the 45 message negatives himself and used the
recorded verifier results without rerunning the producers. His report:
[ethereum/ERCs#2379 (comment)](https://github.com/ethereum/ERCs/pull/2379#issuecomment-7853581105). His stated scope:
the checker, the mutation analysis and the recorded verification results; no fresh producer runs, no approval.

**His finding:** four mutants already killed on a verdict also ask for 43 leanSPHINCS results nobody recorded (40
distinct inputs). The kills do not depend on them, but the mutation report did not show them. Reproduced here with the
same numbers; the mutation check now reports them per mutant (#2379 at `683eb9ec`, a reporting-only change on top of `827feb89`).
