/-
RowDump: FloatLib and lean-hardware-float side by side, one row per call and hardware mode.
Written by Echo-Merlini for an independent check (CC0-1.0). The definitions from `variable` to
`randomCalls` are copied unchanged from FloatLib's `third_party/HardwareFloat/HardwareFloatCheck.lean`
(MIT, FloatLib Team; FloatLib fdbbf094), so the operands are exactly those of `hardwareFloatCheck`.
-/

module

import AArch64Float
import FloatLib.Floats.Formats.BinaryInterchange.Configured
import FloatLibHardware
import X86Float

namespace FloatLib.HardwareFloat.RowDump

open FloatLib.Floats FloatLib.Floats.Formats.BinaryInterchange
open FloatLib.Floats.Formats.BinaryInterchange.Model (IEEERoundingMode IEEEOutcome)

variable {fmt : FloatFormat}

/-- The operation and its operand words, for a report. -/
def describe : Call (Model fmt) → String
  | .add x y => s!"add {x.toNatBits} {y.toNatBits}"
  | .sub x y => s!"sub {x.toNatBits} {y.toNatBits}"
  | .mul x y => s!"mul {x.toNatBits} {y.toNatBits}"
  | .div x y => s!"div {x.toNatBits} {y.toNatBits}"
  | .sqrt x => s!"sqrt {x.toNatBits}"
  | .fma x y z => s!"fma {x.toNatBits} {y.toNatBits} {z.toNatBits}"

/-- One architecture in one mode, on the words of `fmt`. -/
structure Hardware (fmt : FloatFormat) where
  /-- The architecture and the mode. -/
  name : String
  /-- The FloatLib mode it is compared with. -/
  mode : IEEERoundingMode
  /-- Its tininess rule. -/
  tininess : IEEEFloat.Tininess
  /-- Whether `0 × ∞ + NaN` with a quiet NaN raises invalid. -/
  zeroInfInvalid : Bool
  /-- The result of a call. -/
  run : Call (Model fmt) → IEEEFloat.Bits (hardwareFormat fmt) × IEEEFloat.Flags

/-- A table of x86 operations in the IEEE rounding modes. -/
def x86 (operations : IEEEFloat.RoundingMode → Operations fmt) : List (Hardware fmt) :=
  IEEERoundingMode.all.filterMap fun mode => (hardwareMode? mode).map fun rm =>
    { name := s!"x86 {mode}", mode, tininess := .afterRounding, zeroInfInvalid := false
      run := fun call => (operations rm).run (call.map toHardware) }

/-- A table of AArch64 operations in the four settings of `FPCR.RMode`. -/
def aarch64 (operations : AArch64Float.Env → Operations fmt) : List (Hardware fmt) :=
  [.rn, .rp, .rm, .rz].map fun rmode =>
    { name := s!"AArch64 {modeOfRMode rmode}", mode := modeOfRMode rmode
      tininess := .beforeRounding, zeroInfInvalid := true
      run := fun call => (operations { rmode }).run (call.map toHardware) }

/-- The x87 rules in the IEEE rounding modes, with operands and results in the encodings with an
explicit integer bit. -/
def x87 : List (Hardware fmt) :=
  IEEERoundingMode.all.filterMap fun mode => (hardwareMode? mode).map fun rm =>
    { name := s!"x87 {mode}", mode, tininess := .afterRounding, zeroInfInvalid := false
      run := fun call =>
        let r := (Operations.reference X86Float.x87Policy fmt rm).runExplicit
          (X86Float.x87Policy.nan.defaultNaN _) (call.map toExplicit)
        (r.1.dropJ, r.2) }

/-- The integer implementation under the SSE rules, for the formats without compiled operations. -/
def x86Reference (rm : IEEEFloat.RoundingMode) : Operations fmt :=
  .reference X86Float.x86Policy fmt rm

/-- The integer implementation under the A64 rules, for the formats without compiled operations. -/
def aarch64Reference (env : AArch64Float.Env) : Operations fmt :=
  .reference (AArch64Float.aarch64Policy env) fmt env.mode

/-- `configured% T` runs a call with the operations of the configured type `T`, given a mode, and
returns the word. -/
local macro "configured% " carrier:term:max : term =>
  `(fun (mode : IEEERoundingMode) call =>
    let read (x : Model _) : $carrier := configuredOfHardware (toHardware x)
    let word (x : $carrier) := configuredToHardware x
    match call with
    | .add x y => word ((read x).add (read y) (mode := mode))
    | .sub x y => word ((read x).sub (read y) (mode := mode))
    | .mul x y => word ((read x).mul (read y) (mode := mode))
    | .div x y => word ((read x).div (read y) (mode := mode))
    | .sqrt x => word ((read x).sqrt (mode := mode))
    | .fma x y z => word ((read x).fma (read y) (read z) (mode := mode)))

/-- Whether one call agrees. -/
def agrees (hw : Hardware fmt) (call : Call (Model fmt)) : Bool :=
  decide (CallAgrees hw.tininess hw.zeroInfInvalid hw.mode (hw.run call) call)

/-- The magnitudes where rounding, overflow, underflow and the special cases change, as words. -/
def boundaryWords (fmt : FloatFormat) : List (Model fmt) :=
  let one := fmt.exponentBias
  let half := 2 ^ (fmt.fracWidth - 1)
  let ones := 2 ^ fmt.fracWidth - 1
  let top := fmt.expAllOnesNat
  let fields : List (Nat × Nat) :=
    [(0, 0), (0, 1), (0, 2), (0, half), (0, ones), (1, 0), (1, 1), (1, ones), (2, 0),
      (one / 2, 0), (one / 2, ones), (one - fmt.fracWidth - 1, 0), (one - fmt.fracWidth, 1),
      (one - 1, 0), (one - 1, ones), (one, 0), (one, 1), (one, half), (one, ones), (one + 1, 0),
      (one + 1, half), (one + fmt.fracWidth, 1), (one + one / 2, 0), (one + one / 2, ones),
      (top - 1, 0), (top - 1, ones - 1), (top - 1, ones), (top, 0), (top, 1), (top, half),
      (top, half + 5)]
  fields.flatMap fun (e, m) => [Model.ofFields fmt false e m, Model.ofFields fmt true e m]

/-- One step of the splitmix64 generator: the output and the next state. -/
def splitmix (state : UInt64) : UInt64 × UInt64 :=
  let state := state + 0x9E3779B97F4A7C15
  let z := (state ^^^ (state >>> 30)) * 0xBF58476D1CE4E5B9
  let z := (z ^^^ (z >>> 27)) * 0x94D049BB133111EB
  (z ^^^ (z >>> 31), state)

/-- A random word. Half of the words are uniform and the others have an exponent near `near`. -/
def randomWord (fmt : FloatFormat) (near : Nat) : StateM UInt64 (Model fmt) := do
  let low ← modifyGet splitmix
  let high ← modifyGet splitmix
  let choice ← modifyGet splitmix
  let bits := high.toNat * 2 ^ 64 + low.toNat
  if choice &&& 1 == 0 then return Model.ofNatBits bits
  let spread := 2 * fmt.fracWidth + 8
  let exponent := near + (choice >>> 1).toNat % spread - spread / 2
  return Model.ofFields fmt (choice >>> 63 == 1) (min exponent (fmt.expAllOnesNat - 1)) bits

/-- Random operands of the six operations. The later operands are often close to the exponents
where cancellation, ties and partial underflow happen. -/
def randomCalls (fmt : FloatFormat) : StateM UInt64 (List (Call (Model fmt))) := do
  let x ← randomWord fmt (← modifyGet splitmix).toNat.succ
  let x := if Model.isFinite x then x else Model.ofNatBits (x.toNatBits / 2)
  let ex := Model.expField x
  let y ← randomWord fmt ex
  let inverse ← randomWord fmt (2 * fmt.exponentBias - ex)
  let tiny ← randomWord fmt (fmt.exponentBias - ex)
  let huge ← randomWord fmt (3 * fmt.exponentBias - ex)
  let z ← randomWord fmt (ex + Model.expField inverse - fmt.exponentBias)
  return [.add x y, .sub x y, .mul x inverse, .mul x tiny, .mul x huge, .div x y, .div x tiny,
    .sqrt x, .fma x inverse z, .fma x tiny (Model.ofNatBits (z.toNatBits % 2 ^ fmt.fracWidth))]


/-- Lower-case hexadecimal without prefix. -/
def hex (n : Nat) : String := String.ofList (Nat.toDigits 16 n)

/-- lean-hardware-float flags in the MXCSR bit order: IE DE ZE OE UE PE. -/
def flagBits (f : IEEEFloat.Flags) : Nat :=
  (if f.invalid then 1 else 0) + (if f.denormal then 2 else 0) + (if f.divByZero then 4 else 0) +
  (if f.overflow then 8 else 0) + (if f.underflow then 16 else 0) + (if f.precision then 32 else 0)

/-- The operation name and operand words of a call. -/
def opWords : Call (Model fmt) → String × List Nat
  | .add x y => ("add", [x.toNatBits, y.toNatBits])
  | .sub x y => ("sub", [x.toNatBits, y.toNatBits])
  | .mul x y => ("mul", [x.toNatBits, y.toNatBits])
  | .div x y => ("div", [x.toNatBits, y.toNatBits])
  | .sqrt x => ("sqrt", [x.toNatBits])
  | .fma x y z => ("fma", [x.toNatBits, y.toNatBits, z.toNatBits])

/-- One row: format, hardware mode, op, operands, FloatLib bits and status (IE ZE OE UE PE in MXCSR
positions), lean-hardware-float bits and flags, and whether `CallAgrees` holds. -/
def row (fmtName : String) (hw : Hardware fmt) (call : Call (Model fmt)) : String :=
  let (op, ws) := opWords call
  let o := call.outcome hw.mode
  let s := o.status
  let st := (if s.invalid then 1 else 0) + (if s.divideByZero then 4 else 0) +
    (if s.overflow then 8 else 0) + (if s.underflow then 16 else 0) + (if s.inexact then 32 else 0)
  let r := hw.run call
  let ag := if decide (CallAgrees hw.tininess hw.zeroInfInvalid hw.mode r call) then 1 else 0
  s!"{fmtName}\t{hw.name}\t{op}\t{",".intercalate (ws.map hex)}\t{hex o.value.toNatBits}\t{hex st}\t{hex r.1.toNat}\t{hex (flagBits r.2)}\t{ag}"

/-- Write the rows of one format: the first `take` boundary words (all of them when `take` is 0)
and `count` random rounds from `seed`, as `hardwareFloatCheck` draws them. -/
def dumpFormat (fmt : FloatFormat) (fmtName : String) (hardware : List (Hardware fmt))
    (take count : Nat) (seed : UInt64) (out : IO.FS.Stream) : IO Unit := do
  let all := boundaryWords fmt
  let words := if take == 0 then all else all.take take
  let emit (call : Call (Model fmt)) : IO Unit := do
    for hw in hardware do out.putStrLn (row fmtName hw call)
  for x in words do
    emit (.sqrt x)
    for y in words do
      for call in [Call.add x y, .sub x y, .mul x y, .div x y] do emit call
      for z in words do emit (.fma x y z)
  let mut state := seed
  for _ in [0:count] do
    let (calls, next) := randomCalls fmt state
    state := next
    for call in calls do emit call

/-- The binary16 tables of `hardwareFloatCheck`. -/
def hw16 : List (Hardware .binary16) := x86 x86Reference ++ aarch64 fun env => aarch64F16 env

/-- The binary32 tables of `hardwareFloatCheck`. -/
def hw32 : List (Hardware .binary32) := (x86 fun rm => x86F32 rm) ++ aarch64 fun env => aarch64F32 env

/-- The binary64 tables of `hardwareFloatCheck`. -/
def hw64 : List (Hardware .binary64) := (x86 fun rm => x86F64 rm) ++ aarch64 fun env => aarch64F64 env

/-- `rowDump FORMAT TAKE COUNT SEED`: FORMAT is binary16, binary32, binary64 or x87. -/
def run (args : List String) : IO UInt32 := do
  let out ← IO.getStdout
  let take := (args[1]?.bind String.toNat?).getD 0
  let count := (args[2]?.bind String.toNat?).getD 2000
  let seed := UInt64.ofNat ((args[3]?.bind String.toNat?).getD 1)
  match args[0]? with
  | some "binary16" => dumpFormat .binary16 "binary16" hw16 take count seed out
  | some "binary32" => dumpFormat .binary32 "binary32" hw32 take count seed out
  | some "binary64" => dumpFormat .binary64 "binary64" hw64 take count seed out
  | some "x87" => dumpFormat x87Extended "x87" x87 take count seed out
  | _ =>
    IO.eprintln "usage: rowDump binary16|binary32|binary64|x87 TAKE COUNT SEED"
    return 2
  out.flush
  return 0

end FloatLib.HardwareFloat.RowDump

/-- Entry point. -/
public def main (args : List String) : IO UInt32 :=
  FloatLib.HardwareFloat.RowDump.run args
