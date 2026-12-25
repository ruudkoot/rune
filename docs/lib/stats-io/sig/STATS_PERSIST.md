# signature STATS_PERSIST

[Statistical model persistence and Bayesian interchange](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **STATS_PERSIST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 56 of 56 entries documented |
| Tests | not listed |
| Source | [lib/stats/io/stats\_persist\_sig.sml](../../../../lib/stats/io/stats_persist_sig.sml) |

## Synopsis

```sml
signature STATS_PERSIST
structure StatsPersist :> STATS_PERSIST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsPersist`](../str/StatsPersist.md) | Bomb-bounded versioned `.rstat` persistence combining RFC 8785 canonical JSON metadata with `.safetensors` tensor payloads across `lib/stats` models and `Mcmc.inference_data`. | [lib/stats/io/stats\_persist.sml](../../../../lib/stats/io/stats_persist.sml) |

Bomb-bounded versioned `.rstat` persistence combining RFC 8785 canonical JSON
metadata with `.safetensors` tensor payloads across `lib/stats` models and
[`Mcmc.inference_data`](../../stats/sig/MCMC.md#type-inference_data).

External equivalents: Python `skops`, `safetensors`, `arviz` persistence.

## Contents

[Container Inspection &amp; Generic Serialization](#container-inspection--generic-serialization) &middot;
[Snapshot Extractors &amp; Per-Model Conveniences](#snapshot-extractors--per-model-conveniences)

## Interface

<pre>
signature STATS_PERSIST =
sig
  type <a href="#type-ols_snapshot">ols_snapshot</a> = {
    <a href="#fld-ols_snapshot.coeftable">coefTable</a> : Regression.coef_row vector,
    <a href="#fld-ols_snapshot.params">params</a> : Tensor.f64,
    <a href="#fld-ols_snapshot.covparams">covParams</a> : Tensor.f64,
    <a href="#fld-ols_snapshot.fittedvalues">fittedValues</a> : Tensor.f64,
    <a href="#fld-ols_snapshot.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-ols_snapshot.summary">summary</a> : {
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
  }
  type <a href="#type-glm_snapshot">glm_snapshot</a> = {
    <a href="#fld-glm_snapshot.coeftable">coefTable</a> : Regression.coef_row vector,
    <a href="#fld-glm_snapshot.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-glm_snapshot.summary">summary</a> : {
      n : int,
      dfNull : int,
      dfResid : int,
      deviance : real,
      nullDeviance : real,
      pearsonChi2 : real,
      dispersion : real,
      theta : real option,
      logLik : real,
      aic : real,
      aicc : real,
      bic : real,
      pseudoR2McFadden : real,
      pseudoR2Nagelkerke : real,
      iterations : int,
      converged : bool
    }
  }
  type <a href="#type-gam_snapshot">gam_snapshot</a> = {
    <a href="#fld-gam_snapshot.coeftable">coefTable</a> : Regression.coef_row vector,
    <a href="#fld-gam_snapshot.smoothtable">smoothTable</a> : Gam.smooth_row vector,
    <a href="#fld-gam_snapshot.effectivedf">effectiveDf</a> : real,
    <a href="#fld-gam_snapshot.summary">summary</a> : {
      n : int,
      edf : real,
      dfResid : real,
      deviance : real,
      nullDeviance : real,
      devianceExplained : real,
      scale : real,
      gcv : real,
      ubre : real,
      reml : real,
      logLik : real,
      aic : real,
      bic : real,
      iterations : int,
      converged : bool
    }
  }
  type <a href="#type-lmer_snapshot">lmer_snapshot</a> = {
    <a href="#fld-lmer_snapshot.fixedeffects">fixedEffects</a> : MixedEffects.fixed_effect_row vector,
    <a href="#fld-lmer_snapshot.randomeffects">randomEffects</a> : MixedEffects.random_effect_block vector,
    <a href="#fld-lmer_snapshot.variancecomponents">varianceComponents</a> : MixedEffects.var_comp_row vector,
    <a href="#fld-lmer_snapshot.icc">icc</a> : {adjusted : real, unadjusted : real},
    <a href="#fld-lmer_snapshot.params">params</a> : Tensor.f64,
    <a href="#fld-lmer_snapshot.covparams">covParams</a> : Tensor.f64,
    <a href="#fld-lmer_snapshot.fitted">fitted</a> : Tensor.f64,
    <a href="#fld-lmer_snapshot.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-lmer_snapshot.summary">summary</a> : {
      n : int,
      p : int,
      q : int,
      nGroups : int vector,
      reml : bool,
      sigma : real,
      logLik : real,
      deviance : real,
      aic : real,
      bic : real,
      remlGradientNorm : real,
      iterations : int,
      converged : bool
    }
  }
  type <a href="#type-glmer_snapshot">glmer_snapshot</a> = {
    <a href="#fld-glmer_snapshot.fixedeffects">fixedEffects</a> : MixedEffects.fixed_effect_row vector,
    <a href="#fld-glmer_snapshot.randomeffects">randomEffects</a> : MixedEffects.random_effect_block vector,
    <a href="#fld-glmer_snapshot.variancecomponents">varianceComponents</a> : MixedEffects.var_comp_row vector,
    <a href="#fld-glmer_snapshot.summary">summary</a> : {
      n : int,
      p : int,
      q : int,
      nGroups : int vector,
      nAgq : int,
      dispersion : real,
      logLik : real,
      deviance : real,
      aic : real,
      bic : real,
      iterations : int,
      converged : bool
    }
  }
  type <a href="#type-cox_snapshot">cox_snapshot</a> = {
    <a href="#fld-cox_snapshot.coeftable">coefTable</a> : Regression.coef_row vector,
    <a href="#fld-cox_snapshot.params">params</a> : Tensor.f64,
    <a href="#fld-cox_snapshot.covparams">covParams</a> : Tensor.f64,
    <a href="#fld-cox_snapshot.linearpredictors">linearPredictors</a> : Tensor.f64,
    <a href="#fld-cox_snapshot.summary">summary</a> : {
      n : int,
      nEvents : int,
      rank : int,
      logLik : real,
      nullLogLik : real,
      lrtStat : real,
      lrtPValue : real,
      scoreStat : real,
      scorePValue : real,
      waldStat : real,
      waldPValue : real,
      concordance : real,
      concordanceSe : real,
      scoreNorm : real,
      iterations : int,
      converged : bool
    }
  }
  type <a href="#type-aft_snapshot">aft_snapshot</a> = {
    <a href="#fld-aft_snapshot.coeftable">coefTable</a> : Regression.coef_row vector,
    <a href="#fld-aft_snapshot.params">params</a> : Tensor.f64,
    <a href="#fld-aft_snapshot.scale">scale</a> : real,
    <a href="#fld-aft_snapshot.shape">shape</a> : real option,
    <a href="#fld-aft_snapshot.covparams">covParams</a> : Tensor.f64,
    <a href="#fld-aft_snapshot.summary">summary</a> : {
      dist : Survival.aft_dist,
      n : int,
      nEvents : int,
      scale : real,
      scaleSe : real,
      shape : real option,
      logLik : real,
      nullLogLik : real,
      lrtStat : real,
      lrtPValue : real,
      aic : real,
      bic : real,
      scoreNorm : real,
      iterations : int,
      converged : bool
    }
  }
  type <a href="#type-arima_snapshot">arima_snapshot</a> = {
    <a href="#fld-arima_snapshot.coeftable">coefTable</a> : Regression.coef_row vector,
    <a href="#fld-arima_snapshot.params">params</a> : {
      ar : Tensor.f64,
      ma : Tensor.f64,
      sar : Tensor.f64,
      sma : Tensor.f64,
      trend : real option,
      exog : Tensor.f64 option
    },
    <a href="#fld-arima_snapshot.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-arima_snapshot.fitted">fitted</a> : Tensor.f64,
    <a href="#fld-arima_snapshot.summary">summary</a> : {
      order : TimeSeries.arima_order,
      seasonal : TimeSeries.seasonal_order,
      n : int,
      nEff : int,
      sigma2 : real,
      logLik : real,
      aic : real,
      aicc : real,
      bic : real,
      converged : bool
    }
  }
  type <a href="#type-var_snapshot">var_snapshot</a> = {
    <a href="#fld-var_snapshot.coefs">coefs</a> : {
      coefs : Tensor.f64,
      intercept : Tensor.f64 option,
      cov : Tensor.f64
    },
    <a href="#fld-var_snapshot.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-var_snapshot.summary">summary</a> : {
      lags : int,
      k : int,
      nObs : int,
      logLik : real,
      aic : real,
      bic : real,
      hqic : real,
      fpe : real,
      isStable : bool
    }
  }
  type <a href="#type-garch_snapshot">garch_snapshot</a> = {
    <a href="#fld-garch_snapshot.coeftable">coefTable</a> : Regression.coef_row vector,
    <a href="#fld-garch_snapshot.qmlcoeftable">qmlCoefTable</a> : Regression.coef_row vector,
    <a href="#fld-garch_snapshot.volatility">volatility</a> : Tensor.f64,
    <a href="#fld-garch_snapshot.residuals">residuals</a> : Tensor.f64,
    <a href="#fld-garch_snapshot.stdresiduals">stdResiduals</a> : Tensor.f64,
    <a href="#fld-garch_snapshot.summary">summary</a> : {
      model : TimeSeries.garch_model,
      dist : TimeSeries.garch_dist,
      p : int,
      q : int,
      n : int,
      logLik : real,
      aic : real,
      bic : real,
      persistence : real,
      converged : bool
    }
  }
  datatype <a href="#type-model">model</a> =
      <a href="#con-ols">Ols</a> of ols_snapshot
    | <a href="#con-glm">Glm</a> of glm_snapshot
    | <a href="#con-gam">Gam</a> of gam_snapshot
    | <a href="#con-lmer">Lmer</a> of lmer_snapshot
    | <a href="#con-glmer">Glmer</a> of glmer_snapshot
    | <a href="#con-cox">Cox</a> of cox_snapshot
    | <a href="#con-aft">Aft</a> of aft_snapshot
    | <a href="#con-arima">Arima</a> of arima_snapshot
    | <a href="#con-var">Var</a> of var_snapshot
    | <a href="#con-garch">Garch</a> of garch_snapshot
    | <a href="#con-inferencedata">InferenceData</a> of Mcmc.inference_data
  type <a href="#type-rstat_header">rstat_header</a> = {
    <a href="#fld-rstat_header.version">version</a> : int,
    <a href="#fld-rstat_header.modeltype">modelType</a> : string,
    <a href="#fld-rstat_header.metadata">metadata</a> : (string * string) list,
    <a href="#fld-rstat_header.tensors">tensors</a> : TensorSafetensors.entry_info list
  }
  val <a href="#val-formatversion">formatVersion</a> : int
  val <a href="#val-modeltypename">modelTypeName</a> : model -&gt; string
  val <a href="#val-inspectheader">inspectHeader</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; rstat_header
  val <a href="#val-inspectsource">inspectSource</a> : StatsLimits.t -&gt; ByteSource.source -&gt; rstat_header
  val <a href="#val-inspectfile">inspectFile</a> : StatsLimits.t -&gt; string -&gt; rstat_header
  val <a href="#val-encode">encode</a> : model -&gt; Word8Vector.vector
  val <a href="#val-decode">decode</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; model
  val <a href="#val-readsource">readSource</a> : StatsLimits.t -&gt; ByteSource.source -&gt; model
  val <a href="#val-readfile">readFile</a> : StatsLimits.t -&gt; string -&gt; model
  val <a href="#val-writefile">writeFile</a> : string * model -&gt; unit
  val <a href="#val-snapshotols">snapshotOls</a> : Regression.ols_fit -&gt; ols_snapshot
  val <a href="#val-snapshotglm">snapshotGlm</a> : Glm.glm_fit -&gt; glm_snapshot
  val <a href="#val-snapshotgam">snapshotGam</a> : Gam.gam_fit -&gt; gam_snapshot
  val <a href="#val-snapshotlmer">snapshotLmer</a> : MixedEffects.lmer_fit -&gt; lmer_snapshot
  val <a href="#val-snapshotglmer">snapshotGlmer</a> : MixedEffects.glmer_fit -&gt; glmer_snapshot
  val <a href="#val-snapshotcox">snapshotCox</a> : Survival.cox_fit -&gt; cox_snapshot
  val <a href="#val-snapshotaft">snapshotAft</a> : Survival.aft_fit -&gt; aft_snapshot
  val <a href="#val-snapshotarima">snapshotArima</a> : TimeSeries.arima_fit -&gt; arima_snapshot
  val <a href="#val-snapshotvar">snapshotVar</a> : TimeSeries.var_fit -&gt; var_snapshot
  val <a href="#val-snapshotgarch">snapshotGarch</a> : TimeSeries.garch_fit -&gt; garch_snapshot
  val <a href="#val-encodeols">encodeOls</a> : Regression.ols_fit -&gt; Word8Vector.vector
  val <a href="#val-decodeols">decodeOls</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; ols_snapshot
  val <a href="#val-encodeglm">encodeGlm</a> : Glm.glm_fit -&gt; Word8Vector.vector
  val <a href="#val-decodeglm">decodeGlm</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; glm_snapshot
  val <a href="#val-encodegam">encodeGam</a> : Gam.gam_fit -&gt; Word8Vector.vector
  val <a href="#val-decodegam">decodeGam</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; gam_snapshot
  val <a href="#val-encodelmer">encodeLmer</a> : MixedEffects.lmer_fit -&gt; Word8Vector.vector
  val <a href="#val-decodelmer">decodeLmer</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; lmer_snapshot
  val <a href="#val-encodeglmer">encodeGlmer</a> : MixedEffects.glmer_fit -&gt; Word8Vector.vector
  val <a href="#val-decodeglmer">decodeGlmer</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; glmer_snapshot
  val <a href="#val-encodecox">encodeCox</a> : Survival.cox_fit -&gt; Word8Vector.vector
  val <a href="#val-decodecox">decodeCox</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; cox_snapshot
  val <a href="#val-encodeaft">encodeAft</a> : Survival.aft_fit -&gt; Word8Vector.vector
  val <a href="#val-decodeaft">decodeAft</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; aft_snapshot
  val <a href="#val-encodearima">encodeArima</a> : TimeSeries.arima_fit -&gt; Word8Vector.vector
  val <a href="#val-decodearima">decodeArima</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; arima_snapshot
  val <a href="#val-encodevar">encodeVar</a> : TimeSeries.var_fit -&gt; Word8Vector.vector
  val <a href="#val-decodevar">decodeVar</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; var_snapshot
  val <a href="#val-encodegarch">encodeGarch</a> : TimeSeries.garch_fit -&gt; Word8Vector.vector
  val <a href="#val-decodegarch">decodeGarch</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; garch_snapshot
  val <a href="#val-encodeinferencedata">encodeInferenceData</a> : Mcmc.inference_data -&gt; Word8Vector.vector
  val <a href="#val-decodeinferencedata">decodeInferenceData</a> : StatsLimits.t -&gt; Word8Vector.vector -&gt; Mcmc.inference_data
  val <a href="#val-readinferencedatafile">readInferenceDataFile</a> : StatsLimits.t -&gt; string -&gt; Mcmc.inference_data
  val <a href="#val-writeinferencedatafile">writeInferenceDataFile</a> : string * Mcmc.inference_data -&gt; unit
end
</pre>

### <a name="type-ols_snapshot"></a>`ols_snapshot`

```sml
type ols_snapshot = {
  coefTable : Regression.coef_row vector,
  params : Tensor.f64,
  covParams : Tensor.f64,
  fittedValues : Tensor.f64,
  residuals : Tensor.f64,
  summary : {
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
}
```

Snapshot of a fitted OLS, WLS, or GLS linear regression model ([`Regression.ols_fit`](../../stats/sig/REGRESSION.md#type-ols_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ols_snapshot.coeftable"></a>`coefTable` | `Regression.coef_row vector` |  |
| <a name="fld-ols_snapshot.params"></a>`params` | `Tensor.f64` |  |
| <a name="fld-ols_snapshot.covparams"></a>`covParams` | `Tensor.f64` |  |
| <a name="fld-ols_snapshot.fittedvalues"></a>`fittedValues` | `Tensor.f64` |  |
| <a name="fld-ols_snapshot.residuals"></a>`residuals` | `Tensor.f64` |  |
| <a name="fld-ols_snapshot.summary"></a>`summary` | `{ n : int, rank : int, dfModel : int, dfResid : int, rSquared : real, adjRSquared : real, fStat : real, fPValue : real, logLik : real, aic : real, aicc : real, bic : real, sigma : real }` |  |

### <a name="type-glm_snapshot"></a>`glm_snapshot`

```sml
type glm_snapshot = {
  coefTable : Regression.coef_row vector,
  residuals : Tensor.f64,
  summary : {
    n : int,
    dfNull : int,
    dfResid : int,
    deviance : real,
    nullDeviance : real,
    pearsonChi2 : real,
    dispersion : real,
    theta : real option,
    logLik : real,
    aic : real,
    aicc : real,
    bic : real,
    pseudoR2McFadden : real,
    pseudoR2Nagelkerke : real,
    iterations : int,
    converged : bool
  }
}
```

Snapshot of a fitted generalized linear model ([`Glm.glm_fit`](../../stats/sig/GLM.md#type-glm_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-glm_snapshot.coeftable"></a>`coefTable` | `Regression.coef_row vector` |  |
| <a name="fld-glm_snapshot.residuals"></a>`residuals` | `Tensor.f64` |  |
| <a name="fld-glm_snapshot.summary"></a>`summary` | `{ n : int, dfNull : int, dfResid : int, deviance : real, nullDeviance : real, pearsonChi2 : real, dispersion : real, theta : real option, logLik : real, aic : real, aicc : real, bic : real, pseudoR2McFadden : real, pseudoR2Nagelkerke : real, iterations : int, converged : bool }` |  |

### <a name="type-gam_snapshot"></a>`gam_snapshot`

```sml
type gam_snapshot = {
  coefTable : Regression.coef_row vector,
  smoothTable : Gam.smooth_row vector,
  effectiveDf : real,
  summary : {
    n : int,
    edf : real,
    dfResid : real,
    deviance : real,
    nullDeviance : real,
    devianceExplained : real,
    scale : real,
    gcv : real,
    ubre : real,
    reml : real,
    logLik : real,
    aic : real,
    bic : real,
    iterations : int,
    converged : bool
  }
}
```

Snapshot of a fitted penalized spline generalized additive model ([`Gam.gam_fit`](../../stats/sig/GAM.md#type-gam_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gam_snapshot.coeftable"></a>`coefTable` | `Regression.coef_row vector` |  |
| <a name="fld-gam_snapshot.smoothtable"></a>`smoothTable` | `Gam.smooth_row vector` |  |
| <a name="fld-gam_snapshot.effectivedf"></a>`effectiveDf` | `real` |  |
| <a name="fld-gam_snapshot.summary"></a>`summary` | `{ n : int, edf : real, dfResid : real, deviance : real, nullDeviance : real, devianceExplained : real, scale : real, gcv : real, ubre : real, reml : real, logLik : real, aic : real, bic : real, iterations : int, converged : bool }` |  |

### <a name="type-lmer_snapshot"></a>`lmer_snapshot`

```sml
type lmer_snapshot = {
  fixedEffects : MixedEffects.fixed_effect_row vector,
  randomEffects : MixedEffects.random_effect_block vector,
  varianceComponents : MixedEffects.var_comp_row vector,
  icc : {adjusted : real, unadjusted : real},
  params : Tensor.f64,
  covParams : Tensor.f64,
  fitted : Tensor.f64,
  residuals : Tensor.f64,
  summary : {
    n : int,
    p : int,
    q : int,
    nGroups : int vector,
    reml : bool,
    sigma : real,
    logLik : real,
    deviance : real,
    aic : real,
    bic : real,
    remlGradientNorm : real,
    iterations : int,
    converged : bool
  }
}
```

Snapshot of a fitted linear mixed-effects model ([`MixedEffects.lmer_fit`](../../stats/sig/MIXED_EFFECTS.md#type-lmer_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lmer_snapshot.fixedeffects"></a>`fixedEffects` | `MixedEffects.fixed_effect_row vector` |  |
| <a name="fld-lmer_snapshot.randomeffects"></a>`randomEffects` | `MixedEffects.random_effect_block vector` |  |
| <a name="fld-lmer_snapshot.variancecomponents"></a>`varianceComponents` | `MixedEffects.var_comp_row vector` |  |
| <a name="fld-lmer_snapshot.icc"></a>`icc` | `{adjusted : real, unadjusted : real}` |  |
| <a name="fld-lmer_snapshot.params"></a>`params` | `Tensor.f64` |  |
| <a name="fld-lmer_snapshot.covparams"></a>`covParams` | `Tensor.f64` |  |
| <a name="fld-lmer_snapshot.fitted"></a>`fitted` | `Tensor.f64` |  |
| <a name="fld-lmer_snapshot.residuals"></a>`residuals` | `Tensor.f64` |  |
| <a name="fld-lmer_snapshot.summary"></a>`summary` | `{ n : int, p : int, q : int, nGroups : int vector, reml : bool, sigma : real, logLik : real, deviance : real, aic : real, bic : real, remlGradientNorm : real, iterations : int, converged : bool }` |  |

### <a name="type-glmer_snapshot"></a>`glmer_snapshot`

```sml
type glmer_snapshot = {
  fixedEffects : MixedEffects.fixed_effect_row vector,
  randomEffects : MixedEffects.random_effect_block vector,
  varianceComponents : MixedEffects.var_comp_row vector,
  summary : {
    n : int,
    p : int,
    q : int,
    nGroups : int vector,
    nAgq : int,
    dispersion : real,
    logLik : real,
    deviance : real,
    aic : real,
    bic : real,
    iterations : int,
    converged : bool
  }
}
```

Snapshot of a fitted generalized linear mixed-effects model ([`MixedEffects.glmer_fit`](../../stats/sig/MIXED_EFFECTS.md#type-glmer_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-glmer_snapshot.fixedeffects"></a>`fixedEffects` | `MixedEffects.fixed_effect_row vector` |  |
| <a name="fld-glmer_snapshot.randomeffects"></a>`randomEffects` | `MixedEffects.random_effect_block vector` |  |
| <a name="fld-glmer_snapshot.variancecomponents"></a>`varianceComponents` | `MixedEffects.var_comp_row vector` |  |
| <a name="fld-glmer_snapshot.summary"></a>`summary` | `{ n : int, p : int, q : int, nGroups : int vector, nAgq : int, dispersion : real, logLik : real, deviance : real, aic : real, bic : real, iterations : int, converged : bool }` |  |

### <a name="type-cox_snapshot"></a>`cox_snapshot`

```sml
type cox_snapshot = {
  coefTable : Regression.coef_row vector,
  params : Tensor.f64,
  covParams : Tensor.f64,
  linearPredictors : Tensor.f64,
  summary : {
    n : int,
    nEvents : int,
    rank : int,
    logLik : real,
    nullLogLik : real,
    lrtStat : real,
    lrtPValue : real,
    scoreStat : real,
    scorePValue : real,
    waldStat : real,
    waldPValue : real,
    concordance : real,
    concordanceSe : real,
    scoreNorm : real,
    iterations : int,
    converged : bool
  }
}
```

Snapshot of a fitted Cox proportional hazards model ([`Survival.cox_fit`](../../stats/sig/SURVIVAL.md#type-cox_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cox_snapshot.coeftable"></a>`coefTable` | `Regression.coef_row vector` |  |
| <a name="fld-cox_snapshot.params"></a>`params` | `Tensor.f64` |  |
| <a name="fld-cox_snapshot.covparams"></a>`covParams` | `Tensor.f64` |  |
| <a name="fld-cox_snapshot.linearpredictors"></a>`linearPredictors` | `Tensor.f64` |  |
| <a name="fld-cox_snapshot.summary"></a>`summary` | `{ n : int, nEvents : int, rank : int, logLik : real, nullLogLik : real, lrtStat : real, lrtPValue : real, scoreStat : real, scorePValue : real, waldStat : real, waldPValue : real, concordance : real, concordanceSe : real, scoreNorm : real, iterations : int, converged : bool }` |  |

### <a name="type-aft_snapshot"></a>`aft_snapshot`

```sml
type aft_snapshot = {
  coefTable : Regression.coef_row vector,
  params : Tensor.f64,
  scale : real,
  shape : real option,
  covParams : Tensor.f64,
  summary : {
    dist : Survival.aft_dist,
    n : int,
    nEvents : int,
    scale : real,
    scaleSe : real,
    shape : real option,
    logLik : real,
    nullLogLik : real,
    lrtStat : real,
    lrtPValue : real,
    aic : real,
    bic : real,
    scoreNorm : real,
    iterations : int,
    converged : bool
  }
}
```

Snapshot of a fitted parametric AFT survival model ([`Survival.aft_fit`](../../stats/sig/SURVIVAL.md#type-aft_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aft_snapshot.coeftable"></a>`coefTable` | `Regression.coef_row vector` |  |
| <a name="fld-aft_snapshot.params"></a>`params` | `Tensor.f64` |  |
| <a name="fld-aft_snapshot.scale"></a>`scale` | `real` |  |
| <a name="fld-aft_snapshot.shape"></a>`shape` | `real option` |  |
| <a name="fld-aft_snapshot.covparams"></a>`covParams` | `Tensor.f64` |  |
| <a name="fld-aft_snapshot.summary"></a>`summary` | `{ dist : Survival.aft_dist, n : int, nEvents : int, scale : real, scaleSe : real, shape : real option, logLik : real, nullLogLik : real, lrtStat : real, lrtPValue : real, aic : real, bic : real, scoreNorm : real, iterations : int, converged : bool }` |  |

### <a name="type-arima_snapshot"></a>`arima_snapshot`

```sml
type arima_snapshot = {
  coefTable : Regression.coef_row vector,
  params : {
    ar : Tensor.f64,
    ma : Tensor.f64,
    sar : Tensor.f64,
    sma : Tensor.f64,
    trend : real option,
    exog : Tensor.f64 option
  },
  residuals : Tensor.f64,
  fitted : Tensor.f64,
  summary : {
    order : TimeSeries.arima_order,
    seasonal : TimeSeries.seasonal_order,
    n : int,
    nEff : int,
    sigma2 : real,
    logLik : real,
    aic : real,
    aicc : real,
    bic : real,
    converged : bool
  }
}
```

Snapshot of a fitted ARIMA or SARIMAX model ([`TimeSeries.arima_fit`](../../stats/sig/TIME_SERIES.md#type-arima_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arima_snapshot.coeftable"></a>`coefTable` | `Regression.coef_row vector` |  |
| <a name="fld-arima_snapshot.params"></a>`params` | `{ ar : Tensor.f64, ma : Tensor.f64, sar : Tensor.f64, sma : Tensor.f64, trend : real option, exog : Tensor.f64 option }` |  |
| <a name="fld-arima_snapshot.residuals"></a>`residuals` | `Tensor.f64` |  |
| <a name="fld-arima_snapshot.fitted"></a>`fitted` | `Tensor.f64` |  |
| <a name="fld-arima_snapshot.summary"></a>`summary` | `{ order : TimeSeries.arima_order, seasonal : TimeSeries.seasonal_order, n : int, nEff : int, sigma2 : real, logLik : real, aic : real, aicc : real, bic : real, converged : bool }` |  |

### <a name="type-var_snapshot"></a>`var_snapshot`

```sml
type var_snapshot = {
  coefs : {
    coefs : Tensor.f64,
    intercept : Tensor.f64 option,
    cov : Tensor.f64
  },
  residuals : Tensor.f64,
  summary : {
    lags : int,
    k : int,
    nObs : int,
    logLik : real,
    aic : real,
    bic : real,
    hqic : real,
    fpe : real,
    isStable : bool
  }
}
```

Snapshot of a fitted VAR or VARX model ([`TimeSeries.var_fit`](../../stats/sig/TIME_SERIES.md#type-var_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-var_snapshot.coefs"></a>`coefs` | `{ coefs : Tensor.f64, intercept : Tensor.f64 option, cov : Tensor.f64 }` |  |
| <a name="fld-var_snapshot.residuals"></a>`residuals` | `Tensor.f64` |  |
| <a name="fld-var_snapshot.summary"></a>`summary` | `{ lags : int, k : int, nObs : int, logLik : real, aic : real, bic : real, hqic : real, fpe : real, isStable : bool }` |  |

### <a name="type-garch_snapshot"></a>`garch_snapshot`

```sml
type garch_snapshot = {
  coefTable : Regression.coef_row vector,
  qmlCoefTable : Regression.coef_row vector,
  volatility : Tensor.f64,
  residuals : Tensor.f64,
  stdResiduals : Tensor.f64,
  summary : {
    model : TimeSeries.garch_model,
    dist : TimeSeries.garch_dist,
    p : int,
    q : int,
    n : int,
    logLik : real,
    aic : real,
    bic : real,
    persistence : real,
    converged : bool
  }
}
```

Snapshot of a fitted univariate GARCH-family model ([`TimeSeries.garch_fit`](../../stats/sig/TIME_SERIES.md#type-garch_fit)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-garch_snapshot.coeftable"></a>`coefTable` | `Regression.coef_row vector` |  |
| <a name="fld-garch_snapshot.qmlcoeftable"></a>`qmlCoefTable` | `Regression.coef_row vector` |  |
| <a name="fld-garch_snapshot.volatility"></a>`volatility` | `Tensor.f64` |  |
| <a name="fld-garch_snapshot.residuals"></a>`residuals` | `Tensor.f64` |  |
| <a name="fld-garch_snapshot.stdresiduals"></a>`stdResiduals` | `Tensor.f64` |  |
| <a name="fld-garch_snapshot.summary"></a>`summary` | `{ model : TimeSeries.garch_model, dist : TimeSeries.garch_dist, p : int, q : int, n : int, logLik : real, aic : real, bic : real, persistence : real, converged : bool }` |  |

### <a name="type-model"></a>`model`

```sml
datatype model =
    Ols of ols_snapshot
  | Glm of glm_snapshot
  | Gam of gam_snapshot
  | Lmer of lmer_snapshot
  | Glmer of glmer_snapshot
  | Cox of cox_snapshot
  | Aft of aft_snapshot
  | Arima of arima_snapshot
  | Var of var_snapshot
  | Garch of garch_snapshot
  | InferenceData of Mcmc.inference_data
```

Persistable statistical model snapshots and Bayesian [`Mcmc.inference_data`](../../stats/sig/MCMC.md#type-inference_data) values.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ols"></a>`Ols` | `ols_snapshot` | OLS, WLS, or GLS linear regression snapshot. |
| <a name="con-glm"></a>`Glm` | `glm_snapshot` | Generalized linear model snapshot. |
| <a name="con-gam"></a>`Gam` | `gam_snapshot` | Penalized spline GAM snapshot. |
| <a name="con-lmer"></a>`Lmer` | `lmer_snapshot` | Linear mixed-effects model snapshot. |
| <a name="con-glmer"></a>`Glmer` | `glmer_snapshot` | Generalized linear mixed-effects model snapshot. |
| <a name="con-cox"></a>`Cox` | `cox_snapshot` | Cox proportional hazards model snapshot. |
| <a name="con-aft"></a>`Aft` | `aft_snapshot` | Parametric accelerated failure time model snapshot. |
| <a name="con-arima"></a>`Arima` | `arima_snapshot` | ARIMA / SARIMAX model snapshot. |
| <a name="con-var"></a>`Var` | `var_snapshot` | Vector autoregression model snapshot. |
| <a name="con-garch"></a>`Garch` | `garch_snapshot` | GARCH volatility model snapshot. |
| <a name="con-inferencedata"></a>`InferenceData` | `Mcmc.inference_data` | Full Bayesian MCMC `inference_data`. |

### <a name="type-rstat_header"></a>`rstat_header`

```sml
type rstat_header = {
  version : int,
  modelType : string,
  metadata : (string * string) list,
  tensors : TensorSafetensors.entry_info list
}
```

Parsed `.rstat` container header metadata and tensor directory without payload decoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rstat_header.version"></a>`version` | `int` |  |
| <a name="fld-rstat_header.modeltype"></a>`modelType` | `string` |  |
| <a name="fld-rstat_header.metadata"></a>`metadata` | `(string * string) list` |  |
| <a name="fld-rstat_header.tensors"></a>`tensors` | `TensorSafetensors.entry_info list` |  |

### <a name="val-formatversion"></a>`formatVersion`

```sml
val formatVersion : int
```

Current `.rstat` binary container format version (`1`).

### <a name="val-modeltypename"></a>`modelTypeName`

```sml
val modelTypeName : model -> string
```

`modelTypeName m` returns the canonical string identifier for `m`.

**Example** `let val idata = {nChains = 1, nDraws = 1, posterior = [("mu", Tensor.ones TensorDtype.f64 [1, 1])], logLikelihood = NONE, posteriorPredictive = [], sampleStats = NONE} in modelTypeName (InferenceData idata) = "InferenceData" end`

## Container Inspection &amp; Generic Serialization

### <a name="val-inspectheader"></a>`inspectHeader`

```sml
val inspectHeader : StatsLimits.t -> Word8Vector.vector -> rstat_header
```

`inspectHeader lim bytes` parses and validates the `.rstat` header and tensor directory without decoding payloads.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid container header, malformed JSON, or exceeded limits.

### <a name="val-inspectsource"></a>`inspectSource`

```sml
val inspectSource : StatsLimits.t -> ByteSource.source -> rstat_header
```

`inspectSource lim src` reads and validates only the `.rstat` header and `.safetensors` directory from `src`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on read error.

### <a name="val-inspectfile"></a>`inspectFile`

```sml
val inspectFile : StatsLimits.t -> string -> rstat_header
```

`inspectFile lim path` inspects the `.rstat` header at `path` in bounded memory.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be opened.

### <a name="val-encode"></a>`encode`

```sml
val encode : model -> Word8Vector.vector
```

`encode m` serializes `m` as a versioned `.rstat` byte vector combining canonical JSON and `.safetensors` weights.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `m` contains non-finite values or cannot be serialized.

**Example** `let val idata = {nChains = 1, nDraws = 2, posterior = [("mu", Tensor.fromList TensorDtype.f64 ([1, 2], [1.0, 2.0]))], logLikelihood = NONE, posteriorPredictive = [], sampleStats = NONE} val bytes = encode (InferenceData idata) val hdr = inspectHeader StatsLimits.default bytes in #version hdr = 1 andalso #modelType hdr = "InferenceData" end`

### <a name="val-decode"></a>`decode`

```sml
val decode : StatsLimits.t -> Word8Vector.vector -> model
```

`decode lim bytes` validates limits and reconstructs a [`model`](#type-model) from `.rstat` `bytes`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, exceeded limits, non-finite weights, or shape mismatch.

### <a name="val-readsource"></a>`readSource`

```sml
val readSource : StatsLimits.t -> ByteSource.source -> model
```

`readSource lim src` validates limits and reconstructs a [`model`](#type-model) from random-access `src`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid or oversized payload, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on truncated input.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : StatsLimits.t -> string -> model
```

`readFile lim path` reads and reconstructs a [`model`](#type-model) from `.rstat` file `path` under `lim`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid or oversized payload, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be opened.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * model -> unit
```

`writeFile (path, m)` atomically encodes and writes `m` as `.rstat` to `path`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on serialization failure, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be written.

## Snapshot Extractors &amp; Per-Model Conveniences

### <a name="val-snapshotols"></a>`snapshotOls`

```sml
val snapshotOls : Regression.ols_fit -> ols_snapshot
```

`snapshotOls fit` extracts a serializable [`ols_snapshot`](#type-ols_snapshot) from `fit`.

### <a name="val-snapshotglm"></a>`snapshotGlm`

```sml
val snapshotGlm : Glm.glm_fit -> glm_snapshot
```

`snapshotGlm fit` extracts a serializable [`glm_snapshot`](#type-glm_snapshot) from `fit`.

### <a name="val-snapshotgam"></a>`snapshotGam`

```sml
val snapshotGam : Gam.gam_fit -> gam_snapshot
```

`snapshotGam fit` extracts a serializable [`gam_snapshot`](#type-gam_snapshot) from `fit`.

### <a name="val-snapshotlmer"></a>`snapshotLmer`

```sml
val snapshotLmer : MixedEffects.lmer_fit -> lmer_snapshot
```

`snapshotLmer fit` extracts a serializable [`lmer_snapshot`](#type-lmer_snapshot) from `fit`.

### <a name="val-snapshotglmer"></a>`snapshotGlmer`

```sml
val snapshotGlmer : MixedEffects.glmer_fit -> glmer_snapshot
```

`snapshotGlmer fit` extracts a serializable [`glmer_snapshot`](#type-glmer_snapshot) from `fit`.

### <a name="val-snapshotcox"></a>`snapshotCox`

```sml
val snapshotCox : Survival.cox_fit -> cox_snapshot
```

`snapshotCox fit` extracts a serializable [`cox_snapshot`](#type-cox_snapshot) from `fit`.

### <a name="val-snapshotaft"></a>`snapshotAft`

```sml
val snapshotAft : Survival.aft_fit -> aft_snapshot
```

`snapshotAft fit` extracts a serializable [`aft_snapshot`](#type-aft_snapshot) from `fit`.

### <a name="val-snapshotarima"></a>`snapshotArima`

```sml
val snapshotArima : TimeSeries.arima_fit -> arima_snapshot
```

`snapshotArima fit` extracts a serializable [`arima_snapshot`](#type-arima_snapshot) from `fit`.

### <a name="val-snapshotvar"></a>`snapshotVar`

```sml
val snapshotVar : TimeSeries.var_fit -> var_snapshot
```

`snapshotVar fit` extracts a serializable [`var_snapshot`](#type-var_snapshot) from `fit`.

### <a name="val-snapshotgarch"></a>`snapshotGarch`

```sml
val snapshotGarch : TimeSeries.garch_fit -> garch_snapshot
```

`snapshotGarch fit` extracts a serializable [`garch_snapshot`](#type-garch_snapshot) from `fit`.

### <a name="val-encodeols"></a>`encodeOls`

```sml
val encodeOls : Regression.ols_fit -> Word8Vector.vector
```

`encodeOls fit` encodes `fit` directly into `.rstat` bytes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values or serialization failure.

### <a name="val-decodeols"></a>`decodeOls`

```sml
val decodeOls : StatsLimits.t -> Word8Vector.vector -> ols_snapshot
```

`decodeOls lim bytes` decodes an OLS `.rstat` payload into [`ols_snapshot`](#type-ols_snapshot).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, wrong model type, exceeded limits, or non-finite values.

### <a name="val-encodeglm"></a>`encodeGlm`

```sml
val encodeGlm : Glm.glm_fit -> Word8Vector.vector
```

`encodeGlm fit` encodes `fit` directly into `.rstat` bytes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values or serialization failure.

### <a name="val-decodeglm"></a>`decodeGlm`

```sml
val decodeGlm : StatsLimits.t -> Word8Vector.vector -> glm_snapshot
```

`decodeGlm lim bytes` decodes a GLM `.rstat` payload into [`glm_snapshot`](#type-glm_snapshot).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, wrong model type, exceeded limits, or non-finite values.

### <a name="val-encodegam"></a>`encodeGam`

```sml
val encodeGam : Gam.gam_fit -> Word8Vector.vector
```

`encodeGam fit` encodes `fit` directly into `.rstat` bytes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values or serialization failure.

### <a name="val-decodegam"></a>`decodeGam`

```sml
val decodeGam : StatsLimits.t -> Word8Vector.vector -> gam_snapshot
```

`decodeGam lim bytes` decodes a GAM `.rstat` payload into [`gam_snapshot`](#type-gam_snapshot).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, wrong model type, exceeded limits, or non-finite values.

### <a name="val-encodelmer"></a>`encodeLmer`

```sml
val encodeLmer : MixedEffects.lmer_fit -> Word8Vector.vector
```

`encodeLmer fit` encodes `fit` directly into `.rstat` bytes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values or serialization failure.

### <a name="val-decodelmer"></a>`decodeLmer`

```sml
val decodeLmer : StatsLimits.t -> Word8Vector.vector -> lmer_snapshot
```

`decodeLmer lim bytes` decodes an `lmer` `.rstat` payload into [`lmer_snapshot`](#type-lmer_snapshot).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, wrong model type, exceeded limits, or non-finite values.

### <a name="val-encodeglmer"></a>`encodeGlmer`

```sml
val encodeGlmer : MixedEffects.glmer_fit -> Word8Vector.vector
```

`encodeGlmer fit` encodes `fit` directly into `.rstat` bytes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values or serialization failure.

### <a name="val-decodeglmer"></a>`decodeGlmer`

```sml
val decodeGlmer : StatsLimits.t -> Word8Vector.vector -> glmer_snapshot
```

`decodeGlmer lim bytes` decodes a `glmer` `.rstat` payload into [`glmer_snapshot`](#type-glmer_snapshot).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, wrong model type, exceeded limits, or non-finite values.

### <a name="val-encodecox"></a>`encodeCox`

```sml
val encodeCox : Survival.cox_fit -> Word8Vector.vector
```

`encodeCox fit` encodes `fit` directly into `.rstat` bytes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values or serialization failure.

### <a name="val-decodecox"></a>`decodeCox`

```sml
val decodeCox : StatsLimits.t -> Word8Vector.vector -> cox_snapshot
```

`decodeCox lim bytes` decodes a Cox PH `.rstat` payload into [`cox_snapshot`](#type-cox_snapshot).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, wrong model type, exceeded limits, or non-finite values.

### <a name="val-encodeaft"></a>`encodeAft`

```sml
val encodeAft : Survival.aft_fit -> Word8Vector.vector
```

`encodeAft fit` encodes `fit` directly into `.rstat` bytes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values or serialization failure.

### <a name="val-decodeaft"></a>`decodeAft`

```sml
val decodeAft : StatsLimits.t -> Word8Vector.vector -> aft_snapshot
```

`decodeAft lim bytes` decodes an AFT `.rstat` payload into [`aft_snapshot`](#type-aft_snapshot).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, wrong model type, exceeded limits, or non-finite values.

### <a name="val-encodearima"></a>`encodeArima`

```sml
val encodeArima : TimeSeries.arima_fit -> Word8Vector.vector
```

`encodeArima fit` encodes `fit` directly into `.rstat` bytes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values or serialization failure.

### <a name="val-decodearima"></a>`decodeArima`

```sml
val decodeArima : StatsLimits.t -> Word8Vector.vector -> arima_snapshot
```

`decodeArima lim bytes` decodes an ARIMA/SARIMAX `.rstat` payload into [`arima_snapshot`](#type-arima_snapshot).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, wrong model type, exceeded limits, or non-finite values.

### <a name="val-encodevar"></a>`encodeVar`

```sml
val encodeVar : TimeSeries.var_fit -> Word8Vector.vector
```

`encodeVar fit` encodes `fit` directly into `.rstat` bytes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values or serialization failure.

### <a name="val-decodevar"></a>`decodeVar`

```sml
val decodeVar : StatsLimits.t -> Word8Vector.vector -> var_snapshot
```

`decodeVar lim bytes` decodes a VAR/VARX `.rstat` payload into [`var_snapshot`](#type-var_snapshot).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, wrong model type, exceeded limits, or non-finite values.

### <a name="val-encodegarch"></a>`encodeGarch`

```sml
val encodeGarch : TimeSeries.garch_fit -> Word8Vector.vector
```

`encodeGarch fit` encodes `fit` directly into `.rstat` bytes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values or serialization failure.

### <a name="val-decodegarch"></a>`decodeGarch`

```sml
val decodeGarch : StatsLimits.t -> Word8Vector.vector -> garch_snapshot
```

`decodeGarch lim bytes` decodes a GARCH `.rstat` payload into [`garch_snapshot`](#type-garch_snapshot).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, wrong model type, exceeded limits, or non-finite values.

### <a name="val-encodeinferencedata"></a>`encodeInferenceData`

```sml
val encodeInferenceData : Mcmc.inference_data -> Word8Vector.vector
```

`encodeInferenceData idata` encodes `idata` directly into `.rstat` bytes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite values, shape mismatch, or serialization failure.

### <a name="val-decodeinferencedata"></a>`decodeInferenceData`

```sml
val decodeInferenceData : StatsLimits.t -> Word8Vector.vector -> Mcmc.inference_data
```

`decodeInferenceData lim bytes` decodes an [`InferenceData`](#con-inferencedata) `.rstat` payload into [`Mcmc.inference_data`](../../stats/sig/MCMC.md#type-inference_data).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid format, wrong model type, exceeded limits, or non-finite values.

### <a name="val-readinferencedatafile"></a>`readInferenceDataFile`

```sml
val readInferenceDataFile : StatsLimits.t -> string -> Mcmc.inference_data
```

`readInferenceDataFile lim path` reads and decodes [`Mcmc.inference_data`](../../stats/sig/MCMC.md#type-inference_data) from `.rstat` file `path`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid or oversized payload, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be opened.

### <a name="val-writeinferencedatafile"></a>`writeInferenceDataFile`

```sml
val writeInferenceDataFile : string * Mcmc.inference_data -> unit
```

`writeInferenceDataFile (path, idata)` atomically writes `idata` as `.rstat` to `path`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on serialization failure, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be written.

---

<sub>Generated by runedoc from lib/stats/io/stats\_persist\_sig.sml; do not edit.</sub>
