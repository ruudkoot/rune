(* Linear and nonlinear dimensionality reduction, matrix factorization, and
   manifold learning algorithms: PCA (Full and Randomized SVD), Incremental PCA,
   Truncated SVD, Kernel PCA, NMF (MU and HALS CD), FastICA, Factor Analysis,
   Dictionary Learning, Sparse Coder, MDS (Classical and SMACOF), Isomap, LLE,
   Spectral Embedding, t-SNE (Exact and Barnes-Hut), and UMAP.

   External equivalents: `scikit-learn` (sklearn.decomposition,
   sklearn.manifold), `umap-learn`, R `prcomp`/`NMF`/`fastICA`/`Rtsne`,
   Julia MultivariateStats.jl/ManifoldLearning.jl, Rust `linfa-reduction`.

   Area: Machine learning, NLP, and vision *)
signature ML_DIM_REDUCE =
sig
  (* SVD backend selector for `fitPca`. *)
  datatype svd_solver =
      AutoSvd       (* Automatically chooses `FullSvd` or `RandomizedSvd` from matrix size. *)
    | FullSvd       (* Exact thin SVD via `Lapack.svd`. *)
    | RandomizedSvd (* Halko-Martinsson-Tropp power-iteration randomized SVD. *)

  (* Kernel function selector for `fitKernelPca`. *)
  datatype kpca_kernel =
      KpcaLinear                                                (* Linear inner product `x . y`. *)
    | KpcaRbf of real option                                    (* Gaussian RBF `exp(-gamma * ||x - y||^2)`; `NONE` sets `1 / nFeatures`. *)
    | KpcaPoly of {degree : int, gamma : real option, coef0 : real} (* Polynomial `(gamma * (x . y) + coef0)^degree`. *)
    | KpcaSigmoid of {gamma : real option, coef0 : real}        (* Hyperbolic tangent `tanh(gamma * (x . y) + coef0)`. *)
    | KpcaCosine                                                (* Cosine similarity `(x . y) / (||x|| * ||y||)`. *)

  (* Solver algorithm selector for `fitNmf`. *)
  datatype nmf_solver =
      NmfMu (* Multiplicative updates for Frobenius loss or KL divergence. *)
    | NmfCd (* HALS coordinate descent for Frobenius loss. *)

  (* Divergence objective selector for `fitNmf`. *)
  datatype nmf_loss =
      FrobeniusLoss (* Squared Frobenius norm `0.5 * ||X - W H||_F^2`. *)
    | KlDivergence  (* Generalized Kullback-Leibler divergence `sum (X ln(X/WH) - X + WH)`. *)

  (* Initialization strategy for `fitNmf`. *)
  datatype nmf_init =
      Nndsvd   (* Nonnegative Double SVD initialization. *)
    | Nndsvda  (* NNDSVD with zero entries filled by matrix mean. *)
    | Nndsvdar (* NNDSVD with zero entries filled by small random noise. *)
    | RandomNmf (* Scaled nonnegative Gaussian random initialization. *)

  (* Algorithm mode for `fitFastIca`. *)
  datatype ica_algo =
      ParallelIca  (* Symmetric parallel orthogonalization update. *)
    | DeflationIca (* Sequential component-by-component deflation update. *)

  (* Negentropy approximation contrast function for `fitFastIca`. *)
  datatype ica_fun =
      LogCosh of real (* `g(u) = tanh(alpha * u)` with `alpha` in `[1, 2]`. *)
    | ExpFun          (* `g(u) = u * exp(-0.5 * u^2)`. *)
    | CubeFun         (* `g(u) = u^3`. *)

  (* Sparse coding solver for `makeSparseCoder` and `fitDictionaryLearning`. *)
  datatype sparse_code_algo =
      OmpCode     (* Orthogonal Matching Pursuit greedy atom selection. *)
    | LassoCdCode (* Coordinate-descent L1 Lasso sparse coding. *)

  (* Formulation selector for `fitMds`. *)
  datatype mds_mode =
      ClassicalMds (* Torgerson classical metric scaling via double-centered eigendecomposition. *)
    | SmacofMds    (* Iterative SMACOF stress minimization. *)

  (* Input dissimilarity interpretation for `fitMds`. *)
  datatype dissimilarity_mode =
      EuclideanDissimilarity   (* Compute Euclidean pairwise distances from input features. *)
    | PrecomputedDissimilarity (* Treat input `[n, n]` matrix directly as dissimilarities. *)

  (* Affinity graph mode for `fitSpectralEmbedding`. *)
  datatype embed_affinity =
      NearestNeighborsEmbed (* Symmetrized k-nearest-neighbors connectivity graph. *)
    | RbfEmbed              (* Dense Gaussian RBF similarity matrix. *)

  (* Force-approximation backend for `fitTsne`. *)
  datatype tsne_method =
      ExactTsne     (* Exact `O(n^2)` pairwise force computation. *)
    | BarnesHutTsne (* `O(n log n)` 2-D quadtree / 3-D octree Barnes-Hut approximation. *)

  (* Configuration for `fitPca`. *)
  type pca_config = {
    nComponents : int option,
    svdSolver : svd_solver,
    whiten : bool,
    iteratedPower : int,
    seed : Word64.word
  }

  (* Configuration for `fitIncrementalPca` and `partialFitIncrementalPca`. *)
  type ipca_config = {
    nComponents : int option,
    batchSize : int option,
    whiten : bool
  }

  (* Configuration for `fitTruncatedSvd`. *)
  type truncated_svd_config = {
    nComponents : int,
    nIter : int,
    seed : Word64.word
  }

  (* Configuration for `fitKernelPca`. *)
  type kpca_config = {
    nComponents : int option,
    kernel : kpca_kernel,
    fitInverseTransform : bool,
    alpha : real
  }

  (* Configuration for `fitNmf`. *)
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

  (* Configuration for `fitFastIca`. *)
  type fastica_config = {
    nComponents : int option,
    algorithm : ica_algo,
    whiten : bool,
    funKind : ica_fun,
    maxIter : int,
    tol : real,
    seed : Word64.word
  }

  (* Configuration for `fitFactorAnalysis`. *)
  type factor_analysis_config = {
    nComponents : int option,
    tol : real,
    maxIter : int,
    svdFlip : bool
  }

  (* Configuration for `makeSparseCoder`. *)
  type sparse_coder_config = {
    algorithm : sparse_code_algo,
    nNonzeroCoefs : int option,
    alpha : real,
    maxIter : int,
    tol : real
  }

  (* Configuration for `fitDictionaryLearning`. *)
  type dict_learning_config = {
    nComponents : int,
    alpha : real,
    maxIter : int,
    tol : real,
    codeAlgo : sparse_code_algo,
    nNonzeroCoefs : int option,
    seed : Word64.word
  }

  (* Configuration for `fitMds`. *)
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

  (* Configuration for `fitIsomap`. *)
  type isomap_config = {
    nNeighbors : int,
    nComponents : int,
    metric : MlNeighbors.distance_metric,
    neighborAlgo : MlNeighbors.neighbor_algo
  }

  (* Configuration for `fitLle`. *)
  type lle_config = {
    nNeighbors : int,
    nComponents : int,
    reg : real,
    neighborAlgo : MlNeighbors.neighbor_algo
  }

  (* Configuration for `fitSpectralEmbedding`. *)
  type spectral_embed_config = {
    nComponents : int,
    affinity : embed_affinity,
    gamma : real option,
    nNeighbors : int option,
    seed : Word64.word
  }

  (* Configuration for `fitTsne`. *)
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

  (* Configuration for `fitUmap`. *)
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

  (* Fitted Principal Component Analysis model. *)
  type pca_model

  (* Fitted Incremental PCA model. *)
  type ipca_model

  (* Fitted Truncated SVD (LSA) model over dense or sparse matrices. *)
  type truncated_svd_model

  (* Fitted Kernel PCA model. *)
  type kpca_model

  (* Fitted Nonnegative Matrix Factorization model. *)
  type nmf_model

  (* Fitted FastICA independent component model. *)
  type fastica_model

  (* Fitted Gaussian latent Factor Analysis model. *)
  type factor_analysis_model

  (* Sparse coding transformer over a fixed dictionary. *)
  type sparse_coder_model

  (* Fitted Dictionary Learning model. *)
  type dict_learning_model

  (* Fitted Multidimensional Scaling result. *)
  type mds_result

  (* Fitted Isomap geodesic manifold model. *)
  type isomap_model

  (* Fitted Locally Linear Embedding model. *)
  type lle_model

  (* Fitted Spectral Embedding result. *)
  type spectral_embed_result

  (* Fitted t-SNE embedding result. *)
  type tsne_result

  (* Fitted UMAP manifold model supporting out-of-sample projection. *)
  type umap_model

  (* Default `Pca` configuration (`AutoSvd`, `whiten = false`, `iteratedPower = 4`). *)
  val defaultPcaConfig : pca_config

  (* Default `IncrementalPca` configuration (`whiten = false`). *)
  val defaultIpcaConfig : ipca_config

  (* Default `TruncatedSvd` configuration (`nComponents = 2`, `nIter = 5`). *)
  val defaultTruncatedSvdConfig : truncated_svd_config

  (* Default `KernelPca` configuration (`KpcaRbf NONE`, `fitInverseTransform = false`). *)
  val defaultKpcaConfig : kpca_config

  (* Default `Nmf` configuration (`nComponents = 2`, `NmfCd`, `FrobeniusLoss`, `Nndsvda`). *)
  val defaultNmfConfig : nmf_config

  (* Default `FastIca` configuration (`ParallelIca`, `whiten = true`, `LogCosh 1.0`). *)
  val defaultFastIcaConfig : fastica_config

  (* Default `FactorAnalysis` configuration (`tol = 1e~2`, `maxIter = 1000`). *)
  val defaultFactorAnalysisConfig : factor_analysis_config

  (* Default `SparseCoder` configuration (`OmpCode`, `alpha = 1.0`). *)
  val defaultSparseCoderConfig : sparse_coder_config

  (* Default `DictionaryLearning` configuration (`nComponents = 2`, `alpha = 1.0`, `LassoCdCode`). *)
  val defaultDictLearningConfig : dict_learning_config

  (* Default `Mds` configuration (`nComponents = 2`, `SmacofMds`, `metric = true`). *)
  val defaultMdsConfig : mds_config

  (* Default `Isomap` configuration (`nNeighbors = 5`, `nComponents = 2`, `MetricEuclidean`). *)
  val defaultIsomapConfig : isomap_config

  (* Default `Lle` configuration (`nNeighbors = 5`, `nComponents = 2`, `reg = 1e~3`). *)
  val defaultLleConfig : lle_config

  (* Default `SpectralEmbedding` configuration (`nComponents = 2`, `NearestNeighborsEmbed`). *)
  val defaultSpectralEmbedConfig : spectral_embed_config

  (* Default `Tsne` configuration (`nComponents = 2`, `perplexity = 30.0`, `BarnesHutTsne`, `angle = 0.5`). *)
  val defaultTsneConfig : tsne_config

  (* Default `Umap` configuration (`nNeighbors = 15`, `nComponents = 2`, `minDist = 0.1`, `spread = 1.0`). *)
  val defaultUmapConfig : umap_config

  (* ---- Principal Component Analysis & Incremental PCA ---- *)

  (* `fitPca cfg x` fits PCA via full SVD or Halko-Martinsson-Tropp randomized SVD on `x`.

     Raises: `MlError.MlError` on invalid configuration, empty data, or non-finite input. *)
  val fitPca : pca_config -> Tensor.f64 -> pca_model

  (* `transformPca m x` projects rows of `x` onto the fitted principal components of `m`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformPca : pca_model -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformPca m z` maps projected coordinates `z` back to the original feature space.

     Raises: `MlError.MlError` on component count mismatch or non-finite input. *)
  val inverseTransformPca : pca_model -> Tensor.f64 -> Tensor.f64

  (* `pcaInfo m` returns `{components, explainedVariance, explainedVarianceRatio, singularValues, mean, nComponents}`. *)
  val pcaInfo : pca_model -> {
    components : Tensor.f64,
    explainedVariance : Tensor.f64,
    explainedVarianceRatio : Tensor.f64,
    singularValues : Tensor.f64,
    mean : Tensor.f64,
    nComponents : int
  }

  (* `pcaComponents m` returns the `[nComponents, nFeatures]` principal axes matrix of `m`. *)
  val pcaComponents : pca_model -> Tensor.f64

  (* `pcaExplainedVariance m` returns the `[nComponents]` variance explained along each component. *)
  val pcaExplainedVariance : pca_model -> Tensor.f64

  (* `pcaWhiten m` returns whether `m` divides transformed projections by component standard deviations. *)
  val pcaWhiten : pca_model -> bool

  (* `fromPcaSpec spec` validates and reconstructs a `pca_model` from explicit components and statistics.

     Raises: `MlError.MlError` on invalid shapes, non-finite values, negative variances, or limit exceeded. *)
  val fromPcaSpec : {
    components : Tensor.f64,
    explainedVariance : Tensor.f64,
    explainedVarianceRatio : Tensor.f64,
    singularValues : Tensor.f64,
    mean : Tensor.f64,
    whiten : bool
  } -> pca_model

  (* `fitIncrementalPca cfg x` fits incremental PCA in mini-batches over `x`.

     Raises: `MlError.MlError` on invalid configuration, empty data, or non-finite input. *)
  val fitIncrementalPca : ipca_config -> Tensor.f64 -> ipca_model

  (* `partialFitIncrementalPca cfg prevOpt x` updates incremental PCA state with batch `x` in bounded memory.

     Raises: `MlError.MlError` on invalid configuration, feature mismatch, or non-finite input. *)
  val partialFitIncrementalPca : ipca_config -> ipca_model option -> Tensor.f64 -> ipca_model

  (* `transformIncrementalPca m x` projects rows of `x` onto the fitted incremental components of `m`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformIncrementalPca : ipca_model -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformIncrementalPca m z` maps projected coordinates `z` back to feature space.

     Raises: `MlError.MlError` on component count mismatch or non-finite input. *)
  val inverseTransformIncrementalPca : ipca_model -> Tensor.f64 -> Tensor.f64

  (* `ipcaInfo m` returns components, explained variances, singular values, mean, and sample count seen. *)
  val ipcaInfo : ipca_model -> {
    components : Tensor.f64,
    explainedVariance : Tensor.f64,
    explainedVarianceRatio : Tensor.f64,
    singularValues : Tensor.f64,
    mean : Tensor.f64,
    nComponents : int,
    nSamplesSeen : int
  }

  (* ---- Truncated SVD & Kernel PCA ---- *)

  (* `fitTruncatedSvd cfg d` fits truncated SVD without centering on dense or sparse design matrix `d`.

     Raises: `MlError.MlError` on invalid configuration, empty data, or non-finite input. *)
  val fitTruncatedSvd : truncated_svd_config -> MlMatrix.design -> truncated_svd_model

  (* `transformTruncatedSvd m d` projects dense or sparse rows of `d` onto the top singular vectors of `m`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformTruncatedSvd : truncated_svd_model -> MlMatrix.design -> Tensor.f64

  (* `inverseTransformTruncatedSvd m z` maps low-rank coordinates `z` back to feature space.

     Raises: `MlError.MlError` on component count mismatch or non-finite input. *)
  val inverseTransformTruncatedSvd : truncated_svd_model -> Tensor.f64 -> Tensor.f64

  (* `truncatedSvdInfo m` returns `{components, explainedVariance, explainedVarianceRatio, singularValues, nComponents}`. *)
  val truncatedSvdInfo : truncated_svd_model -> {
    components : Tensor.f64,
    explainedVariance : Tensor.f64,
    explainedVarianceRatio : Tensor.f64,
    singularValues : Tensor.f64,
    nComponents : int
  }

  (* `fromTruncatedSvdSpec spec` validates and reconstructs a `truncated_svd_model` from saved components.

     Raises: `MlError.MlError` on invalid shapes, non-finite values, or limit exceeded. *)
  val fromTruncatedSvdSpec : {
    components : Tensor.f64,
    explainedVariance : Tensor.f64,
    explainedVarianceRatio : Tensor.f64,
    singularValues : Tensor.f64
  } -> truncated_svd_model

  (* `fitKernelPca cfg x` fits Kernel PCA by centered Gram matrix eigendecomposition via `Lapack.eigh`.

     Raises: `MlError.MlError` on invalid configuration, empty data, or non-finite input. *)
  val fitKernelPca : kpca_config -> Tensor.f64 -> kpca_model

  (* `transformKernelPca m x` projects rows of `x` onto the principal kernel components of `m`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformKernelPca : kpca_model -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformKernelPca m z` maps kernel projections `z` back to input space when `fitInverseTransform = true`.

     Raises: `MlError.MlError` if inverse transform was not fitted, on shape mismatch, or on non-finite input. *)
  val inverseTransformKernelPca : kpca_model -> Tensor.f64 -> Tensor.f64

  (* `kernelPcaInfo m` returns positive eigenvalues, normalized dual alphas, and component count of `m`. *)
  val kernelPcaInfo : kpca_model -> {eigenvalues : Tensor.f64, alphas : Tensor.f64, nComponents : int}

  (* ---- NMF, FastICA, Factor Analysis, Dictionary Learning & Sparse Coder ---- *)

  (* `fitNmf cfg x` fits Nonnegative Matrix Factorization on nonnegative matrix `x`.

     Raises: `MlError.MlError` on invalid configuration, negative entries, or non-finite input. *)
  val fitNmf : nmf_config -> Tensor.f64 -> nmf_model

  (* `transformNmf m x` computes nonnegative loadings `W` for nonnegative matrix `x` with fixed dictionary `H`.

     Raises: `MlError.MlError` on negative entries, feature mismatch, or non-finite input. *)
  val transformNmf : nmf_model -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformNmf m w` reconstructs `W @ H` from nonnegative loadings `w`.

     Raises: `MlError.MlError` on shape mismatch or non-finite input. *)
  val inverseTransformNmf : nmf_model -> Tensor.f64 -> Tensor.f64

  (* `nmfComponents m` returns the `[nComponents, nFeatures]` nonnegative basis matrix `H` of `m`. *)
  val nmfComponents : nmf_model -> Tensor.f64

  (* `nmfInfo m` returns components `H`, reconstruction error, iteration count, and component count of `m`. *)
  val nmfInfo : nmf_model -> {components : Tensor.f64, reconstructionErr : real, nIter : int, nComponents : int}

  (* `fromNmfSpec spec` validates and reconstructs an `nmf_model` from components, loss, and solver.

     Raises: `MlError.MlError` on negative entries, invalid shape, non-finite values, or limit exceeded. *)
  val fromNmfSpec : {components : Tensor.f64, betaLoss : nmf_loss, solver : nmf_solver} -> nmf_model

  (* `fitFastIca cfg x` separates independent sources via symmetric or deflation FastICA.

     Raises: `MlError.MlError` on invalid configuration, empty data, or non-finite input. *)
  val fitFastIca : fastica_config -> Tensor.f64 -> fastica_model

  (* `transformFastIca m x` recovers independent source components from observations `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformFastIca : fastica_model -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformFastIca m s` mixes source signals `s` back into observation space.

     Raises: `MlError.MlError` on component count mismatch or non-finite input. *)
  val inverseTransformFastIca : fastica_model -> Tensor.f64 -> Tensor.f64

  (* `fastIcaInfo m` returns unmixing `components`, `mixing` matrix, `mean`, `nIter`, and `nComponents`. *)
  val fastIcaInfo : fastica_model -> {
    components : Tensor.f64,
    mixing : Tensor.f64,
    mean : Tensor.f64,
    nIter : int,
    nComponents : int
  }

  (* `fitFactorAnalysis cfg x` fits a Gaussian latent Factor Analysis model via EM.

     Raises: `MlError.MlError` on invalid configuration, empty data, or non-finite input. *)
  val fitFactorAnalysis : factor_analysis_config -> Tensor.f64 -> factor_analysis_model

  (* `transformFactorAnalysis m x` computes posterior latent factor means for rows of `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformFactorAnalysis : factor_analysis_model -> Tensor.f64 -> Tensor.f64

  (* `factorAnalysisInfo m` returns factor loadings, diagonal noise variance, mean, log-likelihood, and iterations. *)
  val factorAnalysisInfo : factor_analysis_model -> {
    components : Tensor.f64,
    noiseVariance : Tensor.f64,
    mean : Tensor.f64,
    logLikelihood : real,
    nIter : int,
    nComponents : int
  }

  (* `makeSparseCoder cfg dict` constructs a sparse coding transformer for fixed dictionary `dict` (`[k, p]`).

     Raises: `MlError.MlError` on invalid configuration, invalid dictionary shape, or non-finite entries. *)
  val makeSparseCoder : sparse_coder_config -> Tensor.f64 -> sparse_coder_model

  (* `transformSparseCoder m x` computes sparse representations of `x` over the dictionary of `m`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformSparseCoder : sparse_coder_model -> Tensor.f64 -> Tensor.f64

  (* `fitDictionaryLearning cfg x` learns a sparse-coding dictionary and codes for `x`.

     Raises: `MlError.MlError` on invalid configuration, empty data, or non-finite input. *)
  val fitDictionaryLearning : dict_learning_config -> Tensor.f64 -> dict_learning_model

  (* `transformDictionaryLearning m x` computes sparse codes for rows of `x` using learned dictionary `m`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformDictionaryLearning : dict_learning_model -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformDictionaryLearning m z` reconstructs dense approximations from sparse codes `z`.

     Raises: `MlError.MlError` on component count mismatch or non-finite input. *)
  val inverseTransformDictionaryLearning : dict_learning_model -> Tensor.f64 -> Tensor.f64

  (* `dictionaryLearningInfo m` returns learned dictionary atoms, iteration count, and component count. *)
  val dictionaryLearningInfo : dict_learning_model -> {components : Tensor.f64, nIter : int, nComponents : int}

  (* ---- Manifold Learning: MDS, Isomap, LLE, Spectral Embedding, t-SNE, UMAP ---- *)

  (* `fitMds cfg x` embeds `x` (features or precomputed dissimilarities) via Classical MDS or SMACOF.

     Raises: `MlError.MlError` on invalid configuration, asymmetric/negative precomputed distances, or non-finite input. *)
  val fitMds : mds_config -> Tensor.f64 -> mds_result

  (* `mdsEmbedding res` returns the `[nSamples, nComponents]` MDS coordinates. *)
  val mdsEmbedding : mds_result -> Tensor.f64

  (* `mdsStress res` returns the final raw Kruskal stress of `res`. *)
  val mdsStress : mds_result -> real

  (* `mdsNIter res` returns the number of SMACOF iterations performed (`0` for `ClassicalMds`). *)
  val mdsNIter : mds_result -> int

  (* `fitIsomap cfg x` computes geodesic distances on a k-NN graph and embeds `x` via classical MDS.

     Raises: `MlError.MlError` on invalid configuration, insufficient samples, or non-finite input. *)
  val fitIsomap : isomap_config -> Tensor.f64 -> isomap_model

  (* `transformIsomap m x` projects unseen samples `x` into the fitted Isomap embedding via Nystrom extension.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformIsomap : isomap_model -> Tensor.f64 -> Tensor.f64

  (* `isomapEmbedding m` returns the `[nSamples, nComponents]` training embedding of `m`. *)
  val isomapEmbedding : isomap_model -> Tensor.f64

  (* `isomapInfo m` returns training embedding, all-pairs geodesic distance matrix, and reconstruction error. *)
  val isomapInfo : isomap_model -> {embedding : Tensor.f64, distMatrix : Tensor.f64, reconstructionError : real}

  (* `fitLle cfg x` computes Locally Linear Embedding using regularized local reconstruction weights.

     Raises: `MlError.MlError` on invalid configuration, insufficient samples, or non-finite input. *)
  val fitLle : lle_config -> Tensor.f64 -> lle_model

  (* `transformLle m x` embeds unseen samples `x` by solving local reconstruction weights against training points.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformLle : lle_model -> Tensor.f64 -> Tensor.f64

  (* `lleEmbedding m` returns the `[nSamples, nComponents]` LLE embedding of `m`. *)
  val lleEmbedding : lle_model -> Tensor.f64

  (* `lleReconstructionError m` returns the total local linear reconstruction error of `m`. *)
  val lleReconstructionError : lle_model -> real

  (* `fitSpectralEmbedding cfg x` embeds `x` using the smallest non-trivial eigenvectors of the graph Laplacian.

     Raises: `MlError.MlError` on invalid configuration, insufficient samples, or non-finite input. *)
  val fitSpectralEmbedding : spectral_embed_config -> Tensor.f64 -> spectral_embed_result

  (* `spectralEmbedding res` returns the `[nSamples, nComponents]` spectral embedding coordinates. *)
  val spectralEmbedding : spectral_embed_result -> Tensor.f64

  (* `spectralEmbedAffinity res` returns the symmetric sparse affinity matrix used by `res`. *)
  val spectralEmbedAffinity : spectral_embed_result -> SparseLinAlg.csr_mat

  (* `fitTsne cfg x` computes 2-D/3-D t-SNE via exact `O(n^2)` or Barnes-Hut quadtree/octree forces.

     Raises: `MlError.MlError` on invalid configuration, invalid perplexity, or non-finite input. *)
  val fitTsne : tsne_config -> Tensor.f64 -> tsne_result

  (* `tsneEmbedding res` returns the `[nSamples, nComponents]` t-SNE embedding coordinates. *)
  val tsneEmbedding : tsne_result -> Tensor.f64

  (* `tsneInfo res` returns embedding coordinates, final KL divergence, and iteration count of `res`. *)
  val tsneInfo : tsne_result -> {embedding : Tensor.f64, klDivergence : real, nIter : int}

  (* `fitUmap cfg x` learns a fuzzy simplicial UMAP manifold via spectral init and negative-sampling SGD.

     Raises: `MlError.MlError` on invalid configuration, insufficient samples, or non-finite input. *)
  val fitUmap : umap_config -> Tensor.f64 -> umap_model

  (* `transformUmap m x` projects unseen samples `x` into the fitted UMAP space via neighbor SGD refinement.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformUmap : umap_model -> Tensor.f64 -> Tensor.f64

  (* `umapEmbedding m` returns the `[nSamples, nComponents]` UMAP training embedding of `m`. *)
  val umapEmbedding : umap_model -> Tensor.f64

  (* `umapInfo m` returns training embedding, fitted curve parameters `(a, b)`, and fuzzy simplicial graph. *)
  val umapInfo : umap_model -> {embedding : Tensor.f64, a : real, b : real, graph : SparseLinAlg.csr_mat}

  (* ---- First-Class `MlPipe` Adapters ---- *)

  (* `asPca cfg` wraps `fitPca cfg` as a first-class `MlPipe.transformer_spec`. *)
  val asPca : pca_config -> MlPipe.transformer_spec

  (* `asIncrementalPca cfg` wraps `fitIncrementalPca cfg` as a first-class `MlPipe.transformer_spec`. *)
  val asIncrementalPca : ipca_config -> MlPipe.transformer_spec

  (* `asTruncatedSvd cfg` wraps dense `fitTruncatedSvd cfg` as a first-class `MlPipe.transformer_spec`. *)
  val asTruncatedSvd : truncated_svd_config -> MlPipe.transformer_spec

  (* `asKernelPca cfg` wraps `fitKernelPca cfg` as a first-class `MlPipe.transformer_spec`. *)
  val asKernelPca : kpca_config -> MlPipe.transformer_spec

  (* `asNmf cfg` wraps `fitNmf cfg` as a first-class `MlPipe.transformer_spec`. *)
  val asNmf : nmf_config -> MlPipe.transformer_spec

  (* `asFastIca cfg` wraps `fitFastIca cfg` as a first-class `MlPipe.transformer_spec`. *)
  val asFastIca : fastica_config -> MlPipe.transformer_spec

  (* `asFactorAnalysis cfg` wraps `fitFactorAnalysis cfg` as a first-class `MlPipe.transformer_spec`. *)
  val asFactorAnalysis : factor_analysis_config -> MlPipe.transformer_spec

  (* `asDictionaryLearning cfg` wraps `fitDictionaryLearning cfg` as a first-class `MlPipe.transformer_spec`. *)
  val asDictionaryLearning : dict_learning_config -> MlPipe.transformer_spec

  (* `asIsomap cfg` wraps `fitIsomap cfg` as a first-class `MlPipe.transformer_spec`. *)
  val asIsomap : isomap_config -> MlPipe.transformer_spec

  (* `asLle cfg` wraps `fitLle cfg` as a first-class `MlPipe.transformer_spec`. *)
  val asLle : lle_config -> MlPipe.transformer_spec

  (* `asUmap cfg` wraps `fitUmap cfg` as a first-class `MlPipe.transformer_spec`. *)
  val asUmap : umap_config -> MlPipe.transformer_spec
end
