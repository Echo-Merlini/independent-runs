# ERC-8547 Phase 4 authority corpus: coverage check

**Subject:** pipavlo82/erc8373-independent-review @ `0c054d7ff1b3891ad02dd4c04298e0179008c92b`, directory `erc8547-phase4-independent-review-20261207/`, file `ERC8547_ERC8373_PHASE4_INDEPENDENT_ADVERSARIAL_EVIDENCE.zip`. The package's SHA256SUMS checks out.

**Question:** what can the "authority 18/18" result actually fail? This is not a check of the ERC text. Where both corpora test the same shape, the values agree with our [binding-authority candidates](../2026-12-07-erc8547-binding-authority-candidates/) (ERC-8547 @ f8eb9bd).

## Run

```
python3 -I corpus_check.py <extracted-zip-dir>
```

It was run in an isolated container: `docker run --network none --read-only --tmpfs /tmp --cap-drop ALL --security-opt no-new-privileges python:3.12-slim`. Output: [replay.txt](replay.txt).

The oracle imports pycryptodome. The harness stubs it with `sha3_256` so it runs offline, because leaf hashing is not under test here. Under the stub, the oracle's printed empty root is not meaningful.

## Findings

1. **Only `actionTimeAuthority` is compared.** `main()` scores each row on that member alone. Mutants that hard-code `anchorTimeAuthority` or `currentAuthority` to `"true"` still pass 18/18.
2. **No owner history in the fixtures.** Inputs carry one `first_transfer`, not a sequence of owners:
   - `action_after_transfer`, `buy_back_without_rebinding` and `A_to_B_to_A_without_rebind` are byte-identical inputs;
   - `returning_owner_rebind_*` have `first_transfer: null`.

   A return to the original owner never reaches the oracle, so a verifier that revives a binding on return cannot fail these rows.
3. **`transfer_before_activation` doesn't witness the transfer.** The action is at ts 99 < activation 100, so the `false` comes from activation alone.
4. **Declared vs executed.** `INDEPENDENT_AUTHORITY_VECTORS.json` and the oracle's rows share 6 of 18 ids. The other 12 declared expectations are not executed.

The `transfer_ignored` and `activation_ignored` mutants are killed (13/18 and 16/18), so those two rules are witnessed.

## Cases in our set that cover the gaps
- Anchor-time authority: `anchor-before-activation`, `anchor-after-activation`, `transfer-post-activation-*` (×3), `transfer-then-new-owner-rebinds-same-key-after`, `returning-owner-rebinds`.
- Current authority: `transfer-pre-activation-after-transfer`, `transfer-pre-activation-new-owner-key`.
- Return to the original owner: `transfer-back-to-original-owner`, `returning-owner-rebinds`.
- Transfer between binding and activation, with the action after both: `transfer-pre-activation-after-transfer`.

CC0.
