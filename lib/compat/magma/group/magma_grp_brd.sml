(* Magma V2.30 typed braid group compatibility facade (`H82`), dispatching
   directly to `BraidGroup`.

   Implements: MAGMA_GRP_BRD where type grp = BraidGroup.t and type elt = BraidGroup.braid *)
structure MagmaGrpBrd :>
  MAGMA_GRP_BRD
    where type grp = BraidGroup.t
    and type elt = BraidGroup.braid =
struct
  type budget = GroupBudget.t
  type grp = BraidGroup.t
  type elt = BraidGroup.braid
  type garside_nf = BraidGroup.garside_nf
  type laurent_poly = BraidGroup.laurent_poly
  type laurent2_poly = BraidGroup.laurent2_poly

  fun BraidGroup (n : int) : grp = BraidGroup.make (n, BraidGroup.Artin)
  fun BraidGroupBKL (n : int) : grp = BraidGroup.make (n, BraidGroup.Bkl)

  val NumberOfStrings = BraidGroup.strands
  val Id = BraidGroup.identity
  val FundamentalElement = BraidGroup.fundamentalElement
  val Generators = BraidGroup.artinGenerators
  val FromWord = BraidGroup.fromArtinWord
  val Word = BraidGroup.toArtinWord
  val CFP = BraidGroup.leftNormalForm
  val RightNormalForm = BraidGroup.rightNormalForm
  val Infimum = BraidGroup.infimum
  val Supremum = BraidGroup.supremum
  val CanonicalLength = BraidGroup.canonicalLength
  val Mul = BraidGroup.mul
  val Inv = BraidGroup.inv
  val InducedPermutation = BraidGroup.inducedPerm
  val Cycle = BraidGroup.cycling
  val Decycle = BraidGroup.decycling
  val UltraSummitSet = BraidGroup.ultraSummitSet
  val IsConjugate = BraidGroup.isConjugate
  val Centralizer = BraidGroup.centralizer

  fun BurauRepresentation {Reduced} (g : grp, b : elt) : laurent_poly MatCtx.mat =
    BraidGroup.burauLaurent {reduced = Reduced} (g, b)

  val LawrenceKrammerRepresentation = BraidGroup.lawrenceKrammerLaurent
end
