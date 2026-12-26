(* Differentiable unconstrained-to-constrained bijectors with exact log-abs-det
   Jacobians over `Tensor.f64` and `Autograd.f64`.

   Area: Numerical computing and statistics *)
signature BIJECTOR =
sig
  (* Composable differentiable bijection between `R^d` and a constrained domain. *)
  type t

  (* ---- Primitive & Multivariate Bijectors ---- *)

  (* `identity d` constructs the identity bijection on `R^d`.

     Raises: `StatsError.Error` if `d < 1`.

     Example: `unconstrainedDim (identity 3) = 3` *)
  val identity : int -> t

  (* `exp d` maps `R^d` onto `(0, +inf)^d` via elementwise `exp`.

     Raises: `StatsError.Error` if `d < 1`.

     Example: `Real.abs (logAbsDetJacobian (exp 2) (Tensor.fromList TensorDtype.f64 ([2], [1.0, 2.0])) - 3.0) < 1.0e~14` *)
  val exp : int -> t

  (* `lowerBounded (lo, d)` maps `R^d` onto `(lo, +inf)^d` via `lo + exp(u)`.

     Raises: `StatsError.Error` if `lo` is non-finite or `d < 1`. *)
  val lowerBounded : real * int -> t

  (* `upperBounded (hi, d)` maps `R^d` onto `(-inf, hi)^d` via `hi - exp(u)`.

     Raises: `StatsError.Error` if `hi` is non-finite or `d < 1`. *)
  val upperBounded : real * int -> t

  (* `interval (lo, hi, d)` maps `R^d` onto `(lo, hi)^d` via scaled logistic sigmoid.

     Raises: `StatsError.Error` if `lo >= hi`, bounds are non-finite, or `d < 1`. *)
  val interval : real * real * int -> t

  (* `stickBreaking k` maps `R^(k - 1)` onto the `k`-simplex using Stan's stick-breaking transform.

     Raises: `StatsError.Error` if `k < 2`.

     Example: `constrainedShape (stickBreaking 4) = [4] andalso unconstrainedDim (stickBreaking 4) = 3` *)
  val stickBreaking : int -> t

  (* `ordered k` maps `R^k` onto strictly increasing vectors `x_0 < ... < x_{k-1}`.

     Raises: `StatsError.Error` if `k < 1`. *)
  val ordered : int -> t

  (* `positiveOrdered k` maps `R^k` onto positive increasing vectors `0 < x_0 < ... < x_{k-1}`.

     Raises: `StatsError.Error` if `k < 1`. *)
  val positiveOrdered : int -> t

  (* `unitVector k` maps `R^k` onto the unit sphere `S^(k - 1)` with Stan's radial Jacobian `-0.5 * ||u||^2`.

     Raises: `StatsError.Error` if `k < 2`. *)
  val unitVector : int -> t

  (* `corrCholesky k` maps `R^(k*(k-1)/2)` onto `k x k` lower-triangular correlation Cholesky factors.

     Raises: `StatsError.Error` if `k < 2`.

     Example: `unconstrainedDim (corrCholesky 3) = 3 andalso constrainedShape (corrCholesky 3) = [3, 3]` *)
  val corrCholesky : int -> t

  (* `choleskyCov k` maps `R^(k*(k+1)/2)` onto `k x k` lower-triangular covariance Cholesky factors.

     Applies `exp` on the diagonal and identity strictly below the diagonal.

     Raises: `StatsError.Error` if `k < 1`.

     Example: `unconstrainedDim (choleskyCov 3) = 6 andalso constrainedShape (choleskyCov 3) = [3, 3]` *)
  val choleskyCov : int -> t

  (* `affine {shift, scale}` maps `u` to `shift + scale * u` on `R^d`.

     Raises: `StatsError.Error` if shapes mismatch, entries are non-finite, or any scale is zero. *)
  val affine : {shift : Tensor.f64, scale : Tensor.f64} -> t

  (* `compose (outer, inner)` applies `inner` followed by `outer`.

     Raises: `StatsError.Error` if `constrainedShape inner <> [unconstrainedDim outer]`. *)
  val compose : t * t -> t

  (* `block named` combines named bijectors in parallel into a single flat vector bijection.

     Raises: `StatsError.Error` if `named` is empty or contains empty or duplicate names. *)
  val block : (string * t) list -> t

  (* ---- Queries & Transformations ---- *)

  (* `unconstrainedDim b` returns the expected unconstrained vector length of `b`. *)
  val unconstrainedDim : t -> int

  (* `constrainedShape b` returns the constrained tensor shape produced by `b`. *)
  val constrainedShape : t -> int list

  (* `forward b u` maps unconstrained `[d]` tensor `u` to the constrained domain of `b`.

     Raises: `StatsError.Error` on shape mismatch, non-finite input, or domain violation. *)
  val forward : t -> Tensor.f64 -> Tensor.f64

  (* `inverse b x` maps constrained tensor `x` back to the unconstrained space of `b`.

     Raises: `StatsError.Error` on shape mismatch, non-finite input, or constrained support violation. *)
  val inverse : t -> Tensor.f64 -> Tensor.f64

  (* `logAbsDetJacobian b u` computes `ln |det J_b(u)|` at unconstrained tensor `u`.

     Raises: `StatsError.Error` on shape mismatch or non-finite input. *)
  val logAbsDetJacobian : t -> Tensor.f64 -> real

  (* `forwardVar b u` computes the differentiable forward map `b(u)` over `Autograd.f64`.

     Raises: `StatsError.Error` on shape mismatch or non-finite input. *)
  val forwardVar : t -> Autograd.f64 -> Autograd.f64

  (* `logAbsDetJacobianVar b u` computes differentiable `ln |det J_b(u)|` over `Autograd.f64`.

     Raises: `StatsError.Error` on shape mismatch or non-finite input. *)
  val logAbsDetJacobianVar : t -> Autograd.f64 -> Autograd.f64
end
