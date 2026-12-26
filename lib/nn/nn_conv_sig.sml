(* 1-D/2-D/3-D convolutions, transposed convolutions, pooling layers, and 2-D
   spatial upsampling with fused `im2col`/`Blas.gemm` forward and `col2im` adjoints.

   Equivalents: PyTorch `torch.nn.Conv1d`/`2d`/`3d` / `ConvTranspose1d`/`2d` /
   `MaxPool` / `AvgPool` / `AdaptiveAvgPool` / `Upsample`, JAX `flax.linen.Conv`.

   Area: Machine learning, NLP, and vision *)
signature NN_CONV =
sig
  (* ---- 1-D, 2-D, and 3-D Convolutions ---- *)

  (* `conv1dFn opts {input, weight, bias}` computes 1-D convolution over `[N, C, L]` or `[C, L]`.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val conv1dFn :
    {stride : int, padding : int, dilation : int, groups : int}
    -> {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
    -> 'a Autograd.var

  (* `conv1d cfg` constructs a 1-D convolution `('a, unit) NnLayer.module`.

     Raises: `NnError` with `InvalidArgument` or `ShapeMismatch` on invalid hyperparameters. *)
  val conv1d :
    {inChannels : int, outChannels : int, kernelSize : int,
     stride : int, padding : int, dilation : int, groups : int, bias : bool}
    -> ('a, unit) NnLayer.module

  (* `conv2dFn opts {input, weight, bias}` computes 2-D convolution over `[N, C, H, W]` or `[C, H, W]`.

     Consults `NnBackend.currentBackend ()` `#conv2dForward` when registered.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val conv2dFn :
    {stride : int * int, padding : int * int, dilation : int * int, groups : int}
    -> {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
    -> 'a Autograd.var

  (* `conv2d cfg` constructs a 2-D convolution `('a, unit) NnLayer.module`.

     Raises: `NnError` with `InvalidArgument` or `ShapeMismatch` on invalid hyperparameters. *)
  val conv2d :
    {inChannels : int, outChannels : int, kernelSize : int * int,
     stride : int * int, padding : int * int, dilation : int * int,
     groups : int, bias : bool}
    -> ('a, unit) NnLayer.module

  (* `conv3dFn opts {input, weight, bias}` computes 3-D convolution over `[N, C, D, H, W]` or `[C, D, H, W]`.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val conv3dFn :
    {stride : int * int * int, padding : int * int * int,
     dilation : int * int * int, groups : int}
    -> {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
    -> 'a Autograd.var

  (* `conv3d cfg` constructs a 3-D convolution `('a, unit) NnLayer.module`.

     Raises: `NnError` with `InvalidArgument` or `ShapeMismatch` on invalid hyperparameters. *)
  val conv3d :
    {inChannels : int, outChannels : int, kernelSize : int * int * int,
     stride : int * int * int, padding : int * int * int,
     dilation : int * int * int, groups : int, bias : bool}
    -> ('a, unit) NnLayer.module

  (* ---- 1-D and 2-D Transposed Convolutions ---- *)

  (* `convTranspose1dFn opts {input, weight, bias}` computes 1-D transposed convolution.

     Weight has shape `[inChannels, outChannels div groups, kernelSize]`.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val convTranspose1dFn :
    {stride : int, padding : int, outputPadding : int, dilation : int, groups : int}
    -> {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
    -> 'a Autograd.var

  (* `convTranspose1d cfg` constructs a 1-D transposed convolution module.

     Raises: `NnError` with `InvalidArgument` or `ShapeMismatch` on invalid hyperparameters. *)
  val convTranspose1d :
    {inChannels : int, outChannels : int, kernelSize : int,
     stride : int, padding : int, outputPadding : int,
     dilation : int, groups : int, bias : bool}
    -> ('a, unit) NnLayer.module

  (* `convTranspose2dFn opts {input, weight, bias}` computes 2-D transposed convolution.

     Weight has shape `[inChannels, outChannels div groups, kH, kW]`.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val convTranspose2dFn :
    {stride : int * int, padding : int * int, outputPadding : int * int,
     dilation : int * int, groups : int}
    -> {input : 'a Autograd.var, weight : 'a Autograd.var, bias : 'a Autograd.var option}
    -> 'a Autograd.var

  (* `convTranspose2d cfg` constructs a 2-D transposed convolution module.

     Raises: `NnError` with `InvalidArgument` or `ShapeMismatch` on invalid hyperparameters. *)
  val convTranspose2d :
    {inChannels : int, outChannels : int, kernelSize : int * int,
     stride : int * int, padding : int * int, outputPadding : int * int,
     dilation : int * int, groups : int, bias : bool}
    -> ('a, unit) NnLayer.module

  (* ---- Pooling & Spatial Upsampling ---- *)

  (* `maxPool1dFn opts x` applies 1-D max pooling over `[N, C, L]` or `[C, L]`.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val maxPool1dFn :
    {kernel : int, stride : int, padding : int, dilation : int, ceilMode : bool}
    -> 'a Autograd.var -> 'a Autograd.var

  (* `maxPool1d opts` wraps `maxPool1dFn opts` as a stateless module. *)
  val maxPool1d :
    {kernel : int, stride : int, padding : int, dilation : int, ceilMode : bool}
    -> ('a, unit) NnLayer.module

  (* `maxPool2dFn opts x` applies 2-D max pooling over `[N, C, H, W]` or `[C, H, W]`.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val maxPool2dFn :
    {kernel : int * int, stride : int * int, padding : int * int,
     dilation : int * int, ceilMode : bool}
    -> 'a Autograd.var -> 'a Autograd.var

  (* `maxPool2d opts` wraps `maxPool2dFn opts` as a stateless module. *)
  val maxPool2d :
    {kernel : int * int, stride : int * int, padding : int * int,
     dilation : int * int, ceilMode : bool}
    -> ('a, unit) NnLayer.module

  (* `avgPool1dFn opts x` applies 1-D average pooling over `[N, C, L]` or `[C, L]`.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val avgPool1dFn :
    {kernel : int, stride : int, padding : int, ceilMode : bool, countIncludePad : bool}
    -> 'a Autograd.var -> 'a Autograd.var

  (* `avgPool1d opts` wraps `avgPool1dFn opts` as a stateless module. *)
  val avgPool1d :
    {kernel : int, stride : int, padding : int, ceilMode : bool, countIncludePad : bool}
    -> ('a, unit) NnLayer.module

  (* `avgPool2dFn opts x` applies 2-D average pooling over `[N, C, H, W]` or `[C, H, W]`.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val avgPool2dFn :
    {kernel : int * int, stride : int * int, padding : int * int,
     ceilMode : bool, countIncludePad : bool}
    -> 'a Autograd.var -> 'a Autograd.var

  (* `avgPool2d opts` wraps `avgPool2dFn opts` as a stateless module. *)
  val avgPool2d :
    {kernel : int * int, stride : int * int, padding : int * int,
     ceilMode : bool, countIncludePad : bool}
    -> ('a, unit) NnLayer.module

  (* `adaptiveAvgPool1dFn {outputLen} x` pools `[N, C, L]` or `[C, L]` to length `outputLen`.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val adaptiveAvgPool1dFn : {outputLen : int} -> 'a Autograd.var -> 'a Autograd.var

  (* `adaptiveAvgPool1d opts` wraps `adaptiveAvgPool1dFn opts` as a stateless module. *)
  val adaptiveAvgPool1d : {outputLen : int} -> ('a, unit) NnLayer.module

  (* `adaptiveAvgPool2dFn {outputSize} x` pools `[N, C, H, W]` or `[C, H, W]` to `outputSize`.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val adaptiveAvgPool2dFn : {outputSize : int * int} -> 'a Autograd.var -> 'a Autograd.var

  (* `adaptiveAvgPool2d opts` wraps `adaptiveAvgPool2dFn opts` as a stateless module. *)
  val adaptiveAvgPool2d : {outputSize : int * int} -> ('a, unit) NnLayer.module

  (* `upsampleNearest2dFn {outputSize} x` resizes 2-D spatial maps via nearest-neighbor.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val upsampleNearest2dFn : {outputSize : int * int} -> 'a Autograd.var -> 'a Autograd.var

  (* `upsampleNearest2d opts` wraps `upsampleNearest2dFn opts` as a stateless module. *)
  val upsampleNearest2d : {outputSize : int * int} -> ('a, unit) NnLayer.module

  (* `upsampleBilinear2dFn {outputSize, alignCorners} x` resizes 2-D spatial maps bilinearly.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val upsampleBilinear2dFn :
    {outputSize : int * int, alignCorners : bool} -> 'a Autograd.var -> 'a Autograd.var

  (* `upsampleBilinear2d opts` wraps `upsampleBilinear2dFn opts` as a stateless module. *)
  val upsampleBilinear2d :
    {outputSize : int * int, alignCorners : bool} -> ('a, unit) NnLayer.module
end
