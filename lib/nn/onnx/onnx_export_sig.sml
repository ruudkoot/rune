(* Explicit ONNX graph builder DSL, symbolic proxy tracer (`trace` + `TraceOps`),
   and declarative `ParamTree` sequential exporter (`exportSequential`).

   External equivalents: PyTorch torch.onnx.export, JAX `jax2onnx`.

   Area: Machine learning, NLP, and vision *)
signature ONNX_EXPORT =
sig
  (* ---- Explicit Graph Builder DSL ---- *)

  (* Explicit immutable builder for constructing `Onnx.model` graphs step by step. *)
  structure OnnxBuilder :
  sig
    (* Immutable graph builder state. *)
    type builder

    (* `newBuilder {opset, modelName}` creates an empty ONNX graph builder targeting `opset`.

       Raises: `NnError` with `InvalidArgument` if `opset` is outside `[11, 21]`. *)
    val newBuilder : {opset : int, modelName : string} -> builder

    (* `addInput b spec` appends a graph input value descriptor to `b`. *)
    val addInput : builder -> {name : string, dataType : Onnx.data_type, shape : Onnx.tensor_shape} -> builder

    (* `addInitializer b (name, tensor)` registers a named constant tensor initializer on `b`.

       Raises: `NnError` with `UnsupportedOp` if `tensor` has an unsupported boxed dtype. *)
    val addInitializer : builder -> string * DynTensor.t -> builder

    (* `addNode b spec` appends an operator node invocation to `b`. *)
    val addNode : builder -> {
      opType : string,
      domain : string,
      inputs : string list,
      outputs : string list,
      name : string,
      attributes : Onnx.attribute list
    } -> builder

    (* `addOutput b spec` appends a graph output value descriptor to `b`. *)
    val addOutput : builder -> {name : string, dataType : Onnx.data_type, shape : Onnx.tensor_shape} -> builder

    (* `finish b` finalizes, validates, and returns the constructed `Onnx.model`.

       Raises: `NnError` with `FormatError` or `LimitExceeded` if validation fails. *)
    val finish : builder -> Onnx.model
  end

  (* ---- Symbolic Proxy Tracer ---- *)

  (* Mutable symbolic tracing context recording operations and initializers. *)
  type trace_ctx

  (* Symbolic tensor handle carrying SSA value name, inferred shape, and dtype. *)
  type trace_tensor

  (* `tensorName t` returns the SSA value name of `t`. *)
  val tensorName : trace_tensor -> string

  (* `tensorShape t` returns `SOME dims` when `t`'s static shape is known, else `NONE`. *)
  val tensorShape : trace_tensor -> int list option

  (* `tensorDtype t` returns the ONNX `data_type` of `t`. *)
  val tensorDtype : trace_tensor -> Onnx.data_type

  (* `trace cfg f params inputs` traces `f` symbolically over `inputs` and `params` into `Onnx.model`.

     Raises: `NnError` with `InvalidArgument`, `MissingParameter`, or `FormatError`. *)
  val trace :
    {opset : int, modelName : string}
    -> (trace_ctx -> trace_tensor list -> trace_tensor list)
    -> 'a ParamTree.t
    -> (string * DynTensor.t) list
    -> Onnx.model

  (* Symbolic operator helpers recording standard ONNX nodes onto `trace_ctx`. *)
  structure TraceOps :
  sig
    (* `param ctx key` looks up `key` in the traced `ParamTree` and registers it as an initializer.

       Raises: `NnError` with `MissingParameter` if `key` is absent. *)
    val param : trace_ctx -> string -> trace_tensor

    (* `hasParam ctx key` returns `true` iff `key` exists in the traced `ParamTree`. *)
    val hasParam : trace_ctx -> string -> bool

    (* `const ctx hint dyn` embeds constant tensor `dyn` as a graph initializer. *)
    val const : trace_ctx -> string -> DynTensor.t -> trace_tensor

    (* `emit ctx spec` emits a single-output ONNX node and returns its output `trace_tensor`. *)
    val emit : trace_ctx -> {
      opType : string,
      domain : string,
      inputs : trace_tensor list,
      attributes : Onnx.attribute list,
      outShape : int list option,
      outDtype : Onnx.data_type
    } -> trace_tensor

    (* `emitMulti ctx spec` emits a multi-output ONNX node and returns its outputs. *)
    val emitMulti : trace_ctx -> {
      opType : string,
      domain : string,
      inputs : trace_tensor list,
      attributes : Onnx.attribute list,
      outSpecs : (int list option * Onnx.data_type) list
    } -> trace_tensor list

    (* `linear ctx {weight, bias} x` emits `Gemm` (`transB=1`) for 2-D `x` or `MatMul+Add` for N-D `x`. *)
    val linear : trace_ctx -> {weight : trace_tensor, bias : trace_tensor option} -> trace_tensor -> trace_tensor

    (* `conv1d ctx opts {weight, bias} x` emits a 1-D `Conv` node. *)
    val conv1d :
      trace_ctx
      -> {stride : int, padding : int, dilation : int, groups : int}
      -> {weight : trace_tensor, bias : trace_tensor option}
      -> trace_tensor -> trace_tensor

    (* `conv2d ctx opts {weight, bias} x` emits a 2-D `Conv` node. *)
    val conv2d :
      trace_ctx
      -> {stride : int * int, padding : int * int, dilation : int * int, groups : int}
      -> {weight : trace_tensor, bias : trace_tensor option}
      -> trace_tensor -> trace_tensor

    (* `batchNorm2d ctx {eps} {scale, bias, mean, var} x` emits a `BatchNormalization` node. *)
    val batchNorm2d :
      trace_ctx
      -> {eps : real}
      -> {scale : trace_tensor, bias : trace_tensor, mean : trace_tensor, var : trace_tensor}
      -> trace_tensor -> trace_tensor

    (* `layerNorm ctx {normalizedShape, eps} {weight, bias} x` emits `LayerNormalization` (or decomposed ops for opset < 17). *)
    val layerNorm :
      trace_ctx
      -> {normalizedShape : int list, eps : real}
      -> {weight : trace_tensor option, bias : trace_tensor option}
      -> trace_tensor -> trace_tensor

    (* `rmsNorm ctx {normalizedShape, eps, offset} {weight} x` emits RMS normalization over trailing axes. *)
    val rmsNorm :
      trace_ctx
      -> {normalizedShape : int list, eps : real, offset : real}
      -> {weight : trace_tensor option}
      -> trace_tensor -> trace_tensor

    (* `maxPool2d ctx opts x` emits a 2-D `MaxPool` node. *)
    val maxPool2d :
      trace_ctx
      -> {kernel : int * int, stride : int * int, padding : int * int, dilation : int * int, ceilMode : bool}
      -> trace_tensor -> trace_tensor

    (* `avgPool2d ctx opts x` emits a 2-D `AveragePool` node. *)
    val avgPool2d :
      trace_ctx
      -> {kernel : int * int, stride : int * int, padding : int * int, ceilMode : bool, countIncludePad : bool}
      -> trace_tensor -> trace_tensor

    (* `globalAvgPool ctx x` emits a `GlobalAveragePool` node. *)
    val globalAvgPool : trace_ctx -> trace_tensor -> trace_tensor

    (* `adaptiveAvgPool2d ctx {outputSize} x` lowers adaptive 2-D pooling to `GlobalAveragePool` or `AveragePool`. *)
    val adaptiveAvgPool2d : trace_ctx -> {outputSize : int * int} -> trace_tensor -> trace_tensor

    (* `flatten ctx {startAxis, endAxis} x` flattens axes `startAxis .. endAxis` via `Flatten` or `Reshape`. *)
    val flatten : trace_ctx -> {startAxis : int, endAxis : int} -> trace_tensor -> trace_tensor

    (* `reshape ctx shape x` emits a `Reshape` node with constant target shape. *)
    val reshape : trace_ctx -> int list -> trace_tensor -> trace_tensor

    (* `transpose ctx perm x` emits a `Transpose` node with axis permutation `perm`. *)
    val transpose : trace_ctx -> int list -> trace_tensor -> trace_tensor

    (* `concat ctx {axis} xs` emits a `Concat` node along `axis`. *)
    val concat : trace_ctx -> {axis : int} -> trace_tensor list -> trace_tensor

    (* `split ctx {axis, sizes} x` emits a `Split` node along `axis` with chunk sizes `sizes`. *)
    val split : trace_ctx -> {axis : int, sizes : int list} -> trace_tensor -> trace_tensor list

    (* `gather ctx {axis} (x, indices)` emits a `Gather` node along `axis`. *)
    val gather : trace_ctx -> {axis : int} -> trace_tensor * trace_tensor -> trace_tensor

    (* `matmul ctx (a, b)` emits a `MatMul` node. *)
    val matmul : trace_ctx -> trace_tensor * trace_tensor -> trace_tensor

    (* `gemm ctx opts (a, b, cOpt)` emits a `Gemm` node. *)
    val gemm :
      trace_ctx
      -> {alpha : real, beta : real, transA : bool, transB : bool}
      -> trace_tensor * trace_tensor * trace_tensor option
      -> trace_tensor

    (* `sdpa ctx {scale, causal} {q, k, v, mask}` emits scaled dot-product attention (supporting GQA/causal). *)
    val sdpa :
      trace_ctx
      -> {scale : real option, causal : bool}
      -> {q : trace_tensor, k : trace_tensor, v : trace_tensor, mask : trace_tensor option}
      -> trace_tensor

    (* `rope ctx {headDim, base, posOffset, splitHalf} x` emits rotary position embedding rotation. *)
    val rope :
      trace_ctx
      -> {headDim : int, base : real, posOffset : int, splitHalf : bool}
      -> trace_tensor -> trace_tensor

    (* `lstm ctx cfg params x` repacks `(i,f,g,o)` weights into ONNX `(i,o,f,c)` `LSTM` and emits sequence output. *)
    val lstm :
      trace_ctx
      -> {hiddenSize : int, bidirectional : bool, batchFirst : bool}
      -> {wIh : DynTensor.t, wHh : DynTensor.t, bIh : DynTensor.t option, bHh : DynTensor.t option,
          wIhRev : DynTensor.t option, wHhRev : DynTensor.t option,
          bIhRev : DynTensor.t option, bHhRev : DynTensor.t option}
      -> trace_tensor -> trace_tensor

    (* `relu ctx x` emits a `Relu` node. *)
    val relu : trace_ctx -> trace_tensor -> trace_tensor

    (* `leakyRelu ctx {negativeSlope} x` emits a `LeakyRelu` node. *)
    val leakyRelu : trace_ctx -> {negativeSlope : real} -> trace_tensor -> trace_tensor

    (* `gelu ctx x` emits exact `Gelu` (or `Erf` decomposition for opset < 20). *)
    val gelu : trace_ctx -> trace_tensor -> trace_tensor

    (* `silu ctx x` emits `x * sigmoid(x)`. *)
    val silu : trace_ctx -> trace_tensor -> trace_tensor

    (* `sigmoid ctx x` emits a `Sigmoid` node. *)
    val sigmoid : trace_ctx -> trace_tensor -> trace_tensor

    (* `tanh ctx x` emits a `Tanh` node. *)
    val tanh : trace_ctx -> trace_tensor -> trace_tensor

    (* `softmax ctx {axis} x` emits a `Softmax` node along `axis`. *)
    val softmax : trace_ctx -> {axis : int} -> trace_tensor -> trace_tensor

    (* `logSoftmax ctx {axis} x` emits a `LogSoftmax` node along `axis`. *)
    val logSoftmax : trace_ctx -> {axis : int} -> trace_tensor -> trace_tensor

    (* `add ctx (a, b)` emits an `Add` node. *)
    val add : trace_ctx -> trace_tensor * trace_tensor -> trace_tensor

    (* `sub ctx (a, b)` emits a `Sub` node. *)
    val sub : trace_ctx -> trace_tensor * trace_tensor -> trace_tensor

    (* `mul ctx (a, b)` emits a `Mul` node. *)
    val mul : trace_ctx -> trace_tensor * trace_tensor -> trace_tensor

    (* `divOp ctx (a, b)` emits a `Div` node. *)
    val divOp : trace_ctx -> trace_tensor * trace_tensor -> trace_tensor

    (* `dropout ctx p x` acts as evaluation-mode identity on `x`. *)
    val dropout : trace_ctx -> real -> trace_tensor -> trace_tensor
  end

  (* ---- Declarative Sequential Exporter ---- *)

  (* Layer specification matching `NnLayer.sequential` and `lib/nn` parameter naming. *)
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

  (* `exportSequential cfg specs params` exports a sequential `lib/nn` model and its `ParamTree` to ONNX.

     Matches `NnLayer.sequential` parameter prefixes `"0"`, `"1"`, ... automatically.

     Raises: `NnError` with `MissingParameter`, `InvalidArgument`, or `ShapeMismatch`. *)
  val exportSequential :
    {opset : int, modelName : string, inputName : string,
     inputShape : int list, dtype : Onnx.data_type}
    -> layer_spec list
    -> 'a ParamTree.t
    -> Onnx.model
end
