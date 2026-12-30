# signature MODAL

[Logic, universal algebra, term rewriting, and unification](../README.md) &rsaquo; Logic and solvers &rsaquo; **MODAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/logic/modal\_sig.sml](../../../../lib/logic/modal_sig.sml) |

## Synopsis

```sml
signature MODAL
structure Modal :> MODAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Modal`](../str/Modal.md) |  | [lib/logic/modal.sml](../../../../lib/logic/modal.sml) |

Propositional and multi-modal logics (K, T, D, B, K4, S4, S5, K\_n):
Kripke semantic tableaux with subset/ancestor blocking returning closed
proofs or finite Kripke countermodels, plus Standard Translation to FOL.

## Interface

<pre>
signature MODAL =
sig
  datatype <a href="#type-logic_system">logic_system</a> =
      <a href="#con-sysk">SysK</a>
    | <a href="#con-syst">SysT</a>
    | <a href="#con-sysd">SysD</a>
    | <a href="#con-sysb">SysB</a>
    | <a href="#con-sysk4">SysK4</a>
    | <a href="#con-syss4">SysS4</a>
    | <a href="#con-syss5">SysS5</a>
    | <a href="#con-sysmultik">SysMultiK</a>
  datatype <a href="#type-formula">formula</a> =
      <a href="#con-mtop">MTop</a>
    | <a href="#con-mbot">MBot</a>
    | <a href="#con-mvar">MVar</a> of string
    | <a href="#con-mnot">MNot</a> of formula
    | <a href="#con-mand">MAnd</a> of formula * formula
    | <a href="#con-mor">MOr</a> of formula * formula
    | <a href="#con-mimpl">MImpl</a> of formula * formula
    | <a href="#con-miff">MIff</a> of formula * formula
    | <a href="#con-mbox">MBox</a> of string * formula
    | <a href="#con-mdiamond">MDiamond</a> of string * formula
  type <a href="#type-kripke_model">kripke_model</a> = {
    <a href="#fld-kripke_model.worlds">worlds</a> : int list,
    <a href="#fld-kripke_model.relations">relations</a> : (string * int * int) list,
    <a href="#fld-kripke_model.valuation">valuation</a> : (int * string list) list,
    <a href="#fld-kripke_model.rootworld">rootWorld</a> : int
  }
  datatype <a href="#type-tableau_proof">tableau_proof</a> =
      <a href="#con-tclosed">TClosed</a> of {<a href="#fld-tclosed.world">world</a> : int, <a href="#fld-tclosed.atom">atom</a> : string}
    | <a href="#con-talpha">TAlpha</a> of string * tableau_proof
    | <a href="#con-tbeta">TBeta</a> of string * tableau_proof * tableau_proof
    | <a href="#con-tblocked">TBlocked</a> of {<a href="#fld-tblocked.world">world</a> : int, <a href="#fld-tblocked.ancestor">ancestor</a> : int}
  type <a href="#type-tableau_budget">tableau_budget</a> = {<a href="#fld-tableau_budget.maxworlds">maxWorlds</a> : int, <a href="#fld-tableau_budget.maxnodes">maxNodes</a> : int, <a href="#fld-tableau_budget.maxdepth">maxDepth</a> : int}
  datatype <a href="#type-decide_result">decide_result</a> =
      <a href="#con-valid">Valid</a> of tableau_proof
    | <a href="#con-countermodel">Countermodel</a> of kripke_model
    | <a href="#con-budgetexhausted">BudgetExhausted</a> of string
  type <a href="#type-modal_encoding">modal_encoding</a> = {
    <a href="#fld-modal_encoding.sign">sign</a> : Signature.t,
    <a href="#fld-modal_encoding.propsort">propSort</a> : Signature.sort_id,
    <a href="#fld-modal_encoding.topsym">topSym</a> : Signature.symbol_id option,
    <a href="#fld-modal_encoding.botsym">botSym</a> : Signature.symbol_id option,
    <a href="#fld-modal_encoding.notsym">notSym</a> : Signature.symbol_id,
    <a href="#fld-modal_encoding.andsym">andSym</a> : Signature.symbol_id,
    <a href="#fld-modal_encoding.orsym">orSym</a> : Signature.symbol_id,
    <a href="#fld-modal_encoding.implsym">implSym</a> : Signature.symbol_id option,
    <a href="#fld-modal_encoding.iffsym">iffSym</a> : Signature.symbol_id option,
    <a href="#fld-modal_encoding.boxsyms">boxSyms</a> : (string * Signature.symbol_id) list,
    <a href="#fld-modal_encoding.diamondsyms">diamondSyms</a> : (string * Signature.symbol_id) list
  }
  val <a href="#val-defaultbudget">defaultBudget</a> : tableau_budget
  val <a href="#val-fromterm">fromTerm</a> : modal_encoding * Term.t -&gt; formula
  val <a href="#val-toterm">toTerm</a> : modal_encoding * formula -&gt; Term.t
  val <a href="#val-evalkripke">evalKripke</a> : kripke_model * int * formula -&gt; bool
  val <a href="#val-verifyframe">verifyFrame</a> : logic_system * kripke_model -&gt; bool
  val <a href="#val-verifycountermodel">verifyCountermodel</a> : logic_system * formula * kripke_model -&gt; bool
  val <a href="#val-decide">decide</a> : tableau_budget -&gt; logic_system * formula -&gt; decide_result
  val <a href="#val-decidesatisfiable">decideSatisfiable</a> : tableau_budget -&gt; logic_system * formula -&gt; kripke_model option
  val <a href="#val-verifytableauproof">verifyTableauProof</a> : logic_system * formula * tableau_proof -&gt; bool
  val <a href="#val-standardtranslation">standardTranslation</a> : logic_system * formula -&gt; {
    <a href="#fld-standardtranslation.sign">sign</a> : Signature.t,
    <a href="#fld-standardtranslation.frameaxioms">frameAxioms</a> : Fol.formula list,
    <a href="#fld-standardtranslation.translatedgoal">translatedGoal</a> : Fol.formula
  }
end
</pre>

### <a name="type-logic_system"></a>`logic_system`

```sml
datatype logic_system =
    SysK
  | SysT
  | SysD
  | SysB
  | SysK4
  | SysS4
  | SysS5
  | SysMultiK
```

Modal frame condition / axiom system.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sysk"></a>`SysK` |  | Minimal normal modal logic (arbitrary Kripke frames). |
| <a name="con-syst"></a>`SysT` |  | Reflexive frames (`[]p -> p`). |
| <a name="con-sysd"></a>`SysD` |  | Serial frames (`[]p -> <>p`, deontic logic). |
| <a name="con-sysb"></a>`SysB` |  | Reflexive + symmetric frames (`p -> []<>p`). |
| <a name="con-sysk4"></a>`SysK4` |  | Transitive frames (`[]p -> [][]p`). |
| <a name="con-syss4"></a>`SysS4` |  | Reflexive + transitive frames (preorder). |
| <a name="con-syss5"></a>`SysS5` |  | Reflexive + symmetric + transitive frames (equivalence). |
| <a name="con-sysmultik"></a>`SysMultiK` |  | Multi-agent normal modal logic `K_n` with labelled relations `R_a`. |

### <a name="type-formula"></a>`formula`

```sml
datatype formula =
    MTop
  | MBot
  | MVar of string
  | MNot of formula
  | MAnd of formula * formula
  | MOr of formula * formula
  | MImpl of formula * formula
  | MIff of formula * formula
  | MBox of string * formula
  | MDiamond of string * formula
```

Propositional / multi-modal formula AST (agent label `""` for mono-modal).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mtop"></a>`MTop` |  | Truth `top`. |
| <a name="con-mbot"></a>`MBot` |  | Falsehood `bot`. |
| <a name="con-mvar"></a>`MVar` | `string` | Atomic propositional variable. |
| <a name="con-mnot"></a>`MNot` | `formula` | Negation `~phi`. |
| <a name="con-mand"></a>`MAnd` | `formula * formula` | Conjunction `phi /\ psi`. |
| <a name="con-mor"></a>`MOr` | `formula * formula` | Disjunction `phi \/ psi`. |
| <a name="con-mimpl"></a>`MImpl` | `formula * formula` | Implication `phi -> psi`. |
| <a name="con-miff"></a>`MIff` | `formula * formula` | Biconditional `phi <-> psi`. |
| <a name="con-mbox"></a>`MBox` | `string * formula` | Necessity `[agent] phi` (`[] phi` when agent is `""`). |
| <a name="con-mdiamond"></a>`MDiamond` | `string * formula` | Possibility `<agent> phi` (`<> phi` when agent is `""`). |

### <a name="type-kripke_model"></a>`kripke_model`

```sml
type kripke_model = {
  worlds : int list,
  relations : (string * int * int) list,
  valuation : (int * string list) list,
  rootWorld : int
}
```

Explicit finite Kripke countermodel `(worlds, edges, valuation, rootWorld)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kripke_model.worlds"></a>`worlds` | `int list` |  |
| <a name="fld-kripke_model.relations"></a>`relations` | `(string * int * int) list` |  |
| <a name="fld-kripke_model.valuation"></a>`valuation` | `(int * string list) list` |  |
| <a name="fld-kripke_model.rootworld"></a>`rootWorld` | `int` |  |

### <a name="type-tableau_proof"></a>`tableau_proof`

```sml
datatype tableau_proof =
    TClosed of {world : int, atom : string}
  | TAlpha of string * tableau_proof
  | TBeta of string * tableau_proof * tableau_proof
  | TBlocked of {world : int, ancestor : int}
```

Explicit closed semantic tableau proof tree justifying modal validity.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tclosed"></a>`TClosed` | `{world : int, atom : string}` | Contradiction `w : p` and `w : ~p` (or `bot`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tclosed.world"></a>`world` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tclosed.atom"></a>`atom` | `string` |  |
| <a name="con-talpha"></a>`TAlpha` | `string * tableau_proof` | Single-branch alpha/box/frame rule step. |
| <a name="con-tbeta"></a>`TBeta` | `string * tableau_proof * tableau_proof` | Two-branch beta split step. |
| <a name="con-tblocked"></a>`TBlocked` | `{world : int, ancestor : int}` | Ancestor-blocked loop branch in K4/S4/S5. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tblocked.world"></a>`world` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tblocked.ancestor"></a>`ancestor` | `int` |  |

### <a name="type-tableau_budget"></a>`tableau_budget`

```sml
type tableau_budget = {maxWorlds : int, maxNodes : int, maxDepth : int}
```

Resource limits guarding modal tableau branch/world expansion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tableau_budget.maxworlds"></a>`maxWorlds` | `int` |  |
| <a name="fld-tableau_budget.maxnodes"></a>`maxNodes` | `int` |  |
| <a name="fld-tableau_budget.maxdepth"></a>`maxDepth` | `int` |  |

### <a name="type-decide_result"></a>`decide_result`

```sml
datatype decide_result =
    Valid of tableau_proof
  | Countermodel of kripke_model
  | BudgetExhausted of string
```

Decision verdict for modal validity `|= phi`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-valid"></a>`Valid` | `tableau_proof` | Formula is valid in all frames of [`logic_system`](#type-logic_system). |
| <a name="con-countermodel"></a>`Countermodel` | `kripke_model` | Explicit finite Kripke model falsifying `phi` at `rootWorld`. |
| <a name="con-budgetexhausted"></a>`BudgetExhausted` | `string` | Stopped cleanly upon reaching a tableau budget cap. |

### <a name="type-modal_encoding"></a>`modal_encoding`

```sml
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
```

Signature-symbol mapping for lossless `Term.t <-> Modal.formula` conversion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-modal_encoding.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-modal_encoding.propsort"></a>`propSort` | `Signature.sort_id` |  |
| <a name="fld-modal_encoding.topsym"></a>`topSym` | `Signature.symbol_id option` |  |
| <a name="fld-modal_encoding.botsym"></a>`botSym` | `Signature.symbol_id option` |  |
| <a name="fld-modal_encoding.notsym"></a>`notSym` | `Signature.symbol_id` |  |
| <a name="fld-modal_encoding.andsym"></a>`andSym` | `Signature.symbol_id` |  |
| <a name="fld-modal_encoding.orsym"></a>`orSym` | `Signature.symbol_id` |  |
| <a name="fld-modal_encoding.implsym"></a>`implSym` | `Signature.symbol_id option` |  |
| <a name="fld-modal_encoding.iffsym"></a>`iffSym` | `Signature.symbol_id option` |  |
| <a name="fld-modal_encoding.boxsyms"></a>`boxSyms` | `(string * Signature.symbol_id) list` |  |
| <a name="fld-modal_encoding.diamondsyms"></a>`diamondSyms` | `(string * Signature.symbol_id) list` |  |

### <a name="val-defaultbudget"></a>`defaultBudget`

```sml
val defaultBudget : tableau_budget
```

Default modal tableau budget (`256` worlds, `50000` nodes, depth `256`).

### <a name="val-fromterm"></a>`fromTerm`

```sml
val fromTerm : modal_encoding * Term.t -> formula
```

`fromTerm (enc, tm)` converts a modal [`Term.t`](../../logic-rewrite/sig/TERM.md#type-t) into a [`Modal.formula`](#type-formula).

### <a name="val-toterm"></a>`toTerm`

```sml
val toTerm : modal_encoding * formula -> Term.t
```

`toTerm (enc, phi)` converts a [`Modal.formula`](#type-formula) back into a [`Term.t`](../../logic-rewrite/sig/TERM.md#type-t).

### <a name="val-evalkripke"></a>`evalKripke`

```sml
val evalKripke : kripke_model * int * formula -> bool
```

`evalKripke (model, world, phi)` evaluates `phi` at `world` in `model`.

### <a name="val-verifyframe"></a>`verifyFrame`

```sml
val verifyFrame : logic_system * kripke_model -> bool
```

`verifyFrame (sys, model)` checks that `model`'s accessibility relation satisfies `sys`.

### <a name="val-verifycountermodel"></a>`verifyCountermodel`

```sml
val verifyCountermodel : logic_system * formula * kripke_model -> bool
```

`verifyCountermodel (sys, phi, model)` verifies `model` satisfies `sys` and falsifies `phi`.

### <a name="val-decide"></a>`decide`

```sml
val decide : tableau_budget -> logic_system * formula -> decide_result
```

`decide bdg (sys, phi)` decides validity of `phi` in `sys`, returning proof or countermodel.

**Example** `case decide defaultBudget (SysT, MImpl (MBox ("", MVar "p"), MVar "p")) of Valid _ => true | _ => false`

### <a name="val-decidesatisfiable"></a>`decideSatisfiable`

```sml
val decideSatisfiable : tableau_budget -> logic_system * formula -> kripke_model option
```

`decideSatisfiable bdg (sys, phi)` tests satisfiability of `phi` in `sys` via [`decide`](#val-decide) on `MNot phi`.

### <a name="val-verifytableauproof"></a>`verifyTableauProof`

```sml
val verifyTableauProof : logic_system * formula * tableau_proof -> bool
```

`verifyTableauProof (sys, phi, pf)` checks structural validity of closed tableau `pf`.

### <a name="val-standardtranslation"></a>`standardTranslation`

```sml
val standardTranslation : logic_system * formula -> {
  sign : Signature.t,
  frameAxioms : Fol.formula list,
  translatedGoal : Fol.formula
}
```

`standardTranslation (sys, phi)` translates `(sys, phi)` into a FOL entailment problem.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-standardtranslation.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-standardtranslation.frameaxioms"></a>`frameAxioms` | `Fol.formula list` |  |
| <a name="fld-standardtranslation.translatedgoal"></a>`translatedGoal` | `Fol.formula` |  |

---

<sub>Generated by runedoc from lib/logic/modal\_sig.sml; do not edit.</sub>
