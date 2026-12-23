# Roadmap: Pure Standard ML '97 Statistical Modeling, Econometrics, Survival, Time Series & Bayesian MCMC Stack (`lib/stats`, `lib/stats/relation`, `lib/stats/io`, `lib/stats/plot`)

**Status:** Planned (`M0`–`M22`, 2026-12-22; all twelve architectural decisions `D1`–`D12` resolved with the owner via `/grill-me`, fulfilling `CAP-A051` and the remaining statistical/quadrature items of `CAP-B108` in `docs/plans/lib/missing1.md`, plus Layer 1 mathematical unification under `docs/plans/math/math.md`).

Building on Rune's native unboxed N-dimensional tensor & BLAS/LAPACK engine (`lib/tensor`: `RealVector`/`RealArray`-backed `Tensor.f64`, cache-blocked pure-SML `Blas`, full `Lapack` QR/SVD/Cholesky/LU/`eigh`/`solve`/`slogdet`, `logsumexp`/`softmax`, `Einsum`), floating-point numerical analysis (`lib/math/float`: `Special`, `Optimize` with `brent`/`lbfgs`/`lbfgsB`/`owlqn`/`*Tensor`, `SparseLinAlg`, `Spline`, `Ode`), descriptive/continuous distribution foundation (`lib/math/stats`: `Dist`, `Stats`), witness-typed reverse-mode & higher-order automatic differentiation (`lib/autograd`: `Dual`, `TensorDual`, `Autograd`, `GradLapack`, `GradCheck`), deterministic splittable SplitMix64 PRNG (`lib/random`), Wadler–Lindig pretty printing (`lib/pretty`), columnar relational DataFrames (`lib/relation`), native vector/statistical plotting (`lib/plot`, `lib/viz`), and strict structured codecs (`lib/json`, `lib/io`, `lib/tensor/io`) — while keeping `runtime/`, `src/isa/`, all compiler-required libraries (`lib/basis`, `lib/collections`, `lib/binary`, `lib/unicode`, `lib/digest`, `lib/compiler`), all `*.plan` build plans, and [libhosts.sml](../../../tests/runner/libhosts.sml) **completely untouched** — this roadmap specifies **four strictly acyclic, `RuneOnly`, 100% pure-SML '97, zero-FFI (`no _prim`) libraries** in **`Area: Mathematics, time, and finance`** together with targeted **`M1` mathematical unifications across `lib/math/float`, `lib/math/stats`, and `lib/autograd`**:

1. **Lower-Layer Mathematical Unifications (`M1`, all `RuneOnly`, zero `rune.plan` / bootstrap churn):**
   - **`lib/math/float`:** Extend `Special` with `trigamma`, `polygamma`, `erfcx`, `logNdtr`, `log1mexp`, `log1pexp`, `logit`, `expit`, `owensT`, `besselI`, and `besselK`; add `Integrate` (adaptive Gauss–Kronrod 15/21-point `quad` on finite/semi-infinite/infinite intervals + Gauss–Hermite, Gauss–Laguerre, and Gauss–Legendre quadrature nodes/weights); and add reusable sparse SPD Cholesky factorization with exact `logDet` (`factorSparseSpd`, `solveFactor`, `logDetFactor`) to `SparseLinAlg` for `lme4`-style profiled mixed-effects likelihoods.
   - **`lib/math/stats`:** Add `lib/random` (`requires collections random math/float`) to keep `lib/math/stats` lean and acyclic for all 8 existing dependents (`plot`, `finance`, `bio`, `cube`, `formula`, `ml*`), while adding univariate discrete probability distributions (`Bernoulli`, `Binomial`, `Poisson`, `Geometric`, `NegativeBinomial`, `Hypergeometric`, `DiscreteUniform`, `Categorical`), additional univariate continuous families (`Cauchy`, `Laplace`, `Logistic`, `Pareto`, `HalfNormal`, `HalfCauchy`, `HalfStudentT`, `InverseGamma`, `InverseGaussian`, `Gumbel`), deterministic `sample`/`sampleN` over `Random.gen`, and tail-accurate `logCdf`/`logSf`.
   - **`lib/autograd`:** Add differentiable special-function primitives (`lgamma`, `digamma`, `lbeta`, `erfc`, `logit`, `logNdtr`) with exact first- and higher-order adjoints so every continuous, discrete-parameter, and multivariate Bayesian `LogProb` differentiates seamlessly with zero ad-hoc boilerplate.
2. **Pure-Numeric Statistical Modeling, Econometrics, Time Series & Bayesian MCMC Core (`lib/stats` — `24` sealed demand-loaded modules + internal `stats_fft`, zero DB, zero JSON, zero XML, zero graphics):**
   - **Foundations, Benchmarks & Extended Distributions (`StatsError`, `StatsDataset`, `StatsDist`, `Bijector`, `LogProb`, `StatsFormula`):** Structured `StatsError` codes and DoS resource `limits`; embedded certified benchmarks (NIST StRD `Norris`/`Pontius`/`Longley`/`Filip`/`Wampler1`/`AtmWtAg`, Anscombe, Lung/Veteran survival, AirPassengers/Nile, Eight Schools/Radon); extended univariate & noncentral families (`NoncentralChiSquare`, `NoncentralT`, `NoncentralF`, `BetaBinomial`, `ZeroInflatedPoisson`, `ZeroInflatedNegBin`, `GEV`, `GPD`, `SkewNormal`, `VonMises`, `LogLogistic`, `BetaPrime`), `Truncated`/`Censored`/`Mixture` combinators, `entropy`/`klDivergence`/`mleFit`/`momFit`, full multivariate families (`MvNormal`, `MvStudentT`, `Dirichlet`, `Multinomial`, `DirichletMultinomial`, `Wishart`, `InvWishart`, `LkjCholesky`, `MatrixNormal`), Copulas (`Gaussian`, `StudentT`, `Clayton`, `Gumbel`, `Frank`), unconstrained `Bijector` transforms with exact `logAbsDetJacobian`, differentiable `Autograd` `LogProb`, and R/Wilkinson/Patsy/`lme4`/`survival` `StatsFormula` AST, parser, contrast coding, and spline basis builders.
   - **Hypothesis Testing, Resampling & Power Analysis (`HypothesisTest`, `Resample`, `Power`):** Full parametric tests (1/2/paired Student & Welch $t$, $z$, 1-way/Welch/factorial Type I–III/repeated-measures ANOVA + Tukey HSD/Dunnett/Games–Howell, $F$/Levene/Brown–Forsythe/Bartlett/Fligner–Killeen, proportion & Clopper–Pearson/Wilson/Agresti–Coull CIs, Pearson/Spearman/Kendall $\tau_b$/$\tau_c$), contingency & GoF ($\chi^2$ + Yates/MC, $G$-test, exact Fisher $2 \times 2$ & Freeman–Halton $r \times c$, McNemar, Cochran–Mantel–Haenszel, Shapiro–Wilk, Anderson–Darling, Jarque–Bera, D'Agostino–Pearson, Lilliefors, exact 1- & 2-sample KS, Cramér–von Mises), non-parametric (Mann–Whitney U w/ Hodges–Lehmann CI, Wilcoxon signed-rank, Kruskal–Wallis + Dunn, Friedman, Sign, Runs, Mood's median), 8 multiple-testing corrections (Bonferroni, Holm, Hochberg, Hommel, Šidák, BH, BY, Storey $q$), Bootstrap (percentile/basic/studentized/**BCa**, block & parametric), Jackknife, Permutation tests, effect sizes, and exact noncentral Power/Sample-Size solvers.
   - **Inferential Regression, GLMs, Discrete Choice, Robust/Quantile & GAMs (`Regression`, `Glm`, `Gam`):** OLS/WLS/GLS/FGLS with classical and sandwich covariances (`HC0`–`HC4`, Newey–West HAC, 1- & 2-way Cluster-robust, Driscoll–Kraay), full diagnostics (VIF, Cook's $D$, DFFITS/DFBETAS, leverage, Breusch–Pagan, White, RESET, Durbin–Watson, Breusch–Godfrey, linear Wald/$F$); full GLMs via IRLS/MLE (`Gaussian`, `Binomial`, `QuasiBinomial`, `Poisson`, `QuasiPoisson`, `NegativeBinomial` unknown $\theta$, `Gamma`, `InverseGaussian`, `Tweedie`, `Beta`, `ZeroInflated`/`Hurdle`), all links, profile-LR CIs, marginal effects (AME/MEM), Multinomial/Ordinal Logit–Probit, Tobit, Heckman 2-step & MLE; Robust M/MM-estimators; Inferential Quantile Regression (Portnoy–Koenker Frisch–Newton IPM + CIs); and penalized spline GAMs (B-spline, natural, thin-plate & tensor smooths with GCV/REML selection).
   - **Mixed-Effects, Panel Econometrics & Causal Inference (`MixedEffects`, `Econometrics`, `Causal`):** Bates–Mächler–Bolker–Walker (`lme4`) sparse-Cholesky profiled REML/ML `lmer` (nested & crossed random intercepts/slopes, unstructured/diagonal/CS/AR(1) covariance, BLUPs, ICC, Satterthwaite & Kenward–Roger df, LRT & parametric bootstrap), Laplace & AGHQ `glmer`, GEE (Independence/Exchangeable/AR(1)/Unstructured + Liang–Zeger SEs + QIC); IV (`2SLS`, `LIML`, `Fuller`, 2-step & CUE `GMM`, Hansen $J$, weak-IV Cragg–Donald/Kleibergen–Paap, Hausman), `SUR`/`3SLS`, Panel (`FE` incl. high-dimensional multi-way FE absorption, `RE` Swamy–Arora/Nerlove, `FD`, `Between`, Mundlak, Hausman, Arellano–Bond dynamic panel); and Causal Inference (`DiD` $2 \times 2$, event study, staggered Callaway–Sant'Anna, Propensity Matching/`IPW`/Doubly-Robust `AIPW`, sharp & fuzzy local-linear `RDD` with IK/CCT bandwidth + McCrary test, and `SyntheticControl`).
   - **Survival & Reliability Analysis (`Survival`):** Full `r-cran-survival` / `lifelines` parity: Kaplan–Meier (right-censoring, left-truncation, Greenwood & log-log CIs, median, RMST), Nelson–Aalen, Turnbull EM (interval-censored), Aalen–Johansen competing-risks CIF; Log-rank, Peto–Peto, Gehan–Wilcoxon, Tarone–Ware, Fleming–Harrington $G^\rho$ (stratified/multi-group), Gray's test; Cox PH (Breslow/Efron/Exact ties, `(start, stop, event)` time-varying covariates, stratification, L2 ridge, Schoenfeld/Martingale/Deviance/score residuals, Grambsch–Therneau `coxZph`, Harrell's & Uno's $C$-index, Breslow baseline hazard), Fine–Gray competing risks; and Parametric AFT (`Weibull`, `Exponential`, `LogNormal`, `LogLogistic`, `GeneralizedGamma`) + shared Gamma frailty.
   - **State-Space Models, Time Series & Volatility Econometrics (`StateSpace`, `TimeSeries`):** Joseph-stabilized Kalman filter (exact missing-`NaN` handling, diffuse init), RTS & Durbin–Koopman simulation smoothers, Structural Time Series, Hamilton Markov-Switching; ACF/PACF/CCF, Ljung–Box, ADF/KPSS/Phillips–Perron/Zivot–Andrews, Granger causality, Classical & Cleveland STL decomposition, HP filter, periodogram/Welch PSD (via internal binary64 Cooley–Tukey/Bluestein `stats_fft`); exact Kalman MLE `ARMA`/`ARIMA`/`SARIMAX` + Hyndman–Khandakar `autoArima`, `ETS` Holt–Winters state-space; `VAR`/`VARX`, `SVAR` (short-run Cholesky & long-run Blanchard–Quah), `IRF` (w/ bootstrap CIs), `FEVD`, Johansen cointegration & `VECM`; and `ARCH`/`GARCH`/`EGARCH`/`GJR-GARCH`/`APARCH` (Normal, Student-$t$, Skew-$t$, GED + Bollerslev–Wooldridge QML SEs), `DCC-GARCH`, and Engle ARCH-LM.
   - **Bayesian Inference, MCMC Samplers, Variational Inference & Diagnostics (`BayesModel`, `Mcmc`, `Bayesian`, `McmcDiag`):** Composable `BayesModel` DSL (named parameters, automatic `Bijector` unconstrained transforms + `lib/autograd` + optional analytic `(logp, grad)` + `brms`-style `bayesGlm`/`bayesLmer`); **NUTS** (Hoffman–Gelman + Betancourt multinomial trajectory, Stan 3-stage windowed dual-averaging + dense/diagonal Welford mass matrix), **HMC**, **Adaptive MH** & **Metropolis-within-Gibbs** (discrete params), **Neal Slice**, **Goodman–Weare Ensemble (`emcee`)**, **Tempered SMC**; **MAP/Laplace** (`Optimize.lbfgsTensor` + `Autograd.hessian`), **Mean-Field & Full-Rank ADVI** (reparameterized ELBO + PSIS-$\hat{k}$), **Conjugate Analytic Families**; and ArviZ/Stan diagnostics (`InferenceData`, Vehtari 2021 rank-normalized split-$\hat{R}$, Bulk/Tail-ESS via Geyer FFT, MCSE, E-BFMI, Geweke/Heidelberger–Welch, HDI/ETI, **PSIS-LOO-CV** w/ Pareto $\hat{k}$, **WAIC**, **Bridge Sampling** Bayes factors, PPC, and **SBC**).
   - **Publication Tables & REPL Integration (`StatsPretty`, `StatsRepl`):** `Pretty.doc` tables, Stargazer/`modelsummary`-style side-by-side multi-model regression tables in ASCII, Markdown, LaTeX (`\begin{tabular}`), and HTML, plus automatic `Compiler.addPrettyPrinter` hooks in `REPL_LIBS`.
3. **Relational DataFrame & Formula Bridge (`lib/stats/relation` — `1` sealed demand-loaded module):**
   - `StatsRel`: Materializes `StatsFormula` over `Rel.t` (`modelMatrix`, `mixedModelData`, `survivalData`, `timeSeriesColumn` over `CalendarSeries`/ordered columns, `DropNa`/`FailNa`), and provides `broom`-style `tidy`, `glance`, and `augment` returning typed `Rel.t` tables for every fitted model and `InferenceData`.
4. **Model Persistence & Bayesian Interchange (`lib/stats/io` — `3` sealed demand-loaded modules):**
   - `StatsPersist` (bomb-bounded versioned `.rstat` JSON + `.safetensors`/binary fitted-model persistence), `StatsStanCsv` (streaming CmdStan-compatible CSV draws reader/writer with `#` metadata comments for interop with ArviZ/`bayesplot`/`posterior`), and `StatsArvizJson` (ArviZ-compatible `InferenceData` JSON + `.npz` codec over `lib/json` & `lib/tensor/io`).
5. **Statistical & Bayesian Diagnostic Visualizations (`lib/stats/plot` — `2` sealed demand-loaded modules):**
   - `StatsPlotTheme` and `StatsPlot` over `lib/plot` and `lib/viz`: 4-panel regression diagnostics (residuals vs fitted, Q-Q, scale-location, leverage + Cook's $D$), coefficient & random-effect caterpillar/forest plots, Kaplan–Meier & competing-risks CIF curves with risk tables & log-rank $p$, ACF/PACF correlograms, STL decomposition panels, forecast fan charts, VAR IRF grids, and ArviZ/`bayesplot` posterior figures (traceplots, rank histograms, density/ridge/HDI forest, divergence pair plots, energy BFMI, PPC overlays, PSIS-LOO Pareto-$\hat{k}$ plots).
6. **Explicit Non-Goals (Clean Boundaries with Adjacent `missing1.md` Part A Libraries):**
   - **Predictive classical ML** (CART/RF/GBDT, SVM SMO, k-NN, clustering, manifold t-SNE/UMAP, conformal prediction, TreeSHAP) belongs exclusively to **`lib/ml`** (`CAP-A055`).
   - **Deep learning layers, ONNX & LLM inference** belong exclusively to **`lib/nn`** (`CAP-A056`).
   - **General-purpose ND FFT/DCT/signal-processing APIs** belong to **`lib/fft`** (`CAP-A049`); `lib/stats` keeps a small internal `stats_fft.sml` helper swappable onto `lib/fft` later.
   - **Large-scale sparse iterative/direct solver suites (SuiteSparse/ARPACK)** belong to **`lib/sparse`** (`CAP-A050`); `lib/stats` reuses and minimally extends `lib/math/float`'s `SparseLinAlg`.
   - **C/C++ FFI shims** (`libgretl`, `libapophenia`, `CmdStan` C++ binary) and **non-Rune SML '97 host compilers** (`MLton`, `Poly/ML`, `SML/NJ`, `MLKit`) are outside scope (`lib/stats*` are 100% pure SML and `RuneOnly`).

---

## Critical Review of `missing1.md` (`CAP-A051` & `CAP-B108`) & Ecosystem Alignment

Reviewing `CAP-A051` (`lib/stats`) and `CAP-B108` (`lib/math`) in `docs/plans/lib/missing1.md` against the current Rune codebase (where `lib/math` has since been split into `lib/math/float` and `lib/math/stats`, and `lib/tensor`, `lib/autograd`, `lib/nn`, and `lib/ml` are now implemented) surfaced six architectural tensions that this roadmap resolves cleanly:

1. **Coexisting Acyclically with Existing `lib/math/stats` (`D1`):** When `missing1.md` was drafted on 2026-12-20, `lib/math` was monolithic; during `docs/plans/math/pari.md`, `Dist` and `Stats` were split into `lib/math/stats`, which is now required by **8 libraries** (`plot`, `finance`, `bio`, `cube`, `formula`, `ml`, `ml/io`, `ml/relation`, `ml/plot`). Crucially, `lib/plot` depends on `lib/math/stats`. Keeping `lib/math/stats` as a lean zero-`autograd`/zero-`relation`/zero-`plot` lower layer and building the full modeling/econometrics/Bayesian stack at **`lib/stats`** (with companions `lib/stats/relation`, `lib/stats/io`, `lib/stats/plot`) preserves complete acyclicity (`lib/plot` sits below `lib/stats/plot`, while `lib/math/stats` sits below both!) and avoids pulling `autograd`/`relation`/`json`/`plot` into `plot`, `finance`, `bio`, `cube`, `formula`, and `ml`.
2. **Closing `CAP-B108` Lower-Layer Gaps Without Duplication (`D2`):** `CAP-B108` flagged missing discrete distributions (Binomial, Poisson, NegativeBinomial, Hypergeometric, Multinomial) and missing binary64 numerical quadrature (`quad`) in `lib/math`. Meanwhile `lib/autograd` lacks `lgamma`/`digamma`/`lbeta`/`erfc`/`logit`/`logNdtr`, and `SparseLinAlg` lacks a reusable SPD Cholesky factor with `logDet`. Performing a clean `M1` unification across those three `RuneOnly` lower layers eliminates all duplication across `lib/math/float`, `lib/math/stats`, `lib/autograd`, `lib/stats`, `lib/finance`, `lib/bio`, and `lib/ml` with zero compiler/`*.plan`/bootstrap churn.
3. **Separating Heavy Companions Out of Pure-Numeric `lib/stats` (`D1`, `D11`):** `missing1.md` listed `relation` directly in `lib/stats`'s `requires`. However, `lib/relation` pulls `sqlite`, `csv`, `json`, `calendar`, and `io`. Isolating `lib/stats/relation`, `lib/stats/io`, and `lib/stats/plot` mirrors `lib/ml/*`, keeping `lib/stats` pure-numeric (`collections random unicode pretty tensor math/float math/stats autograd`), so downstream scientific/finance callers (`lib/finance` GARCH/Bayesian calibration, `lib/bio` survival/GWAS) never pay for SQLite, JSON, or graphics.
4. **Independence from Unbuilt `lib/fft` (`CAP-A049`) (`D9`):** Fast $O(N \log N)$ ACF, periodogram/Welch spectral density, and Vehtari/Geyer MCMC autocorrelation ESS require binary64 FFT, whereas `lib/fft` is not yet built (only arbitrary-precision `ComplexBall` FFT exists in `lib/math/poly`). An internal, unexported pure-SML Cooley–Tukey radix-2 + Bluestein `stats_fft.sml` delivers exact $O(N \log N)$ transforms immediately with zero external dependency and drops out cleanly once `lib/fft` lands.
5. **Dual-Layer SML '97 Modeling API vs. Stringly-Typed R/Python Formulas (`D4`):** Rather than forcing pure-numeric users through string formulas or forcing tabular analysts to assemble contrast and interaction matrices by hand, every estimator exposes a direct statically-typed `Tensor.f64`/record API inside `lib/stats`, complemented by a parsed Wilkinson/R/`lme4`/`survival` `StatsFormula` AST in `lib/stats` and full `Rel.t` `modelMatrix` + `broom`-style `tidy`/`glance`/`augment` in `lib/stats/relation`.
6. **Live Multi-Engine Verification Ready Locally (`D12`):** Unlike libraries requiring external packages not present on the workstation, this machine already has **R 4.3.3** (`stats`, `MASS`, `nlme`, `mgcv`, `survival` 3.5-8, `boot` 1.3-30, `splines`, `KernSmooth`) and **Python 3** (`NumPy 1.26.4`, `SciPy 1.11.4`, `scikit-learn 1.4.1`) installed, enabling immediate live Tier-2 differential verification in `bin/rune-external statsconf` alongside offline Tier-1 NIST StRD / conjugate / KKT / SBC certificates and auto-detected Tier-3 `statsmodels`/`lme4`/`arch`/`lifelines`/`arviz`/`cmdstan`.

---

## Owner-Confirmed Architectural Decisions (`D1`–`D12`)

| ID | Branch | Confirmed Decision |
|---|---|---|
| **D1** | **Package topology & `lib/math/stats`** | Keep lean `lib/math/stats` as lower layer + new pure-numeric **`lib/stats`** core + companion **`lib/stats/relation`**, **`lib/stats/io`**, and **`lib/stats/plot`** (100% pure SML '97, zero FFI, `RuneOnly`, acyclic with `lib/plot`, mirroring `lib/ml*`). |
| **D2** | **Lower-layer `M1` unifications** | Broad `M1` unification across three `RuneOnly` lower layers: `lib/math/float` (`Special` `trigamma`/`polygamma`/`erfcx`/`logNdtr`/`log1mexp`/`log1pexp`/`logit`/`expit`/`owensT`/`besselI`/`besselK`, `Integrate` Gauss–Kronrod/Gauss–Hermite/Gauss–Laguerre/Gauss–Legendre, `SparseLinAlg` reusable SPD Cholesky + `logDet`), `lib/math/stats` (univariate discrete families + extra continuous families + `sample`/`sampleN`/`logCdf`/`logSf` via `lib/random`), and `lib/autograd` (differentiable `lgamma`/`digamma`/`lbeta`/`erfc`/`logit`/`logNdtr`). |
| **D3** | **Distributions, multivariate, copulas & `LogProb`** | Full distribution ecosystem: extended univariate continuous/discrete + noncentral ($t$, $F$, $\chi^2$) + `Truncated`/`Censored`/`Mixture`/MLE-MoM fit + full multivariate (`MvNormal`, `MvStudentT`, `Dirichlet`, `Multinomial`, `DirichletMultinomial`, `Wishart`, `InvWishart`, `LkjCholesky`, `MatrixNormal`) + Copulas (`Gaussian`, `StudentT`, `Clayton`, `Gumbel`, `Frank`) + full `Autograd` `LogProb` & `Bijector` library with exact `logAbsDetJacobian`. |
| **D4** | **Model specification API & Formula DSL** | Dual-layer API: typed direct `Tensor.f64`/record API in `lib/stats` + Wilkinson/R/`lme4`/`survival` formula AST, parser, contrasts (`Treatment`/`Sum`/`Helmert`/`Poly`/`Difference`), and basis builders (`poly`/`bs`/`ns`/`s`) in `lib/stats` (`StatsFormula`), paired with `Rel.t` `modelMatrix` & `broom`-style `tidy`/`glance`/`augment` in `lib/stats/relation`. |
| **D5** | **Hypothesis testing, resampling & power** | Comprehensive R `stats` + `scipy.stats` + biostat suite: parametric (1/2/paired Student & Welch $t$, $z$, 1-way/Welch/factorial Type I–III/RM ANOVA + Tukey HSD/Dunnett/Games–Howell, $F$/Levene/Brown–Forsythe/Bartlett/Fligner–Killeen, proportion & exact/Wilson/Agresti–Coull CIs, Pearson/Spearman/Kendall $\tau_b$/$\tau_c$), contingency & GoF ($\chi^2$, $G$, exact Fisher $2 \times 2$ & Freeman–Halton $r \times c$, McNemar, CMH, Shapiro–Wilk, Anderson–Darling, Jarque–Bera, D'Agostino, Lilliefors, exact 1/2-sample KS, CvM), non-parametric (Mann–Whitney w/ Hodges–Lehmann CI, Wilcoxon, Kruskal–Wallis + Dunn, Friedman, Sign, Runs, Mood), 8 multiple-testing adjustments (incl. Storey $q$), Bootstrap (incl. **BCa** & block) + Jackknife + Permutation, effect sizes, and exact noncentral Power/Sample-Size analysis. |
| **D6** | **Regression, GLMs, robust/quantile & GAMs** | Full R `stats`/`MASS`/`mgcv`/`quantreg` + `statsmodels` inferential suite: OLS/WLS/GLS/FGLS with HC0–HC4, Newey–West HAC & 1-/2-way Cluster-robust SEs + full diagnostics; full GLMs (Gaussian, Binomial/Quasi, Poisson/Quasi, NegBin unknown $\theta$, Gamma, InverseGaussian, Tweedie, Beta, Zero-Inflated/Hurdle) w/ all links, profile-LR CIs & marginal effects (AME/MEM); Multinomial/Ordinal Logit–Probit, Tobit & Heckman; Robust M/MM-estimators; Inferential Quantile Regression (Frisch–Newton IPM + CIs); and penalized spline GAMs (GCV/REML selection). |
| **D7** | **Mixed-effects, panel & causal econometrics** | Full `lme4`/GEE + micro-econometrics + causal suite: sparse-Cholesky profiled REML/ML `lmer` (nested & crossed random effects, BLUPs, Satterthwaite/Kenward–Roger df, ICC), Laplace + AGHQ `glmer`, `GEE` (Liang–Zeger SEs + QIC); IV (`2SLS`/`LIML`/`Fuller`/`GMM` + Hansen $J$ + weak-IV + Hausman), `SUR`/`3SLS`, Panel (`FE` incl. multi-way high-dim FE, `RE` Swamy–Arora, `FD`, `Between`, Mundlak, Arellano–Bond dynamic panel, Driscoll–Kraay SEs); and Causal (`DiD` incl. event-study & staggered Callaway–Sant'Anna, Matching/`IPW`/`AIPW`, sharp/fuzzy `RDD` + McCrary, and `SyntheticControl`). |
| **D8** | **Survival & reliability analysis** | Full `r-cran-survival` / `lifelines` parity: Kaplan–Meier (right-censoring, left-truncation, Greenwood & log-log CIs, median & RMST), Nelson–Aalen, Turnbull EM (interval-censored), Aalen–Johansen CIF; Log-rank/Peto–Peto/Gehan–Wilcoxon/Tarone–Ware/Fleming–Harrington $G^\rho$ + Gray's test; Cox PH (Breslow/Efron/Exact ties, `(start, stop, event)` time-varying, stratification, ridge, Schoenfeld/Martingale/Deviance/score residuals, `coxZph`, Harrell's & Uno's $C$, Breslow baseline) + Fine–Gray; Parametric AFT (`Weibull`/`Exponential`/`LogNormal`/`LogLogistic`/`GenGamma`) + shared Gamma frailty. |
| **D9** | **Time series, state-space & volatility** | Comprehensive `statsmodels.tsa` + R `forecast`/`vars`/`rugarch` suite: ACF/PACF/CCF, Ljung–Box, ADF/KPSS/PP/Zivot–Andrews, Granger, Classical & STL decomposition, HP filter, periodogram/Welch PSD (internal binary64 FFT); Kalman MLE `ARMA`/`ARIMA`/`SARIMAX` + `autoArima`, `ETS` Holt–Winters; general `StateSpace` (Joseph Kalman filter w/ `NaN`, RTS & Durbin–Koopman smoothers, Structural TS, Markov-Switching); `VAR`/`VARX`, `SVAR`, `IRF` w/ bootstrap CIs, `FEVD`, Johansen cointegration & `VECM`; `ARCH`/`GARCH`/`EGARCH`/`GJR-GARCH`/`APARCH` (Normal/Student-$t$/Skew-$t$/GED + Bollerslev–Wooldridge SEs), `DCC-GARCH`, ARCH-LM. |
| **D10** | **Bayesian inference, MCMC, VI & diagnostics** | Full Stan / PyMC / Turing / ArviZ-grade engine: `BayesModel` DSL (`Bijector` + `lib/autograd` + optional analytic `(logp, grad)` + `bayesGlm`/`bayesLmer`); NUTS (multinomial trajectory, Stan windowed dual-averaging + dense/diagonal Welford mass matrix), HMC, Adaptive MH & Metropolis-within-Gibbs (discrete params), Neal Slice, Goodman–Weare Ensemble (`emcee`), Tempered SMC; MAP/Laplace (`Autograd.hessian`), Mean-Field & Full-Rank ADVI, Conjugate analytic families; ArviZ/Stan diagnostics (`InferenceData`, Vehtari 2021 rank-normalized split-$\hat{R}$, Bulk/Tail-ESS via Geyer FFT, E-BFMI, Geweke/HW, HDI/ETI, PSIS-LOO-CV w/ Pareto $\hat{k}$, WAIC, Bridge Sampling Bayes factors, PPC, SBC). |
| **D11** | **Canonical `Area:`, companions, tables & REPL** | **`Area: Mathematics, time, and finance`** (matching `lib/math/stats`, `lib/tensor`, `lib/autograd`, `lib/finance`); `StatsPretty` (ASCII/Markdown/LaTeX/HTML Stargazer multi-model tables) & `StatsRepl` in `REPL_LIBS`; `lib/stats/relation` (`StatsFormula` over `Rel.t` + `tidy`/`glance`/`augment`), `lib/stats/io` (`.rstat`, CmdStan CSV, ArviZ JSON/`.npz`), and `lib/stats/plot` (regression/survival/TSA/`bayesplot`-ArviZ figures). |
| **D12** | **Verification, `statsconf`, bomb proof & examples** | Full 3-tier **`bin/rune-external statsconf`** (Tier 1 offline NIST StRD/conjugate/KKT/score/`gradCheck`/SBC; Tier 2 live local **R 4.3.3** `stats`/`MASS`/`nlme`/`mgcv`/`survival`/`boot` + **NumPy 1.26 / SciPy 1.11**; Tier 3 auto-detected `statsmodels`/`lme4`/`arch`/`lifelines`/`arviz`/`cmdstan`), 16 MiB `lib/stats/@bomb-bound`, `StatsDataset`, REPL transcript tests, and 8 standalone `RuneOnly` examples (`examples/stats/`). |

---

## Status & Milestone DAG (`M0`–`M22`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Owner-approved roadmap promoted to `docs/plans/lib/stats.md` | Owner `/grill-me` approval | Complete |
| **M1** | **Lower-Layer Mathematical Unifications (`lib/math/float`, `lib/math/stats`, `lib/autograd`):** `Special` (`trigamma`, `polygamma`, `erfcx`, `logNdtr`, `log1mexp`, `log1pexp`, `logit`, `expit`, `owensT`, `besselI`, `besselK`), `Integrate` (adaptive Gauss–Kronrod `quad`, Gauss–Hermite, Gauss–Laguerre, Gauss–Legendre), `SparseLinAlg` reusable SPD Cholesky factor + `logDet`; `lib/math/stats` (`requires collections random math/float`) discrete distributions + extra continuous families + `sample`/`sampleN`/`logCdf`/`logSf`; `lib/autograd` differentiable `lgamma`/`digamma`/`lbeta`/`erfc`/`logit`/`logNdtr`; update `DOCS_MATH_STATS` & `tools.sml` and re-verify all dependents | M0 | Planned |
| **M2** | **`lib/stats` Foundations, Benchmarks & Extended Distributions (`StatsError`, internal `stats_fft`, `StatsDataset`, `StatsDist`):** `lib/stats/{library.build,README.md}`, structured error codes & DoS `limits`, radix-2/Bluestein binary64 FFT helper, embedded NIST StRD/survival/TSA/Bayesian datasets & synthetic generators, extended univariate/noncentral distributions, `Truncated`/`Censored`/`Mixture`/MLE-MoM fit, full multivariate families (`MvNormal`, `MvStudentT`, `Dirichlet`, `Multinomial`, `DirichletMultinomial`, `Wishart`, `InvWishart`, `LkjCholesky`, `MatrixNormal`), and Copulas (`Gaussian`, `StudentT`, `Clayton`, `Gumbel`, `Frank`) | M1 | Planned |
| **M3** | **Differentiable Probability & Wilkinson Formula Foundations (`Bijector`, `LogProb`, `StatsFormula`):** unconstrained bijector algebra (`Identity`, `Exp`, `LowerBounded`, `UpperBounded`, `Logit`, `StickBreaking`, `Ordered`, `PositiveOrdered`, `UnitVector`, `CorrCholesky`, `CholeskyCov`, `Affine`, `Compose`, `Block`) with `Tensor.f64` & `Autograd.f64` exact `logAbsDetJacobian`; differentiable `LogProb` across all continuous/discrete-param/multivariate families; Wilkinson/R/`lme4`/`survival` `StatsFormula` AST, depth-capped parser, contrasts, orthogonal polynomials, B-spline & natural spline bases | M2 | Planned |
| **M4** | **Hypothesis Testing, Resampling & Power Analysis (`HypothesisTest`, `Resample`, `Power`):** all parametric/ANOVA/variance/proportion/correlation/contingency/GoF/non-parametric tests (incl. exact Fisher $2 \times 2$ & Freeman–Halton $r \times c$, Shapiro–Wilk, exact 1/2-sample KS, Mann–Whitney Hodges–Lehmann CI, 8 multiple-testing adjustments incl. Storey $q$); percentile/basic/studentized/**BCa**/block/parametric Bootstrap, Jackknife, Permutation tests; effect sizes & exact noncentral Power/Sample-Size solvers | M2 | Planned |
| **M5** | **Inferential Regression, Sandwich SEs, Robust & Quantile Regression (`Regression`):** rank-revealing QR/SVD OLS/WLS/GLS/FGLS, classical & sandwich covariances (`HC0`–`HC4`, Newey–West HAC, 1-/2-way Cluster, Driscoll–Kraay), full diagnostics (VIF, Cook's $D$, DFFITS/DFBETAS, BP/White, RESET, DW/BG, Wald/$F$), Robust M/MM-estimators, and Portnoy–Koenker Frisch–Newton IPM Quantile Regression (`rq`) with rank/sparsity/bootstrap CIs | M2, M3 | Planned |
| **M6** | **Generalized Linear Models, Discrete Choice & Censored Models (`Glm`):** IRLS + Fisher scoring/Newton–Raphson GLMs across all 13 families (incl. NegBin unknown $\theta$, Tweedie, Beta, Zero-Inflated & Hurdle) and all links, exposure offsets, weights, sandwich SEs, deviance/Pearson/Anscombe/quantile residuals, Wald/Score/LRT/profile-LR CIs, AIC/AICc/BIC, pseudo-$R^2$, marginal effects (AME/MEM), plus Multinomial/Ordinal Logit–Probit, Tobit, and Heckman 2-step & MLE | M5 | Planned |
| **M7** | **Penalized Spline Generalized Additive Models (`Gam`):** P-splines, cubic regression splines, natural splines, thin-plate regression splines (TPRS), tensor-product smooths, penalized IRLS (PIRLS), outer GCV/UBRE/REML smoothing-parameter selection via `Optimize.lbfgsBTensor`, effective degrees of freedom (`edf`), posterior covariance bands, and Wood smooth significance tests | M3, M6 | Planned |
| **M8** | **Mixed-Effects Models & GEE (`MixedEffects`):** Bates–Mächler–Bolker–Walker (`lme4`) sparse-Cholesky profiled REML/ML `lmer` over `SparseLinAlg.factorSparseSpd` (nested & crossed random intercepts/slopes, unstructured/diagonal/CS/AR(1) covariance, BLUPs + conditional variances, ICC, Satterthwaite & Kenward–Roger df, LRT & parametric bootstrap), Laplace & AGHQ `glmer` (over `Integrate.gaussHermite`), and `GEE` (Independence/Exchangeable/AR(1)/Unstructured + Liang–Zeger SEs + QIC) | M1, M3, M6 | Planned |
| **M9** | **Micro-Econometrics, Panel Data & Causal Inference (`Econometrics`, `Causal`):** IV (`2SLS`, `LIML`, `Fuller`, 2-step & CUE `GMM`, Hansen $J$, weak-IV Cragg–Donald/Kleibergen–Paap, Hausman), `SUR`/`3SLS`, Panel (`FE` 1-way & multi-way high-dim FE absorption, `RE` Swamy–Arora/Nerlove, `FD`, `Between`, Mundlak, Hausman, Arellano–Bond dynamic panel, Driscoll–Kraay SEs); Causal (`DiD` $2 \times 2$, event study, staggered Callaway–Sant'Anna, Propensity Matching/`IPW`/`AIPW`, sharp & fuzzy local-linear `RDD` + IK/CCT + McCrary test, `SyntheticControl`) | M5, M6 | Planned |
| **M10** | **Survival & Reliability Analysis (`Survival`):** Kaplan–Meier (right-censoring, left-truncation, Greenwood/log-log CIs, median & RMST), Nelson–Aalen, Turnbull EM (interval-censored), Aalen–Johansen competing-risks CIF; Log-rank/Peto–Peto/Gehan–Wilcoxon/Tarone–Ware/Fleming–Harrington $G^\rho$ + Gray's test; Cox PH (Breslow/Efron/Exact ties, `(start, stop, event)` time-varying, stratification, L2 ridge, Schoenfeld/Martingale/Deviance/score residuals, `coxZph`, Harrell's & Uno's $C$, Breslow baseline) + Fine–Gray; Parametric AFT (`Weibull`/`Exponential`/`LogNormal`/`LogLogistic`/`GenGamma`) + shared Gamma frailty | M2, M4, M5 | Planned |
| **M11** | **General State-Space Models & Markov-Switching (`StateSpace`):** Joseph-stabilized Kalman filter (exact missing-`NaN` handling, exact diffuse initialization, exact Gaussian log-likelihood), RTS state & disturbance smoothers, Durbin–Koopman simulation smoother, Structural Time Series (`localLevel`, `localLinearTrend`, `bstsSeasonal`), and Hamilton Markov-Switching filter & Kim smoother | M2 | Planned |
| **M12** | **Time Series Forecasting, Multivariate VAR/SVAR/VECM & GARCH Volatility (`TimeSeries`):** ACF/PACF/CCF, Ljung–Box, ADF/KPSS/PP/Zivot–Andrews, Granger causality, Classical & STL decomposition, HP filter, periodogram/Welch PSD; CSS + exact Kalman MLE `ARMA`/`ARIMA`/`SARIMAX` + Hyndman–Khandakar `autoArima`, `ETS` Holt–Winters state-space; `VAR`/`VARX`, `SVAR` (short/long-run), `IRF` (bootstrap CIs), `FEVD`, Johansen cointegration & `VECM`; `ARCH`/`GARCH`/`EGARCH`/`GJR-GARCH`/`APARCH` (Normal/Student-$t$/Skew-$t$/GED + Bollerslev–Wooldridge SEs), `DCC-GARCH`, Engle ARCH-LM | M2, M5, M11 | Planned |
| **M13** | **Bayesian Model DSL & Multi-Chain MCMC Samplers (`BayesModel`, `Mcmc`):** Composable `BayesModel` DSL (named parameter blocks, automatic `Bijector` unconstrained transforms, `Autograd` gradient/Hessian compilation + optional analytic `(logp, grad)` fast path, generated quantities, `brms`-style `bayesGlm`/`bayesLmer`); deterministic multi-chain `InferenceData` engine (`Random.split`): **NUTS** (Hoffman–Gelman + Betancourt multinomial trajectory sampling, Stan 3-stage windowed Dual-Averaging step-size + Dense/Diagonal Welford mass-matrix adaptation, divergence/max-treedepth/energy tracking), **HMC**, **Adaptive Random-Walk MH** (Haario–Saksman–Tamminen), **Metropolis-within-Gibbs** (block-conjugate & discrete parameters), **Neal Slice Sampler**, **Goodman–Weare Ensemble (`emcee`)**, and **Tempered SMC** (ESS resampling + log evidence) | M3, M6, M8 | Planned |
| **M14** | **ArviZ/Stan Diagnostics & Model Comparison (`McmcDiag`):** Vehtari et al. (2021) rank-normalized split-$\hat{R}$, Bulk-ESS & Tail-ESS (Geyer initial monotone sequence via `stats_fft`), MCSE, E-BFMI, divergence/treedepth summary, Geweke & Heidelberger–Welch tests, HDI & ETI credible intervals, **PSIS-LOO-CV** (generalized Pareto tail $\hat{k}$ + `looCompare`), **WAIC**, **Bridge Sampling** log marginal likelihood & Bayes factors, Prior/Posterior Predictive Checks (`ppc`), and **Simulation-Based Calibration (`sbc`)** | M13 | Planned |
| **M15** | **Analytic Conjugates, MAP/Laplace & Variational Inference (`Bayesian`):** Closed-form Conjugate Analytic Families (`betaBinomial`, `gammaPoisson`, `normalKnownVar`, `normalInvGamma`, `normalInvWishart`, `dirichletMultinomial`); MAP & Laplace Approximation (`Optimize.lbfgsTensor` + `Autograd.hessian` + Cholesky posterior draws); Mean-Field & Full-Rank ADVI (reparameterized ELBO + Adam + `McmcDiag` Pareto-$\hat{k}$ reliability diagnostic) | M14 | Planned |
| **M16** | **Publication Tables & REPL Integration (`StatsPretty`, `StatsRepl`):** `Pretty.doc` tables across all models & tests, Stargazer/`modelsummary`-style side-by-side multi-model comparison tables (ASCII, Markdown, LaTeX `\begin{tabular}`, HTML), and automatic `Compiler.addPrettyPrinter` hooks in `REPL_LIBS` + `tests/repl/library_stats.{in,expected}` | M4, M7, M8, M9, M10, M12, M15 | Planned |
| **M17** | **Relational DataFrame & Formula Bridge (`lib/stats/relation`):** `StatsRel` materializing `StatsFormula` over `Rel.t` (`modelMatrix`, `mixedModelData`, `survivalData`, `timeSeriesColumn` over `CalendarSeries`/ordered columns, `DropNa`/`FailNa`) + `broom`-style `tidy`, `glance`, and `augment` returning `Rel.t` tables | M8, M10, M12, M15 | Planned |
| **M18** | **Persistence & External Bayesian Interchange (`lib/stats/io`):** bomb-bounded `.rstat` JSON + `.safetensors`/binary fitted-model persistence (`StatsPersist`), streaming CmdStan-compatible CSV draws reader/writer with `#` metadata comments (`StatsStanCsv`), and ArviZ-compatible `InferenceData` JSON + `.npz` codec (`StatsArvizJson`) | M15 | Planned |
| **M19** | **Statistical & Bayesian Diagnostic Visualizations (`lib/stats/plot`):** `StatsPlotTheme` + `StatsPlot` over `lib/plot` & `lib/viz` (4-panel regression diagnostics, coefficient & random-effect caterpillar/forest plots, Kaplan–Meier & CIF curves w/ risk tables, ACF/PACF, STL decomposition, forecast fan charts, VAR IRF grids, and ArviZ/`bayesplot` trace, rank, ridge/HDI, divergence pair, BFMI, PPC & Pareto-$\hat{k}$ plots) | M7, M8, M10, M12, M15 | Planned |
| **M20** | **Unit, QuickCheck Law, NIST StRD, SBC, Mathematical Certificate & 16 MiB `@bomb-bound` Suites:** `tests/lib/stats/*`, `tests/lib/stats/{relation,io,plot}/*`, NIST StRD precision tests, exact score/KKT/REML/conjugate/`gradCheck`/SBC certificates, and `tests/runner/stats-bomb-bound.sml` (`lib/stats/@bomb-bound` under `runevm --heap 16M`) | M16, M17, M18, M19 | Planned |
| **M21** | **3-Tier Multi-Oracle Conformance Runner (`bin/rune-external statsconf`):** `tests/runner/statsconf.sml` wired into `external-main.sml` & `Makefile` — Tier 1 offline KATs, NIST StRD, exact certificates & SBC (`--no-oracle`), Tier 2 live locally-installed **R 4.3.3** (`stats`/`MASS`/`nlme`/`mgcv`/`survival`/`boot`) + **NumPy 1.26 / SciPy 1.11** (`--require-oracles`), Tier 3 auto-detected optional `statsmodels`/`lme4`/`arch`/`lifelines`/`arviz`/`cmdstan` (`--with-optional-oracles`) | M20 | Planned |
| **M22** | **8 Standalone `RuneOnly` Examples (`examples/stats/`), `runedoc` Docs, CI Wiring & Sign-Off:** 8 standalone examples wired into `exampleprojects.sml`, `Makefile` (`REPL_LIBS`, `DOCS_DEDICATED_LIBS`, `DOCS_MATH_STATS`, `DOCS_STATS_{RELATION,IO,PLOT}`, `DOCS_OVERVIEW`, `EXTERNAL_SRCS`), `AGENTS.md`, `tests/runner/{tools,components.tsv,exampleprojects,external-main}.sml`, `make docs && make check-docs`, full `bin/rune-test`, `test-repl`, `lib/stats/@bomb-bound`, and `bin/rune-external statsconf --require-oracles` | M21 | Planned |

```mermaid
flowchart TD
  M0["M0: Roadmap & decisions D1-D12"]
  M1["M1: Lower-layer M1 (math/float, math/stats, autograd)"]
  M2["M2: StatsError, stats_fft, StatsDataset, StatsDist"]
  M3["M3: Bijector, LogProb, StatsFormula"]
  M4["M4: HypothesisTest, Resample, Power"]
  M5["M5: Regression (OLS/WLS/GLS, HC/HAC/Cluster, Robust, Quantile)"]
  M6["M6: Glm (13 families, Multinomial/Ordinal, Tobit, Heckman)"]
  M7["M7: Gam (P-splines/TPRS, PIRLS, GCV/REML)"]
  M8["M8: MixedEffects (sparse-Cholesky lmer, Laplace/AGHQ glmer, GEE)"]
  M9["M9: Econometrics (IV/GMM/SUR/Panel) & Causal (DiD/AIPW/RDD/SC)"]
  M10["M10: Survival (KM/Turnbull/AJ, Cox PH, Fine-Gray, AFT, Frailty)"]
  M11["M11: StateSpace (Joseph Kalman, RTS/DK smoothers, Markov-Switching)"]
  M12["M12: TimeSeries (ARIMA/SARIMAX/ETS, VAR/SVAR/VECM, GARCH/DCC)"]
  M13["M13: BayesModel & Mcmc (NUTS, HMC, MH, Gibbs, Slice, Ensemble, SMC)"]
  M14["M14: McmcDiag (rank-Rhat, Bulk/Tail-ESS, PSIS-LOO, WAIC, Bridge, SBC)"]
  M15["M15: Bayesian (Conjugates, MAP/Laplace, ADVI + PSIS-k)"]
  M16["M16: StatsPretty (Stargazer) & StatsRepl"]
  M17["M17: lib/stats/relation (StatsRel: modelMatrix, tidy/glance/augment)"]
  M18["M18: lib/stats/io (StatsPersist, StatsStanCsv, StatsArvizJson)"]
  M19["M19: lib/stats/plot (StatsPlotTheme, StatsPlot)"]
  M20["M20: Unit, QuickCheck, NIST StRD, SBC & 16 MiB @bomb-bound"]
  M21["M21: bin/rune-external statsconf (3-tier R/SciPy/optional)"]
  M22["M22: 8 Examples, runedoc, Repo Wiring & Sign-Off"]

  M0 --> M1 --> M2 --> M3
  M2 --> M4
  M3 --> M5 --> M6 --> M7
  M3 & M6 --> M8
  M5 & M6 --> M9
  M2 & M4 & M5 --> M10
  M2 --> M11
  M5 & M11 --> M12
  M3 & M6 & M8 --> M13 --> M14 --> M15
  M4 & M7 & M8 & M9 & M10 & M12 & M15 --> M16
  M8 & M10 & M12 & M15 --> M17
  M15 --> M18
  M7 & M8 & M10 & M12 & M15 --> M19
  M16 & M17 & M18 & M19 --> M20 --> M21 --> M22
```

---

## Dependency Graph (Strictly Acyclic)

```mermaid
flowchart TD
    basis["lib/basis (RealVector, Word8Vector, IntInf, Compiler)"]
    core["lib/collections, lib/binary, lib/rational, lib/random, lib/pretty, lib/io, lib/unicode"]
    tensor["lib/tensor (Tensor.f64, Blas, Lapack, Einsum)"]
    math_float["lib/math/float (M1: +Special, +Integrate, +SparseLinAlg factorSparseSpd/logDet)"]
    math_stats["lib/math/stats (M1: +random, +discrete Dist, +sample, +logCdf/logSf)"]
    autograd["lib/autograd (M1: +lgamma/digamma/lbeta/erfc/logit/logNdtr)"]

    stats["lib/stats (24 modules + stats_fft, Pure SML, RuneOnly, Area: Mathematics, time, and finance)"]

    relation["lib/relation (Rel, RelCol)"]
    calendar["lib/calendar (CalendarSeries)"]
    stats_rel["lib/stats/relation (1 module: StatsRel)"]

    json["lib/json"]
    tensor_io["lib/tensor/io (TensorSafetensors, TensorNpz)"]
    stats_io["lib/stats/io (3 modules: StatsPersist, StatsStanCsv, StatsArvizJson)"]

    viz_plot["lib/color, lib/geom2d, lib/font, lib/image, lib/draw, lib/viz, lib/plot"]
    stats_plot["lib/stats/plot (2 modules: StatsPlotTheme, StatsPlot)"]

    existing_dependents["Existing math/stats dependents: lib/plot, lib/finance, lib/bio, lib/cube, lib/formula, lib/ml*"]

    basis --> core --> tensor --> math_float
    core & math_float --> math_stats
    core & tensor & math_float --> autograd
    math_stats --> existing_dependents

    core & tensor & math_float & math_stats & autograd --> stats
    stats & relation & calendar --> stats_rel
    stats & json & tensor_io & core --> stats_io
    stats & viz_plot --> stats_plot
```

Notice that `lib/plot` depends on `lib/math/stats` (never on `lib/stats`), whereas `lib/stats/plot` depends on both `lib/stats` and `lib/plot`. Every library boundary is strictly acyclic, and zero compiler-required libraries (`lib/basis`, `lib/collections`, `lib/binary`, `lib/unicode`, `lib/digest`, `lib/compiler`) are touched.

---

## Mathematical, Numerical & Algorithmic Specifications

### 1. Lower-Layer Mathematical Foundations (`M1`)

#### `lib/math/float` (`Special`, `Integrate`, `SparseLinAlg`)
- **Special Functions (`Special`):**
  - `trigamma x` ($\psi_1(x)$) and `polygamma (n, x)` ($\psi_n(x)$ for $n \ge 0$): recurrence shift to $x \ge 8$ followed by Bernoulli asymptotic series to $< 10^{-14}$ relative accuracy (needed for Gamma/Beta/NegBin/Dirichlet Fisher information and Newton–Raphson MLE).
  - `erfcx x` ($e^{x^2} \operatorname{erfc}(x)$) and `logNdtr x` ($\ln \Phi(x)$): exact tail asymptotic expansion for $x < -20$ via continued fraction so extreme log-probit / Tobit / Skew-Normal log-likelihoods never underflow to $-\infty$ or produce `NaN` in Mills ratio $\phi(x)/\Phi(x)$.
  - `log1mexp x` ($\ln(1 - e^{-x})$ for $x > 0$, Mächler 2012 optimal switch at $\ln 2$), `log1pexp x` ($\ln(1 + e^x)$, Mächler 2012 four-regime switch), `logit p`, and `expit x`.
  - `owensT (h, a)` (Patefield & Tandy AS 243 algorithm for Owen's $T(h, a)$ function, yielding exact Skew-Normal CDF).
  - `besselI (nu, x)` and `besselK (nu, x)` (modified Bessel functions of real order $\nu \ge 0$ via power series for small $x$, Temme/Steed continued fraction & asymptotic expansion for large $x$, with exponentially scaled `besselIe`/`besselKe` avoiding overflow/underflow in von Mises, Generalized Inverse Gaussian, and Bessel kernels).
- **Numerical Quadrature (`Integrate`):**
  - `quad` (15-point and 21-point adaptive Gauss–Kronrod QUADPACK `QAGS`/`QAGI` with Wynn $\varepsilon$-algorithm extrapolation and finite, semi-infinite $[a, \infty)$/$(-\infty, b]$, and $(-\infty, \infty)$ coordinate transformations).
  - `gaussHermite n`, `gaussLaguerre (n, alpha)`, and `gaussLegendre n`: Golub–Welsch symmetric tridiagonal Jacobi-matrix eigendecomposition (`Lapack.eigh`) producing machine-precision nodes and weights for arbitrary $n \ge 1$ (directly powering GLMM Adaptive Gauss–Hermite Quadrature `AGHQ`).
- **Reusable Sparse SPD Cholesky (`SparseLinAlg`):**
  - `type spd_factor`: retains RCM fill-reducing permutation $P$ and sparse lower factor $L$ ($P A P^T = L L^T$, or $L D L^T$ with positive $D$), exposing `factorSparseSpd : csr_mat -> spd_factor`, `solveFactor : spd_factor * real vector -> real vector`, `solveFactorMat : spd_factor * Tensor.f64 -> Tensor.f64`, and `logDetFactor : spd_factor -> real` ($2 \sum_i \ln L_{ii}$).

#### `lib/math/stats` (`Dist` Upgrade)
- Adds `random` to `requires` (`requires collections random math/float end`).
- Preserves 100% of existing `DIST` and `STATS` exports while adding:
  - Discrete families (`discrete_t` or unified `Dist.Discrete`): `Bernoulli`, `Binomial`, `Poisson`, `Geometric`, `NegativeBinomial`, `Hypergeometric`, `DiscreteUniform`, `Categorical` (`pmf`, `logPmf`, `cdf`, `sf`, `logCdf`, `logSf`, `quantile`, `mean`, `variance`, `sample`, `sampleN`).
  - Additional continuous families (`Cauchy`, `Laplace`, `Logistic`, `Pareto`, `HalfNormal`, `HalfCauchy`, `HalfStudentT`, `InverseGamma`, `InverseGaussian`, `Gumbel`) plus `logCdf`, `logSf`, and exact Marsaglia–Tsang (Gamma), Box–Muller / Ziggurat (Normal), Cheng / Johnk (Beta), Ahrens–Dieter / PTRS (Poisson, Binomial, Hypergeometric) `sample`/`sampleN` over `Random.gen`.

#### `lib/autograd` (`Autograd` Special Primitives)
- Adds `lgamma`, `digamma`, `lbeta`, `erfc`, `logit`, `logNdtr` to `Autograd` with exact first- and higher-order VJPs:
  $$\frac{d}{dx}\operatorname{lgamma}(x) = \psi(x), \quad \frac{d}{dx}\psi(x) = \psi_1(x), \quad \frac{d}{dx}\operatorname{logNdtr}(x) = \sqrt{\frac{2}{\pi}} \frac{1}{\operatorname{erfcx}(-x/\sqrt{2})}$$
  ensuring numerically stable HMC/NUTS gradients even 30+ standard deviations into the tail!

---

### 2. Extended Distributions, Noncentral Families, Copulas, Bijectors & `LogProb` (`StatsDist`, `Bijector`, `LogProb`)

- **Noncentral Distributions (Power Analysis):**
  - **Noncentral $\chi^2(\nu, \lambda)$:** Poisson-weighted mixture of central $\chi^2_{\nu + 2k}$ CDFs summed outward from the Poisson mode $k^* = \lfloor \lambda/2 \rfloor$ until tail truncation $< 10^{-15}$, with exact log-space weights preventing overflow for large $\lambda$.
  - **Noncentral $F(\nu_1, \nu_2, \lambda)$:** Poisson-weighted regularized incomplete beta $I_x(\frac{\nu_1}{2} + k, \frac{\nu_2}{2})$ centered at mode $k^*$.
  - **Noncentral $t(\nu, \delta)$:** Benton–Krishnamoorthy / Lenth AS 243 series in incomplete beta functions, with safeguarded Brent root-finding for quantiles and exact power-equation inversion (`sampleSize*`).
- **Multivariate Distributions & `LkjCholesky`:**
  - `MvNormal` & `MvStudentT` operate directly on lower Cholesky factors $L$ ($\Sigma = L L^T$) via `Lapack.solveTriangular` (`logDet` $= 2 \sum \ln L_{ii}$), avoiding explicit matrix inversion.
  - **`LkjCholesky(K, \eta)`:** Prior over lower-triangular Cholesky factors $L$ of $K \times K$ correlation matrices:
    $$\ln p(L \mid \eta) = \sum_{k=2}^{K} (K - k + 2\eta - 2) \ln L_{kk} + C(K, \eta)$$
    paired with Stan's **`CorrCholesky` Bijector** mapping $K(K-1)/2$ unconstrained reals $y$ via partial correlations $z_{ij} = \tanh(y_{ij})$ and stick-breaking hypersphere radii to valid correlation Cholesky factors $L$ with exact log-abs-det-Jacobian:
    $$\ln |\det J| = \sum_{i=2}^{K} \sum_{j=1}^{i-1} \left[\ln(1 - z_{ij}^2) + \frac{1}{2}\ln\left(1 - \sum_{m=1}^{j-1} L_{im}^2\right)\right]$$
- **Simplex (`StickBreaking`), `Ordered`, `UnitVector` & `CholeskyCov` Bijectors:**
  - Every `Bijector.t` implements Stan's exact unconstrained parameterizations and verifies $|\frac{\partial}{\partial u} \text{forward}(u)|$ via `Autograd.jacrev` / `GradCheck` in unit tests!
- **Copulas:**
  - Parametric families (`GaussianCopula`, `TCopula`, `Clayton`, `Gumbel`, `Frank`) implement `pdf`, `logPdf`, `cdf`, conditional-inversion `sample`, exact rank-correlation inversion ($\tau \leftrightarrow \theta$), and pseudo-observation / IFM MLE calibration.

---

### 3. Hypothesis Testing, Resampling & Exact Power (`HypothesisTest`, `Resample`, `Power`)

- **Exact & High-Precision Test Implementations:**
  - **Shapiro–Wilk ($3 \le n \le 5000$):** Royston (1995) AS R94 polynomial weights $a_i$ and normalizing transformation of $\ln(1 - W)$, matching R `stats::shapiro.test` to $< 10^{-7}$.
  - **Exact 1- & 2-Sample Kolmogorov–Smirnov:** Marsaglia–Tsang–Wang (2003) exact matrix-power algorithm for 1-sample $D_n$, exact path-counting DP (Kim–Jennrich / Hodges) for 2-sample $D_{m,n}$ without ties (and asymptotic Kolmogorov series for large $n$).
  - **Exact Fisher's Test:** Exact hypergeometric tail sum for $2 \times 2$ tables (matching R `stats::fisher.test` two-sided probability ordering + conditional MLE odds ratio & Cornfield CI), plus Mehta–Patel network-algorithm / exact enumeration (with bounded Monte Carlo fallback above `maxExactStates`) for $r \times c$ Freeman–Halton tables.
  - **Mann–Whitney U & Wilcoxon Signed-Rank:** Exact dynamic-programming distribution for small/medium tie-free samples ($n \le 60$), exact tie-corrected normal approximation with continuity correction for larger samples or ties, plus exact **Hodges–Lehmann** location shift estimator & confidence interval.
  - **Type I / II / III Factorial ANOVA:** Sequential QR projections (Type I), marginality-respecting drop-one projections (Type II), and sum-to-zero orthogonal contrast projections (Type III, matching `car::Anova`), plus Greenhouse–Geisser & Huynh–Feldt sphericity corrections for repeated-measures ANOVA.
  - **BCa Bootstrap (`Resample`):** Computes bias-correction $z_0 = \Phi^{-1}\!\left(\frac{\#\{\hat{\theta}^*_b < \hat{\theta}\}}{B}\right)$ and jackknife acceleration $\hat{a} = \frac{\sum (\bar{\theta}_{(\cdot)} - \hat{\theta}_{(i)})^3}{6 \left[\sum (\bar{\theta}_{(\cdot)} - \hat{\theta}_{(i)})^2\right]^{3/2}}$, evaluating adjusted quantiles $\Phi\!\left(z_0 + \frac{z_0 + z_\alpha}{1 - \hat{a}(z_0 + z_\alpha)}\right)$ matching R `boot::boot.ci(..., type = "bca")`!

---

### 4. Inferential Regression, Sandwich Covariances, GLMs, Quantile Regression & GAMs (`Regression`, `Glm`, `Gam`)

- **Rank-Revealing OLS/WLS/GLS & Sandwich Covariances (`Regression`):**
  - Fits $y = X\beta + \varepsilon$ via column-pivoted QR (`Lapack.geqp3`) or SVD (`Lapack.lstsq`) so collinear predictors are flagged cleanly (`aliased : bool vector`, exact rank $r \le p$, matching R `lm` and NIST StRD high-condition benchmarks like `Longley` and `Filip`!).
  - Sandwich variance $\widehat{V} = (X^T X)^{-1} \left(\sum \hat{\Omega}\right) (X^T X)^{-1}$ supports:
    - `HC0`: $e_i^2$; `HC1`: $\frac{n}{n-p} e_i^2$; `HC2`: $\frac{e_i^2}{1 - h_{ii}}$; `HC3`: $\frac{e_i^2}{(1 - h_{ii})^2}$; `HC4`: $\frac{e_i^2}{(1 - h_{ii})^{\delta_i}}$ with $\delta_i = \min(4, n h_{ii} / p)$.
    - **Newey–West HAC:** Bartlett / Parzen / Quadratic-Spectral kernel weights up to `maxLag` (or automatic Newey–West 1994 plug-in bandwidth).
    - **Cluster-Robust:** One-way $\frac{G}{G-1}\frac{n-1}{n-p} \sum_g s_g s_g^T$ and **Cameron–Gelbach–Miller (2011)** two-way clustering $\widehat{V}_{g_1} + \widehat{V}_{g_2} - \widehat{V}_{g_1 \cap g_2}$ with PSD eigenvalue clipping option.
- **Generalized Linear Models (`Glm`):**
  - Iteratively Reweighted Least Squares (IRLS) solves weighted QR normal equations $(X^T W X) \Delta \beta = X^T W z$ with working weights $w_i = \frac{1}{V(\mu_i) [g'(\mu_i)]^2}$, working response $z_i = \eta_i + (y_i - \mu_i) g'(\mu_i)$, and automatic step-halving when deviance increases or $\mu_i$ exits the valid domain (e.g., $\mu_i \le 0$ for Log/Gamma, $\mu_i \notin (0,1)$ for Binomial).
  - **Negative Binomial (`glm.nb`):** Alternating IRLS for $\beta$ and safeguarded Newton–Raphson / Brent profile MLE for dispersion $\theta$ using `Special.digamma` and `Special.trigamma` (matching `MASS::glm.nb`!).
  - **Zero-Inflated / Hurdle, Beta, Multinomial, Ordinal (`polr`), Tobit & Heckman:** Exact analytical log-likelihood + score + observed Fisher information via `Optimize.lbfgsTensor` / Newton–Raphson (with `Autograd` gradient verification in tests).
  - **Profile Likelihood Confidence Intervals:** Exact Venzon–Moolgavkar / bisection-constrained maximization of $\ell(\beta_j, \hat{\beta}_{-j}(\beta_j)) = \ell(\hat{\beta}) - \frac{1}{2}\chi^2_{1, 1-\alpha}$.
- **Inferential Quantile Regression (`Regression.rq`):**
  - Solves $\min_\beta \sum_{i=1}^n \rho_\tau(y_i - x_i^T \beta)$ via **Portnoy–Koenker (1997) Frisch–Newton primal-dual interior-point method** (solving $p \times p$ Cholesky normal equations per iteration in $O(n p^2)$ rather than exponential simplex pivoting), certifying dual feasibility & duality gap $< 10^{-10}$, with Powell kernel sandwich, Hall–Sheather sparsity, and pairwise bootstrap covariance matrices.
- **Penalized Spline GAMs (`Gam`):**
  - Represents smooths $f_j(x) = \sum_k \beta_{jk} b_{jk}(x)$ with quadratic smoothness penalty $\sum_j \lambda_j \beta^T S_j \beta$ (cubic regression splines, B-spline $P$-splines, Wood thin-plate regression splines via truncated eigendecomposition).
  - Inner PIRLS computes $\hat{\beta}(\lambda)$ and influence matrix $F = (X^T W X + S_\lambda)^{-1} X^T W X$ with effective degrees of freedom $\operatorname{edf} = \operatorname{tr}(F)$.
  - Outer **Laplace/REML** or **GCV** criterion optimizes $\rho_j = \ln \lambda_j$ via `Optimize.lbfgsBTensor` (Wood 2011 exact REML criterion), yielding smooth-term Wald test statistics using Bayesian posterior covariance $V_\beta = (X^T W X + S_\lambda)^{-1} \hat{\phi}$.

---

### 5. Mixed-Effects (`lme4`), Panel Econometrics & Causal Inference (`MixedEffects`, `Econometrics`, `Causal`)

- **Bates–Mächler–Bolker–Walker (`lme4`) Sparse-Cholesky Profiled LMM (`MixedEffects.lmer`):**
  - Model: $y = X\beta + Z b + \varepsilon$, $b \sim \mathcal{N}(0, \sigma^2 \Lambda_\theta \Lambda_\theta^T)$, $\varepsilon \sim \mathcal{N}(0, \sigma^2 I)$, where $Z$ is a `SparseLinAlg.csr_mat` random-effects design matrix and $\Lambda_\theta$ is the sparse lower-triangular relative covariance factor parameterized by unconstrained/lower-bounded variance-component vector $\theta$.
  - For any $\theta$, form sparse SPD matrix $M(\theta) = \Lambda_\theta^T Z^T Z \Lambda_\theta + I_q$ and factor via **`SparseLinAlg.factorSparseSpd`** ($P M(\theta) P^T = L_\theta L_\theta^T$), solving simultaneously for conditional modes $\tilde{u}(\theta)$, fixed effects $\hat{\beta}(\theta)$, penalized residual sum of squares $r^2(\theta)$, and exact **profiled deviance**:
    $$d_{\text{ML}}(\theta) = 2 \ln |L_\theta| + n \left[1 + \ln\!\left(\frac{2\pi r^2(\theta)}{n}\right)\right]$$
    $$d_{\text{REML}}(\theta) = 2 \ln |L_\theta| + 2 \ln |R_X(\theta)| + (n - p)\left[1 + \ln\!\left(\frac{2\pi r^2(\theta)}{n - p}\right)\right]$$
  - Optimize $\theta$ subject to diagonal non-negativity bounds via `Optimize.lbfgsBTensor` + Nelder–Mead polish, then compute BLUPs $\hat{b} = \Lambda_{\hat{\theta}} \tilde{u}$, conditional posterior variances, **Satterthwaite** effective df via numerical Hessian of $c^T V(\theta) c$, and **Kenward–Roger** small-sample bias-adjusted covariance & $F$-statistics!
- **GLMM (`MixedEffects.glmer`):**
  - Inner PIRLS finds conditional modes $\tilde{u}(\beta, \theta)$ of $\ln p(y \mid u, \beta) - \frac{1}{2}\|u\|^2$; outer objective evaluates Laplace log-likelihood (or **Adaptive Gauss–Hermite Quadrature** with `nAGQ` points from `Integrate.gaussHermite` for single-scalar grouping factors, matching `lme4::glmer`).
- **Multi-Way High-Dimensional Panel FE, IV/GMM & Causal Inference (`Econometrics`, `Causal`):**
  - **Multi-Way Panel FE:** Demeans $y$ and $X$ across arbitrary $K \ge 1$ absorbed categorical fixed effects via alternating projections / symmetric Kaczmarz acceleration (Correia 2016 `reghdfe` algorithm) with exact connected-component degree-of-freedom counting!
  - **2SLS / LIML / Fuller / GMM:** LIML solves the generalized symmetric eigenvalue problem $(Y^T M_{X} Y) v = \kappa (Y^T M_{[X, Z]} Y) v$ via `Lapack.eighGen`; 2-step & CUE GMM minimize $g(\beta)^T W(\beta) g(\beta)$ with exact Hansen $J = n \cdot Q(\hat{\beta}) \sim \chi^2_{L - K}$.
  - **Staggered DiD (Callaway–Sant'Anna 2021):** Computes group-time $\widehat{\text{ATT}}(g, t)$ using never-treated or not-yet-treated controls with doubly-robust (DR) outcome-regression + IPW weighting and Rademacher multiplier-bootstrap uniform simultaneous confidence bands.
  - **RDD & Synthetic Control:** Local-linear regression on both sides of cutoff $c$ with triangular/Epanechnikov kernel and IK/CCT bias-corrected CIs; Synthetic Control solves $\min_{w \in \Delta^J} (X_1 - X_0 w)^T V (X_1 - X_0 w)$ via projected L-BFGS / Frank–Wolfe on the simplex $\Delta^J$ with exact Duchi projection.

---

### 6. Survival & Reliability Analysis (`Survival`)

- **Kaplan–Meier, Nelson–Aalen, Turnbull EM & Aalen–Johansen:**
  - Exact event-time sorting handling right-censoring and left-truncation (`entryTime < exitTime`), Greenwood variance $\widehat{\text{Var}}(\hat{S}(t)) = \hat{S}(t)^2 \sum_{t_j \le t} \frac{d_j}{n_j(n_j - d_j)}$, log-log transformed CIs guaranteed inside $[0, 1]$, RMST $\int_0^\tau \hat{S}(t)\,dt$, and Turnbull self-consistent EM for arbitrary `[L_i, R_i]` interval-censored lifetimes.
  - **Aalen–Johansen** competing-risks cumulative incidence function $\widehat{\text{CIF}}_k(t) = \sum_{t_j \le t} \hat{S}(t_j^-) \frac{d_{jk}}{n_j}$ and **Gray's (1988)** subdistribution-hazard comparison test.
- **Cox Proportional Hazards & Fine–Gray (`coxPh`, `fineGray`):**
  - Partial log-likelihood Newton–Raphson with step-halving supporting **Breslow**, **Efron** (default matching R `survival::coxph`!), and **Exact** (recursive Howard/Gail conditional logistic DP) tie handling, counting-process `(start, stop, event)` time-varying intervals, strata, L2 ridge penalty, and robust Lin–Wei / clustered sandwich SEs.
  - Full residual suite (`martingale`, `deviance`, `score`, `schoenfeld`, `scaledSchoenfeld`), **Grambsch–Therneau** non-proportionality test (`coxZph`), Harrell's concordance $C$ & IPCW Uno's $C$, and Breslow baseline cumulative hazard $\hat{H}_0(t)$.
  - **Fine–Gray (1999):** IPCW risk-set weights $w_{ij} = \hat{G}(t_j) / \hat{G}(\min(t_i, t_j))$ computed from censoring Kaplan–Meier $\hat{G}$ applied to subdistribution Cox partial likelihood.
- **Parametric AFT & Shared Gamma Frailty:**
  - Exact log-likelihood MLE (`Optimize.lbfgsTensor` + observed Hessian) for Weibull, Exponential, Log-Normal, Log-Logistic, and Generalized Gamma AFT models (`survival::survreg` parameterization), plus EM / penalized partial-likelihood shared Gamma frailty.

---

### 7. State-Space Models, Time Series & Volatility Econometrics (`StateSpace`, `TimeSeries`)

- **Joseph-Form Stabilized Kalman Filter & Smoothers (`StateSpace`):**
  - Propagates $P_{t|t} = (I - K_t Z_t) P_{t|t-1} (I - K_t Z_t)^T + K_t H_t K_t^T$ (Joseph stabilized form preserving strict symmetry & positive semi-definiteness), skips missing (`NaN`) components cleanly via observation sub-matrix projection (Durbin & Koopman 2012 §4.10), computes exact innovation log-likelihood $\ell = -\frac{1}{2}\sum_t (\ln |F_t| + v_t^T F_t^{-1} v_t + p_t \ln 2\pi)$, and implements exact **RTS** state/disturbance smoothers and **Durbin–Koopman** simulation smoother.
- **Exact Kalman MLE `ARIMA`/`SARIMAX`, `autoArima`, `ETS`, `VAR`/`SVAR`/`VECM` (`TimeSeries`):**
  - **ARIMA / SARIMAX:** Converts AR/MA parameters via Jones (1980) / Monahan (1984) unconstrained partial-autocorrelation transform (guaranteeing stationarity & invertibility during optimization!), initializes via Hannan–Rissanen / Conditional Sum of Squares (CSS), and maximizes exact Harvey–Gardner–Phillips state-space Kalman log-likelihood via `Optimize.lbfgsTensor`! `autoArima` runs Hyndman–Khandakar (2008) KPSS/OCSB differencing + stepwise AICc search.
  - **STL Decomposition:** Cleveland et al. (1990) inner seasonal LOESS + low-pass moving-average filter + trend LOESS + outer bisquare robustness iterations (matching R `stats::stl`!).
  - **Johansen Cointegration & VECM:** Reduced-rank regression solves the generalized canonical-correlation eigenproblem via `Lapack.eighGen`, outputting exact Trace and Max-Eigenvalue statistics with Osterwald–Lenum / MacKinnon–Haug–Michelis critical values & $p$-values.
- **GARCH Family & DCC-GARCH (`TimeSeries`):**
  - `GARCH(p,q)`, `EGARCH(p,q)`, `GJR-GARCH(p,q)`, and `APARCH(p,q)` under Normal, standardized Student-$t$ ($\nu > 2$), Hansen Skewed-$t$, and Generalized Error Distribution (GED) innovations, enforcing variance positivity & stationarity constraints via `Optimize.lbfgsBTensor` with analytic/autodiff gradients and **Bollerslev–Wooldridge** sandwich QML standard errors.
  - **DCC-GARCH (Engle 2002):** Two-step estimation (univariate GARCH standardized residuals $z_t$ followed by dynamic correlation recursion $Q_t = (1 - a - b)\bar{Q} + a z_{t-1} z_{t-1}^T + b Q_{t-1}$).

---

### 8. Bayesian Inference, NUTS/HMC/MCMC, ADVI & ArviZ/Stan Diagnostics (`BayesModel`, `Mcmc`, `Bayesian`, `McmcDiag`)

- **NUTS with Multinomial Trajectory Sampling & Stan 3-Stage Warmup (`Mcmc`):**
  - Target density lives in unconstrained space $\theta \in \mathbb{R}^D$ via `Bijector.Block`:
    $$\log \tilde{p}(\theta) = \log p(T(\theta)) + \log \left|\det J_T(\theta)\right|$$
    with exact gradient $\nabla_\theta \log \tilde{p}(\theta)$ compiled automatically through **`lib/autograd`** (or a user-supplied analytic `(logp, grad)` fast path!).
  - Kinetic energy $K(p) = \frac{1}{2} p^T M^{-1} p$ using diagonal or dense symmetric mass matrix $M$ (`Lapack.cholesky`), integrated via symplectic velocity-Verlet leapfrog.
  - **Betancourt (2017) Multinomial NUTS:** Builds balanced binary leapfrog trees up to `maxTreeDepth` (default 10, $2^{10} = 1024$ steps), checking the generalized U-turn criterion $(p_- \cdot (\theta_+ - \theta_-) < 0) \lor (p_+ \cdot (\theta_+ - \theta_-) < 0)$ in mass-whitened coordinates, sampling proposals progressively with log-sum-exp Boltzmann weights, and flagging divergences whenever $|\Delta H| > 1000$.
  - **Stan 3-Stage Windowed Warmup:** (I) initial fast step-size adaptation (75 draws), (II) expanding slow Welford mass-matrix windows (25, 50, 100, … draws) with Hoffman–Gelman dual-averaging targeting $\delta = 0.8$ (configurable up to $0.99$ for funnels like Eight Schools), and (III) final fast step-size settling (50 draws).
  - **Additional Samplers:** Fixed-step `Hmc`, Haario–Saksman–Tamminen `AdaptiveMh`, block `Gibbs` (supporting conjugate and discrete integer/categorical parameters via Metropolis-within-Gibbs!), Neal stepping-out/shrinkage `Slice`, Goodman–Weare affine-invariant `Ensemble` (`emcee` stretch move $z \sim g(z) \propto 1/\sqrt{z}$ on $[1/a, a]$), and **Tempered SMC** ($\beta_0 = 0 < \beta_1 < \dots < \beta_T = 1$ chosen adaptively by Brent bisection to keep $\text{ESS} = \alpha N$, yielding unbiased $\ln \hat{Z} = \sum_t \ln \frac{1}{N}\sum_i w_{ti}$!).
- **ADVI (`Bayesian.advi`):**
  - Mean-field $q_\phi(\theta) = \mathcal{N}(\mu, \operatorname{diag}(e^{2\omega}))$ and full-rank $q_\phi(\theta) = \mathcal{N}(\mu, L L^T)$ maximizing stochastic ELBO $\mathbb{E}_{\eta \sim \mathcal{N}(0, I)}[\log \tilde{p}(\mu + L\eta)] + H(q_\phi)$ via `lib/autograd` reparameterization gradients + Adam, automatically evaluating Yao et al. (2018) PSIS-$\hat{k}$ reliability diagnostic!
- **ArviZ / Vehtari et al. (2021) Diagnostics & Model Comparison (`McmcDiag`):**
  - **Rank-Normalized Split-$\hat{R}$:** Splits each of $M$ chains in half ($2M$ chains of length $N/2$), applies Blom normal-score rank transformation $z = \Phi^{-1}\!\left(\frac{r - 3/8}{S + 1/4}\right)$, computes $\hat{R}_{\text{bulk}}$ on $z$ and $\hat{R}_{\text{tail}}$ on folded $|x - \operatorname{median}(x)|$, returning $\max(\hat{R}_{\text{bulk}}, \hat{R}_{\text{tail}})$.
  - **Bulk-ESS & Tail-ESS:** Computes exact $O(N \log N)$ per-chain autocovariances via `stats_fft`, aggregates combined variance $\hat{V}^+$, and applies Geyer's **initial positive & initial monotone sequence** truncation $\hat{\tau} = -1 + 2\sum_{t=0}^{K} \hat{P}_t$ on rank-normalized draws (Bulk-ESS) and tail indicators $\mathbb{I}(x \le q_{0.05})$ / $\mathbb{I}(x \le q_{0.95})$ (Tail-ESS).
  - **PSIS-LOO-CV (Vehtari–Gelman–Gabry 2017 / 2024):** Given pointwise log-likelihood matrix $[M, N, n_{\text{obs}}]$, fits Zhang–Stephens empirical-Bayes **Generalized Pareto Distribution** to the largest $M_{\text{tail}} = \min(\lfloor S/5 \rfloor, \lfloor 3\sqrt{S} \rfloor)$ importance ratios per observation, replaces raw tail weights with expected GPD order statistics, computes $\widehat{\text{elpd}}_{\text{loo}}$, `pLoo`, `se`, and flags observations with $\hat{k} > 0.7$.
  - **Bridge Sampling (Meng & Wong 1996 / Gronau et al. 2017):** Iterates the optimal bridge fixed-point equation between posterior draws and a matched Gaussian proposal to estimate $\ln p(y)$ and exact Bayes factors $\text{BF}_{12}$.
  - **Simulation-Based Calibration (Talts et al. 2018):** Draws $(\theta^{(s)}, y^{(s)}) \sim p(\theta)p(y \mid \theta)$, runs the sampler on $y^{(s)}$, records rank statistics $r^{(s)} = \sum_{l=1}^L \mathbb{I}(\theta_l < \theta^{(s)})$, and tests uniformity via $\chi^2$/KS — certifying mathematically that our NUTS/HMC/MH/Slice/SMC samplers are bug-free!

---

## Module & Signature Blueprints

### `M1` Additions to `lib/math/float`, `lib/math/stats`, and `lib/autograd`

```sml
(* Additions to `SPECIAL` (`lib/math/float/special_sig.sml`) *)
val trigamma : real -> real
val polygamma : int * real -> real
val erfcx : real -> real
val logNdtr : real -> real
val log1mexp : real -> real
val log1pexp : real -> real
val logit : real -> real
val expit : real -> real
val owensT : real * real -> real
val besselI : real * real -> real
val besselIe : real * real -> real
val besselK : real * real -> real
val besselKe : real * real -> real

(* New `INTEGRATE` (`lib/math/float/integrate_sig.sml`) *)
signature INTEGRATE =
sig
  datatype bound = Finite of real | NegInf | PosInf
  type quad_opts = {absTol : real, relTol : real, maxSubdivisions : int}
  type quad_result = {value : real, absError : real, evaluations : int, converged : bool}
  val defaultQuadOpts : quad_opts
  val quad : quad_opts -> (real -> real) * bound * bound -> quad_result
  val gaussLegendre : int -> {nodes : RealVector.vector, weights : RealVector.vector}
  val gaussHermite : int -> {nodes : RealVector.vector, weights : RealVector.vector}
  val gaussLaguerre : int * real -> {nodes : RealVector.vector, weights : RealVector.vector}
end

(* Additions to `SPARSE_LIN_ALG` (`lib/math/float/sparse_linalg_sig.sml`) *)
type spd_factor
val factorSparseSpd : csr_mat -> spd_factor
val solveFactor : spd_factor * real vector -> real vector
val solveFactorMat : spd_factor * Tensor.f64 -> Tensor.f64
val logDetFactor : spd_factor -> real

(* Additions to `DIST` (`lib/math/stats/dist_sig.sml`) -- requires `collections random math/float` *)
datatype discrete_t =
    Bernoulli of {p : real}
  | Binomial of {n : int, p : real}
  | Poisson of {lambda : real}
  | Geometric of {p : real}
  | NegativeBinomial of {r : real, p : real}
  | Hypergeometric of {popN : int, succK : int, drawsN : int}
  | DiscreteUniform of {lo : int, hi : int}
  | Categorical of {probs : real vector}

(* Continuous additions on `Dist.t`: Cauchy, Laplace, Logistic, Pareto, HalfNormal,
   HalfCauchy, HalfStudentT, InverseGamma, InverseGaussian, Gumbel; plus: *)
val logCdf : t -> real -> real
val logSf : t -> real -> real
val sample : t -> Random.gen -> real * Random.gen
val sampleN : t -> int * Random.gen -> RealVector.vector * Random.gen
val pmf : discrete_t -> int -> real
val logPmf : discrete_t -> int -> real
val discreteCdf : discrete_t -> int -> real
val discreteSf : discrete_t -> int -> real
val discreteLogCdf : discrete_t -> int -> real
val discreteLogSf : discrete_t -> int -> real
val discreteQuantile : discrete_t -> real -> int
val discreteMean : discrete_t -> real
val discreteVariance : discrete_t -> real
val sampleDiscrete : discrete_t -> Random.gen -> int * Random.gen
val sampleDiscreteN : discrete_t -> int * Random.gen -> int vector * Random.gen

(* Additions to `AUTOGRAD` (`lib/autograd/autograd_sig.sml`) *)
val lgamma : 'a var -> 'a var
val digamma : 'a var -> 'a var
val lbeta : 'a var * 'a var -> 'a var
val erfc : 'a var -> 'a var
val logit : 'a var -> 'a var
val logNdtr : 'a var -> 'a var
```

---

### `lib/stats/library.build` (`24` Sealed `RuneOnly` Demand-Loaded Modules + Internal `stats_fft`, Strictly Topological Load Order)

```sml
(* Pure Standard ML '97 statistical modeling, hypothesis testing, GLMs, GAMs,
   mixed-effects (lme4), econometrics, causal inference, survival analysis,
   state-space & time series, and Bayesian MCMC/NUTS/ADVI (docs/plans/lib/stats.md). *)
requires collections random unicode pretty tensor math/float math/stats autograd end
exports (signature STATS_ERROR, structure StatsError,
         signature STATS_DATASET, structure StatsDataset,
         signature STATS_DIST, structure StatsDist,
         signature BIJECTOR, structure Bijector,
         signature LOG_PROB, structure LogProb,
         signature STATS_FORMULA, structure StatsFormula,
         signature HYPOTHESIS_TEST, structure HypothesisTest,
         signature RESAMPLE, structure Resample,
         signature POWER, structure Power,
         signature REGRESSION, structure Regression,
         signature GLM, structure Glm,
         signature GAM, structure Gam,
         signature MIXED_EFFECTS, structure MixedEffects,
         signature ECONOMETRICS, structure Econometrics,
         signature CAUSAL, structure Causal,
         signature SURVIVAL, structure Survival,
         signature STATE_SPACE, structure StateSpace,
         signature TIME_SERIES, structure TimeSeries,
         signature BAYES_MODEL, structure BayesModel,
         signature MCMC, structure Mcmc,
         signature MCMC_DIAG, structure McmcDiag,
         signature BAYESIAN, structure Bayesian,
         signature STATS_PRETTY, structure StatsPretty,
         signature STATS_REPL, structure StatsRepl)
annotate "demand" in
  stats_error_sig.sml
  stats_error.sml
  stats_fft.sml
  stats_dataset_sig.sml
  stats_dataset.sml
  stats_dist_sig.sml
  stats_dist.sml
  bijector_sig.sml
  bijector.sml
  log_prob_sig.sml
  log_prob.sml
  stats_formula_sig.sml
  stats_formula.sml
  hypothesis_test_sig.sml
  hypothesis_test.sml
  resample_sig.sml
  resample.sml
  power_sig.sml
  power.sml
  regression_sig.sml
  regression.sml
  glm_sig.sml
  glm.sml
  gam_sig.sml
  gam.sml
  mixed_effects_sig.sml
  mixed_effects.sml
  econometrics_sig.sml
  econometrics.sml
  causal_sig.sml
  causal.sml
  survival_sig.sml
  survival.sml
  state_space_sig.sml
  state_space.sml
  time_series_sig.sml
  time_series.sml
  bayes_model_sig.sml
  bayes_model.sml
  mcmc_sig.sml
  mcmc.sml
  mcmc_diag_sig.sml
  mcmc_diag.sml
  bayesian_sig.sml
  bayesian.sml
  stats_pretty_sig.sml
  stats_pretty.sml
  stats_repl_sig.sml
  stats_repl.sml
end
```

#### Core Signature Blueprints (`lib/stats`)

```sml
(* 1. `STATS_ERROR` (`lib/stats/stats_error_sig.sml`) -- Area: Mathematics, time, and finance *)
signature STATS_ERROR =
sig
  datatype error_code =
      InvalidConfig
    | InvalidInput
    | ShapeMismatch
    | NonFiniteInput
    | EmptyData
    | InsufficientData
    | RankDeficient
    | SingularMatrix
    | ConvergenceFailure
    | NonStationary
    | InvalidFormula
    | InvalidDistribution
    | LimitExceeded
    | InvalidFormat
    | UnsupportedOperation

  type info = {code : error_code, message : string}
  exception Error of info

  type limits = {
    maxSamples : int,
    maxFeatures : int,
    maxGroups : int,
    maxChains : int,
    maxDraws : int,
    maxTreeDepth : int,
    maxFormulaDepth : int,
    maxFormulaTerms : int,
    maxLag : int,
    maxOrder : int,
    maxIter : int,
    maxExactStates : int,
    maxBytes : IntInf.int,
    maxJsonDepth : int
  }

  val defaultLimits : limits
  val codeToString : error_code -> string
  val format : info -> string
  val fail : error_code * string -> 'a
end
```

```sml
(* 2. `BIJECTOR` & `LOG_PROB` (`lib/stats/{bijector,log_prob}_sig.sml`) *)
signature BIJECTOR =
sig
  type t

  val identity : int -> t
  val exp : int -> t                                (* R^d -> R_+^d *)
  val lowerBounded : real * int -> t                (* R^d -> (lo, +inf)^d *)
  val upperBounded : real * int -> t                (* R^d -> (-inf, hi)^d *)
  val interval : real * real * int -> t             (* R^d -> (lo, hi)^d via logistic *)
  val stickBreaking : int -> t                      (* R^{K-1} -> Delta^{K-1} simplex *)
  val ordered : int -> t                            (* R^K -> x_1 < x_2 < ... < x_K *)
  val positiveOrdered : int -> t                    (* R^K -> 0 < x_1 < ... < x_K *)
  val unitVector : int -> t                         (* R^K -> S^{K-1} *)
  val corrCholesky : int -> t                       (* R^{K(K-1)/2} -> K x K LKJ Cholesky factor *)
  val choleskyCov : int -> t                        (* R^{K(K+1)/2} -> K x K SPD Cholesky factor *)
  val affine : {shift : Tensor.f64, scale : Tensor.f64} -> t
  val compose : t * t -> t
  val block : (string * t) list -> t

  val unconstrainedDim : t -> int
  val constrainedShape : t -> int list
  val forward : t -> Tensor.f64 -> Tensor.f64
  val inverse : t -> Tensor.f64 -> Tensor.f64
  val logAbsDetJacobian : t -> Tensor.f64 -> real
  val forwardVar : t -> Autograd.f64 -> Autograd.f64
  val logAbsDetJacobianVar : t -> Autograd.f64 -> Autograd.f64
end

signature LOG_PROB =
sig
  val normal : {mu : Autograd.f64, sigma : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val studentT : {df : Autograd.f64, loc : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val halfNormal : {sigma : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val halfCauchy : {scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val halfStudentT : {df : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val exponential : {rate : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val gamma : {shape : Autograd.f64, rate : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val invGamma : {shape : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val beta : {alpha : Autograd.f64, beta : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val logNormal : {muLog : Autograd.f64, sigmaLog : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val weibull : {shape : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val laplace : {loc : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val cauchy : {loc : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val logistic : {loc : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val bernoulliLogit : {logits : Autograd.f64} -> Tensor.f64 -> Autograd.f64
  val binomialLogit : {trials : Tensor.f64, logits : Autograd.f64} -> Tensor.f64 -> Autograd.f64
  val poissonLog : {logRate : Autograd.f64} -> Tensor.f64 -> Autograd.f64
  val negBinLog : {logMu : Autograd.f64, alpha : Autograd.f64} -> Tensor.f64 -> Autograd.f64
  val categoricalLogit : {logits : Autograd.f64} -> Tensor.i64 -> Autograd.f64
  val mvNormalCholesky : {mean : Autograd.f64, chol : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val mvStudentTCholesky : {df : Autograd.f64, mean : Autograd.f64, chol : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val dirichlet : {alpha : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val multinomialLogit : {logits : Autograd.f64} -> Tensor.f64 -> Autograd.f64
  val wishartCholesky : {df : real, scaleChol : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val invWishartCholesky : {df : real, scaleChol : Autograd.f64} -> Autograd.f64 -> Autograd.f64
  val lkjCholesky : {eta : real} -> Autograd.f64 -> Autograd.f64
end
```

```sml
(* 3. `STATS_FORMULA` (`lib/stats/stats_formula_sig.sml`) *)
signature STATS_FORMULA =
sig
  datatype contrast_kind =
      ContrastTreatment of string option
    | ContrastSum
    | ContrastHelmert
    | ContrastPoly
    | ContrastDiff

  datatype lhs =
      LhsVar of string
    | LhsTransform of string * string
    | LhsSurv of {time : string, event : string}
    | LhsSurvInterval of {startCol : string, stopCol : string, event : string}
    | LhsNone

  datatype random_term = RandomTerm of {
    intercept : bool,
    slopes : string list,
    group : string list,       (* length > 1 => nested g1/g2 *)
    correlated : bool          (* `|` vs `||` *)
  }

  datatype smooth_kind = SmoothBspline | SmoothCubic | SmoothNatural | SmoothThinPlate

  type formula
  val parse : string -> formula
  val parseWithLimits : StatsError.limits -> string -> formula
  val toString : formula -> string
  val lhsOf : formula -> lhs
  val hasIntercept : formula -> bool
  val fixedTermNames : formula -> string list
  val randomTerms : formula -> random_term list
  val smoothTerms : formula -> {var : string, kind : smooth_kind, df : int} list
  val offsetVar : formula -> string option

  (* Basis & contrast matrices usable directly without `lib/relation` *)
  val contrastMatrix : contrast_kind -> int -> Tensor.f64
  val polyBasis : {degree : int, orthogonal : bool} -> Tensor.f64 -> Tensor.f64
  val bsplineBasis : {df : int, degree : int, knots : real vector option} -> Tensor.f64 -> Tensor.f64
  val naturalSplineBasis : {df : int, knots : real vector option} -> Tensor.f64 -> Tensor.f64
end
```

```sml
(* 4. `REGRESSION` & `GLM` (`lib/stats/{regression,glm}_sig.sml`) *)
signature REGRESSION =
sig
  datatype cov_type =
      CovClassical
    | CovHC0 | CovHC1 | CovHC2 | CovHC3 | CovHC4
    | CovHAC of {maxLag : int option, kernel : string}          (* "bartlett" | "parzen" | "qs" *)
    | CovCluster1 of Tensor.i64
    | CovCluster2 of Tensor.i64 * Tensor.i64
    | CovDriscollKraay of {timeIdx : Tensor.i64, maxLag : int option}

  datatype robust_norm = NormHuber of real | NormTukey of real | NormAndrews of real | NormHampel of real * real * real

  type coef_row = {
    name : string, estimate : real, se : real, stat : real, pValue : real,
    ciLo : real, ciHi : real, aliased : bool
  }

  type ols_fit
  type robust_fit
  type quantile_fit

  val fitOls : {x : Tensor.f64, y : Tensor.f64, weights : Tensor.f64 option,
                featureNames : string vector option, covType : cov_type, alpha : real} -> ols_fit
  val fitGls : {x : Tensor.f64, y : Tensor.f64, sigma : Tensor.f64,
                featureNames : string vector option, alpha : real} -> ols_fit
  val withCovType : cov_type -> ols_fit -> ols_fit
  val coefTable : ols_fit -> coef_row vector
  val params : ols_fit -> Tensor.f64
  val covParams : ols_fit -> Tensor.f64
  val fittedValues : ols_fit -> Tensor.f64
  val residuals : ols_fit -> Tensor.f64
  val summary : ols_fit -> {
    n : int, rank : int, dfModel : int, dfResid : int,
    rSquared : real, adjRSquared : real, fStat : real, fPValue : real,
    logLik : real, aic : real, aicc : real, bic : real, sigma : real
  }
  val predict : ols_fit -> {xNew : Tensor.f64, alpha : real}
                -> {mean : Tensor.f64, seMean : Tensor.f64, ciLo : Tensor.f64, ciHi : Tensor.f64,
                    piLo : Tensor.f64, piHi : Tensor.f64}
  val diagnostics : ols_fit -> {
    leverage : Tensor.f64, cooksD : Tensor.f64, dffits : Tensor.f64,
    studentizedResid : Tensor.f64, vif : Tensor.f64, durbinWatson : real
  }
  val breuschPagan : ols_fit -> {stat : real, df : int, pValue : real}
  val whiteTest : ols_fit -> {stat : real, df : int, pValue : real}
  val ramseyReset : {power : int} -> ols_fit -> {fStat : real, df1 : int, df2 : int, pValue : real}
  val breuschGodfrey : {lags : int} -> ols_fit -> {stat : real, df : int, pValue : real}
  val waldLinear : {rMat : Tensor.f64, qVec : Tensor.f64} -> ols_fit -> {stat : real, df : int, pValue : real}

  (* Robust M / MM & Inferential Quantile Regression *)
  val fitRobustM : {norm : robust_norm, maxIter : int, tol : real} -> {x : Tensor.f64, y : Tensor.f64, featureNames : string vector option} -> robust_fit
  val fitRobustMm : {seed : Word64.word} -> {x : Tensor.f64, y : Tensor.f64, featureNames : string vector option} -> robust_fit
  val robustCoefTable : robust_fit -> coef_row vector
  val fitQuantile : {tau : real, seMethod : string, bootstrapReps : int, seed : Word64.word, alpha : real}
                    -> {x : Tensor.f64, y : Tensor.f64, featureNames : string vector option} -> quantile_fit
  val quantileCoefTable : quantile_fit -> coef_row vector
  val quantilePredict : quantile_fit -> Tensor.f64 -> Tensor.f64
  val quantileDualityGap : quantile_fit -> real
end

signature GLM =
sig
  datatype link =
      LinkCanonical | LinkIdentity | LinkLog | LinkLogit | LinkProbit
    | LinkCloglog | LinkCauchit | LinkInverse | LinkInverseSq | LinkSqrt | LinkPower of real

  datatype family =
      FamGaussian | FamBinomial | FamQuasiBinomial | FamPoisson | FamQuasiPoisson
    | FamNegBin of real option         (* NONE => estimate theta by profile MLE like MASS::glm.nb *)
    | FamGamma | FamInverseGaussian | FamTweedie of real | FamBeta
    | FamZeroInflatedPoisson | FamZeroInflatedNegBin | FamHurdlePoisson | FamHurdleNegBin

  datatype residual_kind = ResidResponse | ResidPearson | ResidDeviance | ResidWorking | ResidAnscombe | ResidQuantile

  type glm_fit
  val fit : {
    family : family, link : link, x : Tensor.f64, y : Tensor.f64,
    trials : Tensor.f64 option, weights : Tensor.f64 option, offset : Tensor.f64 option,
    xInflate : Tensor.f64 option, featureNames : string vector option,
    covType : Regression.cov_type, maxIter : int, tol : real, alpha : real
  } -> glm_fit
  val coefTable : glm_fit -> Regression.coef_row vector
  val profileCi : {paramIdx : int, alpha : real} -> glm_fit -> real * real
  val residuals : residual_kind -> glm_fit -> Tensor.f64
  val summary : glm_fit -> {
    n : int, dfNull : int, dfResid : int, deviance : real, nullDeviance : real,
    pearsonChi2 : real, dispersion : real, theta : real option,
    logLik : real, aic : real, aicc : real, bic : real,
    pseudoR2McFadden : real, pseudoR2Nagelkerke : real, iterations : int, converged : bool
  }
  val predict : glm_fit -> {xNew : Tensor.f64, offsetNew : Tensor.f64 option, kind : string}
                -> {value : Tensor.f64, se : Tensor.f64}
  val likelihoodRatioTest : glm_fit * glm_fit -> {stat : real, df : int, pValue : real}
  val marginalEffects : {kind : string} -> glm_fit -> Regression.coef_row vector   (* "ame" | "mem" *)

  (* Discrete-Choice & Censored Models *)
  type mnlogit_fit
  type ordinal_fit
  type tobit_fit
  type heckman_fit
  val fitMultinomialLogit : {x : Tensor.f64, y : Tensor.i64, featureNames : string vector option, maxIter : int, tol : real} -> mnlogit_fit
  val fitOrdinal : {link : link, x : Tensor.f64, y : Tensor.i64, featureNames : string vector option, maxIter : int, tol : real} -> ordinal_fit
  val fitTobit : {lower : real option, upper : real option, x : Tensor.f64, y : Tensor.f64, featureNames : string vector option} -> tobit_fit
  val fitHeckman : {method : string, xOutcome : Tensor.f64, yOutcome : Tensor.f64, xSelect : Tensor.f64, selected : Tensor.i64} -> heckman_fit
end
```

```sml
(* 5. `BAYES_MODEL`, `MCMC` & `MCMC_DIAG` (`lib/stats/{bayes_model,mcmc,mcmc_diag}_sig.sml`) *)
signature BAYES_MODEL =
sig
  type param_spec = {name : string, bijector : Bijector.t}
  type t

  val build : {
    params : param_spec list,
    logProbVar : (string -> Autograd.f64) -> Autograd.f64,
    pointwiseLogLik : ((string -> Tensor.f64) -> Tensor.f64) option,
    generated : ((string -> Tensor.f64) * Random.gen -> (string * Tensor.f64) list * Random.gen) option
  } -> t

  (* Fast analytic `(logp, grad)` entry point bypassing Autograd when desired *)
  val buildAnalytic : {
    params : param_spec list,
    logProbAndGrad : Tensor.f64 -> real * Tensor.f64,
    pointwiseLogLik : ((string -> Tensor.f64) -> Tensor.f64) option
  } -> t

  (* brms-style hierarchical Bayesian GLM helper *)
  val bayesGlm : {family : Glm.family, link : Glm.link, x : Tensor.f64, y : Tensor.f64,
                  priorScale : real, featureNames : string vector option} -> t

  val paramSpecs : t -> param_spec list
  val unconstrainedDim : t -> int
  val evalUnconstrained : t -> Tensor.f64 -> real * Tensor.f64
  val constrain : t -> Tensor.f64 -> (string * Tensor.f64) list
  val unconstrain : t -> (string * Tensor.f64) list -> Tensor.f64
end

signature MCMC =
sig
  datatype mass_matrix = MassIdentity | MassDiagonal | MassDense

  type nuts_config = {
    nChains : int, nWarmup : int, nDraws : int, thin : int,
    targetAccept : real, maxTreeDepth : int, initStepSize : real option,
    massMatrix : mass_matrix, seed : Word64.word
  }

  type sample_stats = {
    lp : Tensor.f64,            (* `[nChains, nDraws]` *)
    divergent : Tensor.mask,    (* `[nChains, nDraws]` *)
    energy : Tensor.f64,        (* `[nChains, nDraws]` *)
    treeDepth : Tensor.i64,     (* `[nChains, nDraws]` *)
    acceptStat : Tensor.f64,    (* `[nChains, nDraws]` *)
    stepSize : Tensor.f64       (* `[nChains]` *)
  }

  type inference_data = {
    nChains : int,
    nDraws : int,
    posterior : (string * Tensor.f64) list,          (* each `[nChains, nDraws, ...]` *)
    logLikelihood : Tensor.f64 option,               (* `[nChains, nDraws, nObs]` *)
    posteriorPredictive : (string * Tensor.f64) list,
    sampleStats : sample_stats option
  }

  val defaultNutsConfig : nuts_config
  val sampleNuts : nuts_config -> BayesModel.t -> inference_data
  val sampleHmc : {nChains : int, nWarmup : int, nDraws : int, stepSize : real,
                   nLeapfrog : int, massMatrix : mass_matrix, seed : Word64.word} -> BayesModel.t -> inference_data
  val sampleAdaptiveMh : {nChains : int, nWarmup : int, nDraws : int, thin : int,
                          initScale : real, seed : Word64.word} -> BayesModel.t -> inference_data
  val sampleGibbs : {nChains : int, nWarmup : int, nDraws : int, thin : int,
                     blocks : (string * (Tensor.f64 * Random.gen -> Tensor.f64 * Random.gen)) list,
                     init : Tensor.f64, seed : Word64.word} -> inference_data
  val sampleSlice : {nChains : int, nWarmup : int, nDraws : int, width : real, maxSteps : int,
                     seed : Word64.word} -> BayesModel.t -> inference_data
  val sampleEnsemble : {nWalkers : int, nWarmup : int, nDraws : int, stretchA : real,
                        seed : Word64.word} -> BayesModel.t -> inference_data
  val sampleSmc : {nParticles : int, nMhSteps : int, essFraction : real, seed : Word64.word}
                  -> {priorSample : Random.gen -> Tensor.f64 * Random.gen,
                      priorLogProb : Tensor.f64 -> real,
                      logLik : Tensor.f64 -> real,
                      paramSpecs : BayesModel.param_spec list}
                  -> {idata : inference_data, logMarginalLik : real, temperatures : real vector}
end

signature MCMC_DIAG =
sig
  type param_summary = {
    name : string, mean : real, sd : real,
    hdiLo : real, hdiHi : real, q05 : real, median : real, q95 : real,
    mcseMean : real, mcseSd : real, essBulk : real, essTail : real, rHat : real
  }

  type loo_result = {
    elpdLoo : real, se : real, pLoo : real, looIc : real,
    paretoK : Tensor.f64, badKCount : int, pointwiseElpd : Tensor.f64
  }

  val summarize : {hdiProb : real} -> Mcmc.inference_data -> param_summary vector
  val rHat : Tensor.f64 -> real                      (* Vehtari 2021 rank-normalized split-R-hat *)
  val essBulk : Tensor.f64 -> real                   (* Geyer initial monotone sequence via FFT *)
  val essTail : Tensor.f64 -> real
  val ebfmi : Mcmc.inference_data -> real vector
  val hdi : {prob : real} -> Tensor.f64 -> real * real
  val geweke : {firstFrac : real, lastFrac : real} -> Tensor.f64 -> real
  val heidelbergerWelch : Tensor.f64 -> {passed : bool, startIdx : int, pValue : real, halfwidthPassed : bool}
  val psisLoo : Mcmc.inference_data -> loo_result
  val waic : Mcmc.inference_data -> {elpdWaic : real, se : real, pWaic : real, waic : real, pointwiseElpd : Tensor.f64}
  val looCompare : (string * loo_result) list -> {name : string, elpdLoo : real, elpdDiff : real, dSe : real, weight : real} vector
  val bridgeSampling : {seed : Word64.word} -> BayesModel.t * Mcmc.inference_data -> {logMarginalLik : real, relError : real}
  val bayesFactor : {logMl1 : real, logMl2 : real} -> real
  val sbc : {nSims : int, nRanks : int, seed : Word64.word}
            -> {priorSample : Random.gen -> Tensor.f64 * Random.gen,
                simData : Tensor.f64 * Random.gen -> 'data * Random.gen,
                fitPosterior : 'data * Random.gen -> Tensor.f64}
            -> {ranks : Tensor.i64, chi2Stat : real, pValue : real}
end
```

#### Summary of Remaining Sealed Signatures in `lib/stats`

- **`STATS_DATASET`:** Embedded NIST StRD (`nistNorris`, `nistPontius`, `nistLongley`, `nistFilip`, `nistWampler1`, `nistAtmWtAg`), `anscombe`, `lungSurvival`, `veteranSurvival`, `airPassengers`, `nileFlow`, `eightSchools`, `radonSubset`, plus deterministic synthetic generators (`makeLinearInference`, `makeGlmData`, `makeMixedData`, `makeSurvivalData`, `makeArimaSeries`, `makeGarchSeries`, `makeVarSeries`).
- **`STATS_DIST`:** Extended univariate & noncentral families (`NoncentralChiSquare`, `NoncentralT`, `NoncentralF`, `BetaBinomial`, `ZeroInflatedPoisson`, `ZeroInflatedNegBin`, `GEV`, `GPD`, `SkewNormal`, `VonMises`, `LogLogistic`, `BetaPrime`), `Truncated`/`Censored`/`Mixture`, `entropy`, `klDivergence`, `mleFit`, `momFit`; multivariate (`MvNormal`, `MvStudentT`, `Dirichlet`, `Multinomial`, `DirichletMultinomial`, `Wishart`, `InvWishart`, `LkjCholesky`, `MatrixNormal`); Copulas (`GaussianCopula`, `TCopula`, `Clayton`, `Gumbel`, `Frank`, `fitCopula`).
- **`HYPOTHESIS_TEST`, `RESAMPLE`, `POWER`:** Uniform `test_result = {method, statistic, df, pValue, ci, estimate, nullValue, alternative}` across all parametric, ANOVA, variance, proportion, correlation, contingency, GoF, and non-parametric tests; `pAdjust` (8 methods); `bootstrap` (`Percentile`/`Basic`/`Studentized`/`BCa`, block & parametric), `jackknife`, `permutationTest`; effect sizes and noncentral power/sample-size solvers.
- **`GAM`:** `smooth_spec` (`Bspline`/`Cubic`/`Natural`/`ThinPlate`/`TensorProd`), `fitGam {criterion = Gcv | Ubre | Reml}`, `predictGam`, `smoothTable` (`edf`, `refDf`, `stat`, `pValue`), `effectiveDf`.
- **`MIXED_EFFECTS`:** `random_spec` (`RandomIntercept`, `RandomSlope`, `Nested`, `Crossed`, `CovUnstructured`/`CovDiag`/`CovCompoundSym`/`CovAr1`), `fitLmer {reml : bool}`, `fixedEffects` (with `Satterthwaite` / `KenwardRoger` df), `randomEffects` (BLUPs + conditional variances), `varianceComponents`, `icc`, `lrtLmer`, `bootstrapLrtLmer`, `fitGlmer {nAgq : int}`, `fitGee {corrStruct = Indep | Exch | Ar1 | Unstruct}`.
- **`ECONOMETRICS` & `CAUSAL`:** `fitIv2sls`, `fitLiml`, `fitFuller`, `fitGmm`, `weakIvDiagnostics`, `hausmanTest`, `fitSur`, `fitThreeSls`, `fitPanelFe` (1-way & multi-way high-dim FE), `fitPanelRe`, `fitPanelFd`, `fitPanelBetween`, `fitArellanoBond`, `hausmanFeRe`; `did2x2`, `eventStudy`, `callawaySantAnna`, `propensityMatch`, `ipw`, `aipw`, `rddSharp`, `rddFuzzy`, `mccraryDensityTest`, `syntheticControl`.
- **`SURVIVAL`:** `kaplanMeier`, `nelsonAalen`, `turnbullEm`, `aalenJohansen`, `logRank` / `survDiff` (Peto–Peto, Gehan–Wilcoxon, Tarone–Ware, Fleming–Harrington $G^\rho$), `grayTest`, `fitCoxPh` (Breslow/Efron/Exact, `(start, stop, event)`, strata, ridge, residuals, `coxZph`, `concordance`, `baselineHazard`), `fitFineGray`, `fitAft` (Weibull/Exponential/LogNormal/LogLogistic/GenGamma), `fitGammaFrailty`.
- **`STATE_SPACE` & `TIME_SERIES`:** `ssm_spec`, `kalmanFilter`, `rtsSmooth`, `simulationSmooth`, `fitStructural`, `fitMarkovSwitching`; `acf`, `pacf`, `ccf`, `ljungBox`, `adfTest`, `kpssTest`, `phillipsPerron`, `zivotAndrews`, `grangerCausality`, `decompose`, `stl`, `hpFilter`, `periodogram`, `welchPsd`, `fitArima`, `fitSarimax`, `autoArima`, `forecastArima`, `fitEts`, `fitVar`, `fitSvar`, `irf`, `fevd`, `johansenTest`, `fitVecm`, `archLmTest`, `fitGarch` (`Garch`/`Egarch`/`GjrGarch`/`Aparch` × `Normal`/`StudentT`/`SkewT`/`Ged`), `fitDccGarch`.
- **`BAYESIAN`, `STATS_PRETTY`, `STATS_REPL`:** Conjugate analytic posteriors, `fitMap`, `laplaceApprox`, `fitAdvi` (`MeanField`/`FullRank` + PSIS-$\hat{k}$); `Pretty.doc` formatters & `stargazer` multi-model table renderer (`Ascii` | `Markdown` | `LaTeX` | `Html`); `installPrinters : unit -> unit` auto-registered in `rune-repl`.

---

### Companion Library 1: `lib/stats/relation/library.build` (`1` Sealed `RuneOnly` Module)

```sml
(* Relational DataFrame, Wilkinson formula materialization, CalendarSeries
   extraction, and broom-style tidy/glance/augment tables (docs/plans/lib/stats.md). *)
requires collections unicode calendar tensor math/float math/stats relation stats end
exports (signature STATS_REL, structure StatsRel)
annotate "demand" in
  stats_rel_sig.sml
  stats_rel.sml
end
```

- **`STATS_REL`:**
  - `datatype na_action = DropNa | FailNa`
  - `modelMatrix : {formula : StatsFormula.formula, contrasts : (string * StatsFormula.contrast_kind) list, naAction : na_action} -> Rel.t -> {y : Tensor.f64 option, x : Tensor.f64, offset : Tensor.f64 option, featureNames : string vector, keptRows : Tensor.i64}`
  - `mixedModelData`, `survivalData`, `panelData`, and `timeSeriesColumn` (ordering by `CivilDate`/`DateTime` columns or `CalendarSeries`!).
  - Formula-driven convenience wrappers (`lmRel`, `glmRel`, `gamRel`, `lmerRel`, `glmerRel`, `coxPhRel`, `kmRel`).
  - `broom`-style `tidyOls`/`tidyGlm`/`tidyLmer`/`tidyCoxPh`/`tidyArima`/`tidyGarch`/`tidyMcmc`, `glance*`, and `augment*` returning typed `Rel.t` tables.

---

### Companion Library 2: `lib/stats/io/library.build` (`3` Sealed `RuneOnly` Modules)

```sml
(* Bomb-bounded model persistence (.rstat), streaming CmdStan CSV draws codec,
   and ArviZ-compatible InferenceData JSON/.npz interchange (docs/plans/lib/stats.md). *)
requires collections binary unicode io json tensor tensor/io math/float math/stats stats end
exports (signature STATS_PERSIST, structure StatsPersist,
         signature STATS_STAN_CSV, structure StatsStanCsv,
         signature STATS_ARVIZ_JSON, structure StatsArvizJson)
annotate "demand" in
  stats_persist_sig.sml
  stats_persist.sml
  stats_stan_csv_sig.sml
  stats_stan_csv.sml
  stats_arviz_json_sig.sml
  stats_arviz_json.sml
end
```

- **`STATS_PERSIST`:** Versioned `.rstat` JSON + `.safetensors`/binary persistence (`encode*`/`decode*`/`readFile`/`writeFile`/`inspectHeader`) for OLS, GLM, GAM, LMM/GLMM, Cox/AFT, ARIMA/VAR/GARCH, and `InferenceData`, enforcing `StatsError.limits` pre-allocation.
- **`STATS_STAN_CSV`:** Constant-memory streaming CmdStan CSV reader/writer preserving `#` adaptation metadata (`lp__`, `accept_stat__`, `stepsize__`, `treedepth__`, `n_leapfrog__`, `divergent__`, `energy__`, `param.1.2` column names), directly readable by R `posterior`/`bayesplot` and Python `ArviZ`!
- **`STATS_ARVIZ_JSON`:** ArviZ-compatible `InferenceData` JSON metadata + `.npz` tensor archive reader/writer over `lib/json` and `lib/tensor/io`.

---

### Companion Library 3: `lib/stats/plot/library.build` (`2` Sealed `RuneOnly` Modules)

```sml
(* Publication-grade statistical, survival, time-series, and ArviZ/bayesplot
   Bayesian diagnostic visualizations over lib/plot and lib/viz (docs/plans/lib/stats.md). *)
requires collections color geom2d font image draw viz plot tensor math/float math/stats stats end
exports (signature STATS_PLOT_THEME, structure StatsPlotTheme,
         signature STATS_PLOT, structure StatsPlot)
annotate "demand" in
  stats_plot_theme_sig.sml
  stats_plot_theme.sml
  stats_plot_sig.sml
  stats_plot.sml
end
```

- **`STATS_PLOT`:** Produces `Plot.figure` (`= VizFigure.t`) values directly exportable to SVG (`SvgDraw`), PNG (`Png`), and PDF (`PdfDraw`):
  - **Regression & Mixed Models:** `regressionDiagnostics4Panel` (Residuals vs Fitted, Normal Q-Q, Scale-Location, Residuals vs Leverage + Cook's $D$ contours), `coefForestPlot`, `caterpillarPlot` (random-effect BLUPs w/ 95% intervals), `gamSmoothPlot`, `eventStudyPlot`, `rddPlot`.
  - **Survival:** `kaplanMeierPlot` (step survival curves, shaded CIs, censoring ticks, log-rank $p$, at-risk table), `competingRisksPlot` (Aalen–Johansen CIF), `schoenfeldPlot`.
  - **Time Series:** `correlogramPlot` (ACF + PACF with Bartlett/white-noise bands), `stlPlot` (4-panel data/trend/seasonal/remainder), `forecastFanPlot` (80%/95% fan intervals), `irfGridPlot`, `volatilityPlot`.
  - **Bayesian (`bayesplot` / ArviZ):** `tracePlot`, `rankHistPlot` (Vehtari rank histogram), `posteriorRidgePlot`, `posteriorForestPlot` (HDI/ETI intervals), `pairDivergencePlot` (scatter/KDE matrix highlighting NUTS divergences), `energyBfmiPlot`, `ppcOverlayPlot`, and `paretoKPlot` (PSIS-LOO $\hat{k}$ thresholds at $0.5$ and $0.7$).

---

## External-Library Counterparts & Parity Matrix (`docs/plans/math/math.md`)

| Rune `lib/stats*` API | R Ecosystem (`CRAN`) | Python (`SciPy`/`statsmodels`/PyMC) | C / Rust / Go | Julia (`Pkg.jl`) |
|---|---|---|---|---|
| `Dist` + `StatsDist` + `Bijector` | `stats` `d/p/q/r*`, `MASS`, `mvtnorm`, `copula`, `extraDistr` | `scipy.stats`, `scipy.special`, `pytensor`/`torch.distributions` | `statrs`, `gsl_randist`, `gonum/stat/distuv` | `Distributions.jl`, `Copulas.jl`, `Bijectors.jl` |
| `StatsFormula` + `StatsRel` | `stats::model.matrix`, `lme4::findbars`, `broom::{tidy,glance,augment}` | `patsy`, `formulaic`, `pandas` | — | `StatsModels.jl` (`@formula`) |
| `HypothesisTest`, `Resample`, `Power` | `stats::{t,wilcox,fisher,shapiro,ks,chisq}.test`, `car::Anova`, `boot`, `pwr`, `qvalue` | `scipy.stats`, `statsmodels.stats` | `libapophenia`, `statrs`, `gonum/stat` | `HypothesisTests.jl`, `MultipleTesting.jl`, `Bootstrap.jl` |
| `Regression`, `Glm`, `Gam` | `stats::{lm,glm}`, `sandwich`, `lmtest`, `MASS::{glm.nb,polr,rlm}`, `quantreg::rq`, `mgcv::gam`, `betareg`, `pscl`, `AER::tobit` | `statsmodels.{OLS,WLS,GLS,GLM,QuantReg,RLM,MNLogit,OrderedModel}`, `pygam` | `libgretl` | `GLM.jl`, `QuantileRegressions.jl` |
| `MixedEffects` | `lme4::{lmer,glmer}`, `nlme::lme`, `lmerTest`, `geepack::geeglm` | `statsmodels.{MixedLM,GEE}` | — | `MixedModels.jl` |
| `Econometrics`, `Causal` | `AER::ivreg`, `fixest::feols`, `plm`, `gmm`, `systemfit`, `did`, `rdrobust`, `Synth`, `MatchIt` | `linearmodels`, `statsmodels.sandbox`, `doubleml`, `rdrobust` | `libgretl` | `FixedEffectModels.jl`, `Econometrics.jl` |
| `Survival` | `survival::{survfit,survdiff,coxph,cox.zph,survreg}`, `cmprsk::{cuminc,crr}`, `interval` | `lifelines`, `scikit-survival` | — | `Survival.jl` |
| `StateSpace`, `TimeSeries` | `stats::{arima,stl,HoltWinters,acf,pacf}`, `forecast::{auto.arima,ets}`, `tseries`, `vars`, `urca::ca.jo`, `rugarch`, `rmgarch`, `KFAS` | `statsmodels.tsa.{statespace,arima,vector_ar,regime_switching}`, `arch` | `libgretl`, `octave-tsa` | `StateSpaceModels.jl`, `ARCHModels.jl`, `TimeSeries.jl` |
| `BayesModel`, `Mcmc`, `Bayesian`, `McmcDiag` | `rstan`, `cmdstanr`, `brms`, `rjags`, `MCMCpack`, `coda`, `posterior`, `loo`, `bridgesampling`, `SBC` | `pymc`, `cmdstanpy`, `emcee`, `arviz`, `numpyro` | `Stan` (C++) | `Turing.jl`, `DynamicHMC.jl`, `MCMCChains.jl`, `ParetoSmooth.jl` |
| `StatsPretty`, `StatsStanCsv`, `StatsPlot` | `stargazer`, `modelsummary`, `bayesplot`, `survminer`, `ggplot2` | `arviz.plot_*`, `statsmodels.iolib.summary2` | — | `ArviZ.jl`, `RegressionTables.jl` |

---

## Security, Resource Hardening & 16 MiB Fixed-Heap Bomb Proof (`lib/stats/@bomb-bound`)

`tests/runner/stats-bomb-bound.sml` (wired as `lib-stats-bomb-bound` / `lib/stats/@bomb-bound` in `tests/runner/tools.sml`, executing under `runevm --heap 16M`) proves:

1. **Adversarial Formula, Data & File Bombs Rejected Pre-Allocation (`LimitExceeded` / `InvalidFormat` / `InvalidFormula`):**
   - Pathological `StatsFormula` expansion bomb `(a + b + c + d + e + f + g + h + i + j)^8` or deeply nested `((((...))))` exceeding `maxFormulaTerms` / `maxFormulaDepth` rejected in $O(1)$ stack/memory before materializing design matrices.
   - `.rstat` JSON/`.safetensors` and ArviZ `.json`/`.npz` files claiming `nDraws = 1_000_000_000` or `nChains = 100_000` or exceeding `maxJsonDepth` rejected pre-allocation.
   - Adversarial CmdStan CSV with 100,000 header columns, malformed `#` comments, `NaN`/`Inf` draws, or truncated rows rejected during streaming without buffering the file.
   - Exact Fisher $r \times c$ / permutation enumeration claiming $> \text{maxExactStates}$ rejected cleanly or bounded without exponential blowup.
   - `NonFiniteInput` fast-fail on `NaN`/`Inf` in `Regression`, `Glm`, `Gam`, `MixedEffects`, `Survival`, `TimeSeries.fitGarch`, and `Mcmc` (never infinite IRLS/EM/L-BFGS/NUTS leapfrog loops; while `StateSpace.kalmanFilter` handles legitimate `NaN` missing observations safely!).
2. **Bounded-Memory Streaming Execution under 16 MiB Heap:**
   - Streaming CmdStan CSV ingestion (`StatsStanCsv.readSource`) + Welford/FFT diagnostics (`McmcDiag.summarize`) over multi-chain draws (e.g., 4 chains × 2,000 draws × 20 parameters) run smoothly inside `runevm --heap 16M`.

---

## Verification Strategy & 3-Tier Multi-Oracle Conformance (`bin/rune-external statsconf`)

### 1. Unit, QuickCheck, NIST StRD, SBC & Mathematical Certificate Suites

- **NIST StRD Certified Reference Benchmarks (Zero External Dependency):**
  - Linear regression: `Norris`, `Pontius`, `Longley` (collinear macroeconomics), `Filip` (degree-10 polynomial), `Wampler1` — verified to $\ge 10$–$14$ significant digits against NIST certified values!
  - One-way ANOVA: `AtmWtAg` & shifted-mean datasets — verified against NIST certified $F$-statistic and residual SS!
- **Exact Mathematical Optimality & Conservation Certificates (Zero External Dependency):**
  - **IRLS / GLM / Cox / AFT / GARCH Score Certificate:** $\|\nabla_\beta \ell(\hat{\beta})\|_\infty \le 10^{-8}$ at every converged MLE!
  - **Quantile Regression Dual KKT Certificate:** primal objective equals dual objective (`quantileDualityGap <= 1e~9`) and subgradient balance holds.
  - **Mixed-Effects REML Profile Gradient Certificate:** $|\nabla_\theta d_{\text{REML}}(\hat{\theta})| \le 10^{-6}$ on interior optima, exact agreement between sparse Cholesky and dense reference determinant.
  - **Bijector & `LogProb` Gradient Certificate:** `GradCheck.check` central-difference parity $< 10^{-7}$ on every `Bijector.forwardVar`/`logAbsDetJacobianVar` and every `LogProb` family + round-trip `inverse (forward u) = u`.
  - **Exact Conjugate Posterior Recovery:** `Mcmc.sampleNuts`, `sampleHmc`, `sampleAdaptiveMh`, `sampleSlice`, `sampleEnsemble`, `sampleSmc`, and `Bayesian.fitAdvi` match closed-form `Bayesian` conjugate means, variances, and exact log marginal likelihoods (SMC & Bridge Sampling) within MCSE bounds!
  - **Simulation-Based Calibration (SBC):** Rank histograms for NUTS, HMC, Adaptive MH, Slice, and SMC pass uniformity ($\chi^2$ / KS) across hierarchical and constrained models — mathematically certifying zero detailed-balance or Jacobian bugs!
  - **Kalman Filter / RTS Smoother Identity:** Missing-`NaN` filter log-likelihood equals exact marginalized multivariate Gaussian log-likelihood over observed indices; ARMA Kalman MLE matches exact Toeplitz Gaussian likelihood!

### 2. 3-Tier Conformance Runner (`bin/rune-external statsconf`)

Wired into `tests/runner/statsconf.sml`, `tests/runner/external-main.sml`, and `Makefile`:

- **Tier 1 (`--no-oracle`, CI-ready offline):** Deterministic golden KATs across all 24 `lib/stats` modules, NIST StRD certified benchmarks, all mathematical optimality/KKT/score/`gradCheck`/conjugate/SBC certificates, `.rstat`/CmdStan CSV/ArviZ JSON round-trips, and `StatsRel`/`StatsPlot` goldens.
- **Tier 2 (Live Locally-Installed R 4.3.3 + NumPy 1.26 / SciPy 1.11 — enforced by `--require-oracles`):**
  1. **R 4.3.3 (`stats`, `MASS`, `nlme`, `mgcv`, `survival`, `boot`, `splines`):**
     - Hypothesis tests: `t.test`, `wilcox.test`, `fisher.test` ($2 \times 2$ & $r \times c$), `chisq.test`, `mcnemar.test`, `mantelhaen.test`, `shapiro.test`, `ks.test`, `kruskal.test`, `friedman.test`, `cor.test` (Pearson/Spearman/Kendall), `p.adjust` (Holm/Hochberg/Hommel/Bonferroni/BH/BY), `power.t.test`, `power.prop.test`.
     - Regression/GLM/GAM/Mixed: `lm` (coefficients, SEs, leverage, Cook's $D$, `anova`), `glm` (Binomial/Poisson/Gamma/InverseGaussian + profile CIs), `MASS::glm.nb`, `MASS::polr`, `MASS::rlm`, `nlme::lme` (REML/ML random intercepts & slopes), `mgcv::gam` (GCV/REML edf & fitted values), `boot::boot.ci` (BCa).
     - Survival: `survival::survfit` (Kaplan–Meier + Greenwood & log-log CIs + left-truncation), `survival::survdiff` (Log-rank & Peto–Peto), `survival::coxph` (Breslow/Efron/Exact, stratified, `(start, stop, event)`), `survival::cox.zph`, `survival::survreg` (Weibull/LogNormal/LogLogistic AFT).
     - Time Series: `stats::acf`, `pacf`, `Box.test` (Ljung–Box), `stl`, `HoltWinters`, `stats::arima` (exact Kalman MLE log-likelihood, coefficients, forecasts).
  2. **Python 3 (`NumPy 1.26.4` + `SciPy 1.11.4`):**
     - `scipy.special` (`polygamma`, `erfcx`, `log_ndtr`, `owens_t`, `iv`/`ive`, `kv`/`kve`), `scipy.integrate.quad` (finite & infinite intervals), `scipy.stats` (discrete & noncentral `ncx2`/`nct`/`ncf` PDF/CDF/PPF, `skewnorm`, `vonmises`, `genextreme`, `genpareto`, `anderson`, `cramervonmises`, `levene`, `bartlett`, `fligner`, `mannwhitneyu`, `kendalltau`, `multivariate_normal`, `dirichlet`, `wishart`, `invwishart`).
- **Tier 3 (Auto-Detected Optional Oracles — enforced by `--with-optional-oracles`):**
  - `statsmodels` (`HC0`–`HC4`/HAC/Cluster SEs, `SARIMAX`, `VAR`/`SVAR`/`VECM` Johansen, `GEE`, `QuantReg`, `Tobit`), `lme4` (crossed `lmer` & AGHQ `glmer`), `arch` (`GARCH`/`EGARCH`/`GJR-GARCH`), `lifelines` (Aalen–Johansen, Fine–Gray), and `arviz` / `cmdstan` (PSIS-LOO, Vehtari rank-$\hat{R}$, Bulk/Tail-ESS, CmdStan CSV cross-loading).

---

## Standalone `RuneOnly` Examples (`examples/stats/`, `M22`)

1. `examples/stats/hypothesis_power_and_bca.build` — Complete biostatistical analysis pipeline: normality & variance checks, Student/Welch $t$ and Type III factorial ANOVA with Tukey HSD, exact Fisher & Mann–Whitney U (Hodges–Lehmann CI), Benjamini–Hochberg/Storey $q$ FDR, BCa bootstrap CI, and exact noncentral sample-size curve.
2. `examples/stats/glm_gam_stargazer_report.build` — Ingests a `Rel.t` dataset via `StatsRel` Wilkinson formulas, fits OLS (with HC3 & clustered SEs), Negative Binomial GLM (`MASS::glm.nb`), and REML-selected penalized spline GAM, renders a publication LaTeX/Markdown Stargazer comparison table (`StatsPretty`), and exports 4-panel regression diagnostics & GAM smooths via `StatsPlot` → SVG.
3. `examples/stats/mixed_effects_lme4_panel.build` — Fits nested and crossed REML `MixedEffects.lmer` (sleepstudy/multi-level school benchmark) with Satterthwaite & Kenward–Roger df, ICC, and BLUP caterpillar plot (`StatsPlot.caterpillarPlot`), alongside high-dimensional multi-way Panel FE & 2SLS/GMM IV (`Econometrics`) with Hausman & Hansen $J$ tests.
4. `examples/stats/causal_did_rdd_synth.build` — End-to-end quasi-experimental causal inference comparing staggered Callaway–Sant'Anna DiD event study, Doubly-Robust AIPW, sharp local-linear RDD with CCT bandwidth + McCrary test, and Synthetic Control with placebo inference, plotting event-study & RDD discontinuities via `StatsPlot`.
5. `examples/stats/survival_cox_competing_risks.build` — Clinical survival analysis on `StatsDataset.lungSurvival` & `veteranSurvival`: Kaplan–Meier with Greenwood/log-log CIs & RMST, stratified Log-rank test, Efron Cox PH with Schoenfeld Grambsch–Therneau PH check, Fine–Gray competing risks, and Weibull AFT, rendering Kaplan–Meier risk-table curves via `StatsPlot.kaplanMeierPlot` → PNG/SVG.
6. `examples/stats/timeseries_sarimax_var_garch.build` — Econometric time-series workflow on `airPassengers` / `nileFlow` and synthetic macro/returns panels: ADF/KPSS, STL decomposition, `autoArima` SARIMAX forecast fan chart, Johansen cointegration & SVAR impulse responses (IRF), and Student-$t$ GJR-GARCH + DCC-GARCH volatility modeling, plotted via `StatsPlot`.
7. `examples/stats/bayesian_eight_schools_nuts.build` — Centered vs. non-centered hierarchical **Eight Schools** model specified in `BayesModel` (with `lib/autograd` + `Bijector`), sampled via 4-chain Stan-style **NUTS**, compared against **ADVI** and **Tempered SMC** + **Bridge Sampling** Bayes factors, verified via Vehtari rank-$\hat{R}$, Bulk/Tail-ESS, and **PSIS-LOO-CV**, exported to CmdStan CSV (`StatsStanCsv`) & ArviZ JSON (`StatsArvizJson`), and plotted via `StatsPlot` (trace, rank histogram, divergence pairs, Pareto-$\hat{k}$).
8. `examples/stats/copula_and_bayesian_glm_rel.build` — Multivariate tail dependence modeling with Student-$t$/Clayton/Gumbel copulas (`StatsDist`) paired with a `brms`-style hierarchical Bayesian logistic regression (`BayesModel.bayesGlm`) directly over `Rel.t` (`StatsRel.tidyMcmc`), persisting models to `.rstat` (`StatsPersist`) and checking posterior predictive overlays (`StatsPlot.ppcOverlayPlot`).

---

## Repository Wiring & Verification Checklist (`M22`)

- **Build & Docs Wiring (`Makefile`):**
  - Append `stats stats/relation stats/io stats/plot` to `REPL_LIBS` (keeping `stats` in `DOC_LIBS` and adding `stats/relation stats/io stats/plot` to `DOCS_DEDICATED_LIBS`).
  - Update `DOCS_MATH_STATS` to include `--library-docs random ../../random` (reflecting `M1`'s `lib/random` addition).
  - Add `docs_lib` clause for `stats` (`collections random unicode pretty tensor math/float math/stats autograd`).
  - Add dedicated `DOCS_STATS_RELATION` (`--out docs/lib/stats-relation`), `DOCS_STATS_IO` (`--out docs/lib/stats-io`), and `DOCS_STATS_PLOT` (`--out docs/lib/stats-plot`) targets (plus `--check` lines in `check-docs-generated`), mirroring `DOCS_ML_*`.
  - Add `--library-page stats`, `--library-page stats/relation stats-relation`, `--library-page stats/io stats-io`, and `--library-page stats/plot stats-plot` under `Area: Mathematics, time, and finance` in `DOCS_OVERVIEW`.
  - Add `tests/runner/statsconf.sml` to `EXTERNAL_SRCS`.
- **Test Runner, Policy & Components (`tests/runner/`, `AGENTS.md`):**
  - Update `"math/stats"` dependencies in `tests/runner/tools.sml` to include `"random"`, and register `lib-stats-bomb-bound` (`tests/runner/stats-bomb-bound.sml`).
  - Register `statsconf` dispatch in `tests/runner/external-main.sml`.
  - Add component rules for `lib/stats/*`, `lib/stats/relation/*`, `lib/stats/io/*`, `lib/stats/plot/*`, `tests/lib/stats/*`, `examples/stats/*`, `tests/runner/stats*`, and `tests/repl/library_stats*` to `tests/runner/components.tsv`.
  - Register all 8 `examples/stats/*.build` as `RuneOnly` in `tests/runner/exampleprojects.sml`.
  - Add `lib/stats`, `lib/stats/relation`, `lib/stats/io`, `lib/stats/plot`, `examples/stats/`, and `bin/rune-external statsconf` / `tests/runner/statsconf.sml` to the `RuneOnly` policy paragraph in `AGENTS.md`.
  - Keep `tests/runner/libhosts.sml`, `rune.plan`, `runeopt.plan`, `runeisa.plan`, `runeffi.plan`, `runedoc.plan`, `runtime/`, and `src/isa/` **completely untouched**.
- **Final Verification Gates (under WSL2 `systemd-run` memory caps):**
  1. `make docs && make check-docs` (zero doc-comment warnings, zero sealing leaks, `lib/stats*` under `Area: Mathematics, time, and finance` in `docs/lib/README.md`).
  2. `bin/rune-test run -j 6 --level milestone --component math/float --component math/stats --component autograd --component stats --component stats/relation --component stats/io --component stats/plot --changed`.
  3. `bin/rune-test run -j 4 --test lib/stats/@bomb-bound` (16 MiB fixed-heap bomb proof).
  4. `bin/rune-test run -j 4 --suite repl --filter library_stats` (REPL pretty-printer integration).
  5. `bin/rune-external statsconf --no-oracle` and `bin/rune-external statsconf --require-oracles` (live R 4.3.3 `stats`/`MASS`/`nlme`/`mgcv`/`survival`/`boot` + NumPy 1.26 / SciPy 1.11 + auto-detected Tier-3 cross-checks).
