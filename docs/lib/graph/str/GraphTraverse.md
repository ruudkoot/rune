# structure GraphTraverse

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **GraphTraverse**

|  |  |
| --- | --- |
| Signature | [`GRAPH_TRAVERSE`](../sig/GRAPH_TRAVERSE.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/graph/graph\_traverse.sml](../../../../lib/graph/graph_traverse.sml) |

## Synopsis

```sml
structure GraphTraverse :> GRAPH_TRAVERSE
```

Iterative graph traversals, topological ordering, connectivity, BC/SPQR
decomposition, Lengauer-Tarjan dominators, O(1) LCA, Eulerian trails, and FAS.

## Members

What each means is on [`GRAPH_TRAVERSE`](../sig/GRAPH_TRAVERSE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`bc_node`](../sig/GRAPH_TRAVERSE.md#type-bc_node) | `BlockNode` &#124; `CutNode` |
| type | [`bc_tree`](../sig/GRAPH_TRAVERSE.md#type-bc_tree) | `{articulationPoints : int list, blocks : {edges : int list, nodes : int list} vector, bridges : int list, isArticulation : bool vector, treeEdges : (int * int) list, treeNodes : bc_node vector}` |
| type | [`bfs_visitor`](../sig/GRAPH_TRAVERSE.md#type-bfs_visitor) | `{discoverVertex : int -> unit, examineEdge : int * int * int -> unit, finishVertex : int -> unit, nonTreeEdge : int * int * int -> unit, treeEdge : int * int * int -> unit}` |
| type | [`component_result`](../sig/GRAPH_TRAVERSE.md#type-component_result) | `{componentOf : int vector, components : int list vector, count : int}` |
| type | [`dfs_visitor`](../sig/GRAPH_TRAVERSE.md#type-dfs_visitor) | `{backEdge : int * int * int -> unit, discoverVertex : int -> unit, examineEdge : int * int * int -> unit, finishVertex : int -> unit, forwardOrCrossEdge : int * int * int -> unit, treeEdge : int * int * int -> unit}` |
| type | [`dom_tree`](../sig/GRAPH_TRAVERSE.md#type-dom_tree) | `{domChildren : int list vector, frontier : int list vector, idom : int option vector, reachable : bool vector, root : int}` |
| type | [`edge_id`](../sig/GRAPH_TRAVERSE.md#type-edge_id) | `int` |
| datatype | [`fas_algorithm`](../sig/GRAPH_TRAVERSE.md#type-fas_algorithm) | `FasEadesLinSmyth` &#124; `FasBergerShor` |
| type | [`lca_table`](../sig/GRAPH_TRAVERSE.md#type-lca_table) | *a type of its own* |
| type | [`node_id`](../sig/GRAPH_TRAVERSE.md#type-node_id) | `int` |
| datatype | [`skeleton_edge`](../sig/GRAPH_TRAVERSE.md#type-skeleton_edge) | `RealEdge` &#124; `VirtualEdge` |
| datatype | [`spqr_kind`](../sig/GRAPH_TRAVERSE.md#type-spqr_kind) | `SNode` &#124; `PNode` &#124; `QNode` &#124; `RNode` |
| type | [`spqr_node`](../sig/GRAPH_TRAVERSE.md#type-spqr_node) | `{edges : skeleton_edge list, kind : spqr_kind, nodes : int list}` |
| type | [`spqr_tree`](../sig/GRAPH_TRAVERSE.md#type-spqr_tree) | `{treeEdges : (int * int) list, treeNodes : spqr_node vector}` |
| datatype | [`topo_result`](../sig/GRAPH_TRAVERSE.md#type-topo_result) | `TopoOrder` &#124; `TopoCycle` |
| val | [`bcTree`](../sig/GRAPH_TRAVERSE.md#val-bctree) | `GraphCsr.view -> bc_tree` |
| val | [`bfsVisit`](../sig/GRAPH_TRAVERSE.md#val-bfsvisit) | `GraphCsr.view * int list * bfs_visitor -> unit` |
| val | [`bfsVisitAll`](../sig/GRAPH_TRAVERSE.md#val-bfsvisitall) | `GraphCsr.view * bfs_visitor -> unit` |
| val | [`bidirBfs`](../sig/GRAPH_TRAVERSE.md#val-bidirbfs) | `GraphCsr.view * int * int -> {edges : int list, nodes : int list} option` |
| val | [`defaultBfsVisitor`](../sig/GRAPH_TRAVERSE.md#val-defaultbfsvisitor) | `bfs_visitor` |
| val | [`defaultDfsVisitor`](../sig/GRAPH_TRAVERSE.md#val-defaultdfsvisitor) | `dfs_visitor` |
| val | [`dfsVisit`](../sig/GRAPH_TRAVERSE.md#val-dfsvisit) | `GraphCsr.view * int list * dfs_visitor -> unit` |
| val | [`dfsVisitAll`](../sig/GRAPH_TRAVERSE.md#val-dfsvisitall) | `GraphCsr.view * dfs_visitor -> unit` |
| val | [`dominates`](../sig/GRAPH_TRAVERSE.md#val-dominates) | `dom_tree * int * int -> bool` |
| val | [`dominators`](../sig/GRAPH_TRAVERSE.md#val-dominators) | `GraphCsr.view * int -> dom_tree` |
| val | [`eulerianCircuit`](../sig/GRAPH_TRAVERSE.md#val-euleriancircuit) | `GraphCsr.view -> {edges : int list, nodes : int list} option` |
| val | [`eulerianTrail`](../sig/GRAPH_TRAVERSE.md#val-euleriantrail) | `GraphCsr.view -> {edges : int list, nodes : int list} option` |
| val | [`feedbackArcSet`](../sig/GRAPH_TRAVERSE.md#val-feedbackarcset) | `fas_algorithm -> GraphCsr.view -> {order : int list, removedEdges : int list}` |
| val | [`lcaDepth`](../sig/GRAPH_TRAVERSE.md#val-lcadepth) | `lca_table * int -> int option` |
| val | [`lcaFromDomTree`](../sig/GRAPH_TRAVERSE.md#val-lcafromdomtree) | `dom_tree -> lca_table` |
| val | [`lcaInit`](../sig/GRAPH_TRAVERSE.md#val-lcainit) | `GraphCsr.view * int -> lca_table` |
| val | [`lcaQuery`](../sig/GRAPH_TRAVERSE.md#val-lcaquery) | `lca_table * int * int -> int option` |
| val | [`sccKosaraju`](../sig/GRAPH_TRAVERSE.md#val-scckosaraju) | `GraphCsr.view -> component_result` |
| val | [`sccTarjan`](../sig/GRAPH_TRAVERSE.md#val-scctarjan) | `GraphCsr.view -> component_result` |
| val | [`spqrTree`](../sig/GRAPH_TRAVERSE.md#val-spqrtree) | `GraphCsr.view -> spqr_tree list` |
| val | [`topoSort`](../sig/GRAPH_TRAVERSE.md#val-toposort) | `GraphCsr.view -> topo_result` |
| val | [`topoSortDfs`](../sig/GRAPH_TRAVERSE.md#val-toposortdfs) | `GraphCsr.view -> topo_result` |
| val | [`twoEdgeConnected`](../sig/GRAPH_TRAVERSE.md#val-twoedgeconnected) | `GraphCsr.view -> {bridges : int list, components : component_result}` |
| val | [`wcc`](../sig/GRAPH_TRAVERSE.md#val-wcc) | `GraphCsr.view -> component_result` |

---

<sub>Generated by runedoc from lib/graph/graph\_traverse.sml; do not edit.</sub>
