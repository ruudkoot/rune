(* Magma V2.30 typed compatibility facades for Lattices (`H31`), Lattices over
   Number Fields (`H32`), Lattices with Group Action (`H33`), Quadratic Forms
   (`H34`), and Binary Quadratic Forms (`H35`).

   Implements: MAGMA_LAT where type lat = LatticeExt.t and type isom_data = Lattice.isom_data *)
structure MagmaLat :>
  MAGMA_LAT
    where type lat = LatticeExt.t
    and type isom_data = Lattice.isom_data =
struct
  type lat = LatticeExt.t
  type isom_data = Lattice.isom_data
  type root_type = LatticeExt.root_type
  type voronoi_cell = LatticeExt.voronoi_cell
  type local_jordan = LatticeExt.local_jordan
  type genus_symbol = LatticeExt.genus_symbol
  type genus_opts = LatticeExt.genus_opts
  type minim_result = Lattice.minim_result
  type cvp_result = Lattice.cvp_result
  type auto_group = Lattice.auto_group

  val DefaultGenusOpts = LatticeExt.defaultGenusOpts
  val StandardLattice = LatticeExt.standardLattice
  val LatticeWithGram = LatticeExt.fromGram
  val LatticeWithRatGram = LatticeExt.fromRatGram
  val Lattice = LatticeExt.fromBasis
  val LatticeWithInner = LatticeExt.fromBasisWithInner
  val RootLattice = LatticeExt.rootLattice
  val LeechLattice = LatticeExt.leechLattice
  val CoxeterToddLattice = LatticeExt.coxeterToddK12
  val BarnesWallLattice = LatticeExt.barnesWallBW16
  val Rank = LatticeExt.rank
  val Degree = LatticeExt.degree
  val BasisMatrix = LatticeExt.basisMatrix
  val InnerProductMatrix = LatticeExt.innerProductMatrix
  val GramMatrix = LatticeExt.gramMatrix
  val IntGramMatrix = LatticeExt.intGramMatrix
  val Determinant = LatticeExt.discriminant
  val IsIntegral = LatticeExt.isIntegral
  val IsEven = LatticeExt.isEven
  val IsUnimodular = LatticeExt.isUnimodular
  val Level = LatticeExt.level
  val ScaledLattice = LatticeExt.scale

  val LLL = LatticeExt.lllReduce
  val LLLBasis = Lattice.lll
  val LLLGram = Lattice.lllGram
  val BKZ = Lattice.bkz
  val Seysen = Lattice.seysen
  val LinearRelation = Lattice.linDep

  fun ShortestVectors (l : lat) : minim_result =
    Lattice.qfMinim {gram = LatticeExt.intGramMatrix l, boundOpt = NONE, maxVecsOpt = NONE}

  fun ShortVectors (l : lat, bound : IntInf.int, maxVecsOpt : int option) : minim_result =
    Lattice.qfMinim {gram = LatticeExt.intGramMatrix l, boundOpt = SOME bound, maxVecsOpt = maxVecsOpt}

  val ShortVectorsGram = Lattice.qfMinim
  val ClosestVectors = Lattice.qfCvp

  fun ThetaSeries (l : lat, prec : int) : IntInf.int vector =
    Lattice.thetaSeries {gram = LatticeExt.intGramMatrix l, prec = prec}

  val ThetaSeriesGram = Lattice.thetaSeries
  val SuccessiveMinima = Lattice.successiveMinima
  val Sublattice = LatticeExt.sublattice
  val EvenSublattice = LatticeExt.evenSublattice
  val Dual = LatticeExt.dualLattice
  val DualGram = Lattice.dualGram
  val OverlayLattice = LatticeExt.overlayLattice
  val DirectSum = LatticeExt.directSum
  val DirectSumList = LatticeExt.directSumList
  val TensorProduct = LatticeExt.tensorProduct
  val Index = LatticeExt.index

  val VoronoiCell = LatticeExt.voronoiCell
  val JordanDecomposition = LatticeExt.localJordan
  val Genus = LatticeExt.genusSymbol
  val IsSameGenus = LatticeExt.isSameGenus
  val Mass = LatticeExt.mass
  val Neighbours = LatticeExt.pNeighbours
  val GenusRepresentatives = LatticeExt.genusRepresentatives

  fun AutomorphismGroup (l : lat) : auto_group =
    Lattice.qfAuto (LatticeExt.intGramMatrix l, [])

  val AutomorphismGroupGram = Lattice.qfAuto

  fun IsIsometric (l1 : lat, l2 : lat) : bool * IntMat.t option =
    case Lattice.qfIsom (Lattice.qfIsomInit (LatticeExt.intGramMatrix l1, NONE), LatticeExt.intGramMatrix l2) of
      SOME t => (true, SOME t)
    | NONE => (false, NONE)

  val IsomInit = Lattice.qfIsomInit
  val IsIsometricGram = Lattice.qfIsom
  val Orbits = Lattice.qfOrbits
  val PerfectionRank = Lattice.qfPerfection
end

(* Magma V2.30 typed Lattices over Number Fields compatibility facade (`H32`).

   Implements: MAGMA_LAT_NF where type lat = NfLattice.t *)
structure MagmaLatNF :>
  MAGMA_LAT_NF
    where type lat = NfLattice.t =
struct
  type lat = NfLattice.t
  type form_kind = NfLattice.form_kind
  type prime_split = NfLattice.prime_split
  type local_jordan_block = NfLattice.local_jordan_block
  type local_jordan = NfLattice.local_jordan
  type genus_symbol = NfLattice.genus_symbol
  type auto_group = NfLattice.auto_group
  type neighbor_opts = NfLattice.neighbor_opts

  val DefaultNeighborOpts = NfLattice.defaultNeighborOpts
  val NumberFieldLattice = NfLattice.quadraticLattice
  val HermitianLattice = NfLattice.hermitianLattice
  val FreeQuadraticLattice = NfLattice.freeQuadraticLattice
  val FreeHermitianLattice = NfLattice.freeHermitianLattice
  val Rank = NfLattice.rank
  val BaseRing = NfLattice.baseField
  val FormKind = NfLattice.formKind
  val GramMatrix = NfLattice.gramMatrix
  val PseudoBasis = NfLattice.pseudoBasis
  val SteinitzClass = NfLattice.steinitzClass
  val IsFree = NfLattice.isFree
  val Volume = NfLattice.volumeIdeal
  val Scale = NfLattice.scaleIdeal
  val Norm = NfLattice.normIdeal
  val IsIntegral = NfLattice.isIntegral
  val IsModular = NfLattice.isModular
  val IsUnimodular = NfLattice.isUnimodular
  val Dual = NfLattice.dualLattice
  val DirectSum = NfLattice.directSum
  val Rescale = NfLattice.scale
  val ScaleByIdeal = NfLattice.rescaleIdeal
  val IsDefinite = NfLattice.isDefinite
  val TraceLattice = NfLattice.traceLattice
  val ShortVectors = NfLattice.shortVectors
  val AutomorphismGroup = NfLattice.automorphismGroup
  val AutomorphismOrder = NfLattice.automorphismOrder

  fun IsIsometric (l1 : lat, l2 : lat) : bool * Nf.elt vector vector option =
    case NfLattice.isIsometric (l1, l2) of
      SOME u => (true, SOME u)
    | NONE => (false, NONE)

  val JordanDecomposition = NfLattice.localJordan
  val Genus = NfLattice.genus
  val IsSameGenus = NfLattice.isSameGenus
  val Mass = NfLattice.mass
  val Neighbours = NfLattice.pNeighbours
  val GenusRepresentatives = NfLattice.genusRepresentatives
end

(* Magma V2.30 typed Lattices with Group Action compatibility facade (`H33`).

   Implements: MAGMA_GLAT where type glat = GLattice.t *)
structure MagmaGLat :>
  MAGMA_GLAT
    where type glat = GLattice.t =
struct
  type glat = GLattice.t

  val GLattice = GLattice.fromGenerators
  val GLatticeWithForm = GLattice.fromGeneratorsWithForm
  val PermutationModuleZ = GLattice.fromPermGroup
  val FromLattice = GLattice.fromLattice
  val FromGram = GLattice.fromGram
  val NaturalGModule = GLattice.natural
  val TrivialGLattice = GLattice.trivial
  val Dual = GLattice.dual
  val DirectSum = GLattice.directSum
  val TensorProduct = GLattice.tensorProduct
  val SymmetricSquare = GLattice.symmetricSquare
  val ExteriorSquare = GLattice.exteriorSquare
  val Dimension = GLattice.dimension
  val ActionGenerators = GLattice.generators
  val GramMatrix = GLattice.gramMatrix
  val ToMatGroup = GLattice.toMatGroup
  val Order = GLattice.groupOrder
  val GroupElements = GLattice.groupElements
  val InvariantForms = GLattice.invariantForms
  val SymmetricForms = GLattice.symInvariantForms
  val AntisymmetricForms = GLattice.skewInvariantForms
  val PositiveDefiniteForm = GLattice.positiveDefiniteForm
  val Hom = GLattice.homSpace
  val EndomorphismRing = GLattice.endomorphismRing
  val IsIsomorphic = GLattice.isGIsomorphic
  val IsGLZConjugate = GLattice.isZClassEquivalent
  val SublatticeFromBasis = GLattice.sublatticeFromBasis
  val MaximalSublattices = GLattice.maximalSublattices
  val MinimalSuperlattices = GLattice.minimalSuperlattices
  val Sublattices = GLattice.centeredSublattices
  val ZClasses = GLattice.zClassRepresentatives
  val GIsomClasses = GLattice.gIsomRepresentatives
  val BravaisGroup = GLattice.bravaisGroup
  val BravaisDual = GLattice.bravaisDual
  val IsBravaisGroup = GLattice.isBravaisGroup
end

(* Magma V2.30 typed Quadratic Forms compatibility facade (`H34`).

   Implements: MAGMA_QUAD_FORM *)
structure MagmaQuadForm :> MAGMA_QUAD_FORM =
struct
  type solve_result = QuadForm.solve_result
  type 'a diag_result = 'a QuadFormExt.diag_result
  type 'a char2_canonical = 'a QuadFormExt.char2_canonical
  type rat_diag_result = QuadFormExt.rat_diag_result

  val BilinearEval = QuadForm.bil
  val Eval = QuadForm.eval
  val EvalMatrix = QuadForm.evalMat
  val GaussReduction = QuadForm.gaussRed
  val Signature = QuadForm.sign
  val Minimize = QuadForm.minimize
  val Solve = QuadForm.solve
  val Parametrize = QuadForm.param

  val OrthogonalizeGramFinite = QuadFormExt.diagonalizeFinite
  val Char2CanonicalFinite = QuadFormExt.char2CanonicalFinite
  val ArfInvariant = QuadFormExt.arfInvariantFinite
  val WittIndexFinite = QuadFormExt.wittIndexFinite
  val IsotropicVectorFinite = QuadFormExt.isotropicVectorFinite
  val IsIsometricFinite = QuadFormExt.isIsometricFinite

  val OrthogonalizeGram = QuadFormExt.diagonalizeRat
  val HasseMinkowskiInvariant = QuadFormExt.hasseWittInvariant
  val WittInvariant = QuadFormExt.wittInvariant
  val RamifiedPrimes = QuadFormExt.ramifiedPrimes
  val IsLocallyIsometric = QuadFormExt.isIsometricPadic
  val IsIsometric = QuadFormExt.isIsometricRat
  val IsLocallyIsotropic = QuadFormExt.isIsotropicPadic
  val IsIsotropic = QuadFormExt.isIsotropicRat
  val WittIndex = QuadFormExt.wittIndexRat
  val IsotropicSubspace = QuadFormExt.isotropicSubspaceRat
  val HyperbolicSplitting = QuadFormExt.wittDecompositionRat
end

(* Magma V2.30 typed Binary Quadratic Forms compatibility facade (`H35`).

   Implements: MAGMA_QUAD_BIN where type form = Qfb.t *)
structure MagmaQuadBin :>
  MAGMA_QUAD_BIN
    where type form = Qfb.t =
struct
  type form = Qfb.t
  type sl2 = Qfb.sl2
  type class_group_result = Qfb.class_group_result

  val QuadraticForm = Qfb.make
  val Coefficients = Qfb.coeffs
  val Discriminant = Qfb.disc
  val IsPositiveDefinite = Qfb.isPositiveDefinite
  val Eval = Qfb.eval
  val Reduction = Qfb.red
  val ReductionSL2 = Qfb.redSl2
  val Composition = Qfb.comp
  val CompositionRaw = Qfb.compRaw
  val Nucomp = Qfb.nucomp
  val Power = Qfb.pow
  val Nupow = Qfb.nupow
  val PrimeForm = Qfb.primeForm
  val ClassNumber = Qfb.classNo
  val HurwitzClassNumber = Qfb.hurwitzClassNo
  val Cornacchia = Qfb.cornacchia
  val Cornacchia4 = Qfb.cornacchia4
  val Solve = Qfb.solve
  val IsFundamentalDiscriminant = Qfb.isFundamentalDiscriminant
  val Conductor = Qfb.conductor
  val FundamentalDiscriminant = Qfb.fundamentalDiscriminant
  val PrincipalForm = Qfb.principalForm
  val IsEquivalent = Qfb.isEquivalent
  val EquivalentTransform = Qfb.equivalentTransform
  val ClassGroup = Qfb.classGroup
  val AmbiguousForms = Qfb.ambiguousForms
  val GenusCharacters = Qfb.genusCharacters
  val RepresentPrime = Qfb.representPrime
  val HilbertClassPolynomial = Qfb.hilbertClassPoly
  val WeberClassPolynomial = Qfb.weberClassPoly
end
