(* Typed Magma V2.30 associative algebra and `Z`-order compatibility facade
   (`H90`: `AlgAss`), dispatching directly to `AssocAlgExt`.

   Implements: MAGMA_ALG_ASS where type 'k alg = 'k AssocAlgExt.t and type z_order = AssocAlgExt.z_order and type z_ideal = AssocAlgExt.z_ideal and type 'k wedderburn = 'k AssocAlgExt.wedderburn_malcev *)
structure MagmaAlgAss :>
  MAGMA_ALG_ASS
    where type 'k alg = 'k AssocAlgExt.t
    and type z_order = AssocAlgExt.z_order
    and type z_ideal = AssocAlgExt.z_ideal
    and type 'k wedderburn = 'k AssocAlgExt.wedderburn_malcev =
struct
  type budget = NcalgBudget.t
  type 'k alg = 'k AssocAlgExt.t
  type z_order = AssocAlgExt.z_order
  type z_ideal = AssocAlgExt.z_ideal
  type 'k wedderburn = 'k AssocAlgExt.wedderburn_malcev

  val AssociativeAlgebra = AssocAlgExt.fromBasisProducts
  val Dimension = AssocAlgExt.dim
  val JacobsonRadical = AssocAlgExt.jacobsonRadical
  val IsSemisimple = AssocAlgExt.isSemisimple
  val IsSimple = AssocAlgExt.isSimple

  fun Centre (a : 'k alg) : 'k alg * ('k vector, 'k vector) MathMap.hom =
    let
      val {centerAlg, inclusion, ...} = AssocAlgExt.center a
    in
      (centerAlg, inclusion)
    end

  val CentralIdempotents = AssocAlgExt.centralPrimitiveIdempotents
  val CentralIdempotentsFinite = AssocAlgExt.centralPrimitiveIdempotentsFinite
  val WedderburnDecomposition = AssocAlgExt.wedderburnMalcev
  val WedderburnDecompositionFinite = AssocAlgExt.wedderburnMalcevFinite
  val WedderburnDecompositionRat = AssocAlgExt.wedderburnMalcevRat
  val MinimalPolynomial = AssocAlgExt.minPoly
  val CharacteristicPolynomial = AssocAlgExt.charPoly
  val Trace = AssocAlgExt.trace
  val Norm = AssocAlgExt.norm

  val Order = AssocAlgExt.orderFromBasis
  val Discriminant = AssocAlgExt.orderDiscriminant
  val pMaximalOrder = AssocAlgExt.pMaximalOrder
  val MaximalOrder = AssocAlgExt.maximalOrder
  val IsMaximal = AssocAlgExt.isMaximalOrder

  fun LeftIdeal (ord : z_order, gens : Rational.t vector list) : z_ideal =
    AssocAlgExt.orderIdeal (ord, AssocAlgExt.LeftIdeal, gens)

  fun RightIdeal (ord : z_order, gens : Rational.t vector list) : z_ideal =
    AssocAlgExt.orderIdeal (ord, AssocAlgExt.RightIdeal, gens)

  fun TwoSidedIdeal (ord : z_order, gens : Rational.t vector list) : z_ideal =
    AssocAlgExt.orderIdeal (ord, AssocAlgExt.TwoSidedIdeal, gens)

  val LeftOrder = AssocAlgExt.leftOrder
  val RightOrder = AssocAlgExt.rightOrder
end
