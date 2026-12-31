(* libraries: test/unit test/property random math/float tensor math/interp *)
(* QuickCheck property laws for `lib/math/interp`:
   1. Barycentric Lagrange & Floater-Hormann exact nodal interpolation & polynomial reproduction.
   2. 2D InterpGrid CubicSpline exact polynomial reproduction & box integral.
   3. 2D Renka Shepard & RBF exact nodal interpolation & linear reproduction.
   4. 1D BSplineFit exact polynomial reproduction & Fundamental Theorem of Calculus.
   5. ChebFit derivative/antiderivative & monomial roundtrip identities.
   6. MinimaxFit L1 and Linf strong LP duality vs FloatSimplex. *)
structure InterpPropsTests =
struct
  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 60,
        maxDiscards = cases * 5,
        maxShrinks = 500,
        exhaustiveBelow = 0,
        smallScope = 24
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  (* Law 1: Barycentric Lagrange & Floater-Hormann exact cubic reproduction *)
  fun law1dPolyRepro () =
    let
      val genC = Gen.intRange (~20, 20)
      val gen = Gen.pair (Gen.triple (genC, genC, genC), Gen.pair (genC, Gen.intRange (~100, 100)))
      fun show ((a, b, c), (d, q)) =
        "coeffs=(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ "," ^ Int.toString d ^ ") q=" ^ Int.toString q
    in
      runProp ("interp1d-cubic-repro", 60,
        Prop.forAllGen (gen, show) (fn ((ai, bi, ci), (di, qi)) =>
          let
            val a = Real.fromInt ai / 10.0
            val b = Real.fromInt bi / 10.0
            val c = Real.fromInt ci / 10.0
            val d = Real.fromInt di / 10.0
            fun p x = a + b * x + c * x * x + d * x * x * x
            fun dp x = b + 2.0 * c * x + 3.0 * d * x * x
            val xs = RealVector.fromList [~1.5, ~0.7, 0.0, 0.6, 1.3, 2.0]
            val ys = RealVector.map p xs
            val q = ~1.5 + 3.5 * (Real.fromInt (qi + 100) / 200.0)
            val bl = Interp1d.barycentricLagrange {xs = xs, ys = ys, limits = SOME InterpLimits.strict}
            val fh = Interp1d.barycentricRational {xs = xs, ys = ys, order = 3, limits = SOME InterpLimits.strict}
            val bs = Interp1d.bsplineInterp {xs = xs, ys = ys, degree = 3, bc = Interp1d.NotAKnot, limits = SOME InterpLimits.strict}
          in
            Prop.holds (
              approx (1.0e~9, Interp1d.eval (bl, q), p q)
              andalso approx (1.0e~8, Interp1d.deriv (bl, q), dp q)
              andalso approx (1.0e~9, Interp1d.eval (fh, q), p q)
              andalso approx (1.0e~9, Interp1d.eval (bs, q), p q)
              andalso approx (1.0e~8, Interp1d.deriv (bs, q), dp q))
          end))
    end

  (* Law 2: 2D InterpGrid CubicSpline exact reproduction & box integral *)
  fun lawGridCubicAndIntegral () =
    let
      val genC = Gen.intRange (~15, 15)
      val gen = Gen.pair (Gen.triple (genC, genC, genC), Gen.pair (genC, Gen.intRange (0, 100)))
      fun show ((a, b, c), (d, q)) =
        "grid=(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ "," ^ Int.toString d ^ ") q=" ^ Int.toString q
    in
      runProp ("grid-cubic-and-integral", 50,
        Prop.forAllGen (gen, show) (fn ((ai, bi, ci), (di, qi)) =>
          let
            val a = Real.fromInt ai / 10.0
            val b = Real.fromInt bi / 10.0
            val c = Real.fromInt ci / 10.0
            val d = Real.fromInt di / 10.0
            fun f (x, y) = a + b * x * y + c * x * x + d * y * y * y
            val ax = RealVector.fromList [0.0, 0.4, 1.0, 1.7, 2.0]
            val ay = RealVector.fromList [0.0, 0.3, 0.8, 1.4, 2.0]
            val zs = Tensor.tabulate TensorDtype.f64 ([5, 5], fn [i, j] =>
              f (RealVector.sub (ax, i), RealVector.sub (ay, j)) | _ => 0.0)
            val g = InterpGrid.bicubic {xs = ax, ys = ay, zs = zs, bounds = InterpGrid.BoundsError, limits = SOME InterpLimits.strict}
            val qx = 2.0 * Real.fromInt qi / 100.0
            val qy = 2.0 * Real.fromInt (100 - qi) / 100.0
            (* Exact integral over [0, 2] x [0, 2]:
               4a + b * 2 * 2 + c * (8/3) * 2 + d * 2 * 4 = 4a + 4b + (16/3)c + 8d *)
            val exactInt = 4.0 * a + 4.0 * b + (16.0 / 3.0) * c + 8.0 * d
            val gotInt = InterpGrid.integrate (g, RealVector.fromList [0.0, 0.0], RealVector.fromList [2.0, 2.0])
          in
            Prop.holds (
              approx (1.0e~9, InterpGrid.eval (g, RealVector.fromList [qx, qy]), f (qx, qy))
              andalso approx (1.0e~9, gotInt, exactInt))
          end))
    end

  (* Law 3: Scattered Shepard & RBF exact affine reproduction and nodal interpolation *)
  fun lawScatteredAffine () =
    let
      val genC = Gen.intRange (~20, 20)
      val gen = Gen.triple (genC, genC, genC)
      fun show (a, b, c) = "aff=(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ ")"
      val pts = Tensor.fromList TensorDtype.f64 ([9, 2], [
        0.0, 0.0,  1.0, 0.0,  0.0, 1.0,  1.0, 1.0,
        0.5, 0.5,  0.2, 0.8,  0.8, 0.25, 0.35, 0.15, 0.75, 0.85
      ])
    in
      runProp ("scattered-affine-repro", 40,
        Prop.forAllGen (gen, show) (fn (ai, bi, ci) =>
          let
            val a = Real.fromInt ai / 10.0
            val b = Real.fromInt bi / 10.0
            val c = Real.fromInt ci / 10.0
            fun f (x, y) = a + b * x + c * y
            val vals = RealVector.tabulate (9, fn i => f (Tensor.get (pts, [i, 0]), Tensor.get (pts, [i, 1])))
            val sh = InterpScattered.shepard {
              points = pts, values = vals, order = InterpScattered.ShepardQuadratic,
              nq = SOME 8, nw = SOME 8, limits = SOME InterpLimits.strict
            }
            val rbf = InterpScattered.rbf {
              points = pts, values = vals, kernel = InterpScattered.ThinPlateSpline,
              polyDegree = SOME 1, smoothing = 0.0, limits = SOME InterpLimits.strict
            }
            val ct = InterpScattered.cloughTocher2d {
              points = pts, values = vals, grads = NONE, fillValue = NONE, limits = SOME InterpLimits.strict
            }
            val q = RealVector.fromList [0.43, 0.58]
            val target = f (0.43, 0.58)
          in
            Prop.holds (
              approx (1.0e~9, InterpScattered.eval (sh, q), target)
              andalso approx (1.0e~9, InterpScattered.eval (rbf, q), target)
              andalso approx (1.0e~9, InterpScattered.eval (ct, q), target))
          end))
    end

  (* Law 4: BSplineFit 1D Fundamental Theorem of Calculus & polynomial reproduction *)
  fun lawBsplineFtc () =
    let
      val genC = Gen.intRange (~15, 15)
      val gen = Gen.pair (Gen.triple (genC, genC, genC), genC)
      fun show ((a, b, c), d) =
        "bs=(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ "," ^ Int.toString d ^ ")"
      val xs = RealVector.tabulate (17, fn i => Real.fromInt i * 0.25)
    in
      runProp ("bspline-fit-ftc", 50,
        Prop.forAllGen (gen, show) (fn ((ai, bi, ci), di) =>
          let
            val a = Real.fromInt ai / 10.0
            val b = Real.fromInt bi / 10.0
            val c = Real.fromInt ci / 10.0
            val d = Real.fromInt di / 10.0
            fun p x = a + b * x + c * x * x + d * x * x * x
            fun ant x = a * x + 0.5 * b * x * x + (c / 3.0) * x * x * x + 0.25 * d * x * x * x * x
            val ys = RealVector.map p xs
            val curve = BSplineFit.fitCurveLS {
              xs = xs, ys = ys, weights = NONE,
              interiorKnots = RealVector.fromList [1.0, 2.0, 3.0],
              degree = 3, lo = SOME 0.0, hi = SOME 4.0, extrap = NONE, limits = SOME InterpLimits.strict
            }
          in
            Prop.holds (
              BSplineFit.curveResidual curve < 1.0e~18
              andalso approx (1.0e~9, BSplineFit.evalCurve (curve, 1.73), p 1.73)
              andalso approx (1.0e~9, BSplineFit.integrateCurve (curve, 0.3, 3.6), ant 3.6 - ant 0.3))
          end))
    end

  (* Law 5: ChebFit deriv(antideriv(p)) = p and monomial roundtrip *)
  fun lawChebCalculusAndMonomial () =
    let
      val genC = Gen.intRange (~20, 20)
      val gen = Gen.pair (Gen.triple (genC, genC, genC), Gen.pair (genC, Gen.intRange (1, 10)))
      fun show ((c0, c1, c2), (c3, span)) =
        "cheb=(" ^ Int.toString c0 ^ "," ^ Int.toString c1 ^ "," ^ Int.toString c2 ^ "," ^ Int.toString c3 ^ ") span=" ^ Int.toString span
    in
      runProp ("cheb-calculus-monomial", 60,
        Prop.forAllGen (gen, show) (fn ((c0, c1, c2), (c3, span)) =>
          let
            val a = ~1.5
            val b = a + Real.fromInt span * 0.5
            val coeffs = RealVector.fromList [
              Real.fromInt c0 / 10.0, Real.fromInt c1 / 10.0,
              Real.fromInt c2 / 10.0, Real.fromInt c3 / 10.0
            ]
            val p = ChebFit.fromCoeffs1d {coeffs = coeffs, a = a, b = b}
            val back = ChebFit.deriv1d (ChebFit.antideriv1d (p, 2.5))
            val monoRound = ChebFit.fromMonomial {coeffs = ChebFit.toMonomial p, a = a, b = b}
            val xm = a + 0.37 * (b - a)
          in
            Prop.holds (
              approx (1.0e~10, ChebFit.eval1d (back, xm), ChebFit.eval1d (p, xm))
              andalso approx (1.0e~10, ChebFit.eval1d (monoRound, xm), ChebFit.eval1d (p, xm)))
          end))
    end

  (* Law 6: MinimaxFit L1 and Linf match exact FloatSimplex LP lower bounds *)
  fun lawMinimaxStrongDuality () =
    let
      val gen = Gen.intRange (1, 50000)
      fun show s = "seed=" ^ Int.toString s
    in
      runProp ("minimax-strong-duality", 30,
        Prop.forAllGen (gen, show) (fn seed =>
          let
            val rng0 = Random.fromSeed (Word64.fromInt seed)
            val (des, rng1) = Tensor.randUniform {low = ~2.0, high = 2.0} [8, 3] rng0
            val (yT, _) = Tensor.randUniform {low = ~5.0, high = 5.0} [8] rng1
            val rhs = Tensor.toRealVector yT
            val r1 = MinimaxFit.fitL1 {design = des, rhs = rhs, limits = SOME InterpLimits.strict}
            val lp1 = MinimaxFit.verifyOptimumL1 {design = des, rhs = rhs}
            val ri = MinimaxFit.fitLinf {design = des, rhs = rhs, limits = SOME InterpLimits.strict}
            val lpi = MinimaxFit.verifyOptimumLinf {design = des, rhs = rhs}
          in
            Prop.holds (
              approx (1.0e~6, #l1Norm r1, lp1)
              andalso approx (1.0e~6, #maxError ri, lpi))
          end))
    end

  val tests =
    Test.describe "math/interp/props"
      [Test.it "law-1d-poly-repro" law1dPolyRepro,
       Test.it "law-grid-cubic-and-integral" lawGridCubicAndIntegral,
       Test.it "law-scattered-affine" lawScatteredAffine,
       Test.it "law-bspline-ftc" lawBsplineFtc,
       Test.it "law-cheb-calculus-monomial" lawChebCalculusAndMonomial,
       Test.it "law-minimax-strong-duality" lawMinimaxStrongDuality]
end

structure InterpPropsTestsMain =
  Main (struct val name = "math/interp/props" val tests = InterpPropsTests.tests end)
val () = InterpPropsTestsMain.main ()
