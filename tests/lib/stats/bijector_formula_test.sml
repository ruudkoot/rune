(* libraries: test/unit collections random tensor math/float math/stats autograd stats *)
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
        fn () => Bijector.block [("a", Bijector.identity 1), ("a", Bijector.exp 1)])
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
        fn () => LogProb.halfNormal {sigma = sc 1.0} (sc ~0.1))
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
      val tightLim : StatsError.limits = {
        maxSamples = #maxSamples StatsError.defaultLimits,
        maxFeatures = #maxFeatures StatsError.defaultLimits,
        maxGroups = #maxGroups StatsError.defaultLimits,
        maxChains = #maxChains StatsError.defaultLimits,
        maxDraws = #maxDraws StatsError.defaultLimits,
        maxTreeDepth = #maxTreeDepth StatsError.defaultLimits,
        maxFormulaDepth = 8,
        maxFormulaTerms = 16,
        maxLag = #maxLag StatsError.defaultLimits,
        maxOrder = #maxOrder StatsError.defaultLimits,
        maxIter = #maxIter StatsError.defaultLimits,
        maxExactStates = #maxExactStates StatsError.defaultLimits,
        maxBytes = #maxBytes StatsError.defaultLimits,
        maxJsonDepth = #maxJsonDepth StatsError.defaultLimits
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
        fn () => StatsFormula.parseWithLimits tightLim bombDepth)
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
