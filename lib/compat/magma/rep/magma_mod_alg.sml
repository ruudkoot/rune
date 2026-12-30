(* Typed Magma V2.30 algebra-module and MeatAxe compatibility facade (`H99`:
   `ModAlg` / `ModGrp`), dispatching directly to `ModAlg` and `MeatAxe`.

   Implements: MAGMA_MOD_ALG where type 'k mod_t = 'k ModAlg.t *)
structure MagmaModAlg :>
  MAGMA_MOD_ALG where type 'k mod_t = 'k ModAlg.t =
struct
  type budget = NcalgBudget.t
  type 'k mod_t = 'k ModAlg.t
  type 'k subspace = 'k ModAlg.subspace
  type 'k lattice_node = 'k MeatAxe.lattice_node

  val RModule = ModAlg.fromActionMatrices
  val GModule = ModAlg.fromGroupActionMatrices
  val PermutationModule = ModAlg.permutationModule
  val Dimension = ModAlg.dim
  val ActionGenerators = ModAlg.actionMatrices

  fun Submodule (m : 'k mod_t, rows : 'k MatCtx.mat) : 'k mod_t * 'k MatCtx.mat =
    let
      val sub = ModAlg.spinSubspace (m, rows)
      val {subMod, inclusion} = ModAlg.submodule (m, sub)
    in
      (subMod, #matrix inclusion)
    end

  fun QuotientModule (m : 'k mod_t, sub : 'k subspace) : 'k mod_t * 'k MatCtx.mat =
    let
      val {quot, projection} = ModAlg.quotient (m, sub)
    in
      (quot, #matrix projection)
    end

  fun DirectSum (ms : 'k mod_t list) : 'k mod_t =
    #module (ModAlg.directSum ms)

  val Dual = ModAlg.dual
  val TensorProduct = ModAlg.tensorProduct
  val ExteriorPower = ModAlg.exteriorPower
  val SymmetricPower = ModAlg.symmetricPower

  fun AHom (bdg : budget) (pair : 'k mod_t * 'k mod_t) : 'k MatCtx.mat list =
    #basis (ModAlg.homSpace bdg pair)

  fun GHom (bdg : budget) (pair : 'k mod_t * 'k mod_t) : 'k MatCtx.mat list =
    #basis (ModAlg.homSpace bdg pair)

  fun EndomorphismAlgebra (bdg : budget) (m : 'k mod_t) : 'k MatCtx.mat list * 'k MatCtx.mat vector =
    let
      val {basis, mulTables, ...} = ModAlg.endomorphismRing bdg m
    in
      (basis, mulTables)
    end

  fun Meataxe
        (bdg : budget)
        (ffCtx : 'k RingCtx.finite_field_ctx)
        (mode : MathError.rand_mode)
        (arg : Random.gen * 'k mod_t)
        : 'k subspace option * MathError.provenance * Random.gen =
    let
      val ({value, provenance}, rng') = MeatAxe.split bdg ffCtx mode arg
      val subOpt =
        case value of
          MeatAxe.Irreducible => NONE
        | MeatAxe.ProperSubmodule s => SOME s
    in
      (subOpt, provenance, rng')
    end

  val IsIrreducible = MeatAxe.isIrreducible

  fun IsAbsolutelyIrreducible
        (bdg : budget)
        (ffCtx : 'k RingCtx.finite_field_ctx)
        (arg : Random.gen * 'k mod_t)
        : bool * int * 'k MatCtx.mat option * Random.gen =
    let
      val ({isAbsIrred, splittingDeg, endoGenOpt}, rng') =
        MeatAxe.isAbsolutelyIrreducible bdg ffCtx arg
    in
      (isAbsIrred, splittingDeg, endoGenOpt, rng')
    end

  val Constituents = MeatAxe.constituents

  fun CompositionFactors
        (bdg : budget)
        (ffCtx : 'k RingCtx.finite_field_ctx)
        (arg : Random.gen * 'k mod_t)
        : ('k mod_t * int) list * Random.gen =
    let
      val (cfs, rng') = MeatAxe.compositionFactors bdg ffCtx arg
    in
      (List.map (fn {module, mult} => (module, mult)) cfs, rng')
    end

  fun CompositionSeries
        (bdg : budget)
        (ffCtx : 'k RingCtx.finite_field_ctx)
        (arg : Random.gen * 'k mod_t)
        : 'k mod_t list * 'k MatCtx.mat * Random.gen =
    let
      val ({factors, basis, ...}, rng') = MeatAxe.compositionSeries bdg ffCtx arg
    in
      (factors, basis, rng')
    end

  val SubmoduleLattice = MeatAxe.submoduleLattice

  fun IndecomposableSummands
        (bdg : budget)
        (ffCtx : 'k RingCtx.finite_field_ctx)
        (arg : Random.gen * 'k mod_t)
        : 'k mod_t list * 'k MatCtx.mat * Random.gen =
    let
      val ({summands, basis, ...}, rng') = MeatAxe.indecomposableSummands bdg ffCtx arg
    in
      (summands, basis, rng')
    end

  fun IsIsomorphic
        (bdg : budget)
        (ffCtx : 'k RingCtx.finite_field_ctx)
        (arg : Random.gen * 'k mod_t * 'k mod_t)
        : bool * 'k MatCtx.mat option * Random.gen =
    let
      val (matOpt, rng') = MeatAxe.isIsomorphic bdg ffCtx arg
    in
      (Option.isSome matOpt, matOpt, rng')
    end
end
