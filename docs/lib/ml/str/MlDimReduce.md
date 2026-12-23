# structure MlDimReduce

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlDimReduce**

|  |  |
| --- | --- |
| Signature | [`ML_DIM_REDUCE`](../sig/ML_DIM_REDUCE.md) |
| Status | required |
| Members | 131 |
| Tests | not listed |
| Source | [lib/ml/ml\_dim\_reduce.sml](../../../../lib/ml/ml_dim_reduce.sml) |

## Synopsis

```sml
structure MlDimReduce :> ML_DIM_REDUCE
```

Linear and nonlinear dimensionality reduction, matrix factorization, and
manifold learning algorithms: PCA (Full and Randomized SVD), Incremental PCA,
Truncated SVD, Kernel PCA, NMF (MU and HALS CD), FastICA, Factor Analysis,
Dictionary Learning, Sparse Coder, MDS (Classical and SMACOF), Isomap, LLE,
Spectral Embedding, t-SNE (Exact and Barnes-Hut), and UMAP.

## Members

What each means is on [`ML_DIM_REDUCE`](../sig/ML_DIM_REDUCE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`dict_learning_config`](../sig/ML_DIM_REDUCE.md#type-dict_learning_config) | `{alpha : real, codeAlgo : sparse_code_algo, maxIter : int, nComponents : int, nNonzeroCoefs : int option, seed : Word64.word, tol : real}` |
| type | [`dict_learning_model`](../sig/ML_DIM_REDUCE.md#type-dict_learning_model) | *a type of its own* |
| datatype | [`dissimilarity_mode`](../sig/ML_DIM_REDUCE.md#type-dissimilarity_mode) | `EuclideanDissimilarity` &#124; `PrecomputedDissimilarity` |
| datatype | [`embed_affinity`](../sig/ML_DIM_REDUCE.md#type-embed_affinity) | `NearestNeighborsEmbed` &#124; `RbfEmbed` |
| type | [`factor_analysis_config`](../sig/ML_DIM_REDUCE.md#type-factor_analysis_config) | `{maxIter : int, nComponents : int option, svdFlip : bool, tol : real}` |
| type | [`factor_analysis_model`](../sig/ML_DIM_REDUCE.md#type-factor_analysis_model) | *a type of its own* |
| type | [`fastica_config`](../sig/ML_DIM_REDUCE.md#type-fastica_config) | `{algorithm : ica_algo, funKind : ica_fun, maxIter : int, nComponents : int option, seed : Word64.word, tol : real, whiten : bool}` |
| type | [`fastica_model`](../sig/ML_DIM_REDUCE.md#type-fastica_model) | *a type of its own* |
| datatype | [`ica_algo`](../sig/ML_DIM_REDUCE.md#type-ica_algo) | `ParallelIca` &#124; `DeflationIca` |
| datatype | [`ica_fun`](../sig/ML_DIM_REDUCE.md#type-ica_fun) | `LogCosh` &#124; `ExpFun` &#124; `CubeFun` |
| type | [`ipca_config`](../sig/ML_DIM_REDUCE.md#type-ipca_config) | `{batchSize : int option, nComponents : int option, whiten : bool}` |
| type | [`ipca_model`](../sig/ML_DIM_REDUCE.md#type-ipca_model) | *a type of its own* |
| type | [`isomap_config`](../sig/ML_DIM_REDUCE.md#type-isomap_config) | `{metric : MlNeighbors.distance_metric, nComponents : int, nNeighbors : int, neighborAlgo : MlNeighbors.neighbor_algo}` |
| type | [`isomap_model`](../sig/ML_DIM_REDUCE.md#type-isomap_model) | *a type of its own* |
| type | [`kpca_config`](../sig/ML_DIM_REDUCE.md#type-kpca_config) | `{alpha : real, fitInverseTransform : bool, kernel : kpca_kernel, nComponents : int option}` |
| datatype | [`kpca_kernel`](../sig/ML_DIM_REDUCE.md#type-kpca_kernel) | `KpcaLinear` &#124; `KpcaRbf` &#124; `KpcaPoly` &#124; `KpcaSigmoid` &#124; `KpcaCosine` |
| type | [`kpca_model`](../sig/ML_DIM_REDUCE.md#type-kpca_model) | *a type of its own* |
| type | [`lle_config`](../sig/ML_DIM_REDUCE.md#type-lle_config) | `{nComponents : int, nNeighbors : int, neighborAlgo : MlNeighbors.neighbor_algo, reg : real}` |
| type | [`lle_model`](../sig/ML_DIM_REDUCE.md#type-lle_model) | *a type of its own* |
| type | [`mds_config`](../sig/ML_DIM_REDUCE.md#type-mds_config) | `{dissimilarity : dissimilarity_mode, eps : real, maxIter : int, metric : bool, mode : mds_mode, nComponents : int, nInit : int, seed : Word64.word}` |
| datatype | [`mds_mode`](../sig/ML_DIM_REDUCE.md#type-mds_mode) | `ClassicalMds` &#124; `SmacofMds` |
| type | [`mds_result`](../sig/ML_DIM_REDUCE.md#type-mds_result) | *a type of its own* |
| type | [`nmf_config`](../sig/ML_DIM_REDUCE.md#type-nmf_config) | `{alphaH : real, alphaW : real, betaLoss : nmf_loss, init : nmf_init, l1Ratio : real, maxIter : int, nComponents : int, seed : Word64.word, solver : nmf_solver, tol : real}` |
| datatype | [`nmf_init`](../sig/ML_DIM_REDUCE.md#type-nmf_init) | `Nndsvd` &#124; `Nndsvda` &#124; `Nndsvdar` &#124; `RandomNmf` |
| datatype | [`nmf_loss`](../sig/ML_DIM_REDUCE.md#type-nmf_loss) | `FrobeniusLoss` &#124; `KlDivergence` |
| type | [`nmf_model`](../sig/ML_DIM_REDUCE.md#type-nmf_model) | *a type of its own* |
| datatype | [`nmf_solver`](../sig/ML_DIM_REDUCE.md#type-nmf_solver) | `NmfMu` &#124; `NmfCd` |
| type | [`pca_config`](../sig/ML_DIM_REDUCE.md#type-pca_config) | `{iteratedPower : int, nComponents : int option, seed : Word64.word, svdSolver : svd_solver, whiten : bool}` |
| type | [`pca_model`](../sig/ML_DIM_REDUCE.md#type-pca_model) | *a type of its own* |
| datatype | [`sparse_code_algo`](../sig/ML_DIM_REDUCE.md#type-sparse_code_algo) | `OmpCode` &#124; `LassoCdCode` |
| type | [`sparse_coder_config`](../sig/ML_DIM_REDUCE.md#type-sparse_coder_config) | `{algorithm : sparse_code_algo, alpha : real, maxIter : int, nNonzeroCoefs : int option, tol : real}` |
| type | [`sparse_coder_model`](../sig/ML_DIM_REDUCE.md#type-sparse_coder_model) | *a type of its own* |
| type | [`spectral_embed_config`](../sig/ML_DIM_REDUCE.md#type-spectral_embed_config) | `{affinity : embed_affinity, gamma : real option, nComponents : int, nNeighbors : int option, seed : Word64.word}` |
| type | [`spectral_embed_result`](../sig/ML_DIM_REDUCE.md#type-spectral_embed_result) | *a type of its own* |
| datatype | [`svd_solver`](../sig/ML_DIM_REDUCE.md#type-svd_solver) | `AutoSvd` &#124; `FullSvd` &#124; `RandomizedSvd` |
| type | [`truncated_svd_config`](../sig/ML_DIM_REDUCE.md#type-truncated_svd_config) | `{nComponents : int, nIter : int, seed : Word64.word}` |
| type | [`truncated_svd_model`](../sig/ML_DIM_REDUCE.md#type-truncated_svd_model) | *a type of its own* |
| type | [`tsne_config`](../sig/ML_DIM_REDUCE.md#type-tsne_config) | `{angle : real, earlyExaggeration : real, init : string, learningRate : real, method : tsne_method, nComponents : int, nIter : int, perplexity : real, seed : Word64.word}` |
| datatype | [`tsne_method`](../sig/ML_DIM_REDUCE.md#type-tsne_method) | `ExactTsne` &#124; `BarnesHutTsne` |
| type | [`tsne_result`](../sig/ML_DIM_REDUCE.md#type-tsne_result) | *a type of its own* |
| type | [`umap_config`](../sig/ML_DIM_REDUCE.md#type-umap_config) | `{learningRate : real, metric : MlNeighbors.distance_metric, minDist : real, nComponents : int, nEpochs : int, nNeighbors : int, negativeSampleRate : int, seed : Word64.word, spread : real}` |
| type | [`umap_model`](../sig/ML_DIM_REDUCE.md#type-umap_model) | *a type of its own* |
| val | [`asDictionaryLearning`](../sig/ML_DIM_REDUCE.md#val-asdictionarylearning) | `dict_learning_config -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asFactorAnalysis`](../sig/ML_DIM_REDUCE.md#val-asfactoranalysis) | `factor_analysis_config -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asFastIca`](../sig/ML_DIM_REDUCE.md#val-asfastica) | `fastica_config -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asIncrementalPca`](../sig/ML_DIM_REDUCE.md#val-asincrementalpca) | `ipca_config -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asIsomap`](../sig/ML_DIM_REDUCE.md#val-asisomap) | `isomap_config -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asKernelPca`](../sig/ML_DIM_REDUCE.md#val-askernelpca) | `kpca_config -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asLle`](../sig/ML_DIM_REDUCE.md#val-aslle) | `lle_config -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asNmf`](../sig/ML_DIM_REDUCE.md#val-asnmf) | `nmf_config -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asPca`](../sig/ML_DIM_REDUCE.md#val-aspca) | `pca_config -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asTruncatedSvd`](../sig/ML_DIM_REDUCE.md#val-astruncatedsvd) | `truncated_svd_config -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asUmap`](../sig/ML_DIM_REDUCE.md#val-asumap) | `umap_config -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`defaultDictLearningConfig`](../sig/ML_DIM_REDUCE.md#val-defaultdictlearningconfig) | `dict_learning_config` |
| val | [`defaultFactorAnalysisConfig`](../sig/ML_DIM_REDUCE.md#val-defaultfactoranalysisconfig) | `factor_analysis_config` |
| val | [`defaultFastIcaConfig`](../sig/ML_DIM_REDUCE.md#val-defaultfasticaconfig) | `fastica_config` |
| val | [`defaultIpcaConfig`](../sig/ML_DIM_REDUCE.md#val-defaultipcaconfig) | `ipca_config` |
| val | [`defaultIsomapConfig`](../sig/ML_DIM_REDUCE.md#val-defaultisomapconfig) | `isomap_config` |
| val | [`defaultKpcaConfig`](../sig/ML_DIM_REDUCE.md#val-defaultkpcaconfig) | `kpca_config` |
| val | [`defaultLleConfig`](../sig/ML_DIM_REDUCE.md#val-defaultlleconfig) | `lle_config` |
| val | [`defaultMdsConfig`](../sig/ML_DIM_REDUCE.md#val-defaultmdsconfig) | `mds_config` |
| val | [`defaultNmfConfig`](../sig/ML_DIM_REDUCE.md#val-defaultnmfconfig) | `nmf_config` |
| val | [`defaultPcaConfig`](../sig/ML_DIM_REDUCE.md#val-defaultpcaconfig) | `pca_config` |
| val | [`defaultSparseCoderConfig`](../sig/ML_DIM_REDUCE.md#val-defaultsparsecoderconfig) | `sparse_coder_config` |
| val | [`defaultSpectralEmbedConfig`](../sig/ML_DIM_REDUCE.md#val-defaultspectralembedconfig) | `spectral_embed_config` |
| val | [`defaultTruncatedSvdConfig`](../sig/ML_DIM_REDUCE.md#val-defaulttruncatedsvdconfig) | `truncated_svd_config` |
| val | [`defaultTsneConfig`](../sig/ML_DIM_REDUCE.md#val-defaulttsneconfig) | `tsne_config` |
| val | [`defaultUmapConfig`](../sig/ML_DIM_REDUCE.md#val-defaultumapconfig) | `umap_config` |
| val | [`dictionaryLearningInfo`](../sig/ML_DIM_REDUCE.md#val-dictionarylearninginfo) | `dict_learning_model -> {components : real Tensor.t, nComponents : int, nIter : int}` |
| val | [`factorAnalysisInfo`](../sig/ML_DIM_REDUCE.md#val-factoranalysisinfo) | `factor_analysis_model -> {components : real Tensor.t, logLikelihood : real, mean : real Tensor.t, nComponents : int, nIter : int, noiseVariance : real Tensor.t}` |
| val | [`fastIcaInfo`](../sig/ML_DIM_REDUCE.md#val-fasticainfo) | `fastica_model -> {components : real Tensor.t, mean : real Tensor.t, mixing : real Tensor.t, nComponents : int, nIter : int}` |
| val | [`fitDictionaryLearning`](../sig/ML_DIM_REDUCE.md#val-fitdictionarylearning) | `dict_learning_config -> real Tensor.t -> dict_learning_model` |
| val | [`fitFactorAnalysis`](../sig/ML_DIM_REDUCE.md#val-fitfactoranalysis) | `factor_analysis_config -> real Tensor.t -> factor_analysis_model` |
| val | [`fitFastIca`](../sig/ML_DIM_REDUCE.md#val-fitfastica) | `fastica_config -> real Tensor.t -> fastica_model` |
| val | [`fitIncrementalPca`](../sig/ML_DIM_REDUCE.md#val-fitincrementalpca) | `ipca_config -> real Tensor.t -> ipca_model` |
| val | [`fitIsomap`](../sig/ML_DIM_REDUCE.md#val-fitisomap) | `isomap_config -> real Tensor.t -> isomap_model` |
| val | [`fitKernelPca`](../sig/ML_DIM_REDUCE.md#val-fitkernelpca) | `kpca_config -> real Tensor.t -> kpca_model` |
| val | [`fitLle`](../sig/ML_DIM_REDUCE.md#val-fitlle) | `lle_config -> real Tensor.t -> lle_model` |
| val | [`fitMds`](../sig/ML_DIM_REDUCE.md#val-fitmds) | `mds_config -> real Tensor.t -> mds_result` |
| val | [`fitNmf`](../sig/ML_DIM_REDUCE.md#val-fitnmf) | `nmf_config -> real Tensor.t -> nmf_model` |
| val | [`fitPca`](../sig/ML_DIM_REDUCE.md#val-fitpca) | `pca_config -> real Tensor.t -> pca_model` |
| val | [`fitSpectralEmbedding`](../sig/ML_DIM_REDUCE.md#val-fitspectralembedding) | `spectral_embed_config -> real Tensor.t -> spectral_embed_result` |
| val | [`fitTruncatedSvd`](../sig/ML_DIM_REDUCE.md#val-fittruncatedsvd) | `truncated_svd_config -> MlMatrix.design -> truncated_svd_model` |
| val | [`fitTsne`](../sig/ML_DIM_REDUCE.md#val-fittsne) | `tsne_config -> real Tensor.t -> tsne_result` |
| val | [`fitUmap`](../sig/ML_DIM_REDUCE.md#val-fitumap) | `umap_config -> real Tensor.t -> umap_model` |
| val | [`fromNmfSpec`](../sig/ML_DIM_REDUCE.md#val-fromnmfspec) | `{betaLoss : nmf_loss, components : real Tensor.t, solver : nmf_solver} -> nmf_model` |
| val | [`fromPcaSpec`](../sig/ML_DIM_REDUCE.md#val-frompcaspec) | `{components : real Tensor.t, explainedVariance : real Tensor.t, explainedVarianceRatio : real Tensor.t, mean : real Tensor.t, singularValues : real Tensor.t, whiten : bool} -> pca_model` |
| val | [`fromTruncatedSvdSpec`](../sig/ML_DIM_REDUCE.md#val-fromtruncatedsvdspec) | `{components : real Tensor.t, explainedVariance : real Tensor.t, explainedVarianceRatio : real Tensor.t, singularValues : real Tensor.t} -> truncated_svd_model` |
| val | [`inverseTransformDictionaryLearning`](../sig/ML_DIM_REDUCE.md#val-inversetransformdictionarylearning) | `dict_learning_model -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformFastIca`](../sig/ML_DIM_REDUCE.md#val-inversetransformfastica) | `fastica_model -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformIncrementalPca`](../sig/ML_DIM_REDUCE.md#val-inversetransformincrementalpca) | `ipca_model -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformKernelPca`](../sig/ML_DIM_REDUCE.md#val-inversetransformkernelpca) | `kpca_model -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformNmf`](../sig/ML_DIM_REDUCE.md#val-inversetransformnmf) | `nmf_model -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformPca`](../sig/ML_DIM_REDUCE.md#val-inversetransformpca) | `pca_model -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformTruncatedSvd`](../sig/ML_DIM_REDUCE.md#val-inversetransformtruncatedsvd) | `truncated_svd_model -> real Tensor.t -> real Tensor.t` |
| val | [`ipcaInfo`](../sig/ML_DIM_REDUCE.md#val-ipcainfo) | `ipca_model -> {components : real Tensor.t, explainedVariance : real Tensor.t, explainedVarianceRatio : real Tensor.t, mean : real Tensor.t, nComponents : int, nSamplesSeen : int, singularValues : real Tensor.t}` |
| val | [`isomapEmbedding`](../sig/ML_DIM_REDUCE.md#val-isomapembedding) | `isomap_model -> real Tensor.t` |
| val | [`isomapInfo`](../sig/ML_DIM_REDUCE.md#val-isomapinfo) | `isomap_model -> {distMatrix : real Tensor.t, embedding : real Tensor.t, reconstructionError : real}` |
| val | [`kernelPcaInfo`](../sig/ML_DIM_REDUCE.md#val-kernelpcainfo) | `kpca_model -> {alphas : real Tensor.t, eigenvalues : real Tensor.t, nComponents : int}` |
| val | [`lleEmbedding`](../sig/ML_DIM_REDUCE.md#val-lleembedding) | `lle_model -> real Tensor.t` |
| val | [`lleReconstructionError`](../sig/ML_DIM_REDUCE.md#val-llereconstructionerror) | `lle_model -> real` |
| val | [`makeSparseCoder`](../sig/ML_DIM_REDUCE.md#val-makesparsecoder) | `sparse_coder_config -> real Tensor.t -> sparse_coder_model` |
| val | [`mdsEmbedding`](../sig/ML_DIM_REDUCE.md#val-mdsembedding) | `mds_result -> real Tensor.t` |
| val | [`mdsNIter`](../sig/ML_DIM_REDUCE.md#val-mdsniter) | `mds_result -> int` |
| val | [`mdsStress`](../sig/ML_DIM_REDUCE.md#val-mdsstress) | `mds_result -> real` |
| val | [`nmfComponents`](../sig/ML_DIM_REDUCE.md#val-nmfcomponents) | `nmf_model -> real Tensor.t` |
| val | [`nmfInfo`](../sig/ML_DIM_REDUCE.md#val-nmfinfo) | `nmf_model -> {components : real Tensor.t, nComponents : int, nIter : int, reconstructionErr : real}` |
| val | [`partialFitIncrementalPca`](../sig/ML_DIM_REDUCE.md#val-partialfitincrementalpca) | `ipca_config -> ipca_model option -> real Tensor.t -> ipca_model` |
| val | [`pcaComponents`](../sig/ML_DIM_REDUCE.md#val-pcacomponents) | `pca_model -> real Tensor.t` |
| val | [`pcaExplainedVariance`](../sig/ML_DIM_REDUCE.md#val-pcaexplainedvariance) | `pca_model -> real Tensor.t` |
| val | [`pcaInfo`](../sig/ML_DIM_REDUCE.md#val-pcainfo) | `pca_model -> {components : real Tensor.t, explainedVariance : real Tensor.t, explainedVarianceRatio : real Tensor.t, mean : real Tensor.t, nComponents : int, singularValues : real Tensor.t}` |
| val | [`pcaWhiten`](../sig/ML_DIM_REDUCE.md#val-pcawhiten) | `pca_model -> bool` |
| val | [`spectralEmbedAffinity`](../sig/ML_DIM_REDUCE.md#val-spectralembedaffinity) | `spectral_embed_result -> SparseLinAlg.csr_mat` |
| val | [`spectralEmbedding`](../sig/ML_DIM_REDUCE.md#val-spectralembedding) | `spectral_embed_result -> real Tensor.t` |
| val | [`transformDictionaryLearning`](../sig/ML_DIM_REDUCE.md#val-transformdictionarylearning) | `dict_learning_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformFactorAnalysis`](../sig/ML_DIM_REDUCE.md#val-transformfactoranalysis) | `factor_analysis_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformFastIca`](../sig/ML_DIM_REDUCE.md#val-transformfastica) | `fastica_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformIncrementalPca`](../sig/ML_DIM_REDUCE.md#val-transformincrementalpca) | `ipca_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformIsomap`](../sig/ML_DIM_REDUCE.md#val-transformisomap) | `isomap_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformKernelPca`](../sig/ML_DIM_REDUCE.md#val-transformkernelpca) | `kpca_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformLle`](../sig/ML_DIM_REDUCE.md#val-transformlle) | `lle_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformNmf`](../sig/ML_DIM_REDUCE.md#val-transformnmf) | `nmf_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformPca`](../sig/ML_DIM_REDUCE.md#val-transformpca) | `pca_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformSparseCoder`](../sig/ML_DIM_REDUCE.md#val-transformsparsecoder) | `sparse_coder_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformTruncatedSvd`](../sig/ML_DIM_REDUCE.md#val-transformtruncatedsvd) | `truncated_svd_model -> MlMatrix.design -> real Tensor.t` |
| val | [`transformUmap`](../sig/ML_DIM_REDUCE.md#val-transformumap) | `umap_model -> real Tensor.t -> real Tensor.t` |
| val | [`truncatedSvdInfo`](../sig/ML_DIM_REDUCE.md#val-truncatedsvdinfo) | `truncated_svd_model -> {components : real Tensor.t, explainedVariance : real Tensor.t, explainedVarianceRatio : real Tensor.t, nComponents : int, singularValues : real Tensor.t}` |
| val | [`tsneEmbedding`](../sig/ML_DIM_REDUCE.md#val-tsneembedding) | `tsne_result -> real Tensor.t` |
| val | [`tsneInfo`](../sig/ML_DIM_REDUCE.md#val-tsneinfo) | `tsne_result -> {embedding : real Tensor.t, klDivergence : real, nIter : int}` |
| val | [`umapEmbedding`](../sig/ML_DIM_REDUCE.md#val-umapembedding) | `umap_model -> real Tensor.t` |
| val | [`umapInfo`](../sig/ML_DIM_REDUCE.md#val-umapinfo) | `umap_model -> {a : real, b : real, embedding : real Tensor.t, graph : SparseLinAlg.csr_mat}` |

---

<sub>Generated by runedoc from lib/ml/ml\_dim\_reduce.sml; do not edit.</sub>
