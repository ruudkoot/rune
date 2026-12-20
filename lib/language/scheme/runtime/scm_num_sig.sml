(* Full Scheme exact/inexact numeric tower, division operators, exact
   rationalize, R6RS/C99 Annex G complex branch cuts with `-0.0` preservation,
   shortest float formatting, numeric parsing, and fixnum/flonum/bitwise
   primitives (docs/plans/language/scheme.md, M7).

   Area: Compiler and languages *)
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
