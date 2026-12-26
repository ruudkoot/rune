# signature STATS_DATASET

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_DATASET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/stats/stats\_dataset\_sig.sml](../../../../lib/stats/stats_dataset_sig.sml) |

## Synopsis

```sml
signature STATS_DATASET
structure StatsDataset :> STATS_DATASET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsDataset`](../str/StatsDataset.md) | Embedded NIST StRD certified regression and ANOVA benchmarks, classic survival, time-series, and hierarchical datasets, and deterministic synthetic data generators. | [lib/stats/stats\_dataset.sml](../../../../lib/stats/stats_dataset.sml) |

Embedded NIST StRD certified regression and ANOVA benchmarks, classic
survival, time-series, and hierarchical datasets, and deterministic synthetic
data generators.

## Interface

<pre>
signature STATS_DATASET =
sig
  type <a href="#type-nist_reg">nist_reg</a> = {
    <a href="#fld-nist_reg.name">name</a> : string,
    <a href="#fld-nist_reg.x">x</a> : Tensor.f64,
    <a href="#fld-nist_reg.y">y</a> : Tensor.f64,
    <a href="#fld-nist_reg.featurenames">featureNames</a> : string vector,
    <a href="#fld-nist_reg.beta">beta</a> : real vector,
    <a href="#fld-nist_reg.se">se</a> : real vector,
    <a href="#fld-nist_reg.residualsd">residualSd</a> : real,
    <a href="#fld-nist_reg.residualss">residualSS</a> : real,
    <a href="#fld-nist_reg.rsquared">rSquared</a> : real,
    <a href="#fld-nist_reg.fstat">fStat</a> : real
  }
  type <a href="#type-nist_anova">nist_anova</a> = {
    <a href="#fld-nist_anova.name">name</a> : string,
    <a href="#fld-nist_anova.groups">groups</a> : RealVector.vector vector,
    <a href="#fld-nist_anova.y">y</a> : Tensor.f64,
    <a href="#fld-nist_anova.group">group</a> : Tensor.i64,
    <a href="#fld-nist_anova.betweendf">betweenDF</a> : int,
    <a href="#fld-nist_anova.withindf">withinDF</a> : int,
    <a href="#fld-nist_anova.betweenss">betweenSS</a> : real,
    <a href="#fld-nist_anova.withinss">withinSS</a> : real,
    <a href="#fld-nist_anova.betweenms">betweenMS</a> : real,
    <a href="#fld-nist_anova.withinms">withinMS</a> : real,
    <a href="#fld-nist_anova.fstat">fStat</a> : real,
    <a href="#fld-nist_anova.rsquared">rSquared</a> : real,
    <a href="#fld-nist_anova.residualsd">residualSd</a> : real
  }
  val <a href="#val-nistnorris">nistNorris</a> : unit -&gt; nist_reg
  val <a href="#val-nistpontius">nistPontius</a> : unit -&gt; nist_reg
  val <a href="#val-nistlongley">nistLongley</a> : unit -&gt; nist_reg
  val <a href="#val-nistfilip">nistFilip</a> : unit -&gt; nist_reg
  val <a href="#val-nistwampler1">nistWampler1</a> : unit -&gt; nist_reg
  val <a href="#val-nistatmwtag">nistAtmWtAg</a> : unit -&gt; nist_anova
  val <a href="#val-anscombe">anscombe</a> : unit -&gt; {<a href="#fld-anscombe.quartets">quartets</a> : {x : Tensor.f64, y : Tensor.f64} vector}
  val <a href="#val-lungsurvival">lungSurvival</a> : unit -&gt; {
    <a href="#fld-lungsurvival.time">time</a> : Tensor.f64,
    <a href="#fld-lungsurvival.event">event</a> : Tensor.i64,
    <a href="#fld-lungsurvival.age">age</a> : Tensor.f64,
    <a href="#fld-lungsurvival.sex">sex</a> : Tensor.i64,
    <a href="#fld-lungsurvival.phecog">phEcog</a> : real option vector,
    <a href="#fld-lungsurvival.phkarno">phKarno</a> : real option vector,
    <a href="#fld-lungsurvival.patkarno">patKarno</a> : real option vector,
    <a href="#fld-lungsurvival.mealcal">mealCal</a> : real option vector,
    <a href="#fld-lungsurvival.wtloss">wtLoss</a> : real option vector
  }
  val <a href="#val-veteransurvival">veteranSurvival</a> : unit -&gt; {
    <a href="#fld-veteransurvival.trt">trt</a> : Tensor.i64,
    <a href="#fld-veteransurvival.celltype">celltype</a> : string vector,
    <a href="#fld-veteransurvival.time">time</a> : Tensor.f64,
    <a href="#fld-veteransurvival.event">event</a> : Tensor.i64,
    <a href="#fld-veteransurvival.karno">karno</a> : Tensor.f64,
    <a href="#fld-veteransurvival.diagtime">diagtime</a> : Tensor.f64,
    <a href="#fld-veteransurvival.age">age</a> : Tensor.f64,
    <a href="#fld-veteransurvival.prior">prior</a> : Tensor.i64
  }
  val <a href="#val-airpassengers">airPassengers</a> : unit -&gt; {<a href="#fld-airpassengers.values">values</a> : Tensor.f64, <a href="#fld-airpassengers.startyear">startYear</a> : int, <a href="#fld-airpassengers.freq">freq</a> : int}
  val <a href="#val-nileflow">nileFlow</a> : unit -&gt; {<a href="#fld-nileflow.values">values</a> : Tensor.f64, <a href="#fld-nileflow.startyear">startYear</a> : int}
  val <a href="#val-eightschools">eightSchools</a> : unit -&gt; {<a href="#fld-eightschools.y">y</a> : Tensor.f64, <a href="#fld-eightschools.sigma">sigma</a> : Tensor.f64, <a href="#fld-eightschools.names">names</a> : string vector}
  val <a href="#val-radonsubset">radonSubset</a> : unit -&gt; {
    <a href="#fld-radonsubset.logradon">logRadon</a> : Tensor.f64,
    <a href="#fld-radonsubset.floor">floor</a> : Tensor.f64,
    <a href="#fld-radonsubset.uranium">uranium</a> : Tensor.f64,
    <a href="#fld-radonsubset.countyidx">countyIdx</a> : Tensor.i64,
    <a href="#fld-radonsubset.countynames">countyNames</a> : string vector
  }
  val <a href="#val-makelinearinference">makeLinearInference</a> : {
    <a href="#fld-makelinearinference.nsamples">nSamples</a> : int,
    <a href="#fld-makelinearinference.nfeatures">nFeatures</a> : int,
    <a href="#fld-makelinearinference.noisestd">noiseStd</a> : real,
    <a href="#fld-makelinearinference.colinear">colinear</a> : real,
    <a href="#fld-makelinearinference.seed">seed</a> : Word64.word
  } -&gt; {x : Tensor.f64, y : Tensor.f64, beta : Tensor.f64, sigma : real}
  val <a href="#val-makeglmdata">makeGlmData</a> : {
    <a href="#fld-makeglmdata.family">family</a> : string,
    <a href="#fld-makeglmdata.nsamples">nSamples</a> : int,
    <a href="#fld-makeglmdata.nfeatures">nFeatures</a> : int,
    <a href="#fld-makeglmdata.seed">seed</a> : Word64.word
  } -&gt; {x : Tensor.f64, y : Tensor.f64, beta : Tensor.f64, dispersion : real}
  val <a href="#val-makemixeddata">makeMixedData</a> : {
    <a href="#fld-makemixeddata.ngroups">nGroups</a> : int,
    <a href="#fld-makemixeddata.npergroup">nPerGroup</a> : int,
    <a href="#fld-makemixeddata.nfeatures">nFeatures</a> : int,
    <a href="#fld-makemixeddata.randomslope">randomSlope</a> : bool,
    <a href="#fld-makemixeddata.tau0">tau0</a> : real,
    <a href="#fld-makemixeddata.tau1">tau1</a> : real,
    <a href="#fld-makemixeddata.sigma">sigma</a> : real,
    <a href="#fld-makemixeddata.seed">seed</a> : Word64.word
  } -&gt; {x : Tensor.f64, y : Tensor.f64, group : Tensor.i64, beta : Tensor.f64, bTrue : Tensor.f64}
  val <a href="#val-makesurvivaldata">makeSurvivalData</a> : {
    <a href="#fld-makesurvivaldata.nsamples">nSamples</a> : int,
    <a href="#fld-makesurvivaldata.nfeatures">nFeatures</a> : int,
    <a href="#fld-makesurvivaldata.censorrate">censorRate</a> : real,
    <a href="#fld-makesurvivaldata.baselinerate">baselineRate</a> : real,
    <a href="#fld-makesurvivaldata.baselineshape">baselineShape</a> : real,
    <a href="#fld-makesurvivaldata.seed">seed</a> : Word64.word
  } -&gt; {x : Tensor.f64, time : Tensor.f64, event : Tensor.i64, beta : Tensor.f64}
  val <a href="#val-makearimaseries">makeArimaSeries</a> : {
    <a href="#fld-makearimaseries.n">n</a> : int,
    <a href="#fld-makearimaseries.ar">ar</a> : real vector,
    <a href="#fld-makearimaseries.ma">ma</a> : real vector,
    <a href="#fld-makearimaseries.d">d</a> : int,
    <a href="#fld-makearimaseries.sigma">sigma</a> : real,
    <a href="#fld-makearimaseries.mean">mean</a> : real,
    <a href="#fld-makearimaseries.seed">seed</a> : Word64.word
  } -&gt; {y : Tensor.f64, innovations : Tensor.f64}
  val <a href="#val-makegarchseries">makeGarchSeries</a> : {
    <a href="#fld-makegarchseries.n">n</a> : int,
    <a href="#fld-makegarchseries.omega">omega</a> : real,
    <a href="#fld-makegarchseries.alpha">alpha</a> : real vector,
    <a href="#fld-makegarchseries.beta">beta</a> : real vector,
    <a href="#fld-makegarchseries.mu">mu</a> : real,
    <a href="#fld-makegarchseries.seed">seed</a> : Word64.word
  } -&gt; {y : Tensor.f64, sigma : Tensor.f64}
  val <a href="#val-makevarseries">makeVarSeries</a> : {
    <a href="#fld-makevarseries.n">n</a> : int,
    <a href="#fld-makevarseries.nvars">nVars</a> : int,
    <a href="#fld-makevarseries.lags">lags</a> : int,
    <a href="#fld-makevarseries.seed">seed</a> : Word64.word
  } -&gt; {y : Tensor.f64, coefs : Tensor.f64 list, cov : Tensor.f64}
end
</pre>

### <a name="type-nist_reg"></a>`nist_reg`

```sml
type nist_reg = {
  name : string,
  x : Tensor.f64,
  y : Tensor.f64,
  featureNames : string vector,
  beta : real vector,
  se : real vector,
  residualSd : real,
  residualSS : real,
  rSquared : real,
  fStat : real
}
```

Certified NIST StRD linear/polynomial regression benchmark dataset and reference values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nist_reg.name"></a>`name` | `string` |  |
| <a name="fld-nist_reg.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nist_reg.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nist_reg.featurenames"></a>`featureNames` | `string vector` |  |
| <a name="fld-nist_reg.beta"></a>`beta` | `real vector` |  |
| <a name="fld-nist_reg.se"></a>`se` | `real vector` |  |
| <a name="fld-nist_reg.residualsd"></a>`residualSd` | `real` |  |
| <a name="fld-nist_reg.residualss"></a>`residualSS` | `real` |  |
| <a name="fld-nist_reg.rsquared"></a>`rSquared` | `real` |  |
| <a name="fld-nist_reg.fstat"></a>`fStat` | `real` |  |

### <a name="type-nist_anova"></a>`nist_anova`

```sml
type nist_anova = {
  name : string,
  groups : RealVector.vector vector,
  y : Tensor.f64,
  group : Tensor.i64,
  betweenDF : int,
  withinDF : int,
  betweenSS : real,
  withinSS : real,
  betweenMS : real,
  withinMS : real,
  fStat : real,
  rSquared : real,
  residualSd : real
}
```

Certified NIST StRD one-way ANOVA benchmark dataset and reference values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nist_anova.name"></a>`name` | `string` |  |
| <a name="fld-nist_anova.groups"></a>`groups` | `RealVector.vector vector` |  |
| <a name="fld-nist_anova.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nist_anova.group"></a>`group` | `Tensor.i64` |  |
| <a name="fld-nist_anova.betweendf"></a>`betweenDF` | `int` |  |
| <a name="fld-nist_anova.withindf"></a>`withinDF` | `int` |  |
| <a name="fld-nist_anova.betweenss"></a>`betweenSS` | `real` |  |
| <a name="fld-nist_anova.withinss"></a>`withinSS` | `real` |  |
| <a name="fld-nist_anova.betweenms"></a>`betweenMS` | `real` |  |
| <a name="fld-nist_anova.withinms"></a>`withinMS` | `real` |  |
| <a name="fld-nist_anova.fstat"></a>`fStat` | `real` |  |
| <a name="fld-nist_anova.rsquared"></a>`rSquared` | `real` |  |
| <a name="fld-nist_anova.residualsd"></a>`residualSd` | `real` |  |

### <a name="val-nistnorris"></a>`nistNorris`

```sml
val nistNorris : unit -> nist_reg
```

`nistNorris ()` returns the 36-observation NIST StRD Norris ozone calibration linear benchmark.

**Example** `Tensor.shape (#x (nistNorris ())) = [36, 2]`

### <a name="val-nistpontius"></a>`nistPontius`

```sml
val nistPontius : unit -> nist_reg
```

`nistPontius ()` returns the 40-observation NIST StRD Pontius load-cell quadratic benchmark.

**Example** `Tensor.shape (#x (nistPontius ())) = [40, 3]`

### <a name="val-nistlongley"></a>`nistLongley`

```sml
val nistLongley : unit -> nist_reg
```

`nistLongley ()` returns the 16-observation NIST StRD Longley multicollinearity macroeconomic benchmark.

**Example** `Tensor.shape (#x (nistLongley ())) = [16, 7]`

### <a name="val-nistfilip"></a>`nistFilip`

```sml
val nistFilip : unit -> nist_reg
```

`nistFilip ()` returns the 82-observation NIST StRD Filip degree-10 ill-conditioned polynomial benchmark.

**Example** `Tensor.shape (#x (nistFilip ())) = [82, 11]`

### <a name="val-nistwampler1"></a>`nistWampler1`

```sml
val nistWampler1 : unit -> nist_reg
```

`nistWampler1 ()` returns the 21-observation NIST StRD Wampler1 noiseless degree-5 polynomial benchmark.

**Example** `Tensor.shape (#x (nistWampler1 ())) = [21, 6]`

### <a name="val-nistatmwtag"></a>`nistAtmWtAg`

```sml
val nistAtmWtAg : unit -> nist_anova
```

`nistAtmWtAg ()` returns the 48-observation NIST StRD silver atomic-weight balanced one-way ANOVA benchmark.

**Example** `Vector.length (#groups (nistAtmWtAg ())) = 2`

### <a name="val-anscombe"></a>`anscombe`

```sml
val anscombe : unit -> {quartets : {x : Tensor.f64, y : Tensor.f64} vector}
```

`anscombe ()` returns all four 11-point Anscombe quartet regression pairs.

**Example** `Vector.length (#quartets (anscombe ())) = 4`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-anscombe.quartets"></a>`quartets` | `{x : Tensor.f64, y : Tensor.f64} vector` |  |

### <a name="val-lungsurvival"></a>`lungSurvival`

```sml
val lungSurvival : unit -> {
  time : Tensor.f64,
  event : Tensor.i64,
  age : Tensor.f64,
  sex : Tensor.i64,
  phEcog : real option vector,
  phKarno : real option vector,
  patKarno : real option vector,
  mealCal : real option vector,
  wtLoss : real option vector
}
```

`lungSurvival ()` returns the 228-patient NCCTG advanced lung cancer survival dataset (`event = 1` dead, `0` censored).

**Example** `Tensor.shape (#time (lungSurvival ())) = [228]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lungsurvival.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-lungsurvival.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-lungsurvival.age"></a>`age` | `Tensor.f64` |  |
| <a name="fld-lungsurvival.sex"></a>`sex` | `Tensor.i64` |  |
| <a name="fld-lungsurvival.phecog"></a>`phEcog` | `real option vector` |  |
| <a name="fld-lungsurvival.phkarno"></a>`phKarno` | `real option vector` |  |
| <a name="fld-lungsurvival.patkarno"></a>`patKarno` | `real option vector` |  |
| <a name="fld-lungsurvival.mealcal"></a>`mealCal` | `real option vector` |  |
| <a name="fld-lungsurvival.wtloss"></a>`wtLoss` | `real option vector` |  |

### <a name="val-veteransurvival"></a>`veteranSurvival`

```sml
val veteranSurvival : unit -> {
  trt : Tensor.i64,
  celltype : string vector,
  time : Tensor.f64,
  event : Tensor.i64,
  karno : Tensor.f64,
  diagtime : Tensor.f64,
  age : Tensor.f64,
  prior : Tensor.i64
}
```

`veteranSurvival ()` returns the 137-patient VA lung cancer clinical trial survival dataset (`event = 1` dead, `0` censored).

**Example** `Tensor.shape (#time (veteranSurvival ())) = [137]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-veteransurvival.trt"></a>`trt` | `Tensor.i64` |  |
| <a name="fld-veteransurvival.celltype"></a>`celltype` | `string vector` |  |
| <a name="fld-veteransurvival.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-veteransurvival.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-veteransurvival.karno"></a>`karno` | `Tensor.f64` |  |
| <a name="fld-veteransurvival.diagtime"></a>`diagtime` | `Tensor.f64` |  |
| <a name="fld-veteransurvival.age"></a>`age` | `Tensor.f64` |  |
| <a name="fld-veteransurvival.prior"></a>`prior` | `Tensor.i64` |  |

### <a name="val-airpassengers"></a>`airPassengers`

```sml
val airPassengers : unit -> {values : Tensor.f64, startYear : int, freq : int}
```

`airPassengers ()` returns the 144 monthly Box-Jenkins airline passenger totals (`1949`\--`1960`, `freq = 12`).

**Example** `Tensor.shape (#values (airPassengers ())) = [144]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-airpassengers.values"></a>`values` | `Tensor.f64` |  |
| <a name="fld-airpassengers.startyear"></a>`startYear` | `int` |  |
| <a name="fld-airpassengers.freq"></a>`freq` | `int` |  |

### <a name="val-nileflow"></a>`nileFlow`

```sml
val nileFlow : unit -> {values : Tensor.f64, startYear : int}
```

`nileFlow ()` returns the 100 annual Aswan Nile river flow measurements (`1871`\--`1970`).

**Example** `Tensor.shape (#values (nileFlow ())) = [100]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nileflow.values"></a>`values` | `Tensor.f64` |  |
| <a name="fld-nileflow.startyear"></a>`startYear` | `int` |  |

### <a name="val-eightschools"></a>`eightSchools`

```sml
val eightSchools : unit -> {y : Tensor.f64, sigma : Tensor.f64, names : string vector}
```

`eightSchools ()` returns Rubin's (1981) SAT coaching hierarchical meta-analysis dataset (`8` schools).

**Example** `Tensor.shape (#y (eightSchools ())) = [8]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eightschools.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-eightschools.sigma"></a>`sigma` | `Tensor.f64` |  |
| <a name="fld-eightschools.names"></a>`names` | `string vector` |  |

### <a name="val-radonsubset"></a>`radonSubset`

```sml
val radonSubset : unit -> {
  logRadon : Tensor.f64,
  floor : Tensor.f64,
  uranium : Tensor.f64,
  countyIdx : Tensor.i64,
  countyNames : string vector
}
```

`radonSubset ()` returns a 50-observation, 10-county Minnesota hierarchical radon subset.

**Example** `Tensor.shape (#logRadon (radonSubset ())) = [50]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-radonsubset.logradon"></a>`logRadon` | `Tensor.f64` |  |
| <a name="fld-radonsubset.floor"></a>`floor` | `Tensor.f64` |  |
| <a name="fld-radonsubset.uranium"></a>`uranium` | `Tensor.f64` |  |
| <a name="fld-radonsubset.countyidx"></a>`countyIdx` | `Tensor.i64` |  |
| <a name="fld-radonsubset.countynames"></a>`countyNames` | `string vector` |  |

### <a name="val-makelinearinference"></a>`makeLinearInference`

```sml
val makeLinearInference : {
  nSamples : int,
  nFeatures : int,
  noiseStd : real,
  colinear : real,
  seed : Word64.word
} -> {x : Tensor.f64, y : Tensor.f64, beta : Tensor.f64, sigma : real}
```

`makeLinearInference spec` generates a correlated Gaussian linear-model dataset with true `beta` and noise `sigma`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if dimensions, `noiseStd`, or `colinear` are invalid or exceed limits.

**Example** `Tensor.shape (#x (makeLinearInference {nSamples = 20, nFeatures = 3, noiseStd = 0.5, colinear = 0.2, seed = 0w1})) = [20, 3]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makelinearinference.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makelinearinference.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-makelinearinference.noisestd"></a>`noiseStd` | `real` |  |
| <a name="fld-makelinearinference.colinear"></a>`colinear` | `real` |  |
| <a name="fld-makelinearinference.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makeglmdata"></a>`makeGlmData`

```sml
val makeGlmData : {
  family : string,
  nSamples : int,
  nFeatures : int,
  seed : Word64.word
} -> {x : Tensor.f64, y : Tensor.f64, beta : Tensor.f64, dispersion : real}
```

`makeGlmData spec` generates synthetic generalized linear model data for `"gaussian"`, `"binomial"`, `"poisson"`, `"gamma"`, or `"negbin"`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `family` is unsupported or counts are invalid or exceed limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeglmdata.family"></a>`family` | `string` |  |
| <a name="fld-makeglmdata.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makeglmdata.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-makeglmdata.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makemixeddata"></a>`makeMixedData`

```sml
val makeMixedData : {
  nGroups : int,
  nPerGroup : int,
  nFeatures : int,
  randomSlope : bool,
  tau0 : real,
  tau1 : real,
  sigma : real,
  seed : Word64.word
} -> {x : Tensor.f64, y : Tensor.f64, group : Tensor.i64, beta : Tensor.f64, bTrue : Tensor.f64}
```

`makeMixedData spec` generates balanced hierarchical grouped data with random intercepts and optional random slopes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if group/sample/variance parameters are invalid or exceed limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makemixeddata.ngroups"></a>`nGroups` | `int` |  |
| <a name="fld-makemixeddata.npergroup"></a>`nPerGroup` | `int` |  |
| <a name="fld-makemixeddata.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-makemixeddata.randomslope"></a>`randomSlope` | `bool` |  |
| <a name="fld-makemixeddata.tau0"></a>`tau0` | `real` |  |
| <a name="fld-makemixeddata.tau1"></a>`tau1` | `real` |  |
| <a name="fld-makemixeddata.sigma"></a>`sigma` | `real` |  |
| <a name="fld-makemixeddata.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makesurvivaldata"></a>`makeSurvivalData`

```sml
val makeSurvivalData : {
  nSamples : int,
  nFeatures : int,
  censorRate : real,
  baselineRate : real,
  baselineShape : real,
  seed : Word64.word
} -> {x : Tensor.f64, time : Tensor.f64, event : Tensor.i64, beta : Tensor.f64}
```

`makeSurvivalData spec` generates right-censored Weibull proportional-hazards survival times and covariates.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if dimensions, `censorRate`, or Weibull baseline parameters are invalid or exceed limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makesurvivaldata.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-makesurvivaldata.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-makesurvivaldata.censorrate"></a>`censorRate` | `real` |  |
| <a name="fld-makesurvivaldata.baselinerate"></a>`baselineRate` | `real` |  |
| <a name="fld-makesurvivaldata.baselineshape"></a>`baselineShape` | `real` |  |
| <a name="fld-makesurvivaldata.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makearimaseries"></a>`makeArimaSeries`

```sml
val makeArimaSeries : {
  n : int,
  ar : real vector,
  ma : real vector,
  d : int,
  sigma : real,
  mean : real,
  seed : Word64.word
} -> {y : Tensor.f64, innovations : Tensor.f64}
```

`makeArimaSeries spec` generates a synthetic `ARIMA(p, d, q)` series with Gaussian innovations.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n <= 0`, `d < 0`, `sigma <= 0`, orders exceed limits, or AR/MA polynomials are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makearimaseries.n"></a>`n` | `int` |  |
| <a name="fld-makearimaseries.ar"></a>`ar` | `real vector` |  |
| <a name="fld-makearimaseries.ma"></a>`ma` | `real vector` |  |
| <a name="fld-makearimaseries.d"></a>`d` | `int` |  |
| <a name="fld-makearimaseries.sigma"></a>`sigma` | `real` |  |
| <a name="fld-makearimaseries.mean"></a>`mean` | `real` |  |
| <a name="fld-makearimaseries.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makegarchseries"></a>`makeGarchSeries`

```sml
val makeGarchSeries : {
  n : int,
  omega : real,
  alpha : real vector,
  beta : real vector,
  mu : real,
  seed : Word64.word
} -> {y : Tensor.f64, sigma : Tensor.f64}
```

`makeGarchSeries spec` generates a stationary `GARCH(p, q)` return series and conditional standard deviations.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n <= 0`, parameters are non-positive/negative, or `sum alpha + sum beta >= 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makegarchseries.n"></a>`n` | `int` |  |
| <a name="fld-makegarchseries.omega"></a>`omega` | `real` |  |
| <a name="fld-makegarchseries.alpha"></a>`alpha` | `real vector` |  |
| <a name="fld-makegarchseries.beta"></a>`beta` | `real vector` |  |
| <a name="fld-makegarchseries.mu"></a>`mu` | `real` |  |
| <a name="fld-makegarchseries.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-makevarseries"></a>`makeVarSeries`

```sml
val makeVarSeries : {
  n : int,
  nVars : int,
  lags : int,
  seed : Word64.word
} -> {y : Tensor.f64, coefs : Tensor.f64 list, cov : Tensor.f64}
```

`makeVarSeries spec` generates a stationary `VAR(p)` multivariate time series along with true coefficient matrices and covariance.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n <= 0`, `nVars <= 0`, `lags <= 0`, or dimensions exceed limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makevarseries.n"></a>`n` | `int` |  |
| <a name="fld-makevarseries.nvars"></a>`nVars` | `int` |  |
| <a name="fld-makevarseries.lags"></a>`lags` | `int` |  |
| <a name="fld-makevarseries.seed"></a>`seed` | `Word64.word` |  |

---

<sub>Generated by runedoc from lib/stats/stats\_dataset\_sig.sml; do not edit.</sub>
