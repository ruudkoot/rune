(* Typed Magma V2.30 matrix algebra facade (`H92`: `AlgMat`), wrapping
   `MAT_ALG` over arbitrary runtime `'k RingCtx.field_ctx`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H92` (`Matrix Algebras`), `MatrixAlgebra`,
   `Subalgebra`, `Degree`, `Dimension`, `Basis`, `Centralizer`, `Centre`,
   `JacobsonRadical`, `CentralIdempotents`, `PrimitiveIdempotents`,
   `WedderburnDecomposition`, `MinimalPolynomial`, `CharacteristicPolynomial`. *)
signature MAGMA_ALG_MAT =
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

  (* Matrix algebra handle (`MAT_ALG.t`, refined via `where type`). *)
  type 'k alg

  (* Finite-field Wedderburn decomposition matching `MAT_ALG.wedderburn_decomp`. *)
  type 'k wedderburn_block = {
    basis : 'k MatCtx.mat vector,
    idempotent : 'k MatCtx.mat,
    matrixDeg : int,
    fieldDeg : int,
    dim : int
  }

  (* Full Wedderburn summary matching `MAT_ALG.wedderburn_decomp`. *)
  type 'k wedderburn_decomp = {
    radicalBasis : 'k MatCtx.mat vector,
    blocks : 'k wedderburn_block list,
    isSemisimple : bool
  }

  (* ---- Construction, inspection, and structural decomposition ---- *)

  (* `MatrixAlgebra bdg (ctx, n)` builds the full matrix algebra `M_n(K)`. *)
  val MatrixAlgebra : budget -> 'k RingCtx.field_ctx * int -> 'k alg

  (* `MatrixSubalgebra bdg (ctx, n, gens)` spins the unital enveloping subalgebra `<I_n, gens> <= M_n(K)`. *)
  val MatrixSubalgebra : budget -> 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -> 'k alg

  (* `Degree a` returns matrix size `n`. *)
  val Degree : 'k alg -> int

  (* `Dimension a` returns `dim_K(a)`. *)
  val Dimension : 'k alg -> int

  (* `Basis a` returns the spun matrix basis of `a`. *)
  val Basis : 'k alg -> 'k MatCtx.mat vector

  (* `IsMember (m, a)` tests whether `m` belongs to `a`. *)
  val IsMember : 'k MatCtx.mat * 'k alg -> bool

  (* `MinimalPolynomial (a, m)` computes the minimal polynomial of `m` over the base field of `a`. *)
  val MinimalPolynomial : 'k alg * 'k MatCtx.mat -> 'k PolyCtx.poly

  (* `CharacteristicPolynomial (a, m)` computes the characteristic polynomial of `m`. *)
  val CharacteristicPolynomial : 'k alg * 'k MatCtx.mat -> 'k PolyCtx.poly

  (* `Centralizer bdg a` computes `C_{M_n(K)}(a)`. *)
  val Centralizer : budget -> 'k alg -> 'k alg

  (* `Centre bdg a` computes `Z(a)`. *)
  val Centre : budget -> 'k alg -> 'k alg

  (* `JacobsonRadical bdg a` returns a basis of `J(a)`. *)
  val JacobsonRadical : budget -> 'k alg -> 'k MatCtx.mat vector

  (* `CentralIdempotents bdg factorPoly a` returns central primitive idempotents of `a`. *)
  val CentralIdempotents : budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k alg -> 'k MatCtx.mat list

  (* `PrimitiveIdempotentsFinite bdg ffCtx (rng, a)` computes a complete orthogonal set of primitive idempotents over `ffCtx`. *)
  val PrimitiveIdempotentsFinite :
      budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k alg -> 'k MatCtx.mat list * Random.gen

  (* `WedderburnDecompositionFinite bdg ffCtx (rng, a)` decomposes finite-field `a / J(a)` into simple matrix blocks. *)
  val WedderburnDecompositionFinite :
      budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k alg -> 'k wedderburn_decomp * Random.gen
end
