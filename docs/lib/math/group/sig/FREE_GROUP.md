# signature FREE_GROUP

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **FREE_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/math/group/free\_group\_sig.sml](../../../../../lib/math/group/free_group_sig.sml) |

## Synopsis

```sml
signature FREE_GROUP
structure FreeGroup :> FREE_GROUP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FreeGroup`](../str/FreeGroup.md) | Free groups (Magma V2.30 Chapter `H78`) with freely reduced words, cyclically reduced conjugacy, Nielsen reduction, and Stallings graph foldings. | [lib/math/group/free\_group.sml](../../../../../lib/math/group/free_group.sml) |

Free groups (`H78`) with reduced words, cyclically reduced conjugacy,
Nielsen reduction, and Stallings graph foldings.

Represents words as packed signed `int vector`s (`+i` \= `x_i`, `~i` \=
`x_i^-1`, `1 <= i <= rank`) and decides subgroup membership, index,
intersection, and free-group automorphisms via Stallings graphs.

**Equivalents** Magma V2.30 `H78` (`Free Groups`), [`FreeGroup`](../str/FreeGroup.md), `IsConjugate`,
`ExponentSum`, `NielsenReduction`; GAP 4.12.1 [`FreeGroup`](../str/FreeGroup.md), `CyclicallyReducedWord`.

## Contents

[Types](#types) &middot;
[Free group and word construction](#free-group-and-word-construction) &middot;
[Free group arithmetic, conjugacy, and evaluation](#free-group-arithmetic-conjugacy-and-evaluation) &middot;
[Nielsen reduction and Stallings graph foldings](#nielsen-reduction-and-stallings-graph-foldings)

## Interface

<pre>
signature FREE_GROUP =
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
  type <a href="#type-t">t</a>
  eqtype <a href="#type-word">word</a>
  type <a href="#type-subgroup">subgroup</a>
  val <a href="#val-make">make</a> : int -&gt; t
  val <a href="#val-makenamed">makeNamed</a> : string list -&gt; t
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-generatornames">generatorNames</a> : t -&gt; string vector
  val <a href="#val-identity">identity</a> : t -&gt; word
  val <a href="#val-generator">generator</a> : t * int -&gt; word
  val <a href="#val-generators">generators</a> : t -&gt; word list
  val <a href="#val-fromraw">fromRaw</a> : t * int vector -&gt; word
  val <a href="#val-toraw">toRaw</a> : word -&gt; int vector
  val <a href="#val-length">length</a> : word -&gt; int
  val <a href="#val-isidentity">isIdentity</a> : word -&gt; bool
  val <a href="#val-mul">mul</a> : word * word -&gt; word
  val <a href="#val-inv">inv</a> : word -&gt; word
  val <a href="#val-pow">pow</a> : word * IntInf.int -&gt; word
  val <a href="#val-conjugate">conjugate</a> : word * word -&gt; word
  val <a href="#val-commutator">commutator</a> : word * word -&gt; word
  val <a href="#val-cyclicallyreduce">cyclicallyReduce</a> : word -&gt; {<a href="#fld-cyclicallyreduce.reduced">reduced</a> : word, <a href="#fld-cyclicallyreduce.conjugator">conjugator</a> : word}
  val <a href="#val-isconjugate">isConjugate</a> : word * word -&gt; word option
  val <a href="#val-exponentsum">exponentSum</a> : word * int -&gt; IntInf.int
  val <a href="#val-tostring">toString</a> : t * word -&gt; string
  val <a href="#val-groupctx">groupCtx</a> : t -&gt; word RingCtx.group_ctx
  val <a href="#val-evalin">evalIn</a> : 'g RingCtx.group_ctx -&gt; word * 'g vector -&gt; 'g
  val <a href="#val-homfromimages">homFromImages</a> : t * 'g RingCtx.group_ctx * 'g vector -&gt; (word, 'g) MathMap.hom
  val <a href="#val-nielsenbasis">nielsenBasis</a> : budget -&gt; t * word list -&gt; word list
  val <a href="#val-subgroupfromgens">subgroupFromGens</a> : budget -&gt; t * word list -&gt; subgroup
  val <a href="#val-subgrouprank">subgroupRank</a> : subgroup -&gt; int
  val <a href="#val-subgroupbasis">subgroupBasis</a> : subgroup -&gt; word list
  val <a href="#val-subgroupmember">subgroupMember</a> : subgroup * word -&gt; bool
  val <a href="#val-subgroupindex">subgroupIndex</a> : subgroup -&gt; IntInf.int option
  val <a href="#val-subgroupintersect">subgroupIntersect</a> : budget -&gt; subgroup * subgroup -&gt; subgroup
  val <a href="#val-isfreeautomorphism">isFreeAutomorphism</a> : budget -&gt; t * word vector -&gt; bool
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

### <a name="type-t"></a>`t`

```sml
type t
```

Free group `F_n` of rank `n >= 0` with optional generator display names.

### <a name="type-word"></a>`word`

```sml
eqtype word
```

Freely reduced word stored as a canonical signed `int vector` (`+i` \= `x_i`, `~i` \= `x_i^-1`).

### <a name="type-subgroup"></a>`subgroup`

```sml
type subgroup
```

Finitely generated subgroup of `F_n` represented by its canonical Stallings folded graph.

## Free group and word construction

### <a name="val-make"></a>`make`

```sml
val make : int -> t
```

`make n` constructs the free group `F_n` on `n >= 0` generators `"x1", ..., "xn"`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 `FreeGroup(n)`.

### <a name="val-makenamed"></a>`makeNamed`

```sml
val makeNamed : string list -> t
```

`makeNamed names` constructs a free group with explicit generator names `names`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any name is empty or duplicated.

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank g` returns the number of free generators `n`.

### <a name="val-generatornames"></a>`generatorNames`

```sml
val generatorNames : t -> string vector
```

`generatorNames g` returns the vector of generator names.

### <a name="val-identity"></a>`identity`

```sml
val identity : t -> word
```

`identity g` returns the empty reduced word.

### <a name="val-generator"></a>`generator`

```sml
val generator : t * int -> word
```

`generator (g, i)` returns the 1-based generator `x_i` (`1 <= i <= rank g`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `i < 1` or `i > rank g`.

### <a name="val-generators"></a>`generators`

```sml
val generators : t -> word list
```

`generators g` returns `[x_1, ..., x_n]`.

### <a name="val-fromraw"></a>`fromRaw`

```sml
val fromRaw : t * int vector -> word
```

`fromRaw (g, letters)` validates letters in `[-rank g, rank g] \ {0}` and freely reduces them.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any letter is `0` or out of range.

### <a name="val-toraw"></a>`toRaw`

```sml
val toRaw : word -> int vector
```

`toRaw w` extracts the reduced signed `int vector` of `w`.

### <a name="val-length"></a>`length`

```sml
val length : word -> int
```

`length w` returns the reduced word length of `w`.

### <a name="val-isidentity"></a>`isIdentity`

```sml
val isIdentity : word -> bool
```

`isIdentity w` returns `true` iff `w` is the empty word.

## Free group arithmetic, conjugacy, and evaluation

### <a name="val-mul"></a>`mul`

```sml
val mul : word * word -> word
```

`mul (u, v)` returns the freely reduced product `u * v`.

### <a name="val-inv"></a>`inv`

```sml
val inv : word -> word
```

`inv w` returns the freely reduced inverse `w^-1`.

### <a name="val-pow"></a>`pow`

```sml
val pow : word * IntInf.int -> word
```

`pow (w, k)` returns `w^k` for signed integer `k`.

### <a name="val-conjugate"></a>`conjugate`

```sml
val conjugate : word * word -> word
```

`conjugate (u, v)` returns the freely reduced conjugate `v^-1 * u * v`.

### <a name="val-commutator"></a>`commutator`

```sml
val commutator : word * word -> word
```

`commutator (u, v)` returns the freely reduced commutator `u^-1 * v^-1 * u * v`.

### <a name="val-cyclicallyreduce"></a>`cyclicallyReduce`

```sml
val cyclicallyReduce : word -> {reduced : word, conjugator : word}
```

`cyclicallyReduce w` decomposes `w = conjugator * reduced * conjugator^-1` with `reduced` cyclically reduced.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cyclicallyreduce.reduced"></a>`reduced` | `word` |  |
| <a name="fld-cyclicallyreduce.conjugator"></a>`conjugator` | `word` |  |

### <a name="val-isconjugate"></a>`isConjugate`

```sml
val isConjugate : word * word -> word option
```

`isConjugate (u, v)` returns `SOME c` with `c^-1 * u * c = v` in `F_n`, or `NONE`.

**Equivalents** Magma V2.30 `IsConjugate` on `GrpFree`.

### <a name="val-exponentsum"></a>`exponentSum`

```sml
val exponentSum : word * int -> IntInf.int
```

`exponentSum (w, i)` returns the net exponent sum of 1-based generator `i` in `w`.

**Equivalents** Magma V2.30 `ExponentSum`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : t * word -> string
```

`toString (g, w)` formats `w` in standard ASCII multiplicative notation (e.g. `"x1 * x2^-1"`).

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : t -> word RingCtx.group_ctx
```

`groupCtx g` exposes `F_n` as a first-class [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

### <a name="val-evalin"></a>`evalIn`

```sml
val evalIn : 'g RingCtx.group_ctx -> word * 'g vector -> 'g
```

`evalIn ctx (w, images)` evaluates `w` at `images` in arbitrary [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `images` is too short for `w`.

### <a name="val-homfromimages"></a>`homFromImages`

```sml
val homFromImages : t * 'g RingCtx.group_ctx * 'g vector -> (word, 'g) MathMap.hom
```

`homFromImages (g, dst, images)` builds the universal free-group homomorphism `F_n -> dst`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length images <> rank g`.

## Nielsen reduction and Stallings graph foldings

### <a name="val-nielsenbasis"></a>`nielsenBasis`

```sml
val nielsenBasis : budget -> t * word list -> word list
```

`nielsenBasis bdg (g, gens)` computes a Nielsen-reduced free basis of `<gens> <= F_n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if reduction exceeds `bdg`.

### <a name="val-subgroupfromgens"></a>`subgroupFromGens`

```sml
val subgroupFromGens : budget -> t * word list -> subgroup
```

`subgroupFromGens bdg (g, gens)` folds the rose of `gens` into a canonical Stallings graph.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if vertex count exceeds `#maxFsaStates bdg`.

### <a name="val-subgrouprank"></a>`subgroupRank`

```sml
val subgroupRank : subgroup -> int
```

`subgroupRank h` returns the exact free rank of finitely generated subgroup `h`.

### <a name="val-subgroupbasis"></a>`subgroupBasis`

```sml
val subgroupBasis : subgroup -> word list
```

`subgroupBasis h` extracts a free generating basis of `h` from a spanning tree of its Stallings graph.

### <a name="val-subgroupmember"></a>`subgroupMember`

```sml
val subgroupMember : subgroup * word -> bool
```

`subgroupMember (h, w)` decides exact membership `w in h` by tracing `w` on the Stallings graph.

### <a name="val-subgroupindex"></a>`subgroupIndex`

```sml
val subgroupIndex : subgroup -> IntInf.int option
```

`subgroupIndex h` returns `SOME [F_n : h]` when `h` has finite index (all vertices complete), else `NONE`.

### <a name="val-subgroupintersect"></a>`subgroupIntersect`

```sml
val subgroupIntersect : budget -> subgroup * subgroup -> subgroup
```

`subgroupIntersect bdg (h1, h2)` computes `h1 cap h2` via the pullback Stallings graph.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if product graph exceeds `#maxFsaStates bdg`.

### <a name="val-isfreeautomorphism"></a>`isFreeAutomorphism`

```sml
val isFreeAutomorphism : budget -> t * word vector -> bool
```

`isFreeAutomorphism bdg (g, images)` decides whether `x_i |-> images[i - 1]` defines an automorphism of `F_n`.

---

<sub>Generated by runedoc from lib/math/group/free\_group\_sig.sml; do not edit.</sub>
