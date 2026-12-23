# signature ML_GP

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_GP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_gp\_sig.sml](../../../../lib/ml/ml_gp_sig.sml) |

## Synopsis

```sml
signature ML_GP
structure MlGp :> ML_GP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlGp`](../str/MlGp.md) | Gaussian process regression and Laplace-approximated classification over a composable kernel algebra with ARD length scales and analytical marginal likelihood gradients. | [lib/ml/ml\_gp.sml](../../../../lib/ml/ml_gp.sml) |

Gaussian process regression and Laplace-approximated classification over a
composable kernel algebra with ARD length scales and analytical marginal
likelihood gradients.

External equivalents: scikit-learn `GaussianProcessRegressor` /
`GaussianProcessClassifier` / `kernels`, GPflow, GPyTorch, Julia
GaussianProcesses.jl.

## Interface

<pre>
signature ML_GP =
sig
  datatype <a href="#type-gp_kernel">gp_kernel</a> =
      <a href="#con-rbf">Rbf</a> of {<a href="#fld-rbf.lengthscale">lengthScale</a> : Tensor.f64, <a href="#fld-rbf.bounds">bounds</a> : (real * real) option}
    | <a href="#con-matern">Matern</a> of {<a href="#fld-matern.nu">nu</a> : real, <a href="#fld-matern.lengthscale">lengthScale</a> : Tensor.f64, <a href="#fld-matern.bounds">bounds</a> : (real * real) option}
    | <a href="#con-rationalquadratic">RationalQuadratic</a> of {<a href="#fld-rationalquadratic.lengthscale">lengthScale</a> : Tensor.f64, <a href="#fld-rationalquadratic.alpha">alpha</a> : real, <a href="#fld-rationalquadratic.bounds">bounds</a> : ((real * real) * (real * real)) option}
    | <a href="#con-expsinesquared">ExpSineSquared</a> of {<a href="#fld-expsinesquared.lengthscale">lengthScale</a> : real, <a href="#fld-expsinesquared.periodicity">periodicity</a> : real}
    | <a href="#con-dotproduct">DotProduct</a> of {<a href="#fld-dotproduct.sigma0">sigma0</a> : real}
    | <a href="#con-white">White</a> of {<a href="#fld-white.noiselevel">noiseLevel</a> : real, <a href="#fld-white.bounds">bounds</a> : (real * real) option}
    | <a href="#con-constant">Constant</a> of {<a href="#fld-constant.constantvalue">constantValue</a> : real, <a href="#fld-constant.bounds">bounds</a> : (real * real) option}
    | <a href="#con-sum">Sum</a> of gp_kernel * gp_kernel
    | <a href="#con-product">Product</a> of gp_kernel * gp_kernel
  type <a href="#type-gpr_config">gpr_config</a> = {
    <a href="#fld-gpr_config.kernel">kernel</a> : gp_kernel,
    <a href="#fld-gpr_config.alpha">alpha</a> : real,
    <a href="#fld-gpr_config.nrestartsoptimizer">nRestartsOptimizer</a> : int,
    <a href="#fld-gpr_config.normalizey">normalizeY</a> : bool,
    <a href="#fld-gpr_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-gpc_config">gpc_config</a> = {
    <a href="#fld-gpc_config.kernel">kernel</a> : gp_kernel,
    <a href="#fld-gpc_config.maxiterpredict">maxIterPredict</a> : int,
    <a href="#fld-gpc_config.nrestartsoptimizer">nRestartsOptimizer</a> : int,
    <a href="#fld-gpc_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-gpr_model">gpr_model</a>
  type <a href="#type-gpc_model">gpc_model</a>
  val <a href="#val-defaultgprconfig">defaultGprConfig</a> : gpr_config
  val <a href="#val-defaultgpcconfig">defaultGpcConfig</a> : gpc_config
  val <a href="#val-evalkernel">evalKernel</a> : gp_kernel -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fitgpr">fitGpr</a> : gpr_config -&gt; Tensor.f64 * Tensor.f64 -&gt; gpr_model
  val <a href="#val-predictgpr">predictGpr</a> : {<a href="#fld-predictgpr.returnstd">returnStd</a> : bool, <a href="#fld-predictgpr.returncov">returnCov</a> : bool}
                   -&gt; gpr_model -&gt; Tensor.f64
                   -&gt; {mean : Tensor.f64, std : Tensor.f64 option, cov : Tensor.f64 option}
  val <a href="#val-samplegpr">sampleGpr</a> : gpr_model -&gt; {<a href="#fld-samplegpr.x">x</a> : Tensor.f64, <a href="#fld-samplegpr.nsamples">nSamples</a> : int, <a href="#fld-samplegpr.seed">seed</a> : Word64.word} -&gt; Tensor.f64
  val <a href="#val-gprlogmarginallikelihood">gprLogMarginalLikelihood</a> : gpr_model -&gt; real
  val <a href="#val-gprkernel">gprKernel</a> : gpr_model -&gt; gp_kernel
  val <a href="#val-gprinfo">gprInfo</a> : gpr_model -&gt; {
    <a href="#fld-gprinfo.xtrain">xTrain</a> : Tensor.f64,
    <a href="#fld-gprinfo.alpha">alpha</a> : Tensor.f64,
    <a href="#fld-gprinfo.choleskyl">choleskyL</a> : Tensor.f64,
    <a href="#fld-gprinfo.kernel">kernel</a> : gp_kernel,
    <a href="#fld-gprinfo.ymean">yMean</a> : real,
    <a href="#fld-gprinfo.ystd">yStd</a> : real
  }
  val <a href="#val-fromgprspec">fromGprSpec</a> : {
    <a href="#fld-fromgprspec.xtrain">xTrain</a> : Tensor.f64,
    <a href="#fld-fromgprspec.alpha">alpha</a> : Tensor.f64,
    <a href="#fld-fromgprspec.choleskyl">choleskyL</a> : Tensor.f64,
    <a href="#fld-fromgprspec.kernel">kernel</a> : gp_kernel,
    <a href="#fld-fromgprspec.ymean">yMean</a> : real,
    <a href="#fld-fromgprspec.ystd">yStd</a> : real
  } -&gt; gpr_model
  val <a href="#val-fitgpc">fitGpc</a> : gpc_config -&gt; Tensor.f64 * Tensor.i64 -&gt; gpc_model
  val <a href="#val-predictgpc">predictGpc</a> : gpc_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictprobagpc">predictProbaGpc</a> : gpc_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-asgpr">asGpr</a> : gpr_config -&gt; MlPipe.regressor_spec
  val <a href="#val-asgpc">asGpc</a> : gpc_config -&gt; MlPipe.classifier_spec
end
</pre>

### <a name="type-gp_kernel"></a>`gp_kernel`

```sml
datatype gp_kernel =
    Rbf of {lengthScale : Tensor.f64, bounds : (real * real) option}
  | Matern of {nu : real, lengthScale : Tensor.f64, bounds : (real * real) option}
  | RationalQuadratic of {lengthScale : Tensor.f64, alpha : real, bounds : ((real * real) * (real * real)) option}
  | ExpSineSquared of {lengthScale : real, periodicity : real}
  | DotProduct of {sigma0 : real}
  | White of {noiseLevel : real, bounds : (real * real) option}
  | Constant of {constantValue : real, bounds : (real * real) option}
  | Sum of gp_kernel * gp_kernel
  | Product of gp_kernel * gp_kernel
```

Composable positive-semidefinite covariance kernel expression tree.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rbf"></a>`Rbf` | `{lengthScale : Tensor.f64, bounds : (real * real) option}` | Squared-exponential RBF kernel with scalar or ARD length scales. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rbf.lengthscale"></a>`lengthScale` | `Tensor.f64` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rbf.bounds"></a>`bounds` | `(real * real) option` |  |
| <a name="con-matern"></a>`Matern` | `{nu : real, lengthScale : Tensor.f64, bounds : (real * real) option}` | Matern covariance kernel supporting `nu` in `{0.5, 1.5, 2.5}`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-matern.nu"></a>`nu` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-matern.lengthscale"></a>`lengthScale` | `Tensor.f64` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-matern.bounds"></a>`bounds` | `(real * real) option` |  |
| <a name="con-rationalquadratic"></a>`RationalQuadratic` | `{lengthScale : Tensor.f64, alpha : real, bounds : ((real * real) * (real * real)) option}` | Scale-mixture rational quadratic kernel with length scale and `alpha`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rationalquadratic.lengthscale"></a>`lengthScale` | `Tensor.f64` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rationalquadratic.alpha"></a>`alpha` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rationalquadratic.bounds"></a>`bounds` | `((real * real) * (real * real)) option` |  |
| <a name="con-expsinesquared"></a>`ExpSineSquared` | `{lengthScale : real, periodicity : real}` | Periodic exponential sine-squared kernel with `lengthScale` and `periodicity`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-expsinesquared.lengthscale"></a>`lengthScale` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-expsinesquared.periodicity"></a>`periodicity` | `real` |  |
| <a name="con-dotproduct"></a>`DotProduct` | `{sigma0 : real}` | Non-stationary dot-product kernel `sigma0^2 + x . y`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dotproduct.sigma0"></a>`sigma0` | `real` |  |
| <a name="con-white"></a>`White` | `{noiseLevel : real, bounds : (real * real) option}` | Independent i.i.d. observation noise kernel adding `noiseLevel` on self-diagonal. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-white.noiselevel"></a>`noiseLevel` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-white.bounds"></a>`bounds` | `(real * real) option` |  |
| <a name="con-constant"></a>`Constant` | `{constantValue : real, bounds : (real * real) option}` | Constant variance-scaling kernel returning `constantValue`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-constant.constantvalue"></a>`constantValue` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-constant.bounds"></a>`bounds` | `(real * real) option` |  |
| <a name="con-sum"></a>`Sum` | `gp_kernel * gp_kernel` | Pointwise sum `k1 + k2` of two covariance kernels. |
| <a name="con-product"></a>`Product` | `gp_kernel * gp_kernel` | Pointwise Hadamard product `k1 * k2` of two covariance kernels. |

### <a name="type-gpr_config"></a>`gpr_config`

```sml
type gpr_config = {
  kernel : gp_kernel,
  alpha : real,
  nRestartsOptimizer : int,
  normalizeY : bool,
  seed : Word64.word
}
```

Configuration for Gaussian process regression ([`fitGpr`](#val-fitgpr)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gpr_config.kernel"></a>`kernel` | `gp_kernel` |  |
| <a name="fld-gpr_config.alpha"></a>`alpha` | `real` |  |
| <a name="fld-gpr_config.nrestartsoptimizer"></a>`nRestartsOptimizer` | `int` |  |
| <a name="fld-gpr_config.normalizey"></a>`normalizeY` | `bool` |  |
| <a name="fld-gpr_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-gpc_config"></a>`gpc_config`

```sml
type gpc_config = {
  kernel : gp_kernel,
  maxIterPredict : int,
  nRestartsOptimizer : int,
  seed : Word64.word
}
```

Configuration for Laplace-approximated Gaussian process classification ([`fitGpc`](#val-fitgpc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gpc_config.kernel"></a>`kernel` | `gp_kernel` |  |
| <a name="fld-gpc_config.maxiterpredict"></a>`maxIterPredict` | `int` |  |
| <a name="fld-gpc_config.nrestartsoptimizer"></a>`nRestartsOptimizer` | `int` |  |
| <a name="fld-gpc_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-gpr_model"></a>`gpr_model`

```sml
type gpr_model
```

Fitted Gaussian process regression model.

### <a name="type-gpc_model"></a>`gpc_model`

```sml
type gpc_model
```

Fitted Gaussian process classification model (binary or OvR multiclass).

### <a name="val-defaultgprconfig"></a>`defaultGprConfig`

```sml
val defaultGprConfig : gpr_config
```

Default configuration for Gaussian process regression (`Constant * Rbf`, `alpha = 1e~10`).

### <a name="val-defaultgpcconfig"></a>`defaultGpcConfig`

```sml
val defaultGpcConfig : gpc_config
```

Default configuration for Gaussian process classification (`Constant * Rbf`, `maxIterPredict = 100`).

### <a name="val-evalkernel"></a>`evalKernel`

```sml
val evalKernel : gp_kernel -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`evalKernel k (x, y)` evaluates cross-covariance matrix `K(x, y)` of shape `[m, n]`.

Note that [`White`](#con-white) kernels contribute `0.0` to cross-covariance `K(x, y)`, while contributing `noiseLevel * I` to training self-covariance `K(x, x)`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid inputs, mismatched feature dimensions, or invalid kernel parameters.

### <a name="val-fitgpr"></a>`fitGpr`

```sml
val fitGpr : gpr_config -> Tensor.f64 * Tensor.f64 -> gpr_model
```

`fitGpr cfg (x, y)` fits a Gaussian process regressor by maximizing log marginal likelihood via L-BFGS-B.

Uses Cholesky factorization with adaptive diagonal jitter fallback and multi-restart optimization over log-hyperparameter bounds.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, non-finite inputs, shape mismatch, or singular covariance.

### <a name="val-predictgpr"></a>`predictGpr`

```sml
val predictGpr : {returnStd : bool, returnCov : bool}
                 -> gpr_model -> Tensor.f64
                 -> {mean : Tensor.f64, std : Tensor.f64 option, cov : Tensor.f64 option}
```

`predictGpr {returnStd, returnCov} model x` computes posterior mean and optional standard deviation or covariance at `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-finite `x` or feature dimension mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-predictgpr.returnstd"></a>`returnStd` | `bool` |  |
| <a name="fld-predictgpr.returncov"></a>`returnCov` | `bool` |  |

### <a name="val-samplegpr"></a>`sampleGpr`

```sml
val sampleGpr : gpr_model -> {x : Tensor.f64, nSamples : int, seed : Word64.word} -> Tensor.f64
```

`sampleGpr model {x, nSamples, seed}` draws `nSamples` posterior function realizations of shape `[m, nSamples]` at `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-positive `nSamples`, non-finite `x`, or feature mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplegpr.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-samplegpr.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-samplegpr.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-gprlogmarginallikelihood"></a>`gprLogMarginalLikelihood`

```sml
val gprLogMarginalLikelihood : gpr_model -> real
```

`gprLogMarginalLikelihood model` returns the log marginal likelihood of the fitted hyperparameters.

### <a name="val-gprkernel"></a>`gprKernel`

```sml
val gprKernel : gpr_model -> gp_kernel
```

`gprKernel model` returns the fitted kernel with optimized hyperparameters.

### <a name="val-gprinfo"></a>`gprInfo`

```sml
val gprInfo : gpr_model -> {
  xTrain : Tensor.f64,
  alpha : Tensor.f64,
  choleskyL : Tensor.f64,
  kernel : gp_kernel,
  yMean : real,
  yStd : real
}
```

`gprInfo model` exposes fitted training state `{xTrain, alpha, choleskyL, kernel, yMean, yStd}` for persistence.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gprinfo.xtrain"></a>`xTrain` | `Tensor.f64` |  |
| <a name="fld-gprinfo.alpha"></a>`alpha` | `Tensor.f64` |  |
| <a name="fld-gprinfo.choleskyl"></a>`choleskyL` | `Tensor.f64` |  |
| <a name="fld-gprinfo.kernel"></a>`kernel` | `gp_kernel` |  |
| <a name="fld-gprinfo.ymean"></a>`yMean` | `real` |  |
| <a name="fld-gprinfo.ystd"></a>`yStd` | `real` |  |

### <a name="val-fromgprspec"></a>`fromGprSpec`

```sml
val fromGprSpec : {
  xTrain : Tensor.f64,
  alpha : Tensor.f64,
  choleskyL : Tensor.f64,
  kernel : gp_kernel,
  yMean : real,
  yStd : real
} -> gpr_model
```

`fromGprSpec {xTrain, alpha, choleskyL, kernel, yMean, yStd}` reconstructs a validated [`gpr_model`](#type-gpr_model) from serialized state.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shapes, non-finite entries, non-positive Cholesky diagonal, or invalid kernel/scale.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgprspec.xtrain"></a>`xTrain` | `Tensor.f64` |  |
| <a name="fld-fromgprspec.alpha"></a>`alpha` | `Tensor.f64` |  |
| <a name="fld-fromgprspec.choleskyl"></a>`choleskyL` | `Tensor.f64` |  |
| <a name="fld-fromgprspec.kernel"></a>`kernel` | `gp_kernel` |  |
| <a name="fld-fromgprspec.ymean"></a>`yMean` | `real` |  |
| <a name="fld-fromgprspec.ystd"></a>`yStd` | `real` |  |

### <a name="val-fitgpc"></a>`fitGpc`

```sml
val fitGpc : gpc_config -> Tensor.f64 * Tensor.i64 -> gpc_model
```

`fitGpc cfg (x, y)` fits a binary or OvR multiclass Gaussian process classifier via Laplace approximation.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, non-finite inputs, fewer than 2 classes, or singular matrix.

### <a name="val-predictgpc"></a>`predictGpc`

```sml
val predictGpc : gpc_model -> Tensor.f64 -> Tensor.i64
```

`predictGpc model x` predicts discrete class labels of shape `[m]` for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-finite `x` or feature dimension mismatch.

### <a name="val-predictprobagpc"></a>`predictProbaGpc`

```sml
val predictProbaGpc : gpc_model -> Tensor.f64 -> Tensor.f64
```

`predictProbaGpc model x` predicts calibrated class probabilities of shape `[m, nClasses]` for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-finite `x` or feature dimension mismatch.

### <a name="val-asgpr"></a>`asGpr`

```sml
val asGpr : gpr_config -> MlPipe.regressor_spec
```

`asGpr cfg` adapts `fitGpr cfg` as an [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

### <a name="val-asgpc"></a>`asGpc`

```sml
val asGpc : gpc_config -> MlPipe.classifier_spec
```

`asGpc cfg` adapts `fitGpc cfg` as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

---

<sub>Generated by runedoc from lib/ml/ml\_gp\_sig.sml; do not edit.</sub>
