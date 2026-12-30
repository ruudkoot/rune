(* Typed Magma V2.30 non-associative algebra facade (`H98`), wrapping
   `NON_ASSOC_ALG` composition/octonion algebras, triality, Jordan algebras,
   and 27-dimensional exceptional Albert algebras `H_3(O)`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H98` (`Non-Associative Algebras`),
   `CompositionAlgebra`, `OctonionAlgebra`, `SplitOctonionAlgebra`,
   `JordanAlgebra`, `SpinFactor`, `AlbertAlgebra`, `GenericMinimalPolynomial`,
   `GenericTrace`, `GenericNorm`, `PeirceDecomposition`, `Triality`. *)
signature MAGMA_ALG_NASS =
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

  (* Composition/octonion algebra (`NON_ASSOC_ALG.composition_alg`, refined via `where type`). *)
  type 'k comp_alg

  (* Jordan/Albert algebra (`NON_ASSOC_ALG.jordan_alg`, refined via `where type`). *)
  type 'k jordan_alg

  (* Generic minimal polynomial summary matching `NON_ASSOC_ALG.generic_min_poly`. *)
  type 'k generic_min_poly = {
    degree : int,
    poly : 'k PolyCtx.poly,
    trace : 'k,
    quadTraceOpt : 'k option,
    cubicNormOpt : 'k option
  }

  (* Jordan Peirce decomposition matching `NON_ASSOC_ALG.jordan_peirce`. *)
  type 'k jordan_peirce = {
    idempotent : 'k vector,
    j0 : 'k VecSpace.t,
    jHalf : 'k VecSpace.t,
    j1 : 'k VecSpace.t
  }

  (* Triality triple matching `NON_ASSOC_ALG.triality_triple`. *)
  type 'k triality_triple = {
    g1 : 'k MatCtx.mat,
    g2 : 'k MatCtx.mat,
    g3 : 'k MatCtx.mat
  }

  (* ---- Composition, octonion, Jordan, and Albert algebra intrinsics ---- *)

  (* `CompositionAlgebra (ctx, params)` builds the Cayley-Dickson composition algebra for `params`. *)
  val CompositionAlgebra : 'k RingCtx.field_ctx * 'k list -> 'k comp_alg

  (* `OctonionAlgebra (ctx, params)` constructs the 8-dimensional octonion algebra `O(a, b, c)`. *)
  val OctonionAlgebra : 'k RingCtx.field_ctx * ('k * 'k * 'k) -> 'k comp_alg

  (* `SplitOctonionAlgebra ctx` constructs the split Zorn octonion algebra over `ctx`. *)
  val SplitOctonionAlgebra : 'k RingCtx.field_ctx -> 'k comp_alg

  (* `OctonionMul (oct, x, y)` multiplies octonions `x` and `y`. *)
  val OctonionMul : 'k comp_alg * 'k vector * 'k vector -> 'k vector

  (* `OctonionNorm (oct, x)` evaluates the multiplicative quadratic norm `N(x)`. *)
  val OctonionNorm : 'k comp_alg * 'k vector -> 'k

  (* `OctonionConjugate (oct, x)` computes `bar(x)`. *)
  val OctonionConjugate : 'k comp_alg * 'k vector -> 'k vector

  (* `TrialityFromUnit (oct, u)` builds the Moufang triality triple for unit octonion `u`. *)
  val TrialityFromUnit : 'k comp_alg * 'k vector -> 'k triality_triple

  (* `JordanAlgebra (ctx, assocTables)` constructs the special Jordan algebra `A^+`. *)
  val JordanAlgebra : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -> 'k jordan_alg

  (* `SpinFactor (ctx, gramMat)` constructs the spin-factor Jordan algebra `K (+) V`. *)
  val SpinFactor : 'k RingCtx.field_ctx * 'k MatCtx.mat -> 'k jordan_alg

  (* `AlbertAlgebra (oct, weights)` constructs the 27-dimensional Albert algebra `H_3(oct, weights)`. *)
  val AlbertAlgebra : 'k comp_alg * ('k * 'k * 'k) -> 'k jordan_alg

  (* `SplitAlbertAlgebra ctx` constructs the 27-dimensional split Albert algebra `H_3(O_split)`. *)
  val SplitAlbertAlgebra : 'k RingCtx.field_ctx -> 'k jordan_alg

  (* `JordanMul (j, x, y)` computes the Jordan product `x o y`. *)
  val JordanMul : 'k jordan_alg * 'k vector * 'k vector -> 'k vector

  (* `GenericMinimalPolynomial (j, x)` returns the generic minimal polynomial and trace/norm invariants of `x`. *)
  val GenericMinimalPolynomial : 'k jordan_alg * 'k vector -> 'k generic_min_poly

  (* `GenericTrace (j, x)` returns the generic trace `T(x)`. *)
  val GenericTrace : 'k jordan_alg * 'k vector -> 'k

  (* `GenericNorm (j, x)` returns the cubic generic norm `N(x)` on Albert algebras. *)
  val GenericNorm : 'k jordan_alg * 'k vector -> 'k

  (* `PeirceDecomposition (j, e)` computes `J = J_0(e) (+) J_{1/2}(e) (+) J_1(e)` for idempotent `e`. *)
  val PeirceDecomposition : 'k jordan_alg * 'k vector -> 'k jordan_peirce

  (* `DerivationAlgebra bdg j` computes a basis of `Der(j)` (`F_4` for Albert algebras). *)
  val DerivationAlgebra : budget -> 'k jordan_alg -> 'k MatCtx.mat list
end
