(* Magma V2.30 typed compatibility facades for Artin Representations (`H48`)
   and Modules over Dedekind Domains (`H61`).

   Implements: MAGMA_ART_REP where type field_ctx = ArtinRep.field_ctx and type rep = ArtinRep.t *)
structure MagmaArtRep :>
  MAGMA_ART_REP
    where type field_ctx = ArtinRep.field_ctx
    and type rep = ArtinRep.t =
struct
  type budget = ArtinRep.budget
  type field_ctx = ArtinRep.field_ctx
  type rep = ArtinRep.t
  type ram_data = ArtinRep.ram_data
  type lseries_data = ArtinRep.lseries_data

  fun ArtinRepresentations (bdg : budget) (prec : int) (poly : IntPoly.t) : field_ctx * rep list =
    let val ctx = ArtinRep.initField bdg prec poly in
      (ctx, ArtinRep.irredReps ctx)
    end

  val FromGaloisChar = ArtinRep.fromGaloisChar
  val TrivialRepresentation = ArtinRep.trivial
  val QuadraticRepresentation = ArtinRep.fromQuadraticField
  val DirichletRepresentation = ArtinRep.fromDirichletChar
  val RegularRepresentation = ArtinRep.regularRep
  val PermutationRepresentation = ArtinRep.permRep
  val Degree = ArtinRep.degree
  val Character = ArtinRep.character
  val Conductor = ArtinRep.conductor
  val ConductorExponent = ArtinRep.conductorExponent
  val SwanConductor = ArtinRep.swanConductor
  val DirectSum = ArtinRep.directSum
  val TensorProduct = ArtinRep.tensorProduct
  val Dual = ArtinRep.dual
  val Twist = ArtinRep.twist
  val Determinant = ArtinRep.determinant
  val Induction = ArtinRep.induction
  val Restriction = ArtinRep.restriction
  val Decompose = ArtinRep.decompose
  val FrobeniusElement = ArtinRep.frobeniusClass
  val RamificationData = ArtinRep.ramificationData
  val EulerFactor = ArtinRep.eulerFactor
  val EulerFactorRational = ArtinRep.eulerFactorRatOpt
  val GammaFactors = ArtinRep.complexConjEigenvalues
  val RootNumber = ArtinRep.rootNumber
  val Indicator = ArtinRep.frobeniusSchurIndicator
  val IsSelfDual = ArtinRep.isSelfDual
  val LSeriesData = ArtinRep.lSeriesData
  val LSeries = ArtinRep.toLSeriesSpec
end

(* Magma V2.30 typed Modules over Dedekind Domains compatibility facade (`H61`).

   Implements: MAGMA_MOD_DED where type ('a, 'i) module = ('a, 'i) ModDed.t and type ('a, 'i) mod_hom = ('a, 'i) ModDed.mod_hom *)
structure MagmaModDed :>
  MAGMA_MOD_DED
    where type ('a, 'i) module = ('a, 'i) ModDed.t
    and type ('a, 'i) mod_hom = ('a, 'i) ModDed.mod_hom =
struct
  type ('a, 'i) domain = ('a, 'i) ModDed.domain
  type ('a, 'i) pseudo_mat = ('a, 'i) ModDed.pseudo_mat
  type ('a, 'i) snf_result = ('a, 'i) ModDed.snf_result
  type ('a, 'i) module = ('a, 'i) ModDed.t
  type ('a, 'i) mod_hom = ('a, 'i) ModDed.mod_hom
  type ('a, 'i) hom_module = ('a, 'i) ModDed.hom_module

  val NfDomain = ModDed.nfDomain
  val BnfDomain = ModDed.bnfDomain
  val FreeModule = ModDed.free
  val Module = ModDed.fromPseudoMat
  val QuotientModule = ModDed.fromQuotient
  val PseudoMatrix = ModDed.generatorPseudoMat
  val HermiteForm = ModDed.pseudoHnf
  val SteinitzForm = ModDed.steinitzForm
  val SmithForm = ModDed.snf
  val SteinitzClass = ModDed.steinitzClass
  val InvariantFactors = ModDed.invariantFactors
  val ElementaryDivisors = ModDed.elementaryDivisors
  val Rank = ModDed.rank
  val Degree = ModDed.degree
  val IsFree = ModDed.isFree
  val IsZero = ModDed.isZero
  val IsMember = ModDed.member
  val Submodule = ModDed.submodule
  val Sum = ModDed.sum
  val Meet = ModDed.intersect

  fun Quotient (m, sub) =
    let val {quot, projection} = ModDed.quotient (m, sub) in
      (quot, projection)
    end

  val HomFromMatrix = ModDed.homFromMatrix
  val Hom = ModDed.homSpace
  val Kernel = ModDed.kernel
  val Image = ModDed.image
end
