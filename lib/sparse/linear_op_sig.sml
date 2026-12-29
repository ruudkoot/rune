(* Matrix-free algebraic linear operators (`'a LinearOp.t`) unifying sparse
   matrices, dense matrices, diagonal operators, function callbacks, and
   Higham-Tisseur block 1-norm estimation (`onenormest`).

   Equivalents: SciPy `scipy.sparse.linalg.LinearOperator` / `onenormest`,
   Julia `LinearMaps.LinearMap`, Eigen matrix-free wrappers.

   Area: Numerical computing and statistics *)
signature LINEAR_OP =
sig
  (* Matrix-free linear operator acting on `'a Tensor.t` vectors and dense blocks. *)
  type 'a t

  (* `shape m` returns `(rows m, cols m)`. *)
  val shape : 'a t -> int * int

  (* `rows m` returns the number of output rows of `m`. *)
  val rows : 'a t -> int

  (* `cols m` returns the number of input columns of `m`. *)
  val cols : 'a t -> int

  (* `dtype m` returns the scalar `TensorDtype.dtype` witness of `m`. *)
  val dtype : 'a t -> 'a TensorDtype.dtype

  (* `matvec (m, x)` applies `m` to 1-D vector `x` of length `cols m`.

     Raises: `SparseError.Error` (`DimensionMismatch` or `InvalidDtype`). *)
  val matvec : 'a t * 'a Tensor.t -> 'a Tensor.t

  (* `rmatvec (m, y)` applies the adjoint `m^H` (`m^T` for real) to 1-D `y` of length `rows m`.

     Raises: `SparseError.Error` (`DimensionMismatch`, `InvalidDtype`, or `UnsupportedOperation`). *)
  val rmatvec : 'a t * 'a Tensor.t -> 'a Tensor.t

  (* `matmat (m, x)` applies `m` to 2-D `[cols m, k]` matrix `x`.

     Raises: `SparseError.Error` (`DimensionMismatch` or `InvalidDtype`). *)
  val matmat : 'a t * 'a Tensor.t -> 'a Tensor.t

  (* `rmatmat (m, y)` applies the adjoint `m^H` to 2-D `[rows m, k]` matrix `y`.

     Raises: `SparseError.Error` (`DimensionMismatch`, `InvalidDtype`, or `UnsupportedOperation`). *)
  val rmatmat : 'a t * 'a Tensor.t -> 'a Tensor.t

  (* `fromFn dt spec` constructs a matrix-free linear operator from callback functions.

     Raises: `SparseError.Error` if `shape` dimensions are negative or exceed limits. *)
  val fromFn : 'a TensorDtype.dtype -> {
    shape : int * int,
    matvec : 'a Tensor.t -> 'a Tensor.t,
    rmatvec : ('a Tensor.t -> 'a Tensor.t) option,
    matmat : ('a Tensor.t -> 'a Tensor.t) option,
    rmatmat : ('a Tensor.t -> 'a Tensor.t) option
  } -> 'a t

  (* `fromSparse a` wraps sparse matrix `a` as a `'a LinearOp.t`. *)
  val fromSparse : 'a SparseMat.t -> 'a t

  (* `fromDense a` wraps rank-2 dense tensor `a` as a `'a LinearOp.t`.

     Raises: `SparseError.Error` (`DimensionMismatch`) if `a` is not rank-2. *)
  val fromDense : 'a Tensor.t -> 'a t

  (* `fromDiag d` constructs a square diagonal operator from 1-D tensor `d`.

     Raises: `SparseError.Error` (`DimensionMismatch`) if `d` is not rank-1. *)
  val fromDiag : 'a Tensor.t -> 'a t

  (* `identity dt n` constructs the `n x n` identity linear operator of dtype `dt`.

     Raises: `SparseError.Error` (`DimensionMismatch`, `InvalidDtype`, or `LimitExceeded`). *)
  val identity : 'a TensorDtype.dtype -> int -> 'a t

  (* `zero dt (rows, cols)` constructs the `rows x cols` zero linear operator of dtype `dt`.

     Raises: `SparseError.Error` (`DimensionMismatch` or `LimitExceeded`). *)
  val zero : 'a TensorDtype.dtype -> int * int -> 'a t

  (* `add (a, b)` constructs the operator sum `a + b`.

     Raises: `SparseError.Error` (`DimensionMismatch` or `InvalidDtype`). *)
  val add : 'a t * 'a t -> 'a t

  (* `sub (a, b)` constructs the operator difference `a - b`.

     Raises: `SparseError.Error` (`DimensionMismatch` or `InvalidDtype`). *)
  val sub : 'a t * 'a t -> 'a t

  (* `scale (alpha, m)` constructs the scalar-multiplied operator `alpha * m`.

     Raises: `SparseError.Error` (`NonFiniteInput`) if `alpha` is non-finite. *)
  val scale : 'a * 'a t -> 'a t

  (* `neg m` constructs the negated operator `-m`. *)
  val neg : 'a t -> 'a t

  (* `compose (a, b)` constructs the composition `a o b` (`x |-> a (b x)`).

     Raises: `SparseError.Error` (`DimensionMismatch` or `InvalidDtype`). *)
  val compose : 'a t * 'a t -> 'a t

  (* `transpose m` returns the transpose operator `m^T`.

     Raises: `SparseError.Error` (`UnsupportedOperation`) if `m` has no adjoint. *)
  val transpose : 'a t -> 'a t

  (* `adjoint m` returns the conjugate-transpose operator `m^H` (`m^T` on real operators).

     Raises: `SparseError.Error` (`UnsupportedOperation`) if `m` has no adjoint. *)
  val adjoint : 'a t -> 'a t

  (* `pow (m, k)` constructs the `k`-th power `m^k` for square `m` and `k >= 0`.

     Raises: `SparseError.Error` (`NotSquare` or `InvalidOption`). *)
  val pow : 'a t * int -> 'a t

  (* `shift (m, sigma)` constructs the shifted square operator `m - sigma * I`.

     Raises: `SparseError.Error` (`NotSquare`, `InvalidDtype`, or `NonFiniteInput`). *)
  val shift : 'a t * 'a -> 'a t

  (* `normalEq m` constructs the Hermitian normal-equations operator `m^H * m`. *)
  val normalEq : 'a t -> 'a t

  (* `onenormest {t, maxIter, seed} m` estimates `||m||_1` via the Higham-Tisseur block algorithm.

     Raises: `SparseError.Error` (`InvalidOption`, `InvalidDtype`, `NonFiniteInput`, or `UnsupportedOperation`). *)
  val onenormest : {t : int, maxIter : int, seed : Word64.word} -> 'a t -> real
end
