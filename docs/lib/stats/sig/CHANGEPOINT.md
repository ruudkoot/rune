# signature CHANGEPOINT

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **CHANGEPOINT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/stats/changepoint\_sig.sml](../../../../lib/stats/changepoint_sig.sml) |

## Synopsis

```sml
signature CHANGEPOINT
structure Changepoint :> CHANGEPOINT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Changepoint`](../str/Changepoint.md) | Changepoint detection (`G13NA`/`G13ND`, docs/plans/math/nag/stats-g.md, P8.M5): Killick-Fearnhead-Eckley exact `O(n)` PELT, exact `O(n^2)` Optimal Partitioning, and Binary Segmentation. | [lib/stats/changepoint.sml](../../../../lib/stats/changepoint.sml) |

Changepoint detection (`G13NA`/`G13ND`): Killick-Fearnhead-Eckley `O(n)`
exact Pruned Exact Linear Time (`PELT`), exact `O(n^2)` Optimal Partitioning,
and Binary Segmentation across Gaussian mean, variance, mean+variance,
Poisson, and Exponential cost models with BIC, AIC, MBIC, and custom
penalties.

**Equivalents** NAG Mark 31.1 `G13` (`g13na`, `g13nd`); R `changepoint`
(`cpt.mean`, `cpt.var`, `cpt.meanvar`); Killick, Fearnhead &amp; Eckley (2012).

## Interface

<pre>
signature CHANGEPOINT =
sig
  datatype <a href="#type-cost_model">cost_model</a> =
      <a href="#con-normalmean">NormalMean</a> of real option
    | <a href="#con-normalvar">NormalVar</a> of real option
    | <a href="#con-normalmeanvar">NormalMeanVar</a>
    | <a href="#con-poissonrate">PoissonRate</a>
    | <a href="#con-exponentialrate">ExponentialRate</a>
  datatype <a href="#type-penalty">penalty</a> =
      <a href="#con-bic">Bic</a>
    | <a href="#con-aic">Aic</a>
    | <a href="#con-mbic">Mbic</a>
    | <a href="#con-custompenalty">CustomPenalty</a> of real
  type <a href="#type-segment_info">segment_info</a> = {
    <a href="#fld-segment_info.startidx">startIdx</a> : int,
    <a href="#fld-segment_info.endidx">endIdx</a> : int,
    <a href="#fld-segment_info.length">length</a> : int,
    <a href="#fld-segment_info.mean">mean</a> : real,
    <a href="#fld-segment_info.variance">variance</a> : real,
    <a href="#fld-segment_info.cost">cost</a> : real
  }
  type <a href="#type-changepoint_result">changepoint_result</a> = {
    <a href="#fld-changepoint_result.changepoints">changepoints</a> : int vector,
    <a href="#fld-changepoint_result.segments">segments</a> : segment_info vector,
    <a href="#fld-changepoint_result.totalcost">totalCost</a> : real,
    <a href="#fld-changepoint_result.penaltyvalue">penaltyValue</a> : real,
    <a href="#fld-changepoint_result.nchangepoints">nChangepoints</a> : int
  }
  val <a href="#val-pelt">pelt</a> : {
    <a href="#fld-pelt.limits">limits</a> : StatsLimits.t,
    <a href="#fld-pelt.cost">cost</a> : cost_model,
    <a href="#fld-pelt.penalty">penalty</a> : penalty,
    <a href="#fld-pelt.minseglen">minSegLen</a> : int
  } -&gt; RealVector.vector -&gt; changepoint_result
  val <a href="#val-optimalpartitioning">optimalPartitioning</a> : {
    <a href="#fld-optimalpartitioning.limits">limits</a> : StatsLimits.t,
    <a href="#fld-optimalpartitioning.cost">cost</a> : cost_model,
    <a href="#fld-optimalpartitioning.penalty">penalty</a> : penalty,
    <a href="#fld-optimalpartitioning.minseglen">minSegLen</a> : int
  } -&gt; RealVector.vector -&gt; changepoint_result
  val <a href="#val-binseg">binSeg</a> : {
    <a href="#fld-binseg.limits">limits</a> : StatsLimits.t,
    <a href="#fld-binseg.cost">cost</a> : cost_model,
    <a href="#fld-binseg.penalty">penalty</a> : penalty,
    <a href="#fld-binseg.minseglen">minSegLen</a> : int,
    <a href="#fld-binseg.maxchangepoints">maxChangepoints</a> : int
  } -&gt; RealVector.vector -&gt; changepoint_result
end
</pre>

### <a name="type-cost_model"></a>`cost_model`

```sml
datatype cost_model =
    NormalMean of real option
  | NormalVar of real option
  | NormalMeanVar
  | PoissonRate
  | ExponentialRate
```

Segment cost function family for penalized changepoint detection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-normalmean"></a>`NormalMean` | `real option` | Gaussian mean change with known variance `SOME sigma2` or robust MAD estimate `NONE`. |
| <a name="con-normalvar"></a>`NormalVar` | `real option` | Gaussian variance change with known mean `SOME mu` or sample mean `NONE`. |
| <a name="con-normalmeanvar"></a>`NormalMeanVar` |  | Joint Gaussian mean and variance change (requires `minSegLen >= 2`). |
| <a name="con-poissonrate"></a>`PoissonRate` |  | Poisson rate change for non-negative count series (`y_i >= 0`). |
| <a name="con-exponentialrate"></a>`ExponentialRate` |  | Exponential rate change for strictly positive series (`y_i > 0`). |

### <a name="type-penalty"></a>`penalty`

```sml
datatype penalty =
    Bic
  | Aic
  | Mbic
  | CustomPenalty of real
```

Penalty rule controlling the number of detected changepoints.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bic"></a>`Bic` |  | Schwarz BIC penalty `p_seg * ln(n)`. |
| <a name="con-aic"></a>`Aic` |  | Akaike AIC penalty `2 * p_seg`. |
| <a name="con-mbic"></a>`Mbic` |  | Zhang-Siegmund Modified BIC penalty `3 * ln(n) + sum ln(segLen)`. |
| <a name="con-custompenalty"></a>`CustomPenalty` | `real` | Explicit non-negative per-changepoint penalty `beta >= 0`. |

### <a name="type-segment_info"></a>`segment_info`

```sml
type segment_info = {
  startIdx : int,
  endIdx : int,
  length : int,
  mean : real,
  variance : real,
  cost : real
}
```

Summary descriptor for one detected homogeneous segment `[startIdx, endIdx)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-segment_info.startidx"></a>`startIdx` | `int` |  |
| <a name="fld-segment_info.endidx"></a>`endIdx` | `int` |  |
| <a name="fld-segment_info.length"></a>`length` | `int` |  |
| <a name="fld-segment_info.mean"></a>`mean` | `real` |  |
| <a name="fld-segment_info.variance"></a>`variance` | `real` |  |
| <a name="fld-segment_info.cost"></a>`cost` | `real` |  |

### <a name="type-changepoint_result"></a>`changepoint_result`

```sml
type changepoint_result = {
  changepoints : int vector,
  segments : segment_info vector,
  totalCost : real,
  penaltyValue : real,
  nChangepoints : int
}
```

Result of PELT, Optimal Partitioning, or Binary Segmentation changepoint detection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-changepoint_result.changepoints"></a>`changepoints` | `int vector` |  |
| <a name="fld-changepoint_result.segments"></a>`segments` | `segment_info vector` |  |
| <a name="fld-changepoint_result.totalcost"></a>`totalCost` | `real` |  |
| <a name="fld-changepoint_result.penaltyvalue"></a>`penaltyValue` | `real` |  |
| <a name="fld-changepoint_result.nchangepoints"></a>`nChangepoints` | `int` |  |

### <a name="val-pelt"></a>`pelt`

```sml
val pelt : {
  limits : StatsLimits.t,
  cost : cost_model,
  penalty : penalty,
  minSegLen : int
} -> RealVector.vector -> changepoint_result
```

`pelt spec y` computes the globally exact penalized changepoint segmentation of `y` in expected `O(n)` time via Killick-Fearnhead-Eckley PELT.

Changepoints are returned as 0-based split indices `c in 1..n-1` starting each new segment.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite `y`, invalid `minSegLen` or [`penalty`](#type-penalty), domain violation for [`PoissonRate`](#con-poissonrate)/[`ExponentialRate`](#con-exponentialrate), or limit violation.

**Equivalents** NAG `g13na` (`nag_tsa_cp_pelt`); Killick, Fearnhead &amp; Eckley (2012).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pelt.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-pelt.cost"></a>`cost` | `cost_model` |  |
| <a name="fld-pelt.penalty"></a>`penalty` | `penalty` |  |
| <a name="fld-pelt.minseglen"></a>`minSegLen` | `int` |  |

### <a name="val-optimalpartitioning"></a>`optimalPartitioning`

```sml
val optimalPartitioning : {
  limits : StatsLimits.t,
  cost : cost_model,
  penalty : penalty,
  minSegLen : int
} -> RealVector.vector -> changepoint_result
```

`optimalPartitioning spec y` computes the globally exact penalized changepoint segmentation of `y` via unpruned `O(n^2)` Jackson-et-al. dynamic programming.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid inputs or `n * n` exceeding `#maxExactStates limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-optimalpartitioning.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-optimalpartitioning.cost"></a>`cost` | `cost_model` |  |
| <a name="fld-optimalpartitioning.penalty"></a>`penalty` | `penalty` |  |
| <a name="fld-optimalpartitioning.minseglen"></a>`minSegLen` | `int` |  |

### <a name="val-binseg"></a>`binSeg`

```sml
val binSeg : {
  limits : StatsLimits.t,
  cost : cost_model,
  penalty : penalty,
  minSegLen : int,
  maxChangepoints : int
} -> RealVector.vector -> changepoint_result
```

`binSeg spec y` performs greedy recursive Binary Segmentation up to `maxChangepoints` splits.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid inputs, `maxChangepoints < 0`, or limit violation.

**Equivalents** NAG `g13nd` (`nag_tsa_cp_binary`); Scott &amp; Knott (1974).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-binseg.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-binseg.cost"></a>`cost` | `cost_model` |  |
| <a name="fld-binseg.penalty"></a>`penalty` | `penalty` |  |
| <a name="fld-binseg.minseglen"></a>`minSegLen` | `int` |  |
| <a name="fld-binseg.maxchangepoints"></a>`maxChangepoints` | `int` |  |

---

<sub>Generated by runedoc from lib/stats/changepoint\_sig.sml; do not edit.</sub>
