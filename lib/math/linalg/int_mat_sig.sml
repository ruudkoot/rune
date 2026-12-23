(* Exact dense integer linear algebra over `Z`: Bareiss/modular determinant,
   Hermite Normal Form (HNF), Smith Normal Form (SNF), integer kernels,
   images, linear solving, permanents, characteristic/minimal polynomials,
   Frobenius normal form, and `matrixqz`.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `Mat`, `matid`, `matsize`, `mattranspose`, `matconcat`,
   `matdiagonal`, `matisdiagonal`, `matmuldiagonal`, `matmultodiagonal`,
   `matdet`, `matdetint`, `matkerint`, `mathnf`, `mathnfmod`, `mathnfmodid`,
   `matsnf`, `snfrank`, `matrank`, `matindexrank`, `matadjoint`, `matpermanent`,
   `matpascal`, `matcompanion`, `charpoly`, `minpoly`, `matfrobenius`, `trace`,
   `matrixqz`; FLINT `fmpz_mat.h`; SageMath `MatrixSpace(ZZ)`. *)
signature INT_MAT =
sig
  (* Immutable exact `m`-by-`n` integer matrix stored row-major. *)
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

     Equivalents: PARI/GP `matid`. *)
  val identity : int -> t

  (* `diagonal ds` builds a square diagonal matrix from `ds`.

     Equivalents: PARI/GP `matdiagonal`. *)
  val diagonal : IntInf.int vector -> t

  (* `pascal (n, qOpt)` returns the `(n+1)`-by-`(n+1)` Pascal triangle matrix (with `q`-binomial entries when `SOME q`).

     Equivalents: PARI/GP `matpascal`. *)
  val pascal : int * IntInf.int option -> t

  (* `companion p` returns the companion matrix of monic integer polynomial `p`.

     Equivalents: PARI/GP `matcompanion`. *)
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

     Equivalents: PARI/GP `matisdiagonal`. *)
  val isDiagonal : t -> bool

  (* ---- Basic arithmetic and block assembly ---- *)

  (* `transpose m` returns `m^T`.

     Equivalents: PARI/GP `mattranspose`. *)
  val transpose : t -> t

  (* `concatBlocks blocks` assembles a block matrix from a 2D grid of matrices.

     Equivalents: PARI/GP `matconcat`. *)
  val concatBlocks : t vector vector -> t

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

     Equivalents: PARI/GP `trace`. *)
  val trace : t -> IntInf.int

  (* ---- Exact determinants, adjoint, permanent, rank, and polynomials ---- *)

  (* `det a` computes exact `det(a)` via fraction-free Bareiss / CRT modular algorithm.

     Equivalents: PARI/GP `matdet`; FLINT `fmpz_mat_det`. *)
  val det : t -> IntInf.int

  (* `detInt a` computes a multiple of the lattice determinant of `a` via Gauss-Bareiss.

     Equivalents: PARI/GP `matdetint`. *)
  val detInt : t -> IntInf.int

  (* `adjoint a` computes the classical adjugate matrix `adj(a)` with `a * adj(a) = det(a) * I`.

     Equivalents: PARI/GP `matadjoint`. *)
  val adjoint : t -> t

  (* `permanent a` computes the matrix permanent via Ryser's Gray-code algorithm.

     Equivalents: PARI/GP `matpermanent`. *)
  val permanent : t -> IntInf.int

  (* `rank a` returns the exact rank of `a` over `Q`.

     Equivalents: PARI/GP `matrank`. *)
  val rank : t -> int

  (* `indexRank a` returns `(rowIndices, colIndices)` of a maximal nonsingular submatrix of `a`.

     Equivalents: PARI/GP `matindexrank`. *)
  val indexRank : t -> int vector * int vector

  (* `charPoly a` computes `det(x * I - a)` in `Z[x]`.

     Equivalents: PARI/GP `charpoly`; FLINT `fmpz_mat_charpoly`. *)
  val charPoly : t -> IntPoly.t

  (* `minPoly a` computes the monic minimal polynomial of `a` in `Z[x]`.

     Equivalents: PARI/GP `minpoly`. *)
  val minPoly : t -> IntPoly.t

  (* ---- Hermite Normal Form, Smith Normal Form, integer kernel, and `matrixqz` ---- *)

  (* `hnf a` computes the upper-triangular column Hermite Normal Form `H` of `a` (PARI convention: columns generate the lattice).

     Equivalents: PARI/GP `mathnf`; FLINT `fmpz_mat_hnf`; SymPy `hermite_normal_form`. *)
  val hnf : t -> t

  (* `hnfWithTransform a` computes `{h, u}` where `a * u = h`, `u` unimodular, and `h` is in column HNF.

     Equivalents: PARI/GP `mathnf(a, 1)`. *)
  val hnfWithTransform : t -> {h : t, u : t}

  (* `hnfMod (a, detMultiple)` computes column HNF of full-rank `a` using modular HNF modulo `detMultiple`.

     Equivalents: PARI/GP `mathnfmod`. *)
  val hnfMod : t * IntInf.int -> t

  (* `hnfModId (a, d)` computes column HNF of `[a | d * I]` efficiently.

     Equivalents: PARI/GP `mathnfmodid`. *)
  val hnfModId : t * IntInf.int -> t

  (* `snf a` returns the invariant factors `[d_1, ..., d_n]` (with `d_{i+1} | d_i`, matching PARI's `matsnf`).

     Equivalents: PARI/GP `matsnf`; FLINT `fmpz_mat_snf`. *)
  val snf : t -> IntInf.int vector

  (* `snfWithTransforms a` returns `{u, v, d}` with unimodular `u, v` satisfying `u * a * v = diag(d)`.

     Equivalents: PARI/GP `matsnf(a, 1)`. *)
  val snfWithTransforms : t -> {u : t, v : t, d : IntInf.int vector}

  (* `snfRank (d, rankOpt)` computes the rank/structure summary from SNF diagonal `d`.

     Equivalents: PARI/GP `snfrank`. *)
  val snfRank : IntInf.int vector * int option -> int

  (* `kerInt a` computes an LLL-reduced Z-basis of the integer right kernel `{x in Z^n : a * x = 0}`.

     Equivalents: PARI/GP `matkerint`; FLINT `fmpz_mat_nullspace`. *)
  val kerInt : t -> t

  (* `matrixQz (a, p)` modifies integer matrix `a` (`rows >= cols`) so its columns have prime-`p` content saturated.

     Modes: `p = 0` saturates all primes; `p = ~1` gives a Z-basis of intersection with `Z^m`; `p = ~2` gives a Z-basis of `Q^m cap Z^m`.

     Equivalents: PARI/GP `matrixqz`. *)
  val matrixQz : t * IntInf.int -> t
end
