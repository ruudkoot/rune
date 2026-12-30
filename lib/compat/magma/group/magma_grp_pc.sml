(* Magma V2.30 typed compatibility facades for finite soluble PC groups (`H70`)
   and infinite polycyclic groups (`H81`), dispatching directly to `PcGroup`
   and `GpcGroup`. *)

(* Magma V2.30 finite soluble PC group compatibility facade (`H70`).

   Implements: MAGMA_GRP_PC where type grp = PcGroup.t and type elt = PcGroup.elt and type perm_grp = PermGroup.t *)
structure MagmaGrpPC :>
  MAGMA_GRP_PC
    where type grp = PcGroup.t
    and type elt = PcGroup.elt
    and type perm_grp = PermGroup.t =
struct
  type budget = GroupBudget.t
  type presentation = PcGroup.presentation
  type grp = PcGroup.t
  type elt = PcGroup.elt
  type perm_grp = PermGroup.t

  val PolycyclicGroup = PcGroup.fromPresentation

  fun PCGroup (bdg : budget) (g : perm_grp) : grp * (Perm.t, elt) MathMap.iso =
    let
      val {group, iso} = PcGroup.fromPermGroup bdg g
    in
      (group, iso)
    end

  val Order = PcGroup.order
  val PCGenerators = PcGroup.pcGens
  val ElementToSequence = PcGroup.exponents

  fun SpecialPresentation (bdg : budget) (g : grp) : grp * (elt, elt) MathMap.iso =
    let
      val {group, iso, ...} = PcGroup.specialPresentation bdg g
    in
      (group, iso)
    end

  val SylowSubgroup = PcGroup.sylowSubgroup
  val HallSubgroup = PcGroup.hallSubgroup
  val SylowBasis = PcGroup.sylowBasis
  val CarterSubgroup = PcGroup.carterSubgroup
  val FittingSubgroup = PcGroup.fittingSubgroup
  val FrattiniSubgroup = PcGroup.frattiniSubgroup
  val Complements = PcGroup.complements
  val ConjugacyClasses = PcGroup.conjugacyClasses
  val NormalSubgroups = PcGroup.normalSubgroups
  val MaximalSubgroups = PcGroup.maximalSubgroups

  fun Subgroups (bdg : budget) {OrderEqual, OrderDividing} (g : grp)
      : {subgroup : grp, order : IntInf.int, length : IntInf.int} list =
    PcGroup.subgroups bdg {orderEqual = OrderEqual, orderDividing = OrderDividing} g

  fun IsIsomorphic (bdg : budget) (g1 : grp, g2 : grp) : bool * (elt, elt) MathMap.iso option =
    case PcGroup.isIsomorphic bdg (g1, g2) of
      SOME iso => (true, SOME iso)
    | NONE => (false, NONE)

  fun Descendants (bdg : budget) {Group, StepSize, Class} : grp list =
    PcGroup.pGroupDescendants bdg {group = Group, stepSize = StepSize, pClass = Class}
end

(* Magma V2.30 infinite polycyclic group compatibility facade (`H81`).

   Implements: MAGMA_GRP_GPC where type grp = GpcGroup.t and type elt = GpcGroup.elt *)
structure MagmaGrpGPC :>
  MAGMA_GRP_GPC
    where type grp = GpcGroup.t
    and type elt = GpcGroup.elt =
struct
  type budget = GroupBudget.t
  type presentation = GpcGroup.presentation
  type grp = GpcGroup.t
  type elt = GpcGroup.elt

  val PolycyclicGroup = GpcGroup.fromPresentation
  val IsConsistent = GpcGroup.isConsistent
  val HirschNumber = GpcGroup.hirschNumber
  val IsFinite = GpcGroup.isFinite
  val OrderOpt = GpcGroup.orderOpt
  val Generators = GpcGroup.generators
  val ElementToSequence = GpcGroup.exponents

  fun IsMember (bdg : budget) (x : elt, g : grp) : bool =
    GpcGroup.member bdg (g, x)

  val IndexOpt = GpcGroup.indexOpt
  val FittingSubgroup = GpcGroup.fittingSubgroup
  val TorsionSubgroup = GpcGroup.torsionSubgroup
  val Centre = GpcGroup.center
  val Normalizer = GpcGroup.normalizer
  val Centralizer = GpcGroup.centralizerElem

  fun NilpotentQuotient (bdg : budget) (g : grp, c : int) : grp * (elt, elt) MathMap.hom =
    let
      val {quot, hom} = GpcGroup.nilpotentQuotient bdg (g, c)
    in
      (quot, hom)
    end
end
