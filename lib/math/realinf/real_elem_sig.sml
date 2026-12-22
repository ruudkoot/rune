(* Rigorous real elementary functions on `RealBall.t` using range reduction,
   Paterson-Stockmeyer rectangular splitting, binary splitting, and AGM.

   Area: Mathematics, time, and finance *)
signature REAL_ELEM =
sig
  (* ---- Exponential, logarithmic, power and AGM ---- *)

  (* `exp prec x` computes a certified enclosure of `e^x` at `prec` bits.

     Example: `RealBall.containsInt (exp 64 RealBall.zero, IntInf.fromInt 1)` *)
  val exp : int -> RealBall.t -> RealBall.t

  (* `expm1 prec x` computes `e^x - 1` accurately without cancellation near zero. *)
  val expm1 : int -> RealBall.t -> RealBall.t

  (* `exp2 prec x` computes `2^x` at `prec` bits. *)
  val exp2 : int -> RealBall.t -> RealBall.t

  (* `exp10 prec x` computes `10^x` at `prec` bits. *)
  val exp10 : int -> RealBall.t -> RealBall.t

  (* `ln prec x` computes the natural logarithm `ln x` (`indeterminate` if `x` is not strictly positive). *)
  val ln : int -> RealBall.t -> RealBall.t

  (* `log1p prec x` computes `ln (1 + x)` accurately without cancellation near zero. *)
  val log1p : int -> RealBall.t -> RealBall.t

  (* `log2 prec x` computes the base-2 logarithm of `x`. *)
  val log2 : int -> RealBall.t -> RealBall.t

  (* `log10 prec x` computes the base-10 logarithm of `x`. *)
  val log10 : int -> RealBall.t -> RealBall.t

  (* `logBase prec (base, x)` computes `ln x / ln base`. *)
  val logBase : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `pow prec (x, y)` computes `x^y` for positive `x` (or exact integer `y`). *)
  val pow : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `agm prec (a, b)` computes the real arithmetic-geometric mean `AGM(a, b)` for non-negative `a`, `b`. *)
  val agm : int -> RealBall.t * RealBall.t -> RealBall.t

  (* ---- Trigonometric functions ---- *)

  (* `sin prec x` computes a certified enclosure of `sin x` (radians). *)
  val sin : int -> RealBall.t -> RealBall.t

  (* `cos prec x` computes a certified enclosure of `cos x` (radians). *)
  val cos : int -> RealBall.t -> RealBall.t

  (* `sinCos prec x` computes `(sin x, cos x)` simultaneously in one range reduction. *)
  val sinCos : int -> RealBall.t -> RealBall.t * RealBall.t

  (* `tan prec x` computes `tan x`, returning `indeterminate` if `x` encloses an odd multiple of `pi / 2`. *)
  val tan : int -> RealBall.t -> RealBall.t

  (* `cot prec x` computes `cot x = cos x / sin x`. *)
  val cot : int -> RealBall.t -> RealBall.t

  (* `sec prec x` computes `sec x = 1 / cos x`. *)
  val sec : int -> RealBall.t -> RealBall.t

  (* `csc prec x` computes `csc x = 1 / sin x`. *)
  val csc : int -> RealBall.t -> RealBall.t

  (* `sinPi prec x` computes `sin (pi * x)` exactly at integers and half-integers. *)
  val sinPi : int -> RealBall.t -> RealBall.t

  (* `cosPi prec x` computes `cos (pi * x)` exactly at integers and half-integers. *)
  val cosPi : int -> RealBall.t -> RealBall.t

  (* `sinCosPi prec x` computes `(sin (pi * x), cos (pi * x))` simultaneously. *)
  val sinCosPi : int -> RealBall.t -> RealBall.t * RealBall.t

  (* `tanPi prec x` computes `tan (pi * x)` exactly at integers. *)
  val tanPi : int -> RealBall.t -> RealBall.t

  (* `sinc prec x` computes the unnormalized cardinal sine `sin x / x` (`1` at `0`). *)
  val sinc : int -> RealBall.t -> RealBall.t

  (* `sincPi prec x` computes the normalized cardinal sine `sin (pi * x) / (pi * x)` (`1` at `0`). *)
  val sincPi : int -> RealBall.t -> RealBall.t

  (* ---- Inverse trigonometric functions ---- *)

  (* `asin prec x` computes `arcsin x` in `[-pi/2, pi/2]` (`indeterminate` if `x` leaves `[-1, 1]`). *)
  val asin : int -> RealBall.t -> RealBall.t

  (* `acos prec x` computes `arccos x` in `[0, pi]` accurately near `1`. *)
  val acos : int -> RealBall.t -> RealBall.t

  (* `atan prec x` computes `arctan x` in `(-pi/2, pi/2)`. *)
  val atan : int -> RealBall.t -> RealBall.t

  (* `atan2 prec (y, x)` computes the quadrant-aware angle in `(-pi, pi]`. *)
  val atan2 : int -> RealBall.t * RealBall.t -> RealBall.t

  (* `acot prec x` computes `arccot x = atan (1 / x)` for positive `x` and principal DLMF convention. *)
  val acot : int -> RealBall.t -> RealBall.t

  (* `asec prec x` computes `arcsec x = acos (1 / x)` for `|x| >= 1`. *)
  val asec : int -> RealBall.t -> RealBall.t

  (* `acsc prec x` computes `arccsc x = asin (1 / x)` for `|x| >= 1`. *)
  val acsc : int -> RealBall.t -> RealBall.t

  (* ---- Hyperbolic and inverse hyperbolic functions ---- *)

  (* `sinh prec x` computes `sinh x = (e^x - e^(-x)) / 2`. *)
  val sinh : int -> RealBall.t -> RealBall.t

  (* `cosh prec x` computes `cosh x = (e^x + e^(-x)) / 2`. *)
  val cosh : int -> RealBall.t -> RealBall.t

  (* `sinhCosh prec x` computes `(sinh x, cosh x)` simultaneously. *)
  val sinhCosh : int -> RealBall.t -> RealBall.t * RealBall.t

  (* `tanh prec x` computes `tanh x` without overflow at large `|x|`. *)
  val tanh : int -> RealBall.t -> RealBall.t

  (* `coth prec x` computes `coth x = cosh x / sinh x`. *)
  val coth : int -> RealBall.t -> RealBall.t

  (* `sech prec x` computes `sech x = 1 / cosh x`. *)
  val sech : int -> RealBall.t -> RealBall.t

  (* `csch prec x` computes `csch x = 1 / sinh x`. *)
  val csch : int -> RealBall.t -> RealBall.t

  (* `asinh prec x` computes `arsinh x = ln (x + sqrt (x^2 + 1))`. *)
  val asinh : int -> RealBall.t -> RealBall.t

  (* `acosh prec x` computes `arcosh x` for `x >= 1`. *)
  val acosh : int -> RealBall.t -> RealBall.t

  (* `atanh prec x` computes `artanh x` for `x in (-1, 1)`. *)
  val atanh : int -> RealBall.t -> RealBall.t

  (* `acoth prec x` computes `arcoth x` for `|x| > 1`. *)
  val acoth : int -> RealBall.t -> RealBall.t

  (* `asech prec x` computes `arsech x` for `x in (0, 1]`. *)
  val asech : int -> RealBall.t -> RealBall.t

  (* `acsch prec x` computes `arcsch x` for `x <> 0`. *)
  val acsch : int -> RealBall.t -> RealBall.t
end
