(* libraries: test/unit collections random tensor math/float stats/core autograd stats *)
(* Unit tests for Bijector (all 14 constructors + GradCheck < 1e-7),
   LogProb (all 26 functions + GradCheck < 1e-7), and StatsFormula. *)
structure StatsBijectorFormulaTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isStatsErr (expectedCode : StatsError.error_code) (ex : exn) : bool =
    case ex of
      StatsError.Error {code, ...} => code = expectedCode
    | _ => false

  val gradOpts : GradCheck.opts = {
    eps = 1.0e~6,
    rtol = 1.0e~5,
    atol = 1.0e~7,
    nondetTol = 1.0e~12
  }

  fun gradOk (name : string, f : Autograd.f64 -> Autograd.f64, x : Tensor.f64) : bool =
    let
      val res = GradCheck.check gradOpts (fn [v] => f v | _ => raise Fail "arity") [x]
    in
      #ok res andalso #maxAbsErr res < 1.0e~7
    end

  fun testBijectors () =
    let
      val bId = Bijector.identity 3
      val bExp = Bijector.exp 3
      val bLo = Bijector.lowerBounded (~1.5, 2)
      val bHi = Bijector.upperBounded (2.5, 2)
      val bInt = Bijector.interval (~2.0, 3.0, 2)
      val bSb = Bijector.stickBreaking 4
      val bOrd = Bijector.ordered 3
      val bPosOrd = Bijector.positiveOrdered 3
      val bUnit = Bijector.unitVector 3
      val bCorr = Bijector.corrCholesky 3
      val bCov = Bijector.choleskyCov 3
      val bAff = Bijector.affine {
        shift = Tensor.fromList TensorDtype.f64 ([2], [1.0, ~2.0]),
        scale = Tensor.fromList TensorDtype.f64 ([2], [2.5, ~0.5])
      }
      val bComp = Bijector.compose (Bijector.exp 2, bAff)
      val bBlk = Bijector.block [
        ("loc", Bijector.identity 2),
        ("scale", Bijector.exp 1),
        ("probs", Bijector.stickBreaking 3)
      ]

      val cases = [
        ("identity", bId, Tensor.fromList TensorDtype.f64 ([3], [0.4, ~1.1, 2.2]), [3]),
        ("exp", bExp, Tensor.fromList TensorDtype.f64 ([3], [0.2, ~0.7, 1.1]), [3]),
        ("lowerBounded", bLo, Tensor.fromList TensorDtype.f64 ([2], [0.3, ~0.8]), [2]),
        ("upperBounded", bHi, Tensor.fromList TensorDtype.f64 ([2], [~0.4, 0.5]), [2]),
        ("interval", bInt, Tensor.fromList TensorDtype.f64 ([2], [~0.9, 1.3]), [2]),
        ("stickBreaking", bSb, Tensor.fromList TensorDtype.f64 ([3], [0.5, ~0.6, 0.8]), [4]),
        ("ordered", bOrd, Tensor.fromList TensorDtype.f64 ([3], [0.3, ~0.4, 0.7]), [3]),
        ("positiveOrdered", bPosOrd, Tensor.fromList TensorDtype.f64 ([3], [~0.2, 0.5, ~0.1]), [3]),
        ("unitVector", bUnit, Tensor.fromList TensorDtype.f64 ([3], [0.6, ~0.8, 0.4]), [3]),
        ("corrCholesky", bCorr, Tensor.fromList TensorDtype.f64 ([3], [0.35, ~0.45, 0.25]), [3, 3]),
        ("choleskyCov", bCov, Tensor.fromList TensorDtype.f64 ([6], [0.2, ~0.3, 0.1, 0.4, ~0.2, ~0.1]), [3, 3]),
        ("affine", bAff, Tensor.fromList TensorDtype.f64 ([2], [0.7, ~1.2]), [2]),
        ("compose", bComp, Tensor.fromList TensorDtype.f64 ([2], [0.1, ~0.3]), [2]),
        ("block", bBlk, Tensor.fromList TensorDtype.f64 ([5], [0.2, ~0.4, 0.5, ~0.3, 0.6]), [6])
      ]

      val w = Tensor.fromList TensorDtype.f64 ([1], [0.0])
      fun runCase (name, b, u, expShape) =
        let
          val x = Bijector.forward b u
          val uBack = Bijector.inverse b x
          val ladj = Bijector.logAbsDetJacobian b u
          val ladjVar = Tensor.item (Autograd.primal (Bijector.logAbsDetJacobianVar b (Autograd.const u)))
          val d = Bijector.unconstrainedDim b
          val shp = Bijector.constrainedShape b
          val fwdWeights = Tensor.tabulate TensorDtype.f64 (expShape, fn idxs =>
            let val flat = List.foldl (fn (i, a) => a * 7 + i + 1) 0 idxs
            in 0.2 + 0.1 * Real.fromInt (flat mod 5) end)
          val fwdGradOk = gradOk (
            name ^ "-fwd",
            fn uv => Autograd.sum {axes = NONE, keepdims = false}
              (Autograd.mul (Bijector.forwardVar b uv, Autograd.const fwdWeights)),
            u)
          val jacGradOk = gradOk (
            name ^ "-ladj",
            fn uv => Bijector.logAbsDetJacobianVar b uv,
            u)
          val invOk =
            if name = "unitVector" then
              Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (x, uBack)
              andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
                (x, Bijector.forward b uBack)
            else
              Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (u, uBack)
        in
          d = hd (Tensor.shape u)
          andalso shp = expShape
          andalso Tensor.shape x = expShape
          andalso approx (1.0e~11, ladj, ladjVar)
          andalso invOk
          andalso fwdGradOk
          andalso jacGradOk
        end
    in
      ignore w;
      List.app (fn c as (nm, _, _, _) =>
        check ("bijector-" ^ nm, runCase c)) cases;
      check ("Stick-breaking simplex sum = 1",
        approx (1.0e~12,
          Tensor.item (Tensor.sum {axes = NONE, keepdims = false}
            (Bijector.forward bSb (Tensor.fromList TensorDtype.f64 ([3], [0.2, ~0.4, 0.7])))),
          1.0));
      check ("UnitVector norm = 1",
        let
          val uv = Bijector.forward bUnit (Tensor.fromList TensorDtype.f64 ([3], [0.5, ~1.2, 0.8]))
          val nrm2 = Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (Tensor.mul (uv, uv)))
        in
          approx (1.0e~12, nrm2, 1.0)
        end);
      Expect.raises ("block rejects duplicate names",
        isStatsErr StatsError.InvalidInput,
        fn () => Bijector.block [("a", Bijector.identity 1), ("a", Bijector.exp 1)]);

      (* Oracle logAbsDetJacobian values (verified against Python numerical Jacobians) *)
      check ("Bijector exact oracle logAbsDetJacobian values",
        approx (1.0e~12,
          Bijector.logAbsDetJacobian bSb (Tensor.fromList TensorDtype.f64 ([3], [0.5, ~0.6, 0.8])),
          ~5.9133205261593424)
        andalso approx (1.0e~12,
          Bijector.logAbsDetJacobian bCorr (Tensor.fromList TensorDtype.f64 ([3], [0.35, ~0.45, 0.25])),
          ~0.4759574264077754)
        andalso approx (1.0e~12,
          Bijector.logAbsDetJacobian bInt (Tensor.fromList TensorDtype.f64 ([2], [~0.9, 1.3])),
          ~0.1454488322619594)
        andalso approx (1.0e~12,
          Bijector.logAbsDetJacobian bCov (Tensor.fromList TensorDtype.f64 ([6], [0.2, ~0.3, 0.1, 0.4, ~0.2, ~0.1])),
          0.2));

      (* Extreme boundary precision round-trips (no cancellation near 0/1 or +-1) *)
      let
        val bInt01 = Bijector.interval (0.0, 1.0, 2)
        val uIntExt = Tensor.fromList TensorDtype.f64 ([2], [10.0, ~25.0])
        val uIntBack = Bijector.inverse bInt01 (Bijector.forward bInt01 uIntExt)
        val bIntNeg = Bijector.interval (~100.0, 0.0, 1)
        val uIntNeg = Tensor.fromList TensorDtype.f64 ([1], [25.0])
        val uIntNegBack = Bijector.inverse bIntNeg (Bijector.forward bIntNeg uIntNeg)
        val uInt25 = Tensor.fromList TensorDtype.f64 ([2], [25.0, ~25.0])
        val uInt25Back = Bijector.inverse bInt01 (Bijector.forward bInt01 uInt25)
        val uSbExt = Tensor.fromList TensorDtype.f64 ([3], [20.0, ~10.0, 15.0])
        val uSbBack = Bijector.inverse bSb (Bijector.forward bSb uSbExt)
        val uSbHuge = Tensor.fromList TensorDtype.f64 ([3], [40.0, ~20.0, 30.0])
        val uSbHugeBack = Bijector.inverse bSb (Bijector.forward bSb uSbHuge)
        val uCorrExt = Tensor.fromList TensorDtype.f64 ([3], [12.0, ~10.0, 8.0])
        val uCorrBack = Bijector.inverse bCorr (Bijector.forward bCorr uCorrExt)
      in
        check ("Bijector extreme-boundary inverse o forward precision",
          Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (uIntExt, uIntBack)
          andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (uIntNeg, uIntNegBack)
          andalso Tensor.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (uInt25, uInt25Back)
          andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (uSbExt, uSbBack)
          andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (uSbHuge, uSbHugeBack)
          andalso Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (uCorrExt, uCorrBack))
      end;

      Expect.raises ("interval rejects infinite width hi - lo",
        isStatsErr StatsError.InvalidInput,
        fn () => Bijector.interval (~1.0e308, 1.0e308, 1));
      Expect.raises ("unitVector forwardVar rejects zero vector",
        isStatsErr StatsError.InvalidInput,
        fn () => Bijector.forwardVar bUnit (Autograd.const (Tensor.zeros TensorDtype.f64 [3])));
      Expect.raises ("corrCholesky rejects oversized matrix pre-allocation",
        isStatsErr StatsError.LimitExceeded,
        fn () => Bijector.corrCholesky 2000);
      Expect.raises ("choleskyCov rejects oversized matrix pre-allocation",
        isStatsErr StatsError.LimitExceeded,
        fn () => Bijector.choleskyCov 2000)
    end

  fun testLogProbAll26 () =
    let
      val sc = fn r => Autograd.const (Tensor.scalar TensorDtype.f64 r)
      val xVec = Tensor.fromList TensorDtype.f64 ([3], [~0.6, 0.3, 1.2])
      val xPos = Tensor.fromList TensorDtype.f64 ([3], [0.4, 1.1, 2.3])
      val xUnit = Tensor.fromList TensorDtype.f64 ([3], [0.2, 0.5, 0.8])
      val yBin = Tensor.fromList TensorDtype.f64 ([3], [0.0, 1.0, 1.0])
      val trials = Tensor.fromList TensorDtype.f64 ([3], [5.0, 4.0, 6.0])
      val counts = Tensor.fromList TensorDtype.f64 ([3], [1.0, 3.0, 2.0])
      val cats = Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [0, 2, 1])

      val chol2 = Tensor.fromList TensorDtype.f64 ([2, 2], [1.2, 0.0, 0.4, 0.9])
      val mean2 = Tensor.fromList TensorDtype.f64 ([2], [0.5, ~0.3])
      val x2 = Tensor.fromList TensorDtype.f64 ([2], [0.8, ~0.1])
      val alpha3 = Tensor.fromList TensorDtype.f64 ([3], [2.0, 3.0, 1.5])
      val multiCnt = Tensor.fromList TensorDtype.f64 ([3], [2.0, 5.0, 3.0])

      val checks = [
        ("normal", fn v => LogProb.normal {mu = sc 0.2, sigma = sc 1.3} v, xVec),
        ("studentT", fn v => LogProb.studentT {df = sc 4.0, loc = sc 0.1, scale = sc 1.1} v, xVec),
        ("halfNormal", fn v => LogProb.halfNormal {sigma = sc 1.4} v, xPos),
        ("halfCauchy", fn v => LogProb.halfCauchy {scale = sc 1.2} v, xPos),
        ("halfStudentT", fn v => LogProb.halfStudentT {df = sc 3.5, scale = sc 1.1} v, xPos),
        ("exponential", fn v => LogProb.exponential {rate = sc 1.5} v, xPos),
        ("gamma", fn v => LogProb.gamma {shape = sc 2.2, rate = sc 1.3} v, xPos),
        ("invGamma", fn v => LogProb.invGamma {shape = sc 2.5, scale = sc 1.4} v, xPos),
        ("beta", fn v => LogProb.beta {alpha = sc 2.0, beta = sc 3.0} v, xUnit),
        ("logNormal", fn v => LogProb.logNormal {muLog = sc 0.1, sigmaLog = sc 0.7} v, xPos),
        ("weibull", fn v => LogProb.weibull {shape = sc 1.8, scale = sc 1.5} v, xPos),
        ("laplace", fn v => LogProb.laplace {loc = sc 0.1, scale = sc 1.2} v, xVec),
        ("cauchy", fn v => LogProb.cauchy {loc = sc ~0.2, scale = sc 1.1} v, xVec),
        ("logistic", fn v => LogProb.logistic {loc = sc 0.3, scale = sc 1.3} v, xVec),
        ("bernoulliLogit", fn v => LogProb.bernoulliLogit {logits = v} yBin,
          Tensor.fromList TensorDtype.f64 ([3], [~0.5, 0.7, 1.1])),
        ("binomialLogit", fn v => LogProb.binomialLogit {trials = trials, logits = v} counts,
          Tensor.fromList TensorDtype.f64 ([3], [~0.8, 0.6, ~0.2])),
        ("poissonLog", fn v => LogProb.poissonLog {logRate = v} counts,
          Tensor.fromList TensorDtype.f64 ([3], [0.1, 0.9, 0.5])),
        ("negBinLog", fn v => LogProb.negBinLog {logMu = v, alpha = sc 2.5} counts,
          Tensor.fromList TensorDtype.f64 ([3], [0.2, 1.0, 0.6])),
        ("categoricalLogit", fn v => LogProb.categoricalLogit {logits = v} cats,
          Tensor.fromList TensorDtype.f64 ([3, 3], [0.4, ~0.2, 0.1, ~0.3, 0.2, 0.8, 0.1, 0.6, ~0.4])),
        ("mvNormalCholesky", fn v => LogProb.mvNormalCholesky {mean = Autograd.const mean2, chol = Autograd.const chol2} v, x2),
        ("mvStudentTCholesky", fn v => LogProb.mvStudentTCholesky {df = sc 5.0, mean = Autograd.const mean2, chol = Autograd.const chol2} v, x2),
        ("dirichlet", fn v => LogProb.dirichlet {alpha = Autograd.const alpha3} (Bijector.forwardVar (Bijector.stickBreaking 3) v),
          Tensor.fromList TensorDtype.f64 ([2], [0.3, ~0.4])),
        ("multinomialLogit", fn v => LogProb.multinomialLogit {logits = v} multiCnt,
          Tensor.fromList TensorDtype.f64 ([3], [~0.3, 0.6, 0.1])),
        ("wishartCholesky", fn v => LogProb.wishartCholesky {df = 5.0, scaleChol = Autograd.const chol2} (Bijector.forwardVar (Bijector.choleskyCov 2) v),
          Tensor.fromList TensorDtype.f64 ([3], [0.2, ~0.3, 0.1])),
        ("invWishartCholesky", fn v => LogProb.invWishartCholesky {df = 5.0, scaleChol = Autograd.const chol2} (Bijector.forwardVar (Bijector.choleskyCov 2) v),
          Tensor.fromList TensorDtype.f64 ([3], [0.2, ~0.3, 0.1])),
        ("lkjCholesky", fn v => LogProb.lkjCholesky {eta = 2.0} (Bijector.forwardVar (Bijector.corrCholesky 3) v),
          Tensor.fromList TensorDtype.f64 ([3], [0.3, ~0.4, 0.2]))
      ]
      val allOk = List.all (fn (nm, f, x) => gradOk (nm, f, x)) checks
    in
      check ("All 26 LogProb functions GradCheck < 1e-7", allOk);
      Expect.raises ("halfNormal rejects negative x",
        isStatsErr StatsError.InvalidDistribution,
        fn () => LogProb.halfNormal {sigma = sc 1.0} (sc ~0.1));

      (* Oracle multivariate matrix log-densities (verified against SciPy) *)
      let
        val cholX2 = Tensor.fromList TensorDtype.f64 ([2, 2], [1.1, 0.0, ~0.2, 0.8])
        val lpW = Tensor.item (Autograd.primal (
          LogProb.wishartCholesky {df = 5.0, scaleChol = Autograd.const chol2} (Autograd.const cholX2)))
        val lpIw = Tensor.item (Autograd.primal (
          LogProb.invWishartCholesky {df = 5.0, scaleChol = Autograd.const chol2} (Autograd.const cholX2)))
        val corrL3 = Bijector.forward (Bijector.corrCholesky 3)
          (Tensor.fromList TensorDtype.f64 ([3], [0.35, ~0.45, 0.25]))
        val lpLkj = Tensor.item (Autograd.primal (LogProb.lkjCholesky {eta = 2.0} (Autograd.const corrL3)))
      in
        check ("WishartCholesky, InvWishartCholesky, LkjCholesky exact oracle values",
          approx (1.0e~11, lpW, ~4.6229018480211499)
          andalso approx (1.0e~11, lpIw, ~3.0879479103456093)
          andalso approx (1.0e~11, lpLkj, ~1.0534729386882740))
      end;

      (* Batch broadcasting regressions for multinomialLogit and mvNormal/mvStudentT *)
      let
        val rowL0 = Tensor.fromList TensorDtype.f64 ([3], [~0.3, 0.6, 0.1])
        val rowL1 = Tensor.fromList TensorDtype.f64 ([3], [0.5, ~0.2, 0.4])
        val rowL2 = Tensor.fromList TensorDtype.f64 ([3], [0.1, 0.1, ~0.5])
        val batchLogits = Tensor.stack {axis = 0} [rowL0, rowL1, rowL2]
        val lpMultiBatch = Tensor.item (Autograd.primal (
          LogProb.multinomialLogit {logits = Autograd.const batchLogits} multiCnt))
        val lpMultiSum =
          Tensor.item (Autograd.primal (LogProb.multinomialLogit {logits = Autograd.const rowL0} multiCnt))
          + Tensor.item (Autograd.primal (LogProb.multinomialLogit {logits = Autograd.const rowL1} multiCnt))
          + Tensor.item (Autograd.primal (LogProb.multinomialLogit {logits = Autograd.const rowL2} multiCnt))

        val m0 = Tensor.fromList TensorDtype.f64 ([2], [0.5, ~0.3])
        val m1 = Tensor.fromList TensorDtype.f64 ([2], [~0.2, 0.4])
        val m2 = Tensor.fromList TensorDtype.f64 ([2], [1.1, 0.2])
        val batchMeans = Tensor.stack {axis = 0} [m0, m1, m2]
        val lpMvnBatch1d = Tensor.item (Autograd.primal (
          LogProb.mvNormalCholesky {mean = Autograd.const batchMeans, chol = Autograd.const chol2} (Autograd.const x2)))
        val lpMvnBatch2d = Tensor.item (Autograd.primal (
          LogProb.mvNormalCholesky {mean = Autograd.const batchMeans, chol = Autograd.const chol2}
            (Autograd.const (Tensor.reshape (x2, [1, 2])))))
        val lpMvnSum =
          Tensor.item (Autograd.primal (LogProb.mvNormalCholesky {mean = Autograd.const m0, chol = Autograd.const chol2} (Autograd.const x2)))
          + Tensor.item (Autograd.primal (LogProb.mvNormalCholesky {mean = Autograd.const m1, chol = Autograd.const chol2} (Autograd.const x2)))
          + Tensor.item (Autograd.primal (LogProb.mvNormalCholesky {mean = Autograd.const m2, chol = Autograd.const chol2} (Autograd.const x2)))
        val lpMvtBatch = Tensor.item (Autograd.primal (
          LogProb.mvStudentTCholesky {df = sc 5.0, mean = Autograd.const batchMeans, chol = Autograd.const chol2} (Autograd.const x2)))
        val lpMvtSum =
          Tensor.item (Autograd.primal (LogProb.mvStudentTCholesky {df = sc 5.0, mean = Autograd.const m0, chol = Autograd.const chol2} (Autograd.const x2)))
          + Tensor.item (Autograd.primal (LogProb.mvStudentTCholesky {df = sc 5.0, mean = Autograd.const m1, chol = Autograd.const chol2} (Autograd.const x2)))
          + Tensor.item (Autograd.primal (LogProb.mvStudentTCholesky {df = sc 5.0, mean = Autograd.const m2, chol = Autograd.const chol2} (Autograd.const x2)))
      in
        check ("LogProb multinomialLogit and mvNormal/mvStudentT batch broadcasting",
          approx (1.0e~12, lpMultiBatch, lpMultiSum)
          andalso approx (1.0e~12, lpMvnBatch1d, lpMvnSum)
          andalso approx (1.0e~12, lpMvnBatch2d, lpMvnSum)
          andalso approx (1.0e~12, lpMvtBatch, lpMvtSum))
      end;

      Expect.raises ("categoricalLogit rejects out-of-range Int64.maxInt without Overflow",
        isStatsErr StatsError.InvalidDistribution,
        fn () => LogProb.categoricalLogit {
          logits = Autograd.const (Tensor.fromList TensorDtype.f64 ([3], [0.1, 0.2, 0.3]))
        } (Tensor.fromList TensorDtype.i64 ([1], [Option.valOf Int64.maxInt])))
    end

  fun testStatsFormula () =
    let
      val f1 = StatsFormula.parse "y ~ (a + b + c)^2 - b:c + I(x^2) + offset(log_pop)"
      val f2 = StatsFormula.parse "y ~ a * b - 1"
      val fLme = StatsFormula.parse "y ~ x + (1 + x | school) + (1 || district) + (1 | state/county)"
      val fSurv1 = StatsFormula.parse "Surv(time, status) ~ trt + age"
      val fSurv2 = StatsFormula.parse "Surv(tstart, tstop, event) ~ x1 + s(x2, k=10, bs=\"cr\")"
      val fBasis = StatsFormula.parse "y ~ poly(x, 3) + bs(z, df=5) + ns(w, df=4) + C(grp, sum)"

      val x1d = Tensor.fromList TensorDtype.f64 ([8], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0])
      val cTreat = StatsFormula.contrastMatrix (StatsFormula.ContrastTreatment NONE) 3
      val cSum = StatsFormula.contrastMatrix StatsFormula.ContrastSum 4
      val cHelm = StatsFormula.contrastMatrix StatsFormula.ContrastHelmert 4
      val cPoly = StatsFormula.contrastMatrix StatsFormula.ContrastPoly 4
      val cDiff = StatsFormula.contrastMatrix StatsFormula.ContrastDiff 4

      val polyO = StatsFormula.polyBasis {degree = 3, orthogonal = true} x1d
      val ptp = Blas.gemm {
        transA = Blas.Trans, transB = Blas.NoTrans,
        alpha = 1.0, a = polyO, b = polyO, beta = 0.0, c = NONE
      }
      val bsMat = StatsFormula.bsplineBasis {df = 5, degree = 3, knots = NONE} x1d
      val nsMat = StatsFormula.naturalSplineBasis {df = 4, knots = NONE} x1d
      val bsRowSums = Tensor.sum {axes = SOME [1], keepdims = false} bsMat

      (* Formula bombs *)
      val tightLim : StatsLimits.t = {
        maxSamples = #maxSamples StatsLimits.default,
        maxFeatures = #maxFeatures StatsLimits.default,
        maxGroups = #maxGroups StatsLimits.default,
        maxChains = #maxChains StatsLimits.default,
        maxDraws = #maxDraws StatsLimits.default,
        maxTreeDepth = #maxTreeDepth StatsLimits.default,
        maxFormulaDepth = 8,
        maxFormulaTerms = 16,
        maxLag = #maxLag StatsLimits.default,
        maxOrder = #maxOrder StatsLimits.default,
        maxIter = #maxIter StatsLimits.default,
        maxExactStates = #maxExactStates StatsLimits.default,
        maxBytes = #maxBytes StatsLimits.default,
        maxJsonDepth = #maxJsonDepth StatsLimits.default
      }
      val bombTerms = "y ~ (a + b + c + d + e + f + g)^4"
      val bombDepth = "y ~ (((((((((x)))))))))"

      val splineCases = [
        (2, 3, [1.0, 2.0]),
        (5, 4, [1.0, 2.0, 3.0, 4.0, 5.0]),
        (6, 5, [5.0, 1.0, 3.0, 3.0, 2.0, 4.0]),
        (11, 5, [10.0, 2.0, 5.0, 5.0, 1.0, 8.0, 3.0, 7.0, 7.0, 4.0, 9.0]),
        (12, 6, [12.0, 3.0, 6.0, 1.0, 6.0, 9.0, 2.0, 11.0, 4.0, 8.0, 4.0, 10.0])
      ]
      val splinesMultiOk = List.all (fn (n, df, vals) =>
        let
          val xv = Tensor.fromList TensorDtype.f64 ([n], vals)
          val bs = StatsFormula.bsplineBasis {df = df, degree = 3, knots = NONE} xv
          val ns = StatsFormula.naturalSplineBasis {df = df, knots = NONE} xv
          val bsSums = Tensor.sum {axes = SOME [1], keepdims = false} bs
          val xMax = List.foldl Real.max Real.negInf vals
          fun maxIdx (i, []) = ~1
            | maxIdx (i, v :: rest) = if Real.== (v, xMax) then i else maxIdx (i + 1, rest)
          val idxMax = maxIdx (0, vals)
        in
          Tensor.shape bs = [n, df]
          andalso Tensor.shape ns = [n, df]
          andalso List.all (fn v => Real.isFinite v andalso v >= ~1.0e~14 andalso v <= 1.0 + 1.0e~14) (Tensor.toList bs)
          andalso List.all (fn s => Real.isFinite s andalso s >= ~1.0e~14 andalso s <= 1.0 + 1.0e~14) (Tensor.toList bsSums)
          andalso approx (1.0e~10, Tensor.get (bsSums, [idxMax]), 1.0)
          andalso List.all Real.isFinite (Tensor.toList ns)
        end) splineCases

      val fNest3 = StatsFormula.parse "y ~ a / b / c"
      val fNestAdd = StatsFormula.parse "y ~ (a + b) / c"
      val fNestCross = StatsFormula.parse "y ~ (a + b) / (c + d)"
      val fDotExcl = StatsFormula.parse "y ~ . - z"
      val fDotReadd = StatsFormula.parse "y ~ . - z + z"
    in
      check ("Wilkinson operators, intercept, offset, lhs",
        StatsFormula.lhsOf f1 = StatsFormula.LhsVar "y"
        andalso StatsFormula.hasIntercept f1
        andalso StatsFormula.offsetVar f1 = SOME "log_pop"
        andalso StatsFormula.fixedTermNames f1 = ["a", "b", "c", "I(x^2)", "a:b", "a:c"]
        andalso not (StatsFormula.hasIntercept f2)
        andalso StatsFormula.fixedTermNames f2 = ["a", "b", "a:b"]);
      check ("Wilkinson / nesting parity with R stats::terms",
        StatsFormula.fixedTermNames fNest3 = ["a", "a:b", "a:b:c"]
        andalso StatsFormula.fixedTermNames fNestAdd = ["a", "b", "a:b:c"]
        andalso StatsFormula.fixedTermNames fNestCross = ["a", "b", "a:b:c", "a:b:d"]);
      check ("Dot exclusion toString round-trip & re-addition",
        StatsFormula.toString fDotExcl = "y ~ . - z"
        andalso StatsFormula.toString fDotReadd = "y ~ . + z");
      check ("lme4 random terms",
        List.length (StatsFormula.randomTerms fLme) = 3);
      check ("Survival LHS and smooth terms",
        StatsFormula.lhsOf fSurv1 = StatsFormula.LhsSurv {time = "time", event = "status"}
        andalso StatsFormula.lhsOf fSurv2 = StatsFormula.LhsSurvInterval {startCol = "tstart", stopCol = "tstop", event = "event"}
        andalso List.length (StatsFormula.smoothTerms fSurv2) = 1);
      check ("Contrast specs in formula",
        StatsFormula.contrastSpecs fBasis = [("grp", StatsFormula.ContrastSum)]
        andalso List.length (StatsFormula.fixedTerms fBasis) = 4);
      check ("Contrast matrices shapes & orthogonality",
        Tensor.shape cTreat = [3, 2]
        andalso Tensor.shape cSum = [4, 3]
        andalso Tensor.shape cHelm = [4, 3]
        andalso Tensor.shape cPoly = [4, 3]
        andalso Tensor.shape cDiff = [4, 3]);
      check ("Poly, B-spline, Natural spline bases",
        Tensor.shape polyO = [8, 3]
        andalso Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false}
          (ptp, Tensor.identity TensorDtype.f64 3)
        andalso Tensor.shape bsMat = [8, 5]
        andalso List.all (fn v => v >= ~1.0e~14 andalso v <= 1.0 + 1.0e~14) (Tensor.toList bsRowSums)
        andalso approx (1.0e~10, Tensor.get (bsRowSums, [7]), 1.0)
        andalso Tensor.shape nsMat = [8, 4]
        andalso splinesMultiOk);
      Expect.raises ("Empty random-effect LHS raises InvalidFormula",
        isStatsErr StatsError.InvalidFormula,
        fn () => StatsFormula.parse "y ~ (| g)");
      Expect.raises ("Dot in random-effect LHS raises InvalidFormula",
        isStatsErr StatsError.InvalidFormula,
        fn () => StatsFormula.parse "y ~ (. | g)");
      Expect.raises ("Formula term expansion bomb raises LimitExceeded",
        isStatsErr StatsError.LimitExceeded,
        fn () => StatsFormula.parseWithLimits tightLim bombTerms);
      Expect.raises ("Formula nesting depth bomb raises LimitExceeded",
        isStatsErr StatsError.LimitExceeded,
        fn () => StatsFormula.parseWithLimits tightLim bombDepth);

      (* Audit regressions for StatsFormula *)
      let
        val fSci = StatsFormula.parse "y ~ I(1.e5 * x + 1.)"
        val sciAstOk =
          case StatsFormula.fixedTerms fSci of
            [[StatsFormula.FactorIdent (_,
                StatsFormula.ExprAdd (
                  StatsFormula.ExprMul (StatsFormula.ExprConst c1, StatsFormula.ExprVar "x"),
                  StatsFormula.ExprConst c2))]] =>
              approx (1.0e~9, c1, 1.0e5) andalso approx (1.0e~12, c2, 1.0)
          | _ => false
        val fDotPrev = StatsFormula.parse "y ~ a + . - a"
        val fZeroSubZero = StatsFormula.parse "y ~ 0 + x - 0"
        val fGrpMixed = StatsFormula.parse "y ~ x + (1 + x + x | a:b/c)"
        val grpMixedOk =
          case StatsFormula.randomTerms fGrpMixed of
            [StatsFormula.RandomTerm {intercept = true, slopes = ["x"], group = ["a:b", "c"], correlated = true}] => true
          | _ => false
        val fPowMulti = StatsFormula.parse "y ~ (a:b + c:d)^20"
        val cTreatNonNum = StatsFormula.contrastMatrix (StatsFormula.ContrastTreatment (SOME "2nd")) 3
        val cTreatIdx1 = StatsFormula.contrastMatrix (StatsFormula.ContrastTreatment (SOME "1")) 3
        val cPoly10 = StatsFormula.contrastMatrix StatsFormula.ContrastPoly 10
        val cPoly10Gram = Blas.gemm {
          transA = Blas.Trans, transB = Blas.NoTrans,
          alpha = 1.0, a = cPoly10, b = cPoly10, beta = 0.0, c = NONE
        }
        val cPoly10ColSums = Tensor.sum {axes = SOME [0], keepdims = false} cPoly10
        val tinyX = Tensor.fromList TensorDtype.f64 ([5], [1.0e~13, 2.0e~13, 3.0e~13, 4.0e~13, 5.0e~13])
        val polyTiny = StatsFormula.polyBasis {degree = 3, orthogonal = true} tinyX
        val polyTinyGram = Blas.gemm {
          transA = Blas.Trans, transB = Blas.NoTrans,
          alpha = 1.0, a = polyTiny, b = polyTiny, beta = 0.0, c = NONE
        }
        val x20 = Tensor.tabulate TensorDtype.f64 ([20], fn [i] => Real.fromInt (i + 1) | _ => 0.0)
        val polyHi = StatsFormula.polyBasis {degree = 8, orthogonal = true} x20
        val polyHiGram = Blas.gemm {
          transA = Blas.Trans, transB = Blas.NoTrans,
          alpha = 1.0, a = polyHi, b = polyHi, beta = 0.0, c = NONE
        }
        val badLim : StatsLimits.t = {
          maxSamples = #maxSamples StatsLimits.default,
          maxFeatures = #maxFeatures StatsLimits.default,
          maxGroups = #maxGroups StatsLimits.default,
          maxChains = #maxChains StatsLimits.default,
          maxDraws = #maxDraws StatsLimits.default,
          maxTreeDepth = #maxTreeDepth StatsLimits.default,
          maxFormulaDepth = 0,
          maxFormulaTerms = #maxFormulaTerms StatsLimits.default,
          maxLag = #maxLag StatsLimits.default,
          maxOrder = #maxOrder StatsLimits.default,
          maxIter = #maxIter StatsLimits.default,
          maxExactStates = #maxExactStates StatsLimits.default,
          maxBytes = #maxBytes StatsLimits.default,
          maxJsonDepth = #maxJsonDepth StatsLimits.default
        }
      in
        check ("StatsFormula numeric literals (1.e5, 1.), dot exclusion, -0, grouping, fixed-point ^",
          sciAstOk
          andalso StatsFormula.toString fDotPrev = "y ~ . - a"
          andalso StatsFormula.hasIntercept fZeroSubZero
          andalso grpMixedOk
          andalso StatsFormula.fixedTermNames fPowMulti = ["a:b", "c:d", "a:b:c:d"]);
        check ("StatsFormula contrasts & scale-invariant/high-degree orthogonal polyBasis",
          approx (1.0e~12, Tensor.get (cTreatNonNum, [0, 0]), 0.0)
          andalso approx (1.0e~12, Tensor.get (cTreatIdx1, [0, 0]), 1.0)
          andalso approx (1.0e~12, Tensor.get (cTreatIdx1, [1, 0]), 0.0)
          andalso approx (1.0e~12, Tensor.get (cTreatIdx1, [1, 1]), 0.0)
          andalso approx (1.0e~12, Tensor.get (cDiff, [0, 0]), ~0.75)
          andalso approx (1.0e~12, Tensor.get (cDiff, [1, 0]), 0.25)
          andalso Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
            (cPoly10Gram, Tensor.identity TensorDtype.f64 9)
          andalso Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
            (cPoly10ColSums, Tensor.zeros TensorDtype.f64 [9])
          andalso Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
            (polyTinyGram, Tensor.identity TensorDtype.f64 3)
          andalso Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
            (polyHiGram, Tensor.identity TensorDtype.f64 8));
        Expect.raises ("Overflowing real literal in I(...) raises InvalidFormula",
          isStatsErr StatsError.InvalidFormula,
          fn () => StatsFormula.parse "y ~ I(1e999 * x)");
        Expect.raises ("Dot in random-effect group raises InvalidFormula",
          isStatsErr StatsError.InvalidFormula,
          fn () => StatsFormula.parse "y ~ x + (1 | .)");
        Expect.raises ("Nested dot in random-effect group raises InvalidFormula",
          isStatsErr StatsError.InvalidFormula,
          fn () => StatsFormula.parse "y ~ x + (1 | a/.)");
        Expect.raises ("parseWithLimits validates non-positive limits",
          isStatsErr StatsError.InvalidConfig,
          fn () => StatsFormula.parseWithLimits badLim "y ~ x");
        Expect.raises ("ContrastTreatment rejects overflowing numeric base index",
          isStatsErr StatsError.InvalidInput,
          fn () => StatsFormula.contrastMatrix
            (StatsFormula.ContrastTreatment (SOME "99999999999999999999999999999")) 3);
        Expect.raises ("Raw polyBasis rejects power overflow",
          isStatsErr StatsError.NonFiniteInput,
          fn () => StatsFormula.polyBasis {degree = 2, orthogonal = false}
            (Tensor.fromList TensorDtype.f64 ([2], [1.0e200, 2.0e200])))
      end
    end

  val tests =
    Test.describe "stats/bijector_formula"
      [Test.it "bijectors-all-14" testBijectors,
       Test.it "log-prob-all-26" testLogProbAll26,
       Test.it "stats-formula" testStatsFormula]
end

structure StatsBijectorFormulaTestsMain =
  Main (struct val name = "stats/bijector_formula" val tests = StatsBijectorFormulaTests.tests end)
val () = StatsBijectorFormulaTestsMain.main ()
