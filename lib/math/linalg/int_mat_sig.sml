(* Exact dense integer linear algebra over `Z` following Rune's global Magma/GAP
   row-vector convention: row Hermite Normal Form (`T * A = H`), ascending
   Smith Normal Form (`d_1 | d_2 | ... | d_k`), left integer kernel
   (`{v in Z^m : v * A = 0}`), row space, Bareiss/modular determinant,
   permanent, characteristic/minimal polynomials, Kronecker/direct-sum/Pfaffian,
   and explicit column-oriented helpers for PARI compatibility.

   Area: Mathematics

   Equivalents: Magma `HermiteForm`, `SmithForm`, `ElementaryDivisors`,
   `Kernel`, `NullspaceMatrix`, `Determinant`, `Pfaffian`, `KroneckerProduct`;
   PARI/GP `Mat`, `matdet`, `mathnf`, `matsnf`, `matkerint`, `matrixqz`;
   FLINT `fmpz_mat.h`; SageMath `MatrixSpace(ZZ)`. *)
signature INT_MAT =
sig
  (* Immutable exact `m`-by-`n` integer matrix stored row-major (0-based indexing). *)
  eqtype t

  (* ---- Construction and inspection ---- *)

  (* `fromRows rows` builds a validated rectangular integer matrix (enforcing `MathBudget.default`).

     Raises: `MathError.Error` with `DimensionMismatch` on ragged rows or `Budget` if oversized. *)
  val fromRows : IntInf.int vector vector -> t

  (* `fromCols cols` builds a matrix whose columns are `cols`. *)
  val fromCols : IntInf.int vector vector -> t

  (* `tabulate (r, c, f)` builds an `r`-by-`c` matrix with entry `(i, j)` equal to `f (i, j)`. *)
  val tabulate : int * int * (int * int -> IntInf.int) -> t

  (* `zero (r, c)` returns the `r`-by-`c` zero matrix. *)
  val zero : int * int -> t

  (* `identity n` returns the `n`-by-`n` identity matrix.

     Equivalents: Magma `IdentityMatrix`; PARI/GP `matid`. *)
  val identity : int -> t

  (* `diagonal ds` builds a square diagonal matrix from `ds`.

     Equivalents: Magma `DiagonalMatrix`; PARI/GP `matdiagonal`. *)
  val diagonal : IntInf.int vector -> t

  (* `pascal (n, qOpt)` returns the `(n+1)`-by-`(n+1)` Pascal triangle matrix (with `q`-binomial entries when `SOME q`).

     Equivalents: PARI/GP `matpascal`. *)
  val pascal : int * IntInf.int option -> t

  (* `companion p` returns the companion matrix of monic integer polynomial `p`.

     Equivalents: Magma `CompanionMatrix`; PARI/GP `matcompanion`. *)
  val companion : IntPoly.t -> t

  (* `rows m` returns the row count of `m`. *)
  val rows : t -> int

  (* `cols m` returns the column count of `m`. *)
  val cols : t -> int

  (* `size m` returns `(rows m, cols m)`.

     Equivalents: PARI/GP `matsize`. *)
  val size : t -> int * int

  (* `sub (m, i, j)` returns entry `(i, j)` (0-indexed). *)
  val sub : t * int * int -> IntInf.int

  (* `toRows m` extracts the row vectors of `m`. *)
  val toRows : t -> IntInf.int vector vector

  (* `toCols m` extracts the column vectors of `m`. *)
  val toCols : t -> IntInf.int vector vector

  (* `isDiagonal m` returns `true` iff `m` is square and all off-diagonal entries are zero.

     Equivalents: Magma `IsDiagonal`; PARI/GP `matisdiagonal`. *)
  val isDiagonal : t -> bool

  (* ---- Basic arithmetic and block assembly ---- *)

  (* `transpose m` returns `m^T`.

     Equivalents: Magma `Transpose`; PARI/GP `mattranspose`. *)
  val transpose : t -> t

  (* `concatBlocks blocks` assembles a block matrix from a 2D grid of matrices.

     Equivalents: Magma `BlockMatrix`; PARI/GP `matconcat`. *)
  val concatBlocks : t vector vector -> t

  (* `directSum mats` forms the block-diagonal direct sum of `mats`.

     Equivalents: Magma `DiagonalJoin`. *)
  val directSum : t list -> t

  (* `kronecker (a, b)` computes the Kronecker tensor product `a (x) b`.

     Equivalents: Magma `KroneckerProduct`. *)
  val kronecker : t * t -> t

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `subMat (a, b)` returns `a - b`. *)
  val subMat : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `scale (c, a)` returns `c * a`. *)
  val scale : IntInf.int * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `mulDiag (a, diagVec)` multiplies `a * diag(diagVec)`.

     Equivalents: PARI/GP `matmuldiagonal`. *)
  val mulDiag : t * IntInf.int vector -> t

  (* `mulToDiag (a, b)` computes the diagonal vector of `a * b` in `O(m*n)`.

     Equivalents: PARI/GP `matmultodiagonal`. *)
  val mulToDiag : t * t -> IntInf.int vector

  (* `pow (a, n)` returns `a^n` for square `a` and `n >= 0`. *)
  val pow : t * IntInf.int -> t

  (* `trace a` returns the trace of square matrix `a`.

     Equivalents: Magma `Trace`; PARI/GP `trace`. *)
  val trace : t -> IntInf.int

  (* ---- Exact determinants, Pfaffian, adjoint, permanent, rank, and polynomials ---- *)

  (* `det a` computes exact `det(a)` via fraction-free Bareiss / CRT modular algorithm.

     Equivalents: Magma `Determinant`; PARI/GP `matdet`; FLINT `fmpz_mat_det`. *)
  val det : t -> IntInf.int

  (* `pfaffian a` computes the exact Pfaffian of skew-symmetric square integer matrix `a`.

     Raises: `MathError.Error` with `Domain` if `a` is not skew-symmetric.

     Equivalents: Magma `Pfaffian`. *)
  val pfaffian : t -> IntInf.int

  (* `detInt a` computes a multiple of the lattice determinant of `a` via Gauss-Bareiss.

     Equivalents: PARI/GP `matdetint`. *)
  val detInt : t -> IntInf.int

  (* `adjoint a` computes the classical adjugate matrix `adj(a)` with `a * adj(a) = det(a) * I`.

     Equivalents: Magma `Adjoint`; PARI/GP `matadjoint`. *)
  val adjoint : t -> t

  (* `permanent a` computes the matrix permanent via Ryser's Gray-code algorithm.

     Equivalents: PARI/GP `matpermanent`. *)
  val permanent : t -> IntInf.int

  (* `rank a` returns the exact rank of `a` over `Q`.

     Equivalents: Magma `Rank`; PARI/GP `matrank`. *)
  val rank : t -> int

  (* `indexRank a` returns `(rowIndices, colIndices)` of a maximal nonsingular submatrix of `a`.

     Equivalents: PARI/GP `matindexrank`. *)
  val indexRank : t -> int vector * int vector

  (* `charPoly a` computes `det(x * I - a)` in `Z[x]`.

     Equivalents: Magma `CharacteristicPolynomial`; PARI/GP `charpoly`; FLINT `fmpz_mat_charpoly`. *)
  val charPoly : t -> IntPoly.t

  (* `minPoly a` computes the monic minimal polynomial of `a` in `Z[x]`.

     Equivalents: Magma `MinimalPolynomial`; PARI/GP `minpoly`. *)
  val minPoly : t -> IntPoly.t

  (* ---- Row Hermite Normal Form, Ascending Smith Normal Form, Left Kernel, and Saturation ---- *)

  (* `hnf a` computes the canonical upper-triangular row Hermite Normal Form `H` of `a` (`T * a = H`, Magma convention).

     Equivalents: Magma `HermiteForm`; FLINT `fmpz_mat_hnf`. *)
  val hnf : t -> t

  (* `hnfWithTransform a` computes `{h, t}` where `t * a = h`, `t` unimodular, and `h` is in row HNF.

     Equivalents: Magma `HermiteForm`. *)
  val hnfWithTransform : t -> {h : t, t : t}

  (* `hnfMod (a, detMultiple)` computes row HNF of full-rank `a` modulo `detMultiple`. *)
  val hnfMod : t * IntInf.int -> t

  (* `hnfModId (a, d)` computes row HNF of `[a; d * I]` efficiently. *)
  val hnfModId : t * IntInf.int -> t

  (* `colHnf a` computes the column Hermite Normal Form `H` (`a * U = H`, explicit helper for PARI compatibility).

     Equivalents: PARI/GP `mathnf`. *)
  val colHnf : t -> t

  (* `colHnfWithTransform a` returns `{h, u}` with `a * u = h`, `u` unimodular, and `h` in column HNF.

     Equivalents: PARI/GP `mathnf(a, 1)`. *)
  val colHnfWithTransform : t -> {h : t, u : t}

  (* `snf a` returns the canonical ascending Smith diagonal `[d_1, ..., d_k, 0, ...]` with `d_1 | d_2 | ... | d_k` (`d_i > 0`, Magma convention).

     Equivalents: Magma `SmithForm`; FLINT `fmpz_mat_snf`. *)
  val snf : t -> IntInf.int vector

  (* `elementaryDivisors a` returns the strictly positive ascending invariant factors `[d_1, ..., d_k]` (`d_1 | ... | d_k`).

     Equivalents: Magma `ElementaryDivisors`. *)
  val elementaryDivisors : t -> IntInf.int list

  (* `snfWithTransforms a` returns `{u, v, d}` with unimodular `u, v` satisfying `u * a * v = diag(d)` and `d` ascending.

     Equivalents: Magma `SmithForm`. *)
  val snfWithTransforms : t -> {u : t, v : t, d : IntInf.int vector}

  (* `snfRank (d, rankOpt)` computes the rank/structure summary from SNF diagonal `d`.

     Equivalents: PARI/GP `snfrank`. *)
  val snfRank : IntInf.int vector * int option -> int

  (* `kerInt a` computes an LLL-reduced Z-basis (as rows) of the left integer kernel `{v in Z^m : v * a = 0}`.

     Equivalents: Magma `NullspaceMatrix`, `KernelMatrix`. *)
  val kerInt : t -> t

  (* `rightKerInt a` computes an LLL-reduced Z-basis (as columns) of the right integer kernel `{x in Z^n : a * x = 0}` (explicit PARI helper).

     Equivalents: PARI/GP `matkerint`. *)
  val rightKerInt : t -> t

  (* `saturate (a, p)` saturates the row lattice of `a` at prime `p` (`p = 0` saturates all primes; `p = ~1`/`~2` match PARI `matrixqz` modes on rows).

     Equivalents: Magma `Saturation`; PARI/GP `matrixqz`. *)
  val saturate : t * IntInf.int -> t
end
