# ERC-8547 binding-authority candidate vectors

Candidate vectors for how an ERC-8373 `postQuantum.binding` decides action-time and anchor-time authority in ERC-8547: activation after anchor, a transfer between binding and activation, and a new owner re-binding the same key, with controls. There's also an independent check of the ERC-8547 leaf vectors, including the new `pq-leaf-v2`.

**Status: CANDIDATE, all pinned.** Re-pinned to f8eb9bd after the author resolved OQ4 on the ERC-8547 thread. All four open questions are resolved in the text, and every case is pinned.

## Pins
- ERC-8547: ethereum/ERCs PR 2319 @ `f8eb9bd0d43b8a56b39540de5308965097fbc690`. The copy is `erc-8547@f8eb9bd.md`; L… refers to it. Earlier copies `erc-8547@3fc75c7.md` and `erc-8547@938abc7.md` are kept as the record of earlier revisions.
- ERC-8373: ethereum/ERCs master @ `82c49657`, profile `pq_key_binding.v2`.
- ERC-8547 leaf vectors: `assets/eip-8547/test-vectors.json`, byte-identical at 938abc7 and f8eb9bd. The copy is `erc-8547-test-vectors@938abc7.json`.

## Files
- `binding-authority-candidates.json`: 17 cases, all pinned. It also holds the open questions with their status and the revision history.
- `derive.py`: a standalone derivation from the case inputs and the cited rules. It never reads `expected` while deriving (comparison is a separate step) and imports no implementation. Undecided cases are derived under each reading and never compared.
- `leaf_check.py`: recomputes `messageLeaf` (pq-leaf-v1), `attestationLeafV2` (pq-leaf-v2), `signatureHash` and `emptyRoot` from the vector's own message and signature, using the formulas at L48-54. It uses a stdlib-only Keccak-256 written here, cross-checked against pycryptodome at lengths across the rate boundary.
- `SHA256SUMS`

## Reproduce
```
python3 -I derive.py binding-authority-candidates.json                 # 17/17 pinned
MUTANT=<name> python3 -I derive.py binding-authority-candidates.json   # each must fail at least one pinned case
python3 -I leaf_check.py erc-8547-test-vectors@938abc7.json            # 4 recomputed, 9 formula mutants killed
```

| Authority mutant | Rule removed | Pinned cases that fail |
|---|---|---|
| `activation_ignored` | authority from the anchor, not B (L84; 8373 L181) | 3 |
| `activation_exclusive` | activation boundary exclusive (L212) | 1 |
| `owner_at_time_ignored` | binding keeps governing after a transfer (L87) | 5 |
| `owner_at_binding_skipped` | binder need not own the identity at binding.block (L82-84) | 1 |
| `transfer_leaves_unknown` | a transfer without a new key leaves `unknown` (the 3fc75c7 reading, now L203-207) | 5 |
| `pre_activation_unknown` | before activation gives `unknown` (L210) | 3 |
| `authority_by_key_bytes` | authority follows the key bytes, not the binding (new owner re-binds the same key) | 7 |
| `binding_revives_on_return` | the old binding governs again when the identity returns to its binder (the rejected OQ4 reading, L87-91) | 2 |

The leaf formula mutants are: prefix 0x00 or 0x01 instead of 0x03; no prefix; message unhashed; signature unhashed; both unhashed; order swapped; sha256 outer; the v1 leaf reused as v2. Each one fails to reproduce `attestationLeafV2`.

Both scripts were run with Python 3.12 in an isolated container (no network, read-only filesystem, no capabilities).

## Open questions (all resolved)
- **OQ1–OQ3: resolved in 938abc7.**
  - A transfer alone ends the previous owner's key: `false`, not `unknown` (L203-207).
  - Before activation under a governing binding: `false` (L210).
  - Blocks and activation seconds are compared through the block timestamp, with activation inclusive (L212).
- **OQ4: resolved in f8eb9bd.** The end is final. A binding governs from its activation boundary until the first transfer of the identity after it, and never again, even if the identity returns to the owner who made it. A returning owner binds again (L87-91). `transfer-back-to-original-owner` is pinned `false`, and `returning-owner-rebinds` was added.

## Limits
These vectors trace expected results to the text within the stated scope. They don't test any implementation, and they don't show the rules are secure. Ownership history is given as input here; reading it from the Identity Registry is out of scope. The leaf check covers the vector file only, not any anchored day.
