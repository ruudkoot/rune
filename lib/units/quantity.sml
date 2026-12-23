(* IEEE-754 binary64 dynamically checked physical quantities (`QuantityFn`
   instantiated over `real`).

   Implements: QUANTITY_POLY *)
structure Quantity :> QUANTITY_POLY where type scalar = real =
let
  structure RealScalar : UNIT_SCALAR where type t = real =
  struct
    type t = real

    val zero = 0.0
    val one = 1.0
    val fromInt = Real.fromInt
    fun fromReal x = x
    fun fromRationalOpt q = SOME (Rational.toReal q)
    fun toReal x = x

    fun add (a : real, b : real) = a + b
    fun sub (a : real, b : real) = a - b
    fun mul (a : real, b : real) = a * b
    fun divOp (a : real, b : real) = a / b
    fun neg (x : real) = ~x
    val abs = Real.abs

    fun powInt (x, n) =
      if n = 0 then 1.0
      else if n = 1 then x
      else if n = ~1 then 1.0 / x
      else Math.pow (x, Real.fromInt n)

    fun powRealOpt (x, p) =
      let
        val y = Math.pow (x, p)
      in
        if Real.isFinite y then SOME y else NONE
      end

    fun sqrtOpt x =
      if x < 0.0 then NONE
      else
        let
          val y = Math.sqrt x
        in
          if Real.isFinite y then SOME y else NONE
        end

    fun cbrtOpt x =
      let
        val y =
          if Real.== (x, 0.0) then 0.0
          else if x > 0.0 then Math.pow (x, 1.0 / 3.0)
          else ~(Math.pow (~x, 1.0 / 3.0))
      in
        if Real.isFinite y then SOME y else NONE
      end

    fun optFinite f x =
      let
        val y = f x
      in
        if Real.isFinite y then SOME y else NONE
      end

    fun optFinite2 f (y, x) =
      let
        val r = f (y, x)
      in
        if Real.isFinite r then SOME r else NONE
      end

    val sinOpt = optFinite Math.sin
    val cosOpt = optFinite Math.cos
    val tanOpt = optFinite Math.tan
    val asinOpt = optFinite Math.asin
    val acosOpt = optFinite Math.acos
    val atanOpt = optFinite Math.atan
    val atan2Opt = optFinite2 Math.atan2
    val expOpt = optFinite Math.exp
    fun lnOpt x = if x <= 0.0 then NONE else optFinite Math.ln x
    fun log10Opt x = if x <= 0.0 then NONE else optFinite Math.log10 x

    val compare = Real.compare
    val isFinite = Real.isFinite
    val toString = Real.toString
  end

  structure Q = QuantityFn (RealScalar)
in
  Q
end
