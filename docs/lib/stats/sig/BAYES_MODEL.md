# signature BAYES_MODEL

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **BAYES_MODEL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/stats/bayes\_model\_sig.sml](../../../../lib/stats/bayes_model_sig.sml) |

## Synopsis

```sml
signature BAYES_MODEL
structure BayesModel :> BAYES_MODEL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BayesModel`](../str/BayesModel.md) | Composable differentiable Bayesian probability models over [`Bijector.t`](../sig/BIJECTOR.md#type-t) and `Autograd.f64` with optional analytic gradients, pointwise log-likelihoods, generated quantities, and `brms`\-style GLM/GLMM builders. | [lib/stats/bayes\_model.sml](../../../../lib/stats/bayes_model.sml) |

Composable differentiable Bayesian probability models over [`Bijector.t`](../sig/BIJECTOR.md#type-t) and
[`Autograd.f64`](../../autograd/sig/AUTOGRAD.md#type-f64) with optional analytic gradients, pointwise log-likelihoods,
generated quantities, and `brms`\-style GLM/GLMM builders.

## Contents

[Model Construction](#model-construction) &middot;
[Model Inspection &amp; Evaluation](#model-inspection--evaluation)

## Interface

<pre>
signature BAYES_MODEL =
sig
  type <a href="#type-param_spec">param_spec</a> = {<a href="#fld-param_spec.name">name</a> : string, <a href="#fld-param_spec.bijector">bijector</a> : Bijector.t}
  type <a href="#type-t">t</a>
  val <a href="#val-build">build</a> : {
    <a href="#fld-build.params">params</a> : param_spec list,
    <a href="#fld-build.logprobvar">logProbVar</a> : (string -&gt; Autograd.f64) -&gt; Autograd.f64,
    <a href="#fld-build.pointwiseloglik">pointwiseLogLik</a> : ((string -&gt; Tensor.f64) -&gt; Tensor.f64) option,
    <a href="#fld-build.generated">generated</a> : ((string -&gt; Tensor.f64) * Random.gen -&gt; (string * Tensor.f64) list * Random.gen) option
  } -&gt; t
  val <a href="#val-buildanalytic">buildAnalytic</a> : {
    <a href="#fld-buildanalytic.params">params</a> : param_spec list,
    <a href="#fld-buildanalytic.logprobandgrad">logProbAndGrad</a> : Tensor.f64 -&gt; real * Tensor.f64,
    <a href="#fld-buildanalytic.pointwiseloglik">pointwiseLogLik</a> : ((string -&gt; Tensor.f64) -&gt; Tensor.f64) option
  } -&gt; t
  val <a href="#val-bayesglm">bayesGlm</a> : {
    <a href="#fld-bayesglm.family">family</a> : Glm.family,
    <a href="#fld-bayesglm.link">link</a> : Glm.link,
    <a href="#fld-bayesglm.x">x</a> : Tensor.f64,
    <a href="#fld-bayesglm.y">y</a> : Tensor.f64,
    <a href="#fld-bayesglm.priorscale">priorScale</a> : real,
    <a href="#fld-bayesglm.featurenames">featureNames</a> : string vector option
  } -&gt; t
  val <a href="#val-bayeslmer">bayesLmer</a> : {
    <a href="#fld-bayeslmer.family">family</a> : Glm.family,
    <a href="#fld-bayeslmer.link">link</a> : Glm.link,
    <a href="#fld-bayeslmer.x">x</a> : Tensor.f64,
    <a href="#fld-bayeslmer.y">y</a> : Tensor.f64,
    <a href="#fld-bayeslmer.random">random</a> : MixedEffects.random_spec list,
    <a href="#fld-bayeslmer.priorscale">priorScale</a> : real,
    <a href="#fld-bayeslmer.featurenames">featureNames</a> : string vector option
  } -&gt; t
  val <a href="#val-paramspecs">paramSpecs</a> : t -&gt; param_spec list
  val <a href="#val-unconstraineddim">unconstrainedDim</a> : t -&gt; int
  val <a href="#val-evalunconstrained">evalUnconstrained</a> : t -&gt; Tensor.f64 -&gt; real * Tensor.f64
  val <a href="#val-constrain">constrain</a> : t -&gt; Tensor.f64 -&gt; (string * Tensor.f64) list
  val <a href="#val-unconstrain">unconstrain</a> : t -&gt; (string * Tensor.f64) list -&gt; Tensor.f64
  val <a href="#val-evalpointwiseloglik">evalPointwiseLogLik</a> : t -&gt; Tensor.f64 -&gt; Tensor.f64 option
  val <a href="#val-evalgenerated">evalGenerated</a> : t -&gt; Tensor.f64 * Random.gen -&gt; ((string * Tensor.f64) list * Random.gen) option
end
</pre>

### <a name="type-param_spec"></a>`param_spec`

```sml
type param_spec = {name : string, bijector : Bijector.t}
```

Named parameter block paired with its unconstrained-to-constrained bijector.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-param_spec.name"></a>`name` | `string` |  |
| <a name="fld-param_spec.bijector"></a>`bijector` | `Bijector.t` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Compiled differentiable Bayesian model on unconstrained `R^D`.

## Model Construction

### <a name="val-build"></a>`build`

```sml
val build : {
  params : param_spec list,
  logProbVar : (string -> Autograd.f64) -> Autograd.f64,
  pointwiseLogLik : ((string -> Tensor.f64) -> Tensor.f64) option,
  generated : ((string -> Tensor.f64) * Random.gen -> (string * Tensor.f64) list * Random.gen) option
} -> t
```

`build spec` constructs a Bayesian model compiled with [`Autograd`](../../autograd/str/Autograd.md) and automatic [`Bijector`](../str/Bijector.md) Jacobians.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `params` is empty or has invalid or duplicate names.

**Example** `unconstrainedDim (build {params = [{name = "mu", bijector = Bijector.identity 1}], logProbVar = fn p => LogProb.normal {mu = Autograd.const (Tensor.scalar TensorDtype.f64 0.0), sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)} (p "mu"), pointwiseLogLik = NONE, generated = NONE}) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-build.params"></a>`params` | `param_spec list` |  |
| <a name="fld-build.logprobvar"></a>`logProbVar` | `(string -> Autograd.f64) -> Autograd.f64` |  |
| <a name="fld-build.pointwiseloglik"></a>`pointwiseLogLik` | `((string -> Tensor.f64) -> Tensor.f64) option` |  |
| <a name="fld-build.generated"></a>`generated` | `((string -> Tensor.f64) * Random.gen -> (string * Tensor.f64) list * Random.gen) option` |  |

### <a name="val-buildanalytic"></a>`buildAnalytic`

```sml
val buildAnalytic : {
  params : param_spec list,
  logProbAndGrad : Tensor.f64 -> real * Tensor.f64,
  pointwiseLogLik : ((string -> Tensor.f64) -> Tensor.f64) option
} -> t
```

`buildAnalytic spec` constructs a Bayesian model using a direct unconstrained `(logp, grad)` evaluator.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `params` is empty or has invalid or duplicate names.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildanalytic.params"></a>`params` | `param_spec list` |  |
| <a name="fld-buildanalytic.logprobandgrad"></a>`logProbAndGrad` | `Tensor.f64 -> real * Tensor.f64` |  |
| <a name="fld-buildanalytic.pointwiseloglik"></a>`pointwiseLogLik` | `((string -> Tensor.f64) -> Tensor.f64) option` |  |

### <a name="val-bayesglm"></a>`bayesGlm`

```sml
val bayesGlm : {
  family : Glm.family,
  link : Glm.link,
  x : Tensor.f64,
  y : Tensor.f64,
  priorScale : real,
  featureNames : string vector option
} -> t
```

`bayesGlm spec` builds a `brms`\-style Bayesian generalized linear model with normal coefficient priors.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid/unsupported family/link, non-finite/empty data, shape mismatch, or invalid `priorScale`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bayesglm.family"></a>`family` | `Glm.family` |  |
| <a name="fld-bayesglm.link"></a>`link` | `Glm.link` |  |
| <a name="fld-bayesglm.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-bayesglm.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-bayesglm.priorscale"></a>`priorScale` | `real` |  |
| <a name="fld-bayesglm.featurenames"></a>`featureNames` | `string vector option` |  |

### <a name="val-bayeslmer"></a>`bayesLmer`

```sml
val bayesLmer : {
  family : Glm.family,
  link : Glm.link,
  x : Tensor.f64,
  y : Tensor.f64,
  random : MixedEffects.random_spec list,
  priorScale : real,
  featureNames : string vector option
} -> t
```

`bayesLmer spec` builds a non-centered hierarchical Bayesian generalized linear mixed model.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid/unsupported family/link, invalid random specs, non-finite/empty data, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bayeslmer.family"></a>`family` | `Glm.family` |  |
| <a name="fld-bayeslmer.link"></a>`link` | `Glm.link` |  |
| <a name="fld-bayeslmer.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-bayeslmer.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-bayeslmer.random"></a>`random` | `MixedEffects.random_spec list` |  |
| <a name="fld-bayeslmer.priorscale"></a>`priorScale` | `real` |  |
| <a name="fld-bayeslmer.featurenames"></a>`featureNames` | `string vector option` |  |

## Model Inspection &amp; Evaluation

### <a name="val-paramspecs"></a>`paramSpecs`

```sml
val paramSpecs : t -> param_spec list
```

`paramSpecs model` returns the ordered parameter specifications of `model`.

### <a name="val-unconstraineddim"></a>`unconstrainedDim`

```sml
val unconstrainedDim : t -> int
```

`unconstrainedDim model` returns the total unconstrained dimension `D` of `model`.

### <a name="val-evalunconstrained"></a>`evalUnconstrained`

```sml
val evalUnconstrained : t -> Tensor.f64 -> real * Tensor.f64
```

`evalUnconstrained model u` evaluates total unconstrained log-density `log p(T(u)) + ln |det J_T(u)|` and gradient.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-finite `u`, or domain failure.

### <a name="val-constrain"></a>`constrain`

```sml
val constrain : t -> Tensor.f64 -> (string * Tensor.f64) list
```

`constrain model u` transforms unconstrained `[D]` vector `u` into constrained `(name, tensor)` pairs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-finite `u`, or constrained domain failure.

### <a name="val-unconstrain"></a>`unconstrain`

```sml
val unconstrain : t -> (string * Tensor.f64) list -> Tensor.f64
```

`unconstrain model named` maps constrained `(name, tensor)` pairs back to an unconstrained `[D]` vector.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on missing/duplicate/unknown parameters, shape mismatch, or support violation.

### <a name="val-evalpointwiseloglik"></a>`evalPointwiseLogLik`

```sml
val evalPointwiseLogLik : t -> Tensor.f64 -> Tensor.f64 option
```

`evalPointwiseLogLik model u` evaluates per-observation log-likelihood at unconstrained `u` when defined.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-finite `u`, or evaluation failure.

### <a name="val-evalgenerated"></a>`evalGenerated`

```sml
val evalGenerated : t -> Tensor.f64 * Random.gen -> ((string * Tensor.f64) list * Random.gen) option
```

`evalGenerated model (u, gen)` evaluates generated quantities at unconstrained `u` when defined.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-finite `u`, or evaluation failure.

---

<sub>Generated by runedoc from lib/stats/bayes\_model\_sig.sml; do not edit.</sub>
