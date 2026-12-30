(* Typed Magma V2.30 unified Lie-theory facade (`H104`: `MagmaLie`),
   dispatching directly to `Lie`.

   Implements: MAGMA_LIE where type cartan = Cartan.t and type root_sys = RootSys.t and type root_dtm = RootDatum.t and type isogeny_type = RootDatum.isogeny_type and type coxeter_grp = CoxeterGroup.t and type reflection_grp = ReflectionGroup.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t and type 'k reductive_grp = 'k ReductiveGroup.t and type 'k lie_bundle = 'k Lie.lie_bundle *)
structure MagmaLie :>
  MAGMA_LIE
    where type cartan = Cartan.t
    and type root_sys = RootSys.t
    and type root_dtm = RootDatum.t
    and type isogeny_type = RootDatum.isogeny_type
    and type coxeter_grp = CoxeterGroup.t
    and type reflection_grp = ReflectionGroup.t
    and type 'k lie_alg = 'k LieAlg.t
    and type 'k grp_lie = 'k GroupOfLieType.t
    and type 'k reductive_grp = 'k ReductiveGroup.t
    and type 'k lie_bundle = 'k Lie.lie_bundle =
struct
  type budget = LieBudget.t
  type cartan = Cartan.t
  type root_sys = RootSys.t
  type root_dtm = RootDatum.t
  type isogeny_type = RootDatum.isogeny_type
  type coxeter_grp = CoxeterGroup.t
  type reflection_grp = ReflectionGroup.t
  type 'k lie_alg = 'k LieAlg.t
  type 'k grp_lie = 'k GroupOfLieType.t
  type 'k reductive_grp = 'k ReductiveGroup.t
  type 'k lie_bundle = 'k Lie.lie_bundle

  val DefaultBudget = LieBudget.default

  val LieBundle = Lie.bundleFromName
  val RootSystemOfCartan = Lie.cartanToRootSys
  val RootDatumOfCartan = Lie.cartanToRootDatum
  val RootDatumOfRootSystem = Lie.rootSysToRootDatum
  val RootSystemOfRootDatum = Lie.rootDatumToRootSys
  val WeylGroupOfRootSystem = Lie.rootSysToCoxeter
  val WeylGroupOfRootDatum = Lie.rootDatumToCoxeter
  val ReflectionGroupOfRootSystem = Lie.rootSysToReflection
  val LieAlgebraOfRootDatum = Lie.rootDatumToLieAlg
  val GroupOfLieTypeOfRootDatum = Lie.rootDatumToGroupOfLieType
  val ReductiveGroupOfRootDatum = Lie.rootDatumToReductiveGroup
  val RootDatumOfLieAlgebra = Lie.lieAlgToRootDatumOpt
  val RootDatumOfGroupOfLieType = Lie.groupOfLieTypeToRootDatum
  val RootDatumOfReductiveGroup = Lie.reductiveGroupToRootDatum
  val LieAlgebraOfGroupOfLieType = Lie.groupOfLieTypeToLieAlg
  val LieAlgebraOfReductiveGroup = Lie.reductiveGroupToLieAlg
  val DualRootSystem = Lie.dualRootSys
  val DualRootDatum = Lie.dualRootDatum
end
