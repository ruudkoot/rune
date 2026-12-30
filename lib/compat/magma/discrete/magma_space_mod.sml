(* Magma V2.30 typed compatibility facades for Vector Spaces (`H29`), Polar
   Spaces (`H30`), Modules over Rings (`H59`-`H60`), Chain Complexes (`H62`),
   and Multilinear Tensor Spaces (`H63`).

   Implements: MAGMA_MOD_TUP_FLD where type 'a space = 'a VecSpace.t *)
structure MagmaModTupFld :>
  MAGMA_MOD_TUP_FLD
    where type 'a space = 'a VecSpace.t =
struct
  type 'a space = 'a VecSpace.t
  type 'a hom_space = 'a VecSpace.hom_space

  val VectorSpace = VecSpace.fullSpace
  val KSpace = VecSpace.fullSpace
  val AbstractVectorSpace = VecSpace.abstractSpace
  val ZeroSpace = VecSpace.zeroSpace
  val SubspaceFromGenerators = VecSpace.fromGenerators
  val VectorSpaceWithBasis = VecSpace.withBasis
  val InnerProductSpace = VecSpace.innerProductSpace
  val WithInnerProduct = VecSpace.withInnerProduct
  val BaseField = VecSpace.field
  val Dimension = VecSpace.dimension
  val Degree = VecSpace.degree
  val Basis = VecSpace.basis
  val BasisMatrix = VecSpace.basisMatrix
  val EchelonForm = VecSpace.echelonBasis
  val Zero = VecSpace.zero
  val Equal = VecSpace.equal
  val IsSubspace = VecSpace.isSubspace
  val Member = VecSpace.member
  val Coordinates = VecSpace.coordinates
  val CoordinatesOpt = VecSpace.coordinatesOpt
  val FromCoordinates = VecSpace.fromCoordinates
  val Subspace = VecSpace.subspace
  val Sum = VecSpace.sum
  val Meet = VecSpace.meet
  val Complement = VecSpace.complement
  val Quotient = VecSpace.quotient
  val DirectSum = VecSpace.directSum
  val DirectSumList = VecSpace.directSumList
  val Dual = VecSpace.dual
  val Hom = VecSpace.homSpace
  val InnerProduct = VecSpace.innerProduct
  val GramMatrix = VecSpace.gramMatrix
  val OrthogonalComplement = VecSpace.orthogonalComplement
  val OrthogonalizeGram = VecSpace.orthogonalBasis
end

(* Magma V2.30 typed Polar Spaces compatibility facade (`H30`).

   Implements: MAGMA_FLD_FORMS where type 'a space = 'a PolarSpace.t *)
structure MagmaFldForms :>
  MAGMA_FLD_FORMS
    where type 'a space = 'a PolarSpace.t =
struct
  type 'a space = 'a PolarSpace.t
  type form_kind = PolarSpace.form_kind
  type orth_type = PolarSpace.orth_type
  type 'a witt_decomp = 'a PolarSpace.witt_decomp

  val SymplecticSpace = PolarSpace.symplectic
  val UnitarySpace = PolarSpace.unitary
  val QuadraticSpaceSym = PolarSpace.orthogonalSym
  val QuadraticSpace = PolarSpace.orthogonalQuad
  val SymplecticSpaceFinite = PolarSpace.symplecticFinite
  val UnitarySpaceFinite = PolarSpace.unitaryFinite
  val QuadraticSpaceSymFinite = PolarSpace.orthogonalSymFinite
  val QuadraticSpaceFinite = PolarSpace.orthogonalQuadFinite
  val QuadraticSpaceRat = PolarSpace.orthogonalRat
  val Kind = PolarSpace.kind
  val BaseField = PolarSpace.field
  val Dimension = PolarSpace.dimension
  val GramMatrix = PolarSpace.gramMatrix
  val QuadraticMatrix = PolarSpace.quadMatrix
  val EvalBilinear = PolarSpace.evalBilinear
  val EvalQuadratic = PolarSpace.evalQuad
  val BilinearRadical = PolarSpace.bilinearRadical
  val Radical = PolarSpace.radical
  val IsNondegenerate = PolarSpace.isNondegenerate
  val IsSingular = PolarSpace.isSingular
  val IsIsotropicVector = PolarSpace.isIsotropicVec
  val IsSingularVector = PolarSpace.isSingularVec
  val IsIsotropic = PolarSpace.isIsotropic
  val IsTotallyIsotropic = PolarSpace.isTotallyIsotropic
  val IsTotallySingular = PolarSpace.isTotallySingular
  val OrthogonalComplement = PolarSpace.orthComplement
  val HyperbolicSplitting = PolarSpace.wittDecomposition
  val WittIndex = PolarSpace.wittIndex
  val HyperbolicBasis = PolarSpace.hyperbolicBasis
  val MaximalTotallyIsotropic = PolarSpace.maximalTotallyIsotropic
  val ArfInvariant = PolarSpace.arfInvariantOpt
  val FormType = PolarSpace.formType
  val TransformForm = PolarSpace.transformForm
  val IsIsometry = PolarSpace.isIsometry
  val IsIsometryBetween = PolarSpace.isIsometryBetween
end

(* Magma V2.30 typed Modules over Rings compatibility facade (`H59`-`H60`).

   Implements: MAGMA_MOD_RNG where type 'a module = 'a ModRng.t and type 'a mod_hom = 'a ModRng.mod_hom and type 'a ring_mod = 'a ModRng.ring_mod *)
structure MagmaModRng :>
  MAGMA_MOD_RNG
    where type 'a module = 'a ModRng.t
    and type 'a mod_hom = 'a ModRng.mod_hom
    and type 'a ring_mod = 'a ModRng.ring_mod =
struct
  type 'a module = 'a ModRng.t
  type 'a mod_hom = 'a ModRng.mod_hom
  type 'a hom_module = 'a ModRng.hom_module
  type 'a ring_mod = 'a ModRng.ring_mod

  val RModule = ModRng.free
  val RSpace = ModRng.free
  val FreeZModule = ModRng.freeZ
  val SubmoduleFromGenerators = ModRng.fromGenerators
  val FromIntMatrix = ModRng.fromIntMat
  val QuotientFromRelations = ModRng.fromRelations
  val FromIntRelations = ModRng.fromIntRelations
  val BaseRing = ModRng.euclideanCtx
  val Degree = ModRng.degree
  val GeneratorMatrix = ModRng.generatorMatrix
  val RelationMatrix = ModRng.relationMatrix
  val Invariants = ModRng.invariantFactors
  val ElementaryDivisors = ModRng.elementaryDivisorsWith
  val ElementaryDivisorsZ = ModRng.elementaryDivisorsZ
  val Rank = ModRng.freeRank
  val IsFree = ModRng.isFree
  val IsZero = ModRng.isZero
  val ToAbelianGroup = ModRng.toAbelianGroup
  val Equal = ModRng.equal
  val Zero = ModRng.zero
  val Reduce = ModRng.reduce
  val EqualElem = ModRng.equalElem
  val Member = ModRng.member
  val Coordinates = ModRng.coordinates
  val CoordinatesOpt = ModRng.coordinatesOpt
  val ModuleContext = ModRng.toModuleCtx
  val Submodule = ModRng.submodule
  val IsSubmodule = ModRng.isSubmodule
  val TorsionSubmodule = ModRng.torsionSubmodule
  val Sum = ModRng.sum
  val Meet = ModRng.meet
  val Quotient = ModRng.quotient
  val DirectSum = ModRng.directSum
  val HomFromImages = ModRng.homFromImages
  val HomFromMatrix = ModRng.homFromMatrix
  val ApplyHom = ModRng.applyHom
  val ComposeHom = ModRng.composeHom
  val ToMathHom = ModRng.toMathHom
  val Kernel = ModRng.kernel
  val Image = ModRng.image
  val Hom = ModRng.homSpace
  val FreeRingModule = ModRng.freeOverRing
  val RingModuleRank = ModRng.ringModRank
  val RingModuleContext = ModRng.ringModCtx
  val RingModuleDirectSum = ModRng.ringDirectSum
  val RingModuleHom = ModRng.ringHomFromMatrix
end

(* Magma V2.30 typed Chain Complexes compatibility facade (`H62`).

   Implements: MAGMA_MOD_CPX where type z_complex = ChainComplex.z_complex and type 'a field_complex = 'a ChainComplex.field_complex and type z_chain_map = ChainComplex.z_chain_map and type 'a field_chain_map = 'a ChainComplex.field_chain_map *)
structure MagmaModCpx :>
  MAGMA_MOD_CPX
    where type z_complex = ChainComplex.z_complex
    and type 'a field_complex = 'a ChainComplex.field_complex
    and type z_chain_map = ChainComplex.z_chain_map
    and type 'a field_chain_map = 'a ChainComplex.field_chain_map =
struct
  type z_complex = ChainComplex.z_complex
  type 'a field_complex = 'a ChainComplex.field_complex
  type z_chain_map = ChainComplex.z_chain_map
  type 'a field_chain_map = 'a ChainComplex.field_chain_map

  val VerifyBoundaryZ = ChainComplex.verifyBoundaryZ
  val ComplexZ = ChainComplex.fromIntMats
  val ComplexSparseZ = ChainComplex.fromSparseZ
  val DegreesZ = ChainComplex.degreesZ
  val TermRankZ = ChainComplex.rankZ
  val BoundaryMapZ = ChainComplex.differentialZ
  val HomologyZ = ChainComplex.homologyZ
  val BettiNumberZ = ChainComplex.bettiNumberZ
  val EulerCharacteristicZ = ChainComplex.eulerCharacteristicZ
  val IsExactZ = ChainComplex.isExactZ
  val VerifyChainMapZ = ChainComplex.verifyChainMapZ
  val ChainMapZ = ChainComplex.chainMapZ
  val MapAtZ = ChainComplex.mapAtZ
  val InducedMapOnHomologyZ = ChainComplex.inducedHomologyZ
  val ShiftZ = ChainComplex.shiftZ
  val DirectSumZ = ChainComplex.directSumZ
  val MappingConeZ = ChainComplex.mappingConeZ

  val VerifyBoundary = ChainComplex.verifyBoundaryField
  val Complex = ChainComplex.fromFieldMats
  val BaseField = ChainComplex.fieldOf
  val Degrees = ChainComplex.degreesField
  val TermRank = ChainComplex.rankField
  val BoundaryMap = ChainComplex.differentialField
  val Homology = ChainComplex.homologyField
  val BettiNumber = ChainComplex.bettiNumberField
  val EulerCharacteristic = ChainComplex.eulerCharacteristicField
  val IsExact = ChainComplex.isExactField
  val VerifyChainMap = ChainComplex.verifyChainMapField
  val ChainMap = ChainComplex.chainMapField
  val MapAt = ChainComplex.mapAtField
  val InducedMapOnHomology = ChainComplex.inducedHomologyField
  val Shift = ChainComplex.shiftField
  val DirectSum = ChainComplex.directSumField
  val MappingCone = ChainComplex.mappingConeField
end

(* Magma V2.30 typed Multilinear Algebra compatibility facade (`H63`).

   Implements: MAGMA_TEN_SPC where type 'a tensor = 'a Multilinear.tensor *)
structure MagmaTenSpc :>
  MAGMA_TEN_SPC
    where type 'a tensor = 'a Multilinear.tensor =
struct
  type 'a tensor = 'a Multilinear.tensor
  type 'a op_algebra = 'a Multilinear.op_algebra
  type 'a pair_algebra = 'a Multilinear.pair_algebra
  type 'a adjoint_algebra = 'a Multilinear.adjoint_algebra
  type 'a decomp_result = 'a Multilinear.decomp_result
  type 'a orth_decomp_result = 'a Multilinear.orth_decomp_result

  val Tensor = Multilinear.fromStructureConstants
  val TensorFromTabulate = Multilinear.fromTabulate
  val TensorFromForms = Multilinear.fromBilinearForms
  val TensorFromAlgebra = Multilinear.fromAlgebraTable
  val BaseField = Multilinear.field
  val Valence = Multilinear.valence
  val CodomainDimension = Multilinear.codomainDim
  val DomainDimensions = Multilinear.domainDims
  val Frame = Multilinear.frame
  val StructureConstants = Multilinear.structureConstants
  val Equal = Multilinear.equal
  val Eval = Multilinear.eval
  val SystemOfForms = Multilinear.systemOfForms
  val Slice = Multilinear.slice
  val Contraction = Multilinear.contraction
  val DirectSum = Multilinear.directSum
  val ApplyIsotopism = Multilinear.applyIsotopism
  val Radical = Multilinear.radical
  val Radicals = Multilinear.radicals
  val Image = Multilinear.image
  val IsNondegenerate = Multilinear.isNondegenerate
  val IsAlternating = Multilinear.isAlternating
  val IsSymmetric = Multilinear.isSymmetric
  val DerivationAlgebra = Multilinear.derivations
  val AlgebraDerivations = Multilinear.algebraDerivations
  val Centroid = Multilinear.centroid
  val LeftNucleus = Multilinear.leftNucleus
  val MidNucleus = Multilinear.midNucleus
  val RightNucleus = Multilinear.rightNucleus
  val AdjointAlgebra = Multilinear.adjointAlgebra
  val IsHomotopism = Multilinear.homotopismCheck
  val IsIsotopism = Multilinear.isotopismCheck
  val CentralDecomposition = Multilinear.centralDecomposition
  val CentralDecompositionRat = Multilinear.centralDecompositionRat
  val CentralDecompositionFinite = Multilinear.centralDecompositionFinite
  val OrthogonalDecomposition = Multilinear.orthogonalDecomposition
  val OrthogonalDecompositionRat = Multilinear.orthogonalDecompositionRat
  val OrthogonalDecompositionFinite = Multilinear.orthogonalDecompositionFinite
end
