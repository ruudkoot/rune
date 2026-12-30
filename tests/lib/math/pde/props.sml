(* libraries: test/unit test/property random math/float tensor sparse fft geom2d mesh math/diffeq math/pde *)
(* QuickCheck property laws for `lib/math/pde`:
   1. Exact mass conservation for periodic 1D hyperbolic conservation laws.
   2. Exact left/right reflection symmetry of 1D Euler Riemann solver.
   3. Exact agreement between 2D FFT/DST Fast Helmholtz and Stone SIP across random parameters.
   4. Exact degree-2 polynomial reproduction by P2 triangular FEM on arbitrary quadratics.
   5. Black-Scholes put-call parity and American early-exercise dominance across random markets. *)
structure PdePropsTests =
struct
  val pi = 3.14159265358979323846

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

  (* Law 1: Periodic 1D hyperbolic conservation laws conserve total mass across fluxes & reconstructions *)
  fun lawHyperbolicMassConservation () =
    let
      val gen = Gen.triple (Gen.intRange (1, 5), Gen.intRange (~20, 20), Gen.intRange (0, 2))
      fun show (k, amp, mode) = "k=" ^ Int.toString k ^ " amp=" ^ Int.toString amp ^ " mode=" ^ Int.toString mode
      val burgers : PdeHyperbolic.conservation_law = {
        numVars = 1,
        flux = fn u => let val x = RealVector.sub (u, 0) in RealVector.fromList [0.5 * x * x] end,
        maxWaveSpeed = fn u => Real.abs (RealVector.sub (u, 0)),
        roeFlux = NONE, osherFlux = NONE, hllcFlux = NONE, source = NONE, diffusion = NONE
      }
    in
      runProp ("hyperbolic-mass-conservation", 20,
        Prop.forAllGen (gen, show) (fn (k, ampi, mode) =>
          let
            val amp = Real.fromInt ampi / 10.0
            val (flx, recM) =
              case mode of
                0 => (PdeHyperbolic.Roe, PdeHyperbolic.Muscl PdeHyperbolic.VanLeer)
              | 1 => (PdeHyperbolic.Hll, PdeHyperbolic.Weno5)
              | _ => (PdeHyperbolic.LaxFriedrichs, PdeHyperbolic.Muscl PdeHyperbolic.Minmod)
            val s = PdeHyperbolic.solve {
              fluxScheme = flx, reconstruction = recM, integrator = PdeHyperbolic.SspRk3,
              cfl = 0.4, fixedDt = NONE, entropyFix = 1.0e~2, rtol = 1.0e~6, atol = 1.0e~8,
              limits = SOME PdeLimits.strict
            } {
              law = burgers, xMin = 0.0, xMax = 1.0, nx = 24, t0 = 0.0, t1 = 0.08,
              u0 = fn x => RealVector.fromList [0.5 + amp * Math.sin (2.0 * pi * Real.fromInt k * x)],
              leftBc = PdeHyperbolic.Periodic, rightBc = PdeHyperbolic.Periodic
            }
          in
            Prop.holds (approx (1.0e~11, RealVector.sub (#initialMass s, 0), RealVector.sub (#finalMass s, 0)))
          end))
    end

  (* Law 2: Exact Euler Riemann reflection symmetry *)
  fun lawEulerRiemannSymmetry () =
    let
      val genPos = Gen.intRange (2, 25)
      val genVel = Gen.intRange (~10, 10)
      val gen = Gen.pair (Gen.triple (genPos, genVel, genPos), Gen.triple (genPos, genVel, genPos))
      fun show ((r1, u1, p1), (r2, u2, p2)) =
        "L=(" ^ Int.toString r1 ^ "," ^ Int.toString u1 ^ "," ^ Int.toString p1 ^ ") R=("
        ^ Int.toString r2 ^ "," ^ Int.toString u2 ^ "," ^ Int.toString p2 ^ ")"
    in
      runProp ("euler-riemann-reflection-symmetry", 25,
        Prop.forAllGen (gen, show) (fn ((r1, u1, p1), (r2, u2, p2)) =>
          let
            val stL : PdeHyperbolic.euler_state = {rho = Real.fromInt r1 / 10.0, u = Real.fromInt u1 / 10.0, p = Real.fromInt p1 / 10.0}
            val stR : PdeHyperbolic.euler_state = {rho = Real.fromInt r2 / 10.0, u = Real.fromInt u2 / 10.0, p = Real.fromInt p2 / 10.0}
            val mirL : PdeHyperbolic.euler_state = {rho = #rho stR, u = ~(#u stR), p = #p stR}
            val mirR : PdeHyperbolic.euler_state = {rho = #rho stL, u = ~(#u stL), p = #p stL}
            val s1 = PdeHyperbolic.solveEulerRiemann {gamma = 1.4, left = stL, right = stR}
            val s2 = PdeHyperbolic.solveEulerRiemann {gamma = 1.4, left = mirL, right = mirR}
            val q1 = (#sample s1) 0.35
            val q2 = (#sample s2) ~0.35
          in
            Prop.holds (
              approx (1.0e~10, #pStar s1, #pStar s2)
              andalso approx (1.0e~10, #uStar s1, ~(#uStar s2))
              andalso approx (1.0e~10, #rhoStarL s1, #rhoStarR s2)
              andalso approx (1.0e~10, #rho q1, #rho q2)
              andalso approx (1.0e~10, #u q1, ~(#u q2))
              andalso approx (1.0e~10, #p q1, #p q2))
          end))
    end

  (* Law 3: 2D Fast Poisson FFT/DST agrees with Stone SIP across random Helmholtz shifts & modes *)
  fun lawEllipticFastVsSip () =
    let
      val gen = Gen.triple (Gen.intRange (0, 30), Gen.intRange (1, 3), Gen.intRange (1, 3))
      fun show (li, mx, my) = "lam=" ^ Int.toString li ^ " mode=(" ^ Int.toString mx ^ "," ^ Int.toString my ^ ")"
    in
      runProp ("elliptic-2d-fft-vs-sip", 15,
        Prop.forAllGen (gen, show) (fn (li, mx, my) =>
          let
            val lam = Real.fromInt li / 5.0
            val n = 9
            val h = 1.0 / Real.fromInt (n - 1)
            fun fFn (x, y) = Math.sin (pi * Real.fromInt mx * x) * Math.sin (pi * Real.fromInt my * y)
            val rhsTen = Tensor.tabulate TensorDtype.f64 ([n, n], fn [j, i] =>
              fFn (Real.fromInt i * h, Real.fromInt j * h) | _ => 0.0)
            val rFft = PdeElliptic.solveFastPoisson2d {
              xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, nx = n, ny = n, lambda = lam,
              xBc = PdeElliptic.FastDirichlet, yBc = PdeElliptic.FastDirichlet,
              rhs = rhsTen, xMinVals = NONE, xMaxVals = NONE, yMinVals = NONE, yMaxVals = NONE,
              limits = SOME PdeLimits.strict
            }
            val rSip = PdeElliptic.solve2d {
              solver = PdeElliptic.StoneSip, preSmooth = 2, postSmooth = 2,
              tol = 1.0e~11, maxIter = 400, limits = SOME PdeLimits.strict
            } {
              xMin = 0.0, xMax = 1.0, yMin = 0.0, yMax = 1.0, nx = n, ny = n,
              a = fn _ => 1.0, bx = fn _ => 0.0, by = fn _ => 0.0, c = fn _ => lam, f = fFn,
              leftBc = PdeElliptic.Dirichlet2d (fn _ => 0.0), rightBc = PdeElliptic.Dirichlet2d (fn _ => 0.0),
              bottomBc = PdeElliptic.Dirichlet2d (fn _ => 0.0), topBc = PdeElliptic.Dirichlet2d (fn _ => 0.0)
            }
            val va = Tensor.toRealVector (#u rFft)
            val vb = Tensor.toRealVector (#u rSip)
            fun maxD (i, m) =
              if i >= RealVector.length va then m
              else let val d = Real.abs (RealVector.sub (va, i) - RealVector.sub (vb, i))
                   in maxD (i + 1, if d > m then d else m) end
          in
            Prop.holds (#converged rSip andalso maxD (0, 0.0) < 1.0e~8)
          end))
    end

  (* Law 4: P2 FEM reproduces arbitrary quadratic polynomials exactly to machine precision *)
  fun lawFemP2QuadraticExact () =
    let
      val pslg = Geom2dFemMesh.pslgFromPolygon {
        exterior = Vector.fromList [{x = 0.0, y = 0.0}, {x = 1.0, y = 0.0}, {x = 1.0, y = 1.0}, {x = 0.0, y = 1.0}],
        holes = Vector.fromList []
      }
      val mesh = Geom2dFemMesh.refineRuppert {
        minAngleDeg = 25.0, maxArea = SOME 0.15, sizing = NONE,
        maxVertices = 100, maxTriangles = 200, allowBoundarySplit = true
      } pslg
      val gc = Gen.intRange (~10, 10)
      val gen = Gen.pair (Gen.triple (gc, gc, gc), Gen.triple (gc, gc, gc))
      fun show ((a, b, c), (d, e, f)) =
        "q=(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ ","
        ^ Int.toString d ^ "," ^ Int.toString e ^ "," ^ Int.toString f ^ ")"
    in
      runProp ("fem-p2-exact-quadratic", 15,
        Prop.forAllGen (gen, show) (fn ((ai, bi, ci), (di, ei, fi)) =>
          let
            val a = Real.fromInt ai / 5.0  val b = Real.fromInt bi / 5.0  val c = Real.fromInt ci / 5.0
            val d = Real.fromInt di / 5.0  val e = Real.fromInt ei / 5.0  val f = Real.fromInt fi / 5.0
            fun uExact (p : Geom2d.point) =
              a + b * #x p + c * #y p + d * #x p * #x p + e * #x p * #y p + f * #y p * #y p
            (* -Delta u + 2 u = -(2d + 2f) + 2 u *)
            val sol = PdeFem2d.solveElliptic {
              order = Geom2dFemMesh.P2, quadDegree = 6, solver = PdeFem2d.FemDirect,
              tol = 1.0e~11, maxIter = 200, limits = SOME PdeLimits.strict
            } mesh {
              diffusion = fn _ => PdeFem2d.isotropic 1.0,
              convection = NONE,
              reaction = SOME (fn _ => 2.0),
              source = fn p => ~(2.0 * d + 2.0 * f) + 2.0 * uExact p,
              bcForMarker = fn mk => if mk <> 0 then SOME (PdeFem2d.FemDirichlet uExact) else NONE
            }
            val err = PdeFem2d.l2Error sol uExact
          in
            Prop.holds (err < 1.0e~11)
          end))
    end

  (* Law 5: Black-Scholes put-call parity & American early-exercise dominance *)
  fun lawBlackScholesParityAndAmerican () =
    let
      val gen = Gen.triple (Gen.intRange (80, 120), Gen.intRange (1, 8), Gen.intRange (15, 45))
      fun show (si, ri, vi) = "S=" ^ Int.toString si ^ " r%=" ^ Int.toString ri ^ " vol%=" ^ Int.toString vi
      val opts : PdeBlackScholes.pde_options = {
        scheme = PdeBlackScholes.CrankNicolsonRannacher,
        numSpot = 120, numTime = 80, sMaxFactor = 4.0,
        psorOmega = 1.3, psorTol = 1.0e~9, psorMaxIter = 1500, limits = SOME PdeLimits.strict
      }
    in
      runProp ("black-scholes-parity-and-american", 15,
        Prop.forAllGen (gen, show) (fn (si, ri, vi) =>
          let
            val mkt : PdeBlackScholes.market_params = {
              spot = Real.fromInt si, strike = 100.0, maturity = 1.0,
              rate = Real.fromInt ri / 100.0, dividend = 0.0, volatility = Real.fromInt vi / 100.0
            }
            val cAn = PdeBlackScholes.analytic {kind = PdeBlackScholes.Call, barrier = PdeBlackScholes.NoBarrier, params = mkt}
            val pAn = PdeBlackScholes.analytic {kind = PdeBlackScholes.Put, barrier = PdeBlackScholes.NoBarrier, params = mkt}
            val pAmer = PdeBlackScholes.solvePde opts {
              kind = PdeBlackScholes.Put, style = PdeBlackScholes.American,
              barrier = PdeBlackScholes.NoBarrier, params = mkt
            }
            val parity = #spot mkt - #strike mkt * Math.exp (~(#rate mkt * #maturity mkt))
            val intrinsic = Real.max (#strike mkt - #spot mkt, 0.0)
          in
            Prop.holds (
              approx (1.0e~11, #price cAn - #price pAn, parity)
              andalso #price pAmer >= #price pAn - 0.02
              andalso #price pAmer >= intrinsic - 1.0e~6)
          end))
    end

  val tests =
    Test.describe "math/pde/props"
      [Test.it "law-hyperbolic-mass-conservation" lawHyperbolicMassConservation,
       Test.it "law-euler-riemann-symmetry" lawEulerRiemannSymmetry,
       Test.it "law-elliptic-fast-vs-sip" lawEllipticFastVsSip,
       Test.it "law-fem-p2-quadratic-exact" lawFemP2QuadraticExact,
       Test.it "law-black-scholes-parity-and-american" lawBlackScholesParityAndAmerican]
end

structure PdePropsTestsMain =
  Main (struct val name = "math/pde/props" val tests = PdePropsTests.tests end)
val () = PdePropsTestsMain.main ()
