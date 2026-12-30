(* Typed Magma V2.30 symmetric and alternating group representation facade
   (`H101`), dispatching directly to `SymRep`.

   Implements: MAGMA_REP_SYM where type 'k specht_rep = 'k SymRep.specht_rep *)
structure MagmaRepSym :>
  MAGMA_REP_SYM where type 'k specht_rep = 'k SymRep.specht_rep =
struct
  type budget = NcalgBudget.t
  type partition = SymRep.partition
  type tableau = SymRep.tableau
  type 'k specht_rep = 'k SymRep.specht_rep
  type quad_val = SymRep.quad_val

  val SymmetricCharacterDegree = SymRep.hookLengthDimension
  val StandardTableaux = SymRep.standardTableaux
  val SymmetricCharacter = SymRep.murnaghanNakayama
  val SymmetricCharacterPerm = SymRep.characterOfPerm

  fun SymmetricCharacterTable (bdg : budget) (n : int) : partition vector * IntMat.t =
    let
      val {partitions, table} = SymRep.symmetricCharacterTable bdg n
    in
      (partitions, table)
    end

  val SymmetricRepresentationNatural = SymRep.youngNatural
  val SymmetricRepresentationSeminormal = SymRep.youngSeminormal
  val SymmetricRepresentationOrthogonal = SymRep.youngOrthogonal
  val SymmetricRepresentationField = SymRep.spechtOverField
  val BranchingDown = SymRep.branchingDown
  val BranchingUp = SymRep.branchingUp

  fun AlternatingCharacter (arg : partition * Perm.t) : bool * quad_val * quad_val =
    let
      val {isSplit, plusVal, minusVal} = SymRep.altCharacterSplit arg
    in
      (isSplit, plusVal, minusVal)
    end

  fun AlternatingRepresentation
        (bdg : budget)
        (arg : Rational.t AlgClosure.closure * partition)
        : bool * Rational.t AlgClosure.closure * (Perm.t -> Rational.t AlgClosure.elt MatCtx.mat) list =
    let
      val {isSplit, closure, reps, ...} = SymRep.altRepresentation bdg arg
    in
      (isSplit, closure, List.map #evalPerm reps)
    end
end
