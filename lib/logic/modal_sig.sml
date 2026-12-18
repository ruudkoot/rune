(* Propositional and multi-modal logics (K, T, D, B, K4, S4, S5, K_n):
   Kripke semantic tableaux with subset/ancestor blocking returning closed
   proofs or finite Kripke countermodels, plus Standard Translation to FOL.

   Area: Logic and solvers *)
signature MODAL =
sig
  (* Modal frame condition / axiom system. *)
  datatype logic_system =
      SysK      (* Minimal normal modal logic (arbitrary Kripke frames). *)
    | SysT      (* Reflexive frames (`[]p -> p`). *)
    | SysD      (* Serial frames (`[]p -> <>p`, deontic logic). *)
    | SysB      (* Reflexive + symmetric frames (`p -> []<>p`). *)
    | SysK4     (* Transitive frames (`[]p -> [][]p`). *)
    | SysS4     (* Reflexive + transitive frames (preorder). *)
    | SysS5     (* Reflexive + symmetric + transitive frames (equivalence). *)
    | SysMultiK (* Multi-agent normal modal logic `K_n` with labelled relations `R_a`. *)

  (* Propositional / multi-modal formula AST (agent label `""` for mono-modal). *)
  datatype formula =
      MTop                         (* Truth `top`. *)
    | MBot                         (* Falsehood `bot`. *)
    | MVar of string               (* Atomic propositional variable. *)
    | MNot of formula              (* Negation `~phi`. *)
    | MAnd of formula * formula    (* Conjunction `phi /\ psi`. *)
    | MOr of formula * formula     (* Disjunction `phi \/ psi`. *)
    | MImpl of formula * formula   (* Implication `phi -> psi`. *)
    | MIff of formula * formula    (* Biconditional `phi <-> psi`. *)
    | MBox of string * formula     (* Necessity `[agent] phi` (`[] phi` when agent is `""`). *)
    | MDiamond of string * formula (* Possibility `<agent> phi` (`<> phi` when agent is `""`). *)

  (* Explicit finite Kripke countermodel `(worlds, edges, valuation, rootWorld)`. *)
  type kripke_model = {
    worlds : int list,
    relations : (string * int * int) list,
    valuation : (int * string list) list,
    rootWorld : int
  }

  (* Explicit closed semantic tableau proof tree justifying modal validity. *)
  datatype tableau_proof =
      TClosed of {world : int, atom : string}         (* Contradiction `w : p` and `w : ~p` (or `bot`). *)
    | TAlpha of string * tableau_proof                (* Single-branch alpha/box/frame rule step. *)
    | TBeta of string * tableau_proof * tableau_proof (* Two-branch beta split step. *)
    | TBlocked of {world : int, ancestor : int}       (* Ancestor-blocked loop branch in K4/S4/S5. *)

  (* Resource limits guarding modal tableau branch/world expansion. *)
  type tableau_budget = {maxWorlds : int, maxNodes : int, maxDepth : int}

  (* Decision verdict for modal validity `|= phi`. *)
  datatype decide_result =
      Valid of tableau_proof         (* Formula is valid in all frames of `logic_system`. *)
    | Countermodel of kripke_model   (* Explicit finite Kripke model falsifying `phi` at `rootWorld`. *)
    | BudgetExhausted of string      (* Stopped cleanly upon reaching a tableau budget cap. *)

  (* Signature-symbol mapping for lossless `Term.t <-> Modal.formula` conversion. *)
  type modal_encoding = {
    sign : Signature.t,
    propSort : Signature.sort_id,
    topSym : Signature.symbol_id option,
    botSym : Signature.symbol_id option,
    notSym : Signature.symbol_id,
    andSym : Signature.symbol_id,
    orSym : Signature.symbol_id,
    implSym : Signature.symbol_id option,
    iffSym : Signature.symbol_id option,
    boxSyms : (string * Signature.symbol_id) list,
    diamondSyms : (string * Signature.symbol_id) list
  }

  (* Default modal tableau budget (`256` worlds, `50000` nodes, depth `256`). *)
  val defaultBudget : tableau_budget

  (* `fromTerm (enc, tm)` converts a modal `Term.t` into a `Modal.formula`. *)
  val fromTerm : modal_encoding * Term.t -> formula

  (* `toTerm (enc, phi)` converts a `Modal.formula` back into a `Term.t`. *)
  val toTerm : modal_encoding * formula -> Term.t

  (* `evalKripke (model, world, phi)` evaluates `phi` at `world` in `model`. *)
  val evalKripke : kripke_model * int * formula -> bool

  (* `verifyFrame (sys, model)` checks that `model`'s accessibility relation satisfies `sys`. *)
  val verifyFrame : logic_system * kripke_model -> bool

  (* `verifyCountermodel (sys, phi, model)` verifies `model` satisfies `sys` and falsifies `phi`. *)
  val verifyCountermodel : logic_system * formula * kripke_model -> bool

  (* `decide bdg (sys, phi)` decides validity of `phi` in `sys`, returning proof or countermodel.

     Example: `case decide defaultBudget (SysT, MImpl (MBox ("", MVar "p"), MVar "p")) of Valid _ => true | _ => false` *)
  val decide : tableau_budget -> logic_system * formula -> decide_result

  (* `decideSatisfiable bdg (sys, phi)` tests satisfiability of `phi` in `sys` via `decide` on `MNot phi`. *)
  val decideSatisfiable : tableau_budget -> logic_system * formula -> kripke_model option

  (* `verifyTableauProof (sys, phi, pf)` checks structural validity of closed tableau `pf`. *)
  val verifyTableauProof : logic_system * formula * tableau_proof -> bool

  (* `standardTranslation (sys, phi)` translates `(sys, phi)` into a FOL entailment problem. *)
  val standardTranslation : logic_system * formula -> {
    sign : Signature.t,
    frameAxioms : Fol.formula list,
    translatedGoal : Fol.formula
  }
end
