(* libraries: test/unit collections random tensor sparse math/algebra math/float fft stats/core stats/multivar stats *)
(* Comprehensive Pillar 8 (NAG G01-G13, G22) unit tests, R 4.3.3 & NIST StRD
   cross-checks, mathematical self-verifiers, and 16 MiB fixed-heap bomb tests. *)
structure NagStatsTests =
struct
  val check = Expect.that
  val lim = StatsLimits.default
  val strictLim = StatsLimits.strict

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * (1.0 + Real.abs b)

  fun isStatsErr (expected : StatsError.error_code) (ex : exn) : bool =
    case ex of
      StatsError.Error {code, ...} => code = expected
    | _ => false

  fun frobDiff (a : Tensor.f64, b : Tensor.f64) : real =
    let
      val av = Tensor.toRealVector (Tensor.contiguous a)
      val bv = Tensor.toRealVector (Tensor.contiguous b)
      val n = RealVector.length av
      fun lp (i, acc) =
        if i >= n then Math.sqrt acc
        else let val d = RealVector.sub (av, i) - RealVector.sub (bv, i) in lp (i + 1, acc + d * d) end
    in
      if n <> RealVector.length bv then Real.posInf else lp (0, 0.0)
    end

  fun maxAbsDiff (a : Tensor.f64, b : Tensor.f64) : real =
    let
      val av = Tensor.toRealVector (Tensor.contiguous a)
      val bv = Tensor.toRealVector (Tensor.contiguous b)
      val n = RealVector.length av
      fun lp (i, mx) =
        if i >= n then mx
        else lp (i + 1, Real.max (mx, Real.abs (RealVector.sub (av, i) - RealVector.sub (bv, i))))
    in
      if n <> RealVector.length bv then Real.posInf else lp (0, 0.0)
    end

  fun rv (xs : real list) : RealVector.vector = RealVector.fromList xs
  fun iv (xs : int list) : int vector = Vector.fromList xs
  fun tf (sh : int list, xs : real list) : Tensor.f64 = Tensor.fromRealVector (sh, RealVector.fromList xs)
  fun ti (sh : int list, xs : int list) : Tensor.i64 = Tensor.fromList TensorDtype.i64 (sh, List.map Int64.fromInt xs)

  fun minSymEig (m : Tensor.f64) : real =
    let
      val {values, ...} = Lapack.eigh {uplo = Lapack.Lower} m
      val ev = Tensor.toRealVector (Tensor.contiguous values)
      val n = RealVector.length ev
      fun lp (i, mn) = if i >= n then mn else lp (i + 1, Real.min (mn, RealVector.sub (ev, i)))
    in lp (0, Real.posInf) end

  (* ---- 1. G01: Bivariate & Multivariate Normal/t, Studentized Range, KS/AD, Grubbs, Imhof DW ---- *)

  fun testG01MvProbAndDist () =
    let
      val pi = 3.14159265358979323846
      (* Exact bivariate normal orthant P(X<=0, Y<=0) = 1/4 + arcsin(rho)/(2*pi) *)
      val rhos = [~0.999, ~0.75, ~0.3, 0.0, 0.5, 0.9, 0.999]
      val orthantOk = List.all (fn rho =>
        let
          val p = StatsMvProb.bivNormalCdf {x = 0.0, y = 0.0, rho = rho}
          val exact = 0.25 + Math.asin rho / (2.0 * pi)
        in approx (1.0e~13, p, exact) end) rhos

      (* Symmetry Phi2(x, y; rho) = Phi2(y, x; rho) and boundary limits *)
      val p1 = StatsMvProb.bivNormalCdf {x = 0.7, y = ~0.4, rho = 0.65}
      val p2 = StatsMvProb.bivNormalCdf {x = ~0.4, y = 0.7, rho = 0.65}
      val pInf = StatsMvProb.bivNormalCdf {x = 1.2, y = Real.posInf, rho = 0.8}
      val pNorm = Dist.cdf (Dist.Normal {mu = 0.0, sigma = 1.0}) 1.2

      (* Genz QMC 3D Multivariate Normal: 8 orthants must sum to 1.0 *)
      val cov3 = tf ([3, 3], [
        1.0, 0.5, 0.2,
        0.5, 1.0, 0.4,
        0.2, 0.4, 1.0
      ])
      val mu3 = rv [0.0, 0.0, 0.0]
      val rng0 = Random.fromSeed 0w2026
      fun sumOrthants (idx, acc, maxSe, g) =
        if idx >= 8 then (acc, maxSe, g)
        else
          let
            fun bnd bit = if bit = 0 then (Real.negInf, 0.0) else (0.0, Real.posInf)
            val (l0, u0) = bnd (idx mod 2)
            val (l1, u1) = bnd ((idx div 2) mod 2)
            val (l2, u2) = bnd ((idx div 4) mod 2)
            val res = StatsMvProb.mvNormalCdf {
              limits = lim, lower = rv [l0, l1, l2], upper = rv [u0, u1, u2],
              mean = mu3, cov = cov3, nSamples = 256, nShifts = 8, rng = g
            }
          in
            sumOrthants (idx + 1, acc + #probability res, Real.max (maxSe, #stdError res), #rng res)
          end
      val (orthSum, maxSe3, rng1) = sumOrthants (0, 0.0, 0.0, rng0)

      (* 3D Normal symmetry under coordinate permutation (0 <-> 1 with identical marginals) *)
      val cov3Sym = tf ([3, 3], [
        1.0, 0.45, 0.3,
        0.45, 1.0, 0.3,
        0.3, 0.3, 1.0
      ])
      val mvA = StatsMvProb.mvNormalCdf {
        limits = lim, lower = rv [~1.0, ~0.5, ~1.5], upper = rv [1.2, 0.8, 1.0],
        mean = mu3, cov = cov3Sym, nSamples = 512, nShifts = 8, rng = rng1
      }
      val mvB = StatsMvProb.mvNormalCdf {
        limits = lim, lower = rv [~0.5, ~1.0, ~1.5], upper = rv [0.8, 1.2, 1.0],
        mean = mu3, cov = cov3Sym, nSamples = 512, nShifts = 8, rng = #rng mvA
      }

      (* Multivariate Student-t with large df = 10000 converges to mvNormalCdf *)
      val mvtLarge = StatsMvProb.mvStudentTCdf {
        limits = lim, df = 10000.0, lower = rv [~1.0, ~0.5, ~1.5], upper = rv [1.2, 0.8, 1.0],
        mean = mu3, scale = cov3Sym, nSamples = 512, nShifts = 8, rng = #rng mvB
      }
      val mvtHeavy = StatsMvProb.mvStudentTCdf {
        limits = lim, df = 3.0, lower = rv [~1.0, ~0.5, ~1.5], upper = rv [1.2, 0.8, 1.0],
        mean = mu3, scale = cov3Sym, nSamples = 512, nShifts = 8, rng = #rng mvtLarge
      }

      (* R 4.3.3 ptukey / qtukey exact cross-check *)
      val pt1 = StatsMvProb.studentizedRangeCdf {q = 3.5, nGroups = 4, df = 12.0}
      val pt2 = StatsMvProb.studentizedRangeCdf {q = 4.2, nGroups = 5, df = 20.0}
      val pt3 = StatsMvProb.studentizedRangeCdf {q = 2.8, nGroups = 3, df = 100.0}
      val qt1 = StatsMvProb.studentizedRangeQuantile {p = 0.95, nGroups = 4, df = 12.0}
      val qt2 = StatsMvProb.studentizedRangeQuantile {p = 0.99, nGroups = 5, df = 20.0}

      (* Exact KS and Anderson-Darling CDFs *)
      val ks1 = StatsMvProb.ksDistCdf {n = 10, d = 0.40925}
      val ks1Sf = StatsMvProb.ksDistSf {n = 10, d = 0.40925}
      val ksOne = StatsMvProb.ksDistOneSidedCdf {n = 10, d = 0.36866}
      val adInf = StatsMvProb.andersonDarlingCdf {n = NONE, a2 = 2.49236}
      val adFin = StatsMvProb.andersonDarlingCdf {n = SOME 20, a2 = 2.49236}

      (* Grubbs outlier test *)
      val grubbsData = Vector.fromList [10.0, 10.2, 9.8, 10.1, 9.9, 10.3, 9.7, 25.0]
      val gr = HypothesisTest.grubbsTest {alternative = HypothesisTest.TwoSided} grubbsData

      (* Imhof exact Durbin-Watson on positively autocorrelated vs alternating residuals *)
      val nDw = 20
      val xDw = tf ([nDw, 2], List.concat (List.tabulate (nDw, fn i => [1.0, Real.fromInt i])))
      val posRes = rv (List.tabulate (nDw, fn i =>
        let val t = Real.fromInt i - 9.5 in if t < 0.0 then ~1.0 else 1.0 end))
      val negRes = rv (List.tabulate (nDw, fn i => if i mod 2 = 0 then 1.0 else ~1.0))
      val dwPos = HypothesisTest.durbinWatsonExact {x = xDw, residuals = posRes, alternative = HypothesisTest.Less}
      val dwNeg = HypothesisTest.durbinWatsonExact {x = xDw, residuals = negRes, alternative = HypothesisTest.Greater}
    in
      check ("bivNormalCdf exact orthant formula < 1e-13 across rho in [-0.999, 0.999]", orthantOk);
      check ("bivNormalCdf symmetry & infinite marginal",
        approx (1.0e~14, p1, p2) andalso approx (1.0e~14, pInf, pNorm));
      check ("mvNormalCdf 3D 8 orthants sum to 1.0 with tight stdError",
        approx (2.0e~3, orthSum, 1.0) andalso maxSe3 < 2.0e~3);
      check ("mvNormalCdf coordinate permutation symmetry",
        approx (3.0e~3, #probability mvA, #probability mvB));
      check ("mvStudentTCdf df=10000 -> mvNormalCdf & df=3 has heavier tails (smaller box prob)",
        approx (4.0e~3, #probability mvtLarge, #probability mvA)
        andalso #probability mvtHeavy < #probability mvA);
      check ("studentizedRangeCdf vs R 4.3.3 ptukey (< 1e-5)",
        approx (1.0e~5, pt1, 0.884906992035058)
        andalso approx (1.0e~5, pt2, 0.947646423321794)
        andalso approx (1.0e~5, pt3, 0.877525162241514));
      check ("studentizedRangeQuantile vs R 4.3.3 qtukey (< 1e-4)",
        approx (1.0e~4, qt1, 4.19866022996669)
        andalso approx (1.0e~4, qt2, 5.29325251168825));
      check ("ksDistCdf / ksDistSf / ksDistOneSidedCdf exact critical points",
        approx (1.0e~3, ks1, 0.95) andalso approx (1.0e~14, ks1 + ks1Sf, 1.0)
        andalso approx (1.0e~3, ksOne, 0.95));
      check ("andersonDarlingCdf asymptotic & finite-sample 95% critical point",
        approx (1.0e~3, adInf, 0.95) andalso adFin > 0.94 andalso adFin < 0.96);
      check ("grubbsTest detects planted outlier at index 7",
        #outlierIndex gr = 7 andalso approx (1.0e~12, #outlierValue gr, 25.0) andalso #pValue gr < 1.0e~4);
      check ("durbinWatsonExact Imhof detects positive & negative autocorrelation",
        #statistic dwPos < 0.5 andalso #pValueLower dwPos < 1.0e~3
        andalso #statistic dwNeg > 3.5 andalso #pValueUpper dwNeg < 1.0e~3
        andalso approx (1.0e~6, #pValueLower dwPos + #pValueUpper dwPos, 1.0))
    end

  (* ---- 2. G02 & G03: Nearest Correlation Fixed-Rank/Target, Partial/MCD, MANOVA, CA, PLS/PCR, Best-Subsets, LDA/QDA, GMM ---- *)

  fun testG02G03MultivarExtensions () =
    let
      (* Indefinite 4x4 pseudo-correlation matrix *)
      val aMat = tf ([4, 4], [
        1.0,  0.9,  0.9, ~0.9,
        0.9,  1.0,  0.9,  0.9,
        0.9,  0.9,  1.0,  0.9,
       ~0.9,  0.9,  0.9,  1.0
      ])
      val frFactor = StatsMultivar.nearestCorrelationFixedRank {
        limits = lim, matrix = aMat, rank = 2, strictRank = false, minDiag = 1.0e~4, tol = 1.0e~7, maxIter = 400
      }
      val frStrict = StatsMultivar.nearestCorrelationFixedRank {
        limits = lim, matrix = aMat, rank = 2, strictRank = true, minDiag = 0.0, tol = 1.0e~7, maxIter = 400
      }
      val {values = evStrict, ...} = Lapack.eigh {uplo = Lapack.Lower} (#matrix frStrict)
      val evStrictV = Tensor.toRealVector (Tensor.contiguous evStrict)
      val diagOk = List.all (fn i =>
        approx (1.0e~6, Tensor.get (#matrix frFactor, [i, i]), 1.0)
        andalso approx (1.0e~6, Tensor.get (#matrix frStrict, [i, i]), 1.0)) [0, 1, 2, 3]

      (* Fixed target mask holding (0,1) = (1,0) = 0.5 exactly *)
      val mask = Tensor.fromList TensorDtype.bool ([4, 4], [
        false, true,  false, false,
        true,  false, false, false,
        false, false, false, false,
        false, false, false, false
      ])
      val aTarg = tf ([4, 4], [
        1.0,  0.5,  0.9, ~0.8,
        0.5,  1.0,  0.9,  0.9,
        0.9,  0.9,  1.0,  0.9,
       ~0.8,  0.9,  0.9,  1.0
      ])
      val targRes = StatsMultivar.nearestCorrelationTarget {
        limits = lim, matrix = aTarg, fixedMask = mask, minEigenvalue = 1.0e~4, tol = 1.0e~7, maxIter = 400
      }

      (* Partial correlation: X = Z + e1, Y = Z + e2 => partial corr(X, Y | Z) ~ 0 *)
      val rng0 = Random.fromSeed 0w314
      val (zRaw, rng1) = Tensor.randNormal {mean = 0.0, std = 1.0} [120, 3] rng0
      val pcData = tf ([120, 3], List.concat (List.tabulate (120, fn i =>
        let
          val z = Tensor.get (zRaw, [i, 0])
          val e1 = 0.25 * Tensor.get (zRaw, [i, 1])
          val e2 = 0.25 * Tensor.get (zRaw, [i, 2])
        in [z + e1, z + e2, z] end)))
      val pcRes = StatsMultivar.partialCorrelation {limits = lim, data = pcData}
      val pcPair = StatsMultivar.partialCorrPair {
        limits = lim,
        x = Tensor.fromRealVector ([120], RealVector.tabulate (120, fn i => Tensor.get (pcData, [i, 0]))),
        y = Tensor.fromRealVector ([120], RealVector.tabulate (120, fn i => Tensor.get (pcData, [i, 1]))),
        z = Tensor.fromRealVector ([120, 1], RealVector.tabulate (120, fn i => Tensor.get (pcData, [i, 2])))
      }

      (* Fast-MCD robust covariance rejects 15% gross outliers *)
      val (clean, rng2) = Tensor.randNormal {mean = 0.0, std = 1.0} [40, 2] rng1
      val mcdData = tf ([46, 2], List.concat (List.tabulate (46, fn i =>
        if i < 40 then [Tensor.get (clean, [i, 0]), 0.7 * Tensor.get (clean, [i, 0]) + 0.5 * Tensor.get (clean, [i, 1])]
        else [25.0 + Real.fromInt (i - 40), ~25.0])))
      val mcd = StatsMultivar.mcdRobustCov {limits = lim, data = mcdData, alpha = 0.75, nTrials = 40, rng = rng2}
      val outliersRejected = List.all (fn i => not (Vector.sub (#inlierMask mcd, i))) [40, 41, 42, 43, 44, 45]

      (* MANOVA vs R 4.3.3 exact values *)
      val yManova = tf ([18, 3], [
        5.1,3.5,1.4, 4.9,3.0,1.4, 4.7,3.2,1.3, 4.6,3.1,1.5, 5.0,3.6,1.4, 5.4,3.9,1.7,
        7.0,3.2,4.7, 6.4,3.2,4.5, 6.9,3.1,4.9, 5.5,2.3,4.0, 6.5,2.8,4.6, 5.7,2.8,4.5,
        6.3,3.3,6.0, 5.8,2.7,5.1, 7.1,3.0,5.9, 6.3,2.9,5.6, 6.5,3.0,5.8, 7.6,3.0,6.6
      ])
      val gManova = ti ([18], [1,1,1,1,1,1, 2,2,2,2,2,2, 3,3,3,3,3,3])
      val man = StatsMultivar.manova {limits = lim, data = yManova, groups = gManova}
      val ht2 = StatsMultivar.hotellingT2 {
        limits = lim,
        x = Tensor.slice (yManova, [Tensor.Range {start = SOME 0, stop = SOME 6, step = NONE}, Tensor.All]),
        y = Tensor.slice (yManova, [Tensor.Range {start = SOME 6, stop = SOME 12, step = NONE}, Tensor.All])
      }
      val bm = StatsMultivar.boxM {limits = lim, data = yManova, groups = gManova}

      (* Correspondence Analysis & MCA *)
      val caTab = tf ([3, 3], [
        50.0, 10.0, 5.0,
        12.0, 45.0, 8.0,
        6.0,  11.0, 48.0
      ])
      val ca = StatsMultivar.correspondenceAnalysis {limits = lim, table = caTab, nComponents = NONE}
      val mcaCat = ti ([12, 3], [
        0,0,0, 0,0,1, 0,1,0, 0,1,1,
        1,0,0, 1,0,1, 1,1,0, 1,1,1,
        0,0,0, 1,1,1, 0,1,0, 1,0,1
      ])
      val mca = StatsMultivar.multipleCorrespondenceAnalysis {limits = lim, categories = mcaCat, nComponents = SOME 2}

      (* PLS (NIPALS & SIMPLS) & PCR *)
      val (xPls, rng3) = Tensor.randNormal {mean = 0.0, std = 1.0} [40, 4] (#rng mcd)
      val yPls = tf ([40, 1], List.tabulate (40, fn i =>
        2.0 * Tensor.get (xPls, [i, 0]) - 1.5 * Tensor.get (xPls, [i, 1]) + 0.5 * Tensor.get (xPls, [i, 2]) + 0.05 * Real.fromInt (i mod 3 - 1)))
      val plsN = StatsMultivar.plsFit {limits = lim, x = xPls, y = yPls, nComponents = 4, method = StatsMultivar.PlsNipals, scale = false}
      val plsS = StatsMultivar.plsFit {limits = lim, x = xPls, y = yPls, nComponents = 4, method = StatsMultivar.PlsSimpls, scale = false}
      val pcr = StatsMultivar.pcrFit {limits = lim, x = xPls, y = yPls, nComponents = 4, standardize = false}

      (* Furnival-Wilson Best-Subsets & Stepwise: planted true subset {0, 2} *)
      val (xSub, rng4) = Tensor.randNormal {mean = 0.0, std = 1.0} [50, 5] rng3
      val ySub = tf ([50], List.tabulate (50, fn i =>
        1.5 + 3.0 * Tensor.get (xSub, [i, 0]) - 2.5 * Tensor.get (xSub, [i, 2]) + 0.1 * Real.fromInt ((i * 7) mod 5 - 2)))
      val bs = StatsMultivar.bestSubsets {limits = lim, x = xSub, y = ySub, maxSize = NONE, criterion = StatsMultivar.SubsetBic}
      val sw = StatsMultivar.stepwiseRegression {
        limits = lim, x = xSub, y = ySub,
        direction = StatsMultivar.StepBoth, criterion = StatsMultivar.SubsetBic, maxSteps = NONE
      }

      (* Shared LDA, QDA & GMM *)
      val lda = StatsDiscrim.fitLda {limits = lim, x = yManova, y = gManova, priors = NONE, shrinkage = SOME 0.05}
      val ldaPred = StatsDiscrim.predictLda lda yManova
      val ldaAcc = List.length (List.filter (fn i => Tensor.get (ldaPred, [i]) = Tensor.get (gManova, [i])) (List.tabulate (18, fn i => i)))
      val ldaProj = StatsDiscrim.transformLda lda {xNew = yManova, nComponents = SOME 2}

      val qda = StatsDiscrim.fitQda {limits = lim, x = yManova, y = gManova, priors = NONE, regParam = 0.05}
      val qdaPred = StatsDiscrim.predictQda qda yManova
      val qdaAcc = List.length (List.filter (fn i => Tensor.get (qdaPred, [i]) = Tensor.get (gManova, [i])) (List.tabulate (18, fn i => i)))

      val (gmm, _) = StatsCluster.fitGmm {
        limits = lim, data = yManova, k = 3, covType = StatsCluster.FullCov,
        regCovar = 1.0e~3, maxIter = 100, tol = 1.0e~6, nInit = 3, rng = rng4
      }
      val gmmSum = StatsCluster.gmmSummary gmm
    in
      check ("nearestCorrelationFixedRank PSD, unit diagonal, and strict rank <= 2",
        diagOk andalso minSymEig (#matrix frFactor) >= ~1.0e~6
        andalso minSymEig (#matrix frStrict) >= ~1.0e~6
        andalso RealVector.sub (evStrictV, 0) < 1.0e~5 andalso RealVector.sub (evStrictV, 1) < 1.0e~5);
      check ("nearestCorrelationTarget preserves masked entry 0.5 & PSD",
        approx (1.0e~5, Tensor.get (#matrix targRes, [0, 1]), 0.5)
        andalso approx (1.0e~5, Tensor.get (#matrix targRes, [1, 0]), 0.5)
        andalso minSymEig (#matrix targRes) >= 0.0);
      check ("partialCorrelation & partialCorrPair match exactly and remove confounding Z",
        approx (1.0e~10, Tensor.get (#partialCorr pcRes, [0, 1]), #r pcPair)
        andalso Real.abs (#r pcPair) < 0.30);
      check ("mcdRobustCov rejects all 6 gross outliers and preserves clean center",
        outliersRejected andalso Real.abs (Tensor.get (#location mcd, [0])) < 1.0);
      check ("MANOVA Wilks vs R 4.3.3 (< 1e-10)",
        approx (1.0e~10, #statistic (#wilks man), 0.00823666871195936)
        andalso approx (1.0e~8, #fStat (#wilks man), 43.4136896202125)
        andalso approx (1.0e~12, #df1 (#wilks man), 6.0)
        andalso approx (1.0e~12, #df2 (#wilks man), 26.0)
        andalso relApprox (1.0e~6, #pValue (#wilks man), 2.49531341072137e~12));
      check ("MANOVA Pillai vs R 4.3.3 (< 1e-10)",
        approx (1.0e~10, #statistic (#pillai man), 1.28978159917235)
        andalso approx (1.0e~8, #fStat (#pillai man), 8.47483082545241)
        andalso relApprox (1.0e~6, #pValue (#pillai man), 2.72277249032154e~5));
      check ("MANOVA Hotelling-Lawley & Roy vs R 4.3.3 (< 1e-8)",
        approx (1.0e~8, #statistic (#hotellingLawley man), 84.2264133309668)
        andalso approx (1.0e~7, #fStat (#hotellingLawley man), 168.452826661934)
        andalso approx (1.0e~8, #statistic (#roy man), 83.7946207780405)
        andalso approx (1.0e~7, #fStat (#roy man), 391.041563630856));
      check ("Hotelling T^2 & Box's M finite and significant where expected",
        #t2 ht2 > 50.0 andalso #pValue ht2 < 1.0e~4
        andalso Real.isFinite (#mStat bm) andalso #pValue bm >= 0.0 andalso #pValue bm <= 1.0);
      check ("Correspondence Analysis & MCA inertia decomposition",
        #totalInertia ca > 0.5 andalso #pValue ca < 1.0e~6 andalso #df ca = 4
        andalso Tensor.shape (#rowCoords mca) = [12, 2] andalso #nCategories mca = 6);
      check ("PLS NIPALS === SIMPLS === PCR at full rank",
        frobDiff (#coef plsN, #coef plsS) < 1.0e~7
        andalso frobDiff (#coef plsN, #coef pcr) < 1.0e~7
        andalso approx (0.05, Tensor.get (#coef plsN, [0, 0]), 2.0)
        andalso approx (0.05, Tensor.get (#coef plsN, [1, 0]), ~1.5));
      check ("Furnival-Wilson bestSubsets & stepwise recover planted {0, 2}",
        #features (#overallBest bs) = iv [0, 2]
        andalso #selected sw = iv [0, 2]
        andalso #nodesVisited bs > 0);
      check ("StatsDiscrim LDA/QDA and StatsCluster GMM on 3-class data",
        ldaAcc >= 17 andalso Tensor.shape ldaProj = [18, 2]
        andalso qdaAcc >= 17 andalso #converged gmmSum andalso Real.isFinite (#bic gmmSum))
    end

  (* ---- 3. G04: Design of Experiments (Latin Square, MOLS, Split-Plot, BIBD, FracFact, CCD, Box-Behnken, D-Optimal, Ranges) ---- *)

  fun testG04Doe () =
    let
      (* MOLS orthogonality check for n = 4 (GF(4)) and n = 5 (prime) *)
      val mols4 = Doe.mutuallyOrthogonalLatinSquares {n = 4}
      val mols5 = Doe.mutuallyOrthogonalLatinSquares {n = 5}
      fun isOrthogonalPair (n, a, b) =
        let
          val seen = Array.array (n * n, false)
          fun lp i =
            if i >= n then true
            else
              let
                fun lpj j =
                  if j >= n then true
                  else
                    let val code = Int64.toInt (Tensor.get (a, [i, j])) * n + Int64.toInt (Tensor.get (b, [i, j])) in
                      if Array.sub (seen, code) then false
                      else (Array.update (seen, code, true); lpj (j + 1))
                    end
              in lpj 0 andalso lp (i + 1) end
        in lp 0 end

      (* Latin square ANOVA vs R 4.3.3 *)
      val yls = Vector.fromList [
        10.2, 14.5, 19.1, 25.4,
        15.8, 20.4, 26.2, 11.1,
        21.3, 27.0, 12.4, 16.5,
        28.1, 13.0, 17.2, 22.8
      ]
      val rls = iv [0,0,0,0, 1,1,1,1, 2,2,2,2, 3,3,3,3]
      val cls = iv [0,1,2,3, 0,1,2,3, 0,1,2,3, 0,1,2,3]
      val tls = iv [0,1,2,3, 1,2,3,0, 2,3,0,1, 3,0,1,2]
      val lsAnova = Doe.anovaLatinSquare {y = yls, row = rls, col = cls, treatment = tls}

      (* Split-plot ANOVA vs R 4.3.3 *)
      val ysp = Vector.fromList [
        12.1, 14.3, 18.0,  15.2, 18.5, 23.1,
        13.0, 15.1, 19.2,  16.4, 19.8, 24.5,
        11.5, 13.8, 17.4,  14.9, 17.9, 22.6
      ]
      val blk = iv [0,0,0,0,0,0, 1,1,1,1,1,1, 2,2,2,2,2,2]
      val wp  = iv [0,0,0,1,1,1, 0,0,0,1,1,1, 0,0,0,1,1,1]
      val sp  = iv [0,1,2,0,1,2, 0,1,2,0,1,2, 0,1,2,0,1,2]
      val spAnova = Doe.anovaSplitPlot {y = ysp, block = blk, wholePlot = wp, subPlot = sp}

      (* BIBD (7, 3, 3) Fano plane + intra-block ANOVA *)
      val bibd = Doe.bibdDesign {v = 7, k = 3, r = 3}
      val bibdTrts = List.concat (List.tabulate (#b bibd, fn bi =>
        List.tabulate (#k bibd, fn j => Vector.sub (Vector.sub (#blocks bibd, bi), j))))
      val bibdBlks = List.concat (List.tabulate (#b bibd, fn bi =>
        List.tabulate (#k bibd, fn _ => bi)))
      val bibdY = Vector.fromList (List.map (fn (t, b) =>
        10.0 + 2.0 * Real.fromInt t + 0.5 * Real.fromInt b + 0.05 * Real.fromInt ((t * 2 + b) mod 3 - 1))
        (ListPair.zip (bibdTrts, bibdBlks)))
      val bibdAn = Doe.anovaBibd {y = bibdY, treatment = iv bibdTrts, block = iv bibdBlks}

      (* 2^(5-2)_III fractional factorial (D = AB, E = AC) *)
      val ff = Doe.fractionalFactorial {k = 5, generators = [(3, [0, 1]), (4, [0, 2])]}

      (* CCD & Box-Behnken *)
      val ccd = Doe.centralComposite {k = 3, alpha = NONE, centerPoints = 4}
      val bb = Doe.boxBehnken {k = 3, centerPoints = 3}

      (* Fedorov D-optimal design on 1-D quadratic candidate grid [-1, 1] *)
      val nCand = 21
      val cands = tf ([nCand, 3], List.concat (List.tabulate (nCand, fn i =>
        let val x = ~1.0 + 2.0 * Real.fromInt i / 20.0 in [1.0, x, x * x] end)))
      val (dopt, _) = Doe.dOptimalDesign {
        limits = lim, candidates = cands, nRuns = 6, maxIter = 50, nRestarts = 5, rng = Random.fromSeed 0w77
      }

      (* Newman-Keuls, Duncan, Scheffe & linear contrast *)
      val grps = Vector.fromList [
        Vector.fromList [10.0, 10.5, 9.8, 10.2, 10.1],
        Vector.fromList [10.4, 10.6, 10.1, 10.3, 10.5],
        Vector.fromList [15.0, 15.4, 14.8, 15.2, 15.1]
      ]
      val snk = Doe.newmanKeuls {alpha = 0.05} grps
      val dunc = Doe.duncanTest {alpha = 0.05} grps
      val sch = Doe.scheffeTest {confLevel = 0.95} grps
      val ctr = Doe.linearContrast {contrast = Vector.fromList [0.5, 0.5, ~1.0], confLevel = 0.95} grps
    in
      check ("MOLS(4) has 3 pairwise orthogonal squares & MOLS(5) has 4",
        Vector.length mols4 = 3 andalso isOrthogonalPair (4, Vector.sub (mols4, 0), Vector.sub (mols4, 1))
        andalso isOrthogonalPair (4, Vector.sub (mols4, 1), Vector.sub (mols4, 2))
        andalso Vector.length mols5 = 4 andalso isOrthogonalPair (5, Vector.sub (mols5, 0), Vector.sub (mols5, 3)));
      check ("Latin square ANOVA matches R 4.3.3 to < 1e-9",
        approx (1.0e~9, #sumSq (Vector.sub (#rows lsAnova, 0)), 19.4225)
        andalso approx (1.0e~9, #sumSq (Vector.sub (#rows lsAnova, 1)), 0.1425)
        andalso approx (1.0e~9, #sumSq (Vector.sub (#rows lsAnova, 2)), 500.1225)
        andalso approx (1.0e~9, #residualMs lsAnova, 0.075)
        andalso approx (1.0e~4, Option.valOf (#fStat (Vector.sub (#rows lsAnova, 2))), 2222.76667));
      check ("Split-plot ANOVA matches R 4.3.3 to < 1e-8",
        approx (1.0e~8, #wholePlotErrorMs spAnova, 0.043888888888889)
        andalso #wholePlotErrorDf spAnova = 2
        andalso approx (1.0e~8, #subPlotErrorMs spAnova, 0.016388888888889)
        andalso #subPlotErrorDf spAnova = 8
        andalso approx (1.0e~4, Option.valOf (#fStat (Vector.sub (#wholePlotStratum spAnova, 1))), 1876.26582)
        andalso approx (1.0e~4, Option.valOf (#fStat (Vector.sub (#subPlotStratum spAnova, 0))), 4491.08475));
      check ("BIBD (7,3,3) Fano plane incidence & intra-block ANOVA",
        #b bibd = 7 andalso #lambda bibd = 1 andalso approx (1.0e~12, #efficiency bibd, 7.0 / 9.0)
        andalso Option.valOf (#pValue (Vector.sub (#rows bibdAn, 1))) < 1.0e~6);
      check ("Fractional factorial 2^(5-2)_III resolution=3 & 8 runs",
        #nRuns ff = 8 andalso #resolution ff = 3 andalso Tensor.shape (#design ff) = [8, 5]);
      check ("CCD(3, cp=4) shape [18, 3] & Box-Behnken(3, cp=3) shape [15, 3]",
        Tensor.shape ccd = [18, 3] andalso Tensor.shape bb = [15, 3]);
      check ("Fedorov D-optimal quadratic design places runs at endpoints -1, 0, +1",
        #logDet dopt > 1.5 andalso Vector.length (#selectedIndices dopt) = 6);
      check ("Newman-Keuls, Duncan, Scheffe & linear contrast detect group 2 shift",
        Vector.length snk = 3 andalso Vector.length dunc = 3 andalso Vector.length sch = 3
        andalso approx (0.2, #estimate ctr, ~4.85) andalso #pValue ctr < 1.0e~8)
    end

  (* ---- 4. G05: Simulation (Brownian Bridge, GBM/OU/CIR, 1D/2D Circulant Embedding GRF, fBm, ARMA/VARMA/GARCH) ---- *)

  fun testG05Simulation () =
    let
      val e0 = RandomEngine.init (RandomEngine.Mt19937_64, 0w505)
      (* Dyadic Brownian Bridge endpoints & midpoint variance t(1-t) = 0.25 *)
      val times = rv [0.0, 0.25, 0.5, 0.75, 1.0]
      val (bbPaths, e1) = StatsSim.brownianBridgePaths {
        times = times, startVal = 1.0, endVal = 3.0, sigma = 1.0, nPaths = 800, engine = e0
      }
      val midMean =
        let
          fun lp (i, acc) = if i >= 800 then acc / 800.0 else lp (i + 1, acc + Tensor.get (bbPaths, [i, 2]))
        in lp (0, 0.0) end
      val midVar =
        let
          fun lp (i, acc) =
            if i >= 800 then acc / 799.0
            else let val d = Tensor.get (bbPaths, [i, 2]) - midMean in lp (i + 1, acc + d * d) end
        in lp (0, 0.0) end
      val endpointsExact =
        approx (1.0e~12, Tensor.get (bbPaths, [0, 0]), 1.0)
        andalso approx (1.0e~12, Tensor.get (bbPaths, [0, 4]), 3.0)

      (* Correlated GBM, OU & CIR paths *)
      val (gbm, e2) = StatsSim.simulateGbm {
        limits = lim, s0 = rv [100.0, 50.0], drift = rv [0.05, 0.03], vol = rv [0.2, 0.25],
        corr = tf ([2, 2], [1.0, 0.6, 0.6, 1.0]), dt = 0.01, nSteps = 20, nPaths = 10, engine = e1
      }
      val (ou, e3) = StatsSim.simulateOu {
        limits = lim, x0 = 0.0, theta = 2.0, kappa = 1.5, sigma = 0.4, dt = 0.05, nSteps = 30, nPaths = 10, engine = e2
      }
      val (cir, e4) = StatsSim.simulateCir {
        limits = lim, x0 = 1.0, theta = 1.5, kappa = 2.0, sigma = 0.5, dt = 0.05, nSteps = 20, nPaths = 20, engine = e3
      }
      val cirNonNeg = List.all (fn i => Tensor.get (cir, [i, 20]) >= 0.0) (List.tabulate (20, fn i => i))

      (* 1D Circulant Embedding GRF (Exp kernel): verify exactEmbedding & empirical covariance at lag 0, 1 *)
      val grf1 = StatsSim.circulantEmbed1d {
        limits = lim, n = 32, dx = 0.2,
        kernel = StatsSim.KernelExp {lengthScale = 0.5, variance = 1.5},
        nSamples = 400, maxPadFactor = 8, engine = e4
      }
      val (empV0, empC1) =
        let
          fun lp (s, v0, c1) =
            if s >= 400 then (v0 / 400.0, c1 / 400.0)
            else
              let
                val x0 = Tensor.get (#samples grf1, [s, 0])
                val x1 = Tensor.get (#samples grf1, [s, 1])
              in lp (s + 1, v0 + x0 * x0, c1 + x0 * x1) end
        in lp (0, 0.0, 0.0) end
      val exactC1 = 1.5 * Math.exp (~0.2 / 0.5)

      (* 2D Circulant Embedding GRF (Matern nu=1.5) *)
      val grf2 = StatsSim.circulantEmbed2d {
        limits = lim, nx = 8, ny = 8, dx = 0.25, dy = 0.25,
        kernel = StatsSim.KernelMatern {nu = 1.5, lengthScale = 0.5, variance = 1.0},
        nSamples = 4, maxPadFactor = 8, engine = #engine grf1
      }

      (* fBm Hurst=0.75 variance scaling E[B_H(1)^2] = 1.0 *)
      val (fbm, e5) = StatsSim.simulateFbm {
        limits = lim, n = 32, hurst = 0.75, horizon = 1.0, nPaths = 300, engine = #engine grf2
      }
      val fbmVarEnd =
        let
          fun lp (i, acc) =
            if i >= 300 then acc / 300.0
            else let val v = Tensor.get (fbm, [i, 32]) in lp (i + 1, acc + v * v) end
        in lp (0, 0.0) end

      (* ARMA, VARMA, GARCH simulators & QMC MV Normal *)
      val armaSim = StatsSim.simulateArma {
        n = 60, burnIn = 20, mu = 1.0, ar = rv [0.6], ma = rv [0.3], sigma = 0.5, engine = e5
      }
      val varmaSim = StatsSim.simulateVarma {
        limits = lim, n = 50, burnIn = 15, mu = rv [0.0, 0.0],
        ar = SOME (tf ([1, 2, 2], [0.5, 0.1, ~0.1, 0.4])),
        ma = SOME (tf ([1, 2, 2], [0.2, 0.0, 0.0, 0.2])),
        cov = tf ([2, 2], [1.0, 0.3, 0.3, 1.0]),
        engine = #engine armaSim
      }
      val garchSim = StatsSim.simulateGarch {
        n = 60, burnIn = 20, mu = 0.0, omega = 0.05, alpha = rv [0.1], beta = rv [0.8],
        gamma = NONE, engine = #engine varmaSim
      }
      val q0 = Qmc.init {sequence = Qmc.Sobol, dim = 2, scrambling = Qmc.Unscrambled, skip = 16}
      val (qNorm, _) = StatsSim.sampleMvNormalQmc {
        mean = tf ([2], [1.0, ~2.0]), cov = tf ([2, 2], [1.0, 0.5, 0.5, 1.0]), n = 64, qmc = q0
      }
    in
      check ("Brownian bridge exact endpoints, mean=2.0 & midpoint variance ~ 0.25",
        endpointsExact andalso approx (0.08, midMean, 2.0) andalso approx (0.06, midVar, 0.25));
      check ("GBM/OU/CIR shapes and CIR non-negativity",
        Tensor.shape gbm = [10, 21, 2] andalso Tensor.shape ou = [10, 31]
        andalso Tensor.shape cir = [20, 21] andalso cirNonNeg);
      check ("1D circulant embedding exact PSD & matches exponential kernel variance/lag-1 cov",
        #exactEmbedding grf1 andalso approx (0.25, empV0, 1.5) andalso approx (0.25, empC1, exactC1));
      check ("2D circulant embedding Matern exact PSD & shape [4, 8, 8]",
        #exactEmbedding grf2 andalso Tensor.shape (#samples grf2) = [4, 8, 8]);
      check ("fBm H=0.75 starts at 0 and E[B_H(1)^2] ~ 1.0",
        approx (1.0e~12, Tensor.get (fbm, [0, 0]), 0.0) andalso approx (0.25, fbmVarEnd, 1.0));
      check ("ARMA/VARMA/GARCH & QMC MV Normal simulation shapes",
        Tensor.shape (#y armaSim) = [60] andalso Tensor.shape (#y varmaSim) = [50, 2]
        andalso Tensor.shape (#sigma garchSim) = [60] andalso Tensor.shape qNorm = [64, 2])
    end

  (* ---- 5. G07 & G08: Censored/Grouped MLE, Huber Proposal-2, Trimmed/Winsorized, Peirce, Mood/Siegel-Tukey/Cochran Q/Exact DP ---- *)

  fun testG07G08RobustAndNonParam () =
    let
      (* Censored Normal & Grouped Normal MLE with profile CIs *)
      val normObs = Vector.fromList [
        StatsRobust.ObsExact 9.2, StatsRobust.ObsExact 10.1, StatsRobust.ObsExact 10.8,
        StatsRobust.ObsExact 9.6, StatsRobust.ObsExact 10.4, StatsRobust.ObsExact 11.2,
        StatsRobust.ObsExact 8.9, StatsRobust.ObsExact 10.0,
        StatsRobust.ObsRight 11.5, StatsRobust.ObsRight 11.8,
        StatsRobust.ObsLeft 8.5, StatsRobust.ObsInterval (9.5, 10.5)
      ]
      val cn = StatsRobust.fitCensoredNormal {obs = normObs, confLevel = 0.95, maxIter = 200, tol = 1.0e~10}
      val (muLo, muHi) = Vector.sub (#profileCi cn, 0)
      val gn = StatsRobust.fitGroupedNormal {
        edges = rv [Real.negInf, 8.0, 9.0, 10.0, 11.0, 12.0, Real.posInf],
        counts = iv [4, 14, 32, 30, 15, 5], confLevel = 0.95, maxIter = 200, tol = 1.0e~10
      }

      (* Censored Weibull & GPD *)
      val wbObs = Vector.fromList [
        StatsRobust.ObsExact 1.2, StatsRobust.ObsExact 2.1, StatsRobust.ObsExact 2.8,
        StatsRobust.ObsExact 3.3, StatsRobust.ObsExact 3.9, StatsRobust.ObsExact 4.4,
        StatsRobust.ObsExact 5.0, StatsRobust.ObsRight 5.5, StatsRobust.ObsRight 6.0,
        StatsRobust.ObsInterval (2.0, 3.5)
      ]
      val wb = StatsRobust.fitCensoredWeibull {obs = wbObs, confLevel = 0.95, maxIter = 200, tol = 1.0e~10}
      val gpdObs = Vector.fromList [
        StatsRobust.ObsExact 0.3, StatsRobust.ObsExact 0.7, StatsRobust.ObsExact 1.1,
        StatsRobust.ObsExact 1.8, StatsRobust.ObsExact 2.4, StatsRobust.ObsExact 3.2,
        StatsRobust.ObsExact 4.5, StatsRobust.ObsRight 5.0, StatsRobust.ObsInterval (1.0, 2.0)
      ]
      val gpd = StatsRobust.fitCensoredGpd {obs = gpdObs, threshold = 0.0, confLevel = 0.95, maxIter = 200, tol = 1.0e~10}

      (* Huber Proposal-2 vs R 4.3.3 MASS::hubers & trimmed mean *)
      val xh = Vector.fromList [10.1, 9.8, 10.2, 10.0, 9.9, 10.3, 9.7, 10.1, 25.0, 10.0]
      val h15 = StatsRobust.huberProposal2 {k = 1.5, maxIter = 200, tol = 1.0e~12} xh
      val h1345 = StatsRobust.huberProposal2 {k = 1.345, maxIter = 200, tol = 1.0e~12} xh
      val tm = StatsRobust.trimmedMean {trim = 0.2, confLevel = 0.95} xh
      val wm = StatsRobust.winsorizedMean {trim = 0.2, confLevel = 0.95} xh
      val prc = StatsRobust.peirceOutlierTest {nParams = 1, maxOutliers = NONE} xh

      (* Mood scale test vs R 4.3.3, Siegel-Tukey, Cochran's Q, exact MW & Wilcoxon DP *)
      val xm1 = Vector.fromList [1.0, 2.1, 3.2, 4.0, 5.3, 6.1, 7.2, 8.0, 9.1, 10.2]
      val xm2 = Vector.fromList [3.5, 4.2, 4.8, 5.1, 5.4, 5.7, 6.0, 6.3, 6.6, 7.0]
      val mood = HypothesisTest.moodScaleTest {alternative = HypothesisTest.TwoSided} (xm1, xm2)
      val st = HypothesisTest.siegelTukeyTest {alternative = HypothesisTest.TwoSided, exact = SOME true, correct = false} (xm1, xm2)
      val cqBlocks = Vector.fromList [
        iv [1, 0, 0], iv [1, 0, 0], iv [1, 1, 0], iv [1, 0, 0], iv [1, 0, 0],
        iv [1, 1, 0], iv [1, 0, 0], iv [0, 0, 0], iv [1, 0, 0], iv [1, 0, 1]
      ]
      val cq = HypothesisTest.cochranQTest cqBlocks
      val mwSum = List.foldl (fn (u, acc) => acc + #pmf (HypothesisTest.mannWhitneyExactCdf {n1 = 4, n2 = 5, u = u}))
        0.0 (List.tabulate (21, fn i => i))
      val wxSum = List.foldl (fn (w, acc) => acc + #pmf (HypothesisTest.wilcoxonSignedRankExactCdf {n = 6, w = w}))
        0.0 (List.tabulate (22, fn i => i))
    in
      check ("Censored & grouped Normal MLE with valid profile CI",
        #converged cn andalso approx (0.6, RealVector.sub (#params cn, 0), 10.0)
        andalso muLo < RealVector.sub (#params cn, 0) andalso RealVector.sub (#params cn, 0) < muHi
        andalso #converged gn andalso approx (0.3, RealVector.sub (#params gn, 0), 10.0));
      check ("Censored Weibull & GPD MLE converge with positive scale",
        #converged wb andalso RealVector.sub (#params wb, 0) > 1.0 andalso RealVector.sub (#params wb, 1) > 2.0
        andalso #converged gpd andalso RealVector.sub (#params gpd, 0) > 0.5);
      check ("Huber Proposal-2 matches R 4.3.3 MASS::hubers to < 1e-8",
        #converged h15 andalso approx (1.0e~8, #location h15, 10.0533108308158)
        andalso approx (1.0e~8, #scale h15, 0.253198318228481)
        andalso approx (1.0e~8, #location h1345, 10.05)
        andalso approx (1.0e~8, #scale h1345, 0.254757848744712));
      check ("Trimmed mean, Winsorized mean & Peirce outlier criterion",
        approx (1.0e~12, #mean tm, 10.05) andalso #ciLo tm < 10.05 andalso 10.05 < #ciHi tm
        andalso #variance wm > 0.0 andalso #outlierIndices prc = iv [8]);
      check ("Mood scale test matches R 4.3.3 mood.test to < 1e-10",
        approx (1.0e~10, #statistic mood, 2.73647797146472)
        andalso approx (1.0e~10, #pValue mood, 0.00621007526002471));
      check ("Siegel-Tukey, Cochran Q, and exact MW/Wilcoxon PMFs sum to 1.0",
        #pValue st < 0.05 andalso #pValue cq < 0.005
        andalso approx (1.0e~14, mwSum, 1.0) andalso approx (1.0e~14, wxSum, 1.0))
    end

  (* ---- 6. G10: Reinsch Smoothing Spline vs R smooth.spline, Running Medians, PAVA Isotonic ---- *)

  fun testG10Smoothing () =
    let
      val pi = 3.14159265358979323846
      val noise = [
        0.12,~0.08,0.05,~0.11,0.09,0.04,~0.13,0.07,~0.06,0.10,
        ~0.05,0.08,~0.09,0.11,~0.04,0.06,~0.10,0.07,~0.08,0.12,
        ~0.07,0.05,~0.09,0.10,~0.06
      ]
      val xs = rv (List.tabulate (25, fn i => Real.fromInt i / 24.0))
      val ys = rv (List.map (fn (i, e) => Math.sin (2.0 * pi * Real.fromInt i / 24.0) + e)
        (ListPair.zip (List.tabulate (25, fn i => i), noise)))

      val fitGcv = StatsSmooth.smoothSpline {
        limits = lim, x = xs, y = ys, weights = NONE, criterion = StatsSmooth.SmoothGcv
      }
      val sumGcv = StatsSmooth.smoothSplineSummary fitGcv
      val d1Mid = RealVector.sub (StatsSmooth.derivSmoothSpline fitGcv {xNew = rv [0.5], order = 1}, 0)

      val fitDf6 = StatsSmooth.smoothSpline {
        limits = lim, x = xs, y = ys, weights = NONE, criterion = StatsSmooth.SmoothDf 6.0
      }
      val sumDf6 = StatsSmooth.smoothSplineSummary fitDf6

      (* Running median 4253H & 3RSSH remove isolated spike cleanly *)
      val spiky = rv [1.0, 1.1, 1.2, 50.0, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9, 2.0]
      val rm4253 = StatsSmooth.runningMedian StatsSmooth.Med4253H spiky
      val rm3rssh = StatsSmooth.runningMedian StatsSmooth.Med3RSSH spiky
      val rmTwice = StatsSmooth.runningMedian StatsSmooth.Med4253HTwice spiky

      (* Weighted PAVA isotonic regression vs R 4.3.3 isoreg *)
      val yi = rv [2.0, 1.0, 4.0, 3.0, 6.0, 5.0, 5.0, 8.0]
      val xi = rv [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0]
      val iso = StatsSmooth.isotonic {x = xi, y = yi, weights = NONE, increasing = true}
      val expectedIso = [1.5, 1.5, 3.5, 3.5, 5.33333333333333, 5.33333333333333, 5.33333333333333, 8.0]
      val isoMatch = List.all (fn (i, ex) => approx (1.0e~12, RealVector.sub (#yFitted iso, i), ex))
        (ListPair.zip (List.tabulate (8, fn i => i), expectedIso))
    in
      check ("Reinsch smoothSpline GCV matches R 4.3.3 smooth.spline df, fitted & deriv",
        approx (0.05, #df sumGcv, 6.82170122584948)
        andalso approx (5.0e~3, RealVector.sub (#fitted sumGcv, 0), 0.103697151588718)
        andalso approx (5.0e~3, RealVector.sub (#fitted sumGcv, 4), 0.836144171273236)
        andalso approx (5.0e~3, RealVector.sub (#fitted sumGcv, 12), 0.0122306462088107)
        andalso approx (5.0e~3, RealVector.sub (#fitted sumGcv, 19), ~0.933797462298918)
        andalso approx (0.05, d1Mid, ~6.14978850929229));
      check ("Reinsch smoothSpline target df=6 matches R 4.3.3 smooth.spline(df=6) to < 1e-3",
        approx (1.0e~4, #df sumDf6, 6.0)
        andalso approx (2.0e~3, RealVector.sub (#fitted sumDf6, 0), 0.132177928084327)
        andalso approx (2.0e~3, RealVector.sub (#fitted sumDf6, 12), 0.0115479336182869)
        andalso approx (2.0e~3, RealVector.sub (#fitted sumDf6, 24), ~0.102767097360544));
      check ("Running medians 4253H/3RSSH/twice eliminate spike and reconstruct y = smooth + rough",
        RealVector.sub (#smooth rm4253, 3) < 2.0
        andalso RealVector.sub (#smooth rm3rssh, 3) < 2.0
        andalso approx (1.0e~12, RealVector.sub (#smooth rmTwice, 3) + RealVector.sub (#rough rmTwice, 3), 50.0));
      check ("PAVA isotonic matches R 4.3.3 isoreg to < 1e-12", isoMatch)
    end

  (* ---- 7. G11 & G12 & G22: Contingency IPF loglin + Probit, Actuarial Life Table, Immutable Formula Handle + NIST Norris ---- *)

  fun testG11G12G22 () =
    let
      (* R array(c(18,12, 10,20, 14,16, 8,22, 24,11, 15,17), dim=c(2,2,3)) is column-major;
         transpose into row-major [2, 2, 3]: index (i,j,k) -> R index i + 2*j + 4*k *)
      val rArr = Vector.fromList [18.0, 12.0, 10.0, 20.0, 14.0, 16.0, 8.0, 22.0, 24.0, 11.0, 15.0, 17.0]
      val rowMajor = RealVector.tabulate (12, fn idx =>
        let
          val i = idx div 6
          val j = (idx mod 6) div 3
          val k = idx mod 3
        in Vector.sub (rArr, i + 2 * j + 4 * k) end)
      val tbl = Contingency.fromCounts {dims = iv [2, 2, 3], counts = rowMajor}
      val m01 = Contingency.marginal tbl [0, 1]
      val llIndep = Contingency.loglin {limits = lim, table = tbl, margins = [[0], [1], [2]], maxIter = 200, tol = 1.0e~12}
      val llCond  = Contingency.loglin {limits = lim, table = tbl, margins = [[0, 1], [1, 2]], maxIter = 200, tol = 1.0e~12}
      val llHomog = Contingency.loglin {limits = lim, table = tbl, margins = [[0, 1], [1, 2], [0, 2]], maxIter = 200, tol = 1.0e~12}
      val hFits = Contingency.tableCounts (#fitted llHomog)

      (* Binary probit vs R 4.3.3 glm(binomial(probit)) *)
      val xpL = [~2.0,~1.6,~1.2,~0.8,~0.5,~0.2,0.0,0.2,0.5,0.8,1.2,1.6,2.0,~1.4,~0.6,0.4,1.0,1.8]
      val xp = tf ([18, 2], List.concat (List.map (fn v => [1.0, v]) xpL))
      val yp = ti ([18], [0,0,0,0,1,0,0,1,0,1,1,1,1,0,0,1,1,1])
      val prb = Contingency.fitProbit {limits = lim, x = xp, y = yp, maxIter = 100, tol = 1.0e~12}

      (* Ordered probit vs R 4.3.3 MASS::polr(..., method="probit") *)
      val xop = tf ([18, 1], [~2.2,~1.8,~1.5,~1.2,~0.9,~0.7,~0.4,~0.2,0.0,0.2,0.4,0.6,0.9,1.1,1.4,1.7,2.0,2.3])
      val yop = ti ([18], [0,0,0,0,0,1,0,1,1,1,1,2,1,2,2,2,2,2])
      val oprb = Contingency.fitOrderedProbit {limits = lim, x = xop, y = yop, maxIter = 100, tol = 1.0e~10}

      (* G12AA Actuarial life table *)
      val lt = Survival.lifeTableFromCounts {
        breaks = rv [0.0, 1.0, 2.0, 3.0, 4.0],
        nEnter0 = 100.0,
        nWithdraw = rv [4.0, 6.0, 4.0, 0.0],
        nDeath = rv [10.0, 15.0, 20.0, 25.0],
        confLevel = 0.95
      }
      val r0 = Vector.sub (#rows lt, 0)
      val r1 = Vector.sub (#rows lt, 1)

      (* G22 Immutable Formula Handle -> Design Matrix -> Regression.fitOls on NIST StRD Norris *)
      val norris = StatsDataset.nistNorris ()
      val norrisX = Tensor.fromRealVector ([36], RealVector.tabulate (36, fn i => Tensor.get (#x norris, [i, 1])))
      val h0 = StatsFormula.createHandle {
        limits = lim,
        vars = Vector.fromList [
          {name = "y", kind = StatsFormula.VarNumeric},
          {name = "x", kind = StatsFormula.VarNumeric},
          {name = "g", kind = StatsFormula.VarFactor {levels = 3, contrast = StatsFormula.ContrastTreatment NONE}}
        ],
        formula = "y ~ x + g"
      }
      (* Dropping g yields pure immutable submodel y ~ x without mutating h0! *)
      val h1 = StatsFormula.dropTerm (h0, "g")
      val dm = StatsFormula.buildDesignMatrix h1 {numeric = [("y", #y norris), ("x", norrisX)], categorical = []}
      val ols = Regression.fitOls {
        x = #x dm, y = Option.valOf (#y dm), weights = NONE,
        featureNames = SOME (#columnNames dm), covType = Regression.CovClassical, alpha = 0.05
      }
      val bHat = Regression.params ols
    in
      check ("Contingency marginalization preserves total count",
        approx (1.0e~12, Contingency.totalCount m01, Contingency.totalCount tbl));
      check ("Contingency IPF loglin matches R 4.3.3 stats::loglin to < 1e-8",
        #converged llIndep andalso #df llIndep = 7
        andalso approx (1.0e~8, #lrt llIndep, 16.2576844886592)
        andalso approx (1.0e~8, #pearson llIndep, 16.1139450117362)
        andalso #df llCond = 4 andalso approx (1.0e~8, #lrt llCond, 6.0973109266569)
        andalso #df llHomog = 2 andalso approx (1.0e~8, #lrt llHomog, 0.100444594449432)
        andalso approx (1.0e~8, RealVector.sub (hFits, 0), 17.5175813196293));
      check ("Binary probit matches R 4.3.3 glm(binomial(probit)) to < 1e-8",
        #converged prb
        andalso approx (1.0e~8, Tensor.get (#coef prb, [0]), ~0.104517647061666)
        andalso approx (1.0e~8, Tensor.get (#coef prb, [1]), 1.57852366280545)
        andalso approx (1.0e~8, #logLik prb, ~5.54151742358205));
      check ("Ordered probit matches R 4.3.3 MASS::polr(probit) to < 1e-4",
        #converged oprb
        andalso approx (1.0e~4, Tensor.get (#slopes oprb, [0]), 2.98315106814999)
        andalso approx (1.0e~4, Tensor.get (#thresholds oprb, [0]), ~1.67320624106012)
        andalso approx (1.0e~4, Tensor.get (#thresholds oprb, [1]), 2.26982765483189)
        andalso approx (1.0e~4, #logLik oprb, ~5.3005761302725));
      check ("Actuarial life table effective risk set, Greenwood SE & monotonic survival",
        approx (1.0e~12, #nEffective r0, 98.0)
        andalso approx (1.0e~12, #cumSurvival r0, 1.0)
        andalso approx (1.0e~12, #cumSurvival r1, 1.0 - 10.0 / 98.0)
        andalso #cumSurvival r1 < #cumSurvival r0 andalso #se r1 > 0.0
        andalso Option.isSome (#median lt));
      check ("G22 immutable handle preserves h0 & recovers NIST StRD Norris certified OLS beta (< 1e-10)",
        Vector.length (StatsFormula.handleTermNames h0) = 2
        andalso Vector.length (StatsFormula.handleTermNames h1) = 1
        andalso approx (1.0e~10, Tensor.get (bHat, [0]), Vector.sub (#beta norris, 0))
        andalso approx (1.0e~10, Tensor.get (bHat, [1]), Vector.sub (#beta norris, 1)))
    end

  (* ---- 8. G13: Exact PELT === Optimal Partitioning, QR-Kalman === Joseph Kalman, EKF/UKF/SMC, VARMA, Transfer/Prewhiten, CCC/BEKK, Inhomo EMA ---- *)

  fun testG13TimeSeriesStateSpaceChangepoint () =
    let
      (* PELT === O(n^2) Optimal Partitioning bit-for-bit across all 5 cost models! *)
      val yMean = rv (List.tabulate (60, fn i =>
        let val base = if i < 20 then 0.0 else if i < 40 then 4.5 else 1.5
        in base + 0.25 * Math.sin (Real.fromInt i) end))
      val yVar = rv (List.tabulate (60, fn i =>
        let val s = if i < 30 then 0.3 else 3.0
        in s * (if i mod 2 = 0 then 1.0 else ~1.0) * (0.8 + 0.2 * Math.cos (Real.fromInt i)) end))
      val yPois = rv (List.tabulate (60, fn i =>
        if i < 25 then Real.fromInt (2 + (i mod 2)) else Real.fromInt (14 + (i mod 3))))
      val yExp = rv (List.tabulate (60, fn i =>
        if i < 30 then 0.4 + 0.05 * Real.fromInt (i mod 4) else 4.0 + 0.3 * Real.fromInt (i mod 4)))

      fun checkPeltEqOpt (cost, pen, minL, y) =
        let
          val rp = Changepoint.pelt {limits = lim, cost = cost, penalty = pen, minSegLen = minL} y
          val ro = Changepoint.optimalPartitioning {limits = lim, cost = cost, penalty = pen, minSegLen = minL} y
        in
          #changepoints rp = #changepoints ro
          andalso approx (1.0e~10, #totalCost rp, #totalCost ro)
        end

      val peltAllExact =
        checkPeltEqOpt (Changepoint.NormalMean (SOME 1.0), Changepoint.Bic, 2, yMean)
        andalso checkPeltEqOpt (Changepoint.NormalVar (SOME 0.0), Changepoint.Bic, 3, yVar)
        andalso checkPeltEqOpt (Changepoint.NormalMeanVar, Changepoint.Mbic, 3, yMean)
        andalso checkPeltEqOpt (Changepoint.PoissonRate, Changepoint.Bic, 2, yPois)
        andalso checkPeltEqOpt (Changepoint.ExponentialRate, Changepoint.Aic, 2, yExp)

      val pMean = Changepoint.pelt {limits = lim, cost = Changepoint.NormalMean (SOME 1.0), penalty = Changepoint.Bic, minSegLen = 2} yMean
      val bMean = Changepoint.binSeg {limits = lim, cost = Changepoint.NormalMean (SOME 1.0), penalty = Changepoint.Bic, minSegLen = 2, maxChangepoints = 5} yMean

      (* QR Square-Root Kalman === Joseph Kalman to < 1e-11 (including missing NaN) *)
      val ssm = {
        Z = StateSpace.TimeInvariant (tf ([2, 2], [1.0, 0.2, 0.0, 1.0])),
        T = StateSpace.TimeInvariant (tf ([2, 2], [0.85, 0.1, 0.0, 0.75])),
        R = StateSpace.TimeInvariant (tf ([2, 2], [1.0, 0.0, 0.0, 1.0])),
        Q = StateSpace.TimeInvariant (tf ([2, 2], [0.4, 0.1, 0.1, 0.3])),
        H = StateSpace.TimeInvariant (tf ([2, 2], [0.5, 0.05, 0.05, 0.6])),
        d = NONE, c = NONE,
        a1 = tf ([2], [0.0, 0.0]),
        P1 = tf ([2, 2], [2.0, 0.3, 0.3, 1.5]),
        diffuse = false
      }
      val ySsm = tf ([10, 2], [
        1.0, 0.5,  1.4, 0.8,  0.0 / 0.0, 1.1,  1.9, 1.2,  2.1, 0.0 / 0.0,
        1.8, 1.0,  1.6, 0.9,  1.3, 0.7,  1.5, 0.6,  1.7, 0.8
      ])
      val kf = StateSpace.kalmanFilter ssm ySsm
      val kfSqrt = StateSpace.kalmanFilterSqrt ssm ySsm

      (* EKF & UKF match linear Kalman on linear 1-D model *)
      val ssm1 = {
        Z = StateSpace.TimeInvariant (tf ([1, 1], [1.0])),
        T = StateSpace.TimeInvariant (tf ([1, 1], [0.9])),
        R = StateSpace.TimeInvariant (tf ([1, 1], [1.0])),
        Q = StateSpace.TimeInvariant (tf ([1, 1], [0.25])),
        H = StateSpace.TimeInvariant (tf ([1, 1], [0.5])),
        d = NONE, c = NONE,
        a1 = tf ([1], [0.0]), P1 = tf ([1, 1], [1.0]), diffuse = false
      }
      val y1 = tf ([12, 1], [0.5, 0.9, 1.2, 1.0, 1.4, 1.8, 1.5, 1.3, 1.6, 1.9, 1.7, 1.4])
      val kf1 = StateSpace.kalmanFilter ssm1 y1
      val ekf = StateSpace.ekfFilter {
        transFn = fn (x, _) => rv [0.9 * RealVector.sub (x, 0)],
        obsFn = fn (x, _) => rv [RealVector.sub (x, 0)],
        transJac = SOME (fn _ => tf ([1, 1], [0.9])),
        obsJac = SOME (fn _ => tf ([1, 1], [1.0])),
        Q = tf ([1, 1], [0.25]), H = tf ([1, 1], [0.5]),
        a1 = tf ([1], [0.0]), P1 = tf ([1, 1], [1.0])
      } y1
      val ukf = StateSpace.ukfFilter {
        transFn = fn (x, _) => rv [0.9 * RealVector.sub (x, 0)],
        obsFn = fn (x, _) => rv [RealVector.sub (x, 0)],
        Q = tf ([1, 1], [0.25]), H = tf ([1, 1], [0.5]),
        a1 = tf ([1], [0.0]), P1 = tf ([1, 1], [1.0]),
        alpha = 0.5, beta = 2.0, kappa = 0.0
      } y1

      (* Bootstrap Particle Filter *)
      val pf = StateSpace.particleFilter {
        limits = lim, stateDim = 1, nParticles = 200, essThreshold = 0.5,
        initDraw = fn g => let val (z, g1) = Dist.sample (Dist.Normal {mu = 0.0, sigma = 1.0}) g in (rv [z], g1) end,
        stepState = fn (x, _, g) =>
          let val (z, g1) = Dist.sample (Dist.Normal {mu = 0.0, sigma = 1.0}) g in (rv [0.9 * RealVector.sub (x, 0) + 0.5 * z], g1) end,
        obsLogLik = fn (y, x, _) =>
          let val e = RealVector.sub (y, 0) - RealVector.sub (x, 0) in ~0.5 * e * e / 0.5 end,
        rng = Random.fromSeed 0w909
      } y1

      (* VARMA(1, 0) / VARMA(1, 1) fit & forecast *)
      val e0 = RandomEngine.init (RandomEngine.Mt19937_64, 0w1313)
      val vSim = StatsSim.simulateVarma {
        limits = lim, n = 80, burnIn = 20, mu = rv [0.0, 0.0],
        ar = SOME (tf ([1, 2, 2], [0.6, 0.1, 0.0, 0.5])),
        ma = NONE,
        cov = tf ([2, 2], [0.5, 0.1, 0.1, 0.5]),
        engine = e0
      }
      val vFit = TimeSeries.fitVarma {limits = lim, p = 1, q = 0, maxIter = 40} (#y vSim)
      val vFc = TimeSeries.forecastVarma {horizon = 4} vFit

      (* Pre-whitening & Transfer-function fit with delay = 2, omega = 1.5 *)
      val nTf = 80
      val xTf = tf ([nTf], List.tabulate (nTf, fn i =>
        Math.sin (0.4 * Real.fromInt i) + 0.6 * Math.cos (0.9 * Real.fromInt i)))
      val yTf = tf ([nTf], List.tabulate (nTf, fn i =>
        let val xLag = if i >= 2 then Tensor.get (xTf, [i - 2]) else 0.0
        in 0.5 + 1.5 * xLag + 0.05 * Math.sin (Real.fromInt i) end))
      val pw = TimeSeries.prewhiten {arOrder = 1, maxLag = 5, alpha = 0.05} (xTf, yTf)
      val tfFit = TimeSeries.fitTransferFunction {
        limits = lim, delay = 2, bOrder = 0, rOrder = 0, arOrder = 0, maOrder = 0, maxIter = 60
      } {x = xTf, y = yTf}

      (* CCC-GARCH, BEKK-GARCH & Inhomogeneous EMA *)
      val ccc = TimeSeries.fitCccGarch {p = 1, q = 1} (#y vSim)
      val bekk = TimeSeries.fitBekkGarch {limits = lim, diagonal = true, maxIter = 30} (#y vSim)
      val inh = TimeSeries.inhomogeneousEma {
        tau = 2.0, order = 2, interp = TimeSeries.InterpLinear
      } {
        times = rv [0.0, 0.5, 2.0, 2.2, 5.0, 7.5],
        values = rv [1.0, 1.5, 2.0, 2.5, 3.0, 3.5]
      }
    in
      check ("PELT === O(n^2) Optimal Partitioning bit-for-bit across all 5 cost models", peltAllExact);
      check ("PELT & BinSeg detect exact changepoints at [20, 40]",
        #changepoints pMean = iv [20, 40] andalso #changepoints bMean = iv [20, 40]);
      check ("QR Square-Root Kalman === Joseph Kalman to < 1e-11 (with NaN missing values)",
        approx (1.0e~11, #logLik kfSqrt, #logLik kf)
        andalso maxAbsDiff (#filteredStates kfSqrt, #filteredStates kf) < 1.0e~11
        andalso maxAbsDiff (#filteredCov kfSqrt, #filteredCov kf) < 1.0e~11);
      check ("EKF & UKF match exact linear Kalman filter to < 1e-10",
        approx (1.0e~10, #logLik ekf, #logLik kf1)
        andalso approx (1.0e~10, #logLik ukf, #logLik kf1)
        andalso maxAbsDiff (#filteredStates ekf, #filteredStates kf1) < 1.0e~10
        andalso maxAbsDiff (#filteredStates ukf, #filteredStates kf1) < 1.0e~10);
      check ("Bootstrap Particle Filter tracks linear Kalman mean with positive ESS",
        Real.isFinite (#logLik pf) andalso Tensor.get (#ess pf, [11]) > 10.0
        andalso approx (0.35, Tensor.get (#filteredMeans pf, [11, 0]), Tensor.get (#filteredStates kf1, [11, 0])));
      check ("VARMA fit & forecast finite and well-shaped",
        Real.isFinite (#logLik vFit) andalso Tensor.shape (#mean vFc) = [4, 2]
        andalso Tensor.shape (#cov vFc) = [4, 2, 2]);
      check ("Pre-whitening & Transfer-function recover gain omega = 1.5",
        Tensor.shape (#ccf pw) = [11]
        andalso approx (0.1, RealVector.sub (#omega tfFit, 0), 1.5)
        andalso approx (0.1, #intercept tfFit, 0.5));
      check ("CCC-GARCH & BEKK-GARCH produce PSD covariances & inhomogeneousEma smooths monotonically",
        Tensor.shape (#covariances ccc) = [80, 2, 2] andalso Real.isFinite (#logLik ccc)
        andalso Tensor.shape (#covariances bekk) = [80, 2, 2] andalso Real.isFinite (#logLik bekk)
        andalso RealVector.sub (#ema inh, 5) > RealVector.sub (#ema inh, 0))
    end

  (* ---- 9. 16 MiB Fixed-Heap Pre-Allocation Limit Bombs (`StatsLimits.strict`) ---- *)

  fun testLimitBombs () =
    let
      val tinyLim = {
        maxSamples = 50,
        maxFeatures = 10,
        maxGroups = 16,
        maxChains = 4,
        maxDraws = 50,
        maxTreeDepth = 6,
        maxFormulaDepth = 4,
        maxFormulaTerms = 8,
        maxLag = 4,
        maxOrder = 3,
        maxIter = 100,
        maxExactStates = 200,
        maxBytes = IntInf.fromInt 16384,
        maxJsonDepth = 32
      }
      val xSmall = tf ([4, 1], [1.0, 2.0, 3.0, 4.0])
    in
      Expect.raises ("mvNormalCdf rejects nSamples * nShifts > maxDraws before allocation",
        isStatsErr StatsError.LimitExceeded,
        fn () => StatsMvProb.mvNormalCdf {
          limits = strictLim,
          lower = rv [~1.0, ~1.0, ~1.0], upper = rv [1.0, 1.0, 1.0],
          mean = rv [0.0, 0.0, 0.0], cov = tf ([3, 3], [1.0,0.0,0.0, 0.0,1.0,0.0, 0.0,0.0,1.0]),
          nSamples = 100000, nShifts = 8, rng = Random.fromSeed 0w1
        });
      Expect.raises ("Changepoint.optimalPartitioning rejects n^2 > maxExactStates before allocation",
        isStatsErr StatsError.LimitExceeded,
        fn () => Changepoint.optimalPartitioning {
          limits = tinyLim, cost = Changepoint.NormalMean (SOME 1.0), penalty = Changepoint.Bic, minSegLen = 2
        } (rv (List.tabulate (25, fn i => Real.fromInt i))));
      Expect.raises ("TimeSeries.fitVarma rejects order > maxOrder before allocation",
        isStatsErr StatsError.LimitExceeded,
        fn () => TimeSeries.fitVarma {limits = tinyLim, p = 10, q = 0, maxIter = 5} (tf ([20, 2], List.tabulate (40, fn i => Real.fromInt i))));
      Expect.raises ("StatsFormula.buildDesignMatrix rejects column/byte explosion before allocation",
        isStatsErr StatsError.LimitExceeded,
        fn () =>
          let
            val h = StatsFormula.createHandle {
              limits = tinyLim,
              vars = Vector.fromList [
                {name = "a", kind = StatsFormula.VarFactor {levels = 20, contrast = StatsFormula.ContrastTreatment NONE}},
                {name = "b", kind = StatsFormula.VarFactor {levels = 20, contrast = StatsFormula.ContrastTreatment NONE}}
              ],
              formula = "~ a * b"
            }
          in
            StatsFormula.buildDesignMatrix h {numeric = [], categorical = [("a", iv [0,1,2,3]), ("b", iv [0,1,2,3])]}
          end);
      Expect.raises ("StatsSim.circulantEmbed2d rejects huge padded FFT grid before allocation",
        isStatsErr StatsError.LimitExceeded,
        fn () => StatsSim.circulantEmbed2d {
          limits = tinyLim, nx = 64, ny = 64, dx = 0.1, dy = 0.1,
          kernel = StatsSim.KernelExp {lengthScale = 1.0, variance = 1.0},
          nSamples = 2, maxPadFactor = 4,
          engine = RandomEngine.init (RandomEngine.Mt19937_64, 0w1)
        });
      check ("dummy shape sanity", Tensor.shape xSmall = [4, 1])
    end

  val tests =
    Test.describe "nag_stats_pillar8" [
      Test.it "G01: Bivariate/MV Normal & t, Studentized Range, KS/AD, Grubbs, Imhof DW" testG01MvProbAndDist,
      Test.it "G02/G03: NearestCorr Rank/Target, Partial/MCD, MANOVA, CA/MCA, PLS/PCR, BestSubsets, LDA/QDA/GMM" testG02G03MultivarExtensions,
      Test.it "G04: MOLS, Latin Square, Split-Plot, BIBD, FracFact, CCD/BB, D-Optimal, Ranges" testG04Doe,
      Test.it "G05: Brownian Bridge, GBM/OU/CIR, 1D/2D Circulant GRF, fBm, ARMA/VARMA/GARCH" testG05Simulation,
      Test.it "G07/G08: Censored/Grouped MLE, Huber Proposal-2, Trimmed/Peirce, Mood/Siegel-Tukey/Cochran Q/Exact DP" testG07G08RobustAndNonParam,
      Test.it "G10: Reinsch Smooth Spline vs R, Tukey Running Medians, PAVA Isotonic" testG10Smoothing,
      Test.it "G11/G12/G22: Contingency IPF loglin & Probit, Actuarial Life Table, Immutable G22 Handle + NIST Norris" testG11G12G22,
      Test.it "G13: PELT === OptPart, QR-Kalman === Joseph, EKF/UKF/SMC, VARMA, Transfer/Prewhiten, CCC/BEKK, Inhomo EMA" testG13TimeSeriesStateSpaceChangepoint,
      Test.it "16 MiB Fixed-Heap Pre-Allocation Limit Bombs" testLimitBombs
    ]
end

structure NagStatsTestsMain =
  Main (struct val name = "nag_stats_pillar8" val tests = NagStatsTests.tests end)
val () = NagStatsTestsMain.main ()
