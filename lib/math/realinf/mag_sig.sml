(* Fast unsigned error-radius bounds with 30-bit significand and unbounded
   exponent, modeled on Arb `mag_t`.

   Upper-bound operations round strictly upward in O(1) time; `*Lower` helpers
   round strictly downward for denominator bounds and separation checks.

   Area: Mathematics, time, and finance

   Equivalents: FLINT `mag_t`. *)
signature MAG =
sig
  (* ---- Types ---- *)

  (* Unsigned non-negative error bound: zero, finite `m * 2^(e - 30)`, or `+inf`. *)
  type t

  (* ---- Constants and constructors ---- *)

  (* Exact zero radius (`0`). *)
  val zero : t

  (* Exact unit radius (`1`). *)
  val one : t

  (* Positive infinity bound (`+inf`), representing an unbounded error radius. *)
  val posInf : t

  (* `fromInt n` returns an exact upper bound for `|n|`.

     Example: `isZero (fromInt 0) andalso not (isZero (fromInt 5))` *)
  val fromInt : int -> t

  (* `fromIntInf n` returns a tight upper bound for `|n|`. *)
  val fromIntInf : IntInf.int -> t

  (* `fromIntInfLower n` returns a tight lower bound for `|n|`. *)
  val fromIntInfLower : IntInf.int -> t

  (* `from2Exp e` returns the exact radius `2^e`. *)
  val from2Exp : IntInf.int -> t

  (* `fromReal x` returns an upper bound for `|x|`, or `posInf` for non-finite `x`. *)
  val fromReal : real -> t

  (* ---- Inspection and ordering ---- *)

  (* `isZero r` returns `true` iff `r` is exact zero. *)
  val isZero : t -> bool

  (* `isFinite r` returns `true` iff `r` is not `posInf`. *)
  val isFinite : t -> bool

  (* `isInf r` returns `true` iff `r` is `posInf`. *)
  val isInf : t -> bool

  (* `toManExp r` returns `SOME {man, exp}` with `2^29 <= man < 2^30` for positive finite `r`, else `NONE`. *)
  val toManExp : t -> {man : int, exp : IntInf.int} option

  (* `toReal r` converts `r` upward to IEEE-754 binary64, returning `Real.posInf` on overflow. *)
  val toReal : t -> real

  (* `compare (a, b)` orders two bounds totally (`zero < finite < posInf`).

     Example: `compare (zero, one) = LESS` *)
  val compare : t * t -> order

  (* `min (a, b)` returns the smaller of `a` and `b`. *)
  val min : t * t -> t

  (* `max (a, b)` returns the larger of `a` and `b`. *)
  val max : t * t -> t

  (* ---- Arithmetic ---- *)

  (* `mul2Exp (r, e)` scales `r` exactly by `2^e`. *)
  val mul2Exp : t * IntInf.int -> t

  (* `add (a, b)` returns an upper bound for `a + b`. *)
  val add : t * t -> t

  (* `add2Exp (r, e)` returns an upper bound for `r + 2^e`. *)
  val add2Exp : t * IntInf.int -> t

  (* `subLower (a, b)` returns a non-negative lower bound for `max (0, a - b)`. *)
  val subLower : t * t -> t

  (* `mul (a, b)` returns an upper bound for `a * b` (`0 * inf = 0`). *)
  val mul : t * t -> t

  (* `mulLower (a, b)` returns a lower bound for `a * b`. *)
  val mulLower : t * t -> t

  (* `divide (a, b)` returns an upper bound for `a / b`, or `posInf` if `b` is zero. *)
  val divide : t * t -> t

  (* `divideLower (a, b)` returns a lower bound for `a / b`, or `zero` if `b` is infinite. *)
  val divideLower : t * t -> t

  (* `inv r` returns an upper bound for `1 / r`, or `posInf` if `r` is zero. *)
  val inv : t -> t

  (* `invLower r` returns a lower bound for `1 / r`, or `zero` if `r` is infinite. *)
  val invLower : t -> t

  (* `sqr r` returns an upper bound for `r^2`. *)
  val sqr : t -> t

  (* `sqrt r` returns an upper bound for `sqrt r`. *)
  val sqrt : t -> t

  (* `sqrtLower r` returns a lower bound for `sqrt r`. *)
  val sqrtLower : t -> t

  (* `rsqrt r` returns an upper bound for `1 / sqrt r`. *)
  val rsqrt : t -> t

  (* `pow (r, n)` returns an upper bound for `r^n` with `n >= 0`.

     Raises: `MathError.Error` with `Domain` if `n < 0`. *)
  val pow : t * int -> t

  (* ---- Transcendental error bounds ---- *)

  (* `exp r` returns an upper bound for `exp r`. *)
  val exp : t -> t

  (* `expm1 r` returns an upper bound for `exp r - 1` without cancellation near zero. *)
  val expm1 : t -> t

  (* `expNeg r` returns an upper bound for `exp (~r)`. *)
  val expNeg : t -> t

  (* `log1p r` returns an upper bound for `ln (1 + r)` without cancellation near zero. *)
  val log1p : t -> t

  (* `geomSeries (c, n)` returns an upper bound for `sum_{k >= n} c^k`, or `posInf` if `c >= 1`.

     Raises: `MathError.Error` with `Domain` if `n < 0`. *)
  val geomSeries : t * int -> t

  (* ---- Formatting ---- *)

  (* `toString r` formats `r` in compact scientific notation (e.g. `"1.2e-20"`, `"0"`, `"inf"`). *)
  val toString : t -> string
end
