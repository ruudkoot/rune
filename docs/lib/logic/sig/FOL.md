# signature FOL

[Logic, universal algebra, term rewriting, and unification](../README.md) &rsaquo; Logic and solvers &rsaquo; **FOL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/logic/fol\_sig.sml](../../../../lib/logic/fol_sig.sml) |

## Synopsis

```sml
signature FOL
structure Fol :> FOL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Fol`](../str/Fol.md) |  | [lib/logic/fol.sml](../../../../lib/logic/fol.sml) |

First-order logic with and without equality: Prenex/Skolem clausification,
TPTP CNF/FOF subset codec, pure binary resolution, and Given-Clause Ordered
Resolution &amp; Superposition with independently checkable refutation DAGs.

## Interface

<pre>
signature FOL =
sig
  datatype <a href="#type-atom">atom</a> =
      <a href="#con-pred">Pred</a> of Signature.symbol_id * Term.t list
    | <a href="#con-eq">Eq</a> of Term.t * Term.t
  type <a href="#type-literal">literal</a> = {<a href="#fld-literal.positive">positive</a> : bool, <a href="#fld-literal.atom">atom</a> : atom}
  datatype <a href="#type-formula">formula</a> =
      <a href="#con-ftrue">FTrue</a>
    | <a href="#con-ffalse">FFalse</a>
    | <a href="#con-fatom">FAtom</a> of atom
    | <a href="#con-fnot">FNot</a> of formula
    | <a href="#con-fand">FAnd</a> of formula * formula
    | <a href="#con-for">FOr</a> of formula * formula
    | <a href="#con-fimpl">FImpl</a> of formula * formula
    | <a href="#con-fiff">FIff</a> of formula * formula
    | <a href="#con-fforall">FForall</a> of Term.var * formula
    | <a href="#con-fexists">FExists</a> of Term.var * formula
  type <a href="#type-clause">clause</a> = {<a href="#fld-clause.id">id</a> : int, <a href="#fld-clause.literals">literals</a> : literal list}
  type <a href="#type-clause_set">clause_set</a> = {<a href="#fld-clause_set.sign">sign</a> : Signature.t, <a href="#fld-clause_set.clauses">clauses</a> : clause list}
  datatype <a href="#type-justification">justification</a> =
      <a href="#con-jinput">JInput</a> of string
    | <a href="#con-jresolution">JResolution</a> of int * int * int * int * Term.subst
    | <a href="#con-jfactor">JFactor</a> of int * int * int * Term.subst
    | <a href="#con-jsuperposition">JSuperposition</a> of {
        <a href="#fld-jsuperposition.fromid">fromId</a> : int,
        <a href="#fld-jsuperposition.fromlit">fromLit</a> : int,
        <a href="#fld-jsuperposition.fromltr">fromLtr</a> : bool,
        <a href="#fld-jsuperposition.intoid">intoId</a> : int,
        <a href="#fld-jsuperposition.intolit">intoLit</a> : int,
        <a href="#fld-jsuperposition.pos">pos</a> : Term.pos,
        <a href="#fld-jsuperposition.subst">subst</a> : Term.subst
      }
    | <a href="#con-jeqresolution">JEqResolution</a> of int * int * Term.subst
    | <a href="#con-jeqfactor">JEqFactor</a> of int * int * int * Term.subst
    | <a href="#con-jdemodulate">JDemodulate</a> of int * int * Term.pos * Term.subst
  type <a href="#type-proof_step">proof_step</a> = {<a href="#fld-proof_step.clause">clause</a> : clause, <a href="#fld-proof_step.why">why</a> : justification}
  type <a href="#type-refutation_proof">refutation_proof</a> = {
    <a href="#fld-refutation_proof.sign">sign</a> : Signature.t,
    <a href="#fld-refutation_proof.steps">steps</a> : proof_step vector
  }
  datatype <a href="#type-prover_mode">prover_mode</a> =
      <a href="#con-purebinaryresolution">PureBinaryResolution</a>
    | <a href="#con-orderedresolution">OrderedResolution</a>
    | <a href="#con-superposition">Superposition</a>
  type <a href="#type-prover_budget">prover_budget</a> = {
    <a href="#fld-prover_budget.maxgivenclauses">maxGivenClauses</a> : int,
    <a href="#fld-prover_budget.maxclauses">maxClauses</a> : int,
    <a href="#fld-prover_budget.maxclauseliterals">maxClauseLiterals</a> : int,
    <a href="#fld-prover_budget.maxtermnodes">maxTermNodes</a> : int
  }
  datatype <a href="#type-prove_result">prove_result</a> =
      <a href="#con-refuted">Refuted</a> of refutation_proof
    | <a href="#con-saturated">Saturated</a> of clause_set
    | <a href="#con-budgetexhausted">BudgetExhausted</a> of {
        <a href="#fld-budgetexhausted.processedcount">processedCount</a> : int,
        <a href="#fld-budgetexhausted.reason">reason</a> : string
      }
  type <a href="#type-ho_fol_encoding">ho_fol_encoding</a> = {
    <a href="#fld-ho_fol_encoding.hosig">hoSig</a> : HoTerm.ho_sig,
    <a href="#fld-ho_fol_encoding.propsort">propSort</a> : Signature.sort_id,
    <a href="#fld-ho_fol_encoding.topsym">topSym</a> : HoTerm.ho_sym_id,
    <a href="#fld-ho_fol_encoding.botsym">botSym</a> : HoTerm.ho_sym_id,
    <a href="#fld-ho_fol_encoding.notsym">notSym</a> : HoTerm.ho_sym_id,
    <a href="#fld-ho_fol_encoding.andsym">andSym</a> : HoTerm.ho_sym_id,
    <a href="#fld-ho_fol_encoding.orsym">orSym</a> : HoTerm.ho_sym_id,
    <a href="#fld-ho_fol_encoding.implsym">implSym</a> : HoTerm.ho_sym_id,
    <a href="#fld-ho_fol_encoding.iffsym">iffSym</a> : HoTerm.ho_sym_id,
    <a href="#fld-ho_fol_encoding.forallsyms">forallSyms</a> : (Signature.sort_id * HoTerm.ho_sym_id) list,
    <a href="#fld-ho_fol_encoding.existssyms">existsSyms</a> : (Signature.sort_id * HoTerm.ho_sym_id) list,
    <a href="#fld-ho_fol_encoding.eqsyms">eqSyms</a> : (Signature.sort_id * HoTerm.ho_sym_id) list
  }
  val <a href="#val-defaultbudget">defaultBudget</a> : prover_budget
  val <a href="#val-clausify">clausify</a> : Signature.t * formula list -&gt; clause_set
  val <a href="#val-fromhoterm">fromHoTerm</a> : ho_fol_encoding * HoTerm.t -&gt; formula
  val <a href="#val-tohoterm">toHoTerm</a> : ho_fol_encoding * formula -&gt; HoTerm.t
  val <a href="#val-parsetptp">parseTptp</a> : string -&gt; {
    <a href="#fld-parsetptp.sign">sign</a> : Signature.t,
    <a href="#fld-parsetptp.axioms">axioms</a> : (string * formula) list,
    <a href="#fld-parsetptp.conjecture">conjecture</a> : (string * formula) option
  }
  val <a href="#val-totptp">toTptp</a> : {
    <a href="#fld-totptp.sign">sign</a> : Signature.t,
    <a href="#fld-totptp.axioms">axioms</a> : (string * formula) list,
    <a href="#fld-totptp.conjecture">conjecture</a> : (string * formula) option
  } -&gt; string
  val <a href="#val-prove">prove</a> : prover_budget -&gt; {
    <a href="#fld-prove.mode">mode</a> : prover_mode,
    <a href="#fld-prove.order">order</a> : TermOrder.order_spec,
    <a href="#fld-prove.clauses">clauses</a> : clause_set
  } -&gt; prove_result
  val <a href="#val-proveentailment">proveEntailment</a> : prover_budget -&gt; {
    <a href="#fld-proveentailment.sign">sign</a> : Signature.t,
    <a href="#fld-proveentailment.mode">mode</a> : prover_mode,
    <a href="#fld-proveentailment.order">order</a> : TermOrder.order_spec,
    <a href="#fld-proveentailment.axioms">axioms</a> : formula list,
    <a href="#fld-proveentailment.goal">goal</a> : formula
  } -&gt; prove_result
  val <a href="#val-verifyrefutation">verifyRefutation</a> : clause_set * refutation_proof -&gt; bool
end
</pre>

### <a name="type-atom"></a>`atom`

```sml
datatype atom =
    Pred of Signature.symbol_id * Term.t list
  | Eq of Term.t * Term.t
```

First-order atomic formula: predicate application or built-in equality.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pred"></a>`Pred` | `Signature.symbol_id * Term.t list` | Predicate symbol applied to sorted first-order terms. |
| <a name="con-eq"></a>`Eq` | `Term.t * Term.t` | Built-in equality `s = t` of matching sorts. |

### <a name="type-literal"></a>`literal`

```sml
type literal = {positive : bool, atom : atom}
```

Signed first-order literal (`positive = true` for `A`, `false` for `~A`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-literal.positive"></a>`positive` | `bool` |  |
| <a name="fld-literal.atom"></a>`atom` | `atom` |  |

### <a name="type-formula"></a>`formula`

```sml
datatype formula =
    FTrue
  | FFalse
  | FAtom of atom
  | FNot of formula
  | FAnd of formula * formula
  | FOr of formula * formula
  | FImpl of formula * formula
  | FIff of formula * formula
  | FForall of Term.var * formula
  | FExists of Term.var * formula
```

First-order formula with universal and existential quantifiers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ftrue"></a>`FTrue` |  | Logical truth `top`. |
| <a name="con-ffalse"></a>`FFalse` |  | Logical falsehood `bot`. |
| <a name="con-fatom"></a>`FAtom` | `atom` | Atomic predicate or equality formula. |
| <a name="con-fnot"></a>`FNot` | `formula` | Negation `~phi`. |
| <a name="con-fand"></a>`FAnd` | `formula * formula` | Conjunction `phi /\ psi`. |
| <a name="con-for"></a>`FOr` | `formula * formula` | Disjunction `phi \/ psi`. |
| <a name="con-fimpl"></a>`FImpl` | `formula * formula` | Implication `phi -> psi`. |
| <a name="con-fiff"></a>`FIff` | `formula * formula` | Biconditional `phi <-> psi`. |
| <a name="con-fforall"></a>`FForall` | `Term.var * formula` | Universal quantification `forall x : s. phi`. |
| <a name="con-fexists"></a>`FExists` | `Term.var * formula` | Existential quantification `exists x : s. phi`. |

### <a name="type-clause"></a>`clause`

```sml
type clause = {id : int, literals : literal list}
```

Clausal disjunction of universally quantified first-order literals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clause.id"></a>`id` | `int` |  |
| <a name="fld-clause.literals"></a>`literals` | `literal list` |  |

### <a name="type-clause_set"></a>`clause_set`

```sml
type clause_set = {sign : Signature.t, clauses : clause list}
```

Set of clauses together with their (possibly Skolem-extended) signature.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clause_set.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-clause_set.clauses"></a>`clauses` | `clause list` |  |

### <a name="type-justification"></a>`justification`

```sml
datatype justification =
    JInput of string
  | JResolution of int * int * int * int * Term.subst
  | JFactor of int * int * int * Term.subst
  | JSuperposition of {
      fromId : int,
      fromLit : int,
      fromLtr : bool,
      intoId : int,
      intoLit : int,
      pos : Term.pos,
      subst : Term.subst
    }
  | JEqResolution of int * int * Term.subst
  | JEqFactor of int * int * int * Term.subst
  | JDemodulate of int * int * Term.pos * Term.subst
```

Inference justification for one step inside a checkable FOL refutation DAG.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-jinput"></a>`JInput` | `string` | Named input or clausified problem axiom/goal. |
| <a name="con-jresolution"></a>`JResolution` | `int * int * int * int * Term.subst` | Binary resolution on parent IDs, lit indices, MGU. |
| <a name="con-jfactor"></a>`JFactor` | `int * int * int * Term.subst` | Positive/negative factoring of two literals in one clause. |
| <a name="con-jsuperposition"></a>`JSuperposition` | `{ fromId : int, fromLit : int, fromLtr : bool, intoId : int, intoLit : int, pos : Term.pos, subst : Term.subst }` | Ordered paramodulation / superposition of equality into a target literal. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-jsuperposition.fromid"></a>`fromId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-jsuperposition.fromlit"></a>`fromLit` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-jsuperposition.fromltr"></a>`fromLtr` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-jsuperposition.intoid"></a>`intoId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-jsuperposition.intolit"></a>`intoLit` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-jsuperposition.pos"></a>`pos` | `Term.pos` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-jsuperposition.subst"></a>`subst` | `Term.subst` |  |
| <a name="con-jeqresolution"></a>`JEqResolution` | `int * int * Term.subst` | Equality resolution eliminating `s != t` via MGU. |
| <a name="con-jeqfactor"></a>`JEqFactor` | `int * int * int * Term.subst` | Equality factoring on two positive equations. |
| <a name="con-jdemodulate"></a>`JDemodulate` | `int * int * Term.pos * Term.subst` | Equational simplification by a unit equation. |

### <a name="type-proof_step"></a>`proof_step`

```sml
type proof_step = {clause : clause, why : justification}
```

One node in a linearised refutation proof DAG deriving [`clause`](#type-clause).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-proof_step.clause"></a>`clause` | `clause` |  |
| <a name="fld-proof_step.why"></a>`why` | `justification` |  |

### <a name="type-refutation_proof"></a>`refutation_proof`

```sml
type refutation_proof = {
  sign : Signature.t,
  steps : proof_step vector
}
```

Complete refutation proof whose final step derives the empty clause `[]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-refutation_proof.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-refutation_proof.steps"></a>`steps` | `proof_step vector` |  |

### <a name="type-prover_mode"></a>`prover_mode`

```sml
datatype prover_mode =
    PureBinaryResolution
  | OrderedResolution
  | Superposition
```

First-order theorem-proving calculus selection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-purebinaryresolution"></a>`PureBinaryResolution` |  | Textbook equality-free binary resolution + factoring. |
| <a name="con-orderedresolution"></a>`OrderedResolution` |  | Ordered resolution with KBO/LPO literal selection and subsumption. |
| <a name="con-superposition"></a>`Superposition` |  | Full Given-Clause Ordered Resolution + Superposition for equality. |

### <a name="type-prover_budget"></a>`prover_budget`

```sml
type prover_budget = {
  maxGivenClauses : int,
  maxClauses : int,
  maxClauseLiterals : int,
  maxTermNodes : int
}
```

Resource limits guarding the semi-decidable saturation loop.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prover_budget.maxgivenclauses"></a>`maxGivenClauses` | `int` |  |
| <a name="fld-prover_budget.maxclauses"></a>`maxClauses` | `int` |  |
| <a name="fld-prover_budget.maxclauseliterals"></a>`maxClauseLiterals` | `int` |  |
| <a name="fld-prover_budget.maxtermnodes"></a>`maxTermNodes` | `int` |  |

### <a name="type-prove_result"></a>`prove_result`

```sml
datatype prove_result =
    Refuted of refutation_proof
  | Saturated of clause_set
  | BudgetExhausted of {
      processedCount : int,
      reason : string
    }
```

Saturation or refutation verdict returned by [`prove`](#val-prove).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-refuted"></a>`Refuted` | `refutation_proof` | Derived empty clause with checkable proof DAG. |
| <a name="con-saturated"></a>`Saturated` | `clause_set` | Saturated without deriving empty clause (satisfiable). |
| <a name="con-budgetexhausted"></a>`BudgetExhausted` | `{ processedCount : int, reason : string }` | Stopped cleanly upon hitting a resource limit. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-budgetexhausted.processedcount"></a>`processedCount` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-budgetexhausted.reason"></a>`reason` | `string` |  |

### <a name="type-ho_fol_encoding"></a>`ho_fol_encoding`

```sml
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
```

Higher-order symbol encoding connecting [`HoTerm.t`](../../logic-rewrite/sig/HO_TERM.md#type-t) to [`FOL.formula`](#type-formula).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ho_fol_encoding.hosig"></a>`hoSig` | `HoTerm.ho_sig` |  |
| <a name="fld-ho_fol_encoding.propsort"></a>`propSort` | `Signature.sort_id` |  |
| <a name="fld-ho_fol_encoding.topsym"></a>`topSym` | `HoTerm.ho_sym_id` |  |
| <a name="fld-ho_fol_encoding.botsym"></a>`botSym` | `HoTerm.ho_sym_id` |  |
| <a name="fld-ho_fol_encoding.notsym"></a>`notSym` | `HoTerm.ho_sym_id` |  |
| <a name="fld-ho_fol_encoding.andsym"></a>`andSym` | `HoTerm.ho_sym_id` |  |
| <a name="fld-ho_fol_encoding.orsym"></a>`orSym` | `HoTerm.ho_sym_id` |  |
| <a name="fld-ho_fol_encoding.implsym"></a>`implSym` | `HoTerm.ho_sym_id` |  |
| <a name="fld-ho_fol_encoding.iffsym"></a>`iffSym` | `HoTerm.ho_sym_id` |  |
| <a name="fld-ho_fol_encoding.forallsyms"></a>`forallSyms` | `(Signature.sort_id * HoTerm.ho_sym_id) list` |  |
| <a name="fld-ho_fol_encoding.existssyms"></a>`existsSyms` | `(Signature.sort_id * HoTerm.ho_sym_id) list` |  |
| <a name="fld-ho_fol_encoding.eqsyms"></a>`eqSyms` | `(Signature.sort_id * HoTerm.ho_sym_id) list` |  |

### <a name="val-defaultbudget"></a>`defaultBudget`

```sml
val defaultBudget : prover_budget
```

Default FOL prover budget (`2000` given clauses, `20000` kept clauses, `64` literals/clause).

### <a name="val-clausify"></a>`clausify`

```sml
val clausify : Signature.t * formula list -> clause_set
```

`clausify (sig0, formulas)` converts `formulas` via Prenex + Skolemization to a [`clause_set`](#type-clause_set).

**Example** `let val (s, b) = Signature.addSort (Signature.empty, "o") val (s, p) = Signature.addSymbol (s, {name = "p", argSorts = [], resultSort = b, props = [], syntax = NONE}) val cs = clausify (s, [FAtom (Pred (p, [])), FNot (FAtom (Pred (p, [])))]) in length (#clauses cs) = 2 end`

### <a name="val-fromhoterm"></a>`fromHoTerm`

```sml
val fromHoTerm : ho_fol_encoding * HoTerm.t -> formula
```

`fromHoTerm (enc, tm)` converts a quantified [`HoTerm.t`](../../logic-rewrite/sig/HO_TERM.md#type-t) sentence into a [`FOL.formula`](#type-formula).

### <a name="val-tohoterm"></a>`toHoTerm`

```sml
val toHoTerm : ho_fol_encoding * formula -> HoTerm.t
```

`toHoTerm (enc, phi)` converts a [`FOL.formula`](#type-formula) back into a [`HoTerm.t`](../../logic-rewrite/sig/HO_TERM.md#type-t).

### <a name="val-parsetptp"></a>`parseTptp`

```sml
val parseTptp : string -> {
  sign : Signature.t,
  axioms : (string * formula) list,
  conjecture : (string * formula) option
}
```

`parseTptp text` parses a TPTP CNF/FOF problem string into signature, axioms, and negated conjecture.

**Raises** [`Signature.LogicError`](../../logic-rewrite/sig/SIGNATURE.md#exn-logicerror) on syntax error or size limit violation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsetptp.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-parsetptp.axioms"></a>`axioms` | `(string * formula) list` |  |
| <a name="fld-parsetptp.conjecture"></a>`conjecture` | `(string * formula) option` |  |

### <a name="val-totptp"></a>`toTptp`

```sml
val toTptp : {
  sign : Signature.t,
  axioms : (string * formula) list,
  conjecture : (string * formula) option
} -> string
```

`toTptp spec` formats formulas in standard TPTP FOF syntax.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-totptp.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-totptp.axioms"></a>`axioms` | `(string * formula) list` |  |
| <a name="fld-totptp.conjecture"></a>`conjecture` | `(string * formula) option` |  |

### <a name="val-prove"></a>`prove`

```sml
val prove : prover_budget -> {
  mode : prover_mode,
  order : TermOrder.order_spec,
  clauses : clause_set
} -> prove_result
```

`prove bdg spec` runs the selected FOL prover on `#clauses spec` and returns a [`prove_result`](#type-prove_result).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prove.mode"></a>`mode` | `prover_mode` |  |
| <a name="fld-prove.order"></a>`order` | `TermOrder.order_spec` |  |
| <a name="fld-prove.clauses"></a>`clauses` | `clause_set` |  |

### <a name="val-proveentailment"></a>`proveEntailment`

```sml
val proveEntailment : prover_budget -> {
  sign : Signature.t,
  mode : prover_mode,
  order : TermOrder.order_spec,
  axioms : formula list,
  goal : formula
} -> prove_result
```

`proveEntailment bdg spec` clausifies `axioms @ [FNot goal]` and searches for a refutation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-proveentailment.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-proveentailment.mode"></a>`mode` | `prover_mode` |  |
| <a name="fld-proveentailment.order"></a>`order` | `TermOrder.order_spec` |  |
| <a name="fld-proveentailment.axioms"></a>`axioms` | `formula list` |  |
| <a name="fld-proveentailment.goal"></a>`goal` | `formula` |  |

### <a name="val-verifyrefutation"></a>`verifyRefutation`

```sml
val verifyRefutation : clause_set * refutation_proof -> bool
```

`verifyRefutation (inputClauses, pf)` independently checks every inference in `pf` to `[]`.

---

<sub>Generated by runedoc from lib/logic/fol\_sig.sml; do not edit.</sub>
