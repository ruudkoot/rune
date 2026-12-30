(* Magma V2.30 typed compatibility facades for Linear Codes over Finite Fields
   (`H165`), Algebraic-Geometric Codes (`H166`), LDPC Codes (`H167`), Linear
   Codes over Finite Rings (`H168`), Linear Codes over `Z_4` (`H169`), Additive
   Codes (`H170`), Quantum Codes (`H171`), Pseudo-Random Bit Sequences
   (`H172`), and Linear Programming (`H173`).

   Implements: MAGMA_CODE_FLD where type code = LinCode.t *)
structure MagmaCodeFld :>
  MAGMA_CODE_FLD
    where type code = LinCode.t =
struct
  type code = LinCode.t
  type codeword = LinCode.codeword
  type poly = LinCode.poly
  type weight_dist = LinCode.weight_dist
  type min_weight_result = LinCode.min_weight_result
  type min_weight_partial = LinCode.min_weight_partial
  type aut_group = LinCode.aut_group
  type standard_form = LinCode.standard_form
  type bklc_entry = LinCode.bklc_entry
  type bklc_hook = LinCode.bklc_hook
  type budget = CodeBudget.t

  val DefaultBudget = CodeBudget.default
  val Strict16MiBBudget = CodeBudget.strict16MiB

  val LinearCode = LinCode.fromGeneratorMatrix
  val LinearCodeFromParityCheck = LinCode.fromParityCheckMatrix
  val ZeroCode = LinCode.zeroCode
  val UniverseCode = LinCode.universeCode
  val RepetitionCode = LinCode.repetitionCode
  val ZeroSumCode = LinCode.evenWeightCode
  val BaseField = LinCode.field
  val Length = LinCode.length
  val Dimension = LinCode.dimension
  val Redundancy = LinCode.redundancy
  val Cardinality = LinCode.cardinality
  val InformationRate = LinCode.rate
  val GeneratorMatrix = LinCode.generatorMatrix
  val ParityCheckMatrix = LinCode.parityCheckMatrix
  val Pivots = LinCode.pivots
  val StandardForm = LinCode.standardForm
  val Equal = LinCode.equal
  val IsSubcode = LinCode.isSubcode
  val Member = LinCode.member
  val Encode = LinCode.encode
  val Syndrome = LinCode.syndrome
  val Weight = LinCode.hammingWeight
  val Distance = LinCode.hammingDistance
  val ApplyPermutation = LinCode.applyPerm
  val PermuteCode = LinCode.permuteCode
  val Dual = LinCode.dual
  val IsSelfOrthogonal = LinCode.isSelfOrthogonal
  val IsSelfDual = LinCode.isSelfDual
  val PunctureCode = LinCode.puncture
  val ShortenCode = LinCode.shorten
  val ExtendCode = LinCode.extend
  val PlotkinSum = LinCode.plotkin
  val DirectSum = LinCode.directSum
  val Sum = LinCode.sum
  val Meet = LinCode.intersect
  val Hull = LinCode.hull
  val Subcode = LinCode.subcode
  val HammingCode = LinCode.hammingCode
  val SimplexCode = LinCode.simplexCode
  val GolayCodeBinary23 = LinCode.binaryGolay23
  val GolayCodeBinary24 = LinCode.binaryGolay24
  val GolayCodeTernary11 = LinCode.ternaryGolay11
  val GolayCodeTernary12 = LinCode.ternaryGolay12
  val CyclicCode = LinCode.cyclicCode
  val ConstaCyclicCode = LinCode.constacyclicCode
  val BCHCode = LinCode.bchCode
  val ReedSolomonCode = LinCode.reedSolomonCode
  val GRSCode = LinCode.generalizedReedSolomon
  val ReedMullerCode = LinCode.reedMullerCode
  val QRCode = LinCode.quadraticResidueCode
  val GoppaCode = LinCode.classicalGoppaCode
  val MinimumWeight = LinCode.minimumWeight
  val WeightDistribution = LinCode.weightDistribution
  val WeightEnumerator = LinCode.weightEnumerator
  val MacWilliamsTransform = LinCode.macWilliams
  val CosetLeaders = LinCode.cosetLeaders
  val CoveringRadius = LinCode.coveringRadius
  val SyndromeDecode = LinCode.syndromeDecode
  val DecodeBchRs = LinCode.decodeBchRs
  val AutomorphismGroup = LinCode.automorphismGroup
  val PermutationGroup = LinCode.permutationGroup
  val IsEquivalent = LinCode.isMonomiallyEquivalent
  val SingletonBound = LinCode.singletonBound
  val HammingBound = LinCode.hammingBound
  val PlotkinBound = LinCode.plotkinBound
  val GriesmerBound = LinCode.griesmerBound
  val GilbertVarshamovLinearBound = LinCode.gilbertVarshamovBound
  val BKLC = LinCode.bklcBounds
end

(* Magma V2.30 typed Algebraic-Geometric Codes compatibility facade (`H166`).

   Implements: MAGMA_CODE_ALG where type code = AgCode.t *)
structure MagmaCodeAlG :>
  MAGMA_CODE_ALG
    where type code = AgCode.t =
struct
  type code = AgCode.t
  type kind = AgCode.kind
  type codeword = AgCode.codeword
  type decode_result = AgCode.decode_result

  val AlgebraicGeometricCode = AgCode.evalCode
  val AlgebraicGeometricDualCode = AgCode.diffCode
  val Dual = AgCode.dualCode
  val HermitianCode = AgCode.hermitianCode
  val HermitianDualCode = AgCode.hermitianDualCode
  val EllipticCode = AgCode.ellipticCode
  val EllipticShortCode = AgCode.ellipticShortCode
  val RationalAGCode = AgCode.rationalAgCode
  val Kind = AgCode.kindOf
  val BaseField = AgCode.field
  val FunctionField = AgCode.funField
  val Places = AgCode.places
  val SupportDivisor = AgCode.supportDivisor
  val Divisor = AgCode.divisor
  val Genus = AgCode.genus
  val Length = AgCode.length
  val Dimension = AgCode.dimension
  val DesignedMinimumDistance = AgCode.designedMinimumDistance
  val DecodingRadius = AgCode.decodingRadius
  val ToLinearCode = AgCode.toLinCode
  val GeneratorMatrix = AgCode.generatorMatrix
  val ParityCheckMatrix = AgCode.parityCheckMatrix
  val Member = AgCode.member
  val Encode = AgCode.encode
  val EvalFunction = AgCode.evalFunction
  val ResidueDifferential = AgCode.residueDifferential
  val GoppaDecode = AgCode.decode
  val GoppaDecodeWithInfo = AgCode.decodeWithInfo
  val GoppaDecodeWithDivisor = AgCode.decodeWithDivisor
end

(* Magma V2.30 typed LDPC Codes compatibility facade (`H167`).

   Implements: MAGMA_CODE_LDPC where type code = LdpcCode.t *)
structure MagmaCodeLDPC :>
  MAGMA_CODE_LDPC
    where type code = LdpcCode.t =
struct
  type code = LdpcCode.t
  type bp_result = LdpcCode.bp_result
  type degree_dist = LdpcCode.degree_dist

  val LDPCCode = LdpcCode.fromParityCheck
  val FromTriplets = LdpcCode.fromTriplets
  val GallagerCode = LdpcCode.gallager
  val MargulisCode = LdpcCode.margulis
  val QuasiCyclicCode = LdpcCode.quasiCyclic
  val ParityCheckMatrix = LdpcCode.parityCheckMatrix
  val Length = LdpcCode.length
  val NumberOfChecks = LdpcCode.numChecks
  val NumberOfNonZeroEntries = LdpcCode.nnz
  val LDPCDensity = LdpcCode.density
  val DesignRate = LdpcCode.designRate
  val ExactRank = LdpcCode.exactRank
  val TannerGraph = LdpcCode.tannerGraph
  val LDPCGirth = LdpcCode.girth
  val DegreeDistribution = LdpcCode.degreeDistribution
  val Syndrome = LdpcCode.syndrome
  val IsCodeword = LdpcCode.isCodeword
  val ToLinearCode = LdpcCode.toLinCode
  val BSCLlrs = LdpcCode.bscLlrs
  val LDPCDecode = LdpcCode.decodeBP
  val LDPCDecodeMinSum = LdpcCode.decodeMinSum
end

(* Magma V2.30 typed Linear Codes over Finite Rings compatibility facade (`H168`).

   Implements: MAGMA_CODE_RNG where type code = RingCode.t *)
structure MagmaCodeRng :>
  MAGMA_CODE_RNG
    where type code = RingCode.t =
struct
  type code = RingCode.t
  type ring_kind = RingCode.ring_kind
  type elem = RingCode.elem
  type codeword = RingCode.codeword
  type weight_dist = RingCode.weight_dist
  type complete_weight_enum = RingCode.complete_weight_enum

  val LinearCodeZn = RingCode.fromZnMatrix
  val LinearCodeGR = RingCode.fromGRMatrix
  val FromParityCheckZn = RingCode.fromParityCheckZn
  val FromParityCheckGR = RingCode.fromParityCheckGR
  val AlphabetRing = RingCode.ring
  val RingOrder = RingCode.ringOrder
  val Length = RingCode.length
  val NumberOfGenerators = RingCode.numGenerators
  val Cardinality = RingCode.cardinality
  val GeneratorMatrix = RingCode.howellMatrix
  val ParityCheckMatrix = RingCode.parityCheckMatrix
  val Equal = RingCode.equal
  val IsSubcode = RingCode.isSubcode
  val Member = RingCode.member
  val Dual = RingCode.dual
  val IsSelfOrthogonal = RingCode.isSelfOrthogonal
  val IsSelfDual = RingCode.isSelfDual
  val Codewords = RingCode.codewords
  val HammingWeight = RingCode.hammingWeight
  val LeeWeight = RingCode.leeWeight
  val EuclideanWeight = RingCode.euclideanWeight
  val WeightDistribution = RingCode.hammingWeightDistribution
  val LeeWeightDistribution = RingCode.leeWeightDistribution
  val EuclideanWeightDistribution = RingCode.euclideanWeightDistribution
  val MinimumWeight = RingCode.minimumHammingWeight
  val MinimumLeeWeight = RingCode.minimumLeeWeight
  val MinimumEuclideanWeight = RingCode.minimumEuclideanWeight
  val CompleteWeightEnumerator = RingCode.completeWeightEnumerator
  val MacWilliamsTransform = RingCode.macWilliamsHamming
  val VerifyMacWilliamsComplete = RingCode.verifyMacWilliamsComplete
end

(* Magma V2.30 typed Linear Codes over Z_4 compatibility facade (`H169`).

   Implements: MAGMA_CODE_Z4 where type code = Z4Code.t *)
structure MagmaCodeZ4 :>
  MAGMA_CODE_Z4
    where type code = Z4Code.t =
struct
  type code = Z4Code.t
  type codeword = Z4Code.codeword
  type weight_dist = Z4Code.weight_dist
  type swe_term = Z4Code.swe_term
  type standard_form = Z4Code.standard_form
  type aut_group = Z4Code.aut_group

  val LinearCode = Z4Code.fromGeneratorMatrix
  val FromParityCheck = Z4Code.fromParityCheckMatrix
  val Length = Z4Code.length
  val Z4Type = Z4Code.z4Type
  val Cardinality = Z4Code.cardinality
  val GeneratorMatrix = Z4Code.generatorMatrix
  val ParityCheckMatrix = Z4Code.parityCheckMatrix
  val StandardForm = Z4Code.standardForm
  val Dual = Z4Code.dual
  val Equal = Z4Code.equal
  val IsSelfOrthogonal = Z4Code.isSelfOrthogonal
  val IsSelfDual = Z4Code.isSelfDual
  val Member = Z4Code.member
  val Codewords = Z4Code.codewords
  val GrayMap = Z4Code.grayMap
  val GrayInverse = Z4Code.grayInverse
  val GrayMapImage = Z4Code.grayImage
  val HasLinearGrayMapImage = Z4Code.hasLinearGrayImage
  val LeeWeight = Z4Code.leeWeight
  val LeeDistance = Z4Code.leeDistance
  val EuclideanWeight = Z4Code.euclideanWeight
  val LeeWeightDistribution = Z4Code.leeWeightDistribution
  val LeeWeightEnumerator = Z4Code.leeWeightEnumerator
  val EuclideanWeightDistribution = Z4Code.euclideanWeightDistribution
  val SymmetrizedWeightEnumerator = Z4Code.symmetrizedWeightEnumerator
  val MacWilliamsLee = Z4Code.macWilliamsLee
  val MinimumLeeWeight = Z4Code.minimumLeeWeight
  val MinimumEuclideanWeight = Z4Code.minimumEuclideanWeight
  val Octacode = Z4Code.octacode
  val KerdockCode = Z4Code.kerdockCode
  val PreparataCode = Z4Code.preparataCode
  val ReedMullerCodeZ4 = Z4Code.reedMullerZ4
  val HadamardCodeZ4 = Z4Code.hadamardZ4
  val PermutationGroup = Z4Code.permutationAutomorphismGroup
  val AutomorphismGroup = Z4Code.monomialAutomorphismGroup
end

(* Magma V2.30 typed Additive Codes compatibility facade (`H170`).

   Implements: MAGMA_CODE_ADD where type code = AddCode.t *)
structure MagmaCodeAdd :>
  MAGMA_CODE_ADD
    where type code = AddCode.t =
struct
  type code = AddCode.t
  type codeword = AddCode.codeword
  type inner_product = AddCode.inner_product
  type weight_dist = AddCode.weight_dist
  type min_weight_result = AddCode.min_weight_result
  type min_weight_partial = AddCode.min_weight_partial
  type aut_group = AddCode.aut_group

  val AdditiveCode = AddCode.fromGenerators
  val FromLinearCode = AddCode.fromLinearCode
  val ExtensionField = AddCode.extField
  val BaseField = AddCode.baseField
  val ExtensionDegree = AddCode.extDegree
  val Length = AddCode.length
  val KDimension = AddCode.kDimension
  val Cardinality = AddCode.cardinality
  val GeneratorMatrix = AddCode.generatorMatrix
  val BaseMatrix = AddCode.baseMatrix
  val Equal = AddCode.equal
  val IsSubcode = AddCode.isSubcode
  val Member = AddCode.member
  val Weight = AddCode.hammingWeight
  val InnerProduct = AddCode.innerProduct
  val Dual = AddCode.dual
  fun TraceDual (c : code) : code = AddCode.dual (AddCode.TraceEuclidean, c)
  fun HermitianDual (c : code) : code = AddCode.dual (AddCode.TraceHermitian, c)
  fun SymplecticDual (c : code) : code = AddCode.dual (AddCode.Symplectic, c)
  val IsSelfOrthogonal = AddCode.isSelfOrthogonal
  val IsSelfDual = AddCode.isSelfDual
  val WeightDistribution = AddCode.weightDistribution
  val WeightEnumerator = AddCode.weightEnumerator
  val MinimumWeight = AddCode.minimumWeight
  val PermutationGroup = AddCode.automorphismGroup
end

(* Magma V2.30 typed Quantum Codes compatibility facade (`H171`).

   Implements: MAGMA_QECC where type code = QuantumCode.t *)
structure MagmaQECC :>
  MAGMA_QECC
    where type code = QuantumCode.t =
struct
  type code = QuantumCode.t
  type pauli_vec = QuantumCode.pauli_vec
  type poly = QuantumCode.poly
  type weight_dist = QuantumCode.weight_dist
  type quantum_weight_dist = QuantumCode.quantum_weight_dist
  type min_dist_result = QuantumCode.min_dist_result
  type min_dist_partial = QuantumCode.min_dist_partial
  type bkqc_entry = QuantumCode.bkqc_entry

  val IsCommuting = QuantumCode.isCommuting
  val QuantumCode = QuantumCode.fromStabilizer
  val FromAdditiveCode = QuantumCode.fromAdditiveCode
  val ToAdditiveCode = QuantumCode.toAdditiveCode
  val CSSCode = QuantumCode.cssCode
  val CSSCodeFromDualOrthogonal = QuantumCode.cssCodeFromDualOrthogonal
  val FiveQubitCode = QuantumCode.fiveQubitCode
  val SteaneCode = QuantumCode.steaneCode
  val ShorCode = QuantumCode.shorCode
  val GolayQuantumCode = QuantumCode.golayQuantumCode
  val ToricCode = QuantumCode.toricCode
  val SurfaceCode = QuantumCode.surfaceCode
  val QuantumQuasiCyclicCode = QuantumCode.quasiCyclicQuantum
  val BaseField = QuantumCode.field
  val Length = QuantumCode.length
  val Dimension = QuantumCode.dimension
  val StabilizerRank = QuantumCode.stabilizerRank
  val StabilizerMatrix = QuantumCode.stabilizerMatrix
  val NormalizerCode = QuantumCode.normalizerMatrix
  val IsCSS = QuantumCode.isCss
  val SymplecticWeight = QuantumCode.symplecticWeight
  val SymplecticInnerProduct = QuantumCode.symplecticInner
  val InStabilizer = QuantumCode.inStabilizer
  val InNormalizer = QuantumCode.inNormalizer
  val QuantumMacWilliams = QuantumCode.quantumMacWilliams
  val WeightDistribution = QuantumCode.weightDistributions
  val QuantumWeightEnumerator = QuantumCode.weightEnumerators
  val MinimumWeight = QuantumCode.minimumDistance
  val QuantumSingletonBound = QuantumCode.quantumSingletonBound
  val QuantumHammingBound = QuantumCode.quantumHammingBound
  val BKQC = QuantumCode.bkqcBounds
end

(* Magma V2.30 typed Pseudo-Random Bit Sequences compatibility facade (`H172`).

   Implements: MAGMA_PSEUDO_RANDOM where type lfsr = Lfsr.t *)
structure MagmaPseudoRandom :>
  MAGMA_PSEUDO_RANDOM
    where type lfsr = Lfsr.t =
struct
  type lfsr = Lfsr.t
  type bm_result = Lfsr.bm_result

  val Init = Lfsr.init
  val InitBits = Lfsr.initBits
  val BaseField = Lfsr.field
  val ConnectionPolynomial = Lfsr.connectionPoly
  val State = Lfsr.state
  val Degree = Lfsr.degree
  val LFSRStep = Lfsr.step
  val LFSRStepN = Lfsr.stepN
  val LFSRSequence = Lfsr.sequence
  val LFSRSequenceBits = Lfsr.sequenceBits
  val Period = Lfsr.period
  val BerlekampMassey = Lfsr.berlekampMassey
  val BerlekampMasseyBits = Lfsr.berlekampMasseyBits
  val ShrinkingGenerator = Lfsr.shrinkingGenerator
  val AlternatingStepGenerator = Lfsr.alternatingStepGenerator
  val Decimation = Lfsr.decimation
  val PeriodicDecimation = Lfsr.periodicDecimation
  val AutoCorrelation = Lfsr.autoCorrelation
  val CrossCorrelation = Lfsr.crossCorrelation
  val SHA1 = Lfsr.sha1Digest
  val SHA1Hex = Lfsr.sha1Hex
end

(* Magma V2.30 typed Linear Programming compatibility facade (`H173`).

   Implements: MAGMA_LP where type lp = LpBridge.lp *)
structure MagmaLP :>
  MAGMA_LP
    where type lp = LpBridge.lp =
struct
  type lp = LpBridge.lp
  type rel = LpBridge.rel
  type var_kind = LpBridge.var_kind
  type sense = LpBridge.sense
  type status = LpBridge.status
  type constraint_row = LpBridge.constraint_row
  type solution = LpBridge.solution
  type float_solution = LpBridge.float_solution
  type budget = PolytopeBudget.t

  val DefaultBudget = PolytopeBudget.default
  val Strict16MiBBudget = PolytopeBudget.strict16MiB

  val LPProcess = LpBridge.create
  val LPProcessUnbounded = LpBridge.createUnbounded
  val FromMatrix = LpBridge.fromMatrix
  val NumberOfVariables = LpBridge.numVars
  val NumberOfConstraints = LpBridge.numConstraints
  val ObjectiveFunction = LpBridge.objective
  val Constraints = LpBridge.constraints
  val LowerBounds = LpBridge.lowerBounds
  val UpperBounds = LpBridge.upperBounds
  val VariableKinds = LpBridge.varKinds
  val AddVariable = LpBridge.addVariable
  val AddConstraint = LpBridge.addConstraint
  val AddConstraints = LpBridge.addConstraints
  val SetObjectiveFunction = LpBridge.setObjective
  val SetObjectiveConstant = LpBridge.setObjectiveConst
  val SetLowerBound = LpBridge.setLowerBound
  val SetUpperBound = LpBridge.setUpperBound
  val UnsetBounds = LpBridge.setAllUnbounded
  val SetVariableKind = LpBridge.setVarKind
  val SetIntegerSolutionVariables = LpBridge.setIntegerVars
  val SetBinarySolutionVariables = LpBridge.setBinaryVars
  val SolveWithBudget = LpBridge.solveWithBudget
  val MaximalSolution = LpBridge.maximalSolution
  val MaximalSolutionWithBudget = LpBridge.maximalSolutionWithBudget
  val MinimalSolution = LpBridge.minimalSolution
  val MinimalSolutionWithBudget = LpBridge.minimalSolutionWithBudget
  val MaximalFloatSolution = LpBridge.maximalFloatSolution
  val MaximalFloatSolutionWithBudget = LpBridge.maximalFloatSolutionWithBudget
  val MinimalFloatSolution = LpBridge.minimalFloatSolution
  val MinimalFloatSolutionWithBudget = LpBridge.minimalFloatSolutionWithBudget
  val MaximalIntegerSolution = LpBridge.maximalIntegerSolution
  val MaximalIntegerSolutionWithBudget = LpBridge.maximalIntegerSolutionWithBudget
  val MinimalIntegerSolution = LpBridge.minimalIntegerSolution
  val MinimalIntegerSolutionWithBudget = LpBridge.minimalIntegerSolutionWithBudget
  val MaximalZeroOneSolution = LpBridge.maximalZeroOneSolution
  val MaximalZeroOneSolutionWithBudget = LpBridge.maximalZeroOneSolutionWithBudget
  val MinimalZeroOneSolution = LpBridge.minimalZeroOneSolution
  val MinimalZeroOneSolutionWithBudget = LpBridge.minimalZeroOneSolutionWithBudget
end
