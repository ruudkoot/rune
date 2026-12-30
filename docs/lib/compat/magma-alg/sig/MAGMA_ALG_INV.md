# signature MAGMA_ALG_INV

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_INV**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_inv\_sig.sml](../../../../../lib/compat/magma/alg/magma_alg_inv_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_INV
structure MagmaAlgInv :> MAGMA_ALG_INV where type 'k alg = 'k InvAlg.t and type 'k elt = 'k InvAlg.elt and type 'k taft_decomp = 'k InvAlg.taft_decomp
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgInv`](../str/MagmaAlgInv.md) | Typed Magma V2.30 algebra-with-involution compatibility facade (`H96`: `*`\-algebras), dispatching directly to `InvAlg`. | [lib/compat/magma/alg/magma\_alg\_inv.sml](../../../../../lib/compat/magma/alg/magma_alg_inv.sml) |

Typed Magma V2.30 algebra-with-involution facade (`H96`: `*`\-algebras),
wrapping [`INV_ALG`](../../../math/ncalg/sig/INV_ALG.md) Brooksbank-Wilson adjoint algebras, Taft decompositions,
simple `*`\-classification, and isometry groups.

**Equivalents** Magma V2.30 `H96` (`Algebras with Involution`), [`StarAlgebra`](#val-staralgebra),
[`AdjointAlgebra`](#val-adjointalgebra), [`Star`](#val-star), [`TaftDecomposition`](#val-taftdecomposition), [`RecogniseStarAlgebra`](#val-recognisestaralgebra),
[`IsometryGroup`](#val-isometrygroup), [`PseudoIsometryGroup`](#val-pseudoisometrygroup).

## Contents

[Types](#types) &middot;
[Construction, involution, Taft decomposition, and isometry groups](#construction-involution-taft-decomposition-and-isometry-groups)

## Interface

<pre>
signature MAGMA_ALG_INV =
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
  type 'k <a href="#type-alg">alg</a>
  type 'k <a href="#type-elt">elt</a>
  type 'k <a href="#type-taft_decomp">taft_decomp</a>
  datatype <a href="#type-star_type">star_type</a> =
      <a href="#con-symplecticstar">SymplecticStar</a>
    | <a href="#con-orthogonalstar">OrthogonalStar</a>
    | <a href="#con-unitarystar">UnitaryStar</a>
    | <a href="#con-exchangestar">ExchangeStar</a>
  val <a href="#val-staralgebra">StarAlgebra</a> :
      budget -&gt; 'k RingCtx.field_ctx * int * 'k MatCtx.mat list * ('k MatCtx.mat -&gt; 'k MatCtx.mat) -&gt; 'k alg
  val <a href="#val-adjointalgebra">AdjointAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * 'k MatCtx.mat list -&gt; 'k alg
  val <a href="#val-dimension">Dimension</a> : 'k alg -&gt; int
  val <a href="#val-star">Star</a> : 'k alg * 'k elt -&gt; 'k elt
  val <a href="#val-symmetricspace">SymmetricSpace</a> : 'k alg -&gt; 'k VecSpace.t
  val <a href="#val-skewsymmetricspace">SkewSymmetricSpace</a> : 'k alg -&gt; 'k VecSpace.t
  val <a href="#val-taftdecomposition">TaftDecomposition</a> : budget -&gt; ('k PolyCtx.poly -&gt; ('k PolyCtx.poly * int) list) -&gt; 'k alg -&gt; 'k taft_decomp
  val <a href="#val-recognisestaralgebra">RecogniseStarAlgebra</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k alg -&gt; 'k taft_decomp * Random.gen
  val <a href="#val-simplestartype">SimpleStarType</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k alg -&gt; star_type * Random.gen
  val <a href="#val-isometrygroup">IsometryGroup</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k MatCtx.mat list -&gt; 'k MatCtx.mat list * Random.gen
  val <a href="#val-pseudoisometrygroup">PseudoIsometryGroup</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k MatCtx.mat list -&gt; 'k MatCtx.mat list * Random.gen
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
type 'k alg
```

Algebra with involution ([`INV_ALG.t`](../../../math/ncalg/sig/INV_ALG.md#type-t), refined via `where type`).

### <a name="type-elt"></a>`elt`

```sml
type 'k elt
```

Element of a `*`\-algebra ([`INV_ALG.elt`](../../../math/ncalg/sig/INV_ALG.md#type-elt), refined via `where type`).

### <a name="type-taft_decomp"></a>`taft_decomp`

```sml
type 'k taft_decomp
```

Taft `*`\-invariant decomposition ([`INV_ALG.taft_decomp`](../../../math/ncalg/sig/INV_ALG.md#type-taft_decomp), refined via `where type`).

### <a name="type-star_type"></a>`star_type`

```sml
datatype star_type =
    SymplecticStar
  | OrthogonalStar
  | UnitaryStar
  | ExchangeStar
```

Simple `*`\-algebra type classification matching [`INV_ALG.star_simple_type`](../../../math/ncalg/sig/INV_ALG.md#type-star_simple_type).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-symplecticstar"></a>`SymplecticStar` |  | Symplectic simple `*`\-algebra. |
| <a name="con-orthogonalstar"></a>`OrthogonalStar` |  | Orthogonal simple `*`\-algebra. |
| <a name="con-unitarystar"></a>`UnitaryStar` |  | Unitary simple `*`\-algebra. |
| <a name="con-exchangestar"></a>`ExchangeStar` |  | Exchange simple `*`\-algebra `S (+) S^op`. |

## Construction, involution, Taft decomposition, and isometry groups

### <a name="val-staralgebra"></a>`StarAlgebra`

```sml
val StarAlgebra :
    budget -> 'k RingCtx.field_ctx * int * 'k MatCtx.mat list * ('k MatCtx.mat -> 'k MatCtx.mat) -> 'k alg
```

`StarAlgebra bdg (ctx, deg, gens, starFn)` spins a unital matrix `*`\-algebra in `M_deg(K)`.

### <a name="val-adjointalgebra"></a>`AdjointAlgebra`

```sml
val AdjointAlgebra : budget -> 'k RingCtx.field_ctx * 'k MatCtx.mat list -> 'k alg
```

`AdjointAlgebra bdg (ctx, forms)` constructs the Brooksbank-Wilson adjoint `*`\-algebra of `forms`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'k alg -> int
```

`Dimension a` returns `dim_K(a)`.

### <a name="val-star"></a>`Star`

```sml
val Star : 'k alg * 'k elt -> 'k elt
```

`Star (a, x)` applies the involution `x |-> x*`.

### <a name="val-symmetricspace"></a>`SymmetricSpace`

```sml
val SymmetricSpace : 'k alg -> 'k VecSpace.t
```

`SymmetricSpace a` returns `{x in a : x* = x}`.

### <a name="val-skewsymmetricspace"></a>`SkewSymmetricSpace`

```sml
val SkewSymmetricSpace : 'k alg -> 'k VecSpace.t
```

`SkewSymmetricSpace a` returns `{x in a : x* = -x}`.

### <a name="val-taftdecomposition"></a>`TaftDecomposition`

```sml
val TaftDecomposition : budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k alg -> 'k taft_decomp
```

`TaftDecomposition bdg factorPoly a` computes a `*`\-invariant Taft-Wedderburn decomposition of `a`.

### <a name="val-recognisestaralgebra"></a>`RecogniseStarAlgebra`

```sml
val RecogniseStarAlgebra :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k alg -> 'k taft_decomp * Random.gen
```

`RecogniseStarAlgebra bdg ffCtx (rng, a)` computes the Taft decomposition and simple `*`\-types over `ffCtx`.

### <a name="val-simplestartype"></a>`SimpleStarType`

```sml
val SimpleStarType :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k alg -> star_type * Random.gen
```

`SimpleStarType bdg ffCtx (rng, a)` classifies simple `*`\-algebra `a` over `ffCtx`.

### <a name="val-isometrygroup"></a>`IsometryGroup`

```sml
val IsometryGroup :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k MatCtx.mat list -> 'k MatCtx.mat list * Random.gen
```

`IsometryGroup bdg ffCtx (rng, forms)` returns generators of the common isometry group of `forms`.

### <a name="val-pseudoisometrygroup"></a>`PseudoIsometryGroup`

```sml
val PseudoIsometryGroup :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k MatCtx.mat list -> 'k MatCtx.mat list * Random.gen
```

`PseudoIsometryGroup bdg ffCtx (rng, forms)` returns generators of the pseudo-isometry group of `forms`.

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_inv\_sig.sml; do not edit.</sub>
