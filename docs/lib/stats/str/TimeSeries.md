# structure TimeSeries

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **TimeSeries**

|  |  |
| --- | --- |
| Signature | [`TIME_SERIES`](../sig/TIME_SERIES.md) |
| Status | required |
| Members | 85 |
| Tests | not listed |
| Source | [lib/stats/time\_series.sml](../../../../lib/stats/time_series.sml) |

## Synopsis

```sml
structure TimeSeries :> TIME_SERIES
```

Time series diagnostics, seasonal decomposition, ARIMA/SARIMAX/autoArima/ETS
forecasting, VAR/SVAR/IRF/FEVD/Johansen/VECM multivariate analysis, and
ARCH-LM, GARCH/EGARCH/GJR-GARCH/APARCH, and DCC-GARCH volatility models.

## Members

What each means is on [`TIME_SERIES`](../sig/TIME_SERIES.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`arima_fit`](../sig/TIME_SERIES.md#type-arima_fit) | *a type of its own* |
| type | [`arima_order`](../sig/TIME_SERIES.md#type-arima_order) | `{d : int, p : int, q : int}` |
| type | [`bekk_garch_fit`](../sig/TIME_SERIES.md#type-bekk_garch_fit) | `{aMat : real Tensor.t, aic : real, bMat : real Tensor.t, bic : real, cMat : real Tensor.t, converged : bool, covariances : real Tensor.t, diagonal : bool, k : int, logLik : real, n : int}` |
| type | [`ccc_garch_fit`](../sig/TIME_SERIES.md#type-ccc_garch_fit) | `{aic : real, bic : real, corr : real Tensor.t, covariances : real Tensor.t, k : int, logLik : real, n : int, volatilities : real Tensor.t}` |
| type | [`dcc_garch_fit`](../sig/TIME_SERIES.md#type-dcc_garch_fit) | *a type of its own* |
| datatype | [`decomp_kind`](../sig/TIME_SERIES.md#type-decomp_kind) | `Additive` &#124; `Multiplicative` |
| datatype | [`ets_error`](../sig/TIME_SERIES.md#type-ets_error) | `EtsAdd` &#124; `EtsMul` |
| type | [`ets_fit`](../sig/TIME_SERIES.md#type-ets_fit) | *a type of its own* |
| datatype | [`ets_seasonal`](../sig/TIME_SERIES.md#type-ets_seasonal) | `EtsSeasNone` &#124; `EtsSeasAdd` &#124; `EtsSeasMul` |
| datatype | [`ets_trend`](../sig/TIME_SERIES.md#type-ets_trend) | `EtsTrendNone` &#124; `EtsTrendAdd` &#124; `EtsTrendAddDamped` |
| datatype | [`garch_dist`](../sig/TIME_SERIES.md#type-garch_dist) | `InnovNormal` &#124; `InnovStudentT` &#124; `InnovSkewT` &#124; `InnovGed` |
| type | [`garch_fit`](../sig/TIME_SERIES.md#type-garch_fit) | *a type of its own* |
| datatype | [`garch_model`](../sig/TIME_SERIES.md#type-garch_model) | `Garch` &#124; `Egarch` &#124; `GjrGarch` &#124; `Aparch` |
| datatype | [`inhomo_interp`](../sig/TIME_SERIES.md#type-inhomo_interp) | `InterpPrevious` &#124; `InterpLinear` &#124; `InterpNext` |
| type | [`seasonal_order`](../sig/TIME_SERIES.md#type-seasonal_order) | `{D : int, P : int, Q : int, s : int}` |
| type | [`svar_fit`](../sig/TIME_SERIES.md#type-svar_fit) | *a type of its own* |
| datatype | [`svar_kind`](../sig/TIME_SERIES.md#type-svar_kind) | `ShortRun` &#124; `LongRun` |
| type | [`transfer_fit`](../sig/TIME_SERIES.md#type-transfer_fit) | `{aic : real, ar : RealVector.vector, bic : real, converged : bool, delay : int, delta : RealVector.vector, fitted : real Tensor.t, intercept : real, logLik : real, ma : RealVector.vector, omega : RealVector.vector, residuals : real Tensor.t, sigma2 : real}` |
| datatype | [`trend_spec`](../sig/TIME_SERIES.md#type-trend_spec) | `TrendNone` &#124; `TrendConst` &#124; `TrendConstTrend` |
| type | [`var_fit`](../sig/TIME_SERIES.md#type-var_fit) | *a type of its own* |
| type | [`varma_fit`](../sig/TIME_SERIES.md#type-varma_fit) | `{aic : real, ar : real Tensor.t, bic : real, converged : bool, cov : real Tensor.t, k : int, lastEps : real Tensor.t, lastY : real Tensor.t, logLik : real, ma : real Tensor.t, mean : real Tensor.t, nObs : int, p : int, q : int, residuals : real Tensor.t}` |
| type | [`vecm_fit`](../sig/TIME_SERIES.md#type-vecm_fit) | *a type of its own* |
| val | [`acf`](../sig/TIME_SERIES.md#val-acf) | `{alpha : real, maxLag : int} -> real Tensor.t -> {acf : real Tensor.t, ciHi : real Tensor.t, ciLo : real Tensor.t, se : real Tensor.t}` |
| val | [`adfTest`](../sig/TIME_SERIES.md#val-adftest) | `{maxLag : int option, trend : trend_spec} -> real Tensor.t -> {crit1 : real, crit10 : real, crit5 : real, nObs : int, pValue : real, stat : real, usedLag : int}` |
| val | [`archLmTest`](../sig/TIME_SERIES.md#val-archlmtest) | `{lags : int} -> real Tensor.t -> {df : int, pValue : real, stat : real}` |
| val | [`arimaCoefTable`](../sig/TIME_SERIES.md#val-arimacoeftable) | `arima_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`arimaFitted`](../sig/TIME_SERIES.md#val-arimafitted) | `arima_fit -> real Tensor.t` |
| val | [`arimaParams`](../sig/TIME_SERIES.md#val-arimaparams) | `arima_fit -> {ar : real Tensor.t, exog : real Tensor.t option, ma : real Tensor.t, sar : real Tensor.t, sma : real Tensor.t, trend : real option}` |
| val | [`arimaResiduals`](../sig/TIME_SERIES.md#val-arimaresiduals) | `arima_fit -> real Tensor.t` |
| val | [`arimaSummary`](../sig/TIME_SERIES.md#val-arimasummary) | `arima_fit -> {aic : real, aicc : real, bic : real, converged : bool, logLik : real, n : int, nEff : int, order : arima_order, seasonal : seasonal_order, sigma2 : real}` |
| val | [`autoArima`](../sig/TIME_SERIES.md#val-autoarima) | `{exog : real Tensor.t option, ic : string, maxD : int, maxP : int, maxQ : int, maxSD : int, maxSP : int, maxSQ : int, period : int, seasonal : bool, stepwise : bool} -> real Tensor.t -> arima_fit` |
| val | [`ccf`](../sig/TIME_SERIES.md#val-ccf) | `{alpha : real, maxLag : int} -> real Tensor.t * real Tensor.t -> {ccf : real Tensor.t, ciHi : real Tensor.t, ciLo : real Tensor.t, lags : Int64.int Tensor.t}` |
| val | [`dccCorrelations`](../sig/TIME_SERIES.md#val-dcccorrelations) | `dcc_garch_fit -> real Tensor.t` |
| val | [`dccCovariances`](../sig/TIME_SERIES.md#val-dcccovariances) | `dcc_garch_fit -> real Tensor.t` |
| val | [`dccSummary`](../sig/TIME_SERIES.md#val-dccsummary) | `dcc_garch_fit -> {aic : real, bic : real, converged : bool, dccAlpha : real Tensor.t, dccBeta : real Tensor.t, k : int, logLik : real, n : int}` |
| val | [`decompose`](../sig/TIME_SERIES.md#val-decompose) | `{kind : decomp_kind, period : int} -> real Tensor.t -> {observed : real Tensor.t, resid : real Tensor.t, seasonal : real Tensor.t, trend : real Tensor.t}` |
| val | [`etsFitted`](../sig/TIME_SERIES.md#val-etsfitted) | `ets_fit -> real Tensor.t` |
| val | [`etsResiduals`](../sig/TIME_SERIES.md#val-etsresiduals) | `ets_fit -> real Tensor.t` |
| val | [`etsSummary`](../sig/TIME_SERIES.md#val-etssummary) | `ets_fit -> {aic : real, aicc : real, alpha : real, beta : real option, bic : real, converged : bool, error : ets_error, gamma : real option, logLik : real, period : int, phi : real option, seasonal : ets_seasonal, sigma2 : real, trend : ets_trend}` |
| val | [`fevd`](../sig/TIME_SERIES.md#val-fevd) | `{horizon : int} -> var_fit -> real Tensor.t` |
| val | [`fitArima`](../sig/TIME_SERIES.md#val-fitarima) | `{order : arima_order, trend : bool} -> real Tensor.t -> arima_fit` |
| val | [`fitBekkGarch`](../sig/TIME_SERIES.md#val-fitbekkgarch) | `{diagonal : bool, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxIter : int} -> real Tensor.t -> bekk_garch_fit` |
| val | [`fitCccGarch`](../sig/TIME_SERIES.md#val-fitcccgarch) | `{p : int, q : int} -> real Tensor.t -> ccc_garch_fit` |
| val | [`fitDccGarch`](../sig/TIME_SERIES.md#val-fitdccgarch) | `{dccA : int, dccB : int, dist : garch_dist, p : int, q : int, univariateModel : garch_model} -> real Tensor.t -> dcc_garch_fit` |
| val | [`fitEts`](../sig/TIME_SERIES.md#val-fitets) | `{damped : bool option, error : ets_error option, period : int, seasonal : ets_seasonal option, trend : ets_trend option} -> real Tensor.t -> ets_fit` |
| val | [`fitGarch`](../sig/TIME_SERIES.md#val-fitgarch) | `{dist : garch_dist, includeMean : bool, meanOrder : int, model : garch_model, p : int, q : int} -> real Tensor.t -> garch_fit` |
| val | [`fitSarimax`](../sig/TIME_SERIES.md#val-fitsarimax) | `{enforceInvertibility : bool, enforceStationarity : bool, exog : real Tensor.t option, order : arima_order, seasonal : seasonal_order, trend : bool} -> real Tensor.t -> arima_fit` |
| val | [`fitSvar`](../sig/TIME_SERIES.md#val-fitsvar) | `{aMask : real Tensor.t option, bMask : real Tensor.t option, kind : svar_kind} -> var_fit -> svar_fit` |
| val | [`fitTransferFunction`](../sig/TIME_SERIES.md#val-fittransferfunction) | `{arOrder : int, bOrder : int, delay : int, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maOrder : int, maxIter : int, rOrder : int} -> {x : real Tensor.t, y : real Tensor.t} -> transfer_fit` |
| val | [`fitVar`](../sig/TIME_SERIES.md#val-fitvar) | `{exog : real Tensor.t option, ic : string, lags : int option, maxLag : int, trend : trend_spec} -> real Tensor.t -> var_fit` |
| val | [`fitVarma`](../sig/TIME_SERIES.md#val-fitvarma) | `{limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxIter : int, p : int, q : int} -> real Tensor.t -> varma_fit` |
| val | [`fitVecm`](../sig/TIME_SERIES.md#val-fitvecm) | `{detOrder : int, lags : int, rank : int} -> real Tensor.t -> vecm_fit` |
| val | [`forecastArima`](../sig/TIME_SERIES.md#val-forecastarima) | `{alpha : real, exogFuture : real Tensor.t option, horizon : int} -> arima_fit -> {ciHi : real Tensor.t, ciLo : real Tensor.t, mean : real Tensor.t, se : real Tensor.t}` |
| val | [`forecastDccGarch`](../sig/TIME_SERIES.md#val-forecastdccgarch) | `{horizon : int} -> dcc_garch_fit -> {correlations : real Tensor.t, covariances : real Tensor.t}` |
| val | [`forecastEts`](../sig/TIME_SERIES.md#val-forecastets) | `{alpha : real, horizon : int} -> ets_fit -> {ciHi : real Tensor.t, ciLo : real Tensor.t, mean : real Tensor.t, se : real Tensor.t}` |
| val | [`forecastGarch`](../sig/TIME_SERIES.md#val-forecastgarch) | `{horizon : int} -> garch_fit -> {mean : real Tensor.t, variance : real Tensor.t, volatility : real Tensor.t}` |
| val | [`forecastVar`](../sig/TIME_SERIES.md#val-forecastvar) | `{alpha : real, exogFuture : real Tensor.t option, horizon : int} -> var_fit -> {ciHi : real Tensor.t, ciLo : real Tensor.t, mean : real Tensor.t, se : real Tensor.t}` |
| val | [`forecastVarma`](../sig/TIME_SERIES.md#val-forecastvarma) | `{horizon : int} -> varma_fit -> {cov : real Tensor.t, mean : real Tensor.t}` |
| val | [`forecastVecm`](../sig/TIME_SERIES.md#val-forecastvecm) | `{alpha : real, horizon : int} -> vecm_fit -> {ciHi : real Tensor.t, ciLo : real Tensor.t, mean : real Tensor.t, se : real Tensor.t}` |
| val | [`garchCoefTable`](../sig/TIME_SERIES.md#val-garchcoeftable) | `garch_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`garchQmlCoefTable`](../sig/TIME_SERIES.md#val-garchqmlcoeftable) | `garch_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`garchResiduals`](../sig/TIME_SERIES.md#val-garchresiduals) | `garch_fit -> real Tensor.t` |
| val | [`garchStdResiduals`](../sig/TIME_SERIES.md#val-garchstdresiduals) | `garch_fit -> real Tensor.t` |
| val | [`garchSummary`](../sig/TIME_SERIES.md#val-garchsummary) | `garch_fit -> {aic : real, bic : real, converged : bool, dist : garch_dist, logLik : real, model : garch_model, n : int, p : int, persistence : real, q : int}` |
| val | [`garchVolatility`](../sig/TIME_SERIES.md#val-garchvolatility) | `garch_fit -> real Tensor.t` |
| val | [`grangerCausality`](../sig/TIME_SERIES.md#val-grangercausality) | `{maxLag : int} -> {x : real Tensor.t, y : real Tensor.t} -> {fStats : real Tensor.t, lags : Int64.int Tensor.t, lrPValues : real Tensor.t, lrStats : real Tensor.t, pValues : real Tensor.t}` |
| val | [`hpFilter`](../sig/TIME_SERIES.md#val-hpfilter) | `{lambda : real} -> real Tensor.t -> {cycle : real Tensor.t, trend : real Tensor.t}` |
| val | [`inhomogeneousEma`](../sig/TIME_SERIES.md#val-inhomogeneousema) | `{interp : inhomo_interp, order : int, tau : real} -> {times : RealVector.vector, values : RealVector.vector} -> {ema : RealVector.vector, emaStages : real Tensor.t, volatility : RealVector.vector}` |
| val | [`irf`](../sig/TIME_SERIES.md#val-irf) | `{alpha : real, bootstrapReps : int, cumulative : bool, horizon : int, orthogonalized : bool, seed : Word64.word} -> var_fit -> {ciHi : real Tensor.t, ciLo : real Tensor.t, irf : real Tensor.t}` |
| val | [`johansenTest`](../sig/TIME_SERIES.md#val-johansentest) | `{detOrder : int, lags : int} -> real Tensor.t -> {eigenvalues : real Tensor.t, eigenvectors : real Tensor.t, maxEigCrit90 : real Tensor.t, maxEigCrit95 : real Tensor.t, maxEigCrit99 : real Tensor.t, maxEigPValues : real Tensor.t, maxEigStats : real Tensor.t, rank95 : int, traceCrit90 : real Tensor.t, traceCrit95 : real Tensor.t, traceCrit99 : real Tensor.t, tracePValues : real Tensor.t, traceStats : real Tensor.t}` |
| val | [`kpssTest`](../sig/TIME_SERIES.md#val-kpsstest) | `{lags : int option, trend : trend_spec} -> real Tensor.t -> {crit1 : real, crit10 : real, crit5 : real, pValue : real, stat : real, usedLag : int}` |
| val | [`ljungBox`](../sig/TIME_SERIES.md#val-ljungbox) | `{fitDf : int, lags : int list} -> real Tensor.t -> {lags : Int64.int Tensor.t, pValues : real Tensor.t, stats : real Tensor.t}` |
| val | [`pacf`](../sig/TIME_SERIES.md#val-pacf) | `{alpha : real, maxLag : int, method : string} -> real Tensor.t -> {ciHi : real Tensor.t, ciLo : real Tensor.t, pacf : real Tensor.t, se : real Tensor.t}` |
| val | [`periodogram`](../sig/TIME_SERIES.md#val-periodogram) | `{detrend : bool, window : string option} -> real Tensor.t -> {freqs : real Tensor.t, power : real Tensor.t}` |
| val | [`phillipsPerron`](../sig/TIME_SERIES.md#val-phillipsperron) | `{lags : int option, trend : trend_spec} -> real Tensor.t -> {crit1 : real, crit10 : real, crit5 : real, pValue : real, stat : real, usedLag : int}` |
| val | [`prewhiten`](../sig/TIME_SERIES.md#val-prewhiten) | `{alpha : real, arOrder : int, maxLag : int} -> real Tensor.t * real Tensor.t -> {alphaX : real Tensor.t, arFilter : RealVector.vector, betaY : real Tensor.t, ccf : real Tensor.t, lags : Int64.int Tensor.t}` |
| val | [`stl`](../sig/TIME_SERIES.md#val-stl) | `{inner : int, lDegree : int, lWindow : int option, outer : int, period : int, robust : bool, sDegree : int, sWindow : int option, tDegree : int, tWindow : int option} -> real Tensor.t -> {observed : real Tensor.t, resid : real Tensor.t, seasonal : real Tensor.t, trend : real Tensor.t, weights : real Tensor.t}` |
| val | [`svarIrf`](../sig/TIME_SERIES.md#val-svarirf) | `{alpha : real, bootstrapReps : int, cumulative : bool, horizon : int, seed : Word64.word} -> svar_fit -> {ciHi : real Tensor.t, ciLo : real Tensor.t, irf : real Tensor.t}` |
| val | [`svarMats`](../sig/TIME_SERIES.md#val-svarmats) | `svar_fit -> {aMat : real Tensor.t, bMat : real Tensor.t, impact : real Tensor.t, logLik : real}` |
| val | [`varCoefs`](../sig/TIME_SERIES.md#val-varcoefs) | `var_fit -> {coefs : real Tensor.t, cov : real Tensor.t, intercept : real Tensor.t option}` |
| val | [`varResiduals`](../sig/TIME_SERIES.md#val-varresiduals) | `var_fit -> real Tensor.t` |
| val | [`varSummary`](../sig/TIME_SERIES.md#val-varsummary) | `var_fit -> {aic : real, bic : real, fpe : real, hqic : real, isStable : bool, k : int, lags : int, logLik : real, nObs : int}` |
| val | [`vecmSummary`](../sig/TIME_SERIES.md#val-vecmsummary) | `vecm_fit -> {aic : real, alpha : real Tensor.t, beta : real Tensor.t, bic : real, cov : real Tensor.t, gamma : real Tensor.t, k : int, lags : int, logLik : real, nObs : int, rank : int}` |
| val | [`welchPsd`](../sig/TIME_SERIES.md#val-welchpsd) | `{nOverlap : int option, nPerSeg : int, window : string} -> real Tensor.t -> {freqs : real Tensor.t, power : real Tensor.t}` |
| val | [`zivotAndrews`](../sig/TIME_SERIES.md#val-zivotandrews) | `{maxLag : int option, trend : trend_spec, trim : real} -> real Tensor.t -> {breakIdx : int, crit1 : real, crit10 : real, crit5 : real, pValue : real, stat : real, usedLag : int}` |

---

<sub>Generated by runedoc from lib/stats/time\_series.sml; do not edit.</sub>
