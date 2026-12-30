# signature GROUP_OPS

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **GROUP_OPS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/math/group/group\_ops\_sig.sml](../../../../../lib/math/group/group_ops_sig.sml) |

## Synopsis

```sml
signature GROUP_OPS
structure GroupOps :> GROUP_OPS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GroupOps`](../str/GroupOps.md) | Generic right-action group operations over `RingCtx.group_ctx` (`H64`) and general homomorphism bridges for `AbelianGroup` (`H77`). | [lib/math/group/group\_ops.sml](../../../../../lib/math/group/group_ops.sml) |

Generic right-action group operations over [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx) (`H64`) and
general homomorphism bridges for [`AbelianGroup`](../../algebra/str/AbelianGroup.md) (`H77`).

Follows Rune's global Magma/GAP right-action conventions: conjugation is
`g^-1 * x * g`, commutator is `[x, y] = x^-1 * y^-1 * x * y`, and
homomorphism composition is diagrammatic ([`MathMap.composeHom`](../../algebra/sig/MATH_MAP.md#val-composehom)).

**Equivalents** Magma V2.30 `H64` (`Groups`), `H77` (`Abelian Groups`),
`Conjugate`, `Commutator`, `Order`, `DirectProduct`, `SemidirectProduct`,
`PrimaryAbelianInvariants`, `SylowSubgroup`.

## Contents

[Types](#types) &middot;
[Right-action generic group arithmetic (\`H64\`)](#right-action-generic-group-arithmetic-h64) &middot;
[Abelian group bridges (\`H77\`)](#abelian-group-bridges-h77)

## Interface

<pre>
signature GROUP_OPS =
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
  type 'g <a href="#type-subgroup_witness">subgroup_witness</a> = {
    <a href="#fld-subgroup_witness.gens">gens</a> : 'g list,
    <a href="#fld-subgroup_witness.orderopt">orderOpt</a> : IntInf.int option
  }
  val <a href="#val-conjugate">conjugate</a> : 'g RingCtx.group_ctx -&gt; 'g * 'g -&gt; 'g
  val <a href="#val-commutator">commutator</a> : 'g RingCtx.group_ctx -&gt; 'g * 'g -&gt; 'g
  val <a href="#val-commutatorlist">commutatorList</a> : 'g RingCtx.group_ctx -&gt; 'g list -&gt; 'g
  val <a href="#val-prod">prod</a> : 'g RingCtx.group_ctx -&gt; 'g list -&gt; 'g
  val <a href="#val-evalword">evalWord</a> : 'g RingCtx.group_ctx -&gt; 'g vector * int vector -&gt; 'g
  val <a href="#val-elemorder">elemOrder</a> : budget -&gt; 'g RingCtx.group_ctx -&gt; 'g -&gt; IntInf.int option
  val <a href="#val-elemorderwithmultiple">elemOrderWithMultiple</a> : 'g RingCtx.group_ctx -&gt; 'g * IntInf.int -&gt; IntInf.int
  val <a href="#val-elemorderfactored">elemOrderFactored</a> : 'g RingCtx.group_ctx -&gt; 'g * (IntInf.int * int) list -&gt; IntInf.int
  val <a href="#val-closure">closure</a> : budget -&gt; 'g RingCtx.group_ctx -&gt; 'g list -&gt; ('g list, 'g list) MathError.decision
  val <a href="#val-orbit">orbit</a> : budget -&gt; (('pt * 'g -&gt; 'pt) * ('pt * 'pt -&gt; order)) -&gt; 'g list * 'pt -&gt; ('pt list, 'pt list) MathError.decision
  val <a href="#val-ishomomorphism">isHomomorphism</a> : 'a RingCtx.group_ctx * 'b RingCtx.group_ctx -&gt; ('a, 'b) MathMap.hom * 'a list -&gt; bool
  val <a href="#val-verifygroupaxioms">verifyGroupAxioms</a> : 'g RingCtx.group_ctx * 'g list -&gt; bool
  val <a href="#val-directproductctx">directProductCtx</a> : 'a RingCtx.group_ctx * 'b RingCtx.group_ctx -&gt; ('a * 'b) RingCtx.group_ctx
  val <a href="#val-semidirectproductctx">semidirectProductCtx</a> : 'n RingCtx.group_ctx * 'h RingCtx.group_ctx * ('n * 'h -&gt; 'n) -&gt; ('n * 'h) RingCtx.group_ctx
  val <a href="#val-abeliantogroupctx">abelianToGroupCtx</a> : AbelianGroup.t -&gt; AbelianGroup.elt RingCtx.group_ctx
  val <a href="#val-abelianhomtogroup">abelianHomToGroup</a> : AbelianGroup.t * 'g RingCtx.group_ctx * 'g list -&gt; (AbelianGroup.elt, 'g) MathMap.hom
  val <a href="#val-grouphomtoabelian">groupHomToAbelian</a> : 'g RingCtx.group_ctx * AbelianGroup.t * ('g -&gt; AbelianGroup.elt) * 'g list -&gt; ('g, AbelianGroup.elt) MathMap.hom
  val <a href="#val-abelianisisomorphic">abelianIsIsomorphic</a> : AbelianGroup.t * AbelianGroup.t -&gt; (AbelianGroup.elt, AbelianGroup.elt) MathMap.iso option
  val <a href="#val-abelianprimarydecomposition">abelianPrimaryDecomposition</a> : AbelianGroup.t -&gt; (IntInf.int * AbelianGroup.t * (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom) list
  val <a href="#val-abeliansylowsubgroup">abelianSylowSubgroup</a> : AbelianGroup.t * IntInf.int -&gt; {<a href="#fld-abeliansylowsubgroup.sub">sub</a> : AbelianGroup.t, <a href="#fld-abeliansylowsubgroup.inclusion">inclusion</a> : (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom}
  val <a href="#val-abelianexponent">abelianExponent</a> : AbelianGroup.t -&gt; IntInf.int option
  val <a href="#val-abeliangenerators">abelianGenerators</a> : AbelianGroup.t -&gt; AbelianGroup.elt list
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

### <a name="type-subgroup_witness"></a>`subgroup_witness`

```sml
type 'g subgroup_witness = {
  gens : 'g list,
  orderOpt : IntInf.int option
}
```

Generating set witness for a subgroup of a generic [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroup_witness.gens"></a>`gens` | `'g list` |  |
| <a name="fld-subgroup_witness.orderopt"></a>`orderOpt` | `IntInf.int option` |  |

## Right-action generic group arithmetic (\`H64\`)

### <a name="val-conjugate"></a>`conjugate`

```sml
val conjugate : 'g RingCtx.group_ctx -> 'g * 'g -> 'g
```

`conjugate ctx (x, g)` computes `g^-1 * x * g` in `ctx`.

**Equivalents** Magma V2.30 `x^g`.

### <a name="val-commutator"></a>`commutator`

```sml
val commutator : 'g RingCtx.group_ctx -> 'g * 'g -> 'g
```

`commutator ctx (x, y)` computes `[x, y] = x^-1 * y^-1 * x * y` in `ctx`.

**Equivalents** Magma V2.30 `(x, y)`.

### <a name="val-commutatorlist"></a>`commutatorList`

```sml
val commutatorList : 'g RingCtx.group_ctx -> 'g list -> 'g
```

`commutatorList ctx xs` computes the left-normed commutator `[...[[x_1, x_2], x_3]..., x_k]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `xs` has fewer than two elements.

### <a name="val-prod"></a>`prod`

```sml
val prod : 'g RingCtx.group_ctx -> 'g list -> 'g
```

`prod ctx xs` multiplies elements of `xs` left-to-right, returning `#identity ctx` for `[]`.

### <a name="val-evalword"></a>`evalWord`

```sml
val evalWord : 'g RingCtx.group_ctx -> 'g vector * int vector -> 'g
```

`evalWord ctx (gens, word)` evaluates signed 1-based generator word `word` over `gens`.

Positive entry `i` uses `gens[i - 1]` and negative entry `~i` uses its inverse.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any entry is `0` or out of bounds.

### <a name="val-elemorder"></a>`elemOrder`

```sml
val elemOrder : budget -> 'g RingCtx.group_ctx -> 'g -> IntInf.int option
```

`elemOrder bdg ctx x` finds the exact finite order of `x` up to `bdg`, or `NONE` if exceeded.

### <a name="val-elemorderwithmultiple"></a>`elemOrderWithMultiple`

```sml
val elemOrderWithMultiple : 'g RingCtx.group_ctx -> 'g * IntInf.int -> IntInf.int
```

`elemOrderWithMultiple ctx (x, mult)` computes the exact order of `x` given positive multiple `mult`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `mult <= 0` or `x^mult <> 1`.

### <a name="val-elemorderfactored"></a>`elemOrderFactored`

```sml
val elemOrderFactored : 'g RingCtx.group_ctx -> 'g * (IntInf.int * int) list -> IntInf.int
```

`elemOrderFactored ctx (x, factors)` computes the exact order of `x` given factored multiple `factors`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `x^(prod p^e) <> 1`.

### <a name="val-closure"></a>`closure`

```sml
val closure : budget -> 'g RingCtx.group_ctx -> 'g list -> ('g list, 'g list) MathError.decision
```

`closure bdg ctx gens` enumerates `<gens>` in `ctx`, stopping cleanly if `bdg` is exceeded.

### <a name="val-orbit"></a>`orbit`

```sml
val orbit : budget -> (('pt * 'g -> 'pt) * ('pt * 'pt -> order)) -> 'g list * 'pt -> ('pt list, 'pt list) MathError.decision
```

`orbit bdg (act, cmp) (gens, pt)` computes the right-action orbit of `pt` under `gens`.

### <a name="val-ishomomorphism"></a>`isHomomorphism`

```sml
val isHomomorphism : 'a RingCtx.group_ctx * 'b RingCtx.group_ctx -> ('a, 'b) MathMap.hom * 'a list -> bool
```

`isHomomorphism (src, dst) (h, sample)` verifies `h (x * y) = h x * h y` on all pairs from `sample`.

### <a name="val-verifygroupaxioms"></a>`verifyGroupAxioms`

```sml
val verifyGroupAxioms : 'g RingCtx.group_ctx * 'g list -> bool
```

`verifyGroupAxioms (ctx, sample)` checks identity, inverse, and associativity laws on `sample`.

### <a name="val-directproductctx"></a>`directProductCtx`

```sml
val directProductCtx : 'a RingCtx.group_ctx * 'b RingCtx.group_ctx -> ('a * 'b) RingCtx.group_ctx
```

`directProductCtx (c1, c2)` constructs the [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx) for `G_1 x G_2`.

**Equivalents** Magma V2.30 `DirectProduct`.

### <a name="val-semidirectproductctx"></a>`semidirectProductCtx`

```sml
val semidirectProductCtx : 'n RingCtx.group_ctx * 'h RingCtx.group_ctx * ('n * 'h -> 'n) -> ('n * 'h) RingCtx.group_ctx
```

`semidirectProductCtx (nCtx, hCtx, act)` builds `N :| H` with right action `act (n, h) = n^h`.

Multiplication satisfies `(n_1, h_1) * (n_2, h_2) = (n_1 * act (n_2, h_1^-1), h_1 * h_2)` or
equivalently right-action conjugation `(1, h)^-1 * (n, 1) * (1, h) = (act (n, h), 1)`.

**Equivalents** Magma V2.30 `SemidirectProduct`.

## Abelian group bridges (\`H77\`)

### <a name="val-abeliantogroupctx"></a>`abelianToGroupCtx`

```sml
val abelianToGroupCtx : AbelianGroup.t -> AbelianGroup.elt RingCtx.group_ctx
```

`abelianToGroupCtx g` exposes `g` as a [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

### <a name="val-abelianhomtogroup"></a>`abelianHomToGroup`

```sml
val abelianHomToGroup : AbelianGroup.t * 'g RingCtx.group_ctx * 'g list -> (AbelianGroup.elt, 'g) MathMap.hom
```

`abelianHomToGroup (src, dst, genImages)` builds a homomorphism from `src` into arbitrary `dst`.

Validates that images commute pairwise and satisfy all torsion invariants of `src`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `genImages` fails length, commutativity, or torsion checks.

### <a name="val-grouphomtoabelian"></a>`groupHomToAbelian`

```sml
val groupHomToAbelian : 'g RingCtx.group_ctx * AbelianGroup.t * ('g -> AbelianGroup.elt) * 'g list -> ('g, AbelianGroup.elt) MathMap.hom
```

`groupHomToAbelian (src, dst, applyFn, sampleGens)` wraps `applyFn` as a validated [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `applyFn` fails homomorphism checks on `sampleGens`.

### <a name="val-abelianisisomorphic"></a>`abelianIsIsomorphic`

```sml
val abelianIsIsomorphic : AbelianGroup.t * AbelianGroup.t -> (AbelianGroup.elt, AbelianGroup.elt) MathMap.iso option
```

`abelianIsIsomorphic (g1, g2)` returns `SOME iso` iff `g1` and `g2` have identical rank and invariants.

**Equivalents** Magma V2.30 `IsIsomorphic` on `GrpAb`.

### <a name="val-abelianprimarydecomposition"></a>`abelianPrimaryDecomposition`

```sml
val abelianPrimaryDecomposition : AbelianGroup.t -> (IntInf.int * AbelianGroup.t * (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom) list
```

`abelianPrimaryDecomposition g` decomposes finite `g` into its `p`\-primary Sylow summands.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is infinite.

**Equivalents** Magma V2.30 `PrimaryAbelianBasis`, `SylowSubgroup`.

### <a name="val-abeliansylowsubgroup"></a>`abelianSylowSubgroup`

```sml
val abelianSylowSubgroup : AbelianGroup.t * IntInf.int -> {sub : AbelianGroup.t, inclusion : (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom}
```

`abelianSylowSubgroup (g, p)` returns the `p`\-Sylow subgroup of finite `g` with its inclusion map.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is infinite.

**Equivalents** Magma V2.30 `SylowSubgroup` on `GrpAb`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-abeliansylowsubgroup.sub"></a>`sub` | `AbelianGroup.t` |  |
| <a name="fld-abeliansylowsubgroup.inclusion"></a>`inclusion` | `(AbelianGroup.elt, AbelianGroup.elt) MathMap.hom` |  |

### <a name="val-abelianexponent"></a>`abelianExponent`

```sml
val abelianExponent : AbelianGroup.t -> IntInf.int option
```

`abelianExponent g` returns `SOME exp` for finite `g`, or `NONE` if `g` has positive free rank.

**Equivalents** Magma V2.30 `Exponent` on `GrpAb`.

### <a name="val-abeliangenerators"></a>`abelianGenerators`

```sml
val abelianGenerators : AbelianGroup.t -> AbelianGroup.elt list
```

`abelianGenerators g` returns the canonical free and torsion generators of `g`.

**Equivalents** Magma V2.30 `Generators` on `GrpAb`.

---

<sub>Generated by runedoc from lib/math/group/group\_ops\_sig.sml; do not edit.</sub>
