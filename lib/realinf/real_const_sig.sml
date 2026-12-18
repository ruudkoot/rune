(* High-precision certified mathematical constants computed with asymptotically
   fast binary splitting and Brent-McMillan algorithms, cached monotonically by
   precision.

   Area: Mathematics, time, and finance *)
signature REAL_CONST =
sig
  (* `pi prec` computes a certified ball enclosing `pi` to `prec` bits via Chudnovsky binary splitting.

     Example: `RealBall.provablyGt (pi 64, RealBall.fromInt 3)` *)
  val pi : int -> RealBall.t

  (* `tau prec` computes a certified ball enclosing `2 * pi` to `prec` bits. *)
  val tau : int -> RealBall.t

  (* `halfPi prec` computes a certified ball enclosing `pi / 2` to `prec` bits. *)
  val halfPi : int -> RealBall.t

  (* `e prec` computes a certified ball enclosing Euler's number `e = exp 1` via binary splitting. *)
  val e : int -> RealBall.t

  (* `ln2 prec` computes a certified ball enclosing `ln 2` via Machin-type binary splitting. *)
  val ln2 : int -> RealBall.t

  (* `ln10 prec` computes a certified ball enclosing `ln 10` via Machin-type binary splitting. *)
  val ln10 : int -> RealBall.t

  (* `eulerGamma prec` computes Euler-Mascheroni's `gamma` via Brent-McMillan with Johansson's error bound. *)
  val eulerGamma : int -> RealBall.t

  (* `catalan prec` computes Catalan's constant `G` via binary splitting. *)
  val catalan : int -> RealBall.t

  (* `apery prec` computes Apery's constant `zeta(3)` via Amdeberhan-Zeilberger binary splitting. *)
  val apery : int -> RealBall.t

  (* `goldenRatio prec` computes the golden ratio `(1 + sqrt 5) / 2`. *)
  val goldenRatio : int -> RealBall.t

  (* `sqrt2 prec` computes `sqrt 2` to `prec` bits. *)
  val sqrt2 : int -> RealBall.t

  (* `sqrtPi prec` computes `sqrt pi` to `prec` bits. *)
  val sqrtPi : int -> RealBall.t

  (* `lnPi prec` computes `ln pi` to `prec` bits. *)
  val lnPi : int -> RealBall.t

  (* `glaisher prec` computes the Glaisher-Kinkelin constant `A = exp (1/12 - zeta'(-1))`. *)
  val glaisher : int -> RealBall.t

  (* `khinchin prec` computes Khinchin's constant `K_0` to `prec` bits. *)
  val khinchin : int -> RealBall.t

  (* `cachedPrec name` returns the highest cached precision in bits for constant `name`, or `0`. *)
  val cachedPrec : string -> int

  (* `clearCache ()` releases all cached high-precision constant balls to reclaim memory. *)
  val clearCache : unit -> unit
end
