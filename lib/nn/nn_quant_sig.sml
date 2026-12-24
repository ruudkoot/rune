(* Post-training quantization (`PTQ` with MinMax, Percentile, and Entropy/KL
   calibration) and Quantization-Aware Training (`QAT` Straight-Through Estimator).

   External equivalents: PyTorch torch.ao.quantization (`FakeQuantize`,
   `HistogramObserver`), TensorRT INT8 entropy calibration, JAX AQT.

   Area: Machine learning, NLP, and vision *)
signature NN_QUANT =
sig
  (* Quantized integer target precision. *)
  datatype qdtype =
      QInt8   (* Signed 8-bit integer range `[-128, 127]`. *)
    | QUInt8  (* Unsigned 8-bit integer range `[0, 255]`. *)
    | QInt4   (* Signed 4-bit integer range `[-8, 7]`. *)

  (* Granularity of quantization scale and zero-point parameters. *)
  datatype qscheme =
      PerTensor                                     (* Single scale and zero-point for the whole tensor. *)
    | PerChannel of int                             (* Separate scale/zero-point along axis `ax`. *)
    | PerGroup of {axis : int, groupSize : int}     (* Group-wise scales along `axis`. *)

  (* Calibrated affine quantization parameters. *)
  type qparams = {
    qdtype : qdtype,
    symmetric : bool,
    scheme : qscheme,
    scale : Tensor.f64,
    zeroPoint : Tensor.i64
  }

  (* Quantized integer tensor carrying its calibration parameters and logical shape. *)
  type qtensor = {
    data : Tensor.i64,
    params : qparams,
    shape : int list
  }

  (* ---- Calibration Observers ---- *)

  (* `calibrateMinMax opts x` calibrates scale/zero-point from observed min/max values.

     Raises: `NnError` with `InvalidArgument`, `ShapeMismatch`, or `DtypeMismatch`. *)
  val calibrateMinMax :
    {qdtype : qdtype, symmetric : bool, scheme : qscheme}
    -> 'a Tensor.t -> qparams

  (* `calibratePercentile opts x` calibrates scale/zero-point using `percentile` in `(0, 100]`.

     Raises: `NnError` with `InvalidArgument`, `ShapeMismatch`, or `DtypeMismatch`. *)
  val calibratePercentile :
    {qdtype : qdtype, symmetric : bool, scheme : qscheme, percentile : real}
    -> 'a Tensor.t -> qparams

  (* `calibrateEntropy opts x` calibrates scale/zero-point via KL-divergence minimization.

     Raises: `NnError` with `InvalidArgument`, `ShapeMismatch`, or `DtypeMismatch`. *)
  val calibrateEntropy :
    {qdtype : qdtype, symmetric : bool, scheme : qscheme, numBins : int}
    -> 'a Tensor.t -> qparams

  (* ---- PTQ Quantize / Dequantize & QAT FakeQuantize ---- *)

  (* `quantize qp x` quantizes float tensor `x` under `qp`.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val quantize : qparams -> 'a Tensor.t -> qtensor

  (* `dequantize dt qt` reconstructs a float tensor of dtype `dt` from `qt`.

     Raises: `NnError` with `DtypeMismatch` if `dt` is not a floating-point dtype. *)
  val dequantize : 'a TensorDtype.dtype -> qtensor -> 'a Tensor.t

  (* `fakeQuantize qp x` applies quantize-dequantize with Straight-Through Estimator VJP.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val fakeQuantize : qparams -> 'a Autograd.var -> 'a Autograd.var

  (* `quantizeLinearLayer opts pt` quantizes `"weight"` (and preserves `"bias"`) of a linear layer.

     Raises: `NnError` with `MissingParameter` or `ShapeMismatch`. *)
  val quantizeLinearLayer :
    {qdtype : qdtype, symmetric : bool, perChannel : bool}
    -> 'a ParamTree.t -> {qweight : qtensor, bias : 'a Tensor.t option}

  (* `linearQuantizedForward layer x` evaluates `x @ dequant(qweight)^T (+ bias)`.

     Raises: `NnError` with `ShapeMismatch` or `DtypeMismatch`. *)
  val linearQuantizedForward :
    {qweight : qtensor, bias : 'a Tensor.t option} -> 'a Tensor.t -> 'a Tensor.t
end
