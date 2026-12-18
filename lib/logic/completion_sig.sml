(* Equational completion procedures: Classic Knuth-Bendix (with step-level
   abstract KB rules), Huet's (1981) fair inter-reducing completion, Ordered /
   Unfailing Completion (Bachmair-Dershowitz-Plaisted), and Peterson-Stickel
   AC-Completion, with verifiable equational proof chains.

   Area: Logic and solvers *)
signature COMPLETION =
sig
  (* Resource bounds preventing runaway completion on non-convergent theories. *)
  type budget = {
    maxIterations : int,
    maxRules : int,
    maxEquations : int,
    maxTermNodes : int,
    rewriteSteps : int
  }

  (* Abstract Knuth-Bendix (1970) / Bachmair-Dershowitz inference step tag. *)
  datatype kb_step_kind =
      Deduce   (* Add critical pair `s = t` from existing rules to equations `E`. *)
    | Orient   (* Orient equation `s = t` into a rule `s -> t` or `t -> s` using `ord`. *)
    | Delete   (* Remove trivial identity `s = s` from `E`. *)
    | Simplify (* Normalize an equation in `E` using current rules `R`. *)
    | Compose  (* Normalize a rule's right-hand side using `R`. *)
    | Collapse (* Reduce a rule's left-hand side by another rule and move to `E`. *)

  (* Explicit intermediate state `(equations, rules)` for step-by-step abstract KB tracing. *)
  type kb_state = {
    sign : Signature.t,
    order : TermOrder.order_spec,
    equations : Term.equation list,
    rules : Rewrite.rule list
  }

  (* Checkable proof of `lhs =_E rhs` via joinable rewrite chains or ordered equational steps. *)
  datatype eq_proof =
      JoinProof of {
        lhs : Term.t,
        rhs : Term.t,
        joinTerm : Term.t,
        leftProof : Rewrite.rewrite_proof,
        rightProof : Rewrite.rewrite_proof
      } (* Direct valley proof `lhs ->* joinTerm <-* rhs` under convergent `R`. *)
    | OrderedChain of {
        lhs : Term.t,
        rhs : Term.t,
        steps : (Term.t * string * bool * Term.pos * Term.subst * Term.t) list
      } (* Symmetric chain of rule/equation steps `(from, label, forward, pos, subst, to)`. *)

  (* Outcome of Knuth-Bendix, Huet, Ordered, or Peterson-Stickel AC completion. *)
  datatype completion_result =
      Convergent of {
        rules : Rewrite.rule list,
        unorientable : Term.equation list,
        iterations : int
      } (* Saturated convergent (or ground-convergent ordered/AC) system. *)
    | FailedUnorientable of {
        equation : Term.equation,
        rules : Rewrite.rule list,
        iterations : int
      } (* Classic KB or Huet encountered an equation unorientable under `ord`. *)
    | BudgetExhausted of {
        rules : Rewrite.rule list,
        pendingEquations : Term.equation list,
        iterations : int,
        reason : string
      } (* Stopped cleanly upon reaching a configured resource limit. *)

  (* Default completion budget (`2000` iterations, `256` rules, `1024` equations, `50000` nodes). *)
  val defaultBudget : budget

  (* `kbStep st` executes one abstract Knuth-Bendix inference step, returning `SOME (kind, st')` or `NONE`. *)
  val kbStep : kb_state -> (kb_step_kind * kb_state) option

  (* `classicKnuthBendix bdg (sig0, ord, eqs)` runs classic Knuth-Bendix completion on `eqs`.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") in case classicKnuthBendix defaultBudget (s, TermOrder.defaultKbo s, []) of Convergent {rules, ...} => null rules | _ => false end` *)
  val classicKnuthBendix : budget -> Signature.t * TermOrder.order_spec * Term.equation list -> completion_result

  (* `huetCompletion bdg (sig0, ord, eqs)` runs Huet's (1981) fair marked/unmarked completion algorithm. *)
  val huetCompletion : budget -> Signature.t * TermOrder.order_spec * Term.equation list -> completion_result

  (* `orderedCompletion bdg (sig0, ord, eqs)` runs Bachmair-Dershowitz-Plaisted unfailing completion. *)
  val orderedCompletion : budget -> Signature.t * TermOrder.order_spec * Term.equation list -> completion_result

  (* `petersonStickelAcCompletion bdg (sig0, ord, eqs)` runs AC-completion modulo declared AC symbols. *)
  val petersonStickelAcCompletion : budget -> Signature.t * TermOrder.order_spec * Term.equation list -> completion_result

  (* `proveEquational bdg spec` attempts to prove `#goal spec` and returns a checkable `eq_proof`. *)
  val proveEquational : budget -> {
    sign : Signature.t,
    order : TermOrder.order_spec,
    axioms : Term.equation list,
    goal : Term.equation,
    useOrdered : bool,
    moduloAc : bool
  } -> eq_proof option

  (* `verifyEqProof (sig0, rules, unorientable, pf)` independently checks `pf` against the system. *)
  val verifyEqProof : Signature.t * Rewrite.rule list * Term.equation list * eq_proof -> bool
end
