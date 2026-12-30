(* Mathematical constants and IEEE-754 binary64 machine-precision inquiries. *)

(* Implements: FLOAT_CONST *)
structure FloatConst :> FLOAT_CONST =
struct
  (* ---- Mathematical constants (X01) ---- *)

  val pi : real = 3.141592653589793
  val twoPi : real = 6.283185307179586
  val halfPi : real = 1.5707963267948966
  val invPi : real = 0.3183098861837907
  val twoOverSqrtPi : real = 1.1283791670955126
  val e : real = 2.718281828459045
  val ln2 : real = 0.6931471805599453
  val ln10 : real = 2.302585092994046
  val eulerGamma : real = 0.5772156649015329
  val catalan : real = 0.915965594177219
  val sqrt2 : real = 1.4142135623730951
  val sqrtPi : real = 1.772453850905516
  val sqrt2Pi : real = 2.5066282746310007
  val lnSqrt2Pi : real = 0.9189385332046728
  val goldenRatio : real = 1.618033988749895

  (* ---- IEEE-754 binary64 machine constants (X02) ---- *)

  val radix : int = Real.radix
  val digits : int = Real.precision
  val decimalDigits : int = 15

  val machineEps : real = Real.fromManExp {man = 1.0, exp = ~52}
  val unitRoundoff : real = Real.fromManExp {man = 1.0, exp = ~53}
  val minNormalPos : real = Real.minNormalPos
  val minSubnormalPos : real = Real.minPos
  val safeMin : real =
    let
      val small = 1.0 / Real.maxFinite
    in
      if small >= minNormalPos then small * (1.0 + machineEps)
      else minNormalPos
    end
  val maxFinite : real = Real.maxFinite
  val minExp : int = ~1021
  val maxExp : int = 1024
  val hasSubnormals : bool = minSubnormalPos > 0.0 andalso minSubnormalPos < minNormalPos
  val roundsToNearest : bool =
    Real.== (1.0 + unitRoundoff, 1.0) andalso (1.0 + 1.5 * machineEps > 1.0)

  fun ulp (x : real) : real =
    if not (Real.isFinite x) then
      MathError.raiseError (MathError.Domain, "FloatConst.ulp",
        "ulp requires a finite argument")
    else
      let
        val ax = Real.abs x
      in
        if ax < minNormalPos then minSubnormalPos
        else
          let
            (* Real.toManExp returns 0.5 <= |man| < 1.0 with ax = man * 2^exp,
               so the unbiased exponent e satisfying 2^e <= ax < 2^(e+1) is exp - 1
               and ulp(ax) = 2^(e - 52) = 2^(exp - 53). *)
            val {exp, ...} = Real.toManExp ax
          in
            Real.fromManExp {man = 1.0, exp = exp - 53}
          end
      end
end
