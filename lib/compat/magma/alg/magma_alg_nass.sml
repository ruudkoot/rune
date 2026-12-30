(* Typed Magma V2.30 non-associative algebra compatibility facade (`H98`),
   dispatching directly to `NonAssocAlg`.

   Implements: MAGMA_ALG_NASS where type 'k comp_alg = 'k NonAssocAlg.composition_alg and type 'k jordan_alg = 'k NonAssocAlg.jordan_alg *)
structure MagmaAlgNAss :>
  MAGMA_ALG_NASS
    where type 'k comp_alg = 'k NonAssocAlg.composition_alg
    and type 'k jordan_alg = 'k NonAssocAlg.jordan_alg =
struct
  type budget = NcalgBudget.t
  type 'k comp_alg = 'k NonAssocAlg.composition_alg
  type 'k jordan_alg = 'k NonAssocAlg.jordan_alg
  type 'k generic_min_poly = 'k NonAssocAlg.generic_min_poly
  type 'k jordan_peirce = 'k NonAssocAlg.jordan_peirce
  type 'k triality_triple = 'k NonAssocAlg.triality_triple

  val CompositionAlgebra = NonAssocAlg.cayleyDickson
  val OctonionAlgebra = NonAssocAlg.octonionAlgebra
  val SplitOctonionAlgebra = NonAssocAlg.splitOctonionAlgebra
  val OctonionMul = NonAssocAlg.compMul
  val OctonionNorm = NonAssocAlg.compNorm
  val OctonionConjugate = NonAssocAlg.compConj
  val TrialityFromUnit = NonAssocAlg.trialityFromUnit
  val JordanAlgebra = NonAssocAlg.specialJordan
  val SpinFactor = NonAssocAlg.spinFactor
  val AlbertAlgebra = NonAssocAlg.albertAlgebra
  val SplitAlbertAlgebra = NonAssocAlg.splitAlbertAlgebra
  val JordanMul = NonAssocAlg.jordanMul
  val GenericMinimalPolynomial = NonAssocAlg.jordanGenericMinPoly
  val GenericTrace = NonAssocAlg.jordanTrace
  val GenericNorm = NonAssocAlg.jordanCubicNorm
  val PeirceDecomposition = NonAssocAlg.jordanPeirceDecomposition
  val DerivationAlgebra = NonAssocAlg.jordanDerivations
end
