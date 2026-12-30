(* Special mathematical functions: NAG Mark 31.1 S01-S22 parity on IEEE-754
   binary64 reals and Complex.t. Pure SML '97, zero ref, zero _prim. *)

(* Implements: SPECIAL *)
structure Special :> SPECIAL =
struct
  val nan = 0.0 / 0.0
  val pi = FloatConst.pi
  val twoPi = FloatConst.twoPi
  val halfPi = FloatConst.halfPi
  val sqrtPi = FloatConst.sqrtPi
  val invSqrtPi = 1.0 / sqrtPi
  val twoOverSqrtPi = FloatConst.twoOverSqrtPi
  val sqrtTwo = FloatConst.sqrt2
  val lnTwo = FloatConst.ln2
  val lnSqrtTwoPi = FloatConst.lnSqrt2Pi
  val eulerGamma = FloatConst.eulerGamma
  val invSqrtTwoPi = 1.0 / FloatConst.sqrt2Pi
  val invE = Math.exp ~1.0

  (* ---- Section 1: Elementary helpers, cbrt, sinPi, cosPi, sinc ---- *)

  fun safeExp logv =
    if Real.isNan logv then nan
    else if logv > 709.78 then Real.posInf
    else if logv < ~745.2 then 0.0
    else Math.exp logv

  fun isIntReal r = Real.isFinite r andalso Real.== (r, Real.realFloor r)

  fun evenIntSign (k : real) : real =
    if Real.== (Real.rem (k, 2.0), 0.0) then 1.0 else ~1.0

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

  fun cbrt (x : real) : real =
    if Real.isNan x orelse not (Real.isFinite x) orelse Real.== (x, 0.0) then x
    else
      let
        val neg = x < 0.0
        val ax = Real.abs x
        val {man, exp} = Real.toManExp ax
        val q = Int.div (exp, 3)
        val r = Int.mod (exp, 3)
        val m =
          if r = 0 then man
          else if r = 1 then man * 2.0
          else man * 4.0
        (* Cubic minimax initial guess on [0.5, 4.0) *)
        val y0 =
          if m < 1.0 then 0.592 + 0.408 * m
          else if m < 2.0 then 0.740 + 0.260 * m
          else 0.946 + 0.160 * m
        fun halley y =
          let val y3 = y * y * y
          in y * (y3 + 2.0 * m) / (2.0 * y3 + m) end
        val y1 = halley (halley (halley (halley y0)))
        val res = Real.fromManExp {man = y1, exp = q}
      in
        if neg then ~res else res
      end

  fun sinPi (x : real) : real =
    if Real.isNan x orelse not (Real.isFinite x) then nan
    else if Real.== (x, 0.0) then x
    else
      let
        val ax = Real.abs x
      in
        if ax >= 9007199254740992.0 then Real.copySign (0.0, x)
        else
          let
            val sgn = if x < 0.0 then ~1.0 else 1.0
            val r = Real.rem (ax, 2.0)
          in
            if Real.== (r, 0.0) orelse Real.== (r, 1.0) then Real.copySign (0.0, x)
            else if Real.== (r, 0.5) then sgn
            else if Real.== (r, 1.5) then ~sgn
            else if r < 0.5 then
              sgn * (if r <= 0.25 then Math.sin (pi * r) else Math.cos (pi * (0.5 - r)))
            else if r < 1.0 then
              let val u = 1.0 - r
              in sgn * (if u <= 0.25 then Math.sin (pi * u) else Math.cos (pi * (0.5 - u))) end
            else if r < 1.5 then
              let val u = r - 1.0
              in ~sgn * (if u <= 0.25 then Math.sin (pi * u) else Math.cos (pi * (0.5 - u))) end
            else
              let val u = 2.0 - r
              in ~sgn * (if u <= 0.25 then Math.sin (pi * u) else Math.cos (pi * (0.5 - u))) end
          end
      end

  fun cosPi (x : real) : real =
    if Real.isNan x orelse not (Real.isFinite x) then nan
    else
      let
        val ax = Real.abs x
      in
        if ax >= 9007199254740992.0 then 1.0
        else
          let val r = Real.rem (ax, 2.0)
          in
            if Real.== (r, 0.0) then 1.0
            else if Real.== (r, 1.0) then ~1.0
            else if Real.== (r, 0.5) orelse Real.== (r, 1.5) then 0.0
            else if r < 0.5 then
              if r <= 0.25 then Math.cos (pi * r) else Math.sin (pi * (0.5 - r))
            else if r < 1.0 then
              let val u = 1.0 - r
              in ~(if u <= 0.25 then Math.cos (pi * u) else Math.sin (pi * (0.5 - u))) end
            else if r < 1.5 then
              let val u = r - 1.0
              in ~(if u <= 0.25 then Math.cos (pi * u) else Math.sin (pi * (0.5 - u))) end
            else
              let val u = 2.0 - r
              in if u <= 0.25 then Math.cos (pi * u) else Math.sin (pi * (0.5 - u)) end
          end
      end

  fun cExpIPi (t : real) : Complex.t =
    {re = cosPi t, im = sinPi t}

  fun sinc x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then 0.0
    else if Real.== (x, 0.0) then 1.0
    else if Real.abs x < 1.0e~4 then
      let val x2 = x * x
      in 1.0 - x2 * (1.0 / 6.0 - x2 * (1.0 / 120.0 - x2 / 5040.0)) end
    else
      Math.sin x / x

  fun sincPi x =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then 0.0
    else if Real.== (x, 0.0) then 1.0
    else if Real.abs x < 1.0e~4 then
      let
        val t = pi * x
        val t2 = t * t
      in
        1.0 - t2 * (1.0 / 6.0 - t2 * (1.0 / 120.0 - t2 / 5040.0))
      end
    else
      sinPi x / (pi * x)

  (* ---- Section 2: Cody erf/erfc/erfcx, erfinv, erfcinv, Faddeeva, Dawson, erfi ---- *)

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

  fun erfcinv y =
    if Real.isNan y orelse y < 0.0 orelse y > 2.0 then nan
    else if Real.== (y, 0.0) then Real.posInf
    else if Real.== (y, 2.0) then Real.negInf
    else if Real.== (y, 1.0) then 0.0
    else if y > 1.0 then ~(erfcinv (2.0 - y))
    else if y >= 0.25 then erfinv (1.0 - y)
    else
      let
        val lny = Math.ln y
        val x0 =
          if y >= 1.0e~10 then
            ~(MathInternal.qnormAs241 (0.5 * y)) / sqrtTwo
          else
            let
              val s = ~lny - 0.5 * Math.ln pi
            in
              Math.sqrt (Real.max (1.0, s - 0.5 * Math.ln s))
            end
        (* Log-domain Halley on g(x) = -x^2 + ln(erfcx x) - ln(y) = 0,
           free of erfc underflow down to subnormal y ~ 1e-320. *)
        fun logHalley (k, x) =
          if k >= 10 then x
          else
            let
              val ex = erfcx x
              val g = ~(x * x) + Math.ln ex - lny
              val gp = ~(twoOverSqrtPi) / ex
              val u = g / gp
              val x' = x - u / (1.0 + 0.5 * u * (2.0 * x + gp))
            in
              if Real.abs (x' - x) <= 1.0e~15 * Real.max (1.0, x') then x'
              else logHalley (k + 1, x')
            end
      in
        logHalley (0, x0)
      end

  (* ---- Complex Faddeeva w(z) = exp(-z^2) * erfc(-i*z) ---- *)
  (* Paired Poisson-summation trapezoidal rule (h = 0.5, exp(-4*pi^2) ~ 7.2e-18)
     for first quadrant |y| < 6 and x < 27, plus Laplace continued fraction for
     large |z|, preserving full 15-digit relative accuracy on both Re and Im. *)

  val faddH = 0.5
  val faddExpA : (real * real) vector =
    Vector.tabulate (18, fn i =>
      let val t = Real.fromInt (i + 1) * faddH
      in (t * t, Math.exp (~(t * t))) end)
  val faddExpB : (real * real) vector =
    Vector.tabulate (19, fn i =>
      let val t = (Real.fromInt i + 0.5) * faddH
      in (t * t, Math.exp (~(t * t))) end)

  fun faddeevaLaplaceCf (z : Complex.t) : Complex.t =
    let
      val tiny = 1.0e~300
      fun safeC w = if Complex.abs w < tiny then {re = tiny, im = 0.0} else w
      val f0 = safeC z
      fun loop (k, c, d, f) =
        if k > 200 then f
        else
          let
            val a = ~0.5 * Real.fromInt k
            val d1 = safeC (Complex.add (z, Complex.scale (a, d)))
            val c1 = safeC (Complex.add (z, Complex.divide ({re = a, im = 0.0}, c)))
            val d2 = Complex.divide (Complex.one, d1)
            val delta = Complex.mul (c1, d2)
            val f' = Complex.mul (f, delta)
          in
            if Complex.abs (Complex.sub (delta, Complex.one)) <= 1.0e~16 then f'
            else loop (k + 1, c1, d2, f')
          end
      val cfDen = loop (1, f0, Complex.zero, f0)
    in
      Complex.divide ({re = 0.0, im = invSqrtPi}, cfDen)
    end

  fun faddeevaQ1 (x : real, y : real) : Complex.t =
    if Real.== (x, 0.0) then {re = erfcx y, im = 0.0}
    else if x > 1.0e8 orelse y > 1.0e8 then
      let
        val z = {re = x, im = y}
        val invZ = Complex.divide (Complex.one, z)
        val invZ2 = Complex.mul (invZ, invZ)
        val s = Complex.add (Complex.one, Complex.scale (0.5, invZ2))
      in
        Complex.mul ({re = 0.0, im = invSqrtPi}, Complex.mul (invZ, s))
      end
    else if y >= 6.0 orelse x >= 27.0 then
      faddeevaLaplaceCf {re = x, im = y}
    else
      let
        val u = x / faddH
        val frac = Real.abs (u - Real.realRound u)
        val useA = frac >= 0.25
        val z = {re = x, im = y}
        val z2 = Complex.mul (z, z)
        val twoZ = Complex.scale (2.0, z)
        val pts = if useA then faddExpA else faddExpB
        val nPts = Vector.length pts
        val sInit =
          if useA then Complex.divide (Complex.one, z)
          else Complex.zero
        fun sumLoop (i, acc) =
          if i >= nPts then acc
          else
            let
              val (t2, wt) = Vector.sub (pts, i)
              val denom = {re = #re z2 - t2, im = #im z2}
              val term = Complex.divide (Complex.scale (wt, twoZ), denom)
            in
              sumLoop (i + 1, Complex.add (acc, term))
            end
        val rawSum = sumLoop (0, sInit)
        val trap = Complex.mul ({re = 0.0, im = faddH / pi}, rawSum)
        val sgn = if useA then 1.0 else ~1.0
        val twoX = 2.0 * x
        val ang4 = twoPi * (twoX - Real.realFloor twoX)
        val reExp = y * y - x * x - 4.0 * pi * y
        val pole =
          if reExp < ~745.0 then Complex.zero
          else
            let
              val em = Math.exp (~4.0 * pi * y)
              val e4 = {re = em * Math.cos ang4, im = em * Math.sin ang4}
              val imExp = ang4 - 2.0 * x * y
              val num = Complex.scale (~2.0 * sgn * Math.exp reExp,
                          {re = Math.cos imExp, im = Math.sin imExp})
              val den = Complex.sub (Complex.one, Complex.scale (sgn, e4))
            in
              Complex.divide (num, den)
            end
      in
        Complex.add (trap, pole)
      end

  fun faddeeva (z as {re = x, im = y} : Complex.t) : Complex.t =
    if Complex.isNan z then {re = nan, im = nan}
    else if not (Complex.isFinite z) then
      if y >= 0.0 andalso not (Real.isNan y) then Complex.zero
      else {re = nan, im = nan}
    else if y >= 0.0 then
      if x >= 0.0 then faddeevaQ1 (x, y)
      else Complex.conj (faddeevaQ1 (~x, y))
    else
      let
        val wNeg =
          if x <= 0.0 then faddeevaQ1 (~x, ~y)
          else Complex.conj (faddeevaQ1 (x, ~y))
        val reExp = y * y - x * x
        val twoExp =
          if reExp > 709.0 then
            let
              val c = Math.cos (~2.0 * x * y)
              val s = Math.sin (~2.0 * x * y)
            in
              {re = if Real.== (c, 0.0) then 0.0 else Real.posInf * c,
               im = if Real.== (s, 0.0) then 0.0 else Real.posInf * s}
            end
          else if reExp < ~745.0 then Complex.zero
          else
            let val mag = 2.0 * Math.exp reExp
            in {re = mag * Math.cos (~2.0 * x * y), im = mag * Math.sin (~2.0 * x * y)} end
      in
        Complex.sub (twoExp, wNeg)
      end

  fun dawson (x : real) : real =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then 0.0
    else if Real.== (x, 0.0) then x
    else
      let
        val ax = Real.abs x
        val mag =
          if ax < 1.0e~4 then
            let val x2 = ax * ax
            in ax * (1.0 - x2 * (2.0 / 3.0 - x2 * (4.0 / 15.0 - x2 * (8.0 / 105.0 - x2 * 16.0 / 945.0)))) end
          else if ax >= 1.0e8 then
            let val inv2x = 0.5 / ax
            in inv2x * (1.0 + 0.5 / (ax * ax)) end
          else
            0.5 * sqrtPi * (#im (faddeevaQ1 (ax, 0.0)))
      in
        if x < 0.0 then ~mag else mag
      end

  fun erfi (x : real) : real =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then x
    else if Real.== (x, 0.0) then x
    else
      let
        val ax = Real.abs x
        val mag =
          if ax < 1.0e~4 then
            let val x2 = ax * ax
            in twoOverSqrtPi * ax * (1.0 + x2 * (1.0 / 3.0 + x2 * (0.1 + x2 * (1.0 / 42.0 + x2 / 216.0)))) end
          else if ax <= 26.5 then
            twoOverSqrtPi * Math.exp (ax * ax) * dawson ax
          else if ax <= 27.5 then
            let
              val inv2 = 1.0 / (ax * ax)
              val s = 1.0 + inv2 * (0.5 + inv2 * (0.75 + inv2 * (1.875 + inv2 * 6.5625)))
            in
              safeExp (ax * ax - Math.ln (sqrtPi * ax) + Math.ln s)
            end
          else
            Real.posInf
      in
        if x < 0.0 then ~mag else mag
      end

  (* ---- Section 3: Gamma, lgamma, clgamma, digamma, trigamma, polygamma, beta ---- *)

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
      let val sp = Real.abs (sinPi x)
      in Math.ln pi - Math.ln sp - lgammaPos (1.0 - x) end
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
        val sp = sinPi x
        val sgn = if sp >= 0.0 then 1.0 else ~1.0
        val logMag = Math.ln pi - Math.ln (Real.abs sp) - lgammaPos (1.0 - x)
      in
        sgn * safeExp logMag
      end
    else
      safeExp (lgammaPos x)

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
        val lnSin = Math.ln (Math.sin (pi * r))
        val lgRef = lgammaPos (1.0 - x)
      in
        {re = Math.ln pi - lnSin - lgRef, im = pi * k}
      end
    else
      let
        val k = Real.realFloor x
        val r = x - k
        val logSinBase =
          if y > 20.0 then
            let
              val e = Complex.exp {re = ~twoPi * y, im = twoPi * r}
              val corr = Complex.ln (Complex.sub (Complex.one, e))
            in
              Complex.add (
                {re = pi * y - lnTwo, im = halfPi - pi * r},
                corr
              )
            end
          else
            let
              val pr = pi * r
              val py = pi * y
              val s = {
                re = Math.sin pr * Math.cosh py,
                im = Math.cos pr * Math.sinh py
              }
            in
              Complex.ln s
            end
        val logSin = Complex.sub (logSinBase, {re = 0.0, im = pi * k})
        val lgRef = clgammaRight (Complex.sub (Complex.one, z))
      in
        Complex.sub (Complex.fromReal (Math.ln pi), Complex.add (logSin, lgRef))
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
            else Math.cos (pi * f) / Math.sin (pi * f)
        in
          digamma (1.0 - x) - pi * cotPi
        end
    else
      let
        fun shift (v, acc) =
          if v >= 10.0 then (v, acc)
          else shift (v + 1.0, acc - 1.0 / v)
        val (v, acc) = shift (x, 0.0)
        val inv = 1.0 / v
        val inv2 = inv * inv
        val tail =
          (((((((~3617.0 / 8160.0) * inv2 + 1.0 / 12.0) * inv2
               - 691.0 / 32760.0) * inv2 + 1.0 / 132.0) * inv2
             - 1.0 / 240.0) * inv2 + 1.0 / 252.0) * inv2
           - 1.0 / 120.0) * inv2 + 1.0 / 12.0
      in
        acc + Math.ln v - 0.5 * inv - inv2 * tail
      end

  (* Internal complex digamma psi(z) for cHyp2f1 logarithmic continuation. *)
  fun cDigamma (z as {re = x, im = y} : Complex.t) : Complex.t =
    if Complex.isNan z then {re = nan, im = nan}
    else if Real.== (y, 0.0) then {re = digamma x, im = 0.0}
    else if x <= 0.0 then
      let
        val cotPiZ =
          if y > 20.0 then {re = 0.0, im = ~1.0}
          else if y < ~20.0 then {re = 0.0, im = 1.0}
          else
            let
              val f = x - Real.realFloor x
              val pz = {re = pi * f, im = pi * y}
            in
              Complex.divide (Complex.cos pz, Complex.sin pz)
            end
      in
        Complex.sub (cDigamma (Complex.sub (Complex.one, z)), Complex.scale (pi, cotPiZ))
      end
    else
      let
        fun shift (v, acc) =
          if #re v >= 10.0 andalso Complex.abs v >= 12.0 then (v, acc)
          else shift (Complex.add (v, Complex.one), Complex.sub (acc, Complex.divide (Complex.one, v)))
        val (v, acc) = shift (z, Complex.zero)
        val inv = Complex.divide (Complex.one, v)
        val inv2 = Complex.mul (inv, inv)
        fun poly (c : real, p : Complex.t) = Complex.add (Complex.mul (p, inv2), {re = c, im = 0.0})
        val tail =
          poly (1.0 / 12.0,
            poly (~1.0 / 120.0,
              poly (1.0 / 252.0,
                poly (~1.0 / 240.0,
                  poly (1.0 / 132.0,
                    poly (~691.0 / 32760.0,
                      poly (1.0 / 12.0, {re = ~3617.0 / 8160.0, im = 0.0})))))))
      in
        Complex.sub (
          Complex.sub (Complex.add (acc, Complex.ln v), Complex.scale (0.5, inv)),
          Complex.mul (inv2, tail))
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
          val s = Math.sin (pi * f)
          val csc = pi / s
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

  fun cotDerivPoly (n : int, t : real) : real =
    let
      val c = Array.array (n + 2, 0.0)
      val () = Array.update (c, 1, pi)
      fun step (k, deg) =
        if k >= n then deg
        else
          let
            val next = Array.array (deg + 2, 0.0)
            fun accum j =
              if j > deg then ()
              else
                let val d = ~pi * Real.fromInt j * Array.sub (c, j)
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
            else Math.cos (pi * f) / Math.sin (pi * f)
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

  (* ---- Section 4: Incomplete gamma, beta, inverses, and Owen's T ---- *)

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
      val scale = 1.0 / Math.sqrt (twoPi * a)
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

  fun gammaSeriesSum (a, x) =
    let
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
    in
      loop (1, a, init, init)
    end

  fun gammaSeries (a, x) =
    let
      val logPref = gammaLogPrefix (a, x)
      val s = gammaSeriesSum (a, x)
      val res = Math.exp (logPref + Math.ln s)
    in
      if res < 0.0 then 0.0 else if res > 1.0 then 1.0 else res
    end

  fun gammaCfVal (a, x) =
    let
      val tiny = 1.0e~300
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
    in
      loop (1, b0, c0, d0, d0)
    end

  fun gammaCf (a, x) =
    let
      val logPref = gammaLogPrefix (a, x)
      val cf = gammaCfVal (a, x)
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

  fun logGammaPQInternal (a, x) =
    if x <= 0.0 then (Real.negInf, 0.0)
    else if not (Real.isFinite x) then (0.0, Real.negInf)
    else if x < a + 1.0 then
      let
        val gs = gammaSeriesSum (a, x)
        val logP =
          if gs <= 0.0 orelse not (Real.isFinite gs) then Real.negInf
          else Real.min (0.0, gammaLogPrefix (a, x) + Math.ln gs)
        val logQ =
          if Real.== (logP, Real.negInf) then 0.0
          else if logP < ~lnTwo then log1mexp (~logP)
          else
            let val p = Math.exp logP
            in if p >= 1.0 then Real.negInf else Math.ln (1.0 - p) end
      in
        (logP, logQ)
      end
    else
      let
        val gcf = gammaCfVal (a, x)
        val logQ =
          if gcf <= 0.0 orelse not (Real.isFinite gcf) then Real.negInf
          else Real.min (0.0, gammaLogPrefix (a, x) + Math.ln gcf)
        val logP =
          if Real.== (logQ, Real.negInf) then 0.0
          else if logQ < ~lnTwo then log1mexp (~logQ)
          else
            let val q = Math.exp logQ
            in if q >= 1.0 then Real.negInf else Math.ln (1.0 - q) end
      in
        (logP, logQ)
      end

  fun qnormInternal p =
    if p <= 0.5 then ~(erfcinv (2.0 * p)) * sqrtTwo
    else erfcinv (2.0 * (1.0 - p)) * sqrtTwo

  (* Core inverse for gamma CDF/SF: solves P(a, x) = target when useUpper=false
     or Q(a, x) = target when useUpper=true, for target in (0, 0.5]. *)
  fun gammaInvCore (a : real, target : real, useUpper : bool) : real =
    if Real.== (a, 1.0) then
      if useUpper then ~(Math.ln target) else ~(ln1p (~target))
    else
      let
        val logTarget = Math.ln target
        val lgA = lgamma a
        val zNorm =
          let val z = erfcinv (2.0 * target) * sqrtTwo
          in if useUpper then z else ~z end
        val x0Raw =
          if (not useUpper) andalso (a < 0.5 orelse target < 1.0e~6) then
            let val lx0 = (logTarget + lgamma (a + 1.0)) / a
            in if lx0 > ~700.0 then Math.exp lx0 else 1.0e~300 end
          else if useUpper andalso target < 1.0e~20 andalso a < 5.0 then
            let
              val t0 = ~logTarget - lgA
              val x1 = Real.max (1.0, t0 + (a - 1.0) * Math.ln (Real.max (1.0, t0)))
            in
              x1
            end
          else
            let
              val t = 1.0 / (9.0 * a)
              val w = 1.0 - t + zNorm * Math.sqrt t
            in
              if w > 0.1 then a * w * w * w
              else
                let val lx0 = (logTarget + lgamma (a + 1.0)) / a
                in if lx0 > ~700.0 then Math.exp lx0 else Real.max (1.0e~300, 0.05 * a) end
            end
        val x0 = if Real.isFinite x0Raw andalso x0Raw > 0.0 then x0Raw else Real.max (1.0e~300, a)

        fun logPdfUnit x =
          if a >= 20.0 then gammaLogPrefix (a, x) - Math.ln x
          else (a - 1.0) * Math.ln x - x - lgA

        fun iter (k, x, lo, hi) =
          if k >= 100 then x
          else if target < 1.0e~4 orelse x < 1.0e~10 then
            let
              val (logP, logQ) = logGammaPQInternal (a, x)
              val (err, lo', hi', curLog, sign) =
                if useUpper then
                  let val e = logQ - logTarget
                  in (e, if e > 0.0 then x else lo, if e <= 0.0 then x else hi, logQ, ~1.0) end
                else
                  let val e = logP - logTarget
                  in (e, if e < 0.0 then x else lo, if e >= 0.0 then x else hi, logP, 1.0) end
            in
              if Real.abs err <= 1.0e~14
                 orelse (Real.isFinite hi' andalso hi' - lo' <= 1.0e~15 * Real.max (x, 1.0e~300)) then
                x
              else
                let
                  val lp = logPdfUnit x
                  val diffLog = lp + Math.ln x - curLog
                  val xTry =
                    if Real.isFinite diffLog andalso diffLog > ~700.0 andalso diffLog < 700.0 then
                      let
                        val dLogDLogX = sign * Math.exp diffLog
                        val stepLogX = Real.max (~20.0, Real.min (20.0, err / dLogDLogX))
                      in
                        x * Math.exp (~stepLogX)
                      end
                    else nan
                  val inBounds =
                    Real.isFinite xTry andalso xTry > lo'
                    andalso (not (Real.isFinite hi') orelse xTry < hi')
                in
                  if Real.isFinite xTry andalso Real.abs (xTry - x) <= 1.0e~15 * Real.max (x, 1.0e~300) then
                    xTry
                  else
                    let
                      val xNext =
                        if inBounds then xTry
                        else if Real.isFinite hi' then
                          if lo' > 0.0 andalso hi' > 10.0 * lo' then Math.sqrt (lo' * hi')
                          else if Real.== (lo', 0.0) then (if hi' > 1.0e~290 then hi' * 1.0e~4 else 0.5 * hi')
                          else 0.5 * (lo' + hi')
                        else
                          x * 2.0 + 1.0
                    in
                      if Real.abs (xNext - x) <= 1.0e~15 * Real.max (x, 1.0e~300) then xNext
                      else iter (k + 1, xNext, lo', hi')
                    end
                end
            end
          else
            let
              val f =
                if useUpper then target - regGammaQ (a, x)
                else regGammaP (a, x) - target
              val (lo', hi') = if f < 0.0 then (x, hi) else (lo, x)
            in
              if Real.abs f <= 1.0e~15 * target
                 orelse (Real.isFinite hi' andalso hi' - lo' <= 1.0e~15 * Real.max (x, 1.0e~300)) then
                x
              else
                let
                  val lp = logPdfUnit x
                  val d = if lp > ~700.0 andalso lp < 700.0 then Math.exp lp else 0.0
                  val xTry =
                    if d > 1.0e~300 then
                      let
                        val u = f / d
                        val hTerm = 0.5 * u * ((a - 1.0) / x - 1.0)
                        val den = 1.0 - hTerm
                        val step = if Real.abs den > 0.25 then u / den else u
                      in
                        x - step
                      end
                    else nan
                  val inBounds =
                    Real.isFinite xTry andalso xTry > lo'
                    andalso (not (Real.isFinite hi') orelse xTry < hi')
                in
                  if Real.isFinite xTry andalso Real.abs (xTry - x) <= 1.0e~15 * Real.max (x, 1.0e~300) then
                    xTry
                  else
                    let
                      val xNext =
                        if inBounds then xTry
                        else if Real.isFinite hi' then
                          if lo' > 0.0 andalso hi' > 10.0 * lo' then Math.sqrt (lo' * hi')
                          else if Real.== (lo', 0.0) then (if hi' > 1.0e~290 then hi' * 1.0e~4 else 0.5 * hi')
                          else 0.5 * (lo' + hi')
                        else
                          x * 2.0 + 1.0
                    in
                      if Real.abs (xNext - x) <= 1.0e~15 * Real.max (x, 1.0e~300) then xNext
                      else iter (k + 1, xNext, lo', hi')
                    end
                end
            end
      in
        iter (0, x0, 0.0, Real.posInf)
      end

  fun regGammaPInv (a : real, p : real) : real =
    if Real.isNan a orelse Real.isNan p orelse not (Real.isFinite a)
       orelse a <= 0.0 orelse p < 0.0 orelse p > 1.0 then nan
    else if Real.== (p, 0.0) then 0.0
    else if Real.== (p, 1.0) then Real.posInf
    else if p <= 0.5 then gammaInvCore (a, p, false)
    else gammaInvCore (a, 1.0 - p, true)

  fun regGammaQInv (a : real, q : real) : real =
    if Real.isNan a orelse Real.isNan q orelse not (Real.isFinite a)
       orelse a <= 0.0 orelse q < 0.0 orelse q > 1.0 then nan
    else if Real.== (q, 0.0) then Real.posInf
    else if Real.== (q, 1.0) then 0.0
    else if q <= 0.5 then gammaInvCore (a, q, true)
    else gammaInvCore (a, 1.0 - q, false)

  (* ---- Regularized incomplete beta I_x(a, b) and inverse ---- *)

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
            val aa1 = fm * (b - fm) * x / ((qam + m2) * (a + m2))
            val d1Raw = 1.0 + aa1 * d
            val d1 = 1.0 / (if Real.abs d1Raw < tiny then tiny else d1Raw)
            val c1Raw = 1.0 + aa1 / c
            val c1 = if Real.abs c1Raw < tiny then tiny else c1Raw
            val h1 = h * d1 * c1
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

  fun logBetaIInternal (a, b, x) =
    if x <= 0.0 then Real.negInf
    else if x >= 1.0 then 0.0
    else if x < (a + 1.0) / (a + b + 2.0) then
      let val cf = betaCf (a, b, x)
      in
        if cf <= 0.0 orelse not (Real.isFinite cf) then Real.negInf
        else Real.min (0.0, betaLogFront (a, b, x) + Math.ln (cf / a))
      end
    else
      let
        val cf = betaCf (b, a, 1.0 - x)
        val logOther =
          if cf <= 0.0 orelse not (Real.isFinite cf) then Real.negInf
          else Real.min (0.0, betaLogFront (a, b, x) + Math.ln (cf / b))
      in
        if Real.== (logOther, Real.negInf) then 0.0
        else if logOther >= 0.0 then Real.negInf
        else log1mexp (~logOther)
      end

  fun betaInvLeft (a : real, b : real, p : real) : real =
    if Real.== (p, 0.0) then 0.0
    else if Real.== (p, 1.0) then 1.0
    else if Real.== (a, 1.0) andalso Real.== (b, 1.0) then p
    else if Real.== (b, 1.0) then Math.pow (p, 1.0 / a)
    else if Real.== (a, 1.0) then ~(expm1 (ln1p (~p) / b))
    else
      let
        val lb = lbeta (a, b)
        val logP = Math.ln p
        val x0Raw =
          if a > 1.0 andalso b > 1.0 then
            let
              val z = ~(qnormInternal p)
              val yp = (z * z - 3.0) / 6.0
              val h = 2.0 / (1.0 / (2.0 * a - 1.0) + 1.0 / (2.0 * b - 1.0))
              val w =
                z * Math.sqrt (h + yp) / h
                - (1.0 / (2.0 * b - 1.0) - 1.0 / (2.0 * a - 1.0)) * (yp + 5.0 / 6.0 - 2.0 / (3.0 * h))
              val ex = if 2.0 * w > 700.0 then Real.posInf else Math.exp (2.0 * w)
            in
              if Real.isFinite ex then a / (a + b * ex) else 0.0
            end
          else
            let
              val lx0 = (logP + Math.ln a + lb) / a
              val est = if lx0 > ~700.0 then Math.exp lx0 else 0.0
            in
              if Real.isFinite est andalso est > 0.0 andalso est < 1.0 then est
              else a / (a + b)
            end
        val x0 =
          if not (Real.isFinite x0Raw) orelse x0Raw <= 0.0 orelse x0Raw >= 1.0 then
            let val lx0 = (logP + Math.ln a + lb) / a
            in
              if lx0 > ~700.0 andalso lx0 < ~0.01 then Math.exp lx0
              else if a < b then (a / b) / (1.0 + a / b)
              else 1.0 / (1.0 + b / a)
            end
          else x0Raw

        fun iter (k, x, lo, hi) =
          if k >= 100 then x
          else if p < 1.0e~6 orelse x < 1.0e~10 then
            let
              val curLog = logBetaIInternal (a, b, x)
              val err = curLog - logP
              val (lo', hi') = if err < 0.0 then (x, hi) else (lo, x)
            in
              if Real.abs err <= 1.0e~14 orelse hi' - lo' <= 1.0e~15 * Real.max (x, 1.0e~300) then
                x
              else
                let
                  val lp = (a - 1.0) * Math.ln x + (b - 1.0) * ln1p (~x) - lb
                  val diffLog = lp + Math.ln x - curLog
                  val xTry =
                    if Real.isFinite diffLog andalso diffLog > ~700.0 andalso diffLog < 700.0 then
                      let val stepLogX = Real.max (~20.0, Real.min (20.0, err / Math.exp diffLog))
                      in x * Math.exp (~stepLogX) end
                    else nan
                in
                  if Real.isFinite xTry andalso Real.abs (xTry - x) <= 1.0e~15 * Real.max (x, 1.0e~300) then
                    xTry
                  else
                    let
                      val xNext =
                        if Real.isFinite xTry andalso xTry > lo' andalso xTry < hi' then xTry
                        else if lo' > 0.0 andalso hi' > 10.0 * lo' then Math.sqrt (lo' * hi')
                        else if Real.== (lo', 0.0) then (if hi' > 1.0e~290 then hi' * 1.0e~4 else 0.5 * hi')
                        else 0.5 * (lo' + hi')
                    in
                      if Real.abs (xNext - x) <= 1.0e~15 * Real.max (x, 1.0e~300) then xNext
                      else iter (k + 1, xNext, lo', hi')
                    end
                end
            end
          else
            let
              val f = regBetaI (a, b, x) - p
              val (lo', hi') = if f < 0.0 then (x, hi) else (lo, x)
            in
              if Real.abs f <= 1.0e~15 * p orelse hi' - lo' <= 1.0e~15 * Real.max (x, 1.0e~300) then
                x
              else
                let
                  val lp = (a - 1.0) * Math.ln x + (b - 1.0) * ln1p (~x) - lb
                  val d = if lp > ~700.0 andalso lp < 700.0 then Math.exp lp else 0.0
                  val xTry =
                    if d > 1.0e~300 then
                      let
                        val u = f / d
                        val hTerm = 0.5 * u * ((a - 1.0) / x - (b - 1.0) / (1.0 - x))
                        val den = 1.0 - hTerm
                        val step = if Real.abs den > 0.25 then u / den else u
                      in
                        x - step
                      end
                    else nan
                in
                  if Real.isFinite xTry andalso Real.abs (xTry - x) <= 1.0e~15 * Real.max (x, 1.0e~300) then
                    xTry
                  else
                    let
                      val xNext =
                        if Real.isFinite xTry andalso xTry > lo' andalso xTry < hi' then xTry
                        else if lo' > 0.0 andalso hi' > 10.0 * lo' then Math.sqrt (lo' * hi')
                        else if Real.== (lo', 0.0) then (if hi' > 1.0e~290 then hi' * 1.0e~4 else 0.5 * hi')
                        else 0.5 * (lo' + hi')
                    in
                      if Real.abs (xNext - x) <= 1.0e~15 * Real.max (x, 1.0e~300) then xNext
                      else iter (k + 1, xNext, lo', hi')
                    end
                end
            end
      in
        iter (0, x0, 0.0, 1.0)
      end

  fun regBetaIInv (a : real, b : real, p : real) : real =
    if Real.isNan a orelse Real.isNan b orelse Real.isNan p
       orelse not (Real.isFinite a) orelse not (Real.isFinite b)
       orelse a <= 0.0 orelse b <= 0.0 orelse p < 0.0 orelse p > 1.0 then nan
    else if p <= 0.5 then betaInvLeft (a, b, p)
    else 1.0 - betaInvLeft (b, a, 1.0 - p)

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
          integral / twoPi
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
        else if Real.== (ah, 0.0) then sgn * Math.atan aa / twoPi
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

  (* ---- Section 5: Exponential, Logarithmic, Trig, Hyperbolic, and Fresnel Integrals ---- *)

  fun expIntEnCf (n : int, x : real) : real =
    let
      val tiny = 1.0e~300
      val fnr = Real.fromInt n
      val b0 = x + fnr
      val c0 = 1.0 / tiny
      val d0 = 1.0 / (if Real.abs b0 < tiny then tiny else b0)
      fun loop (i, b, c, d, h) =
        if i > 2000 then h
        else
          let
            val fi = Real.fromInt i
            val an = ~(fi * (fnr - 1.0 + fi))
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
    in
      if x > 700.0 then safeExp (~x + Math.ln cf)
      else Math.exp (~x) * cf
    end

  fun expIntE1 (x : real) : real =
    if Real.isNan x orelse x < 0.0 then nan
    else if Real.== (x, 0.0) then Real.posInf
    else if not (Real.isFinite x) then 0.0
    else if x <= 1.0 then
      let
        fun loop (k, fact, sum) =
          if k > 60 then sum
          else
            let
              val fk = Real.fromInt k
              val fact' = fact * (~x) / fk
              val term = fact' / fk
              val sum' = sum + term
            in
              if Real.abs term <= 1.0e~16 * Real.abs sum' then sum'
              else loop (k + 1, fact', sum')
            end
        val s = loop (1, 1.0, 0.0)
      in
        ~eulerGamma - Math.ln x - s
      end
    else
      expIntEnCf (1, x)

  fun expIntEn (n : int, x : real) : real =
    if n < 0 orelse Real.isNan x orelse x < 0.0 then nan
    else if not (Real.isFinite x) then 0.0
    else if n = 0 then
      if Real.== (x, 0.0) then Real.posInf
      else safeExp (~x - Math.ln x)
    else if Real.== (x, 0.0) then
      if n = 1 then Real.posInf else 1.0 / Real.fromInt (n - 1)
    else if n = 1 then
      expIntE1 x
    else if x > 1.0 then
      expIntEnCf (n, x)
    else
      let
        val nm1 = n - 1
        fun harmonic (j, acc) =
          if j > nm1 then acc else harmonic (j + 1, acc + 1.0 / Real.fromInt j)
        val psiN = ~eulerGamma + harmonic (1, 0.0)
        val init = 1.0 / Real.fromInt nm1
        fun loop (k, fact, sum) =
          if k > 80 then sum
          else
            let
              val fk = Real.fromInt k
              val fact' = fact * (~x) / fk
              val del =
                if k = nm1 then ~(fact' * (Math.ln x - psiN))
                else ~(fact' / Real.fromInt (k - nm1))
              val sum' = sum + del
            in
              if k > nm1 andalso Real.abs del <= 1.0e~16 * Real.abs sum' then sum'
              else if k > 25 andalso k < nm1 andalso Real.abs del <= 1.0e~16 * Real.abs sum' then sum'
              else loop (k + 1, fact', sum')
            end
      in
        loop (1, 1.0, init)
      end

  fun expIntEi (x : real) : real =
    if Real.isNan x then nan
    else if Real.== (x, 0.0) then Real.negInf
    else if not (Real.isFinite x) then (if x > 0.0 then Real.posInf else 0.0)
    else if x < 0.0 then ~(expIntE1 (~x))
    else if x <= 40.0 then
      let
        fun loop (k, fact, sum) =
          if k > 200 then sum
          else
            let
              val fk = Real.fromInt k
              val fact' = fact * x / fk
              val term = fact' / fk
              val sum' = sum + term
            in
              if term <= 1.0e~16 * sum' then sum'
              else loop (k + 1, fact', sum')
            end
        val s = loop (1, 1.0, 0.0)
      in
        eulerGamma + Math.ln x + s
      end
    else
      let
        fun asymp (k, term, sum, prev) =
          if k > 60 then sum
          else
            let
              val term' = term * Real.fromInt k / x
              val sum' = sum + term'
            in
              if term' <= 1.0e~16 * sum' then sum'
              else if k > 2 andalso term' > prev then sum
              else asymp (k + 1, term', sum', term')
            end
        val s = asymp (1, 1.0, 1.0, 1.0)
      in
        safeExp (x - Math.ln x + Math.ln s)
      end

  fun logIntLi (x : real) : real =
    if Real.isNan x orelse x < 0.0 then nan
    else if Real.== (x, 0.0) then 0.0
    else if Real.== (x, 1.0) then Real.negInf
    else if not (Real.isFinite x) then Real.posInf
    else if Real.abs (x - 1.0) < 0.25 then expIntEi (log1p (x - 1.0))
    else expIntEi (Math.ln x)

  (* Auxiliary (f(x), g(x)) for Si/Ci via complex Laguerre CF for exp(ix)*E_1(ix) = g - i*f. *)
  fun siCiAux (x : real) : real * real =
    if x >= 35.0 then
      let
        val invX = 1.0 / x
        val invX2 = invX * invX
        fun asymp (k, termF, termG, sumF, sumG, prev) =
          if k > 30 then (sumF, sumG)
          else
            let
              val fk2 = Real.fromInt (2 * k)
              val termF' = ~(termF * (fk2 - 1.0) * fk2 * invX2)
              val termG' = ~(termG * fk2 * (fk2 + 1.0) * invX2)
              val cur = Real.abs termF' + Real.abs termG'
            in
              if cur <= 1.0e~16 * (Real.abs sumF + Real.abs sumG) then (sumF + termF', sumG + termG')
              else if k > 2 andalso cur > prev then (sumF, sumG)
              else asymp (k + 1, termF', termG', sumF + termF', sumG + termG', cur)
            end
        val (sf, sg) = asymp (1, invX, invX2, invX, invX2, invX + invX2)
      in
        (sf, sg)
      end
    else
      let
        val tiny = 1.0e~300
        fun safeC w = if Complex.abs w < tiny then {re = tiny, im = 0.0} else w
        val b0 = {re = 1.0, im = x}
        val c0 = {re = 1.0 / tiny, im = 0.0}
        val d0 = Complex.divide (Complex.one, b0)
        fun loop (i, b, c, d, h) =
          if i > 1000 then h
          else
            let
              val fi = Real.fromInt i
              val an = ~(fi * fi)
              val b' = {re = #re b + 2.0, im = #im b}
              val d1 = safeC (Complex.add (Complex.scale (an, d), b'))
              val c1 = safeC (Complex.add (b', Complex.divide ({re = an, im = 0.0}, c)))
              val d2 = Complex.divide (Complex.one, d1)
              val del = Complex.mul (d2, c1)
              val h' = Complex.mul (h, del)
            in
              if Complex.abs (Complex.sub (del, Complex.one)) <= 3.0e~16 then h'
              else loop (i + 1, b', c1, d2, h')
            end
        val res = loop (1, b0, c0, d0, d0)
      in
        (~(#im res), #re res)
      end

  fun sinIntSi (x : real) : real =
    if Real.isNan x then nan
    else if Real.== (x, 0.0) then x
    else if not (Real.isFinite x) then (if x > 0.0 then halfPi else ~halfPi)
    else
      let
        val ax = Real.abs x
        val mag =
          if ax <= 2.0 then
            let
              val mx2 = ~(ax * ax)
              fun loop (k, fact, sum) =
                if k > 40 then sum
                else
                  let
                    val d1 = Real.fromInt (2 * k)
                    val d2 = Real.fromInt (2 * k + 1)
                    val fact' = fact * mx2 / (d1 * d2)
                    val term = fact' / d2
                    val sum' = sum + term
                  in
                    if Real.abs term <= 1.0e~16 * Real.abs sum' then sum'
                    else loop (k + 1, fact', sum')
                  end
            in
              loop (1, ax, ax)
            end
          else
            let val (f, g) = siCiAux ax
            in halfPi - f * Math.cos ax - g * Math.sin ax end
      in
        if x < 0.0 then ~mag else mag
      end

  fun cosIntCi (x : real) : real =
    if Real.isNan x orelse x < 0.0 then nan
    else if Real.== (x, 0.0) then Real.negInf
    else if not (Real.isFinite x) then 0.0
    else if x <= 2.0 then
      let
        val mx2 = ~(x * x)
        fun loop (k, fact, sum) =
          if k > 40 then sum
          else
            let
              val d1 = Real.fromInt (2 * k - 1)
              val d2 = Real.fromInt (2 * k)
              val fact' = fact * mx2 / (d1 * d2)
              val term = fact' / d2
              val sum' = sum + term
            in
              if Real.abs term <= 1.0e~16 * Real.abs sum' then sum'
              else loop (k + 1, fact', sum')
            end
      in
        eulerGamma + Math.ln x + loop (1, 1.0, 0.0)
      end
    else
      let val (f, g) = siCiAux x
      in f * Math.sin x - g * Math.cos x end

  fun sinhIntShi (x : real) : real =
    if Real.isNan x then nan
    else if Real.== (x, 0.0) then x
    else if not (Real.isFinite x) then x
    else
      let
        val ax = Real.abs x
        val mag =
          if ax <= 4.0 then
            let
              val x2 = ax * ax
              fun loop (k, fact, sum) =
                if k > 60 then sum
                else
                  let
                    val d1 = Real.fromInt (2 * k)
                    val d2 = Real.fromInt (2 * k + 1)
                    val fact' = fact * x2 / (d1 * d2)
                    val term = fact' / d2
                    val sum' = sum + term
                  in
                    if term <= 1.0e~16 * sum' then sum'
                    else loop (k + 1, fact', sum')
                  end
            in
              loop (1, ax, ax)
            end
          else if ax <= 700.0 then
            0.5 * (expIntEi ax + expIntE1 ax)
          else
            let
              fun asymp (k, term, sum, prev) =
                if k > 60 then sum
                else
                  let
                    val term' = term * Real.fromInt k / ax
                    val sum' = sum + term'
                  in
                    if term' <= 1.0e~16 * sum' then sum'
                    else if k > 2 andalso term' > prev then sum
                    else asymp (k + 1, term', sum', term')
                  end
              val s = asymp (1, 1.0, 1.0, 1.0)
            in
              safeExp (ax - Math.ln (2.0 * ax) + Math.ln s)
            end
      in
        if x < 0.0 then ~mag else mag
      end

  fun coshIntChi (x : real) : real =
    if Real.isNan x orelse x < 0.0 then nan
    else if Real.== (x, 0.0) then Real.negInf
    else if not (Real.isFinite x) then Real.posInf
    else if x <= 4.0 then
      let
        val x2 = x * x
        fun loop (k, fact, sum) =
          if k > 60 then sum
          else
            let
              val d1 = Real.fromInt (2 * k - 1)
              val d2 = Real.fromInt (2 * k)
              val fact' = fact * x2 / (d1 * d2)
              val term = fact' / d2
              val sum' = sum + term
            in
              if term <= 1.0e~16 * sum' then sum'
              else loop (k + 1, fact', sum')
            end
      in
        eulerGamma + Math.ln x + loop (1, 1.0, 0.0)
      end
    else if x <= 700.0 then
      0.5 * (expIntEi x - expIntE1 x)
    else
      sinhIntShi x

  (* Fresnel (S(x), C(x)) for finite x >= 0. *)
  fun fresnelSCNonNeg (ax : real) : real * real =
    if Real.== (ax, 0.0) then (0.0, 0.0)
    else if ax <= 1.5 then
      let
        val pix2 = halfPi * ax * ax
        val mpix2Sq = ~(pix2 * pix2)
        fun loopC (k, fact, sum) =
          if k > 40 then sum
          else
            let
              val d1 = Real.fromInt (2 * k - 1)
              val d2 = Real.fromInt (2 * k)
              val fact' = fact * mpix2Sq / (d1 * d2)
              val term = fact' / Real.fromInt (4 * k + 1)
              val sum' = sum + term
            in
              if Real.abs term <= 1.0e~16 * Real.abs sum' then sum'
              else loopC (k + 1, fact', sum')
            end
        fun loopS (k, fact, sum) =
          if k > 40 then sum
          else
            let
              val d1 = Real.fromInt (2 * k)
              val d2 = Real.fromInt (2 * k + 1)
              val fact' = fact * mpix2Sq / (d1 * d2)
              val term = fact' / Real.fromInt (4 * k + 3)
              val sum' = sum + term
            in
              if Real.abs term <= 1.0e~16 * Real.abs sum' then sum'
              else loopS (k + 1, fact', sum')
            end
        val cVal = ax * loopC (1, 1.0, 1.0)
        val sVal = ax * loopS (1, pix2, pix2 / 3.0)
      in
        (sVal, cVal)
      end
    else
      let
        (* Accurate phase (pi/2)*x^2 via Dekker TwoProd to preserve precision for large x *)
        val (x2Hi, x2Lo) = DotAcc.twoProd (ax, ax)
        val halfX2 = 0.5 * Real.rem (x2Hi, 4.0) + 0.5 * x2Lo
        val sp = sinPi halfX2
        val cp = cosPi halfX2
        val (f, g) =
          if ax >= 35.0 then
            let
              val invPiX = 1.0 / (pi * ax)
              val invPiX2 = 1.0 / (pi * ax * ax)
              fun asymp (k, termF, termG, sumF, sumG, prev) =
                if k > 25 then (sumF, sumG)
                else
                  let
                    val f1 = Real.fromInt (4 * k - 3)
                    val f2 = Real.fromInt (4 * k - 1)
                    val f3 = Real.fromInt (4 * k + 1)
                    val termF' = ~(termF * f1 * f2 * invPiX2 * invPiX2)
                    val termG' = ~(termG * f2 * f3 * invPiX2 * invPiX2)
                    val cur = Real.abs termF' + Real.abs termG'
                  in
                    if cur <= 1.0e~16 * (Real.abs sumF + Real.abs sumG) then (sumF + termF', sumG + termG')
                    else if k > 2 andalso cur > prev then (sumF, sumG)
                    else asymp (k + 1, termF', termG', sumF + termF', sumG + termG', cur)
                  end
              val f0 = invPiX
              val g0 = invPiX * invPiX2
            in
              asymp (1, f0, g0, f0, g0, f0 + g0)
            end
          else
            (* Complex Lentz CF for erfc(z)/exp(-z^2) at z = (sqrt(pi)/2)*(1 - i)*x *)
            let
              val tiny = 1.0e~300
              fun safeC w = if Complex.abs w < tiny then {re = tiny, im = 0.0} else w
              val b0 = {re = 1.0, im = ~(pi * ax * ax)}
              val c0 = {re = 1.0 / tiny, im = 0.0}
              val d0 = Complex.divide (Complex.one, b0)
              fun loop (k, b, c, d, h) =
                if k > 1000 then h
                else
                  let
                    val fk = Real.fromInt k
                    val an = ~((2.0 * fk - 1.0) * (2.0 * fk))
                    val b' = {re = #re b + 4.0, im = #im b}
                    val d1 = safeC (Complex.add (Complex.scale (an, d), b'))
                    val c1 = safeC (Complex.add (b', Complex.divide ({re = an, im = 0.0}, c)))
                    val d2 = Complex.divide (Complex.one, d1)
                    val del = Complex.mul (d2, c1)
                    val h' = Complex.mul (h, del)
                  in
                    if Complex.abs (Complex.sub (del, Complex.one)) <= 3.0e~16 then h'
                    else loop (k + 1, b', c1, d2, h')
                  end
              val cf = loop (1, b0, c0, d0, d0)
              (* f - i*g = (1 / (1 + i)) * (1 - i) * ax * cf = -i * ax * cf?
                 Check: erfc(z)/exp(-z^2) = (2*z/sqrt(pi)) * cf = (1 - i)*ax * cf.
                 (1 + i)/2 * erfc(z)/exp(-z^2) = (1 + i)(1 - i)/2 * ax * cf = ax * cf.
                 And C + i*S = (1+i)/2 - exp(i*pi*x^2/2) * (ax * cf).
                 With C = 0.5 + f*sin - g*cos, S = 0.5 - f*cos - g*sin:
                 C + i*S = (1+i)/2 - (cos + i*sin) * (g + i*f)!
                 So g + i*f = ax * cf => f = ax * Im(cf), g = ax * Re(cf)! *)
              val prod = Complex.scale (ax, cf)
            in
              (#im prod, #re prod)
            end
        val cVal = 0.5 + f * sp - g * cp
        val sVal = 0.5 - f * cp - g * sp
      in
        (sVal, cVal)
      end

  fun fresnelS (x : real) : real =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then (if x > 0.0 then 0.5 else ~0.5)
    else if Real.== (x, 0.0) then x
    else
      let val (s, _) = fresnelSCNonNeg (Real.abs x)
      in if x < 0.0 then ~s else s end

  fun fresnelC (x : real) : real =
    if Real.isNan x then nan
    else if not (Real.isFinite x) then (if x > 0.0 then 0.5 else ~0.5)
    else if Real.== (x, 0.0) then x
    else
      let val (_, c) = fresnelSCNonNeg (Real.abs x)
      in if x < 0.0 then ~c else c end

  (* ---- Section 6: Lambert W0, Wm1, and complex W_k(z) ---- *)

  fun lambertBranchSeries (p : real) : real =
    ~1.0 + p * (1.0 + p * (~(1.0 / 3.0) + p * (11.0 / 72.0
      + p * (~(43.0 / 540.0) + p * (769.0 / 17280.0
      + p * (~(221.0 / 8505.0) + p * (680863.0 / 43545600.0)))))))

  fun lambertW0 (x : real) : real =
    if Real.isNan x orelse x < ~invE then nan
    else if Real.== (x, ~invE) then ~1.0
    else if Real.== (x, 0.0) then x
    else if not (Real.isFinite x) then Real.posInf
    else
      let
        val d = x + invE
        val w0 =
          if d < 0.05 then
            lambertBranchSeries (Math.sqrt (Real.max (0.0, 2.0 * FloatConst.e * d)))
          else if x <= 1.0 then
            x * (60.0 + x * (114.0 + 17.0 * x)) / (60.0 + x * (174.0 + 101.0 * x))
          else
            let
              val l1 = Math.ln x
              val l2 = Math.ln l1
            in
              l1 - l2 + l2 / l1 + l2 * (l2 - 2.0) / (2.0 * l1 * l1)
            end
        fun halley (k, w) =
          if k >= 30 then w
          else
            let
              val dw =
                if w > 1.0 then
                  let
                    val r = w - x * Math.exp (~w)
                    val wp1 = w + 1.0
                  in
                    r / (wp1 - (w + 2.0) * r / (2.0 * wp1))
                  end
                else
                  let
                    val ew = Math.exp w
                    val f = w * ew - x
                    val wp1 = w + 1.0
                    val denom = ew * wp1 - (w + 2.0) * f / (2.0 * wp1)
                  in
                    if Real.== (denom, 0.0) then 0.0 else f / denom
                  end
              val w' = w - dw
            in
              if Real.abs dw <= 1.0e~15 * Real.max (1.0, Real.abs w') then w'
              else halley (k + 1, w')
            end
      in
        if d < 1.0e~15 then lambertBranchSeries (Math.sqrt (Real.max (0.0, 2.0 * FloatConst.e * d)))
        else halley (0, w0)
      end

  fun lambertWm1 (x : real) : real =
    if Real.isNan x orelse x < ~invE orelse x > 0.0 then nan
    else if Real.== (x, 0.0) then Real.negInf
    else if Real.== (x, ~invE) then ~1.0
    else
      let
        val d = x + invE
        val w0 =
          if d < 0.05 then
            lambertBranchSeries (~(Math.sqrt (Real.max (0.0, 2.0 * FloatConst.e * d))))
          else
            let
              val l1 = Math.ln (~x)
              val l2 = Math.ln (~l1)
            in
              l1 - l2 + l2 / l1 + l2 * (l2 - 2.0) / (2.0 * l1 * l1)
            end
        val lnNegX = Math.ln (~x)
        fun halley (k, w) =
          if k >= 30 then w
          else if w < ~2.0 then
            (* Log-domain Halley on w + ln(-w) - ln(-x) = 0, handles subnormal x down to -1e-320 *)
            let
              val f = w + Math.ln (~w) - lnNegX
              val fp = 1.0 + 1.0 / w
              val fpp = ~1.0 / (w * w)
              val u = f / fp
              val dw = u / (1.0 - 0.5 * u * (fpp / fp))
              val w' = w - dw
            in
              if Real.abs dw <= 1.0e~15 * Real.abs w' then w'
              else halley (k + 1, w')
            end
          else
            let
              val ew = Math.exp w
              val f = w * ew - x
              val wp1 = w + 1.0
              val denom = ew * wp1 - (w + 2.0) * f / (2.0 * wp1)
              val dw = if Real.== (denom, 0.0) then 0.0 else f / denom
              val w' = w - dw
            in
              if Real.abs dw <= 1.0e~15 * Real.max (1.0, Real.abs w') then w'
              else halley (k + 1, w')
            end
      in
        if d < 1.0e~15 then lambertBranchSeries (~(Math.sqrt (Real.max (0.0, 2.0 * FloatConst.e * d))))
        else halley (0, w0)
      end

  fun cBranchSeries (p : Complex.t) : Complex.t =
    let
      fun horner (c : real, acc : Complex.t) = Complex.add ({re = c, im = 0.0}, Complex.mul (p, acc))
    in
      horner (~1.0,
        horner (1.0,
          horner (~(1.0 / 3.0),
            horner (11.0 / 72.0,
              horner (~(43.0 / 540.0), {re = 769.0 / 17280.0, im = 0.0})))))
    end

  fun lambertWComplex (k : int, z as {re = x, im = y} : Complex.t) : Complex.t =
    if Complex.isNan z then {re = nan, im = nan}
    else if Real.== (x, 0.0) andalso Real.== (y, 0.0) then
      if k = 0 then Complex.zero else {re = Real.negInf, im = 0.0}
    else if not (Complex.isFinite z) then
      if Real.isNan x orelse Real.isNan y then {re = nan, im = nan}
      else {re = Real.posInf, im = 0.0}
    else if Real.== (y, 0.0) andalso k = 0 andalso x >= ~invE then
      {re = lambertW0 x, im = 0.0}
    else if Real.== (y, 0.0) andalso k = ~1 andalso x >= ~invE andalso x < 0.0 then
      {re = lambertWm1 x, im = 0.0}
    else
      let
        val diffBp = {re = x + invE, im = y}
        val distBp = Complex.abs diffBp
        val nearBp = distBp < 0.15
        val w0 =
          if nearBp andalso (k = 0 orelse (k = ~1 andalso y >= 0.0) orelse (k = 1 andalso y < 0.0)) then
            let
              val p = Complex.sqrt (Complex.scale (2.0 * FloatConst.e, diffBp))
              val pSigned = if k = 0 then p else Complex.neg p
            in
              cBranchSeries pSigned
            end
          else if k = 0 andalso Complex.abs z < 0.15 then
            let
              val num = Complex.mul (z, Complex.add ({re = 60.0, im = 0.0},
                Complex.mul (z, Complex.add ({re = 114.0, im = 0.0}, Complex.scale (17.0, z)))))
              val den = Complex.add ({re = 60.0, im = 0.0},
                Complex.mul (z, Complex.add ({re = 174.0, im = 0.0}, Complex.scale (101.0, z))))
            in
              Complex.divide (num, den)
            end
          else if k = 0 andalso Complex.abs (Complex.sub (z, Complex.one)) < 0.5 then
            Complex.add ({re = 0.5671432904097838, im = 0.0},
              Complex.scale (0.36787944117144233, Complex.sub (z, Complex.one)))
          else
            let
              val lnz = Complex.ln z
              val l1 = {re = #re lnz, im = #im lnz + twoPi * Real.fromInt k}
              val l2 = Complex.ln l1
            in
              Complex.add (Complex.sub (l1, l2), Complex.divide (l2, l1))
            end
        fun halley (it, w) =
          if it >= 50 then w
          else
            let
              val wp1 = Complex.add (w, Complex.one)
              val wp2 = Complex.add (w, {re = 2.0, im = 0.0})
              val dw =
                if #re w > 100.0 then
                  let
                    val r = Complex.sub (w, Complex.mul (z, Complex.exp (Complex.neg w)))
                    val den = Complex.sub (wp1, Complex.divide (Complex.mul (wp2, r), Complex.scale (2.0, wp1)))
                  in
                    Complex.divide (r, den)
                  end
                else
                  let
                    val ew = Complex.exp w
                    val f = Complex.sub (Complex.mul (w, ew), z)
                    val den = Complex.sub (Complex.mul (ew, wp1),
                                Complex.divide (Complex.mul (wp2, f), Complex.scale (2.0, wp1)))
                  in
                    if Complex.abs den < 1.0e~300 then Complex.zero
                    else Complex.divide (f, den)
                  end
              val w' = Complex.sub (w, dw)
            in
              if Complex.abs dw <= 1.0e~15 * Real.max (1.0, Complex.abs w') then w'
              else halley (it + 1, w')
            end
      in
        halley (0, w0)
      end

  (* ---- Section 7: Real & Complex Bessel, Hankel, Spherical, Zeros, Airy, Kelvin, Struve ---- *)

  fun besselHankelRealJY (fnr : real, x : real) : real * real =
    let
      val mu = 4.0 * fnr * fnr
      val x8 = 8.0 * x
      val shift = Real.rem (0.5 * fnr + 0.25, 2.0) * pi
      val chi = x - shift
      fun loop (k, termP, sumP, sumQ, prevMag) =
        if k > 24 then (sumP, sumQ)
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
      val scale = Math.sqrt (2.0 / (pi * x))
      val cc = Math.cos chi
      val sc = Math.sin chi
    in
      (scale * (pVal * cc - qVal * sc), scale * (pVal * sc + qVal * cc))
    end

  fun besselHankelReal (fnr : real, x : real) : real = #1 (besselHankelRealJY (fnr, x))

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
              let val logv = ax - 0.5 * Math.ln (twoPi * ax) + Math.ln s
              in if logv > 709.78 then Real.posInf else Math.exp logv end
            else
              (Math.exp ax / Math.sqrt (twoPi * ax)) * s
          end
      end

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
        if Real.abs mu > 1.0e~7 then (mu * pi) / Math.sin (mu * pi)
        else
          let val s = mu * pi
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
      val kMuE = Math.sqrt (pi / (2.0 * x)) / sFinal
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
      val logIe = Math.ln sI - 0.5 * Math.ln (twoPi * x)
      val logKe = 0.5 * Math.ln (pi / (2.0 * x)) + Math.ln sK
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
      val logIe = nu * etaMinusZ - 0.5 * Math.ln (twoPi * nu * sq) + Math.ln sI
      val logKe = ~(nu * etaMinusZ) + 0.5 * Math.ln (pi / (2.0 * nu * sq)) + Math.ln sK
    in
      (logIe, logKe)
    end

  fun besselIKPosLog (nu : real, x : real) : real * real =
    if x >= 60.0 andalso 4.0 * x >= nu * nu then
      hankelIKLog (nu, x)
    else if nu >= 100.0 then
      debyeIKLog (nu, x)
    else if x <= 2.0 then
      let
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
                kUp (m + 1, kcur * 1.0e~100, kp1 * 1.0e~100, logSc + 100.0 * FloatConst.ln10)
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
                kUp (m + 1, kcur * 1.0e~100, kp1 * 1.0e~100, logSc + 100.0 * FloatConst.ln10)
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
                iDown (m - 1, im1 * 1.0e~100, icur * 1.0e~100, logSc + 100.0 * FloatConst.ln10)
              else
                iDown (m - 1, im1, icur, logSc)
            end
        val (iMu, iMu1, logScaleI) = iDown (nInt, 1.0, rNu, 0.0)
        val iMuE = 1.0 / (x * (kMu1E + (iMu1 / iMu) * kMuE))
        val logIe = Math.ln iMuE - Math.ln iMu - logScaleI
      in
        (logIe, logKe)
      end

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
        val s = sinPi mu
      in
        if Real.== (s, 0.0) then iPart
        else iPart + (2.0 / pi) * s * safeExp (logKe - x)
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
        val s = sinPi mu
      in
        if Real.== (s, 0.0) then iPart
        else iPart + (2.0 / pi) * s * safeExp (logKe - 2.0 * x)
      end

  (* ---- Complex Bessel IK right-half-plane engine (Amos/Temme/Steed/Hankel) ---- *)

  fun cTemmeKSmall (mu : real, w : Complex.t) : Complex.t * Complex.t =
    let
      val w2 = Complex.scale (0.5, w)
      val w22 = Complex.mul (w2, w2)
      val b = Complex.sub ({re = lnTwo, im = 0.0}, Complex.ln w)
      val d = Complex.scale (mu, b)
      val (gam1, gam2, g1p, g1m) = temmeGammaPair mu
      val ed = Complex.exp d
      val emd = Complex.exp (Complex.neg d)
      val ch = Complex.scale (0.5, Complex.add (ed, emd))
      val shMu =
        if Real.abs mu > 1.0e~7 then
          Complex.scale (0.5 / mu, Complex.sub (ed, emd))
        else
          let val d2 = Complex.mul (d, d)
          in
            Complex.mul (b, Complex.add (Complex.one,
              Complex.mul (d2, Complex.add ({re = 1.0 / 6.0, im = 0.0}, Complex.scale (1.0 / 120.0, d2)))))
          end
      val fact =
        if Real.abs mu > 1.0e~7 then (mu * pi) / Math.sin (mu * pi)
        else
          let val s = mu * pi
          in 1.0 + s * s / 6.0 + 7.0 * s * s * s * s / 360.0 end
      val f0 = Complex.scale (fact, Complex.add (Complex.scale (gam1, ch), Complex.scale (gam2, shMu)))
      val p0 = Complex.scale (0.5 / g1p, ed)
      val q0 = Complex.scale (0.5 / g1m, emd)
      fun loop (k, f, p, q, c, sumK, sum1) =
        if k > 80 then (sumK, Complex.divide (Complex.scale (2.0, sum1), w))
        else
          let
            val fk = Real.fromInt k
            val f' = Complex.scale (1.0 / (fk * fk - mu * mu),
                       Complex.add (Complex.scale (fk, f), Complex.add (p, q)))
            val c' = Complex.scale (1.0 / fk, Complex.mul (c, w22))
            val p' = Complex.scale (1.0 / (fk - mu), p)
            val q' = Complex.scale (1.0 / (fk + mu), q)
            val termK = Complex.mul (c', f')
            val sumK' = Complex.add (sumK, termK)
            val sum1' = Complex.add (sum1, Complex.mul (c', Complex.sub (p', Complex.scale (fk, f'))))
          in
            if Complex.abs termK <= 1.0e~16 * Complex.abs sumK' then
              (sumK', Complex.divide (Complex.scale (2.0, sum1'), w))
            else
              loop (k + 1, f', p', q', c', sumK', sum1')
          end
    in
      loop (1, f0, p0, q0, Complex.one, f0, p0)
    end

  fun cSteedKLarge (mu : real, w : Complex.t) : Complex.t * Complex.t =
    let
      val tiny = 1.0e~300
      fun safeC z = if Complex.abs z < tiny then {re = tiny, im = 0.0} else z
      val a1 = 0.25 - mu * mu
      val b0 = Complex.scale (2.0, Complex.add (Complex.one, w))
      val d0 = Complex.divide (Complex.one, b0)
      fun loop (i, a, b, c, d, delh, h, q1, q2, qc, s) =
        if i > 1000 then (h, s)
        else
          let
            val a' = a - Real.fromInt (2 * (i - 1))
            val c' = Complex.scale (~a' / Real.fromInt i, c)
            val qnew = Complex.scale (1.0 / a', Complex.sub (q1, Complex.mul (b, q2)))
            val qc' = Complex.add (qc, Complex.mul (c', qnew))
            val b' = {re = #re b + 2.0, im = #im b}
            val denom = safeC (Complex.add (b', Complex.scale (a', d)))
            val d' = Complex.divide (Complex.one, denom)
            val delh' = Complex.mul (Complex.sub (Complex.mul (b', d'), Complex.one), delh)
            val h' = Complex.add (h, delh')
            val dels = Complex.mul (qc', delh')
            val s' = Complex.add (s, dels)
          in
            if Complex.abs dels <= 1.0e~16 * Complex.abs s' then (h', s')
            else loop (i + 1, a', b', c', d', delh', h', q2, qnew, qc', s')
          end
      val (hRaw, sFinal) =
        if Real.== (a1, 0.0) then (Complex.zero, Complex.one)
        else
          loop (2, ~a1, b0, {re = a1, im = 0.0}, d0, d0, d0, Complex.zero, Complex.one,
                {re = a1, im = 0.0}, Complex.add (Complex.one, Complex.scale (a1, d0)))
      val h = Complex.scale (a1, hRaw)
      val kMuE = Complex.divide (Complex.sqrt (Complex.divide ({re = pi, im = 0.0}, Complex.scale (2.0, w))), sFinal)
      val factor = Complex.sub (Complex.add (w, {re = mu + 0.5, im = 0.0}), h)
      val kMu1E = Complex.divide (Complex.mul (kMuE, factor), w)
    in
      (kMuE, kMu1E)
    end

  fun cCf1BesselI (nu : real, w : Complex.t) : Complex.t =
    let
      val tiny = 1.0e~300
      fun safeC z = if Complex.abs z < tiny then {re = tiny, im = 0.0} else z
      val maxIt = Int.max (10000, Real.ceil (2.0 * Complex.abs w) + 500)
      val invW = Complex.divide (Complex.one, w)
      fun loop (k, c, d, f) =
        if k > maxIt then f
        else
          let
            val bk = Complex.scale (2.0 * (nu + Real.fromInt k), invW)
            val d' = Complex.divide (Complex.one, safeC (Complex.add (bk, d)))
            val c' = Complex.add (bk, Complex.divide (Complex.one, safeC c))
            val delta = Complex.mul (c', d')
            val f' = Complex.mul (f, delta)
          in
            if k > 1 andalso Complex.abs (Complex.sub (delta, Complex.one)) <= 1.0e~16 then f'
            else loop (k + 1, c', d', f')
          end
      val init = {re = tiny, im = 0.0}
    in
      loop (1, init, Complex.zero, init)
    end

  fun scaleComplexByExp (logSc : real, z : Complex.t) : Complex.t =
    if Real.== (logSc, 0.0) then z
    else if logSc > 700.0 then
      let
        val half = 0.5 * logSc
        val s = safeExp half
      in
        Complex.scale (s, Complex.scale (s, z))
      end
    else if logSc < ~700.0 then
      let
        val half = 0.5 * logSc
        val s = safeExp half
      in
        Complex.scale (s, Complex.scale (s, z))
      end
    else
      Complex.scale (Math.exp logSc, z)

  (* Returns (exp(-w)*I_nu(w), exp(w)*K_nu(w)) for nu >= 0, Re(w) >= 0, w <> 0. *)
  fun cBesselIKRight (nu : real, w : Complex.t) : Complex.t * Complex.t =
    let
      val aw = Complex.abs w
    in
      if aw >= 45.0 andalso 4.0 * aw >= nu * nu + 160.0 then
        let
          val mu4 = 4.0 * nu * nu
          val w8 = Complex.scale (8.0, w)
          fun loop (k, term, sgn, sK, sI) =
            if k > 60 then (sI, sK)
            else
              let
                val odd = Real.fromInt (2 * k - 1)
                val term' = Complex.divide (Complex.scale (mu4 - odd * odd, term), Complex.scale (Real.fromInt k, w8))
                val sgn' = ~sgn
                val sK' = Complex.add (sK, term')
                val sI' = Complex.add (sI, Complex.scale (sgn', term'))
              in
                if Complex.abs term' <= 1.0e~16 * Real.min (Complex.abs sK', Complex.abs sI') then (sI', sK')
                else loop (k + 1, term', sgn', sK', sI')
              end
          val (sI, sK) = loop (1, Complex.one, 1.0, Complex.one, Complex.one)
          val ke = Complex.mul (Complex.sqrt (Complex.divide ({re = pi, im = 0.0}, Complex.scale (2.0, w))), sK)
          val phaseSgn = if Real.signBit (#im w) then ~1.0 else 1.0
          val ePhase = cExpIPi (phaseSgn * (nu + 0.5))
          val eM2w = if #re w < 350.0 then Complex.exp (Complex.scale (~2.0, w)) else Complex.zero
          val ieNum = Complex.add (sI, Complex.mul (Complex.mul (ePhase, eM2w), sK))
          val ie = Complex.divide (ieNum, Complex.sqrt (Complex.scale (twoPi, w)))
        in
          (ie, ke)
        end
      else if aw <= 2.0 then
        let
          val w22 = Complex.scale (0.25, Complex.mul (w, w))
          fun iSeries (k, term, sum) =
            if k > 100 then sum
            else
              let
                val fk = Real.fromInt k
                val term' = Complex.scale (1.0 / (fk * (nu + fk)), Complex.mul (term, w22))
                val sum' = Complex.add (sum, term')
              in
                if Complex.abs term' <= 1.0e~16 * Complex.abs sum' then sum'
                else iSeries (k + 1, term', sum')
              end
          val sumI = iSeries (1, Complex.one, Complex.one)
          val logPrefI = Complex.sub (Complex.scale (nu, Complex.ln (Complex.scale (0.5, w))),
                           Complex.add ({re = lgammaPos (nu + 1.0), im = 0.0}, w))
          val ie = Complex.mul (Complex.exp logPrefI, sumI)
          val nInt = Real.round nu
          val mu = nu - Real.fromInt nInt
          val (kMu, kMu1) = cTemmeKSmall (mu, w)
          val ew = Complex.exp w
          val invW = Complex.divide (Complex.one, w)
          fun kUp (m, km1, kcur, logSc) =
            if m >= nInt then scaleComplexByExp (logSc, km1)
            else
              let
                val kp1 = Complex.add (Complex.mul (Complex.scale (2.0 * (mu + Real.fromInt (m + 1)), invW), kcur), km1)
              in
                if Complex.abs kp1 > 1.0e100 then
                  kUp (m + 1, Complex.scale (1.0e~100, kcur), Complex.scale (1.0e~100, kp1),
                       logSc + 100.0 * FloatConst.ln10)
                else
                  kUp (m + 1, kcur, kp1, logSc)
              end
          val ke = kUp (0, Complex.mul (kMu, ew), Complex.mul (kMu1, ew), 0.0)
        in
          (ie, ke)
        end
      else
        let
          val nInt = Real.round nu
          val mu = nu - Real.fromInt nInt
          val (kMuE, kMu1E) = cSteedKLarge (mu, w)
          val invW = Complex.divide (Complex.one, w)
          fun kUp (m, km1, kcur, logSc) =
            if m >= nInt then scaleComplexByExp (logSc, km1)
            else
              let
                val kp1 = Complex.add (Complex.mul (Complex.scale (2.0 * (mu + Real.fromInt (m + 1)), invW), kcur), km1)
              in
                if Complex.abs kp1 > 1.0e100 then
                  kUp (m + 1, Complex.scale (1.0e~100, kcur), Complex.scale (1.0e~100, kp1),
                       logSc + 100.0 * FloatConst.ln10)
                else
                  kUp (m + 1, kcur, kp1, logSc)
              end
          val ke = kUp (0, kMuE, kMu1E, 0.0)
          val rNu = cCf1BesselI (nu, w)
          fun iDown (m, icur, ip1, logSc) =
            if m <= 0 then (icur, ip1, logSc)
            else
              let
                val im1 = Complex.add (Complex.mul (Complex.scale (2.0 * (mu + Real.fromInt m), invW), icur), ip1)
              in
                if Complex.abs im1 > 1.0e100 then
                  iDown (m - 1, Complex.scale (1.0e~100, im1), Complex.scale (1.0e~100, icur),
                         logSc - 100.0 * FloatConst.ln10)
                else
                  iDown (m - 1, im1, icur, logSc)
              end
          val (iMu, iMu1, logScI) = iDown (nInt, Complex.one, rNu, 0.0)
          val denom = Complex.mul (w, Complex.add (Complex.mul (iMu, kMu1E), Complex.mul (iMu1, kMuE)))
          val ieBase = Complex.divide (Complex.one, denom)
          val ie = scaleComplexByExp (logScI, ieBase)
        in
          (ie, ke)
        end
    end

  (* Returns (exp(-|Re z|)*I_nu(z), exp(z)*K_nu(z)) for nu >= 0, z <> 0. *)
  fun cBesselIKPosNu (nu : real, z as {re = x, im = y} : Complex.t) : Complex.t * Complex.t =
    if x >= 0.0 then
      let
        val (ieW, keW) = cBesselIKRight (nu, z)
        val ie = Complex.mul (ieW, {re = Math.cos y, im = Math.sin y})
      in
        (ie, keW)
      end
    else
      let
        val w = Complex.neg z
        val s = if Real.signBit y then ~1.0 else 1.0
        val (ieW, keW) = cBesselIKRight (nu, w)
        val rotP = cExpIPi (s * nu)
        val rotM = cExpIPi (~s * nu)
        val eIWy = {re = Math.cos (#im w), im = Math.sin (#im w)}
        val ie = Complex.mul (rotP, Complex.mul (eIWy, ieW))
        val eM2w = if #re w < 350.0 then Complex.exp (Complex.scale (~2.0, w)) else Complex.zero
        val ke = Complex.sub (Complex.mul (Complex.mul (eM2w, rotM), keW),
                              Complex.mul ({re = 0.0, im = s * pi}, ieW))
      in
        (ie, ke)
      end

  (* Returns (exp(-|Re z|)*I_nu(z), exp(z)*K_nu(z)) for any real nu, z <> 0. *)
  fun cBesselIKAny (nu : real, z as {re = x, im = y} : Complex.t) : Complex.t * Complex.t =
    if nu >= 0.0 then cBesselIKPosNu (nu, z)
    else
      let
        val mu = ~nu
        val (iePos, kePos) = cBesselIKPosNu (mu, z)
        val sp = sinPi mu
      in
        if Real.== (sp, 0.0) then (iePos, kePos)
        else
          let
            val fac =
              if x >= 0.0 then
                if x < 350.0 then Complex.exp {re = ~2.0 * x, im = ~y}
                else Complex.zero
              else
                {re = Math.cos (~y), im = Math.sin (~y)}
            val corr = Complex.scale ((2.0 / pi) * sp, Complex.mul (fac, kePos))
          in
            (Complex.add (iePos, corr), kePos)
          end
      end

  (* Returns (exp(-y)*J_nu(z), exp(-y)*Y_nu(z)) in Q1 (x >= 0, y >= 0, z <> 0). *)
  fun cBesselJYQ1 (nu : real, z as {re = x, im = y} : Complex.t) : Complex.t * Complex.t =
    let
      val w = {re = y, im = ~x}
      val (ieW, keW) = cBesselIKAny (nu, w)
      val rotP = cExpIPi (0.5 * nu)
      val rotM = cExpIPi (~0.5 * nu)
      val je = Complex.mul (rotP, ieW)
      val eK = if y < 350.0 then Complex.exp {re = ~2.0 * y, im = x} else Complex.zero
      val ye = Complex.sub (Complex.mul (Complex.i, je),
                            Complex.scale (2.0 / pi, Complex.mul (rotM, Complex.mul (eK, keW))))
    in
      (je, ye)
    end

  (* Returns (exp(-|Im z|)*J_nu(z), exp(-|Im z|)*Y_nu(z)) for any real nu, z <> 0. *)
  fun cBesselJYAny (nu : real, z as {re = x, im = y} : Complex.t) : Complex.t * Complex.t =
    if Real.signBit y then
      let val (je, ye) = cBesselJYAny (nu, Complex.conj z)
      in (Complex.conj je, Complex.conj ye) end
    else if x >= 0.0 then
      cBesselJYQ1 (nu, z)
    else
      let
        val (juC, yuC) = cBesselJYQ1 (nu, {re = ~x, im = y})
        val ju = Complex.conj juC
        val yu = Complex.conj yuC
        val rotP = cExpIPi nu
        val rotM = cExpIPi (~nu)
        val cpi = cosPi nu
        val je = Complex.mul (rotP, ju)
        val ye = Complex.add (Complex.mul (rotM, yu),
                              Complex.mul ({re = 0.0, im = 2.0 * cpi}, ju))
      in
        (je, ye)
      end

  fun cBesselH1H2e (nu : real, z as {re = x, im = y} : Complex.t) : Complex.t * Complex.t =
    let
      val rotM = cExpIPi (~0.5 * nu)
      val rotP = cExpIPi (0.5 * nu)
      val (je, _) = cBesselJYAny (nu, z)
    in
      if not (Real.signBit y) then
        let
          val w1 = {re = y, im = ~x}
          val (_, ke1) = cBesselIKAny (nu, w1)
          val h1e = Complex.mul ({re = 0.0, im = ~2.0 / pi}, Complex.mul (rotM, ke1))
          val eIx = {re = Math.cos x, im = Math.sin x}
          val e2iz = if y < 350.0 then Complex.exp {re = ~2.0 * y, im = 2.0 * x} else Complex.zero
          val h2e = Complex.sub (Complex.scale (2.0, Complex.mul (eIx, je)), Complex.mul (e2iz, h1e))
        in
          (h1e, h2e)
        end
      else
        let
          val w2 = {re = ~y, im = x}
          val (_, ke2) = cBesselIKAny (nu, w2)
          val h2e = Complex.mul ({re = 0.0, im = 2.0 / pi}, Complex.mul (rotP, ke2))
          val eMix = {re = Math.cos (~x), im = Math.sin (~x)}
          val eM2iz = if ~y < 350.0 then Complex.exp {re = 2.0 * y, im = ~2.0 * x} else Complex.zero
          val h1e = Complex.sub (Complex.scale (2.0, Complex.mul (eMix, je)), Complex.mul (eM2iz, h2e))
        in
          (h1e, h2e)
        end
    end

  fun cBesselIe (nu : real, z : Complex.t) : Complex.t =
    if Real.isNan nu orelse not (Real.isFinite nu) orelse Complex.isNan z then {re = nan, im = nan}
    else if not (Complex.isFinite z) then {re = nan, im = nan}
    else if Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0) then
      if Real.== (nu, 0.0) then Complex.one
      else if nu > 0.0 orelse isIntReal nu then Complex.zero
      else {re = Real.posInf, im = 0.0}
    else #1 (cBesselIKAny (nu, z))

  fun cBesselKe (nu : real, z : Complex.t) : Complex.t =
    if Real.isNan nu orelse not (Real.isFinite nu) orelse Complex.isNan z then {re = nan, im = nan}
    else if not (Complex.isFinite z) then {re = nan, im = nan}
    else if Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0) then {re = Real.posInf, im = 0.0}
    else #2 (cBesselIKAny (nu, z))

  fun cBesselI (nu : real, z : Complex.t) : Complex.t =
    let val ie = cBesselIe (nu, z)
    in
      if Complex.isNan ie orelse not (Complex.isFinite z) then ie
      else scaleComplexByExp (Real.abs (#re z), ie)
    end

  fun cBesselK (nu : real, z : Complex.t) : Complex.t =
    let val ke = cBesselKe (nu, z)
    in
      if Complex.isNan ke orelse not (Complex.isFinite z) then ke
      else
        let
          val emz = {re = Math.cos (~(#im z)), im = Math.sin (~(#im z))}
        in
          scaleComplexByExp (~(#re z), Complex.mul (emz, ke))
        end
    end

  fun cBesselJe (nu : real, z : Complex.t) : Complex.t =
    if Real.isNan nu orelse not (Real.isFinite nu) orelse Complex.isNan z then {re = nan, im = nan}
    else if not (Complex.isFinite z) then {re = nan, im = nan}
    else if Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0) then
      if Real.== (nu, 0.0) then Complex.one
      else if nu > 0.0 orelse isIntReal nu then Complex.zero
      else {re = Real.posInf, im = 0.0}
    else #1 (cBesselJYAny (nu, z))

  fun cBesselYe (nu : real, z : Complex.t) : Complex.t =
    if Real.isNan nu orelse not (Real.isFinite nu) orelse Complex.isNan z then {re = nan, im = nan}
    else if not (Complex.isFinite z) then {re = nan, im = nan}
    else if Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0) then {re = Real.negInf, im = 0.0}
    else #2 (cBesselJYAny (nu, z))

  fun cBesselJ (nu : real, z : Complex.t) : Complex.t =
    let val je = cBesselJe (nu, z)
    in
      if Complex.isNan je orelse not (Complex.isFinite z) then je
      else scaleComplexByExp (Real.abs (#im z), je)
    end

  fun cBesselY (nu : real, z : Complex.t) : Complex.t =
    let val ye = cBesselYe (nu, z)
    in
      if Complex.isNan ye orelse not (Complex.isFinite z) then ye
      else scaleComplexByExp (Real.abs (#im z), ye)
    end

  fun hankelH1e (nu : real, z : Complex.t) : Complex.t =
    if Real.isNan nu orelse not (Real.isFinite nu) orelse Complex.isNan z then {re = nan, im = nan}
    else if not (Complex.isFinite z) then {re = nan, im = nan}
    else if Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0) then {re = nan, im = Real.negInf}
    else #1 (cBesselH1H2e (nu, z))

  fun hankelH2e (nu : real, z : Complex.t) : Complex.t =
    if Real.isNan nu orelse not (Real.isFinite nu) orelse Complex.isNan z then {re = nan, im = nan}
    else if not (Complex.isFinite z) then {re = nan, im = nan}
    else if Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0) then {re = nan, im = Real.posInf}
    else #2 (cBesselH1H2e (nu, z))

  fun hankelH1 (nu : real, z as {re = x, im = y} : Complex.t) : Complex.t =
    let val h1e = hankelH1e (nu, z)
    in
      if Complex.isNan h1e orelse not (Complex.isFinite z) then h1e
      else scaleComplexByExp (~y, Complex.mul ({re = Math.cos x, im = Math.sin x}, h1e))
    end

  fun hankelH2 (nu : real, z as {re = x, im = y} : Complex.t) : Complex.t =
    let val h2e = hankelH2e (nu, z)
    in
      if Complex.isNan h2e orelse not (Complex.isFinite z) then h2e
      else scaleComplexByExp (y, Complex.mul ({re = Math.cos (~x), im = Math.sin (~x)}, h2e))
    end

  (* ---- Real arbitrary-order Bessel J_nu, Y_nu, Y_0, Y_1, Y_n ---- *)

  fun besselJYPos (nu : real, x : real) : real * real =
    if x >= 60.0 andalso 8.0 * x > 4.0 * nu * nu + 280.0 then
      besselHankelRealJY (nu, x)
    else
      let
        val (ieW, keW) = cBesselIKRight (nu, {re = 0.0, im = ~x})
        val eMix = {re = Math.cos (~x), im = Math.sin (~x)}
        val ePix = {re = Math.cos x, im = Math.sin x}
        val jVal =
          if x <= 2.0 then
            let
              val mx22 = ~0.25 * x * x
              fun jSeries (k, term, sum) =
                if k > 80 then sum
                else
                  let
                    val fk = Real.fromInt k
                    val term' = term * mx22 / (fk * (nu + fk))
                    val sum' = sum + term'
                  in
                    if Real.abs term' <= 1.0e~16 * Real.abs sum' then sum'
                    else jSeries (k + 1, term', sum')
                  end
              val s = jSeries (1, 1.0, 1.0)
              val logPref = nu * (Math.ln x - lnTwo) - lgammaPos (nu + 1.0)
            in
              safeExp logPref * s
            end
          else
            #re (Complex.mul (cExpIPi (0.5 * nu), Complex.mul (eMix, ieW)))
        val yVal =
          (~2.0 / pi) * (#re (Complex.mul (cExpIPi (~0.5 * nu), Complex.mul (ePix, keW))))
      in
        (jVal, yVal)
      end

  fun besselJ (nu : real, x : real) : real =
    if Real.isNan nu orelse Real.isNan x orelse not (Real.isFinite nu) then nan
    else if not (Real.isFinite x) then 0.0
    else if Real.== (x, 0.0) then
      if Real.== (nu, 0.0) then 1.0
      else if nu > 0.0 orelse isIntReal nu then 0.0
      else nan
    else if x < 0.0 then
      if not (isIntReal nu) then nan
      else evenIntSign (Real.realRound nu) * besselJ (nu, ~x)
    else if nu >= 0.0 then
      if isIntReal nu andalso nu <= 1.0e7 then
        besselJn (Real.round nu, x)
      else
        #1 (besselJYPos (nu, x))
    else if isIntReal nu then
      evenIntSign (Real.realRound (~nu)) * besselJ (~nu, x)
    else
      let
        val mu = ~nu
        val (jm, ym) = besselJYPos (mu, x)
      in
        cosPi mu * jm - sinPi mu * ym
      end

  fun besselY (nu : real, x : real) : real =
    if Real.isNan nu orelse Real.isNan x orelse not (Real.isFinite nu) orelse x < 0.0 then nan
    else if not (Real.isFinite x) then 0.0
    else if Real.== (x, 0.0) then
      if nu >= 0.0 orelse isIntReal nu then Real.negInf
      else
        let val c = cosPi nu
        in if Real.== (c, 0.0) then 0.0 else if c > 0.0 then Real.negInf else Real.posInf end
    else if nu >= 0.0 then
      #2 (besselJYPos (nu, x))
    else if isIntReal nu then
      evenIntSign (Real.realRound (~nu)) * (#2 (besselJYPos (~nu, x)))
    else
      let
        val mu = ~nu
        val (jm, ym) = besselJYPos (mu, x)
      in
        sinPi mu * jm + cosPi mu * ym
      end

  fun besselY0 x = besselY (0.0, x)
  fun besselY1 x = besselY (1.0, x)
  fun besselYn (n, x) = besselY (Real.fromInt n, x)
  fun besselJe (nu, x) = besselJ (nu, x)
  fun besselYe (nu, x) = besselY (nu, x)

  (* ---- Spherical Bessel j_n, y_n, i_n, k_n ---- *)

  fun sphBesselJ (n : int, x : real) : real =
    if n < 0 orelse Real.isNan x then nan
    else if not (Real.isFinite x) then 0.0
    else if Real.== (x, 0.0) then
      if n = 0 then 1.0 else 0.0
    else if x < 0.0 then
      (if (n mod 2) = 0 then 1.0 else ~1.0) * sphBesselJ (n, ~x)
    else if n = 0 then
      sinc x
    else if x * x < 0.04 * Real.fromInt (2 * n + 3) then
      let
        val fnr = Real.fromInt n
        val mx2 = ~0.5 * x * x
        fun loop (k, term, sum) =
          if k > 60 then sum
          else
            let
              val fk = Real.fromInt k
              val term' = term * mx2 / (fk * Real.fromInt (2 * n + 2 * k + 1))
              val sum' = sum + term'
            in
              if Real.abs term' <= 1.0e~16 * Real.abs sum' then sum'
              else loop (k + 1, term', sum')
            end
        val s = loop (1, 1.0, 1.0)
        (* x^n / (2n+1)!! = sqrt(pi/2) * (x/2)^n / Gamma(n + 3/2) * (1/sqrt(2)) ...
           exact: (2n+1)!! = 2^(n+1) * Gamma(n + 3/2) / sqrt(pi) *)
        val logPref = fnr * Math.ln x + 0.5 * Math.ln pi - (fnr + 1.0) * lnTwo - lgammaPos (fnr + 1.5)
      in
        safeExp logPref * s
      end
    else
      Math.sqrt (halfPi / x) * besselJ (Real.fromInt n + 0.5, x)

  fun sphBesselY (n : int, x : real) : real =
    if n < 0 orelse Real.isNan x then nan
    else if not (Real.isFinite x) then 0.0
    else if Real.== (x, 0.0) then Real.negInf
    else if x < 0.0 then
      (if (n mod 2) = 0 then ~1.0 else 1.0) * sphBesselY (n, ~x)
    else if n = 0 then
      ~(Math.cos x) / x
    else if n = 1 then
      ~(Math.cos x) / (x * x) - Math.sin x / x
    else
      Math.sqrt (halfPi / x) * besselY (Real.fromInt n + 0.5, x)

  fun sphBesselI (n : int, x : real) : real =
    if n < 0 orelse Real.isNan x then nan
    else if not (Real.isFinite x) then
      if x > 0.0 then Real.posInf
      else if (n mod 2) = 0 then Real.posInf else Real.negInf
    else if Real.== (x, 0.0) then
      if n = 0 then 1.0 else 0.0
    else if x < 0.0 then
      (if (n mod 2) = 0 then 1.0 else ~1.0) * sphBesselI (n, ~x)
    else if n = 0 then
      if x < 1.0e~4 then
        let val x2 = x * x
        in 1.0 + x2 * (1.0 / 6.0 + x2 * (1.0 / 120.0 + x2 / 5040.0)) end
      else if x > 700.0 then
        safeExp (x - lnTwo - Math.ln x)
      else Math.sinh x / x
    else
      let val (logIe, _) = besselIKPosLog (Real.fromInt n + 0.5, x)
      in safeExp (0.5 * Math.ln (halfPi / x) + logIe + x) end

  fun sphBesselK (n : int, x : real) : real =
    if n < 0 orelse Real.isNan x orelse x < 0.0 then nan
    else if Real.== (x, 0.0) then Real.posInf
    else if not (Real.isFinite x) then 0.0
    else
      let val (_, logKe) = besselIKPosLog (Real.fromInt n + 0.5, x)
      in safeExp (0.5 * Math.ln (halfPi / x) + logKe - x) end

  (* ---- Bessel zeros j_{nu, k} and y_{nu, k} via McMahon/Olver + Halley ---- *)

  fun besselZeroPolish (isY : bool, nu : real, xInit : real) : real =
    let
      fun evalPair x =
        if isY then (besselY (nu, x), besselY (nu + 1.0, x))
        else (besselJ (nu, x), besselJ (nu + 1.0, x))
      fun loop (it, x) =
        if it >= 30 then x
        else
          let
            val (f, fp1) = evalPair x
            val df = (nu / x) * f - fp1
            val d2f = ~(df / x) - (1.0 - (nu * nu) / (x * x)) * f
          in
            if Real.abs df < 1.0e~300 then x
            else
              let
                val u = f / df
                val den = 1.0 - 0.5 * u * (d2f / df)
                val rawStep = if Real.abs den > 0.25 then u / den else u
                val step = Real.max (~1.2, Real.min (1.2, rawStep))
                val x' = Real.max (1.0e~12, x - step)
              in
                if Real.abs step <= 1.0e~15 * Real.max (1.0, x') then x'
                else loop (it + 1, x')
              end
          end
    in
      loop (0, xInit)
    end

  fun besselZeroGuess (isY : bool, nu : real, k : int) : real =
    let
      val fk = Real.fromInt k
      val beta =
        if isY then (fk + 0.5 * nu - 0.75) * pi
        else (fk + 0.5 * nu - 0.25) * pi
    in
      if nu > 4.0 * fk then
        let
          val aMag =
            if isY then
              if k = 1 then 1.1737132227091279
              else Math.pow (0.375 * pi * Real.fromInt (4 * k - 3), 2.0 / 3.0)
            else
              if k = 1 then 2.3381074104597670
              else Math.pow (0.375 * pi * Real.fromInt (4 * k - 1), 2.0 / 3.0)
          val n13 = cbrt nu
          val t = aMag * cbrt 0.5
        in
          nu + t * n13 + 0.3 * t * t / n13
        end
      else if beta <= 0.5 then
        (* Small beta when -1 < nu < -0.5 for Y_nu or nu near -1 for J_nu *)
        if isY then 0.5 * pi * (0.5 + nu + 1.0)
        else Math.sqrt (Real.max (1.0e~4, 4.0 * (nu + 1.0) * (nu + 2.0) / (nu + 3.0)))
      else
        let
          val mu = 4.0 * nu * nu
          val b8 = 8.0 * beta
          val inv = 1.0 / b8
          val inv2 = inv * inv
          val m1 = mu - 1.0
          val c1 = m1 * inv
          val c3 = (4.0 * m1 * (7.0 * mu - 31.0) / 3.0) * inv * inv2
          val c5 = (32.0 * m1 * ((83.0 * mu - 982.0) * mu + 3779.0) / 15.0) * inv * inv2 * inv2
          val est = beta - c1 - c3 - c5
        in
          if est > 0.2 then est else Real.max (0.2, beta)
        end
    end

  fun besselJZero (nu : real, k : int) : real =
    if Real.isNan nu orelse not (Real.isFinite nu) orelse nu <= ~1.0 orelse k < 1 then nan
    else besselZeroPolish (false, nu, besselZeroGuess (false, nu, k))

  fun besselYZero (nu : real, k : int) : real =
    if Real.isNan nu orelse not (Real.isFinite nu) orelse nu <= ~1.0 orelse k < 1 then nan
    else besselZeroPolish (true, nu, besselZeroGuess (true, nu, k))

  (* ---- Airy functions Ai, Bi, Ai', Bi' (real & complex, scaled & unscaled) ---- *)

  val airyC1 = 0.35502805388781723926
  val airyC2 = 0.258819403792806798405
  val sqrtThree = Math.sqrt 3.0

  fun cAiryMaclaurin (z : Complex.t) : Complex.t * Complex.t * Complex.t * Complex.t =
    let
      val z2 = Complex.mul (z, z)
      val z3 = Complex.mul (z2, z)
      fun loop (k, tf, tg, tdF, tdG, sf, sg, sdF, sdG) =
        if k > 45 then (sf, sg, sdF, sdG)
        else
          let
            val k3 = Real.fromInt (3 * k)
            val tf' = Complex.scale (1.0 / ((k3 - 1.0) * k3), Complex.mul (tf, z3))
            val tg' = Complex.scale (1.0 / (k3 * (k3 + 1.0)), Complex.mul (tg, z3))
            val tdF' = Complex.scale (k3, Complex.divide (tf', z))
            val tdG' = Complex.scale (k3 + 1.0, Complex.divide (tg', z))
            (* Avoid 0/0 when z = 0 *)
            val tdF'' = if Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0) then Complex.zero else tdF'
            val tdG'' = if Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0) then Complex.zero else tdG'
            val sf' = Complex.add (sf, tf')
            val sg' = Complex.add (sg, tg')
            val sdF' = Complex.add (sdF, tdF'')
            val sdG' = Complex.add (sdG, tdG'')
          in
            if Complex.abs tf' <= 1.0e~16 * Complex.abs sf'
               andalso Complex.abs tg' <= 1.0e~16 * Complex.abs sg' then
              (sf', sg', sdF', sdG')
            else
              loop (k + 1, tf', tg', tdF'', tdG'', sf', sg', sdF', sdG')
          end
      val (f, g, df, dg) =
        if Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0) then
          (Complex.one, Complex.zero, Complex.zero, Complex.one)
        else
          loop (1, Complex.one, z, Complex.zero, Complex.one, Complex.one, z, Complex.zero, Complex.one)
      val c1f = Complex.scale (airyC1, f)
      val c2g = Complex.scale (airyC2, g)
      val c1df = Complex.scale (airyC1, df)
      val c2dg = Complex.scale (airyC2, dg)
      val ai = Complex.sub (c1f, c2g)
      val bi = Complex.scale (sqrtThree, Complex.add (c1f, c2g))
      val aip = Complex.sub (c1df, c2dg)
      val bip = Complex.scale (sqrtThree, Complex.add (c1df, c2dg))
    in
      (ai, aip, bi, bip)
    end

  fun cAiryScaledAll (z : Complex.t) : Complex.t * Complex.t * Complex.t * Complex.t =
    if Complex.isNan z orelse not (Complex.isFinite z) then
      let val nn = {re = nan, im = nan} in (nn, nn, nn, nn) end
    else if Complex.abs z <= 1.8 then
      let
        val (ai, aip, bi, bip) = cAiryMaclaurin z
        val sz = Complex.sqrt z
        val zeta = Complex.scale (2.0 / 3.0, Complex.mul (z, sz))
        val eZeta = Complex.exp zeta
        val eBi = Math.exp (~(Real.abs (#re zeta)))
      in
        (Complex.mul (eZeta, ai),
         Complex.mul (eZeta, aip),
         Complex.scale (eBi, bi),
         Complex.scale (eBi, bip))
      end
    else if #re z >= 0.0 then
      let
        val sz = Complex.sqrt z
        val zeta = Complex.scale (2.0 / 3.0, Complex.mul (z, sz))
        val (ie1, ke1) = cBesselIKAny (1.0 / 3.0, zeta)
        val (iem1, _) = cBesselIKAny (~(1.0 / 3.0), zeta)
        val (ie2, ke2) = cBesselIKAny (2.0 / 3.0, zeta)
        val (iem2, _) = cBesselIKAny (~(2.0 / 3.0), zeta)
        val invPiSq3 = 1.0 / (pi * sqrtThree)
        val invSq3 = 1.0 / sqrtThree
        val aie = Complex.scale (invPiSq3, Complex.mul (sz, ke1))
        val aipe = Complex.scale (~invPiSq3, Complex.mul (z, ke2))
        val bie = Complex.scale (invSq3, Complex.mul (sz, Complex.add (iem1, ie1)))
        val bipe = Complex.scale (invSq3, Complex.mul (z, Complex.add (iem2, ie2)))
      in
        (aie, aipe, bie, bipe)
      end
    else
      let
        val w = Complex.neg z
        val sw = Complex.sqrt w
        val eta = Complex.scale (2.0 / 3.0, Complex.mul (w, sw))
        val s = if Real.signBit (#im z) then ~1.0 else 1.0
        val ang = ~s * (#re eta)
        val ep = {re = Math.cos ang, im = Math.sin ang}
        val (jp1, _) = cBesselJYAny (1.0 / 3.0, eta)
        val (jm1, _) = cBesselJYAny (~(1.0 / 3.0), eta)
        val (jp2, _) = cBesselJYAny (2.0 / 3.0, eta)
        val (jm2, _) = cBesselJYAny (~(2.0 / 3.0), eta)
        val aie = Complex.mul (ep, Complex.scale (1.0 / 3.0, Complex.mul (sw, Complex.add (jp1, jm1))))
        val aipe = Complex.mul (ep, Complex.scale (1.0 / 3.0, Complex.mul (w, Complex.sub (jp2, jm2))))
        val bie = Complex.scale (1.0 / sqrtThree, Complex.mul (sw, Complex.sub (jm1, jp1)))
        val bipe = Complex.scale (1.0 / sqrtThree, Complex.mul (w, Complex.add (jp2, jm2)))
      in
        (aie, aipe, bie, bipe)
      end

  fun cAiryAie z = #1 (cAiryScaledAll z)
  fun cAiryAiPrimeE z = #2 (cAiryScaledAll z)
  fun cAiryBie z = #3 (cAiryScaledAll z)
  fun cAiryBiPrimeE z = #4 (cAiryScaledAll z)

  fun cAiryUnscaledAll (z : Complex.t) : Complex.t * Complex.t * Complex.t * Complex.t =
    if Complex.isNan z orelse not (Complex.isFinite z) then
      let val nn = {re = nan, im = nan} in (nn, nn, nn, nn) end
    else if Complex.abs z <= 1.8 then
      cAiryMaclaurin z
    else
      let
        val (aie, aipe, bie, bipe) = cAiryScaledAll z
        val sz = Complex.sqrt z
        val zeta = Complex.scale (2.0 / 3.0, Complex.mul (z, sz))
        val emZetaPhase = {re = Math.cos (~(#im zeta)), im = Math.sin (~(#im zeta))}
        val ai = scaleComplexByExp (~(#re zeta), Complex.mul (emZetaPhase, aie))
        val aip = scaleComplexByExp (~(#re zeta), Complex.mul (emZetaPhase, aipe))
        val bi = scaleComplexByExp (Real.abs (#re zeta), bie)
        val bip = scaleComplexByExp (Real.abs (#re zeta), bipe)
      in
        (ai, aip, bi, bip)
      end

  fun cAiryAi z = #1 (cAiryUnscaledAll z)
  fun cAiryAiPrime z = #2 (cAiryUnscaledAll z)
  fun cAiryBi z = #3 (cAiryUnscaledAll z)
  fun cAiryBiPrime z = #4 (cAiryUnscaledAll z)

  fun airyRealAll (x : real) : real * real * real * real =
    if Real.isNan x then (nan, nan, nan, nan)
    else if not (Real.isFinite x) then
      if x > 0.0 then (0.0, 0.0, Real.posInf, Real.posInf)
      else (0.0, 0.0, 0.0, 0.0)
    else if Real.abs x <= 1.8 then
      let val (ai, aip, bi, bip) = cAiryMaclaurin {re = x, im = 0.0}
      in (#re ai, #re aip, #re bi, #re bip) end
    else if x > 0.0 then
      let
        val sx = Math.sqrt x
        val zeta = (2.0 / 3.0) * x * sx
        val (logIe1, logKe1) = besselIKPosLog (1.0 / 3.0, zeta)
        val (logIe2, logKe2) = besselIKPosLog (2.0 / 3.0, zeta)
        val logPreAi = Math.ln (sx / (pi * sqrtThree))
        val logPreAip = Math.ln (x / (pi * sqrtThree))
        val ai = safeExp (logPreAi + logKe1 - zeta)
        val aip = ~(safeExp (logPreAip + logKe2 - zeta))
        (* Bi = sqrt(x/3)*(I_{-1/3} + I_{1/3}) = sqrt(x/3)*(2*I_{1/3} + (sqrt(3)/pi)*K_{1/3}) *)
        val logBi1 = 0.5 * Math.ln (x / 3.0) + lnTwo + logIe1 + zeta
        val bi = safeExp logBi1 + (sx / pi) * safeExp (logKe1 - zeta)
        val logBip1 = Math.ln (x / sqrtThree) + lnTwo + logIe2 + zeta
        val bip = safeExp logBip1 + (x / pi) * safeExp (logKe2 - zeta)
      in
        (ai, aip, bi, bip)
      end
    else
      let
        val t = ~x
        val st = Math.sqrt t
        val eta = (2.0 / 3.0) * t * st
        val (jp1, yp1) = besselJYPos (1.0 / 3.0, eta)
        val (jp2, yp2) = besselJYPos (2.0 / 3.0, eta)
        (* J_{-1/3} = 0.5*J_{1/3} - (sqrt(3)/2)*Y_{1/3}
           J_{-2/3} = -0.5*J_{2/3} - (sqrt(3)/2)*Y_{2/3} *)
        val jm1 = 0.5 * jp1 - 0.5 * sqrtThree * yp1
        val jm2 = ~0.5 * jp2 - 0.5 * sqrtThree * yp2
        val ai = (st / 3.0) * (jp1 + jm1)
        val bi = (st / sqrtThree) * (jm1 - jp1)
        val aip = (t / 3.0) * (jp2 - jm2)
        val bip = (t / sqrtThree) * (jp2 + jm2)
      in
        (ai, aip, bi, bip)
      end

  fun airyAi x = #1 (airyRealAll x)
  fun airyAiPrime x = #2 (airyRealAll x)
  fun airyBi x = #3 (airyRealAll x)
  fun airyBiPrime x = #4 (airyRealAll x)

  fun airyRealScaledAll (x : real) : real * real * real * real =
    if Real.isNan x then (nan, nan, nan, nan)
    else if not (Real.isFinite x) then
      if x > 0.0 then (0.0, 0.0, 0.0, Real.posInf)
      else (0.0, 0.0, 0.0, 0.0)
    else if x < 0.0 then airyRealAll x
    else if x <= 1.8 then
      let
        val (ai, aip, bi, bip) = airyRealAll x
        val zeta = (2.0 / 3.0) * x * Math.sqrt x
        val ep = Math.exp zeta
        val em = Math.exp (~zeta)
      in
        (ep * ai, ep * aip, em * bi, em * bip)
      end
    else
      let
        val sx = Math.sqrt x
        val zeta = (2.0 / 3.0) * x * sx
        val (logIe1, logKe1) = besselIKPosLog (1.0 / 3.0, zeta)
        val (logIe2, logKe2) = besselIKPosLog (2.0 / 3.0, zeta)
        val aie = (sx / (pi * sqrtThree)) * safeExp logKe1
        val aipe = ~(x / (pi * sqrtThree)) * safeExp logKe2
        val bie = Math.sqrt (x / 3.0) * (2.0 * safeExp logIe1 + (sqrtThree / pi) * safeExp (logKe1 - 2.0 * zeta))
        val bipe = (x / sqrtThree) * (2.0 * safeExp logIe2 + (sqrtThree / pi) * safeExp (logKe2 - 2.0 * zeta))
      in
        (aie, aipe, bie, bipe)
      end

  fun airyAie x = #1 (airyRealScaledAll x)
  fun airyAiPrimeE x = #2 (airyRealScaledAll x)
  fun airyBie x = #3 (airyRealScaledAll x)
  fun airyBiPrimeE x = #4 (airyRealScaledAll x)

  (* ---- Kelvin functions ber, bei, ker, kei ---- *)

  fun kelvinBerBei (x : real) : real * real =
    if Real.isNan x then (nan, nan)
    else
      let val ax = Real.abs x
      in
        if not (Real.isFinite ax) then (nan, nan)
        else if ax <= 5.0 then
          let
            val h = 0.25 * ax * ax
            val mh2 = ~(h * h)
            fun loopBer (k, term, sum) =
              if k > 40 then sum
              else
                let
                  val d1 = Real.fromInt (2 * k - 1)
                  val d2 = Real.fromInt (2 * k)
                  val term' = term * mh2 / (d1 * d1 * d2 * d2)
                  val sum' = sum + term'
                in
                  if Real.abs term' <= 1.0e~16 * Real.abs sum' then sum'
                  else loopBer (k + 1, term', sum')
                end
            fun loopBei (k, term, sum) =
              if k > 40 then sum
              else
                let
                  val d1 = Real.fromInt (2 * k)
                  val d2 = Real.fromInt (2 * k + 1)
                  val term' = term * mh2 / (d1 * d1 * d2 * d2)
                  val sum' = sum + term'
                in
                  if Real.abs term' <= 1.0e~16 * Real.abs sum' then sum'
                  else loopBei (k + 1, term', sum')
                end
          in
            (loopBer (1, 1.0, 1.0), loopBei (1, h, h))
          end
        else
          let
            val s = ax / sqrtTwo
            val z = cBesselI (0.0, {re = s, im = s})
          in
            (#re z, #im z)
          end
      end

  fun kelvinBer x = #1 (kelvinBerBei x)
  fun kelvinBei x = #2 (kelvinBerBei x)

  fun kelvinKerKei (x : real) : real * real =
    if Real.isNan x orelse x < 0.0 then (nan, nan)
    else if Real.== (x, 0.0) then (Real.posInf, ~0.25 * pi)
    else if not (Real.isFinite x) then (0.0, 0.0)
    else
      let
        val s = x / sqrtTwo
        val z = cBesselK (0.0, {re = s, im = s})
      in
        (#re z, #im z)
      end

  fun kelvinKer x = #1 (kelvinKerKei x)
  fun kelvinKei x = #2 (kelvinKerKei x)

  (* ---- Struve functions H_nu(x) and L_nu(x) ---- *)

  fun invGammaSafe (x : real) : real =
    if x <= 0.0 andalso isIntReal x then 0.0
    else 1.0 / gamma x

  fun struvePowerSeries (alt : bool, nu : real, x : real) : real =
    let
      val halfX = 0.5 * x
      val h2 = if alt then ~(halfX * halfX) else halfX * halfX
      (* Sum over k >= 0 carefully skipping poles of Gamma(k + nu + 3/2) *)
      fun loop (k, sum, prevMag) =
        if k > 150 then sum
        else
          let
            val fk = Real.fromInt k
            val arg2 = fk + nu + 1.5
          in
            if arg2 <= 0.0 andalso isIntReal arg2 then
              loop (k + 1, sum, prevMag)
            else
              let
                val sgnAlt = if alt andalso (k mod 2) = 1 then ~1.0 else 1.0
                val sgnGam =
                  if arg2 > 0.0 then 1.0
                  else if sinPi arg2 >= 0.0 then 1.0 else ~1.0
                val logAbs = (2.0 * fk + nu + 1.0) * Math.ln halfX - lgamma (fk + 1.5) - lgamma arg2
                val term = sgnAlt * sgnGam * safeExp logAbs
                val sum' = sum + term
                val mag = Real.abs term
              in
                if k > 4 andalso arg2 > 1.0 andalso mag <= 1.0e~16 * Real.abs sum' andalso mag <= prevMag then
                  sum'
                else
                  loop (k + 1, sum', mag)
              end
          end
      val _ = h2
    in
      loop (0, 0.0, Real.posInf)
    end

  (* DLMF 11.5.2 double-exponential integral for H_nu(x) - Y_nu(x) when nu > -0.5, x > 0. *)
  fun struveHMinusYDe (nu : real, x : real) : real =
    let
      val h = 0.05
      fun loop (k, acc) =
        if k > 90 then acc
        else
          let
            val t = Real.fromInt k * h
            val sh = Math.sinh t
            val arg = halfPi * sh
          in
            if arg > 6.6 then loop (k + 1, acc)
            else if arg < ~700.0 then loop (k + 1, acc)
            else
              let
                val u = Math.exp arg
              in
                if u > 700.0 then loop (k + 1, acc)
                else
                  let
                    val ch = Math.cosh t
                    val du = u * halfPi * ch
                    val r = u / x
                    val v = Math.exp (~u + (nu - 0.5) * log1p (r * r)) * du
                  in
                    loop (k + 1, acc + v)
                  end
              end
          end
      val integral = h * loop (~90, 0.0)
      val logPref = nu * Math.ln (0.5 * x) - 0.5 * Math.ln pi - lgammaPos (nu + 0.5) - Math.ln x
    in
      2.0 * safeExp logPref * integral
    end

  fun struveHAsymp (nu : real, x : real) : real =
    let
      val halfX = 0.5 * x
      val invH2 = 1.0 / (halfX * halfX)
      val g0 = invGammaSafe (nu + 0.5)
      fun loop (k, term, sum, prev) =
        if k > 40 then sum
        else
          let
            val fk = Real.fromInt k
            val term' = term * (fk - 0.5) * (nu + 0.5 - fk) * invH2
            val sum' = sum + term'
            val cur = Real.abs term'
          in
            if cur <= 1.0e~16 * Real.abs sum' then sum'
            else if k > 2 andalso cur > prev then sum
            else loop (k + 1, term', sum', cur)
          end
      val t0 = sqrtPi * g0 * Math.pow (halfX, nu - 1.0)
      val s = if Real.== (t0, 0.0) then 0.0 else loop (1, t0, t0, Real.abs t0)
    in
      besselY (nu, x) + s / pi
    end

  fun struveHPos (nu : real, x : real) : real =
    if x <= Real.max (8.0, 2.0 * Real.abs nu) then
      struvePowerSeries (true, nu, x)
    else if x >= 35.0 andalso x > 2.0 * Real.abs nu + 15.0 then
      struveHAsymp (nu, x)
    else if nu > ~0.5 then
      besselY (nu, x) + struveHMinusYDe (nu, x)
    else
      (* Shift nu up to > -0.5 and apply exact downward recurrence DLMF 11.4.23 *)
      let
        val m = Real.ceil (~0.49 - nu)
        val nuTop = nu + Real.fromInt m
        val h0 = besselY (nuTop, x) + struveHMinusYDe (nuTop, x)
        val h1 = besselY (nuTop + 1.0, x) + struveHMinusYDe (nuTop + 1.0, x)
        fun down (step, curNu, hCur, hNext) =
          if step <= 0 then hCur
          else
            let
              val rhs = invSqrtPi * safeExp (curNu * Math.ln (0.5 * x)) * invGammaSafe (curNu + 1.5)
              val hPrev = (2.0 * curNu / x) * hCur - hNext + rhs
            in
              down (step - 1, curNu - 1.0, hPrev, hCur)
            end
      in
        down (m, nuTop, h0, h1)
      end

  fun struveH (nu : real, x : real) : real =
    if Real.isNan nu orelse Real.isNan x orelse not (Real.isFinite nu) then nan
    else if not (Real.isFinite x) then
      if x > 0.0 then (if nu < 1.0 then 0.0 else Real.posInf)
      else nan
    else if Real.== (x, 0.0) then
      if nu > ~1.0 then 0.0
      else if Real.== (nu, ~1.0) then 2.0 / pi
      else nan
    else if x < 0.0 then
      if not (isIntReal nu) then nan
      else
        let val n = Real.round nu
        in (if (n mod 2) = 0 then ~1.0 else 1.0) * struveHPos (nu, ~x) end
    else
      struveHPos (nu, x)

  fun struveLPos (nu : real, x : real) : real =
    if x <= 35.0 orelse x <= 2.0 * Real.abs nu + 15.0 then
      struvePowerSeries (false, nu, x)
    else
      let
        val halfX = 0.5 * x
        val invH2 = 1.0 / (halfX * halfX)
        val g0 = invGammaSafe (nu + 0.5)
        fun loop (k, term, sum, prev) =
          if k > 40 then sum
          else
            let
              val fk = Real.fromInt k
              val term' = ~(term * (fk - 0.5) * (nu + 0.5 - fk) * invH2)
              val sum' = sum + term'
              val cur = Real.abs term'
            in
              if cur <= 1.0e~16 * Real.abs sum' then sum'
              else if k > 2 andalso cur > prev then sum
              else loop (k + 1, term', sum', cur)
            end
        val t0 = sqrtPi * g0 * safeExp ((nu - 1.0) * Math.ln halfX)
        val s = if Real.== (t0, 0.0) then 0.0 else loop (1, t0, t0, Real.abs t0)
      in
        besselI (~nu, x) - s / pi
      end

  fun struveL (nu : real, x : real) : real =
    if Real.isNan nu orelse Real.isNan x orelse not (Real.isFinite nu) then nan
    else if not (Real.isFinite x) then
      if x > 0.0 then Real.posInf else nan
    else if Real.== (x, 0.0) then
      if nu > ~1.0 then 0.0
      else if Real.== (nu, ~1.0) then 2.0 / pi
      else nan
    else if x < 0.0 then
      if not (isIntReal nu) then nan
      else
        let val n = Real.round nu
        in (if (n mod 2) = 0 then ~1.0 else 1.0) * struveLPos (nu, ~x) end
    else
      struveLPos (nu, x)

  (* ---- Section 8: Carlson & Legendre elliptic integrals and Jacobian elliptic functions ---- *)

  fun carlsonRcPos (x0 : real, y0 : real) : real =
    let
      val s = Real.max (x0, y0)
      val xInit = x0 / s
      val yInit = y0 / s
      fun loop (x, y, a, k) =
        let
          val sv = (y - a) / a
        in
          if k >= 30 orelse Real.abs sv < 1.0e~3 then
            let
              val poly =
                1.0 + sv * sv * (0.3 + sv * (1.0 / 7.0 + sv * (0.375
                  + sv * (9.0 / 22.0 + sv * (159.0 / 208.0 + 1.125 * sv)))))
            in
              poly / (Math.sqrt a * Math.sqrt s)
            end
          else
            let
              val lam = 2.0 * Math.sqrt (x * y) + y
            in
              loop (0.25 * (x + lam), 0.25 * (y + lam), 0.25 * (a + lam), k + 1)
            end
        end
    in
      loop (xInit, yInit, (xInit + 2.0 * yInit) / 3.0, 0)
    end

  fun carlsonRc (x : real, y : real) : real =
    if Real.isNan x orelse Real.isNan y orelse x < 0.0 orelse Real.== (y, 0.0) then nan
    else if not (Real.isFinite x) orelse not (Real.isFinite y) then 0.0
    else if y > 0.0 then carlsonRcPos (x, y)
    else
      (* Cauchy principal value for y < 0 (DLMF 19.20.16) *)
      Math.sqrt (x / (x - y)) * carlsonRcPos (x - y, ~y)

  fun carlsonRf (x : real, y : real, z : real) : real =
    if Real.isNan x orelse Real.isNan y orelse Real.isNan z
       orelse x < 0.0 orelse y < 0.0 orelse z < 0.0 then nan
    else
      let
        val zeros =
          (if Real.== (x, 0.0) then 1 else 0)
          + (if Real.== (y, 0.0) then 1 else 0)
          + (if Real.== (z, 0.0) then 1 else 0)
      in
        if zeros >= 2 then Real.posInf
        else if not (Real.isFinite x) orelse not (Real.isFinite y) orelse not (Real.isFinite z) then 0.0
        else
          let
            val s = Real.max (x, Real.max (y, z))
            val xInit = x / s
            val yInit = y / s
            val zInit = z / s
            fun loop (xm, ym, zm, a, k) =
              let
                val dx = (a - xm) / a
                val dy = (a - ym) / a
                val dz = (a - zm) / a
                val m = Real.max (Real.abs dx, Real.max (Real.abs dy, Real.abs dz))
              in
                if k >= 30 orelse m < 1.0e~3 then
                  let
                    val e2 = dx * dy - dz * dz
                    val e3 = dx * dy * dz
                    val poly =
                      1.0 - 0.1 * e2 + (1.0 / 14.0) * e3 + (1.0 / 24.0) * e2 * e2
                      - (3.0 / 44.0) * e2 * e3 - (5.0 / 208.0) * e2 * e2 * e2
                      + (3.0 / 104.0) * e3 * e3 + (1.0 / 16.0) * e2 * e2 * e3
                  in
                    poly / (Math.sqrt a * Math.sqrt s)
                  end
                else
                  let
                    val sx = Math.sqrt xm
                    val sy = Math.sqrt ym
                    val sz = Math.sqrt zm
                    val lam = sx * sy + sy * sz + sz * sx
                  in
                    loop (0.25 * (xm + lam), 0.25 * (ym + lam), 0.25 * (zm + lam), 0.25 * (a + lam), k + 1)
                  end
              end
          in
            loop (xInit, yInit, zInit, (xInit + yInit + zInit) / 3.0, 0)
          end
      end

  fun carlsonRd (x : real, y : real, z : real) : real =
    if Real.isNan x orelse Real.isNan y orelse Real.isNan z
       orelse x < 0.0 orelse y < 0.0 orelse z <= 0.0 then nan
    else if Real.== (x, 0.0) andalso Real.== (y, 0.0) then Real.posInf
    else if not (Real.isFinite x) orelse not (Real.isFinite y) orelse not (Real.isFinite z) then 0.0
    else
      let
        val s = Real.max (x, Real.max (y, z))
        val xInit = x / s
        val yInit = y / s
        val zInit = z / s
        fun loop (xm, ym, zm, a, pow4, sum, k) =
          let
            val dx = (a - xm) / a
            val dy = (a - ym) / a
            val dz = ~(dx + dy) / 3.0
            val m = Real.max (Real.abs dx, Real.max (Real.abs dy, Real.abs dz))
          in
            if k >= 30 orelse m < 1.0e~3 then
              let
                val xy = dx * dy
                val z2 = dz * dz
                val e2 = xy - 6.0 * z2
                val e3 = (3.0 * xy - 8.0 * z2) * dz
                val e4 = 3.0 * (xy - z2) * z2
                val e5 = xy * z2 * dz
                val poly =
                  1.0 - (3.0 / 14.0) * e2 + (1.0 / 6.0) * e3 + (9.0 / 88.0) * e2 * e2
                  - (3.0 / 22.0) * e4 - (9.0 / 52.0) * e2 * e3 + (3.0 / 26.0) * e5
                  - (1.0 / 16.0) * e2 * e2 * e2 + (3.0 / 40.0) * e3 * e3 + (3.0 / 20.0) * e2 * e4
                  + (45.0 / 272.0) * e2 * e2 * e3 - (9.0 / 68.0) * (e3 * e4 + e2 * e5)
                val valScaled = 3.0 * sum + pow4 * poly / (a * Math.sqrt a)
              in
                valScaled / (s * Math.sqrt s)
              end
            else
              let
                val sx = Math.sqrt xm
                val sy = Math.sqrt ym
                val sz = Math.sqrt zm
                val lam = sx * sy + sy * sz + sz * sx
                val sum' = sum + pow4 / (sz * (zm + lam))
              in
                loop (0.25 * (xm + lam), 0.25 * (ym + lam), 0.25 * (zm + lam),
                      0.25 * (a + lam), 0.25 * pow4, sum', k + 1)
              end
          end
      in
        loop (xInit, yInit, zInit, 0.2 * (xInit + yInit + 3.0 * zInit), 1.0, 0.0, 0)
      end

  fun carlsonRjPos (x : real, y : real, z : real, p : real) : real =
    let
      val s = Real.max (Real.max (x, y), Real.max (z, p))
      val xInit = x / s
      val yInit = y / s
      val zInit = z / s
      val pInit = p / s
      val delta = (pInit - xInit) * (pInit - yInit) * (pInit - zInit)
      fun loop (xm, ym, zm, pm, a, pow4, pow64, sum, k) =
        let
          val dx = (a - xm) / a
          val dy = (a - ym) / a
          val dz = (a - zm) / a
          val dp = ~(dx + dy + dz) * 0.5
          val m = Real.max (Real.max (Real.abs dx, Real.abs dy), Real.max (Real.abs dz, Real.abs dp))
        in
          if k >= 30 orelse m < 1.0e~3 then
            let
              val e2 = dx * (dy + dz) + dy * dz - 3.0 * dp * dp
              val e3 = dx * dy * dz + 2.0 * dp * (e2 + 2.0 * dp * dp)
              val e4 = (2.0 * dx * dy * dz + dp * (e2 + 3.0 * dp * dp)) * dp
              val e5 = dx * dy * dz * dp * dp
              val poly =
                1.0 - (3.0 / 14.0) * e2 + (1.0 / 6.0) * e3 + (9.0 / 88.0) * e2 * e2
                - (3.0 / 22.0) * e4 - (9.0 / 52.0) * e2 * e3 + (3.0 / 26.0) * e5
                - (1.0 / 16.0) * e2 * e2 * e2 + (3.0 / 40.0) * e3 * e3 + (3.0 / 20.0) * e2 * e4
                + (45.0 / 272.0) * e2 * e2 * e3 - (9.0 / 68.0) * (e3 * e4 + e2 * e5)
              val valScaled = 6.0 * sum + pow4 * poly / (a * Math.sqrt a)
            in
              valScaled / (s * Math.sqrt s)
            end
          else
            let
              val sx = Math.sqrt xm
              val sy = Math.sqrt ym
              val sz = Math.sqrt zm
              val sp = Math.sqrt pm
              val lam = sx * sy + sy * sz + sz * sx
              val dm = (sp + sx) * (sp + sy) * (sp + sz)
              val em = (pow64 * delta) / (dm * dm)
              val rcTerm =
                if Real.abs em < 1.0e~15 then 1.0 - em / 3.0
                else carlsonRcPos (1.0, 1.0 + em)
              val sum' = sum + (pow4 / dm) * rcTerm
            in
              loop (0.25 * (xm + lam), 0.25 * (ym + lam), 0.25 * (zm + lam), 0.25 * (pm + lam),
                    0.25 * (a + lam), 0.25 * pow4, pow64 / 64.0, sum', k + 1)
            end
        end
    in
      loop (xInit, yInit, zInit, pInit, 0.2 * (xInit + yInit + zInit + 2.0 * pInit), 1.0, 1.0, 0.0, 0)
    end

  fun sort3 (a : real, b : real, c : real) : real * real * real =
    let
      val (a1, b1) = if a <= b then (a, b) else (b, a)
      val (b2, c2) = if b1 <= c then (b1, c) else (c, b1)
      val (a3, b3) = if a1 <= b2 then (a1, b2) else (b2, a1)
    in
      (a3, b3, c2)
    end

  fun carlsonRj (x : real, y : real, z : real, p : real) : real =
    if Real.isNan x orelse Real.isNan y orelse Real.isNan z orelse Real.isNan p
       orelse x < 0.0 orelse y < 0.0 orelse z < 0.0 orelse Real.== (p, 0.0) then nan
    else
      let
        val zeros =
          (if Real.== (x, 0.0) then 1 else 0)
          + (if Real.== (y, 0.0) then 1 else 0)
          + (if Real.== (z, 0.0) then 1 else 0)
      in
        if zeros >= 2 then Real.posInf
        else if not (Real.isFinite x) orelse not (Real.isFinite y)
                orelse not (Real.isFinite z) orelse not (Real.isFinite p) then 0.0
        else if p > 0.0 then carlsonRjPos (x, y, z, p)
        else
          (* Cauchy principal value for p < 0 (DLMF 19.20.14 / Carlson 1995 eq. 3.6) *)
          let
            val (xs, ys, zs) = sort3 (x, y, z)
            val q = ~p
            val gam = ys + (zs - ys) * (ys - xs) / (ys + q)
            val rjG = carlsonRjPos (xs, ys, zs, gam)
            val rfVal = carlsonRf (xs, ys, zs)
            val rcPart =
              if Real.== (xs, 0.0) then 0.0
              else
                let val xz = xs * zs
                in Math.sqrt (xz * ys / (xz + gam * q)) * carlsonRcPos (xz + gam * q, gam * q) end
          in
            ((gam - ys) * rjG - 3.0 * rfVal + 3.0 * rcPart) / (ys + q)
          end
      end

  fun ellipK (m : real) : real =
    if Real.isNan m orelse m > 1.0 then nan
    else if Real.== (m, 1.0) then Real.posInf
    else if not (Real.isFinite m) then 0.0
    else carlsonRf (0.0, 1.0 - m, 1.0)

  fun ellipE (m : real) : real =
    if Real.isNan m orelse m > 1.0 then nan
    else if Real.== (m, 1.0) then 1.0
    else if not (Real.isFinite m) then Real.posInf
    else
      let val omm = 1.0 - m
      in carlsonRf (0.0, omm, 1.0) - (m / 3.0) * carlsonRd (0.0, omm, 1.0) end

  fun ellipF (phi : real, m : real) : real =
    if Real.isNan phi orelse Real.isNan m orelse not (Real.isFinite phi) orelse not (Real.isFinite m) then nan
    else if Real.== (phi, 0.0) then 0.0
    else
      let
        val k = Real.realRound (phi / pi)
        val psi = phi - k * pi
        val s = Math.sin psi
        val c = Math.cos psi
        val s2 = s * s
        val d = 1.0 - m * s2
      in
        if d < 0.0 then nan
        else
          let
            val base =
              if Real.== (s, 0.0) then 0.0
              else if Real.== (d, 0.0) andalso Real.== (c, 0.0) then
                if s > 0.0 then Real.posInf else Real.negInf
              else s * carlsonRf (c * c, d, 1.0)
          in
            if Real.== (k, 0.0) then base
            else base + 2.0 * k * ellipK m
          end
      end

  fun ellipEInc (phi : real, m : real) : real =
    if Real.isNan phi orelse Real.isNan m orelse not (Real.isFinite phi) orelse not (Real.isFinite m) then nan
    else if Real.== (phi, 0.0) then 0.0
    else
      let
        val k = Real.realRound (phi / pi)
        val psi = phi - k * pi
        val s = Math.sin psi
        val c = Math.cos psi
        val s2 = s * s
        val d = 1.0 - m * s2
      in
        if d < 0.0 then nan
        else
          let
            val base =
              if Real.== (s, 0.0) then 0.0
              else if Real.== (m, 1.0) then s
              else s * carlsonRf (c * c, d, 1.0) - (m / 3.0) * s * s2 * carlsonRd (c * c, d, 1.0)
          in
            if Real.== (k, 0.0) then base
            else base + 2.0 * k * ellipE m
          end
      end

  fun ellipPi (n : real, phi : real, m : real) : real =
    if Real.isNan n orelse Real.isNan phi orelse Real.isNan m
       orelse not (Real.isFinite n) orelse not (Real.isFinite phi) orelse not (Real.isFinite m) then nan
    else if Real.== (phi, 0.0) then 0.0
    else
      let
        val k = Real.realRound (phi / pi)
        val psi = phi - k * pi
        val s = Math.sin psi
        val c = Math.cos psi
        val s2 = s * s
        val d = 1.0 - m * s2
        val p = 1.0 - n * s2
      in
        if d < 0.0 orelse Real.== (p, 0.0) then nan
        else
          let
            val base =
              if Real.== (s, 0.0) then 0.0
              else s * carlsonRf (c * c, d, 1.0) + (n / 3.0) * s * s2 * carlsonRj (c * c, d, 1.0, p)
          in
            if Real.== (k, 0.0) then base
            else
              let
                val complete =
                  if Real.== (1.0 - n, 0.0) orelse m >= 1.0 then nan
                  else carlsonRf (0.0, 1.0 - m, 1.0) + (n / 3.0) * carlsonRj (0.0, 1.0 - m, 1.0, 1.0 - n)
              in
                base + 2.0 * k * complete
              end
          end
      end

  fun jacobiEllipUnit (u : real, m : real) : {sn : real, cn : real, dn : real, ph : real} =
    if Real.== (m, 0.0) then
      {sn = Math.sin u, cn = Math.cos u, dn = 1.0, ph = u}
    else if Real.== (m, 1.0) then
      let
        val t = Math.tanh u
        val s = 1.0 / Math.cosh u
        val ph =
          if u >= 0.0 then halfPi - 2.0 * Math.atan (Math.exp (~u))
          else ~halfPi + 2.0 * Math.atan (Math.exp u)
      in
        {sn = t, cn = s, dn = s, ph = ph}
      end
    else
      let
        (* AGM descending Landen sequence *)
        fun agm (a, b, c, acc, n) =
          if n >= 16 orelse Real.abs c <= 1.0e~16 * a then
            (a, acc, n)
          else
            let
              val a' = 0.5 * (a + b)
              val b' = Math.sqrt (a * b)
              val c' = 0.5 * (a - b)
            in
              agm (a', b', c', (a', c') :: acc, n + 1)
            end
        val (aN, pairs, nSteps) = agm (1.0, Math.sqrt (1.0 - m), Math.sqrt m, [], 0)
        fun pow2Int 0 = 1.0
          | pow2Int k = 2.0 * pow2Int (k - 1)
        val phiN = pow2Int nSteps * aN * u
        fun back ([], ph) = ph
          | back ((ak, ck) :: rest, ph) =
              let
                val s = Real.max (~1.0, Real.min (1.0, (ck / ak) * Math.sin ph))
              in
                back (rest, 0.5 * (ph + Math.asin s))
              end
        val ph0 = back (pairs, phiN)
        val sn = Math.sin ph0
        val cn = Math.cos ph0
        val dn = Math.sqrt ((1.0 - m) + m * cn * cn)
      in
        {sn = sn, cn = cn, dn = dn, ph = ph0}
      end

  fun jacobiEllip (u : real, m : real) : {sn : real, cn : real, dn : real, ph : real} =
    if Real.isNan u orelse Real.isNan m orelse not (Real.isFinite u) orelse not (Real.isFinite m) then
      {sn = nan, cn = nan, dn = nan, ph = nan}
    else if m >= 0.0 andalso m <= 1.0 then
      jacobiEllipUnit (u, m)
    else if m < 0.0 then
      let
        val omm = 1.0 - m
        val sq = Math.sqrt omm
        val mu = ~m / omm
        val r = jacobiEllipUnit (u * sq, mu)
        val sn = #sn r / (sq * #dn r)
        val cn = #cn r / #dn r
        val dn = 1.0 / #dn r
        val ph = Math.atan2 (sn, cn)
      in
        {sn = sn, cn = cn, dn = dn, ph = ph}
      end
    else
      let
        val k = Math.sqrt m
        val r = jacobiEllipUnit (k * u, 1.0 / m)
        val sn = #sn r / k
        val cn = #dn r
        val dn = #cn r
        val ph = Math.atan2 (sn, cn)
      in
        {sn = sn, cn = cn, dn = dn, ph = ph}
      end

  (* ---- Section 9: Hypergeometric, Mathieu, Orthogonal Polynomials, Zeta, Dilog ---- *)

  (* Kummer confluent hypergeometric 1F1(a; b; x) *)
  fun hyp1f1SeriesWithDiag (a : real, b : real, x : real) : real * real * bool =
    let
      fun loop (k, term, sum, maxAbs) =
        if k > 2000 then (sum, maxAbs, false)
        else
          let
            val fk = Real.fromInt k
            val den = (b + fk - 1.0) * fk
          in
            if Real.== (den, 0.0) then (nan, maxAbs, false)
            else
              let
                val term' = term * (a + fk - 1.0) * x / den
                val sum' = sum + term'
                val m' = Real.max (maxAbs, Real.abs term')
              in
                if Real.== (term', 0.0) orelse
                   (k > 4 andalso Real.abs term' <= 1.0e~16 * Real.abs sum'
                    andalso Real.abs (a + fk) * Real.abs x <= Real.abs (b + fk) * (fk + 1.0)) then
                  (sum', m', true)
                else
                  loop (k + 1, term', sum', m')
              end
          end
    in
      loop (1, 1.0, 1.0, 1.0)
    end

  fun hyp1f1AsympPos (a : real, b : real, x : real) : real =
    let
      fun loop (k, term, sum, prev) =
        if k > 60 then sum
        else
          let
            val fk = Real.fromInt k
            val term' = term * (b - a + fk - 1.0) * (1.0 - a + fk - 1.0) / (fk * x)
            val sum' = sum + term'
            val cur = Real.abs term'
          in
            if cur <= 1.0e~16 * Real.abs sum' then sum'
            else if k > 2 andalso cur > prev then sum
            else loop (k + 1, term', sum', cur)
          end
      val s = loop (1, 1.0, 1.0, 1.0)
      val sgnB = if b > 0.0 then 1.0 else if sinPi b >= 0.0 then 1.0 else ~1.0
      val sgnA = if a > 0.0 then 1.0 else if sinPi a >= 0.0 then 1.0 else ~1.0
      val logPref = lgamma b - lgamma a + x + (a - b) * Math.ln x
    in
      sgnB * sgnA * safeExp logPref * s
    end

  fun hyp1f1 (a : real, b : real, x : real) : real =
    if Real.isNan a orelse Real.isNan b orelse Real.isNan x
       orelse not (Real.isFinite a) orelse not (Real.isFinite b) orelse not (Real.isFinite x) then nan
    else if b <= 0.0 andalso isIntReal b then
      if Real.== (a, 0.0) then 1.0 else nan
    else if Real.== (x, 0.0) orelse Real.== (a, 0.0) then 1.0
    else if Real.== (a, b) then safeExp x
    else if a < 0.0 andalso isIntReal a then
      (* Exact terminating polynomial *)
      let
        val n = Real.round (~a)
        fun poly (k, term, sum) =
          if k > n then sum
          else
            let
              val fk = Real.fromInt k
              val term' = term * (a + fk - 1.0) * x / ((b + fk - 1.0) * fk)
            in
              poly (k + 1, term', sum + term')
            end
      in
        poly (1, 1.0, 1.0)
      end
    else if x < 0.0 andalso b - a > 0.0 andalso b > 0.0 then
      (* Kummer transform yields strictly positive series *)
      let val (s, _, _) = hyp1f1SeriesWithDiag (b - a, b, ~x)
      in safeExp (x + Math.ln s) end
    else if x > 0.0 andalso a > 0.0 andalso b > 0.0 then
      if x > 45.0 andalso x > 2.0 * (Real.abs (b - a) + Real.abs a) + 20.0 then
        hyp1f1AsympPos (a, b, x)
      else
        #1 (hyp1f1SeriesWithDiag (a, b, x))
    else
      let
        val (s1, m1, ok1) = hyp1f1SeriesWithDiag (a, b, x)
        val (s2, m2, ok2) = hyp1f1SeriesWithDiag (b - a, b, ~x)
        val r1 = if ok1 andalso Real.abs s1 > 0.0 then m1 / Real.abs s1 else Real.posInf
        val r2 = if ok2 andalso Real.abs s2 > 0.0 then m2 / Real.abs s2 else Real.posInf
      in
        if ok1 andalso r1 <= r2 andalso r1 < 1.0e5 then s1
        else if ok2 andalso r2 < 1.0e5 then
          if Real.== (s2, 0.0) then 0.0
          else (if s2 >= 0.0 then 1.0 else ~1.0) * safeExp (x + Math.ln (Real.abs s2))
        else if x > 35.0 then
          hyp1f1AsympPos (a, b, x)
        else if x < ~35.0 then
          (* Kummer flip then asymptotic *)
          let
            val ax = ~x
            val ap = b - a
          in
            if ap <= 0.0 andalso isIntReal ap then
              let val (st, _, _) = hyp1f1SeriesWithDiag (ap, b, ax)
              in safeExp x * st end
            else
              (* exp(x) * (Gamma(b)/Gamma(b-a)) * exp(-x) * (-x)^(-a) * 2F0(a, a-b+1; ; -1/x) *)
              let
                fun loop (k, term, sum, prev) =
                  if k > 60 then sum
                  else
                    let
                      val fk = Real.fromInt k
                      val term' = term * (a + fk - 1.0) * (a - b + fk) / (fk * ax)
                      val sum' = sum + term'
                      val cur = Real.abs term'
                    in
                      if cur <= 1.0e~16 * Real.abs sum' then sum'
                      else if k > 2 andalso cur > prev then sum
                      else loop (k + 1, term', sum', cur)
                    end
                val s = loop (1, 1.0, 1.0, 1.0)
                val sgnB = if b > 0.0 then 1.0 else if sinPi b >= 0.0 then 1.0 else ~1.0
                val sgnAp = if ap > 0.0 then 1.0 else if sinPi ap >= 0.0 then 1.0 else ~1.0
                val logPref = lgamma b - lgamma ap - a * Math.ln ax
              in
                sgnB * sgnAp * safeExp logPref * s
              end
          end
        else if r1 <= r2 then s1
        else safeExp x * s2
      end

  (* Tricomi confluent hypergeometric U(a, b, x) for x > 0 *)
  fun hypUAsymp (a : real, b : real, x : real) : real =
    let
      fun loop (k, term, sum, prev) =
        if k > 60 then sum
        else
          let
            val fk = Real.fromInt k
            val term' = ~(term * (a + fk - 1.0) * (a - b + fk) / (fk * x))
            val sum' = sum + term'
            val cur = Real.abs term'
          in
            if cur <= 1.0e~16 * Real.abs sum' then sum'
            else if k > 2 andalso cur > prev then sum
            else loop (k + 1, term', sum', cur)
          end
      val s = loop (1, 1.0, 1.0, 1.0)
    in
      safeExp (~a * Math.ln x) * s
    end

  (* DLMF 13.4.4 double-exponential Laplace integral for U(a, b, x), a > 0, x > 0 *)
  fun hypUIntegralPosA (a : real, b : real, x : real) : real =
    let
      val h = 0.05
      val kLo = ~110
      val kHi = 110
      val nPts = kHi - kLo + 1
      val lvs = RealArray.array (nPts, Real.negInf)
      fun fill (k, maxLv) =
        if k > kHi then maxLv
        else
          let
            val t = Real.fromInt k * h
            val sh = Math.sinh t
            val lnu = halfPi * sh
          in
            if lnu > 6.6 then fill (k + 1, maxLv)
            else
              let
                val u = if lnu > ~700.0 then Math.exp lnu else 0.0
                val ux = u / x
                val ln1pUx = if ux > 1.0e8 then Math.ln ux else log1p ux
                val ch = Math.cosh t
                val lv = ~u + a * lnu + (b - a - 1.0) * ln1pUx + Math.ln (halfPi * ch)
                val () = RealArray.update (lvs, k - kLo, lv)
              in
                fill (k + 1, if lv > maxLv then lv else maxLv)
              end
          end
      val maxLv = fill (kLo, Real.negInf)
      fun sumExp (i, acc) =
        if i >= nPts then acc
        else
          let val d = RealArray.sub (lvs, i) - maxLv
          in
            if d > ~45.0 then sumExp (i + 1, acc + Math.exp d)
            else sumExp (i + 1, acc)
          end
      val s = sumExp (0, 0.0)
      val logPref = ~a * Math.ln x - lgammaPos a
    in
      safeExp (logPref + maxLv + Math.ln (s * h))
    end

  fun hypU (a : real, b : real, x : real) : real =
    if Real.isNan a orelse Real.isNan b orelse Real.isNan x
       orelse not (Real.isFinite a) orelse not (Real.isFinite b) orelse x < 0.0 then nan
    else if Real.== (a, 0.0) then 1.0
    else if Real.== (x, 0.0) then
      if b < 1.0 then
        let val g2 = invGammaSafe (a - b + 1.0)
        in gamma (1.0 - b) * g2 end
      else Real.posInf
    else if not (Real.isFinite x) then
      if a > 0.0 then 0.0 else if a < 0.0 then Real.posInf else 1.0
    else if a < 0.0 andalso isIntReal a then
      (* Exact terminating polynomial U(-n, b, x) = (-1)^n * (b)_n * 1F1(-n; b; x) *)
      let
        val n = Real.round (~a)
        fun poch (k, acc) =
          if k >= n then acc
          else poch (k + 1, acc * (b + Real.fromInt k))
        (* Direct finite polynomial sum_{k=0}^n (-1)^k * C(n, k) * (-1)^n * (b+k)_{n-k} * x^k
           = x^n * sum_{j=0}^n (-1)^j * (-n)_j * (-n-b+1)_j / (j! * x^j) *)
        fun poly (j, term, sum) =
          if j > n then sum
          else
            let
              val fj = Real.fromInt j
              val term' = ~(term * (a + fj - 1.0) * (a - b + fj) / (fj * x))
            in
              poly (j + 1, term', sum + term')
            end
        val _ = poch
      in
        Math.pow (x, Real.fromInt n) * poly (1, 1.0, 1.0)
      end
    else if a - b + 1.0 <= 0.0 andalso isIntReal (a - b + 1.0) then
      (* Kummer identity reduces to terminating polynomial *)
      Math.pow (x, 1.0 - b) * hypU (a - b + 1.0, 2.0 - b, x)
    else if x >= 40.0 andalso x > 2.5 * (Real.abs a + Real.abs (a - b + 1.0)) + 15.0 then
      hypUAsymp (a, b, x)
    else if a > 0.0 then
      hypUIntegralPosA (a, b, x)
    else if a - b + 1.0 > 0.0 then
      Math.pow (x, 1.0 - b) * hypUIntegralPosA (a - b + 1.0, 2.0 - b, x)
    else
      (* Shift a up to > 0 and step down via stable DLMF 13.3.7 recurrence *)
      let
        val m = Real.ceil (0.5 - a)
        val aTop = a + Real.fromInt m
        val u0 = hypUIntegralPosA (aTop, b, x)
        val u1 = hypUIntegralPosA (aTop + 1.0, b, x)
        fun down (step, curA, uCur, uNext) =
          if step <= 0 then uCur
          else
            let
              val uPrev = (x + 2.0 * curA - b) * uCur - curA * (curA - b + 1.0) * uNext
            in
              down (step - 1, curA - 1.0, uPrev, uCur)
            end
      in
        down (m, aTop, u0, u1)
      end

  (* ---- Complex & Real Gauss Hypergeometric 2F1(a, b; c; z) ---- *)

  fun cIsIntNear (z as {re, im} : Complex.t, tol : real) : int option =
    if Real.abs im <= tol andalso Real.isFinite re andalso Real.abs re <= 1.0e7 then
      let val n = Real.round re
      in if Real.abs (re - Real.fromInt n) <= tol then SOME n else NONE end
    else NONE

  fun cIsNonPosInt (z : Complex.t) : int option =
    case cIsIntNear (z, 1.0e~13) of
      SOME n => if n <= 0 then SOME n else NONE
    | NONE => NONE

  fun cHyp2f1Poly (n : int, a : Complex.t, b : Complex.t, c : Complex.t, z : Complex.t) : Complex.t =
    let
      fun loop (k, term, sum) =
        if k > n then sum
        else
          let
            val fk = Real.fromInt k
            val km1 = {re = fk - 1.0, im = 0.0}
            val num = Complex.mul (Complex.mul (Complex.add (a, km1), Complex.add (b, km1)), z)
            val den = Complex.scale (fk, Complex.add (c, km1))
            val term' = Complex.mul (term, Complex.divide (num, den))
          in
            loop (k + 1, term', Complex.add (sum, term'))
          end
    in
      loop (1, Complex.one, Complex.one)
    end

  fun cHyp2f1Series (a : Complex.t, b : Complex.t, c : Complex.t, z : Complex.t) : Complex.t =
    let
      fun loop (k, term, sum) =
        if k > 1500 then sum
        else
          let
            val fk = Real.fromInt k
            val km1 = {re = fk - 1.0, im = 0.0}
            val num = Complex.mul (Complex.mul (Complex.add (a, km1), Complex.add (b, km1)), z)
            val den = Complex.scale (fk, Complex.add (c, km1))
            val term' = Complex.mul (term, Complex.divide (num, den))
            val sum' = Complex.add (sum, term')
          in
            if k > 4 andalso Complex.abs term' <= 1.0e~16 * Complex.abs sum' then sum'
            else loop (k + 1, term', sum')
          end
    in
      loop (1, Complex.one, Complex.one)
    end

  fun cHyp2f1SeriesAndDeriv (a : Complex.t, b : Complex.t, c : Complex.t, z : Complex.t) : Complex.t * Complex.t =
    let
      val y = cHyp2f1Series (a, b, c, z)
      val factor = Complex.divide (Complex.mul (a, b), c)
      val dy = Complex.mul (factor, cHyp2f1Series (Complex.add (a, Complex.one),
                                                   Complex.add (b, Complex.one),
                                                   Complex.add (c, Complex.one), z))
    in
      (y, dy)
    end

  (* ODE Taylor continuation around z0 = 0.5 +- 0.5i for points near exp(+-i*pi/3) *)
  fun cHyp2f1TaylorNearUnit (a : Complex.t, b : Complex.t, c : Complex.t, z : Complex.t) : Complex.t =
    let
      val z0 = if #im z >= 0.0 then {re = 0.5, im = 0.5} else {re = 0.5, im = ~0.5}
      val (y0, dy0) = cHyp2f1SeriesAndDeriv (a, b, c, z0)
      val u = Complex.sub (z, z0)
      val p0 = Complex.mul (z0, Complex.sub (Complex.one, z0))
      val p1 = Complex.sub (Complex.one, Complex.scale (2.0, z0))
      val ab1 = Complex.add (Complex.add (a, b), Complex.one)
      val q0 = Complex.sub (c, Complex.mul (ab1, z0))
      val q1 = Complex.neg ab1
      val r0 = Complex.neg (Complex.mul (a, b))
      fun loop (n, cn, cn1, uPow, sum) =
        if n > 250 then sum
        else
          let
            val fnr = Real.fromInt n
            val fn1 = fnr + 1.0
            val fn2 = fnr + 2.0
            val coeff1 = Complex.add (Complex.scale (fnr * fn1, p1), Complex.scale (fn1, q0))
            val coeff0 = Complex.add (Complex.add ({re = ~(fnr * (fnr - 1.0)), im = 0.0},
                                                   Complex.scale (fnr, q1)), r0)
            val rhs = Complex.neg (Complex.add (Complex.mul (coeff1, cn1), Complex.mul (coeff0, cn)))
            val cn2 = Complex.divide (rhs, Complex.scale (fn2 * fn1, p0))
            val uPow' = Complex.mul (uPow, u)
            val term = Complex.mul (cn2, uPow')
            val sum' = Complex.add (sum, term)
          in
            if n > 4 andalso Complex.abs term <= 1.0e~16 * Complex.abs sum' then sum'
            else loop (n + 1, cn1, cn2, uPow', sum')
          end
      val initSum = Complex.add (y0, Complex.mul (dy0, u))
    in
      loop (0, y0, dy0, u, initSum)
    end

  fun cGammaRatio3 (num1 : Complex.t, num2 : Complex.t, den1 : Complex.t, den2 : Complex.t) : Complex.t =
    Complex.exp (Complex.sub (Complex.add (clgamma num1, clgamma num2),
                              Complex.add (clgamma den1, clgamma den2)))

  fun cGammaRatio12 (num : Complex.t, den1 : Complex.t, den2 : Complex.t) : Complex.t =
    Complex.exp (Complex.sub (clgamma num, Complex.add (clgamma den1, clgamma den2)))

  (* DLMF 15.8.10: c = a + b + m, m >= 0, w = 1 - z with |w| <= 0.6 *)
  fun cHyp2f1OneMinusZInt (a : Complex.t, b : Complex.t, m : int, z : Complex.t) : Complex.t =
    let
      val w = Complex.sub (Complex.one, z)
      val mw = Complex.neg w
      val fm = Real.fromInt m
      val c = Complex.add (Complex.add (a, b), {re = fm, im = 0.0})
      val am = Complex.add (a, {re = fm, im = 0.0})
      val bm = Complex.add (b, {re = fm, im = 0.0})
      val s1 =
        if m = 0 then Complex.zero
        else
          let
            val t0 = {re = gamma fm, im = 0.0}
            fun lp1 (k, term, sum) =
              if k >= m then sum
              else
                let
                  val fk = Real.fromInt k
                  val km1 = {re = fk - 1.0, im = 0.0}
                  val num = Complex.mul (Complex.mul (Complex.add (a, km1), Complex.add (b, km1)), mw)
                  val term' = Complex.scale (1.0 / (fk * Real.fromInt (m - k)), Complex.mul (term, num))
                in
                  lp1 (k + 1, term', Complex.add (sum, term'))
                end
            val sum1 = lp1 (1, t0, t0)
          in
            Complex.mul (cGammaRatio12 (c, am, bm), sum1)
          end
      val lnw = Complex.ln w
      val poch0 = {re = 1.0 / gamma (fm + 1.0), im = 0.0}
      fun lp2 (k, poch, sum) =
        if k > 250 then sum
        else
          let
            val fk = Real.fromInt k
            val h =
              Complex.add (
                Complex.sub (Complex.sub (lnw, {re = digamma (fk + 1.0), im = 0.0}),
                             {re = digamma (fk + fm + 1.0), im = 0.0}),
                Complex.add (cDigamma (Complex.add (am, {re = fk, im = 0.0})),
                             cDigamma (Complex.add (bm, {re = fk, im = 0.0}))))
            val term = Complex.mul (poch, h)
            val sum' = Complex.add (sum, term)
          in
            if k > 4 andalso Complex.abs term <= 1.0e~16 * Complex.abs sum' then sum'
            else
              let
                val cf = {re = fk, im = 0.0}
                val num = Complex.mul (Complex.mul (Complex.add (am, cf), Complex.add (bm, cf)), w)
                val poch' = Complex.scale (1.0 / ((fk + 1.0) * (fk + fm + 1.0)), Complex.mul (poch, num))
              in
                lp2 (k + 1, poch', sum')
              end
          end
      val sum2 = lp2 (0, poch0, Complex.zero)
      val sgn = if (m mod 2) = 0 then ~1.0 else 1.0
      val wm = if m = 0 then Complex.one else Complex.powReal (w, fm)
      val res2 = Complex.scale (sgn, Complex.mul (wm, Complex.mul (cGammaRatio12 (c, a, b), sum2)))
    in
      Complex.add (s1, res2)
    end

  (* DLMF 15.8.8: b = a + m, m >= 0, |1/z| <= 0.6 *)
  fun cHyp2f1InvZInt (a : Complex.t, m : int, c : Complex.t, z : Complex.t) : Complex.t =
    let
      val fm = Real.fromInt m
      val b = Complex.add (a, {re = fm, im = 0.0})
      val mz = Complex.neg z
      val invZ = Complex.divide (Complex.one, z)
      val invMz = Complex.neg invZ
      val lnMz = Complex.ln mz
      val ca = Complex.sub (c, a)
      val cb = Complex.sub (c, b)
      val oneMinusC = Complex.sub (Complex.one, c)
      val s1 =
        if m = 0 then Complex.zero
        else
          let
            val t0 = {re = gamma fm, im = 0.0}
            fun lp1 (k, term, sum) =
              if k >= m then sum
              else
                let
                  val fk = Real.fromInt k
                  val km1 = {re = fk - 1.0, im = 0.0}
                  val f1 = Complex.add (a, km1)
                  val f2 = Complex.add (Complex.add (oneMinusC, a), km1)
                  val term' = Complex.scale (1.0 / (fk * Real.fromInt (m - k)),
                                Complex.mul (term, Complex.mul (Complex.mul (f1, f2), invMz)))
                in
                  lp1 (k + 1, term', Complex.add (sum, term'))
                end
            val sum1 = lp1 (1, t0, t0)
            val pref1 = Complex.mul (cGammaRatio12 (c, b, ca), Complex.pow (mz, Complex.neg a))
          in
            Complex.mul (pref1, sum1)
          end
      val pLimOpt =
        case cIsIntNear (cb, 1.0e~13) of
          SOME p => if p >= 1 then SOME p else NONE
        | NONE => NONE
      val poch0 = {re = 1.0 / gamma (fm + 1.0), im = 0.0}
      fun lp2 (k, poch, sum) =
        let
          val stop =
            case pLimOpt of
              SOME p => k >= p
            | NONE => k > 250
        in
          if stop then sum
          else
            let
              val fk = Real.fromInt k
              val cf = {re = fk, im = 0.0}
              val h =
                Complex.sub (
                  Complex.add (lnMz, {re = digamma (fk + 1.0) + digamma (fk + fm + 1.0), im = 0.0}),
                  Complex.add (cDigamma (Complex.add (b, cf)), cDigamma (Complex.sub (cb, cf))))
              val term = Complex.mul (poch, h)
              val sum' = Complex.add (sum, term)
            in
              if k > 4 andalso Complex.abs term <= 1.0e~16 * Complex.abs sum' then sum'
              else
                let
                  val f1 = Complex.add (b, cf)
                  val f2 = Complex.add (Complex.add (oneMinusC, b), cf)
                  val poch' = Complex.scale (1.0 / ((fk + 1.0) * (fk + fm + 1.0)),
                                Complex.mul (poch, Complex.mul (Complex.mul (f1, f2), invZ)))
                in
                  lp2 (k + 1, poch', sum')
                end
            end
        end
      val sum2 = lp2 (0, poch0, Complex.zero)
      val sgnM = if (m mod 2) = 0 then 1.0 else ~1.0
      val mzNegB = Complex.pow (mz, Complex.neg b)
      val res2 = Complex.scale (sgnM, Complex.mul (Complex.mul (cGammaRatio12 (c, a, cb), mzNegB), sum2))
      val res3 =
        case pLimOpt of
          NONE => Complex.zero
        | SOME p =>
            let
              val fp = Real.fromInt p
              val logT0 = Complex.sub (clgamma (Complex.add (b, {re = fp, im = 0.0})), clgamma b)
              val logDen = lgamma (fp + 1.0) + lgamma (fp + fm + 1.0)
              val t0 = Complex.mul (Complex.exp (Complex.sub (logT0, {re = logDen, im = 0.0})),
                                    Complex.powReal (invZ, fp))
              fun lp3 (k, term, sum) =
                if k > p + 250 then sum
                else
                  let
                    val fk = Real.fromInt k
                    val f1 = Complex.add (b, {re = fk - 1.0, im = 0.0})
                    val term' = Complex.scale (Real.fromInt (k - p) / (fk * (fk + fm)),
                                  Complex.mul (term, Complex.mul (f1, invZ)))
                    val sum' = Complex.add (sum, term')
                  in
                    if k > p + 4 andalso Complex.abs term' <= 1.0e~16 * Complex.abs sum' then sum'
                    else lp3 (k + 1, term', sum')
                  end
              val sum3 = lp3 (p + 1, t0, t0)
              val sgnP = if (p mod 2) = 0 then 1.0 else ~1.0
              val pref3 = Complex.mul (Complex.exp (Complex.sub (clgamma c, clgamma a)), mzNegB)
            in
              Complex.scale (sgnM * sgnP, Complex.mul (pref3, sum3))
            end
    in
      Complex.add (s1, Complex.add (res2, res3))
    end

  fun cHyp2f1Core (depth : int, a : Complex.t, b : Complex.t, c : Complex.t, z : Complex.t) : Complex.t =
    if Complex.isNan a orelse Complex.isNan b orelse Complex.isNan c orelse Complex.isNan z then
      {re = nan, im = nan}
    else if Real.== (#re z, 0.0) andalso Real.== (#im z, 0.0) then Complex.one
    else
      case cIsNonPosInt a of
        SOME n =>
          (case cIsNonPosInt c of
             SOME nc => if nc >= n then {re = nan, im = nan} else cHyp2f1Poly (~n, a, b, c, z)
           | NONE => cHyp2f1Poly (~n, a, b, c, z))
      | NONE =>
      case cIsNonPosInt b of
        SOME n =>
          (case cIsNonPosInt c of
             SOME nc => if nc >= n then {re = nan, im = nan} else cHyp2f1Poly (~n, b, a, c, z)
           | NONE => cHyp2f1Poly (~n, b, a, c, z))
      | NONE =>
      case cIsNonPosInt c of
        SOME _ => {re = nan, im = nan}
      | NONE =>
      (* Check if c - a or c - b is a non-positive integer -> Euler transform terminates! *)
      let
        val ca = Complex.sub (c, a)
        val cb = Complex.sub (c, b)
        val oneMinusZ = Complex.sub (Complex.one, z)
      in
        case cIsNonPosInt ca of
          SOME n =>
            Complex.mul (Complex.pow (oneMinusZ, Complex.sub (c, Complex.add (a, b))),
                         cHyp2f1Poly (~n, ca, cb, c, z))
        | NONE =>
        case cIsNonPosInt cb of
          SOME n =>
            Complex.mul (Complex.pow (oneMinusZ, Complex.sub (c, Complex.add (a, b))),
                         cHyp2f1Poly (~n, cb, ca, c, z))
        | NONE =>
        if Real.== (#re z, 1.0) andalso Real.== (#im z, 0.0) then
          let val d = Complex.sub (c, Complex.add (a, b))
          in
            if #re d > 0.0 then cGammaRatio3 (c, d, ca, cb)
            else {re = Real.posInf, im = 0.0}
          end
        else
          let
            val az = Complex.abs z
            val w1mz = oneMinusZ
            val a1mz = Complex.abs w1mz
            val wPfaff = Complex.divide (z, Complex.sub (z, Complex.one))
            val aPfaff = Complex.abs wPfaff
            val wInv = Complex.divide (Complex.one, z)
            val aInv = Complex.abs wInv
            val wInv1mz = Complex.divide (Complex.one, w1mz)
            val aInv1mz = Complex.abs wInv1mz
            val w1mInv = Complex.sub (Complex.one, wInv)
            val a1mInv = Complex.abs w1mInv
          in
            if az <= 0.52 then
              cHyp2f1Series (a, b, c, z)
            else if aPfaff <= 0.52 then
              Complex.mul (Complex.pow (w1mz, Complex.neg a),
                           cHyp2f1Series (a, cb, c, wPfaff))
            else if a1mz <= 0.52 then
              let val d = Complex.sub (c, Complex.add (a, b))
              in
                case cIsIntNear (d, 1.0e~12) of
                  SOME m =>
                    if m >= 0 then cHyp2f1OneMinusZInt (a, b, m, z)
                    else
                      Complex.mul (Complex.pow (w1mz, d),
                                   cHyp2f1OneMinusZInt (ca, cb, ~m, z))
                | NONE =>
                    let
                      val negD = Complex.neg d
                      val c1 = Complex.add (negD, Complex.one)
                      val c2 = Complex.add (d, Complex.one)
                      val t1 = Complex.mul (cGammaRatio3 (c, d, ca, cb), cHyp2f1Series (a, b, c1, w1mz))
                      val t2 = Complex.mul (Complex.mul (Complex.pow (w1mz, d), cGammaRatio3 (c, negD, a, b)),
                                            cHyp2f1Series (ca, cb, c2, w1mz))
                    in
                      Complex.add (t1, t2)
                    end
              end
            else if aInv <= 0.52 then
              let val ba = Complex.sub (b, a)
              in
                case cIsIntNear (ba, 1.0e~12) of
                  SOME m =>
                    if m >= 0 then cHyp2f1InvZInt (a, m, c, z)
                    else cHyp2f1InvZInt (b, ~m, c, z)
                | NONE =>
                    let
                      val ab = Complex.neg ba
                      val mz = Complex.neg z
                      val ac1 = Complex.add (Complex.sub (a, c), Complex.one)
                      val bc1 = Complex.add (Complex.sub (b, c), Complex.one)
                      val t1 = Complex.mul (Complex.mul (cGammaRatio3 (c, ba, b, ca), Complex.pow (mz, Complex.neg a)),
                                            cHyp2f1Series (a, ac1, Complex.add (ab, Complex.one), wInv))
                      val t2 = Complex.mul (Complex.mul (cGammaRatio3 (c, ab, a, cb), Complex.pow (mz, Complex.neg b)),
                                            cHyp2f1Series (b, bc1, Complex.add (ba, Complex.one), wInv))
                    in
                      Complex.add (t1, t2)
                    end
              end
            else if depth < 2 andalso aInv1mz <= 0.52 then
              (* Pfaff maps z -> z/(z-1), whose reciprocal is 1 - 1/z... wait:
                 Apply DLMF 15.8.1: 2F1(a,b;c;z) = (1-z)^(-a) * 2F1(a, c-b; c; z/(z-1)),
                 and |1/(z/(z-1))| = |(z-1)/z| while |1/(1-z)| <= 0.52 => |1 - z/(z-1)| = |1/(1-z)| <= 0.52! *)
              Complex.mul (Complex.pow (w1mz, Complex.neg a),
                           cHyp2f1Core (depth + 1, a, cb, c, wPfaff))
            else if depth < 2 andalso a1mInv <= 0.52 then
              (* |1 - 1/z| <= 0.52 => |z/(z-1)| = |1/(1 - 1/z)| >= 2 => |1/(z/(z-1))| <= 0.52! *)
              Complex.mul (Complex.pow (w1mz, Complex.neg a),
                           cHyp2f1Core (depth + 1, a, cb, c, wPfaff))
            else
              cHyp2f1TaylorNearUnit (a, b, c, z)
          end
      end

  fun cHyp2f1 (a, b, c, z) = cHyp2f1Core (0, a, b, c, z)

  fun hyp2f1 (a : real, b : real, c : real, x : real) : real =
    if Real.isNan a orelse Real.isNan b orelse Real.isNan c orelse Real.isNan x
       orelse not (Real.isFinite a) orelse not (Real.isFinite b)
       orelse not (Real.isFinite c) orelse not (Real.isFinite x) then nan
    else if x > 1.0 then
      (* Real branch cut on (1, inf), except terminating polynomials *)
      if (a <= 0.0 andalso isIntReal a) orelse (b <= 0.0 andalso isIntReal b) then
        #re (cHyp2f1 (Complex.fromReal a, Complex.fromReal b, Complex.fromReal c, Complex.fromReal x))
      else nan
    else
      #re (cHyp2f1 (Complex.fromReal a, Complex.fromReal b, Complex.fromReal c, Complex.fromReal x))

  (* ---- Mathieu characteristic values a_r(q), b_r(q) and functions ce, se, Mc, Ms ---- *)

  (* Symmetric tridiagonal Sturm count of eigenvalues strictly less than mu *)
  fun tridiagSturmCount (d : RealArray.array, e : RealArray.array, n : int, mu : real) : int =
    let
      val tiny = 1.0e~300
      val p0 = RealArray.sub (d, 0) - mu
      val c0 = if p0 < 0.0 then 1 else 0
      fun loop (i, p, c) =
        if i >= n then c
        else
          let
            val pSafe = if Real.abs p < tiny then (if p < 0.0 then ~tiny else tiny) else p
            val ei = RealArray.sub (e, i - 1)
            val p' = (RealArray.sub (d, i) - mu) - (ei * ei) / pSafe
            val c' = if p' < 0.0 then c + 1 else c
          in
            loop (i + 1, p', c')
          end
    in
      loop (1, p0, c0)
    end

  (* Tridiagonal shifted inverse iteration with partial pivoting to find the unit eigenvector *)
  fun tridiagEigenvector (d : RealArray.array, e : RealArray.array, n : int, lam : real, targetIdx : int) : RealArray.array =
    let
      val eps = 1.0e~14 * Real.max (1.0, Real.abs lam)
      val shift = lam + eps
      (* Factor (T - shift*I) with partial pivoting: U has 3 diagonals u0, u1, u2 *)
      val u0 = RealArray.array (n, 0.0)
      val u1 = RealArray.array (n, 0.0)
      val u2 = RealArray.array (n, 0.0)
      val mulL = RealArray.array (n, 0.0)
      val swapped = Array.array (n, false)
      fun init i =
        if i >= n then ()
        else
          (RealArray.update (u0, i, RealArray.sub (d, i) - shift);
           RealArray.update (u1, i, if i + 1 < n then RealArray.sub (e, i) else 0.0);
           init (i + 1))
      val () = init 0
      (* Subdiagonal starts as e[i] at row i+1 *)
      val subD = RealArray.tabulate (n, fn i => if i + 1 < n then RealArray.sub (e, i) else 0.0)
      fun factor i =
        if i + 1 >= n then ()
        else
          let
            val aii = RealArray.sub (u0, i)
            val subi = RealArray.sub (subD, i)
          in
            if Real.abs subi > Real.abs aii then
              let
                val aij = RealArray.sub (u1, i)
                val b0 = RealArray.sub (u0, i + 1)
                val b1 = RealArray.sub (u1, i + 1)
                val mult = aii / subi
              in
                Array.update (swapped, i, true);
                RealArray.update (mulL, i, mult);
                RealArray.update (u0, i, subi);
                RealArray.update (u1, i, b0);
                RealArray.update (u2, i, b1);
                RealArray.update (u0, i + 1, aij - mult * b0);
                RealArray.update (u1, i + 1, ~(mult * b1));
                factor (i + 1)
              end
            else
              let
                val piv = if Real.abs aii < 1.0e~300 then 1.0e~300 else aii
                val mult = subi / piv
              in
                Array.update (swapped, i, false);
                RealArray.update (mulL, i, mult);
                RealArray.update (u0, i + 1, RealArray.sub (u0, i + 1) - mult * RealArray.sub (u1, i));
                factor (i + 1)
              end
          end
      val () = factor 0
      val v = RealArray.tabulate (n, fn i => 1.0 / (1.0 + Real.fromInt (Int.abs (i - targetIdx))))
      fun solveStep () =
        let
          fun fwd i =
            if i + 1 >= n then ()
            else
              let
                val m = RealArray.sub (mulL, i)
              in
                if Array.sub (swapped, i) then
                  let
                    val vi = RealArray.sub (v, i)
                    val vi1 = RealArray.sub (v, i + 1)
                  in
                    RealArray.update (v, i, vi1);
                    RealArray.update (v, i + 1, vi - m * vi1);
                    fwd (i + 1)
                  end
                else
                  (RealArray.update (v, i + 1, RealArray.sub (v, i + 1) - m * RealArray.sub (v, i));
                   fwd (i + 1))
              end
          fun bwd i =
            if i < 0 then ()
            else
              let
                val rhs0 = RealArray.sub (v, i)
                val rhs1 = if i + 1 < n then rhs0 - RealArray.sub (u1, i) * RealArray.sub (v, i + 1) else rhs0
                val rhs2 = if i + 2 < n then rhs1 - RealArray.sub (u2, i) * RealArray.sub (v, i + 2) else rhs1
                val diag = RealArray.sub (u0, i)
                val dSafe = if Real.abs diag < 1.0e~300 then 1.0e~300 else diag
              in
                RealArray.update (v, i, rhs2 / dSafe);
                bwd (i - 1)
              end
          fun normSq (i, acc) =
            if i >= n then Math.sqrt acc
            else let val x = RealArray.sub (v, i) in normSq (i + 1, acc + x * x) end
          fun scale (i, invN) =
            if i >= n then ()
            else (RealArray.update (v, i, RealArray.sub (v, i) * invN); scale (i + 1, invN))
          val () = fwd 0
          val () = bwd (n - 1)
          val nrm = normSq (0, 0.0)
        in
          if nrm > 0.0 then scale (0, 1.0 / nrm) else ()
        end
    in
      solveStep ();
      solveStep ();
      solveStep ();
      v
    end

  (* Mathieu class: 0 = ce_even (r=2n), 1 = ce_odd (r=2n+1), 2 = se_odd (r=2n+1), 3 = se_even (r=2n+2) *)
  fun mathieuEigenSystem (cls : int, nIdx : int, q : real) : real * RealArray.array =
    let
      val aq = Real.abs q
      val nMat = nIdx + Int.max (30, Real.ceil (4.0 * Math.sqrt aq) + 20)
      val d = RealArray.array (nMat, 0.0)
      val e = RealArray.array (nMat - 1, q)
      fun fill i =
        if i >= nMat then ()
        else
          let
            val di =
              if cls = 0 then Real.fromInt (4 * i * i)
              else if cls = 1 then
                if i = 0 then 1.0 + q else Real.fromInt ((2 * i + 1) * (2 * i + 1))
              else if cls = 2 then
                if i = 0 then 1.0 - q else Real.fromInt ((2 * i + 1) * (2 * i + 1))
              else
                Real.fromInt ((2 * i + 2) * (2 * i + 2))
          in
            RealArray.update (d, i, di);
            fill (i + 1)
          end
      val () = fill 0
      val () = if cls = 0 then RealArray.update (e, 0, sqrtTwo * q) else ()
      val lo0 = ~2.0 * aq - 2.0
      val hi0 = RealArray.sub (d, nIdx) + 2.0 * aq + 4.0
      fun expandHi hi =
        if tridiagSturmCount (d, e, nMat, hi) > nIdx then hi
        else expandHi (hi + Real.max (10.0, hi - lo0))
      val hiInit = expandHi hi0
      fun bisect (it, lo, hi) =
        let val mid = 0.5 * (lo + hi)
        in
          if it >= 70 orelse hi - lo <= 1.0e~15 * Real.max (1.0, Real.abs mid) then mid
          else if tridiagSturmCount (d, e, nMat, mid) <= nIdx then bisect (it + 1, mid, hi)
          else bisect (it + 1, lo, mid)
        end
      val lam0 = bisect (0, lo0, hiInit)
      val v = tridiagEigenvector (d, e, nMat, lam0, nIdx)
      (* One Rayleigh quotient polish for full 53-bit eigenvalue accuracy *)
      fun rayleigh (i, acc) =
        if i >= nMat then acc
        else
          let
            val vi = RealArray.sub (v, i)
            val t1 = RealArray.sub (d, i) * vi
            val t2 = if i > 0 then RealArray.sub (e, i - 1) * RealArray.sub (v, i - 1) else 0.0
            val t3 = if i + 1 < nMat then RealArray.sub (e, i) * RealArray.sub (v, i + 1) else 0.0
          in
            rayleigh (i + 1, acc + vi * (t1 + t2 + t3))
          end
      val lam = rayleigh (0, 0.0)
      (* Convert v[0] -> A_0 = v[0]/sqrt(2) for ce_even, and orient sign canonically *)
      val () = if cls = 0 then RealArray.update (v, 0, RealArray.sub (v, 0) / sqrtTwo) else ()
      fun checkSign (i, acc) =
        if i >= nMat then acc
        else
          let
            val w =
              if cls = 0 orelse cls = 1 then 1.0
              else if cls = 2 then Real.fromInt (2 * i + 1)
              else Real.fromInt (2 * i + 2)
          in
            checkSign (i + 1, acc + w * RealArray.sub (v, i))
          end
      val sgnVal = checkSign (0, 0.0)
      fun flip i =
        if i >= nMat then ()
        else (RealArray.update (v, i, ~(RealArray.sub (v, i))); flip (i + 1))
      val () = if sgnVal < 0.0 then flip 0 else ()
    in
      (lam, v)
    end

  fun mathieuA (r : int, q : real) : real =
    if r < 0 orelse Real.isNan q orelse not (Real.isFinite q) then nan
    else if Real.== (q, 0.0) then Real.fromInt (r * r)
    else if q < 0.0 then
      if (r mod 2) = 0 then #1 (mathieuEigenSystem (0, r div 2, ~q))
      else #1 (mathieuEigenSystem (2, r div 2, ~q))
    else
      if (r mod 2) = 0 then #1 (mathieuEigenSystem (0, r div 2, q))
      else #1 (mathieuEigenSystem (1, r div 2, q))

  fun mathieuB (r : int, q : real) : real =
    if r < 1 orelse Real.isNan q orelse not (Real.isFinite q) then nan
    else if Real.== (q, 0.0) then Real.fromInt (r * r)
    else if q < 0.0 then
      if (r mod 2) = 1 then #1 (mathieuEigenSystem (1, r div 2, ~q))
      else #1 (mathieuEigenSystem (3, (r - 2) div 2, ~q))
    else
      if (r mod 2) = 1 then #1 (mathieuEigenSystem (2, r div 2, q))
      else #1 (mathieuEigenSystem (3, (r - 2) div 2, q))

  fun evalMathieuFourier (cls : int, coeffs : RealArray.array, x : real) : real =
    let
      val n = RealArray.length coeffs
      fun loop (k, acc) =
        if k >= n then acc
        else
          let
            val ck = RealArray.sub (coeffs, k)
            val term =
              if cls = 0 then ck * Math.cos (Real.fromInt (2 * k) * x)
              else if cls = 1 then ck * Math.cos (Real.fromInt (2 * k + 1) * x)
              else if cls = 2 then ck * Math.sin (Real.fromInt (2 * k + 1) * x)
              else ck * Math.sin (Real.fromInt (2 * k + 2) * x)
          in
            loop (k + 1, acc + term)
          end
    in
      loop (0, 0.0)
    end

  fun mathieuCe (r : int, q : real, x : real) : real =
    if r < 0 orelse Real.isNan q orelse Real.isNan x
       orelse not (Real.isFinite q) orelse not (Real.isFinite x) then nan
    else if Real.== (q, 0.0) then
      if r = 0 then Math.sqrt 0.5 else Math.cos (Real.fromInt r * x)
    else if q < 0.0 then
      let
        val n = r div 2
        val sgn = if (n mod 2) = 0 then 1.0 else ~1.0
        val cls = if (r mod 2) = 0 then 0 else 2
        val (_, c) = mathieuEigenSystem (cls, n, ~q)
      in
        sgn * evalMathieuFourier (cls, c, halfPi - x)
      end
    else
      let
        val cls = if (r mod 2) = 0 then 0 else 1
        val (_, c) = mathieuEigenSystem (cls, r div 2, q)
      in
        evalMathieuFourier (cls, c, x)
      end

  fun mathieuSe (r : int, q : real, x : real) : real =
    if r < 1 orelse Real.isNan q orelse Real.isNan x
       orelse not (Real.isFinite q) orelse not (Real.isFinite x) then nan
    else if Real.== (q, 0.0) then
      Math.sin (Real.fromInt r * x)
    else if q < 0.0 then
      if (r mod 2) = 1 then
        let
          val n = r div 2
          val sgn = if (n mod 2) = 0 then 1.0 else ~1.0
          val (_, c) = mathieuEigenSystem (1, n, ~q)
        in
          sgn * evalMathieuFourier (1, c, halfPi - x)
        end
      else
        let
          val n = (r - 2) div 2
          val sgn = if (n mod 2) = 0 then 1.0 else ~1.0
          val (_, c) = mathieuEigenSystem (3, n, ~q)
        in
          sgn * evalMathieuFourier (3, c, halfPi - x)
        end
    else
      let
        val cls = if (r mod 2) = 1 then 2 else 3
        val nIdx = if (r mod 2) = 1 then r div 2 else (r - 2) div 2
        val (_, c) = mathieuEigenSystem (cls, nIdx, q)
      in
        evalMathieuFourier (cls, c, x)
      end

  fun argmaxAbs (arr : RealArray.array) : int =
    let
      val n = RealArray.length arr
      fun lp (i, bestI, bestV) =
        if i >= n then bestI
        else
          let val v = Real.abs (RealArray.sub (arr, i))
          in if v > bestV then lp (i + 1, i, v) else lp (i + 1, bestI, bestV) end
    in
      lp (1, 0, Real.abs (RealArray.sub (arr, 0)))
    end

  fun mathieuMc (kind : int, r : int, q : real, x : real) : real =
    if (kind <> 1 andalso kind <> 2) orelse r < 0 orelse Real.isNan q orelse Real.isNan x
       orelse not (Real.isFinite q) orelse not (Real.isFinite x) orelse q <= 0.0 then nan
    else
      let
        val even = (r mod 2) = 0
        val n = r div 2
        val cls = if even then 0 else 1
        val (_, c) = mathieuEigenSystem (cls, n, q)
        val nMat = RealArray.length c
        val p = argmaxAbs c
        val sq = Math.sqrt q
        val v1 = sq * Math.exp (~x)
        val v2 = sq * Math.exp x
        fun zFn (ord, v) = if kind = 1 then besselJn (ord, v) else besselYn (ord, v)
        fun loop (k, acc) =
          if k >= nMat then acc
          else
            let
              val ck = RealArray.sub (c, k)
            in
              if Real.abs ck < 1.0e~20 then loop (k + 1, acc)
              else
                let
                  val sgn = if ((n + k) mod 2) = 0 then 1.0 else ~1.0
                  val term =
                    if even then
                      if p = 0 then
                        besselJn (k, v1) * zFn (k, v2)
                      else
                        besselJn (k - p, v1) * zFn (k + p, v2) + besselJn (k + p, v1) * zFn (k - p, v2)
                    else
                      besselJn (k - p, v1) * zFn (k + p + 1, v2) + besselJn (k + p + 1, v1) * zFn (k - p, v2)
                in
                  loop (k + 1, acc + sgn * ck * term)
                end
            end
        val cp = RealArray.sub (c, p)
      in
        loop (0, 0.0) / cp
      end

  fun mathieuMs (kind : int, r : int, q : real, x : real) : real =
    if (kind <> 1 andalso kind <> 2) orelse r < 1 orelse Real.isNan q orelse Real.isNan x
       orelse not (Real.isFinite q) orelse not (Real.isFinite x) orelse q <= 0.0 then nan
    else
      let
        val odd = (r mod 2) = 1
        val n = if odd then r div 2 else (r - 2) div 2
        val cls = if odd then 2 else 3
        val (_, c) = mathieuEigenSystem (cls, n, q)
        val nMat = RealArray.length c
        val p = argmaxAbs c
        val sq = Math.sqrt q
        val v1 = sq * Math.exp (~x)
        val v2 = sq * Math.exp x
        fun zFn (ord, v) = if kind = 1 then besselJn (ord, v) else besselYn (ord, v)
        val shift = if odd then 1 else 2
        fun loop (k, acc) =
          if k >= nMat then acc
          else
            let
              val ck = RealArray.sub (c, k)
            in
              if Real.abs ck < 1.0e~20 then loop (k + 1, acc)
              else
                let
                  val sgn = if ((n + k) mod 2) = 0 then 1.0 else ~1.0
                  val term =
                    besselJn (k - p, v1) * zFn (k + p + shift, v2)
                    - besselJn (k + p + shift, v1) * zFn (k - p, v2)
                in
                  loop (k + 1, acc + sgn * ck * term)
                end
            end
        val cp = RealArray.sub (c, p)
      in
        loop (0, 0.0) / cp
      end

  (* ---- Orthogonal polynomials and spherical harmonics ---- *)

  fun chebyshevT (n : int, x : real) : real =
    if n < 0 orelse Real.isNan x then nan
    else if n = 0 then 1.0
    else if n = 1 then x
    else if n <= 1000 then
      let
        val twoX = 2.0 * x
        fun loop (k, tPrev, tCur) =
          if k >= n then tCur
          else loop (k + 1, tCur, twoX * tCur - tPrev)
      in
        loop (1, 1.0, x)
      end
    else if Real.abs x <= 1.0 then
      Math.cos (Real.fromInt n * Math.acos x)
    else
      let
        val ax = Real.abs x
        val ac = Math.ln (ax + Math.sqrt (ax * ax - 1.0))
        val mag = Math.cosh (Real.fromInt n * ac)
      in
        if x < 0.0 andalso (n mod 2) = 1 then ~mag else mag
      end

  fun chebyshevU (n : int, x : real) : real =
    if n < 0 orelse Real.isNan x then nan
    else if n = 0 then 1.0
    else if n = 1 then 2.0 * x
    else
      let
        val twoX = 2.0 * x
        fun loop (k, uPrev, uCur) =
          if k >= n then uCur
          else loop (k + 1, uCur, twoX * uCur - uPrev)
      in
        loop (1, 1.0, twoX)
      end

  fun legendreP (n : int, x : real) : real =
    if n < 0 orelse Real.isNan x then nan
    else if n = 0 then 1.0
    else if n = 1 then x
    else
      let
        fun loop (k, pPrev, pCur) =
          if k >= n then pCur
          else
            let
              val fk = Real.fromInt k
              val pNext = ((2.0 * fk + 1.0) * x * pCur - fk * pPrev) / (fk + 1.0)
            in
              loop (k + 1, pCur, pNext)
            end
      in
        loop (1, 1.0, x)
      end

  fun assocLegendreP (l : int, m : int, x : real) : real =
    if l < 0 orelse Real.isNan x orelse Real.abs x > 1.0 then nan
    else
      let val a = Int.abs m
      in
        if a > l then 0.0
        else
          let
            val s = Math.sqrt (Real.max (0.0, (1.0 - x) * (1.0 + x)))
            fun diag (k, p) =
              if k > a then p
              else diag (k + 1, ~(Real.fromInt (2 * k - 1)) * s * p)
            val paa = diag (1, 1.0)
            val posVal =
              if l = a then paa
              else
                let
                  val pa1 = x * Real.fromInt (2 * a + 1) * paa
                  fun up (k, pPrev, pCur) =
                    if k >= l then pCur
                    else
                      let
                        val fk = Real.fromInt k
                        val fa = Real.fromInt a
                        val pNext = ((2.0 * fk + 1.0) * x * pCur - (fk + fa) * pPrev) / (fk - fa + 1.0)
                      in
                        up (k + 1, pCur, pNext)
                      end
                in
                  up (a + 1, paa, pa1)
                end
          in
            if m >= 0 then posVal
            else
              let
                val sgn = if (a mod 2) = 0 then 1.0 else ~1.0
                val logRatio = lgammaPos (Real.fromInt (l - a + 1)) - lgammaPos (Real.fromInt (l + a + 1))
              in
                sgn * safeExp logRatio * posVal
              end
          end
      end

  (* Overflow-safe normalized recurrence for Y_l^m(theta, phi) with Condon-Shortley phase *)
  fun sphericalHarmonic (l : int, m : int, theta : real, phi : real) : Complex.t =
    if l < 0 orelse Int.abs m > l orelse Real.isNan theta orelse Real.isNan phi
       orelse not (Real.isFinite theta) orelse not (Real.isFinite phi) then
      {re = nan, im = nan}
    else
      let
        val a = Int.abs m
        val x = Math.cos theta
        val s = Real.abs (Math.sin theta)
        val p00 = 0.5 * invSqrtPi
        fun diag (k, p) =
          if k > a then p
          else
            let val fk = Real.fromInt k
            in diag (k + 1, ~(Math.sqrt ((2.0 * fk + 1.0) / (2.0 * fk))) * s * p) end
        val paa = diag (1, p00)
        val pNorm =
          if l = a then paa
          else
            let
              val pa1 = Math.sqrt (Real.fromInt (2 * a + 3)) * x * paa
              fun up (k, pPrev, pCur) =
                if k >= l then pCur
                else
                  let
                    val fk = Real.fromInt k
                    val fa = Real.fromInt a
                    val den = (fk + 1.0 - fa) * (fk + 1.0 + fa)
                    val c1 = Math.sqrt (((2.0 * fk + 3.0) * (2.0 * fk + 1.0)) / den)
                    val c2 = Math.sqrt (((2.0 * fk + 3.0) * (fk - fa) * (fk + fa)) / ((2.0 * fk - 1.0) * den))
                    val pNext = c1 * x * pCur - c2 * pPrev
                  in
                    up (k + 1, pCur, pNext)
                  end
            in
              up (a + 1, paa, pa1)
            end
        val ang = Real.fromInt a * phi
        val cAng = Math.cos ang
        val sAng = Math.sin ang
      in
        if m >= 0 then
          {re = pNorm * cAng, im = pNorm * sAng}
        else
          let val sgn = if (a mod 2) = 0 then 1.0 else ~1.0
          in {re = sgn * pNorm * cAng, im = ~(sgn * pNorm * sAng)} end
      end

  fun hermiteH (n : int, x : real) : real =
    if n < 0 orelse Real.isNan x then nan
    else if n = 0 then 1.0
    else if n = 1 then 2.0 * x
    else
      let
        val twoX = 2.0 * x
        fun loop (k, hPrev, hCur) =
          if k >= n then hCur
          else loop (k + 1, hCur, twoX * hCur - 2.0 * Real.fromInt k * hPrev)
      in
        loop (1, 1.0, twoX)
      end

  fun laguerreL (n : int, alpha : real, x : real) : real =
    if n < 0 orelse Real.isNan alpha orelse Real.isNan x then nan
    else if n = 0 then 1.0
    else if n = 1 then 1.0 + alpha - x
    else
      let
        fun loop (k, lPrev, lCur) =
          if k >= n then lCur
          else
            let
              val fk = Real.fromInt k
              val lNext = ((2.0 * fk + 1.0 + alpha - x) * lCur - (fk + alpha) * lPrev) / (fk + 1.0)
            in
              loop (k + 1, lCur, lNext)
            end
      in
        loop (1, 1.0, 1.0 + alpha - x)
      end

  fun jacobiP (n : int, alpha : real, betaP : real, x : real) : real =
    if n < 0 orelse Real.isNan alpha orelse Real.isNan betaP orelse Real.isNan x then nan
    else if n = 0 then 1.0
    else if n = 1 then 0.5 * (alpha - betaP + (alpha + betaP + 2.0) * x)
    else
      let
        val ab = alpha + betaP
        val a2mb2 = (alpha - betaP) * ab
        val p1 = 0.5 * (alpha - betaP + (ab + 2.0) * x)
        fun loop (k, pPrev, pCur) =
          if k >= n then pCur
          else
            let
              val fk = Real.fromInt k
              val k2ab = 2.0 * fk + ab
              val den = 2.0 * (fk + 1.0) * (fk + ab + 1.0) * k2ab
            in
              if Real.abs den < 1.0e~300 then
                (* Degenerate recurrence when alpha + beta is a negative integer: use 2F1 representation *)
                let
                  val u = 0.5 * (1.0 - x)
                  fun binomA (j, acc) =
                    if j > n then acc
                    else binomA (j + 1, acc * (alpha + Real.fromInt j) / Real.fromInt j)
                  val fnr = Real.fromInt n
                in
                  binomA (1, 1.0) * hyp2f1 (~fnr, fnr + ab + 1.0, alpha + 1.0, u)
                end
              else
                let
                  val c1 = (k2ab + 1.0) * ((k2ab + 2.0) * k2ab * x + a2mb2)
                  val c2 = 2.0 * (fk + alpha) * (fk + betaP) * (k2ab + 2.0)
                  val pNext = (c1 * pCur - c2 * pPrev) / den
                in
                  loop (k + 1, pCur, pNext)
                end
            end
      in
        loop (1, 1.0, p1)
      end

  (* ---- Riemann zeta, Hurwitz zeta, and Dilogarithm ---- *)

  fun riemannZeta (x : real) : real =
    if Real.isNan x then nan
    else if Real.== (x, 1.0) then Real.posInf
    else if not (Real.isFinite x) then (if x > 0.0 then 1.0 else nan)
    else if x > 55.0 then
      1.0 + Math.pow (2.0, ~x) + Math.pow (3.0, ~x)
    else
      #re (Complex.zeta (Complex.fromReal x))

  fun hurwitzZeta (s : real, a : real) : real =
    if Real.isNan s orelse Real.isNan a orelse a <= 0.0 orelse not (Real.isFinite a) then nan
    else if Real.== (s, 1.0) then Real.posInf
    else if not (Real.isFinite s) then
      if s > 0.0 then
        if a > 1.0 then 0.0 else if Real.== (a, 1.0) then 1.0 else Real.posInf
      else nan
    else if Real.== (a, 1.0) then riemannZeta s
    else if Real.== (s, 0.0) then 0.5 - a
    else if s > 55.0 then
      let
        fun direct (k, sum) =
          if k > 20 then sum
          else
            let
              val term = Math.pow (a + Real.fromInt k, ~s)
              val sum' = sum + term
            in
              if term <= 1.0e~16 * sum' then sum'
              else direct (k + 1, sum')
            end
      in
        direct (0, 0.0)
      end
    else
      let
        val targetV = Real.max (12.0, 0.75 * Real.abs s + 8.0)
      in
        if s <= ~6.0 andalso a < targetV andalso a < 500.0 then
          (* Hurwitz functional equation DLMF 25.11.9: cancellation-free for s <= -6 *)
          let
            val m = Real.ceil a - 1
            val a0 = a - Real.fromInt m
            fun shiftLoop (j, acc) =
              if j >= m then acc
              else shiftLoop (j + 1, acc + Math.pow (a0 + Real.fromInt j, ~s))
            val shiftSum = shiftLoop (0, 0.0)
            val u = 1.0 - s
            val cu = cosPi (0.5 * u)
            val su = sinPi (0.5 * u)
            fun fourierLoop (k, sumC, sumS) =
              if k > 400 then (sumC, sumS)
              else
                let
                  val ku = Math.pow (Real.fromInt k, ~u)
                  val ka = 2.0 * Real.fromInt k * a0
                  val sumC' = sumC + cosPi ka * ku
                  val sumS' = sumS + sinPi ka * ku
                in
                  if ku <= 1.0e~17 then (sumC', sumS')
                  else fourierLoop (k + 1, sumC', sumS')
                end
            val (sumC, sumS) = fourierLoop (1, 0.0, 0.0)
            val comb = cu * sumC + su * sumS
            val z0 =
              if Real.== (comb, 0.0) then 0.0
              else 2.0 * safeExp (lgammaPos u - u * Math.ln twoPi) * comb
          in
            z0 - shiftSum
          end
        else if s < 0.5 andalso a < 12.0 then
          (* Hermite integral DLMF 25.11.29 with DE quadrature: avoids Euler-Maclaurin cancellation *)
          let
            val (aUse, extra) =
              if a < 0.5 then (a + 1.0, Math.pow (a, ~s))
              else (a, 0.0)
            val a2 = aUse * aUse
            val h = 0.08
            fun deLoop (k, acc) =
              if k > 45 then acc
              else
                let
                  val u = Real.fromInt k * h
                  val arg = halfPi * Math.sinh u
                in
                  if arg > 10.0 then acc
                  else if arg < ~700.0 then deLoop (k + 1, acc)
                  else
                    let
                      val t = Math.exp arg
                      val ex = twoPi * t
                    in
                      if ex > 700.0 then acc
                      else
                        let
                          val denom = expm1 ex
                        in
                          if Real.== (denom, 0.0) then deLoop (k + 1, acc)
                          else
                            let
                              val dtDu = t * halfPi * Math.cosh u
                              val num = Math.sin (s * Math.atan2 (t, aUse)) * Math.pow (a2 + t * t, ~0.5 * s)
                            in
                              deLoop (k + 1, acc + (num / denom) * dtDu)
                            end
                        end
                    end
                end
            val integral = 2.0 * h * deLoop (~65, 0.0)
          in
            extra + 0.5 * Math.pow (aUse, ~s) + Math.pow (aUse, 1.0 - s) / (s - 1.0) + integral
          end
        else
          (* Euler-Maclaurin summation for s >= 0.5 or large a *)
          let
            val nShift = if a >= targetV then 0 else Real.ceil (targetV - a)
            fun sumPrefix (k, acc) =
              if k >= nShift then acc
              else sumPrefix (k + 1, acc + Math.pow (a + Real.fromInt k, ~s))
            val prefix = sumPrefix (0, 0.0)
            val v = a + Real.fromInt nShift
            val invV = 1.0 / v
            val invV2 = invV * invV
            val vNegS = Math.pow (v, ~s)
            val mainTerm = v * vNegS / (s - 1.0) + 0.5 * vNegS
            val nBern = Vector.length bernoulliEven
            fun emLoop (k, pochOverFact, invPow, sum, prevMag) =
              if k > nBern then sum
              else
                let
                  val fk2 = Real.fromInt (2 * k)
                  val poch' =
                    if k = 1 then s / 2.0
                    else pochOverFact * (s + fk2 - 3.0) * (s + fk2 - 2.0) / ((fk2 - 1.0) * fk2)
                  val invPow' = invPow * invV2
                  val term = Vector.sub (bernoulliEven, k - 1) * poch' * vNegS * invPow' * v
                  val sum' = sum + term
                  val curMag = Real.abs term
                in
                  if curMag <= 1.0e~16 * Real.abs (prefix + mainTerm + sum') then sum'
                  else if k > 3 andalso curMag > prevMag then sum
                  else emLoop (k + 1, poch', invPow', sum', curMag)
                end
            val tail = emLoop (1, 1.0, 1.0, 0.0, Real.posInf)
          in
            prefix + mainTerm + tail
          end
      end

  fun dilogSeries (x : real) : real =
    let
      fun loop (k, xk, sum) =
        if k > 80 then sum
        else
          let
            val fk = Real.fromInt k
            val term = xk / (fk * fk)
            val sum' = sum + term
          in
            if Real.abs term <= 1.0e~16 * Real.abs sum' then sum'
            else loop (k + 1, xk * x, sum')
          end
    in
      loop (1, x, 0.0)
    end

  fun dilog (x : real) : real =
    if Real.isNan x orelse x > 1.0 then nan
    else if Real.== (x, 0.0) then 0.0
    else if Real.== (x, 1.0) then pi * pi / 6.0
    else if Real.== (x, ~1.0) then ~(pi * pi) / 12.0
    else if not (Real.isFinite x) then Real.negInf
    else if x < ~1.0 then
      let val lx = Math.ln (~x)
      in ~(dilog (1.0 / x)) - (pi * pi) / 6.0 - 0.5 * lx * lx end
    else if x < ~0.5 then
      let val l1mx = log1p (~x)
      in ~(dilogSeries (x / (x - 1.0))) - 0.5 * l1mx * l1mx end
    else if x <= 0.5 then
      dilogSeries x
    else
      let val omx = 1.0 - x
      in (pi * pi) / 6.0 - Math.ln x * Math.ln omx - dilogSeries omx end
end
