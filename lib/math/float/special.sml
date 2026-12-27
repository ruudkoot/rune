(* Special mathematical functions: Cody erf/erfc, Halley erfinv, Lanczos
   gamma/lgamma, Bernoulli digamma, Stirling lbeta, series + modified Lentz
   regularized incomplete gamma and beta, Miller + Hankel Bessel J, and sinc/sincPi. *)

(* Implements: SPECIAL *)
structure Special :> SPECIAL =
struct
  val nan = 0.0 / 0.0
  val sqrtPi = Math.sqrt Math.pi
  val invSqrtPi = 1.0 / sqrtPi
  val twoOverSqrtPi = 2.0 / sqrtPi
  val sqrtTwo = Math.sqrt 2.0
  val lnSqrtTwoPi = 0.5 * Math.ln (2.0 * Math.pi)

  fun log1p x =
    if Real.isNan x orelse x < ~1.0 then nan
    else if Real.== (x, ~1.0) then Real.negInf
    else if not (Real.isFinite x) then Real.posInf
    else if Real.== (x, 0.0) then x
    else if Real.abs x < 0.05 then
      let
        val u = x / (2.0 + x)
        val u2 = u * u
        val s =
          1.0 + u2 * (1.0 / 3.0 + u2 * (1.0 / 5.0 + u2 * (1.0 / 7.0
          + u2 * (1.0 / 9.0 + u2 * (1.0 / 11.0 + u2 / 13.0)))))
      in
        2.0 * u * s
      end
    else if x > 1.0e20 then Math.ln x
    else Math.ln (1.0 + x)

  val ln1p = log1p

  (* Accurate ln(1 + u) - u without catastrophic cancellation for small |u|. *)
  fun ln1pMinusX u =
    if Real.abs u < 0.05 then
      let
        val u2 = u * u
        val s =
          ~0.5 + u * (1.0 / 3.0 + u * (~0.25 + u * (0.2 + u * (~1.0 / 6.0
          + u * (1.0 / 7.0 + u * (~0.125 + u * (1.0 / 9.0 + u * (~0.1
          + u * (1.0 / 11.0 + u * (~1.0 / 12.0 + u / 13.0))))))))))
      in
        u2 * s
      end
    else
      ln1p u - u

  fun expm1 x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then (if x > 0.0 then Real.posInf else ~1.0)
    else if Real.== (x, 0.0) then x
    else if Real.abs x < 0.05 then
      let
        val s =
          1.0 + x * (0.5 + x * (1.0 / 6.0 + x * (1.0 / 24.0 + x * (1.0 / 120.0
          + x * (1.0 / 720.0 + x * (1.0 / 5040.0 + x * (1.0 / 40320.0
          + x * (1.0 / 362880.0 + x / 3628800.0))))))))
      in
        x * s
      end
    else Math.exp x - 1.0

  val lnTwo = Math.ln 2.0

  fun log1mexp x =
    if Real.isNan x orelse x < 0.0 then nan
    else if Real.== (x, 0.0) then Real.negInf
    else if not (Real.isFinite x) then 0.0
    else if x <= lnTwo then Math.ln (~(expm1 (~x)))
    else log1p (~(Math.exp (~x)))

  fun log1pexp x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then (if x > 0.0 then Real.posInf else 0.0)
    else if x <= ~37.0 then Math.exp x
    else if x <= 18.0 then log1p (Math.exp x)
    else if x <= 33.3 then x + Math.exp (~x)
    else x

  fun logit p =
    if Real.isNan p orelse p < 0.0 orelse p > 1.0 then nan
    else if Real.== (p, 0.0) then Real.negInf
    else if Real.== (p, 1.0) then Real.posInf
    else if p >= 0.25 andalso p <= 0.75 then
      let val d = p - 0.5
      in log1p (2.0 * d / (0.5 - d)) end
    else Math.ln (p / (1.0 - p))

  fun expit x =
    if Real.isNan x then nan
    else if x >= 0.0 then 1.0 / (1.0 + Math.exp (~x))
    else
      let val e = Math.exp x
      in e / (1.0 + e) end

  fun hypot (x, y) =
    if (not (Real.isFinite x) andalso not (Real.isNan x))
       orelse (not (Real.isFinite y) andalso not (Real.isNan y)) then
      Real.posInf
    else if Real.isNan x orelse Real.isNan y then nan
    else
      let
        val a = Real.abs x
        val b = Real.abs y
        val m = Real.max (a, b)
        val n = Real.min (a, b)
      in
        if Real.== (m, 0.0) then 0.0
        else
          let val r = n / m
          in m * Math.sqrt (1.0 + r * r) end
      end

  (* ---- Cody (1969) erf / erfc ---- *)

  val codyA : real vector = Vector.fromList [
    3.16112374387056560e00,
    1.13864154151050156e02,
    3.77485237685302021e02,
    3.20937758913846947e03,
    1.85777706184603153e~1
  ]
  val codyB : real vector = Vector.fromList [
    2.36012909523441209e01,
    2.44024637934444173e02,
    1.28261652607737228e03,
    2.84423683343917062e03
  ]
  val codyC : real vector = Vector.fromList [
    5.64188496988670089e~1,
    8.88314979438837594e00,
    6.61191906371416295e01,
    2.98635138197400131e02,
    8.81952221241769090e02,
    1.71204761263407058e03,
    2.05107837782607147e03,
    1.23033935479799725e03,
    2.15311535474403846e~8
  ]
  val codyD : real vector = Vector.fromList [
    1.57449261107098347e01,
    1.17693950891312499e02,
    5.37181101862009858e02,
    1.62138957456669019e03,
    3.29079923573345963e03,
    4.36261909014324716e03,
    3.43936767414372164e03,
    1.23033935480374942e03
  ]
  val codyP : real vector = Vector.fromList [
    3.05326634961232344e~1,
    3.60344899949804439e~1,
    1.25781726111229246e~1,
    1.60837851487422766e~2,
    6.58749161529837803e~4,
    1.63153871373020978e~2
  ]
  val codyQ : real vector = Vector.fromList [
    2.56852019228982242e00,
    1.87295284992346047e00,
    5.27905102951428412e~1,
    6.05183413124413191e~2,
    2.33520497626869185e~3
  ]

  fun erfSmall y =
    let
      val ysq = if y > 1.11e~16 then y * y else 0.0
      fun loop (i, xnum, xden) =
        if i >= 3 then (xnum, xden)
        else
          loop (i + 1,
                (xnum + Vector.sub (codyA, i)) * ysq,
                (xden + Vector.sub (codyB, i)) * ysq)
      val (xnum, xden) = loop (0, Vector.sub (codyA, 4) * ysq, ysq)
    in
      y * (xnum + Vector.sub (codyA, 3)) / (xden + Vector.sub (codyB, 3))
    end

  fun erfcxMediumRaw y =
    let
      fun loop (i, xnum, xden) =
        if i >= 7 then (xnum, xden)
        else
          loop (i + 1,
                (xnum + Vector.sub (codyC, i)) * y,
                (xden + Vector.sub (codyD, i)) * y)
      val (xnum, xden) = loop (0, Vector.sub (codyC, 8) * y, y)
    in
      (xnum + Vector.sub (codyC, 7)) / (xden + Vector.sub (codyD, 7))
    end

  fun erfcMedium y =
    let
      val res = erfcxMediumRaw y
      val ysq = Real.realFloor (y * 16.0) / 16.0
      val dl = (y - ysq) * (y + ysq)
    in
      Math.exp (~(ysq * ysq)) * Math.exp (~dl) * res
    end

  fun erfcxLargeRaw y =
    let
      val ysq = 1.0 / (y * y)
      fun loop (i, xnum, xden) =
        if i >= 4 then (xnum, xden)
        else
          loop (i + 1,
                (xnum + Vector.sub (codyP, i)) * ysq,
                (xden + Vector.sub (codyQ, i)) * ysq)
      val (xnum, xden) = loop (0, Vector.sub (codyP, 5) * ysq, ysq)
      val r = ysq * (xnum + Vector.sub (codyP, 4)) / (xden + Vector.sub (codyQ, 4))
    in
      (invSqrtPi - r) / y
    end

  fun erfcLarge y =
    if y > 27.3 then 0.0
    else
      let
        val res = erfcxLargeRaw y
        val ysq16 = Real.realFloor (y * 16.0) / 16.0
        val dl = (y - ysq16) * (y + ysq16)
      in
        Math.exp (~(ysq16 * ysq16)) * Math.exp (~dl) * res
      end

  fun erfcx x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then (if x > 0.0 then 0.0 else Real.posInf)
    else if x < 0.0 then
      let val ax = ~x
      in if ax >= 27.0 then Real.posInf else 2.0 * Math.exp (ax * ax) - erfcx ax end
    else if x <= 0.46875 then Math.exp (x * x) * (1.0 - erfSmall x)
    else if x <= 4.0 then erfcxMediumRaw x
    else erfcxLargeRaw x

  fun erf x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then (if x > 0.0 then 1.0 else ~1.0)
    else
      let val y = Real.abs x
      in
        if y <= 0.46875 then
          let val r = erfSmall y
          in if x < 0.0 then ~r else r end
        else if y <= 4.0 then
          let val r = 1.0 - erfcMedium y
          in if x < 0.0 then ~r else r end
        else
          let val r = 1.0 - erfcLarge y
          in if x < 0.0 then ~r else r end
      end

  fun erfc x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then (if x > 0.0 then 0.0 else 2.0)
    else
      let val y = Real.abs x
      in
        if y <= 0.46875 then
          let val r = erfSmall y
          in if x < 0.0 then 1.0 + r else 1.0 - r end
        else if y <= 4.0 then
          let val r = erfcMedium y
          in if x < 0.0 then 2.0 - r else r end
        else
          let val r = erfcLarge y
          in if x < 0.0 then 2.0 - r else r end
      end

  fun logNdtr x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then (if x > 0.0 then 0.0 else Real.negInf)
    else if x > 0.0 then log1p (~0.5 * erfc (x / sqrtTwo))
    else if x >= ~20.0 then Math.ln (0.5 * erfc (~x / sqrtTwo))
    else
      let
        val z = ~x / sqrtTwo
        val logEx =
          if z > 1.0e100 then Math.ln invSqrtPi - Math.ln z
          else Math.ln (erfcx z)
      in
        ~0.5 * x * x - lnTwo + logEx
      end

  (* ---- erfinv via shared Wichura AS 241 + Halley refinement ---- *)

  fun erfinv y =
    if Real.isNan y orelse y < ~1.0 orelse y > 1.0 then nan
    else if Real.== (y, 0.0) then 0.0
    else if Real.== (y, 1.0) then Real.posInf
    else if Real.== (y, ~1.0) then Real.negInf
    else
      let
        val ay = Real.abs y
        val x0 =
          if ay <= 0.75 then
            MathInternal.qnormAs241 (0.5 * (1.0 + ay)) / sqrtTwo
          else
            ~(MathInternal.qnormAs241 (0.5 * (1.0 - ay))) / sqrtTwo
        fun halley x =
          let
            val err =
              if ay <= 0.75 then erf x - ay
              else (1.0 - ay) - erfc x
            val df = twoOverSqrtPi * Math.exp (~(x * x))
            val u = err / df
          in
            x - u / (1.0 + x * u)
          end
        val x1 = halley (halley x0)
      in
        if y < 0.0 then ~x1 else x1
      end

  (* ---- Gamma, lgamma, digamma, beta, lbeta ---- *)

  fun evenIntSign (k : real) : real =
    if Real.== (Real.rem (k, 2.0), 0.0) then 1.0 else ~1.0

  fun sinPiReal x =
    let
      val k = Real.realRound x
      val r = x - k
      val sgn = evenIntSign k
    in
      sgn * Math.sin (Math.pi * r)
    end

  fun lgammaPos x =
    let
      val w = x - 1.0
      fun loop (k, acc) =
        if k >= 9 then acc
        else loop (k + 1, acc + Vector.sub (MathInternal.lanczosP, k) / (w + Real.fromInt k))
      val s = loop (1, Vector.sub (MathInternal.lanczosP, 0))
      val t = w + 7.5
    in
      (w + 0.5) * Math.ln t - t + lnSqrtTwoPi + Math.ln s
    end

  fun lgamma x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then Real.posInf
    else if Real.== (x, 1.0) orelse Real.== (x, 2.0) then 0.0
    else if x <= 0.0 andalso Real.== (x, Real.realFloor x) then Real.posInf
    else if x > 0.0 andalso x < 1.0e~8 then
      lgammaPos (1.0 + x) - Math.ln x
    else if x < 0.5 then
      let val sp = Real.abs (sinPiReal x)
      in Math.ln Math.pi - Math.ln sp - lgammaPos (1.0 - x) end
    else
      lgammaPos x

  fun gamma x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then (if x > 0.0 then Real.posInf else nan)
    else if x <= 0.0 andalso Real.== (x, Real.realFloor x) then nan
    else if x > 0.0 andalso x < 1.0e~8 then
      Math.exp (lgammaPos (1.0 + x)) / x
    else if x < 0.5 then
      let
        val sp = sinPiReal x
        val sgn = if sp >= 0.0 then 1.0 else ~1.0
        val logMag = Math.ln Math.pi - Math.ln (Real.abs sp) - lgammaPos (1.0 - x)
      in
        sgn * Math.exp logMag
      end
    else
      Math.exp (lgammaPos x)

  fun clgammaRight (z : Complex.t) : Complex.t =
    let
      val w = Complex.sub (z, Complex.one)
      fun sumLoop (k, acc : Complex.t) =
        if k >= 9 then acc
        else
          let
            val pk = Vector.sub (MathInternal.lanczosP, k)
            val denom = Complex.add (w, Complex.fromReal (Real.fromInt k))
            val term = Complex.divide (Complex.fromReal pk, denom)
          in
            sumLoop (k + 1, Complex.add (acc, term))
          end
      val x = sumLoop (1, Complex.fromReal (Vector.sub (MathInternal.lanczosP, 0)))
      val tVal = Complex.add (w, Complex.fromReal 7.5)
      val wHalf = Complex.add (w, Complex.fromReal 0.5)
    in
      Complex.add (Complex.sub (Complex.mul (wHalf, Complex.ln tVal), tVal),
                   Complex.add (Complex.fromReal lnSqrtTwoPi, Complex.ln x))
    end

  fun clgammaUpperHalf (z as {re = x, im = y} : Complex.t) : Complex.t =
    if x >= 0.5 then clgammaRight z
    else if Real.== (y, 0.0) then
      let
        val k = Real.realFloor x
        val r = x - k
        val lnSin = Math.ln (Math.sin (Math.pi * r))
        val lgRef = lgammaPos (1.0 - x)
      in
        {re = Math.ln Math.pi - lnSin - lgRef, im = Math.pi * k}
      end
    else
      let
        val k = Real.realFloor x
        val r = x - k
        val logSinBase =
          if y > 20.0 then
            let
              val twoPi = 2.0 * Math.pi
              val e = Complex.exp {re = ~twoPi * y, im = twoPi * r}
              val corr = Complex.ln (Complex.sub (Complex.one, e))
            in
              Complex.add (
                {re = Math.pi * y - lnTwo, im = 0.5 * Math.pi - Math.pi * r},
                corr
              )
            end
          else
            let
              val pr = Math.pi * r
              val py = Math.pi * y
              val s = {
                re = Math.sin pr * Math.cosh py,
                im = Math.cos pr * Math.sinh py
              }
            in
              Complex.ln s
            end
        val logSin = Complex.sub (logSinBase, {re = 0.0, im = Math.pi * k})
        val lgRef = clgammaRight (Complex.sub (Complex.one, z))
      in
        Complex.sub (Complex.fromReal (Math.ln Math.pi), Complex.add (logSin, lgRef))
      end

  fun clgamma (z as {re = x, im = y} : Complex.t) : Complex.t =
    if Complex.isNan z then {re = nan, im = nan}
    else if Real.== (y, 0.0) andalso x <= 0.0 andalso Real.== (x, Real.realFloor x) then
      {re = Real.posInf, im = 0.0}
    else if not (Complex.isFinite z) then
      if Real.== (y, 0.0) andalso x > 0.0 then {re = Real.posInf, im = 0.0}
      else if Real.isFinite x then {re = Real.negInf, im = nan}
      else if x > 0.0 then {re = Real.posInf, im = nan}
      else {re = nan, im = nan}
    else if Real.signBit y then
      Complex.conj (clgammaUpperHalf (Complex.conj z))
    else
      clgammaUpperHalf z

  (* Stirling remainder: lgamma(x) - ((x - 0.5)*ln(x) - x + 0.5*ln(2*pi)) for x >= 10. *)
  fun stirlingCorr x =
    let
      val inv = 1.0 / x
      val inv2 = inv * inv
      val p =
        (((((~691.0 / 360360.0) * inv2 + 1.0 / 1188.0) * inv2
           - 1.0 / 1680.0) * inv2 + 1.0 / 1260.0) * inv2
         - 1.0 / 360.0) * inv2 + 1.0 / 12.0
    in
      inv * p
    end

  fun digamma x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then (if x > 0.0 then Real.posInf else nan)
    else if x <= 0.0 then
      if Real.== (x, Real.realFloor x) then nan
      else
        let
          val f = x - Real.realFloor x
          val cotPi =
            if Real.== (f, 0.5) then 0.0
            else Math.cos (Math.pi * f) / Math.sin (Math.pi * f)
        in
          digamma (1.0 - x) - Math.pi * cotPi
        end
    else
      let
        fun shift (v, acc) =
          if v >= 10.0 then (v, acc)
          else shift (v + 1.0, acc - 1.0 / v)
        val (v, acc) = shift (x, 0.0)
        val inv = 1.0 / v
        val inv2 = inv * inv
        (* psi(v) ~ ln(v) - 1/(2v) - sum_{k>=1} B_{2k}/(2k * v^{2k}) *)
        val tail =
          (((((((~3617.0 / 8160.0) * inv2 + 1.0 / 12.0) * inv2
               - 691.0 / 32760.0) * inv2 + 1.0 / 132.0) * inv2
             - 1.0 / 240.0) * inv2 + 1.0 / 252.0) * inv2
           - 1.0 / 120.0) * inv2 + 1.0 / 12.0
      in
        acc + Math.ln v - 0.5 * inv - inv2 * tail
      end

  (* Even Bernoulli numbers B_2, B_4, ..., B_24 *)
  val bernoulliEven : real vector = Vector.fromList [
    1.0 / 6.0,
    ~1.0 / 30.0,
    1.0 / 42.0,
    ~1.0 / 30.0,
    5.0 / 66.0,
    ~691.0 / 2730.0,
    7.0 / 6.0,
    ~3617.0 / 510.0,
    43867.0 / 798.0,
    ~174611.0 / 330.0,
    854513.0 / 138.0,
    ~236364091.0 / 2730.0
  ]

  fun trigamma x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then (if x > 0.0 then 0.0 else nan)
    else if x <= 0.0 then
      if Real.== (x, Real.realFloor x) then nan
      else
        let
          val f = x - Real.realFloor x
          val s = Math.sin (Math.pi * f)
          val csc = Math.pi / s
        in
          ~(trigamma (1.0 - x)) + csc * csc
        end
    else
      let
        fun shift (v, acc) =
          if v >= 10.0 then (v, acc)
          else shift (v + 1.0, acc + 1.0 / (v * v))
        val (v, acc) = shift (x, 0.0)
        val inv = 1.0 / v
        val inv2 = inv * inv
        val tail =
          (((((((Vector.sub (bernoulliEven, 7) * inv2 + Vector.sub (bernoulliEven, 6)) * inv2
                 + Vector.sub (bernoulliEven, 5)) * inv2 + Vector.sub (bernoulliEven, 4)) * inv2
               + Vector.sub (bernoulliEven, 3)) * inv2 + Vector.sub (bernoulliEven, 2)) * inv2
             + Vector.sub (bernoulliEven, 1)) * inv2 + Vector.sub (bernoulliEven, 0))
      in
        acc + inv * (1.0 + 0.5 * inv + inv2 * tail)
      end

  (* Evaluate Q_n(t) = pi^(n+1) * (d^n/du^n cot u)|_{cot u = t}, where
     Q_0(t) = pi * t and Q_{k+1}(t) = -pi * (1 + t^2) * Q_k'(t). *)
  fun cotDerivPoly (n : int, t : real) : real =
    let
      (* Polynomial coefficients c[0..deg] for Q_k(t) *)
      val c = Array.array (n + 2, 0.0)
      val () = Array.update (c, 1, Math.pi)
      fun step (k, deg) =
        if k >= n then deg
        else
          let
            (* Compute Q_{k+1}(t) = -pi * (1 + t^2) * sum_{j=1}^deg j * c[j] * t^(j-1) *)
            val next = Array.array (deg + 2, 0.0)
            fun accum j =
              if j > deg then ()
              else
                let val d = ~(Math.pi) * Real.fromInt j * Array.sub (c, j)
                in
                  Array.update (next, j - 1, Array.sub (next, j - 1) + d);
                  Array.update (next, j + 1, Array.sub (next, j + 1) + d);
                  accum (j + 1)
                end
            val () = accum 1
            val deg' = deg + 1
            fun copy i =
              if i > deg' then ()
              else (Array.update (c, i, Array.sub (next, i)); copy (i + 1))
          in
            copy 0;
            step (k + 1, deg')
          end
      val degFinal = step (0, 1)
      fun horner (i, acc) =
        if i < 0 then acc
        else horner (i - 1, acc * t + Array.sub (c, i))
    in
      horner (degFinal, 0.0)
    end

  fun polygamma (n : int, x : real) : real =
    if n < 0 orelse Real.isNan x then nan
    else if n = 0 then digamma x
    else if n = 1 then trigamma x
    else if not (Real.isFinite x) then (if x > 0.0 then 0.0 else nan)
    else if x <= 0.0 then
      if Real.== (x, Real.realFloor x) then nan
      else
        let
          val f = x - Real.realFloor x
          val cotPi =
            if Real.== (f, 0.5) then 0.0
            else Math.cos (Math.pi * f) / Math.sin (Math.pi * f)
          val sgnRef = if (n mod 2) = 0 then 1.0 else ~1.0
        in
          sgnRef * polygamma (n, 1.0 - x) - cotDerivPoly (n, cotPi)
        end
    else
      let
        val fnr = Real.fromInt n
        val sgn = if (n mod 2) = 1 then 1.0 else ~1.0
        val logFactN = lgammaPos (fnr + 1.0)
        val logFactNm1 = lgammaPos fnr
        val targetV = Real.max (10.0, 0.6 * fnr + 6.0)
        fun shift (v, acc) =
          if v >= targetV then (v, acc, false)
          else
            let val lp = logFactN - (fnr + 1.0) * Math.ln v
            in
              if lp > 709.78 then (v, Real.posInf, true)
              else shift (v + 1.0, acc + Math.exp lp)
            end
        val (v, shiftSum, overflowed) = shift (x, 0.0)
      in
        if overflowed then sgn * Real.posInf
        else
          let
            val inv = 1.0 / v
            val inv2 = inv * inv
            val nBern = Vector.length bernoulliEven
            fun asympLoop (k, binom, invPow, sum) =
              if k > nBern then sum
              else
                let
                  val fk2 = Real.fromInt (2 * k)
                  val binom' =
                    binom * (fnr + fk2 - 2.0) * (fnr + fk2 - 1.0)
                    / ((fk2 - 1.0) * fk2)
                  val invPow' = invPow * inv2
                  val term = Vector.sub (bernoulliEven, k - 1) * binom' * invPow'
                  val sum' = sum + term
                in
                  if Real.abs term <= 1.0e~16 * Real.abs sum' then sum'
                  else asympLoop (k + 1, binom', invPow', sum')
                end
            val asymp = asympLoop (1, 1.0, 1.0, 1.0 + 0.5 * fnr * inv)
            val logPref = logFactNm1 - fnr * Math.ln v
            val asympVal =
              if logPref > 709.78 then Real.posInf
              else Math.exp logPref * asymp
          in
            sgn * (shiftSum + asympVal)
          end
      end

  fun rMinusLn1p r =
    if Real.abs r < 0.01 then
      r * r * (0.5 - r * (1.0 / 3.0 - r * (0.25 - r * (0.2 - r * (1.0 / 6.0 - r * (1.0 / 7.0 - r * 0.125))))))
    else
      r - ln1p r

  fun lbeta (a, b) =
    if Real.isNan a orelse Real.isNan b orelse a <= 0.0 orelse b <= 0.0 then nan
    else if not (Real.isFinite a) orelse not (Real.isFinite b) then Real.negInf
    else
      let
        val p = Real.min (a, b)
        val q = Real.max (a, b)
      in
        if p >= 10.0 then
          let
            val r = p / q
            val scSum = if q > 1.0e150 then 0.0 else stirlingCorr (p + q)
            val corr = stirlingCorr p + stirlingCorr q - scSum
          in
            corr + lnSqrtTwoPi - 0.5 * Math.ln q
            + (p - 0.5) * (Math.ln r - ln1p r)
            - q * ln1p r
          end
        else if q >= 20.0 then
          let
            val r = p / q
            val corr =
              if q > 1.0e150 then 0.0
              else if q >= 1.0e8 then r / (12.0 * q * (1.0 + r))
              else stirlingCorr q - stirlingCorr (p + q)
          in
            lgamma p - p * Math.ln q + q * rMinusLn1p r - (p - 0.5) * ln1p r + corr
          end
        else
          lgamma a + lgamma b - lgamma (a + b)
      end

  fun beta (a, b) =
    if Real.isNan a orelse Real.isNan b orelse a <= 0.0 orelse b <= 0.0 then nan
    else Math.exp (lbeta (a, b))

  (* ---- Regularized incomplete gamma P(a, x) and Q(a, x) ---- *)

  fun gammaLogPrefix (a, x) =
    if a >= 20.0 then
      let
        val u = (x - a) / a
        val logPart =
          if Real.abs u < 0.25 then
            a * ln1pMinusX u
          else
            (a - x) + a * Math.ln (x / a)
      in
        logPart + 0.5 * Math.ln a - lnSqrtTwoPi - stirlingCorr a
      end
    else
      a * Math.ln x - x - lgamma a

  (* Temme (1979) uniform asymptotic expansion c_0(eta)..c_4(eta) for large a >= 1000. *)
  val temmeC0 : real vector = Vector.fromList [
    ~3.33333333333333315e~01, 8.33333333333333287e~02, ~1.48148148148148154e~02,
    1.15740740740740734e~03, 3.52733686067019424e~04, ~1.78755144032921798e~04,
    3.91926317852243767e~05, ~2.18544851067999198e~06, ~1.85406221071515997e~06,
    8.29671134095308652e~07, ~1.76659527368260782e~07, 6.70785354340149841e~09,
    1.02618097842403086e~08
  ]
  val temmeC1 : real vector = Vector.fromList [
    ~1.85185185185185192e~03, ~3.47222222222222203e~03, 2.64550264550264536e~03,
    ~9.90226337448559630e~04, 2.05761316872427979e~04, ~4.01877572016460897e~07,
    ~1.80985503344899767e~05, 7.64916091608110982e~06, ~1.61209008945634465e~06,
    4.64712780280743402e~09, 1.37863344691572092e~07
  ]
  val temmeC2 : real vector = Vector.fromList [
    4.13359788359788337e~03, ~2.68132716049382727e~03, 7.71604938271604895e~04,
    2.00938786008230470e~06, ~1.07366532263651599e~04, 5.29234488291201250e~05,
    ~1.27606351886187284e~05, 3.42357873409613781e~08, 1.37219573090629342e~06
  ]
  val temmeC3 : real vector = Vector.fromList [
    6.49434156378600773e~04, 2.29472093621399168e~04, ~4.69189494395255702e~04,
    2.67720632062838854e~04, ~7.56180167188397662e~05, ~2.39650511386729680e~07,
    1.10826541153473025e~05
  ]
  val temmeC4 : real vector = Vector.fromList [
    ~8.61888290916711726e~04, 7.84039221720066615e~04, ~2.99072480303190177e~04,
    ~1.46384525788434181e~06, 6.641498217546512189e~05
  ]

  fun evalPoly (coeffs : real vector, x : real) : real =
    let
      fun lp (i, acc) =
        if i < 0 then acc
        else lp (i - 1, acc * x + Vector.sub (coeffs, i))
    in
      lp (Vector.length coeffs - 1, 0.0)
    end

  fun gammaTemme (a : real, x : real) : real * real =
    let
      val mu = (x - a) / a
      val w = ~2.0 * ln1pMinusX mu
      val etaMag = Math.sqrt (Real.max (0.0, w))
      val eta = if mu >= 0.0 then etaMag else ~etaMag
      val invA = 1.0 / a
      val s =
        evalPoly (temmeC0, eta)
        + invA * (evalPoly (temmeC1, eta)
          + invA * (evalPoly (temmeC2, eta)
            + invA * (evalPoly (temmeC3, eta)
              + invA * evalPoly (temmeC4, eta))))
      val z = eta * Math.sqrt (0.5 * a)
      val z2 = 0.5 * a * w
      val scale = 1.0 / Math.sqrt (2.0 * Math.pi * a)
      fun clamp01 v = if v < 0.0 then 0.0 else if v > 1.0 then 1.0 else v
    in
      if z >= 0.0 then
        let
          val qRaw = if z2 > 746.0 then 0.0 else Math.exp (~z2) * (0.5 * erfcx z + scale * s)
          val q = clamp01 qRaw
        in
          (1.0 - q, q)
        end
      else
        let
          val pRaw = if z2 > 746.0 then 0.0 else Math.exp (~z2) * (0.5 * erfcx (~z) - scale * s)
          val p = clamp01 pRaw
        in
          (p, 1.0 - p)
        end
    end

  fun gammaSeries (a, x) =
    let
      val logPref = gammaLogPrefix (a, x)
      fun loop (n, ap, term, sum) =
        if n > 4000 then sum
        else
          let
            val ap' = ap + 1.0
            val term' = term * x / ap'
            val sum' = sum + term'
          in
            if Real.abs term' <= 1.0e~16 * Real.abs sum' then sum'
            else loop (n + 1, ap', term', sum')
          end
      val init = 1.0 / a
      val s = loop (1, a, init, init)
      val res = Math.exp (logPref + Math.ln s)
    in
      if res < 0.0 then 0.0 else if res > 1.0 then 1.0 else res
    end

  fun gammaCf (a, x) =
    let
      val tiny = 1.0e~300
      val logPref = gammaLogPrefix (a, x)
      val b0 = x + 1.0 - a
      val c0 = 1.0 / tiny
      val d0 = 1.0 / (if Real.abs b0 < tiny then tiny else b0)
      fun loop (i, b, c, d, h) =
        if i > 4000 then h
        else
          let
            val fi = Real.fromInt i
            val an = ~(fi * (fi - a))
            val b' = b + 2.0
            val d1 = an * d + b'
            val d2 = if Real.abs d1 < tiny then tiny else d1
            val c1 = b' + an / c
            val c2 = if Real.abs c1 < tiny then tiny else c1
            val d3 = 1.0 / d2
            val del = d3 * c2
            val h' = h * del
          in
            if Real.abs (del - 1.0) <= 3.0e~16 then h'
            else loop (i + 1, b', c2, d3, h')
          end
      val cf = loop (1, b0, c0, d0, d0)
      val res = Math.exp (logPref + Math.ln cf)
    in
      if res < 0.0 then 0.0 else if res > 1.0 then 1.0 else res
    end

  fun regGammaP (a, x) =
    if Real.isNan a orelse Real.isNan x orelse a <= 0.0 orelse x < 0.0 then nan
    else if not (Real.isFinite a) then
      if Real.isFinite x then 0.0 else nan
    else if Real.== (x, 0.0) then 0.0
    else if not (Real.isFinite x) then 1.0
    else if a >= 1000.0 andalso Real.abs (x - a) <= 0.35 * a then
      #1 (gammaTemme (a, x))
    else if x < a + 1.0 then gammaSeries (a, x)
    else 1.0 - gammaCf (a, x)

  fun regGammaQ (a, x) =
    if Real.isNan a orelse Real.isNan x orelse a <= 0.0 orelse x < 0.0 then nan
    else if not (Real.isFinite a) then
      if Real.isFinite x then 1.0 else nan
    else if Real.== (x, 0.0) then 1.0
    else if not (Real.isFinite x) then 0.0
    else if a >= 1000.0 andalso Real.abs (x - a) <= 0.35 * a then
      #2 (gammaTemme (a, x))
    else if x < a + 1.0 then 1.0 - gammaSeries (a, x)
    else gammaCf (a, x)

  (* ---- Regularized incomplete beta I_x(a, b) ---- *)

  fun betaLogFront (a, b, x) =
    if a >= 10.0 andalso b >= 10.0 then
      let
        val p = Real.min (a, b)
        val q = Real.max (a, b)
        val r = p / q
        val d = b * x - a * (1.0 - x)
        val u = d / a
        val v = ~d / b
        val logRatio =
          if Real.abs u < 0.25 andalso Real.abs v < 0.25 then
            a * ln1pMinusX u + b * ln1pMinusX v
          else
            a * (Math.ln x + ln1p (b / a)) + b * (ln1p (~x) + ln1p (a / b))
        val scSum = if q > 1.0e150 then 0.0 else stirlingCorr (a + b)
        val corr = stirlingCorr a + stirlingCorr b - scSum
      in
        logRatio + 0.5 * (Math.ln p - ln1p r) - lnSqrtTwoPi - corr
      end
    else
      a * Math.ln x + b * ln1p (~x) - lbeta (a, b)

  fun betaCf (a, b, x) =
    let
      val tiny = 1.0e~300
      val qab = a + b
      val qap = a + 1.0
      val qam = a - 1.0
      val c0 = 1.0
      val d0Raw = 1.0 - qab * x / qap
      val d0 = 1.0 / (if Real.abs d0Raw < tiny then tiny else d0Raw)
      fun loop (m, c, d, h) =
        if m > 4000 then h
        else
          let
            val fm = Real.fromInt m
            val m2 = 2.0 * fm
            (* Even step *)
            val aa1 = fm * (b - fm) * x / ((qam + m2) * (a + m2))
            val d1Raw = 1.0 + aa1 * d
            val d1 = 1.0 / (if Real.abs d1Raw < tiny then tiny else d1Raw)
            val c1Raw = 1.0 + aa1 / c
            val c1 = if Real.abs c1Raw < tiny then tiny else c1Raw
            val h1 = h * d1 * c1
            (* Odd step *)
            val aa2 = ~((a + fm) * (qab + fm) * x) / ((a + m2) * (qap + m2))
            val d2Raw = 1.0 + aa2 * d1
            val d2 = 1.0 / (if Real.abs d2Raw < tiny then tiny else d2Raw)
            val c2Raw = 1.0 + aa2 / c1
            val c2 = if Real.abs c2Raw < tiny then tiny else c2Raw
            val del = d2 * c2
            val h2 = h1 * del
          in
            if Real.abs (del - 1.0) <= 1.0e~15 then h2
            else loop (m + 1, c2, d2, h2)
          end
    in
      loop (1, c0, d0, d0)
    end

  fun regBetaI (a, b, x) =
    if Real.isNan a orelse Real.isNan b orelse Real.isNan x
       orelse a <= 0.0 orelse b <= 0.0 orelse x < 0.0 orelse x > 1.0 then nan
    else if Real.== (x, 0.0) then 0.0
    else if Real.== (x, 1.0) then 1.0
    else if not (Real.isFinite a) andalso not (Real.isFinite b) then nan
    else if not (Real.isFinite a) then 0.0
    else if not (Real.isFinite b) then 1.0
    else
      let
        val logFront = betaLogFront (a, b, x)
        val res =
          if x < (a + 1.0) / (a + b + 2.0) then
            let val cf = betaCf (a, b, x)
            in if cf <= 0.0 then 0.0 else Math.exp (logFront + Math.ln cf - Math.ln a) end
          else
            let val cf = betaCf (b, a, 1.0 - x)
            in 1.0 - (if cf <= 0.0 then 0.0 else Math.exp (logFront + Math.ln cf - Math.ln b)) end
      in
        if res < 0.0 then 0.0 else if res > 1.0 then 1.0 else res
      end

  (* ---- Owen's T function ---- *)

  val gl24Half : (real * real) vector = Vector.fromList [
    (6.40568928626056300e~02, 1.27938195346752215e~01),
    (1.91118867473616311e~01, 1.25837456346828303e~01),
    (3.15042679696163397e~01, 1.21670472927803419e~01),
    (4.33793507626045127e~01, 1.15505668053725613e~01),
    (5.45421471388839563e~01, 1.07444270115965607e~01),
    (6.48093651936975546e~01, 9.76186521041140648e~02),
    (7.40124191578554358e~01, 8.61901615319532882e~02),
    (8.20001985973902947e~01, 7.33464814110804109e~02),
    (8.86415527004400960e~01, 5.92985849154367417e~02),
    (9.38274552002732798e~01, 4.42774388174195510e~02),
    (9.74728555971309474e~01, 2.85313886289337432e~02),
    (9.95187219997021311e~01, 1.23412297999870909e~02)
  ]

  fun owensTUnit (hv : real, av : real) : real =
    let
      val h2 = 0.5 * hv * hv
    in
      if h2 > 750.0 then 0.0
      else
        let
          val upper = Real.min (av, 9.0 / hv)
          val half = 0.5 * upper
          val factorOut = h2 < 700.0
          val e0 = if factorOut then Math.exp (~h2) else 1.0
          fun evalT t =
            let val t2 = t * t
            in
              if factorOut then Math.exp (~h2 * t2) / (1.0 + t2)
              else Math.exp (~h2 * (1.0 + t2)) / (1.0 + t2)
            end
          fun loop (i, acc) =
            if i >= 12 then acc
            else
              let
                val (xi, wi) = Vector.sub (gl24Half, i)
                val t1 = half * (1.0 + xi)
                val t2 = half * (1.0 - xi)
              in
                loop (i + 1, acc + wi * (evalT t1 + evalT t2))
              end
          val integral = half * e0 * loop (0, 0.0)
        in
          integral / (2.0 * Math.pi)
        end
    end

  fun owensT (h : real, a : real) : real =
    if Real.isNan h orelse Real.isNan a then nan
    else if Real.== (a, 0.0) then 0.0
    else
      let
        val sgn = if a < 0.0 then ~1.0 else 1.0
        val ah = Real.abs h
        val aa = Real.abs a
      in
        if not (Real.isFinite ah) then 0.0
        else if not (Real.isFinite aa) then sgn * 0.25 * erfc (ah / sqrtTwo)
        else if Real.== (ah, 0.0) then sgn * Math.atan aa / (2.0 * Math.pi)
        else if aa <= 1.0 then sgn * owensTUnit (ah, aa)
        else
          let
            val qh = 0.5 * erfc (ah / sqrtTwo)
            val qah = 0.5 * erfc ((aa * ah) / sqrtTwo)
            val raw = 0.5 * (qh + qah) - qh * qah - owensTUnit (aa * ah, 1.0 / aa)
          in
            sgn * Real.max (0.0, raw)
          end
      end

  (* ---- Bessel J_0, J_1, J_n (Miller backward recurrence + Hankel asymptotic) ---- *)

  fun besselHankelReal (fnr : real, x : real) : real =
    let
      val mu = 4.0 * fnr * fnr
      val x8 = 8.0 * x
      val chi = x - (0.5 * fnr + 0.25) * Math.pi
      fun loop (k, termP, sumP, sumQ, prevMag) =
        if k > 20 then (sumP, sumQ)
        else
          let
            val odd1 = Real.fromInt (4 * k - 3)
            val odd2 = Real.fromInt (4 * k - 1)
            val d1 = Real.fromInt (2 * k - 1)
            val d2 = Real.fromInt (2 * k)
            val qTerm = termP * (mu - odd1 * odd1) / (d1 * x8)
            val pNext = ~(qTerm * (mu - odd2 * odd2) / (d2 * x8))
            val sumQ' = sumQ + qTerm
            val sumP' = sumP + pNext
            val curMag = Real.abs qTerm + Real.abs pNext
          in
            if curMag <= 1.0e~16 then (sumP', sumQ')
            else if k > 2 andalso curMag > prevMag then (sumP, sumQ)
            else loop (k + 1, pNext, sumP', sumQ', curMag)
          end
      val (pVal, qVal) = loop (1, 1.0, 1.0, 0.0, 1.0)
      val scale = Math.sqrt (2.0 / (Math.pi * x))
    in
      scale * (pVal * Math.cos chi - qVal * Math.sin chi)
    end

  fun besselMiller (n : int, ax : real) : real =
    let
      val base = Int.max (n, Real.floor ax)
      val extra = Int.max (40, Real.floor (2.5 * Math.sqrt (Real.fromInt base)) + 12)
      val mRaw = base + extra
      val mStart = if (mRaw mod 2) = 1 then mRaw + 1 else mRaw
      fun loop (k, jp1, jcur, target, norm) =
        if k <= 0 then
          let
            val normTotal = norm + jcur
            val tgt = if n = 0 then jcur else target
          in
            tgt / normTotal
          end
        else
          let
            val jm1 = (2.0 * Real.fromInt k / ax) * jcur - jp1
            val (jcur', jp1', target', norm') =
              if Real.abs jm1 > 1.0e100 then
                (jm1 * 1.0e~100, jcur * 1.0e~100, target * 1.0e~100, norm * 1.0e~100)
              else
                (jm1, jcur, target, norm)
            val idx = k - 1
            val target'' = if idx = n then jcur' else target'
            val norm'' =
              if idx > 0 andalso (idx mod 2) = 0 then norm' + 2.0 * jcur'
              else norm'
          in
            loop (k - 1, jp1', jcur', target'', norm'')
          end
    in
      loop (mStart, 0.0, 1.0e~100, 0.0, 0.0)
    end

  fun besselJn (n : int, x : real) : real =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then 0.0
    else if Real.== (x, 0.0) then
      if n = 0 then 1.0 else 0.0
    else
      let
        val negN = n < 0
        val oddN = (n mod 2) <> 0
        val fnr = Real.abs (Real.fromInt n)
        val negX = x < 0.0
        val ax = Real.abs x
        val signN = if negN andalso oddN then ~1.0 else 1.0
        val signX = if negX andalso oddN then ~1.0 else 1.0
        val sign = signN * signX
        val mag =
          if ax > 40.0 andalso 8.0 * ax > 4.0 * fnr * fnr + 280.0 then
            besselHankelReal (fnr, ax)
          else if fnr > 2.0 * ax andalso fnr * (1.0 + Math.ln (0.5 * ax / fnr)) < ~750.0 then
            0.0
          else if fnr <= 1.0e7 andalso ax <= 1.0e7 then
            besselMiller (IntInf.toInt (IntInf.abs (IntInf.fromInt n)), ax)
          else
            besselHankelReal (fnr, ax)
      in
        sign * mag
      end

  fun besselJ0 x = besselJn (0, x)
  fun besselJ1 x = besselJn (1, x)

  (* ---- Modified Bessel function of the first kind I_0(x) ---- *)

  fun besselI0 (x : real) : real =
    if Real.isNan x then nan
    else
      let val ax = Real.abs x
      in
        if not (Real.isFinite ax) then Real.posInf
        else if ax < 20.0 then
          let
            val h = 0.25 * ax * ax
            fun series (k, term, sum) =
              if k > 80 then sum
              else
                let
                  val rk = Real.fromInt k
                  val term' = term * h / (rk * rk)
                  val sum' = sum + term'
                in
                  if term' <= 1.0e~16 * sum' then sum'
                  else series (k + 1, term', sum')
                end
          in series (1, 1.0, 1.0) end
        else
          (* Asymptotic expansion: I_0(x) ~ exp(x)/sqrt(2*pi*x) * sum_{k>=0} ((2k-1)!!)^2 / (k! * (8x)^k) *)
          let
            val inv8x = 1.0 / (8.0 * ax)
            fun asymp (k, term, sum, prev) =
              if k > 40 then sum
              else
                let
                  val odd = Real.fromInt (2 * k - 1)
                  val term' = term * odd * odd * inv8x / Real.fromInt k
                  val sum' = sum + term'
                in
                  if term' <= 1.0e~16 * sum' then sum'
                  else if k > 2 andalso term' > prev then sum
                  else asymp (k + 1, term', sum', term')
                end
            val s = asymp (1, 1.0, 1.0, 1.0)
          in
            if ax > 700.0 then
              let val logv = ax - 0.5 * Math.ln (2.0 * Math.pi * ax) + Math.ln s
              in if logv > 709.78 then Real.posInf else Math.exp logv end
            else
              (Math.exp ax / Math.sqrt (2.0 * Math.pi * ax)) * s
          end
      end

  (* ---- Modified Bessel functions I_nu, I_nu^e, K_nu, K_nu^e ---- *)

  (* Maclaurin coefficients of 1 / Gamma(1 + t) for Temme K_mu series on |mu| <= 0.5 *)
  val invGammaCoeffs : real vector = Vector.fromList [
    1.0,
    0.57721566490153286061,
    ~0.65587807152025388108,
    ~0.042002635034095235529,
    0.1665386113822914895,
    ~0.042197734555544336748,
    ~0.0096219715278769735621,
    0.0072189432466630995424,
    ~0.0011651675918590651121,
    ~0.00021524167411495097282,
    0.00012805028238811618615,
    ~0.000020134854780788238656,
    ~1.2504934821426706573e~6,
    1.1330272319816958824e~6,
    ~2.0563384169776071035e~7,
    6.1160951044814158179e~9,
    5.0020076444692229301e~9,
    ~1.1812745704870201446e~9,
    1.0434267116911005105e~10,
    7.782263439905071254e~12,
    ~3.6968056186422057082e~12,
    5.100370287454475979e~13,
    ~2.0583260535665067832e~14
  ]

  fun temmeGammaPair (mu : real) : real * real * real * real =
    let
      val mu2 = mu * mu
      fun evenLoop (m, p, acc) =
        let val idx = 2 * m
        in
          if idx >= Vector.length invGammaCoeffs then acc
          else evenLoop (m + 1, p * mu2, acc + Vector.sub (invGammaCoeffs, idx) * p)
        end
      fun oddLoop (m, p, acc) =
        let val idx = 2 * m + 1
        in
          if idx >= Vector.length invGammaCoeffs then acc
          else oddLoop (m + 1, p * mu2, acc + Vector.sub (invGammaCoeffs, idx) * p)
        end
      val gam2 = evenLoop (0, 1.0, 0.0)
      val gam1 = ~(oddLoop (0, 1.0, 0.0))
      val g1p = gam2 - mu * gam1
      val g1m = gam2 + mu * gam1
    in
      (gam1, gam2, g1p, g1m)
    end

  fun temmeKSmall (mu : real, x : real) : real * real =
    let
      val x2 = 0.5 * x
      val x22 = x2 * x2
      val b = lnTwo - Math.ln x
      val d = mu * b
      val (gam1, gam2, g1p, g1m) = temmeGammaPair mu
      val shMu =
        if Real.abs mu > 1.0e~7 then 0.5 * (Math.exp d - Math.exp (~d)) / mu
        else b * (1.0 + d * d / 6.0 + d * d * d * d / 120.0)
      val fact =
        if Real.abs mu > 1.0e~7 then (mu * Math.pi) / Math.sin (mu * Math.pi)
        else
          let val s = mu * Math.pi
          in 1.0 + s * s / 6.0 + 7.0 * s * s * s * s / 360.0 end
      val f0 = fact * (0.5 * (Math.exp d + Math.exp (~d)) * gam1 + shMu * gam2)
      val p0 = 0.5 * Math.exp d / g1p
      val q0 = 0.5 * Math.exp (~d) / g1m
      fun loop (k, f, p, q, c, sumK, sum1) =
        if k > 80 then (sumK, 2.0 * sum1 / x)
        else
          let
            val fk = Real.fromInt k
            val f' = (fk * f + p + q) / (fk * fk - mu * mu)
            val c' = c * x22 / fk
            val p' = p / (fk - mu)
            val q' = q / (fk + mu)
            val termK = c' * f'
            val sumK' = sumK + termK
            val sum1' = sum1 + c' * (p' - fk * f')
          in
            if Real.abs termK <= 1.0e~16 * Real.abs sumK' then
              (sumK', 2.0 * sum1' / x)
            else
              loop (k + 1, f', p', q', c', sumK', sum1')
          end
    in
      loop (1, f0, p0, q0, 1.0, f0, p0)
    end

  fun steedKLarge (mu : real, x : real) : real * real =
    let
      val tiny = 1.0e~300
      val xmu2 = mu * mu
      val b0 = 2.0 * (1.0 + x)
      val d0 = 1.0 / b0
      val a1 = 0.25 - xmu2
      fun loop (i, a, b, c, d, delh, h, q1, q2, qc, s) =
        if i > 1000 then (h, s)
        else
          let
            val a' = a - Real.fromInt (2 * (i - 1))
            val c' = ~a' * c / Real.fromInt i
            val qnew = (q1 - b * q2) / a'
            val qc' = qc + c' * qnew
            val b' = b + 2.0
            val denom = b' + a' * d
            val d' = 1.0 / (if Real.abs denom < tiny then tiny else denom)
            val delh' = (b' * d' - 1.0) * delh
            val h' = h + delh'
            val dels = qc' * delh'
            val s' = s + dels
          in
            if Real.abs dels <= 1.0e~16 * Real.abs s' then (h', s')
            else loop (i + 1, a', b', c', d', delh', h', q2, qnew, qc', s')
          end
      val (hRaw, sFinal) =
        if Real.== (a1, 0.0) then (d0, 1.0)
        else loop (2, ~a1, b0, a1, d0, d0, d0, 0.0, 1.0, a1, 1.0 + a1 * d0)
      val h = a1 * hRaw
      val kMuE = Math.sqrt (Math.pi / (2.0 * x)) / sFinal
      val kMu1E = kMuE * (mu + x + 0.5 - h) / x
    in
      (kMuE, kMu1E)
    end

  fun cf1BesselI (nu : real, x : real) : real =
    let
      val tiny = 1.0e~300
      val maxIt = Int.max (10000, Real.ceil (2.0 * x) + 500)
      fun loop (k, c, d, f) =
        if k > maxIt then f
        else
          let
            val bk = 2.0 * (nu + Real.fromInt k) / x
            val dDen = bk + d
            val d' = 1.0 / (if Real.abs dDen < tiny then tiny else dDen)
            val c' = bk + 1.0 / (if Real.abs c < tiny then tiny else c)
            val delta = c' * d'
            val f' = f * delta
          in
            if k > 1 andalso Real.abs (delta - 1.0) <= 1.0e~16 then f'
            else loop (k + 1, c', d', f')
          end
    in
      loop (1, tiny, 0.0, tiny)
    end

  fun hankelIKLog (nu : real, x : real) : real * real =
    let
      val mu = 4.0 * nu * nu
      val x8 = 8.0 * x
      fun loop (k, term, sgn, sK, sI) =
        if k > 80 then (sI, sK)
        else
          let
            val odd = Real.fromInt (2 * k - 1)
            val term' = term * (mu - odd * odd) / (Real.fromInt k * x8)
            val sgn' = ~sgn
            val sK' = sK + term'
            val sI' = sI + sgn' * term'
          in
            if Real.abs term' <= 1.0e~16 * Real.min (Real.abs sK', Real.abs sI') then (sI', sK')
            else loop (k + 1, term', sgn', sK', sI')
          end
      val (sI, sK) = loop (1, 1.0, 1.0, 1.0, 1.0)
      val logIe = Math.ln sI - 0.5 * Math.ln (2.0 * Math.pi * x)
      val logKe = 0.5 * Math.ln (Math.pi / (2.0 * x)) + Math.ln sK
    in
      (logIe, logKe)
    end

  fun debyeIKLog (nu : real, x : real) : real * real =
    let
      val z = x / nu
      val sq = Math.sqrt (1.0 + z * z)
      val lnz = Math.ln (z / (1.0 + sq))
      val etaMinusZ = 1.0 / (z + sq) + lnz
      val p = 1.0 / sq
      val p2 = p * p
      val p4 = p2 * p2
      val u1 = (3.0 * p - 5.0 * p * p2) / 24.0
      val u2 = p2 * (81.0 - 462.0 * p2 + 385.0 * p4) / 1152.0
      val u3 = p * p2 * (30375.0 - 369603.0 * p2 + 765765.0 * p4 - 425425.0 * p4 * p2) / 414720.0
      val u4 = p4 * (4465125.0 - 94121676.0 * p2 + 349922430.0 * p4
                     - 446185740.0 * p4 * p2 + 185910725.0 * p4 * p4) / 39813120.0
      val u5 = p * p4 * (1519035525.0 - 49286948607.0 * p2 + 284499769554.0 * p4
                         - 614135872350.0 * p4 * p2 + 566098157625.0 * p4 * p4
                         - 188699385875.0 * p4 * p4 * p2) / 6688604160.0
      val inv1 = 1.0 / nu
      val inv2 = inv1 * inv1
      val inv3 = inv2 * inv1
      val inv4 = inv2 * inv2
      val inv5 = inv4 * inv1
      val oddTerms = u1 * inv1 + u3 * inv3 + u5 * inv5
      val evenTerms = 1.0 + u2 * inv2 + u4 * inv4
      val sI = evenTerms + oddTerms
      val sK = evenTerms - oddTerms
      val logIe = nu * etaMinusZ - 0.5 * Math.ln (2.0 * Math.pi * nu * sq) + Math.ln sI
      val logKe = ~(nu * etaMinusZ) + 0.5 * Math.ln (Math.pi / (2.0 * nu * sq)) + Math.ln sK
    in
      (logIe, logKe)
    end

  (* Returns (logIe, logKe) for nu >= 0 and finite x > 0. *)
  fun besselIKPosLog (nu : real, x : real) : real * real =
    if x >= 60.0 andalso 4.0 * x >= nu * nu then
      hankelIKLog (nu, x)
    else if nu >= 100.0 then
      debyeIKLog (nu, x)
    else if x <= 2.0 then
      let
        (* Power series for I_nu(x) *)
        val x22 = 0.25 * x * x
        fun iSeries (k, term, sum) =
          if k > 100 then sum
          else
            let
              val fk = Real.fromInt k
              val term' = term * x22 / (fk * (nu + fk))
              val sum' = sum + term'
            in
              if term' <= 1.0e~16 * sum' then sum'
              else iSeries (k + 1, term', sum')
            end
        val sumI = iSeries (1, 1.0, 1.0)
        val logIe = nu * (Math.ln x - lnTwo) - lgammaPos (nu + 1.0) - x + Math.ln sumI

        (* Temme K_mu + forward recurrence *)
        val nInt = Real.round nu
        val mu = nu - Real.fromInt nInt
        val (kMu, kMu1) = temmeKSmall (mu, x)
        val ex = Math.exp x
        fun kUp (m, km1, kcur, logSc) =
          if m >= nInt then
            if km1 <= 0.0 then Real.negInf
            else Math.ln km1 + logSc
          else
            let
              val twoNuX = 2.0 * (mu + Real.fromInt (m + 1)) / x
              val kp1 = twoNuX * kcur + km1
            in
              if kp1 > 1.0e100 then
                kUp (m + 1, kcur * 1.0e~100, kp1 * 1.0e~100, logSc + 100.0 * Math.ln 10.0)
              else
                kUp (m + 1, kcur, kp1, logSc)
            end
        val logKe =
          if nInt = 0 then
            if kMu <= 0.0 then Real.negInf else Math.ln kMu + x
          else
            kUp (0, kMu * ex, kMu1 * ex, 0.0)
      in
        (logIe, logKe)
      end
    else
      let
        val nInt = Real.round nu
        val mu = nu - Real.fromInt nInt
        val rNu = cf1BesselI (nu, x)
        val (kMuE, kMu1E) = steedKLarge (mu, x)
        fun kUp (m, km1, kcur, logSc) =
          if m >= nInt then
            if km1 <= 0.0 then Real.negInf
            else Math.ln km1 + logSc
          else
            let
              val twoNuX = 2.0 * (mu + Real.fromInt (m + 1)) / x
              val kp1 = twoNuX * kcur + km1
            in
              if kp1 > 1.0e100 then
                kUp (m + 1, kcur * 1.0e~100, kp1 * 1.0e~100, logSc + 100.0 * Math.ln 10.0)
              else
                kUp (m + 1, kcur, kp1, logSc)
            end
        val logKe = kUp (0, kMuE, kMu1E, 0.0)

        fun iDown (m, icur, ip1, logSc) =
          if m <= 0 then (icur, ip1, logSc)
          else
            let
              val twoNuX = 2.0 * (mu + Real.fromInt m) / x
              val im1 = twoNuX * icur + ip1
            in
              if im1 > 1.0e100 then
                iDown (m - 1, im1 * 1.0e~100, icur * 1.0e~100, logSc + 100.0 * Math.ln 10.0)
              else
                iDown (m - 1, im1, icur, logSc)
            end
        val (iMu, iMu1, logScaleI) = iDown (nInt, 1.0, rNu, 0.0)
        val iMuE = 1.0 / (x * (kMu1E + (iMu1 / iMu) * kMuE))
        val logIe = Math.ln iMuE - Math.ln iMu - logScaleI
      in
        (logIe, logKe)
      end

  fun safeExp logv =
    if Real.isNan logv then nan
    else if logv > 709.78 then Real.posInf
    else if logv < ~745.2 then 0.0
    else Math.exp logv

  fun besselK (nu : real, x : real) : real =
    if Real.isNan nu orelse Real.isNan x orelse not (Real.isFinite nu) orelse x < 0.0 then nan
    else if Real.== (x, 0.0) then Real.posInf
    else if not (Real.isFinite x) then 0.0
    else
      let val (_, logKe) = besselIKPosLog (Real.abs nu, x)
      in safeExp (logKe - x) end

  fun besselKe (nu : real, x : real) : real =
    if Real.isNan nu orelse Real.isNan x orelse not (Real.isFinite nu) orelse x < 0.0 then nan
    else if Real.== (x, 0.0) then Real.posInf
    else if not (Real.isFinite x) then 0.0
    else
      let val (_, logKe) = besselIKPosLog (Real.abs nu, x)
      in safeExp logKe end

  fun isIntReal r = Real.isFinite r andalso Real.== (r, Real.realFloor r)

  fun besselI (nu : real, x : real) : real =
    if Real.isNan nu orelse Real.isNan x orelse not (Real.isFinite nu) then nan
    else if Real.== (x, 0.0) then
      if Real.== (nu, 0.0) then 1.0
      else if nu > 0.0 orelse isIntReal nu then 0.0
      else Real.posInf
    else if x < 0.0 then
      if not (isIntReal nu) then nan
      else evenIntSign (Real.realRound nu) * besselI (nu, ~x)
    else if not (Real.isFinite x) then Real.posInf
    else if nu >= 0.0 then
      let val (logIe, _) = besselIKPosLog (nu, x)
      in safeExp (logIe + x) end
    else if isIntReal nu then
      let val (logIe, _) = besselIKPosLog (~nu, x)
      in safeExp (logIe + x) end
    else
      let
        val mu = ~nu
        val (logIe, logKe) = besselIKPosLog (mu, x)
        val iPart = safeExp (logIe + x)
        val s = sinPiReal mu
      in
        if Real.== (s, 0.0) then iPart
        else iPart + (2.0 / Math.pi) * s * safeExp (logKe - x)
      end

  fun besselIe (nu : real, x : real) : real =
    if Real.isNan nu orelse Real.isNan x orelse not (Real.isFinite nu) then nan
    else if Real.== (x, 0.0) then
      if Real.== (nu, 0.0) then 1.0
      else if nu > 0.0 orelse isIntReal nu then 0.0
      else Real.posInf
    else if x < 0.0 then
      if not (isIntReal nu) then nan
      else evenIntSign (Real.realRound nu) * besselIe (nu, ~x)
    else if not (Real.isFinite x) then 0.0
    else if nu >= 0.0 then
      let val (logIe, _) = besselIKPosLog (nu, x)
      in safeExp logIe end
    else if isIntReal nu then
      let val (logIe, _) = besselIKPosLog (~nu, x)
      in safeExp logIe end
    else
      let
        val mu = ~nu
        val (logIe, logKe) = besselIKPosLog (mu, x)
        val iPart = safeExp logIe
        val s = sinPiReal mu
      in
        if Real.== (s, 0.0) then iPart
        else iPart + (2.0 / Math.pi) * s * safeExp (logKe - 2.0 * x)
      end

  (* ---- Unnormalized cardinal sine sin(x) / x ---- *)

  fun sinc x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then 0.0
    else if Real.== (x, 0.0) then 1.0
    else if Real.abs x < 1.0e~4 then
      let val x2 = x * x
      in 1.0 - x2 * (1.0 / 6.0 - x2 * (1.0 / 120.0 - x2 / 5040.0)) end
    else
      Math.sin x / x

  (* ---- Normalized cardinal sine sin(pi * x) / (pi * x) ---- *)

  fun sincPi x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then 0.0
    else if Real.== (x, 0.0) then 1.0
    else if Real.abs x < 1.0e~4 then
      let val t = Math.pi * x
          val t2 = t * t
      in 1.0 - t2 * (1.0 / 6.0 - t2 * (1.0 / 120.0 - t2 / 5040.0)) end
    else
      let
        val k = Real.realRound x
        val r = x - k
      in
        if Real.== (r, 0.0) then 0.0
        else
          (evenIntSign k * Math.sin (Math.pi * r)) / (Math.pi * x)
      end
end
