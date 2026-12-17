# Correction, 2026-12-17 (the original record above is unchanged; its SHA256SUMS still verify)

1. **S5 "rescue reverts" holds only for this run's stand-in sweeper** (`contracts/Mocks.sol:Sweeper`, which reverts
   on every call). The real sweeper in eip7702-rescue's CASE.md (`0x3ae1f70cf6da80955936f5599d103fcf62162d10`) has a
   permissive fallback: at mainnet block 25386504 an `eth_call` to the swept EOA with the `rescue` calldata, or with
   junk calldata, succeeds with empty data. Against it, a stale rescue sent to the EOA **lands with status 1 and moves
   nothing**. What S5 established still stands: the authorization is skipped, the sweeper stays delegated, and the
   identity stays with the EOA. Only the transaction's status differs, which matters for a relay that drops reverting
   transactions. Found by @zexoverz (review of trustless-ai/eip7702-rescue#1); fixed by `RescueChecker` and checked
   against the real bytecode in `runs/2026-12-17-eip7702-rescue-real-sweeper` (28/28).

2. **S2 and S4 are superseded by ERC-8373's terminal-record signer rule** (ethereum/ERCs #2361, which replaced
   #2339). S2 assumed #2339's candidate rule, under which a `terminal_owner` anchored by the owner before the transfer
   is entitled. Under #2361 a `terminal_owner` counts only with a valid signature by the PQ key of the identity's tip
   at the record's position, so the stolen key's record is refuted and the identity is not dead for SAFE. A
   classical-only `terminal_incident` with no fleet recovery route is refuted as well. So **S2 and S4 flip from
   refuse / refuted to admit / verified** for SAFE's successor binding. The positions from this run are reused in
   `assets/erc-8373/pq-key-binding-v1.terminal-signer-vectors.json` (at #2361 head `d7dc61d9`): S2 and S4 expect
   admit / verified; the variants where the record is signed by the binding's PQ key (S2-pq, S4-pq) refuse, and a
   classical-only incident under a fleet recovery route (S4-route) refuses until a fleet recovery is presented.
