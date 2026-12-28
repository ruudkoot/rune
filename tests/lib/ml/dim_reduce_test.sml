(* libraries: test/unit random tensor sparse math/float stats/core ml *)
(* Unit tests for MlDimReduce: PCA (Full/Auto/Randomized SVD + whitening +
   fromPcaSpec), IncrementalPCA (streaming partialFit), TruncatedSVD (dense +
   sparse CSR + fromTruncatedSvdSpec), KernelPCA (linear/RBF/poly/sigmoid/
   cosine + inverse transform), NMF (MU/HALS CD, Frobenius/KL, NNDSVD +
   fromNmfSpec), FastICA (parallel/deflation, logcosh/exp/cube),
   FactorAnalysis, SparseCoder & DictionaryLearning (OMP + Lasso CD), MDS
   (Classical + metric/non-metric SMACOF), Isomap (geodesic + Nystrom
   transform), LLE, SpectralEmbedding, t-SNE (Exact + Barnes-Hut 2D/3D), UMAP
   (fit + out-of-sample transform), MlPipe adapters, and NonFiniteInput
   fast-fail checks. *)
structure MlDimReduceTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun allFinite (t : Tensor.f64) : bool =
    List.all Real.isFinite (Tensor.toList t)

  fun allNonNeg (t : Tensor.f64) : bool =
    List.all (fn v => Real.isFinite v andalso v >= ~1.0e~12) (Tensor.toList t)

  fun frobDiff (a : Tensor.f64, b : Tensor.f64) : real =
    let
      val diff = Tensor.sub (a, b)
    in
      Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} diff)
    end

  fun testPcaAndRandomizedSvd () =
    let
      val {x, ...} = MlDataset.loadIris ()
      val xLow = MlDataset.makeLowRankMatrix {
        nSamples = 80, nFeatures = 12, effectiveRank = 3, tailStrength = 0.05, seed = 0w7
      }
      val mFull = MlDimReduce.fitPca {
        nComponents = SOME 3, svdSolver = MlDimReduce.FullSvd, whiten = false, iteratedPower = 4, seed = 0w11
      } xLow
      val mRand = MlDimReduce.fitPca {
        nComponents = SOME 3, svdSolver = MlDimReduce.RandomizedSvd, whiten = false, iteratedPower = 4, seed = 0w11
      } xLow
      val mAuto = MlDimReduce.fitPca MlDimReduce.defaultPcaConfig x
      val infoFull = MlDimReduce.pcaInfo mFull
      val infoRand = MlDimReduce.pcaInfo mRand
      val infoAuto = MlDimReduce.pcaInfo mAuto

      (* Orthogonality V V^T = I *)
      val comp = #components infoFull
      val vvt = Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.Trans,
        alpha = 1.0, a = comp, b = comp, beta = 0.0, c = NONE
      }
      val eye3 = Tensor.identity TensorDtype.f64 3

      (* Reconstruction exact when nComponents = 4 on Iris *)
      val zIris = MlDimReduce.transformPca mAuto x
      val recIris = MlDimReduce.inverseTransformPca mAuto zIris
      val evrSum = List.foldl op+ 0.0 (Tensor.toList (#explainedVarianceRatio infoAuto))

      (* Whitening *)
      val mWhite = MlDimReduce.fitPca {
        nComponents = SOME 4, svdSolver = MlDimReduce.FullSvd, whiten = true, iteratedPower = 2, seed = 0w3
      } x
      val zWhite = MlDimReduce.transformPca mWhite x
      val colVar = Tensor.variance {axes = SOME [0], keepdims = false, ddof = 1} zWhite
      val recWhite = MlDimReduce.inverseTransformPca mWhite zWhite

      (* fromPcaSpec round-trip *)
      val reconModel = MlDimReduce.fromPcaSpec {
        components = #components infoFull,
        explainedVariance = #explainedVariance infoFull,
        explainedVarianceRatio = #explainedVarianceRatio infoFull,
        singularValues = #singularValues infoFull,
        mean = #mean infoFull,
        whiten = false
      }
    in
      check ("PCA components shape", Tensor.shape comp = [3, 12]);
      check ("PCA components orthonormal",
        Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (vvt, eye3));
      check ("PCA Auto full EVR sum ~ 1.0", approx (1.0e~10, evrSum, 1.0));
      check ("PCA full inverseTransform exact",
        Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (x, recIris));
      check ("PCA RandomizedSvd matches FullSvd singular values",
        Tensor.allClose {rtol = 1.0e~3, atol = 1.0e~3, equalNan = false}
          (#singularValues infoFull, #singularValues infoRand));
      check ("PCA RandomizedSvd subspace matches FullSvd",
        frobDiff (MlDimReduce.inverseTransformPca mFull (MlDimReduce.transformPca mFull xLow),
                  MlDimReduce.inverseTransformPca mRand (MlDimReduce.transformPca mRand xLow)) < 1.0e~2);
      check ("PCA whitened variance ~ 1.0",
        Tensor.allClose {rtol = 1.0e~6, atol = 1.0e~6, equalNan = false} (colVar, Tensor.ones TensorDtype.f64 [4]));
      check ("PCA whitened inverseTransform exact",
        Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (x, recWhite));
      check ("fromPcaSpec transform parity",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (MlDimReduce.transformPca mFull xLow, MlDimReduce.transformPca reconModel xLow));
      check ("pcaExplainedVariance accessor matches info",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (MlDimReduce.pcaExplainedVariance mFull, #explainedVariance infoFull))
    end

  fun testIncrementalPca () =
    let
      val {x, ...} = MlDataset.loadIris ()
      val mBatch4 = MlDimReduce.fitPca {
        nComponents = SOME 4, svdSolver = MlDimReduce.FullSvd, whiten = false, iteratedPower = 2, seed = 0w1
      } x
      val mIpca4 = MlDimReduce.fitIncrementalPca {
        nComponents = SOME 4, batchSize = SOME 50, whiten = false
      } x
      val mBatch3 = MlDimReduce.fitPca {
        nComponents = SOME 3, svdSolver = MlDimReduce.FullSvd, whiten = false, iteratedPower = 2, seed = 0w1
      } x
      val b1 = Tensor.contiguous (Tensor.slice (x, [Tensor.Range {start = SOME 0, stop = SOME 60, step = NONE}, Tensor.All]))
      val b2 = Tensor.contiguous (Tensor.slice (x, [Tensor.Range {start = SOME 60, stop = SOME 150, step = NONE}, Tensor.All]))
      val p1 = MlDimReduce.partialFitIncrementalPca {nComponents = SOME 4, batchSize = NONE, whiten = false} NONE b1
      val p2 = MlDimReduce.partialFitIncrementalPca {nComponents = SOME 4, batchSize = NONE, whiten = false} (SOME p1) b2
      val p3a = MlDimReduce.partialFitIncrementalPca {nComponents = SOME 3, batchSize = NONE, whiten = false} NONE b1
      val p3b = MlDimReduce.partialFitIncrementalPca {nComponents = SOME 3, batchSize = NONE, whiten = false} (SOME p3a) b2
      val infoB4 = MlDimReduce.pcaInfo mBatch4
      val infoI4 = MlDimReduce.ipcaInfo mIpca4
      val infoP4 = MlDimReduce.ipcaInfo p2
      val recB4 = MlDimReduce.inverseTransformPca mBatch4 (MlDimReduce.transformPca mBatch4 x)
      val recI4 = MlDimReduce.inverseTransformIncrementalPca mIpca4 (MlDimReduce.transformIncrementalPca mIpca4 x)
      val recP4 = MlDimReduce.inverseTransformIncrementalPca p2 (MlDimReduce.transformIncrementalPca p2 x)
      val recB3 = MlDimReduce.inverseTransformPca mBatch3 (MlDimReduce.transformPca mBatch3 x)
      val recP3 = MlDimReduce.inverseTransformIncrementalPca p3b (MlDimReduce.transformIncrementalPca p3b x)
    in
      check ("IPCA nSamplesSeen = 150", #nSamplesSeen infoI4 = 150 andalso #nSamplesSeen infoP4 = 150);
      check ("IPCA mean matches batch PCA",
        Tensor.allClose {rtol = 1.0e~10, atol = 1.0e~10, equalNan = false} (#mean infoB4, #mean infoI4));
      check ("IPCA full rank singular values match batch PCA",
        Tensor.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false} (#singularValues infoB4, #singularValues infoI4));
      check ("IPCA partialFit full rank singular values match batch PCA",
        Tensor.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false} (#singularValues infoB4, #singularValues infoP4));
      check ("IPCA full rank reconstruction matches batch PCA",
        Tensor.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false} (recB4, recI4));
      check ("IPCA partialFit full rank reconstruction matches batch PCA",
        Tensor.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false} (recB4, recP4));
      check ("IPCA rank-3 reconstruction close to batch PCA",
        frobDiff (recB3, recP3) < 0.05 * Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} recB3))
    end

  fun testTruncatedSvd () =
    let
      val x = MlDataset.makeLowRankMatrix {
        nSamples = 50, nFeatures = 10, effectiveRank = 3, tailStrength = 0.02, seed = 0w21
      }
      val xSp = SparseMat.fromTensor {tol = 0.0} x
      val cfg : MlDimReduce.truncated_svd_config = {nComponents = 3, nIter = 5, seed = 0w19}
      val mDense = MlDimReduce.fitTruncatedSvd cfg (MlMatrix.Dense x)
      val mSparse = MlDimReduce.fitTruncatedSvd cfg (MlMatrix.Sparse xSp)
      val zDense = MlDimReduce.transformTruncatedSvd mDense (MlMatrix.Dense x)
      val zSparse = MlDimReduce.transformTruncatedSvd mSparse (MlMatrix.Sparse xSp)
      val infoD = MlDimReduce.truncatedSvdInfo mDense
      val infoS = MlDimReduce.truncatedSvdInfo mSparse
      val recS = MlDimReduce.inverseTransformTruncatedSvd mSparse zSparse
      val recon = MlDimReduce.fromTruncatedSvdSpec {
        components = #components infoS,
        explainedVariance = #explainedVariance infoS,
        explainedVarianceRatio = #explainedVarianceRatio infoS,
        singularValues = #singularValues infoS
      }
    in
      check ("TruncatedSvd dense vs sparse singular values",
        Tensor.allClose {rtol = 1.0e~4, atol = 1.0e~4, equalNan = false}
          (#singularValues infoD, #singularValues infoS));
      check ("TruncatedSvd dense vs sparse reconstruction",
        Tensor.allClose {rtol = 1.0e~3, atol = 1.0e~3, equalNan = false}
          (MlDimReduce.inverseTransformTruncatedSvd mDense zDense, recS));
      check ("TruncatedSvd fromSpec parity",
        Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (zSparse, MlDimReduce.transformTruncatedSvd recon (MlMatrix.Dense x)))
    end

  fun testKernelPca () =
    let
      val {x, ...} = MlDataset.makeCircles {nSamples = 80, noise = 0.03, factor = 0.4, shuffle = true, seed = 0w5}
      val mLin = MlDimReduce.fitKernelPca {
        nComponents = SOME 2, kernel = MlDimReduce.KpcaLinear, fitInverseTransform = false, alpha = 1.0
      } x
      val mPca = MlDimReduce.fitPca {
        nComponents = SOME 2, svdSolver = MlDimReduce.FullSvd, whiten = false, iteratedPower = 2, seed = 0w1
      } x
      val zLin = MlDimReduce.transformKernelPca mLin x
      val zPca = MlDimReduce.transformPca mPca x
      val mRbf = MlDimReduce.fitKernelPca {
        nComponents = SOME 2, kernel = MlDimReduce.KpcaRbf (SOME 2.0), fitInverseTransform = true, alpha = 0.1
      } x
      val zRbf = MlDimReduce.transformKernelPca mRbf x
      val recRbf = MlDimReduce.inverseTransformKernelPca mRbf zRbf
      val mPoly = MlDimReduce.fitKernelPca {
        nComponents = SOME 2, kernel = MlDimReduce.KpcaPoly {degree = 2, gamma = NONE, coef0 = 1.0},
        fitInverseTransform = false, alpha = 1.0
      } x
      val mSig = MlDimReduce.fitKernelPca {
        nComponents = SOME 2, kernel = MlDimReduce.KpcaSigmoid {gamma = NONE, coef0 = 0.0},
        fitInverseTransform = false, alpha = 1.0
      } x
      val mCos = MlDimReduce.fitKernelPca {
        nComponents = SOME 2, kernel = MlDimReduce.KpcaCosine, fitInverseTransform = false, alpha = 1.0
      } x
    in
      check ("KernelPca linear projection shapes", Tensor.shape zLin = [80, 2]);
      check ("KernelPca linear |Z| matches PCA |Z|",
        Tensor.allClose {rtol = 1.0e~6, atol = 1.0e~6, equalNan = false} (Tensor.abs zLin, Tensor.abs zPca));
      check ("KernelPca RBF inverseTransform shape & finite",
        Tensor.shape recRbf = [80, 2] andalso allFinite recRbf);
      check ("KernelPca Poly/Sigmoid/Cosine finite",
        allFinite (MlDimReduce.transformKernelPca mPoly x) andalso
        allFinite (MlDimReduce.transformKernelPca mSig x) andalso
        allFinite (MlDimReduce.transformKernelPca mCos x));
      Expect.raises ("KernelPca inverseTransform without fitInverseTransform",
        isMlErr MlError.UnsupportedOperation,
        fn () => MlDimReduce.inverseTransformKernelPca mLin zLin)
    end

  fun testNmf () =
    let
      val gen0 = Random.fromSeed 0w33
      val (wTrueRaw, gen1) = Tensor.randUniform {low = 0.1, high = 2.0} [40, 3] gen0
      val (hTrueRaw, _) = Tensor.randUniform {low = 0.1, high = 2.0} [3, 6] gen1
      val x = Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans,
        alpha = 1.0, a = wTrueRaw, b = hTrueRaw, beta = 0.0, c = NONE
      }
      val mCd = MlDimReduce.fitNmf {
        nComponents = 3, solver = MlDimReduce.NmfCd, betaLoss = MlDimReduce.FrobeniusLoss,
        init = MlDimReduce.Nndsvda, tol = 1.0e~5, maxIter = 400,
        alphaW = 0.0, alphaH = 0.0, l1Ratio = 0.0, seed = 0w7
      } x
      val mMu = MlDimReduce.fitNmf {
        nComponents = 3, solver = MlDimReduce.NmfMu, betaLoss = MlDimReduce.FrobeniusLoss,
        init = MlDimReduce.Nndsvd, tol = 1.0e~5, maxIter = 500,
        alphaW = 0.0, alphaH = 0.0, l1Ratio = 0.0, seed = 0w7
      } x
      val mKl = MlDimReduce.fitNmf {
        nComponents = 3, solver = MlDimReduce.NmfMu, betaLoss = MlDimReduce.KlDivergence,
        init = MlDimReduce.Nndsvdar, tol = 1.0e~5, maxIter = 500,
        alphaW = 0.0, alphaH = 0.0, l1Ratio = 0.0, seed = 0w7
      } x
      val wCd = MlDimReduce.transformNmf mCd x
      val recCd = MlDimReduce.inverseTransformNmf mCd wCd
      val wMu = MlDimReduce.transformNmf mMu x
      val recMu = MlDimReduce.inverseTransformNmf mMu wMu
      val recKl = MlDimReduce.inverseTransformNmf mKl (MlDimReduce.transformNmf mKl x)
      val xNorm = Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} x)
      val recon = MlDimReduce.fromNmfSpec {
        components = MlDimReduce.nmfComponents mCd,
        betaLoss = MlDimReduce.FrobeniusLoss,
        solver = MlDimReduce.NmfCd
      }
      val xNeg = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, ~0.1, 2.0, 3.0])
    in
      check ("NMF HALS CD nonnegative",
        allNonNeg (MlDimReduce.nmfComponents mCd) andalso allNonNeg wCd);
      check ("NMF HALS CD relative recon error < 0.05",
        frobDiff (x, recCd) / xNorm < 0.05);
      check ("NMF MU Frobenius relative recon error < 0.05",
        frobDiff (x, recMu) / xNorm < 0.05);
      check ("NMF MU KL relative recon error < 0.08",
        frobDiff (x, recKl) / xNorm < 0.08);
      check ("NMF fromNmfSpec transform finite & nonnegative",
        allNonNeg (MlDimReduce.transformNmf recon x));
      Expect.raises ("NMF rejects negative input", isMlErr MlError.InvalidInput,
        fn () => MlDimReduce.fitNmf MlDimReduce.defaultNmfConfig xNeg);
      Expect.raises ("NMF rejects KlDivergence with NmfCd", isMlErr MlError.InvalidConfig,
        fn () => MlDimReduce.fitNmf {
          nComponents = 2, solver = MlDimReduce.NmfCd, betaLoss = MlDimReduce.KlDivergence,
          init = MlDimReduce.RandomNmf, tol = 1.0e~4, maxIter = 50,
          alphaW = 0.0, alphaH = 0.0, l1Ratio = 0.0, seed = 0w1
        } x)
    end

  fun testFastIcaAndFactorAnalysis () =
    let
      val n = 120
      val sArr = RealArray.array (n * 2, 0.0)
      val () =
        let
          fun lp i =
            if i >= n then ()
            else
              let
                val t = 0.1 * Real.fromInt i
                val s0 = Math.sin (2.0 * t)
                val s1 = Real.fromInt (((i * 7) mod 13) - 6) / 6.0
              in
                RealArray.update (sArr, i * 2, s0);
                RealArray.update (sArr, i * 2 + 1, s1);
                lp (i + 1)
              end
        in lp 0 end
      val sTrue = Tensor.fromRealVector ([n, 2], RealArray.vector sArr)
      val mixMat = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 0.8, 0.5, 1.2])
      val xMix = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = sTrue, b = mixMat, beta = 0.0, c = NONE}

      val mPar = MlDimReduce.fitFastIca {
        nComponents = SOME 2, algorithm = MlDimReduce.ParallelIca, whiten = true,
        funKind = MlDimReduce.LogCosh 1.0, maxIter = 300, tol = 1.0e~5, seed = 0w11
      } xMix
      val mDefl = MlDimReduce.fitFastIca {
        nComponents = SOME 2, algorithm = MlDimReduce.DeflationIca, whiten = true,
        funKind = MlDimReduce.ExpFun, maxIter = 300, tol = 1.0e~5, seed = 0w11
      } xMix
      val mCube = MlDimReduce.fitFastIca {
        nComponents = SOME 2, algorithm = MlDimReduce.ParallelIca, whiten = true,
        funKind = MlDimReduce.CubeFun, maxIter = 300, tol = 1.0e~5, seed = 0w11
      } xMix
      val recPar = MlDimReduce.inverseTransformFastIca mPar (MlDimReduce.transformFastIca mPar xMix)
      val recDefl = MlDimReduce.inverseTransformFastIca mDefl (MlDimReduce.transformFastIca mDefl xMix)

      val {x = xIris, ...} = MlDataset.loadIris ()
      val mFa = MlDimReduce.fitFactorAnalysis {
        nComponents = SOME 2, tol = 1.0e~3, maxIter = 300, svdFlip = true
      } xIris
      val zFa = MlDimReduce.transformFactorAnalysis mFa xIris
      val infoFa = MlDimReduce.factorAnalysisInfo mFa
    in
      check ("FastICA Parallel round-trip exact",
        Tensor.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (xMix, recPar));
      check ("FastICA Deflation round-trip exact",
        Tensor.allClose {rtol = 1.0e~7, atol = 1.0e~7, equalNan = false} (xMix, recDefl));
      check ("FastICA CubeFun finite", allFinite (MlDimReduce.transformFastIca mCube xMix));
      check ("FactorAnalysis projection shape [150, 2]", Tensor.shape zFa = [150, 2] andalso allFinite zFa);
      check ("FactorAnalysis positive noise variance",
        List.all (fn v => v > 0.0) (Tensor.toList (#noiseVariance infoFa)));
      check ("FactorAnalysis finite logLikelihood", Real.isFinite (#logLikelihood infoFa))
    end

  fun testSparseCoderAndDictLearning () =
    let
      val dict = Tensor.fromList TensorDtype.f64 ([4, 4], [
        1.0, 0.0, 0.0, 0.0,
        0.0, 1.0, 0.0, 0.0,
        0.0, 0.0, 1.0, 0.0,
        0.0, 0.0, 0.0, 1.0
      ])
      val xSparse = Tensor.fromList TensorDtype.f64 ([3, 4], [
        2.5, 0.0, ~1.5, 0.0,
        0.0, 3.0, 0.0, 0.5,
        1.2, 0.0, 0.0, 0.0
      ])
      val coderOmp = MlDimReduce.makeSparseCoder {
        algorithm = MlDimReduce.OmpCode, nNonzeroCoefs = SOME 2, alpha = 0.0, maxIter = 50, tol = 1.0e~8
      } dict
      val zOmp = MlDimReduce.transformSparseCoder coderOmp xSparse
      val coderLasso = MlDimReduce.makeSparseCoder {
        algorithm = MlDimReduce.LassoCdCode, nNonzeroCoefs = NONE, alpha = 0.1, maxIter = 500, tol = 1.0e~8
      } dict
      val zLasso = MlDimReduce.transformSparseCoder coderLasso xSparse

      val xData = MlDataset.makeLowRankMatrix {
        nSamples = 40, nFeatures = 6, effectiveRank = 3, tailStrength = 0.05, seed = 0w41
      }
      val mDict = MlDimReduce.fitDictionaryLearning {
        nComponents = 4, alpha = 0.01, maxIter = 60, tol = 1.0e~4,
        codeAlgo = MlDimReduce.LassoCdCode, nNonzeroCoefs = NONE, seed = 0w41
      } xData
      val mDictOmp = MlDimReduce.fitDictionaryLearning {
        nComponents = 4, alpha = 0.0, maxIter = 40, tol = 1.0e~4,
        codeAlgo = MlDimReduce.OmpCode, nNonzeroCoefs = SOME 3, seed = 0w41
      } xData
      val zDict = MlDimReduce.transformDictionaryLearning mDict xData
      val recDict = MlDimReduce.inverseTransformDictionaryLearning mDict zDict
      val recDictOmp = MlDimReduce.inverseTransformDictionaryLearning mDictOmp (MlDimReduce.transformDictionaryLearning mDictOmp xData)
    in
      check ("SparseCoder OMP recovers exact codes",
        Tensor.allClose {rtol = 1.0e~8, atol = 1.0e~8, equalNan = false} (xSparse, zOmp));
      check ("SparseCoder LassoCD matches soft-thresholding",
        Tensor.allClose {rtol = 1.0e~6, atol = 1.0e~6, equalNan = false}
          (zLasso, Tensor.fromList TensorDtype.f64 ([3, 4], [
            2.4, 0.0, ~1.4, 0.0,
            0.0, 2.9, 0.0, 0.4,
            1.1, 0.0, 0.0, 0.0
          ])));
      check ("DictionaryLearning LassoCD transforms & reconstructs cleanly",
        Tensor.shape zDict = [40, 4] andalso
        frobDiff (xData, recDict) < 0.25 * Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} xData));
      check ("DictionaryLearning OMP transforms & reconstructs cleanly",
        frobDiff (xData, recDictOmp) < 0.25 * Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} xData))
    end

  fun testMdsIsomapLleSpectral () =
    let
      (* 2-D points embedded in R^4 *)
      val pts2 = Tensor.fromList TensorDtype.f64 ([6, 2], [
        0.0, 0.0,
        1.0, 0.0,
        0.0, 1.0,
        2.0, 1.0,
        3.0, 0.0,
        3.0, 2.0
      ])
      val x4 = Tensor.concat {axis = 1} [pts2, Tensor.zeros TensorDtype.f64 [6, 2]]
      val mClass = MlDimReduce.fitMds {
        nComponents = 2, mode = MlDimReduce.ClassicalMds, metric = true,
        dissimilarity = MlDimReduce.EuclideanDissimilarity, nInit = 1, maxIter = 100, eps = 1.0e~4, seed = 0w1
      } x4
      val mSmacof = MlDimReduce.fitMds {
        nComponents = 2, mode = MlDimReduce.SmacofMds, metric = true,
        dissimilarity = MlDimReduce.EuclideanDissimilarity, nInit = 3, maxIter = 300, eps = 1.0e~6, seed = 0w2
      } x4
      val dPre = Tensor.pdist Tensor.DistEuclidean x4
      val mNonMetric = MlDimReduce.fitMds {
        nComponents = 2, mode = MlDimReduce.SmacofMds, metric = false,
        dissimilarity = MlDimReduce.PrecomputedDissimilarity, nInit = 2, maxIter = 100, eps = 1.0e~4, seed = 0w3
      } dPre

      val {x = xRoll, ...} = MlDataset.makeSwissRoll {nSamples = 60, noise = 0.01, seed = 0w17}
      val mIso = MlDimReduce.fitIsomap {
        nNeighbors = 7, nComponents = 2,
        metric = MlNeighbors.MetricEuclidean, neighborAlgo = MlNeighbors.AutoAlgo
      } xRoll
      val isoEmb = MlDimReduce.isomapEmbedding mIso
      val isoTrainProj = MlDimReduce.transformIsomap mIso xRoll
      val isoInfo = MlDimReduce.isomapInfo mIso

      val mLle = MlDimReduce.fitLle {
        nNeighbors = 7, nComponents = 2, reg = 1.0e~3, neighborAlgo = MlNeighbors.AutoAlgo
      } xRoll
      val lleEmb = MlDimReduce.lleEmbedding mLle
      val lleProj = MlDimReduce.transformLle mLle (Tensor.slice (xRoll, [Tensor.Range {start = SOME 0, stop = SOME 10, step = NONE}, Tensor.All]))

      val {x = xBlobs, ...} = MlDataset.makeBlobs {nSamples = 45, nFeatures = 3, centers = 3, clusterStd = 0.4, seed = 0w9}
      val mSpecKnn = MlDimReduce.fitSpectralEmbedding {
        nComponents = 2, affinity = MlDimReduce.NearestNeighborsEmbed, gamma = NONE, nNeighbors = SOME 8, seed = 0w9
      } xBlobs
      val mSpecRbf = MlDimReduce.fitSpectralEmbedding {
        nComponents = 2, affinity = MlDimReduce.RbfEmbed, gamma = SOME 0.5, nNeighbors = NONE, seed = 0w9
      } xBlobs
    in
      check ("Classical MDS zero stress on Euclidean 2D", MlDimReduce.mdsStress mClass < 1.0e~10);
      check ("SMACOF MDS low stress on Euclidean 2D", MlDimReduce.mdsStress mSmacof < 1.0e~4);
      check ("Non-metric precomputed MDS finite", allFinite (MlDimReduce.mdsEmbedding mNonMetric));
      check ("Isomap embedding shape [60, 2]", Tensor.shape isoEmb = [60, 2] andalso allFinite isoEmb);
      check ("Isomap transformIsomap(xTrain) reproduces embedding",
        Tensor.allClose {rtol = 1.0e~6, atol = 1.0e~6, equalNan = false} (isoEmb, isoTrainProj));
      check ("Isomap finite reconstructionError", Real.isFinite (#reconstructionError isoInfo));
      check ("LLE embedding shape & finite error",
        Tensor.shape lleEmb = [60, 2] andalso allFinite lleEmb andalso MlDimReduce.lleReconstructionError mLle >= 0.0);
      check ("LLE transform shape [10, 2]", Tensor.shape lleProj = [10, 2] andalso allFinite lleProj);
      check ("SpectralEmbedding KNN & RBF shapes",
        Tensor.shape (MlDimReduce.spectralEmbedding mSpecKnn) = [45, 2] andalso
        Tensor.shape (MlDimReduce.spectralEmbedding mSpecRbf) = [45, 2] andalso
        SparseMat.rows (MlDimReduce.spectralEmbedAffinity mSpecKnn) = 45)
    end

  fun testTsneAndUmap () =
    let
      val {x = xBlobs, y = yBlobs, ...} =
        MlDataset.makeBlobs {nSamples = 45, nFeatures = 4, centers = 3, clusterStd = 0.4, seed = 0w12}
      val resExact = MlDimReduce.fitTsne {
        nComponents = 2, perplexity = 10.0, earlyExaggeration = 12.0, learningRate = 100.0,
        nIter = 200, method = MlDimReduce.ExactTsne, angle = 0.5, init = "pca", seed = 0w12
      } xBlobs
      val resBh2 = MlDimReduce.fitTsne {
        nComponents = 2, perplexity = 10.0, earlyExaggeration = 12.0, learningRate = 100.0,
        nIter = 200, method = MlDimReduce.BarnesHutTsne, angle = 0.5, init = "random", seed = 0w12
      } xBlobs
      val resBh3 = MlDimReduce.fitTsne {
        nComponents = 3, perplexity = 10.0, earlyExaggeration = 12.0, learningRate = 100.0,
        nIter = 120, method = MlDimReduce.BarnesHutTsne, angle = 0.5, init = "pca", seed = 0w12
      } xBlobs
      val silExact = MlMetrics.silhouetteScore {
        metric = Tensor.DistEuclidean, x = MlDimReduce.tsneEmbedding resExact, labels = yBlobs
      }
      val silBh2 = MlMetrics.silhouetteScore {
        metric = Tensor.DistEuclidean, x = MlDimReduce.tsneEmbedding resBh2, labels = yBlobs
      }

      val mUmap = MlDimReduce.fitUmap {
        nNeighbors = 10, nComponents = 2, minDist = 0.1, spread = 1.0,
        nEpochs = 150, learningRate = 1.0, negativeSampleRate = 5,
        metric = MlNeighbors.MetricEuclidean, seed = 0w12
      } xBlobs
      val uEmb = MlDimReduce.umapEmbedding mUmap
      val uInfo = MlDimReduce.umapInfo mUmap
      val uTrans = MlDimReduce.transformUmap mUmap
                     (Tensor.slice (xBlobs, [Tensor.Range {start = SOME 0, stop = SOME 10, step = NONE}, Tensor.All]))
      val silUmap = MlMetrics.silhouetteScore {
        metric = Tensor.DistEuclidean, x = uEmb, labels = yBlobs
      }
    in
      check ("Exact t-SNE finite & separates blobs",
        allFinite (MlDimReduce.tsneEmbedding resExact) andalso silExact > 0.4);
      check ("Barnes-Hut 2D t-SNE finite & separates blobs",
        allFinite (MlDimReduce.tsneEmbedding resBh2) andalso silBh2 > 0.4);
      check ("Barnes-Hut 3D t-SNE shape [45, 3]",
        Tensor.shape (MlDimReduce.tsneEmbedding resBh3) = [45, 3] andalso
        allFinite (MlDimReduce.tsneEmbedding resBh3));
      check ("t-SNE finite KL divergence", Real.isFinite (#klDivergence (MlDimReduce.tsneInfo resBh2)));
      check ("UMAP positive (a, b)", #a uInfo > 0.0 andalso #b uInfo > 0.0);
      check ("UMAP embedding separates blobs", silUmap > 0.4);
      check ("UMAP transform shape [10, 2] & finite",
        Tensor.shape uTrans = [10, 2] andalso allFinite uTrans)
    end

  fun testPipeAdaptersAndErrors () =
    let
      val {x = xRaw, y = yIris, ...} = MlDataset.loadIris ()
      val xPos = Tensor.add (xRaw, Tensor.scalar TensorDtype.f64 1.0)
      val xSub = Tensor.contiguous (Tensor.slice (xPos, [Tensor.Range {start = SOME 0, stop = SOME 60, step = NONE}, Tensor.All]))
      val ySub = Tensor.contiguous (Tensor.slice (yIris, [Tensor.Range {start = SOME 0, stop = SOME 60, step = NONE}]))
      val specs = [
        MlDimReduce.asPca {nComponents = SOME 2, svdSolver = MlDimReduce.AutoSvd, whiten = false, iteratedPower = 2, seed = 0w1},
        MlDimReduce.asIncrementalPca {nComponents = SOME 2, batchSize = SOME 20, whiten = false},
        MlDimReduce.asTruncatedSvd {nComponents = 2, nIter = 3, seed = 0w1},
        MlDimReduce.asKernelPca {nComponents = SOME 2, kernel = MlDimReduce.KpcaRbf NONE, fitInverseTransform = true, alpha = 1.0},
        MlDimReduce.asNmf MlDimReduce.defaultNmfConfig,
        MlDimReduce.asFastIca {nComponents = SOME 2, algorithm = MlDimReduce.ParallelIca, whiten = true, funKind = MlDimReduce.LogCosh 1.0, maxIter = 100, tol = 1.0e~4, seed = 0w1},
        MlDimReduce.asFactorAnalysis {nComponents = SOME 2, tol = 1.0e~2, maxIter = 100, svdFlip = true},
        MlDimReduce.asDictionaryLearning {nComponents = 2, alpha = 0.5, maxIter = 30, tol = 1.0e~3, codeAlgo = MlDimReduce.OmpCode, nNonzeroCoefs = SOME 1, seed = 0w1},
        MlDimReduce.asIsomap {nNeighbors = 5, nComponents = 2, metric = MlNeighbors.MetricEuclidean, neighborAlgo = MlNeighbors.AutoAlgo},
        MlDimReduce.asLle {nNeighbors = 5, nComponents = 2, reg = 1.0e~3, neighborAlgo = MlNeighbors.AutoAlgo},
        MlDimReduce.asUmap {nNeighbors = 8, nComponents = 2, minDist = 0.1, spread = 1.0, nEpochs = 50, learningRate = 1.0, negativeSampleRate = 3, metric = MlNeighbors.MetricEuclidean, seed = 0w1}
      ]
      val () = List.app (fn spec =>
        let
          val fitted = #fit spec (xSub, NONE, NONE)
          val z = #transform fitted xSub
        in
          check ("Pipe " ^ #name spec ^ " shape [60, 2]", Tensor.shape z = [60, 2] andalso allFinite z)
        end) specs

      val pipe = MlPipe.pipelineClassifier (
        [MlDimReduce.asPca {nComponents = SOME 2, svdSolver = MlDimReduce.FullSvd, whiten = true, iteratedPower = 2, seed = 0w1}],
        MlLinear.asLogistic MlLinear.defaultLogisticConfig
      )
      val fittedPipe = #fit pipe (xSub, ySub, NONE)
      val acc = MlMetrics.accuracy {yTrue = ySub, yPred = #predict fittedPipe xSub, sampleWeight = NONE}

      val xNan = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, 2.0, 0.0 / 0.0, 4.0, 5.0, 6.0])
      val xInf = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, 2.0, 1.0 / 0.0, 4.0, 5.0, 6.0])
    in
      check ("PCA + Logistic pipeline accuracy > 0.9", acc > 0.9);
      Expect.raises ("PCA rejects NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitPca MlDimReduce.defaultPcaConfig xNan);
      Expect.raises ("IPCA rejects Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitIncrementalPca MlDimReduce.defaultIpcaConfig xInf);
      Expect.raises ("TruncatedSvd rejects NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitTruncatedSvd {nComponents = 1, nIter = 2, seed = 0w1} (MlMatrix.Dense xNan));
      Expect.raises ("KernelPca rejects Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitKernelPca MlDimReduce.defaultKpcaConfig xInf);
      Expect.raises ("NMF rejects NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitNmf MlDimReduce.defaultNmfConfig xNan);
      Expect.raises ("FastICA rejects Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitFastIca MlDimReduce.defaultFastIcaConfig xInf);
      Expect.raises ("FactorAnalysis rejects NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitFactorAnalysis MlDimReduce.defaultFactorAnalysisConfig xNan);
      Expect.raises ("DictionaryLearning rejects Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitDictionaryLearning MlDimReduce.defaultDictLearningConfig xInf);
      Expect.raises ("MDS rejects NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitMds MlDimReduce.defaultMdsConfig xNan);
      Expect.raises ("Isomap rejects Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitIsomap {nNeighbors = 2, nComponents = 1, metric = MlNeighbors.MetricEuclidean, neighborAlgo = MlNeighbors.AutoAlgo} xInf);
      Expect.raises ("LLE rejects NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitLle {nNeighbors = 2, nComponents = 1, reg = 1.0e~3, neighborAlgo = MlNeighbors.AutoAlgo} xNan);
      Expect.raises ("SpectralEmbedding rejects Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitSpectralEmbedding MlDimReduce.defaultSpectralEmbedConfig xInf);
      Expect.raises ("t-SNE rejects NaN", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitTsne {nComponents = 2, perplexity = 1.5, earlyExaggeration = 12.0, learningRate = 100.0, nIter = 50, method = MlDimReduce.ExactTsne, angle = 0.5, init = "random", seed = 0w1} xNan);
      Expect.raises ("UMAP rejects Inf", isMlErr MlError.NonFiniteInput,
        fn () => MlDimReduce.fitUmap {nNeighbors = 2, nComponents = 2, minDist = 0.1, spread = 1.0, nEpochs = 20, learningRate = 1.0, negativeSampleRate = 2, metric = MlNeighbors.MetricEuclidean, seed = 0w1} xInf)
    end

  fun testAuditRegressions () =
    let
      (* 1. PCA whiten=true on zero-variance column, small-scale 1e-8 data, and all-constant data *)
      val xZeroCol = Tensor.fromList TensorDtype.f64 ([6, 2], [
        ~2.0, 5.0,
        ~1.0, 5.0,
        0.0, 5.0,
        1.0, 5.0,
        2.0, 5.0,
        3.0, 5.0
      ])
      val pcaZeroCol = MlDimReduce.fitPca {
        nComponents = SOME 2, svdSolver = MlDimReduce.FullSvd, whiten = true, iteratedPower = 2, seed = 0w1
      } xZeroCol
      val zZeroCol = MlDimReduce.transformPca pcaZeroCol xZeroCol

      val xTiny = Tensor.fromList TensorDtype.f64 ([8, 2], [
        ~3.0e~8, ~1.0e~8,
        ~2.0e~8, 2.0e~8,
        ~1.0e~8, ~2.0e~8,
        0.0, 1.0e~8,
        1.0e~8, ~1.0e~8,
        2.0e~8, 2.0e~8,
        3.0e~8, 0.0,
        4.0e~8, ~1.0e~8
      ])
      val pcaTiny = MlDimReduce.fitPca {
        nComponents = SOME 2, svdSolver = MlDimReduce.FullSvd, whiten = true, iteratedPower = 2, seed = 0w1
      } xTiny
      val zTiny = MlDimReduce.transformPca pcaTiny xTiny
      val varTiny = Tensor.variance {axes = SOME [0], keepdims = false, ddof = 1} zTiny
      val recTiny = MlDimReduce.inverseTransformPca pcaTiny zTiny

      val xConst = Tensor.fromList TensorDtype.f64 ([5, 2], [
        3.0, 7.0, 3.0, 7.0, 3.0, 7.0, 3.0, 7.0, 3.0, 7.0
      ])
      val pcaConst = MlDimReduce.fitPca MlDimReduce.defaultPcaConfig xConst
      val evrConst = Tensor.toList (#explainedVarianceRatio (MlDimReduce.pcaInfo pcaConst))

      (* 2. TruncatedSVD large-offset (1e8) exact centered variance (dense + sparse CSR) *)
      val (xNoise, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [20, 3] (Random.fromSeed 0w21)
      val xOffset = Tensor.add (xNoise, Tensor.full TensorDtype.f64 ([20, 3], 1.0e8))
      val tsvdDense = MlDimReduce.fitTruncatedSvd {nComponents = 3, nIter = 5, seed = 0w21} (MlMatrix.Dense xOffset)
      val evrDenseSum = List.foldl op+ 0.0 (Tensor.toList (#explainedVarianceRatio (MlDimReduce.truncatedSvdInfo tsvdDense)))
      val spOffset = SparseMat.fromTensor {tol = 0.0} xOffset
      val tsvdSp = MlDimReduce.fitTruncatedSvd {nComponents = 3, nIter = 5, seed = 0w21} (MlMatrix.Sparse spOffset)
      val evrSpSum = List.foldl op+ 0.0 (Tensor.toList (#explainedVarianceRatio (MlDimReduce.truncatedSvdInfo tsvdSp)))

      (* 3. KernelPCA Poly with negative dot products (degree 2 & 3) + deterministic alpha sign *)
      val xNegDots = Tensor.fromList TensorDtype.f64 ([8, 2], [
        ~2.0, ~1.0,
        ~1.5, 1.0,
        ~0.5, ~1.5,
        0.5, 1.5,
        1.0, ~1.0,
        1.5, 0.5,
        2.0, 1.0,
        ~1.0, 2.0
      ])
      val kpcaPoly3 = MlDimReduce.fitKernelPca {
        nComponents = SOME 2,
        kernel = MlDimReduce.KpcaPoly {degree = 3, gamma = SOME 1.0, coef0 = 0.0},
        fitInverseTransform = false, alpha = 1.0
      } xNegDots
      val zKpca3 = MlDimReduce.transformKernelPca kpcaPoly3 xNegDots
      val kpcaAlphas = #alphas (MlDimReduce.kernelPcaInfo kpcaPoly3)
      val col0MaxPos =
        let
          fun lp (i, bestV, bestAbs) =
            if i >= 8 then bestV > 0.0
            else
              let val v = Tensor.get (kpcaAlphas, [i, 0])
                  val a = Real.abs v
              in if a > bestAbs then lp (i + 1, v, a) else lp (i + 1, bestV, bestAbs) end
        in lp (0, 0.0, ~1.0) end

      (* 4. NMF Frobenius MU with L1 penalty in denominator + all-zero matrix + HALS CD *)
      val xNmfPos = Tensor.fromList TensorDtype.f64 ([6, 3], [
        1.0, 0.2, 0.0,
        0.9, 0.1, 0.0,
        0.0, 1.0, 0.3,
        0.0, 0.8, 0.2,
        0.1, 0.0, 1.0,
        0.0, 0.1, 0.9
      ])
      val nmfMuL1 = MlDimReduce.fitNmf {
        nComponents = 2, solver = MlDimReduce.NmfMu, betaLoss = MlDimReduce.FrobeniusLoss,
        init = MlDimReduce.Nndsvda, tol = 1.0e~4, maxIter = 80,
        alphaW = 0.1, alphaH = 0.1, l1Ratio = 1.0, seed = 0w5
      } xNmfPos
      val wMuL1 = MlDimReduce.transformNmf nmfMuL1 xNmfPos
      val xZeros = Tensor.zeros TensorDtype.f64 [6, 3]
      val nmfZero = MlDimReduce.fitNmf {
        nComponents = 2, solver = MlDimReduce.NmfMu, betaLoss = MlDimReduce.FrobeniusLoss,
        init = MlDimReduce.Nndsvda, tol = 1.0e~4, maxIter = 20,
        alphaW = 0.1, alphaH = 0.1, l1Ratio = 0.5, seed = 0w5
      } xZeros
      val wZero = MlDimReduce.transformNmf nmfZero xZeros

      (* 5. FastICA with whiten = false honors nComponents = SOME 2 on 4-feature data *)
      val (xIca4, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [30, 4] (Random.fromSeed 0w31)
      val icaPar = MlDimReduce.fitFastIca {
        nComponents = SOME 2, algorithm = MlDimReduce.ParallelIca, whiten = false,
        funKind = MlDimReduce.LogCosh 1.0, maxIter = 50, tol = 1.0e~3, seed = 0w31
      } xIca4
      val icaDef = MlDimReduce.fitFastIca {
        nComponents = SOME 2, algorithm = MlDimReduce.DeflationIca, whiten = false,
        funKind = MlDimReduce.CubeFun, maxIter = 50, tol = 1.0e~3, seed = 0w31
      } xIca4
      val sPar = MlDimReduce.transformFastIca icaPar xIca4
      val sDef = MlDimReduce.transformFastIca icaDef xIca4
      val recPar = MlDimReduce.inverseTransformFastIca icaPar sPar

      (* 6. FactorAnalysis svdFlip=true keeps transformFactorAnalysis sign consistent with components *)
      val (zLat, _) = Tensor.randNormal {mean = 0.0, std = 2.0} [40, 2] (Random.fromSeed 0w41)
      val wTrue = Tensor.fromList TensorDtype.f64 ([2, 4], [
        ~2.0, ~1.5, ~1.0, ~0.5,
        0.5, ~2.5, 1.0, ~1.5
      ])
      val (faNoise, _) = Tensor.randNormal {mean = 0.0, std = 0.2} [40, 4] (Random.fromSeed 0w42)
      val xFa = Tensor.add (Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans,
        alpha = 1.0, a = zLat, b = wTrue, beta = 0.0, c = NONE
      }, faNoise)
      val faFlip = MlDimReduce.fitFactorAnalysis {
        nComponents = SOME 2, tol = 1.0e~3, maxIter = 100, svdFlip = true
      } xFa
      val faNoFlip = MlDimReduce.fitFactorAnalysis {
        nComponents = SOME 2, tol = 1.0e~3, maxIter = 100, svdFlip = false
      } xFa
      val zFaFlip = MlDimReduce.transformFactorAnalysis faFlip xFa
      val zFaNoFlip = MlDimReduce.transformFactorAnalysis faNoFlip xFa
      val recFaFlip = Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans,
        alpha = 1.0, a = zFaFlip, b = #components (MlDimReduce.factorAnalysisInfo faFlip),
        beta = 0.0, c = NONE
      }
      val recFaNoFlip = Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans,
        alpha = 1.0, a = zFaNoFlip, b = #components (MlDimReduce.factorAnalysisInfo faNoFlip),
        beta = 0.0, c = NONE
      }

      (* 7. SparseCoder OMP with a zero-norm dictionary atom *)
      val dictWithZero = Tensor.fromList TensorDtype.f64 ([3, 4], [
        0.0, 0.0, 0.0, 0.0,
        1.0, 0.0, 0.0, 0.0,
        0.0, 1.0, 0.0, 0.0
      ])
      val coderOmp = MlDimReduce.makeSparseCoder {
        algorithm = MlDimReduce.OmpCode, nNonzeroCoefs = SOME 2,
        alpha = 0.1, maxIter = 50, tol = 1.0e~9
      } dictWithZero
      val xOmp = Tensor.fromList TensorDtype.f64 ([1, 4], [3.0, ~2.0, 0.0, 0.0])
      val cOmp = MlDimReduce.transformSparseCoder coderOmp xOmp

      (* 8. MDS: ClassicalMds with nComponents > nSamples + Non-metric SMACOF monotonicity *)
      val xMds3 = Tensor.fromList TensorDtype.f64 ([3, 2], [0.0, 0.0, 1.0, 0.0, 0.0, 2.0])
      val mdsOver = MlDimReduce.fitMds {
        nComponents = 4, mode = MlDimReduce.ClassicalMds, metric = true,
        dissimilarity = MlDimReduce.EuclideanDissimilarity,
        nInit = 1, maxIter = 50, eps = 1.0e~4, seed = 0w1
      } xMds3
      val embOver = MlDimReduce.mdsEmbedding mdsOver

      val xLine = Tensor.fromList TensorDtype.f64 ([8, 2], [
        0.0, 0.0,
        1.0, 0.2,
        2.0, ~0.2,
        3.0, 0.3,
        4.0, ~0.1,
        5.0, 0.2,
        6.0, ~0.3,
        7.0, 0.0
      ])
      val dSqLine = Tensor.pdist Tensor.DistSqEuclidean xLine
      val mdsNm = MlDimReduce.fitMds {
        nComponents = 2, mode = MlDimReduce.SmacofMds, metric = false,
        dissimilarity = MlDimReduce.PrecomputedDissimilarity,
        nInit = 2, maxIter = 200, eps = 1.0e~5, seed = 0w19
      } dSqLine
      val embNm = MlDimReduce.mdsEmbedding mdsNm
      val dEmbNm = Tensor.pdist Tensor.DistEuclidean embNm
      val dNearNm = Tensor.get (dEmbNm, [0, 1])
      val dFarNm = Tensor.get (dEmbNm, [0, 7])

      (* 9. Isomap on disconnected k-NN graph (two far-apart clusters) *)
      val xDisconn = Tensor.fromList TensorDtype.f64 ([10, 2], [
        0.0, 0.0, 0.1, 0.0, 0.0, 0.1, 0.1, 0.1, 0.2, 0.0,
        1000.0, 0.0, 1000.1, 0.0, 1000.0, 0.1, 1000.1, 0.1, 1000.2, 0.0
      ])
      val isoDisconn = MlDimReduce.fitIsomap {
        nNeighbors = 2, nComponents = 2,
        metric = MlNeighbors.MetricEuclidean, neighborAlgo = MlNeighbors.AutoAlgo
      } xDisconn

      (* 10. t-SNE: n = 1 raises InvalidInput + Barnes-Hut with coincident/duplicate points *)
      val xOnePt = Tensor.fromList TensorDtype.f64 ([1, 2], [1.0, 2.0])
      val xTsneDup = Tensor.fromList TensorDtype.f64 ([12, 2], [
        0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.1, 0.0, 0.0, 0.1, ~0.1, 0.0,
        5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.1, 5.0, 5.0, 5.1, 4.9, 5.0
      ])
      val tsneBhDup = MlDimReduce.fitTsne {
        nComponents = 2, perplexity = 3.0, earlyExaggeration = 4.0, learningRate = 50.0,
        nIter = 40, method = MlDimReduce.BarnesHutTsne, angle = 0.5, init = "random", seed = 0w7
      } xTsneDup
      val tsneBhInfo = MlDimReduce.tsneInfo tsneBhDup

      (* 11. UMAP: duplicate points, nNeighbors >= n, nEpochs = 1, transformUmap *)
      val umapEdge = MlDimReduce.fitUmap {
        nNeighbors = 20, nComponents = 2, minDist = 0.1, spread = 1.0,
        nEpochs = 1, learningRate = 1.0, negativeSampleRate = 3,
        metric = MlNeighbors.MetricEuclidean, seed = 0w9
      } xTsneDup
      val umapTrans = MlDimReduce.transformUmap umapEdge xTsneDup
    in
      check ("PCA whiten=true zero-variance col finite & zero",
        allFinite zZeroCol andalso approx (1.0e~12, Tensor.get (zZeroCol, [0, 1]), 0.0));
      check ("PCA whiten=true small-scale 1e-8 preserves variance ~ 1.0",
        Tensor.allClose {rtol = 1.0e~5, atol = 1.0e~5, equalNan = false} (varTiny, Tensor.ones TensorDtype.f64 [2]));
      check ("PCA whiten=true small-scale 1e-8 inverseTransform exact",
        Tensor.allClose {rtol = 1.0e~6, atol = 1.0e~16, equalNan = false} (xTiny, recTiny));
      check ("PCA all-constant EVR all 0.0",
        List.all (fn v => approx (1.0e~12, v, 0.0)) evrConst);

      check ("TruncatedSVD large-offset 1e8 dense EVR sum ~ 1.0 (no cancellation)",
        approx (1.0e~4, evrDenseSum, 1.0));
      check ("TruncatedSVD large-offset 1e8 sparse EVR sum ~ 1.0 (no cancellation)",
        approx (1.0e~4, evrSpSum, 1.0));

      check ("KernelPCA Poly degree=3 negative dots finite",
        Tensor.shape zKpca3 = [8, 2] andalso allFinite zKpca3);
      check ("KernelPCA deterministic positive dominant alpha sign", col0MaxPos);

      check ("NMF MU Frobenius L1 finite & non-negative",
        allNonNeg wMuL1 andalso allNonNeg (MlDimReduce.nmfComponents nmfMuL1));
      check ("NMF all-zero input finite & non-negative",
        allNonNeg wZero andalso allNonNeg (MlDimReduce.nmfComponents nmfZero));

      check ("FastICA whiten=false Parallel honors nComponents=SOME 2",
        #nComponents (MlDimReduce.fastIcaInfo icaPar) = 2
        andalso Tensor.shape (#components (MlDimReduce.fastIcaInfo icaPar)) = [2, 4]
        andalso Tensor.shape sPar = [30, 2]
        andalso Tensor.shape recPar = [30, 4]
        andalso allFinite sPar);
      check ("FastICA whiten=false Deflation honors nComponents=SOME 2",
        #nComponents (MlDimReduce.fastIcaInfo icaDef) = 2
        andalso Tensor.shape (#components (MlDimReduce.fastIcaInfo icaDef)) = [2, 4]
        andalso Tensor.shape sDef = [30, 2]
        andalso allFinite sDef);

      check ("FactorAnalysis svdFlip=true matches svdFlip=false in Z @ components",
        Tensor.allClose {rtol = 1.0e~9, atol = 1.0e~9, equalNan = false} (recFaFlip, recFaNoFlip));

      check ("SparseCoder OMP ignores zero-norm atom & recovers exact coeffs",
        allFinite cOmp
        andalso approx (1.0e~9, Tensor.get (cOmp, [0, 0]), 0.0)
        andalso approx (1.0e~9, Tensor.get (cOmp, [0, 1]), 3.0)
        andalso approx (1.0e~9, Tensor.get (cOmp, [0, 2]), ~2.0));

      check ("ClassicalMds nComponents > nSamples zero-padded to [3, 4]",
        Tensor.shape embOver = [3, 4] andalso allFinite embOver
        andalso approx (1.0e~12, Tensor.get (embOver, [0, 3]), 0.0));
      check ("Non-metric SMACOF non-collapsed & preserves far > near order",
        allFinite embNm andalso Real.isFinite (MlDimReduce.mdsStress mdsNm)
        andalso dFarNm > 0.5 andalso dNearNm < 0.5 * dFarNm);

      check ("Isomap disconnected graph finite embedding & distMatrix",
        allFinite (MlDimReduce.isomapEmbedding isoDisconn)
        andalso allFinite (#distMatrix (MlDimReduce.isomapInfo isoDisconn)));

      Expect.raises ("t-SNE n=1 raises InvalidInput", isMlErr MlError.InvalidInput,
        fn () => MlDimReduce.fitTsne {
          nComponents = 2, perplexity = 0.5, earlyExaggeration = 4.0, learningRate = 50.0,
          nIter = 10, method = MlDimReduce.ExactTsne, angle = 0.5, init = "random", seed = 0w1
        } xOnePt);
      check ("BarnesHutTsne coincident/duplicate points finite embedding & KL",
        Tensor.shape (#embedding tsneBhInfo) = [12, 2]
        andalso allFinite (#embedding tsneBhInfo)
        andalso Real.isFinite (#klDivergence tsneBhInfo));

      check ("UMAP duplicates + nNeighbors >= n + nEpochs=1 finite fit & transform",
        Tensor.shape (MlDimReduce.umapEmbedding umapEdge) = [12, 2]
        andalso allFinite (MlDimReduce.umapEmbedding umapEdge)
        andalso Tensor.shape umapTrans = [12, 2]
        andalso allFinite umapTrans)
    end

  val tests =
    Test.describe "ml/dim_reduce"
      [Test.it "pca-and-randomized-svd" testPcaAndRandomizedSvd,
       Test.it "incremental-pca" testIncrementalPca,
       Test.it "truncated-svd" testTruncatedSvd,
       Test.it "kernel-pca" testKernelPca,
       Test.it "nmf-mu-hals-kl" testNmf,
       Test.it "fastica-and-factor-analysis" testFastIcaAndFactorAnalysis,
       Test.it "sparse-coder-and-dict-learning" testSparseCoderAndDictLearning,
       Test.it "mds-isomap-lle-spectral" testMdsIsomapLleSpectral,
       Test.it "tsne-and-umap" testTsneAndUmap,
       Test.it "pipe-adapters-and-errors" testPipeAdaptersAndErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MlDimReduceTestsMain =
  Main (struct val name = "ml/dim_reduce" val tests = MlDimReduceTests.tests end)
val () = MlDimReduceTestsMain.main ()
