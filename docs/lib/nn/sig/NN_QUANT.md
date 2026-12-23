# signature NN_QUANT

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_QUANT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_quant\_sig.sml](../../../../lib/nn/nn_quant_sig.sml) |

## Synopsis

```sml
signature NN_QUANT
structure NnQuant :> NN_QUANT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnQuant`](../str/NnQuant.md) | Post-training quantization (`PTQ` with MinMax, Percentile, and Entropy/KL calibration) and Quantization-Aware Training (`QAT` Straight-Through Estimator). | [lib/nn/nn\_quant.sml](../../../../lib/nn/nn_quant.sml) |

Post-training quantization (`PTQ` with MinMax, Percentile, and Entropy/KL
calibration) and Quantization-Aware Training (`QAT` Straight-Through Estimator).

External equivalents: PyTorch torch.ao.quantization (`FakeQuantize`,
`HistogramObserver`), TensorRT INT8 entropy calibration, JAX AQT.

## Contents

[Calibration Observers](#calibration-observers) &middot;
[PTQ Quantize / Dequantize &amp; QAT FakeQuantize](#ptq-quantize--dequantize--qat-fakequantize)

## Interface

<pre>
signature NN_QUANT =
sig
  datatype <a href="#type-qdtype">qdtype</a> =
      <a href="#con-qint8">QInt8</a>
    | <a href="#con-quint8">QUInt8</a>
    | <a href="#con-qint4">QInt4</a>
  datatype <a href="#type-qscheme">qscheme</a> =
      <a href="#con-pertensor">PerTensor</a>
    | <a href="#con-perchannel">PerChannel</a> of int
    | <a href="#con-pergroup">PerGroup</a> of {<a href="#fld-pergroup.axis">axis</a> : int, <a href="#fld-pergroup.groupsize">groupSize</a> : int}
  type <a href="#type-qparams">qparams</a> = {
    <a href="#fld-qparams.qdtype">qdtype</a> : qdtype,
    <a href="#fld-qparams.symmetric">symmetric</a> : bool,
    <a href="#fld-qparams.scheme">scheme</a> : qscheme,
    <a href="#fld-qparams.scale">scale</a> : Tensor.f64,
    <a href="#fld-qparams.zeropoint">zeroPoint</a> : Tensor.i64
  }
  type <a href="#type-qtensor">qtensor</a> = {
    <a href="#fld-qtensor.data">data</a> : Tensor.i64,
    <a href="#fld-qtensor.params">params</a> : qparams,
    <a href="#fld-qtensor.shape">shape</a> : int list
  }
  val <a href="#val-calibrateminmax">calibrateMinMax</a> :
    {<a href="#fld-calibrateminmax.qdtype">qdtype</a> : qdtype, <a href="#fld-calibrateminmax.symmetric">symmetric</a> : bool, <a href="#fld-calibrateminmax.scheme">scheme</a> : qscheme}
    -&gt; 'a Tensor.t -&gt; qparams
  val <a href="#val-calibratepercentile">calibratePercentile</a> :
    {<a href="#fld-calibratepercentile.qdtype">qdtype</a> : qdtype, <a href="#fld-calibratepercentile.symmetric">symmetric</a> : bool, <a href="#fld-calibratepercentile.scheme">scheme</a> : qscheme, <a href="#fld-calibratepercentile.percentile">percentile</a> : real}
    -&gt; 'a Tensor.t -&gt; qparams
  val <a href="#val-calibrateentropy">calibrateEntropy</a> :
    {<a href="#fld-calibrateentropy.qdtype">qdtype</a> : qdtype, <a href="#fld-calibrateentropy.symmetric">symmetric</a> : bool, <a href="#fld-calibrateentropy.scheme">scheme</a> : qscheme, <a href="#fld-calibrateentropy.numbins">numBins</a> : int}
    -&gt; 'a Tensor.t -&gt; qparams
  val <a href="#val-quantize">quantize</a> : qparams -&gt; 'a Tensor.t -&gt; qtensor
  val <a href="#val-dequantize">dequantize</a> : 'a TensorDtype.dtype -&gt; qtensor -&gt; 'a Tensor.t
  val <a href="#val-fakequantize">fakeQuantize</a> : qparams -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-quantizelinearlayer">quantizeLinearLayer</a> :
    {<a href="#fld-quantizelinearlayer.qdtype">qdtype</a> : qdtype, <a href="#fld-quantizelinearlayer.symmetric">symmetric</a> : bool, <a href="#fld-quantizelinearlayer.perchannel">perChannel</a> : bool}
    -&gt; 'a ParamTree.t -&gt; {qweight : qtensor, bias : 'a Tensor.t option}
  val <a href="#val-linearquantizedforward">linearQuantizedForward</a> :
    {<a href="#fld-linearquantizedforward.qweight">qweight</a> : qtensor, <a href="#fld-linearquantizedforward.bias">bias</a> : 'a Tensor.t option} -&gt; 'a Tensor.t -&gt; 'a Tensor.t
end
</pre>

### <a name="type-qdtype"></a>`qdtype`

```sml
datatype qdtype =
    QInt8
  | QUInt8
  | QInt4
```

Quantized integer target precision.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-qint8"></a>`QInt8` |  | Signed 8-bit integer range `[-128, 127]`. |
| <a name="con-quint8"></a>`QUInt8` |  | Unsigned 8-bit integer range `[0, 255]`. |
| <a name="con-qint4"></a>`QInt4` |  | Signed 4-bit integer range `[-8, 7]`. |

### <a name="type-qscheme"></a>`qscheme`

```sml
datatype qscheme =
    PerTensor
  | PerChannel of int
  | PerGroup of {axis : int, groupSize : int}
```

Granularity of quantization scale and zero-point parameters.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pertensor"></a>`PerTensor` |  | Single scale and zero-point for the whole tensor. |
| <a name="con-perchannel"></a>`PerChannel` | `int` | Separate scale/zero-point along axis `ax`. |
| <a name="con-pergroup"></a>`PerGroup` | `{axis : int, groupSize : int}` | Group-wise scales along `axis`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pergroup.axis"></a>`axis` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pergroup.groupsize"></a>`groupSize` | `int` |  |

### <a name="type-qparams"></a>`qparams`

```sml
type qparams = {
  qdtype : qdtype,
  symmetric : bool,
  scheme : qscheme,
  scale : Tensor.f64,
  zeroPoint : Tensor.i64
}
```

Calibrated affine quantization parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qparams.qdtype"></a>`qdtype` | `qdtype` |  |
| <a name="fld-qparams.symmetric"></a>`symmetric` | `bool` |  |
| <a name="fld-qparams.scheme"></a>`scheme` | `qscheme` |  |
| <a name="fld-qparams.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-qparams.zeropoint"></a>`zeroPoint` | `Tensor.i64` |  |

### <a name="type-qtensor"></a>`qtensor`

```sml
type qtensor = {
  data : Tensor.i64,
  params : qparams,
  shape : int list
}
```

Quantized integer tensor carrying its calibration parameters and logical shape.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qtensor.data"></a>`data` | `Tensor.i64` |  |
| <a name="fld-qtensor.params"></a>`params` | `qparams` |  |
| <a name="fld-qtensor.shape"></a>`shape` | `int list` |  |

## Calibration Observers

### <a name="val-calibrateminmax"></a>`calibrateMinMax`

```sml
val calibrateMinMax :
  {qdtype : qdtype, symmetric : bool, scheme : qscheme}
  -> 'a Tensor.t -> qparams
```

`calibrateMinMax opts x` calibrates scale/zero-point from observed min/max values.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument`, `ShapeMismatch`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calibrateminmax.qdtype"></a>`qdtype` | `qdtype` |  |
| <a name="fld-calibrateminmax.symmetric"></a>`symmetric` | `bool` |  |
| <a name="fld-calibrateminmax.scheme"></a>`scheme` | `qscheme` |  |

### <a name="val-calibratepercentile"></a>`calibratePercentile`

```sml
val calibratePercentile :
  {qdtype : qdtype, symmetric : bool, scheme : qscheme, percentile : real}
  -> 'a Tensor.t -> qparams
```

`calibratePercentile opts x` calibrates scale/zero-point using `percentile` in `(0, 100]`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument`, `ShapeMismatch`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calibratepercentile.qdtype"></a>`qdtype` | `qdtype` |  |
| <a name="fld-calibratepercentile.symmetric"></a>`symmetric` | `bool` |  |
| <a name="fld-calibratepercentile.scheme"></a>`scheme` | `qscheme` |  |
| <a name="fld-calibratepercentile.percentile"></a>`percentile` | `real` |  |

### <a name="val-calibrateentropy"></a>`calibrateEntropy`

```sml
val calibrateEntropy :
  {qdtype : qdtype, symmetric : bool, scheme : qscheme, numBins : int}
  -> 'a Tensor.t -> qparams
```

`calibrateEntropy opts x` calibrates scale/zero-point via KL-divergence minimization.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument`, `ShapeMismatch`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calibrateentropy.qdtype"></a>`qdtype` | `qdtype` |  |
| <a name="fld-calibrateentropy.symmetric"></a>`symmetric` | `bool` |  |
| <a name="fld-calibrateentropy.scheme"></a>`scheme` | `qscheme` |  |
| <a name="fld-calibrateentropy.numbins"></a>`numBins` | `int` |  |

## PTQ Quantize / Dequantize &amp; QAT FakeQuantize

### <a name="val-quantize"></a>`quantize`

```sml
val quantize : qparams -> 'a Tensor.t -> qtensor
```

`quantize qp x` quantizes float tensor `x` under `qp`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

### <a name="val-dequantize"></a>`dequantize`

```sml
val dequantize : 'a TensorDtype.dtype -> qtensor -> 'a Tensor.t
```

`dequantize dt qt` reconstructs a float tensor of dtype `dt` from `qt`.

**Raises** [`NnError`](../str/NnError.md) with `DtypeMismatch` if `dt` is not a floating-point dtype.

### <a name="val-fakequantize"></a>`fakeQuantize`

```sml
val fakeQuantize : qparams -> 'a Autograd.var -> 'a Autograd.var
```

`fakeQuantize qp x` applies quantize-dequantize with Straight-Through Estimator VJP.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

### <a name="val-quantizelinearlayer"></a>`quantizeLinearLayer`

```sml
val quantizeLinearLayer :
  {qdtype : qdtype, symmetric : bool, perChannel : bool}
  -> 'a ParamTree.t -> {qweight : qtensor, bias : 'a Tensor.t option}
```

`quantizeLinearLayer opts pt` quantizes `"weight"` (and preserves `"bias"`) of a linear layer.

**Raises** [`NnError`](../str/NnError.md) with `MissingParameter` or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quantizelinearlayer.qdtype"></a>`qdtype` | `qdtype` |  |
| <a name="fld-quantizelinearlayer.symmetric"></a>`symmetric` | `bool` |  |
| <a name="fld-quantizelinearlayer.perchannel"></a>`perChannel` | `bool` |  |

### <a name="val-linearquantizedforward"></a>`linearQuantizedForward`

```sml
val linearQuantizedForward :
  {qweight : qtensor, bias : 'a Tensor.t option} -> 'a Tensor.t -> 'a Tensor.t
```

`linearQuantizedForward layer x` evaluates `x @ dequant(qweight)^T (+ bias)`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linearquantizedforward.qweight"></a>`qweight` | `qtensor` |  |
| <a name="fld-linearquantizedforward.bias"></a>`bias` | `'a Tensor.t option` |  |

---

<sub>Generated by runedoc from lib/nn/nn\_quant\_sig.sml; do not edit.</sub>
