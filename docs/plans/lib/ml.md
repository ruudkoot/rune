# Roadmap: Pure Standard ML '97 Classical Machine Learning, Boosting, Clustering, Explainability & Tabular/Visual Stack (`lib/ml`, `lib/ml/io`, `lib/ml/relation`, `lib/ml/plot`)

**Status:** Planned (`M0`–`M20`, 2026-12-22; all eleven architectural decisions `D1`–`D11` resolved with the owner via `/grill-me`, fulfilling `CAP-A055` of `docs/plans/lib/missing1.md` and Layer 1 mathematical unification under `docs/plans/math/math.md`).

Building on Rune's native unboxed N-dimensional tensor engine (`lib/tensor`: `RealVector`/`RealArray`-backed `Tensor.f64`, cache-blocked pure-SML `Blas`, full `Lapack` SVD/QR/Cholesky/`eigh`/`lstsq`/`solve`, `logsumexp`/`softmax`, `Einsum`), numerical optimization and sparse/statistical core (`lib/math`: `Optimize`, `SparseLinAlg`, `Dist`, `Stats`, `Special`), deterministic splittable PRNG (`lib/random`), columnar relational DataFrames (`lib/relation`), native vector/statistical plotting (`lib/plot`, `lib/viz`), and strict structured codecs (`lib/json`, `lib/xml`, `lib/tensor/io`) — while keeping `runtime/`, `src/isa/`, all compiler-required libraries (`lib/basis`, `lib/collections`, `lib/binary`, `lib/unicode`, `lib/digest`, `lib/compiler`), all `*.plan` build plans, and [libhosts.sml](../../../tests/runner/libhosts.sml) **completely untouched** — this roadmap specifies **four strictly acyclic, `RuneOnly`, 100% pure-SML '97, zero-FFI (`no _prim`) libraries** in a new canonical **`Area: Machine learning and AI`** together with targeted **`M1` mathematical unifications in `lib/tensor` and `lib/math`**:

1. **Lower-Layer Mathematical Unification (`M1`, `RuneOnly`, zero `rune.plan` / bootstrap churn):**
   - **`lib/tensor`:** Add BLAS-`gemm` Gram-trick pairwise distance matrices (`Tensor.cdist`, `Tensor.pdist` across Euclidean, SquaredEuclidean, Manhattan, Chebyshev, Cosine, and Minkowski metrics) and deterministic weighted/unweighted random sampling (`Tensor.randChoice`) alongside existing `Tensor.randPerm`.
   - **`lib/math`:** Upgrade `SparseLinAlg.csr_mat` backing storage from boxed `real vector` to unboxed `RealVector.vector`; add row/column inspection, slicing, scaling, dense-matrix products (`matMulDense`, `matMulDenseT`), and `toTensor`/`fromTensor` bridges; add box-constrained **`Optimize.lbfgsB`**, L1-regularized **`Optimize.owlqn`**, and zero-copy unboxed **`Tensor.f64`** optimizer variants (`lbfgsTensor`, `lbfgsBTensor`, `owlqnTensor`, `conjugateGradientTensor`).
2. **Pure-Numeric Classical ML Core (`lib/ml` — `22` sealed demand-loaded modules, zero DB, zero JSON, zero XML, zero graphics):**
   - **Foundations, Validation & Benchmarks (`MlError`, `MlMatrix`, `MlDataset`):** Structured `MlError` codes and DoS resource `limits`, dense `Tensor.f64` + sparse `SparseLinAlg.csr_mat` matrix validation, deterministic synthetic dataset generators (`makeBlobs`, `makeMoons`, `makeCircles`, `makeClassification`, `makeRegression`, `makeFriedman1`–`3`, `makeSwissRoll`, `makeSCurve`, `makeSparseUncorrelated`, `makeLowRankMatrix`), and compact embedded public-domain benchmarks (`loadIris`, `loadWine`).
   - **Comprehensive Evaluation Metrics (`MlMetrics`):** Full Classification (`accuracy`, `balancedAccuracy`, `confusionMatrix`, `precision`/`recall`/`f1`/`fbeta`, `classificationReport`, binary & multiclass OvR/OvO `rocCurve`/`rocAuc`, `prCurve`/`averagePrecision`, `logLoss`, `brierScore`, `matthewsCorrcoef`, `cohenKappa`, `topKAccuracy`, `hammingLoss`, `jaccardScore`), Regression (`mse`, `rmse`, `mae`, `mape`, `medianAbsoluteError`, `maxError`, `r2`, `explainedVariance`, `meanPinballLoss`, `huberLoss`, `meanPoissonDeviance`), Clustering (`silhouetteScore`, `calinskiHarabasz`, `daviesBouldin`, `adjustedRandScore`, `normalizedMutualInfo`, `adjustedMutualInfo`, `vMeasure`, `fowlkesMallows`), Ranking (`ndcgScore`, `averagePrecisionAtK`, `mrrScore`), and Calibration (`calibrationCurve`, `ece`, `mce`) plus composable CV/HPO scorer objects.
   - **Preprocessing, Feature Engineering & Selection (`MlPreproc`, `MlFeature`):** `StandardScaler`, `MinMaxScaler`, `RobustScaler`, `MaxAbsScaler`, `Normalizer` (dense + sparse), `QuantileTransformer`, `PowerTransformer` (Yeo–Johnson & Box–Cox MLE), `Binarizer`, `PolynomialFeatures`, `SplineTransformer`, `LabelEncoder`, `OneHotEncoder` (dense + sparse), `OrdinalEncoder`, cross-fitted empirical-Bayes `TargetEncoder`, `KBinsDiscretizer`, `SimpleImputer`, `KnnImputer`, `IterativeImputer` (MICE), `VarianceThreshold`, ANOVA F / $\chi^2$ / exact Kraskov–Ross `KdTree` Mutual Information, `SelectKBest`, `SelectPercentile`, `SelectFromModel`, `Rfe`, and `Rfecv`.
   - **Composable Pipelines & Meta-Estimators (`MlPipe`):** Open first-class value-level estimator/transformer records (`Pipeline`, `FeatureUnion`, index-based `ColumnTransformer`, `TransformedTargetRegressor`, `OneVsRest`, `OneVsOne`, `OutputCode`, `MultiOutput`, `ClassifierChain`, `Voting`, `Stacking`, `Bagging`) complementing typed per-algorithm modules with zero functor boilerplate.
   - **Spatial Search & Neighbors (`MlNeighbors`):** `Brute` (`Tensor.cdist` BLAS Gram trick), `KdTree`, and `BallTree` spatial indexes across Euclidean, Manhattan, Chebyshev, Minkowski, Cosine, Mahalanobis, and Haversine metrics; `NearestNeighbors`, `KNeighborsClassifier`, `KNeighborsRegressor`, `RadiusNeighborsClassifier`, `RadiusNeighborsRegressor`, and `NearestCentroid`.
   - **Linear Models, Generative Classifiers & Online SGD (`MlLinear`):** `LinearRegression`, `Ridge`/`RidgeCV`, `Lasso`/`ElasticNet` (active-set coordinate descent + regularization paths + `Lars`), `LogisticRegression` (binary & multinomial softmax, L2 via `Optimize.lbfgsTensor`, L1/ElasticNet via `Optimize.owlqnTensor`/CD, dense + sparse CSR), `RidgeClassifier`, `HuberRegressor`, `QuantileRegressor`, `RansacRegressor`, `KernelRidge`, `SgdClassifier`/`SgdRegressor` (online `partialFit`), `Perceptron`, `PassiveAggressive`, `Lda` (SVD / Ledoit–Wolf shrinkage), `Qda`, and `GaussianNb` / `MultinomialNb` / `BernoulliNb` / `ComplementNb` (dense + sparse).
   - **Decision Trees, Random Forests, Extra-Trees & AdaBoost (`MlTree`):** Flat struct-of-arrays CART `DecisionTreeClassifier` (Gini/Entropy) and `DecisionTreeRegressor` (MSE/FriedmanMSE/MAE/Poisson) with sample weights and Breiman minimal cost-complexity pruning (`ccpAlpha` + pruning path), `RandomForest` and `ExtraTrees` (OOB scoring & MDI importances), and `AdaBoost` (SAMME / AdaBoost.R2).
   - **XGBoost / LightGBM-Grade Histogram GBDT (`MlGbdt`):** `HistGbdtClassifier`, `HistGbdtRegressor`, and `HistGbdtRanker` (LambdaMART) featuring both 256-bin quantile-sketch histograms (with parent-minus-child histogram subtraction) and exact greedy splitting, 2nd-order Newton leaf weights with L1 ($\alpha$) / L2 ($\lambda$) / $\gamma$ / `minChildWeight`, both depth-wise (XGBoost) and leaf-wise best-first (LightGBM `maxLeaves`) growth, native `NaN` optimal split directions, native Fisher/LightGBM optimal categorical splits, monotonic and feature-interaction constraints, early stopping, and Squared/Absolute/Huber/Quantile/Poisson/LogLoss/MultiSoftmax/LambdaRank objectives.
   - **Support Vector Machines — LIBSVM SMO & LIBLINEAR CD (`MlSvm`):** Exact LIBSVM-grade SMO (Fan–Chen–Lin 2005 2nd-order working-set selection, shrinking, LRU kernel cache, KKT violation diagnostics) for `Svc` (C-SVM, OvO multiclass, Platt probabilities), `NuSvc`, `Svr`, `NuSvr`, and `OneClassSvm` (Linear, RBF, Polynomial, Sigmoid, Precomputed kernels), plus LIBLINEAR-grade dual coordinate descent `LinearSvc` and `LinearSvr` (dense + sparse CSR).
   - **Gaussian Processes (`MlGp`):** `GaussianProcessRegressor` and `GaussianProcessClassifier` (Laplace approximation) over a composable kernel algebra (`Rbf`, `Matern` $\nu \in \{0.5, 1.5, 2.5\}$, `RationalQuadratic`, `ExpSineSquared`, `DotProduct`, `White`, `Constant`, `Sum`, `Product`, ARD anisotropic scaling) with analytical log-marginal-likelihood gradients optimized via `Optimize.lbfgsBTensor`.
   - **Clustering & Anomaly Detection (`MlCluster`, `MlAnomaly`):** `KMeans` (k-means++, Lloyd + Elkan triangle-inequality acceleration), `MiniBatchKMeans`, `KMedoids` (FasterPAM), `Dbscan`, `Optics`, `Hdbscan` (mutual-reachability MST + condensed tree EOM/Leaf + GLOSH), `AgglomerativeClustering` (Single/Complete/Average/Ward $O(n^2)$ NN-chain + SciPy-compatible linkage matrix), `GaussianMixture` (Full/Tied/Diag/Spherical EM + BIC/AIC) + `BayesianGaussianMixture` (Variational Dirichlet Process EM), `SpectralClustering`, `MeanShift`, `AffinityPropagation`, `Birch`; plus `IsolationForest`, `LocalOutlierFactor`, `OneClassSvm`, and `EllipticEnvelope` (FastMCD).
   - **Dimensionality Reduction & Manifold Learning (`MlDimReduce`):** `Pca` (full SVD + Halko–Martinsson–Tropp Randomized SVD + whitening), `IncrementalPca`, `TruncatedSvd` (dense + sparse CSR), `KernelPca`, `Nmf` (NNDSVD + MU & HALS CD, Frobenius & KL), `FastIca`, `FactorAnalysis`, `DictionaryLearning` / `SparseCoder` (OMP + Lasso), `Mds` (classical + SMACOF), `Isomap`, `Lle`, `SpectralEmbedding`, `Tsne` (exact + $O(N \log N)$ Barnes–Hut quadtree/octree), and `Umap` (fuzzy simplicial set + spectral init + negative-sampling SGD).
   - **Model Selection, HPO, Calibration, Conformal Prediction & Explainability (`MlSelect`, `MlHpo`, `MlCalibrate`, `MlExplain`):** Full CV splitters (`trainTestSplit`, `KFold`, `StratifiedKFold`, `GroupKFold`, `StratifiedGroupKFold`, `Repeated*`, `LeaveOneOut`, `LeaveOneGroupOut`, `ShuffleSplit`, `TimeSeriesSplit`, `learningCurve`, `validationCurve`), HPO (`GridSearchCV`, `RandomSearchCV`, `HalvingGridSearchCV`, `HalvingRandomSearchCV`, and GP-surrogate `BayesSearchCV` over `MlGp`), Calibration (`PlattCalibrator`, exact $O(n)$ PAVA `IsotonicRegression`/`IsotonicCalibrator`, `TemperatureScaling`, `CalibratedClassifierCV`, `TunedThresholdClassifier`), distribution-free Conformal Prediction (`SplitConformalClassifier` LAC/APS/RAPS, `SplitConformalRegressor`, `CqrConformalRegressor`), and Explainability (`permutationImportance`, 1D/2D `partialDependence` + ICE, exact polynomial-time **`TreeShap`** + pairwise interactions, analytical **`LinearShap`**, and model-agnostic **`KernelShap`**).
   - **Formatting & REPL Integration (`MlPretty`, `MlRepl`):** Publication-ready `Pretty.doc` tables (confusion matrices, classification reports, CV/HPO leaderboards, ASCII decision trees, feature importances) and automatic `Compiler.addPrettyPrinter` hooks in `REPL_LIBS`.
3. **Model Persistence & External Interchange (`lib/ml/io` — `4` sealed demand-loaded modules):**
   - Bomb-bounded versioned Rune-native `.rml` model persistence (`MlPersist`: canonical JSON metadata + IEEE-754 binary / `.safetensors` weights), official **XGBoost JSON** model import/export (`MlXgboostJson`), streaming **LIBSVM sparse dataset & `.model`** codecs (`MlLibsvm`), and **DMG PMML 4.4 XML** export (`MlPmml` over `lib/xml`).
4. **Relational DataFrame Bridge (`lib/ml/relation` — `1` sealed demand-loaded module):**
   - `MlRel`: Zero-copy `RealVector` feature extraction from `Rel.t`, named mixed-type `RelColumnTransformer` (handling numeric, categorical, boolean, and nullable columns while preserving feature names), and attaching predictions, probabilities, conformal sets/intervals, cluster IDs, embeddings, and named `TreeShap` attributions directly back onto `Rel.t`.
5. **ML Diagnostic Visualizations (`lib/ml/plot` — `2` sealed demand-loaded modules):**
   - `MlPlotTheme` and `MlPlot` over `lib/plot` and `lib/viz`: ROC & PR curves, annotated confusion-matrix heatmaps, calibration reliability diagrams, learning & validation curves with CV error bands, 2D decision-boundary contours, hierarchical dendrograms, PCA scree & biplots, 2D/3D manifold embeddings, feature-importance error bars, 1D/2D PDP/ICE plots, and local/global TreeSHAP waterfall & summary charts (exportable to SVG, PNG, and PDF).
6. **Explicit Non-Goals (Clean Boundaries with Adjacent `missing1.md` Part A Libraries):**
   - **Deep learning, neural networks, backpropagation, MLP layers, ONNX protobuf & LLM inference** belong exclusively to `lib/autograd` (`CAP-A052`) and `lib/nn` (`CAP-A056`, once `lib/protobuf` `CAP-A029` exists).
   - **Classical/Bayesian statistical inference, GLM p-values, mixed-effects (`lme4`), survival analysis, ARIMA/GARCH econometrics & MCMC/HMC** belong exclusively to `lib/stats` (`CAP-A051`).
   - **NLP BPE/WordPiece tokenizers, stemming, speech & BM25/HNSW billion-scale ANN search** belong exclusively to `lib/nlp` (`CAP-A057`) and `lib/search` (`CAP-A043`).
   - **C/C++ FFI shims** (`libsvm`, `libxgboost`, `libmlpack`, `libdlib`) and **non-Rune SML '97 host compilers** (`MLton`, `Poly/ML`, `SML/NJ`, `MLKit`) are outside scope (`lib/ml*` are 100% pure SML and `RuneOnly`; native BLAS/LAPACK acceleration plugs transparently beneath `lib/ml` through `lib/tensor`'s existing `Blas.registerBackend` / `Lapack.registerBackend` hooks).

---

## Critical Review of `missing1.md` (`CAP-A055`) & Ecosystem Alignment

Reviewing `CAP-A055` in `docs/plans/lib/missing1.md` against the live Rune codebase (where `lib/tensor` and `lib/tensor/io` are now complete, `lib/math` already delegates dense linear algebra to `lib/tensor`, and `lib/stats` does not yet exist) surfaced five architectural tensions that this roadmap deliberately resolves:

1. **100% Pure SML '97 vs. Fragile C/C++ FFI (`D1`):** `missing1.md` proposed wrapping `libsvm`, `libxgboost`, `libmlpack`, and `libdlib` via C/C++ FFI (`lib/ffi/runtime`). Three of those (`libxgboost`, `libmlpack`, `libdlib`) are C++ template/exception libraries that require brittle C shims and platform-specific builds, none are installed on the baseline workstation, and all five recent `missing1.md` library roadmaps (`tensor.md`, `bio.md`, `astro.md`, `chem.md`, `gis.md`) chose 100% pure SML '97. Because `lib/tensor` already gives us unboxed `RealVector`/`RealArray` storage, cache-blocked `Blas.gemm`, and full `Lapack`, implementing all classical ML algorithms natively in pure SML delivers full portability, zero FFI boundary copies, deterministic SplitMix64 reproducibility, exact KKT/TreeSHAP introspection, and transparent future speedup whenever a native `BLAS_BACKEND` is registered on `lib/tensor`. External C++/Python/R toolkits serve strictly as differential test oracles in `bin/rune-external mlconf`.
2. **Eliminating the `lib/stats` Blocker & Splitting Heavy Companion Bridges (`D2`, `D8`):** `missing1.md` listed `requires: collections, random, math, relation, lib/tensor, lib/stats`. However, `lib/stats` (`CAP-A051`) is not yet built, while `lib/math` already ships `Stats`, `Dist`, `Special`, `Optimize`, and `SparseLinAlg`, which provide everything classical ML needs. Meanwhile, pulling `lib/relation` (SQLite/CSV/calendar), `lib/xml`/`lib/json`/`lib/zip`, or `lib/plot` (Draw/Font/Image) into `lib/ml` core would bloat every pure-numeric ML consumer. Splitting into **`lib/ml`** (lean pure-numeric core), **`lib/ml/io`** (`.rml`, XGBoost JSON, LIBSVM, PMML 4.4 XML), **`lib/ml/relation`** (DataFrame bridge), and **`lib/ml/plot`** (diagnostic figures) keeps every dependency cone minimal and strictly acyclic.
3. **Dense Tensors + Sparse CSR Without Duplication (`D3`, `D9`):** Classical ML on one-hot categoricals, high-dimensional tabular data, and bag-of-words features requires sparse linear/SVM/Naive Bayes/TruncatedSVD paths. Rather than inventing a second CSR matrix type inside `lib/ml` (violating `docs/plans/math/math.md`), `M1` upgrades `lib/math`'s existing `SparseLinAlg.csr_mat` to unboxed `RealVector.vector` storage with row slicing and `matMulDense`/`toTensor`/`fromTensor`, and adds BLAS-`gemm` pairwise distances (`cdist`/`pdist`) and `randChoice` to `lib/tensor` plus `Optimize.lbfgsB`/`owlqn` and `Tensor.f64` optimizer entry points to `lib/math`.
4. **Idiomatic SML '97 Estimator Composition (`D4`):** Python's `scikit-learn` relies on duck-typed mutable estimator classes (`fit` mutating `self`, `set_params(**kwargs)`). Translating that naively into SML either forces verbose nested functors or loses static safety. Our dual-layer design gives every algorithm a clean, immutable, statically-typed SML module (`config` + `fit` + `model` + typed accessors) **and** a lightweight first-class record adapter into `MlPipe` so heterogeneous `Pipeline`, `Voting`, `Stacking`, `CalibratedClassifierCV`, `crossValScore`, `GridSearchCV`, and `BayesSearchCV` compose effortlessly with zero mutation and bit-exact determinism via explicit `seed : Word64.word`.
5. **External-Counterpart Documentation & Multi-Oracle Conformance (`D10`, `D11`):** Following `docs/plans/math/math.md`, every signature documents its external counterparts (`scikit-learn`, `XGBoost`, `LightGBM`, `LIBSVM`/`LIBLINEAR`, `SciPy`, `R`, `Julia MLJ.jl`, `Rust linfa`), all four libraries establish the new canonical **`Area: Machine learning and AI`** in `docs/lib/README.md`, and `bin/rune-external mlconf` verifies against mathematical optimality certificates (SVM KKT, Lasso subdifferential, TreeSHAP local additivity, PAVA isotonic optimality), locally installed `NumPy`/`SciPy`, and full multi-engine `scikit-learn` / `XGBoost` / `LIBSVM` / `R` differential oracles.

---

## Owner-Confirmed Architectural Decisions (`D1`–`D11`)

| ID | Branch | Confirmed Decision |
|---|---|---|
| **D1** | **Implementation model** | **100% Pure SML '97** (zero C FFI, zero `_prim`), built on `lib/tensor` and `lib/math`; external toolkits (`scikit-learn`, `XGBoost`, `LightGBM`, `LIBSVM`, `SciPy`, `R`) serve strictly as differential test oracles via `bin/rune-external mlconf`. |
| **D2** | **Package layering & `lib/stats` independence** | Strictly acyclic `RuneOnly` library suite independent of unbuilt `lib/stats`: lean zero-DB/zero-XML/zero-JSON/zero-graphics **`lib/ml`** core + **`lib/ml/io`** (persistence & interchange) + **`lib/ml/relation`** (DataFrame bridge) + **`lib/ml/plot`** (diagnostic visualizations). |
| **D3** | **Feature representation, sparsity, NaN & categoricals** | **`Tensor.f64`** primary dense `[nSamples, nFeatures]` API everywhere (`Tensor.i64` discrete class/cluster labels) + sparse-native paths reusing `lib/math`'s **`SparseLinAlg.csr_mat`** (linear, logistic, SGD, linear SVM, Naive Bayes, TruncatedSVD, k-NN, OneHotEncoder) + **native `NaN` default directions** & **native Fisher/LightGBM categorical splits** in `HistGbdt` (fast-fail `NonFiniteInput` elsewhere). |
| **D4** | **Estimator / Pipeline API & determinism** | **Dual-layer SML '97 API:** typed direct per-algorithm modules (opaque immutable `model`, `config` + `defaultConfig`, `fit`/`predict`/inspection) paired with open first-class value-level estimator/transformer records in **`MlPipe`** (heterogeneous `Pipeline`, `Voting`, `Stacking`, `OvR`/`OvO`, CV, HPO with zero functor boilerplate) and explicit `seed : Word64.word` via `Random.fromSeed`/`Random.split` for bit-reproducible runs. |
| **D5** | **Supervised scope & boundaries** | Full `scikit-learn` + `XGBoost`/`LightGBM` + `LIBSVM`/`LIBLINEAR` classical supervised stack: Linear/GLM-ML, Naive Bayes, LDA/QDA, CART + CCP pruning, RF/ExtraTrees/AdaBoost/Bagging/Voting/Stacking, XGBoost/LightGBM-grade `HistGbdt` (exact + 256-bin, Newton 2nd-order, depth/leaf-wise, NaN/categorical, monotonic & interaction constraints, ranking), LIBSVM SMO + LIBLINEAR CD SVMs, KD-Tree/Ball-Tree k-NN, AND **Gaussian Processes (`MlGp`: GPR/GPC with composable kernels)**. Neural nets/MLPs stay strictly in `lib/nn`; inference/MCMC stay strictly in `lib/stats`. |
| **D6** | **Unsupervised, anomaly & manifold scope** | Full suite: K-Means (k-means++/Elkan/MiniBatch), K-Medoids (FasterPAM), DBSCAN, OPTICS, HDBSCAN, Agglomerative (Single/Complete/Average/Ward + SciPy-compatible linkage dendrogram), GMM (Full/Tied/Diag/Spherical + BIC/AIC + Variational Bayesian GMM), Spectral/MeanShift/AffinityProp/BIRCH; Anomaly (`IsolationForest`, `LocalOutlierFactor`, `OneClassSvm`, FastMCD `EllipticEnvelope`); Decomposition & Manifolds (`Pca` + Randomized/Incremental/Kernel PCA, `TruncatedSvd` dense+sparse, `Nmf`, `FastIca`, `FactorAnalysis`, `DictionaryLearning`/`SparseCoder`, `Mds`/SMACOF, `Isomap`, `Lle`, `SpectralEmbedding`, Barnes–Hut `Tsne`, and `Umap`). |
| **D7** | **Preprocessing, selection, HPO, calibration & explainability** | Full workflow stack: all scalers, Yeo–Johnson/Box–Cox, OneHot/Ordinal/Target/Label encoders, Simple/KNN/MICE imputers, Polynomial/Spline features, Variance/F/$\chi^2$/Kraskov-MI/RFE feature selection; full CV splitters (Stratified/Group/TimeSeries/Repeated/LOO + learning/validation curves); Grid/Random/Successive-Halving AND **GP-based `BayesSearchCV`** (reusing `MlGp`); Platt/exact-PAVA Isotonic/Temperature calibration + **Split/CQR Conformal Prediction**; Permutation Importance, 1D/2D PDP/ICE, exact **`TreeShap`** + interactions, **`LinearShap`**, and **`KernelShap`**; full Classification/Regression/Clustering/Ranking/Calibration metrics. |
| **D8** | **Persistence & external interchange** | Companion **`lib/ml/io`** providing versioned Rune-native **`MlPersist`** (JSON metadata + IEEE-754 binary/`.safetensors` blobs, strict `MlLimits` bomb protection), **`MlXgboostJson`** (XGBoost JSON import/export), **`MlLibsvm`** (streaming LIBSVM sparse data & `.model` codec), and **`MlPmml`** (DMG PMML 4.4 XML export over `lib/xml`). ONNX-ML stays in `lib/nn` once `lib/protobuf` exists. |
| **D9** | **Cross-library refactors (`M1`)** | Broader `M1` refactor across both **`lib/tensor`** (`cdist`/`pdist` BLAS Gram trick + `randChoice`) and **`lib/math`** (unboxed `RealVector` `SparseLinAlg` + row slicing + `matMulDense`/`matMulDenseT` + `toTensor`/`fromTensor`; `Optimize.lbfgsB`, `Optimize.owlqn`, and unboxed `Tensor.f64` optimizer variants) — both `RuneOnly`, zero compiler/`*.plan`/bootstrap churn. |
| **D10** | **Canonical `docs/lib` Area** | Introduce a new canonical **`Area: Machine learning and AI`** in `docs/lib/README.md` (`Makefile` `DOCS_OVERVIEW`) for `lib/ml`, `lib/ml/io`, `lib/ml/relation`, and `lib/ml/plot` (creating the dedicated home for `missing1.md`'s A7 ML/NN/NLP/CV cluster). |
| **D11** | **Datasets, REPL, bomb proof & oracles** | Built-in `MlDataset` (synthetic generators + compact Iris/Wine benchmarks), `MlRepl` in `REPL_LIBS`, 16 MiB fixed-heap bomb proof (`lib/ml/@bomb-bound`), 8 standalone `RuneOnly` examples (`examples/ml/`), and 3-tier **`bin/rune-external mlconf`** (offline KATs/KKT/TreeSHAP/PAVA certificates, live NumPy/SciPy baseline, and live multi-engine `scikit-learn` + `XGBoost` JSON round-trip + `LIBSVM` model round-trip + `R` `stats`/`dbscan` verification). |

---

## Status & Milestone DAG (`M0`–`M20`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Owner-approved roadmap promoted to `docs/plans/lib/ml.md` | Owner `/grill-me` approval | Complete |
| **M1** | **Lower-Layer Mathematical Unification (`lib/tensor` & `lib/math`):** `Tensor.cdist`/`pdist` (BLAS Gram trick + Minkowski/Cosine/Manhattan/Chebyshev) & `Tensor.randChoice`; `SparseLinAlg` unboxed `RealVector` migration + row inspection/slicing + `matMulDense`/`matMulDenseT` + `toTensor`/`fromTensor`; `Optimize.lbfgsB`, `Optimize.owlqn`, and `Tensor.f64` optimizer variants; re-verify all `tensor` + `math` dependents | M0 | Complete |
| **M2** | **ML Core Foundations, Validation, Datasets, Metrics & Open Pipeline Layer (`MlError`, `MlMatrix`, `MlDataset`, `MlMetrics`, `ml_split`, `MlPipe`):** `lib/ml/{library.build,README.md}`, structured error codes & DoS `limits`, dense+sparse validation, all synthetic dataset generators + embedded Iris/Wine, full Classification/Regression/Clustering/Ranking/Calibration metrics, internal stratified/K-fold splitter, and first-class `MlPipe` composition (`Pipeline`, `FeatureUnion`, `ColumnTransformer`, `TransformedTarget`, `OneVsRest`/`OneVsOne`/`OutputCode`/`MultiOutput`/`ClassifierChain`, `Voting`/`Stacking`/`Bagging`) | M1 | Complete |
| **M3** | **Spatial Search & Neighbors (`MlNeighbors`):** `Brute` (`Tensor.cdist`), `KdTree`, `BallTree`, all distance metrics, `NearestNeighbors` (dense + sparse), `KNeighbors{Classifier,Regressor}`, `RadiusNeighbors{Classifier,Regressor}`, `NearestCentroid`, plus `MlPipe` adapters | M2 | Complete |
| **M4** | **Linear Models, Generative Classifiers & Online SGD (`MlLinear`):** `LinearRegression`, `Ridge`/`RidgeCV`, `Lasso`/`ElasticNet` (active-set CD + paths + LARS), `LogisticRegression` (binary/multinomial, L2 L-BFGS, L1/EN OWL-QN/CD, dense+sparse), `RidgeClassifier`, `HuberRegressor`, `QuantileRegressor`, `RansacRegressor`, `KernelRidge`, `Sgd{Classifier,Regressor}`, `Perceptron`, `PassiveAggressive`, `Lda` (SVD + Ledoit–Wolf), `Qda`, `GaussianNb`/`MultinomialNb`/`BernoulliNb`/`ComplementNb`, plus `MlPipe` adapters | M1, M2 | Complete |
| **M5** | **Preprocessing, Feature Engineering & Selection (`MlPreproc`, `MlFeature`):** all scalers, `QuantileTransformer`, `PowerTransformer` (Yeo–Johnson/Box–Cox), `PolynomialFeatures`, `SplineTransformer`, `LabelEncoder`, `OneHotEncoder` (dense+sparse), `OrdinalEncoder`, cross-fitted `TargetEncoder`, `KBinsDiscretizer`, `SimpleImputer`, `KnnImputer` (`MlNeighbors`), `IterativeImputer` (MICE via `MlLinear.Ridge`), `VarianceThreshold`, ANOVA F/$\chi^2$/Kraskov-MI (`KdTree`), `SelectKBest`/`SelectPercentile`/`SelectFromModel`, `Rfe`/`Rfecv`, plus `MlPipe` adapters | M2, M3, M4 | Complete |
| **M6** | **Decision Trees, Random Forests, Extra-Trees & AdaBoost (`MlTree`):** flat-array CART `DecisionTree{Classifier,Regressor}` with sample weights & Breiman CCP pruning + pruning path, `RandomForest{Classifier,Regressor}` (OOB + MDI), `ExtraTrees{Classifier,Regressor}`, `AdaBoost{Classifier,Regressor}`, plus `MlPipe` adapters | M2 | Complete |
| **M7** | **XGBoost / LightGBM-Grade Histogram GBDT (`MlGbdt`):** `HistGbdt{Classifier,Regressor,Ranker}`, exact greedy + 256-bin quantile-sketch histograms with subtraction trick, 2nd-order Newton leaf weights ($\alpha,\lambda,\gamma$, `minChildWeight`), depth-wise & leaf-wise (`maxLeaves`) growth, native `NaN` default directions, native Fisher/LightGBM categorical splits, monotonic & interaction constraints, early stopping, all 8 loss objectives, plus `MlPipe` adapters | M6 | Complete |
| **M8** | **Support Vector Machines (`MlSvm`):** exact LIBSVM-grade SMO (Fan–Chen–Lin 2nd-order WSS, shrinking, LRU kernel cache, KKT diagnostic) for `Svc` (C-SVM + OvO + Platt), `NuSvc`, `Svr`, `NuSvr`, `OneClassSvm` (all 5 kernel types), plus LIBLINEAR-grade dual coordinate descent `LinearSvc`/`LinearSvr` (dense + sparse CSR), plus `MlPipe` adapters | M1, M2 | Complete |
| **M9** | **Gaussian Processes (`MlGp`):** composable kernel algebra (`Rbf`, `Matern`, `RationalQuadratic`, `ExpSineSquared`, `DotProduct`, `White`, `Constant`, `Sum`, `Product`, ARD), exact log-marginal-likelihood gradients, `GaussianProcessRegressor` (Cholesky + multi-restart `Optimize.lbfgsBTensor`), `GaussianProcessClassifier` (Laplace approximation binary + OvR), plus `MlPipe` adapters | M1, M2 | Complete |
| **M10** | **Clustering & Anomaly Detection (`MlCluster`, `MlAnomaly`):** `KMeans` (k-means++/Lloyd/Elkan), `MiniBatchKMeans`, `KMedoids` (FasterPAM), `Dbscan`, `Optics`, `Hdbscan` (MST + condensed tree EOM/Leaf + GLOSH), `AgglomerativeClustering` (Single/Complete/Average/Ward NN-chain + SciPy linkage), `GaussianMixture` + `BayesianGaussianMixture` (Variational DP-EM), `SpectralClustering`, `MeanShift`, `AffinityPropagation`, `Birch`; `IsolationForest`, `LocalOutlierFactor`, `EllipticEnvelope` (FastMCD), plus `MlPipe` adapters | M3, M8 | Complete |
| **M11** | **Dimensionality Reduction & Manifold Learning (`MlDimReduce`):** `Pca` (Full + Randomized SVD), `IncrementalPca`, `TruncatedSvd` (dense+sparse), `KernelPca`, `Nmf` (NNDSVD + MU/HALS, Frobenius/KL), `FastIca`, `FactorAnalysis`, `DictionaryLearning`/`SparseCoder`, `Mds`/SMACOF, `Isomap`, `Lle`, `SpectralEmbedding`, `Tsne` (Exact + Barnes–Hut quadtree/octree), `Umap` (fuzzy simplicial set + spectral init + negative-sampling SGD), plus `MlPipe` adapters | M1, M3, M10 | Complete |
| **M12** | **Model Selection, Cross-Validation & HPO (`MlSelect`, `MlHpo`):** all CV splitters (`trainTestSplit`, `KFold`, `StratifiedKFold`, `GroupKFold`, `StratifiedGroupKFold`, `Repeated*`, `LeaveOneOut`, `LeaveOneGroupOut`, `ShuffleSplit`, `TimeSeriesSplit`) + `crossValScore`/`crossValidate`/`crossValPredict`/`learningCurve`/`validationCurve`; `GridSearchCV`, `RandomSearchCV`, `HalvingGridSearchCV`, `HalvingRandomSearchCV`, and GP-surrogate `BayesSearchCV` (reusing `MlGp`) | M5, M6, M7, M8, M9, M10, M11 | Complete |
| **M13** | **Calibration, Conformal Prediction & Explainability (`MlCalibrate`, `MlExplain`):** exact $O(n)$ PAVA `IsotonicRegression`, `PlattCalibrator`, `IsotonicCalibrator`, `TemperatureScaling`, `CalibratedClassifierCV`, `TunedThresholdClassifier`, `SplitConformalClassifier` (LAC/APS/RAPS), `SplitConformalRegressor`, `CqrConformalRegressor`; `permutationImportance`, 1D/2D `partialDependence` + ICE, exact **`TreeShap`** + interactions, **`LinearShap`**, and **`KernelShap`** | M5, M6, M7, M12 | Complete |
| **M14** | **Pretty Formatting & REPL Integration (`MlPretty`, `MlRepl`):** `Pretty.doc` confusion matrices, classification reports, CV/HPO tables, ASCII tree diagrams, feature importances; automatic `Compiler.addPrettyPrinter` hooks in `REPL_LIBS` + `tests/repl/library_ml.{in,expected}` | M12, M13 | Complete |
| **M15** | **Persistence & External Model Interchange (`lib/ml/io`):** `MlPersist` (versioned `.rml` JSON + `.safetensors`/binary weights with strict `MlLimits`), `MlXgboostJson` (XGBoost JSON import/export), `MlLibsvm` (streaming sparse dataset + `.model` codec), and `MlPmml` (DMG PMML 4.4 XML export) | M7, M8, M10, M12 | Complete |
| **M16** | **Relational DataFrame Bridge (`lib/ml/relation`):** `MlRel` zero-copy `RealVector` extraction, typed `RelColumnTransformer` for mixed numeric/categorical/nullable `Rel.t` columns, and attaching predictions/probabilities/conformal intervals/clusters/embeddings/TreeSHAP values back onto `Rel.t` | M4, M12, M13 | Complete |
| **M17** | **ML Diagnostic Visualizations (`lib/ml/plot`):** `MlPlotTheme` + `MlPlot` (ROC/PR curves, confusion matrices, calibration reliability diagrams, learning/validation curves, 2D decision boundaries, dendrograms, PCA scree/biplots, t-SNE/UMAP embeddings, feature importances, PDP/ICE, TreeSHAP waterfall/summary charts) | M10, M11, M12, M13 | Complete |
| **M18** | **Unit, QuickCheck Law, Mathematical Certificate & 16 MiB Bomb Proof Suites:** `tests/lib/ml/*`, `tests/lib/ml/io/*`, `tests/lib/ml/relation/*`, `tests/lib/ml/plot/*`, exact KKT/TreeSHAP/PAVA/monotonicity/conformal-coverage suites, and `tests/runner/ml-bomb-bound.sml` (`lib/ml/@bomb-bound` under `runevm --heap 16M`) | M14, M15, M16, M17 | Complete |
| **M19** | **3-Tier Multi-Oracle Conformance Runner (`bin/rune-external mlconf`):** `tests/runner/mlconf.sml` wired into `external-main.sml` & `Makefile` — Tier 1 offline KATs & mathematical optimality certificates (`--no-oracle`), Tier 2 live NumPy/SciPy baseline, Tier 3 live `scikit-learn` + `XGBoost` (incl. JSON model cross-loading) + `LIBSVM` (incl. `.model` cross-loading) + `R` `stats`/`dbscan` (`--require-oracles`) | M18 | Complete |
| **M20** | **8 `RuneOnly` Examples (`examples/ml/`), `runedoc` Docs, CI Wiring & Sign-Off:** 8 standalone examples wired into `exampleprojects.sml`, new `Area: Machine learning and AI` in `Makefile` (`REPL_LIBS`, `DOCS_ML_IO`, `DOCS_ML_RELATION`, `DOCS_ML_PLOT`, `DOCS_OVERVIEW`), `AGENTS.md`, `tests/runner/{tools.sml,components.tsv,external-main.sml}`, `make docs && make check-docs`, full `bin/rune-test`, `test-repl`, `lib/ml/@bomb-bound`, and `bin/rune-external mlconf` | M19 | Complete |

```mermaid
flowchart TD
  M0["M0: Roadmap & decisions D1-D11"]
  M1["M1: lib/tensor (cdist/pdist/randChoice) & lib/math (SparseLinAlg/lbfgsB/owlqn)"]
  M2["M2: MlError, MlMatrix, MlDataset, MlMetrics, ml_split, MlPipe"]
  M3["M3: MlNeighbors (Brute/KdTree/BallTree/kNN)"]
  M4["M4: MlLinear (OLS/Ridge/Lasso/Logistic/SGD/NB/LDA/QDA)"]
  M5["M5: MlPreproc & MlFeature (Scalers/Encoders/MICE/MI/RFE)"]
  M6["M6: MlTree (CART/CCP/RF/ExtraTrees/AdaBoost)"]
  M7["M7: MlGbdt (XGBoost/LightGBM HistGBDT)"]
  M8["M8: MlSvm (LIBSVM SMO + LIBLINEAR CD)"]
  M9["M9: MlGp (Gaussian Processes GPR/GPC)"]
  M10["M10: MlCluster & MlAnomaly"]
  M11["M11: MlDimReduce (PCA/NMF/ICA/t-SNE/UMAP)"]
  M12["M12: MlSelect & MlHpo (CV/Grid/Random/Halving/Bayes)"]
  M13["M13: MlCalibrate (PAVA/Conformal) & MlExplain (TreeSHAP/Linear/KernelSHAP)"]
  M14["M14: MlPretty & MlRepl"]
  M15["M15: lib/ml/io (MlPersist, MlXgboostJson, MlLibsvm, MlPmml)"]
  M16["M16: lib/ml/relation (MlRel)"]
  M17["M17: lib/ml/plot (MlPlotTheme, MlPlot)"]
  M18["M18: Unit, QuickCheck, Certificates & 16 MiB @bomb-bound"]
  M19["M19: bin/rune-external mlconf (3-tier multi-oracle)"]
  M20["M20: 8 Examples, runedoc, Area wiring & Final Verification"]

  M0 --> M1 --> M2
  M2 --> M3 --> M5
  M2 --> M4 --> M5
  M2 --> M6 --> M7
  M2 --> M8 --> M10
  M2 --> M9
  M3 --> M10 --> M11
  M5 & M6 & M7 & M8 & M9 & M10 & M11 --> M12
  M4 & M6 & M7 & M12 --> M13
  M12 & M13 --> M14
  M7 & M8 & M10 & M12 --> M15
  M5 & M12 & M13 --> M16
  M10 & M11 & M12 & M13 --> M17
  M14 & M15 & M16 & M17 --> M18 --> M19 --> M20
```

---

## Dependency Graph (Strictly Acyclic)

```mermaid
flowchart TD
    basis["lib/basis (RealVector, Word8Vector, IntInf, Compiler)"]
    core["lib/collections, lib/binary, lib/rational, lib/random, lib/pretty, lib/io, lib/unicode"]
    tensor["lib/tensor (M1: +cdist, +pdist, +randChoice)"]
    math["lib/math (M1: unboxed SparseLinAlg + matMulDense, Optimize.lbfgsB/owlqn/Tensor)"]
    ml["lib/ml (22 modules, Pure SML, RuneOnly, Area: Machine learning and AI)"]

    json["lib/json"]
    xml["lib/xml"]
    tensor_io["lib/tensor/io (Safetensors/Npz)"]
    ml_io["lib/ml/io (4 modules: MlPersist, MlXgboostJson, MlLibsvm, MlPmml)"]

    relation["lib/relation (Rel, RelCol)"]
    ml_rel["lib/ml/relation (1 module: MlRel)"]

    viz_plot["lib/color, lib/geom2d, lib/font, lib/image, lib/draw, lib/viz, lib/plot"]
    ml_plot["lib/ml/plot (2 modules: MlPlotTheme, MlPlot)"]

    future_nn["Future: lib/autograd, lib/nn, lib/stats, lib/nlp, lib/cv"]

    basis --> core --> tensor --> math
    tensor & math & core --> ml
    ml & json & xml & tensor_io --> ml_io
    ml & relation --> ml_rel
    ml & viz_plot --> ml_plot
    ml -.-> future_nn
```

---

## Mathematical, Numerical & Algorithmic Specifications

### 1. Lower-Layer Refactors (`M1`: `lib/tensor` & `lib/math`)

- **BLAS-`gemm` Gram-Trick Pairwise Distances (`Tensor.cdist`, `Tensor.pdist`):**
  For $X \in \mathbb{R}^{m \times d}$ and $Y \in \mathbb{R}^{n \times d}$, squared Euclidean distance is computed as:
  $$D^2(X, Y) = \|X\|_2^2 \mathbf{1}_n^T + \mathbf{1}_m (\|Y\|_2^2)^T - 2 X Y^T$$
  using `Blas.gemm` with negative rounding residuals clamped at `0.0` (`Real.max (0.0, v)`), and an exact direct row-difference fallback when $\|x_i\|_2^2 \gg \|x_i - y_j\|_2^2$ (relative cancellation guard: if $d^2 < 10^{-8} (\|x_i\|^2 + \|y_j\|^2)$, recompute $\sum_k (x_{ik} - y_{jk})^2$ directly so identical/near-identical points never suffer catastrophic cancellation!). Cosine distance normalizes rows by overflow-safe L2 norm (`Blas.nrm2`) and computes $1 - \hat{X}\hat{Y}^T$ via `Blas.gemm`. Manhattan, Chebyshev, and Minkowski $p$ run contiguous `RealVector` flat loops.
- **Unboxed `SparseLinAlg.csr_mat` & `matMulDense` (`lib/math`):**
  Migrate internal `values` of `csr_mat` from boxed `real vector` to unboxed `RealVector.vector`, preserving existing `SPARSE_LIN_ALG` functions while adding `matMulDense : csr_mat * Tensor.f64 -> Tensor.f64` ($A X$), `matMulDenseT : csr_mat * Tensor.f64 -> Tensor.f64` ($A^T X$), `sliceRows : csr_mat * int vector -> csr_mat`, `scaleRows`/`scaleCols`, `colNormsSq`, and `toTensor`/`fromTensor`.
- **Box-Constrained `Optimize.lbfgsB` & L1 `Optimize.owlqn` (`lib/math`):**
  - **`lbfgsB` (Byrd–Lu–Nocedal–Zhu 1995):** Generalized Cauchy point along the piecewise-linear projected steepest-descent path $x(t) = P_{[l, u]}(x - t g)$, compact limited-memory BFGS subspace minimization on free variables, and projected backtracking / Moré–Thuente strong Wolfe line search satisfying $l_i \le x_i \le u_i$ at every iterate.
  - **`owlqn` (Andrew & Gao 2007):** Orthant-Wise Limited-memory Quasi-Newton for minimizing $f(x) + \sum_i c_i |x_i|$ with pseudo-gradient:
    $$\diamond_i f(x) = \begin{cases} g_i + c_i & x_i > 0 \text{ or } (x_i = 0 \land g_i + c_i < 0) \\ g_i - c_i & x_i < 0 \text{ or } (x_i = 0 \land g_i - c_i > 0) \\ 0 & \text{otherwise} \end{cases}$$
    projecting the two-loop L-BFGS direction and line-search trial iterates onto the active orthant.

### 2. Linear Models, Coordinate Descent & Exact Regularization Paths (`MlLinear`)

- **Ridge Regression (`Ridge` & `RidgeCV`):**
  - Dense with $n \ge p$: solves $(X^T X + \alpha I) w = X^T y$ via `Lapack.choleskySolve` (or thin `Lapack.svd` when ill-conditioned or when `RidgeCV` evaluates $K$ candidate $\alpha$ values simultaneously using Golub–Heath–Wahba exact Leave-One-Out GCV formula $e_i^{\text{LOO}} = \frac{y_i - \hat{y}_i}{1 - H_{ii}}$ in $O(np)$!).
  - Dense with $p > n$: solves dual $(X X^T + \alpha I) \beta = y$, $w = X^T \beta$ in $O(n^3)$.
  - Sparse CSR: conjugate gradient over linear operator $v \mapsto X^T(Xv) + \alpha v$ without forming dense $X^T X$.
- **Lasso & ElasticNet (`Lasso`, `ElasticNet`, `lassoPath`, `enetPath`):**
  Minimizes $\frac{1}{2n}\|y - Xw\|_2^2 + \alpha \rho \|w\|_1 + \frac{1}{2}\alpha(1-\rho)\|w\|_2^2$ via **cyclic/random coordinate descent** with precomputed column norms $c_j = \sum_i X_{ij}^2$, soft-thresholding $S(z, \gamma) = \operatorname{sign}(z)\max(|z| - \gamma, 0)$, active-set working sets (iterating over nonzero coordinates until convergence, then verifying the **exact KKT dual gap / subdifferential optimality condition** $\max_j |-\frac{1}{n}X_j^T r + \alpha(1-\rho)w_j| \le \alpha\rho + \text{tol}$ on inactive coordinates!).
- **Multinomial & Binary Logistic Regression (`LogisticRegression`):**
  - Binary: numerically stable `softplus` log-loss $\sum_i w_i \left[\ln(1 + e^{z_i}) - y_i z_i\right]$ (with overflow-safe $\ln(1 + e^z) = \max(z, 0) + \ln(1 + e^{-|z|})$), L2 penalty solved by `Optimize.lbfgsTensor`, L1/ElasticNet solved by `Optimize.owlqnTensor` (dense & sparse CSR).
  - Multinomial ($K$ classes): numerically stable `Tensor.logSoftmax` cross-entropy with exact analytic Jacobian, supporting L2 (`lbfgsTensor`) and L1/ElasticNet (`owlqnTensor`).
- **LDA with Ledoit–Wolf Shrinkage (`Lda`):**
  Implements closed-form analytical Ledoit–Wolf (2004) optimal shrinkage intensity $\hat{\delta}^* \in [0, 1]$ toward $\mu I$, solving the generalized eigenproblem via `Lapack.svd` / `Lapack.eigh`.

### 3. CART Trees & Breiman Minimal Cost-Complexity Pruning (`MlTree`)

- **Flat Struct-of-Arrays Tree Layout:** Every tree stores dense parallel vectors (`feature : int vector`, `threshold : RealVector.vector`, `leftChild : int vector`, `rightChild : int vector`, `impurity : RealVector.vector`, `nNodeSamples : int vector`, `weightedSamples : RealVector.vector`, `value : Tensor.f64`) with leaf sentinel `leftChild[u] = ~1`.
- **Splitting:** Pre-sorts feature indices once (or per node when `maxFeatures < p`) for $O(n \log n)$ candidate scanning; enforces exact `minSamplesLeaf`, `minWeightFractionLeaf`, `minImpurityDecrease`, and tie-breaking by deterministic `Random.gen` feature permutation.
- **Breiman Minimal Cost-Complexity Pruning (`ccpAlpha`):** Computes effective complexity $\alpha_{\text{eff}}(t) = \frac{R(t) - R(T_t)}{|T_t| - 1}$ for every internal node $t$, iteratively collapses weakest links in ascending $\alpha_{\text{eff}}$ order to produce the exact pruning path `{ccpAlphas, impurities}`, and prunes all subtrees with $\alpha_{\text{eff}} < \text{ccpAlpha}$.

### 4. XGBoost / LightGBM-Grade Histogram GBDT (`MlGbdt`)

- **Second-Order Newton Boosting Objective:**
  At boosting round $t$ with current raw predictions $\hat{y}^{(t-1)}$, compute first- and second-order derivatives $g_i = \partial_{\hat{y}} \ell(y_i, \hat{y}_i)$ and $h_i = \partial^2_{\hat{y}} \ell(y_i, \hat{y}_i)$ (weighted by `sampleWeight`). For any leaf with sums $G = \sum_{i \in I} g_i$ and $H = \sum_{i \in I} h_i$:
  $$w^*(I) = -\frac{\operatorname{soft}(G, \alpha)}{H + \lambda}, \qquad \mathcal{L}^*(I) = -\frac{1}{2}\frac{\operatorname{soft}(G, \alpha)^2}{H + \lambda}$$
  $$\operatorname{Gain}(I_L, I_R) = \frac{1}{2}\left[\frac{\operatorname{soft}(G_L,\alpha)^2}{H_L+\lambda} + \frac{\operatorname{soft}(G_R,\alpha)^2}{H_R+\lambda} - \frac{\operatorname{soft}(G,\alpha)^2}{H+\lambda}\right] - \gamma$$
  Split is admissible iff $H_L \ge \text{minChildWeight}$, $H_R \ge \text{minChildWeight}$, $|I_L|, |I_R| \ge \text{minSamplesLeaf}$, and $\operatorname{Gain} > 0$.
- **256-Bin Quantile Sketch + Histogram Subtraction:**
  Before round 1, bin each numeric feature into at most $B \le 255$ quantile bins stored in a packed `Word8Array` (bin `255` reserved exclusively for `NaN`). At each split, build the $(G_b, H_b, C_b)$ histogram for the **smaller** child and compute the larger child's histogram in $O(B)$ by subtracting from the parent histogram — cutting histogram construction cost in half!
- **Native `NaN` Split Directions:** For every candidate threshold $b$, accumulate $(G_{\text{nan}}, H_{\text{nan}})$ from bin `255` and evaluate both `NaN -> Left` and `NaN -> Right`, recording the higher-gain `defaultLeft : bool` on the node.
- **Native Optimal Categorical Splits (Fisher 1958 / LightGBM):** For categorical features with $K$ observed categories at a node, sort categories by regularized gradient ratio $\frac{G_c}{H_c + \lambda_{\text{cat}}}$ (guaranteed optimal for 1D convex/squared objectives by Fisher's theorem) and scan the $K - 1$ prefix partitions in $O(K \log K)$, storing the left-subset category bitmask/vector on the split node.
- **Monotonic Constraints:** Each node tracks an admissible leaf-value interval $[v_{\min}, v_{\max}]$. When splitting on a feature with constraint $m_j = +1$ (increasing), enforce $w_L^* \le w_R^*$ (clamping or rejecting violating splits) and propagate child intervals $[v_{\min}, \frac{w_L^* + w_R^*}{2}]$ and $[\frac{w_L^* + w_R^*}{2}, v_{\max}]$ (symmetrically for $m_j = -1$), guaranteeing global monotonicity of the entire ensemble!
- **Growth Policies:** Supports both `DepthWise` (level-by-level up to `maxDepth`, XGBoost default) and `LeafWise {maxLeaves}` (max-heap best-first split gain priority queue, LightGBM default).

### 5. LIBSVM-Grade SMO & LIBLINEAR Dual Coordinate Descent (`MlSvm`)

- **SMO with Fan–Chen–Lin (2005) Second-Order Working-Set Selection:**
  For C-SVC dual $\min_{\alpha} \frac{1}{2}\alpha^T Q \alpha - \mathbf{1}^T \alpha$ subject to $0 \le \alpha_i \le C_i$ and $y^T \alpha = 0$ ($Q_{ij} = y_i y_j K(x_i, x_j)$):
  1. Select $i \in I_{\text{up}}(\alpha)$ maximizing $-y_i \nabla_i f(\alpha)$.
  2. Select $j \in I_{\text{low}}(\alpha)$ with $-y_j \nabla_j f(\alpha) < -y_i \nabla_i f(\alpha)$ maximizing the exact 2nd-order quadratic objective decrease $\frac{b_{ij}^2}{a_{ij}}$ where $b_{ij} = -y_i \nabla_i f + y_j \nabla_j f$ and $a_{ij} = \max(K_{ii} + K_{jj} - 2K_{ij}, \tau)$ ($\tau = 10^{-12}$).
  3. Clip analytically to the box $[L, H]$, update $\nabla f$ incrementally using an LRU kernel-row cache (`cacheSizeMb`), and apply periodic shrinking of bound variables with full KKT verification before termination.
  4. Expose `kktViolation : model -> real` measuring exact $\max_{i \in I_{\text{up}}} (-y_i \nabla_i f) - \min_{j \in I_{\text{low}}} (-y_j \nabla_j f)$ so every test and oracle can certify convergence to `<= tol`!
  5. Analogous exact SMO formulations handle `NuSvc`, `Svr` ($2n$-variable dual), `NuSvr`, and `OneClassSvm` (Schölkopf et al. 2001).
- **LIBLINEAR Dual Coordinate Descent (`LinearSvc`, `LinearSvr`):**
  Hsieh et al. (2008) dual CD maintaining explicit primal weight vector $w = \sum_i y_i \alpha_i x_i$ in $O(\text{nnz})$ per pass over either dense `Tensor.f64` or `SparseLinAlg.csr_mat` with shrinking.

### 6. Gaussian Processes & Bayesian Optimization (`MlGp`, `MlHpo`)

- **GPR Marginal Log-Likelihood & Exact Gradient:**
  Given $K_\theta = k_\theta(X, X) + (\sigma_n^2 + \text{jitter}) I$ and Cholesky factor $L$ ($K_\theta = L L^T$ via `Lapack.cholesky`), $\alpha = L^{-T} L^{-1} y$:
  $$\ln p(y \mid X, \theta) = -\frac{1}{2} y^T \alpha - \sum_{i=1}^n \ln L_{ii} - \frac{n}{2} \ln(2\pi)$$
  $$\frac{\partial \ln p(y \mid X, \theta)}{\partial \theta_k} = \frac{1}{2} \operatorname{tr}\!\left((\alpha \alpha^T - K_\theta^{-1}) \frac{\partial K_\theta}{\partial \theta_k}\right)$$
  Multi-restart `Optimize.lbfgsBTensor` maximizes $\ln p(y \mid X, \theta)$ over log-hyperparameter box bounds.
- **GPC Laplace Approximation:** Newton-Raphson mode finding for $\hat{f} = \arg\max_f \ln p(y \mid f) - \frac{1}{2} f^T K^{-1} f$ using stabilized $B = I + W^{1/2} K W^{1/2}$ Cholesky factorization (Rasmussen & Williams Algorithm 3.1/3.2).
- **`BayesSearchCV`:** Fits a Matérn-5/2 ARD `GaussianProcessRegressor` over normalized hyperparameter vectors (continuous/log-continuous/integer/one-hot categorical) and maximizes Expected Improvement (`EI`), Upper Confidence Bound (`UCB`), or Probability of Improvement (`PI`) via Sobol/random candidates + `Optimize.lbfgsBTensor` refinement!

### 7. Clustering, Manifolds, Calibration, Conformal Prediction & Exact TreeSHAP

- **Elkan K-Means (`MlCluster.KMeans`):** Maintains per-point upper bound $u(x) \ge d(x, c(x))$, per-(point, cluster) lower bounds $l(x, c)$, and inter-centroid half-distances $s(c) = \frac{1}{2}\min_{c' \ne c} d(c, c')$, skipping redundant distance evaluations via the triangle inequality while yielding **bit-identical assignments** to Lloyd's algorithm!
- **HDBSCAN (`MlCluster.Hdbscan`):** Computes $k$-th core distances via `KdTree`/`BallTree`, builds the Minimum Spanning Tree of the mutual-reachability graph $d_{\text{mreach}}(a, b) = \max(\text{core}_k(a), \text{core}_k(b), d(a, b))$ via Prim's algorithm, constructs the single-linkage hierarchy, condenses out clusters smaller than `minClusterSize`, and selects optimal flat clusters via Excess-of-Mass dynamic programming bottom-up over the condensed tree (plus GLOSH outlier scores).
- **Agglomerative NN-Chain (`MlCluster.AgglomerativeClustering`):** Uses Benzécri's $O(n^2)$ Nearest-Neighbor Chain algorithm for reducible Lance–Williams linkages (`Single`, `Complete`, `Average`, `Ward`), producing the exact SciPy-compatible $(n-1) \times 4$ `linkage` matrix.
- **Barnes–Hut t-SNE (`MlDimReduce.Tsne`):** Finds exact per-point Gaussian precisions $\beta_i$ via binary search matching target Shannon entropy $\log_2(\text{perplexity})$ on $3 \cdot \text{perplexity}$ nearest neighbors (`KdTree`/`BallTree`), symmetrizes $P_{ij} = \frac{P_{j|i} + P_{i|j}}{2n}$, and computes repulsive forces in $O(N \log N)$ via a 2D quadtree / 3D octree with Barnes–Hut opening angle $\theta = 0.5$ (plus exact $O(N^2)$ mode for small $N$ or $d > 3$).
- **UMAP (`MlDimReduce.Umap`):** Smooth kNN distance normalization $\rho_i$ + binary search for $\sigma_i$ matching $\log_2 k$, fuzzy set union $W = P + P^T - P \odot P^T$, spectral initialization via `SparseLinAlg.symEigenSmallest` on normalized graph Laplacian, curve-fitted $(a, b)$ from `minDist`/`spread` (`Optimize.levenbergMarquardt`), and epoch-scheduled negative-sampling SGD layout.
- **Exact $O(n)$ PAVA Isotonic Regression (`MlCalibrate.IsotonicRegression`):** Pool-Adjacent-Violators stack algorithm solving $\min_{z_1 \le \dots \le z_n} \sum_i w_i (z_i - y_i)^2$ exactly in one linear scan after sorting, with piecewise-linear interpolation on new inputs.
- **Distribution-Free Split & CQR Conformal Prediction (`MlCalibrate`):**
  For calibration scores $s_1, \dots, s_m$ and miscoverage level $\alpha \in (0, 1)$, computes finite-sample corrected quantile $\hat{q} = \text{Quantile}\!\left(\{s_i\}, \frac{\lceil (m + 1)(1 - \alpha) \rceil}{m}\right)$, guaranteeing exact marginal coverage $\mathbb{P}(Y_{\text{test}} \in C(X_{\text{test}})) \ge 1 - \alpha$ under exchangeability (supporting LAC, APS, and RAPS classification sets, symmetric regression intervals, and Conformalized Quantile Regression over upper/lower quantile regressors).
- **Exact Polynomial-Time `TreeShap` (`MlExplain.treeShap`):**
  Implements Lundberg et al. (2020) Algorithm 2 (`EXTEND` / `UNWIND` tracked path subsets over $m$-element polynomial weight arrays of depth $D$) in $O(T L D^2)$ per sample — computing **exact** game-theoretic Shapley values for every `DecisionTree`, `RandomForest`, `ExtraTrees`, and `HistGbdt` model (including native `NaN` & categorical routing!) satisfying the exact local accuracy conservation law:
  $$\phi_0 + \sum_{j=0}^{p-1} \phi_j(x) = f(x) \qquad \text{to floating-point machine precision } (\sim 10^{-12})$$
  plus exact pairwise interaction values $\Phi_{ij}(x)$ (`treeShapInteractions`) and interventional background `TreeShap`!

---

## Verbatim SML '97 Signatures & Build Layout

All source files are 7-bit ASCII Standard ML '97, demand-loaded, sealed against their signatures, with every member documented in full per `docs/doc-comments.md`.

### `M1` Additions to `lib/tensor` (`tensor_sig.sml`) and `lib/math` (`sparse_linalg_sig.sml`, `optimize_sig.sml`)

```sml
(* Additions to signature TENSOR (`lib/tensor/tensor_sig.sml`): *)
datatype dist_metric =
    DistEuclidean
  | DistSqEuclidean
  | DistManhattan
  | DistChebyshev
  | DistCosine
  | DistMinkowski of real

(* `cdist metric (x, y)` computes the `[m, n]` pairwise distance matrix between rows
   of `x : [m, d]` and `y : [n, d]`, using BLAS `gemm` Gram trick for Euclidean/Cosine. *)
val cdist : dist_metric -> f64 * f64 -> f64

(* `pdist metric x` computes the symmetric `[n, n]` pairwise distance matrix of `x : [n, d]`. *)
val pdist : dist_metric -> f64 -> f64

(* `randChoice {n, k, replace, weights} gen` draws `k` indices in `[0, n)` with or without
   replacement (uniform or probability-weighted) as 1-D `i64`. *)
val randChoice : {n : int, k : int, replace : bool, weights : f64 option}
                 -> Random.gen -> i64 * Random.gen
```

```sml
(* Additions to signature SPARSE_LIN_ALG (`lib/math/sparse_linalg_sig.sml`): *)
val rowPtr : csr_mat -> int vector
val colIdx : csr_mat -> int vector
val valuesReal : csr_mat -> RealVector.vector
val rowEntries : csr_mat * int -> (int * real) list
val sliceRows : csr_mat * int vector -> csr_mat
val scaleRows : csr_mat * Tensor.f64 -> csr_mat
val scaleCols : csr_mat * Tensor.f64 -> csr_mat
val colNormsSq : csr_mat -> Tensor.f64
val matMulDense : csr_mat * Tensor.f64 -> Tensor.f64      (* A * X *)
val matMulDenseT : csr_mat * Tensor.f64 -> Tensor.f64     (* A^T * X *)
val toTensor : csr_mat -> Tensor.f64
val fromTensor : {tol : real} -> Tensor.f64 -> csr_mat
```

```sml
(* Additions to signature OPTIMIZE (`lib/math/optimize_sig.sml`): *)
type tensor_opt_result = {
  params : Tensor.f64,
  objective : real,
  iterations : int,
  converged : bool
}

(* Box-constrained L-BFGS-B (`lo[i] <= x[i] <= hi[i]`, NONE = unbounded). *)
val lbfgsB : {
  objective : real vector -> real,
  grad : real vector -> real vector,
  initial : real vector,
  lower : real option vector,
  upper : real option vector,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> opt_result

(* Orthant-Wise L-BFGS (OWL-QN) minimizing `objective(x) + sum_i l1[i] * |x_i|`. *)
val owlqn : {
  objective : real vector -> real,
  grad : real vector -> real vector,
  initial : real vector,
  l1Weights : real vector,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> opt_result

(* Unboxed `Tensor.f64` variants eliminating per-iteration boxing copies. *)
val lbfgsTensor : {
  objective : Tensor.f64 -> real,
  grad : Tensor.f64 -> Tensor.f64,
  initial : Tensor.f64,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> tensor_opt_result

val lbfgsBTensor : {
  objective : Tensor.f64 -> real,
  grad : Tensor.f64 -> Tensor.f64,
  initial : Tensor.f64,
  lower : Tensor.f64 option,
  upper : Tensor.f64 option,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> tensor_opt_result

val owlqnTensor : {
  objective : Tensor.f64 -> real,
  grad : Tensor.f64 -> Tensor.f64,
  initial : Tensor.f64,
  l1Weights : Tensor.f64,
  historySize : int,
  gradTol : real,
  stepTol : real,
  maxIter : int
} -> tensor_opt_result

val conjugateGradientTensor : {
  objective : Tensor.f64 -> real,
  grad : Tensor.f64 -> Tensor.f64,
  initial : Tensor.f64,
  gradTol : real,
  maxIter : int
} -> tensor_opt_result
```

---

### `lib/ml/library.build` (`22` Sealed `RuneOnly` Demand-Loaded Modules, Strictly Topological Load Order)

```sml
(* Pure Standard ML '97 classical machine learning, gradient-boosted trees,
   SVMs, Gaussian processes, clustering, anomaly detection, manifold learning,
   pipelines, HPO, calibration, conformal prediction, and exact TreeSHAP
   explainability (docs/plans/lib/ml.md). *)
requires collections random unicode pretty io tensor math end
exports (signature ML_ERROR, structure MlError,
         signature ML_MATRIX, structure MlMatrix,
         signature ML_DATASET, structure MlDataset,
         signature ML_METRICS, structure MlMetrics,
         signature ML_PIPE, structure MlPipe,
         signature ML_NEIGHBORS, structure MlNeighbors,
         signature ML_LINEAR, structure MlLinear,
         signature ML_PREPROC, structure MlPreproc,
         signature ML_FEATURE, structure MlFeature,
         signature ML_TREE, structure MlTree,
         signature ML_GBDT, structure MlGbdt,
         signature ML_SVM, structure MlSvm,
         signature ML_GP, structure MlGp,
         signature ML_CLUSTER, structure MlCluster,
         signature ML_ANOMALY, structure MlAnomaly,
         signature ML_DIM_REDUCE, structure MlDimReduce,
         signature ML_SELECT, structure MlSelect,
         signature ML_HPO, structure MlHpo,
         signature ML_CALIBRATE, structure MlCalibrate,
         signature ML_EXPLAIN, structure MlExplain,
         signature ML_PRETTY, structure MlPretty,
         signature ML_REPL, structure MlRepl)
annotate "demand" in
  ml_error_sig.sml
  ml_error.sml
  ml_matrix_sig.sml
  ml_matrix.sml
  ml_dataset_sig.sml
  ml_dataset.sml
  ml_metrics_sig.sml
  ml_metrics.sml
  ml_split.sml
  ml_pipe_sig.sml
  ml_pipe.sml
  ml_neighbors_sig.sml
  ml_neighbors.sml
  ml_linear_sig.sml
  ml_linear.sml
  ml_preproc_sig.sml
  ml_preproc.sml
  ml_feature_sig.sml
  ml_feature.sml
  ml_tree_sig.sml
  ml_tree.sml
  ml_gbdt_sig.sml
  ml_gbdt.sml
  ml_svm_sig.sml
  ml_svm.sml
  ml_gp_sig.sml
  ml_gp.sml
  ml_cluster_sig.sml
  ml_cluster.sml
  ml_anomaly_sig.sml
  ml_anomaly.sml
  ml_dim_reduce_sig.sml
  ml_dim_reduce.sml
  ml_select_sig.sml
  ml_select.sml
  ml_hpo_sig.sml
  ml_hpo.sml
  ml_calibrate_sig.sml
  ml_calibrate.sml
  ml_explain_sig.sml
  ml_explain.sml
  ml_pretty_sig.sml
  ml_pretty.sml
  ml_repl_sig.sml
  ml_repl.sml
end
```

#### Core Signature Blueprints (`lib/ml`)

```sml
(* 1. `ML_ERROR` (`lib/ml/ml_error_sig.sml`) -- Area: Machine learning and AI *)
signature ML_ERROR =
sig
  datatype error_code =
      InvalidConfig
    | InvalidInput
    | ShapeMismatch
    | NonFiniteInput
    | EmptyData
    | NotFitted
    | InvalidLabel
    | ConvergenceFailure
    | SingularCovariance
    | LimitExceeded
    | InvalidFormat
    | UnsupportedOperation

  type info = {code : error_code, message : string}
  exception MlError of info

  type limits = {
    maxSamples : int,
    maxFeatures : int,
    maxClasses : int,
    maxTrees : int,
    maxTreeDepth : int,
    maxNodes : int,
    maxSupportVectors : int,
    maxBins : int,
    maxClusters : int,
    maxComponents : int,
    maxIter : int,
    maxBytes : IntInf.int,
    maxJsonDepth : int,
    maxPmmlDepth : int
  }

  val defaultLimits : limits
  val codeToString : error_code -> string
  val format : info -> string
  val fail : error_code * string -> 'a
end
```

```sml
(* 2. `ML_MATRIX` (`lib/ml/ml_matrix_sig.sml`) -- Area: Machine learning and AI *)
signature ML_MATRIX =
sig
  datatype design =
      Dense of Tensor.f64
    | Sparse of SparseLinAlg.csr_mat

  val nSamples : design -> int
  val nFeatures : design -> int
  val toDense : design -> Tensor.f64
  val validateDense2d : {allowNaN : bool} -> Tensor.f64 -> int * int
  val validateSparse : SparseLinAlg.csr_mat -> int * int
  val validateLabels : int * Tensor.i64 -> {classes : Tensor.i64, counts : Tensor.i64}
  val validateTarget1d : int * Tensor.f64 -> unit
  val validateTarget2d : int * Tensor.f64 -> int
  val validateWeights : int * Tensor.f64 option -> Tensor.f64
  val takeRows : Tensor.f64 * Tensor.i64 -> Tensor.f64
  val takeRowsDesign : design * Tensor.i64 -> design
  val takeLabels : Tensor.i64 * Tensor.i64 -> Tensor.i64
  val takeTargets : Tensor.f64 * Tensor.i64 -> Tensor.f64
end
```

```sml
(* 3. `ML_DATASET` (`lib/ml/ml_dataset_sig.sml`) -- Area: Machine learning and AI *)
signature ML_DATASET =
sig
  type class_dataset = {
    x : Tensor.f64,
    y : Tensor.i64,
    featureNames : string vector,
    targetNames : string vector
  }

  type reg_dataset = {
    x : Tensor.f64,
    y : Tensor.f64,
    featureNames : string vector
  }

  val loadIris : unit -> class_dataset
  val loadWine : unit -> class_dataset
  val makeBlobs : {nSamples : int, nFeatures : int, centers : int, clusterStd : real, seed : Word64.word}
                  -> {x : Tensor.f64, y : Tensor.i64, centers : Tensor.f64}
  val makeMoons : {nSamples : int, noise : real, shuffle : bool, seed : Word64.word}
                  -> {x : Tensor.f64, y : Tensor.i64}
  val makeCircles : {nSamples : int, noise : real, factor : real, shuffle : bool, seed : Word64.word}
                    -> {x : Tensor.f64, y : Tensor.i64}
  val makeClassification : {
    nSamples : int, nFeatures : int, nInformative : int, nRedundant : int,
    nClasses : int, classSep : real, flipY : real, seed : Word64.word
  } -> {x : Tensor.f64, y : Tensor.i64}
  val makeRegression : {
    nSamples : int, nFeatures : int, nInformative : int, nTargets : int,
    bias : real, noise : real, seed : Word64.word
  } -> {x : Tensor.f64, y : Tensor.f64, coef : Tensor.f64}
  val makeFriedman1 : {nSamples : int, nFeatures : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, y : Tensor.f64}
  val makeFriedman2 : {nSamples : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, y : Tensor.f64}
  val makeFriedman3 : {nSamples : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, y : Tensor.f64}
  val makeSwissRoll : {nSamples : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, t : Tensor.f64}
  val makeSCurve : {nSamples : int, noise : real, seed : Word64.word} -> {x : Tensor.f64, t : Tensor.f64}
  val makeSparseUncorrelated : {nSamples : int, nFeatures : int, seed : Word64.word} -> {x : Tensor.f64, y : Tensor.f64}
  val makeLowRankMatrix : {nSamples : int, nFeatures : int, effectiveRank : int, tailStrength : real, seed : Word64.word} -> Tensor.f64
end
```

```sml
(* 4. `ML_METRICS` (`lib/ml/ml_metrics_sig.sml`) -- Area: Machine learning and AI *)
signature ML_METRICS =
sig
  datatype average = AvgBinary | AvgMicro | AvgMacro | AvgWeighted
  datatype multi_class_roc = RocOvr | RocOvo

  type class_report_row = {
    label : Int64.int,
    precision : real,
    recall : real,
    f1 : real,
    support : int
  }

  type class_report = {
    rows : class_report_row vector,
    accuracy : real,
    macroAvg : {precision : real, recall : real, f1 : real},
    weightedAvg : {precision : real, recall : real, f1 : real},
    totalSupport : int
  }

  (* Classification *)
  val accuracy : {yTrue : Tensor.i64, yPred : Tensor.i64, sampleWeight : Tensor.f64 option} -> real
  val balancedAccuracy : {yTrue : Tensor.i64, yPred : Tensor.i64, sampleWeight : Tensor.f64 option} -> real
  val confusionMatrix : {yTrue : Tensor.i64, yPred : Tensor.i64, labels : Tensor.i64 option} -> {labels : Tensor.i64, matrix : Tensor.i64}
  val precision : {average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real
  val recall : {average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real
  val f1 : {average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real
  val fbeta : {beta : real, average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real
  val classificationReport : {yTrue : Tensor.i64, yPred : Tensor.i64} -> class_report
  val rocCurve : {yTrue : Tensor.i64, yScore : Tensor.f64} -> {fpr : Tensor.f64, tpr : Tensor.f64, thresholds : Tensor.f64}
  val rocAuc : {yTrue : Tensor.i64, yScore : Tensor.f64} -> real
  val rocAucMulticlass : {multiClass : multi_class_roc, average : average, yTrue : Tensor.i64, yProba : Tensor.f64} -> real
  val prCurve : {yTrue : Tensor.i64, yScore : Tensor.f64} -> {precision : Tensor.f64, recall : Tensor.f64, thresholds : Tensor.f64}
  val averagePrecision : {yTrue : Tensor.i64, yScore : Tensor.f64} -> real
  val logLoss : {eps : real, yTrue : Tensor.i64, yProba : Tensor.f64} -> real
  val brierScore : {yTrue : Tensor.i64, yProb : Tensor.f64} -> real
  val matthewsCorrcoef : {yTrue : Tensor.i64, yPred : Tensor.i64} -> real
  val cohenKappa : {yTrue : Tensor.i64, yPred : Tensor.i64} -> real
  val topKAccuracy : {k : int, yTrue : Tensor.i64, yScore : Tensor.f64} -> real
  val hammingLoss : {yTrue : Tensor.i64, yPred : Tensor.i64} -> real
  val jaccardScore : {average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real

  (* Regression *)
  val mse : {yTrue : Tensor.f64, yPred : Tensor.f64, sampleWeight : Tensor.f64 option} -> real
  val rmse : {yTrue : Tensor.f64, yPred : Tensor.f64, sampleWeight : Tensor.f64 option} -> real
  val mae : {yTrue : Tensor.f64, yPred : Tensor.f64, sampleWeight : Tensor.f64 option} -> real
  val mape : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real
  val medianAbsoluteError : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real
  val maxError : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real
  val r2 : {yTrue : Tensor.f64, yPred : Tensor.f64, sampleWeight : Tensor.f64 option} -> real
  val explainedVariance : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real
  val meanPinballLoss : {alpha : real, yTrue : Tensor.f64, yPred : Tensor.f64} -> real
  val huberLoss : {delta : real, yTrue : Tensor.f64, yPred : Tensor.f64} -> real
  val meanPoissonDeviance : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real

  (* Clustering *)
  val silhouetteSamples : {metric : Tensor.dist_metric, x : Tensor.f64, labels : Tensor.i64} -> Tensor.f64
  val silhouetteScore : {metric : Tensor.dist_metric, x : Tensor.f64, labels : Tensor.i64} -> real
  val calinskiHarabasz : {x : Tensor.f64, labels : Tensor.i64} -> real
  val daviesBouldin : {x : Tensor.f64, labels : Tensor.i64} -> real
  val adjustedRandScore : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64} -> real
  val normalizedMutualInfo : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64} -> real
  val adjustedMutualInfo : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64} -> real
  val homogeneityCompletenessVMeasure : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64}
                                        -> {homogeneity : real, completeness : real, vMeasure : real}
  val fowlkesMallows : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64} -> real

  (* Ranking & Calibration *)
  val ndcgScore : {k : int option, yTrue : Tensor.f64, yScore : Tensor.f64} -> real
  val averagePrecisionAtK : {k : int, yTrue : Tensor.i64, yScore : Tensor.f64} -> real
  val mrrScore : {yTrue : Tensor.i64, yScore : Tensor.f64} -> real
  val calibrationCurve : {nBins : int, strategy : string, yTrue : Tensor.i64, yProb : Tensor.f64}
                         -> {probTrue : Tensor.f64, probPred : Tensor.f64, counts : Tensor.i64}
  val expectedCalibrationError : {nBins : int, yTrue : Tensor.i64, yProb : Tensor.f64} -> real
  val maxCalibrationError : {nBins : int, yTrue : Tensor.i64, yProb : Tensor.f64} -> real
end
```

```sml
(* 5. `ML_PIPE` (`lib/ml/ml_pipe_sig.sml`) -- Open First-Class Estimator/Transformer Composition *)
signature ML_PIPE =
sig
  (* First-class open estimator/transformer specs & fitted handles (D4). *)
  type fitted_transformer = {
    name : string,
    transform : Tensor.f64 -> Tensor.f64,
    inverseTransform : (Tensor.f64 -> Tensor.f64) option
  }

  type transformer_spec = {
    name : string,
    fit : Tensor.f64 * Tensor.i64 option * Tensor.f64 option -> fitted_transformer
  }

  type fitted_classifier = {
    name : string,
    classes : Tensor.i64,
    predict : Tensor.f64 -> Tensor.i64,
    predictProba : (Tensor.f64 -> Tensor.f64) option,
    decisionFunction : (Tensor.f64 -> Tensor.f64) option
  }

  type classifier_spec = {
    name : string,
    fit : Tensor.f64 * Tensor.i64 * Tensor.f64 option -> fitted_classifier
  }

  type fitted_regressor = {
    name : string,
    predict : Tensor.f64 -> Tensor.f64
  }

  type regressor_spec = {
    name : string,
    fit : Tensor.f64 * Tensor.f64 * Tensor.f64 option -> fitted_regressor
  }

  type fitted_clusterer = {
    name : string,
    labels : Tensor.i64,
    predict : (Tensor.f64 -> Tensor.i64) option
  }

  type clusterer_spec = {
    name : string,
    fit : Tensor.f64 -> fitted_clusterer
  }

  type fitted_anomaly = {
    name : string,
    decisionFunction : Tensor.f64 -> Tensor.f64,
    predict : Tensor.f64 -> Tensor.i64     (* +1 inlier, ~1 outlier *)
  }

  type anomaly_spec = {
    name : string,
    fit : Tensor.f64 -> fitted_anomaly
  }

  (* Pipelines, ColumnTransformer, FeatureUnion & TransformedTarget *)
  val pipelineClassifier : transformer_spec list * classifier_spec -> classifier_spec
  val pipelineRegressor : transformer_spec list * regressor_spec -> regressor_spec
  val pipelineTransformer : transformer_spec list -> transformer_spec
  val pipelineClusterer : transformer_spec list * clusterer_spec -> clusterer_spec
  val featureUnion : transformer_spec list -> transformer_spec
  val columnTransformer : {
    transformers : (string * int list * transformer_spec) list,
    remainder : string     (* "drop" | "passthrough" *)
  } -> transformer_spec
  val transformedTargetRegressor : {
    regressor : regressor_spec,
    func : Tensor.f64 -> Tensor.f64,
    inverseFunc : Tensor.f64 -> Tensor.f64
  } -> regressor_spec

  (* Multi-Class, Multi-Output & Ensemble Meta-Estimators *)
  datatype voting_mode = HardVote | SoftVote
  val oneVsRestClassifier : classifier_spec -> classifier_spec
  val oneVsOneClassifier : classifier_spec -> classifier_spec
  val outputCodeClassifier : {estimator : classifier_spec, codeSize : real, seed : Word64.word} -> classifier_spec
  val multiOutputRegressor : regressor_spec -> {fit : Tensor.f64 * Tensor.f64 -> {predict : Tensor.f64 -> Tensor.f64}}
  val multiOutputClassifier : classifier_spec -> {fit : Tensor.f64 * Tensor.i64 -> {predict : Tensor.f64 -> Tensor.i64}}
  val classifierChain : {estimator : classifier_spec, order : int list option, seed : Word64.word}
                        -> {fit : Tensor.f64 * Tensor.i64 -> {predict : Tensor.f64 -> Tensor.i64}}
  val votingClassifier : {estimators : classifier_spec list, voting : voting_mode, weights : real list option} -> classifier_spec
  val votingRegressor : {estimators : regressor_spec list, weights : real list option} -> regressor_spec
  val stackingClassifier : {estimators : classifier_spec list, finalEstimator : classifier_spec, cvFolds : int, passthrough : bool, seed : Word64.word} -> classifier_spec
  val stackingRegressor : {estimators : regressor_spec list, finalEstimator : regressor_spec, cvFolds : int, passthrough : bool, seed : Word64.word} -> regressor_spec
  val baggingClassifier : {estimator : classifier_spec, nEstimators : int, maxSamples : real, maxFeatures : real, bootstrap : bool, seed : Word64.word} -> classifier_spec
  val baggingRegressor : {estimator : regressor_spec, nEstimators : int, maxSamples : real, maxFeatures : real, bootstrap : bool, seed : Word64.word} -> regressor_spec
end
```

```sml
(* 6. Key Algorithm Module Blueprints (Representative Typed Direct APIs in `lib/ml`) *)

(* `ML_GBDT` (`lib/ml/ml_gbdt_sig.sml`) -- XGBoost / LightGBM-Grade Histogram GBDT *)
signature ML_GBDT =
sig
  datatype split_method = Hist of {maxBins : int} | Exact
  datatype growth_policy = DepthWise | LeafWise of {maxLeaves : int}
  datatype loss_fn =
      SquaredError | AbsoluteError | Huber of real | Quantile of real
    | Poisson | LogLoss | MultiSoftmax | LambdaRank

  type tree_node = {
    feature : int,              (* ~1 for leaf *)
    threshold : real,
    catLeft : int list option,  (* SOME subset for native categorical split *)
    defaultLeft : bool,         (* Native NaN routing direction *)
    leftChild : int,
    rightChild : int,
    gain : real,
    cover : real,               (* Sum of Hessians in node *)
    value : real                (* Leaf weight *)
  }

  type gbdt_tree = {nodes : tree_node vector}

  type config = {
    nEstimators : int,
    learningRate : real,
    maxDepth : int,
    growth : growth_policy,
    splitMethod : split_method,
    minChildWeight : real,
    minSamplesLeaf : int,
    regLambda : real,
    regAlpha : real,
    minSplitGain : real,
    subsample : real,
    colsampleByTree : real,
    colsampleByLevel : real,
    categoricalFeatures : int list,
    monotonicConstraints : int vector option,        (* ~1, 0, +1 per feature *)
    interactionConstraints : int list list option,
    earlyStoppingRounds : int option,
    valFraction : real,
    seed : Word64.word
  }

  type classifier_model
  type regressor_model
  type ranker_model

  val defaultConfig : config

  (* Classifier *)
  val fitClassifier : config -> Tensor.f64 * Tensor.i64 -> classifier_model
  val fitClassifierWeighted : config -> {x : Tensor.f64, y : Tensor.i64, sampleWeight : Tensor.f64 option, evalSet : (Tensor.f64 * Tensor.i64) option} -> classifier_model
  val predictClassifier : classifier_model -> Tensor.f64 -> Tensor.i64
  val predictProba : classifier_model -> Tensor.f64 -> Tensor.f64
  val predictRawClassifier : classifier_model -> Tensor.f64 -> Tensor.f64
  val stagedPredictProba : classifier_model -> Tensor.f64 -> Tensor.f64 list
  val classifierTrees : classifier_model -> {classes : Tensor.i64, baseScores : real vector, trees : gbdt_tree vector, nFeatures : int, learningRate : real}
  val classifierImportances : {kind : string} -> classifier_model -> Tensor.f64   (* "gain" | "split" | "cover" *)

  (* Regressor *)
  val fitRegressor : {config : config, loss : loss_fn} -> Tensor.f64 * Tensor.f64 -> regressor_model
  val fitRegressorWeighted : {config : config, loss : loss_fn} -> {x : Tensor.f64, y : Tensor.f64, sampleWeight : Tensor.f64 option, evalSet : (Tensor.f64 * Tensor.f64) option} -> regressor_model
  val predictRegressor : regressor_model -> Tensor.f64 -> Tensor.f64
  val stagedPredictRegressor : regressor_model -> Tensor.f64 -> Tensor.f64 list
  val regressorTrees : regressor_model -> {baseScore : real, trees : gbdt_tree vector, nFeatures : int, learningRate : real, loss : loss_fn}
  val regressorImportances : {kind : string} -> regressor_model -> Tensor.f64

  (* Ranker (LambdaMART) *)
  val fitRanker : config -> {x : Tensor.f64, y : Tensor.f64, groups : int vector} -> ranker_model
  val predictRanker : ranker_model -> Tensor.f64 -> Tensor.f64

  (* First-class `MlPipe` adapters *)
  val asClassifier : config -> MlPipe.classifier_spec
  val asRegressor : {config : config, loss : loss_fn} -> MlPipe.regressor_spec
end
```

```sml
(* `ML_SVM` (`lib/ml/ml_svm_sig.sml`) -- LIBSVM SMO & LIBLINEAR Dual CD *)
signature ML_SVM =
sig
  datatype kernel =
      LinearKernel
    | RbfKernel of real option     (* NONE => scale = 1 / (nFeatures * var(X)) *)
    | PolyKernel of {degree : int, gamma : real option, coef0 : real}
    | SigmoidKernel of {gamma : real option, coef0 : real}
    | PrecomputedKernel

  datatype linear_loss = L1Hinge | L2SquaredHinge
  datatype linear_penalty = PenaltyL2 | PenaltyL1

  type svc_config = {
    c : real, kernel : kernel, tol : real, maxIter : int,
    shrinking : bool, cacheSizeMb : real, probability : bool, seed : Word64.word
  }
  type svr_config = {
    c : real, epsilon : real, kernel : kernel, tol : real, maxIter : int,
    shrinking : bool, cacheSizeMb : real
  }
  type linear_config = {
    c : real, loss : linear_loss, penalty : linear_penalty,
    fitIntercept : bool, tol : real, maxIter : int, seed : Word64.word
  }

  type svc_model
  type nu_svc_model
  type svr_model
  type nu_svr_model
  type one_class_model
  type linear_svc_model
  type linear_svr_model

  val defaultSvcConfig : svc_config
  val defaultSvrConfig : svr_config
  val defaultLinearConfig : linear_config

  val fitSvc : svc_config -> Tensor.f64 * Tensor.i64 -> svc_model
  val predictSvc : svc_model -> Tensor.f64 -> Tensor.i64
  val decisionFunctionSvc : svc_model -> Tensor.f64 -> Tensor.f64
  val predictProbaSvc : svc_model -> Tensor.f64 -> Tensor.f64
  val svcSupportVectors : svc_model -> {supportIdx : Tensor.i64, supportVectors : Tensor.f64, dualCoef : Tensor.f64, intercept : Tensor.f64, classes : Tensor.i64}
  val svcKktViolation : svc_model -> real

  val fitNuSvc : {nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real} -> Tensor.f64 * Tensor.i64 -> nu_svc_model
  val predictNuSvc : nu_svc_model -> Tensor.f64 -> Tensor.i64
  val fitSvr : svr_config -> Tensor.f64 * Tensor.f64 -> svr_model
  val predictSvr : svr_model -> Tensor.f64 -> Tensor.f64
  val svrKktViolation : svr_model -> real
  val fitNuSvr : {c : real, nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real} -> Tensor.f64 * Tensor.f64 -> nu_svr_model
  val predictNuSvr : nu_svr_model -> Tensor.f64 -> Tensor.f64
  val fitOneClassSvm : {nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real} -> Tensor.f64 -> one_class_model
  val decisionFunctionOneClass : one_class_model -> Tensor.f64 -> Tensor.f64
  val predictOneClass : one_class_model -> Tensor.f64 -> Tensor.i64

  (* LIBLINEAR Dual CD -- Dense & Sparse CSR *)
  val fitLinearSvc : linear_config -> MlMatrix.design * Tensor.i64 -> linear_svc_model
  val predictLinearSvc : linear_svc_model -> MlMatrix.design -> Tensor.i64
  val decisionFunctionLinearSvc : linear_svc_model -> MlMatrix.design -> Tensor.f64
  val fitLinearSvr : {c : real, epsilon : real, fitIntercept : bool, tol : real, maxIter : int, seed : Word64.word} -> MlMatrix.design * Tensor.f64 -> linear_svr_model
  val predictLinearSvr : linear_svr_model -> MlMatrix.design -> Tensor.f64

  val asSvc : svc_config -> MlPipe.classifier_spec
  val asSvr : svr_config -> MlPipe.regressor_spec
  val asLinearSvc : linear_config -> MlPipe.classifier_spec
  val asOneClassSvm : {nu : real, kernel : kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real} -> MlPipe.anomaly_spec
end
```

```sml
(* `ML_EXPLAIN` (`lib/ml/ml_explain_sig.sml`) -- Permutation, PDP/ICE & Exact TreeSHAP/LinearSHAP/KernelSHAP *)
signature ML_EXPLAIN =
sig
  datatype shap_perturbation = TreePathDependent | Interventional of Tensor.f64

  type shap_explanation = {
    baseValues : Tensor.f64,     (* scalar or `[nClasses]` *)
    values : Tensor.f64          (* `[nSamples, nFeatures]` or `[nSamples, nFeatures, nClasses]` *)
  }

  val permutationImportance : {
    predictScore : Tensor.f64 -> real,
    x : Tensor.f64,
    nRepeats : int,
    seed : Word64.word
  } -> {importancesMean : Tensor.f64, importancesStd : Tensor.f64, importances : Tensor.f64}

  val partialDependence1d : {
    predictFn : Tensor.f64 -> Tensor.f64,
    x : Tensor.f64,
    feature : int,
    gridResolution : int,
    percentiles : real * real
  } -> {grid : Tensor.f64, average : Tensor.f64, individual : Tensor.f64}

  val partialDependence2d : {
    predictFn : Tensor.f64 -> Tensor.f64,
    x : Tensor.f64,
    features : int * int,
    gridResolution : int * int,
    percentiles : real * real
  } -> {gridX : Tensor.f64, gridY : Tensor.f64, average : Tensor.f64}

  (* Exact polynomial-time TreeSHAP (Lundberg et al. 2020) *)
  val treeShapGbdtRegressor : shap_perturbation -> MlGbdt.regressor_model -> Tensor.f64 -> shap_explanation
  val treeShapGbdtClassifier : shap_perturbation -> MlGbdt.classifier_model -> Tensor.f64 -> shap_explanation
  val treeShapForestRegressor : shap_perturbation -> MlTree.rf_regressor -> Tensor.f64 -> shap_explanation
  val treeShapForestClassifier : shap_perturbation -> MlTree.rf_classifier -> Tensor.f64 -> shap_explanation
  val treeShapTreeRegressor : shap_perturbation -> MlTree.dt_regressor -> Tensor.f64 -> shap_explanation
  val treeShapInteractionsGbdt : MlGbdt.regressor_model -> Tensor.f64 -> {baseValue : real, interactions : Tensor.f64}

  (* Exact analytical LinearSHAP & model-agnostic KernelSHAP *)
  val linearShap : {coef : Tensor.f64, intercept : real, background : Tensor.f64, correlated : bool} -> Tensor.f64 -> shap_explanation
  val kernelShap : {predictFn : Tensor.f64 -> Tensor.f64, background : Tensor.f64, nSamples : int, seed : Word64.word} -> Tensor.f64 -> shap_explanation
end
```

#### Summary of Remaining Sealed Signatures in `lib/ml` (Following the Same Dual-Layer Pattern)

- **`ML_NEIGHBORS`:** `datatype neighbor_algo = AutoAlgo | Brute | KdTree | BallTree`, `datatype distance_metric = MetricEuclidean | MetricSqEuclidean | MetricManhattan | MetricChebyshev | MetricMinkowski of real | MetricCosine | MetricMahalanobis of Tensor.f64 | MetricHaversine | MetricCustom of (Tensor.f64 * Tensor.f64 -> real)`, `datatype weight_mode = UniformWeights | DistanceWeights`, opaque `index`, `fitIndex`, `kneighbors`, `radiusNeighbors`, `kneighborsGraph`, typed `knn_classifier`/`knn_regressor`/`radius_classifier`/`radius_regressor`/`nearest_centroid` + `MlPipe` adapters.
- **`ML_LINEAR`:** Typed immutable models + `default*Config` + `fit`/`fitSparse`/`predict`/`predictProba`/`decisionFunction`/`coef`/`intercept`/`MlPipe` adapters for `LinearRegression`, `Ridge`, `RidgeCV`, `Lasso`, `ElasticNet`, `lassoPath`, `enetPath`, `Lars`, `LogisticRegression` (binary + multinomial, L2/L1/ElasticNet), `RidgeClassifier`, `HuberRegressor`, `QuantileRegressor`, `RansacRegressor`, `KernelRidge`, `SgdClassifier`/`SgdRegressor` (with `partialFit`), `Perceptron`, `PassiveAggressive`, `Lda` (with `transform`), `Qda`, `GaussianNb`, `MultinomialNb`, `BernoulliNb`, and `ComplementNb`.
- **`ML_PREPROC` & `ML_FEATURE`:** Typed immutable fitted transformers + `fit`/`transform`/`inverseTransform`/`MlPipe.asTransformer` for `StandardScaler`, `MinMaxScaler`, `RobustScaler`, `MaxAbsScaler`, `Normalizer` (dense+sparse), `QuantileTransformer`, `PowerTransformer` (`YeoJohnson`/`BoxCox`), `Binarizer`, `PolynomialFeatures`, `SplineTransformer`, `LabelEncoder`, `OneHotEncoder` (dense+sparse), `OrdinalEncoder`, `TargetEncoder`, `KBinsDiscretizer`, `SimpleImputer`, `KnnImputer`, `IterativeImputer`; plus `VarianceThreshold`, `fClassif`, `fRegression`, `chi2`, `mutualInfoClassif`, `mutualInfoRegression`, `SelectKBest`, `SelectPercentile`, `SelectFromModel`, `Rfe`, and `Rfecv`.
- **`ML_TREE`:** Flat struct-of-arrays `cart_tree` (`feature`, `threshold`, `leftChild`, `rightChild`, `impurity`, `nNodeSamples`, `weightedSamples`, `value`), `costComplexityPruningPath`, `dt_classifier`, `dt_regressor`, `rf_classifier`, `rf_regressor`, `et_classifier`, `et_regressor`, `adaboost_classifier`, `adaboost_regressor` + OOB score / MDI importance accessors + `MlPipe` adapters.
- **`ML_GP`:** Composable `datatype gp_kernel = Rbf | Matern | RationalQuadratic | ExpSineSquared | DotProduct | White | Constant | Sum | Product | Scale`, `gpr_model` (`fitGpr`, `predictGpr {returnStd, returnCov}`, `sampleGpr`, `logMarginalLikelihood`), `gpc_model` (`fitGpc`, `predictGpc`, `predictProbaGpc`) + `MlPipe` adapters.
- **`ML_CLUSTER` & `ML_ANOMALY`:** `kmeans_model` (`Lloyd`/`Elkan`, `MiniBatchKMeans` with `partialFit`), `kmedoids_model`, `dbscan_result`, `optics_result`, `hdbscan_model` (`labels`, `probabilities`, `outlierScores`, `condensedTree`), `agglomerative_model` (`linkage : Tensor.f64`, `cutTree`), `gmm_model` (`Full`/`Tied`/`Diag`/`Spherical`, `bic`/`aic`/`sample`), `bgmm_model` (Variational DP-EM), `spectral_result`, `meanshift_model`, `affinity_prop_model`, `birch_model`; plus `iforest_model`, `lof_model`, `elliptic_envelope_model`, and `MlSvm.one_class_model` + `MlPipe` adapters.
- **`ML_DIM_REDUCE`:** `pca_model` (`FullSvd`/`RandomizedSvd`), `ipca_model` (`partialFit`), `truncated_svd_model` (dense + sparse `MlMatrix.design`), `kpca_model`, `nmf_model` (`Mu`/`Hals`, `Frobenius`/`Kl`), `fastica_model`, `fa_model`, `dict_learning_model`, `mds_result`, `isomap_model`, `lle_model`, `spectral_embed_result`, `tsne_result` (`Exact`/`BarnesHut`), `umap_model` (with `transform` out-of-sample projection!) + `MlPipe` adapters.
- **`ML_SELECT`, `ML_HPO`, `ML_CALIBRATE`, `ML_PRETTY`, `ML_REPL`:**
  - `ML_SELECT`: `split_indices = {train : Tensor.i64, test : Tensor.i64}`, `trainTestSplit`, `kFold`, `stratifiedKFold`, `groupKFold`, `stratifiedGroupKFold`, `repeatedKFold`, `repeatedStratifiedKFold`, `leaveOneOut`, `leaveOneGroupOut`, `shuffleSplit`, `stratifiedShuffleSplit`, `timeSeriesSplit`, `crossValScore`, `crossValidate`, `crossValPredict`, `learningCurve`, `validationCurve`.
  - `ML_HPO`: `datatype param_value`, `datatype param_dist = Choice | IntRange | Uniform | LogUniform`, `gridSearchCv`, `randomSearchCv`, `halvingGridSearchCv`, `halvingRandomSearchCv`, `bayesSearchCv` (`AcqEi`/`AcqUcb`/`AcqPi`).
  - `ML_CALIBRATE`: `isotonic_model` (exact PAVA), `platt_model`, `temperature_model`, `calibrated_classifier`, `tuned_threshold_classifier`, `split_conformal_classifier` (`Lac`/`Aps`/`Raps`), `split_conformal_regressor`, `cqr_conformal_regressor`.
  - `ML_PRETTY` & `ML_REPL`: `Pretty.doc` formatters (`docConfusionMatrix`, `docClassReport`, `docCvResults`, `docTree`, `docFeatureImportances`, `docShap`) and `installPrinters : unit -> unit` auto-registered in `rune-repl`.

---

### Companion Library 1: `lib/ml/io/library.build` (`4` Sealed `RuneOnly` Modules)

```sml
(* Model persistence (.rml), XGBoost JSON import/export, streaming LIBSVM
   dataset/model codecs, and DMG PMML 4.4 XML export (docs/plans/lib/ml.md). *)
requires collections binary unicode io json xml tensor tensor/io math ml end
exports (signature ML_PERSIST, structure MlPersist,
         signature ML_XGBOOST_JSON, structure MlXgboostJson,
         signature ML_LIBSVM, structure MlLibsvm,
         signature ML_PMML, structure MlPmml)
annotate "demand" in
  ml_persist_sig.sml
  ml_persist.sml
  ml_xgboost_json_sig.sml
  ml_xgboost_json.sml
  ml_libsvm_sig.sml
  ml_libsvm.sml
  ml_pmml_sig.sml
  ml_pmml.sml
end
```

- **`ML_PERSIST`:** Versioned `.rml` JSON+binary/`.safetensors` persistence (`encode*`/`decode*`/`readFile`/`writeFile`/`inspectHeader`) enforcing `MlError.limits` before allocating tensors or tree node arrays.
- **`ML_XGBOOST_JSON`:** `encodeRegressor`/`decodeRegressor`/`encodeClassifier`/`decodeClassifier`/`readFile`/`writeFile` adhering strictly to official XGBoost JSON schema (`learner.gradient_booster.model.trees`, `split_indices`, `split_conditions`, `default_left`, `base_weights`, `categories_nodes`).
- **`ML_LIBSVM`:** Streaming `readSparseSource`/`readSparseFile`/`writeSparseFile` (constant-memory row ingestion with `MlError.limits`) plus `encodeSvcModel`/`decodeSvcModel`/`encodeSvrModel`/`decodeSvrModel` matching official `svm-train` `.model` files byte-for-field.
- **`ML_PMML`:** Pure-SML DMG PMML 4.4 XML emitter (`exportLinearRegression`, `exportLogisticRegression`, `exportDecisionTree`, `exportRandomForest`, `exportGbdt`, `exportSvc`, `exportKMeans`, `exportNaiveBayes`) serialized cleanly via `lib/xml`.

---

### Companion Library 2: `lib/ml/relation/library.build` (`1` Sealed `RuneOnly` Module)

```sml
(* Zero-glue columnar DataFrame bridge between lib/relation and lib/ml
   (docs/plans/lib/ml.md). *)
requires collections unicode tensor math relation ml end
exports (signature ML_REL, structure MlRel)
annotate "demand" in
  ml_rel_sig.sml
  ml_rel.sml
end
```

- **`ML_REL`:**
  - `toFeatureMatrix : string list -> Rel.t -> Tensor.f64` (zero-copy `RelCol.toRealVector` + `Tensor.fromRealVector` fast path for non-null `KReal` columns; converts `KInt`/`KInt64`/`KBool` cleanly; maps nulls to `NaN`).
  - `extractSupervisedClass : {features : string list, target : string} -> Rel.t -> {x : Tensor.f64, y : Tensor.i64, labelEncoder : MlPreproc.label_encoder}`
  - `extractSupervisedReg : {features : string list, target : string} -> Rel.t -> {x : Tensor.f64, y : Tensor.f64}`
  - `RelColumnTransformer`: named-column `fitTransform`/`transform` supporting `NumericScale`, `NumericImpute`, `OneHotEncode`, `OrdinalEncode`, `TargetEncode`, `Passthrough`, and `Drop`, returning `{x : Tensor.f64, featureNames : string vector}`.
  - `attachPredictions`, `attachProbabilities`, `attachClusters`, `attachAnomalyScores`, `attachConformalIntervals`, `attachEmbedding`, and `attachShapValues` appending typed columns directly onto `Rel.t`.

---

### Companion Library 3: `lib/ml/plot/library.build` (`2` Sealed `RuneOnly` Modules)

```sml
(* Publication-grade machine learning diagnostic visualizations over lib/plot
   and lib/viz (docs/plans/lib/ml.md). *)
requires collections color geom2d font image draw viz plot tensor math ml end
exports (signature ML_PLOT_THEME, structure MlPlotTheme,
         signature ML_PLOT, structure MlPlot)
annotate "demand" in
  ml_plot_theme_sig.sml
  ml_plot_theme.sml
  ml_plot_sig.sml
  ml_plot.sml
end
```

- **`ML_PLOT`:** Produces `Plot.figure` (`= VizFigure.t`) values directly renderable to `Draw.scene`, SVG (`SvgDraw`), PNG (`Png`), and PDF (`PdfDraw`):
  - `rocCurvePlot`, `prCurvePlot`, `confusionMatrixPlot`, `calibrationPlot`, `learningCurvePlot`, `validationCurvePlot`, `decisionBoundaryPlot`, `dendrogramPlot`, `screePlot`, `biplot`, `embeddingPlot`, `featureImportancePlot`, `pdpPlot1d`, `pdpPlot2d`, `shapWaterfallPlot`, and `shapSummaryPlot`.

---

## External-Library Counterparts & Parity Matrix (`docs/plans/math/math.md`)

| Rune `lib/ml*` API | Python `scikit-learn` / Ecosystem | C/C++ (`XGBoost`/`LIBSVM`/`mlpack`) | R (`stats`/`caret`/`dbscan`) | Julia (`MLJ.jl` ecosystem) | Rust (`linfa`/`smartcore`) |
|---|---|---|---|---|---|
| `MlLinear.{LinearRegression,Ridge,Lasso,ElasticNet,LogisticRegression,Sgd*,Lda,Qda,*Nb}` | `sklearn.linear_model`, `discriminant_analysis`, `naive_bayes` | `liblinear`, `mlpack::LinearRegression`/`LogisticRegression` | `lm`, `glmnet`, `MASS::lda`, `e1071::naiveBayes` | `MLJLinearModels.jl`, `GLMNet.jl` | `linfa-linear`, `linfa-elasticnet`, `linfa-logistic`, `linfa-bayes` |
| `MlTree.{DecisionTree*,RandomForest*,ExtraTrees*,AdaBoost*}` | `sklearn.tree`, `sklearn.ensemble` | `mlpack::DecisionTree`/`RandomForest`/`AdaBoost` | `rpart`, `ranger`, `randomForest`, `adabag` | `DecisionTree.jl`, `BetaML.jl` | `linfa-trees`, `smartcore::ensemble` |
| `MlGbdt.HistGbdt{Classifier,Regressor,Ranker}` | `HistGradientBoosting*`, `xgboost`, `lightgbm` | `libxgboost`, `LightGBM` | `xgboost`, `lightgbm`, `gbm` | `EvoTrees.jl`, `XGBoost.jl` | `gbdt`, `forust` |
| `MlSvm.{Svc,NuSvc,Svr,NuSvr,OneClassSvm,LinearSvc,LinearSvr}` | `sklearn.svm` | `libsvm` (`svm_train`), `liblinear` | `e1071::svm`, `kernlab::ksvm` | `LIBSVM.jl` | `linfa-svm` |
| `MlGp.{GaussianProcessRegressor,GaussianProcessClassifier}` | `sklearn.gaussian_process` | `dlib::krls` / `gp` | `DiceKriging`, `kernlab::gausspr` | `AbstractGPs.jl`, `GaussianProcesses.jl` | `friedrich` |
| `MlNeighbors.{KdTree,BallTree,KNeighbors*,RadiusNeighbors*}` | `sklearn.neighbors`, `scipy.spatial.cKDTree` | `mlpack::KNN`, `FLANN` | `FNN`, `RANN`, `class::knn` | `NearestNeighbors.jl` | `linfa-nn`, `kiddo` |
| `MlCluster.{KMeans,KMedoids,Dbscan,Optics,Hdbscan,Agglomerative*,GaussianMixture,BayesianGaussianMixture,Spectral*,MeanShift,AffinityProp,Birch}` | `sklearn.cluster`, `sklearn.mixture`, `hdbscan`, `scipy.cluster.hierarchy` | `mlpack::KMeans`/`DBSCAN`/`GMM`, `dlib` | `kmeans`, `cluster::pam`, `hclust`, `dbscan::dbscan`/`hdbscan`, `mclust` | `Clustering.jl`, `GaussianMixtures.jl` | `linfa-clustering`, `linfa-mixture`, `kodama` |
| `MlAnomaly.{IsolationForest,LocalOutlierFactor,EllipticEnvelope}` | `sklearn.ensemble.IsolationForest`, `LocalOutlierFactor`, `EllipticEnvelope` | `isotree`, `mlpack::LOF` | `isotree`, `dbscan::lof`, `robustbase::covMcd` | `OutlierDetection.jl` | `extended-isolation-forest` |
| `MlDimReduce.{Pca,IncrementalPca,TruncatedSvd,KernelPca,Nmf,FastIca,FactorAnalysis,Mds,Isomap,Lle,SpectralEmbedding,Tsne,Umap}` | `sklearn.decomposition`, `sklearn.manifold`, `umap-learn` | `mlpack::PCA`/`NMF`/`LLE`, `bhtsne` | `prcomp`, `NMF`, `fastICA`, `Rtsne`, `umap` | `MultivariateStats.jl`, `ManifoldLearning.jl`, `UMAP.jl` | `linfa-reduction`, `linfa-ica`, `bhtsne` |
| `MlPreproc`, `MlFeature`, `MlPipe`, `MlSelect`, `MlHpo` | `sklearn.{preprocessing,impute,feature_selection,pipeline,model_selection}`, `scikit-optimize` | `mlpack` pipelines | `recipes`, `caret`, `tidymodels`, `mlr3` | `MLJ.jl`, `MLJTuning.jl` | `linfa-preprocessing` |
| `MlCalibrate.{Platt,IsotonicRegression,SplitConformal*,Cqr*}` | `sklearn.{isotonic,calibration}`, `MAPIE` | — | `isoreg`, `conformalInference` | `ConformalPrediction.jl` | — |
| `MlExplain.{permutationImportance,partialDependence,treeShap,linearShap,kernelShap}` | `sklearn.inspection`, `shap` (`TreeExplainer`/`LinearExplainer`/`KernelExplainer`) | `xgboost` `pred_contribs` | `treeshap`, `fastshap`, `pdp`, `iml` | `ShapML.jl`, `Shapley.jl` | — |
| `MlPersist`, `MlXgboostJson`, `MlLibsvm`, `MlPmml` | `skops`, `xgboost.save_model`, `sklearn.datasets.load_svmlight_file`, `sklearn2pmml` | `libxgboost` JSON, `libsvm` `.model` | `pmml`, `e1071::write.svm` | `MLJ.save` | — |

---

## Security, Resource Hardening & 16 MiB Fixed-Heap Bomb Proof (`lib/ml/@bomb-bound`)

`tests/runner/ml-bomb-bound.sml` (wired as `lib-ml-bomb-bound` / `lib/ml/@bomb-bound` in `tests/runner/tools.sml`, executing under `runevm --heap 16M`) proves:

1. **Adversarial Model & Data File Bombs Rejected Pre-Allocation (`LimitExceeded` / `InvalidFormat`):**
   - `.rml` model file claiming `nFeatures = 1_000_000_000` or `nTrees = 100_000_000` rejected before allocation.
   - `.rml` and XGBoost `.json` tree payloads containing **cyclic child pointers** (`leftChild = 0`), out-of-bounds node indices, depth exceeding `maxTreeDepth`, negative feature indices on internal nodes, or `NaN`/`Inf` thresholds/weights rejected cleanly.
   - Deeply nested JSON (> `maxJsonDepth`) in `.rml` / XGBoost JSON and deeply nested XML (> `maxPmmlDepth`) rejected in bounded stack space.
   - Malformed LIBSVM sparse file claiming column index `2_000_000_000`, negative/unsorted indices, or > `maxSamples` rows rejected while streaming without buffering the file.
   - Pathological `PolynomialFeatures` degree explosion (e.g. `nFeatures = 500`, `degree = 6`) rejected pre-allocation via `IntInf` binomial coefficient check against `maxFeatures`.
   - `NonFiniteInput` fast-fail on `NaN`/`Inf` in `Ridge`, `Lasso`, `LogisticRegression`, `Svc`, `Pca`, `KMeans`, `GaussianMixture`, and `GaussianProcessRegressor` (never infinite SMO/EM/L-BFGS loops!).
2. **Bounded-Memory Streaming & Incremental Execution under 16 MiB Heap:**
   - Streaming LIBSVM reader (`MlLibsvm.readSparseSource`) + `SgdClassifier.partialFit` + `IncrementalPca.partialFit` + `MiniBatchKMeans.partialFit` process 50,000+ rows smoothly inside `runevm --heap 16M`.

---

## Verification Strategy & 3-Tier Multi-Oracle Conformance (`bin/rune-external mlconf`)

### 1. Unit, QuickCheck Algebraic Law & Mathematical Optimality Certificate Suites

- **Exact Optimality Certificates (Zero External Dependency):**
  - **SVM KKT Certificate:** Every fitted `Svc`, `NuSvc`, `Svr`, `NuSvr`, `OneClassSvm` satisfies dual feasibility, equality constraint $\sum_i y_i \alpha_i = 0$, and complementary slackness `kktViolation <= tol`.
  - **Lasso / ElasticNet Subdifferential Certificate:** Every fitted model satisfies $\max_j \left|g_j + \alpha(1-\rho)w_j + \alpha\rho s_j\right| \le \text{tol}$ for valid subgradient $s_j \in \partial |w_j|$.
  - **Logistic & Ridge Optimality:** Zero-gradient norm $\|\nabla \mathcal{L}(w)\|_\infty \le \text{tol}$ and exact normal-equation residual.
  - **Exact `TreeShap` Conservation Law:** For every sample $x$ across `DecisionTree`, `RandomForest`, `ExtraTrees`, and `HistGbdt` (including `NaN` inputs and categorical splits!):
    $$\left|\phi_0 + \sum_{j=0}^{p-1} \phi_j(x) - f(x)\right| < 10^{-11} \cdot (1 + |f(x)|)$$
    and exact symmetry/dummy axioms + exact agreement with $O(2^p)$ brute-force Shapley enumeration on $p \le 8$ features!
  - **Exact `IsotonicRegression` PAVA Optimality:** Output $z_1 \le \dots \le z_n$ and exact KKT projection condition $\sum_i w_i (z_i - y_i) z_i = 0$.
  - **GBDT Monotonicity Certificate:** Under constraint $m_j = +1$, $f(x + \delta e_j) \ge f(x)$ holds for every $\delta > 0$ across 1,000 QuickCheck random test points!
  - **Conformal Finite-Sample Coverage Certificate:** Empirical coverage over 500 exchangeable draws lies within the exact Beta$(n + 1 - l, l)$ distribution around $1 - \alpha$.
  - **Monotone Descent & Invariances:** K-Means (Elkan $\equiv$ Lloyd bit-for-bit!) and GMM EM log-likelihood are monotonically non-decreasing across iterations; PCA orthogonal components satisfy $V^T V = I$ and total variance conservation; `StandardScaler`/`MinMaxScaler`/`PowerTransformer` `inverseTransform o transform = id`; strict SplitMix64 seed determinism.

### 2. 3-Tier Conformance Runner (`bin/rune-external mlconf`)

Wired into `tests/runner/mlconf.sml`, `tests/runner/external-main.sml`, and `Makefile`:

- **Tier 1 (`--no-oracle`, CI-ready offline):** Deterministic golden KATs across all 22 `lib/ml` modules, all mathematical optimality certificates (SVM KKT, Lasso subdifferential, TreeSHAP brute-force parity, PAVA, GBDT monotonicity, conformal coverage), `.rml`/XGBoost-JSON/LIBSVM/PMML round-trips, `MlRel` and `MlPlot` structural goldens.
- **Tier 2 (Live `NumPy 1.26` + `SciPy 1.11` — already installed locally):** Differential cross-checking of `Tensor.cdist`/`pdist`, `Optimize.lbfgsB`, `SparseLinAlg.matMulDense`, `KdTree` kNN/radius queries, `AgglomerativeClustering` linkage dendrograms (`scipy.cluster.hierarchy.linkage`), `KMeans` (`scipy.cluster.vq`), `Pca`/`TruncatedSvd`, `Ridge`/`LinearRegression`, and ranking/calibration/distance metrics.
- **Tier 3 (Live Multi-Engine `scikit-learn` + `XGBoost` + `LIBSVM` + `R` `stats`/`dbscan`, auto-detected by default and enforced with `--require-oracles`):**
  1. **`scikit-learn`:** Differential cross-check of `Ridge`/`Lasso`/`ElasticNet`/`LogisticRegression`/`LDA`/`QDA`/`NaiveBayes`, `DecisionTree`/`RandomForest`/`HistGradientBoosting`, `SVC`/`SVR`/`LinearSVC`, `GaussianProcessRegressor`, `KMeans`/`DBSCAN`/`OPTICS`/`HDBSCAN`/`Agglomerative`/`GaussianMixture`, `IsolationForest`/`LOF`, `PCA`/`NMF`/`FastICA`/`Isomap`/`MDS`/`TSNE`, `StandardScaler`/`PowerTransformer`/`OneHotEncoder`/`KNNImputer`, `IsotonicRegression`, and all `MlMetrics` values (`roc_auc_score`, `f1_score`, `silhouette_score`, `adjusted_rand_score`, `ndcg_score`).
  2. **`XGBoost`:** Live cross-loading test — Rune `HistGbdt` exports official XGBoost JSON (`MlXgboostJson.encode*`) → Python `xgboost.Booster` loads and produces identical predictions to $10^{-10}$, AND Python `xgboost` trains & saves JSON → Rune `MlXgboostJson.decode*` loads and reproduces identical predictions and exact `TreeShap` (`pred_contribs=True`) attributions!
  3. **`LIBSVM`:** Live cross-loading test — `svm-train` / `svm-predict` `.model` files and sparse datasets round-trip through `MlLibsvm` with identical support vectors, dual coefficients, and decision values to $10^{-9}$!
  4. **`R` (`stats`/`dbscan`/`rpart`):** Independent secondary oracle cross-checking `prcomp`, `hclust` (Ward/Complete/Average/Single), `kmeans`, `isoreg`, `dbscan::dbscan`/`hdbscan`, and `rpart` splits!

---

## Standalone `RuneOnly` Examples (`examples/ml/`, `M20`)

1. `examples/ml/iris_pipeline_cv.build` — End-to-end `MlDataset.loadIris` → `MlPipe.pipelineClassifier` (`StandardScaler` + `LogisticRegression` / `Svc` / `RandomForest`) → `StratifiedKFold` `crossValidate` + `GridSearchCV` + `MlPretty` confusion matrix & classification report.
2. `examples/ml/gbdt_tabular_treeshap.build` — Mixed numeric/categorical/nullable tabular `Rel.t` ingested via `MlRel.RelColumnTransformer`, trained with `MlGbdt.HistGbdtClassifier` (native `NaN` + categorical splits + monotonic constraints), explained via exact `MlExplain.treeShapGbdtClassifier`, exported to XGBoost JSON (`MlXgboostJson`), and plotted via `MlPlot.shapWaterfallPlot` + `rocCurvePlot` → SVG.
3. `examples/ml/svm_libsvm_sparse.build` — Streaming sparse LIBSVM dataset via `MlLibsvm`, `MlSvm.LinearSvc` & RBF `Svc` with KKT optimality report, Platt calibration (`MlCalibrate`), and LIBSVM `.model` round-trip.
4. `examples/ml/gp_bayes_hpo.build` — `MlGp.GaussianProcessRegressor` with composite Matérn-5/2 + White kernel and `MlHpo.BayesSearchCV` tuning a `HistGbdtRegressor` over `makeFriedman1`, compared against `RandomSearchCV` and `HalvingRandomSearchCV`.
5. `examples/ml/clustering_hdbscan_dendrogram.build` — Compare `KMeans` (Elkan), `Hdbscan`, `AgglomerativeClustering` (Ward), and `GaussianMixture` (BIC selection) on `makeMoons`/`makeBlobs`, verifying `silhouetteScore`/`adjustedRandScore` and rendering `MlPlot.dendrogramPlot` + `decisionBoundaryPlot` to PNG/SVG.
6. `examples/ml/manifold_tsne_umap_pca.build` — Compare `Pca`, `Isomap`, Barnes–Hut `Tsne`, and `Umap` on `makeSwissRoll` and `loadWine`, exporting a 2×2 `VizFigure` panel via `MlPlot.embeddingPlot` + `screePlot`.
7. `examples/ml/conformal_prediction_intervals.build` — Quantile `HistGbdtRegressor` wrapped in `MlCalibrate.CqrConformalRegressor` and `SplitConformalClassifier` (APS) demonstrating certified finite-sample $90\%$ coverage on held-out splits.
8. `examples/ml/anomaly_detection_pmml.build` — Compare `IsolationForest`, `LocalOutlierFactor`, `OneClassSvm`, and FastMCD `EllipticEnvelope` on contaminated data, persisting models to `.rml` (`MlPersist`) and exporting DMG PMML 4.4 XML (`MlPmml`).

---

## Repository Wiring & Verification Checklist (`M20`)

- **Build & Docs Wiring (`Makefile`):**
  - Append `ml ml/io ml/relation ml/plot` to `REPL_LIBS` (so `runedoc --lint`, `rune-repl`, and `DOC_LIBS` include them automatically).
  - Add `DOCS_ML_IO` (`--out docs/lib/ml-io`), `DOCS_ML_RELATION` (`--out docs/lib/ml-relation`), and `DOCS_ML_PLOT` (`--out docs/lib/ml-plot`) targets (mirroring `DOCS_TENSOR_IO`).
  - Add `--library-page ml`, `--library-page ml/io ml-io`, `--library-page ml/relation ml-relation`, and `--library-page ml/plot ml-plot` to `DOCS_OVERVIEW` so `runedoc` emits the new **`Area: Machine learning and AI`** section in `docs/lib/README.md`.
  - Add `tests/runner/mlconf.sml` to `EXTERNAL_SRCS`.
- **Test Runner & Components (`tests/runner/`):**
  - Register `lib-ml-bomb-bound` (`tests/runner/ml-bomb-bound.sml`) in `tests/runner/tools.sml`.
  - Register `mlconf` dispatch in `tests/runner/external-main.sml`.
  - Add component rules for `lib/ml/*`, `lib/ml/io/*`, `lib/ml/relation/*`, `lib/ml/plot/*`, `tests/lib/ml/*`, `examples/ml/*`, `tests/runner/ml*`, and `tests/repl/library_ml*` to `tests/runner/components.tsv`.
  - Register all 8 `examples/ml/*.build` as `RuneOnly` in `tests/runner/exampleprojects.sml`.
  - Keep `tests/runner/libhosts.sml`, `rune.plan`, `runeopt.plan`, `runeisa.plan`, `runeffi.plan`, `runedoc.plan`, `runtime/`, and `src/isa/` **completely untouched**.
- **Final Verification Gates (under WSL2 `systemd-run` memory caps):**
  1. `make docs && make check-docs` (zero doc-comment warnings, zero sealing leaks, `Area: Machine learning and AI` verified in `docs/lib/README.md`).
  2. `bin/rune-test run -j 6 --level milestone --component tensor --component math --component ml --component ml/io --component ml/relation --component ml/plot --changed`.
  3. `bin/rune-test run -j 4 --test lib/ml/@bomb-bound` (16 MiB fixed-heap bomb proof).
  4. `bin/rune-test run -j 4 --suite repl --filter library_ml` (REPL pretty-printer integration).
  5. `bin/rune-external mlconf --no-oracle` and `bin/rune-external mlconf` (live NumPy/SciPy + auto-detected / `--require-oracles` scikit-learn, XGBoost, LIBSVM, and R cross-checks).
