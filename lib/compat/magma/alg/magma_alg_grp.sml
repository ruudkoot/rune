(* Typed Magma V2.30 group algebra compatibility facade (`H93`: `AlgGrp`),
   dispatching directly to `GroupAlg`.

   Implements: MAGMA_ALG_GRP where type ('r, 'g) alg = ('r, 'g) GroupAlg.t and type ('r, 'g) elt = ('r, 'g) GroupAlg.elt *)
structure MagmaAlgGrp :>
  MAGMA_ALG_GRP
    where type ('r, 'g) alg = ('r, 'g) GroupAlg.t
    and type ('r, 'g) elt = ('r, 'g) GroupAlg.elt =
struct
  type budget = NcalgBudget.t
  type ('r, 'g) alg = ('r, 'g) GroupAlg.t
  type ('r, 'g) elt = ('r, 'g) GroupAlg.elt

  val GroupAlgebraVector = GroupAlg.vectorGroupAlgebra
  val GroupAlgebraTerms = GroupAlg.sparseGroupAlgebra
  val GroupAlgebraPerm = GroupAlg.permGroupAlgebra
  val FromTerms = GroupAlg.fromTerms
  val Terms = GroupAlg.toTerms
  val Support = GroupAlg.support
  val Mul = GroupAlg.mul
  val Augmentation = GroupAlg.augmentation
  val AugmentationIdeal = GroupAlg.augmentationIdealBasis
  val Involution = GroupAlg.involution
  val Trace = GroupAlg.trace
  val CentreBasis = GroupAlg.classSums
  val IsSemisimple = GroupAlg.isSemisimple

  fun CentralIdempotents
        (bdg : budget)
        (fCtx : 'k RingCtx.field_ctx)
        (factorPoly : 'k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
        (a : ('k, 'g) alg) : ('k, 'g) elt list =
    List.map #idempotent (GroupAlg.centralPrimitiveIdempotents bdg fCtx factorPoly a)
end
