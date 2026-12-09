# ERC-8373: terminal records in artifact resolution (proposal, 2026-12-09)

Our own proposal for #2339, not an independent replay of someone else's work. Step 3 of the verification procedure
resolves the in-force state "applying rotations, revocations, terminality", but the in-force rule never said what
terminality does there. The WG chose option (a): define it. Now opened as draft PR ethereum/ERCs#2361 (stacked on #2339 b135281; head 62d702b).

**Current revision (e3, after CryptoGeekPT 7693):**
- *Terminal records in resolution*: a verified `terminal_owner` ends authority from its anchor time, ties included,
  permanently; a verified `terminal_incident` too, until an admitted recovery's successor is reached, without reopening
  the incident window; after that ordinary resolution governs, later rotations included; a record whose anchor is
  verified but whose signer authority is unverifiable makes artifacts at or after it unverifiable; a refuted one has
  no effect.
- *Where terminal records are anchored*: `agent_terminal` records MUST be anchored on the identity registry's chain. A
  record on another chain, with no on-chain position, or not shown at its stated position is refuted. No claimed anchor
  time is ever used. If the consumer cannot establish the terminal history through an artifact's anchor time, it fails
  closed (`terminal_history_unverifiable`), as admission step 1 does. A record already verified in a final block stays
  established (consumer state is an input, like the finality rule). Incomparable holds disappear, since terminal
  records and transfers share a chain.
- *Finality of positions* (agreed in 7671) and the three-block recovery note are written in; the hold-scope OPEN is
  settled by (a).

Files: `spec.diff` (vs b135281); `pq-key-binding-v1.terminal-resolution-vectors.json` (41 cases; three independent
inputs: anchor evidence, signer authority, history completeness) with `terminal_resolution_check.py` (41/41, 17/17
mutants); `pq-key-binding-v1.terminal-transfer-vectors.json` + `terminal_transfer_check.py` updated (case 10: an
off-registry record is refuted, so it admits; 13/13, 8/8 mutants, two of them now about off-registry records);
CONDITIONAL on signer option 2b: `pq-key-binding-v1.terminal-signer-2b-conditional-vectors.json` +
`terminal_signer_2b_check.py` (admission cases from the eip7702-rescue run plus resolution cases; S2 flips under 2b,
S4 stays permanent for a single owner; 16/16, 3/3 mutants). Recovery classes 25/25, D5 admission transition 46/46 and precedence 2/2, and v1 cutoff 53/53 unchanged: the D5 admission predicates are preserved.
Careful mode: `python:3.12-slim`, `--network none --read-only --cap-drop ALL`; output in `out/`.

**History:** first version 23 cases / 8 mutants (a "recovery lifts terminal_owner" survivor was closed); revised after
Pavlo's review (independent JS model 23/23, then 32/32 + 14/14) and babyblueviper's rerun; then CryptoGeekPT's read
(7685) and Pavlo's three-check split (7687 and after) led to the registry-chain rule, which replaced the
unresolved-candidate rule.

**After Pavlo's APPROVE_SCOPED on the resolution model (32/32, 13/13 in his JS model at 29836d5):** the terminal history is established by reading the registry chain at an authenticated finalized checkpoint the consumer states; the finality text no longer claims that the same checkpoint alone gives the same result (same checkpoint and same evidence do). Text only.

**After CryptoGeekPT's 7693:** an identity whose subject names no registry has an empty terminal history (ordinary artifacts resolve normally; it can't issue terminal records); a checkpoint at block K covers artifacts strictly before K's timestamp, since registry-chain timestamps are non-decreasing but not necessarily strict (Arbitrum); the three-block recovery note is scoped to chain anchors. Four cases and two mutants added.

**After Pavlo's completeness observation:** terminal-history completeness is defined and bound to the identity (records at the registry or a named anchor contract, indexed by agent id), the checkpoint (an authenticated finalized block K, stated) and the boundary (t strictly before K's timestamp). A registry chain MUST guarantee non-decreasing timestamps; on one that doesn't, completeness is not established and terminality fails closed. Two cases and one mutant added.

**After chuggieotis (oracle 32/32 at 29836d5):** one clause, finality establishes a record's position, not its authority. The D5 admission vectors are now in the run output to show admission is unchanged.

**Before the PR (62d702b):** Pavlo's evidence-boundaries proposal added as an informative table in Security Considerations, and completeness (ii) now requires an implementation to state how it establishes exhaustiveness (a per-identity accumulator read by state proof is RECOMMENDED). Text only; Pavlo's JS replay of 38/38 + 16/16 stands.

**On the PR (after Pavlo's 7702):** endpoint-equality vectors — a recovery successor with the pre-incident PQ key leaves the incident window revoked; a key-equality mutant is killed. Escrow return with the same key is covered by #2338's custody vectors (gap until re-binding).

**Review fixes (b86196e, then 4798ba9 for CryptoGeekPT's L281 leftover and 9efcb67 splitting admission step 1 into completeness and signer authority (Pavlo); text only):** four independent passes at 9430a5b (Pavlo JS model, babyblueviper co-author run, CryptoGeekPT normative derivation with counterfactuals, chuggieotis oracle). Fixed CryptoGeekPT F1–F4 (ordinary resolution before the overlay; terminality named in the pre-cutoff guarantee; terminal history = every anchor-verified record whatever its authority; pending vs refuted positions), recorded F5 (recovery reusing the incident PQ key) as OPEN, and added babyblueviper's Rationale paragraph on why no rule is needed for an unfetchable terminal-record proof.

Open and stipulated: which key authenticates an `agent_terminal` record (authority is an input); succession;
finality of anchor times outside position comparisons.
