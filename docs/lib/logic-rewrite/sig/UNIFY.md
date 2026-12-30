# signature UNIFY

[Term rewriting and completion core](../README.md) &rsaquo; Logic and solvers &rsaquo; **UNIFY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/logic/rewrite/unify\_sig.sml](../../../../lib/logic/rewrite/unify_sig.sml) |

## Synopsis

```sml
signature UNIFY
structure Unify :> UNIFY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Unify`](../str/Unify.md) |  | [lib/logic/rewrite/unify.sml](../../../../lib/logic/rewrite/unify.sml) |

Syntactic unification, matching, Plotkin anti-unification, E-unification
modulo C, AC, AC1, and Boolean rings (Baader-Schulz combination), E-matching,
and Miller L\_lambda higher-order pattern unification.

## Interface

<pre>
signature UNIFY =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.maxunifiers">maxUnifiers</a> : int,
    <a href="#fld-budget.maxsteps">maxSteps</a> : int,
    <a href="#fld-budget.maxdiophantinebasis">maxDiophantineBasis</a> : int,
    <a href="#fld-budget.maxtermnodes">maxTermNodes</a> : int
  }
  datatype <a href="#type-eq_theory">eq_theory</a> =
      <a href="#con-emptytheory">EmptyTheory</a>
    | <a href="#con-theoryc">TheoryC</a>
    | <a href="#con-theoryac">TheoryAc</a>
    | <a href="#con-theoryac1">TheoryAc1</a>
    | <a href="#con-theorybooleanring">TheoryBooleanRing</a> of {
        <a href="#fld-theorybooleanring.xorsym">xorSym</a> : Signature.symbol_id,
        <a href="#fld-theorybooleanring.andsym">andSym</a> : Signature.symbol_id,
        <a href="#fld-theorybooleanring.zerosym">zeroSym</a> : Signature.symbol_id,
        <a href="#fld-theorybooleanring.onesym">oneSym</a> : Signature.symbol_id
      }
    | <a href="#con-combinedtheory">CombinedTheory</a> of eq_theory list
  datatype <a href="#type-e_result">e_result</a> =
      <a href="#con-unifiers">Unifiers</a> of {<a href="#fld-unifiers.unifiers">unifiers</a> : Term.subst list, <a href="#fld-unifiers.truncated">truncated</a> : bool}
    | <a href="#con-notunifiable">NotUnifiable</a>
  datatype <a href="#type-ho_result">ho_result</a> =
      <a href="#con-hounifiable">HoUnifiable</a> of {
        <a href="#fld-hounifiable.subst">subst</a> : HoTerm.meta_subst,
        <a href="#fld-hounifiable.residualflexflex">residualFlexFlex</a> : (HoTerm.t * HoTerm.t) list
      }
    | <a href="#con-honotunifiable">HoNotUnifiable</a>
  val <a href="#val-defaultbudget">defaultBudget</a> : budget
  val <a href="#val-unify">unify</a> : Signature.t * Term.t * Term.t -&gt; Term.subst option
  val <a href="#val-unifylist">unifyList</a> : Signature.t * Term.equation list -&gt; Term.subst option
  val <a href="#val-matchterm">matchTerm</a> : Signature.t * Term.t * Term.t -&gt; Term.subst option
  val <a href="#val-antiunify">antiUnify</a> : Signature.t * Term.t * Term.t -&gt; Term.t * Term.subst * Term.subst
  val <a href="#val-unifymodulo">unifyModulo</a> : budget -&gt; Signature.t * eq_theory * Term.equation list -&gt; e_result
  val <a href="#val-unifyc">unifyC</a> : budget -&gt; Signature.t * Term.t * Term.t -&gt; e_result
  val <a href="#val-unifyac">unifyAc</a> : budget -&gt; Signature.t * Term.t * Term.t -&gt; e_result
  val <a href="#val-unifyac1">unifyAc1</a> : budget -&gt; Signature.t * Term.t * Term.t -&gt; e_result
  val <a href="#val-unifybooleanring">unifyBooleanRing</a> : {
    <a href="#fld-unifybooleanring.xorsym">xorSym</a> : Signature.symbol_id,
    <a href="#fld-unifybooleanring.andsym">andSym</a> : Signature.symbol_id,
    <a href="#fld-unifybooleanring.zerosym">zeroSym</a> : Signature.symbol_id,
    <a href="#fld-unifybooleanring.onesym">oneSym</a> : Signature.symbol_id
  } -&gt; Signature.t * Term.t * Term.t -&gt; Term.subst option
  val <a href="#val-matchmodulo">matchModulo</a> : budget -&gt; Signature.t * eq_theory * Term.t * Term.t -&gt; e_result
  val <a href="#val-unifyhopattern">unifyHoPattern</a> : HoTerm.ho_sig * (HoTerm.t * HoTerm.t) list -&gt; ho_result
  val <a href="#val-verifysyntacticunifier">verifySyntacticUnifier</a> : Signature.t * Term.equation list * Term.subst -&gt; bool
  val <a href="#val-verifyeunifier">verifyEUnifier</a> : Signature.t * eq_theory * Term.equation list * Term.subst -&gt; bool
  val <a href="#val-verifyhounifier">verifyHoUnifier</a> : HoTerm.ho_sig * (HoTerm.t * HoTerm.t) list * HoTerm.meta_subst -&gt; bool
end
</pre>

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  maxUnifiers : int,
  maxSteps : int,
  maxDiophantineBasis : int,
  maxTermNodes : int
}
```

Resource budget preventing combinatorial explosion in finitary E-unification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.maxunifiers"></a>`maxUnifiers` | `int` |  |
| <a name="fld-budget.maxsteps"></a>`maxSteps` | `int` |  |
| <a name="fld-budget.maxdiophantinebasis"></a>`maxDiophantineBasis` | `int` |  |
| <a name="fld-budget.maxtermnodes"></a>`maxTermNodes` | `int` |  |

### <a name="type-eq_theory"></a>`eq_theory`

```sml
datatype eq_theory =
    EmptyTheory
  | TheoryC
  | TheoryAc
  | TheoryAc1
  | TheoryBooleanRing of {
      xorSym : Signature.symbol_id,
      andSym : Signature.symbol_id,
      zeroSym : Signature.symbol_id,
      oneSym : Signature.symbol_id
    }
  | CombinedTheory of eq_theory list
```

Equational theory selection for E-unification and E-matching.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-emptytheory"></a>`EmptyTheory` |  | Pure syntactic Robinson / Martelli-Montanari unification. |
| <a name="con-theoryc"></a>`TheoryC` |  | Commutative symbols declared in the signature. |
| <a name="con-theoryac"></a>`TheoryAc` |  | Associative-Commutative symbols declared in the signature. |
| <a name="con-theoryac1"></a>`TheoryAc1` |  | AC symbols plus declared `Identity` constants. |
| <a name="con-theorybooleanring"></a>`TheoryBooleanRing` | `{ xorSym : Signature.symbol_id, andSym : Signature.symbol_id, zeroSym : Signature.symbol_id, oneSym : Signature.symbol_id }` | Unitary Boolean ring unification (SVE / Lowenheim on Zhegalkin ANF). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-theorybooleanring.xorsym"></a>`xorSym` | `Signature.symbol_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-theorybooleanring.andsym"></a>`andSym` | `Signature.symbol_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-theorybooleanring.zerosym"></a>`zeroSym` | `Signature.symbol_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-theorybooleanring.onesym"></a>`oneSym` | `Signature.symbol_id` |  |
| <a name="con-combinedtheory"></a>`CombinedTheory` | `eq_theory list` | Baader-Schulz combination of disjoint theories + free symbols. |

### <a name="type-e_result"></a>`e_result`

```sml
datatype e_result =
    Unifiers of {unifiers : Term.subst list, truncated : bool}
  | NotUnifiable
```

Outcome of finitary E-unification returning a complete (or budget-truncated) set of unifiers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unifiers"></a>`Unifiers` | `{unifiers : Term.subst list, truncated : bool}` | Minimal complete set of E-unifiers. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unifiers.unifiers"></a>`unifiers` | `Term.subst list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-unifiers.truncated"></a>`truncated` | `bool` |  |
| <a name="con-notunifiable"></a>`NotUnifiable` |  | No E-unifier exists. |

### <a name="type-ho_result"></a>`ho_result`

```sml
datatype ho_result =
    HoUnifiable of {
      subst : HoTerm.meta_subst,
      residualFlexFlex : (HoTerm.t * HoTerm.t) list
    }
  | HoNotUnifiable
```

Outcome of Miller L\_lambda higher-order pattern unification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hounifiable"></a>`HoUnifiable` | `{ subst : HoTerm.meta_subst, residualFlexFlex : (HoTerm.t * HoTerm.t) list }` | Single pattern MGU plus any deferred non-pattern flex-flex pairs. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hounifiable.subst"></a>`subst` | `HoTerm.meta_subst` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hounifiable.residualflexflex"></a>`residualFlexFlex` | `(HoTerm.t * HoTerm.t) list` |  |
| <a name="con-honotunifiable"></a>`HoNotUnifiable` |  | Rigid-rigid clash or occurs-check failure. |

### <a name="val-defaultbudget"></a>`defaultBudget`

```sml
val defaultBudget : budget
```

Default E-unification budget (`1024` unifiers, `200000` steps, `4096` Diophantine basis vectors).

### <a name="val-unify"></a>`unify`

```sml
val unify : Signature.t * Term.t * Term.t -> Term.subst option
```

`unify (sig0, s, t)` computes the syntactic MGU of `s` and `t` with occurs and sort checks.

**Example** `let val (s, i) = Signature.addSort (Signature.empty, "i") val x = Term.Var (Term.mkVar ("x", i)) in Option.isSome (unify (s, x, x)) end`

### <a name="val-unifylist"></a>`unifyList`

```sml
val unifyList : Signature.t * Term.equation list -> Term.subst option
```

`unifyList (sig0, eqs)` computes the simultaneous syntactic MGU of all pairs in `eqs`.

### <a name="val-matchterm"></a>`matchTerm`

```sml
val matchTerm : Signature.t * Term.t * Term.t -> Term.subst option
```

`matchTerm (sig0, pattern, target)` finds `sigma` such that `applySubst (sigma, pattern) = target`.

### <a name="val-antiunify"></a>`antiUnify`

```sml
val antiUnify : Signature.t * Term.t * Term.t -> Term.t * Term.subst * Term.subst
```

`antiUnify (sig0, s, t)` computes Plotkin's least general generalization `(lgg, subS, subT)`.

### <a name="val-unifymodulo"></a>`unifyModulo`

```sml
val unifyModulo : budget -> Signature.t * eq_theory * Term.equation list -> e_result
```

`unifyModulo bdg (sig0, theory, eqs)` solves `eqs` modulo `theory` via Baader-Schulz combination.

### <a name="val-unifyc"></a>`unifyC`

```sml
val unifyC : budget -> Signature.t * Term.t * Term.t -> e_result
```

`unifyC bdg (sig0, s, t)` computes a minimal complete set of C-unifiers of `s` and `t`.

### <a name="val-unifyac"></a>`unifyAc`

```sml
val unifyAc : budget -> Signature.t * Term.t * Term.t -> e_result
```

`unifyAc bdg (sig0, s, t)` computes a minimal complete set of AC-unifiers of `s` and `t`.

### <a name="val-unifyac1"></a>`unifyAc1`

```sml
val unifyAc1 : budget -> Signature.t * Term.t * Term.t -> e_result
```

`unifyAc1 bdg (sig0, s, t)` computes a minimal complete set of AC1-unifiers of `s` and `t`.

### <a name="val-unifybooleanring"></a>`unifyBooleanRing`

```sml
val unifyBooleanRing : {
  xorSym : Signature.symbol_id,
  andSym : Signature.symbol_id,
  zeroSym : Signature.symbol_id,
  oneSym : Signature.symbol_id
} -> Signature.t * Term.t * Term.t -> Term.subst option
```

`unifyBooleanRing spec (sig0, s, t)` computes the unitary MGU modulo Boolean ring axioms via SVE.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unifybooleanring.xorsym"></a>`xorSym` | `Signature.symbol_id` |  |
| <a name="fld-unifybooleanring.andsym"></a>`andSym` | `Signature.symbol_id` |  |
| <a name="fld-unifybooleanring.zerosym"></a>`zeroSym` | `Signature.symbol_id` |  |
| <a name="fld-unifybooleanring.onesym"></a>`oneSym` | `Signature.symbol_id` |  |

### <a name="val-matchmodulo"></a>`matchModulo`

```sml
val matchModulo : budget -> Signature.t * eq_theory * Term.t * Term.t -> e_result
```

`matchModulo bdg (sig0, theory, pattern, target)` enumerates E-matchers of `pattern` to `target`.

### <a name="val-unifyhopattern"></a>`unifyHoPattern`

```sml
val unifyHoPattern : HoTerm.ho_sig * (HoTerm.t * HoTerm.t) list -> ho_result
```

`unifyHoPattern (hs, eqs)` solves higher-order equations via Miller L\_lambda pattern unification.

### <a name="val-verifysyntacticunifier"></a>`verifySyntacticUnifier`

```sml
val verifySyntacticUnifier : Signature.t * Term.equation list * Term.subst -> bool
```

`verifySyntacticUnifier (sig0, eqs, sub)` checks that `sub` syntactically unifies every pair in `eqs`.

### <a name="val-verifyeunifier"></a>`verifyEUnifier`

```sml
val verifyEUnifier : Signature.t * eq_theory * Term.equation list * Term.subst -> bool
```

`verifyEUnifier (sig0, theory, eqs, sub)` checks that `sub` equates every pair in `eqs` modulo `theory`.

### <a name="val-verifyhounifier"></a>`verifyHoUnifier`

```sml
val verifyHoUnifier : HoTerm.ho_sig * (HoTerm.t * HoTerm.t) list * HoTerm.meta_subst -> bool
```

`verifyHoUnifier (hs, eqs, sub)` checks beta-eta equality of every pair in `eqs` under `sub`.

---

<sub>Generated by runedoc from lib/logic/rewrite/unify\_sig.sml; do not edit.</sub>
