(* First-order logic with and without equality: Prenex/Skolem clausification,
   TPTP CNF/FOF subset codec, pure binary resolution, and Given-Clause Ordered
   Resolution & Superposition with independently checkable refutation DAGs.

   Area: Logic and solvers *)
signature FOL =
sig
  (* First-order atomic formula: predicate application or built-in equality. *)
  datatype atom =
      Pred of Signature.symbol_id * Term.t list (* Predicate symbol applied to sorted first-order terms. *)
    | Eq of Term.t * Term.t                     (* Built-in equality `s = t` of matching sorts. *)

  (* Signed first-order literal (`positive = true` for `A`, `false` for `~A`). *)
  type literal = {positive : bool, atom : atom}

  (* First-order formula with universal and existential quantifiers. *)
  datatype formula =
      FTrue                                 (* Logical truth `top`. *)
    | FFalse                                (* Logical falsehood `bot`. *)
    | FAtom of atom                         (* Atomic predicate or equality formula. *)
    | FNot of formula                       (* Negation `~phi`. *)
    | FAnd of formula * formula             (* Conjunction `phi /\ psi`. *)
    | FOr of formula * formula              (* Disjunction `phi \/ psi`. *)
    | FImpl of formula * formula            (* Implication `phi -> psi`. *)
    | FIff of formula * formula             (* Biconditional `phi <-> psi`. *)
    | FForall of Term.var * formula         (* Universal quantification `forall x : s. phi`. *)
    | FExists of Term.var * formula         (* Existential quantification `exists x : s. phi`. *)

  (* Clausal disjunction of universally quantified first-order literals. *)
  type clause = {id : int, literals : literal list}

  (* Set of clauses together with their (possibly Skolem-extended) signature. *)
  type clause_set = {sign : Signature.t, clauses : clause list}

  (* Inference justification for one step inside a checkable FOL refutation DAG. *)
  datatype justification =
      JInput of string                             (* Named input or clausified problem axiom/goal. *)
    | JResolution of int * int * int * int * Term.subst (* Binary resolution on parent IDs, lit indices, MGU. *)
    | JFactor of int * int * int * Term.subst      (* Positive/negative factoring of two literals in one clause. *)
    | JSuperposition of {
        fromId : int,
        fromLit : int,
        fromLtr : bool,
        intoId : int,
        intoLit : int,
        pos : Term.pos,
        subst : Term.subst
      } (* Ordered paramodulation / superposition of equality into a target literal. *)
    | JEqResolution of int * int * Term.subst      (* Equality resolution eliminating `s != t` via MGU. *)
    | JEqFactor of int * int * int * Term.subst    (* Equality factoring on two positive equations. *)
    | JDemodulate of int * int * Term.pos * Term.subst (* Equational simplification by a unit equation. *)

  (* One node in a linearised refutation proof DAG deriving `clause`. *)
  type proof_step = {clause : clause, why : justification}

  (* Complete refutation proof whose final step derives the empty clause `[]`. *)
  type refutation_proof = {
    sign : Signature.t,
    steps : proof_step vector
  }

  (* First-order theorem-proving calculus selection. *)
  datatype prover_mode =
      PureBinaryResolution (* Textbook equality-free binary resolution + factoring. *)
    | OrderedResolution    (* Ordered resolution with KBO/LPO literal selection and subsumption. *)
    | Superposition        (* Full Given-Clause Ordered Resolution + Superposition for equality. *)

  (* Resource limits guarding the semi-decidable saturation loop. *)
  type prover_budget = {
    maxGivenClauses : int,
    maxClauses : int,
    maxClauseLiterals : int,
    maxTermNodes : int
  }

  (* Saturation or refutation verdict returned by `prove`. *)
  datatype prove_result =
      Refuted of refutation_proof         (* Derived empty clause with checkable proof DAG. *)
    | Saturated of clause_set             (* Saturated without deriving empty clause (satisfiable). *)
    | BudgetExhausted of {
        processedCount : int,
        reason : string
      } (* Stopped cleanly upon hitting a resource limit. *)

  (* Higher-order symbol encoding connecting `HoTerm.t` to `FOL.formula`. *)
  type ho_fol_encoding = {
    hoSig : HoTerm.ho_sig,
    propSort : Signature.sort_id,
    topSym : HoTerm.ho_sym_id,
    botSym : HoTerm.ho_sym_id,
    notSym : HoTerm.ho_sym_id,
    andSym : HoTerm.ho_sym_id,
    orSym : HoTerm.ho_sym_id,
    implSym : HoTerm.ho_sym_id,
    iffSym : HoTerm.ho_sym_id,
    forallSyms : (Signature.sort_id * HoTerm.ho_sym_id) list,
    existsSyms : (Signature.sort_id * HoTerm.ho_sym_id) list,
    eqSyms : (Signature.sort_id * HoTerm.ho_sym_id) list
  }

  (* Default FOL prover budget (`2000` given clauses, `20000` kept clauses, `64` literals/clause). *)
  val defaultBudget : prover_budget

  (* `clausify (sig0, formulas)` converts `formulas` via Prenex + Skolemization to a `clause_set`.

     Example: `let val (s, b) = Signature.addSort (Signature.empty, "o") val (s, p) = Signature.addSymbol (s, {name = "p", argSorts = [], resultSort = b, props = [], syntax = NONE}) val cs = clausify (s, [FAtom (Pred (p, [])), FNot (FAtom (Pred (p, [])))]) in length (#clauses cs) = 2 end` *)
  val clausify : Signature.t * formula list -> clause_set

  (* `fromHoTerm (enc, tm)` converts a quantified `HoTerm.t` sentence into a `FOL.formula`. *)
  val fromHoTerm : ho_fol_encoding * HoTerm.t -> formula

  (* `toHoTerm (enc, phi)` converts a `FOL.formula` back into a `HoTerm.t`. *)
  val toHoTerm : ho_fol_encoding * formula -> HoTerm.t

  (* `parseTptp text` parses a TPTP CNF/FOF problem string into signature, axioms, and negated conjecture.

     Raises: `Signature.LogicError` on syntax error or size limit violation. *)
  val parseTptp : string -> {
    sign : Signature.t,
    axioms : (string * formula) list,
    conjecture : (string * formula) option
  }

  (* `toTptp spec` formats formulas in standard TPTP FOF syntax. *)
  val toTptp : {
    sign : Signature.t,
    axioms : (string * formula) list,
    conjecture : (string * formula) option
  } -> string

  (* `prove bdg spec` runs the selected FOL prover on `#clauses spec` and returns a `prove_result`. *)
  val prove : prover_budget -> {
    mode : prover_mode,
    order : TermOrder.order_spec,
    clauses : clause_set
  } -> prove_result

  (* `proveEntailment bdg spec` clausifies `axioms @ [FNot goal]` and searches for a refutation. *)
  val proveEntailment : prover_budget -> {
    sign : Signature.t,
    mode : prover_mode,
    order : TermOrder.order_spec,
    axioms : formula list,
    goal : formula
  } -> prove_result

  (* `verifyRefutation (inputClauses, pf)` independently checks every inference in `pf` to `[]`. *)
  val verifyRefutation : clause_set * refutation_proof -> bool
end
