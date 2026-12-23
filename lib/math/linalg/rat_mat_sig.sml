(* Exact dense rational linear algebra over `Q`: Gaussian elimination, kernel,
   image, inverse image, intersection, basis supplement, Hilbert matrices,
   Frobenius and Hessenberg normal forms, and exact linear solves.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `matsolve`, `matinverseimage`, `matker`, `matimage`,
   `matimagecompl`, `matintersect`, `matsupplement`, `mathilbert`,
   `matfrobenius`, `mathess`, `matreduce`, `charpoly`, `minpoly`; FLINT
   `fmpq_mat.h`; SageMath `MatrixSpace(QQ)`. *)
signature RAT_MAT =
sig
  (* Immutable exact `m`-by-`n` rational matrix stored row-major. *)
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

  (* ---- Exact arithmetic and subspaces ---- *)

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

  (* `invOpt a` computes exact `a^(-1)` in `Q`, or `NONE` if singular. *)
  val invOpt : t -> t option

  (* `solveOpt (a, b)` solves `a * X = b` for nonsingular square `a`, or `NONE` if singular.

     Equivalents: PARI/GP `matsolve`; FLINT `fmpq_mat_solve_dixon`. *)
  val solveOpt : t * t -> t option

  (* `inverseImage (a, b)` finds one `X` with `a * X = b` for arbitrary rectangular `a`, or `NONE` if inconsistent.

     Equivalents: PARI/GP `matinverseimage`. *)
  val inverseImage : t * t -> t option

  (* `ker a` returns a matrix whose columns form a basis of `ker(a)`.

     Equivalents: PARI/GP `matker`. *)
  val ker : t -> t

  (* `image a` returns a matrix whose columns form a basis of `im(a)`.

     Equivalents: PARI/GP `matimage`. *)
  val image : t -> t

  (* `imageCompl a` returns the column indices of a basis of a complement of `im(a)`.

     Equivalents: PARI/GP `matimagecompl`. *)
  val imageCompl : t -> int vector

  (* `intersect (a, b)` returns a basis of `im(a) cap im(b)`.

     Equivalents: PARI/GP `matintersect`. *)
  val intersect : t * t -> t

  (* `supplement a` extends linearly independent columns of `a` to an invertible square matrix.

     Equivalents: PARI/GP `matsupplement`. *)
  val supplement : t -> t

  (* `rank a` returns `rank(a)`. *)
  val rank : t -> int

  (* `charPoly a` computes `det(x * I - a)` in `Q[x]`. *)
  val charPoly : t -> RatPoly.t

  (* `minPoly a` computes the monic minimal polynomial of `a` in `Q[x]`. *)
  val minPoly : t -> RatPoly.t

  (* `frobenius a` returns `{form, basis, blocks}` giving the rational canonical (Frobenius) normal form of `a`.

     Equivalents: PARI/GP `matfrobenius`. *)
  val frobenius : t -> {form : t, basis : t, invariantFactors : RatPoly.t list}

  (* `hessenberg a` reduces `a` to upper Hessenberg form via exact similarity transforms.

     Equivalents: PARI/GP `mathess`. *)
  val hessenberg : t -> t
end
