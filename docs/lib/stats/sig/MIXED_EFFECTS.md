# signature MIXED_EFFECTS

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **MIXED_EFFECTS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/stats/mixed\_effects\_sig.sml](../../../../lib/stats/mixed_effects_sig.sml) |

## Synopsis

```sml
signature MIXED_EFFECTS
structure MixedEffects :> MIXED_EFFECTS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MixedEffects`](../str/MixedEffects.md) | Linear and generalized linear mixed-effects models (`lmer` via sparse-Cholesky profiled REML/ML, `glmer` via PIRLS with Laplace and Adaptive Gauss-Hermite Quadrature) and Generalized Estimating Equations ([`fitGee`](#val-fitgee)). | [lib/stats/mixed\_effects.sml](../../../../lib/stats/mixed_effects.sml) |

Linear and generalized linear mixed-effects models (`lmer` via sparse-Cholesky
profiled REML/ML, `glmer` via PIRLS with Laplace and Adaptive Gauss-Hermite
Quadrature) and Generalized Estimating Equations ([`fitGee`](#val-fitgee)).

## Contents

[Linear Mixed-Effects Models (\`lmer\`)](#linear-mixed-effects-models-lmer) &middot;
[Generalized Linear Mixed-Effects Models (\`glmer\`)](#generalized-linear-mixed-effects-models-glmer) &middot;
[Generalized Estimating Equations (\`gee\`)](#generalized-estimating-equations-gee)

## Interface

<pre>
signature MIXED_EFFECTS =
sig
  datatype <a href="#type-cov_struct">cov_struct</a> =
      <a href="#con-covunstructured">CovUnstructured</a>
    | <a href="#con-covdiag">CovDiag</a>
    | <a href="#con-covcompoundsym">CovCompoundSym</a>
    | <a href="#con-covar1">CovAr1</a>
  datatype <a href="#type-random_spec">random_spec</a> =
      <a href="#con-randomintercept">RandomIntercept</a> of {
        <a href="#fld-randomintercept.name">name</a> : string,
        <a href="#fld-randomintercept.group">group</a> : Tensor.i64
      }
    | <a href="#con-randomslope">RandomSlope</a> of {
        <a href="#fld-randomslope.name">name</a> : string,
        <a href="#fld-randomslope.group">group</a> : Tensor.i64,
        <a href="#fld-randomslope.z">z</a> : Tensor.f64,
        <a href="#fld-randomslope.covstruct">covStruct</a> : cov_struct,
        <a href="#fld-randomslope.slopenames">slopeNames</a> : string vector option
      }
    | <a href="#con-nested">Nested</a> of {
        <a href="#fld-nested.name">name</a> : string,
        <a href="#fld-nested.groups">groups</a> : Tensor.i64 list,
        <a href="#fld-nested.z">z</a> : Tensor.f64 option,
        <a href="#fld-nested.covstruct">covStruct</a> : cov_struct,
        <a href="#fld-nested.slopenames">slopeNames</a> : string vector option
      }
    | <a href="#con-crossed">Crossed</a> of random_spec list
  datatype <a href="#type-df_method">df_method</a> =
      <a href="#con-dfasymptotic">DfAsymptotic</a>
    | <a href="#con-dfsatterthwaite">DfSatterthwaite</a>
    | <a href="#con-dfkenwardroger">DfKenwardRoger</a>
  datatype <a href="#type-gee_corr">gee_corr</a> =
      <a href="#con-indep">Indep</a>
    | <a href="#con-exch">Exch</a>
    | <a href="#con-ar1">Ar1</a>
    | <a href="#con-unstruct">Unstruct</a>
  type <a href="#type-fixed_effect_row">fixed_effect_row</a> = {
    <a href="#fld-fixed_effect_row.name">name</a> : string,
    <a href="#fld-fixed_effect_row.estimate">estimate</a> : real,
    <a href="#fld-fixed_effect_row.se">se</a> : real,
    <a href="#fld-fixed_effect_row.df">df</a> : real option,
    <a href="#fld-fixed_effect_row.stat">stat</a> : real,
    <a href="#fld-fixed_effect_row.pvalue">pValue</a> : real,
    <a href="#fld-fixed_effect_row.cilo">ciLo</a> : real,
    <a href="#fld-fixed_effect_row.cihi">ciHi</a> : real
  }
  type <a href="#type-var_comp_row">var_comp_row</a> = {
    <a href="#fld-var_comp_row.termname">termName</a> : string,
    <a href="#fld-var_comp_row.colnames">colNames</a> : string vector,
    <a href="#fld-var_comp_row.cov">cov</a> : Tensor.f64,
    <a href="#fld-var_comp_row.corr">corr</a> : Tensor.f64,
    <a href="#fld-var_comp_row.sd">sd</a> : Tensor.f64
  }
  type <a href="#type-random_effect_block">random_effect_block</a> = {
    <a href="#fld-random_effect_block.termname">termName</a> : string,
    <a href="#fld-random_effect_block.grouplabels">groupLabels</a> : Tensor.i64,
    <a href="#fld-random_effect_block.colnames">colNames</a> : string vector,
    <a href="#fld-random_effect_block.estimates">estimates</a> : Tensor.f64,
    <a href="#fld-random_effect_block.condvar">condVar</a> : Tensor.f64
  }
  type <a href="#type-lmer_fit">lmer_fit</a>
  type <a href="#type-glmer_fit">glmer_fit</a>
  type <a href="#type-gee_fit">gee_fit</a>
  val <a href="#val-fitlmer">fitLmer</a> : {
    <a href="#fld-fitlmer.reml">reml</a> : bool,
    <a href="#fld-fitlmer.x">x</a> : Tensor.f64,
    <a href="#fld-fitlmer.y">y</a> : Tensor.f64,
    <a href="#fld-fitlmer.random">random</a> : random_spec list,
    <a href="#fld-fitlmer.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-fitlmer.offset">offset</a> : Tensor.f64 option,
    <a href="#fld-fitlmer.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitlmer.maxiter">maxIter</a> : int,
    <a href="#fld-fitlmer.tol">tol</a> : real,
    <a href="#fld-fitlmer.alpha">alpha</a> : real
  } -&gt; lmer_fit
  val <a href="#val-fixedeffects">fixedEffects</a> : df_method -&gt; lmer_fit -&gt; fixed_effect_row vector
  val <a href="#val-randomeffects">randomEffects</a> : lmer_fit -&gt; random_effect_block vector
  val <a href="#val-variancecomponents">varianceComponents</a> : lmer_fit -&gt; var_comp_row vector
  val <a href="#val-icc">icc</a> : lmer_fit -&gt; {<a href="#fld-icc.adjusted">adjusted</a> : real, <a href="#fld-icc.unadjusted">unadjusted</a> : real}
  val <a href="#val-remlgradientnorm">remlGradientNorm</a> : lmer_fit -&gt; real
  val <a href="#val-lrtlmer">lrtLmer</a> : lmer_fit * lmer_fit -&gt; {<a href="#fld-lrtlmer.stat">stat</a> : real, <a href="#fld-lrtlmer.df">df</a> : int, <a href="#fld-lrtlmer.pvalue">pValue</a> : real}
  val <a href="#val-bootstraplrtlmer">bootstrapLrtLmer</a> : {<a href="#fld-bootstraplrtlmer.nboot">nBoot</a> : int, <a href="#fld-bootstraplrtlmer.seed">seed</a> : Word64.word} -&gt; {
    nullFit : lmer_fit,
    altFit : lmer_fit
  } -&gt; {observedStat : real, pValue : real, bootStats : Tensor.f64}
  val <a href="#val-predictlmer">predictLmer</a> : lmer_fit -&gt; {
    <a href="#fld-predictlmer.xnew">xNew</a> : Tensor.f64,
    <a href="#fld-predictlmer.randomnew">randomNew</a> : random_spec list option,
    <a href="#fld-predictlmer.allownewlevels">allowNewLevels</a> : bool,
    <a href="#fld-predictlmer.offsetnew">offsetNew</a> : Tensor.f64 option
  } -&gt; {mean : Tensor.f64, fixedOnly : Tensor.f64, seFixed : Tensor.f64}
  val <a href="#val-summarylmer">summaryLmer</a> : lmer_fit -&gt; {
    <a href="#fld-summarylmer.n">n</a> : int,
    <a href="#fld-summarylmer.p">p</a> : int,
    <a href="#fld-summarylmer.q">q</a> : int,
    <a href="#fld-summarylmer.ngroups">nGroups</a> : int vector,
    <a href="#fld-summarylmer.reml">reml</a> : bool,
    <a href="#fld-summarylmer.sigma">sigma</a> : real,
    <a href="#fld-summarylmer.loglik">logLik</a> : real,
    <a href="#fld-summarylmer.deviance">deviance</a> : real,
    <a href="#fld-summarylmer.aic">aic</a> : real,
    <a href="#fld-summarylmer.bic">bic</a> : real,
    <a href="#fld-summarylmer.remlgradientnorm">remlGradientNorm</a> : real,
    <a href="#fld-summarylmer.iterations">iterations</a> : int,
    <a href="#fld-summarylmer.converged">converged</a> : bool
  }
  val <a href="#val-lmerparams">lmerParams</a> : lmer_fit -&gt; Tensor.f64
  val <a href="#val-lmercovparams">lmerCovParams</a> : df_method -&gt; lmer_fit -&gt; Tensor.f64
  val <a href="#val-lmerfitted">lmerFitted</a> : lmer_fit -&gt; Tensor.f64
  val <a href="#val-lmerresiduals">lmerResiduals</a> : lmer_fit -&gt; Tensor.f64
  val <a href="#val-fitglmer">fitGlmer</a> : {
    <a href="#fld-fitglmer.family">family</a> : Glm.family,
    <a href="#fld-fitglmer.link">link</a> : Glm.link,
    <a href="#fld-fitglmer.nagq">nAgq</a> : int,
    <a href="#fld-fitglmer.x">x</a> : Tensor.f64,
    <a href="#fld-fitglmer.y">y</a> : Tensor.f64,
    <a href="#fld-fitglmer.trials">trials</a> : Tensor.f64 option,
    <a href="#fld-fitglmer.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-fitglmer.offset">offset</a> : Tensor.f64 option,
    <a href="#fld-fitglmer.random">random</a> : random_spec list,
    <a href="#fld-fitglmer.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitglmer.maxiter">maxIter</a> : int,
    <a href="#fld-fitglmer.tol">tol</a> : real,
    <a href="#fld-fitglmer.alpha">alpha</a> : real
  } -&gt; glmer_fit
  val <a href="#val-glmerfixedeffects">glmerFixedEffects</a> : glmer_fit -&gt; fixed_effect_row vector
  val <a href="#val-glmerrandomeffects">glmerRandomEffects</a> : glmer_fit -&gt; random_effect_block vector
  val <a href="#val-glmervariancecomponents">glmerVarianceComponents</a> : glmer_fit -&gt; var_comp_row vector
  val <a href="#val-glmersummary">glmerSummary</a> : glmer_fit -&gt; {
    <a href="#fld-glmersummary.n">n</a> : int,
    <a href="#fld-glmersummary.p">p</a> : int,
    <a href="#fld-glmersummary.q">q</a> : int,
    <a href="#fld-glmersummary.ngroups">nGroups</a> : int vector,
    <a href="#fld-glmersummary.nagq">nAgq</a> : int,
    <a href="#fld-glmersummary.dispersion">dispersion</a> : real,
    <a href="#fld-glmersummary.loglik">logLik</a> : real,
    <a href="#fld-glmersummary.deviance">deviance</a> : real,
    <a href="#fld-glmersummary.aic">aic</a> : real,
    <a href="#fld-glmersummary.bic">bic</a> : real,
    <a href="#fld-glmersummary.iterations">iterations</a> : int,
    <a href="#fld-glmersummary.converged">converged</a> : bool
  }
  val <a href="#val-predictglmer">predictGlmer</a> : glmer_fit -&gt; {
    <a href="#fld-predictglmer.xnew">xNew</a> : Tensor.f64,
    <a href="#fld-predictglmer.randomnew">randomNew</a> : random_spec list option,
    <a href="#fld-predictglmer.allownewlevels">allowNewLevels</a> : bool,
    <a href="#fld-predictglmer.offsetnew">offsetNew</a> : Tensor.f64 option,
    <a href="#fld-predictglmer.kind">kind</a> : string
  } -&gt; {value : Tensor.f64, fixedOnly : Tensor.f64, seFixed : Tensor.f64}
  val <a href="#val-fitgee">fitGee</a> : {
    <a href="#fld-fitgee.family">family</a> : Glm.family,
    <a href="#fld-fitgee.link">link</a> : Glm.link,
    <a href="#fld-fitgee.corrstruct">corrStruct</a> : gee_corr,
    <a href="#fld-fitgee.x">x</a> : Tensor.f64,
    <a href="#fld-fitgee.y">y</a> : Tensor.f64,
    <a href="#fld-fitgee.group">group</a> : Tensor.i64,
    <a href="#fld-fitgee.time">time</a> : Tensor.i64 option,
    <a href="#fld-fitgee.trials">trials</a> : Tensor.f64 option,
    <a href="#fld-fitgee.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-fitgee.offset">offset</a> : Tensor.f64 option,
    <a href="#fld-fitgee.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitgee.maxiter">maxIter</a> : int,
    <a href="#fld-fitgee.tol">tol</a> : real,
    <a href="#fld-fitgee.alpha">alpha</a> : real
  } -&gt; gee_fit
  val <a href="#val-geecoeftable">geeCoefTable</a> : gee_fit -&gt; Regression.coef_row vector
  val <a href="#val-geenaivecov">geeNaiveCov</a> : gee_fit -&gt; Tensor.f64
  val <a href="#val-geerobustcov">geeRobustCov</a> : gee_fit -&gt; Tensor.f64
  val <a href="#val-geeworkingcorr">geeWorkingCorr</a> : gee_fit -&gt; Tensor.f64
  val <a href="#val-qic">qic</a> : gee_fit -&gt; {<a href="#fld-qic.qic">qic</a> : real, <a href="#fld-qic.qicu">qicu</a> : real, <a href="#fld-qic.quasilik">quasiLik</a> : real, <a href="#fld-qic.traceterm">traceTerm</a> : real}
  val <a href="#val-geesummary">geeSummary</a> : gee_fit -&gt; {
    <a href="#fld-geesummary.n">n</a> : int,
    <a href="#fld-geesummary.nclusters">nClusters</a> : int,
    <a href="#fld-geesummary.minclustersize">minClusterSize</a> : int,
    <a href="#fld-geesummary.maxclustersize">maxClusterSize</a> : int,
    <a href="#fld-geesummary.p">p</a> : int,
    <a href="#fld-geesummary.scale">scale</a> : real,
    <a href="#fld-geesummary.alphacorr">alphaCorr</a> : real option,
    <a href="#fld-geesummary.qic">qic</a> : real,
    <a href="#fld-geesummary.qicu">qicu</a> : real,
    <a href="#fld-geesummary.iterations">iterations</a> : int,
    <a href="#fld-geesummary.converged">converged</a> : bool
  }
  val <a href="#val-predictgee">predictGee</a> : gee_fit -&gt; {
    <a href="#fld-predictgee.xnew">xNew</a> : Tensor.f64,
    <a href="#fld-predictgee.offsetnew">offsetNew</a> : Tensor.f64 option,
    <a href="#fld-predictgee.kind">kind</a> : string
  } -&gt; {value : Tensor.f64, se : Tensor.f64}
end
</pre>

### <a name="type-cov_struct"></a>`cov_struct`

```sml
datatype cov_struct =
    CovUnstructured
  | CovDiag
  | CovCompoundSym
  | CovAr1
```

Covariance structure for multi-dimensional random effects within a grouping factor.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-covunstructured"></a>`CovUnstructured` |  | General symmetric positive-semidefinite covariance matrix. |
| <a name="con-covdiag"></a>`CovDiag` |  | Independent diagonal random-effect variances with zero covariances. |
| <a name="con-covcompoundsym"></a>`CovCompoundSym` |  | Compound symmetry with common variance and constant off-diagonal correlation. |
| <a name="con-covar1"></a>`CovAr1` |  | First-order autoregressive covariance `tau^2 * rho^\|i - j\|`. |

### <a name="type-random_spec"></a>`random_spec`

```sml
datatype random_spec =
    RandomIntercept of {
      name : string,
      group : Tensor.i64
    }
  | RandomSlope of {
      name : string,
      group : Tensor.i64,
      z : Tensor.f64,
      covStruct : cov_struct,
      slopeNames : string vector option
    }
  | Nested of {
      name : string,
      groups : Tensor.i64 list,
      z : Tensor.f64 option,
      covStruct : cov_struct,
      slopeNames : string vector option
    }
  | Crossed of random_spec list
```

Random-effects term specification supporting intercepts, slopes, nested, and crossed grouping.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-randomintercept"></a>`RandomIntercept` | `{ name : string, group : Tensor.i64 }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-randomintercept.name"></a>`name` | `string` | Term label for summaries and extracted random effects. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-randomintercept.group"></a>`group` | `Tensor.i64` | 1-D `[n]` grouping factor IDs. |
| <a name="con-randomslope"></a>`RandomSlope` | `{ name : string, group : Tensor.i64, z : Tensor.f64, covStruct : cov_struct, slopeNames : string vector option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-randomslope.name"></a>`name` | `string` | Term label for summaries and extracted random effects. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-randomslope.group"></a>`group` | `Tensor.i64` | 1-D `[n]` grouping factor IDs. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-randomslope.z"></a>`z` | `Tensor.f64` | `[n, q]` random-effect design columns (e.g., `[1.0, x]`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-randomslope.covstruct"></a>`covStruct` | `cov_struct` | Covariance structure across the `q` random columns. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-randomslope.slopenames"></a>`slopeNames` | `string vector option` | Optional length-`q` names for the random-effect columns. |
| <a name="con-nested"></a>`Nested` | `{ name : string, groups : Tensor.i64 list, z : Tensor.f64 option, covStruct : cov_struct, slopeNames : string vector option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nested.name"></a>`name` | `string` | Base term label for the nested hierarchy. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nested.groups"></a>`groups` | `Tensor.i64 list` | Outer-to-inner `[n]` grouping tensors `[g1, g2, ...]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nested.z"></a>`z` | `Tensor.f64 option` | Optional `[n, q]` random-effect design (`NONE` \=\> intercept only). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nested.covstruct"></a>`covStruct` | `cov_struct` | Covariance structure at each nested level. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nested.slopenames"></a>`slopeNames` | `string vector option` | Optional length-`q` names for the random-effect columns. |
| <a name="con-crossed"></a>`Crossed` | `random_spec list` | Explicit grouping of crossed random-effect terms. |

### <a name="type-df_method"></a>`df_method`

```sml
datatype df_method =
    DfAsymptotic
  | DfSatterthwaite
  | DfKenwardRoger
```

Degrees-of-freedom approximation method for linear mixed-model fixed-effect tests.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dfasymptotic"></a>`DfAsymptotic` |  | Asymptotic normal Wald z-test with `df = NONE`. |
| <a name="con-dfsatterthwaite"></a>`DfSatterthwaite` |  | Satterthwaite (1996) denominator df via variance-component Hessian. |
| <a name="con-dfkenwardroger"></a>`DfKenwardRoger` |  | Kenward-Roger (1997) bias-adjusted covariance and F-df. |

### <a name="type-gee_corr"></a>`gee_corr`

```sml
datatype gee_corr =
    Indep
  | Exch
  | Ar1
  | Unstruct
```

Working correlation structure for Generalized Estimating Equations ([`fitGee`](#val-fitgee)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-indep"></a>`Indep` |  | Independence working correlation `I`. |
| <a name="con-exch"></a>`Exch` |  | Exchangeable (equicorrelated) working correlation. |
| <a name="con-ar1"></a>`Ar1` |  | First-order autoregressive working correlation `alpha^\|t_i - t_j\|`. |
| <a name="con-unstruct"></a>`Unstruct` |  | Unstructured symmetric working correlation across cluster positions. |

### <a name="type-fixed_effect_row"></a>`fixed_effect_row`

```sml
type fixed_effect_row = {
  name : string,
  estimate : real,
  se : real,
  df : real option,
  stat : real,
  pValue : real,
  ciLo : real,
  ciHi : real
}
```

Fixed-effect inference table row for linear and generalized mixed models.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fixed_effect_row.name"></a>`name` | `string` |  |
| <a name="fld-fixed_effect_row.estimate"></a>`estimate` | `real` |  |
| <a name="fld-fixed_effect_row.se"></a>`se` | `real` |  |
| <a name="fld-fixed_effect_row.df"></a>`df` | `real option` |  |
| <a name="fld-fixed_effect_row.stat"></a>`stat` | `real` |  |
| <a name="fld-fixed_effect_row.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-fixed_effect_row.cilo"></a>`ciLo` | `real` |  |
| <a name="fld-fixed_effect_row.cihi"></a>`ciHi` | `real` |  |

### <a name="type-var_comp_row"></a>`var_comp_row`

```sml
type var_comp_row = {
  termName : string,
  colNames : string vector,
  cov : Tensor.f64,
  corr : Tensor.f64,
  sd : Tensor.f64
}
```

Variance-component estimate row for a random term or residual variance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-var_comp_row.termname"></a>`termName` | `string` |  |
| <a name="fld-var_comp_row.colnames"></a>`colNames` | `string vector` |  |
| <a name="fld-var_comp_row.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-var_comp_row.corr"></a>`corr` | `Tensor.f64` |  |
| <a name="fld-var_comp_row.sd"></a>`sd` | `Tensor.f64` |  |

### <a name="type-random_effect_block"></a>`random_effect_block`

```sml
type random_effect_block = {
  termName : string,
  groupLabels : Tensor.i64,
  colNames : string vector,
  estimates : Tensor.f64,
  condVar : Tensor.f64
}
```

Best linear unbiased predictions (BLUPs) and conditional posterior variances for one random term.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-random_effect_block.termname"></a>`termName` | `string` |  |
| <a name="fld-random_effect_block.grouplabels"></a>`groupLabels` | `Tensor.i64` |  |
| <a name="fld-random_effect_block.colnames"></a>`colNames` | `string vector` |  |
| <a name="fld-random_effect_block.estimates"></a>`estimates` | `Tensor.f64` |  |
| <a name="fld-random_effect_block.condvar"></a>`condVar` | `Tensor.f64` |  |

### <a name="type-lmer_fit"></a>`lmer_fit`

```sml
type lmer_fit
```

Fitted linear mixed-effects model ([`fitLmer`](#val-fitlmer)).

### <a name="type-glmer_fit"></a>`glmer_fit`

```sml
type glmer_fit
```

Fitted generalized linear mixed-effects model ([`fitGlmer`](#val-fitglmer)).

### <a name="type-gee_fit"></a>`gee_fit`

```sml
type gee_fit
```

Fitted generalized estimating equations model ([`fitGee`](#val-fitgee)).

## Linear Mixed-Effects Models (\`lmer\`)

### <a name="val-fitlmer"></a>`fitLmer`

```sml
val fitLmer : {
  reml : bool,
  x : Tensor.f64,
  y : Tensor.f64,
  random : random_spec list,
  weights : Tensor.f64 option,
  offset : Tensor.f64 option,
  featureNames : string vector option,
  maxIter : int,
  tol : real,
  alpha : real
} -> lmer_fit
```

`fitLmer spec` fits a linear mixed-effects model by sparse-Cholesky profiled REML or ML.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite/empty inputs, shape mismatch, rank-deficient `x`, invalid config, or convergence failure.

**Example** `let val d = StatsDataset.makeMixedData {nGroups = 6, nPerGroup = 5, nFeatures = 2, randomSlope = false, tau0 = 1.0, tau1 = 0.0, sigma = 0.5, seed = 0w1} val f = fitLmer {reml = true, x = #x d, y = #y d, random = [RandomIntercept {name = "grp", group = #group d}], weights = NONE, offset = NONE, featureNames = NONE, maxIter = 200, tol = 1.0e~8, alpha = 0.05} in #converged (summaryLmer f) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitlmer.reml"></a>`reml` | `bool` |  |
| <a name="fld-fitlmer.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitlmer.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitlmer.random"></a>`random` | `random_spec list` |  |
| <a name="fld-fitlmer.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-fitlmer.offset"></a>`offset` | `Tensor.f64 option` |  |
| <a name="fld-fitlmer.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitlmer.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitlmer.tol"></a>`tol` | `real` |  |
| <a name="fld-fitlmer.alpha"></a>`alpha` | `real` |  |

### <a name="val-fixedeffects"></a>`fixedEffects`

```sml
val fixedEffects : df_method -> lmer_fit -> fixed_effect_row vector
```

`fixedEffects method fit` returns fixed-effect estimates, SEs, df, statistics, p-values, and CIs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if degrees-of-freedom covariance computation fails numerically.

### <a name="val-randomeffects"></a>`randomEffects`

```sml
val randomEffects : lmer_fit -> random_effect_block vector
```

`randomEffects fit` returns conditional modes (BLUPs) and posterior variances for each random term.

### <a name="val-variancecomponents"></a>`varianceComponents`

```sml
val varianceComponents : lmer_fit -> var_comp_row vector
```

`varianceComponents fit` returns estimated covariance, correlation, and SD matrices for each term and residual.

### <a name="val-icc"></a>`icc`

```sml
val icc : lmer_fit -> {adjusted : real, unadjusted : real}
```

`icc fit` computes adjusted (conditional) and unadjusted (marginal) intraclass correlation coefficients.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-icc.adjusted"></a>`adjusted` | `real` |  |
| <a name="fld-icc.unadjusted"></a>`unadjusted` | `real` |  |

### <a name="val-remlgradientnorm"></a>`remlGradientNorm`

```sml
val remlGradientNorm : lmer_fit -> real
```

`remlGradientNorm fit` returns the infinity norm of the profiled REML/ML gradient at the fitted `theta`.

### <a name="val-lrtlmer"></a>`lrtLmer`

```sml
val lrtLmer : lmer_fit * lmer_fit -> {stat : real, df : int, pValue : real}
```

`lrtLmer (fit1, fit2)` compares two nested linear mixed-effects models by chi-square likelihood ratio test.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if sample sizes differ or parameter counts are equal.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lrtlmer.stat"></a>`stat` | `real` |  |
| <a name="fld-lrtlmer.df"></a>`df` | `int` |  |
| <a name="fld-lrtlmer.pvalue"></a>`pValue` | `real` |  |

### <a name="val-bootstraplrtlmer"></a>`bootstrapLrtLmer`

```sml
val bootstrapLrtLmer : {nBoot : int, seed : Word64.word} -> {
  nullFit : lmer_fit,
  altFit : lmer_fit
} -> {observedStat : real, pValue : real, bootStats : Tensor.f64}
```

`bootstrapLrtLmer cfg pair` runs a parametric bootstrap LRT simulating under `nullFit` and refitting both models.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `nBoot <= 0`, `nBoot` exceeds limits, or models differ in sample size.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bootstraplrtlmer.nboot"></a>`nBoot` | `int` |  |
| <a name="fld-bootstraplrtlmer.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-predictlmer"></a>`predictLmer`

```sml
val predictLmer : lmer_fit -> {
  xNew : Tensor.f64,
  randomNew : random_spec list option,
  allowNewLevels : bool,
  offsetNew : Tensor.f64 option
} -> {mean : Tensor.f64, fixedOnly : Tensor.f64, seFixed : Tensor.f64}
```

`predictLmer fit spec` predicts marginal (`fixedOnly`) and conditional (`mean`) responses with fixed-effect SEs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-finite inputs, or unseen group levels when `allowNewLevels = false`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-predictlmer.xnew"></a>`xNew` | `Tensor.f64` |  |
| <a name="fld-predictlmer.randomnew"></a>`randomNew` | `random_spec list option` |  |
| <a name="fld-predictlmer.allownewlevels"></a>`allowNewLevels` | `bool` |  |
| <a name="fld-predictlmer.offsetnew"></a>`offsetNew` | `Tensor.f64 option` |  |

### <a name="val-summarylmer"></a>`summaryLmer`

```sml
val summaryLmer : lmer_fit -> {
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
```

`summaryLmer fit` returns sample counts, residual SD, log-likelihood/REML criterion, AIC/BIC, and convergence info.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summarylmer.n"></a>`n` | `int` |  |
| <a name="fld-summarylmer.p"></a>`p` | `int` |  |
| <a name="fld-summarylmer.q"></a>`q` | `int` |  |
| <a name="fld-summarylmer.ngroups"></a>`nGroups` | `int vector` |  |
| <a name="fld-summarylmer.reml"></a>`reml` | `bool` |  |
| <a name="fld-summarylmer.sigma"></a>`sigma` | `real` |  |
| <a name="fld-summarylmer.loglik"></a>`logLik` | `real` |  |
| <a name="fld-summarylmer.deviance"></a>`deviance` | `real` |  |
| <a name="fld-summarylmer.aic"></a>`aic` | `real` |  |
| <a name="fld-summarylmer.bic"></a>`bic` | `real` |  |
| <a name="fld-summarylmer.remlgradientnorm"></a>`remlGradientNorm` | `real` |  |
| <a name="fld-summarylmer.iterations"></a>`iterations` | `int` |  |
| <a name="fld-summarylmer.converged"></a>`converged` | `bool` |  |

### <a name="val-lmerparams"></a>`lmerParams`

```sml
val lmerParams : lmer_fit -> Tensor.f64
```

`lmerParams fit` returns the 1-D `[p]` vector of fixed-effect parameter estimates.

### <a name="val-lmercovparams"></a>`lmerCovParams`

```sml
val lmerCovParams : df_method -> lmer_fit -> Tensor.f64
```

`lmerCovParams method fit` returns the `[p, p]` fixed-effect covariance matrix under `method`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if Kenward-Roger covariance adjustment fails numerically.

### <a name="val-lmerfitted"></a>`lmerFitted`

```sml
val lmerFitted : lmer_fit -> Tensor.f64
```

`lmerFitted fit` returns the 1-D `[n]` vector of conditional fitted values `X * beta + Z * b + offset`.

### <a name="val-lmerresiduals"></a>`lmerResiduals`

```sml
val lmerResiduals : lmer_fit -> Tensor.f64
```

`lmerResiduals fit` returns the 1-D `[n]` vector of conditional response residuals `y - fitted`.

## Generalized Linear Mixed-Effects Models (\`glmer\`)

### <a name="val-fitglmer"></a>`fitGlmer`

```sml
val fitGlmer : {
  family : Glm.family,
  link : Glm.link,
  nAgq : int,
  x : Tensor.f64,
  y : Tensor.f64,
  trials : Tensor.f64 option,
  weights : Tensor.f64 option,
  offset : Tensor.f64 option,
  random : random_spec list,
  featureNames : string vector option,
  maxIter : int,
  tol : real,
  alpha : real
} -> glmer_fit
```

`fitGlmer spec` fits a generalized linear mixed model via inner PIRLS and outer Laplace or AGHQ.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid family/link/`nAgq`, non-finite inputs, shape mismatch, or convergence failure.

**Example** `let val x = Tensor.fromList TensorDtype.f64 ([6, 2], [1.0, 0.0, 1.0, 1.0, 1.0, 0.0, 1.0, 1.0, 1.0, 0.0, 1.0, 1.0]) val y = Tensor.fromList TensorDtype.f64 ([6], [0.0, 1.0, 0.0, 1.0, 1.0, 1.0]) val g = Tensor.fromList TensorDtype.i64 ([6], [0, 0, 1, 1, 2, 2]) val f = fitGlmer {family = Glm.FamBinomial, link = Glm.LinkCanonical, nAgq = 1, x = x, y = y, trials = NONE, weights = NONE, offset = NONE, random = [RandomIntercept {name = "g", group = g}], featureNames = NONE, maxIter = 100, tol = 1.0e~6, alpha = 0.05} in #n (glmerSummary f) = 6 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitglmer.family"></a>`family` | `Glm.family` |  |
| <a name="fld-fitglmer.link"></a>`link` | `Glm.link` |  |
| <a name="fld-fitglmer.nagq"></a>`nAgq` | `int` |  |
| <a name="fld-fitglmer.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitglmer.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitglmer.trials"></a>`trials` | `Tensor.f64 option` |  |
| <a name="fld-fitglmer.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-fitglmer.offset"></a>`offset` | `Tensor.f64 option` |  |
| <a name="fld-fitglmer.random"></a>`random` | `random_spec list` |  |
| <a name="fld-fitglmer.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitglmer.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitglmer.tol"></a>`tol` | `real` |  |
| <a name="fld-fitglmer.alpha"></a>`alpha` | `real` |  |

### <a name="val-glmerfixedeffects"></a>`glmerFixedEffects`

```sml
val glmerFixedEffects : glmer_fit -> fixed_effect_row vector
```

`glmerFixedEffects fit` returns asymptotic fixed-effect estimates, SEs, z-statistics, p-values, and CIs.

### <a name="val-glmerrandomeffects"></a>`glmerRandomEffects`

```sml
val glmerRandomEffects : glmer_fit -> random_effect_block vector
```

`glmerRandomEffects fit` returns conditional modes (BLUPs) and posterior variances for each random term.

### <a name="val-glmervariancecomponents"></a>`glmerVarianceComponents`

```sml
val glmerVarianceComponents : glmer_fit -> var_comp_row vector
```

`glmerVarianceComponents fit` returns random-effect covariance, correlation, and SD matrices.

### <a name="val-glmersummary"></a>`glmerSummary`

```sml
val glmerSummary : glmer_fit -> {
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
```

`glmerSummary fit` returns sample counts, quadrature order `nAgq`, dispersion, log-likelihood, AIC/BIC, and status.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-glmersummary.n"></a>`n` | `int` |  |
| <a name="fld-glmersummary.p"></a>`p` | `int` |  |
| <a name="fld-glmersummary.q"></a>`q` | `int` |  |
| <a name="fld-glmersummary.ngroups"></a>`nGroups` | `int vector` |  |
| <a name="fld-glmersummary.nagq"></a>`nAgq` | `int` |  |
| <a name="fld-glmersummary.dispersion"></a>`dispersion` | `real` |  |
| <a name="fld-glmersummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-glmersummary.deviance"></a>`deviance` | `real` |  |
| <a name="fld-glmersummary.aic"></a>`aic` | `real` |  |
| <a name="fld-glmersummary.bic"></a>`bic` | `real` |  |
| <a name="fld-glmersummary.iterations"></a>`iterations` | `int` |  |
| <a name="fld-glmersummary.converged"></a>`converged` | `bool` |  |

### <a name="val-predictglmer"></a>`predictGlmer`

```sml
val predictGlmer : glmer_fit -> {
  xNew : Tensor.f64,
  randomNew : random_spec list option,
  allowNewLevels : bool,
  offsetNew : Tensor.f64 option,
  kind : string
} -> {value : Tensor.f64, fixedOnly : Tensor.f64, seFixed : Tensor.f64}
```

`predictGlmer fit spec` predicts marginal (`fixedOnly`) and conditional (`value`) responses or link predictors.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `kind`, shape mismatch, non-finite inputs, or unseen groups.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-predictglmer.xnew"></a>`xNew` | `Tensor.f64` |  |
| <a name="fld-predictglmer.randomnew"></a>`randomNew` | `random_spec list option` |  |
| <a name="fld-predictglmer.allownewlevels"></a>`allowNewLevels` | `bool` |  |
| <a name="fld-predictglmer.offsetnew"></a>`offsetNew` | `Tensor.f64 option` |  |
| <a name="fld-predictglmer.kind"></a>`kind` | `string` |  |

## Generalized Estimating Equations (\`gee\`)

### <a name="val-fitgee"></a>`fitGee`

```sml
val fitGee : {
  family : Glm.family,
  link : Glm.link,
  corrStruct : gee_corr,
  x : Tensor.f64,
  y : Tensor.f64,
  group : Tensor.i64,
  time : Tensor.i64 option,
  trials : Tensor.f64 option,
  weights : Tensor.f64 option,
  offset : Tensor.f64 option,
  featureNames : string vector option,
  maxIter : int,
  tol : real,
  alpha : real
} -> gee_fit
```

`fitGee spec` fits marginal GEE regression with working correlation `corrStruct` and Liang-Zeger sandwich SEs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid config, non-finite/empty inputs, shape mismatch, or convergence failure.

**Example** `let val x = Tensor.fromList TensorDtype.f64 ([6, 2], [1.0, 0.0, 1.0, 1.0, 1.0, 0.0, 1.0, 1.0, 1.0, 0.0, 1.0, 1.0]) val y = Tensor.fromList TensorDtype.f64 ([6], [1.0, 2.0, 1.5, 2.5, 1.2, 2.2]) val g = Tensor.fromList TensorDtype.i64 ([6], [0, 0, 1, 1, 2, 2]) val f = fitGee {family = Glm.FamGaussian, link = Glm.LinkCanonical, corrStruct = Exch, x = x, y = y, group = g, time = NONE, trials = NONE, weights = NONE, offset = NONE, featureNames = NONE, maxIter = 50, tol = 1.0e~8, alpha = 0.05} in #converged (geeSummary f) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitgee.family"></a>`family` | `Glm.family` |  |
| <a name="fld-fitgee.link"></a>`link` | `Glm.link` |  |
| <a name="fld-fitgee.corrstruct"></a>`corrStruct` | `gee_corr` |  |
| <a name="fld-fitgee.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitgee.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitgee.group"></a>`group` | `Tensor.i64` |  |
| <a name="fld-fitgee.time"></a>`time` | `Tensor.i64 option` |  |
| <a name="fld-fitgee.trials"></a>`trials` | `Tensor.f64 option` |  |
| <a name="fld-fitgee.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-fitgee.offset"></a>`offset` | `Tensor.f64 option` |  |
| <a name="fld-fitgee.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitgee.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitgee.tol"></a>`tol` | `real` |  |
| <a name="fld-fitgee.alpha"></a>`alpha` | `real` |  |

### <a name="val-geecoeftable"></a>`geeCoefTable`

```sml
val geeCoefTable : gee_fit -> Regression.coef_row vector
```

`geeCoefTable fit` returns parameter estimates, Liang-Zeger sandwich SEs, z-statistics, p-values, and CIs.

### <a name="val-geenaivecov"></a>`geeNaiveCov`

```sml
val geeNaiveCov : gee_fit -> Tensor.f64
```

`geeNaiveCov fit` returns the `[p, p]` model-based (naive) parameter covariance matrix.

### <a name="val-geerobustcov"></a>`geeRobustCov`

```sml
val geeRobustCov : gee_fit -> Tensor.f64
```

`geeRobustCov fit` returns the `[p, p]` Liang-Zeger cluster-robust sandwich covariance matrix.

### <a name="val-geeworkingcorr"></a>`geeWorkingCorr`

```sml
val geeWorkingCorr : gee_fit -> Tensor.f64
```

`geeWorkingCorr fit` returns the estimated `[mMax, mMax]` working correlation matrix.

### <a name="val-qic"></a>`qic`

```sml
val qic : gee_fit -> {qic : real, qicu : real, quasiLik : real, traceTerm : real}
```

`qic fit` returns Pan's (2001) QIC, QICu, independence quasi-likelihood, and trace penalty term.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qic.qic"></a>`qic` | `real` |  |
| <a name="fld-qic.qicu"></a>`qicu` | `real` |  |
| <a name="fld-qic.quasilik"></a>`quasiLik` | `real` |  |
| <a name="fld-qic.traceterm"></a>`traceTerm` | `real` |  |

### <a name="val-geesummary"></a>`geeSummary`

```sml
val geeSummary : gee_fit -> {
  n : int,
  nClusters : int,
  minClusterSize : int,
  maxClusterSize : int,
  p : int,
  scale : real,
  alphaCorr : real option,
  qic : real,
  qicu : real,
  iterations : int,
  converged : bool
}
```

`geeSummary fit` returns cluster counts, scale parameter, estimated correlation parameter, QIC/QICu, and status.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-geesummary.n"></a>`n` | `int` |  |
| <a name="fld-geesummary.nclusters"></a>`nClusters` | `int` |  |
| <a name="fld-geesummary.minclustersize"></a>`minClusterSize` | `int` |  |
| <a name="fld-geesummary.maxclustersize"></a>`maxClusterSize` | `int` |  |
| <a name="fld-geesummary.p"></a>`p` | `int` |  |
| <a name="fld-geesummary.scale"></a>`scale` | `real` |  |
| <a name="fld-geesummary.alphacorr"></a>`alphaCorr` | `real option` |  |
| <a name="fld-geesummary.qic"></a>`qic` | `real` |  |
| <a name="fld-geesummary.qicu"></a>`qicu` | `real` |  |
| <a name="fld-geesummary.iterations"></a>`iterations` | `int` |  |
| <a name="fld-geesummary.converged"></a>`converged` | `bool` |  |

### <a name="val-predictgee"></a>`predictGee`

```sml
val predictGee : gee_fit -> {
  xNew : Tensor.f64,
  offsetNew : Tensor.f64 option,
  kind : string
} -> {value : Tensor.f64, se : Tensor.f64}
```

`predictGee fit spec` computes marginal `"response"` or `"link"` predictions and Liang-Zeger sandwich SEs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `kind`, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-predictgee.xnew"></a>`xNew` | `Tensor.f64` |  |
| <a name="fld-predictgee.offsetnew"></a>`offsetNew` | `Tensor.f64 option` |  |
| <a name="fld-predictgee.kind"></a>`kind` | `string` |  |

---

<sub>Generated by runedoc from lib/stats/mixed\_effects\_sig.sml; do not edit.</sub>
