# Core Probability Distributions & Descriptive Statistics

<!-- Area: Numerical computing and statistics -->

Pure Standard ML '97 continuous and discrete probability distributions,
descriptive statistics, structured error codes, and pre-allocation resource
limits built over `lib/collections`, `lib/random`, and `lib/math/float`, with
zero dependence on `lib/tensor`, `lib/sparse`, or `lib/autograd`.

Provides `StatsError` for unified diagnostic error codes and exceptions across
`lib/stats*`; `StatsLimits` for workstation, 16 MiB strict, and generous
resource bounds; `Dist` for 20 continuous distribution families (Normal,
Uniform, Student's t, Chi-square, Fisher-Snedecor F, Exponential, Gamma, Beta,
LogNormal, Weibull, Cauchy, Laplace, Logistic, Pareto, HalfNormal, HalfCauchy,
HalfStudentT, InverseGamma, InverseGaussian, and Gumbel) and 8 discrete
distribution families (Bernoulli, Binomial, Poisson, 0-based Geometric,
NegativeBinomial, Hypergeometric, DiscreteUniform, and Categorical) with
density/PMF, log-density/log-PMF, CDF, survival, tail-accurate log-CDF/log-SF,
quantiles, moments, and deterministic sampling over `Random.gen`; and `Stats`
(`STATS_DESC`) for Welford descriptive summaries, Hyndman-Fan `R1`..`R9`
quantiles, Tukey notched boxplots, histograms, 1D/2D KDE with Silverman, Scott,
and Sheather-Jones bandwidths, ECDF with 95% DKW bands, Q-Q plots, centered QR
OLS/polynomial regression with 95% CI/PI bands, Cleveland `LOESS`, Pearson and
Spearman correlations, and covariance and correlation matrices over
`RealVector.vector vector`.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
