(* Typed Magma V2.30 Clifford algebra compatibility facade (`H97`: `AlgClff`),
   dispatching directly to `CliffordAlg`.

   Implements: MAGMA_ALG_CLFF where type 'k alg = 'k CliffordAlg.t and type 'k elt = 'k CliffordAlg.elt and type 'k spinor_rep = 'k CliffordAlg.spinor_rep *)
structure MagmaAlgClff :>
  MAGMA_ALG_CLFF
    where type 'k alg = 'k CliffordAlg.t
    and type 'k elt = 'k CliffordAlg.elt
    and type 'k spinor_rep = 'k CliffordAlg.spinor_rep =
struct
  type budget = NcalgBudget.t
  type 'k alg = 'k CliffordAlg.t
  type 'k elt = 'k CliffordAlg.elt
  type 'k spinor_rep = 'k CliffordAlg.spinor_rep

  val CliffordAlgebra = CliffordAlg.fromQuadMatrix
  val CliffordAlgebraSpace = CliffordAlg.fromPolarSpace
  val Dimension = CliffordAlg.dim
  val VectorDimension = CliffordAlg.vectorDim
  val FromVector = CliffordAlg.fromVector
  val Mul = CliffordAlg.mul
  val MainInvolution = CliffordAlg.mainInvolution
  val MainAntiautomorphism = CliffordAlg.reversion
  val CliffordConjugation = CliffordAlg.cliffordConjugation
  val HomogeneousComponent = CliffordAlg.gradePart

  fun EvenSubalgebra (cl : 'k alg) : int * 'k elt vector * 'k MatCtx.mat vector =
    let
      val {dim, basis, mulTables} = CliffordAlg.evenSubalgebra cl
    in
      (dim, basis, mulTables)
    end

  fun Centre (cl : 'k alg) : 'k elt vector =
    #basis (CliffordAlg.center cl)

  val SpinorNorm = CliffordAlg.spinorNorm
  val SpinorRepresentation = CliffordAlg.spinorRep
end
