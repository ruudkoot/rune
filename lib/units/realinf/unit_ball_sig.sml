(* Certified arbitrary-precision midpoint-radius ball (`RealBall.t`) and
   demand-driven exact real (`RealInf.t`) physical quantities over
   `lib/units`, `lib/rational`, and `lib/math/realinf`.

   Evaluates symbolic `(Rational.t * pi^p)` conversion factors at arbitrary
   bit precision using certified `RealConst.pi` enclosures and wraps CODATA
   2022 constants as rigorous `[value +/- stdUnc]` balls.

   Area: Science and engineering *)
signature UNIT_BALL =
sig
  (* Certified linear physical quantity enclosing true value in `RealBall.t` with `Unit.t`. *)
  type t

  (* Certified affine absolute-scale point enclosing true coordinate in `RealBall.t`. *)
  type point

  (* Demand-driven exact real physical quantity backed by `RealInf.t`. *)
  type real_inf_qty

  (* ---- Construction & CODATA Enclosures ---- *)

  (* `make (b, u)` wraps `RealBall.t` `b` with linear unit `u`. *)
  val make : RealBall.t * Unit.t -> t

  (* `fromMidRad {mid, rad, unit}` constructs `[mid +/- rad] unit`. *)
  val fromMidRad : {mid : BigFloat.t, rad : Mag.t, unit : Unit.t} -> t

  (* `fromQuantity q` wraps IEEE-754 `Quantity.t` as an exact binary64 ball. *)
  val fromQuantity : Quantity.t -> t

  (* `fromExact {prec} q` encloses exact rational `ExactQuantity.t` at `prec` bits. *)
  val fromExact : {prec : int} -> ExactQuantity.t -> t

  (* `fromUncertain {prec, k} q` constructs a certified ball `[value +/- k * stdUnc]` enclosing `q`. *)
  val fromUncertain : {prec : int, k : real} -> UncertainQuantity.t -> t

  (* `fromCodata {prec, k} entry` encloses a CODATA 2022 / IAU 2015 constant at `prec` bits.

     Uses `k`-sigma radius for measured constants and a tight certified enclosure for exact `pi`-dependent constants. *)
  val fromCodata : {prec : int, k : real} -> PhysConst.const_entry -> t

  (* `ball q` extracts the underlying `RealBall.t`. *)
  val ball : t -> RealBall.t

  (* `mid q` returns the `BigFloat.t` midpoint of `q`. *)
  val mid : t -> BigFloat.t

  (* `rad q` returns the `Mag.t` error radius of `q`. *)
  val rad : t -> Mag.t

  (* `unit q` returns the `Unit.t` of `q`. *)
  val unit : t -> Unit.t

  (* `dimension q` returns `Unit.dimension (unit q)`. *)
  val dimension : t -> Dimension.t

  (* ---- Precision-Controlled Certified Conversions & Arithmetic ---- *)

  (* `evalFactor {prec} f` evaluates exact symbolic `(rat * pi^p)` or empirical `Unit.factor` to a certified `RealBall.t` at `prec` bits. *)
  val evalFactor : {prec : int} -> Unit.factor -> RealBall.t

  (* `to {prec} (q, dst)` converts `q` to `dst` at `prec` bits with guaranteed rigorous error propagation. *)
  val to : {prec : int} -> t * Unit.t -> t

  (* `toBase {prec} (reg, q)` converts `q` to coherent base units of `reg` at `prec` bits. *)
  val toBase : {prec : int} -> UnitRegistry.t * t -> t

  (* `add {prec} (a, b)` converts `b` to `unit a` and computes certified `a + b`. *)
  val add : {prec : int} -> t * t -> t

  (* `sub {prec} (a, b)` converts `b` to `unit a` and computes certified `a - b`. *)
  val sub : {prec : int} -> t * t -> t

  (* `mul {prec} (a, b)` computes certified `a * b` in `Unit.mul (unit a, unit b)`. *)
  val mul : {prec : int} -> t * t -> t

  (* `divOp {prec} (a, b)` computes certified `a / b` in `Unit.divOp (unit a, unit b)`. *)
  val divOp : {prec : int} -> t * t -> t

  (* `neg q` negates `q` exactly. *)
  val neg : t -> t

  (* `abs q` computes certified `|q|`. *)
  val abs : t -> t

  (* `pow {prec} (q, n)` computes certified `q^n`. *)
  val pow : {prec : int} -> t * int -> t

  (* `sqrt {prec} q` computes certified `sqrt(q)` halving unit exponents. *)
  val sqrt : {prec : int} -> t -> t

  (* `sin {prec} q` computes certified `sin(q)` verifying angular or plain dimensionless unit. *)
  val sin : {prec : int} -> t -> t

  (* `cos {prec} q` computes certified `cos(q)` verifying angular or plain dimensionless unit. *)
  val cos : {prec : int} -> t -> t

  (* `exp {prec} q` computes certified `exp(q)` verifying plain dimensionless unit. *)
  val exp : {prec : int} -> t -> t

  (* `ln {prec} q` computes certified `ln(q)` verifying plain dimensionless unit. *)
  val ln : {prec : int} -> t -> t

  (* `lt {prec} (a, b)` returns a three-valued certified comparison `a < b` after converting `b` to `unit a`. *)
  val lt : {prec : int} -> t * t -> RealBall.tri

  (* ---- Certified Affine Points ---- *)

  (* `point (b, u)` constructs a certified affine point in unit `u`. *)
  val point : RealBall.t * Unit.t -> point

  (* `pointBall p` returns the underlying `RealBall.t`. *)
  val pointBall : point -> RealBall.t

  (* `pointUnit p` returns the `Unit.t` of `p`. *)
  val pointUnit : point -> Unit.t

  (* `pointTo {prec} (p, dst)` converts certified affine point `p` to `dst` at `prec` bits. *)
  val pointTo : {prec : int} -> point * Unit.t -> point

  (* `pointAdd {prec} (p, d)` shifts certified point `p` by certified delta `d`. *)
  val pointAdd : {prec : int} -> point * t -> point

  (* `pointSub {prec} (p1, p2)` computes certified displacement `p1 - p2`. *)
  val pointSub : {prec : int} -> point * point -> t

  (* ---- Demand-Driven Exact Real Quantities (`RealInf.t`) ---- *)

  (* `makeRealInf (x, u)` wraps exact real `x` with linear unit `u`. *)
  val makeRealInf : RealInf.t * Unit.t -> real_inf_qty

  (* `realInfValue q` extracts `RealInf.t` from `q`. *)
  val realInfValue : real_inf_qty -> RealInf.t

  (* `realInfUnit q` extracts `Unit.t` from `q`. *)
  val realInfUnit : real_inf_qty -> Unit.t

  (* `realInfTo (q, dst)` converts exact real quantity `q` to `dst` symbolically using exact `RealInf.pi`. *)
  val realInfTo : real_inf_qty * Unit.t -> real_inf_qty

  (* `realInfToBall {prec} q` evaluates `q` to a certified `UnitBall.t` at `prec` bits. *)
  val realInfToBall : {prec : int} -> real_inf_qty -> t

  (* `formatBall {mode, digits} q` formats `q` as a certified ball string followed by its unit symbol. *)
  val formatBall : {mode : RealBall.fmt_mode, digits : int} -> t -> string
end