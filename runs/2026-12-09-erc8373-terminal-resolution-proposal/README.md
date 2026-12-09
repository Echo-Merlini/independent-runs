# ERC-8373: terminal records in artifact resolution (proposal, 2026-12-09)

Our own proposal for #2339, not an independent replay of someone else's work. The verification procedure's step 3
resolves the in-force state "applying rotations, revocations, terminality", but the in-force rule never said what
terminality does there. WG discussion (Pavlo, 9 Dec) chose option (a): define it.

- `spec.diff`: the proposed text against #2339 head b135281 (local branch, not pushed): the Terminality bullet is
  amended, and a new *Terminal records in resolution* paragraph gives four rules plus the tie.
- `pq-key-binding-v1.terminal-resolution-vectors.json`: 32 cases, expectations hand-written from that text
  (`gen_terminal_resolution_vectors.py` only lays them out).
- `terminal_resolution_check.py`: standard library; reproduces 32/32 and kills 14/14 mutants (established record treated as a candidate, recovery successor pinned, unresolved candidate applied at its claimed time / holding every artifact / unreported, unreadable history ignored, option (b), tie
  exclusive, incident window reopened by recovery, unverifiable holding earlier artifacts, refuted applying,
  terminal_owner liftable, late incident counted as lifted, verified-before-unverifiable).
- The first mutant run had "a recovery lifts terminal_owner" SURVIVING; the `owner_not_liftable` case was added for it.
- Dependent suites unchanged at the same head: terminal-transfer 13/13 (8/8 mutants), recovery 25/25, v1 cutoff 53/53.
- Run in careful mode: `python:3.12-slim`, `--network none --read-only --cap-drop ALL`. Output in `out/check.txt`.

**Revision (same day), after Pavlo's AGREE_WITH_CONDITIONS (independent JS model, 23/23):** later rotations after a recovery govern by the ordinary rule; a terminal record whose anchor proof cannot be obtained is an unresolved candidate (not in the history, applied nowhere, reported on every decision); an unreadable terminal history makes artifacts unverifiable, as admission step 1 does. Seven cases and five mutants added. Then, after Pavlo's 7681: a record the consumer has already verified stays in the history when its proof can't be re-fetched (two cases, one mutant).

**Conditional on signer option 2b (not agreed):** `pq-key-binding-v1.terminal-signer-2b-conditional-vectors.json` + `terminal_signer_2b_check.py` (reuses `gate()` from the bundled, unchanged `terminal_transfer_check.py` at b135281). Positions from the eip7702-rescue attack run; S2 flips from refuse to admit under 2b, a PQ-signed retirement still refuses. 8/8, 3/3 mutants (`out/check-2b.txt`). Added after Pavlo (32/32 + 14/14 in his JS model) and babyblueviper supported it as a conditional vector.

Open, and stipulated here: which key authenticates an `agent_terminal` record (authority is given per record); 
