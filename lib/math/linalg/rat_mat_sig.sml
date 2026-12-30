(* Exact dense rational linear algebra over `Q` following Rune's global Magma/GAP
   row-vector convention: RREF with transform (`transform * A = echelon`), left
   kernel (`{v : v * A = 0}`), row space (`image`), left linear solves
   (`X * A = B`), Jordan/Frobenius/PrimaryRational/Hessenberg normal forms,
   Kronecker/direct-sum/Pfaffian, and explicit right-action helpers.

   Area: Mathematics

   Equivalents: Magma `EchelonForm`, `Kernel`, `Image`, `Solution`,
   `FrobeniusForm`, `JordanForm`, `PrimaryRationalForm`, `Pfaffian`;
   PARI/GP `matsolve`, `matker`, `matimage`, `matfrobenius`, `mathess`;
   FLINT `fmpq_mat.h`; SageMath `MatrixSpace(QQ)`. *)
signature RAT_MAT =
sig
  (* Immutable exact `m`-by-`n` rational matrix stored row-major (0-based indexing). *)
  eqtype t

  (* ---- Construction and inspection ---- *)

  (* `fromRows rows` builds a validated rectangular rational matrix. *)
  val fromRows : Rational.t vector vector -> t

  (* `fromIntMat m` embeds `IntMat.t` into `Q^{r x c}`. *)
  val fromIntMat : IntMat.t -> t

  (* `clearDenom m` returns `(intMat, denom)` with `m = (1/denom) * intMat`, `denom > 0`. *)
  val clearDenom : t -> IntMat.t * IntInf.int

  (* `identity n` returns the `n`-by-`n` rational identity matrix. *)
  val identity : int -> t

  (* `hilbert n` returns the exact `n`-by-`n` Hilbert matrix `H_{i,j} = 1/(i + j + 1)`.

     Equivalents: PARI/GP `mathilbert`; FLINT `fmpq_mat_hilbert_matrix`. *)
  val hilbert : int -> t

  (* `rows m` returns the row count. *)
  val rows : t -> int

  (* `cols m` returns the column count. *)
  val cols : t -> int

  (* `sub (m, i, j)` returns entry `(i, j)`. *)
  val sub : t * int * int -> Rational.t

  (* `toRows m` extracts the rows of `m`. *)
  val toRows : t -> Rational.t vector vector

  (* `transpose m` returns `m^T`. *)
  val transpose : t -> t

  (* `directSum mats` forms the block-diagonal direct sum of `mats`. *)
  val directSum : t list -> t

  (* `kronecker (a, b)` computes the Kronecker tensor product `a (x) b`. *)
  val kronecker : t * t -> t

  (* ---- Exact arithmetic, RREF, and row-vector subspaces ---- *)

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `subMat (a, b)` returns `a - b`. *)
  val subMat : t * t -> t

  (* `mul (a, b)` returns `a * b`. *)
  val mul : t * t -> t

  (* `scale (c, a)` returns `c * a`. *)
  val scale : Rational.t * t -> t

  (* `det a` computes exact `det(a)` in `Q`. *)
  val det : t -> Rational.t

  (* `pfaffian a` computes the exact Pfaffian of skew-symmetric square rational matrix `a`.

     Raises: `MathError.Error` with `Domain` if `a` is not skew-symmetric. *)
  val pfaffian : t -> Rational.t

  (* `invOpt a` computes exact `a^(-1)` in `Q`, or `NONE` if singular. *)
  val invOpt : t -> t option

  (* `echelonForm a` computes reduced row echelon form `{echelon, transform, pivots, rank}` with `transform * a = echelon`.

     Equivalents: Magma `EchelonForm`. *)
  val echelonForm : t -> {echelon : t, transform : t, pivots : int vector, rank : int}

  (* `solveOpt (a, b)` solves `X * a = b` (Magma left-solution convention) for nonsingular square `a`, or `NONE`.

     Equivalents: Magma `Solution`. *)
  val solveOpt : t * t -> t option

  (* `solveRightOpt (a, b)` solves `a * X = b` for nonsingular square `a`, or `NONE` (explicit PARI helper).

     Equivalents: PARI/GP `matsolve`. *)
  val solveRightOpt : t * t -> t option

  (* `inverseImage (a, b)` finds one `X` with `X * a = b` for arbitrary rectangular `a`, or `NONE` if inconsistent.

     Equivalents: Magma `Solution`. *)
  val inverseImage : t * t -> t option

  (* `ker a` returns a matrix whose rows form a basis of the left kernel `{v : v * a = 0}`.

     Equivalents: Magma `Kernel`, `NullspaceMatrix`. *)
  val ker : t -> t

  (* `rightKer a` returns a matrix whose columns form a basis of the right kernel `{x : a * x = 0}` (explicit PARI helper).

     Equivalents: PARI/GP `matker`. *)
  val rightKer : t -> t

  (* `image a` returns a matrix whose rows form a basis of the row space `im(v |-> v * a)`.

     Equivalents: Magma `Image`, `RowSpace`. *)
  val image : t -> t

  (* `colSpace a` returns a matrix whose columns form a basis of the column space `im(x |-> a * x)` (explicit PARI helper).

     Equivalents: PARI/GP `matimage`. *)
  val colSpace : t -> t

  (* `imageCompl a` returns the pivot-complement indices for a complement of the row space of `a`. *)
  val imageCompl : t -> int vector

  (* `intersect (a, b)` returns a row basis of `rowSpace(a) cap rowSpace(b)`.

     Equivalents: Magma `meet` on subspaces; PARI/GP `matintersect` (on rows). *)
  val intersect : t * t -> t

  (* `supplement a` extends linearly independent rows of `a` to an invertible square matrix. *)
  val supplement : t -> t

  (* `rank a` returns `rank(a)`. *)
  val rank : t -> int

  (* ---- Normal forms ---- *)

  (* `charPoly a` computes `det(x * I - a)` in `Q[x]`. *)
  val charPoly : t -> RatPoly.t

  (* `minPoly a` computes the monic minimal polynomial of `a` in `Q[x]`. *)
  val minPoly : t -> RatPoly.t

  (* `frobenius a` returns `{form, basis, invariantFactors}` with `basis * a * basis^-1 = form` (rational canonical form).

     Equivalents: Magma `FrobeniusForm`; PARI/GP `matfrobenius`. *)
  val frobenius : t -> {form : t, basis : t, invariantFactors : RatPoly.t list}

  (* `primaryRationalForm a` returns the primary rational (Weierstrass) canonical form `{form, basis, elementaryDivisors}` over `Q`.

     Equivalents: Magma `PrimaryRationalForm`. *)
  val primaryRationalForm : t -> {form : t, basis : t, elementaryDivisors : (RatPoly.t * int) list}

  (* `jordanFormOpt a` returns `SOME {form, basis, blocks}` if all eigenvalues of `a` lie in `Q`, else `NONE`.

     Equivalents: Magma `JordanForm`. *)
  val jordanFormOpt : t -> {form : t, basis : t, blocks : (Rational.t * int) list} option

  (* `hessenberg a` reduces `a` to upper Hessenberg form via exact similarity transforms.

     Equivalents: PARI/GP `mathess`. *)
  val hessenberg : t -> t
end
