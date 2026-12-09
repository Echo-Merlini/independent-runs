# eip7702-rescue × ERC-8373 terminal records (2026-12-09)

What happens to an ERC-8004-style agent identity when it is rescued from a 7702-compromised EOA with the
`eip7702-rescue` atomic delegate, read under ERC-8373 #2339 (transfers and terminal-record authority).

- Chain: local anvil, hardfork Prague, FIFO ordering, no network. Positions are real `(block, txIndex, logIndex)`.
- Rescue: `RescueDelegate.sol` byte-identical to trustless-ai/eip7702-rescue (sha256 451dde91…). One sponsored type-4
  tx carries `auth(EOA → RescueDelegate)` and the `rescue()` call. The EOA starts delegated to a sweeper.
- 8373 model: `gate()` from `terminal_transfer_check.py` at #2339 head b135281, unchanged. A terminal record anchored
  by the compromised key is given the candidate authority rule "entitled if anchored before the transfer". Which key
  authenticates an `agent_terminal` record is still open in #2339, so S2/S3/S4 hold under that rule.
- Run: `run.sh` inside `ghcr.io/foundry-rs/foundry` (1.7.1) with `--network none --cap-drop ALL`; then
  `python3 -I model.py out` in `python:3.12-slim`, read-only, no network.

| | Scenario | Result |
| - | - | - |
| S1 | clean rescue, SAFE anchors a genesis next block | admit / verified |
| S2 | attacker anchors `terminal_owner` with the stolen key, same block, before the rescue | refuse / refuted: the identity is dead for SAFE |
| S3 | attacker anchors `terminal_owner` after the rescue | admit / verified: the record is refuted (not owner at that position) |
| S4 | defender anchors `terminal_incident` first, then rescues; no fleet recovery authority | refuse / refuted |
| S5 | attacker sends any EOA tx first, while the rescue auth was signed for the current nonce | rescue reverts (auth invalid, sweeper still delegated); identity stays with the EOA |

Control: with the holder-scoped mutant (terminal records before a transfer ignored), S2 flips to admit, so the S2
refusal depends on "terminal records survive a transfer".

Observed, not asserted: with anvil's pool, an attacker tx queued after the rescue in the same block was not included
there, because the auth's nonce bump is invisible to the pool (S3 was moved to the next block for that reason).
A builder can still order it, so S3 does not rely on this.

Not covered: real mempool/builder behaviour, Flashbots bundles, cross-chain records, the succession rule for SAFE's
genesis (open in #2338/#2339; here the terminal steps only).
