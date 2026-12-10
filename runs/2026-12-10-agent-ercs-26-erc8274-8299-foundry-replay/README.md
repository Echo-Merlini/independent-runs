# Independent replay: ERC-8274 / ERC-8299 escrow composition, Foundry (2026-12-10)

Requested by ThoughtProof on [trustless-ai/agent-ercs#26](https://github.com/trustless-ai/agent-ercs/pull/26#issuecomment-7596792951) (escrow pre-execution composition profile, head `343efd6`). Reply with the results: [#26 comment](https://github.com/trustless-ai/agent-ercs/pull/26#issuecomment-7597737828).

## Input
- `ERC8274-ERC8299-Foundry-Abnahme.zip`, [attachment](https://github.com/user-attachments/files/36180064/ERC8274-ERC8299-Foundry-Abnahme.zip) on that comment. **SHA-256 `1098fed4670836129064a06a1f9ccb0481e58ae4c2d5fe1fe6afaaa762f10c7b`, matches.** Not redistributed here (it's the author's package); internal `SHA256SUMS` all OK.
- Toolchain: Forge **1.7.1** (`4072e48`; the author used 1.5.1), solc **0.8.25+commit.b61c2a91** static build, sha256 `c42aada7a52057ddbed93ec011235e256c564c440b68dbaac5ae482babbb3d6d` (matches binaries.soliditylang.org `list.json`).
- Linux x86_64 in Docker: `--network none --read-only --cap-drop ALL --security-opt no-new-privileges` (`run.sh`).

**Deviation:** the host kernel (Synology 4.4) has no user namespaces, so the runner's `unshare --user --map-root-user --net` fails ("Invalid argument"). `run-offline.sh` ran unchanged with `unshare-standin.sh` on PATH (drops the flags, execs the command after `--`). Network isolation came from the container: `evidence/environment.log` shows only `lo` and `sit0`, zero traffic, empty route table.

## Result: forge exit 0, 8/8 passed
| Case | sink.calls | Stored verdict | Release |
|---|---|---|---|
| ALLOW for A at A | 1 | ALLOW (rev 1) | success; second release `AlreadyConsumed()` (`0x6f47ab5f`) |
| DENY for A at A | 0 | DENY (rev 1) | refused `VerdictDenied()` (`0xe2d8f251`) |
| Unchanged A proof at B | 0 | none (EMPTY, rev 0; submission not accepted) | refused `NoRecord()` (`0x3a991375`); inner `REFUTED_WRONG_INSTANCE` (intended `eip155:1:0x6666…6666`, actual `0x7777…7777`), inner and outer valid 0 |
| Fresh ALLOW for B at B | 1 | ALLOW (rev 1) | success; second release `AlreadyConsumed()` |

Every logged value equals the author's `evidence/forge-test.log`, gas included. Fixtures unchanged before/after (`evidence/fixtures-*.log`).

## Sensitivity (our mutants, separate copies; `mutants/`)
- Instance check removed (`src/Inner.sol` L201) → `test_sameProofAtOtherInstance` FAILS, 7 pass.
- DENY ignored at release (`src/Compose.sol` L194) → `test_authenticDeny` FAILS, 7 pass.

Scope: this replays the author's tests and fixtures; it does not re-derive the vectors or review the profile text.
