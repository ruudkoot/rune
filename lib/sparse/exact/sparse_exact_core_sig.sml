(* Pure, lightweight exact sparse linear algebra over `RingCtx` extracted from
   `lib/sparse` with zero `lib/io`, `lib/pretty`, or `lib/tensor` dependencies.

   Provides compressed sparse row/column storage (`csr`), Gustavson SpGEMM,
   Markowitz-pivoted exact sparse LU/RREF, structured Gaussian elimination,
   scalar and block Wiedemann (including 64-bit bit-packed GF(2) nullspace),
   Dixon p-adic lifting, and sparse exact row HNF / ascending SNF / modular
   solvers following Rune's global Magma/GAP row-vector convention.

   Area: Mathematics

   Equivalents: Magma `SparseMatrix`, `EchelonForm`, `HermiteForm`,
   `SmithForm`, `ElementaryDivisors`, `ModularSolution`, `NullspaceMatrix`;
   LinBox `SparseMatrix`; SymPy `SparseMatrix`. *)
signature SPARSE_EXACT_CORE =
sig
  (* ---- Types ---- *)

  (* Immutable 0-based Compressed Sparse Row matrix over `'a`. *)
  type 'a csr

  (* Markowitz-pivoted sparse LU result `P * A * Q = L * U`. *)
  type 'a lu_result = {
    rowPerm : int vector,
    colPerm : int vector,
    l : 'a csr,
    u : 'a csr,
    pivSign : int,
    rank : int
  }

  (* Explicit sparse fill and iteration limits paired with `MathBudget.t`. *)
  type budget = {
    maxNnz : int,
    maxFillFactor : int,
    maxIters : int
  }

  (* Default sparse exact budget. *)
  val defaultBudget : budget

  (* ---- Construction and inspection ---- *)

  (* `fromTriplets ctx {rows, cols, entries}` builds a canonical sorted CSR matrix summing duplicate `(i, j)` entries and dropping zeros.

     Raises: `MathError.Error` with `Domain` or `Budget` on invalid indices or oversized dimensions.

     Equivalents: Magma `SparseMatrix`. *)
  val fromTriplets : 'a RingCtx.ring_ctx -> {rows : int, cols : int, entries : (int * int * 'a) list} -> 'a csr

  (* `toTriplets m` returns all nonzero `(row, col, value)` triplets in row-major sorted order. *)
  val toTriplets : 'a csr -> (int * int * 'a) list

  (* `rows m` returns the row count. *)
  val rows : 'a csr -> int

  (* `cols m` returns the column count. *)
  val cols : 'a csr -> int

  (* `nnz m` returns the number of stored nonzero entries. *)
  val nnz : 'a csr -> int

  (* `sub ctx (m, i, j)` returns entry `(i, j)` (0-based). *)
  val sub : 'a RingCtx.ring_ctx -> 'a csr * int * int -> 'a

  (* `transpose m` returns the transpose `m^T` in CSR format. *)
  val transpose : 'a csr -> 'a csr

  (* ---- Sparse arithmetic ---- *)

  (* `add ctx (a, b)` computes `a + b`. *)
  val add : 'a RingCtx.ring_ctx -> 'a csr * 'a csr -> 'a csr

  (* `subMat ctx (a, b)` computes `a - b`. *)
  val subMat : 'a RingCtx.ring_ctx -> 'a csr * 'a csr -> 'a csr

  (* `scale ctx (c, a)` computes `c * a`. *)
  val scale : 'a RingCtx.ring_ctx -> 'a * 'a csr -> 'a csr

  (* `mul ctx (a, b)` computes `a * b` via Gustavson SpGEMM. *)
  val mul : 'a RingCtx.ring_ctx -> 'a csr * 'a csr -> 'a csr

  (* `spmvLeft ctx (v, a)` computes row-vector product `v * a`. *)
  val spmvLeft : 'a RingCtx.ring_ctx -> 'a vector * 'a csr -> 'a vector

  (* `spmvRight ctx (a, x)` computes column-vector product `a * x`. *)
  val spmvRight : 'a RingCtx.ring_ctx -> 'a csr * 'a vector -> 'a vector

  (* ---- Markowitz LU, RREF, rank, nullspace, and exact solves over fields ---- *)

  (* `markowitzLu bdg ctx a` computes exact Markowitz-pivoted sparse LU over field `ctx`.

     Raises: `MathError.Error` with `Budget` if fill exceeds `bdg`. *)
  val markowitzLu : budget -> 'a RingCtx.field_ctx -> 'a csr -> 'a lu_result

  (* `echelonForm bdg ctx a` returns reduced row echelon form `{echelon, pivots, rank}` over field `ctx`.

     Equivalents: Magma `EchelonForm` on `SMat`. *)
  val echelonForm : budget -> 'a RingCtx.field_ctx -> 'a csr -> {echelon : 'a csr, pivots : int vector, rank : int}

  (* `rank bdg ctx a` computes exact rank of `a` over field `ctx`. *)
  val rank : budget -> 'a RingCtx.field_ctx -> 'a csr -> int

  (* `det bdg ctx a` computes exact determinant of square `a` over field `ctx`.

     Raises: `MathError.Error` with `DimensionMismatch` if `a` is non-square. *)
  val det : budget -> 'a RingCtx.field_ctx -> 'a csr -> 'a

  (* `leftNullspace bdg ctx a` computes a basis of `{v : v * a = 0}` as row vectors over field `ctx`.

     Equivalents: Magma `NullspaceMatrix` on `SMat`. *)
  val leftNullspace : budget -> 'a RingCtx.field_ctx -> 'a csr -> 'a vector list

  (* `rightNullspace bdg ctx a` computes a basis of `{x : a * x = 0}` as column vectors over field `ctx`. *)
  val rightNullspace : budget -> 'a RingCtx.field_ctx -> 'a csr -> 'a vector list

  (* `solveLeft bdg ctx (a, b)` solves square invertible `x * a = b`, returning `SOME x` or `NONE` if singular. *)
  val solveLeft : budget -> 'a RingCtx.field_ctx -> 'a csr * 'a vector -> 'a vector option

  (* `solveAllLeft bdg ctx (a, b)` returns `SOME {particular, nullBasis}` for general `x * a = b`, or `NONE` if inconsistent. *)
  val solveAllLeft : budget -> 'a RingCtx.field_ctx -> 'a csr * 'a vector -> {particular : 'a vector, nullBasis : 'a vector list} option

  (* ---- Structured Gaussian elimination, Wiedemann, and Dixon lifting ---- *)

  (* `structuredGe bdg ctx a` performs fill-bounded structured Gaussian elimination returning reduced active core and eliminated row order. *)
  val structuredGe : budget -> 'a RingCtx.field_ctx -> 'a csr -> {reduced : 'a csr, elimOrder : int vector}

  (* `wiedemannSolveLeft bdg ctx (rng, a, b)` solves square invertible `x * a = b` via Las Vegas scalar Wiedemann with exact check. *)
  val wiedemannSolveLeft : budget -> 'a RingCtx.field_ctx -> Random.gen * 'a csr * 'a vector -> 'a vector option * Random.gen

  (* `blockWiedemannNullspaceLeft bdg ctx {blockSize, maxBasis} (rng, a)` computes verified left nullspace vectors via Block Wiedemann. *)
  val blockWiedemannNullspaceLeft :
      budget -> 'a RingCtx.field_ctx -> {blockSize : int, maxBasis : int}
      -> Random.gen * 'a csr -> 'a vector list * Random.gen

  (* `blockWiedemannGf2Nullspace bdg {maxBasis} (rng, a)` computes GF(2) left nullspace vectors via 64-bit bit-packed Block Wiedemann. *)
  val blockWiedemannGf2Nullspace :
      budget -> {maxBasis : int} -> Random.gen * bool csr -> bool vector list * Random.gen

  (* `dixonSolveInt bdg (a, b)` solves square invertible integer system `x * a = b` over `Q` via Dixon p-adic lifting. *)
  val dixonSolveInt : budget -> IntInf.int csr * IntInf.int vector -> Rational.t vector option

  (* `dixonSolveRat bdg (a, b)` solves square invertible rational system `x * a = b` over `Q` via Dixon p-adic lifting. *)
  val dixonSolveRat : budget -> Rational.t csr * Rational.t vector -> Rational.t vector option

  (* ---- Sparse integer HNF, SNF, and modular solvers ---- *)

  (* `sparseHnfInt bdg a` computes exact row Hermite Normal Form of sparse integer matrix `a`.

     Equivalents: Magma `HermiteForm` on `SMat`. *)
  val sparseHnfInt : budget -> IntInf.int csr -> IntInf.int csr

  (* `sparseSnfInt bdg a` computes exact ascending elementary divisors `[d_1, ..., d_k]` (`d_1 | ... | d_k`) of sparse integer matrix `a`.

     Equivalents: Magma `ElementaryDivisors`, `SmithForm` on `SMat`. *)
  val sparseSnfInt : budget -> IntInf.int csr -> IntInf.int list

  (* `modularSolution bdg (a, b, m)` solves `x * a = b (mod m)` for sparse integer matrix `a`.

     Equivalents: Magma `ModularSolution`. *)
  val modularSolution : budget -> IntInf.int csr * IntInf.int vector * IntInf.int -> IntInf.int vector option
end
