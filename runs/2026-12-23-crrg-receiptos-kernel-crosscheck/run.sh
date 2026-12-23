set -uo pipefail
apt-get update -qq >/dev/null && apt-get install -y -qq curl git python3 zstd ca-certificates >/dev/null 2>&1
curl -sSfL https://raw.githubusercontent.com/leanprover/elan/v4.5.0/elan-init.sh -o /tmp/elan-init.sh && sh /tmp/elan-init.sh -y --default-toolchain none >/dev/null 2>&1
export PATH=$HOME/.elan/bin:$PATH
mkdir -p /w && cp -r /src/ReceiptOS-CRRG /w/p && cd /w/p
cat > lakefile.lean <<'L'
import Lake
open Lake DSL
package crrgReceipt
@[default_target]
lean_lib CRRGReceipt where
  roots := #[`CRRGCore.Basic, `CRRGCore.Guarded, `ReceiptBounds, `Fixtures, `Cases]
L
lean --version
lake build 2>&1 | tail -3
echo "=== RUN 1: Pavlo's example as published"
s=0; XK_OUT=/w/out1 bash /kit/bin/lean-kernel-crosscheck CRRGCore ReceiptBounds.lean Fixtures.lean Cases.lean > /w/run1.log 2>&1 || s=$?
echo "exit $s"; [ -f /w/out1/results.tsv ] || tail -30 /w/run1.log; cat /w/out1/results.tsv; python3 -c 'import json;d=json.load(open("/w/out1/summary.json"));print(json.dumps(d["kernels"],indent=1))'
cat /w/out1/axioms.txt 2>/dev/null | head; grep -c . /w/out1/targets.txt 2>/dev/null || ls /w/out1
grep -E "lowerSurvives|check_stripe_ab_partial|reportedSound" /w/out1/targets.txt 2>/dev/null | head
echo "=== RUN 2: plus an exact total on the incomplete A/B case, never kernel-checked"
cat > Planted.lean <<'P'
import Lean
import Cases
open Lean Elab Term Meta ReceiptOS.Fixtures
set_option debug.skipKernelTC true in
run_cmd Lean.Elab.Command.liftTermElabM do
  let ty ← elabTerm (← `(report stripe_ab_partial = (1200, some 1200))) none
  synthesizeSyntheticMVarsNoPostponing
  let ty ← instantiateMVars ty
  addDecl <| .thmDecl { name := `ReceiptOS.Fixtures.planted_exact_on_partial, levelParams := [], type := ty,
                        value := mkConst ``ReceiptOS.Fixtures.check_stripe_ab_partial }
P
sed -i 's/`Cases\]/`Cases, `Planted]/' lakefile.lean
lake build 2>&1 | grep -v '^info' | tail -25
s=0; XK_OUT=/w/out2 bash /kit/bin/lean-kernel-crosscheck CRRGCore ReceiptBounds.lean Fixtures.lean Cases.lean Planted.lean > /w/run2.log 2>&1 || s=$?
echo "exit $s"; [ -f /w/out2/results.tsv ] || tail -30 /w/run2.log; cat /w/out2/results.tsv; python3 -c 'import json;d=json.load(open("/w/out2/summary.json"));print({k:v["verdict"] for k,v in d["kernels"].items()})'
grep -h -o "planted_exact_on_partial" /w/out2/errors*.txt 2>/dev/null | sort | uniq -c; ls /w/out2
mkdir -p /res && cp -r /w/out1 /w/out2 /w/run1.log /w/run2.log /w/p/lakefile.lean /w/p/Planted.lean /res/
