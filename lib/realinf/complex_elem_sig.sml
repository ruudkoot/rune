(* Rigorous complex elementary functions on `ComplexBall.t` following NIST DLMF
   and Kahan (1987) principal branch cuts, with certified branch-cut crossing
   detection.

   Area: Mathematics, time, and finance *)
signature COMPLEX_ELEM =
sig
  (* ---- Exponential, logarithmic, polar, power and AGM ---- *)

  (* `exp prec z` computes a certified enclosure of `e^z`.

     Example: `ComplexBall.contains (exp 64 ComplexBall.zero, ComplexBall.one)` *)
  val exp : int -> ComplexBall.t -> ComplexBall.t

  (* `expm1 prec z` computes `e^z - 1` accurately without cancellation near `0`. *)
  val expm1 : int -> ComplexBall.t -> ComplexBall.t

  (* `expPiI prec z` computes `e^(i * pi * z)` exactly at integers and half-integers. *)
  val expPiI : int -> ComplexBall.t -> ComplexBall.t

  (* `polar prec (r, theta)` constructs `r * (cos theta + i * sin theta)`. *)
  val polar : int -> RealBall.t * RealBall.t -> ComplexBall.t

  (* `ln prec z` computes the principal complex logarithm with branch cut along `(-inf, 0]`. *)
  val ln : int -> ComplexBall.t -> ComplexBall.t

  (* `log1p prec z` computes `ln (1 + z)` accurately near `0` with branch cut along `(-inf, -1]`. *)
  val log1p : int -> ComplexBall.t -> ComplexBall.t

  (* `pow prec (z, w)` computes the principal complex power `z^w = exp (w * ln z)`. *)
  val pow : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* `powReal prec (z, p)` computes the principal complex power `z^p` for real exponent `p`. *)
  val powReal : int -> ComplexBall.t * RealBall.t -> ComplexBall.t

  (* `agm prec (a, b)` computes the optimal-sign complex arithmetic-geometric mean `AGM(a, b)`. *)
  val agm : int -> ComplexBall.t * ComplexBall.t -> ComplexBall.t

  (* ---- Complex trigonometric functions ---- *)

  (* `sin prec z` computes the complex sine of `z`. *)
  val sin : int -> ComplexBall.t -> ComplexBall.t

  (* `cos prec z` computes the complex cosine of `z`. *)
  val cos : int -> ComplexBall.t -> ComplexBall.t

  (* `sinCos prec z` computes `(sin z, cos z)` simultaneously. *)
  val sinCos : int -> ComplexBall.t -> ComplexBall.t * ComplexBall.t

  (* `tan prec z` computes the complex tangent without overflow at large `|Im z|`. *)
  val tan : int -> ComplexBall.t -> ComplexBall.t

  (* `cot prec z` computes `cot z = cos z / sin z`. *)
  val cot : int -> ComplexBall.t -> ComplexBall.t

  (* `sec prec z` computes `sec z = 1 / cos z`. *)
  val sec : int -> ComplexBall.t -> ComplexBall.t

  (* `csc prec z` computes `csc z = 1 / sin z`. *)
  val csc : int -> ComplexBall.t -> ComplexBall.t

  (* `sinPi prec z` computes `sin (pi * z)` accurately at real integers and half-integers. *)
  val sinPi : int -> ComplexBall.t -> ComplexBall.t

  (* `cosPi prec z` computes `cos (pi * z)` accurately at real integers and half-integers. *)
  val cosPi : int -> ComplexBall.t -> ComplexBall.t

  (* `sinCosPi prec z` computes `(sin (pi * z), cos (pi * z))` simultaneously. *)
  val sinCosPi : int -> ComplexBall.t -> ComplexBall.t * ComplexBall.t

  (* `tanPi prec z` computes `tan (pi * z)`. *)
  val tanPi : int -> ComplexBall.t -> ComplexBall.t

  (* `sinc prec z` computes `sin z / z` (`1` at `0`). *)
  val sinc : int -> ComplexBall.t -> ComplexBall.t

  (* `sincPi prec z` computes `sin (pi * z) / (pi * z)` (`1` at `0`). *)
  val sincPi : int -> ComplexBall.t -> ComplexBall.t

  (* ---- Complex inverse trigonometric functions ---- *)

  (* `asin prec z` computes principal complex `arcsin z` with cuts `(-inf, -1)` and `(1, +inf)`. *)
  val asin : int -> ComplexBall.t -> ComplexBall.t

  (* `acos prec z` computes principal complex `arccos z` with cuts `(-inf, -1)` and `(1, +inf)`. *)
  val acos : int -> ComplexBall.t -> ComplexBall.t

  (* `atan prec z` computes principal complex `arctan z` with cuts `(-i*inf, -i]` and `[i, +i*inf)`. *)
  val atan : int -> ComplexBall.t -> ComplexBall.t

  (* `acot prec z` computes principal complex `arccot z = atan (1 / z)`. *)
  val acot : int -> ComplexBall.t -> ComplexBall.t

  (* ---- Complex hyperbolic and inverse hyperbolic functions ---- *)

  (* `sinh prec z` computes the complex hyperbolic sine of `z`. *)
  val sinh : int -> ComplexBall.t -> ComplexBall.t

  (* `cosh prec z` computes the complex hyperbolic cosine of `z`. *)
  val cosh : int -> ComplexBall.t -> ComplexBall.t

  (* `sinhCosh prec z` computes `(sinh z, cosh z)` simultaneously. *)
  val sinhCosh : int -> ComplexBall.t -> ComplexBall.t * ComplexBall.t

  (* `tanh prec z` computes the complex hyperbolic tangent without overflow at large `|Re z|`. *)
  val tanh : int -> ComplexBall.t -> ComplexBall.t

  (* `coth prec z` computes `coth z = cosh z / sinh z`. *)
  val coth : int -> ComplexBall.t -> ComplexBall.t

  (* `asinh prec z` computes principal complex `arsinh z` with cuts `(-i*inf, -i)` and `(i, +i*inf)`. *)
  val asinh : int -> ComplexBall.t -> ComplexBall.t

  (* `acosh prec z` computes principal complex `arcosh z` with cut `(-inf, 1)`. *)
  val acosh : int -> ComplexBall.t -> ComplexBall.t

  (* `atanh prec z` computes principal complex `artanh z` with cuts `(-inf, -1]` and `[1, +inf)`. *)
  val atanh : int -> ComplexBall.t -> ComplexBall.t
end
