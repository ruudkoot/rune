# structure GraphCsr

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **GraphCsr**

|  |  |
| --- | --- |
| Signature | [`GRAPH_CSR`](../sig/GRAPH_CSR.md) |
| Status | required |
| Members | 64 |
| Tests | not listed |
| Source | [lib/graph/graph\_csr.sml](../../../../lib/graph/graph_csr.sml) |

## Synopsis

```sml
structure GraphCsr :> GRAPH_CSR
```

Compact CSR/CSC graph topology, dense property maps, and zero-copy views.

## Members

What each means is on [`GRAPH_CSR`](../sig/GRAPH_CSR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`direction`](../sig/GRAPH_CSR.md#type-direction) | `Directed` &#124; `Undirected` &#124; `Mixed` |
| type | [`edge_id`](../sig/GRAPH_CSR.md#type-edge_id) | `int` |
| type | [`edge_map`](../sig/GRAPH_CSR.md#type-edge_map) | *a type of its own* |
| type | [`node_id`](../sig/GRAPH_CSR.md#type-node_id) | `int` |
| type | [`node_map`](../sig/GRAPH_CSR.md#type-node_map) | *a type of its own* |
| type | [`t`](../sig/GRAPH_CSR.md#type-t) | *a type of its own* |
| type | [`view`](../sig/GRAPH_CSR.md#type-view) | *a type of its own* |
| val | [`direction`](../sig/GRAPH_CSR.md#val-direction) | `t -> Graph.direction` |
| val | [`edgeCount`](../sig/GRAPH_CSR.md#val-edgecount) | `t -> int` |
| val | [`edgeDirected`](../sig/GRAPH_CSR.md#val-edgedirected) | `t * int -> bool` |
| val | [`edgeEndpoints`](../sig/GRAPH_CSR.md#val-edgeendpoints) | `t * int -> int * int` |
| val | [`edgeMap`](../sig/GRAPH_CSR.md#val-edgemap) | `t * 'a -> 'a edge_map` |
| val | [`edgeMapFromVector`](../sig/GRAPH_CSR.md#val-edgemapfromvector) | `t * 'a vector -> 'a edge_map` |
| val | [`edgeMapLength`](../sig/GRAPH_CSR.md#val-edgemaplength) | `'a edge_map -> int` |
| val | [`edgeMapSub`](../sig/GRAPH_CSR.md#val-edgemapsub) | `'a edge_map * int -> 'a` |
| val | [`edgeMapTabulate`](../sig/GRAPH_CSR.md#val-edgemaptabulate) | `t * (int -> 'a) -> 'a edge_map` |
| val | [`edgeMapToVector`](../sig/GRAPH_CSR.md#val-edgemaptovector) | `'a edge_map -> 'a vector` |
| val | [`edgeMapUpdate`](../sig/GRAPH_CSR.md#val-edgemapupdate) | `'a edge_map * int * 'a -> unit` |
| val | [`edgeWeight`](../sig/GRAPH_CSR.md#val-edgeweight) | `t * int -> real` |
| val | [`empty`](../sig/GRAPH_CSR.md#val-empty) | `Graph.direction -> t` |
| val | [`filterEdges`](../sig/GRAPH_CSR.md#val-filteredges) | `(int -> bool) -> view -> view` |
| val | [`filterNodes`](../sig/GRAPH_CSR.md#val-filternodes) | `(int -> bool) -> view -> view` |
| val | [`foldIn`](../sig/GRAPH_CSR.md#val-foldin) | `(int * int * 'a -> 'a) -> 'a -> t * int -> 'a` |
| val | [`foldOut`](../sig/GRAPH_CSR.md#val-foldout) | `(int * int * 'a -> 'a) -> 'a -> t * int -> 'a` |
| val | [`fromCsr`](../sig/GRAPH_CSR.md#val-fromcsr) | `{direction : Graph.direction, edgeDirected : bool vector option, edgeDst : int vector, edgeSrc : int vector, edgeWeights : real vector option, nodeCount : int, outDst : int vector, outEdge : int vector, outPtr : int vector} -> t` |
| val | [`fromEdges`](../sig/GRAPH_CSR.md#val-fromedges) | `{direction : Graph.direction, edges : {directed : bool, dst : int, src : int, weight : real} list, nodeCount : int} -> t` |
| val | [`fromEdgesUnweighted`](../sig/GRAPH_CSR.md#val-fromedgesunweighted) | `{direction : Graph.direction, edges : (int * int) list, nodeCount : int} -> t` |
| val | [`fromEdgesWithLimits`](../sig/GRAPH_CSR.md#val-fromedgeswithlimits) | `{exactBudget : {maxNodes : int, maxPivots : int, maxSteps : int}, maxCrossings : int, maxEdges : int, maxIsoStates : int, maxNodes : int} -> {direction : Graph.direction, edges : {directed : bool, dst : int, src : int, weight : real} list, nodeCount : int} -> t` |
| val | [`fullView`](../sig/GRAPH_CSR.md#val-fullview) | `t -> view` |
| val | [`hasSelfLoops`](../sig/GRAPH_CSR.md#val-hasselfloops) | `t -> bool` |
| val | [`hasWeights`](../sig/GRAPH_CSR.md#val-hasweights) | `t -> bool` |
| val | [`inDegree`](../sig/GRAPH_CSR.md#val-indegree) | `t * int -> int` |
| val | [`inNeighbors`](../sig/GRAPH_CSR.md#val-inneighbors) | `t * int -> {edges : int vector, offsets : int * int, src : int vector}` |
| val | [`isMulti`](../sig/GRAPH_CSR.md#val-ismulti) | `t -> bool` |
| val | [`materialize`](../sig/GRAPH_CSR.md#val-materialize) | `view -> t` |
| val | [`nodeCount`](../sig/GRAPH_CSR.md#val-nodecount) | `t -> int` |
| val | [`nodeMap`](../sig/GRAPH_CSR.md#val-nodemap) | `t * 'a -> 'a node_map` |
| val | [`nodeMapFromVector`](../sig/GRAPH_CSR.md#val-nodemapfromvector) | `t * 'a vector -> 'a node_map` |
| val | [`nodeMapLength`](../sig/GRAPH_CSR.md#val-nodemaplength) | `'a node_map -> int` |
| val | [`nodeMapSub`](../sig/GRAPH_CSR.md#val-nodemapsub) | `'a node_map * int -> 'a` |
| val | [`nodeMapTabulate`](../sig/GRAPH_CSR.md#val-nodemaptabulate) | `t * (int -> 'a) -> 'a node_map` |
| val | [`nodeMapToVector`](../sig/GRAPH_CSR.md#val-nodemaptovector) | `'a node_map -> 'a vector` |
| val | [`nodeMapUpdate`](../sig/GRAPH_CSR.md#val-nodemapupdate) | `'a node_map * int * 'a -> unit` |
| val | [`outDegree`](../sig/GRAPH_CSR.md#val-outdegree) | `t * int -> int` |
| val | [`outDst`](../sig/GRAPH_CSR.md#val-outdst) | `t -> int vector` |
| val | [`outEdge`](../sig/GRAPH_CSR.md#val-outedge) | `t -> int vector` |
| val | [`outNeighbors`](../sig/GRAPH_CSR.md#val-outneighbors) | `t * int -> {dst : int vector, edges : int vector, offsets : int * int}` |
| val | [`outPtr`](../sig/GRAPH_CSR.md#val-outptr) | `t -> int vector` |
| val | [`reverseView`](../sig/GRAPH_CSR.md#val-reverseview) | `view -> view` |
| val | [`undirectedView`](../sig/GRAPH_CSR.md#val-undirectedview) | `view -> view` |
| val | [`viewBase`](../sig/GRAPH_CSR.md#val-viewbase) | `view -> t` |
| val | [`viewDirection`](../sig/GRAPH_CSR.md#val-viewdirection) | `view -> Graph.direction` |
| val | [`viewEdgeCount`](../sig/GRAPH_CSR.md#val-viewedgecount) | `view -> int` |
| val | [`viewEdgeDirected`](../sig/GRAPH_CSR.md#val-viewedgedirected) | `view * int -> bool` |
| val | [`viewEdgeEndpoints`](../sig/GRAPH_CSR.md#val-viewedgeendpoints) | `view * int -> int * int` |
| val | [`viewEdgeWeight`](../sig/GRAPH_CSR.md#val-viewedgeweight) | `view * int -> real` |
| val | [`viewFoldIn`](../sig/GRAPH_CSR.md#val-viewfoldin) | `(int * int * 'a -> 'a) -> 'a -> view * int -> 'a` |
| val | [`viewFoldOut`](../sig/GRAPH_CSR.md#val-viewfoldout) | `(int * int * 'a -> 'a) -> 'a -> view * int -> 'a` |
| val | [`viewHasEdge`](../sig/GRAPH_CSR.md#val-viewhasedge) | `view * int -> bool` |
| val | [`viewHasNode`](../sig/GRAPH_CSR.md#val-viewhasnode) | `view * int -> bool` |
| val | [`viewInDegree`](../sig/GRAPH_CSR.md#val-viewindegree) | `view * int -> int` |
| val | [`viewNodeCount`](../sig/GRAPH_CSR.md#val-viewnodecount) | `view -> int` |
| val | [`viewOutDegree`](../sig/GRAPH_CSR.md#val-viewoutdegree) | `view * int -> int` |
| val | [`weights`](../sig/GRAPH_CSR.md#val-weights) | `t -> real vector` |

---

<sub>Generated by runedoc from lib/graph/graph\_csr.sml; do not edit.</sub>
