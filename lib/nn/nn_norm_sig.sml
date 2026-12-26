(* Differentiable normalization layers (`BatchNorm1d`/`2d`, `LayerNorm`,
   `RMSNorm`, `GroupNorm`, `InstanceNorm`) with fused analytic VJPs.

   Equivalents: PyTorch `torch.nn.BatchNorm1d`/`2d` / `LayerNorm` / `RMSNorm` /
   `GroupNorm` / `InstanceNorm`, JAX `flax.linen` normalization layers.

   Area: Machine learning, NLP, and vision *)
signature NN_NORM =
sig
  (* ---- Batch Normalization ---- *)

  (* `batchNormFn opts args` normalizes `[N, C, ...]` returning `(out, nextMean, nextVar)`.

     In `training = true`, updates running statistics with `momentum` and uses
     batch statistics; otherwise uses stored `runningMean` and `runningVar`.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val batchNormFn :
    {training : bool, momentum : real, eps : real}
    -> {input : 'a Autograd.var,
        runningMean : 'a Tensor.t,
        runningVar : 'a Tensor.t,
        weight : 'a Autograd.var option,
        bias : 'a Autograd.var option}
    -> 'a Autograd.var * 'a Tensor.t * 'a Tensor.t

  (* `batchNorm1d cfg` builds a stateful 1-D batch normalization module (`[N, C]` or `[N, C, L]`).

     State stores `"running_mean"`, `"running_var"`, and `"num_batches_tracked"`.

     Raises: `NnError` with `InvalidArgument` on invalid feature count, momentum, or eps. *)
  val batchNorm1d :
    {numFeatures : int, eps : real, momentum : real, affine : bool}
    -> ('a, 'a ParamTree.t) NnLayer.module

  (* `batchNorm2d cfg` builds a stateful 2-D batch normalization module (`[N, C, H, W]`).

     State stores `"running_mean"`, `"running_var"`, and `"num_batches_tracked"`.

     Raises: `NnError` with `InvalidArgument` on invalid feature count, momentum, or eps. *)
  val batchNorm2d :
    {numFeatures : int, eps : real, momentum : real, affine : bool}
    -> ('a, 'a ParamTree.t) NnLayer.module

  (* ---- Layer, RMS, Group & Instance Normalization ---- *)

  (* `layerNormFn opts args` normalizes over trailing `normalizedShape` with fused analytic VJP.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val layerNormFn :
    {normalizedShape : int list, eps : real}
    -> {input : 'a Autograd.var,
        weight : 'a Autograd.var option,
        bias : 'a Autograd.var option}
    -> 'a Autograd.var

  (* `layerNorm cfg` constructs a LayerNorm `('a, unit) NnLayer.module`.

     Raises: `NnError` with `InvalidArgument` on invalid `normalizedShape` or `eps`. *)
  val layerNorm :
    {normalizedShape : int list, eps : real, elementwiseAffine : bool}
    -> ('a, unit) NnLayer.module

  (* `rmsNormFn opts args` normalizes root-mean-square over trailing `normalizedShape`.

     Scales by `(offset + weight)` when `weight` is provided (supporting `offset = 1.0`).

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val rmsNormFn :
    {normalizedShape : int list, eps : real, offset : real}
    -> {input : 'a Autograd.var,
        weight : 'a Autograd.var option}
    -> 'a Autograd.var

  (* `rmsNorm cfg` constructs an RMSNorm `('a, unit) NnLayer.module`.

     Raises: `NnError` with `InvalidArgument` on invalid `normalizedShape`, `eps`, or `offset`. *)
  val rmsNorm :
    {normalizedShape : int list, eps : real, elementwiseAffine : bool, offset : real}
    -> ('a, unit) NnLayer.module

  (* `groupNormFn opts args` normalizes `numGroups` channel groups over `[N, C, ...]`.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val groupNormFn :
    {numGroups : int, eps : real}
    -> {input : 'a Autograd.var,
        weight : 'a Autograd.var option,
        bias : 'a Autograd.var option}
    -> 'a Autograd.var

  (* `groupNorm cfg` constructs a GroupNorm `('a, unit) NnLayer.module`.

     Raises: `NnError` with `InvalidArgument` if `numChannels` is not divisible by `numGroups`. *)
  val groupNorm :
    {numGroups : int, numChannels : int, eps : real, affine : bool}
    -> ('a, unit) NnLayer.module

  (* `instanceNormFn opts args` normalizes each `(n, c)` spatial map over `[N, C, ...]`.

     Raises: `NnError` with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`. *)
  val instanceNormFn :
    {eps : real}
    -> {input : 'a Autograd.var,
        weight : 'a Autograd.var option,
        bias : 'a Autograd.var option}
    -> 'a Autograd.var

  (* `instanceNorm cfg` constructs an InstanceNorm `('a, unit) NnLayer.module`.

     Raises: `NnError` with `InvalidArgument` on invalid feature count or `eps`. *)
  val instanceNorm :
    {numFeatures : int, eps : real, affine : bool}
    -> ('a, unit) NnLayer.module
end
