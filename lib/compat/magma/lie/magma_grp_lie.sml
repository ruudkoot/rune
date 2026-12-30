(* Typed Magma V2.30 group of Lie type compatibility facade (`H113`:
   `MagmaGrpLie`), dispatching directly to `GroupOfLieType`.

   Implements: MAGMA_GRP_LIE where type root_dtm = RootDatum.t and type weyl_grp = CoxeterGroup.t and type 'k grp = 'k GroupOfLieType.t and type 'k elt = 'k GroupOfLieType.elt and type ('g, 'k) grp_rep = ('g, 'k) GrpRep.t *)
structure MagmaGrpLie :>
  MAGMA_GRP_LIE
    where type root_dtm = RootDatum.t
    and type weyl_grp = CoxeterGroup.t
    and type 'k grp = 'k GroupOfLieType.t
    and type 'k elt = 'k GroupOfLieType.elt
    and type ('g, 'k) grp_rep = ('g, 'k) GrpRep.t =
struct
  type budget = LieBudget.t
  type root_dtm = RootDatum.t
  type weyl_grp = CoxeterGroup.t
  type 'k grp = 'k GroupOfLieType.t
  type 'k elt = 'k GroupOfLieType.elt
  type 'k bruhat_form = 'k GroupOfLieType.bruhat_form
  type ('g, 'k) grp_rep = ('g, 'k) GrpRep.t

  val DefaultBudget = LieBudget.default

  val GroupOfLieType = GroupOfLieType.make
  val GroupOfLieTypeByName = GroupOfLieType.fromName

  fun TwistedGroupOfLieType (bdg : budget)
        (rd : root_dtm, ctx : 'k RingCtx.field_ctx, fieldAuto : 'k -> 'k, autoOrder : int) : 'k grp =
    GroupOfLieType.twisted bdg {
      datum = rd,
      field = ctx,
      fieldAuto = fieldAuto,
      autoOrder = autoOrder
    }

  val GroupOfLieTypeFinite = GroupOfLieType.overFiniteField
  val RootDatum = GroupOfLieType.rootDatum
  val BaseRing = GroupOfLieType.field
  val WeylGroup = GroupOfLieType.weylGroup
  val Identity = GroupOfLieType.identity
  val RootSubgroupElement = GroupOfLieType.rootSubgroupElt
  val TorusElement = GroupOfLieType.torusElt
  val WeylElement = GroupOfLieType.weylElt
  val Bruhat = GroupOfLieType.bruhatForm
  val Mul = GroupOfLieType.mul
  val Inv = GroupOfLieType.inv
  val Order = GroupOfLieType.orderFinite
  val FactoredOrder = GroupOfLieType.factoredOrderFinite
  val StandardRepresentation = GroupOfLieType.standardRepresentation
  val AdjointRepresentation = GroupOfLieType.adjointRepresentation
  val HighestWeightRepresentation = GroupOfLieType.highestWeightRepresentation
  val FrobeniusMap = GroupOfLieType.frobeniusMap
  val GraphAutomorphism = GroupOfLieType.graphAutomorphism
end
