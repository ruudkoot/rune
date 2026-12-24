(* Unsymmetric sparse LU factorization combining Gilbert-Peierls left-looking
   sparse LU with partial threshold pivoting and KLU-style BTF block-triangular
   decomposition, optional MC64/Ruiz equilibration, symbolic/numeric reuse,
   iterative refinement, and Hager-Higham 1-norm condition estimation.

   External equivalents: SciPy scipy.sparse.linalg.splu (SuperLU), SuiteSparse
   UMFPACK and KLU, R Matrix::lu, Julia SuiteSparse.UMFPACK.lu and KLU.jl,
   Eigen SparseLU.

   Area: Mathematics, time, and finance *)
signature SPARSE_LU =
sig
  (* Symbolic LU analysis preserving sparsity pattern, BTF blocks, and column orderings. *)
  type 'a symbolic

  (* Numeric sparse LU factorization supporting forward, transpose, and adjoint solves. *)
  type 'a factor

  (* Configuration options controlling ordering, BTF, scaling, pivoting, refinement, and limits. *)
  type options = {
    ordering : SparseOrder.ordering, (* Fill-reducing column ordering applied to blocks. *)
    btf : bool,                      (* Enable Dulmage-Mendelsohn KLU block-triangular decomposition. *)
    equilibrate : bool,              (* Enable MC64/Ruiz row and column equilibration before factoring. *)
    pivTol : real,                   (* Partial threshold pivoting factor in `[0.0, 1.0]`. *)
    refineSteps : int,               (* Number of iterative refinement steps per solve. *)
    limits : SparseError.limits      (* Resource and factor fill-in limits. *)
  }

  (* Default options: `Colamd`, `btf = true`, `equilibrate = true`, `pivTol = 0.1`, `refineSteps = 1`. *)
  val defaultOptions : options

  (* `analyze opts a` performs symbolic LU analysis of square matrix `a`.

     Validates finite values and computes BTF blocks and fill-reducing orderings
     for `F64`, `F32`, `C128`, and `C64` matrices.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `InvalidOption`, `NonFiniteInput`, or `LimitExceeded`). *)
  val analyze : options -> 'a SparseMat.t -> 'a symbolic

  (* `factorize (sym, a)` computes the numeric sparse LU factorization using symbolic analysis `sym`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `PatternMismatch`, `NonFiniteInput`, `SingularMatrix`, or `FillLimitExceeded`). *)
  val factorize : 'a symbolic * 'a SparseMat.t -> 'a factor

  (* `refactor (fac, a)` updates the numeric LU factorization for a matrix `a` sharing `fac`'s pattern.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `PatternMismatch`, `NonFiniteInput`, `SingularMatrix`, or `FillLimitExceeded`). *)
  val refactor : 'a factor * 'a SparseMat.t -> 'a factor

  (* `solveVec (fac, b)` solves `A x = b` for 1-D right-hand side vector `b`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val solveVec : 'a factor * 'a Tensor.t -> 'a Tensor.t

  (* `solveDense (fac, b)` solves `A X = B` for 2-D multi-RHS dense matrix `B`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val solveDense : 'a factor * 'a Tensor.t -> 'a Tensor.t

  (* `solve opts (a, b)` analyzes, factorizes, and solves `A x = b` for 1-D or 2-D `b`.

     Raises: `SparseError.SparseError` on invalid options, pattern, singularity, fill limit, or dimensions. *)
  val solve : options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `solveT (fac, b)` solves transposed system `A^T x = b` for 1-D or 2-D `b`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val solveT : 'a factor * 'a Tensor.t -> 'a Tensor.t

  (* `solveH (fac, b)` solves conjugate-transposed system `A^H x = b` for 1-D or 2-D `b`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val solveH : 'a factor * 'a Tensor.t -> 'a Tensor.t

  (* `nnzFactor fac` returns `{l, u}` nonzeros across all factored `L` and `U` blocks. *)
  val nnzFactor : 'a factor -> {l : int, u : int}

  (* `btfBlocks fac` returns the number of Dulmage-Mendelsohn BTF diagonal blocks (`1` if `btf = false`). *)
  val btfBlocks : 'a factor -> int

  (* `slogdet fac` returns overflow-safe `{sign, logabsdet}` of `det(A)`. *)
  val slogdet : 'a factor -> {sign : 'a, logabsdet : real}

  (* `condest (fac, a)` estimates the 1-norm condition number `kappa_1(A)` via `LinearOp.onenormest`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val condest : 'a factor * 'a SparseMat.t -> real
end
