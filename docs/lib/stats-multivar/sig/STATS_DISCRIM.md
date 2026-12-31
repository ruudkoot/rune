# signature STATS_DISCRIM

[Multivariate Statistics Core](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_DISCRIM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/stats/multivar/stats\_discrim\_sig.sml](../../../../lib/stats/multivar/stats_discrim_sig.sml) |

## Synopsis

```sml
signature STATS_DISCRIM
structure StatsDiscrim :> STATS_DISCRIM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsDiscrim`](../str/StatsDiscrim.md) | Shared pure Standard ML '97 Linear and Quadratic Discriminant Analysis (`LDA` and `QDA`) with optional covariance shrinkage and Fisher canonical variate projection (docs/plans/math/nag/stats-g.md, P8.M1). | [lib/stats/multivar/stats\_discrim.sml](../../../../lib/stats/multivar/stats_discrim.sml) |

Shared pure-SML Linear and Quadratic Discriminant Analysis (`LDA` and `QDA`)
with optional Ledoit-Wolf / constant covariance shrinkage, prior class
probabilities, posterior classification, and Fisher canonical variates.

**Equivalents** NAG Mark 31.1 `G03` (`g03da`, `g03db`, `g03dc`); R `MASS::lda`,
`MASS::qda`; scikit-learn `LinearDiscriminantAnalysis`,
`QuadraticDiscriminantAnalysis`.

## Interface

<pre>
signature STATS_DISCRIM =
sig
  type <a href="#type-lda_fit">lda_fit</a>
  type <a href="#type-qda_fit">qda_fit</a>
  val <a href="#val-fitlda">fitLda</a> : {
    <a href="#fld-fitlda.limits">limits</a> : StatsLimits.t,
    <a href="#fld-fitlda.x">x</a> : Tensor.f64,
    <a href="#fld-fitlda.y">y</a> : Tensor.i64,
    <a href="#fld-fitlda.priors">priors</a> : RealVector.vector option,
    <a href="#fld-fitlda.shrinkage">shrinkage</a> : real option
  } -&gt; lda_fit
  val <a href="#val-predictlda">predictLda</a> : lda_fit -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictprobalda">predictProbaLda</a> : lda_fit -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-transformlda">transformLda</a> : lda_fit -&gt; {<a href="#fld-transformlda.xnew">xNew</a> : Tensor.f64, <a href="#fld-transformlda.ncomponents">nComponents</a> : int option} -&gt; Tensor.f64
  val <a href="#val-ldasummary">ldaSummary</a> : lda_fit -&gt; {
    <a href="#fld-ldasummary.classes">classes</a> : Tensor.i64,
    <a href="#fld-ldasummary.priors">priors</a> : Tensor.f64,
    <a href="#fld-ldasummary.means">means</a> : Tensor.f64,
    <a href="#fld-ldasummary.pooledcov">pooledCov</a> : Tensor.f64,
    <a href="#fld-ldasummary.scalings">scalings</a> : Tensor.f64,
    <a href="#fld-ldasummary.explainedvarianceratio">explainedVarianceRatio</a> : Tensor.f64,
    <a href="#fld-ldasummary.nsamples">nSamples</a> : int,
    <a href="#fld-ldasummary.nfeatures">nFeatures</a> : int
  }
  val <a href="#val-fitqda">fitQda</a> : {
    <a href="#fld-fitqda.limits">limits</a> : StatsLimits.t,
    <a href="#fld-fitqda.x">x</a> : Tensor.f64,
    <a href="#fld-fitqda.y">y</a> : Tensor.i64,
    <a href="#fld-fitqda.priors">priors</a> : RealVector.vector option,
    <a href="#fld-fitqda.regparam">regParam</a> : real
  } -&gt; qda_fit
  val <a href="#val-predictqda">predictQda</a> : qda_fit -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictprobaqda">predictProbaQda</a> : qda_fit -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-qdasummary">qdaSummary</a> : qda_fit -&gt; {
    <a href="#fld-qdasummary.classes">classes</a> : Tensor.i64,
    <a href="#fld-qdasummary.priors">priors</a> : Tensor.f64,
    <a href="#fld-qdasummary.means">means</a> : Tensor.f64,
    <a href="#fld-qdasummary.covariances">covariances</a> : Tensor.f64,
    <a href="#fld-qdasummary.nsamples">nSamples</a> : int,
    <a href="#fld-qdasummary.nfeatures">nFeatures</a> : int
  }
end
</pre>

### <a name="type-lda_fit"></a>`lda_fit`

```sml
type lda_fit
```

Immutable fitted Linear Discriminant Analysis model.

### <a name="type-qda_fit"></a>`qda_fit`

```sml
type qda_fit
```

Immutable fitted Quadratic Discriminant Analysis model.

### <a name="val-fitlda"></a>`fitLda`

```sml
val fitLda : {
  limits : StatsLimits.t,
  x : Tensor.f64,
  y : Tensor.i64,
  priors : RealVector.vector option,
  shrinkage : real option
} -> lda_fit
```

`fitLda spec` fits a Linear Discriminant Analysis model over `[n, p]` features `x` and `[n]` class labels `y`.

Optional `priors` must sum to `1.0` with one positive probability per sorted distinct class; optional `shrinkage` in `[0, 1]` blends the pooled covariance toward its scaled diagonal.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, fewer than 2 classes, invalid priors/shrinkage, singular covariance, or limit violation.

**Equivalents** NAG `g03da`, `g03dc`; R `MASS::lda`; scikit-learn `LinearDiscriminantAnalysis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitlda.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-fitlda.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitlda.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-fitlda.priors"></a>`priors` | `RealVector.vector option` |  |
| <a name="fld-fitlda.shrinkage"></a>`shrinkage` | `real option` |  |

### <a name="val-predictlda"></a>`predictLda`

```sml
val predictLda : lda_fit -> Tensor.f64 -> Tensor.i64
```

`predictLda fit xNew` assigns each row of `xNew` to the maximum-posterior class label.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on feature dimension mismatch or non-finite input.

### <a name="val-predictprobalda"></a>`predictProbaLda`

```sml
val predictProbaLda : lda_fit -> Tensor.f64 -> Tensor.f64
```

`predictProbaLda fit xNew` returns `[m, nClasses]` posterior class probabilities for rows of `xNew`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on feature dimension mismatch or non-finite input.

### <a name="val-transformlda"></a>`transformLda`

```sml
val transformLda : lda_fit -> {xNew : Tensor.f64, nComponents : int option} -> Tensor.f64
```

`transformLda fit {xNew, nComponents}` projects `xNew` onto up to `min(nClasses - 1, p)` Fisher linear discriminant axes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `nComponents`, feature mismatch, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transformlda.xnew"></a>`xNew` | `Tensor.f64` |  |
| <a name="fld-transformlda.ncomponents"></a>`nComponents` | `int option` |  |

### <a name="val-ldasummary"></a>`ldaSummary`

```sml
val ldaSummary : lda_fit -> {
  classes : Tensor.i64,
  priors : Tensor.f64,
  means : Tensor.f64,
  pooledCov : Tensor.f64,
  scalings : Tensor.f64,
  explainedVarianceRatio : Tensor.f64,
  nSamples : int,
  nFeatures : int
}
```

`ldaSummary fit` returns sorted class labels, priors, class means `[k, p]`, pooled covariance `[p, p]`, discriminant scalings `[p, r]`, and explained variance ratios.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ldasummary.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-ldasummary.priors"></a>`priors` | `Tensor.f64` |  |
| <a name="fld-ldasummary.means"></a>`means` | `Tensor.f64` |  |
| <a name="fld-ldasummary.pooledcov"></a>`pooledCov` | `Tensor.f64` |  |
| <a name="fld-ldasummary.scalings"></a>`scalings` | `Tensor.f64` |  |
| <a name="fld-ldasummary.explainedvarianceratio"></a>`explainedVarianceRatio` | `Tensor.f64` |  |
| <a name="fld-ldasummary.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-ldasummary.nfeatures"></a>`nFeatures` | `int` |  |

### <a name="val-fitqda"></a>`fitQda`

```sml
val fitQda : {
  limits : StatsLimits.t,
  x : Tensor.f64,
  y : Tensor.i64,
  priors : RealVector.vector option,
  regParam : real
} -> qda_fit
```

`fitQda spec` fits a Quadratic Discriminant Analysis model with per-class covariances regularized by `regParam in [0, 1]`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, fewer than 2 classes, any class with `< 2` points, invalid priors/`regParam`, singular class covariance, or limit violation.

**Equivalents** NAG `g03da`, `g03dc`; R `MASS::qda`; scikit-learn `QuadraticDiscriminantAnalysis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitqda.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-fitqda.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-fitqda.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-fitqda.priors"></a>`priors` | `RealVector.vector option` |  |
| <a name="fld-fitqda.regparam"></a>`regParam` | `real` |  |

### <a name="val-predictqda"></a>`predictQda`

```sml
val predictQda : qda_fit -> Tensor.f64 -> Tensor.i64
```

`predictQda fit xNew` assigns each row of `xNew` to the maximum-posterior QDA class label.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on feature dimension mismatch or non-finite input.

### <a name="val-predictprobaqda"></a>`predictProbaQda`

```sml
val predictProbaQda : qda_fit -> Tensor.f64 -> Tensor.f64
```

`predictProbaQda fit xNew` returns `[m, nClasses]` QDA posterior class probabilities for rows of `xNew`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on feature dimension mismatch or non-finite input.

### <a name="val-qdasummary"></a>`qdaSummary`

```sml
val qdaSummary : qda_fit -> {
  classes : Tensor.i64,
  priors : Tensor.f64,
  means : Tensor.f64,
  covariances : Tensor.f64,
  nSamples : int,
  nFeatures : int
}
```

`qdaSummary fit` returns sorted class labels, priors, class means `[k, p]`, and class covariances `[k, p, p]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qdasummary.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-qdasummary.priors"></a>`priors` | `Tensor.f64` |  |
| <a name="fld-qdasummary.means"></a>`means` | `Tensor.f64` |  |
| <a name="fld-qdasummary.covariances"></a>`covariances` | `Tensor.f64` |  |
| <a name="fld-qdasummary.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-qdasummary.nfeatures"></a>`nFeatures` | `int` |  |

---

<sub>Generated by runedoc from lib/stats/multivar/stats\_discrim\_sig.sml; do not edit.</sub>
