(* libraries: test/unit collections random tensor sparse math/algebra math/float fft stats/core stats/multivar stats compat/nag/stats *)
(* End-to-end tests for lib/compat/nag/stats covering all 12 NAG chapters
   (G01-G05, G07, G08, G10-G13, G22), short names, nag_* long aliases,
   and pure immutable handles for G05 and G22. *)
structure NagStatsCompatTests =
struct
  val check = Expect.that
  val lim = StatsLimits.default

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun rv (xs : real list) : RealVector.vector = RealVector.fromList xs
  fun iv (xs : int list) : int vector = Vector.fromList xs
  fun tf (sh : int list, xs : real list) : Tensor.f64 = Tensor.fromRealVector (sh, RealVector.fromList xs)
  fun ti (sh : int list, xs : int list) : Tensor.i64 = Tensor.fromList TensorDtype.i64 (sh, List.map Int64.fromInt xs)

  fun testG01G02G03 () =
    let
      (* G01 *)
      val s = NagG01.g01aa (Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0])
      val pN = NagG01.nag_prob_normal 0.0
      val pBiv = NagG01.g01ha {x = 0.0, y = 0.0, rho = 0.5}
      val pTuk = NagG01.nag_prob_studentized_range {q = 3.5, nGroups = 4, df = 12.0}
      val qTuk = NagG01.g01fm {p = 0.95, nGroups = 4, df = 12.0}
      val ksSf = NagG01.g01ey {n = 10, d = 0.40925}

      (* G02 *)
      val aMat = tf ([3, 3], [1.0, 0.9, 0.9,  0.9, 1.0, ~0.9,  0.9, ~0.9, 1.0])
      val nc = NagG02.g02aa {limits = lim, matrix = aMat, tol = 1.0e~7, maxIter = 200}
      val ncRank = NagG02.nag_correg_corrmat_nearest_rank {
        limits = lim, matrix = aMat, rank = 2, strictRank = false, minDiag = 1.0e~4, tol = 1.0e~7, maxIter = 200
      }
      val xReg = tf ([10, 2], [1.0,1.0, 1.0,2.0, 1.0,3.0, 1.0,4.0, 1.0,5.0, 1.0,6.0, 1.0,7.0, 1.0,8.0, 1.0,9.0, 1.0,10.0])
      val yReg = tf ([10], [3.1, 4.9, 6.9, 9.1, 11.1, 12.9, 14.9, 17.1, 19.1, 20.9])
      val ols = NagG02.nag_correg_linregm_fit {
        x = xReg, y = yReg, weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05
      }
      val bs = NagG02.g02ef {limits = lim, x = tf ([10, 2], [1.0,1.0, 2.0,1.0, 3.0,0.0, 4.0,0.0, 5.0,1.0, 6.0,1.0, 7.0,0.0, 8.0,0.0, 9.0,1.0, 10.0,1.0]), y = yReg, maxSize = NONE, criterion = StatsMultivar.SubsetBic}

      (* G03 *)
      val yM = tf ([12, 2], [
        1.0, 1.1,  1.2, 0.9,  0.8, 1.0,  1.1, 1.2,
        5.0, 5.1,  5.2, 4.9,  4.8, 5.0,  5.1, 5.2,
        9.0, 1.0,  9.2, 1.2,  8.8, 0.9,  9.1, 1.1
      ])
      val gM = ti ([12], [0,0,0,0, 1,1,1,1, 2,2,2,2])
      val pca = NagG03.g03aa {limits = lim, data = yM, nComponents = SOME 2, standardize = false}
      val man = NagG03.nag_mv_manova {limits = lim, data = yM, groups = gM}
      val lda = NagG03.g03da {limits = lim, x = yM, y = gM, priors = NONE, shrinkage = SOME 0.05}
      val (gmm, _) = NagG03.nag_mv_gmm_cluster {
        limits = lim, data = yM, k = 3, covType = StatsCluster.DiagCov,
        regCovar = 1.0e~3, maxIter = 50, tol = 1.0e~6, nInit = 2, rng = Random.fromSeed 0w3
      }
    in
      check ("G01 short + long aliases match",
        approx (1.0e~12, #mean s, 3.0) andalso approx (1.0e~14, pN, 0.5)
        andalso approx (1.0e~12, pBiv, 1.0 / 3.0)
        andalso approx (1.0e~4, pTuk, 0.884907) andalso approx (1.0e~3, qTuk, 4.1987)
        andalso approx (1.0e~2, ksSf, 0.05));
      check ("G02 nearest corr, OLS & best subsets",
        #converged nc andalso Tensor.shape (#matrix ncRank) = [3, 3]
        andalso approx (0.2, Tensor.get (Regression.params ols, [1]), 2.0)
        andalso #features (#overallBest bs) = iv [0]);
      check ("G03 PCA, MANOVA, LDA & GMM",
        Tensor.shape (#scores pca) = [12, 2]
        andalso #pValue (#wilks man) < 1.0e~6
        andalso Tensor.shape (StatsDiscrim.predictLda lda yM) = [12]
        andalso #converged (StatsCluster.gmmSummary gmm))
    end

  fun testG04G05G07G08 () =
    let
      (* G04 *)
      val mols = NagG04.nag_doe_mols {n = 4}
      val bibd = NagG04.g04ec {v = 7, k = 3, r = 3}
      val ccd = NagG04.nag_doe_ccd {k = 2, alpha = NONE, centerPoints = 2}

      (* G05 pure immutable PRNG & QMC handles *)
      val rng0 = NagG05.g05kf (RandomEngine.Mt19937_64, 0w42)
      val rngA = NagG05.nag_rand_leap_frog {streams = 2, index = 0} rng0
      val rngB = NagG05.g05kj (IntInf.fromInt 10, rng0)
      val (u0, _) = NagG05.g05sa (5, rng0)
      val (u0Again, _) = NagG05.nag_rand_basic (5, rng0)
      val (uA, _) = NagG05.g05sa (3, rngA)
      val (uB, _) = NagG05.g05sa (3, rngB)
      val q0 = NagG05.g05yl {sequence = Qmc.Sobol, dim = 2, scrambling = Qmc.Unscrambled, skip = 8}
      val (qPts, _) = NagG05.nag_rand_quasi_uniform (4, q0)
      val grf = NagG05.g05zm {
        limits = lim, n = 16, dx = 0.25,
        kernel = StatsSim.KernelExp {lengthScale = 0.5, variance = 1.0},
        nSamples = 2, maxPadFactor = 8, engine = rng0
      }

      (* G07 *)
      val xh = Vector.fromList [10.1, 9.8, 10.2, 10.0, 9.9, 10.3, 9.7, 10.1, 25.0, 10.0]
      val hub = NagG07.g07db {k = 1.5, maxIter = 100, tol = 1.0e~10} xh
      val trm = NagG07.nag_univar_trimmed_mean {trim = 0.2, confLevel = 0.95} xh
      val prc = NagG07.g07da {nParams = 1, maxOutliers = NONE} xh

      (* G08 *)
      val xm1 = Vector.fromList [1.0, 2.1, 3.2, 4.0, 5.3, 6.1, 7.2, 8.0, 9.1, 10.2]
      val xm2 = Vector.fromList [3.5, 4.2, 4.8, 5.1, 5.4, 5.7, 6.0, 6.3, 6.6, 7.0]
      val mood = NagG08.g08ba {alternative = HypothesisTest.TwoSided} (xm1, xm2)
      val st = NagG08.nag_siegel_tukey {alternative = HypothesisTest.TwoSided, exact = SOME true, correct = false} (xm1, xm2)
    in
      check ("G04 MOLS, BIBD & CCD",
        Vector.length mols = 3 andalso #b bibd = 7 andalso Tensor.shape ccd = [10, 2]);
      check ("G05 immutable PRNG repeatability, QMC & 1D circulant GRF",
        approx (1.0e~15, RealVector.sub (u0, 0), RealVector.sub (u0Again, 0))
        andalso RealVector.length uA = 3 andalso RealVector.length uB = 3
        andalso Vector.length qPts = 4 andalso #exactEmbedding grf);
      check ("G07 Huber Proposal-2, trimmed mean & Peirce",
        approx (1.0e~8, #location hub, 10.05331083)
        andalso approx (1.0e~12, #mean trm, 10.05) andalso #outlierIndices prc = iv [8]);
      check ("G08 Mood & Siegel-Tukey scale tests",
        #pValue mood < 0.01 andalso #pValue st < 0.05)
    end

  fun testG10G11G12G13G22 () =
    let
      (* G10 *)
      val xs = rv [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]
      val ys = rv [0.0, 0.35, 0.65, 0.85, 0.95, 1.0]
      val sp = NagG10.g10ab {limits = lim, x = xs, y = ys, weights = NONE, criterion = StatsSmooth.SmoothDf 4.0}
      val ev = NagG10.nag_smooth_eval_spline sp (rv [0.5])
      val iso = NagG10.g10za {x = xs, y = rv [2.0, 1.0, 3.0, 2.5, 5.0, 4.5], weights = NONE, increasing = true}

      (* G11 *)
      val obs = ti ([6, 2], [0,0, 0,1, 1,0, 1,1, 0,0, 1,1])
      val tbl = NagG11.g11ba {dims = iv [2, 2], observations = obs}
      val ll = NagG11.nag_contab_loglin_ipf {limits = lim, table = tbl, margins = [[0], [1]], maxIter = 100, tol = 1.0e~10}

      (* G12 *)
      val lt = NagG12.g12ab {
        breaks = rv [0.0, 1.0, 2.0, 3.0], nEnter0 = 50.0,
        nWithdraw = rv [2.0, 4.0, 0.0], nDeath = rv [5.0, 8.0, 10.0], confLevel = 0.95
      }
      val km = NagG12.nag_surviv_kaplan_meier {
        time = tf ([4], [1.0, 2.0, 3.0, 4.0]), event = ti ([4], [1, 0, 1, 1]),
        entry = NONE, weights = NONE, confLevel = 0.95
      }

      (* G13 *)
      val yCp = rv [0.0, 0.1, ~0.1, 0.0, 0.1, 0.0, 5.0, 5.1, 4.9, 5.0, 5.1, 5.0]
      val cp = NagG13.g13na {limits = lim, cost = Changepoint.NormalMean (SOME 1.0), penalty = Changepoint.Bic, minSegLen = 2} yCp
      val cpBin = NagG13.nag_tsa_cp_binary {limits = lim, cost = Changepoint.NormalMean (SOME 1.0), penalty = Changepoint.Bic, minSegLen = 2, maxChangepoints = 3} yCp
      val ssm1 = {
        Z = StateSpace.TimeInvariant (tf ([1, 1], [1.0])),
        T = StateSpace.TimeInvariant (tf ([1, 1], [0.9])),
        R = StateSpace.TimeInvariant (tf ([1, 1], [1.0])),
        Q = StateSpace.TimeInvariant (tf ([1, 1], [0.2])),
        H = StateSpace.TimeInvariant (tf ([1, 1], [0.4])),
        d = NONE, c = NONE, a1 = tf ([1], [0.0]), P1 = tf ([1, 1], [1.0]), diffuse = false
      }
      val kfs = NagG13.nag_tsa_kalman_sqrt ssm1 (tf ([5, 1], [1.0, 1.2, 1.1, 1.3, 1.4]))

      (* G22 immutable formula handle *)
      val h0 = NagG22.g22ya {
        limits = lim,
        vars = Vector.fromList [
          {name = "y", kind = StatsFormula.VarNumeric},
          {name = "x", kind = StatsFormula.VarNumeric},
          {name = "z", kind = StatsFormula.VarNumeric}
        ],
        formula = "y ~ x"
      }
      val h1 = NagG22.nag_lm_formula_add_term (h0, "z")
      val h2 = NagG22.g22yd (h1, "x")
      val dm = NagG22.nag_lm_design_matrix h1 {
        numeric = [("y", tf ([3], [1.0, 2.0, 3.0])), ("x", tf ([3], [1.0, 2.0, 3.0])), ("z", tf ([3], [4.0, 5.0, 6.0]))],
        categorical = []
      }
    in
      check ("G10 smooth spline & PAVA isotonic",
        RealVector.length ev = 1 andalso RealVector.sub (ev, 0) > 0.6
        andalso approx (1.0e~12, RealVector.sub (#yFitted iso, 0), 1.5));
      check ("G11 crosstab & IPF loglin",
        #converged ll andalso #df ll = 1);
      check ("G12 actuarial life table & Kaplan-Meier",
        Vector.length (#rows lt) = 3 andalso approx (1.0e~12, Option.valOf (#median km), 3.0));
      check ("G13 PELT, BinSeg & QR square-root Kalman",
        #changepoints cp = iv [6] andalso #changepoints cpBin = iv [6]
        andalso Real.isFinite (#logLik kfs));
      check ("G22 immutable handle chaining & design matrix",
        Vector.length (NagG22.g22yf h0) = 1
        andalso Vector.length (NagG22.nag_lm_formula_terms h1) = 2
        andalso Vector.length (NagG22.g22yf h2) = 1
        andalso Tensor.shape (#x dm) = [3, 3])
    end

  val tests =
    Test.describe "compat/nag/stats" [
      Test.it "NagG01, NagG02, NagG03" testG01G02G03,
      Test.it "NagG04, NagG05, NagG07, NagG08" testG04G05G07G08,
      Test.it "NagG10, NagG11, NagG12, NagG13, NagG22" testG10G11G12G13G22
    ]
end

structure NagStatsCompatTestsMain =
  Main (struct val name = "compat/nag/stats" val tests = NagStatsCompatTests.tests end)
val () = NagStatsCompatTestsMain.main ()
