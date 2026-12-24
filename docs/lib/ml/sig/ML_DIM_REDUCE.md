# signature ML_DIM_REDUCE

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_DIM_REDUCE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 131 of 131 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_dim\_reduce\_sig.sml](../../../../lib/ml/ml_dim_reduce_sig.sml) |

## Synopsis

```sml
signature ML_DIM_REDUCE
structure MlDimReduce :> ML_DIM_REDUCE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlDimReduce`](../str/MlDimReduce.md) | Linear and nonlinear dimensionality reduction, matrix factorization, and manifold learning algorithms: PCA (Full and Randomized SVD), Incremental PCA, Truncated SVD, Kernel PCA, NMF (MU and HALS CD), FastICA, Factor Analysis, Dictionary Learning, Sparse Coder, MDS (Classical and SMACOF), Isomap, LLE, Spectral Embedding, t-SNE (Exact and Barnes-Hut), and UMAP. | [lib/ml/ml\_dim\_reduce.sml](../../../../lib/ml/ml_dim_reduce.sml) |

Linear and nonlinear dimensionality reduction, matrix factorization, and
manifold learning algorithms: PCA (Full and Randomized SVD), Incremental PCA,
Truncated SVD, Kernel PCA, NMF (MU and HALS CD), FastICA, Factor Analysis,
Dictionary Learning, Sparse Coder, MDS (Classical and SMACOF), Isomap, LLE,
Spectral Embedding, t-SNE (Exact and Barnes-Hut), and UMAP.

External equivalents: `scikit-learn` (sklearn.decomposition,
sklearn.manifold), `umap-learn`, R `prcomp`/`NMF`/`fastICA`/`Rtsne`,
Julia MultivariateStats.jl/ManifoldLearning.jl, Rust `linfa-reduction`.

## Contents

[Principal Component Analysis &amp; Incremental PCA](#principal-component-analysis--incremental-pca) &middot;
[Truncated SVD &amp; Kernel PCA](#truncated-svd--kernel-pca) &middot;
[NMF, FastICA, Factor Analysis, Dictionary Learning &amp; Sparse Coder](#nmf-fastica-factor-analysis-dictionary-learning--sparse-coder) &middot;
[Manifold Learning: MDS, Isomap, LLE, Spectral Embedding, t-SNE, UMAP](#manifold-learning-mds-isomap-lle-spectral-embedding-t-sne-umap) &middot;
[First-Class \`MlPipe\` Adapters](#first-class-mlpipe-adapters)

## Interface

<pre>
signature ML_DIM_REDUCE =
sig
  datatype <a href="#type-svd_solver">svd_solver</a> =
      <a href="#con-autosvd">AutoSvd</a>
    | <a href="#con-fullsvd">FullSvd</a>
    | <a href="#con-randomizedsvd">RandomizedSvd</a>
  datatype <a href="#type-kpca_kernel">kpca_kernel</a> =
      <a href="#con-kpcalinear">KpcaLinear</a>
    | <a href="#con-kpcarbf">KpcaRbf</a> of real option
    | <a href="#con-kpcapoly">KpcaPoly</a> of {<a href="#fld-kpcapoly.degree">degree</a> : int, <a href="#fld-kpcapoly.gamma">gamma</a> : real option, <a href="#fld-kpcapoly.coef0">coef0</a> : real}
    | <a href="#con-kpcasigmoid">KpcaSigmoid</a> of {<a href="#fld-kpcasigmoid.gamma">gamma</a> : real option, <a href="#fld-kpcasigmoid.coef0">coef0</a> : real}
    | <a href="#con-kpcacosine">KpcaCosine</a>
  datatype <a href="#type-nmf_solver">nmf_solver</a> =
      <a href="#con-nmfmu">NmfMu</a>
    | <a href="#con-nmfcd">NmfCd</a>
  datatype <a href="#type-nmf_loss">nmf_loss</a> =
      <a href="#con-frobeniusloss">FrobeniusLoss</a>
    | <a href="#con-kldivergence">KlDivergence</a>
  datatype <a href="#type-nmf_init">nmf_init</a> =
      <a href="#con-nndsvd">Nndsvd</a>
    | <a href="#con-nndsvda">Nndsvda</a>
    | <a href="#con-nndsvdar">Nndsvdar</a>
    | <a href="#con-randomnmf">RandomNmf</a>
  datatype <a href="#type-ica_algo">ica_algo</a> =
      <a href="#con-parallelica">ParallelIca</a>
    | <a href="#con-deflationica">DeflationIca</a>
  datatype <a href="#type-ica_fun">ica_fun</a> =
      <a href="#con-logcosh">LogCosh</a> of real
    | <a href="#con-expfun">ExpFun</a>
    | <a href="#con-cubefun">CubeFun</a>
  datatype <a href="#type-sparse_code_algo">sparse_code_algo</a> =
      <a href="#con-ompcode">OmpCode</a>
    | <a href="#con-lassocdcode">LassoCdCode</a>
  datatype <a href="#type-mds_mode">mds_mode</a> =
      <a href="#con-classicalmds">ClassicalMds</a>
    | <a href="#con-smacofmds">SmacofMds</a>
  datatype <a href="#type-dissimilarity_mode">dissimilarity_mode</a> =
      <a href="#con-euclideandissimilarity">EuclideanDissimilarity</a>
    | <a href="#con-precomputeddissimilarity">PrecomputedDissimilarity</a>
  datatype <a href="#type-embed_affinity">embed_affinity</a> =
      <a href="#con-nearestneighborsembed">NearestNeighborsEmbed</a>
    | <a href="#con-rbfembed">RbfEmbed</a>
  datatype <a href="#type-tsne_method">tsne_method</a> =
      <a href="#con-exacttsne">ExactTsne</a>
    | <a href="#con-barneshuttsne">BarnesHutTsne</a>
  type <a href="#type-pca_config">pca_config</a> = {
    <a href="#fld-pca_config.ncomponents">nComponents</a> : int option,
    <a href="#fld-pca_config.svdsolver">svdSolver</a> : svd_solver,
    <a href="#fld-pca_config.whiten">whiten</a> : bool,
    <a href="#fld-pca_config.iteratedpower">iteratedPower</a> : int,
    <a href="#fld-pca_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-ipca_config">ipca_config</a> = {
    <a href="#fld-ipca_config.ncomponents">nComponents</a> : int option,
    <a href="#fld-ipca_config.batchsize">batchSize</a> : int option,
    <a href="#fld-ipca_config.whiten">whiten</a> : bool
  }
  type <a href="#type-truncated_svd_config">truncated_svd_config</a> = {
    <a href="#fld-truncated_svd_config.ncomponents">nComponents</a> : int,
    <a href="#fld-truncated_svd_config.niter">nIter</a> : int,
    <a href="#fld-truncated_svd_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-kpca_config">kpca_config</a> = {
    <a href="#fld-kpca_config.ncomponents">nComponents</a> : int option,
    <a href="#fld-kpca_config.kernel">kernel</a> : kpca_kernel,
    <a href="#fld-kpca_config.fitinversetransform">fitInverseTransform</a> : bool,
    <a href="#fld-kpca_config.alpha">alpha</a> : real
  }
  type <a href="#type-nmf_config">nmf_config</a> = {
    <a href="#fld-nmf_config.ncomponents">nComponents</a> : int,
    <a href="#fld-nmf_config.solver">solver</a> : nmf_solver,
    <a href="#fld-nmf_config.betaloss">betaLoss</a> : nmf_loss,
    <a href="#fld-nmf_config.init">init</a> : nmf_init,
    <a href="#fld-nmf_config.tol">tol</a> : real,
    <a href="#fld-nmf_config.maxiter">maxIter</a> : int,
    <a href="#fld-nmf_config.alphaw">alphaW</a> : real,
    <a href="#fld-nmf_config.alphah">alphaH</a> : real,
    <a href="#fld-nmf_config.l1ratio">l1Ratio</a> : real,
    <a href="#fld-nmf_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-fastica_config">fastica_config</a> = {
    <a href="#fld-fastica_config.ncomponents">nComponents</a> : int option,
    <a href="#fld-fastica_config.algorithm">algorithm</a> : ica_algo,
    <a href="#fld-fastica_config.whiten">whiten</a> : bool,
    <a href="#fld-fastica_config.funkind">funKind</a> : ica_fun,
    <a href="#fld-fastica_config.maxiter">maxIter</a> : int,
    <a href="#fld-fastica_config.tol">tol</a> : real,
    <a href="#fld-fastica_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-factor_analysis_config">factor_analysis_config</a> = {
    <a href="#fld-factor_analysis_config.ncomponents">nComponents</a> : int option,
    <a href="#fld-factor_analysis_config.tol">tol</a> : real,
    <a href="#fld-factor_analysis_config.maxiter">maxIter</a> : int,
    <a href="#fld-factor_analysis_config.svdflip">svdFlip</a> : bool
  }
  type <a href="#type-sparse_coder_config">sparse_coder_config</a> = {
    <a href="#fld-sparse_coder_config.algorithm">algorithm</a> : sparse_code_algo,
    <a href="#fld-sparse_coder_config.nnonzerocoefs">nNonzeroCoefs</a> : int option,
    <a href="#fld-sparse_coder_config.alpha">alpha</a> : real,
    <a href="#fld-sparse_coder_config.maxiter">maxIter</a> : int,
    <a href="#fld-sparse_coder_config.tol">tol</a> : real
  }
  type <a href="#type-dict_learning_config">dict_learning_config</a> = {
    <a href="#fld-dict_learning_config.ncomponents">nComponents</a> : int,
    <a href="#fld-dict_learning_config.alpha">alpha</a> : real,
    <a href="#fld-dict_learning_config.maxiter">maxIter</a> : int,
    <a href="#fld-dict_learning_config.tol">tol</a> : real,
    <a href="#fld-dict_learning_config.codealgo">codeAlgo</a> : sparse_code_algo,
    <a href="#fld-dict_learning_config.nnonzerocoefs">nNonzeroCoefs</a> : int option,
    <a href="#fld-dict_learning_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-mds_config">mds_config</a> = {
    <a href="#fld-mds_config.ncomponents">nComponents</a> : int,
    <a href="#fld-mds_config.mode">mode</a> : mds_mode,
    <a href="#fld-mds_config.metric">metric</a> : bool,
    <a href="#fld-mds_config.dissimilarity">dissimilarity</a> : dissimilarity_mode,
    <a href="#fld-mds_config.ninit">nInit</a> : int,
    <a href="#fld-mds_config.maxiter">maxIter</a> : int,
    <a href="#fld-mds_config.eps">eps</a> : real,
    <a href="#fld-mds_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-isomap_config">isomap_config</a> = {
    <a href="#fld-isomap_config.nneighbors">nNeighbors</a> : int,
    <a href="#fld-isomap_config.ncomponents">nComponents</a> : int,
    <a href="#fld-isomap_config.metric">metric</a> : MlNeighbors.distance_metric,
    <a href="#fld-isomap_config.neighboralgo">neighborAlgo</a> : MlNeighbors.neighbor_algo
  }
  type <a href="#type-lle_config">lle_config</a> = {
    <a href="#fld-lle_config.nneighbors">nNeighbors</a> : int,
    <a href="#fld-lle_config.ncomponents">nComponents</a> : int,
    <a href="#fld-lle_config.reg">reg</a> : real,
    <a href="#fld-lle_config.neighboralgo">neighborAlgo</a> : MlNeighbors.neighbor_algo
  }
  type <a href="#type-spectral_embed_config">spectral_embed_config</a> = {
    <a href="#fld-spectral_embed_config.ncomponents">nComponents</a> : int,
    <a href="#fld-spectral_embed_config.affinity">affinity</a> : embed_affinity,
    <a href="#fld-spectral_embed_config.gamma">gamma</a> : real option,
    <a href="#fld-spectral_embed_config.nneighbors">nNeighbors</a> : int option,
    <a href="#fld-spectral_embed_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-tsne_config">tsne_config</a> = {
    <a href="#fld-tsne_config.ncomponents">nComponents</a> : int,
    <a href="#fld-tsne_config.perplexity">perplexity</a> : real,
    <a href="#fld-tsne_config.earlyexaggeration">earlyExaggeration</a> : real,
    <a href="#fld-tsne_config.learningrate">learningRate</a> : real,
    <a href="#fld-tsne_config.niter">nIter</a> : int,
    <a href="#fld-tsne_config.method">method</a> : tsne_method,
    <a href="#fld-tsne_config.angle">angle</a> : real,
    <a href="#fld-tsne_config.init">init</a> : string,
    <a href="#fld-tsne_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-umap_config">umap_config</a> = {
    <a href="#fld-umap_config.nneighbors">nNeighbors</a> : int,
    <a href="#fld-umap_config.ncomponents">nComponents</a> : int,
    <a href="#fld-umap_config.mindist">minDist</a> : real,
    <a href="#fld-umap_config.spread">spread</a> : real,
    <a href="#fld-umap_config.nepochs">nEpochs</a> : int,
    <a href="#fld-umap_config.learningrate">learningRate</a> : real,
    <a href="#fld-umap_config.negativesamplerate">negativeSampleRate</a> : int,
    <a href="#fld-umap_config.metric">metric</a> : MlNeighbors.distance_metric,
    <a href="#fld-umap_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-pca_model">pca_model</a>
  type <a href="#type-ipca_model">ipca_model</a>
  type <a href="#type-truncated_svd_model">truncated_svd_model</a>
  type <a href="#type-kpca_model">kpca_model</a>
  type <a href="#type-nmf_model">nmf_model</a>
  type <a href="#type-fastica_model">fastica_model</a>
  type <a href="#type-factor_analysis_model">factor_analysis_model</a>
  type <a href="#type-sparse_coder_model">sparse_coder_model</a>
  type <a href="#type-dict_learning_model">dict_learning_model</a>
  type <a href="#type-mds_result">mds_result</a>
  type <a href="#type-isomap_model">isomap_model</a>
  type <a href="#type-lle_model">lle_model</a>
  type <a href="#type-spectral_embed_result">spectral_embed_result</a>
  type <a href="#type-tsne_result">tsne_result</a>
  type <a href="#type-umap_model">umap_model</a>
  val <a href="#val-defaultpcaconfig">defaultPcaConfig</a> : pca_config
  val <a href="#val-defaultipcaconfig">defaultIpcaConfig</a> : ipca_config
  val <a href="#val-defaulttruncatedsvdconfig">defaultTruncatedSvdConfig</a> : truncated_svd_config
  val <a href="#val-defaultkpcaconfig">defaultKpcaConfig</a> : kpca_config
  val <a href="#val-defaultnmfconfig">defaultNmfConfig</a> : nmf_config
  val <a href="#val-defaultfasticaconfig">defaultFastIcaConfig</a> : fastica_config
  val <a href="#val-defaultfactoranalysisconfig">defaultFactorAnalysisConfig</a> : factor_analysis_config
  val <a href="#val-defaultsparsecoderconfig">defaultSparseCoderConfig</a> : sparse_coder_config
  val <a href="#val-defaultdictlearningconfig">defaultDictLearningConfig</a> : dict_learning_config
  val <a href="#val-defaultmdsconfig">defaultMdsConfig</a> : mds_config
  val <a href="#val-defaultisomapconfig">defaultIsomapConfig</a> : isomap_config
  val <a href="#val-defaultlleconfig">defaultLleConfig</a> : lle_config
  val <a href="#val-defaultspectralembedconfig">defaultSpectralEmbedConfig</a> : spectral_embed_config
  val <a href="#val-defaulttsneconfig">defaultTsneConfig</a> : tsne_config
  val <a href="#val-defaultumapconfig">defaultUmapConfig</a> : umap_config
  val <a href="#val-fitpca">fitPca</a> : pca_config -&gt; Tensor.f64 -&gt; pca_model
  val <a href="#val-transformpca">transformPca</a> : pca_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformpca">inverseTransformPca</a> : pca_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-pcainfo">pcaInfo</a> : pca_model -&gt; {
    <a href="#fld-pcainfo.components">components</a> : Tensor.f64,
    <a href="#fld-pcainfo.explainedvariance">explainedVariance</a> : Tensor.f64,
    <a href="#fld-pcainfo.explainedvarianceratio">explainedVarianceRatio</a> : Tensor.f64,
    <a href="#fld-pcainfo.singularvalues">singularValues</a> : Tensor.f64,
    <a href="#fld-pcainfo.mean">mean</a> : Tensor.f64,
    <a href="#fld-pcainfo.ncomponents">nComponents</a> : int
  }
  val <a href="#val-pcacomponents">pcaComponents</a> : pca_model -&gt; Tensor.f64
  val <a href="#val-pcaexplainedvariance">pcaExplainedVariance</a> : pca_model -&gt; Tensor.f64
  val <a href="#val-pcawhiten">pcaWhiten</a> : pca_model -&gt; bool
  val <a href="#val-frompcaspec">fromPcaSpec</a> : {
    <a href="#fld-frompcaspec.components">components</a> : Tensor.f64,
    <a href="#fld-frompcaspec.explainedvariance">explainedVariance</a> : Tensor.f64,
    <a href="#fld-frompcaspec.explainedvarianceratio">explainedVarianceRatio</a> : Tensor.f64,
    <a href="#fld-frompcaspec.singularvalues">singularValues</a> : Tensor.f64,
    <a href="#fld-frompcaspec.mean">mean</a> : Tensor.f64,
    <a href="#fld-frompcaspec.whiten">whiten</a> : bool
  } -&gt; pca_model
  val <a href="#val-fitincrementalpca">fitIncrementalPca</a> : ipca_config -&gt; Tensor.f64 -&gt; ipca_model
  val <a href="#val-partialfitincrementalpca">partialFitIncrementalPca</a> : ipca_config -&gt; ipca_model option -&gt; Tensor.f64 -&gt; ipca_model
  val <a href="#val-transformincrementalpca">transformIncrementalPca</a> : ipca_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformincrementalpca">inverseTransformIncrementalPca</a> : ipca_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-ipcainfo">ipcaInfo</a> : ipca_model -&gt; {
    <a href="#fld-ipcainfo.components">components</a> : Tensor.f64,
    <a href="#fld-ipcainfo.explainedvariance">explainedVariance</a> : Tensor.f64,
    <a href="#fld-ipcainfo.explainedvarianceratio">explainedVarianceRatio</a> : Tensor.f64,
    <a href="#fld-ipcainfo.singularvalues">singularValues</a> : Tensor.f64,
    <a href="#fld-ipcainfo.mean">mean</a> : Tensor.f64,
    <a href="#fld-ipcainfo.ncomponents">nComponents</a> : int,
    <a href="#fld-ipcainfo.nsamplesseen">nSamplesSeen</a> : int
  }
  val <a href="#val-fittruncatedsvd">fitTruncatedSvd</a> : truncated_svd_config -&gt; MlMatrix.design -&gt; truncated_svd_model
  val <a href="#val-transformtruncatedsvd">transformTruncatedSvd</a> : truncated_svd_model -&gt; MlMatrix.design -&gt; Tensor.f64
  val <a href="#val-inversetransformtruncatedsvd">inverseTransformTruncatedSvd</a> : truncated_svd_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-truncatedsvdinfo">truncatedSvdInfo</a> : truncated_svd_model -&gt; {
    <a href="#fld-truncatedsvdinfo.components">components</a> : Tensor.f64,
    <a href="#fld-truncatedsvdinfo.explainedvariance">explainedVariance</a> : Tensor.f64,
    <a href="#fld-truncatedsvdinfo.explainedvarianceratio">explainedVarianceRatio</a> : Tensor.f64,
    <a href="#fld-truncatedsvdinfo.singularvalues">singularValues</a> : Tensor.f64,
    <a href="#fld-truncatedsvdinfo.ncomponents">nComponents</a> : int
  }
  val <a href="#val-fromtruncatedsvdspec">fromTruncatedSvdSpec</a> : {
    <a href="#fld-fromtruncatedsvdspec.components">components</a> : Tensor.f64,
    <a href="#fld-fromtruncatedsvdspec.explainedvariance">explainedVariance</a> : Tensor.f64,
    <a href="#fld-fromtruncatedsvdspec.explainedvarianceratio">explainedVarianceRatio</a> : Tensor.f64,
    <a href="#fld-fromtruncatedsvdspec.singularvalues">singularValues</a> : Tensor.f64
  } -&gt; truncated_svd_model
  val <a href="#val-fitkernelpca">fitKernelPca</a> : kpca_config -&gt; Tensor.f64 -&gt; kpca_model
  val <a href="#val-transformkernelpca">transformKernelPca</a> : kpca_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformkernelpca">inverseTransformKernelPca</a> : kpca_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-kernelpcainfo">kernelPcaInfo</a> : kpca_model -&gt; {<a href="#fld-kernelpcainfo.eigenvalues">eigenvalues</a> : Tensor.f64, <a href="#fld-kernelpcainfo.alphas">alphas</a> : Tensor.f64, <a href="#fld-kernelpcainfo.ncomponents">nComponents</a> : int}
  val <a href="#val-fitnmf">fitNmf</a> : nmf_config -&gt; Tensor.f64 -&gt; nmf_model
  val <a href="#val-transformnmf">transformNmf</a> : nmf_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformnmf">inverseTransformNmf</a> : nmf_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nmfcomponents">nmfComponents</a> : nmf_model -&gt; Tensor.f64
  val <a href="#val-nmfinfo">nmfInfo</a> : nmf_model -&gt; {<a href="#fld-nmfinfo.components">components</a> : Tensor.f64, <a href="#fld-nmfinfo.reconstructionerr">reconstructionErr</a> : real, <a href="#fld-nmfinfo.niter">nIter</a> : int, <a href="#fld-nmfinfo.ncomponents">nComponents</a> : int}
  val <a href="#val-fromnmfspec">fromNmfSpec</a> : {<a href="#fld-fromnmfspec.components">components</a> : Tensor.f64, <a href="#fld-fromnmfspec.betaloss">betaLoss</a> : nmf_loss, <a href="#fld-fromnmfspec.solver">solver</a> : nmf_solver} -&gt; nmf_model
  val <a href="#val-fitfastica">fitFastIca</a> : fastica_config -&gt; Tensor.f64 -&gt; fastica_model
  val <a href="#val-transformfastica">transformFastIca</a> : fastica_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformfastica">inverseTransformFastIca</a> : fastica_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fasticainfo">fastIcaInfo</a> : fastica_model -&gt; {
    <a href="#fld-fasticainfo.components">components</a> : Tensor.f64,
    <a href="#fld-fasticainfo.mixing">mixing</a> : Tensor.f64,
    <a href="#fld-fasticainfo.mean">mean</a> : Tensor.f64,
    <a href="#fld-fasticainfo.niter">nIter</a> : int,
    <a href="#fld-fasticainfo.ncomponents">nComponents</a> : int
  }
  val <a href="#val-fitfactoranalysis">fitFactorAnalysis</a> : factor_analysis_config -&gt; Tensor.f64 -&gt; factor_analysis_model
  val <a href="#val-transformfactoranalysis">transformFactorAnalysis</a> : factor_analysis_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-factoranalysisinfo">factorAnalysisInfo</a> : factor_analysis_model -&gt; {
    <a href="#fld-factoranalysisinfo.components">components</a> : Tensor.f64,
    <a href="#fld-factoranalysisinfo.noisevariance">noiseVariance</a> : Tensor.f64,
    <a href="#fld-factoranalysisinfo.mean">mean</a> : Tensor.f64,
    <a href="#fld-factoranalysisinfo.loglikelihood">logLikelihood</a> : real,
    <a href="#fld-factoranalysisinfo.niter">nIter</a> : int,
    <a href="#fld-factoranalysisinfo.ncomponents">nComponents</a> : int
  }
  val <a href="#val-makesparsecoder">makeSparseCoder</a> : sparse_coder_config -&gt; Tensor.f64 -&gt; sparse_coder_model
  val <a href="#val-transformsparsecoder">transformSparseCoder</a> : sparse_coder_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fitdictionarylearning">fitDictionaryLearning</a> : dict_learning_config -&gt; Tensor.f64 -&gt; dict_learning_model
  val <a href="#val-transformdictionarylearning">transformDictionaryLearning</a> : dict_learning_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformdictionarylearning">inverseTransformDictionaryLearning</a> : dict_learning_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dictionarylearninginfo">dictionaryLearningInfo</a> : dict_learning_model -&gt; {<a href="#fld-dictionarylearninginfo.components">components</a> : Tensor.f64, <a href="#fld-dictionarylearninginfo.niter">nIter</a> : int, <a href="#fld-dictionarylearninginfo.ncomponents">nComponents</a> : int}
  val <a href="#val-fitmds">fitMds</a> : mds_config -&gt; Tensor.f64 -&gt; mds_result
  val <a href="#val-mdsembedding">mdsEmbedding</a> : mds_result -&gt; Tensor.f64
  val <a href="#val-mdsstress">mdsStress</a> : mds_result -&gt; real
  val <a href="#val-mdsniter">mdsNIter</a> : mds_result -&gt; int
  val <a href="#val-fitisomap">fitIsomap</a> : isomap_config -&gt; Tensor.f64 -&gt; isomap_model
  val <a href="#val-transformisomap">transformIsomap</a> : isomap_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-isomapembedding">isomapEmbedding</a> : isomap_model -&gt; Tensor.f64
  val <a href="#val-isomapinfo">isomapInfo</a> : isomap_model -&gt; {<a href="#fld-isomapinfo.embedding">embedding</a> : Tensor.f64, <a href="#fld-isomapinfo.distmatrix">distMatrix</a> : Tensor.f64, <a href="#fld-isomapinfo.reconstructionerror">reconstructionError</a> : real}
  val <a href="#val-fitlle">fitLle</a> : lle_config -&gt; Tensor.f64 -&gt; lle_model
  val <a href="#val-transformlle">transformLle</a> : lle_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-lleembedding">lleEmbedding</a> : lle_model -&gt; Tensor.f64
  val <a href="#val-llereconstructionerror">lleReconstructionError</a> : lle_model -&gt; real
  val <a href="#val-fitspectralembedding">fitSpectralEmbedding</a> : spectral_embed_config -&gt; Tensor.f64 -&gt; spectral_embed_result
  val <a href="#val-spectralembedding">spectralEmbedding</a> : spectral_embed_result -&gt; Tensor.f64
  val <a href="#val-spectralembedaffinity">spectralEmbedAffinity</a> : spectral_embed_result -&gt; SparseLinAlg.csr_mat
  val <a href="#val-fittsne">fitTsne</a> : tsne_config -&gt; Tensor.f64 -&gt; tsne_result
  val <a href="#val-tsneembedding">tsneEmbedding</a> : tsne_result -&gt; Tensor.f64
  val <a href="#val-tsneinfo">tsneInfo</a> : tsne_result -&gt; {<a href="#fld-tsneinfo.embedding">embedding</a> : Tensor.f64, <a href="#fld-tsneinfo.kldivergence">klDivergence</a> : real, <a href="#fld-tsneinfo.niter">nIter</a> : int}
  val <a href="#val-fitumap">fitUmap</a> : umap_config -&gt; Tensor.f64 -&gt; umap_model
  val <a href="#val-transformumap">transformUmap</a> : umap_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-umapembedding">umapEmbedding</a> : umap_model -&gt; Tensor.f64
  val <a href="#val-umapinfo">umapInfo</a> : umap_model -&gt; {<a href="#fld-umapinfo.embedding">embedding</a> : Tensor.f64, <a href="#fld-umapinfo.a">a</a> : real, <a href="#fld-umapinfo.b">b</a> : real, <a href="#fld-umapinfo.graph">graph</a> : SparseLinAlg.csr_mat}
  val <a href="#val-aspca">asPca</a> : pca_config -&gt; MlPipe.transformer_spec
  val <a href="#val-asincrementalpca">asIncrementalPca</a> : ipca_config -&gt; MlPipe.transformer_spec
  val <a href="#val-astruncatedsvd">asTruncatedSvd</a> : truncated_svd_config -&gt; MlPipe.transformer_spec
  val <a href="#val-askernelpca">asKernelPca</a> : kpca_config -&gt; MlPipe.transformer_spec
  val <a href="#val-asnmf">asNmf</a> : nmf_config -&gt; MlPipe.transformer_spec
  val <a href="#val-asfastica">asFastIca</a> : fastica_config -&gt; MlPipe.transformer_spec
  val <a href="#val-asfactoranalysis">asFactorAnalysis</a> : factor_analysis_config -&gt; MlPipe.transformer_spec
  val <a href="#val-asdictionarylearning">asDictionaryLearning</a> : dict_learning_config -&gt; MlPipe.transformer_spec
  val <a href="#val-asisomap">asIsomap</a> : isomap_config -&gt; MlPipe.transformer_spec
  val <a href="#val-aslle">asLle</a> : lle_config -&gt; MlPipe.transformer_spec
  val <a href="#val-asumap">asUmap</a> : umap_config -&gt; MlPipe.transformer_spec
end
</pre>

### <a name="type-svd_solver"></a>`svd_solver`

```sml
datatype svd_solver =
    AutoSvd
  | FullSvd
  | RandomizedSvd
```

SVD backend selector for [`fitPca`](#val-fitpca).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-autosvd"></a>`AutoSvd` |  | Automatically chooses [`FullSvd`](#con-fullsvd) or [`RandomizedSvd`](#con-randomizedsvd) from matrix size. |
| <a name="con-fullsvd"></a>`FullSvd` |  | Exact thin SVD via `Lapack.svd`. |
| <a name="con-randomizedsvd"></a>`RandomizedSvd` |  | Halko-Martinsson-Tropp power-iteration randomized SVD. |

### <a name="type-kpca_kernel"></a>`kpca_kernel`

```sml
datatype kpca_kernel =
    KpcaLinear
  | KpcaRbf of real option
  | KpcaPoly of {degree : int, gamma : real option, coef0 : real}
  | KpcaSigmoid of {gamma : real option, coef0 : real}
  | KpcaCosine
```

Kernel function selector for [`fitKernelPca`](#val-fitkernelpca).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kpcalinear"></a>`KpcaLinear` |  | Linear inner product `x . y`. |
| <a name="con-kpcarbf"></a>`KpcaRbf` | `real option` | Gaussian RBF `exp(-gamma * \|\|x - y\|\|^2)`; `NONE` sets `1 / nFeatures`. |
| <a name="con-kpcapoly"></a>`KpcaPoly` | `{degree : int, gamma : real option, coef0 : real}` | Polynomial `(gamma * (x . y) + coef0)^degree`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kpcapoly.degree"></a>`degree` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kpcapoly.gamma"></a>`gamma` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kpcapoly.coef0"></a>`coef0` | `real` |  |
| <a name="con-kpcasigmoid"></a>`KpcaSigmoid` | `{gamma : real option, coef0 : real}` | Hyperbolic tangent `tanh(gamma * (x . y) + coef0)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kpcasigmoid.gamma"></a>`gamma` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kpcasigmoid.coef0"></a>`coef0` | `real` |  |
| <a name="con-kpcacosine"></a>`KpcaCosine` |  | Cosine similarity `(x . y) / (\|\|x\|\| * \|\|y\|\|)`. |

### <a name="type-nmf_solver"></a>`nmf_solver`

```sml
datatype nmf_solver =
    NmfMu
  | NmfCd
```

Solver algorithm selector for [`fitNmf`](#val-fitnmf).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nmfmu"></a>`NmfMu` |  | Multiplicative updates for Frobenius loss or KL divergence. |
| <a name="con-nmfcd"></a>`NmfCd` |  | HALS coordinate descent for Frobenius loss. |

### <a name="type-nmf_loss"></a>`nmf_loss`

```sml
datatype nmf_loss =
    FrobeniusLoss
  | KlDivergence
```

Divergence objective selector for [`fitNmf`](#val-fitnmf).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-frobeniusloss"></a>`FrobeniusLoss` |  | Squared Frobenius norm `0.5 * \|\|X - W H\|\|_F^2`. |
| <a name="con-kldivergence"></a>`KlDivergence` |  | Generalized Kullback-Leibler divergence `sum (X ln(X/WH) - X + WH)`. |

### <a name="type-nmf_init"></a>`nmf_init`

```sml
datatype nmf_init =
    Nndsvd
  | Nndsvda
  | Nndsvdar
  | RandomNmf
```

Initialization strategy for [`fitNmf`](#val-fitnmf).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nndsvd"></a>`Nndsvd` |  | Nonnegative Double SVD initialization. |
| <a name="con-nndsvda"></a>`Nndsvda` |  | NNDSVD with zero entries filled by matrix mean. |
| <a name="con-nndsvdar"></a>`Nndsvdar` |  | NNDSVD with zero entries filled by small random noise. |
| <a name="con-randomnmf"></a>`RandomNmf` |  | Scaled nonnegative Gaussian random initialization. |

### <a name="type-ica_algo"></a>`ica_algo`

```sml
datatype ica_algo =
    ParallelIca
  | DeflationIca
```

Algorithm mode for [`fitFastIca`](#val-fitfastica).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-parallelica"></a>`ParallelIca` |  | Symmetric parallel orthogonalization update. |
| <a name="con-deflationica"></a>`DeflationIca` |  | Sequential component-by-component deflation update. |

### <a name="type-ica_fun"></a>`ica_fun`

```sml
datatype ica_fun =
    LogCosh of real
  | ExpFun
  | CubeFun
```

Negentropy approximation contrast function for [`fitFastIca`](#val-fitfastica).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-logcosh"></a>`LogCosh` | `real` | `g(u) = tanh(alpha * u)` with `alpha` in `[1, 2]`. |
| <a name="con-expfun"></a>`ExpFun` |  | `g(u) = u * exp(-0.5 * u^2)`. |
| <a name="con-cubefun"></a>`CubeFun` |  | `g(u) = u^3`. |

### <a name="type-sparse_code_algo"></a>`sparse_code_algo`

```sml
datatype sparse_code_algo =
    OmpCode
  | LassoCdCode
```

Sparse coding solver for [`makeSparseCoder`](#val-makesparsecoder) and [`fitDictionaryLearning`](#val-fitdictionarylearning).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ompcode"></a>`OmpCode` |  | Orthogonal Matching Pursuit greedy atom selection. |
| <a name="con-lassocdcode"></a>`LassoCdCode` |  | Coordinate-descent L1 Lasso sparse coding. |

### <a name="type-mds_mode"></a>`mds_mode`

```sml
datatype mds_mode =
    ClassicalMds
  | SmacofMds
```

Formulation selector for [`fitMds`](#val-fitmds).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-classicalmds"></a>`ClassicalMds` |  | Torgerson classical metric scaling via double-centered eigendecomposition. |
| <a name="con-smacofmds"></a>`SmacofMds` |  | Iterative SMACOF stress minimization. |

### <a name="type-dissimilarity_mode"></a>`dissimilarity_mode`

```sml
datatype dissimilarity_mode =
    EuclideanDissimilarity
  | PrecomputedDissimilarity
```

Input dissimilarity interpretation for [`fitMds`](#val-fitmds).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-euclideandissimilarity"></a>`EuclideanDissimilarity` |  | Compute Euclidean pairwise distances from input features. |
| <a name="con-precomputeddissimilarity"></a>`PrecomputedDissimilarity` |  | Treat input `[n, n]` matrix directly as dissimilarities. |

### <a name="type-embed_affinity"></a>`embed_affinity`

```sml
datatype embed_affinity =
    NearestNeighborsEmbed
  | RbfEmbed
```

Affinity graph mode for [`fitSpectralEmbedding`](#val-fitspectralembedding).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nearestneighborsembed"></a>`NearestNeighborsEmbed` |  | Symmetrized k-nearest-neighbors connectivity graph. |
| <a name="con-rbfembed"></a>`RbfEmbed` |  | Dense Gaussian RBF similarity matrix. |

### <a name="type-tsne_method"></a>`tsne_method`

```sml
datatype tsne_method =
    ExactTsne
  | BarnesHutTsne
```

Force-approximation backend for [`fitTsne`](#val-fittsne).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exacttsne"></a>`ExactTsne` |  | Exact `O(n^2)` pairwise force computation. |
| <a name="con-barneshuttsne"></a>`BarnesHutTsne` |  | `O(n log n)` 2-D quadtree / 3-D octree Barnes-Hut approximation. |

### <a name="type-pca_config"></a>`pca_config`

```sml
type pca_config = {
  nComponents : int option,
  svdSolver : svd_solver,
  whiten : bool,
  iteratedPower : int,
  seed : Word64.word
}
```

Configuration for [`fitPca`](#val-fitpca).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pca_config.ncomponents"></a>`nComponents` | `int option` |  |
| <a name="fld-pca_config.svdsolver"></a>`svdSolver` | `svd_solver` |  |
| <a name="fld-pca_config.whiten"></a>`whiten` | `bool` |  |
| <a name="fld-pca_config.iteratedpower"></a>`iteratedPower` | `int` |  |
| <a name="fld-pca_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-ipca_config"></a>`ipca_config`

```sml
type ipca_config = {
  nComponents : int option,
  batchSize : int option,
  whiten : bool
}
```

Configuration for [`fitIncrementalPca`](#val-fitincrementalpca) and [`partialFitIncrementalPca`](#val-partialfitincrementalpca).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ipca_config.ncomponents"></a>`nComponents` | `int option` |  |
| <a name="fld-ipca_config.batchsize"></a>`batchSize` | `int option` |  |
| <a name="fld-ipca_config.whiten"></a>`whiten` | `bool` |  |

### <a name="type-truncated_svd_config"></a>`truncated_svd_config`

```sml
type truncated_svd_config = {
  nComponents : int,
  nIter : int,
  seed : Word64.word
}
```

Configuration for [`fitTruncatedSvd`](#val-fittruncatedsvd).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-truncated_svd_config.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-truncated_svd_config.niter"></a>`nIter` | `int` |  |
| <a name="fld-truncated_svd_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-kpca_config"></a>`kpca_config`

```sml
type kpca_config = {
  nComponents : int option,
  kernel : kpca_kernel,
  fitInverseTransform : bool,
  alpha : real
}
```

Configuration for [`fitKernelPca`](#val-fitkernelpca).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kpca_config.ncomponents"></a>`nComponents` | `int option` |  |
| <a name="fld-kpca_config.kernel"></a>`kernel` | `kpca_kernel` |  |
| <a name="fld-kpca_config.fitinversetransform"></a>`fitInverseTransform` | `bool` |  |
| <a name="fld-kpca_config.alpha"></a>`alpha` | `real` |  |

### <a name="type-nmf_config"></a>`nmf_config`

```sml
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
```

Configuration for [`fitNmf`](#val-fitnmf).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nmf_config.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-nmf_config.solver"></a>`solver` | `nmf_solver` |  |
| <a name="fld-nmf_config.betaloss"></a>`betaLoss` | `nmf_loss` |  |
| <a name="fld-nmf_config.init"></a>`init` | `nmf_init` |  |
| <a name="fld-nmf_config.tol"></a>`tol` | `real` |  |
| <a name="fld-nmf_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nmf_config.alphaw"></a>`alphaW` | `real` |  |
| <a name="fld-nmf_config.alphah"></a>`alphaH` | `real` |  |
| <a name="fld-nmf_config.l1ratio"></a>`l1Ratio` | `real` |  |
| <a name="fld-nmf_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-fastica_config"></a>`fastica_config`

```sml
type fastica_config = {
  nComponents : int option,
  algorithm : ica_algo,
  whiten : bool,
  funKind : ica_fun,
  maxIter : int,
  tol : real,
  seed : Word64.word
}
```

Configuration for [`fitFastIca`](#val-fitfastica).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fastica_config.ncomponents"></a>`nComponents` | `int option` |  |
| <a name="fld-fastica_config.algorithm"></a>`algorithm` | `ica_algo` |  |
| <a name="fld-fastica_config.whiten"></a>`whiten` | `bool` |  |
| <a name="fld-fastica_config.funkind"></a>`funKind` | `ica_fun` |  |
| <a name="fld-fastica_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fastica_config.tol"></a>`tol` | `real` |  |
| <a name="fld-fastica_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-factor_analysis_config"></a>`factor_analysis_config`

```sml
type factor_analysis_config = {
  nComponents : int option,
  tol : real,
  maxIter : int,
  svdFlip : bool
}
```

Configuration for [`fitFactorAnalysis`](#val-fitfactoranalysis).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-factor_analysis_config.ncomponents"></a>`nComponents` | `int option` |  |
| <a name="fld-factor_analysis_config.tol"></a>`tol` | `real` |  |
| <a name="fld-factor_analysis_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-factor_analysis_config.svdflip"></a>`svdFlip` | `bool` |  |

### <a name="type-sparse_coder_config"></a>`sparse_coder_config`

```sml
type sparse_coder_config = {
  algorithm : sparse_code_algo,
  nNonzeroCoefs : int option,
  alpha : real,
  maxIter : int,
  tol : real
}
```

Configuration for [`makeSparseCoder`](#val-makesparsecoder).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sparse_coder_config.algorithm"></a>`algorithm` | `sparse_code_algo` |  |
| <a name="fld-sparse_coder_config.nnonzerocoefs"></a>`nNonzeroCoefs` | `int option` |  |
| <a name="fld-sparse_coder_config.alpha"></a>`alpha` | `real` |  |
| <a name="fld-sparse_coder_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-sparse_coder_config.tol"></a>`tol` | `real` |  |

### <a name="type-dict_learning_config"></a>`dict_learning_config`

```sml
type dict_learning_config = {
  nComponents : int,
  alpha : real,
  maxIter : int,
  tol : real,
  codeAlgo : sparse_code_algo,
  nNonzeroCoefs : int option,
  seed : Word64.word
}
```

Configuration for [`fitDictionaryLearning`](#val-fitdictionarylearning).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dict_learning_config.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-dict_learning_config.alpha"></a>`alpha` | `real` |  |
| <a name="fld-dict_learning_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-dict_learning_config.tol"></a>`tol` | `real` |  |
| <a name="fld-dict_learning_config.codealgo"></a>`codeAlgo` | `sparse_code_algo` |  |
| <a name="fld-dict_learning_config.nnonzerocoefs"></a>`nNonzeroCoefs` | `int option` |  |
| <a name="fld-dict_learning_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-mds_config"></a>`mds_config`

```sml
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
```

Configuration for [`fitMds`](#val-fitmds).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mds_config.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-mds_config.mode"></a>`mode` | `mds_mode` |  |
| <a name="fld-mds_config.metric"></a>`metric` | `bool` |  |
| <a name="fld-mds_config.dissimilarity"></a>`dissimilarity` | `dissimilarity_mode` |  |
| <a name="fld-mds_config.ninit"></a>`nInit` | `int` |  |
| <a name="fld-mds_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-mds_config.eps"></a>`eps` | `real` |  |
| <a name="fld-mds_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-isomap_config"></a>`isomap_config`

```sml
type isomap_config = {
  nNeighbors : int,
  nComponents : int,
  metric : MlNeighbors.distance_metric,
  neighborAlgo : MlNeighbors.neighbor_algo
}
```

Configuration for [`fitIsomap`](#val-fitisomap).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isomap_config.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-isomap_config.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-isomap_config.metric"></a>`metric` | `MlNeighbors.distance_metric` |  |
| <a name="fld-isomap_config.neighboralgo"></a>`neighborAlgo` | `MlNeighbors.neighbor_algo` |  |

### <a name="type-lle_config"></a>`lle_config`

```sml
type lle_config = {
  nNeighbors : int,
  nComponents : int,
  reg : real,
  neighborAlgo : MlNeighbors.neighbor_algo
}
```

Configuration for [`fitLle`](#val-fitlle).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lle_config.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-lle_config.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-lle_config.reg"></a>`reg` | `real` |  |
| <a name="fld-lle_config.neighboralgo"></a>`neighborAlgo` | `MlNeighbors.neighbor_algo` |  |

### <a name="type-spectral_embed_config"></a>`spectral_embed_config`

```sml
type spectral_embed_config = {
  nComponents : int,
  affinity : embed_affinity,
  gamma : real option,
  nNeighbors : int option,
  seed : Word64.word
}
```

Configuration for [`fitSpectralEmbedding`](#val-fitspectralembedding).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectral_embed_config.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-spectral_embed_config.affinity"></a>`affinity` | `embed_affinity` |  |
| <a name="fld-spectral_embed_config.gamma"></a>`gamma` | `real option` |  |
| <a name="fld-spectral_embed_config.nneighbors"></a>`nNeighbors` | `int option` |  |
| <a name="fld-spectral_embed_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-tsne_config"></a>`tsne_config`

```sml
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
```

Configuration for [`fitTsne`](#val-fittsne).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tsne_config.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-tsne_config.perplexity"></a>`perplexity` | `real` |  |
| <a name="fld-tsne_config.earlyexaggeration"></a>`earlyExaggeration` | `real` |  |
| <a name="fld-tsne_config.learningrate"></a>`learningRate` | `real` |  |
| <a name="fld-tsne_config.niter"></a>`nIter` | `int` |  |
| <a name="fld-tsne_config.method"></a>`method` | `tsne_method` |  |
| <a name="fld-tsne_config.angle"></a>`angle` | `real` |  |
| <a name="fld-tsne_config.init"></a>`init` | `string` |  |
| <a name="fld-tsne_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-umap_config"></a>`umap_config`

```sml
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
```

Configuration for [`fitUmap`](#val-fitumap).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-umap_config.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-umap_config.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-umap_config.mindist"></a>`minDist` | `real` |  |
| <a name="fld-umap_config.spread"></a>`spread` | `real` |  |
| <a name="fld-umap_config.nepochs"></a>`nEpochs` | `int` |  |
| <a name="fld-umap_config.learningrate"></a>`learningRate` | `real` |  |
| <a name="fld-umap_config.negativesamplerate"></a>`negativeSampleRate` | `int` |  |
| <a name="fld-umap_config.metric"></a>`metric` | `MlNeighbors.distance_metric` |  |
| <a name="fld-umap_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-pca_model"></a>`pca_model`

```sml
type pca_model
```

Fitted Principal Component Analysis model.

### <a name="type-ipca_model"></a>`ipca_model`

```sml
type ipca_model
```

Fitted Incremental PCA model.

### <a name="type-truncated_svd_model"></a>`truncated_svd_model`

```sml
type truncated_svd_model
```

Fitted Truncated SVD (LSA) model over dense or sparse matrices.

### <a name="type-kpca_model"></a>`kpca_model`

```sml
type kpca_model
```

Fitted Kernel PCA model.

### <a name="type-nmf_model"></a>`nmf_model`

```sml
type nmf_model
```

Fitted Nonnegative Matrix Factorization model.

### <a name="type-fastica_model"></a>`fastica_model`

```sml
type fastica_model
```

Fitted FastICA independent component model.

### <a name="type-factor_analysis_model"></a>`factor_analysis_model`

```sml
type factor_analysis_model
```

Fitted Gaussian latent Factor Analysis model.

### <a name="type-sparse_coder_model"></a>`sparse_coder_model`

```sml
type sparse_coder_model
```

Sparse coding transformer over a fixed dictionary.

### <a name="type-dict_learning_model"></a>`dict_learning_model`

```sml
type dict_learning_model
```

Fitted Dictionary Learning model.

### <a name="type-mds_result"></a>`mds_result`

```sml
type mds_result
```

Fitted Multidimensional Scaling result.

### <a name="type-isomap_model"></a>`isomap_model`

```sml
type isomap_model
```

Fitted Isomap geodesic manifold model.

### <a name="type-lle_model"></a>`lle_model`

```sml
type lle_model
```

Fitted Locally Linear Embedding model.

### <a name="type-spectral_embed_result"></a>`spectral_embed_result`

```sml
type spectral_embed_result
```

Fitted Spectral Embedding result.

### <a name="type-tsne_result"></a>`tsne_result`

```sml
type tsne_result
```

Fitted t-SNE embedding result.

### <a name="type-umap_model"></a>`umap_model`

```sml
type umap_model
```

Fitted UMAP manifold model supporting out-of-sample projection.

### <a name="val-defaultpcaconfig"></a>`defaultPcaConfig`

```sml
val defaultPcaConfig : pca_config
```

Default `Pca` configuration ([`AutoSvd`](#con-autosvd), `whiten = false`, `iteratedPower = 4`).

### <a name="val-defaultipcaconfig"></a>`defaultIpcaConfig`

```sml
val defaultIpcaConfig : ipca_config
```

Default `IncrementalPca` configuration (`whiten = false`).

### <a name="val-defaulttruncatedsvdconfig"></a>`defaultTruncatedSvdConfig`

```sml
val defaultTruncatedSvdConfig : truncated_svd_config
```

Default `TruncatedSvd` configuration (`nComponents = 2`, `nIter = 5`).

### <a name="val-defaultkpcaconfig"></a>`defaultKpcaConfig`

```sml
val defaultKpcaConfig : kpca_config
```

Default `KernelPca` configuration (`KpcaRbf NONE`, `fitInverseTransform = false`).

### <a name="val-defaultnmfconfig"></a>`defaultNmfConfig`

```sml
val defaultNmfConfig : nmf_config
```

Default `Nmf` configuration (`nComponents = 2`, [`NmfCd`](#con-nmfcd), [`FrobeniusLoss`](#con-frobeniusloss), [`Nndsvda`](#con-nndsvda)).

### <a name="val-defaultfasticaconfig"></a>`defaultFastIcaConfig`

```sml
val defaultFastIcaConfig : fastica_config
```

Default `FastIca` configuration ([`ParallelIca`](#con-parallelica), `whiten = true`, `LogCosh 1.0`).

### <a name="val-defaultfactoranalysisconfig"></a>`defaultFactorAnalysisConfig`

```sml
val defaultFactorAnalysisConfig : factor_analysis_config
```

Default `FactorAnalysis` configuration (`tol = 1e~2`, `maxIter = 1000`).

### <a name="val-defaultsparsecoderconfig"></a>`defaultSparseCoderConfig`

```sml
val defaultSparseCoderConfig : sparse_coder_config
```

Default `SparseCoder` configuration ([`OmpCode`](#con-ompcode), `alpha = 1.0`).

### <a name="val-defaultdictlearningconfig"></a>`defaultDictLearningConfig`

```sml
val defaultDictLearningConfig : dict_learning_config
```

Default `DictionaryLearning` configuration (`nComponents = 2`, `alpha = 1.0`, [`LassoCdCode`](#con-lassocdcode)).

### <a name="val-defaultmdsconfig"></a>`defaultMdsConfig`

```sml
val defaultMdsConfig : mds_config
```

Default `Mds` configuration (`nComponents = 2`, [`SmacofMds`](#con-smacofmds), `metric = true`).

### <a name="val-defaultisomapconfig"></a>`defaultIsomapConfig`

```sml
val defaultIsomapConfig : isomap_config
```

Default `Isomap` configuration (`nNeighbors = 5`, `nComponents = 2`, `MetricEuclidean`).

### <a name="val-defaultlleconfig"></a>`defaultLleConfig`

```sml
val defaultLleConfig : lle_config
```

Default `Lle` configuration (`nNeighbors = 5`, `nComponents = 2`, `reg = 1e~3`).

### <a name="val-defaultspectralembedconfig"></a>`defaultSpectralEmbedConfig`

```sml
val defaultSpectralEmbedConfig : spectral_embed_config
```

Default `SpectralEmbedding` configuration (`nComponents = 2`, [`NearestNeighborsEmbed`](#con-nearestneighborsembed)).

### <a name="val-defaulttsneconfig"></a>`defaultTsneConfig`

```sml
val defaultTsneConfig : tsne_config
```

Default `Tsne` configuration (`nComponents = 2`, `perplexity = 30.0`, [`BarnesHutTsne`](#con-barneshuttsne), `angle = 0.5`).

### <a name="val-defaultumapconfig"></a>`defaultUmapConfig`

```sml
val defaultUmapConfig : umap_config
```

Default `Umap` configuration (`nNeighbors = 15`, `nComponents = 2`, `minDist = 0.1`, `spread = 1.0`).

## Principal Component Analysis &amp; Incremental PCA

### <a name="val-fitpca"></a>`fitPca`

```sml
val fitPca : pca_config -> Tensor.f64 -> pca_model
```

`fitPca cfg x` fits PCA via full SVD or Halko-Martinsson-Tropp randomized SVD on `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, empty data, or non-finite input.

### <a name="val-transformpca"></a>`transformPca`

```sml
val transformPca : pca_model -> Tensor.f64 -> Tensor.f64
```

`transformPca m x` projects rows of `x` onto the fitted principal components of `m`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-inversetransformpca"></a>`inverseTransformPca`

```sml
val inverseTransformPca : pca_model -> Tensor.f64 -> Tensor.f64
```

`inverseTransformPca m z` maps projected coordinates `z` back to the original feature space.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on component count mismatch or non-finite input.

### <a name="val-pcainfo"></a>`pcaInfo`

```sml
val pcaInfo : pca_model -> {
  components : Tensor.f64,
  explainedVariance : Tensor.f64,
  explainedVarianceRatio : Tensor.f64,
  singularValues : Tensor.f64,
  mean : Tensor.f64,
  nComponents : int
}
```

`pcaInfo m` returns `{components, explainedVariance, explainedVarianceRatio, singularValues, mean, nComponents}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pcainfo.components"></a>`components` | `Tensor.f64` |  |
| <a name="fld-pcainfo.explainedvariance"></a>`explainedVariance` | `Tensor.f64` |  |
| <a name="fld-pcainfo.explainedvarianceratio"></a>`explainedVarianceRatio` | `Tensor.f64` |  |
| <a name="fld-pcainfo.singularvalues"></a>`singularValues` | `Tensor.f64` |  |
| <a name="fld-pcainfo.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-pcainfo.ncomponents"></a>`nComponents` | `int` |  |

### <a name="val-pcacomponents"></a>`pcaComponents`

```sml
val pcaComponents : pca_model -> Tensor.f64
```

`pcaComponents m` returns the `[nComponents, nFeatures]` principal axes matrix of `m`.

### <a name="val-pcaexplainedvariance"></a>`pcaExplainedVariance`

```sml
val pcaExplainedVariance : pca_model -> Tensor.f64
```

`pcaExplainedVariance m` returns the `[nComponents]` variance explained along each component.

### <a name="val-pcawhiten"></a>`pcaWhiten`

```sml
val pcaWhiten : pca_model -> bool
```

`pcaWhiten m` returns whether `m` divides transformed projections by component standard deviations.

### <a name="val-frompcaspec"></a>`fromPcaSpec`

```sml
val fromPcaSpec : {
  components : Tensor.f64,
  explainedVariance : Tensor.f64,
  explainedVarianceRatio : Tensor.f64,
  singularValues : Tensor.f64,
  mean : Tensor.f64,
  whiten : bool
} -> pca_model
```

`fromPcaSpec spec` validates and reconstructs a [`pca_model`](#type-pca_model) from explicit components and statistics.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shapes, non-finite values, negative variances, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frompcaspec.components"></a>`components` | `Tensor.f64` |  |
| <a name="fld-frompcaspec.explainedvariance"></a>`explainedVariance` | `Tensor.f64` |  |
| <a name="fld-frompcaspec.explainedvarianceratio"></a>`explainedVarianceRatio` | `Tensor.f64` |  |
| <a name="fld-frompcaspec.singularvalues"></a>`singularValues` | `Tensor.f64` |  |
| <a name="fld-frompcaspec.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-frompcaspec.whiten"></a>`whiten` | `bool` |  |

### <a name="val-fitincrementalpca"></a>`fitIncrementalPca`

```sml
val fitIncrementalPca : ipca_config -> Tensor.f64 -> ipca_model
```

`fitIncrementalPca cfg x` fits incremental PCA in mini-batches over `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, empty data, or non-finite input.

### <a name="val-partialfitincrementalpca"></a>`partialFitIncrementalPca`

```sml
val partialFitIncrementalPca : ipca_config -> ipca_model option -> Tensor.f64 -> ipca_model
```

`partialFitIncrementalPca cfg prevOpt x` updates incremental PCA state with batch `x` in bounded memory.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, feature mismatch, or non-finite input.

### <a name="val-transformincrementalpca"></a>`transformIncrementalPca`

```sml
val transformIncrementalPca : ipca_model -> Tensor.f64 -> Tensor.f64
```

`transformIncrementalPca m x` projects rows of `x` onto the fitted incremental components of `m`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-inversetransformincrementalpca"></a>`inverseTransformIncrementalPca`

```sml
val inverseTransformIncrementalPca : ipca_model -> Tensor.f64 -> Tensor.f64
```

`inverseTransformIncrementalPca m z` maps projected coordinates `z` back to feature space.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on component count mismatch or non-finite input.

### <a name="val-ipcainfo"></a>`ipcaInfo`

```sml
val ipcaInfo : ipca_model -> {
  components : Tensor.f64,
  explainedVariance : Tensor.f64,
  explainedVarianceRatio : Tensor.f64,
  singularValues : Tensor.f64,
  mean : Tensor.f64,
  nComponents : int,
  nSamplesSeen : int
}
```

`ipcaInfo m` returns components, explained variances, singular values, mean, and sample count seen.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ipcainfo.components"></a>`components` | `Tensor.f64` |  |
| <a name="fld-ipcainfo.explainedvariance"></a>`explainedVariance` | `Tensor.f64` |  |
| <a name="fld-ipcainfo.explainedvarianceratio"></a>`explainedVarianceRatio` | `Tensor.f64` |  |
| <a name="fld-ipcainfo.singularvalues"></a>`singularValues` | `Tensor.f64` |  |
| <a name="fld-ipcainfo.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-ipcainfo.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-ipcainfo.nsamplesseen"></a>`nSamplesSeen` | `int` |  |

## Truncated SVD &amp; Kernel PCA

### <a name="val-fittruncatedsvd"></a>`fitTruncatedSvd`

```sml
val fitTruncatedSvd : truncated_svd_config -> MlMatrix.design -> truncated_svd_model
```

`fitTruncatedSvd cfg d` fits truncated SVD without centering on dense or sparse design matrix `d`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, empty data, or non-finite input.

### <a name="val-transformtruncatedsvd"></a>`transformTruncatedSvd`

```sml
val transformTruncatedSvd : truncated_svd_model -> MlMatrix.design -> Tensor.f64
```

`transformTruncatedSvd m d` projects dense or sparse rows of `d` onto the top singular vectors of `m`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-inversetransformtruncatedsvd"></a>`inverseTransformTruncatedSvd`

```sml
val inverseTransformTruncatedSvd : truncated_svd_model -> Tensor.f64 -> Tensor.f64
```

`inverseTransformTruncatedSvd m z` maps low-rank coordinates `z` back to feature space.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on component count mismatch or non-finite input.

### <a name="val-truncatedsvdinfo"></a>`truncatedSvdInfo`

```sml
val truncatedSvdInfo : truncated_svd_model -> {
  components : Tensor.f64,
  explainedVariance : Tensor.f64,
  explainedVarianceRatio : Tensor.f64,
  singularValues : Tensor.f64,
  nComponents : int
}
```

`truncatedSvdInfo m` returns `{components, explainedVariance, explainedVarianceRatio, singularValues, nComponents}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-truncatedsvdinfo.components"></a>`components` | `Tensor.f64` |  |
| <a name="fld-truncatedsvdinfo.explainedvariance"></a>`explainedVariance` | `Tensor.f64` |  |
| <a name="fld-truncatedsvdinfo.explainedvarianceratio"></a>`explainedVarianceRatio` | `Tensor.f64` |  |
| <a name="fld-truncatedsvdinfo.singularvalues"></a>`singularValues` | `Tensor.f64` |  |
| <a name="fld-truncatedsvdinfo.ncomponents"></a>`nComponents` | `int` |  |

### <a name="val-fromtruncatedsvdspec"></a>`fromTruncatedSvdSpec`

```sml
val fromTruncatedSvdSpec : {
  components : Tensor.f64,
  explainedVariance : Tensor.f64,
  explainedVarianceRatio : Tensor.f64,
  singularValues : Tensor.f64
} -> truncated_svd_model
```

`fromTruncatedSvdSpec spec` validates and reconstructs a [`truncated_svd_model`](#type-truncated_svd_model) from saved components.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shapes, non-finite values, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtruncatedsvdspec.components"></a>`components` | `Tensor.f64` |  |
| <a name="fld-fromtruncatedsvdspec.explainedvariance"></a>`explainedVariance` | `Tensor.f64` |  |
| <a name="fld-fromtruncatedsvdspec.explainedvarianceratio"></a>`explainedVarianceRatio` | `Tensor.f64` |  |
| <a name="fld-fromtruncatedsvdspec.singularvalues"></a>`singularValues` | `Tensor.f64` |  |

### <a name="val-fitkernelpca"></a>`fitKernelPca`

```sml
val fitKernelPca : kpca_config -> Tensor.f64 -> kpca_model
```

`fitKernelPca cfg x` fits Kernel PCA by centered Gram matrix eigendecomposition via [`Lapack.eigh`](../../tensor/sig/LAPACK.md#val-eigh).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, empty data, or non-finite input.

### <a name="val-transformkernelpca"></a>`transformKernelPca`

```sml
val transformKernelPca : kpca_model -> Tensor.f64 -> Tensor.f64
```

`transformKernelPca m x` projects rows of `x` onto the principal kernel components of `m`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-inversetransformkernelpca"></a>`inverseTransformKernelPca`

```sml
val inverseTransformKernelPca : kpca_model -> Tensor.f64 -> Tensor.f64
```

`inverseTransformKernelPca m z` maps kernel projections `z` back to input space when `fitInverseTransform = true`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if inverse transform was not fitted, on shape mismatch, or on non-finite input.

### <a name="val-kernelpcainfo"></a>`kernelPcaInfo`

```sml
val kernelPcaInfo : kpca_model -> {eigenvalues : Tensor.f64, alphas : Tensor.f64, nComponents : int}
```

`kernelPcaInfo m` returns positive eigenvalues, normalized dual alphas, and component count of `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kernelpcainfo.eigenvalues"></a>`eigenvalues` | `Tensor.f64` |  |
| <a name="fld-kernelpcainfo.alphas"></a>`alphas` | `Tensor.f64` |  |
| <a name="fld-kernelpcainfo.ncomponents"></a>`nComponents` | `int` |  |

## NMF, FastICA, Factor Analysis, Dictionary Learning &amp; Sparse Coder

### <a name="val-fitnmf"></a>`fitNmf`

```sml
val fitNmf : nmf_config -> Tensor.f64 -> nmf_model
```

`fitNmf cfg x` fits Nonnegative Matrix Factorization on nonnegative matrix `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, negative entries, or non-finite input.

### <a name="val-transformnmf"></a>`transformNmf`

```sml
val transformNmf : nmf_model -> Tensor.f64 -> Tensor.f64
```

`transformNmf m x` computes nonnegative loadings `W` for nonnegative matrix `x` with fixed dictionary `H`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on negative entries, feature mismatch, or non-finite input.

### <a name="val-inversetransformnmf"></a>`inverseTransformNmf`

```sml
val inverseTransformNmf : nmf_model -> Tensor.f64 -> Tensor.f64
```

`inverseTransformNmf m w` reconstructs `W @ H` from nonnegative loadings `w`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch or non-finite input.

### <a name="val-nmfcomponents"></a>`nmfComponents`

```sml
val nmfComponents : nmf_model -> Tensor.f64
```

`nmfComponents m` returns the `[nComponents, nFeatures]` nonnegative basis matrix `H` of `m`.

### <a name="val-nmfinfo"></a>`nmfInfo`

```sml
val nmfInfo : nmf_model -> {components : Tensor.f64, reconstructionErr : real, nIter : int, nComponents : int}
```

`nmfInfo m` returns components `H`, reconstruction error, iteration count, and component count of `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nmfinfo.components"></a>`components` | `Tensor.f64` |  |
| <a name="fld-nmfinfo.reconstructionerr"></a>`reconstructionErr` | `real` |  |
| <a name="fld-nmfinfo.niter"></a>`nIter` | `int` |  |
| <a name="fld-nmfinfo.ncomponents"></a>`nComponents` | `int` |  |

### <a name="val-fromnmfspec"></a>`fromNmfSpec`

```sml
val fromNmfSpec : {components : Tensor.f64, betaLoss : nmf_loss, solver : nmf_solver} -> nmf_model
```

`fromNmfSpec spec` validates and reconstructs an [`nmf_model`](#type-nmf_model) from components, loss, and solver.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on negative entries, invalid shape, non-finite values, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromnmfspec.components"></a>`components` | `Tensor.f64` |  |
| <a name="fld-fromnmfspec.betaloss"></a>`betaLoss` | `nmf_loss` |  |
| <a name="fld-fromnmfspec.solver"></a>`solver` | `nmf_solver` |  |

### <a name="val-fitfastica"></a>`fitFastIca`

```sml
val fitFastIca : fastica_config -> Tensor.f64 -> fastica_model
```

`fitFastIca cfg x` separates independent sources via symmetric or deflation FastICA.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, empty data, or non-finite input.

### <a name="val-transformfastica"></a>`transformFastIca`

```sml
val transformFastIca : fastica_model -> Tensor.f64 -> Tensor.f64
```

`transformFastIca m x` recovers independent source components from observations `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-inversetransformfastica"></a>`inverseTransformFastIca`

```sml
val inverseTransformFastIca : fastica_model -> Tensor.f64 -> Tensor.f64
```

`inverseTransformFastIca m s` mixes source signals `s` back into observation space.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on component count mismatch or non-finite input.

### <a name="val-fasticainfo"></a>`fastIcaInfo`

```sml
val fastIcaInfo : fastica_model -> {
  components : Tensor.f64,
  mixing : Tensor.f64,
  mean : Tensor.f64,
  nIter : int,
  nComponents : int
}
```

`fastIcaInfo m` returns unmixing `components`, `mixing` matrix, `mean`, `nIter`, and `nComponents`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fasticainfo.components"></a>`components` | `Tensor.f64` |  |
| <a name="fld-fasticainfo.mixing"></a>`mixing` | `Tensor.f64` |  |
| <a name="fld-fasticainfo.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-fasticainfo.niter"></a>`nIter` | `int` |  |
| <a name="fld-fasticainfo.ncomponents"></a>`nComponents` | `int` |  |

### <a name="val-fitfactoranalysis"></a>`fitFactorAnalysis`

```sml
val fitFactorAnalysis : factor_analysis_config -> Tensor.f64 -> factor_analysis_model
```

`fitFactorAnalysis cfg x` fits a Gaussian latent Factor Analysis model via EM.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, empty data, or non-finite input.

### <a name="val-transformfactoranalysis"></a>`transformFactorAnalysis`

```sml
val transformFactorAnalysis : factor_analysis_model -> Tensor.f64 -> Tensor.f64
```

`transformFactorAnalysis m x` computes posterior latent factor means for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-factoranalysisinfo"></a>`factorAnalysisInfo`

```sml
val factorAnalysisInfo : factor_analysis_model -> {
  components : Tensor.f64,
  noiseVariance : Tensor.f64,
  mean : Tensor.f64,
  logLikelihood : real,
  nIter : int,
  nComponents : int
}
```

`factorAnalysisInfo m` returns factor loadings, diagonal noise variance, mean, log-likelihood, and iterations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-factoranalysisinfo.components"></a>`components` | `Tensor.f64` |  |
| <a name="fld-factoranalysisinfo.noisevariance"></a>`noiseVariance` | `Tensor.f64` |  |
| <a name="fld-factoranalysisinfo.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-factoranalysisinfo.loglikelihood"></a>`logLikelihood` | `real` |  |
| <a name="fld-factoranalysisinfo.niter"></a>`nIter` | `int` |  |
| <a name="fld-factoranalysisinfo.ncomponents"></a>`nComponents` | `int` |  |

### <a name="val-makesparsecoder"></a>`makeSparseCoder`

```sml
val makeSparseCoder : sparse_coder_config -> Tensor.f64 -> sparse_coder_model
```

`makeSparseCoder cfg dict` constructs a sparse coding transformer for fixed dictionary `dict` (`[k, p]`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, invalid dictionary shape, or non-finite entries.

### <a name="val-transformsparsecoder"></a>`transformSparseCoder`

```sml
val transformSparseCoder : sparse_coder_model -> Tensor.f64 -> Tensor.f64
```

`transformSparseCoder m x` computes sparse representations of `x` over the dictionary of `m`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-fitdictionarylearning"></a>`fitDictionaryLearning`

```sml
val fitDictionaryLearning : dict_learning_config -> Tensor.f64 -> dict_learning_model
```

`fitDictionaryLearning cfg x` learns a sparse-coding dictionary and codes for `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, empty data, or non-finite input.

### <a name="val-transformdictionarylearning"></a>`transformDictionaryLearning`

```sml
val transformDictionaryLearning : dict_learning_model -> Tensor.f64 -> Tensor.f64
```

`transformDictionaryLearning m x` computes sparse codes for rows of `x` using learned dictionary `m`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-inversetransformdictionarylearning"></a>`inverseTransformDictionaryLearning`

```sml
val inverseTransformDictionaryLearning : dict_learning_model -> Tensor.f64 -> Tensor.f64
```

`inverseTransformDictionaryLearning m z` reconstructs dense approximations from sparse codes `z`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on component count mismatch or non-finite input.

### <a name="val-dictionarylearninginfo"></a>`dictionaryLearningInfo`

```sml
val dictionaryLearningInfo : dict_learning_model -> {components : Tensor.f64, nIter : int, nComponents : int}
```

`dictionaryLearningInfo m` returns learned dictionary atoms, iteration count, and component count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dictionarylearninginfo.components"></a>`components` | `Tensor.f64` |  |
| <a name="fld-dictionarylearninginfo.niter"></a>`nIter` | `int` |  |
| <a name="fld-dictionarylearninginfo.ncomponents"></a>`nComponents` | `int` |  |

## Manifold Learning: MDS, Isomap, LLE, Spectral Embedding, t-SNE, UMAP

### <a name="val-fitmds"></a>`fitMds`

```sml
val fitMds : mds_config -> Tensor.f64 -> mds_result
```

`fitMds cfg x` embeds `x` (features or precomputed dissimilarities) via Classical MDS or SMACOF.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, asymmetric/negative precomputed distances, or non-finite input.

### <a name="val-mdsembedding"></a>`mdsEmbedding`

```sml
val mdsEmbedding : mds_result -> Tensor.f64
```

`mdsEmbedding res` returns the `[nSamples, nComponents]` MDS coordinates.

### <a name="val-mdsstress"></a>`mdsStress`

```sml
val mdsStress : mds_result -> real
```

`mdsStress res` returns the final raw Kruskal stress of `res`.

### <a name="val-mdsniter"></a>`mdsNIter`

```sml
val mdsNIter : mds_result -> int
```

`mdsNIter res` returns the number of SMACOF iterations performed (`0` for [`ClassicalMds`](#con-classicalmds)).

### <a name="val-fitisomap"></a>`fitIsomap`

```sml
val fitIsomap : isomap_config -> Tensor.f64 -> isomap_model
```

`fitIsomap cfg x` computes geodesic distances on a k-NN graph and embeds `x` via classical MDS.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, insufficient samples, or non-finite input.

### <a name="val-transformisomap"></a>`transformIsomap`

```sml
val transformIsomap : isomap_model -> Tensor.f64 -> Tensor.f64
```

`transformIsomap m x` projects unseen samples `x` into the fitted Isomap embedding via Nystrom extension.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-isomapembedding"></a>`isomapEmbedding`

```sml
val isomapEmbedding : isomap_model -> Tensor.f64
```

`isomapEmbedding m` returns the `[nSamples, nComponents]` training embedding of `m`.

### <a name="val-isomapinfo"></a>`isomapInfo`

```sml
val isomapInfo : isomap_model -> {embedding : Tensor.f64, distMatrix : Tensor.f64, reconstructionError : real}
```

`isomapInfo m` returns training embedding, all-pairs geodesic distance matrix, and reconstruction error.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isomapinfo.embedding"></a>`embedding` | `Tensor.f64` |  |
| <a name="fld-isomapinfo.distmatrix"></a>`distMatrix` | `Tensor.f64` |  |
| <a name="fld-isomapinfo.reconstructionerror"></a>`reconstructionError` | `real` |  |

### <a name="val-fitlle"></a>`fitLle`

```sml
val fitLle : lle_config -> Tensor.f64 -> lle_model
```

`fitLle cfg x` computes Locally Linear Embedding using regularized local reconstruction weights.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, insufficient samples, or non-finite input.

### <a name="val-transformlle"></a>`transformLle`

```sml
val transformLle : lle_model -> Tensor.f64 -> Tensor.f64
```

`transformLle m x` embeds unseen samples `x` by solving local reconstruction weights against training points.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-lleembedding"></a>`lleEmbedding`

```sml
val lleEmbedding : lle_model -> Tensor.f64
```

`lleEmbedding m` returns the `[nSamples, nComponents]` LLE embedding of `m`.

### <a name="val-llereconstructionerror"></a>`lleReconstructionError`

```sml
val lleReconstructionError : lle_model -> real
```

`lleReconstructionError m` returns the total local linear reconstruction error of `m`.

### <a name="val-fitspectralembedding"></a>`fitSpectralEmbedding`

```sml
val fitSpectralEmbedding : spectral_embed_config -> Tensor.f64 -> spectral_embed_result
```

`fitSpectralEmbedding cfg x` embeds `x` using the smallest non-trivial eigenvectors of the graph Laplacian.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, insufficient samples, or non-finite input.

### <a name="val-spectralembedding"></a>`spectralEmbedding`

```sml
val spectralEmbedding : spectral_embed_result -> Tensor.f64
```

`spectralEmbedding res` returns the `[nSamples, nComponents]` spectral embedding coordinates.

### <a name="val-spectralembedaffinity"></a>`spectralEmbedAffinity`

```sml
val spectralEmbedAffinity : spectral_embed_result -> SparseLinAlg.csr_mat
```

`spectralEmbedAffinity res` returns the symmetric sparse affinity matrix used by `res`.

### <a name="val-fittsne"></a>`fitTsne`

```sml
val fitTsne : tsne_config -> Tensor.f64 -> tsne_result
```

`fitTsne cfg x` computes 2-D/3-D t-SNE via exact `O(n^2)` or Barnes-Hut quadtree/octree forces.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, invalid perplexity, or non-finite input.

### <a name="val-tsneembedding"></a>`tsneEmbedding`

```sml
val tsneEmbedding : tsne_result -> Tensor.f64
```

`tsneEmbedding res` returns the `[nSamples, nComponents]` t-SNE embedding coordinates.

### <a name="val-tsneinfo"></a>`tsneInfo`

```sml
val tsneInfo : tsne_result -> {embedding : Tensor.f64, klDivergence : real, nIter : int}
```

`tsneInfo res` returns embedding coordinates, final KL divergence, and iteration count of `res`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tsneinfo.embedding"></a>`embedding` | `Tensor.f64` |  |
| <a name="fld-tsneinfo.kldivergence"></a>`klDivergence` | `real` |  |
| <a name="fld-tsneinfo.niter"></a>`nIter` | `int` |  |

### <a name="val-fitumap"></a>`fitUmap`

```sml
val fitUmap : umap_config -> Tensor.f64 -> umap_model
```

`fitUmap cfg x` learns a fuzzy simplicial UMAP manifold via spectral init and negative-sampling SGD.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, insufficient samples, or non-finite input.

### <a name="val-transformumap"></a>`transformUmap`

```sml
val transformUmap : umap_model -> Tensor.f64 -> Tensor.f64
```

`transformUmap m x` projects unseen samples `x` into the fitted UMAP space via neighbor SGD refinement.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-umapembedding"></a>`umapEmbedding`

```sml
val umapEmbedding : umap_model -> Tensor.f64
```

`umapEmbedding m` returns the `[nSamples, nComponents]` UMAP training embedding of `m`.

### <a name="val-umapinfo"></a>`umapInfo`

```sml
val umapInfo : umap_model -> {embedding : Tensor.f64, a : real, b : real, graph : SparseLinAlg.csr_mat}
```

`umapInfo m` returns training embedding, fitted curve parameters `(a, b)`, and fuzzy simplicial graph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-umapinfo.embedding"></a>`embedding` | `Tensor.f64` |  |
| <a name="fld-umapinfo.a"></a>`a` | `real` |  |
| <a name="fld-umapinfo.b"></a>`b` | `real` |  |
| <a name="fld-umapinfo.graph"></a>`graph` | `SparseLinAlg.csr_mat` |  |

## First-Class \`MlPipe\` Adapters

### <a name="val-aspca"></a>`asPca`

```sml
val asPca : pca_config -> MlPipe.transformer_spec
```

`asPca cfg` wraps `fitPca cfg` as a first-class [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

### <a name="val-asincrementalpca"></a>`asIncrementalPca`

```sml
val asIncrementalPca : ipca_config -> MlPipe.transformer_spec
```

`asIncrementalPca cfg` wraps `fitIncrementalPca cfg` as a first-class [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

### <a name="val-astruncatedsvd"></a>`asTruncatedSvd`

```sml
val asTruncatedSvd : truncated_svd_config -> MlPipe.transformer_spec
```

`asTruncatedSvd cfg` wraps dense `fitTruncatedSvd cfg` as a first-class [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

### <a name="val-askernelpca"></a>`asKernelPca`

```sml
val asKernelPca : kpca_config -> MlPipe.transformer_spec
```

`asKernelPca cfg` wraps `fitKernelPca cfg` as a first-class [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

### <a name="val-asnmf"></a>`asNmf`

```sml
val asNmf : nmf_config -> MlPipe.transformer_spec
```

`asNmf cfg` wraps `fitNmf cfg` as a first-class [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

### <a name="val-asfastica"></a>`asFastIca`

```sml
val asFastIca : fastica_config -> MlPipe.transformer_spec
```

`asFastIca cfg` wraps `fitFastIca cfg` as a first-class [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

### <a name="val-asfactoranalysis"></a>`asFactorAnalysis`

```sml
val asFactorAnalysis : factor_analysis_config -> MlPipe.transformer_spec
```

`asFactorAnalysis cfg` wraps `fitFactorAnalysis cfg` as a first-class [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

### <a name="val-asdictionarylearning"></a>`asDictionaryLearning`

```sml
val asDictionaryLearning : dict_learning_config -> MlPipe.transformer_spec
```

`asDictionaryLearning cfg` wraps `fitDictionaryLearning cfg` as a first-class [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

### <a name="val-asisomap"></a>`asIsomap`

```sml
val asIsomap : isomap_config -> MlPipe.transformer_spec
```

`asIsomap cfg` wraps `fitIsomap cfg` as a first-class [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

### <a name="val-aslle"></a>`asLle`

```sml
val asLle : lle_config -> MlPipe.transformer_spec
```

`asLle cfg` wraps `fitLle cfg` as a first-class [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

### <a name="val-asumap"></a>`asUmap`

```sml
val asUmap : umap_config -> MlPipe.transformer_spec
```

`asUmap cfg` wraps `fitUmap cfg` as a first-class [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

---

<sub>Generated by runedoc from lib/ml/ml\_dim\_reduce\_sig.sml; do not edit.</sub>
