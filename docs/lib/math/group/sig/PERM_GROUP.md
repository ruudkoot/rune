# signature PERM_GROUP

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **PERM_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 68 of 68 entries documented |
| Tests | not listed |
| Source | [lib/math/group/perm\_group\_sig.sml](../../../../../lib/math/group/perm_group_sig.sml) |

## Synopsis

```sml
signature PERM_GROUP
structure PermGroup :> PERM_GROUP where type bsgs = Bsgs.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PermGroup`](../str/PermGroup.md) | Finite right-action permutation groups (`H65`) with immutable BSGS handles, orbits, Atkinson minimal block systems, actions, homomorphisms, and group products. Zero mutable `ref` caches. | [lib/math/group/perm\_group.sml](../../../../../lib/math/group/perm_group.sml) |

Finite right-action permutation groups (`H65`) with immutable BSGS handles,
orbits, Atkinson block systems, actions, and constructors.

Zero hidden `ref` caches: every [`t`](#type-t) carries its validated [`BSGS.t`](../sig/BSGS.md#type-t), exact
order, and [`MathError.provenance`](../../algebra/sig/MATH_ERROR.md#type-provenance). Supports orbits, blocks, primitivity,
coset/G-set actions, and direct, wreath, subdirect, and semidirect products.

**Equivalents** Magma V2.30 `H65` (`Permutation Groups`), `PermutationGroup`,
`SymmetricGroup`, `AlternatingGroup`, `CyclicGroup`, `DihedralGroup`,
`Orbit`, `Orbits`, `MinimalPartitions`, `IsTransitive`, `IsPrimitive`,
`OrbitAction`, `BlocksAction`, `CosetAction`, `DirectProduct`,
`WreathProduct`.

## Contents

[Types](#types) &middot;
[Construction and verification](#construction-and-verification) &middot;
[Standard permutation group constructors](#standard-permutation-group-constructors) &middot;
[Inspection and predicates](#inspection-and-predicates) &middot;
[Orbits, stabilizers, blocks, primitivity, and actions](#orbits-stabilizers-blocks-primitivity-and-actions) &middot;
[Subgroups, quotients, products, and homomorphisms](#subgroups-quotients-products-and-homomorphisms)

## Interface

<pre>
signature PERM_GROUP =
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
  type <a href="#type-bsgs">bsgs</a>
  type <a href="#type-t">t</a>
  type <a href="#type-block_system">block_system</a> = {
    <a href="#fld-block_system.blocks">blocks</a> : int list list,
    <a href="#fld-block_system.blockof">blockOf</a> : int vector
  }
  type 'pt <a href="#type-gset">gset</a> = {
    <a href="#fld-gset.points">points</a> : 'pt vector,
    <a href="#fld-gset.action">action</a> : 'pt * Perm.t -&gt; 'pt,
    <a href="#fld-gset.compare">compare</a> : 'pt * 'pt -&gt; order
  }
  type <a href="#type-action_result">action_result</a> = {
    <a href="#fld-action_result.image">image</a> : t,
    <a href="#fld-action_result.hom">hom</a> : (Perm.t, Perm.t) MathMap.hom,
    <a href="#fld-action_result.kernel">kernel</a> : t
  }
  val <a href="#val-fromgens">fromGens</a> : budget -&gt; int * Perm.t list -&gt; t
  val <a href="#val-fromgensmode">fromGensMode</a> : budget -&gt; MathError.rand_mode -&gt; int * Perm.t list * Random.gen -&gt; t * Random.gen
  val <a href="#val-fromgensunverified">fromGensUnverified</a> : budget -&gt; int * Perm.t list * Random.gen -&gt; t * Random.gen
  val <a href="#val-verifybsgs">verifyBsgs</a> : budget -&gt; t -&gt; t
  val <a href="#val-frombsgs">fromBsgs</a> : Perm.t list * bsgs * MathError.provenance -&gt; t
  val <a href="#val-trivial">trivial</a> : int -&gt; t
  val <a href="#val-sym">sym</a> : int -&gt; t
  val <a href="#val-alt">alt</a> : int -&gt; t
  val <a href="#val-cyclic">cyclic</a> : int -&gt; t
  val <a href="#val-dihedral">dihedral</a> : int -&gt; t
  val <a href="#val-elementaryabelian">elementaryAbelian</a> : int * int -&gt; t
  val <a href="#val-klein4">klein4</a> : unit -&gt; t
  val <a href="#val-degree">degree</a> : t -&gt; int
  val <a href="#val-generators">generators</a> : t -&gt; Perm.t list
  val <a href="#val-bsgs">bsgs</a> : t -&gt; bsgs
  val <a href="#val-provenance">provenance</a> : t -&gt; MathError.provenance
  val <a href="#val-order">order</a> : t -&gt; IntInf.int
  val <a href="#val-base">base</a> : t -&gt; int list
  val <a href="#val-stronggens">strongGens</a> : t -&gt; Perm.t list
  val <a href="#val-istrivial">isTrivial</a> : t -&gt; bool
  val <a href="#val-isabelian">isAbelian</a> : t -&gt; bool
  val <a href="#val-iscyclic">isCyclic</a> : t -&gt; bool
  val <a href="#val-issymmetric">isSymmetric</a> : t -&gt; bool
  val <a href="#val-isalternating">isAlternating</a> : t -&gt; bool
  val <a href="#val-member">member</a> : t * Perm.t -&gt; bool
  val <a href="#val-equal">equal</a> : t * t -&gt; bool
  val <a href="#val-issubgroup">isSubgroup</a> : t * t -&gt; bool
  val <a href="#val-isnormal">isNormal</a> : t * t -&gt; bool
  val <a href="#val-index">index</a> : t * t -&gt; IntInf.int
  val <a href="#val-random">random</a> : t * Random.gen -&gt; Perm.t * Random.gen
  val <a href="#val-elements">elements</a> : budget -&gt; t -&gt; Perm.t list
  val <a href="#val-groupctx">groupCtx</a> : t -&gt; Perm.t RingCtx.group_ctx
  val <a href="#val-orbit">orbit</a> : t * int -&gt; int list
  val <a href="#val-orbits">orbits</a> : t -&gt; int list list
  val <a href="#val-istransitive">isTransitive</a> : t -&gt; bool
  val <a href="#val-transitivity">transitivity</a> : t -&gt; int
  val <a href="#val-isregular">isRegular</a> : t -&gt; bool
  val <a href="#val-issemiregular">isSemiregular</a> : t -&gt; bool
  val <a href="#val-isfrobenius">isFrobenius</a> : t -&gt; bool
  val <a href="#val-stabilizer">stabilizer</a> : budget -&gt; t * int -&gt; t
  val <a href="#val-pointwisestabilizer">pointwiseStabilizer</a> : budget -&gt; t * int list -&gt; t
  val <a href="#val-minimalblocks">minimalBlocks</a> : t -&gt; block_system list
  val <a href="#val-allblocks">allBlocks</a> : budget -&gt; t -&gt; block_system list
  val <a href="#val-isprimitive">isPrimitive</a> : t -&gt; bool
  val <a href="#val-actiononorbit">actionOnOrbit</a> : budget -&gt; t * int list -&gt; action_result
  val <a href="#val-actiononblocks">actionOnBlocks</a> : budget -&gt; t * block_system -&gt; action_result
  val <a href="#val-actiononcosets">actionOnCosets</a> : budget -&gt; t * t -&gt; {
    <a href="#fld-actiononcosets.image">image</a> : t,
    <a href="#fld-actiononcosets.hom">hom</a> : (Perm.t, Perm.t) MathMap.hom,
    <a href="#fld-actiononcosets.kernel">kernel</a> : t,
    <a href="#fld-actiononcosets.transversals">transversals</a> : Perm.t vector
  }
  val <a href="#val-actionongset">actionOnGSet</a> : budget -&gt; t * 'pt gset -&gt; action_result
  val <a href="#val-regularaction">regularAction</a> : budget -&gt; t -&gt; {<a href="#fld-regularaction.image">image</a> : t, <a href="#fld-regularaction.iso">iso</a> : (Perm.t, Perm.t) MathMap.iso}
  val <a href="#val-reducedegree">reduceDegree</a> : budget -&gt; t -&gt; {<a href="#fld-reducedegree.image">image</a> : t, <a href="#fld-reducedegree.iso">iso</a> : (Perm.t, Perm.t) MathMap.iso}
  val <a href="#val-subgroup">subgroup</a> : budget -&gt; t * Perm.t list -&gt; t
  val <a href="#val-conjugatesubgroup">conjugateSubgroup</a> : budget -&gt; t * Perm.t -&gt; t
  val <a href="#val-normalclosure">normalClosure</a> : budget -&gt; t * t -&gt; t
  val <a href="#val-commutatorsubgroup">commutatorSubgroup</a> : budget -&gt; t * t -&gt; t
  val <a href="#val-quotient">quotient</a> : budget -&gt; t * t -&gt; {<a href="#fld-quotient.quot">quot</a> : t, <a href="#fld-quotient.hom">hom</a> : (Perm.t, Perm.t) MathMap.hom}
  val <a href="#val-directproduct">directProduct</a> : budget -&gt; t list -&gt; {
    <a href="#fld-directproduct.group">group</a> : t,
    <a href="#fld-directproduct.embeddings">embeddings</a> : (Perm.t, Perm.t) MathMap.hom list,
    <a href="#fld-directproduct.projections">projections</a> : (Perm.t, Perm.t) MathMap.hom list
  }
  val <a href="#val-wreathproduct">wreathProduct</a> : budget -&gt; t * t -&gt; t
  val <a href="#val-wreathproductproductaction">wreathProductProductAction</a> : budget -&gt; t * t -&gt; t
  val <a href="#val-subdirectproduct">subdirectProduct</a> : budget -&gt; t * t * (Perm.t, Perm.t) MathMap.hom * (Perm.t, Perm.t) MathMap.hom -&gt; t
  val <a href="#val-semidirectproduct">semidirectProduct</a> : budget -&gt; t * t * (Perm.t * Perm.t -&gt; Perm.t) -&gt; t
  val <a href="#val-homfromimages">homFromImages</a> : budget -&gt; t * 'g RingCtx.group_ctx * 'g list -&gt; (Perm.t, 'g) MathMap.hom
  val <a href="#val-homkernel">homKernel</a> : budget -&gt; t * (Perm.t, 'g) MathMap.hom * ('g * 'g -&gt; bool) -&gt; t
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

### <a name="type-bsgs"></a>`bsgs`

```sml
type bsgs
```

Base and strong generating set ([`BSGS.t`](../sig/BSGS.md#type-t), refined via `where type`).

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable permutation group handle carrying degree, generators, BSGS, order, and provenance.

### <a name="type-block_system"></a>`block_system`

```sml
type block_system = {
  blocks : int list list,
  blockOf : int vector
}
```

Block system partitioning `{1, ..., n}` into blocks of equal size.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-block_system.blocks"></a>`blocks` | `int list list` | Sorted list of disjoint blocks covering `{1, ..., n}`. |
| <a name="fld-block_system.blockof"></a>`blockOf` | `int vector` | 0-based map sending point `i - 1` to its 0-based block index. |

### <a name="type-gset"></a>`gset`

```sml
type 'pt gset = {
  points : 'pt vector,
  action : 'pt * Perm.t -> 'pt,
  compare : 'pt * 'pt -> order
}
```

Right G-set action of a permutation group on an arbitrary ordered point type `'pt`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gset.points"></a>`points` | `'pt vector` |  |
| <a name="fld-gset.action"></a>`action` | `'pt * Perm.t -> 'pt` |  |
| <a name="fld-gset.compare"></a>`compare` | `'pt * 'pt -> order` |  |

### <a name="type-action_result"></a>`action_result`

```sml
type action_result = {
  image : t,
  hom : (Perm.t, Perm.t) MathMap.hom,
  kernel : t
}
```

Result of a transitive or block/coset/G-set action homomorphism.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-action_result.image"></a>`image` | `t` |  |
| <a name="fld-action_result.hom"></a>`hom` | `(Perm.t, Perm.t) MathMap.hom` |  |
| <a name="fld-action_result.kernel"></a>`kernel` | `t` |  |

## Construction and verification

### <a name="val-fromgens"></a>`fromGens`

```sml
val fromGens : budget -> int * Perm.t list -> t
```

`fromGens bdg (n, gens)` builds an unconditionally verified (`Proven`) permutation group on `{1, ..., n}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on invalid degree or generators.

**Equivalents** Magma V2.30 `PermutationGroup`.

### <a name="val-fromgensmode"></a>`fromGensMode`

```sml
val fromGensMode : budget -> MathError.rand_mode -> int * Perm.t list * Random.gen -> t * Random.gen
```

`fromGensMode bdg mode (n, gens, rng)` builds a permutation group using `mode` (`LasVegas` or `MonteCarlo`).

### <a name="val-fromgensunverified"></a>`fromGensUnverified`

```sml
val fromGensUnverified : budget -> int * Perm.t list * Random.gen -> t * Random.gen
```

`fromGensUnverified bdg (n, gens, rng)` builds a fast `Probable` handle via randomized Schreier-Sims.

**Equivalents** Magma V2.30 `RandomSchreier`.

### <a name="val-verifybsgs"></a>`verifyBsgs`

```sml
val verifyBsgs : budget -> t -> t
```

`verifyBsgs bdg g` upgrades a `Probable` handle to `Proven` via exact Sims verification.

**Equivalents** Magma V2.30 `Verify`.

### <a name="val-frombsgs"></a>`fromBsgs`

```sml
val fromBsgs : Perm.t list * bsgs * MathError.provenance -> t
```

`fromBsgs (gens, chain, prov)` constructs an immutable handle from a precomputed [`bsgs`](#val-bsgs).

## Standard permutation group constructors

### <a name="val-trivial"></a>`trivial`

```sml
val trivial : int -> t
```

`trivial n` returns the trivial permutation group on `{1, ..., n}`.

### <a name="val-sym"></a>`sym`

```sml
val sym : int -> t
```

`sym n` constructs the symmetric group `S_n` (`n >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** Magma V2.30 `SymmetricGroup`, `Sym`.

### <a name="val-alt"></a>`alt`

```sml
val alt : int -> t
```

`alt n` constructs the alternating group `A_n` (`n >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** Magma V2.30 `AlternatingGroup`, `Alt`.

### <a name="val-cyclic"></a>`cyclic`

```sml
val cyclic : int -> t
```

`cyclic n` constructs the regular cyclic group `C_n` of degree `n >= 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** Magma V2.30 `CyclicGroup`.

### <a name="val-dihedral"></a>`dihedral`

```sml
val dihedral : int -> t
```

`dihedral n` constructs the dihedral group `D_n` of order `2*n` on `n` points (`n >= 3`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 3`.

**Equivalents** Magma V2.30 `DihedralGroup`.

### <a name="val-elementaryabelian"></a>`elementaryAbelian`

```sml
val elementaryAbelian : int * int -> t
```

`elementaryAbelian (p, k)` constructs the regular permutation rep of `(C_p)^k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0`.

**Equivalents** Magma V2.30 `ElementaryAbelianGroup`.

### <a name="val-klein4"></a>`klein4`

```sml
val klein4 : unit -> t
```

`klein4 ()` constructs the Klein four-group `V_4` of degree `4`.

## Inspection and predicates

### <a name="val-degree"></a>`degree`

```sml
val degree : t -> int
```

`degree g` returns the degree `n` of `g`.

### <a name="val-generators"></a>`generators`

```sml
val generators : t -> Perm.t list
```

`generators g` returns the defining generating set of `g`.

### <a name="val-bsgs"></a>`bsgs`

```sml
val bsgs : t -> bsgs
```

`bsgs g` returns the underlying immutable [`bsgs`](#val-bsgs) of `g`.

### <a name="val-provenance"></a>`provenance`

```sml
val provenance : t -> MathError.provenance
```

`provenance g` returns [`MathError.Proven`](../../algebra/sig/MATH_ERROR.md#con-proven) or [`MathError.Probable`](../../algebra/sig/MATH_ERROR.md#con-probable).

### <a name="val-order"></a>`order`

```sml
val order : t -> IntInf.int
```

`order g` returns the exact order `|g|`.

### <a name="val-base"></a>`base`

```sml
val base : t -> int list
```

`base g` returns the base points of `g`.

### <a name="val-stronggens"></a>`strongGens`

```sml
val strongGens : t -> Perm.t list
```

`strongGens g` returns the strong generators of `g`.

### <a name="val-istrivial"></a>`isTrivial`

```sml
val isTrivial : t -> bool
```

`isTrivial g` returns `true` iff `order g = 1`.

### <a name="val-isabelian"></a>`isAbelian`

```sml
val isAbelian : t -> bool
```

`isAbelian g` returns `true` iff `g` is commutative.

### <a name="val-iscyclic"></a>`isCyclic`

```sml
val isCyclic : t -> bool
```

`isCyclic g` returns `true` iff `g` is cyclic.

### <a name="val-issymmetric"></a>`isSymmetric`

```sml
val isSymmetric : t -> bool
```

`isSymmetric g` returns `true` iff `g` is the full symmetric group on its support.

### <a name="val-isalternating"></a>`isAlternating`

```sml
val isAlternating : t -> bool
```

`isAlternating g` returns `true` iff `g` is the alternating group on its support.

### <a name="val-member"></a>`member`

```sml
val member : t * Perm.t -> bool
```

`member (g, p)` returns `true` iff `p` belongs to `g`.

### <a name="val-equal"></a>`equal`

```sml
val equal : t * t -> bool
```

`equal (g, h)` returns `true` iff `g` and `h` contain the same permutations.

### <a name="val-issubgroup"></a>`isSubgroup`

```sml
val isSubgroup : t * t -> bool
```

`isSubgroup (h, g)` returns `true` iff `h <= g`.

### <a name="val-isnormal"></a>`isNormal`

```sml
val isNormal : t * t -> bool
```

`isNormal (n, g)` returns `true` iff `n` is a normal subgroup of `g`.

### <a name="val-index"></a>`index`

```sml
val index : t * t -> IntInf.int
```

`index (g, h)` returns `[g : h]` for subgroup `h <= g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `h` is not a subgroup of `g`.

### <a name="val-random"></a>`random`

```sml
val random : t * Random.gen -> Perm.t * Random.gen
```

`random (g, rng)` samples a uniformly random permutation from `g`.

### <a name="val-elements"></a>`elements`

```sml
val elements : budget -> t -> Perm.t list
```

`elements bdg g` enumerates all elements of `g` within `bdg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `order g` exceeds `#maxCosets bdg`.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : t -> Perm.t RingCtx.group_ctx
```

`groupCtx g` exposes `g` as a first-class [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

## Orbits, stabilizers, blocks, primitivity, and actions

### <a name="val-orbit"></a>`orbit`

```sml
val orbit : t * int -> int list
```

`orbit (g, pt)` returns the sorted orbit `pt^g` in `{1, ..., degree g}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pt` is out of range.

### <a name="val-orbits"></a>`orbits`

```sml
val orbits : t -> int list list
```

`orbits g` partitions `{1, ..., degree g}` into disjoint orbits of `g`.

### <a name="val-istransitive"></a>`isTransitive`

```sml
val isTransitive : t -> bool
```

`isTransitive g` returns `true` iff `g` has a single orbit on `{1, ..., degree g}`.

### <a name="val-transitivity"></a>`transitivity`

```sml
val transitivity : t -> int
```

`transitivity g` returns the exact transitivity degree `k >= 0` of `g`.

**Equivalents** Magma V2.30 `Transitivity`.

### <a name="val-isregular"></a>`isRegular`

```sml
val isRegular : t -> bool
```

`isRegular g` returns `true` iff `g` is transitive and `order g = degree g`.

### <a name="val-issemiregular"></a>`isSemiregular`

```sml
val isSemiregular : t -> bool
```

`isSemiregular g` returns `true` iff every non-identity element fixes no point.

### <a name="val-isfrobenius"></a>`isFrobenius`

```sml
val isFrobenius : t -> bool
```

`isFrobenius g` returns `true` iff `g` is a transitive Frobenius permutation group.

### <a name="val-stabilizer"></a>`stabilizer`

```sml
val stabilizer : budget -> t * int -> t
```

`stabilizer bdg (g, pt)` returns the point stabilizer `g_pt`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `pt` is out of range.

### <a name="val-pointwisestabilizer"></a>`pointwiseStabilizer`

```sml
val pointwiseStabilizer : budget -> t * int list -> t
```

`pointwiseStabilizer bdg (g, pts)` returns the pointwise stabilizer fixing every point in `pts`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any point in `pts` is out of range.

### <a name="val-minimalblocks"></a>`minimalBlocks`

```sml
val minimalBlocks : t -> block_system list
```

`minimalBlocks g` finds all minimal nontrivial block systems of transitive `g` via Atkinson's algorithm.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is not transitive.

**Equivalents** Magma V2.30 `MinimalPartitions`.

### <a name="val-allblocks"></a>`allBlocks`

```sml
val allBlocks : budget -> t -> block_system list
```

`allBlocks bdg g` enumerates all nontrivial block systems of transitive `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is not transitive.

**Equivalents** Magma V2.30 `AllPartitions`.

### <a name="val-isprimitive"></a>`isPrimitive`

```sml
val isPrimitive : t -> bool
```

`isPrimitive g` returns `true` iff `g` is transitive and admits no nontrivial block system.

**Equivalents** Magma V2.30 `IsPrimitive`.

### <a name="val-actiononorbit"></a>`actionOnOrbit`

```sml
val actionOnOrbit : budget -> t * int list -> action_result
```

`actionOnOrbit bdg (g, orb)` returns the induced action of `g` on `g`\-invariant set `orb`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `orb` is empty or not `g`\-invariant.

**Equivalents** Magma V2.30 `OrbitAction`.

### <a name="val-actiononblocks"></a>`actionOnBlocks`

```sml
val actionOnBlocks : budget -> t * block_system -> action_result
```

`actionOnBlocks bdg (g, bs)` returns the induced action of `g` on the blocks of `bs`.

**Equivalents** Magma V2.30 `BlocksAction`.

### <a name="val-actiononcosets"></a>`actionOnCosets`

```sml
val actionOnCosets : budget -> t * t -> {
  image : t,
  hom : (Perm.t, Perm.t) MathMap.hom,
  kernel : t,
  transversals : Perm.t vector
}
```

`actionOnCosets bdg (g, h)` computes the right coset action of `g` on `h\g` with transversals.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `h` is not a subgroup of `g`, or `Budget` if `[g:h]` exceeds `bdg`.

**Equivalents** Magma V2.30 `CosetAction`, `Transversal`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-actiononcosets.image"></a>`image` | `t` |  |
| <a name="fld-actiononcosets.hom"></a>`hom` | `(Perm.t, Perm.t) MathMap.hom` |  |
| <a name="fld-actiononcosets.kernel"></a>`kernel` | `t` |  |
| <a name="fld-actiononcosets.transversals"></a>`transversals` | `Perm.t vector` |  |

### <a name="val-actionongset"></a>`actionOnGSet`

```sml
val actionOnGSet : budget -> t * 'pt gset -> action_result
```

`actionOnGSet bdg (g, gs)` returns the induced permutation action of `g` on right G-set `gs`.

**Equivalents** Magma V2.30 `Action`.

### <a name="val-regularaction"></a>`regularAction`

```sml
val regularAction : budget -> t -> {image : t, iso : (Perm.t, Perm.t) MathMap.iso}
```

`regularAction bdg g` computes the faithful regular representation of `g` on `|g|` points.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `order g` exceeds `#maxCosets bdg`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-regularaction.image"></a>`image` | `t` |  |
| <a name="fld-regularaction.iso"></a>`iso` | `(Perm.t, Perm.t) MathMap.iso` |  |

### <a name="val-reducedegree"></a>`reduceDegree`

```sml
val reduceDegree : budget -> t -> {image : t, iso : (Perm.t, Perm.t) MathMap.iso}
```

`reduceDegree bdg g` searches for a smaller-degree faithful permutation representation of `g`.

**Equivalents** Magma V2.30 `DegreeReduction`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reducedegree.image"></a>`image` | `t` |  |
| <a name="fld-reducedegree.iso"></a>`iso` | `(Perm.t, Perm.t) MathMap.iso` |  |

## Subgroups, quotients, products, and homomorphisms

### <a name="val-subgroup"></a>`subgroup`

```sml
val subgroup : budget -> t * Perm.t list -> t
```

`subgroup bdg (g, gens)` builds the subgroup `<gens> <= g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any generator is not in `g`.

### <a name="val-conjugatesubgroup"></a>`conjugateSubgroup`

```sml
val conjugateSubgroup : budget -> t * Perm.t -> t
```

`conjugateSubgroup bdg (h, x)` returns `x^-1 * h * x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if degrees differ.

### <a name="val-normalclosure"></a>`normalClosure`

```sml
val normalClosure : budget -> t * t -> t
```

`normalClosure bdg (g, h)` computes the smallest normal subgroup of `g` containing `h`.

**Equivalents** Magma V2.30 `NormalClosure`.

### <a name="val-commutatorsubgroup"></a>`commutatorSubgroup`

```sml
val commutatorSubgroup : budget -> t * t -> t
```

`commutatorSubgroup bdg (h, k)` computes `[h, k] = <[x, y] : x in h, y in k>`.

**Equivalents** Magma V2.30 `CommutatorSubgroup`.

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : budget -> t * t -> {quot : t, hom : (Perm.t, Perm.t) MathMap.hom}
```

`quotient bdg (g, n)` constructs a faithful permutation representation of `g / n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n` is not normal in `g`.

**Equivalents** Magma V2.30 `quo`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient.quot"></a>`quot` | `t` |  |
| <a name="fld-quotient.hom"></a>`hom` | `(Perm.t, Perm.t) MathMap.hom` |  |

### <a name="val-directproduct"></a>`directProduct`

```sml
val directProduct : budget -> t list -> {
  group : t,
  embeddings : (Perm.t, Perm.t) MathMap.hom list,
  projections : (Perm.t, Perm.t) MathMap.hom list
}
```

`directProduct bdg gs` builds the intransitive direct product of `gs` with embeddings and projections.

**Equivalents** Magma V2.30 `DirectProduct`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-directproduct.group"></a>`group` | `t` |  |
| <a name="fld-directproduct.embeddings"></a>`embeddings` | `(Perm.t, Perm.t) MathMap.hom list` |  |
| <a name="fld-directproduct.projections"></a>`projections` | `(Perm.t, Perm.t) MathMap.hom list` |  |

### <a name="val-wreathproduct"></a>`wreathProduct`

```sml
val wreathProduct : budget -> t * t -> t
```

`wreathProduct bdg (g, h)` builds the imprimitive wreath product `g wr h` of degree `deg(g) * deg(h)`.

**Equivalents** Magma V2.30 `WreathProduct`.

### <a name="val-wreathproductproductaction"></a>`wreathProductProductAction`

```sml
val wreathProductProductAction : budget -> t * t -> t
```

`wreathProductProductAction bdg (g, h)` builds the primitive product-action wreath product of degree `deg(g)^deg(h)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if `deg(g)^deg(h)` exceeds `bdg`.

**Equivalents** Magma V2.30 `WreathProduct` (product action).

### <a name="val-subdirectproduct"></a>`subdirectProduct`

```sml
val subdirectProduct : budget -> t * t * (Perm.t, Perm.t) MathMap.hom * (Perm.t, Perm.t) MathMap.hom -> t
```

`subdirectProduct bdg (g1, g2, h1, h2)` builds the pullback `{(x, y) in g1 x g2 : h1 x = h2 y}`.

**Equivalents** Magma V2.30 `SubdirectProduct`.

### <a name="val-semidirectproduct"></a>`semidirectProduct`

```sml
val semidirectProduct : budget -> t * t * (Perm.t * Perm.t -> Perm.t) -> t
```

`semidirectProduct bdg (n, h, act)` builds a permutation rep of `n :| h` for automorphism action `act`.

**Equivalents** Magma V2.30 `SemidirectProduct`.

### <a name="val-homfromimages"></a>`homFromImages`

```sml
val homFromImages : budget -> t * 'g RingCtx.group_ctx * 'g list -> (Perm.t, 'g) MathMap.hom
```

`homFromImages bdg (g, dst, images)` validates and builds a homomorphism on generators of `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if generator images do not extend to a homomorphism.

### <a name="val-homkernel"></a>`homKernel`

```sml
val homKernel : budget -> t * (Perm.t, 'g) MathMap.hom * ('g * 'g -> bool) -> t
```

`homKernel bdg (g, hom, eqDst)` computes the exact kernel of homomorphism `hom` on `g`.

---

<sub>Generated by runedoc from lib/math/group/perm\_group\_sig.sml; do not edit.</sub>
