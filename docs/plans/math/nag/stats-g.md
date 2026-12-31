# Pillar 8 Roadmap: Statistics, Probability, Multivariate Analysis, Smoothing, Survival, Time Series, Simulation & Formulas (`lib/stats*`, `lib/ml` & `lib/compat/nag/stats`)

Sub-roadmap of [../nag.md](../nag.md) (`P8`). Brings Rune's pure-SML
statistical ecosystem (**`lib/stats/core`**, shared **`lib/stats/multivar`**,
and **`lib/stats`**, with **`lib/ml`** cleanly reusing `lib/stats/multivar`
and `lib/random/Qmc` with zero duplicated kernels) to complete NAG Mark 31.1
parity across all **12** statistical chapters: **`G01`-`G05`**, **`G07`**,
**`G08`**, **`G10`-`G13`**, and **`G22`**, paired with **`lib/compat/nag/stats`**.

Depends on: **Pillar 0** (`RandomEngine`, `Qmc`, `Rank`, `lib/stats/multivar`
foundation), **Pillar 1** (`Special` `S14`/`S15` inverses, `Integrate`),
**Pillar 2** (`Lapack` GSVD/ordered-Schur), **Pillar 4** (`BSplineFit`), and
**Pillar 7** (`OptLp`/`OptQp` where constrained statistical estimation benefits).

---

## NAG Mark 31.1 Chapter Coverage Ledger (`12` Chapters)

| Ch | NAG Mark 31.1 Scope | Existing Rune Baseline | Gaps Closed in Pillar 8 | Target Library | `lib/compat/nag/stats` |
|---|---|---|---|---|---|
| `G01` | Summary stats, moments, quantiles, ECDF, univariate & **bivariate/multivariate Normal & Student-$t$ CDF**, noncentral dists, Studentized range, Grubbs, exact DW | `stats/core` (`Stats`, `Dist`), `StatsDist` (32 univariate + 9 MV PDF/sample + 5 copulas) | **Bivariate Normal (`g01ha`)** & **Genz QMC Multivariate Normal / Student-$t$ rectangle CDF (`g01hb`/`g01hc`)**, public **Studentized range / KS / AD** dists, Grubbs test, Imhof/Pan exact Durbin-Watson p-value | `lib/stats/core`, `lib/stats` | `NagG01` |
| `G02` | Correlation (Pearson/Spearman/Kendall/**partial/robust**), **Nearest Correlation Matrix (`g02a*`)**, OLS/WLS/**stepwise/best-subsets**, robust M/MM, GLM, **Ridge/LARS/LASSO**, Quantile, **PLS/PCR**, Linear Mixed Models | `Regression`, `Glm`, `MixedEffects`, `MlLinear` | Complete **`g02a*` Nearest Correlation** (weighted, eigenvalue-bounded `g02aj`, fixed-rank `g02ak`, target `g02ap`), partial/MCD robust correlation, Furnival-Wilson **stepwise/best-subsets**, **PLS (NIPALS/SIMPLS) & PCR**, unified Ridge/Lasso/LARS in `stats/multivar` | `lib/stats/multivar`, `lib/stats` | `NagG02` |
| `G03` | PCA, **CCA**, Factor Analysis, **Factor Rotations** (Varimax/Quartimax/Equamax/Promax/Oblimin), **Procrustes**, Hierarchical & K-Means clustering, LDA/QDA, MDS, GMM, **MANOVA / Hotelling $T^2$ / Box's M**, **Correspondence Analysis** | `MlDimReduce`, `MlCluster`, `MlLinear` | Move/share PCA/FA/MDS/KMeans/Hier/GMM/LDA/QDA in `lib/stats/multivar`; complete **CCA**, **Procrustes**, all **5 factor rotations**, **MANOVA** (Wilks/Pillai/Hotelling-Lawley/Roy), **Hotelling $T^2$ / Box's M**, and **Correspondence Analysis** | `lib/stats/multivar`, `lib/stats`, `lib/ml` | `NagG03` |
| `G04` | One-way, randomized block, **Latin square**, **split-plot / BIBD / fractional factorial / CCD / Box-Behnken / D-optimal DoE**, contrasts, multiple comparisons (Tukey/Bonferroni/Newman-Keuls/Duncan), dummy vars | `HypothesisTest` (1-way, factorial, RM ANOVA, Tukey) | **Design of Experiments (`DoE`)** (Latin square, split-plot, BIBD, $2^{k-p}$ fractional factorial, CCD/Box-Behnken, Fedorov D-optimal), Newman-Keuls / Duncan / Scheff\'e / contrasts, Cochran's $Q$ | `lib/stats` (`Doe`, `HypothesisTest`) | `NagG04` |
| `G05` | Base PRNGs (`g05k*`), univariate/MV dist sampling (`g05r*`-`t*`), **copula sampling (`g05q*`)**, **ARMA/VARMA/GARCH simulation (`g05p*`)**, **Brownian bridge / Wiener (`g05xa`-`xe`)**, QMC (`g05y*`), **1D/2D circulant-embedding Gaussian random fields & fBm (`g05zm`-`zt`)** | `Random`, `Dist`, `StatsDist` + Pillar 0 `RandomEngine`/`Qmc` | **`StatsSim`**: `RandomEngine`-backed distribution/copula sampling, **Brownian bridge / GBM / Ornstein-Uhlenbeck / CIR**, **1D & 2D circulant-embedding stationary Gaussian random fields & fractional Brownian motion** (over `lib/fft`), **ARMA/VARMA/GARCH path simulators** | `lib/stats` (`StatsSim`), `lib/random` | `NagG05` |
| `G07` | MLE & CIs (Normal incl. **grouped & censored**, Binomial, Poisson, Weibull, GPD), **Huber M-estimator location/scale**, **trimmed/Winsorized means**, **Peirce outlier test** | `StatsDist.mleFit`, `Stats` | Grouped/interval-censored & Type-I/II censored Normal/Weibull/GPD MLE & profile CIs, Huber Proposal-2 M-estimator, trimmed/Winsorized CIs, Peirce outlier detection | `lib/stats` | `NagG07` |
| `G08` | Sign, Wilcoxon, Mann-Whitney U (**exact small-sample**), Kruskal-Wallis, Friedman, **Mood / Siegel-Tukey**, 1-/2-sample KS (**exact**), Anderson-Darling (**exact/table**), Cochran $Q$, Runs | `HypothesisTest` (most tests present) | Exact DP small-sample MWU/Wilcoxon/KS/AD p-value tables & Marsaglia recursions, Mood & Siegel-Tukey scale tests, Cochran $Q$ | `lib/stats` (`HypothesisTest`) | `NagG08` |
| `G10` | **Reinsch cubic smoothing splines w/ GCV (`g10ab`)**, KDE, **running medians (4253H/3RSSH `g10ca`)**, **isotonic regression (PAVA `g10za`)** | `Stats.kde1d`/`loess`, `Gam` | Standalone **Reinsch cubic smoothing spline** (`smoothSpline` w/ GCV/df matching R `smooth.spline`), Tukey **running medians** (`4253H`, `3RSSH`, twice), **isotonic regression** (weighted Pool-Adjacent-Violators Algorithm) | `lib/stats` (`StatsSmooth`) | `NagG10` |
| `G11` | Multi-way contingency tables, $\chi^2$/Fisher/G-test, **log-linear models (IPF)**, **latent-variable probit** | `HypothesisTest` ($\chi^2$/G/Fisher/McNemar/CMH) | Multi-way table cross-tabulation & marginalization, Deming-Stephan **Iterative Proportional Fitting (IPF) log-linear models**, latent-variable probit/ordinal models | `lib/stats` (`Contingency`) | `NagG11` |
| `G12` | Kaplan-Meier, Nelson-Aalen, Cox PH, AFT, **actuarial life tables (`g12aa`)** | `Survival` (exceeds G12 except life tables) | Actuarial **life tables** (`lifeTable` with Greenwood SE & hazard estimates) + full `NagG12` wrappers | `lib/stats` (`Survival`) | `NagG12` |
| `G13` | Differencing, ACF/PACF, seasonal ARIMA, exponential smoothing, **transfer functions & pre-whitening (`g13b*`)**, spectral w/ lag/Daniell windows, **multivariate VARMA (`g13d*`)**, **square-root Kalman + EKF/UKF/Particle Filter (`g13e*`)**, **GARCH/GJR/AGARCH/BEKK/CCC (`g13f*`)**, **inhomogeneous EMA (`g13me`/`mf`)**, **changepoint detection PELT & BinSeg (`g13na`/`nd`)** | `TimeSeries` (ARIMA/ETS/VAR/univariate GARCH/DCC), `StateSpace` (Joseph Kalman) | **Multivariate VARMA** (exact likelihood via state space), **Transfer-function / ARMAX** + pre-whitening, **Square-root (QR) Kalman**, **EKF / UKF / Bootstrap Particle Filter**, **BEKK & CCC-GARCH**, **inhomogeneous time series iterated EMA**, **PELT ($O(n)$ exact penalized changepoints)** & **Binary Segmentation** | `lib/stats` (`TimeSeries`, `StateSpace`, `Changepoint`) | `NagG13` |
| `G22` | Handle-based R/Wilkinson linear model formula builder & submodel/design-matrix generator (`g22ya`, `g22za*`) | `StatsFormula` | Immutable handle-based **formula specification & incremental design-matrix builder** (`FormulaHandle`) over `StatsFormula` feeding `Regression`/`Glm`/`MixedEffects` | `lib/stats` (`StatsFormula`) | `NagG22` |

---

## Acyclic `library.build` Blueprint

```text
lib/stats/multivar/library.build:
  requires collections random tensor sparse math/algebra math/float stats/core end
  exports (signature STATS_MULTIVAR, structure StatsMultivar,
           signature STATS_DISCRIM, structure StatsDiscrim,
           signature STATS_CLUSTER, structure StatsCluster)
  (* Zero duplication: BOTH lib/stats and lib/ml depend on lib/stats/multivar *)

lib/stats/library.build:
  requires collections random pretty pretty/repl tensor sparse math/algebra math/float fft stats/core stats/multivar autograd end
  exports (... StatsMultivar re-export/bridge, Doe, StatsSim, StatsSmooth,
           Contingency, Changepoint, ...)

lib/ml/library.build:
  requires collections random pretty pretty/repl tensor sparse math/algebra math/float stats/core stats/multivar end
  (* MlDimReduce, MlCluster, MlLinear delegate shared kernels to stats/multivar; MlHpo delegates Sobol to lib/random/Qmc *)

lib/compat/nag/stats/library.build:
  requires collections random math/algebra math/float tensor sparse fft stats/core stats/multivar stats end
  exports (signature NAG_G01, structure NagG01, ...,
           signature NAG_G05, structure NagG05,
           signature NAG_G07, structure NagG07,
           signature NAG_G08, structure NagG08,
           signature NAG_G10, structure NagG10, ...,
           signature NAG_G13, structure NagG13,
           signature NAG_G22, structure NagG22)
```

---

## Algorithmic Specifications by Subsystem

### 1. Multivariate Probabilities & Statistical Tests (`G01`, `G07`, `G08`, `G11`, `G12`)
- **Bivariate & Multivariate Normal / Student-$t$ CDF (`g01ha`/`hb`/`hc`):**
  Drezner-Wesolowsky / Genz (2004) Gauss-Legendre algorithm for exact bivariate
  Normal (`<= 1e-14` accuracy); **Genz (1992/1999) Cholesky variable-reordering
  + randomized QMC (`lib/random/Qmc` Sobol/Korobov lattice rule)** for
  $d$-dimensional Normal & Student-$t$ rectangle probabilities with certified
  standard error estimate!
- **Exact Durbin-Watson & Special Distributions:** Imhof / Pan characteristic-
  function quadrature (`lib/math/float/Integrate`) for exact Durbin-Watson
  tail probabilities; Copenhaver-Holland quadrature for Studentized range
  (Tukey $q$); Marsaglia exact $K_n$ recursion for Kolmogorov-Smirnov &
  Marsaglia-Marsaglia exact Anderson-Darling.
- **Univariate Robust/Censored Estimation (`G07`):** EM / Newton-Raphson MLE
  for Type-I/II right/left/interval-censored & grouped Normal, Weibull, and GPD;
  Huber Proposal-2 simultaneous location/scale M-estimator.
- **Log-Linear & Probit Contingency (`G11`):** Hierarchical interaction-graph
  Deming-Stephan IPF (`loglin`) with exact residual deviance & df, plus latent-
  variable probit estimation.

### 2. Shared Multivariate Core, Nearest Correlation & Regression (`G02`, `G03`, `G04`, `G22`)
- **Nearest Correlation Matrix (`g02aa`/`ab`/`aj`/`ak`/`ap`):**
  **Qi-Sun (2006) quadratically convergent semismooth Newton** method with
  weighted Frobenius norm, minimum eigenvalue floor $\delta > 0$ (`g02aj`),
  factor-structure fixed rank (`g02ak`, Borsdorf-Higham), and elementwise
  target fixing (`g02ap`).
- **Multivariate Inference (`lib/stats/multivar` & `lib/stats`):**
  SVD-stabilized **CCA** with Bartlett/Rao $F$-tests; **MANOVA** (Wilks'
  $\Lambda$, Pillai's trace, Hotelling-Lawley trace, Roy's largest root);
  **Hotelling's two-sample $T^2$** & **Box's $M$** covariance homogeneity;
  **Procrustes**; Kaiser **Varimax/Quartimax/Equamax**, **Promax**, and
  Jennrich-Sampson **Direct Oblimin**; **Correspondence Analysis**; **PLS
  (NIPALS/SIMPLS) & PCR**; and Furnival-Wilson leaps-and-bounds **best-subsets
  / stepwise** regression.
- **Design of Experiments (`Doe`, `G04`):** Orthogonal Latin squares, split-plot
  strata ANOVA, Balanced Incomplete Block Designs (BIBD), $2^{k-p}$ fractional
  factorials (defining-relation aliasing), Central Composite / Box-Behnken
  response-surface designs, and Fedorov coordinate-exchange **D-optimal** design.

### 3. Stochastic Simulation, Smoothing & Advanced Time Series (`G05`, `G10`, `G13`)
- **Stochastic Process & Random Field Simulation (`StatsSim`, `G05`):**
  Exact **Brownian bridge** construction (dyadic bisection for QMC variance
  reduction!), correlated multi-asset GBM/OU/CIR, **Dietrich-Newsam / Wood-Chan
  1D & 2D circulant embedding** (over `lib/fft/Fft`) for exact stationary
  Gaussian random fields (Mat\'ern, squared-exponential, power-law) and
  **fractional Brownian motion (fBm)** ($H \in (0, 1)$), plus ARMA/VARMA/GARCH
  simulators driven by `RandomEngine.state` or `Qmc.state`.
- **Statistical Smoothing (`StatsSmooth`, `G10`):**
  Reinsch $O(n)$ banded-Cholesky **cubic smoothing spline** with exact GCV /
  effective-df selection (`smoothSpline`), Tukey compound running medians
  (`4253H`, `3RSSH`, `twice`), and weighted **PAVA isotonic regression**.
- **Advanced Time Series & Changepoints (`TimeSeries`, `StateSpace`, `Changepoint`, `G13`):**
  - **Multivariate VARMA ($p, q$):** Exact Gaussian log-likelihood via diffuse
    state-space Kalman filter + L-BFGS / EM estimation and multi-step forecasts.
  - **Nonlinear & Square-Root Filtering (`StateSpace`):** **QR Square-Root
    Kalman** (`g13ea`-`ef`, guaranteed PSD covariance), **Extended Kalman
    Filter (EKF)**, **Unscented Kalman Filter (UKF)** (Merwe scaled sigma
    points), and **Sequential Importance Resampling (Particle Filter)** with
    systematic resampling & explicit `Random.gen`.
  - **Volatility & Inhomogeneous Series:** **BEKK** and **CCC** multivariate
    GARCH, transfer-function ARMAX + pre-whitening (`g13b*`), and M\"uller
    **inhomogeneous iterated EMA / volatility** (`g13me`/`mf`).
  - **Changepoint Detection (`Changepoint`, `g13na`/`nd`):** Killick-Fearnhead-
    Eckley **$O(n)$ exact PELT** (Pruned Exact Linear Time) and Binary
    Segmentation under Normal mean, Normal variance, Normal mean+variance,
    Poisson, and Exponential cost functions with BIC/AIC/MBIC/custom penalties.

---

## Vertical-Slice Verification Matrix & 16 MiB Bomb Bounds

- **Oracles (`nagconf --only p8`):**
  - **R 4.3.3** (`stats`, `MASS`, `Matrix`, `mgcv`, `nlme`, `survival`,
    `splines`, `cluster`, `KernSmooth`) -- direct differential comparison for
    G01-G13 & G22 (`aov`, `prcomp`, `factanal`, `cancor`, `cmdscale`, `manova`,
    `smooth.spline`, `isoreg`, `runmed`, `loglin`, `arima`, `KalmanLike`,
    `survfit`, `coxph`, `model.matrix`).
  - **Python** (`SciPy.stats`, `scikit-learn` PCA/KMeans/GMM/LARS/Ridge/Lasso).
  - **NIST StRD** committed offline fixtures (univariate summary, ANOVA, linear
    & nonlinear regression certified to 10-15 significant digits!).
  - Self-verifiers: Qi-Sun correlation matrix PSD + unit-diagonal + KKT check,
    Genz MV CDF symmetry/orthant sums, circulant-embedding empirical covariance
    match, and PELT exact dynamic-programming equivalence against $O(n^2)$
    Optimal Partitioning on small $n$.
- **16 MiB Fixed-Heap Bombs:** High-dim MV CDF / excessive VARMA lag / huge
  formula interaction explosion / huge PELT series capped cleanly by
  `StatsLimits.strict`.

---

## Milestone DAG (`P8.M0`-`P8.M8`)

| Milestone | Scope | Depends on |
|---|---|---|
| **P8.M0** | Draft and verify verbatim `*_sig.sml` headers for `lib/stats/multivar` expansions, `Doe`, `StatsSim`, `StatsSmooth`, `Contingency`, `Changepoint`, `FormulaHandle`, and `lib/compat/nag/stats` with `rune --typecheck-only` & `runedoc --lint` | `P0.M7`, `P1.M2`, `P2.M2`, `P4.M3` |
| **P8.M1** | Complete `lib/stats/multivar` (`G02`/`G03`: Qi-Sun Nearest Correlation `g02a*`, CCA, Procrustes, all 5 factor rotations, MANOVA, Hotelling $T^2$/Box's M, Correspondence Analysis, PLS/PCR, stepwise/best-subsets) and finish `lib/ml` deduplication | `P8.M0` |
| **P8.M2** | Implement `G01` extensions (bivariate Normal, Genz QMC MV Normal/Student-$t$ CDF, Studentized range/KS/AD dists, Grubbs, exact DW) and `G07`/`G08` (censored/grouped MLE, Huber M-estimator, Peirce, exact small-sample tests, Mood/Siegel-Tukey, Cochran $Q$) | `P8.M0` |
| **P8.M3** | Implement `Doe` (`G04` Latin square, split-plot, BIBD, fractional factorial, CCD/Box-Behnken, D-optimal, contrasts), `Contingency` (`G11` IPF log-linear & probit), `Survival.lifeTable` (`G12`), and `FormulaHandle` (`G22`) | `P8.M0` |
| **P8.M4** | Implement `StatsSim` (`G05` `RandomEngine`/QMC dists, copulas, Brownian bridge, circulant-embed 1D/2D GRF & fBm, ARMA/VARMA/GARCH simulation) and `StatsSmooth` (`G10` Reinsch smoothing spline w/ GCV, 4253H/3RSSH running medians, PAVA isotonic) | `P8.M0` |
| **P8.M5** | Implement `G13` extensions (VARMA, transfer functions/pre-whitening, QR square-root Kalman + EKF/UKF/Particle Filter, BEKK/CCC-GARCH, inhomogeneous EMA, `Changepoint` PELT & Binary Segmentation) | `P8.M1`, `P8.M4` |
| **P8.M6** | Implement `lib/compat/nag/stats` (`NagG01`-`NagG05`, `NagG07`, `NagG08`, `NagG10`-`NagG13`, `NagG22`) | `P8.M1`-`P8.M5` |
| **P8.M7** | Pillar 8 sign-off: `nagconf --only p8 --oracle-check` (R 4.3 + SciPy + NIST StRD), QuickCheck `props.sml`, 16 MiB bomb proofs, `make docs`, `make check-docs`, and `bin/rune-test --level milestone --changed` | `P8.M6` |
