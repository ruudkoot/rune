# signature MCMC_DIAG

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **MCMC_DIAG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/stats/mcmc\_diag\_sig.sml](../../../../lib/stats/mcmc_diag_sig.sml) |

## Synopsis

```sml
signature MCMC_DIAG
structure McmcDiag :> MCMC_DIAG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`McmcDiag`](../str/McmcDiag.md) | ArviZ/Stan-compatible MCMC convergence diagnostics, information criteria, model comparison, bridge sampling marginal likelihoods, and Simulation-Based Calibration ([`sbc`](#val-sbc)). | [lib/stats/mcmc\_diag.sml](../../../../lib/stats/mcmc_diag.sml) |

ArviZ/Stan-compatible MCMC convergence diagnostics, information criteria,
model comparison, bridge sampling marginal likelihoods, and Simulation-Based
Calibration ([`sbc`](#val-sbc)).

## Interface

<pre>
signature MCMC_DIAG =
sig
  type <a href="#type-param_summary">param_summary</a> = {
    <a href="#fld-param_summary.name">name</a> : string,
    <a href="#fld-param_summary.mean">mean</a> : real,
    <a href="#fld-param_summary.sd">sd</a> : real,
    <a href="#fld-param_summary.hdilo">hdiLo</a> : real,
    <a href="#fld-param_summary.hdihi">hdiHi</a> : real,
    <a href="#fld-param_summary.q05">q05</a> : real,
    <a href="#fld-param_summary.median">median</a> : real,
    <a href="#fld-param_summary.q95">q95</a> : real,
    <a href="#fld-param_summary.mcsemean">mcseMean</a> : real,
    <a href="#fld-param_summary.mcsesd">mcseSd</a> : real,
    <a href="#fld-param_summary.essbulk">essBulk</a> : real,
    <a href="#fld-param_summary.esstail">essTail</a> : real,
    <a href="#fld-param_summary.rhat">rHat</a> : real
  }
  type <a href="#type-loo_result">loo_result</a> = {
    <a href="#fld-loo_result.elpdloo">elpdLoo</a> : real,
    <a href="#fld-loo_result.se">se</a> : real,
    <a href="#fld-loo_result.ploo">pLoo</a> : real,
    <a href="#fld-loo_result.looic">looIc</a> : real,
    <a href="#fld-loo_result.paretok">paretoK</a> : Tensor.f64,
    <a href="#fld-loo_result.badkcount">badKCount</a> : int,
    <a href="#fld-loo_result.pointwiseelpd">pointwiseElpd</a> : Tensor.f64
  }
  val <a href="#val-summarize">summarize</a> : {<a href="#fld-summarize.hdiprob">hdiProb</a> : real} -&gt; Mcmc.inference_data -&gt; param_summary vector
  val <a href="#val-rhat">rHat</a> : Tensor.f64 -&gt; real
  val <a href="#val-essbulk">essBulk</a> : Tensor.f64 -&gt; real
  val <a href="#val-esstail">essTail</a> : Tensor.f64 -&gt; real
  val <a href="#val-ebfmi">ebfmi</a> : Mcmc.inference_data -&gt; real vector
  val <a href="#val-hdi">hdi</a> : {<a href="#fld-hdi.prob">prob</a> : real} -&gt; Tensor.f64 -&gt; real * real
  val <a href="#val-geweke">geweke</a> : {<a href="#fld-geweke.firstfrac">firstFrac</a> : real, <a href="#fld-geweke.lastfrac">lastFrac</a> : real} -&gt; Tensor.f64 -&gt; real
  val <a href="#val-heidelbergerwelch">heidelbergerWelch</a> : Tensor.f64 -&gt; {
    <a href="#fld-heidelbergerwelch.passed">passed</a> : bool,
    <a href="#fld-heidelbergerwelch.startidx">startIdx</a> : int,
    <a href="#fld-heidelbergerwelch.pvalue">pValue</a> : real,
    <a href="#fld-heidelbergerwelch.halfwidthpassed">halfwidthPassed</a> : bool
  }
  val <a href="#val-psisparetok">psisParetoK</a> : Tensor.f64 -&gt; real
  val <a href="#val-psisloo">psisLoo</a> : Mcmc.inference_data -&gt; loo_result
  val <a href="#val-waic">waic</a> : Mcmc.inference_data -&gt; {
    <a href="#fld-waic.elpdwaic">elpdWaic</a> : real,
    <a href="#fld-waic.se">se</a> : real,
    <a href="#fld-waic.pwaic">pWaic</a> : real,
    <a href="#fld-waic.waic">waic</a> : real,
    <a href="#fld-waic.pointwiseelpd">pointwiseElpd</a> : Tensor.f64
  }
  val <a href="#val-loocompare">looCompare</a> : (string * loo_result) list -&gt; {
    <a href="#fld-loocompare.name">name</a> : string,
    <a href="#fld-loocompare.elpdloo">elpdLoo</a> : real,
    <a href="#fld-loocompare.elpddiff">elpdDiff</a> : real,
    <a href="#fld-loocompare.dse">dSe</a> : real,
    <a href="#fld-loocompare.weight">weight</a> : real
  } vector
  val <a href="#val-bridgesampling">bridgeSampling</a> : {<a href="#fld-bridgesampling.seed">seed</a> : Word64.word} -&gt; BayesModel.t * Mcmc.inference_data -&gt; {
    logMarginalLik : real,
    relError : real
  }
  val <a href="#val-bayesfactor">bayesFactor</a> : {<a href="#fld-bayesfactor.logml1">logMl1</a> : real, <a href="#fld-bayesfactor.logml2">logMl2</a> : real} -&gt; real
  val <a href="#val-sbc">sbc</a> : {
    <a href="#fld-sbc.nsims">nSims</a> : int,
    <a href="#fld-sbc.nranks">nRanks</a> : int,
    <a href="#fld-sbc.seed">seed</a> : Word64.word
  } -&gt; {
    priorSample : Random.gen -&gt; Tensor.f64 * Random.gen,
    simData : Tensor.f64 * Random.gen -&gt; 'data * Random.gen,
    fitPosterior : 'data * Random.gen -&gt; Tensor.f64
  } -&gt; {
    ranks : Tensor.i64,
    chi2Stat : real,
    pValue : real
  }
end
</pre>

### <a name="type-param_summary"></a>`param_summary`

```sml
type param_summary = {
  name : string,
  mean : real,
  sd : real,
  hdiLo : real,
  hdiHi : real,
  q05 : real,
  median : real,
  q95 : real,
  mcseMean : real,
  mcseSd : real,
  essBulk : real,
  essTail : real,
  rHat : real
}
```

Per-parameter posterior summary with HDI, quantiles, MCSE, Bulk/Tail-ESS, and split-R-hat.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-param_summary.name"></a>`name` | `string` |  |
| <a name="fld-param_summary.mean"></a>`mean` | `real` |  |
| <a name="fld-param_summary.sd"></a>`sd` | `real` |  |
| <a name="fld-param_summary.hdilo"></a>`hdiLo` | `real` |  |
| <a name="fld-param_summary.hdihi"></a>`hdiHi` | `real` |  |
| <a name="fld-param_summary.q05"></a>`q05` | `real` |  |
| <a name="fld-param_summary.median"></a>`median` | `real` |  |
| <a name="fld-param_summary.q95"></a>`q95` | `real` |  |
| <a name="fld-param_summary.mcsemean"></a>`mcseMean` | `real` |  |
| <a name="fld-param_summary.mcsesd"></a>`mcseSd` | `real` |  |
| <a name="fld-param_summary.essbulk"></a>`essBulk` | `real` |  |
| <a name="fld-param_summary.esstail"></a>`essTail` | `real` |  |
| <a name="fld-param_summary.rhat"></a>`rHat` | `real` |  |

### <a name="type-loo_result"></a>`loo_result`

```sml
type loo_result = {
  elpdLoo : real,
  se : real,
  pLoo : real,
  looIc : real,
  paretoK : Tensor.f64,
  badKCount : int,
  pointwiseElpd : Tensor.f64
}
```

PSIS-LOO-CV predictive accuracy summary and per-observation Pareto-k diagnostics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loo_result.elpdloo"></a>`elpdLoo` | `real` |  |
| <a name="fld-loo_result.se"></a>`se` | `real` |  |
| <a name="fld-loo_result.ploo"></a>`pLoo` | `real` |  |
| <a name="fld-loo_result.looic"></a>`looIc` | `real` |  |
| <a name="fld-loo_result.paretok"></a>`paretoK` | `Tensor.f64` |  |
| <a name="fld-loo_result.badkcount"></a>`badKCount` | `int` |  |
| <a name="fld-loo_result.pointwiseelpd"></a>`pointwiseElpd` | `Tensor.f64` |  |

### <a name="val-summarize"></a>`summarize`

```sml
val summarize : {hdiProb : real} -> Mcmc.inference_data -> param_summary vector
```

`summarize {hdiProb} idata` computes posterior summaries across all parameters of `idata`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `hdiProb` is outside `(0, 1)` or `idata` is empty, malformed, or has fewer than 4 draws per chain.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summarize.hdiprob"></a>`hdiProb` | `real` |  |

### <a name="val-rhat"></a>`rHat`

```sml
val rHat : Tensor.f64 -> real
```

`rHat x` computes the Vehtari et al. (2021) rank-normalized split-R-hat diagnostic on `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `x` has invalid shape, non-finite values, or fewer than 4 draws per chain.

**Example** `let val x = Tensor.fromRealVector ([2, 8], RealVector.fromList [0.1, 0.7, 0.4, 0.6, 0.2, 0.8, 0.3, 0.5, 0.8, 0.2, 0.5, 0.3, 0.7, 0.1, 0.6, 0.4]) in rHat x < 1.2 end`

### <a name="val-essbulk"></a>`essBulk`

```sml
val essBulk : Tensor.f64 -> real
```

`essBulk x` computes the bulk effective sample size on rank-normalized draws via FFT Geyer IMSE.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `x` has invalid shape, non-finite values, or fewer than 4 draws per chain.

### <a name="val-esstail"></a>`essTail`

```sml
val essTail : Tensor.f64 -> real
```

`essTail x` computes the tail effective sample size as the minimum ESS of 5% and 95% tail indicators.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `x` has invalid shape, non-finite values, or fewer than 4 draws per chain.

### <a name="val-ebfmi"></a>`ebfmi`

```sml
val ebfmi : Mcmc.inference_data -> real vector
```

`ebfmi idata` computes the Energy Bayesian Fraction of Missing Information for each chain.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `sampleStats` is absent or has fewer than 2 draws per chain.

### <a name="val-hdi"></a>`hdi`

```sml
val hdi : {prob : real} -> Tensor.f64 -> real * real
```

`hdi {prob} x` computes the shortest Highest Density Interval covering mass `prob in (0, 1)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `prob` is outside `(0, 1)` or `x` is empty or non-finite.

**Example** `let val (lo, hi) = hdi {prob = 0.5} (Tensor.fromRealVector ([5], RealVector.fromList [0.0, 1.0, 2.0, 10.0, 20.0])) in Real.abs lo < 1.0e~12 andalso Real.abs (hi - 2.0) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hdi.prob"></a>`prob` | `real` |  |

### <a name="val-geweke"></a>`geweke`

```sml
val geweke : {firstFrac : real, lastFrac : real} -> Tensor.f64 -> real
```

`geweke {firstFrac, lastFrac} x` computes Geweke's stationarity z-score between chain segments.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fractions are invalid, `x` is not a 1-D chain, or segments are too short.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-geweke.firstfrac"></a>`firstFrac` | `real` |  |
| <a name="fld-geweke.lastfrac"></a>`lastFrac` | `real` |  |

### <a name="val-heidelbergerwelch"></a>`heidelbergerWelch`

```sml
val heidelbergerWelch : Tensor.f64 -> {
  passed : bool,
  startIdx : int,
  pValue : real,
  halfwidthPassed : bool
}
```

`heidelbergerWelch x` runs Heidelberger-Welch Cramer-von Mises stationarity and half-width tests.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `x` is not a 1-D chain, contains non-finite values, or has fewer than 10 draws.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-heidelbergerwelch.passed"></a>`passed` | `bool` |  |
| <a name="fld-heidelbergerwelch.startidx"></a>`startIdx` | `int` |  |
| <a name="fld-heidelbergerwelch.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-heidelbergerwelch.halfwidthpassed"></a>`halfwidthPassed` | `bool` |  |

### <a name="val-psisparetok"></a>`psisParetoK`

```sml
val psisParetoK : Tensor.f64 -> real
```

`psisParetoK logWeights` estimates the Zhang-Stephens Pareto tail shape `k` for log importance weights.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `logWeights` has fewer than 5 elements or contains non-finite values.

### <a name="val-psisloo"></a>`psisLoo`

```sml
val psisLoo : Mcmc.inference_data -> loo_result
```

`psisLoo idata` computes Vehtari-Gelman-Gabry Pareto-smoothed importance sampling leave-one-out CV.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `logLikelihood` is absent, non-finite, or has too few draws.

### <a name="val-waic"></a>`waic`

```sml
val waic : Mcmc.inference_data -> {
  elpdWaic : real,
  se : real,
  pWaic : real,
  waic : real,
  pointwiseElpd : Tensor.f64
}
```

`waic idata` computes the Widely Applicable Information Criterion (WAIC2) from pointwise log-likelihoods.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `logLikelihood` is absent, non-finite, or has fewer than 2 total draws.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-waic.elpdwaic"></a>`elpdWaic` | `real` |  |
| <a name="fld-waic.se"></a>`se` | `real` |  |
| <a name="fld-waic.pwaic"></a>`pWaic` | `real` |  |
| <a name="fld-waic.waic"></a>`waic` | `real` |  |
| <a name="fld-waic.pointwiseelpd"></a>`pointwiseElpd` | `Tensor.f64` |  |

### <a name="val-loocompare"></a>`looCompare`

```sml
val looCompare : (string * loo_result) list -> {
  name : string,
  elpdLoo : real,
  elpdDiff : real,
  dSe : real,
  weight : real
} vector
```

`looCompare namedLoos` ranks models by `elpdLoo` with `elpdDiff`, `dSe`, and stacking weights.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if the list is empty, has duplicate names, or has mismatched observation counts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loocompare.name"></a>`name` | `string` |  |
| <a name="fld-loocompare.elpdloo"></a>`elpdLoo` | `real` |  |
| <a name="fld-loocompare.elpddiff"></a>`elpdDiff` | `real` |  |
| <a name="fld-loocompare.dse"></a>`dSe` | `real` |  |
| <a name="fld-loocompare.weight"></a>`weight` | `real` |  |

### <a name="val-bridgesampling"></a>`bridgeSampling`

```sml
val bridgeSampling : {seed : Word64.word} -> BayesModel.t * Mcmc.inference_data -> {
  logMarginalLik : real,
  relError : real
}
```

`bridgeSampling {seed} (model, idata)` estimates log marginal likelihood via Meng-Wong bridge sampling.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on parameter mismatch, too few draws, or singular proposal covariance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bridgesampling.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-bayesfactor"></a>`bayesFactor`

```sml
val bayesFactor : {logMl1 : real, logMl2 : real} -> real
```

`bayesFactor {logMl1, logMl2}` returns `exp(logMl1 - logMl2)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if either log marginal likelihood is non-finite.

**Example** `Real.abs (bayesFactor {logMl1 = 1.0, logMl2 = 1.0} - 1.0) < 1.0e~14`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bayesfactor.logml1"></a>`logMl1` | `real` |  |
| <a name="fld-bayesfactor.logml2"></a>`logMl2` | `real` |  |

### <a name="val-sbc"></a>`sbc`

```sml
val sbc : {
  nSims : int,
  nRanks : int,
  seed : Word64.word
} -> {
  priorSample : Random.gen -> Tensor.f64 * Random.gen,
  simData : Tensor.f64 * Random.gen -> 'data * Random.gen,
  fitPosterior : 'data * Random.gen -> Tensor.f64
} -> {
  ranks : Tensor.i64,
  chi2Stat : real,
  pValue : real
}
```

`sbc cfg hooks` runs Talts et al. (2018) Simulation-Based Calibration and chi-square uniformity test.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid configuration, resource limit violation, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sbc.nsims"></a>`nSims` | `int` |  |
| <a name="fld-sbc.nranks"></a>`nRanks` | `int` |  |
| <a name="fld-sbc.seed"></a>`seed` | `Word64.word` |  |

---

<sub>Generated by runedoc from lib/stats/mcmc\_diag\_sig.sml; do not edit.</sub>
