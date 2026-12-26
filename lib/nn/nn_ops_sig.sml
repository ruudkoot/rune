(* Pure tensor-level neural network forward kernels dispatched through
   `NnBackend`, shared by `NnLayer`, `OnnxRuntime`, `LlmRuntime`, and `SpeechWhisper`.

   Area: Machine learning, NLP, and vision

   Equivalents: PyTorch `torch.nn.functional`; Flax/JAX `jax.nn`;
   ONNX Runtime operator kernels; ggml forward ops. *)
signature NN_OPS =
sig
  (* ---- Activations ---- *)

  (* `relu x` computes elementwise `max(0, x)` over floating-point tensor `x`. *)
  val relu : 'a Tensor.t -> 'a Tensor.t

  (* `gelu {approximate} x` computes exact (`erf`) or tanh-approximate GELU activation. *)
  val gelu : {approximate : bool} -> 'a Tensor.t -> 'a Tensor.t

  (* `silu x` computes SiLU / Swish activation `x * sigmoid(x)`. *)
  val silu : 'a Tensor.t -> 'a Tensor.t

  (* `sigmoid x` computes elementwise logistic sigmoid `1 / (1 + exp(-x))`. *)
  val sigmoid : 'a Tensor.t -> 'a Tensor.t

  (* `softmax {axis} x` computes numerically stable log-sum-exp softmax along `axis`.

     Raises: `NnError` with `InvalidArgument` if `axis` is out of range. *)
  val softmax : {axis : int} -> 'a Tensor.t -> 'a Tensor.t

  (* ---- Linear, embedding, and convolution kernels ---- *)

  (* `linear {weight, bias} x` computes affine projection `x W^T + bias` via `Blas.gemm`.

     Raises: `NnError` with `ShapeMismatch` on incompatible trailing dimensions. *)
  val linear : {weight : 'a Tensor.t, bias : 'a Tensor.t option} -> 'a Tensor.t -> 'a Tensor.t

  (* `embedding {paddingIdx} (weight, indices)` gathers rows of `weight` at `indices`.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument` on out-of-range indices. *)
  val embedding : {paddingIdx : int option} -> 'a Tensor.t * Tensor.i64 -> 'a Tensor.t

  (* `conv1d cfg (input, weight, bias)` computes 1-D convolution `(N, C_in, L) -> (N, C_out, L_out)`.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val conv1d : {
    stride : int,
    padding : int,
    dilation : int,
    groups : int
  } -> 'a Tensor.t * 'a Tensor.t * 'a Tensor.t option -> 'a Tensor.t

  (* `conv2d cfg (input, weight, bias)` computes 2-D convolution via `NnBackend.currentBackend ()`.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val conv2d : {
    stride : int * int,
    padding : int * int,
    dilation : int * int,
    groups : int
  } -> 'a Tensor.t * 'a Tensor.t * 'a Tensor.t option -> 'a Tensor.t

  (* ---- Normalization ---- *)

  (* `layerNorm {eps, weight, bias} x` normalizes over trailing axes matching `weight` (or last axis).

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val layerNorm : {
    eps : real,
    weight : 'a Tensor.t option,
    bias : 'a Tensor.t option
  } -> 'a Tensor.t -> 'a Tensor.t

  (* `rmsNorm {eps, weight} x` applies Root-Mean-Square normalization along trailing axes.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val rmsNorm : {eps : real, weight : 'a Tensor.t option} -> 'a Tensor.t -> 'a Tensor.t

  (* `groupNorm {numGroups, eps, weight, bias} x` applies Group Normalization over channel axis 1.

     Raises: `NnError` with `ShapeMismatch` or `InvalidArgument`. *)
  val groupNorm : {
    numGroups : int,
    eps : real,
    weight : 'a Tensor.t option,
    bias : 'a Tensor.t option
  } -> 'a Tensor.t -> 'a Tensor.t

  (* ---- Positional encodings and attention ---- *)

  (* `rotaryEmbedding {theta, positionOffset, interleaved} x` applies RoPE to `(..., seqLen, headDim)` `x`.

     Raises: `NnError` with `ShapeMismatch` if `headDim` is odd. *)
  val rotaryEmbedding : {
    theta : real,
    positionOffset : int,
    interleaved : bool
  } -> 'a Tensor.t -> 'a Tensor.t

  (* `sinusoidalPosEmb {maxLen, dim, dtype}` builds sinusoidal positional embeddings `[maxLen, dim]`.

     Raises: `NnError` with `InvalidArgument` if `maxLen <= 0` or `dim` is odd. *)
  val sinusoidalPosEmb : {
    maxLen : int,
    dim : int,
    dtype : 'a TensorDtype.dtype
  } -> 'a Tensor.t

  (* `scaledDotProductAttention {scale, mask, causal} (q, k, v)` computes SDPA via `NnBackend`.

     Raises: `NnError` with `ShapeMismatch` on incompatible `(q, k, v)` shapes. *)
  val scaledDotProductAttention : {
    scale : real option,
    mask : 'a Tensor.t option,
    causal : bool
  } -> 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
end
