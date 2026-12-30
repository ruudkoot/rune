# signature MAGMA_GRP_RWS

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_RWS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_rws\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_rws_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_RWS
structure MagmaGrpRWS :> MAGMA_GRP_RWS where type fp_grp = FpGroup.t and type grp = RwsGroup.t and type ordering = RwsGroup.ordering
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpRWS`](../str/MagmaGrpRWS.md) | Magma V2.30 rewrite-system group compatibility facade (`H83`). | [lib/compat/magma/group/magma\_grp\_rws.sml](../../../../../lib/compat/magma/group/magma_grp_rws.sml) |

Magma V2.30 rewrite-system group compatibility facade (`H83`).

**Equivalents** Magma V2.30 `H83` (`Groups Defined by Rewrite Systems`),
[`RWSGroup`](#val-rwsgroup), [`IsConfluent`](#val-isconfluent), [`Rules`](#val-rules), [`Reduce`](#val-reduce), `Order`.

## Interface

<pre>
signature MAGMA_GRP_RWS =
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
  type <a href="#type-fp_grp">fp_grp</a>
  type <a href="#type-grp">grp</a>
  type <a href="#type-ordering">ordering</a>
  type <a href="#type-word">word</a> = int vector
  type <a href="#type-rule">rule</a> = {<a href="#fld-rule.lhs">lhs</a> : word, <a href="#fld-rule.rhs">rhs</a> : word}
  val <a href="#val-rwsgroup">RWSGroup</a> : budget -&gt; fp_grp * ordering -&gt; (grp, {<a href="#fld-rwsgroup.system">system</a> : grp, <a href="#fld-rwsgroup.processedpairs">processedPairs</a> : int}) MathError.decision
  val <a href="#val-isconfluent">IsConfluent</a> : grp -&gt; bool
  val <a href="#val-rules">Rules</a> : grp -&gt; rule list
  val <a href="#val-reduce">Reduce</a> : grp * word -&gt; word
  val <a href="#val-equalword">EqualWord</a> : grp * word * word -&gt; bool
  val <a href="#val-orderopt">OrderOpt</a> : budget -&gt; grp -&gt; (IntInf.int option, int) MathError.decision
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

### <a name="type-fp_grp"></a>`fp_grp`

```sml
type fp_grp
```

Finitely presented group handle ([`FP_GROUP.t`](../../../math/group/sig/FP_GROUP.md#type-t), refined via `where type`).

### <a name="type-grp"></a>`grp`

```sml
type grp
```

Group rewrite system handle ([`RWS_GROUP.t`](../../../math/group/sig/RWS_GROUP.md#type-t), refined via `where type`).

### <a name="type-ordering"></a>`ordering`

```sml
type ordering
```

Reduction ordering tag ([`RWS_GROUP.ordering`](../../../math/group/sig/RWS_GROUP.md#type-ordering), refined via `where type`).

### <a name="type-word"></a>`word`

```sml
type word = int vector
```

Packed signed generator word.

### <a name="type-rule"></a>`rule`

```sml
type rule = {lhs : word, rhs : word}
```

Oriented rewrite rule `{lhs, rhs}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rule.lhs"></a>`lhs` | `word` |  |
| <a name="fld-rule.rhs"></a>`rhs` | `word` |  |

### <a name="val-rwsgroup"></a>`RWSGroup`

```sml
val RWSGroup : budget -> fp_grp * ordering -> (grp, {system : grp, processedPairs : int}) MathError.decision
```

`RWSGroup bdg (g, ord)` constructs and runs bounded Knuth-Bendix completion on `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rwsgroup.system"></a>`system` | `grp` |  |
| <a name="fld-rwsgroup.processedpairs"></a>`processedPairs` | `int` |  |

### <a name="val-isconfluent"></a>`IsConfluent`

```sml
val IsConfluent : grp -> bool
```

`IsConfluent rws` returns `true` iff `rws` is confluent.

### <a name="val-rules"></a>`Rules`

```sml
val Rules : grp -> rule list
```

`Rules rws` returns the oriented rewrite rules of `rws`.

### <a name="val-reduce"></a>`Reduce`

```sml
val Reduce : grp * word -> word
```

`Reduce (rws, w)` computes the normal form of `w` under `rws`.

### <a name="val-equalword"></a>`EqualWord`

```sml
val EqualWord : grp * word * word -> bool
```

`EqualWord (rws, u, v)` compares normal forms of `u` and `v`.

### <a name="val-orderopt"></a>`OrderOpt`

```sml
val OrderOpt : budget -> grp -> (IntInf.int option, int) MathError.decision
```

`OrderOpt bdg rws` returns `Decided (SOME |rws|)` if finite or `Decided NONE` if infinite.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_rws\_sig.sml; do not edit.</sub>
