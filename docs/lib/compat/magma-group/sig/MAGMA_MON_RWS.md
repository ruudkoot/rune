# signature MAGMA_MON_RWS

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MON_RWS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_sgp\_sig.sml](../../../../../lib/compat/magma/group/magma_sgp_sig.sml) |

## Synopsis

```sml
signature MAGMA_MON_RWS
structure MagmaMonRWS :> MAGMA_MON_RWS where type mon = RwsMonoid.t and type ordering = RwsMonoid.ordering
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaMonRWS`](../str/MagmaMonRWS.md) | Magma V2.30 monoid rewrite-system compatibility facade (`H87`). | [lib/compat/magma/group/magma\_sgp.sml](../../../../../lib/compat/magma/group/magma_sgp.sml) |

Magma V2.30 monoid rewrite-system compatibility facade (`H87`).

**Equivalents** Magma V2.30 `H87` (`Monoids Given by Rewrite Systems`),
[`RWSMonoid`](#val-rwsmonoid), [`IsConfluent`](#val-isconfluent), [`Rules`](#val-rules), [`Reduce`](#val-reduce), `Order`.

## Interface

<pre>
signature MAGMA_MON_RWS =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxcosets">maxCosets</a> : int,
    <a href="#fld-budget.maxbacktracknodes">maxBacktrackNodes</a> : int,
    <a href="#fld-budget.maxrewriterules">maxRewriteRules</a> : int,
    <a href="#fld-budget.maxfsastates">maxFsaStates</a> : int,
    <a href="#fld-budget.maxsubgroups">maxSubgroups</a> : int,
    <a href="#fld-budget.maxcomptreedepth">maxCompTreeDepth</a> : int
  }
  type <a href="#type-mon">mon</a>
  type <a href="#type-ordering">ordering</a>
  type <a href="#type-word">word</a> = int vector
  type <a href="#type-rule">rule</a> = {<a href="#fld-rule.lhs">lhs</a> : word, <a href="#fld-rule.rhs">rhs</a> : word}
  val <a href="#val-rwsmonoid">RWSMonoid</a> : budget -&gt; int * ordering * (word * word) list -&gt; (mon, {<a href="#fld-rwsmonoid.system">system</a> : mon, <a href="#fld-rwsmonoid.processedpairs">processedPairs</a> : int}) MathError.decision
  val <a href="#val-isconfluent">IsConfluent</a> : mon -&gt; bool
  val <a href="#val-rules">Rules</a> : mon -&gt; rule list
  val <a href="#val-reduce">Reduce</a> : mon * word -&gt; word
  val <a href="#val-equalword">EqualWord</a> : mon * word * word -&gt; bool
  val <a href="#val-orderopt">OrderOpt</a> : budget -&gt; mon -&gt; (IntInf.int option, int) MathError.decision
end
</pre>

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxCosets : int,
  maxBacktrackNodes : int,
  maxRewriteRules : int,
  maxFsaStates : int,
  maxSubgroups : int,
  maxCompTreeDepth : int
}
```

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../../../math/group/sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-mon"></a>`mon`

```sml
type mon
```

Monoid rewrite system handle ([`RWS_MONOID.t`](../../../math/group/sig/RWS_MONOID.md#type-t), refined via `where type`).

### <a name="type-ordering"></a>`ordering`

```sml
type ordering
```

Reduction ordering tag ([`RWS_MONOID.ordering`](../../../math/group/sig/RWS_MONOID.md#type-ordering), refined via `where type`).

### <a name="type-word"></a>`word`

```sml
type word = int vector
```

Positive 1-based monoid word.

### <a name="type-rule"></a>`rule`

```sml
type rule = {lhs : word, rhs : word}
```

Oriented monoid rewrite rule `{lhs, rhs}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rule.lhs"></a>`lhs` | `word` |  |
| <a name="fld-rule.rhs"></a>`rhs` | `word` |  |

### <a name="val-rwsmonoid"></a>`RWSMonoid`

```sml
val RWSMonoid : budget -> int * ordering * (word * word) list -> (mon, {system : mon, processedPairs : int}) MathError.decision
```

`RWSMonoid bdg (n, ord, rels)` builds and runs bounded Knuth-Bendix completion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rwsmonoid.system"></a>`system` | `mon` |  |
| <a name="fld-rwsmonoid.processedpairs"></a>`processedPairs` | `int` |  |

### <a name="val-isconfluent"></a>`IsConfluent`

```sml
val IsConfluent : mon -> bool
```

`IsConfluent rws` returns `true` iff `rws` is confluent.

### <a name="val-rules"></a>`Rules`

```sml
val Rules : mon -> rule list
```

`Rules rws` returns the oriented rewrite rules of `rws`.

### <a name="val-reduce"></a>`Reduce`

```sml
val Reduce : mon * word -> word
```

`Reduce (rws, w)` computes the normal form of `w` under `rws`.

### <a name="val-equalword"></a>`EqualWord`

```sml
val EqualWord : mon * word * word -> bool
```

`EqualWord (rws, u, v)` compares normal forms of `u` and `v`.

### <a name="val-orderopt"></a>`OrderOpt`

```sml
val OrderOpt : budget -> mon -> (IntInf.int option, int) MathError.decision
```

`OrderOpt bdg rws` computes the exact cardinality of confluent `rws` (`SOME k` or `NONE` if infinite).

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_sgp\_sig.sml; do not edit.</sub>
