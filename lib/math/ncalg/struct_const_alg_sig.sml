(* Structure-constant algebras (`H89`) over arbitrary runtime fields
   `'k RingCtx.field_ctx` with dense or sparse multiplication tables.

   Provides associativity, commutativity, Lie, Jordan, alternative, nilpotency,
   and solvability checks, change of basis, Peirce decompositions with respect
   to idempotents, direct-sum splitting, homomorphisms, and regular polynomials.

   Area: Mathematics

   Equivalents: Magma V2.30 `H89` (`Structure Constant Algebras`),
   `Algebra<K, n | Q>`, `IsAssociative`, `IsCommutative`, `IsLie`, `IsJordan`,
   `ChangeBasis`, `PeirceDecomposition`, `DirectSumDecomposition`, `hom`. *)
signature STRUCT_CONST_ALG =
sig
  (* ---- Types ---- *)

  (* Explicit algebra resource budget matching `NCALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  (* General algebra handle (`GEN_ALG.t`, refined via `where type`). *)
  type 'k gen_alg

  (* Storage representation for structure constants. *)
  datatype rep_kind =
      DenseTable    (* Full 3D table `c[i][j][k]` for `e_i * e_j = sum_k c[i][j][k] e_k`. *)
    | SparseTable   (* Sparse non-zero structure constants `(i, j, k, c_{ij}^k)`. *)

  (* Single nonzero structure constant `(i, j, k, c)` representing `c * e_k` in `e_i * e_j`. *)
  type 'k sparse_entry = int * int * int * 'k

  (* Structure-constant algebra over `'k RingCtx.field_ctx`. *)
  type 'k t

  (* Element coordinate row vector of length `dim`. *)
  type 'k elt = 'k vector

  (* Peirce decomposition `A = A_00 (+) A_01 (+) A_10 (+) A_11` relative to an idempotent `e`. *)
  type 'k peirce_decomp = {
    idempotent : 'k elt,        (* Validated idempotent `e * e = e`. *)
    a00 : 'k VecSpace.t,        (* `{x : e * x = 0 and x * e = 0}`. *)
    a01 : 'k VecSpace.t,        (* `{x : e * x = 0 and x * e = x}`. *)
    a10 : 'k VecSpace.t,        (* `{x : e * x = x and x * e = 0}`. *)
    a11 : 'k VecSpace.t,        (* `{x : e * x = x and x * e = x}`. *)
    isComplete : bool           (* `true` iff `dim(a00) + dim(a01) + dim(a10) + dim(a11) = dim A`. *)
  }

  (* ---- Construction and inspection ---- *)

  (* `fromDense bdg (ctx, table)` builds a dense structure-constant algebra with `e_i * e_j = table[i][j]`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget` on malformed tables.

     Equivalents: Magma V2.30 `Algebra`. *)
  val fromDense : budget -> 'k RingCtx.field_ctx * 'k vector vector vector -> 'k t

  (* `fromSparse bdg (ctx, dim, entries)` builds a sparse structure-constant algebra summing duplicate `(i, j, k)` entries.

     Raises: `MathError.Error` with `Domain` or `Budget` on out-of-range indices or oversized `dim`.

     Equivalents: Magma V2.30 `Algebra` (sparse representation). *)
  val fromSparse : budget -> 'k RingCtx.field_ctx * int * 'k sparse_entry list -> 'k t

  (* `fromTabulate bdg (ctx, dim, mulBasis)` builds a structure-constant algebra with `e_i * e_j = mulBasis (i, j)`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`. *)
  val fromTabulate : budget -> 'k RingCtx.field_ctx * int * (int * int -> 'k vector) -> 'k t

  (* `fromGenAlg alg` converts a `GEN_ALG.t` into a structure-constant algebra. *)
  val fromGenAlg : 'k gen_alg -> 'k t

  (* `toGenAlg alg` exposes `alg` as a `GEN_ALG.t`. *)
  val toGenAlg : 'k t -> 'k gen_alg

  (* `field alg` returns the underlying `RingCtx.field_ctx`. *)
  val field : 'k t -> 'k RingCtx.field_ctx

  (* `dim alg` returns the dimension `d` of `alg`. *)
  val dim : 'k t -> int

  (* `repKind alg` returns `DenseTable` or `SparseTable`. *)
  val repKind : 'k t -> rep_kind

  (* `toDenseTable alg` materializes the full `d x d x d` multiplication table of `alg`. *)
  val toDenseTable : 'k t -> 'k vector vector vector

  (* `toSparseEntries alg` returns all nonzero structure constants `(i, j, k, c)` in canonical sorted order. *)
  val toSparseEntries : 'k t -> 'k sparse_entry list

  (* `zero alg` returns the zero element of `alg`. *)
  val zero : 'k t -> 'k elt

  (* `oneOpt alg` returns `SOME 1` if `alg` has a two-sided identity, else `NONE`. *)
  val oneOpt : 'k t -> 'k elt option

  (* `basisElt (alg, i)` returns the `i`-th standard basis element `e_i` (`0 <= i < dim alg`).

     Raises: `MathError.Error` with `Domain` if `i` is out of range. *)
  val basisElt : 'k t * int -> 'k elt

  (* ---- Arithmetic and regular polynomials ---- *)

  (* `add (alg, x, y)` computes `x + y`. *)
  val add : 'k t * 'k elt * 'k elt -> 'k elt

  (* `sub (alg, x, y)` computes `x - y`. *)
  val sub : 'k t * 'k elt * 'k elt -> 'k elt

  (* `neg (alg, x)` computes `-x`. *)
  val neg : 'k t * 'k elt -> 'k elt

  (* `scale (alg, c, x)` computes `c * x`. *)
  val scale : 'k t * 'k * 'k elt -> 'k elt

  (* `mul (alg, x, y)` computes `x * y`. *)
  val mul : 'k t * 'k elt * 'k elt -> 'k elt

  (* `pow (alg, x, n)` computes right-associated power `x^n` (`n >= 1`, or `n = 0` when unital).

     Raises: `MathError.Error` with `Domain` if `n < 0` or if `n = 0` in a non-unital algebra. *)
  val pow : 'k t * 'k elt * int -> 'k elt

  (* `leftMulMatrix (alg, x)` returns `L_x` satisfying `v * L_x = x * v`. *)
  val leftMulMatrix : 'k t * 'k elt -> 'k MatCtx.mat

  (* `rightMulMatrix (alg, x)` returns `R_x` satisfying `v * R_x = v * x`. *)
  val rightMulMatrix : 'k t * 'k elt -> 'k MatCtx.mat

  (* `traceForm alg` returns the Gram matrix `T_{ij} = tr(R_{e_i} * R_{e_j})` of the right-regular trace form. *)
  val traceForm : 'k t -> 'k MatCtx.mat

  (* `charPoly (alg, x)` returns the characteristic polynomial of `rightMulMatrix (alg, x)` over `field alg`.

     Equivalents: Magma V2.30 `CharacteristicPolynomial`. *)
  val charPoly : 'k t * 'k elt -> 'k PolyCtx.poly

  (* `minPoly (alg, x)` returns the minimal polynomial of `rightMulMatrix (alg, x)` over `field alg`.

     Equivalents: Magma V2.30 `MinimalPolynomial`. *)
  val minPoly : 'k t * 'k elt -> 'k PolyCtx.poly

  (* ---- Structural checks ---- *)

  (* `isAssociative alg` checks whether `alg` is associative.

     Equivalents: Magma V2.30 `IsAssociative`. *)
  val isAssociative : 'k t -> bool

  (* `isCommutative alg` checks whether `alg` is commutative.

     Equivalents: Magma V2.30 `IsCommutative`. *)
  val isCommutative : 'k t -> bool

  (* `isAnticommutative alg` checks `e_i * e_i = 0` and `e_i * e_j + e_j * e_i = 0`. *)
  val isAnticommutative : 'k t -> bool

  (* `isLie alg` checks anticommutativity and the Jacobi identity.

     Equivalents: Magma V2.30 `IsLie`. *)
  val isLie : 'k t -> bool

  (* `isJordan alg` checks commutativity and the Jordan identity `(x^2 * y) * x = x^2 * (y * x)`.

     Equivalents: Magma V2.30 `IsJordan`. *)
  val isJordan : 'k t -> bool

  (* `isAlternative alg` checks both left and right alternative laws. *)
  val isAlternative : 'k t -> bool

  (* `isUnital alg` checks whether `alg` has a two-sided multiplicative unit. *)
  val isUnital : 'k t -> bool

  (* `isNilpotent alg` checks whether the descending power series `A^1 >= A^2 >= ...` reaches zero.

     Equivalents: Magma V2.30 `IsNilpotent`. *)
  val isNilpotent : 'k t -> bool

  (* `isSolvable alg` checks whether the derived power series `A^(0) >= A^(1) >= ...` reaches zero.

     Equivalents: Magma V2.30 `IsSolvable`. *)
  val isSolvable : 'k t -> bool

  (* ---- Basis change, Peirce decomposition, direct-sum splitting, and homomorphisms ---- *)

  (* `changeBasis (alg, basisMat)` rewrites `alg` in the new basis given by rows of invertible `basisMat`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Singular` if `basisMat` is not square invertible.

     Equivalents: Magma V2.30 `ChangeBasis`. *)
  val changeBasis : 'k t * 'k MatCtx.mat -> 'k t

  (* `peirceDecomposition (alg, e)` computes the four Peirce subspaces of `alg` for idempotent `e`.

     Raises: `MathError.Error` with `Domain` if `e * e <> e`.

     Equivalents: Magma V2.30 `PeirceDecomposition`. *)
  val peirceDecomposition : 'k t * 'k elt -> 'k peirce_decomp

  (* `directSum (a1, a2)` builds the direct sum `a1 (+) a2`. *)
  val directSum : 'k t * 'k t -> 'k t

  (* `directSumDecomposition factorPoly alg` decomposes `alg` into indecomposable direct-sum ideals via central idempotents.

     Equivalents: Magma V2.30 `DirectSumDecomposition`. *)
  val directSumDecomposition :
      ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k t
      -> {summands : 'k t list, basisMatrices : 'k MatCtx.mat list}

  (* `isAlgebraHom (src, dst, mat)` checks whether row-action matrix `mat` defines an algebra homomorphism `src -> dst`. *)
  val isAlgebraHom : 'k t * 'k t * 'k MatCtx.mat -> bool

  (* `homFromImages (src, dst, images)` validates and builds a `MathMap.hom` sending basis `e_i` to `images[i]`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `images` does not define a homomorphism.

     Equivalents: Magma V2.30 `hom`. *)
  val homFromImages : 'k t * 'k t * 'k elt list -> ('k elt, 'k elt) MathMap.hom

  (* `algebraCtx alg` exposes `alg` as a first-class `RingCtx.algebra_ctx`. *)
  val algebraCtx : 'k t -> ('k, 'k elt) RingCtx.algebra_ctx
end
