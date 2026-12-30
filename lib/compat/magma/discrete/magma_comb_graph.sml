(* Magma V2.30 typed compatibility facades for Enumerative Combinatorics
   (`H157`), Young Tableaux (`H158`), Symmetric Functions (`H159`), Incidence
   Structures and Designs (`H160`), Hadamard Matrices (`H161`), Graphs
   (`H162`), Multigraphs (`H163`), and Networks (`H164`).

   Implements: MAGMA_ENUM_COMB *)
structure MagmaEnumComb :> MAGMA_ENUM_COMB =
struct
  type part_opts = Comb.part_opts

  val UnconstrainedPartitions = Comb.unconstrainedPart
  val Factorial = Comb.factorial
  val Binomial = Comb.binomial
  val BinomialRow = Comb.binomialRow
  val Multinomial = Comb.multinomial
  val Fibonacci = Comb.fibonacci
  val StirlingFirst = Comb.stirling1
  val StirlingFirstUnsigned = Comb.stirling1Unsigned
  val StirlingSecond = Comb.stirling2
  val Bell = Comb.bell
  val Catalan = Comb.catalan
  val EulerianNumber = Comb.eulerian
  val HarmonicNumber = Comb.harmonic
  val BernoulliNumber = Comb.bernFrac
  val BernoulliReal = Comb.bernReal
  val BernoulliVector = Comb.bernVec
  val EulerNumber = Comb.eulerFrac
  val EulerReal = Comb.eulerReal
  val EulerVector = Comb.eulerVec
  val NumberOfPartitions = Comb.numbPart
  val PartitionCount = Comb.partitionCount
  val Partitions = Comb.partitions
  val RestrictedPartitions = Comb.restrictedPartitions
  val ConjugatePartition = Comb.conjugatePartition
  val Dominates = Comb.dominates
  val Subsets = Comb.kSubsets
  val Permutations = Comb.permutations
  val NumberOfDerangements = Comb.derangementCount
  val Derangements = Comb.derangements
  val Compositions = Comb.compositions
end

(* Magma V2.30 typed Young Tableaux compatibility facade (`H158`).

   Implements: MAGMA_TABLEAU where type tableau = Tableau.t *)
structure MagmaTableau :>
  MAGMA_TABLEAU
    where type tableau = Tableau.t =
struct
  type tableau = Tableau.t
  type partition = Tableau.partition
  type word = Tableau.word

  val EmptyTableau = Tableau.empty
  val Tableau = Tableau.fromRows
  val SkewTableau = Tableau.fromSkew
  val Rows = Tableau.rows
  val Shape = Tableau.shape
  val InnerShape = Tableau.innerShape
  val IsSkew = Tableau.isSkew
  val IsStraight = Tableau.isStraight
  val TableauSize = Tableau.size
  val Entry = Tableau.entry
  val IsSemistandard = Tableau.isSemistandard
  val IsStandard = Tableau.isStandard
  val Content = Tableau.content
  val Weight = Tableau.weight
  val RowWord = Tableau.readingWord
  val ColumnWord = Tableau.columnWord
  val Conjugate = Tableau.conjugate
  val ToString = Tableau.toString
  val HookLength = Tableau.hookLength
  val HookLengths = Tableau.hookLengths
  val NumberOfStandardTableaux = Tableau.dimension
  val NumberOfTableauxOnAlphabet = Tableau.semistandardCount
  val StandardTableaux = Tableau.standardTableaux
  val TableauxOfShape = Tableau.semistandardTableaux
  val RowInsert = Tableau.rowInsert
  val RowExtract = Tableau.rowExtract
  val RSKCorrespondence = Tableau.rsk
  val InverseRSKCorrespondence = Tableau.rskInverse
  val RSKBiword = Tableau.rskBiword
  val InverseRSKBiword = Tableau.rskBiwordInverse
  val JeuDeTaquin = Tableau.jeuDeTaquin
  val Rectify = Tableau.rectify
  val Promotion = Tableau.promotion
  val Evacuation = Tableau.evacuation
  val DualEvacuation = Tableau.dualEvacuation
  val IsKnuthEquivalent = Tableau.knuthEquivalent
  val PlacticProduct = Tableau.placticProduct
end

(* Magma V2.30 typed Symmetric Functions compatibility facade (`H159`).

   Implements: MAGMA_ALG_SYM where type 'a symfn = 'a SymFn.t *)
structure MagmaAlgSym :>
  MAGMA_ALG_SYM
    where type 'a symfn = 'a SymFn.t =
struct
  type 'a symfn = 'a SymFn.t
  type partition = SymFn.partition
  type basis = SymFn.basis

  val Zero = SymFn.zero
  val One = SymFn.one
  val Const = SymFn.const
  val BasisElement = SymFn.basisElem
  fun SchurElement ctx lambda = SymFn.basisElem ctx (SymFn.Schur, lambda)
  fun ElementaryElement ctx lambda = SymFn.basisElem ctx (SymFn.Elem, lambda)
  fun HomogeneousElement ctx lambda = SymFn.basisElem ctx (SymFn.Homog, lambda)
  fun PowerSumElement ctx lambda = SymFn.basisElem ctx (SymFn.Power, lambda)
  fun MonomialElement ctx lambda = SymFn.basisElem ctx (SymFn.Mono, lambda)
  val FromTerms = SymFn.fromTerms
  val ToTerms = SymFn.toTerms
  val BasisOf = SymFn.basisOf
  val IsZero = SymFn.isZero
  val Degree = SymFn.degree
  val IsHomogeneous = SymFn.isHomogeneous
  val Coefficient = SymFn.coeff
  val Equal = SymFn.equal
  val ToString = SymFn.toString
  val Add = SymFn.add
  val Sub = SymFn.sub
  val Neg = SymFn.neg
  val Scale = SymFn.scale
  val Mul = SymFn.mul
  val Pow = SymFn.pow
  val Omega = SymFn.omega
  val ToBasis = SymFn.toBasis
  val Schur = SymFn.toSchur
  val Elementary = SymFn.toElem
  val Homogeneous = SymFn.toHomog
  val PowerSum = SymFn.toPower
  val Monomial = SymFn.toMono
  val KostkaNumber = SymFn.kostka
  val SymmetricCharacterValue = SymFn.characterValue
  val CentralizerOrder = SymFn.zCentralizer
  val LittlewoodRichardsonTensor = SymFn.lrCoeff
  val SkewSchur = SymFn.skewSchur
  val InnerProduct = SymFn.innerProduct
  val Plethysm = SymFn.plethysm
  val FrobeniusImage = SymFn.frobeniusChar
  val Polynomial = SymFn.evalPolynomial
end

(* Magma V2.30 typed Incidence Structures and Designs compatibility facade (`H160`).

   Implements: MAGMA_DESIGN where type design = Design.t *)
structure MagmaDesign :>
  MAGMA_DESIGN
    where type design = Design.t =
struct
  type design = Design.t
  type design_params = Design.design_params
  type aut_group = Design.aut_group

  val IncidenceStructure = Design.fromBlocks
  val FromIncidenceMatrix = Design.fromIncidenceMatrix
  val DifferenceSet = Design.differenceSet
  val SteinerTripleSystem = Design.steinerTriple
  val WittDesign = Design.wittDesign
  val ProjectivePlane = Design.projectivePlane
  val AffinePlane = Design.affinePlane
  val NumberOfPoints = Design.numPoints
  val NumberOfBlocks = Design.numBlocks
  val Blocks = Design.blocks
  val BlockSizes = Design.blockSizes
  val PointDegrees = Design.pointDegrees
  val IncidenceMatrix = Design.incidenceMatrix
  val IsSimple = Design.isSimple
  val IsUniform = Design.isUniform
  val IsDesign = Design.isDesign
  val IsBalanced = Design.isBalanced
  val IsSymmetric = Design.isSymmetric
  val IsSteiner = Design.isSteiner
  val Parameters = Design.designParameters
  val Dual = Design.dual
  val Complement = Design.complement
  val Contraction = Design.derived
  val Residual = Design.residual
  val Restriction = Design.restriction
  val BlockGraph = Design.blockGraph
  val IncidenceGraph = Design.incidenceGraph
  val PointGraph = Design.pointGraph
  val ParallelClasses = Design.parallelClasses
  val Resolution = Design.resolution
  val IsResolvable = Design.isResolvable
  val AutomorphismGroup = Design.automorphismGroup

  fun IsIsomorphic (d1 : design, d2 : design) : bool * Perm.t option =
    case Design.isIsomorphic (d1, d2) of
      SOME p => (true, SOME p)
    | NONE => (false, NONE)

  val CanonicalForm = Design.canonicalForm
end

(* Magma V2.30 typed Hadamard Matrices compatibility facade (`H161`).

   Implements: MAGMA_HADAMARD where type hadamard = Hadamard.t *)
structure MagmaHadamard :>
  MAGMA_HADAMARD
    where type hadamard = Hadamard.t =
struct
  type hadamard = Hadamard.t
  type aut_group = Hadamard.aut_group
  type profile4 = Hadamard.profile4
  type equiv_transform = Hadamard.equiv_transform

  val IsHadamard = Hadamard.isHadamard
  val HadamardMatrix = Hadamard.fromIntMat
  val ToIntMatrix = Hadamard.toIntMat
  val Order = Hadamard.order
  val Sylvester = Hadamard.sylvester
  val PaleyI = Hadamard.paley1
  val PaleyII = Hadamard.paley2
  val Williamson = Hadamard.williamson
  val KroneckerProduct = Hadamard.kronecker
  val Transpose = Hadamard.transpose
  val HadamardNormalize = Hadamard.normalize
  val IsNormalized = Hadamard.isNormalized
  val HadamardInvariant = Hadamard.profile4
  val HadamardCanonicalForm = Hadamard.canonicalForm
  val IsHadamardEquivalent = Hadamard.isEquivalent
  val EquivalenceTransform = Hadamard.equivalenceTransform
  val HadamardAutomorphismGroup = Hadamard.automorphismGroup
  val HadamardRowDesign = Hadamard.toDesignIncidence
end

(* Magma V2.30 typed Graphs compatibility facade (`H162`).

   Implements: MAGMA_GRAPH where type graph = AlgGraph.t *)
structure MagmaGraph :>
  MAGMA_GRAPH
    where type graph = AlgGraph.t =
struct
  type graph = AlgGraph.t
  type direction = AlgGraph.direction
  type vertex = AlgGraph.vertex
  type aut_group = AlgGraph.aut_group
  type srg_params = AlgGraph.srg_params

  fun Graph (n : int, edges : (vertex * vertex) list) : graph =
    AlgGraph.fromEdges GraphCsr.Undirected (n, edges)

  fun Digraph (n : int, edges : (vertex * vertex) list) : graph =
    AlgGraph.fromEdges GraphCsr.Directed (n, edges)

  val GraphWithDirection = AlgGraph.fromEdges
  val FromCsr = AlgGraph.fromCsr
  val ToCsr = AlgGraph.toCsr
  val FromAdjacencyMatrix = AlgGraph.fromAdjacencyMatrix
  val AdjacencyMatrix = AlgGraph.adjacencyMatrix
  val LaplacianMatrix = AlgGraph.laplacianMatrix
  val IncidenceMatrix = AlgGraph.incidenceMatrix
  val CompleteGraph = AlgGraph.complete
  val PolygonGraph = AlgGraph.cycle
  val PathGraph = AlgGraph.path
  val CompleteBipartiteGraph = AlgGraph.completeBipartite
  val PetersenGraph = AlgGraph.petersen
  val CayleyGraph = AlgGraph.cayleyGraph
  val SchreierGraph = AlgGraph.schreierGraph
  val Order = AlgGraph.order
  val NumberOfVertices = AlgGraph.order
  val NumberOfEdges = AlgGraph.size
  val Direction = AlgGraph.direction
  val Neighbours = AlgGraph.neighbors
  val Degree = AlgGraph.degree
  val DegreeSequence = AlgGraph.degreeSequence
  val IsRegular = AlgGraph.isRegular
  val IsStronglyRegular = AlgGraph.isStronglyRegular
  val IsDistanceRegular = AlgGraph.isDistanceRegular
  val IsBipartite = AlgGraph.isBipartite
  val IsConnected = AlgGraph.isConnected
  val Girth = AlgGraph.girth
  val Diameter = AlgGraph.diameter
  val CharacteristicPolynomial = AlgGraph.spectrum
  val Complement = AlgGraph.complement
  val LineGraph = AlgGraph.lineGraph
  val CartesianProduct = AlgGraph.cartesianProduct
  val AutomorphismGroup = AlgGraph.automorphismGroup

  fun IsIsomorphic (g1 : graph, g2 : graph) : bool * Perm.t option =
    case AlgGraph.isIsomorphic (g1, g2) of
      SOME p => (true, SOME p)
    | NONE => (false, NONE)

  val CanonicalGraph = AlgGraph.canonicalForm
  val ChromaticNumber = AlgGraph.chromaticNumber
  val ChromaticPolynomial = AlgGraph.chromaticPolynomial
  val TuttePolynomial = AlgGraph.tuttePolynomial
  val CliqueNumber = AlgGraph.cliqueNumber
  val MaximumClique = AlgGraph.maxClique
  val IndependenceNumber = AlgGraph.independenceNumber
end

(* Magma V2.30 typed Multigraphs compatibility facade (`H163`).

   Implements: MAGMA_MULTI_GRAPH where type multi = AlgGraph.multi *)
structure MagmaMultiGraph :>
  MAGMA_MULTI_GRAPH
    where type multi = AlgGraph.multi =
struct
  type multi = AlgGraph.multi
  type direction = AlgGraph.direction
  type vertex = AlgGraph.vertex

  fun MultiGraph (n : int, edges : (vertex * vertex) list) : multi =
    AlgGraph.multiFromEdges GraphCsr.Undirected (n, edges)

  fun MultiDigraph (n : int, edges : (vertex * vertex) list) : multi =
    AlgGraph.multiFromEdges GraphCsr.Directed (n, edges)

  val FromEdges = AlgGraph.multiFromEdges
  val ToGraph = AlgGraph.multiToGraph
  val FromGraph = AlgGraph.multiFromGraph
  val Order = AlgGraph.multiOrder
  val NumberOfVertices = AlgGraph.multiOrder
  val NumberOfEdges = AlgGraph.multiSize
  val EdgeMultiplicity = AlgGraph.multiEdgeMultiplicity
  val UnderlyingGraph = AlgGraph.multiUnderlyingSimple
  val IsPlanar = AlgGraph.multiIsPlanar
  val IsTriconnected = AlgGraph.multiIsTriconnected
end

(* Magma V2.30 typed Networks compatibility facade (`H164`).

   Implements: MAGMA_NETWORK where type network = AlgNetwork.t *)
structure MagmaNetwork :>
  MAGMA_NETWORK
    where type network = AlgNetwork.t =
struct
  type network = AlgNetwork.t
  type vertex = AlgNetwork.vertex
  type edge_id = AlgNetwork.edge_id
  type edge_spec = AlgNetwork.edge_spec
  type flow_result = AlgNetwork.flow_result
  type cut_result = AlgNetwork.cut_result

  val Network = AlgNetwork.fromEdges
  val NumberOfVertices = AlgNetwork.order
  val NumberOfEdges = AlgNetwork.edgeCount
  val EdgeInfo = AlgNetwork.edgeInfo
  val Capacity = AlgNetwork.capacity
  val ToCsr = AlgNetwork.toCsr
  val MaximumFlow = AlgNetwork.maxFlow
  val MinimumCut = AlgNetwork.minCut
  val EdgeDisjointPaths = AlgNetwork.edgeDisjointPaths
  val VertexDisjointPaths = AlgNetwork.vertexDisjointPaths
  val EdgeConnectivity = AlgNetwork.edgeConnectivity
  val VertexConnectivity = AlgNetwork.vertexConnectivity
  val IsFeasibleFlow = AlgNetwork.isFeasibleFlow
end
