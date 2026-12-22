# structure Graph

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Graph**

|  |  |
| --- | --- |
| Signature | [`GRAPH`](../sig/GRAPH.md) |
| Status | required |
| Members | 59 |
| Tests | not listed |
| Source | [lib/graph/graph.sml](../../../../lib/graph/graph.sml) |

## Synopsis

```sml
structure Graph :> GRAPH
```

Ergonomic immutable polymorphic graphs (`Directed`, `Undirected`, `Mixed`)
backed by persistent AVL maps and sets.

## Members

What each means is on [`GRAPH`](../sig/GRAPH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`direction`](../sig/GRAPH.md#type-direction) | `Directed` &#124; `Undirected` &#124; `Mixed` |
| type | [`edge_id`](../sig/GRAPH.md#type-edge_id) | `int` |
| type | [`node_id`](../sig/GRAPH.md#type-node_id) | `int` |
| datatype | [`product_edge`](../sig/GRAPH.md#type-product_edge) | `LeftEdge` &#124; `RightEdge` |
| type | [`t`](../sig/GRAPH.md#type-t) | *a type of its own* |
| val | [`addDirectedEdge`](../sig/GRAPH.md#val-adddirectededge) | `('a, 'b) t * {data : 'b, dst : int, src : int} -> ('a, 'b) t * int` |
| val | [`addEdge`](../sig/GRAPH.md#val-addedge) | `('a, 'b) t * {data : 'b, dst : int, src : int} -> ('a, 'b) t * int` |
| val | [`addNode`](../sig/GRAPH.md#val-addnode) | `('a, 'b) t * 'a -> ('a, 'b) t * int` |
| val | [`addNodeWithId`](../sig/GRAPH.md#val-addnodewithid) | `('a, 'b) t * int * 'a -> ('a, 'b) t` |
| val | [`addUndirectedEdge`](../sig/GRAPH.md#val-addundirectededge) | `('a, 'b) t * {data : 'b, dst : int, src : int} -> ('a, 'b) t * int` |
| val | [`cartesianProduct`](../sig/GRAPH.md#val-cartesianproduct) | `('a, 'b) t * ('c, 'd) t -> ('a * 'c, ('b, 'd) product_edge) t` |
| val | [`complement`](../sig/GRAPH.md#val-complement) | `'a -> ('b, 'a) t -> ('b, 'a) t` |
| val | [`contractEdge`](../sig/GRAPH.md#val-contractedge) | `('a, 'b) t * int * ('a * 'a -> 'a) -> ('a, 'b) t` |
| val | [`degree`](../sig/GRAPH.md#val-degree) | `('a, 'b) t * int -> int` |
| val | [`direction`](../sig/GRAPH.md#val-direction) | `('a, 'b) t -> direction` |
| val | [`edgeCount`](../sig/GRAPH.md#val-edgecount) | `('a, 'b) t -> int` |
| val | [`edgeData`](../sig/GRAPH.md#val-edgedata) | `('a, 'b) t * int -> 'b` |
| val | [`edgeDirected`](../sig/GRAPH.md#val-edgedirected) | `('a, 'b) t * int -> bool` |
| val | [`edgeEndpoints`](../sig/GRAPH.md#val-edgeendpoints) | `('a, 'b) t * int -> int * int` |
| val | [`edgeIds`](../sig/GRAPH.md#val-edgeids) | `('a, 'b) t -> int list` |
| val | [`edgeInfo`](../sig/GRAPH.md#val-edgeinfo) | `('a, 'b) t * int -> {data : 'b, directed : bool, dst : int, src : int}` |
| val | [`edges`](../sig/GRAPH.md#val-edges) | `('a, 'b) t -> (int * {data : 'b, directed : bool, dst : int, src : int}) list` |
| val | [`empty`](../sig/GRAPH.md#val-empty) | `direction -> ('a, 'b) t` |
| val | [`emptyWithLimits`](../sig/GRAPH.md#val-emptywithlimits) | `{exactBudget : {maxNodes : int, maxPivots : int, maxSteps : int}, maxCrossings : int, maxEdges : int, maxIsoStates : int, maxNodes : int} -> direction -> ('a, 'b) t` |
| val | [`filterEdges`](../sig/GRAPH.md#val-filteredges) | `(int * {data : 'a, directed : bool, dst : int, src : int} -> bool) -> ('b, 'a) t -> ('b, 'a) t` |
| val | [`filterNodes`](../sig/GRAPH.md#val-filternodes) | `(int * 'a -> bool) -> ('a, 'b) t -> ('a, 'b) t` |
| val | [`findEdge`](../sig/GRAPH.md#val-findedge) | `('a, 'b) t * int -> {data : 'b, directed : bool, dst : int, src : int} option` |
| val | [`findNode`](../sig/GRAPH.md#val-findnode) | `('a, 'b) t * int -> 'a option` |
| val | [`foldEdges`](../sig/GRAPH.md#val-foldedges) | `(int * {data : 'a, directed : bool, dst : int, src : int} * 'b -> 'b) -> 'b -> ('c, 'a) t -> 'b` |
| val | [`foldNodes`](../sig/GRAPH.md#val-foldnodes) | `(int * 'a * 'b -> 'b) -> 'b -> ('a, 'c) t -> 'b` |
| val | [`fromCsr`](../sig/GRAPH.md#val-fromcsr) | `GraphCsr.t -> (int, real) t` |
| val | [`fromEdges`](../sig/GRAPH.md#val-fromedges) | `direction -> {edges : (int * int * 'a) list, nodes : 'b list} -> ('b, 'a) t` |
| val | [`fromEdgesWithLimits`](../sig/GRAPH.md#val-fromedgeswithlimits) | `{exactBudget : {maxNodes : int, maxPivots : int, maxSteps : int}, maxCrossings : int, maxEdges : int, maxIsoStates : int, maxNodes : int} -> direction -> {edges : (int * int * 'a) list, nodes : 'b list} -> ('b, 'a) t` |
| val | [`fromMixedEdges`](../sig/GRAPH.md#val-frommixededges) | `{edges : {data : 'a, directed : bool, dst : int, src : int} list, nodes : 'b list} -> ('b, 'a) t` |
| val | [`hasEdge`](../sig/GRAPH.md#val-hasedge) | `('a, 'b) t * int -> bool` |
| val | [`hasNode`](../sig/GRAPH.md#val-hasnode) | `('a, 'b) t * int -> bool` |
| val | [`inDegree`](../sig/GRAPH.md#val-indegree) | `('a, 'b) t * int -> int` |
| val | [`inEdges`](../sig/GRAPH.md#val-inedges) | `('a, 'b) t * int -> (int * int * 'b) list` |
| val | [`isEmpty`](../sig/GRAPH.md#val-isempty) | `('a, 'b) t -> bool` |
| val | [`limits`](../sig/GRAPH.md#val-limits) | `('a, 'b) t -> {exactBudget : {maxNodes : int, maxPivots : int, maxSteps : int}, maxCrossings : int, maxEdges : int, maxIsoStates : int, maxNodes : int}` |
| val | [`lineGraph`](../sig/GRAPH.md#val-linegraph) | `('a, 'b) t -> (int * 'b, int) t` |
| val | [`mapEdges`](../sig/GRAPH.md#val-mapedges) | `(int * 'a -> 'b) -> ('c, 'a) t -> ('c, 'b) t` |
| val | [`mapNodes`](../sig/GRAPH.md#val-mapnodes) | `(int * 'a -> 'b) -> ('a, 'c) t -> ('b, 'c) t` |
| val | [`neighbors`](../sig/GRAPH.md#val-neighbors) | `('a, 'b) t * int -> int list` |
| val | [`nodeCount`](../sig/GRAPH.md#val-nodecount) | `('a, 'b) t -> int` |
| val | [`nodeIds`](../sig/GRAPH.md#val-nodeids) | `('a, 'b) t -> int list` |
| val | [`nodeLabel`](../sig/GRAPH.md#val-nodelabel) | `('a, 'b) t * int -> 'a` |
| val | [`nodes`](../sig/GRAPH.md#val-nodes) | `('a, 'b) t -> (int * 'a) list` |
| val | [`outDegree`](../sig/GRAPH.md#val-outdegree) | `('a, 'b) t * int -> int` |
| val | [`outEdges`](../sig/GRAPH.md#val-outedges) | `('a, 'b) t * int -> (int * int * 'b) list` |
| val | [`removeEdge`](../sig/GRAPH.md#val-removeedge) | `('a, 'b) t * int -> ('a, 'b) t` |
| val | [`removeNode`](../sig/GRAPH.md#val-removenode) | `('a, 'b) t * int -> ('a, 'b) t` |
| val | [`reverse`](../sig/GRAPH.md#val-reverse) | `('a, 'b) t -> ('a, 'b) t` |
| val | [`subgraph`](../sig/GRAPH.md#val-subgraph) | `('a, 'b) t * int list -> ('a, 'b) t` |
| val | [`toCsr`](../sig/GRAPH.md#val-tocsr) | `('a -> real) -> ('b, 'a) t -> GraphCsr.t` |
| val | [`toCsrWithMap`](../sig/GRAPH.md#val-tocsrwithmap) | `('a -> real) -> ('b, 'a) t -> {csr : GraphCsr.t, denseToNode : int vector, nodeToDense : int -> int}` |
| val | [`toUndirected`](../sig/GRAPH.md#val-toundirected) | `('a, 'b) t -> ('a, 'b) t` |
| val | [`updateEdge`](../sig/GRAPH.md#val-updateedge) | `('a, 'b) t * int * ('b -> 'b) -> ('a, 'b) t` |
| val | [`updateNode`](../sig/GRAPH.md#val-updatenode) | `('a, 'b) t * int * ('a -> 'a) -> ('a, 'b) t` |

---

<sub>Generated by runedoc from lib/graph/graph.sml; do not edit.</sub>
