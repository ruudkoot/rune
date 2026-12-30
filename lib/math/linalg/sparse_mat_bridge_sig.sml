(* Interoperability bridge between dense `IntMat`, `RatMat`, and `MatCtx`
   matrices and exact sparse `SparseExactCore.csr` matrices, plus Magma-style
   row-vector sparse matrix helpers.

   Follows Rune's global Magma/GAP row-vector convention: row spaces, left
   kernels (`v * A = 0`), left linear solves (`x * A = b`), row Hermite Normal
   Form, ascending Smith elementary divisors, block diagonal joins, and
   Kronecker products.

   Area: Mathematics

   Equivalents: Magma V2.30 `H28` (`SparseMatrix`, `Matrix`, `Density`,
   `DiagonalJoin`, `KroneckerProduct`, `VerticalJoin`, `HorizontalJoin`,
   `Submatrix`, `EchelonForm`, `Rank`, `NullspaceMatrix`, `RowSpace`,
   `Solution`, `HermiteForm`, `SmithForm`, `ElementaryDivisors`,
   `ModularSolution`). *)
signature SPARSE_MAT_BRIDGE =
sig
  (* ---- Dense / sparse lossless conversions ---- *)

  (* `intMatToCsr m` converts dense integer matrix `m` losslessly into a canonical CSR matrix.

     Equivalents: Magma V2.30 `SparseMatrix`. *)
  val intMatToCsr : IntMat.t -> IntInf.int SparseExactCore.csr

  (* `csrToIntMat m` converts sparse integer matrix `m` into a dense `IntMat.t`.

     Raises: `MathError.Error` with `Budget` if matrix dimensions exceed `MathBudget.default`.

     Equivalents: Magma V2.30 `Matrix`. *)
  val csrToIntMat : IntInf.int SparseExactCore.csr -> IntMat.t

  (* `ratMatToCsr m` converts dense rational matrix `m` losslessly into a canonical CSR matrix.

     Equivalents: Magma V2.30 `SparseMatrix`. *)
  val ratMatToCsr : RatMat.t -> Rational.t SparseExactCore.csr

  (* `csrToRatMat m` converts sparse rational matrix `m` into a dense `RatMat.t`.

     Raises: `MathError.Error` with `Budget` if matrix dimensions exceed `MathBudget.default`.

     Equivalents: Magma V2.30 `Matrix`. *)
  val csrToRatMat : Rational.t SparseExactCore.csr -> RatMat.t

  (* `matCtxToCsr ctx m` converts dense `'a MatCtx.mat` `m` over `ctx` into a CSR matrix.

     Raises: `MathError.Error` with `DimensionMismatch` on ragged rows.

     Equivalents: Magma V2.30 `SparseMatrix`. *)
  val matCtxToCsr : 'a RingCtx.ring_ctx -> 'a MatCtx.mat -> 'a SparseExactCore.csr

  (* `matCtxToCsrDims ctx (r, c, m)` converts an `r`-by-`c` dense `'a MatCtx.mat` (preserving `0`-row dimensions) into CSR.

     Raises: `MathError.Error` with `DimensionMismatch` if `m` does not match `(r, c)`. *)
  val matCtxToCsrDims : 'a RingCtx.ring_ctx -> int * int * 'a MatCtx.mat -> 'a SparseExactCore.csr

  (* `csrToMatCtx ctx m` converts CSR matrix `m` over `ctx` into a dense `'a MatCtx.mat`.

     Raises: `MathError.Error` with `Budget` if matrix dimensions exceed `MathBudget.default`.

     Equivalents: Magma V2.30 `Matrix`. *)
  val csrToMatCtx : 'a RingCtx.ring_ctx -> 'a SparseExactCore.csr -> 'a MatCtx.mat

  (* `intCsrToRatCsr m` embeds an integer CSR matrix into a rational CSR matrix. *)
  val intCsrToRatCsr : IntInf.int SparseExactCore.csr -> Rational.t SparseExactCore.csr

  (* `clearDenomCsr m` returns `(intCsr, denom)` with `m = (1/denom) * intCsr` and `denom > 0`. *)
  val clearDenomCsr : Rational.t SparseExactCore.csr -> IntInf.int SparseExactCore.csr * IntInf.int

  (* ---- Structural sparse constructors and combinators ---- *)

  (* `zero ctx (r, c)` constructs the `r`-by-`c` zero CSR matrix over `ctx`.

     Raises: `MathError.Error` with `Domain` if `r < 0` or `c < 0`. *)
  val zero : 'a RingCtx.ring_ctx -> int * int -> 'a SparseExactCore.csr

  (* `identity ctx n` constructs the `n`-by-`n` sparse identity matrix over `ctx`.

     Raises: `MathError.Error` with `Domain` if `n < 0`.

     Equivalents: Magma V2.30 `ScalarMatrix`. *)
  val identity : 'a RingCtx.ring_ctx -> int -> 'a SparseExactCore.csr

  (* `diagonal ctx ds` builds a sparse square diagonal matrix from vector `ds` over `ctx`.

     Equivalents: Magma V2.30 `DiagonalMatrix`. *)
  val diagonal : 'a RingCtx.ring_ctx -> 'a vector -> 'a SparseExactCore.csr

  (* `density m` returns the exact rational fill density `nnz / (rows * cols)` (`0` when empty).

     Equivalents: Magma V2.30 `Density`. *)
  val density : 'a SparseExactCore.csr -> Rational.t

  (* `equal ctx (a, b)` tests exact equality of two CSR matrices over `ctx`. *)
  val equal : 'a RingCtx.ring_ctx -> 'a SparseExactCore.csr * 'a SparseExactCore.csr -> bool

  (* `directSum ctx mats` forms the block-diagonal direct sum of sparse matrices `mats`.

     Equivalents: Magma V2.30 `DiagonalJoin`. *)
  val directSum : 'a RingCtx.ring_ctx -> 'a SparseExactCore.csr list -> 'a SparseExactCore.csr

  (* `kronecker ctx (a, b)` computes the exact sparse Kronecker tensor product `a (x) b`.

     Equivalents: Magma V2.30 `KroneckerProduct`. *)
  val kronecker : 'a RingCtx.ring_ctx -> 'a SparseExactCore.csr * 'a SparseExactCore.csr -> 'a SparseExactCore.csr

  (* `verticalJoin ctx mats` stacks sparse matrices with equal column count vertically.

     Raises: `MathError.Error` with `DimensionMismatch` if column counts differ.

     Equivalents: Magma V2.30 `VerticalJoin`. *)
  val verticalJoin : 'a RingCtx.ring_ctx -> 'a SparseExactCore.csr list -> 'a SparseExactCore.csr

  (* `horizontalJoin ctx mats` concatenates sparse matrices with equal row count horizontally.

     Raises: `MathError.Error` with `DimensionMismatch` if row counts differ.

     Equivalents: Magma V2.30 `HorizontalJoin`. *)
  val horizontalJoin : 'a RingCtx.ring_ctx -> 'a SparseExactCore.csr list -> 'a SparseExactCore.csr

  (* `submatrix ctx (m, spec)` extracts the submatrix starting at `(rowStart, colStart)` of size `(numRows, numCols)`.

     Raises: `MathError.Error` with `Domain` if the slice lies outside `m`.

     Equivalents: Magma V2.30 `Submatrix`. *)
  val submatrix :
      'a RingCtx.ring_ctx
      -> 'a SparseExactCore.csr * {rowStart : int, numRows : int, colStart : int, numCols : int}
      -> 'a SparseExactCore.csr

  (* ---- Exact sparse linear algebra helpers (Magma row convention) ---- *)

  (* `rank bdg ctx a` returns the exact rank of sparse matrix `a` over field `ctx`.

     Equivalents: Magma V2.30 `Rank`. *)
  val rank : SparseExactCore.budget -> 'a RingCtx.field_ctx -> 'a SparseExactCore.csr -> int

  (* `echelonForm bdg ctx a` computes reduced row echelon form `{echelon, pivots, rank}` over field `ctx`.

     Equivalents: Magma V2.30 `EchelonForm`. *)
  val echelonForm :
      SparseExactCore.budget -> 'a RingCtx.field_ctx -> 'a SparseExactCore.csr
      -> {echelon : 'a SparseExactCore.csr, pivots : int vector, rank : int}

  (* `rowSpace bdg ctx a` returns a canonical RREF row-basis CSR matrix of `im(v |-> v * a)`.

     Equivalents: Magma V2.30 `RowSpace`, `Image`. *)
  val rowSpace : SparseExactCore.budget -> 'a RingCtx.field_ctx -> 'a SparseExactCore.csr -> 'a SparseExactCore.csr

  (* `leftKernel bdg ctx a` returns a row-basis CSR matrix of the left kernel `{v : v * a = 0}` over field `ctx`.

     Equivalents: Magma V2.30 `NullspaceMatrix`, `KernelMatrix`. *)
  val leftKernel : SparseExactCore.budget -> 'a RingCtx.field_ctx -> 'a SparseExactCore.csr -> 'a SparseExactCore.csr

  (* `solveLeft bdg ctx (a, b)` finds one vector `x` satisfying `x * a = b` for rectangular `a`, or `NONE` if inconsistent.

     Equivalents: Magma V2.30 `Solution`. *)
  val solveLeft :
      SparseExactCore.budget -> 'a RingCtx.field_ctx
      -> 'a SparseExactCore.csr * 'a vector -> 'a vector option

  (* `solveAllLeft bdg ctx (a, b)` returns `{particular, nullBasis}` for `x * a = b`, or `NONE` if inconsistent.

     Equivalents: Magma V2.30 `Solution`. *)
  val solveAllLeft :
      SparseExactCore.budget -> 'a RingCtx.field_ctx
      -> 'a SparseExactCore.csr * 'a vector
      -> {particular : 'a vector, nullBasis : 'a vector list} option

  (* `solveMatLeft bdg ctx (a, b)` solves `X * a = b` for sparse right-hand side `b`, returning `SOME X` or `NONE`.

     Equivalents: Magma V2.30 `Solution`. *)
  val solveMatLeft :
      SparseExactCore.budget -> 'a RingCtx.field_ctx
      -> 'a SparseExactCore.csr * 'a SparseExactCore.csr -> 'a SparseExactCore.csr option

  (* `hnfInt bdg a` computes the exact row Hermite Normal Form of sparse integer matrix `a`.

     Equivalents: Magma V2.30 `HermiteForm`. *)
  val hnfInt : SparseExactCore.budget -> IntInf.int SparseExactCore.csr -> IntInf.int SparseExactCore.csr

  (* `snfInt bdg a` returns the exact ascending positive Smith elementary divisors `d_1 | ... | d_k` of sparse integer `a`.

     Equivalents: Magma V2.30 `SmithForm`, `ElementaryDivisors`. *)
  val snfInt : SparseExactCore.budget -> IntInf.int SparseExactCore.csr -> IntInf.int list

  (* `leftKernelInt bdg a` computes a saturated Z-basis (as rows) of `{v in Z^m : v * a = 0}` for sparse integer `a`.

     Equivalents: Magma V2.30 `NullspaceMatrix`, `KernelMatrix`. *)
  val leftKernelInt : SparseExactCore.budget -> IntInf.int SparseExactCore.csr -> IntInf.int SparseExactCore.csr

  (* `modularSolution bdg (a, b, m)` solves `x * a = b (mod m)` for sparse integer matrix `a`.

     Equivalents: Magma V2.30 `ModularSolution`. *)
  val modularSolution :
      SparseExactCore.budget
      -> IntInf.int SparseExactCore.csr * IntInf.int vector * IntInf.int
      -> IntInf.int vector option
end
