(* Syntactic unification, matching, Plotkin anti-unification, E-unification
   modulo C, AC, AC1, and Boolean rings (Baader-Schulz combination), E-matching,
   and Miller L_lambda higher-order pattern unification.

   Area: Logic and solvers *)
signature UNIFY =
sig
  (* Resource budget preventing combinatorial explosion in finitary E-unification. *)
  type budget = {
    maxUnifiers : int,
    maxSteps : int,
    maxDiophantineBasis : int,
    maxTermNodes : int
  }

  (* Equational theory selection for E-unification and E-matching. *)
  datatype eq_theory =
      EmptyTheory (* Pure syntactic Robinson / Martelli-Montanari unification. *)
    | TheoryC     (* Commutative symbols declared in the signature. *)
    | TheoryAc    (* Associative-Commutative symbols declared in the signature. *)
    | TheoryAc1   (* AC symbols plus declared `Identity` constants. *)
    | TheoryBooleanRing of {
        xorSym : Signature.symbol_id,
        andSym : Signature.symbol_id,
        zeroSym : Signature.symbol_id,
        oneSym : Signature.symbol_id
      } (* Unitary Boolean ring unification (SVE / Lowenheim on Zhegalkin ANF). *)
    | CombinedTheory of eq_theory list (* Baader-Schulz combination of disjoint theories + free symbols. *)

  (* Outcome of finitary E-unification returning a complete (or budget-truncated) set of unifiers. *)
  datatype e_result =
      Unifiers of {unifiers : Term.subst list, truncated : bool} (* Minimal complete set of E-unifiers. *)
    | NotUnifiable                                               (* No E-unifier exists. *)

  (* Outcome of Miller L_lambda higher-order pattern unification. *)
  datatype ho_result =
      HoUnifiable of {
        subst : HoTerm.meta_subst,
        residualFlexFlex : (HoTerm.t * HoTerm.t) list
      } (* Single pattern MGU plus any deferred non-pattern flex-flex pairs. *)
    | HoNotUnifiable (* Rigid-rigid clash or occurs-check failure. *)

  (* Default E-unification budget (`1024` unifiers, `200000` steps, `4096` Diophantine basis vectors). *)
  val defaultBudget : budget

  (* `unify (sig0, s, t)` computes the syntactic MGU of `s` and `t` with occurs and sort checks.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") val x = Term.Var (Term.mkVar ("x", i)) in Option.isSome (unify (s, x, x)) end` *)
  val unify : Signature.t * Term.t * Term.t -> Term.subst option

  (* `unifyList (sig0, eqs)` computes the simultaneous syntactic MGU of all pairs in `eqs`. *)
  val unifyList : Signature.t * Term.equation list -> Term.subst option

  (* `matchTerm (sig0, pattern, target)` finds `sigma` such that `applySubst (sigma, pattern) = target`. *)
  val matchTerm : Signature.t * Term.t * Term.t -> Term.subst option

  (* `antiUnify (sig0, s, t)` computes Plotkin's least general generalization `(lgg, subS, subT)`. *)
  val antiUnify : Signature.t * Term.t * Term.t -> Term.t * Term.subst * Term.subst

  (* `unifyModulo bdg (sig0, theory, eqs)` solves `eqs` modulo `theory` via Baader-Schulz combination. *)
  val unifyModulo : budget -> Signature.t * eq_theory * Term.equation list -> e_result

  (* `unifyC bdg (sig0, s, t)` computes a minimal complete set of C-unifiers of `s` and `t`. *)
  val unifyC : budget -> Signature.t * Term.t * Term.t -> e_result

  (* `unifyAc bdg (sig0, s, t)` computes a minimal complete set of AC-unifiers of `s` and `t`. *)
  val unifyAc : budget -> Signature.t * Term.t * Term.t -> e_result

  (* `unifyAc1 bdg (sig0, s, t)` computes a minimal complete set of AC1-unifiers of `s` and `t`. *)
  val unifyAc1 : budget -> Signature.t * Term.t * Term.t -> e_result

  (* `unifyBooleanRing spec (sig0, s, t)` computes the unitary MGU modulo Boolean ring axioms via SVE. *)
  val unifyBooleanRing : {
    xorSym : Signature.symbol_id,
    andSym : Signature.symbol_id,
    zeroSym : Signature.symbol_id,
    oneSym : Signature.symbol_id
  } -> Signature.t * Term.t * Term.t -> Term.subst option

  (* `matchModulo bdg (sig0, theory, pattern, target)` enumerates E-matchers of `pattern` to `target`. *)
  val matchModulo : budget -> Signature.t * eq_theory * Term.t * Term.t -> e_result

  (* `unifyHoPattern (hs, eqs)` solves higher-order equations via Miller L_lambda pattern unification. *)
  val unifyHoPattern : HoTerm.ho_sig * (HoTerm.t * HoTerm.t) list -> ho_result

  (* `verifySyntacticUnifier (sig0, eqs, sub)` checks that `sub` syntactically unifies every pair in `eqs`. *)
  val verifySyntacticUnifier : Signature.t * Term.equation list * Term.subst -> bool

  (* `verifyEUnifier (sig0, theory, eqs, sub)` checks that `sub` equates every pair in `eqs` modulo `theory`. *)
  val verifyEUnifier : Signature.t * eq_theory * Term.equation list * Term.subst -> bool

  (* `verifyHoUnifier (hs, eqs, sub)` checks beta-eta equality of every pair in `eqs` under `sub`. *)
  val verifyHoUnifier : HoTerm.ho_sig * (HoTerm.t * HoTerm.t) list * HoTerm.meta_subst -> bool
end
