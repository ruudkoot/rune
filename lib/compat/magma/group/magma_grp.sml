(* Magma V2.30 compatibility facades for generic, abelian, SLP, and black-box
   groups (`H64`, `H71`, `H77`, `H85`), dispatching directly to `GroupOps`,
   `AbelianGroup`, `SlpGroup`, and `BlackBoxGroup`. *)

(* Magma V2.30 generic group operations (`H64`) over `RingCtx.group_ctx`.

   Implements: MAGMA_GRP *)
structure MagmaGrp :> MAGMA_GRP =
struct
  type budget = GroupBudget.t

  val DefaultBudget : budget = GroupBudget.default

  val Conjugate = GroupOps.conjugate
  val Commutator = GroupOps.commutator
  val ElementOrder = GroupOps.elemOrder
  val Orbit = GroupOps.orbit
  val DirectProduct = GroupOps.directProductCtx
  val SemidirectProduct = GroupOps.semidirectProductCtx
end

(* Magma V2.30 typed abelian group compatibility facade (`H77`).

   Implements: MAGMA_GRP_AB *)
structure MagmaGrpAb :> MAGMA_GRP_AB =
struct
  fun AbelianGroup (invs : IntInf.int list) : AbelianGroup.t =
    AbelianGroup.fromInvariants (0, invs)

  val FreeAbelianGroup = AbelianGroup.freeAbelian
  val Invariants = AbelianGroup.invariants
  val PrimaryAbelianInvariants = AbelianGroup.primaryInvariants
  val TorsionFreeRank = AbelianGroup.freeRank
  val Order = AbelianGroup.order
  val Exponent = GroupOps.abelianExponent
  val TorsionSubgroup = AbelianGroup.torsionSubgroup

  fun SylowSubgroup (g : AbelianGroup.t, p : IntInf.int)
      : AbelianGroup.t * (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom =
    let
      val {sub, inclusion} = GroupOps.abelianSylowSubgroup (g, p)
    in
      (sub, inclusion)
    end

  fun Subgroups {IndexLimit, ExactIndex} (g : AbelianGroup.t) : AbelianGroup.subgroup list =
    AbelianGroup.subgroupList {bound = IndexLimit, exactIndex = ExactIndex} g

  val DirectSum = AbelianGroup.directSum
  val Generators = GroupOps.abelianGenerators
  val Hom = GroupOps.abelianHomToGroup

  fun IsIsomorphic (g1 : AbelianGroup.t, g2 : AbelianGroup.t)
      : bool * (AbelianGroup.elt, AbelianGroup.elt) MathMap.iso option =
    case GroupOps.abelianIsIsomorphic (g1, g2) of
      SOME iso => (true, SOME iso)
    | NONE => (false, NONE)
end

(* Magma V2.30 typed straight-line program group facade (`H85`).

   Implements: MAGMA_GRP_SLP where type grp = SlpGroup.group and type elt = SlpGroup.slp *)
structure MagmaGrpSLP :>
  MAGMA_GRP_SLP
    where type grp = SlpGroup.group
    and type elt = SlpGroup.slp =
struct
  type grp = SlpGroup.group
  type elt = SlpGroup.slp

  val SLPGroup = SlpGroup.makeGroup
  val Ngens = SlpGroup.rank
  val Generators = SlpGroup.generators
  val Id = SlpGroup.identity
  val Length = SlpGroup.length
  val Mul = SlpGroup.mul
  val Inv = SlpGroup.inv
  val Pow = SlpGroup.pow
  val Compress = SlpGroup.compress
  val Evaluate = SlpGroup.evaluate
  val EvaluateMany = SlpGroup.evaluateMany
end

(* Magma V2.30 typed black-box group and Product Replacement facade (`H71`).

   Implements: MAGMA_GRP_BB where type 'g grp = 'g BlackBoxGroup.t and type 'g proc = 'g BlackBoxGroup.random_process and type slp = SlpGroup.slp *)
structure MagmaGrpBB :>
  MAGMA_GRP_BB
    where type 'g grp = 'g BlackBoxGroup.t
    and type 'g proc = 'g BlackBoxGroup.random_process
    and type slp = SlpGroup.slp =
struct
  type budget = GroupBudget.t
  type 'g grp = 'g BlackBoxGroup.t
  type 'g proc = 'g BlackBoxGroup.random_process
  type slp = SlpGroup.slp

  val BlackBoxGroup = BlackBoxGroup.make
  val Generators = BlackBoxGroup.generators
  val IsAbelian = BlackBoxGroup.isAbelian

  fun RandomProcess {Slots, Scramble} (g : 'g grp, rng : Random.gen) : 'g proc * Random.gen =
    BlackBoxGroup.initRandomProcess
      {slots = Slots, scrambleSteps = Scramble, trackSlp = false}
      (g, rng)

  fun RandomProcessWithWords {Slots, Scramble} (g : 'g grp, rng : Random.gen) : 'g proc * Random.gen =
    BlackBoxGroup.initRandomProcess
      {slots = Slots, scrambleSteps = Scramble, trackSlp = true}
      (g, rng)

  val Random = BlackBoxGroup.random

  fun RandomWithWord (p : 'g proc, rng : Random.gen) : 'g * slp * 'g proc * Random.gen =
    let
      val ({elem, slp}, p', rng') = BlackBoxGroup.randomWithSlp (p, rng)
    in
      (elem, slp, p', rng')
    end

  val NormalClosure = BlackBoxGroup.normalClosureSample
end
