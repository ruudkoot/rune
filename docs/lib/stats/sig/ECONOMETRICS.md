# signature ECONOMETRICS

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ECONOMETRICS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 54 of 54 entries documented |
| Tests | not listed |
| Source | [lib/stats/econometrics\_sig.sml](../../../../lib/stats/econometrics_sig.sml) |

## Synopsis

```sml
signature ECONOMETRICS
structure Econometrics :> ECONOMETRICS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Econometrics`](../str/Econometrics.md) | Instrumental-variables estimation (2SLS, LIML, Fuller, 2-step/iterated/CUE GMM, weak-IV &amp; overidentification diagnostics), SUR/3SLS systems, and panel models (multi-way FE, Swamy-Arora/Nerlove RE, FD, Between, Arellano-Bond). | [lib/stats/econometrics.sml](../../../../lib/stats/econometrics.sml) |

Instrumental-variables estimation (2SLS, LIML, Fuller, 2-step/iterated/CUE
GMM, weak-IV &amp; overidentification diagnostics), SUR/3SLS systems, and panel
models (multi-way FE, Swamy-Arora/Nerlove RE, FD, Between, Arellano-Bond).

## Contents

[Instrumental Variables &amp; GMM](#instrumental-variables--gmm) &middot;
[Systems of Equations (SUR &amp; 3SLS)](#systems-of-equations-sur--3sls) &middot;
[Static &amp; Dynamic Panel Econometrics](#static--dynamic-panel-econometrics)

## Interface

<pre>
signature ECONOMETRICS =
sig
  datatype <a href="#type-gmm_mode">gmm_mode</a> =
      <a href="#con-gmmtwostep">GmmTwoStep</a>
    | <a href="#con-gmmiterated">GmmIterated</a> of {<a href="#fld-gmmiterated.maxiter">maxIter</a> : int, <a href="#fld-gmmiterated.tol">tol</a> : real}
    | <a href="#con-gmmcue">GmmCue</a>
  datatype <a href="#type-re_method">re_method</a> =
      <a href="#con-reswamyarora">ReSwamyArora</a>
    | <a href="#con-renerlove">ReNerlove</a>
  type <a href="#type-equation_spec">equation_spec</a> = {
    <a href="#fld-equation_spec.y">y</a> : Tensor.f64,
    <a href="#fld-equation_spec.x">x</a> : Tensor.f64,
    <a href="#fld-equation_spec.featurenames">featureNames</a> : string vector option
  }
  type <a href="#type-iv_fit">iv_fit</a>
  type <a href="#type-system_fit">system_fit</a>
  type <a href="#type-panel_fit">panel_fit</a>
  type <a href="#type-ab_fit">ab_fit</a>
  val <a href="#val-fitiv2sls">fitIv2sls</a> : {
    <a href="#fld-fitiv2sls.y">y</a> : Tensor.f64,
    <a href="#fld-fitiv2sls.xexog">xExog</a> : Tensor.f64 option,
    <a href="#fld-fitiv2sls.xendog">xEndog</a> : Tensor.f64,
    <a href="#fld-fitiv2sls.zexcl">zExcl</a> : Tensor.f64,
    <a href="#fld-fitiv2sls.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-fitiv2sls.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitiv2sls.covtype">covType</a> : Regression.cov_type,
    <a href="#fld-fitiv2sls.alpha">alpha</a> : real
  } -&gt; iv_fit
  val <a href="#val-fitliml">fitLiml</a> : {
    <a href="#fld-fitliml.y">y</a> : Tensor.f64,
    <a href="#fld-fitliml.xexog">xExog</a> : Tensor.f64 option,
    <a href="#fld-fitliml.xendog">xEndog</a> : Tensor.f64,
    <a href="#fld-fitliml.zexcl">zExcl</a> : Tensor.f64,
    <a href="#fld-fitliml.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-fitliml.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitliml.covtype">covType</a> : Regression.cov_type,
    <a href="#fld-fitliml.alpha">alpha</a> : real
  } -&gt; iv_fit
  val <a href="#val-fitfuller">fitFuller</a> : {
    <a href="#fld-fitfuller.y">y</a> : Tensor.f64,
    <a href="#fld-fitfuller.xexog">xExog</a> : Tensor.f64 option,
    <a href="#fld-fitfuller.xendog">xEndog</a> : Tensor.f64,
    <a href="#fld-fitfuller.zexcl">zExcl</a> : Tensor.f64,
    <a href="#fld-fitfuller.fulleralpha">fullerAlpha</a> : real,
    <a href="#fld-fitfuller.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-fitfuller.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitfuller.covtype">covType</a> : Regression.cov_type,
    <a href="#fld-fitfuller.alpha">alpha</a> : real
  } -&gt; iv_fit
  val <a href="#val-fitgmm">fitGmm</a> : {
    <a href="#fld-fitgmm.mode">mode</a> : gmm_mode,
    <a href="#fld-fitgmm.y">y</a> : Tensor.f64,
    <a href="#fld-fitgmm.xexog">xExog</a> : Tensor.f64 option,
    <a href="#fld-fitgmm.xendog">xEndog</a> : Tensor.f64,
    <a href="#fld-fitgmm.zexcl">zExcl</a> : Tensor.f64,
    <a href="#fld-fitgmm.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-fitgmm.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitgmm.covtype">covType</a> : Regression.cov_type,
    <a href="#fld-fitgmm.alpha">alpha</a> : real
  } -&gt; iv_fit
  val <a href="#val-withivcovtype">withIvCovType</a> : Regression.cov_type -&gt; iv_fit -&gt; iv_fit
  val <a href="#val-weakivdiagnostics">weakIvDiagnostics</a> : iv_fit -&gt; {
    <a href="#fld-weakivdiagnostics.firststagef">firstStageF</a> : RealVector.vector,
    <a href="#fld-weakivdiagnostics.firststagepvalues">firstStagePValues</a> : RealVector.vector,
    <a href="#fld-weakivdiagnostics.craggdonaldf">craggDonaldF</a> : real,
    <a href="#fld-weakivdiagnostics.kleibergenpaapf">kleibergenPaapF</a> : real
  }
  val <a href="#val-hansenj">hansenJ</a> : iv_fit -&gt; {<a href="#fld-hansenj.stat">stat</a> : real, <a href="#fld-hansenj.df">df</a> : int, <a href="#fld-hansenj.pvalue">pValue</a> : real}
  val <a href="#val-hausmantest">hausmanTest</a> : iv_fit -&gt; {<a href="#fld-hausmantest.stat">stat</a> : real, <a href="#fld-hausmantest.df">df</a> : int, <a href="#fld-hausmantest.pvalue">pValue</a> : real}
  val <a href="#val-coeftable">coefTable</a> : iv_fit -&gt; Regression.coef_row vector
  val <a href="#val-params">params</a> : iv_fit -&gt; Tensor.f64
  val <a href="#val-covparams">covParams</a> : iv_fit -&gt; Tensor.f64
  val <a href="#val-fittedvalues">fittedValues</a> : iv_fit -&gt; Tensor.f64
  val <a href="#val-residuals">residuals</a> : iv_fit -&gt; Tensor.f64
  val <a href="#val-summary">summary</a> : iv_fit -&gt; {
    <a href="#fld-summary.method">method</a> : string,
    <a href="#fld-summary.n">n</a> : int,
    <a href="#fld-summary.rank">rank</a> : int,
    <a href="#fld-summary.ninstruments">nInstruments</a> : int,
    <a href="#fld-summary.dfresid">dfResid</a> : int,
    <a href="#fld-summary.kclass">kClass</a> : real option,
    <a href="#fld-summary.rsquared">rSquared</a> : real,
    <a href="#fld-summary.adjrsquared">adjRSquared</a> : real,
    <a href="#fld-summary.fstat">fStat</a> : real,
    <a href="#fld-summary.fpvalue">fPValue</a> : real,
    <a href="#fld-summary.sigma">sigma</a> : real
  }
  val <a href="#val-predict">predict</a> : iv_fit -&gt; Tensor.f64 -&gt; {<a href="#fld-predict.mean">mean</a> : Tensor.f64, <a href="#fld-predict.se">se</a> : Tensor.f64}
  val <a href="#val-fitsur">fitSur</a> : {
    <a href="#fld-fitsur.equations">equations</a> : equation_spec list,
    <a href="#fld-fitsur.iterated">iterated</a> : bool,
    <a href="#fld-fitsur.maxiter">maxIter</a> : int,
    <a href="#fld-fitsur.tol">tol</a> : real,
    <a href="#fld-fitsur.alpha">alpha</a> : real
  } -&gt; system_fit
  val <a href="#val-fitthreesls">fitThreeSls</a> : {
    <a href="#fld-fitthreesls.equations">equations</a> : equation_spec list,
    <a href="#fld-fitthreesls.instruments">instruments</a> : Tensor.f64,
    <a href="#fld-fitthreesls.iterated">iterated</a> : bool,
    <a href="#fld-fitthreesls.maxiter">maxIter</a> : int,
    <a href="#fld-fitthreesls.tol">tol</a> : real,
    <a href="#fld-fitthreesls.alpha">alpha</a> : real
  } -&gt; system_fit
  val <a href="#val-systemcoeftable">systemCoefTable</a> : system_fit -&gt; Regression.coef_row vector
  val <a href="#val-systemequationcoeftable">systemEquationCoefTable</a> : int -&gt; system_fit -&gt; Regression.coef_row vector
  val <a href="#val-systemparams">systemParams</a> : system_fit -&gt; Tensor.f64
  val <a href="#val-systemcovparams">systemCovParams</a> : system_fit -&gt; Tensor.f64
  val <a href="#val-systemresidualcov">systemResidualCov</a> : system_fit -&gt; Tensor.f64
  val <a href="#val-systemfittedvalues">systemFittedValues</a> : system_fit -&gt; Tensor.f64 vector
  val <a href="#val-systemresiduals">systemResiduals</a> : system_fit -&gt; Tensor.f64 vector
  val <a href="#val-systemsummary">systemSummary</a> : system_fit -&gt; {
    <a href="#fld-systemsummary.method">method</a> : string,
    <a href="#fld-systemsummary.n">n</a> : int,
    <a href="#fld-systemsummary.nequations">nEquations</a> : int,
    <a href="#fld-systemsummary.dfresid">dfResid</a> : int,
    <a href="#fld-systemsummary.systemrsquared">systemRSquared</a> : real,
    <a href="#fld-systemsummary.bpstat">bpStat</a> : real,
    <a href="#fld-systemsummary.bpdf">bpDf</a> : int,
    <a href="#fld-systemsummary.bppvalue">bpPValue</a> : real,
    <a href="#fld-systemsummary.iterations">iterations</a> : int,
    <a href="#fld-systemsummary.converged">converged</a> : bool
  }
  val <a href="#val-systempredict">systemPredict</a> : int -&gt; system_fit -&gt; Tensor.f64 -&gt; {<a href="#fld-systempredict.mean">mean</a> : Tensor.f64, <a href="#fld-systempredict.se">se</a> : Tensor.f64}
  val <a href="#val-fitpanelfe">fitPanelFe</a> : {
    <a href="#fld-fitpanelfe.y">y</a> : Tensor.f64,
    <a href="#fld-fitpanelfe.x">x</a> : Tensor.f64,
    <a href="#fld-fitpanelfe.feids">feIds</a> : Tensor.i64 vector,
    <a href="#fld-fitpanelfe.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-fitpanelfe.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitpanelfe.covtype">covType</a> : Regression.cov_type,
    <a href="#fld-fitpanelfe.alpha">alpha</a> : real,
    <a href="#fld-fitpanelfe.maxiter">maxIter</a> : int,
    <a href="#fld-fitpanelfe.tol">tol</a> : real
  } -&gt; panel_fit
  val <a href="#val-fitpanelre">fitPanelRe</a> : {
    <a href="#fld-fitpanelre.y">y</a> : Tensor.f64,
    <a href="#fld-fitpanelre.x">x</a> : Tensor.f64,
    <a href="#fld-fitpanelre.entityids">entityIds</a> : Tensor.i64,
    <a href="#fld-fitpanelre.method">method</a> : re_method,
    <a href="#fld-fitpanelre.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitpanelre.covtype">covType</a> : Regression.cov_type,
    <a href="#fld-fitpanelre.alpha">alpha</a> : real
  } -&gt; panel_fit
  val <a href="#val-fitpanelfd">fitPanelFd</a> : {
    <a href="#fld-fitpanelfd.y">y</a> : Tensor.f64,
    <a href="#fld-fitpanelfd.x">x</a> : Tensor.f64,
    <a href="#fld-fitpanelfd.entityids">entityIds</a> : Tensor.i64,
    <a href="#fld-fitpanelfd.timeids">timeIds</a> : Tensor.i64,
    <a href="#fld-fitpanelfd.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitpanelfd.covtype">covType</a> : Regression.cov_type,
    <a href="#fld-fitpanelfd.alpha">alpha</a> : real
  } -&gt; panel_fit
  val <a href="#val-fitpanelbetween">fitPanelBetween</a> : {
    <a href="#fld-fitpanelbetween.y">y</a> : Tensor.f64,
    <a href="#fld-fitpanelbetween.x">x</a> : Tensor.f64,
    <a href="#fld-fitpanelbetween.entityids">entityIds</a> : Tensor.i64,
    <a href="#fld-fitpanelbetween.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitpanelbetween.covtype">covType</a> : Regression.cov_type,
    <a href="#fld-fitpanelbetween.alpha">alpha</a> : real
  } -&gt; panel_fit
  val <a href="#val-withpanelcovtype">withPanelCovType</a> : Regression.cov_type -&gt; panel_fit -&gt; panel_fit
  val <a href="#val-panelcoeftable">panelCoefTable</a> : panel_fit -&gt; Regression.coef_row vector
  val <a href="#val-panelparams">panelParams</a> : panel_fit -&gt; Tensor.f64
  val <a href="#val-panelcovparams">panelCovParams</a> : panel_fit -&gt; Tensor.f64
  val <a href="#val-panelfittedvalues">panelFittedValues</a> : panel_fit -&gt; Tensor.f64
  val <a href="#val-panelresiduals">panelResiduals</a> : panel_fit -&gt; Tensor.f64
  val <a href="#val-panelfixedeffects">panelFixedEffects</a> : panel_fit -&gt; Tensor.f64 vector
  val <a href="#val-panelsummary">panelSummary</a> : panel_fit -&gt; {
    <a href="#fld-panelsummary.method">method</a> : string,
    <a href="#fld-panelsummary.n">n</a> : int,
    <a href="#fld-panelsummary.nentities">nEntities</a> : int,
    <a href="#fld-panelsummary.rank">rank</a> : int,
    <a href="#fld-panelsummary.dfabsorbed">dfAbsorbed</a> : int,
    <a href="#fld-panelsummary.dfresid">dfResid</a> : int,
    <a href="#fld-panelsummary.rsquared">rSquared</a> : real,
    <a href="#fld-panelsummary.rsquaredwithin">rSquaredWithin</a> : real,
    <a href="#fld-panelsummary.fstat">fStat</a> : real,
    <a href="#fld-panelsummary.fpvalue">fPValue</a> : real,
    <a href="#fld-panelsummary.sigma">sigma</a> : real,
    <a href="#fld-panelsummary.sigmau">sigmaU</a> : real option,
    <a href="#fld-panelsummary.sigmaa">sigmaA</a> : real option,
    <a href="#fld-panelsummary.rho">rho</a> : real option
  }
  val <a href="#val-panelpredict">panelPredict</a> : panel_fit -&gt; Tensor.f64 -&gt; {<a href="#fld-panelpredict.mean">mean</a> : Tensor.f64, <a href="#fld-panelpredict.se">se</a> : Tensor.f64}
  val <a href="#val-mundlaktest">mundlakTest</a> : {
    <a href="#fld-mundlaktest.y">y</a> : Tensor.f64,
    <a href="#fld-mundlaktest.x">x</a> : Tensor.f64,
    <a href="#fld-mundlaktest.entityids">entityIds</a> : Tensor.i64,
    <a href="#fld-mundlaktest.covtype">covType</a> : Regression.cov_type
  } -&gt; {stat : real, df : int, pValue : real}
  val <a href="#val-hausmanfere">hausmanFeRe</a> : panel_fit * panel_fit -&gt; {<a href="#fld-hausmanfere.stat">stat</a> : real, <a href="#fld-hausmanfere.df">df</a> : int, <a href="#fld-hausmanfere.pvalue">pValue</a> : real}
  val <a href="#val-fitarellanobond">fitArellanoBond</a> : {
    <a href="#fld-fitarellanobond.y">y</a> : Tensor.f64,
    <a href="#fld-fitarellanobond.xexog">xExog</a> : Tensor.f64 option,
    <a href="#fld-fitarellanobond.entityids">entityIds</a> : Tensor.i64,
    <a href="#fld-fitarellanobond.timeids">timeIds</a> : Tensor.i64,
    <a href="#fld-fitarellanobond.arlags">arLags</a> : int,
    <a href="#fld-fitarellanobond.maxinstrlags">maxInstrLags</a> : int option,
    <a href="#fld-fitarellanobond.collapse">collapse</a> : bool,
    <a href="#fld-fitarellanobond.twostep">twoStep</a> : bool,
    <a href="#fld-fitarellanobond.alpha">alpha</a> : real
  } -&gt; ab_fit
  val <a href="#val-abcoeftable">abCoefTable</a> : ab_fit -&gt; Regression.coef_row vector
  val <a href="#val-abparams">abParams</a> : ab_fit -&gt; Tensor.f64
  val <a href="#val-abcovparams">abCovParams</a> : ab_fit -&gt; Tensor.f64
  val <a href="#val-absummary">abSummary</a> : ab_fit -&gt; {
    <a href="#fld-absummary.nobs">nObs</a> : int,
    <a href="#fld-absummary.nentities">nEntities</a> : int,
    <a href="#fld-absummary.ninstruments">nInstruments</a> : int,
    <a href="#fld-absummary.arlags">arLags</a> : int,
    <a href="#fld-absummary.twostep">twoStep</a> : bool,
    <a href="#fld-absummary.sigma">sigma</a> : real
  }
  val <a href="#val-abdiagnostics">abDiagnostics</a> : ab_fit -&gt; {
    <a href="#fld-abdiagnostics.hansen">hansen</a> : {stat : real, df : int, pValue : real},
    <a href="#fld-abdiagnostics.ar1">ar1</a> : {zStat : real, pValue : real},
    <a href="#fld-abdiagnostics.ar2">ar2</a> : {zStat : real, pValue : real}
  }
end
</pre>

### <a name="type-gmm_mode"></a>`gmm_mode`

```sml
datatype gmm_mode =
    GmmTwoStep
  | GmmIterated of {maxIter : int, tol : real}
  | GmmCue
```

GMM estimator variant for linear instrumental-variables models.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gmmtwostep"></a>`GmmTwoStep` |  | Two-step optimal GMM using first-step 2SLS residuals. |
| <a name="con-gmmiterated"></a>`GmmIterated` | `{maxIter : int, tol : real}` | Iterated GMM updating weighting matrix until convergence. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gmmiterated.maxiter"></a>`maxIter` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gmmiterated.tol"></a>`tol` | `real` |  |
| <a name="con-gmmcue"></a>`GmmCue` |  | Hansen-Heaton-Yaron continuous-updating GMM estimator. |

### <a name="type-re_method"></a>`re_method`

```sml
datatype re_method =
    ReSwamyArora
  | ReNerlove
```

Variance-component estimator for random-effects panel models ([`fitPanelRe`](#val-fitpanelre)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-reswamyarora"></a>`ReSwamyArora` |  | Swamy-Arora (1971) / Baltagi-Chang unbalanced variance components. |
| <a name="con-renerlove"></a>`ReNerlove` |  | Nerlove (1971) variance components from within-entity fixed effects. |

### <a name="type-equation_spec"></a>`equation_spec`

```sml
type equation_spec = {
  y : Tensor.f64,
  x : Tensor.f64,
  featureNames : string vector option
}
```

Single equation specification (`y`, `x`, and optional feature names) for SUR and 3SLS systems.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-equation_spec.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-equation_spec.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-equation_spec.featurenames"></a>`featureNames` | `string vector option` |  |

### <a name="type-iv_fit"></a>`iv_fit`

```sml
type iv_fit
```

Fitted instrumental-variables model (`2SLS`, `LIML`, `Fuller`, or `GMM`).

### <a name="type-system_fit"></a>`system_fit`

```sml
type system_fit
```

Fitted multi-equation system (`SUR` or `3SLS`).

### <a name="type-panel_fit"></a>`panel_fit`

```sml
type panel_fit
```

Fitted static panel model (`FE`, `RE`, `FD`, or `Between`).

### <a name="type-ab_fit"></a>`ab_fit`

```sml
type ab_fit
```

Fitted Arellano-Bond dynamic panel GMM model.

## Instrumental Variables &amp; GMM

### <a name="val-fitiv2sls"></a>`fitIv2sls`

```sml
val fitIv2sls : {
  y : Tensor.f64,
  xExog : Tensor.f64 option,
  xEndog : Tensor.f64,
  zExcl : Tensor.f64,
  weights : Tensor.f64 option,
  featureNames : string vector option,
  covType : Regression.cov_type,
  alpha : real
} -> iv_fit
```

`fitIv2sls spec` fits two-stage least squares regression of `y` on `[xExog, xEndog]` using `[xExog, zExcl]` as instruments.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, shape mismatch, failed order condition, or invalid options.

**Example** `let val y = Tensor.fromRealVector ([4], RealVector.fromList [1.0, 2.0, 3.0, 4.0]) val xe = Tensor.fromRealVector ([4, 1], RealVector.fromList [1.0, 1.0, 1.0, 1.0]) val xd = Tensor.fromRealVector ([4, 1], RealVector.fromList [0.0, 1.0, 2.0, 3.0]) val z = Tensor.fromRealVector ([4, 1], RealVector.fromList [0.0, 1.0, 2.0, 3.0]) val fit = fitIv2sls {y = y, xExog = SOME xe, xEndog = xd, zExcl = z, weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05} in Real.abs (Tensor.get (params fit, [1]) - 1.0) < 1.0e~10 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitiv2sls.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitiv2sls.xexog"></a>`xExog` | `Tensor.f64 option` |  |
| <a name="fld-fitiv2sls.xendog"></a>`xEndog` | `Tensor.f64` |  |
| <a name="fld-fitiv2sls.zexcl"></a>`zExcl` | `Tensor.f64` |  |
| <a name="fld-fitiv2sls.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-fitiv2sls.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitiv2sls.covtype"></a>`covType` | `Regression.cov_type` |  |
| <a name="fld-fitiv2sls.alpha"></a>`alpha` | `real` |  |

### <a name="val-fitliml"></a>`fitLiml`

```sml
val fitLiml : {
  y : Tensor.f64,
  xExog : Tensor.f64 option,
  xEndog : Tensor.f64,
  zExcl : Tensor.f64,
  weights : Tensor.f64 option,
  featureNames : string vector option,
  covType : Regression.cov_type,
  alpha : real
} -> iv_fit
```

`fitLiml spec` fits Limited Information Maximum Likelihood via generalized symmetric eigendecomposition ([`Lapack.eighGen`](../../tensor/sig/LAPACK.md#val-eighgen)).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, shape mismatch, failed order condition, or singular system.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitliml.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitliml.xexog"></a>`xExog` | `Tensor.f64 option` |  |
| <a name="fld-fitliml.xendog"></a>`xEndog` | `Tensor.f64` |  |
| <a name="fld-fitliml.zexcl"></a>`zExcl` | `Tensor.f64` |  |
| <a name="fld-fitliml.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-fitliml.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitliml.covtype"></a>`covType` | `Regression.cov_type` |  |
| <a name="fld-fitliml.alpha"></a>`alpha` | `real` |  |

### <a name="val-fitfuller"></a>`fitFuller`

```sml
val fitFuller : {
  y : Tensor.f64,
  xExog : Tensor.f64 option,
  xEndog : Tensor.f64,
  zExcl : Tensor.f64,
  fullerAlpha : real,
  weights : Tensor.f64 option,
  featureNames : string vector option,
  covType : Regression.cov_type,
  alpha : real
} -> iv_fit
```

`fitFuller spec` fits Fuller's modified LIML with `k = kLiml - fullerAlpha / (n - L)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on negative `fullerAlpha`, insufficient residual degrees of freedom, or invalid inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitfuller.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitfuller.xexog"></a>`xExog` | `Tensor.f64 option` |  |
| <a name="fld-fitfuller.xendog"></a>`xEndog` | `Tensor.f64` |  |
| <a name="fld-fitfuller.zexcl"></a>`zExcl` | `Tensor.f64` |  |
| <a name="fld-fitfuller.fulleralpha"></a>`fullerAlpha` | `real` |  |
| <a name="fld-fitfuller.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-fitfuller.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitfuller.covtype"></a>`covType` | `Regression.cov_type` |  |
| <a name="fld-fitfuller.alpha"></a>`alpha` | `real` |  |

### <a name="val-fitgmm"></a>`fitGmm`

```sml
val fitGmm : {
  mode : gmm_mode,
  y : Tensor.f64,
  xExog : Tensor.f64 option,
  xEndog : Tensor.f64,
  zExcl : Tensor.f64,
  weights : Tensor.f64 option,
  featureNames : string vector option,
  covType : Regression.cov_type,
  alpha : real
} -> iv_fit
```

`fitGmm spec` fits two-step, iterated, or continuous-updating (CUE) linear IV-GMM using `covType` moment covariance.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid configuration, non-finite/empty inputs, failed order condition, or convergence failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitgmm.mode"></a>`mode` | `gmm_mode` |  |
| <a name="fld-fitgmm.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitgmm.xexog"></a>`xExog` | `Tensor.f64 option` |  |
| <a name="fld-fitgmm.xendog"></a>`xEndog` | `Tensor.f64` |  |
| <a name="fld-fitgmm.zexcl"></a>`zExcl` | `Tensor.f64` |  |
| <a name="fld-fitgmm.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-fitgmm.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitgmm.covtype"></a>`covType` | `Regression.cov_type` |  |
| <a name="fld-fitgmm.alpha"></a>`alpha` | `real` |  |

### <a name="val-withivcovtype"></a>`withIvCovType`

```sml
val withIvCovType : Regression.cov_type -> iv_fit -> iv_fit
```

`withIvCovType cov fit` recomputes the parameter covariance and inference table of `fit` using `cov`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `cov` has mismatched cluster/time dimensions or invalid HAC parameters.

### <a name="val-weakivdiagnostics"></a>`weakIvDiagnostics`

```sml
val weakIvDiagnostics : iv_fit -> {
  firstStageF : RealVector.vector,
  firstStagePValues : RealVector.vector,
  craggDonaldF : real,
  kleibergenPaapF : real
}
```

`weakIvDiagnostics fit` computes per-endogenous first-stage F-statistics, Cragg-Donald F, and Kleibergen-Paap rk Wald F.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if residual degrees of freedom are insufficient or first-stage covariances are singular.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weakivdiagnostics.firststagef"></a>`firstStageF` | `RealVector.vector` |  |
| <a name="fld-weakivdiagnostics.firststagepvalues"></a>`firstStagePValues` | `RealVector.vector` |  |
| <a name="fld-weakivdiagnostics.craggdonaldf"></a>`craggDonaldF` | `real` |  |
| <a name="fld-weakivdiagnostics.kleibergenpaapf"></a>`kleibergenPaapF` | `real` |  |

### <a name="val-hansenj"></a>`hansenJ`

```sml
val hansenJ : iv_fit -> {stat : real, df : int, pValue : real}
```

`hansenJ fit` computes the Sargan / Hansen J overidentification test statistic and chi-square p-value.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if moment covariance inversion fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hansenj.stat"></a>`stat` | `real` |  |
| <a name="fld-hansenj.df"></a>`df` | `int` |  |
| <a name="fld-hansenj.pvalue"></a>`pValue` | `real` |  |

### <a name="val-hausmantest"></a>`hausmanTest`

```sml
val hausmanTest : iv_fit -> {stat : real, df : int, pValue : real}
```

`hausmanTest fit` runs the Durbin-Wu-Hausman regression-based endogeneity test on `xEndog`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if residual degrees of freedom are insufficient or covariance is singular.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hausmantest.stat"></a>`stat` | `real` |  |
| <a name="fld-hausmantest.df"></a>`df` | `int` |  |
| <a name="fld-hausmantest.pvalue"></a>`pValue` | `real` |  |

### <a name="val-coeftable"></a>`coefTable`

```sml
val coefTable : iv_fit -> Regression.coef_row vector
```

`coefTable fit` returns coefficient estimates, standard errors, test statistics, p-values, and CIs for `fit`.

### <a name="val-params"></a>`params`

```sml
val params : iv_fit -> Tensor.f64
```

`params fit` returns the `[p]` parameter estimate tensor (`[xExog, xEndog]` order).

### <a name="val-covparams"></a>`covParams`

```sml
val covParams : iv_fit -> Tensor.f64
```

`covParams fit` returns the `[p, p]` parameter covariance matrix of `fit`.

### <a name="val-fittedvalues"></a>`fittedValues`

```sml
val fittedValues : iv_fit -> Tensor.f64
```

`fittedValues fit` returns the `[n]` vector of fitted values `X * beta`.

### <a name="val-residuals"></a>`residuals`

```sml
val residuals : iv_fit -> Tensor.f64
```

`residuals fit` returns the `[n]` vector of structural residuals `y - X * beta`.

### <a name="val-summary"></a>`summary`

```sml
val summary : iv_fit -> {
  method : string,
  n : int,
  rank : int,
  nInstruments : int,
  dfResid : int,
  kClass : real option,
  rSquared : real,
  adjRSquared : real,
  fStat : real,
  fPValue : real,
  sigma : real
}
```

`summary fit` returns sample size, rank, instrument count, `kClass`, R-squared, F-test, and sigma for `fit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summary.method"></a>`method` | `string` |  |
| <a name="fld-summary.n"></a>`n` | `int` |  |
| <a name="fld-summary.rank"></a>`rank` | `int` |  |
| <a name="fld-summary.ninstruments"></a>`nInstruments` | `int` |  |
| <a name="fld-summary.dfresid"></a>`dfResid` | `int` |  |
| <a name="fld-summary.kclass"></a>`kClass` | `real option` |  |
| <a name="fld-summary.rsquared"></a>`rSquared` | `real` |  |
| <a name="fld-summary.adjrsquared"></a>`adjRSquared` | `real` |  |
| <a name="fld-summary.fstat"></a>`fStat` | `real` |  |
| <a name="fld-summary.fpvalue"></a>`fPValue` | `real` |  |
| <a name="fld-summary.sigma"></a>`sigma` | `real` |  |

### <a name="val-predict"></a>`predict`

```sml
val predict : iv_fit -> Tensor.f64 -> {mean : Tensor.f64, se : Tensor.f64}
```

`predict fit xNew` computes predicted values and standard errors at design matrix `xNew` (`[m, p]`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `xNew` has wrong shape or contains non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-predict.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-predict.se"></a>`se` | `Tensor.f64` |  |

## Systems of Equations (SUR &amp; 3SLS)

### <a name="val-fitsur"></a>`fitSur`

```sml
val fitSur : {
  equations : equation_spec list,
  iterated : bool,
  maxIter : int,
  tol : real,
  alpha : real
} -> system_fit
```

`fitSur spec` fits Zellner's Seemingly Unrelated Regressions (or iterated SUR when `iterated = true`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/mismatched equations, non-finite inputs, singular residual covariance, or failed convergence.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitsur.equations"></a>`equations` | `equation_spec list` |  |
| <a name="fld-fitsur.iterated"></a>`iterated` | `bool` |  |
| <a name="fld-fitsur.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitsur.tol"></a>`tol` | `real` |  |
| <a name="fld-fitsur.alpha"></a>`alpha` | `real` |  |

### <a name="val-fitthreesls"></a>`fitThreeSls`

```sml
val fitThreeSls : {
  equations : equation_spec list,
  instruments : Tensor.f64,
  iterated : bool,
  maxIter : int,
  tol : real,
  alpha : real
} -> system_fit
```

`fitThreeSls spec` fits Three-Stage Least Squares across `equations` using common `instruments`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/mismatched equations, failed order condition, singular covariances, or failed convergence.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitthreesls.equations"></a>`equations` | `equation_spec list` |  |
| <a name="fld-fitthreesls.instruments"></a>`instruments` | `Tensor.f64` |  |
| <a name="fld-fitthreesls.iterated"></a>`iterated` | `bool` |  |
| <a name="fld-fitthreesls.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitthreesls.tol"></a>`tol` | `real` |  |
| <a name="fld-fitthreesls.alpha"></a>`alpha` | `real` |  |

### <a name="val-systemcoeftable"></a>`systemCoefTable`

```sml
val systemCoefTable : system_fit -> Regression.coef_row vector
```

`systemCoefTable fit` returns coefficient inference rows stacked across all equations in `fit`.

### <a name="val-systemequationcoeftable"></a>`systemEquationCoefTable`

```sml
val systemEquationCoefTable : int -> system_fit -> Regression.coef_row vector
```

`systemEquationCoefTable eqIdx fit` returns coefficient inference rows for 0-based equation `eqIdx`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `eqIdx` is out of range.

### <a name="val-systemparams"></a>`systemParams`

```sml
val systemParams : system_fit -> Tensor.f64
```

`systemParams fit` returns the stacked `[sum p_m]` parameter estimate tensor.

### <a name="val-systemcovparams"></a>`systemCovParams`

```sml
val systemCovParams : system_fit -> Tensor.f64
```

`systemCovParams fit` returns the stacked `[sum p_m, sum p_m]` system covariance matrix.

### <a name="val-systemresidualcov"></a>`systemResidualCov`

```sml
val systemResidualCov : system_fit -> Tensor.f64
```

`systemResidualCov fit` returns the `[M, M]` cross-equation disturbance covariance matrix.

### <a name="val-systemfittedvalues"></a>`systemFittedValues`

```sml
val systemFittedValues : system_fit -> Tensor.f64 vector
```

`systemFittedValues fit` returns a vector of `[n]` fitted vectors, one per equation.

### <a name="val-systemresiduals"></a>`systemResiduals`

```sml
val systemResiduals : system_fit -> Tensor.f64 vector
```

`systemResiduals fit` returns a vector of `[n]` residual vectors, one per equation.

### <a name="val-systemsummary"></a>`systemSummary`

```sml
val systemSummary : system_fit -> {
  method : string,
  n : int,
  nEquations : int,
  dfResid : int,
  systemRSquared : real,
  bpStat : real,
  bpDf : int,
  bpPValue : real,
  iterations : int,
  converged : bool
}
```

`systemSummary fit` returns equation count, sample size, system McElroy R-squared, Breusch-Pagan test, and iteration status.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-systemsummary.method"></a>`method` | `string` |  |
| <a name="fld-systemsummary.n"></a>`n` | `int` |  |
| <a name="fld-systemsummary.nequations"></a>`nEquations` | `int` |  |
| <a name="fld-systemsummary.dfresid"></a>`dfResid` | `int` |  |
| <a name="fld-systemsummary.systemrsquared"></a>`systemRSquared` | `real` |  |
| <a name="fld-systemsummary.bpstat"></a>`bpStat` | `real` |  |
| <a name="fld-systemsummary.bpdf"></a>`bpDf` | `int` |  |
| <a name="fld-systemsummary.bppvalue"></a>`bpPValue` | `real` |  |
| <a name="fld-systemsummary.iterations"></a>`iterations` | `int` |  |
| <a name="fld-systemsummary.converged"></a>`converged` | `bool` |  |

### <a name="val-systempredict"></a>`systemPredict`

```sml
val systemPredict : int -> system_fit -> Tensor.f64 -> {mean : Tensor.f64, se : Tensor.f64}
```

`systemPredict eqIdx fit xNew` computes predicted values and standard errors for equation `eqIdx` at `xNew`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `eqIdx` is out of bounds or `xNew` has wrong shape or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-systempredict.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-systempredict.se"></a>`se` | `Tensor.f64` |  |

## Static &amp; Dynamic Panel Econometrics

### <a name="val-fitpanelfe"></a>`fitPanelFe`

```sml
val fitPanelFe : {
  y : Tensor.f64,
  x : Tensor.f64,
  feIds : Tensor.i64 vector,
  weights : Tensor.f64 option,
  featureNames : string vector option,
  covType : Regression.cov_type,
  alpha : real,
  maxIter : int,
  tol : real
} -> panel_fit
```

`fitPanelFe spec` fits 1-way or multi-way high-dimensional fixed effects via Correia symmetric Kaczmarz projections.

Absorbed fixed-effect degrees of freedom are computed via connected-component graph counting across `feIds`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, shape mismatch, invalid weights/FE factors, or convergence failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitpanelfe.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitpanelfe.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitpanelfe.feids"></a>`feIds` | `Tensor.i64 vector` |  |
| <a name="fld-fitpanelfe.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-fitpanelfe.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitpanelfe.covtype"></a>`covType` | `Regression.cov_type` |  |
| <a name="fld-fitpanelfe.alpha"></a>`alpha` | `real` |  |
| <a name="fld-fitpanelfe.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitpanelfe.tol"></a>`tol` | `real` |  |

### <a name="val-fitpanelre"></a>`fitPanelRe`

```sml
val fitPanelRe : {
  y : Tensor.f64,
  x : Tensor.f64,
  entityIds : Tensor.i64,
  method : re_method,
  featureNames : string vector option,
  covType : Regression.cov_type,
  alpha : real
} -> panel_fit
```

`fitPanelRe spec` fits a one-way random-effects panel model using Swamy-Arora or Nerlove variance components.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, shape mismatch, single-group panel, or invalid `covType`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitpanelre.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitpanelre.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitpanelre.entityids"></a>`entityIds` | `Tensor.i64` |  |
| <a name="fld-fitpanelre.method"></a>`method` | `re_method` |  |
| <a name="fld-fitpanelre.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitpanelre.covtype"></a>`covType` | `Regression.cov_type` |  |
| <a name="fld-fitpanelre.alpha"></a>`alpha` | `real` |  |

### <a name="val-fitpanelfd"></a>`fitPanelFd`

```sml
val fitPanelFd : {
  y : Tensor.f64,
  x : Tensor.f64,
  entityIds : Tensor.i64,
  timeIds : Tensor.i64,
  featureNames : string vector option,
  covType : Regression.cov_type,
  alpha : real
} -> panel_fit
```

`fitPanelFd spec` fits a first-difference panel regression sorted by `(entityIds, timeIds)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, duplicate `(entity, time)` observations, or insufficient differences.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitpanelfd.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitpanelfd.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitpanelfd.entityids"></a>`entityIds` | `Tensor.i64` |  |
| <a name="fld-fitpanelfd.timeids"></a>`timeIds` | `Tensor.i64` |  |
| <a name="fld-fitpanelfd.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitpanelfd.covtype"></a>`covType` | `Regression.cov_type` |  |
| <a name="fld-fitpanelfd.alpha"></a>`alpha` | `real` |  |

### <a name="val-fitpanelbetween"></a>`fitPanelBetween`

```sml
val fitPanelBetween : {
  y : Tensor.f64,
  x : Tensor.f64,
  entityIds : Tensor.i64,
  featureNames : string vector option,
  covType : Regression.cov_type,
  alpha : real
} -> panel_fit
```

`fitPanelBetween spec` fits the between-entity OLS regression on entity-level group means.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, shape mismatch, or insufficient entities.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitpanelbetween.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitpanelbetween.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitpanelbetween.entityids"></a>`entityIds` | `Tensor.i64` |  |
| <a name="fld-fitpanelbetween.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitpanelbetween.covtype"></a>`covType` | `Regression.cov_type` |  |
| <a name="fld-fitpanelbetween.alpha"></a>`alpha` | `real` |  |

### <a name="val-withpanelcovtype"></a>`withPanelCovType`

```sml
val withPanelCovType : Regression.cov_type -> panel_fit -> panel_fit
```

`withPanelCovType cov fit` recomputes parameter covariance and inference rows of `fit` using `cov`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `cov` has mismatched cluster/time dimensions or invalid HAC parameters.

### <a name="val-panelcoeftable"></a>`panelCoefTable`

```sml
val panelCoefTable : panel_fit -> Regression.coef_row vector
```

`panelCoefTable fit` returns coefficient estimates, SEs, test statistics, p-values, and CIs for `fit`.

### <a name="val-panelparams"></a>`panelParams`

```sml
val panelParams : panel_fit -> Tensor.f64
```

`panelParams fit` returns the `[p]` slope parameter estimate tensor (`0.0` for absorbed/aliased columns).

### <a name="val-panelcovparams"></a>`panelCovParams`

```sml
val panelCovParams : panel_fit -> Tensor.f64
```

`panelCovParams fit` returns the `[p, p]` parameter covariance matrix of `fit`.

### <a name="val-panelfittedvalues"></a>`panelFittedValues`

```sml
val panelFittedValues : panel_fit -> Tensor.f64
```

`panelFittedValues fit` returns the vector of fitted values (`X * beta` plus FE shifts when present).

### <a name="val-panelresiduals"></a>`panelResiduals`

```sml
val panelResiduals : panel_fit -> Tensor.f64
```

`panelResiduals fit` returns the idiosyncratic or transformed residuals of `fit`.

### <a name="val-panelfixedeffects"></a>`panelFixedEffects`

```sml
val panelFixedEffects : panel_fit -> Tensor.f64 vector
```

`panelFixedEffects fit` returns estimated fixed-effect vectors (one per FE dimension) for [`fitPanelFe`](#val-fitpanelfe), else empty.

### <a name="val-panelsummary"></a>`panelSummary`

```sml
val panelSummary : panel_fit -> {
  method : string,
  n : int,
  nEntities : int,
  rank : int,
  dfAbsorbed : int,
  dfResid : int,
  rSquared : real,
  rSquaredWithin : real,
  fStat : real,
  fPValue : real,
  sigma : real,
  sigmaU : real option,
  sigmaA : real option,
  rho : real option
}
```

`panelSummary fit` returns observations, rank, absorbed df, within/overall R-squared, and variance components.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-panelsummary.method"></a>`method` | `string` |  |
| <a name="fld-panelsummary.n"></a>`n` | `int` |  |
| <a name="fld-panelsummary.nentities"></a>`nEntities` | `int` |  |
| <a name="fld-panelsummary.rank"></a>`rank` | `int` |  |
| <a name="fld-panelsummary.dfabsorbed"></a>`dfAbsorbed` | `int` |  |
| <a name="fld-panelsummary.dfresid"></a>`dfResid` | `int` |  |
| <a name="fld-panelsummary.rsquared"></a>`rSquared` | `real` |  |
| <a name="fld-panelsummary.rsquaredwithin"></a>`rSquaredWithin` | `real` |  |
| <a name="fld-panelsummary.fstat"></a>`fStat` | `real` |  |
| <a name="fld-panelsummary.fpvalue"></a>`fPValue` | `real` |  |
| <a name="fld-panelsummary.sigma"></a>`sigma` | `real` |  |
| <a name="fld-panelsummary.sigmau"></a>`sigmaU` | `real option` |  |
| <a name="fld-panelsummary.sigmaa"></a>`sigmaA` | `real option` |  |
| <a name="fld-panelsummary.rho"></a>`rho` | `real option` |  |

### <a name="val-panelpredict"></a>`panelPredict`

```sml
val panelPredict : panel_fit -> Tensor.f64 -> {mean : Tensor.f64, se : Tensor.f64}
```

`panelPredict fit xNew` computes linear index predictions `xNew * beta` and standard errors.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `xNew` has wrong shape or contains non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-panelpredict.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-panelpredict.se"></a>`se` | `Tensor.f64` |  |

### <a name="val-mundlaktest"></a>`mundlakTest`

```sml
val mundlakTest : {
  y : Tensor.f64,
  x : Tensor.f64,
  entityIds : Tensor.i64,
  covType : Regression.cov_type
} -> {stat : real, df : int, pValue : real}
```

`mundlakTest spec` runs Mundlak's correlated random-effects Wald test on entity means of time-varying covariates.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if no time-varying regressors exist, inputs are invalid, or covariance is singular.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mundlaktest.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-mundlaktest.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-mundlaktest.entityids"></a>`entityIds` | `Tensor.i64` |  |
| <a name="fld-mundlaktest.covtype"></a>`covType` | `Regression.cov_type` |  |

### <a name="val-hausmanfere"></a>`hausmanFeRe`

```sml
val hausmanFeRe : panel_fit * panel_fit -> {stat : real, df : int, pValue : real}
```

`hausmanFeRe (feFit, reFit)` computes the Hausman specification test comparing fixed-effects and random-effects slopes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fits have mismatched dimensions or no common non-aliased time-varying coefficients.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hausmanfere.stat"></a>`stat` | `real` |  |
| <a name="fld-hausmanfere.df"></a>`df` | `int` |  |
| <a name="fld-hausmanfere.pvalue"></a>`pValue` | `real` |  |

### <a name="val-fitarellanobond"></a>`fitArellanoBond`

```sml
val fitArellanoBond : {
  y : Tensor.f64,
  xExog : Tensor.f64 option,
  entityIds : Tensor.i64,
  timeIds : Tensor.i64,
  arLags : int,
  maxInstrLags : int option,
  collapse : bool,
  twoStep : bool,
  alpha : real
} -> ab_fit
```

`fitArellanoBond spec` fits 1-step or 2-step Windmeijer-corrected Arellano-Bond dynamic panel GMM.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `arLags`/`maxInstrLags`, duplicate panel keys, insufficient lags, or singular matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitarellanobond.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitarellanobond.xexog"></a>`xExog` | `Tensor.f64 option` |  |
| <a name="fld-fitarellanobond.entityids"></a>`entityIds` | `Tensor.i64` |  |
| <a name="fld-fitarellanobond.timeids"></a>`timeIds` | `Tensor.i64` |  |
| <a name="fld-fitarellanobond.arlags"></a>`arLags` | `int` |  |
| <a name="fld-fitarellanobond.maxinstrlags"></a>`maxInstrLags` | `int option` |  |
| <a name="fld-fitarellanobond.collapse"></a>`collapse` | `bool` |  |
| <a name="fld-fitarellanobond.twostep"></a>`twoStep` | `bool` |  |
| <a name="fld-fitarellanobond.alpha"></a>`alpha` | `real` |  |

### <a name="val-abcoeftable"></a>`abCoefTable`

```sml
val abCoefTable : ab_fit -> Regression.coef_row vector
```

`abCoefTable fit` returns dynamic lag and exogenous coefficient rows with Windmeijer-corrected SEs when `twoStep = true`.

### <a name="val-abparams"></a>`abParams`

```sml
val abParams : ab_fit -> Tensor.f64
```

`abParams fit` returns the `[p]` dynamic panel parameter vector (`y_L1 .. y_Lp` followed by `xExog`).

### <a name="val-abcovparams"></a>`abCovParams`

```sml
val abCovParams : ab_fit -> Tensor.f64
```

`abCovParams fit` returns the `[p, p]` dynamic panel parameter covariance matrix.

### <a name="val-absummary"></a>`abSummary`

```sml
val abSummary : ab_fit -> {
  nObs : int,
  nEntities : int,
  nInstruments : int,
  arLags : int,
  twoStep : bool,
  sigma : real
}
```

`abSummary fit` returns differenced sample size, entity count, instrument count, and step mode.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-absummary.nobs"></a>`nObs` | `int` |  |
| <a name="fld-absummary.nentities"></a>`nEntities` | `int` |  |
| <a name="fld-absummary.ninstruments"></a>`nInstruments` | `int` |  |
| <a name="fld-absummary.arlags"></a>`arLags` | `int` |  |
| <a name="fld-absummary.twostep"></a>`twoStep` | `bool` |  |
| <a name="fld-absummary.sigma"></a>`sigma` | `real` |  |

### <a name="val-abdiagnostics"></a>`abDiagnostics`

```sml
val abDiagnostics : ab_fit -> {
  hansen : {stat : real, df : int, pValue : real},
  ar1 : {zStat : real, pValue : real},
  ar2 : {zStat : real, pValue : real}
}
```

`abDiagnostics fit` returns the Sargan/Hansen overidentification test and Arellano-Bond AR(1) and AR(2) tests.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abdiagnostics.hansen"></a>`hansen` | `{stat : real, df : int, pValue : real}` |  |
| <a name="fld-abdiagnostics.ar1"></a>`ar1` | `{zStat : real, pValue : real}` |  |
| <a name="fld-abdiagnostics.ar2"></a>`ar2` | `{zStat : real, pValue : real}` |  |

---

<sub>Generated by runedoc from lib/stats/econometrics\_sig.sml; do not edit.</sub>
