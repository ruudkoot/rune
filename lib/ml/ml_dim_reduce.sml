(* Linear and nonlinear dimensionality reduction, matrix factorization, and
   manifold learning algorithms: PCA (Full and Randomized SVD), Incremental PCA,
   Truncated SVD, Kernel PCA, NMF (MU and HALS CD), FastICA, Factor Analysis,
   Dictionary Learning, Sparse Coder, MDS (Classical and SMACOF), Isomap, LLE,
   Spectral Embedding, t-SNE (Exact and Barnes-Hut), and UMAP.

   Implements: ML_DIM_REDUCE *)
structure MlDimReduce :> ML_DIM_REDUCE =
struct
  datatype svd_solver = AutoSvd | FullSvd | RandomizedSvd
  datatype kpca_kernel =
      KpcaLinear
    | KpcaRbf of real option
    | KpcaPoly of {degree : int, gamma : real option, coef0 : real}
    | KpcaSigmoid of {gamma : real option, coef0 : real}
    | KpcaCosine
  datatype nmf_solver = NmfMu | NmfCd
  datatype nmf_loss = FrobeniusLoss | KlDivergence
  datatype nmf_init = Nndsvd | Nndsvda | Nndsvdar | RandomNmf
  datatype ica_algo = ParallelIca | DeflationIca
  datatype ica_fun = LogCosh of real | ExpFun | CubeFun
  datatype sparse_code_algo = OmpCode | LassoCdCode
  datatype mds_mode = ClassicalMds | SmacofMds
  datatype dissimilarity_mode = EuclideanDissimilarity | PrecomputedDissimilarity
  datatype embed_affinity = NearestNeighborsEmbed | RbfEmbed
  datatype tsne_method = ExactTsne | BarnesHutTsne

  type pca_config = {
    nComponents : int option,
    svdSolver : svd_solver,
    whiten : bool,
    iteratedPower : int,
    seed : Word64.word
  }

  type ipca_config = {
    nComponents : int option,
    batchSize : int option,
    whiten : bool
  }

  type truncated_svd_config = {
    nComponents : int,
    nIter : int,
    seed : Word64.word
  }

  type kpca_config = {
    nComponents : int option,
    kernel : kpca_kernel,
    fitInverseTransform : bool,
    alpha : real
  }

  type nmf_config = {
    nComponents : int,
    solver : nmf_solver,
    betaLoss : nmf_loss,
    init : nmf_init,
    tol : real,
    maxIter : int,
    alphaW : real,
    alphaH : real,
    l1Ratio : real,
    seed : Word64.word
  }

  type fastica_config = {
    nComponents : int option,
    algorithm : ica_algo,
    whiten : bool,
    funKind : ica_fun,
    maxIter : int,
    tol : real,
    seed : Word64.word
  }

  type factor_analysis_config = {
    nComponents : int option,
    tol : real,
    maxIter : int,
    svdFlip : bool
  }

  type sparse_coder_config = {
    algorithm : sparse_code_algo,
    nNonzeroCoefs : int option,
    alpha : real,
    maxIter : int,
    tol : real
  }

  type dict_learning_config = {
    nComponents : int,
    alpha : real,
    maxIter : int,
    tol : real,
    codeAlgo : sparse_code_algo,
    nNonzeroCoefs : int option,
    seed : Word64.word
  }

  type mds_config = {
    nComponents : int,
    mode : mds_mode,
    metric : bool,
    dissimilarity : dissimilarity_mode,
    nInit : int,
    maxIter : int,
    eps : real,
    seed : Word64.word
  }

  type isomap_config = {
    nNeighbors : int,
    nComponents : int,
    metric : MlNeighbors.distance_metric,
    neighborAlgo : MlNeighbors.neighbor_algo
  }

  type lle_config = {
    nNeighbors : int,
    nComponents : int,
    reg : real,
    neighborAlgo : MlNeighbors.neighbor_algo
  }

  type spectral_embed_config = {
    nComponents : int,
    affinity : embed_affinity,
    gamma : real option,
    nNeighbors : int option,
    seed : Word64.word
  }

  type tsne_config = {
    nComponents : int,
    perplexity : real,
    earlyExaggeration : real,
    learningRate : real,
    nIter : int,
    method : tsne_method,
    angle : real,
    init : string,
    seed : Word64.word
  }

  type umap_config = {
    nNeighbors : int,
    nComponents : int,
    minDist : real,
    spread : real,
    nEpochs : int,
    learningRate : real,
    negativeSampleRate : int,
    metric : MlNeighbors.distance_metric,
    seed : Word64.word
  }

  type pca_model = {
    components : Tensor.f64,
    explainedVariance : Tensor.f64,
    explainedVarianceRatio : Tensor.f64,
    singularValues : Tensor.f64,
    mean : Tensor.f64,
    nComponents : int,
    nFeatures : int,
    whiten : bool
  }

  type ipca_model = {
    components : Tensor.f64,
    explainedVariance : Tensor.f64,
    explainedVarianceRatio : Tensor.f64,
    singularValues : Tensor.f64,
    mean : Tensor.f64,
    nComponents : int,
    kTarget : int,
    nFeatures : int,
    nSamplesSeen : int,
    totalSs : real,
    whiten : bool
  }

  type truncated_svd_model = {
    components : Tensor.f64,
    explainedVariance : Tensor.f64,
    explainedVarianceRatio : Tensor.f64,
    singularValues : Tensor.f64,
    nComponents : int,
    nFeatures : int
  }

  type kpca_model = {
    xTrain : Tensor.f64,
    kernel : kpca_kernel,
    gammaEff : real,
    eigenvalues : Tensor.f64,
    alphas : Tensor.f64,
    colMeansTrain : RealVector.vector,
    grandMeanTrain : real,
    nComponents : int,
    nFeatures : int,
    inverseInfo : {zTrain : Tensor.f64, dualCoef : Tensor.f64} option
  }

  type nmf_model = {
    components : Tensor.f64,
    reconstructionErr : real,
    nIter : int,
    nComponents : int,
    nFeatures : int,
    solver : nmf_solver,
    betaLoss : nmf_loss,
    tol : real,
    maxIter : int,
    alphaW : real,
    alphaH : real,
    l1Ratio : real
  }

  type fastica_model = {
    components : Tensor.f64,
    mixing : Tensor.f64,
    mean : Tensor.f64,
    nIter : int,
    nComponents : int,
    nFeatures : int
  }

  type factor_analysis_model = {
    components : Tensor.f64,
    loadings : Tensor.f64,
    noiseVariance : Tensor.f64,
    mean : Tensor.f64,
    projMatrix : Tensor.f64,
    logLikelihood : real,
    nIter : int,
    nComponents : int,
    nFeatures : int
  }

  type sparse_coder_model = {
    dictionary : Tensor.f64,
    gram : Tensor.f64,
    algorithm : sparse_code_algo,
    nNonzeroCoefs : int option,
    alpha : real,
    maxIter : int,
    tol : real,
    nComponents : int,
    nFeatures : int
  }

  type dict_learning_model = {
    components : Tensor.f64,
    coder : sparse_coder_model,
    nIter : int,
    nComponents : int,
    nFeatures : int
  }

  type mds_result = {
    embedding : Tensor.f64,
    stress : real,
    nIter : int
  }

  type isomap_model = {
    embedding : Tensor.f64,
    distMatrix : Tensor.f64,
    reconstructionError : real,
    nNeighbors : int,
    nComponents : int,
    nFeatures : int,
    nnIndex : MlNeighbors.index,
    colMeansTrain : RealVector.vector,
    grandMeanTrain : real,
    eigenvalues : Tensor.f64,
    eigenvectors : Tensor.f64
  }

  type lle_model = {
    embedding : Tensor.f64,
    reconstructionError : real,
    nNeighbors : int,
    nComponents : int,
    nFeatures : int,
    reg : real,
    xTrain : Tensor.f64,
    nnIndex : MlNeighbors.index
  }

  type spectral_embed_result = {
    embedding : Tensor.f64,
    affinityMatrix : SparseMat.f64
  }

  type tsne_result = {
    embedding : Tensor.f64,
    klDivergence : real,
    nIter : int
  }

  type umap_model = {
    embedding : Tensor.f64,
    a : real,
    b : real,
    graph : SparseMat.f64,
    nNeighbors : int,
    nComponents : int,
    nFeatures : int,
    nEpochs : int,
    learningRate : real,
    negativeSampleRate : int,
    nnIndex : MlNeighbors.index,
    seed : Word64.word
  }

  val defaultPcaConfig : pca_config = {
    nComponents = NONE,
    svdSolver = AutoSvd,
    whiten = false,
    iteratedPower = 4,
    seed = 0w42
  }

  val defaultIpcaConfig : ipca_config = {
    nComponents = NONE,
    batchSize = NONE,
    whiten = false
  }

  val defaultTruncatedSvdConfig : truncated_svd_config = {
    nComponents = 2,
    nIter = 5,
    seed = 0w42
  }

  val defaultKpcaConfig : kpca_config = {
    nComponents = NONE,
    kernel = KpcaRbf NONE,
    fitInverseTransform = false,
    alpha = 1.0
  }

  val defaultNmfConfig : nmf_config = {
    nComponents = 2,
    solver = NmfCd,
    betaLoss = FrobeniusLoss,
    init = Nndsvda,
    tol = 1.0e~4,
    maxIter = 200,
    alphaW = 0.0,
    alphaH = 0.0,
    l1Ratio = 0.0,
    seed = 0w42
  }

  val defaultFastIcaConfig : fastica_config = {
    nComponents = NONE,
    algorithm = ParallelIca,
    whiten = true,
    funKind = LogCosh 1.0,
    maxIter = 200,
    tol = 1.0e~4,
    seed = 0w42
  }

  val defaultFactorAnalysisConfig : factor_analysis_config = {
    nComponents = NONE,
    tol = 1.0e~2,
    maxIter = 1000,
    svdFlip = true
  }

  val defaultSparseCoderConfig : sparse_coder_config = {
    algorithm = OmpCode,
    nNonzeroCoefs = NONE,
    alpha = 1.0,
    maxIter = 1000,
    tol = 1.0e~6
  }

  val defaultDictLearningConfig : dict_learning_config = {
    nComponents = 2,
    alpha = 1.0,
    maxIter = 100,
    tol = 1.0e~4,
    codeAlgo = LassoCdCode,
    nNonzeroCoefs = NONE,
    seed = 0w42
  }

  val defaultMdsConfig : mds_config = {
    nComponents = 2,
    mode = SmacofMds,
    metric = true,
    dissimilarity = EuclideanDissimilarity,
    nInit = 4,
    maxIter = 300,
    eps = 1.0e~3,
    seed = 0w42
  }

  val defaultIsomapConfig : isomap_config = {
    nNeighbors = 5,
    nComponents = 2,
    metric = MlNeighbors.MetricEuclidean,
    neighborAlgo = MlNeighbors.AutoAlgo
  }

  val defaultLleConfig : lle_config = {
    nNeighbors = 5,
    nComponents = 2,
    reg = 1.0e~3,
    neighborAlgo = MlNeighbors.AutoAlgo
  }

  val defaultSpectralEmbedConfig : spectral_embed_config = {
    nComponents = 2,
    affinity = NearestNeighborsEmbed,
    gamma = NONE,
    nNeighbors = NONE,
    seed = 0w42
  }

  val defaultTsneConfig : tsne_config = {
    nComponents = 2,
    perplexity = 30.0,
    earlyExaggeration = 12.0,
    learningRate = 200.0,
    nIter = 1000,
    method = BarnesHutTsne,
    angle = 0.5,
    init = "pca",
    seed = 0w42
  }

  val defaultUmapConfig : umap_config = {
    nNeighbors = 15,
    nComponents = 2,
    minDist = 0.1,
    spread = 1.0,
    nEpochs = 200,
    learningRate = 1.0,
    negativeSampleRate = 5,
    metric = MlNeighbors.MetricEuclidean,
    seed = 0w42
  }

  (* ---- Shared Validation & Linear Algebra Utilities ---- *)

  fun checkPosInt (name : string, v : int) : unit =
    if v <= 0 then
      MlError.fail (MlError.InvalidConfig, name ^ " must be >= 1")
    else ()

  fun checkNonNegInt (name : string, v : int) : unit =
    if v < 0 then
      MlError.fail (MlError.InvalidConfig, name ^ " must be >= 0")
    else ()

  fun checkFiniteReal (name : string, v : real) : unit =
    if not (Real.isFinite v) then
      MlError.fail (MlError.InvalidConfig, name ^ " must be finite")
    else ()

  fun checkPosReal (name : string, v : real) : unit =
    (checkFiniteReal (name, v);
     if v <= 0.0 then
       MlError.fail (MlError.InvalidConfig, name ^ " must be > 0")
     else ())

  fun checkNonNegReal (name : string, v : real) : unit =
    (checkFiniteReal (name, v);
     if v < 0.0 then
       MlError.fail (MlError.InvalidConfig, name ^ " must be >= 0")
     else ())

  fun checkComponentLimit (name : string, k : int) : unit =
    let
      val lim = #maxComponents MlError.defaultLimits
    in
      checkPosInt (name, k);
      if k > lim then
        MlError.fail (MlError.LimitExceeded, name ^ " exceeds maxComponents")
      else ()
    end

  fun checkIterLimit (name : string, it : int) : unit =
    let
      val lim = #maxIter MlError.defaultLimits
    in
      checkPosInt (name, it);
      if it > lim then
        MlError.fail (MlError.LimitExceeded, name ^ " exceeds maxIter")
      else ()
    end

  fun checkQuadraticLimit (what : string, n : int, bytesPerPair : int) : unit =
    let
      val maxBytes = #maxBytes MlError.defaultLimits
      val nn = IntInf.fromInt n
      val need = IntInf.* (IntInf.* (nn, nn), IntInf.fromInt bytesPerPair)
    in
      if IntInf.> (need, maxBytes) then
        MlError.fail (MlError.LimitExceeded,
          what ^ " pairwise matrix (" ^ Int.toString n ^ "x" ^ Int.toString n ^ ") exceeds maxBytes")
      else ()
    end

  fun intPow (base : real, exp : int) : real =
    let
      fun lp (b, e, acc) =
        if e <= 0 then acc
        else if e = 1 then acc * b
        else if e mod 2 = 1 then lp (b * b, e div 2, acc * b)
        else lp (b * b, e div 2, acc)
    in
      lp (base, exp, 1.0)
    end

  fun checkDense2d (x : Tensor.f64) : int * int =
    MlMatrix.validateDense2d {allowNaN = false} x

  fun checkFeatureMatch (expectedP : int, x : Tensor.f64) : int * int =
    let
      val (n, p) = checkDense2d x
    in
      if p <> expectedP then
        MlError.fail (MlError.ShapeMismatch,
          "expected " ^ Int.toString expectedP ^ " features, got " ^ Int.toString p)
      else (n, p)
    end

  fun checkFiniteVec1d (name : string, expectedLen : int, t : Tensor.f64) : RealVector.vector =
    case Tensor.shape t of
      [len] =>
        if len <> expectedLen then
          MlError.fail (MlError.ShapeMismatch,
            name ^ " expected length " ^ Int.toString expectedLen ^ ", got " ^ Int.toString len)
        else
          let
            val rv = Tensor.toRealVector (Tensor.contiguous t)
            fun lp i =
              if i >= len then ()
              else if not (Real.isFinite (RealVector.sub (rv, i))) then
                MlError.fail (MlError.NonFiniteInput, name ^ " contains non-finite value")
              else lp (i + 1)
          in
            lp 0;
            rv
          end
    | s =>
        MlError.fail (MlError.ShapeMismatch,
          name ^ " expected rank 1, got rank " ^ Int.toString (List.length s))

  fun checkNonNegVec1d (name : string, expectedLen : int, t : Tensor.f64) : RealVector.vector =
    let
      val rv = checkFiniteVec1d (name, expectedLen, t)
      fun lp i =
        if i >= expectedLen then ()
        else if RealVector.sub (rv, i) < 0.0 then
          MlError.fail (MlError.InvalidInput, name ^ " contains negative value")
        else lp (i + 1)
    in
      lp 0;
      rv
    end

  fun colMeansRv (rv : RealVector.vector, n : int, p : int) : RealVector.vector =
    let
      val acc = RealArray.array (p, 0.0)
      fun rowLp i =
        if i >= n then ()
        else
          let
            val base = i * p
            fun colLp j =
              if j >= p then ()
              else
                (RealArray.update (acc, j, RealArray.sub (acc, j) + RealVector.sub (rv, base + j));
                 colLp (j + 1))
          in
            colLp 0;
            rowLp (i + 1)
          end
      val () = rowLp 0
      val invN = 1.0 / Real.fromInt n
    in
      RealVector.tabulate (p, fn j => RealArray.sub (acc, j) * invN)
    end

  fun centerMatrixRv (rv : RealVector.vector, meanRv : RealVector.vector, n : int, p : int) : Tensor.f64 =
    let
      val out = RealArray.array (n * p, 0.0)
      fun rowLp i =
        if i >= n then ()
        else
          let
            val base = i * p
            fun colLp j =
              if j >= p then ()
              else
                (RealArray.update (out, base + j,
                   RealVector.sub (rv, base + j) - RealVector.sub (meanRv, j));
                 colLp (j + 1))
          in
            colLp 0;
            rowLp (i + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun addRowMeanRv (rv : RealVector.vector, meanRv : RealVector.vector, n : int, p : int) : Tensor.f64 =
    let
      val out = RealArray.array (n * p, 0.0)
      fun rowLp i =
        if i >= n then ()
        else
          let
            val base = i * p
            fun colLp j =
              if j >= p then ()
              else
                (RealArray.update (out, base + j,
                   RealVector.sub (rv, base + j) + RealVector.sub (meanRv, j));
                 colLp (j + 1))
          in
            colLp 0;
            rowLp (i + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, p], RealArray.vector out)
    end

  fun sumSqRv (rv : RealVector.vector) : real =
    let
      val len = RealVector.length rv
      fun lp (i, acc) =
        if i >= len then acc
        else
          let val v = RealVector.sub (rv, i)
          in lp (i + 1, acc + v * v) end
    in
      lp (0, 0.0)
    end

  (* Deterministic sign flip: largest-magnitude element of each component row in `vh` is positive. *)
  fun svdFlipRows (vh : Tensor.f64) : Tensor.f64 =
    let
      val (k, p) =
        case Tensor.shape vh of
          [r, c] => (r, c)
        | _ => MlError.fail (MlError.InvalidInput, "svdFlipRows expects 2-D tensor")
      val rv = Tensor.toRealVector (Tensor.contiguous vh)
      val out = RealArray.array (k * p, 0.0)
      fun rowLp c =
        if c >= k then ()
        else
          let
            val base = c * p
            fun findMax (j, bestJ, bestAbs) =
              if j >= p then bestJ
              else
                let val a = Real.abs (RealVector.sub (rv, base + j))
                in if a > bestAbs then findMax (j + 1, j, a) else findMax (j + 1, bestJ, bestAbs) end
            val bj = findMax (0, 0, ~1.0)
            val sgn = if p > 0 andalso RealVector.sub (rv, base + bj) < 0.0 then ~1.0 else 1.0
            fun copyJ j =
              if j >= p then ()
              else
                (RealArray.update (out, base + j, sgn * RealVector.sub (rv, base + j));
                 copyJ (j + 1))
          in
            copyJ 0;
            rowLp (c + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([k, p], RealArray.vector out)
    end

  (* Deterministic sign flip for both `u [n, k]` columns and `vh [k, p]` rows. *)
  fun svdFlipBoth (u : Tensor.f64, vh : Tensor.f64) : Tensor.f64 * Tensor.f64 =
    let
      val (n, k) =
        case Tensor.shape u of
          [r, c] => (r, c)
        | _ => MlError.fail (MlError.InvalidInput, "svdFlipBoth expects 2-D u")
      val (k2, p) =
        case Tensor.shape vh of
          [r, c] => (r, c)
        | _ => MlError.fail (MlError.InvalidInput, "svdFlipBoth expects 2-D vh")
      val () =
        if k <> k2 then MlError.fail (MlError.ShapeMismatch, "svdFlipBoth component mismatch")
        else ()
      val uRv = Tensor.toRealVector (Tensor.contiguous u)
      val vhRv = Tensor.toRealVector (Tensor.contiguous vh)
      val signs = RealArray.array (k, 1.0)
      val () =
        let
          fun lp c =
            if c >= k then ()
            else
              let
                val base = c * p
                fun findMax (j, bestJ, bestAbs) =
                  if j >= p then bestJ
                  else
                    let val a = Real.abs (RealVector.sub (vhRv, base + j))
                    in if a > bestAbs then findMax (j + 1, j, a) else findMax (j + 1, bestJ, bestAbs) end
                val bj = findMax (0, 0, ~1.0)
                val sgn = if p > 0 andalso RealVector.sub (vhRv, base + bj) < 0.0 then ~1.0 else 1.0
              in
                RealArray.update (signs, c, sgn);
                lp (c + 1)
              end
        in lp 0 end
      val uOut = RealArray.array (n * k, 0.0)
      val () =
        let
          fun rowLp i =
            if i >= n then ()
            else
              let
                val base = i * k
                fun colLp c =
                  if c >= k then ()
                  else
                    (RealArray.update (uOut, base + c,
                       RealArray.sub (signs, c) * RealVector.sub (uRv, base + c));
                     colLp (c + 1))
              in
                colLp 0;
                rowLp (i + 1)
              end
        in rowLp 0 end
      val vhOut = RealArray.array (k * p, 0.0)
      val () =
        let
          fun rowLp c =
            if c >= k then ()
            else
              let
                val base = c * p
                val sgn = RealArray.sub (signs, c)
                fun colLp j =
                  if j >= p then ()
                  else
                    (RealArray.update (vhOut, base + j, sgn * RealVector.sub (vhRv, base + j));
                     colLp (j + 1))
              in
                colLp 0;
                rowLp (c + 1)
              end
        in rowLp 0 end
    in
      (Tensor.fromRealVector ([n, k], RealArray.vector uOut),
       Tensor.fromRealVector ([k, p], RealArray.vector vhOut))
    end

  fun sliceRowsTop (mat : Tensor.f64, k : int) : Tensor.f64 =
    Tensor.contiguous (Tensor.slice (mat, [Tensor.Range {start = SOME 0, stop = SOME k, step = NONE}, Tensor.All]))

  fun sliceColsTop (mat : Tensor.f64, k : int) : Tensor.f64 =
    Tensor.contiguous (Tensor.slice (mat, [Tensor.All, Tensor.Range {start = SOME 0, stop = SOME k, step = NONE}]))

  fun sliceVecTop (vec : Tensor.f64, k : int) : Tensor.f64 =
    Tensor.contiguous (Tensor.slice (vec, [Tensor.Range {start = SOME 0, stop = SOME k, step = NONE}]))

  (* Halko-Martinsson-Tropp (2011) randomized SVD using abstract matrix-matrix operators. *)
  fun randomizedSvdOp {
      matMul : Tensor.f64 -> Tensor.f64,
      matMulT : Tensor.f64 -> Tensor.f64,
      n : int,
      p : int,
      k : int,
      nIter : int,
      seed : Word64.word
    } : {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64} =
    let
      val maxRank = Int.min (n, p)
      val oversample = Int.min (10, Int.max (0, maxRank - k))
      val qSize = Int.min (maxRank, k + oversample)
      val gen0 = Random.fromSeed seed
      val (omega, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [p, qSize] gen0
      val y0 = matMul omega
      val q0 = #q (Lapack.qr {mode = Lapack.QrReduced} y0)
      fun powerLoop (it, q) =
        if it >= nIter then q
        else
          let
            val z = matMulT q
            val qz = #q (Lapack.qr {mode = Lapack.QrReduced} z)
            val y = matMul qz
            val qNext = #q (Lapack.qr {mode = Lapack.QrReduced} y)
          in
            powerLoop (it + 1, qNext)
          end
      val qFinal = powerLoop (0, q0)
      (* B = Q^T * A = (A^T * Q)^T : [qSize, p] *)
      val bt = matMulT qFinal
      val b = Tensor.contiguous (Tensor.transpose bt)
      val {u = ub, s = sb, vh = vhb} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} b
      val uFull = Blas.gemm {
        transA = Blas.NoTrans,
        transB = Blas.NoTrans,
        alpha = 1.0,
        a = qFinal,
        b = ub,
        beta = 0.0,
        c = NONE
      }
      val uK = sliceColsTop (uFull, k)
      val sK = sliceVecTop (sb, k)
      val vhK = sliceRowsTop (vhb, k)
      val (uFlip, vhFlip) = svdFlipBoth (uK, vhK)
    in
      {u = uFlip, s = sK, vh = vhFlip}
    end

  (* Symmetric eigendecomposition sorted descending (`Lapack.eigh` returns ascending). *)
  fun symEighDesc (symMat : Tensor.f64) : {values : Tensor.f64, vectors : Tensor.f64} =
    let
      val {values = valsAsc, vectors = vecsAsc} = Lapack.eigh {uplo = Lapack.Lower} symMat
      val n = Tensor.size valsAsc
      val vRv = Tensor.toRealVector (Tensor.contiguous valsAsc)
      val mRv = Tensor.toRealVector (Tensor.contiguous vecsAsc)
      val valsDesc = RealVector.tabulate (n, fn c => RealVector.sub (vRv, n - 1 - c))
      val vecsDesc = RealArray.array (n * n, 0.0)
      val () =
        let
          fun rowLp i =
            if i >= n then ()
            else
              let
                val base = i * n
                fun colLp c =
                  if c >= n then ()
                  else
                    (RealArray.update (vecsDesc, base + c, RealVector.sub (mRv, base + (n - 1 - c)));
                     colLp (c + 1))
              in
                colLp 0;
                rowLp (i + 1)
              end
        in rowLp 0 end
    in
      {values = Tensor.fromRealVector ([n], valsDesc),
       vectors = Tensor.fromRealVector ([n, n], RealArray.vector vecsDesc)}
    end

  fun symmetrizeSquare (arr : RealArray.array, n : int) : Tensor.f64 =
    let
      fun iLp i =
        if i >= n then ()
        else
          let
            fun jLp j =
              if j >= i then ()
              else
                let
                  val v = 0.5 * (RealArray.sub (arr, i * n + j) + RealArray.sub (arr, j * n + i))
                in
                  RealArray.update (arr, i * n + j, v);
                  RealArray.update (arr, j * n + i, v);
                  jLp (j + 1)
                end
          in
            jLp 0;
            iLp (i + 1)
          end
      val () = iLp 0
    in
      Tensor.fromRealVector ([n, n], RealArray.vector arr)
    end

  fun sortByKeyAsc (pairs : (real * int) list) : (real * int) list =
    let
      val arr = Array.fromList pairs
      val len = Array.length arr
      fun swap (i, j) =
        let val t = Array.sub (arr, i)
        in Array.update (arr, i, Array.sub (arr, j)); Array.update (arr, j, t) end
      fun qsort (lo, hi) =
        if lo >= hi then ()
        else
          let
            val piv = #1 (Array.sub (arr, lo + (hi - lo) div 2))
            fun part (l, r) =
              if l > r then (l, r)
              else
                let
                  fun incL i = if i <= hi andalso #1 (Array.sub (arr, i)) < piv then incL (i + 1) else i
                  fun decR j = if j >= lo andalso #1 (Array.sub (arr, j)) > piv then decR (j - 1) else j
                  val i = incL l
                  val j = decR r
                in
                  if i <= j then (swap (i, j); part (i + 1, j - 1)) else (i, j)
                end
            val (i, j) = part (lo, hi)
          in
            if lo < j then qsort (lo, j) else ();
            if i < hi then qsort (i, hi) else ()
          end
      val () = if len > 1 then qsort (0, len - 1) else ()
    in
      Array.foldr op:: [] arr
    end

  (* ---- Shared `StatsMultivar` Boundary Adapter ---- *)

  fun mapStatsError (StatsError.Error {code, message}) =
        let
          val mlCode =
            case code of
              StatsError.InvalidConfig => MlError.InvalidConfig
            | StatsError.InvalidInput => MlError.InvalidInput
            | StatsError.ShapeMismatch => MlError.ShapeMismatch
            | StatsError.NonFiniteInput => MlError.NonFiniteInput
            | StatsError.EmptyData => MlError.EmptyData
            | StatsError.InsufficientData => MlError.InvalidInput
            | StatsError.RankDeficient => MlError.SingularCovariance
            | StatsError.SingularMatrix => MlError.SingularCovariance
            | StatsError.ConvergenceFailure => MlError.ConvergenceFailure
            | StatsError.LimitExceeded => MlError.LimitExceeded
            | StatsError.InvalidFormat => MlError.InvalidFormat
            | StatsError.UnsupportedOperation => MlError.UnsupportedOperation
            | _ => MlError.InvalidInput
        in
          MlError.fail (mlCode, message)
        end
    | mapStatsError ex = raise ex

  val mlStatsLimits : StatsLimits.t = {
    maxSamples = #maxSamples MlError.defaultLimits,
    maxFeatures = #maxFeatures MlError.defaultLimits,
    maxGroups = #maxClusters MlError.defaultLimits,
    maxChains = #maxChains StatsLimits.default,
    maxDraws = #maxDraws StatsLimits.default,
    maxTreeDepth = #maxTreeDepth StatsLimits.default,
    maxFormulaDepth = #maxFormulaDepth StatsLimits.default,
    maxFormulaTerms = #maxFormulaTerms StatsLimits.default,
    maxLag = #maxLag StatsLimits.default,
    maxOrder = #maxOrder StatsLimits.default,
    maxIter = #maxIter MlError.defaultLimits,
    maxExactStates = #maxExactStates StatsLimits.default,
    maxBytes = #maxBytes MlError.defaultLimits,
    maxJsonDepth = #maxJsonDepth MlError.defaultLimits
  }

  (* ---- 1. Principal Component Analysis (PCA) ---- *)

  fun fitPca (cfg : pca_config) (x : Tensor.f64) : pca_model =
    let
      val (n, p) = checkDense2d x
      val maxComp = Int.min (n, p)
      val k =
        case #nComponents cfg of
          NONE => maxComp
        | SOME c =>
            let val () = checkComponentLimit ("Pca nComponents", c)
            in
              if c > maxComp then
                MlError.fail (MlError.InvalidConfig,
                  "Pca nComponents (" ^ Int.toString c ^ ") exceeds min(nSamples, nFeatures)=" ^ Int.toString maxComp)
              else c
            end
      val () = checkNonNegInt ("Pca iteratedPower", #iteratedPower cfg)
      val solver =
        case #svdSolver cfg of
          AutoSvd =>
            if Int.max (n, p) <= 500 orelse Real.fromInt k >= 0.8 * Real.fromInt maxComp then FullSvd
            else RandomizedSvd
        | s => s
    in
      case solver of
        FullSvd =>
          let
            val res =
              (StatsMultivar.pca {
                limits = mlStatsLimits,
                data = x,
                nComponents = SOME k,
                standardize = false
              })
              handle ex => mapStatsError ex
          in
            {
              components = #components res,
              explainedVariance = #explainedVariance res,
              explainedVarianceRatio = #explainedVarianceRatio res,
              singularValues = #singularValues res,
              mean = #mean res,
              nComponents = k,
              nFeatures = p,
              whiten = #whiten cfg
            }
          end
      | RandomizedSvd =>
          let
            val xCont = Tensor.contiguous x
            val xRv = Tensor.toRealVector xCont
            val meanRv = colMeansRv (xRv, n, p)
            val xc = centerMatrixRv (xRv, meanRv, n, p)
            val xcRv = Tensor.toRealVector xc
            val totalSs = sumSqRv xcRv
            val {s = sK, vh = vhK, ...} = randomizedSvdOp {
              matMul = fn m => Blas.gemm {
                transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0,
                a = xc, b = m, beta = 0.0, c = NONE
              },
              matMulT = fn m => Blas.gemm {
                transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0,
                a = xc, b = m, beta = 0.0, c = NONE
              },
              n = n, p = p, k = k, nIter = #iteratedPower cfg, seed = #seed cfg
            }
            val sRv = Tensor.toRealVector (Tensor.contiguous sK)
            val denom = if n > 1 then Real.fromInt (n - 1) else 1.0
            val totalVar = if n > 1 then totalSs / denom else 0.0
            val evRv = RealVector.tabulate (k, fn c =>
              if n <= 1 then 0.0
              else
                let val sv = RealVector.sub (sRv, c)
                in (sv * sv) / denom end)
            val evrRv = RealVector.tabulate (k, fn c =>
              if totalVar <= 0.0 then 0.0 else RealVector.sub (evRv, c) / totalVar)
          in
            {
              components = vhK,
              explainedVariance = Tensor.fromRealVector ([k], evRv),
              explainedVarianceRatio = Tensor.fromRealVector ([k], evrRv),
              singularValues = sK,
              mean = Tensor.fromRealVector ([p], meanRv),
              nComponents = k,
              nFeatures = p,
              whiten = #whiten cfg
            }
          end
      | AutoSvd => raise Fail "unreachable"
    end

  fun transformPca (m : pca_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p) = checkFeatureMatch (#nFeatures m, x)
      val xRv = Tensor.toRealVector (Tensor.contiguous x)
      val meanRv = Tensor.toRealVector (#mean m)
      val xc = centerMatrixRv (xRv, meanRv, n, p)
      val proj = Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.Trans,
        alpha = 1.0, a = xc, b = #components m, beta = 0.0, c = NONE
      }
    in
      if not (#whiten m) then proj
      else
        let
          val k = #nComponents m
          val projRv = Tensor.toRealVector (Tensor.contiguous proj)
          val evRv = Tensor.toRealVector (#explainedVariance m)
          val invStd = RealVector.tabulate (k, fn c =>
            let val ev = RealVector.sub (evRv, c)
            in
              if ev > 1.0e~300 then
                let val s = 1.0 / Math.sqrt ev
                in if Real.isFinite s then s else 0.0 end
              else 0.0
            end)
          val out = RealArray.array (n * k, 0.0)
          fun rowLp i =
            if i >= n then ()
            else
              let
                val base = i * k
                fun colLp c =
                  if c >= k then ()
                  else
                    (RealArray.update (out, base + c,
                       RealVector.sub (projRv, base + c) * RealVector.sub (invStd, c));
                     colLp (c + 1))
              in
                colLp 0;
                rowLp (i + 1)
              end
          val () = rowLp 0
        in
          Tensor.fromRealVector ([n, k], RealArray.vector out)
        end
    end

  fun inverseTransformPca (m : pca_model) (z : Tensor.f64) : Tensor.f64 =
    let
      val (n, kIn) = checkDense2d z
      val k = #nComponents m
      val p = #nFeatures m
      val () =
        if kIn <> k then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString k ^ " components, got " ^ Int.toString kIn)
        else ()
      val zAdj =
        if not (#whiten m) then Tensor.contiguous z
        else
          let
            val zRv = Tensor.toRealVector (Tensor.contiguous z)
            val evRv = Tensor.toRealVector (#explainedVariance m)
            val stdV = RealVector.tabulate (k, fn c =>
              let val ev = RealVector.sub (evRv, c)
              in if ev > 0.0 then Math.sqrt ev else 0.0 end)
            val out = RealArray.array (n * k, 0.0)
            fun rowLp i =
              if i >= n then ()
              else
                let
                  val base = i * k
                  fun colLp c =
                    if c >= k then ()
                    else
                      (RealArray.update (out, base + c,
                         RealVector.sub (zRv, base + c) * RealVector.sub (stdV, c));
                       colLp (c + 1))
                in
                  colLp 0;
                  rowLp (i + 1)
                end
            val () = rowLp 0
          in
            Tensor.fromRealVector ([n, k], RealArray.vector out)
          end
      val recXc = Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans,
        alpha = 1.0, a = zAdj, b = #components m, beta = 0.0, c = NONE
      }
      val recRv = Tensor.toRealVector (Tensor.contiguous recXc)
      val meanRv = Tensor.toRealVector (#mean m)
    in
      addRowMeanRv (recRv, meanRv, n, p)
    end

  fun pcaInfo (m : pca_model) = {
    components = #components m,
    explainedVariance = #explainedVariance m,
    explainedVarianceRatio = #explainedVarianceRatio m,
    singularValues = #singularValues m,
    mean = #mean m,
    nComponents = #nComponents m
  }

  fun pcaComponents (m : pca_model) : Tensor.f64 = #components m
  fun pcaExplainedVariance (m : pca_model) : Tensor.f64 = #explainedVariance m
  fun pcaWhiten (m : pca_model) : bool = #whiten m

  fun fromPcaSpec {components, explainedVariance, explainedVarianceRatio, singularValues, mean, whiten} : pca_model =
    let
      val (k, p) = checkDense2d components
      val () = checkComponentLimit ("Pca nComponents", k)
      val () =
        if k > p then
          MlError.fail (MlError.ShapeMismatch, "PCA components rows exceed feature count")
        else ()
      val _ = checkNonNegVec1d ("PCA explainedVariance", k, explainedVariance)
      val _ = checkNonNegVec1d ("PCA explainedVarianceRatio", k, explainedVarianceRatio)
      val _ = checkNonNegVec1d ("PCA singularValues", k, singularValues)
      val _ = checkFiniteVec1d ("PCA mean", p, mean)
    in
      {
        components = Tensor.contiguous components,
        explainedVariance = Tensor.contiguous explainedVariance,
        explainedVarianceRatio = Tensor.contiguous explainedVarianceRatio,
        singularValues = Tensor.contiguous singularValues,
        mean = Tensor.contiguous mean,
        nComponents = k,
        nFeatures = p,
        whiten = whiten
      }
    end

  (* ---- 2. Incremental PCA (Bounded-Memory Streaming SVD) ---- *)

  fun partialFitIncrementalPca (cfg : ipca_config) (prevOpt : ipca_model option) (x : Tensor.f64) : ipca_model =
    let
      val (n2, p) = checkDense2d x
      val kTarget =
        case #nComponents cfg of
          NONE => p
        | SOME c =>
            let val () = checkComponentLimit ("IncrementalPca nComponents", c)
            in
              if c > p then
                MlError.fail (MlError.InvalidConfig,
                  "IncrementalPca nComponents (" ^ Int.toString c ^ ") exceeds nFeatures=" ^ Int.toString p)
              else c
            end
      val xRv = Tensor.toRealVector (Tensor.contiguous x)
      val batchMean = colMeansRv (xRv, n2, p)
      val batchXc = centerMatrixRv (xRv, batchMean, n2, p)
      val batchXcRv = Tensor.toRealVector batchXc
      val batchSs = sumSqRv batchXcRv
    in
      case prevOpt of
        NONE =>
          let
            val kCur = Int.min (kTarget, Int.min (n2, p))
            val {s, vh, ...} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} batchXc
            val sK = sliceVecTop (s, kCur)
            val vhK = svdFlipRows (sliceRowsTop (vh, kCur))
            val sRv = Tensor.toRealVector sK
            val denom = if n2 > 1 then Real.fromInt (n2 - 1) else 1.0
            val totalVar = if n2 > 1 then batchSs / denom else 0.0
            val evRv = RealVector.tabulate (kCur, fn c =>
              if n2 <= 1 then 0.0 else let val sv = RealVector.sub (sRv, c) in (sv * sv) / denom end)
            val evrRv = RealVector.tabulate (kCur, fn c =>
              if totalVar <= 0.0 then 0.0 else RealVector.sub (evRv, c) / totalVar)
          in
            {
              components = vhK,
              explainedVariance = Tensor.fromRealVector ([kCur], evRv),
              explainedVarianceRatio = Tensor.fromRealVector ([kCur], evrRv),
              singularValues = sK,
              mean = Tensor.fromRealVector ([p], batchMean),
              nComponents = kCur,
              kTarget = kTarget,
              nFeatures = p,
              nSamplesSeen = n2,
              totalSs = batchSs,
              whiten = #whiten cfg
            }
          end
      | SOME prev =>
          let
            val () =
              if #nFeatures prev <> p then
                MlError.fail (MlError.ShapeMismatch,
                  "expected " ^ Int.toString (#nFeatures prev) ^ " features, got " ^ Int.toString p)
              else ()
            val kT = #kTarget prev
            val kPrev = #nComponents prev
            val n1 = #nSamplesSeen prev
            val nTot = n1 + n2
            val prevMeanRv = Tensor.toRealVector (#mean prev)
            val prevSRv = Tensor.toRealVector (#singularValues prev)
            val prevCompRv = Tensor.toRealVector (#components prev)
            val rN1 = Real.fromInt n1
            val rN2 = Real.fromInt n2
            val rNTot = Real.fromInt nTot
            val newMeanRv = RealVector.tabulate (p, fn j =>
              (rN1 * RealVector.sub (prevMeanRv, j) + rN2 * RealVector.sub (batchMean, j)) / rNTot)
            val corrScale = Math.sqrt ((rN1 * rN2) / rNTot)
            val meanDiffSqRef = ref 0.0
            val mRows = kPrev + n2 + 1
            val mArr = RealArray.array (mRows * p, 0.0)
            val () =
              let
                fun copyPrev c =
                  if c >= kPrev then ()
                  else
                    let
                      val sv = RealVector.sub (prevSRv, c)
                      val base = c * p
                      fun colLp j =
                        if j >= p then ()
                        else
                          (RealArray.update (mArr, base + j, sv * RealVector.sub (prevCompRv, base + j));
                           colLp (j + 1))
                    in
                      colLp 0;
                      copyPrev (c + 1)
                    end
                fun copyBatch i =
                  if i >= n2 then ()
                  else
                    let
                      val srcBase = i * p
                      val dstBase = (kPrev + i) * p
                      fun colLp j =
                        if j >= p then ()
                        else
                          (RealArray.update (mArr, dstBase + j, RealVector.sub (batchXcRv, srcBase + j));
                           colLp (j + 1))
                    in
                      colLp 0;
                      copyBatch (i + 1)
                    end
                fun copyCorr j =
                  if j >= p then ()
                  else
                    let
                      val d = RealVector.sub (batchMean, j) - RealVector.sub (prevMeanRv, j)
                    in
                      meanDiffSqRef := !meanDiffSqRef + d * d;
                      RealArray.update (mArr, (kPrev + n2) * p + j, corrScale * d);
                      copyCorr (j + 1)
                    end
              in
                copyPrev 0;
                copyBatch 0;
                copyCorr 0
              end
            val mTensor = Tensor.fromRealVector ([mRows, p], RealArray.vector mArr)
            val {s, vh, ...} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} mTensor
            val kNew = Int.min (kT, Int.min (mRows, p))
            val sK = sliceVecTop (s, kNew)
            val vhK = svdFlipRows (sliceRowsTop (vh, kNew))
            val sRv = Tensor.toRealVector sK
            val newTotalSs = #totalSs prev + batchSs + ((rN1 * rN2) / rNTot) * (!meanDiffSqRef)
            val denom = if nTot > 1 then Real.fromInt (nTot - 1) else 1.0
            val totalVar = if nTot > 1 then newTotalSs / denom else 0.0
            val evRv = RealVector.tabulate (kNew, fn c =>
              if nTot <= 1 then 0.0 else let val sv = RealVector.sub (sRv, c) in (sv * sv) / denom end)
            val evrRv = RealVector.tabulate (kNew, fn c =>
              if totalVar <= 0.0 then 0.0 else RealVector.sub (evRv, c) / totalVar)
          in
            {
              components = vhK,
              explainedVariance = Tensor.fromRealVector ([kNew], evRv),
              explainedVarianceRatio = Tensor.fromRealVector ([kNew], evrRv),
              singularValues = sK,
              mean = Tensor.fromRealVector ([p], newMeanRv),
              nComponents = kNew,
              kTarget = kT,
              nFeatures = p,
              nSamplesSeen = nTot,
              totalSs = newTotalSs,
              whiten = #whiten prev
            }
          end
    end

  fun fitIncrementalPca (cfg : ipca_config) (x : Tensor.f64) : ipca_model =
    let
      val (n, p) = checkDense2d x
      val maxComp = Int.min (n, p)
      val kTarget =
        case #nComponents cfg of
          NONE => maxComp
        | SOME c =>
            let val () = checkComponentLimit ("IncrementalPca nComponents", c)
            in
              if c > maxComp then
                MlError.fail (MlError.InvalidConfig,
                  "IncrementalPca nComponents (" ^ Int.toString c ^ ") exceeds min(nSamples, nFeatures)=" ^ Int.toString maxComp)
              else c
            end
      val bs =
        case #batchSize cfg of
          NONE => Int.max (5 * p, 100)
        | SOME b => (checkPosInt ("IncrementalPca batchSize", b); b)
      val cfgEff : ipca_config = {
        nComponents = SOME kTarget,
        batchSize = #batchSize cfg,
        whiten = #whiten cfg
      }
      val xCont = Tensor.contiguous x
      fun batchLoop (start, accOpt) =
        if start >= n then
          case accOpt of
            SOME m => m
          | NONE => MlError.fail (MlError.EmptyData, "IncrementalPca received empty input")
        else
          let
            val stop = Int.min (n, start + bs)
            val batch = Tensor.contiguous (Tensor.slice (xCont, [
              Tensor.Range {start = SOME start, stop = SOME stop, step = NONE}, Tensor.All
            ]))
            val next = partialFitIncrementalPca cfgEff accOpt batch
          in
            batchLoop (stop, SOME next)
          end
    in
      batchLoop (0, NONE)
    end

  fun ipcaAsPca (m : ipca_model) : pca_model = {
    components = #components m,
    explainedVariance = #explainedVariance m,
    explainedVarianceRatio = #explainedVarianceRatio m,
    singularValues = #singularValues m,
    mean = #mean m,
    nComponents = #nComponents m,
    nFeatures = #nFeatures m,
    whiten = #whiten m
  }

  fun transformIncrementalPca (m : ipca_model) (x : Tensor.f64) : Tensor.f64 =
    transformPca (ipcaAsPca m) x

  fun inverseTransformIncrementalPca (m : ipca_model) (z : Tensor.f64) : Tensor.f64 =
    inverseTransformPca (ipcaAsPca m) z

  fun ipcaInfo (m : ipca_model) = {
    components = #components m,
    explainedVariance = #explainedVariance m,
    explainedVarianceRatio = #explainedVarianceRatio m,
    singularValues = #singularValues m,
    mean = #mean m,
    nComponents = #nComponents m,
    nSamplesSeen = #nSamplesSeen m
  }

  (* ---- 3. Truncated SVD (Dense + Sparse CSR) ---- *)

  fun designShape (d : MlMatrix.design) : int * int =
    case d of
      MlMatrix.Dense x => MlMatrix.validateDense2d {allowNaN = false} x
    | MlMatrix.Sparse a => MlMatrix.validateSparse a

  fun designMatMul (d : MlMatrix.design, m : Tensor.f64) : Tensor.f64 =
    case d of
      MlMatrix.Dense x =>
        Blas.gemm {
          transA = Blas.NoTrans, transB = Blas.NoTrans,
          alpha = 1.0, a = Tensor.contiguous x, b = Tensor.contiguous m,
          beta = 0.0, c = NONE
        }
    | MlMatrix.Sparse a => SparseMat.matMulDense (a, m)

  fun designMatMulT (d : MlMatrix.design, m : Tensor.f64) : Tensor.f64 =
    case d of
      MlMatrix.Dense x =>
        Blas.gemm {
          transA = Blas.Trans, transB = Blas.NoTrans,
          alpha = 1.0, a = Tensor.contiguous x, b = Tensor.contiguous m,
          beta = 0.0, c = NONE
        }
    | MlMatrix.Sparse a => SparseMat.matMulDenseT (a, m)

  fun designTotalPopulationVar (d : MlMatrix.design, n : int, p : int) : real =
    let
      val invN = 1.0 / Real.fromInt n
    in
      case d of
        MlMatrix.Dense x =>
          let
            val rv = Tensor.toRealVector (Tensor.contiguous x)
            val means = colMeansRv (rv, n, p)
            fun rowLp (i, acc) =
              if i >= n then acc * invN
              else
                let
                  val base = i * p
                  fun colLp (j, a) =
                    if j >= p then a
                    else
                      let val diff = RealVector.sub (rv, base + j) - RealVector.sub (means, j)
                      in colLp (j + 1, a + diff * diff) end
                in
                  rowLp (i + 1, colLp (0, acc))
                end
          in
            rowLp (0, 0.0)
          end
      | MlMatrix.Sparse a0 =>
          let
            val a = SparseMat.toCsr a0
            val ci = SparseMat.colIdx a
            val vs = SparseMat.valuesReal a
            val nnz = SparseMat.nnz a
            val sums = RealArray.array (p, 0.0)
            val cnts = Array.array (p, 0)
            fun accLp idx =
              if idx >= nnz then ()
              else
                let val c = Vector.sub (ci, idx)
                in
                  RealArray.update (sums, c, RealArray.sub (sums, c) + RealVector.sub (vs, idx));
                  Array.update (cnts, c, Array.sub (cnts, c) + 1);
                  accLp (idx + 1)
                end
            val () = accLp 0
            val means = RealVector.tabulate (p, fn j => RealArray.sub (sums, j) * invN)
            val ssNz = RealArray.array (p, 0.0)
            fun sqLp idx =
              if idx >= nnz then ()
              else
                let
                  val c = Vector.sub (ci, idx)
                  val diff = RealVector.sub (vs, idx) - RealVector.sub (means, c)
                in
                  RealArray.update (ssNz, c, RealArray.sub (ssNz, c) + diff * diff);
                  sqLp (idx + 1)
                end
            val () = sqLp 0
            fun sumVar (j, acc) =
              if j >= p then acc * invN
              else
                let
                  val mu = RealVector.sub (means, j)
                  val nZero = Int.max (0, n - Array.sub (cnts, j))
                  val colSs = RealArray.sub (ssNz, j) + Real.fromInt nZero * mu * mu
                in
                  sumVar (j + 1, acc + colSs)
                end
          in
            sumVar (0, 0.0)
          end
    end

  fun fitTruncatedSvd (cfg : truncated_svd_config) (d : MlMatrix.design) : truncated_svd_model =
    let
      val (n, p) = designShape d
      val k = #nComponents cfg
      val () = checkComponentLimit ("TruncatedSvd nComponents", k)
      val () = checkNonNegInt ("TruncatedSvd nIter", #nIter cfg)
      val maxRank = Int.min (n, p)
      val () =
        if k > maxRank then
          MlError.fail (MlError.InvalidConfig,
            "TruncatedSvd nComponents (" ^ Int.toString k ^ ") exceeds min(nSamples, nFeatures)=" ^ Int.toString maxRank)
        else ()
      val {u, s, vh} =
        case d of
          MlMatrix.Dense x =>
            if Int.max (n, p) <= 200 orelse k >= maxRank then
              let
                val {u = uf, s = sf, vh = vhf} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} (Tensor.contiguous x)
                val (uFlip, vhFlip) = svdFlipBoth (sliceColsTop (uf, k), sliceRowsTop (vhf, k))
              in
                {u = uFlip, s = sliceVecTop (sf, k), vh = vhFlip}
              end
            else
              randomizedSvdOp {
                matMul = fn m => designMatMul (d, m),
                matMulT = fn m => designMatMulT (d, m),
                n = n, p = p, k = k, nIter = #nIter cfg, seed = #seed cfg
              }
        | MlMatrix.Sparse _ =>
            randomizedSvdOp {
              matMul = fn m => designMatMul (d, m),
              matMulT = fn m => designMatMulT (d, m),
              n = n, p = p, k = k, nIter = #nIter cfg, seed = #seed cfg
            }
      (* X_transformed = U * diag(S); compute explained_variance = var(X_transformed, ddof=0) *)
      val uRv = Tensor.toRealVector (Tensor.contiguous u)
      val sRv = Tensor.toRealVector (Tensor.contiguous s)
      val invN = 1.0 / Real.fromInt n
      val evRv = RealVector.tabulate (k, fn c =>
        let
          val sv = RealVector.sub (sRv, c)
          fun meanLp (i, sAcc) =
            if i >= n then sAcc * invN
            else meanLp (i + 1, sAcc + RealVector.sub (uRv, i * k + c))
          val mu = meanLp (0, 0.0)
          fun ssLp (i, ssAcc) =
            if i >= n then (ssAcc * invN) * sv * sv
            else
              let val diff = RealVector.sub (uRv, i * k + c) - mu
              in ssLp (i + 1, ssAcc + diff * diff) end
        in
          ssLp (0, 0.0)
        end)
      val fullVar = designTotalPopulationVar (d, n, p)
      val evrRv = RealVector.tabulate (k, fn c =>
        if fullVar <= 0.0 then 0.0 else RealVector.sub (evRv, c) / fullVar)
    in
      {
        components = vh,
        explainedVariance = Tensor.fromRealVector ([k], evRv),
        explainedVarianceRatio = Tensor.fromRealVector ([k], evrRv),
        singularValues = s,
        nComponents = k,
        nFeatures = p
      }
    end

  fun transformTruncatedSvd (m : truncated_svd_model) (d : MlMatrix.design) : Tensor.f64 =
    let
      val (_, p) = designShape d
      val () =
        if p <> #nFeatures m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nFeatures m) ^ " features, got " ^ Int.toString p)
        else ()
      val compT = Tensor.contiguous (Tensor.transpose (#components m))
    in
      designMatMul (d, compT)
    end

  fun inverseTransformTruncatedSvd (m : truncated_svd_model) (z : Tensor.f64) : Tensor.f64 =
    let
      val (_, kIn) = checkDense2d z
      val () =
        if kIn <> #nComponents m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nComponents m) ^ " components, got " ^ Int.toString kIn)
        else ()
    in
      Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans,
        alpha = 1.0, a = Tensor.contiguous z, b = #components m,
        beta = 0.0, c = NONE
      }
    end

  fun truncatedSvdInfo (m : truncated_svd_model) = {
    components = #components m,
    explainedVariance = #explainedVariance m,
    explainedVarianceRatio = #explainedVarianceRatio m,
    singularValues = #singularValues m,
    nComponents = #nComponents m
  }

  fun fromTruncatedSvdSpec {components, explainedVariance, explainedVarianceRatio, singularValues} : truncated_svd_model =
    let
      val (k, p) = checkDense2d components
      val () = checkComponentLimit ("TruncatedSvd nComponents", k)
      val _ = checkNonNegVec1d ("TruncatedSvd explainedVariance", k, explainedVariance)
      val _ = checkNonNegVec1d ("TruncatedSvd explainedVarianceRatio", k, explainedVarianceRatio)
      val _ = checkNonNegVec1d ("TruncatedSvd singularValues", k, singularValues)
    in
      {
        components = Tensor.contiguous components,
        explainedVariance = Tensor.contiguous explainedVariance,
        explainedVarianceRatio = Tensor.contiguous explainedVarianceRatio,
        singularValues = Tensor.contiguous singularValues,
        nComponents = k,
        nFeatures = p
      }
    end

  (* ---- 4. Kernel PCA ---- *)

  fun evalKpcaKernel (kernel : kpca_kernel, gammaEff : real, x : Tensor.f64, y : Tensor.f64) : Tensor.f64 =
    let
      val xc = Tensor.contiguous x
      val yc = Tensor.contiguous y
    in
      case kernel of
        KpcaLinear =>
          Blas.gemm {
            transA = Blas.NoTrans, transB = Blas.Trans,
            alpha = 1.0, a = xc, b = yc, beta = 0.0, c = NONE
          }
      | KpcaRbf _ =>
          let
            val d2 = Tensor.cdist Tensor.DistSqEuclidean (xc, yc)
            val d2Rv = Tensor.toRealVector (Tensor.contiguous d2)
            val out = RealVector.map (fn v => Math.exp (~gammaEff * v)) d2Rv
          in
            Tensor.fromRealVector (Tensor.shape d2, out)
          end
      | KpcaPoly {degree, coef0, ...} =>
          let
            val g = Blas.gemm {
              transA = Blas.NoTrans, transB = Blas.Trans,
              alpha = gammaEff, a = xc, b = yc, beta = 0.0, c = NONE
            }
            val gRv = Tensor.toRealVector (Tensor.contiguous g)
            val out = RealVector.map (fn v => intPow (v + coef0, degree)) gRv
          in
            Tensor.fromRealVector (Tensor.shape g, out)
          end
      | KpcaSigmoid {coef0, ...} =>
          let
            val g = Blas.gemm {
              transA = Blas.NoTrans, transB = Blas.Trans,
              alpha = gammaEff, a = xc, b = yc, beta = 0.0, c = NONE
            }
            val gRv = Tensor.toRealVector (Tensor.contiguous g)
            val out = RealVector.map (fn v => Math.tanh (v + coef0)) gRv
          in
            Tensor.fromRealVector (Tensor.shape g, out)
          end
      | KpcaCosine =>
          let
            val dCos = Tensor.cdist Tensor.DistCosine (xc, yc)
            val dRv = Tensor.toRealVector (Tensor.contiguous dCos)
            val out = RealVector.map (fn d => 1.0 - d) dRv
          in
            Tensor.fromRealVector (Tensor.shape dCos, out)
          end
    end

  fun fitKernelPca (cfg : kpca_config) (x : Tensor.f64) : kpca_model =
    let
      val (n, p) = checkDense2d x
      val () = checkQuadraticLimit ("KernelPca", n, 16)
      val gammaEff =
        case #kernel cfg of
          KpcaLinear => 1.0 / Real.fromInt p
        | KpcaCosine => 1.0 / Real.fromInt p
        | KpcaRbf NONE => 1.0 / Real.fromInt p
        | KpcaRbf (SOME g) => (checkPosReal ("KernelPca gamma", g); g)
        | KpcaPoly {degree, gamma, coef0} =>
            (checkPosInt ("KernelPca degree", degree);
             checkFiniteReal ("KernelPca coef0", coef0);
             case gamma of
               NONE => 1.0 / Real.fromInt p
             | SOME g => (checkPosReal ("KernelPca gamma", g); g))
        | KpcaSigmoid {gamma, coef0} =>
            (checkFiniteReal ("KernelPca coef0", coef0);
             case gamma of
               NONE => 1.0 / Real.fromInt p
             | SOME g => (checkPosReal ("KernelPca gamma", g); g))
      val () = checkPosReal ("KernelPca alpha", #alpha cfg)
      val xCont = Tensor.contiguous x
      val kMat = evalKpcaKernel (#kernel cfg, gammaEff, xCont, xCont)
      val kRv = Tensor.toRealVector (Tensor.contiguous kMat)
      val colMeans = colMeansRv (kRv, n, n)
      val grandMean =
        let
          fun acc (j, s) = if j >= n then s / Real.fromInt n else acc (j + 1, s + RealVector.sub (colMeans, j))
        in acc (0, 0.0) end
      val kcArr = RealArray.array (n * n, 0.0)
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else
              let
                val base = i * n
                val rowMean = RealVector.sub (colMeans, i)
                fun jLp j =
                  if j >= n then ()
                  else
                    (RealArray.update (kcArr, base + j,
                       RealVector.sub (kRv, base + j) - rowMean - RealVector.sub (colMeans, j) + grandMean);
                     jLp (j + 1))
              in
                jLp 0;
                iLp (i + 1)
              end
        in iLp 0 end
      val kcSym = symmetrizeSquare (kcArr, n)
      val {values = eigVals, vectors = eigVecs} = symEighDesc kcSym
      val evRv = Tensor.toRealVector eigVals
      val vecRv = Tensor.toRealVector eigVecs
      val nPos =
        let
          fun cnt (c, acc) =
            if c >= n then acc
            else if RealVector.sub (evRv, c) > 1.0e~12 then cnt (c + 1, acc + 1)
            else acc
        in Int.max (1, cnt (0, 0)) end
      val k =
        case #nComponents cfg of
          NONE => nPos
        | SOME c =>
            let val () = checkComponentLimit ("KernelPca nComponents", c)
            in
              if c > n then
                MlError.fail (MlError.InvalidConfig,
                  "KernelPca nComponents (" ^ Int.toString c ^ ") exceeds nSamples=" ^ Int.toString n)
              else c
            end
      val selVals = RealVector.tabulate (k, fn c => Real.max (0.0, RealVector.sub (evRv, c)))
      val colSigns = RealVector.tabulate (k, fn c =>
        let
          fun findMax (i, bestI, bestAbs) =
            if i >= n then bestI
            else
              let val a = Real.abs (RealVector.sub (vecRv, i * n + c))
              in if a > bestAbs then findMax (i + 1, i, a) else findMax (i + 1, bestI, bestAbs) end
          val bi = findMax (0, 0, ~1.0)
        in
          if n > 0 andalso RealVector.sub (vecRv, bi * n + c) < 0.0 then ~1.0 else 1.0
        end)
      val alphasArr = RealArray.array (n * k, 0.0)
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else
              let
                val srcBase = i * n
                val dstBase = i * k
                fun cLp c =
                  if c >= k then ()
                  else
                    let
                      val lam = RealVector.sub (selVals, c)
                      val scale = if lam > 1.0e~12 then RealVector.sub (colSigns, c) / Math.sqrt lam else 0.0
                    in
                      RealArray.update (alphasArr, dstBase + c, RealVector.sub (vecRv, srcBase + c) * scale);
                      cLp (c + 1)
                    end
              in
                cLp 0;
                iLp (i + 1)
              end
        in iLp 0 end
      val alphasT = Tensor.fromRealVector ([n, k], RealArray.vector alphasArr)
      val eigValsT = Tensor.fromRealVector ([k], selVals)
      val inverseInfo =
        if not (#fitInverseTransform cfg) then NONE
        else
          let
            (* Z_train = K_c @ alphas, actually K_c @ V * sqrt(lambda) = V * lambda -> alphas * lambda *)
            val zArr = RealArray.array (n * k, 0.0)
            val () =
              let
                fun iLp i =
                  if i >= n then ()
                  else
                    let
                      val base = i * k
                      fun cLp c =
                        if c >= k then ()
                        else
                          (RealArray.update (zArr, base + c,
                             RealArray.sub (alphasArr, base + c) * RealVector.sub (selVals, c));
                           cLp (c + 1))
                    in
                      cLp 0;
                      iLp (i + 1)
                    end
              in iLp 0 end
            val zTrain = Tensor.fromRealVector ([n, k], RealArray.vector zArr)
            val kz = evalKpcaKernel (#kernel cfg, gammaEff, zTrain, zTrain)
            val kzRv = Tensor.toRealVector (Tensor.contiguous kz)
            val alphaReg = #alpha cfg
            val sysArr = RealArray.tabulate (n * n, fn idx =>
              let val r = idx div n val c = idx mod n
              in if r = c then RealVector.sub (kzRv, idx) + alphaReg else RealVector.sub (kzRv, idx) end)
            val sysMat = Tensor.fromRealVector ([n, n], RealArray.vector sysArr)
            val dualCoef =
              (Lapack.solve (sysMat, xCont))
              handle _ => #solution (Lapack.lstsq {rcond = NONE} (sysMat, xCont))
          in
            SOME {zTrain = zTrain, dualCoef = Tensor.contiguous dualCoef}
          end
    in
      {
        xTrain = xCont,
        kernel = #kernel cfg,
        gammaEff = gammaEff,
        eigenvalues = eigValsT,
        alphas = alphasT,
        colMeansTrain = colMeans,
        grandMeanTrain = grandMean,
        nComponents = k,
        nFeatures = p,
        inverseInfo = inverseInfo
      }
    end

  fun transformKernelPca (m : kpca_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (mRows, _) = checkFeatureMatch (#nFeatures m, x)
      val nTrain = Tensor.dim (#xTrain m, 0)
      val kNew = evalKpcaKernel (#kernel m, #gammaEff m, Tensor.contiguous x, #xTrain m)
      val kNewRv = Tensor.toRealVector (Tensor.contiguous kNew)
      val colMeans = #colMeansTrain m
      val grandMean = #grandMeanTrain m
      val invN = 1.0 / Real.fromInt nTrain
      val kcArr = RealArray.array (mRows * nTrain, 0.0)
      val () =
        let
          fun iLp i =
            if i >= mRows then ()
            else
              let
                val base = i * nTrain
                fun rowSum (j, acc) =
                  if j >= nTrain then acc * invN
                  else rowSum (j + 1, acc + RealVector.sub (kNewRv, base + j))
                val rMean = rowSum (0, 0.0)
                fun jLp j =
                  if j >= nTrain then ()
                  else
                    (RealArray.update (kcArr, base + j,
                       RealVector.sub (kNewRv, base + j) - rMean - RealVector.sub (colMeans, j) + grandMean);
                     jLp (j + 1))
              in
                jLp 0;
                iLp (i + 1)
              end
        in iLp 0 end
      val kcMat = Tensor.fromRealVector ([mRows, nTrain], RealArray.vector kcArr)
    in
      Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans,
        alpha = 1.0, a = kcMat, b = #alphas m, beta = 0.0, c = NONE
      }
    end

  fun inverseTransformKernelPca (m : kpca_model) (z : Tensor.f64) : Tensor.f64 =
    case #inverseInfo m of
      NONE =>
        MlError.fail (MlError.UnsupportedOperation,
          "KernelPca inverse transform requires fitInverseTransform = true")
    | SOME {zTrain, dualCoef} =>
        let
          val (_, kIn) = checkDense2d z
          val () =
            if kIn <> #nComponents m then
              MlError.fail (MlError.ShapeMismatch,
                "expected " ^ Int.toString (#nComponents m) ^ " components, got " ^ Int.toString kIn)
            else ()
          val kz = evalKpcaKernel (#kernel m, #gammaEff m, Tensor.contiguous z, zTrain)
        in
          Blas.gemm {
            transA = Blas.NoTrans, transB = Blas.NoTrans,
            alpha = 1.0, a = kz, b = dualCoef, beta = 0.0, c = NONE
          }
        end

  fun kernelPcaInfo (m : kpca_model) = {
    eigenvalues = #eigenvalues m,
    alphas = #alphas m,
    nComponents = #nComponents m
  }

  (* ---- 5. Nonnegative Matrix Factorization (NMF) ---- *)

  fun checkNonNegMatrix (name : string, x : Tensor.f64) : int * int * RealVector.vector =
    let
      val (n, p) = checkDense2d x
      val rv = Tensor.toRealVector (Tensor.contiguous x)
      val len = n * p
      fun lp i =
        if i >= len then ()
        else if RealVector.sub (rv, i) < 0.0 then
          MlError.fail (MlError.InvalidInput, name ^ " requires nonnegative entries")
        else lp (i + 1)
      val () = lp 0
    in
      (n, p, rv)
    end

  fun initNmfMatrices (x : Tensor.f64, xRv : RealVector.vector, n : int, p : int, k : int, init : nmf_init, seed : Word64.word)
                      : Tensor.f64 * Tensor.f64 =
    let
      val gen0 = Random.fromSeed seed
      val avg =
        let
          val len = n * p
          fun lp (i, acc) = if i >= len then acc / Real.fromInt len else lp (i + 1, acc + RealVector.sub (xRv, i))
        in lp (0, 0.0) end
      val scale = Math.sqrt (Real.max (1.0e~12, avg) / Real.fromInt k)
    in
      case init of
        RandomNmf =>
          let
            val (w0, gen1) = Tensor.randNormal {mean = 0.0, std = 1.0} [n, k] gen0
            val (h0, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [k, p] gen1
            val wRv = RealVector.map (fn v => scale * Real.abs v) (Tensor.toRealVector w0)
            val hRv = RealVector.map (fn v => scale * Real.abs v) (Tensor.toRealVector h0)
          in
            (Tensor.fromRealVector ([n, k], wRv), Tensor.fromRealVector ([k, p], hRv))
          end
      | _ =>
          let
            val r = Int.min (k, Int.min (n, p))
            val {u, s, vh} =
              if Int.max (n, p) <= 250 orelse r >= Int.min (n, p) then
                let
                  val {u = uf, s = sf, vh = vhf} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} x
                in {u = sliceColsTop (uf, r), s = sliceVecTop (sf, r), vh = sliceRowsTop (vhf, r)} end
              else
                randomizedSvdOp {
                  matMul = fn m => Blas.gemm {
                    transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0,
                    a = x, b = m, beta = 0.0, c = NONE
                  },
                  matMulT = fn m => Blas.gemm {
                    transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0,
                    a = x, b = m, beta = 0.0, c = NONE
                  },
                  n = n, p = p, k = r, nIter = 2, seed = seed
                }
            val uRv = Tensor.toRealVector (Tensor.contiguous u)
            val sRv = Tensor.toRealVector (Tensor.contiguous s)
            val vhRv = Tensor.toRealVector (Tensor.contiguous vh)
            val wArr = RealArray.array (n * k, 0.0)
            val hArr = RealArray.array (k * p, 0.0)
            (* Component 0 *)
            val () =
              if r > 0 then
                let
                  val sq0 = Math.sqrt (Real.max (0.0, RealVector.sub (sRv, 0)))
                  fun fillW i =
                    if i >= n then ()
                    else (RealArray.update (wArr, i * k, sq0 * Real.abs (RealVector.sub (uRv, i * r))); fillW (i + 1))
                  fun fillH j =
                    if j >= p then ()
                    else (RealArray.update (hArr, j, sq0 * Real.abs (RealVector.sub (vhRv, j))); fillH (j + 1))
                in
                  fillW 0;
                  fillH 0
                end
              else ()
            (* Components 1 .. r - 1 *)
            fun compLp c =
              if c >= r then ()
              else
                let
                  val sc = Real.max (0.0, RealVector.sub (sRv, c))
                  fun uStats (i, np2, nm2) =
                    if i >= n then (Math.sqrt np2, Math.sqrt nm2)
                    else
                      let val v = RealVector.sub (uRv, i * r + c)
                      in
                        if v >= 0.0 then uStats (i + 1, np2 + v * v, nm2)
                        else uStats (i + 1, np2, nm2 + v * v)
                      end
                  fun vStats (j, np2, nm2) =
                    if j >= p then (Math.sqrt np2, Math.sqrt nm2)
                    else
                      let val v = RealVector.sub (vhRv, c * p + j)
                      in
                        if v >= 0.0 then vStats (j + 1, np2 + v * v, nm2)
                        else vStats (j + 1, np2, nm2 + v * v)
                      end
                  val (unp, unm) = uStats (0, 0.0, 0.0)
                  val (vnp, vnm) = vStats (0, 0.0, 0.0)
                  val mp = unp * vnp
                  val mn = unm * vnm
                in
                  if mp > mn andalso mp > 1.0e~12 then
                    let
                      val sigmaVal = Math.sqrt (sc * mp)
                      val uScale = sigmaVal / unp
                      val vScale = sigmaVal / vnp
                      fun fw i =
                        if i >= n then ()
                        else
                          let val v = RealVector.sub (uRv, i * r + c)
                          in RealArray.update (wArr, i * k + c, if v > 0.0 then v * uScale else 0.0); fw (i + 1) end
                      fun fh j =
                        if j >= p then ()
                        else
                          let val v = RealVector.sub (vhRv, c * p + j)
                          in RealArray.update (hArr, c * p + j, if v > 0.0 then v * vScale else 0.0); fh (j + 1) end
                    in
                      fw 0; fh 0
                    end
                  else if mn > 1.0e~12 then
                    let
                      val fac = Math.sqrt (sc * mn)
                      val uScale = fac / unm
                      val vScale = fac / vnm
                      fun fw i =
                        if i >= n then ()
                        else
                          let val v = RealVector.sub (uRv, i * r + c)
                          in RealArray.update (wArr, i * k + c, if v < 0.0 then ~v * uScale else 0.0); fw (i + 1) end
                      fun fh j =
                        if j >= p then ()
                        else
                          let val v = RealVector.sub (vhRv, c * p + j)
                          in RealArray.update (hArr, c * p + j, if v < 0.0 then ~v * vScale else 0.0); fh (j + 1) end
                    in
                      fw 0; fh 0
                    end
                  else ();
                  compLp (c + 1)
                end
            val () = compLp 1
            (* Fill extra components if k > r or zero entries for Nndsvda/Nndsvdar *)
            val genRef = ref gen0
            fun nextUniform () =
              let val (uVal, g') = Random.real (!genRef)
              in genRef := g'; uVal end
            val () =
              case init of
                Nndsvd => ()
              | Nndsvda =>
                  let
                    fun fillArr (arr, len) =
                      let fun lp idx = if idx >= len then () else (if Real.== (RealArray.sub (arr, idx), 0.0) then RealArray.update (arr, idx, avg) else (); lp (idx + 1))
                      in lp 0 end
                  in fillArr (wArr, n * k); fillArr (hArr, k * p) end
              | Nndsvdar =>
                  let
                    val epsAvg = Real.max (1.0e~12, avg) / 100.0
                    fun fillArr (arr, len) =
                      let fun lp idx = if idx >= len then () else (if Real.== (RealArray.sub (arr, idx), 0.0) then RealArray.update (arr, idx, epsAvg * nextUniform ()) else (); lp (idx + 1))
                      in lp 0 end
                  in fillArr (wArr, n * k); fillArr (hArr, k * p) end
              | RandomNmf => ()
          in
            (Tensor.fromRealVector ([n, k], RealArray.vector wArr),
             Tensor.fromRealVector ([k, p], RealArray.vector hArr))
          end
    end

  fun nmfError (betaLoss : nmf_loss, xRv : RealVector.vector, w : Tensor.f64, h : Tensor.f64, n : int, p : int) : real =
    let
      val wh = Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans,
        alpha = 1.0, a = w, b = h, beta = 0.0, c = NONE
      }
      val whRv = Tensor.toRealVector (Tensor.contiguous wh)
      val len = n * p
    in
      case betaLoss of
        FrobeniusLoss =>
          let
            fun lp (i, acc) =
              if i >= len then Math.sqrt acc
              else
                let val d = RealVector.sub (xRv, i) - RealVector.sub (whRv, i)
                in lp (i + 1, acc + d * d) end
          in lp (0, 0.0) end
      | KlDivergence =>
          let
            val eps = 1.0e~12
            fun lp (i, acc) =
              if i >= len then Math.sqrt (Real.max (0.0, 2.0 * acc))
              else
                let
                  val xv = RealVector.sub (xRv, i)
                  val yv = Real.max (eps, RealVector.sub (whRv, i))
                  val term =
                    if xv <= eps then yv
                    else xv * Math.ln (xv / yv) - xv + yv
                in
                  lp (i + 1, acc + term)
                end
          in lp (0, 0.0) end
    end

  (* Update W (and optionally H when updateH = true) via MU or HALS CD *)
  fun solveNmfLoop {
      x : Tensor.f64,
      xRv : RealVector.vector,
      wInit : Tensor.f64,
      hInit : Tensor.f64,
      n : int,
      p : int,
      k : int,
      solver : nmf_solver,
      betaLoss : nmf_loss,
      tol : real,
      maxIter : int,
      alphaW : real,
      alphaH : real,
      l1Ratio : real,
      updateH : bool
    } : Tensor.f64 * Tensor.f64 * real * int =
    let
      val l1W = alphaW * l1Ratio
      val l2W = alphaW * (1.0 - l1Ratio)
      val l1H = alphaH * l1Ratio
      val l2H = alphaH * (1.0 - l1Ratio)
      val eps = 1.0e~12

      fun muStep (w : Tensor.f64, h : Tensor.f64) : Tensor.f64 * Tensor.f64 =
        case betaLoss of
          FrobeniusLoss =>
            let
              val hNext =
                if not updateH then h
                else
                  let
                    val wtX = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = w, b = x, beta = 0.0, c = NONE}
                    val wtW = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = w, b = w, beta = 0.0, c = NONE}
                    val wtWH = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = wtW, b = h, beta = 0.0, c = NONE}
                    val hRv = Tensor.toRealVector (Tensor.contiguous h)
                    val numRv = Tensor.toRealVector (Tensor.contiguous wtX)
                    val denRv = Tensor.toRealVector (Tensor.contiguous wtWH)
                    val out = RealVector.tabulate (k * p, fn idx =>
                      let
                        val hv = RealVector.sub (hRv, idx)
                        val num = RealVector.sub (numRv, idx)
                        val den = RealVector.sub (denRv, idx) + l1H + l2H * hv + eps
                      in Real.max (0.0, hv * (num / den)) end)
                  in Tensor.fromRealVector ([k, p], out) end
              val xHt = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = x, b = hNext, beta = 0.0, c = NONE}
              val hHt = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = hNext, b = hNext, beta = 0.0, c = NONE}
              val wHHt = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = w, b = hHt, beta = 0.0, c = NONE}
              val wRv = Tensor.toRealVector (Tensor.contiguous w)
              val numRv = Tensor.toRealVector (Tensor.contiguous xHt)
              val denRv = Tensor.toRealVector (Tensor.contiguous wHHt)
              val wNext = RealVector.tabulate (n * k, fn idx =>
                let
                  val wv = RealVector.sub (wRv, idx)
                  val num = RealVector.sub (numRv, idx)
                  val den = RealVector.sub (denRv, idx) + l1W + l2W * wv + eps
                in Real.max (0.0, wv * (num / den)) end)
            in
              (Tensor.fromRealVector ([n, k], wNext), hNext)
            end
        | KlDivergence =>
            let
              val hNext =
                if not updateH then h
                else
                  let
                    val wh = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = w, b = h, beta = 0.0, c = NONE}
                    val whRv = Tensor.toRealVector (Tensor.contiguous wh)
                    val ratioRv = RealVector.tabulate (n * p, fn idx =>
                      RealVector.sub (xRv, idx) / Real.max (eps, RealVector.sub (whRv, idx)))
                    val ratioT = Tensor.fromRealVector ([n, p], ratioRv)
                    val wtR = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = w, b = ratioT, beta = 0.0, c = NONE}
                    val wRv = Tensor.toRealVector (Tensor.contiguous w)
                    val wColSum = RealVector.tabulate (k, fn c =>
                      let fun s (i, acc) = if i >= n then acc else s (i + 1, acc + RealVector.sub (wRv, i * k + c))
                      in s (0, 0.0) end)
                    val hRv = Tensor.toRealVector (Tensor.contiguous h)
                    val numRv = Tensor.toRealVector (Tensor.contiguous wtR)
                    val out = RealVector.tabulate (k * p, fn idx =>
                      let
                        val c = idx div p
                        val hv = RealVector.sub (hRv, idx)
                        val den = RealVector.sub (wColSum, c) + l1H + l2H * hv + eps
                      in Real.max (0.0, hv * (RealVector.sub (numRv, idx) / den)) end)
                  in Tensor.fromRealVector ([k, p], out) end
              val wh = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = w, b = hNext, beta = 0.0, c = NONE}
              val whRv = Tensor.toRealVector (Tensor.contiguous wh)
              val ratioRv = RealVector.tabulate (n * p, fn idx =>
                RealVector.sub (xRv, idx) / Real.max (eps, RealVector.sub (whRv, idx)))
              val ratioT = Tensor.fromRealVector ([n, p], ratioRv)
              val rHt = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = ratioT, b = hNext, beta = 0.0, c = NONE}
              val hRv = Tensor.toRealVector (Tensor.contiguous hNext)
              val hRowSum = RealVector.tabulate (k, fn c =>
                let fun s (j, acc) = if j >= p then acc else s (j + 1, acc + RealVector.sub (hRv, c * p + j))
                in s (0, 0.0) end)
              val wRv = Tensor.toRealVector (Tensor.contiguous w)
              val numRv = Tensor.toRealVector (Tensor.contiguous rHt)
              val wNext = RealVector.tabulate (n * k, fn idx =>
                let
                  val c = idx mod k
                  val wv = RealVector.sub (wRv, idx)
                  val den = RealVector.sub (hRowSum, c) + l1W + l2W * wv + eps
                in Real.max (0.0, wv * (RealVector.sub (numRv, idx) / den)) end)
            in
              (Tensor.fromRealVector ([n, k], wNext), hNext)
            end

      fun halsStep (w : Tensor.f64, h : Tensor.f64) : Tensor.f64 * Tensor.f64 =
        let
          (* Update W columns via HALS *)
          val hHt = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = h, b = h, beta = 0.0, c = NONE}
          val xHt = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = x, b = h, beta = 0.0, c = NONE}
          val hHtRv = Tensor.toRealVector (Tensor.contiguous hHt)
          val xHtRv = Tensor.toRealVector (Tensor.contiguous xHt)
          val wRv = Tensor.toRealVector (Tensor.contiguous w)
          val wArr = RealArray.tabulate (n * k, fn idx => RealVector.sub (wRv, idx))
          val () =
            let
              fun compLp r =
                if r >= k then ()
                else
                  let
                    val denom = RealVector.sub (hHtRv, r * k + r) + l2W
                  in
                    if denom > eps then
                      let
                        fun rowLp i =
                          if i >= n then ()
                          else
                            let
                              val base = i * k
                              fun dotOther (s, acc) =
                                if s >= k then acc
                                else if s = r then dotOther (s + 1, acc)
                                else dotOther (s + 1, acc + RealArray.sub (wArr, base + s) * RealVector.sub (hHtRv, s * k + r))
                              val grad = RealVector.sub (xHtRv, base + r) - dotOther (0, 0.0) - l1W
                              val upd = Real.max (0.0, grad / denom)
                            in
                              RealArray.update (wArr, base + r, upd);
                              rowLp (i + 1)
                            end
                      in rowLp 0 end
                    else ();
                    compLp (r + 1)
                  end
            in compLp 0 end
          val wNext = Tensor.fromRealVector ([n, k], RealArray.vector wArr)
          val hNext =
            if not updateH then h
            else
              let
                val wtW = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = wNext, b = wNext, beta = 0.0, c = NONE}
                val wtX = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = wNext, b = x, beta = 0.0, c = NONE}
                val wtWRv = Tensor.toRealVector (Tensor.contiguous wtW)
                val wtXRv = Tensor.toRealVector (Tensor.contiguous wtX)
                val hRv = Tensor.toRealVector (Tensor.contiguous h)
                val hArr = RealArray.tabulate (k * p, fn idx => RealVector.sub (hRv, idx))
                fun compLp r =
                  if r >= k then ()
                  else
                    let
                      val denom = RealVector.sub (wtWRv, r * k + r) + l2H
                    in
                      if denom > eps then
                        let
                          fun colLp j =
                            if j >= p then ()
                            else
                              let
                                fun dotOther (s, acc) =
                                  if s >= k then acc
                                  else if s = r then dotOther (s + 1, acc)
                                  else dotOther (s + 1, acc + RealVector.sub (wtWRv, r * k + s) * RealArray.sub (hArr, s * p + j))
                                val grad = RealVector.sub (wtXRv, r * p + j) - dotOther (0, 0.0) - l1H
                                val upd = Real.max (0.0, grad / denom)
                              in
                                RealArray.update (hArr, r * p + j, upd);
                                colLp (j + 1)
                              end
                        in colLp 0 end
                      else ();
                      compLp (r + 1)
                    end
                val () = compLp 0
              in
                Tensor.fromRealVector ([k, p], RealArray.vector hArr)
              end
        in
          (wNext, hNext)
        end

      val err0 = nmfError (betaLoss, xRv, wInit, hInit, n, p)
      fun iterLoop (it, w, h, prevErr) =
        if it >= maxIter then (w, h, prevErr, it)
        else
          let
            val (wNext, hNext) =
              case solver of
                NmfMu => muStep (w, h)
              | NmfCd => halsStep (w, h)
            val err =
              if (it + 1) mod 5 = 0 orelse it + 1 = maxIter then
                nmfError (betaLoss, xRv, wNext, hNext, n, p)
              else prevErr
            val relDiff = Real.abs (prevErr - err) / Real.max (1.0, err0)
          in
            if (it + 1) mod 5 = 0 andalso relDiff <= tol then
              (wNext, hNext, err, it + 1)
            else
              iterLoop (it + 1, wNext, hNext, err)
          end
    in
      iterLoop (0, wInit, hInit, err0)
    end

  fun fitNmf (cfg : nmf_config) (x : Tensor.f64) : nmf_model =
    let
      val (n, p, xRv) = checkNonNegMatrix ("Nmf x", x)
      val k = #nComponents cfg
      val () = checkComponentLimit ("Nmf nComponents", k)
      val () = checkIterLimit ("Nmf maxIter", #maxIter cfg)
      val () = checkNonNegReal ("Nmf tol", #tol cfg)
      val () = checkNonNegReal ("Nmf alphaW", #alphaW cfg)
      val () = checkNonNegReal ("Nmf alphaH", #alphaH cfg)
      val () = checkNonNegReal ("Nmf l1Ratio", #l1Ratio cfg)
      val () =
        if #l1Ratio cfg > 1.0 then
          MlError.fail (MlError.InvalidConfig, "Nmf l1Ratio must be in [0, 1]")
        else ()
      val () =
        case (#betaLoss cfg, #solver cfg) of
          (KlDivergence, NmfCd) =>
            MlError.fail (MlError.InvalidConfig, "NmfCd only supports FrobeniusLoss; use NmfMu for KlDivergence")
        | _ => ()
      val xCont = Tensor.contiguous x
      val (w0, h0) = initNmfMatrices (xCont, xRv, n, p, k, #init cfg, #seed cfg)
      val (_, hFinal, errFinal, nIt) = solveNmfLoop {
        x = xCont, xRv = xRv, wInit = w0, hInit = h0,
        n = n, p = p, k = k,
        solver = #solver cfg, betaLoss = #betaLoss cfg,
        tol = #tol cfg, maxIter = #maxIter cfg,
        alphaW = #alphaW cfg, alphaH = #alphaH cfg, l1Ratio = #l1Ratio cfg,
        updateH = true
      }
    in
      {
        components = hFinal,
        reconstructionErr = errFinal,
        nIter = nIt,
        nComponents = k,
        nFeatures = p,
        solver = #solver cfg,
        betaLoss = #betaLoss cfg,
        tol = #tol cfg,
        maxIter = #maxIter cfg,
        alphaW = #alphaW cfg,
        alphaH = #alphaH cfg,
        l1Ratio = #l1Ratio cfg
      }
    end

  fun transformNmf (m : nmf_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p, xRv) = checkNonNegMatrix ("Nmf transform x", x)
      val () =
        if p <> #nFeatures m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nFeatures m) ^ " features, got " ^ Int.toString p)
        else ()
      val k = #nComponents m
      val avg =
        let
          val len = n * p
          fun lp (i, acc) = if i >= len then acc / Real.fromInt len else lp (i + 1, acc + RealVector.sub (xRv, i))
        in Real.max (1.0e~6, lp (0, 0.0) / Real.fromInt k) end
      val w0 = Tensor.full TensorDtype.f64 ([n, k], avg)
      val (wFinal, _, _, _) = solveNmfLoop {
        x = Tensor.contiguous x, xRv = xRv, wInit = w0, hInit = #components m,
        n = n, p = p, k = k,
        solver = #solver m, betaLoss = #betaLoss m,
        tol = #tol m, maxIter = #maxIter m,
        alphaW = #alphaW m, alphaH = #alphaH m, l1Ratio = #l1Ratio m,
        updateH = false
      }
    in
      wFinal
    end

  fun inverseTransformNmf (m : nmf_model) (w : Tensor.f64) : Tensor.f64 =
    let
      val (_, kIn) = checkDense2d w
      val () =
        if kIn <> #nComponents m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nComponents m) ^ " components, got " ^ Int.toString kIn)
        else ()
    in
      Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans,
        alpha = 1.0, a = Tensor.contiguous w, b = #components m,
        beta = 0.0, c = NONE
      }
    end

  fun nmfComponents (m : nmf_model) : Tensor.f64 = #components m

  fun nmfInfo (m : nmf_model) = {
    components = #components m,
    reconstructionErr = #reconstructionErr m,
    nIter = #nIter m,
    nComponents = #nComponents m
  }

  fun fromNmfSpec {components, betaLoss, solver} : nmf_model =
    let
      val (k, p, _) = checkNonNegMatrix ("Nmf components", components)
      val () = checkComponentLimit ("Nmf nComponents", k)
      val () =
        case (betaLoss, solver) of
          (KlDivergence, NmfCd) =>
            MlError.fail (MlError.InvalidConfig, "NmfCd only supports FrobeniusLoss")
        | _ => ()
    in
      {
        components = Tensor.contiguous components,
        reconstructionErr = 0.0,
        nIter = 0,
        nComponents = k,
        nFeatures = p,
        solver = solver,
        betaLoss = betaLoss,
        tol = 1.0e~4,
        maxIter = 200,
        alphaW = 0.0,
        alphaH = 0.0,
        l1Ratio = 0.0
      }
    end

  (* ---- 6. FastICA ---- *)

  fun symDecorrelate (wMat : Tensor.f64) : Tensor.f64 =
    let
      val w = Tensor.contiguous wMat
      val wwt = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = w, b = w, beta = 0.0, c = NONE}
      val k = Tensor.dim (w, 0)
      val wwtRv = Tensor.toRealVector (Tensor.contiguous wwt)
      val symArr = RealArray.tabulate (k * k, fn idx => RealVector.sub (wwtRv, idx))
      val symMat = symmetrizeSquare (symArr, k)
      val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} symMat
      val evRv = Tensor.toRealVector values
      val vecRv = Tensor.toRealVector vectors
      (* (W W^T)^{-1/2} = V diag(1/sqrt(lam)) V^T *)
      val scaledVArr = RealArray.array (k * k, 0.0)
      val () =
        let
          fun iLp i =
            if i >= k then ()
            else
              let
                val base = i * k
                fun cLp c =
                  if c >= k then ()
                  else
                    let
                      val lam = RealVector.sub (evRv, c)
                      val invS = if lam > 1.0e~12 then 1.0 / Math.sqrt lam else 0.0
                    in
                      RealArray.update (scaledVArr, base + c, RealVector.sub (vecRv, base + c) * invS);
                      cLp (c + 1)
                    end
              in
                cLp 0;
                iLp (i + 1)
              end
        in iLp 0 end
      val scaledV = Tensor.fromRealVector ([k, k], RealArray.vector scaledVArr)
      val invSqrt = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = scaledV, b = vectors, beta = 0.0, c = NONE}
    in
      Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = invSqrt, b = w, beta = 0.0, c = NONE}
    end

  fun evalIcaContrast (funKind : ica_fun, wx : Tensor.f64, k : int, n : int) : Tensor.f64 * RealVector.vector =
    let
      val rv = Tensor.toRealVector (Tensor.contiguous wx)
      val gArr = RealArray.array (k * n, 0.0)
      val gpMean = RealArray.array (k, 0.0)
      val invN = 1.0 / Real.fromInt n
      fun rowLp c =
        if c >= k then ()
        else
          let
            val base = c * n
            fun colLp (i, gpSum) =
              if i >= n then
                RealArray.update (gpMean, c, gpSum * invN)
              else
                let
                  val u = RealVector.sub (rv, base + i)
                  val (gVal, gpVal) =
                    case funKind of
                      LogCosh alpha =>
                        let val t = Math.tanh (alpha * u)
                        in (t, alpha * (1.0 - t * t)) end
                    | ExpFun =>
                        let val e = Math.exp (~0.5 * u * u)
                        in (u * e, (1.0 - u * u) * e) end
                    | CubeFun =>
                        (u * u * u, 3.0 * u * u)
                in
                  RealArray.update (gArr, base + i, gVal);
                  colLp (i + 1, gpSum + gpVal)
                end
          in
            colLp (0, 0.0);
            rowLp (c + 1)
          end
      val () = rowLp 0
    in
      (Tensor.fromRealVector ([k, n], RealArray.vector gArr), RealArray.vector gpMean)
    end

  fun fitFastIca (cfg : fastica_config) (x : Tensor.f64) : fastica_model =
    let
      val (n, p) = checkDense2d x
      val () = checkIterLimit ("FastIca maxIter", #maxIter cfg)
      val () = checkPosReal ("FastIca tol", #tol cfg)
      val () =
        case #funKind cfg of
          LogCosh a => checkPosReal ("FastIca LogCosh alpha", a)
        | _ => ()
      val maxComp = Int.min (n, p)
      val k =
        case #nComponents cfg of
          NONE => maxComp
        | SOME c =>
            let val () = checkComponentLimit ("FastIca nComponents", c)
            in
              if c > maxComp then
                MlError.fail (MlError.InvalidConfig,
                  "FastIca nComponents (" ^ Int.toString c ^ ") exceeds min(nSamples, nFeatures)=" ^ Int.toString maxComp)
              else c
            end
      val xCont = Tensor.contiguous x
      val xRv = Tensor.toRealVector xCont
      val meanRv = colMeansRv (xRv, n, p)
      val xc = centerMatrixRv (xRv, meanRv, n, p)
      val (kWhiteOpt, x1, kEff, dIn) =
        if #whiten cfg then
          let
            val {u, s, vh} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} xc
            val sRv = Tensor.toRealVector s
            val vhRv = Tensor.toRealVector vh
            val uRv = Tensor.toRealVector u
            val rU = Tensor.dim (u, 1)
            val sqN = Math.sqrt (Real.fromInt n)
            (* Whitening matrix K [k, p] *)
            val kArr = RealArray.array (k * p, 0.0)
            val () =
              let
                fun rowLp c =
                  if c >= k then ()
                  else
                    let
                      val sv = RealVector.sub (sRv, c)
                      val scale = if sv > 1.0e~12 then sqN / sv else 0.0
                      val base = c * p
                      fun colLp j =
                        if j >= p then ()
                        else
                          (RealArray.update (kArr, base + j, scale * RealVector.sub (vhRv, base + j));
                           colLp (j + 1))
                    in
                      colLp 0;
                      rowLp (c + 1)
                    end
              in rowLp 0 end
            (* X1 = K @ Xc^T = sqrt(n) * U[:, :k]^T : [k, n] *)
            val x1Arr = RealArray.array (k * n, 0.0)
            val () =
              let
                fun cLp c =
                  if c >= k then ()
                  else
                    let
                      val dstBase = c * n
                      val sVal = RealVector.sub (sRv, c)
                      val mult = if sVal > 1.0e~12 then sqN else 0.0
                      fun iLp i =
                        if i >= n then ()
                        else
                          (RealArray.update (x1Arr, dstBase + i, mult * RealVector.sub (uRv, i * rU + c));
                           iLp (i + 1))
                    in
                      iLp 0;
                      cLp (c + 1)
                    end
              in cLp 0 end
          in
            (SOME (Tensor.fromRealVector ([k, p], RealArray.vector kArr)),
             Tensor.fromRealVector ([k, n], RealArray.vector x1Arr),
             k,
             k)
          end
        else
          (NONE, Tensor.contiguous (Tensor.transpose xc), k, p)
      val gen0 = Random.fromSeed (#seed cfg)
      val (wRand, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [kEff, dIn] gen0
      val invN = 1.0 / Real.fromInt n
      val (wFinal, nIterUsed) =
        case #algorithm cfg of
          ParallelIca =>
            let
              val w0 = symDecorrelate wRand
              fun loop (it, w) =
                if it >= #maxIter cfg then (w, it)
                else
                  let
                    val wx = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = w, b = x1, beta = 0.0, c = NONE}
                    val (gWx, gpMean) = evalIcaContrast (#funKind cfg, wx, kEff, n)
                    val term1 = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = invN, a = gWx, b = x1, beta = 0.0, c = NONE}
                    val t1Rv = Tensor.toRealVector (Tensor.contiguous term1)
                    val wRv = Tensor.toRealVector (Tensor.contiguous w)
                    val diffArr = RealArray.array (kEff * dIn, 0.0)
                    val () =
                      let
                        fun rLp r =
                          if r >= kEff then ()
                          else
                            let
                              val gp = RealVector.sub (gpMean, r)
                              val base = r * dIn
                              fun cLp c =
                                if c >= dIn then ()
                                else
                                  (RealArray.update (diffArr, base + c,
                                     RealVector.sub (t1Rv, base + c) - gp * RealVector.sub (wRv, base + c));
                                   cLp (c + 1))
                            in
                              cLp 0;
                              rLp (r + 1)
                            end
                      in rLp 0 end
                    val wNew = symDecorrelate (Tensor.fromRealVector ([kEff, dIn], RealArray.vector diffArr))
                    val wNewRv = Tensor.toRealVector (Tensor.contiguous wNew)
                    fun maxDiff (r, acc) =
                      if r >= kEff then acc
                      else
                        let
                          val base = r * dIn
                          fun dot (c, d) =
                            if c >= dIn then d
                            else dot (c + 1, d + RealVector.sub (wNewRv, base + c) * RealVector.sub (wRv, base + c))
                          val lim = Real.abs (Real.abs (dot (0, 0.0)) - 1.0)
                        in
                          maxDiff (r + 1, Real.max (acc, lim))
                        end
                  in
                    if maxDiff (0, 0.0) < #tol cfg then (wNew, it + 1)
                    else loop (it + 1, wNew)
                  end
            in
              loop (0, w0)
            end
        | DeflationIca =>
            let
              val wRandRv = Tensor.toRealVector wRand
              val wArr = RealArray.array (kEff * dIn, 0.0)
              val maxItRef = ref 0
              fun compLp c =
                if c >= kEff then ()
                else
                  let
                    val wInit = RealArray.array (dIn, 0.0)
                    fun initLp j =
                      if j >= dIn then ()
                      else (RealArray.update (wInit, j, RealVector.sub (wRandRv, c * dIn + j)); initLp (j + 1))
                    val () = initLp 0
                    fun normalize (arr) =
                      let
                        fun s2 (j, acc) = if j >= dIn then Math.sqrt acc else let val v = RealArray.sub (arr, j) in s2 (j + 1, acc + v * v) end
                        val nrm = s2 (0, 0.0)
                        val inv = if nrm > 1.0e~12 then 1.0 / nrm else 1.0
                        fun d j = if j >= dIn then () else (RealArray.update (arr, j, RealArray.sub (arr, j) * inv); d (j + 1))
                      in d 0 end
                    fun gsOrth (arr) =
                      let
                        fun prevLp q =
                          if q >= c then ()
                          else
                            let
                              val qBase = q * dIn
                              fun dot (j, acc) = if j >= dIn then acc else dot (j + 1, acc + RealArray.sub (arr, j) * RealArray.sub (wArr, qBase + j))
                              val proj = dot (0, 0.0)
                              fun sub j = if j >= dIn then () else (RealArray.update (arr, j, RealArray.sub (arr, j) - proj * RealArray.sub (wArr, qBase + j)); sub (j + 1))
                            in sub 0; prevLp (q + 1) end
                      in prevLp 0; normalize arr end
                    val () = gsOrth wInit
                    fun iterDefl (it, wCur) =
                      if it >= #maxIter cfg then (wCur, it)
                      else
                        let
                          val wRow = Tensor.fromRealVector ([1, dIn], RealArray.vector wCur)
                          val wx = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = wRow, b = x1, beta = 0.0, c = NONE}
                          val (gWx, gpMean) = evalIcaContrast (#funKind cfg, wx, 1, n)
                          val gp = RealVector.sub (gpMean, 0)
                          val term1 = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = invN, a = gWx, b = x1, beta = 0.0, c = NONE}
                          val t1Rv = Tensor.toRealVector (Tensor.contiguous term1)
                          val wNew = RealArray.tabulate (dIn, fn j =>
                            RealVector.sub (t1Rv, j) - gp * RealArray.sub (wCur, j))
                          val () = gsOrth wNew
                          fun dot (j, acc) = if j >= dIn then acc else dot (j + 1, acc + RealArray.sub (wNew, j) * RealArray.sub (wCur, j))
                          val lim = Real.abs (Real.abs (dot (0, 0.0)) - 1.0)
                        in
                          if lim < #tol cfg then (wNew, it + 1)
                          else iterDefl (it + 1, wNew)
                        end
                    val (wComp, itUsed) = iterDefl (0, wInit)
                    val () = maxItRef := Int.max (!maxItRef, itUsed)
                    fun store j =
                      if j >= dIn then ()
                      else (RealArray.update (wArr, c * dIn + j, RealArray.sub (wComp, j)); store (j + 1))
                  in
                    store 0;
                    compLp (c + 1)
                  end
              val () = compLp 0
            in
              (Tensor.fromRealVector ([kEff, dIn], RealArray.vector wArr), !maxItRef)
            end
      val unmixing =
        case kWhiteOpt of
          SOME kMat => Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = wFinal, b = kMat, beta = 0.0, c = NONE}
        | NONE => wFinal
      val mixing = Lapack.pinv {rcond = NONE} unmixing
    in
      {
        components = Tensor.contiguous unmixing,
        mixing = Tensor.contiguous mixing,
        mean = Tensor.fromRealVector ([p], meanRv),
        nIter = nIterUsed,
        nComponents = kEff,
        nFeatures = p
      }
    end

  fun transformFastIca (m : fastica_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p) = checkFeatureMatch (#nFeatures m, x)
      val xRv = Tensor.toRealVector (Tensor.contiguous x)
      val meanRv = Tensor.toRealVector (#mean m)
      val xc = centerMatrixRv (xRv, meanRv, n, p)
    in
      Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.Trans,
        alpha = 1.0, a = xc, b = #components m, beta = 0.0, c = NONE
      }
    end

  fun inverseTransformFastIca (m : fastica_model) (s : Tensor.f64) : Tensor.f64 =
    let
      val (n, kIn) = checkDense2d s
      val () =
        if kIn <> #nComponents m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nComponents m) ^ " components, got " ^ Int.toString kIn)
        else ()
      val recXc = Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.Trans,
        alpha = 1.0, a = Tensor.contiguous s, b = #mixing m, beta = 0.0, c = NONE
      }
      val recRv = Tensor.toRealVector (Tensor.contiguous recXc)
      val meanRv = Tensor.toRealVector (#mean m)
    in
      addRowMeanRv (recRv, meanRv, n, #nFeatures m)
    end

  fun fastIcaInfo (m : fastica_model) = {
    components = #components m,
    mixing = #mixing m,
    mean = #mean m,
    nIter = #nIter m,
    nComponents = #nComponents m
  }

  (* ---- 7. Factor Analysis (EM) ---- *)

  fun fitFactorAnalysis (cfg : factor_analysis_config) (x : Tensor.f64) : factor_analysis_model =
    let
      val (n, p) = checkDense2d x
      val () = checkIterLimit ("FactorAnalysis maxIter", #maxIter cfg)
      val () = checkPosReal ("FactorAnalysis tol", #tol cfg)
      val maxComp = Int.min (n, p)
      val k =
        case #nComponents cfg of
          NONE => maxComp
        | SOME c =>
            let val () = checkComponentLimit ("FactorAnalysis nComponents", c)
            in
              if c > maxComp then
                MlError.fail (MlError.InvalidConfig,
                  "FactorAnalysis nComponents (" ^ Int.toString c ^ ") exceeds min(nSamples, nFeatures)=" ^ Int.toString maxComp)
              else c
            end
      val xCont = Tensor.contiguous x
      val xRv = Tensor.toRealVector xCont
      val meanRv = colMeansRv (xRv, n, p)
      val xc = centerMatrixRv (xRv, meanRv, n, p)
      val xcRv = Tensor.toRealVector xc
      val rN = Real.fromInt n
      val invN = 1.0 / rN
      val colVar = RealVector.tabulate (p, fn j =>
        let
          fun lp (i, acc) =
            if i >= n then Real.max (1.0e~12, acc * invN)
            else let val v = RealVector.sub (xcRv, i * p + j) in lp (i + 1, acc + v * v) end
        in lp (0, 0.0) end)
      val colSqSum = RealVector.tabulate (p, fn j => RealVector.sub (colVar, j) * rN)
      val {s, vh, ...} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} xc
      val sRv = Tensor.toRealVector s
      val vhRv = Tensor.toRealVector vh
      val sqInvN = Math.sqrt invN
      (* Initial loading W [p, k]: column c is (s_c / sqrt(n)) * vh[c, :] *)
      val wInitArr = RealArray.array (p * k, 0.0)
      val () =
        let
          fun jLp j =
            if j >= p then ()
            else
              let
                fun cLp c =
                  if c >= k then ()
                  else
                    let val v = (RealVector.sub (sRv, c) * sqInvN) * RealVector.sub (vhRv, c * p + j)
                    in RealArray.update (wInitArr, j * k + c, v); cLp (c + 1) end
              in cLp 0; jLp (j + 1) end
        in jLp 0 end
      val w0 = Tensor.fromRealVector ([p, k], RealArray.vector wInitArr)
      val twoPiLn = Math.ln (2.0 * Math.pi)
      fun emLoop (it : int, w : Tensor.f64, psi : RealVector.vector, prevLl : real) =
        let
          val wRv = Tensor.toRealVector (Tensor.contiguous w)
          (* Psi^{-1} W : [p, k] *)
          val psiInvW = Tensor.fromRealVector ([p, k], RealVector.tabulate (p * k, fn idx =>
            RealVector.sub (wRv, idx) / RealVector.sub (psi, idx div k)))
          (* G_inv = I_k + W^T Psi^{-1} W : [k, k] *)
          val wtPsiW = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = w, b = psiInvW, beta = 0.0, c = NONE}
          val wtPsiWRv = Tensor.toRealVector (Tensor.contiguous wtPsiW)
          val gInvArr = RealArray.tabulate (k * k, fn idx =>
            let val r = idx div k val c = idx mod k
            in if r = c then 1.0 + RealVector.sub (wtPsiWRv, idx) else RealVector.sub (wtPsiWRv, idx) end)
          val gInv = symmetrizeSquare (gInvArr, k)
          val gInvChol = Lapack.cholesky {uplo = Lapack.Lower} gInv
          val logDetGInv =
            let
              val cRv = Tensor.toRealVector (Tensor.contiguous gInvChol)
              fun lp (c, acc) =
                if c >= k then 2.0 * acc
                else lp (c + 1, acc + Math.ln (Real.max (1.0e~300, RealVector.sub (cRv, c * k + c))))
            in lp (0, 0.0) end
          val gMat = Lapack.choleskyInv {uplo = Lapack.Lower} gInvChol
          val proj = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = psiInvW, b = gMat, beta = 0.0, c = NONE}
          val ez = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = xc, b = proj, beta = 0.0, c = NONE}
          (* Compute exact Gaussian log-likelihood using Woodbury identity:
             Sigma^{-1} = Psi^{-1} - Psi^{-1} W G W^T Psi^{-1}
             tr(Xc^T Xc Sigma^{-1}) = sum_j (colSqSum[j] / psi[j]) - sum(EZ * (Xc @ Psi^{-1} W)) *)
          val xcPsiW = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = xc, b = psiInvW, beta = 0.0, c = NONE}
          val ezRv = Tensor.toRealVector (Tensor.contiguous ez)
          val xcPsiWRv = Tensor.toRealVector (Tensor.contiguous xcPsiW)
          val traceQuad1 =
            let fun lp (j, acc) = if j >= p then acc else lp (j + 1, acc + RealVector.sub (colSqSum, j) / RealVector.sub (psi, j))
            in lp (0, 0.0) end
          val traceQuad2 =
            let
              val len = n * k
              fun lp (idx, acc) = if idx >= len then acc else lp (idx + 1, acc + RealVector.sub (ezRv, idx) * RealVector.sub (xcPsiWRv, idx))
            in lp (0, 0.0) end
          val logDetPsi =
            let fun lp (j, acc) = if j >= p then acc else lp (j + 1, acc + Math.ln (RealVector.sub (psi, j)))
            in lp (0, 0.0) end
          val ll = ~0.5 * (rN * (Real.fromInt p * twoPiLn + logDetPsi + logDetGInv) + (traceQuad1 - traceQuad2))
        in
          if it > 0 andalso ((not (Real.isFinite ll)) orelse (Real.isFinite prevLl andalso Real.abs (ll - prevLl) <= #tol cfg)) then
            (w, psi, proj, ll, it)
          else if it >= #maxIter cfg then
            (w, psi, proj, ll, it)
          else
            let
              (* E[Z^T Z] = n * G + EZ^T @ EZ *)
              val ezTez = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = ez, b = ez, beta = 0.0, c = NONE}
              val ezTezRv = Tensor.toRealVector (Tensor.contiguous ezTez)
              val gRv = Tensor.toRealVector (Tensor.contiguous gMat)
              val ezzArr = RealArray.tabulate (k * k, fn idx =>
                rN * RealVector.sub (gRv, idx) + RealVector.sub (ezTezRv, idx))
              val ezzSym = symmetrizeSquare (ezzArr, k)
              val ezzInv =
                (Lapack.choleskyInv {uplo = Lapack.Lower} (Lapack.cholesky {uplo = Lapack.Lower} ezzSym))
                handle _ => Lapack.pinv {rcond = NONE} ezzSym
              val xcTez = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = xc, b = ez, beta = 0.0, c = NONE}
              val wNew = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = xcTez, b = ezzInv, beta = 0.0, c = NONE}
              val wNewRv = Tensor.toRealVector (Tensor.contiguous wNew)
              val xcTezRv = Tensor.toRealVector (Tensor.contiguous xcTez)
              val psiNew = RealVector.tabulate (p, fn j =>
                let
                  val base = j * k
                  fun dot (c, acc) =
                    if c >= k then acc
                    else dot (c + 1, acc + RealVector.sub (wNewRv, base + c) * RealVector.sub (xcTezRv, base + c))
                in
                  Real.max (1.0e~12, (RealVector.sub (colSqSum, j) - dot (0, 0.0)) * invN)
                end)
            in
              emLoop (it + 1, wNew, psiNew, ll)
            end
        end
      val (wFinal, psiFinal, projFinal, llFinal, nIterUsed) = emLoop (0, w0, colVar, Real.negInf)
      val compRaw = Tensor.contiguous (Tensor.transpose wFinal)
      val wFinalC = Tensor.contiguous wFinal
      val projFinalC = Tensor.contiguous projFinal
      val (compFinal, loadingsFinal, projFinalSigned) =
        if not (#svdFlip cfg) then (compRaw, wFinalC, projFinalC)
        else
          let
            val compRv = Tensor.toRealVector compRaw
            val wRv = Tensor.toRealVector wFinalC
            val projRv = Tensor.toRealVector projFinalC
            val signs = RealVector.tabulate (k, fn c =>
              let
                val base = c * p
                fun findMax (j, bestJ, bestAbs) =
                  if j >= p then bestJ
                  else
                    let val a = Real.abs (RealVector.sub (compRv, base + j))
                    in if a > bestAbs then findMax (j + 1, j, a) else findMax (j + 1, bestJ, bestAbs) end
                val bj = findMax (0, 0, ~1.0)
              in
                if p > 0 andalso RealVector.sub (compRv, base + bj) < 0.0 then ~1.0 else 1.0
              end)
            val compOut = RealVector.tabulate (k * p, fn idx =>
              RealVector.sub (signs, idx div p) * RealVector.sub (compRv, idx))
            val wOut = RealVector.tabulate (p * k, fn idx =>
              RealVector.sub (signs, idx mod k) * RealVector.sub (wRv, idx))
            val projOut = RealVector.tabulate (p * k, fn idx =>
              RealVector.sub (signs, idx mod k) * RealVector.sub (projRv, idx))
          in
            (Tensor.fromRealVector ([k, p], compOut),
             Tensor.fromRealVector ([p, k], wOut),
             Tensor.fromRealVector ([p, k], projOut))
          end
    in
      {
        components = compFinal,
        loadings = loadingsFinal,
        noiseVariance = Tensor.fromRealVector ([p], psiFinal),
        mean = Tensor.fromRealVector ([p], meanRv),
        projMatrix = projFinalSigned,
        logLikelihood = llFinal,
        nIter = nIterUsed,
        nComponents = k,
        nFeatures = p
      }
    end

  fun transformFactorAnalysis (m : factor_analysis_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p) = checkFeatureMatch (#nFeatures m, x)
      val xRv = Tensor.toRealVector (Tensor.contiguous x)
      val meanRv = Tensor.toRealVector (#mean m)
      val xc = centerMatrixRv (xRv, meanRv, n, p)
    in
      Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans,
        alpha = 1.0, a = xc, b = #projMatrix m, beta = 0.0, c = NONE
      }
    end

  fun factorAnalysisInfo (m : factor_analysis_model) = {
    components = #components m,
    noiseVariance = #noiseVariance m,
    mean = #mean m,
    logLikelihood = #logLikelihood m,
    nIter = #nIter m,
    nComponents = #nComponents m
  }

  (* ---- 8. Sparse Coder & Dictionary Learning (OMP + Lasso CD) ---- *)

  fun solveOmpSample (
      dRv : RealVector.vector,
      gRv : RealVector.vector,
      xRow : RealVector.vector,
      k : int,
      p : int,
      maxNz : int,
      tol : real
    ) : RealArray.array =
    let
      val coef = RealArray.array (k, 0.0)
      val used = Array.array (k, false)
      val res = RealArray.tabulate (p, fn j => RealVector.sub (xRow, j))
      val activeRef = ref ([] : int list)
      fun resNorm2 () =
        let fun lp (j, acc) = if j >= p then acc else let val v = RealArray.sub (res, j) in lp (j + 1, acc + v * v) end
        in Math.sqrt (lp (0, 0.0)) end
      fun step sCount =
        if sCount >= maxNz orelse resNorm2 () <= tol then ()
        else
          let
            fun bestAtom (j, bestJ, bestAbs) =
              if j >= k then (bestJ, bestAbs)
              else if Array.sub (used, j) then bestAtom (j + 1, bestJ, bestAbs)
              else
                let
                  val gDiag = RealVector.sub (gRv, j * k + j)
                in
                  if gDiag <= 1.0e~24 then bestAtom (j + 1, bestJ, bestAbs)
                  else
                    let
                      val base = j * p
                      fun dot (c, acc) = if c >= p then acc else dot (c + 1, acc + RealVector.sub (dRv, base + c) * RealArray.sub (res, c))
                      val gNorm = Math.sqrt gDiag
                      val score = Real.abs (dot (0, 0.0)) / gNorm
                    in
                      if score > bestAbs then bestAtom (j + 1, j, score)
                      else bestAtom (j + 1, bestJ, bestAbs)
                    end
                end
            val (jStar, bestScore) = bestAtom (0, ~1, ~1.0)
          in
            if jStar < 0 orelse bestScore <= 1.0e~15 then ()
            else
              let
                val () = Array.update (used, jStar, true)
                val () = activeRef := jStar :: !activeRef
                val actVec = Vector.fromList (!activeRef)
                val m = Vector.length actVec
                (* Solve Gram system (D_S D_S^T) alpha_S = D_S x *)
                val gramS = Tensor.tabulate TensorDtype.f64 ([m, m], fn [r, c] =>
                  let val ar = Vector.sub (actVec, r) val ac = Vector.sub (actVec, c)
                  in RealVector.sub (gRv, ar * k + ac) end
                  | _ => 0.0)
                val rhsS = Tensor.tabulate TensorDtype.f64 ([m, 1], fn [r, _] =>
                  let
                    val ar = Vector.sub (actVec, r)
                    val base = ar * p
                    fun dot (j, acc) = if j >= p then acc else dot (j + 1, acc + RealVector.sub (dRv, base + j) * RealVector.sub (xRow, j))
                  in dot (0, 0.0) end
                  | _ => 0.0)
                val alphaS =
                  (Lapack.solve (gramS, rhsS))
                  handle _ => #solution (Lapack.lstsq {rcond = NONE} (gramS, rhsS))
                val alphaRv = Tensor.toRealVector (Tensor.contiguous alphaS)
                (* Recompute residual = x - D_S^T alpha_S *)
                fun resetRes j =
                  if j >= p then ()
                  else
                    let
                      fun subAtom (r, acc) =
                        if r >= m then acc
                        else
                          let val ar = Vector.sub (actVec, r)
                          in subAtom (r + 1, acc + RealVector.sub (alphaRv, r) * RealVector.sub (dRv, ar * p + j)) end
                    in
                      RealArray.update (res, j, RealVector.sub (xRow, j) - subAtom (0, 0.0));
                      resetRes (j + 1)
                    end
                val () = resetRes 0
                fun zeroCoef j = if j >= k then () else (RealArray.update (coef, j, 0.0); zeroCoef (j + 1))
                val () = zeroCoef 0
                fun writeCoef r =
                  if r >= m then ()
                  else (RealArray.update (coef, Vector.sub (actVec, r), RealVector.sub (alphaRv, r)); writeCoef (r + 1))
                val () = writeCoef 0
              in
                step (sCount + 1)
              end
          end
      val () = step 0
    in
      coef
    end

  fun softThresh (z : real, gamma : real) : real =
    if z > gamma then z - gamma
    else if z < ~gamma then z + gamma
    else 0.0

  fun solveLassoCdSample (
      gRv : RealVector.vector,
      bRow : RealVector.vector,
      k : int,
      alpha : real,
      maxIter : int,
      tol : real
    ) : RealArray.array =
    let
      val z = RealArray.array (k, 0.0)
      fun outerLoop it =
        if it >= maxIter then ()
        else
          let
            fun coordLp (j, maxDelta) =
              if j >= k then maxDelta
              else
                let
                  val diag = RealVector.sub (gRv, j * k + j)
                in
                  if diag <= 1.0e~12 then
                    (RealArray.update (z, j, 0.0); coordLp (j + 1, maxDelta))
                  else
                    let
                      val base = j * k
                      fun dotOther (s, acc) =
                        if s >= k then acc
                        else if s = j then dotOther (s + 1, acc)
                        else dotOther (s + 1, acc + RealVector.sub (gRv, base + s) * RealArray.sub (z, s))
                      val rho = RealVector.sub (bRow, j) - dotOther (0, 0.0)
                      val zOld = RealArray.sub (z, j)
                      val zNew = softThresh (rho, alpha) / diag
                      val diff = Real.abs (zNew - zOld)
                    in
                      RealArray.update (z, j, zNew);
                      coordLp (j + 1, Real.max (maxDelta, diff))
                    end
                end
            val md = coordLp (0, 0.0)
          in
            if md <= tol then () else outerLoop (it + 1)
          end
      val () = outerLoop 0
    in
      z
    end

  fun makeSparseCoder (cfg : sparse_coder_config) (dict : Tensor.f64) : sparse_coder_model =
    let
      val (k, p) = checkDense2d dict
      val () = checkComponentLimit ("SparseCoder nComponents", k)
      val () = checkIterLimit ("SparseCoder maxIter", #maxIter cfg)
      val () = checkNonNegReal ("SparseCoder alpha", #alpha cfg)
      val () = checkNonNegReal ("SparseCoder tol", #tol cfg)
      val () =
        case #nNonzeroCoefs cfg of
          NONE => ()
        | SOME nz =>
            if nz < 1 orelse nz > k then
              MlError.fail (MlError.InvalidConfig, "SparseCoder nNonzeroCoefs must be in [1, nComponents]")
            else ()
      val dCont = Tensor.contiguous dict
      val gram = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = dCont, b = dCont, beta = 0.0, c = NONE}
    in
      {
        dictionary = dCont,
        gram = Tensor.contiguous gram,
        algorithm = #algorithm cfg,
        nNonzeroCoefs = #nNonzeroCoefs cfg,
        alpha = #alpha cfg,
        maxIter = #maxIter cfg,
        tol = #tol cfg,
        nComponents = k,
        nFeatures = p
      }
    end

  fun transformSparseCoder (m : sparse_coder_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (n, p) = checkFeatureMatch (#nFeatures m, x)
      val k = #nComponents m
      val dRv = Tensor.toRealVector (#dictionary m)
      val gRv = Tensor.toRealVector (#gram m)
      val xCont = Tensor.contiguous x
      val xRv = Tensor.toRealVector xCont
      val zOut = RealArray.array (n * k, 0.0)
    in
      case #algorithm m of
        OmpCode =>
          let
            val maxNz =
              case #nNonzeroCoefs m of
                SOME nz => nz
              | NONE => Int.max (1, k div 10)
            fun rowLp i =
              if i >= n then ()
              else
                let
                  val xRow = RealVector.tabulate (p, fn j => RealVector.sub (xRv, i * p + j))
                  val coef = solveOmpSample (dRv, gRv, xRow, k, p, maxNz, #tol m)
                  val base = i * k
                  fun cp j = if j >= k then () else (RealArray.update (zOut, base + j, RealArray.sub (coef, j)); cp (j + 1))
                in
                  cp 0;
                  rowLp (i + 1)
                end
            val () = rowLp 0
          in
            Tensor.fromRealVector ([n, k], RealArray.vector zOut)
          end
      | LassoCdCode =>
          let
            val bMat = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = xCont, b = #dictionary m, beta = 0.0, c = NONE}
            val bRv = Tensor.toRealVector (Tensor.contiguous bMat)
            fun rowLp i =
              if i >= n then ()
              else
                let
                  val bRow = RealVector.tabulate (k, fn j => RealVector.sub (bRv, i * k + j))
                  val coef = solveLassoCdSample (gRv, bRow, k, #alpha m, #maxIter m, #tol m)
                  val base = i * k
                  fun cp j = if j >= k then () else (RealArray.update (zOut, base + j, RealArray.sub (coef, j)); cp (j + 1))
                in
                  cp 0;
                  rowLp (i + 1)
                end
            val () = rowLp 0
          in
            Tensor.fromRealVector ([n, k], RealArray.vector zOut)
          end
    end

  fun fitDictionaryLearning (cfg : dict_learning_config) (x : Tensor.f64) : dict_learning_model =
    let
      val (n, p) = checkDense2d x
      val k = #nComponents cfg
      val () = checkComponentLimit ("DictionaryLearning nComponents", k)
      val () = checkIterLimit ("DictionaryLearning maxIter", #maxIter cfg)
      val () = checkNonNegReal ("DictionaryLearning alpha", #alpha cfg)
      val () = checkNonNegReal ("DictionaryLearning tol", #tol cfg)
      val () =
        case #nNonzeroCoefs cfg of
          NONE => ()
        | SOME nz =>
            if nz < 1 orelse nz > k then
              MlError.fail (MlError.InvalidConfig, "DictionaryLearning nNonzeroCoefs must be in [1, nComponents]")
            else ()
      val xCont = Tensor.contiguous x
      val r = Int.min (k, Int.min (n, p))
      val {vh, ...} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} xCont
      val vhRv = Tensor.toRealVector vh
      val (randD, _) = Tensor.randNormal {mean = 0.0, std = 1.0} [k, p] (Random.fromSeed (#seed cfg))
      val randRv = Tensor.toRealVector randD
      val dArr = RealArray.array (k * p, 0.0)
      val () =
        let
          fun rowLp c =
            if c >= k then ()
            else
              let
                val base = c * p
                fun cp j =
                  if j >= p then ()
                  else
                    let val v = if c < r then RealVector.sub (vhRv, base + j) else RealVector.sub (randRv, base + j)
                    in RealArray.update (dArr, base + j, v); cp (j + 1) end
                val () = cp 0
                fun nrmSq (j, acc) = if j >= p then Math.sqrt acc else let val v = RealArray.sub (dArr, base + j) in nrmSq (j + 1, acc + v * v) end
                val nrm = nrmSq (0, 0.0)
                val inv = if nrm > 1.0e~12 then 1.0 / nrm else 1.0
                fun normJ j = if j >= p then () else (RealArray.update (dArr, base + j, RealArray.sub (dArr, base + j) * inv); normJ (j + 1))
              in
                normJ 0;
                rowLp (c + 1)
              end
        in rowLp 0 end
      fun dictObjective (z : Tensor.f64, d : Tensor.f64) : real =
        let
          val recX = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = z, b = d, beta = 0.0, c = NONE}
          val recRv = Tensor.toRealVector (Tensor.contiguous recX)
          val xRv = Tensor.toRealVector xCont
          val zRv = Tensor.toRealVector (Tensor.contiguous z)
          val sse =
            let fun lp (i, acc) = if i >= n * p then acc else let val d = RealVector.sub (xRv, i) - RealVector.sub (recRv, i) in lp (i + 1, acc + d * d) end
            in 0.5 * lp (0, 0.0) end
          val l1 =
            let fun lp (i, acc) = if i >= n * k then acc else lp (i + 1, acc + Real.abs (RealVector.sub (zRv, i)))
            in (#alpha cfg) * lp (0, 0.0) end
        in sse + l1 end
      val coderCfg : sparse_coder_config = {
        algorithm = #codeAlgo cfg,
        nNonzeroCoefs = #nNonzeroCoefs cfg,
        alpha = #alpha cfg,
        maxIter = 500,
        tol = #tol cfg
      }
      fun loop (it, dTensor, prevObj) =
        let
          val coder = makeSparseCoder coderCfg dTensor
          val z = transformSparseCoder coder xCont
          val obj = dictObjective (z, dTensor)
        in
          if it >= #maxIter cfg then (dTensor, coder, it)
          else if it > 0 andalso Real.abs (prevObj - obj) / Real.max (1.0, obj) <= #tol cfg then
            (dTensor, coder, it)
          else
            let
              (* Block coordinate descent dictionary update *)
              val aMat = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = z, b = z, beta = 0.0, c = NONE}
              val bMat = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = z, b = xCont, beta = 0.0, c = NONE}
              val aRv = Tensor.toRealVector (Tensor.contiguous aMat)
              val bRv = Tensor.toRealVector (Tensor.contiguous bMat)
              val dCurRv = Tensor.toRealVector dTensor
              val dNextArr = RealArray.tabulate (k * p, fn idx => RealVector.sub (dCurRv, idx))
              fun atomLp c =
                if c >= k then ()
                else
                  let
                    val diag = RealVector.sub (aRv, c * k + c)
                  in
                    if diag > 1.0e~12 then
                      let
                        val base = c * p
                        fun updJ j =
                          if j >= p then ()
                          else
                            let
                              fun adCol (s, acc) =
                                if s >= k then acc
                                else adCol (s + 1, acc + RealVector.sub (aRv, c * k + s) * RealArray.sub (dNextArr, s * p + j))
                              val u = RealArray.sub (dNextArr, base + j) + (RealVector.sub (bRv, base + j) - adCol (0, 0.0)) / diag
                            in
                              RealArray.update (dNextArr, base + j, u);
                              updJ (j + 1)
                            end
                        val () = updJ 0
                        fun nrmSq (j, acc) = if j >= p then Math.sqrt acc else let val v = RealArray.sub (dNextArr, base + j) in nrmSq (j + 1, acc + v * v) end
                        val nrm = nrmSq (0, 0.0)
                        val () =
                          if nrm > 1.0e~12 then
                            let
                              val inv = 1.0 / Real.max (1.0, nrm)
                              fun normJ j = if j >= p then () else (RealArray.update (dNextArr, base + j, RealArray.sub (dNextArr, base + j) * inv); normJ (j + 1))
                            in normJ 0 end
                          else ()
                      in () end
                    else ();
                    atomLp (c + 1)
                  end
              val () = atomLp 0
              val dNext = Tensor.fromRealVector ([k, p], RealArray.vector dNextArr)
            in
              loop (it + 1, dNext, obj)
            end
        end
      val d0 = Tensor.fromRealVector ([k, p], RealArray.vector dArr)
      val (dFinal, coderFinal, nIt) = loop (0, d0, Real.posInf)
    in
      {
        components = dFinal,
        coder = coderFinal,
        nIter = nIt,
        nComponents = k,
        nFeatures = p
      }
    end

  fun transformDictionaryLearning (m : dict_learning_model) (x : Tensor.f64) : Tensor.f64 =
    transformSparseCoder (#coder m) x

  fun inverseTransformDictionaryLearning (m : dict_learning_model) (z : Tensor.f64) : Tensor.f64 =
    let
      val (_, kIn) = checkDense2d z
      val () =
        if kIn <> #nComponents m then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString (#nComponents m) ^ " components, got " ^ Int.toString kIn)
        else ()
    in
      Blas.gemm {
        transA = Blas.NoTrans, transB = Blas.NoTrans,
        alpha = 1.0, a = Tensor.contiguous z, b = #components m,
        beta = 0.0, c = NONE
      }
    end

  fun dictionaryLearningInfo (m : dict_learning_model) = {
    components = #components m,
    nIter = #nIter m,
    nComponents = #nComponents m
  }

  (* ---- 9. Multidimensional Scaling (Classical Torgerson via `StatsMultivar.mdsClassical` + SMACOF) ---- *)

  fun classicalMdsFromDist (dRv : RealVector.vector, n : int, k : int)
                           : Tensor.f64 * RealVector.vector * real * Tensor.f64 * Tensor.f64 =
    let
      val dMat = Tensor.fromRealVector ([n, n], dRv)
      val {coords = embT, eigenvalues = allEv, ...} =
        (StatsMultivar.mdsClassical {
          limits = mlStatsLimits,
          distMatrix = dMat,
          nComponents = k
        })
        handle ex => mapStatsError ex
      val d2 = RealVector.tabulate (n * n, fn idx => let val v = RealVector.sub (dRv, idx) in v * v end)
      val colMeans = colMeansRv (d2, n, n)
      val grandMean =
        let fun lp (j, acc) = if j >= n then acc / Real.fromInt n else lp (j + 1, acc + RealVector.sub (colMeans, j))
        in lp (0, 0.0) end
      val allEvRv = Tensor.toRealVector (Tensor.contiguous allEv)
      val topEv = RealVector.tabulate (k, fn c => Real.max (0.0, RealVector.sub (allEvRv, c)))
      val embRv = Tensor.toRealVector (Tensor.contiguous embT)
      val topVecArr = RealArray.array (n * k, 0.0)
      val () =
        let
          fun cLp c =
            if c >= k then ()
            else
              let
                val lam = RealVector.sub (topEv, c)
              in
                if lam > 1.0e~12 then
                  let
                    val invSqrt = 1.0 / Math.sqrt lam
                    fun iLp i =
                      if i >= n then ()
                      else
                        (RealArray.update (topVecArr, i * k + c, RealVector.sub (embRv, i * k + c) * invSqrt);
                         iLp (i + 1))
                  in iLp 0 end
                else ();
                cLp (c + 1)
              end
        in cLp 0 end
    in
      (embT, colMeans, grandMean, Tensor.fromRealVector ([k], topEv), Tensor.fromRealVector ([n, k], RealArray.vector topVecArr))
    end

  fun rawStress (dTarget : RealVector.vector, dEmb : RealVector.vector, n : int) : real =
    let
      fun iLp (i, acc) =
        if i >= n then acc
        else
          let
            val base = i * n
            fun jLp (j, a) =
              if j >= i then a
              else
                let val diff = RealVector.sub (dEmb, base + j) - RealVector.sub (dTarget, base + j)
                in jLp (j + 1, a + diff * diff) end
          in iLp (i + 1, jLp (0, acc)) end
    in
      iLp (0, 0.0)
    end

  (* Pool-Adjacent-Violators isotonic regression for non-metric SMACOF disparities *)
  fun pavaNonMetric (dPairs : (real * int) list) : real vector =
    let
      val m = List.length dPairs
      (* Input pairs are ordered ascending by target dissimilarity (ties broken by d_emb) *)
      val vals = Array.fromList (List.map #1 dPairs)
      val blockSum = Array.array (m, 0.0)
      val blockCnt = Array.array (m, 0)
      val blockStart = Array.array (m, 0)
      val topRef = ref 0
      fun push i =
        let
          val v = Array.sub (vals, i)
          val t = !topRef
          val () = Array.update (blockSum, t, v)
          val () = Array.update (blockCnt, t, 1)
          val () = Array.update (blockStart, t, i)
          val () = topRef := t + 1
          fun merge () =
            let val cur = !topRef
            in
              if cur >= 2 then
                let
                  val s1 = Array.sub (blockSum, cur - 2)
                  val c1 = Real.fromInt (Array.sub (blockCnt, cur - 2))
                  val s2 = Array.sub (blockSum, cur - 1)
                  val c2 = Real.fromInt (Array.sub (blockCnt, cur - 1))
                in
                  if s1 / c1 > s2 / c2 then
                    (Array.update (blockSum, cur - 2, s1 + s2);
                     Array.update (blockCnt, cur - 2, Array.sub (blockCnt, cur - 2) + Array.sub (blockCnt, cur - 1));
                     topRef := cur - 1;
                     merge ())
                  else ()
                end
              else ()
            end
        in
          merge ()
        end
      fun lp i = if i >= m then () else (push i; lp (i + 1))
      val () = lp 0
      val out = Array.array (m, 0.0)
      fun fill b =
        if b >= !topRef then ()
        else
          let
            val st = Array.sub (blockStart, b)
            val cnt = Array.sub (blockCnt, b)
            val avg = Real.max (0.0, Array.sub (blockSum, b) / Real.fromInt cnt)
            fun go k = if k >= cnt then () else (Array.update (out, st + k, avg); go (k + 1))
          in
            go 0;
            fill (b + 1)
          end
      val () = fill 0
    in
      Array.vector out
    end

  fun sortTriplesAsc (triples : (real * real * int) list) : (real * real * int) list =
    let
      val arr = Array.fromList triples
      val len = Array.length arr
      fun lt ((a1 : real, b1 : real, _), (a2 : real, b2 : real, _)) =
        a1 < a2 orelse (Real.== (a1, a2) andalso b1 < b2)
      fun swap (i, j) =
        let val t = Array.sub (arr, i)
        in Array.update (arr, i, Array.sub (arr, j)); Array.update (arr, j, t) end
      fun qsort (lo, hi) =
        if lo >= hi then ()
        else
          let
            val piv = Array.sub (arr, lo + (hi - lo) div 2)
            fun part (l, r) =
              if l > r then (l, r)
              else
                let
                  fun incL i = if i <= hi andalso lt (Array.sub (arr, i), piv) then incL (i + 1) else i
                  fun decR j = if j >= lo andalso lt (piv, Array.sub (arr, j)) then decR (j - 1) else j
                  val i = incL l
                  val j = decR r
                in
                  if i <= j then (swap (i, j); part (i + 1, j - 1)) else (i, j)
                end
            val (i, j) = part (lo, hi)
          in
            if lo < j then qsort (lo, j) else ();
            if i < hi then qsort (i, hi) else ()
          end
      val () = if len > 1 then qsort (0, len - 1) else ()
    in
      Array.foldr op:: [] arr
    end

  fun fitMds (cfg : mds_config) (x : Tensor.f64) : mds_result =
    let
      val (n, p) = checkDense2d x
      val () = checkQuadraticLimit ("Mds", n, 16)
      val k = #nComponents cfg
      val () = checkComponentLimit ("Mds nComponents", k)
      val () = checkPosInt ("Mds nInit", #nInit cfg)
      val () = checkIterLimit ("Mds maxIter", #maxIter cfg)
      val () = checkNonNegReal ("Mds eps", #eps cfg)
      val xCont = Tensor.contiguous x
      val dMat =
        case #dissimilarity cfg of
          EuclideanDissimilarity => Tensor.pdist Tensor.DistEuclidean xCont
        | PrecomputedDissimilarity =>
            let
              val () =
                if n <> p then
                  MlError.fail (MlError.ShapeMismatch, "PrecomputedDissimilarity requires square [n, n] matrix")
                else ()
              val rv = Tensor.toRealVector xCont
              val arr = RealArray.array (n * n, 0.0)
              fun iLp i =
                if i >= n then ()
                else
                  let
                    val dDiag = RealVector.sub (rv, i * n + i)
                    val () =
                      if dDiag < 0.0 orelse dDiag > 1.0e~6 then
                        MlError.fail (MlError.InvalidInput, "precomputed dissimilarity diagonal must be zero")
                      else RealArray.update (arr, i * n + i, 0.0)
                    fun jLp j =
                      if j >= i then ()
                      else
                        let
                          val a = RealVector.sub (rv, i * n + j)
                          val b = RealVector.sub (rv, j * n + i)
                        in
                          if a < 0.0 orelse b < 0.0 then
                            MlError.fail (MlError.InvalidInput, "dissimilarity matrix contains negative values")
                          else if Real.abs (a - b) > 1.0e~6 * (1.0 + Real.max (a, b)) then
                            MlError.fail (MlError.InvalidInput, "precomputed dissimilarity matrix must be symmetric")
                          else
                            let val m = 0.5 * (a + b)
                            in RealArray.update (arr, i * n + j, m); RealArray.update (arr, j * n + i, m); jLp (j + 1) end
                        end
                  in
                    jLp 0;
                    iLp (i + 1)
                  end
              val () = iLp 0
            in
              Tensor.fromRealVector ([n, n], RealArray.vector arr)
            end
      val dRv = Tensor.toRealVector (Tensor.contiguous dMat)
    in
      case #mode cfg of
        ClassicalMds =>
          let
            val kEff = Int.min (k, n)
            val (emb0, _, _, _, _) = classicalMdsFromDist (dRv, n, kEff)
            val emb =
              if kEff = k then emb0
              else
                let
                  val embRv = Tensor.toRealVector (Tensor.contiguous emb0)
                  val out = RealArray.array (n * k, 0.0)
                  fun iLp i =
                    if i >= n then ()
                    else
                      let
                        val srcBase = i * kEff
                        val dstBase = i * k
                        fun cLp c =
                          if c >= kEff then ()
                          else (RealArray.update (out, dstBase + c, RealVector.sub (embRv, srcBase + c)); cLp (c + 1))
                      in cLp 0; iLp (i + 1) end
                  val () = iLp 0
                in
                  Tensor.fromRealVector ([n, k], RealArray.vector out)
                end
            val dEmb = Tensor.toRealVector (Tensor.contiguous (Tensor.pdist Tensor.DistEuclidean emb))
            val s = rawStress (dRv, dEmb, n)
          in
            {embedding = emb, stress = s, nIter = 0}
          end
      | SmacofMds =>
          let
            val gen0 = Random.fromSeed (#seed cfg)
            val rN = Real.fromInt n
            val invN = 1.0 / rN
            fun runSingle (g : Random.gen) : Tensor.f64 * real * int * Random.gen =
              let
                val (y0, g1) = Tensor.randNormal {mean = 0.0, std = 1.0} [n, k] g
                fun loop (it : int, y : Tensor.f64, prevStress : real) =
                  let
                    val dEmbT = Tensor.pdist Tensor.DistEuclidean y
                    val dEmbRv = Tensor.toRealVector (Tensor.contiguous dEmbT)
                    val dispRv =
                      if #metric cfg then dRv
                      else
                        let
                          val pairs =
                            let
                              fun iLp (i, acc) =
                                if i >= n then acc
                                else
                                  let
                                    fun jLp (j, a) =
                                      if j >= i then a
                                      else
                                        let val idx = i * n + j
                                        in jLp (j + 1, (RealVector.sub (dRv, idx), RealVector.sub (dEmbRv, idx), idx) :: a) end
                                  in iLp (i + 1, jLp (0, acc)) end
                            in iLp (0, []) end
                          val sorted = sortTriplesAsc pairs
                          val pavaIn = List.map (fn (_, de, idx) => (de, idx)) sorted
                          val dHat = pavaNonMetric pavaIn
                          val mPairs = Vector.length dHat
                          val sumSq =
                            let
                              fun lp (r, acc) =
                                if r >= mPairs then acc
                                else let val v = Vector.sub (dHat, r) in lp (r + 1, acc + v * v) end
                            in lp (0, 0.0) end
                          val scale =
                            if sumSq > 1.0e~24 then Math.sqrt (Real.fromInt mPairs / sumSq) else 0.0
                          val outArr = RealArray.array (n * n, 0.0)
                          fun fill (_, []) = ()
                            | fill (r, (_, _, idx) :: rest) =
                                let
                                  val i = idx div n
                                  val j = idx mod n
                                  val v = Vector.sub (dHat, r) * scale
                                in
                                  RealArray.update (outArr, i * n + j, v);
                                  RealArray.update (outArr, j * n + i, v);
                                  fill (r + 1, rest)
                                end
                          val () = fill (0, sorted)
                        in
                          RealArray.vector outArr
                        end
                    val s = rawStress (dispRv, dEmbRv, n)
                  in
                    if it >= #maxIter cfg then (y, s, it)
                    else if it > 0 andalso Real.abs (prevStress - s) / Real.max (1.0, s) <= #eps cfg then (y, s, it)
                    else
                      let
                        val bArr = RealArray.array (n * n, 0.0)
                        val () =
                          let
                            fun iLp i =
                              if i >= n then ()
                              else
                                let
                                  val base = i * n
                                  fun jLp (j, rowSum) =
                                    if j >= n then RealArray.update (bArr, base + i, ~rowSum)
                                    else if i = j then jLp (j + 1, rowSum)
                                    else
                                      let
                                        val dij = RealVector.sub (dEmbRv, base + j)
                                        val bVal = if dij > 1.0e~12 then ~(RealVector.sub (dispRv, base + j) / dij) else 0.0
                                      in
                                        RealArray.update (bArr, base + j, bVal);
                                        jLp (j + 1, rowSum + bVal)
                                      end
                                in jLp (0, 0.0); iLp (i + 1) end
                          in iLp 0 end
                        val bMat = Tensor.fromRealVector ([n, n], RealArray.vector bArr)
                        val yNew = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = invN, a = bMat, b = y, beta = 0.0, c = NONE}
                      in
                        loop (it + 1, yNew, s)
                      end
                  end
                val (yFin, sFin, itFin) = loop (0, y0, Real.posInf)
              in
                (yFin, sFin, itFin, g1)
              end
            fun multiInit (r, g, bestY, bestS, bestIt) =
              if r >= #nInit cfg then {embedding = bestY, stress = bestS, nIter = bestIt}
              else
                let val (y, s, it, gNext) = runSingle g
                in
                  if s < bestS then multiInit (r + 1, gNext, y, s, it)
                  else multiInit (r + 1, gNext, bestY, bestS, bestIt)
                end
          in
            multiInit (0, gen0, Tensor.zeros TensorDtype.f64 [n, k], Real.posInf, 0)
          end
    end

  fun mdsEmbedding (r : mds_result) : Tensor.f64 = #embedding r
  fun mdsStress (r : mds_result) : real = #stress r
  fun mdsNIter (r : mds_result) : int = #nIter r

  (* ---- 10. Isomap (kNN + Dijkstra Shortest Paths + Classical MDS + Nystrom) ---- *)

  fun dijkstraAllPairs (adj : (int * real) list vector, n : int) : RealArray.array =
    let
      val distMat = RealArray.array (n * n, Real.posInf)
      (* Binary min-heap over (dist, node) *)
      val edgeCount = Vector.foldl (fn (lst, acc) => acc + List.length lst) 0 adj
      val cap = Int.max (n * 4 + 16, edgeCount + n + 16)
      val heapDist = RealArray.array (cap, 0.0)
      val heapNode = Array.array (cap, 0)
      fun runSource src =
        let
          val dArr = RealArray.array (n, Real.posInf)
          val () = RealArray.update (dArr, src, 0.0)
          val hSize = ref 1
          val () = (RealArray.update (heapDist, 0, 0.0); Array.update (heapNode, 0, src))
          fun push (d, u) =
            let
              val curCap = RealArray.length heapDist
              val idx = !hSize
            in
              if idx >= curCap then ()
              else
                let
                  val () = hSize := idx + 1
                  fun siftUp i =
                    if i = 0 then (RealArray.update (heapDist, 0, d); Array.update (heapNode, 0, u))
                    else
                      let
                        val par = (i - 1) div 2
                        val pd = RealArray.sub (heapDist, par)
                      in
                        if d < pd then
                          (RealArray.update (heapDist, i, pd);
                           Array.update (heapNode, i, Array.sub (heapNode, par));
                           siftUp par)
                        else
                          (RealArray.update (heapDist, i, d);
                           Array.update (heapNode, i, u))
                      end
                in
                  siftUp idx
                end
            end
          fun pop () =
            let
              val sz = !hSize - 1
              val minD = RealArray.sub (heapDist, 0)
              val minU = Array.sub (heapNode, 0)
              val lastD = RealArray.sub (heapDist, sz)
              val lastU = Array.sub (heapNode, sz)
              val () = hSize := sz
              fun siftDown i =
                let
                  val l = 2 * i + 1
                  val r = l + 1
                in
                  if l >= sz then
                    (RealArray.update (heapDist, i, lastD); Array.update (heapNode, i, lastU))
                  else
                    let
                      val c =
                        if r < sz andalso RealArray.sub (heapDist, r) < RealArray.sub (heapDist, l) then r else l
                      val cd = RealArray.sub (heapDist, c)
                    in
                      if cd < lastD then
                        (RealArray.update (heapDist, i, cd);
                         Array.update (heapNode, i, Array.sub (heapNode, c));
                         siftDown c)
                      else
                        (RealArray.update (heapDist, i, lastD); Array.update (heapNode, i, lastU))
                    end
                end
            in
              if sz > 0 then siftDown 0 else ();
              (minD, minU)
            end
          fun loop () =
            if !hSize = 0 then ()
            else
              let
                val (d, u) = pop ()
              in
                if d > RealArray.sub (dArr, u) then loop ()
                else
                  let
                    fun relax [] = ()
                      | relax ((v, w) :: rest) =
                          let val nd = d + w
                          in
                            if nd < RealArray.sub (dArr, v) then
                              (RealArray.update (dArr, v, nd); push (nd, v))
                            else ();
                            relax rest
                          end
                  in
                    relax (Vector.sub (adj, u));
                    loop ()
                  end
              end
          val () = loop ()
          val base = src * n
          fun copy j = if j >= n then () else (RealArray.update (distMat, base + j, RealArray.sub (dArr, j)); copy (j + 1))
        in
          copy 0
        end
      fun srcLp s = if s >= n then () else (runSource s; srcLp (s + 1))
      val () = srcLp 0
      (* If disconnected, replace any remaining +Inf cleanly with finite bridge or 0.0 *)
      val maxFin =
        let
          fun lp (i, m) =
            if i >= n * n then m
            else let val v = RealArray.sub (distMat, i) in if Real.isFinite v andalso v > m then lp (i + 1, v) else lp (i + 1, m) end
        in lp (0, 1.0) end
      val bridge = if Real.isFinite (2.0 * maxFin) then 2.0 * maxFin else maxFin
      fun fixInf idx =
        if idx >= n * n then ()
        else
          (if not (Real.isFinite (RealArray.sub (distMat, idx))) then RealArray.update (distMat, idx, bridge) else ();
           fixInf (idx + 1))
      val () = fixInf 0
    in
      distMat
    end

  fun extractNonSelfNeighbors (x : Tensor.f64, nnIdx : MlNeighbors.index, n : int, k : int) : int array * RealArray.array =
    let
      val qk = Int.min (n, k + 1)
      val {distances, indices} = MlNeighbors.kneighbors nnIdx {x = MlMatrix.Dense x, nNeighbors = qk}
      val dRv = Tensor.toRealVector (Tensor.contiguous distances)
      val iVec = Tensor.toVector indices
      val nbrIdx = Array.array (n * k, 0)
      val nbrDist = RealArray.array (n * k, 0.0)
      fun rowLp i =
        if i >= n then ()
        else
          let
            val srcBase = i * qk
            val dstBase = i * k
            fun collect (q, cnt) =
              if cnt >= k then ()
              else if q >= qk then ()
              else
                let val j = Int64.toInt (Vector.sub (iVec, srcBase + q))
                in
                  if j = i then collect (q + 1, cnt)
                  else
                    (Array.update (nbrIdx, dstBase + cnt, j);
                     RealArray.update (nbrDist, dstBase + cnt, RealVector.sub (dRv, srcBase + q));
                     collect (q + 1, cnt + 1))
                end
          in
            collect (0, 0);
            rowLp (i + 1)
          end
      val () = rowLp 0
    in
      (nbrIdx, nbrDist)
    end

  fun fitIsomap (cfg : isomap_config) (x : Tensor.f64) : isomap_model =
    let
      val (n, p) = checkDense2d x
      val () = checkQuadraticLimit ("Isomap", n, 16)
      val k = #nNeighbors cfg
      val dOut = #nComponents cfg
      val () = checkPosInt ("Isomap nNeighbors", k)
      val () = checkComponentLimit ("Isomap nComponents", dOut)
      val () =
        if n <= k then
          MlError.fail (MlError.InvalidInput, "Isomap requires nSamples > nNeighbors")
        else if dOut > n then
          MlError.fail (MlError.InvalidConfig, "Isomap nComponents exceeds nSamples")
        else ()
      val xCont = Tensor.contiguous x
      val nnIndex = MlNeighbors.fitIndex {algo = #neighborAlgo cfg, metric = #metric cfg, leafSize = 30} (MlMatrix.Dense xCont)
      val (nbrIdx, nbrDist) = extractNonSelfNeighbors (xCont, nnIndex, n, k)
      val adjArr = Array.array (n, [] : (int * real) list)
      val () =
        let
          fun rowLp i =
            if i >= n then ()
            else
              let
                val base = i * k
                fun colLp r =
                  if r >= k then ()
                  else
                    let
                      val j = Array.sub (nbrIdx, base + r)
                      val w = RealArray.sub (nbrDist, base + r)
                    in
                      Array.update (adjArr, i, (j, w) :: Array.sub (adjArr, i));
                      Array.update (adjArr, j, (i, w) :: Array.sub (adjArr, j));
                      colLp (r + 1)
                    end
              in colLp 0; rowLp (i + 1) end
        in rowLp 0 end
      val dGraphArr = dijkstraAllPairs (Array.vector adjArr, n)
      val dGraphRv = RealArray.vector dGraphArr
      val dGraphMat = Tensor.fromRealVector ([n, n], dGraphRv)
      val (emb, colMeans, grandMean, topEv, topVec) = classicalMdsFromDist (dGraphRv, n, dOut)
      (* Reconstruction error = ||K_c - Y Y^T||_F / n *)
      val recErr =
        let
          val d2 = RealVector.tabulate (n * n, fn idx => let val v = RealVector.sub (dGraphRv, idx) in v * v end)
          val yyT = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = emb, b = emb, beta = 0.0, c = NONE}
          val yyTRv = Tensor.toRealVector (Tensor.contiguous yyT)
          fun iLp (i, acc) =
            if i >= n then Math.sqrt acc / Real.fromInt n
            else
              let
                val base = i * n
                val rm = RealVector.sub (colMeans, i)
                fun jLp (j, a) =
                  if j >= n then a
                  else
                    let
                      val kc = ~0.5 * (RealVector.sub (d2, base + j) - rm - RealVector.sub (colMeans, j) + grandMean)
                      val diff = kc - RealVector.sub (yyTRv, base + j)
                    in jLp (j + 1, a + diff * diff) end
              in iLp (i + 1, jLp (0, acc)) end
        in iLp (0, 0.0) end
    in
      {
        embedding = emb,
        distMatrix = dGraphMat,
        reconstructionError = recErr,
        nNeighbors = k,
        nComponents = dOut,
        nFeatures = p,
        nnIndex = nnIndex,
        colMeansTrain = colMeans,
        grandMeanTrain = grandMean,
        eigenvalues = topEv,
        eigenvectors = topVec
      }
    end

  fun transformIsomap (m : isomap_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (nNew, _) = checkFeatureMatch (#nFeatures m, x)
      val xCont = Tensor.contiguous x
      val k = #nNeighbors m
      val dOut = #nComponents m
      val nTrain = Tensor.dim (#distMatrix m, 0)
      val {distances, indices} = MlNeighbors.kneighbors (#nnIndex m) {x = MlMatrix.Dense xCont, nNeighbors = k}
      val qDistRv = Tensor.toRealVector (Tensor.contiguous distances)
      val qIdxVec = Tensor.toVector indices
      val dTrainRv = Tensor.toRealVector (#distMatrix m)
      val colMeans = #colMeansTrain m
      val grandMean = #grandMeanTrain m
      val evRv = Tensor.toRealVector (#eigenvalues m)
      val vecRv = Tensor.toRealVector (#eigenvectors m)
      val outArr = RealArray.array (nNew * dOut, 0.0)
      val invN = 1.0 / Real.fromInt nTrain
      val () =
        let
          fun qLp q =
            if q >= nNew then ()
            else
              let
                val qBase = q * k
                val dGeo2 = RealArray.array (nTrain, 0.0)
                val sumGeo2Ref = ref 0.0
                fun jLp j =
                  if j >= nTrain then ()
                  else
                    let
                      fun minNbr (r, bestD) =
                        if r >= k then bestD
                        else
                          let
                            val nbr = Int64.toInt (Vector.sub (qIdxVec, qBase + r))
                            val d = RealVector.sub (qDistRv, qBase + r) + RealVector.sub (dTrainRv, nbr * nTrain + j)
                          in minNbr (r + 1, Real.min (bestD, d)) end
                      val dg = minNbr (0, Real.posInf)
                      val dg2 = dg * dg
                    in
                      RealArray.update (dGeo2, j, dg2);
                      sumGeo2Ref := !sumGeo2Ref + dg2;
                      jLp (j + 1)
                    end
                val () = jLp 0
                val rowMean = !sumGeo2Ref * invN
                fun cLp c =
                  if c >= dOut then ()
                  else
                    let
                      val lam = RealVector.sub (evRv, c)
                    in
                      if lam > 1.0e~12 then
                        let
                          val invSqrtLam = 1.0 / Math.sqrt lam
                          fun dot (j, acc) =
                            if j >= nTrain then acc
                            else
                              let
                                val kc = ~0.5 * (RealArray.sub (dGeo2, j) - rowMean - RealVector.sub (colMeans, j) + grandMean)
                              in dot (j + 1, acc + kc * RealVector.sub (vecRv, j * dOut + c)) end
                        in
                          RealArray.update (outArr, q * dOut + c, dot (0, 0.0) * invSqrtLam)
                        end
                      else
                        RealArray.update (outArr, q * dOut + c, 0.0);
                      cLp (c + 1)
                    end
              in
                cLp 0;
                qLp (q + 1)
              end
        in qLp 0 end
    in
      Tensor.fromRealVector ([nNew, dOut], RealArray.vector outArr)
    end

  fun isomapEmbedding (m : isomap_model) : Tensor.f64 = #embedding m
  fun isomapInfo (m : isomap_model) = {
    embedding = #embedding m,
    distMatrix = #distMatrix m,
    reconstructionError = #reconstructionError m
  }

  (* ---- 11. Locally Linear Embedding (LLE) ---- *)

  fun solveLocalWeights (
      xQueryRow : RealVector.vector,
      xTrainRv : RealVector.vector,
      nbrs : int vector,
      k : int,
      p : int,
      reg : real
    ) : RealVector.vector =
    let
      (* Z[r, j] = X_train[nbr_r, j] - x_query[j] *)
      val zArr = RealArray.array (k * p, 0.0)
      val () =
        let
          fun rLp r =
            if r >= k then ()
            else
              let
                val tBase = Vector.sub (nbrs, r) * p
                val zBase = r * p
                fun jLp j =
                  if j >= p then ()
                  else (RealArray.update (zArr, zBase + j, RealVector.sub (xTrainRv, tBase + j) - RealVector.sub (xQueryRow, j)); jLp (j + 1))
              in jLp 0; rLp (r + 1) end
        in rLp 0 end
      val zMat = Tensor.fromRealVector ([k, p], RealArray.vector zArr)
      val cMat = Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = zMat, b = zMat, beta = 0.0, c = NONE}
      val cRv = Tensor.toRealVector (Tensor.contiguous cMat)
      val tr =
        let fun lp (r, acc) = if r >= k then acc else lp (r + 1, acc + RealVector.sub (cRv, r * k + r))
        in lp (0, 0.0) end
      val regEff = if tr > 0.0 then reg * tr else reg
      val cRegArr = RealArray.tabulate (k * k, fn idx =>
        let val r = idx div k val c = idx mod k
        in if r = c then RealVector.sub (cRv, idx) + regEff else RealVector.sub (cRv, idx) end)
      val cReg = Tensor.fromRealVector ([k, k], RealArray.vector cRegArr)
      val ones = Tensor.ones TensorDtype.f64 [k, 1]
      val wRaw =
        (Lapack.solve (cReg, ones))
        handle _ => #solution (Lapack.lstsq {rcond = NONE} (cReg, ones))
      val wRv = Tensor.toRealVector (Tensor.contiguous wRaw)
      val wSum =
        let fun lp (r, acc) = if r >= k then acc else lp (r + 1, acc + RealVector.sub (wRv, r))
        in lp (0, 0.0) end
    in
      if Real.abs wSum > 1.0e~12 then
        RealVector.tabulate (k, fn r => RealVector.sub (wRv, r) / wSum)
      else
        RealVector.tabulate (k, fn _ => 1.0 / Real.fromInt k)
    end

  fun fitLle (cfg : lle_config) (x : Tensor.f64) : lle_model =
    let
      val (n, p) = checkDense2d x
      val () = checkQuadraticLimit ("Lle", n, 16)
      val k = #nNeighbors cfg
      val dOut = #nComponents cfg
      val () = checkPosInt ("Lle nNeighbors", k)
      val () = checkComponentLimit ("Lle nComponents", dOut)
      val () = checkNonNegReal ("Lle reg", #reg cfg)
      val () =
        if n <= k then
          MlError.fail (MlError.InvalidInput, "Lle requires nSamples > nNeighbors")
        else if dOut >= n then
          MlError.fail (MlError.InvalidConfig, "Lle nComponents must be < nSamples")
        else ()
      val xCont = Tensor.contiguous x
      val xRv = Tensor.toRealVector xCont
      val nnIndex = MlNeighbors.fitIndex {algo = #neighborAlgo cfg, metric = MlNeighbors.MetricEuclidean, leafSize = 30} (MlMatrix.Dense xCont)
      val (nbrIdx, _) = extractNonSelfNeighbors (xCont, nnIndex, n, k)
      (* Form I - W : [n, n] *)
      val imwArr = RealArray.array (n * n, 0.0)
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else
              let
                val xRow = RealVector.tabulate (p, fn j => RealVector.sub (xRv, i * p + j))
                val nbrs = Vector.tabulate (k, fn r => Array.sub (nbrIdx, i * k + r))
                val wVec = solveLocalWeights (xRow, xRv, nbrs, k, p, #reg cfg)
                val base = i * n
                val () = RealArray.update (imwArr, base + i, 1.0)
                fun rLp r =
                  if r >= k then ()
                  else
                    let val j = Vector.sub (nbrs, r)
                    in RealArray.update (imwArr, base + j, RealArray.sub (imwArr, base + j) - RealVector.sub (wVec, r)); rLp (r + 1) end
              in rLp 0; iLp (i + 1) end
        in iLp 0 end
      val imw = Tensor.fromRealVector ([n, n], RealArray.vector imwArr)
      val mMat = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = imw, b = imw, beta = 0.0, c = NONE}
      val mRv = Tensor.toRealVector (Tensor.contiguous mMat)
      val mSym = symmetrizeSquare (RealArray.tabulate (n * n, fn idx => RealVector.sub (mRv, idx)), n)
      val {values = evVals, vectors = evVecs} = Lapack.eigh {uplo = Lapack.Lower} mSym
      val evRv = Tensor.toRealVector evVals
      val vecRv = Tensor.toRealVector evVecs
      val embArr = RealArray.array (n * dOut, 0.0)
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else
              let
                val srcBase = i * n
                val dstBase = i * dOut
                fun cLp c =
                  if c >= dOut then ()
                  else (RealArray.update (embArr, dstBase + c, RealVector.sub (vecRv, srcBase + c + 1)); cLp (c + 1))
              in cLp 0; iLp (i + 1) end
        in iLp 0 end
      val recErr =
        let
          fun lp (c, acc) =
            if c >= dOut then Real.max (0.0, acc)
            else lp (c + 1, acc + RealVector.sub (evRv, c + 1))
        in lp (0, 0.0) end
    in
      {
        embedding = Tensor.fromRealVector ([n, dOut], RealArray.vector embArr),
        reconstructionError = recErr,
        nNeighbors = k,
        nComponents = dOut,
        nFeatures = p,
        reg = #reg cfg,
        xTrain = xCont,
        nnIndex = nnIndex
      }
    end

  fun transformLle (m : lle_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (nNew, p) = checkFeatureMatch (#nFeatures m, x)
      val xCont = Tensor.contiguous x
      val xNewRv = Tensor.toRealVector xCont
      val xTrainRv = Tensor.toRealVector (#xTrain m)
      val yTrainRv = Tensor.toRealVector (Tensor.contiguous (#embedding m))
      val k = #nNeighbors m
      val dOut = #nComponents m
      val {indices, ...} = MlNeighbors.kneighbors (#nnIndex m) {x = MlMatrix.Dense xCont, nNeighbors = k}
      val idxVec = Tensor.toVector indices
      val outArr = RealArray.array (nNew * dOut, 0.0)
      val () =
        let
          fun qLp q =
            if q >= nNew then ()
            else
              let
                val xRow = RealVector.tabulate (p, fn j => RealVector.sub (xNewRv, q * p + j))
                val nbrs = Vector.tabulate (k, fn r => Int64.toInt (Vector.sub (idxVec, q * k + r)))
                val wVec = solveLocalWeights (xRow, xTrainRv, nbrs, k, p, #reg m)
                val outBase = q * dOut
                fun rLp r =
                  if r >= k then ()
                  else
                    let
                      val wr = RealVector.sub (wVec, r)
                      val yBase = Vector.sub (nbrs, r) * dOut
                      fun cLp c =
                        if c >= dOut then ()
                        else
                          (RealArray.update (outArr, outBase + c,
                             RealArray.sub (outArr, outBase + c) + wr * RealVector.sub (yTrainRv, yBase + c));
                           cLp (c + 1))
                    in cLp 0; rLp (r + 1) end
              in rLp 0; qLp (q + 1) end
        in qLp 0 end
    in
      Tensor.fromRealVector ([nNew, dOut], RealArray.vector outArr)
    end

  fun lleEmbedding (m : lle_model) : Tensor.f64 = #embedding m
  fun lleReconstructionError (m : lle_model) : real = #reconstructionError m

  (* ---- 12. Spectral Embedding ---- *)

  fun buildGraphLaplacian (wMat0 : SparseMat.f64, n : int) : SparseMat.f64 * RealVector.vector =
    let
      val wMat = SparseMat.toCsr wMat0
      val deg = RealArray.array (n, 0.0)
      val rp = SparseMat.rowPtr wMat
      val ci = SparseMat.colIdx wMat
      val vs = SparseMat.valuesReal wMat
      val () =
        let
          fun rowSum i =
            if i >= n then ()
            else
              let
                val s = Vector.sub (rp, i)
                val e = Vector.sub (rp, i + 1)
                fun lp (p, acc) = if p >= e then acc else lp (p + 1, acc + RealVector.sub (vs, p))
              in RealArray.update (deg, i, lp (s, 0.0)); rowSum (i + 1) end
        in rowSum 0 end
      val invSqrtD = RealVector.tabulate (n, fn i =>
        let val d = RealArray.sub (deg, i)
        in if d <= 1.0e~12 then 0.0 else 1.0 / Math.sqrt d end)
      val lapTriplets =
        let
          fun rowLp (i, acc) =
            if i >= n then acc
            else
              let
                val s = Vector.sub (rp, i)
                val e = Vector.sub (rp, i + 1)
                val di = RealVector.sub (invSqrtD, i)
                val diagAcc = (i, i, 1.0) :: acc
                fun colLp (p, a) =
                  if p >= e then a
                  else
                    let val j = Vector.sub (ci, p)
                    in
                      if j <= i then colLp (p + 1, a)
                      else
                        let val v = ~(RealVector.sub (vs, p) * di * RealVector.sub (invSqrtD, j))
                        in colLp (p + 1, (i, j, v) :: (j, i, v) :: a) end
                    end
              in rowLp (i + 1, colLp (s, diagAcc)) end
        in rowLp (0, []) end
    in
      (SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = lapTriplets}, invSqrtD)
    end

  fun fitSpectralEmbedding (cfg : spectral_embed_config) (x : Tensor.f64) : spectral_embed_result =
    let
      val (n, p) = checkDense2d x
      val dOut = #nComponents cfg
      val () = checkComponentLimit ("SpectralEmbedding nComponents", dOut)
      val () =
        if dOut + 1 > n then
          MlError.fail (MlError.InvalidConfig, "SpectralEmbedding requires nSamples >= nComponents + 1")
        else ()
      val xCont = Tensor.contiguous x
      val wMat =
        case #affinity cfg of
          RbfEmbed =>
            let
              val () = checkQuadraticLimit ("SpectralEmbedding RbfEmbed", n, 16)
              val gamma =
                case #gamma cfg of
                  NONE => 1.0 / Real.fromInt p
                | SOME g => (checkPosReal ("SpectralEmbedding gamma", g); g)
              val d2 = Tensor.pdist Tensor.DistSqEuclidean xCont
              val d2v = Tensor.toRealVector (Tensor.contiguous d2)
              fun buildI (i, acc) =
                if i >= n then acc
                else
                  let
                    fun buildJ (j, a) =
                      if j >= i then a
                      else
                        let val w = Math.exp (~gamma * RealVector.sub (d2v, i * n + j))
                        in
                          if w > 1.0e~15 then buildJ (j + 1, (i, j, w) :: (j, i, w) :: a)
                          else buildJ (j + 1, a)
                        end
                  in buildI (i + 1, buildJ (0, acc)) end
            in
              SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = buildI (0, [])}
            end
        | NearestNeighborsEmbed =>
            let
              val nn =
                case #nNeighbors cfg of
                  NONE => Int.max (2, Int.min (n - 1, n div 10 + 1))
                | SOME m => (checkPosInt ("SpectralEmbedding nNeighbors", m); Int.min (n, m))
              val idx = MlNeighbors.fitIndex {algo = MlNeighbors.AutoAlgo, metric = MlNeighbors.MetricEuclidean, leafSize = 30}
                          (MlMatrix.Dense xCont)
              val g = MlNeighbors.kneighborsGraph idx {x = MlMatrix.Dense xCont, nNeighbors = nn, mode = "connectivity"}
              val rp = SparseMat.rowPtr g
              val ci = SparseMat.colIdx g
              val vs = SparseMat.valuesReal g
              fun symmRow (i, acc) =
                if i >= n then acc
                else
                  let
                    val s = Vector.sub (rp, i)
                    val e = Vector.sub (rp, i + 1)
                    fun lp (pos, a) =
                      if pos >= e then a
                      else
                        let val j = Vector.sub (ci, pos)
                        in
                          if i = j then lp (pos + 1, a)
                          else
                            let val v = 0.5 * RealVector.sub (vs, pos)
                            in lp (pos + 1, (i, j, v) :: (j, i, v) :: a) end
                        end
                  in symmRow (i + 1, lp (s, acc)) end
            in
              SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = symmRow (0, [])}
            end
      val (lapMat, invSqrtD) = buildGraphLaplacian (wMat, n)
      val embArr = RealArray.array (n * dOut, 0.0)
      val () =
        if n <= 250 then
          let
            val lapDense = SparseMat.toTensor lapMat
            val {vectors, ...} = Lapack.eigh {uplo = Lapack.Lower} lapDense
            val vecRv = Tensor.toRealVector (Tensor.contiguous vectors)
            fun iLp i =
              if i >= n then ()
              else
                let
                  val di = RealVector.sub (invSqrtD, i)
                  val srcBase = i * n
                  val dstBase = i * dOut
                  fun cLp c =
                    if c >= dOut then ()
                    else (RealArray.update (embArr, dstBase + c, RealVector.sub (vecRv, srcBase + c + 1) * di); cLp (c + 1))
                in cLp 0; iLp (i + 1) end
          in iLp 0 end
        else
          let
            val eig =
              (SparseEigen.eigsh {
                k = dOut + 1, which = SparseEigen.SmallestAlg, tol = 1.0e~8,
                maxIter = Int.max (500, 20 * n), ncv = NONE,
                mode = SparseEigen.ModeRegular, seed = #seed cfg
              } {a = lapMat, b = NONE})
              handle SparseError.SparseError {message, ...} =>
                MlError.fail (MlError.ConvergenceFailure,
                  "SpectralEmbedding eigsh failed: " ^ message)
            val vals = Tensor.toVector (#values eig)
            val vecsRv = Tensor.toRealVector (Tensor.contiguous (#vectors eig))
            val dCols = dOut + 1
            val order = List.map #2 (sortByKeyAsc (List.tabulate (Vector.length vals, fn c => (Vector.sub (vals, c), c))))
            val cols = List.drop (order, 1)
            fun iLp i =
              if i >= n then ()
              else
                let
                  val di = RealVector.sub (invSqrtD, i)
                  val dstBase = i * dOut
                  fun cLp (_, []) = ()
                    | cLp (c, colIdx :: rest) =
                        if c >= dOut then ()
                        else
                          (RealArray.update (embArr, dstBase + c, RealVector.sub (vecsRv, i * dCols + colIdx) * di);
                           cLp (c + 1, rest))
                in cLp (0, cols); iLp (i + 1) end
          in iLp 0 end
    in
      {
        embedding = Tensor.fromRealVector ([n, dOut], RealArray.vector embArr),
        affinityMatrix = wMat
      }
    end

  fun spectralEmbedding (r : spectral_embed_result) : Tensor.f64 = #embedding r
  fun spectralEmbedAffinity (r : spectral_embed_result) : SparseMat.f64 = #affinityMatrix r

  (* ---- 13. t-SNE (Exact + Barnes-Hut Quadtree/Octree) ---- *)

  fun perplexityBinarySearch (d2List : real list, targetEntropy : real) : real list =
    let
      fun evalBeta (beta : real) : real * real list =
        let
          val minD2 = List.foldl Real.min (hd d2List) d2List
          val exps = List.map (fn d2 => Math.exp (~beta * (d2 - minD2))) d2List
          val sumExp = List.foldl op+ 0.0 exps
        in
          if sumExp <= 1.0e~300 then
            let val u = 1.0 / Real.fromInt (List.length d2List)
            in (Math.ln (Real.fromInt (List.length d2List)), List.map (fn _ => u) d2List) end
          else
            let
              val probs = List.map (fn e => e / sumExp) exps
              fun hAcc ([], [], s) = s
                | hAcc (p :: ps, d2 :: ds, s) = hAcc (ps, ds, s + p * d2)
                | hAcc (_, _, s) = s
              val h = Math.ln sumExp + beta * (hAcc (probs, d2List, 0.0) - minD2)
            in
              (h, probs)
            end
        end
      fun search (it, beta, betaMin, betaMax) =
        let
          val (h, probs) = evalBeta beta
          val hDiff = h - targetEntropy
        in
          if Real.abs hDiff < 1.0e~5 orelse it >= 50 then probs
          else if hDiff > 0.0 then
            let val bMax = betaMax
                val bNext = if Real.isFinite bMax then 0.5 * (beta + bMax) else beta * 2.0
            in search (it + 1, bNext, beta, bMax) end
          else
            let val bMin = betaMin
                val bNext = if bMin > 0.0 then 0.5 * (beta + bMin) else beta * 0.5
            in search (it + 1, bNext, bMin, beta) end
        end
    in
      search (0, 1.0, 0.0, Real.posInf)
    end

  (* Barnes-Hut 2^d spatial tree (2-D quadtree / 3-D octree / 1-D binary tree) *)
  datatype bh_node =
      BhEmpty
    | BhLeaf of {mass : real, com : RealVector.vector, idxs : int list}
    | BhInternal of {
        center : RealVector.vector,
        halfWidth : real,
        mass : real,
        com : RealVector.vector,
        children : bh_node vector
      }

  fun buildBhTree (yRv : RealVector.vector, n : int, d : int) : bh_node =
    let
      val nChildren = Word.toInt (Word.<< (0w1, Word.fromInt d))
      val minCoords = RealArray.array (d, Real.posInf)
      val maxCoords = RealArray.array (d, Real.negInf)
      val () =
        let
          fun iLp i =
            if i >= n then ()
            else
              let
                val base = i * d
                fun cLp c =
                  if c >= d then ()
                  else
                    let val v = RealVector.sub (yRv, base + c)
                    in
                      if v < RealArray.sub (minCoords, c) then RealArray.update (minCoords, c, v) else ();
                      if v > RealArray.sub (maxCoords, c) then RealArray.update (maxCoords, c, v) else ();
                      cLp (c + 1)
                    end
              in cLp 0; iLp (i + 1) end
        in iLp 0 end
      val rootCenter = RealVector.tabulate (d, fn c => 0.5 * (RealArray.sub (minCoords, c) + RealArray.sub (maxCoords, c)))
      val rootHalfWidth =
        let
          fun lp (c, hw) =
            if c >= d then hw + 1.0e~5
            else lp (c + 1, Real.max (hw, 0.5 * (RealArray.sub (maxCoords, c) - RealArray.sub (minCoords, c))))
        in lp (0, 0.0) end
      fun pointOf idx = RealVector.tabulate (d, fn c => RealVector.sub (yRv, idx * d + c))
      fun childOctant (pt : RealVector.vector, center : RealVector.vector) : int =
        let
          fun lp (c, bit, acc) =
            if c >= d then acc
            else
              let val b = if RealVector.sub (pt, c) >= RealVector.sub (center, c) then bit else 0
              in lp (c + 1, bit * 2, acc + b) end
        in lp (0, 1, 0) end
      fun childCenter (center : RealVector.vector, hw : real, oct : int) : RealVector.vector =
        let val q = 0.5 * hw
        in
          RealVector.tabulate (d, fn c =>
            let val bit = Word.andb (Word.>> (Word.fromInt oct, Word.fromInt c), 0w1)
            in RealVector.sub (center, c) + (if bit = 0w1 then q else ~q) end)
        end
      fun buildSub (pts : int list, center : RealVector.vector, hw : real, depth : int) : bh_node =
        case pts of
          [] => BhEmpty
        | [idx] => BhLeaf {mass = 1.0, com = pointOf idx, idxs = [idx]}
        | first :: _ =>
            let
              val fBase = first * d
              fun maxSpread ([], ms) = ms
                | maxSpread (idx :: rest, ms) =
                    let
                      val b = idx * d
                      fun cLp (c, m) =
                        if c >= d then m
                        else
                          let val diff = Real.abs (RealVector.sub (yRv, b + c) - RealVector.sub (yRv, fBase + c))
                          in cLp (c + 1, Real.max (m, diff)) end
                    in
                      maxSpread (rest, cLp (0, ms))
                    end
              val spread = maxSpread (pts, 0.0)
            in
              if depth >= 45 orelse hw <= 1.0e~10 orelse spread <= 1.0e~12 * Real.max (1.0, hw) then
                let
                  val cnt = Real.fromInt (List.length pts)
                  val sumArr = RealArray.array (d, 0.0)
                  val () = List.app (fn idx =>
                    let val base = idx * d
                        fun cLp c = if c >= d then () else (RealArray.update (sumArr, c, RealArray.sub (sumArr, c) + RealVector.sub (yRv, base + c)); cLp (c + 1))
                    in cLp 0 end) pts
                  val com = RealVector.tabulate (d, fn c => RealArray.sub (sumArr, c) / cnt)
                in
                  BhLeaf {mass = cnt, com = com, idxs = pts}
                end
              else
                let
                  val buckets = Array.array (nChildren, [] : int list)
                  val () = List.app (fn idx =>
                    let
                      val pt = pointOf idx
                      val oct = childOctant (pt, center)
                    in
                      Array.update (buckets, oct, idx :: Array.sub (buckets, oct))
                    end) pts
                  val childNodes = Vector.tabulate (nChildren, fn oct =>
                    buildSub (Array.sub (buckets, oct), childCenter (center, hw, oct), 0.5 * hw, depth + 1))
                  val massRef = ref 0.0
                  val comArr = RealArray.array (d, 0.0)
                  val () = Vector.app (fn ch =>
                    case ch of
                      BhEmpty => ()
                    | BhLeaf {mass, com, ...} =>
                        (massRef := !massRef + mass;
                         let fun cLp c = if c >= d then () else (RealArray.update (comArr, c, RealArray.sub (comArr, c) + mass * RealVector.sub (com, c)); cLp (c + 1))
                         in cLp 0 end)
                    | BhInternal {mass, com, ...} =>
                        (massRef := !massRef + mass;
                         let fun cLp c = if c >= d then () else (RealArray.update (comArr, c, RealArray.sub (comArr, c) + mass * RealVector.sub (com, c)); cLp (c + 1))
                         in cLp 0 end)) childNodes
                  val totM = !massRef
                  val com = RealVector.tabulate (d, fn c => RealArray.sub (comArr, c) / totM)
                in
                  BhInternal {center = center, halfWidth = hw, mass = totM, com = com, children = childNodes}
                end
            end
      val allPts = List.tabulate (n, fn i => i)
    in
      buildSub (allPts, rootCenter, rootHalfWidth, 0)
    end

  fun bhRepulsiveForce (root : bh_node, yRv : RealVector.vector, n : int, d : int, theta2 : real) : RealArray.array * real =
    let
      val repArr = RealArray.array (n * d, 0.0)
      val zSumRef = ref 0.0
      fun pointLoop i =
        if i >= n then ()
        else
          let
            val base = i * d
            val zLocRef = ref 0.0
            val fLoc = RealArray.array (d, 0.0)
            fun traverse node =
              case node of
                BhEmpty => ()
              | BhLeaf {mass, com, idxs} =>
                  let
                    val containsSelf = List.exists (fn j => j = i) idxs
                    val effMass = if containsSelf then mass - 1.0 else mass
                  in
                    if effMass <= 0.0 then ()
                    else
                      let
                        fun distLp (c, acc) =
                          if c >= d then acc
                          else let val df = RealVector.sub (yRv, base + c) - RealVector.sub (com, c) in distLp (c + 1, acc + df * df) end
                        val dist2 = distLp (0, 0.0)
                        val qij = 1.0 / (1.0 + dist2)
                        val mult = effMass * qij * qij
                        fun fLp c =
                          if c >= d then ()
                          else
                            (RealArray.update (fLoc, c, RealArray.sub (fLoc, c) + mult * (RealVector.sub (yRv, base + c) - RealVector.sub (com, c)));
                             fLp (c + 1))
                      in
                        zLocRef := !zLocRef + effMass * qij;
                        fLp 0
                      end
                  end
              | BhInternal {halfWidth, mass, com, children, ...} =>
                  let
                    fun distLp (c, acc) =
                      if c >= d then acc
                      else let val df = RealVector.sub (yRv, base + c) - RealVector.sub (com, c) in distLp (c + 1, acc + df * df) end
                    val dist2 = distLp (0, 0.0)
                    val s = 2.0 * halfWidth
                  in
                    if s * s < theta2 * dist2 then
                      let
                        val qij = 1.0 / (1.0 + dist2)
                        val mult = mass * qij * qij
                        fun fLp c =
                          if c >= d then ()
                          else
                            (RealArray.update (fLoc, c, RealArray.sub (fLoc, c) + mult * (RealVector.sub (yRv, base + c) - RealVector.sub (com, c)));
                             fLp (c + 1))
                      in
                        zLocRef := !zLocRef + mass * qij;
                        fLp 0
                      end
                    else
                      Vector.app traverse children
                  end
            val () = traverse root
            val () = zSumRef := !zSumRef + !zLocRef
            fun copyF c = if c >= d then () else (RealArray.update (repArr, base + c, RealArray.sub (fLoc, c)); copyF (c + 1))
          in
            copyF 0;
            pointLoop (i + 1)
          end
      val () = pointLoop 0
    in
      (repArr, Real.max (1.0e~12, !zSumRef))
    end

  fun fitTsne (cfg : tsne_config) (x : Tensor.f64) : tsne_result =
    let
      val (n, p) = checkDense2d x
      val d = #nComponents cfg
      val () = checkComponentLimit ("Tsne nComponents", d)
      val () = checkIterLimit ("Tsne nIter", #nIter cfg)
      val () = checkPosReal ("Tsne perplexity", #perplexity cfg)
      val () = checkPosReal ("Tsne earlyExaggeration", #earlyExaggeration cfg)
      val () = checkPosReal ("Tsne learningRate", #learningRate cfg)
      val () = checkPosReal ("Tsne angle", #angle cfg)
      val () =
        if n < 2 then
          MlError.fail (MlError.InvalidInput, "Tsne requires at least 2 samples")
        else if #perplexity cfg >= Real.fromInt n then
          MlError.fail (MlError.InvalidConfig, "Tsne perplexity must be < nSamples")
        else if #angle cfg > 1.0 then
          MlError.fail (MlError.InvalidConfig, "Tsne angle must be in (0, 1]")
        else if #method cfg = BarnesHutTsne andalso (d < 1 orelse d > 3) then
          MlError.fail (MlError.InvalidConfig, "BarnesHutTsne supports nComponents in 1..3")
        else if #init cfg <> "pca" andalso #init cfg <> "random" then
          MlError.fail (MlError.InvalidConfig, "Tsne init must be \"pca\" or \"random\"")
        else ()
      val xCont = Tensor.contiguous x
      val targetH = Math.ln (#perplexity cfg)
      val inv2N = 1.0 / (2.0 * Real.fromInt n)
      (* Build symmetric P matrix (dense for ExactTsne, sparse CSR for BarnesHutTsne) *)
      val (pDenseOpt, pSparseOpt) =
        case #method cfg of
          ExactTsne =>
            let
              val () = checkQuadraticLimit ("Tsne ExactTsne", n, 16)
              val d2 = Tensor.pdist Tensor.DistSqEuclidean xCont
              val d2Rv = Tensor.toRealVector (Tensor.contiguous d2)
              val pDir = RealArray.array (n * n, 0.0)
              fun rowLp i =
                if i >= n then ()
                else
                  let
                    val base = i * n
                    val d2List = List.filter (fn (j, _) => j <> i) (List.tabulate (n, fn j => (j, RealVector.sub (d2Rv, base + j))))
                    val probs = perplexityBinarySearch (List.map #2 d2List, targetH)
                    fun store ([], []) = ()
                      | store ((j, _) :: js, pr :: ps) = (RealArray.update (pDir, base + j, pr); store (js, ps))
                      | store _ = ()
                  in
                    store (d2List, probs);
                    rowLp (i + 1)
                  end
              val () = rowLp 0
              val pSym = RealArray.array (n * n, 0.0)
              fun symI i =
                if i >= n then ()
                else
                  let
                    fun symJ j =
                      if j >= i then ()
                      else
                        let
                          val v = Real.max (1.0e~12, (RealArray.sub (pDir, i * n + j) + RealArray.sub (pDir, j * n + i)) * inv2N)
                        in
                          RealArray.update (pSym, i * n + j, v);
                          RealArray.update (pSym, j * n + i, v);
                          symJ (j + 1)
                        end
                  in symJ 0; symI (i + 1) end
              val () = symI 0
            in
              (SOME (RealArray.vector pSym), NONE)
            end
        | BarnesHutTsne =>
            let
              val kEff = Int.min (n - 1, Int.max (1, Real.round (3.0 * #perplexity cfg)))
              val nnIdx = MlNeighbors.fitIndex {algo = MlNeighbors.AutoAlgo, metric = MlNeighbors.MetricEuclidean, leafSize = 30}
                            (MlMatrix.Dense xCont)
              val (nbrIdx, nbrDist) = extractNonSelfNeighbors (xCont, nnIdx, n, kEff)
              fun rowTriplets (i, acc) =
                if i >= n then acc
                else
                  let
                    val base = i * kEff
                    val d2List = List.tabulate (kEff, fn r =>
                      let val d = RealArray.sub (nbrDist, base + r) in d * d end)
                    val probs = perplexityBinarySearch (d2List, targetH)
                    fun collect (_, [], a) = a
                      | collect (r, pr :: ps, a) =
                          let val j = Array.sub (nbrIdx, base + r)
                              val v = Real.max (1.0e~12, pr * inv2N)
                          in collect (r + 1, ps, (i, j, v) :: (j, i, v) :: a) end
                  in
                    rowTriplets (i + 1, collect (0, probs, acc))
                  end
              val pMat = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = rowTriplets (0, [])}
            in
              (NONE, SOME pMat)
            end
      (* Initial embedding Y [n, d] *)
      val yInitRv =
        if #init cfg = "pca" andalso d <= Int.min (n, p) then
          let
            val pcaM = fitPca {nComponents = SOME d, svdSolver = AutoSvd, whiten = false, iteratedPower = 2, seed = #seed cfg} xCont
            val z = transformPca pcaM xCont
            val zRv = Tensor.toRealVector (Tensor.contiguous z)
            val stdCol0 =
              let
                fun lp (i, s1, s2) =
                  if i >= n then
                    let val m = s1 / Real.fromInt n
                    in Math.sqrt (Real.max (1.0e~12, s2 / Real.fromInt n - m * m)) end
                  else let val v = RealVector.sub (zRv, i * d) in lp (i + 1, s1 + v, s2 + v * v) end
              in lp (0, 0.0, 0.0) end
            val scale = 1.0e~4 / stdCol0
          in
            RealVector.map (fn v => v * scale) zRv
          end
        else
          let
            val (y0, _) = Tensor.randNormal {mean = 0.0, std = 1.0e~4} [n, d] (Random.fromSeed (#seed cfg))
          in
            Tensor.toRealVector y0
          end
      val yArr = RealArray.tabulate (n * d, fn idx => RealVector.sub (yInitRv, idx))
      val dyArr = RealArray.array (n * d, 0.0)
      val gainArr = RealArray.array (n * d, 1.0)
      val gradArr = RealArray.array (n * d, 0.0)
      val exagEnd = Int.min (250, #nIter cfg div 4)
      val theta2 = (#angle cfg) * (#angle cfg)

      fun computeGrad (exag : real) : unit =
        let
          val yRv = RealArray.vector yArr
          fun zeroG idx = if idx >= n * d then () else (RealArray.update (gradArr, idx, 0.0); zeroG (idx + 1))
          val () = zeroG 0
        in
          case (pDenseOpt, pSparseOpt) of
            (SOME pRv, _) =>
              let
                val qArr = RealArray.array (n * n, 0.0)
                val zRef = ref 0.0
                fun iLp i =
                  if i >= n then ()
                  else
                    let
                      val baseI = i * d
                      fun jLp j =
                        if j >= i then ()
                        else
                          let
                            val baseJ = j * d
                            fun d2Lp (c, acc) =
                              if c >= d then acc
                              else let val df = RealVector.sub (yRv, baseI + c) - RealVector.sub (yRv, baseJ + c) in d2Lp (c + 1, acc + df * df) end
                            val q = 1.0 / (1.0 + d2Lp (0, 0.0))
                          in
                            RealArray.update (qArr, i * n + j, q);
                            RealArray.update (qArr, j * n + i, q);
                            zRef := !zRef + 2.0 * q;
                            jLp (j + 1)
                          end
                    in jLp 0; iLp (i + 1) end
                val () = iLp 0
                val zTot = Real.max (1.0e~12, !zRef)
                fun gradI i =
                  if i >= n then ()
                  else
                    let
                      val baseI = i * d
                      fun gradJ j =
                        if j >= n then ()
                        else if i = j then gradJ (j + 1)
                        else
                          let
                            val pij = exag * RealVector.sub (pRv, i * n + j)
                            val qij = RealArray.sub (qArr, i * n + j)
                            val qNorm = Real.max (1.0e~12, qij / zTot)
                            val mult = 4.0 * (pij - qNorm) * qij
                            val baseJ = j * d
                            fun cLp c =
                              if c >= d then ()
                              else
                                (RealArray.update (gradArr, baseI + c,
                                   RealArray.sub (gradArr, baseI + c) + mult * (RealVector.sub (yRv, baseI + c) - RealVector.sub (yRv, baseJ + c)));
                                 cLp (c + 1))
                          in cLp 0; gradJ (j + 1) end
                    in gradJ 0; gradI (i + 1) end
              in gradI 0 end
          | (_, SOME pSp) =>
              let
                val root = buildBhTree (yRv, n, d)
                val (repArr, zTot) = bhRepulsiveForce (root, yRv, n, d, theta2)
                val rp = SparseMat.rowPtr pSp
                val ci = SparseMat.colIdx pSp
                val vs = SparseMat.valuesReal pSp
                fun rowLp i =
                  if i >= n then ()
                  else
                    let
                      val s = Vector.sub (rp, i)
                      val e = Vector.sub (rp, i + 1)
                      val baseI = i * d
                      val attrLoc = RealArray.array (d, 0.0)
                      fun edgeLp pos =
                        if pos >= e then ()
                        else
                          let
                            val j = Vector.sub (ci, pos)
                            val pij = exag * RealVector.sub (vs, pos)
                            val baseJ = j * d
                            fun d2Lp (c, acc) =
                              if c >= d then acc
                              else let val df = RealVector.sub (yRv, baseI + c) - RealVector.sub (yRv, baseJ + c) in d2Lp (c + 1, acc + df * df) end
                            val qij = 1.0 / (1.0 + d2Lp (0, 0.0))
                            val mult = pij * qij
                            fun cLp c =
                              if c >= d then ()
                              else
                                (RealArray.update (attrLoc, c,
                                   RealArray.sub (attrLoc, c) + mult * (RealVector.sub (yRv, baseI + c) - RealVector.sub (yRv, baseJ + c)));
                                 cLp (c + 1))
                          in cLp 0; edgeLp (pos + 1) end
                      val () = edgeLp s
                      fun updG c =
                        if c >= d then ()
                        else
                          (RealArray.update (gradArr, baseI + c,
                             4.0 * (RealArray.sub (attrLoc, c) - RealArray.sub (repArr, baseI + c) / zTot));
                           updG (c + 1))
                    in updG 0; rowLp (i + 1) end
              in rowLp 0 end
          | _ => ()
        end

      fun optLoop it =
        if it >= #nIter cfg then ()
        else
          let
            val exag = if it < exagEnd then #earlyExaggeration cfg else 1.0
            val momentum = if it < exagEnd then 0.5 else 0.8
            val () = computeGrad exag
            val eta = #learningRate cfg
            fun upd idx =
              if idx >= n * d then ()
              else
                let
                  val g = RealArray.sub (gradArr, idx)
                  val dy = RealArray.sub (dyArr, idx)
                  val sameSign = (g > 0.0 andalso dy > 0.0) orelse (g < 0.0 andalso dy < 0.0)
                  val gCur = RealArray.sub (gainArr, idx)
                  val gNew = Real.max (0.01, if sameSign then gCur * 0.8 else gCur + 0.2)
                  val dyNew = momentum * dy - eta * gNew * g
                in
                  RealArray.update (gainArr, idx, gNew);
                  RealArray.update (dyArr, idx, dyNew);
                  RealArray.update (yArr, idx, RealArray.sub (yArr, idx) + dyNew);
                  upd (idx + 1)
                end
            val () = upd 0
            (* Zero-mean recentering *)
            fun recenterC c =
              if c >= d then ()
              else
                let
                  fun sumI (i, acc) = if i >= n then acc / Real.fromInt n else sumI (i + 1, acc + RealArray.sub (yArr, i * d + c))
                  val mu = sumI (0, 0.0)
                  fun subI i = if i >= n then () else (RealArray.update (yArr, i * d + c, RealArray.sub (yArr, i * d + c) - mu); subI (i + 1))
                in subI 0; recenterC (c + 1) end
          in
            recenterC 0;
            optLoop (it + 1)
          end
      val () = optLoop 0
      val yFinalRv = RealArray.vector yArr
      (* Compute final KL divergence *)
      val kl =
        case (pDenseOpt, pSparseOpt) of
          (SOME pRv, _) =>
            let
              val yT = Tensor.fromRealVector ([n, d], yFinalRv)
              val d2Y = Tensor.toRealVector (Tensor.contiguous (Tensor.pdist Tensor.DistSqEuclidean yT))
              val zTot =
                let
                  fun iLp (i, acc) =
                    if i >= n then Real.max (1.0e~12, acc)
                    else
                      let fun jLp (j, a) = if j >= n then a else if i = j then jLp (j + 1, a) else jLp (j + 1, a + 1.0 / (1.0 + RealVector.sub (d2Y, i * n + j)))
                      in iLp (i + 1, jLp (0, acc)) end
                in iLp (0, 0.0) end
              fun iLp (i, acc) =
                if i >= n then acc
                else
                  let
                    fun jLp (j, a) =
                      if j >= n then a
                      else if i = j then jLp (j + 1, a)
                      else
                        let
                          val pij = Real.max (1.0e~12, RealVector.sub (pRv, i * n + j))
                          val qij = Real.max (1.0e~12, (1.0 / (1.0 + RealVector.sub (d2Y, i * n + j))) / zTot)
                        in jLp (j + 1, a + pij * Math.ln (pij / qij)) end
                  in iLp (i + 1, jLp (0, acc)) end
            in iLp (0, 0.0) end
        | (_, SOME pSp) =>
            let
              val root = buildBhTree (yFinalRv, n, d)
              val (_, zTot) = bhRepulsiveForce (root, yFinalRv, n, d, theta2)
              val rp = SparseMat.rowPtr pSp
              val ci = SparseMat.colIdx pSp
              val vs = SparseMat.valuesReal pSp
              fun iLp (i, acc) =
                if i >= n then acc
                else
                  let
                    val s = Vector.sub (rp, i)
                    val e = Vector.sub (rp, i + 1)
                    val baseI = i * d
                    fun posLp (pos, a) =
                      if pos >= e then a
                      else
                        let
                          val j = Vector.sub (ci, pos)
                          val baseJ = j * d
                          fun d2Lp (c, dAcc) =
                            if c >= d then dAcc
                            else let val df = RealVector.sub (yFinalRv, baseI + c) - RealVector.sub (yFinalRv, baseJ + c) in d2Lp (c + 1, dAcc + df * df) end
                          val pij = Real.max (1.0e~12, RealVector.sub (vs, pos))
                          val qij = Real.max (1.0e~12, (1.0 / (1.0 + d2Lp (0, 0.0))) / zTot)
                        in posLp (pos + 1, a + pij * Math.ln (pij / qij)) end
                  in iLp (i + 1, posLp (s, acc)) end
            in iLp (0, 0.0) end
        | _ => 0.0
    in
      {
        embedding = Tensor.fromRealVector ([n, d], yFinalRv),
        klDivergence = kl,
        nIter = #nIter cfg
      }
    end

  fun tsneEmbedding (r : tsne_result) : Tensor.f64 = #embedding r
  fun tsneInfo (r : tsne_result) = {
    embedding = #embedding r,
    klDivergence = #klDivergence r,
    nIter = #nIter r
  }

  (* ---- 14. UMAP (Smooth kNN, Fuzzy Union, Spectral Init, LM Curve Fit, SGD) ---- *)

  fun fitUmapCurve (minDist : real, spread : real) : real * real =
    let
      val nPts = 300
      val xMax = 3.0 * spread
      val step = xMax / Real.fromInt (nPts - 1)
      val xv = RealVector.tabulate (nPts, fn i => Real.fromInt i * step)
      val yv = RealVector.tabulate (nPts, fn i =>
        let val x = RealVector.sub (xv, i)
        in if x <= minDist then 1.0 else Math.exp (~(x - minDist) / spread) end)
      fun residuals (u : RealVector.vector) : RealVector.vector =
        let
          val a = Math.exp (Real.max (~10.0, Real.min (10.0, RealVector.sub (u, 0))))
          val b = Math.exp (Real.max (~5.0, Real.min (5.0, RealVector.sub (u, 1))))
        in
          RealVector.tabulate (nPts, fn i =>
            let
              val x = RealVector.sub (xv, i)
              val pred =
                if x <= 0.0 then 1.0
                else 1.0 / (1.0 + a * Math.pow (x, 2.0 * b))
            in pred - RealVector.sub (yv, i) end)
        end
      val res = Optimize.levenbergMarquardt {
        residuals = residuals,
        initial = RealVector.fromList [Math.ln 1.5, Math.ln 0.9],
        tol = 1.0e~6,
        maxIter = 200
      }
      val a = Math.exp (Real.max (~10.0, Real.min (10.0, RealVector.sub (#params res, 0))))
      val b = Math.exp (Real.max (~5.0, Real.min (5.0, RealVector.sub (#params res, 1))))
    in
      (a, b)
    end

  fun umapSmoothKnnRow (dists : real list, targetLogK : real) : real * real list =
    let
      val rho =
        let
          fun findPos [] = 0.0
            | findPos (d :: ds) = if d > 0.0 then d else findPos ds
        in findPos dists end
      fun evalSigma sigma =
        List.foldl (fn (d, acc) =>
          let val diff = Real.max (0.0, d - rho)
          in acc + (if diff <= 0.0 then 1.0 else Math.exp (~diff / sigma)) end) 0.0 dists
      fun search (it, lo, hi, mid) =
        let
          val valSum = evalSigma mid
          val diff = valSum - targetLogK
        in
          if Real.abs diff < 1.0e~5 orelse it >= 64 then mid
          else if diff > 0.0 then
            let val next = 0.5 * (lo + mid)
            in search (it + 1, lo, mid, next) end
          else
            let val next = if Real.isFinite hi then 0.5 * (mid + hi) else mid * 2.0
            in search (it + 1, mid, hi, next) end
        end
      val sigma = Real.max (1.0e~8, search (0, 0.0, Real.posInf, 1.0))
      val weights = List.map (fn d =>
        let val diff = Real.max (0.0, d - rho)
        in if diff <= 0.0 then 1.0 else Math.exp (~diff / sigma) end) dists
    in
      (rho, weights)
    end

  fun clipGrad (v : real) : real =
    if Real.isFinite v then Real.max (~4.0, Real.min (4.0, v)) else 0.0

  fun fitUmap (cfg : umap_config) (x : Tensor.f64) : umap_model =
    let
      val (n, p) = checkDense2d x
      val k = #nNeighbors cfg
      val dOut = #nComponents cfg
      val () = checkPosInt ("Umap nNeighbors", k)
      val () = checkComponentLimit ("Umap nComponents", dOut)
      val () = checkNonNegReal ("Umap minDist", #minDist cfg)
      val () = checkPosReal ("Umap spread", #spread cfg)
      val () = checkIterLimit ("Umap nEpochs", #nEpochs cfg)
      val () = checkPosReal ("Umap learningRate", #learningRate cfg)
      val () = checkNonNegInt ("Umap negativeSampleRate", #negativeSampleRate cfg)
      val () =
        if k < 2 then MlError.fail (MlError.InvalidConfig, "Umap nNeighbors must be >= 2")
        else if n < 2 then MlError.fail (MlError.InvalidInput, "Umap requires at least 2 samples")
        else if #minDist cfg > #spread cfg then
          MlError.fail (MlError.InvalidConfig, "Umap minDist must be <= spread")
        else ()
      val xCont = Tensor.contiguous x
      val (a, b) = fitUmapCurve (#minDist cfg, #spread cfg)
      val kEff = Int.min (n - 1, k - 1)
      val targetLogK = Math.ln (Real.fromInt (Int.min (n, k))) / Math.ln 2.0
      val nnIndex = MlNeighbors.fitIndex {algo = MlNeighbors.AutoAlgo, metric = #metric cfg, leafSize = 30}
                      (MlMatrix.Dense xCont)
      val (nbrIdx, nbrDist) = extractNonSelfNeighbors (xCont, nnIndex, n, kEff)
      (* Directed fuzzy simplicial set weights P_{j|i} *)
      fun buildDirected (i, acc) =
        if i >= n then acc
        else
          let
            val base = i * kEff
            val dList = List.tabulate (kEff, fn r => RealArray.sub (nbrDist, base + r))
            val (_, weights) = umapSmoothKnnRow (dList, targetLogK)
            fun addW (_, [], a) = a
              | addW (r, w :: ws, a) = addW (r + 1, ws, (i, Array.sub (nbrIdx, base + r), w) :: a)
          in
            buildDirected (i + 1, addW (0, weights, acc))
          end
      val pMat = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = buildDirected (0, [])}
      (* Fuzzy union W = P + P^T - P * P^T *)
      val pT = SparseMat.toCsr (SparseMat.transpose pMat)
      val rpP = SparseMat.rowPtr pMat
      val ciP = SparseMat.colIdx pMat
      val vsP = SparseMat.valuesReal pMat
      val rpT = SparseMat.rowPtr pT
      val ciT = SparseMat.colIdx pT
      val vsT = SparseMat.valuesReal pT
      fun mergeRow (i, acc) =
        if i >= n then acc
        else
          let
            val s1 = Vector.sub (rpP, i) val e1 = Vector.sub (rpP, i + 1)
            val s2 = Vector.sub (rpT, i) val e2 = Vector.sub (rpT, i + 1)
            fun twoPtr (p1, p2, a) =
              if p1 >= e1 andalso p2 >= e2 then a
              else if p1 >= e1 then
                let val j = Vector.sub (ciT, p2) val v = RealVector.sub (vsT, p2)
                in twoPtr (p1, p2 + 1, (i, j, v) :: a) end
              else if p2 >= e2 then
                let val j = Vector.sub (ciP, p1) val v = RealVector.sub (vsP, p1)
                in twoPtr (p1 + 1, p2, (i, j, v) :: a) end
              else
                let val j1 = Vector.sub (ciP, p1) val j2 = Vector.sub (ciT, p2)
                in
                  if j1 < j2 then twoPtr (p1 + 1, p2, (i, j1, RealVector.sub (vsP, p1)) :: a)
                  else if j2 < j1 then twoPtr (p1, p2 + 1, (i, j2, RealVector.sub (vsT, p2)) :: a)
                  else
                    let
                      val v1 = RealVector.sub (vsP, p1)
                      val v2 = RealVector.sub (vsT, p2)
                    in twoPtr (p1 + 1, p2 + 1, (i, j1, v1 + v2 - v1 * v2) :: a) end
                end
          in mergeRow (i + 1, twoPtr (s1, s2, acc)) end
      val wGraph = SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = mergeRow (0, [])}
      val gen0 = Random.fromSeed (#seed cfg)
      (* Spectral initialization if n > dOut + 1, else random uniform [-10, 10] *)
      val (yInitArr, gen1) =
        if n > dOut + 1 then
          let
            val (lapMat, _) = buildGraphLaplacian (wGraph, n)
            val arr = RealArray.array (n * dOut, 0.0)
            val ok =
              if n <= 250 then
                let
                  val {vectors, ...} = Lapack.eigh {uplo = Lapack.Lower} (SparseMat.toTensor lapMat)
                  val vecRv = Tensor.toRealVector (Tensor.contiguous vectors)
                  fun iLp i =
                    if i >= n then ()
                    else
                      let fun cLp c = if c >= dOut then () else (RealArray.update (arr, i * dOut + c, RealVector.sub (vecRv, i * n + c + 1)); cLp (c + 1))
                      in cLp 0; iLp (i + 1) end
                in iLp 0; true end
              else
                (let
                  val eig = SparseEigen.eigsh {
                    k = dOut + 1, which = SparseEigen.SmallestAlg, tol = 1.0e~6,
                    maxIter = Int.max (400, 15 * n), ncv = NONE,
                    mode = SparseEigen.ModeRegular, seed = #seed cfg
                  } {a = lapMat, b = NONE}
                  val vals = Tensor.toVector (#values eig)
                  val vecsRv = Tensor.toRealVector (Tensor.contiguous (#vectors eig))
                  val dCols = dOut + 1
                  val order = List.map #2 (sortByKeyAsc (List.tabulate (Vector.length vals, fn c => (Vector.sub (vals, c), c))))
                  val cols = List.drop (order, 1)
                  fun iLp i =
                    if i >= n then ()
                    else
                      let
                        fun cLp (_, []) = ()
                          | cLp (c, colIdx :: rest) =
                              if c >= dOut then ()
                              else (RealArray.update (arr, i * dOut + c, RealVector.sub (vecsRv, i * dCols + colIdx)); cLp (c + 1, rest))
                      in cLp (0, cols); iLp (i + 1) end
                in iLp 0; true end)
                handle SparseError.SparseError _ => false
          in
            if ok then
              let
                (* Scale embedding columns into [-10, 10] and add tiny jitter *)
                val maxAbs =
                  let fun lp (idx, m) = if idx >= n * dOut then m else lp (idx + 1, Real.max (m, Real.abs (RealArray.sub (arr, idx))))
                  in lp (0, 0.0) end
                val expansion = if maxAbs > 1.0e~12 then 10.0 / maxAbs else 1.0
                val (noiseT, gNext) = Tensor.randNormal {mean = 0.0, std = 1.0e~4} [n, dOut] gen0
                val noiseRv = Tensor.toRealVector noiseT
                fun scaleIdx idx =
                  if idx >= n * dOut then ()
                  else (RealArray.update (arr, idx, RealArray.sub (arr, idx) * expansion + RealVector.sub (noiseRv, idx)); scaleIdx (idx + 1))
              in
                scaleIdx 0;
                (arr, gNext)
              end
            else
              let
                val (uT, gNext) = Tensor.randUniform {low = ~10.0, high = 10.0} [n, dOut] gen0
                val uRv = Tensor.toRealVector uT
              in
                (RealArray.tabulate (n * dOut, fn idx => RealVector.sub (uRv, idx)), gNext)
              end
          end
        else
          let
            val (uT, gNext) = Tensor.randUniform {low = ~10.0, high = 10.0} [n, dOut] gen0
            val uRv = Tensor.toRealVector uT
          in
            (RealArray.tabulate (n * dOut, fn idx => RealVector.sub (uRv, idx)), gNext)
          end

      (* Extract undirected upper-triangle or directed edges and epoch schedules *)
      val rpW = SparseMat.rowPtr wGraph
      val ciW = SparseMat.colIdx wGraph
      val vsW = SparseMat.valuesReal wGraph
      val edgesList =
        let
          fun rowLp (i, acc) =
            if i >= n then acc
            else
              let
                val s = Vector.sub (rpW, i)
                val e = Vector.sub (rpW, i + 1)
                fun colLp (pos, a) =
                  if pos >= e then a
                  else
                    let val j = Vector.sub (ciW, pos)
                        val w = RealVector.sub (vsW, pos)
                    in
                      if j > i andalso w > 1.0e~12 then colLp (pos + 1, (i, j, w) :: a)
                      else colLp (pos + 1, a)
                    end
              in rowLp (i + 1, colLp (s, acc)) end
        in rowLp (0, []) end
      val nEdges = List.length edgesList
      val edgeHead = Array.fromList (List.map #1 edgesList)
      val edgeTail = Array.fromList (List.map #2 edgesList)
      val edgeW = List.map #3 edgesList
      val maxW = List.foldl Real.max 1.0e~12 edgeW
      val epochsPerSample = RealArray.fromList (List.map (fn w =>
        Real.max (1.0, maxW / w)) edgeW)
      val epochOfNext = RealArray.tabulate (nEdges, fn e => RealArray.sub (epochsPerSample, e))
      val negPerSample = RealArray.tabulate (nEdges, fn e =>
        RealArray.sub (epochsPerSample, e) / Real.fromInt (Int.max (1, #negativeSampleRate cfg)))
      val epochOfNextNeg = RealArray.tabulate (nEdges, fn e => RealArray.sub (negPerSample, e))
      val nEpochs = #nEpochs cfg
      val rEpochs = Real.fromInt nEpochs
      val nWord = Word64.fromInt n
      val genRef = ref gen1
      fun randOther i =
        let
          val (w, g') = Random.below nWord (!genRef)
          val () = genRef := g'
          val j = Word64.toInt w
        in
          if j = i then (j + 1) mod n else j
        end

      fun sgdEpoch ep =
        if ep >= nEpochs then ()
        else
          let
            val alpha = (#learningRate cfg) * (1.0 - Real.fromInt ep / rEpochs)
            val rEp = Real.fromInt (ep + 1)
            fun edgeLp e =
              if e >= nEdges then ()
              else
                if RealArray.sub (epochOfNext, e) <= rEp then
                  let
                    val i = Array.sub (edgeHead, e)
                    val j = Array.sub (edgeTail, e)
                    val baseI = i * dOut
                    val baseJ = j * dOut
                    fun d2Lp (c, acc) =
                      if c >= dOut then acc
                      else let val df = RealArray.sub (yInitArr, baseI + c) - RealArray.sub (yInitArr, baseJ + c) in d2Lp (c + 1, acc + df * df) end
                    val dist2 = d2Lp (0, 0.0)
                    val gradCoeff =
                      if dist2 > 1.0e~12 then
                        let val g = ~2.0 * a * b * Math.pow (dist2, b - 1.0) / (1.0 + a * Math.pow (dist2, b))
                        in if Real.isFinite g then g else 0.0 end
                      else 0.0
                    fun updAttr c =
                      if c >= dOut then ()
                      else
                        let
                          val diff = RealArray.sub (yInitArr, baseI + c) - RealArray.sub (yInitArr, baseJ + c)
                          val step = alpha * clipGrad (gradCoeff * diff)
                        in
                          RealArray.update (yInitArr, baseI + c, RealArray.sub (yInitArr, baseI + c) + step);
                          RealArray.update (yInitArr, baseJ + c, RealArray.sub (yInitArr, baseJ + c) - step);
                          updAttr (c + 1)
                        end
                    val () = updAttr 0
                    val () = RealArray.update (epochOfNext, e, RealArray.sub (epochOfNext, e) + RealArray.sub (epochsPerSample, e))
                    (* Negative sampling updates for this edge *)
                    val nNeg =
                      if #negativeSampleRate cfg <= 0 then 0
                      else
                        let
                          val nxtNeg = RealArray.sub (epochOfNextNeg, e)
                          val maxNeg = #negativeSampleRate cfg * 2
                          val ratio = (rEp - nxtNeg) / Real.max (1.0e~9, RealArray.sub (negPerSample, e))
                        in
                          if not (Real.isFinite ratio) orelse ratio < ~1.0 then 0
                          else if ratio >= Real.fromInt maxNeg then maxNeg
                          else Int.max (0, Int.min (maxNeg, Real.floor ratio + 1))
                        end
                    fun negLp m =
                      if m >= nNeg then ()
                      else
                        let
                          val kNeg = randOther i
                          val baseK = kNeg * dOut
                          fun d2NegLp (c, acc) =
                            if c >= dOut then acc
                            else let val df = RealArray.sub (yInitArr, baseI + c) - RealArray.sub (yInitArr, baseK + c) in d2NegLp (c + 1, acc + df * df) end
                          val dist2Neg = d2NegLp (0, 0.0)
                          val gradNeg =
                            if dist2Neg > 1.0e~12 then
                              let val g = 2.0 * b / ((0.001 + dist2Neg) * (1.0 + a * Math.pow (dist2Neg, b)))
                              in if Real.isFinite g then g else 0.0 end
                            else 0.0
                          fun updNeg c =
                            if c >= dOut then ()
                            else
                              let
                                val diff = RealArray.sub (yInitArr, baseI + c) - RealArray.sub (yInitArr, baseK + c)
                                val step = alpha * (if gradNeg > 0.0 then clipGrad (gradNeg * diff) else 0.0)
                              in
                                RealArray.update (yInitArr, baseI + c, RealArray.sub (yInitArr, baseI + c) + step);
                                updNeg (c + 1)
                              end
                        in
                          updNeg 0;
                          negLp (m + 1)
                        end
                    val () =
                      if nNeg > 0 then
                        (negLp 0;
                         RealArray.update (epochOfNextNeg, e,
                           RealArray.sub (epochOfNextNeg, e) + Real.fromInt nNeg * RealArray.sub (negPerSample, e)))
                      else ()
                  in
                    edgeLp (e + 1)
                  end
                else
                  edgeLp (e + 1)
          in
            edgeLp 0;
            sgdEpoch (ep + 1)
          end
      val () = sgdEpoch 0
    in
      {
        embedding = Tensor.fromRealVector ([n, dOut], RealArray.vector yInitArr),
        a = a,
        b = b,
        graph = wGraph,
        nNeighbors = k,
        nComponents = dOut,
        nFeatures = p,
        nEpochs = nEpochs,
        learningRate = #learningRate cfg,
        negativeSampleRate = #negativeSampleRate cfg,
        nnIndex = nnIndex,
        seed = #seed cfg
      }
    end

  fun transformUmap (m : umap_model) (x : Tensor.f64) : Tensor.f64 =
    let
      val (nNew, _) = checkFeatureMatch (#nFeatures m, x)
      val xCont = Tensor.contiguous x
      val yTrainRv = Tensor.toRealVector (Tensor.contiguous (#embedding m))
      val nTrain = Tensor.dim (#embedding m, 0)
      val dOut = #nComponents m
      val kEff = Int.min (nTrain, Int.max (1, #nNeighbors m - 1))
      val targetLogK = Math.ln (Real.fromInt (Int.min (nTrain, #nNeighbors m))) / Math.ln 2.0
      val {distances, indices} = MlNeighbors.kneighbors (#nnIndex m) {x = MlMatrix.Dense xCont, nNeighbors = kEff}
      val dRv = Tensor.toRealVector (Tensor.contiguous distances)
      val iVec = Tensor.toVector indices
      val a = #a m
      val b = #b m
      val nEp = Int.max (20, #nEpochs m div 3)
      val rEp = Real.fromInt nEp
      val outArr = RealArray.array (nNew * dOut, 0.0)
      val genRef = ref (Random.fromSeed (Word64.+ (#seed m, 0w1337)))
      val nTrainW = Word64.fromInt nTrain
      fun randTrain () =
        let val (w, g') = Random.below nTrainW (!genRef)
        in genRef := g'; Word64.toInt w end
      fun queryLp q =
        if q >= nNew then ()
        else
          let
            val qBase = q * kEff
            val dList = List.tabulate (kEff, fn r => RealVector.sub (dRv, qBase + r))
            val (_, weights) = umapSmoothKnnRow (dList, targetLogK)
            val wArr = RealArray.fromList weights
            val wSum = List.foldl op+ 0.0 weights
            val invWSum = if wSum > 1.0e~12 then 1.0 / wSum else 1.0 / Real.fromInt kEff
            val yQ = RealArray.array (dOut, 0.0)
            val () =
              let
                fun rLp r =
                  if r >= kEff then ()
                  else
                    let
                      val nbr = Int64.toInt (Vector.sub (iVec, qBase + r))
                      val wr = (if wSum > 1.0e~12 then RealArray.sub (wArr, r) else 1.0) * invWSum
                      val yBase = nbr * dOut
                      fun cLp c =
                        if c >= dOut then ()
                        else (RealArray.update (yQ, c, RealArray.sub (yQ, c) + wr * RealVector.sub (yTrainRv, yBase + c)); cLp (c + 1))
                    in cLp 0; rLp (r + 1) end
              in rLp 0 end
            fun epLp ep =
              if ep >= nEp then ()
              else
                let
                  val alpha = (#learningRate m) * (1.0 - Real.fromInt ep / rEp)
                  fun rLp r =
                    if r >= kEff then ()
                    else
                      let
                        val w = RealArray.sub (wArr, r)
                      in
                        if w > 1.0e~4 then
                          let
                            val nbr = Int64.toInt (Vector.sub (iVec, qBase + r))
                            val yBase = nbr * dOut
                            fun d2Lp (c, acc) =
                              if c >= dOut then acc
                              else let val df = RealArray.sub (yQ, c) - RealVector.sub (yTrainRv, yBase + c) in d2Lp (c + 1, acc + df * df) end
                            val dist2 = d2Lp (0, 0.0)
                            val gradCoeff =
                              if dist2 > 1.0e~12 then
                                let val g = ~2.0 * a * b * Math.pow (dist2, b - 1.0) / (1.0 + a * Math.pow (dist2, b))
                                in if Real.isFinite g then g else 0.0 end
                              else 0.0
                            fun updC c =
                              if c >= dOut then ()
                              else
                                let val diff = RealArray.sub (yQ, c) - RealVector.sub (yTrainRv, yBase + c)
                                in
                                  RealArray.update (yQ, c, RealArray.sub (yQ, c) + alpha * w * clipGrad (gradCoeff * diff));
                                  updC (c + 1)
                                end
                            val () = updC 0
                            fun negLp mNeg =
                              if mNeg >= #negativeSampleRate m then ()
                              else
                                let
                                  val kNeg = randTrain ()
                                  val kBase = kNeg * dOut
                                  fun d2NLp (c, acc) =
                                    if c >= dOut then acc
                                    else let val df = RealArray.sub (yQ, c) - RealVector.sub (yTrainRv, kBase + c) in d2NLp (c + 1, acc + df * df) end
                                  val d2Neg = d2NLp (0, 0.0)
                                  val gradNeg =
                                    if d2Neg > 1.0e~12 then
                                      let val g = 2.0 * b / ((0.001 + d2Neg) * (1.0 + a * Math.pow (d2Neg, b)))
                                      in if Real.isFinite g then g else 0.0 end
                                    else 0.0
                                  fun updN c =
                                    if c >= dOut then ()
                                    else
                                      let val diff = RealArray.sub (yQ, c) - RealVector.sub (yTrainRv, kBase + c)
                                      in
                                        RealArray.update (yQ, c, RealArray.sub (yQ, c) + alpha * clipGrad (gradNeg * diff));
                                        updN (c + 1)
                                      end
                                in updN 0; negLp (mNeg + 1) end
                          in
                            negLp 0;
                            rLp (r + 1)
                          end
                        else rLp (r + 1)
                      end
                in
                  rLp 0;
                  epLp (ep + 1)
                end
            val () = epLp 0
            val outBase = q * dOut
            fun cpOut c = if c >= dOut then () else (RealArray.update (outArr, outBase + c, RealArray.sub (yQ, c)); cpOut (c + 1))
          in
            cpOut 0;
            queryLp (q + 1)
          end
      val () = queryLp 0
    in
      Tensor.fromRealVector ([nNew, dOut], RealArray.vector outArr)
    end

  fun umapEmbedding (m : umap_model) : Tensor.f64 = #embedding m

  fun umapInfo (m : umap_model) = {
    embedding = #embedding m,
    a = #a m,
    b = #b m,
    graph = #graph m
  }

  (* ---- 15. First-Class `MlPipe` Transformer Adapters ---- *)

  fun asPca (cfg : pca_config) : MlPipe.transformer_spec = {
    name = "Pca",
    fit = fn (x, _, _) =>
      let val m = fitPca cfg x
      in {
        name = "Pca",
        transform = transformPca m,
        inverseTransform = SOME (inverseTransformPca m)
      } end
  }

  fun asIncrementalPca (cfg : ipca_config) : MlPipe.transformer_spec = {
    name = "IncrementalPca",
    fit = fn (x, _, _) =>
      let val m = fitIncrementalPca cfg x
      in {
        name = "IncrementalPca",
        transform = transformIncrementalPca m,
        inverseTransform = SOME (inverseTransformIncrementalPca m)
      } end
  }

  fun asTruncatedSvd (cfg : truncated_svd_config) : MlPipe.transformer_spec = {
    name = "TruncatedSvd",
    fit = fn (x, _, _) =>
      let val m = fitTruncatedSvd cfg (MlMatrix.Dense x)
      in {
        name = "TruncatedSvd",
        transform = fn xIn => transformTruncatedSvd m (MlMatrix.Dense xIn),
        inverseTransform = SOME (inverseTransformTruncatedSvd m)
      } end
  }

  fun asKernelPca (cfg : kpca_config) : MlPipe.transformer_spec = {
    name = "KernelPca",
    fit = fn (x, _, _) =>
      let val m = fitKernelPca cfg x
      in {
        name = "KernelPca",
        transform = transformKernelPca m,
        inverseTransform =
          if #fitInverseTransform cfg then SOME (inverseTransformKernelPca m) else NONE
      } end
  }

  fun asNmf (cfg : nmf_config) : MlPipe.transformer_spec = {
    name = "Nmf",
    fit = fn (x, _, _) =>
      let val m = fitNmf cfg x
      in {
        name = "Nmf",
        transform = transformNmf m,
        inverseTransform = SOME (inverseTransformNmf m)
      } end
  }

  fun asFastIca (cfg : fastica_config) : MlPipe.transformer_spec = {
    name = "FastIca",
    fit = fn (x, _, _) =>
      let val m = fitFastIca cfg x
      in {
        name = "FastIca",
        transform = transformFastIca m,
        inverseTransform = SOME (inverseTransformFastIca m)
      } end
  }

  fun asFactorAnalysis (cfg : factor_analysis_config) : MlPipe.transformer_spec = {
    name = "FactorAnalysis",
    fit = fn (x, _, _) =>
      let val m = fitFactorAnalysis cfg x
      in {
        name = "FactorAnalysis",
        transform = transformFactorAnalysis m,
        inverseTransform = NONE
      } end
  }

  fun asDictionaryLearning (cfg : dict_learning_config) : MlPipe.transformer_spec = {
    name = "DictionaryLearning",
    fit = fn (x, _, _) =>
      let val m = fitDictionaryLearning cfg x
      in {
        name = "DictionaryLearning",
        transform = transformDictionaryLearning m,
        inverseTransform = SOME (inverseTransformDictionaryLearning m)
      } end
  }

  fun asIsomap (cfg : isomap_config) : MlPipe.transformer_spec = {
    name = "Isomap",
    fit = fn (x, _, _) =>
      let val m = fitIsomap cfg x
      in {
        name = "Isomap",
        transform = transformIsomap m,
        inverseTransform = NONE
      } end
  }

  fun asLle (cfg : lle_config) : MlPipe.transformer_spec = {
    name = "Lle",
    fit = fn (x, _, _) =>
      let val m = fitLle cfg x
      in {
        name = "Lle",
        transform = transformLle m,
        inverseTransform = NONE
      } end
  }

  fun asUmap (cfg : umap_config) : MlPipe.transformer_spec = {
    name = "Umap",
    fit = fn (x, _, _) =>
      let val m = fitUmap cfg x
      in {
        name = "Umap",
        transform = transformUmap m,
        inverseTransform = NONE
      } end
  }
end
