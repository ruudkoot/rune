# Statistical diagnostic plots

<!-- Area: Numerical computing and statistics -->

Publication-ready statistical, regression, causal, survival, time-series, and
Bayesian MCMC diagnostic visualizations built over `lib/stats`, `lib/plot`,
`lib/viz`, `lib/draw`, `lib/font`, `lib/image`, `lib/geom2d`, and `lib/color`,
providing `StatsPlotTheme` presets (`publication`, `dark`, `bayesplotTheme`) and
`StatsPlot` figures for OLS diagnostics, coefficient and posterior forests,
caterpillar BLUPs, GAM smooths, event studies, RDD discontinuities, Kaplan-Meier
and competing-risks survival curves, Schoenfeld residuals, ACF/PACF
correlograms, STL decompositions, forecast fans, IRF grids, GARCH volatility,
MCMC traces, rank histograms, ridge/pair divergence plots, energy/BFMI
diagnostics, posterior predictive overlays, and PSIS-LOO Pareto-k charts.

`lib/stats/plot` is 100% pure Standard ML '97 with zero C FFI (`no _prim`),
and is `RuneOnly` per `docs/plans/lib/stats.md`.
