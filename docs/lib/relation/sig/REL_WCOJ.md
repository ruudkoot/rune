# signature REL_WCOJ

[Relation](../README.md) &rsaquo; Databases &rsaquo; **REL_WCOJ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/relation/rel\_wcoj\_sig.sml](../../../../lib/relation/rel_wcoj_sig.sml) |

## Synopsis

```sml
signature REL_WCOJ
structure RelWcoj :> REL_WCOJ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RelWcoj`](../str/RelWcoj.md) | CSR-flat sorted multi-column tries, Veldhuizen Leapfrog Triejoin (WCOJ) for AGM-optimal cyclic multi-way joins, and stratified semi-naive Datalog fixpoint evaluation. | [lib/relation/rel\_wcoj.sml](../../../../lib/relation/rel_wcoj.sml) |

CSR-flat sorted multi-column tries, Veldhuizen Leapfrog Triejoin (WCOJ) for
AGM-optimal cyclic multi-way joins, and stratified semi-naive Datalog
fixpoint evaluation.

## Contents

[CSR-Flat Multi-Column Tries](#csr-flat-multi-column-tries) &middot;
[Leapfrog Triejoin (WCOJ)](#leapfrog-triejoin-wcoj) &middot;
[Stratified Semi-Naive Datalog](#stratified-semi-naive-datalog)

## Interface

<pre>
signature REL_WCOJ =
sig
  type 'v <a href="#type-trie">trie</a>
  type 'v <a href="#type-atom">atom</a>
  val <a href="#val-fromtuples">fromTuples</a> : {<a href="#fld-fromtuples.arity">arity</a> : int, <a href="#fld-fromtuples.ord">ord</a> : 'v OrdHash.t, <a href="#fld-fromtuples.tuples">tuples</a> : 'v vector list} -&gt; 'v trie
  val <a href="#val-totuples">toTuples</a> : 'v trie -&gt; 'v vector list
  val <a href="#val-triesize">trieSize</a> : 'v trie -&gt; int
  val <a href="#val-triearity">trieArity</a> : 'v trie -&gt; int
  val <a href="#val-permute">permute</a> : int list * 'v trie -&gt; 'v trie
  val <a href="#val-atom">atom</a> : 'v trie * string list -&gt; 'v atom
  val <a href="#val-wcoj">wcoj</a> : {<a href="#fld-wcoj.vars">vars</a> : string list, <a href="#fld-wcoj.atoms">atoms</a> : 'v atom list} -&gt; 'v trie
  val <a href="#val-wcojcount">wcojCount</a> : {<a href="#fld-wcojcount.vars">vars</a> : string list, <a href="#fld-wcojcount.atoms">atoms</a> : 'v atom list} -&gt; int
  val <a href="#val-wcojrel">wcojRel</a> : {<a href="#fld-wcojrel.atoms">atoms</a> : (string list * Rel.t) list, <a href="#fld-wcojrel.varorder">varOrder</a> : string list} -&gt; Rel.t
  datatype 'v <a href="#type-term">term</a> =
      <a href="#con-var">Var</a> of string
    | <a href="#con-const">Const</a> of 'v
  datatype 'v <a href="#type-literal">literal</a> =
      <a href="#con-pos">Pos</a> of string * 'v term list
    | <a href="#con-neg">Neg</a> of string * 'v term list
  type 'v <a href="#type-rule">rule</a> = {
    <a href="#fld-rule.headpred">headPred</a> : string,
    <a href="#fld-rule.headargs">headArgs</a> : 'v term list,
    <a href="#fld-rule.body">body</a> : 'v literal list
  }
  type <a href="#type-datalog_stats">datalog_stats</a> = {
    <a href="#fld-datalog_stats.strata">strata</a> : int,
    <a href="#fld-datalog_stats.iterations">iterations</a> : int,
    <a href="#fld-datalog_stats.ruleevals">ruleEvals</a> : int
  }
  exception <a href="#exn-datalogerror">DatalogError</a> of string
  val <a href="#val-evalseminaive">evalSemiNaive</a> : {<a href="#fld-evalseminaive.ord">ord</a> : 'v OrdHash.t, <a href="#fld-evalseminaive.edb">edb</a> : (string * 'v trie) list,
                       <a href="#fld-evalseminaive.rules">rules</a> : 'v rule list, <a href="#fld-evalseminaive.maxiters">maxIters</a> : int}
                      -&gt; (string * 'v trie) list * datalog_stats
  val <a href="#val-transitiveclosure">transitiveClosure</a> : {<a href="#fld-transitiveclosure.edges">edges</a> : Rel.t, <a href="#fld-transitiveclosure.srccol">srcCol</a> : 'v RelCol.col,
                           <a href="#fld-transitiveclosure.dstcol">dstCol</a> : 'v RelCol.col, <a href="#fld-transitiveclosure.maxiters">maxIters</a> : int} -&gt; Rel.t
end
</pre>

## CSR-Flat Multi-Column Tries

### <a name="type-trie"></a>`trie`

```sml
type 'v trie
```

Compact sorted multi-column trie over totally ordered values `'v`.

### <a name="type-atom"></a>`atom`

```sml
type 'v atom
```

Join atom pairing a trie with variable names for each trie level.

### <a name="val-fromtuples"></a>`fromTuples`

```sml
val fromTuples : {arity : int, ord : 'v OrdHash.t, tuples : 'v vector list} -> 'v trie
```

`fromTuples {arity, ord, tuples}` builds a deduplicated CSR-flat trie of `arity`\-tuples ordered by `ord`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtuples.arity"></a>`arity` | `int` |  |
| <a name="fld-fromtuples.ord"></a>`ord` | `'v OrdHash.t` |  |
| <a name="fld-fromtuples.tuples"></a>`tuples` | `'v vector list` |  |

### <a name="val-totuples"></a>`toTuples`

```sml
val toTuples : 'v trie -> 'v vector list
```

`toTuples tr` extracts all tuples of `tr` in lexicographic order.

### <a name="val-triesize"></a>`trieSize`

```sml
val trieSize : 'v trie -> int
```

`trieSize tr` returns the number of tuples in `tr`.

### <a name="val-triearity"></a>`trieArity`

```sml
val trieArity : 'v trie -> int
```

`trieArity tr` returns the column count of `tr`.

### <a name="val-permute"></a>`permute`

```sml
val permute : int list * 'v trie -> 'v trie
```

`permute (perm, tr)` reorders trie levels according to permutation `perm` (lazily cached per `tr`).

## Leapfrog Triejoin (WCOJ)

### <a name="val-atom"></a>`atom`

```sml
val atom : 'v trie * string list -> 'v atom
```

`atom (tr, vars)` binds trie `tr` to join variable names `vars`.

### <a name="val-wcoj"></a>`wcoj`

```sml
val wcoj : {vars : string list, atoms : 'v atom list} -> 'v trie
```

`wcoj {vars, atoms}` computes the AGM-optimal multi-way join over `atoms` in variable order `vars`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wcoj.vars"></a>`vars` | `string list` |  |
| <a name="fld-wcoj.atoms"></a>`atoms` | `'v atom list` |  |

### <a name="val-wcojcount"></a>`wcojCount`

```sml
val wcojCount : {vars : string list, atoms : 'v atom list} -> int
```

`wcojCount {vars, atoms}` counts matching join tuples without materializing the output trie.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wcojcount.vars"></a>`vars` | `string list` |  |
| <a name="fld-wcojcount.atoms"></a>`atoms` | `'v atom list` |  |

### <a name="val-wcojrel"></a>`wcojRel`

```sml
val wcojRel : {atoms : (string list * Rel.t) list, varOrder : string list} -> Rel.t
```

`wcojRel {atoms, varOrder}` executes Leapfrog Triejoin directly across [`Rel.t`](../sig/REL.md#type-t) relations, binding each relation's columns to `varOrder`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wcojrel.atoms"></a>`atoms` | `(string list * Rel.t) list` |  |
| <a name="fld-wcojrel.varorder"></a>`varOrder` | `string list` |  |

## Stratified Semi-Naive Datalog

### <a name="type-term"></a>`term`

```sml
datatype 'v term =
    Var of string
  | Const of 'v
```

Datalog rule term: either a join variable or a constant `'v`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-var"></a>`Var` | `string` | Logic variable bound across body atoms. |
| <a name="con-const"></a>`Const` | `'v` | Ground constant value. |

### <a name="type-literal"></a>`literal`

```sml
datatype 'v literal =
    Pos of string * 'v term list
  | Neg of string * 'v term list
```

Body literal (positive or stratified negated atom).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pos"></a>`Pos` | `string * 'v term list` | Positive relation atom `p(t1, ..., tk)`. |
| <a name="con-neg"></a>`Neg` | `string * 'v term list` | Stratified negated atom `not p(t1, ..., tk)`. |

### <a name="type-rule"></a>`rule`

```sml
type 'v rule = {
  headPred : string,
  headArgs : 'v term list,
  body : 'v literal list
}
```

Horn rule `head :- body`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rule.headpred"></a>`headPred` | `string` | Derived IDB predicate name. |
| <a name="fld-rule.headargs"></a>`headArgs` | `'v term list` | Head arguments (range-restricted). |
| <a name="fld-rule.body"></a>`body` | `'v literal list` | Conjunction of positive and stratified negative literals. |

### <a name="type-datalog_stats"></a>`datalog_stats`

```sml
type datalog_stats = {
  strata : int,
  iterations : int,
  ruleEvals : int
}
```

Evaluation statistics for a Datalog fixpoint run.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-datalog_stats.strata"></a>`strata` | `int` | Number of stratification layers evaluated. |
| <a name="fld-datalog_stats.iterations"></a>`iterations` | `int` | Total semi-naive fixpoint iterations executed. |
| <a name="fld-datalog_stats.ruleevals"></a>`ruleEvals` | `int` | Total rule firings executed. |

### <a name="exn-datalogerror"></a>`DatalogError`

```sml
exception DatalogError of string
```

Raised on unstratifiable negative recursion or non-range-restricted rules.

### <a name="val-evalseminaive"></a>`evalSemiNaive`

```sml
val evalSemiNaive : {ord : 'v OrdHash.t, edb : (string * 'v trie) list,
                     rules : 'v rule list, maxIters : int}
                    -> (string * 'v trie) list * datalog_stats
```

`evalSemiNaive {ord, edb, rules, maxIters}` computes the minimal stratified model of `rules` over base relations `edb` using semi-naive delta evaluation.

**Raises** [`DatalogError`](#exn-datalogerror) on unstratifiable cycles, safety violations, or if `maxIters` is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evalseminaive.ord"></a>`ord` | `'v OrdHash.t` |  |
| <a name="fld-evalseminaive.edb"></a>`edb` | `(string * 'v trie) list` |  |
| <a name="fld-evalseminaive.rules"></a>`rules` | `'v rule list` |  |
| <a name="fld-evalseminaive.maxiters"></a>`maxIters` | `int` |  |

### <a name="val-transitiveclosure"></a>`transitiveClosure`

```sml
val transitiveClosure : {edges : Rel.t, srcCol : 'v RelCol.col,
                         dstCol : 'v RelCol.col, maxIters : int} -> Rel.t
```

`transitiveClosure {edges, srcCol, dstCol, maxIters}` computes the transitive closure of directed edge relation `edges` directly over [`Rel.t`](../sig/REL.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transitiveclosure.edges"></a>`edges` | `Rel.t` |  |
| <a name="fld-transitiveclosure.srccol"></a>`srcCol` | `'v RelCol.col` |  |
| <a name="fld-transitiveclosure.dstcol"></a>`dstCol` | `'v RelCol.col` |  |
| <a name="fld-transitiveclosure.maxiters"></a>`maxIters` | `int` |  |

---

<sub>Generated by runedoc from lib/relation/rel\_wcoj\_sig.sml; do not edit.</sub>
