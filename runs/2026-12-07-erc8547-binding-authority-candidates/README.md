# ERC-8547 binding-authority candidate vectors

Candidate vectors for how an ERC-8373 `postQuantum.binding` decides action-time and anchor-time authority in ERC-8547: activation after anchor, and a transfer between binding and activation (the two cases requested on the ERC-8547 thread), plus controls.

**Status: CANDIDATE, unfrozen.** Expected values are hand-derived from the texts, with the clause cited per case. They stay open until the author agrees or the open questions are resolved.

## Pins
- ERC-8547: ethereum/ERCs PR 2319 @ `3fc75c775444098811da0618addddb037dcf8e82`, `ERCS/erc-8547.md`. The copy used here is `erc-8547@3fc75c7.md`; line numbers (L…) refer to it.
- ERC-8373: ethereum/ERCs master @ `82c49657`, `ERCS/erc-8373.md`, profile `pq_key_binding.v2`.

## Files
- `binding-authority-candidates.json`: 13 cases in 4 groups, with 3 open questions (OQ1–OQ3).
- `derive.py`: a standalone derivation from the case inputs and the cited rules. It never reads `expected` while deriving (comparison is a separate step) and imports no implementation.
- `SHA256SUMS`

## Reproduce
```
python3 -I derive.py binding-authority-candidates.json            # 13/13 reproduced
MUTANT=<name> python3 -I derive.py binding-authority-candidates.json   # each must fail at least one case
```
Mutants, each switching one rule off. Every one fails at least one case:

| Mutant | Rule removed | Cases that fail |
|---|---|---|
| `activation_ignored` | authority from the anchor, not B (8547 L82, 8373 L181) | 3 |
| `activation_exclusive` | activation boundary exclusive (8373 L191) | 1 |
| `owner_at_time_ignored` | binding keeps governing after a transfer (8547 L85) | 2 |
| `owner_at_binding_skipped` | binder need not own the identity at binding.block (8547 L79-81) | 1 |
| `transfer_ends_authority` | transfer without a new key gives false (the OQ1 alternative) | 2 |
| `pre_activation_unknown` | before activation gives unknown (the OQ2 alternative) | 3 |

Run with Python 3.12 in an isolated container (no network, read-only filesystem, no capabilities).

## Open questions
- **OQ1.** After a transfer, with no new key: L85 together with L101-103 gives `unknown`. But L196-198 names "a change of owner whose new owner published another key" as what ends authority. These candidates take `unknown`. If the intent is `false`, L196-198 should drop that condition, and two cases flip.
- **OQ2.** Before activation, under a governing binding, these candidates take `false`: the non-rewritable history shows the key not yet in force. A reading where only an in-force binding counts as evidence gives `unknown`.
- **OQ3.** Units: binding.block and action positions are block-based, while 8373's `activated_at` is in Unix seconds. These candidates compare via the block timestamp, with activation inclusive.

## Limits
These vectors trace expected results to the text within the stated scope. They don't test any implementation, and they don't show the rules are secure. Ownership history is given as input here; reading it from the Identity Registry is out of scope.
