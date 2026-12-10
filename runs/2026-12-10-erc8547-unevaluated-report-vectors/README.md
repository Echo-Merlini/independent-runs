# ERC-8547 `unevaluated` report vectors, candidate (2026-12-10)

Report bytes and `responseHash` for ERC-8547 validator reports with and without the `unevaluated` member added in
alextitonis/ERCs `a3a8d0c` (PR ethereum/ERCs#2319). Offered as candidates: take them, change them or leave them.

- Pinned to `a3a8d0c`: `erc-8547@a3a8d0c.md` (L69-71 alg, L84-85 binding, L296-306 report bytes and `unevaluated`)
  and `erc-8547-test-vectors@a3a8d0c.json`. Every report uses that file's agent, day and message
  (`messageHash = keccak256(utf8(message))`).
- `responseHash = keccak256(bytes)`, bytes = the RFC 8785 serialization of the report (L296).
- Two independent implementations:
  - `gen.py`: standard-library Python, its own keccak256 and RFC 8785 serializer, checked first against three known
    answers from the ERC's vectors (`v2.walletSetHash`, `v3.resolutionsHash`, `messageLeaf`).
  - `check.mjs`: its own JS serializer, hashing with foundry's `cast keccak`. It also checks conformance as a consumer
    would, and runs five mutants.
- Run in a sandbox, no network: `python3 -I -B gen.py` in `python:3.12-slim`, then `node check.mjs` inside
  `ghcr.io/foundry-rs/foundry` (1.7.1), both `--network none --read-only --cap-drop ALL`. Result: **29/29**.

| Case | Report | responseHash |
| - | - | - |
| U0 | no binding, everything evaluated: no `unevaluated` | `0x6ca02614…` |
| U1 | binding under a profile the verifier doesn't implement: same results as U0, `unevaluated: [binding]` | `0x5ed8ef42…` |
| U2 | key alg is one of the six but not implemented: signature-dependent results unknown, `unevaluated: [alg]` | `0xd84f190a…` |
| U3 | both, sorted by `what` (alg before binding) | `0xda493997…` |
| N1 | empty `unevaluated` present: non-conforming | `0xbe1fec88…` |
| N2 | entries not sorted by `what`: non-conforming | `0x08edfd0c…` |
| N3 | unknown profile reported as an absent binding (the pre-`a3a8d0c` reading): collides with U0 | `0x6ca02614…` |
| N4 | reason strings swapped: non-conforming | `0x7d55cbd4…` |

Mutants caught: indented bytes, `unevaluated` dropped from U1, U3 order reversed, U1 value changed, U1 with authority
decided.

Our readings (marked `conditional` in the file):
- U2/U3: which results "depend on the signature". Here integrity and current authority become `unknown`
  (action-time and anchor-time already are without a binding); completeness and historical attribution stay as in U0.
- An alg outside the six is the agent's error (a non-conforming registration), not a verifier gap, although
  `a3a8d0c`'s wording ("an alg it doesn't implement") also covers it. These vectors use a listed alg only.
