(* libraries: test/unit collections random tensor sparse math/algebra math/float stats/core stats/multivar *)
(* Comprehensive unit tests and mathematical self-verifiers for StatsMultivar. *)
structure StatsMultivarTests =
struct
  val check = Expect.that
  val lim = StatsLimits.default

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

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

  fun gemmNN (a, b) =
    Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE}

  fun gemmTN (a, b) =
    Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE}

  fun gemmNT (a, b) =
    Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = a, b = b, beta = 0.0, c = NONE}

  fun rvSum (rv : RealVector.vector) : real =
    let
      val n = RealVector.length rv
      fun lp (i, acc) = if i >= n then acc else lp (i + 1, acc + RealVector.sub (rv, i))
    in lp (0, 0.0) end

  fun centerCols (x : Tensor.f64) : Tensor.f64 =
    let
      val mu = Tensor.mean {axes = SOME [0], keepdims = true} x
    in
      Tensor.sub (x, mu)
    end

  (* ---- 1. PCA Tests ---- *)

  fun testPca () =
    let
      val g0 = Random.fromSeed 0w101
      val (zRaw, g1) = Tensor.randNormal {mean = 0.0, std = 1.0} [80, 4] g0
      val _ = g1
      val mix = Tensor.fromList TensorDtype.f64 ([4, 4], [
        3.0,  1.2,  0.4,  0.1,
        0.0,  2.0, ~0.8,  0.2,
        0.0,  0.0,  0.9,  0.3,
        0.0,  0.0,  0.0,  0.2
      ])
      val shift = Tensor.fromList TensorDtype.f64 ([1, 4], [10.0, ~5.0, 2.5, 100.0])
      val x = Tensor.add (gemmNN (zRaw, mix), shift)
      val resFull = StatsMultivar.pca {
        limits = lim, data = x, nComponents = NONE, standardize = false
      }
      val comps = #components resFull
      val scores = #scores resFull
      val ev = #explainedVariance resFull
      val evr = #explainedVarianceRatio resFull
      val sv = #singularValues resFull
      val eye4 = Tensor.identity TensorDtype.f64 4
      val orthoErr = frobDiff (gemmNT (comps, comps), eye4)
      val xc = centerCols x
      val reconErr = frobDiff (gemmNN (scores, comps), xc)
      (* Sample covariance trace equals sum of explained variances *)
      val covMat = Blas.gemm {
        transA = Blas.Trans, transB = Blas.NoTrans,
        alpha = 1.0 / 79.0, a = xc, b = xc, beta = 0.0, c = NONE
      }
      val covTrace = rvSum (Tensor.toRealVector (Tensor.contiguous (Tensor.diag (covMat, 0))))
      val evSum = rvSum (Tensor.toRealVector ev)
      val evrSum = rvSum (Tensor.toRealVector evr)
      (* Score covariance equals diag(explainedVariance) *)
      val scoreCov = Blas.gemm {
        transA = Blas.Trans, transB = Blas.NoTrans,
        alpha = 1.0 / 79.0, a = scores, b = scores, beta = 0.0, c = NONE
      }
      val scoreCovErr = frobDiff (scoreCov, Tensor.diag (ev, 0))
      (* Partial PCA k = 2 agrees with top 2 of full PCA *)
      val res2 = StatsMultivar.pca {
        limits = lim, data = x, nComponents = SOME 2, standardize = false
      }
      val svFullRv = Tensor.toRealVector sv
      val sv2Rv = Tensor.toRealVector (#singularValues res2)
      val partMatch =
        Tensor.shape (#components res2) = [2, 4]
        andalso Tensor.shape (#scores res2) = [80, 2]
        andalso approx (1.0e~11, RealVector.sub (svFullRv, 0), RealVector.sub (sv2Rv, 0))
        andalso approx (1.0e~11, RealVector.sub (svFullRv, 1), RealVector.sub (sv2Rv, 1))
        andalso rvSum (Tensor.toRealVector (#explainedVarianceRatio res2)) < 1.0
      (* Standardized PCA: sum of explained variances equals p = 4 *)
      val resStd = StatsMultivar.pca {
        limits = lim, data = x, nComponents = NONE, standardize = true
      }
      val stdEvSum = rvSum (Tensor.toRealVector (#explainedVariance resStd))
      val stdEvrSum = rvSum (Tensor.toRealVector (#explainedVarianceRatio resStd))
      (* Constant column with standardize = true stays finite *)
      val xConstCol = Tensor.fromList TensorDtype.f64 ([5, 2], [
        1.0, 7.0,
        2.0, 7.0,
        3.0, 7.0,
        4.0, 7.0,
        5.0, 7.0
      ])
      val resConst = StatsMultivar.pca {
        limits = lim, data = xConstCol, nComponents = NONE, standardize = true
      }
      val constOk =
        approx (1.0e~11, rvSum (Tensor.toRealVector (#explainedVariance resConst)), 1.0)
        andalso RealVector.all Real.isFinite (Tensor.toRealVector (#scores resConst))
    in
      check ("pca components orthonormal", orthoErr < 1.0e~12);
      check ("pca exact reconstruction", reconErr < 1.0e~11);
      check ("pca explainedVariance sum equals covariance trace", approx (1.0e~11, evSum, covTrace));
      check ("pca explainedVarianceRatio sums to 1", approx (1.0e~12, evrSum, 1.0));
      check ("pca scores covariance equals diag(explainedVariance)", scoreCovErr < 1.0e~11);
      check ("pca partial k=2 matches top 2 components", partMatch);
      check ("pca standardized explainedVariance sums to p",
        approx (1.0e~11, stdEvSum, 4.0) andalso approx (1.0e~12, stdEvrSum, 1.0));
      check ("pca standardized handles zero-variance column", constOk);
      Expect.raises ("pca rejects nComponents > min(n, p)",
        isStatsErr StatsError.InvalidConfig,
        fn () => StatsMultivar.pca {limits = lim, data = x, nComponents = SOME 5, standardize = false});
      Expect.raises ("pca rejects NaN input",
        isStatsErr StatsError.NonFiniteInput,
        fn () => StatsMultivar.pca {
          limits = lim,
          data = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 0.0 / 0.0, 2.0, 3.0]),
          nComponents = NONE,
          standardize = false
        })
    end

  (* ---- 2. Factor Loading Rotations (All 6) ---- *)

  fun orthomaxCriterion (lMat : Tensor.f64, w : real) : real =
    let
      val p = Tensor.dim (lMat, 0)
      val k = Tensor.dim (lMat, 1)
      val rv = Tensor.toRealVector (Tensor.contiguous lMat)
      val wOverP = w / Real.fromInt p
      fun colLp (c, acc) =
        if c >= k then acc
        else
          let
            fun rowLp (i, s2, s4) =
              if i >= p then (s2, s4)
              else
                let val v2 = let val v = RealVector.sub (rv, i * k + c) in v * v end
                in rowLp (i + 1, s2 + v2, s4 + v2 * v2) end
            val (s2, s4) = rowLp (0, 0.0, 0.0)
          in
            colLp (c + 1, acc + s4 - wOverP * s2 * s2)
          end
    in
      0.25 * colLp (0, 0.0)
    end

  fun testRotateLoadings () =
    let
      (* Clean 2-factor simple structure scrambled by a 37-degree rotation *)
      val lTrue = Tensor.fromList TensorDtype.f64 ([6, 2], [
        0.85, 0.05,
        0.80, 0.02,
        0.78, ~0.04,
        0.04, 0.88,
        ~0.03, 0.82,
        0.06, 0.79
      ])
      val theta = 0.65
      val cT = Math.cos theta
      val sT = Math.sin theta
      val qScramble = Tensor.fromList TensorDtype.f64 ([2, 2], [cT, ~sT, sT, cT])
      val lScrambled = gemmNN (lTrue, qScramble)
      val commOrig = gemmNT (lScrambled, lScrambled)
      val eye2 = Tensor.identity TensorDtype.f64 2

      val rNone = StatsMultivar.rotateLoadings {
        loadings = lScrambled, rotation = StatsMultivar.NoRotation,
        kaiserNormalize = true, maxIter = 200, tol = 1.0e~10
      }
      val rVar = StatsMultivar.rotateLoadings {
        loadings = lScrambled, rotation = StatsMultivar.Varimax,
        kaiserNormalize = false, maxIter = 200, tol = 1.0e~10
      }
      val rQuart = StatsMultivar.rotateLoadings {
        loadings = lScrambled, rotation = StatsMultivar.Quartimax,
        kaiserNormalize = false, maxIter = 200, tol = 1.0e~10
      }
      val rEqua = StatsMultivar.rotateLoadings {
        loadings = lScrambled, rotation = StatsMultivar.Equamax,
        kaiserNormalize = true, maxIter = 200, tol = 1.0e~10
      }
      val rPromax = StatsMultivar.rotateLoadings {
        loadings = lScrambled, rotation = StatsMultivar.Promax 4.0,
        kaiserNormalize = true, maxIter = 200, tol = 1.0e~10
      }
      val rOblim0 = StatsMultivar.rotateLoadings {
        loadings = lScrambled, rotation = StatsMultivar.Oblimin 0.0,
        kaiserNormalize = false, maxIter = 400, tol = 1.0e~8
      }
      val rOblimHalf = StatsMultivar.rotateLoadings {
        loadings = lScrambled, rotation = StatsMultivar.Oblimin 0.5,
        kaiserNormalize = true, maxIter = 400, tol = 1.0e~8
      }

      fun checkObliqueInvariants (name : string, res : {rotated : Tensor.f64, transform : Tensor.f64,
                                                        factorCorr : Tensor.f64, converged : bool}) =
        let
          val t = #transform res
          val rot = #rotated res
          val phi = #factorCorr res
          val k = Tensor.dim (phi, 0)
          val phiRv = Tensor.toRealVector (Tensor.contiguous phi)
          val diagOk =
            let fun lp i = if i >= k then true else approx (1.0e~12, RealVector.sub (phiRv, i * k + i), 1.0) andalso lp (i + 1)
            in lp 0 end
          val symErr = frobDiff (phi, Tensor.transpose2d phi)
          val tttInv = Lapack.inv (gemmTN (t, t))
          val phiRelErr = frobDiff (phi, tttInv)
          val prodErr = frobDiff (rot, gemmNN (lScrambled, t))
          val reprod = gemmNT (gemmNN (rot, phi), rot)
          val covInvErr = frobDiff (reprod, commOrig)
        in
          check (name ^ " converged & rotated = L @ T", #converged res andalso prodErr < 1.0e~11);
          check (name ^ " factorCorr symmetric unit-diag & (T^T T)^-1",
            diagOk andalso symErr < 1.0e~12 andalso phiRelErr < 1.0e~9);
          check (name ^ " covariance invariance L_rot @ Phi @ L_rot^T = L @ L^T", covInvErr < 1.0e~10)
        end

      (* 3-factor test for Equamax vs Varimax/Quartimax *)
      val l3 = Tensor.fromList TensorDtype.f64 ([9, 3], [
        0.70, 0.45, 0.15,
        0.65, 0.50, ~0.10,
        0.60, 0.40, 0.25,
        0.35, ~0.65, 0.30,
        0.30, ~0.70, 0.20,
        0.40, ~0.55, 0.35,
        0.20, 0.15, ~0.80,
        0.25, 0.20, ~0.75,
        0.15, 0.10, ~0.85
      ])
      val r3Equa = StatsMultivar.rotateLoadings {
        loadings = l3, rotation = StatsMultivar.Equamax,
        kaiserNormalize = false, maxIter = 200, tol = 1.0e~10
      }
      val r3Oblim = StatsMultivar.rotateLoadings {
        loadings = l3, rotation = StatsMultivar.Oblimin 0.0,
        kaiserNormalize = true, maxIter = 400, tol = 1.0e~8
      }
    in
      check ("NoRotation is identity",
        #converged rNone
        andalso frobDiff (#rotated rNone, lScrambled) < 1.0e~12
        andalso frobDiff (#transform rNone, eye2) < 1.0e~12
        andalso frobDiff (#factorCorr rNone, eye2) < 1.0e~12);
      check ("Varimax orthogonal & strictly increases criterion",
        #converged rVar
        andalso frobDiff (gemmTN (#transform rVar, #transform rVar), eye2) < 1.0e~12
        andalso frobDiff (gemmNT (#rotated rVar, #rotated rVar), commOrig) < 1.0e~11
        andalso orthomaxCriterion (#rotated rVar, 1.0) > orthomaxCriterion (lScrambled, 1.0) + 0.05);
      check ("Quartimax orthogonal & strictly increases criterion",
        #converged rQuart
        andalso frobDiff (gemmTN (#transform rQuart, #transform rQuart), eye2) < 1.0e~12
        andalso frobDiff (gemmNT (#rotated rQuart, #rotated rQuart), commOrig) < 1.0e~11
        andalso orthomaxCriterion (#rotated rQuart, 0.0) > orthomaxCriterion (lScrambled, 0.0) + 0.05);
      check ("Equamax orthogonal & preserves communalities (2f & 3f)",
        #converged rEqua andalso #converged r3Equa
        andalso frobDiff (gemmTN (#transform r3Equa, #transform r3Equa), Tensor.identity TensorDtype.f64 3) < 1.0e~11
        andalso frobDiff (gemmNT (#rotated r3Equa, #rotated r3Equa), gemmNT (l3, l3)) < 1.0e~11
        andalso orthomaxCriterion (#rotated r3Equa, 1.5) >= orthomaxCriterion (l3, 1.5));
      checkObliqueInvariants ("Promax(4.0)", rPromax);
      checkObliqueInvariants ("Oblimin(0.0)", rOblim0);
      checkObliqueInvariants ("Oblimin(0.5)", rOblimHalf);
      check ("Oblimin 3-factor invariance",
        #converged r3Oblim
        andalso frobDiff (gemmNT (gemmNN (#rotated r3Oblim, #factorCorr r3Oblim), #rotated r3Oblim),
                          gemmNT (l3, l3)) < 1.0e~10);
      Expect.raises ("Promax rejects kappa <= 1.0",
        isStatsErr StatsError.InvalidConfig,
        fn () => StatsMultivar.rotateLoadings {
          loadings = lScrambled, rotation = StatsMultivar.Promax 1.0,
          kaiserNormalize = true, maxIter = 100, tol = 1.0e~6
        })
    end

  (* ---- 3. Maximum Likelihood Factor Analysis ---- *)

  fun testFactorAnalysis () =
    let
      (* Synthetic 2-factor model: p = 6, m = 2, n = 400 *)
      val n = 400
      val p = 6
      val g0 = Random.fromSeed 0w2026
      val (fMat, g1) = Tensor.randNormal {mean = 0.0, std = 1.0} [n, 2] g0
      val (eMat, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [n, p] g1
      val lamTrue = Tensor.fromList TensorDtype.f64 ([p, 2], [
        0.90, 0.00,
        0.85, 0.00,
        0.80, 0.00,
        0.00, 0.88,
        0.00, 0.82,
        0.00, 0.78
      ])
      val noiseStd = Tensor.fromList TensorDtype.f64 ([1, p], [0.436, 0.527, 0.600, 0.475, 0.572, 0.626])
      val x = Tensor.add (gemmNT (fMat, lamTrue), Tensor.mul (eMat, noiseStd))

      val fa2Var = StatsMultivar.factorAnalysis {
        limits = lim, data = x, nFactors = 2, rotation = StatsMultivar.Varimax,
        maxIter = 200, tol = 1.0e~7
      }
      val fa2Promax = StatsMultivar.factorAnalysis {
        limits = lim, data = x, nFactors = 2, rotation = StatsMultivar.Promax 4.0,
        maxIter = 200, tol = 1.0e~7
      }
      val fa1 = StatsMultivar.factorAnalysis {
        limits = lim, data = x, nFactors = 1, rotation = StatsMultivar.NoRotation,
        maxIter = 200, tol = 1.0e~7
      }

      (* Check reproduced correlation matrix diag ~= 1 and matches sample correlation matrix *)
      val rep2 = Tensor.add (
        gemmNT (gemmNN (#loadings fa2Var, #factorCorr fa2Var), #loadings fa2Var),
        Tensor.diag (#uniquenesses fa2Var, 0))
      val rep2Promax = Tensor.add (
        gemmNT (gemmNN (#loadings fa2Promax, #factorCorr fa2Promax), #loadings fa2Promax),
        Tensor.diag (#uniquenesses fa2Promax, 0))
      val repDiagErr = maxAbsDiff (Tensor.diag (rep2, 0), Tensor.ones TensorDtype.f64 [p])
      val uniqRv = Tensor.toRealVector (#uniquenesses fa2Var)
      val uniqBounded = RealVector.all (fn u => u >= 1.0e~4 andalso u <= 1.0) uniqRv
      val pVal2 = Dist.sf (Dist.ChiSquare {df = Real.fromInt (#df fa2Var)}) (#chiSqStat fa2Var)
    in
      check ("factorAnalysis 2-factor converged with df = 4",
        #converged fa2Var andalso #df fa2Var = 4
        andalso Tensor.shape (#loadings fa2Var) = [6, 2]
        andalso Tensor.shape (#uniquenesses fa2Var) = [6]);
      check ("factorAnalysis uniquenesses in (0, 1] and diag(Sigma_hat) ~= 1",
        uniqBounded andalso repDiagErr < 1.0e~4);
      check ("factorAnalysis Bartlett chi-square fits true 2-factor model",
        #chiSqStat fa2Var >= 0.0 andalso #chiSqStat fa2Var < 20.0 andalso pVal2 > 0.001);
      check ("factorAnalysis 2-factor beats misspecified 1-factor logLik & chiSq",
        #logLik fa2Var > #logLik fa1 + 50.0 andalso #chiSqStat fa1 > #chiSqStat fa2Var + 100.0);
      check ("factorAnalysis Varimax and Promax reproduce identical Sigma_hat & logLik",
        approx (1.0e~10, #logLik fa2Var, #logLik fa2Promax)
        andalso approx (1.0e~10, #chiSqStat fa2Var, #chiSqStat fa2Promax)
        andalso frobDiff (rep2, rep2Promax) < 1.0e~9);
      Expect.raises ("factorAnalysis rejects df < 0 (p=4, m=2)",
        isStatsErr StatsError.InvalidConfig,
        fn () => StatsMultivar.factorAnalysis {
          limits = lim, data = Tensor.slice (x, [Tensor.All, Tensor.Range {start = SOME 0, stop = SOME 4, step = NONE}]),
          nFactors = 2, rotation = StatsMultivar.NoRotation, maxIter = 50, tol = 1.0e~6
        })
    end

  (* ---- 4. Canonical Correlation Analysis (CCA) ---- *)

  fun testCca () =
    let
      val n = 300
      val g0 = Random.fromSeed 0w303
      val (uLat, g1) = Tensor.randNormal {mean = 0.0, std = 1.0} [n, 3] g0
      val (ex, g2) = Tensor.randNormal {mean = 0.0, std = 1.0} [n, 3] g1
      val (ey, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [n, 3] g2
      (* True canonical correlations ~ 0.90, 0.55, 0.0 *)
      val rTrue = Tensor.fromList TensorDtype.f64 ([1, 3], [0.90, 0.55, 0.0])
      val sComp = Tensor.fromList TensorDtype.f64 ([1, 3], [Math.sqrt (1.0 - 0.81), Math.sqrt (1.0 - 0.3025), 1.0])
      val xLat = Tensor.add (uLat, Tensor.mul (ex, Tensor.scalar TensorDtype.f64 0.001))
      val yLat = Tensor.add (Tensor.mul (uLat, rTrue), Tensor.mul (ey, sComp))
      (* Apply invertible linear mixings A, B to verify affine invariance *)
      val mixA = Tensor.fromList TensorDtype.f64 ([3, 3], [
        1.5,  0.4, ~0.2,
        0.2, ~1.1,  0.5,
        ~0.3, 0.6,  1.3
      ])
      val mixB = Tensor.fromList TensorDtype.f64 ([3, 3], [
        0.9, ~0.5,  0.3,
        0.4,  1.4, ~0.2,
        ~0.2, 0.3,  1.1
      ])
      val x = gemmNN (xLat, mixA)
      val y = gemmNN (yLat, mixB)

      val res = StatsMultivar.cca {limits = lim, x = x, y = y}
      val corrs = Tensor.toRealVector (#correlations res)
      val wilks = Tensor.toRealVector (#wilksLambda res)
      val pVals = Tensor.toRealVector (#pValues res)
      val invNm1 = 1.0 / Real.fromInt (n - 1)
      val eye3 = Tensor.identity TensorDtype.f64 3
      val xsCov = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = invNm1,
                             a = #xScores res, b = #xScores res, beta = 0.0, c = NONE}
      val ysCov = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = invNm1,
                             a = #yScores res, b = #yScores res, beta = 0.0, c = NONE}
      val xyCov = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = invNm1,
                             a = #xScores res, b = #yScores res, beta = 0.0, c = NONE}
      val xc = centerCols x
      val yc = centerCols y
      val xScoreErr = frobDiff (#xScores res, gemmNN (xc, #xWeights res))
      val yScoreErr = frobDiff (#yScores res, gemmNN (yc, #yWeights res))
      val w0Expect = (1.0 - RealVector.sub (corrs, 0) * RealVector.sub (corrs, 0))
                     * (1.0 - RealVector.sub (corrs, 1) * RealVector.sub (corrs, 1))
                     * (1.0 - RealVector.sub (corrs, 2) * RealVector.sub (corrs, 2))
      (* 1-D CCA exact agreement with Pearson |r| and F_{1, n-2} p-value *)
      val x1 = Tensor.slice (xLat, [Tensor.All, Tensor.Range {start = SOME 0, stop = SOME 1, step = NONE}])
      val y1 = Tensor.slice (yLat, [Tensor.All, Tensor.Range {start = SOME 0, stop = SOME 1, step = NONE}])
      val res1 = StatsMultivar.cca {limits = lim, x = x1, y = y1}
      val r1 = RealVector.sub (Tensor.toRealVector (#correlations res1), 0)
      val fExact = (r1 * r1 / (1.0 - r1 * r1)) * Real.fromInt (n - 2)
      val pExact = Dist.sf (Dist.FisherF {df1 = 1.0, df2 = Real.fromInt (n - 2)}) fExact
      val pGot = RealVector.sub (Tensor.toRealVector (#pValues res1), 0)
    in
      check ("cca recovers true canonical correlations",
        approx (0.06, RealVector.sub (corrs, 0), 0.90)
        andalso approx (0.08, RealVector.sub (corrs, 1), 0.55)
        andalso RealVector.sub (corrs, 2) < 0.15);
      check ("cca canonical scores orthonormal & cross-diagonal",
        frobDiff (xsCov, eye3) < 1.0e~11
        andalso frobDiff (ysCov, eye3) < 1.0e~11
        andalso frobDiff (xyCov, Tensor.diag (#correlations res, 0)) < 1.0e~11);
      check ("cca scores = centered @ weights",
        xScoreErr < 1.0e~10 andalso yScoreErr < 1.0e~10);
      check ("cca Wilks lambda & significance p-values",
        approx (1.0e~12, RealVector.sub (wilks, 0), w0Expect)
        andalso RealVector.sub (pVals, 0) < 1.0e~10
        andalso RealVector.sub (pVals, 1) < 1.0e~6
        andalso RealVector.sub (pVals, 2) > 0.01);
      check ("cca 1-D matches exact F_{1, n-2} p-value", approx (1.0e~12, pGot, pExact));
      Expect.raises ("cca rejects row mismatch",
        isStatsErr StatsError.ShapeMismatch,
        fn () => StatsMultivar.cca {
          limits = lim, x = x,
          y = Tensor.slice (y, [Tensor.Range {start = SOME 0, stop = SOME 10, step = NONE}, Tensor.All])
        });
      Expect.raises ("cca rejects insufficient observations",
        isStatsErr StatsError.InsufficientData,
        fn () => StatsMultivar.cca {
          limits = lim,
          x = Tensor.slice (x, [Tensor.Range {start = SOME 0, stop = SOME 5, step = NONE}, Tensor.All]),
          y = Tensor.slice (y, [Tensor.Range {start = SOME 0, stop = SOME 5, step = NONE}, Tensor.All])
        })
    end

  (* ---- 5. Classical MDS ---- *)

  fun testMdsClassical () =
    let
      val pts = Tensor.fromList TensorDtype.f64 ([8, 2], [
        0.0, 0.0,
        2.0, 0.0,
        2.0, 3.0,
        0.0, 3.0,
        1.0, 1.5,
        ~1.0, 2.0,
        3.5, 1.0,
        1.2, ~1.5
      ])
      val dMat = Tensor.pdist Tensor.DistEuclidean pts
      val res = StatsMultivar.mdsClassical {limits = lim, distMatrix = dMat, nComponents = 2}
      val dRec = Tensor.pdist Tensor.DistEuclidean (#coords res)
      val distErr = frobDiff (dMat, dRec)
      val evRv = Tensor.toRealVector (#eigenvalues res)
      (* Non-Euclidean dissimilarity matrix violating triangle inequality *)
      val dNonEuc = Tensor.fromList TensorDtype.f64 ([4, 4], [
        0.0, 1.0, 1.0, 5.0,
        1.0, 0.0, 1.0, 1.0,
        1.0, 1.0, 0.0, 1.0,
        5.0, 1.0, 1.0, 0.0
      ])
      val resNE = StatsMultivar.mdsClassical {limits = lim, distMatrix = dNonEuc, nComponents = 2}
    in
      check ("mdsClassical recovers Euclidean pairwise distances exactly", distErr < 1.0e~11);
      check ("mdsClassical goodnessOfFit = 1.0 on exact 2D Euclidean distances",
        approx (1.0e~11, #goodnessOfFit res, 1.0)
        andalso RealVector.length evRv = 8
        andalso RealVector.sub (evRv, 0) > 0.0
        andalso RealVector.sub (evRv, 1) > 0.0
        andalso Real.abs (RealVector.sub (evRv, 2)) < 1.0e~11);
      check ("mdsClassical detects non-Euclideanity (GOF < 1.0)",
        #goodnessOfFit resNE > 0.0 andalso #goodnessOfFit resNE < 0.99);
      Expect.raises ("mdsClassical rejects non-square matrix",
        isStatsErr StatsError.ShapeMismatch,
        fn () => StatsMultivar.mdsClassical {limits = lim, distMatrix = pts, nComponents = 2})
    end

  (* ---- 6. Procrustes Alignment ---- *)

  fun testProcrustes () =
    let
      val src = Tensor.fromList TensorDtype.f64 ([7, 3], [
        1.0,  0.0,  0.5,
        0.0,  2.0, ~1.0,
        ~1.5, 0.5,  1.2,
        2.0, ~1.0,  0.3,
        0.4,  1.5,  2.1,
        ~0.8, ~1.2, ~0.7,
        1.2,  0.8, ~1.5
      ])
      (* Proper 3D rotation R in SO(3): Rz(0.7) * Rx(-0.5) *)
      val c1 = Math.cos 0.7 and s1 = Math.sin 0.7
      val c2 = Math.cos (~0.5) and s2 = Math.sin (~0.5)
      val rz = Tensor.fromList TensorDtype.f64 ([3, 3], [c1, ~s1, 0.0, s1, c1, 0.0, 0.0, 0.0, 1.0])
      val rx = Tensor.fromList TensorDtype.f64 ([3, 3], [1.0, 0.0, 0.0, 0.0, c2, ~s2, 0.0, s2, c2])
      val rTrue = gemmNN (rz, rx)
      val scaleTrue = 2.75
      val transTrue = Tensor.fromList TensorDtype.f64 ([3], [3.0, ~1.5, 4.2])
      val transRow = Tensor.reshape (transTrue, [1, 3])
      val tgt = Tensor.add (Tensor.mul (gemmNN (src, rTrue), Tensor.scalar TensorDtype.f64 scaleTrue), transRow)

      val resSim = StatsMultivar.procrustes {
        target = tgt, source = src, allowScaling = true, allowReflection = false
      }
      val detSim = Tensor.item (Lapack.det (#rotation resSim))

      (* Pure reflection target (det = -1) *)
      val reflMat = Tensor.fromList TensorDtype.f64 ([3, 3], [
        1.0, 0.0, 0.0,
        0.0, 1.0, 0.0,
        0.0, 0.0, ~1.0
      ])
      val tgtRefl = gemmNN (src, gemmNN (rTrue, reflMat))
      val resReflAllow = StatsMultivar.procrustes {
        target = tgtRefl, source = src, allowScaling = false, allowReflection = true
      }
      val resReflBlock = StatsMultivar.procrustes {
        target = tgtRefl, source = src, allowScaling = false, allowReflection = false
      }
    in
      check ("procrustes similarity zero-residual recovery",
        #residualNorm resSim < 1.0e~11
        andalso approx (1.0e~11, #scale resSim, scaleTrue)
        andalso approx (1.0e~11, detSim, 1.0)
        andalso frobDiff (#rotation resSim, rTrue) < 1.0e~11
        andalso frobDiff (#translation resSim, transTrue) < 1.0e~11
        andalso frobDiff (#aligned resSim, tgt) < 1.0e~11);
      check ("procrustes reflection allowed vs blocked",
        #residualNorm resReflAllow < 1.0e~11
        andalso approx (1.0e~11, Tensor.item (Lapack.det (#rotation resReflAllow)), ~1.0)
        andalso approx (1.0e~11, Tensor.item (Lapack.det (#rotation resReflBlock)), 1.0)
        andalso #residualNorm resReflBlock > 0.5);
      Expect.raises ("procrustes rejects shape mismatch",
        isStatsErr StatsError.ShapeMismatch,
        fn () => StatsMultivar.procrustes {
          target = tgt, source = Tensor.identity TensorDtype.f64 3,
          allowScaling = true, allowReflection = true
        })
    end

  (* ---- 7. Nearest Correlation Matrix (Qi-Sun 2006) ---- *)

  fun testNearestCorrelation () =
    let
      (* Classic Higham (2002) / Qi-Sun (2006) 3x3 indefinite matrix:
         Exact analytical solution has X01 = X12 = a where 4*a^3 - a - 1 = 0,
         a = 0.7606898534022839, X02 = 2*a^2 - 1 = 0.1572981062004651. *)
      val a3 = Tensor.fromList TensorDtype.f64 ([3, 3], [
        1.0, 1.0, 0.0,
        1.0, 1.0, 1.0,
        0.0, 1.0, 1.0
      ])
      val r3 = StatsMultivar.nearestCorrelation {
        limits = lim, matrix = a3, weights = NONE, minEigenvalue = 0.0, tol = 1.0e~12, maxIter = 100
      }
      val x3 = #matrix r3
      val x3Rv = Tensor.toRealVector (Tensor.contiguous x3)
      val ev3 = Tensor.toRealVector (Lapack.eigvalsh {uplo = Lapack.Lower} x3)
      val aExact = 0.7606898534022839
      val cExact = 2.0 * aExact * aExact - 1.0

      (* 6x6 indefinite noisy correlation matrix *)
      val a6 = Tensor.fromList TensorDtype.f64 ([6, 6], [
        1.0,  0.9,  0.8, ~0.7,  0.5,  0.6,
        0.9,  1.0,  0.9,  0.8, ~0.6,  0.4,
        0.8,  0.9,  1.0,  0.9,  0.7, ~0.8,
        ~0.7, 0.8,  0.9,  1.0,  0.9,  0.7,
        0.5, ~0.6,  0.7,  0.9,  1.0,  0.9,
        0.6,  0.4, ~0.8,  0.7,  0.9,  1.0
      ])
      val r6 = StatsMultivar.nearestCorrelation {
        limits = lim, matrix = a6, weights = NONE, minEigenvalue = 0.0, tol = 1.0e~11, maxIter = 100
      }
      val x6 = #matrix r6
      val ev6 = Tensor.toRealVector (Lapack.eigvalsh {uplo = Lapack.Lower} x6)
      (* Variational inequality KKT optimality check: <X* - A, C - X*> >= -1e-8 for valid corr C *)
      val kktOk =
        let
          val x6Rv = Tensor.toRealVector (Tensor.contiguous x6)
          val a6Rv = Tensor.toRealVector (Tensor.contiguous a6)
          val eye6Rv = Tensor.toRealVector (Tensor.identity TensorDtype.f64 6)
          (* Build a second non-trivial valid correlation matrix C2 from normalized rows *)
          val (gRaw, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [6, 6] (Random.fromSeed 0w77)
          val gGram = gemmNT (gRaw, gRaw)
          val dDiag = Tensor.sqrt (Tensor.diag (gGram, 0))
          val c2 = Tensor.div (gGram, gemmNT (Tensor.reshape (dDiag, [6, 1]), Tensor.reshape (dDiag, [6, 1])))
          val c2Rv = Tensor.toRealVector (Tensor.contiguous c2)
          fun innerDiff (cRv : RealVector.vector) : real =
            let
              fun lp (idx, acc) =
                if idx >= 36 then acc
                else
                  let
                    val gx = RealVector.sub (x6Rv, idx) - RealVector.sub (a6Rv, idx)
                    val dc = RealVector.sub (cRv, idx) - RealVector.sub (x6Rv, idx)
                  in lp (idx + 1, acc + gx * dc) end
            in lp (0, 0.0) end
        in
          innerDiff eye6Rv >= ~1.0e~8 andalso innerDiff c2Rv >= ~1.0e~8
        end

      (* Minimum eigenvalue floor tau = 0.15 *)
      val r6Tau = StatsMultivar.nearestCorrelation {
        limits = lim, matrix = a6, weights = NONE, minEigenvalue = 0.15, tol = 1.0e~11, maxIter = 100
      }
      val ev6Tau = Tensor.toRealVector (Lapack.eigvalsh {uplo = Lapack.Lower} (#matrix r6Tau))

      (* 1-D diagonal W-norm weights *)
      val w1d = Tensor.fromList TensorDtype.f64 ([6], [10.0, 10.0, 1.0, 1.0, 1.0, 1.0])
      val r6W1 = StatsMultivar.nearestCorrelation {
        limits = lim, matrix = a6, weights = SOME w1d, minEigenvalue = 0.0, tol = 1.0e~10, maxIter = 100
      }
      val ev6W1 = Tensor.toRealVector (Lapack.eigvalsh {uplo = Lapack.Lower} (#matrix r6W1))
      fun w1Frob (xMat : Tensor.f64) : real =
        let
          val xRv = Tensor.toRealVector (Tensor.contiguous xMat)
          val aRv = Tensor.toRealVector (Tensor.contiguous a6)
          val wRv = Tensor.toRealVector w1d
          fun iLp (i, acc) =
            if i >= 6 then Math.sqrt acc
            else
              let
                fun jLp (j, a) =
                  if j >= 6 then a
                  else
                    let val d = RealVector.sub (xRv, i * 6 + j) - RealVector.sub (aRv, i * 6 + j)
                    in jLp (j + 1, a + RealVector.sub (wRv, i) * RealVector.sub (wRv, j) * d * d) end
              in iLp (i + 1, jLp (0, acc)) end
        in iLp (0, 0.0) end

      (* 2-D Hadamard weights *)
      val hMat = Tensor.fromList TensorDtype.f64 ([3, 3], [
        1.0, 10.0, 1.0,
        10.0, 1.0, 1.0,
        1.0, 1.0, 1.0
      ])
      val r3H = StatsMultivar.nearestCorrelation {
        limits = lim, matrix = a3, weights = SOME hMat, minEigenvalue = 0.0, tol = 1.0e~8, maxIter = 200
      }
      val x3HRv = Tensor.toRealVector (Tensor.contiguous (#matrix r3H))
      val ev3H = Tensor.toRealVector (Lapack.eigvalsh {uplo = Lapack.Lower} (#matrix r3H))

      (* Already valid correlation matrix -> 0 iterations *)
      val rValid = StatsMultivar.nearestCorrelation {
        limits = lim, matrix = x3, weights = NONE, minEigenvalue = 0.0, tol = 1.0e~12, maxIter = 50
      }
    in
      check ("nearestCorrelation 3x3 exact analytical cubic root & quadratic convergence",
        #converged r3 andalso #iterations r3 <= 12
        andalso approx (1.0e~10, RealVector.sub (x3Rv, 1), aExact)
        andalso approx (1.0e~10, RealVector.sub (x3Rv, 5), aExact)
        andalso approx (1.0e~10, RealVector.sub (x3Rv, 2), cExact)
        andalso RealVector.sub (ev3, 0) >= ~1.0e~11);
      check ("nearestCorrelation 6x6 PSD, unit diag, symmetric & KKT optimal",
        #converged r6 andalso #iterations r6 <= 20
        andalso RealVector.sub (ev6, 0) >= ~1.0e~11
        andalso maxAbsDiff (Tensor.diag (x6, 0), Tensor.ones TensorDtype.f64 [6]) < 1.0e~13
        andalso frobDiff (x6, Tensor.transpose2d x6) < 1.0e~13
        andalso kktOk);
      check ("nearestCorrelation minEigenvalue=0.15 strictly enforced",
        #converged r6Tau
        andalso RealVector.sub (ev6Tau, 0) >= 0.15 - 1.0e~10
        andalso maxAbsDiff (Tensor.diag (#matrix r6Tau, 0), Tensor.ones TensorDtype.f64 [6]) < 1.0e~13
        andalso #frobError r6Tau > #frobError r6);
      check ("nearestCorrelation 1-D diagonal W-norm optimal & PSD",
        #converged r6W1 andalso RealVector.sub (ev6W1, 0) >= ~1.0e~10
        andalso #frobError r6W1 < w1Frob x6);
      check ("nearestCorrelation 2-D Hadamard weights pulls heavily weighted entry closer",
        #converged r3H andalso RealVector.sub (ev3H, 0) >= ~1.0e~10
        andalso RealVector.sub (x3HRv, 1) > RealVector.sub (x3Rv, 1) + 0.05);
      check ("nearestCorrelation already-valid matrix has zero error",
        #converged rValid andalso #iterations rValid = 0 andalso #frobError rValid < 1.0e~11);
      Expect.raises ("nearestCorrelation rejects minEigenvalue > 1.0",
        isStatsErr StatsError.InvalidConfig,
        fn () => StatsMultivar.nearestCorrelation {
          limits = lim, matrix = a3, weights = NONE, minEigenvalue = 1.1, tol = 1.0e~8, maxIter = 50
        })
    end

  (* ---- 8. K-Means Clustering ---- *)

  fun testKMeans () =
    let
      val g0 = Random.fromSeed 0w404
      val (b0, g1) = Tensor.randNormal {mean = 0.0, std = 0.25} [20, 2] g0
      val (b1, g2) = Tensor.randNormal {mean = 0.0, std = 0.25} [20, 2] g1
      val (b2, g3) = Tensor.randNormal {mean = 0.0, std = 0.25} [20, 2] g2
      val c0 = Tensor.add (b0, Tensor.fromList TensorDtype.f64 ([1, 2], [0.0, 0.0]))
      val c1 = Tensor.add (b1, Tensor.fromList TensorDtype.f64 ([1, 2], [10.0, 0.0]))
      val c2 = Tensor.add (b2, Tensor.fromList TensorDtype.f64 ([1, 2], [5.0, 9.0]))
      val data = Tensor.concat {axis = 0} [c0, c1, c2]
      val res = StatsMultivar.kmeans {
        limits = lim, data = data, k = 3, maxIter = 100, tol = 1.0e~6, nInit = 5, rng = g3
      }
      val lbls = #labels res
      fun blockUniform (startIdx : int) : bool =
        let
          val l0 = Vector.sub (lbls, startIdx)
          fun lp i = if i >= 20 then true else Vector.sub (lbls, startIdx + i) = l0 andalso lp (i + 1)
        in lp 1 end
      val lA = Vector.sub (lbls, 0)
      val lB = Vector.sub (lbls, 20)
      val lC = Vector.sub (lbls, 40)
      (* Recompute exact inertia from returned centers and labels *)
      val dataRv = Tensor.toRealVector (Tensor.contiguous data)
      val centRv = Tensor.toRealVector (Tensor.contiguous (#centers res))
      val recomputedInertia =
        let
          fun lp (i, acc) =
            if i >= 60 then acc
            else
              let
                val c = Vector.sub (lbls, i)
                val dx = RealVector.sub (dataRv, i * 2) - RealVector.sub (centRv, c * 2)
                val dy = RealVector.sub (dataRv, i * 2 + 1) - RealVector.sub (centRv, c * 2 + 1)
              in lp (i + 1, acc + dx * dx + dy * dy) end
        in lp (0, 0.0) end
      (* Determinism check *)
      val res2 = StatsMultivar.kmeans {
        limits = lim, data = data, k = 3, maxIter = 100, tol = 1.0e~6, nInit = 5, rng = g3
      }
    in
      check ("kmeans recovers exact 3 well-separated clusters",
        blockUniform 0 andalso blockUniform 20 andalso blockUniform 40
        andalso lA <> lB andalso lA <> lC andalso lB <> lC);
      check ("kmeans inertia matches exact sum of squared distances",
        approx (1.0e~10, #inertia res, recomputedInertia));
      check ("kmeans deterministic under identical Random.gen",
        #labels res = #labels res2 andalso frobDiff (#centers res, #centers res2) < 1.0e~14);
      Expect.raises ("kmeans rejects k > nSamples",
        isStatsErr StatsError.InvalidInput,
        fn () => StatsMultivar.kmeans {
          limits = lim, data = data, k = 61, maxIter = 20, tol = 1.0e~4, nInit = 1, rng = g3
        })
    end

  (* ---- 9. Hierarchical Clustering (All 6 Linkages) ---- *)

  fun testHierarchical () =
    let
      (* 4 points on 1D line: x = [0.0, 1.0, 4.0, 6.0] *)
      val pts4 = Tensor.fromList TensorDtype.f64 ([4, 1], [0.0, 1.0, 4.0, 6.0])
      val d4 = Tensor.pdist Tensor.DistEuclidean pts4
      val rS = StatsMultivar.hierarchicalCluster {limits = lim, distMatrix = d4, linkage = StatsMultivar.Single}
      val rC = StatsMultivar.hierarchicalCluster {limits = lim, distMatrix = d4, linkage = StatsMultivar.Complete}
      val rA = StatsMultivar.hierarchicalCluster {limits = lim, distMatrix = d4, linkage = StatsMultivar.Average}
      val rW = StatsMultivar.hierarchicalCluster {limits = lim, distMatrix = d4, linkage = StatsMultivar.Ward}
      val rCen = StatsMultivar.hierarchicalCluster {limits = lim, distMatrix = d4, linkage = StatsMultivar.Centroid}
      val rMed = StatsMultivar.hierarchicalCluster {limits = lim, distMatrix = d4, linkage = StatsMultivar.Median}

      fun heightsMatch (h : RealVector.vector, h0 : real, h1 : real, h2 : real) : bool =
        RealVector.length h = 3
        andalso approx (1.0e~11, RealVector.sub (h, 0), h0)
        andalso approx (1.0e~11, RealVector.sub (h, 1), h1)
        andalso approx (1.0e~11, RealVector.sub (h, 2), h2)

      (* Exact Ward height between {0,1} (mean 0.5, n=2) and {4,6} (mean 5.0, n=2):
         sqrt(2 * (2*2/(2+2)) * (5.0 - 0.5)^2) = sqrt(2) * 4.5 = 6.363961030678928 *)
      val wardH2 = Math.sqrt 2.0 * 4.5

      val r1 = StatsMultivar.hierarchicalCluster {
        limits = lim, distMatrix = Tensor.zeros TensorDtype.f64 [1, 1], linkage = StatsMultivar.Ward
      }
    in
      check ("hierarchical Single exact heights & structure",
        heightsMatch (#heights rS, 1.0, 2.0, 3.0)
        andalso Vector.sub (#merges rS, 0) = (0, 1)
        andalso Vector.sub (#merges rS, 1) = (2, 3)
        andalso Vector.sub (#merges rS, 2) = (4, 5)
        andalso Vector.sub (#sizes rS, 2) = 4);
      check ("hierarchical Complete exact heights", heightsMatch (#heights rC, 1.0, 2.0, 6.0));
      check ("hierarchical Average exact heights", heightsMatch (#heights rA, 1.0, 2.0, 4.5));
      check ("hierarchical Ward exact heights", heightsMatch (#heights rW, 1.0, 2.0, wardH2));
      check ("hierarchical Centroid exact heights", heightsMatch (#heights rCen, 1.0, 2.0, 4.5));
      check ("hierarchical Median exact heights", heightsMatch (#heights rMed, 1.0, 2.0, 4.5));
      check ("hierarchical n=1 returns empty merges",
        Vector.length (#merges r1) = 0 andalso RealVector.length (#heights r1) = 0);
      Expect.raises ("hierarchical rejects asymmetric distance matrix",
        isStatsErr StatsError.InvalidInput,
        fn () => StatsMultivar.hierarchicalCluster {
          limits = lim,
          distMatrix = Tensor.fromList TensorDtype.f64 ([2, 2], [0.0, 1.0, 2.0, 0.0]),
          linkage = StatsMultivar.Single
        })
    end

  (* ---- 10. LARS & LASSO Piecewise-Linear Path ---- *)

  fun testLarsPath () =
    let
      val n = 60
      val p = 5
      val g0 = Random.fromSeed 0w505
      val (xRaw, g1) = Tensor.randNormal {mean = 0.0, std = 1.0} [n, p] g0
      val (eps, _) = Tensor.randNormal {mean = 0.0, std = 0.1} [n] g1
      val xc = centerCols xRaw
      val betaTrue = Tensor.fromList TensorDtype.f64 ([p], [3.0, ~2.0, 0.0, 1.5, 0.0])
      val yRaw = Tensor.add (Blas.mv (xc, betaTrue), eps)
      val yMean = Tensor.item (Tensor.mean {axes = NONE, keepdims = false} yRaw)
      val yc = Tensor.sub (yRaw, Tensor.scalar TensorDtype.f64 yMean)

      val larsRes = StatsMultivar.larsPath {limits = lim, x = xc, y = yc, lassoMode = false, maxSteps = NONE}
      val lassoRes = StatsMultivar.larsPath {limits = lim, x = xc, y = yc, lassoMode = true, maxSteps = NONE}

      fun verifyPathKkt (xMat : Tensor.f64, yVec : Tensor.f64, isLasso : bool,
                         alphas : RealVector.vector, path : Tensor.f64) : bool =
        let
          val m = RealVector.length alphas
          val pDim = Tensor.dim (path, 0)
          fun checkKnot t =
            if t >= m then true
            else
              let
                val al = RealVector.sub (alphas, t)
                val bCol = Tensor.slice (path, [Tensor.All, Tensor.Idx t])
                val resid = Tensor.sub (yVec, Blas.mv (xMat, bCol))
                val grad = Blas.gemv {
                  trans = Blas.Trans, alpha = 1.0, a = xMat, x = resid, beta = 0.0, y = NONE
                }
                val gRv = Tensor.toRealVector (Tensor.contiguous grad)
                val bRv = Tensor.toRealVector (Tensor.contiguous bCol)
                val gInf =
                  let fun lp (j, mx) = if j >= pDim then mx else lp (j + 1, Real.max (mx, Real.abs (RealVector.sub (gRv, j))))
                  in lp (0, 0.0) end
                val alphaMatch = approx (1.0e~8, gInf, al)
                val monoOk = t = 0 orelse al <= RealVector.sub (alphas, t - 1) + 1.0e~9
                val signOk =
                  if not isLasso then true
                  else
                    let
                      fun lp j =
                        if j >= pDim then true
                        else
                          let
                            val bj = RealVector.sub (bRv, j)
                            val gj = RealVector.sub (gRv, j)
                          in
                            if Real.abs bj > 1.0e~8 then
                              let val sgn = if bj > 0.0 then 1.0 else ~1.0
                              in approx (1.0e~7 * (1.0 + al), gj, sgn * al) andalso lp (j + 1) end
                            else
                              Real.abs gj <= al + 1.0e~7 * (1.0 + al) andalso lp (j + 1)
                          end
                    in lp 0 end
              in
                alphaMatch andalso monoOk andalso signOk andalso checkKnot (t + 1)
              end
        in
          m >= 2 andalso checkKnot 0
        end

      val olsSol = #solution (Lapack.lstsq {rcond = NONE} (xc, yc))
      val mLars = RealVector.length (#alphas larsRes)
      val mLasso = RealVector.length (#alphas lassoRes)
      val larsFinal = Tensor.slice (#coefPath larsRes, [Tensor.All, Tensor.Idx (mLars - 1)])
      val lassoFinal = Tensor.slice (#coefPath lassoRes, [Tensor.All, Tensor.Idx (mLasso - 1)])

      (* Correlated 3-feature design where LASSO exhibits a sign-crossing drop *)
      val xDrop = Tensor.fromList TensorDtype.f64 ([5, 3], [
        1.0,  0.0,  0.9,
        0.0,  1.0,  0.9,
        0.0,  0.0,  0.2,
        ~0.5, 0.5,  0.0,
        ~0.5, ~0.5, ~0.1
      ])
      val yDrop = Tensor.fromList TensorDtype.f64 ([5], [1.0, 1.0, 0.0, 0.0, 0.0])
      val dropLasso = StatsMultivar.larsPath {limits = lim, x = xDrop, y = yDrop, lassoMode = true, maxSteps = NONE}
      val dropKkt = verifyPathKkt (xDrop, yDrop, true, #alphas dropLasso, #coefPath dropLasso)
      val dropOls = #solution (Lapack.lstsq {rcond = NONE} (xDrop, yDrop))
      val mDrop = RealVector.length (#alphas dropLasso)
      val dropFinal = Tensor.slice (#coefPath dropLasso, [Tensor.All, Tensor.Idx (mDrop - 1)])

      (* Exact correlation tie: X = I_3, y = [2.0, 2.0, 1.0] *)
      val xTie = Tensor.identity TensorDtype.f64 3
      val yTie = Tensor.fromList TensorDtype.f64 ([3], [2.0, 2.0, 1.0])
      val tieRes = StatsMultivar.larsPath {limits = lim, x = xTie, y = yTie, lassoMode = true, maxSteps = NONE}
      val tieKkt = verifyPathKkt (xTie, yTie, true, #alphas tieRes, #coefPath tieRes)
    in
      check ("larsPath (LARS) KKT |X^T r|_inf = alpha at every knot",
        verifyPathKkt (xc, yc, false, #alphas larsRes, #coefPath larsRes));
      check ("larsPath (LASSO) exact subdifferential KKT at every knot",
        verifyPathKkt (xc, yc, true, #alphas lassoRes, #coefPath lassoRes));
      check ("larsPath final knots match exact OLS",
        frobDiff (larsFinal, olsSol) < 1.0e~9 andalso frobDiff (lassoFinal, olsSol) < 1.0e~9);
      check ("larsPath (LASSO) sign-crossing drop preserves KKT and reaches OLS",
        dropKkt andalso frobDiff (dropFinal, dropOls) < 1.0e~9);
      check ("larsPath handles exact simultaneous correlation ties",
        tieKkt
        andalso frobDiff (Tensor.slice (#coefPath tieRes,
                            [Tensor.All, Tensor.Idx (RealVector.length (#alphas tieRes) - 1)]), yTie) < 1.0e~11);
      Expect.raises ("larsPath rejects negative maxSteps",
        isStatsErr StatsError.InvalidConfig,
        fn () => StatsMultivar.larsPath {limits = lim, x = xc, y = yc, lassoMode = false, maxSteps = SOME (~1)})
    end

  (* ---- 11. SVD Ridge Regression + Effective DF + GCV ---- *)

  fun testRidgeFit () =
    let
      val n = 40
      val p = 6
      val g0 = Random.fromSeed 0w606
      val (x, g1) = Tensor.randNormal {mean = 1.5, std = 2.0} [n, p] g0
      val (eps, _) = Tensor.randNormal {mean = 0.0, std = 0.25} [n] g1
      val betaTrue = Tensor.fromList TensorDtype.f64 ([p], [2.0, ~1.5, 0.8, 0.0, ~0.6, 1.1])
      val y = Tensor.add (Tensor.add (Blas.mv (x, betaTrue), Tensor.scalar TensorDtype.f64 3.5), eps)
      val lam = 4.25

      val fit = StatsMultivar.ridgeFit {limits = lim, x = x, y = y, lambda = lam, fitIntercept = true}
      (* Closed-form normal equation check: (Xc^T Xc + lam I) beta = Xc^T yc *)
      val xc = centerCols x
      val yMean = Tensor.item (Tensor.mean {axes = NONE, keepdims = false} y)
      val yc = Tensor.sub (y, Tensor.scalar TensorDtype.f64 yMean)
      val xtxLam = Tensor.add (gemmTN (xc, xc),
        Tensor.mul (Tensor.identity TensorDtype.f64 p, Tensor.scalar TensorDtype.f64 lam))
      val xty = Blas.gemv {trans = Blas.Trans, alpha = 1.0, a = xc, x = yc, beta = 0.0, y = NONE}
      val betaClosed = Lapack.solve (xtxLam, xty)

      (* Independent dfEff and GCV check from singular values *)
      val sVals = Tensor.toRealVector (Lapack.svdvals xc)
      val dfExpect =
        let
          fun lp (i, acc) =
            if i >= RealVector.length sVals then acc
            else let val s2 = let val s = RealVector.sub (sVals, i) in s * s end
                 in lp (i + 1, acc + s2 / (s2 + lam)) end
        in lp (0, 0.0) end
      val yHat = Tensor.add (Blas.mv (x, #coef fit), Tensor.scalar TensorDtype.f64 (#intercept fit))
      val resid = Tensor.sub (y, yHat)
      val rss = let val rv = Tensor.toRealVector resid
                    fun lp (i, acc) = if i >= n then acc else let val v = RealVector.sub (rv, i) in lp (i + 1, acc + v * v) end
                in lp (0, 0.0) end
      val gcvExpect = (Real.fromInt n * rss) / ((Real.fromInt n - 1.0 - dfExpect) * (Real.fromInt n - 1.0 - dfExpect))

      (* Monotonic shrinkage & dfEff decrease with larger lambda *)
      val fitSmall = StatsMultivar.ridgeFit {limits = lim, x = x, y = y, lambda = 0.1, fitIntercept = true}
      val fitLarge = StatsMultivar.ridgeFit {limits = lim, x = x, y = y, lambda = 50.0, fitIntercept = true}
      val normSmall = Blas.nrm2 (#coef fitSmall)
      val normLarge = Blas.nrm2 (#coef fitLarge)

      (* Wide case p > n without intercept *)
      val (xWide, g2) = Tensor.randNormal {mean = 0.0, std = 1.0} [8, 15] g0
      val (yWide, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [8] g2
      val fitWide = StatsMultivar.ridgeFit {limits = lim, x = xWide, y = yWide, lambda = 2.0, fitIntercept = false}
      val kMat = Tensor.add (gemmNT (xWide, xWide),
        Tensor.mul (Tensor.identity TensorDtype.f64 8, Tensor.scalar TensorDtype.f64 2.0))
      val dualSol = Lapack.solve (kMat, yWide)
      val betaWideClosed = Blas.gemv {trans = Blas.Trans, alpha = 1.0, a = xWide, x = dualSol, beta = 0.0, y = NONE}

      (* Intercept shift invariance *)
      val yShift = Tensor.add (y, Tensor.scalar TensorDtype.f64 1.0e5)
      val fitShift = StatsMultivar.ridgeFit {limits = lim, x = x, y = yShift, lambda = lam, fitIntercept = true}
    in
      check ("ridgeFit matches closed-form normal equations", frobDiff (#coef fit, betaClosed) < 1.0e~11);
      check ("ridgeFit exact dfEff = sum s_i^2 / (s_i^2 + lambda)", approx (1.0e~12, #dfEff fit, dfExpect));
      check ("ridgeFit exact GCV score", approx (1.0e~12, #gcv fit, gcvExpect));
      check ("ridgeFit shrinks norm and dfEff monotonically with lambda",
        normLarge < normSmall andalso #dfEff fitLarge < #dfEff fitSmall);
      check ("ridgeFit wide p > n matches dual closed form & intercept = 0",
        frobDiff (#coef fitWide, betaWideClosed) < 1.0e~11
        andalso Real.== (#intercept fitWide, 0.0));
      check ("ridgeFit intercept shift invariance",
        frobDiff (#coef fit, #coef fitShift) < 1.0e~10
        andalso approx (1.0e~8, #intercept fitShift - #intercept fit, 1.0e5)
        andalso approx (1.0e~10, #gcv fit, #gcv fitShift));
      Expect.raises ("ridgeFit rejects negative lambda",
        isStatsErr StatsError.InvalidConfig,
        fn () => StatsMultivar.ridgeFit {limits = lim, x = x, y = y, lambda = ~0.5, fitIntercept = true})
    end

  val tests =
    Test.describe "stats/multivar" [
      Test.it "pca" testPca,
      Test.it "rotateLoadings" testRotateLoadings,
      Test.it "factorAnalysis" testFactorAnalysis,
      Test.it "cca" testCca,
      Test.it "mdsClassical" testMdsClassical,
      Test.it "procrustes" testProcrustes,
      Test.it "nearestCorrelation" testNearestCorrelation,
      Test.it "kmeans" testKMeans,
      Test.it "hierarchicalCluster" testHierarchical,
      Test.it "larsPath" testLarsPath,
      Test.it "ridgeFit" testRidgeFit
    ]
end

structure StatsMultivarTestsMain =
  Main (struct val name = "stats/multivar" val tests = StatsMultivarTests.tests end)
val () = StatsMultivarTestsMain.main ()
