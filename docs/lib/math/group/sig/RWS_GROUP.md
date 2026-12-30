# signature RWS_GROUP

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **RWS_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/math/group/rws\_group\_sig.sml](../../../../../lib/math/group/rws_group_sig.sml) |

## Synopsis

```sml
signature RWS_GROUP
structure RwsGroup :> RWS_GROUP where type fp_group = FpGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RwsGroup`](../str/RwsGroup.md) | Groups defined by dedicated KBMAG-style free-monoid string rewrite systems (Magma V2.30 Chapter `H83`) on packed signed `int vector` words (`+i` \= `g_i`, `~i` \= `g_i^-1`), with ShortLex, WtLex, WreathProd, and Recursive orderings, Aho-Corasick trie reduction, bounded interreduced Knuth-Bendix completion with group rule balancing, exact confluence verification, and DFA language order/enumeration. | [lib/math/group/rws\_group.sml](../../../../../lib/math/group/rws_group.sml) |

Groups defined by dedicated KBMAG free-monoid string rewrite systems (`H83`)
with trie reduction and bounded Knuth-Bendix completion.

Uses packed signed `int vector` words (`+i` generator, `~i` inverse),
ShortLex, WtLex, WreathProd, and Recursive orderings, trie-indexed
left-to-right reduction, and exact critical-pair confluence verification.

**Equivalents** Magma V2.30 `H83` (`Groups Defined by Rewrite Systems`),
`RWSGroup`, `IsConfluent`, `Rules`, `Reduce`, `Order`, `SetOrdering`;
GAP 4.12.1 `kbmag` (`KBMAGRewritingSystem`, `KnuthBendix`).

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Knuth-Bendix completion, reduction, and language queries](#knuth-bendix-completion-reduction-and-language-queries)

## Interface

<pre>
signature RWS_GROUP =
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
  type <a href="#type-fp_group">fp_group</a>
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
  val <a href="#val-fromfpgroup">fromFpGroup</a> : fp_group * ordering -&gt; t
  val <a href="#val-fromrules">fromRules</a> : int * ordering * rule list -&gt; t
  val <a href="#val-numgenerators">numGenerators</a> : t -&gt; int
  val <a href="#val-orderingkind">orderingKind</a> : t -&gt; ordering
  val <a href="#val-rules">rules</a> : t -&gt; rule list
  val <a href="#val-numrules">numRules</a> : t -&gt; int
  val <a href="#val-isconfluent">isConfluent</a> : t -&gt; bool
  val <a href="#val-knuthbendix">knuthBendix</a> : budget -&gt; t -&gt; (t, partial_rws) MathError.decision
  val <a href="#val-verifyconfluent">verifyConfluent</a> : budget -&gt; t -&gt; bool
  val <a href="#val-reduce">reduce</a> : t * word -&gt; word
  val <a href="#val-mul">mul</a> : t * word * word -&gt; word
  val <a href="#val-inv">inv</a> : t * word -&gt; word
  val <a href="#val-equalword">equalWord</a> : t * word * word -&gt; bool
  val <a href="#val-orderopt">orderOpt</a> : budget -&gt; t -&gt; (IntInf.int option, int) MathError.decision
  val <a href="#val-enumeratewords">enumerateWords</a> : budget -&gt; t * int -&gt; word list
  val <a href="#val-groupctx">groupCtx</a> : t -&gt; word RingCtx.group_ctx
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

### <a name="type-fp_group"></a>`fp_group`

```sml
type fp_group
```

Finitely presented group handle ([`FP_GROUP.t`](../sig/FP_GROUP.md#type-t), refined via `where type`).

### <a name="type-word"></a>`word`

```sml
type word = int vector
```

Packed signed generator word (`+i` \= `g_i`, `~i` \= `g_i^-1`, `1 <= i <= numGens`).

### <a name="type-ordering"></a>`ordering`

```sml
datatype ordering =
    ShortLex
  | WtLex of int vector
  | WreathProd of int vector
  | Recursive
```

Admissible reduction ordering on the inverse-closed monoid alphabet.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shortlex"></a>`ShortLex` |  | Length-first, then lexicographic order on generator symbols. |
| <a name="con-wtlex"></a>`WtLex` | `int vector` | Positive weight-first, then lexicographic order. |
| <a name="con-wreathprod"></a>`WreathProd` | `int vector` | Wreath-product level ordering for semidirect/polycyclic systems. |
| <a name="con-recursive"></a>`Recursive` |  | Recursive path ordering for monoid strings. |

### <a name="type-rule"></a>`rule`

```sml
type rule = {
  lhs : word,
  rhs : word
}
```

Oriented string rewrite rule `lhs -> rhs` with `lhs > rhs` in the active ordering.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rule.lhs"></a>`lhs` | `word` |  |
| <a name="fld-rule.rhs"></a>`rhs` | `word` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable KBMAG group rewrite system carrying ordering, reduced rules, confluence status, and trie index.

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

## Construction and inspection

### <a name="val-fromfpgroup"></a>`fromFpGroup`

```sml
val fromFpGroup : fp_group * ordering -> t
```

`fromFpGroup (g, ord)` initializes an inverse-closed group rewrite system from [`FP_GROUP.t`](../sig/FP_GROUP.md#type-t) and `ord`.

**Equivalents** Magma V2.30 `RWSGroup`.

### <a name="val-fromrules"></a>`fromRules`

```sml
val fromRules : int * ordering * rule list -> t
```

`fromRules (numGens, ord, rules)` builds a group rewrite system on `numGens` generators with inverse rules.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `numGens < 0` or any symbol is out of range.

### <a name="val-numgenerators"></a>`numGenerators`

```sml
val numGenerators : t -> int
```

`numGenerators rws` returns the number of group generators `n`.

### <a name="val-orderingkind"></a>`orderingKind`

```sml
val orderingKind : t -> ordering
```

`orderingKind rws` returns the reduction ordering of `rws`.

### <a name="val-rules"></a>`rules`

```sml
val rules : t -> rule list
```

`rules rws` returns the current reduced oriented rewrite rules of `rws`.

**Equivalents** Magma V2.30 `Rules`.

### <a name="val-numrules"></a>`numRules`

```sml
val numRules : t -> int
```

`numRules rws` returns the number of rewrite rules currently stored in `rws`.

### <a name="val-isconfluent"></a>`isConfluent`

```sml
val isConfluent : t -> bool
```

`isConfluent rws` returns `true` iff `rws` is certified confluent.

**Equivalents** Magma V2.30 `IsConfluent`.

## Knuth-Bendix completion, reduction, and language queries

### <a name="val-knuthbendix"></a>`knuthBendix`

```sml
val knuthBendix : budget -> t -> (t, partial_rws) MathError.decision
```

`knuthBendix bdg rws` runs KBMAG Knuth-Bendix completion bounded by `#maxRewriteRules bdg`.

Returns `Decided confluentRws` on termination or `Undetermined {reason, partial}` on budget cap.

**Equivalents** Magma V2.30 `RWSGroup` completion; GAP `KnuthBendix`.

### <a name="val-verifyconfluent"></a>`verifyConfluent`

```sml
val verifyConfluent : budget -> t -> bool
```

`verifyConfluent bdg rws` independently checks that every critical-pair overlap of `rules rws` joins.

### <a name="val-reduce"></a>`reduce`

```sml
val reduce : t * word -> word
```

`reduce (rws, w)` computes the normal form of `w` via trie-indexed left-to-right rewriting.

**Equivalents** Magma V2.30 `Reduce`.

### <a name="val-mul"></a>`mul`

```sml
val mul : t * word * word -> word
```

`mul (rws, u, v)` returns `reduce (rws, u * v)`.

### <a name="val-inv"></a>`inv`

```sml
val inv : t * word -> word
```

`inv (rws, w)` returns `reduce (rws, w^-1)`.

### <a name="val-equalword"></a>`equalWord`

```sml
val equalWord : t * word * word -> bool
```

`equalWord (rws, u, v)` compares `reduce (rws, u)` and `reduce (rws, v)` (exact when `isConfluent rws`).

### <a name="val-orderopt"></a>`orderOpt`

```sml
val orderOpt : budget -> t -> (IntInf.int option, int) MathError.decision
```

`orderOpt bdg rws` counts the language of irreducible words of confluent `rws` (`SOME k` or `NONE` if infinite).

Returns `Undetermined` if `rws` is not confluent or DFA size exceeds `#maxFsaStates bdg`.

**Equivalents** Magma V2.30 `Order` on `GrpRWS`.

### <a name="val-enumeratewords"></a>`enumerateWords`

```sml
val enumerateWords : budget -> t * int -> word list
```

`enumerateWords bdg (rws, maxLen)` enumerates all irreducible words of length `<= maxLen` in order.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `maxLen < 0` or `Budget` if count exceeds `#maxCosets bdg`.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : t -> word RingCtx.group_ctx
```

`groupCtx rws` exposes confluent `rws` as a [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

---

<sub>Generated by runedoc from lib/math/group/rws\_group\_sig.sml; do not edit.</sub>
