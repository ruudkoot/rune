(* Typed Magma V2.30 quantum group compatibility facade (`H112`: `MagmaAlgQEA`),
   dispatching directly to `QuantumGrp`.

   Implements: MAGMA_ALG_QEA where type root_dtm = RootDatum.t and type qea = QuantumGrp.t and type elt = QuantumGrp.elt and type canonical_elt = QuantumGrp.canonical_elt and type q_rep = QuantumGrp.q_rep and type crystal_graph = QuantumGrp.crystal_graph *)
structure MagmaAlgQEA :>
  MAGMA_ALG_QEA
    where type root_dtm = RootDatum.t
    and type qea = QuantumGrp.t
    and type elt = QuantumGrp.elt
    and type canonical_elt = QuantumGrp.canonical_elt
    and type q_rep = QuantumGrp.q_rep
    and type crystal_graph = QuantumGrp.crystal_graph =
struct
  type budget = LieBudget.t
  type root_dtm = RootDatum.t
  type qea = QuantumGrp.t
  type elt = QuantumGrp.elt
  type canonical_elt = QuantumGrp.canonical_elt
  type q_rep = QuantumGrp.q_rep
  type crystal_graph = QuantumGrp.crystal_graph
  type q_scalar = QuantumGrp.q_scalar

  val DefaultBudget = LieBudget.default

  fun QuantizedUEA (bdg : budget) (rd : root_dtm) : qea =
    QuantumGrp.make bdg (rd, NONE)

  fun QuantizedUEAWithWord (bdg : budget) (rd : root_dtm, w0Word : int vector) : qea =
    QuantumGrp.make bdg (rd, SOME w0Word)

  val QuantizedUEAFromName = QuantumGrp.fromName
  val RootDatum = QuantumGrp.rootDatum
  val Rank = QuantumGrp.rank

  fun Generators (uq : qea) : elt list * elt list * elt list =
    let
      val r = QuantumGrp.rank uq
    in
      (List.tabulate (r, fn i => QuantumGrp.genF (uq, i + 1)),
       List.tabulate (r, fn i => QuantumGrp.genK (uq, i + 1)),
       List.tabulate (r, fn i => QuantumGrp.genE (uq, i + 1)))
    end

  val Mul = QuantumGrp.mul
  val BarMap = QuantumGrp.barInvolution
  val BraidGroupAction = QuantumGrp.braidAuto
  val CanonicalElements = QuantumGrp.canonicalElements
  val HighestWeightRepresentation = QuantumGrp.highestWeightRep
  val CrystalGraph = QuantumGrp.crystalBasis
  val RMatrix = QuantumGrp.rMatrix
  val CheckYangBaxter = QuantumGrp.checkYangBaxter
end
