(* Rigorous real midpoint-radius ball arithmetic `[mid - rad, mid + rad]`,
   modeled on Fredrik Johansson's Arb (`arb_t`).

   Every operation propagates rounding and input uncertainties upward into
   `rad : Mag.t` so the true mathematical value is guaranteed to lie inside the
   returned ball.

   Area: Mathematics, time, and finance

   Equivalents: FLINT `arb_t`. *)
signature REAL_BALL =
sig
  (* ---- Types ---- *)

  (* Certified real enclosure `[mid - rad, mid + rad]`. *)
  type t

  (* Honest three-valued truth value for ball predicates. *)
  datatype tri =
      SurelyTrue  (* Holds for every real point in the input ball(s). *)
    | SurelyFalse (* Fails for every real point in the input ball(s). *)
    | Unknown     (* Overlapping balls or indeterminate values prevent a proof. *)

  (* Formatting style for `RealBall.toString`. *)
  datatype fmt_mode =
      FmtBall     (* Midpoint-radius notation `[3.14159 +/- 4.2e-6]`. *)
    | FmtMidpoint (* Certified decimal digits matching the ball accuracy. *)
    | FmtInterval (* Lower-upper interval notation `[3.14158, 3.14160]`. *)

  (* ---- Constants and constructors ---- *)

  (* Exact ball `[0 +/- 0]`. *)
  val zero : t

  (* Exact ball `[1 +/- 0]`. *)
  val one : t

  (* Exact ball `[-1 +/- 0]`. *)
  val negOne : t

  (* Exact positive infinity `[+inf +/- 0]`. *)
  val posInf : t

  (* Exact negative infinity `[-inf +/- 0]`. *)
  val negInf : t

  (* Indeterminate ball `[NaN +/- inf]` containing all extended reals. *)
  val indeterminate : t

  (* `fromInt n` constructs the exact ball `[n +/- 0]`.

     Example: `isExact (fromInt 7) andalso isPositive (fromInt 7)` *)
  val fromInt : int -> t

  (* `fromIntInf n` constructs the exact ball `[n +/- 0]`. *)
  val fromIntInf : IntInf.int -> t

  (* `fromBigFloat x` constructs the exact ball `[x +/- 0]`. *)
  val fromBigFloat : BigFloat.t -> t

  (* `fromRealExact x` converts IEEE-754 binary64 `x` losslessly to a ball (`indeterminate` for `NaN`). *)
  val fromRealExact : real -> t

  (* `fromMidRad (mid, rad)` constructs `[mid +/- rad]`, returning `indeterminate` if `mid` is `NaN`. *)
  val fromMidRad : BigFloat.t * Mag.t -> t

  (* `fromRational prec q` constructs a certified ball enclosing exact rational `q` at `prec` bits. *)
  val fromRational : int -> Rational.t -> t

  (* `fromInterval prec (lo, hi)` constructs the tightest ball at `prec` bits enclosing `[lo, hi]`. *)
  val fromInterval : int -> BigFloat.t * BigFloat.t -> t

  (* `fromString prec s` parses a decimal literal, `[m +/- r]`, or `(m +/- r)` / UTF-8 plus-minus ball into an enclosing ball. *)
  val fromString : int -> string -> t option

  (* ---- Inspection and containment ---- *)

  (* `mid x` returns the midpoint of `x`. *)
  val mid : t -> BigFloat.t

  (* `rad x` returns the error radius of `x`. *)
  val rad : t -> Mag.t

  (* `lower prec x` returns a `BigFloat.t` lower bound `<= mid x - rad x` rounded downward. *)
  val lower : int -> t -> BigFloat.t

  (* `upper prec x` returns a `BigFloat.t` upper bound `>= mid x + rad x` rounded upward. *)
  val upper : int -> t -> BigFloat.t

  (* `isExact x` returns `true` iff `rad x` is zero and `mid x` is not `NaN`. *)
  val isExact : t -> bool

  (* `isFinite x` returns `true` iff `mid x` and `rad x` are both finite. *)
  val isFinite : t -> bool

  (* `isZero x` returns `true` iff `x` is the exact zero ball `[0 +/- 0]`. *)
  val isZero : t -> bool

  (* `isNonzero x` returns `true` iff `0` is strictly outside `x`. *)
  val isNonzero : t -> bool

  (* `isPositive x` returns `true` iff every point of `x` is strictly positive. *)
  val isPositive : t -> bool

  (* `isNegative x` returns `true` iff every point of `x` is strictly negative. *)
  val isNegative : t -> bool

  (* `isNonNegative x` returns `true` iff every point of `x` is `>= 0`. *)
  val isNonNegative : t -> bool

  (* `isNonPositive x` returns `true` iff every point of `x` is `<= 0`. *)
  val isNonPositive : t -> bool

  (* `containsZero x` returns `true` iff `0` belongs to `x`. *)
  val containsZero : t -> bool

  (* `containsInt (x, n)` returns `true` iff integer `n` belongs to `x`. *)
  val containsInt : t * IntInf.int -> bool

  (* `containsBigFloat (x, a)` returns `true` iff exact dyadic `a` belongs to `x`. *)
  val containsBigFloat : t * BigFloat.t -> bool

  (* `contains (outer, inner)` returns `true` iff every point of `inner` belongs to `outer`. *)
  val contains : t * t -> bool

  (* `overlaps (x, y)` returns `true` iff `x` and `y` share at least one point. *)
  val overlaps : t * t -> bool

  (* `relAccuracyBits x` returns certified relative accuracy bits (`~maxInt` if `0` is contained, exact large if exact). *)
  val relAccuracyBits : t -> int

  (* `absAccuracyBits x` returns certified absolute accuracy `-ceil (log2 (rad x))` if `rad x > 0`. *)
  val absAccuracyBits : t -> int option

  (* `trim x` strips trailing midpoint bits well below `rad x` while preserving strict containment. *)
  val trim : t -> t

  (* `addError (x, err)` widens `rad x` upward by `err`. *)
  val addError : t * Mag.t -> t

  (* `addError2Exp (x, e)` widens `rad x` upward by `2^e`. *)
  val addError2Exp : t * IntInf.int -> t

  (* ---- Certified three-valued comparisons ---- *)

  (* `compare (x, y)` returns `SOME ord` if every pair `(a, b) in x * y` has order `ord`, else `NONE`. *)
  val compare : t * t -> order option

  (* `lt (x, y)` returns `SurelyTrue` if `x < y`, `SurelyFalse` if `x >= y`, else `Unknown`. *)
  val lt : t * t -> tri

  (* `le (x, y)` returns `SurelyTrue` if `x <= y`, `SurelyFalse` if `x > y`, else `Unknown`. *)
  val le : t * t -> tri

  (* `gt (x, y)` returns `SurelyTrue` if `x > y`, `SurelyFalse` if `x <= y`, else `Unknown`. *)
  val gt : t * t -> tri

  (* `ge (x, y)` returns `SurelyTrue` if `x >= y`, `SurelyFalse` if `x < y`, else `Unknown`. *)
  val ge : t * t -> tri

  (* `eq (x, y)` returns `SurelyTrue` iff both are exact and equal, `SurelyFalse` if disjoint, else `Unknown`. *)
  val eq : t * t -> tri

  (* `ne (x, y)` returns `SurelyTrue` if disjoint, `SurelyFalse` if both exact and equal, else `Unknown`. *)
  val ne : t * t -> tri

  (* `provablyLt (x, y)` returns `true` iff `lt (x, y) = SurelyTrue`. *)
  val provablyLt : t * t -> bool

  (* `provablyLe (x, y)` returns `true` iff `le (x, y) = SurelyTrue`. *)
  val provablyLe : t * t -> bool

  (* `provablyGt (x, y)` returns `true` iff `gt (x, y) = SurelyTrue`. *)
  val provablyGt : t * t -> bool

  (* `provablyGe (x, y)` returns `true` iff `ge (x, y) = SurelyTrue`. *)
  val provablyGe : t * t -> bool

  (* `provablyNe (x, y)` returns `true` iff `ne (x, y) = SurelyTrue`. *)
  val provablyNe : t * t -> bool

  (* ---- Certified arithmetic ---- *)

  (* `neg x` returns the exact negated ball `[-mid +/- rad]`. *)
  val neg : t -> t

  (* `abs x` returns a tight ball enclosing `{|a| : a in x}`. *)
  val abs : t -> t

  (* `mul2Exp (x, e)` scales both midpoint and radius by `2^e`. *)
  val mul2Exp : t * IntInf.int -> t

  (* `add prec (x, y)` computes a certified enclosure of `x + y` at `prec` bits. *)
  val add : int -> t * t -> t

  (* `sub prec (x, y)` computes a certified enclosure of `x - y` at `prec` bits. *)
  val sub : int -> t * t -> t

  (* `mul prec (x, y)` computes a certified enclosure of `x * y` at `prec` bits. *)
  val mul : int -> t * t -> t

  (* `divide prec (x, y)` computes a certified enclosure of `x / y` (`indeterminate` if `0 in y`). *)
  val divide : int -> t * t -> t

  (* `inv prec x` computes a certified enclosure of `1 / x` (`indeterminate` if `0 in x`). *)
  val inv : int -> t -> t

  (* `sqr prec x` computes a tight certified enclosure of `x^2` (always non-negative when finite). *)
  val sqr : int -> t -> t

  (* `sqrt prec x` computes a certified enclosure of `sqrt x` (`indeterminate` if `x` contains negatives). *)
  val sqrt : int -> t -> t

  (* `rsqrt prec x` computes a certified enclosure of `1 / sqrt x`. *)
  val rsqrt : int -> t -> t

  (* `cbrt prec x` computes a certified enclosure of the real cube root `x^(1/3)`. *)
  val cbrt : int -> t -> t

  (* `rootN prec (n, x)` computes a certified enclosure of the real `n`-th root (`n >= 1`).

     Raises: `MathError.Error` with `Domain` if `n < 1`. *)
  val rootN : int -> int * t -> t

  (* `powInt prec (x, n)` computes a certified enclosure of `x^n` for any integer `n`. *)
  val powInt : int -> t * IntInf.int -> t

  (* `hypot prec (x, y)` computes an overflow-safe certified enclosure of `sqrt (x^2 + y^2)`. *)
  val hypot : int -> t * t -> t

  (* `fma prec (a, b, c)` computes a certified enclosure of `a * b + c`. *)
  val fma : int -> t * t * t -> t

  (* `min prec (x, y)` computes a certified enclosure of `{min (a, b) : a in x, b in y}`. *)
  val min : int -> t * t -> t

  (* `max prec (x, y)` computes a certified enclosure of `{max (a, b) : a in x, b in y}`. *)
  val max : int -> t * t -> t

  (* `union prec (x, y)` returns the smallest ball at `prec` bits containing both `x` and `y`. *)
  val union : int -> t * t -> t

  (* `intersect prec (x, y)` returns `SOME b` enclosing `x cap y` if they overlap, else `NONE`. *)
  val intersect : int -> t * t -> t option

  (* `floor x` returns `SOME n` if every point of `x` has the same floor `n`, else `NONE`. *)
  val floor : t -> IntInf.int option

  (* `ceil x` returns `SOME n` if every point of `x` has the same ceiling `n`, else `NONE`. *)
  val ceil : t -> IntInf.int option

  (* `trunc x` returns `SOME n` if every point of `x` truncates to `n`, else `NONE`. *)
  val trunc : t -> IntInf.int option

  (* `roundInt x` returns `SOME n` if every point of `x` rounds to integer `n` (ties to even), else `NONE`. *)
  val roundInt : t -> IntInf.int option

  (* `toReal x` converts the midpoint of `x` to IEEE-754 binary64 (nearest-even). *)
  val toReal : t -> real

  (* ---- Formatting and adaptive precision ---- *)

  (* `toString {digits, mode} x` formats `x` using `mode` with up to `digits` decimal digits. *)
  val toString : {digits : int, mode : fmt_mode} -> t -> string

  (* `toBallString (digits, x)` formats `x` as `[mid +/- rad]` with `digits` midpoint digits. *)
  val toBallString : int * t -> string

  (* `toIntervalString (digits, x)` formats `x` as `[lo, hi]` rounded outward to `digits` digits. *)
  val toIntervalString : int * t -> string

  (* `pretty (digits, x)` builds a `Compiler.pretty` document for REPL display of `x`. *)
  val pretty : int * t -> Compiler.pretty

  (* `refine {initPrec, maxPrec} f ok` doubles precision from `initPrec` up to `maxPrec` until `ok (f p)` holds. *)
  val refine : {initPrec : int, maxPrec : int} -> (int -> t) -> (t -> bool) -> t option
end
