# eip7702-rescue: the private-route rescue plan, run against a front-running stolen key (2026-12-10)

Follow-up to `runs/2026-12-09-eip7702-rescue-vs-8373`, scenario S5: any transaction from the stolen key bumps the
EOA nonce and voids a rescue authorization signed for the current nonce. `build_rescue_plan` now emits a private
route instead of a public `cast send`. This run checks that the plan's own commands do what it says.

- Code under test: `mcp/server.mjs` at Echo-Merlini/eip7702-rescue `2c07ffe` (branch `spec-frontrun-identity`,
  trustless-ai/eip7702-rescue PR #1), sha256 `2bd5090e…`. `RescueDelegate.sol` unchanged, sha256 `451dde91…`.
- Chain: local anvil, hardfork Prague, no network. anvil's public test keys only (chain 31337).
- Method: `exec.mjs` asks the real MCP server for a plan over stdio, then runs the plan's CLI strings as emitted,
  substituting only the two keys, `<AUTH>` and `<RAW_TX>`. The "private route" is the local anvil.
- Run: `run.sh` inside `ghcr.io/foundry-rs/foundry` (1.7.1) with `--network none --read-only --cap-drop ALL
  --security-opt no-new-privileges`; node 22 copied in from `node:22-bookworm`. Mocks (`Registry721`, `Sweeper`)
  are the same as the 9 Dec run.

Result: **19/19 checks** (`out/results.json`).

| | What | Result |
| - | - | - |
| Plan | mainnet default route is Flashbots Protect; no public `cast send` of the rescue; auth for the EOA's current nonce; rescue tx at the sponsor nonce after the deploy; step 3 is `cast mktx`, step 5 `cast publish` to the private route; unknown chain gets a placeholder and a do-not-fall-back note; empty `ids` refused | 7/7 |
| R1 | clean rescue following the plan: delegate lands at the predicted address; step 3 builds the signed type-4 tx with no RPC reachable; nonce check FRESH; token at SAFE; EOA delegated to the rescue delegate | 5/5 |
| R2 | stolen key sends a tx after the rescue tx was built: nonce check STALE; re-plan keeps the delegate and sponsor nonce and bumps the auth nonce; FRESH; rescue lands | 4/4 |
| R3 | what revert protection is for: the stale tx sent anyway gets status 0, the token is not saved, the EOA stays delegated to the sweeper | 3/3 |

The run caught one bug in the plan before it was committed: the deploy step had `--constructor-args` before other
flags, and forge takes every later argument as a constructor argument. It now comes last.

Not covered: the relay itself. Whether Flashbots Protect or a bundle keeps the transaction private and drops it
when it would revert can't be exercised offline; R3 shows the on-chain outcome that behaviour has to prevent.
Gas limits for real collections (default 100k + 60k per id; check on a fork). Agent-identity terminal records
(see the 9 Dec run).
