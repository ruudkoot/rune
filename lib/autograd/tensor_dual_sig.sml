(* Forward-mode dual tensors pairing primal and tangent `'a Tensor.t` values
   for exact Jacobian-vector products (`jvp`) and forward-mode Jacobians (`jacfwd`).

   Equivalents: JAX `jax.jvp` / `jax.jacfwd` / `custom_jvp`,
   PyTorch `torch.func.jvp` / `torch.func.jacfwd`.

   Area: Numerical computing and statistics *)
signature TENSOR_DUAL =
sig
  (* Forward-mode dual tensor pairing primal and tangent tensors of element type `'a`. *)
  type 'a t

  (* 64-bit IEEE binary64 dual tensor. *)
  type f64 = real t

  (* 32-bit IEEE binary32 dual tensor. *)
  type f32 = Real32.real t

  (* 16-bit IEEE binary16 dual tensor. *)
  type f16 = TensorDtype.Float16.t t

  (* 16-bit bfloat16 dual tensor. *)
  type bf16 = TensorDtype.BFloat16.t t

  (* ---- Constructors & Accessors ---- *)

  (* `const x` constructs a dual tensor with primal `x` and zero tangent.

     Raises: `AutogradError` with `UnsupportedDtype` if `x` is not a floating-point tensor. *)
  val const : 'a Tensor.t -> 'a t

  (* `make (p, t)` constructs a dual tensor with primal `p` and tangent `t`.

     Raises: `AutogradError` on non-float dtype, dtype mismatch, or shape mismatch. *)
  val make : 'a Tensor.t * 'a Tensor.t -> 'a t

  (* `primal d` returns the primal tensor of `d`. *)
  val primal : 'a t -> 'a Tensor.t

  (* `tangent d` returns the tangent tensor of `d`. *)
  val tangent : 'a t -> 'a Tensor.t

  (* `dtype d` returns the element dtype witness of `d`. *)
  val dtype : 'a t -> 'a TensorDtype.dtype

  (* `shape d` returns the shape of `d`. *)
  val shape : 'a t -> int list

  (* ---- Elementwise Arithmetic & Comparisons ---- *)

  (* `add (a, b)` computes `a + b` with broadcasting. *)
  val add : 'a t * 'a t -> 'a t

  (* `sub (a, b)` computes `a - b` with broadcasting. *)
  val sub : 'a t * 'a t -> 'a t

  (* `mul (a, b)` computes `a * b` with broadcasting. *)
  val mul : 'a t * 'a t -> 'a t

  (* `divOp (a, b)` computes `a / b` with broadcasting. *)
  val divOp : 'a t * 'a t -> 'a t

  (* `neg a` computes `-a`. *)
  val neg : 'a t -> 'a t

  (* `abs a` computes elementwise `|a|`. *)
  val abs : 'a t -> 'a t

  (* `scale (c, a)` multiplies dual tensor `a` by constant scalar `c`. *)
  val scale : 'a * 'a t -> 'a t

  (* `pow (a, b)` computes `a^b` with broadcasting. *)
  val pow : 'a t * 'a t -> 'a t

  (* `clip {min, max} a` clamps elements of `a` to `[min, max]`. *)
  val clip : {min : 'a option, max : 'a option} -> 'a t -> 'a t

  (* `maximum (a, b)` computes elementwise maximum with broadcasting and 0.5 tie split. *)
  val maximum : 'a t * 'a t -> 'a t

  (* `minimum (a, b)` computes elementwise minimum with broadcasting and 0.5 tie split. *)
  val minimum : 'a t * 'a t -> 'a t

  (* `whereOp (cond, a, b)` selects `a` where `cond` is `true`, else `b`. *)
  val whereOp : Tensor.mask * 'a t * 'a t -> 'a t

  (* ---- Elementary Transcendentals & Activations ---- *)

  (* `exp a` computes elementwise `exp(a)`. *)
  val exp : 'a t -> 'a t

  (* `expm1 a` computes elementwise `exp(a) - 1`. *)
  val expm1 : 'a t -> 'a t

  (* `ln a` computes elementwise natural logarithm `ln(a)`. *)
  val ln : 'a t -> 'a t

  (* `log1p a` computes elementwise `ln(1 + a)`. *)
  val log1p : 'a t -> 'a t

  (* `sqrt a` computes elementwise square root. *)
  val sqrt : 'a t -> 'a t

  (* `sin a` computes elementwise sine. *)
  val sin : 'a t -> 'a t

  (* `cos a` computes elementwise cosine. *)
  val cos : 'a t -> 'a t

  (* `tan a` computes elementwise tangent. *)
  val tan : 'a t -> 'a t

  (* `asin a` computes elementwise arc sine. *)
  val asin : 'a t -> 'a t

  (* `acos a` computes elementwise arc cosine. *)
  val acos : 'a t -> 'a t

  (* `atan a` computes elementwise arc tangent. *)
  val atan : 'a t -> 'a t

  (* `sinh a` computes elementwise hyperbolic sine. *)
  val sinh : 'a t -> 'a t

  (* `cosh a` computes elementwise hyperbolic cosine. *)
  val cosh : 'a t -> 'a t

  (* `tanh a` computes elementwise hyperbolic tangent. *)
  val tanh : 'a t -> 'a t

  (* `erf a` computes elementwise Gauss error function using `Special.erf`. *)
  val erf : 'a t -> 'a t

  (* `sigmoid a` computes elementwise logistic sigmoid. *)
  val sigmoid : 'a t -> 'a t

  (* `softplus a` computes elementwise `ln(1 + exp(a))`. *)
  val softplus : 'a t -> 'a t

  (* `relu a` computes elementwise rectified linear unit `max(0, a)`. *)
  val relu : 'a t -> 'a t

  (* `gelu a` computes exact Gaussian Error Linear Unit `a * Phi(a)`. *)
  val gelu : 'a t -> 'a t

  (* `silu a` computes elementwise `a * sigmoid(a)`. *)
  val silu : 'a t -> 'a t

  (* ---- Linear Algebra, Reductions & Views ---- *)

  (* `matmul (a, b)` computes batched matrix multiplication with `Blas.matmul`. *)
  val matmul : 'a t * 'a t -> 'a t

  (* `bmm (a, b)` computes strict 3-D batched matrix multiplication with `Blas.bmm`. *)
  val bmm : 'a t * 'a t -> 'a t

  (* `einsum (expr, xs)` evaluates Einstein summation `expr` over dual tensors `xs`. *)
  val einsum : string * 'a t list -> 'a t

  (* `sum opts a` sums `a` according to `opts`. *)
  val sum : Tensor.reduce_opts -> 'a t -> 'a t

  (* `mean opts a` computes arithmetic mean of `a` according to `opts`. *)
  val mean : Tensor.reduce_opts -> 'a t -> 'a t

  (* `logsumexp opts a` computes overflow-safe `ln(sum(exp(a)))` along `opts`. *)
  val logsumexp : {axes : int list option, keepdims : bool} -> 'a t -> 'a t

  (* `softmax opts a` computes normalized exponential probabilities along `axis`. *)
  val softmax : {axis : int} -> 'a t -> 'a t

  (* `logSoftmax opts a` computes `a - logsumexp(a)` along `axis`. *)
  val logSoftmax : {axis : int} -> 'a t -> 'a t

  (* `reshape (a, shape)` reshapes `a` to `shape`. *)
  val reshape : 'a t * int list -> 'a t

  (* `transpose a` reverses all axes of `a`. *)
  val transpose : 'a t -> 'a t

  (* `transpose2d a` swaps the last two axes of `a`. *)
  val transpose2d : 'a t -> 'a t

  (* `permute (a, axes)` reorders axes of `a` according to `axes`. *)
  val permute : 'a t * int list -> 'a t

  (* `squeeze (a, axesOpt)` drops size-1 dimensions of `a`. *)
  val squeeze : 'a t * int list option -> 'a t

  (* `unsqueeze (a, axis)` inserts a size-1 dimension at `axis`. *)
  val unsqueeze : 'a t * int -> 'a t

  (* `broadcastTo (a, shape)` broadcasts `a` to `shape`. *)
  val broadcastTo : 'a t * int list -> 'a t

  (* `slice (a, items)` slices `a` according to `items`. *)
  val slice : 'a t * Tensor.slice_item list -> 'a t

  (* `flip (a, axes)` reverses elements of `a` along `axes`. *)
  val flip : 'a t * int list -> 'a t

  (* `concat {axis} xs` concatenates dual tensors `xs` along `axis`. *)
  val concat : {axis : int} -> 'a t list -> 'a t

  (* `stack {axis} xs` stacks equal-shape dual tensors `xs` along a new `axis`. *)
  val stack : {axis : int} -> 'a t list -> 'a t

  (* `cast dt a` converts dual tensor `a` to target float dtype `dt`. *)
  val cast : 'b TensorDtype.dtype -> 'a t -> 'b t

  (* ---- Forward-Mode Differentiation Drivers ---- *)

  (* `jvp f (x, v)` evaluates `(f(x), J_f(x) v)` in a single forward pass. *)
  val jvp : ('a t -> 'b t) -> 'a Tensor.t * 'a Tensor.t -> 'b Tensor.t * 'b Tensor.t

  (* `jvpList f pairs` evaluates multi-input, multi-output Jacobian-vector products. *)
  val jvpList : ('a t list -> 'b t list) -> ('a Tensor.t * 'a Tensor.t) list -> ('b Tensor.t * 'b Tensor.t) list

  (* `jacfwd f x` computes the full Jacobian `J_f(x)` of shape `outShape @ inShape`. *)
  val jacfwd : ('a t -> 'b t) -> 'a Tensor.t -> 'b Tensor.t

  (* `customJvp {forward} x` applies a custom forward-mode JVP rule to `x`. *)
  val customJvp : {forward : 'a Tensor.t * 'a Tensor.t -> 'b Tensor.t * 'b Tensor.t} -> 'a t -> 'b t

  (* `customJvpList {forward} xs` applies a custom multi-input/output JVP rule. *)
  val customJvpList : {forward : 'a Tensor.t list * 'a Tensor.t list -> 'b Tensor.t list * 'b Tensor.t list} -> 'a t list -> 'b t list
end
