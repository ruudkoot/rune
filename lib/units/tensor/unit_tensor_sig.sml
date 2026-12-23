(* Unit-checked N-dimensional tensors pairing a single `Unit.t` with any
   `lib/tensor` unboxed or exact `'a Tensor.t`, enforcing dimensional safety
   across broadcasting, contractions (`matmul`, `dot`, `einsum`), reductions,
   and BLAS/LAPACK solvers.

   Area: Science and engineering *)
signature UNIT_TENSOR =
sig
  (* Immutable N-dimensional tensor paired with a physical `Unit.t`. *)
  type 'a t

  (* 64-bit IEEE binary64 unit tensor. *)
  type f64 = real t

  (* 32-bit IEEE binary32 unit tensor. *)
  type f32 = Real32.real t

  (* 128-bit complex unit tensor. *)
  type c128 = TensorDtype.complex128 t

  (* Exact rational unit tensor. *)
  type q_t = Rational.t t

  (* ---- Construction & Inspection ---- *)

  (* `make (tensor, u)` tags `tensor` with linear unit `u`; raises `UnitError.Error` (`AffineScaleError`) on affine units. *)
  val make : 'a Tensor.t * Unit.t -> 'a t

  (* `fromScalar q` wraps scalar `Quantity.t` as a rank-0 `f64` unit tensor. *)
  val fromScalar : Quantity.t -> f64

  (* `fromQuantityVec v` converts a 1D `QuantityVec.t` into a rank-1 `f64` unit tensor. *)
  val fromQuantityVec : QuantityVec.t -> f64

  (* `toQuantityVec t` converts a rank-1 `f64` unit tensor into a `QuantityVec.t`. *)
  val toQuantityVec : f64 -> QuantityVec.t

  (* `values t` extracts the underlying raw `'a Tensor.t` in `unit t`. *)
  val values : 'a t -> 'a Tensor.t

  (* `unit t` returns the `Unit.t` of `t`. *)
  val unit : 'a t -> Unit.t

  (* `dimension t` returns `Unit.dimension (unit t)`. *)
  val dimension : 'a t -> Dimension.t

  (* `shape t` returns the shape of `t`. *)
  val shape : 'a t -> int list

  (* `rank t` returns the rank (number of axes) of `t`. *)
  val rank : 'a t -> int

  (* `size t` returns the total element count of `t`. *)
  val size : 'a t -> int

  (* ---- Conversions & Shape Views ---- *)

  (* `convert (t, dst)` converts `f64` unit tensor `t` into unit `dst` in one O(1) unit check. *)
  val convert : f64 * Unit.t -> f64

  (* `convertWith policy (t, dst)` converts `t` into `dst` under `policy`. *)
  val convertWith : UnitConvert.policy -> f64 * Unit.t -> f64

  (* `convertF32 (t, dst)` converts `f32` unit tensor `t` into `dst`. *)
  val convertF32 : f32 * Unit.t -> f32

  (* `convertExact (t, dst)` converts exact rational `q_t` tensor `t` into `dst`; raises `NonExactConversion` if irrational/empirical. *)
  val convertExact : q_t * Unit.t -> q_t

  (* `toBase (reg, t)` converts `t` into coherent base units of `reg`. *)
  val toBase : UnitRegistry.t * f64 -> f64

  (* `reshape (shape, t)` returns a reshaped view preserving `unit t`. *)
  val reshape : int list * 'a t -> 'a t

  (* `transpose t` transposes the axes of `t` preserving `unit t`. *)
  val transpose : 'a t -> 'a t

  (* `slice (items, t)` extracts a strided sub-tensor view preserving `unit t`. *)
  val slice : Tensor.slice_item list * 'a t -> 'a t

  (* ---- Broadcasted Elementwise Arithmetic & Elementary Functions ---- *)

  (* `add (a, b)` converts `b` to `unit a` and performs broadcasted elementwise addition. *)
  val add : f64 * f64 -> f64

  (* `sub (a, b)` converts `b` to `unit a` and performs broadcasted elementwise subtraction. *)
  val sub : f64 * f64 -> f64

  (* `mul (a, b)` performs broadcasted elementwise multiplication with unit `Unit.mul (unit a, unit b)`. *)
  val mul : f64 * f64 -> f64

  (* `divOp (a, b)` performs broadcasted elementwise division with unit `Unit.divOp (unit a, unit b)`. *)
  val divOp : f64 * f64 -> f64

  (* `scale (k, t)` multiplies every element of `t` by dimensionless scalar `k`. *)
  val scale : real * f64 -> f64

  (* `neg t` negates `t`. *)
  val neg : f64 -> f64

  (* `abs t` takes elementwise absolute value preserving `unit t`. *)
  val abs : f64 -> f64

  (* `pow (t, n)` raises `t` elementwise to integer power `n`. *)
  val pow : f64 * int -> f64

  (* `powRat (t, q)` raises `t` elementwise to rational power `q`. *)
  val powRat : f64 * Rational.t -> f64

  (* `sqrt t` computes elementwise square root halving unit exponents. *)
  val sqrt : f64 -> f64

  (* `sin t` computes elementwise `sin` verifying `unit t` is `KindAngle` or `KindPlain` dimensionless. *)
  val sin : f64 -> f64

  (* `cos t` computes elementwise `cos` on an angular or plain dimensionless unit tensor. *)
  val cos : f64 -> f64

  (* `exp t` computes elementwise `exp` on a plain dimensionless unit tensor. *)
  val exp : f64 -> f64

  (* `ln t` computes elementwise `ln` on a plain dimensionless unit tensor. *)
  val ln : f64 -> f64

  (* ---- Linear Algebra, Contractions & Reductions ---- *)

  (* `matmul (a, b)` computes matrix product `A * B` with unit `Unit.mul (unit a, unit b)`. *)
  val matmul : f64 * f64 -> f64

  (* `dot (a, b)` computes inner product with unit `Unit.mul (unit a, unit b)`. *)
  val dot : f64 * f64 -> Quantity.t

  (* `einsum (spec, inputs)` evaluates Einstein summation multiplying the units of all `inputs`. *)
  val einsum : string * f64 list -> f64

  (* `sum t` sums all elements of `t` returning a scalar `Quantity.t` in `unit t`. *)
  val sum : f64 -> Quantity.t

  (* `mean t` averages all elements of `t` returning a scalar `Quantity.t` in `unit t`. *)
  val mean : f64 -> Quantity.t

  (* `norm (kind, t)` computes tensor norm `kind` returning a scalar `Quantity.t` in `unit t`. *)
  val norm : Tensor.norm_kind * f64 -> Quantity.t

  (* `solve (a, b)` solves linear system `A * X = B` returning `X` in unit `Unit.divOp (unit b, unit a)`. *)
  val solve : f64 * f64 -> f64

  (* `det a` computes determinant of square `n x n` matrix `a` with unit `Unit.pow (unit a, n)`. *)
  val det : f64 -> Quantity.t

  (* `symEigen a` computes symmetric eigendecomposition returning eigenvalues in `unit a` and dimensionless eigenvectors. *)
  val symEigen : f64 -> {values : f64, vectors : Tensor.f64}
end
