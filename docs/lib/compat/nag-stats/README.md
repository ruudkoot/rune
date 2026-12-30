# NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)

Typed NAG Mark 31.1 compatibility facade (`lib/compat/nag/stats`) covering all
twelve statistical chapters (`G01`\-`G05`, `G07`, `G08`, `G10`\-`G13`, and `G22`)
via shallow delegation over `lib/stats/core`, `lib/stats/multivar`, `lib/stats`,
and `lib/random`.

\#\# Isolation Boundary

`lib/compat/nag/stats` is a strictly isolated vendor compatibility facade. It
never imports `lib/compat/pari*` or `lib/compat/magma*`, and zero libraries
outside `lib/compat/nag*` may depend on it. All numerical and statistical
kernels live in Layer 1 (`lib/stats/core`, `lib/stats/multivar`, `lib/stats`,
`lib/random`, and `lib/fft`); every chapter module exposes canonical NAG short
names alongside descriptive `nag_*` long aliases with pure immutable handles
(`RandomEngine.state`, `Qmc.state`, and `StatsFormula.handle_t`) and zero
mutable global state.

\#\# Signatures

- \*\*`G01` ([`NAG_G01`](sig/NAG_G01.md), [`NagG01`](str/NagG01.md)):\*\* Summary statistics, quantiles, univariate
  and exact bivariate/multivariate Normal and Student-t CDFs, Studentized range,
  exact Marsaglia KS and Anderson-Darling, Grubbs outlier test, and exact Imhof
  Durbin-Watson.
- \*\*`G02` ([`NAG_G02`](sig/NAG_G02.md), [`NagG02`](str/NagG02.md)):\*\* Nearest correlation matrices ([`g02aa`](sig/NAG_G02.md#val-nag_correg_corrmat_nearest)..`ap`),
  Pearson/partial/MCD correlation, OLS, stepwise and Furnival-Wilson
  best-subsets, GLM, robust M, Ridge, LARS/LASSO, PLS/PCR, and quantile
  regression.
- \*\*`G03` ([`NAG_G03`](sig/NAG_G03.md), [`NagG03`](str/NagG03.md)):\*\* PCA, MANOVA, CCA, factor analysis and
  rotations, Procrustes, LDA/QDA, Hotelling `T^2`, Box's M, simple/multiple
  correspondence analysis, hierarchical/K-Means/GMM clustering, and classical
  MDS.
- \*\*`G04` ([`NAG_G04`](sig/NAG_G04.md), [`NagG04`](str/NagG04.md)):\*\* Latin squares, MOLS, split-plot ANOVA, BIBD,
  fractional factorials, CCD/Box-Behnken, Fedorov D-optimal designs, Tukey HSD,
  Newman-Keuls, Duncan, Scheffe, and linear contrasts.
- \*\*`G05` ([`NAG_G05`](sig/NAG_G05.md), [`NagG05`](str/NagG05.md)):\*\* Immutable `RandomEngine` and `Qmc` handles,
  distribution and copula samplers, dyadic Brownian bridges, GBM/OU/CIR, 1D/2D
  FFT circulant-embedding Gaussian random fields and fBm, and ARMA/VARMA/GARCH
  simulation.
- \*\*`G07` ([`NAG_G07`](sig/NAG_G07.md), [`NagG07`](str/NagG07.md)):\*\* Censored/grouped Normal, Weibull, and GPD
  MLE with profile CIs, Huber Proposal-2 M-estimator, trimmed/Winsorized means,
  and Peirce's outlier criterion.
- \*\*`G08` ([`NAG_G08`](sig/NAG_G08.md), [`NagG08`](str/NagG08.md)):\*\* Sign, Wilcoxon, Mann-Whitney U, Cochran's Q,
  Mood and Siegel-Tukey scale tests, KS, Anderson-Darling, Kruskal-Wallis,
  Friedman, and runs tests.
- \*\*`G10` ([`NAG_G10`](sig/NAG_G10.md), [`NagG10`](str/NagG10.md)):\*\* Reinsch `O(n)` cubic smoothing splines with
  GCV/df, 1D KDE, Tukey running medians (`4253H`/`3RSSH`), and weighted PAVA
  isotonic regression.
- \*\*`G11` ([`NAG_G11`](sig/NAG_G11.md), [`NagG11`](str/NagG11.md)):\*\* Multi-way contingency cross-tabulation,
  marginalization, Deming-Stephan IPF log-linear models, chi-square tests, and
  binary/ordered probit.
- \*\*`G12` ([`NAG_G12`](sig/NAG_G12.md), [`NagG12`](str/NagG12.md)):\*\* Actuarial life tables, Kaplan-Meier,
  Nelson-Aalen, Cox PH, and parametric AFT survival models.
- \*\*`G13` ([`NAG_G13`](sig/NAG_G13.md), [`NagG13`](str/NagG13.md)):\*\* ACF/PACF, ARIMA, pre-whitening, transfer
  functions, periodogram, VARMA, QR square-root Kalman, EKF, UKF, particle
  filtering, GARCH/CCC/BEKK, inhomogeneous EMA, and PELT/BinSeg changepoints.
- \*\*`G22` ([`NAG_G22`](sig/NAG_G22.md), [`NagG22`](str/NagG22.md)):\*\* Pure immutable formula and incremental
  design-matrix handles feeding `Regression`, `Glm`, and `MixedEffects`.

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`NAG_G01`](sig/NAG_G01.md) | NAG Mark 31.1 Chapter `G01` compatibility facade: univariate summaries, quantiles, univariate/bivariate/multivariate Normal and Student-t CDFs, Studentized range, exact KS/AD distributions, Grubbs, and exact DW. |
| [`NAG_G02`](sig/NAG_G02.md) | NAG Mark 31.1 Chapter `G02` compatibility facade: nearest correlation matrices, Pearson/partial/MCD correlation, OLS/GLM/robust/quantile/Ridge/ LARS/PLS/PCR regression, and stepwise/best-subsets selection. |
| [`NAG_G03`](sig/NAG_G03.md) | NAG Mark 31.1 Chapter `G03` compatibility facade: PCA, MANOVA, CCA, factor analysis and rotations, Procrustes, LDA/QDA, Hotelling `T^2`, Box's M, correspondence analysis, hierarchical/K-Means/GMM clustering, and MDS. |
| [`NAG_G04`](sig/NAG_G04.md) | NAG Mark 31.1 Chapter `G04` compatibility facade: Latin squares, MOLS, split-plot and BIBD ANOVA, fractional factorials, CCD/Box-Behnken, Fedorov D-optimal designs, multiple comparisons, and linear contrasts. |
| [`NAG_G05`](sig/NAG_G05.md) | NAG Mark 31.1 Chapter `G05` compatibility facade with pure immutable PRNG and QMC handles (`RandomEngine.state`, `Qmc.state`), distribution and copula samplers, dyadic Brownian bridges, GBM/OU/CIR, 1D/2D circulant-embedding Gaussian random fields and fBm, and ARMA/VARMA/GARCH simulation. |
| [`NAG_G07`](sig/NAG_G07.md) | NAG Mark 31.1 Chapter `G07` compatibility facade: censored and grouped univariate Normal, Weibull, and GPD MLE with profile CIs, Huber Proposal-2 location/scale M-estimation, trimmed/Winsorized means, and Peirce outliers. |
| [`NAG_G08`](sig/NAG_G08.md) | NAG Mark 31.1 Chapter `G08` compatibility facade: sign, Wilcoxon, Mann-Whitney U, Cochran's Q, Mood and Siegel-Tukey scale tests, exact 1-/2-sample KS, Anderson-Darling, Kruskal-Wallis, Friedman, and runs tests. |
| [`NAG_G10`](sig/NAG_G10.md) | NAG Mark 31.1 Chapter `G10` compatibility facade: Reinsch cubic smoothing splines with GCV/df selection, 1D kernel density estimation, Tukey compound running medians, and weighted PAVA isotonic regression. |
| [`NAG_G11`](sig/NAG_G11.md) | NAG Mark 31.1 Chapter `G11` compatibility facade: multi-way contingency tables, cross-tabulation, marginalization, Deming-Stephan IPF log-linear models, chi-square tests, and binary/ordered probit. |
| [`NAG_G12`](sig/NAG_G12.md) | NAG Mark 31.1 Chapter `G12` compatibility facade: actuarial life tables, Kaplan-Meier, Nelson-Aalen, Turnbull EM, Aalen-Johansen, log-rank tests, Cox proportional hazards, Fine-Gray, and parametric AFT survival models. |
| [`NAG_G13`](sig/NAG_G13.md) | NAG Mark 31.1 Chapter `G13` compatibility facade: time series ACF/PACF, ARIMA/SARIMAX, transfer-function/ARMAX &amp; pre-whitening, spectral estimation, VARMA, QR square-root / EKF / UKF / particle filters, GARCH / CCC / BEKK, inhomogeneous EMA, and PELT / Binary Segmentation changepoint detection. |
| [`NAG_G22`](sig/NAG_G22.md) | NAG Mark 31.1 Chapter `G22` compatibility facade: pure immutable handle-based linear-model formula specification, incremental term editing, contrast configuration, and design-matrix builder feeding `Regression`, `Glm`, and `MixedEffects`. |

---

<sub>Generated by runedoc; do not edit.</sub>
