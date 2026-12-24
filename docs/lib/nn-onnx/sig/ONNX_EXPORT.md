# signature ONNX_EXPORT

[ONNX Codec and Graph Optimizer](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ONNX_EXPORT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 56 of 56 entries documented |
| Tests | not listed |
| Source | [lib/nn/onnx/onnx\_export\_sig.sml](../../../../lib/nn/onnx/onnx_export_sig.sml) |

## Synopsis

```sml
signature ONNX_EXPORT
structure OnnxExport :> ONNX_EXPORT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OnnxExport`](../str/OnnxExport.md) | Explicit ONNX graph builder DSL, symbolic proxy tracer ([`trace`](#val-trace) \+ [`TraceOps`](#str-traceops)), and declarative `ParamTree` sequential exporter ([`exportSequential`](#val-exportsequential)). | [lib/nn/onnx/onnx\_export.sml](../../../../lib/nn/onnx/onnx_export.sml) |

Explicit ONNX graph builder DSL, symbolic proxy tracer ([`trace`](#val-trace) \+ [`TraceOps`](#str-traceops)),
and declarative [`ParamTree`](../../nn/str/ParamTree.md) sequential exporter ([`exportSequential`](#val-exportsequential)).

External equivalents: PyTorch torch.onnx.export, JAX `jax2onnx`.

## Contents

[Explicit Graph Builder DSL](#explicit-graph-builder-dsl) &middot;
[Symbolic Proxy Tracer](#symbolic-proxy-tracer) &middot;
[Declarative Sequential Exporter](#declarative-sequential-exporter)

## Interface

<pre>
signature ONNX_EXPORT =
sig
  structure <a href="#str-onnxbuilder">OnnxBuilder</a> :
  sig
    type <a href="#type-onnxbuilder.builder">builder</a>
    val <a href="#val-onnxbuilder.newbuilder">newBuilder</a> : {<a href="#fld-onnxbuilder.newbuilder.opset">opset</a> : int, <a href="#fld-onnxbuilder.newbuilder.modelname">modelName</a> : string} -&gt; builder
    val <a href="#val-onnxbuilder.addinput">addInput</a> : builder -&gt; {<a href="#fld-onnxbuilder.addinput.name">name</a> : string, <a href="#fld-onnxbuilder.addinput.datatype">dataType</a> : Onnx.data_type, <a href="#fld-onnxbuilder.addinput.shape">shape</a> : Onnx.tensor_shape} -&gt; builder
    val <a href="#val-onnxbuilder.addinitializer">addInitializer</a> : builder -&gt; string * DynTensor.t -&gt; builder
    val <a href="#val-onnxbuilder.addnode">addNode</a> : builder -&gt; {
      <a href="#fld-onnxbuilder.addnode.optype">opType</a> : string,
      <a href="#fld-onnxbuilder.addnode.domain">domain</a> : string,
      <a href="#fld-onnxbuilder.addnode.inputs">inputs</a> : string list,
      <a href="#fld-onnxbuilder.addnode.outputs">outputs</a> : string list,
      <a href="#fld-onnxbuilder.addnode.name">name</a> : string,
      <a href="#fld-onnxbuilder.addnode.attributes">attributes</a> : Onnx.attribute list
    } -&gt; builder
    val <a href="#val-onnxbuilder.addoutput">addOutput</a> : builder -&gt; {<a href="#fld-onnxbuilder.addoutput.name">name</a> : string, <a href="#fld-onnxbuilder.addoutput.datatype">dataType</a> : Onnx.data_type, <a href="#fld-onnxbuilder.addoutput.shape">shape</a> : Onnx.tensor_shape} -&gt; builder
    val <a href="#val-onnxbuilder.finish">finish</a> : builder -&gt; Onnx.model
  end
  type <a href="#type-trace_ctx">trace_ctx</a>
  type <a href="#type-trace_tensor">trace_tensor</a>
  val <a href="#val-tensorname">tensorName</a> : trace_tensor -&gt; string
  val <a href="#val-tensorshape">tensorShape</a> : trace_tensor -&gt; int list option
  val <a href="#val-tensordtype">tensorDtype</a> : trace_tensor -&gt; Onnx.data_type
  val <a href="#val-trace">trace</a> :
    {<a href="#fld-trace.opset">opset</a> : int, <a href="#fld-trace.modelname">modelName</a> : string}
    -&gt; (trace_ctx -&gt; trace_tensor list -&gt; trace_tensor list)
    -&gt; 'a ParamTree.t
    -&gt; (string * DynTensor.t) list
    -&gt; Onnx.model
  structure <a href="#str-traceops">TraceOps</a> :
  sig
    val <a href="#val-traceops.param">param</a> : trace_ctx -&gt; string -&gt; trace_tensor
    val <a href="#val-traceops.hasparam">hasParam</a> : trace_ctx -&gt; string -&gt; bool
    val <a href="#val-traceops.const">const</a> : trace_ctx -&gt; string -&gt; DynTensor.t -&gt; trace_tensor
    val <a href="#val-traceops.emit">emit</a> : trace_ctx -&gt; {
      <a href="#fld-traceops.emit.optype">opType</a> : string,
      <a href="#fld-traceops.emit.domain">domain</a> : string,
      <a href="#fld-traceops.emit.inputs">inputs</a> : trace_tensor list,
      <a href="#fld-traceops.emit.attributes">attributes</a> : Onnx.attribute list,
      <a href="#fld-traceops.emit.outshape">outShape</a> : int list option,
      <a href="#fld-traceops.emit.outdtype">outDtype</a> : Onnx.data_type
    } -&gt; trace_tensor
    val <a href="#val-traceops.emitmulti">emitMulti</a> : trace_ctx -&gt; {
      <a href="#fld-traceops.emitmulti.optype">opType</a> : string,
      <a href="#fld-traceops.emitmulti.domain">domain</a> : string,
      <a href="#fld-traceops.emitmulti.inputs">inputs</a> : trace_tensor list,
      <a href="#fld-traceops.emitmulti.attributes">attributes</a> : Onnx.attribute list,
      <a href="#fld-traceops.emitmulti.outspecs">outSpecs</a> : (int list option * Onnx.data_type) list
    } -&gt; trace_tensor list
    val <a href="#val-traceops.linear">linear</a> : trace_ctx -&gt; {<a href="#fld-traceops.linear.weight">weight</a> : trace_tensor, <a href="#fld-traceops.linear.bias">bias</a> : trace_tensor option} -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.conv1d">conv1d</a> :
      trace_ctx
      -&gt; {<a href="#fld-traceops.conv1d.stride">stride</a> : int, <a href="#fld-traceops.conv1d.padding">padding</a> : int, <a href="#fld-traceops.conv1d.dilation">dilation</a> : int, <a href="#fld-traceops.conv1d.groups">groups</a> : int}
      -&gt; {weight : trace_tensor, bias : trace_tensor option}
      -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.conv2d">conv2d</a> :
      trace_ctx
      -&gt; {<a href="#fld-traceops.conv2d.stride">stride</a> : int * int, <a href="#fld-traceops.conv2d.padding">padding</a> : int * int, <a href="#fld-traceops.conv2d.dilation">dilation</a> : int * int, <a href="#fld-traceops.conv2d.groups">groups</a> : int}
      -&gt; {weight : trace_tensor, bias : trace_tensor option}
      -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.batchnorm2d">batchNorm2d</a> :
      trace_ctx
      -&gt; {<a href="#fld-traceops.batchnorm2d.eps">eps</a> : real}
      -&gt; {scale : trace_tensor, bias : trace_tensor, mean : trace_tensor, var : trace_tensor}
      -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.layernorm">layerNorm</a> :
      trace_ctx
      -&gt; {<a href="#fld-traceops.layernorm.normalizedshape">normalizedShape</a> : int list, <a href="#fld-traceops.layernorm.eps">eps</a> : real}
      -&gt; {weight : trace_tensor option, bias : trace_tensor option}
      -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.rmsnorm">rmsNorm</a> :
      trace_ctx
      -&gt; {<a href="#fld-traceops.rmsnorm.normalizedshape">normalizedShape</a> : int list, <a href="#fld-traceops.rmsnorm.eps">eps</a> : real, <a href="#fld-traceops.rmsnorm.offset">offset</a> : real}
      -&gt; {weight : trace_tensor option}
      -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.maxpool2d">maxPool2d</a> :
      trace_ctx
      -&gt; {<a href="#fld-traceops.maxpool2d.kernel">kernel</a> : int * int, <a href="#fld-traceops.maxpool2d.stride">stride</a> : int * int, <a href="#fld-traceops.maxpool2d.padding">padding</a> : int * int, <a href="#fld-traceops.maxpool2d.dilation">dilation</a> : int * int, <a href="#fld-traceops.maxpool2d.ceilmode">ceilMode</a> : bool}
      -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.avgpool2d">avgPool2d</a> :
      trace_ctx
      -&gt; {<a href="#fld-traceops.avgpool2d.kernel">kernel</a> : int * int, <a href="#fld-traceops.avgpool2d.stride">stride</a> : int * int, <a href="#fld-traceops.avgpool2d.padding">padding</a> : int * int, <a href="#fld-traceops.avgpool2d.ceilmode">ceilMode</a> : bool, <a href="#fld-traceops.avgpool2d.countincludepad">countIncludePad</a> : bool}
      -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.globalavgpool">globalAvgPool</a> : trace_ctx -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.adaptiveavgpool2d">adaptiveAvgPool2d</a> : trace_ctx -&gt; {<a href="#fld-traceops.adaptiveavgpool2d.outputsize">outputSize</a> : int * int} -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.flatten">flatten</a> : trace_ctx -&gt; {<a href="#fld-traceops.flatten.startaxis">startAxis</a> : int, <a href="#fld-traceops.flatten.endaxis">endAxis</a> : int} -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.reshape">reshape</a> : trace_ctx -&gt; int list -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.transpose">transpose</a> : trace_ctx -&gt; int list -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.concat">concat</a> : trace_ctx -&gt; {<a href="#fld-traceops.concat.axis">axis</a> : int} -&gt; trace_tensor list -&gt; trace_tensor
    val <a href="#val-traceops.split">split</a> : trace_ctx -&gt; {<a href="#fld-traceops.split.axis">axis</a> : int, <a href="#fld-traceops.split.sizes">sizes</a> : int list} -&gt; trace_tensor -&gt; trace_tensor list
    val <a href="#val-traceops.gather">gather</a> : trace_ctx -&gt; {<a href="#fld-traceops.gather.axis">axis</a> : int} -&gt; trace_tensor * trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.matmul">matmul</a> : trace_ctx -&gt; trace_tensor * trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.gemm">gemm</a> :
      trace_ctx
      -&gt; {<a href="#fld-traceops.gemm.alpha">alpha</a> : real, <a href="#fld-traceops.gemm.beta">beta</a> : real, <a href="#fld-traceops.gemm.transa">transA</a> : bool, <a href="#fld-traceops.gemm.transb">transB</a> : bool}
      -&gt; trace_tensor * trace_tensor * trace_tensor option
      -&gt; trace_tensor
    val <a href="#val-traceops.sdpa">sdpa</a> :
      trace_ctx
      -&gt; {<a href="#fld-traceops.sdpa.scale">scale</a> : real option, <a href="#fld-traceops.sdpa.causal">causal</a> : bool}
      -&gt; {q : trace_tensor, k : trace_tensor, v : trace_tensor, mask : trace_tensor option}
      -&gt; trace_tensor
    val <a href="#val-traceops.rope">rope</a> :
      trace_ctx
      -&gt; {<a href="#fld-traceops.rope.headdim">headDim</a> : int, <a href="#fld-traceops.rope.base">base</a> : real, <a href="#fld-traceops.rope.posoffset">posOffset</a> : int, <a href="#fld-traceops.rope.splithalf">splitHalf</a> : bool}
      -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.lstm">lstm</a> :
      trace_ctx
      -&gt; {<a href="#fld-traceops.lstm.hiddensize">hiddenSize</a> : int, <a href="#fld-traceops.lstm.bidirectional">bidirectional</a> : bool, <a href="#fld-traceops.lstm.batchfirst">batchFirst</a> : bool}
      -&gt; {wIh : DynTensor.t, wHh : DynTensor.t, bIh : DynTensor.t option, bHh : DynTensor.t option,
          wIhRev : DynTensor.t option, wHhRev : DynTensor.t option,
          bIhRev : DynTensor.t option, bHhRev : DynTensor.t option}
      -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.relu">relu</a> : trace_ctx -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.leakyrelu">leakyRelu</a> : trace_ctx -&gt; {<a href="#fld-traceops.leakyrelu.negativeslope">negativeSlope</a> : real} -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.gelu">gelu</a> : trace_ctx -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.silu">silu</a> : trace_ctx -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.sigmoid">sigmoid</a> : trace_ctx -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.tanh">tanh</a> : trace_ctx -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.softmax">softmax</a> : trace_ctx -&gt; {<a href="#fld-traceops.softmax.axis">axis</a> : int} -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.logsoftmax">logSoftmax</a> : trace_ctx -&gt; {<a href="#fld-traceops.logsoftmax.axis">axis</a> : int} -&gt; trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.add">add</a> : trace_ctx -&gt; trace_tensor * trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.sub">sub</a> : trace_ctx -&gt; trace_tensor * trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.mul">mul</a> : trace_ctx -&gt; trace_tensor * trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.divop">divOp</a> : trace_ctx -&gt; trace_tensor * trace_tensor -&gt; trace_tensor
    val <a href="#val-traceops.dropout">dropout</a> : trace_ctx -&gt; real -&gt; trace_tensor -&gt; trace_tensor
  end
  datatype <a href="#type-layer_spec">layer_spec</a> =
      <a href="#con-speclinear">SpecLinear</a> of {<a href="#fld-speclinear.infeatures">inFeatures</a> : int, <a href="#fld-speclinear.outfeatures">outFeatures</a> : int, <a href="#fld-speclinear.bias">bias</a> : bool}
    | <a href="#con-specconv1d">SpecConv1d</a> of {<a href="#fld-specconv1d.inchannels">inChannels</a> : int, <a href="#fld-specconv1d.outchannels">outChannels</a> : int, <a href="#fld-specconv1d.kernelsize">kernelSize</a> : int,
                     <a href="#fld-specconv1d.stride">stride</a> : int, <a href="#fld-specconv1d.padding">padding</a> : int, <a href="#fld-specconv1d.dilation">dilation</a> : int, <a href="#fld-specconv1d.groups">groups</a> : int, <a href="#fld-specconv1d.bias">bias</a> : bool}
    | <a href="#con-specconv2d">SpecConv2d</a> of {<a href="#fld-specconv2d.inchannels">inChannels</a> : int, <a href="#fld-specconv2d.outchannels">outChannels</a> : int, <a href="#fld-specconv2d.kernelsize">kernelSize</a> : int * int,
                     <a href="#fld-specconv2d.stride">stride</a> : int * int, <a href="#fld-specconv2d.padding">padding</a> : int * int, <a href="#fld-specconv2d.dilation">dilation</a> : int * int,
                     <a href="#fld-specconv2d.groups">groups</a> : int, <a href="#fld-specconv2d.bias">bias</a> : bool}
    | <a href="#con-specbatchnorm2d">SpecBatchNorm2d</a> of {<a href="#fld-specbatchnorm2d.numfeatures">numFeatures</a> : int, <a href="#fld-specbatchnorm2d.eps">eps</a> : real, <a href="#fld-specbatchnorm2d.affine">affine</a> : bool,
                          <a href="#fld-specbatchnorm2d.runningmean">runningMean</a> : DynTensor.t, <a href="#fld-specbatchnorm2d.runningvar">runningVar</a> : DynTensor.t}
    | <a href="#con-speclayernorm">SpecLayerNorm</a> of {<a href="#fld-speclayernorm.normalizedshape">normalizedShape</a> : int list, <a href="#fld-speclayernorm.eps">eps</a> : real, <a href="#fld-speclayernorm.elementwiseaffine">elementwiseAffine</a> : bool}
    | <a href="#con-specrmsnorm">SpecRMSNorm</a> of {<a href="#fld-specrmsnorm.normalizedshape">normalizedShape</a> : int list, <a href="#fld-specrmsnorm.eps">eps</a> : real, <a href="#fld-specrmsnorm.elementwiseaffine">elementwiseAffine</a> : bool, <a href="#fld-specrmsnorm.offset">offset</a> : real}
    | <a href="#con-specmaxpool2d">SpecMaxPool2d</a> of {<a href="#fld-specmaxpool2d.kernel">kernel</a> : int * int, <a href="#fld-specmaxpool2d.stride">stride</a> : int * int, <a href="#fld-specmaxpool2d.padding">padding</a> : int * int,
                        <a href="#fld-specmaxpool2d.dilation">dilation</a> : int * int, <a href="#fld-specmaxpool2d.ceilmode">ceilMode</a> : bool}
    | <a href="#con-specavgpool2d">SpecAvgPool2d</a> of {<a href="#fld-specavgpool2d.kernel">kernel</a> : int * int, <a href="#fld-specavgpool2d.stride">stride</a> : int * int, <a href="#fld-specavgpool2d.padding">padding</a> : int * int,
                        <a href="#fld-specavgpool2d.ceilmode">ceilMode</a> : bool, <a href="#fld-specavgpool2d.countincludepad">countIncludePad</a> : bool}
    | <a href="#con-specadaptiveavgpool2d">SpecAdaptiveAvgPool2d</a> of {<a href="#fld-specadaptiveavgpool2d.outputsize">outputSize</a> : int * int}
    | <a href="#con-specflatten">SpecFlatten</a> of {<a href="#fld-specflatten.startaxis">startAxis</a> : int, <a href="#fld-specflatten.endaxis">endAxis</a> : int}
    | <a href="#con-specdropout">SpecDropout</a> of real
    | <a href="#con-specrelu">SpecRelu</a>
    | <a href="#con-specleakyrelu">SpecLeakyRelu</a> of real
    | <a href="#con-specgelu">SpecGelu</a>
    | <a href="#con-specsilu">SpecSilu</a>
    | <a href="#con-specsigmoid">SpecSigmoid</a>
    | <a href="#con-spectanh">SpecTanh</a>
    | <a href="#con-specsoftmax">SpecSoftmax</a> of int
    | <a href="#con-speclogsoftmax">SpecLogSoftmax</a> of int
    | <a href="#con-specresidual">SpecResidual</a> of layer_spec list
  val <a href="#val-exportsequential">exportSequential</a> :
    {<a href="#fld-exportsequential.opset">opset</a> : int, <a href="#fld-exportsequential.modelname">modelName</a> : string, <a href="#fld-exportsequential.inputname">inputName</a> : string,
     <a href="#fld-exportsequential.inputshape">inputShape</a> : int list, <a href="#fld-exportsequential.dtype">dtype</a> : Onnx.data_type}
    -&gt; layer_spec list
    -&gt; 'a ParamTree.t
    -&gt; Onnx.model
end
</pre>

## Explicit Graph Builder DSL

### <a name="str-onnxbuilder"></a>`OnnxBuilder`

Explicit immutable builder for constructing [`Onnx.model`](../sig/ONNX.md#type-model) graphs step by step.

#### <a name="type-onnxbuilder.builder"></a>`builder`

```sml
type builder
```

Immutable graph builder state.

#### <a name="val-onnxbuilder.newbuilder"></a>`newBuilder`

```sml
val newBuilder : {opset : int, modelName : string} -> builder
```

`newBuilder {opset, modelName}` creates an empty ONNX graph builder targeting `opset`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument` if `opset` is outside `[11, 21]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-onnxbuilder.newbuilder.opset"></a>`opset` | `int` |  |
| <a name="fld-onnxbuilder.newbuilder.modelname"></a>`modelName` | `string` |  |

#### <a name="val-onnxbuilder.addinput"></a>`addInput`

```sml
val addInput : builder -> {name : string, dataType : Onnx.data_type, shape : Onnx.tensor_shape} -> builder
```

`addInput b spec` appends a graph input value descriptor to `b`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-onnxbuilder.addinput.name"></a>`name` | `string` |  |
| <a name="fld-onnxbuilder.addinput.datatype"></a>`dataType` | `Onnx.data_type` |  |
| <a name="fld-onnxbuilder.addinput.shape"></a>`shape` | `Onnx.tensor_shape` |  |

#### <a name="val-onnxbuilder.addinitializer"></a>`addInitializer`

```sml
val addInitializer : builder -> string * DynTensor.t -> builder
```

`addInitializer b (name, tensor)` registers a named constant tensor initializer on `b`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `UnsupportedOp` if `tensor` has an unsupported boxed dtype.

#### <a name="val-onnxbuilder.addnode"></a>`addNode`

```sml
val addNode : builder -> {
  opType : string,
  domain : string,
  inputs : string list,
  outputs : string list,
  name : string,
  attributes : Onnx.attribute list
} -> builder
```

`addNode b spec` appends an operator node invocation to `b`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-onnxbuilder.addnode.optype"></a>`opType` | `string` |  |
| <a name="fld-onnxbuilder.addnode.domain"></a>`domain` | `string` |  |
| <a name="fld-onnxbuilder.addnode.inputs"></a>`inputs` | `string list` |  |
| <a name="fld-onnxbuilder.addnode.outputs"></a>`outputs` | `string list` |  |
| <a name="fld-onnxbuilder.addnode.name"></a>`name` | `string` |  |
| <a name="fld-onnxbuilder.addnode.attributes"></a>`attributes` | `Onnx.attribute list` |  |

#### <a name="val-onnxbuilder.addoutput"></a>`addOutput`

```sml
val addOutput : builder -> {name : string, dataType : Onnx.data_type, shape : Onnx.tensor_shape} -> builder
```

`addOutput b spec` appends a graph output value descriptor to `b`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-onnxbuilder.addoutput.name"></a>`name` | `string` |  |
| <a name="fld-onnxbuilder.addoutput.datatype"></a>`dataType` | `Onnx.data_type` |  |
| <a name="fld-onnxbuilder.addoutput.shape"></a>`shape` | `Onnx.tensor_shape` |  |

#### <a name="val-onnxbuilder.finish"></a>`finish`

```sml
val finish : builder -> Onnx.model
```

`finish b` finalizes, validates, and returns the constructed [`Onnx.model`](../sig/ONNX.md#type-model).

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError` or `LimitExceeded` if validation fails.

## Symbolic Proxy Tracer

### <a name="type-trace_ctx"></a>`trace_ctx`

```sml
type trace_ctx
```

Mutable symbolic tracing context recording operations and initializers.

### <a name="type-trace_tensor"></a>`trace_tensor`

```sml
type trace_tensor
```

Symbolic tensor handle carrying SSA value name, inferred shape, and dtype.

### <a name="val-tensorname"></a>`tensorName`

```sml
val tensorName : trace_tensor -> string
```

`tensorName t` returns the SSA value name of `t`.

### <a name="val-tensorshape"></a>`tensorShape`

```sml
val tensorShape : trace_tensor -> int list option
```

`tensorShape t` returns `SOME dims` when `t`'s static shape is known, else `NONE`.

### <a name="val-tensordtype"></a>`tensorDtype`

```sml
val tensorDtype : trace_tensor -> Onnx.data_type
```

`tensorDtype t` returns the ONNX `data_type` of `t`.

### <a name="val-trace"></a>`trace`

```sml
val trace :
  {opset : int, modelName : string}
  -> (trace_ctx -> trace_tensor list -> trace_tensor list)
  -> 'a ParamTree.t
  -> (string * DynTensor.t) list
  -> Onnx.model
```

`trace cfg f params inputs` traces `f` symbolically over `inputs` and `params` into [`Onnx.model`](../sig/ONNX.md#type-model).

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument`, `MissingParameter`, or `FormatError`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trace.opset"></a>`opset` | `int` |  |
| <a name="fld-trace.modelname"></a>`modelName` | `string` |  |

### <a name="str-traceops"></a>`TraceOps`

Symbolic operator helpers recording standard ONNX nodes onto [`trace_ctx`](#type-trace_ctx).

#### <a name="val-traceops.param"></a>`param`

```sml
val param : trace_ctx -> string -> trace_tensor
```

`param ctx key` looks up `key` in the traced [`ParamTree`](../../nn/str/ParamTree.md) and registers it as an initializer.

**Raises** [`NnError`](../../nn/str/NnError.md) with `MissingParameter` if `key` is absent.

#### <a name="val-traceops.hasparam"></a>`hasParam`

```sml
val hasParam : trace_ctx -> string -> bool
```

`hasParam ctx key` returns `true` iff `key` exists in the traced [`ParamTree`](../../nn/str/ParamTree.md).

#### <a name="val-traceops.const"></a>`const`

```sml
val const : trace_ctx -> string -> DynTensor.t -> trace_tensor
```

`const ctx hint dyn` embeds constant tensor `dyn` as a graph initializer.

#### <a name="val-traceops.emit"></a>`emit`

```sml
val emit : trace_ctx -> {
  opType : string,
  domain : string,
  inputs : trace_tensor list,
  attributes : Onnx.attribute list,
  outShape : int list option,
  outDtype : Onnx.data_type
} -> trace_tensor
```

`emit ctx spec` emits a single-output ONNX node and returns its output [`trace_tensor`](#type-trace_tensor).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.emit.optype"></a>`opType` | `string` |  |
| <a name="fld-traceops.emit.domain"></a>`domain` | `string` |  |
| <a name="fld-traceops.emit.inputs"></a>`inputs` | `trace_tensor list` |  |
| <a name="fld-traceops.emit.attributes"></a>`attributes` | `Onnx.attribute list` |  |
| <a name="fld-traceops.emit.outshape"></a>`outShape` | `int list option` |  |
| <a name="fld-traceops.emit.outdtype"></a>`outDtype` | `Onnx.data_type` |  |

#### <a name="val-traceops.emitmulti"></a>`emitMulti`

```sml
val emitMulti : trace_ctx -> {
  opType : string,
  domain : string,
  inputs : trace_tensor list,
  attributes : Onnx.attribute list,
  outSpecs : (int list option * Onnx.data_type) list
} -> trace_tensor list
```

`emitMulti ctx spec` emits a multi-output ONNX node and returns its outputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.emitmulti.optype"></a>`opType` | `string` |  |
| <a name="fld-traceops.emitmulti.domain"></a>`domain` | `string` |  |
| <a name="fld-traceops.emitmulti.inputs"></a>`inputs` | `trace_tensor list` |  |
| <a name="fld-traceops.emitmulti.attributes"></a>`attributes` | `Onnx.attribute list` |  |
| <a name="fld-traceops.emitmulti.outspecs"></a>`outSpecs` | `(int list option * Onnx.data_type) list` |  |

#### <a name="val-traceops.linear"></a>`linear`

```sml
val linear : trace_ctx -> {weight : trace_tensor, bias : trace_tensor option} -> trace_tensor -> trace_tensor
```

`linear ctx {weight, bias} x` emits `Gemm` (`transB=1`) for 2-D `x` or `MatMul+Add` for N-D `x`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.linear.weight"></a>`weight` | `trace_tensor` |  |
| <a name="fld-traceops.linear.bias"></a>`bias` | `trace_tensor option` |  |

#### <a name="val-traceops.conv1d"></a>`conv1d`

```sml
val conv1d :
  trace_ctx
  -> {stride : int, padding : int, dilation : int, groups : int}
  -> {weight : trace_tensor, bias : trace_tensor option}
  -> trace_tensor -> trace_tensor
```

`conv1d ctx opts {weight, bias} x` emits a 1-D `Conv` node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.conv1d.stride"></a>`stride` | `int` |  |
| <a name="fld-traceops.conv1d.padding"></a>`padding` | `int` |  |
| <a name="fld-traceops.conv1d.dilation"></a>`dilation` | `int` |  |
| <a name="fld-traceops.conv1d.groups"></a>`groups` | `int` |  |

#### <a name="val-traceops.conv2d"></a>`conv2d`

```sml
val conv2d :
  trace_ctx
  -> {stride : int * int, padding : int * int, dilation : int * int, groups : int}
  -> {weight : trace_tensor, bias : trace_tensor option}
  -> trace_tensor -> trace_tensor
```

`conv2d ctx opts {weight, bias} x` emits a 2-D `Conv` node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.conv2d.stride"></a>`stride` | `int * int` |  |
| <a name="fld-traceops.conv2d.padding"></a>`padding` | `int * int` |  |
| <a name="fld-traceops.conv2d.dilation"></a>`dilation` | `int * int` |  |
| <a name="fld-traceops.conv2d.groups"></a>`groups` | `int` |  |

#### <a name="val-traceops.batchnorm2d"></a>`batchNorm2d`

```sml
val batchNorm2d :
  trace_ctx
  -> {eps : real}
  -> {scale : trace_tensor, bias : trace_tensor, mean : trace_tensor, var : trace_tensor}
  -> trace_tensor -> trace_tensor
```

`batchNorm2d ctx {eps} {scale, bias, mean, var} x` emits a `BatchNormalization` node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.batchnorm2d.eps"></a>`eps` | `real` |  |

#### <a name="val-traceops.layernorm"></a>`layerNorm`

```sml
val layerNorm :
  trace_ctx
  -> {normalizedShape : int list, eps : real}
  -> {weight : trace_tensor option, bias : trace_tensor option}
  -> trace_tensor -> trace_tensor
```

`layerNorm ctx {normalizedShape, eps} {weight, bias} x` emits `LayerNormalization` (or decomposed ops for opset \< 17).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.layernorm.normalizedshape"></a>`normalizedShape` | `int list` |  |
| <a name="fld-traceops.layernorm.eps"></a>`eps` | `real` |  |

#### <a name="val-traceops.rmsnorm"></a>`rmsNorm`

```sml
val rmsNorm :
  trace_ctx
  -> {normalizedShape : int list, eps : real, offset : real}
  -> {weight : trace_tensor option}
  -> trace_tensor -> trace_tensor
```

`rmsNorm ctx {normalizedShape, eps, offset} {weight} x` emits RMS normalization over trailing axes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.rmsnorm.normalizedshape"></a>`normalizedShape` | `int list` |  |
| <a name="fld-traceops.rmsnorm.eps"></a>`eps` | `real` |  |
| <a name="fld-traceops.rmsnorm.offset"></a>`offset` | `real` |  |

#### <a name="val-traceops.maxpool2d"></a>`maxPool2d`

```sml
val maxPool2d :
  trace_ctx
  -> {kernel : int * int, stride : int * int, padding : int * int, dilation : int * int, ceilMode : bool}
  -> trace_tensor -> trace_tensor
```

`maxPool2d ctx opts x` emits a 2-D `MaxPool` node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.maxpool2d.kernel"></a>`kernel` | `int * int` |  |
| <a name="fld-traceops.maxpool2d.stride"></a>`stride` | `int * int` |  |
| <a name="fld-traceops.maxpool2d.padding"></a>`padding` | `int * int` |  |
| <a name="fld-traceops.maxpool2d.dilation"></a>`dilation` | `int * int` |  |
| <a name="fld-traceops.maxpool2d.ceilmode"></a>`ceilMode` | `bool` |  |

#### <a name="val-traceops.avgpool2d"></a>`avgPool2d`

```sml
val avgPool2d :
  trace_ctx
  -> {kernel : int * int, stride : int * int, padding : int * int, ceilMode : bool, countIncludePad : bool}
  -> trace_tensor -> trace_tensor
```

`avgPool2d ctx opts x` emits a 2-D `AveragePool` node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.avgpool2d.kernel"></a>`kernel` | `int * int` |  |
| <a name="fld-traceops.avgpool2d.stride"></a>`stride` | `int * int` |  |
| <a name="fld-traceops.avgpool2d.padding"></a>`padding` | `int * int` |  |
| <a name="fld-traceops.avgpool2d.ceilmode"></a>`ceilMode` | `bool` |  |
| <a name="fld-traceops.avgpool2d.countincludepad"></a>`countIncludePad` | `bool` |  |

#### <a name="val-traceops.globalavgpool"></a>`globalAvgPool`

```sml
val globalAvgPool : trace_ctx -> trace_tensor -> trace_tensor
```

`globalAvgPool ctx x` emits a `GlobalAveragePool` node.

#### <a name="val-traceops.adaptiveavgpool2d"></a>`adaptiveAvgPool2d`

```sml
val adaptiveAvgPool2d : trace_ctx -> {outputSize : int * int} -> trace_tensor -> trace_tensor
```

`adaptiveAvgPool2d ctx {outputSize} x` lowers adaptive 2-D pooling to `GlobalAveragePool` or `AveragePool`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.adaptiveavgpool2d.outputsize"></a>`outputSize` | `int * int` |  |

#### <a name="val-traceops.flatten"></a>`flatten`

```sml
val flatten : trace_ctx -> {startAxis : int, endAxis : int} -> trace_tensor -> trace_tensor
```

`flatten ctx {startAxis, endAxis} x` flattens axes `startAxis .. endAxis` via `Flatten` or `Reshape`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.flatten.startaxis"></a>`startAxis` | `int` |  |
| <a name="fld-traceops.flatten.endaxis"></a>`endAxis` | `int` |  |

#### <a name="val-traceops.reshape"></a>`reshape`

```sml
val reshape : trace_ctx -> int list -> trace_tensor -> trace_tensor
```

`reshape ctx shape x` emits a `Reshape` node with constant target shape.

#### <a name="val-traceops.transpose"></a>`transpose`

```sml
val transpose : trace_ctx -> int list -> trace_tensor -> trace_tensor
```

`transpose ctx perm x` emits a `Transpose` node with axis permutation `perm`.

#### <a name="val-traceops.concat"></a>`concat`

```sml
val concat : trace_ctx -> {axis : int} -> trace_tensor list -> trace_tensor
```

`concat ctx {axis} xs` emits a `Concat` node along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.concat.axis"></a>`axis` | `int` |  |

#### <a name="val-traceops.split"></a>`split`

```sml
val split : trace_ctx -> {axis : int, sizes : int list} -> trace_tensor -> trace_tensor list
```

`split ctx {axis, sizes} x` emits a `Split` node along `axis` with chunk sizes `sizes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.split.axis"></a>`axis` | `int` |  |
| <a name="fld-traceops.split.sizes"></a>`sizes` | `int list` |  |

#### <a name="val-traceops.gather"></a>`gather`

```sml
val gather : trace_ctx -> {axis : int} -> trace_tensor * trace_tensor -> trace_tensor
```

`gather ctx {axis} (x, indices)` emits a `Gather` node along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.gather.axis"></a>`axis` | `int` |  |

#### <a name="val-traceops.matmul"></a>`matmul`

```sml
val matmul : trace_ctx -> trace_tensor * trace_tensor -> trace_tensor
```

`matmul ctx (a, b)` emits a `MatMul` node.

#### <a name="val-traceops.gemm"></a>`gemm`

```sml
val gemm :
  trace_ctx
  -> {alpha : real, beta : real, transA : bool, transB : bool}
  -> trace_tensor * trace_tensor * trace_tensor option
  -> trace_tensor
```

`gemm ctx opts (a, b, cOpt)` emits a `Gemm` node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.gemm.alpha"></a>`alpha` | `real` |  |
| <a name="fld-traceops.gemm.beta"></a>`beta` | `real` |  |
| <a name="fld-traceops.gemm.transa"></a>`transA` | `bool` |  |
| <a name="fld-traceops.gemm.transb"></a>`transB` | `bool` |  |

#### <a name="val-traceops.sdpa"></a>`sdpa`

```sml
val sdpa :
  trace_ctx
  -> {scale : real option, causal : bool}
  -> {q : trace_tensor, k : trace_tensor, v : trace_tensor, mask : trace_tensor option}
  -> trace_tensor
```

`sdpa ctx {scale, causal} {q, k, v, mask}` emits scaled dot-product attention (supporting GQA/causal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.sdpa.scale"></a>`scale` | `real option` |  |
| <a name="fld-traceops.sdpa.causal"></a>`causal` | `bool` |  |

#### <a name="val-traceops.rope"></a>`rope`

```sml
val rope :
  trace_ctx
  -> {headDim : int, base : real, posOffset : int, splitHalf : bool}
  -> trace_tensor -> trace_tensor
```

`rope ctx {headDim, base, posOffset, splitHalf} x` emits rotary position embedding rotation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.rope.headdim"></a>`headDim` | `int` |  |
| <a name="fld-traceops.rope.base"></a>`base` | `real` |  |
| <a name="fld-traceops.rope.posoffset"></a>`posOffset` | `int` |  |
| <a name="fld-traceops.rope.splithalf"></a>`splitHalf` | `bool` |  |

#### <a name="val-traceops.lstm"></a>`lstm`

```sml
val lstm :
  trace_ctx
  -> {hiddenSize : int, bidirectional : bool, batchFirst : bool}
  -> {wIh : DynTensor.t, wHh : DynTensor.t, bIh : DynTensor.t option, bHh : DynTensor.t option,
      wIhRev : DynTensor.t option, wHhRev : DynTensor.t option,
      bIhRev : DynTensor.t option, bHhRev : DynTensor.t option}
  -> trace_tensor -> trace_tensor
```

`lstm ctx cfg params x` repacks `(i,f,g,o)` weights into ONNX `(i,o,f,c)` `LSTM` and emits sequence output.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.lstm.hiddensize"></a>`hiddenSize` | `int` |  |
| <a name="fld-traceops.lstm.bidirectional"></a>`bidirectional` | `bool` |  |
| <a name="fld-traceops.lstm.batchfirst"></a>`batchFirst` | `bool` |  |

#### <a name="val-traceops.relu"></a>`relu`

```sml
val relu : trace_ctx -> trace_tensor -> trace_tensor
```

`relu ctx x` emits a `Relu` node.

#### <a name="val-traceops.leakyrelu"></a>`leakyRelu`

```sml
val leakyRelu : trace_ctx -> {negativeSlope : real} -> trace_tensor -> trace_tensor
```

`leakyRelu ctx {negativeSlope} x` emits a `LeakyRelu` node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.leakyrelu.negativeslope"></a>`negativeSlope` | `real` |  |

#### <a name="val-traceops.gelu"></a>`gelu`

```sml
val gelu : trace_ctx -> trace_tensor -> trace_tensor
```

`gelu ctx x` emits exact `Gelu` (or `Erf` decomposition for opset \< 20).

#### <a name="val-traceops.silu"></a>`silu`

```sml
val silu : trace_ctx -> trace_tensor -> trace_tensor
```

`silu ctx x` emits `x * sigmoid(x)`.

#### <a name="val-traceops.sigmoid"></a>`sigmoid`

```sml
val sigmoid : trace_ctx -> trace_tensor -> trace_tensor
```

`sigmoid ctx x` emits a `Sigmoid` node.

#### <a name="val-traceops.tanh"></a>`tanh`

```sml
val tanh : trace_ctx -> trace_tensor -> trace_tensor
```

`tanh ctx x` emits a `Tanh` node.

#### <a name="val-traceops.softmax"></a>`softmax`

```sml
val softmax : trace_ctx -> {axis : int} -> trace_tensor -> trace_tensor
```

`softmax ctx {axis} x` emits a `Softmax` node along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.softmax.axis"></a>`axis` | `int` |  |

#### <a name="val-traceops.logsoftmax"></a>`logSoftmax`

```sml
val logSoftmax : trace_ctx -> {axis : int} -> trace_tensor -> trace_tensor
```

`logSoftmax ctx {axis} x` emits a `LogSoftmax` node along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceops.logsoftmax.axis"></a>`axis` | `int` |  |

#### <a name="val-traceops.add"></a>`add`

```sml
val add : trace_ctx -> trace_tensor * trace_tensor -> trace_tensor
```

`add ctx (a, b)` emits an `Add` node.

#### <a name="val-traceops.sub"></a>`sub`

```sml
val sub : trace_ctx -> trace_tensor * trace_tensor -> trace_tensor
```

`sub ctx (a, b)` emits a `Sub` node.

#### <a name="val-traceops.mul"></a>`mul`

```sml
val mul : trace_ctx -> trace_tensor * trace_tensor -> trace_tensor
```

`mul ctx (a, b)` emits a `Mul` node.

#### <a name="val-traceops.divop"></a>`divOp`

```sml
val divOp : trace_ctx -> trace_tensor * trace_tensor -> trace_tensor
```

`divOp ctx (a, b)` emits a [`Div`](../../basis/sig/GENERAL.md#exn-div) node.

#### <a name="val-traceops.dropout"></a>`dropout`

```sml
val dropout : trace_ctx -> real -> trace_tensor -> trace_tensor
```

`dropout ctx p x` acts as evaluation-mode identity on `x`.

## Declarative Sequential Exporter

### <a name="type-layer_spec"></a>`layer_spec`

```sml
datatype layer_spec =
    SpecLinear of {inFeatures : int, outFeatures : int, bias : bool}
  | SpecConv1d of {inChannels : int, outChannels : int, kernelSize : int,
                   stride : int, padding : int, dilation : int, groups : int, bias : bool}
  | SpecConv2d of {inChannels : int, outChannels : int, kernelSize : int * int,
                   stride : int * int, padding : int * int, dilation : int * int,
                   groups : int, bias : bool}
  | SpecBatchNorm2d of {numFeatures : int, eps : real, affine : bool,
                        runningMean : DynTensor.t, runningVar : DynTensor.t}
  | SpecLayerNorm of {normalizedShape : int list, eps : real, elementwiseAffine : bool}
  | SpecRMSNorm of {normalizedShape : int list, eps : real, elementwiseAffine : bool, offset : real}
  | SpecMaxPool2d of {kernel : int * int, stride : int * int, padding : int * int,
                      dilation : int * int, ceilMode : bool}
  | SpecAvgPool2d of {kernel : int * int, stride : int * int, padding : int * int,
                      ceilMode : bool, countIncludePad : bool}
  | SpecAdaptiveAvgPool2d of {outputSize : int * int}
  | SpecFlatten of {startAxis : int, endAxis : int}
  | SpecDropout of real
  | SpecRelu
  | SpecLeakyRelu of real
  | SpecGelu
  | SpecSilu
  | SpecSigmoid
  | SpecTanh
  | SpecSoftmax of int
  | SpecLogSoftmax of int
  | SpecResidual of layer_spec list
```

Layer specification matching [`NnLayer.sequential`](../../nn/sig/NN_LAYER.md#val-sequential) and `lib/nn` parameter naming.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-speclinear"></a>`SpecLinear` | `{inFeatures : int, outFeatures : int, bias : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-speclinear.infeatures"></a>`inFeatures` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-speclinear.outfeatures"></a>`outFeatures` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-speclinear.bias"></a>`bias` | `bool` |  |
| <a name="con-specconv1d"></a>`SpecConv1d` | `{inChannels : int, outChannels : int, kernelSize : int, stride : int, padding : int, dilation : int, groups : int, bias : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv1d.inchannels"></a>`inChannels` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv1d.outchannels"></a>`outChannels` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv1d.kernelsize"></a>`kernelSize` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv1d.stride"></a>`stride` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv1d.padding"></a>`padding` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv1d.dilation"></a>`dilation` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv1d.groups"></a>`groups` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv1d.bias"></a>`bias` | `bool` |  |
| <a name="con-specconv2d"></a>`SpecConv2d` | `{inChannels : int, outChannels : int, kernelSize : int * int, stride : int * int, padding : int * int, dilation : int * int, groups : int, bias : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv2d.inchannels"></a>`inChannels` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv2d.outchannels"></a>`outChannels` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv2d.kernelsize"></a>`kernelSize` | `int * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv2d.stride"></a>`stride` | `int * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv2d.padding"></a>`padding` | `int * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv2d.dilation"></a>`dilation` | `int * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv2d.groups"></a>`groups` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specconv2d.bias"></a>`bias` | `bool` |  |
| <a name="con-specbatchnorm2d"></a>`SpecBatchNorm2d` | `{numFeatures : int, eps : real, affine : bool, runningMean : DynTensor.t, runningVar : DynTensor.t}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specbatchnorm2d.numfeatures"></a>`numFeatures` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specbatchnorm2d.eps"></a>`eps` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specbatchnorm2d.affine"></a>`affine` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specbatchnorm2d.runningmean"></a>`runningMean` | `DynTensor.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specbatchnorm2d.runningvar"></a>`runningVar` | `DynTensor.t` |  |
| <a name="con-speclayernorm"></a>`SpecLayerNorm` | `{normalizedShape : int list, eps : real, elementwiseAffine : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-speclayernorm.normalizedshape"></a>`normalizedShape` | `int list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-speclayernorm.eps"></a>`eps` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-speclayernorm.elementwiseaffine"></a>`elementwiseAffine` | `bool` |  |
| <a name="con-specrmsnorm"></a>`SpecRMSNorm` | `{normalizedShape : int list, eps : real, elementwiseAffine : bool, offset : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specrmsnorm.normalizedshape"></a>`normalizedShape` | `int list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specrmsnorm.eps"></a>`eps` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specrmsnorm.elementwiseaffine"></a>`elementwiseAffine` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specrmsnorm.offset"></a>`offset` | `real` |  |
| <a name="con-specmaxpool2d"></a>`SpecMaxPool2d` | `{kernel : int * int, stride : int * int, padding : int * int, dilation : int * int, ceilMode : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specmaxpool2d.kernel"></a>`kernel` | `int * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specmaxpool2d.stride"></a>`stride` | `int * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specmaxpool2d.padding"></a>`padding` | `int * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specmaxpool2d.dilation"></a>`dilation` | `int * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specmaxpool2d.ceilmode"></a>`ceilMode` | `bool` |  |
| <a name="con-specavgpool2d"></a>`SpecAvgPool2d` | `{kernel : int * int, stride : int * int, padding : int * int, ceilMode : bool, countIncludePad : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specavgpool2d.kernel"></a>`kernel` | `int * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specavgpool2d.stride"></a>`stride` | `int * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specavgpool2d.padding"></a>`padding` | `int * int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specavgpool2d.ceilmode"></a>`ceilMode` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specavgpool2d.countincludepad"></a>`countIncludePad` | `bool` |  |
| <a name="con-specadaptiveavgpool2d"></a>`SpecAdaptiveAvgPool2d` | `{outputSize : int * int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specadaptiveavgpool2d.outputsize"></a>`outputSize` | `int * int` |  |
| <a name="con-specflatten"></a>`SpecFlatten` | `{startAxis : int, endAxis : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specflatten.startaxis"></a>`startAxis` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-specflatten.endaxis"></a>`endAxis` | `int` |  |
| <a name="con-specdropout"></a>`SpecDropout` | `real` |  |
| <a name="con-specrelu"></a>`SpecRelu` |  |  |
| <a name="con-specleakyrelu"></a>`SpecLeakyRelu` | `real` |  |
| <a name="con-specgelu"></a>`SpecGelu` |  |  |
| <a name="con-specsilu"></a>`SpecSilu` |  |  |
| <a name="con-specsigmoid"></a>`SpecSigmoid` |  |  |
| <a name="con-spectanh"></a>`SpecTanh` |  |  |
| <a name="con-specsoftmax"></a>`SpecSoftmax` | `int` |  |
| <a name="con-speclogsoftmax"></a>`SpecLogSoftmax` | `int` |  |
| <a name="con-specresidual"></a>`SpecResidual` | `layer_spec list` |  |

### <a name="val-exportsequential"></a>`exportSequential`

```sml
val exportSequential :
  {opset : int, modelName : string, inputName : string,
   inputShape : int list, dtype : Onnx.data_type}
  -> layer_spec list
  -> 'a ParamTree.t
  -> Onnx.model
```

`exportSequential cfg specs params` exports a sequential `lib/nn` model and its [`ParamTree`](../../nn/str/ParamTree.md) to ONNX.

Matches [`NnLayer.sequential`](../../nn/sig/NN_LAYER.md#val-sequential) parameter prefixes `"0"`, `"1"`, ... automatically.

**Raises** [`NnError`](../../nn/str/NnError.md) with `MissingParameter`, `InvalidArgument`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportsequential.opset"></a>`opset` | `int` |  |
| <a name="fld-exportsequential.modelname"></a>`modelName` | `string` |  |
| <a name="fld-exportsequential.inputname"></a>`inputName` | `string` |  |
| <a name="fld-exportsequential.inputshape"></a>`inputShape` | `int list` |  |
| <a name="fld-exportsequential.dtype"></a>`dtype` | `Onnx.data_type` |  |

---

<sub>Generated by runedoc from lib/nn/onnx/onnx\_export\_sig.sml; do not edit.</sub>
