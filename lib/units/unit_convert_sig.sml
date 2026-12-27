(* Unit conversion planning and execution across linear, affine, and non-linear
   scales, plus simplification, auto-prefixing, and mixed-unit decomposition.

   Supports linear, affine (Point vs Delta), logarithmic, UCUM special, and
   context-equivalent conversions, smart simplification, system conversion,
   and mixed-unit decomposition/composition.

   Area: Science and engineering *)
signature UNIT_CONVERT =
sig
  (* Compiled conversion plan between two compatible units. *)
  datatype conversion_plan =
      ConvLinear of {scale : Unit.factor}                                 (* `y = scale * x`. *)
    | ConvAffine of {scale : Unit.factor, offset : Unit.factor}           (* `y = scale * x + offset`. *)
    | ConvNonLinear of {forward : real -> real, inverse : real -> real}   (* General monotone non-linear transform. *)

  (* Policy governing quantity-kind checking and optional equivalency context during conversion. *)
  type policy = {
    kindPolicy : Dimension.kind_policy,
    context : UnitRegistry.context option
  }

  (* Default safe policy (`kindPolicy = Dimension.StrictKinds`, `context = NONE`). *)
  val defaultPolicy : policy

  (* Permissive policy ignoring ISO 80000 quantity kinds (`kindPolicy = Dimension.IgnoreKinds`, `context = NONE`). *)
  val ignoreKindsPolicy : policy

  (* `withContext ctx` returns a `StrictKinds` policy enabling equivalency context `ctx`. *)
  val withContext : UnitRegistry.context -> policy

  (* ---- Planning & Raw Conversions ---- *)

  (* `plan {src, dst, policy}` computes a `conversion_plan` from `src` to `dst`; raises `UnitError.Error` if incompatible. *)
  val plan : {src : Unit.t, dst : Unit.t, policy : policy} -> conversion_plan

  (* `canConvert {src, dst, policy}` returns `true` iff a valid conversion exists from `src` to `dst` under `policy`. *)
  val canConvert : {src : Unit.t, dst : Unit.t, policy : policy} -> bool

  (* `convertReal {src, dst, value}` converts an absolute/linear IEEE-754 `value` from `src` to `dst` under `defaultPolicy`. *)
  val convertReal : {src : Unit.t, dst : Unit.t, value : real} -> real

  (* `convertRealWith policy {src, dst, value}` converts `value` from `src` to `dst` under `policy`. *)
  val convertRealWith : policy -> {src : Unit.t, dst : Unit.t, value : real} -> real

  (* `convertRealDelta {src, dst, delta}` converts a relative/delta value between linear or affine units (ignoring zero offsets). *)
  val convertRealDelta : {src : Unit.t, dst : Unit.t, delta : real} -> real

  (* `convertRationalOpt {src, dst, value}` converts an exact `Rational.t` between exact linear or affine units, returning `NONE` if irrational or empirical. *)
  val convertRationalOpt : {src : Unit.t, dst : Unit.t, value : Rational.t} -> Rational.t option

  (* `convertRationalDeltaOpt {src, dst, delta}` converts an exact `Rational.t` delta between exact linear or affine units. *)
  val convertRationalDeltaOpt : {src : Unit.t, dst : Unit.t, delta : Rational.t} -> Rational.t option

  (* ---- Simplification, Auto-Prefixing & Unit Systems ---- *)

  (* `toBaseUnit (reg, u)` returns the coherent SI base compound unit corresponding to `Unit.dimension u`. *)
  val toBaseUnit : UnitRegistry.t * Unit.t -> Unit.t

  (* `toReducedUnit u` cancels commensurate duplicate terms inside `u` (e.g., `m * km / cm` -> `m` with scale factor). *)
  val toReducedUnit : Unit.t -> {scale : Unit.factor, unit : Unit.t}

  (* `toPreferredUnit (reg, u)` chooses the registered preferred unit in `reg` for `Unit.dimension u` (e.g., `kg*m^2/s^2` -> `J`), if any. *)
  val toPreferredUnit : UnitRegistry.t * Unit.t -> Unit.t option

  (* `toCompactPrefix {value, unit, binary}` selects an SI (or IEC binary when `binary = true`) prefix keeping `|scaled|` in `[1, 1000)` (or `[1, 1024)`). *)
  val toCompactPrefix : {value : real, unit : Unit.t, binary : bool} -> {value : real, unit : Unit.t}

  (* `inSystem (reg, sys, u)` computes the target unit for `Unit.dimension u` expressed in coherent units of `sys`. *)
  val inSystem : UnitRegistry.t * UnitRegistry.system * Unit.t -> Unit.t

  (* ---- Compound Mixed-Unit Decomposition & Composition ---- *)

  (* `decomposeReal {value, src, targets}` decomposes `value` in `src` greedily across descending `targets` (e.g., `1.82 m` -> `[(5.0, ft), (11.6535, in)]`). *)
  val decomposeReal : {value : real, src : Unit.t, targets : Unit.t list} -> (real * Unit.t) list

  (* `composeReal {parts, dst}` sums mixed-unit `parts` and converts the total into `dst`. *)
  val composeReal : {parts : (real * Unit.t) list, dst : Unit.t} -> real

  (* `decomposeRational {value, src, targets}` performs exact integer-quotient greedy decomposition with an exact rational remainder in the final unit. *)
  val decomposeRational : {value : Rational.t, src : Unit.t, targets : Unit.t list} -> (Rational.t * Unit.t) list

  (* `composeRational {parts, dst}` sums exact mixed-unit `parts` into `dst`.

     Raises: `UnitError.Error` (`NonExactConversion`) if any factor is irrational or empirical. *)
  val composeRational : {parts : (Rational.t * Unit.t) list, dst : Unit.t} -> Rational.t
end
