# eip7702-rescue against the real sweeper: a stale rescue must revert, not succeed and save nothing (2026-12-17)

Review of trustless-ai/eip7702-rescue PR #1 by @zexoverz: the CASE.md sweeper
(`0x3ae1f70cf6da80955936f5599d103fcf62162d10`) has a permissive fallback, so a stale rescue sent to the EOA does
not revert. It lands with status 1 and moves nothing, and a relay that only drops reverting transactions includes it.
The 10 Dec run (`runs/2026-12-10-eip7702-rescue-private-route`, R3) missed this because its stand-in sweeper
reverts on every call. This run uses the real sweeper's bytecode.

- **Mainnet record** (`mainnet/`, read-only, one public RPC, block 25386504 = one block before the CASE.md rescue):
  the sweeper's runtime bytecode (7585 bytes, keccak `0x9f1fbe4e826b20cc2a98b1140346aeeeccd528a64fb76fea344403c733419789`),
  the CASE.md EOA's designator (`0xef0100` + sweeper), and three `eth_call`s to that EOA: the `rescue` calldata
  returns `0x`, junk `0xdeadbeef` returns `0x`, the sweeper's own `0x8feb1b8b` reverts for a non-owner. Zexo's
  observation reproduced.
- **Code under test:** Echo-Merlini/eip7702-rescue `ff61019` (branch `spec-frontrun-identity`), clean tree:
  `mcp/server.mjs` sha256 `6fd3d646…`, `contracts/RescueChecker.sol` `0252fbf4…` (new), `contracts/RescueDelegate.sol`
  `451dde91…` (unchanged).
- **Chain:** local anvil (Prague, chain id 31337, 127.0.0.1, no network). The recorded bytecode is installed at the
  sweeper's own address and a **fresh** test EOA is delegated to it with the same designator. Delegated code runs in
  the EOA's context, so for a fresh EOA this is the sweeper's mainnet behaviour (S0 checks it against the mainnet
  record). The CASE.md EOA's key is not used. Fresh throwaway keys; nothing signed here is valid on mainnet.
  (A live fork was tried first; the free archive endpoint rate-limits a fork's startup.)
- **Method:** `exec.mjs` asks the real MCP server for a plan over stdio and runs the plan's own commands,
  substituting only keys, `<AUTH>` and `<RAW_TX>`. The "private route" is the local anvil. `run.sh` runs it all.

Result: **28/28 checks** (`out/results.json`, `out/exec.log`).

| | What | Result |
| - | - | - |
| Setup + S0 | real bytecode installed (hash matches the record); test EOA owns ids 1,2 and is delegated to it; `rescue` calldata and junk succeed with `0x`, `0x8feb1b8b` reverts, as on mainnet | 8/8 |
| Plan | the type-4 tx goes to RescueChecker, not the EOA; delegate at sponsor nonce 0, checker at 1, rescue at 2; no public `cast send` | 3/3 |
| R1 | clean rescue by the plan, against the real sweeper: both deploys where predicted, tx built with no RPC reachable, FRESH, status 1, ids at SAFE, EOA on the rescue delegate | 6/6 |
| R2 | **the finding, old route:** same stale authorization, tx sent to the EOA as before: **status 1**, nothing moved, EOA still on the sweeper | 3/3 |
| R3 | **the fix:** the stale tx through RescueChecker gets **status 0**, nothing moved; simulation reverts with `NotRescued(1, eoa)` (`0x8afb5966`) | 4/4 |
| R4 | mutant: a checker without the `ownerOf` check lands the stale tx with status 1, so the check is what makes it revert | 1/1 |
| R5 | STALE, re-planned (same delegate, checker and sponsor nonce, auth nonce +1), FRESH, rescue lands | 4/4 |

Not covered: the relay itself (privacy, and that it drops a reverting transaction) can't be exercised offline; R3
shows the on-chain outcome it acts on. Other sweepers may differ; RescueChecker does not depend on the sweeper's
behaviour. Gas for real collections (plan default now 120k + 65k per id; check on a fork).

Credit: the finding is @zexoverz's (review on trustless-ai/eip7702-rescue#1, 2026-12-17).
