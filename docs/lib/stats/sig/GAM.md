# signature GAM

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **GAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/stats/gam\_sig.sml](../../../../lib/stats/gam_sig.sml) |

## Synopsis

```sml
signature GAM
structure Gam :> GAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Gam`](../str/Gam.md) | Penalized spline Generalized Additive Models ([`GAM`](GAM.md)): P-splines, cubic regression splines, natural cubic splines, thin-plate regression splines, 2D tensor-product smooths, PIRLS, and GCV/UBRE/REML smoothing selection. | [lib/stats/gam.sml](../../../../lib/stats/gam.sml) |

Penalized spline Generalized Additive Models ([`GAM`](GAM.md)): P-splines, cubic
regression splines, natural cubic splines, thin-plate regression splines,
2D tensor-product smooths, PIRLS, and GCV/UBRE/REML smoothing selection.

## Interface

<pre>
signature GAM =
sig
  datatype <a href="#type-criterion">criterion</a> =
      <a href="#con-critgcv">CritGcv</a>
    | <a href="#con-critubre">CritUbre</a>
    | <a href="#con-critreml">CritReml</a>
  datatype <a href="#type-smooth_spec">smooth_spec</a> =
      <a href="#con-bspline">Bspline</a> of {
        <a href="#fld-bspline.name">name</a> : string,
        <a href="#fld-bspline.x">x</a> : Tensor.f64,
        <a href="#fld-bspline.k">k</a> : int,
        <a href="#fld-bspline.degree">degree</a> : int,
        <a href="#fld-bspline.penaltyorder">penaltyOrder</a> : int
      }
    | <a href="#con-cubic">Cubic</a> of {
        <a href="#fld-cubic.name">name</a> : string,
        <a href="#fld-cubic.x">x</a> : Tensor.f64,
        <a href="#fld-cubic.k">k</a> : int
      }
    | <a href="#con-natural">Natural</a> of {
        <a href="#fld-natural.name">name</a> : string,
        <a href="#fld-natural.x">x</a> : Tensor.f64,
        <a href="#fld-natural.k">k</a> : int
      }
    | <a href="#con-thinplate">ThinPlate</a> of {
        <a href="#fld-thinplate.name">name</a> : string,
        <a href="#fld-thinplate.x">x</a> : Tensor.f64,
        <a href="#fld-thinplate.k">k</a> : int,
        <a href="#fld-thinplate.m">m</a> : int option
      }
    | <a href="#con-tensorprod">TensorProd</a> of {
        <a href="#fld-tensorprod.name">name</a> : string,
        <a href="#fld-tensorprod.x1">x1</a> : Tensor.f64,
        <a href="#fld-tensorprod.x2">x2</a> : Tensor.f64,
        <a href="#fld-tensorprod.k1">k1</a> : int,
        <a href="#fld-tensorprod.k2">k2</a> : int
      }
  datatype <a href="#type-predict_smooth">predict_smooth</a> =
      <a href="#con-predvec">PredVec</a> of Tensor.f64
    | <a href="#con-predpair">PredPair</a> of Tensor.f64 * Tensor.f64
  type <a href="#type-smooth_row">smooth_row</a> = {
    <a href="#fld-smooth_row.name">name</a> : string,
    <a href="#fld-smooth_row.edf">edf</a> : real,
    <a href="#fld-smooth_row.refdf">refDf</a> : real,
    <a href="#fld-smooth_row.stat">stat</a> : real,
    <a href="#fld-smooth_row.pvalue">pValue</a> : real,
    <a href="#fld-smooth_row.lambda">lambda</a> : real vector
  }
  type <a href="#type-gam_fit">gam_fit</a>
  val <a href="#val-fitgam">fitGam</a> : {
    <a href="#fld-fitgam.family">family</a> : Glm.family,
    <a href="#fld-fitgam.link">link</a> : Glm.link,
    <a href="#fld-fitgam.y">y</a> : Tensor.f64,
    <a href="#fld-fitgam.xparametric">xParametric</a> : Tensor.f64 option,
    <a href="#fld-fitgam.parametricnames">parametricNames</a> : string vector option,
    <a href="#fld-fitgam.smooths">smooths</a> : smooth_spec list,
    <a href="#fld-fitgam.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-fitgam.offset">offset</a> : Tensor.f64 option,
    <a href="#fld-fitgam.criterion">criterion</a> : criterion,
    <a href="#fld-fitgam.fixedlambda">fixedLambda</a> : real list option,
    <a href="#fld-fitgam.maxiter">maxIter</a> : int,
    <a href="#fld-fitgam.tol">tol</a> : real,
    <a href="#fld-fitgam.alpha">alpha</a> : real
  } -&gt; gam_fit
  val <a href="#val-predictgam">predictGam</a> : gam_fit -&gt; {
    <a href="#fld-predictgam.xparametricnew">xParametricNew</a> : Tensor.f64 option,
    <a href="#fld-predictgam.smoothnew">smoothNew</a> : predict_smooth list,
    <a href="#fld-predictgam.offsetnew">offsetNew</a> : Tensor.f64 option,
    <a href="#fld-predictgam.kind">kind</a> : string
  } -&gt; {value : Tensor.f64, se : Tensor.f64}
  val <a href="#val-smoothtable">smoothTable</a> : gam_fit -&gt; smooth_row vector
  val <a href="#val-coeftable">coefTable</a> : gam_fit -&gt; Regression.coef_row vector
  val <a href="#val-effectivedf">effectiveDf</a> : gam_fit -&gt; real
  val <a href="#val-summary">summary</a> : gam_fit -&gt; {
    <a href="#fld-summary.n">n</a> : int,
    <a href="#fld-summary.edf">edf</a> : real,
    <a href="#fld-summary.dfresid">dfResid</a> : real,
    <a href="#fld-summary.deviance">deviance</a> : real,
    <a href="#fld-summary.nulldeviance">nullDeviance</a> : real,
    <a href="#fld-summary.devianceexplained">devianceExplained</a> : real,
    <a href="#fld-summary.scale">scale</a> : real,
    <a href="#fld-summary.gcv">gcv</a> : real,
    <a href="#fld-summary.ubre">ubre</a> : real,
    <a href="#fld-summary.reml">reml</a> : real,
    <a href="#fld-summary.loglik">logLik</a> : real,
    <a href="#fld-summary.aic">aic</a> : real,
    <a href="#fld-summary.bic">bic</a> : real,
    <a href="#fld-summary.iterations">iterations</a> : int,
    <a href="#fld-summary.converged">converged</a> : bool
  }
end
</pre>

### <a name="type-criterion"></a>`criterion`

```sml
datatype criterion =
    CritGcv
  | CritUbre
  | CritReml
```

Outer smoothing-parameter selection criterion.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-critgcv"></a>`CritGcv` |  | Generalized cross-validation criterion. |
| <a name="con-critubre"></a>`CritUbre` |  | Un-Biased Risk Estimator (Mallows' Cp / AIC) criterion. |
| <a name="con-critreml"></a>`CritReml` |  | Wood (2011) restricted maximum likelihood (REML) criterion. |

### <a name="type-smooth_spec"></a>`smooth_spec`

```sml
datatype smooth_spec =
    Bspline of {
      name : string,
      x : Tensor.f64,
      k : int,
      degree : int,
      penaltyOrder : int
    }
  | Cubic of {
      name : string,
      x : Tensor.f64,
      k : int
    }
  | Natural of {
      name : string,
      x : Tensor.f64,
      k : int
    }
  | ThinPlate of {
      name : string,
      x : Tensor.f64,
      k : int,
      m : int option
    }
  | TensorProd of {
      name : string,
      x1 : Tensor.f64,
      x2 : Tensor.f64,
      k1 : int,
      k2 : int
    }
```

Smooth term specification for a univariate or bivariate predictor.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bspline"></a>`Bspline` | `{ name : string, x : Tensor.f64, k : int, degree : int, penaltyOrder : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bspline.name"></a>`name` | `string` | Smooth term label for reporting. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bspline.x"></a>`x` | `Tensor.f64` | 1-D `[n]` predictor tensor. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bspline.k"></a>`k` | `int` | Basis dimension before centering (`k >= degree + 1` and `k > penaltyOrder`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bspline.degree"></a>`degree` | `int` | B-spline polynomial degree (`degree >= 1`, typically `3`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bspline.penaltyorder"></a>`penaltyOrder` | `int` | Difference penalty order (`penaltyOrder >= 1`, typically `2`). |
| <a name="con-cubic"></a>`Cubic` | `{ name : string, x : Tensor.f64, k : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cubic.name"></a>`name` | `string` | Smooth term label for reporting. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cubic.x"></a>`x` | `Tensor.f64` | 1-D `[n]` predictor tensor. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cubic.k"></a>`k` | `int` | Number of quantile knots / basis dimension (`k >= 3`). |
| <a name="con-natural"></a>`Natural` | `{ name : string, x : Tensor.f64, k : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-natural.name"></a>`name` | `string` | Smooth term label for reporting. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-natural.x"></a>`x` | `Tensor.f64` | 1-D `[n]` predictor tensor. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-natural.k"></a>`k` | `int` | Number of quantile knots / basis dimension (`k >= 3`). |
| <a name="con-thinplate"></a>`ThinPlate` | `{ name : string, x : Tensor.f64, k : int, m : int option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-thinplate.name"></a>`name` | `string` | Smooth term label for reporting. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-thinplate.x"></a>`x` | `Tensor.f64` | 1-D `[n]` or 2-D `[n, d]` predictor tensor. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-thinplate.k"></a>`k` | `int` | Truncated basis dimension (`k > nullspaceDim`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-thinplate.m"></a>`m` | `int option` | Optional penalty derivative order `m` satisfying `2 * m > d`. |
| <a name="con-tensorprod"></a>`TensorProd` | `{ name : string, x1 : Tensor.f64, x2 : Tensor.f64, k1 : int, k2 : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tensorprod.name"></a>`name` | `string` | Smooth term label for reporting. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tensorprod.x1"></a>`x1` | `Tensor.f64` | First 1-D `[n]` predictor tensor. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tensorprod.x2"></a>`x2` | `Tensor.f64` | Second 1-D `[n]` predictor tensor. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tensorprod.k1"></a>`k1` | `int` | Marginal basis dimension along `x1` (`k1 >= 3`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tensorprod.k2"></a>`k2` | `int` | Marginal basis dimension along `x2` (`k2 >= 3`). |

### <a name="type-predict_smooth"></a>`predict_smooth`

```sml
datatype predict_smooth =
    PredVec of Tensor.f64
  | PredPair of Tensor.f64 * Tensor.f64
```

New predictor values for evaluating a fitted smooth term in [`predictGam`](#val-predictgam).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-predvec"></a>`PredVec` | `Tensor.f64` | Predictor values `[m]` or `[m, d]` matching a 1-D or TPRS smooth. |
| <a name="con-predpair"></a>`PredPair` | `Tensor.f64 * Tensor.f64` | Predictor pair `(x1New, x2New)` matching [`TensorProd`](#con-tensorprod) or 2-D [`ThinPlate`](#con-thinplate). |

### <a name="type-smooth_row"></a>`smooth_row`

```sml
type smooth_row = {
  name : string,
  edf : real,
  refDf : real,
  stat : real,
  pValue : real,
  lambda : real vector
}
```

Significance test and effective degrees of freedom row for one smooth term.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smooth_row.name"></a>`name` | `string` |  |
| <a name="fld-smooth_row.edf"></a>`edf` | `real` |  |
| <a name="fld-smooth_row.refdf"></a>`refDf` | `real` |  |
| <a name="fld-smooth_row.stat"></a>`stat` | `real` |  |
| <a name="fld-smooth_row.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-smooth_row.lambda"></a>`lambda` | `real vector` |  |

### <a name="type-gam_fit"></a>`gam_fit`

```sml
type gam_fit
```

Fitted penalized spline generalized additive model.

### <a name="val-fitgam"></a>`fitGam`

```sml
val fitGam : {
  family : Glm.family,
  link : Glm.link,
  y : Tensor.f64,
  xParametric : Tensor.f64 option,
  parametricNames : string vector option,
  smooths : smooth_spec list,
  weights : Tensor.f64 option,
  offset : Tensor.f64 option,
  criterion : criterion,
  fixedLambda : real list option,
  maxIter : int,
  tol : real,
  alpha : real
} -> gam_fit
```

`fitGam spec` fits a penalized spline GAM by inner PIRLS and outer GCV/UBRE/REML optimization.

Supports all exponential-dispersion [`Glm.family`](../sig/GLM.md#type-family) distributions and [`Glm.link`](../sig/GLM.md#type-link)
functions with optional prior weights, offsets, parametric covariates, and
fixed or optimized smoothing parameters ([`TensorOptimize.lbfgsB`](../../tensor/sig/TENSOR_OPTIMIZE.md#val-lbfgsb)).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite/empty inputs, shape mismatch, invalid config, unsupported family, or convergence failure.

**Example** `let val x = Tensor.fromList TensorDtype.f64 ([5], [0.0, 0.25, 0.5, 0.75, 1.0]) val y = Tensor.fromList TensorDtype.f64 ([5], [0.0, 0.5, 1.0, 0.5, 0.0]) val fit = fitGam {family = Glm.FamGaussian, link = Glm.LinkCanonical, y = y, xParametric = NONE, parametricNames = NONE, smooths = [Cubic {name = "s(x)", x = x, k = 4}], weights = NONE, offset = NONE, criterion = CritReml, fixedLambda = NONE, maxIter = 50, tol = 1.0e~8, alpha = 0.05} in #converged (summary fit) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitgam.family"></a>`family` | `Glm.family` |  |
| <a name="fld-fitgam.link"></a>`link` | `Glm.link` |  |
| <a name="fld-fitgam.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-fitgam.xparametric"></a>`xParametric` | `Tensor.f64 option` |  |
| <a name="fld-fitgam.parametricnames"></a>`parametricNames` | `string vector option` |  |
| <a name="fld-fitgam.smooths"></a>`smooths` | `smooth_spec list` |  |
| <a name="fld-fitgam.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-fitgam.offset"></a>`offset` | `Tensor.f64 option` |  |
| <a name="fld-fitgam.criterion"></a>`criterion` | `criterion` |  |
| <a name="fld-fitgam.fixedlambda"></a>`fixedLambda` | `real list option` |  |
| <a name="fld-fitgam.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitgam.tol"></a>`tol` | `real` |  |
| <a name="fld-fitgam.alpha"></a>`alpha` | `real` |  |

### <a name="val-predictgam"></a>`predictGam`

```sml
val predictGam : gam_fit -> {
  xParametricNew : Tensor.f64 option,
  smoothNew : predict_smooth list,
  offsetNew : Tensor.f64 option,
  kind : string
} -> {value : Tensor.f64, se : Tensor.f64}
```

`predictGam fit spec` evaluates `"response"` or `"link"` predictions and Bayesian posterior SEs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `kind`, shape mismatch, mismatched smooth predictors, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-predictgam.xparametricnew"></a>`xParametricNew` | `Tensor.f64 option` |  |
| <a name="fld-predictgam.smoothnew"></a>`smoothNew` | `predict_smooth list` |  |
| <a name="fld-predictgam.offsetnew"></a>`offsetNew` | `Tensor.f64 option` |  |
| <a name="fld-predictgam.kind"></a>`kind` | `string` |  |

### <a name="val-smoothtable"></a>`smoothTable`

```sml
val smoothTable : gam_fit -> smooth_row vector
```

`smoothTable fit` returns Wood (2013) smooth significance tests and edf for each smooth term.

### <a name="val-coeftable"></a>`coefTable`

```sml
val coefTable : gam_fit -> Regression.coef_row vector
```

`coefTable fit` returns parameter estimates, Bayesian SEs, test statistics, p-values, and CIs for parametric terms.

### <a name="val-effectivedf"></a>`effectiveDf`

```sml
val effectiveDf : gam_fit -> real
```

`effectiveDf fit` returns total effective degrees of freedom `tr(F)` across parametric and smooth terms.

### <a name="val-summary"></a>`summary`

```sml
val summary : gam_fit -> {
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
```

`summary fit` returns sample size, edf, deviance, scale, GCV/UBRE/REML scores, log-likelihood, and convergence info.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summary.n"></a>`n` | `int` |  |
| <a name="fld-summary.edf"></a>`edf` | `real` |  |
| <a name="fld-summary.dfresid"></a>`dfResid` | `real` |  |
| <a name="fld-summary.deviance"></a>`deviance` | `real` |  |
| <a name="fld-summary.nulldeviance"></a>`nullDeviance` | `real` |  |
| <a name="fld-summary.devianceexplained"></a>`devianceExplained` | `real` |  |
| <a name="fld-summary.scale"></a>`scale` | `real` |  |
| <a name="fld-summary.gcv"></a>`gcv` | `real` |  |
| <a name="fld-summary.ubre"></a>`ubre` | `real` |  |
| <a name="fld-summary.reml"></a>`reml` | `real` |  |
| <a name="fld-summary.loglik"></a>`logLik` | `real` |  |
| <a name="fld-summary.aic"></a>`aic` | `real` |  |
| <a name="fld-summary.bic"></a>`bic` | `real` |  |
| <a name="fld-summary.iterations"></a>`iterations` | `int` |  |
| <a name="fld-summary.converged"></a>`converged` | `bool` |  |

---

<sub>Generated by runedoc from lib/stats/gam\_sig.sml; do not edit.</sub>
