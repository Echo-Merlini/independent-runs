# Two independent Lean kernels on Pavlo's ReceiptOS × CRRG example (Lean 4.30.0)

23 Dec 2026. Asked for in the trustless-ai WG: can both kernels of `bin/lean-kernel-crosscheck` check Pavlo Tvardovskyi's CRRG example, which proves a lower bound on a payment total while the exact total stays unresolved when coverage is incomplete, and does the tool work on Lean 4.30.0?

## Limits first

- This checks that the declarations Lean built are accepted by two kernels other than Lean's own. It says nothing about whether the statements capture the intended payment semantics, and nothing about the JS evaluator, adapters, signatures or real provider data (Pavlo's README lists what is outside his proof).
- nanoda reports a rejection as a panic in its type checker. It does not name the declaration; con-leche does.
- The axiom list covers every exported declaration (all five modules, CRRG core included), not only Pavlo's theorems.
- Pavlo's three `.fail` controls stop at elaboration, so they never reach a kernel; they are checked by his own replay, re-run below. The planted theorem is the kernel-level counterpart of his MissingPage control.
- One x86_64 run in Docker (ubuntu:24.04), not repeated on aarch64.

## Inputs (not republished here)

| What | Pin |
|---|---|
| Pavlo's bundle, as posted in the WG on 23 Dec 2026 | `ReceiptOS-CRRG-Lean-20261223.zip` sha256 `808cd36658cef565c6e86325dcece9b6b96e46d871c582b8907e0adf17dc5a05`; every file matched the bundle's own `SHA256SUMS` |
| CRRG core inside it | [Barnadrot/CRRG `4ac31a72`](https://github.com/Barnadrot/CRRG/tree/4ac31a720290f807eb6624a116d2cdca405af788/crrg-core/CRRGCore) (MIT), `Basic.lean` and `Guarded.lean` |
| Lean | 4.30.0, commit `d024af09`, the bundle's own `lean-toolchain` |
| Cross-check tool | [trustless-ai/recompute-kit#115](https://github.com/trustless-ai/recompute-kit/pull/115) at `75572be` |
| Kernels | from the Lean 4.35.0 release (x64 archive sha256 `7289597a…268f6d`): nanoda_bin `cbf13950…`, con-leche `23a32522…` (full digests in `*/identity.txt`) |

The bundle is Pavlo's and the CRRG files are Barna's; get them from their authors. What we added is in this folder: `lakefile.lean` (one Lake library over the five modules), `Planted.lean`, and `run.sh`, the exact container script.

## Results

Selftest of the tool on Lean 4.30.0: 6 of 6 (`selftest-lean-4.30.0.log`). The exporter compiles, and every control behaves as on 4.34.1 and 4.36.0.

| Run | nanoda | con-leche | Exit |
|---|---|---|---|
| [`as-published/`](as-published): `CRRGCore.Basic`, `CRRGCore.Guarded`, `ReceiptBounds`, `Fixtures`, `Cases` | accepted, **verified-good** | accepted, **verified-good** | 0 |
| [`planted/`](planted): the same plus `Planted.lean`, a theorem added with Lean's kernel check skipped that claims `report stripe_ab_partial = (1200, some 1200)` (an exact total on the incomplete A/B case), "proved" by the partial-case proof | rejected (panic, exit 101), **verified-bad** | rejected, **verified-bad**: type mismatch in `planted_exact_on_partial` | 1 |

Before the project, each kernel rejected the planted fault and accepted the correct control in both runs; otherwise its verdict would be UNVERIFIABLE. Axioms over the whole export: `propext`, `Quot.sound`.

So the lower bound and the unresolved exact total on incomplete coverage hold under two independent kernels, and an exact claim on incomplete coverage is refused even when Lean's own kernel check is skipped.

## Pavlo's own replay, re-run

[`bundle-replay/`](bundle-replay): the bundle's `replay.py`, unchanged, in ubuntu:24.04 with Python 3.12.3, Node 22.15.0 (official linux-x64 archive, sha256 checked against nodejs.org's SHASUMS256.txt) and Lean 4.30.0. It checks the bundle and upstream pins, regenerates `Cases.lean` from the JS fixtures and compares the bytes, compiles each module, checks every axiom report, and requires the expected error from each of the three `.fail` controls.

Result: `PASS | 12 projected outputs | 6 restores | 3 rejected controls`. The log matches Pavlo's recorded Windows log line for line (including the `Cases.lean` sha256 `7c87611a…2cd1` and every axiom report), apart from the platform and Python's patch version (his 3.12.10).

One environment note: the first run stopped at `lean --version`, because elan installs Lean on first use and writes that to stderr, which `replay.py` treats as a failure. Lean was installed first and `LEAN_BIN` set, as the bundle's README suggests.

## Re-run

Put the extracted bundle at `src/ReceiptOS-CRRG`, the recompute-kit checkout at `kit`, the unpacked Lean 4.35.0 release at `rel`, then:

```
docker run --rm -v $PWD/kit:/kit:ro -v $PWD/src:/src:ro -v $PWD/run.sh:/run.sh:ro -v $PWD/res:/res \
  -v $PWD/rel:/rel:ro -e XK_RELEASE=/rel ubuntu:24.04 bash /run.sh
```

Strip macOS `._*` sidecar files from the copied bundle first: the tool at `75572be` takes them for modules (fix to follow in #115).

## Files

`SHA256SUMS` covers everything in this folder.

License: CC0-1.0 for what is ours here.
