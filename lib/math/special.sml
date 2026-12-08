(* Special mathematical functions: Cody erf/erfc, Halley erfinv, Lanczos
   gamma/lgamma, Bernoulli digamma, Stirling lbeta, series + modified Lentz
   regularized incomplete gamma and beta, Miller + Hankel Bessel J, and sinc. *)

(* Implements: SPECIAL *)
structure Special :> SPECIAL =
struct
  val nan = 0.0 / 0.0
  val sqrtPi = Math.sqrt Math.pi
  val invSqrtPi = 1.0 / sqrtPi
  val twoOverSqrtPi = 2.0 / sqrtPi
  val sqrtTwo = Math.sqrt 2.0
  val lnSqrtTwoPi = 0.5 * Math.ln (2.0 * Math.pi)

  fun ln1p u =
    if Real.abs u < 1.0e~4 then
      u * (1.0 - u * (0.5 - u * (1.0 / 3.0 - u * (0.25 - u * (0.2 - u / 6.0)))))
    else
      Math.ln (1.0 + u)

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

  fun erfcMedium y =
    let
      fun loop (i, xnum, xden) =
        if i >= 7 then (xnum, xden)
        else
          loop (i + 1,
                (xnum + Vector.sub (codyC, i)) * y,
                (xden + Vector.sub (codyD, i)) * y)
      val (xnum, xden) = loop (0, Vector.sub (codyC, 8) * y, y)
      val res = (xnum + Vector.sub (codyC, 7)) / (xden + Vector.sub (codyD, 7))
      val ysq = Real.realFloor (y * 16.0) / 16.0
      val dl = (y - ysq) * (y + ysq)
    in
      Math.exp (~(ysq * ysq)) * Math.exp (~dl) * res
    end

  fun erfcLarge y =
    if y > 26.543 then 0.0
    else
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
        val res = (invSqrtPi - r) / y
        val ysq16 = Real.realFloor (y * 16.0) / 16.0
        val dl = (y - ysq16) * (y + ysq16)
      in
        Math.exp (~(ysq16 * ysq16)) * Math.exp (~dl) * res
      end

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

  (* ---- Wichura AS 241 normal quantile for erfinv ---- *)

  fun qnormAs241 p =
    let
      val q = p - 0.5
    in
      if Real.abs q <= 0.425 then
        let
          val r = 0.180625 - q * q
          val num =
            (((((((2.5090809287301226727e3 * r + 3.3430575583588128105e4) * r
                  + 6.7265770927008700853e4) * r + 4.5921953931549871457e4) * r
                + 1.3731693765509461125e4) * r + 1.9715909503065514427e3) * r
              + 1.3314166789178437745e2) * r + 3.3871328727963666080e0)
          val den =
            (((((((5.2264952788528545610e3 * r + 2.8729085735721942674e4) * r
                  + 3.9307895800092710610e4) * r + 2.1213794301586595867e4) * r
                + 5.3941960214247511077e3) * r + 6.8718700749205790830e2) * r
              + 4.2313330701600911252e1) * r + 1.0)
        in
          q * num / den
        end
      else
        let
          val tail = if q < 0.0 then p else 1.0 - p
          val r0 = Math.sqrt (~(Math.ln tail))
          val res =
            if r0 <= 5.0 then
              let
                val r = r0 - 1.6
                val num =
                  (((((((7.74545014278341407640e~4 * r + 2.27238449892691845833e~2) * r
                        + 2.41780725177450611770e~1) * r + 1.27045825245236838258e0) * r
                      + 3.64784832476320460504e0) * r + 5.76949722146069140550e0) * r
                    + 4.63033784615654529590e0) * r + 1.42343711074968357734e0)
                val den =
                  (((((((1.05075007164441684324e~9 * r + 5.47593808499534494600e~4) * r
                        + 1.51986665636164571966e~2) * r + 1.48103976427480074590e~1) * r
                      + 6.89767334985100004550e~1) * r + 1.67638483018380384940e0) * r
                    + 2.05319162663775882187e0) * r + 1.0)
              in
                num / den
              end
            else
              let
                val r = r0 - 5.0
                val num =
                  (((((((2.01033439929228813265e~7 * r + 2.71155556874348757815e~5) * r
                        + 1.24266094738807843860e~3) * r + 2.65321895265761230930e~2) * r
                      + 2.96560571828504891230e~1) * r + 1.78482653991729133580e0) * r
                    + 5.46378491116411436990e0) * r + 6.65790464350110377720e0)
                val den =
                  (((((((2.04426310338993978564e~15 * r + 1.42151175831644588870e~7) * r
                        + 1.84631831751005468180e~5) * r + 7.86869131145613259100e~4) * r
                      + 1.48753612908506148525e~2) * r + 1.36929880922735805310e~1) * r
                    + 5.99832206555887937690e~1) * r + 1.0)
              in
                num / den
              end
        in
          if q < 0.0 then ~res else res
        end
    end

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
            qnormAs241 (0.5 * (1.0 + ay)) / sqrtTwo
          else
            ~(qnormAs241 (0.5 * (1.0 - ay))) / sqrtTwo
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

  val lanczosP : real vector = Vector.fromList [
    0.99999999999980993,
    676.5203681218851,
    ~1259.1392167224028,
    771.32342877765313,
    ~176.61502916214059,
    12.507343278686905,
    ~0.13857109526572012,
    9.9843695780195716e~6,
    1.5056327351493116e~7
  ]

  fun sinPiReal x =
    let
      val k = Real.realRound x
      val r = x - k
      val ki = Real.round k handle Overflow => 0
      val sgn = if (ki mod 2) = 0 then 1.0 else ~1.0
    in
      sgn * Math.sin (Math.pi * r)
    end

  fun lgammaPos x =
    let
      val w = x - 1.0
      fun loop (k, acc) =
        if k >= 9 then acc
        else loop (k + 1, acc + Vector.sub (lanczosP, k) / (w + Real.fromInt k))
      val s = loop (1, Vector.sub (lanczosP, 0))
      val t = w + 7.5
    in
      (w + 0.5) * Math.ln t - t + lnSqrtTwoPi + Math.ln s
    end

  fun lgamma x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then Real.posInf
    else if Real.== (x, 1.0) orelse Real.== (x, 2.0) then 0.0
    else if x <= 0.0 andalso Real.== (x, Real.realFloor x) then Real.posInf
    else if x < 0.5 then
      let val sp = Real.abs (sinPiReal x)
      in Math.ln Math.pi - Math.ln sp - lgammaPos (1.0 - x) end
    else
      lgammaPos x

  fun gamma x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then (if x > 0.0 then Real.posInf else nan)
    else if x <= 0.0 andalso Real.== (x, Real.realFloor x) then nan
    else if x < 0.5 then
      let val sp = sinPiReal x
      in Math.pi / (sp * Math.exp (lgammaPos (1.0 - x))) end
    else
      Math.exp (lgammaPos x)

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

  fun lbeta (a, b) =
    if Real.isNan a orelse Real.isNan b orelse a <= 0.0 orelse b <= 0.0 then nan
    else if a >= 10.0 andalso b >= 10.0 then
      let
        val p = Real.min (a, b)
        val q = Real.max (a, b)
        val corr = stirlingCorr p + stirlingCorr q - stirlingCorr (p + q)
        val r = p / q
      in
        corr + lnSqrtTwoPi - 0.5 * Math.ln q
        + (p - 0.5) * Math.ln (p / (p + q))
        - q * ln1p r
      end
    else
      lgamma a + lgamma b - lgamma (a + b)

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
            a * (ln1p u - u)
          else
            (a - x) + a * Math.ln (x / a)
      in
        logPart + 0.5 * Math.ln a - lnSqrtTwoPi - stirlingCorr a
      end
    else
      a * Math.ln x - x - lgamma a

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
    else if Real.== (x, 0.0) then 0.0
    else if not (Real.isFinite x) then 1.0
    else if x < a + 1.0 then gammaSeries (a, x)
    else 1.0 - gammaCf (a, x)

  fun regGammaQ (a, x) =
    if Real.isNan a orelse Real.isNan x orelse a <= 0.0 orelse x < 0.0 then nan
    else if Real.== (x, 0.0) then 1.0
    else if not (Real.isFinite x) then 0.0
    else if x < a + 1.0 then 1.0 - gammaSeries (a, x)
    else gammaCf (a, x)

  (* ---- Regularized incomplete beta I_x(a, b) ---- *)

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
    else
      let
        val logFront = a * Math.ln x + b * ln1p (~x) - lbeta (a, b)
        val front = Math.exp logFront
        val res =
          if x < (a + 1.0) / (a + b + 2.0) then
            front * betaCf (a, b, x) / a
          else
            1.0 - front * betaCf (b, a, 1.0 - x) / b
      in
        if res < 0.0 then 0.0 else if res > 1.0 then 1.0 else res
      end

  (* ---- Bessel J_0, J_1, J_n (Miller backward recurrence + Hankel asymptotic) ---- *)

  fun besselHankel (n : int, x : real) : real =
    let
      val fnr = Real.fromInt n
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
        val an = Int.abs n
        val negX = x < 0.0
        val ax = Real.abs x
        val signN = if negN andalso (an mod 2) = 1 then ~1.0 else 1.0
        val signX = if negX andalso (an mod 2) = 1 then ~1.0 else 1.0
        val sign = signN * signX
        val mag =
          if ax > 40.0 andalso 8.0 * ax > Real.fromInt (4 * an * an + 280) then
            besselHankel (an, ax)
          else
            besselMiller (an, ax)
      in
        sign * mag
      end

  fun besselJ0 x = besselJn (0, x)
  fun besselJ1 x = besselJn (1, x)

  (* ---- Normalized cardinal sine sin(pi * x) / (pi * x) ---- *)

  fun sinc x =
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
          let
            val ki = Real.round k handle Overflow => 0
            val sgn = if (ki mod 2) = 0 then 1.0 else ~1.0
          in
            (sgn * Math.sin (Math.pi * r)) / (Math.pi * x)
          end
      end
end
