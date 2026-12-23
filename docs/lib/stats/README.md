# Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference

Pure Standard ML '97 statistical modeling, econometrics, survival analysis,
time series, and Bayesian MCMC inference foundations, datasets, and extended
probability distributions.

Provides [`StatsError`](str/StatsError.md) for structured diagnostic error codes and pre-allocation
resource limits; [`StatsDataset`](str/StatsDataset.md) for embedded NIST StRD certified regression and
ANOVA benchmarks, classic survival, time-series, and hierarchical datasets, and
deterministic synthetic data generators; and [`StatsDist`](str/StatsDist.md) for extended and
noncentral univariate distributions, distribution combinators (`Truncated`,
`Censored`, `Mixture`), information-theoretic measures and parameter fitting,
multivariate distributions (`MvNormal`, `MvStudentT`, `Dirichlet`,
`Multinomial`, `DirichletMultinomial`, `Wishart`, `InvWishart`, `LkjCholesky`,
`MatrixNormal`), and parametric copulas (`GaussianCopula`, `TCopula`,
`Clayton`, `Gumbel`, `Frank`).

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics, time, and finance

| Signature |  |
| --- | --- |
| [`BAYESIAN`](sig/BAYESIAN.md) | Analytic conjugate Bayesian posterior families, MAP optimization, Laplace approximation, and Mean-Field / Full-Rank ADVI with PSIS-k diagnostics. |
| [`BAYES_MODEL`](sig/BAYES_MODEL.md) | Composable differentiable Bayesian probability models over [`Bijector.t`](sig/BIJECTOR.md#type-t) and `Autograd.f64` with optional analytic gradients, pointwise log-likelihoods, generated quantities, and `brms`\-style GLM/GLMM builders. |
| [`BIJECTOR`](sig/BIJECTOR.md) | Differentiable unconstrained-to-constrained bijectors with exact log-abs-det Jacobians over `Tensor.f64` and `Autograd.f64`. |
| [`CAUSAL`](sig/CAUSAL.md) | Causal inference estimators: 2x2 DiD, TWFE event studies, Callaway-Sant'Anna staggered DiD with Rademacher uniform bands, propensity matching, IPW, AIPW, sharp/fuzzy local-linear RDD with IK/CCT &amp; McCrary, and synthetic control. |
| [`ECONOMETRICS`](sig/ECONOMETRICS.md) | Instrumental-variables estimation (2SLS, LIML, Fuller, 2-step/iterated/CUE GMM, weak-IV &amp; overidentification diagnostics), SUR/3SLS systems, and panel models (multi-way FE, Swamy-Arora/Nerlove RE, FD, Between, Arellano-Bond). |
| [`GAM`](sig/GAM.md) | Penalized spline Generalized Additive Models ([`GAM`](sig/GAM.md)): P-splines, cubic regression splines, natural cubic splines, thin-plate regression splines, 2D tensor-product smooths, PIRLS, and GCV/UBRE/REML smoothing selection. |
| [`GLM`](sig/GLM.md) | Generalized Linear Models (IRLS across 13 exponential-dispersion, quasi-likelihood, Tweedie, Beta, zero-inflated, and hurdle families), profile likelihood confidence intervals, marginal effects, and discrete-choice / censored models (Multinomial Logit, Ordinal, Tobit, Heckman). |
| [`HYPOTHESIS_TEST`](sig/HYPOTHESIS_TEST.md) | Parametric, non-parametric, contingency, goodness-of-fit, post-hoc, and multiple-testing hypothesis tests with exact p-values and confidence intervals. |
| [`LOG_PROB`](sig/LOG_PROB.md) | Differentiable scalar total log-probability functions over `Autograd.f64` for univariate, discrete-observation, and multivariate distributions. |
| [`MCMC`](sig/MCMC.md) | Multi-chain Bayesian MCMC samplers: Stan-style windowed multinomial NUTS, fixed-step HMC, Haario-Saksman-Tamminen Adaptive MH, block/Metropolis-within- Gibbs, Neal Slice, Goodman-Weare Ensemble (`emcee`), and Tempered SMC. |
| [`MCMC_DIAG`](sig/MCMC_DIAG.md) | ArviZ/Stan-compatible MCMC convergence diagnostics, information criteria, model comparison, bridge sampling marginal likelihoods, and Simulation-Based Calibration (`sbc`). |
| [`MIXED_EFFECTS`](sig/MIXED_EFFECTS.md) | Linear and generalized linear mixed-effects models (`lmer` via sparse-Cholesky profiled REML/ML, `glmer` via PIRLS with Laplace and Adaptive Gauss-Hermite Quadrature) and Generalized Estimating Equations (`fitGee`). |
| [`POWER`](sig/POWER.md) | Effect-size estimators (Cohen's d, Hedges' g, Glass's delta, eta^2, omega^2, Cramer's V, Cohen's h, odds ratio) and exact noncentral power and sample-size solvers for t, proportion, ANOVA, chi-square, and correlation tests. |
| [`REGRESSION`](sig/REGRESSION.md) | Inferential linear regression (`OLS`/`WLS`/`GLS`), classical and sandwich covariances (`HC0`\--`HC4`, Newey-West HAC, 1-/2-way Cluster, Driscoll-Kraay), regression diagnostics and specification tests, robust M/MM estimators, and Portnoy-Koenker Frisch-Newton quantile regression. |
| [`RESAMPLE`](sig/RESAMPLE.md) | Non-parametric, block, and parametric bootstrap resampling, percentile/basic/ normal/studentized/BCa confidence intervals, jackknife estimation, and exact or Monte Carlo permutation tests. |
| [`STATE_SPACE`](sig/STATE_SPACE.md) | Linear Gaussian state-space models: Joseph-stabilized Kalman filter with exact missing-`NaN` projection and exact diffuse initialization, RTS state and disturbance smoothers, Durbin-Koopman simulation smoother, structural time series, and Hamilton-Kim Markov-switching autoregressive models. |
| [`STATS_DATASET`](sig/STATS_DATASET.md) | Embedded NIST StRD certified regression and ANOVA benchmarks, classic survival, time-series, and hierarchical datasets, and deterministic synthetic data generators. |
| [`STATS_DIST`](sig/STATS_DIST.md) | Extended and noncentral univariate distributions, distribution combinators (`Truncated`, `Censored`, `Mixture`), information theory and MLE/MoM fitting, multivariate distributions, and parametric copulas. |
| [`STATS_ERROR`](sig/STATS_ERROR.md) | Structured diagnostic error codes, exception, and pre-allocation resource limits shared across `lib/stats`, `lib/stats/relation`, `lib/stats/io`, and `lib/stats/plot`. |
| [`STATS_FORMULA`](sig/STATS_FORMULA.md) | Wilkinson/R/lme4/survival statistical formula AST, depth- and term-bounded parser, contrast matrices, and polynomial/spline basis builders. |
| [`STATS_PRETTY`](sig/STATS_PRETTY.md) | Pretty-printing documents and publication tables (`ASCII`, `Markdown`, `LaTeX`, and `HTML`) for hypothesis tests, regression, GLMs, GAMs, mixed models, econometrics, survival, time series, and Bayesian MCMC diagnostics. |
| [`STATS_REPL`](sig/STATS_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for opaque statistical model types in `lib/stats`. |
| [`SURVIVAL`](sig/SURVIVAL.md) | Non-parametric survival estimators (Kaplan-Meier, Nelson-Aalen, Turnbull EM, Aalen-Johansen), log-rank and Gray tests, Cox PH and Fine-Gray models, parametric AFT, and shared Gamma frailty models. |
| [`TIME_SERIES`](sig/TIME_SERIES.md) | Time series diagnostics, seasonal decomposition, ARIMA/SARIMAX/autoArima/ETS forecasting, VAR/SVAR/IRF/FEVD/Johansen/VECM multivariate analysis, and ARCH-LM, GARCH/EGARCH/GJR-GARCH/APARCH, and DCC-GARCH volatility models. |

---

<sub>Generated by runedoc; do not edit.</sub>
