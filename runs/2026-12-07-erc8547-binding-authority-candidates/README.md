# ERC-8547 binding-authority candidate vectors

Candidate vectors for how an ERC-8373 `postQuantum.binding` decides action-time and anchor-time authority in ERC-8547: activation after anchor, a transfer between binding and activation, and a new owner re-binding the same key, with controls. There's also an independent check of the ERC-8547 leaf vectors, including the new `pq-leaf-v2`.

**Status: CANDIDATE.** Re-pinned to 938abc7 after the author resolved OQ1–OQ3 on the ERC-8547 thread. One new question, OQ4, is open, and its case is listed under both readings but not pinned.

## Pins
- ERC-8547: ethereum/ERCs PR 2319 @ `938abc76febfe55da92480c12f636a7426d12e65`. The copy is `erc-8547@938abc7.md`; L… refers to it. The previous copy, `erc-8547@3fc75c7.md`, is kept as the record of the first set.
- ERC-8373: ethereum/ERCs master @ `82c49657`, profile `pq_key_binding.v2`.
- ERC-8547 leaf vectors: `assets/eip-8547/test-vectors.json` @ 938abc7. The copy is `erc-8547-test-vectors@938abc7.json`.

## Files
- `binding-authority-candidates.json`: 16 cases (15 pinned, 1 undecided). It also holds the open questions with their status and the revision history.
- `derive.py`: a standalone derivation from the case inputs and the cited rules. It never reads `expected` while deriving (comparison is a separate step) and imports no implementation. Undecided cases are derived under each reading and never compared.
- `leaf_check.py`: recomputes `messageLeaf` (pq-leaf-v1), `attestationLeafV2` (pq-leaf-v2), `signatureHash` and `emptyRoot` from the vector's own message and signature, using the formulas at L48-54. It uses a stdlib-only Keccak-256 written here, cross-checked against pycryptodome at lengths across the rate boundary.
- `SHA256SUMS`

## Reproduce
```
python3 -I derive.py binding-authority-candidates.json                 # 15/15 pinned, 1 undecided
MUTANT=<name> python3 -I derive.py binding-authority-candidates.json   # each must fail at least one pinned case
python3 -I leaf_check.py erc-8547-test-vectors@938abc7.json            # 4 recomputed, 9 formula mutants killed
```

| Authority mutant | Rule removed | Pinned cases that fail |
|---|---|---|
| `activation_ignored` | authority from the anchor, not B (L84; 8373 L181) | 3 |
| `activation_exclusive` | activation boundary exclusive (L209) | 1 |
| `owner_at_time_ignored` | binding keeps governing after a transfer (L87) | 4 |
| `owner_at_binding_skipped` | binder need not own the identity at binding.block (L82-84) | 1 |
| `transfer_leaves_unknown` | a transfer without a new key leaves `unknown` (the 3fc75c7 reading, now L200-204) | 4 |
| `pre_activation_unknown` | before activation gives `unknown` (L207) | 3 |
| `authority_by_key_bytes` | authority follows the key bytes, not the binding (new owner re-binds the same key) | 6 |

The leaf formula mutants are: prefix 0x00 or 0x01 instead of 0x03; no prefix; message unhashed; signature unhashed; both unhashed; order swapped; sha256 outer; the v1 leaf reused as v2. Each one fails to reproduce `attestationLeafV2`.

Both scripts were run with Python 3.12 in an isolated container (no network, read-only filesystem, no capabilities).

## Open questions
- **OQ1–OQ3: resolved in 938abc7.**
  - A transfer alone ends the previous owner's key: `false`, not `unknown` (L200-204). Two cases flipped.
  - Before activation under a governing binding: `false` (L207).
  - Blocks and activation seconds are compared through the block timestamp, with activation inclusive (L209).
- **OQ4 (open).** Transfer back to the original owner (A → C → A) with no new binding. Under the owner-at-the-time rule (L87), A's old binding would govern again: `true`. But L200-204 says the change of owner ends the previous owner's key "from the transfer on", which reads as permanent: `false`. The case `transfer-back-to-original-owner` lists both readings and stays unpinned until the text says which.

## Limits
These vectors trace expected results to the text within the stated scope. They don't test any implementation, and they don't show the rules are secure. Ownership history is given as input here; reading it from the Identity Registry is out of scope. The leaf check covers the vector file only, not any anchored day.
