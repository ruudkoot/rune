(* Full ANSI Common Lisp Chapter 12 numeric tower: 63-bit fixnums with bignum
   promotion, canonical ratios, 2-format IEEE floats (`SINGLE-FLOAT` binary32 and
   `DOUBLE-FLOAT` binary64), `Complex` with CLHS section 12.1.5.3 branch cuts, rounding,
   bitwise/byte ops, float inspection, and `random`
   (docs/plans/language/lisp.md, D9, D20, M7).

   Area: Compiler and languages *)
signature CL_NUM =
sig
  (* Error classification for numeric operations. *)
  datatype num_err =
      ErrType                             (* argument is not of the expected numeric subtype *)
    | ErrTypeOf of ClVal.cl_val * string  (* offending datum and expected CL type specifier *)
    | ErrDivZero                          (* division by zero *)
    | ErrDomain                           (* mathematical domain error *)
    | ErrOverflow                         (* floating-point or range overflow *)
    | ErrProgram                          (* wrong argument count or invalid specifier *)

  (* Result of a fallible numeric operation. *)
  datatype 'a num_res =
      NumOk of 'a               (* successful result *)
    | NumErr of num_err * string (* error classification and diagnostic message *)

  (* ---- Numeric predicates ---- *)

  (* `isNumber v` returns `true` iff `v` is any Common Lisp number. *)
  val isNumber : ClVal.cl_val -> bool

  (* `isReal v` returns `true` iff `v` is a non-complex Common Lisp real number. *)
  val isReal : ClVal.cl_val -> bool

  (* `isRational v` returns `true` iff `v` is an integer or ratio. *)
  val isRational : ClVal.cl_val -> bool

  (* `isInteger v` returns `true` iff `v` is a `Fixnum` or `Bignum`. *)
  val isInteger : ClVal.cl_val -> bool

  (* `isFixnum v` returns `true` iff `v` is a 63-bit immediate `Fixnum`. *)
  val isFixnum : ClVal.cl_val -> bool

  (* `isBignum v` returns `true` iff `v` is a `Bignum`. *)
  val isBignum : ClVal.cl_val -> bool

  (* `isRatio v` returns `true` iff `v` is a `Rat`. *)
  val isRatio : ClVal.cl_val -> bool

  (* `isFloat v` returns `true` iff `v` is `SFloat` or `DFloat`. *)
  val isFloat : ClVal.cl_val -> bool

  (* `isSingleFloat v` returns `true` iff `v` is `SFloat`. *)
  val isSingleFloat : ClVal.cl_val -> bool

  (* `isDoubleFloat v` returns `true` iff `v` is `DFloat`. *)
  val isDoubleFloat : ClVal.cl_val -> bool

  (* `isComplex v` returns `true` iff `v` is `Complex`. *)
  val isComplex : ClVal.cl_val -> bool

  (* `zerop v` returns `true` iff number `v` is numerically zero. *)
  val zerop : ClVal.cl_val -> bool num_res

  (* `plusp v` returns `true` iff real number `v` is strictly positive. *)
  val plusp : ClVal.cl_val -> bool num_res

  (* `minusp v` returns `true` iff real number `v` is strictly negative. *)
  val minusp : ClVal.cl_val -> bool num_res

  (* `evenp v` returns `true` iff integer `v` is even. *)
  val evenp : ClVal.cl_val -> bool num_res

  (* `oddp v` returns `true` iff integer `v` is odd. *)
  val oddp : ClVal.cl_val -> bool num_res

  (* ---- Arithmetic, contagion, and comparisons ---- *)

  (* `add xs` returns the Common Lisp sum of `xs` (`0` for `[]`). *)
  val add : ClVal.cl_val list -> ClVal.cl_val num_res

  (* `sub xs` negates a singleton or subtracts remaining elements in `xs`. *)
  val sub : ClVal.cl_val list -> ClVal.cl_val num_res

  (* `mul xs` returns the Common Lisp product of `xs` (`1` for `[]`). *)
  val mul : ClVal.cl_val list -> ClVal.cl_val num_res

  (* `divNums xs` computes the reciprocal of a singleton or divides `xs` left-to-right. *)
  val divNums : ClVal.cl_val list -> ClVal.cl_val num_res

  (* `abs v` computes the magnitude `|v|` of any number `v`. *)
  val abs : ClVal.cl_val -> ClVal.cl_val num_res

  (* `signum v` returns `-1`/`0`/`1` (or unit vector for non-zero complex `v`). *)
  val signum : ClVal.cl_val -> ClVal.cl_val num_res

  (* `conjugate v` returns the complex conjugate of `v`. *)
  val conjugate : ClVal.cl_val -> ClVal.cl_val num_res

  (* `phase v` returns the principal phase angle of `v` in `(-pi, pi]`. *)
  val phase : ClVal.cl_val -> ClVal.cl_val num_res

  (* `cis radians` computes `cos(radians) + i * sin(radians)` for real `radians`. *)
  val cis : ClVal.cl_val -> ClVal.cl_val num_res

  (* `min xs` returns the minimum of non-empty real list `xs` with float contagion. *)
  val min : ClVal.cl_val list -> ClVal.cl_val num_res

  (* `max xs` returns the maximum of non-empty real list `xs` with float contagion. *)
  val max : ClVal.cl_val list -> ClVal.cl_val num_res

  (* `numEq xs` tests ANSI `=` across numbers `xs`. *)
  val numEq : ClVal.cl_val list -> bool num_res

  (* `numNeq xs` tests ANSI `/=` (all pairwise unequal) across numbers `xs`. *)
  val numNeq : ClVal.cl_val list -> bool num_res

  (* `numLt xs` tests strictly increasing `<` across real numbers `xs`. *)
  val numLt : ClVal.cl_val list -> bool num_res

  (* `numGt xs` tests strictly decreasing `>` across real numbers `xs`. *)
  val numGt : ClVal.cl_val list -> bool num_res

  (* `numLe xs` tests non-decreasing `<=` across real numbers `xs`. *)
  val numLe : ClVal.cl_val list -> bool num_res

  (* `numGe xs` tests non-increasing `>=` across real numbers `xs`. *)
  val numGe : ClVal.cl_val list -> bool num_res

  (* `compareReal (a, b)` compares two real values, returning `NONE` if either is NaN. *)
  val compareReal : ClVal.cl_real * ClVal.cl_real -> order option

  (* ---- Division, rounding, and exact rational/complex constructors ---- *)

  (* `floor (n, d)` returns `(quotient, remainder)` rounding toward negative infinity. *)
  val floor : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res

  (* `ceiling (n, d)` returns `(quotient, remainder)` rounding toward positive infinity. *)
  val ceiling : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res

  (* `truncate (n, d)` returns `(quotient, remainder)` rounding toward zero. *)
  val truncate : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res

  (* `round (n, d)` returns `(quotient, remainder)` rounding to nearest integer, ties to even. *)
  val round : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res

  (* `ffloor (n, d)` returns float quotient and remainder rounding toward negative infinity. *)
  val ffloor : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res

  (* `fceiling (n, d)` returns float quotient and remainder rounding toward positive infinity. *)
  val fceiling : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res

  (* `ftruncate (n, d)` returns float quotient and remainder rounding toward zero. *)
  val ftruncate : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res

  (* `fround (n, d)` returns float quotient and remainder rounding to nearest, ties to even. *)
  val fround : ClVal.cl_val * ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val) num_res

  (* `modOp (n, d)` returns the floor remainder of `n / d`. *)
  val modOp : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res

  (* `remOp (n, d)` returns the truncating remainder of `n / d`. *)
  val remOp : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res

  (* `gcd xs` returns the non-negative greatest common divisor of integers `xs`. *)
  val gcd : ClVal.cl_val list -> ClVal.cl_val num_res

  (* `lcm xs` returns the non-negative least common multiple of integers `xs`. *)
  val lcm : ClVal.cl_val list -> ClVal.cl_val num_res

  (* `isqrt n` returns the integer floor square root of non-negative integer `n`. *)
  val isqrt : ClVal.cl_val -> ClVal.cl_val num_res

  (* `numerator q` returns the reduced numerator of rational `q`. *)
  val numerator : ClVal.cl_val -> ClVal.cl_val num_res

  (* `denominator q` returns the positive reduced denominator of rational `q`. *)
  val denominator : ClVal.cl_val -> ClVal.cl_val num_res

  (* `rational x` converts real `x` to its exact rational representation. *)
  val rational : ClVal.cl_val -> ClVal.cl_val num_res

  (* `rationalize x` returns the simplest rational within float precision of `x`. *)
  val rationalize : ClVal.cl_val -> ClVal.cl_val num_res

  (* `realpart z` returns the real part of number `z`. *)
  val realpart : ClVal.cl_val -> ClVal.cl_val num_res

  (* `imagpart z` returns the imaginary part of number `z`. *)
  val imagpart : ClVal.cl_val -> ClVal.cl_val num_res

  (* `complex (re, imOpt)` constructs a canonical complex or real number per CLHS. *)
  val complex : ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res

  (* `floatConv (x, protoOpt)` converts real `x` to `SFloat` or the float format of `protoOpt`. *)
  val floatConv : ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res

  (* ---- Transcendentals & CLHS section 12.1.5.3 branch cuts ---- *)

  (* `exp z` computes `e^z` preserving single/double float contagion. *)
  val exp : ClVal.cl_val -> ClVal.cl_val num_res

  (* `expt (b, e)` computes `b^e` with exact rational/integer power preservation. *)
  val expt : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res

  (* `ln (z, baseOpt)` computes natural logarithm or logarithm in `baseOpt`. *)
  val ln : ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res

  (* `sqrt z` computes the principal square root of `z` per CLHS section 12.1.5.3. *)
  val sqrt : ClVal.cl_val -> ClVal.cl_val num_res

  (* `sin z` computes circular sine of `z`. *)
  val sin : ClVal.cl_val -> ClVal.cl_val num_res

  (* `cos z` computes circular cosine of `z`. *)
  val cos : ClVal.cl_val -> ClVal.cl_val num_res

  (* `tan z` computes circular tangent of `z`. *)
  val tan : ClVal.cl_val -> ClVal.cl_val num_res

  (* `asin z` computes principal inverse sine per CLHS section 12.1.5.3 branch cuts. *)
  val asin : ClVal.cl_val -> ClVal.cl_val num_res

  (* `acos z` computes principal inverse cosine per CLHS section 12.1.5.3 branch cuts. *)
  val acos : ClVal.cl_val -> ClVal.cl_val num_res

  (* `atan1 z` computes single-argument inverse tangent per CLHS section 12.1.5.3. *)
  val atan1 : ClVal.cl_val -> ClVal.cl_val num_res

  (* `atan2 (y, x)` computes two-argument real arctangent `atan(y / x)`. *)
  val atan2 : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res

  (* `sinh z` computes hyperbolic sine of `z`. *)
  val sinh : ClVal.cl_val -> ClVal.cl_val num_res

  (* `cosh z` computes hyperbolic cosine of `z`. *)
  val cosh : ClVal.cl_val -> ClVal.cl_val num_res

  (* `tanh z` computes hyperbolic tangent of `z`. *)
  val tanh : ClVal.cl_val -> ClVal.cl_val num_res

  (* `asinh z` computes inverse hyperbolic sine per CLHS section 12.1.5.3 branch cuts. *)
  val asinh : ClVal.cl_val -> ClVal.cl_val num_res

  (* `acosh z` computes inverse hyperbolic cosine per CLHS section 12.1.5.3 branch cuts. *)
  val acosh : ClVal.cl_val -> ClVal.cl_val num_res

  (* `atanh z` computes inverse hyperbolic tangent per CLHS section 12.1.5.3 branch cuts. *)
  val atanh : ClVal.cl_val -> ClVal.cl_val num_res

  (* ---- Bitwise, byte-specifier, float-inspection, and random ops ---- *)

  (* `boole (opCode, a, b)` evaluates one of the 16 CL `BOOLE-*` bitwise operations `0..15`. *)
  val boole : int * ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res

  (* `ash (n, count)` shifts exact integer `n` left by `count` (or arithmetic right when negative). *)
  val ash : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res

  (* `logand xs` computes bitwise AND of integers `xs` (`-1` for `[]`). *)
  val logand : ClVal.cl_val list -> ClVal.cl_val num_res

  (* `logior xs` computes bitwise inclusive OR of integers `xs` (`0` for `[]`). *)
  val logior : ClVal.cl_val list -> ClVal.cl_val num_res

  (* `logxor xs` computes bitwise exclusive OR of integers `xs` (`0` for `[]`). *)
  val logxor : ClVal.cl_val list -> ClVal.cl_val num_res

  (* `logeqv xs` computes bitwise equivalence (XNOR) of integers `xs` (`-1` for `[]`). *)
  val logeqv : ClVal.cl_val list -> ClVal.cl_val num_res

  (* `lognand (a, b)` computes bitwise `lognot (logand (a, b))`. *)
  val lognand : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res

  (* `lognor (a, b)` computes bitwise `lognot (logior (a, b))`. *)
  val lognor : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res

  (* `logandc1 (a, b)` computes bitwise `(lognot a) & b`. *)
  val logandc1 : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res

  (* `logandc2 (a, b)` computes bitwise `a & (lognot b)`. *)
  val logandc2 : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res

  (* `logorc1 (a, b)` computes bitwise `(lognot a) | b`. *)
  val logorc1 : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res

  (* `logorc2 (a, b)` computes bitwise `a | (lognot b)`. *)
  val logorc2 : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res

  (* `lognot n` computes bitwise two's-complement negation of integer `n`. *)
  val lognot : ClVal.cl_val -> ClVal.cl_val num_res

  (* `logtest (a, b)` returns `true` iff `logand (a, b) <> 0`. *)
  val logtest : ClVal.cl_val * ClVal.cl_val -> bool num_res

  (* `logbitp (idx, n)` returns `true` iff bit `idx` of integer `n` is `1`. *)
  val logbitp : ClVal.cl_val * ClVal.cl_val -> bool num_res

  (* `logcount n` counts `1` bits for `n >= 0` or `0` bits for `n < 0`. *)
  val logcount : ClVal.cl_val -> ClVal.cl_val num_res

  (* `integerLength n` returns the minimum bits needed to represent two's-complement `n`. *)
  val integerLength : ClVal.cl_val -> ClVal.cl_val num_res

  (* `ldb (size, pos, n)` extracts unsigned byte of width `size` at bit `pos` from `n`. *)
  val ldb : int * int * ClVal.cl_val -> ClVal.cl_val num_res

  (* `ldbTest (size, pos, n)` returns `true` iff any bit in byte `(size, pos)` of `n` is non-zero. *)
  val ldbTest : int * int * ClVal.cl_val -> bool num_res

  (* `maskField (size, pos, n)` extracts byte `(size, pos)` kept at its bit position `pos`. *)
  val maskField : int * int * ClVal.cl_val -> ClVal.cl_val num_res

  (* `dpb (newByte, size, pos, n)` deposits low `size` bits of `newByte` into `n` at `pos`. *)
  val dpb : ClVal.cl_val * int * int * ClVal.cl_val -> ClVal.cl_val num_res

  (* `depositField (newByte, size, pos, n)` replaces bits `[pos, pos+size)` of `n` from `newByte`. *)
  val depositField : ClVal.cl_val * int * int * ClVal.cl_val -> ClVal.cl_val num_res

  (* `decodeFloat f` returns `(significand, exponent, sign)` preserving single/double float format. *)
  val decodeFloat : ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val * ClVal.cl_val) num_res

  (* `integerDecodeFloat f` returns `(mantissa, exponent, sign)` for float `f`. *)
  val integerDecodeFloat : ClVal.cl_val -> (ClVal.cl_val * ClVal.cl_val * ClVal.cl_val) num_res

  (* `scaleFloat (f, k)` computes `f * 2^k` in `f`'s float format. *)
  val scaleFloat : ClVal.cl_val * ClVal.cl_val -> ClVal.cl_val num_res

  (* `floatRadix f` returns `2` for float `f`. *)
  val floatRadix : ClVal.cl_val -> ClVal.cl_val num_res

  (* `floatSign (f1, f2Opt)` returns a float of `f1`'s sign and `f2Opt`'s magnitude (or `1.0`). *)
  val floatSign : ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res

  (* `floatDigits f` returns `24` for `SFloat` or `53` for `DFloat`. *)
  val floatDigits : ClVal.cl_val -> ClVal.cl_val num_res

  (* `floatPrecision f` returns `0` for `0.0` else `floatDigits f` (or subnormal precision). *)
  val floatPrecision : ClVal.cl_val -> ClVal.cl_val num_res

  (* `defaultRandomState` is the global default `*RANDOM-STATE*` cell. *)
  val defaultRandomState : ClVal.cl_val

  (* `makeRandomState argOpt` creates or copies a `RandomState` per CLHS `make-random-state`. *)
  val makeRandomState : ClVal.cl_val option -> ClVal.cl_val num_res

  (* `random (limit, stateOpt)` draws a uniform random number in `[0, limit)`. *)
  val random : ClVal.cl_val * ClVal.cl_val option -> ClVal.cl_val num_res

  (* `formatReal (isSingle, r)` formats IEEE float `r` in readable CL notation. *)
  val formatReal : bool * real -> string

  (* `floatShortestDigits (isSingle, r)` computes the shortest round-trip
     decimal digits and exponent `(digits, exp10)` for positive finite float `r`.

     Uses Burger-Dybvig (1996) so that `0.<digits> * 10^exp10` rounds back to
     `r` in IEEE binary32 (`isSingle = true`) or binary64 (`false`). *)
  val floatShortestDigits : bool * real -> string * int
end
