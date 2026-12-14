(* Full Scheme exact/inexact numeric tower, division operators, exact
   rationalize, R6RS/C99 Annex G complex branch cuts with `-0.0` preservation,
   shortest float formatting, numeric parsing, and fixnum/flonum/bitwise
   primitives (docs/plans/language/scheme.md, M7).

   Area: Languages *)
signature SCM_NUM =
sig
  (* Result of a numeric operation: either a computed value or `(errTag, message)`. *)
  datatype 'a num_res =
      NumOk of 'a
    | NumErr of string * string

  (* ---- Predicates ---- *)

  (* `isNumber v` tests whether `v` is a Scheme number. *)
  val isNumber : ScmVal.scm_val -> bool

  (* `isComplex v` tests whether `v` satisfies Scheme `complex?`. *)
  val isComplex : ScmVal.scm_val -> bool

  (* `isReal v` tests whether `v` satisfies Scheme `real?`. *)
  val isReal : ScmVal.scm_val -> bool

  (* `isRational v` tests whether `v` satisfies Scheme `rational?`. *)
  val isRational : ScmVal.scm_val -> bool

  (* `isInteger v` tests whether `v` satisfies Scheme `integer?`. *)
  val isInteger : ScmVal.scm_val -> bool

  (* `isRealValued v` tests whether `v` satisfies R6RS `real-valued?`. *)
  val isRealValued : ScmVal.scm_val -> bool

  (* `isRationalValued v` tests whether `v` satisfies R6RS `rational-valued?`. *)
  val isRationalValued : ScmVal.scm_val -> bool

  (* `isIntegerValued v` tests whether `v` satisfies R6RS `integer-valued?`. *)
  val isIntegerValued : ScmVal.scm_val -> bool

  (* `isExact v` tests whether number `v` is exact. *)
  val isExact : ScmVal.scm_val -> bool num_res

  (* `isInexact v` tests whether number `v` is inexact. *)
  val isInexact : ScmVal.scm_val -> bool num_res

  (* `isExactInteger v` tests whether `v` is an exact integer (`Fix` or `Big`). *)
  val isExactInteger : ScmVal.scm_val -> bool

  (* `isFixnum v` tests whether `v` is a Scheme fixnum (`Fix`). *)
  val isFixnum : ScmVal.scm_val -> bool

  (* `isFinite v` tests whether real or complex number `v` has finite components. *)
  val isFinite : ScmVal.scm_val -> bool num_res

  (* `isInfinite v` tests whether `v` has an infinite component. *)
  val isInfinite : ScmVal.scm_val -> bool num_res

  (* `isNan v` tests whether `v` has a NaN component. *)
  val isNan : ScmVal.scm_val -> bool num_res

  (* `isZero v` tests whether `v` is numerically equal to zero. *)
  val isZero : ScmVal.scm_val -> bool num_res

  (* `isPositive v` tests whether real number `v` is strictly greater than zero. *)
  val isPositive : ScmVal.scm_val -> bool num_res

  (* `isNegative v` tests whether real number `v` is strictly less than zero. *)
  val isNegative : ScmVal.scm_val -> bool num_res

  (* `isEven v` tests whether integer `v` is even. *)
  val isEven : ScmVal.scm_val -> bool num_res

  (* `isOdd v` tests whether integer `v` is odd. *)
  val isOdd : ScmVal.scm_val -> bool num_res

  (* ---- Arithmetic and comparisons ---- *)

  (* `add xs` returns the Scheme sum of `xs`. *)
  val add : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `sub xs` negates a singleton list or subtracts subsequent elements in `xs`. *)
  val sub : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `mul xs` returns the Scheme product of `xs`. *)
  val mul : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `op div xs` computes the reciprocal of a singleton or divides elements of `xs`. *)
  val div : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `abs v` returns the absolute value of real number `v`. *)
  val abs : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `square v` returns `v * v`. *)
  val square : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `min xs` returns the minimum of real numbers `xs` (inexact if any is inexact). *)
  val min : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `max xs` returns the maximum of real numbers `xs` (inexact if any is inexact). *)
  val max : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `gcd xs` returns the greatest common divisor of integers `xs`. *)
  val gcd : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `lcm xs` returns the least common multiple of integers `xs`. *)
  val lcm : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `expt (b, e)` computes `b` raised to the power `e`. *)
  val expt : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `numEq xs` tests numeric equality across all elements of `xs`. *)
  val numEq : ScmVal.scm_val list -> bool num_res

  (* `numLt xs` tests strictly increasing order across real numbers `xs`. *)
  val numLt : ScmVal.scm_val list -> bool num_res

  (* `numGt xs` tests strictly decreasing order across real numbers `xs`. *)
  val numGt : ScmVal.scm_val list -> bool num_res

  (* `numLe xs` tests non-decreasing order across real numbers `xs`. *)
  val numLe : ScmVal.scm_val list -> bool num_res

  (* `numGe xs` tests non-increasing order across real numbers `xs`. *)
  val numGe : ScmVal.scm_val list -> bool num_res

  (* `compareReal (a, b)` orders two finite real parts or returns `NONE` on NaN. *)
  val compareReal : ScmVal.real_num * ScmVal.real_num -> order option

  (* ---- Division, rounding, and exact-integer-sqrt ---- *)

  (* `quotient (n, m)` computes truncating integer quotient `truncate(n / m)`. *)
  val quotient : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `remainder (n, m)` computes truncating remainder matching `quotient`. *)
  val remainder : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `modulo (n, m)` computes floor remainder matching the sign of `m`. *)
  val modulo : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `divAndMod (x, y)` computes R6RS Euclidean `(div, mod)` with `0 <= mod < |y|`. *)
  val divAndMod : ScmVal.scm_val * ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res

  (* `div0AndMod0 (x, y)` computes R6RS centered `(div0, mod0)`. *)
  val div0AndMod0 : ScmVal.scm_val * ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res

  (* `floorDiv (n, m)` computes R7RS `(floor-quotient, floor-remainder)`. *)
  val floorDiv : ScmVal.scm_val * ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res

  (* `truncateDiv (n, m)` computes R7RS `(truncate-quotient, truncate-remainder)`. *)
  val truncateDiv : ScmVal.scm_val * ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res

  (* `exactIntegerSqrt k` returns `(s, k - s * s)` for non-negative exact integer `k`. *)
  val exactIntegerSqrt : ScmVal.scm_val -> (ScmVal.scm_val * ScmVal.scm_val) num_res

  (* `numerator x` returns the reduced numerator of rational `x`. *)
  val numerator : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `denominator x` returns the reduced positive denominator of rational `x`. *)
  val denominator : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `floor x` rounds real `x` toward negative infinity. *)
  val floor : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `ceiling x` rounds real `x` toward positive infinity. *)
  val ceiling : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `truncate x` rounds real `x` toward zero. *)
  val truncate : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `round x` rounds real `x` to nearest integer, breaking ties to even. *)
  val round : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `rationalize (x, tol)` finds the simplest rational within `tol` of `x`. *)
  val rationalize : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* ---- Exactness and complex parts ---- *)

  (* `toExact z` converts `z` to an exact number representation. *)
  val toExact : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `toInexact z` converts `z` to an inexact floating representation. *)
  val toInexact : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `makeRectangular (re, im)` constructs complex number `re + im*i`. *)
  val makeRectangular : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `makePolar (r, theta)` constructs complex number `r * exp(i * theta)`. *)
  val makePolar : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `realPart z` extracts the real part of number `z`. *)
  val realPart : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `imagPart z` extracts the imaginary part of number `z`. *)
  val imagPart : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `magnitude z` computes the Euclidean magnitude `|z|`. *)
  val magnitude : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `angle z` computes the principal phase angle of `z` in `(-pi, pi]`. *)
  val angle : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* ---- Elementary functions and branch cuts ---- *)

  (* `exp z` computes the complex exponential `e^z`. *)
  val exp : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `log z` computes the principal complex natural logarithm of `z`. *)
  val log : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `logBase (z, base)` computes `log z / log base`. *)
  val logBase : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `sqrt z` computes the principal square root of `z`. *)
  val sqrt : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `sin z` computes the circular sine of `z`. *)
  val sin : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `cos z` computes the circular cosine of `z`. *)
  val cos : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `tan z` computes the circular tangent of `z`. *)
  val tan : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `asin z` computes the principal inverse sine with R6RS/C99 branch cuts. *)
  val asin : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `acos z` computes the principal inverse cosine with R6RS/C99 branch cuts. *)
  val acos : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `atan1 z` computes the principal single-argument inverse tangent of `z`. *)
  val atan1 : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `atan2 (y, x)` computes the two-argument real arctangent `atan(y / x)`. *)
  val atan2 : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* ---- Conversions to and from strings ---- *)

  (* `formatFloat r` formats IEEE float `r` using shortest decimal representation. *)
  val formatFloat : real -> string

  (* `numberToString (z, radix)` formats `z` in base `radix` (2, 8, 10, or 16). *)
  val numberToString : ScmVal.scm_val * int -> string num_res

  (* `stringToNumber (s, radix)` parses Scheme numeric literal `s` in base `radix`. *)
  val stringToNumber : string * int -> ScmVal.scm_val option

  (* ---- R6RS Fixnum, Flonum, and Bitwise helpers ---- *)

  (* `fxAdd (a, b)` adds fixnums `a` and `b`, checking fixnum range. *)
  val fxAdd : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxSub (a, b)` subtracts fixnum `b` from `a`, checking fixnum range. *)
  val fxSub : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxMul (a, b)` multiplies fixnums `a` and `b`, checking fixnum range. *)
  val fxMul : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxDiv (a, b)` computes fixnum Euclidean quotient of `a` by `b`. *)
  val fxDiv : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxMod (a, b)` computes fixnum Euclidean remainder matching `fxDiv`. *)
  val fxMod : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxDiv0 (a, b)` computes fixnum centered quotient `fxdiv0`. *)
  val fxDiv0 : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxMod0 (a, b)` computes fixnum centered remainder `fxmod0`. *)
  val fxMod0 : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxNot v` computes bitwise two's-complement negation of fixnum `v`. *)
  val fxNot : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxAnd xs` computes bitwise AND of fixnums `xs`. *)
  val fxAnd : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `fxIor xs` computes bitwise inclusive OR of fixnums `xs`. *)
  val fxIor : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `fxXor xs` computes bitwise exclusive OR of fixnums `xs`. *)
  val fxXor : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `fxIf (a, b, c)` computes bitwise `(a & b) | ((~a) & c)` on fixnums. *)
  val fxIf : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxBitCount v` counts 1 bits for `v >= 0` or `~v` count negated for `v < 0`. *)
  val fxBitCount : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxLength v` returns the minimum two's-complement bit width of fixnum `v`. *)
  val fxLength : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxFirstBitSet v` returns the lowest set bit index of `v`, or `-1` for `0`. *)
  val fxFirstBitSet : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxBitSetP (a, b)` tests bit `b` of fixnum `a` (with sign extension). *)
  val fxBitSetP : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxCopyBit (a, b, c)` replaces bit `b` of fixnum `a` with bit `c`. *)
  val fxCopyBit : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxBitField (a, b, c)` extracts bit field `[b, c)` from fixnum `a`. *)
  val fxBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxCopyBitField (a, s, e, from)` replaces bit field `[s, e)` in `a` from `from`. *)
  val fxCopyBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxArithmeticShift (a, b)` shifts fixnum `a` left (`b >= 0`) or right (`b < 0`). *)
  val fxArithmeticShift : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxArithmeticShiftLeft (a, b)` shifts fixnum `a` left by `b` bits. *)
  val fxArithmeticShiftLeft : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxArithmeticShiftRight (a, b)` arithmetically shifts fixnum `a` right by `b`. *)
  val fxArithmeticShiftRight : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxRotateBitField (a, s, e, c)` left-rotates field `[s, e)` of fixnum `a` by `c`. *)
  val fxRotateBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `fxReverseBitField (a, s, e)` reverses bit order in `[s, e)` of fixnum `a`. *)
  val fxReverseBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `bitwiseNot v` computes bitwise negation of exact integer `v`. *)
  val bitwiseNot : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `bitwiseAnd xs` computes bitwise AND over exact integers `xs`. *)
  val bitwiseAnd : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `bitwiseIor xs` computes bitwise inclusive OR over exact integers `xs`. *)
  val bitwiseIor : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `bitwiseXor xs` computes bitwise exclusive OR over exact integers `xs`. *)
  val bitwiseXor : ScmVal.scm_val list -> ScmVal.scm_val num_res

  (* `bitwiseIf (a, b, c)` computes bitwise `(a & b) | ((~a) & c)` on exact integers. *)
  val bitwiseIf : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `bitwiseBitCount v` counts 1 bits for `v >= 0` or `-(bit-count (~v) + 1)` for `v < 0`. *)
  val bitwiseBitCount : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `bitwiseLength v` returns the two's-complement bit length of exact integer `v`. *)
  val bitwiseLength : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `bitwiseFirstBitSet v` returns the index of the lowest 1 bit of `v`, or `-1`. *)
  val bitwiseFirstBitSet : ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `bitwiseBitSetP (a, b)` tests bit `b` of exact integer `a`. *)
  val bitwiseBitSetP : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `bitwiseCopyBit (a, b, c)` replaces bit `b` of exact integer `a` with `c`. *)
  val bitwiseCopyBit : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `bitwiseBitField (a, b, c)` extracts bit field `[b, c)` of exact integer `a`. *)
  val bitwiseBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `bitwiseCopyBitField (a, s, e, from)` replaces bit field `[s, e)` in `a` from `from`. *)
  val bitwiseCopyBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `bitwiseArithmeticShift (a, b)` arithmetically shifts exact integer `a` by `b`. *)
  val bitwiseArithmeticShift : ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `bitwiseRotateBitField (a, s, e, c)` left-rotates field `[s, e)` of `a` by `c`. *)
  val bitwiseRotateBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res

  (* `bitwiseReverseBitField (a, s, e)` reverses bit order in `[s, e)` of `a`. *)
  val bitwiseReverseBitField : ScmVal.scm_val * ScmVal.scm_val * ScmVal.scm_val -> ScmVal.scm_val num_res
end

(* Implements: SCM_NUM *)
structure ScmNum :> SCM_NUM =
struct
  structure V = ScmVal

  datatype 'a num_res =
      NumOk of 'a
    | NumErr of string * string

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val z2 = IntInf.fromInt 2
  val zm1 = IntInf.fromInt ~1

  val negZero : real = Real.copySign (0.0, ~1.0)
  val nanVal : real = Real.posInf - Real.posInf

  fun errAssert msg = NumErr ("&assertion", msg)
  fun errDiv () = NumErr ("&assertion", "division by zero")
  fun errImpl msg = NumErr ("&implementation-restriction", msg)

  (* ---- Internal real_num helpers ---- *)

  fun rnIsExact (V.RFix _) = true
    | rnIsExact (V.RBig _) = true
    | rnIsExact (V.RRat _) = true
    | rnIsExact (V.RFlo _) = false

  fun rnIsZero (V.RFix 0) = true
    | rnIsZero (V.RBig z) = IntInf.compare (z, z0) = EQUAL
    | rnIsZero (V.RRat q) = Rational.isZero q
    | rnIsZero (V.RFlo f) = Real.== (f, 0.0)
    | rnIsZero _ = false

  fun rnToIntInf (V.RFix n) = IntInf.fromInt n
    | rnToIntInf (V.RBig z) = z
    | rnToIntInf _ = raise Domain

  fun rnToRat (V.RFix n) = SOME (Rational.fromInt n)
    | rnToRat (V.RBig z) = SOME (Rational.fromIntInf z)
    | rnToRat (V.RRat q) = SOME q
    | rnToRat (V.RFlo f) = Rational.fromRealExact f

  fun rnToReal (V.RFix n) = Rational.toReal (Rational.fromInt n)
    | rnToReal (V.RBig z) = Rational.toReal (Rational.fromIntInf z)
    | rnToReal (V.RRat q) = Rational.toReal q
    | rnToReal (V.RFlo f) = f

  fun rnFromIntInf (z : IntInf.int) : V.real_num =
    if V.fitsFixnum z then V.RFix (IntInf.toInt z) else V.RBig z

  fun rnFromRat (q : Rational.t) : V.real_num =
    if Rational.isInt q then rnFromIntInf (Rational.num q) else V.RRat q

  fun rnToInexact (V.RFlo f) = V.RFlo f
    | rnToInexact rn = V.RFlo (rnToReal rn)

  fun valToComp (v : V.scm_val) : (V.real_num * V.real_num) option =
    case v of
      V.Fix n => SOME (V.RFix n, V.RFix 0)
    | V.Big z => SOME (rnFromIntInf z, V.RFix 0)
    | V.Rat q => SOME (rnFromRat q, V.RFix 0)
    | V.Flo f => SOME (V.RFlo f, V.RFix 0)
    | V.Comp (re, im) => SOME (re, im)
    | _ => NONE

  fun valToRealNum (v : V.scm_val) : V.real_num option =
    V.valToRealNum v

  fun compareReal (a : V.real_num, b : V.real_num) : order option =
    case (a, b) of
      (V.RFix x, V.RFix y) => SOME (Int.compare (x, y))
    | (V.RFlo x, V.RFlo y) =>
        if Real.isNan x orelse Real.isNan y then NONE
        else if Real.< (x, y) then SOME LESS
        else if Real.> (x, y) then SOME GREATER
        else SOME EQUAL
    | (V.RFlo x, _) =>
        if Real.isNan x then NONE
        else if not (Real.isFinite x) then SOME (if Real.signBit x then LESS else GREATER)
        else
          (case (Rational.fromRealExact x, rnToRat b) of
             (SOME rx, SOME rb) => SOME (Rational.compare (rx, rb))
           | _ => NONE)
    | (_, V.RFlo y) =>
        if Real.isNan y then NONE
        else if not (Real.isFinite y) then SOME (if Real.signBit y then GREATER else LESS)
        else
          (case (rnToRat a, Rational.fromRealExact y) of
             (SOME ra, SOME ry) => SOME (Rational.compare (ra, ry))
           | _ => NONE)
    | _ =>
        (case (rnToRat a, rnToRat b) of
           (SOME ra, SOME rb) => SOME (Rational.compare (ra, rb))
         | _ => NONE)

  fun eqReal (a : V.real_num, b : V.real_num) : bool =
    compareReal (a, b) = SOME EQUAL

  (* ---- Predicates ---- *)

  fun isNumber v = Option.isSome (valToComp v)
  fun isComplex v = isNumber v
  fun isReal v = Option.isSome (valToRealNum v)

  fun isRational v =
    case valToRealNum v of
      SOME (V.RFlo f) => Real.isFinite f
    | SOME _ => true
    | NONE => false

  fun isIntegerRealNum rn =
    case rn of
      V.RFix _ => true
    | V.RBig _ => true
    | V.RRat q => Rational.isInt q
    | V.RFlo f => Real.isFinite f andalso Real.== (Real.realTrunc f, f)

  fun isInteger v =
    case valToRealNum v of
      SOME rn => isIntegerRealNum rn
    | NONE => false

  fun isRealValued v =
    case valToComp v of
      SOME (_, im) => rnIsZero im
    | NONE => false

  fun isRationalValued v =
    case valToComp v of
      SOME (re, im) =>
        rnIsZero im andalso (case re of V.RFlo f => Real.isFinite f | _ => true)
    | NONE => false

  fun isIntegerValued v =
    case valToComp v of
      SOME (re, im) => rnIsZero im andalso isIntegerRealNum re
    | NONE => false

  fun isExact v =
    case valToComp v of
      SOME (re, im) => NumOk (rnIsExact re andalso rnIsExact im)
    | NONE => errAssert "exact?: expected number"

  fun isInexact v =
    case isExact v of
      NumOk b => NumOk (not b)
    | e => e

  fun isExactInteger v =
    case v of
      V.Fix _ => true
    | V.Big _ => true
    | V.Rat q => Rational.isInt q
    | _ => false

  fun isFixnum (V.Fix _) = true
    | isFixnum (V.Big z) = V.fitsFixnum z
    | isFixnum _ = false

  fun rnFinite (V.RFlo f) = Real.isFinite f
    | rnFinite _ = true

  fun rnInfinite (V.RFlo f) = (not (Real.isFinite f)) andalso (not (Real.isNan f))
    | rnInfinite _ = false

  fun rnNan (V.RFlo f) = Real.isNan f
    | rnNan _ = false

  fun isFinite v =
    case valToComp v of
      SOME (re, im) => NumOk (rnFinite re andalso rnFinite im)
    | NONE => errAssert "finite?: expected number"

  fun isInfinite v =
    case valToComp v of
      SOME (re, im) => NumOk (rnInfinite re orelse rnInfinite im)
    | NONE => errAssert "infinite?: expected number"

  fun isNan v =
    case valToComp v of
      SOME (re, im) => NumOk (rnNan re orelse rnNan im)
    | NONE => errAssert "nan?: expected number"

  fun isZero v =
    case valToComp v of
      SOME (re, im) => NumOk (rnIsZero re andalso rnIsZero im)
    | NONE => errAssert "zero?: expected number"

  fun isPositive v =
    case valToRealNum v of
      SOME rn => NumOk (compareReal (rn, V.RFix 0) = SOME GREATER)
    | NONE => errAssert "positive?: expected real number"

  fun isNegative v =
    case valToRealNum v of
      SOME rn => NumOk (compareReal (rn, V.RFix 0) = SOME LESS)
    | NONE => errAssert "negative?: expected real number"

  fun toExactIntVal (v : V.scm_val) : (IntInf.int * bool) option =
    case v of
      V.Fix n => SOME (IntInf.fromInt n, true)
    | V.Big z => SOME (z, true)
    | V.Rat q => if Rational.isInt q then SOME (Rational.num q, true) else NONE
    | V.Flo f =>
        if Real.isFinite f andalso Real.== (Real.realTrunc f, f) then
          (case Rational.fromRealExact f of
             SOME q => if Rational.isInt q then SOME (Rational.num q, false) else NONE
           | NONE => NONE)
        else NONE
    | _ => NONE

  fun isEven v =
    case toExactIntVal v of
      SOME (z, _) => NumOk (IntInf.mod (z, z2) = z0)
    | NONE => errAssert "even?: expected integer"

  fun isOdd v =
    case toExactIntVal v of
      SOME (z, _) => NumOk (IntInf.mod (z, z2) <> z0)
    | NONE => errAssert "odd?: expected integer"

  (* ---- Real-num arithmetic ---- *)

  fun addRN (a : V.real_num, b : V.real_num) : V.real_num =
    case (a, b) of
      (V.RFix x, V.RFix y) =>
        (V.RFix (x + y) handle Overflow => V.RBig (IntInf.+ (IntInf.fromInt x, IntInf.fromInt y)))
    | (V.RFlo x, _) => V.RFlo (x + rnToReal b)
    | (_, V.RFlo y) => V.RFlo (rnToReal a + y)
    | (V.RRat x, _) => rnFromRat (Rational.+ (x, valOf (rnToRat b)))
    | (_, V.RRat y) => rnFromRat (Rational.+ (valOf (rnToRat a), y))
    | _ => rnFromIntInf (IntInf.+ (rnToIntInf a, rnToIntInf b))

  fun subRN (a : V.real_num, b : V.real_num) : V.real_num =
    case (a, b) of
      (V.RFix x, V.RFix y) =>
        (V.RFix (x - y) handle Overflow => V.RBig (IntInf.- (IntInf.fromInt x, IntInf.fromInt y)))
    | (V.RFlo x, _) => V.RFlo (x - rnToReal b)
    | (_, V.RFlo y) => V.RFlo (rnToReal a - y)
    | (V.RRat x, _) => rnFromRat (Rational.- (x, valOf (rnToRat b)))
    | (_, V.RRat y) => rnFromRat (Rational.- (valOf (rnToRat a), y))
    | _ => rnFromIntInf (IntInf.- (rnToIntInf a, rnToIntInf b))

  fun negRN (a : V.real_num) : V.real_num =
    case a of
      V.RFix x => (V.RFix (~x) handle Overflow => V.RBig (IntInf.~ (IntInf.fromInt x)))
    | V.RBig z => rnFromIntInf (IntInf.~ z)
    | V.RRat q => rnFromRat (Rational.~ q)
    | V.RFlo f => V.RFlo (~f)

  fun mulRN (a : V.real_num, b : V.real_num) : V.real_num =
    case (a, b) of
      (V.RFix x, V.RFix y) =>
        (V.RFix (x * y) handle Overflow => V.RBig (IntInf.* (IntInf.fromInt x, IntInf.fromInt y)))
    | (V.RFlo x, _) => V.RFlo (x * rnToReal b)
    | (_, V.RFlo y) => V.RFlo (rnToReal a * y)
    | (V.RRat x, _) => rnFromRat (Rational.* (x, valOf (rnToRat b)))
    | (_, V.RRat y) => rnFromRat (Rational.* (valOf (rnToRat a), y))
    | _ => rnFromIntInf (IntInf.* (rnToIntInf a, rnToIntInf b))

  fun divRN (a : V.real_num, b : V.real_num) : V.real_num =
    case (a, b) of
      (V.RFlo x, _) => V.RFlo (x / rnToReal b)
    | (_, V.RFlo y) => V.RFlo (rnToReal a / y)
    | _ =>
        let
          val rb = valOf (rnToRat b)
        in
          if Rational.isZero rb then raise Div
          else rnFromRat (Rational./ (valOf (rnToRat a), rb))
        end

  (* ---- Complex & tower +, -, *, / ---- *)

  fun add2 (a : V.scm_val, b : V.scm_val) : V.scm_val =
    case (a, b) of
      (V.Fix x, V.Fix y) =>
        (V.Fix (x + y) handle Overflow => V.Big (IntInf.+ (IntInf.fromInt x, IntInf.fromInt y)))
    | (V.Flo x, V.Flo y) => V.Flo (x + y)
    | _ =>
        case (valToComp a, valToComp b) of
          (SOME (r1, i1), SOME (r2, i2)) => V.makeComp (addRN (r1, r2), addRN (i1, i2))
        | _ => raise Domain

  fun sub2 (a : V.scm_val, b : V.scm_val) : V.scm_val =
    case (a, b) of
      (V.Fix x, V.Fix y) =>
        (V.Fix (x - y) handle Overflow => V.Big (IntInf.- (IntInf.fromInt x, IntInf.fromInt y)))
    | (V.Flo x, V.Flo y) => V.Flo (x - y)
    | _ =>
        case (valToComp a, valToComp b) of
          (SOME (r1, i1), SOME (r2, i2)) => V.makeComp (subRN (r1, r2), subRN (i1, i2))
        | _ => raise Domain

  fun mul2 (a : V.scm_val, b : V.scm_val) : V.scm_val =
    case (a, b) of
      (V.Fix x, V.Fix y) =>
        (V.Fix (x * y) handle Overflow => V.Big (IntInf.* (IntInf.fromInt x, IntInf.fromInt y)))
    | (V.Flo x, V.Flo y) => V.Flo (x * y)
    | _ =>
        case (valToComp a, valToComp b) of
          (SOME (r1, i1), SOME (r2, i2)) =>
            if V.isExactZeroReal i1 andalso V.isExactZeroReal i2 then
              V.realNumToVal (mulRN (r1, r2))
            else
              V.makeComp (subRN (mulRN (r1, r2), mulRN (i1, i2)),
                          addRN (mulRN (r1, i2), mulRN (i1, r2)))
        | _ => raise Domain

  fun div2 (a : V.scm_val, b : V.scm_val) : V.scm_val =
    case (valToComp a, valToComp b) of
      (SOME (r1, i1), SOME (r2, i2)) =>
        if V.isExactZeroReal i1 andalso V.isExactZeroReal i2 then
          V.realNumToVal (divRN (r1, r2))
        else if rnIsExact r1 andalso rnIsExact i1 andalso rnIsExact r2 andalso rnIsExact i2 then
          let
            val denom = addRN (mulRN (r2, r2), mulRN (i2, i2))
          in
            if rnIsZero denom then raise Div
            else
              let
                val re = divRN (addRN (mulRN (r1, r2), mulRN (i1, i2)), denom)
                val im = divRN (subRN (mulRN (i1, r2), mulRN (r1, i2)), denom)
              in
                V.makeComp (re, im)
              end
          end
        else
          let
            val z1 = {re = rnToReal r1, im = rnToReal i1}
            val z2 = {re = rnToReal r2, im = rnToReal i2}
            val q = Complex.div (z1, z2)
          in
            V.makeComp (V.RFlo (#re q), V.RFlo (#im q))
          end
    | _ => raise Domain

  fun foldNums (init : V.scm_val, f : V.scm_val * V.scm_val -> V.scm_val, xs : V.scm_val list) =
    let
      fun loop (acc, []) = NumOk acc
        | loop (acc, x :: rest) = loop (f (acc, x), rest)
    in
      loop (init, xs)
    end handle Div => errDiv ()
             | Domain => errAssert "expected number"
             | Overflow => errAssert "numeric overflow"

  fun add [] = NumOk (V.Fix 0)
    | add (x :: xs) =
        if isNumber x then foldNums (x, add2, xs)
        else errAssert "+: expected number"

  fun mul [] = NumOk (V.Fix 1)
    | mul (x :: xs) =
        if isNumber x then foldNums (x, mul2, xs)
        else errAssert "*: expected number"

  fun sub [] = errAssert "-: expected at least 1 argument"
    | sub [x] =
        (case valToComp x of
           SOME (re, im) => NumOk (V.makeComp (negRN re, negRN im))
         | NONE => errAssert "-: expected number")
    | sub (x :: xs) =
        if isNumber x then foldNums (x, sub2, xs)
        else errAssert "-: expected number"

  fun divNums [] = errAssert "/: expected at least 1 argument"
    | divNums [x] =
        ((NumOk (div2 (V.Fix 1, x)))
         handle Div => errDiv ()
              | Domain => errAssert "/: expected number")
    | divNums (x :: xs) =
        if isNumber x then foldNums (x, div2, xs)
        else errAssert "/: expected number"


  fun abs v =
    case valToRealNum v of
      SOME rn => NumOk (V.realNumToVal (case rn of
                                          V.RFix n =>
                                            (V.RFix (Int.abs n) handle Overflow => V.RBig (IntInf.abs (IntInf.fromInt n)))
                                        | V.RBig z => rnFromIntInf (IntInf.abs z)
                                        | V.RRat q => rnFromRat (Rational.abs q)
                                        | V.RFlo f => V.RFlo (Real.abs f)))
    | NONE => errAssert "abs: expected real number"

  fun square v =
    if isNumber v then
      (NumOk (mul2 (v, v)) handle Overflow => errAssert "square: overflow")
    else errAssert "square: expected number"

  fun minMax (isMin : bool, xs : V.scm_val list) : V.scm_val num_res =
    case xs of
      [] => errAssert "expected at least 1 real number"
    | x :: rest =>
        (case valToRealNum x of
           NONE => errAssert "expected real number"
         | SOME rx0 =>
             let
               fun loop (cur, inexact, []) =
                     if inexact then NumOk (V.Flo (rnToReal cur))
                     else NumOk (V.realNumToVal cur)
                 | loop (cur, inexact, y :: ys) =
                     case valToRealNum y of
                       NONE => errAssert "expected real number"
                     | SOME ry =>
                         let
                           val inx = inexact orelse not (rnIsExact ry)
                         in
                           if rnNan cur orelse rnNan ry then
                             NumOk (V.Flo nanVal)
                           else
                             case compareReal (ry, cur) of
                               NONE => NumOk (V.Flo nanVal)
                             | SOME ord =>
                                 let
                                   val takeY = if isMin then ord = LESS else ord = GREATER
                                 in
                                   loop (if takeY then ry else cur, inx, ys)
                                 end
                         end
             in
               loop (rx0, not (rnIsExact rx0), rest)
             end)

  fun min xs = minMax (true, xs)
  fun max xs = minMax (false, xs)

  fun gcdIntInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun g (x, y) = if IntInf.compare (y, z0) = EQUAL then x else g (y, IntInf.mod (x, y))
    in
      g (IntInf.abs a, IntInf.abs b)
    end

  fun lcmIntInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if IntInf.compare (a, z0) = EQUAL orelse IntInf.compare (b, z0) = EQUAL then z0
    else IntInf.abs (IntInf.* (IntInf.quot (a, gcdIntInf (a, b)), b))

  fun gcd xs =
    let
      fun loop (g, exact, []) =
            if exact then NumOk (V.intInfToVal g)
            else NumOk (V.Flo (Rational.toReal (Rational.fromIntInf g)))
        | loop (g, exact, y :: ys) =
            case toExactIntVal y of
              SOME (zy, ey) => loop (gcdIntInf (g, zy), exact andalso ey, ys)
            | NONE => errAssert "gcd: expected integer"
    in
      loop (z0, true, xs)
    end

  fun lcm xs =
    let
      fun loop (l, exact, []) =
            if exact then NumOk (V.intInfToVal l)
            else NumOk (V.Flo (Rational.toReal (Rational.fromIntInf l)))
        | loop (l, exact, y :: ys) =
            case toExactIntVal y of
              SOME (zy, ey) => loop (lcmIntInf (l, zy), exact andalso ey, ys)
            | NONE => errAssert "lcm: expected integer"
    in
      loop (z1, true, xs)
    end

  (* ---- Comparisons ---- *)

  fun numEq xs =
    let
      fun pairEq (a, b) =
        case (valToComp a, valToComp b) of
          (SOME (r1, i1), SOME (r2, i2)) => SOME (eqReal (r1, r2) andalso eqReal (i1, i2))
        | _ => NONE
      fun loop [] = NumOk true
        | loop [_] = NumOk true
        | loop (a :: (rest as b :: _)) =
            case pairEq (a, b) of
              NONE => errAssert "=: expected number"
            | SOME true => loop rest
            | SOME false =>
                if List.all isNumber rest then NumOk false
                else errAssert "=: expected number"
    in
      case xs of
        [a] => if isNumber a then NumOk true else errAssert "=: expected number"
      | _ => loop xs
    end

  fun cmpChain (okOrd : order -> bool, xs : V.scm_val list) : bool num_res =
    let
      fun loop [] = NumOk true
        | loop [_] = NumOk true
        | loop (a :: (rest as b :: _)) =
            case (valToRealNum a, valToRealNum b) of
              (SOME ra, SOME rb) =>
                (case compareReal (ra, rb) of
                   SOME ord =>
                     if okOrd ord then loop rest
                     else if List.all isReal rest then NumOk false
                     else errAssert "expected real number"
                 | NONE =>
                     if List.all isReal rest then NumOk false
                     else errAssert "expected real number")
            | _ => errAssert "expected real number"
    in
      case xs of
        [a] => if isReal a then NumOk true else errAssert "expected real number"
      | _ => loop xs
    end

  fun numLt xs = cmpChain (fn ord => ord = LESS, xs)
  fun numGt xs = cmpChain (fn ord => ord = GREATER, xs)
  fun numLe xs = cmpChain (fn ord => ord <> GREATER, xs)
  fun numGe xs = cmpChain (fn ord => ord <> LESS, xs)

  (* ---- Division, rounding, and exact-integer-sqrt ---- *)

  fun quotient (a, b) =
    case (toExactIntVal a, toExactIntVal b) of
      (SOME (za, ea), SOME (zb, eb)) =>
        if IntInf.compare (zb, z0) = EQUAL then errDiv ()
        else
          let val q = IntInf.quot (za, zb) in
            if ea andalso eb then NumOk (V.intInfToVal q)
            else NumOk (V.Flo (Rational.toReal (Rational.fromIntInf q)))
          end
    | _ => errAssert "quotient: expected integer"

  fun remainder (a, b) =
    case (toExactIntVal a, toExactIntVal b) of
      (SOME (za, ea), SOME (zb, eb)) =>
        if IntInf.compare (zb, z0) = EQUAL then errDiv ()
        else
          let val r = IntInf.rem (za, zb) in
            if ea andalso eb then NumOk (V.intInfToVal r)
            else NumOk (V.Flo (Rational.toReal (Rational.fromIntInf r)))
          end
    | _ => errAssert "remainder: expected integer"

  fun modulo (a, b) =
    case (toExactIntVal a, toExactIntVal b) of
      (SOME (za, ea), SOME (zb, eb)) =>
        if IntInf.compare (zb, z0) = EQUAL then errDiv ()
        else
          let val r = IntInf.mod (za, zb) in
            if ea andalso eb then NumOk (V.intInfToVal r)
            else NumOk (V.Flo (Rational.toReal (Rational.fromIntInf r)))
          end
    | _ => errAssert "modulo: expected integer"

  fun divAndMod (a, b) =
    case (valToRealNum a, valToRealNum b) of
      (SOME ra, SOME rb) =>
        if rnIsZero rb then errDiv ()
        else if (not (rnFinite ra)) orelse (not (rnFinite rb)) then
          errAssert "div-and-mod: expected finite real numbers"
        else
          let
            val exact = rnIsExact ra andalso rnIsExact rb
            val qa = valOf (rnToRat ra)
            val qb = valOf (rnToRat rb)
            val ratio = Rational./ (qa, qb)
            val n = if Rational.sign qb > 0 then Rational.floor ratio else Rational.ceil ratio
            val r = Rational.- (qa, Rational.* (Rational.fromIntInf n, qb))
          in
            if exact then NumOk (V.intInfToVal n, V.ratToVal r)
            else NumOk (V.Flo (Rational.toReal (Rational.fromIntInf n)), V.Flo (Rational.toReal r))
          end
    | _ => errAssert "div-and-mod: expected real numbers"

  fun div0AndMod0 (a, b) =
    case (valToRealNum a, valToRealNum b) of
      (SOME ra, SOME rb) =>
        if rnIsZero rb then errDiv ()
        else if (not (rnFinite ra)) orelse (not (rnFinite rb)) then
          errAssert "div0-and-mod0: expected finite real numbers"
        else
          let
            val exact = rnIsExact ra andalso rnIsExact rb
            val qa = valOf (rnToRat ra)
            val qb = valOf (rnToRat rb)
            val ratio = Rational./ (qa, qb)
            val n0 = if Rational.sign qb > 0 then Rational.floor ratio else Rational.ceil ratio
            val r0 = Rational.- (qa, Rational.* (Rational.fromIntInf n0, qb))
            val halfAbsB = Rational./ (Rational.abs qb, Rational.fromInt 2)
            val (n, r) =
              if Rational.< (r0, halfAbsB) then (n0, r0)
              else if Rational.sign qb > 0 then
                (IntInf.+ (n0, z1), Rational.- (r0, qb))
              else
                (IntInf.- (n0, z1), Rational.+ (r0, qb))
          in
            if exact then NumOk (V.intInfToVal n, V.ratToVal r)
            else NumOk (V.Flo (Rational.toReal (Rational.fromIntInf n)), V.Flo (Rational.toReal r))
          end
    | _ => errAssert "div0-and-mod0: expected real numbers"

  fun floorDiv (a, b) =
    case (toExactIntVal a, toExactIntVal b) of
      (SOME (za, ea), SOME (zb, eb)) =>
        if IntInf.compare (zb, z0) = EQUAL then errDiv ()
        else
          let
            val (q, r) = IntInf.divMod (za, zb)
          in
            if ea andalso eb then NumOk (V.intInfToVal q, V.intInfToVal r)
            else NumOk (V.Flo (Rational.toReal (Rational.fromIntInf q)),
                        V.Flo (Rational.toReal (Rational.fromIntInf r)))
          end
    | _ => errAssert "floor/: expected integers"

  fun truncateDiv (a, b) =
    case (toExactIntVal a, toExactIntVal b) of
      (SOME (za, ea), SOME (zb, eb)) =>
        if IntInf.compare (zb, z0) = EQUAL then errDiv ()
        else
          let
            val (q, r) = IntInf.quotRem (za, zb)
          in
            if ea andalso eb then NumOk (V.intInfToVal q, V.intInfToVal r)
            else NumOk (V.Flo (Rational.toReal (Rational.fromIntInf q)),
                        V.Flo (Rational.toReal (Rational.fromIntInf r)))
          end
    | _ => errAssert "truncate/: expected integers"

  fun exactIntegerSqrt v =
    case v of
      V.Fix n =>
        if n < 0 then errAssert "exact-integer-sqrt: expected non-negative exact integer"
        else exactIntegerSqrt (V.Big (IntInf.fromInt n))
    | V.Big n =>
        if IntInf.< (n, z0) then errAssert "exact-integer-sqrt: expected non-negative exact integer"
        else if IntInf.compare (n, z0) = EQUAL then NumOk (V.Fix 0, V.Fix 0)
        else
          let
            val bits = IntInf.log2 n
            val initGuess = IntInf.<< (z1, Word.fromInt (bits div 2 + 1))
            fun newton x =
              let
                val y = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), z2)
              in
                if IntInf.>= (y, x) then x else newton y
              end
            val s = newton initGuess
            val r = IntInf.- (n, IntInf.* (s, s))
          in
            NumOk (V.intInfToVal s, V.intInfToVal r)
          end
    | V.Rat q =>
        if Rational.isInt q then exactIntegerSqrt (V.Big (Rational.num q))
        else errAssert "exact-integer-sqrt: expected non-negative exact integer"
    | _ => errAssert "exact-integer-sqrt: expected non-negative exact integer"

  fun numerator v =
    case valToRealNum v of
      SOME (V.RFix n) => NumOk (V.Fix n)
    | SOME (V.RBig z) => NumOk (V.intInfToVal z)
    | SOME (V.RRat q) => NumOk (V.intInfToVal (Rational.num q))
    | SOME (V.RFlo f) =>
        (case Rational.fromRealExact f of
           SOME q => NumOk (V.Flo (Rational.toReal (Rational.fromIntInf (Rational.num q))))
         | NONE => errAssert "numerator: non-finite flonum")
    | NONE => errAssert "numerator: expected rational"

  fun denominator v =
    case valToRealNum v of
      SOME (V.RFix _) => NumOk (V.Fix 1)
    | SOME (V.RBig _) => NumOk (V.Fix 1)
    | SOME (V.RRat q) => NumOk (V.intInfToVal (Rational.den q))
    | SOME (V.RFlo f) =>
        if Real.== (f, 0.0) then NumOk (V.Flo 1.0)
        else
          (case Rational.fromRealExact f of
             SOME q => NumOk (V.Flo (Rational.toReal (Rational.fromIntInf (Rational.den q))))
           | NONE => errAssert "denominator: non-finite flonum")
    | NONE => errAssert "denominator: expected rational"

  fun roundOp (floFn : real -> real, ratFn : Rational.t -> IntInf.int, name : string, v : V.scm_val) =
    case valToRealNum v of
      SOME (V.RFix n) => NumOk (V.Fix n)
    | SOME (V.RBig z) => NumOk (V.intInfToVal z)
    | SOME (V.RRat q) => NumOk (V.intInfToVal (ratFn q))
    | SOME (V.RFlo f) => NumOk (V.Flo (floFn f))
    | NONE => errAssert (name ^ ": expected real number")

  fun floor v = roundOp (Real.realFloor, Rational.floor, "floor", v)
  fun ceiling v = roundOp (Real.realCeil, Rational.ceil, "ceiling", v)
  fun truncate v = roundOp (Real.realTrunc, Rational.trunc, "truncate", v)
  fun round v = roundOp (Real.realRound, Rational.round, "round", v)

  fun rationalize (x, y) =
    case (valToRealNum x, valToRealNum y) of
      (SOME rx, SOME ry) =>
        let
          val exact = rnIsExact rx andalso rnIsExact ry
        in
          if rnNan rx orelse rnNan ry then
            if exact then errAssert "rationalize: invalid argument"
            else NumOk (V.Flo nanVal)
          else if rnInfinite rx andalso rnInfinite ry then
            NumOk (V.Flo nanVal)
          else if rnInfinite rx then
            NumOk (V.Flo (rnToReal rx))
          else if rnInfinite ry then
            NumOk (V.Flo 0.0)
          else
            let
              val qx = valOf (rnToRat rx)
              val qy = Rational.abs (valOf (rnToRat ry))
            in
              case Rational.rationalizeExact (qx, qy) of
                NONE => errAssert "rationalize: invalid tolerance"
              | SOME r =>
                  if exact then NumOk (V.ratToVal r)
                  else NumOk (V.Flo (Rational.toReal r))
            end
        end
    | _ => errAssert "rationalize: expected real numbers"

  (* ---- Exactness & Complex parts ---- *)

  fun toExact v =
    case valToComp v of
      SOME (re, im) =>
        (case (rnToRat re, rnToRat im) of
           (SOME qre, SOME qim) => NumOk (V.makeComp (rnFromRat qre, rnFromRat qim))
         | _ => errImpl "exact: non-finite number has no exact representation")
    | NONE => errAssert "exact: expected number"

  fun toInexact v =
    case valToComp v of
      SOME (re, im) =>
        if V.isExactZeroReal im then NumOk (V.Flo (rnToReal re))
        else NumOk (V.makeComp (rnToInexact re, rnToInexact im))
    | NONE => errAssert "inexact: expected number"

  fun makeRectangular (a, b) =
    case (valToRealNum a, valToRealNum b) of
      (SOME ra, SOME rb) => NumOk (V.makeComp (ra, rb))
    | _ => errAssert "make-rectangular: expected real numbers"

  fun makePolar (a, b) =
    case (valToRealNum a, valToRealNum b) of
      (SOME ra, SOME rb) =>
        if V.isExactZeroReal rb then NumOk (V.realNumToVal ra)
        else
          let
            val z = Complex.polar (rnToReal ra, rnToReal rb)
          in
            NumOk (V.makeComp (V.RFlo (#re z), V.RFlo (#im z)))
          end
    | _ => errAssert "make-polar: expected real numbers"

  fun realPart v =
    case valToComp v of
      SOME (re, _) => NumOk (V.realNumToVal re)
    | NONE => errAssert "real-part: expected number"

  fun imagPart v =
    case valToComp v of
      SOME (_, im) => NumOk (V.realNumToVal im)
    | NONE => errAssert "imag-part: expected number"

  fun magnitude v =
    case valToComp v of
      SOME (re, im) =>
        if rnIsZero im then abs (V.realNumToVal re)
        else NumOk (V.Flo (Complex.abs {re = rnToReal re, im = rnToReal im}))
    | NONE => errAssert "magnitude: expected number"

  fun angle v =
    case valToComp v of
      SOME (re, im) =>
        let
          val x = rnToReal re
          val y = rnToReal im
        in
          if Real.isNan x orelse Real.isNan y then NumOk (V.Flo nanVal)
          else if Real.== (y, 0.0) andalso not (Real.signBit y) andalso x >= 0.0 andalso rnIsExact re andalso rnIsExact im then
            NumOk (V.Fix 0)
          else
            NumOk (V.Flo (Math.atan2 (y, x)))
        end
    | NONE => errAssert "angle: expected number"

  (* ---- Complex branch cuts preserving -0.0 (R6RS §11.7.4.3 / C99 Annex G) ---- *)

  fun cexp ({re = x, im = y} : Complex.t) : Complex.t =
    if Real.== (y, 0.0) then {re = Math.exp x, im = y}
    else
      let val r = Math.exp x in
        {re = r * Math.cos y, im = r * Math.sin y}
      end

  fun cln ({re = x, im = y} : Complex.t) : Complex.t =
    let
      val r =
        if (not (Real.isFinite x) andalso not (Real.isNan x))
           orelse (not (Real.isFinite y) andalso not (Real.isNan y)) then
          Real.posInf
        else if Real.isNan x orelse Real.isNan y then
          nanVal
        else
          let
            val ax = Real.abs x
            val ay = Real.abs y
            val m = Real.max (ax, ay)
            val n = Real.min (ax, ay)
          in
            if Real.== (m, 0.0) then Real.negInf
            else let val ratio = n / m in Math.ln m + 0.5 * Math.ln (1.0 + ratio * ratio) end
          end
      val theta = Math.atan2 (y, x)
    in
      {re = r, im = theta}
    end

  fun csqrt ({re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (x, 0.0) andalso Real.== (y, 0.0) then
      {re = 0.0, im = Real.copySign (0.0, y)}
    else if (not (Real.isFinite y)) andalso (not (Real.isNan y)) then
      {re = Real.posInf, im = y}
    else if (not (Real.isFinite x)) andalso (not (Real.isNan x)) then
      if x < 0.0 then {re = 0.0, im = Real.copySign (Real.posInf, y)}
      else {re = Real.posInf, im = Real.copySign (0.0, y)}
    else
      let
        val r = Complex.abs {re = x, im = y}
      in
        if x >= 0.0 then
          let
            val u = Math.sqrt (0.5 * r + 0.5 * x)
            val v = if Real.== (u, 0.0) then Real.copySign (0.0, y) else y / (2.0 * u)
          in
            {re = u, im = v}
          end
        else
          let
            val vMag = Math.sqrt (0.5 * r - 0.5 * x)
            val v = Real.copySign (vMag, y)
            val u = if Real.== (vMag, 0.0) then 0.0 else Real.abs y / (2.0 * vMag)
          in
            {re = u, im = v}
          end
      end

  fun casin (z as {re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) andalso Real.abs x <= 1.0 then
      {re = Math.asin x, im = y}
    else
      let
        val w = Complex.asin z
        val imMag = Real.abs (#im w)
        val imSigned = if Real.signBit y then ~imMag else imMag
      in
        {re = #re w, im = imSigned}
      end

  fun cacos (z as {re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) andalso Real.abs x <= 1.0 then
      {re = Math.acos x, im = ~y}
    else
      let
        val w = Complex.acos z
        val imMag = Real.abs (#im w)
        (* C99 Annex G: sign of im(acos(z)) is opposite to signBit(im(z)) *)
        val imSigned = if Real.signBit y then imMag else ~imMag
      in
        {re = #re w, im = imSigned}
      end

  fun catan (z as {re = x, im = y} : Complex.t) : Complex.t =
    if Real.isNan x orelse Real.isNan y then {re = nanVal, im = nanVal}
    else if Real.== (y, 0.0) then
      {re = Math.atan x, im = y}
    else if Real.== (x, 0.0) andalso Real.abs y > 1.0 then
      let
        val rePart = Real.copySign (0.5 * Math.pi, x)
        val w = Complex.atan z
      in
        {re = rePart, im = #im w}
      end
    else
      Complex.atan z

  fun realOrCompResult (re : real, im : real, wasComp : bool) : V.scm_val =
    if not wasComp andalso Real.== (im, 0.0) andalso not (Real.signBit im) then
      V.Flo re
    else if not wasComp andalso Real.== (im, 0.0) then
      V.Flo re
    else
      V.makeComp (V.RFlo re, V.RFlo im)

  fun applyComplexFn (name : string, f : Complex.t -> Complex.t, v : V.scm_val) : V.scm_val num_res =
    case v of
      V.Comp (re, im) =>
        let val z = f {re = rnToReal re, im = rnToReal im} in
          NumOk (V.makeComp (V.RFlo (#re z), V.RFlo (#im z)))
        end
    | _ =>
        case valToRealNum v of
          SOME rn =>
            let
              val z = f {re = rnToReal rn, im = 0.0}
            in
              if Real.== (#im z, 0.0) then NumOk (V.Flo (#re z))
              else NumOk (V.makeComp (V.RFlo (#re z), V.RFlo (#im z)))
            end
        | NONE => errAssert (name ^ ": expected number")

  fun exp v =
    if isZero v = NumOk true andalso isExact v = NumOk true then NumOk (V.Fix 1)
    else
      case v of
        V.Comp (re, im) =>
          let val z = cexp {re = rnToReal re, im = rnToReal im} in
            NumOk (V.makeComp (V.RFlo (#re z), V.RFlo (#im z)))
          end
      | _ =>
          case valToRealNum v of
            SOME rn => NumOk (V.Flo (Math.exp (rnToReal rn)))
          | NONE => errAssert "exp: expected number"

  fun log v =
    case v of
      V.Fix 1 => NumOk (V.Fix 0)
    | V.Comp (re, im) =>
        let val z = cln {re = rnToReal re, im = rnToReal im} in
          NumOk (V.makeComp (V.RFlo (#re z), V.RFlo (#im z)))
        end
    | _ =>
        case valToRealNum v of
          SOME rn =>
            let val x = rnToReal rn in
              if x > 0.0 then NumOk (V.Flo (Math.ln x))
              else
                let val z = cln {re = x, im = 0.0} in
                  NumOk (V.makeComp (V.RFlo (#re z), V.RFlo (#im z)))
                end
            end
        | NONE => errAssert "log: expected number"

  fun logBase (z, b) =
    case (log z, log b) of
      (NumOk lz, NumOk lb) => divNums [lz, lb]
    | (NumErr e, _) => NumErr e
    | (_, NumErr e) => NumErr e

  fun isExactSquareRootInt (n : IntInf.int) : IntInf.int option =
    if IntInf.< (n, z0) then NONE
    else if IntInf.compare (n, z0) = EQUAL then SOME z0
    else
      let
        val bits = IntInf.log2 n
        val g0 = IntInf.<< (z1, Word.fromInt (bits div 2 + 1))
        fun newton x =
          let val y = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), z2) in
            if IntInf.>= (y, x) then x else newton y
          end
        val s = newton g0
      in
        if IntInf.compare (IntInf.* (s, s), n) = EQUAL then SOME s else NONE
      end

  fun sqrt v =
    case v of
      V.Fix n =>
        if n >= 0 then
          (case isExactSquareRootInt (IntInf.fromInt n) of
             SOME s => NumOk (V.intInfToVal s)
           | NONE => NumOk (V.Flo (Math.sqrt (Real.fromInt n))))
        else
          (case isExactSquareRootInt (IntInf.~ (IntInf.fromInt n)) of
             SOME s => NumOk (V.makeComp (V.RFix 0, rnFromIntInf s))
           | NONE => NumOk (V.makeComp (V.RFlo 0.0, V.RFlo (Math.sqrt (~(Real.fromInt n))))))
    | V.Big z =>
        if IntInf.>= (z, z0) then
          (case isExactSquareRootInt z of
             SOME s => NumOk (V.intInfToVal s)
           | NONE => NumOk (V.Flo (Math.sqrt (Rational.toReal (Rational.fromIntInf z)))))
        else
          (case isExactSquareRootInt (IntInf.~ z) of
             SOME s => NumOk (V.makeComp (V.RFix 0, rnFromIntInf s))
           | NONE => NumOk (V.makeComp (V.RFlo 0.0, V.RFlo (Math.sqrt (Rational.toReal (Rational.fromIntInf (IntInf.~ z)))))))
    | V.Rat q =>
        if Rational.sign q >= 0 then
          (case (isExactSquareRootInt (Rational.num q), isExactSquareRootInt (Rational.den q)) of
             (SOME sn, SOME sd) => NumOk (V.ratToVal (Rational.make (sn, sd)))
           | _ => NumOk (V.Flo (Math.sqrt (Rational.toReal q))))
        else
          let val z = csqrt {re = Rational.toReal q, im = 0.0} in
            NumOk (V.makeComp (V.RFlo (#re z), V.RFlo (#im z)))
          end
    | V.Flo f =>
        if Real.isNan f then NumOk (V.Flo nanVal)
        else if Real.== (f, 0.0) then NumOk (V.Flo f)
        else if f > 0.0 then NumOk (V.Flo (Math.sqrt f))
        else NumOk (V.makeComp (V.RFlo 0.0, V.RFlo (Math.sqrt (~f))))
    | V.Comp (re, im) =>
        let val z = csqrt {re = rnToReal re, im = rnToReal im} in
          NumOk (V.makeComp (V.RFlo (#re z), V.RFlo (#im z)))
        end
    | _ => errAssert "sqrt: expected number"

  fun sin v =
    if isZero v = NumOk true andalso isExact v = NumOk true then NumOk (V.Fix 0)
    else applyComplexFn ("sin", Complex.sin, v)

  fun cos v =
    if isZero v = NumOk true andalso isExact v = NumOk true then NumOk (V.Fix 1)
    else applyComplexFn ("cos", Complex.cos, v)

  fun tan v =
    if isZero v = NumOk true andalso isExact v = NumOk true then NumOk (V.Fix 0)
    else applyComplexFn ("tan", Complex.tan, v)

  fun asin v =
    if isZero v = NumOk true andalso isExact v = NumOk true then NumOk (V.Fix 0)
    else applyComplexFn ("asin", casin, v)

  fun acos (V.Fix 1) = NumOk (V.Fix 0)
    | acos v = applyComplexFn ("acos", cacos, v)

  fun atan1 v =
    if isZero v = NumOk true andalso isExact v = NumOk true then NumOk (V.Fix 0)
    else applyComplexFn ("atan", catan, v)

  fun atan2 (y, x) =
    case (valToRealNum y, valToRealNum x) of
      (SOME ry, SOME rx) =>
        if V.isExactZeroReal ry andalso compareReal (rx, V.RFix 0) = SOME GREATER andalso rnIsExact rx then
          NumOk (V.Fix 0)
        else
          NumOk (V.Flo (Math.atan2 (rnToReal ry, rnToReal rx)))
    | _ => errAssert "atan: expected real numbers"

  fun powIntInf (base : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then z1
    else
      let
        fun loop (b, k, acc) =
          if k = 0 then acc
          else if k mod 2 = 1 then loop (IntInf.* (b, b), k div 2, IntInf.* (acc, b))
          else loop (IntInf.* (b, b), k div 2, acc)
      in
        loop (base, e, z1)
      end

  fun powCompExact (re : V.real_num, im : V.real_num, n : IntInf.int) : V.scm_val =
    let
      val neg = IntInf.< (n, z0)
      val absN = IntInf.abs n
      fun mulC ((r1, i1), (r2, i2)) =
        (subRN (mulRN (r1, r2), mulRN (i1, i2)), addRN (mulRN (r1, i2), mulRN (i1, r2)))
      fun loop (b, k, acc) =
        if IntInf.compare (k, z0) = EQUAL then acc
        else
          let
            val acc' = if IntInf.mod (k, z2) = z1 then mulC (acc, b) else acc
          in
            if IntInf.compare (k, z1) = EQUAL then acc'
            else loop (mulC (b, b), IntInf.quot (k, z2), acc')
          end
      val (rr, ri) = loop ((re, im), absN, (V.RFix 1, V.RFix 0))
      val res = V.makeComp (rr, ri)
    in
      if neg then div2 (V.Fix 1, res) else res
    end

  fun expt (a, b) =
    case (valToComp a, valToComp b) of
      (SOME (r1, i1), SOME (r2, i2)) =>
        let
          val exactA = rnIsExact r1 andalso rnIsExact i1
          val exactB = rnIsExact r2 andalso rnIsExact i2
        in
          if rnIsZero r2 andalso rnIsZero i2 then
            if exactB then NumOk (V.Fix 1)
            else NumOk (V.Flo 1.0)
          else if compareReal (r1, V.RFix 1) = SOME EQUAL andalso V.isExactZeroReal i1 then
            if exactA andalso exactB then NumOk (V.Fix 1)
            else if V.isExactZeroReal i2 then NumOk (V.Flo 1.0)
            else
              let
                val z1 = {re = rnToReal r1, im = rnToReal i1}
                val z2 = {re = rnToReal r2, im = rnToReal i2}
                val w = cexp (Complex.mul (z2, cln z1))
              in
                NumOk (V.makeComp (V.RFlo (#re w), V.RFlo (#im w)))
              end
          else if rnIsZero r1 andalso rnIsZero i1 then
            if rnNan r2 orelse rnNan i2 then NumOk (V.Flo nanVal)
            else if compareReal (r2, V.RFix 0) = SOME GREATER then
              if exactA andalso exactB then NumOk (V.Fix 0)
              else NumOk (V.Flo 0.0)
            else
              errDiv ()
          else if exactA andalso exactB andalso V.isExactZeroReal i2 andalso isIntegerRealNum r2 then
            (let
               val e = valOf (toExactIntVal (V.realNumToVal r2))
               val expZ = #1 e
             in
               if V.isExactZeroReal i1 then
                 let
                   val qa = valOf (rnToRat r1)
                   val ei = IntInf.toInt expZ handle Overflow => raise Domain
                   val resQ = Rational.pow (qa, ei)
                 in
                   NumOk (V.ratToVal resQ)
                 end
               else
                 NumOk (powCompExact (r1, i1, expZ))
             end handle Div => errDiv () | Domain => errImpl "expt: exponent too large")
          else
            let
              val z1 = {re = rnToReal r1, im = rnToReal i1}
              val z2 = {re = rnToReal r2, im = rnToReal i2}
              val w = cexp (Complex.mul (z2, cln z1))
            in
              if V.isExactZeroReal i1 andalso V.isExactZeroReal i2 andalso Real.>= (#re z1, 0.0) then
                NumOk (V.Flo (Real.Math.pow (#re z1, #re z2)))
              else
                NumOk (V.makeComp (V.RFlo (#re w), V.RFlo (#im w)))
            end
        end
    | _ => errAssert "expt: expected numbers"

  (* ---- Number <-> String ---- *)

  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n)) else Int.toString n

  fun fmtIntInf (z : IntInf.int) : string =
    if IntInf.< (z, z0) then "-" ^ IntInf.toString (IntInf.~ z) else IntInf.toString z

  fun formatFloat (r : real) : string =
    if Real.isNan r then
      if Real.signBit r then "-nan.0" else "+nan.0"
    else if not (Real.isFinite r) then
      if Real.signBit r then "-inf.0" else "+inf.0"
    else if Real.== (r, 0.0) then
      if Real.signBit r then "-0.0" else "0.0"
    else
      let
        val {class, sign, digits, exp} = Real.toDecimal r
        val sgn = if sign then "-" else ""
        fun zeros k = if k <= 0 then "" else String.implode (List.tabulate (k, fn _ => #"0"))
        fun dsStr ds = String.implode (List.map (fn d => Char.chr (48 + d)) ds)
      in
        case class of
          IEEEReal.ZERO => sgn ^ "0.0"
        | _ =>
            (case digits of
               [] => sgn ^ "0.0"
             | d0 :: rest =>
                 let val len = List.length digits in
                   if exp >= 1 andalso exp <= 15 then
                     if len <= exp then sgn ^ dsStr digits ^ zeros (exp - len) ^ ".0"
                     else sgn ^ dsStr (List.take (digits, exp)) ^ "." ^ dsStr (List.drop (digits, exp))
                   else if exp >= ~3 andalso exp <= 0 then
                     sgn ^ "0." ^ zeros (~exp) ^ dsStr digits
                   else
                     sgn ^ String.str (Char.chr (48 + d0)) ^ "."
                     ^ (if List.null rest then "0" else dsStr rest)
                     ^ "e" ^ fmtInt (exp - 1)
                 end)
      end

  fun fmtRN (rn : V.real_num, radixFmt : StringCvt.radix option) : string =
    case (rn, radixFmt) of
      (V.RFix n, SOME rf) =>
        let
          val z = IntInf.fromInt n
          val s = IntInf.fmt rf (IntInf.abs z)
        in
          if n < 0 then "-" ^ String.map Char.toLower s else String.map Char.toLower s
        end
    | (V.RBig z, SOME rf) =>
        let val s = IntInf.fmt rf (IntInf.abs z) in
          (if IntInf.< (z, z0) then "-" else "") ^ String.map Char.toLower s
        end
    | (V.RRat q, SOME rf) =>
        let
          val ns = IntInf.fmt rf (IntInf.abs (Rational.num q))
          val ds = IntInf.fmt rf (Rational.den q)
        in
          (if Rational.sign q < 0 then "-" else "")
          ^ String.map Char.toLower ns ^ "/" ^ String.map Char.toLower ds
        end
    | (V.RFix n, NONE) => fmtInt n
    | (V.RBig z, NONE) => fmtIntInf z
    | (V.RRat q, NONE) => fmtIntInf (Rational.num q) ^ "/" ^ fmtIntInf (Rational.den q)
    | (V.RFlo f, _) => formatFloat f

  fun numberToString (v : V.scm_val, radix : int) : string num_res =
    let
      val rfOpt =
        if radix = 10 then NONE
        else if radix = 2 then SOME StringCvt.BIN
        else if radix = 8 then SOME StringCvt.OCT
        else if radix = 16 then SOME StringCvt.HEX
        else raise Domain
    in
      case valToComp v of
        NONE => errAssert "number->string: expected number"
      | SOME (re, im) =>
          if Option.isSome rfOpt andalso (not (rnIsExact re) orelse not (rnIsExact im)) then
            errAssert "number->string: non-decimal radix requires exact number"
          else if V.isExactZeroReal im then
            NumOk (fmtRN (re, rfOpt))
          else
            let
              val reStr = fmtRN (re, rfOpt)
              val imStr = fmtRN (im, rfOpt)
              val needsPlus =
                String.size imStr > 0
                andalso String.sub (imStr, 0) <> #"+"
                andalso String.sub (imStr, 0) <> #"-"
            in
              NumOk (reStr ^ (if needsPlus then "+" else "") ^ imStr ^ "i")
            end
    end handle Domain => errAssert "number->string: invalid radix (must be 2, 8, 10, or 16)"

  (* ---- String -> Number parser ---- *)

  fun asciiLower (c : char) : char =
    let val n = Char.ord c in
      if n >= 65 andalso n <= 90 then Char.chr (n + 32) else c
    end

  fun asciiLowerStr (s : string) : string = String.map asciiLower s

  fun digitVal (r : int, c : char) : int option =
    let val n = Char.ord c in
      if n >= 48 andalso n <= 57 then
        let val d = n - 48 in if d < r then SOME d else NONE end
      else if r = 16 andalso n >= 65 andalso n <= 70 then SOME (n - 55)
      else if r = 16 andalso n >= 97 andalso n <= 102 then SOME (n - 87)
      else NONE
    end

  fun parseDigits (r : int, s : string) : IntInf.int option =
    if String.size s = 0 then NONE
    else
      let
        val br = IntInf.fromInt r
        fun loop (i, acc) =
          if i >= String.size s then SOME acc
          else
            case digitVal (r, String.sub (s, i)) of
              NONE => NONE
            | SOME d => loop (i + 1, IntInf.+ (IntInf.* (acc, br), IntInf.fromInt d))
      in
        loop (0, z0)
      end

  fun decimalStrToReal (s : string) : real option =
    let
      val low = asciiLowerStr s
      val sml = String.map (fn #"-" => #"~" | c => c) low
    in
      Real.fromString sml
    end

  fun parseRealPart (s : string, radix : int, forceExact : bool option) : V.real_num option =
    let
      val low = asciiLowerStr s
    in
      if low = "+inf.0" then
        if forceExact = SOME true then NONE else SOME (V.RFlo Real.posInf)
      else if low = "-inf.0" then
        if forceExact = SOME true then NONE else SOME (V.RFlo Real.negInf)
      else if low = "+nan.0" then
        if forceExact = SOME true then NONE else SOME (V.RFlo nanVal)
      else if low = "-nan.0" then
        if forceExact = SOME true then NONE else SOME (V.RFlo (Real.copySign (nanVal, ~1.0)))
      else
        let
          val n = String.size low
          val (isNeg, body) =
            if n > 0 andalso String.sub (low, 0) = #"+" then (false, String.extract (low, 1, NONE))
            else if n > 0 andalso String.sub (low, 0) = #"-" then (true, String.extract (low, 1, NONE))
            else (false, low)
          fun applySignExact z = if isNeg then IntInf.~ z else z
          fun coerceExact rn =
            case forceExact of
              NONE => SOME rn
            | SOME true =>
                (case rnToRat rn of SOME q => SOME (rnFromRat q) | NONE => NONE)
            | SOME false => SOME (V.RFlo (rnToReal rn))
        in
          case String.fields (fn c => c = #"/") body of
            [numStr, denStr] =>
              (case (parseDigits (radix, numStr), parseDigits (radix, denStr)) of
                 (SOME nv, SOME dv) =>
                   if IntInf.compare (dv, z0) = EQUAL then NONE
                   else coerceExact (rnFromRat (Rational.make (applySignExact nv, dv)))
               | _ => NONE)
          | [single] =>
              (case parseDigits (radix, single) of
                 SOME iv => coerceExact (rnFromIntInf (applySignExact iv))
               | NONE =>
                   if radix <> 10 then NONE
                   else
                     (* Decimal with '.' and/or exponent marker e/s/f/d/l *)
                     let
                       val normalized =
                         String.map (fn #"s" => #"e" | #"f" => #"e" | #"d" => #"e" | #"l" => #"e" | c => c) single
                       val hasDot = CharVector.exists (fn c => c = #".") normalized
                       val hasExp = CharVector.exists (fn c => c = #"e") normalized
                     in
                       if not hasDot andalso not hasExp then NONE
                       else
                         let
                           val decText = (if isNeg then "-" else "") ^ normalized
                         in
                           case forceExact of
                             SOME true =>
                               (* Exact decimal/exponent conversion via Rational *)
                               let
                                 val (mantStr, expVal) =
                                   case String.fields (fn c => c = #"e") normalized of
                                     [m] => (m, 0)
                                   | [m, es] =>
                                       let
                                         val (eNeg, eBody) =
                                           if String.size es > 0 andalso String.sub (es, 0) = #"-" then
                                             (true, String.extract (es, 1, NONE))
                                           else if String.size es > 0 andalso String.sub (es, 0) = #"+" then
                                             (false, String.extract (es, 1, NONE))
                                           else (false, es)
                                       in
                                         case parseDigits (10, eBody) of
                                           SOME ez =>
                                             let val ei = IntInf.toInt ez handle Overflow => 1000000 in
                                               (m, if eNeg then ~ei else ei)
                                             end
                                         | NONE => ("", 0)
                                       end
                                   | _ => ("", 0)
                               in
                                 case String.fields (fn c => c = #".") mantStr of
                                   [ip, fp] =>
                                     if (ip = "" andalso fp = "") then NONE
                                     else
                                       (case (if ip = "" then SOME z0 else parseDigits (10, ip),
                                              if fp = "" then SOME z0 else parseDigits (10, fp)) of
                                          (SOME _, SOME _) =>
                                            let
                                              val allDigits = ip ^ fp
                                              val totalExp = expVal - String.size fp
                                            in
                                              case parseDigits (10, allDigits) of
                                                NONE => NONE
                                              | SOME mant =>
                                                  let
                                                    val smant = applySignExact mant
                                                    fun pow10 k =
                                                      let
                                                        fun go (0, acc) = acc
                                                          | go (m, acc) = go (m - 1, IntInf.* (acc, IntInf.fromInt 10))
                                                      in
                                                        go (k, z1)
                                                      end
                                                  in
                                                    if Int.abs totalExp > 10000 then NONE
                                                    else if totalExp >= 0 then
                                                      SOME (rnFromIntInf (IntInf.* (smant, pow10 totalExp)))
                                                    else
                                                      SOME (rnFromRat (Rational.make (smant, pow10 (~totalExp))))
                                                  end
                                            end
                                        | _ => NONE)
                                 | [ip] =>
                                     (case parseDigits (10, ip) of
                                        NONE => NONE
                                      | SOME mant =>
                                          if Int.abs expVal > 10000 then NONE
                                          else
                                            let
                                              val smant = applySignExact mant
                                              fun pow10 k =
                                                let
                                                  fun go (0, acc) = acc
                                                    | go (m, acc) = go (m - 1, IntInf.* (acc, IntInf.fromInt 10))
                                                in
                                                  go (k, z1)
                                                end
                                            in
                                              if expVal >= 0 then
                                                SOME (rnFromIntInf (IntInf.* (smant, pow10 expVal)))
                                              else
                                                SOME (rnFromRat (Rational.make (smant, pow10 (~expVal))))
                                            end)
                                 | _ => NONE
                               end
                           | _ =>
                               (case decimalStrToReal decText of
                                  SOME f => SOME (V.RFlo (if isNeg andalso Real.== (f, 0.0) then negZero else f))
                                | NONE => NONE)
                         end
                     end)
          | _ => NONE
        end
    end

  fun splitPrefix (s : string, radix0 : int) : (int * bool option * string) option =
    let
      fun loop (i, radOpt : int option, exOpt : bool option) =
        if i + 1 < String.size s andalso String.sub (s, i) = #"#" then
          case asciiLower (String.sub (s, i + 1)) of
            #"b" => if Option.isSome radOpt then NONE else loop (i + 2, SOME 2, exOpt)
          | #"o" => if Option.isSome radOpt then NONE else loop (i + 2, SOME 8, exOpt)
          | #"d" => if Option.isSome radOpt then NONE else loop (i + 2, SOME 10, exOpt)
          | #"x" => if Option.isSome radOpt then NONE else loop (i + 2, SOME 16, exOpt)
          | #"e" => if Option.isSome exOpt then NONE else loop (i + 2, radOpt, SOME true)
          | #"i" => if Option.isSome exOpt then NONE else loop (i + 2, radOpt, SOME false)
          | _ => NONE
        else
          SOME (Option.getOpt (radOpt, radix0), exOpt, String.extract (s, i, NONE))
    in
      loop (0, NONE, NONE)
    end

  fun stringToNumber (raw : string, radix0 : int) : V.scm_val option =
    if radix0 <> 2 andalso radix0 <> 8 andalso radix0 <> 10 andalso radix0 <> 16 then NONE
    else
      case splitPrefix (raw, radix0) of
        NONE => NONE
      | SOME (_, _, "") => NONE
      | SOME (radix, exOpt, body) =>
          let
            val low = asciiLowerStr body
            val n = String.size low
          in
            (* Polar r@theta *)
            case String.fields (fn c => c = #"@") low of
              [magS, angS] =>
                (case (parseRealPart (magS, radix, exOpt), parseRealPart (angS, radix, exOpt)) of
                   (SOME rm, SOME ra) =>
                     (case makePolar (V.realNumToVal rm, V.realNumToVal ra) of
                        NumOk v => SOME (if exOpt = SOME true then (case toExact v of NumOk ev => ev | _ => v) else v)
                      | _ => NONE)
                 | _ => NONE)
            | [_] =>
                if String.sub (low, n - 1) = #"i" then
                  let
                    val withoutI = String.substring (low, 0, n - 1)
                    fun findSplit idx =
                      if idx <= 0 then NONE
                      else
                        let val c = String.sub (withoutI, idx) in
                          if (c = #"+" orelse c = #"-")
                             andalso (idx = 0 orelse asciiLower (String.sub (withoutI, idx - 1)) <> #"e")
                             andalso (idx = 0 orelse String.sub (withoutI, idx - 1) <> #"@") then
                            SOME idx
                          else
                            findSplit (idx - 1)
                        end
                    fun parseImagUnit (s : string) : V.real_num option =
                      if s = "+" orelse s = "" then
                        SOME (if exOpt = SOME false then V.RFlo 1.0 else V.RFix 1)
                      else if s = "-" then
                        SOME (if exOpt = SOME false then V.RFlo ~1.0 else V.RFix ~1)
                      else
                        parseRealPart (s, radix, exOpt)
                  in
                    case findSplit (String.size withoutI - 1) of
                      NONE =>
                        (case parseImagUnit withoutI of
                           SOME im => SOME (V.makeComp (if exOpt = SOME false then V.RFlo 0.0 else V.RFix 0, im))
                         | NONE => NONE)
                    | SOME sp =>
                        let
                          val reStr = String.substring (withoutI, 0, sp)
                          val imStr = String.extract (withoutI, sp, NONE)
                        in
                          case (parseRealPart (reStr, radix, exOpt), parseImagUnit imStr) of
                            (SOME re, SOME im) =>
                              let
                                val re' = if exOpt = SOME false orelse not (rnIsExact im) then rnToInexact re else re
                                val im' = if exOpt = SOME false orelse not (rnIsExact re) then rnToInexact im else im
                              in
                                SOME (V.makeComp (re', im'))
                              end
                          | _ => NONE
                        end
                  end
                else
                  (case parseRealPart (low, radix, exOpt) of
                     SOME rn => SOME (V.realNumToVal rn)
                   | NONE => NONE)
            | _ => NONE
          end

  (* ---- R6RS Fixnum operations ---- *)

  fun asFix (V.Fix n) = SOME n
    | asFix (V.Big z) = if V.fitsFixnum z then SOME (IntInf.toInt z) else NONE
    | asFix _ = NONE

  fun fxAdd (a, b) =
    case (asFix a, asFix b) of
      (SOME x, SOME y) => (NumOk (V.Fix (x + y)) handle Overflow => errImpl "fx+: fixnum overflow")
    | _ => errAssert "fx+: expected fixnums"

  fun fxSub (a, b) =
    case (asFix a, asFix b) of
      (SOME x, SOME y) => (NumOk (V.Fix (x - y)) handle Overflow => errImpl "fx-: fixnum overflow")
    | _ => errAssert "fx-: expected fixnums"

  fun fxMul (a, b) =
    case (asFix a, asFix b) of
      (SOME x, SOME y) => (NumOk (V.Fix (x * y)) handle Overflow => errImpl "fx*: fixnum overflow")
    | _ => errAssert "fx*: expected fixnums"

  fun fxDiv (a, b) =
    case (asFix a, asFix b) of
      (SOME x, SOME y) =>
        if y = 0 then errDiv ()
        else
          let
            val za = IntInf.fromInt x
            val zb = IntInf.fromInt y
            val q = if y > 0 then IntInf.div (za, zb)
                    else IntInf.~ (IntInf.div (za, IntInf.~ zb))
          in
            if V.fitsFixnum q then NumOk (V.Fix (IntInf.toInt q))
            else errImpl "fxdiv: fixnum overflow"
          end
    | _ => errAssert "fxdiv: expected fixnums"

  fun fxMod (a, b) =
    case (asFix a, asFix b) of
      (SOME x, SOME y) =>
        if y = 0 then errDiv ()
        else
          let
            val za = IntInf.fromInt x
            val zb = IntInf.fromInt y
            val q = if y > 0 then IntInf.div (za, zb)
                    else IntInf.~ (IntInf.div (za, IntInf.~ zb))
            val r = IntInf.- (za, IntInf.* (q, zb))
          in
            NumOk (V.Fix (IntInf.toInt r))
          end
    | _ => errAssert "fxmod: expected fixnums"

  fun fxDiv0 (a, b) =
    case div0AndMod0 (a, b) of
      NumOk (q, _) => if isFixnum q then NumOk q else errImpl "fxdiv0: fixnum overflow"
    | NumErr e => NumErr e

  fun fxMod0 (a, b) =
    case div0AndMod0 (a, b) of
      NumOk (_, r) => if isFixnum r then NumOk r else errImpl "fxmod0: fixnum overflow"
    | NumErr e => NumErr e

  (* ---- Bitwise operations over arbitrary IntInf.int ---- *)

  fun asExactZ (V.Fix n) = SOME (IntInf.fromInt n)
    | asExactZ (V.Big z) = SOME z
    | asExactZ (V.Rat q) = if Rational.isInt q then SOME (Rational.num q) else NONE
    | asExactZ _ = NONE

  fun bitwiseNot v =
    case asExactZ v of
      SOME z => NumOk (V.intInfToVal (IntInf.notb z))
    | NONE => errAssert "bitwise-not: expected exact integer"

  fun bitwiseAnd xs =
    let
      fun loop (acc, []) = NumOk (V.intInfToVal acc)
        | loop (acc, v :: rest) =
            case asExactZ v of
              SOME z => loop (IntInf.andb (acc, z), rest)
            | NONE => errAssert "bitwise-and: expected exact integer"
    in
      loop (zm1, xs)
    end

  fun bitwiseIor xs =
    let
      fun loop (acc, []) = NumOk (V.intInfToVal acc)
        | loop (acc, v :: rest) =
            case asExactZ v of
              SOME z => loop (IntInf.orb (acc, z), rest)
            | NONE => errAssert "bitwise-ior: expected exact integer"
    in
      loop (z0, xs)
    end

  fun bitwiseXor xs =
    let
      fun loop (acc, []) = NumOk (V.intInfToVal acc)
        | loop (acc, v :: rest) =
            case asExactZ v of
              SOME z => loop (IntInf.xorb (acc, z), rest)
            | NONE => errAssert "bitwise-xor: expected exact integer"
    in
      loop (z0, xs)
    end

  fun bitwiseIf (e1, e2, e3) =
    case (asExactZ e1, asExactZ e2, asExactZ e3) of
      (SOME z1v, SOME z2v, SOME z3v) =>
        NumOk (V.intInfToVal (IntInf.orb (IntInf.andb (z1v, z2v), IntInf.andb (IntInf.notb z1v, z3v))))
    | _ => errAssert "bitwise-if: expected exact integers"

  fun popCountPos (n : IntInf.int) : int =
    let
      fun loop (x, acc) =
        if IntInf.compare (x, z0) = EQUAL then acc
        else
          let val (q, r) = IntInf.quotRem (x, z2) in
            loop (q, acc + (if IntInf.compare (r, z0) = EQUAL then 0 else 1))
          end
    in
      loop (n, 0)
    end

  fun bitwiseBitCount v =
    case asExactZ v of
      SOME z =>
        if IntInf.>= (z, z0) then NumOk (V.Fix (popCountPos z))
        else NumOk (V.Fix (~(popCountPos (IntInf.notb z) + 1)))
    | NONE => errAssert "bitwise-bit-count: expected exact integer"

  fun bitwiseLength v =
    case asExactZ v of
      SOME z =>
        let
          val mag = if IntInf.< (z, z0) then IntInf.notb z else z
          val len = if IntInf.compare (mag, z0) = EQUAL then 0 else IntInf.log2 mag + 1
        in
          NumOk (V.Fix len)
        end
    | NONE => errAssert "bitwise-length: expected exact integer"

  fun bitwiseFirstBitSet v =
    case asExactZ v of
      SOME z =>
        if IntInf.compare (z, z0) = EQUAL then NumOk (V.Fix ~1)
        else
          let
            fun loop (x, idx) =
              if IntInf.compare (IntInf.andb (x, z1), z1) = EQUAL then idx
              else loop (IntInf.~>> (x, 0w1), idx + 1)
          in
            NumOk (V.Fix (loop (z, 0)))
          end
    | NONE => errAssert "bitwise-first-bit-set: expected exact integer"

  fun bitwiseBitSetP (ei, idx) =
    case (asExactZ ei, asExactZ idx) of
      (SOME z, SOME k) =>
        if IntInf.< (k, z0) then errAssert "bitwise-bit-set?: negative bit index"
        else
          (let val ki = IntInf.toInt k in
             NumOk (V.Bool (IntInf.compare (IntInf.andb (IntInf.~>> (z, Word.fromInt ki), z1), z1) = EQUAL))
           end handle Overflow => NumOk (V.Bool (IntInf.< (z, z0))))
    | _ => errAssert "bitwise-bit-set?: expected exact integers"

  fun bitwiseCopyBit (ei, idx, bit) =
    case (asExactZ ei, asExactZ idx, asExactZ bit) of
      (SOME z, SOME k, SOME b) =>
        if IntInf.< (k, z0) then errAssert "bitwise-copy-bit: negative index"
        else if IntInf.compare (b, z0) <> EQUAL andalso IntInf.compare (b, z1) <> EQUAL then
          errAssert "bitwise-copy-bit: bit must be 0 or 1"
        else
          (let
             val ki = IntInf.toInt k
             val mask = IntInf.<< (z1, Word.fromInt ki)
             val cleared = IntInf.andb (z, IntInf.notb mask)
           in
             NumOk (V.intInfToVal (if IntInf.compare (b, z1) = EQUAL then IntInf.orb (cleared, mask) else cleared))
           end handle Overflow => errImpl "bitwise-copy-bit: index too large")
    | _ => errAssert "bitwise-copy-bit: expected exact integers"

  fun bitwiseBitField (ei, start, stop) =
    case (asExactZ ei, asExactZ start, asExactZ stop) of
      (SOME z, SOME s, SOME e) =>
        if IntInf.< (s, z0) orelse IntInf.< (e, s) then
          errAssert "bitwise-bit-field: invalid range"
        else
          (let
             val si = IntInf.toInt s
             val ei' = IntInf.toInt e
             val width = ei' - si
             val mask = IntInf.- (IntInf.<< (z1, Word.fromInt width), z1)
           in
             NumOk (V.intInfToVal (IntInf.andb (IntInf.~>> (z, Word.fromInt si), mask)))
           end handle Overflow => errImpl "bitwise-bit-field: range too large")
    | _ => errAssert "bitwise-bit-field: expected exact integers"

  fun bitwiseCopyBitField (to, start, stop, from) =
    case (asExactZ to, asExactZ start, asExactZ stop, asExactZ from) of
      (SOME zto, SOME s, SOME e, SOME zfrom) =>
        if IntInf.< (s, z0) orelse IntInf.< (e, s) then
          errAssert "bitwise-copy-bit-field: invalid range"
        else
          (let
             val si = IntInf.toInt s
             val ei = IntInf.toInt e
             val width = ei - si
             val lowMask = IntInf.- (IntInf.<< (z1, Word.fromInt width), z1)
             val mask = IntInf.<< (lowMask, Word.fromInt si)
             val inserted = IntInf.<< (IntInf.andb (zfrom, lowMask), Word.fromInt si)
           in
             NumOk (V.intInfToVal (IntInf.orb (IntInf.andb (zto, IntInf.notb mask), inserted)))
           end handle Overflow => errImpl "bitwise-copy-bit-field: range too large")
    | _ => errAssert "bitwise-copy-bit-field: expected exact integers"

  fun bitwiseArithmeticShift (ei, shift) =
    case (asExactZ ei, asExactZ shift) of
      (SOME z, SOME s) =>
        (let val si = IntInf.toInt s in
           if si >= 0 then NumOk (V.intInfToVal (IntInf.<< (z, Word.fromInt si)))
           else NumOk (V.intInfToVal (IntInf.~>> (z, Word.fromInt (~si))))
         end handle Overflow => errImpl "bitwise-arithmetic-shift: shift too large")
    | _ => errAssert "bitwise-arithmetic-shift: expected exact integers"

  fun bitwiseRotateBitField (ei, start, stop, count) =
    case (asExactZ ei, asExactZ start, asExactZ stop, asExactZ count) of
      (SOME z, SOME s, SOME e, SOME c) =>
        if IntInf.< (s, z0) orelse IntInf.< (e, s) then
          errAssert "bitwise-rotate-bit-field: invalid range"
        else
          (let
             val si = IntInf.toInt s
             val ei' = IntInf.toInt e
             val width = ei' - si
           in
             if width = 0 then NumOk (V.intInfToVal z)
             else
               let
                 val k = IntInf.toInt (IntInf.mod (c, IntInf.fromInt width))
                 val lowMask = IntInf.- (IntInf.<< (z1, Word.fromInt width), z1)
                 val field = IntInf.andb (IntInf.~>> (z, Word.fromInt si), lowMask)
                 val hiPart = IntInf.andb (IntInf.<< (field, Word.fromInt k), lowMask)
                 val loPart = IntInf.~>> (field, Word.fromInt (width - k))
                 val rotated = IntInf.orb (hiPart, loPart)
                 val mask = IntInf.<< (lowMask, Word.fromInt si)
               in
                 NumOk (V.intInfToVal (IntInf.orb (IntInf.andb (z, IntInf.notb mask), IntInf.<< (rotated, Word.fromInt si))))
               end
           end handle Overflow => errImpl "bitwise-rotate-bit-field: range too large")
    | _ => errAssert "bitwise-rotate-bit-field: expected exact integers"

  fun bitwiseReverseBitField (ei, start, stop) =
    case (asExactZ ei, asExactZ start, asExactZ stop) of
      (SOME z, SOME s, SOME e) =>
        if IntInf.< (s, z0) orelse IntInf.< (e, s) then
          errAssert "bitwise-reverse-bit-field: invalid range"
        else
          (let
             val si = IntInf.toInt s
             val ei' = IntInf.toInt e
             val width = ei' - si
             val lowMask = IntInf.- (IntInf.<< (z1, Word.fromInt width), z1)
             val field = IntInf.andb (IntInf.~>> (z, Word.fromInt si), lowMask)
             fun rev (i, src, acc) =
               if i >= width then acc
               else
                 let val bit = IntInf.andb (src, z1) in
                   rev (i + 1, IntInf.~>> (src, 0w1), IntInf.orb (IntInf.<< (acc, 0w1), bit))
                 end
             val reversed = rev (0, field, z0)
             val mask = IntInf.<< (lowMask, Word.fromInt si)
           in
             NumOk (V.intInfToVal (IntInf.orb (IntInf.andb (z, IntInf.notb mask), IntInf.<< (reversed, Word.fromInt si))))
           end handle Overflow => errImpl "bitwise-reverse-bit-field: range too large")
    | _ => errAssert "bitwise-reverse-bit-field: expected exact integers"

  (* ---- R6RS Fixnum bitwise operations ---- *)

  fun checkFixAll xs opName f =
    if List.all isFixnum xs then
      case f xs of
        NumOk v => if isFixnum v then NumOk v else errImpl (opName ^ ": fixnum overflow")
      | e => e
    else errAssert (opName ^ ": expected fixnums")

  fun fxNot v = checkFixAll [v] "fxnot" (fn [x] => bitwiseNot x | _ => errAssert "fxnot")
  fun fxAnd xs = checkFixAll xs "fxand" bitwiseAnd
  fun fxIor xs = checkFixAll xs "fxior" bitwiseIor
  fun fxXor xs = checkFixAll xs "fxxor" bitwiseXor
  fun fxIf (a, b, c) = checkFixAll [a, b, c] "fxif" (fn [x, y, z] => bitwiseIf (x, y, z) | _ => errAssert "fxif")
  fun fxBitCount v = checkFixAll [v] "fxbit-count" (fn [x] => bitwiseBitCount x | _ => errAssert "fxbit-count")
  fun fxLength v = checkFixAll [v] "fxlength" (fn [x] => bitwiseLength x | _ => errAssert "fxlength")
  fun fxFirstBitSet v = checkFixAll [v] "fxfirst-bit-set" (fn [x] => bitwiseFirstBitSet x | _ => errAssert "fxfirst-bit-set")

  fun fxBitSetP (a, b) =
    case asFix a of
      NONE => errAssert "fxbit-set?: expected fixnum"
    | SOME x =>
        case b of
          V.Fix k =>
            if k < 0 then errAssert "fxbit-set?: negative bit index"
            else if k >= V.fixnumWidth then NumOk (V.Bool (x < 0))
            else bitwiseBitSetP (a, b)
        | V.Big kz =>
            if IntInf.< (kz, z0) then errAssert "fxbit-set?: negative bit index"
            else NumOk (V.Bool (x < 0))
        | _ => errAssert "fxbit-set?: expected exact integer index"

  fun fxCopyBit (a, b, c) =
    case (asFix a, asFix b, asFix c) of
      (SOME _, SOME k, SOME _) =>
        if k < 0 orelse k >= V.fixnumWidth then errAssert "fxcopy-bit: index out of range"
        else checkFixAll [a, b, c] "fxcopy-bit" (fn [x, y, z] => bitwiseCopyBit (x, y, z) | _ => errAssert "fxcopy-bit")
    | _ => errAssert "fxcopy-bit: expected fixnums"

  fun fxBitField (a, b, c) =
    case (asFix a, asFix b, asFix c) of
      (SOME _, SOME s, SOME e) =>
        if s < 0 orelse e < s orelse e >= V.fixnumWidth then errAssert "fxbit-field: invalid range"
        else checkFixAll [a, b, c] "fxbit-field" (fn [x, y, z] => bitwiseBitField (x, y, z) | _ => errAssert "fxbit-field")
    | _ => errAssert "fxbit-field: expected fixnums"

  fun fxCopyBitField (a, b, c, d) =
    case (asFix a, asFix b, asFix c, asFix d) of
      (SOME _, SOME s, SOME e, SOME _) =>
        if s < 0 orelse e < s orelse e >= V.fixnumWidth then errAssert "fxcopy-bit-field: invalid range"
        else checkFixAll [a, b, c, d] "fxcopy-bit-field"
          (fn [w, x, y, z] => bitwiseCopyBitField (w, x, y, z) | _ => errAssert "fxcopy-bit-field")
    | _ => errAssert "fxcopy-bit-field: expected fixnums"

  fun fxArithmeticShift (a, b) =
    case (asFix a, asFix b) of
      (SOME _, SOME s) =>
        if s <= ~(V.fixnumWidth) orelse s >= V.fixnumWidth then errAssert "fxarithmetic-shift: shift out of range"
        else checkFixAll [a, b] "fxarithmetic-shift" (fn [x, y] => bitwiseArithmeticShift (x, y) | _ => errAssert "fxarithmetic-shift")
    | _ => errAssert "fxarithmetic-shift: expected fixnums"

  fun fxArithmeticShiftLeft (a, b) =
    case (asFix a, asFix b) of
      (SOME _, SOME s) =>
        if s < 0 orelse s >= V.fixnumWidth then errAssert "fxarithmetic-shift-left: shift out of range"
        else checkFixAll [a, b] "fxarithmetic-shift-left" (fn [x, y] => bitwiseArithmeticShift (x, y) | _ => errAssert "fxarithmetic-shift-left")
    | _ => errAssert "fxarithmetic-shift-left: expected fixnums"

  fun fxArithmeticShiftRight (a, b) =
    case (asFix a, asFix b) of
      (SOME _, SOME s) =>
        if s < 0 orelse s >= V.fixnumWidth then errAssert "fxarithmetic-shift-right: shift out of range"
        else bitwiseArithmeticShift (a, V.Fix (~s))
    | _ => errAssert "fxarithmetic-shift-right: expected fixnums"

  fun fxRotateBitField (a, b, c, d) =
    case (asFix a, asFix b, asFix c, asFix d) of
      (SOME _, SOME s, SOME e, SOME k) =>
        if s < 0 orelse e < s orelse e >= V.fixnumWidth orelse k < 0 orelse k >= V.fixnumWidth then
          errAssert "fxrotate-bit-field: invalid range"
        else checkFixAll [a, b, c, d] "fxrotate-bit-field"
          (fn [w, x, y, z] => bitwiseRotateBitField (w, x, y, z) | _ => errAssert "fxrotate-bit-field")
    | _ => errAssert "fxrotate-bit-field: expected fixnums"

  fun fxReverseBitField (a, b, c) =
    case (asFix a, asFix b, asFix c) of
      (SOME _, SOME s, SOME e) =>
        if s < 0 orelse e < s orelse e >= V.fixnumWidth then errAssert "fxreverse-bit-field: invalid range"
        else checkFixAll [a, b, c] "fxreverse-bit-field"
          (fn [x, y, z] => bitwiseReverseBitField (x, y, z) | _ => errAssert "fxreverse-bit-field")
    | _ => errAssert "fxreverse-bit-field: expected fixnums"

  val op div = divNums
end
