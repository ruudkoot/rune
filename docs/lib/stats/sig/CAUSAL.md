# signature CAUSAL

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **CAUSAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/stats/causal\_sig.sml](../../../../lib/stats/causal_sig.sml) |

## Synopsis

```sml
signature CAUSAL
structure Causal :> CAUSAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Causal`](../str/Causal.md) | Causal inference estimators: 2x2 DiD, TWFE event studies, Callaway-Sant'Anna staggered DiD with Rademacher uniform bands, propensity matching, IPW, AIPW, sharp/fuzzy local-linear RDD with IK/CCT &amp; McCrary, and synthetic control. | [lib/stats/causal.sml](../../../../lib/stats/causal.sml) |

Causal inference estimators: 2x2 DiD, TWFE event studies, Callaway-Sant'Anna
staggered DiD with Rademacher uniform bands, propensity matching, IPW, AIPW,
sharp/fuzzy local-linear RDD with IK/CCT &amp; McCrary, and synthetic control.

## Contents

[Difference-in-Differences &amp; Event Studies](#difference-in-differences--event-studies) &middot;
[Matching, IPW &amp; Doubly-Robust AIPW](#matching-ipw--doubly-robust-aipw) &middot;
[Regression Discontinuity &amp; McCrary Density Test](#regression-discontinuity--mccrary-density-test) &middot;
[Synthetic Control](#synthetic-control)

## Interface

<pre>
signature CAUSAL =
sig
  datatype <a href="#type-cs_control">cs_control</a> =
      <a href="#con-nevertreated">NeverTreated</a>
    | <a href="#con-notyettreated">NotYetTreated</a>
  datatype <a href="#type-estimand">estimand</a> =
      <a href="#con-ate">ATE</a>
    | <a href="#con-att">ATT</a>
  datatype <a href="#type-match_se_method">match_se_method</a> =
      <a href="#con-matchabadieimbens">MatchAbadieImbens</a>
    | <a href="#con-matchbootstrap">MatchBootstrap</a>
  datatype <a href="#type-rdd_kernel">rdd_kernel</a> =
      <a href="#con-kerneltriangular">KernelTriangular</a>
    | <a href="#con-kernelepanechnikov">KernelEpanechnikov</a>
    | <a href="#con-kerneluniform">KernelUniform</a>
  datatype <a href="#type-rdd_bw">rdd_bw</a> =
      <a href="#con-bwik">BwIk</a>
    | <a href="#con-bwcct">BwCct</a>
    | <a href="#con-bwfixed">BwFixed</a> of real
  type <a href="#type-did2x2_result">did2x2_result</a> = {
    <a href="#fld-did2x2_result.att">att</a> : real,
    <a href="#fld-did2x2_result.se">se</a> : real,
    <a href="#fld-did2x2_result.stat">stat</a> : real,
    <a href="#fld-did2x2_result.pvalue">pValue</a> : real,
    <a href="#fld-did2x2_result.cilo">ciLo</a> : real,
    <a href="#fld-did2x2_result.cihi">ciHi</a> : real,
    <a href="#fld-did2x2_result.n">n</a> : int,
    <a href="#fld-did2x2_result.ntreatedpre">nTreatedPre</a> : int,
    <a href="#fld-did2x2_result.ntreatedpost">nTreatedPost</a> : int,
    <a href="#fld-did2x2_result.ncontrolpre">nControlPre</a> : int,
    <a href="#fld-did2x2_result.ncontrolpost">nControlPost</a> : int
  }
  type <a href="#type-event_study_result">event_study_result</a> = {
    <a href="#fld-event_study_result.periods">periods</a> : int vector,
    <a href="#fld-event_study_result.estimates">estimates</a> : RealVector.vector,
    <a href="#fld-event_study_result.ses">ses</a> : RealVector.vector,
    <a href="#fld-event_study_result.cilo">ciLo</a> : RealVector.vector,
    <a href="#fld-event_study_result.cihi">ciHi</a> : RealVector.vector,
    <a href="#fld-event_study_result.pvalues">pValues</a> : RealVector.vector,
    <a href="#fld-event_study_result.pretrendtest">preTrendTest</a> : {stat : real, df : int, pValue : real},
    <a href="#fld-event_study_result.refperiod">refPeriod</a> : int,
    <a href="#fld-event_study_result.n">n</a> : int
  }
  type <a href="#type-cs_gt_row">cs_gt_row</a> = {
    <a href="#fld-cs_gt_row.group">group</a> : Int64.int,
    <a href="#fld-cs_gt_row.time">time</a> : Int64.int,
    <a href="#fld-cs_gt_row.att">att</a> : real,
    <a href="#fld-cs_gt_row.se">se</a> : real,
    <a href="#fld-cs_gt_row.cilo">ciLo</a> : real,
    <a href="#fld-cs_gt_row.cihi">ciHi</a> : real,
    <a href="#fld-cs_gt_row.uniformbandlo">uniformBandLo</a> : real,
    <a href="#fld-cs_gt_row.uniformbandhi">uniformBandHi</a> : real,
    <a href="#fld-cs_gt_row.pvalue">pValue</a> : real
  }
  type <a href="#type-cs_event_row">cs_event_row</a> = {
    <a href="#fld-cs_event_row.reltime">relTime</a> : int,
    <a href="#fld-cs_event_row.att">att</a> : real,
    <a href="#fld-cs_event_row.se">se</a> : real,
    <a href="#fld-cs_event_row.cilo">ciLo</a> : real,
    <a href="#fld-cs_event_row.cihi">ciHi</a> : real,
    <a href="#fld-cs_event_row.uniformbandlo">uniformBandLo</a> : real,
    <a href="#fld-cs_event_row.uniformbandhi">uniformBandHi</a> : real
  }
  type <a href="#type-cs_result">cs_result</a> = {
    <a href="#fld-cs_result.attgt">attGt</a> : cs_gt_row vector,
    <a href="#fld-cs_result.overallatt">overallAtt</a> : real,
    <a href="#fld-cs_result.overallse">overallSe</a> : real,
    <a href="#fld-cs_result.overallcilo">overallCiLo</a> : real,
    <a href="#fld-cs_result.overallcihi">overallCiHi</a> : real,
    <a href="#fld-cs_result.overallpvalue">overallPValue</a> : real,
    <a href="#fld-cs_result.dynamicatt">dynamicAtt</a> : cs_event_row vector,
    <a href="#fld-cs_result.uniformcritval">uniformCritVal</a> : real,
    <a href="#fld-cs_result.nunits">nUnits</a> : int
  }
  type <a href="#type-treatment_effect">treatment_effect</a> = {
    <a href="#fld-treatment_effect.estimand">estimand</a> : estimand,
    <a href="#fld-treatment_effect.estimate">estimate</a> : real,
    <a href="#fld-treatment_effect.se">se</a> : real,
    <a href="#fld-treatment_effect.stat">stat</a> : real,
    <a href="#fld-treatment_effect.pvalue">pValue</a> : real,
    <a href="#fld-treatment_effect.cilo">ciLo</a> : real,
    <a href="#fld-treatment_effect.cihi">ciHi</a> : real,
    <a href="#fld-treatment_effect.n">n</a> : int,
    <a href="#fld-treatment_effect.ntreated">nTreated</a> : int,
    <a href="#fld-treatment_effect.ncontrol">nControl</a> : int
  }
  type <a href="#type-match_result">match_result</a> = {
    <a href="#fld-match_result.estimand">estimand</a> : estimand,
    <a href="#fld-match_result.estimate">estimate</a> : real,
    <a href="#fld-match_result.se">se</a> : real,
    <a href="#fld-match_result.stat">stat</a> : real,
    <a href="#fld-match_result.pvalue">pValue</a> : real,
    <a href="#fld-match_result.cilo">ciLo</a> : real,
    <a href="#fld-match_result.cihi">ciHi</a> : real,
    <a href="#fld-match_result.nmatched">nMatched</a> : int,
    <a href="#fld-match_result.nunmatched">nUnmatched</a> : int,
    <a href="#fld-match_result.propensityscores">propensityScores</a> : Tensor.f64
  }
  type <a href="#type-rdd_result">rdd_result</a> = {
    <a href="#fld-rdd_result.estimate">estimate</a> : real,
    <a href="#fld-rdd_result.se">se</a> : real,
    <a href="#fld-rdd_result.stat">stat</a> : real,
    <a href="#fld-rdd_result.pvalue">pValue</a> : real,
    <a href="#fld-rdd_result.cilo">ciLo</a> : real,
    <a href="#fld-rdd_result.cihi">ciHi</a> : real,
    <a href="#fld-rdd_result.bcestimate">bcEstimate</a> : real,
    <a href="#fld-rdd_result.robustse">robustSe</a> : real,
    <a href="#fld-rdd_result.robuststat">robustStat</a> : real,
    <a href="#fld-rdd_result.robustpvalue">robustPValue</a> : real,
    <a href="#fld-rdd_result.robustcilo">robustCiLo</a> : real,
    <a href="#fld-rdd_result.robustcihi">robustCiHi</a> : real,
    <a href="#fld-rdd_result.bandwidth">bandwidth</a> : real,
    <a href="#fld-rdd_result.biasbandwidth">biasBandwidth</a> : real,
    <a href="#fld-rdd_result.nleft">nLeft</a> : int,
    <a href="#fld-rdd_result.nright">nRight</a> : int,
    <a href="#fld-rdd_result.neffleft">nEffLeft</a> : int,
    <a href="#fld-rdd_result.neffright">nEffRight</a> : int
  }
  type <a href="#type-mccrary_result">mccrary_result</a> = {
    <a href="#fld-mccrary_result.theta">theta</a> : real,
    <a href="#fld-mccrary_result.se">se</a> : real,
    <a href="#fld-mccrary_result.zstat">zStat</a> : real,
    <a href="#fld-mccrary_result.pvalue">pValue</a> : real,
    <a href="#fld-mccrary_result.binsize">binSize</a> : real,
    <a href="#fld-mccrary_result.bandwidth">bandwidth</a> : real,
    <a href="#fld-mccrary_result.nleft">nLeft</a> : int,
    <a href="#fld-mccrary_result.nright">nRight</a> : int
  }
  type <a href="#type-synth_result">synth_result</a> = {
    <a href="#fld-synth_result.weights">weights</a> : Tensor.f64,
    <a href="#fld-synth_result.vweights">vWeights</a> : Tensor.f64,
    <a href="#fld-synth_result.pretreated">preTreated</a> : Tensor.f64,
    <a href="#fld-synth_result.presynth">preSynth</a> : Tensor.f64,
    <a href="#fld-synth_result.posttreated">postTreated</a> : Tensor.f64,
    <a href="#fld-synth_result.postsynth">postSynth</a> : Tensor.f64,
    <a href="#fld-synth_result.effects">effects</a> : Tensor.f64,
    <a href="#fld-synth_result.avgposteffect">avgPostEffect</a> : real,
    <a href="#fld-synth_result.prermspe">preRmspe</a> : real,
    <a href="#fld-synth_result.postrmspe">postRmspe</a> : real,
    <a href="#fld-synth_result.rmsperatio">rmspeRatio</a> : real,
    <a href="#fld-synth_result.placebopvalue">placeboPValue</a> : real option,
    <a href="#fld-synth_result.periodpvalues">periodPValues</a> : Tensor.f64 option,
    <a href="#fld-synth_result.converged">converged</a> : bool
  }
  val <a href="#val-did2x2">did2x2</a> : {
    <a href="#fld-did2x2.y">y</a> : Tensor.f64,
    <a href="#fld-did2x2.treated">treated</a> : Tensor.i64,
    <a href="#fld-did2x2.post">post</a> : Tensor.i64,
    <a href="#fld-did2x2.covariates">covariates</a> : Tensor.f64 option,
    <a href="#fld-did2x2.cluster">cluster</a> : Tensor.i64 option,
    <a href="#fld-did2x2.alpha">alpha</a> : real
  } -&gt; did2x2_result
  val <a href="#val-eventstudy">eventStudy</a> : {
    <a href="#fld-eventstudy.y">y</a> : Tensor.f64,
    <a href="#fld-eventstudy.unitids">unitIds</a> : Tensor.i64,
    <a href="#fld-eventstudy.timeids">timeIds</a> : Tensor.i64,
    <a href="#fld-eventstudy.treated">treated</a> : Tensor.i64,
    <a href="#fld-eventstudy.treattime">treatTime</a> : Tensor.i64,
    <a href="#fld-eventstudy.covariates">covariates</a> : Tensor.f64 option,
    <a href="#fld-eventstudy.refperiod">refPeriod</a> : int,
    <a href="#fld-eventstudy.minreltime">minRelTime</a> : int option,
    <a href="#fld-eventstudy.maxreltime">maxRelTime</a> : int option,
    <a href="#fld-eventstudy.cluster">cluster</a> : Tensor.i64 option,
    <a href="#fld-eventstudy.alpha">alpha</a> : real
  } -&gt; event_study_result
  val <a href="#val-callawaysantanna">callawaySantAnna</a> : {
    <a href="#fld-callawaysantanna.y">y</a> : Tensor.f64,
    <a href="#fld-callawaysantanna.unitids">unitIds</a> : Tensor.i64,
    <a href="#fld-callawaysantanna.timeids">timeIds</a> : Tensor.i64,
    <a href="#fld-callawaysantanna.treated">treated</a> : Tensor.i64,
    <a href="#fld-callawaysantanna.treattime">treatTime</a> : Tensor.i64,
    <a href="#fld-callawaysantanna.covariates">covariates</a> : Tensor.f64 option,
    <a href="#fld-callawaysantanna.controlgroup">controlGroup</a> : cs_control,
    <a href="#fld-callawaysantanna.nbootstrap">nBootstrap</a> : int,
    <a href="#fld-callawaysantanna.seed">seed</a> : Word64.word,
    <a href="#fld-callawaysantanna.alpha">alpha</a> : real
  } -&gt; cs_result
  val <a href="#val-propensitymatch">propensityMatch</a> : {
    <a href="#fld-propensitymatch.y">y</a> : Tensor.f64,
    <a href="#fld-propensitymatch.treat">treat</a> : Tensor.i64,
    <a href="#fld-propensitymatch.x">x</a> : Tensor.f64,
    <a href="#fld-propensitymatch.estimand">estimand</a> : estimand,
    <a href="#fld-propensitymatch.nneighbors">nNeighbors</a> : int,
    <a href="#fld-propensitymatch.caliper">caliper</a> : real option,
    <a href="#fld-propensitymatch.replace">replace</a> : bool,
    <a href="#fld-propensitymatch.semethod">seMethod</a> : match_se_method,
    <a href="#fld-propensitymatch.nbootstrap">nBootstrap</a> : int,
    <a href="#fld-propensitymatch.seed">seed</a> : Word64.word,
    <a href="#fld-propensitymatch.alpha">alpha</a> : real
  } -&gt; match_result
  val <a href="#val-ipw">ipw</a> : {
    <a href="#fld-ipw.y">y</a> : Tensor.f64,
    <a href="#fld-ipw.treat">treat</a> : Tensor.i64,
    <a href="#fld-ipw.x">x</a> : Tensor.f64,
    <a href="#fld-ipw.estimand">estimand</a> : estimand,
    <a href="#fld-ipw.normalized">normalized</a> : bool,
    <a href="#fld-ipw.trimtol">trimTol</a> : real,
    <a href="#fld-ipw.alpha">alpha</a> : real
  } -&gt; treatment_effect
  val <a href="#val-aipw">aipw</a> : {
    <a href="#fld-aipw.y">y</a> : Tensor.f64,
    <a href="#fld-aipw.treat">treat</a> : Tensor.i64,
    <a href="#fld-aipw.x">x</a> : Tensor.f64,
    <a href="#fld-aipw.estimand">estimand</a> : estimand,
    <a href="#fld-aipw.trimtol">trimTol</a> : real,
    <a href="#fld-aipw.crossfitfolds">crossFitFolds</a> : int option,
    <a href="#fld-aipw.seed">seed</a> : Word64.word,
    <a href="#fld-aipw.alpha">alpha</a> : real
  } -&gt; treatment_effect
  val <a href="#val-rddsharp">rddSharp</a> : {
    <a href="#fld-rddsharp.y">y</a> : Tensor.f64,
    <a href="#fld-rddsharp.running">running</a> : Tensor.f64,
    <a href="#fld-rddsharp.cutoff">cutoff</a> : real,
    <a href="#fld-rddsharp.kernel">kernel</a> : rdd_kernel,
    <a href="#fld-rddsharp.bandwidth">bandwidth</a> : rdd_bw,
    <a href="#fld-rddsharp.alpha">alpha</a> : real
  } -&gt; rdd_result
  val <a href="#val-rddfuzzy">rddFuzzy</a> : {
    <a href="#fld-rddfuzzy.y">y</a> : Tensor.f64,
    <a href="#fld-rddfuzzy.treat">treat</a> : Tensor.f64,
    <a href="#fld-rddfuzzy.running">running</a> : Tensor.f64,
    <a href="#fld-rddfuzzy.cutoff">cutoff</a> : real,
    <a href="#fld-rddfuzzy.kernel">kernel</a> : rdd_kernel,
    <a href="#fld-rddfuzzy.bandwidth">bandwidth</a> : rdd_bw,
    <a href="#fld-rddfuzzy.alpha">alpha</a> : real
  } -&gt; rdd_result
  val <a href="#val-mccrarydensitytest">mccraryDensityTest</a> : {
    <a href="#fld-mccrarydensitytest.running">running</a> : Tensor.f64,
    <a href="#fld-mccrarydensitytest.cutoff">cutoff</a> : real,
    <a href="#fld-mccrarydensitytest.binsize">binSize</a> : real option,
    <a href="#fld-mccrarydensitytest.bandwidth">bandwidth</a> : real option
  } -&gt; mccrary_result
  val <a href="#val-syntheticcontrol">syntheticControl</a> : {
    <a href="#fld-syntheticcontrol.ypretreated">yPreTreated</a> : Tensor.f64,
    <a href="#fld-syntheticcontrol.yposttreated">yPostTreated</a> : Tensor.f64,
    <a href="#fld-syntheticcontrol.yprecontrol">yPreControl</a> : Tensor.f64,
    <a href="#fld-syntheticcontrol.ypostcontrol">yPostControl</a> : Tensor.f64,
    <a href="#fld-syntheticcontrol.xtreated">xTreated</a> : Tensor.f64 option,
    <a href="#fld-syntheticcontrol.xcontrol">xControl</a> : Tensor.f64 option,
    <a href="#fld-syntheticcontrol.vweights">vWeights</a> : Tensor.f64 option,
    <a href="#fld-syntheticcontrol.runplacebo">runPlacebo</a> : bool,
    <a href="#fld-syntheticcontrol.maxiter">maxIter</a> : int,
    <a href="#fld-syntheticcontrol.tol">tol</a> : real
  } -&gt; synth_result
end
</pre>

### <a name="type-cs_control"></a>`cs_control`

```sml
datatype cs_control =
    NeverTreated
  | NotYetTreated
```

Control group selector for Callaway-Sant'Anna staggered difference-in-differences.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nevertreated"></a>`NeverTreated` |  | Compare cohort `g` solely against never-treated units. |
| <a name="con-notyettreated"></a>`NotYetTreated` |  | Compare cohort `g` at time `t` against units not yet treated by `max(g, t)`. |

### <a name="type-estimand"></a>`estimand`

```sml
datatype estimand =
    ATE
  | ATT
```

Causal treatment-effect estimand for observational estimators.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ate"></a>`ATE` |  | Average treatment effect across the full population. |
| <a name="con-att"></a>`ATT` |  | Average treatment effect on the treated subpopulation. |

### <a name="type-match_se_method"></a>`match_se_method`

```sml
datatype match_se_method =
    MatchAbadieImbens
  | MatchBootstrap
```

Standard-error method for propensity-score nearest-neighbor matching.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-matchabadieimbens"></a>`MatchAbadieImbens` |  | Abadie-Imbens (2006) analytical variance estimator. |
| <a name="con-matchbootstrap"></a>`MatchBootstrap` |  | Deterministic pair-bootstrap standard error. |

### <a name="type-rdd_kernel"></a>`rdd_kernel`

```sml
datatype rdd_kernel =
    KernelTriangular
  | KernelEpanechnikov
  | KernelUniform
```

Kernel function for local-linear regression discontinuity estimation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kerneltriangular"></a>`KernelTriangular` |  | Triangular edge-optimal kernel `1 - \|u\|` on `[-1, 1]`. |
| <a name="con-kernelepanechnikov"></a>`KernelEpanechnikov` |  | Epanechnikov parabolic kernel `0.75 * (1 - u^2)` on `[-1, 1]`. |
| <a name="con-kerneluniform"></a>`KernelUniform` |  | Uniform boxcar kernel `0.5` on `[-1, 1]`. |

### <a name="type-rdd_bw"></a>`rdd_bw`

```sml
datatype rdd_bw =
    BwIk
  | BwCct
  | BwFixed of real
```

Bandwidth selection strategy for local-linear regression discontinuity estimation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bwik"></a>`BwIk` |  | Imbens-Kalyanaraman (2012) MSE-optimal bandwidth. |
| <a name="con-bwcct"></a>`BwCct` |  | Calonico-Cattaneo-Titiunik (2014) MSE-optimal and bias bandwidths. |
| <a name="con-bwfixed"></a>`BwFixed` | `real` | User-specified positive bandwidth `h > 0`. |

### <a name="type-did2x2_result"></a>`did2x2_result`

```sml
type did2x2_result = {
  att : real,
  se : real,
  stat : real,
  pValue : real,
  ciLo : real,
  ciHi : real,
  n : int,
  nTreatedPre : int,
  nTreatedPost : int,
  nControlPre : int,
  nControlPost : int
}
```

Result of a 2x2 difference-in-differences regression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-did2x2_result.att"></a>`att` | `real` |  |
| <a name="fld-did2x2_result.se"></a>`se` | `real` |  |
| <a name="fld-did2x2_result.stat"></a>`stat` | `real` |  |
| <a name="fld-did2x2_result.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-did2x2_result.cilo"></a>`ciLo` | `real` |  |
| <a name="fld-did2x2_result.cihi"></a>`ciHi` | `real` |  |
| <a name="fld-did2x2_result.n"></a>`n` | `int` |  |
| <a name="fld-did2x2_result.ntreatedpre"></a>`nTreatedPre` | `int` |  |
| <a name="fld-did2x2_result.ntreatedpost"></a>`nTreatedPost` | `int` |  |
| <a name="fld-did2x2_result.ncontrolpre"></a>`nControlPre` | `int` |  |
| <a name="fld-did2x2_result.ncontrolpost"></a>`nControlPost` | `int` |  |

### <a name="type-event_study_result"></a>`event_study_result`

```sml
type event_study_result = {
  periods : int vector,
  estimates : RealVector.vector,
  ses : RealVector.vector,
  ciLo : RealVector.vector,
  ciHi : RealVector.vector,
  pValues : RealVector.vector,
  preTrendTest : {stat : real, df : int, pValue : real},
  refPeriod : int,
  n : int
}
```

Result of a two-way fixed-effects dynamic event-study regression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-event_study_result.periods"></a>`periods` | `int vector` |  |
| <a name="fld-event_study_result.estimates"></a>`estimates` | `RealVector.vector` |  |
| <a name="fld-event_study_result.ses"></a>`ses` | `RealVector.vector` |  |
| <a name="fld-event_study_result.cilo"></a>`ciLo` | `RealVector.vector` |  |
| <a name="fld-event_study_result.cihi"></a>`ciHi` | `RealVector.vector` |  |
| <a name="fld-event_study_result.pvalues"></a>`pValues` | `RealVector.vector` |  |
| <a name="fld-event_study_result.pretrendtest"></a>`preTrendTest` | `{stat : real, df : int, pValue : real}` |  |
| <a name="fld-event_study_result.refperiod"></a>`refPeriod` | `int` |  |
| <a name="fld-event_study_result.n"></a>`n` | `int` |  |

### <a name="type-cs_gt_row"></a>`cs_gt_row`

```sml
type cs_gt_row = {
  group : Int64.int,
  time : Int64.int,
  att : real,
  se : real,
  ciLo : real,
  ciHi : real,
  uniformBandLo : real,
  uniformBandHi : real,
  pValue : real
}
```

Single cohort-time ATT(g, t) estimate with pointwise and uniform simultaneous CIs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cs_gt_row.group"></a>`group` | `Int64.int` |  |
| <a name="fld-cs_gt_row.time"></a>`time` | `Int64.int` |  |
| <a name="fld-cs_gt_row.att"></a>`att` | `real` |  |
| <a name="fld-cs_gt_row.se"></a>`se` | `real` |  |
| <a name="fld-cs_gt_row.cilo"></a>`ciLo` | `real` |  |
| <a name="fld-cs_gt_row.cihi"></a>`ciHi` | `real` |  |
| <a name="fld-cs_gt_row.uniformbandlo"></a>`uniformBandLo` | `real` |  |
| <a name="fld-cs_gt_row.uniformbandhi"></a>`uniformBandHi` | `real` |  |
| <a name="fld-cs_gt_row.pvalue"></a>`pValue` | `real` |  |

### <a name="type-cs_event_row"></a>`cs_event_row`

```sml
type cs_event_row = {
  relTime : int,
  att : real,
  se : real,
  ciLo : real,
  ciHi : real,
  uniformBandLo : real,
  uniformBandHi : real
}
```

Dynamic event-time aggregated ATT row from Callaway-Sant'Anna.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cs_event_row.reltime"></a>`relTime` | `int` |  |
| <a name="fld-cs_event_row.att"></a>`att` | `real` |  |
| <a name="fld-cs_event_row.se"></a>`se` | `real` |  |
| <a name="fld-cs_event_row.cilo"></a>`ciLo` | `real` |  |
| <a name="fld-cs_event_row.cihi"></a>`ciHi` | `real` |  |
| <a name="fld-cs_event_row.uniformbandlo"></a>`uniformBandLo` | `real` |  |
| <a name="fld-cs_event_row.uniformbandhi"></a>`uniformBandHi` | `real` |  |

### <a name="type-cs_result"></a>`cs_result`

```sml
type cs_result = {
  attGt : cs_gt_row vector,
  overallAtt : real,
  overallSe : real,
  overallCiLo : real,
  overallCiHi : real,
  overallPValue : real,
  dynamicAtt : cs_event_row vector,
  uniformCritVal : real,
  nUnits : int
}
```

Full result of Callaway-Sant'Anna staggered difference-in-differences estimation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cs_result.attgt"></a>`attGt` | `cs_gt_row vector` |  |
| <a name="fld-cs_result.overallatt"></a>`overallAtt` | `real` |  |
| <a name="fld-cs_result.overallse"></a>`overallSe` | `real` |  |
| <a name="fld-cs_result.overallcilo"></a>`overallCiLo` | `real` |  |
| <a name="fld-cs_result.overallcihi"></a>`overallCiHi` | `real` |  |
| <a name="fld-cs_result.overallpvalue"></a>`overallPValue` | `real` |  |
| <a name="fld-cs_result.dynamicatt"></a>`dynamicAtt` | `cs_event_row vector` |  |
| <a name="fld-cs_result.uniformcritval"></a>`uniformCritVal` | `real` |  |
| <a name="fld-cs_result.nunits"></a>`nUnits` | `int` |  |

### <a name="type-treatment_effect"></a>`treatment_effect`

```sml
type treatment_effect = {
  estimand : estimand,
  estimate : real,
  se : real,
  stat : real,
  pValue : real,
  ciLo : real,
  ciHi : real,
  n : int,
  nTreated : int,
  nControl : int
}
```

Result of IPW or doubly-robust AIPW treatment-effect estimation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-treatment_effect.estimand"></a>`estimand` | `estimand` |  |
| <a name="fld-treatment_effect.estimate"></a>`estimate` | `real` |  |
| <a name="fld-treatment_effect.se"></a>`se` | `real` |  |
| <a name="fld-treatment_effect.stat"></a>`stat` | `real` |  |
| <a name="fld-treatment_effect.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-treatment_effect.cilo"></a>`ciLo` | `real` |  |
| <a name="fld-treatment_effect.cihi"></a>`ciHi` | `real` |  |
| <a name="fld-treatment_effect.n"></a>`n` | `int` |  |
| <a name="fld-treatment_effect.ntreated"></a>`nTreated` | `int` |  |
| <a name="fld-treatment_effect.ncontrol"></a>`nControl` | `int` |  |

### <a name="type-match_result"></a>`match_result`

```sml
type match_result = {
  estimand : estimand,
  estimate : real,
  se : real,
  stat : real,
  pValue : real,
  ciLo : real,
  ciHi : real,
  nMatched : int,
  nUnmatched : int,
  propensityScores : Tensor.f64
}
```

Result of propensity-score nearest-neighbor / caliper matching.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-match_result.estimand"></a>`estimand` | `estimand` |  |
| <a name="fld-match_result.estimate"></a>`estimate` | `real` |  |
| <a name="fld-match_result.se"></a>`se` | `real` |  |
| <a name="fld-match_result.stat"></a>`stat` | `real` |  |
| <a name="fld-match_result.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-match_result.cilo"></a>`ciLo` | `real` |  |
| <a name="fld-match_result.cihi"></a>`ciHi` | `real` |  |
| <a name="fld-match_result.nmatched"></a>`nMatched` | `int` |  |
| <a name="fld-match_result.nunmatched"></a>`nUnmatched` | `int` |  |
| <a name="fld-match_result.propensityscores"></a>`propensityScores` | `Tensor.f64` |  |

### <a name="type-rdd_result"></a>`rdd_result`

```sml
type rdd_result = {
  estimate : real,
  se : real,
  stat : real,
  pValue : real,
  ciLo : real,
  ciHi : real,
  bcEstimate : real,
  robustSe : real,
  robustStat : real,
  robustPValue : real,
  robustCiLo : real,
  robustCiHi : real,
  bandwidth : real,
  biasBandwidth : real,
  nLeft : int,
  nRight : int,
  nEffLeft : int,
  nEffRight : int
}
```

Result of sharp or fuzzy local-linear RDD with bias-corrected robust inference.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rdd_result.estimate"></a>`estimate` | `real` |  |
| <a name="fld-rdd_result.se"></a>`se` | `real` |  |
| <a name="fld-rdd_result.stat"></a>`stat` | `real` |  |
| <a name="fld-rdd_result.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-rdd_result.cilo"></a>`ciLo` | `real` |  |
| <a name="fld-rdd_result.cihi"></a>`ciHi` | `real` |  |
| <a name="fld-rdd_result.bcestimate"></a>`bcEstimate` | `real` |  |
| <a name="fld-rdd_result.robustse"></a>`robustSe` | `real` |  |
| <a name="fld-rdd_result.robuststat"></a>`robustStat` | `real` |  |
| <a name="fld-rdd_result.robustpvalue"></a>`robustPValue` | `real` |  |
| <a name="fld-rdd_result.robustcilo"></a>`robustCiLo` | `real` |  |
| <a name="fld-rdd_result.robustcihi"></a>`robustCiHi` | `real` |  |
| <a name="fld-rdd_result.bandwidth"></a>`bandwidth` | `real` |  |
| <a name="fld-rdd_result.biasbandwidth"></a>`biasBandwidth` | `real` |  |
| <a name="fld-rdd_result.nleft"></a>`nLeft` | `int` |  |
| <a name="fld-rdd_result.nright"></a>`nRight` | `int` |  |
| <a name="fld-rdd_result.neffleft"></a>`nEffLeft` | `int` |  |
| <a name="fld-rdd_result.neffright"></a>`nEffRight` | `int` |  |

### <a name="type-mccrary_result"></a>`mccrary_result`

```sml
type mccrary_result = {
  theta : real,
  se : real,
  zStat : real,
  pValue : real,
  binSize : real,
  bandwidth : real,
  nLeft : int,
  nRight : int
}
```

Result of McCrary (2008) running-variable density continuity test at the cutoff.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mccrary_result.theta"></a>`theta` | `real` |  |
| <a name="fld-mccrary_result.se"></a>`se` | `real` |  |
| <a name="fld-mccrary_result.zstat"></a>`zStat` | `real` |  |
| <a name="fld-mccrary_result.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-mccrary_result.binsize"></a>`binSize` | `real` |  |
| <a name="fld-mccrary_result.bandwidth"></a>`bandwidth` | `real` |  |
| <a name="fld-mccrary_result.nleft"></a>`nLeft` | `int` |  |
| <a name="fld-mccrary_result.nright"></a>`nRight` | `int` |  |

### <a name="type-synth_result"></a>`synth_result`

```sml
type synth_result = {
  weights : Tensor.f64,
  vWeights : Tensor.f64,
  preTreated : Tensor.f64,
  preSynth : Tensor.f64,
  postTreated : Tensor.f64,
  postSynth : Tensor.f64,
  effects : Tensor.f64,
  avgPostEffect : real,
  preRmspe : real,
  postRmspe : real,
  rmspeRatio : real,
  placeboPValue : real option,
  periodPValues : Tensor.f64 option,
  converged : bool
}
```

Result of Abadie-Diamond-Hainmueller synthetic control estimation and placebo inference.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-synth_result.weights"></a>`weights` | `Tensor.f64` |  |
| <a name="fld-synth_result.vweights"></a>`vWeights` | `Tensor.f64` |  |
| <a name="fld-synth_result.pretreated"></a>`preTreated` | `Tensor.f64` |  |
| <a name="fld-synth_result.presynth"></a>`preSynth` | `Tensor.f64` |  |
| <a name="fld-synth_result.posttreated"></a>`postTreated` | `Tensor.f64` |  |
| <a name="fld-synth_result.postsynth"></a>`postSynth` | `Tensor.f64` |  |
| <a name="fld-synth_result.effects"></a>`effects` | `Tensor.f64` |  |
| <a name="fld-synth_result.avgposteffect"></a>`avgPostEffect` | `real` |  |
| <a name="fld-synth_result.prermspe"></a>`preRmspe` | `real` |  |
| <a name="fld-synth_result.postrmspe"></a>`postRmspe` | `real` |  |
| <a name="fld-synth_result.rmsperatio"></a>`rmspeRatio` | `real` |  |
| <a name="fld-synth_result.placebopvalue"></a>`placeboPValue` | `real option` |  |
| <a name="fld-synth_result.periodpvalues"></a>`periodPValues` | `Tensor.f64 option` |  |
| <a name="fld-synth_result.converged"></a>`converged` | `bool` |  |

## Difference-in-Differences &amp; Event Studies

### <a name="val-did2x2"></a>`did2x2`

```sml
val did2x2 : {
  y : Tensor.f64,
  treated : Tensor.i64,
  post : Tensor.i64,
  covariates : Tensor.f64 option,
  cluster : Tensor.i64 option,
  alpha : real
} -> did2x2_result
```

`did2x2 spec` estimates the canonical 2x2 difference-in-differences ATT with optional covariates and clustering.

`treated` and `post` must be binary `0`/`1` indicators.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, missing 2x2 cells, shape mismatch, or invalid options.

**Example** `let val y = Tensor.fromRealVector ([4], RealVector.fromList [1.0, 2.0, 1.0, 5.0]) val tr = Tensor.fromList TensorDtype.i64 ([4], [0, 0, 1, 1]) val po = Tensor.fromList TensorDtype.i64 ([4], [0, 1, 0, 1]) val r = did2x2 {y = y, treated = tr, post = po, covariates = NONE, cluster = NONE, alpha = 0.05} in Real.abs (#att r - 3.0) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-did2x2.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-did2x2.treated"></a>`treated` | `Tensor.i64` |  |
| <a name="fld-did2x2.post"></a>`post` | `Tensor.i64` |  |
| <a name="fld-did2x2.covariates"></a>`covariates` | `Tensor.f64 option` |  |
| <a name="fld-did2x2.cluster"></a>`cluster` | `Tensor.i64 option` |  |
| <a name="fld-did2x2.alpha"></a>`alpha` | `real` |  |

### <a name="val-eventstudy"></a>`eventStudy`

```sml
val eventStudy : {
  y : Tensor.f64,
  unitIds : Tensor.i64,
  timeIds : Tensor.i64,
  treated : Tensor.i64,
  treatTime : Tensor.i64,
  covariates : Tensor.f64 option,
  refPeriod : int,
  minRelTime : int option,
  maxRelTime : int option,
  cluster : Tensor.i64 option,
  alpha : real
} -> event_study_result
```

`eventStudy spec` fits a two-way fixed-effects dynamic event study with reference period `refPeriod`.

`treated` is a `0`/`1` ever-treated indicator; for treated units (`treated = 1`), `treatTime` gives cohort adoption time.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, duplicate `(unit, time)` keys, or invalid options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eventstudy.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-eventstudy.unitids"></a>`unitIds` | `Tensor.i64` |  |
| <a name="fld-eventstudy.timeids"></a>`timeIds` | `Tensor.i64` |  |
| <a name="fld-eventstudy.treated"></a>`treated` | `Tensor.i64` |  |
| <a name="fld-eventstudy.treattime"></a>`treatTime` | `Tensor.i64` |  |
| <a name="fld-eventstudy.covariates"></a>`covariates` | `Tensor.f64 option` |  |
| <a name="fld-eventstudy.refperiod"></a>`refPeriod` | `int` |  |
| <a name="fld-eventstudy.minreltime"></a>`minRelTime` | `int option` |  |
| <a name="fld-eventstudy.maxreltime"></a>`maxRelTime` | `int option` |  |
| <a name="fld-eventstudy.cluster"></a>`cluster` | `Tensor.i64 option` |  |
| <a name="fld-eventstudy.alpha"></a>`alpha` | `real` |  |

### <a name="val-callawaysantanna"></a>`callawaySantAnna`

```sml
val callawaySantAnna : {
  y : Tensor.f64,
  unitIds : Tensor.i64,
  timeIds : Tensor.i64,
  treated : Tensor.i64,
  treatTime : Tensor.i64,
  covariates : Tensor.f64 option,
  controlGroup : cs_control,
  nBootstrap : int,
  seed : Word64.word,
  alpha : real
} -> cs_result
```

`callawaySantAnna spec` estimates doubly-robust `ATT(g, t)` and Rademacher multiplier-bootstrap uniform simultaneous bands.

Uses universal base period `g - 1` and compares cohort `g` against [`NeverTreated`](#con-nevertreated) or [`NotYetTreated`](#con-notyettreated) units.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, insufficient cohorts/periods, or invalid options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-callawaysantanna.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-callawaysantanna.unitids"></a>`unitIds` | `Tensor.i64` |  |
| <a name="fld-callawaysantanna.timeids"></a>`timeIds` | `Tensor.i64` |  |
| <a name="fld-callawaysantanna.treated"></a>`treated` | `Tensor.i64` |  |
| <a name="fld-callawaysantanna.treattime"></a>`treatTime` | `Tensor.i64` |  |
| <a name="fld-callawaysantanna.covariates"></a>`covariates` | `Tensor.f64 option` |  |
| <a name="fld-callawaysantanna.controlgroup"></a>`controlGroup` | `cs_control` |  |
| <a name="fld-callawaysantanna.nbootstrap"></a>`nBootstrap` | `int` |  |
| <a name="fld-callawaysantanna.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-callawaysantanna.alpha"></a>`alpha` | `real` |  |

## Matching, IPW &amp; Doubly-Robust AIPW

### <a name="val-propensitymatch"></a>`propensityMatch`

```sml
val propensityMatch : {
  y : Tensor.f64,
  treat : Tensor.i64,
  x : Tensor.f64,
  estimand : estimand,
  nNeighbors : int,
  caliper : real option,
  replace : bool,
  seMethod : match_se_method,
  nBootstrap : int,
  seed : Word64.word,
  alpha : real
} -> match_result
```

`propensityMatch spec` performs nearest-neighbor / caliper propensity-score matching with Abadie-Imbens or bootstrap SEs.

`treat` must be a binary `0`/`1` indicator; `caliper` bounds propensity-score distance when `SOME`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid inputs, extreme lack of overlap, or insufficient matches.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-propensitymatch.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-propensitymatch.treat"></a>`treat` | `Tensor.i64` |  |
| <a name="fld-propensitymatch.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-propensitymatch.estimand"></a>`estimand` | `estimand` |  |
| <a name="fld-propensitymatch.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-propensitymatch.caliper"></a>`caliper` | `real option` |  |
| <a name="fld-propensitymatch.replace"></a>`replace` | `bool` |  |
| <a name="fld-propensitymatch.semethod"></a>`seMethod` | `match_se_method` |  |
| <a name="fld-propensitymatch.nbootstrap"></a>`nBootstrap` | `int` |  |
| <a name="fld-propensitymatch.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-propensitymatch.alpha"></a>`alpha` | `real` |  |

### <a name="val-ipw"></a>`ipw`

```sml
val ipw : {
  y : Tensor.f64,
  treat : Tensor.i64,
  x : Tensor.f64,
  estimand : estimand,
  normalized : bool,
  trimTol : real,
  alpha : real
} -> treatment_effect
```

`ipw spec` estimates ATE or ATT via inverse probability weighting (`normalized = true` uses Hajek weights).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, invalid `treat`/`trimTol`/`alpha`, or singular propensity fit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ipw.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-ipw.treat"></a>`treat` | `Tensor.i64` |  |
| <a name="fld-ipw.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-ipw.estimand"></a>`estimand` | `estimand` |  |
| <a name="fld-ipw.normalized"></a>`normalized` | `bool` |  |
| <a name="fld-ipw.trimtol"></a>`trimTol` | `real` |  |
| <a name="fld-ipw.alpha"></a>`alpha` | `real` |  |

### <a name="val-aipw"></a>`aipw`

```sml
val aipw : {
  y : Tensor.f64,
  treat : Tensor.i64,
  x : Tensor.f64,
  estimand : estimand,
  trimTol : real,
  crossFitFolds : int option,
  seed : Word64.word,
  alpha : real
} -> treatment_effect
```

`aipw spec` estimates doubly-robust ATE or ATT via augmented inverse probability weighting and optional K-fold cross-fitting.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite inputs, invalid `treat`/`trimTol`/`crossFitFolds`, or singular fits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aipw.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-aipw.treat"></a>`treat` | `Tensor.i64` |  |
| <a name="fld-aipw.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-aipw.estimand"></a>`estimand` | `estimand` |  |
| <a name="fld-aipw.trimtol"></a>`trimTol` | `real` |  |
| <a name="fld-aipw.crossfitfolds"></a>`crossFitFolds` | `int option` |  |
| <a name="fld-aipw.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-aipw.alpha"></a>`alpha` | `real` |  |

## Regression Discontinuity &amp; McCrary Density Test

### <a name="val-rddsharp"></a>`rddSharp`

```sml
val rddSharp : {
  y : Tensor.f64,
  running : Tensor.f64,
  cutoff : real,
  kernel : rdd_kernel,
  bandwidth : rdd_bw,
  alpha : real
} -> rdd_result
```

`rddSharp spec` estimates a sharp regression discontinuity via local-linear regression and IK/CCT bias-corrected CIs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite/empty inputs, invalid bandwidth, or insufficient observations near `cutoff`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rddsharp.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-rddsharp.running"></a>`running` | `Tensor.f64` |  |
| <a name="fld-rddsharp.cutoff"></a>`cutoff` | `real` |  |
| <a name="fld-rddsharp.kernel"></a>`kernel` | `rdd_kernel` |  |
| <a name="fld-rddsharp.bandwidth"></a>`bandwidth` | `rdd_bw` |  |
| <a name="fld-rddsharp.alpha"></a>`alpha` | `real` |  |

### <a name="val-rddfuzzy"></a>`rddFuzzy`

```sml
val rddFuzzy : {
  y : Tensor.f64,
  treat : Tensor.f64,
  running : Tensor.f64,
  cutoff : real,
  kernel : rdd_kernel,
  bandwidth : rdd_bw,
  alpha : real
} -> rdd_result
```

`rddFuzzy spec` estimates a fuzzy regression discontinuity via local-linear 2SLS and IK/CCT bias-corrected CIs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite/empty inputs, zero first-stage jump, or insufficient observations near `cutoff`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rddfuzzy.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-rddfuzzy.treat"></a>`treat` | `Tensor.f64` |  |
| <a name="fld-rddfuzzy.running"></a>`running` | `Tensor.f64` |  |
| <a name="fld-rddfuzzy.cutoff"></a>`cutoff` | `real` |  |
| <a name="fld-rddfuzzy.kernel"></a>`kernel` | `rdd_kernel` |  |
| <a name="fld-rddfuzzy.bandwidth"></a>`bandwidth` | `rdd_bw` |  |
| <a name="fld-rddfuzzy.alpha"></a>`alpha` | `real` |  |

### <a name="val-mccrarydensitytest"></a>`mccraryDensityTest`

```sml
val mccraryDensityTest : {
  running : Tensor.f64,
  cutoff : real,
  binSize : real option,
  bandwidth : real option
} -> mccrary_result
```

`mccraryDensityTest spec` tests continuity of the running-variable density at `cutoff` via McCrary's local-linear log-density test.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite/empty inputs, invalid `binSize`/`bandwidth`, or insufficient mass around `cutoff`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mccrarydensitytest.running"></a>`running` | `Tensor.f64` |  |
| <a name="fld-mccrarydensitytest.cutoff"></a>`cutoff` | `real` |  |
| <a name="fld-mccrarydensitytest.binsize"></a>`binSize` | `real option` |  |
| <a name="fld-mccrarydensitytest.bandwidth"></a>`bandwidth` | `real option` |  |

## Synthetic Control

### <a name="val-syntheticcontrol"></a>`syntheticControl`

```sml
val syntheticControl : {
  yPreTreated : Tensor.f64,
  yPostTreated : Tensor.f64,
  yPreControl : Tensor.f64,
  yPostControl : Tensor.f64,
  xTreated : Tensor.f64 option,
  xControl : Tensor.f64 option,
  vWeights : Tensor.f64 option,
  runPlacebo : bool,
  maxIter : int,
  tol : real
} -> synth_result
```

`syntheticControl spec` solves simplex weight optimization `min_{w in Delta^J} (X1 - X0 w)^T V (X1 - X0 w)` with optional placebo p-values.

Uses exact Duchi simplex projection with projected gradient / Frank-Wolfe and optional nested V optimization.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite/empty inputs, shape mismatch, invalid `vWeights`, or convergence failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-syntheticcontrol.ypretreated"></a>`yPreTreated` | `Tensor.f64` |  |
| <a name="fld-syntheticcontrol.yposttreated"></a>`yPostTreated` | `Tensor.f64` |  |
| <a name="fld-syntheticcontrol.yprecontrol"></a>`yPreControl` | `Tensor.f64` |  |
| <a name="fld-syntheticcontrol.ypostcontrol"></a>`yPostControl` | `Tensor.f64` |  |
| <a name="fld-syntheticcontrol.xtreated"></a>`xTreated` | `Tensor.f64 option` |  |
| <a name="fld-syntheticcontrol.xcontrol"></a>`xControl` | `Tensor.f64 option` |  |
| <a name="fld-syntheticcontrol.vweights"></a>`vWeights` | `Tensor.f64 option` |  |
| <a name="fld-syntheticcontrol.runplacebo"></a>`runPlacebo` | `bool` |  |
| <a name="fld-syntheticcontrol.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-syntheticcontrol.tol"></a>`tol` | `real` |  |

---

<sub>Generated by runedoc from lib/stats/causal\_sig.sml; do not edit.</sub>
