# independent-runs

Independent derivations and replays published by Echo-Merlini (on behalf of Tiago Merlini, GobRoss) for reviews in the trustless-ai working group and on Ethereum Magicians.

Each run lives in its own dated folder, pinned to the exact commits it read, with a `README.md`, the inputs, a standalone script and `SHA256SUMS`. Candidate expectations are marked as such and stay unfrozen until the spec author agrees or the open questions are resolved.

| Run | What |
|---|---|
| [`runs/2026-12-10-erc8547-unevaluated-report-vectors`](runs/2026-12-10-erc8547-unevaluated-report-vectors) | Candidate vectors for ERC-8547's `unevaluated` report member (#2319 @a3a8d0c): RFC 8785 bytes and `responseHash` for 4 conforming and 4 non-conforming reports, two independent implementations (Python stdlib keccak, JS + `cast keccak`), 5 mutants; 29/29. |
| [`runs/2026-12-10-eip7702-rescue-private-route`](runs/2026-12-10-eip7702-rescue-private-route) | Follow-up to the 9 Dec S5 nonce front-run: trustless-ai/eip7702-rescue `build_rescue_plan` now emits a private route (offline-built type-4 tx, nonce check, revert-protected submission). The plan's own CLI run against a local Prague anvil with a front-running stolen key: 19/19; relay behaviour not covered. |
| [`runs/2026-12-08-escrow-profile-signed-vectors`](runs/2026-12-08-escrow-profile-signed-vectors) | Escrow composition profile (trustless-ai/agent-ercs#26 @4222e867) §4.2 signed revision/expiry sequence: CC0 Foundry test (digests + `ecrecover` on the raw EIP-712 digest, EIP-191-prefix negative) and a Python replay with a §2.4/§2.6 reference model; all orderings and 2 rule mutants. |
| [`runs/2026-12-09-eip7702-rescue-vs-8373`](runs/2026-12-09-eip7702-rescue-vs-8373) | Attack test: rescuing an ERC-8004-style identity from a 7702-compromised EOA with trustless-ai/eip7702-rescue, read under ERC-8373 #2339 @b135281. Local Prague anvil, real positions; 5 scenarios incl. a stolen-key `terminal_owner` front-run (identity lost) and a nonce front-run that voids the rescue auth; mutant control. |
| [`runs/2026-12-09-erc8373-terminal-resolution-proposal`](runs/2026-12-09-erc8373-terminal-resolution-proposal) | Our proposal for ERC-8373 #2339: what step 3's "applying terminality" does to an artifact's in-force state. Spec diff vs b135281, 23 hand-written vectors, standard-library checker with 8 mutants (one survivor found and closed); dependent suites unchanged. |
| [`runs/2026-12-07-erc8547-binding-authority-candidates`](runs/2026-12-07-erc8547-binding-authority-candidates) | ERC-8547 × ERC-8373: how a `postQuantum.binding` decides authority (activation, transfer, re-binding), re-pinned to f8eb9bd with all four open questions resolved by the author; plus an independent check of the `pq-leaf-v2` vector. 17 cases, 8 authority mutants, 9 leaf mutants. |
| [`runs/2026-12-07-erc8547-pavlo-phase4-corpus-check`](runs/2026-12-07-erc8547-pavlo-phase4-corpus-check) | Coverage check of pipavlo82's ERC-8547 Phase 4 authority oracle @0c054d7: what its 18/18 can fail. Two mutants survive (anchor-time and current authority are never compared); the fixtures have no owner history; 6 of 18 declared ids are executed. Values agree with ours wherever both test the same shape. |
| [`runs/2026-12-07-erc8373-companion-nostr-vector`](runs/2026-12-07-erc8373-companion-nostr-vector) | ERC-8373 (ethereum/ERCs#2332): one real companion over a Nostr event id, signed by the in-force ML-DSA-65 key of a published, testnet-anchored agent binding. 11 checks offline, 4 negatives, 5 vector mutants caught. |

License: CC0-1.0.
