(* Embedded and abstract row-vector spaces over arbitrary exact fields
   `'a RingCtx.field_ctx` following Magma V2.30 Chapter `H29`.

   Maintains canonical reduced row-echelon bases (with optional user basis
   coordinates), subspace lattice operations (`sum`, `meet`, `complement`),
   quotients with first-class `MathMap.hom` projections, direct sums, duals,
   `Hom` spaces, and bilinear inner-product spaces with Gram matrices,
   orthogonal complements, and orthogonal bases.

   Area: Mathematics

   Equivalents: Magma V2.30 `H29` (`VectorSpace`, `KSpace`,
   `VectorSpaceWithBasis`, `Dimension`, `Degree`, `Basis`, `BasisMatrix`,
   `Coordinates`, `sub`, `meet`, `Complement`, `quo`, `DirectSum`, `Dual`,
   `Hom`, `InnerProduct`, `GramMatrix`, `OrthogonalComplement`,
   `OrthogonalizeGram`). *)
signature VEC_SPACE =
sig
  (* ---- Types ---- *)

  (* Embedded or abstract finite-dimensional row-vector space over `'a RingCtx.field_ctx`. *)
  type 'a t

  (* Space of `K`-linear homomorphisms `Hom_K(U, W)` with matrix and `MathMap.hom` adapters. *)
  type 'a hom_space = {
    domain : 'a t,                                        (* Domain vector space `U`. *)
    codomain : 'a t,                                      (* Codomain vector space `W`. *)
    space : 'a t,                                         (* Vector space `K^(dim U * dim W)` of flattened matrices. *)
    toMatrix : 'a vector -> 'a MatCtx.mat,                (* Unflattens a vector of `space` into a `(dim U) x (dim W)` matrix. *)
    fromMatrix : 'a MatCtx.mat -> 'a vector,              (* Flattens a `(dim U) x (dim W)` basis-coordinate matrix into `space`. *)
    toHom : 'a vector -> ('a vector, 'a vector) MathMap.hom, (* Lifts a vector of `space` into a `MathMap.hom` from `U` to `W`. *)
    fromHom : ('a vector -> 'a vector) -> 'a vector       (* Extracts the coordinates in `space` of a `K`-linear function `U -> W`. *)
  }

  (* ---- Construction ---- *)

  (* `fullSpace (ctx, n)` constructs the full embedded row-vector space `K^n` over field `ctx`.

     Raises: `MathError.Error` with `Domain` if `n < 0` or `Budget` if oversized.

     Equivalents: Magma V2.30 `KSpace`, `VectorSpace`. *)
  val fullSpace : 'a RingCtx.field_ctx * int -> 'a t

  (* `abstractSpace (ctx, d)` constructs an abstract `d`-dimensional vector space over field `ctx`.

     Raises: `MathError.Error` with `Domain` if `d < 0` or `Budget` if oversized.

     Equivalents: Magma V2.30 `VectorSpace`. *)
  val abstractSpace : 'a RingCtx.field_ctx * int -> 'a t

  (* `zeroSpace (ctx, n)` constructs the zero subspace of `K^n` over field `ctx`.

     Raises: `MathError.Error` with `Domain` if `n < 0`. *)
  val zeroSpace : 'a RingCtx.field_ctx * int -> 'a t

  (* `fromGenerators (ctx, n, gens)` constructs the embedded subspace of `K^n` spanned by `gens` with canonical RREF basis.

     Raises: `MathError.Error` with `DimensionMismatch` if any generator length differs from `n`.

     Equivalents: Magma V2.30 `sub`, `RowSpace`. *)
  val fromGenerators : 'a RingCtx.field_ctx * int * 'a vector list -> 'a t

  (* `withBasis (ctx, n, basisRows)` builds a space in `K^n` keeping user-specified linearly independent `basisRows` for coordinates.

     Raises: `MathError.Error` with `DimensionMismatch` on wrong length or `Singular` if `basisRows` are linearly dependent.

     Equivalents: Magma V2.30 `VectorSpaceWithBasis`. *)
  val withBasis : 'a RingCtx.field_ctx * int * 'a vector list -> 'a t

  (* `innerProductSpace (ctx, gram)` creates `K^n` equipped with ambient `n`-by-`n` bilinear inner-product matrix `gram`.

     Raises: `MathError.Error` with `DimensionMismatch` if `gram` is non-square.

     Equivalents: Magma V2.30 `VectorSpace(K, n, F)`. *)
  val innerProductSpace : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a t

  (* `withInnerProduct (v, gram)` attaches ambient `degree v`-by-`degree v` inner-product matrix `gram` to `v`.

     Raises: `MathError.Error` with `DimensionMismatch` if `gram` is not `degree v` square. *)
  val withInnerProduct : 'a t * 'a MatCtx.mat -> 'a t

  (* ---- Inspection and element operations ---- *)

  (* `field v` returns the underlying `RingCtx.field_ctx` of `v`. *)
  val field : 'a t -> 'a RingCtx.field_ctx

  (* `dimension v` returns `dim_K(v)`.

     Equivalents: Magma V2.30 `Dimension`. *)
  val dimension : 'a t -> int

  (* `degree v` returns the ambient row-vector length `n` of `v`.

     Equivalents: Magma V2.30 `Degree`. *)
  val degree : 'a t -> int

  (* `isAbstract v` returns `true` iff `v` was constructed as an abstract space. *)
  val isAbstract : 'a t -> bool

  (* `basis v` returns the active basis vectors of `v` (canonical RREF unless constructed via `withBasis`).

     Equivalents: Magma V2.30 `Basis`. *)
  val basis : 'a t -> 'a vector vector

  (* `basisMatrix v` returns the `(dimension v)`-by-`(degree v)` matrix whose rows are `basis v`.

     Equivalents: Magma V2.30 `BasisMatrix`. *)
  val basisMatrix : 'a t -> 'a MatCtx.mat

  (* `echelonBasis v` returns the canonical reduced row-echelon basis of `v`.

     Equivalents: Magma V2.30 `EchelonForm`. *)
  val echelonBasis : 'a t -> 'a vector vector

  (* `pivots v` returns the strictly increasing pivot column indices of `echelonBasis v`. *)
  val pivots : 'a t -> int vector

  (* `zero v` returns the zero vector of length `degree v`. *)
  val zero : 'a t -> 'a vector

  (* `equal (u, w)` returns `true` iff `u` and `w` represent the same subspace in the same ambient degree. *)
  val equal : 'a t * 'a t -> bool

  (* `isSubspace (u, v)` returns `true` iff `u` is contained in `v`.

     Equivalents: Magma V2.30 `subset`. *)
  val isSubspace : 'a t * 'a t -> bool

  (* `member (v, x)` tests whether row vector `x` belongs to `v`.

     Equivalents: Magma V2.30 `in`. *)
  val member : 'a t * 'a vector -> bool

  (* `coordinatesOpt (v, x)` returns `SOME c` with `x = sum c_i * b_i` in `basis v`, or `NONE` if `x` is not in `v`.

     Equivalents: Magma V2.30 `Coordinates`. *)
  val coordinatesOpt : 'a t * 'a vector -> 'a vector option

  (* `coordinates (v, x)` returns the coordinate vector of `x` relative to `basis v`.

     Raises: `MathError.Error` with `Domain` if `x` is not in `v`.

     Equivalents: Magma V2.30 `Coordinates`. *)
  val coordinates : 'a t * 'a vector -> 'a vector

  (* `fromCoordinates (v, c)` forms the linear combination `sum c_i * b_i` of `basis v`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length c <> dimension v`. *)
  val fromCoordinates : 'a t * 'a vector -> 'a vector

  (* ---- Subspaces, sums, intersections, complements, quotients, direct sums, duals, and Hom ---- *)

  (* `subspace (v, gens)` forms the subspace of `v` spanned by `gens` (inheriting any inner product of `v`).

     Raises: `MathError.Error` with `Domain` if any generator does not belong to `v`.

     Equivalents: Magma V2.30 `sub`. *)
  val subspace : 'a t * 'a vector list -> 'a t

  (* `sum (u, w)` computes the subspace sum `u + w` inside their common ambient space.

     Raises: `MathError.Error` with `DimensionMismatch` or `RingMismatch` if incompatible.

     Equivalents: Magma V2.30 `+` on subspaces. *)
  val sum : 'a t * 'a t -> 'a t

  (* `meet (u, w)` computes the exact subspace intersection `u cap w`.

     Raises: `MathError.Error` with `DimensionMismatch` or `RingMismatch` if incompatible.

     Equivalents: Magma V2.30 `meet`. *)
  val meet : 'a t * 'a t -> 'a t

  (* `complement (v, u)` computes a complementary subspace `c` of `u` inside `v` (`u + c = v`, `u cap c = 0`).

     Raises: `MathError.Error` with `Domain` if `u` is not a subspace of `v`.

     Equivalents: Magma V2.30 `Complement`. *)
  val complement : 'a t * 'a t -> 'a t

  (* `quotient (v, u)` computes `v / u` with canonical `MathMap.hom` projection and right-inverse section `lift`.

     Raises: `MathError.Error` with `Domain` if `u` is not a subspace of `v`.

     Equivalents: Magma V2.30 `quo`. *)
  val quotient : 'a t * 'a t -> {
    quot : 'a t,
    projection : ('a vector, 'a vector) MathMap.hom,
    lift : 'a vector -> 'a vector
  }

  (* `directSum (u, w)` forms the external direct sum `u (+) w` with canonical embeddings and projections.

     Raises: `MathError.Error` with `RingMismatch` if fields differ.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSum : 'a t * 'a t -> {
    space : 'a t,
    inj1 : ('a vector, 'a vector) MathMap.hom,
    inj2 : ('a vector, 'a vector) MathMap.hom,
    proj1 : ('a vector, 'a vector) MathMap.hom,
    proj2 : ('a vector, 'a vector) MathMap.hom
  }

  (* `directSumList ctx vs` forms the external direct sum of `vs` over `ctx` with canonical embeddings and projections.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSumList : 'a RingCtx.field_ctx -> 'a t list -> {
    space : 'a t,
    embeddings : ('a vector, 'a vector) MathMap.hom list,
    projections : ('a vector, 'a vector) MathMap.hom list
  }

  (* `dual v` constructs the dual space `V* = Hom_K(V, K)` with covector evaluation and subspace annihilator.

     Equivalents: Magma V2.30 `Dual`. *)
  val dual : 'a t -> {
    dual : 'a t,
    eval : 'a vector * 'a vector -> 'a,
    annihilator : 'a t -> 'a t
  }

  (* `homSpace (u, w)` constructs the homomorphism space `Hom_K(u, w)` with matrix and `MathMap.hom` conversions.

     Raises: `MathError.Error` with `RingMismatch` if fields differ.

     Equivalents: Magma V2.30 `Hom`. *)
  val homSpace : 'a t * 'a t -> 'a hom_space

  (* ---- Inner-product space operations ---- *)

  (* `innerProduct (v, x, y)` evaluates the bilinear inner product `x * F * y^T` of `x, y` in `v`.

     Raises: `MathError.Error` with `DimensionMismatch` if lengths differ from `degree v`.

     Equivalents: Magma V2.30 `InnerProduct`. *)
  val innerProduct : 'a t * 'a vector * 'a vector -> 'a

  (* `ambientForm v` returns the ambient `degree v`-by-`degree v` bilinear form matrix (`I_n` by default). *)
  val ambientForm : 'a t -> 'a MatCtx.mat

  (* `gramMatrix v` returns the `(dimension v)`-by-`(dimension v)` Gram matrix `B * F * B^T` of `basis v`.

     Equivalents: Magma V2.30 `GramMatrix`. *)
  val gramMatrix : 'a t -> 'a MatCtx.mat

  (* `orthogonalComplement (v, u)` computes `{x in v : innerProduct (v, x, y) = 0 for all y in u}`.

     Raises: `MathError.Error` with `DimensionMismatch` or `RingMismatch` if incompatible.

     Equivalents: Magma V2.30 `OrthogonalComplement`. *)
  val orthogonalComplement : 'a t * 'a t -> 'a t

  (* `orthogonalBasis v` computes an orthogonal basis of `v` for symmetric bilinear forms, or `NONE` if none exists.

     In characteristic `2`, a symmetric bilinear form admits an orthogonal basis iff it is zero or non-alternating.
     In characteristic `<> 2`, every symmetric bilinear form admits an orthogonal basis.

     Equivalents: Magma V2.30 `OrthogonalizeGram`. *)
  val orthogonalBasis : 'a t -> 'a vector vector option
end
