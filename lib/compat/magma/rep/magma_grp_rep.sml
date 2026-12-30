(* Typed Magma V2.30 abstract group representation facade (`H103`: `GrpRep`,
   new in V2.29), dispatching directly to `GrpRep`.

   Implements: MAGMA_GRP_REP where type ('g, 'k) rep = ('g, 'k) GrpRep.t *)
structure MagmaGrpRep :>
  MAGMA_GRP_REP where type ('g, 'k) rep = ('g, 'k) GrpRep.t =
struct
  type budget = NcalgBudget.t
  type ('g, 'k) rep = ('g, 'k) GrpRep.t

  val Representation = GrpRep.fromHom
  val TrivialRepresentation = GrpRep.trivial
  val PermutationRepresentation = GrpRep.permutationRep
  val Degree = GrpRep.degree
  val Evaluate = GrpRep.eval
  val Character = GrpRep.character
  val DirectSum = GrpRep.directSum
  val TensorProduct = GrpRep.tensorProduct
  val Dual = GrpRep.dual
  val ExteriorPower = GrpRep.exteriorPower
  val SymmetricPower = GrpRep.symmetricPower
  val Restriction = GrpRep.restrict
  val Induction = GrpRep.induce
  val Inflation = GrpRep.inflate

  fun HomomorphismSpace (bdg : budget) (pair : ('g, 'k) rep * ('g, 'k) rep) : 'k MatCtx.mat list =
    #basis (GrpRep.homSpace bdg pair)

  val IsIrreducibleFinite = GrpRep.isIrreducibleFinite

  fun IsEquivalentFinite
        (bdg : budget)
        (ffCtx : 'k RingCtx.finite_field_ctx)
        (arg : Random.gen * ('g, 'k) rep * ('g, 'k) rep)
        : bool * 'k MatCtx.mat option * Random.gen =
    let
      val (matOpt, rng') = GrpRep.isEquivalentFinite bdg ffCtx arg
    in
      (Option.isSome matOpt, matOpt, rng')
    end

  fun DecompositionFinite
        (bdg : budget)
        (ffCtx : 'k RingCtx.finite_field_ctx)
        (arg : Random.gen * ('g, 'k) rep)
        : ('g, 'k) rep list * 'k MatCtx.mat * Random.gen =
    let
      val ({summands, basis, ...}, rng') = GrpRep.decomposeFinite bdg ffCtx arg
    in
      (summands, basis, rng')
    end

  fun DecompositionMaschke
        (bdg : budget)
        (factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
        (r : ('g, 'k) rep)
        : ('g, 'k) rep list * 'k MatCtx.mat =
    let
      val {summands, basis, ...} = GrpRep.decomposeMaschke bdg factorPoly r
    in
      (summands, basis)
    end
end
