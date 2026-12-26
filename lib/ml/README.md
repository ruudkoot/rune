# Classical machine learning

<!-- Area: Machine learning and NLP -->

Pure Standard ML '97 classical machine learning: dense and sparse design-matrix
validation, datasets, evaluation metrics, composable estimator pipelines,
supervised and unsupervised learners, cross-validation, HPO, calibration,
explainability, and REPL formatting.

## Modules

- `MlError` (`ML_ERROR`), `MlLimits` (`ML_LIMITS`) -- structured error codes
  and pre-allocation resource limits shared across `lib/ml`, `lib/ml/io`,
  `lib/ml/relation`, and `lib/ml/plot`.
- `MlMatrix` (`ML_MATRIX`), `MlDataset` (`ML_DATASET`), `MlMetrics` (`ML_METRICS`),
  `MlPipe` (`ML_PIPE`) -- dense `Tensor.f64` and sparse `SparseMat.f64` design
  matrices, Iris/Wine benchmarks and synthetic generators, classification/regression/
  clustering/ranking/calibration metrics and CV scorers, and open estimator
  pipelines (`FeatureUnion`, `ColumnTransformer`, `TransformedTargetRegressor`,
  `OneVsRest`, `OneVsOne`, `OutputCode`, `Voting`, `Stacking`, `Bagging`).
- `MlPreproc` (`ML_PREPROC`), `MlFeature` (`ML_FEATURE`) -- scalers, power/quantile
  maps, polynomial/spline basis expansion, encoders, univariate/k-NN/MICE
  imputation, univariate feature tests (ANOVA F, chi-squared, mutual
  information), variance/k-best filters, and RFE/RFECV.
- `MlNeighbors` (`ML_NEIGHBORS`), `MlLinear` (`ML_LINEAR`), `MlTree` (`ML_TREE`),
  `MlGbdt` (`ML_GBDT`), `MlSvm` (`ML_SVM`), `MlGp` (`ML_GP`) -- Brute/KdTree/
  BallTree nearest neighbors, regularized linear/GLM/discriminant/SGD/Naive
  Bayes models, CART trees, Random Forests/Extra-Trees/AdaBoost, histogram and
  exact GBDT (`HistGbdtClassifier`/`Regressor`/`Ranker`), LIBSVM/LIBLINEAR SVMs,
  and Gaussian processes.
- `MlCluster` (`ML_CLUSTER`), `MlAnomaly` (`ML_ANOMALY`),
  `MlDimReduce` (`ML_DIM_REDUCE`) -- K-Means, K-Medoids, DBSCAN, OPTICS, HDBSCAN,
  Agglomerative, GMM/VBGMM, Spectral, MeanShift, AffinityPropagation, BIRCH;
  Isolation Forest, LOF, Elliptic Envelope, One-Class SVM; and PCA, Truncated/
  Kernel PCA, NMF, FastICA, Factor Analysis, Dictionary Learning, MDS, Isomap,
  LLE, Spectral Embedding, t-SNE, and UMAP.
- `MlSelect` (`ML_SELECT`), `MlHpo` (`ML_HPO`), `MlCalibrate` (`ML_CALIBRATE`),
  `MlExplain` (`ML_EXPLAIN`) -- CV splitters and learning/validation curves;
  grid/random/successive-halving/GP Bayesian HPO; PAVA isotonic, Platt,
  temperature calibration, and conformal prediction; and permutation importance,
  PDP/ICE, TreeSHAP, LinearSHAP, and KernelSHAP.
- `MlPretty` (`ML_PRETTY`), `MlRepl` (`ML_REPL`) -- Wadler-Lindig reports and
  automatic `Compiler.addPrettyPrinter` hooks for fitted models.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
