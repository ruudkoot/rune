(* GUM (Guide to the Expression of Uncertainty in Measurement) linear Gaussian
   uncertainty propagation for physical quantities with full correlation and
   covariance tracking via unique independent variable sensitivities.

   Tracks first-order partial derivatives with respect to independent source
   variable IDs so self-cancellations (`x - x = 0 +/- 0`, `x / x = 1 +/- 0`)
   and correlated derived expressions propagate exact linear covariance.

   Area: Science and engineering *)
signature UNCERTAIN_QUANTITY =
sig
  (* Unique identifier of an underlying independent random error source. *)
  eqtype var_id

  (* Linear/relative uncertain quantity carrying nominal value, sensitivity map, and `Unit.t`. *)
  type t

  (* Affine absolute-scale uncertain point (e.g., `20.0 +/- 0.1 degC`). *)
  type point

  (* ---- Construction & Correlated Inputs ---- *)

  (* `exact (v, u)` creates a zero-uncertainty linear quantity `v +/- 0` in unit `u`. *)
  val exact : real * Unit.t -> t

  (* `fromValUnc {value, stdUnc, unit, tag}` constructs a fresh independent uncertain quantity with 1-sigma `stdUnc >= 0`. *)
  val fromValUnc : {
    value : real,
    stdUnc : real,
    unit : Unit.t,
    tag : string option
  } -> t

  (* `fromRelUnc {value, relUnc, unit, tag}` constructs a fresh independent uncertain quantity with relative 1-sigma uncertainty `relUnc >= 0`. *)
  val fromRelUnc : {
    value : real,
    relUnc : real,
    unit : Unit.t,
    tag : string option
  } -> t

  (* `fromCorrelated {means, covMatrix, units, tags}` constructs jointly correlated quantities from a symmetric PSD covariance matrix via Cholesky decomposition. *)
  val fromCorrelated : {
    means : real vector,
    covMatrix : real vector vector,
    units : Unit.t vector,
    tags : string option vector
  } -> t vector

  (* `fromQuantity q` lifts a deterministic `Quantity.t` with zero uncertainty. *)
  val fromQuantity : Quantity.t -> t

  (* `fromExact q` lifts an `ExactQuantity.t` with zero uncertainty. *)
  val fromExact : ExactQuantity.t -> t

  (* ---- Inspection & Statistics ---- *)

  (* `value q` returns the nominal central value of `q` in `unit q`. *)
  val value : t -> real

  (* `stdUnc q` returns the combined 1-sigma standard uncertainty `u(q) >= 0` in `unit q`. *)
  val stdUnc : t -> real

  (* `variance q` returns `stdUnc q ^ 2` in `(unit q)^2`. *)
  val variance : t -> real

  (* `relUnc q` returns `stdUnc q / |value q|`, or `NONE` when `value q = 0.0`. *)
  val relUnc : t -> real option

  (* `unit q` returns the `Unit.t` of `q`. *)
  val unit : t -> Unit.t

  (* `dimension q` returns `Unit.dimension (unit q)`. *)
  val dimension : t -> Dimension.t

  (* `isExact q` returns `true` iff `stdUnc q = 0.0`. *)
  val isExact : t -> bool

  (* `toQuantity q` drops the uncertainty component and returns nominal `Quantity.t`. *)
  val toQuantity : t -> Quantity.t

  (* `contributions q` returns each source variable's `(var_id, tag, signedSensitivity)` contribution to `q`. *)
  val contributions : t -> (var_id * string option * real) list

  (* `covariance (a, b)` returns the linear covariance `Cov(a, b)` in units `unit a * unit b`. *)
  val covariance : t * t -> real

  (* `correlation (a, b)` returns the Pearson correlation coefficient in `[-1, 1]`, or `NONE` if either quantity is exact. *)
  val correlation : t * t -> real option

  (* `coverageInterval {k} q` returns `(value q - k * stdUnc q, value q + k * stdUnc q)` for coverage factor `k > 0`. *)
  val coverageInterval : {k : real} -> t -> real * real

  (* ---- Conversions (Propagating Empirical Factor Uncertainties) ---- *)

  (* `to (q, dst)` converts `q` to `dst`, automatically propagating empirical conversion-factor standard uncertainty when present. *)
  val to : t * Unit.t -> t

  (* `toWith policy (q, dst)` converts `q` to `dst` under `policy`. *)
  val toWith : UnitConvert.policy -> t * Unit.t -> t

  (* `toBase (reg, q)` converts `q` to coherent base units of `reg`. *)
  val toBase : UnitRegistry.t * t -> t

  (* `toCompact {binary} q` selects an SI or IEC prefix keeping `|value|` compact. *)
  val toCompact : {binary : bool} -> t -> t

  (* ---- Correlated Arithmetic & Elementary Functions ---- *)

  (* `add (a, b)` computes `a + b` preserving cross-correlations. *)
  val add : t * t -> t

  (* `sub (a, b)` computes `a - b` preserving exact self-cancellation (`x - x = 0 +/- 0`). *)
  val sub : t * t -> t

  (* `mul (a, b)` computes `a * b` with linear sensitivity propagation. *)
  val mul : t * t -> t

  (* `divOp (a, b)` computes `a / b` preserving exact self-cancellation (`x / x = 1 +/- 0`). *)
  val divOp : t * t -> t

  (* `scale (k, q)` multiplies `q` by exact dimensionless scalar `k`. *)
  val scale : real * t -> t

  (* `neg q` returns `-q`. *)
  val neg : t -> t

  (* `abs q` returns `|q|`. *)
  val abs : t -> t

  (* `inv q` returns `1 / q`. *)
  val inv : t -> t

  (* `pow (q, n)` raises `q` to exact integer power `n`. *)
  val pow : t * int -> t

  (* `powRat (q, r)` raises `q` to exact rational power `r`. *)
  val powRat : t * Rational.t -> t

  (* `sqrt q` computes `q^(1/2)` with linear error propagation. *)
  val sqrt : t -> t

  (* `cbrt q` computes `q^(1/3)` with linear error propagation. *)
  val cbrt : t -> t

  (* `sin q` computes `sin(q)` for an angular or plain dimensionless uncertain quantity. *)
  val sin : t -> t

  (* `cos q` computes `cos(q)` for an angular or plain dimensionless uncertain quantity. *)
  val cos : t -> t

  (* `tan q` computes `tan(q)` for an angular or plain dimensionless uncertain quantity. *)
  val tan : t -> t

  (* `exp q` computes `exp(q)` for a plain dimensionless uncertain quantity. *)
  val exp : t -> t

  (* `ln q` computes `ln(q)` for a positive plain dimensionless uncertain quantity. *)
  val ln : t -> t

  (* `log10 q` computes `log10(q)` for a positive plain dimensionless uncertain quantity. *)
  val log10 : t -> t

  (* ---- Affine Uncertain Points ---- *)

  (* `point {value, stdUnc, unit, tag}` constructs an absolute-scale uncertain point (e.g., `25.0 +/- 0.2 degC`). *)
  val point : {
    value : real,
    stdUnc : real,
    unit : Unit.t,
    tag : string option
  } -> point

  (* `pointValue p` returns the nominal coordinate of `p`. *)
  val pointValue : point -> real

  (* `pointStdUnc p` returns the 1-sigma standard uncertainty of `p`. *)
  val pointStdUnc : point -> real

  (* `pointUnit p` returns the `Unit.t` of `p`. *)
  val pointUnit : point -> Unit.t

  (* `pointTo (p, dst)` converts uncertain absolute point `p` to `dst`. *)
  val pointTo : point * Unit.t -> point

  (* `pointAdd (p, d)` shifts uncertain absolute point `p` by uncertain delta `d`. *)
  val pointAdd : point * t -> point

  (* `pointSub (p1, p2)` computes the correlated uncertain displacement `p1 - p2`. *)
  val pointSub : point * point -> t

  (* ---- Metrological Formatting ---- *)

  (* `formatParen {uncDigits} q` formats `q` in concise PDG/CODATA parenthesis notation (e.g., `"1.234(56) m/s"`). *)
  val formatParen : {uncDigits : int} -> t -> string

  (* `formatPlusMinus {ascii, sigDigits} q` formats `q` as `value +/- unc unit` (or UTF-8 plus-minus when `ascii = false`). *)
  val formatPlusMinus : {ascii : bool, sigDigits : int} -> t -> string
end
