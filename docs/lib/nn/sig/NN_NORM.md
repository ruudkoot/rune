# signature NN_NORM

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_NORM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_norm\_sig.sml](../../../../lib/nn/nn_norm_sig.sml) |

## Synopsis

```sml
signature NN_NORM
structure NnNorm :> NN_NORM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnNorm`](../str/NnNorm.md) | Differentiable normalization layers (`BatchNorm1d`/`2d`, `LayerNorm`, `RMSNorm`, `GroupNorm`, `InstanceNorm`) with fused analytic VJPs. | [lib/nn/nn\_norm.sml](../../../../lib/nn/nn_norm.sml) |

Differentiable normalization layers (`BatchNorm1d`/`2d`, `LayerNorm`,
`RMSNorm`, `GroupNorm`, `InstanceNorm`) with fused analytic VJPs.

**Equivalents** PyTorch `torch.nn.BatchNorm1d`/`2d` / `LayerNorm` / `RMSNorm` /
`GroupNorm` / `InstanceNorm`, JAX `flax.linen` normalization layers.

## Contents

[Batch Normalization](#batch-normalization) &middot;
[Layer, RMS, Group &amp; Instance Normalization](#layer-rms-group--instance-normalization)

## Interface

<pre>
signature NN_NORM =
sig
  val <a href="#val-batchnormfn">batchNormFn</a> :
    {<a href="#fld-batchnormfn.training">training</a> : bool, <a href="#fld-batchnormfn.momentum">momentum</a> : real, <a href="#fld-batchnormfn.eps">eps</a> : real}
    -&gt; {input : 'a Autograd.var,
        runningMean : 'a Tensor.t,
        runningVar : 'a Tensor.t,
        weight : 'a Autograd.var option,
        bias : 'a Autograd.var option}
    -&gt; 'a Autograd.var * 'a Tensor.t * 'a Tensor.t
  val <a href="#val-batchnorm1d">batchNorm1d</a> :
    {<a href="#fld-batchnorm1d.numfeatures">numFeatures</a> : int, <a href="#fld-batchnorm1d.eps">eps</a> : real, <a href="#fld-batchnorm1d.momentum">momentum</a> : real, <a href="#fld-batchnorm1d.affine">affine</a> : bool}
    -&gt; ('a, 'a ParamTree.t) NnLayer.module
  val <a href="#val-batchnorm2d">batchNorm2d</a> :
    {<a href="#fld-batchnorm2d.numfeatures">numFeatures</a> : int, <a href="#fld-batchnorm2d.eps">eps</a> : real, <a href="#fld-batchnorm2d.momentum">momentum</a> : real, <a href="#fld-batchnorm2d.affine">affine</a> : bool}
    -&gt; ('a, 'a ParamTree.t) NnLayer.module
  val <a href="#val-layernormfn">layerNormFn</a> :
    {<a href="#fld-layernormfn.normalizedshape">normalizedShape</a> : int list, <a href="#fld-layernormfn.eps">eps</a> : real}
    -&gt; {input : 'a Autograd.var,
        weight : 'a Autograd.var option,
        bias : 'a Autograd.var option}
    -&gt; 'a Autograd.var
  val <a href="#val-layernorm">layerNorm</a> :
    {<a href="#fld-layernorm.normalizedshape">normalizedShape</a> : int list, <a href="#fld-layernorm.eps">eps</a> : real, <a href="#fld-layernorm.elementwiseaffine">elementwiseAffine</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-rmsnormfn">rmsNormFn</a> :
    {<a href="#fld-rmsnormfn.normalizedshape">normalizedShape</a> : int list, <a href="#fld-rmsnormfn.eps">eps</a> : real, <a href="#fld-rmsnormfn.offset">offset</a> : real}
    -&gt; {input : 'a Autograd.var,
        weight : 'a Autograd.var option}
    -&gt; 'a Autograd.var
  val <a href="#val-rmsnorm">rmsNorm</a> :
    {<a href="#fld-rmsnorm.normalizedshape">normalizedShape</a> : int list, <a href="#fld-rmsnorm.eps">eps</a> : real, <a href="#fld-rmsnorm.elementwiseaffine">elementwiseAffine</a> : bool, <a href="#fld-rmsnorm.offset">offset</a> : real}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-groupnormfn">groupNormFn</a> :
    {<a href="#fld-groupnormfn.numgroups">numGroups</a> : int, <a href="#fld-groupnormfn.eps">eps</a> : real}
    -&gt; {input : 'a Autograd.var,
        weight : 'a Autograd.var option,
        bias : 'a Autograd.var option}
    -&gt; 'a Autograd.var
  val <a href="#val-groupnorm">groupNorm</a> :
    {<a href="#fld-groupnorm.numgroups">numGroups</a> : int, <a href="#fld-groupnorm.numchannels">numChannels</a> : int, <a href="#fld-groupnorm.eps">eps</a> : real, <a href="#fld-groupnorm.affine">affine</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-instancenormfn">instanceNormFn</a> :
    {<a href="#fld-instancenormfn.eps">eps</a> : real}
    -&gt; {input : 'a Autograd.var,
        weight : 'a Autograd.var option,
        bias : 'a Autograd.var option}
    -&gt; 'a Autograd.var
  val <a href="#val-instancenorm">instanceNorm</a> :
    {<a href="#fld-instancenorm.numfeatures">numFeatures</a> : int, <a href="#fld-instancenorm.eps">eps</a> : real, <a href="#fld-instancenorm.affine">affine</a> : bool}
    -&gt; ('a, unit) NnLayer.module
end
</pre>

## Batch Normalization

### <a name="val-batchnormfn"></a>`batchNormFn`

```sml
val batchNormFn :
  {training : bool, momentum : real, eps : real}
  -> {input : 'a Autograd.var,
      runningMean : 'a Tensor.t,
      runningVar : 'a Tensor.t,
      weight : 'a Autograd.var option,
      bias : 'a Autograd.var option}
  -> 'a Autograd.var * 'a Tensor.t * 'a Tensor.t
```

`batchNormFn opts args` normalizes `[N, C, ...]` returning `(out, nextMean, nextVar)`.

In `training = true`, updates running statistics with `momentum` and uses
batch statistics; otherwise uses stored `runningMean` and `runningVar`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-batchnormfn.training"></a>`training` | `bool` |  |
| <a name="fld-batchnormfn.momentum"></a>`momentum` | `real` |  |
| <a name="fld-batchnormfn.eps"></a>`eps` | `real` |  |

### <a name="val-batchnorm1d"></a>`batchNorm1d`

```sml
val batchNorm1d :
  {numFeatures : int, eps : real, momentum : real, affine : bool}
  -> ('a, 'a ParamTree.t) NnLayer.module
```

`batchNorm1d cfg` builds a stateful 1-D batch normalization module (`[N, C]` or `[N, C, L]`).

State stores `"running_mean"`, `"running_var"`, and `"num_batches_tracked"`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid feature count, momentum, or eps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-batchnorm1d.numfeatures"></a>`numFeatures` | `int` |  |
| <a name="fld-batchnorm1d.eps"></a>`eps` | `real` |  |
| <a name="fld-batchnorm1d.momentum"></a>`momentum` | `real` |  |
| <a name="fld-batchnorm1d.affine"></a>`affine` | `bool` |  |

### <a name="val-batchnorm2d"></a>`batchNorm2d`

```sml
val batchNorm2d :
  {numFeatures : int, eps : real, momentum : real, affine : bool}
  -> ('a, 'a ParamTree.t) NnLayer.module
```

`batchNorm2d cfg` builds a stateful 2-D batch normalization module (`[N, C, H, W]`).

State stores `"running_mean"`, `"running_var"`, and `"num_batches_tracked"`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid feature count, momentum, or eps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-batchnorm2d.numfeatures"></a>`numFeatures` | `int` |  |
| <a name="fld-batchnorm2d.eps"></a>`eps` | `real` |  |
| <a name="fld-batchnorm2d.momentum"></a>`momentum` | `real` |  |
| <a name="fld-batchnorm2d.affine"></a>`affine` | `bool` |  |

## Layer, RMS, Group &amp; Instance Normalization

### <a name="val-layernormfn"></a>`layerNormFn`

```sml
val layerNormFn :
  {normalizedShape : int list, eps : real}
  -> {input : 'a Autograd.var,
      weight : 'a Autograd.var option,
      bias : 'a Autograd.var option}
  -> 'a Autograd.var
```

`layerNormFn opts args` normalizes over trailing `normalizedShape` with fused analytic VJP.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layernormfn.normalizedshape"></a>`normalizedShape` | `int list` |  |
| <a name="fld-layernormfn.eps"></a>`eps` | `real` |  |

### <a name="val-layernorm"></a>`layerNorm`

```sml
val layerNorm :
  {normalizedShape : int list, eps : real, elementwiseAffine : bool}
  -> ('a, unit) NnLayer.module
```

`layerNorm cfg` constructs a LayerNorm `('a, unit) NnLayer.module`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid `normalizedShape` or `eps`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layernorm.normalizedshape"></a>`normalizedShape` | `int list` |  |
| <a name="fld-layernorm.eps"></a>`eps` | `real` |  |
| <a name="fld-layernorm.elementwiseaffine"></a>`elementwiseAffine` | `bool` |  |

### <a name="val-rmsnormfn"></a>`rmsNormFn`

```sml
val rmsNormFn :
  {normalizedShape : int list, eps : real, offset : real}
  -> {input : 'a Autograd.var,
      weight : 'a Autograd.var option}
  -> 'a Autograd.var
```

`rmsNormFn opts args` normalizes root-mean-square over trailing `normalizedShape`.

Scales by `(offset + weight)` when `weight` is provided (supporting `offset = 1.0`).

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rmsnormfn.normalizedshape"></a>`normalizedShape` | `int list` |  |
| <a name="fld-rmsnormfn.eps"></a>`eps` | `real` |  |
| <a name="fld-rmsnormfn.offset"></a>`offset` | `real` |  |

### <a name="val-rmsnorm"></a>`rmsNorm`

```sml
val rmsNorm :
  {normalizedShape : int list, eps : real, elementwiseAffine : bool, offset : real}
  -> ('a, unit) NnLayer.module
```

`rmsNorm cfg` constructs an RMSNorm `('a, unit) NnLayer.module`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid `normalizedShape`, `eps`, or `offset`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rmsnorm.normalizedshape"></a>`normalizedShape` | `int list` |  |
| <a name="fld-rmsnorm.eps"></a>`eps` | `real` |  |
| <a name="fld-rmsnorm.elementwiseaffine"></a>`elementwiseAffine` | `bool` |  |
| <a name="fld-rmsnorm.offset"></a>`offset` | `real` |  |

### <a name="val-groupnormfn"></a>`groupNormFn`

```sml
val groupNormFn :
  {numGroups : int, eps : real}
  -> {input : 'a Autograd.var,
      weight : 'a Autograd.var option,
      bias : 'a Autograd.var option}
  -> 'a Autograd.var
```

`groupNormFn opts args` normalizes `numGroups` channel groups over `[N, C, ...]`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-groupnormfn.numgroups"></a>`numGroups` | `int` |  |
| <a name="fld-groupnormfn.eps"></a>`eps` | `real` |  |

### <a name="val-groupnorm"></a>`groupNorm`

```sml
val groupNorm :
  {numGroups : int, numChannels : int, eps : real, affine : bool}
  -> ('a, unit) NnLayer.module
```

`groupNorm cfg` constructs a GroupNorm `('a, unit) NnLayer.module`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `numChannels` is not divisible by `numGroups`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-groupnorm.numgroups"></a>`numGroups` | `int` |  |
| <a name="fld-groupnorm.numchannels"></a>`numChannels` | `int` |  |
| <a name="fld-groupnorm.eps"></a>`eps` | `real` |  |
| <a name="fld-groupnorm.affine"></a>`affine` | `bool` |  |

### <a name="val-instancenormfn"></a>`instanceNormFn`

```sml
val instanceNormFn :
  {eps : real}
  -> {input : 'a Autograd.var,
      weight : 'a Autograd.var option,
      bias : 'a Autograd.var option}
  -> 'a Autograd.var
```

`instanceNormFn opts args` normalizes each `(n, c)` spatial map over `[N, C, ...]`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-instancenormfn.eps"></a>`eps` | `real` |  |

### <a name="val-instancenorm"></a>`instanceNorm`

```sml
val instanceNorm :
  {numFeatures : int, eps : real, affine : bool}
  -> ('a, unit) NnLayer.module
```

`instanceNorm cfg` constructs an InstanceNorm `('a, unit) NnLayer.module`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid feature count or `eps`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-instancenorm.numfeatures"></a>`numFeatures` | `int` |  |
| <a name="fld-instancenorm.eps"></a>`eps` | `real` |  |
| <a name="fld-instancenorm.affine"></a>`affine` | `bool` |  |

---

<sub>Generated by runedoc from lib/nn/nn\_norm\_sig.sml; do not edit.</sub>
