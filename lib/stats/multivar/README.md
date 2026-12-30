# Multivariate Statistics Core

<!-- Area: Numerical computing and statistics -->

Shared pure Standard ML '97 classical multivariate statistics, factor analysis
and rotations, discriminant analysis, clustering, nearest correlation matrix
projection, partial/robust correlation, PLS/PCR, and best-subsets/stepwise
regression kernels consumed by both `lib/stats` and `lib/ml`.

Provides three modules over `Tensor.f64`, `Blas`, `Lapack`, `Optimize`, `Dist`,
`Random.gen`, `StatsError.Error`, and `StatsLimits.t`:

- `StatsMultivar` (`STATS_MULTIVAR`): exact SVD Principal Component Analysis
  (`pca`); maximum likelihood Factor Analysis (`factorAnalysis`) with all six
  orthogonal and oblique rotations (`rotateLoadings`: `NoRotation`, `Varimax`,
  `Quartimax`, `Equamax`, `Promax`, `Oblimin`); SVD-stabilized Canonical
  Correlation Analysis (`cca`); classical MDS (`mdsClassical`); orthogonal and
  similarity Procrustes alignment (`procrustes`); Qi-Sun nearest correlation
  (`nearestCorrelation`), Borsdorf-Higham factor-structure / fixed-rank nearest
  correlation (`nearestCorrelationFixedRank`), and fixed-target nearest
  correlation (`nearestCorrelationTarget`); partial correlation
  (`partialCorrelation`, `partialCorrPair`) and Rousseeuw-Van Driessen Fast-MCD
  robust covariance/correlation (`mcdRobustCov`); one-way MANOVA (`manova`:
  Wilks' Lambda, Pillai's trace, Hotelling-Lawley trace, Roy's largest root),
  Hotelling's two-sample `T^2` (`hotellingT2`), and Box's `M` (`boxM`); simple
  and multiple Correspondence Analysis (`correspondenceAnalysis`,
  `multipleCorrespondenceAnalysis`); Partial Least Squares (`plsFit`: NIPALS
  and SIMPLS) and Principal Component Regression (`pcrFit`); Furnival-Wilson
  Leaps-and-Bounds best-subsets (`bestSubsets`) and stepwise regression
  (`stepwiseRegression`); K-Means++ (`kmeans`); agglomerative hierarchical
  clustering (`hierarchicalCluster`); exact LARS/LASSO (`larsPath`); and SVD
  Ridge regression (`ridgeFit`).
- `StatsDiscrim` (`STATS_DISCRIM`): Linear Discriminant Analysis (`fitLda`,
  `predictLda`, `predictProbaLda`, `transformLda`, `ldaSummary`) with optional
  covariance shrinkage and Quadratic Discriminant Analysis (`fitQda`,
  `predictQda`, `predictProbaQda`, `qdaSummary`).
- `StatsCluster` (`STATS_CLUSTER`): Gaussian Mixture Models (`fitGmm`,
  `predictGmm`, `predictProbaGmm`, `scoreSamplesGmm`, `sampleGmm`,
  `gmmSummary`) across `FullCov`, `TiedCov`, `DiagCov`, and `SphericalCov`,
  plus unified K-Means and Hierarchical clustering entry points.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
