(* Deterministic neural-network parameter initializers parameterized by
   `'a TensorDtype.dtype` and splittable `Random.gen`.

   External equivalents: PyTorch torch.nn.init, JAX jax.nn.initializers,
   Flax linen.initializers.

   Area: Machine learning, NLP, and vision *)
signature NN_INIT =
sig
  (* Fan computation mode for Kaiming (He) variance-scaling initializers. *)
  datatype fan_mode =
      FanIn   (* Preserve variance in the forward pass (`fan_in`). *)
    | FanOut  (* Preserve variance in the backward pass (`fan_out`). *)

  (* Activation nonlinearity used to compute variance-preserving gain factors. *)
  datatype nonlinearity =
      Linear             (* Identity/linear activation (`gain = 1.0`). *)
    | Conv1d             (* 1-D convolution (`gain = 1.0`). *)
    | Conv2d             (* 2-D convolution (`gain = 1.0`). *)
    | Conv3d             (* 3-D convolution (`gain = 1.0`). *)
    | Sigmoid            (* Logistic sigmoid (`gain = 1.0`). *)
    | Tanh               (* Hyperbolic tangent (`gain = 5 / 3`). *)
    | ReLU               (* Rectified linear unit (`gain = sqrt 2`). *)
    | LeakyReLU of real  (* Leaky ReLU with negative slope `alpha`. *)
    | SELU               (* Scaled exponential linear unit (`gain = 0.75`). *)

  (* `calculateGain nl` returns the recommended scaling factor for nonlinearity `nl`.

     Raises: `NnError` with `InvalidArgument` if `LeakyReLU` slope is non-finite. *)
  val calculateGain : nonlinearity -> real

  (* `calculateFans shape` computes `(fanIn, fanOut)` for a weight tensor of rank >= 2.

     Raises: `NnError` with `ShapeMismatch` if `List.length shape < 2`. *)
  val calculateFans : int list -> int * int

  (* `zeros dt shape` returns a zero-filled tensor of dtype `dt` and shape `shape`.

     Raises: `NnError` with `ShapeMismatch` if any dimension is negative. *)
  val zeros : 'a TensorDtype.dtype -> int list -> 'a Tensor.t

  (* `ones dt shape` returns a one-filled tensor of dtype `dt` and shape `shape`.

     Raises: `NnError` with `ShapeMismatch` if any dimension is negative. *)
  val ones : 'a TensorDtype.dtype -> int list -> 'a Tensor.t

  (* `constant dt shape v` returns a tensor of dtype `dt` and shape `shape` filled with `v`.

     Raises: `NnError` with `ShapeMismatch` or `DtypeMismatch` on invalid shape or dtype. *)
  val constant : 'a TensorDtype.dtype -> int list -> real -> 'a Tensor.t

  (* `uniform {low, high} dt shape gen` draws uniform samples in `[low, high)` as dtype `dt`.

     Raises: `NnError` with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`. *)
  val uniform :
    {low : real, high : real}
    -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen

  (* `normal {mean, std} dt shape gen` draws normal samples with `mean` and `std` as dtype `dt`.

     Raises: `NnError` with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`. *)
  val normal :
    {mean : real, std : real}
    -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen

  (* `truncNormal {mean, std, a, b} dt shape gen` draws normal samples truncated to `[a, b]`.

     Raises: `NnError` with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`. *)
  val truncNormal :
    {mean : real, std : real, a : real, b : real}
    -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen

  (* `xavierUniform {gain} dt shape gen` draws Glorot uniform weights scaled by `gain`.

     Raises: `NnError` with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`. *)
  val xavierUniform :
    {gain : real}
    -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen

  (* `xavierNormal {gain} dt shape gen` draws Glorot normal weights scaled by `gain`.

     Raises: `NnError` with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`. *)
  val xavierNormal :
    {gain : real}
    -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen

  (* `kaimingUniform {mode, nonlinearity} dt shape gen` draws He uniform weights.

     Raises: `NnError` with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`. *)
  val kaimingUniform :
    {mode : fan_mode, nonlinearity : nonlinearity}
    -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen

  (* `kaimingNormal {mode, nonlinearity} dt shape gen` draws He normal weights.

     Raises: `NnError` with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`. *)
  val kaimingNormal :
    {mode : fan_mode, nonlinearity : nonlinearity}
    -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen

  (* `orthogonal {gain} dt shape gen` draws a (semi-)orthogonal matrix via `Lapack.qr`.

     Raises: `NnError` with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`. *)
  val orthogonal :
    {gain : real}
    -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen

  (* `dirac {groups} dt shape` initializes 3-D/4-D/5-D convolution weights as identity kernels.

     Raises: `NnError` with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`. *)
  val dirac : {groups : int} -> 'a TensorDtype.dtype -> int list -> 'a Tensor.t

  (* `sparse {sparsity, std} dt shape gen` initializes a 2-D matrix with per-column sparsity.

     Raises: `NnError` with `DtypeMismatch`, `InvalidArgument`, or `ShapeMismatch`. *)
  val sparse :
    {sparsity : real, std : real}
    -> 'a TensorDtype.dtype -> int list -> Random.gen -> 'a Tensor.t * Random.gen
end
