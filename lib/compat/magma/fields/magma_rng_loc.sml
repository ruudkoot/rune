(* Magma V2.30 typed compatibility facades for p-Adic Rings and Extensions
   (`H49`), General Local Fields (`H50`), Series Rings over p-Adic Rings
   (`H57`), and Local Galois Representations (`H58`).

   Implements: MAGMA_RNG_LOC where type ext = PadicExt.ext and type elt = PadicExt.elt *)
structure MagmaRngLoc :>
  MAGMA_RNG_LOC
    where type ext = PadicExt.ext
    and type elt = PadicExt.elt =
struct
  type prec_mode = PadicExt.prec_mode
  type ext = PadicExt.ext
  type elt = PadicExt.elt
  type artin_symbol = PadicExt.artin_symbol

  fun pAdicField (p : IntInf.int, prec : int) : ext =
    PadicExt.baseField (p, PadicExt.FixedPrec prec)

  val pAdicFieldWithMode = PadicExt.baseField
  val pAdicBaseField = Padic.makeField
  val UnramifiedExtension = PadicExt.unramified
  val UnramifiedExtensionFromPoly = PadicExt.unramifiedFromPoly
  val TotallyRamifiedExtension = PadicExt.totallyRamified
  val TotallyRamifiedExtensionOver = PadicExt.totallyRamifiedOver
  val Prime = PadicExt.prime
  val RamificationIndex = PadicExt.ramIndex
  val InertiaDegree = PadicExt.inertiaDeg
  val Degree = PadicExt.degree
  val UniformizingElement = PadicExt.uniformizer
  val ResidueClassField = PadicExt.residueField
  val FromInt = PadicExt.fromInt
  val FromRat = PadicExt.fromRat
  val Add = PadicExt.add
  val Sub = PadicExt.sub
  val Mul = PadicExt.mul
  val ExactQuotient = PadicExt.divF
  val Valuation = PadicExt.valuation
  val RelativePrecision = PadicExt.relPrec
  val AbsolutePrecision = PadicExt.absPrec
  val ChangePrecision = PadicExt.changePrec
  val TeichmullerLift = PadicExt.teichmuller
  val FrobeniusImage = PadicExt.frobenius
  val Norm = PadicExt.norm
  val Trace = PadicExt.trace
  val MinimalPolynomial = PadicExt.minPoly
  val CharacteristicPolynomial = PadicExt.charPoly
  val Roots = PadicExt.roots
  val Factorization = PadicExt.factor
  val NewtonPolygon = PadicPoly.newtonPoly
  val HilbertSymbol = PadicExt.hilbertSymbol
  val IsLocalNorm = PadicExt.isLocalNorm
  val LocalConductor = PadicExt.localConductor
  val LocalArtinSymbol = PadicExt.localArtinSymbol

  fun PadicFields (p : IntInf.int, deg : int) : PadicPoly.local_ext list =
    PadicPoly.padicFields (p, deg, false)

  val ValuationRingContext = PadicExt.valRingEuclideanCtx
end

(* Magma V2.30 typed General Local Fields compatibility facade (`H50`).

   Implements: MAGMA_RNG_LOC_A where type fld = LocalField.field and type elt = LocalField.elt *)
structure MagmaRngLocA :>
  MAGMA_RNG_LOC_A
    where type fld = LocalField.field
    and type elt = LocalField.elt =
struct
  type fld = LocalField.field
  type elt = LocalField.elt
  type auto_group = LocalField.auto_group
  type ram_filtration = LocalField.ram_filtration
  type subfield_info = LocalField.subfield_info
  type completion_info = LocalField.completion_info

  val LocalField = LocalField.fromIntPoly
  val LocalFieldRat = LocalField.fromRatPoly
  val LocalFieldPadic = LocalField.fromPadicPoly
  val LocalFieldFromTower = LocalField.fromTower
  val Prime = LocalField.prime
  val Degree = LocalField.degree
  val RamificationDegree = LocalField.ramIndex
  val InertiaDegree = LocalField.inertiaDeg
  val Discriminant = LocalField.discVal
  val Different = LocalField.differentVal
  val DefiningPolynomial = LocalField.definingPoly
  val ResidueClassField = LocalField.residueField
  val UniformizingElement = LocalField.uniformizer
  val IntegralBasis = LocalField.integralBasis
  val Valuation = LocalField.valuation
  val Norm = LocalField.norm
  val Trace = LocalField.trace
  val MinimalPolynomial = LocalField.minPoly
  val AutomorphismGroup = LocalField.automorphismGroup
  val RamificationFiltration = LocalField.ramificationFiltration
  val HerbrandPhi = LocalField.herbrandPhi
  val HerbrandPsi = LocalField.herbrandPsi
  val UpperRamificationSubgroup = LocalField.upperSubgroup
  val Subfields = LocalField.subfields

  fun IsIsomorphic (k1 : fld, k2 : fld) : bool * (elt, elt) MathMap.iso option =
    case LocalField.isomorphismOpt (k1, k2) of
      SOME iso => (true, SOME iso)
    | NONE => (false, NONE)

  val Completion = LocalField.completionsAtPrime
end

(* Magma V2.30 typed Series Rings over p-Adic Rings compatibility facade (`H57`).

   Implements: MAGMA_RNG_SLOPE where type ring = SlopeRing.ring and type elt = SlopeRing.elt *)
structure MagmaRngSlope :>
  MAGMA_RNG_SLOPE
    where type ring = SlopeRing.ring
    and type elt = SlopeRing.elt =
struct
  type ring = SlopeRing.ring
  type elt = SlopeRing.elt
  type weierstrass_prep = SlopeRing.weierstrass_prep
  type weierstrass_div = SlopeRing.weierstrass_div
  type slope_factor = SlopeRing.slope_factor

  val SlopeRing = SlopeRing.make
  val Prime = SlopeRing.prime
  val Slope = SlopeRing.slope
  val FromIntPoly = SlopeRing.fromIntPoly
  val FromRatPoly = SlopeRing.fromRatPoly
  val FromPadicPoly = SlopeRing.fromPadicPoly
  val Valuation = SlopeRing.gaussVal
  val WeierstrassDegree = SlopeRing.weierstrassDegree
  val IsUnit = SlopeRing.isUnit
  val Add = SlopeRing.add
  val Mul = SlopeRing.mul
  val Evaluate = SlopeRing.eval
  val NewtonPolygon = SlopeRing.newtonPolygon
  val SlopesInDisc = SlopeRing.slopesInDisc
  val WeierstrassPreparation = SlopeRing.weierstrassPrep
  val WeierstrassDivision = SlopeRing.weierstrassDiv
  val Factorization = SlopeRing.factor
  val Roots = SlopeRing.roots
  val RingContext = SlopeRing.ringCtx
end

(* Magma V2.30 typed Local Galois Representations compatibility facade (`H58`).

   Implements: MAGMA_GAL_REP where type rep = LocalGalRep.rep *)
structure MagmaGalRep :>
  MAGMA_GAL_REP
    where type rep = LocalGalRep.rep =
struct
  type rep = LocalGalRep.rep
  type inertia_invariants = LocalGalRep.inertia_invariants

  val TrivialRepresentation = LocalGalRep.trivial
  val UnramifiedCharacter = LocalGalRep.unramifiedChar
  val CyclotomicCharacter = LocalGalRep.cyclotomicChar
  val TameCharacter = LocalGalRep.tameChar
  val LocalCharacter = LocalGalRep.localChar
  val FromDirichletCharAtPrime = LocalGalRep.fromDirichletCharAtPrime
  val PrincipalSeries = LocalGalRep.principalSeries
  val SP = LocalGalRep.steinberg
  val SpecialRepresentation = LocalGalRep.special
  val InducedQuadraticUnramified = LocalGalRep.inducedQuadUnram
  val InducedQuadraticTame = LocalGalRep.inducedQuadTame
  val FromLocalFieldRegular = LocalGalRep.fromLocalFieldRegular
  val DirectSum = LocalGalRep.directSum
  val TensorProduct = LocalGalRep.tensor
  val Dual = LocalGalRep.dual
  val Twist = LocalGalRep.twist
  val Determinant = LocalGalRep.determinant
  val Semisimplification = LocalGalRep.frobeniusSemisimplify
  val Degree = LocalGalRep.dimension
  val IsUnramified = LocalGalRep.isUnramified
  val IsTamelyRamified = LocalGalRep.isTamelyRamified
  val IsSemisimple = LocalGalRep.isSemisimple
  val InertiaInvariants = LocalGalRep.inertiaInvariants
  val ConductorExponent = LocalGalRep.artinConductor
  val SwanConductor = LocalGalRep.swanConductor
  val EulerFactor = LocalGalRep.eulerFactor
  val EulerFactorRational = LocalGalRep.eulerFactorRatOpt
  val EpsilonFactor = LocalGalRep.epsilonFactor
  val RootNumber = LocalGalRep.rootNumber
end
