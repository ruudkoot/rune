# structure StateSpace

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **StateSpace**

|  |  |
| --- | --- |
| Signature | [`STATE_SPACE`](../sig/STATE_SPACE.md) |
| Status | required |
| Members | 22 |
| Tests | not listed |
| Source | [lib/stats/state\_space.sml](../../../../lib/stats/state_space.sml) |

## Synopsis

```sml
structure StateSpace :> STATE_SPACE
```

Linear Gaussian state-space models: Joseph-stabilized Kalman filter with exact
missing-`NaN` projection and exact diffuse initialization, RTS state and
disturbance smoothers, Durbin-Koopman simulation smoother, structural time
series, and Hamilton-Kim Markov-switching autoregressive models.

## Members

What each means is on [`STATE_SPACE`](../sig/STATE_SPACE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`kalman_result`](../sig/STATE_SPACE.md#type-kalman_result) | `{diffuseSteps : int, filteredCov : real Tensor.t, filteredStates : real Tensor.t, forecastCov : real Tensor.t, forecastState : real Tensor.t, innovationCov : real Tensor.t, innovations : real Tensor.t, logLik : real, logLikTerms : real Tensor.t, obsMask : bool Tensor.t, predictedCov : real Tensor.t, predictedInfCov : real Tensor.t, predictedStates : real Tensor.t}` |
| type | [`markov_switching_fit`](../sig/STATE_SPACE.md#type-markov_switching_fit) | `{aic : real, arOrder : int, bic : real, converged : bool, filteredProbs : real Tensor.t, iterations : int, kRegimes : int, logLik : real, predictedProbs : real Tensor.t, regimeAr : real Tensor.t, regimeMeans : real Tensor.t, regimeVariances : real Tensor.t, smoothedProbs : real Tensor.t, stationaryProbs : real Tensor.t, transitionMatrix : real Tensor.t}` |
| type | [`markov_switching_spec`](../sig/STATE_SPACE.md#type-markov_switching_spec) | `{arOrder : int, kRegimes : int, maxIter : int, switchingAr : bool, switchingVariance : bool, tol : real}` |
| type | [`nonlinear_filter_result`](../sig/STATE_SPACE.md#type-nonlinear_filter_result) | `{filteredCov : real Tensor.t, filteredStates : real Tensor.t, innovationCov : real Tensor.t, innovations : real Tensor.t, logLik : real, predictedCov : real Tensor.t, predictedStates : real Tensor.t}` |
| type | [`particle_filter_result`](../sig/STATE_SPACE.md#type-particle_filter_result) | `{ess : real Tensor.t, filteredMeans : real Tensor.t, filteredVars : real Tensor.t, logLik : real, nResamples : int, rng : Random.gen}` |
| type | [`smooth_result`](../sig/STATE_SPACE.md#type-smooth_result) | `{filtered : kalman_result, logLik : real, smoothedCov : real Tensor.t, smoothedEps : real Tensor.t, smoothedEpsCov : real Tensor.t, smoothedEta : real Tensor.t, smoothedEtaCov : real Tensor.t, smoothedStates : real Tensor.t}` |
| type | [`sqrt_kalman_result`](../sig/STATE_SPACE.md#type-sqrt_kalman_result) | `{filteredCov : real Tensor.t, filteredSqrtCov : real Tensor.t, filteredStates : real Tensor.t, innovationCov : real Tensor.t, innovations : real Tensor.t, logLik : real, logLikTerms : real Tensor.t, predictedCov : real Tensor.t, predictedSqrtCov : real Tensor.t, predictedStates : real Tensor.t}` |
| type | [`ssm_spec`](../sig/STATE_SPACE.md#type-ssm_spec) | `{H : real Tensor.t tv, P1 : real Tensor.t, Q : real Tensor.t tv, R : real Tensor.t tv, T : real Tensor.t tv, Z : real Tensor.t tv, a1 : real Tensor.t, c : real Tensor.t tv option, d : real Tensor.t tv option, diffuse : bool}` |
| type | [`structural_fit`](../sig/STATE_SPACE.md#type-structural_fit) | `{aic : real, bic : real, converged : bool, filter : kalman_result, kind : structural_kind, level : real Tensor.t, levelVar : real, logLik : real, obsVar : real, residuals : real Tensor.t, seasonal : real Tensor.t option, seasonalVar : real option, slope : real Tensor.t option, slopeVar : real option, smooth : smooth_result, spec : ssm_spec}` |
| datatype | [`structural_kind`](../sig/STATE_SPACE.md#type-structural_kind) | `LocalLevel` &#124; `LocalLinearTrend` &#124; `BstsSeasonal` |
| datatype | [`tv`](../sig/STATE_SPACE.md#type-tv) | `TimeInvariant` &#124; `TimeVarying` |
| val | [`defaultMarkovSpec`](../sig/STATE_SPACE.md#val-defaultmarkovspec) | `int -> markov_switching_spec` |
| val | [`ekfFilter`](../sig/STATE_SPACE.md#val-ekffilter) | `{H : real Tensor.t, P1 : real Tensor.t, Q : real Tensor.t, a1 : real Tensor.t, obsFn : RealVector.vector * int -> RealVector.vector, obsJac : (RealVector.vector * int -> real Tensor.t) option, transFn : RealVector.vector * int -> RealVector.vector, transJac : (RealVector.vector * int -> real Tensor.t) option} -> real Tensor.t -> nonlinear_filter_result` |
| val | [`fitMarkovSwitching`](../sig/STATE_SPACE.md#val-fitmarkovswitching) | `markov_switching_spec -> real Tensor.t -> markov_switching_fit` |
| val | [`fitStructural`](../sig/STATE_SPACE.md#val-fitstructural) | `structural_kind -> real Tensor.t -> structural_fit` |
| val | [`forecastStructural`](../sig/STATE_SPACE.md#val-forecaststructural) | `structural_fit -> int -> {lower95 : real Tensor.t, mean : real Tensor.t, upper95 : real Tensor.t, variance : real Tensor.t}` |
| val | [`kalmanFilter`](../sig/STATE_SPACE.md#val-kalmanfilter) | `ssm_spec -> real Tensor.t -> kalman_result` |
| val | [`kalmanFilterSqrt`](../sig/STATE_SPACE.md#val-kalmanfiltersqrt) | `ssm_spec -> real Tensor.t -> sqrt_kalman_result` |
| val | [`particleFilter`](../sig/STATE_SPACE.md#val-particlefilter) | `{essThreshold : real, initDraw : Random.gen -> RealVector.vector * Random.gen, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, nParticles : int, obsLogLik : RealVector.vector * RealVector.vector * int -> real, rng : Random.gen, stateDim : int, stepState : RealVector.vector * int * Random.gen -> RealVector.vector * Random.gen} -> real Tensor.t -> particle_filter_result` |
| val | [`rtsSmooth`](../sig/STATE_SPACE.md#val-rtssmooth) | `ssm_spec -> real Tensor.t -> smooth_result` |
| val | [`simulationSmooth`](../sig/STATE_SPACE.md#val-simulationsmooth) | `ssm_spec -> real Tensor.t -> int * Random.gen -> {eps : real Tensor.t, eta : real Tensor.t, states : real Tensor.t} * Random.gen` |
| val | [`ukfFilter`](../sig/STATE_SPACE.md#val-ukffilter) | `{H : real Tensor.t, P1 : real Tensor.t, Q : real Tensor.t, a1 : real Tensor.t, alpha : real, beta : real, kappa : real, obsFn : RealVector.vector * int -> RealVector.vector, transFn : RealVector.vector * int -> RealVector.vector} -> real Tensor.t -> nonlinear_filter_result` |

---

<sub>Generated by runedoc from lib/stats/state\_space.sml; do not edit.</sub>
