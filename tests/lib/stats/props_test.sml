(* libraries: test/unit test/property collections random tensor math/float stats/core autograd stats *)
(* QuickCheck algebraic laws and invariance properties for lib/stats:
   1. Dist & StatsDist CDF monotonicity and quantile round-trip.
   2. Bijector.inverse o Bijector.forward = id across bijector families.
   3. OLS QR residual orthogonality (X^T r = 0) and decomposition (y = yhat + r).
   4. Quantile regression IPM primal-dual optimality (dualityGap <= 1e-9).
   5. StateSpace Kalman filter & RTS smoother missing-NaN covariance symmetry & PSD.
   6. StatsFormula depth/term limits & parse-toString round-trip invariants. *)
structure StatsPropsTests =
struct
  fun runProp (name : string, cases : int, smallScope : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 200,
        exhaustiveBelow = 0,
        smallScope = smallScope
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isSymPsd (m : Tensor.f64) : bool =
    let
      val mt = Tensor.transpose2d m
      val symOk = Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (m, mt)
      val {values, ...} = Lapack.eigh {uplo = Lapack.Lower}
        (Tensor.mul (Tensor.scalar TensorDtype.f64 0.5, Tensor.add (m, mt)))
      val psdOk = List.all (fn ev => Real.isFinite ev andalso ev >= ~1.0e~10) (Tensor.toList values)
    in
      symOk andalso psdOk
    end

  (* Law 1: Dist & StatsDist CDF monotonicity and quantile round-trip *)
  fun lawDistCdfMonotoneAndQuantile () =
    let
      val gen = Gen.triple (Gen.intRange (0, 6), Gen.intRange (10, 90), Gen.intRange (1, 10000))
      fun show (fIdx, pPct, seed) =
        "fam=" ^ Int.toString fIdx ^ " p=" ^ Int.toString pPct ^ " seed=" ^ Int.toString seed
    in
      runProp ("stats-dist-cdf-monotone-quantile", 35, 8,
        Prop.forAllGen (gen, show) (fn (fIdx, pPct, seed) =>
          let
            val p1 = Real.fromInt pPct / 100.0
            val p2 = Real.min (0.99, p1 + 0.05)
            val s1 = 0.5 + Real.fromInt (seed mod 5) * 0.4
            val s2 = 1.2 + Real.fromInt ((seed div 5) mod 5) * 0.5
          in
            case fIdx of
              0 =>
                let
                  val d = Dist.Normal {mu = Real.fromInt (seed mod 7) - 3.0, sigma = s1}
                  val q1 = Dist.quantile d p1
                  val q2 = Dist.quantile d p2
                in
                  Prop.holds (q1 <= q2 andalso approx (1.0e~10, Dist.cdf d q1, p1))
                end
            | 1 =>
                let
                  val d = Dist.GammaDist {shape = s1, rate = s2}
                  val q1 = Dist.quantile d p1
                  val q2 = Dist.quantile d p2
                in
                  Prop.holds (q1 <= q2 andalso approx (1.0e~9, Dist.cdf d q1, p1))
                end
            | 2 =>
                let
                  val d = Dist.BetaDist {alpha = s1 + 0.5, beta = s2}
                  val q1 = Dist.quantile d p1
                  val q2 = Dist.quantile d p2
                in
                  Prop.holds (q1 <= q2 andalso approx (1.0e~9, Dist.cdf d q1, p1))
                end
            | 3 =>
                let
                  val d = Dist.StudentT {df = 2.0 + s1}
                  val q1 = Dist.quantile d p1
                  val q2 = Dist.quantile d p2
                in
                  Prop.holds (q1 <= q2 andalso approx (1.0e~9, Dist.cdf d q1, p1))
                end
            | 4 =>
                let
                  val d = StatsDist.SkewNormal {loc = 0.0, scale = s1, alpha = 1.5}
                  val q1 = StatsDist.extQuantile d p1
                  val q2 = StatsDist.extQuantile d p2
                in
                  Prop.holds (q1 <= q2 andalso approx (1.0e~5, StatsDist.extCdf d q1, p1))
                end
            | 5 =>
                let
                  val d = StatsDist.LogLogistic {alpha = s1, beta = s2}
                  val q1 = StatsDist.extQuantile d p1
                  val q2 = StatsDist.extQuantile d p2
                in
                  Prop.holds (q1 <= q2 andalso approx (1.0e~10, StatsDist.extCdf d q1, p1))
                end
            | _ =>
                let
                  val d = StatsDist.GEV {loc = 0.0, scale = s1, shape = 0.15}
                  val q1 = StatsDist.extQuantile d p1
                  val q2 = StatsDist.extQuantile d p2
                in
                  Prop.holds (q1 <= q2 andalso approx (1.0e~10, StatsDist.extCdf d q1, p1))
                end
          end))
    end

  (* Law 2: Bijector.inverse o Bijector.forward = id *)
  fun lawBijectorInverse () =
    let
      val gen = Gen.pair (Gen.intRange (2, 5), Gen.intRange (1, 100000))
      fun show (k, seed) = "k=" ^ Int.toString k ^ " seed=" ^ Int.toString seed
    in
      runProp ("stats-bijector-inverse-forward", 24, 6,
        Prop.forAllGen (gen, show) (fn (k, seed) =>
          let
            val rng = Random.fromSeed (Word64.fromInt seed)
            fun randVec d = #1 (Tensor.randUniform {low = ~1.5, high = 1.5} [d] rng)
            val bijs = [
              Bijector.exp k,
              Bijector.lowerBounded (~2.0, k),
              Bijector.upperBounded (3.0, k),
              Bijector.interval (~1.0, 2.5, k),
              Bijector.stickBreaking k,
              Bijector.ordered k,
              Bijector.positiveOrdered k,
              Bijector.corrCholesky k,
              Bijector.choleskyCov k,
              Bijector.affine {
                shift = Tensor.full TensorDtype.f64 ([k], 0.5),
                scale = Tensor.full TensorDtype.f64 ([k], ~1.25)
              }
            ]
            val ok = List.all (fn b =>
              let
                val u = randVec (Bijector.unconstrainedDim b)
                val x = Bijector.forward b u
                val u2 = Bijector.inverse b x
              in
                Tensor.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false} (u, u2)
              end) bijs
          in
            Prop.holds ok
          end))
    end

  (* Law 3: OLS QR residual orthogonality (X^T r = 0) *)
  fun lawOlsQrOrthogonality () =
    let
      val gen = Gen.triple (Gen.intRange (10, 25), Gen.intRange (2, 5), Gen.intRange (1, 100000))
      fun show (n, p, seed) =
        "n=" ^ Int.toString n ^ " p=" ^ Int.toString p ^ " seed=" ^ Int.toString seed
    in
      runProp ("stats-ols-qr-orthogonality", 24, 6,
        Prop.forAllGen (gen, show) (fn (n, p, seed) =>
          let
            val rng0 = Random.fromSeed (Word64.fromInt seed)
            val (xRaw, rng1) = Tensor.randNormal {mean = 0.0, std = 1.0} [n, p - 1] rng0
            val (y, _) = Tensor.randNormal {mean = 0.0, std = 2.0} [n] rng1
            val x = Tensor.concat {axis = 1} [Tensor.ones TensorDtype.f64 [n, 1], xRaw]
            val fit = Regression.fitOls {
              x = x, y = y, weights = NONE, featureNames = NONE,
              covType = Regression.CovClassical, alpha = 0.05
            }
            val r = Regression.residuals fit
            val yhat = Regression.fittedValues fit
            val xtr = Blas.mv (Tensor.transpose2d x, r)
            val orthoOk = Tensor.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false}
              (xtr, Tensor.zeros TensorDtype.f64 [p])
            val decompOk = Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
              (y, Tensor.add (yhat, r))
          in
            Prop.holds (orthoOk andalso decompOk)
          end))
    end

  (* Law 4: Quantile regression IPM primal-dual gap <= 1e-9 *)
  fun lawQuantileDualityGap () =
    let
      val gen = Gen.triple (Gen.intRange (12, 24), Gen.intRange (15, 85), Gen.intRange (1, 100000))
      fun show (n, tauPct, seed) =
        "n=" ^ Int.toString n ^ " tauPct=" ^ Int.toString tauPct ^ " seed=" ^ Int.toString seed
    in
      runProp ("stats-quantile-duality-gap", 16, 4,
        Prop.forAllGen (gen, show) (fn (n, tauPct, seed) =>
          let
            val tau = Real.fromInt tauPct / 100.0
            val rng0 = Random.fromSeed (Word64.fromInt seed)
            val (xRaw, rng1) = Tensor.randUniform {low = ~2.0, high = 2.0} [n, 2] rng0
            val (y, _) = Tensor.randNormal {mean = 1.0, std = 1.5} [n] rng1
            val x = Tensor.concat {axis = 1} [Tensor.ones TensorDtype.f64 [n, 1], xRaw]
            val fit = Regression.fitQuantile {
              tau = tau, seMethod = "nid", bootstrapReps = 10, seed = 0w1, alpha = 0.05
            } {x = x, y = y, featureNames = NONE}
          in
            Prop.holds (Regression.quantileDualityGap fit <= 1.0e~9)
          end))
    end

  (* Law 5: Kalman filter & RTS smoother missing-NaN symmetry/PSD *)
  fun lawKalmanMissingNanPsd () =
    let
      val gen = Gen.pair (Gen.intRange (5, 12), Gen.intRange (1, 100000))
      fun show (nT, seed) = "nT=" ^ Int.toString nT ^ " seed=" ^ Int.toString seed
    in
      runProp ("stats-kalman-missing-nan-psd", 20, 4,
        Prop.forAllGen (gen, show) (fn (nT, seed) =>
          let
            val ssm = {
              Z = StateSpace.TimeInvariant (Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 0.2, 0.0, 1.0])),
              T = StateSpace.TimeInvariant (Tensor.fromList TensorDtype.f64 ([2, 2], [0.8, 0.1, 0.0, 0.7])),
              R = StateSpace.TimeInvariant (Tensor.identity TensorDtype.f64 2),
              Q = StateSpace.TimeInvariant (Tensor.fromList TensorDtype.f64 ([2, 2], [0.4, 0.05, 0.05, 0.3])),
              H = StateSpace.TimeInvariant (Tensor.fromList TensorDtype.f64 ([2, 2], [0.5, 0.0, 0.0, 0.5])),
              d = NONE, c = NONE,
              a1 = Tensor.zeros TensorDtype.f64 [2],
              P1 = Tensor.identity TensorDtype.f64 2,
              diffuse = false
            }
            val nan = 0.0 / 0.0
            val (yRaw, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [nT, 2] (Random.fromSeed (Word64.fromInt seed))
            val y = Tensor.tabulate TensorDtype.f64 ([nT, 2], fn [t, j] =>
              if ((t + j + seed) mod 3) = 0 then nan else Tensor.get (yRaw, [t, j])
            | _ => 0.0)
            val kf = StateSpace.kalmanFilter ssm y
            val sm = StateSpace.rtsSmooth ssm y
            fun chkStep t =
              if t >= nT then true
              else
                let
                  val pf = Tensor.slice (#filteredCov kf, [Tensor.Idx t, Tensor.All, Tensor.All])
                  val ps = Tensor.slice (#smoothedCov sm, [Tensor.Idx t, Tensor.All, Tensor.All])
                in
                  isSymPsd pf andalso isSymPsd ps andalso chkStep (t + 1)
                end
          in
            Prop.holds (Real.isFinite (#logLik kf) andalso chkStep 0)
          end))
    end

  (* Law 6: StatsFormula depth bounds & parse-toString round-trip *)
  fun lawFormulaDepthAndRoundTrip () =
    let
      val gen = Gen.pair (Gen.intRange (0, 12), Gen.intRange (1, 4))
      fun show (depth, k) = "depth=" ^ Int.toString depth ^ " k=" ^ Int.toString k
      fun wrapParens (0, s) = s
        | wrapParens (d, s) = "(" ^ wrapParens (d - 1, s) ^ ")"
    in
      runProp ("stats-formula-depth-and-roundtrip", 20, 6,
        Prop.forAllGen (gen, show) (fn (depth, k) =>
          let
            val lim : StatsLimits.t = {
              maxSamples = #maxSamples StatsLimits.default,
              maxFeatures = #maxFeatures StatsLimits.default,
              maxGroups = #maxGroups StatsLimits.default,
              maxChains = #maxChains StatsLimits.default,
              maxDraws = #maxDraws StatsLimits.default,
              maxTreeDepth = #maxTreeDepth StatsLimits.default,
              maxFormulaDepth = 16,
              maxFormulaTerms = 32,
              maxLag = #maxLag StatsLimits.default,
              maxOrder = #maxOrder StatsLimits.default,
              maxIter = #maxIter StatsLimits.default,
              maxExactStates = #maxExactStates StatsLimits.default,
              maxBytes = #maxBytes StatsLimits.default,
              maxJsonDepth = #maxJsonDepth StatsLimits.default
            }
            val src = "y ~ " ^ wrapParens (depth, "a + b + c") ^ " + x" ^ Int.toString k
            val depthOk =
              if depth <= 2 then
                let
                  val f = StatsFormula.parseWithLimits lim src
                  val s = StatsFormula.toString f
                  val f2 = StatsFormula.parseWithLimits lim s
                in
                  StatsFormula.fixedTermNames f = StatsFormula.fixedTermNames f2
                  andalso StatsFormula.hasIntercept f = StatsFormula.hasIntercept f2
                end
              else if depth >= 10 then
                (ignore (StatsFormula.parseWithLimits lim src); false)
                handle StatsError.Error {code = StatsError.LimitExceeded, ...} => true
                     | _ => false
              else true
          in
            Prop.holds depthOk
          end))
    end

  (* Law 7: HypothesisTest.pAdjust boundedness, monotonicity, inflation, and Sidak small-p stability *)
  fun lawPAdjustMonotoneAndBounded () =
    let
      val gen = Gen.pair (Gen.intRange (2, 16), Gen.intRange (1, 100000))
      fun show (m, seed) = "m=" ^ Int.toString m ^ " seed=" ^ Int.toString seed
      val allMethods = [
        (HypothesisTest.Bonferroni, true),
        (HypothesisTest.Holm, true),
        (HypothesisTest.Hochberg, true),
        (HypothesisTest.Hommel, true),
        (HypothesisTest.Sidak, true),
        (HypothesisTest.BenjaminiHochberg, true),
        (HypothesisTest.BenjaminiYekutieli, true),
        (HypothesisTest.StoreyQ, false)
      ]
    in
      runProp ("stats-padjust-monotone-bounded", 24, 6,
        Prop.forAllGen (gen, show) (fn (m, seed) =>
          let
            val rng0 = Random.fromSeed (Word64.fromInt seed)
            val (uTen, _) = Tensor.randUniform {low = 0.0, high = 1.0} [m] rng0
            val ps = Vector.tabulate (m, fn i =>
              if i = 0 then 1.0e~12 * (1.0 + Real.fromInt (seed mod 9))
              else if i = 1 andalso m >= 3 then Tensor.get (uTen, [2])
              else Tensor.get (uTen, [i]))
            val fm = Real.fromInt m
            val ok = List.all (fn (meth, mustInflate) =>
              let
                val adj = HypothesisTest.pAdjust meth ps
                val lenOk = Vector.length adj = m
                val boundsOk =
                  Vector.foldli (fn (i, a, acc) =>
                    let val p = Vector.sub (ps, i)
                    in
                      acc andalso Real.isFinite a andalso a >= 0.0 andalso a <= 1.0
                      andalso (not mustInflate orelse a + 1.0e~15 >= p)
                    end) true adj
                fun checkMono i =
                  if i >= m then true
                  else
                    let
                      val pi = Vector.sub (ps, i)
                      val ai = Vector.sub (adj, i)
                      fun inner j =
                        if j >= m then true
                        else
                          let
                            val pj = Vector.sub (ps, j)
                            val aj = Vector.sub (adj, j)
                            val ordOk =
                              if pi < pj then ai <= aj + 1.0e~14
                              else if pj < pi then aj <= ai + 1.0e~14
                              else Real.abs (ai - aj) <= 1.0e~14
                          in
                            ordOk andalso inner (j + 1)
                          end
                    in
                      inner (i + 1) andalso checkMono (i + 1)
                    end
                val sidakOk =
                  case meth of
                    HypothesisTest.Sidak =>
                      let
                        val p0 = Vector.sub (ps, 0)
                        val a0 = Vector.sub (adj, 0)
                      in
                        a0 > 0.0 andalso Real.abs (a0 - fm * p0) <= 1.0e~8 * fm * p0
                      end
                  | _ => true
              in
                lenOk andalso boundsOk andalso checkMono 0 andalso sidakOk
              end) allMethods
          in
            Prop.holds ok
          end))
    end

  val tests =
    Test.describe "stats/props"
      [Test.it "law-dist-cdf-monotone-quantile" lawDistCdfMonotoneAndQuantile,
       Test.it "law-bijector-inverse" lawBijectorInverse,
       Test.it "law-ols-qr-orthogonality" lawOlsQrOrthogonality,
       Test.it "law-quantile-duality-gap" lawQuantileDualityGap,
       Test.it "law-kalman-missing-nan-psd" lawKalmanMissingNanPsd,
       Test.it "law-formula-depth-and-roundtrip" lawFormulaDepthAndRoundTrip,
       Test.it "law-padjust-monotone-bounded" lawPAdjustMonotoneAndBounded]
end

structure StatsPropsTestsMain =
  Main (struct val name = "stats/props" val tests = StatsPropsTests.tests end)
val () = StatsPropsTestsMain.main ()
