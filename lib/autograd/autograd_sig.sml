(* Witness-typed dynamic reverse-mode automatic differentiation (`'a var`)
   over lexically scoped `tape` graphs with broadcasting adjoints and custom VJPs.

   Equivalents: PyTorch `torch.autograd`, JAX `jax.grad` / `jax.vjp`,
   TensorFlow `tf.GradientTape`.

   Area: Numerical computing and statistics *)
signature AUTOGRAD =
sig
  (* Abstract traced or constant tensor variable of floating-point type `'a`. *)
  type 'a var

  (* 64-bit IEEE binary64 traced variable. *)
  type f64 = real var

  (* 32-bit IEEE binary32 traced variable. *)
  type f32 = Real32.real var

  (* 16-bit IEEE binary16 traced variable. *)
  type f16 = TensorDtype.Float16.t var

  (* 16-bit bfloat16 traced variable. *)
  type bf16 = TensorDtype.BFloat16.t var

  (* 128-bit double-precision complex traced variable. *)
  type c128 = TensorDtype.complex128 var

  (* 64-bit single-precision complex traced variable. *)
  type c64 = TensorDtype.complex64 var

  (* Dynamic reverse-mode Wengert tape recording operations in forward order. *)
  type tape

  (* ---- Tape Lifecycle & Gradient Context ---- *)

  (* `withTape f` allocates a fresh `tape`, runs `f tape`, and closes `tape` on exit. *)
  val withTape : (tape -> 'a) -> 'a

  (* `newTape ()` creates an open reverse-mode tape. *)
  val newTape : unit -> tape

  (* `closeTape t` marks `t` as closed and releases its recorded entries. *)
  val closeTape : tape -> unit

  (* `isClosed t` returns `true` iff `t` has been closed. *)
  val isClosed : tape -> bool

  (* `nodeCount t` returns the number of recorded operation nodes on `t`. *)
  val nodeCount : tape -> int

  (* `isGradEnabled ()` returns `true` iff reverse-mode tape recording is active. *)
  val isGradEnabled : unit -> bool

  (* `noGrad f` runs `f ()` with tape recording disabled so zero nodes are recorded. *)
  val noGrad : (unit -> 'a) -> 'a

  (* `enableGrad f` runs `f ()` with tape recording enabled, even inside `noGrad`. *)
  val enableGrad : (unit -> 'a) -> 'a

  (* `withCreateGraph flag f` sets higher-order graph creation mode while running `f ()`. *)
  val withCreateGraph : bool -> (unit -> 'a) -> 'a

  (* `isCreateGraph ()` returns `true` iff higher-order graph creation is enabled. *)
  val isCreateGraph : unit -> bool

  (* ---- Variable Construction & Queries ---- *)

  (* `const x` wraps tensor `x` as an untracked constant variable. *)
  val const : 'a Tensor.t -> 'a var

  (* `variable t x` registers floating-point tensor `x` as a tracked leaf on `t`.

     Raises: `AutogradError` with `TapeClosed` or `UnsupportedDtype`. *)
  val variable : tape -> 'a Tensor.t -> 'a var

  (* `nestedVar t v` wraps an outer variable `v` as a leaf on nested tape `t`.

     Raises: `AutogradError` with `TapeClosed` or `UnsupportedDtype`. *)
  val nestedVar : tape -> 'a var -> 'a var

  (* `primal v` extracts the underlying `'a Tensor.t` value from `v`. *)
  val primal : 'a var -> 'a Tensor.t

  (* `dtype v` returns the element dtype witness of `v`. *)
  val dtype : 'a var -> 'a TensorDtype.dtype

  (* `shape v` returns the dimension sizes of `v`. *)
  val shape : 'a var -> int list

  (* `rank v` returns the number of dimensions of `v`. *)
  val rank : 'a var -> int

  (* `size v` returns the total element count of `v`. *)
  val size : 'a var -> int

  (* `isTracked v` returns `true` iff `v` is attached to a tape. *)
  val isTracked : 'a var -> bool

  (* `stopGradient v` detaches `v` from any tape, returning a constant variable. *)
  val stopGradient : 'a var -> 'a var

  (* ---- Reverse-Mode Differentiation Drivers ---- *)

  (* `backward t loss` runs reverse-mode backpropagation from scalar `loss` on `t`.

     Raises: `AutogradError` with `NotScalarLoss` or `TapeClosed`. *)
  val backward : tape -> 'a var -> unit

  (* `backwardWith t (out, cotangent)` backpropagates `cotangent` from `out` on `t`.

     Raises: `AutogradError` with `TapeClosed`, `ShapeMismatch`, or `DtypeMismatch`. *)
  val backwardWith : tape -> 'a var * 'a Tensor.t -> unit

  (* `backwardVar t loss` backpropagates scalar `loss` on `t` in higher-order graph mode.

     Raises: `AutogradError` with `NotScalarLoss` or `TapeClosed`. *)
  val backwardVar : tape -> 'a var -> unit

  (* `backwardVarWith t (out, cotangent)` backpropagates `cotangent` variable on `t`.

     Raises: `AutogradError` with `TapeClosed`, `ShapeMismatch`, or `DtypeMismatch`. *)
  val backwardVarWith : tape -> 'a var * 'a var -> unit

  (* `gradOf t v` returns the accumulated tensor gradient for `v` on `t`. *)
  val gradOf : tape -> 'a var -> 'a Tensor.t

  (* `gradVarOf t v` returns the accumulated graph-mode gradient variable for `v`. *)
  val gradVarOf : tape -> 'a var -> 'a var

  (* `valueAndGrad f x` returns `(f(x), grad f(x))` for scalar-valued `f`.

     Raises: `AutogradError` with `NotScalarLoss` or `UnsupportedDtype`. *)
  val valueAndGrad : ('a var -> 'b var) -> 'a Tensor.t -> 'b Tensor.t * 'a Tensor.t

  (* `grad f x` returns the gradient tensor of scalar-valued `f` at `x`.

     Raises: `AutogradError` with `NotScalarLoss` or `UnsupportedDtype`. *)
  val grad : ('a var -> 'b var) -> 'a Tensor.t -> 'a Tensor.t

  (* `valueAndGradList f xs` returns `(f(xs), grads)` over a list of inputs.

     Raises: `AutogradError` with `NotScalarLoss` or `UnsupportedDtype`. *)
  val valueAndGradList : ('a var list -> 'b var) -> 'a Tensor.t list -> 'b Tensor.t * 'a Tensor.t list

  (* `gradList f xs` returns the list of gradient tensors of `f` at `xs`.

     Raises: `AutogradError` with `NotScalarLoss` or `UnsupportedDtype`. *)
  val gradList : ('a var list -> 'b var) -> 'a Tensor.t list -> 'a Tensor.t list

  (* `vjp f x` evaluates `f(x)` and returns `(primal, pullback)` for cotangent maps. *)
  val vjp : ('a var -> 'b var) -> 'a Tensor.t -> 'b Tensor.t * ('b Tensor.t -> 'a Tensor.t)

  (* `vjpList f xs` evaluates `f(xs)` and returns `(primals, pullback)`. *)
  val vjpList : ('a var list -> 'b var list) -> 'a Tensor.t list -> 'b Tensor.t list * ('b Tensor.t list -> 'a Tensor.t list)

  (* `gradWithGraph f x` differentiates `f` at `x`, recording gradient ops on the outer tape.

     Raises: `AutogradError` with `NotScalarLoss` or `UnsupportedDtype`. *)
  val gradWithGraph : ('a var -> 'b var) -> 'a var -> 'a var

  (* `vjpWithGraph f xs` evaluates `f(xs)` and returns a graph-recordable pullback. *)
  val vjpWithGraph : ('a var list -> 'b var list) -> 'a var list -> 'b var list * ('b var list -> 'a var list)

  (* `jacrev f x` computes the reverse-mode Jacobian `J_f(x)` of shape `outShape @ inShape`. *)
  val jacrev : ('a var -> 'a var) -> 'a Tensor.t -> 'a Tensor.t

  (* `hvp f (x, v)` computes the exact Hessian-vector product `H_f(x) v` for scalar `f`.

     Raises: `AutogradError` with `NotScalarLoss`, `ShapeMismatch`, or `DtypeMismatch`. *)
  val hvp : ('a var -> 'b var) -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `hessian f x` computes the exact Hessian matrix `H_f(x)` of shape `shape @ shape`.

     Raises: `AutogradError` with `NotScalarLoss` or `UnsupportedDtype`. *)
  val hessian : ('a var -> 'b var) -> 'a Tensor.t -> 'a Tensor.t

  (* `checkpoint f xs gen` rematerializes `f` on backward using deterministic PRNG `gen`. *)
  val checkpoint : ('a var list -> Random.gen -> 'a var list) -> 'a var list -> Random.gen -> 'a var list

  (* `customVjp {forward} xs` applies a single-output primitive with custom pullback. *)
  val customVjp :
    {forward : 'a Tensor.t list -> 'b Tensor.t * ('b Tensor.t -> 'a Tensor.t list)}
    -> 'a var list -> 'b var

  (* `customVjpMulti {forward} xs` applies a multi-output primitive with custom pullback. *)
  val customVjpMulti :
    {forward : 'a Tensor.t list -> 'b Tensor.t list * ('b Tensor.t list -> 'a Tensor.t list)}
    -> 'a var list -> 'b var list

  (* `customVjpHigherOrder {forward, forwardVar} xs` applies a higher-order custom VJP. *)
  val customVjpHigherOrder :
    {forward : 'a Tensor.t list -> 'b Tensor.t * ('b Tensor.t -> 'a Tensor.t list),
     forwardVar : ('a var list -> 'b var * ('b var -> 'a var list)) option}
    -> 'a var list -> 'b var

  (* `customVjpMultiHigherOrder {forward, forwardVar} xs` applies a multi-output graph VJP. *)
  val customVjpMultiHigherOrder :
    {forward : 'a Tensor.t list -> 'b Tensor.t list * ('b Tensor.t list -> 'a Tensor.t list),
     forwardVar : ('a var list -> 'b var list * ('b var list -> 'a var list)) option}
    -> 'a var list -> 'b var list

  (* ---- Elementwise Arithmetic & Comparisons ---- *)

  (* `add (a, b)` computes `a + b` with NumPy broadcasting. *)
  val add : 'a var * 'a var -> 'a var

  (* `sub (a, b)` computes `a - b` with NumPy broadcasting. *)
  val sub : 'a var * 'a var -> 'a var

  (* `mul (a, b)` computes `a * b` with NumPy broadcasting. *)
  val mul : 'a var * 'a var -> 'a var

  (* `divOp (a, b)` computes `a / b` with NumPy broadcasting. *)
  val divOp : 'a var * 'a var -> 'a var

  (* `neg a` computes elementwise `-a`. *)
  val neg : 'a var -> 'a var

  (* `abs a` computes elementwise `|a|`. *)
  val abs : 'a var -> 'a var

  (* `scale (c, a)` multiplies `a` by constant scalar `c`. *)
  val scale : 'a * 'a var -> 'a var

  (* `pow (a, b)` computes `a^b` with NumPy broadcasting. *)
  val pow : 'a var * 'a var -> 'a var

  (* `clip {min, max} a` clamps elements of `a` to `[min, max]`. *)
  val clip : {min : 'a option, max : 'a option} -> 'a var -> 'a var

  (* `maximum (a, b)` computes elementwise maximum with broadcasting and 0.5 tie split. *)
  val maximum : 'a var * 'a var -> 'a var

  (* `minimum (a, b)` computes elementwise minimum with broadcasting and 0.5 tie split. *)
  val minimum : 'a var * 'a var -> 'a var

  (* `whereOp (cond, a, b)` selects `a` where `cond` is `true`, else `b`. *)
  val whereOp : Tensor.mask * 'a var * 'a var -> 'a var

  (* ---- Complex Wirtinger Primitives ---- *)

  (* `conj z` computes the complex conjugate of `z` (identity on real variables). *)
  val conj : 'a var -> 'a var

  (* `realPartC128 z` extracts the real part of `c128` variable `z` as `f64`. *)
  val realPartC128 : c128 -> f64

  (* `realPartC64 z` extracts the real part of `c64` variable `z` as `f32`. *)
  val realPartC64 : c64 -> f32

  (* `imagPartC128 z` extracts the imaginary part of `c128` variable `z` as `f64`. *)
  val imagPartC128 : c128 -> f64

  (* `imagPartC64 z` extracts the imaginary part of `c64` variable `z` as `f32`. *)
  val imagPartC64 : c64 -> f32

  (* `makeComplex128 (re, im)` combines broadcast `f64` parts into a `c128` variable. *)
  val makeComplex128 : f64 * f64 -> c128

  (* `makeComplex64 (re, im)` combines broadcast `f32` parts into a `c64` variable. *)
  val makeComplex64 : f32 * f32 -> c64

  (* `absC128 z` computes elementwise complex modulus `|z|` of `c128` as `f64`. *)
  val absC128 : c128 -> f64

  (* `absSqC128 z` computes elementwise squared modulus `|z|^2` of `c128` as `f64`. *)
  val absSqC128 : c128 -> f64

  (* `angleC128 z` computes elementwise phase angle `atan2(im, re)` of `c128` as `f64`. *)
  val angleC128 : c128 -> f64

  (* `absC64 z` computes elementwise complex modulus `|z|` of `c64` as `f32`. *)
  val absC64 : c64 -> f32

  (* `absSqC64 z` computes elementwise squared modulus `|z|^2` of `c64` as `f32`. *)
  val absSqC64 : c64 -> f32

  (* `angleC64 z` computes elementwise phase angle `atan2(im, re)` of `c64` as `f32`. *)
  val angleC64 : c64 -> f32

  (* ---- Elementary Transcendentals & Activations ---- *)

  (* `exp a` computes elementwise `exp(a)`. *)
  val exp : 'a var -> 'a var

  (* `expm1 a` computes elementwise `exp(a) - 1`. *)
  val expm1 : 'a var -> 'a var

  (* `ln a` computes elementwise natural logarithm `ln(a)`. *)
  val ln : 'a var -> 'a var

  (* `log1p a` computes elementwise `ln(1 + a)`. *)
  val log1p : 'a var -> 'a var

  (* `sqrt a` computes elementwise principal square root. *)
  val sqrt : 'a var -> 'a var

  (* `sin a` computes elementwise sine. *)
  val sin : 'a var -> 'a var

  (* `cos a` computes elementwise cosine. *)
  val cos : 'a var -> 'a var

  (* `tan a` computes elementwise tangent. *)
  val tan : 'a var -> 'a var

  (* `tanh a` computes elementwise hyperbolic tangent. *)
  val tanh : 'a var -> 'a var

  (* `sinh a` computes elementwise hyperbolic sine. *)
  val sinh : 'a var -> 'a var

  (* `cosh a` computes elementwise hyperbolic cosine. *)
  val cosh : 'a var -> 'a var

  (* `erf a` computes elementwise Gauss error function using `Special.erf`. *)
  val erf : 'a var -> 'a var

  (* `erfc a` computes elementwise complementary error function `1 - erf(a)` using `Special.erfc`. *)
  val erfc : 'a var -> 'a var

  (* `lgamma a` computes elementwise log-gamma `ln |Gamma(a)|` using `Special.lgamma`. *)
  val lgamma : 'a var -> 'a var

  (* `digamma a` computes elementwise digamma `psi(a)` using `Special.digamma`. *)
  val digamma : 'a var -> 'a var

  (* `lbeta (a, b)` computes elementwise log-beta `ln B(a, b)` with NumPy broadcasting. *)
  val lbeta : 'a var * 'a var -> 'a var

  (* `logit a` computes elementwise log-odds `ln(a / (1 - a))` using `Special.logit`. *)
  val logit : 'a var -> 'a var

  (* `logNdtr a` computes elementwise log standard normal CDF `ln Phi(a)` using `Special.logNdtr`. *)
  val logNdtr : 'a var -> 'a var

  (* `sigmoid a` computes elementwise logistic sigmoid `1 / (1 + exp(-a))`. *)
  val sigmoid : 'a var -> 'a var

  (* `softplus a` computes elementwise `ln(1 + exp(a))`. *)
  val softplus : 'a var -> 'a var

  (* `relu a` computes elementwise rectified linear unit `max(0, a)`. *)
  val relu : 'a var -> 'a var

  (* `gelu a` computes exact Gaussian Error Linear Unit `a * Phi(a)`. *)
  val gelu : 'a var -> 'a var

  (* `silu a` computes elementwise Swish/SiLU `a * sigmoid(a)`. *)
  val silu : 'a var -> 'a var

  (* `logsumexp opts a` computes overflow-safe `ln(sum(exp(a)))` along `opts`. *)
  val logsumexp : {axes : int list option, keepdims : bool} -> 'a var -> 'a var

  (* `softmax opts a` computes normalized exponential probabilities along `axis`. *)
  val softmax : {axis : int} -> 'a var -> 'a var

  (* `logSoftmax opts a` computes `a - logsumexp(a)` along `axis`. *)
  val logSoftmax : {axis : int} -> 'a var -> 'a var

  (* ---- Differentiable Reductions ---- *)

  (* `sum opts a` sums elements of `a` along `opts`. *)
  val sum : Tensor.reduce_opts -> 'a var -> 'a var

  (* `mean opts a` computes arithmetic mean of `a` along `opts`. *)
  val mean : Tensor.reduce_opts -> 'a var -> 'a var

  (* `variance opts a` computes variance of `a` along `opts` with `ddof`. *)
  val variance : {axes : int list option, keepdims : bool, ddof : int} -> 'a var -> 'a var

  (* `std opts a` computes standard deviation of `a` along `opts` with `ddof`. *)
  val std : {axes : int list option, keepdims : bool, ddof : int} -> 'a var -> 'a var

  (* `norm opts a` computes vector or Frobenius norm of `a` along `opts`. *)
  val norm : {kind : Tensor.norm_kind, axes : int list option, keepdims : bool} -> 'a var -> 'a var

  (* `max opts a` computes slice-wise maximum of `a` with tie-splitting subgradients. *)
  val max : Tensor.reduce_opts -> 'a var -> 'a var

  (* `min opts a` computes slice-wise minimum of `a` with tie-splitting subgradients. *)
  val min : Tensor.reduce_opts -> 'a var -> 'a var

  (* ---- Linear Algebra & Tensor Contractions ---- *)

  (* `matmul (a, b)` computes batched matrix multiplication via `Blas.matmul`. *)
  val matmul : 'a var * 'a var -> 'a var

  (* `bmm (a, b)` computes 3-D batched matrix multiplication via `Blas.bmm`. *)
  val bmm : 'a var * 'a var -> 'a var

  (* `gemm args` computes `alpha * op(A) * op(B) + beta * C` via `Blas.gemm`. *)
  val gemm :
    {transA : Blas.trans, transB : Blas.trans, alpha : 'a,
     a : 'a var, b : 'a var, beta : 'a, c : 'a var option} -> 'a var

  (* `einsum (expr, xs)` contracts variables `xs` according to `expr`. *)
  val einsum : string * 'a var list -> 'a var

  (* ---- Shape, Indexing, Casting & Convolution Patching ---- *)

  (* `reshape (a, shape)` reshapes `a` to `shape` (supporting one `~1` axis). *)
  val reshape : 'a var * int list -> 'a var

  (* `transpose a` reverses all axes of `a`. *)
  val transpose : 'a var -> 'a var

  (* `transpose2d a` swaps the last two axes of `a`. *)
  val transpose2d : 'a var -> 'a var

  (* `permute (a, axes)` reorders the axes of `a` according to `axes`. *)
  val permute : 'a var * int list -> 'a var

  (* `squeeze (a, axesOpt)` drops size-1 axes of `a`. *)
  val squeeze : 'a var * int list option -> 'a var

  (* `unsqueeze (a, axis)` inserts a size-1 axis at `axis`. *)
  val unsqueeze : 'a var * int -> 'a var

  (* `broadcastTo (a, shape)` broadcasts `a` to `shape`. *)
  val broadcastTo : 'a var * int list -> 'a var

  (* `slice (a, items)` takes a strided slice of `a` according to `items`. *)
  val slice : 'a var * Tensor.slice_item list -> 'a var

  (* `flip (a, axes)` reverses elements of `a` along `axes`. *)
  val flip : 'a var * int list -> 'a var

  (* `concat {axis} xs` concatenates variables `xs` along `axis`. *)
  val concat : {axis : int} -> 'a var list -> 'a var

  (* `stack {axis} xs` stacks equal-shape variables `xs` along new `axis`. *)
  val stack : {axis : int} -> 'a var list -> 'a var

  (* `split {axis, sizes} a` splits `a` into chunks of `sizes` along `axis`. *)
  val split : {axis : int, sizes : int list} -> 'a var -> 'a var list

  (* `chunk {axis, chunks} a` splits `a` into up to `chunks` pieces along `axis`. *)
  val chunk : {axis : int, chunks : int} -> 'a var -> 'a var list

  (* `padConstant {widths, value} a` pads `a` with constant `value`. *)
  val padConstant : {widths : (int * int) list, value : 'a} -> 'a var -> 'a var

  (* `gather {axis} (a, indices)` gathers elements along `axis` at `indices`. *)
  val gather : {axis : int} -> 'a var * Tensor.i64 -> 'a var

  (* `indexSelect {axis} (a, indices)` selects slices along `axis` at `indices`. *)
  val indexSelect : {axis : int} -> 'a var * int vector -> 'a var

  (* `scatterAdd {axis} {dst, index, src}` adds `src` into `dst` at `index` along `axis`. *)
  val scatterAdd : {axis : int} -> {dst : 'a var, index : Tensor.i64, src : 'a var} -> 'a var

  (* `triu (a, k)` zeros elements below the `k`-th diagonal of the last two axes. *)
  val triu : 'a var * int -> 'a var

  (* `tril (a, k)` zeros elements above the `k`-th diagonal of the last two axes. *)
  val tril : 'a var * int -> 'a var

  (* `cast dt a` converts `a` to target dtype `dt`. *)
  val cast : 'b TensorDtype.dtype -> 'a var -> 'b var

  (* `im2col1d params a` unfolds 1-D convolution patches from `a`. *)
  val im2col1d : {kernel : int, stride : int, padding : int, dilation : int} -> 'a var -> 'a var

  (* `im2col params a` unfolds 2-D convolution patches from `a`. *)
  val im2col : {kernel : int * int, stride : int * int, padding : int * int, dilation : int * int} -> 'a var -> 'a var

  (* `im2col3d params a` unfolds 3-D convolution patches from `a`. *)
  val im2col3d : {kernel : int * int * int, stride : int * int * int, padding : int * int * int, dilation : int * int * int} -> 'a var -> 'a var

  (* `col2im1d params col` folds 1-D patch columns back into a signal tensor. *)
  val col2im1d : {outputLen : int, kernel : int, stride : int, padding : int, dilation : int} -> 'a var -> 'a var

  (* `col2im params col` folds 2-D patch columns back into an image tensor. *)
  val col2im : {outputSize : int * int, kernel : int * int, stride : int * int, padding : int * int, dilation : int * int} -> 'a var -> 'a var

  (* `col2im3d params col` folds 3-D patch columns back into a volume tensor. *)
  val col2im3d : {outputSize : int * int * int, kernel : int * int * int, stride : int * int * int, padding : int * int * int, dilation : int * int * int} -> 'a var -> 'a var
end
