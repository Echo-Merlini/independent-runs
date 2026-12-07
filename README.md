# independent-runs

Independent derivations and replays published by Echo-Merlini (on behalf of Tiago Merlini, GobRoss) for reviews in the trustless-ai working group and on Ethereum Magicians.

Each run lives in its own dated folder, pinned to the exact commits it read, with a `README.md`, the inputs, a standalone script and `SHA256SUMS`. Candidate expectations are marked as such and stay unfrozen until the spec author agrees or the open questions are resolved.

| Run | What |
|---|---|
| [`runs/2026-12-07-erc8547-binding-authority-candidates`](runs/2026-12-07-erc8547-binding-authority-candidates) | ERC-8547 × ERC-8373: how a `postQuantum.binding` decides authority (activation, transfer, re-binding), re-pinned to 938abc7 after the author resolved OQ1-OQ3; plus an independent check of the `pq-leaf-v2` vector. 16 cases, 7 authority mutants, 9 leaf mutants, OQ4 open. |

License: CC0-1.0.
