(* Sparse symmetric and Hermitian indefinite LDL^T / LDL^H factorization
   (`P A P^H = L D L^H`) with Davis 1x1 and Sparse Bunch-Kaufman / Duff-Reid
   1x1 and 2x2 pivoting, exact Sylvester inertia, overflow-safe `slogdet`,
   symbolic/numeric split, and optional iterative refinement.

   External equivalents: SuiteSparse `LDL`, HSL `MA57`, `QDLDL`, `SPRAL`,
   SciPy linalg.ldl, R Matrix BunchKaufman, Julia LDLFactorizations.

   Area: Mathematics, time, and finance *)
signature SPARSE_LDLT =
sig
  (* Pivoting mode for sparse symmetric/Hermitian LDL^T / LDL^H factorization. *)
  datatype mode =
      LdltSimple      (* Davis 1x1 simplicial LDL^H without dynamic 2x2 pivoting. *)
    | LdltIndefinite  (* Sparse Bunch-Kaufman 1x1 and 2x2 pivoting for indefinite systems. *)

  (* Exact Sylvester inertia counts of the block-diagonal factor `D`. *)
  type inertia = {
    pos : int,   (* Number of positive eigenvalues of `A`. *)
    zero : int,  (* Number of zero eigenvalues of `A`. *)
    neg : int    (* Number of negative eigenvalues of `A`. *)
  }

  (* Opaque symbolic analysis handle reusable across numeric factorizations with identical pattern. *)
  type 'a symbolic

  (* Opaque numeric `L D L^H` factorization handle for `'a SparseMat.t`. *)
  type 'a factor

  (* Configuration options for sparse `L D L^H` analysis, factorization, and refinement. *)
  type options = {
    mode : mode,                      (* Pivoting strategy (`LdltSimple` or `LdltIndefinite`). *)
    ordering : SparseOrder.ordering,  (* Fill-reducing permutation ordering (`Amd` recommended). *)
    pivTol : real,                    (* Bunch-Kaufman pivot threshold in `[0.0, 1.0]`. *)
    refineSteps : int,                (* Number of iterative refinement sweeps after solve (`>= 0`). *)
    limits : SparseError.limits       (* Resource and fill-in limits (`maxFactorNnz`, etc.). *)
  }

  (* Default options using `LdltIndefinite`, `Amd` ordering, and threshold `(1 + sqrt 17) / 8`. *)
  val defaultOptions : options

  (* `analyze opts a` performs symbolic ordering, elimination-tree, and fill analysis for `a`.

     Validates dtype (`F64`, `F32`, `C128`, `C64`), squareness, finiteness,
     symmetry/Hermiticity, and `maxFactorNnz` in `limits`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `InvalidOption`, `NotSquare`, `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, or `FillLimitExceeded`). *)
  val analyze : options -> 'a SparseMat.t -> 'a symbolic

  (* `factorize (sym, a)` computes the numeric `L D L^H` factorization reusing `sym`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, `PatternMismatch`, `SingularMatrix`, or `FillLimitExceeded`). *)
  val factorize : 'a symbolic * 'a SparseMat.t -> 'a factor

  (* `refactor (f, a)` re-factorizes `a` reusing the symbolic structure and options of `f`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, `PatternMismatch`, `SingularMatrix`, or `FillLimitExceeded`). *)
  val refactor : 'a factor * 'a SparseMat.t -> 'a factor

  (* `solveVec (f, b)` solves `A x = b` for a 1-D vector `b` using factor `f`.

     Applies `refineSteps` sweeps of iterative refinement when configured.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val solveVec : 'a factor * 'a Tensor.t -> 'a Tensor.t

  (* `solveDense (f, b)` solves `A X = B` for a 2-D matrix `B` using factor `f`.

     Applies `refineSteps` sweeps of iterative refinement when configured.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val solveDense : 'a factor * 'a Tensor.t -> 'a Tensor.t

  (* `solve opts (a, b)` factorizes `a` and solves `A x = b` or `A X = B` in one call.

     Accepts 1-D `[n]` or 2-D `[n, nrhs]` dense tensor `b`.

     Raises: `SparseError.SparseError` on invalid inputs, non-symmetry, singularity, or fill limits. *)
  val solve : options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `nnzFactor f` returns the total number of stored non-zeros in factors `L` and `D`. *)
  val nnzFactor : 'a factor -> int

  (* `perm f` returns the final fill-reducing and pivoting permutation `P` of `f`. *)
  val perm : 'a factor -> int vector

  (* `inertia f` returns the exact Sylvester inertia `{pos, zero, neg}` of `A`. *)
  val inertia : 'a factor -> inertia

  (* `slogdet f` returns `{sign, logabsdet}` of `det A` without overflow or underflow. *)
  val slogdet : 'a factor -> {sign : 'a, logabsdet : real}
end
