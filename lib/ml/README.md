# Classical machine learning

<!-- Area: Machine learning, NLP, and vision -->

Pure Standard ML '97 classical machine learning foundations, dense and sparse
design-matrix validation, benchmark and synthetic datasets, comprehensive
evaluation metrics, and composable estimator pipelines.

Provides `MlError` for structured error codes and pre-allocation resource
limits; `MlMatrix` for dense `Tensor.f64` and sparse `SparseLinAlg.csr_mat`
design matrices, label/target/weight validation, and row indexing; `MlDataset`
for embedded Iris and Wine benchmarks and deterministic synthetic generators;
`MlMetrics` for classification, regression, clustering, ranking, and calibration
metrics plus composable CV/HPO scorers; and `MlPipe` for open value-level
pipelines, `FeatureUnion`, `ColumnTransformer`, `TransformedTargetRegressor`,
multi-class reductions (`OneVsRest`, `OneVsOne`, `OutputCode`), multi-output
wrappers, `Voting`, `Stacking`, and `Bagging`.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
