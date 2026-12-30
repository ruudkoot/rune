(* Typed Magma V2.30 matrix algebra compatibility facade (`H92`: `AlgMat`),
   dispatching directly to `MatAlg`.

   Implements: MAGMA_ALG_MAT where type 'k alg = 'k MatAlg.t *)
structure MagmaAlgMat :>
  MAGMA_ALG_MAT
    where type 'k alg = 'k MatAlg.t =
struct
  type budget = NcalgBudget.t
  type 'k alg = 'k MatAlg.t
  type 'k wedderburn_block = 'k MatAlg.wedderburn_block
  type 'k wedderburn_decomp = 'k MatAlg.wedderburn_decomp

  val MatrixAlgebra = MatAlg.fullMatrixAlgebra
  val MatrixSubalgebra = MatAlg.fromGenerators
  val Degree = MatAlg.degree
  val Dimension = MatAlg.dim
  val Basis = MatAlg.basis

  fun IsMember (m : 'k MatCtx.mat, a : 'k alg) : bool =
    MatAlg.member (a, m)

  val MinimalPolynomial = MatAlg.minPoly
  val CharacteristicPolynomial = MatAlg.charPoly
  val Centralizer = MatAlg.centralizer
  val Centre = MatAlg.center
  val JacobsonRadical = MatAlg.jacobsonRadical
  val CentralIdempotents = MatAlg.centralPrimitiveIdempotents
  val PrimitiveIdempotentsFinite = MatAlg.primitiveIdempotentsFinite
  val WedderburnDecompositionFinite = MatAlg.wedderburnDecompositionFinite
end
