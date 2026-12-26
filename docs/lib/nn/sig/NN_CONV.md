# signature NN_CONV

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_CONV**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_conv\_sig.sml](../../../../lib/nn/nn_conv_sig.sml) |

## Synopsis

```sml
signature NN_CONV
structure NnConv :> NN_CONV
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnConv`](../str/NnConv.md) | 1-D/2-D/3-D convolutions, transposed convolutions, pooling layers, and 2-D spatial upsampling with fused `im2col`/`Blas.gemm` forward and `col2im` adjoints. | [lib/nn/nn\_conv.sml](../../../../lib/nn/nn_conv.sml) |

1-D/2-D/3-D convolutions, transposed convolutions, pooling layers, and 2-D
spatial upsampling with fused `im2col`/[`Blas.gemm`](../../tensor/sig/BLAS.md#val-gemm) forward and `col2im` adjoints.

**Equivalents** PyTorch `torch.nn.Conv1d`/`2d`/`3d` / `ConvTranspose1d`/`2d` /
`MaxPool` / `AvgPool` / `AdaptiveAvgPool` / `Upsample`, JAX `flax.linen.Conv`.

## Contents

[1-D, 2-D, and 3-D Convolutions](#1-d-2-d-and-3-d-convolutions) &middot;
[1-D and 2-D Transposed Convolutions](#1-d-and-2-d-transposed-convolutions) &middot;
[Pooling &amp; Spatial Upsampling](#pooling--spatial-upsampling)

## Interface

<pre>
signature NN_CONV =
sig
  val <a href="#val-conv1dfn">conv1dFn</a> :
    {<a href="#fld-conv1dfn.stride">stride</a> : int, <a href="#fld-conv1dfn.padding">padding</a> : int, <a href="#fld-conv1dfn.dilation">dilation</a> : int, <a href="#fld-conv1dfn.groups">groups</a> : int}
    -&gt; {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
    -&gt; 'a Autograd.var
  val <a href="#val-conv1d">conv1d</a> :
    {<a href="#fld-conv1d.inchannels">inChannels</a> : int, <a href="#fld-conv1d.outchannels">outChannels</a> : int, <a href="#fld-conv1d.kernelsize">kernelSize</a> : int,
     <a href="#fld-conv1d.stride">stride</a> : int, <a href="#fld-conv1d.padding">padding</a> : int, <a href="#fld-conv1d.dilation">dilation</a> : int, <a href="#fld-conv1d.groups">groups</a> : int, <a href="#fld-conv1d.bias">bias</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-conv2dfn">conv2dFn</a> :
    {<a href="#fld-conv2dfn.stride">stride</a> : int * int, <a href="#fld-conv2dfn.padding">padding</a> : int * int, <a href="#fld-conv2dfn.dilation">dilation</a> : int * int, <a href="#fld-conv2dfn.groups">groups</a> : int}
    -&gt; {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
    -&gt; 'a Autograd.var
  val <a href="#val-conv2d">conv2d</a> :
    {<a href="#fld-conv2d.inchannels">inChannels</a> : int, <a href="#fld-conv2d.outchannels">outChannels</a> : int, <a href="#fld-conv2d.kernelsize">kernelSize</a> : int * int,
     <a href="#fld-conv2d.stride">stride</a> : int * int, <a href="#fld-conv2d.padding">padding</a> : int * int, <a href="#fld-conv2d.dilation">dilation</a> : int * int,
     <a href="#fld-conv2d.groups">groups</a> : int, <a href="#fld-conv2d.bias">bias</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-conv3dfn">conv3dFn</a> :
    {<a href="#fld-conv3dfn.stride">stride</a> : int * int * int, <a href="#fld-conv3dfn.padding">padding</a> : int * int * int,
     <a href="#fld-conv3dfn.dilation">dilation</a> : int * int * int, <a href="#fld-conv3dfn.groups">groups</a> : int}
    -&gt; {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
    -&gt; 'a Autograd.var
  val <a href="#val-conv3d">conv3d</a> :
    {<a href="#fld-conv3d.inchannels">inChannels</a> : int, <a href="#fld-conv3d.outchannels">outChannels</a> : int, <a href="#fld-conv3d.kernelsize">kernelSize</a> : int * int * int,
     <a href="#fld-conv3d.stride">stride</a> : int * int * int, <a href="#fld-conv3d.padding">padding</a> : int * int * int,
     <a href="#fld-conv3d.dilation">dilation</a> : int * int * int, <a href="#fld-conv3d.groups">groups</a> : int, <a href="#fld-conv3d.bias">bias</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-convtranspose1dfn">convTranspose1dFn</a> :
    {<a href="#fld-convtranspose1dfn.stride">stride</a> : int, <a href="#fld-convtranspose1dfn.padding">padding</a> : int, <a href="#fld-convtranspose1dfn.outputpadding">outputPadding</a> : int, <a href="#fld-convtranspose1dfn.dilation">dilation</a> : int, <a href="#fld-convtranspose1dfn.groups">groups</a> : int}
    -&gt; {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
    -&gt; 'a Autograd.var
  val <a href="#val-convtranspose1d">convTranspose1d</a> :
    {<a href="#fld-convtranspose1d.inchannels">inChannels</a> : int, <a href="#fld-convtranspose1d.outchannels">outChannels</a> : int, <a href="#fld-convtranspose1d.kernelsize">kernelSize</a> : int,
     <a href="#fld-convtranspose1d.stride">stride</a> : int, <a href="#fld-convtranspose1d.padding">padding</a> : int, <a href="#fld-convtranspose1d.outputpadding">outputPadding</a> : int,
     <a href="#fld-convtranspose1d.dilation">dilation</a> : int, <a href="#fld-convtranspose1d.groups">groups</a> : int, <a href="#fld-convtranspose1d.bias">bias</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-convtranspose2dfn">convTranspose2dFn</a> :
    {<a href="#fld-convtranspose2dfn.stride">stride</a> : int * int, <a href="#fld-convtranspose2dfn.padding">padding</a> : int * int, <a href="#fld-convtranspose2dfn.outputpadding">outputPadding</a> : int * int,
     <a href="#fld-convtranspose2dfn.dilation">dilation</a> : int * int, <a href="#fld-convtranspose2dfn.groups">groups</a> : int}
    -&gt; {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
    -&gt; 'a Autograd.var
  val <a href="#val-convtranspose2d">convTranspose2d</a> :
    {<a href="#fld-convtranspose2d.inchannels">inChannels</a> : int, <a href="#fld-convtranspose2d.outchannels">outChannels</a> : int, <a href="#fld-convtranspose2d.kernelsize">kernelSize</a> : int * int,
     <a href="#fld-convtranspose2d.stride">stride</a> : int * int, <a href="#fld-convtranspose2d.padding">padding</a> : int * int, <a href="#fld-convtranspose2d.outputpadding">outputPadding</a> : int * int,
     <a href="#fld-convtranspose2d.dilation">dilation</a> : int * int, <a href="#fld-convtranspose2d.groups">groups</a> : int, <a href="#fld-convtranspose2d.bias">bias</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-maxpool1dfn">maxPool1dFn</a> :
    {<a href="#fld-maxpool1dfn.kernel">kernel</a> : int, <a href="#fld-maxpool1dfn.stride">stride</a> : int, <a href="#fld-maxpool1dfn.padding">padding</a> : int, <a href="#fld-maxpool1dfn.dilation">dilation</a> : int, <a href="#fld-maxpool1dfn.ceilmode">ceilMode</a> : bool}
    -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-maxpool1d">maxPool1d</a> :
    {<a href="#fld-maxpool1d.kernel">kernel</a> : int, <a href="#fld-maxpool1d.stride">stride</a> : int, <a href="#fld-maxpool1d.padding">padding</a> : int, <a href="#fld-maxpool1d.dilation">dilation</a> : int, <a href="#fld-maxpool1d.ceilmode">ceilMode</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-maxpool2dfn">maxPool2dFn</a> :
    {<a href="#fld-maxpool2dfn.kernel">kernel</a> : int * int, <a href="#fld-maxpool2dfn.stride">stride</a> : int * int, <a href="#fld-maxpool2dfn.padding">padding</a> : int * int,
     <a href="#fld-maxpool2dfn.dilation">dilation</a> : int * int, <a href="#fld-maxpool2dfn.ceilmode">ceilMode</a> : bool}
    -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-maxpool2d">maxPool2d</a> :
    {<a href="#fld-maxpool2d.kernel">kernel</a> : int * int, <a href="#fld-maxpool2d.stride">stride</a> : int * int, <a href="#fld-maxpool2d.padding">padding</a> : int * int,
     <a href="#fld-maxpool2d.dilation">dilation</a> : int * int, <a href="#fld-maxpool2d.ceilmode">ceilMode</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-avgpool1dfn">avgPool1dFn</a> :
    {<a href="#fld-avgpool1dfn.kernel">kernel</a> : int, <a href="#fld-avgpool1dfn.stride">stride</a> : int, <a href="#fld-avgpool1dfn.padding">padding</a> : int, <a href="#fld-avgpool1dfn.ceilmode">ceilMode</a> : bool, <a href="#fld-avgpool1dfn.countincludepad">countIncludePad</a> : bool}
    -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-avgpool1d">avgPool1d</a> :
    {<a href="#fld-avgpool1d.kernel">kernel</a> : int, <a href="#fld-avgpool1d.stride">stride</a> : int, <a href="#fld-avgpool1d.padding">padding</a> : int, <a href="#fld-avgpool1d.ceilmode">ceilMode</a> : bool, <a href="#fld-avgpool1d.countincludepad">countIncludePad</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-avgpool2dfn">avgPool2dFn</a> :
    {<a href="#fld-avgpool2dfn.kernel">kernel</a> : int * int, <a href="#fld-avgpool2dfn.stride">stride</a> : int * int, <a href="#fld-avgpool2dfn.padding">padding</a> : int * int,
     <a href="#fld-avgpool2dfn.ceilmode">ceilMode</a> : bool, <a href="#fld-avgpool2dfn.countincludepad">countIncludePad</a> : bool}
    -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-avgpool2d">avgPool2d</a> :
    {<a href="#fld-avgpool2d.kernel">kernel</a> : int * int, <a href="#fld-avgpool2d.stride">stride</a> : int * int, <a href="#fld-avgpool2d.padding">padding</a> : int * int,
     <a href="#fld-avgpool2d.ceilmode">ceilMode</a> : bool, <a href="#fld-avgpool2d.countincludepad">countIncludePad</a> : bool}
    -&gt; ('a, unit) NnLayer.module
  val <a href="#val-adaptiveavgpool1dfn">adaptiveAvgPool1dFn</a> : {<a href="#fld-adaptiveavgpool1dfn.outputlen">outputLen</a> : int} -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-adaptiveavgpool1d">adaptiveAvgPool1d</a> : {<a href="#fld-adaptiveavgpool1d.outputlen">outputLen</a> : int} -&gt; ('a, unit) NnLayer.module
  val <a href="#val-adaptiveavgpool2dfn">adaptiveAvgPool2dFn</a> : {<a href="#fld-adaptiveavgpool2dfn.outputsize">outputSize</a> : int * int} -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-adaptiveavgpool2d">adaptiveAvgPool2d</a> : {<a href="#fld-adaptiveavgpool2d.outputsize">outputSize</a> : int * int} -&gt; ('a, unit) NnLayer.module
  val <a href="#val-upsamplenearest2dfn">upsampleNearest2dFn</a> : {<a href="#fld-upsamplenearest2dfn.outputsize">outputSize</a> : int * int} -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-upsamplenearest2d">upsampleNearest2d</a> : {<a href="#fld-upsamplenearest2d.outputsize">outputSize</a> : int * int} -&gt; ('a, unit) NnLayer.module
  val <a href="#val-upsamplebilinear2dfn">upsampleBilinear2dFn</a> :
    {<a href="#fld-upsamplebilinear2dfn.outputsize">outputSize</a> : int * int, <a href="#fld-upsamplebilinear2dfn.aligncorners">alignCorners</a> : bool} -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-upsamplebilinear2d">upsampleBilinear2d</a> :
    {<a href="#fld-upsamplebilinear2d.outputsize">outputSize</a> : int * int, <a href="#fld-upsamplebilinear2d.aligncorners">alignCorners</a> : bool} -&gt; ('a, unit) NnLayer.module
end
</pre>

## 1-D, 2-D, and 3-D Convolutions

### <a name="val-conv1dfn"></a>`conv1dFn`

```sml
val conv1dFn :
  {stride : int, padding : int, dilation : int, groups : int}
  -> {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
  -> 'a Autograd.var
```

`conv1dFn opts {input, weight, bias}` computes 1-D convolution over `[N, C, L]` or `[C, L]`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conv1dfn.stride"></a>`stride` | `int` |  |
| <a name="fld-conv1dfn.padding"></a>`padding` | `int` |  |
| <a name="fld-conv1dfn.dilation"></a>`dilation` | `int` |  |
| <a name="fld-conv1dfn.groups"></a>`groups` | `int` |  |

### <a name="val-conv1d"></a>`conv1d`

```sml
val conv1d :
  {inChannels : int, outChannels : int, kernelSize : int,
   stride : int, padding : int, dilation : int, groups : int, bias : bool}
  -> ('a, unit) NnLayer.module
```

`conv1d cfg` constructs a 1-D convolution `('a, unit) NnLayer.module`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` or `ShapeMismatch` on invalid hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conv1d.inchannels"></a>`inChannels` | `int` |  |
| <a name="fld-conv1d.outchannels"></a>`outChannels` | `int` |  |
| <a name="fld-conv1d.kernelsize"></a>`kernelSize` | `int` |  |
| <a name="fld-conv1d.stride"></a>`stride` | `int` |  |
| <a name="fld-conv1d.padding"></a>`padding` | `int` |  |
| <a name="fld-conv1d.dilation"></a>`dilation` | `int` |  |
| <a name="fld-conv1d.groups"></a>`groups` | `int` |  |
| <a name="fld-conv1d.bias"></a>`bias` | `bool` |  |

### <a name="val-conv2dfn"></a>`conv2dFn`

```sml
val conv2dFn :
  {stride : int * int, padding : int * int, dilation : int * int, groups : int}
  -> {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
  -> 'a Autograd.var
```

`conv2dFn opts {input, weight, bias}` computes 2-D convolution over `[N, C, H, W]` or `[C, H, W]`.

Consults `NnBackend.currentBackend ()` `#conv2dForward` when registered.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conv2dfn.stride"></a>`stride` | `int * int` |  |
| <a name="fld-conv2dfn.padding"></a>`padding` | `int * int` |  |
| <a name="fld-conv2dfn.dilation"></a>`dilation` | `int * int` |  |
| <a name="fld-conv2dfn.groups"></a>`groups` | `int` |  |

### <a name="val-conv2d"></a>`conv2d`

```sml
val conv2d :
  {inChannels : int, outChannels : int, kernelSize : int * int,
   stride : int * int, padding : int * int, dilation : int * int,
   groups : int, bias : bool}
  -> ('a, unit) NnLayer.module
```

`conv2d cfg` constructs a 2-D convolution `('a, unit) NnLayer.module`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` or `ShapeMismatch` on invalid hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conv2d.inchannels"></a>`inChannels` | `int` |  |
| <a name="fld-conv2d.outchannels"></a>`outChannels` | `int` |  |
| <a name="fld-conv2d.kernelsize"></a>`kernelSize` | `int * int` |  |
| <a name="fld-conv2d.stride"></a>`stride` | `int * int` |  |
| <a name="fld-conv2d.padding"></a>`padding` | `int * int` |  |
| <a name="fld-conv2d.dilation"></a>`dilation` | `int * int` |  |
| <a name="fld-conv2d.groups"></a>`groups` | `int` |  |
| <a name="fld-conv2d.bias"></a>`bias` | `bool` |  |

### <a name="val-conv3dfn"></a>`conv3dFn`

```sml
val conv3dFn :
  {stride : int * int * int, padding : int * int * int,
   dilation : int * int * int, groups : int}
  -> {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
  -> 'a Autograd.var
```

`conv3dFn opts {input, weight, bias}` computes 3-D convolution over `[N, C, D, H, W]` or `[C, D, H, W]`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conv3dfn.stride"></a>`stride` | `int * int * int` |  |
| <a name="fld-conv3dfn.padding"></a>`padding` | `int * int * int` |  |
| <a name="fld-conv3dfn.dilation"></a>`dilation` | `int * int * int` |  |
| <a name="fld-conv3dfn.groups"></a>`groups` | `int` |  |

### <a name="val-conv3d"></a>`conv3d`

```sml
val conv3d :
  {inChannels : int, outChannels : int, kernelSize : int * int * int,
   stride : int * int * int, padding : int * int * int,
   dilation : int * int * int, groups : int, bias : bool}
  -> ('a, unit) NnLayer.module
```

`conv3d cfg` constructs a 3-D convolution `('a, unit) NnLayer.module`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` or `ShapeMismatch` on invalid hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conv3d.inchannels"></a>`inChannels` | `int` |  |
| <a name="fld-conv3d.outchannels"></a>`outChannels` | `int` |  |
| <a name="fld-conv3d.kernelsize"></a>`kernelSize` | `int * int * int` |  |
| <a name="fld-conv3d.stride"></a>`stride` | `int * int * int` |  |
| <a name="fld-conv3d.padding"></a>`padding` | `int * int * int` |  |
| <a name="fld-conv3d.dilation"></a>`dilation` | `int * int * int` |  |
| <a name="fld-conv3d.groups"></a>`groups` | `int` |  |
| <a name="fld-conv3d.bias"></a>`bias` | `bool` |  |

## 1-D and 2-D Transposed Convolutions

### <a name="val-convtranspose1dfn"></a>`convTranspose1dFn`

```sml
val convTranspose1dFn :
  {stride : int, padding : int, outputPadding : int, dilation : int, groups : int}
  -> {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
  -> 'a Autograd.var
```

`convTranspose1dFn opts {input, weight, bias}` computes 1-D transposed convolution.

Weight has shape `[inChannels, outChannels div groups, kernelSize]`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convtranspose1dfn.stride"></a>`stride` | `int` |  |
| <a name="fld-convtranspose1dfn.padding"></a>`padding` | `int` |  |
| <a name="fld-convtranspose1dfn.outputpadding"></a>`outputPadding` | `int` |  |
| <a name="fld-convtranspose1dfn.dilation"></a>`dilation` | `int` |  |
| <a name="fld-convtranspose1dfn.groups"></a>`groups` | `int` |  |

### <a name="val-convtranspose1d"></a>`convTranspose1d`

```sml
val convTranspose1d :
  {inChannels : int, outChannels : int, kernelSize : int,
   stride : int, padding : int, outputPadding : int,
   dilation : int, groups : int, bias : bool}
  -> ('a, unit) NnLayer.module
```

`convTranspose1d cfg` constructs a 1-D transposed convolution module.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` or `ShapeMismatch` on invalid hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convtranspose1d.inchannels"></a>`inChannels` | `int` |  |
| <a name="fld-convtranspose1d.outchannels"></a>`outChannels` | `int` |  |
| <a name="fld-convtranspose1d.kernelsize"></a>`kernelSize` | `int` |  |
| <a name="fld-convtranspose1d.stride"></a>`stride` | `int` |  |
| <a name="fld-convtranspose1d.padding"></a>`padding` | `int` |  |
| <a name="fld-convtranspose1d.outputpadding"></a>`outputPadding` | `int` |  |
| <a name="fld-convtranspose1d.dilation"></a>`dilation` | `int` |  |
| <a name="fld-convtranspose1d.groups"></a>`groups` | `int` |  |
| <a name="fld-convtranspose1d.bias"></a>`bias` | `bool` |  |

### <a name="val-convtranspose2dfn"></a>`convTranspose2dFn`

```sml
val convTranspose2dFn :
  {stride : int * int, padding : int * int, outputPadding : int * int,
   dilation : int * int, groups : int}
  -> {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
  -> 'a Autograd.var
```

`convTranspose2dFn opts {input, weight, bias}` computes 2-D transposed convolution.

Weight has shape `[inChannels, outChannels div groups, kH, kW]`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convtranspose2dfn.stride"></a>`stride` | `int * int` |  |
| <a name="fld-convtranspose2dfn.padding"></a>`padding` | `int * int` |  |
| <a name="fld-convtranspose2dfn.outputpadding"></a>`outputPadding` | `int * int` |  |
| <a name="fld-convtranspose2dfn.dilation"></a>`dilation` | `int * int` |  |
| <a name="fld-convtranspose2dfn.groups"></a>`groups` | `int` |  |

### <a name="val-convtranspose2d"></a>`convTranspose2d`

```sml
val convTranspose2d :
  {inChannels : int, outChannels : int, kernelSize : int * int,
   stride : int * int, padding : int * int, outputPadding : int * int,
   dilation : int * int, groups : int, bias : bool}
  -> ('a, unit) NnLayer.module
```

`convTranspose2d cfg` constructs a 2-D transposed convolution module.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` or `ShapeMismatch` on invalid hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convtranspose2d.inchannels"></a>`inChannels` | `int` |  |
| <a name="fld-convtranspose2d.outchannels"></a>`outChannels` | `int` |  |
| <a name="fld-convtranspose2d.kernelsize"></a>`kernelSize` | `int * int` |  |
| <a name="fld-convtranspose2d.stride"></a>`stride` | `int * int` |  |
| <a name="fld-convtranspose2d.padding"></a>`padding` | `int * int` |  |
| <a name="fld-convtranspose2d.outputpadding"></a>`outputPadding` | `int * int` |  |
| <a name="fld-convtranspose2d.dilation"></a>`dilation` | `int * int` |  |
| <a name="fld-convtranspose2d.groups"></a>`groups` | `int` |  |
| <a name="fld-convtranspose2d.bias"></a>`bias` | `bool` |  |

## Pooling &amp; Spatial Upsampling

### <a name="val-maxpool1dfn"></a>`maxPool1dFn`

```sml
val maxPool1dFn :
  {kernel : int, stride : int, padding : int, dilation : int, ceilMode : bool}
  -> 'a Autograd.var -> 'a Autograd.var
```

`maxPool1dFn opts x` applies 1-D max pooling over `[N, C, L]` or `[C, L]`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maxpool1dfn.kernel"></a>`kernel` | `int` |  |
| <a name="fld-maxpool1dfn.stride"></a>`stride` | `int` |  |
| <a name="fld-maxpool1dfn.padding"></a>`padding` | `int` |  |
| <a name="fld-maxpool1dfn.dilation"></a>`dilation` | `int` |  |
| <a name="fld-maxpool1dfn.ceilmode"></a>`ceilMode` | `bool` |  |

### <a name="val-maxpool1d"></a>`maxPool1d`

```sml
val maxPool1d :
  {kernel : int, stride : int, padding : int, dilation : int, ceilMode : bool}
  -> ('a, unit) NnLayer.module
```

`maxPool1d opts` wraps `maxPool1dFn opts` as a stateless module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maxpool1d.kernel"></a>`kernel` | `int` |  |
| <a name="fld-maxpool1d.stride"></a>`stride` | `int` |  |
| <a name="fld-maxpool1d.padding"></a>`padding` | `int` |  |
| <a name="fld-maxpool1d.dilation"></a>`dilation` | `int` |  |
| <a name="fld-maxpool1d.ceilmode"></a>`ceilMode` | `bool` |  |

### <a name="val-maxpool2dfn"></a>`maxPool2dFn`

```sml
val maxPool2dFn :
  {kernel : int * int, stride : int * int, padding : int * int,
   dilation : int * int, ceilMode : bool}
  -> 'a Autograd.var -> 'a Autograd.var
```

`maxPool2dFn opts x` applies 2-D max pooling over `[N, C, H, W]` or `[C, H, W]`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maxpool2dfn.kernel"></a>`kernel` | `int * int` |  |
| <a name="fld-maxpool2dfn.stride"></a>`stride` | `int * int` |  |
| <a name="fld-maxpool2dfn.padding"></a>`padding` | `int * int` |  |
| <a name="fld-maxpool2dfn.dilation"></a>`dilation` | `int * int` |  |
| <a name="fld-maxpool2dfn.ceilmode"></a>`ceilMode` | `bool` |  |

### <a name="val-maxpool2d"></a>`maxPool2d`

```sml
val maxPool2d :
  {kernel : int * int, stride : int * int, padding : int * int,
   dilation : int * int, ceilMode : bool}
  -> ('a, unit) NnLayer.module
```

`maxPool2d opts` wraps `maxPool2dFn opts` as a stateless module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maxpool2d.kernel"></a>`kernel` | `int * int` |  |
| <a name="fld-maxpool2d.stride"></a>`stride` | `int * int` |  |
| <a name="fld-maxpool2d.padding"></a>`padding` | `int * int` |  |
| <a name="fld-maxpool2d.dilation"></a>`dilation` | `int * int` |  |
| <a name="fld-maxpool2d.ceilmode"></a>`ceilMode` | `bool` |  |

### <a name="val-avgpool1dfn"></a>`avgPool1dFn`

```sml
val avgPool1dFn :
  {kernel : int, stride : int, padding : int, ceilMode : bool, countIncludePad : bool}
  -> 'a Autograd.var -> 'a Autograd.var
```

`avgPool1dFn opts x` applies 1-D average pooling over `[N, C, L]` or `[C, L]`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-avgpool1dfn.kernel"></a>`kernel` | `int` |  |
| <a name="fld-avgpool1dfn.stride"></a>`stride` | `int` |  |
| <a name="fld-avgpool1dfn.padding"></a>`padding` | `int` |  |
| <a name="fld-avgpool1dfn.ceilmode"></a>`ceilMode` | `bool` |  |
| <a name="fld-avgpool1dfn.countincludepad"></a>`countIncludePad` | `bool` |  |

### <a name="val-avgpool1d"></a>`avgPool1d`

```sml
val avgPool1d :
  {kernel : int, stride : int, padding : int, ceilMode : bool, countIncludePad : bool}
  -> ('a, unit) NnLayer.module
```

`avgPool1d opts` wraps `avgPool1dFn opts` as a stateless module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-avgpool1d.kernel"></a>`kernel` | `int` |  |
| <a name="fld-avgpool1d.stride"></a>`stride` | `int` |  |
| <a name="fld-avgpool1d.padding"></a>`padding` | `int` |  |
| <a name="fld-avgpool1d.ceilmode"></a>`ceilMode` | `bool` |  |
| <a name="fld-avgpool1d.countincludepad"></a>`countIncludePad` | `bool` |  |

### <a name="val-avgpool2dfn"></a>`avgPool2dFn`

```sml
val avgPool2dFn :
  {kernel : int * int, stride : int * int, padding : int * int,
   ceilMode : bool, countIncludePad : bool}
  -> 'a Autograd.var -> 'a Autograd.var
```

`avgPool2dFn opts x` applies 2-D average pooling over `[N, C, H, W]` or `[C, H, W]`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-avgpool2dfn.kernel"></a>`kernel` | `int * int` |  |
| <a name="fld-avgpool2dfn.stride"></a>`stride` | `int * int` |  |
| <a name="fld-avgpool2dfn.padding"></a>`padding` | `int * int` |  |
| <a name="fld-avgpool2dfn.ceilmode"></a>`ceilMode` | `bool` |  |
| <a name="fld-avgpool2dfn.countincludepad"></a>`countIncludePad` | `bool` |  |

### <a name="val-avgpool2d"></a>`avgPool2d`

```sml
val avgPool2d :
  {kernel : int * int, stride : int * int, padding : int * int,
   ceilMode : bool, countIncludePad : bool}
  -> ('a, unit) NnLayer.module
```

`avgPool2d opts` wraps `avgPool2dFn opts` as a stateless module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-avgpool2d.kernel"></a>`kernel` | `int * int` |  |
| <a name="fld-avgpool2d.stride"></a>`stride` | `int * int` |  |
| <a name="fld-avgpool2d.padding"></a>`padding` | `int * int` |  |
| <a name="fld-avgpool2d.ceilmode"></a>`ceilMode` | `bool` |  |
| <a name="fld-avgpool2d.countincludepad"></a>`countIncludePad` | `bool` |  |

### <a name="val-adaptiveavgpool1dfn"></a>`adaptiveAvgPool1dFn`

```sml
val adaptiveAvgPool1dFn : {outputLen : int} -> 'a Autograd.var -> 'a Autograd.var
```

`adaptiveAvgPool1dFn {outputLen} x` pools `[N, C, L]` or `[C, L]` to length `outputLen`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adaptiveavgpool1dfn.outputlen"></a>`outputLen` | `int` |  |

### <a name="val-adaptiveavgpool1d"></a>`adaptiveAvgPool1d`

```sml
val adaptiveAvgPool1d : {outputLen : int} -> ('a, unit) NnLayer.module
```

`adaptiveAvgPool1d opts` wraps `adaptiveAvgPool1dFn opts` as a stateless module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adaptiveavgpool1d.outputlen"></a>`outputLen` | `int` |  |

### <a name="val-adaptiveavgpool2dfn"></a>`adaptiveAvgPool2dFn`

```sml
val adaptiveAvgPool2dFn : {outputSize : int * int} -> 'a Autograd.var -> 'a Autograd.var
```

`adaptiveAvgPool2dFn {outputSize} x` pools `[N, C, H, W]` or `[C, H, W]` to `outputSize`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adaptiveavgpool2dfn.outputsize"></a>`outputSize` | `int * int` |  |

### <a name="val-adaptiveavgpool2d"></a>`adaptiveAvgPool2d`

```sml
val adaptiveAvgPool2d : {outputSize : int * int} -> ('a, unit) NnLayer.module
```

`adaptiveAvgPool2d opts` wraps `adaptiveAvgPool2dFn opts` as a stateless module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adaptiveavgpool2d.outputsize"></a>`outputSize` | `int * int` |  |

### <a name="val-upsamplenearest2dfn"></a>`upsampleNearest2dFn`

```sml
val upsampleNearest2dFn : {outputSize : int * int} -> 'a Autograd.var -> 'a Autograd.var
```

`upsampleNearest2dFn {outputSize} x` resizes 2-D spatial maps via nearest-neighbor.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-upsamplenearest2dfn.outputsize"></a>`outputSize` | `int * int` |  |

### <a name="val-upsamplenearest2d"></a>`upsampleNearest2d`

```sml
val upsampleNearest2d : {outputSize : int * int} -> ('a, unit) NnLayer.module
```

`upsampleNearest2d opts` wraps `upsampleNearest2dFn opts` as a stateless module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-upsamplenearest2d.outputsize"></a>`outputSize` | `int * int` |  |

### <a name="val-upsamplebilinear2dfn"></a>`upsampleBilinear2dFn`

```sml
val upsampleBilinear2dFn :
  {outputSize : int * int, alignCorners : bool} -> 'a Autograd.var -> 'a Autograd.var
```

`upsampleBilinear2dFn {outputSize, alignCorners} x` resizes 2-D spatial maps bilinearly.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-upsamplebilinear2dfn.outputsize"></a>`outputSize` | `int * int` |  |
| <a name="fld-upsamplebilinear2dfn.aligncorners"></a>`alignCorners` | `bool` |  |

### <a name="val-upsamplebilinear2d"></a>`upsampleBilinear2d`

```sml
val upsampleBilinear2d :
  {outputSize : int * int, alignCorners : bool} -> ('a, unit) NnLayer.module
```

`upsampleBilinear2d opts` wraps `upsampleBilinear2dFn opts` as a stateless module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-upsamplebilinear2d.outputsize"></a>`outputSize` | `int * int` |  |
| <a name="fld-upsamplebilinear2d.aligncorners"></a>`alignCorners` | `bool` |  |

---

<sub>Generated by runedoc from lib/nn/nn\_conv\_sig.sml; do not edit.</sub>
