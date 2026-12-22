# Probability distributions and statistics

<!-- Area: Mathematics, time, and finance -->

Pure Standard ML continuous probability distributions and R-compatible
statistical computing built over `lib/collections` and `lib/math/float`.

Provides `Dist` for 10 continuous probability distribution families (Normal,
Uniform, Student's t, Chi-square, Fisher-Snedecor F, Exponential, Gamma, Beta,
LogNormal, and Weibull) with density, log-density, CDF, survival, quantiles,
mean, and variance; and `Stats` for Welford descriptive summaries, Hyndman-Fan
`R1`..`R9` quantiles, Tukey notched boxplots, histograms, 1D/2D KDE with
Silverman, Scott, and Sheather-Jones bandwidths, ECDF with 95% DKW bands, Q-Q
plots, centered QR OLS/polynomial regression with 95% CI/PI bands, and Cleveland
`LOESS`.

This library is Rune-only per `docs/plans/lib/plot.md` D9: compiled,
documented, and executed exclusively with `rune` and `runevm` without non-Rune
host compiler shims.
