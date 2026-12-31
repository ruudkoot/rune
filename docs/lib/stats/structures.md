# Structures and what they implement

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](README.md)

Every public structure of the library, with the signature it says it implements. Each has a page of
its own, which shows its members with the types it gives them; the signature's page says what they
mean. A signature of *none* means that no signature of the library names the structure: its own page
is then the only place it is described. *in* before a signature means that the signature of the
structure around it specifies this one.

`:>` before a signature means that the source seals the structure with it, so that its types are its
own; `:` that it matches it, which the test suite checks. Either way a program sees the members that
the signature names and no others.

| Structure |  | Signature | Realisations |  | Source |
| --- | --- | --- | --- | --- | --- |
| [`BayesModel`](str/BayesModel.md) | :> | [`BAYES_MODEL`](sig/BAYES_MODEL.md) |  |  | [lib/stats/bayes\_model.sml](../../../lib/stats/bayes_model.sml) |
| [`Bayesian`](str/Bayesian.md) | :> | [`BAYESIAN`](sig/BAYESIAN.md) |  |  | [lib/stats/bayesian.sml](../../../lib/stats/bayesian.sml) |
| [`Bijector`](str/Bijector.md) | :> | [`BIJECTOR`](sig/BIJECTOR.md) |  |  | [lib/stats/bijector.sml](../../../lib/stats/bijector.sml) |
| [`Causal`](str/Causal.md) | :> | [`CAUSAL`](sig/CAUSAL.md) |  |  | [lib/stats/causal.sml](../../../lib/stats/causal.sml) |
| [`Changepoint`](str/Changepoint.md) | :> | [`CHANGEPOINT`](sig/CHANGEPOINT.md) |  |  | [lib/stats/changepoint.sml](../../../lib/stats/changepoint.sml) |
| [`Contingency`](str/Contingency.md) | :> | [`CONTINGENCY`](sig/CONTINGENCY.md) |  |  | [lib/stats/contingency.sml](../../../lib/stats/contingency.sml) |
| [`Doe`](str/Doe.md) | :> | [`DOE`](sig/DOE.md) |  |  | [lib/stats/doe.sml](../../../lib/stats/doe.sml) |
| [`Econometrics`](str/Econometrics.md) | :> | [`ECONOMETRICS`](sig/ECONOMETRICS.md) |  |  | [lib/stats/econometrics.sml](../../../lib/stats/econometrics.sml) |
| [`Gam`](str/Gam.md) | :> | [`GAM`](sig/GAM.md) |  |  | [lib/stats/gam.sml](../../../lib/stats/gam.sml) |
| [`Glm`](str/Glm.md) | :> | [`GLM`](sig/GLM.md) |  |  | [lib/stats/glm.sml](../../../lib/stats/glm.sml) |
| [`HypothesisTest`](str/HypothesisTest.md) | :> | [`HYPOTHESIS_TEST`](sig/HYPOTHESIS_TEST.md) |  |  | [lib/stats/hypothesis\_test.sml](../../../lib/stats/hypothesis_test.sml) |
| [`LogProb`](str/LogProb.md) | :> | [`LOG_PROB`](sig/LOG_PROB.md) |  |  | [lib/stats/log\_prob.sml](../../../lib/stats/log_prob.sml) |
| [`Mcmc`](str/Mcmc.md) | :> | [`MCMC`](sig/MCMC.md) |  |  | [lib/stats/mcmc.sml](../../../lib/stats/mcmc.sml) |
| [`McmcDiag`](str/McmcDiag.md) | :> | [`MCMC_DIAG`](sig/MCMC_DIAG.md) |  |  | [lib/stats/mcmc\_diag.sml](../../../lib/stats/mcmc_diag.sml) |
| [`MixedEffects`](str/MixedEffects.md) | :> | [`MIXED_EFFECTS`](sig/MIXED_EFFECTS.md) |  |  | [lib/stats/mixed\_effects.sml](../../../lib/stats/mixed_effects.sml) |
| [`Power`](str/Power.md) | :> | [`POWER`](sig/POWER.md) |  |  | [lib/stats/power.sml](../../../lib/stats/power.sml) |
| [`Regression`](str/Regression.md) | :> | [`REGRESSION`](sig/REGRESSION.md) |  |  | [lib/stats/regression.sml](../../../lib/stats/regression.sml) |
| [`Resample`](str/Resample.md) | :> | [`RESAMPLE`](sig/RESAMPLE.md) |  |  | [lib/stats/resample.sml](../../../lib/stats/resample.sml) |
| [`StateSpace`](str/StateSpace.md) | :> | [`STATE_SPACE`](sig/STATE_SPACE.md) |  |  | [lib/stats/state\_space.sml](../../../lib/stats/state_space.sml) |
| [`StatsDataset`](str/StatsDataset.md) | :> | [`STATS_DATASET`](sig/STATS_DATASET.md) |  |  | [lib/stats/stats\_dataset.sml](../../../lib/stats/stats_dataset.sml) |
| [`StatsDist`](str/StatsDist.md) | :> | [`STATS_DIST`](sig/STATS_DIST.md) |  |  | [lib/stats/stats\_dist.sml](../../../lib/stats/stats_dist.sml) |
| [`StatsFormula`](str/StatsFormula.md) | :> | [`STATS_FORMULA`](sig/STATS_FORMULA.md) |  |  | [lib/stats/stats\_formula.sml](../../../lib/stats/stats_formula.sml) |
| [`StatsMvProb`](str/StatsMvProb.md) | :> | [`STATS_MVPROB`](sig/STATS_MVPROB.md) |  |  | [lib/stats/stats\_mvprob.sml](../../../lib/stats/stats_mvprob.sml) |
| [`StatsPretty`](str/StatsPretty.md) | :> | [`STATS_PRETTY`](sig/STATS_PRETTY.md) |  |  | [lib/stats/stats\_pretty.sml](../../../lib/stats/stats_pretty.sml) |
| [`StatsRepl`](str/StatsRepl.md) | :> | [`STATS_REPL`](sig/STATS_REPL.md) |  |  | [lib/stats/stats\_repl.sml](../../../lib/stats/stats_repl.sml) |
| [`StatsRobust`](str/StatsRobust.md) | :> | [`STATS_ROBUST`](sig/STATS_ROBUST.md) |  |  | [lib/stats/stats\_robust.sml](../../../lib/stats/stats_robust.sml) |
| [`StatsSim`](str/StatsSim.md) | :> | [`STATS_SIM`](sig/STATS_SIM.md) |  |  | [lib/stats/stats\_sim.sml](../../../lib/stats/stats_sim.sml) |
| [`StatsSmooth`](str/StatsSmooth.md) | :> | [`STATS_SMOOTH`](sig/STATS_SMOOTH.md) |  |  | [lib/stats/stats\_smooth.sml](../../../lib/stats/stats_smooth.sml) |
| [`Survival`](str/Survival.md) | :> | [`SURVIVAL`](sig/SURVIVAL.md) |  |  | [lib/stats/survival.sml](../../../lib/stats/survival.sml) |
| [`TimeSeries`](str/TimeSeries.md) | :> | [`TIME_SERIES`](sig/TIME_SERIES.md) |  |  | [lib/stats/time\_series.sml](../../../lib/stats/time_series.sml) |

---

<sub>Generated by runedoc; do not edit.</sub>
