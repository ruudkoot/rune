# signature STATS_PRETTY

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_PRETTY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 75 of 75 entries documented |
| Tests | not listed |
| Source | [lib/stats/stats\_pretty\_sig.sml](../../../../lib/stats/stats_pretty_sig.sml) |

## Synopsis

```sml
signature STATS_PRETTY
structure StatsPretty :> STATS_PRETTY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsPretty`](../str/StatsPretty.md) | Pretty-printing documents and publication tables (`ASCII`, `Markdown`, `LaTeX`, and `HTML`) for hypothesis tests, regression, GLMs, GAMs, mixed models, econometrics, survival, time series, and Bayesian MCMC diagnostics. | [lib/stats/stats\_pretty.sml](../../../../lib/stats/stats_pretty.sml) |

Pretty-printing documents and publication tables ([`ASCII`](../../unicode/sig/ASCII.md), `Markdown`, `LaTeX`,
and `HTML`) for hypothesis tests, regression, GLMs, GAMs, mixed models,
econometrics, survival, time series, and Bayesian MCMC diagnostics.

**Equivalents** R `summary()` / [`stargazer`](#val-stargazer); Python `statsmodels` summary tables.

## Contents

[Document Formatters](#document-formatters) &middot;
[String Renderers &amp; Stargazer Tables](#string-renderers--stargazer-tables)

## Interface

<pre>
signature STATS_PRETTY =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.precision">precision</a> : int,
    <a href="#fld-print_options.maxwidth">maxWidth</a> : int,
    <a href="#fld-print_options.showstars">showStars</a> : bool,
    <a href="#fld-print_options.showci">showCi</a> : bool
  }
  datatype <a href="#type-table_format">table_format</a> =
      <a href="#con-formatascii">FormatAscii</a>
    | <a href="#con-formatmarkdown">FormatMarkdown</a>
    | <a href="#con-formatlatex">FormatLatex</a>
    | <a href="#con-formathtml">FormatHtml</a>
  datatype <a href="#type-stargazer_model">stargazer_model</a> =
      <a href="#con-stargazerols">StargazerOls</a> of Regression.ols_fit
    | <a href="#con-stargazerglm">StargazerGlm</a> of Glm.glm_fit
    | <a href="#con-stargazergam">StargazerGam</a> of Gam.gam_fit
    | <a href="#con-stargazerlmer">StargazerLmer</a> of MixedEffects.lmer_fit
    | <a href="#con-stargazeriv">StargazerIv</a> of Econometrics.iv_fit
    | <a href="#con-stargazerpanel">StargazerPanel</a> of Econometrics.panel_fit
    | <a href="#con-stargazercox">StargazerCox</a> of Survival.cox_fit
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-doctest">docTest</a> : print_options -&gt; HypothesisTest.test_result -&gt; unit Pretty.doc
  val <a href="#val-docols">docOls</a> : print_options -&gt; Regression.ols_fit -&gt; unit Pretty.doc
  val <a href="#val-docrobust">docRobust</a> : print_options -&gt; Regression.robust_fit -&gt; unit Pretty.doc
  val <a href="#val-docquantile">docQuantile</a> : print_options -&gt; Regression.quantile_fit -&gt; unit Pretty.doc
  val <a href="#val-docglm">docGlm</a> : print_options -&gt; Glm.glm_fit -&gt; unit Pretty.doc
  val <a href="#val-docmnlogit">docMnlogit</a> : print_options -&gt; Glm.mnlogit_fit -&gt; unit Pretty.doc
  val <a href="#val-docordinal">docOrdinal</a> : print_options -&gt; Glm.ordinal_fit -&gt; unit Pretty.doc
  val <a href="#val-doctobit">docTobit</a> : print_options -&gt; Glm.tobit_fit -&gt; unit Pretty.doc
  val <a href="#val-docheckman">docHeckman</a> : print_options -&gt; Glm.heckman_fit -&gt; unit Pretty.doc
  val <a href="#val-docgam">docGam</a> : print_options -&gt; Gam.gam_fit -&gt; unit Pretty.doc
  val <a href="#val-doclmer">docLmer</a> : print_options -&gt; MixedEffects.lmer_fit -&gt; unit Pretty.doc
  val <a href="#val-docglmer">docGlmer</a> : print_options -&gt; MixedEffects.glmer_fit -&gt; unit Pretty.doc
  val <a href="#val-docgee">docGee</a> : print_options -&gt; MixedEffects.gee_fit -&gt; unit Pretty.doc
  val <a href="#val-dociv">docIv</a> : print_options -&gt; Econometrics.iv_fit -&gt; unit Pretty.doc
  val <a href="#val-docsystem">docSystem</a> : print_options -&gt; Econometrics.system_fit -&gt; unit Pretty.doc
  val <a href="#val-docpanel">docPanel</a> : print_options -&gt; Econometrics.panel_fit -&gt; unit Pretty.doc
  val <a href="#val-docab">docAb</a> : print_options -&gt; Econometrics.ab_fit -&gt; unit Pretty.doc
  val <a href="#val-docdid">docDiD</a> : print_options -&gt; Causal.did2x2_result -&gt; unit Pretty.doc
  val <a href="#val-doceventstudy">docEventStudy</a> : print_options -&gt; Causal.event_study_result -&gt; unit Pretty.doc
  val <a href="#val-doccallawaysantanna">docCallawaySantAnna</a> : print_options -&gt; Causal.cs_result -&gt; unit Pretty.doc
  val <a href="#val-doctreatmenteffect">docTreatmentEffect</a> : print_options -&gt; Causal.treatment_effect -&gt; unit Pretty.doc
  val <a href="#val-docmatch">docMatch</a> : print_options -&gt; Causal.match_result -&gt; unit Pretty.doc
  val <a href="#val-docrdd">docRdd</a> : print_options -&gt; Causal.rdd_result -&gt; unit Pretty.doc
  val <a href="#val-docmccrary">docMccrary</a> : print_options -&gt; Causal.mccrary_result -&gt; unit Pretty.doc
  val <a href="#val-docsynth">docSynth</a> : print_options -&gt; Causal.synth_result -&gt; unit Pretty.doc
  val <a href="#val-dockm">docKm</a> : print_options -&gt; Survival.km_fit -&gt; unit Pretty.doc
  val <a href="#val-doccox">docCox</a> : print_options -&gt; Survival.cox_fit -&gt; unit Pretty.doc
  val <a href="#val-docfinegray">docFineGray</a> : print_options -&gt; Survival.fine_gray_fit -&gt; unit Pretty.doc
  val <a href="#val-docaft">docAft</a> : print_options -&gt; Survival.aft_fit -&gt; unit Pretty.doc
  val <a href="#val-docfrailty">docFrailty</a> : print_options -&gt; Survival.frailty_fit -&gt; unit Pretty.doc
  val <a href="#val-docarima">docArima</a> : print_options -&gt; TimeSeries.arima_fit -&gt; unit Pretty.doc
  val <a href="#val-docets">docEts</a> : print_options -&gt; TimeSeries.ets_fit -&gt; unit Pretty.doc
  val <a href="#val-docvar">docVar</a> : print_options -&gt; TimeSeries.var_fit -&gt; unit Pretty.doc
  val <a href="#val-docsvar">docSvar</a> : print_options -&gt; TimeSeries.svar_fit -&gt; unit Pretty.doc
  val <a href="#val-docvecm">docVecm</a> : print_options -&gt; TimeSeries.vecm_fit -&gt; unit Pretty.doc
  val <a href="#val-docgarch">docGarch</a> : print_options -&gt; TimeSeries.garch_fit -&gt; unit Pretty.doc
  val <a href="#val-docdccgarch">docDccGarch</a> : print_options -&gt; TimeSeries.dcc_garch_fit -&gt; unit Pretty.doc
  val <a href="#val-docinferencedata">docInferenceData</a> : print_options -&gt; Mcmc.inference_data -&gt; unit Pretty.doc
  val <a href="#val-docmcmcsummary">docMcmcSummary</a> : print_options -&gt; McmcDiag.param_summary vector -&gt; unit Pretty.doc
  val <a href="#val-docloo">docLoo</a> : print_options -&gt; McmcDiag.loo_result -&gt; unit Pretty.doc
  val <a href="#val-render">render</a> : int -&gt; unit Pretty.doc -&gt; string
  val <a href="#val-rendertest">renderTest</a> : print_options -&gt; HypothesisTest.test_result -&gt; string
  val <a href="#val-renderols">renderOls</a> : print_options -&gt; Regression.ols_fit -&gt; string
  val <a href="#val-renderrobust">renderRobust</a> : print_options -&gt; Regression.robust_fit -&gt; string
  val <a href="#val-renderquantile">renderQuantile</a> : print_options -&gt; Regression.quantile_fit -&gt; string
  val <a href="#val-renderglm">renderGlm</a> : print_options -&gt; Glm.glm_fit -&gt; string
  val <a href="#val-rendergam">renderGam</a> : print_options -&gt; Gam.gam_fit -&gt; string
  val <a href="#val-renderlmer">renderLmer</a> : print_options -&gt; MixedEffects.lmer_fit -&gt; string
  val <a href="#val-renderglmer">renderGlmer</a> : print_options -&gt; MixedEffects.glmer_fit -&gt; string
  val <a href="#val-rendergee">renderGee</a> : print_options -&gt; MixedEffects.gee_fit -&gt; string
  val <a href="#val-renderiv">renderIv</a> : print_options -&gt; Econometrics.iv_fit -&gt; string
  val <a href="#val-renderpanel">renderPanel</a> : print_options -&gt; Econometrics.panel_fit -&gt; string
  val <a href="#val-renderdid">renderDiD</a> : print_options -&gt; Causal.did2x2_result -&gt; string
  val <a href="#val-rendereventstudy">renderEventStudy</a> : print_options -&gt; Causal.event_study_result -&gt; string
  val <a href="#val-rendercallawaysantanna">renderCallawaySantAnna</a> : print_options -&gt; Causal.cs_result -&gt; string
  val <a href="#val-rendertreatmenteffect">renderTreatmentEffect</a> : print_options -&gt; Causal.treatment_effect -&gt; string
  val <a href="#val-rendermatch">renderMatch</a> : print_options -&gt; Causal.match_result -&gt; string
  val <a href="#val-renderrdd">renderRdd</a> : print_options -&gt; Causal.rdd_result -&gt; string
  val <a href="#val-rendermccrary">renderMccrary</a> : print_options -&gt; Causal.mccrary_result -&gt; string
  val <a href="#val-rendersynth">renderSynth</a> : print_options -&gt; Causal.synth_result -&gt; string
  val <a href="#val-renderkm">renderKm</a> : print_options -&gt; Survival.km_fit -&gt; string
  val <a href="#val-rendercox">renderCox</a> : print_options -&gt; Survival.cox_fit -&gt; string
  val <a href="#val-renderaft">renderAft</a> : print_options -&gt; Survival.aft_fit -&gt; string
  val <a href="#val-renderarima">renderArima</a> : print_options -&gt; TimeSeries.arima_fit -&gt; string
  val <a href="#val-rendervar">renderVar</a> : print_options -&gt; TimeSeries.var_fit -&gt; string
  val <a href="#val-rendergarch">renderGarch</a> : print_options -&gt; TimeSeries.garch_fit -&gt; string
  val <a href="#val-renderinferencedata">renderInferenceData</a> : print_options -&gt; Mcmc.inference_data -&gt; string
  val <a href="#val-rendermcmcsummary">renderMcmcSummary</a> : print_options -&gt; McmcDiag.param_summary vector -&gt; string
  val <a href="#val-renderloo">renderLoo</a> : print_options -&gt; McmcDiag.loo_result -&gt; string
  val <a href="#val-stargazer">stargazer</a> : table_format -&gt; (string * stargazer_model) list -&gt; string
  val <a href="#val-stargazerwith">stargazerWith</a> : print_options -&gt; table_format -&gt; (string * stargazer_model) list -&gt; string
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  precision : int,
  maxWidth : int,
  showStars : bool,
  showCi : bool
}
```

Formatting options controlling numeric precision, width, stars, and intervals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.precision"></a>`precision` | `int` |  |
| <a name="fld-print_options.maxwidth"></a>`maxWidth` | `int` |  |
| <a name="fld-print_options.showstars"></a>`showStars` | `bool` |  |
| <a name="fld-print_options.showci"></a>`showCi` | `bool` |  |

### <a name="type-table_format"></a>`table_format`

```sml
datatype table_format =
    FormatAscii
  | FormatMarkdown
  | FormatLatex
  | FormatHtml
```

Output markup format selector for [`stargazer`](#val-stargazer) multi-model comparison tables.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-formatascii"></a>`FormatAscii` |  | Aligned plain-text ASCII table with horizontal rules. |
| <a name="con-formatmarkdown"></a>`FormatMarkdown` |  | GitHub-flavored Markdown pipe table. |
| <a name="con-formatlatex"></a>`FormatLatex` |  | LaTeX `tabular` environment with booktabs-style rules. |
| <a name="con-formathtml"></a>`FormatHtml` |  | HTML `<table>` element with `<thead>`, `<tbody>`, and `<tfoot>`. |

### <a name="type-stargazer_model"></a>`stargazer_model`

```sml
datatype stargazer_model =
    StargazerOls of Regression.ols_fit
  | StargazerGlm of Glm.glm_fit
  | StargazerGam of Gam.gam_fit
  | StargazerLmer of MixedEffects.lmer_fit
  | StargazerIv of Econometrics.iv_fit
  | StargazerPanel of Econometrics.panel_fit
  | StargazerCox of Survival.cox_fit
```

Tagged fitted model union accepted by [`stargazer`](#val-stargazer) side-by-side comparisons.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stargazerols"></a>`StargazerOls` | `Regression.ols_fit` | OLS, WLS, or GLS linear regression fit. |
| <a name="con-stargazerglm"></a>`StargazerGlm` | `Glm.glm_fit` | Generalized linear model fit. |
| <a name="con-stargazergam"></a>`StargazerGam` | `Gam.gam_fit` | Penalized spline generalized additive model fit. |
| <a name="con-stargazerlmer"></a>`StargazerLmer` | `MixedEffects.lmer_fit` | Linear mixed-effects model fit. |
| <a name="con-stargazeriv"></a>`StargazerIv` | `Econometrics.iv_fit` | Instrumental-variables (`2SLS`/`LIML`/`GMM`) fit. |
| <a name="con-stargazerpanel"></a>`StargazerPanel` | `Econometrics.panel_fit` | Static panel regression (`FE`/`RE`/`FD`/`Between`) fit. |
| <a name="con-stargazercox"></a>`StargazerCox` | `Survival.cox_fit` | Cox proportional hazards survival model fit. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default print options (`precision = 4`, `maxWidth = 100`, `showStars = true`, `showCi = true`).

## Document Formatters

### <a name="val-doctest"></a>`docTest`

```sml
val docTest : print_options -> HypothesisTest.test_result -> unit Pretty.doc
```

`docTest opts res` formats a [`HypothesisTest.test_result`](../sig/HYPOTHESIS_TEST.md#type-test_result) summary document.

### <a name="val-docols"></a>`docOls`

```sml
val docOls : print_options -> Regression.ols_fit -> unit Pretty.doc
```

`docOls opts fit` formats an OLS/WLS/GLS regression summary and coefficient table.

### <a name="val-docrobust"></a>`docRobust`

```sml
val docRobust : print_options -> Regression.robust_fit -> unit Pretty.doc
```

`docRobust opts fit` formats a robust M/MM regression coefficient table.

### <a name="val-docquantile"></a>`docQuantile`

```sml
val docQuantile : print_options -> Regression.quantile_fit -> unit Pretty.doc
```

`docQuantile opts fit` formats a quantile regression summary, duality gap, and coefficient table.

### <a name="val-docglm"></a>`docGlm`

```sml
val docGlm : print_options -> Glm.glm_fit -> unit Pretty.doc
```

`docGlm opts fit` formats a generalized linear model summary, deviance metrics, and coefficient table.

### <a name="val-docmnlogit"></a>`docMnlogit`

```sml
val docMnlogit : print_options -> Glm.mnlogit_fit -> unit Pretty.doc
```

`docMnlogit opts fit` formats a multinomial logistic regression summary and coefficient table.

### <a name="val-docordinal"></a>`docOrdinal`

```sml
val docOrdinal : print_options -> Glm.ordinal_fit -> unit Pretty.doc
```

`docOrdinal opts fit` formats a cumulative-link ordinal regression summary and coefficient table.

### <a name="val-doctobit"></a>`docTobit`

```sml
val docTobit : print_options -> Glm.tobit_fit -> unit Pretty.doc
```

`docTobit opts fit` formats a censored Tobit regression summary and coefficient table.

### <a name="val-docheckman"></a>`docHeckman`

```sml
val docHeckman : print_options -> Glm.heckman_fit -> unit Pretty.doc
```

`docHeckman opts fit` formats a Heckman sample-selection summary and coefficient table.

### <a name="val-docgam"></a>`docGam`

```sml
val docGam : print_options -> Gam.gam_fit -> unit Pretty.doc
```

`docGam opts fit` formats a GAM summary, smooth-term edf table, and parametric coefficients.

### <a name="val-doclmer"></a>`docLmer`

```sml
val docLmer : print_options -> MixedEffects.lmer_fit -> unit Pretty.doc
```

`docLmer opts fit` formats a linear mixed-effects summary, variance components, and fixed effects.

### <a name="val-docglmer"></a>`docGlmer`

```sml
val docGlmer : print_options -> MixedEffects.glmer_fit -> unit Pretty.doc
```

`docGlmer opts fit` formats a generalized linear mixed-effects summary, variance components, and fixed effects.

### <a name="val-docgee"></a>`docGee`

```sml
val docGee : print_options -> MixedEffects.gee_fit -> unit Pretty.doc
```

`docGee opts fit` formats a GEE summary, QIC metrics, and Liang-Zeger sandwich coefficient table.

### <a name="val-dociv"></a>`docIv`

```sml
val docIv : print_options -> Econometrics.iv_fit -> unit Pretty.doc
```

`docIv opts fit` formats an instrumental-variables summary and coefficient table.

### <a name="val-docsystem"></a>`docSystem`

```sml
val docSystem : print_options -> Econometrics.system_fit -> unit Pretty.doc
```

`docSystem opts fit` formats a SUR or 3SLS multi-equation system summary and coefficient table.

### <a name="val-docpanel"></a>`docPanel`

```sml
val docPanel : print_options -> Econometrics.panel_fit -> unit Pretty.doc
```

`docPanel opts fit` formats a static panel regression summary and coefficient table.

### <a name="val-docab"></a>`docAb`

```sml
val docAb : print_options -> Econometrics.ab_fit -> unit Pretty.doc
```

`docAb opts fit` formats an Arellano-Bond dynamic panel GMM summary and coefficient table.

### <a name="val-docdid"></a>`docDiD`

```sml
val docDiD : print_options -> Causal.did2x2_result -> unit Pretty.doc
```

`docDiD opts res` formats a 2x2 difference-in-differences summary document.

**Example** `let val r : Causal.did2x2_result = {att = 3.0, se = 0.5, stat = 6.0, pValue = 0.0, ciLo = 2.02, ciHi = 3.98, n = 40, nTreatedPre = 10, nTreatedPost = 10, nControlPre = 10, nControlPost = 10} in String.isSubstring "3.0000" (render 80 (docDiD defaultOptions r)) end`

### <a name="val-doceventstudy"></a>`docEventStudy`

```sml
val docEventStudy : print_options -> Causal.event_study_result -> unit Pretty.doc
```

`docEventStudy opts res` formats a two-way fixed-effects dynamic event-study summary document.

### <a name="val-doccallawaysantanna"></a>`docCallawaySantAnna`

```sml
val docCallawaySantAnna : print_options -> Causal.cs_result -> unit Pretty.doc
```

`docCallawaySantAnna opts res` formats a Callaway-Sant'Anna staggered DiD summary document.

### <a name="val-doctreatmenteffect"></a>`docTreatmentEffect`

```sml
val docTreatmentEffect : print_options -> Causal.treatment_effect -> unit Pretty.doc
```

`docTreatmentEffect opts res` formats an IPW or AIPW treatment-effect summary document.

### <a name="val-docmatch"></a>`docMatch`

```sml
val docMatch : print_options -> Causal.match_result -> unit Pretty.doc
```

`docMatch opts res` formats a propensity-score matching summary document.

### <a name="val-docrdd"></a>`docRdd`

```sml
val docRdd : print_options -> Causal.rdd_result -> unit Pretty.doc
```

`docRdd opts res` formats a sharp or fuzzy local-linear RDD summary document.

**Example** `let val r : Causal.rdd_result = {estimate = 3.0, se = 0.5, stat = 6.0, pValue = 0.0, ciLo = 2.02, ciHi = 3.98, bcEstimate = 3.0, robustSe = 0.6, robustStat = 5.0, robustPValue = 0.0, robustCiLo = 1.82, robustCiHi = 4.18, bandwidth = 0.5, biasBandwidth = 0.8, nLeft = 50, nRight = 50, nEffLeft = 20, nEffRight = 20} in String.isSubstring "Conventional" (render 100 (docRdd defaultOptions r)) end`

### <a name="val-docmccrary"></a>`docMccrary`

```sml
val docMccrary : print_options -> Causal.mccrary_result -> unit Pretty.doc
```

`docMccrary opts res` formats a McCrary running-variable density continuity test summary.

### <a name="val-docsynth"></a>`docSynth`

```sml
val docSynth : print_options -> Causal.synth_result -> unit Pretty.doc
```

`docSynth opts res` formats a synthetic control summary, donor weights, and post-treatment effects.

**Example** `let val w = Tensor.fromList TensorDtype.f64 ([2], [0.4, 0.6]) val v = Tensor.fromList TensorDtype.f64 ([1], [1.0]) val r : Causal.synth_result = {weights = w, vWeights = v, preTreated = v, preSynth = v, postTreated = v, postSynth = v, effects = v, avgPostEffect = 4.0, preRmspe = 0.01, postRmspe = 4.0, rmspeRatio = 400.0, placeboPValue = NONE, periodPValues = NONE, converged = true} in String.isSubstring "4.0000" (render 100 (docSynth defaultOptions r)) end`

### <a name="val-dockm"></a>`docKm`

```sml
val docKm : print_options -> Survival.km_fit -> unit Pretty.doc
```

`docKm opts fit` formats a Kaplan-Meier survival curve summary, median survival, and step table.

### <a name="val-doccox"></a>`docCox`

```sml
val docCox : print_options -> Survival.cox_fit -> unit Pretty.doc
```

`docCox opts fit` formats a Cox proportional hazards summary, hazard ratios, and coefficient table.

### <a name="val-docfinegray"></a>`docFineGray`

```sml
val docFineGray : print_options -> Survival.fine_gray_fit -> unit Pretty.doc
```

`docFineGray opts fit` formats a Fine-Gray competing-risks subdistribution hazard summary and table.

### <a name="val-docaft"></a>`docAft`

```sml
val docAft : print_options -> Survival.aft_fit -> unit Pretty.doc
```

`docAft opts fit` formats a parametric AFT survival model summary and coefficient table.

### <a name="val-docfrailty"></a>`docFrailty`

```sml
val docFrailty : print_options -> Survival.frailty_fit -> unit Pretty.doc
```

`docFrailty opts fit` formats a shared Gamma frailty Cox model summary and coefficient table.

### <a name="val-docarima"></a>`docArima`

```sml
val docArima : print_options -> TimeSeries.arima_fit -> unit Pretty.doc
```

`docArima opts fit` formats an ARIMA/SARIMAX model summary and coefficient table.

### <a name="val-docets"></a>`docEts`

```sml
val docEts : print_options -> TimeSeries.ets_fit -> unit Pretty.doc
```

`docEts opts fit` formats an exponential smoothing (`ETS`) state-space summary and parameters.

### <a name="val-docvar"></a>`docVar`

```sml
val docVar : print_options -> TimeSeries.var_fit -> unit Pretty.doc
```

`docVar opts fit` formats a vector autoregression (`VAR`) summary and residual covariance matrix.

### <a name="val-docsvar"></a>`docSvar`

```sml
val docSvar : print_options -> TimeSeries.svar_fit -> unit Pretty.doc
```

`docSvar opts fit` formats a structural VAR (`SVAR`) log-likelihood and impact matrix summary.

### <a name="val-docvecm"></a>`docVecm`

```sml
val docVecm : print_options -> TimeSeries.vecm_fit -> unit Pretty.doc
```

`docVecm opts fit` formats a vector error-correction (`VECM`) rank, adjustment, and cointegration summary.

### <a name="val-docgarch"></a>`docGarch`

```sml
val docGarch : print_options -> TimeSeries.garch_fit -> unit Pretty.doc
```

`docGarch opts fit` formats a univariate GARCH volatility summary and parameter table.

### <a name="val-docdccgarch"></a>`docDccGarch`

```sml
val docDccGarch : print_options -> TimeSeries.dcc_garch_fit -> unit Pretty.doc
```

`docDccGarch opts fit` formats a multivariate DCC-GARCH volatility summary and parameters.

### <a name="val-docinferencedata"></a>`docInferenceData`

```sml
val docInferenceData : print_options -> Mcmc.inference_data -> unit Pretty.doc
```

`docInferenceData opts idata` formats MCMC `inference_data` chain dimensions and posterior summaries.

### <a name="val-docmcmcsummary"></a>`docMcmcSummary`

```sml
val docMcmcSummary : print_options -> McmcDiag.param_summary vector -> unit Pretty.doc
```

`docMcmcSummary opts rows` formats ArviZ/Stan posterior parameter summary diagnostics.

### <a name="val-docloo"></a>`docLoo`

```sml
val docLoo : print_options -> McmcDiag.loo_result -> unit Pretty.doc
```

`docLoo opts loo` formats PSIS-LOO-CV predictive accuracy and Pareto-k tail diagnostics.

## String Renderers &amp; Stargazer Tables

### <a name="val-render"></a>`render`

```sml
val render : int -> unit Pretty.doc -> string
```

`render width doc` renders `doc` to a string wrapped at `width` columns (minimum 20).

**Example** `render 80 (Pretty.text "stats") = "stats"`

### <a name="val-rendertest"></a>`renderTest`

```sml
val renderTest : print_options -> HypothesisTest.test_result -> string
```

`renderTest opts res` renders `docTest opts res` as a formatted string.

### <a name="val-renderols"></a>`renderOls`

```sml
val renderOls : print_options -> Regression.ols_fit -> string
```

`renderOls opts fit` renders `docOls opts fit` as a formatted string.

### <a name="val-renderrobust"></a>`renderRobust`

```sml
val renderRobust : print_options -> Regression.robust_fit -> string
```

`renderRobust opts fit` renders `docRobust opts fit` as a formatted string.

### <a name="val-renderquantile"></a>`renderQuantile`

```sml
val renderQuantile : print_options -> Regression.quantile_fit -> string
```

`renderQuantile opts fit` renders `docQuantile opts fit` as a formatted string.

### <a name="val-renderglm"></a>`renderGlm`

```sml
val renderGlm : print_options -> Glm.glm_fit -> string
```

`renderGlm opts fit` renders `docGlm opts fit` as a formatted string.

### <a name="val-rendergam"></a>`renderGam`

```sml
val renderGam : print_options -> Gam.gam_fit -> string
```

`renderGam opts fit` renders `docGam opts fit` as a formatted string.

### <a name="val-renderlmer"></a>`renderLmer`

```sml
val renderLmer : print_options -> MixedEffects.lmer_fit -> string
```

`renderLmer opts fit` renders `docLmer opts fit` as a formatted string.

### <a name="val-renderglmer"></a>`renderGlmer`

```sml
val renderGlmer : print_options -> MixedEffects.glmer_fit -> string
```

`renderGlmer opts fit` renders `docGlmer opts fit` as a formatted string.

### <a name="val-rendergee"></a>`renderGee`

```sml
val renderGee : print_options -> MixedEffects.gee_fit -> string
```

`renderGee opts fit` renders `docGee opts fit` as a formatted string.

### <a name="val-renderiv"></a>`renderIv`

```sml
val renderIv : print_options -> Econometrics.iv_fit -> string
```

`renderIv opts fit` renders `docIv opts fit` as a formatted string.

### <a name="val-renderpanel"></a>`renderPanel`

```sml
val renderPanel : print_options -> Econometrics.panel_fit -> string
```

`renderPanel opts fit` renders `docPanel opts fit` as a formatted string.

### <a name="val-renderdid"></a>`renderDiD`

```sml
val renderDiD : print_options -> Causal.did2x2_result -> string
```

`renderDiD opts res` renders `docDiD opts res` as a formatted string.

### <a name="val-rendereventstudy"></a>`renderEventStudy`

```sml
val renderEventStudy : print_options -> Causal.event_study_result -> string
```

`renderEventStudy opts res` renders `docEventStudy opts res` as a formatted string.

### <a name="val-rendercallawaysantanna"></a>`renderCallawaySantAnna`

```sml
val renderCallawaySantAnna : print_options -> Causal.cs_result -> string
```

`renderCallawaySantAnna opts res` renders `docCallawaySantAnna opts res` as a formatted string.

### <a name="val-rendertreatmenteffect"></a>`renderTreatmentEffect`

```sml
val renderTreatmentEffect : print_options -> Causal.treatment_effect -> string
```

`renderTreatmentEffect opts res` renders `docTreatmentEffect opts res` as a formatted string.

### <a name="val-rendermatch"></a>`renderMatch`

```sml
val renderMatch : print_options -> Causal.match_result -> string
```

`renderMatch opts res` renders `docMatch opts res` as a formatted string.

### <a name="val-renderrdd"></a>`renderRdd`

```sml
val renderRdd : print_options -> Causal.rdd_result -> string
```

`renderRdd opts res` renders `docRdd opts res` as a formatted string.

### <a name="val-rendermccrary"></a>`renderMccrary`

```sml
val renderMccrary : print_options -> Causal.mccrary_result -> string
```

`renderMccrary opts res` renders `docMccrary opts res` as a formatted string.

### <a name="val-rendersynth"></a>`renderSynth`

```sml
val renderSynth : print_options -> Causal.synth_result -> string
```

`renderSynth opts res` renders `docSynth opts res` as a formatted string.

### <a name="val-renderkm"></a>`renderKm`

```sml
val renderKm : print_options -> Survival.km_fit -> string
```

`renderKm opts fit` renders `docKm opts fit` as a formatted string.

### <a name="val-rendercox"></a>`renderCox`

```sml
val renderCox : print_options -> Survival.cox_fit -> string
```

`renderCox opts fit` renders `docCox opts fit` as a formatted string.

### <a name="val-renderaft"></a>`renderAft`

```sml
val renderAft : print_options -> Survival.aft_fit -> string
```

`renderAft opts fit` renders `docAft opts fit` as a formatted string.

### <a name="val-renderarima"></a>`renderArima`

```sml
val renderArima : print_options -> TimeSeries.arima_fit -> string
```

`renderArima opts fit` renders `docArima opts fit` as a formatted string.

### <a name="val-rendervar"></a>`renderVar`

```sml
val renderVar : print_options -> TimeSeries.var_fit -> string
```

`renderVar opts fit` renders `docVar opts fit` as a formatted string.

### <a name="val-rendergarch"></a>`renderGarch`

```sml
val renderGarch : print_options -> TimeSeries.garch_fit -> string
```

`renderGarch opts fit` renders `docGarch opts fit` as a formatted string.

### <a name="val-renderinferencedata"></a>`renderInferenceData`

```sml
val renderInferenceData : print_options -> Mcmc.inference_data -> string
```

`renderInferenceData opts idata` renders `docInferenceData opts idata` as a formatted string.

### <a name="val-rendermcmcsummary"></a>`renderMcmcSummary`

```sml
val renderMcmcSummary : print_options -> McmcDiag.param_summary vector -> string
```

`renderMcmcSummary opts rows` renders `docMcmcSummary opts rows` as a formatted string.

### <a name="val-renderloo"></a>`renderLoo`

```sml
val renderLoo : print_options -> McmcDiag.loo_result -> string
```

`renderLoo opts loo` renders `docLoo opts loo` as a formatted string.

### <a name="val-stargazer"></a>`stargazer`

```sml
val stargazer : table_format -> (string * stargazer_model) list -> string
```

`stargazer format models` formats a side-by-side multi-model regression table under [`defaultOptions`](#val-defaultoptions).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `models` is empty or contains empty model names.

### <a name="val-stargazerwith"></a>`stargazerWith`

```sml
val stargazerWith : print_options -> table_format -> (string * stargazer_model) list -> string
```

`stargazerWith opts format models` formats a side-by-side multi-model regression table using `opts`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `models` is empty or contains empty model names.

---

<sub>Generated by runedoc from lib/stats/stats\_pretty\_sig.sml; do not edit.</sub>
