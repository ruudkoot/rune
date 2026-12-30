# signature COMPLETION

[Term rewriting and completion core](../README.md) &rsaquo; Logic and solvers &rsaquo; **COMPLETION**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/logic/rewrite/completion\_sig.sml](../../../../lib/logic/rewrite/completion_sig.sml) |

## Synopsis

```sml
signature COMPLETION
structure Completion :> COMPLETION
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Completion`](../str/Completion.md) |  | [lib/logic/rewrite/completion.sml](../../../../lib/logic/rewrite/completion.sml) |

Equational completion procedures: Classic Knuth-Bendix (with step-level
abstract KB rules), Huet's (1981) fair inter-reducing completion, Ordered /
Unfailing Completion (Bachmair-Dershowitz-Plaisted), and Peterson-Stickel
AC-Completion, with verifiable equational proof chains.

## Interface

<pre>
signature COMPLETION =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.maxiterations">maxIterations</a> : int,
    <a href="#fld-budget.maxrules">maxRules</a> : int,
    <a href="#fld-budget.maxequations">maxEquations</a> : int,
    <a href="#fld-budget.maxtermnodes">maxTermNodes</a> : int,
    <a href="#fld-budget.rewritesteps">rewriteSteps</a> : int
  }
  datatype <a href="#type-kb_step_kind">kb_step_kind</a> =
      <a href="#con-deduce">Deduce</a>
    | <a href="#con-orient">Orient</a>
    | <a href="#con-delete">Delete</a>
    | <a href="#con-simplify">Simplify</a>
    | <a href="#con-compose">Compose</a>
    | <a href="#con-collapse">Collapse</a>
  type <a href="#type-kb_state">kb_state</a> = {
    <a href="#fld-kb_state.sign">sign</a> : Signature.t,
    <a href="#fld-kb_state.order">order</a> : TermOrder.order_spec,
    <a href="#fld-kb_state.equations">equations</a> : Term.equation list,
    <a href="#fld-kb_state.rules">rules</a> : Rewrite.rule list
  }
  datatype <a href="#type-eq_proof">eq_proof</a> =
      <a href="#con-joinproof">JoinProof</a> of {
        <a href="#fld-joinproof.lhs">lhs</a> : Term.t,
        <a href="#fld-joinproof.rhs">rhs</a> : Term.t,
        <a href="#fld-joinproof.jointerm">joinTerm</a> : Term.t,
        <a href="#fld-joinproof.leftproof">leftProof</a> : Rewrite.rewrite_proof,
        <a href="#fld-joinproof.rightproof">rightProof</a> : Rewrite.rewrite_proof
      }
    | <a href="#con-orderedchain">OrderedChain</a> of {
        <a href="#fld-orderedchain.lhs">lhs</a> : Term.t,
        <a href="#fld-orderedchain.rhs">rhs</a> : Term.t,
        <a href="#fld-orderedchain.steps">steps</a> : (Term.t * string * bool * Term.pos * Term.subst * Term.t) list
      }
  datatype <a href="#type-completion_result">completion_result</a> =
      <a href="#con-convergent">Convergent</a> of {
        <a href="#fld-convergent.rules">rules</a> : Rewrite.rule list,
        <a href="#fld-convergent.unorientable">unorientable</a> : Term.equation list,
        <a href="#fld-convergent.iterations">iterations</a> : int
      }
    | <a href="#con-failedunorientable">FailedUnorientable</a> of {
        <a href="#fld-failedunorientable.equation">equation</a> : Term.equation,
        <a href="#fld-failedunorientable.rules">rules</a> : Rewrite.rule list,
        <a href="#fld-failedunorientable.iterations">iterations</a> : int
      }
    | <a href="#con-budgetexhausted">BudgetExhausted</a> of {
        <a href="#fld-budgetexhausted.rules">rules</a> : Rewrite.rule list,
        <a href="#fld-budgetexhausted.pendingequations">pendingEquations</a> : Term.equation list,
        <a href="#fld-budgetexhausted.iterations">iterations</a> : int,
        <a href="#fld-budgetexhausted.reason">reason</a> : string
      }
  val <a href="#val-defaultbudget">defaultBudget</a> : budget
  val <a href="#val-kbstep">kbStep</a> : kb_state -&gt; (kb_step_kind * kb_state) option
  val <a href="#val-classicknuthbendix">classicKnuthBendix</a> : budget -&gt; Signature.t * TermOrder.order_spec * Term.equation list -&gt; completion_result
  val <a href="#val-huetcompletion">huetCompletion</a> : budget -&gt; Signature.t * TermOrder.order_spec * Term.equation list -&gt; completion_result
  val <a href="#val-orderedcompletion">orderedCompletion</a> : budget -&gt; Signature.t * TermOrder.order_spec * Term.equation list -&gt; completion_result
  val <a href="#val-petersonstickelaccompletion">petersonStickelAcCompletion</a> : budget -&gt; Signature.t * TermOrder.order_spec * Term.equation list -&gt; completion_result
  val <a href="#val-proveequational">proveEquational</a> : budget -&gt; {
    <a href="#fld-proveequational.sign">sign</a> : Signature.t,
    <a href="#fld-proveequational.order">order</a> : TermOrder.order_spec,
    <a href="#fld-proveequational.axioms">axioms</a> : Term.equation list,
    <a href="#fld-proveequational.goal">goal</a> : Term.equation,
    <a href="#fld-proveequational.useordered">useOrdered</a> : bool,
    <a href="#fld-proveequational.moduloac">moduloAc</a> : bool
  } -&gt; eq_proof option
  val <a href="#val-verifyeqproof">verifyEqProof</a> : Signature.t * Rewrite.rule list * Term.equation list * eq_proof -&gt; bool
end
</pre>

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  maxIterations : int,
  maxRules : int,
  maxEquations : int,
  maxTermNodes : int,
  rewriteSteps : int
}
```

Resource bounds preventing runaway completion on non-convergent theories.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.maxiterations"></a>`maxIterations` | `int` |  |
| <a name="fld-budget.maxrules"></a>`maxRules` | `int` |  |
| <a name="fld-budget.maxequations"></a>`maxEquations` | `int` |  |
| <a name="fld-budget.maxtermnodes"></a>`maxTermNodes` | `int` |  |
| <a name="fld-budget.rewritesteps"></a>`rewriteSteps` | `int` |  |

### <a name="type-kb_step_kind"></a>`kb_step_kind`

```sml
datatype kb_step_kind =
    Deduce
  | Orient
  | Delete
  | Simplify
  | Compose
  | Collapse
```

Abstract Knuth-Bendix (1970) / Bachmair-Dershowitz inference step tag.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-deduce"></a>`Deduce` |  | Add critical pair `s = t` from existing rules to equations `E`. |
| <a name="con-orient"></a>`Orient` |  | Orient equation `s = t` into a rule `s -> t` or `t -> s` using `ord`. |
| <a name="con-delete"></a>`Delete` |  | Remove trivial identity `s = s` from `E`. |
| <a name="con-simplify"></a>`Simplify` |  | Normalize an equation in `E` using current rules `R`. |
| <a name="con-compose"></a>`Compose` |  | Normalize a rule's right-hand side using `R`. |
| <a name="con-collapse"></a>`Collapse` |  | Reduce a rule's left-hand side by another rule and move to `E`. |

### <a name="type-kb_state"></a>`kb_state`

```sml
type kb_state = {
  sign : Signature.t,
  order : TermOrder.order_spec,
  equations : Term.equation list,
  rules : Rewrite.rule list
}
```

Explicit intermediate state `(equations, rules)` for step-by-step abstract KB tracing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kb_state.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-kb_state.order"></a>`order` | `TermOrder.order_spec` |  |
| <a name="fld-kb_state.equations"></a>`equations` | `Term.equation list` |  |
| <a name="fld-kb_state.rules"></a>`rules` | `Rewrite.rule list` |  |

### <a name="type-eq_proof"></a>`eq_proof`

```sml
datatype eq_proof =
    JoinProof of {
      lhs : Term.t,
      rhs : Term.t,
      joinTerm : Term.t,
      leftProof : Rewrite.rewrite_proof,
      rightProof : Rewrite.rewrite_proof
    }
  | OrderedChain of {
      lhs : Term.t,
      rhs : Term.t,
      steps : (Term.t * string * bool * Term.pos * Term.subst * Term.t) list
    }
```

Checkable proof of `lhs =_E rhs` via joinable rewrite chains or ordered equational steps.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-joinproof"></a>`JoinProof` | `{ lhs : Term.t, rhs : Term.t, joinTerm : Term.t, leftProof : Rewrite.rewrite_proof, rightProof : Rewrite.rewrite_proof }` | Direct valley proof `lhs ->* joinTerm <-* rhs` under convergent `R`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-joinproof.lhs"></a>`lhs` | `Term.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-joinproof.rhs"></a>`rhs` | `Term.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-joinproof.jointerm"></a>`joinTerm` | `Term.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-joinproof.leftproof"></a>`leftProof` | `Rewrite.rewrite_proof` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-joinproof.rightproof"></a>`rightProof` | `Rewrite.rewrite_proof` |  |
| <a name="con-orderedchain"></a>`OrderedChain` | `{ lhs : Term.t, rhs : Term.t, steps : (Term.t * string * bool * Term.pos * Term.subst * Term.t) list }` | Symmetric chain of rule/equation steps `(from, label, forward, pos, subst, to)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-orderedchain.lhs"></a>`lhs` | `Term.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-orderedchain.rhs"></a>`rhs` | `Term.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-orderedchain.steps"></a>`steps` | `(Term.t * string * bool * Term.pos * Term.subst * Term.t) list` |  |

### <a name="type-completion_result"></a>`completion_result`

```sml
datatype completion_result =
    Convergent of {
      rules : Rewrite.rule list,
      unorientable : Term.equation list,
      iterations : int
    }
  | FailedUnorientable of {
      equation : Term.equation,
      rules : Rewrite.rule list,
      iterations : int
    }
  | BudgetExhausted of {
      rules : Rewrite.rule list,
      pendingEquations : Term.equation list,
      iterations : int,
      reason : string
    }
```

Outcome of Knuth-Bendix, Huet, Ordered, or Peterson-Stickel AC completion.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-convergent"></a>`Convergent` | `{ rules : Rewrite.rule list, unorientable : Term.equation list, iterations : int }` | Saturated convergent (or ground-convergent ordered/AC) system. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-convergent.rules"></a>`rules` | `Rewrite.rule list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-convergent.unorientable"></a>`unorientable` | `Term.equation list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-convergent.iterations"></a>`iterations` | `int` |  |
| <a name="con-failedunorientable"></a>`FailedUnorientable` | `{ equation : Term.equation, rules : Rewrite.rule list, iterations : int }` | Classic KB or Huet encountered an equation unorientable under `ord`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-failedunorientable.equation"></a>`equation` | `Term.equation` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-failedunorientable.rules"></a>`rules` | `Rewrite.rule list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-failedunorientable.iterations"></a>`iterations` | `int` |  |
| <a name="con-budgetexhausted"></a>`BudgetExhausted` | `{ rules : Rewrite.rule list, pendingEquations : Term.equation list, iterations : int, reason : string }` | Stopped cleanly upon reaching a configured resource limit. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-budgetexhausted.rules"></a>`rules` | `Rewrite.rule list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-budgetexhausted.pendingequations"></a>`pendingEquations` | `Term.equation list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-budgetexhausted.iterations"></a>`iterations` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-budgetexhausted.reason"></a>`reason` | `string` |  |

### <a name="val-defaultbudget"></a>`defaultBudget`

```sml
val defaultBudget : budget
```

Default completion budget (`2000` iterations, `256` rules, `1024` equations, `50000` nodes).

### <a name="val-kbstep"></a>`kbStep`

```sml
val kbStep : kb_state -> (kb_step_kind * kb_state) option
```

`kbStep st` executes one abstract Knuth-Bendix inference step, returning `SOME (kind, st')` or `NONE`.

### <a name="val-classicknuthbendix"></a>`classicKnuthBendix`

```sml
val classicKnuthBendix : budget -> Signature.t * TermOrder.order_spec * Term.equation list -> completion_result
```

`classicKnuthBendix bdg (sig0, ord, eqs)` runs classic Knuth-Bendix completion on `eqs`.

**Example** `let val (s, i) = Signature.addSort (Signature.empty, "i") in case classicKnuthBendix defaultBudget (s, TermOrder.defaultKbo s, []) of Convergent {rules, ...} => null rules | _ => false end`

### <a name="val-huetcompletion"></a>`huetCompletion`

```sml
val huetCompletion : budget -> Signature.t * TermOrder.order_spec * Term.equation list -> completion_result
```

`huetCompletion bdg (sig0, ord, eqs)` runs Huet's (1981) fair marked/unmarked completion algorithm.

### <a name="val-orderedcompletion"></a>`orderedCompletion`

```sml
val orderedCompletion : budget -> Signature.t * TermOrder.order_spec * Term.equation list -> completion_result
```

`orderedCompletion bdg (sig0, ord, eqs)` runs Bachmair-Dershowitz-Plaisted unfailing completion.

### <a name="val-petersonstickelaccompletion"></a>`petersonStickelAcCompletion`

```sml
val petersonStickelAcCompletion : budget -> Signature.t * TermOrder.order_spec * Term.equation list -> completion_result
```

`petersonStickelAcCompletion bdg (sig0, ord, eqs)` runs AC-completion modulo declared AC symbols.

### <a name="val-proveequational"></a>`proveEquational`

```sml
val proveEquational : budget -> {
  sign : Signature.t,
  order : TermOrder.order_spec,
  axioms : Term.equation list,
  goal : Term.equation,
  useOrdered : bool,
  moduloAc : bool
} -> eq_proof option
```

`proveEquational bdg spec` attempts to prove `#goal spec` and returns a checkable [`eq_proof`](#type-eq_proof).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-proveequational.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-proveequational.order"></a>`order` | `TermOrder.order_spec` |  |
| <a name="fld-proveequational.axioms"></a>`axioms` | `Term.equation list` |  |
| <a name="fld-proveequational.goal"></a>`goal` | `Term.equation` |  |
| <a name="fld-proveequational.useordered"></a>`useOrdered` | `bool` |  |
| <a name="fld-proveequational.moduloac"></a>`moduloAc` | `bool` |  |

### <a name="val-verifyeqproof"></a>`verifyEqProof`

```sml
val verifyEqProof : Signature.t * Rewrite.rule list * Term.equation list * eq_proof -> bool
```

`verifyEqProof (sig0, rules, unorientable, pf)` independently checks `pf` against the system.

---

<sub>Generated by runedoc from lib/logic/rewrite/completion\_sig.sml; do not edit.</sub>
