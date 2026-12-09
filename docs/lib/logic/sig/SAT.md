# signature SAT

[Logic, universal algebra, term rewriting, unification, and Groebner bases](../README.md) &rsaquo; Logic &rsaquo; **SAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/logic/sat\_sig.sml](../../../../lib/logic/sat_sig.sml) |

## Synopsis

```sml
signature SAT
structure Sat :> SAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Sat`](../str/Sat.md) |  | [lib/logic/sat.sml](../../../../lib/logic/sat.sml) |

Efficient propositional logic representations and solvers: Tseitin and
standard CNF, DIMACS codec, classic DPLL, production CDCL (2-watched
literals, 1-UIP, VSIDS, RUP proofs), and canonical hash-consed ROBDDs.

## Interface

<pre>
signature SAT =
sig
  type <a href="#type-lit">lit</a> = int
  type <a href="#type-clause">clause</a> = lit vector
  type <a href="#type-cnf">cnf</a> = {<a href="#fld-cnf.numvars">numVars</a> : int, <a href="#fld-cnf.clauses">clauses</a> : clause vector}
  type <a href="#type-model">model</a> = (int * bool) list
  type <a href="#type-rup_proof">rup_proof</a> = {<a href="#fld-rup_proof.lemmas">lemmas</a> : clause list}
  datatype <a href="#type-dpll_proof">dpll_proof</a> =
      <a href="#con-dpllconflict">DpllConflict</a> of int
    | <a href="#con-dpllunit">DpllUnit</a> of lit * int * dpll_proof
    | <a href="#con-dpllsplit">DpllSplit</a> of int * dpll_proof * dpll_proof
  type <a href="#type-solver_budget">solver_budget</a> = {<a href="#fld-solver_budget.maxconflicts">maxConflicts</a> : int, <a href="#fld-solver_budget.maxdecisions">maxDecisions</a> : int}
  datatype <a href="#type-cdcl_result">cdcl_result</a> =
      <a href="#con-cdclsat">CdclSat</a> of model
    | <a href="#con-cdclunsat">CdclUnsat</a> of rup_proof
    | <a href="#con-cdclunknown">CdclUnknown</a> of string
  datatype <a href="#type-dpll_result">dpll_result</a> =
      <a href="#con-dpllsat">DpllSat</a> of model
    | <a href="#con-dpllunsat">DpllUnsat</a> of dpll_proof
    | <a href="#con-dpllunknown">DpllUnknown</a> of string
  type <a href="#type-bdd_mgr">bdd_mgr</a>
  eqtype <a href="#type-bdd_node">bdd_node</a>
  datatype <a href="#type-bdd_op">bdd_op</a> =
      <a href="#con-bddand">BddAnd</a>
    | <a href="#con-bddor">BddOr</a>
    | <a href="#con-bddxor">BddXor</a>
    | <a href="#con-bddimpl">BddImpl</a>
    | <a href="#con-bddiff">BddIff</a>
  type <a href="#type-prop_encoding">prop_encoding</a> = {
    <a href="#fld-prop_encoding.sign">sign</a> : Signature.t,
    <a href="#fld-prop_encoding.propsort">propSort</a> : Signature.sort_id,
    <a href="#fld-prop_encoding.topsym">topSym</a> : Signature.symbol_id option,
    <a href="#fld-prop_encoding.botsym">botSym</a> : Signature.symbol_id option,
    <a href="#fld-prop_encoding.notsym">notSym</a> : Signature.symbol_id,
    <a href="#fld-prop_encoding.andsym">andSym</a> : Signature.symbol_id,
    <a href="#fld-prop_encoding.orsym">orSym</a> : Signature.symbol_id,
    <a href="#fld-prop_encoding.xorsym">xorSym</a> : Signature.symbol_id option,
    <a href="#fld-prop_encoding.implsym">implSym</a> : Signature.symbol_id option,
    <a href="#fld-prop_encoding.iffsym">iffSym</a> : Signature.symbol_id option
  }
  val <a href="#val-defaultbudget">defaultBudget</a> : solver_budget
  val <a href="#val-maxdimacsclauses">maxDimacsClauses</a> : int
  val <a href="#val-validatecnf">validateCnf</a> : cnf -&gt; unit
  val <a href="#val-parsedimacs">parseDimacs</a> : string -&gt; cnf
  val <a href="#val-todimacs">toDimacs</a> : cnf -&gt; string
  val <a href="#val-tseitinfromterm">tseitinFromTerm</a> : prop_encoding * Term.t -&gt; cnf * (Term.var * int) list
  val <a href="#val-cnftoterm">cnfToTerm</a> : prop_encoding * (int * Term.var) list * cnf -&gt; Term.t
  val <a href="#val-solvedpll">solveDpll</a> : solver_budget -&gt; cnf -&gt; dpll_result
  val <a href="#val-solvecdcl">solveCdcl</a> : solver_budget -&gt; cnf -&gt; cdcl_result
  val <a href="#val-verifymodel">verifyModel</a> : cnf * model -&gt; bool
  val <a href="#val-verifyrupproof">verifyRupProof</a> : cnf * rup_proof -&gt; bool
  val <a href="#val-verifydpllproof">verifyDpllProof</a> : cnf * dpll_proof -&gt; bool
  val <a href="#val-newbddmgr">newBddMgr</a> : {<a href="#fld-newbddmgr.maxnodes">maxNodes</a> : int} -&gt; bdd_mgr
  val <a href="#val-bddfalse">bddFalse</a> : bdd_mgr -&gt; bdd_node
  val <a href="#val-bddtrue">bddTrue</a> : bdd_mgr -&gt; bdd_node
  val <a href="#val-bddvar">bddVar</a> : bdd_mgr * int -&gt; bdd_node
  val <a href="#val-bddnot">bddNot</a> : bdd_mgr * bdd_node -&gt; bdd_node
  val <a href="#val-bddapply">bddApply</a> : bdd_mgr * bdd_op * bdd_node * bdd_node -&gt; bdd_node
  val <a href="#val-bddrestrict">bddRestrict</a> : bdd_mgr * bdd_node * int * bool -&gt; bdd_node
  val <a href="#val-bddexists">bddExists</a> : bdd_mgr * bdd_node * int -&gt; bdd_node
  val <a href="#val-bddforall">bddForall</a> : bdd_mgr * bdd_node * int -&gt; bdd_node
  val <a href="#val-bddequiv">bddEquiv</a> : bdd_node * bdd_node -&gt; bool
  val <a href="#val-bddsatcount">bddSatCount</a> : bdd_mgr * bdd_node * int -&gt; IntInf.int
  val <a href="#val-bddanysat">bddAnySat</a> : bdd_mgr * bdd_node -&gt; model option
  val <a href="#val-bddfromterm">bddFromTerm</a> : bdd_mgr * prop_encoding * Term.t -&gt; bdd_node * (Term.var * int) list
  val <a href="#val-bddtoterm">bddToTerm</a> : bdd_mgr * prop_encoding * (int * Term.var) list * bdd_node -&gt; Term.t
  val <a href="#val-bddnodecount">bddNodeCount</a> : bdd_mgr -&gt; int
end
</pre>

### <a name="type-lit"></a>`lit`

```sml
type lit = int
```

Signed integer literal (`+k` for variable `k >= 1`, `~k` for negation of `k`).

### <a name="type-clause"></a>`clause`

```sml
type clause = lit vector
```

Disjunctive clause of signed literals.

### <a name="type-cnf"></a>`cnf`

```sml
type cnf = {numVars : int, clauses : clause vector}
```

Compact propositional CNF formula with `numVars` and `clauses`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cnf.numvars"></a>`numVars` | `int` |  |
| <a name="fld-cnf.clauses"></a>`clauses` | `clause vector` |  |

### <a name="type-model"></a>`model`

```sml
type model = (int * bool) list
```

Satisfying Boolean assignment mapping variable index `1..numVars` to [`bool`](../../basis/sig/BOOL.md#type-bool).

### <a name="type-rup_proof"></a>`rup_proof`

```sml
type rup_proof = {lemmas : clause list}
```

Checkable Reverse Unit Propagation (RUP) clause-addition refutation proof for UNSAT.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rup_proof.lemmas"></a>`lemmas` | `clause list` |  |

### <a name="type-dpll_proof"></a>`dpll_proof`

```sml
datatype dpll_proof =
    DpllConflict of int
  | DpllUnit of lit * int * dpll_proof
  | DpllSplit of int * dpll_proof * dpll_proof
```

Explicit binary-splitting &amp; unit-propagation refutation tree emitted by classic DPLL.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dpllconflict"></a>`DpllConflict` | `int` | Input clause index falsified under assignment. |
| <a name="con-dpllunit"></a>`DpllUnit` | `lit * int * dpll_proof` | Forced unit literal from clause index. |
| <a name="con-dpllsplit"></a>`DpllSplit` | `int * dpll_proof * dpll_proof` | Case split on variable: true branch, false branch. |

### <a name="type-solver_budget"></a>`solver_budget`

```sml
type solver_budget = {maxConflicts : int, maxDecisions : int}
```

Solver resource caps preventing exponential blowup on hard instances.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solver_budget.maxconflicts"></a>`maxConflicts` | `int` |  |
| <a name="fld-solver_budget.maxdecisions"></a>`maxDecisions` | `int` |  |

### <a name="type-cdcl_result"></a>`cdcl_result`

```sml
datatype cdcl_result =
    CdclSat of model
  | CdclUnsat of rup_proof
  | CdclUnknown of string
```

CDCL solver verdict with verifiable model or RUP refutation proof.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cdclsat"></a>`CdclSat` | `model` |  |
| <a name="con-cdclunsat"></a>`CdclUnsat` | `rup_proof` |  |
| <a name="con-cdclunknown"></a>`CdclUnknown` | `string` |  |

### <a name="type-dpll_result"></a>`dpll_result`

```sml
datatype dpll_result =
    DpllSat of model
  | DpllUnsat of dpll_proof
  | DpllUnknown of string
```

DPLL solver verdict with verifiable model or explicit DPLL refutation tree.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dpllsat"></a>`DpllSat` | `model` |  |
| <a name="con-dpllunsat"></a>`DpllUnsat` | `dpll_proof` |  |
| <a name="con-dpllunknown"></a>`DpllUnknown` | `string` |  |

### <a name="type-bdd_mgr"></a>`bdd_mgr`

```sml
type bdd_mgr
```

Mutable hash-consed Reduced Ordered Binary Decision Diagram manager with node cap.

### <a name="type-bdd_node"></a>`bdd_node`

```sml
eqtype bdd_node
```

Opaque canonical ROBDD node handle belonging to a [`bdd_mgr`](#type-bdd_mgr).

### <a name="type-bdd_op"></a>`bdd_op`

```sml
datatype bdd_op =
    BddAnd
  | BddOr
  | BddXor
  | BddImpl
  | BddIff
```

Binary Boolean operator for [`bddApply`](#val-bddapply).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bddand"></a>`BddAnd` |  | Conjunction `a /\ b`. |
| <a name="con-bddor"></a>`BddOr` |  | Disjunction `a \/ b`. |
| <a name="con-bddxor"></a>`BddXor` |  | Exclusive-or `a (+) b`. |
| <a name="con-bddimpl"></a>`BddImpl` |  | Implication `a -> b`. |
| <a name="con-bddiff"></a>`BddIff` |  | Biconditional `a <-> b`. |

### <a name="type-prop_encoding"></a>`prop_encoding`

```sml
type prop_encoding = {
  sign : Signature.t,
  propSort : Signature.sort_id,
  topSym : Signature.symbol_id option,
  botSym : Signature.symbol_id option,
  notSym : Signature.symbol_id,
  andSym : Signature.symbol_id,
  orSym : Signature.symbol_id,
  xorSym : Signature.symbol_id option,
  implSym : Signature.symbol_id option,
  iffSym : Signature.symbol_id option
}
```

Propositional signature-symbol mapping for lossless `Term.t <-> Cnf/Bdd` conversion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prop_encoding.sign"></a>`sign` | `Signature.t` |  |
| <a name="fld-prop_encoding.propsort"></a>`propSort` | `Signature.sort_id` |  |
| <a name="fld-prop_encoding.topsym"></a>`topSym` | `Signature.symbol_id option` |  |
| <a name="fld-prop_encoding.botsym"></a>`botSym` | `Signature.symbol_id option` |  |
| <a name="fld-prop_encoding.notsym"></a>`notSym` | `Signature.symbol_id` |  |
| <a name="fld-prop_encoding.andsym"></a>`andSym` | `Signature.symbol_id` |  |
| <a name="fld-prop_encoding.orsym"></a>`orSym` | `Signature.symbol_id` |  |
| <a name="fld-prop_encoding.xorsym"></a>`xorSym` | `Signature.symbol_id option` |  |
| <a name="fld-prop_encoding.implsym"></a>`implSym` | `Signature.symbol_id option` |  |
| <a name="fld-prop_encoding.iffsym"></a>`iffSym` | `Signature.symbol_id option` |  |

### <a name="val-defaultbudget"></a>`defaultBudget`

```sml
val defaultBudget : solver_budget
```

Default SAT solver budget (`100000` conflicts, `500000` decisions).

### <a name="val-maxdimacsclauses"></a>`maxDimacsClauses`

```sml
val maxDimacsClauses : int
```

Maximum clauses permitted by [`parseDimacs`](#val-parsedimacs) (`1000000`).

### <a name="val-validatecnf"></a>`validateCnf`

```sml
val validateCnf : cnf -> unit
```

`validateCnf cnf` verifies variable bounds `1 <= |lit| <= numVars`.

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) on zero literal or out-of-range variable index.

### <a name="val-parsedimacs"></a>`parseDimacs`

```sml
val parseDimacs : string -> cnf
```

`parseDimacs text` parses a standard DIMACS CNF string into [`cnf`](#type-cnf).

**Raises** [`Signature.LogicError`](../sig/SIGNATURE.md#exn-logicerror) on malformed header, out-of-range variable, or size cap exceeded.

### <a name="val-todimacs"></a>`toDimacs`

```sml
val toDimacs : cnf -> string
```

`toDimacs cnf` formats `cnf` in canonical DIMACS CNF text format.

### <a name="val-tseitinfromterm"></a>`tseitinFromTerm`

```sml
val tseitinFromTerm : prop_encoding * Term.t -> cnf * (Term.var * int) list
```

`tseitinFromTerm (enc, tm)` converts a propositional [`Term.t`](../sig/TERM.md#type-t) to equisatisfiable CNF + var table.

### <a name="val-cnftoterm"></a>`cnfToTerm`

```sml
val cnfToTerm : prop_encoding * (int * Term.var) list * cnf -> Term.t
```

`cnfToTerm (enc, varNames, cnf)` converts `cnf` back into a propositional [`Term.t`](../sig/TERM.md#type-t).

### <a name="val-solvedpll"></a>`solveDpll`

```sml
val solveDpll : solver_budget -> cnf -> dpll_result
```

`solveDpll bdg cnf` runs classic DPLL (unit propagation + pure literal) returning model or proof.

**Example** `case solveDpll defaultBudget {numVars = 1, clauses = Vector.fromList [Vector.fromList [1], Vector.fromList [~1]]} of DpllUnsat _ => true | _ => false`

### <a name="val-solvecdcl"></a>`solveCdcl`

```sml
val solveCdcl : solver_budget -> cnf -> cdcl_result
```

`solveCdcl bdg cnf` runs CDCL (2-watched literals, 1-UIP, VSIDS, Luby restarts, RUP proof).

### <a name="val-verifymodel"></a>`verifyModel`

```sml
val verifyModel : cnf * model -> bool
```

`verifyModel (cnf, m)` independently checks that `m` satisfies every clause of `cnf`.

### <a name="val-verifyrupproof"></a>`verifyRupProof`

```sml
val verifyRupProof : cnf * rup_proof -> bool
```

`verifyRupProof (cnf, pf)` independently verifies every RUP lemma in `pf` down to empty clause.

### <a name="val-verifydpllproof"></a>`verifyDpllProof`

```sml
val verifyDpllProof : cnf * dpll_proof -> bool
```

`verifyDpllProof (cnf, pf)` independently verifies a [`dpll_proof`](#type-dpll_proof) refutation tree against `cnf`.

### <a name="val-newbddmgr"></a>`newBddMgr`

```sml
val newBddMgr : {maxNodes : int} -> bdd_mgr
```

`newBddMgr {maxNodes}` allocates a hash-consed ROBDD manager capped at `maxNodes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newbddmgr.maxnodes"></a>`maxNodes` | `int` |  |

### <a name="val-bddfalse"></a>`bddFalse`

```sml
val bddFalse : bdd_mgr -> bdd_node
```

`bddFalse mgr` returns the canonical false ROBDD terminal node.

### <a name="val-bddtrue"></a>`bddTrue`

```sml
val bddTrue : bdd_mgr -> bdd_node
```

`bddTrue mgr` returns the canonical true ROBDD terminal node.

### <a name="val-bddvar"></a>`bddVar`

```sml
val bddVar : bdd_mgr * int -> bdd_node
```

`bddVar (mgr, varIdx)` returns the canonical ROBDD node for positive variable `varIdx >= 1`.

### <a name="val-bddnot"></a>`bddNot`

```sml
val bddNot : bdd_mgr * bdd_node -> bdd_node
```

`bddNot (mgr, n)` returns the ROBDD negation of `n`.

### <a name="val-bddapply"></a>`bddApply`

```sml
val bddApply : bdd_mgr * bdd_op * bdd_node * bdd_node -> bdd_node
```

`bddApply (mgr, oper, a, b)` computes the canonical ROBDD for `oper(a, b)`.

### <a name="val-bddrestrict"></a>`bddRestrict`

```sml
val bddRestrict : bdd_mgr * bdd_node * int * bool -> bdd_node
```

`bddRestrict (mgr, n, varIdx, value)` computes Shannon cofactor `n[varIdx := value]`.

### <a name="val-bddexists"></a>`bddExists`

```sml
val bddExists : bdd_mgr * bdd_node * int -> bdd_node
```

`bddExists (mgr, n, varIdx)` existentially quantifies `varIdx` out of `n`.

### <a name="val-bddforall"></a>`bddForall`

```sml
val bddForall : bdd_mgr * bdd_node * int -> bdd_node
```

`bddForall (mgr, n, varIdx)` universally quantifies `varIdx` out of `n`.

### <a name="val-bddequiv"></a>`bddEquiv`

```sml
val bddEquiv : bdd_node * bdd_node -> bool
```

`bddEquiv (a, b)` tests exact semantic equivalence in O(1) via canonical ROBDD identity.

### <a name="val-bddsatcount"></a>`bddSatCount`

```sml
val bddSatCount : bdd_mgr * bdd_node * int -> IntInf.int
```

`bddSatCount (mgr, n, numVars)` counts all satisfying assignments over `1..numVars` using [`IntInf`](../../basis/str/IntInf.md).

### <a name="val-bddanysat"></a>`bddAnySat`

```sml
val bddAnySat : bdd_mgr * bdd_node -> model option
```

`bddAnySat (mgr, n)` returns `SOME assignment` satisfying `n`, or `NONE` if `n` is false.

### <a name="val-bddfromterm"></a>`bddFromTerm`

```sml
val bddFromTerm : bdd_mgr * prop_encoding * Term.t -> bdd_node * (Term.var * int) list
```

`bddFromTerm (mgr, enc, tm)` compiles a propositional [`Term.t`](../sig/TERM.md#type-t) into a canonical ROBDD + var map.

### <a name="val-bddtoterm"></a>`bddToTerm`

```sml
val bddToTerm : bdd_mgr * prop_encoding * (int * Term.var) list * bdd_node -> Term.t
```

`bddToTerm (mgr, enc, varMap, n)` reads an ROBDD back into a propositional [`Term.t`](../sig/TERM.md#type-t).

### <a name="val-bddnodecount"></a>`bddNodeCount`

```sml
val bddNodeCount : bdd_mgr -> int
```

`bddNodeCount mgr` returns the total number of unique nodes currently allocated in `mgr`.

---

<sub>Generated by runedoc from lib/logic/sat\_sig.sml; do not edit.</sub>
