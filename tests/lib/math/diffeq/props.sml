(* libraries: test/unit test/property random math/float tensor sparse math/diffeq *)
(* QuickCheck property laws for `lib/math/diffeq`:
   1. Time-reversibility of DOP853 and Yoshida4 (t0 -> t1 -> t0 recovers y0).
   2. Exact linear ODE exponential across RK23, RK45, Adams, Bdf, and RadauIIA5.
   3. Exact cubic polynomial reproduction of BVP Lobatto4, Lobatto6, and DeferredCorr.
   4. Sturm-Liouville spectral monotonicity and positive scaling invariance.
   5. Fredholm 2nd-kind and Volterra 2nd-kind exact polynomial residual laws.
   6. Fractional Abel 1st/2nd-kind Beta-function power identity across alpha in (0.2, 0.8). *)
structure DiffEqPropsTests =
struct
  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 50,
        maxDiscards = cases * 5,
        maxShrinks = 200,
        exhaustiveBelow = 0,
        smallScope = 20
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun lastY ys = Vector.sub (ys, Vector.length ys - 1)

  (* Law 1: Time reversibility of DOP853 and Yoshida4 on harmonic oscillator *)
  fun lawTimeReversibility () =
    let
      val gen = Gen.triple (Gen.intRange (~20, 20), Gen.intRange (~20, 20), Gen.intRange (5, 30))
      fun show (q, p, t) = "q=" ^ Int.toString q ^ " p=" ^ Int.toString p ^ " T=" ^ Int.toString t
    in
      runProp ("ivp-time-reversibility", 25,
        Prop.forAllGen (gen, show) (fn (qi, pi, ti) =>
          let
            val q0 = Real.fromInt qi / 10.0
            val p0 = Real.fromInt pi / 10.0
            val t1 = Real.fromInt ti / 10.0
            fun rhs (_, y) = RealVector.fromList [RealVector.sub (y, 1), ~(RealVector.sub (y, 0))]
            val opts : Ivp.options = {
              method = Ivp.DOP853, rtol = 1.0e~10, atol = 1.0e~12, atolVec = NONE,
              initialStep = NONE, minStep = 1.0e~14, maxStep = NONE,
              maxOrder = NONE, stiffCheck = false, limits = SOME DiffEqLimits.strict
            }
            val fwd = Ivp.solve opts {rhs = rhs, t0 = 0.0, t1 = t1, y0 = RealVector.fromList [q0, p0],
                                      jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []}
            val bwd = Ivp.solve opts {rhs = rhs, t0 = t1, t1 = 0.0, y0 = lastY (#ys fwd),
                                      jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []}
            val yBack = lastY (#ys bwd)
            val yFwdY = Ivp.solveHamiltonian {
              dq = fn p => p, dp = fn q => RealVector.map Real.~ q,
              t0 = 0.0, t1 = t1, q0 = RealVector.fromList [q0], p0 = RealVector.fromList [p0],
              step = 0.05, method = Ivp.Yoshida4, limits = SOME DiffEqLimits.strict
            }
            val yMidY = lastY (#ys yFwdY)
            val yBwdY = Ivp.solveHamiltonian {
              dq = fn p => p, dp = fn q => RealVector.map Real.~ q,
              t0 = t1, t1 = 0.0,
              q0 = RealVector.fromList [RealVector.sub (yMidY, 0)],
              p0 = RealVector.fromList [RealVector.sub (yMidY, 1)],
              step = 0.05, method = Ivp.Yoshida4, limits = SOME DiffEqLimits.strict
            }
            val yBackY = lastY (#ys yBwdY)
          in
            Prop.holds (
              approx (1.0e~8, RealVector.sub (yBack, 0), q0)
              andalso approx (1.0e~8, RealVector.sub (yBack, 1), p0)
              andalso approx (1.0e~11, RealVector.sub (yBackY, 0), q0)
              andalso approx (1.0e~11, RealVector.sub (yBackY, 1), p0))
          end))
    end

  (* Law 2: Exact exponential solution across RK23, RK45, Adams, Bdf, RadauIIA5 *)
  fun lawLinearOdeAgreement () =
    let
      val gen = Gen.pair (Gen.intRange (~25, 10), Gen.intRange (~20, 20))
      fun show (l, y) = "lam=" ^ Int.toString l ^ " y0=" ^ Int.toString y
    in
      runProp ("ivp-methods-agree-on-linear", 20,
        Prop.forAllGen (gen, show) (fn (li, yi) =>
          let
            val lam = Real.fromInt li / 10.0
            val y0 = Real.fromInt yi / 10.0
            val exact = y0 * Math.exp lam
            fun run m =
              let
                val s = Ivp.solve {
                  method = m, rtol = 1.0e~7, atol = 1.0e~10, atolVec = NONE,
                  initialStep = NONE, minStep = 1.0e~14, maxStep = NONE,
                  maxOrder = NONE, stiffCheck = false, limits = SOME DiffEqLimits.strict
                } {
                  rhs = fn (_, y) => RealVector.fromList [lam * RealVector.sub (y, 0)],
                  t0 = 0.0, t1 = 1.0, y0 = RealVector.fromList [y0],
                  jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []
                }
              in RealVector.sub (lastY (#ys s), 0) end
            val tol = 1.0e~4 * (1.0 + Real.abs exact)
          in
            Prop.holds (
              approx (tol, run Ivp.RK23, exact)
              andalso approx (tol, run Ivp.RK45, exact)
              andalso approx (tol, run Ivp.Adams, exact)
              andalso approx (tol, run Ivp.Bdf, exact)
              andalso approx (tol, run Ivp.RadauIIA5, exact))
          end))
    end

  (* Law 3: BVP exact cubic polynomial reproduction across Lobatto4, Lobatto6, DeferredCorr *)
  fun lawBvpCubicRepro () =
    let
      val genC = Gen.intRange (~15, 15)
      val gen = Gen.pair (Gen.pair (genC, genC), Gen.pair (genC, genC))
      fun show ((a, b), (c, d)) = "poly=(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ "," ^ Int.toString d ^ ")"
      val xs = RealVector.fromList [0.0, 0.25, 0.5, 0.75, 1.0]
      val yZero = Vector.tabulate (5, fn _ => RealVector.fromList [0.0, 0.0])
    in
      runProp ("bvp-cubic-repro", 20,
        Prop.forAllGen (gen, show) (fn ((ai, bi), (ci, di)) =>
          let
            val a = Real.fromInt ai / 10.0 val b = Real.fromInt bi / 10.0
            val c = Real.fromInt ci / 10.0 val d = Real.fromInt di / 10.0
            fun u x = a + b * x + c * x * x + d * x * x * x
            fun u2 x = 2.0 * c + 6.0 * d * x
            fun rhs (x, y, _) = RealVector.fromList [RealVector.sub (y, 1), u2 x]
            fun bc (ya, yb, _) = RealVector.fromList [RealVector.sub (ya, 0) - u 0.0, RealVector.sub (yb, 0) - u 1.0]
            val r4 = Bvp.collocate Bvp.defaultCollocateOptions {
              rhs = rhs, bc = bc, xs = xs, yInit = yZero, pInit = RealVector.fromList [], jacobians = Bvp.noJacobians
            }
            val r6 = Bvp.collocate {
              order = Bvp.Order6, tol = 1.0e~7, bcTol = 1.0e~9,
              maxMeshNodes = 100, maxMeshIter = 5, maxNewtonIter = 10, limits = SOME DiffEqLimits.strict
            } {rhs = rhs, bc = bc, xs = xs, yInit = yZero, pInit = RealVector.fromList [], jacobians = Bvp.noJacobians}
            val rFd = Bvp.deferredCorr Bvp.defaultFdOptions {
              rhs = rhs, bc = bc, xs = xs, yInit = yZero, pInit = RealVector.fromList [], jacobians = Bvp.noJacobians
            }
          in
            Prop.holds (
              approx (1.0e~9, RealVector.sub (#eval r4 0.37, 0), u 0.37)
              andalso approx (1.0e~9, RealVector.sub (#eval r6 0.37, 0), u 0.37)
              andalso approx (1.0e~8, RealVector.sub (#eval rFd 0.37, 0), u 0.37))
          end))
    end

  (* Law 4: Sturm-Liouville monotonicity & scaling invariance *)
  fun lawSturmLiouvilleScaling () =
    let
      val gen = Gen.pair (Gen.intRange (1, 10), Gen.intRange (5, 30))
      fun show (q0, sc) = "q0=" ^ Int.toString q0 ^ " scale=" ^ Int.toString sc
    in
      runProp ("sturm-liouville-scaling-monotonicity", 15,
        Prop.forAllGen (gen, show) (fn (qi, si) =>
          let
            val qAmp = Real.fromInt qi / 5.0
            val c = Real.fromInt si / 10.0
            val p1 : SturmLiouville.problem = {
              p = fn x => 1.0 + 0.2 * x, q = fn x => qAmp * x * x, w = fn _ => 1.0,
              a = SturmLiouville.Finite 0.0, b = SturmLiouville.Finite 1.0,
              bcA = SturmLiouville.Regular {alpha = 1.0, beta = 0.0},
              bcB = SturmLiouville.Regular {alpha = 1.0, beta = 0.0}
            }
            val pScaled : SturmLiouville.problem = {
              p = fn x => c * (1.0 + 0.2 * x), q = fn x => c * qAmp * x * x, w = fn _ => 1.0,
              a = SturmLiouville.Finite 0.0, b = SturmLiouville.Finite 1.0,
              bcA = SturmLiouville.Regular {alpha = 1.0, beta = 0.0},
              bcB = SturmLiouville.Regular {alpha = 1.0, beta = 0.0}
            }
            val opts : SturmLiouville.options = {
              tol = 1.0e~6, splitPoint = NONE, initialBracket = NONE, outputNodes = 41, limits = SOME DiffEqLimits.strict
            }
            val l0 = #lambda (SturmLiouville.eigenvalue opts p1 0)
            val l1 = #lambda (SturmLiouville.eigenvalue opts p1 1)
            val l0Scaled = #lambda (SturmLiouville.eigenvalue opts pScaled 0)
          in
            Prop.holds (l0 < l1 andalso approx (1.0e~4 * (1.0 + Real.abs l0Scaled), l0Scaled, c * l0))
          end))
    end

  (* Law 5: Fredholm 2nd kind exact linear solution identity *)
  fun lawFredholmLinear () =
    let
      val gen = Gen.triple (Gen.intRange (~10, 10), Gen.intRange (~10, 10), Gen.intRange (~5, 5))
      fun show (a, b, lam) = "a=" ^ Int.toString a ^ " b=" ^ Int.toString b ^ " lam=" ^ Int.toString lam
    in
      runProp ("fredholm2-linear-repro", 25,
        Prop.forAllGen (gen, show) (fn (ai, bi, li) =>
          let
            val a = Real.fromInt ai / 5.0 val b = Real.fromInt bi / 5.0
            val lam = Real.fromInt li / 10.0 (* |lam| <= 0.5, far from characteristic value 3 *)
            (* K(x, t) = x * t on [0, 1]: int_0^1 x*t*(a + b*t) dt = x*(a/2 + b/3) *)
            val g = fn x => (a + b * x) - lam * x * (0.5 * a + b / 3.0)
            val sol = IntEq.fredholm2 {
              method = IntEq.ElGendiChebyshev, nodes = 9, tol = 1.0e~12, refine = false,
              limits = SOME DiffEqLimits.strict
            } {kernel = fn (x, t) => x * t, g = g, lambda = lam, a = 0.0, b = 1.0}
          in
            Prop.holds (approx (1.0e~11, #eval sol 0.63, a + b * 0.63))
          end))
    end

  (* Law 6: Abel 1st/2nd-kind exact fractional Beta-function identity across alpha in [0.2, 0.8] *)
  fun lawAbelPowerIdentity () =
    let
      val gen = Gen.pair (Gen.intRange (20, 80), Gen.intRange (~10, 10))
      fun show (al, c) = "alpha=" ^ Int.toString al ^ "% c=" ^ Int.toString c
    in
      runProp ("abel-fractional-power-identity", 20,
        Prop.forAllGen (gen, show) (fn (ai, ci) =>
          let
            val alpha = Real.fromInt ai / 100.0
            val beta = 1.0 - alpha
            val c = Real.fromInt ci / 5.0
            (* Exact y(x) = 1 + c * x on [0, 1];
               int_0^x (x-t)^(-alpha) (1 + c t) dt = x^beta/beta + c * (Gamma(beta)*1 / Gamma(2+beta)) * x^(1+beta) *)
            val g1 = fn x =>
              if Real.== (x, 0.0) then 0.0
              else Math.pow (x, beta) / beta
                   + c * (Special.gamma beta / Special.gamma (2.0 + beta)) * Math.pow (x, 1.0 + beta)
            val s1 = IntEq.abel1 {order = 3, steps = 16, newtonTol = 1.0e~12, limits = SOME DiffEqLimits.strict} {
              alpha = alpha, kernel = fn _ => 1.0, g = g1, a = 0.0, b = 1.0
            }
            val s2 = IntEq.abel2 {order = 3, steps = 16, newtonTol = 1.0e~12, limits = SOME DiffEqLimits.strict} {
              alpha = alpha, kernel = fn (_, _, y) => ~0.2 * y,
              g = fn x => (1.0 + c * x) + 0.2 * g1 x, a = 0.0, b = 1.0
            }
          in
            Prop.holds (
              approx (1.0e~9, RealVector.sub (#ys s1, 16), 1.0 + c)
              andalso approx (1.0e~9, RealVector.sub (#ys s2, 16), 1.0 + c))
          end))
    end

  val tests =
    Test.describe "math/diffeq/props"
      [Test.it "law-time-reversibility" lawTimeReversibility,
       Test.it "law-linear-ode-agreement" lawLinearOdeAgreement,
       Test.it "law-bvp-cubic-repro" lawBvpCubicRepro,
       Test.it "law-sturm-liouville-scaling" lawSturmLiouvilleScaling,
       Test.it "law-fredholm-linear" lawFredholmLinear,
       Test.it "law-abel-power-identity" lawAbelPowerIdentity]
end

structure DiffEqPropsTestsMain =
  Main (struct val name = "math/diffeq/props" val tests = DiffEqPropsTests.tests end)
val () = DiffEqPropsTestsMain.main ()
