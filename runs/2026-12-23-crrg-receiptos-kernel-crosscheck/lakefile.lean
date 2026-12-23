import Lake
open Lake DSL
package crrgReceipt
@[default_target]
lean_lib CRRGReceipt where
  roots := #[`CRRGCore.Basic, `CRRGCore.Guarded, `ReceiptBounds, `Fixtures, `Cases, `Planted]
