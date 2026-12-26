# signature STATS_REPL

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/stats/stats\_repl\_sig.sml](../../../../lib/stats/stats_repl_sig.sml) |

## Synopsis

```sml
signature STATS_REPL
structure StatsRepl :> STATS_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsRepl`](../str/StatsRepl.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for opaque statistical model types in `lib/stats`. | [lib/stats/stats\_repl.sml](../../../../lib/stats/stats_repl.sml) |

REPL display options and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for
opaque statistical model types in `lib/stats`.

When `lib/stats` is loaded in `rune-repl`, [`StatsRepl`](../str/StatsRepl.md) automatically installs
custom pretty-printers for [`Regression`](../str/Regression.md), [`Glm`](../str/Glm.md), [`Gam`](../str/Gam.md), [`MixedEffects`](../str/MixedEffects.md),
[`Econometrics`](../str/Econometrics.md), [`Survival`](../str/Survival.md), [`TimeSeries`](../str/TimeSeries.md), and [`BayesModel`](../str/BayesModel.md) opaque model types.
In batch programs compiled by `rune`, printer registration is a zero-cost no-op.

**Equivalents** R `summary()`; Python `statsmodels` summary tables;
Poly/ML `PolyML.addPrettyPrinter`; [`PrettyRepl`](../../pretty-repl/str/PrettyRepl.md).

## Interface

<pre>
signature STATS_REPL =
sig
  val <a href="#val-reploptions">replOptions</a> : StatsPretty.print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : StatsPretty.print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; StatsPretty.print_options
  val <a href="#val-prettyols">prettyOls</a> : int -&gt; unit -&gt; Regression.ols_fit -&gt; Compiler.pretty
  val <a href="#val-prettyrobust">prettyRobust</a> : int -&gt; unit -&gt; Regression.robust_fit -&gt; Compiler.pretty
  val <a href="#val-prettyquantile">prettyQuantile</a> : int -&gt; unit -&gt; Regression.quantile_fit -&gt; Compiler.pretty
  val <a href="#val-prettyglm">prettyGlm</a> : int -&gt; unit -&gt; Glm.glm_fit -&gt; Compiler.pretty
  val <a href="#val-prettymnlogit">prettyMnlogit</a> : int -&gt; unit -&gt; Glm.mnlogit_fit -&gt; Compiler.pretty
  val <a href="#val-prettyordinal">prettyOrdinal</a> : int -&gt; unit -&gt; Glm.ordinal_fit -&gt; Compiler.pretty
  val <a href="#val-prettytobit">prettyTobit</a> : int -&gt; unit -&gt; Glm.tobit_fit -&gt; Compiler.pretty
  val <a href="#val-prettyheckman">prettyHeckman</a> : int -&gt; unit -&gt; Glm.heckman_fit -&gt; Compiler.pretty
  val <a href="#val-prettygam">prettyGam</a> : int -&gt; unit -&gt; Gam.gam_fit -&gt; Compiler.pretty
  val <a href="#val-prettylmer">prettyLmer</a> : int -&gt; unit -&gt; MixedEffects.lmer_fit -&gt; Compiler.pretty
  val <a href="#val-prettyglmer">prettyGlmer</a> : int -&gt; unit -&gt; MixedEffects.glmer_fit -&gt; Compiler.pretty
  val <a href="#val-prettygee">prettyGee</a> : int -&gt; unit -&gt; MixedEffects.gee_fit -&gt; Compiler.pretty
  val <a href="#val-prettyiv">prettyIv</a> : int -&gt; unit -&gt; Econometrics.iv_fit -&gt; Compiler.pretty
  val <a href="#val-prettysystem">prettySystem</a> : int -&gt; unit -&gt; Econometrics.system_fit -&gt; Compiler.pretty
  val <a href="#val-prettypanel">prettyPanel</a> : int -&gt; unit -&gt; Econometrics.panel_fit -&gt; Compiler.pretty
  val <a href="#val-prettyab">prettyAb</a> : int -&gt; unit -&gt; Econometrics.ab_fit -&gt; Compiler.pretty
  val <a href="#val-prettycox">prettyCox</a> : int -&gt; unit -&gt; Survival.cox_fit -&gt; Compiler.pretty
  val <a href="#val-prettyfinegray">prettyFineGray</a> : int -&gt; unit -&gt; Survival.fine_gray_fit -&gt; Compiler.pretty
  val <a href="#val-prettyaft">prettyAft</a> : int -&gt; unit -&gt; Survival.aft_fit -&gt; Compiler.pretty
  val <a href="#val-prettyfrailty">prettyFrailty</a> : int -&gt; unit -&gt; Survival.frailty_fit -&gt; Compiler.pretty
  val <a href="#val-prettyarima">prettyArima</a> : int -&gt; unit -&gt; TimeSeries.arima_fit -&gt; Compiler.pretty
  val <a href="#val-prettyets">prettyEts</a> : int -&gt; unit -&gt; TimeSeries.ets_fit -&gt; Compiler.pretty
  val <a href="#val-prettyvar">prettyVar</a> : int -&gt; unit -&gt; TimeSeries.var_fit -&gt; Compiler.pretty
  val <a href="#val-prettysvar">prettySvar</a> : int -&gt; unit -&gt; TimeSeries.svar_fit -&gt; Compiler.pretty
  val <a href="#val-prettyvecm">prettyVecm</a> : int -&gt; unit -&gt; TimeSeries.vecm_fit -&gt; Compiler.pretty
  val <a href="#val-prettygarch">prettyGarch</a> : int -&gt; unit -&gt; TimeSeries.garch_fit -&gt; Compiler.pretty
  val <a href="#val-prettydccgarch">prettyDccGarch</a> : int -&gt; unit -&gt; TimeSeries.dcc_garch_fit -&gt; Compiler.pretty
  val <a href="#val-prettybayesmodel">prettyBayesModel</a> : int -&gt; unit -&gt; BayesModel.t -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : StatsPretty.print_options ref
```

Global mutable reference holding the active REPL statistics print options.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : StatsPretty.print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> StatsPretty.print_options
```

`getPrintOptions ()` returns the current `!replOptions`.

### <a name="val-prettyols"></a>`prettyOls`

```sml
val prettyOls : int -> unit -> Regression.ols_fit -> Compiler.pretty
```

`prettyOls depth args fit` formats [`Regression.ols_fit`](../sig/REGRESSION.md#type-ols_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyrobust"></a>`prettyRobust`

```sml
val prettyRobust : int -> unit -> Regression.robust_fit -> Compiler.pretty
```

`prettyRobust depth args fit` formats [`Regression.robust_fit`](../sig/REGRESSION.md#type-robust_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyquantile"></a>`prettyQuantile`

```sml
val prettyQuantile : int -> unit -> Regression.quantile_fit -> Compiler.pretty
```

`prettyQuantile depth args fit` formats [`Regression.quantile_fit`](../sig/REGRESSION.md#type-quantile_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyglm"></a>`prettyGlm`

```sml
val prettyGlm : int -> unit -> Glm.glm_fit -> Compiler.pretty
```

`prettyGlm depth args fit` formats [`Glm.glm_fit`](../sig/GLM.md#type-glm_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettymnlogit"></a>`prettyMnlogit`

```sml
val prettyMnlogit : int -> unit -> Glm.mnlogit_fit -> Compiler.pretty
```

`prettyMnlogit depth args fit` formats [`Glm.mnlogit_fit`](../sig/GLM.md#type-mnlogit_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyordinal"></a>`prettyOrdinal`

```sml
val prettyOrdinal : int -> unit -> Glm.ordinal_fit -> Compiler.pretty
```

`prettyOrdinal depth args fit` formats [`Glm.ordinal_fit`](../sig/GLM.md#type-ordinal_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettytobit"></a>`prettyTobit`

```sml
val prettyTobit : int -> unit -> Glm.tobit_fit -> Compiler.pretty
```

`prettyTobit depth args fit` formats [`Glm.tobit_fit`](../sig/GLM.md#type-tobit_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyheckman"></a>`prettyHeckman`

```sml
val prettyHeckman : int -> unit -> Glm.heckman_fit -> Compiler.pretty
```

`prettyHeckman depth args fit` formats [`Glm.heckman_fit`](../sig/GLM.md#type-heckman_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettygam"></a>`prettyGam`

```sml
val prettyGam : int -> unit -> Gam.gam_fit -> Compiler.pretty
```

`prettyGam depth args fit` formats [`Gam.gam_fit`](../sig/GAM.md#type-gam_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettylmer"></a>`prettyLmer`

```sml
val prettyLmer : int -> unit -> MixedEffects.lmer_fit -> Compiler.pretty
```

`prettyLmer depth args fit` formats [`MixedEffects.lmer_fit`](../sig/MIXED_EFFECTS.md#type-lmer_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyglmer"></a>`prettyGlmer`

```sml
val prettyGlmer : int -> unit -> MixedEffects.glmer_fit -> Compiler.pretty
```

`prettyGlmer depth args fit` formats [`MixedEffects.glmer_fit`](../sig/MIXED_EFFECTS.md#type-glmer_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettygee"></a>`prettyGee`

```sml
val prettyGee : int -> unit -> MixedEffects.gee_fit -> Compiler.pretty
```

`prettyGee depth args fit` formats [`MixedEffects.gee_fit`](../sig/MIXED_EFFECTS.md#type-gee_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyiv"></a>`prettyIv`

```sml
val prettyIv : int -> unit -> Econometrics.iv_fit -> Compiler.pretty
```

`prettyIv depth args fit` formats [`Econometrics.iv_fit`](../sig/ECONOMETRICS.md#type-iv_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettysystem"></a>`prettySystem`

```sml
val prettySystem : int -> unit -> Econometrics.system_fit -> Compiler.pretty
```

`prettySystem depth args fit` formats [`Econometrics.system_fit`](../sig/ECONOMETRICS.md#type-system_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettypanel"></a>`prettyPanel`

```sml
val prettyPanel : int -> unit -> Econometrics.panel_fit -> Compiler.pretty
```

`prettyPanel depth args fit` formats [`Econometrics.panel_fit`](../sig/ECONOMETRICS.md#type-panel_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyab"></a>`prettyAb`

```sml
val prettyAb : int -> unit -> Econometrics.ab_fit -> Compiler.pretty
```

`prettyAb depth args fit` formats [`Econometrics.ab_fit`](../sig/ECONOMETRICS.md#type-ab_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettycox"></a>`prettyCox`

```sml
val prettyCox : int -> unit -> Survival.cox_fit -> Compiler.pretty
```

`prettyCox depth args fit` formats [`Survival.cox_fit`](../sig/SURVIVAL.md#type-cox_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyfinegray"></a>`prettyFineGray`

```sml
val prettyFineGray : int -> unit -> Survival.fine_gray_fit -> Compiler.pretty
```

`prettyFineGray depth args fit` formats [`Survival.fine_gray_fit`](../sig/SURVIVAL.md#type-fine_gray_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyaft"></a>`prettyAft`

```sml
val prettyAft : int -> unit -> Survival.aft_fit -> Compiler.pretty
```

`prettyAft depth args fit` formats [`Survival.aft_fit`](../sig/SURVIVAL.md#type-aft_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyfrailty"></a>`prettyFrailty`

```sml
val prettyFrailty : int -> unit -> Survival.frailty_fit -> Compiler.pretty
```

`prettyFrailty depth args fit` formats [`Survival.frailty_fit`](../sig/SURVIVAL.md#type-frailty_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyarima"></a>`prettyArima`

```sml
val prettyArima : int -> unit -> TimeSeries.arima_fit -> Compiler.pretty
```

`prettyArima depth args fit` formats [`TimeSeries.arima_fit`](../sig/TIME_SERIES.md#type-arima_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyets"></a>`prettyEts`

```sml
val prettyEts : int -> unit -> TimeSeries.ets_fit -> Compiler.pretty
```

`prettyEts depth args fit` formats [`TimeSeries.ets_fit`](../sig/TIME_SERIES.md#type-ets_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyvar"></a>`prettyVar`

```sml
val prettyVar : int -> unit -> TimeSeries.var_fit -> Compiler.pretty
```

`prettyVar depth args fit` formats [`TimeSeries.var_fit`](../sig/TIME_SERIES.md#type-var_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettysvar"></a>`prettySvar`

```sml
val prettySvar : int -> unit -> TimeSeries.svar_fit -> Compiler.pretty
```

`prettySvar depth args fit` formats [`TimeSeries.svar_fit`](../sig/TIME_SERIES.md#type-svar_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyvecm"></a>`prettyVecm`

```sml
val prettyVecm : int -> unit -> TimeSeries.vecm_fit -> Compiler.pretty
```

`prettyVecm depth args fit` formats [`TimeSeries.vecm_fit`](../sig/TIME_SERIES.md#type-vecm_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettygarch"></a>`prettyGarch`

```sml
val prettyGarch : int -> unit -> TimeSeries.garch_fit -> Compiler.pretty
```

`prettyGarch depth args fit` formats [`TimeSeries.garch_fit`](../sig/TIME_SERIES.md#type-garch_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettydccgarch"></a>`prettyDccGarch`

```sml
val prettyDccGarch : int -> unit -> TimeSeries.dcc_garch_fit -> Compiler.pretty
```

`prettyDccGarch depth args fit` formats [`TimeSeries.dcc_garch_fit`](../sig/TIME_SERIES.md#type-dcc_garch_fit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettybayesmodel"></a>`prettyBayesModel`

```sml
val prettyBayesModel : int -> unit -> BayesModel.t -> Compiler.pretty
```

`prettyBayesModel depth args model` formats [`BayesModel.t`](../sig/BAYES_MODEL.md#type-t) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` re-installs all [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for `lib/stats`.

---

<sub>Generated by runedoc from lib/stats/stats\_repl\_sig.sml; do not edit.</sub>
