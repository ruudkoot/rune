(* Dynamically checked physical quantities parameterized over a scalar type
   `scalar`, separating linear/relative quantities (`t`) from affine
   absolute-scale points (`point`, such as `20 degC` vs `10 delta_degC`).

   Pre-instantiated as `Quantity` (`scalar = real`) and `ExactQuantity`
   (`scalar = Rational.t`), and available generically via `QuantityFn`.

   Area: Science and engineering *)
signature QUANTITY_POLY =
sig
  (* Underlying scalar numeric type. *)
  type scalar

  (* Linear or relative physical quantity pairing a `scalar` magnitude with a `Unit.t`. *)
  type t

  (* Affine absolute-scale point (e.g., `20 degC`, `68 degF`, `14.7 psig`) preventing meaningless point addition. *)
  type point

  (* ---- Linear Quantity Construction & Inspection ---- *)

  (* `make (v, u)` creates a linear quantity `v u`; raises `UnitError.Error` (`AffineScaleError`) if `u` is affine (use `point` or `Unit.deltaOf u`). *)
  val make : scalar * Unit.t -> t

  (* `scalar v` creates a plain dimensionless quantity `v * 1`. *)
  val scalar : scalar -> t

  (* `value q` returns the numeric magnitude of `q` in `unit q`. *)
  val value : t -> scalar

  (* `unit q` returns the `Unit.t` of `q`. *)
  val unit : t -> Unit.t

  (* `dimension q` returns `Unit.dimension (unit q)`. *)
  val dimension : t -> Dimension.t

  (* `stripKind q` returns `q` with its ISO 80000 quantity kind reset to `Dimension.KindPlain`. *)
  val stripKind : t -> t

  (* `castKind (k, q)` retags `q` with quantity kind `k`. *)
  val castKind : Dimension.quantity_kind * t -> t

  (* ---- Conversions & Simplification ---- *)

  (* `to (q, dst)` converts `q` into unit `dst` under `UnitConvert.defaultPolicy`. *)
  val to : t * Unit.t -> t

  (* `toWith policy (q, dst)` converts `q` into `dst` under `policy` (e.g., with a domain equivalency context or `IgnoreKinds`). *)
  val toWith : UnitConvert.policy -> t * Unit.t -> t

  (* `valueIn (q, dst)` returns the scalar magnitude of `q` converted to `dst`. *)
  val valueIn : t * Unit.t -> scalar

  (* `toBase (reg, q)` converts `q` into coherent base units of `reg`. *)
  val toBase : UnitRegistry.t * t -> t

  (* `toReduced q` simplifies commensurate duplicate unit terms in `q`. *)
  val toReduced : t -> t

  (* `toPreferred (reg, q)` converts `q` to the preferred display unit registered for its dimension, if any. *)
  val toPreferred : UnitRegistry.t * t -> t

  (* `toCompact {binary} q` selects an SI (or IEC binary) prefix keeping `|value|` in `[1, 1000)` (or `[1, 1024)`). *)
  val toCompact : {binary : bool} -> t -> t

  (* `inSystem (reg, sys, q)` converts `q` to coherent units of `sys`. *)
  val inSystem : UnitRegistry.t * UnitRegistry.system * t -> t

  (* ---- Arithmetic & Comparison ---- *)

  (* `add (a, b)` converts `b` to `unit a` and returns `a + b`; raises `UnitError.Error` on dimension or kind mismatch. *)
  val add : t * t -> t

  (* `sub (a, b)` converts `b` to `unit a` and returns `a - b`. *)
  val sub : t * t -> t

  (* `mul (a, b)` returns the physical product `a * b` with combined unit `Unit.mul (unit a, unit b)`. *)
  val mul : t * t -> t

  (* `divOp (a, b)` returns the physical quotient `a / b` with unit `Unit.divOp (unit a, unit b)`. *)
  val divOp : t * t -> t

  (* `scale (k, q)` multiplies the magnitude of `q` by dimensionless scalar `k`. *)
  val scale : scalar * t -> t

  (* `neg q` returns `-q`. *)
  val neg : t -> t

  (* `abs q` returns `|q|`. *)
  val abs : t -> t

  (* `inv q` returns `1 / q`. *)
  val inv : t -> t

  (* `pow (q, n)` raises `q` to integer power `n`. *)
  val pow : t * int -> t

  (* `powRat (q, r)` raises `q` to exact rational power `r`. *)
  val powRat : t * Rational.t -> t

  (* `sqrt q` computes `q^(1/2)`, halving every dimension exponent. *)
  val sqrt : t -> t

  (* `cbrt q` computes `q^(1/3)`, dividing every dimension exponent by `3`. *)
  val cbrt : t -> t

  (* `compare (a, b)` converts `b` to `unit a` and compares magnitudes. *)
  val compare : t * t -> order

  (* `equal (a, b)` returns `true` iff `a` and `b` are compatible and have equal converted magnitudes. *)
  val equal : t * t -> bool

  (* `close {relTol, absTol} (a, b)` checks whether compatible quantities `a` and `b` agree within relative and absolute tolerances in `unit a`. *)
  val close : {relTol : real, absTol : real} -> t * t -> bool

  (* `min (a, b)` returns the smaller of compatible quantities `a` and `b`. *)
  val min : t * t -> t

  (* `max (a, b)` returns the larger of compatible quantities `a` and `b`. *)
  val max : t * t -> t

  (* ---- Dimension-Checked Elementary Functions ---- *)

  (* `sin q` computes `sin(q)` after verifying `q` has `KindAngle` or `KindPlain` dimensionless unit and converting to radians. *)
  val sin : t -> t

  (* `cos q` computes `cos(q)` for an angular or plain dimensionless quantity `q`. *)
  val cos : t -> t

  (* `tan q` computes `tan(q)` for an angular or plain dimensionless quantity `q`. *)
  val tan : t -> t

  (* `asin q` computes `asin(q)` as a `KindAngle` quantity in radians after verifying `q` is plain dimensionless. *)
  val asin : t -> t

  (* `acos q` computes `acos(q)` as a `KindAngle` quantity in radians. *)
  val acos : t -> t

  (* `atan q` computes `atan(q)` as a `KindAngle` quantity in radians. *)
  val atan : t -> t

  (* `atan2 (y, x)` computes `atan2(y, x)` in radians after verifying `y` and `x` have compatible dimensions. *)
  val atan2 : t * t -> t

  (* `exp q` computes `exp(q)` after verifying `q` is plain dimensionless. *)
  val exp : t -> t

  (* `ln q` computes `ln(q)` after verifying `q` is plain dimensionless. *)
  val ln : t -> t

  (* `log10 q` computes `log10(q)` after verifying `q` is plain dimensionless. *)
  val log10 : t -> t

  (* ---- Affine Absolute Points vs Relative Deltas ---- *)

  (* `point (v, u)` constructs an absolute-scale `point` in linear or affine unit `u` (e.g., `20.0 degC` or `293.15 K`). *)
  val point : scalar * Unit.t -> point

  (* `pointValue p` returns the numeric coordinate of `p` in `pointUnit p`. *)
  val pointValue : point -> scalar

  (* `pointUnit p` returns the `Unit.t` of `p`. *)
  val pointUnit : point -> Unit.t

  (* `pointTo (p, dst)` converts absolute point `p` to unit `dst`, applying scale and zero offset (e.g., `0 degC -> 32 degF -> 273.15 K`). *)
  val pointTo : point * Unit.t -> point

  (* `pointAdd (p, d)` shifts absolute point `p` by compatible linear/delta displacement `d` (e.g., `20 degC + 10 delta_degC = 30 degC`). *)
  val pointAdd : point * t -> point

  (* `pointSub (p1, p2)` computes the linear displacement `p1 - p2` in `Unit.deltaOf (pointUnit p1)` (e.g., `30 degC - 20 degC = 10 delta_degC`). *)
  val pointSub : point * point -> t

  (* `pointCompare (p1, p2)` compares compatible absolute points on a common scale. *)
  val pointCompare : point * point -> order

  (* `pointToLinear p` converts a point on a ratio scale (such as Kelvin) to a linear quantity; raises `AffineScaleError` on offset units such as `degC`. *)
  val pointToLinear : point -> t

  (* ---- Mixed-Unit Decomposition & Composition ---- *)

  (* `decompose (q, targets)` splits `q` across descending compatible `targets` (e.g., `m -> [ft, in]`). *)
  val decompose : t * Unit.t list -> t list

  (* `compose (parts, dst)` sums compatible mixed-unit `parts` into unit `dst`. *)
  val compose : t list * Unit.t -> t
end
