# signature CONTINGENCY

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **CONTINGENCY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/stats/contingency\_sig.sml](../../../../lib/stats/contingency_sig.sml) |

## Synopsis

```sml
signature CONTINGENCY
structure Contingency :> CONTINGENCY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Contingency`](../str/Contingency.md) | Multi-way contingency tables, cross-tabulation, marginalization, Deming-Stephan Iterative Proportional Fitting ([`loglin`](#val-loglin)), and binary / ordered latent-variable probit models (`G11`, docs/plans/math/nag/stats-g.md, P8.M3). | [lib/stats/contingency.sml](../../../../lib/stats/contingency.sml) |

Multi-way contingency tables, cross-tabulation, marginalization,
Deming-Stephan Iterative Proportional Fitting ([`loglin`](#val-loglin)) log-linear models,
and binary / ordered latent-variable probit models (`G11`).

**Equivalents** NAG Mark 31.1 `G11` (`g11aa`, `g11ba`, `g11ca`, `g11sa`);
R `stats::loglin`, `MASS::polr(method = "probit")`.

## Contents

[Multi-Way Contingency Table Construction &amp; Marginalization](#multi-way-contingency-table-construction--marginalization) &middot;
[Iterative Proportional Fitting Log-Linear Models (\`G11\`)](#iterative-proportional-fitting-log-linear-models-g11) &middot;
[Latent-Variable Binary &amp; Ordered Probit Models (\`G11\`)](#latent-variable-binary--ordered-probit-models-g11)

## Interface

<pre>
signature CONTINGENCY =
sig
  type <a href="#type-table">table</a>
  type <a href="#type-loglin_result">loglin_result</a> = {
    <a href="#fld-loglin_result.fitted">fitted</a> : table,
    <a href="#fld-loglin_result.lrt">lrt</a> : real,
    <a href="#fld-loglin_result.pearson">pearson</a> : real,
    <a href="#fld-loglin_result.df">df</a> : int,
    <a href="#fld-loglin_result.lrtpvalue">lrtPValue</a> : real,
    <a href="#fld-loglin_result.pearsonpvalue">pearsonPValue</a> : real,
    <a href="#fld-loglin_result.iterations">iterations</a> : int,
    <a href="#fld-loglin_result.maxmargindiff">maxMarginDiff</a> : real,
    <a href="#fld-loglin_result.converged">converged</a> : bool
  }
  type <a href="#type-probit_fit">probit_fit</a> = {
    <a href="#fld-probit_fit.coef">coef</a> : Tensor.f64,
    <a href="#fld-probit_fit.se">se</a> : Tensor.f64,
    <a href="#fld-probit_fit.zstats">zStats</a> : Tensor.f64,
    <a href="#fld-probit_fit.pvalues">pValues</a> : Tensor.f64,
    <a href="#fld-probit_fit.fittedprobs">fittedProbs</a> : Tensor.f64,
    <a href="#fld-probit_fit.loglik">logLik</a> : real,
    <a href="#fld-probit_fit.nullloglik">nullLogLik</a> : real,
    <a href="#fld-probit_fit.deviance">deviance</a> : real,
    <a href="#fld-probit_fit.aic">aic</a> : real,
    <a href="#fld-probit_fit.bic">bic</a> : real,
    <a href="#fld-probit_fit.iterations">iterations</a> : int,
    <a href="#fld-probit_fit.converged">converged</a> : bool
  }
  type <a href="#type-ordered_probit_fit">ordered_probit_fit</a> = {
    <a href="#fld-ordered_probit_fit.slopes">slopes</a> : Tensor.f64,
    <a href="#fld-ordered_probit_fit.thresholds">thresholds</a> : Tensor.f64,
    <a href="#fld-ordered_probit_fit.slopese">slopeSe</a> : Tensor.f64,
    <a href="#fld-ordered_probit_fit.thresholdse">thresholdSe</a> : Tensor.f64,
    <a href="#fld-ordered_probit_fit.fittedprobs">fittedProbs</a> : Tensor.f64,
    <a href="#fld-ordered_probit_fit.loglik">logLik</a> : real,
    <a href="#fld-ordered_probit_fit.aic">aic</a> : real,
    <a href="#fld-ordered_probit_fit.bic">bic</a> : real,
    <a href="#fld-ordered_probit_fit.nclasses">nClasses</a> : int,
    <a href="#fld-ordered_probit_fit.iterations">iterations</a> : int,
    <a href="#fld-ordered_probit_fit.converged">converged</a> : bool
  }
  val <a href="#val-fromcounts">fromCounts</a> : {<a href="#fld-fromcounts.dims">dims</a> : int vector, <a href="#fld-fromcounts.counts">counts</a> : RealVector.vector} -&gt; table
  val <a href="#val-crosstab">crosstab</a> : {<a href="#fld-crosstab.dims">dims</a> : int vector, <a href="#fld-crosstab.observations">observations</a> : Tensor.i64} -&gt; table
  val <a href="#val-tabledims">tableDims</a> : table -&gt; int vector
  val <a href="#val-tablecounts">tableCounts</a> : table -&gt; RealVector.vector
  val <a href="#val-totalcount">totalCount</a> : table -&gt; real
  val <a href="#val-marginal">marginal</a> : table -&gt; int list -&gt; table
  val <a href="#val-loglin">loglin</a> : {
    <a href="#fld-loglin.limits">limits</a> : StatsLimits.t,
    <a href="#fld-loglin.table">table</a> : table,
    <a href="#fld-loglin.margins">margins</a> : int list list,
    <a href="#fld-loglin.maxiter">maxIter</a> : int,
    <a href="#fld-loglin.tol">tol</a> : real
  } -&gt; loglin_result
  val <a href="#val-fitprobit">fitProbit</a> : {
    <a href="#fld-fitprobit.limits">limits</a> : StatsLimits.t,
    <a href="#fld-fitprobit.x">x</a> : Tensor.f64,
    <a href="#fld-fitprobit.y">y</a> : Tensor.i64,
    <a href="#fld-fitprobit.maxiter">maxIter</a> : int,
    <a href="#fld-fitprobit.tol">tol</a> : real
  } -&gt; probit_fit
  val <a href="#val-fitorderedprobit">fitOrderedProbit</a> : {
    <a href="#fld-fitorderedprobit.limits">limits</a> : StatsLimits.t,
    <a href="#fld-fitorderedprobit.x">x</a> : Tensor.f64,
    <a href="#fld-fitorderedprobit.y">y</a> : Tensor.i64,
    <a href="#fld-fitorderedprobit.maxiter">maxIter</a> : int,
    <a href="#fld-fitorderedprobit.tol">tol</a> : real
  } -&gt; ordered_probit_fit
end
</pre>

### <a name="type-table"></a>`table`

```sml
type table
```

Immutable multi-way contingency table of non-negative cell counts.

### <a name="type-loglin_result"></a>`loglin_result`

```sml
type loglin_result = {
  fitted : table,
  lrt : real,
  pearson : real,
  df : int,
  lrtPValue : real,
  pearsonPValue : real,
  iterations : int,
  maxMarginDiff : real,
  converged : bool
}
```

Result of Deming-Stephan Iterative Proportional Fitting log-linear model ([`loglin`](#val-loglin)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loglin_result.fitted"></a>`fitted` | `table` |  |
| <a name="fld-loglin_result.lrt"></a>`lrt` | `real` |  |
| <a name="fld-loglin_result.pearson"></a>`pearson` | `real` |  |
| <a name="fld-loglin_result.df"></a>`df` | `int` |  |
| <a name="fld-loglin_result.lrtpvalue"></a>`lrtPValue` | `real` |  |
| <a name="fld-loglin_result.pearsonpvalue"></a>`pearsonPValue` | `real` |  |
| <a name="fld-loglin_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-loglin_result.maxmargindiff"></a>`maxMarginDiff` | `real` |  |
| <a name="fld-loglin_result.converged"></a>`converged` | `bool` |  |

### <a name="type-probit_fit"></a>`probit_fit`

```sml
type probit_fit = {
  coef : Tensor.f64,
  se : Tensor.f64,
  zStats : Tensor.f64,
  pValues : Tensor.f64,
  fittedProbs : Tensor.f64,
  logLik : real,
  nullLogLik : real,
  deviance : real,
  aic : real,
  bic : real,
  iterations : int,
  converged : bool
}
```

Fitted binary latent-variable probit model.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-probit_fit.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-probit_fit.se"></a>`se` | `Tensor.f64` |  |
| <a name="fld-probit_fit.zstats"></a>`zStats` | `Tensor.f64` |  |
| <a name="fld-probit_fit.pvalues"></a>`pValues` | `Tensor.f64` |  |
| <a name="fld-probit_fit.fittedprobs"></a>`fittedProbs` | `Tensor.f64` |  |
| <a name="fld-probit_fit.loglik"></a>`logLik` | `real` |  |
| <a name="fld-probit_fit.nullloglik"></a>`nullLogLik` | `real` |  |
| <a name="fld-probit_fit.deviance"></a>`deviance` | `real` |  |
| <a name="fld-probit_fit.aic"></a>`aic` | `real` |  |
| <a name="fld-probit_fit.bic"></a>`bic` | `real` |  |
| <a name="fld-probit_fit.iterations"></a>`iterations` | `int` |  |
| <a name="fld-probit_fit.converged"></a>`converged` | `bool` |  |

### <a name="type-ordered_probit_fit"></a>`ordered_probit_fit`

```sml
type ordered_probit_fit = {
  slopes : Tensor.f64,
  thresholds : Tensor.f64,
  slopeSe : Tensor.f64,
  thresholdSe : Tensor.f64,
  fittedProbs : Tensor.f64,
  logLik : real,
  aic : real,
  bic : real,
  nClasses : int,
  iterations : int,
  converged : bool
}
```

Fitted McKelvey-Zavoina ordered probit model for `K >= 3` ordinal classes `0..K-1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ordered_probit_fit.slopes"></a>`slopes` | `Tensor.f64` |  |
| <a name="fld-ordered_probit_fit.thresholds"></a>`thresholds` | `Tensor.f64` |  |
| <a name="fld-ordered_probit_fit.slopese"></a>`slopeSe` | `Tensor.f64` |  |
| <a name="fld-ordered_probit_fit.thresholdse"></a>`thresholdSe` | `Tensor.f64` |  |
| <a name="fld-ordered_probit_fit.fittedprobs"></a>`fittedProbs` | `Tensor.f64` |  |
| <a name="fld-ordered_probit_fit.loglik"></a>`logLik` | `real` |  |
| <a name="fld-ordered_probit_fit.aic"></a>`aic` | `real` |  |
| <a name="fld-ordered_probit_fit.bic"></a>`bic` | `real` |  |
| <a name="fld-ordered_probit_fit.nclasses"></a>`nClasses` | `int` |  |
| <a name="fld-ordered_probit_fit.iterations"></a>`iterations` | `int` |  |
| <a name="fld-ordered_probit_fit.converged"></a>`converged` | `bool` |  |

## Multi-Way Contingency Table Construction &amp; Marginalization

### <a name="val-fromcounts"></a>`fromCounts`

```sml
val fromCounts : {dims : int vector, counts : RealVector.vector} -> table
```

`fromCounts {dims, counts}` constructs a multi-way contingency table from axis lengths `dims` and row-major non-negative `counts`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `dims`, length mismatch, negative or non-finite counts, or size limit violation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcounts.dims"></a>`dims` | `int vector` |  |
| <a name="fld-fromcounts.counts"></a>`counts` | `RealVector.vector` |  |

### <a name="val-crosstab"></a>`crosstab`

```sml
val crosstab : {dims : int vector, observations : Tensor.i64} -> table
```

`crosstab {dims, observations}` tabulates an `[n, k]` integer observation matrix into a `k`\-way table with axis sizes `dims`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, out-of-range category codes, or size limit violation.

**Equivalents** NAG `g11ba`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crosstab.dims"></a>`dims` | `int vector` |  |
| <a name="fld-crosstab.observations"></a>`observations` | `Tensor.i64` |  |

### <a name="val-tabledims"></a>`tableDims`

```sml
val tableDims : table -> int vector
```

`tableDims tbl` returns the axis dimensions `[d_0, ..., d_{k-1}]` of `tbl`.

### <a name="val-tablecounts"></a>`tableCounts`

```sml
val tableCounts : table -> RealVector.vector
```

`tableCounts tbl` returns the row-major flat count vector of `tbl`.

### <a name="val-totalcount"></a>`totalCount`

```sml
val totalCount : table -> real
```

`totalCount tbl` returns the sum of all cell counts in `tbl`.

### <a name="val-marginal"></a>`marginal`

```sml
val marginal : table -> int list -> table
```

`marginal tbl axes` sums `tbl` over all dimensions not listed in `axes`, preserving the axis order of `axes`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty, duplicate, or out-of-bounds axis indices.

## Iterative Proportional Fitting Log-Linear Models (\`G11\`)

### <a name="val-loglin"></a>`loglin`

```sml
val loglin : {
  limits : StatsLimits.t,
  table : table,
  margins : int list list,
  maxIter : int,
  tol : real
} -> loglin_result
```

`loglin spec` fits a hierarchical log-linear model matching every marginal clique in `margins` via Deming-Stephan IPF.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/invalid `margins`, invalid `maxIter`/`tol`, or limit violation.

**Equivalents** NAG `g11ca`; R `stats::loglin`; Deming &amp; Stephan (1940).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loglin.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-loglin.table"></a>`table` | `table` |  |
| <a name="fld-loglin.margins"></a>`margins` | `int list list` |  |
| <a name="fld-loglin.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-loglin.tol"></a>`tol` | `real` |  |

## Latent-Variable Binary &amp; Ordered Probit Models (\`G11\`)

### <a name="val-fitprobit"></a>`fitProbit`

```sml
val fitProbit : {
  limits : StatsLimits.t,
  x : Tensor.f64,
  y : Tensor.i64,
  maxIter : int,
  tol : real
} -> probit_fit
```

`fitProbit spec` fits a binary latent-variable probit model `P(Y = 1 | x) = Phi(x^T beta)` by Newton-Raphson MLE.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-binary `y`, rank deficiency, non-finite inputs, or limit violation.

**Equivalents** NAG `g11aa`; R `glm(..., family = binomial(link = "probit"))`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitprobit.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-fitprobit.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitprobit.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-fitprobit.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitprobit.tol"></a>`tol` | `real` |  |

### <a name="val-fitorderedprobit"></a>`fitOrderedProbit`

```sml
val fitOrderedProbit : {
  limits : StatsLimits.t,
  x : Tensor.f64,
  y : Tensor.i64,
  maxIter : int,
  tol : real
} -> ordered_probit_fit
```

`fitOrderedProbit spec` fits a McKelvey-Zavoina ordered probit model for ordinal outcomes `0..K-1` (`K >= 3`) without intercept in `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, fewer than 3 outcome levels, non-finite inputs, or limit violation.

**Equivalents** NAG `g11aa`; R `MASS::polr(..., method = "probit")`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitorderedprobit.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-fitorderedprobit.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitorderedprobit.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-fitorderedprobit.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitorderedprobit.tol"></a>`tol` | `real` |  |

---

<sub>Generated by runedoc from lib/stats/contingency\_sig.sml; do not edit.</sub>
