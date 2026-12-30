# structure ResGraph

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **ResGraph**

|  |  |
| --- | --- |
| Signature | [`RES_GRAPH`](../sig/RES_GRAPH.md) |
| Status | required |
| Members | 41 |
| Tests | not listed |
| Source | [lib/math/scheme/res\_graph.sml](../../../../../lib/math/scheme/res_graph.sml) |

## Synopsis

```sml
structure ResGraph :> RES_GRAPH where type 'a curve = 'a AlgCurve.curve
```

## Members

What each means is on [`RES_GRAPH`](../sig/RES_GRAPH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/RES_GRAPH.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| type | [`curve`](../sig/RES_GRAPH.md#type-curve) | `'a AlgCurve.curve` |
| type | [`puiseux_summary`](../sig/RES_GRAPH.md#type-puiseux_summary) | `{branchIntersectionMat : IntMat.t, branches : {characteristicExps : Rational.t list, multiplicity : int, ramification : int, series : 'a AlgClosure.elt PuiseuxSeries.pser} list, deltaInvariant : int, milnorNumber : int}` |
| type | [`res_edge`](../sig/RES_GRAPH.md#type-res_edge) | `{dst : int, src : int, weight : int}` |
| type | [`res_graph`](../sig/RES_GRAPH.md#type-res_graph) | *a type of its own* |
| type | [`res_vertex`](../sig/RES_GRAPH.md#type-res_vertex) | `{blowupLevel : int, canonicalMult : int, id : int, multiplicity : int, selfIntersection : int, strictBranches : int}` |
| type | [`splice_diagram`](../sig/RES_GRAPH.md#type-splice_diagram) | *a type of its own* |
| type | [`splice_edge`](../sig/RES_GRAPH.md#type-splice_edge) | `{dst : int, farWeight : int, nearWeight : int, src : int}` |
| type | [`splice_vertex`](../sig/RES_GRAPH.md#type-splice_vertex) | `{id : int, isArrowhead : bool, isNode : bool, multiplicity : int}` |
| val | [`blowupEdge`](../sig/RES_GRAPH.md#val-blowupedge) | `res_graph * int * int -> res_graph` |
| val | [`blowupVertex`](../sig/RES_GRAPH.md#val-blowupvertex) | `res_graph * int -> res_graph` |
| val | [`canonicalMultiplicities`](../sig/RES_GRAPH.md#val-canonicalmultiplicities) | `res_graph -> int vector` |
| val | [`cartanDeterminant`](../sig/RES_GRAPH.md#val-cartandeterminant) | `res_graph -> IntInf.int` |
| val | [`connectGraphs`](../sig/RES_GRAPH.md#val-connectgraphs) | `res_graph * res_graph * int * int -> res_graph` |
| val | [`deltaInvariant`](../sig/RES_GRAPH.md#val-deltainvariant) | `res_graph -> int` |
| val | [`edgeDeterminant`](../sig/RES_GRAPH.md#val-edgedeterminant) | `splice_diagram * int * int -> IntInf.int` |
| val | [`edges`](../sig/RES_GRAPH.md#val-edges) | `res_graph -> res_edge list` |
| val | [`equal`](../sig/RES_GRAPH.md#val-equal) | `res_graph * res_graph -> bool` |
| val | [`fromBivariateAtOrigin`](../sig/RES_GRAPH.md#val-frombivariateatorigin) | `budget -> 'a AlgClosure.closure * {poly : 'a MPoly.mpoly, xVar : int, yVar : int} -> ('a AlgClosure.closure * res_graph, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`fromCurveAtPoint`](../sig/RES_GRAPH.md#val-fromcurveatpoint) | `budget -> 'a AlgClosure.closure * 'a AlgCurve.curve * 'a vector -> ('a AlgClosure.closure * res_graph, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`fromGraphData`](../sig/RES_GRAPH.md#val-fromgraphdata) | `{edges : res_edge list, vertices : res_vertex list} -> res_graph` |
| val | [`fromNewtonPolygon`](../sig/RES_GRAPH.md#val-fromnewtonpolygon) | `budget -> NewtonPoly.polygon -> res_graph` |
| val | [`intersectionMatrix`](../sig/RES_GRAPH.md#val-intersectionmatrix) | `res_graph -> IntMat.t` |
| val | [`isMinimal`](../sig/RES_GRAPH.md#val-isminimal) | `res_graph -> bool` |
| val | [`isNormalCrossings`](../sig/RES_GRAPH.md#val-isnormalcrossings) | `res_graph -> bool` |
| val | [`isRegularSplice`](../sig/RES_GRAPH.md#val-isregularsplice) | `splice_diagram -> bool` |
| val | [`linkingNumber`](../sig/RES_GRAPH.md#val-linkingnumber) | `splice_diagram * int * int -> IntInf.int` |
| val | [`makeMinimal`](../sig/RES_GRAPH.md#val-makeminimal) | `res_graph -> res_graph` |
| val | [`milnorNumber`](../sig/RES_GRAPH.md#val-milnornumber) | `res_graph -> int` |
| val | [`multiplicities`](../sig/RES_GRAPH.md#val-multiplicities) | `res_graph -> int vector` |
| val | [`numBranches`](../sig/RES_GRAPH.md#val-numbranches) | `res_graph -> int` |
| val | [`numVertices`](../sig/RES_GRAPH.md#val-numvertices) | `res_graph -> int` |
| val | [`puiseuxAnalysis`](../sig/RES_GRAPH.md#val-puiseuxanalysis) | `budget -> 'a AlgClosure.closure * {poly : 'a MPoly.mpoly, precTerms : int, xVar : int, yVar : int} -> ('a AlgClosure.closure * 'a puiseux_summary, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`selfIntersections`](../sig/RES_GRAPH.md#val-selfintersections) | `res_graph -> int vector` |
| val | [`spliceDiagram`](../sig/RES_GRAPH.md#val-splicediagram) | `res_graph -> splice_diagram` |
| val | [`spliceEdges`](../sig/RES_GRAPH.md#val-spliceedges) | `splice_diagram -> splice_edge list` |
| val | [`spliceFromBivariate`](../sig/RES_GRAPH.md#val-splicefrombivariate) | `budget -> 'a AlgClosure.closure * {poly : 'a MPoly.mpoly, xVar : int, yVar : int} -> ('a AlgClosure.closure * splice_diagram, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`spliceToString`](../sig/RES_GRAPH.md#val-splicetostring) | `splice_diagram -> string` |
| val | [`spliceVertices`](../sig/RES_GRAPH.md#val-splicevertices) | `splice_diagram -> splice_vertex list` |
| val | [`toString`](../sig/RES_GRAPH.md#val-tostring) | `res_graph -> string` |
| val | [`vertices`](../sig/RES_GRAPH.md#val-vertices) | `res_graph -> res_vertex list` |

---

<sub>Generated by runedoc from lib/math/scheme/res\_graph.sml; do not edit.</sub>
