# signature REGRESSION

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **REGRESSION**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/stats/regression\_sig.sml](../../../../lib/stats/regression_sig.sml) |

## Synopsis

```sml
signature REGRESSION
structure Regression :> REGRESSION
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Regression`](../str/Regression.md) | Inferential linear regression (`OLS`/`WLS`/`GLS`), classical and sandwich covariances (`HC0`\--`HC4`, Newey-West HAC, 1-/2-way Cluster, Driscoll-Kraay), regression diagnostics and specification tests, robust M/MM estimators, and Portnoy-Koenker Frisch-Newton quantile regression. | [lib/stats/regression.sml](../../../../lib/stats/regression.sml) |

Inferential linear regression (`OLS`/`WLS`/`GLS`), classical and sandwich
covariances (`HC0`\--`HC4`, Newey-West HAC, 1-/2-way Cluster, Driscoll-Kraay),
regression diagnostics and specification tests, robust M/MM estimators, and
Portnoy-Koenker Frisch-Newton quantile regression.

## Contents

[OLS, WLS &amp; GLS Estimation](#ols-wls--gls-estimation) &middot;
[Regression Diagnostics &amp; Specification Tests](#regression-diagnostics--specification-tests) &middot;
[Robust M/MM &amp; Quantile Regression](#robust-mmm--quantile-regression)

## Interface

<pre>
signature REGRESSION =
sig
  datatype <a href="#type-cov_type">cov_type</a> =
      <a href="#con-covclassical">CovClassical</a>
    | <a href="#con-covhc0">CovHC0</a>
    | <a href="#con-covhc1">CovHC1</a>
    | <a href="#con-covhc2">CovHC2</a>
    | <a href="#con-covhc3">CovHC3</a>
    | <a href="#con-covhc4">CovHC4</a>
    | <a href="#con-covhac">CovHAC</a> of {<a href="#fld-covhac.maxlag">maxLag</a> : int option, <a href="#fld-covhac.kernel">kernel</a> : string}
    | <a href="#con-covcluster1">CovCluster1</a> of Tensor.i64
    | <a href="#con-covcluster2">CovCluster2</a> of Tensor.i64 * Tensor.i64
    | <a href="#con-covdriscollkraay">CovDriscollKraay</a> of {<a href="#fld-covdriscollkraay.timeidx">timeIdx</a> : Tensor.i64, <a href="#fld-covdriscollkraay.maxlag">maxLag</a> : int option}
  datatype <a href="#type-robust_norm">robust_norm</a> =
      <a href="#con-normhuber">NormHuber</a> of real
    | <a href="#con-normtukey">NormTukey</a> of real
    | <a href="#con-normandrews">NormAndrews</a> of real
    | <a href="#con-normhampel">NormHampel</a> of real * real * real
  type <a href="#type-coef_row">coef_row</a> = {
    <a href="#fld-coef_row.name">name</a> : string,
    <a href="#fld-coef_row.estimate">estimate</a> : real,
    <a href="#fld-coef_row.se">se</a> : real,
    <a href="#fld-coef_row.stat">stat</a> : real,
    <a href="#fld-coef_row.pvalue">pValue</a> : real,
    <a href="#fld-coef_row.cilo">ciLo</a> : real,
    <a href="#fld-coef_row.cihi">ciHi</a> : real,
    <a href="#fld-coef_row.aliased">aliased</a> : bool
  }
  type <a href="#type-ols_fit">ols_fit</a>
  type <a href="#type-robust_fit">robust_fit</a>
  type <a href="#type-quantile_fit">quantile_fit</a>
  val <a href="#val-fitols">fitOls</a> : {
    <a href="#fld-fitols.x">x</a> : Tensor.f64,
    <a href="#fld-fitols.y">y</a> : Tensor.f64,
    <a href="#fld-fitols.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-fitols.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitols.covtype">covType</a> : cov_type,
    <a href="#fld-fitols.alpha">alpha</a> : real
  } -&gt; ols_fit
  val <a href="#val-fitgls">fitGls</a> : {
    <a href="#fld-fitgls.x">x</a> : Tensor.f64,
    <a href="#fld-fitgls.y">y</a> : Tensor.f64,
    <a href="#fld-fitgls.sigma">sigma</a> : Tensor.f64,
    <a href="#fld-fitgls.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitgls.alpha">alpha</a> : real
  } -&gt; ols_fit
  val <a href="#val-withcovtype">withCovType</a> : cov_type -&gt; ols_fit -&gt; ols_fit
  val <a href="#val-coeftable">coefTable</a> : ols_fit -&gt; coef_row vector
  val <a href="#val-params">params</a> : ols_fit -&gt; Tensor.f64
  val <a href="#val-covparams">covParams</a> : ols_fit -&gt; Tensor.f64
  val <a href="#val-fittedvalues">fittedValues</a> : ols_fit -&gt; Tensor.f64
  val <a href="#val-residuals">residuals</a> : ols_fit -&gt; Tensor.f64
  val <a href="#val-summary">summary</a> : ols_fit -&gt; {
    <a href="#fld-summary.n">n</a> : int,
    <a href="#fld-summary.rank">rank</a> : int,
    <a href="#fld-summary.dfmodel">dfModel</a> : int,
    <a href="#fld-summary.dfresid">dfResid</a> : int,
    <a href="#fld-summary.rsquared">rSquared</a> : real,
    <a href="#fld-summary.adjrsquared">adjRSquared</a> : real,
    <a href="#fld-summary.fstat">fStat</a> : real,
    <a href="#fld-summary.fpvalue">fPValue</a> : real,
    <a href="#fld-summary.loglik">logLik</a> : real,
    <a href="#fld-summary.aic">aic</a> : real,
    <a href="#fld-summary.aicc">aicc</a> : real,
    <a href="#fld-summary.bic">bic</a> : real,
    <a href="#fld-summary.sigma">sigma</a> : real
  }
  val <a href="#val-predict">predict</a> : ols_fit -&gt; {<a href="#fld-predict.xnew">xNew</a> : Tensor.f64, <a href="#fld-predict.alpha">alpha</a> : real} -&gt; {
    mean : Tensor.f64,
    seMean : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64,
    piLo : Tensor.f64,
    piHi : Tensor.f64
  }
  val <a href="#val-diagnostics">diagnostics</a> : ols_fit -&gt; {
    <a href="#fld-diagnostics.leverage">leverage</a> : Tensor.f64,
    <a href="#fld-diagnostics.cooksd">cooksD</a> : Tensor.f64,
    <a href="#fld-diagnostics.dffits">dffits</a> : Tensor.f64,
    <a href="#fld-diagnostics.studentizedresid">studentizedResid</a> : Tensor.f64,
    <a href="#fld-diagnostics.vif">vif</a> : Tensor.f64,
    <a href="#fld-diagnostics.durbinwatson">durbinWatson</a> : real
  }
  val <a href="#val-breuschpagan">breuschPagan</a> : ols_fit -&gt; {<a href="#fld-breuschpagan.stat">stat</a> : real, <a href="#fld-breuschpagan.df">df</a> : int, <a href="#fld-breuschpagan.pvalue">pValue</a> : real}
  val <a href="#val-whitetest">whiteTest</a> : ols_fit -&gt; {<a href="#fld-whitetest.stat">stat</a> : real, <a href="#fld-whitetest.df">df</a> : int, <a href="#fld-whitetest.pvalue">pValue</a> : real}
  val <a href="#val-ramseyreset">ramseyReset</a> : {<a href="#fld-ramseyreset.power">power</a> : int} -&gt; ols_fit -&gt; {fStat : real, df1 : int, df2 : int, pValue : real}
  val <a href="#val-breuschgodfrey">breuschGodfrey</a> : {<a href="#fld-breuschgodfrey.lags">lags</a> : int} -&gt; ols_fit -&gt; {stat : real, df : int, pValue : real}
  val <a href="#val-waldlinear">waldLinear</a> : {<a href="#fld-waldlinear.rmat">rMat</a> : Tensor.f64, <a href="#fld-waldlinear.qvec">qVec</a> : Tensor.f64} -&gt; ols_fit -&gt; {stat : real, df : int, pValue : real}
  val <a href="#val-fitrobustm">fitRobustM</a> : {<a href="#fld-fitrobustm.norm">norm</a> : robust_norm, <a href="#fld-fitrobustm.maxiter">maxIter</a> : int, <a href="#fld-fitrobustm.tol">tol</a> : real} -&gt; {
    x : Tensor.f64,
    y : Tensor.f64,
    featureNames : string vector option
  } -&gt; robust_fit
  val <a href="#val-fitrobustmm">fitRobustMm</a> : {<a href="#fld-fitrobustmm.seed">seed</a> : Word64.word} -&gt; {
    x : Tensor.f64,
    y : Tensor.f64,
    featureNames : string vector option
  } -&gt; robust_fit
  val <a href="#val-robustcoeftable">robustCoefTable</a> : robust_fit -&gt; coef_row vector
  val <a href="#val-fitquantile">fitQuantile</a> : {
    <a href="#fld-fitquantile.tau">tau</a> : real,
    <a href="#fld-fitquantile.semethod">seMethod</a> : string,
    <a href="#fld-fitquantile.bootstrapreps">bootstrapReps</a> : int,
    <a href="#fld-fitquantile.seed">seed</a> : Word64.word,
    <a href="#fld-fitquantile.alpha">alpha</a> : real
  } -&gt; {
    x : Tensor.f64,
    y : Tensor.f64,
    featureNames : string vector option
  } -&gt; quantile_fit
  val <a href="#val-quantilecoeftable">quantileCoefTable</a> : quantile_fit -&gt; coef_row vector
  val <a href="#val-quantilepredict">quantilePredict</a> : quantile_fit -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-quantiledualitygap">quantileDualityGap</a> : quantile_fit -&gt; real
end
</pre>

### <a name="type-cov_type"></a>`cov_type`

```sml
datatype cov_type =
    CovClassical
  | CovHC0
  | CovHC1
  | CovHC2
  | CovHC3
  | CovHC4
  | CovHAC of {maxLag : int option, kernel : string}
  | CovCluster1 of Tensor.i64
  | CovCluster2 of Tensor.i64 * Tensor.i64
  | CovDriscollKraay of {timeIdx : Tensor.i64, maxLag : int option}
```

Covariance matrix estimator for linear regression inference.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-covclassical"></a>`CovClassical` |  | Classical homoskedastic OLS/GLS covariance `sigma^2 (X^T X)^{-1}`. |
| <a name="con-covhc0"></a>`CovHC0` |  | White (1980) heteroskedasticity-consistent sandwich covariance. |
| <a name="con-covhc1"></a>`CovHC1` |  | Degrees-of-freedom-adjusted `n / (n - rank)` HC1 sandwich covariance. |
| <a name="con-covhc2"></a>`CovHC2` |  | Leverage-weighted `(1 - h_i)^{-1}` HC2 sandwich covariance. |
| <a name="con-covhc3"></a>`CovHC3` |  | Jackknife-approximating `(1 - h_i)^{-2}` HC3 sandwich covariance. |
| <a name="con-covhc4"></a>`CovHC4` |  | Cribari-Neto (2004) high-leverage HC4 sandwich covariance. |
| <a name="con-covhac"></a>`CovHAC` | `{maxLag : int option, kernel : string}` | Newey-West HAC covariance (`"bartlett"`, `"parzen"`, or `"qs"`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-covhac.maxlag"></a>`maxLag` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-covhac.kernel"></a>`kernel` | `string` |  |
| <a name="con-covcluster1"></a>`CovCluster1` | `Tensor.i64` | One-way cluster-robust sandwich covariance over group IDs. |
| <a name="con-covcluster2"></a>`CovCluster2` | `Tensor.i64 * Tensor.i64` | Cameron-Gelbach-Miller two-way cluster-robust covariance. |
| <a name="con-covdriscollkraay"></a>`CovDriscollKraay` | `{timeIdx : Tensor.i64, maxLag : int option}` | Driscoll-Kraay (1998) spatial and temporal HAC covariance. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-covdriscollkraay.timeidx"></a>`timeIdx` | `Tensor.i64` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-covdriscollkraay.maxlag"></a>`maxLag` | `int option` |  |

### <a name="type-robust_norm"></a>`robust_norm`

```sml
datatype robust_norm =
    NormHuber of real
  | NormTukey of real
  | NormAndrews of real
  | NormHampel of real * real * real
```

Loss/influence weight function family for robust M-estimation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-normhuber"></a>`NormHuber` | `real` | Huber M-estimator with tuning constant `k > 0` (typically `1.345`). |
| <a name="con-normtukey"></a>`NormTukey` | `real` | Tukey bisquare redescending estimator with cutoff `c > 0` (typically `4.685`). |
| <a name="con-normandrews"></a>`NormAndrews` | `real` | Andrews sine estimator with tuning constant `a > 0` (typically `1.339`). |
| <a name="con-normhampel"></a>`NormHampel` | `real * real * real` | Hampel three-part redescending estimator with `0 < a <= b < c`. |

### <a name="type-coef_row"></a>`coef_row`

```sml
type coef_row = {
  name : string,
  estimate : real,
  se : real,
  stat : real,
  pValue : real,
  ciLo : real,
  ciHi : real,
  aliased : bool
}
```

Single coefficient inference row with test statistic and confidence interval.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coef_row.name"></a>`name` | `string` |  |
| <a name="fld-coef_row.estimate"></a>`estimate` | `real` |  |
| <a name="fld-coef_row.se"></a>`se` | `real` |  |
| <a name="fld-coef_row.stat"></a>`stat` | `real` |  |
| <a name="fld-coef_row.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-coef_row.cilo"></a>`ciLo` | `real` |  |
| <a name="fld-coef_row.cihi"></a>`ciHi` | `real` |  |
| <a name="fld-coef_row.aliased"></a>`aliased` | `bool` |  |

### <a name="type-ols_fit"></a>`ols_fit`

```sml
type ols_fit
```

Fitted OLS, WLS, or GLS linear regression model.

### <a name="type-robust_fit"></a>`robust_fit`

```sml
type robust_fit
```

Fitted robust M or MM regression model.

### <a name="type-quantile_fit"></a>`quantile_fit`

```sml
type quantile_fit
```

Fitted linear quantile regression model.

## OLS, WLS &amp; GLS Estimation

### <a name="val-fitols"></a>`fitOls`

```sml
val fitOls : {
  x : Tensor.f64,
  y : Tensor.f64,
  weights : Tensor.f64 option,
  featureNames : string vector option,
  covType : cov_type,
  alpha : real
} -> ols_fit
```

`fitOls spec` fits OLS (or WLS when `weights` is `SOME`) via rank-revealing column-pivoted QR.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, shape mismatch, invalid weights/`alpha`, or invalid `covType`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitols.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitols.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitols.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-fitols.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitols.covtype"></a>`covType` | `cov_type` |  |
| <a name="fld-fitols.alpha"></a>`alpha` | `real` |  |

### <a name="val-fitgls"></a>`fitGls`

```sml
val fitGls : {
  x : Tensor.f64,
  y : Tensor.f64,
  sigma : Tensor.f64,
  featureNames : string vector option,
  alpha : real
} -> ols_fit
```

`fitGls spec` fits generalized least squares `(X^T Sigma^{-1} X)^{-1} X^T Sigma^{-1} y` via Cholesky whitening.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, shape mismatch, invalid `alpha`, or non-SPD `sigma`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitgls.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitgls.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitgls.sigma"></a>`sigma` | `Tensor.f64` |  |
| <a name="fld-fitgls.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitgls.alpha"></a>`alpha` | `real` |  |

### <a name="val-withcovtype"></a>`withCovType`

```sml
val withCovType : cov_type -> ols_fit -> ols_fit
```

`withCovType cov fit` recomputes the parameter covariance and inference table of `fit` using `cov`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `cov` has mismatched cluster/time dimensions or invalid HAC parameters.

### <a name="val-coeftable"></a>`coefTable`

```sml
val coefTable : ols_fit -> coef_row vector
```

`coefTable fit` returns per-feature estimates, standard errors, t-statistics, p-values, and CIs.

### <a name="val-params"></a>`params`

```sml
val params : ols_fit -> Tensor.f64
```

`params fit` returns the 1-D `[p]` parameter estimate tensor (`0.0` for aliased columns).

### <a name="val-covparams"></a>`covParams`

```sml
val covParams : ols_fit -> Tensor.f64
```

`covParams fit` returns the `[p, p]` parameter covariance matrix under `fit`'s covariance estimator.

### <a name="val-fittedvalues"></a>`fittedValues`

```sml
val fittedValues : ols_fit -> Tensor.f64
```

`fittedValues fit` returns the 1-D `[n]` vector of fitted values `X * beta`.

### <a name="val-residuals"></a>`residuals`

```sml
val residuals : ols_fit -> Tensor.f64
```

`residuals fit` returns the 1-D `[n]` vector of response residuals `y - X * beta`.

### <a name="val-summary"></a>`summary`

```sml
val summary : ols_fit -> {
  n : int,
  rank : int,
  dfModel : int,
  dfResid : int,
  rSquared : real,
  adjRSquared : real,
  fStat : real,
  fPValue : real,
  logLik : real,
  aic : real,
  aicc : real,
  bic : real,
  sigma : real
}
```

`summary fit` returns goodness-of-fit, degrees-of-freedom, F-test, and information criteria for `fit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summary.n"></a>`n` | `int` |  |
| <a name="fld-summary.rank"></a>`rank` | `int` |  |
| <a name="fld-summary.dfmodel"></a>`dfModel` | `int` |  |
| <a name="fld-summary.dfresid"></a>`dfResid` | `int` |  |
| <a name="fld-summary.rsquared"></a>`rSquared` | `real` |  |
| <a name="fld-summary.adjrsquared"></a>`adjRSquared` | `real` |  |
| <a name="fld-summary.fstat"></a>`fStat` | `real` |  |
| <a name="fld-summary.fpvalue"></a>`fPValue` | `real` |  |
| <a name="fld-summary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-summary.aic"></a>`aic` | `real` |  |
| <a name="fld-summary.aicc"></a>`aicc` | `real` |  |
| <a name="fld-summary.bic"></a>`bic` | `real` |  |
| <a name="fld-summary.sigma"></a>`sigma` | `real` |  |

### <a name="val-predict"></a>`predict`

```sml
val predict : ols_fit -> {xNew : Tensor.f64, alpha : real} -> {
  mean : Tensor.f64,
  seMean : Tensor.f64,
  ciLo : Tensor.f64,
  ciHi : Tensor.f64,
  piLo : Tensor.f64,
  piHi : Tensor.f64
}
```

`predict fit spec` computes predictions, `1 - alpha` mean confidence intervals, and prediction intervals at `xNew`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `xNew` has wrong shape, non-finite values, or `alpha` is outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-predict.xnew"></a>`xNew` | `Tensor.f64` |  |
| <a name="fld-predict.alpha"></a>`alpha` | `real` |  |

## Regression Diagnostics &amp; Specification Tests

### <a name="val-diagnostics"></a>`diagnostics`

```sml
val diagnostics : ols_fit -> {
  leverage : Tensor.f64,
  cooksD : Tensor.f64,
  dffits : Tensor.f64,
  studentizedResid : Tensor.f64,
  vif : Tensor.f64,
  durbinWatson : real
}
```

`diagnostics fit` computes hat leverages, Cook's distances, DFFITS, externally studentized residuals, VIFs, and Durbin-Watson.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if residual degrees of freedom are insufficient for influence statistics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diagnostics.leverage"></a>`leverage` | `Tensor.f64` |  |
| <a name="fld-diagnostics.cooksd"></a>`cooksD` | `Tensor.f64` |  |
| <a name="fld-diagnostics.dffits"></a>`dffits` | `Tensor.f64` |  |
| <a name="fld-diagnostics.studentizedresid"></a>`studentizedResid` | `Tensor.f64` |  |
| <a name="fld-diagnostics.vif"></a>`vif` | `Tensor.f64` |  |
| <a name="fld-diagnostics.durbinwatson"></a>`durbinWatson` | `real` |  |

### <a name="val-breuschpagan"></a>`breuschPagan`

```sml
val breuschPagan : ols_fit -> {stat : real, df : int, pValue : real}
```

`breuschPagan fit` performs the Koenker studentized Breusch-Pagan test for heteroskedasticity.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if sample size is insufficient for the auxiliary regression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-breuschpagan.stat"></a>`stat` | `real` |  |
| <a name="fld-breuschpagan.df"></a>`df` | `int` |  |
| <a name="fld-breuschpagan.pvalue"></a>`pValue` | `real` |  |

### <a name="val-whitetest"></a>`whiteTest`

```sml
val whiteTest : ols_fit -> {stat : real, df : int, pValue : real}
```

`whiteTest fit` performs White's general heteroskedasticity test with squared and cross-product terms.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if sample size is insufficient for the auxiliary regression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-whitetest.stat"></a>`stat` | `real` |  |
| <a name="fld-whitetest.df"></a>`df` | `int` |  |
| <a name="fld-whitetest.pvalue"></a>`pValue` | `real` |  |

### <a name="val-ramseyreset"></a>`ramseyReset`

```sml
val ramseyReset : {power : int} -> ols_fit -> {fStat : real, df1 : int, df2 : int, pValue : real}
```

`ramseyReset spec fit` performs Ramsey's RESET F-test for functional-form misspecification up to `power >= 2`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `power < 2`, `power` exceeds limits, or residual degrees of freedom are insufficient.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ramseyreset.power"></a>`power` | `int` |  |

### <a name="val-breuschgodfrey"></a>`breuschGodfrey`

```sml
val breuschGodfrey : {lags : int} -> ols_fit -> {stat : real, df : int, pValue : real}
```

`breuschGodfrey spec fit` performs the Breusch-Godfrey LM test for serial correlation up to `lags >= 1`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `lags < 1`, `lags` exceeds limits, or sample size is insufficient.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-breuschgodfrey.lags"></a>`lags` | `int` |  |

### <a name="val-waldlinear"></a>`waldLinear`

```sml
val waldLinear : {rMat : Tensor.f64, qVec : Tensor.f64} -> ols_fit -> {stat : real, df : int, pValue : real}
```

`waldLinear spec fit` tests the linear restriction `R * beta = q` via Wald chi-square using `fit`'s covariance.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-finite inputs, restrictions on aliased terms, or singular covariance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-waldlinear.rmat"></a>`rMat` | `Tensor.f64` |  |
| <a name="fld-waldlinear.qvec"></a>`qVec` | `Tensor.f64` |  |

## Robust M/MM &amp; Quantile Regression

### <a name="val-fitrobustm"></a>`fitRobustM`

```sml
val fitRobustM : {norm : robust_norm, maxIter : int, tol : real} -> {
  x : Tensor.f64,
  y : Tensor.f64,
  featureNames : string vector option
} -> robust_fit
```

`fitRobustM cfg data` fits a robust M-estimator by IRLS with `norm` and MAD scale updates.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `norm`/`maxIter`/`tol`, non-finite/empty inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitrobustm.norm"></a>`norm` | `robust_norm` |  |
| <a name="fld-fitrobustm.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitrobustm.tol"></a>`tol` | `real` |  |

### <a name="val-fitrobustmm"></a>`fitRobustMm`

```sml
val fitRobustMm : {seed : Word64.word} -> {
  x : Tensor.f64,
  y : Tensor.f64,
  featureNames : string vector option
} -> robust_fit
```

`fitRobustMm cfg data` fits a high-breakdown Yohai MM-estimator initialized by Fast-S with deterministic `seed`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite/empty inputs, shape mismatch, or insufficient data.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitrobustmm.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-robustcoeftable"></a>`robustCoefTable`

```sml
val robustCoefTable : robust_fit -> coef_row vector
```

`robustCoefTable fit` returns coefficient inference rows for robust regression `fit`.

### <a name="val-fitquantile"></a>`fitQuantile`

```sml
val fitQuantile : {
  tau : real,
  seMethod : string,
  bootstrapReps : int,
  seed : Word64.word,
  alpha : real
} -> {
  x : Tensor.f64,
  y : Tensor.f64,
  featureNames : string vector option
} -> quantile_fit
```

`fitQuantile cfg data` fits linear quantile regression at `tau in (0, 1)` via Portnoy-Koenker Frisch-Newton IPM.

Supports `"nid"` (Hendricks-Koenker sparsity), `"ker"` (Powell kernel), and `"boot"` (xy-pair bootstrap) standard errors.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `tau`/`seMethod`/`alpha`/`bootstrapReps`, non-finite/empty data, or convergence failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitquantile.tau"></a>`tau` | `real` |  |
| <a name="fld-fitquantile.semethod"></a>`seMethod` | `string` |  |
| <a name="fld-fitquantile.bootstrapreps"></a>`bootstrapReps` | `int` |  |
| <a name="fld-fitquantile.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-fitquantile.alpha"></a>`alpha` | `real` |  |

### <a name="val-quantilecoeftable"></a>`quantileCoefTable`

```sml
val quantileCoefTable : quantile_fit -> coef_row vector
```

`quantileCoefTable fit` returns coefficient inference rows with `(1 - alpha)` CIs for quantile regression `fit`.

### <a name="val-quantilepredict"></a>`quantilePredict`

```sml
val quantilePredict : quantile_fit -> Tensor.f64 -> Tensor.f64
```

`quantilePredict fit xNew` predicts conditional `tau`\-quantiles at design matrix `xNew`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch or non-finite values in `xNew`.

### <a name="val-quantiledualitygap"></a>`quantileDualityGap`

```sml
val quantileDualityGap : quantile_fit -> real
```

`quantileDualityGap fit` returns the primal-dual objective gap `|P(beta) - D(d)|` certifying IPM optimality.

---

<sub>Generated by runedoc from lib/stats/regression\_sig.sml; do not edit.</sub>
