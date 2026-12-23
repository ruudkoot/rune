# signature NN_INIT

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_INIT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_init\_sig.sml](../../../../lib/nn/nn_init_sig.sml) |

## Synopsis

```sml
signature NN_INIT
structure NnInit :> NN_INIT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnInit`](../str/NnInit.md) | Deterministic neural-network parameter initializers parameterized by `'a TensorDtype.dtype` and splittable `Random.gen`. | [lib/nn/nn\_init.sml](../../../../lib/nn/nn_init.sml) |

Deterministic neural-network parameter initializers parameterized by
`'a TensorDtype.dtype` and splittable [`Random.gen`](../../random/sig/RANDOM.md#type-gen).

External equivalents: PyTorch torch.nn.init, JAX jax.nn.initializers,
Flax linen.initializers.

## Interface

<pre>
signature NN_INIT =
sig
  datatype <a href="#type-fan_mode">fan_mode</a> =
      <a href="#con-fanin">FanIn</a>
    | <a href="#con-fanout">FanOut</a>
  datatype <a href="#type-nonlinearity">nonlinearity</a> =
      <a href="#con-linear">Linear</a>
    | <a href="#con-conv1d">Conv1d</a>
    | <a href="#con-conv2d">Conv2d</a>
    | <a href="#con-conv3d">Conv3d</a>
    | <a href="#con-sigmoid">Sigmoid</a>
    | <a href="#con-tanh">Tanh</a>
    | <a href="#con-relu">ReLU</a>
    | <a href="#con-leakyrelu">LeakyReLU</a> of real
    | <a href="#con-selu">SELU</a>
  val <a href="#val-calculategain">calculateGain</a> : nonlinearity -&gt; real
  val <a href="#val-calculatefans">calculateFans</a> : int list -&gt; int * int
  val <a href="#val-zeros">zeros</a> : 'a TensorDtype.dtype -&gt; int list -&gt; 'a Tensor.t
  val <a href="#val-ones">ones</a> : 'a TensorDtype.dtype -&gt; int list -&gt; 'a Tensor.t
  val <a href="#val-constant">constant</a> : 'a TensorDtype.dtype -&gt; int list -&gt; real -&gt; 'a Tensor.t
  val <a href="#val-uniform">uniform</a> :
    {<a href="#fld-uniform.low">low</a> : real, <a href="#fld-uniform.high">high</a> : real}
    -&gt; 'a TensorDtype.dtype -&gt; int list -&gt; Random.gen -&gt; 'a Tensor.t * Random.gen
  val <a href="#val-normal">normal</a> :
    {<a href="#fld-normal.mean">mean</a> : real, <a href="#fld-normal.std">std</a> : real}
    -&gt; 'a TensorDtype.dtype -&gt; int list -&gt; Random.gen -&gt; 'a Tensor.t * Random.gen
  val <a href="#val-truncnormal">truncNormal</a> :
    {<a href="#fld-truncnormal.mean">mean</a> : real, <a href="#fld-truncnormal.std">std</a> : real, <a href="#fld-truncnormal.a">a</a> : real, <a href="#fld-truncnormal.b">b</a> : real}
    -&gt; 'a TensorDtype.dtype -&gt; int list -&gt; Random.gen -&gt; 'a Tensor.t * Random.gen
  val <a href="#val-xavieruniform">xavierUniform</a> :
    {<a href="#fld-xavieruniform.gain">gain</a> : real}
    -&gt; 'a TensorDtype.dtype -&gt; int list -&gt; Random.gen -&gt; 'a Tensor.t * Random.gen
  val <a href="#val-xaviernormal">xavierNormal</a> :
    {<a href="#fld-xaviernormal.gain">gain</a> : real}
    -&gt; 'a TensorDtype.dtype -&gt; int list -&gt; Random.gen -&gt; 'a Tensor.t * Random.gen
  val <a href="#val-kaiminguniform">kaimingUniform</a> :
    {<a href="#fld-kaiminguniform.mode">mode</a> : fan_mode, <a href="#fld-kaiminguniform.nonlinearity">nonlinearity</a> : nonlinearity}
    -&gt; 'a TensorDtype.dtype -&gt; int list -&gt; Random.gen -&gt; 'a Tensor.t * Random.gen
  val <a href="#val-kaimingnormal">kaimingNormal</a> :
    {<a href="#fld-kaimingnormal.mode">mode</a> : fan_mode, <a href="#fld-kaimingnormal.nonlinearity">nonlinearity</a> : nonlinearity}
    -&gt; 'a TensorDtype.dtype -&gt; int list -&gt; Random.gen -&gt; 'a Tensor.t * Random.gen
  val <a href="#val-orthogonal">orthogonal</a> :
    {<a href="#fld-orthogonal.gain">gain</a> : real}
    -&gt; 'a TensorDtype.dtype -&gt; int list -&gt; Random.gen -&gt; 'a Tensor.t * Random.gen
  val <a href="#val-dirac">dirac</a> : {<a href="#fld-dirac.groups">groups</a> : int} -&gt; 'a TensorDtype.dtype -&gt; int list -&gt; 'a Tensor.t
  val <a href="#val-sparse">sparse</a> :
    {<a href="#fld-sparse.sparsity">sparsity</a> : real, <a href="#fld-sparse.std">std</a> : real}
    -&gt; 'a TensorDtype.dtype -&gt; int list -&gt; Random.gen -&gt; 'a Tensor.t * Random.gen
end
</pre>

### <a name="type-fan_mode"></a>`fan_mode`

```sml
datatype fan_mode =
    FanIn
  | FanOut
```

Fan computation mode for Kaiming (He) variance-scaling initializers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fanin"></a>`FanIn` |  | Preserve variance in the forward pass (`fan_in`). |
| <a name="con-fanout"></a>`FanOut` |  | Preserve variance in the backward pass (`fan_out`). |

### <a name="type-nonlinearity"></a>`nonlinearity`

```sml
datatype nonlinearity =
    Linear
  | Conv1d
  | Conv2d
  | Conv3d
  | Sigmoid
  | Tanh
  | ReLU
  | LeakyReLU of real
  | SELU
```

Activation nonlinearity used to compute variance-preserving gain factors.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linear"></a>`Linear` |  | Identity/linear activation (`gain = 1.0`). |
| <a name="con-conv1d"></a>`Conv1d` |  | 1-D convolution (`gain = 1.0`). |
| <a name="con-conv2d"></a>`Conv2d` |  | 2-D convolution (`gain = 1.0`). |
| <a name="con-conv3d"></a>`Conv3d` |  | 3-D convolution (`gain = 1.0`). |
| <a name="con-sigmoid"></a>`Sigmoid` |  | Logistic sigmoid (`gain = 1.0`). |
| <a name="con-tanh"></a>`Tanh` |  | Hyperbolic tangent (`gain = 5 / 3`). |
| <a name="con-relu"></a>`ReLU` |  | Rectified linear unit (`gain = sqrt 2`). |
| <a name="con-leakyrelu"></a>`LeakyReLU` | `real` | Leaky ReLU with negative slope `alpha`. |
| <a name="con-selu"></a>`SELU` |  | Scaled exponential linear unit (`gain = 0.75`). |

### <a name="val-calculategain"></a>`calculateGain`

```sml
val calculateGain : nonlinearity -> real
```

`calculateGain nl` returns the recommended scaling factor for nonlinearity `nl`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if [`LeakyReLU`](#con-leakyrelu) slope is non-finite.

### <a name="val-calculatefans"></a>`calculateFans`

```sml
val calculateFans : int list -> int * int
```

`calculateFans shape` computes `(fanIn, fanOut)` for a weight tensor of rank \>= 2.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` if `List.length shape < 2`.

### <a name="val-zeros"></a>`zeros`

```sml
val zeros : 'a TensorDtype.dtype -> int list -> 'a Tensor.t
```

`zeros dt shape` returns a zero-filled tensor of dtype `dt` and shape `shape`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` if any dimension is negative.

### <a name="val-ones"></a>`ones`

```sml
val ones : 'a TensorDtype.dtype -> int list -> 'a Tensor.t
```

`ones dt shape` returns a one-filled tensor of dtype `dt` and shape `shape`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` if any dimension is negative.

### <a name="val-constant"></a>`constant`

```sml
val constant : 'a TensorDtype.dtype -> int list -> real -> 'a Tensor.t
```

`constant dt shape v` returns a tensor of dtype `dt` and shape `shape` filled with `v`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `DtypeMismatch` on invalid shape or dtype.

### <a name="val-uniform"></a>`uniform`

```sml
val uniform :
  {low : real, high : real}
  -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen
```

`uniform {low, high} dt shape gen` draws uniform samples in `[low, high)` as dtype `dt`.

**Raises** [`NnError`](../str/NnError.md) with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-uniform.low"></a>`low` | `real` |  |
| <a name="fld-uniform.high"></a>`high` | `real` |  |

### <a name="val-normal"></a>`normal`

```sml
val normal :
  {mean : real, std : real}
  -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen
```

`normal {mean, std} dt shape gen` draws normal samples with `mean` and `std` as dtype `dt`.

**Raises** [`NnError`](../str/NnError.md) with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normal.mean"></a>`mean` | `real` |  |
| <a name="fld-normal.std"></a>`std` | `real` |  |

### <a name="val-truncnormal"></a>`truncNormal`

```sml
val truncNormal :
  {mean : real, std : real, a : real, b : real}
  -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen
```

`truncNormal {mean, std, a, b} dt shape gen` draws normal samples truncated to `[a, b]`.

**Raises** [`NnError`](../str/NnError.md) with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-truncnormal.mean"></a>`mean` | `real` |  |
| <a name="fld-truncnormal.std"></a>`std` | `real` |  |
| <a name="fld-truncnormal.a"></a>`a` | `real` |  |
| <a name="fld-truncnormal.b"></a>`b` | `real` |  |

### <a name="val-xavieruniform"></a>`xavierUniform`

```sml
val xavierUniform :
  {gain : real}
  -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen
```

`xavierUniform {gain} dt shape gen` draws Glorot uniform weights scaled by `gain`.

**Raises** [`NnError`](../str/NnError.md) with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xavieruniform.gain"></a>`gain` | `real` |  |

### <a name="val-xaviernormal"></a>`xavierNormal`

```sml
val xavierNormal :
  {gain : real}
  -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen
```

`xavierNormal {gain} dt shape gen` draws Glorot normal weights scaled by `gain`.

**Raises** [`NnError`](../str/NnError.md) with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xaviernormal.gain"></a>`gain` | `real` |  |

### <a name="val-kaiminguniform"></a>`kaimingUniform`

```sml
val kaimingUniform :
  {mode : fan_mode, nonlinearity : nonlinearity}
  -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen
```

`kaimingUniform {mode, nonlinearity} dt shape gen` draws He uniform weights.

**Raises** [`NnError`](../str/NnError.md) with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kaiminguniform.mode"></a>`mode` | `fan_mode` |  |
| <a name="fld-kaiminguniform.nonlinearity"></a>`nonlinearity` | `nonlinearity` |  |

### <a name="val-kaimingnormal"></a>`kaimingNormal`

```sml
val kaimingNormal :
  {mode : fan_mode, nonlinearity : nonlinearity}
  -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen
```

`kaimingNormal {mode, nonlinearity} dt shape gen` draws He normal weights.

**Raises** [`NnError`](../str/NnError.md) with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kaimingnormal.mode"></a>`mode` | `fan_mode` |  |
| <a name="fld-kaimingnormal.nonlinearity"></a>`nonlinearity` | `nonlinearity` |  |

### <a name="val-orthogonal"></a>`orthogonal`

```sml
val orthogonal :
  {gain : real}
  -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen
```

`orthogonal {gain} dt shape gen` draws a (semi-)orthogonal matrix via [`Lapack.qr`](../../tensor/sig/LAPACK.md#val-qr).

**Raises** [`NnError`](../str/NnError.md) with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-orthogonal.gain"></a>`gain` | `real` |  |

### <a name="val-dirac"></a>`dirac`

```sml
val dirac : {groups : int} -> 'a TensorDtype.dtype -> int list -> 'a Tensor.t
```

`dirac {groups} dt shape` initializes 3-D/4-D/5-D convolution weights as identity kernels.

**Raises** [`NnError`](../str/NnError.md) with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dirac.groups"></a>`groups` | `int` |  |

### <a name="val-sparse"></a>`sparse`

```sml
val sparse :
  {sparsity : real, std : real}
  -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen
```

`sparse {sparsity, std} dt shape gen` initializes a 2-D matrix with per-column sparsity.

**Raises** [`NnError`](../str/NnError.md) with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sparse.sparsity"></a>`sparsity` | `real` |  |
| <a name="fld-sparse.std"></a>`std` | `real` |  |

---

<sub>Generated by runedoc from lib/nn/nn\_init\_sig.sml; do not edit.</sub>
