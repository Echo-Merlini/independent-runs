# ERC-8373: terminal records in artifact resolution (proposal, 2026-12-09)

Our own proposal for #2339, not an independent replay of someone else's work. The verification procedure's step 3
resolves the in-force state "applying rotations, revocations, terminality", but the in-force rule never said what
terminality does there. WG discussion (Pavlo, 9 Dec) chose option (a): define it.

- `spec.diff`: the proposed text against #2339 head b135281 (local branch, not pushed): the Terminality bullet is
  amended, and a new *Terminal records in resolution* paragraph gives four rules plus the tie.
- `pq-key-binding-v1.terminal-resolution-vectors.json`: 23 cases, expectations hand-written from that text
  (`gen_terminal_resolution_vectors.py` only lays them out).
- `terminal_resolution_check.py`: standard library; reproduces 23/23 and kills 8/8 mutants (option (b), tie
  exclusive, incident window reopened by recovery, unverifiable holding earlier artifacts, refuted applying,
  terminal_owner liftable, late incident counted as lifted, verified-before-unverifiable).
- The first mutant run had "a recovery lifts terminal_owner" SURVIVING; the `owner_not_liftable` case was added for it.
- Dependent suites unchanged at the same head: terminal-transfer 13/13 (8/8 mutants), recovery 25/25, v1 cutoff 53/53.
- Run in careful mode: `python:3.12-slim`, `--network none --read-only --cap-drop ALL`. Output in `out/check.txt`.

Open, and stipulated here: which key authenticates an `agent_terminal` record (authority is given per record); a record
whose anchor proof cannot be fetched (an OPEN comment proposes it is not yet in the history and holds nothing).
