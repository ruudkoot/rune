# signature MAGMA_GRP_BB

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_BB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_BB
structure MagmaGrpBB :> MAGMA_GRP_BB where type 'g grp = 'g BlackBoxGroup.t and type 'g proc = 'g BlackBoxGroup.random_process and type slp = SlpGroup.slp
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpBB`](../str/MagmaGrpBB.md) | Magma V2.30 typed black-box group and Product Replacement facade (`H71`). | [lib/compat/magma/group/magma\_grp.sml](../../../../../lib/compat/magma/group/magma_grp.sml) |

Magma V2.30 typed black-box group and Product Replacement facade (`H71`).

**Equivalents** Magma V2.30 `H71` (`Black-Box Groups`), [`RandomProcess`](#val-randomprocess),
[`RandomProcessWithWords`](#val-randomprocesswithwords), [`Random`](#val-random), [`IsAbelian`](#val-isabelian), [`NormalClosure`](#val-normalclosure).

## Interface

<pre>
signature MAGMA_GRP_BB =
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
  type 'g <a href="#type-grp">grp</a>
  type 'g <a href="#type-proc">proc</a>
  type <a href="#type-slp">slp</a>
  val <a href="#val-blackboxgroup">BlackBoxGroup</a> : 'g RingCtx.group_ctx * 'g list -&gt; 'g grp
  val <a href="#val-generators">Generators</a> : 'g grp -&gt; 'g list
  val <a href="#val-isabelian">IsAbelian</a> : 'g grp -&gt; bool
  val <a href="#val-randomprocess">RandomProcess</a> : {<a href="#fld-randomprocess.slots">Slots</a> : int, <a href="#fld-randomprocess.scramble">Scramble</a> : int} -&gt; 'g grp * Random.gen -&gt; 'g proc * Random.gen
  val <a href="#val-randomprocesswithwords">RandomProcessWithWords</a> : {<a href="#fld-randomprocesswithwords.slots">Slots</a> : int, <a href="#fld-randomprocesswithwords.scramble">Scramble</a> : int} -&gt; 'g grp * Random.gen -&gt; 'g proc * Random.gen
  val <a href="#val-random">Random</a> : 'g proc * Random.gen -&gt; 'g * 'g proc * Random.gen
  val <a href="#val-randomwithword">RandomWithWord</a> : 'g proc * Random.gen -&gt; 'g * slp * 'g proc * Random.gen
  val <a href="#val-normalclosure">NormalClosure</a> : budget -&gt; 'g grp * 'g list * int * Random.gen -&gt; 'g list * Random.gen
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

### <a name="type-grp"></a>`grp`

```sml
type 'g grp
```

Black-box group ([`BLACK_BOX_GROUP.t`](../../../math/group/sig/BLACK_BOX_GROUP.md#type-t), refined via `where type`).

### <a name="type-proc"></a>`proc`

```sml
type 'g proc
```

Product Replacement process ([`BLACK_BOX_GROUP.random_process`](../../../math/group/sig/BLACK_BOX_GROUP.md#type-random_process), refined via `where type`).

### <a name="type-slp"></a>`slp`

```sml
type slp
```

Straight-line program witness ([`SLP_GROUP.slp`](../../../math/group/sig/SLP_GROUP.md#type-slp), refined via `where type`).

### <a name="val-blackboxgroup"></a>`BlackBoxGroup`

```sml
val BlackBoxGroup : 'g RingCtx.group_ctx * 'g list -> 'g grp
```

`BlackBoxGroup (ctx, gens)` creates a black-box group over `ctx`.

### <a name="val-generators"></a>`Generators`

```sml
val Generators : 'g grp -> 'g list
```

`Generators g` returns the defining generators of `g`.

### <a name="val-isabelian"></a>`IsAbelian`

```sml
val IsAbelian : 'g grp -> bool
```

`IsAbelian g` returns `true` iff all generators commute.

### <a name="val-randomprocess"></a>`RandomProcess`

```sml
val RandomProcess : {Slots : int, Scramble : int} -> 'g grp * Random.gen -> 'g proc * Random.gen
```

`RandomProcess opts (g, rng)` initializes an immutable Product Replacement process.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-randomprocess.slots"></a>`Slots` | `int` |  |
| <a name="fld-randomprocess.scramble"></a>`Scramble` | `int` |  |

### <a name="val-randomprocesswithwords"></a>`RandomProcessWithWords`

```sml
val RandomProcessWithWords : {Slots : int, Scramble : int} -> 'g grp * Random.gen -> 'g proc * Random.gen
```

`RandomProcessWithWords opts (g, rng)` initializes a Product Replacement process with SLP tracking.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-randomprocesswithwords.slots"></a>`Slots` | `int` |  |
| <a name="fld-randomprocesswithwords.scramble"></a>`Scramble` | `int` |  |

### <a name="val-random"></a>`Random`

```sml
val Random : 'g proc * Random.gen -> 'g * 'g proc * Random.gen
```

`Random (p, rng)` returns `(elem, p', rng')` from Product Replacement process `p`.

### <a name="val-randomwithword"></a>`RandomWithWord`

```sml
val RandomWithWord : 'g proc * Random.gen -> 'g * slp * 'g proc * Random.gen
```

`RandomWithWord (p, rng)` returns `(elem, slp, p', rng')` from a word-tracking process `p`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `p` does not track SLPs.

### <a name="val-normalclosure"></a>`NormalClosure`

```sml
val NormalClosure : budget -> 'g grp * 'g list * int * Random.gen -> 'g list * Random.gen
```

`NormalClosure bdg (g, subGens, trials, rng)` samples normal-closure generators in `g`.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_sig.sml; do not edit.</sub>
