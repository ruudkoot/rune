# signature STATE_SPACE

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATE_SPACE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/stats/state\_space\_sig.sml](../../../../lib/stats/state_space_sig.sml) |

## Synopsis

```sml
signature STATE_SPACE
structure StateSpace :> STATE_SPACE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StateSpace`](../str/StateSpace.md) | Linear Gaussian state-space models: Joseph-stabilized Kalman filter with exact missing-`NaN` projection and exact diffuse initialization, RTS state and disturbance smoothers, Durbin-Koopman simulation smoother, structural time series, and Hamilton-Kim Markov-switching autoregressive models. | [lib/stats/state\_space.sml](../../../../lib/stats/state_space.sml) |

Linear Gaussian state-space models: Joseph-stabilized Kalman filter with exact
missing-`NaN` projection and exact diffuse initialization, RTS state and
disturbance smoothers, Durbin-Koopman simulation smoother, structural time
series, and Hamilton-Kim Markov-switching autoregressive models.

## Contents

[Filtering &amp; Smoothing](#filtering--smoothing) &middot;
[Structural Time Series &amp; Forecasting](#structural-time-series--forecasting) &middot;
[Markov-Switching Autoregressive Models](#markov-switching-autoregressive-models)

## Interface

<pre>
signature STATE_SPACE =
sig
  datatype 'a <a href="#type-tv">tv</a> =
      <a href="#con-timeinvariant">TimeInvariant</a> of 'a
    | <a href="#con-timevarying">TimeVarying</a> of 'a vector
  type <a href="#type-ssm_spec">ssm_spec</a> = {
    <a href="#fld-ssm_spec.z">Z</a> : Tensor.f64 tv,
    <a href="#fld-ssm_spec.t">T</a> : Tensor.f64 tv,
    <a href="#fld-ssm_spec.r">R</a> : Tensor.f64 tv,
    <a href="#fld-ssm_spec.q">Q</a> : Tensor.f64 tv,
    <a href="#fld-ssm_spec.h">H</a> : Tensor.f64 tv,
    <a href="#fld-ssm_spec.d">d</a> : Tensor.f64 tv option,
    <a href="#fld-ssm_spec.c">c</a> : Tensor.f64 tv option,
    <a href="#fld-ssm_spec.a1">a1</a> : Tensor.f64,
    <a href="#fld-ssm_spec.p1">P1</a> : Tensor.f64,
    <a href="#fld-ssm_spec.diffuse">diffuse</a> : bool
  }
  type <a href="#type-kalman_result">kalman_result</a> = {
    <a href="#fld-kalman_result.filteredstates">filteredStates</a> : Tensor.f64,
    <a href="#fld-kalman_result.filteredcov">filteredCov</a> : Tensor.f64,
    <a href="#fld-kalman_result.predictedstates">predictedStates</a> : Tensor.f64,
    <a href="#fld-kalman_result.predictedcov">predictedCov</a> : Tensor.f64,
    <a href="#fld-kalman_result.predictedinfcov">predictedInfCov</a> : Tensor.f64,
    <a href="#fld-kalman_result.innovations">innovations</a> : Tensor.f64,
    <a href="#fld-kalman_result.innovationcov">innovationCov</a> : Tensor.f64,
    <a href="#fld-kalman_result.obsmask">obsMask</a> : Tensor.mask,
    <a href="#fld-kalman_result.loglik">logLik</a> : real,
    <a href="#fld-kalman_result.loglikterms">logLikTerms</a> : Tensor.f64,
    <a href="#fld-kalman_result.diffusesteps">diffuseSteps</a> : int,
    <a href="#fld-kalman_result.forecaststate">forecastState</a> : Tensor.f64,
    <a href="#fld-kalman_result.forecastcov">forecastCov</a> : Tensor.f64
  }
  type <a href="#type-smooth_result">smooth_result</a> = {
    <a href="#fld-smooth_result.filtered">filtered</a> : kalman_result,
    <a href="#fld-smooth_result.smoothedstates">smoothedStates</a> : Tensor.f64,
    <a href="#fld-smooth_result.smoothedcov">smoothedCov</a> : Tensor.f64,
    <a href="#fld-smooth_result.smoothedeta">smoothedEta</a> : Tensor.f64,
    <a href="#fld-smooth_result.smoothedetacov">smoothedEtaCov</a> : Tensor.f64,
    <a href="#fld-smooth_result.smoothedeps">smoothedEps</a> : Tensor.f64,
    <a href="#fld-smooth_result.smoothedepscov">smoothedEpsCov</a> : Tensor.f64,
    <a href="#fld-smooth_result.loglik">logLik</a> : real
  }
  datatype <a href="#type-structural_kind">structural_kind</a> =
      <a href="#con-locallevel">LocalLevel</a>
    | <a href="#con-locallineartrend">LocalLinearTrend</a>
    | <a href="#con-bstsseasonal">BstsSeasonal</a> of int
  type <a href="#type-structural_fit">structural_fit</a> = {
    <a href="#fld-structural_fit.kind">kind</a> : structural_kind,
    <a href="#fld-structural_fit.spec">spec</a> : ssm_spec,
    <a href="#fld-structural_fit.filter">filter</a> : kalman_result,
    <a href="#fld-structural_fit.smooth">smooth</a> : smooth_result,
    <a href="#fld-structural_fit.obsvar">obsVar</a> : real,
    <a href="#fld-structural_fit.levelvar">levelVar</a> : real,
    <a href="#fld-structural_fit.slopevar">slopeVar</a> : real option,
    <a href="#fld-structural_fit.seasonalvar">seasonalVar</a> : real option,
    <a href="#fld-structural_fit.level">level</a> : Tensor.f64,
    <a href="#fld-structural_fit.slope">slope</a> : Tensor.f64 option,
    <a href="#fld-structural_fit.seasonal">seasonal</a> : Tensor.f64 option,
    <a href="#fld-structural_fit.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-structural_fit.loglik">logLik</a> : real,
    <a href="#fld-structural_fit.aic">aic</a> : real,
    <a href="#fld-structural_fit.bic">bic</a> : real,
    <a href="#fld-structural_fit.converged">converged</a> : bool
  }
  type <a href="#type-markov_switching_spec">markov_switching_spec</a> = {
    <a href="#fld-markov_switching_spec.kregimes">kRegimes</a> : int,
    <a href="#fld-markov_switching_spec.arorder">arOrder</a> : int,
    <a href="#fld-markov_switching_spec.switchingvariance">switchingVariance</a> : bool,
    <a href="#fld-markov_switching_spec.switchingar">switchingAr</a> : bool,
    <a href="#fld-markov_switching_spec.maxiter">maxIter</a> : int,
    <a href="#fld-markov_switching_spec.tol">tol</a> : real
  }
  type <a href="#type-markov_switching_fit">markov_switching_fit</a> = {
    <a href="#fld-markov_switching_fit.kregimes">kRegimes</a> : int,
    <a href="#fld-markov_switching_fit.arorder">arOrder</a> : int,
    <a href="#fld-markov_switching_fit.regimemeans">regimeMeans</a> : Tensor.f64,
    <a href="#fld-markov_switching_fit.regimear">regimeAr</a> : Tensor.f64,
    <a href="#fld-markov_switching_fit.regimevariances">regimeVariances</a> : Tensor.f64,
    <a href="#fld-markov_switching_fit.transitionmatrix">transitionMatrix</a> : Tensor.f64,
    <a href="#fld-markov_switching_fit.stationaryprobs">stationaryProbs</a> : Tensor.f64,
    <a href="#fld-markov_switching_fit.filteredprobs">filteredProbs</a> : Tensor.f64,
    <a href="#fld-markov_switching_fit.predictedprobs">predictedProbs</a> : Tensor.f64,
    <a href="#fld-markov_switching_fit.smoothedprobs">smoothedProbs</a> : Tensor.f64,
    <a href="#fld-markov_switching_fit.loglik">logLik</a> : real,
    <a href="#fld-markov_switching_fit.aic">aic</a> : real,
    <a href="#fld-markov_switching_fit.bic">bic</a> : real,
    <a href="#fld-markov_switching_fit.converged">converged</a> : bool,
    <a href="#fld-markov_switching_fit.iterations">iterations</a> : int
  }
  val <a href="#val-kalmanfilter">kalmanFilter</a> : ssm_spec -&gt; Tensor.f64 -&gt; kalman_result
  val <a href="#val-rtssmooth">rtsSmooth</a> : ssm_spec -&gt; Tensor.f64 -&gt; smooth_result
  val <a href="#val-simulationsmooth">simulationSmooth</a> : ssm_spec -&gt; Tensor.f64 -&gt; int * Random.gen -&gt; {
    <a href="#fld-simulationsmooth.states">states</a> : Tensor.f64,
    <a href="#fld-simulationsmooth.eta">eta</a> : Tensor.f64,
    <a href="#fld-simulationsmooth.eps">eps</a> : Tensor.f64
  } * Random.gen
  val <a href="#val-fitstructural">fitStructural</a> : structural_kind -&gt; Tensor.f64 -&gt; structural_fit
  val <a href="#val-forecaststructural">forecastStructural</a> : structural_fit -&gt; int -&gt; {
    <a href="#fld-forecaststructural.mean">mean</a> : Tensor.f64,
    <a href="#fld-forecaststructural.variance">variance</a> : Tensor.f64,
    <a href="#fld-forecaststructural.lower95">lower95</a> : Tensor.f64,
    <a href="#fld-forecaststructural.upper95">upper95</a> : Tensor.f64
  }
  val <a href="#val-defaultmarkovspec">defaultMarkovSpec</a> : int -&gt; markov_switching_spec
  val <a href="#val-fitmarkovswitching">fitMarkovSwitching</a> : markov_switching_spec -&gt; Tensor.f64 -&gt; markov_switching_fit
end
</pre>

### <a name="type-tv"></a>`tv`

```sml
datatype 'a tv =
    TimeInvariant of 'a
  | TimeVarying of 'a vector
```

Time-invariant or time-varying parameter wrapper for state-space matrices and vectors.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-timeinvariant"></a>`TimeInvariant` | `'a` | Constant matrix or vector shared across all time steps. |
| <a name="con-timevarying"></a>`TimeVarying` | `'a vector` | Length-`n` vector of per-step matrices or vectors. |

### <a name="type-ssm_spec"></a>`ssm_spec`

```sml
type ssm_spec = {
  Z : Tensor.f64 tv,
  T : Tensor.f64 tv,
  R : Tensor.f64 tv,
  Q : Tensor.f64 tv,
  H : Tensor.f64 tv,
  d : Tensor.f64 tv option,
  c : Tensor.f64 tv option,
  a1 : Tensor.f64,
  P1 : Tensor.f64,
  diffuse : bool
}
```

Linear Gaussian state-space model specification in Durbin-Koopman form.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ssm_spec.z"></a>`Z` | `Tensor.f64 tv` |  |
| <a name="fld-ssm_spec.t"></a>`T` | `Tensor.f64 tv` |  |
| <a name="fld-ssm_spec.r"></a>`R` | `Tensor.f64 tv` |  |
| <a name="fld-ssm_spec.q"></a>`Q` | `Tensor.f64 tv` |  |
| <a name="fld-ssm_spec.h"></a>`H` | `Tensor.f64 tv` |  |
| <a name="fld-ssm_spec.d"></a>`d` | `Tensor.f64 tv option` |  |
| <a name="fld-ssm_spec.c"></a>`c` | `Tensor.f64 tv option` |  |
| <a name="fld-ssm_spec.a1"></a>`a1` | `Tensor.f64` |  |
| <a name="fld-ssm_spec.p1"></a>`P1` | `Tensor.f64` |  |
| <a name="fld-ssm_spec.diffuse"></a>`diffuse` | `bool` |  |

### <a name="type-kalman_result"></a>`kalman_result`

```sml
type kalman_result = {
  filteredStates : Tensor.f64,
  filteredCov : Tensor.f64,
  predictedStates : Tensor.f64,
  predictedCov : Tensor.f64,
  predictedInfCov : Tensor.f64,
  innovations : Tensor.f64,
  innovationCov : Tensor.f64,
  obsMask : Tensor.mask,
  logLik : real,
  logLikTerms : Tensor.f64,
  diffuseSteps : int,
  forecastState : Tensor.f64,
  forecastCov : Tensor.f64
}
```

Output of [`kalmanFilter`](#val-kalmanfilter): filtered and predicted states/covariances, innovations, and exact log-likelihood.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kalman_result.filteredstates"></a>`filteredStates` | `Tensor.f64` |  |
| <a name="fld-kalman_result.filteredcov"></a>`filteredCov` | `Tensor.f64` |  |
| <a name="fld-kalman_result.predictedstates"></a>`predictedStates` | `Tensor.f64` |  |
| <a name="fld-kalman_result.predictedcov"></a>`predictedCov` | `Tensor.f64` |  |
| <a name="fld-kalman_result.predictedinfcov"></a>`predictedInfCov` | `Tensor.f64` |  |
| <a name="fld-kalman_result.innovations"></a>`innovations` | `Tensor.f64` |  |
| <a name="fld-kalman_result.innovationcov"></a>`innovationCov` | `Tensor.f64` |  |
| <a name="fld-kalman_result.obsmask"></a>`obsMask` | `Tensor.mask` |  |
| <a name="fld-kalman_result.loglik"></a>`logLik` | `real` |  |
| <a name="fld-kalman_result.loglikterms"></a>`logLikTerms` | `Tensor.f64` |  |
| <a name="fld-kalman_result.diffusesteps"></a>`diffuseSteps` | `int` |  |
| <a name="fld-kalman_result.forecaststate"></a>`forecastState` | `Tensor.f64` |  |
| <a name="fld-kalman_result.forecastcov"></a>`forecastCov` | `Tensor.f64` |  |

### <a name="type-smooth_result"></a>`smooth_result`

```sml
type smooth_result = {
  filtered : kalman_result,
  smoothedStates : Tensor.f64,
  smoothedCov : Tensor.f64,
  smoothedEta : Tensor.f64,
  smoothedEtaCov : Tensor.f64,
  smoothedEps : Tensor.f64,
  smoothedEpsCov : Tensor.f64,
  logLik : real
}
```

Output of [`rtsSmooth`](#val-rtssmooth): smoothed states, state disturbances, observation disturbances, and covariances.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smooth_result.filtered"></a>`filtered` | `kalman_result` |  |
| <a name="fld-smooth_result.smoothedstates"></a>`smoothedStates` | `Tensor.f64` |  |
| <a name="fld-smooth_result.smoothedcov"></a>`smoothedCov` | `Tensor.f64` |  |
| <a name="fld-smooth_result.smoothedeta"></a>`smoothedEta` | `Tensor.f64` |  |
| <a name="fld-smooth_result.smoothedetacov"></a>`smoothedEtaCov` | `Tensor.f64` |  |
| <a name="fld-smooth_result.smoothedeps"></a>`smoothedEps` | `Tensor.f64` |  |
| <a name="fld-smooth_result.smoothedepscov"></a>`smoothedEpsCov` | `Tensor.f64` |  |
| <a name="fld-smooth_result.loglik"></a>`logLik` | `real` |  |

### <a name="type-structural_kind"></a>`structural_kind`

```sml
datatype structural_kind =
    LocalLevel
  | LocalLinearTrend
  | BstsSeasonal of int
```

Structural time-series model family.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-locallevel"></a>`LocalLevel` |  | Random-walk level plus observation noise. |
| <a name="con-locallineartrend"></a>`LocalLinearTrend` |  | Random-walk level and slope plus observation noise. |
| <a name="con-bstsseasonal"></a>`BstsSeasonal` | `int` | Local linear trend plus dummy seasonal component of period `s >= 2`. |

### <a name="type-structural_fit"></a>`structural_fit`

```sml
type structural_fit = {
  kind : structural_kind,
  spec : ssm_spec,
  filter : kalman_result,
  smooth : smooth_result,
  obsVar : real,
  levelVar : real,
  slopeVar : real option,
  seasonalVar : real option,
  level : Tensor.f64,
  slope : Tensor.f64 option,
  seasonal : Tensor.f64 option,
  residuals : Tensor.f64,
  logLik : real,
  aic : real,
  bic : real,
  converged : bool
}
```

Fitted structural time-series model with variance components and smoothed components.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-structural_fit.kind"></a>`kind` | `structural_kind` |  |
| <a name="fld-structural_fit.spec"></a>`spec` | `ssm_spec` |  |
| <a name="fld-structural_fit.filter"></a>`filter` | `kalman_result` |  |
| <a name="fld-structural_fit.smooth"></a>`smooth` | `smooth_result` |  |
| <a name="fld-structural_fit.obsvar"></a>`obsVar` | `real` |  |
| <a name="fld-structural_fit.levelvar"></a>`levelVar` | `real` |  |
| <a name="fld-structural_fit.slopevar"></a>`slopeVar` | `real option` |  |
| <a name="fld-structural_fit.seasonalvar"></a>`seasonalVar` | `real option` |  |
| <a name="fld-structural_fit.level"></a>`level` | `Tensor.f64` |  |
| <a name="fld-structural_fit.slope"></a>`slope` | `Tensor.f64 option` |  |
| <a name="fld-structural_fit.seasonal"></a>`seasonal` | `Tensor.f64 option` |  |
| <a name="fld-structural_fit.residuals"></a>`residuals` | `Tensor.f64` |  |
| <a name="fld-structural_fit.loglik"></a>`logLik` | `real` |  |
| <a name="fld-structural_fit.aic"></a>`aic` | `real` |  |
| <a name="fld-structural_fit.bic"></a>`bic` | `real` |  |
| <a name="fld-structural_fit.converged"></a>`converged` | `bool` |  |

### <a name="type-markov_switching_spec"></a>`markov_switching_spec`

```sml
type markov_switching_spec = {
  kRegimes : int,
  arOrder : int,
  switchingVariance : bool,
  switchingAr : bool,
  maxIter : int,
  tol : real
}
```

Configuration for Hamilton-Kim Markov-switching autoregressive estimation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-markov_switching_spec.kregimes"></a>`kRegimes` | `int` |  |
| <a name="fld-markov_switching_spec.arorder"></a>`arOrder` | `int` |  |
| <a name="fld-markov_switching_spec.switchingvariance"></a>`switchingVariance` | `bool` |  |
| <a name="fld-markov_switching_spec.switchingar"></a>`switchingAr` | `bool` |  |
| <a name="fld-markov_switching_spec.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-markov_switching_spec.tol"></a>`tol` | `real` |  |

### <a name="type-markov_switching_fit"></a>`markov_switching_fit`

```sml
type markov_switching_fit = {
  kRegimes : int,
  arOrder : int,
  regimeMeans : Tensor.f64,
  regimeAr : Tensor.f64,
  regimeVariances : Tensor.f64,
  transitionMatrix : Tensor.f64,
  stationaryProbs : Tensor.f64,
  filteredProbs : Tensor.f64,
  predictedProbs : Tensor.f64,
  smoothedProbs : Tensor.f64,
  logLik : real,
  aic : real,
  bic : real,
  converged : bool,
  iterations : int
}
```

Fitted `K`\-regime Markov-switching autoregressive model with Hamilton filtered and Kim smoothed probabilities.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-markov_switching_fit.kregimes"></a>`kRegimes` | `int` |  |
| <a name="fld-markov_switching_fit.arorder"></a>`arOrder` | `int` |  |
| <a name="fld-markov_switching_fit.regimemeans"></a>`regimeMeans` | `Tensor.f64` |  |
| <a name="fld-markov_switching_fit.regimear"></a>`regimeAr` | `Tensor.f64` |  |
| <a name="fld-markov_switching_fit.regimevariances"></a>`regimeVariances` | `Tensor.f64` |  |
| <a name="fld-markov_switching_fit.transitionmatrix"></a>`transitionMatrix` | `Tensor.f64` |  |
| <a name="fld-markov_switching_fit.stationaryprobs"></a>`stationaryProbs` | `Tensor.f64` |  |
| <a name="fld-markov_switching_fit.filteredprobs"></a>`filteredProbs` | `Tensor.f64` |  |
| <a name="fld-markov_switching_fit.predictedprobs"></a>`predictedProbs` | `Tensor.f64` |  |
| <a name="fld-markov_switching_fit.smoothedprobs"></a>`smoothedProbs` | `Tensor.f64` |  |
| <a name="fld-markov_switching_fit.loglik"></a>`logLik` | `real` |  |
| <a name="fld-markov_switching_fit.aic"></a>`aic` | `real` |  |
| <a name="fld-markov_switching_fit.bic"></a>`bic` | `real` |  |
| <a name="fld-markov_switching_fit.converged"></a>`converged` | `bool` |  |
| <a name="fld-markov_switching_fit.iterations"></a>`iterations` | `int` |  |

## Filtering &amp; Smoothing

### <a name="val-kalmanfilter"></a>`kalmanFilter`

```sml
val kalmanFilter : ssm_spec -> Tensor.f64 -> kalman_result
```

`kalmanFilter spec y` runs the Joseph-stabilized Kalman filter with exact `NaN` projection and diffuse initialization.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatches, non-finite system matrices, `Inf` in `y`, or singular innovation covariance.

**Example** `let val sp = {Z = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), T = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), R = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), Q = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), H = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), d = NONE, c = NONE, a1 = Tensor.zeros TensorDtype.f64 [1], P1 = Tensor.ones TensorDtype.f64 [1, 1], diffuse = false} val y = Tensor.fromRealVector ([3, 1], RealVector.fromList [1.0, 2.0, 3.0]) in Real.isFinite (#logLik (kalmanFilter sp y)) end`

### <a name="val-rtssmooth"></a>`rtsSmooth`

```sml
val rtsSmooth : ssm_spec -> Tensor.f64 -> smooth_result
```

`rtsSmooth spec y` runs the Rauch-Tung-Striebel state smoother and Durbin-Koopman disturbance smoother on `y`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatches, non-finite system matrices, `Inf` in `y`, or singular covariances.

**Example** `let val sp = {Z = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), T = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), R = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), Q = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), H = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), d = NONE, c = NONE, a1 = Tensor.zeros TensorDtype.f64 [1], P1 = Tensor.ones TensorDtype.f64 [1, 1], diffuse = false} val y = Tensor.fromRealVector ([2, 1], RealVector.fromList [1.0, 2.0]) in Tensor.shape (#smoothedStates (rtsSmooth sp y)) = [2, 1] end`

### <a name="val-simulationsmooth"></a>`simulationSmooth`

```sml
val simulationSmooth : ssm_spec -> Tensor.f64 -> int * Random.gen -> {
  states : Tensor.f64,
  eta : Tensor.f64,
  eps : Tensor.f64
} * Random.gen
```

`simulationSmooth spec y (nDraws, gen)` draws `nDraws` posterior trajectories via Durbin-Koopman simulation smoothing.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `nDraws`, shape mismatches, non-finite system matrices, or singular covariances.

**Example** `let val sp = {Z = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), T = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), R = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), Q = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), H = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), d = NONE, c = NONE, a1 = Tensor.zeros TensorDtype.f64 [1], P1 = Tensor.ones TensorDtype.f64 [1, 1], diffuse = false} val y = Tensor.fromRealVector ([2, 1], RealVector.fromList [1.0, 2.0]) val (res, _) = simulationSmooth sp y (2, Random.fromSeed 0w1) in Tensor.shape (#states res) = [2, 2, 1] end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simulationsmooth.states"></a>`states` | `Tensor.f64` |  |
| <a name="fld-simulationsmooth.eta"></a>`eta` | `Tensor.f64` |  |
| <a name="fld-simulationsmooth.eps"></a>`eps` | `Tensor.f64` |  |

## Structural Time Series &amp; Forecasting

### <a name="val-fitstructural"></a>`fitStructural`

```sml
val fitStructural : structural_kind -> Tensor.f64 -> structural_fit
```

`fitStructural kind y` fits a diffuse structural state-space model ([`LocalLevel`](#con-locallevel), [`LocalLinearTrend`](#con-locallineartrend), or [`BstsSeasonal`](#con-bstsseasonal)).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `y` has insufficient non-missing data, `Inf` entries, invalid seasonal period, or optimization fails.

### <a name="val-forecaststructural"></a>`forecastStructural`

```sml
val forecastStructural : structural_fit -> int -> {
  mean : Tensor.f64,
  variance : Tensor.f64,
  lower95 : Tensor.f64,
  upper95 : Tensor.f64
}
```

`forecastStructural fit horizon` computes `horizon`\-step ahead out-of-sample forecast means, variances, and 95% intervals.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `horizon < 0` or `horizon` exceeds `maxSamples`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-forecaststructural.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-forecaststructural.variance"></a>`variance` | `Tensor.f64` |  |
| <a name="fld-forecaststructural.lower95"></a>`lower95` | `Tensor.f64` |  |
| <a name="fld-forecaststructural.upper95"></a>`upper95` | `Tensor.f64` |  |

## Markov-Switching Autoregressive Models

### <a name="val-defaultmarkovspec"></a>`defaultMarkovSpec`

```sml
val defaultMarkovSpec : int -> markov_switching_spec
```

`defaultMarkovSpec k` returns a default `K`\-regime mean-variance Markov-switching specification (`arOrder = 0`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `k < 1` or `k` exceeds `maxOrder`.

**Example** `#kRegimes (defaultMarkovSpec 2) = 2`

### <a name="val-fitmarkovswitching"></a>`fitMarkovSwitching`

```sml
val fitMarkovSwitching : markov_switching_spec -> Tensor.f64 -> markov_switching_fit
```

`fitMarkovSwitching spec y` fits a `K`\-regime Markov-switching autoregressive model via Hamilton filter and Kim smoother.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `spec` is invalid, `y` is non-finite or too short, or estimation fails.

---

<sub>Generated by runedoc from lib/stats/state\_space\_sig.sml; do not edit.</sub>
