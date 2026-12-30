# signature MAGMA_ALG_BAS

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_ALG_BAS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_bas\_sig.sml](../../../../../lib/compat/magma/alg/magma_alg_bas_sig.sml) |

## Synopsis

```sml
signature MAGMA_ALG_BAS
structure MagmaAlgBas :> MAGMA_ALG_BAS where type 'k alg = 'k BasicAlg.t and type 'k mod_rep = 'k BasicAlg.mod_rep and type 'k proj_res = 'k BasicAlg.proj_resolution and type 'k cohom_ring = 'k BasicAlg.cohom_ring and type 'k a_inf_map = 'k BasicAlg.a_infinity_map
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaAlgBas`](../str/MagmaAlgBas.md) | Typed Magma V2.30 basic algebra compatibility facade (`H94`: `AlgBas`), dispatching directly to `BasicAlg`. | [lib/compat/magma/alg/magma\_alg\_bas.sml](../../../../../lib/compat/magma/alg/magma_alg_bas.sml) |

Typed Magma V2.30 basic algebra facade (`H94`: `AlgBas`), wrapping
[`BASIC_ALG`](../../../math/ncalg/sig/BASIC_ALG.md) quivers with relations, projective resolutions, [`Ext`](#val-ext), [`Tor`](#val-tor),
cohomology rings, and `A_infinity` maps.

**Equivalents** Magma V2.30 `H94` (`Basic Algebras`), [`BasicAlgebra`](#val-basicalgebra),
[`NumberOfProjectives`](#val-numberofprojectives), [`SimpleModule`](#val-simplemodule), [`ProjectiveModule`](#val-projectivemodule),
[`InjectiveModule`](#val-injectivemodule), [`ProjectiveCover`](#val-projectivecover), `ProjectiveResolution`,
[`CompactProjectiveResolution`](#val-compactprojectiveresolution), [`CartanMatrix`](#val-cartanmatrix), [`Ext`](#val-ext), [`Tor`](#val-tor),
[`CohomologyRing`](#val-cohomologyring), [`AInfinityRecord`](#val-ainfinityrecord).

## Contents

[Types](#types) &middot;
[Construction, modules, and homological algebra](#construction-modules-and-homological-algebra)

## Interface

<pre>
signature MAGMA_ALG_BAS =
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
  type 'k <a href="#type-mod_rep">mod_rep</a>
  type 'k <a href="#type-proj_res">proj_res</a>
  type 'k <a href="#type-cohom_ring">cohom_ring</a>
  type 'k <a href="#type-a_inf_map">a_inf_map</a>
  type <a href="#type-quiver">quiver</a> = {
    <a href="#fld-quiver.numvertices">numVertices</a> : int,
    <a href="#fld-quiver.arrows">arrows</a> : {id : int, source : int, target : int, name : string} vector
  }
  type <a href="#type-path">path</a> = {
    <a href="#fld-path.startvertex">startVertex</a> : int,
    <a href="#fld-path.endvertex">endVertex</a> : int,
    <a href="#fld-path.arrows">arrows</a> : int list
  }
  val <a href="#val-basicalgebra">BasicAlgebra</a> : budget -&gt; 'k RingCtx.field_ctx * quiver * (path * 'k) list list -&gt; 'k alg
  val <a href="#val-basicalgebrapgroup">BasicAlgebraPGroup</a> : budget -&gt; 'k RingCtx.finite_field_ctx * 'g RingCtx.group_ctx * 'g list -&gt; 'k alg
  val <a href="#val-dimension">Dimension</a> : 'k alg -&gt; int
  val <a href="#val-numberofprojectives">NumberOfProjectives</a> : 'k alg -&gt; int
  val <a href="#val-cartanmatrix">CartanMatrix</a> : 'k alg -&gt; IntMat.t
  val <a href="#val-simplemodule">SimpleModule</a> : 'k alg * int -&gt; 'k mod_rep
  val <a href="#val-projectivemodule">ProjectiveModule</a> : 'k alg * int -&gt; 'k mod_rep
  val <a href="#val-injectivemodule">InjectiveModule</a> : 'k alg * int -&gt; 'k mod_rep
  val <a href="#val-projectivecover">ProjectiveCover</a> : 'k alg * 'k mod_rep -&gt; 'k mod_rep * 'k MatCtx.mat * int vector
  val <a href="#val-compactprojectiveresolution">CompactProjectiveResolution</a> : budget -&gt; 'k alg * 'k mod_rep * int -&gt; 'k proj_res
  val <a href="#val-ext">Ext</a> : budget -&gt; 'k alg * 'k mod_rep * 'k mod_rep * int -&gt; int * 'k MatCtx.mat list
  val <a href="#val-tor">Tor</a> : budget -&gt; 'k alg * 'k mod_rep * 'k mod_rep * int -&gt; int * 'k vector list
  val <a href="#val-cohomologyring">CohomologyRing</a> : budget -&gt; 'k alg * 'k mod_rep * int -&gt; 'k cohom_ring
  val <a href="#val-ainfinityrecord">AInfinityRecord</a> : budget -&gt; 'k alg * 'k mod_rep * int * int -&gt; 'k a_inf_map list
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

Basic algebra handle ([`BASIC_ALG.t`](../../../math/ncalg/sig/BASIC_ALG.md#type-t), refined via `where type`).

### <a name="type-mod_rep"></a>`mod_rep`

```sml
type 'k mod_rep
```

Right basic-algebra module ([`BASIC_ALG.mod_rep`](../../../math/ncalg/sig/BASIC_ALG.md#type-mod_rep), refined via `where type`).

### <a name="type-proj_res"></a>`proj_res`

```sml
type 'k proj_res
```

Compact projective resolution ([`BASIC_ALG.proj_resolution`](../../../math/ncalg/sig/BASIC_ALG.md#type-proj_resolution), refined via `where type`).

### <a name="type-cohom_ring"></a>`cohom_ring`

```sml
type 'k cohom_ring
```

Cohomology ring summary ([`BASIC_ALG.cohom_ring`](../../../math/ncalg/sig/BASIC_ALG.md#type-cohom_ring), refined via `where type`).

### <a name="type-a_inf_map"></a>`a_inf_map`

```sml
type 'k a_inf_map
```

Higher `A_infinity` map ([`BASIC_ALG.a_infinity_map`](../../../math/ncalg/sig/BASIC_ALG.md#type-a_infinity_map), refined via `where type`).

### <a name="type-quiver"></a>`quiver`

```sml
type quiver = {
  numVertices : int,
  arrows : {id : int, source : int, target : int, name : string} vector
}
```

Quiver specification matching [`BASIC_ALG.quiver`](../../../math/ncalg/sig/BASIC_ALG.md#type-quiver).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quiver.numvertices"></a>`numVertices` | `int` |  |
| <a name="fld-quiver.arrows"></a>`arrows` | `{id : int, source : int, target : int, name : string} vector` |  |

### <a name="type-path"></a>`path`

```sml
type path = {
  startVertex : int,
  endVertex : int,
  arrows : int list
}
```

Quiver path matching [`BASIC_ALG.path`](../../../math/ncalg/sig/BASIC_ALG.md#type-path).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-path.startvertex"></a>`startVertex` | `int` |  |
| <a name="fld-path.endvertex"></a>`endVertex` | `int` |  |
| <a name="fld-path.arrows"></a>`arrows` | `int list` |  |

## Construction, modules, and homological algebra

### <a name="val-basicalgebra"></a>`BasicAlgebra`

```sml
val BasicAlgebra : budget -> 'k RingCtx.field_ctx * quiver * (path * 'k) list list -> 'k alg
```

`BasicAlgebra bdg (ctx, q, rels)` builds the Carlson basic algebra `KQ / <rels>`.

### <a name="val-basicalgebrapgroup"></a>`BasicAlgebraPGroup`

```sml
val BasicAlgebraPGroup : budget -> 'k RingCtx.finite_field_ctx * 'g RingCtx.group_ctx * 'g list -> 'k alg
```

`BasicAlgebraPGroup bdg (ffCtx, gCtx, gens)` builds the basic algebra `F_q[P]` for finite `p`\-group `<gens>`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'k alg -> int
```

`Dimension a` returns `dim_K(a)`.

### <a name="val-numberofprojectives"></a>`NumberOfProjectives`

```sml
val NumberOfProjectives : 'k alg -> int
```

`NumberOfProjectives a` returns the number of vertices / indecomposable projectives of `a`.

### <a name="val-cartanmatrix"></a>`CartanMatrix`

```sml
val CartanMatrix : 'k alg -> IntMat.t
```

`CartanMatrix a` returns the integer Cartan matrix of `a`.

### <a name="val-simplemodule"></a>`SimpleModule`

```sml
val SimpleModule : 'k alg * int -> 'k mod_rep
```

`SimpleModule (a, i)` returns simple module `S_i`.

### <a name="val-projectivemodule"></a>`ProjectiveModule`

```sml
val ProjectiveModule : 'k alg * int -> 'k mod_rep
```

`ProjectiveModule (a, i)` returns indecomposable projective module `P_i`.

### <a name="val-injectivemodule"></a>`InjectiveModule`

```sml
val InjectiveModule : 'k alg * int -> 'k mod_rep
```

`InjectiveModule (a, i)` returns indecomposable injective module `I_i`.

### <a name="val-projectivecover"></a>`ProjectiveCover`

```sml
val ProjectiveCover : 'k alg * 'k mod_rep -> 'k mod_rep * 'k MatCtx.mat * int vector
```

`ProjectiveCover (a, m)` returns `(cover, epimorphism, multiplicities)` for `m`.

### <a name="val-compactprojectiveresolution"></a>`CompactProjectiveResolution`

```sml
val CompactProjectiveResolution : budget -> 'k alg * 'k mod_rep * int -> 'k proj_res
```

`CompactProjectiveResolution bdg (a, m, maxDeg)` builds the minimal projective resolution of `m` up to `maxDeg`.

### <a name="val-ext"></a>`Ext`

```sml
val Ext : budget -> 'k alg * 'k mod_rep * 'k mod_rep * int -> int * 'k MatCtx.mat list
```

`Ext bdg (a, m, n, deg)` returns `(dim, cocycleBasis)` for `Ext^deg_a(m, n)`.

### <a name="val-tor"></a>`Tor`

```sml
val Tor : budget -> 'k alg * 'k mod_rep * 'k mod_rep * int -> int * 'k vector list
```

`Tor bdg (a, m, n, deg)` returns `(dim, basis)` for `Tor_deg^a(m, n)`.

### <a name="val-cohomologyring"></a>`CohomologyRing`

```sml
val CohomologyRing : budget -> 'k alg * 'k mod_rep * int -> 'k cohom_ring
```

`CohomologyRing bdg (a, m, maxDeg)` computes the truncated graded cohomology ring `Ext^*_a(m, m)`.

### <a name="val-ainfinityrecord"></a>`AInfinityRecord`

```sml
val AInfinityRecord : budget -> 'k alg * 'k mod_rep * int * int -> 'k a_inf_map list
```

`AInfinityRecord bdg (a, m, maxArity, maxTotalDeg)` computes `A_infinity`\-products `m_2..m_{maxArity}`.

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_bas\_sig.sml; do not edit.</sub>
