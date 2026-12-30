(* Typed Magma V2.30 Lie representation compatibility facade (`H114`:
   `MagmaLieReps`), dispatching directly to `LieReps`.

   Implements: MAGMA_LIE_REPS where type root_dtm = RootDatum.t and type 'k lie_alg = 'k LieAlg.t and type rep_decomp = LieReps.rep_decomp and type 'k hw_module = 'k LieReps.hw_module and type subalgebra_embedding = LieReps.subalgebra_embedding and type crystal_graph = LieReps.crystal_graph *)
structure MagmaLieReps :>
  MAGMA_LIE_REPS
    where type root_dtm = RootDatum.t
    and type 'k lie_alg = 'k LieAlg.t
    and type rep_decomp = LieReps.rep_decomp
    and type 'k hw_module = 'k LieReps.hw_module
    and type subalgebra_embedding = LieReps.subalgebra_embedding
    and type crystal_graph = LieReps.crystal_graph =
struct
  type budget = LieBudget.t
  type root_dtm = RootDatum.t
  type 'k lie_alg = 'k LieAlg.t
  type weight = LieReps.weight
  type weight_mult = LieReps.weight_mult
  type rep_decomp = LieReps.rep_decomp
  type 'k hw_module = 'k LieReps.hw_module
  type subalgebra_embedding = LieReps.subalgebra_embedding
  type crystal_graph = LieReps.crystal_graph

  val DefaultBudget = LieBudget.default

  val RepresentationDimension = LieReps.weylDimension
  val DominantWeights = LieReps.dominantWeights
  val WeightMultiplicity = LieReps.weightMultiplicity
  val Weights = LieReps.allWeights
  val LieRepresentationDecomposition = LieReps.highestWeightDecomp
  val DecompositionDimension = LieReps.decompDim
  val DirectSum = LieReps.decompAdd
  val Dual = LieReps.dualDecomp
  val TensorProduct = LieReps.tensorProduct
  val AdamsOperator = LieReps.adamsOperation
  val SymmetricPower = LieReps.symmetricPower
  val ExteriorPower = LieReps.exteriorPower
  val Plethysm = LieReps.plethysm
  val RegularSubalgebras = LieReps.regularSubalgebraEmbeddings
  val MaximalSubalgebras = LieReps.maximalSubalgebraEmbeddings
  val Branch = LieReps.branch
  val HighestWeightModule = LieReps.highestWeightModule
  val StandardRepresentation = LieReps.standardModule
  val AdjointRepresentation = LieReps.adjointModule
  val CrystalGraph = LieReps.crystalGraph
  val CrystalE = LieReps.crystalE
  val CrystalF = LieReps.crystalF
  val CrystalTensorProduct = LieReps.crystalTensorProduct
end
