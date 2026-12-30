(* Basic algebras (`H94`): Carlson path-tree basic algebras and quivers with
   admissible relations, projective resolutions, `Ext`, `Tor`, graded cohomology
   rings `Ext^*_A(S, S)`, and `A_infinity`-multiplication maps `m_k`.

   Follows Rune's global row-vector right-module convention (`v |-> v * M_a`)
   with 0-based vertex and arrow indexing, supporting finite `p`-group algebras
   `F_p[P]`, Morita-equivalent basic algebras, and homological perturbation.

   Area: Mathematics

   Equivalents: Magma V2.30 `H94` (`Basic Algebras`), `BasicAlgebra`,
   `ProjectiveModule`, `SimpleModule`, `InjectiveModule`, `ProjectiveCover`,
   `ProjectiveResolution`, `CompactProjectiveResolution`, `CohomologyRing`,
   `Ext`, `Tor`, `AInfinityRecord`, `MasseyProduct`; GAP `QPA`. *)
signature BASIC_ALG =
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

  (* Directed quiver arrow with 0-based identifier, source vertex, target vertex, and display name. *)
  type arrow = {
    id : int,
    source : int,
    target : int,
    name : string
  }

  (* Finite quiver `Q = (Q_0, Q_1)` with vertices `0 .. numVertices - 1`. *)
  type quiver = {
    numVertices : int,
    arrows : arrow vector
  }

  (* Oriented path in a quiver composed left-to-right (`arrows = []` is the stationary path at `startVertex`). *)
  type path = {
    startVertex : int,
    endVertex : int,
    arrows : int list
  }

  (* Linear combination of paths sharing start and end vertices (an admissible quiver relation). *)
  type 'k path_comb = (path * 'k) list

  (* Finite-dimensional basic algebra `A = KQ / I` stored in Carlson path-tree form. *)
  type 'k t

  (* Right `A`-module specified by vertex idempotent projections and arrow right-action matrices. *)
  type 'k mod_rep = {
    dim : int,
    vertexDims : int vector,
    idempotentMats : 'k MatCtx.mat vector,
    arrowMats : 'k MatCtx.mat vector
  }

  (* Compact minimal projective resolution `P_d -> ... -> P_1 -> P_0 -> M -> 0`. *)
  type 'k proj_resolution = {
    maxDegree : int,
    projMultiplicities : int vector vector,  (* `projMultiplicities[n][i]` = multiplicity of `P_i` in `P_n`. *)
    differentials : 'k MatCtx.mat vector,    (* Row-action differentials `d_n : P_n -> P_{n-1}` for `n = 1..maxDegree`. *)
    ranks : int vector,                      (* Total `K`-dimension `dim_K(P_n)` for `n = 0..maxDegree`. *)
    isMinimal : bool                         (* `true` iff `im(d_n) <= rad(P_{n-1})` for every `n >= 1`. *)
  }

  (* Computed `Ext^n_A(M, N)` space represented by cocycle matrices modulo coboundaries. *)
  type 'k ext_space = {
    degree : int,
    dim : int,
    cocycleBasis : 'k MatCtx.mat list,
    coboundaryDim : int
  }

  (* Computed `Tor_n^A(M, N)` vector space. *)
  type 'k tor_space = {
    degree : int,
    dim : int,
    basis : 'k vector list
  }

  (* Homogeneous generator of the graded cohomology ring `Ext^*_A(S, S)`. *)
  type 'k cohom_gen = {
    degree : int,
    name : string,
    cocycle : 'k MatCtx.mat
  }

  (* Truncated graded cohomology ring `Ext^*_A(M, M)` up to `maxDegree`. *)
  type 'k cohom_ring = {
    maxDegree : int,
    poincareSeries : int vector,
    generators : 'k cohom_gen list,
    cupProduct : (int * 'k vector) * (int * 'k vector) -> 'k vector,
    relations : (int * string) list
  }

  (* Higher `A_infinity`-multiplication map `m_k` of arity `k` and degree `2 - k` on `Ext^*`. *)
  type 'k a_infinity_map = {
    arity : int,
    maxTotalDeg : int,
    eval : (int * 'k vector) list -> 'k vector
  }

  (* ---- Construction and inspection ---- *)

  (* `fromQuiverRelations bdg (ctx, q, rels)` builds finite-dimensional `KQ / <rels>` as a Carlson basic algebra.

     Raises: `MathError.Error` with `Domain` or `Budget` if relations are non-admissible or quotient is infinite/oversized.

     Equivalents: Magma V2.30 `BasicAlgebra`. *)
  val fromQuiverRelations : budget -> 'k RingCtx.field_ctx * quiver * 'k path_comb list -> 'k t

  (* `fromProjectiveActions (ctx, numProj, actionMats)` builds a basic algebra directly from Carlson projective action matrices.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on invalid projective block structure.

     Equivalents: Magma V2.30 `BasicAlgebra` (matrix action form). *)
  val fromProjectiveActions : 'k RingCtx.field_ctx * int * 'k MatCtx.mat vector vector -> 'k t

  (* `fromPGroupAlgebra bdg (ffCtx, gCtx, gens)` constructs the local basic algebra `F_q[P]` for finite `p`-group `<gens>`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `<gens>` is not a `p`-group or exceeds `#maxGroupOrder bdg`.

     Equivalents: Magma V2.30 `BasicAlgebra(P, K)`. *)
  val fromPGroupAlgebra : budget -> 'k RingCtx.finite_field_ctx * 'g RingCtx.group_ctx * 'g list -> 'k t

  (* `field alg` returns the base `RingCtx.field_ctx`. *)
  val field : 'k t -> 'k RingCtx.field_ctx

  (* `quiverOf alg` returns the underlying Gabriel quiver `Q` of `alg`. *)
  val quiverOf : 'k t -> quiver

  (* `numProjectives alg` returns the number of vertices / isomorphism classes of simple modules.

     Equivalents: Magma V2.30 `NumberOfProjectives`. *)
  val numProjectives : 'k t -> int

  (* `dim alg` returns the total `K`-dimension `sum_i dim(P_i)` of `alg`.

     Equivalents: Magma V2.30 `Dimension`. *)
  val dim : 'k t -> int

  (* `projectiveDims alg` returns `#[dim(P_0), ..., dim(P_{r-1})]`. *)
  val projectiveDims : 'k t -> int vector

  (* `cartanMatrix alg` returns the `r x r` Cartan matrix `C_{ij} = [P_i : S_j] = dim(e_i A e_j)`.

     Equivalents: Magma V2.30 `CartanMatrix`. *)
  val cartanMatrix : 'k t -> IntMat.t

  (* `loewyLength alg` returns the nilpotency index `L` of `rad(alg)` (`rad(alg)^L = 0`). *)
  val loewyLength : 'k t -> int

  (* `toMulTables alg` exports the right-multiplication structure matrices of `alg`. *)
  val toMulTables : 'k t -> 'k MatCtx.mat vector

  (* `opposite alg` constructs the opposite basic algebra `alg^op` (reversing all quiver arrows).

     Equivalents: Magma V2.30 `OppositeAlgebra`. *)
  val opposite : 'k t -> 'k t

  (* ---- Modules: simple, projective, injective, radical, socle, and homomorphisms ---- *)

  (* `simpleModule (alg, i)` returns the 1-dimensional simple right `alg`-module `S_i` at vertex `i`.

     Raises: `MathError.Error` with `Domain` if `i` is out of range.

     Equivalents: Magma V2.30 `SimpleModule`. *)
  val simpleModule : 'k t * int -> 'k mod_rep

  (* `projectiveModule (alg, i)` returns the indecomposable projective right module `P_i = e_i * alg`.

     Raises: `MathError.Error` with `Domain` if `i` is out of range.

     Equivalents: Magma V2.30 `ProjectiveModule`. *)
  val projectiveModule : 'k t * int -> 'k mod_rep

  (* `injectiveModule (alg, i)` returns the indecomposable injective right module `I_i = Hom_K(alg * e_i, K)`.

     Raises: `MathError.Error` with `Domain` if `i` is out of range.

     Equivalents: Magma V2.30 `InjectiveModule`. *)
  val injectiveModule : 'k t * int -> 'k mod_rep

  (* `regularModule alg` returns the right regular module `alg_alg = (+) P_i`. *)
  val regularModule : 'k t -> 'k mod_rep

  (* `moduleDirectSum (alg, mods)` forms the direct sum of right `alg`-modules `mods`. *)
  val moduleDirectSum : 'k t * 'k mod_rep list -> 'k mod_rep

  (* `radicalOfModule (alg, m)` computes `rad(m) = m * rad(alg)` with its embedding basis matrix. *)
  val radicalOfModule : 'k t * 'k mod_rep -> {sub : 'k mod_rep, basis : 'k MatCtx.mat}

  (* `socleOfModule (alg, m)` computes `soc(m) = {v in m : v * rad(alg) = 0}` with its embedding basis matrix. *)
  val socleOfModule : 'k t * 'k mod_rep -> {sub : 'k mod_rep, basis : 'k MatCtx.mat}

  (* `topOfModule (alg, m)` computes the semisimple head `m / rad(m)` with canonical projection matrix. *)
  val topOfModule : 'k t * 'k mod_rep -> {quot : 'k mod_rep, projection : 'k MatCtx.mat}

  (* `projectiveCover (alg, m)` computes the minimal projective cover `P -> m -> 0`.

     Equivalents: Magma V2.30 `ProjectiveCover`. *)
  val projectiveCover : 'k t * 'k mod_rep -> {multiplicities : int vector, cover : 'k mod_rep, epimorphism : 'k MatCtx.mat}

  (* `syzygy (alg, m)` computes the first Heller syzygy `Omega^1(m) = ker(P -> m)`.

     Equivalents: Magma V2.30 `SyzygyModule`. *)
  val syzygy : 'k t * 'k mod_rep -> {syzygyMod : 'k mod_rep, embedding : 'k MatCtx.mat}

  (* `homSpace (alg, m, n)` computes a basis of `Hom_A(m, n)` via `SparseExactCore`.

     Equivalents: Magma V2.30 `AHom`. *)
  val homSpace : 'k t * 'k mod_rep * 'k mod_rep -> 'k MatCtx.mat list

  (* ---- Projective resolutions, Ext, Tor, cohomology ring, and A-infinity structure ---- *)

  (* `projectiveResolution bdg (alg, m, maxDeg)` builds the compact minimal projective resolution of `m` up to `maxDeg`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `maxDeg < 0` or `maxDeg > #maxResolutionDeg bdg`.

     Equivalents: Magma V2.30 `ProjectiveResolution`, `CompactProjectiveResolution`. *)
  val projectiveResolution : budget -> 'k t * 'k mod_rep * int -> 'k proj_resolution

  (* `resolutionToChainComplex (alg, res)` converts `res` into a validated `ChainComplex.field_complex`. *)
  val resolutionToChainComplex : 'k t * 'k proj_resolution -> 'k ChainComplex.field_complex

  (* `ext bdg (alg, m, n, deg)` computes `Ext^deg_A(m, n)` from a minimal projective resolution of `m`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `deg < 0` or `deg > #maxResolutionDeg bdg`.

     Equivalents: Magma V2.30 `Ext`. *)
  val ext : budget -> 'k t * 'k mod_rep * 'k mod_rep * int -> 'k ext_space

  (* `tor bdg (alg, m, n, deg)` computes `Tor_deg^A(m, n)` (`m` right module, `n` left module given via `alg^op`).

     Raises: `MathError.Error` with `Domain` or `Budget` if `deg < 0` or `deg > #maxResolutionDeg bdg`.

     Equivalents: Magma V2.30 `Tor`. *)
  val tor : budget -> 'k t * 'k mod_rep * 'k mod_rep * int -> 'k tor_space

  (* `cohomologyRing bdg (alg, m, maxDeg)` computes the graded Yoneda ring `Ext^*_A(m, m)` up to `maxDeg`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `maxDeg < 0` or `maxDeg > #maxResolutionDeg bdg`.

     Equivalents: Magma V2.30 `CohomologyRing`. *)
  val cohomologyRing : budget -> 'k t * 'k mod_rep * int -> 'k cohom_ring

  (* `aInfinityMaps bdg (alg, m, maxArity, maxTotalDeg)` computes higher `A_infinity`-products `m_2, ..., m_{maxArity}` on `Ext^*_A(m, m)`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `maxArity < 2` or degrees exceed `bdg`.

     Equivalents: Magma V2.30 `AInfinityRecord`, `MasseyProduct`. *)
  val aInfinityMaps : budget -> 'k t * 'k mod_rep * int * int -> 'k a_infinity_map list

  (* `verifyStasheff (ctx, maps, inputs)` verifies the `A_infinity` Stasheff identity on homogeneous `inputs`. *)
  val verifyStasheff : 'k RingCtx.field_ctx * 'k a_infinity_map list * (int * 'k vector) list -> bool
end
