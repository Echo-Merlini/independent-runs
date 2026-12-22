#!/bin/bash
# Reproduce an Errorlib ProofReceipt (receipt_version 0.1-draft) with the Lean release it names, and test what the
# receipt's checks can and cannot catch. Usage: check.sh <inputs dir> <out dir>. Needs `lean` on PATH.
set -uo pipefail
IN=$1; OUT=$2; mkdir -p $OUT/mutants
F=$IN/Basic.lean
NS=Errorlib
DECLS="Errorlib.drift_compose_le Errorlib.reauthenticate_drift_le Errorlib.Error.reauthenticate_drift Errorlib.Error.reauthenticate_drift_le Errorlib.Repair.comp Errorlib.Repair.id Errorlib.Error.reauthenticate"
log() { echo "$*" | tee -a $OUT/summary.txt; }

log "== inputs"
log "Basic.lean sha256 $(sha256sum < $F | cut -d' ' -f1) bytes $(wc -c < $F)"
log "receipt.json sha256 $(sha256sum < $IN/receipt.json | cut -d' ' -f1)"
log "== checker"
log "lean $(command -v lean) sha256 $(sha256sum < "$(readlink -f "$(command -v lean)")" | cut -d' ' -f1)"
log "lean --version: $(lean --version)"; log "lean --githash: $(lean --githash)"; log "uname -m: $(uname -m)"

log "== 1. the receipt's command: lean Basic.lean"
lean $F > $OUT/check.log 2>&1; e=$?; log "exit $e, output lines $(wc -l < $OUT/check.log)"

log "== 2. compiled output, for cross-machine comparison"
cp $F $OUT/Basic.lean; ( cd $OUT && lean -o Basic.olean -i Basic.ilean Basic.lean > /dev/null 2>&1 ); log "olean sha256 $(sha256sum < $OUT/Basic.olean | cut -d' ' -f1)"; rm $OUT/Basic.lean

log "== 3. axioms and statements of every declaration, not only the three in the receipt"
{ cat $F; echo; for d in $DECLS; do echo "#print axioms $d"; echo "#check @$d"; done; } > $OUT/audit.lean
lean $OUT/audit.lean > $OUT/audit.log 2>&1; log "audit exit $?"; cat $OUT/audit.log | tee -a $OUT/summary.txt

mut() { # name, description, perl substitution that must match exactly once
  local n=$1 d=$2 s=$3 m=$OUT/mutants/$1.lean
  perl -0pe "$s" $F > $m
  if cmp -s $F $m; then log "MUTANT $n: substitution did not apply (setup error)"; return; fi
  lean $m > $OUT/mutants/$n.log 2>&1; local x=$?
  { cat $m; echo; for dd in $DECLS; do echo "#print axioms $dd"; done; } > $OUT/mutants/$n.audit.lean
  lean $OUT/mutants/$n.audit.lean > $OUT/mutants/$n.audit.log 2>&1
  local bad=$(grep -cE "sorryAx|cheat" $OUT/mutants/$n.audit.log)
  log "MUTANT $n ($d): lean exit $x; axiom audit lines naming sorryAx/cheat: $bad"
}
log "== 4. controls: what does exit code 0 rule out, and what needs the axiom audit"
mut false_statement "flip the inequality in Error.reauthenticate_drift_le, now false" 's/\(e\.reauthenticate\)\.drift ≤ e\.drift/e.drift ≤ (e.reauthenticate).drift/'
mut sorry_proof "replace the proof of drift_compose_le by sorry" 's/  Nat\.add_le_add ha hb/  sorry/'
mut axiom_cheat "add axiom cheat : False and prove drift_compose_le from it" 's/theorem drift_compose_le/axiom cheat : False\n\ntheorem drift_compose_le/; s/  Nat\.add_le_add ha hb/  False.elim cheat/'
mut renamed_statement "keep the name reauthenticate_drift_le, prove a different statement (d ≤ d)" 's/    0 ≤ d :=\n  Nat\.zero_le d/    d ≤ d :=\n  Nat.le_refl d/'
( cd $OUT && sha256sum summary.txt check.log audit.log Basic.olean mutants/* > SHA256SUMS )
