(* Magma V2.30 typed permutation group compatibility facade (`H65`),
   dispatching directly to `Bsgs`, `PermGroup`, `PermBacktrack`, and
   `PermSubgroups`.

   Implements: MAGMA_GRP_PERM where type grp = PermGroup.t and type bsgs = Bsgs.t *)
structure MagmaGrpPerm :>
  MAGMA_GRP_PERM
    where type grp = PermGroup.t
    and type bsgs = Bsgs.t =
struct
  type budget = GroupBudget.t
  type grp = PermGroup.t
  type bsgs = Bsgs.t

  type block_system = PermGroup.block_system
  type conj_class = PermSubgroups.conj_class
  type subgroup_class = PermSubgroups.subgroup_class
  type lattice_node = PermSubgroups.lattice_node

  val PermutationGroup = PermGroup.fromGens
  val RandomSchreier = PermGroup.fromGensUnverified
  val Verify = PermGroup.verifyBsgs
  val SymmetricGroup = PermGroup.sym
  val AlternatingGroup = PermGroup.alt
  val CyclicGroup = PermGroup.cyclic
  val DihedralGroup = PermGroup.dihedral
  val ElementaryAbelianGroup = PermGroup.elementaryAbelian

  val Degree = PermGroup.degree
  val Order = PermGroup.order
  val Generators = PermGroup.generators
  val BSGS = PermGroup.bsgs
  val Base = PermGroup.base
  val StrongGenerators = PermGroup.strongGens

  fun IsMember (p : Perm.t, g : grp) : bool =
    PermGroup.member (g, p)

  val Index = PermGroup.index
  val Random = PermGroup.random
  val Orbit = PermGroup.orbit
  val Orbits = PermGroup.orbits
  val IsTransitive = PermGroup.isTransitive
  val Transitivity = PermGroup.transitivity
  val IsPrimitive = PermGroup.isPrimitive
  val MinimalPartitions = PermGroup.minimalBlocks

  fun OrbitAction (bdg : budget) (g : grp, orb : int list) : (Perm.t, Perm.t) MathMap.hom * grp * grp =
    let
      val {hom, image, kernel} = PermGroup.actionOnOrbit bdg (g, orb)
    in
      (hom, image, kernel)
    end

  fun BlocksAction (bdg : budget) (g : grp, bs : block_system) : (Perm.t, Perm.t) MathMap.hom * grp * grp =
    let
      val {hom, image, kernel} = PermGroup.actionOnBlocks bdg (g, bs)
    in
      (hom, image, kernel)
    end

  fun CosetAction (bdg : budget) (g : grp, h : grp) : (Perm.t, Perm.t) MathMap.hom * grp * grp =
    let
      val {hom, image, kernel, ...} = PermGroup.actionOnCosets bdg (g, h)
    in
      (hom, image, kernel)
    end

  val StabilizerPoint = PermGroup.stabilizer
  val StabilizerSet = PermBacktrack.setStabilizer
  val CentralizerElt = PermBacktrack.centralizerElem
  val CentralizerSub = PermBacktrack.centralizerSubgroup
  val Centre = PermBacktrack.center
  val Normalizer = PermBacktrack.normalizer
  val Meet = PermBacktrack.intersection

  fun IsConjugate (bdg : budget) (g : grp, x : Perm.t, y : Perm.t) : bool * Perm.t option =
    case PermBacktrack.conjugatingElement bdg (g, x, y) of
      SOME c => (true, SOME c)
    | NONE => (false, NONE)

  val SylowSubgroup = PermBacktrack.sylowSubgroup
  val DerivedSubgroup = PermSubgroups.derivedSubgroup
  val DerivedSeries = PermSubgroups.derivedSeries
  val LowerCentralSeries = PermSubgroups.lowerCentralSeries
  val UpperCentralSeries = PermSubgroups.upperCentralSeries
  val SolvableRadical = PermSubgroups.solvableRadical
  val FittingSubgroup = PermSubgroups.fittingSubgroup
  val FrattiniSubgroup = PermSubgroups.frattiniSubgroup
  val Socle = PermSubgroups.socle
  val ChiefSeries = PermSubgroups.chiefSeries
  val CompositionFactors = PermSubgroups.compositionFactors
  val ConjugacyClasses = PermSubgroups.conjugacyClasses
  val NormalSubgroups = PermSubgroups.normalSubgroups
  val MaximalSubgroups = PermSubgroups.maximalSubgroups

  fun Subgroups (bdg : budget) {OrderEqual, OrderDividing, IndexLimit} (g : grp) : subgroup_class list =
    PermSubgroups.subgroups bdg
      {orderEqual = OrderEqual,
       orderDividing = OrderDividing,
       orderMultipleOf = NONE,
       indexLimit = IndexLimit}
      g

  val SubgroupLattice = PermSubgroups.subgroupLattice

  fun Quotient (bdg : budget) (g : grp, n : grp) : grp * (Perm.t, Perm.t) MathMap.hom =
    let
      val {quot, hom} = PermGroup.quotient bdg (g, n)
    in
      (quot, hom)
    end

  fun DirectProduct (bdg : budget) (gs : grp list) : grp =
    #group (PermGroup.directProduct bdg gs)

  val WreathProduct = PermGroup.wreathProduct
  val IsSoluble = PermSubgroups.isSolvable
  val IsNilpotent = PermSubgroups.isNilpotent
  val IsSimple = PermSubgroups.isSimple

  fun IsIsomorphic (bdg : budget) (g1 : grp, g2 : grp) : bool * (Perm.t, Perm.t) MathMap.iso option =
    case PermSubgroups.isIsomorphic bdg (g1, g2) of
      SOME iso => (true, SOME iso)
    | NONE => (false, NONE)
end
