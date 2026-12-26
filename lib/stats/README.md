# Statistical Modeling, Econometrics, Survival, Time Series & Bayesian Inference

<!-- Area: Numerical computing and statistics -->

Pure Standard ML '97 statistical modeling, econometrics, survival analysis,
time series, and Bayesian MCMC inference foundations, datasets, and extended
probability distributions.

Provides `StatsDataset` for embedded NIST StRD certified regression and
ANOVA benchmarks, classic survival, time-series, and hierarchical datasets, and
deterministic synthetic data generators; `StatsDist` for extended and
noncentral univariate distributions, distribution combinators (`Truncated`,
`Censored`, `Mixture`), information-theoretic measures and parameter fitting,
multivariate distributions (`MvNormal`, `MvStudentT`, `Dirichlet`,
`Multinomial`, `DirichletMultinomial`, `Wishart`, `InvWishart`, `LkjCholesky`,
`MatrixNormal`), and parametric copulas (`GaussianCopula`, `TCopula`,
`Clayton`, `Gumbel`, `Frank`); and statistical modeling, econometrics, survival,
time-series (layered over `lib/fft`), and Bayesian MCMC/VI modules sharing
`StatsError` and `StatsLimits` from `lib/stats/core`.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
