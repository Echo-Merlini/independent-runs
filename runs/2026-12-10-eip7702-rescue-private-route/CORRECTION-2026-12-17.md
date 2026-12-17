# Correction, 2026-12-17 (the original record above is unchanged; its SHA256SUMS still verify)

**R3 "the stale tx sent anyway gets status 0" holds only for the stand-in sweeper** (`contracts/Mocks.sol:Sweeper`,
which reverts on every call). The real sweeper in eip7702-rescue's CASE.md
(`0x3ae1f70cf6da80955936f5599d103fcf62162d10`) has a permissive fallback, so a stale rescue sent to the EOA, as the
plan at `2c07ffe` built it, **lands with status 1 and saves nothing**, and a relay that only drops reverting
transactions would include it. Found by @zexoverz (review of trustless-ai/eip7702-rescue#1). Fixed in
eip7702-rescue `ff61019`: the type-4 transaction goes to `RescueChecker`, which calls `rescue` and requires every id
to be owned by SAFE, so a stale rescue reverts whatever the sweeper does. Checked against the real bytecode with the
plan's own commands in `runs/2026-12-17-eip7702-rescue-real-sweeper` (28/28; its R2 is this run's R3 against the
real sweeper).

The other checks here (R1, R2 and the plan checks) are unaffected.
