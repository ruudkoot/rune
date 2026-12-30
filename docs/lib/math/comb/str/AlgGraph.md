# structure AlgGraph

[Algebraic Combinatorics](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **AlgGraph**

|  |  |
| --- | --- |
| Signature | [`ALG_GRAPH`](../sig/ALG_GRAPH.md) |
| Status | required |
| Members | 55 |
| Tests | not listed |
| Source | [lib/math/comb/alg\_graph.sml](../../../../../lib/math/comb/alg_graph.sml) |

## Synopsis

```sml
structure AlgGraph :> ALG_GRAPH
```

Algebraic graph and multigraph layer wrapping [`GraphCsr`](../../../graph/str/GraphCsr.md), [`Graph`](../../../graph/str/Graph.md),
[`GraphExact`](../../../graph-exact/str/GraphExact.md), and [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty) with 1-based Magma vertex
conventions, permutation automorphism groups, Cayley/Schreier graphs,
regularity invariants, and exact chromatic/Tutte polynomials.

## Members

What each means is on [`ALG_GRAPH`](../sig/ALG_GRAPH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`aut_group`](../sig/ALG_GRAPH.md#type-aut_group) | `{generators : Perm.t list, orbits : int list list, order : IntInf.int}` |
| datatype | [`direction`](../sig/ALG_GRAPH.md#type-direction) | `Directed` &#124; `Undirected` &#124; `Mixed` |
| type | [`multi`](../sig/ALG_GRAPH.md#type-multi) | *a type of its own* |
| type | [`srg_params`](../sig/ALG_GRAPH.md#type-srg_params) | `{k : int, lambda : int, mu : int, n : int}` |
| type | [`t`](../sig/ALG_GRAPH.md#type-t) | *a type of its own* |
| type | [`vertex`](../sig/ALG_GRAPH.md#type-vertex) | `int` |
| val | [`adjacencyMatrix`](../sig/ALG_GRAPH.md#val-adjacencymatrix) | `t -> IntMat.t` |
| val | [`automorphismGroup`](../sig/ALG_GRAPH.md#val-automorphismgroup) | `t -> aut_group` |
| val | [`canonicalForm`](../sig/ALG_GRAPH.md#val-canonicalform) | `t -> t * Perm.t` |
| val | [`cartesianProduct`](../sig/ALG_GRAPH.md#val-cartesianproduct) | `t * t -> t` |
| val | [`cayleyGraph`](../sig/ALG_GRAPH.md#val-cayleygraph) | `{directed : bool, generators : Perm.t list} -> t` |
| val | [`chromaticNumber`](../sig/ALG_GRAPH.md#val-chromaticnumber) | `{exactBudget : {maxNodes : int, maxPivots : int, maxSteps : int}, maxCrossings : int, maxEdges : int, maxIsoStates : int, maxNodes : int} -> t -> int` |
| val | [`chromaticPolynomial`](../sig/ALG_GRAPH.md#val-chromaticpolynomial) | `t -> IntPoly.t` |
| val | [`cliqueNumber`](../sig/ALG_GRAPH.md#val-cliquenumber) | `{exactBudget : {maxNodes : int, maxPivots : int, maxSteps : int}, maxCrossings : int, maxEdges : int, maxIsoStates : int, maxNodes : int} -> t -> int` |
| val | [`complement`](../sig/ALG_GRAPH.md#val-complement) | `t -> t` |
| val | [`complete`](../sig/ALG_GRAPH.md#val-complete) | `int -> t` |
| val | [`completeBipartite`](../sig/ALG_GRAPH.md#val-completebipartite) | `int * int -> t` |
| val | [`cycle`](../sig/ALG_GRAPH.md#val-cycle) | `int -> t` |
| val | [`degree`](../sig/ALG_GRAPH.md#val-degree) | `t * int -> int` |
| val | [`degreeSequence`](../sig/ALG_GRAPH.md#val-degreesequence) | `t -> int list` |
| val | [`diameter`](../sig/ALG_GRAPH.md#val-diameter) | `t -> int option` |
| val | [`direction`](../sig/ALG_GRAPH.md#val-direction) | `t -> Graph.direction` |
| val | [`fromAdjacencyMatrix`](../sig/ALG_GRAPH.md#val-fromadjacencymatrix) | `IntMat.t -> t` |
| val | [`fromCsr`](../sig/ALG_GRAPH.md#val-fromcsr) | `GraphCsr.t -> t` |
| val | [`fromEdges`](../sig/ALG_GRAPH.md#val-fromedges) | `Graph.direction -> int * (int * int) list -> t` |
| val | [`girth`](../sig/ALG_GRAPH.md#val-girth) | `t -> int option` |
| val | [`incidenceMatrix`](../sig/ALG_GRAPH.md#val-incidencematrix) | `t -> IntMat.t` |
| val | [`independenceNumber`](../sig/ALG_GRAPH.md#val-independencenumber) | `{exactBudget : {maxNodes : int, maxPivots : int, maxSteps : int}, maxCrossings : int, maxEdges : int, maxIsoStates : int, maxNodes : int} -> t -> int` |
| val | [`isBipartite`](../sig/ALG_GRAPH.md#val-isbipartite) | `t -> (int list * int list) option` |
| val | [`isConnected`](../sig/ALG_GRAPH.md#val-isconnected) | `t -> bool` |
| val | [`isDistanceRegular`](../sig/ALG_GRAPH.md#val-isdistanceregular) | `t -> int list option` |
| val | [`isIsomorphic`](../sig/ALG_GRAPH.md#val-isisomorphic) | `t * t -> Perm.t option` |
| val | [`isRegular`](../sig/ALG_GRAPH.md#val-isregular) | `t -> int option` |
| val | [`isStronglyRegular`](../sig/ALG_GRAPH.md#val-isstronglyregular) | `t -> srg_params option` |
| val | [`laplacianMatrix`](../sig/ALG_GRAPH.md#val-laplacianmatrix) | `t -> IntMat.t` |
| val | [`lineGraph`](../sig/ALG_GRAPH.md#val-linegraph) | `t -> t` |
| val | [`maxClique`](../sig/ALG_GRAPH.md#val-maxclique) | `{exactBudget : {maxNodes : int, maxPivots : int, maxSteps : int}, maxCrossings : int, maxEdges : int, maxIsoStates : int, maxNodes : int} -> t -> int list` |
| val | [`multiEdgeMultiplicity`](../sig/ALG_GRAPH.md#val-multiedgemultiplicity) | `multi * int * int -> int` |
| val | [`multiFromEdges`](../sig/ALG_GRAPH.md#val-multifromedges) | `Graph.direction -> int * (int * int) list -> multi` |
| val | [`multiFromGraph`](../sig/ALG_GRAPH.md#val-multifromgraph) | `('a, 'b) Graph.t -> multi` |
| val | [`multiIsPlanar`](../sig/ALG_GRAPH.md#val-multiisplanar) | `multi -> bool` |
| val | [`multiIsTriconnected`](../sig/ALG_GRAPH.md#val-multiistriconnected) | `multi -> bool` |
| val | [`multiOrder`](../sig/ALG_GRAPH.md#val-multiorder) | `multi -> int` |
| val | [`multiSize`](../sig/ALG_GRAPH.md#val-multisize) | `multi -> int` |
| val | [`multiToGraph`](../sig/ALG_GRAPH.md#val-multitograph) | `multi -> (int, int) Graph.t` |
| val | [`multiUnderlyingSimple`](../sig/ALG_GRAPH.md#val-multiunderlyingsimple) | `multi -> t` |
| val | [`neighbors`](../sig/ALG_GRAPH.md#val-neighbors) | `t * int -> int list` |
| val | [`order`](../sig/ALG_GRAPH.md#val-order) | `t -> int` |
| val | [`path`](../sig/ALG_GRAPH.md#val-path) | `int -> t` |
| val | [`petersen`](../sig/ALG_GRAPH.md#val-petersen) | `unit -> t` |
| val | [`schreierGraph`](../sig/ALG_GRAPH.md#val-schreiergraph) | `{degree : int, directed : bool, generators : Perm.t list} -> t` |
| val | [`size`](../sig/ALG_GRAPH.md#val-size) | `t -> int` |
| val | [`spectrum`](../sig/ALG_GRAPH.md#val-spectrum) | `t -> IntPoly.t` |
| val | [`toCsr`](../sig/ALG_GRAPH.md#val-tocsr) | `t -> GraphCsr.t` |
| val | [`tuttePolynomial`](../sig/ALG_GRAPH.md#val-tuttepolynomial) | `t -> IntInf.int MPoly.mpoly` |

---

<sub>Generated by runedoc from lib/math/comb/alg\_graph.sml; do not edit.</sub>
