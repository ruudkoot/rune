(* Typed Magma V2.30 finite-group character facade (`H100`: `AlgChtr`),
   dispatching directly to `CharTable`.

   Implements: MAGMA_CHTR where type 'g table = 'g CharTable.t and type chtr = CharTable.char_elt and type 'g brauer_table = 'g CharTable.brauer_table *)
structure MagmaChtr :>
  MAGMA_CHTR
    where type 'g table = 'g CharTable.t
    and type chtr = CharTable.char_elt
    and type 'g brauer_table = 'g CharTable.brauer_table =
struct
  type budget = NcalgBudget.t
  type cyc_val = CharTable.cyc_val
  type 'g table = 'g CharTable.t
  type chtr = CharTable.char_elt
  type 'g brauer_table = 'g CharTable.brauer_table
  type p_block = CharTable.p_block

  val CharacterTable = CharTable.dixonSchneider
  val CharacterTablePerm = CharTable.fromPermGroupGens
  val Irreducibles = CharTable.irreducibles
  val CharacterDegrees = CharTable.degrees
  val InnerProduct = CharTable.innerProduct
  val IsIrreducible = CharTable.isIrreducible
  val Decomposition = CharTable.decompose
  val TensorProduct = CharTable.tensorProduct
  val Symmetrization = CharTable.symmetrization
  val Indicator = CharTable.frobeniusSchurIndicator
  val Kernel = CharTable.kernel
  val Centre = CharTable.center
  val Determinant = CharTable.determinant
  val GaloisConjugate = CharTable.galoisConjugate
  val PermutationCharacter = CharTable.permCharacter
  val Induction = CharTable.induction
  val Restriction = CharTable.restriction

  val BrauerCharacterTable = CharTable.brauerCharacterTable

  fun DecompositionMatrix (bt : 'g brauer_table) : IntMat.t =
    #decompositionMatrix bt

  fun CartanMatrix (bt : 'g brauer_table) : IntMat.t =
    #cartanMatrix bt

  fun Blocks (bt : 'g brauer_table) : p_block list =
    #blocks bt

  fun SchurIndex (bdg : budget) (arg : 'g table * int) : int * (IntInf.int * int) list * int =
    let
      val {index, localIndices, realIndex} = CharTable.schurIndex bdg arg
    in
      (index, localIndices, realIndex)
    end

  fun RationalCharacterTable (bdg : budget) (tbl : 'g table)
        : IntInf.int vector vector * int vector * int vector =
    let
      val {irreducibles, schurIndices, galoisOrbitSizes} =
        CharTable.rationalCharacterTable bdg tbl
    in
      (irreducibles, schurIndices, galoisOrbitSizes)
    end
end
