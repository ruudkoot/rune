(* Typed Magma V2.30 symmetric and alternating group representation facade
   (`H101`), wrapping `SYM_REP` Specht modules, Young's forms, Murnaghan-
   Nakayama characters, branching, and `A_n` splitting.

   Area: Mathematics

   Equivalents: Magma V2.30 `H101` (`Representations of Symmetric Groups`),
   `SymmetricCharacter`, `SymmetricCharacterDegree`, `SymmetricRepresentation`,
   `AlternatingCharacter`, `AlternatingRepresentation`, `StandardTableaux`,
   `HookLength`. *)
signature MAGMA_REP_SYM =
sig
  (* ---- Types ---- *)

  (* Explicit algebra and representation budget matching `NCALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  (* Integer partition matching `SYM_REP.partition`. *)
  type partition = int list

  (* Standard Young tableau matching `SYM_REP.tableau`. *)
  type tableau = int list list

  (* Specht module realization (`SYM_REP.specht_rep`, refined via `where type`). *)
  type 'k specht_rep

  (* Quadratic character value matching `SYM_REP.quad_val`. *)
  type quad_val = {
    radicand : IntInf.int,
    ratPart : Rational.t,
    sqrtPart : Rational.t
  }

  (* ---- Symmetric and alternating group representation intrinsics ---- *)

  (* `SymmetricCharacterDegree lambda` computes the exact Specht degree `f^lambda` via the hook-length formula. *)
  val SymmetricCharacterDegree : partition -> IntInf.int

  (* `StandardTableaux bdg lambda` enumerates all standard Young tableaux of shape `lambda`. *)
  val StandardTableaux : budget -> partition -> tableau vector

  (* `SymmetricCharacter (lambda, mu)` evaluates `chi^lambda(mu)` via Murnaghan-Nakayama. *)
  val SymmetricCharacter : partition * partition -> IntInf.int

  (* `SymmetricCharacterPerm (lambda, p)` evaluates `chi^lambda(p)` on permutation `p`. *)
  val SymmetricCharacterPerm : partition * Perm.t -> IntInf.int

  (* `SymmetricCharacterTable bdg n` returns `(partitions, table)` for `S_n`. *)
  val SymmetricCharacterTable : budget -> int -> partition vector * IntMat.t

  (* `SymmetricRepresentationNatural bdg lambda` builds Young's integral natural form for `S^lambda`. *)
  val SymmetricRepresentationNatural : budget -> partition -> IntInf.int specht_rep

  (* `SymmetricRepresentationSeminormal bdg lambda` builds Young's rational seminormal form for `S^lambda`. *)
  val SymmetricRepresentationSeminormal : budget -> partition -> Rational.t specht_rep

  (* `SymmetricRepresentationOrthogonal bdg (ac, lambda)` builds Young's orthogonal form over `AlgClosure`. *)
  val SymmetricRepresentationOrthogonal :
      budget -> Rational.t AlgClosure.closure * partition
      -> Rational.t AlgClosure.closure * Rational.t AlgClosure.elt specht_rep

  (* `SymmetricRepresentationField bdg (ctx, lambda)` reduces Young's natural form over arbitrary field `ctx`. *)
  val SymmetricRepresentationField : budget -> 'k RingCtx.field_ctx * partition -> 'k specht_rep

  (* `BranchingDown lambda` returns the partitions in `Res^{S_n}_{S_{n-1}} S^lambda`. *)
  val BranchingDown : partition -> partition list

  (* `BranchingUp lambda` returns the partitions in `Ind^{S_n}_{S_{n+1}} S^lambda`. *)
  val BranchingUp : partition -> partition list

  (* `AlternatingCharacter (lambda, p)` returns `(isSplit, plusVal, minusVal)` on even permutation `p in A_n`. *)
  val AlternatingCharacter : partition * Perm.t -> bool * quad_val * quad_val

  (* `AlternatingRepresentation bdg (ac, lambda)` splits self-conjugate `S^lambda` on `A_n` over `AlgClosure`. *)
  val AlternatingRepresentation :
      budget -> Rational.t AlgClosure.closure * partition
      -> bool * Rational.t AlgClosure.closure * (Perm.t -> Rational.t AlgClosure.elt MatCtx.mat) list
end
