# signature RWS_MONOID

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **RWS_MONOID**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/math/group/rws\_monoid\_sig.sml](../../../../../lib/math/group/rws_monoid_sig.sml) |

## Synopsis

```sml
signature RWS_MONOID
structure RwsMonoid :> RWS_MONOID
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RwsMonoid`](../str/RwsMonoid.md) | Dedicated KBMAG-style free-monoid string rewriting systems (Magma V2.30 Chapter `H87`) with ShortLex, WtLex, WreathProd, and Recursive orderings, Aho-Corasick trie reduction, bounded interreduced Knuth-Bendix completion, exact confluence verification, and automaton-based order/enumeration. | [lib/math/group/rws\_monoid.sml](../../../../../lib/math/group/rws_monoid.sml) |

Monoids defined by dedicated KBMAG free-monoid string rewrite systems (`H87`)
with trie reduction and bounded Knuth-Bendix completion.

Uses packed positive `int vector` words (`1..numGens`), ShortLex, WtLex,
WreathProd, and Recursive orderings, trie-indexed reduction, and exact
critical-pair confluence verification.

**Equivalents** Magma V2.30 `H87` (`Monoids Given by Rewrite Systems`),
`RWSMonoid`, `IsConfluent`, `Rules`, `Reduce`, `Order`; GAP 4.12.1
`kbmag` (`KBMAGRewritingSystem`).

## Contents

[Types](#types) &middot;
[Construction, completion, reduction, and queries](#construction-completion-reduction-and-queries)

## Interface

<pre>
signature RWS_MONOID =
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
  type <a href="#type-word">word</a> = int vector
  datatype <a href="#type-ordering">ordering</a> =
      <a href="#con-shortlex">ShortLex</a>
    | <a href="#con-wtlex">WtLex</a> of int vector
    | <a href="#con-wreathprod">WreathProd</a> of int vector
    | <a href="#con-recursive">Recursive</a>
  type <a href="#type-rule">rule</a> = {
    <a href="#fld-rule.lhs">lhs</a> : word,
    <a href="#fld-rule.rhs">rhs</a> : word
  }
  type <a href="#type-t">t</a>
  type <a href="#type-partial_rws">partial_rws</a> = {
    <a href="#fld-partial_rws.system">system</a> : t,
    <a href="#fld-partial_rws.processedpairs">processedPairs</a> : int
  }
  val <a href="#val-identity">identity</a> : word
  val <a href="#val-fromrelations">fromRelations</a> : int * ordering * (word * word) list -&gt; t
  val <a href="#val-numgenerators">numGenerators</a> : t -&gt; int
  val <a href="#val-orderingkind">orderingKind</a> : t -&gt; ordering
  val <a href="#val-rules">rules</a> : t -&gt; rule list
  val <a href="#val-numrules">numRules</a> : t -&gt; int
  val <a href="#val-isconfluent">isConfluent</a> : t -&gt; bool
  val <a href="#val-knuthbendix">knuthBendix</a> : budget -&gt; t -&gt; (t, partial_rws) MathError.decision
  val <a href="#val-verifyconfluent">verifyConfluent</a> : budget -&gt; t -&gt; bool
  val <a href="#val-reduce">reduce</a> : t * word -&gt; word
  val <a href="#val-mul">mul</a> : t * word * word -&gt; word
  val <a href="#val-equalword">equalWord</a> : t * word * word -&gt; bool
  val <a href="#val-orderopt">orderOpt</a> : budget -&gt; t -&gt; (IntInf.int option, int) MathError.decision
  val <a href="#val-enumeratewords">enumerateWords</a> : budget -&gt; t * int -&gt; word list
end
</pre>

## Types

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

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-word"></a>`word`

```sml
type word = int vector
```

Packed free-monoid word with 1-based positive generator indices `1..numGens`.

### <a name="type-ordering"></a>`ordering`

```sml
datatype ordering =
    ShortLex
  | WtLex of int vector
  | WreathProd of int vector
  | Recursive
```

Admissible monoid string reduction ordering.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shortlex"></a>`ShortLex` |  | Length-first, then lexicographic order on generator indices. |
| <a name="con-wtlex"></a>`WtLex` | `int vector` | Positive weight-first, then lexicographic order. |
| <a name="con-wreathprod"></a>`WreathProd` | `int vector` | Wreath-product level ordering. |
| <a name="con-recursive"></a>`Recursive` |  | Recursive path ordering for free-monoid strings. |

### <a name="type-rule"></a>`rule`

```sml
type rule = {
  lhs : word,
  rhs : word
}
```

Oriented monoid rewrite rule `lhs -> rhs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rule.lhs"></a>`lhs` | `word` |  |
| <a name="fld-rule.rhs"></a>`rhs` | `word` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable KBMAG monoid rewrite system with trie index.

### <a name="type-partial_rws"></a>`partial_rws`

```sml
type partial_rws = {
  system : t,
  processedPairs : int
}
```

Partial Knuth-Bendix state returned inside [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) when `#maxRewriteRules bdg` is hit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partial_rws.system"></a>`system` | `t` |  |
| <a name="fld-partial_rws.processedpairs"></a>`processedPairs` | `int` |  |

## Construction, completion, reduction, and queries

### <a name="val-identity"></a>`identity`

```sml
val identity : word
```

Empty monoid identity word.

### <a name="val-fromrelations"></a>`fromRelations`

```sml
val fromRelations : int * ordering * (word * word) list -> t
```

`fromRelations (numGens, ord, rels)` builds a monoid rewrite system on `numGens` generators from `(u, v)` pairs.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `numGens < 0` or any symbol lies outside `1..numGens`.

**Equivalents** Magma V2.30 `RWSMonoid`.

### <a name="val-numgenerators"></a>`numGenerators`

```sml
val numGenerators : t -> int
```

`numGenerators rws` returns the number of monoid generators `n`.

### <a name="val-orderingkind"></a>`orderingKind`

```sml
val orderingKind : t -> ordering
```

`orderingKind rws` returns the reduction ordering of `rws`.

### <a name="val-rules"></a>`rules`

```sml
val rules : t -> rule list
```

`rules rws` returns the oriented rewrite rules of `rws`.

**Equivalents** Magma V2.30 `Rules`.

### <a name="val-numrules"></a>`numRules`

```sml
val numRules : t -> int
```

`numRules rws` returns the rule count of `rws`.

### <a name="val-isconfluent"></a>`isConfluent`

```sml
val isConfluent : t -> bool
```

`isConfluent rws` returns `true` iff `rws` is certified confluent.

**Equivalents** Magma V2.30 `IsConfluent`.

### <a name="val-knuthbendix"></a>`knuthBendix`

```sml
val knuthBendix : budget -> t -> (t, partial_rws) MathError.decision
```

`knuthBendix bdg rws` runs bounded Knuth-Bendix completion on monoid rewrite system `rws`.

Returns `Decided confluentRws` or `Undetermined {reason, partial}` on rule-budget exhaustion.

### <a name="val-verifyconfluent"></a>`verifyConfluent`

```sml
val verifyConfluent : budget -> t -> bool
```

`verifyConfluent bdg rws` independently checks all critical-pair overlaps of `rules rws`.

### <a name="val-reduce"></a>`reduce`

```sml
val reduce : t * word -> word
```

`reduce (rws, w)` computes the normal form of `w` under `rws`.

**Equivalents** Magma V2.30 `Reduce`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * word * word -> word
```

`mul (rws, u, v)` returns `reduce (rws, u * v)`.

### <a name="val-equalword"></a>`equalWord`

```sml
val equalWord : t * word * word -> bool
```

`equalWord (rws, u, v)` compares `reduce (rws, u)` and `reduce (rws, v)`.

### <a name="val-orderopt"></a>`orderOpt`

```sml
val orderOpt : budget -> t -> (IntInf.int option, int) MathError.decision
```

`orderOpt bdg rws` computes the exact cardinality of confluent `rws` (`SOME k` or `NONE` if infinite).

**Equivalents** Magma V2.30 `Order` on `MonRWS`.

### <a name="val-enumeratewords"></a>`enumerateWords`

```sml
val enumerateWords : budget -> t * int -> word list
```

`enumerateWords bdg (rws, maxLen)` enumerates all irreducible words of length `<= maxLen`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `maxLen < 0` or `Budget` if count exceeds `#maxCosets bdg`.

---

<sub>Generated by runedoc from lib/math/group/rws\_monoid\_sig.sml; do not edit.</sub>
