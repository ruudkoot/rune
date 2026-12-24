# structure OnnxExport.TraceOps

[ONNX Codec and Graph Optimizer](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **OnnxExport.TraceOps**

|  |  |
| --- | --- |
| Signatures | none: [`ONNX_EXPORT`](../sig/ONNX_EXPORT.md) specifies it inside [`OnnxExport`](../str/OnnxExport.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/nn/onnx/onnx\_export.sml](../../../../lib/nn/onnx/onnx_export.sml) |

## Members

What each means is on [`ONNX_EXPORT`](../sig/ONNX_EXPORT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`adaptiveAvgPool2d`](../sig/ONNX_EXPORT.md#val-traceops.adaptiveavgpool2d) | `OnnxExport.trace_ctx -> {outputSize : int * int} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`add`](../sig/ONNX_EXPORT.md#val-traceops.add) | `OnnxExport.trace_ctx -> OnnxExport.trace_tensor * OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`avgPool2d`](../sig/ONNX_EXPORT.md#val-traceops.avgpool2d) | `OnnxExport.trace_ctx -> {ceilMode : bool, countIncludePad : bool, kernel : int * int, padding : int * int, stride : int * int} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`batchNorm2d`](../sig/ONNX_EXPORT.md#val-traceops.batchnorm2d) | `OnnxExport.trace_ctx -> {eps : real} -> {bias : OnnxExport.trace_tensor, mean : OnnxExport.trace_tensor, scale : OnnxExport.trace_tensor, var : OnnxExport.trace_tensor} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`concat`](../sig/ONNX_EXPORT.md#val-traceops.concat) | `OnnxExport.trace_ctx -> {axis : int} -> OnnxExport.trace_tensor list -> OnnxExport.trace_tensor` |
| val | [`const`](../sig/ONNX_EXPORT.md#val-traceops.const) | `OnnxExport.trace_ctx -> string -> DynTensor.t -> OnnxExport.trace_tensor` |
| val | [`conv1d`](../sig/ONNX_EXPORT.md#val-traceops.conv1d) | `OnnxExport.trace_ctx -> {dilation : int, groups : int, padding : int, stride : int} -> {bias : OnnxExport.trace_tensor option, weight : OnnxExport.trace_tensor} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`conv2d`](../sig/ONNX_EXPORT.md#val-traceops.conv2d) | `OnnxExport.trace_ctx -> {dilation : int * int, groups : int, padding : int * int, stride : int * int} -> {bias : OnnxExport.trace_tensor option, weight : OnnxExport.trace_tensor} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`divOp`](../sig/ONNX_EXPORT.md#val-traceops.divop) | `OnnxExport.trace_ctx -> OnnxExport.trace_tensor * OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`dropout`](../sig/ONNX_EXPORT.md#val-traceops.dropout) | `OnnxExport.trace_ctx -> real -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`emit`](../sig/ONNX_EXPORT.md#val-traceops.emit) | `OnnxExport.trace_ctx -> {attributes : {docString : string, name : string, value : Onnx.attr_value} list, domain : string, inputs : OnnxExport.trace_tensor list, opType : string, outDtype : Onnx.data_type, outShape : int list option} -> OnnxExport.trace_tensor` |
| val | [`emitMulti`](../sig/ONNX_EXPORT.md#val-traceops.emitmulti) | `OnnxExport.trace_ctx -> {attributes : {docString : string, name : string, value : Onnx.attr_value} list, domain : string, inputs : OnnxExport.trace_tensor list, opType : string, outSpecs : (int list option * Onnx.data_type) list} -> OnnxExport.trace_tensor list` |
| val | [`flatten`](../sig/ONNX_EXPORT.md#val-traceops.flatten) | `OnnxExport.trace_ctx -> {endAxis : int, startAxis : int} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`gather`](../sig/ONNX_EXPORT.md#val-traceops.gather) | `OnnxExport.trace_ctx -> {axis : int} -> OnnxExport.trace_tensor * OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`gelu`](../sig/ONNX_EXPORT.md#val-traceops.gelu) | `OnnxExport.trace_ctx -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`gemm`](../sig/ONNX_EXPORT.md#val-traceops.gemm) | `OnnxExport.trace_ctx -> {alpha : real, beta : real, transA : bool, transB : bool} -> OnnxExport.trace_tensor * OnnxExport.trace_tensor * OnnxExport.trace_tensor option -> OnnxExport.trace_tensor` |
| val | [`globalAvgPool`](../sig/ONNX_EXPORT.md#val-traceops.globalavgpool) | `OnnxExport.trace_ctx -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`hasParam`](../sig/ONNX_EXPORT.md#val-traceops.hasparam) | `OnnxExport.trace_ctx -> string -> bool` |
| val | [`layerNorm`](../sig/ONNX_EXPORT.md#val-traceops.layernorm) | `OnnxExport.trace_ctx -> {eps : real, normalizedShape : int list} -> {bias : OnnxExport.trace_tensor option, weight : OnnxExport.trace_tensor option} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`leakyRelu`](../sig/ONNX_EXPORT.md#val-traceops.leakyrelu) | `OnnxExport.trace_ctx -> {negativeSlope : real} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`linear`](../sig/ONNX_EXPORT.md#val-traceops.linear) | `OnnxExport.trace_ctx -> {bias : OnnxExport.trace_tensor option, weight : OnnxExport.trace_tensor} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`logSoftmax`](../sig/ONNX_EXPORT.md#val-traceops.logsoftmax) | `OnnxExport.trace_ctx -> {axis : int} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`lstm`](../sig/ONNX_EXPORT.md#val-traceops.lstm) | `OnnxExport.trace_ctx -> {batchFirst : bool, bidirectional : bool, hiddenSize : int} -> {bHh : DynTensor.t option, bHhRev : DynTensor.t option, bIh : DynTensor.t option, bIhRev : DynTensor.t option, wHh : DynTensor.t, wHhRev : DynTensor.t option, wIh : DynTensor.t, wIhRev : DynTensor.t option} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`matmul`](../sig/ONNX_EXPORT.md#val-traceops.matmul) | `OnnxExport.trace_ctx -> OnnxExport.trace_tensor * OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`maxPool2d`](../sig/ONNX_EXPORT.md#val-traceops.maxpool2d) | `OnnxExport.trace_ctx -> {ceilMode : bool, dilation : int * int, kernel : int * int, padding : int * int, stride : int * int} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`mul`](../sig/ONNX_EXPORT.md#val-traceops.mul) | `OnnxExport.trace_ctx -> OnnxExport.trace_tensor * OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`param`](../sig/ONNX_EXPORT.md#val-traceops.param) | `OnnxExport.trace_ctx -> string -> OnnxExport.trace_tensor` |
| val | [`relu`](../sig/ONNX_EXPORT.md#val-traceops.relu) | `OnnxExport.trace_ctx -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`reshape`](../sig/ONNX_EXPORT.md#val-traceops.reshape) | `OnnxExport.trace_ctx -> int list -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`rmsNorm`](../sig/ONNX_EXPORT.md#val-traceops.rmsnorm) | `OnnxExport.trace_ctx -> {eps : real, normalizedShape : int list, offset : real} -> {weight : OnnxExport.trace_tensor option} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`rope`](../sig/ONNX_EXPORT.md#val-traceops.rope) | `OnnxExport.trace_ctx -> {base : real, headDim : int, posOffset : int, splitHalf : bool} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`sdpa`](../sig/ONNX_EXPORT.md#val-traceops.sdpa) | `OnnxExport.trace_ctx -> {causal : bool, scale : real option} -> {k : OnnxExport.trace_tensor, mask : OnnxExport.trace_tensor option, q : OnnxExport.trace_tensor, v : OnnxExport.trace_tensor} -> OnnxExport.trace_tensor` |
| val | [`sigmoid`](../sig/ONNX_EXPORT.md#val-traceops.sigmoid) | `OnnxExport.trace_ctx -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`silu`](../sig/ONNX_EXPORT.md#val-traceops.silu) | `OnnxExport.trace_ctx -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`softmax`](../sig/ONNX_EXPORT.md#val-traceops.softmax) | `OnnxExport.trace_ctx -> {axis : int} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`split`](../sig/ONNX_EXPORT.md#val-traceops.split) | `OnnxExport.trace_ctx -> {axis : int, sizes : int list} -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor list` |
| val | [`sub`](../sig/ONNX_EXPORT.md#val-traceops.sub) | `OnnxExport.trace_ctx -> OnnxExport.trace_tensor * OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`tanh`](../sig/ONNX_EXPORT.md#val-traceops.tanh) | `OnnxExport.trace_ctx -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |
| val | [`transpose`](../sig/ONNX_EXPORT.md#val-traceops.transpose) | `OnnxExport.trace_ctx -> int list -> OnnxExport.trace_tensor -> OnnxExport.trace_tensor` |

---

<sub>Generated by runedoc from lib/nn/onnx/onnx\_export.sml; do not edit.</sub>
