(* Magma V2.30 typed compatibility facades for Rational Function Fields (`H45`),
   Algebraic Function Fields (`H46`), and Global Function Field CFT, Witt
   Vectors, and Drinfeld Modules (`H47`).

   Implements: MAGMA_FLD_FUN_RAT where type 'a uni_field = 'a RatFunField.uni_field and type 'a uni_elt = 'a RatFunField.uni_elt and type 'a pgl2_auto = 'a RatFunField.pgl2_auto and type 'a multi_field = 'a RatFunField.multi_field and type 'a multi_elt = 'a RatFunField.multi_elt *)
structure MagmaFldFunRat :>
  MAGMA_FLD_FUN_RAT
    where type 'a uni_field = 'a RatFunField.uni_field
    and type 'a uni_elt = 'a RatFunField.uni_elt
    and type 'a pgl2_auto = 'a RatFunField.pgl2_auto
    and type 'a multi_field = 'a RatFunField.multi_field
    and type 'a multi_elt = 'a RatFunField.multi_elt =
struct
  type 'a uni_field = 'a RatFunField.uni_field
  type 'a uni_elt = 'a RatFunField.uni_elt
  type 'a partial_fraction = 'a RatFunField.partial_fraction
  type 'a pgl2_auto = 'a RatFunField.pgl2_auto
  type 'a multi_field = 'a RatFunField.multi_field
  type 'a multi_elt = 'a RatFunField.multi_elt

  val FunctionField = RatFunField.createUni
  val FunctionFieldFiniteField = RatFunField.createUniFiniteField
  val FunctionFieldRat = RatFunField.createUniRat
  val MultivariateFunctionField = RatFunField.createMulti
  val MultivariateFunctionFieldFiniteField = RatFunField.createMultiFiniteField
  val MultivariateFunctionFieldRat = RatFunField.createMultiRat
  val Generator = RatFunField.uniGen
  val FromPoly = RatFunField.uniFromPoly
  val Make = RatFunField.uniMake
  val Numerator = RatFunField.uniNumerator
  val Denominator = RatFunField.uniDenominator
  val Add = RatFunField.uniAdd
  val Sub = RatFunField.uniSub
  val Mul = RatFunField.uniMul
  val ExactQuotient = RatFunField.uniDivF
  val Derivative = RatFunField.uniDeriv
  val Evaluate = RatFunField.uniEvaluate
  val Substitute = RatFunField.uniSubstitute
  val ValuationAtPoly = RatFunField.uniValuationAtPoly
  val ValuationAtInfinity = RatFunField.uniValuationAtInf
  val PartialFractionDecomposition = RatFunField.partialFractions
  val PartialFractionDecompositionSqf = RatFunField.partialFractionsSqf
  val Automorphism = RatFunField.makeAuto
  val ApplyAutomorphism = RatFunField.applyAuto
  val ComposeAutomorphism = RatFunField.composeAuto
  val InvertAutomorphism = RatFunField.invertAuto
  val MultiGenerator = RatFunField.multiGen
  val MultiAdd = RatFunField.multiAdd
  val MultiMul = RatFunField.multiMul
  val MultiDiv = RatFunField.multiDivF
  val FieldContext = RatFunField.uniFieldCtx
end

(* Magma V2.30 typed Algebraic Function Fields compatibility facade (`H46`).

   Implements: MAGMA_FLD_FUN_G where type 'a fld = 'a AlgFunField.field and type 'a elt = 'a AlgFunField.elt and type 'a ord = 'a FunOrder.order and type 'a idl = 'a FunOrder.ideal and type 'a place = 'a Places.place and type 'a res_elt = 'a Places.res_elt and type 'a div_elt = 'a Divisor.divisor and type 'a diff_elt = 'a Divisor.differential *)
structure MagmaFldFunG :>
  MAGMA_FLD_FUN_G
    where type 'a fld = 'a AlgFunField.field
    and type 'a elt = 'a AlgFunField.elt
    and type 'a ord = 'a FunOrder.order
    and type 'a idl = 'a FunOrder.ideal
    and type 'a place = 'a Places.place
    and type 'a res_elt = 'a Places.res_elt
    and type 'a div_elt = 'a Divisor.divisor
    and type 'a diff_elt = 'a Divisor.differential =
struct
  type budget = FunFieldBudget.t
  type 'a fld = 'a AlgFunField.field
  type 'a elt = 'a AlgFunField.elt
  type 'a ord = 'a FunOrder.order
  type 'a idl = 'a FunOrder.ideal
  type 'a place = 'a Places.place
  type 'a res_elt = 'a Places.res_elt
  type 'a div_elt = 'a Divisor.divisor
  type 'a diff_elt = 'a Divisor.differential

  val DefaultBudget = FunFieldBudget.default
  val FunctionFieldFiniteField = AlgFunField.createFiniteField
  val FunctionFieldRat = AlgFunField.createRat
  val FunctionField = AlgFunField.create
  val Extend = AlgFunField.extend
  val Degree = AlgFunField.degree
  val Genus = AlgFunField.genus
  val ExactConstantField = AlgFunField.exactConstantField
  val Discriminant = AlgFunField.discriminant
  val IsSeparable = AlgFunField.isSeparable
  val IsGlobal = AlgFunField.isGlobal
  val Generator = AlgFunField.gen
  val BaseGenerator = AlgFunField.baseGen
  val Norm = AlgFunField.norm
  val Trace = AlgFunField.trace
  val MinimalPolynomial = AlgFunField.minPoly
  val RepresentationMatrix = AlgFunField.representationMatrix
  val EquationOrderFinite = FunOrder.equationOrderFinite
  val EquationOrderInfinite = FunOrder.equationOrderInfinite
  val MaximalOrderFinite = FunOrder.maximalOrderFinite
  val MaximalOrderInfinite = FunOrder.maximalOrderInfinite
  val Different = FunOrder.different
  val InfinitePlaces = Places.infinitePlaces
  val Decomposition = Places.decomposition
  val Places = Places.placesOfDegree
  val RationalPlaces = Places.rationalPlaces
  val Zeros = Places.zeros
  val Poles = Places.poles
  val Valuation = Places.valuation
  val UniformizingElement = Places.uniformizer
  val ResidueClassField = Places.residueFieldCtx
  val Evaluate = Places.evaluate
  val Expand = Places.expandAtPlace
  val DivisorFromList = Divisor.fromList
  val PrincipalDivisor = Divisor.principalDivisor
  val CanonicalDivisor = Divisor.canonicalDivisor
  val DifferentDivisor = Divisor.differentDivisor
  val Differential = Divisor.differential
  val Residue = Divisor.residue
  val Cartier = Divisor.cartier
  val RiemannRochSpace = RiemannRoch.riemannRochSpace
  val Dimension = RiemannRoch.dimension
  val IndexOfSpeciality = RiemannRoch.indexOfSpeciality
  val GapNumbers = RiemannRoch.gapNumbers
  val WeierstrassPlaces = RiemannRoch.weierstrassPlaces

  fun IsPrincipalDivisor d =
    case RiemannRoch.isPrincipalDivisor d of
      SOME a => (true, SOME a)
    | NONE => (false, NONE)

  val Automorphisms = RiemannRoch.automorphisms
  val ClassGroup = FunClassGroup.classGroup
  val ClassNumber = FunClassGroup.classNumber
  val LPolynomial = FunClassGroup.lPolynomial
  val ZetaFunction = FunClassGroup.zetaFunction
  val SUnitGroup = FunClassGroup.sUnitGroup
  val Regulator = FunClassGroup.regulator
end

(* Magma V2.30 typed Global Function Field CFT, Witt Vectors, and Drinfeld
   Modules compatibility facade (`H47`).

   Implements: MAGMA_FLD_FUN_AB where type 'a witt_ring = 'a WittRing.ring and type 'a witt_vec = 'a WittRing.vec and type 'a ore_ring = 'a DrinfeldMod.ore_ring and type 'a ore_poly = 'a DrinfeldMod.ore_poly and type ('k, 'a) drinfeld_mod = ('k, 'a) DrinfeldMod.module *)
structure MagmaFldFunAb :>
  MAGMA_FLD_FUN_AB
    where type 'a witt_ring = 'a WittRing.ring
    and type 'a witt_vec = 'a WittRing.vec
    and type 'a ore_ring = 'a DrinfeldMod.ore_ring
    and type 'a ore_poly = 'a DrinfeldMod.ore_poly
    and type ('k, 'a) drinfeld_mod = ('k, 'a) DrinfeldMod.module =
struct
  type 'a ray_class_group = 'a FunCft.ray_class_group
  type 'a abelian_ext = 'a FunCft.abelian_ext
  type 'a witt_ring = 'a WittRing.ring
  type 'a witt_vec = 'a WittRing.vec
  type 'a ore_ring = 'a DrinfeldMod.ore_ring
  type 'a ore_poly = 'a DrinfeldMod.ore_poly
  type ('k, 'a) drinfeld_mod = ('k, 'a) DrinfeldMod.module

  val RayResidueRing = FunCft.rayResidueRing
  val RayClassGroup = FunCft.rayClassGroup
  val AbelianExtension = FunCft.abelianExtension
  val Conductor = FunCft.conductor
  val ArtinMap = FunCft.artinMap
  val NormGroup = FunCft.normGroup
  val KummerExtension = FunCft.kummerExtension
  val ArtinSchreierExtension = FunCft.artinSchreierExtension
  val ExplicitFunctionField = FunCft.explicitAbelianField
  val WittRing = WittRing.create
  val WittVector = WittRing.fromVector
  val WittAdd = WittRing.add
  val WittMul = WittRing.mul
  val WittFrobenius = WittRing.frobenius
  val WittVerschiebung = WittRing.verschiebung
  val WittTeichmullerLift = WittRing.teichmuller
  val WittGhostComponents = WittRing.ghostComponents
  val ArtinSchreierWittExtension = WittRing.artinSchreierWittExtension
  val OrePolynomialRing = DrinfeldMod.oreCreateField
  val CarlitzModule = DrinfeldMod.carlitz
  val HayesModule = DrinfeldMod.hayesRank1
  val DrinfeldRank = DrinfeldMod.rank
  val TorsionPolynomial = DrinfeldMod.torsionPoly
  val PrimitiveTorsionPolynomial = DrinfeldMod.primitiveTorsionPoly
  val CarlitzRayClassField = DrinfeldMod.carlitzRayClassField
  val jInvariant = DrinfeldMod.jInvariant
end
