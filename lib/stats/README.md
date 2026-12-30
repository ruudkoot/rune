# Statistical Modeling, Econometrics, Survival, Time Series & Bayesian Inference

<!-- Area: Numerical computing and statistics -->

Pure Standard ML '97 statistical modeling, probability, design of experiments,
stochastic simulation, smoothing, contingency log-linear models, econometrics,
survival analysis, state-space filtering, time series, changepoint detection,
and Bayesian MCMC inference.

Provides `StatsDataset` for embedded NIST StRD certified regression and
ANOVA benchmarks and classic datasets; `StatsMvProb` and `StatsDist` for
exact bivariate normal, Genz QMC multivariate normal and Student-t CDFs,
Studentized range, exact Marsaglia KS and Anderson-Darling, extended and
noncentral univariate distributions, combinators, multivariate distributions,
and copulas; `StatsRobust` for censored/grouped MLE with profile CIs, Huber
Proposal-2, trimmed/Winsorized means, and Peirce's criterion; `HypothesisTest`
for parametric, non-parametric, Grubbs, exact Imhof Durbin-Watson, Mood,
Siegel-Tukey, and Cochran Q tests; `Doe` for Latin squares, split-plot ANOVA,
BIBD, fractional factorials, CCD/Box-Behnken, D-optimal designs, and multiple
comparisons; `Contingency` for multi-way tables, Deming-Stephan IPF log-linear
models, and binary/ordered probit; `StatsSim` for `RandomEngine`/`Qmc`
samplers, dyadic Brownian bridges, GBM/OU/CIR, 1D/2D FFT circulant-embedding
Gaussian random fields and fBm, and ARMA/VARMA/GARCH simulation; `StatsSmooth`
for Reinsch `O(n)` smoothing splines with GCV/df, Tukey running medians, and
weighted PAVA isotonic regression; `Changepoint` for exact `O(n)` PELT and
Binary Segmentation; `Survival` including actuarial life tables; `StateSpace`
including QR square-root Kalman, EKF, UKF, and particle filtering; `TimeSeries`
including VARMA, transfer functions, BEKK/CCC-GARCH, and inhomogeneous EMA;
`StatsFormula` with immutable `G22` design-matrix handles; and GLMs, GAMs,
mixed-effects, econometrics, causal inference, and Bayesian MCMC/VI.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
