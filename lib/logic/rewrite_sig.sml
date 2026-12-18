(* First-order and AC-modulo term rewriting systems (TRS), verifiable rewrite
   proof chains, critical pairs, and Newman local-confluence checks.

   Area: Logic and solvers *)
signature REWRITE =
sig
  (* Oriented rewrite rule `lhs -> rhs` with display identifier. *)
  type rule = {name : string, lhs : Term.t, rhs : Term.t}

  (* Term rewriting system consisting of a signature and oriented rules. *)
  type trs = {sign : Signature.t, rules : rule list}

  (* Single reduction step at position `pos` applying `ruleName` under `subst`. *)
  type rewrite_step = {
    ruleName : string,
    pos : Term.pos,
    subst : Term.subst,
    moduloAc : bool,
    result : Term.t
  }

  (* Independently checkable rewrite derivation `start ->* finish`. *)
  type rewrite_proof = {
    start : Term.t,
    steps : rewrite_step list,
    finish : Term.t
  }

  (* Redex selection strategy for deterministic normalization. *)
  datatype strategy =
      Innermost (* Leftmost-innermost (call-by-value) reduction. *)
    | Outermost (* Leftmost-outermost (call-by-name) reduction. *)

  (* Critical pair `(left, right)` arising from overlapping two rules at `pos`. *)
  type critical_pair = {
    outerRule : string,
    innerRule : string,
    pos : Term.pos,
    peak : Term.t,
    left : Term.t,
    right : Term.t
  }

  (* Step and term-size budget guarding potentially non-terminating rewrite systems. *)
  type rewrite_budget = {maxSteps : int, maxTermNodes : int}

  (* Default rewrite budget (`10000` steps, `50000` term nodes). *)
  val defaultBudget : rewrite_budget

  (* `validateTrs trs` checks sort consistency and that every RHS variable occurs in its LHS.

     Raises: `Signature.LogicError` if any rule is ill-sorted, has variable LHS, or introduces extra RHS vars. *)
  val validateTrs : trs -> unit

  (* `step strat (trs, tm)` performs one reduction step on `tm` using `strat`. *)
  val step : strategy -> trs * Term.t -> rewrite_step option

  (* `normalize bdg strat (trs, tm)` reduces `tm` to normal form and returns a verifiable proof chain.

     Raises: `Signature.LogicError` if `maxSteps` or `maxTermNodes` is exceeded.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") val x = Term.Var (Term.mkVar ("x", i)) val pf = normalize defaultBudget Innermost ({sign = s, rules = []}, x) in Term.equal (#finish pf, x) end` *)
  val normalize : rewrite_budget -> strategy -> trs * Term.t -> rewrite_proof

  (* `normalizeAc bdg (trs, tm)` reduces `tm` to normal form modulo declared C/AC symbols.

     Raises: `Signature.LogicError` if `maxSteps` or `maxTermNodes` is exceeded. *)
  val normalizeAc : rewrite_budget -> trs * Term.t -> rewrite_proof

  (* `verifyRewriteProof (trs, pf)` independently verifies every reduction step in `pf`. *)
  val verifyRewriteProof : trs * rewrite_proof -> bool

  (* `criticalPairs trs` computes all nontrivial critical pairs between rules of `trs`. *)
  val criticalPairs : trs -> critical_pair list

  (* `acCriticalPairs bdg trs` computes AC-critical pairs (with extended rules) modulo declared AC symbols. *)
  val acCriticalPairs : Unify.budget -> trs -> critical_pair list

  (* `isLocallyConfluent bdg trs` tests joinability of all critical pairs of `trs`. *)
  val isLocallyConfluent : rewrite_budget -> trs -> {
    joinable : bool,
    unjoined : critical_pair list
  }

  (* `checkConfluenceByNewman bdg (trs, ord)` verifies termination under `ord` and local confluence. *)
  val checkConfluenceByNewman : rewrite_budget -> trs * TermOrder.order_spec -> {
    terminatingUnderOrder : bool,
    locallyConfluent : bool,
    confluent : bool
  }
end
