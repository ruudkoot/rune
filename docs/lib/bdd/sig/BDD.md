# signature BDD

[Binary decision diagrams](../README.md) &rsaquo; Binary decision diagrams &rsaquo; **BDD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/bdd/bdd\_sig.sml](../../../../lib/bdd/bdd_sig.sml) |

## Synopsis

```sml
signature BDD
structure Bdd :> BDD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Bdd`](../str/Bdd.md) |  | [lib/bdd/bdd.sml](../../../../lib/bdd/bdd.sml) |

Reduced Ordered Binary Decision Diagrams (ROBDDs) for canonical boolean
functions over non-negative integer variables.

A [`manager`](#type-manager) owns a per-variable hash-consed unique table and memoization
caches so that equivalent boolean functions under the manager share one
canonical [`node`](#type-node) handle. Terminal nodes represent false ([`zero`](#val-zero)) and true
([`one`](#val-one)); every internal node strictly orders its variable above both
children and eliminates redundant tests (`low = high`). Dynamic variable
reordering ([`reorderSift`](#val-reordersift)) uses Rudell's adjacent level swaps while
updating nodes in place, preserving the identity and boolean semantics of
every live handle.

## Contents

[Types](#types) &middot;
[Construction and identity](#construction-and-identity) &middot;
[Boolean connectives and cardinality](#boolean-connectives-and-cardinality) &middot;
[Restriction, quantification, and analysis](#restriction-quantification-and-analysis) &middot;
[Satisfiability, counting, and optimization](#satisfiability-counting-and-optimization) &middot;
[Dynamic variable reordering](#dynamic-variable-reordering)

## Interface

<pre>
signature BDD =
sig
  type <a href="#type-manager">manager</a>
  eqtype <a href="#type-node">node</a>
  type <a href="#type-var">var</a> = int
  exception <a href="#exn-nodelimit">NodeLimit</a>
  val <a href="#val-create">create</a> : unit -&gt; manager
  val <a href="#val-createwithlimit">createWithLimit</a> : {<a href="#fld-createwithlimit.maxnodes">maxNodes</a> : int} -&gt; manager
  val <a href="#val-nodecount">nodeCount</a> : manager -&gt; int
  val <a href="#val-isvalid">isValid</a> : manager * node -&gt; bool
  val <a href="#val-inspect">inspect</a> : manager * node -&gt; (var * node * node) option
  val <a href="#val-zero">zero</a> : manager -&gt; node
  val <a href="#val-one">one</a> : manager -&gt; node
  val <a href="#val-var">var</a> : manager * var -&gt; node
  val <a href="#val-same">same</a> : node * node -&gt; bool
  val <a href="#val-compare">compare</a> : node * node -&gt; order
  val <a href="#val-hash">hash</a> : node -&gt; Word32.word
  val <a href="#val-iszero">isZero</a> : manager * node -&gt; bool
  val <a href="#val-isone">isOne</a> : manager * node -&gt; bool
  val <a href="#val-neg">neg</a> : manager * node -&gt; node
  val <a href="#val-conj">conj</a> : manager * node * node -&gt; node
  val <a href="#val-disj">disj</a> : manager * node * node -&gt; node
  val <a href="#val-xor">xor</a> : manager * node * node -&gt; node
  val <a href="#val-iff">iff</a> : manager * node * node -&gt; node
  val <a href="#val-imp">imp</a> : manager * node * node -&gt; node
  val <a href="#val-ite">ite</a> : manager * node * node * node -&gt; node
  val <a href="#val-card">card</a> : manager * (int * int) list * node list -&gt; node
  val <a href="#val-restrict">restrict</a> : manager * node * var * bool -&gt; node
  val <a href="#val-exists">exists</a> : manager * var list * node -&gt; node
  val <a href="#val-forall">forall</a> : manager * var list * node -&gt; node
  val <a href="#val-support">support</a> : manager * node -&gt; var list
  val <a href="#val-impliedunits">impliedUnits</a> : manager * node -&gt; (var * bool) list
  val <a href="#val-satone">satOne</a> : manager * node -&gt; (var * bool) list option
  val <a href="#val-satcount">satCount</a> : manager * var list * node -&gt; IntInf.int
  val <a href="#val-weightedmax">weightedMax</a> : manager * (var * IntInf.int) list * node -&gt; (IntInf.int * (var * bool) list) option
  val <a href="#val-foldmodels">foldModels</a> : manager * var list * node -&gt; ((var * bool) list * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-reordersift">reorderSift</a> : manager * node list -&gt; unit
end
</pre>

## Types

### <a name="type-manager"></a>`manager`

```sml
type manager
```

A mutable ROBDD manager holding the unique tables, variable ordering, and
operation caches.

### <a name="type-node"></a>`node`

```sml
eqtype node
```

A canonical handle to a boolean function managed by a [`manager`](#type-manager).

Handles belonging to the same manager represent the same boolean function
if and only if `=` (or [`same`](#val-same)) returns `true`. Handles remain valid with
identical semantics across [`reorderSift`](#val-reordersift).

### <a name="type-var"></a>`var`

```sml
type var = int
```

A 0-indexed boolean variable identifier (must be non-negative).

### <a name="exn-nodelimit"></a>`NodeLimit`

```sml
exception NodeLimit
```

Raised when node allocation would exceed a manager's configured `maxNodes` limit.

## Construction and identity

### <a name="val-create"></a>`create`

```sml
val create : unit -> manager
```

`create ()` is a fresh empty ROBDD manager.

### <a name="val-createwithlimit"></a>`createWithLimit`

```sml
val createWithLimit : {maxNodes : int} -> manager
```

`createWithLimit {maxNodes}` allocates a manager capped at `maxNodes` live nodes (`maxNodes >= 2`).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `maxNodes < 2`.

**Example** `let val m = createWithLimit {maxNodes = 16} in nodeCount m = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createwithlimit.maxnodes"></a>`maxNodes` | `int` |  |

### <a name="val-nodecount"></a>`nodeCount`

```sml
val nodeCount : manager -> int
```

`nodeCount mgr` returns the count of live nodes in `mgr` (including terminals [`zero`](#val-zero) and [`one`](#val-one)).

### <a name="val-isvalid"></a>`isValid`

```sml
val isValid : manager * node -> bool
```

`isValid (mgr, f)` reports whether `f` is a live node handle belonging to `mgr`.

**Example** `let val m = create () in isValid (m, zero m) andalso isValid (m, var (m, 0)) end`

### <a name="val-inspect"></a>`inspect`

```sml
val inspect : manager * node -> (var * node * node) option
```

`inspect (mgr, f)` returns `NONE` for terminals or `SOME (v, lo, hi)` in O(1) for internal nodes.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `f` is not a valid live node of `mgr`.

**Example** `let val m = create () val x = var (m, 3) in inspect (m, x) = SOME (3, zero m, one m) end`

### <a name="val-zero"></a>`zero`

```sml
val zero : manager -> node
```

`zero mgr` is the constant false function of `mgr`.

**Example** `let val m = create () in isZero (m, zero m) end`

### <a name="val-one"></a>`one`

```sml
val one : manager -> node
```

`one mgr` is the constant true function of `mgr`.

**Example** `let val m = create () in isOne (m, one m) end`

### <a name="val-var"></a>`var`

```sml
val var : manager * var -> node
```

`var (mgr, v)` is the projection function of variable `v`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `v < 0`.

**Example** `let val m = create () in same (var (m, 0), var (m, 0)) end`

### <a name="val-same"></a>`same`

```sml
val same : node * node -> bool
```

`same (a, b)` is `true` if `a` and `b` denote the same canonical node.

Comparing handles from the same manager tests exact semantic equivalence
of their boolean functions in constant time.

### <a name="val-compare"></a>`compare`

```sml
val compare : node * node -> order
```

`compare (a, b)` defines a deterministic total order on canonical node handles.

Handles keep their relative order across [`reorderSift`](#val-reordersift).

### <a name="val-hash"></a>`hash`

```sml
val hash : node -> Word32.word
```

`hash f` returns a deterministic 32-bit hash of node handle `f` stable across [`reorderSift`](#val-reordersift).

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : manager * node -> bool
```

`isZero (mgr, f)` is `true` if `f` is the constant false function.

**Example** `let val m = create () val x = var (m, 0) in isZero (m, conj (m, x, neg (m, x))) end`

### <a name="val-isone"></a>`isOne`

```sml
val isOne : manager * node -> bool
```

`isOne (mgr, f)` is `true` if `f` is the constant true function.

**Example** `let val m = create () val x = var (m, 0) in isOne (m, disj (m, x, neg (m, x))) end`

## Boolean connectives and cardinality

### <a name="val-neg"></a>`neg`

```sml
val neg : manager * node -> node
```

`neg (mgr, f)` is the logical negation of `f`.

**Example** `let val m = create () val x = var (m, 0) in same (neg (m, neg (m, x)), x) end`

### <a name="val-conj"></a>`conj`

```sml
val conj : manager * node * node -> node
```

`conj (mgr, f, g)` is the logical conjunction of `f` and `g`.

### <a name="val-disj"></a>`disj`

```sml
val disj : manager * node * node -> node
```

`disj (mgr, f, g)` is the logical disjunction of `f` and `g`.

### <a name="val-xor"></a>`xor`

```sml
val xor : manager * node * node -> node
```

`xor (mgr, f, g)` is the exclusive disjunction of `f` and `g`.

### <a name="val-iff"></a>`iff`

```sml
val iff : manager * node * node -> node
```

`iff (mgr, f, g)` is the biconditional (equivalence) of `f` and `g`.

### <a name="val-imp"></a>`imp`

```sml
val imp : manager * node * node -> node
```

`imp (mgr, f, g)` is the material implication from `f` to `g`.

### <a name="val-ite"></a>`ite`

```sml
val ite : manager * node * node * node -> node
```

`ite (mgr, f, g, h)` is the if-then-else function: if `f` then `g` else `h`.

Equivalent to `(f /\ g) \/ (~f /\ h)` and memoized over node triples.

### <a name="val-card"></a>`card`

```sml
val card : manager * (int * int) list * node list -> node
```

`card (mgr, ranges, nodes)` is the cardinality constraint that the count of
true expressions in `nodes` lies in at least one closed interval of `ranges`.

Each `(lo, hi)` in `ranges` accepts integer sums `k` with `lo <= k` and
`k <= hi`; an interval with `lo > hi` is empty. Built by dynamic
programming over the expressions, so arbitrary boolean formulas in `nodes`
are supported.

**Example** `let val m = create () val xs = [var (m, 0), var (m, 1)] in same (card (m, [(1, 1)], xs), xor (m, var (m, 0), var (m, 1))) end`

## Restriction, quantification, and analysis

### <a name="val-restrict"></a>`restrict`

```sml
val restrict : manager * node * var * bool -> node
```

`restrict (mgr, f, v, b)` is the cofactor of `f` with variable `v` fixed to `b`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `v < 0`.

### <a name="val-exists"></a>`exists`

```sml
val exists : manager * var list * node -> node
```

`exists (mgr, vars, f)` existentially quantifies every variable in `vars` out of `f`.

Duplicate variables and variables absent from `f` are handled cleanly.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any variable in `vars` is negative.

### <a name="val-forall"></a>`forall`

```sml
val forall : manager * var list * node -> node
```

`forall (mgr, vars, f)` universally quantifies every variable in `vars` out of `f`.

Duplicate variables and variables absent from `f` are handled cleanly.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any variable in `vars` is negative.

### <a name="val-support"></a>`support`

```sml
val support : manager * node -> var list
```

`support (mgr, f)` is the sorted, duplicate-free list of variables on which `f` depends.

Because ROBDDs are reduced, a variable appears in `support (mgr, f)` if and
only if its positive and negative cofactors of `f` differ.

### <a name="val-impliedunits"></a>`impliedUnits`

```sml
val impliedUnits : manager * node -> (var * bool) list
```

`impliedUnits (mgr, f)` is the sorted list of `(v, b)` pairs forced in every
satisfying assignment of `f`.

Runs in linear time in the size of the BDD and registered variables by
scanning non-zero edges and skipped levels. Returns `[]` if `f` is [`zero`](#val-zero)
or [`one`](#val-one).

## Satisfiability, counting, and optimization

### <a name="val-satone"></a>`satOne`

```sml
val satOne : manager * node -> (var * bool) list option
```

`satOne (mgr, f)` is `NONE` if `f` is unsatisfiable, or `SOME a` for a
deterministic satisfying partial assignment `a` sorted by variable.

Every extension of `a` to unassigned variables satisfies `f`. Returns
`SOME []` when `f` is [`one`](#val-one).

### <a name="val-satcount"></a>`satCount`

```sml
val satCount : manager * var list * node -> IntInf.int
```

`satCount (mgr, vars, f)` is the exact [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) count of satisfying
assignments over the unique variables in `vars`.

Variables in `vars` absent from `support (mgr, f)` act as don't-care bits
and double the count; any variable in `support (mgr, f)` outside `vars` is
existentially projected out before counting.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any variable in `vars` is negative.

**Example** `let val m = create () val f = disj (m, var (m, 0), var (m, 1)) in satCount (m, [0, 1, 2], f) = IntInf.fromInt 6 end`

### <a name="val-weightedmax"></a>`weightedMax`

```sml
val weightedMax : manager * (var * IntInf.int) list * node -> (IntInf.int * (var * bool) list) option
```

`weightedMax (mgr, weights, f)` maximizes the linear weight sum over
satisfying assignments of `f`, returning `NONE` if `f` is unsatisfiable.

Each `(v, w)` contributes `w` when `v` is `true` and `0` when `v` is
`false`; duplicate entries for a variable have their weights summed.
Handles negative, zero, and positive [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) weights as well as
weighted variables absent from `support (mgr, f)`. The returned assignment
covers every unique variable of `weights` in ascending variable order.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any variable in `weights` is negative.

### <a name="val-foldmodels"></a>`foldModels`

```sml
val foldModels : manager * var list * node -> ((var * bool) list * 'a -> 'a) -> 'a -> 'a
```

`foldModels (mgr, vars, f) step init` folds `step` over every satisfying
assignment to the unique variables in `vars`, starting from `init`.

Each yielded assignment lists the unique variables of `vars` in ascending
order. Any variable in `support (mgr, f)` outside `vars` is existentially
projected out so the number of yielded models always equals
`satCount (mgr, vars, f)`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any variable in `vars` is negative.

## Dynamic variable reordering

### <a name="val-reordersift"></a>`reorderSift`

```sml
val reorderSift : manager * node list -> unit
```

`reorderSift (mgr, roots)` reduces the BDD size reachable from `roots` using
Rudell's dynamic variable sifting.

Adjacent levels are swapped in place so every existing [`node`](#type-node) handle in
`mgr` remains valid and preserves its exact boolean semantics.

---

<sub>Generated by runedoc from lib/bdd/bdd\_sig.sml; do not edit.</sub>
