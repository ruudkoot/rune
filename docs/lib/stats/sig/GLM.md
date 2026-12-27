# signature GLM

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **GLM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/stats/glm\_sig.sml](../../../../lib/stats/glm_sig.sml) |

## Synopsis

```sml
signature GLM
structure Glm :> GLM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Glm`](../str/Glm.md) | Generalized Linear Models (IRLS across 13 exponential-dispersion, quasi-likelihood, Tweedie, Beta, zero-inflated, and hurdle families), profile likelihood confidence intervals, marginal effects, and discrete-choice / censored models (Multinomial Logit, Ordinal, Tobit, Heckman). | [lib/stats/glm.sml](../../../../lib/stats/glm.sml) |

Generalized Linear Models (IRLS across 13 exponential-dispersion,
quasi-likelihood, Tweedie, Beta, zero-inflated, and hurdle families), profile
likelihood confidence intervals, marginal effects, and discrete-choice /
censored models (Multinomial Logit, Ordinal, Tobit, Heckman).

## Contents

[Generalized Linear Models](#generalized-linear-models) &middot;
[Discrete-Choice &amp; Censored Models](#discrete-choice--censored-models)

## Interface

<pre>
signature GLM =
sig
  datatype <a href="#type-link">link</a> =
      <a href="#con-linkcanonical">LinkCanonical</a>
    | <a href="#con-linkidentity">LinkIdentity</a>
    | <a href="#con-linklog">LinkLog</a>
    | <a href="#con-linklogit">LinkLogit</a>
    | <a href="#con-linkprobit">LinkProbit</a>
    | <a href="#con-linkcloglog">LinkCloglog</a>
    | <a href="#con-linkcauchit">LinkCauchit</a>
    | <a href="#con-linkinverse">LinkInverse</a>
    | <a href="#con-linkinversesq">LinkInverseSq</a>
    | <a href="#con-linksqrt">LinkSqrt</a>
    | <a href="#con-linkpower">LinkPower</a> of real
  datatype <a href="#type-family">family</a> =
      <a href="#con-famgaussian">FamGaussian</a>
    | <a href="#con-fambinomial">FamBinomial</a>
    | <a href="#con-famquasibinomial">FamQuasiBinomial</a>
    | <a href="#con-fampoisson">FamPoisson</a>
    | <a href="#con-famquasipoisson">FamQuasiPoisson</a>
    | <a href="#con-famnegbin">FamNegBin</a> of real option
    | <a href="#con-famgamma">FamGamma</a>
    | <a href="#con-faminversegaussian">FamInverseGaussian</a>
    | <a href="#con-famtweedie">FamTweedie</a> of real
    | <a href="#con-fambeta">FamBeta</a>
    | <a href="#con-famzeroinflatedpoisson">FamZeroInflatedPoisson</a>
    | <a href="#con-famzeroinflatednegbin">FamZeroInflatedNegBin</a>
    | <a href="#con-famhurdlepoisson">FamHurdlePoisson</a>
    | <a href="#con-famhurdlenegbin">FamHurdleNegBin</a>
  datatype <a href="#type-residual_kind">residual_kind</a> =
      <a href="#con-residresponse">ResidResponse</a>
    | <a href="#con-residpearson">ResidPearson</a>
    | <a href="#con-residdeviance">ResidDeviance</a>
    | <a href="#con-residworking">ResidWorking</a>
    | <a href="#con-residanscombe">ResidAnscombe</a>
    | <a href="#con-residquantile">ResidQuantile</a>
  type <a href="#type-glm_fit">glm_fit</a>
  type <a href="#type-mnlogit_fit">mnlogit_fit</a>
  type <a href="#type-ordinal_fit">ordinal_fit</a>
  type <a href="#type-tobit_fit">tobit_fit</a>
  type <a href="#type-heckman_fit">heckman_fit</a>
  val <a href="#val-fit">fit</a> : {
    <a href="#fld-fit.family">family</a> : family,
    <a href="#fld-fit.link">link</a> : link,
    <a href="#fld-fit.x">x</a> : Tensor.f64,
    <a href="#fld-fit.y">y</a> : Tensor.f64,
    <a href="#fld-fit.trials">trials</a> : Tensor.f64 option,
    <a href="#fld-fit.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-fit.offset">offset</a> : Tensor.f64 option,
    <a href="#fld-fit.xinflate">xInflate</a> : Tensor.f64 option,
    <a href="#fld-fit.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fit.covtype">covType</a> : Regression.cov_type,
    <a href="#fld-fit.maxiter">maxIter</a> : int,
    <a href="#fld-fit.tol">tol</a> : real,
    <a href="#fld-fit.alpha">alpha</a> : real
  } -&gt; glm_fit
  val <a href="#val-coeftable">coefTable</a> : glm_fit -&gt; Regression.coef_row vector
  val <a href="#val-profileci">profileCi</a> : {<a href="#fld-profileci.paramidx">paramIdx</a> : int, <a href="#fld-profileci.alpha">alpha</a> : real} -&gt; glm_fit -&gt; real * real
  val <a href="#val-residuals">residuals</a> : residual_kind -&gt; glm_fit -&gt; Tensor.f64
  val <a href="#val-summary">summary</a> : glm_fit -&gt; {
    <a href="#fld-summary.n">n</a> : int,
    <a href="#fld-summary.dfnull">dfNull</a> : int,
    <a href="#fld-summary.dfresid">dfResid</a> : int,
    <a href="#fld-summary.deviance">deviance</a> : real,
    <a href="#fld-summary.nulldeviance">nullDeviance</a> : real,
    <a href="#fld-summary.pearsonchi2">pearsonChi2</a> : real,
    <a href="#fld-summary.dispersion">dispersion</a> : real,
    <a href="#fld-summary.theta">theta</a> : real option,
    <a href="#fld-summary.loglik">logLik</a> : real,
    <a href="#fld-summary.aic">aic</a> : real,
    <a href="#fld-summary.aicc">aicc</a> : real,
    <a href="#fld-summary.bic">bic</a> : real,
    <a href="#fld-summary.pseudor2mcfadden">pseudoR2McFadden</a> : real,
    <a href="#fld-summary.pseudor2nagelkerke">pseudoR2Nagelkerke</a> : real,
    <a href="#fld-summary.iterations">iterations</a> : int,
    <a href="#fld-summary.converged">converged</a> : bool
  }
  val <a href="#val-predict">predict</a> : glm_fit -&gt; {
    <a href="#fld-predict.xnew">xNew</a> : Tensor.f64,
    <a href="#fld-predict.offsetnew">offsetNew</a> : Tensor.f64 option,
    <a href="#fld-predict.kind">kind</a> : string
  } -&gt; {value : Tensor.f64, se : Tensor.f64}
  val <a href="#val-likelihoodratiotest">likelihoodRatioTest</a> : glm_fit * glm_fit -&gt; {<a href="#fld-likelihoodratiotest.stat">stat</a> : real, <a href="#fld-likelihoodratiotest.df">df</a> : int, <a href="#fld-likelihoodratiotest.pvalue">pValue</a> : real}
  val <a href="#val-marginaleffects">marginalEffects</a> : {<a href="#fld-marginaleffects.kind">kind</a> : string} -&gt; glm_fit -&gt; Regression.coef_row vector
  val <a href="#val-fitmultinomiallogit">fitMultinomialLogit</a> : {
    <a href="#fld-fitmultinomiallogit.x">x</a> : Tensor.f64,
    <a href="#fld-fitmultinomiallogit.y">y</a> : Tensor.i64,
    <a href="#fld-fitmultinomiallogit.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitmultinomiallogit.maxiter">maxIter</a> : int,
    <a href="#fld-fitmultinomiallogit.tol">tol</a> : real
  } -&gt; mnlogit_fit
  val <a href="#val-mnlogitcoeftable">mnlogitCoefTable</a> : mnlogit_fit -&gt; Regression.coef_row vector
  val <a href="#val-mnlogitsummary">mnlogitSummary</a> : mnlogit_fit -&gt; {
    <a href="#fld-mnlogitsummary.n">n</a> : int,
    <a href="#fld-mnlogitsummary.nclasses">nClasses</a> : int,
    <a href="#fld-mnlogitsummary.dfresid">dfResid</a> : int,
    <a href="#fld-mnlogitsummary.loglik">logLik</a> : real,
    <a href="#fld-mnlogitsummary.nullloglik">nullLogLik</a> : real,
    <a href="#fld-mnlogitsummary.aic">aic</a> : real,
    <a href="#fld-mnlogitsummary.bic">bic</a> : real,
    <a href="#fld-mnlogitsummary.pseudor2mcfadden">pseudoR2McFadden</a> : real,
    <a href="#fld-mnlogitsummary.iterations">iterations</a> : int,
    <a href="#fld-mnlogitsummary.converged">converged</a> : bool
  }
  val <a href="#val-mnlogitpredict">mnlogitPredict</a> : mnlogit_fit -&gt; Tensor.f64 -&gt; {<a href="#fld-mnlogitpredict.probs">probs</a> : Tensor.f64, <a href="#fld-mnlogitpredict.classes">classes</a> : Tensor.i64}
  val <a href="#val-fitordinal">fitOrdinal</a> : {
    <a href="#fld-fitordinal.link">link</a> : link,
    <a href="#fld-fitordinal.x">x</a> : Tensor.f64,
    <a href="#fld-fitordinal.y">y</a> : Tensor.i64,
    <a href="#fld-fitordinal.featurenames">featureNames</a> : string vector option,
    <a href="#fld-fitordinal.maxiter">maxIter</a> : int,
    <a href="#fld-fitordinal.tol">tol</a> : real
  } -&gt; ordinal_fit
  val <a href="#val-ordinalcoeftable">ordinalCoefTable</a> : ordinal_fit -&gt; Regression.coef_row vector
  val <a href="#val-ordinalsummary">ordinalSummary</a> : ordinal_fit -&gt; {
    <a href="#fld-ordinalsummary.n">n</a> : int,
    <a href="#fld-ordinalsummary.nclasses">nClasses</a> : int,
    <a href="#fld-ordinalsummary.dfresid">dfResid</a> : int,
    <a href="#fld-ordinalsummary.loglik">logLik</a> : real,
    <a href="#fld-ordinalsummary.nullloglik">nullLogLik</a> : real,
    <a href="#fld-ordinalsummary.aic">aic</a> : real,
    <a href="#fld-ordinalsummary.bic">bic</a> : real,
    <a href="#fld-ordinalsummary.iterations">iterations</a> : int,
    <a href="#fld-ordinalsummary.converged">converged</a> : bool
  }
  val <a href="#val-ordinalpredict">ordinalPredict</a> : ordinal_fit -&gt; Tensor.f64 -&gt; {<a href="#fld-ordinalpredict.probs">probs</a> : Tensor.f64, <a href="#fld-ordinalpredict.classes">classes</a> : Tensor.i64}
  val <a href="#val-fittobit">fitTobit</a> : {
    <a href="#fld-fittobit.lower">lower</a> : real option,
    <a href="#fld-fittobit.upper">upper</a> : real option,
    <a href="#fld-fittobit.x">x</a> : Tensor.f64,
    <a href="#fld-fittobit.y">y</a> : Tensor.f64,
    <a href="#fld-fittobit.featurenames">featureNames</a> : string vector option
  } -&gt; tobit_fit
  val <a href="#val-tobitcoeftable">tobitCoefTable</a> : tobit_fit -&gt; Regression.coef_row vector
  val <a href="#val-tobitsummary">tobitSummary</a> : tobit_fit -&gt; {
    <a href="#fld-tobitsummary.n">n</a> : int,
    <a href="#fld-tobitsummary.nleftcensored">nLeftCensored</a> : int,
    <a href="#fld-tobitsummary.nrightcensored">nRightCensored</a> : int,
    <a href="#fld-tobitsummary.nuncensored">nUncensored</a> : int,
    <a href="#fld-tobitsummary.sigma">sigma</a> : real,
    <a href="#fld-tobitsummary.loglik">logLik</a> : real,
    <a href="#fld-tobitsummary.aic">aic</a> : real,
    <a href="#fld-tobitsummary.bic">bic</a> : real,
    <a href="#fld-tobitsummary.converged">converged</a> : bool
  }
  val <a href="#val-tobitpredict">tobitPredict</a> : tobit_fit -&gt; Tensor.f64 -&gt; {<a href="#fld-tobitpredict.latent">latent</a> : Tensor.f64, <a href="#fld-tobitpredict.expected">expected</a> : Tensor.f64, <a href="#fld-tobitpredict.se">se</a> : Tensor.f64}
  val <a href="#val-fitheckman">fitHeckman</a> : {
    <a href="#fld-fitheckman.method">method</a> : string,
    <a href="#fld-fitheckman.xoutcome">xOutcome</a> : Tensor.f64,
    <a href="#fld-fitheckman.youtcome">yOutcome</a> : Tensor.f64,
    <a href="#fld-fitheckman.xselect">xSelect</a> : Tensor.f64,
    <a href="#fld-fitheckman.selected">selected</a> : Tensor.i64
  } -&gt; heckman_fit
  val <a href="#val-heckmancoeftable">heckmanCoefTable</a> : heckman_fit -&gt; Regression.coef_row vector
  val <a href="#val-heckmansummary">heckmanSummary</a> : heckman_fit -&gt; {
    <a href="#fld-heckmansummary.n">n</a> : int,
    <a href="#fld-heckmansummary.nselected">nSelected</a> : int,
    <a href="#fld-heckmansummary.sigma">sigma</a> : real,
    <a href="#fld-heckmansummary.rho">rho</a> : real,
    <a href="#fld-heckmansummary.lambdaimr">lambdaImr</a> : real,
    <a href="#fld-heckmansummary.lambdase">lambdaSe</a> : real,
    <a href="#fld-heckmansummary.lambdapvalue">lambdaPValue</a> : real,
    <a href="#fld-heckmansummary.loglik">logLik</a> : real option,
    <a href="#fld-heckmansummary.converged">converged</a> : bool
  }
  val <a href="#val-heckmanpredict">heckmanPredict</a> : heckman_fit -&gt; {
    <a href="#fld-heckmanpredict.xoutcomenew">xOutcomeNew</a> : Tensor.f64,
    <a href="#fld-heckmanpredict.xselectnew">xSelectNew</a> : Tensor.f64 option
  } -&gt; {outcome : Tensor.f64, selectionProb : Tensor.f64}
end
</pre>

### <a name="type-link"></a>`link`

```sml
datatype link =
    LinkCanonical
  | LinkIdentity
  | LinkLog
  | LinkLogit
  | LinkProbit
  | LinkCloglog
  | LinkCauchit
  | LinkInverse
  | LinkInverseSq
  | LinkSqrt
  | LinkPower of real
```

Link function mapping response mean `mu` to linear predictor `eta`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linkcanonical"></a>`LinkCanonical` |  | Canonical link associated with the selected family. |
| <a name="con-linkidentity"></a>`LinkIdentity` |  | Identity link `eta = mu`. |
| <a name="con-linklog"></a>`LinkLog` |  | Logarithm link `eta = ln(mu)` for `mu > 0`. |
| <a name="con-linklogit"></a>`LinkLogit` |  | Logit link `eta = ln(mu / (1 - mu))` for `mu in (0, 1)`. |
| <a name="con-linkprobit"></a>`LinkProbit` |  | Probit link `eta = Phi^{-1}(mu)` for `mu in (0, 1)`. |
| <a name="con-linkcloglog"></a>`LinkCloglog` |  | Complementary log-log link `eta = ln(-ln(1 - mu))` for `mu in (0, 1)`. |
| <a name="con-linkcauchit"></a>`LinkCauchit` |  | Cauchit link `eta = tan(pi * (mu - 0.5))` for `mu in (0, 1)`. |
| <a name="con-linkinverse"></a>`LinkInverse` |  | Inverse link `eta = 1 / mu` for `mu > 0`. |
| <a name="con-linkinversesq"></a>`LinkInverseSq` |  | Inverse-squared link `eta = 1 / mu^2` for `mu > 0`. |
| <a name="con-linksqrt"></a>`LinkSqrt` |  | Square-root link `eta = sqrt(mu)` for `mu > 0`. |
| <a name="con-linkpower"></a>`LinkPower` | `real` | Power link `eta = mu^p` (`eta = ln(mu)` when `p = 0`). |

### <a name="type-family"></a>`family`

```sml
datatype family =
    FamGaussian
  | FamBinomial
  | FamQuasiBinomial
  | FamPoisson
  | FamQuasiPoisson
  | FamNegBin of real option
  | FamGamma
  | FamInverseGaussian
  | FamTweedie of real
  | FamBeta
  | FamZeroInflatedPoisson
  | FamZeroInflatedNegBin
  | FamHurdlePoisson
  | FamHurdleNegBin
```

Response distribution family for generalized linear models.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-famgaussian"></a>`FamGaussian` |  | Normal family with unit variance function `V(mu) = 1`. |
| <a name="con-fambinomial"></a>`FamBinomial` |  | Binomial family with `V(mu) = mu * (1 - mu)` and fixed dispersion `1`. |
| <a name="con-famquasibinomial"></a>`FamQuasiBinomial` |  | Quasi-binomial family estimating overdispersion from Pearson chi-square. |
| <a name="con-fampoisson"></a>`FamPoisson` |  | Poisson family with `V(mu) = mu` and fixed dispersion `1`. |
| <a name="con-famquasipoisson"></a>`FamQuasiPoisson` |  | Quasi-Poisson family estimating overdispersion from Pearson chi-square. |
| <a name="con-famnegbin"></a>`FamNegBin` | `real option` | Negative binomial with fixed `SOME theta` or profile-MLE `NONE`. |
| <a name="con-famgamma"></a>`FamGamma` |  | Gamma family with `V(mu) = mu^2`. |
| <a name="con-faminversegaussian"></a>`FamInverseGaussian` |  | Inverse-Gaussian (Wald) family with `V(mu) = mu^3`. |
| <a name="con-famtweedie"></a>`FamTweedie` | `real` | Tweedie family with variance power `p` (`1 < p < 2` or `p > 2`). |
| <a name="con-fambeta"></a>`FamBeta` |  | Mean-precision Beta regression on `(0, 1)` with precision `phi`. |
| <a name="con-famzeroinflatedpoisson"></a>`FamZeroInflatedPoisson` |  | Zero-inflated Poisson mixture of point mass at `0` and Poisson. |
| <a name="con-famzeroinflatednegbin"></a>`FamZeroInflatedNegBin` |  | Zero-inflated negative binomial mixture of point mass at `0` and NB. |
| <a name="con-famhurdlepoisson"></a>`FamHurdlePoisson` |  | Two-part hurdle Poisson model (`logit` zero vs truncated Poisson). |
| <a name="con-famhurdlenegbin"></a>`FamHurdleNegBin` |  | Two-part hurdle negative binomial model (`logit` zero vs truncated NB). |

### <a name="type-residual_kind"></a>`residual_kind`

```sml
datatype residual_kind =
    ResidResponse
  | ResidPearson
  | ResidDeviance
  | ResidWorking
  | ResidAnscombe
  | ResidQuantile
```

Residual definition selector for fitted GLMs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-residresponse"></a>`ResidResponse` |  | Raw response residual `y - mu`. |
| <a name="con-residpearson"></a>`ResidPearson` |  | Pearson residual `(y - mu) / sqrt(V(mu) / w)`. |
| <a name="con-residdeviance"></a>`ResidDeviance` |  | Signed deviance residual `sgn(y - mu) * sqrt(w * d(y, mu))`. |
| <a name="con-residworking"></a>`ResidWorking` |  | IRLS working residual `(y - mu) / (dmu/deta)`. |
| <a name="con-residanscombe"></a>`ResidAnscombe` |  | Variance-stabilized Anscombe residual. |
| <a name="con-residquantile"></a>`ResidQuantile` |  | Dunn-Smyth randomized quantile residual on normal scale. |

### <a name="type-glm_fit"></a>`glm_fit`

```sml
type glm_fit
```

Fitted generalized linear, zero-inflated, or hurdle model.

### <a name="type-mnlogit_fit"></a>`mnlogit_fit`

```sml
type mnlogit_fit
```

Fitted multinomial logistic regression model.

### <a name="type-ordinal_fit"></a>`ordinal_fit`

```sml
type ordinal_fit
```

Fitted cumulative-link ordinal regression model (`polr`).

### <a name="type-tobit_fit"></a>`tobit_fit`

```sml
type tobit_fit
```

Fitted censored normal Tobit regression model.

### <a name="type-heckman_fit"></a>`heckman_fit`

```sml
type heckman_fit
```

Fitted Heckman sample-selection model (two-step or full MLE).

## Generalized Linear Models

### <a name="val-fit"></a>`fit`

```sml
val fit : {
  family : family,
  link : link,
  x : Tensor.f64,
  y : Tensor.f64,
  trials : Tensor.f64 option,
  weights : Tensor.f64 option,
  offset : Tensor.f64 option,
  xInflate : Tensor.f64 option,
  featureNames : string vector option,
  covType : Regression.cov_type,
  maxIter : int,
  tol : real,
  alpha : real
} -> glm_fit
```

`fit spec` fits a generalized linear, Beta, zero-inflated, or hurdle model by IRLS or MLE.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid configuration, non-finite/empty data, out-of-domain `y`, shape mismatch, or convergence failure.

**Example** `let val x = Tensor.fromList TensorDtype.f64 ([4, 2], [1.0, 0.0, 1.0, 1.0, 1.0, 2.0, 1.0, 3.0]) val y = Tensor.fromList TensorDtype.f64 ([4], [1.0, 2.0, 3.0, 4.0]) in #converged (summary (fit {family = FamGaussian, link = LinkCanonical, x = x, y = y, trials = NONE, weights = NONE, offset = NONE, xInflate = NONE, featureNames = NONE, covType = Regression.CovClassical, maxIter = 50, tol = 1.0e~10, alpha = 0.05})) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fit.family"></a>`family` | `family` |  |
| <a name="fld-fit.link"></a>`link` | `link` |  |
| <a name="fld-fit.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fit.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fit.trials"></a>`trials` | `Tensor.f64 option` |  |
| <a name="fld-fit.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-fit.offset"></a>`offset` | `Tensor.f64 option` |  |
| <a name="fld-fit.xinflate"></a>`xInflate` | `Tensor.f64 option` |  |
| <a name="fld-fit.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fit.covtype"></a>`covType` | `Regression.cov_type` |  |
| <a name="fld-fit.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fit.tol"></a>`tol` | `real` |  |
| <a name="fld-fit.alpha"></a>`alpha` | `real` |  |

### <a name="val-coeftable"></a>`coefTable`

```sml
val coefTable : glm_fit -> Regression.coef_row vector
```

`coefTable fit` returns parameter estimates, standard errors, test statistics, p-values, and CIs.

### <a name="val-profileci"></a>`profileCi`

```sml
val profileCi : {paramIdx : int, alpha : real} -> glm_fit -> real * real
```

`profileCi spec fit` computes a `(1 - alpha)` profile log-likelihood confidence interval for parameter `paramIdx`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `paramIdx` is out of range/aliased, `alpha` is outside `(0, 1)`, or root-finding fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-profileci.paramidx"></a>`paramIdx` | `int` |  |
| <a name="fld-profileci.alpha"></a>`alpha` | `real` |  |

### <a name="val-residuals"></a>`residuals`

```sml
val residuals : residual_kind -> glm_fit -> Tensor.f64
```

`residuals kind fit` computes the `[n]` vector of residuals of type `kind` for `fit`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if quantile residuals cannot be evaluated cleanly.

### <a name="val-summary"></a>`summary`

```sml
val summary : glm_fit -> {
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
```

`summary fit` returns deviance, dispersion, information criteria, pseudo-R-squared, and convergence metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summary.n"></a>`n` | `int` |  |
| <a name="fld-summary.dfnull"></a>`dfNull` | `int` |  |
| <a name="fld-summary.dfresid"></a>`dfResid` | `int` |  |
| <a name="fld-summary.deviance"></a>`deviance` | `real` |  |
| <a name="fld-summary.nulldeviance"></a>`nullDeviance` | `real` |  |
| <a name="fld-summary.pearsonchi2"></a>`pearsonChi2` | `real` |  |
| <a name="fld-summary.dispersion"></a>`dispersion` | `real` |  |
| <a name="fld-summary.theta"></a>`theta` | `real option` |  |
| <a name="fld-summary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-summary.aic"></a>`aic` | `real` |  |
| <a name="fld-summary.aicc"></a>`aicc` | `real` |  |
| <a name="fld-summary.bic"></a>`bic` | `real` |  |
| <a name="fld-summary.pseudor2mcfadden"></a>`pseudoR2McFadden` | `real` |  |
| <a name="fld-summary.pseudor2nagelkerke"></a>`pseudoR2Nagelkerke` | `real` |  |
| <a name="fld-summary.iterations"></a>`iterations` | `int` |  |
| <a name="fld-summary.converged"></a>`converged` | `bool` |  |

### <a name="val-predict"></a>`predict`

```sml
val predict : glm_fit -> {
  xNew : Tensor.f64,
  offsetNew : Tensor.f64 option,
  kind : string
} -> {value : Tensor.f64, se : Tensor.f64}
```

`predict fit spec` computes response (`"response"`) or linear-predictor (`"link"`) predictions and standard errors.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `kind` is invalid, `xNew`/`offsetNew` have wrong shape, or inputs are non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-predict.xnew"></a>`xNew` | `Tensor.f64` |  |
| <a name="fld-predict.offsetnew"></a>`offsetNew` | `Tensor.f64 option` |  |
| <a name="fld-predict.kind"></a>`kind` | `string` |  |

### <a name="val-likelihoodratiotest"></a>`likelihoodRatioTest`

```sml
val likelihoodRatioTest : glm_fit * glm_fit -> {stat : real, df : int, pValue : real}
```

`likelihoodRatioTest (fit1, fit2)` tests nested models via chi-square likelihood ratio statistic `2 * (llFull - llRed)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if models differ in `n`/family, use quasi-likelihood, or have equal parameter counts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-likelihoodratiotest.stat"></a>`stat` | `real` |  |
| <a name="fld-likelihoodratiotest.df"></a>`df` | `int` |  |
| <a name="fld-likelihoodratiotest.pvalue"></a>`pValue` | `real` |  |

### <a name="val-marginaleffects"></a>`marginalEffects`

```sml
val marginalEffects : {kind : string} -> glm_fit -> Regression.coef_row vector
```

`marginalEffects spec fit` computes average (`"ame"`) or at-the-mean (`"mem"`) marginal effects and delta-method SEs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `kind` is not `"ame"` or `"mem"`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-marginaleffects.kind"></a>`kind` | `string` |  |

## Discrete-Choice &amp; Censored Models

### <a name="val-fitmultinomiallogit"></a>`fitMultinomialLogit`

```sml
val fitMultinomialLogit : {
  x : Tensor.f64,
  y : Tensor.i64,
  featureNames : string vector option,
  maxIter : int,
  tol : real
} -> mnlogit_fit
```

`fitMultinomialLogit spec` fits multinomial logistic regression via Newton-Raphson with class `0` as reference.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid config, non-finite/empty inputs, invalid class labels, or convergence failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitmultinomiallogit.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitmultinomiallogit.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-fitmultinomiallogit.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitmultinomiallogit.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitmultinomiallogit.tol"></a>`tol` | `real` |  |

### <a name="val-mnlogitcoeftable"></a>`mnlogitCoefTable`

```sml
val mnlogitCoefTable : mnlogit_fit -> Regression.coef_row vector
```

`mnlogitCoefTable fit` returns non-reference class coefficient estimates, SEs, z-statistics, p-values, and 95% CIs.

### <a name="val-mnlogitsummary"></a>`mnlogitSummary`

```sml
val mnlogitSummary : mnlogit_fit -> {
  n : int,
  nClasses : int,
  dfResid : int,
  logLik : real,
  nullLogLik : real,
  aic : real,
  bic : real,
  pseudoR2McFadden : real,
  iterations : int,
  converged : bool
}
```

`mnlogitSummary fit` returns sample size, class count, log-likelihood, AIC/BIC, McFadden pseudo-R2, and convergence status.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mnlogitsummary.n"></a>`n` | `int` |  |
| <a name="fld-mnlogitsummary.nclasses"></a>`nClasses` | `int` |  |
| <a name="fld-mnlogitsummary.dfresid"></a>`dfResid` | `int` |  |
| <a name="fld-mnlogitsummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-mnlogitsummary.nullloglik"></a>`nullLogLik` | `real` |  |
| <a name="fld-mnlogitsummary.aic"></a>`aic` | `real` |  |
| <a name="fld-mnlogitsummary.bic"></a>`bic` | `real` |  |
| <a name="fld-mnlogitsummary.pseudor2mcfadden"></a>`pseudoR2McFadden` | `real` |  |
| <a name="fld-mnlogitsummary.iterations"></a>`iterations` | `int` |  |
| <a name="fld-mnlogitsummary.converged"></a>`converged` | `bool` |  |

### <a name="val-mnlogitpredict"></a>`mnlogitPredict`

```sml
val mnlogitPredict : mnlogit_fit -> Tensor.f64 -> {probs : Tensor.f64, classes : Tensor.i64}
```

`mnlogitPredict fit xNew` predicts `[m, nClasses]` class probabilities and `[m]` argmax class labels at `xNew`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch or non-finite values in `xNew`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mnlogitpredict.probs"></a>`probs` | `Tensor.f64` |  |
| <a name="fld-mnlogitpredict.classes"></a>`classes` | `Tensor.i64` |  |

### <a name="val-fitordinal"></a>`fitOrdinal`

```sml
val fitOrdinal : {
  link : link,
  x : Tensor.f64,
  y : Tensor.i64,
  featureNames : string vector option,
  maxIter : int,
  tol : real
} -> ordinal_fit
```

`fitOrdinal spec` fits a cumulative-link proportional-odds/probit/cloglog/cauchit ordinal regression model (`polr`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid link/config, constant intercept column, invalid labels, or convergence failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitordinal.link"></a>`link` | `link` |  |
| <a name="fld-fitordinal.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitordinal.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-fitordinal.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-fitordinal.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitordinal.tol"></a>`tol` | `real` |  |

### <a name="val-ordinalcoeftable"></a>`ordinalCoefTable`

```sml
val ordinalCoefTable : ordinal_fit -> Regression.coef_row vector
```

`ordinalCoefTable fit` returns slope and threshold estimates, SEs, z-statistics, p-values, and 95% CIs.

### <a name="val-ordinalsummary"></a>`ordinalSummary`

```sml
val ordinalSummary : ordinal_fit -> {
  n : int,
  nClasses : int,
  dfResid : int,
  logLik : real,
  nullLogLik : real,
  aic : real,
  bic : real,
  iterations : int,
  converged : bool
}
```

`ordinalSummary fit` returns sample size, class count, log-likelihood, AIC, BIC, iterations, and convergence status.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ordinalsummary.n"></a>`n` | `int` |  |
| <a name="fld-ordinalsummary.nclasses"></a>`nClasses` | `int` |  |
| <a name="fld-ordinalsummary.dfresid"></a>`dfResid` | `int` |  |
| <a name="fld-ordinalsummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-ordinalsummary.nullloglik"></a>`nullLogLik` | `real` |  |
| <a name="fld-ordinalsummary.aic"></a>`aic` | `real` |  |
| <a name="fld-ordinalsummary.bic"></a>`bic` | `real` |  |
| <a name="fld-ordinalsummary.iterations"></a>`iterations` | `int` |  |
| <a name="fld-ordinalsummary.converged"></a>`converged` | `bool` |  |

### <a name="val-ordinalpredict"></a>`ordinalPredict`

```sml
val ordinalPredict : ordinal_fit -> Tensor.f64 -> {probs : Tensor.f64, classes : Tensor.i64}
```

`ordinalPredict fit xNew` predicts `[m, nClasses]` class probabilities and `[m]` argmax class labels at `xNew`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch or non-finite values in `xNew`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ordinalpredict.probs"></a>`probs` | `Tensor.f64` |  |
| <a name="fld-ordinalpredict.classes"></a>`classes` | `Tensor.i64` |  |

### <a name="val-fittobit"></a>`fitTobit`

```sml
val fitTobit : {
  lower : real option,
  upper : real option,
  x : Tensor.f64,
  y : Tensor.f64,
  featureNames : string vector option
} -> tobit_fit
```

`fitTobit spec` fits censored normal Tobit regression with optional `lower` and `upper` censoring bounds.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid bounds, non-finite/empty inputs, out-of-bounds `y`, or convergence failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fittobit.lower"></a>`lower` | `real option` |  |
| <a name="fld-fittobit.upper"></a>`upper` | `real option` |  |
| <a name="fld-fittobit.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fittobit.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fittobit.featurenames"></a>`featureNames` | `string vector option` |  |

### <a name="val-tobitcoeftable"></a>`tobitCoefTable`

```sml
val tobitCoefTable : tobit_fit -> Regression.coef_row vector
```

`tobitCoefTable fit` returns latent-equation coefficient estimates, SEs, z-statistics, p-values, and 95% CIs.

### <a name="val-tobitsummary"></a>`tobitSummary`

```sml
val tobitSummary : tobit_fit -> {
  n : int,
  nLeftCensored : int,
  nRightCensored : int,
  nUncensored : int,
  sigma : real,
  logLik : real,
  aic : real,
  bic : real,
  converged : bool
}
```

`tobitSummary fit` returns censoring counts, disturbance scale `sigma`, log-likelihood, AIC, BIC, and convergence status.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tobitsummary.n"></a>`n` | `int` |  |
| <a name="fld-tobitsummary.nleftcensored"></a>`nLeftCensored` | `int` |  |
| <a name="fld-tobitsummary.nrightcensored"></a>`nRightCensored` | `int` |  |
| <a name="fld-tobitsummary.nuncensored"></a>`nUncensored` | `int` |  |
| <a name="fld-tobitsummary.sigma"></a>`sigma` | `real` |  |
| <a name="fld-tobitsummary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-tobitsummary.aic"></a>`aic` | `real` |  |
| <a name="fld-tobitsummary.bic"></a>`bic` | `real` |  |
| <a name="fld-tobitsummary.converged"></a>`converged` | `bool` |  |

### <a name="val-tobitpredict"></a>`tobitPredict`

```sml
val tobitPredict : tobit_fit -> Tensor.f64 -> {latent : Tensor.f64, expected : Tensor.f64, se : Tensor.f64}
```

`tobitPredict fit xNew` predicts latent mean `xNew * beta`, censored expected value `E[y|xNew]`, and latent SE.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch or non-finite values in `xNew`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tobitpredict.latent"></a>`latent` | `Tensor.f64` |  |
| <a name="fld-tobitpredict.expected"></a>`expected` | `Tensor.f64` |  |
| <a name="fld-tobitpredict.se"></a>`se` | `Tensor.f64` |  |

### <a name="val-fitheckman"></a>`fitHeckman`

```sml
val fitHeckman : {
  method : string,
  xOutcome : Tensor.f64,
  yOutcome : Tensor.f64,
  xSelect : Tensor.f64,
  selected : Tensor.i64
} -> heckman_fit
```

`fitHeckman spec` fits Heckman sample-selection regression by `"twostep"` (Heckit) or full `"mle"`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `method`, invalid `selected` indicator, shape mismatch, or convergence failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitheckman.method"></a>`method` | `string` |  |
| <a name="fld-fitheckman.xoutcome"></a>`xOutcome` | `Tensor.f64` |  |
| <a name="fld-fitheckman.youtcome"></a>`yOutcome` | `Tensor.f64` |  |
| <a name="fld-fitheckman.xselect"></a>`xSelect` | `Tensor.f64` |  |
| <a name="fld-fitheckman.selected"></a>`selected` | `Tensor.i64` |  |

### <a name="val-heckmancoeftable"></a>`heckmanCoefTable`

```sml
val heckmanCoefTable : heckman_fit -> Regression.coef_row vector
```

`heckmanCoefTable fit` returns outcome, selection, and inverse Mills ratio estimates, SEs, and 95% CIs.

### <a name="val-heckmansummary"></a>`heckmanSummary`

```sml
val heckmanSummary : heckman_fit -> {
  n : int,
  nSelected : int,
  sigma : real,
  rho : real,
  lambdaImr : real,
  lambdaSe : real,
  lambdaPValue : real,
  logLik : real option,
  converged : bool
}
```

`heckmanSummary fit` returns sample/selection counts, `sigma`, `rho`, inverse Mills ratio test, and optional MLE log-likelihood.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-heckmansummary.n"></a>`n` | `int` |  |
| <a name="fld-heckmansummary.nselected"></a>`nSelected` | `int` |  |
| <a name="fld-heckmansummary.sigma"></a>`sigma` | `real` |  |
| <a name="fld-heckmansummary.rho"></a>`rho` | `real` |  |
| <a name="fld-heckmansummary.lambdaimr"></a>`lambdaImr` | `real` |  |
| <a name="fld-heckmansummary.lambdase"></a>`lambdaSe` | `real` |  |
| <a name="fld-heckmansummary.lambdapvalue"></a>`lambdaPValue` | `real` |  |
| <a name="fld-heckmansummary.loglik"></a>`logLik` | `real option` |  |
| <a name="fld-heckmansummary.converged"></a>`converged` | `bool` |  |

### <a name="val-heckmanpredict"></a>`heckmanPredict`

```sml
val heckmanPredict : heckman_fit -> {
  xOutcomeNew : Tensor.f64,
  xSelectNew : Tensor.f64 option
} -> {outcome : Tensor.f64, selectionProb : Tensor.f64}
```

`heckmanPredict fit spec` predicts structural outcomes `xOutcomeNew * beta` and selection probabilities `Phi(xSelectNew * gamma)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch or non-finite values in `xOutcomeNew` or `xSelectNew`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-heckmanpredict.xoutcomenew"></a>`xOutcomeNew` | `Tensor.f64` |  |
| <a name="fld-heckmanpredict.xselectnew"></a>`xSelectNew` | `Tensor.f64 option` |  |

---

<sub>Generated by runedoc from lib/stats/glm\_sig.sml; do not edit.</sub>
