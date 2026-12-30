(* Typed Magma V2.30 reductive algebraic group compatibility facade (`H76`:
   `MagmaGrpRed`, new in V2.29), dispatching directly to `ReductiveGroup` and
   `Cartan`.

   Implements: MAGMA_GRP_RED where type root_dtm = RootDatum.t and type 'k grp = 'k ReductiveGroup.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t and type 'k inner_form_class = 'k ReductiveGroup.inner_form_class *)
structure MagmaGrpRed :>
  MAGMA_GRP_RED
    where type root_dtm = RootDatum.t
    and type 'k grp = 'k ReductiveGroup.t
    and type 'k lie_alg = 'k LieAlg.t
    and type 'k grp_lie = 'k GroupOfLieType.t
    and type 'k inner_form_class = 'k ReductiveGroup.inner_form_class =
struct
  type budget = LieBudget.t
  type root_dtm = RootDatum.t
  type 'k grp = 'k ReductiveGroup.t
  type 'k lie_alg = 'k LieAlg.t
  type 'k grp_lie = 'k GroupOfLieType.t
  type 'k torus = 'k ReductiveGroup.torus
  type 'k splitting_field_info = 'k ReductiveGroup.splitting_field_info
  type 'k inner_form_class = 'k ReductiveGroup.inner_form_class

  val DefaultBudget = LieBudget.default

  val ReductiveGroup = ReductiveGroup.fromRootDatum
  val GeneralLinearGroup = ReductiveGroup.generalLinear
  val SpecialLinearGroup = ReductiveGroup.specialLinear
  val SymplecticGroup = ReductiveGroup.symplectic
  val OrthogonalGroup = ReductiveGroup.orthogonal
  val SpecialOrthogonalGroup = ReductiveGroup.specialOrthogonal
  val UnitaryGroup = ReductiveGroup.unitary
  val SpecialUnitaryGroup = ReductiveGroup.specialUnitary
  val InnerFormFromQuaternion = ReductiveGroup.fromQuaternionInnerForm

  val Dimension = ReductiveGroup.dimension
  val Rank = ReductiveGroup.rank
  val SemisimpleRank = ReductiveGroup.semisimpleRank
  val RelativeRank = ReductiveGroup.relativeRank
  val IsConnected = ReductiveGroup.isConnected
  val ComponentGroup = ReductiveGroup.componentGroup
  val ConnectedComponent = ReductiveGroup.connectedComponent
  val IsReductive = ReductiveGroup.isReductive
  val IsSemisimple = ReductiveGroup.isSemisimple
  val IsSplit = ReductiveGroup.isSplit
  val IsQuasiSplit = ReductiveGroup.isQuasiSplit
  val RootDatum = ReductiveGroup.rootDatum

  fun CartanName (bdg : budget) (g : 'k grp) : string =
    Cartan.formatName (ReductiveGroup.cartanName bdg g)

  val SplittingField = ReductiveGroup.splittingField
  val MaximalTorus = ReductiveGroup.maximalTorus
  val MaximalSplitTorus = ReductiveGroup.maximalSplitTorus
  val InnerFormInvariants = ReductiveGroup.innerFormClass
  val LieAlgebra = ReductiveGroup.lieAlgebra
  val GroupOfLieType = ReductiveGroup.toGroupOfLieTypeOpt
end
