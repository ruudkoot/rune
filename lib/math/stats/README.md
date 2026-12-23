# Probability distributions and statistics

<!-- Area: Mathematics, time, and finance -->

Pure Standard ML continuous and discrete probability distributions and
R-compatible statistical computing built over `lib/collections`, `lib/random`,
and `lib/math/float`.

Provides `Dist` for 20 continuous distribution families (Normal, Uniform,
Student's t, Chi-square, Fisher-Snedecor F, Exponential, Gamma, Beta,
LogNormal, Weibull, Cauchy, Laplace, Logistic, Pareto, HalfNormal, HalfCauchy,
HalfStudentT, InverseGamma, InverseGaussian, and Gumbel) and 8 discrete
distribution families (Bernoulli, Binomial, Poisson, 0-based Geometric,
NegativeBinomial, Hypergeometric, DiscreteUniform, and Categorical) with
density/PMF, log-density/log-PMF, CDF, survival, tail-accurate log-CDF/log-SF,
quantiles, moments, and deterministic sampling over `Random.gen`; and `Stats`
for Welford descriptive summaries, Hyndman-Fan `R1`..`R9` quantiles, Tukey
notched boxplots, histograms, 1D/2D KDE with Silverman, Scott, and
Sheather-Jones bandwidths, ECDF with 95% DKW bands, Q-Q plots, centered QR
OLS/polynomial regression with 95% CI/PI bands, and Cleveland `LOESS`.

This library is Rune-only per `docs/plans/lib/plot.md` D9: compiled,
documented, and executed exclusively with `rune` and `runevm` without non-Rune
host compiler shims.
