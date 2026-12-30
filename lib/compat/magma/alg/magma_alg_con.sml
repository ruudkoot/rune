(* Typed Magma V2.30 structure-constant algebra compatibility facade
   (`H89`: `AlgCon`), dispatching directly to `StructConstAlg`.

   Implements: MAGMA_ALG_CON where type 'k alg = 'k StructConstAlg.t *)
structure MagmaAlgCon :>
  MAGMA_ALG_CON
    where type 'k alg = 'k StructConstAlg.t =
struct
  type budget = NcalgBudget.t
  type 'k alg = 'k StructConstAlg.t
  type 'k peirce = 'k StructConstAlg.peirce_decomp

  val AlgebraDense = StructConstAlg.fromDense
  val AlgebraSparse = StructConstAlg.fromSparse
  val Dimension = StructConstAlg.dim
  val IsAssociative = StructConstAlg.isAssociative
  val IsCommutative = StructConstAlg.isCommutative
  val IsLie = StructConstAlg.isLie
  val IsJordan = StructConstAlg.isJordan
  val IsAlternative = StructConstAlg.isAlternative
  val IsNilpotent = StructConstAlg.isNilpotent
  val IsSolvable = StructConstAlg.isSolvable
  val Mul = StructConstAlg.mul
  val MinimalPolynomial = StructConstAlg.minPoly
  val CharacteristicPolynomial = StructConstAlg.charPoly
  val ChangeBasis = StructConstAlg.changeBasis
  val PeirceDecomposition = StructConstAlg.peirceDecomposition

  fun DirectSumDecomposition
        (factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
        (a : 'k alg) : 'k alg list * 'k MatCtx.mat list =
    let
      val {summands, basisMatrices} = StructConstAlg.directSumDecomposition factorPoly a
    in
      (summands, basisMatrices)
    end

  val Hom = StructConstAlg.homFromImages
end
