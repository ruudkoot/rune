# signature MAGMA_GRPH_RES

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRPH_RES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_grph\_res\_sig.sml](../../../../../lib/compat/magma/geom/magma_grph_res_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRPH_RES
structure MagmaGrphRes :> MAGMA_GRPH_RES where type grph_res = ResGraph.res_graph and type grph_spl = ResGraph.splice_diagram
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrphRes`](../str/MagmaGrphRes.md) | Typed Magma V2.30 resolution graph and splice diagram facade (`H125`: `GrphRes`, `GrphSpl`), dispatching directly to `ResGraph`. | [lib/compat/magma/geom/magma\_grph\_res.sml](../../../../../lib/compat/magma/geom/magma_grph_res.sml) |

Typed Magma V2.30 resolution graph and splice diagram facade (`H125`:
`GrphRes`, `GrphSpl`), wrapping [`RES_GRAPH`](../../../math/scheme/sig/RES_GRAPH.md).

**Equivalents** Magma V2.30 Handbook Chapter H125 (`GrphRes`, `GrphSpl`).

## Contents

[Types](#types) &middot;
[Resolution graphs](#resolution-graphs) &middot;
[Splice diagrams](#splice-diagrams)

## Interface

<pre>
signature MAGMA_GRPH_RES =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxambientdim">maxAmbientDim</a> : int,
    <a href="#fld-budget.maxdegree">maxDegree</a> : int,
    <a href="#fld-budget.maxbasissize">maxBasisSize</a> : int,
    <a href="#fld-budget.maxblowupsteps">maxBlowupSteps</a> : int,
    <a href="#fld-budget.maxtwistrange">maxTwistRange</a> : int,
    <a href="#fld-budget.maxpoints">maxPoints</a> : int,
    <a href="#fld-budget.maxprecisionbits">maxPrecisionBits</a> : int,
    <a href="#fld-budget.maxquadraturenodes">maxQuadratureNodes</a> : int,
    <a href="#fld-budget.maxfancones">maxFanCones</a> : int
  }
  type <a href="#type-grph_res">grph_res</a>
  type <a href="#type-grph_spl">grph_spl</a>
  val <a href="#val-resolutiongraph">ResolutionGraph</a> :
      budget * 'a AlgClosure.closure * {<a href="#fld-resolutiongraph.poly">poly</a> : 'a MPoly.mpoly, <a href="#fld-resolutiongraph.xvar">xVar</a> : int, <a href="#fld-resolutiongraph.yvar">yVar</a> : int}
      -&gt; ('a AlgClosure.closure * grph_res, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-resolutiongraphfromnewtonpolygon">ResolutionGraphFromNewtonPolygon</a> : budget * NewtonPoly.polygon -&gt; grph_res
  val <a href="#val-selfintersections">Selfintersections</a> : grph_res -&gt; int vector
  val <a href="#val-multiplicities">Multiplicities</a> : grph_res -&gt; int vector
  val <a href="#val-canonicalclass">CanonicalClass</a> : grph_res -&gt; int vector
  val <a href="#val-cartanmatrix">CartanMatrix</a> : grph_res -&gt; IntMat.t
  val <a href="#val-deltainvariant">DeltaInvariant</a> : grph_res -&gt; int
  val <a href="#val-milnornumber">MilnorNumber</a> : grph_res -&gt; int
  val <a href="#val-isminimal">IsMinimal</a> : grph_res -&gt; bool
  val <a href="#val-makeminimal">MakeMinimal</a> : grph_res -&gt; grph_res
  val <a href="#val-blowupvertex">BlowupVertex</a> : grph_res * int -&gt; grph_res
  val <a href="#val-blowupedge">BlowupEdge</a> : grph_res * int * int -&gt; grph_res
  val <a href="#val-splicediagram">SpliceDiagram</a> : grph_res -&gt; grph_spl
  val <a href="#val-edgedeterminant">EdgeDeterminant</a> : grph_spl * int * int -&gt; IntInf.int
  val <a href="#val-linking">Linking</a> : grph_spl * int * int -&gt; IntInf.int
  val <a href="#val-isregular">IsRegular</a> : grph_spl -&gt; bool
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAmbientDim : int,
  maxDegree : int,
  maxBasisSize : int,
  maxBlowupSteps : int,
  maxTwistRange : int,
  maxPoints : int,
  maxPrecisionBits : int,
  maxQuadratureNodes : int,
  maxFanCones : int
}
```

Algebraic geometry resource budget matching [`SCHEME_BUDGET.t`](../../../math/scheme/sig/SCHEME_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxambientdim"></a>`maxAmbientDim` | `int` |  |
| <a name="fld-budget.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-budget.maxbasissize"></a>`maxBasisSize` | `int` |  |
| <a name="fld-budget.maxblowupsteps"></a>`maxBlowupSteps` | `int` |  |
| <a name="fld-budget.maxtwistrange"></a>`maxTwistRange` | `int` |  |
| <a name="fld-budget.maxpoints"></a>`maxPoints` | `int` |  |
| <a name="fld-budget.maxprecisionbits"></a>`maxPrecisionBits` | `int` |  |
| <a name="fld-budget.maxquadraturenodes"></a>`maxQuadratureNodes` | `int` |  |
| <a name="fld-budget.maxfancones"></a>`maxFanCones` | `int` |  |

### <a name="type-grph_res"></a>`grph_res`

```sml
type grph_res
```

Dual resolution graph handle ([`RES_GRAPH.res_graph`](../../../math/scheme/sig/RES_GRAPH.md#type-res_graph), refined via `where type`).

### <a name="type-grph_spl"></a>`grph_spl`

```sml
type grph_spl
```

Eisenbud-Neumann splice diagram handle ([`RES_GRAPH.splice_diagram`](../../../math/scheme/sig/RES_GRAPH.md#type-splice_diagram), refined via `where type`).

## Resolution graphs

### <a name="val-resolutiongraph"></a>`ResolutionGraph`

```sml
val ResolutionGraph :
    budget * 'a AlgClosure.closure * {poly : 'a MPoly.mpoly, xVar : int, yVar : int}
    -> ('a AlgClosure.closure * grph_res, 'a GroebnerCtx.poly list) MathError.decision
```

`ResolutionGraph (bdg, ac, args)` resolves bivariate plane singularity `poly(x, y) = 0` at the origin.

**Equivalents** Magma V2.30 H125 [`ResolutionGraph`](#val-resolutiongraph).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolutiongraph.poly"></a>`poly` | `'a MPoly.mpoly` |  |
| <a name="fld-resolutiongraph.xvar"></a>`xVar` | `int` |  |
| <a name="fld-resolutiongraph.yvar"></a>`yVar` | `int` |  |

### <a name="val-resolutiongraphfromnewtonpolygon"></a>`ResolutionGraphFromNewtonPolygon`

```sml
val ResolutionGraphFromNewtonPolygon : budget * NewtonPoly.polygon -> grph_res
```

`ResolutionGraphFromNewtonPolygon (bdg, np)` builds the resolution graph of Newton polygon `np`.

**Equivalents** Magma V2.30 H125 `ResolutionGraph(N)`.

### <a name="val-selfintersections"></a>`Selfintersections`

```sml
val Selfintersections : grph_res -> int vector
```

`Selfintersections g` returns `[E_0^2, ..., E_{n-1}^2]` for resolution graph `g`.

**Equivalents** Magma V2.30 H125 [`Selfintersections`](#val-selfintersections).

### <a name="val-multiplicities"></a>`Multiplicities`

```sml
val Multiplicities : grph_res -> int vector
```

`Multiplicities g` returns the total-transform multiplicities of `g`.

**Equivalents** Magma V2.30 H125 [`Multiplicities`](#val-multiplicities).

### <a name="val-canonicalclass"></a>`CanonicalClass`

```sml
val CanonicalClass : grph_res -> int vector
```

`CanonicalClass g` returns the canonical divisor multiplicities of `g`.

**Equivalents** Magma V2.30 H125 [`CanonicalClass`](#val-canonicalclass).

### <a name="val-cartanmatrix"></a>`CartanMatrix`

```sml
val CartanMatrix : grph_res -> IntMat.t
```

`CartanMatrix g` returns the intersection matrix `(E_i . E_j)` of `g`.

**Equivalents** Magma V2.30 H125 [`CartanMatrix`](#val-cartanmatrix).

### <a name="val-deltainvariant"></a>`DeltaInvariant`

```sml
val DeltaInvariant : grph_res -> int
```

`DeltaInvariant g` returns the local delta-invariant of `g`.

### <a name="val-milnornumber"></a>`MilnorNumber`

```sml
val MilnorNumber : grph_res -> int
```

`MilnorNumber g` returns the local Milnor number of `g`.

### <a name="val-isminimal"></a>`IsMinimal`

```sml
val IsMinimal : grph_res -> bool
```

`IsMinimal g` returns `true` iff `g` is minimal normal crossings.

**Equivalents** Magma V2.30 H125 [`IsMinimal`](#val-isminimal).

### <a name="val-makeminimal"></a>`MakeMinimal`

```sml
val MakeMinimal : grph_res -> grph_res
```

`MakeMinimal g` contracts all superfluous `(-1)`\-vertices of `g`.

**Equivalents** Magma V2.30 H125 [`MakeMinimal`](#val-makeminimal).

### <a name="val-blowupvertex"></a>`BlowupVertex`

```sml
val BlowupVertex : grph_res * int -> grph_res
```

`BlowupVertex (g, v)` blows up a free point on exceptional curve `v`.

**Equivalents** Magma V2.30 H125 `Blowup`.

### <a name="val-blowupedge"></a>`BlowupEdge`

```sml
val BlowupEdge : grph_res * int * int -> grph_res
```

`BlowupEdge (g, u, v)` blows up the intersection of exceptional curves `u` and `v`.

**Equivalents** Magma V2.30 H125 `Blowup`.

## Splice diagrams

### <a name="val-splicediagram"></a>`SpliceDiagram`

```sml
val SpliceDiagram : grph_res -> grph_spl
```

`SpliceDiagram g` converts resolution graph `g` into its Eisenbud-Neumann splice diagram.

**Equivalents** Magma V2.30 H125 [`SpliceDiagram`](#val-splicediagram).

### <a name="val-edgedeterminant"></a>`EdgeDeterminant`

```sml
val EdgeDeterminant : grph_spl * int * int -> IntInf.int
```

`EdgeDeterminant (s, u, v)` computes the edge determinant along edge `(u, v)` of `s`.

**Equivalents** Magma V2.30 H125 [`EdgeDeterminant`](#val-edgedeterminant).

### <a name="val-linking"></a>`Linking`

```sml
val Linking : grph_spl * int * int -> IntInf.int
```

`Linking (s, u, v)` computes the linking number between vertices `u` and `v` in `s`.

**Equivalents** Magma V2.30 H125 [`Linking`](#val-linking).

### <a name="val-isregular"></a>`IsRegular`

```sml
val IsRegular : grph_spl -> bool
```

`IsRegular s` returns `true` iff every internal edge determinant of `s` is positive.

**Equivalents** Magma V2.30 H125 [`IsRegular`](#val-isregular).

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_grph\_res\_sig.sml; do not edit.</sub>
