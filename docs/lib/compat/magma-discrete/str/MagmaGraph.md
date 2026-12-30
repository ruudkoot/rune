# structure MagmaGraph

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaGraph**

|  |  |
| --- | --- |
| Signature | [`MAGMA_GRAPH`](../sig/MAGMA_GRAPH.md) |
| Status | required |
| Members | 48 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |

## Synopsis

```sml
structure MagmaGraph :> MAGMA_GRAPH where type graph = AlgGraph.t
```

Magma V2.30 typed Graphs compatibility facade (`H162`).

## Members

What each means is on [`MAGMA_GRAPH`](../sig/MAGMA_GRAPH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`aut_group`](../sig/MAGMA_GRAPH.md#type-aut_group) | `{generators : Perm.t list, orbits : int list list, order : IntInf.int}` |
| type | [`direction`](../sig/MAGMA_GRAPH.md#type-direction) | `Graph.direction` |
| type | [`graph`](../sig/MAGMA_GRAPH.md#type-graph) | `AlgGraph.t` |
| type | [`srg_params`](../sig/MAGMA_GRAPH.md#type-srg_params) | `{k : int, lambda : int, mu : int, n : int}` |
| type | [`vertex`](../sig/MAGMA_GRAPH.md#type-vertex) | `int` |
| val | [`AdjacencyMatrix`](../sig/MAGMA_GRAPH.md#val-adjacencymatrix) | `AlgGraph.t -> IntMat.t` |
| val | [`AutomorphismGroup`](../sig/MAGMA_GRAPH.md#val-automorphismgroup) | `AlgGraph.t -> aut_group` |
| val | [`CanonicalGraph`](../sig/MAGMA_GRAPH.md#val-canonicalgraph) | `AlgGraph.t -> AlgGraph.t * Perm.t` |
| val | [`CartesianProduct`](../sig/MAGMA_GRAPH.md#val-cartesianproduct) | `AlgGraph.t * AlgGraph.t -> AlgGraph.t` |
| val | [`CayleyGraph`](../sig/MAGMA_GRAPH.md#val-cayleygraph) | `{directed : bool, generators : Perm.t list} -> AlgGraph.t` |
| val | [`CharacteristicPolynomial`](../sig/MAGMA_GRAPH.md#val-characteristicpolynomial) | `AlgGraph.t -> IntPoly.t` |
| val | [`ChromaticNumber`](../sig/MAGMA_GRAPH.md#val-chromaticnumber) | `{exactBudget : {maxNodes : int, maxPivots : int, maxSteps : int}, maxCrossings : int, maxEdges : int, maxIsoStates : int, maxNodes : int} -> AlgGraph.t -> int` |
| val | [`ChromaticPolynomial`](../sig/MAGMA_GRAPH.md#val-chromaticpolynomial) | `AlgGraph.t -> IntPoly.t` |
| val | [`CliqueNumber`](../sig/MAGMA_GRAPH.md#val-cliquenumber) | `{exactBudget : {maxNodes : int, maxPivots : int, maxSteps : int}, maxCrossings : int, maxEdges : int, maxIsoStates : int, maxNodes : int} -> AlgGraph.t -> int` |
| val | [`Complement`](../sig/MAGMA_GRAPH.md#val-complement) | `AlgGraph.t -> AlgGraph.t` |
| val | [`CompleteBipartiteGraph`](../sig/MAGMA_GRAPH.md#val-completebipartitegraph) | `int * int -> AlgGraph.t` |
| val | [`CompleteGraph`](../sig/MAGMA_GRAPH.md#val-completegraph) | `int -> AlgGraph.t` |
| val | [`Degree`](../sig/MAGMA_GRAPH.md#val-degree) | `AlgGraph.t * int -> int` |
| val | [`DegreeSequence`](../sig/MAGMA_GRAPH.md#val-degreesequence) | `AlgGraph.t -> int list` |
| val | [`Diameter`](../sig/MAGMA_GRAPH.md#val-diameter) | `AlgGraph.t -> int option` |
| val | [`Digraph`](../sig/MAGMA_GRAPH.md#val-digraph) | `int * (int * int) list -> AlgGraph.t` |
| val | [`Direction`](../sig/MAGMA_GRAPH.md#val-direction) | `AlgGraph.t -> Graph.direction` |
| val | [`FromAdjacencyMatrix`](../sig/MAGMA_GRAPH.md#val-fromadjacencymatrix) | `IntMat.t -> AlgGraph.t` |
| val | [`FromCsr`](../sig/MAGMA_GRAPH.md#val-fromcsr) | `GraphCsr.t -> AlgGraph.t` |
| val | [`Girth`](../sig/MAGMA_GRAPH.md#val-girth) | `AlgGraph.t -> int option` |
| val | [`Graph`](../sig/MAGMA_GRAPH.md#val-graph) | `int * (int * int) list -> AlgGraph.t` |
| val | [`GraphWithDirection`](../sig/MAGMA_GRAPH.md#val-graphwithdirection) | `Graph.direction -> int * (int * int) list -> AlgGraph.t` |
| val | [`IncidenceMatrix`](../sig/MAGMA_GRAPH.md#val-incidencematrix) | `AlgGraph.t -> IntMat.t` |
| val | [`IndependenceNumber`](../sig/MAGMA_GRAPH.md#val-independencenumber) | `{exactBudget : {maxNodes : int, maxPivots : int, maxSteps : int}, maxCrossings : int, maxEdges : int, maxIsoStates : int, maxNodes : int} -> AlgGraph.t -> int` |
| val | [`IsBipartite`](../sig/MAGMA_GRAPH.md#val-isbipartite) | `AlgGraph.t -> (int list * int list) option` |
| val | [`IsConnected`](../sig/MAGMA_GRAPH.md#val-isconnected) | `AlgGraph.t -> bool` |
| val | [`IsDistanceRegular`](../sig/MAGMA_GRAPH.md#val-isdistanceregular) | `AlgGraph.t -> int list option` |
| val | [`IsIsomorphic`](../sig/MAGMA_GRAPH.md#val-isisomorphic) | `AlgGraph.t * AlgGraph.t -> bool * Perm.t option` |
| val | [`IsRegular`](../sig/MAGMA_GRAPH.md#val-isregular) | `AlgGraph.t -> int option` |
| val | [`IsStronglyRegular`](../sig/MAGMA_GRAPH.md#val-isstronglyregular) | `AlgGraph.t -> srg_params option` |
| val | [`LaplacianMatrix`](../sig/MAGMA_GRAPH.md#val-laplacianmatrix) | `AlgGraph.t -> IntMat.t` |
| val | [`LineGraph`](../sig/MAGMA_GRAPH.md#val-linegraph) | `AlgGraph.t -> AlgGraph.t` |
| val | [`MaximumClique`](../sig/MAGMA_GRAPH.md#val-maximumclique) | `{exactBudget : {maxNodes : int, maxPivots : int, maxSteps : int}, maxCrossings : int, maxEdges : int, maxIsoStates : int, maxNodes : int} -> AlgGraph.t -> int list` |
| val | [`Neighbours`](../sig/MAGMA_GRAPH.md#val-neighbours) | `AlgGraph.t * int -> int list` |
| val | [`NumberOfEdges`](../sig/MAGMA_GRAPH.md#val-numberofedges) | `AlgGraph.t -> int` |
| val | [`NumberOfVertices`](../sig/MAGMA_GRAPH.md#val-numberofvertices) | `AlgGraph.t -> int` |
| val | [`Order`](../sig/MAGMA_GRAPH.md#val-order) | `AlgGraph.t -> int` |
| val | [`PathGraph`](../sig/MAGMA_GRAPH.md#val-pathgraph) | `int -> AlgGraph.t` |
| val | [`PetersenGraph`](../sig/MAGMA_GRAPH.md#val-petersengraph) | `unit -> AlgGraph.t` |
| val | [`PolygonGraph`](../sig/MAGMA_GRAPH.md#val-polygongraph) | `int -> AlgGraph.t` |
| val | [`SchreierGraph`](../sig/MAGMA_GRAPH.md#val-schreiergraph) | `{degree : int, directed : bool, generators : Perm.t list} -> AlgGraph.t` |
| val | [`ToCsr`](../sig/MAGMA_GRAPH.md#val-tocsr) | `AlgGraph.t -> GraphCsr.t` |
| val | [`TuttePolynomial`](../sig/MAGMA_GRAPH.md#val-tuttepolynomial) | `AlgGraph.t -> IntInf.int MPoly.mpoly` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_comb\_graph.sml; do not edit.</sub>
