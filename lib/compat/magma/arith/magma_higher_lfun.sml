(* Magma V2.30 typed compatibility facades for Hilbert Modular Forms (`H149`),
   Modular Forms over Imaginary Quadratic Fields (`H150`), Algebraic Modular
   Forms (`H151`, V2.29), Admissible Representations of `GL_2(Q_p)` (`H152`),
   Hypergeometric Motives (`H138`), and L-Functions (`H139`).

   Implements: MAGMA_MOD_FRM_HIL where type space = HilbertMF.t *)
structure MagmaModFrmHil :>
  MAGMA_MOD_FRM_HIL
    where type space = HilbertMF.t =
struct
  type space = HilbertMF.t
  type newform = HilbertMF.newform

  val HilbertCuspForms = HilbertMF.hilbertSpace
  val BaseField = HilbertMF.field
  val Level = HilbertMF.level
  val Weight = HilbertMF.weight
  val Dimension = HilbertMF.dimension
  val CuspidalDimension = HilbertMF.cuspidalDimension
  val QuaternionAlgebra = HilbertMF.quaternionAlgebra
  val QuaternionOrder = HilbertMF.order
  val LeftIdealClassCount = HilbertMF.leftIdealClassCount
  val UnitIndices = HilbertMF.unitIndices
  val Mass = HilbertMF.mass
  val HeckeOperator = HilbertMF.heckeOperator
  val AtkinLehnerOperator = HilbertMF.atkinLehner
  val EisensteinSubspace = HilbertMF.eisensteinSubspace
  val CuspidalSubspace = HilbertMF.cuspidalSubspace
  val RestrictOperator = HilbertMF.restrictOperator
  val NewformDecomposition = HilbertMF.newformDecomposition
end

(* Magma V2.30 typed Modular Forms over Imaginary Quadratic Fields compatibility facade (`H150`).

   Implements: MAGMA_MOD_FRM_BIANCHI where type space = BianchiMF.t *)
structure MagmaModFrmBianchi :>
  MAGMA_MOD_FRM_BIANCHI
    where type space = BianchiMF.t =
struct
  type space = BianchiMF.t
  type newform = BianchiMF.newform

  val BianchiCuspForms = BianchiMF.bianchiSpace
  val BianchiCuspFormsFromField = BianchiMF.fromField
  val BaseField = BianchiMF.field
  val Discriminant = BianchiMF.discriminant
  val Level = BianchiMF.level
  val Weight = BianchiMF.weight
  val Cusps = BianchiMF.cusps
  val NumberOfCusps = BianchiMF.cuspCount
  val HomologyDimension = BianchiMF.homologyDim
  val Dimension = BianchiMF.cuspidalDimension
  val HeckeOperator = BianchiMF.heckeOperator
  val AtkinLehnerOperator = BianchiMF.atkinLehner
  val NewformDecomposition = BianchiMF.newformDecomposition
end

(* Magma V2.30 typed Algebraic Modular Forms compatibility facade (`H151`, V2.29).

   Implements: MAGMA_MOD_FRM_ALG where type space = AlgMF.t *)
structure MagmaModFrmAlg :>
  MAGMA_MOD_FRM_ALG
    where type space = AlgMF.t =
struct
  type space = AlgMF.t
  type eigenform = AlgMF.eigenform

  val OrthogonalModularForms = AlgMF.orthogonalSpace
  val UnitaryModularForms = AlgMF.unitarySpace
  val Dimension = AlgMF.dimension
  val GenusSize = AlgMF.genusSize
  val GenusRepresentatives = AlgMF.genusRepresentatives
  val AutomorphismOrders = AlgMF.automorphismOrders
  val Mass = AlgMF.mass
  val PeterssonWeights = AlgMF.peterssonWeights
  val HeckeOperator = AlgMF.heckeOperator
  val HeckeOperatorK = AlgMF.heckeOperatorK
  val EisensteinSubspace = AlgMF.eisensteinSubspace
  val CuspidalSubspace = AlgMF.cuspidalSubspace
  val IsSelfAdjoint = AlgMF.isSelfAdjoint
  val Decomposition = AlgMF.eigenformDecomposition
end

(* Magma V2.30 typed Admissible Representations of `GL_2(Q_p)` compatibility facade (`H152`).

   Implements: MAGMA_REP_LOC where type rep = AdmissibleGL2.t *)
structure MagmaRepLoc :>
  MAGMA_REP_LOC
    where type rep = AdmissibleGL2.t =
struct
  type rep = AdmissibleGL2.t
  type rep_kind = AdmissibleGL2.rep_kind
  type supercuspidal_kind = AdmissibleGL2.supercuspidal_kind
  type newform_data = AdmissibleGL2.newform_data

  val PrincipalSeries = AdmissibleGL2.principalSeries
  val UnramifiedPrincipalSeries = AdmissibleGL2.unramifiedPrincipalSeries
  val SteinbergRepresentation = AdmissibleGL2.steinberg
  val SpecialRepresentation = AdmissibleGL2.special
  val SupercuspidalRepresentation = AdmissibleGL2.dihedralSupercuspidal
  val LocalComponent = AdmissibleGL2.localComponent
  val LocalComponentFromModForm = AdmissibleGL2.localComponentFromModForm
  val Prime = AdmissibleGL2.prime
  val RepresentationKind = AdmissibleGL2.kind
  val SupercuspidalKind = AdmissibleGL2.supercuspidalKind
  val Conductor = AdmissibleGL2.conductorExponent
  val CentralCharacterConductor = AdmissibleGL2.centralCharacterConductor
  val IsUnramified = AdmissibleGL2.isUnramified
  val IsPrincipalSeries = AdmissibleGL2.isPrincipalSeries
  val IsSpecial = AdmissibleGL2.isSpecial
  val IsSteinberg = AdmissibleGL2.isSteinberg
  val IsSupercuspidal = AdmissibleGL2.isSupercuspidal
  val IsTempered = AdmissibleGL2.isTempered
  val IsMinimal = AdmissibleGL2.isMinimal
  val MinimalTwistConductor = AdmissibleGL2.minimalTwistConductor
  val HasNonzeroMonodromy = AdmissibleGL2.hasNonzeroMonodromy
  val EulerFactor = AdmissibleGL2.eulerFactor
  val RootNumber = AdmissibleGL2.localRootNumber
  val WeilDeligneRepresentation = AdmissibleGL2.weilDeligne
  val ToString = AdmissibleGL2.toString
end

(* Magma V2.30 typed Hypergeometric Motives compatibility facade (`H138`).

   Implements: MAGMA_HGM where type hgm = Hgm.t *)
structure MagmaHgm :>
  MAGMA_HGM
    where type hgm = Hgm.t =
struct
  type hgm = Hgm.t
  type local_data = HgmExt.local_data

  val HypergeometricData = Hgm.init
  val AlphaBetaData = Hgm.alpha
  val GammaList = Hgm.gamma
  val CyclotomicData = Hgm.cyclo
  val Parameters = Hgm.params
  val IsSymmetrical = Hgm.isSymmetrical
  val Twist = Hgm.twist
  val PossibleHypergeometricData = Hgm.byDegree
  val TraceOfFrobenius = Hgm.coef
  val FrobeniusTraces = Hgm.coefs
  val EulerFactor = Hgm.eulerFactor
  val LSeriesRaw = Hgm.toLFun
  val WildPrimes = HgmExt.wildPrimes
  val TamePrimes = HgmExt.tamePrimes
  val BadPrimes = HgmExt.badPrimes
  val WildLocalData = HgmExt.wildLocalData
  val EllipticCurve = HgmExt.identifyEllipticCurveOpt
  val ArtinRepresentation = HgmExt.identifyArtinRepOpt
  val LSeries = HgmExt.lFunctionWithWildPrimes
  val EulerFactorTable = HgmExt.eulerFactorTable
end

(* Magma V2.30 typed L-Functions compatibility facade (`H139`).

   Implements: MAGMA_LSERIES where type lfun = LFun.t *)
structure MagmaLseries :>
  MAGMA_LSERIES
    where type lfun = LFun.t =
struct
  type lfun = LFun.t
  type ell_fun_lfun = LFunExt.ell_fun_lfun
  type feq_check = LFunExt.feq_check

  val LSeriesCreate = LFun.create
  val RiemannZeta = LFun.riemannZeta
  val LSeriesDirichlet = LFun.fromDirichlet
  val LSeriesNumberField = LFun.fromNf
  val LSeriesHecke = LFun.fromHecke
  val LSeriesGrossencharacter = LFun.fromGChar
  val LSeriesEllipticCurve = LFun.fromEll
  val LSeriesGenus2 = LFun.fromGenus2
  val LSeriesModularForm = LFun.fromMf
  val LSeriesEtaQuotient = LFun.fromEtaQuo
  val LSeriesQuadraticForm = LFun.fromQf
  val LSeriesArtin = LFun.fromArtin
  val LSeriesArtinRep = LFunExt.fromArtinRep
  val LSeriesEllFun = LFunExt.fromEllFun
  val LSeriesHilbertNewform = LFunExt.fromHilbertNewform
  val LSeriesBianchiNewform = LFunExt.fromBianchiNewform
  val LSeriesAlgNewform = LFunExt.fromAlgNewform
  val LSeriesModAbVar = LFunExt.fromModAbVar

  val Product = LFunExt.product
  val Quotient = LFunExt.quotient
  val Dual = LFun.dual
  val Translate = LFun.shift
  val TensorProduct = LFunExt.tensorProduct
  val SymmetricPower = LFunExt.symmetricPower
  val ExteriorPower = LFunExt.exteriorPower
  val TwistByQuadratic = LFunExt.twistByQuadratic
  val Twist = LFunExt.twistByDirichlet

  val ToSpec = LFun.toSpec
  val LGetCoefficients = LFun.an
  val Parameters = LFun.params
  val Conductor = LFun.conductor
  val EvaluateLarge = LFun.large
  val ModularFormPeriodSpec = LFun.mfSpec
  val ModularFormFromLSeries = LFun.mfFromLfun
  val LTaylor = LFunExt.taylorExpansion
  val AnalyticRank = LFunExt.analyticOrderOfVanishing
  val LeadingCoefficient = LFunExt.leadingCoefficient
  val CheckFunctionalEquation = LFunExt.verifyFunctionalEquation
  val Zeros = LFunExt.zerosUpTo
end
