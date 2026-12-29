# signature REWRITE

[Term rewriting and completion core](../README.md) &rsaquo; Logic and solvers &rsaquo; **REWRITE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/logic/rewrite/rewrite\_sig.sml](../../../../lib/logic/rewrite/rewrite_sig.sml) |

## Synopsis

```sml
signature REWRITE
structure Rewrite :> REWRITE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Rewrite`](../str/Rewrite.md) |  | [lib/logic/rewrite/rewrite.sml](../../../../lib/logic/rewrite/rewrite.sml) |

First-order and AC-modulo term rewriting systems (TRS), verifiable rewrite
proof chains, critical pairs, and Newman local-confluence checks.

## Interface

<pre>
signature REWRITE =
sig
  type <a href="#type-rule">rule</a> = {<a href="#fld-rule.name">name</a> : string, <a href="#fld-rule.lhs">lhs</a> : Term.t, <a href="#fld-rule.rhs">rhs</a> : Term.t}
  type <a href="#type-trs">trs</a> = {<a href="#fld-trs.sign">sign</a> : Signature.t, <a href="#fld-trs.rules">rules</a> : rule list}
  type <a href="#type-rewrite_step">rewrite_step</a> = {
    <a href="#fld-rewrite_step.rulename">ruleName</a> : string,
    <a href="#fld-rewrite_step.pos">pos</a> : Term.pos,
    <a href="#fld-rewrite_step.subst">subst</a> : Term.subst,
    <a href="#fld-rewrite_step.moduloac">moduloAc</a> : bool,
    <a href="#fld-rewrite_step.result">result</a> : Term.t
  }
  type <a href="#type-rewrite_proof">rewrite_proof</a> = {
    <a href="#fld-rewrite_proof.start">start</a> : Term.t,
    <a href="#fld-rewrite_proof.steps">steps</a> : rewrite_step list,
    <a href="#fld-rewrite_proof.finish">finish</a> : Term.t
  }
  datatype <a href="#type-strategy">strategy</a> =
      <a href="#con-innermost">Innermost</a>
    | <a href="#con-outermost">Outermost</a>
  type <a href="#type-critical_pair">critical_pair</a> = {
    <a href="#fld-critical_pair.outerrule">outerRule</a> : string,
    <a href="#fld-critical_pair.innerrule">innerRule</a> : string,
    <a href="#fld-critical_pair.pos">pos</a> : Term.pos,
    <a href="#fld-critical_pair.peak">peak</a> : Term.t,
    <a href="#fld-critical_pair.left">left</a> : Term.t,
    <a href="#fld-critical_pair.right">right</a> : Term.t
  }
  type <a href="#type-rewrite_budget">rewrite_budget</a> = {<a href="#fld-rewrite_budget.maxsteps">maxSteps</a> : int, <a href="#fld-rewrite_budget.maxtermnodes">maxTermNodes</a> : int}
  val <a href="#val-defaultbudget">defaultBudget</a> : rewrite_budget
  val <a href="#val-validatetrs">validateTrs</a> : trs -&gt; unit
  val <a href="#val-step">step</a> : strategy -&gt; trs * Term.t -&gt; rewrite_step option
  val <a href="#val-normalize">normalize</a> : rewrite_budget -&gt; strategy -&gt; trs * Term.t -&gt; rewrite_proof
  val <a href="#val-normalizeac">normalizeAc</a> : rewrite_budget -&gt; trs * Term.t -&gt; rewrite_proof
  val <a href="#val-verifyrewriteproof">verifyRewriteProof</a> : trs * rewrite_proof -&gt; bool
  val <a href="#val-criticalpairs">criticalPairs</a> : trs -&gt; critical_pair list
  val <a href="#val-accriticalpairs">acCriticalPairs</a> : Unify.budget -&gt; trs -&gt; critical_pair list
  val <a href="#val-islocallyconfluent">isLocallyConfluent</a> : rewrite_budget -&gt; trs -&gt; {
    <a href="#fld-islocallyconfluent.joinable">joinable</a> : bool,
    <a href="#fld-islocallyconfluent.unjoined">unjoined</a> : critical_pair list
  }
  val <a href="#val-checkconfluencebynewman">checkConfluenceByNewman</a> : rewrite_budget -&gt; trs * TermOrder.order_spec -&gt; {
    <a href="#fld-checkconfluencebynewman.terminatingunderorder">terminatingUnderOrder</a> : bool,
    <a href="#fld-checkconfluencebynewman.locallyconfluent">locallyConfluent</a> : bool,
    <a href="#fld-checkconfluencebynewman.confluent">confluent</a> : bool
  }
end
</pre>

### <a name="type-rule"></a>`rule`

```sml
type rule = {name : string, lhs : Term.t, rhs : Term.t}
```

Oriented rewrite rule `lhs -> rhs` with display identifier.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rule.name"></a>`name` | `string` |  |
| <a name="fld-rule.lhs"></a>`lhs` | `Term.t` |  |
| <a name="fld-rule.rhs"></a>`rhs` | `Term.t` |  |

### <a name="type-trs"></a>`trs`

```sml
type trs = {sign : Signature.t, rules : rule list}
```

Term rewriting system consisting of a signature and oriented rules.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trs.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-trs.rules"></a>`rules` | `rule list` |  |

### <a name="type-rewrite_step"></a>`rewrite_step`

```sml
type rewrite_step = {
  ruleName : string,
  pos : Term.pos,
  subst : Term.subst,
  moduloAc : bool,
  result : Term.t
}
```

Single reduction step at position `pos` applying `ruleName` under `subst`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rewrite_step.rulename"></a>`ruleName` | `string` |  |
| <a name="fld-rewrite_step.pos"></a>`pos` | `Term.pos` |  |
| <a name="fld-rewrite_step.subst"></a>`subst` | `Term.subst` |  |
| <a name="fld-rewrite_step.moduloac"></a>`moduloAc` | `bool` |  |
| <a name="fld-rewrite_step.result"></a>`result` | `Term.t` |  |

### <a name="type-rewrite_proof"></a>`rewrite_proof`

```sml
type rewrite_proof = {
  start : Term.t,
  steps : rewrite_step list,
  finish : Term.t
}
```

Independently checkable rewrite derivation `start ->* finish`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rewrite_proof.start"></a>`start` | `Term.t` |  |
| <a name="fld-rewrite_proof.steps"></a>`steps` | `rewrite_step list` |  |
| <a name="fld-rewrite_proof.finish"></a>`finish` | `Term.t` |  |

### <a name="type-strategy"></a>`strategy`

```sml
datatype strategy =
    Innermost
  | Outermost
```

Redex selection strategy for deterministic normalization.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-innermost"></a>`Innermost` |  | Leftmost-innermost (call-by-value) reduction. |
| <a name="con-outermost"></a>`Outermost` |  | Leftmost-outermost (call-by-name) reduction. |

### <a name="type-critical_pair"></a>`critical_pair`

```sml
type critical_pair = {
  outerRule : string,
  innerRule : string,
  pos : Term.pos,
  peak : Term.t,
  left : Term.t,
  right : Term.t
}
```

Critical pair `(left, right)` arising from overlapping two rules at `pos`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-critical_pair.outerrule"></a>`outerRule` | `string` |  |
| <a name="fld-critical_pair.innerrule"></a>`innerRule` | `string` |  |
| <a name="fld-critical_pair.pos"></a>`pos` | `Term.pos` |  |
| <a name="fld-critical_pair.peak"></a>`peak` | `Term.t` |  |
| <a name="fld-critical_pair.left"></a>`left` | `Term.t` |  |
| <a name="fld-critical_pair.right"></a>`right` | `Term.t` |  |

### <a name="type-rewrite_budget"></a>`rewrite_budget`

```sml
type rewrite_budget = {maxSteps : int, maxTermNodes : int}
```

Step and term-size budget guarding potentially non-terminating rewrite systems.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rewrite_budget.maxsteps"></a>`maxSteps` | `int` |  |
| <a name="fld-rewrite_budget.maxtermnodes"></a>`maxTermNodes` | `int` |  |

### <a name="val-defaultbudget"></a>`defaultBudget`

```sml
val defaultBudget : rewrite_budget
```

Default rewrite budget (`10000` steps, `50000` term nodes).

### <a name="val-validatetrs"></a>`validateTrs`

```sml
val validateTrs : trs -> unit
```

`validateTrs trs` checks sort consistency and that every RHS variable occurs in its LHS.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) if any rule is ill-sorted, has variable LHS, or introduces extra RHS vars.

### <a name="val-step"></a>`step`

```sml
val step : strategy -> trs * Term.t -> rewrite_step option
```

`step strat (trs, tm)` performs one reduction step on `tm` using `strat`.

### <a name="val-normalize"></a>`normalize`

```sml
val normalize : rewrite_budget -> strategy -> trs * Term.t -> rewrite_proof
```

`normalize bdg strat (trs, tm)` reduces `tm` to normal form and returns a verifiable proof chain.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) if `maxSteps` or `maxTermNodes` is exceeded.

**Example** `let val (s, i) = Signature.addSort (Signature.empty, "i") val x = Term.Var (Term.mkVar ("x", i)) val pf = normalize defaultBudget Innermost ({sign = s, rules = []}, x) in Term.equal (#finish pf, x) end`

### <a name="val-normalizeac"></a>`normalizeAc`

```sml
val normalizeAc : rewrite_budget -> trs * Term.t -> rewrite_proof
```

`normalizeAc bdg (trs, tm)` reduces `tm` to normal form modulo declared C/AC symbols.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) if `maxSteps` or `maxTermNodes` is exceeded.

### <a name="val-verifyrewriteproof"></a>`verifyRewriteProof`

```sml
val verifyRewriteProof : trs * rewrite_proof -> bool
```

`verifyRewriteProof (trs, pf)` independently verifies every reduction step in `pf`.

### <a name="val-criticalpairs"></a>`criticalPairs`

```sml
val criticalPairs : trs -> critical_pair list
```

`criticalPairs trs` computes all nontrivial critical pairs between rules of `trs`.

### <a name="val-accriticalpairs"></a>`acCriticalPairs`

```sml
val acCriticalPairs : Unify.budget -> trs -> critical_pair list
```

`acCriticalPairs bdg trs` computes AC-critical pairs (with extended rules) modulo declared AC symbols.

### <a name="val-islocallyconfluent"></a>`isLocallyConfluent`

```sml
val isLocallyConfluent : rewrite_budget -> trs -> {
  joinable : bool,
  unjoined : critical_pair list
}
```

`isLocallyConfluent bdg trs` tests joinability of all critical pairs of `trs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-islocallyconfluent.joinable"></a>`joinable` | `bool` |  |
| <a name="fld-islocallyconfluent.unjoined"></a>`unjoined` | `critical_pair list` |  |

### <a name="val-checkconfluencebynewman"></a>`checkConfluenceByNewman`

```sml
val checkConfluenceByNewman : rewrite_budget -> trs * TermOrder.order_spec -> {
  terminatingUnderOrder : bool,
  locallyConfluent : bool,
  confluent : bool
}
```

`checkConfluenceByNewman bdg (trs, ord)` verifies termination under `ord` and local confluence.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkconfluencebynewman.terminatingunderorder"></a>`terminatingUnderOrder` | `bool` |  |
| <a name="fld-checkconfluencebynewman.locallyconfluent"></a>`locallyConfluent` | `bool` |  |
| <a name="fld-checkconfluencebynewman.confluent"></a>`confluent` | `bool` |  |

---

<sub>Generated by runedoc from lib/logic/rewrite/rewrite\_sig.sml; do not edit.</sub>
