(* Group cohomology and extensions (`H75`) over finite fields, `Z`, and `Z/mZ`
   via Holt's cohomology module.

   Computes `H^0`, `H^1`, and `H^2` over `MatCtx` and `SparseExactCore`,
   verifies 1- and 2-cocycles, constructs split, general, and distinct
   extensions up to `Aut(G) x Aut(M)`, and computes inflation, restriction,
   and corestriction maps.

   Area: Mathematics

   Equivalents: Magma V2.30 `H75` (`Cohomology and Extensions`),
   `CohomologyModule`, `CohomologyGroup`, `CohomologyDimension`, `Extension`,
   `SplitExtension`, `Extensions`, `DistinctExtensions`, `Inflation`,
   `Restriction`, `Corestriction`; GAP 4.12.1 `cohomolo`, `HAP`. *)
signature GROUP_COHOM =
sig
  (* ---- Types ---- *)

  (* Explicit group-theory resource budget matching `GROUP_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_group

  (* Finite soluble PC group handle (`PC_GROUP.t`, refined via `where type`). *)
  type pc_group

  (* Finitely presented group handle (`FP_GROUP.t`, refined via `where type`). *)
  type fp_group

  (* Immutable Holt cohomology module pairing a finite group `G` with a right `G`-module `M`. *)
  type 'r cohom_mod

  (* Explicit 1-cocycle or 2-cocycle coordinate vector over coefficient ring `'r`. *)
  type 'r cocycle = 'r vector

  (* Cohomology group `H^n(G, M)` over `Z` or `Z/mZ` as an `AbelianGroup.t` with cocycle basis. *)
  type int_cohom_group = {
    group : AbelianGroup.t,
    basis : IntInf.int vector list
  }

  (* Cohomology vector space `H^n(G, M)` over a finite field `F_q`. *)
  type 'a ff_cohom_group = {
    dim : int,
    basis : 'a vector list
  }

  (* ---- Cohomology module constructors ---- *)

  (* `fromPermFF ctx (g, dim, actionMats)` builds a cohomology module for `g` acting on `(F_q)^dim` by row mats.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `actionMats` fails group relations or size.

     Equivalents: Magma V2.30 `CohomologyModule(G, M)`. *)
  val fromPermFF : 'a RingCtx.finite_field_ctx -> perm_group * int * 'a MatCtx.mat list -> 'a cohom_mod

  (* `fromPermInt (g, dim, actionMats)` builds an integral `Z`-module cohomology object for `g` on `Z^dim`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on invalid unimodular action matrices. *)
  val fromPermInt : perm_group * int * IntMat.t list -> IntInf.int cohom_mod

  (* `fromPermMod (g, dim, modulus, actionMats)` builds a `(Z/modulus Z)^dim` cohomology module for `g`.

     Raises: `MathError.Error` with `Domain` if `modulus <= 1` or action matrices violate group relations. *)
  val fromPermMod : perm_group * int * IntInf.int * IntMat.t list -> IntInf.int cohom_mod

  (* `fromPcFF ctx (g, dim, actionMats)` builds an `F_q`-module cohomology object for soluble PC group `g`. *)
  val fromPcFF : 'a RingCtx.finite_field_ctx -> pc_group * int * 'a MatCtx.mat list -> 'a cohom_mod

  (* `fromPcInt (g, dim, actionMats)` builds a `Z`-module cohomology object for soluble PC group `g`. *)
  val fromPcInt : pc_group * int * IntMat.t list -> IntInf.int cohom_mod

  (* `moduleDim cm` returns the rank/dimension of the coefficient module `M`. *)
  val moduleDim : 'r cohom_mod -> int

  (* ---- Cohomology groups H^0, H^1, H^2 and cocycle verification ---- *)

  (* `h0FF bdg ctx cm` computes `H^0(G, M) = M^G` over finite field `ctx`.

     Equivalents: Magma V2.30 `CohomologyGroup(CM, 0)`. *)
  val h0FF : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> 'a ff_cohom_group

  (* `h1FF bdg ctx cm` computes `H^1(G, M) = Der(G, M) / InnDer(G, M)` over finite field `ctx`.

     Equivalents: Magma V2.30 `CohomologyGroup(CM, 1)`. *)
  val h1FF : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> 'a ff_cohom_group

  (* `h2FF bdg ctx cm` computes `H^2(G, M)` over finite field `ctx` via presentation relations.

     Equivalents: Magma V2.30 `CohomologyGroup(CM, 2)`. *)
  val h2FF : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> 'a ff_cohom_group

  (* `h0Int bdg cm` computes `H^0(G, M)` over `Z` or `Z/mZ`. *)
  val h0Int : budget -> IntInf.int cohom_mod -> int_cohom_group

  (* `h1Int bdg cm` computes `H^1(G, M)` over `Z` or `Z/mZ`. *)
  val h1Int : budget -> IntInf.int cohom_mod -> int_cohom_group

  (* `h2Int bdg cm` computes `H^2(G, M)` over `Z` or `Z/mZ`. *)
  val h2Int : budget -> IntInf.int cohom_mod -> int_cohom_group

  (* `verifyOneCocycle ctx (cm, z)` checks the 1-cocycle identity `z(x * y) = z(x)^y + z(y)` directly. *)
  val verifyOneCocycle : 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a cocycle -> bool

  (* `verifyTwoCocycle ctx (cm, z)` checks the 2-cocycle identity and group-extension associativity directly. *)
  val verifyTwoCocycle : 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a cocycle -> bool

  (* ---- Group extensions and functorial maps ---- *)

  (* `splitExtension bdg ctx cm` constructs the split extension `M :| G` as a finitely presented group.

     Equivalents: Magma V2.30 `SplitExtension`. *)
  val splitExtension : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> fp_group

  (* `extension bdg ctx (cm, c)` constructs the extension of `M` by `G` defined by 2-cocycle `c`.

     Raises: `MathError.Error` with `Domain` if `c` is not a valid 2-cocycle.

     Equivalents: Magma V2.30 `Extension`. *)
  val extension : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod * 'a cocycle -> fp_group

  (* `extensions bdg ctx cm` constructs one extension per element of `H^2(G, M)` within `bdg`.

     Raises: `MathError.Error` with `Budget` if `|H^2|` exceeds `#maxSubgroups bdg`.

     Equivalents: Magma V2.30 `Extensions`. *)
  val extensions : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> fp_group list

  (* `distinctExtensions bdg ctx cm` returns isomorphism-distinct extensions via `Aut(G) x Aut(M)` orbits on `H^2`.

     Equivalents: Magma V2.30 `DistinctExtensions`. *)
  val distinctExtensions : budget -> 'a RingCtx.finite_field_ctx -> 'a cohom_mod -> fp_group list

  (* `inflation bdg ctx args` computes the matrix of the inflation map `H^degree(G/N, M^N) -> H^degree(G, M)`.

     Equivalents: Magma V2.30 `Inflation`. *)
  val inflation :
      budget -> 'a RingCtx.finite_field_ctx
      -> {quotMod : 'a cohom_mod, fullMod : 'a cohom_mod, degree : int}
      -> 'a MatCtx.mat

  (* `restriction bdg ctx args` computes the matrix of the restriction map `H^degree(G, M) -> H^degree(H, M)`.

     Equivalents: Magma V2.30 `Restriction`. *)
  val restriction :
      budget -> 'a RingCtx.finite_field_ctx
      -> {fullMod : 'a cohom_mod, subMod : 'a cohom_mod, degree : int}
      -> 'a MatCtx.mat

  (* `corestriction bdg ctx args` computes the matrix of the corestriction map `H^degree(H, M) -> H^degree(G, M)`.

     Equivalents: Magma V2.30 `Corestriction`. *)
  val corestriction :
      budget -> 'a RingCtx.finite_field_ctx
      -> {subMod : 'a cohom_mod, fullMod : 'a cohom_mod, degree : int}
      -> 'a MatCtx.mat

  (* `sparseRelationMatrix ctx (cm, deg)` exposes the sparse coboundary/cocycle linear system for degree `deg`. *)
  val sparseRelationMatrix : 'a RingCtx.finite_field_ctx -> 'a cohom_mod * int -> 'a SparseExactCore.csr
end
