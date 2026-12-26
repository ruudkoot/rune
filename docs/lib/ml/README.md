# Classical machine learning

Pure Standard ML '97 classical machine learning: dense and sparse design-matrix
validation, datasets, evaluation metrics, composable estimator pipelines,
supervised and unsupervised learners, cross-validation, HPO, calibration,
explainability, and REPL formatting.

\#\# Modules

- [`MlError`](str/MlError.md) ([`ML_ERROR`](sig/ML_ERROR.md)), [`MlLimits`](str/MlLimits.md) ([`ML_LIMITS`](sig/ML_LIMITS.md)) -- structured error codes
  and pre-allocation resource limits shared across `lib/ml`, `lib/ml/io`,
  `lib/ml/relation`, and `lib/ml/plot`.
- [`MlMatrix`](str/MlMatrix.md) ([`ML_MATRIX`](sig/ML_MATRIX.md)), [`MlDataset`](str/MlDataset.md) ([`ML_DATASET`](sig/ML_DATASET.md)), [`MlMetrics`](str/MlMetrics.md) ([`ML_METRICS`](sig/ML_METRICS.md)),
  [`MlPipe`](str/MlPipe.md) ([`ML_PIPE`](sig/ML_PIPE.md)) -- dense `Tensor.f64` and sparse `SparseMat.f64` design
  matrices, Iris/Wine benchmarks and synthetic generators, classification/regression/
  clustering/ranking/calibration metrics and CV scorers, and open estimator
  pipelines (`FeatureUnion`, `ColumnTransformer`, `TransformedTargetRegressor`,
  `OneVsRest`, `OneVsOne`, `OutputCode`, `Voting`, `Stacking`, `Bagging`).
- [`MlPreproc`](str/MlPreproc.md) ([`ML_PREPROC`](sig/ML_PREPROC.md)), [`MlFeature`](str/MlFeature.md) ([`ML_FEATURE`](sig/ML_FEATURE.md)) -- scalers, power/quantile
  maps, polynomial/spline basis expansion, encoders, univariate/k-NN/MICE
  imputation, univariate feature tests (ANOVA F, chi-squared, mutual
  information), variance/k-best filters, and RFE/RFECV.
- [`MlNeighbors`](str/MlNeighbors.md) ([`ML_NEIGHBORS`](sig/ML_NEIGHBORS.md)), [`MlLinear`](str/MlLinear.md) ([`ML_LINEAR`](sig/ML_LINEAR.md)), [`MlTree`](str/MlTree.md) ([`ML_TREE`](sig/ML_TREE.md)),
  [`MlGbdt`](str/MlGbdt.md) ([`ML_GBDT`](sig/ML_GBDT.md)), [`MlSvm`](str/MlSvm.md) ([`ML_SVM`](sig/ML_SVM.md)), [`MlGp`](str/MlGp.md) ([`ML_GP`](sig/ML_GP.md)) -- Brute/KdTree/
  BallTree nearest neighbors, regularized linear/GLM/discriminant/SGD/Naive
  Bayes models, CART trees, Random Forests/Extra-Trees/AdaBoost, histogram and
  exact GBDT (`HistGbdtClassifier`/`Regressor`/`Ranker`), LIBSVM/LIBLINEAR SVMs,
  and Gaussian processes.
- [`MlCluster`](str/MlCluster.md) ([`ML_CLUSTER`](sig/ML_CLUSTER.md)), [`MlAnomaly`](str/MlAnomaly.md) ([`ML_ANOMALY`](sig/ML_ANOMALY.md)),
  [`MlDimReduce`](str/MlDimReduce.md) ([`ML_DIM_REDUCE`](sig/ML_DIM_REDUCE.md)) -- K-Means, K-Medoids, DBSCAN, OPTICS, HDBSCAN,
  Agglomerative, GMM/VBGMM, Spectral, MeanShift, AffinityPropagation, BIRCH;
  Isolation Forest, LOF, Elliptic Envelope, One-Class SVM; and PCA, Truncated/
  Kernel PCA, NMF, FastICA, Factor Analysis, Dictionary Learning, MDS, Isomap,
  LLE, Spectral Embedding, t-SNE, and UMAP.
- [`MlSelect`](str/MlSelect.md) ([`ML_SELECT`](sig/ML_SELECT.md)), [`MlHpo`](str/MlHpo.md) ([`ML_HPO`](sig/ML_HPO.md)), [`MlCalibrate`](str/MlCalibrate.md) ([`ML_CALIBRATE`](sig/ML_CALIBRATE.md)),
  [`MlExplain`](str/MlExplain.md) ([`ML_EXPLAIN`](sig/ML_EXPLAIN.md)) -- CV splitters and learning/validation curves;
  grid/random/successive-halving/GP Bayesian HPO; PAVA isotonic, Platt,
  temperature calibration, and conformal prediction; and permutation importance,
  PDP/ICE, TreeSHAP, LinearSHAP, and KernelSHAP.
- [`MlPretty`](str/MlPretty.md) ([`ML_PRETTY`](sig/ML_PRETTY.md)), [`MlRepl`](str/MlRepl.md) ([`ML_REPL`](sig/ML_REPL.md)) -- Wadler-Lindig reports and
  automatic `Compiler.addPrettyPrinter` hooks for fitted models.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Machine learning and NLP

| Signature |  |
| --- | --- |
| [`ML_ANOMALY`](sig/ML_ANOMALY.md) | Anomaly and outlier detection algorithms: Isolation Forest, Local Outlier Factor, FastMCD Elliptic Envelope, and One-Class SVM pipeline adapter. |
| [`ML_CALIBRATE`](sig/ML_CALIBRATE.md) | Probability calibration (exact O(n) PAVA isotonic regression, Lin-Lin-Weng Platt sigmoid scaling, temperature scaling, cross-validated calibrators, and threshold tuning) and distribution-free split/CQR conformal prediction. |
| [`ML_CLUSTER`](sig/ML_CLUSTER.md) | Unsupervised clustering algorithms: Lloyd/Elkan/MiniBatch K-Means, FasterPAM K-Medoids, DBSCAN, OPTICS, HDBSCAN, NN-chain Agglomerative, GMM, Variational Bayesian GMM, Spectral, MeanShift, AffinityPropagation, and BIRCH. |
| [`ML_DATASET`](sig/ML_DATASET.md) | Embedded public-domain benchmark datasets (`loadIris`, `loadWine`) and deterministic synthetic generators for classification, regression, manifold learning, and low-rank decomposition. |
| [`ML_DIM_REDUCE`](sig/ML_DIM_REDUCE.md) | Linear and nonlinear dimensionality reduction, matrix factorization, and manifold learning algorithms: PCA (Full and Randomized SVD), Incremental PCA, Truncated SVD, Kernel PCA, NMF (MU and HALS CD), FastICA, Factor Analysis, Dictionary Learning, Sparse Coder, MDS (Classical and SMACOF), Isomap, LLE, Spectral Embedding, t-SNE (Exact and Barnes-Hut), and UMAP. |
| [`ML_ERROR`](sig/ML_ERROR.md) | Structured diagnostic error codes, exception, and pre-allocation resource limits shared across `lib/ml`, `lib/ml/io`, `lib/ml/relation`, and `lib/ml/plot`. |
| [`ML_EXPLAIN`](sig/ML_EXPLAIN.md) | Model explainability: permutation feature importance, 1-D and 2-D partial dependence with individual conditional expectation (ICE), exact polynomial-time TreeSHAP and TreeSHAP pairwise interactions, analytical LinearSHAP, and model-agnostic KernelSHAP. |
| [`ML_FEATURE`](sig/ML_FEATURE.md) | Univariate statistical feature scoring (ANOVA F, chi-squared, and Kraskov/Ross KdTree mutual information), variance thresholding, k-best and percentile filters, model-based selection, and RFE/RFECV wrappers. |
| [`ML_GBDT`](sig/ML_GBDT.md) | Histogram and exact gradient-boosted decision trees (`HistGbdtClassifier`, `HistGbdtRegressor`, `HistGbdtRanker`) with 2nd-order Newton leaf weights, depth-wise and leaf-wise growth, native `NaN` and categorical splits, monotonic and interaction constraints, and LambdaMART ranking. |
| [`ML_GP`](sig/ML_GP.md) | Gaussian process regression and Laplace-approximated classification over a composable kernel algebra with ARD length scales and analytical marginal likelihood gradients. |
| [`ML_HPO`](sig/ML_HPO.md) | Hyperparameter optimization over [`MlPipe`](str/MlPipe.md) specs and [`MlSelect`](str/MlSelect.md) CV splits: grid search, random search, successive halving, and GP-surrogate Bayesian optimization with `TensorOptimize.lbfgsB` acquisition maximization. |
| [`ML_LIMITS`](sig/ML_LIMITS.md) | Pre-allocation resource bounds shared across `lib/ml`, `lib/ml/io`, `lib/ml/relation`, and `lib/ml/plot` to guard against oversized datasets, deep trees, and serialization bombs. |
| [`ML_LINEAR`](sig/ML_LINEAR.md) | Linear models for regression and classification, coordinate-descent sparse regularization paths, discriminant analysis, online SGD learners, and Naive Bayes classifiers with dense and sparse CSR support. |
| [`ML_MATRIX`](sig/ML_MATRIX.md) | Design matrix abstraction (`Tensor.f64` dense or `SparseMat.f64` sparse), dataset/label/target/weight validators, and row indexing utilities. |
| [`ML_METRICS`](sig/ML_METRICS.md) | Classification, regression, clustering, ranking, and probability calibration evaluation metrics plus composable scorer objects for cross-validation and hyperparameter optimization. |
| [`ML_NEIGHBORS`](sig/ML_NEIGHBORS.md) | Spatial neighbor search indexes (`Brute`, `KdTree`, `BallTree`) across dense and sparse designs, k-NN and radius classifiers/regressors, and Nearest Centroid with optional shrinkage. |
| [`ML_PIPE`](sig/ML_PIPE.md) | First-class open value-level estimator and transformer composition: pipelines, feature unions, column transformers, target transforms, multiclass/multioutput wrappers, voting, stacking, and bagging. |
| [`ML_PREPROC`](sig/ML_PREPROC.md) | Preprocessing transformers for scaling, non-linear power/quantile maps, polynomial/spline basis expansion, categorical/ordinal/target encoding, discretization, and univariate/k-NN/iterative MICE imputation. |
| [`ML_PRETTY`](sig/ML_PRETTY.md) | Pretty-printing documents and tabular/tree summaries for machine learning metrics, cross-validation results, hyperparameter search leaderboards, fitted models, feature importances, and Shapley explanations. |
| [`ML_REPL`](sig/ML_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for opaque machine learning model types in `lib/ml`. |
| [`ML_SELECT`](sig/ML_SELECT.md) | Cross-validation splitters, out-of-fold evaluation and prediction, and learning and validation curve diagnostics over [`MlPipe`](str/MlPipe.md) estimator specs. |
| [`ML_SVM`](sig/ML_SVM.md) | Support vector machines: LIBSVM SMO (`Svc`, `NuSvc`, `Svr`, `NuSvr`, `OneClassSvm`) and LIBLINEAR coordinate descent (`LinearSvc`, `LinearSvr`). |
| [`ML_TREE`](sig/ML_TREE.md) | Classification and regression decision trees (CART) with cost-complexity pruning, Random Forests, Extra-Trees, and AdaBoost ensembles. |

---

<sub>Generated by runedoc; do not edit.</sub>
