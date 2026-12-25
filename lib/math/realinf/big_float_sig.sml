(* Canonical arbitrary-precision dyadic floating-point numbers with explicit bit
   precision and all five IEEE-754 rounding modes.

   Every finite nonzero value is normalized as `man * 2^exp` with odd `man` and
   unbounded `exp : IntInf.int`. Arithmetic operations never rely on hidden
   global precision state.

   Area: Mathematics, time, and finance

   Equivalents: MPFR `mpfr_t`; FLINT `arf_t`. *)
signature BIG_FLOAT =
sig
  (* ---- Types ---- *)

  (* Arbitrary-precision dyadic float (`Zero`, finite odd-mantissa `man * 2^exp`, `+/-inf`, or `NaN`). *)
  type t

  (* All five IEEE-754 rounding directions. *)
  datatype rounding =
      ToNearestEven (* Round to nearest representable value, ties to even significand. *)
    | ToPosInf      (* Round toward `+infinity` (ceiling). *)
    | ToNegInf      (* Round toward `-infinity` (floor). *)
    | ToZero        (* Round toward zero (truncation). *)
    | AwayFromZero  (* Round away from zero. *)

  (* Value classification of a `BigFloat.t`. *)
  datatype class =
      ClassZero   (* Exact zero. *)
    | ClassFinite (* Nonzero finite dyadic rational `man * 2^exp`. *)
    | ClassPosInf (* Positive infinity. *)
    | ClassNegInf (* Negative infinity. *)
    | ClassNan    (* Not a number. *)

  (* ---- Operational defaults ---- *)

  (* Maximum bit precision permitted by default (`1048576` bits). *)
  val maxPrecBits : int

  (* Maximum decimal/binary exponent magnitude permitted during parsing (`1000000000`). *)
  val maxExpBits : IntInf.int

  (* ---- Constants and constructors ---- *)

  (* Exact zero (`0`). *)
  val zero : t

  (* Exact one (`1`). *)
  val one : t

  (* Exact minus one (`~1`). *)
  val negOne : t

  (* Positive infinity (`+inf`). *)
  val posInf : t

  (* Negative infinity (`-inf`). *)
  val negInf : t

  (* Quiet not-a-number (`NaN`). *)
  val nan : t

  (* `fromInt n` constructs the exact dyadic value `n`.

     Example: `toDecimalString (6, ToNearestEven, fromInt ~42) = "-42"` *)
  val fromInt : int -> t

  (* `fromIntInf n` constructs the exact dyadic value `n`. *)
  val fromIntInf : IntInf.int -> t

  (* `fromManExp (man, exp)` constructs the exact canonical dyadic `man * 2^exp`. *)
  val fromManExp : IntInf.int * IntInf.int -> t

  (* `from2Exp e` constructs the exact power of two `2^e`. *)
  val from2Exp : IntInf.int -> t

  (* `fromRealExact x` converts IEEE-754 binary64 `x` losslessly to a `BigFloat.t`. *)
  val fromRealExact : real -> t

  (* `fromRational (prec, mode, q)` rounds exact rational `q` once to `prec` bits in `mode`.

     Raises: `MathError.Error` with `Precision` or `Budget` if `prec < 1` or `prec > maxPrecBits`. *)
  val fromRational : int * rounding * Rational.t -> t

  (* `fromString (prec, mode, s)` parses a decimal or hex float string and rounds once to `prec` bits.

     Returns `NONE` if `s` is malformed or its exponent exceeds `maxExpBits`. *)
  val fromString : int * rounding * string -> t option

  (* ---- Classification, inspection and ordering ---- *)

  (* `classOf x` returns the classification of `x`. *)
  val classOf : t -> class

  (* `isZero x` returns `true` iff `x` is exact zero. *)
  val isZero : t -> bool

  (* `isFinite x` returns `true` iff `x` is zero or finite nonzero. *)
  val isFinite : t -> bool

  (* `isInf x` returns `true` iff `x` is `+inf` or `-inf`. *)
  val isInf : t -> bool

  (* `isNan x` returns `true` iff `x` is `NaN`. *)
  val isNan : t -> bool

  (* `sign x` returns `~1`, `0`, or `1` as `x` is negative, zero, or positive.

     Raises: `MathError.Error` with `Domain` if `x` is `NaN`. *)
  val sign : t -> int

  (* `toManExp x` returns `SOME {man, exp}` with odd `man` for finite nonzero `x`, else `NONE`. *)
  val toManExp : t -> {man : IntInf.int, exp : IntInf.int} option

  (* `bitLength x` returns the exact significant bit length of finite `x` (`0` for zero). *)
  val bitLength : t -> int

  (* `magUpper x` returns an upper `Mag.t` bound on `|x|`. *)
  val magUpper : t -> Mag.t

  (* `magLower x` returns a lower `Mag.t` bound on `|x|`. *)
  val magLower : t -> Mag.t

  (* `equal (x, y)` returns IEEE numerical equality (`false` if either operand is `NaN`). *)
  val equal : t * t -> bool

  (* `same (x, y)` returns canonical structural equality (`same (nan, nan) = true`). *)
  val same : t * t -> bool

  (* `compare (x, y)` compares two non-`NaN` floats totally.

     Raises: `MathError.Error` with `Domain` if either operand is `NaN`. *)
  val compare : t * t -> order

  (* `lt (x, y)` returns `true` iff `x < y` (false if either is `NaN`). *)
  val lt : t * t -> bool

  (* `le (x, y)` returns `true` iff `x <= y` (false if either is `NaN`). *)
  val le : t * t -> bool

  (* `gt (x, y)` returns `true` iff `x > y` (false if either is `NaN`). *)
  val gt : t * t -> bool

  (* `ge (x, y)` returns `true` iff `x >= y` (false if either is `NaN`). *)
  val ge : t * t -> bool

  (* `min (x, y)` returns the smaller of `x` and `y`, or `NaN` if either is `NaN`. *)
  val min : t * t -> t

  (* `max (x, y)` returns the larger of `x` and `y`, or `NaN` if either is `NaN`. *)
  val max : t * t -> t

  (* ---- Correctly rounded arithmetic ---- *)

  (* `neg x` returns the exact additive inverse `-x`. *)
  val neg : t -> t

  (* `abs x` returns the exact magnitude `|x|`. *)
  val abs : t -> t

  (* `mul2Exp (x, e)` returns the exact product `x * 2^e`. *)
  val mul2Exp : t * IntInf.int -> t

  (* `round (prec, mode, x)` rounds `x` once to `prec` significant bits using `mode`.

     Raises: `MathError.Error` with `Precision` or `Budget` if `prec < 1` or `prec > maxPrecBits`. *)
  val round : int * rounding * t -> t

  (* `add (prec, mode, x, y)` computes `x + y` with a single rounding to `prec` bits. *)
  val add : int * rounding * t * t -> t

  (* `sub (prec, mode, x, y)` computes `x - y` with a single rounding to `prec` bits. *)
  val sub : int * rounding * t * t -> t

  (* `mul (prec, mode, x, y)` computes `x * y` with a single rounding to `prec` bits. *)
  val mul : int * rounding * t * t -> t

  (* `divide (prec, mode, x, y)` computes `x / y` with a single rounding to `prec` bits. *)
  val divide : int * rounding * t * t -> t

  (* `inv (prec, mode, x)` computes `1 / x` with a single rounding to `prec` bits. *)
  val inv : int * rounding * t -> t

  (* `sqr (prec, mode, x)` computes `x^2` with a single rounding to `prec` bits. *)
  val sqr : int * rounding * t -> t

  (* `sqrt (prec, mode, x)` computes `sqrt x` with a single rounding to `prec` bits (`NaN` for `x < 0`). *)
  val sqrt : int * rounding * t -> t

  (* `fma (prec, mode, a, b, c)` computes `a * b + c` with a single rounding to `prec` bits. *)
  val fma : int * rounding * t * t * t -> t

  (* ---- Integral rounding and conversions ---- *)

  (* `floor x` returns the greatest integer `<= x`.

     Raises: `MathError.Error` with `Domain` if `x` is not finite, or `Budget` if exponent exceeds `maxPrecBits`. *)
  val floor : t -> IntInf.int

  (* `ceil x` returns the least integer `>= x`.

     Raises: `MathError.Error` with `Domain` if `x` is not finite, or `Budget` if exponent exceeds `maxPrecBits`. *)
  val ceil : t -> IntInf.int

  (* `trunc x` rounds finite `x` toward zero to an `IntInf.int`.

     Raises: `MathError.Error` with `Domain` if `x` is not finite, or `Budget` if exponent exceeds `maxPrecBits`. *)
  val trunc : t -> IntInf.int

  (* `roundInt x` rounds finite `x` to nearest integer, ties to even.

     Raises: `MathError.Error` with `Domain` if `x` is not finite, or `Budget` if exponent exceeds `maxPrecBits`. *)
  val roundInt : t -> IntInf.int

  (* `toRational x` converts finite `x` losslessly to a `Rational.t`, or `NONE` if non-finite. *)
  val toRational : t -> Rational.t option

  (* `toReal (mode, x)` rounds `x` once to IEEE-754 binary64 using `mode`. *)
  val toReal : rounding * t -> real

  (* ---- Formatting ---- *)

  (* `toDecimalString (sigDigits, mode, x)` formats `x` in decimal with `sigDigits` significant digits. *)
  val toDecimalString : int * rounding * t -> string

  (* `toHexString x` formats `x` losslessly as hexadecimal binary floating-point (`0x...p...`). *)
  val toHexString : t -> string

  (* `pretty (sigDigits, x)` builds a `Compiler.pretty` document for REPL display of `x`. *)
  val pretty : int * t -> Compiler.pretty
end
