(* Differentiable neural-network activation functions and gated linear units
   (`SwiGLU`, `GeGLU`) over `'a Autograd.var`.

   External equivalents: PyTorch torch.nn.functional activations, JAX jax.nn,
   Flax linen activation functions.

   Area: Machine learning, NLP, and vision *)
signature NN_ACTIVATION =
sig
  (* ---- Standard & Smooth Activations ---- *)

  (* `relu x` applies the rectified linear unit `max(0, x)`. *)
  val relu : 'a Autograd.var -> 'a Autograd.var

  (* `relu6 x` clamps activations to `[0, 6]`. *)
  val relu6 : 'a Autograd.var -> 'a Autograd.var

  (* `leakyRelu {negativeSlope} x` returns `x` if `x > 0` else `negativeSlope * x`.

     Raises: `NnError` with `InvalidArgument` if `negativeSlope` is non-finite. *)
  val leakyRelu : {negativeSlope : real} -> 'a Autograd.var -> 'a Autograd.var

  (* `prelu {weight, input}` computes `max(0, x) + weight * min(0, x)` with broadcasting.

     Raises: `NnError` with `ShapeMismatch` if `weight` cannot broadcast to `input`. *)
  val prelu : {weight : 'a Autograd.var, input : 'a Autograd.var} -> 'a Autograd.var

  (* `elu {alpha} x` returns `x` if `x > 0` else `alpha * (exp x - 1)`.

     Raises: `NnError` with `InvalidArgument` if `alpha` is non-finite. *)
  val elu : {alpha : real} -> 'a Autograd.var -> 'a Autograd.var

  (* `selu x` applies the self-normalizing exponential linear unit. *)
  val selu : 'a Autograd.var -> 'a Autograd.var

  (* `geluExact x` evaluates exact GELU `x * 0.5 * (1 + erf(x / sqrt 2))`. *)
  val geluExact : 'a Autograd.var -> 'a Autograd.var

  (* `geluTanh x` evaluates Hendrycks & Gimpel tanh-approximated GELU. *)
  val geluTanh : 'a Autograd.var -> 'a Autograd.var

  (* `gelu x` evaluates the default exact Gaussian Error Linear Unit (`geluExact`). *)
  val gelu : 'a Autograd.var -> 'a Autograd.var

  (* `silu x` evaluates Swish / Sigmoid Linear Unit `x * sigmoid(x)`. *)
  val silu : 'a Autograd.var -> 'a Autograd.var

  (* `swiglu x` splits the last axis of `x` in two and returns `silu(x1) * x2`.

     Raises: `NnError` with `ShapeMismatch` if rank < 1 or last axis is not even. *)
  val swiglu : 'a Autograd.var -> 'a Autograd.var

  (* `geglu x` splits the last axis of `x` in two and returns `gelu(x1) * x2`.

     Raises: `NnError` with `ShapeMismatch` if rank < 1 or last axis is not even. *)
  val geglu : 'a Autograd.var -> 'a Autograd.var

  (* `sigmoid x` evaluates the logistic sigmoid `1 / (1 + exp(-x))`. *)
  val sigmoid : 'a Autograd.var -> 'a Autograd.var

  (* `hardsigmoid x` evaluates piecewise-linear `clamp(x / 6 + 0.5, 0, 1)`. *)
  val hardsigmoid : 'a Autograd.var -> 'a Autograd.var

  (* `hardswish x` evaluates `x * hardsigmoid(x)`. *)
  val hardswish : 'a Autograd.var -> 'a Autograd.var

  (* `tanh x` evaluates the hyperbolic tangent of `x`. *)
  val tanh : 'a Autograd.var -> 'a Autograd.var

  (* `softplus x` evaluates `ln(1 + exp(x))` without overflow or cancellation. *)
  val softplus : 'a Autograd.var -> 'a Autograd.var

  (* `softplusWith {beta, threshold} x` evaluates `(1 / beta) * ln(1 + exp(beta * x))` safely.

     Raises: `NnError` with `InvalidArgument` if `beta <= 0` or parameters are non-finite. *)
  val softplusWith : {beta : real, threshold : real} -> 'a Autograd.var -> 'a Autograd.var

  (* `mish x` evaluates `x * tanh(softplus(x))`. *)
  val mish : 'a Autograd.var -> 'a Autograd.var

  (* `softmax {axis} x` computes normalized probabilities along `axis`. *)
  val softmax : {axis : int} -> 'a Autograd.var -> 'a Autograd.var

  (* `logSoftmax {axis} x` computes `x - logsumexp(x)` along `axis`. *)
  val logSoftmax : {axis : int} -> 'a Autograd.var -> 'a Autograd.var

  (* ---- Module Helpers ---- *)

  (* `stateless f` wraps functional activation `f` as a stateless module record. *)
  val stateless :
    ('a Autograd.var -> 'a Autograd.var)
    -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen,
        apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var
                -> 'a Autograd.var * unit * NnContext.t}

  (* `preluModule {numParameters, init}` builds a learnable PReLU module record.

     Raises: `NnError` with `InvalidArgument` if `numParameters <= 0` or `init` is non-finite. *)
  val preluModule :
    {numParameters : int, init : real}
    -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * unit * Random.gen,
        apply : 'a ParamTree.var_tree * unit * NnContext.t * 'a Autograd.var
                -> 'a Autograd.var * unit * NnContext.t}
end
