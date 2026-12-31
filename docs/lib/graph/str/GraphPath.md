# structure GraphPath

[Graph](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **GraphPath**

|  |  |
| --- | --- |
| Signature | [`GRAPH_PATH`](../sig/GRAPH_PATH.md) |
| Status | required |
| Members | 41 |
| Tests | not listed |
| Source | [lib/graph/graph\_path.sml](../../../../lib/graph/graph_path.sml) |

## Synopsis

```sml
structure GraphPath :> GRAPH_PATH
```

Shortest paths, all-pairs paths, k-shortest paths, iFub diameter, minimum
spanning trees, arborescences, and 2-approximate Steiner trees.

## Members

What each means is on [`GRAPH_PATH`](../sig/GRAPH_PATH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`apsp_result`](../sig/GRAPH_PATH.md#type-apsp_result) | `{dist : real vector, nextEdge : int option vector, nextNode : int option vector, nodeCount : int}` |
| type | [`arborescence_result`](../sig/GRAPH_PATH.md#type-arborescence_result) | `{edges : int list, parentEdge : int option vector, root : int, totalWeight : real}` |
| type | [`diameter_result`](../sig/GRAPH_PATH.md#type-diameter_result) | `{diameter : real, diameterPair : (int * int) option, eccentricity : real vector, radius : real}` |
| type | [`edge_id`](../sig/GRAPH_PATH.md#type-edge_id) | `int` |
| type | [`mst_result`](../sig/GRAPH_PATH.md#type-mst_result) | `{components : int, edges : int list, totalWeight : real}` |
| datatype | [`neg_cycle_result`](../sig/GRAPH_PATH.md#type-neg_cycle_result) | `ShortestPaths` &#124; `NegativeCycle` |
| type | [`node_id`](../sig/GRAPH_PATH.md#type-node_id) | `int` |
| type | [`path`](../sig/GRAPH_PATH.md#type-path) | `{cost : real, edges : int list, nodes : int list}` |
| type | [`sssp_result`](../sig/GRAPH_PATH.md#type-sssp_result) | `{dist : real vector, parentEdge : int option vector, parentNode : int option vector, source : int}` |
| type | [`steiner_result`](../sig/GRAPH_PATH.md#type-steiner_result) | `{edges : int list, nodes : int list, terminals : int list, totalWeight : real}` |
| val | [`apspDist`](../sig/GRAPH_PATH.md#val-apspdist) | `apsp_result * int * int -> real` |
| val | [`astar`](../sig/GRAPH_PATH.md#val-astar) | `GraphCsr.view * int * int * (int -> real) -> path option` |
| val | [`bellmanFord`](../sig/GRAPH_PATH.md#val-bellmanford) | `GraphCsr.view * int -> neg_cycle_result` |
| val | [`bfs01`](../sig/GRAPH_PATH.md#val-bfs01) | `GraphCsr.view * int -> sssp_result` |
| val | [`bfsSssp`](../sig/GRAPH_PATH.md#val-bfssssp) | `GraphCsr.view * int -> sssp_result` |
| val | [`bidirDijkstra`](../sig/GRAPH_PATH.md#val-bidirdijkstra) | `GraphCsr.view * int * int -> path option` |
| val | [`boundedDijkstra`](../sig/GRAPH_PATH.md#val-boundeddijkstra) | `GraphCsr.view * int * real -> sssp_result` |
| val | [`dagConnectivity`](../sig/GRAPH_PATH.md#val-dagconnectivity) | `GraphCsr.view -> {reachable : int * int -> bool, reachableCount : int -> int}` |
| val | [`dagConstrainedShortestPath`](../sig/GRAPH_PATH.md#val-dagconstrainedshortestpath) | `{graph : GraphCsr.view, maxResource : real, resourceCost : real vector, sink : int, source : int} -> path option` |
| val | [`dagLongestPaths`](../sig/GRAPH_PATH.md#val-daglongestpaths) | `GraphCsr.view * int -> sssp_result` |
| val | [`dagShortestPaths`](../sig/GRAPH_PATH.md#val-dagshortestpaths) | `GraphCsr.view * int -> sssp_result` |
| val | [`dial`](../sig/GRAPH_PATH.md#val-dial) | `int -> GraphCsr.view * int -> sssp_result` |
| val | [`diameterAndRadius`](../sig/GRAPH_PATH.md#val-diameterandradius) | `GraphCsr.view -> diameter_result` |
| val | [`dijkstra`](../sig/GRAPH_PATH.md#val-dijkstra) | `GraphCsr.view * int -> sssp_result` |
| val | [`dijkstraPath`](../sig/GRAPH_PATH.md#val-dijkstrapath) | `GraphCsr.view * int * int -> path option` |
| val | [`eccentricity`](../sig/GRAPH_PATH.md#val-eccentricity) | `GraphCsr.view * int -> real` |
| val | [`edmondsArborescence`](../sig/GRAPH_PATH.md#val-edmondsarborescence) | `GraphCsr.view * int -> arborescence_result option` |
| val | [`eulerianPath`](../sig/GRAPH_PATH.md#val-eulerianpath) | `GraphCsr.view -> {edges : int list, nodes : int list} option` |
| val | [`eulerianTour`](../sig/GRAPH_PATH.md#val-euleriantour) | `GraphCsr.view -> {edges : int list, nodes : int list} option` |
| val | [`extractApspPath`](../sig/GRAPH_PATH.md#val-extractapsppath) | `apsp_result * int * int -> path option` |
| val | [`extractPath`](../sig/GRAPH_PATH.md#val-extractpath) | `sssp_result * int -> path option` |
| val | [`floydWarshall`](../sig/GRAPH_PATH.md#val-floydwarshall) | `GraphCsr.view -> apsp_result` |
| val | [`ifubDiameter`](../sig/GRAPH_PATH.md#val-ifubdiameter) | `GraphCsr.view -> {diameter : real, pair : (int * int) option}` |
| val | [`johnsonApsp`](../sig/GRAPH_PATH.md#val-johnsonapsp) | `GraphCsr.view -> apsp_result` |
| val | [`mstBoruvka`](../sig/GRAPH_PATH.md#val-mstboruvka) | `GraphCsr.view -> mst_result` |
| val | [`mstKruskal`](../sig/GRAPH_PATH.md#val-mstkruskal) | `GraphCsr.view -> mst_result` |
| val | [`mstPrim`](../sig/GRAPH_PATH.md#val-mstprim) | `GraphCsr.view -> mst_result` |
| val | [`multiDijkstra`](../sig/GRAPH_PATH.md#val-multidijkstra) | `GraphCsr.view * (int * real) list -> sssp_result` |
| val | [`spfa`](../sig/GRAPH_PATH.md#val-spfa) | `GraphCsr.view * int -> neg_cycle_result` |
| val | [`steinerTree2Approx`](../sig/GRAPH_PATH.md#val-steinertree2approx) | `GraphCsr.view * int list -> steiner_result option` |
| val | [`yenKShortest`](../sig/GRAPH_PATH.md#val-yenkshortest) | `GraphCsr.view * int * int * int -> path list` |

---

<sub>Generated by runedoc from lib/graph/graph\_path.sml; do not edit.</sub>
