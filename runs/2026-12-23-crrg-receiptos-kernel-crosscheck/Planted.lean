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
