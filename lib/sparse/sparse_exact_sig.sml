(* Exact and algebraic sparse linear algebra over `Rational.t`, prime fields
   GF(p), GF(2), and open `TensorDtype.field` witnesses, including
   Markowitz-pivoted sparse LU/RREF, structured Gaussian elimination, scalar and
   block Wiedemann solvers, and Dixon p-adic lifting.

   External equivalents: SymPy SparseMatrix, LinBox, IML, FLINT, PARI/GP.

   Area: Mathematics, time, and finance *)
signature SPARSE_EXACT =
sig
  (* ---- Exact Field Witnesses ---- *)

  (* `primeField p` returns a cached field-equipped dtype witness for GF(p).

     Validates that `p >= 2` is prime using deterministic Miller-Rabin and
     interns witnesses by `p` so repeated calls share the same `dtype_id`.

     Raises: `SparseError.SparseError` (`InvalidOption`) if `p < 2` or `p` is composite. *)
  val primeField : IntInf.int -> IntInf.int TensorDtype.dtype

  (* Field-equipped dtype witness for the binary Galois field GF(2). *)
  val gf2 : bool TensorDtype.dtype

  (* ---- Markowitz Sparse LU & Direct Exact Solvers ---- *)

  (* Result of a Markowitz-pivoted exact sparse LU factorization `P * A * Q = L * U`. *)
  type 'a lu_result = {
    rowPerm : int vector,  (* Row permutation `P` of length `rows A`. *)
    colPerm : int vector,  (* Column permutation `Q` of length `cols A`. *)
    l : 'a SparseMat.t,    (* Unit lower-triangular CSR factor of shape `(rows A, rows A)`. *)
    u : 'a SparseMat.t,    (* Upper-trapezoidal CSR factor of shape `(rows A, cols A)`. *)
    pivSign : int,         (* Permutation parity `det(P) * det(Q)` in `{1, ~1}`. *)
    rank : int             (* Exact rank of `A`. *)
  }

  (* `markowitzLu a` computes an exact Markowitz-pivoted sparse LU factorization of `a`.

     Uses row and column degree tie-breaking and rational bit-length
     tie-breaking for `Rational.t` entries. Accepts `TensorDtype.bool` as GF(2).

     Raises: `SparseError.SparseError` (`InvalidDtype` or `FillLimitExceeded`). *)
  val markowitzLu : 'a SparseMat.t -> 'a lu_result

  (* `solve (a, b)` solves the square invertible exact sparse system `A * x = b`.

     Accepts 1-D `[n]` or 2-D `[n, k]` right-hand sides `b` over exact fields
     or `TensorDtype.bool` as GF(2).

     Raises: `SparseError.SparseError` (`NotSquare`, `DimensionMismatch`, `InvalidDtype`, or `SingularMatrix`). *)
  val solve : 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `solveAll (a, b)` returns `SOME {particular, nullBasis}` if `A * x = b` is consistent, else `NONE`.

     Supports general rectangular and rank-deficient matrices `a` with 1-D
     right-hand side `b`.

     Raises: `SparseError.SparseError` (`DimensionMismatch`, `InvalidDtype`, or `FillLimitExceeded`). *)
  val solveAll : 'a SparseMat.t * 'a Tensor.t -> {particular : 'a Tensor.t, nullBasis : 'a Tensor.t list} option

  (* `rank a` returns the exact rank of sparse matrix `a`.

     Raises: `SparseError.SparseError` (`InvalidDtype` or `FillLimitExceeded`). *)
  val rank : 'a SparseMat.t -> int

  (* `nullspace a` returns an exact basis of `{x : A * x = 0}` as 1-D `[cols a]` tensors.

     Raises: `SparseError.SparseError` (`InvalidDtype` or `FillLimitExceeded`). *)
  val nullspace : 'a SparseMat.t -> 'a Tensor.t list

  (* `det a` computes the exact determinant of square sparse matrix `a`.

     Raises: `SparseError.SparseError` (`NotSquare`, `InvalidDtype`, or `FillLimitExceeded`). *)
  val det : 'a SparseMat.t -> 'a

  (* ---- Structured Gaussian Elimination & Wiedemann Solvers ---- *)

  (* `structuredGe a` performs fill-bounded structured Gaussian elimination on `a`.

     Eliminates weight-1 and low-degree pivots to produce a smaller active core
     matrix `reduced` together with the eliminated row order `elimOrder`.

     Raises: `SparseError.SparseError` (`InvalidDtype` or `FillLimitExceeded`). *)
  val structuredGe : 'a SparseMat.t -> {reduced : 'a SparseMat.t, elimOrder : int vector}

  (* `wiedemannSolve {seed} (a, b)` solves square invertible `A * x = b` via scalar Wiedemann.

     Uses Berlekamp-Massey minimal polynomial recovery and exact verification.

     Raises: `SparseError.SparseError` (`NotSquare`, `DimensionMismatch`, `InvalidDtype`, or `SingularMatrix`). *)
  val wiedemannSolve : {seed : Word64.word} -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `wiedemannNullspace {maxBasis, seed} a` finds up to `maxBasis` nullspace vectors via scalar Wiedemann.

     Raises: `SparseError.SparseError` (`InvalidOption`, `InvalidDtype`, or `FillLimitExceeded`). *)
  val wiedemannNullspace : {maxBasis : int, seed : Word64.word} -> 'a SparseMat.t -> 'a Tensor.t list

  (* `blockWiedemannNullspace {blockSize, maxBasis, seed} a` computes nullspace vectors via Block Wiedemann.

     Uses matrix Berlekamp-Massey (sigma-basis) recovery with block width `blockSize`.

     Raises: `SparseError.SparseError` (`InvalidOption` or `InvalidDtype`). *)
  val blockWiedemannNullspace : {blockSize : int, maxBasis : int, seed : Word64.word} -> 'a SparseMat.t -> 'a Tensor.t list

  (* `blockWiedemannGf2Nullspace {maxBasis, seed} a` finds GF(2) nullspace vectors using 64-wide bit-packing.

     Accepts both `gf2` and `TensorDtype.bool` matrices and returns standard
     `TensorDtype.bool` `Tensor.mask` vectors.

     Raises: `SparseError.SparseError` (`InvalidOption` or `InvalidDtype`). *)
  val blockWiedemannGf2Nullspace : {maxBasis : int, seed : Word64.word} -> SparseMat.bool_t -> Tensor.mask list

  (* ---- Dixon p-adic Lifting ---- *)

  (* `dixonSolve (a, b)` solves square invertible `A * x = b` over `Rational.t` via Dixon p-adic lifting.

     Clears row denominators, factors mod a word-sized prime `p`, lifts to the
     Hadamard bound, reconstructs rationals, and certifies `A * x = b` exactly.

     Raises: `SparseError.SparseError` (`NotSquare`, `DimensionMismatch`, `InvalidDtype`, or `SingularMatrix`). *)
  val dixonSolve : SparseMat.q_t * Tensor.q_t -> Tensor.q_t

  (* `dixonSolveInt (a, b)` solves square invertible `A * x = b` for `IntInf.int` inputs via Dixon lifting.

     Raises: `SparseError.SparseError` (`NotSquare`, `DimensionMismatch`, `InvalidDtype`, or `SingularMatrix`). *)
  val dixonSolveInt : SparseMat.z_t * Tensor.z_t -> Tensor.q_t
end
