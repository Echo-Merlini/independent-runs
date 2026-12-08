# Escrow composition profile §4.2: signed revision and expiry sequence

Independent replay of the §4.2 signed vectors in the escrow pre-execution composition profile, [trustless-ai/agent-ercs#26](https://github.com/trustless-ai/agent-ercs/pull/26), pinned to **`4222e86722ca949887cb163c03971351b039e3d5`** (v0.4.3). `vec.json` was transcribed from the PR's bytes.

Shared as a starting point for the author's own EVM test suite. CC0, so copy it freely.

## What it checks

**`evm/test/EscrowVerdictSig.t.sol`** is a Foundry test with no dependencies (no forge-std; a failed check reverts) and solc 0.8.24. It does the escrow's side:
- computes `actionId`, the EIP-712 domain separator and each step's digest with `abi.encode`, and checks them against §4.1/§4.2;
- runs `ecrecover` on the three published signatures, with the 65-byte, low-`s` and `v ∈ {27,28}` checks an OpenZeppelin-style `ECDSA.recover(digest, sig)` applies;
- §4.1's example uses verifier `0x5555…`, while §4.2 signs with the Anvil #1 address `0x7099…79C8`. The test recomputes the §4.1 digest with `0x5555…` so both sections are covered;
- includes two negatives:
  - the same signature over a digest with one field changed does not recover the verifier;
  - recovering over the **EIP-191-prefixed** digest (`personal_sign`, `eth_account` `recover_message`) does not return the verifier. An implementation that prefixes the digest rejects these vectors.

**`replay.py`** (Python, `eth-keys` and `eth-abi`) checks the same digests and recovers each signature over both the raw and the prefixed digest. It re-signs each digest with the published test-only key (RFC 6979) to show the published bytes are a signature over the raw EIP-712 digest. It then runs a reference model of the §2.4 acceptance and §2.6 release rules over A → B → C at `t = 1796650000`, plus the other five orderings and two rule mutants.

## Results

- All three digests and signatures check out, both on the EVM and in Python. Output is in `forge.txt` and `replay.txt`.
- A → B → C gives the profile's stated states:
  - A is accepted, and release is allowed;
  - B (expired ALLOW) is rejected, so rev 1 stays;
  - C (rev 2 DENY, past its own `expiresAt`) is accepted, and release is blocked.
- Every ordering that includes C ends at rev 2 DENY with no release.
- Both mutants are caught:
  - no expiry-first check for ALLOW gives a conflicted rev 2;
  - DENY expiring like ALLOW lets release through.
- The checks can fail. Changing the domain version or a signature byte turns 4 of the 6 tests red (`forge.txt`).

## Run

```sh
cd evm && forge test --offline          # Foundry, solc 0.8.24
python3 replay.py vec.json              # pip install eth-keys eth-abi eth-utils
```

`SHA256SUMS` covers every file here.
