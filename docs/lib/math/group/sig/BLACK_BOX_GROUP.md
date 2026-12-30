# signature BLACK_BOX_GROUP

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **BLACK_BOX_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/math/group/black\_box\_group\_sig.sml](../../../../../lib/math/group/black_box_group_sig.sml) |

## Synopsis

```sml
signature BLACK_BOX_GROUP
structure BlackBoxGroup :> BLACK_BOX_GROUP where type slp = SlpGroup.slp
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BlackBoxGroup`](../str/BlackBoxGroup.md) | Black-box groups (`H71`) and immutable Celler-Leedham-Green-Murray-Niemeyer-O'Brien Product Replacement (`RandomProcess`) with optional straight-line program ([`SlpGroup.slp`](../sig/SLP_GROUP.md#type-slp)) witness tracking and zero mutable state. | [lib/math/group/black\_box\_group.sml](../../../../../lib/math/group/black_box_group.sml) |

Black-box groups (`H71`) and immutable Product Replacement (`RandomProcess`)
with optional straight-line program ([`SLP_GROUP.slp`](../sig/SLP_GROUP.md#type-slp)) witness tracking.

Implements the Celler-Leedham-Green-Murray-Niemeyer-O'Brien product
replacement algorithm with explicit [`Random.gen`](../../../random/sig/RANDOM.md#type-gen) threading and zero hidden
mutable state.

**Equivalents** Magma V2.30 `H71` (`Black-Box Groups`), `RandomProcess`,
`RandomProcessWithWords`, [`Random`](../../../random/str/Random.md), `IsAbelian`, `NormalClosure`;
GAP 4.12.1 `ProductReplacer`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Product Replacement (\`RandomProcess\`)](#product-replacement-randomprocess) &middot;
[Randomized black-box structural probes](#randomized-black-box-structural-probes)

## Interface

<pre>
signature BLACK_BOX_GROUP =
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
  type <a href="#type-slp">slp</a>
  type 'g <a href="#type-t">t</a>
  type 'g <a href="#type-random_process">random_process</a>
  type 'g <a href="#type-witness">witness</a> = {
    <a href="#fld-witness.elem">elem</a> : 'g,
    <a href="#fld-witness.slp">slp</a> : slp
  }
  type <a href="#type-pr_opts">pr_opts</a> = {
    <a href="#fld-pr_opts.slots">slots</a> : int,
    <a href="#fld-pr_opts.scramblesteps">scrambleSteps</a> : int,
    <a href="#fld-pr_opts.trackslp">trackSlp</a> : bool
  }
  val <a href="#val-defaultpropts">defaultPrOpts</a> : pr_opts
  val <a href="#val-make">make</a> : 'g RingCtx.group_ctx * 'g list -&gt; 'g t
  val <a href="#val-groupctx">groupCtx</a> : 'g t -&gt; 'g RingCtx.group_ctx
  val <a href="#val-generators">generators</a> : 'g t -&gt; 'g list
  val <a href="#val-numgenerators">numGenerators</a> : 'g t -&gt; int
  val <a href="#val-identity">identity</a> : 'g t -&gt; 'g
  val <a href="#val-istrivial">isTrivial</a> : 'g t -&gt; bool
  val <a href="#val-isabelian">isAbelian</a> : 'g t -&gt; bool
  val <a href="#val-initrandomprocess">initRandomProcess</a> : pr_opts -&gt; 'g t * Random.gen -&gt; 'g random_process * Random.gen
  val <a href="#val-random">random</a> : 'g random_process * Random.gen -&gt; 'g * 'g random_process * Random.gen
  val <a href="#val-randomwithslp">randomWithSlp</a> : 'g random_process * Random.gen -&gt; 'g witness * 'g random_process * Random.gen
  val <a href="#val-normalclosuresample">normalClosureSample</a> : budget -&gt; 'g t * 'g list * int * Random.gen -&gt; 'g list * Random.gen
  val <a href="#val-derivedsubgroupsample">derivedSubgroupSample</a> : budget -&gt; 'g t * int * Random.gen -&gt; 'g list * Random.gen
  val <a href="#val-findelementoforder">findElementOfOrder</a> : budget -&gt; 'g t * IntInf.int * int * Random.gen -&gt; 'g witness option * Random.gen
  val <a href="#val-estimateorder">estimateOrder</a> : budget -&gt; MathError.rand_mode -&gt; 'g t * Random.gen -&gt; IntInf.int MathError.verified * Random.gen
  val <a href="#val-centralizersample">centralizerSample</a> : budget -&gt; 'g t * 'g * int * Random.gen -&gt; 'g list * Random.gen
  val <a href="#val-homfromimages">homFromImages</a> : 'a t * 'b RingCtx.group_ctx * 'b list -&gt; ('a witness, 'b) MathMap.hom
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

### <a name="type-slp"></a>`slp`

```sml
type slp
```

Straight-line program handle ([`SLP_GROUP.slp`](../sig/SLP_GROUP.md#type-slp), refined via `where type`).

### <a name="type-t"></a>`t`

```sml
type 'g t
```

Immutable black-box group defined by a [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx) and finite generator list.

### <a name="type-random_process"></a>`random_process`

```sml
type 'g random_process
```

Immutable Product Replacement state holding scrambled generator slots and optional SLPs.

### <a name="type-witness"></a>`witness`

```sml
type 'g witness = {
  elem : 'g,
  slp : slp
}
```

Black-box group element paired with its constructive SLP witness over original generators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-witness.elem"></a>`elem` | `'g` |  |
| <a name="fld-witness.slp"></a>`slp` | `slp` |  |

### <a name="type-pr_opts"></a>`pr_opts`

```sml
type pr_opts = {
  slots : int,
  scrambleSteps : int,
  trackSlp : bool
}
```

Configuration for initializing a Product Replacement process.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pr_opts.slots"></a>`slots` | `int` | Number of product-replacement slots (minimum `max(10, ngens + 2)`). |
| <a name="fld-pr_opts.scramblesteps"></a>`scrambleSteps` | `int` | Initial mixing steps before emitting random elements. |
| <a name="fld-pr_opts.trackslp"></a>`trackSlp` | `bool` | If `true`, maintain exact SLP witnesses alongside every slot. |

### <a name="val-defaultpropts"></a>`defaultPrOpts`

```sml
val defaultPrOpts : pr_opts
```

Default Product Replacement parameters (`slots = 12`, `scrambleSteps = 80`, `trackSlp = false`).

## Construction and inspection

### <a name="val-make"></a>`make`

```sml
val make : 'g RingCtx.group_ctx * 'g list -> 'g t
```

`make (ctx, gens)` builds a black-box group generated by `gens` inside `ctx`.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : 'g t -> 'g RingCtx.group_ctx
```

`groupCtx g` returns the underlying [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

### <a name="val-generators"></a>`generators`

```sml
val generators : 'g t -> 'g list
```

`generators g` returns the defining generating list of `g`.

### <a name="val-numgenerators"></a>`numGenerators`

```sml
val numGenerators : 'g t -> int
```

`numGenerators g` returns the number of generators of `g`.

### <a name="val-identity"></a>`identity`

```sml
val identity : 'g t -> 'g
```

`identity g` returns the identity element of `g`.

### <a name="val-istrivial"></a>`isTrivial`

```sml
val isTrivial : 'g t -> bool
```

`isTrivial g` returns `true` iff every generator of `g` is the identity.

### <a name="val-isabelian"></a>`isAbelian`

```sml
val isAbelian : 'g t -> bool
```

`isAbelian g` returns `true` iff all pairs of generators of `g` commute.

## Product Replacement (\`RandomProcess\`)

### <a name="val-initrandomprocess"></a>`initRandomProcess`

```sml
val initRandomProcess : pr_opts -> 'g t * Random.gen -> 'g random_process * Random.gen
```

`initRandomProcess opts (g, rng)` initializes and mixes an immutable Product Replacement state.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `#slots opts < 2` or `#scrambleSteps opts < 0`.

**Equivalents** Magma V2.30 `RandomProcess`, `RandomProcessWithWords`.

### <a name="val-random"></a>`random`

```sml
val random : 'g random_process * Random.gen -> 'g * 'g random_process * Random.gen
```

`random (proc, rng)` performs one product-replacement step and returns `(elem, proc', rng')`.

**Equivalents** Magma V2.30 [`Random`](../../../random/str/Random.md).

### <a name="val-randomwithslp"></a>`randomWithSlp`

```sml
val randomWithSlp : 'g random_process * Random.gen -> 'g witness * 'g random_process * Random.gen
```

`randomWithSlp (proc, rng)` returns a random element together with its constructive [`slp`](#type-slp) witness.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `proc` was initialized with `trackSlp = false`.

**Equivalents** Magma V2.30 [`Random`](../../../random/str/Random.md) on `RandomProcessWithWords`.

## Randomized black-box structural probes

### <a name="val-normalclosuresample"></a>`normalClosureSample`

```sml
val normalClosureSample : budget -> 'g t * 'g list * int * Random.gen -> 'g list * Random.gen
```

`normalClosureSample bdg (g, subGens, trials, rng)` builds normal-closure generators via random conjugates.

### <a name="val-derivedsubgroupsample"></a>`derivedSubgroupSample`

```sml
val derivedSubgroupSample : budget -> 'g t * int * Random.gen -> 'g list * Random.gen
```

`derivedSubgroupSample bdg (g, trials, rng)` generates random commutators approximating `[g, g]`.

### <a name="val-findelementoforder"></a>`findElementOfOrder`

```sml
val findElementOfOrder : budget -> 'g t * IntInf.int * int * Random.gen -> 'g witness option * Random.gen
```

`findElementOfOrder bdg (g, targetOrder, trials, rng)` searches for an element of exact order `targetOrder`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `targetOrder <= 0` or `trials < 0`.

### <a name="val-estimateorder"></a>`estimateOrder`

```sml
val estimateOrder : budget -> MathError.rand_mode -> 'g t * Random.gen -> IntInf.int MathError.verified * Random.gen
```

`estimateOrder bdg mode (g, rng)` estimates or verifies the order of finite black-box group `g`.

Returns [`MathError.Probable`](../../algebra/sig/MATH_ERROR.md#con-probable) under [`MathError.MonteCarlo`](../../algebra/sig/MATH_ERROR.md#con-montecarlo) and [`MathError.Proven`](../../algebra/sig/MATH_ERROR.md#con-proven) only when
verified by complete closure within `bdg`.

### <a name="val-centralizersample"></a>`centralizerSample`

```sml
val centralizerSample : budget -> 'g t * 'g * int * Random.gen -> 'g list * Random.gen
```

`centralizerSample bdg (g, x, trials, rng)` computes elements commuting with `x` via involution/order tricks.

### <a name="val-homfromimages"></a>`homFromImages`

```sml
val homFromImages : 'a t * 'b RingCtx.group_ctx * 'b list -> ('a witness, 'b) MathMap.hom
```

`homFromImages (g, dst, images)` builds a homomorphism evaluating constructive witnesses in `dst`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `length images <> numGenerators g`.

---

<sub>Generated by runedoc from lib/math/group/black\_box\_group\_sig.sml; do not edit.</sub>
