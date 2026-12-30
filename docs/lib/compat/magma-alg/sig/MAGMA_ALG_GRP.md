# signature MAGMA_ALG_GRP

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_GRP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_grp\_sig.sml](../../../../../lib/compat/magma/alg/magma_alg_grp_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_GRP
structure MagmaAlgGrp :> MAGMA_ALG_GRP where type ('r, 'g) alg = ('r, 'g) GroupAlg.t and type ('r, 'g) elt = ('r, 'g) GroupAlg.elt
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgGrp`](../str/MagmaAlgGrp.md) | Typed Magma V2.30 group algebra compatibility facade (`H93`: `AlgGrp`), dispatching directly to `GroupAlg`. | [lib/compat/magma/alg/magma\_alg\_grp.sml](../../../../../lib/compat/magma/alg/magma_alg_grp.sml) |

Typed Magma V2.30 group algebra facade (`H93`: `AlgGrp`), wrapping
[`GROUP_ALG`](../../../math/ncalg/sig/GROUP_ALG.md) over arbitrary [`RingCtx.ring_ctx`](../../../math/algebra/sig/RING_CTX.md#type-ring_ctx) and [`RingCtx.group_ctx`](../../../math/algebra/sig/RING_CTX.md#type-group_ctx).

**Equivalents** Magma V2.30 `H93` (`Group Algebras`), `GroupAlgebra`,
[`Augmentation`](#val-augmentation), [`AugmentationIdeal`](#val-augmentationideal), [`Involution`](#val-involution), [`Trace`](#val-trace), [`Support`](#val-support),
`Centre`, [`CentralIdempotents`](#val-centralidempotents), [`IsSemisimple`](#val-issemisimple).

## Contents

[Types](#types) &middot;
[Construction and operations](#construction-and-operations)

## Interface

<pre>
signature MAGMA_ALG_GRP =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxalgdim">maxAlgDim</a> : int,
    <a href="#fld-budget.maxgbdegree">maxGbDegree</a> : int,
    <a href="#fld-budget.maxgbpolys">maxGbPolys</a> : int,
    <a href="#fld-budget.maxgboverlaps">maxGbOverlaps</a> : int,
    <a href="#fld-budget.maxresolutiondeg">maxResolutionDeg</a> : int,
    <a href="#fld-budget.maxclifforddim">maxCliffordDim</a> : int,
    <a href="#fld-budget.maxgrouporder">maxGroupOrder</a> : int
  }
  type ('r, 'g) <a href="#type-alg">alg</a>
  type ('r, 'g) <a href="#type-elt">elt</a>
  val <a href="#val-groupalgebravector">GroupAlgebraVector</a> : budget -&gt; 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx * 'g vector -&gt; ('r, 'g) alg
  val <a href="#val-groupalgebraterms">GroupAlgebraTerms</a> : 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx -&gt; ('r, 'g) alg
  val <a href="#val-groupalgebraperm">GroupAlgebraPerm</a> : budget -&gt; 'r RingCtx.ring_ctx * Perm.t list -&gt; ('r, Perm.t) alg
  val <a href="#val-fromterms">FromTerms</a> : ('r, 'g) alg * ('g * 'r) list -&gt; ('r, 'g) elt
  val <a href="#val-terms">Terms</a> : ('r, 'g) alg * ('r, 'g) elt -&gt; ('g * 'r) list
  val <a href="#val-support">Support</a> : ('r, 'g) alg * ('r, 'g) elt -&gt; 'g list
  val <a href="#val-mul">Mul</a> : ('r, 'g) alg * ('r, 'g) elt * ('r, 'g) elt -&gt; ('r, 'g) elt
  val <a href="#val-augmentation">Augmentation</a> : ('r, 'g) alg * ('r, 'g) elt -&gt; 'r
  val <a href="#val-augmentationideal">AugmentationIdeal</a> : ('r, 'g) alg -&gt; ('r, 'g) elt list
  val <a href="#val-involution">Involution</a> : ('r, 'g) alg * ('r, 'g) elt -&gt; ('r, 'g) elt
  val <a href="#val-trace">Trace</a> : ('r, 'g) alg * ('r, 'g) elt -&gt; 'r
  val <a href="#val-centrebasis">CentreBasis</a> : ('r, 'g) alg -&gt; ('r, 'g) elt vector
  val <a href="#val-issemisimple">IsSemisimple</a> : 'k RingCtx.field_ctx -&gt; ('k, 'g) alg -&gt; bool
  val <a href="#val-centralidempotents">CentralIdempotents</a> :
      budget -&gt; 'k RingCtx.field_ctx -&gt; ('k PolyCtx.poly -&gt; ('k PolyCtx.poly * int) list)
      -&gt; ('k, 'g) alg -&gt; ('k, 'g) elt list
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAlgDim : int,
  maxGbDegree : int,
  maxGbPolys : int,
  maxGbOverlaps : int,
  maxResolutionDeg : int,
  maxCliffordDim : int,
  maxGroupOrder : int
}
```

Explicit algebra resource budget matching [`NCALG_BUDGET.t`](../../../math/ncalg/sig/NCALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxalgdim"></a>`maxAlgDim` | `int` |  |
| <a name="fld-budget.maxgbdegree"></a>`maxGbDegree` | `int` |  |
| <a name="fld-budget.maxgbpolys"></a>`maxGbPolys` | `int` |  |
| <a name="fld-budget.maxgboverlaps"></a>`maxGbOverlaps` | `int` |  |
| <a name="fld-budget.maxresolutiondeg"></a>`maxResolutionDeg` | `int` |  |
| <a name="fld-budget.maxclifforddim"></a>`maxCliffordDim` | `int` |  |
| <a name="fld-budget.maxgrouporder"></a>`maxGroupOrder` | `int` |  |

### <a name="type-alg"></a>`alg`

```sml
type ('r, 'g) alg
```

Group algebra handle ([`GROUP_ALG.t`](../../../math/ncalg/sig/GROUP_ALG.md#type-t), refined via `where type`).

### <a name="type-elt"></a>`elt`

```sml
type ('r, 'g) elt
```

Group algebra element ([`GROUP_ALG.elt`](../../../math/ncalg/sig/GROUP_ALG.md#type-elt), refined via `where type`).

## Construction and operations

### <a name="val-groupalgebravector"></a>`GroupAlgebraVector`

```sml
val GroupAlgebraVector : budget -> 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx * 'g vector -> ('r, 'g) alg
```

`GroupAlgebraVector bdg (rCtx, gCtx, elems)` builds dense vector-representation `R[G]`.

### <a name="val-groupalgebraterms"></a>`GroupAlgebraTerms`

```sml
val GroupAlgebraTerms : 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx -> ('r, 'g) alg
```

`GroupAlgebraTerms (rCtx, gCtx)` builds sparse term-representation `R[G]` for arbitrary groups.

### <a name="val-groupalgebraperm"></a>`GroupAlgebraPerm`

```sml
val GroupAlgebraPerm : budget -> 'r RingCtx.ring_ctx * Perm.t list -> ('r, Perm.t) alg
```

`GroupAlgebraPerm bdg (rCtx, gens)` builds dense `R[G]` for finite permutation group `<gens>`.

### <a name="val-fromterms"></a>`FromTerms`

```sml
val FromTerms : ('r, 'g) alg * ('g * 'r) list -> ('r, 'g) elt
```

`FromTerms (a, terms)` constructs `sum c_i * g_i` in `a`.

### <a name="val-terms"></a>`Terms`

```sml
val Terms : ('r, 'g) alg * ('r, 'g) elt -> ('g * 'r) list
```

`Terms (a, x)` returns nonzero `(g, c_g)` terms of `x`.

### <a name="val-support"></a>`Support`

```sml
val Support : ('r, 'g) alg * ('r, 'g) elt -> 'g list
```

`Support (a, x)` returns the support group elements of `x`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : ('r, 'g) alg * ('r, 'g) elt * ('r, 'g) elt -> ('r, 'g) elt
```

`Mul (a, x, y)` multiplies `x` and `y` in `R[G]`.

### <a name="val-augmentation"></a>`Augmentation`

```sml
val Augmentation : ('r, 'g) alg * ('r, 'g) elt -> 'r
```

`Augmentation (a, x)` computes the augmentation `sum c_g` of `x`.

### <a name="val-augmentationideal"></a>`AugmentationIdeal`

```sml
val AugmentationIdeal : ('r, 'g) alg -> ('r, 'g) elt list
```

`AugmentationIdeal a` returns a basis `{g - 1}` of the augmentation ideal of finite `a`.

### <a name="val-involution"></a>`Involution`

```sml
val Involution : ('r, 'g) alg * ('r, 'g) elt -> ('r, 'g) elt
```

`Involution (a, x)` applies the anti-involution `sum c_g * g |-> sum c_g * g^-1`.

### <a name="val-trace"></a>`Trace`

```sml
val Trace : ('r, 'g) alg * ('r, 'g) elt -> 'r
```

`Trace (a, x)` returns the identity coefficient `c_1` of `x`.

### <a name="val-centrebasis"></a>`CentreBasis`

```sml
val CentreBasis : ('r, 'g) alg -> ('r, 'g) elt vector
```

`CentreBasis a` returns the conjugacy class sums spanning `Z(R[G])`.

### <a name="val-issemisimple"></a>`IsSemisimple`

```sml
val IsSemisimple : 'k RingCtx.field_ctx -> ('k, 'g) alg -> bool
```

`IsSemisimple fCtx a` checks Maschke's criterion over `fCtx`.

### <a name="val-centralidempotents"></a>`CentralIdempotents`

```sml
val CentralIdempotents :
    budget -> 'k RingCtx.field_ctx -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
    -> ('k, 'g) alg -> ('k, 'g) elt list
```

`CentralIdempotents bdg fCtx factorPoly a` computes central primitive idempotents of semisimple `K[G]`.

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_grp\_sig.sml; do not edit.</sub>
