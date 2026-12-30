(* Magma V2.30 typed compatibility facades for Modular Forms (`H144`), Modular
   Symbols (`H145`), Brandt Modules (`H146`), Supersingular Divisors on Modular
   Curves (`H147`), and Modular Abelian Varieties (`H148`).

   Implements: MAGMA_MOD_FRM where type space = ModForm.space and type form = ModForm.form and type atkin_data = ModForm.atkin_data and type mf_symbol = ModForm.mf_symbol and type half_space = ModFormExt.half_space *)
structure MagmaModFrm :>
  MAGMA_MOD_FRM
    where type space = ModForm.space
    and type form = ModForm.form
    and type atkin_data = ModForm.atkin_data
    and type mf_symbol = ModForm.mf_symbol
    and type half_space = ModFormExt.half_space =
struct
  type subspace_kind = ModForm.subspace_kind
  type space = ModForm.space
  type form = ModForm.form
  type atkin_data = ModForm.atkin_data
  type mf_symbol = ModForm.mf_symbol
  type params = ModForm.params
  type half_space = ModFormExt.half_space

  val Dimension = ModForm.dim
  val SturmBound = ModForm.sturm
  val ModularForms = ModForm.init
  val SpaceOf = ModForm.spaceOf
  val Basis = ModForm.basis
  val Newforms = ModForm.eigenBasis
  val SplitSpace = ModForm.split
  val Coordinates = ModForm.toBasis
  val Parameters = ModForm.params
  val Describe = ModForm.describe
  val HeckeFields = ModForm.fields
  val Embed = ModForm.embed

  val Delta = ModForm.delta
  val EisensteinSeries = ModForm.ek
  val CohenEisensteinSeries = ModForm.eh
  val ThetaSeries = ModForm.theta
  val EisensteinChi = ModForm.eisenstein
  val TraceForm = ModForm.traceForm
  val NewformFromEllipticCurve = ModForm.fromEll
  val EtaQuotient = ModForm.fromEtaQuo
  val ThetaSeriesFromGram = ModForm.fromQf

  val Coefficient = ModForm.coef
  val qExpansionCoefficients = ModForm.coefs
  val HeckeOperator = ModForm.hecke
  val HeckeMatrix = ModForm.heckeMat
  val AtkinLehnerInit = ModForm.atkinInit
  val AtkinLehnerOperator = ModForm.atkin
  val AtkinLehnerEigenvalues = ModForm.atkinEigenvalues
  val Cusps = ModForm.cusps
  val NumberOfCusps = ModForm.numCusps
  val CuspWidth = ModForm.cuspWidth
  val IsRegularCusp = ModForm.cuspIsRegular
  val CuspValuation = ModForm.cuspVal
  val Cosets = ModForm.cosets
  val ToCoset = ModForm.toCoset
  val Conductor = ModForm.conductor
  val LinearCombination = ModForm.linear
  val Mul = ModForm.mul
  val Quotient = ModForm.divF
  val Pow = ModForm.pow
  val Shift = ModForm.shift
  val DegeneracyOperator = ModForm.bd
  val ThetaDerivative = ModForm.deriv
  val SerreDerivative = ModForm.derivE2
  val RankinCohenBracket = ModForm.bracket
  val ToNewforms = ModForm.toNew
  val Twist = ModForm.twist

  val Evaluate = ModForm.eval
  val SlashExpansion = ModForm.slashExpansion
  val ModularSymbolOfForm = ModForm.symbol
  val EvaluateSymbol = ModForm.symbolEval
  val PeriodPolynomial = ModForm.periodPol
  val PeriodPolynomialBasis = ModForm.periodPolBasis
  val PeterssonInnerProduct = ModForm.petersson
  val ManinPeriods = ModForm.manin
  val TaylorExpansion = ModForm.taylor
  val ShimuraLiftClassical = ModForm.shimura
  val KohnenBasisClassical = ModForm.kohnenBasis
  val KohnenEigenBasisClassical = ModForm.kohnenEigenBasis
  val KohnenBijection = ModForm.kohnenBijection
  val GaloisType = ModForm.galoisType
  val GaloisProjRep = ModForm.galoisProjRep

  fun HasCM (f : form) : bool * IntInf.int option =
    case ModForm.isCm f of
      SOME d => (true, SOME d)
    | NONE => (false, NONE)

  val IsEqual = ModForm.isEqual

  fun IsEtaQuotient (f : form) : bool * (int * int) list option =
    case ModForm.isEtaQuo f of
      SOME pairs => (true, SOME pairs)
    | NONE => (false, NONE)

  val Search = ModForm.search
  val EigenSearch = ModForm.eigenSearch
  val LSeriesSpec = ModForm.lSeriesSpec

  val HalfIntegralWeightForms = ModFormExt.halfWeightSpace
  val HalfWeightDimension = ModFormExt.halfWeightDim
  val HalfWeightBasis = ModFormExt.halfWeightBasis
  val JacobiTheta = ModFormExt.jacobiTheta
  val CohenEisenstein = ModFormExt.cohenEisenstein
  val KohnenPlusDimension = ModFormExt.kohnenPlusDim
  val KohnenPlusSpace = ModFormExt.kohnenPlusBasis
  val ShimuraLift = ModFormExt.shimuraLift
  val ShimuraCoefficients = ModFormExt.shimuraCoefs
end

(* Magma V2.30 typed Modular Symbols compatibility facade (`H145`).

   Implements: MAGMA_MOD_SYM where type space = ModSym.space and type subspace = ModSym.subspace and type sym = ModSym.sym and type oms_classic = ModSym.oms and type padic_ctx = ModSym.padic_ctx and type padic_moments = ModSym.padic_moments and type dist = ModFormExt.dist and type oms_space = ModFormExt.oms_space and type oms = ModFormExt.oms *)
structure MagmaModSym :>
  MAGMA_MOD_SYM
    where type space = ModSym.space
    and type subspace = ModSym.subspace
    and type sym = ModSym.sym
    and type oms_classic = ModSym.oms
    and type padic_ctx = ModSym.padic_ctx
    and type padic_moments = ModSym.padic_moments
    and type dist = ModFormExt.dist
    and type oms_space = ModFormExt.oms_space
    and type oms = ModFormExt.oms =
struct
  type space = ModSym.space
  type subspace = ModSym.subspace
  type sym = ModSym.sym
  type oms_classic = ModSym.oms
  type padic_ctx = ModSym.padic_ctx
  type padic_moments = ModSym.padic_moments
  type farey_poly = ModSym.farey_poly
  type dist = ModFormExt.dist
  type oms_space = ModFormExt.oms_space
  type oms = ModFormExt.oms

  val ModularSymbols = ModSym.init
  val Level = ModSym.getLevel
  val Weight = ModSym.getWeight
  val Sign = ModSym.getSign
  val Dimension = ModSym.dim
  val CuspidalSubspace = ModSym.cuspidal
  val EisensteinSubspace = ModSym.eisenstein
  val NewSubspace = ModSym.newSpace
  val Cosets = ModSym.cosets
  val FareySymbol = ModSym.farey
  val FundamentalPolygon = ModSym.polygon
  val PathGenerators = ModSym.pathGens
  val PathLog = ModSym.pathLog
  val HeckeOperator = ModSym.hecke
  val AtkinLehnerOperator = ModSym.atkinLehner
  val StarInvolution = ModSym.star
  val Decomposition = ModSym.split
  val IntegralLattice = ModSym.lattice
  val qExpansion = ModSym.qExpansion
  val PeterssonPairing = ModSym.petersson
  val FromEllipticCurve = ModSym.fromEll
  val FromHecke = ModSym.fromHecke
  val FromCusp = ModSym.fromCusp
  val Evaluate = ModSym.eval
  val IsModularSymbol = ModSym.isSymbol
  val EllipticWeilCurve = ModSym.ellWeilCurve
  val PadicInit = ModSym.padicInit
  val ToOverconvergentClassic = ModSym.toOms
  val EvalOverconvergentClassic = ModSym.omsEval
  val PadicMoments = ModSym.padicMoments
  val PadicLSeries = ModSym.padicSeries
  val PadicLValue = ModSym.padicL
  val EllipticPadicL = ModSym.ellPadicL
  val EllipticPadicLambdaMu = ModSym.ellPadicLambdaMu
  val EllipticPadicBSD = ModSym.ellPadicBsd

  val ZeroDistribution = ModFormExt.distZero
  val DistributionFromMoments = ModFormExt.distFromMoments
  val DistributionMoments = ModFormExt.distMoments
  val DistributionAdd = ModFormExt.distAdd
  val DistributionScale = ModFormExt.distScale
  val DistributionAct = ModFormExt.distAct
  val DistributionSpecialize = ModFormExt.distSpecialize
  val OverconvergentModularSymbols = ModFormExt.omsInit
  val LiftClassicalEigensymbol = ModFormExt.omsLiftClassical
  val EvaluateOverconvergent = ModFormExt.omsEval
  val UpOperator = ModFormExt.omsApplyUp
  val IsUpEigensymbol = ModFormExt.omsIsUpEigen
  val WindingEvaluate = ModFormExt.windingEval
  val WindingElement = ModFormExt.windingElement
  val IntersectionPairing = ModFormExt.intersectionPairing
  val ModularDegree = ModFormExt.modularDegree
end

(* Magma V2.30 typed Brandt Modules compatibility facade (`H146`).

   Implements: MAGMA_MOD_BRDT where type brandt = BrandtMod.t and type subspace = BrandtMod.subspace *)
structure MagmaModBrdt :>
  MAGMA_MOD_BRDT
    where type brandt = BrandtMod.t
    and type subspace = BrandtMod.subspace =
struct
  type brandt = BrandtMod.t
  type subspace = BrandtMod.subspace
  type eigen_qexp = BrandtMod.eigen_qexp

  val BrandtModule = BrandtMod.init
  val BrandtModuleFromOrder = BrandtMod.fromOrder
  val Discriminant = BrandtMod.discriminant
  val Conductor = BrandtMod.level
  val Level = BrandtMod.fullLevel
  val Weight = BrandtMod.weight
  val Dimension = BrandtMod.dimension
  val ClassNumber = BrandtMod.classNumber
  val QuaternionOrder = BrandtMod.order
  val IdealClasses = BrandtMod.idealClasses
  val MonodromyWeights = BrandtMod.unitWeights
  val Mass = BrandtMod.mass
  val GramMatrix = BrandtMod.monodromyPairing
  val BrandtMatrix = BrandtMod.brandtMatrix
  val BrandtMatrixZero = BrandtMod.brandtMatrix0
  val HeckeOperator = BrandtMod.heckeOperator
  val EichlerTrace = BrandtMod.eichlerTrace
  val ThetaSeries = BrandtMod.thetaSeries
  val ThetaSeriesMatrix = BrandtMod.thetaSeriesMatrix
  val EisensteinSubspace = BrandtMod.eisensteinSubspace
  val CuspidalSubspace = BrandtMod.cuspidalSubspace
  val SubspaceDimension = BrandtMod.subspaceDim
  val SubspaceBasis = BrandtMod.subspaceBasis
  val RestrictHeckeOperator = BrandtMod.restrictHecke
  val Decomposition = BrandtMod.decompose
  val qExpansion = BrandtMod.eigenformQExpansion
end

(* Magma V2.30 typed Supersingular Divisors on Modular Curves compatibility facade (`H147`).

   Implements: MAGMA_MOD_SS where type mod_ss = ModSS.t and type subspace = ModSS.subspace *)
structure MagmaModSS :>
  MAGMA_MOD_SS
    where type mod_ss = ModSS.t
    and type subspace = ModSS.subspace =
struct
  type mod_ss = ModSS.t
  type subspace = ModSS.subspace
  type ss_point = ModSS.ss_point
  type component_group_data = ModSS.component_group_data

  val HassePolynomial = ModSS.hassePoly
  val SupersingularModule = ModSS.init
  val SupersingularModuleWithLevel = ModSS.initWithLevel
  val Prime = ModSS.prime
  val Level = ModSS.auxLevel
  val BaseField = ModSS.field
  val Dimension = ModSS.rank
  val Basis = ModSS.points
  val SupersingularjInvariants = ModSS.jInvariants
  val MonodromyWeights = ModSS.monodromyWeights
  val EichlerDeuringMass = ModSS.eichlerDeuringMass
  val MonodromyPairing = ModSS.monodromyPairing
  val HeckeOperator = ModSS.heckeOperator
  val FrobeniusOperator = ModSS.frobeniusOperator
  val EisensteinSubspace = ModSS.eisensteinSubspace
  val CuspidalSubspace = ModSS.cuspidalSubspace
  val SubspaceDimension = ModSS.subspaceDim
  val SubspaceBasis = ModSS.subspaceBasis
  val RestrictHeckeOperator = ModSS.restrictHecke
  val Decomposition = ModSS.decompose
  val ComponentGroup = ModSS.componentGroup
end

(* Magma V2.30 typed Modular Abelian Varieties compatibility facade (`H148`).

   Implements: MAGMA_MOD_AB_VAR where type abvar = ModAbVar.t *)
structure MagmaModAbVar :>
  MAGMA_MOD_AB_VAR
    where type abvar = ModAbVar.t =
struct
  type abvar = ModAbVar.t
  type isogeny_factor = ModAbVar.isogeny_factor
  type l_series_data = ModAbVar.l_series_data

  val JZero = ModAbVar.jZero
  val JOne = ModAbVar.jOne
  val ModularAbelianVariety = ModAbVar.fromNewform
  val Dimension = ModAbVar.dimension
  val Level = ModAbVar.level
  val IsSimple = ModAbVar.isSimple
  val IntegralHomology = ModAbVar.integralHomology
  val Decomposition = ModAbVar.isogenyDecomposition
  val HeckeOperator = ModAbVar.heckeOperator
  val AtkinLehnerOperator = ModAbVar.atkinLehner
  val EndomorphismAlgebraDimension = ModAbVar.endomorphismAlgebraDim
  val FrobeniusCardinality = ModAbVar.frobeniusCard
  val TorsionMultiple = ModAbVar.torsionMultiple
  val TorsionLowerBound = ModAbVar.cuspidalTorsionOrder
  val ComponentGroup = ModAbVar.componentGroup
  val ModularDegree = ModAbVar.modularDegree
  val LSeriesData = ModAbVar.lSeriesData
end
