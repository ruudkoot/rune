# signature RES_GRAPH

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; **RES_GRAPH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/math/scheme/res\_graph\_sig.sml](../../../../../lib/math/scheme/res_graph_sig.sml) |

## Synopsis

```sml
signature RES_GRAPH
structure ResGraph :> RES_GRAPH where type 'a curve = 'a AlgCurve.curve
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ResGraph`](../str/ResGraph.md) |  | [lib/math/scheme/res\_graph.sml](../../../../../lib/math/scheme/res_graph.sml) |

Embedded desingularization of plane curve singularities, dual resolution
graphs, intersection matrices, and Eisenbud-Neumann splice diagrams.

Combines iterated point blowups with [`NewtonPoly`](../../poly/str/NewtonPoly.md) Puiseux branch expansions
to compute minimal normal-crossings dual resolution graphs, self-intersections,
multiplicities, Milnor and delta invariants, and splice diagrams.

**Equivalents** Magma V2.30 H125 `ResolutionGraph`, `SpliceDiagram`,
`CartanMatrix`, `Selfintersections`, `Multiplicities`, `CanonicalClass`,
`IsMinimal`, `MakeMinimal`, `EdgeDeterminant`, `Linking`, `IsRegular`.

## Contents

[Types](#types) &middot;
[Construction and embedded desingularization](#construction-and-embedded-desingularization) &middot;
[Resolution graph inspection and manipulation](#resolution-graph-inspection-and-manipulation) &middot;
[Eisenbud-Neumann splice diagrams](#eisenbud-neumann-splice-diagrams)

## Interface

<pre>
signature RES_GRAPH =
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
  type 'a <a href="#type-curve">curve</a>
  type <a href="#type-res_vertex">res_vertex</a> = {
    <a href="#fld-res_vertex.id">id</a> : int,
    <a href="#fld-res_vertex.selfintersection">selfIntersection</a> : int,
    <a href="#fld-res_vertex.multiplicity">multiplicity</a> : int,
    <a href="#fld-res_vertex.canonicalmult">canonicalMult</a> : int,
    <a href="#fld-res_vertex.strictbranches">strictBranches</a> : int,
    <a href="#fld-res_vertex.blowuplevel">blowupLevel</a> : int
  }
  type <a href="#type-res_edge">res_edge</a> = {
    <a href="#fld-res_edge.src">src</a> : int,
    <a href="#fld-res_edge.dst">dst</a> : int,
    <a href="#fld-res_edge.weight">weight</a> : int
  }
  type <a href="#type-res_graph">res_graph</a>
  type <a href="#type-splice_vertex">splice_vertex</a> = {
    <a href="#fld-splice_vertex.id">id</a> : int,
    <a href="#fld-splice_vertex.isnode">isNode</a> : bool,
    <a href="#fld-splice_vertex.isarrowhead">isArrowhead</a> : bool,
    <a href="#fld-splice_vertex.multiplicity">multiplicity</a> : int
  }
  type <a href="#type-splice_edge">splice_edge</a> = {
    <a href="#fld-splice_edge.src">src</a> : int,
    <a href="#fld-splice_edge.dst">dst</a> : int,
    <a href="#fld-splice_edge.nearweight">nearWeight</a> : int,
    <a href="#fld-splice_edge.farweight">farWeight</a> : int
  }
  type <a href="#type-splice_diagram">splice_diagram</a>
  type 'k <a href="#type-puiseux_summary">puiseux_summary</a> = {
    <a href="#fld-puiseux_summary.branches">branches</a> : 'k NewtonPoly.puiseux_branch list,
    <a href="#fld-puiseux_summary.deltainvariant">deltaInvariant</a> : int,
    <a href="#fld-puiseux_summary.milnornumber">milnorNumber</a> : int,
    <a href="#fld-puiseux_summary.branchintersectionmat">branchIntersectionMat</a> : IntMat.t
  }
  val <a href="#val-fromcurveatpoint">fromCurveAtPoint</a> :
      budget -&gt; 'a AlgClosure.closure * 'a curve * 'a vector
      -&gt; ('a AlgClosure.closure * res_graph, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-frombivariateatorigin">fromBivariateAtOrigin</a> :
      budget -&gt; 'a AlgClosure.closure * {<a href="#fld-frombivariateatorigin.poly">poly</a> : 'a MPoly.mpoly, <a href="#fld-frombivariateatorigin.xvar">xVar</a> : int, <a href="#fld-frombivariateatorigin.yvar">yVar</a> : int}
      -&gt; ('a AlgClosure.closure * res_graph, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-fromnewtonpolygon">fromNewtonPolygon</a> : budget -&gt; NewtonPoly.polygon -&gt; res_graph
  val <a href="#val-fromgraphdata">fromGraphData</a> : {<a href="#fld-fromgraphdata.vertices">vertices</a> : res_vertex list, <a href="#fld-fromgraphdata.edges">edges</a> : res_edge list} -&gt; res_graph
  val <a href="#val-puiseuxanalysis">puiseuxAnalysis</a> :
      budget -&gt; 'a AlgClosure.closure * {<a href="#fld-puiseuxanalysis.poly">poly</a> : 'a MPoly.mpoly, <a href="#fld-puiseuxanalysis.xvar">xVar</a> : int, <a href="#fld-puiseuxanalysis.yvar">yVar</a> : int, <a href="#fld-puiseuxanalysis.precterms">precTerms</a> : int}
      -&gt; ('a AlgClosure.closure * 'a puiseux_summary, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-vertices">vertices</a> : res_graph -&gt; res_vertex list
  val <a href="#val-edges">edges</a> : res_graph -&gt; res_edge list
  val <a href="#val-numvertices">numVertices</a> : res_graph -&gt; int
  val <a href="#val-selfintersections">selfIntersections</a> : res_graph -&gt; int vector
  val <a href="#val-multiplicities">multiplicities</a> : res_graph -&gt; int vector
  val <a href="#val-canonicalmultiplicities">canonicalMultiplicities</a> : res_graph -&gt; int vector
  val <a href="#val-intersectionmatrix">intersectionMatrix</a> : res_graph -&gt; IntMat.t
  val <a href="#val-cartandeterminant">cartanDeterminant</a> : res_graph -&gt; IntInf.int
  val <a href="#val-deltainvariant">deltaInvariant</a> : res_graph -&gt; int
  val <a href="#val-milnornumber">milnorNumber</a> : res_graph -&gt; int
  val <a href="#val-numbranches">numBranches</a> : res_graph -&gt; int
  val <a href="#val-isminimal">isMinimal</a> : res_graph -&gt; bool
  val <a href="#val-makeminimal">makeMinimal</a> : res_graph -&gt; res_graph
  val <a href="#val-isnormalcrossings">isNormalCrossings</a> : res_graph -&gt; bool
  val <a href="#val-blowupvertex">blowupVertex</a> : res_graph * int -&gt; res_graph
  val <a href="#val-blowupedge">blowupEdge</a> : res_graph * int * int -&gt; res_graph
  val <a href="#val-connectgraphs">connectGraphs</a> : res_graph * res_graph * int * int -&gt; res_graph
  val <a href="#val-equal">equal</a> : res_graph * res_graph -&gt; bool
  val <a href="#val-tostring">toString</a> : res_graph -&gt; string
  val <a href="#val-splicediagram">spliceDiagram</a> : res_graph -&gt; splice_diagram
  val <a href="#val-splicefrombivariate">spliceFromBivariate</a> :
      budget -&gt; 'a AlgClosure.closure * {<a href="#fld-splicefrombivariate.poly">poly</a> : 'a MPoly.mpoly, <a href="#fld-splicefrombivariate.xvar">xVar</a> : int, <a href="#fld-splicefrombivariate.yvar">yVar</a> : int}
      -&gt; ('a AlgClosure.closure * splice_diagram, 'a GroebnerCtx.poly list) MathError.decision
  val <a href="#val-splicevertices">spliceVertices</a> : splice_diagram -&gt; splice_vertex list
  val <a href="#val-spliceedges">spliceEdges</a> : splice_diagram -&gt; splice_edge list
  val <a href="#val-edgedeterminant">edgeDeterminant</a> : splice_diagram * int * int -&gt; IntInf.int
  val <a href="#val-linkingnumber">linkingNumber</a> : splice_diagram * int * int -&gt; IntInf.int
  val <a href="#val-isregularsplice">isRegularSplice</a> : splice_diagram -&gt; bool
  val <a href="#val-splicetostring">spliceToString</a> : splice_diagram -&gt; string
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

Algebraic geometry resource budget matching [`SCHEME_BUDGET.t`](../sig/SCHEME_BUDGET.md#type-t).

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

### <a name="type-curve"></a>`curve`

```sml
type 'a curve
```

Algebraic curve handle matching [`ALG_CURVE.curve`](../sig/ALG_CURVE.md#type-curve) (refined via `where type`).

### <a name="type-res_vertex"></a>`res_vertex`

```sml
type res_vertex = {
  id : int,
  selfIntersection : int,
  multiplicity : int,
  canonicalMult : int,
  strictBranches : int,
  blowupLevel : int
}
```

Vertex of a dual resolution graph representing an exceptional rational curve `E_i`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-res_vertex.id"></a>`id` | `int` | 0-based vertex index. |
| <a name="fld-res_vertex.selfintersection"></a>`selfIntersection` | `int` | Self-intersection number `E_i^2 <= ~1`. |
| <a name="fld-res_vertex.multiplicity"></a>`multiplicity` | `int` | Total-transform multiplicity `m_i >= 1` along `E_i`. |
| <a name="fld-res_vertex.canonicalmult"></a>`canonicalMult` | `int` | Discrepancy / canonical divisor multiplicity `k_i`. |
| <a name="fld-res_vertex.strictbranches"></a>`strictBranches` | `int` | Number of strict-transform curve branches meeting `E_i` transversely. |
| <a name="fld-res_vertex.blowuplevel"></a>`blowupLevel` | `int` | Blowup generation at which `E_i` was introduced. |

### <a name="type-res_edge"></a>`res_edge`

```sml
type res_edge = {
  src : int,
  dst : int,
  weight : int
}
```

Weighted edge connecting two intersecting exceptional divisors in a resolution graph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-res_edge.src"></a>`src` | `int` | 0-based source vertex id. |
| <a name="fld-res_edge.dst"></a>`dst` | `int` | 0-based destination vertex id. |
| <a name="fld-res_edge.weight"></a>`weight` | `int` | Intersection number `E_src . E_dst >= 1`. |

### <a name="type-res_graph"></a>`res_graph`

```sml
type res_graph
```

Immutable dual resolution graph of a plane curve singularity.

### <a name="type-splice_vertex"></a>`splice_vertex`

```sml
type splice_vertex = {
  id : int,
  isNode : bool,
  isArrowhead : bool,
  multiplicity : int
}
```

Vertex of an Eisenbud-Neumann splice diagram (node, leaf, or arrowhead branch).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-splice_vertex.id"></a>`id` | `int` | 0-based splice vertex index. |
| <a name="fld-splice_vertex.isnode"></a>`isNode` | `bool` | `true` iff vertex has valency `>= 3`. |
| <a name="fld-splice_vertex.isarrowhead"></a>`isArrowhead` | `bool` | `true` iff vertex represents a strict-transform branch arrowhead. |
| <a name="fld-splice_vertex.multiplicity"></a>`multiplicity` | `int` | Branch multiplicity (`1` for reduced branches). |

### <a name="type-splice_edge"></a>`splice_edge`

```sml
type splice_edge = {
  src : int,
  dst : int,
  nearWeight : int,
  farWeight : int
}
```

Edge of an Eisenbud-Neumann splice diagram carrying near and far edge weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-splice_edge.src"></a>`src` | `int` | 0-based source splice vertex id. |
| <a name="fld-splice_edge.dst"></a>`dst` | `int` | 0-based destination splice vertex id. |
| <a name="fld-splice_edge.nearweight"></a>`nearWeight` | `int` | Weight adjacent to `src` (`det` of complementary subtree). |
| <a name="fld-splice_edge.farweight"></a>`farWeight` | `int` | Weight adjacent to `dst`. |

### <a name="type-splice_diagram"></a>`splice_diagram`

```sml
type splice_diagram
```

Immutable Eisenbud-Neumann splice diagram of a plane curve singularity.

### <a name="type-puiseux_summary"></a>`puiseux_summary`

```sml
type 'k puiseux_summary = {
  branches : 'k NewtonPoly.puiseux_branch list,
  deltaInvariant : int,
  milnorNumber : int,
  branchIntersectionMat : IntMat.t
}
```

Local Puiseux branch summary extracted via [`NewtonPoly`](../../poly/str/NewtonPoly.md) around the origin.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-puiseux_summary.branches"></a>`branches` | `'k NewtonPoly.puiseux_branch list` | Distinct Galois-orbit Puiseux branches at the singularity. |
| <a name="fld-puiseux_summary.deltainvariant"></a>`deltaInvariant` | `int` | Local delta-invariant `delta_P`. |
| <a name="fld-puiseux_summary.milnornumber"></a>`milnorNumber` | `int` | Local Milnor number `mu_P = 2*delta_P - r + 1`. |
| <a name="fld-puiseux_summary.branchintersectionmat"></a>`branchIntersectionMat` | `IntMat.t` | Pairwise intersection matrix among local branches. |

## Construction and embedded desingularization

### <a name="val-fromcurveatpoint"></a>`fromCurveAtPoint`

```sml
val fromCurveAtPoint :
    budget -> 'a AlgClosure.closure * 'a curve * 'a vector
    -> ('a AlgClosure.closure * res_graph, 'a GroebnerCtx.poly list) MathError.decision
```

`fromCurveAtPoint bdg (ac, c, pt)` resolves the singularity of plane curve `c` at `pt` over `ac`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `c` is not a plane curve or `pt` does not lie on `c`.

**Equivalents** Magma V2.30 H125 `ResolutionGraph(C, P)`.

### <a name="val-frombivariateatorigin"></a>`fromBivariateAtOrigin`

```sml
val fromBivariateAtOrigin :
    budget -> 'a AlgClosure.closure * {poly : 'a MPoly.mpoly, xVar : int, yVar : int}
    -> ('a AlgClosure.closure * res_graph, 'a GroebnerCtx.poly list) MathError.decision
```

`fromBivariateAtOrigin bdg (ac, args)` resolves bivariate singularity `poly(x, y) = 0` at `(0, 0)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `xVar`/`yVar` are invalid or `poly(0, 0) <> 0`.

**Equivalents** Magma V2.30 H125 `ResolutionGraph(f)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frombivariateatorigin.poly"></a>`poly` | `'a MPoly.mpoly` |  |
| <a name="fld-frombivariateatorigin.xvar"></a>`xVar` | `int` |  |
| <a name="fld-frombivariateatorigin.yvar"></a>`yVar` | `int` |  |

### <a name="val-fromnewtonpolygon"></a>`fromNewtonPolygon`

```sml
val fromNewtonPolygon : budget -> NewtonPoly.polygon -> res_graph
```

`fromNewtonPolygon bdg np` builds the toric resolution graph determined by Newton polygon `np`.

**Equivalents** Magma V2.30 H125 `ResolutionGraph(N)`.

### <a name="val-fromgraphdata"></a>`fromGraphData`

```sml
val fromGraphData : {vertices : res_vertex list, edges : res_edge list} -> res_graph
```

`fromGraphData {vertices, edges}` validates and constructs a dual resolution graph directly.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on out-of-range vertex ids, duplicate edges, or non-negative self-intersections.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgraphdata.vertices"></a>`vertices` | `res_vertex list` |  |
| <a name="fld-fromgraphdata.edges"></a>`edges` | `res_edge list` |  |

### <a name="val-puiseuxanalysis"></a>`puiseuxAnalysis`

```sml
val puiseuxAnalysis :
    budget -> 'a AlgClosure.closure * {poly : 'a MPoly.mpoly, xVar : int, yVar : int, precTerms : int}
    -> ('a AlgClosure.closure * 'a puiseux_summary, 'a GroebnerCtx.poly list) MathError.decision
```

`puiseuxAnalysis bdg (ac, args)` computes Puiseux branches, delta-invariant, Milnor number, and branch intersections.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` in positive characteristic or invalid variables.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-puiseuxanalysis.poly"></a>`poly` | `'a MPoly.mpoly` |  |
| <a name="fld-puiseuxanalysis.xvar"></a>`xVar` | `int` |  |
| <a name="fld-puiseuxanalysis.yvar"></a>`yVar` | `int` |  |
| <a name="fld-puiseuxanalysis.precterms"></a>`precTerms` | `int` |  |

## Resolution graph inspection and manipulation

### <a name="val-vertices"></a>`vertices`

```sml
val vertices : res_graph -> res_vertex list
```

`vertices g` returns all exceptional-divisor vertices of `g` ordered by `id`.

**Equivalents** Magma V2.30 H125 `Vertices`.

### <a name="val-edges"></a>`edges`

```sml
val edges : res_graph -> res_edge list
```

`edges g` returns all intersection edges of `g`.

**Equivalents** Magma V2.30 H125 `Edges`.

### <a name="val-numvertices"></a>`numVertices`

```sml
val numVertices : res_graph -> int
```

`numVertices g` returns the number of exceptional components in `g`.

### <a name="val-selfintersections"></a>`selfIntersections`

```sml
val selfIntersections : res_graph -> int vector
```

`selfIntersections g` returns the vector of self-intersection numbers `[E_0^2, ..., E_{n-1}^2]`.

**Equivalents** Magma V2.30 H125 `Selfintersections`.

### <a name="val-multiplicities"></a>`multiplicities`

```sml
val multiplicities : res_graph -> int vector
```

`multiplicities g` returns the total-transform multiplicity vector `[m_0, ..., m_{n-1}]`.

**Equivalents** Magma V2.30 H125 `Multiplicities`.

### <a name="val-canonicalmultiplicities"></a>`canonicalMultiplicities`

```sml
val canonicalMultiplicities : res_graph -> int vector
```

`canonicalMultiplicities g` returns the canonical divisor coefficient vector `[k_0, ..., k_{n-1}]`.

**Equivalents** Magma V2.30 H125 `CanonicalClass`.

### <a name="val-intersectionmatrix"></a>`intersectionMatrix`

```sml
val intersectionMatrix : res_graph -> IntMat.t
```

`intersectionMatrix g` returns the symmetric negative-definite intersection matrix `(E_i . E_j)`.

**Equivalents** Magma V2.30 H125 `CartanMatrix`, `IntersectionMatrix`.

### <a name="val-cartandeterminant"></a>`cartanDeterminant`

```sml
val cartanDeterminant : res_graph -> IntInf.int
```

`cartanDeterminant g` returns `det (-intersectionMatrix g)` (`1` for smooth blowup trees).

### <a name="val-deltainvariant"></a>`deltaInvariant`

```sml
val deltaInvariant : res_graph -> int
```

`deltaInvariant g` computes the local delta-invariant implied by resolution graph `g`.

### <a name="val-milnornumber"></a>`milnorNumber`

```sml
val milnorNumber : res_graph -> int
```

`milnorNumber g` computes the local Milnor number `2 * deltaInvariant g - numBranches g + 1`.

### <a name="val-numbranches"></a>`numBranches`

```sml
val numBranches : res_graph -> int
```

`numBranches g` returns the total count of strict-transform curve branches attached to `g`.

### <a name="val-isminimal"></a>`isMinimal`

```sml
val isMinimal : res_graph -> bool
```

`isMinimal g` returns `true` iff no `(-1)`\-vertex of `g` can be contracted while keeping normal crossings.

**Equivalents** Magma V2.30 H125 `IsMinimal`.

### <a name="val-makeminimal"></a>`makeMinimal`

```sml
val makeMinimal : res_graph -> res_graph
```

`makeMinimal g` contracts all superfluous `(-1)`\-vertices of `g` preserving normal crossings.

**Equivalents** Magma V2.30 H125 `MakeMinimal`.

### <a name="val-isnormalcrossings"></a>`isNormalCrossings`

```sml
val isNormalCrossings : res_graph -> bool
```

`isNormalCrossings g` returns `true` iff `g` is a valid simple normal-crossings tree.

### <a name="val-blowupvertex"></a>`blowupVertex`

```sml
val blowupVertex : res_graph * int -> res_graph
```

`blowupVertex (g, vId)` performs a combinatorial blowup at a free point on exceptional curve `vId`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `vId` is out of range.

**Equivalents** Magma V2.30 H125 `Blowup`.

### <a name="val-blowupedge"></a>`blowupEdge`

```sml
val blowupEdge : res_graph * int * int -> res_graph
```

`blowupEdge (g, srcId, dstId)` performs a combinatorial blowup at the intersection point of `srcId` and `dstId`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `(srcId, dstId)` is not an edge of `g`.

**Equivalents** Magma V2.30 H125 `Blowup`.

### <a name="val-connectgraphs"></a>`connectGraphs`

```sml
val connectGraphs : res_graph * res_graph * int * int -> res_graph
```

`connectGraphs (g1, g2, v1, v2)` joins two resolution graphs by an edge between `v1` in `g1` and `v2` in `g2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v1` or `v2` is out of range.

**Equivalents** Magma V2.30 H125 `Connect`.

### <a name="val-equal"></a>`equal`

```sml
val equal : res_graph * res_graph -> bool
```

`equal (g1, g2)` tests structural equality of resolution graphs `g1` and `g2`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : res_graph -> string
```

`toString g` formats resolution graph `g` as a readable ASCII summary.

## Eisenbud-Neumann splice diagrams

### <a name="val-splicediagram"></a>`spliceDiagram`

```sml
val spliceDiagram : res_graph -> splice_diagram
```

`spliceDiagram g` converts dual resolution graph `g` into its Eisenbud-Neumann splice diagram.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is not a negative-definite tree.

**Equivalents** Magma V2.30 H125 `SpliceDiagram`.

### <a name="val-splicefrombivariate"></a>`spliceFromBivariate`

```sml
val spliceFromBivariate :
    budget -> 'a AlgClosure.closure * {poly : 'a MPoly.mpoly, xVar : int, yVar : int}
    -> ('a AlgClosure.closure * splice_diagram, 'a GroebnerCtx.poly list) MathError.decision
```

`spliceFromBivariate bdg (ac, args)` computes the Eisenbud-Neumann splice diagram of `poly(x, y) = 0` at `(0, 0)`.

**Equivalents** Magma V2.30 H125 `SpliceDiagram(f)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-splicefrombivariate.poly"></a>`poly` | `'a MPoly.mpoly` |  |
| <a name="fld-splicefrombivariate.xvar"></a>`xVar` | `int` |  |
| <a name="fld-splicefrombivariate.yvar"></a>`yVar` | `int` |  |

### <a name="val-splicevertices"></a>`spliceVertices`

```sml
val spliceVertices : splice_diagram -> splice_vertex list
```

`spliceVertices s` returns all vertices of splice diagram `s`.

**Equivalents** Magma V2.30 H125 `Vertices`.

### <a name="val-spliceedges"></a>`spliceEdges`

```sml
val spliceEdges : splice_diagram -> splice_edge list
```

`spliceEdges s` returns all weighted edges of splice diagram `s`.

**Equivalents** Magma V2.30 H125 `Edges`.

### <a name="val-edgedeterminant"></a>`edgeDeterminant`

```sml
val edgeDeterminant : splice_diagram * int * int -> IntInf.int
```

`edgeDeterminant (s, u, v)` computes the Eisenbud-Neumann edge determinant along edge `(u, v)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `(u, v)` is not an edge of `s`.

**Equivalents** Magma V2.30 H125 `EdgeDeterminant`.

### <a name="val-linkingnumber"></a>`linkingNumber`

```sml
val linkingNumber : splice_diagram * int * int -> IntInf.int
```

`linkingNumber (s, v1, v2)` computes the linking number between two vertices or arrowheads in `s`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v1` or `v2` is out of range.

**Equivalents** Magma V2.30 H125 `Linking`.

### <a name="val-isregularsplice"></a>`isRegularSplice`

```sml
val isRegularSplice : splice_diagram -> bool
```

`isRegularSplice s` returns `true` iff every internal edge of `s` has positive edge determinant.

**Equivalents** Magma V2.30 H125 `IsRegular`.

### <a name="val-splicetostring"></a>`spliceToString`

```sml
val spliceToString : splice_diagram -> string
```

`spliceToString s` formats splice diagram `s` as a readable ASCII summary.

---

<sub>Generated by runedoc from lib/math/scheme/res\_graph\_sig.sml; do not edit.</sub>
