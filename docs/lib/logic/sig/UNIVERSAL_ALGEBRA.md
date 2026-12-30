# signature UNIVERSAL_ALGEBRA

[Logic, universal algebra, term rewriting, and unification](../README.md) &rsaquo; Logic and solvers &rsaquo; **UNIVERSAL_ALGEBRA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/logic/universal\_algebra\_sig.sml](../../../../lib/logic/universal_algebra_sig.sml) |

## Synopsis

```sml
signature UNIVERSAL_ALGEBRA
structure UniversalAlgebra :> UNIVERSAL_ALGEBRA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`UniversalAlgebra`](../str/UniversalAlgebra.md) |  | [lib/logic/universal\_algebra.sml](../../../../lib/logic/universal_algebra.sml) |

Many-sorted Sigma-algebras, homomorphic term evaluation, finite countermodel
checking and search, explainable congruence closure, and verifiable Birkhoff
equational proof trees.

## Interface

<pre>
signature UNIVERSAL_ALGEBRA =
sig
  type <a href="#type-finite_algebra">finite_algebra</a>
  type <a href="#type-env">env</a> = (Term.var * int) list
  type <a href="#type-counterexample">counterexample</a> = {
    <a href="#fld-counterexample.algebra">algebra</a> : finite_algebra,
    <a href="#fld-counterexample.assignment">assignment</a> : env,
    <a href="#fld-counterexample.lhsvalue">lhsValue</a> : int,
    <a href="#fld-counterexample.rhsvalue">rhsValue</a> : int
  }
  type <a href="#type-cc_state">cc_state</a>
  datatype <a href="#type-cc_proof">cc_proof</a> =
      <a href="#con-ccrefl">CcRefl</a> of Term.t
    | <a href="#con-ccinput">CcInput</a> of int * Term.t * Term.t
    | <a href="#con-ccsym">CcSym</a> of cc_proof
    | <a href="#con-cctrans">CcTrans</a> of cc_proof * cc_proof
    | <a href="#con-cccong">CcCong</a> of Signature.symbol_id * cc_proof list
  datatype <a href="#type-birkhoff_proof">birkhoff_proof</a> =
      <a href="#con-brefl">BRefl</a> of Term.t
    | <a href="#con-bsym">BSym</a> of birkhoff_proof
    | <a href="#con-btrans">BTrans</a> of birkhoff_proof * birkhoff_proof
    | <a href="#con-bcong">BCong</a> of Signature.symbol_id * birkhoff_proof list
    | <a href="#con-bsubst">BSubst</a> of Term.subst * birkhoff_proof
    | <a href="#con-baxiom">BAxiom</a> of string * Term.equation
  val <a href="#val-maxfiniteassignments">maxFiniteAssignments</a> : int
  val <a href="#val-makefinitealgebra">makeFiniteAlgebra</a> : {
    <a href="#fld-makefinitealgebra.name">name</a> : string,
    <a href="#fld-makefinitealgebra.sign">sign</a> : Signature.t,
    <a href="#fld-makefinitealgebra.carriers">carriers</a> : (Signature.sort_id * string vector) list,
    <a href="#fld-makefinitealgebra.operations">operations</a> : (Signature.symbol_id * (int list -&gt; int)) list
  } -&gt; finite_algebra
  val <a href="#val-algebraname">algebraName</a> : finite_algebra -&gt; string
  val <a href="#val-carriersize">carrierSize</a> : finite_algebra * Signature.sort_id -&gt; int
  val <a href="#val-elementname">elementName</a> : finite_algebra * Signature.sort_id * int -&gt; string
  val <a href="#val-evalterm">evalTerm</a> : finite_algebra * env * Term.t -&gt; int
  val <a href="#val-checkequationfinite">checkEquationFinite</a> : finite_algebra * Term.equation -&gt; counterexample option
  val <a href="#val-findcountermodel">findCountermodel</a> : {
    <a href="#fld-findcountermodel.sign">sign</a> : Signature.t,
    <a href="#fld-findcountermodel.axioms">axioms</a> : Term.equation list,
    <a href="#fld-findcountermodel.goal">goal</a> : Term.equation,
    <a href="#fld-findcountermodel.maxdomainsize">maxDomainSize</a> : int,
    <a href="#fld-findcountermodel.maxstates">maxStates</a> : int
  } -&gt; counterexample option
  val <a href="#val-ccempty">ccEmpty</a> : Signature.t -&gt; cc_state
  val <a href="#val-ccassert">ccAssert</a> : cc_state * Term.t * Term.t -&gt; cc_state
  val <a href="#val-ccareequal">ccAreEqual</a> : cc_state * Term.t * Term.t -&gt; bool
  val <a href="#val-ccexplain">ccExplain</a> : cc_state * Term.t * Term.t -&gt; cc_proof option
  val <a href="#val-verifyccproof">verifyCcProof</a> : Signature.t * Term.equation vector * cc_proof -&gt; Term.equation
  val <a href="#val-verifybirkhoffproof">verifyBirkhoffProof</a> : Signature.t * (string * Term.equation) list * birkhoff_proof -&gt; Term.equation
end
</pre>

### <a name="type-finite_algebra"></a>`finite_algebra`

```sml
type finite_algebra
```

A finite many-sorted Sigma-algebra with carrier elements `0 .. size(s)-1` per sort.

### <a name="type-env"></a>`env`

```sml
type env = (Term.var * int) list
```

Valuation mapping first-order variables to carrier indices of their sort.

### <a name="type-counterexample"></a>`counterexample`

```sml
type counterexample = {
  algebra : finite_algebra,
  assignment : env,
  lhsValue : int,
  rhsValue : int
}
```

Counterexample valuation refuting an equation on a [`finite_algebra`](#type-finite_algebra).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-counterexample.algebra"></a>`algebra` | `finite_algebra` |  |
| <a name="fld-counterexample.assignment"></a>`assignment` | `env` |  |
| <a name="fld-counterexample.lhsvalue"></a>`lhsValue` | `int` |  |
| <a name="fld-counterexample.rhsvalue"></a>`rhsValue` | `int` |  |

### <a name="type-cc_state"></a>`cc_state`

```sml
type cc_state
```

Immutable ground congruence-closure state supporting explainable equality proofs.

### <a name="type-cc_proof"></a>`cc_proof`

```sml
datatype cc_proof =
    CcRefl of Term.t
  | CcInput of int * Term.t * Term.t
  | CcSym of cc_proof
  | CcTrans of cc_proof * cc_proof
  | CcCong of Signature.symbol_id * cc_proof list
```

Proof tree for ground equality derived by congruence closure.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ccrefl"></a>`CcRefl` | `Term.t` | Reflexivity `t = t`. |
| <a name="con-ccinput"></a>`CcInput` | `int * Term.t * Term.t` | Asserted ground equation `#idx: a = b`. |
| <a name="con-ccsym"></a>`CcSym` | `cc_proof` | Symmetry `b = a` from `a = b`. |
| <a name="con-cctrans"></a>`CcTrans` | `cc_proof * cc_proof` | Transitivity `a = c` from `a = b` and `b = c`. |
| <a name="con-cccong"></a>`CcCong` | `Signature.symbol_id * cc_proof list` | Congruence `f(a1..an) = f(b1..bn)`. |

### <a name="type-birkhoff_proof"></a>`birkhoff_proof`

```sml
datatype birkhoff_proof =
    BRefl of Term.t
  | BSym of birkhoff_proof
  | BTrans of birkhoff_proof * birkhoff_proof
  | BCong of Signature.symbol_id * birkhoff_proof list
  | BSubst of Term.subst * birkhoff_proof
  | BAxiom of string * Term.equation
```

Explicit Birkhoff (1935) equational deduction proof tree over named axioms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-brefl"></a>`BRefl` | `Term.t` | Reflexivity `t = t`. |
| <a name="con-bsym"></a>`BSym` | `birkhoff_proof` | Symmetry `t = s` from `s = t`. |
| <a name="con-btrans"></a>`BTrans` | `birkhoff_proof * birkhoff_proof` | Transitivity `s = u` from `s = t`, `t = u`. |
| <a name="con-bcong"></a>`BCong` | `Signature.symbol_id * birkhoff_proof list` | Congruence `f(s1..sn) = f(t1..tn)`. |
| <a name="con-bsubst"></a>`BSubst` | `Term.subst * birkhoff_proof` | Substitution instance `sigma(s) = sigma(t)`. |
| <a name="con-baxiom"></a>`BAxiom` | `string * Term.equation` | Named equational axiom from the axiom set. |

### <a name="val-maxfiniteassignments"></a>`maxFiniteAssignments`

```sml
val maxFiniteAssignments : int
```

Maximum total variable-assignment tuples checked in one finite evaluation (`500000`).

### <a name="val-makefinitealgebra"></a>`makeFiniteAlgebra`

```sml
val makeFiniteAlgebra : {
  name : string,
  sign : Signature.t,
  carriers : (Signature.sort_id * string vector) list,
  operations : (Signature.symbol_id * (int list -> int)) list
} -> finite_algebra
```

`makeFiniteAlgebra spec` builds a validated finite many-sorted Sigma-algebra.

**Raises** [`Signature.LogicError`](../../logic-rewrite/sig/SIGNATURE.md#exn-logicerror) if any sort carrier is empty or any operation table has wrong shape.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makefinitealgebra.name"></a>`name` | `string` |  |
| <a name="fld-makefinitealgebra.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-makefinitealgebra.carriers"></a>`carriers` | `(Signature.sort_id * string vector) list` |  |
| <a name="fld-makefinitealgebra.operations"></a>`operations` | `(Signature.symbol_id * (int list -> int)) list` |  |

### <a name="val-algebraname"></a>`algebraName`

```sml
val algebraName : finite_algebra -> string
```

`algebraName alg` returns the display name of `alg`.

### <a name="val-carriersize"></a>`carrierSize`

```sml
val carrierSize : finite_algebra * Signature.sort_id -> int
```

`carrierSize (alg, sort)` returns the finite carrier cardinality of `sort` in `alg`.

### <a name="val-elementname"></a>`elementName`

```sml
val elementName : finite_algebra * Signature.sort_id * int -> string
```

`elementName (alg, sort, elem)` returns the printable name of carrier element `elem`.

### <a name="val-evalterm"></a>`evalTerm`

```sml
val evalTerm : finite_algebra * env * Term.t -> int
```

`evalTerm (alg, env, tm)` evaluates `tm` homomorphically in `alg` under `env`.

**Raises** [`Signature.LogicError`](../../logic-rewrite/sig/SIGNATURE.md#exn-logicerror) on unbound variable, out-of-range element, or ill-sorted term.

### <a name="val-checkequationfinite"></a>`checkEquationFinite`

```sml
val checkEquationFinite : finite_algebra * Term.equation -> counterexample option
```

`checkEquationFinite (alg, eq)` checks whether `eq` holds universally in `alg`.

Returns `NONE` if valid in `alg`, or `SOME counterexample` otherwise.

### <a name="val-findcountermodel"></a>`findCountermodel`

```sml
val findCountermodel : {
  sign : Signature.t,
  axioms : Term.equation list,
  goal : Term.equation,
  maxDomainSize : int,
  maxStates : int
} -> counterexample option
```

`findCountermodel spec` searches finite algebras up to `#maxDomainSize spec` refuting `#goal spec`.

Finds a finite model satisfying all `#axioms spec` while falsifying `#goal spec`, within `#maxStates spec`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findcountermodel.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-findcountermodel.axioms"></a>`axioms` | `Term.equation list` |  |
| <a name="fld-findcountermodel.goal"></a>`goal` | `Term.equation` |  |
| <a name="fld-findcountermodel.maxdomainsize"></a>`maxDomainSize` | `int` |  |
| <a name="fld-findcountermodel.maxstates"></a>`maxStates` | `int` |  |

### <a name="val-ccempty"></a>`ccEmpty`

```sml
val ccEmpty : Signature.t -> cc_state
```

`ccEmpty sig0` creates an empty congruence-closure state over `sig0`.

### <a name="val-ccassert"></a>`ccAssert`

```sml
val ccAssert : cc_state * Term.t * Term.t -> cc_state
```

`ccAssert (st, a, b)` asserts ground equation `a = b` and propagates congruences.

**Raises** [`Signature.LogicError`](../../logic-rewrite/sig/SIGNATURE.md#exn-logicerror) if `a` and `b` are non-ground or have mismatched sorts.

### <a name="val-ccareequal"></a>`ccAreEqual`

```sml
val ccAreEqual : cc_state * Term.t * Term.t -> bool
```

`ccAreEqual (st, a, b)` tests whether `a = b` follows from asserted ground equations.

**Example** `let val (s, i) = Signature.addSort (Signature.empty, "i") val (s, a) = Signature.addSymbol (s, {name = "a", argSorts = [], resultSort = i, props = [], syntax = NONE}) val (s, b) = Signature.addSymbol (s, {name = "b", argSorts = [], resultSort = i, props = [], syntax = NONE}) val st = ccAssert (ccEmpty s, Term.mkConst a, Term.mkConst b) in ccAreEqual (st, Term.mkConst b, Term.mkConst a) end`

### <a name="val-ccexplain"></a>`ccExplain`

```sml
val ccExplain : cc_state * Term.t * Term.t -> cc_proof option
```

`ccExplain (st, a, b)` returns `SOME proof` justifying `a = b` in `st`, or `NONE`.

### <a name="val-verifyccproof"></a>`verifyCcProof`

```sml
val verifyCcProof : Signature.t * Term.equation vector * cc_proof -> Term.equation
```

`verifyCcProof (sig0, inputs, pf)` independently checks `pf` and returns its proved `(lhs, rhs)`.

**Raises** [`Signature.LogicError`](../../logic-rewrite/sig/SIGNATURE.md#exn-logicerror) if any inference step in `pf` is invalid.

### <a name="val-verifybirkhoffproof"></a>`verifyBirkhoffProof`

```sml
val verifyBirkhoffProof : Signature.t * (string * Term.equation) list * birkhoff_proof -> Term.equation
```

`verifyBirkhoffProof (sig0, axioms, pf)` checks `pf` against named `axioms` and returns `(lhs, rhs)`.

**Raises** [`Signature.LogicError`](../../logic-rewrite/sig/SIGNATURE.md#exn-logicerror) if any Birkhoff rule application is ill-sorted or invalid.

---

<sub>Generated by runedoc from lib/logic/universal\_algebra\_sig.sml; do not edit.</sub>
