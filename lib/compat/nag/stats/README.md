# NAG Compatibility: Statistics, Probability & Time Series (G01-G22)

<!-- Area: Mathematics -->

Typed NAG Mark 31.1 compatibility facade (`lib/compat/nag/stats`) covering all
twelve statistical chapters (`G01`-`G05`, `G07`, `G08`, `G10`-`G13`, and `G22`)
via shallow delegation over `lib/stats/core`, `lib/stats/multivar`, `lib/stats`,
and `lib/random`.

## Isolation Boundary

`lib/compat/nag/stats` is a strictly isolated vendor compatibility facade. It
never imports `lib/compat/pari*` or `lib/compat/magma*`, and zero libraries
outside `lib/compat/nag*` may depend on it. All numerical and statistical
kernels live in Layer 1 (`lib/stats/core`, `lib/stats/multivar`, `lib/stats`,
`lib/random`, and `lib/fft`); every chapter module exposes canonical NAG short
names alongside descriptive `nag_*` long aliases with pure immutable handles
(`RandomEngine.state`, `Qmc.state`, and `StatsFormula.handle_t`) and zero
mutable global state.

## Signatures

- **`G01` (`NAG_G01`, `NagG01`):** Summary statistics, quantiles, univariate
  and exact bivariate/multivariate Normal and Student-t CDFs, Studentized range,
  exact Marsaglia KS and Anderson-Darling, Grubbs outlier test, and exact Imhof
  Durbin-Watson.
- **`G02` (`NAG_G02`, `NagG02`):** Nearest correlation matrices (`g02aa`..`ap`),
  Pearson/partial/MCD correlation, OLS, stepwise and Furnival-Wilson
  best-subsets, GLM, robust M, Ridge, LARS/LASSO, PLS/PCR, and quantile
  regression.
- **`G03` (`NAG_G03`, `NagG03`):** PCA, MANOVA, CCA, factor analysis and
  rotations, Procrustes, LDA/QDA, Hotelling `T^2`, Box's M, simple/multiple
  correspondence analysis, hierarchical/K-Means/GMM clustering, and classical
  MDS.
- **`G04` (`NAG_G04`, `NagG04`):** Latin squares, MOLS, split-plot ANOVA, BIBD,
  fractional factorials, CCD/Box-Behnken, Fedorov D-optimal designs, Tukey HSD,
  Newman-Keuls, Duncan, Scheffe, and linear contrasts.
- **`G05` (`NAG_G05`, `NagG05`):** Immutable `RandomEngine` and `Qmc` handles,
  distribution and copula samplers, dyadic Brownian bridges, GBM/OU/CIR, 1D/2D
  FFT circulant-embedding Gaussian random fields and fBm, and ARMA/VARMA/GARCH
  simulation.
- **`G07` (`NAG_G07`, `NagG07`):** Censored/grouped Normal, Weibull, and GPD
  MLE with profile CIs, Huber Proposal-2 M-estimator, trimmed/Winsorized means,
  and Peirce's outlier criterion.
- **`G08` (`NAG_G08`, `NagG08`):** Sign, Wilcoxon, Mann-Whitney U, Cochran's Q,
  Mood and Siegel-Tukey scale tests, KS, Anderson-Darling, Kruskal-Wallis,
  Friedman, and runs tests.
- **`G10` (`NAG_G10`, `NagG10`):** Reinsch `O(n)` cubic smoothing splines with
  GCV/df, 1D KDE, Tukey running medians (`4253H`/`3RSSH`), and weighted PAVA
  isotonic regression.
- **`G11` (`NAG_G11`, `NagG11`):** Multi-way contingency cross-tabulation,
  marginalization, Deming-Stephan IPF log-linear models, chi-square tests, and
  binary/ordered probit.
- **`G12` (`NAG_G12`, `NagG12`):** Actuarial life tables, Kaplan-Meier,
  Nelson-Aalen, Cox PH, and parametric AFT survival models.
- **`G13` (`NAG_G13`, `NagG13`):** ACF/PACF, ARIMA, pre-whitening, transfer
  functions, periodogram, VARMA, QR square-root Kalman, EKF, UKF, particle
  filtering, GARCH/CCC/BEKK, inhomogeneous EMA, and PELT/BinSeg changepoints.
- **`G22` (`NAG_G22`, `NagG22`):** Pure immutable formula and incremental
  design-matrix handles feeding `Regression`, `Glm`, and `MixedEffects`.
