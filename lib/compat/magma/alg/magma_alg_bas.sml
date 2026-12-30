(* Typed Magma V2.30 basic algebra compatibility facade (`H94`: `AlgBas`),
   dispatching directly to `BasicAlg`.

   Implements: MAGMA_ALG_BAS where type 'k alg = 'k BasicAlg.t and type 'k mod_rep = 'k BasicAlg.mod_rep and type 'k proj_res = 'k BasicAlg.proj_resolution and type 'k cohom_ring = 'k BasicAlg.cohom_ring and type 'k a_inf_map = 'k BasicAlg.a_infinity_map *)
structure MagmaAlgBas :>
  MAGMA_ALG_BAS
    where type 'k alg = 'k BasicAlg.t
    and type 'k mod_rep = 'k BasicAlg.mod_rep
    and type 'k proj_res = 'k BasicAlg.proj_resolution
    and type 'k cohom_ring = 'k BasicAlg.cohom_ring
    and type 'k a_inf_map = 'k BasicAlg.a_infinity_map =
struct
  type budget = NcalgBudget.t
  type 'k alg = 'k BasicAlg.t
  type 'k mod_rep = 'k BasicAlg.mod_rep
  type 'k proj_res = 'k BasicAlg.proj_resolution
  type 'k cohom_ring = 'k BasicAlg.cohom_ring
  type 'k a_inf_map = 'k BasicAlg.a_infinity_map
  type quiver = BasicAlg.quiver
  type path = BasicAlg.path

  val BasicAlgebra = BasicAlg.fromQuiverRelations
  val BasicAlgebraPGroup = BasicAlg.fromPGroupAlgebra
  val Dimension = BasicAlg.dim
  val NumberOfProjectives = BasicAlg.numProjectives
  val CartanMatrix = BasicAlg.cartanMatrix
  val SimpleModule = BasicAlg.simpleModule
  val ProjectiveModule = BasicAlg.projectiveModule
  val InjectiveModule = BasicAlg.injectiveModule

  fun ProjectiveCover (a : 'k alg, m : 'k mod_rep)
        : 'k mod_rep * 'k MatCtx.mat * int vector =
    let
      val {cover, epimorphism, multiplicities} = BasicAlg.projectiveCover (a, m)
    in
      (cover, epimorphism, multiplicities)
    end

  val CompactProjectiveResolution = BasicAlg.projectiveResolution

  fun Ext (bdg : budget) (a : 'k alg, m : 'k mod_rep, n : 'k mod_rep, deg : int)
        : int * 'k MatCtx.mat list =
    let
      val {dim, cocycleBasis, ...} = BasicAlg.ext bdg (a, m, n, deg)
    in
      (dim, cocycleBasis)
    end

  fun Tor (bdg : budget) (a : 'k alg, m : 'k mod_rep, n : 'k mod_rep, deg : int)
        : int * 'k vector list =
    let
      val {dim, basis, ...} = BasicAlg.tor bdg (a, m, n, deg)
    in
      (dim, basis)
    end

  val CohomologyRing = BasicAlg.cohomologyRing
  val AInfinityRecord = BasicAlg.aInfinityMaps
end
