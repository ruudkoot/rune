# signature MAGMA_ALG_FP

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_FP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_fp\_sig.sml](../../../../../lib/compat/magma/alg/magma_alg_fp_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_FP
structure MagmaAlgFP :> MAGMA_ALG_FP where type 'k free_alg = 'k FpAlg.free_alg and type 'k nc_poly = 'k FpAlg.nc_poly and type 'k fp_alg = 'k FpAlg.fp_alg and type 'k pbw_alg = 'k FpAlg.pbw_alg and type 'k ext_alg = 'k FpAlg.exterior_alg
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgFP`](../str/MagmaAlgFP.md) | Typed Magma V2.30 finitely presented algebra compatibility facade (`H91`: `AlgFP`), dispatching directly to `FpAlg`. | [lib/compat/magma/alg/magma\_alg\_fp.sml](../../../../../lib/compat/magma/alg/magma_alg_fp.sml) |

Typed Magma V2.30 finitely presented algebra facade (`H91`: `AlgFP`),
wrapping [`FP_ALG`](../../../math/ncalg/sig/FP_ALG.md) free algebras, Bergman non-commutative Groebner bases,
Hilbert series, PBW/G-algebras, and exterior algebras.

**Equivalents** Magma V2.30 `H91` (`Finitely Presented Algebras`),
[`FreeAlgebra`](#val-freealgebra), [`QuotientAlgebra`](#val-quotientalgebra), [`GroebnerBasis`](#val-groebnerbasis), [`NormalForm`](#val-normalform),
[`IsFiniteDimensional`](#val-isfinitedimensional), [`HilbertSeries`](#val-hilbertseries), `PBWAlgebra`, [`ExteriorAlgebra`](#val-exterioralgebra).

## Contents

[Types](#types) &middot;
[Free algebras and non-commutative Groebner bases](#free-algebras-and-non-commutative-groebner-bases) &middot;
[PBW / Weyl and exterior algebras](#pbw--weyl-and-exterior-algebras)

## Interface

<pre>
signature MAGMA_ALG_FP =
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
  type 'k <a href="#type-free_alg">free_alg</a>
  type 'k <a href="#type-nc_poly">nc_poly</a>
  type 'k <a href="#type-fp_alg">fp_alg</a>
  type 'k <a href="#type-pbw_alg">pbw_alg</a>
  type 'k <a href="#type-ext_alg">ext_alg</a>
  type 'k <a href="#type-gb_partial">gb_partial</a> = {
    <a href="#fld-gb_partial.partialbasis">partialBasis</a> : 'k nc_poly list,
    <a href="#fld-gb_partial.degreereached">degreeReached</a> : int,
    <a href="#fld-gb_partial.overlapsprocessed">overlapsProcessed</a> : int
  }
  type <a href="#type-hilbert_series">hilbert_series</a> = {
    <a href="#fld-hilbert_series.dims">dims</a> : int vector,
    <a href="#fld-hilbert_series.rationalopt">rationalOpt</a> : (IntPoly.t * IntPoly.t) option,
    <a href="#fld-hilbert_series.isfinitedim">isFiniteDim</a> : bool
  }
  val <a href="#val-freealgebra">FreeAlgebra</a> : 'k RingCtx.field_ctx * string vector -&gt; 'k free_alg
  val <a href="#val-generator">Generator</a> : 'k free_alg * int -&gt; 'k nc_poly
  val <a href="#val-groebnerbasis">GroebnerBasis</a> : budget -&gt; 'k free_alg * 'k nc_poly list -&gt; ('k nc_poly list, 'k gb_partial) MathError.decision
  val <a href="#val-groebnerbasisdegree">GroebnerBasisDegree</a> : budget -&gt; 'k free_alg * 'k nc_poly list * int -&gt; 'k nc_poly list
  val <a href="#val-normalform">NormalForm</a> : 'k free_alg * 'k nc_poly list * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-quotientalgebra">QuotientAlgebra</a> : budget -&gt; 'k free_alg * 'k nc_poly list -&gt; ('k fp_alg, 'k gb_partial) MathError.decision
  val <a href="#val-isfinitedimensional">IsFiniteDimensional</a> : 'k fp_alg -&gt; bool
  val <a href="#val-hilbertseries">HilbertSeries</a> : budget -&gt; 'k fp_alg * int -&gt; hilbert_series
  val <a href="#val-monomialbasis">MonomialBasis</a> : budget -&gt; 'k fp_alg -&gt; int vector vector option
  val <a href="#val-multiplicationtables">MultiplicationTables</a> : budget -&gt; 'k fp_alg -&gt; 'k MatCtx.mat vector option
  val <a href="#val-weylalgebra">WeylAlgebra</a> : 'k RingCtx.field_ctx * int -&gt; 'k pbw_alg
  val <a href="#val-pbwnormalform">PBWNormalForm</a> : 'k pbw_alg * 'k nc_poly -&gt; 'k nc_poly
  val <a href="#val-exterioralgebra">ExteriorAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * int -&gt; 'k ext_alg
  val <a href="#val-exteriorwedge">ExteriorWedge</a> : 'k ext_alg * 'k vector * 'k vector -&gt; 'k vector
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

### <a name="type-free_alg"></a>`free_alg`

```sml
type 'k free_alg
```

Free associative algebra ([`FP_ALG.free_alg`](../../../math/ncalg/sig/FP_ALG.md#type-free_alg), refined via `where type`).

### <a name="type-nc_poly"></a>`nc_poly`

```sml
type 'k nc_poly
```

Non-commutative polynomial ([`FP_ALG.nc_poly`](../../../math/ncalg/sig/FP_ALG.md#type-nc_poly), refined via `where type`).

### <a name="type-fp_alg"></a>`fp_alg`

```sml
type 'k fp_alg
```

Finitely presented quotient algebra ([`FP_ALG.fp_alg`](../../../math/ncalg/sig/FP_ALG.md#type-fp_alg), refined via `where type`).

### <a name="type-pbw_alg"></a>`pbw_alg`

```sml
type 'k pbw_alg
```

PBW / G-algebra ([`FP_ALG.pbw_alg`](../../../math/ncalg/sig/FP_ALG.md#type-pbw_alg), refined via `where type`).

### <a name="type-ext_alg"></a>`ext_alg`

```sml
type 'k ext_alg
```

Exterior algebra ([`FP_ALG.exterior_alg`](../../../math/ncalg/sig/FP_ALG.md#type-exterior_alg), refined via `where type`).

### <a name="type-gb_partial"></a>`gb_partial`

```sml
type 'k gb_partial = {
  partialBasis : 'k nc_poly list,
  degreeReached : int,
  overlapsProcessed : int
}
```

Partial Groebner basis witness matching [`FP_ALG.gb_partial`](../../../math/ncalg/sig/FP_ALG.md#type-gb_partial).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gb_partial.partialbasis"></a>`partialBasis` | `'k nc_poly list` |  |
| <a name="fld-gb_partial.degreereached"></a>`degreeReached` | `int` |  |
| <a name="fld-gb_partial.overlapsprocessed"></a>`overlapsProcessed` | `int` |  |

### <a name="type-hilbert_series"></a>`hilbert_series`

```sml
type hilbert_series = {
  dims : int vector,
  rationalOpt : (IntPoly.t * IntPoly.t) option,
  isFiniteDim : bool
}
```

Graded Hilbert series summary matching [`FP_ALG.hilbert_series`](../../../math/ncalg/sig/FP_ALG.md#type-hilbert_series).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hilbert_series.dims"></a>`dims` | `int vector` |  |
| <a name="fld-hilbert_series.rationalopt"></a>`rationalOpt` | `(IntPoly.t * IntPoly.t) option` |  |
| <a name="fld-hilbert_series.isfinitedim"></a>`isFiniteDim` | `bool` |  |

## Free algebras and non-commutative Groebner bases

### <a name="val-freealgebra"></a>`FreeAlgebra`

```sml
val FreeAlgebra : 'k RingCtx.field_ctx * string vector -> 'k free_alg
```

`FreeAlgebra (ctx, vars)` constructs `K<vars>` with default degree-lexicographic order.

**Equivalents** Magma V2.30 [`FreeAlgebra`](#val-freealgebra).

### <a name="val-generator"></a>`Generator`

```sml
val Generator : 'k free_alg * int -> 'k nc_poly
```

`Generator (fa, i)` returns the 0-based generator `x_i` of `fa`.

### <a name="val-groebnerbasis"></a>`GroebnerBasis`

```sml
val GroebnerBasis : budget -> 'k free_alg * 'k nc_poly list -> ('k nc_poly list, 'k gb_partial) MathError.decision
```

`GroebnerBasis bdg (fa, gens)` runs Bergman degree-bounded non-commutative Groebner completion.

### <a name="val-groebnerbasisdegree"></a>`GroebnerBasisDegree`

```sml
val GroebnerBasisDegree : budget -> 'k free_alg * 'k nc_poly list * int -> 'k nc_poly list
```

`GroebnerBasisDegree bdg (fa, gens, deg)` computes a truncated Groebner basis up to total degree `deg`.

### <a name="val-normalform"></a>`NormalForm`

```sml
val NormalForm : 'k free_alg * 'k nc_poly list * 'k nc_poly -> 'k nc_poly
```

`NormalForm (fa, basis, p)` reduces `p` modulo `basis` in `fa`.

### <a name="val-quotientalgebra"></a>`QuotientAlgebra`

```sml
val QuotientAlgebra : budget -> 'k free_alg * 'k nc_poly list -> ('k fp_alg, 'k gb_partial) MathError.decision
```

`QuotientAlgebra bdg (fa, rels)` builds `fa / <rels>` by completing its Groebner basis under `bdg`.

### <a name="val-isfinitedimensional"></a>`IsFiniteDimensional`

```sml
val IsFiniteDimensional : 'k fp_alg -> bool
```

`IsFiniteDimensional a` decides finite-dimensionality of `a` via its Ufnarovskii graph.

### <a name="val-hilbertseries"></a>`HilbertSeries`

```sml
val HilbertSeries : budget -> 'k fp_alg * int -> hilbert_series
```

`HilbertSeries bdg (a, maxDeg)` computes graded dimensions and rational Hilbert series of `a`.

### <a name="val-monomialbasis"></a>`MonomialBasis`

```sml
val MonomialBasis : budget -> 'k fp_alg -> int vector vector option
```

`MonomialBasis bdg a` returns normal basis words of finite-dimensional `a`, or `NONE` if infinite.

### <a name="val-multiplicationtables"></a>`MultiplicationTables`

```sml
val MultiplicationTables : budget -> 'k fp_alg -> 'k MatCtx.mat vector option
```

`MultiplicationTables bdg a` extracts finite-dimensional quotient multiplication tables, or `NONE` if infinite.

## PBW / Weyl and exterior algebras

### <a name="val-weylalgebra"></a>`WeylAlgebra`

```sml
val WeylAlgebra : 'k RingCtx.field_ctx * int -> 'k pbw_alg
```

`WeylAlgebra (ctx, n)` constructs the `n`\-th Weyl PBW algebra `A_n(K)`.

### <a name="val-pbwnormalform"></a>`PBWNormalForm`

```sml
val PBWNormalForm : 'k pbw_alg * 'k nc_poly -> 'k nc_poly
```

`PBWNormalForm (a, p)` rewrites `p` into canonical PBW ordered form in `a`.

### <a name="val-exterioralgebra"></a>`ExteriorAlgebra`

```sml
val ExteriorAlgebra : budget -> 'k RingCtx.field_ctx * int -> 'k ext_alg
```

`ExteriorAlgebra bdg (ctx, n)` constructs the exterior algebra `Lambda(K^n)` of dimension `2^n`.

### <a name="val-exteriorwedge"></a>`ExteriorWedge`

```sml
val ExteriorWedge : 'k ext_alg * 'k vector * 'k vector -> 'k vector
```

`ExteriorWedge (ea, x, y)` computes the wedge product `x /\ y` in `ea`.

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_fp\_sig.sml; do not edit.</sub>
