(* libraries: test/unit math/algebra math/float *)
(* Comprehensive tests for Pillar 0 Track 4 additions in lib/math/float:
   FloatConst, DotAcc (TwoSum, TwoProd, Sum2, SumK, SumExact, Dot2, DotAdd2,
   DotK, DotExact, Complex dot/sum), Complex.{expm1,log1p,hypot},
   Spline.PeriodicCubic, and Spline.integrate. *)
structure FloatConstDotTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun cApprox (eps : real, z : Complex.t, w : Complex.t) : bool =
    approx (eps, #re z, #re w) andalso approx (eps, #im z, #im w)

  fun isDomainError (MathError.Error {kind = MathError.Domain, ...}) = true
    | isDomainError _ = false

  fun isDimError (MathError.Error {kind = MathError.DimensionMismatch, ...}) = true
    | isDimError _ = false

  fun pow2 (k : int) : real =
    let
      fun up (0, acc) = acc
        | up (n, acc) = up (n - 1, acc * 2.0)
      fun down (0, acc) = acc
        | down (n, acc) = down (n - 1, acc * 0.5)
    in
      if k >= 0 then up (k, 1.0) else down (~k, 1.0)
    end

  fun naiveDot (xs : RealVector.vector, ys : RealVector.vector) : real =
    let
      val n = RealVector.length xs
      fun lp (i, acc) =
        if i >= n then acc
        else lp (i + 1, acc + RealVector.sub (xs, i) * RealVector.sub (ys, i))
    in
      lp (0, 0.0)
    end

  (* ---- 1. FloatConst tests ---- *)

  fun testFloatConstMath () =
    let
      val eps = 1.0e~15
    in
      check ("pi matches Math.pi", Real.== (FloatConst.pi, Math.pi));
      check ("twoPi = 2 * pi", approx (eps, FloatConst.twoPi, 2.0 * FloatConst.pi));
      check ("halfPi = pi / 2", approx (eps, FloatConst.halfPi, FloatConst.pi / 2.0));
      check ("invPi * pi = 1", approx (eps, FloatConst.invPi * FloatConst.pi, 1.0));
      check ("twoOverSqrtPi = 2 / sqrt(pi)",
        approx (eps, FloatConst.twoOverSqrtPi, 2.0 / Math.sqrt FloatConst.pi));
      check ("e = exp(1)", approx (eps, FloatConst.e, Math.exp 1.0));
      check ("ln2 = ln(2)", approx (eps, FloatConst.ln2, Math.ln 2.0));
      check ("ln10 = ln(10)", approx (eps, FloatConst.ln10, Math.ln 10.0));
      check ("eulerGamma accurate",
        approx (1.0e~15, FloatConst.eulerGamma, 0.5772156649015329));
      check ("catalan accurate",
        approx (1.0e~15, FloatConst.catalan, 0.9159655941772190));
      check ("sqrt2^2 = 2", approx (eps, FloatConst.sqrt2 * FloatConst.sqrt2, 2.0));
      check ("sqrtPi^2 = pi", approx (eps, FloatConst.sqrtPi * FloatConst.sqrtPi, FloatConst.pi));
      check ("sqrt2Pi^2 = 2*pi",
        approx (1.0e~14, FloatConst.sqrt2Pi * FloatConst.sqrt2Pi, FloatConst.twoPi));
      check ("lnSqrt2Pi = ln(sqrt(2*pi))",
        approx (eps, FloatConst.lnSqrt2Pi, Math.ln FloatConst.sqrt2Pi));
      check ("goldenRatio^2 - goldenRatio - 1 = 0",
        approx (eps,
          FloatConst.goldenRatio * FloatConst.goldenRatio - FloatConst.goldenRatio - 1.0,
          0.0))
    end

  fun testFloatConstMachine () =
    let
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val negInf = ~1.0 / 0.0
      val p52 = pow2 ~52
      val p53 = pow2 ~53
    in
      check ("radix = 2", FloatConst.radix = 2);
      check ("digits = 53", FloatConst.digits = 53);
      check ("decimalDigits = 15", FloatConst.decimalDigits = 15);
      check ("machineEps = 2^~52", Real.== (FloatConst.machineEps, p52));
      check ("unitRoundoff = 2^~53", Real.== (FloatConst.unitRoundoff, p53));
      check ("1.0 + machineEps > 1.0", 1.0 + FloatConst.machineEps > 1.0);
      check ("1.0 + unitRoundoff == 1.0 (round to nearest even)",
        Real.== (1.0 + FloatConst.unitRoundoff, 1.0));
      check ("minNormalPos is positive normal",
        FloatConst.minNormalPos > 0.0
        andalso Real.isNormal FloatConst.minNormalPos
        andalso not (Real.isNormal (0.5 * FloatConst.minNormalPos)));
      check ("minSubnormalPos is smallest positive",
        FloatConst.minSubnormalPos > 0.0
        andalso Real.== (0.5 * FloatConst.minSubnormalPos, 0.0));
      check ("safeMin reciprocal does not overflow",
        FloatConst.safeMin >= FloatConst.minNormalPos
        andalso Real.isFinite (1.0 / FloatConst.safeMin));
      check ("maxFinite matches Real.maxFinite",
        Real.== (FloatConst.maxFinite, Real.maxFinite));
      check ("minExp = ~1021", FloatConst.minExp = ~1021);
      check ("maxExp = 1024", FloatConst.maxExp = 1024);
      check ("hasSubnormals is true", FloatConst.hasSubnormals);
      check ("roundsToNearest is true", FloatConst.roundsToNearest);
      (* ulp tests *)
      check ("ulp 0.0 = minSubnormalPos",
        Real.== (FloatConst.ulp 0.0, FloatConst.minSubnormalPos));
      check ("ulp ~0.0 = minSubnormalPos",
        Real.== (FloatConst.ulp ~0.0, FloatConst.minSubnormalPos));
      check ("ulp minSubnormalPos = minSubnormalPos",
        Real.== (FloatConst.ulp FloatConst.minSubnormalPos, FloatConst.minSubnormalPos));
      check ("ulp (0.5 * minNormalPos) = minSubnormalPos",
        Real.== (FloatConst.ulp (0.5 * FloatConst.minNormalPos), FloatConst.minSubnormalPos));
      check ("ulp minNormalPos = minSubnormalPos",
        Real.== (FloatConst.ulp FloatConst.minNormalPos, FloatConst.minSubnormalPos));
      check ("ulp 1.0 = 2^~52", Real.== (FloatConst.ulp 1.0, p52));
      check ("ulp ~1.0 = 2^~52", Real.== (FloatConst.ulp ~1.0, p52));
      check ("ulp 1.5 = 2^~52", Real.== (FloatConst.ulp 1.5, p52));
      check ("ulp 2.0 = 2^~51", Real.== (FloatConst.ulp 2.0, 2.0 * p52));
      check ("ulp 0.5 = 2^~53", Real.== (FloatConst.ulp 0.5, p53));
      check ("ulp maxFinite = 2^971",
        Real.isFinite (FloatConst.ulp FloatConst.maxFinite)
        andalso Real.== (FloatConst.maxFinite - FloatConst.ulp FloatConst.maxFinite,
                         Real.nextAfter (FloatConst.maxFinite, 0.0)));
      Expect.raises ("ulp NaN raises MathError.Domain", isDomainError,
        fn () => FloatConst.ulp nan);
      Expect.raises ("ulp +inf raises MathError.Domain", isDomainError,
        fn () => FloatConst.ulp posInf);
      Expect.raises ("ulp -inf raises MathError.Domain", isDomainError,
        fn () => FloatConst.ulp negInf)
    end

  (* ---- 2. DotAcc scalar building blocks ---- *)

  fun testTwoSumTwoProd () =
    let
      val (s1, e1) = DotAcc.twoSum (1.0, pow2 ~53)
      val (s2, e2) = DotAcc.twoSum (1.0e16, 1.0)
      val (s3, e3) = DotAcc.twoSum (1.0, 1.0e16)
      val a = 1.0 + pow2 ~27
      val b = 1.0 - pow2 ~27
      val (p1, pe1) = DotAcc.twoProd (a, b)
      val (p2, pe2) = DotAcc.twoProd (1.0e200, 1.0e~200)
      val (p3, pe3) = DotAcc.twoProd (1.0e~200, 1.0e200)
      val (p4, pe4) = DotAcc.twoProd (1.0e300, 1.0e~300)
      val (p5, pe5) = DotAcc.twoProd (0.0, 1.0e300)
      val (p6, pe6) = DotAcc.twoProd (FloatConst.pi, FloatConst.e)
    in
      check ("twoSum(1, 2^~53) exact",
        Real.== (s1, 1.0) andalso Real.== (e1, pow2 ~53));
      check ("twoSum(1e16, 1) exact",
        Real.== (s2, 1.0e16) andalso Real.== (e2, 1.0));
      check ("twoSum commutative",
        Real.== (s2, s3) andalso Real.== (e2, e3));
      check ("twoProd((1+2^~27), (1-2^~27)) recovers exact ~2^~54 error",
        Real.== (p1, 1.0) andalso Real.== (pe1, ~(pow2 ~54)));
      check ("twoProd(1e200, 1e~200) finite and avoids Dekker overflow",
        Real.isFinite p2 andalso Real.isFinite pe2 andalso approx (1.0e~15, p2 + pe2, 1.0));
      check ("twoProd(1e~200, 1e200) symmetric",
        Real.== (p2, p3) andalso Real.== (pe2, pe3));
      check ("twoProd(1e300, 1e~300) finite and avoids Dekker overflow",
        Real.isFinite p4 andalso Real.isFinite pe4 andalso approx (1.0e~15, p4 + pe4, 1.0));
      check ("twoProd(0, 1e300) = (0, 0)",
        Real.== (p5, 0.0) andalso Real.== (pe5, 0.0));
      check ("twoProd(pi, e) error bounded by 0.5 ulp(p)",
        Real.isFinite p6 andalso Real.isFinite pe6
        andalso Real.abs pe6 <= 0.5 * FloatConst.ulp p6)
    end

  (* ---- 3. DotAcc summation (sum2, sumK, sumExact) ---- *)

  fun testSummation () =
    let
      val empty = RealVector.fromList []
      val v1 = RealVector.fromList [1.0e16, 1.0, ~1.0e16]
      val v2 = RealVector.fromList [1.0e100, 1.0, ~1.0e100, 1.0e~100, ~1.0]
      (* Exact half-ULP tie-breaking around 1.0 (ulp(1.0) = 2^~52, half = 2^~53):
         1 + 2^~53 + 2^~106 > 1 + half -> rounds UP to 1 + 2^~52.
         1 + 2^~53 - 2^~106 < 1 + half -> rounds DOWN to 1.0.
         1 + 2^~53 (exact tie, even LSB) -> rounds to even 1.0. *)
      val tieUp = RealVector.fromList [1.0, pow2 ~53, pow2 ~106]
      val tieDown = RealVector.fromList [1.0, pow2 ~53, ~(pow2 ~106)]
      val tieExact = RealVector.fromList [1.0, pow2 ~53]
      (* Odd LSB tie: (1 + 2^~52) + 2^~53 is exact halfway between odd and even -> rounds UP to 1 + 2*2^~52 *)
      val tieOdd = RealVector.fromList [1.0 + pow2 ~52, pow2 ~53]
      (* Intermediate overflow resilience *)
      val ovf1 = RealVector.fromList [1.0e308, 1.0e308, ~1.0e308]
      val ovf2 = RealVector.fromList [1.0e308, 1.0e308, ~1.0e308, ~1.0e308, 1.0e~300]
      (* Multi-tier cancellation: 2^120 + 2^60 + 1 + 2^~60 - 2^120 - 2^60 - 1 = 2^~60 *)
      val tier4 = RealVector.fromList [
        pow2 120, pow2 60, 1.0, pow2 ~60, ~(pow2 120), ~(pow2 60), ~1.0
      ]
    in
      check ("sum2 empty = 0", Real.== (DotAcc.sum2 empty, 0.0));
      check ("sumK(3, empty) = 0", Real.== (DotAcc.sumK (3, empty), 0.0));
      check ("sumExact empty = 0", Real.== (DotAcc.sumExact empty, 0.0));
      check ("sum2([1e16, 1, -1e16]) = 1", Real.== (DotAcc.sum2 v1, 1.0));
      check ("sumK(2, [1e16, 1, -1e16]) = 1", Real.== (DotAcc.sumK (2, v1), 1.0));
      check ("sumExact([1e16, 1, -1e16]) = 1", Real.== (DotAcc.sumExact v1, 1.0));
      check ("sumExact extreme cancellation [1e100, 1, -1e100, 1e-100, -1] = 1e-100",
        Real.== (DotAcc.sumExact v2, 1.0e~100));
      check ("sumExact half-ulp tie-break UP",
        Real.== (DotAcc.sumExact tieUp, 1.0 + pow2 ~52));
      check ("sumExact half-ulp tie-break DOWN",
        Real.== (DotAcc.sumExact tieDown, 1.0));
      check ("sumExact half-ulp tie-to-even (even LSB)",
        Real.== (DotAcc.sumExact tieExact, 1.0));
      check ("sumExact half-ulp tie-to-even (odd LSB)",
        Real.== (DotAcc.sumExact tieOdd, 1.0 + pow2 ~51));
      check ("sumExact intermediate overflow [1e308, 1e308, -1e308] = 1e308",
        Real.== (DotAcc.sumExact ovf1, 1.0e308));
      check ("sumExact intermediate overflow cancellation recovers 1e-300",
        Real.== (DotAcc.sumExact ovf2, 1.0e~300));
      check ("sumK(4, tier4) recovers 2^~60",
        Real.== (DotAcc.sumK (4, tier4), pow2 ~60));
      check ("sumExact(tier4) recovers 2^~60",
        Real.== (DotAcc.sumExact tier4, pow2 ~60));
      Expect.raises ("sumK(0, v) raises MathError.Domain", isDomainError,
        fn () => DotAcc.sumK (0, v1));
      Expect.raises ("sumK(~2, v) raises MathError.Domain", isDomainError,
        fn () => DotAcc.sumK (~2, v1))
    end

  (* ---- 4. DotAcc ill-conditioned inner products (cond >= 1e16 and >= 1e30) ---- *)

  fun testIllConditionedDot () =
    let
      (* A. Pure rounding-error signal: each pair has exact sum -2^-14 while fl(x*y) cancels to 0.
            Condition number = 32 * 2^40 / 2^-10 = 2^55 ~ 3.6e16. *)
      val p20 = pow2 20
      val aVal = (1.0 + pow2 ~27) * p20
      val bVal = (1.0 - pow2 ~27) * p20
      val xsPairs = RealVector.tabulate (32, fn i => if i mod 2 = 0 then aVal else ~p20)
      val ysPairs = RealVector.tabulate (32, fn i => if i mod 2 = 0 then bVal else p20)
      val exactPairs = ~(pow2 ~10)
      val naivePairs = naiveDot (xsPairs, ysPairs)
      val d2Pairs = DotAcc.dot2 (xsPairs, ysPairs)
      val dExactPairs = DotAcc.dotExact (xsPairs, ysPairs)

      (* B. Ogita-Rump-Oishi style ill-conditioned non-dyadic cancellation vector (cond ~ 2.5e17):
            50 pairs of full-53-bit transcendental values scaled by 1e8, interleaved with a known
            target delta = 1.375, and exact negated pairs in reversed order so naive dot loses
            ALL digits (~1e0..1e1 error). *)
      val nHalf = 50
      val delta = 1.375
      val us = Vector.tabulate (nHalf, fn k => Math.sin (Real.fromInt (k + 1) * 0.73) * 1.0e8)
      val vs = Vector.tabulate (nHalf, fn k => Math.cos (Real.fromInt (k + 1) * 1.19) * 1.0e8)
      val xsOgita = RealVector.tabulate (2 * nHalf + 1, fn i =>
        if i < nHalf then Vector.sub (us, i)
        else if i = nHalf then delta
        else ~(Vector.sub (us, 2 * nHalf - i)))
      val ysOgita = RealVector.tabulate (2 * nHalf + 1, fn i =>
        if i < nHalf then Vector.sub (vs, i)
        else if i = nHalf then 1.0
        else Vector.sub (vs, 2 * nHalf - i))
      val naiveOgita = naiveDot (xsOgita, ysOgita)
      val d2Ogita = DotAcc.dot2 (xsOgita, ysOgita)
      val dAdd2Ogita = DotAcc.dotAdd2 (2.5, xsOgita, ysOgita)
      val d3Ogita = DotAcc.dotK (3, xsOgita, ysOgita)
      val dExactOgita = DotAcc.dotExact (xsOgita, ysOgita)

      (* C. Extreme condition number >= 1e39 (3-tier cancellation):
            2^110 + 2^54 + 2^-20 - 2^110 - 2^54 = 2^-20, cond ~ 2.7e39. *)
      val xsCond39 = RealVector.fromList [pow2 55, pow2 27, pow2 ~20, ~(pow2 55), ~(pow2 27)]
      val ysCond39 = RealVector.fromList [pow2 55, pow2 27, 1.0, pow2 55, pow2 27]
      val exactCond39 = pow2 ~20
      val d3Cond39 = DotAcc.dotK (3, xsCond39, ysCond39)
      val dExactCond39 = DotAcc.dotExact (xsCond39, ysCond39)

      (* D. Extreme condition number >= 1e54 (4-tier cancellation):
            2^120 + 2^60 + 1 + 2^-60 - 2^120 - 2^60 - 1 = 2^-60, cond ~ 3e54. *)
      val xsCond54 = RealVector.fromList [
        pow2 60, pow2 30, 1.0, pow2 ~30, ~(pow2 60), ~(pow2 30), ~1.0
      ]
      val ysCond54 = RealVector.fromList [
        pow2 60, pow2 30, 1.0, pow2 ~30, pow2 60, pow2 30, 1.0
      ]
      val exactCond54 = pow2 ~60
      val d4Cond54 = DotAcc.dotK (4, xsCond54, ysCond54)
      val dExactCond54 = DotAcc.dotExact (xsCond54, ysCond54)

      (* E. Empty and error cases *)
      val empty = RealVector.fromList []
      val v1 = RealVector.fromList [1.0, 2.0]
      val v2 = RealVector.fromList [1.0, 2.0, 3.0]
    in
      check ("naive dot loses all digits on twoProd cancellation vector",
        Real.== (naivePairs, 0.0));
      check ("dot2 recovers exact twoProd cancellation signal (cond 3.6e16)",
        Real.== (d2Pairs, exactPairs));
      check ("dotExact recovers exact twoProd cancellation signal (cond 3.6e16)",
        Real.== (dExactPairs, exactPairs));
      check ("naive dot loses accuracy on Ogita cond ~2.5e17 vector",
        Real.abs (naiveOgita - delta) > 1.0e~2);
      check ("dot2 achieves ~15+ digits on Ogita cond ~2.5e17 vector",
        approx (1.0e~13, d2Ogita, delta));
      check ("dotAdd2(2.5, ...) adds initial accumulator accurately",
        approx (1.0e~13, dAdd2Ogita, 2.5 + delta));
      check ("dotK(3, ...) achieves full machine accuracy on Ogita vector",
        approx (1.0e~15, d3Ogita, delta));
      check ("dotExact achieves exact 1.375 on Ogita cond ~2.5e17 vector",
        Real.== (dExactOgita, delta));
      check ("dotK(3, ...) recovers 2^~20 at cond ~2.7e39",
        Real.== (d3Cond39, exactCond39));
      check ("dotExact recovers 2^~20 at cond ~2.7e39",
        Real.== (dExactCond39, exactCond39));
      check ("dotK(4, ...) recovers 2^~60 at cond ~3e54",
        Real.== (d4Cond54, exactCond54));
      check ("dotExact recovers 2^~60 at cond ~3e54",
        Real.== (dExactCond54, exactCond54));
      check ("dot2 empty = 0", Real.== (DotAcc.dot2 (empty, empty), 0.0));
      check ("dotAdd2(3.5, empty, empty) = 3.5",
        Real.== (DotAcc.dotAdd2 (3.5, empty, empty), 3.5));
      check ("dotExact empty = 0", Real.== (DotAcc.dotExact (empty, empty), 0.0));
      Expect.raises ("dot2 length mismatch raises DimensionMismatch", isDimError,
        fn () => DotAcc.dot2 (v1, v2));
      Expect.raises ("dotAdd2 length mismatch raises DimensionMismatch", isDimError,
        fn () => DotAcc.dotAdd2 (0.0, v1, v2));
      Expect.raises ("dotK length mismatch raises DimensionMismatch", isDimError,
        fn () => DotAcc.dotK (2, v1, v2));
      Expect.raises ("dotK(0, ...) raises Domain", isDomainError,
        fn () => DotAcc.dotK (0, v1, v1));
      Expect.raises ("dotExact length mismatch raises DimensionMismatch", isDimError,
        fn () => DotAcc.dotExact (v1, v2))
    end

  (* ---- 5. DotAcc complex summation and inner products ---- *)

  fun testComplexDotAcc () =
    let
      val cSumVec = Vector.fromList [
        Complex.rect (1.0e16, ~1.0e16),
        Complex.rect (1.5, 2.25),
        Complex.rect (~1.0e16, 1.0e16)
      ]
      val s = DotAcc.complexSum2 cSumVec

      (* Basic Hermitian vs unconjugated check:
         z = [1 + 2i, 3 - 4i], w = [5 + 6i, 7 + 8i]
         unconjugated: (1+2i)(5+6i) + (3-4i)(7+8i)
           = (5 - 12 + (6 + 10)i) + (21 + 32 + (24 - 28)i) = 46 + 12i
         Hermitian: (1-2i)(5+6i) + (3+4i)(7+8i)
           = (5 + 12 + (6 - 10)i) + (21 - 32 + (24 + 28)i) = 6 + 48i *)
      val zs1 = Vector.fromList [Complex.rect (1.0, 2.0), Complex.rect (3.0, ~4.0)]
      val ws1 = Vector.fromList [Complex.rect (5.0, 6.0), Complex.rect (7.0, 8.0)]
      val dUnconj = DotAcc.complexDot2 (zs1, ws1)
      val dConj = DotAcc.complexDotConj2 (zs1, ws1)
      val dExact1 = DotAcc.complexDotExact (zs1, ws1)

      (* Ill-conditioned complex cancellation (cond ~ 1e16+):
         z = [1e8 + 1e8i, 2 - 3i, -1e8 - 1e8i]
         w = [1e8 - 1e8i, 4 + 5i, 1e8 - 1e8i]
         Exact unconjugated:
           (1e8+1e8i)(1e8-1e8i) + (2-3i)(4+5i) + (-1e8-1e8i)(1e8-1e8i)
           = 2e16 + (23 - 2i) - 2e16 = 23 - 2i
         Exact Hermitian (conj(z) * w):
           (1e8-1e8i)(1e8-1e8i) + (2+3i)(4+5i) + (-1e8+1e8i)(1e8-1e8i)
           = -2e16i + (-7 + 22i) + 2e16i = -7 + 22i *)
      val zsIll = Vector.fromList [
        Complex.rect (1.0e8, 1.0e8),
        Complex.rect (2.0, ~3.0),
        Complex.rect (~1.0e8, ~1.0e8)
      ]
      val wsIll = Vector.fromList [
        Complex.rect (1.0e8, ~1.0e8),
        Complex.rect (4.0, 5.0),
        Complex.rect (1.0e8, ~1.0e8)
      ]
      val cDot2Ill = DotAcc.complexDot2 (zsIll, wsIll)
      val cDotConj2Ill = DotAcc.complexDotConj2 (zsIll, wsIll)
      val cDotExactIll = DotAcc.complexDotExact (zsIll, wsIll)

      (* 3-tier ill-conditioned complex dot (cond ~ 1e39) testing complexDotExact *)
      val zsExt = Vector.fromList [
        Complex.rect (pow2 55, pow2 55),
        Complex.rect (pow2 27, ~(pow2 27)),
        Complex.rect (pow2 ~20, pow2 ~19),
        Complex.rect (~(pow2 55), ~(pow2 55)),
        Complex.rect (~(pow2 27), pow2 27)
      ]
      val wsExt = Vector.fromList [
        Complex.rect (pow2 55, 0.0),
        Complex.rect (pow2 27, 0.0),
        Complex.rect (1.0, 0.0),
        Complex.rect (pow2 55, 0.0),
        Complex.rect (pow2 27, 0.0)
      ]
      val cDotExactExt = DotAcc.complexDotExact (zsExt, wsExt)
      val shortZ = Vector.fromList [Complex.one]
    in
      check ("complexSum2 cancels 1e16",
        cApprox (0.0, s, Complex.rect (1.5, 2.25)));
      check ("complexDot2 basic = 46 + 12i",
        cApprox (1.0e~12, dUnconj, Complex.rect (46.0, 12.0)));
      check ("complexDotConj2 basic = 6 + 48i",
        cApprox (1.0e~12, dConj, Complex.rect (6.0, 48.0)));
      check ("complexDotExact basic = 46 + 12i",
        cApprox (0.0, dExact1, Complex.rect (46.0, 12.0)));
      check ("complexDot2 ill-conditioned = 23 - 2i",
        cApprox (1.0e~12, cDot2Ill, Complex.rect (23.0, ~2.0)));
      check ("complexDotConj2 ill-conditioned = -7 + 22i",
        cApprox (1.0e~12, cDotConj2Ill, Complex.rect (~7.0, 22.0)));
      check ("complexDotExact ill-conditioned = 23 - 2i",
        cApprox (0.0, cDotExactIll, Complex.rect (23.0, ~2.0)));
      check ("complexDotExact extreme cond ~1e39",
        Real.== (#re cDotExactExt, pow2 ~20) andalso Real.== (#im cDotExactExt, pow2 ~19));
      Expect.raises ("complexDot2 mismatch raises DimensionMismatch", isDimError,
        fn () => DotAcc.complexDot2 (zs1, shortZ));
      Expect.raises ("complexDotConj2 mismatch raises DimensionMismatch", isDimError,
        fn () => DotAcc.complexDotConj2 (zs1, shortZ));
      Expect.raises ("complexDotExact mismatch raises DimensionMismatch", isDimError,
        fn () => DotAcc.complexDotExact (zs1, shortZ))
    end

  (* ---- 6. Complex.expm1, Complex.log1p, Complex.hypot ---- *)

  fun testComplexExtras () =
    let
      (* expm1 *)
      val eZero = Complex.expm1 Complex.zero
      val zSmall = Complex.rect (1.0e~15, 1.0e~15)
      val eSmall = Complex.expm1 zSmall
      (* exp(i*y) - 1 = (-2*sin^2(y/2)) + i*sin(y).
         For y = 1e-12: Re = -5e-25, Im = 1e-12. Naive cos(y) - 1 gives 0.0! *)
      val ePureIm = Complex.expm1 (Complex.rect (0.0, 1.0e~12))
      val eRealNeg = Complex.expm1 (Complex.rect (~1.0e~14, 0.0))
      val eGeneral = Complex.expm1 (Complex.rect (1.2, ~0.7))
      val eGeneralRef = Complex.sub (Complex.exp (Complex.rect (1.2, ~0.7)), Complex.one)
      val eNegInf = Complex.expm1 (Complex.rect (~1.0 / 0.0, 1.0))

      (* log1p *)
      val lZero = Complex.log1p Complex.zero
      val lSmall = Complex.log1p zSmall
      (* Near the unit circle |1 + z| = 1: let x = -1e-8, y = sqrt(2e-8 - 1e-16)
         so 2x + x^2 + y^2 = 0 -> exact Re(log1p(z)) = 0!
         Now add tiny perturbation dx = 1e-14 so exact Re ~ 1e-14. *)
      val xCirc = ~1.0e~8
      val yCirc = Math.sqrt (2.0e~8 - 1.0e~16)
      val lCirc = Complex.log1p (Complex.rect (xCirc, yCirc))
      (* Large z overflow-safe *)
      val lHuge = Complex.log1p (Complex.rect (1.0e200, 1.0e200))
      val lHugeRefRe = 200.0 * FloatConst.ln10 + 0.5 * FloatConst.ln2
      (* Roundtrips on small z *)
      val zRt = Complex.rect (~3.0e~12, 7.0e~12)
      val rt1 = Complex.log1p (Complex.expm1 zRt)
      val rt2 = Complex.expm1 (Complex.log1p zRt)
      (* Branch cut: log1p(-2 + 0i) = i*pi *)
      val lCut = Complex.log1p (Complex.rect (~2.0, 0.0))

      (* hypot *)
      val h1 = Complex.hypot (Complex.rect (3.0, 4.0), Complex.zero)
      val h2 = Complex.hypot (Complex.rect (1.0, 2.0), Complex.rect (2.0, 4.0))
      val hBig = Complex.hypot (Complex.rect (3.0e300, 4.0e300), Complex.rect (0.0, 0.0))
      val hTiny = Complex.hypot (Complex.rect (3.0e~315, 4.0e~315), Complex.zero)
      val hInf = Complex.hypot (Complex.rect (1.0 / 0.0, 0.0), Complex.rect (0.0 / 0.0, 0.0))
      val hZero = Complex.hypot (Complex.zero, Complex.zero)
    in
      check ("expm1(0) = 0", cApprox (0.0, eZero, Complex.zero));
      check ("expm1(1e-15 + 1e-15i) accurate without cancellation",
        relApprox (1.0e~14, #re eSmall, 1.0e~15)
        andalso relApprox (1.0e~14, #im eSmall, 1.0e~15));
      check ("expm1(1e-12i) real part = -5e-25 without cancellation",
        Real.abs (#re ePureIm - (~5.0e~25)) <= 1.0e~38
        andalso Real.abs (#im ePureIm - 1.0e~12) <= 1.0e~26);
      check ("expm1(-1e-14) accurate",
        Real.abs (#re eRealNeg - (~1.0e~14 + 0.5e~28)) <= 1.0e~28
        andalso Real.== (#im eRealNeg, 0.0));
      check ("expm1(1.2 - 0.7i) matches exp(z) - 1",
        cApprox (1.0e~14, eGeneral, eGeneralRef));
      check ("expm1(-inf + i) = -1 + 0i",
        Real.== (#re eNegInf, ~1.0) andalso Real.== (#im eNegInf, 0.0));

      check ("log1p(0) = 0", cApprox (0.0, lZero, Complex.zero));
      check ("log1p(1e-15 + 1e-15i) accurate without cancellation",
        relApprox (1.0e~14, #re lSmall, 1.0e~15)
        andalso relApprox (1.0e~14, #im lSmall, 1.0e~15));
      check ("log1p on unit circle |1+z|=1 has Re ~ 0",
        Real.abs (#re lCirc) <= 1.0e~15
        andalso relApprox (1.0e~13, #im lCirc, Math.atan2 (yCirc, 1.0 + xCirc)));
      check ("log1p(1e200 + 1e200i) overflow-safe",
        approx (1.0e~12, #re lHuge, lHugeRefRe)
        andalso approx (1.0e~14, #im lHuge, FloatConst.pi / 4.0));
      check ("log1p(expm1(z)) = z for small z",
        Real.abs (#re rt1 - #re zRt) <= 1.0e~26
        andalso Real.abs (#im rt1 - #im zRt) <= 1.0e~26);
      check ("expm1(log1p(z)) = z for small z",
        Real.abs (#re rt2 - #re zRt) <= 1.0e~26
        andalso Real.abs (#im rt2 - #im zRt) <= 1.0e~26);
      check ("log1p(-2 + 0i) = 0 + pi*i",
        approx (1.0e~14, #re lCut, 0.0) andalso approx (1.0e~14, #im lCut, FloatConst.pi));

      check ("hypot(3+4i, 0) = 5", approx (1.0e~14, h1, 5.0));
      check ("hypot(1+2i, 2+4i) = 5", approx (1.0e~14, h2, 5.0));
      check ("hypot(3e300+4e300i, 0) = 5e300 overflow-safe",
        relApprox (1.0e~14, hBig, 5.0e300));
      check ("hypot(3e-315+4e-315i, 0) = 5e-315 underflow-safe",
        Real.abs (hTiny - 5.0e~315) <= 1.0e~320);
      check ("hypot(inf, nan) = +inf",
        not (Real.isFinite hInf) andalso not (Real.isNan hInf) andalso hInf > 0.0);
      check ("hypot(0, 0) = 0", Real.== (hZero, 0.0))
    end

  (* ---- 7. Spline.PeriodicCubic and Spline.integrate ---- *)

  fun testPeriodicSplineAndIntegrate () =
    let
      (* A. PeriodicCubic on smooth periodic function f(x) = 2 + sin(2*pi*x) + 0.5*cos(4*pi*x)
            on [0, 1] with non-uniform knots. *)
      val xsNonUnif = RealVector.fromList [
        0.0, 0.05, 0.13, 0.21, 0.30, 0.38, 0.49, 0.57, 0.68, 0.77, 0.85, 0.93, 1.0
      ]
      fun fPer x =
        2.0 + Math.sin (FloatConst.twoPi * x) + 0.5 * Math.cos (4.0 * FloatConst.pi * x)
      val ysNonUnif = RealVector.tabulate (RealVector.length xsNonUnif, fn i =>
        if i = RealVector.length xsNonUnif - 1 then fPer 0.0
        else fPer (RealVector.sub (xsNonUnif, i)))
      val sPer = Spline.fit Spline.PeriodicCubic (xsNonUnif, ysNonUnif)

      (* Periodic continuity at endpoints: s(0)=s(1), s'(0)=s'(1), s''(0)=s''(1) *)
      val v0 = Spline.eval (sPer, 0.0)
      val v1 = Spline.eval (sPer, 1.0)
      val d0 = Spline.deriv (sPer, 0.0)
      val d1 = Spline.deriv (sPer, 1.0)
      val dd0 = Spline.secondDeriv (sPer, 0.0)
      val dd1 = Spline.secondDeriv (sPer, 1.0)

      (* Periodic wrapping outside [0, 1] *)
      val wrap1 = Spline.eval (sPer, 0.33)
      val wrap2 = Spline.eval (sPer, 2.33)
      val wrap3 = Spline.eval (sPer, ~1.67)

      (* Minimal knot counts n = 2 and n = 3 *)
      val sPer2 = Spline.fit Spline.PeriodicCubic (
        RealVector.fromList [0.0, 1.0],
        RealVector.fromList [3.5, 3.5])
      val sPer3 = Spline.fit Spline.PeriodicCubic (
        RealVector.fromList [0.0, 0.4, 1.0],
        RealVector.fromList [1.0, 2.5, 1.0])

      (* Exact integral of periodic spline over full period [0, 1] and multi-period [0.25, 3.25] *)
      val intPer1 = Spline.integrate (sPer, 0.0, 1.0)
      val intPer3 = Spline.integrate (sPer, 0.25, 3.25)
      val intPerPart = Spline.integrate (sPer, 0.2, 2.7)
      val intPerSplit =
        Spline.integrate (sPer, 0.2, 1.0)
        + Spline.integrate (sPer, 0.0, 1.0)
        + Spline.integrate (sPer, 0.0, 0.7)

      (* B. Exact integration of cubic polynomial p(x) = 2x^3 - 3x^2 + 4x - 1
            P(x) = 0.5*x^4 - x^3 + 2*x^2 - x
            NotAKnotCubic reproduces any cubic polynomial EXACTLY. *)
      fun poly x = ((2.0 * x - 3.0) * x + 4.0) * x - 1.0
      fun polyAntideriv x = (((0.5 * x - 1.0) * x + 2.0) * x - 1.0) * x
      val xsCubic = RealVector.fromList [~2.0, ~0.7, 0.1, 1.2, 2.5, 4.0]
      val ysCubic = RealVector.tabulate (RealVector.length xsCubic, fn i =>
        poly (RealVector.sub (xsCubic, i)))
      val sCubic = Spline.fit Spline.NotAKnotCubic (xsCubic, ysCubic)
      val intFull = Spline.integrate (sCubic, ~2.0, 4.0)
      val intSub = Spline.integrate (sCubic, ~0.5, 2.1)
      val intSingle = Spline.integrate (sCubic, 0.2, 0.9)
      val intTiny = Spline.integrate (sCubic, 1.5, 1.5 + 1.0e~7)
      val intRev = Spline.integrate (sCubic, 2.1, ~0.5)
      val intZero = Spline.integrate (sCubic, 1.2, 1.2)
      val intExtrap = Spline.integrate (sCubic, ~3.0, 5.0)
      val nan = 0.0 / 0.0
      val inf = 1.0 / 0.0
    in
      check ("PeriodicCubic C0 continuity s(0) = s(1)", approx (1.0e~13, v0, v1));
      check ("PeriodicCubic C1 continuity s'(0) = s'(1)", approx (1.0e~12, d0, d1));
      check ("PeriodicCubic C2 continuity s''(0) = s''(1)", approx (1.0e~11, dd0, dd1));
      check ("PeriodicCubic accurately interpolates smooth periodic function",
        approx (1.0e~2, Spline.eval (sPer, 0.25), fPer 0.25));
      check ("PeriodicCubic wraps eval periodically (+2)", approx (1.0e~13, wrap1, wrap2));
      check ("PeriodicCubic wraps eval periodically (-2)", approx (1.0e~13, wrap1, wrap3));
      check ("PeriodicCubic n=2 constant spline",
        approx (1.0e~13, Spline.eval (sPer2, 0.37), 3.5)
        andalso approx (1.0e~13, Spline.deriv (sPer2, 0.37), 0.0));
      check ("PeriodicCubic n=3 C2 continuity across endpoints",
        approx (1.0e~12, Spline.deriv (sPer3, 0.0), Spline.deriv (sPer3, 1.0))
        andalso approx (1.0e~11, Spline.secondDeriv (sPer3, 0.0), Spline.secondDeriv (sPer3, 1.0)));
      check ("PeriodicCubic integrate over [0, 1] approximates exact 2.0",
        approx (1.0e~2, intPer1, 2.0));
      check ("PeriodicCubic integrate over 3 periods [0.25, 3.25] = 3 * int[0, 1]",
        approx (1.0e~12, intPer3, 3.0 * intPer1));
      check ("PeriodicCubic integrate multi-period additivity",
        approx (1.0e~12, intPerPart, intPerSplit));
      Expect.raises ("PeriodicCubic rejects mismatched endpoint values", isDomainError,
        fn () => Spline.fit Spline.PeriodicCubic (
          RealVector.fromList [0.0, 0.5, 1.0],
          RealVector.fromList [1.0, 2.0, 1.5]));

      check ("Spline.integrate exact on cubic polynomial full domain",
        approx (1.0e~11, intFull, polyAntideriv 4.0 - polyAntideriv ~2.0));
      check ("Spline.integrate exact on cubic sub-interval",
        approx (1.0e~12, intSub, polyAntideriv 2.1 - polyAntideriv ~0.5));
      check ("Spline.integrate exact on single segment",
        approx (1.0e~13, intSingle, polyAntideriv 0.9 - polyAntideriv 0.2));
      check ("Spline.integrate accurate on tiny interval [1.5, 1.5 + 1e-7]",
        relApprox (1.0e~12, intTiny, polyAntideriv (1.5 + 1.0e~7) - polyAntideriv 1.5));
      check ("Spline.integrate antisymmetric under reversed bounds",
        approx (1.0e~13, intRev, ~intSub));
      check ("Spline.integrate zero on empty interval [a, a]",
        Real.== (intZero, 0.0));
      check ("Spline.integrate exact on extrapolated cubic bounds [-3, 5]",
        approx (1.0e~10, intExtrap, polyAntideriv 5.0 - polyAntideriv ~3.0));
      Expect.raises ("Spline.integrate raises Domain on NaN bound", isDomainError,
        fn () => Spline.integrate (sCubic, nan, 1.0));
      Expect.raises ("Spline.integrate raises Domain on Inf bound", isDomainError,
        fn () => Spline.integrate (sCubic, 0.0, inf))
    end

  val tests =
    Test.describe "math/float/const_dot"
      [Test.it "float-const-math" testFloatConstMath,
       Test.it "float-const-machine" testFloatConstMachine,
       Test.it "two-sum-two-prod" testTwoSumTwoProd,
       Test.it "summation" testSummation,
       Test.it "ill-conditioned-dot" testIllConditionedDot,
       Test.it "complex-dot-acc" testComplexDotAcc,
       Test.it "complex-expm1-log1p-hypot" testComplexExtras,
       Test.it "periodic-spline-and-integrate" testPeriodicSplineAndIntegrate]
end

structure FloatConstDotTestsMain =
  Main (struct val name = "math/float/const_dot" val tests = FloatConstDotTests.tests end)
val () = FloatConstDotTestsMain.main ()
