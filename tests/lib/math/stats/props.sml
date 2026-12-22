(* libraries: test/unit test/property random unicode math/float math/stats *)
(* QuickCheck property laws for lib/math/float and lib/math/stats:
   1. Complex multiplicative inverse z * (1 / z) = 1 across wide scales.
   2. LinAlg solveLu residual < 1e-11 and leastSquaresQr orthogonality A^T r = 0.
   3. Spline MonotonePchip zero overshoot & monotonicity on non-decreasing data.
   4. Dist cdf (quantile p) = p across all 10 continuous families.
   5. Stats.quantile R1..R9 monotonicity in p and affine equivariance Q(aX+b) = aQ(X)+b.
   6. Ode.solveIvp linear ODE y' = lambda*y matches y0*exp(lambda*t) within rtol. *)
structure MathPropsTests =
struct
  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  (* Law 1: Complex.mul (z, Complex.divide (one, z)) = one across wide exponent scales *)
  fun lawComplexInverse () =
    let
      val gen = Gen.triple (Gen.intRange (~500, 500), Gen.intRange (~500, 500), Gen.intRange (~180, 180))
      fun show (a, b, e) = "a=" ^ Int.toString a ^ " b=" ^ Int.toString b ^ " exp=" ^ Int.toString e
    in
      runProp ("math-complex-inverse", 120,
        Prop.forAllGen (gen, show) (fn (a, b, e) =>
          let
            val ar = if a = 0 andalso b = 0 then 1.0 else Real.fromInt a / 100.0
            val br = Real.fromInt b / 100.0
            val scale = Math.pow (10.0, Real.fromInt e)
            val z = Complex.rect (ar * scale, br * scale)
            val inv = Complex.divide (Complex.one, z)
            val prod = Complex.mul (z, inv)
          in
            Prop.holds (approx (1.0e~12, #re prod, 1.0) andalso approx (1.0e~12, #im prod, 0.0))
          end))
    end

  (* Law 2: LinAlg.solveLu & leastSquaresQr residual and orthogonality *)
  fun lawLinAlgResiduals () =
    let
      val gen = Gen.pair (Gen.intRange (2, 6), Gen.intRange (1, 10000))
      fun show (n, seed) = "n=" ^ Int.toString n ^ " seed=" ^ Int.toString seed
    in
      runProp ("math-linalg-residuals", 80,
        Prop.forAllGen (gen, show) (fn (n, seed) =>
          let
            fun entry (i, j) =
              let
                val h = ((seed * 31 + i * 97 + j * 53 + 17) mod 201) - 100
                val base = Real.fromInt h / 100.0
              in
                if i = j then base + Real.fromInt (n + 2) else base
              end
            val a = LinAlg.tabulate (n, n, entry)
            val b = Vector.tabulate (n, fn i => Real.fromInt (((seed + i * 41) mod 201) - 100) / 25.0)
            val x = LinAlg.solveLu (a, b)
            val ax = LinAlg.matVec (a, x)
            val luOk =
              List.all (fn i => approx (1.0e~11, Vector.sub (ax, i), Vector.sub (b, i)))
                       (List.tabulate (n, fn i => i))

            val m = n + 4
            val xMat = LinAlg.tabulate (m, n, fn (i, j) =>
              if i < n andalso i = j then 3.0
              else Real.fromInt (((seed * 19 + i * 73 + j * 29) mod 101) - 50) / 50.0)
            val yVec = Vector.tabulate (m, fn i => Real.fromInt (((seed + i * 61) mod 101) - 50) / 10.0)
            val qr = LinAlg.leastSquaresQr (xMat, yVec)
            val atr = LinAlg.matVec (LinAlg.transpose xMat, #residuals qr)
            val qrOk =
              List.all (fn j => approx (1.0e~10, Vector.sub (atr, j), 0.0))
                       (List.tabulate (n, fn j => j))
          in
            Prop.holds (luOk andalso qrOk)
          end))
    end

  (* Law 3: Spline MonotonePchip zero overshoot on monotone non-decreasing data *)
  fun lawSplinePchipMonotone () =
    let
      val gen = Gen.pair (Gen.intRange (3, 12), Gen.intRange (1, 10000))
      fun show (n, seed) = "n=" ^ Int.toString n ^ " seed=" ^ Int.toString seed
    in
      runProp ("math-pchip-monotone", 80,
        Prop.forAllGen (gen, show) (fn (n, seed) =>
          let
            fun build (i, curX, curY, accX, accY) =
              if i >= n then (Vector.fromList (List.rev accX), Vector.fromList (List.rev accY))
              else
                let
                  val dx = 0.2 + Real.fromInt ((seed + i * 37) mod 20) * 0.1
                  val dy = Real.fromInt ((seed + i * 59) mod 5) * 0.5
                  val nx = curX + dx
                  val ny = curY + dy
                in
                  build (i + 1, nx, ny, nx :: accX, ny :: accY)
                end
            val (xs, ys) = build (0, 0.0, 0.0, [], [])
            val sp = Spline.fit Spline.MonotonePchip (xs, ys)
            val pts = Spline.sample (sp, 80)
            val yMin = Vector.sub (ys, 0)
            val yMax = Vector.sub (ys, n - 1)
            val bounded =
              Vector.all (fn (_, y) => y >= yMin - 1.0e~12 andalso y <= yMax + 1.0e~12) pts
            val nonDec =
              List.all (fn i => #2 (Vector.sub (pts, i)) <= #2 (Vector.sub (pts, i + 1)) + 1.0e~11)
                       (List.tabulate (79, fn i => i))
          in
            Prop.holds (bounded andalso nonDec)
          end))
    end

  (* Law 4: Dist.cdf d (Dist.quantile d p) = p across all 10 families *)
  fun lawDistCdfQuantileInverse () =
    let
      val gen = Gen.pair (Gen.intRange (0, 9), Gen.intRange (1, 999))
      fun show (fam, pm) = "family=" ^ Int.toString fam ^ " p=" ^ Real.toString (Real.fromInt pm / 1000.0)
      fun familyOf idx =
        case idx of
          0 => Dist.Normal {mu = ~1.5, sigma = 2.3}
        | 1 => Dist.Uniform {a = ~4.0, b = 6.0}
        | 2 => Dist.StudentT {df = 4.5}
        | 3 => Dist.ChiSquare {df = 6.0}
        | 4 => Dist.FisherF {df1 = 4.0, df2 = 9.0}
        | 5 => Dist.Exponential {rate = 1.7}
        | 6 => Dist.GammaDist {shape = 2.5, rate = 1.2}
        | 7 => Dist.BetaDist {alpha = 1.8, beta = 3.2}
        | 8 => Dist.LogNormal {muLog = 0.2, sigmaLog = 0.6}
        | _ => Dist.Weibull {shape = 1.6, scale = 2.5}
    in
      runProp ("math-dist-cdf-quantile", 120,
        Prop.forAllGen (gen, show) (fn (fam, pm) =>
          let
            val d = familyOf fam
            val p = Real.fromInt pm / 1000.0
            val x = Dist.quantile d p
            val c = Dist.cdf d x
          in
            Prop.holds (approx (1.0e~11, c, p))
          end))
    end

  (* Law 5: Stats.quantile R1..R9 monotonicity in p and affine equivariance *)
  fun lawQuantileMonotoneAffine () =
    let
      val gen = Gen.triple (Gen.intRange (0, 8), Gen.intRange (3, 25), Gen.intRange (1, 10000))
      fun show (ri, n, seed) =
        "R" ^ Int.toString (ri + 1) ^ " n=" ^ Int.toString n ^ " seed=" ^ Int.toString seed
      fun qtOf k =
        case k of
          0 => Stats.R1 | 1 => Stats.R2 | 2 => Stats.R3
        | 3 => Stats.R4 | 4 => Stats.R5 | 5 => Stats.R6
        | 6 => Stats.R7 | 7 => Stats.R8 | _ => Stats.R9
    in
      runProp ("math-quantile-monotone-affine", 120,
        Prop.forAllGen (gen, show) (fn (ri, n, seed) =>
          let
            val qt = qtOf ri
            val xs = Vector.tabulate (n, fn i => Real.fromInt (((seed * 17 + i * 43) mod 401) - 200) / 10.0)
            val a = 0.5 + Real.fromInt (seed mod 10) * 0.3
            val b = Real.fromInt ((seed mod 21) - 10) * 1.25
            val xsAff = Vector.map (fn x => a * x + b) xs
            val ps = Vector.fromList [0.0, 0.1, 0.25, 0.5, 0.75, 0.9, 1.0]
            val qs = Stats.quantiles qt (xs, ps)
            val qsAff = Stats.quantiles qt (xsAff, ps)
            val mono =
              List.all (fn i => Vector.sub (qs, i) <= Vector.sub (qs, i + 1) + 1.0e~13)
                       (List.tabulate (6, fn i => i))
            val aff =
              List.all (fn i =>
                approx (1.0e~11, Vector.sub (qsAff, i), a * Vector.sub (qs, i) + b))
                (List.tabulate (7, fn i => i))
          in
            Prop.holds (mono andalso aff)
          end))
    end

  (* Law 6: Ode.solveIvp linear ODE y' = lambda*y matches y0*exp(lambda*t) *)
  fun lawOdeLinearExact () =
    let
      val gen = Gen.triple (Gen.intRange (0, 1), Gen.intRange (~30, 15), Gen.intRange (5, 25))
      fun show (mIdx, lam10, t10) =
        "method=" ^ Int.toString mIdx
        ^ " lam=" ^ Real.toString (Real.fromInt lam10 / 10.0)
        ^ " t=" ^ Real.toString (Real.fromInt t10 / 10.0)
    in
      runProp ("math-ode-linear", 60,
        Prop.forAllGen (gen, show) (fn (mIdx, lam10, t10) =>
          let
            val lam = Real.fromInt lam10 / 10.0
            val tEnd = Real.fromInt t10 / 10.0
            val m = if mIdx = 0 then Ode.DormandPrince45 else Ode.Rosenbrock23Stiff
            val opts : Ode.options = {
              method = m,
              rtol = 1.0e~6,
              atol = 1.0e~9,
              minStep = 1.0e~12,
              maxStep = NONE,
              initialStep = NONE,
              maxSteps = 20000
            }
            val sol = Ode.solveIvp opts {
              rhs = fn (_, y) => Vector.fromList [lam * Vector.sub (y, 0)],
              t0 = 0.0,
              t1 = tEnd,
              y0 = Vector.fromList [1.5]
            }
            val exact = 1.5 * Math.exp (lam * tEnd)
            val got = Vector.sub (#eval sol tEnd, 0)
            val tol = 1.0e~4 * Real.max (1.0, Real.abs exact)
          in
            Prop.holds (#status sol = Ode.Completed andalso approx (tol, got, exact))
          end))
    end

  (* Law 7: LinAlg.svd3x3 orthogonality, singular value ordering, reconstruction, and det3x3 product *)
  fun lawSvd3x3AndDet3x3 () =
    let
      val gen = Gen.pair (Gen.intRange (0, 3), Gen.intRange (1, 100000))
      fun show (kind, seed) = "kind=" ^ Int.toString kind ^ " seed=" ^ Int.toString seed

      fun entry (seed, k) =
        let
          val h = ((seed * 1103 + k * 7919 + 12345) mod 401) - 200
        in
          Real.fromInt h / 40.0
        end

      fun matToTuple3 (m : LinAlg.mat) =
        ((LinAlg.sub (m, 0, 0), LinAlg.sub (m, 0, 1), LinAlg.sub (m, 0, 2)),
         (LinAlg.sub (m, 1, 0), LinAlg.sub (m, 1, 1), LinAlg.sub (m, 1, 2)),
         (LinAlg.sub (m, 2, 0), LinAlg.sub (m, 2, 1), LinAlg.sub (m, 2, 2)))

      fun matApprox (eps, a : LinAlg.mat, b : LinAlg.mat) =
        List.all (fn i =>
          List.all (fn j => approx (eps, LinAlg.sub (a, i, j), LinAlg.sub (b, i, j))) [0, 1, 2])
          [0, 1, 2]
    in
      runProp ("math-svd3x3-det3x3", 80,
        Prop.forAllGen (gen, show) (fn (kind, seed) =>
          let
            val a =
              case kind of
                0 => LinAlg.tabulate (3, 3, fn (i, j) => entry (seed, i * 3 + j))
              | 1 =>
                  (* Rank 2: row 2 is linear combination of rows 0 and 1 *)
                  let
                    val r0 = Vector.tabulate (3, fn j => entry (seed, j))
                    val r1 = Vector.tabulate (3, fn j => entry (seed, 3 + j))
                    val c0 = entry (seed, 6)
                    val c1 = entry (seed, 7)
                    val r2 = Vector.tabulate (3, fn j => c0 * Vector.sub (r0, j) + c1 * Vector.sub (r1, j))
                  in
                    LinAlg.fromRows (Vector.fromList [r0, r1, r2])
                  end
              | 2 =>
                  (* Rank 1: outer product *)
                  let
                    val u = Vector.tabulate (3, fn i => entry (seed, i))
                    val v = Vector.tabulate (3, fn j => entry (seed, 3 + j))
                  in
                    LinAlg.tabulate (3, 3, fn (i, j) => Vector.sub (u, i) * Vector.sub (v, j))
                  end
              | _ =>
                  (* Near-zero / zero *)
                  if seed mod 3 = 0 then
                    LinAlg.tabulate (3, 3, fn _ => 0.0)
                  else
                    LinAlg.tabulate (3, 3, fn (i, j) => 1.0e~8 * entry (seed, i * 3 + j))

            val b = LinAlg.tabulate (3, 3, fn (i, j) => entry (seed + 777, i * 3 + j))
            val {u, s = (s1, s2, s3), vt} = LinAlg.svd3x3 a
            val sMat = LinAlg.fromRows (Vector.fromList [
              Vector.fromList [s1, 0.0, 0.0],
              Vector.fromList [0.0, s2, 0.0],
              Vector.fromList [0.0, 0.0, s3]
            ])
            val recon = LinAlg.matMul (LinAlg.matMul (u, sMat), vt)
            val scale =
              List.foldl (fn (i, mx) =>
                List.foldl (fn (j, mxx) => Real.max (mxx, Real.abs (LinAlg.sub (a, i, j)))) mx [0, 1, 2])
                1.0 [0, 1, 2]
            val id3 = LinAlg.identity 3
            val svdOk =
              s1 >= s2 andalso s2 >= s3 andalso s3 >= 0.0
              andalso matApprox (1.0e~11, LinAlg.matMul (LinAlg.transpose u, u), id3)
              andalso matApprox (1.0e~11, LinAlg.matMul (vt, LinAlg.transpose vt), id3)
              andalso matApprox (1.0e~11 * scale, recon, a)

            val detA = LinAlg.det3x3 (matToTuple3 a)
            val detB = LinAlg.det3x3 (matToTuple3 b)
            val detAB = LinAlg.det3x3 (matToTuple3 (LinAlg.matMul (a, b)))
            val detProdScale = Real.max (1.0, Real.abs detA * Real.abs detB)
            val detOk =
              approx (1.0e~11 * (scale * scale * scale), Real.abs detA, s1 * s2 * s3)
              andalso approx (1.0e~10 * detProdScale, detAB, detA * detB)
          in
            Prop.holds (svdOk andalso detOk)
          end))
    end

  (* Law 8: Optimize.lbfgs & Optimize.conjugateGradient find unique minimum of SPD quadratics
     and analytic gradients match central-difference numerical gradients *)
  fun lawOptimizeLbfgsAndCg () =
    let
      val gen = Gen.pair (Gen.intRange (2, 6), Gen.intRange (1, 10000))
      fun show (n, seed) = "n=" ^ Int.toString n ^ " seed=" ^ Int.toString seed
    in
      runProp ("math-optimize-lbfgs-cg", 40,
        Prop.forAllGen (gen, show) (fn (n, seed) =>
          let
            val weights = Vector.tabulate (n, fn i =>
              0.5 + Real.fromInt ((seed * 13 + i * 29) mod 50))
            val xStar = Vector.tabulate (n, fn i =>
              Real.fromInt (((seed * 31 + i * 47) mod 81) - 40) / 10.0)
            val x0 = Vector.tabulate (n, fn i =>
              Real.fromInt (((seed * 17 + i * 61) mod 81) - 40) / 10.0)

            fun obj (x : real vector) : real =
              let
                fun sum (i, acc) =
                  if i >= n then acc
                  else
                    let val d = Vector.sub (x, i) - Vector.sub (xStar, i)
                    in sum (i + 1, acc + 0.5 * Vector.sub (weights, i) * d * d) end
              in sum (0, 0.0) end

            fun grad (x : real vector) : real vector =
              Vector.tabulate (n, fn i =>
                Vector.sub (weights, i) * (Vector.sub (x, i) - Vector.sub (xStar, i)))

            val gAna = grad x0
            val gradMatchesFd =
              List.all (fn i =>
                let
                  val xi = Vector.sub (x0, i)
                  val h = 1.0e~6 * Real.max (1.0, Real.abs xi)
                  val xp = Vector.tabulate (n, fn j => if j = i then xi + h else Vector.sub (x0, j))
                  val xm = Vector.tabulate (n, fn j => if j = i then xi - h else Vector.sub (x0, j))
                  val fd = (obj xp - obj xm) / (2.0 * h)
                in
                  approx (1.0e~5 * Real.max (1.0, Real.abs (Vector.sub (gAna, i))), Vector.sub (gAna, i), fd)
                end)
                (List.tabulate (n, fn i => i))

            val resLbfgs = Optimize.lbfgs {
              objective = obj,
              grad = grad,
              initial = x0,
              historySize = 5,
              gradTol = 1.0e~9,
              stepTol = 1.0e~12,
              maxIter = 100
            }
            val resCg = Optimize.conjugateGradient {
              objective = obj,
              grad = grad,
              initial = x0,
              gradTol = 1.0e~8,
              maxIter = 200
            }
            fun closeToStar (v : real vector, eps : real) =
              List.all (fn i => approx (eps, Vector.sub (v, i), Vector.sub (xStar, i)))
                (List.tabulate (n, fn i => i))
          in
            Prop.holds (
              gradMatchesFd
              andalso #converged resLbfgs
              andalso closeToStar (#params resLbfgs, 1.0e~7)
              andalso #objective resLbfgs < 1.0e~14
              andalso #converged resCg
              andalso closeToStar (#params resCg, 1.0e~6)
              andalso #objective resCg < 1.0e~12)
          end))
    end

  val tests =
    Test.describe "math/stats/props"
      [Test.it "law-complex-inverse" lawComplexInverse,
       Test.it "law-linalg-residuals" lawLinAlgResiduals,
       Test.it "law-spline-pchip-monotone" lawSplinePchipMonotone,
       Test.it "law-dist-cdf-quantile" lawDistCdfQuantileInverse,
       Test.it "law-quantile-monotone-affine" lawQuantileMonotoneAffine,
       Test.it "law-ode-linear-exact" lawOdeLinearExact,
       Test.it "law-svd3x3-det3x3" lawSvd3x3AndDet3x3,
       Test.it "law-optimize-lbfgs-cg" lawOptimizeLbfgsAndCg]
end

structure MathPropsTestsMain =
  Main (struct val name = "math/stats/props" val tests = MathPropsTests.tests end)
val () = MathPropsTestsMain.main ()
