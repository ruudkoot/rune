(* Arbitrary-precision exact rational numbers over `IntInf.int`, maintained in
   canonical reduced form with positive denominators.

   Every value `r` of type `t` satisfies `den r > 0`, `gcd (|num r|, den r) = 1`,
   and `num r = 0` implies `den r = 1`. Because the representation is canonical,
   structural equality `=` on `t` agrees with mathematical equality.

   Area: Mathematics, time, and finance *)
signature RATIONAL =
sig
  (* ---- Types and exceptions ---- *)

  (* The type of canonical exact rational numbers, admitting structural equality. *)
  eqtype t

  (* Raised when constructing a rational with denominator zero or dividing by zero. *)
  exception DivByZero

  (* ---- Constants and constructors ---- *)

  (* The rational number zero (`0/1`). *)
  val zero : t

  (* The rational number one (`1/1`). *)
  val one : t

  (* `fromInt n` is the integer `n` as a rational number `n/1`.

     Example: `toString (fromInt ~7) = "-7"` *)
  val fromInt : int -> t

  (* `fromIntInf n` is the arbitrary-precision integer `n` as a rational `n/1`. *)
  val fromIntInf : IntInf.int -> t

  (* `make (p, q)` is the canonical reduced rational representing `p / q`.

     Raises: `DivByZero` if `q` is zero.

     Example: `toString (make (IntInf.fromInt 6, IntInf.fromInt ~4)) = "-3/2"` *)
  val make : IntInf.int * IntInf.int -> t

  (* ---- Inspection ---- *)

  (* `num r` is the signed numerator of `r` in canonical reduced form.

     Example: `num (make (IntInf.fromInt 6, IntInf.fromInt ~4)) = IntInf.fromInt ~3` *)
  val num : t -> IntInf.int

  (* `den r` is the strictly positive denominator of `r` in canonical reduced form.

     Example: `den (make (IntInf.fromInt 6, IntInf.fromInt ~4)) = IntInf.fromInt 2` *)
  val den : t -> IntInf.int

  (* `isInt r` is `true` when `r` is an integer (`den r = 1`).

     Example: `isInt (fromInt 3) andalso not (isInt (make (IntInf.fromInt 3, IntInf.fromInt 2)))` *)
  val isInt : t -> bool

  (* `isZero r` is `true` when `r` equals `zero`.

     Example: `isZero zero andalso not (isZero one)` *)
  val isZero : t -> bool

  (* `sign r` is `~1`, `0`, or `1` as `r` is negative, zero, or positive.

     Example: `sign (fromInt ~5) = ~1 andalso sign zero = 0 andalso sign one = 1` *)
  val sign : t -> int

  (* ---- Arithmetic ---- *)

  (* `x + y` is the exact sum of `x` and `y`.

     Example: `toString (make (IntInf.fromInt 1, IntInf.fromInt 2) + make (IntInf.fromInt 1, IntInf.fromInt 3)) = "5/6"` *)
  val + : t * t -> t

  (* `x - y` is the exact difference of `x` and `y`.

     Example: `toString (make (IntInf.fromInt 1, IntInf.fromInt 2) - make (IntInf.fromInt 1, IntInf.fromInt 3)) = "1/6"` *)
  val - : t * t -> t

  (* `x * y` is the exact product of `x` and `y`.

     Example: `toString (make (IntInf.fromInt 2, IntInf.fromInt 3) * make (IntInf.fromInt 9, IntInf.fromInt 4)) = "3/2"` *)
  val * : t * t -> t

  (* `x / y` is the exact quotient of `x` divided by `y`.

     Raises: `DivByZero` if `y` is zero.

     Example: `toString (make (IntInf.fromInt 2, IntInf.fromInt 3) / make (IntInf.fromInt 4, IntInf.fromInt 9)) = "3/2"` *)
  val / : t * t -> t

  (* `~x` is the additive inverse of `x`.

     Example: `~ (fromInt 3) = fromInt ~3` *)
  val ~ : t -> t

  (* `abs x` is the non-negative magnitude of `x`.

     Example: `abs (fromInt ~4) = fromInt 4` *)
  val abs : t -> t

  (* `inv x` is the multiplicative inverse `1 / x`.

     Raises: `DivByZero` if `x` is zero.

     Example: `toString (inv (make (IntInf.fromInt ~2, IntInf.fromInt 3))) = "-3/2"` *)
  val inv : t -> t

  (* `pow (x, n)` is `x` raised to the integer power `n`, with `pow (x, 0) = one`.

     Negative exponents invert `x` before exponentiating.

     Raises: `DivByZero` if `x` is zero and `n` is negative.

     Example: `toString (pow (make (IntInf.fromInt 2, IntInf.fromInt 3), ~2)) = "9/4"` *)
  val pow : t * int -> t

  (* ---- Ordering ---- *)

  (* `compare (x, y)` compares `x` and `y` in the standard total order on rationals.

     Example: `compare (make (IntInf.fromInt 1, IntInf.fromInt 3), make (IntInf.fromInt 1, IntInf.fromInt 2)) = LESS` *)
  val compare : t * t -> order

  (* `x < y` is `true` when `x` is strictly less than `y`. *)
  val < : t * t -> bool

  (* `x <= y` is `true` when `x` is less than or equal to `y`. *)
  val <= : t * t -> bool

  (* `x > y` is `true` when `x` is strictly greater than `y`. *)
  val > : t * t -> bool

  (* `x >= y` is `true` when `x` is greater than or equal to `y`. *)
  val >= : t * t -> bool

  (* `min (x, y)` is the smaller of `x` and `y`. *)
  val min : t * t -> t

  (* `max (x, y)` is the larger of `x` and `y`. *)
  val max : t * t -> t

  (* ---- Rounding and conversions ---- *)

  (* `floor x` is the greatest integer less than or equal to `x`.

     Example: `floor (make (IntInf.fromInt ~7, IntInf.fromInt 2)) = IntInf.fromInt ~4` *)
  val floor : t -> IntInf.int

  (* `ceil x` is the least integer greater than or equal to `x`.

     Example: `ceil (make (IntInf.fromInt 7, IntInf.fromInt 2)) = IntInf.fromInt 4` *)
  val ceil : t -> IntInf.int

  (* `trunc x` is `x` rounded toward zero to an integer.

     Example: `trunc (make (IntInf.fromInt ~7, IntInf.fromInt 2)) = IntInf.fromInt ~3` *)
  val trunc : t -> IntInf.int

  (* `round x` is the integer nearest to `x`, breaking half-integer ties to even.

     Example: `round (make (IntInf.fromInt 5, IntInf.fromInt 2)) = IntInf.fromInt 2` *)
  val round : t -> IntInf.int

  (* `gcd (a, b)` is the non-negative greatest common divisor of `a` and `b`, with `gcd (0, 0) = 0`.

     Example: `gcd (IntInf.fromInt ~12, IntInf.fromInt 18) = IntInf.fromInt 6` *)
  val gcd : IntInf.int * IntInf.int -> IntInf.int

  (* `lcm (a, b)` is the non-negative least common multiple of `a` and `b`, with `lcm (0, b) = 0`.

     Example: `lcm (IntInf.fromInt ~4, IntInf.fromInt 6) = IntInf.fromInt 12` *)
  val lcm : IntInf.int * IntInf.int -> IntInf.int

  (* `toReal x` is the IEEE-754 binary64 floating-point value nearest to `x`.

     Uses bit-length scaling and single nearest-even rounding so large
     numerators and denominators do not spuriously overflow.

     Example: `Real.== (toReal (make (IntInf.fromInt 3, IntInf.fromInt 4)), 0.75)` *)
  val toReal : t -> real

  (* `toReal32 x` is the IEEE-754 binary32 floating-point value nearest to `x`.

     Uses bit-length scaling and single nearest-even rounding directly to
     binary32 without intermediate binary64 double-rounding.

     Example: `Real32.== (toReal32 (make (IntInf.fromInt 3, IntInf.fromInt 4)), Real32.fromLarge IEEEReal.TO_NEAREST 0.75)` *)
  val toReal32 : t -> Real32.real

  (* `fromRealExact x` is the exact rational value of the finite binary64 `x`, or `NONE` for NaN and infinities.

     Decomposes `x` exactly via `Real.toManExp`, handling normal and subnormal
     values without rounding loss.

     Example: `fromRealExact 0.75 = SOME (make (IntInf.fromInt 3, IntInf.fromInt 4))` *)
  val fromRealExact : real -> t option

  (* `rationalize (x, eps)` is the simplest rational within `eps` of `x`, or `NONE` on invalid inputs.

     Returns `NONE` when `x` or `eps` is non-finite or `eps` is negative.
     Otherwise returns the unique fraction `p/q` in `[x - eps, x + eps]`
     minimizing `q > 0` and then `|p|`, computed via continued fractions.

     Example: `Option.map toString (rationalize (3.141592653589793, 1.0E~6)) = SOME "355/113"` *)
  val rationalize : real * real -> t option

  (* `rationalizeExact (x, eps)` is the simplest rational within `eps` of `x`, or `NONE` if `eps` is negative.

     Returns `NONE` when `eps < zero`. Otherwise returns the unique fraction
     `p/q` in `[x - eps, x + eps]` minimizing `q > 0` and then `|p|`,
     computed via continued fractions.

     Example: `Option.map toString (rationalizeExact (make (IntInf.fromInt 3, IntInf.fromInt 10), make (IntInf.fromInt 1, IntInf.fromInt 10))) = SOME "1/3"` *)
  val rationalizeExact : t * t -> t option

  (* `toString x` formats `x` as `"p"` when integral or `"p/q"` otherwise, using ASCII `"-"` for negatives.

     Example: `toString (make (IntInf.fromInt ~3, IntInf.fromInt 4)) = "-3/4"` *)
  val toString : t -> string

  (* `fromString s` parses a rational from `s`, returning `NONE` if malformed or if the denominator is zero.

     Accepts optional leading and trailing whitespace, leading `"+"`, `"-"`,
     or `"~"` signs, integer form `"p"`, fraction form `"p/q"`, and Prolog
     rational form `"p r q"` or `"prq"`.

     Example: `Option.map toString (fromString " ~6 / 4 ") = SOME "-3/2"` *)
  val fromString : string -> t option
end
