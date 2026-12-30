# signature MAGMA_ALG_ASS

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_ASS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_ass\_sig.sml](../../../../../lib/compat/magma/alg/magma_alg_ass_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_ASS
structure MagmaAlgAss :> MAGMA_ALG_ASS where type 'k alg = 'k AssocAlgExt.t and type z_order = AssocAlgExt.z_order and type z_ideal = AssocAlgExt.z_ideal and type 'k wedderburn = 'k AssocAlgExt.wedderburn_malcev
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgAss`](../str/MagmaAlgAss.md) | Typed Magma V2.30 associative algebra and `Z`\-order compatibility facade (`H90`: `AlgAss`), dispatching directly to `AssocAlgExt`. | [lib/compat/magma/alg/magma\_alg\_ass.sml](../../../../../lib/compat/magma/alg/magma_alg_ass.sml) |

Typed Magma V2.30 associative algebra and `Z`\-order facade (`H90`: `AlgAss`),
wrapping [`ASSOC_ALG_EXT`](../../../math/ncalg/sig/ASSOC_ALG_EXT.md) and [`ASSOC_ALG`](../../../math/ncalg/sig/ASSOC_ALG.md).

**Equivalents** Magma V2.30 `H90` (`Associative Algebras`),
[`AssociativeAlgebra`](#val-associativealgebra), [`JacobsonRadical`](#val-jacobsonradical), [`Centre`](#val-centre), [`IsSemisimple`](#val-issemisimple),
[`IsSimple`](#val-issimple), [`CentralIdempotents`](#val-centralidempotents), [`WedderburnDecomposition`](#val-wedderburndecomposition), [`Order`](#val-order),
[`MaximalOrder`](#val-maximalorder), [`pMaximalOrder`](#val-pmaximalorder), [`Discriminant`](#val-discriminant), [`LeftOrder`](#val-leftorder), [`RightOrder`](#val-rightorder).

## Contents

[Types](#types) &middot;
[Construction and structure over arbitrary fields](#construction-and-structure-over-arbitrary-fields) &middot;
[Maximal Z-orders and ideals](#maximal-z-orders-and-ideals)

## Interface

<pre>
signature MAGMA_ALG_ASS =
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
  type <a href="#type-z_order">z_order</a>
  type <a href="#type-z_ideal">z_ideal</a>
  type 'k <a href="#type-wedderburn">wedderburn</a>
  val <a href="#val-associativealgebra">AssociativeAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * 'k vector vector vector -&gt; 'k alg
  val <a href="#val-dimension">Dimension</a> : 'k alg -&gt; int
  val <a href="#val-jacobsonradical">JacobsonRadical</a> : budget -&gt; 'k alg -&gt; 'k VecSpace.t
  val <a href="#val-issemisimple">IsSemisimple</a> : budget -&gt; 'k alg -&gt; bool
  val <a href="#val-issimple">IsSimple</a> : budget -&gt; 'k alg -&gt; bool
  val <a href="#val-centre">Centre</a> : 'k alg -&gt; 'k alg * ('k vector, 'k vector) MathMap.hom
  val <a href="#val-centralidempotents">CentralIdempotents</a> : budget -&gt; ('k PolyCtx.poly -&gt; ('k PolyCtx.poly * int) list) -&gt; 'k alg -&gt; 'k vector list
  val <a href="#val-centralidempotentsfinite">CentralIdempotentsFinite</a> : budget -&gt; 'k RingCtx.finite_field_ctx -&gt; 'k alg -&gt; 'k vector list
  val <a href="#val-wedderburndecomposition">WedderburnDecomposition</a> : budget -&gt; ('k PolyCtx.poly -&gt; ('k PolyCtx.poly * int) list) -&gt; 'k alg -&gt; 'k wedderburn
  val <a href="#val-wedderburndecompositionfinite">WedderburnDecompositionFinite</a> : budget -&gt; 'k RingCtx.finite_field_ctx -&gt; 'k alg -&gt; 'k wedderburn
  val <a href="#val-wedderburndecompositionrat">WedderburnDecompositionRat</a> : budget -&gt; Rational.t alg -&gt; Rational.t wedderburn
  val <a href="#val-minimalpolynomial">MinimalPolynomial</a> : 'k alg * 'k vector -&gt; 'k PolyCtx.poly
  val <a href="#val-characteristicpolynomial">CharacteristicPolynomial</a> : 'k alg * 'k vector -&gt; 'k PolyCtx.poly
  val <a href="#val-trace">Trace</a> : 'k alg * 'k vector -&gt; 'k
  val <a href="#val-norm">Norm</a> : 'k alg * 'k vector -&gt; 'k
  val <a href="#val-order">Order</a> : Rational.t alg * RatMat.t -&gt; z_order
  val <a href="#val-discriminant">Discriminant</a> : z_order -&gt; IntInf.int
  val <a href="#val-pmaximalorder">pMaximalOrder</a> : budget -&gt; z_order * IntInf.int -&gt; z_order
  val <a href="#val-maximalorder">MaximalOrder</a> : budget -&gt; z_order -&gt; z_order
  val <a href="#val-ismaximal">IsMaximal</a> : budget -&gt; z_order -&gt; bool
  val <a href="#val-leftideal">LeftIdeal</a> : z_order * Rational.t vector list -&gt; z_ideal
  val <a href="#val-rightideal">RightIdeal</a> : z_order * Rational.t vector list -&gt; z_ideal
  val <a href="#val-twosidedideal">TwoSidedIdeal</a> : z_order * Rational.t vector list -&gt; z_ideal
  val <a href="#val-leftorder">LeftOrder</a> : z_ideal -&gt; z_order
  val <a href="#val-rightorder">RightOrder</a> : z_ideal -&gt; z_order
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

Associative algebra handle ([`ASSOC_ALG_EXT.t`](../../../math/ncalg/sig/ASSOC_ALG_EXT.md#type-t), refined via `where type`).

### <a name="type-z_order"></a>`z_order`

```sml
type z_order
```

Rational algebra `Z`\-order ([`ASSOC_ALG_EXT.z_order`](../../../math/ncalg/sig/ASSOC_ALG_EXT.md#type-z_order), refined via `where type`).

### <a name="type-z_ideal"></a>`z_ideal`

```sml
type z_ideal
```

Lattice ideal of a `Z`\-order ([`ASSOC_ALG_EXT.z_ideal`](../../../math/ncalg/sig/ASSOC_ALG_EXT.md#type-z_ideal), refined via `where type`).

### <a name="type-wedderburn"></a>`wedderburn`

```sml
type 'k wedderburn
```

Wedderburn-Malcev decomposition summary ([`ASSOC_ALG_EXT.wedderburn_malcev`](../../../math/ncalg/sig/ASSOC_ALG_EXT.md#type-wedderburn_malcev), refined via `where type`).

## Construction and structure over arbitrary fields

### <a name="val-associativealgebra"></a>`AssociativeAlgebra`

```sml
val AssociativeAlgebra : budget -> 'k RingCtx.field_ctx * 'k vector vector vector -> 'k alg
```

`AssociativeAlgebra bdg (ctx, table)` validates associativity and constructs an associative algebra.

**Equivalents** Magma V2.30 [`AssociativeAlgebra`](#val-associativealgebra).

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'k alg -> int
```

`Dimension a` returns `dim(a)`.

### <a name="val-jacobsonradical"></a>`JacobsonRadical`

```sml
val JacobsonRadical : budget -> 'k alg -> 'k VecSpace.t
```

`JacobsonRadical bdg a` returns the Jacobson radical `J(a)` as a [`VecSpace.t`](../../../math/linalg/sig/VEC_SPACE.md#type-t).

### <a name="val-issemisimple"></a>`IsSemisimple`

```sml
val IsSemisimple : budget -> 'k alg -> bool
```

`IsSemisimple bdg a` tests whether `J(a) = 0`.

### <a name="val-issimple"></a>`IsSimple`

```sml
val IsSimple : budget -> 'k alg -> bool
```

`IsSimple bdg a` tests whether `a` is a simple associative algebra.

### <a name="val-centre"></a>`Centre`

```sml
val Centre : 'k alg -> 'k alg * ('k vector, 'k vector) MathMap.hom
```

`Centre a` returns `(centerAlg, inclusion)` for `Z(a)`.

### <a name="val-centralidempotents"></a>`CentralIdempotents`

```sml
val CentralIdempotents : budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k alg -> 'k vector list
```

`CentralIdempotents bdg factorPoly a` returns orthogonal central primitive idempotents of `a`.

### <a name="val-centralidempotentsfinite"></a>`CentralIdempotentsFinite`

```sml
val CentralIdempotentsFinite : budget -> 'k RingCtx.finite_field_ctx -> 'k alg -> 'k vector list
```

`CentralIdempotentsFinite bdg ffCtx a` returns central primitive idempotents over finite field `ffCtx`.

### <a name="val-wedderburndecomposition"></a>`WedderburnDecomposition`

```sml
val WedderburnDecomposition : budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k alg -> 'k wedderburn
```

`WedderburnDecomposition bdg factorPoly a` computes the Wedderburn-Malcev decomposition of `a`.

### <a name="val-wedderburndecompositionfinite"></a>`WedderburnDecompositionFinite`

```sml
val WedderburnDecompositionFinite : budget -> 'k RingCtx.finite_field_ctx -> 'k alg -> 'k wedderburn
```

`WedderburnDecompositionFinite bdg ffCtx a` computes the Wedderburn-Malcev decomposition over finite field `ffCtx`.

### <a name="val-wedderburndecompositionrat"></a>`WedderburnDecompositionRat`

```sml
val WedderburnDecompositionRat : budget -> Rational.t alg -> Rational.t wedderburn
```

`WedderburnDecompositionRat bdg a` computes the Wedderburn-Malcev decomposition over `Q`.

### <a name="val-minimalpolynomial"></a>`MinimalPolynomial`

```sml
val MinimalPolynomial : 'k alg * 'k vector -> 'k PolyCtx.poly
```

`MinimalPolynomial (a, x)` returns the minimal polynomial of `x` in `a`.

### <a name="val-characteristicpolynomial"></a>`CharacteristicPolynomial`

```sml
val CharacteristicPolynomial : 'k alg * 'k vector -> 'k PolyCtx.poly
```

`CharacteristicPolynomial (a, x)` returns the regular characteristic polynomial of `x` in `a`.

### <a name="val-trace"></a>`Trace`

```sml
val Trace : 'k alg * 'k vector -> 'k
```

`Trace (a, x)` returns the regular trace of `x`.

### <a name="val-norm"></a>`Norm`

```sml
val Norm : 'k alg * 'k vector -> 'k
```

`Norm (a, x)` returns the regular norm of `x`.

## Maximal Z-orders and ideals

### <a name="val-order"></a>`Order`

```sml
val Order : Rational.t alg * RatMat.t -> z_order
```

`Order (a, basisMat)` constructs a validated `Z`\-order in rational associative algebra `a`.

### <a name="val-discriminant"></a>`Discriminant`

```sml
val Discriminant : z_order -> IntInf.int
```

`Discriminant ord` returns the integer discriminant of `ord`.

### <a name="val-pmaximalorder"></a>`pMaximalOrder`

```sml
val pMaximalOrder : budget -> z_order * IntInf.int -> z_order
```

`pMaximalOrder bdg (ord, p)` computes a `p`\-maximal overorder of `ord` via Round-2.

### <a name="val-maximalorder"></a>`MaximalOrder`

```sml
val MaximalOrder : budget -> z_order -> z_order
```

`MaximalOrder bdg ord` computes a global maximal `Z`\-order containing `ord`.

### <a name="val-ismaximal"></a>`IsMaximal`

```sml
val IsMaximal : budget -> z_order -> bool
```

`IsMaximal bdg ord` tests whether `ord` is a maximal `Z`\-order.

### <a name="val-leftideal"></a>`LeftIdeal`

```sml
val LeftIdeal : z_order * Rational.t vector list -> z_ideal
```

`LeftIdeal (ord, gens)` constructs a full-rank left `ord`\-ideal from rational generators `gens`.

### <a name="val-rightideal"></a>`RightIdeal`

```sml
val RightIdeal : z_order * Rational.t vector list -> z_ideal
```

`RightIdeal (ord, gens)` constructs a full-rank right `ord`\-ideal from rational generators `gens`.

### <a name="val-twosidedideal"></a>`TwoSidedIdeal`

```sml
val TwoSidedIdeal : z_order * Rational.t vector list -> z_ideal
```

`TwoSidedIdeal (ord, gens)` constructs a full-rank two-sided `ord`\-ideal from rational generators `gens`.

### <a name="val-leftorder"></a>`LeftOrder`

```sml
val LeftOrder : z_ideal -> z_order
```

`LeftOrder id` returns the left multiplicator order of `id`.

### <a name="val-rightorder"></a>`RightOrder`

```sml
val RightOrder : z_ideal -> z_order
```

`RightOrder id` returns the right multiplicator order of `id`.

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_ass\_sig.sml; do not edit.</sub>
