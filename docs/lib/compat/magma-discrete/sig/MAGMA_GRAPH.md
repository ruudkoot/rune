# signature MAGMA_GRAPH

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRAPH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 48 of 48 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRAPH
structure MagmaGraph :> MAGMA_GRAPH where type graph = AlgGraph.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGraph`](../str/MagmaGraph.md) | Magma V2.30 typed Graphs compatibility facade (`H162`). | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |

Magma V2.30 Graphs compatibility facade (`H162`).

**Equivalents** Magma V2.30 `H162` ([`Graph`](#val-graph), [`Digraph`](#val-digraph), [`AdjacencyMatrix`](#val-adjacencymatrix),
[`CompleteGraph`](#val-completegraph), [`PolygonGraph`](#val-polygongraph), [`PathGraph`](#val-pathgraph), [`CompleteBipartiteGraph`](#val-completebipartitegraph),
[`CayleyGraph`](#val-cayleygraph), [`SchreierGraph`](#val-schreiergraph), [`Order`](#val-order), [`NumberOfVertices`](#val-numberofvertices),
[`NumberOfEdges`](#val-numberofedges), [`Neighbours`](#val-neighbours), [`Degree`](#val-degree), [`IsRegular`](#val-isregular), [`IsStronglyRegular`](#val-isstronglyregular),
[`IsDistanceRegular`](#val-isdistanceregular), [`IsBipartite`](#val-isbipartite), [`IsConnected`](#val-isconnected), [`Girth`](#val-girth), [`Diameter`](#val-diameter),
[`CharacteristicPolynomial`](#val-characteristicpolynomial), [`Complement`](#val-complement), [`LineGraph`](#val-linegraph), [`CartesianProduct`](#val-cartesianproduct),
[`AutomorphismGroup`](#val-automorphismgroup), [`IsIsomorphic`](#val-isisomorphic), [`CanonicalGraph`](#val-canonicalgraph), [`ChromaticNumber`](#val-chromaticnumber),
[`ChromaticPolynomial`](#val-chromaticpolynomial), [`TuttePolynomial`](#val-tuttepolynomial), [`CliqueNumber`](#val-cliquenumber), [`MaximumClique`](#val-maximumclique),
[`IndependenceNumber`](#val-independencenumber)).

## Interface

<pre>
signature MAGMA_GRAPH =
sig
  type <a href="#type-graph">graph</a>
  type <a href="#type-direction">direction</a> = AlgGraph.direction
  type <a href="#type-vertex">vertex</a> = AlgGraph.vertex
  type <a href="#type-aut_group">aut_group</a> = AlgGraph.aut_group
  type <a href="#type-srg_params">srg_params</a> = AlgGraph.srg_params
  val <a href="#val-graph">Graph</a> : int * (vertex * vertex) list -&gt; graph
  val <a href="#val-digraph">Digraph</a> : int * (vertex * vertex) list -&gt; graph
  val <a href="#val-graphwithdirection">GraphWithDirection</a> : direction -&gt; int * (vertex * vertex) list -&gt; graph
  val <a href="#val-fromcsr">FromCsr</a> : GraphCsr.t -&gt; graph
  val <a href="#val-tocsr">ToCsr</a> : graph -&gt; GraphCsr.t
  val <a href="#val-fromadjacencymatrix">FromAdjacencyMatrix</a> : IntMat.t -&gt; graph
  val <a href="#val-adjacencymatrix">AdjacencyMatrix</a> : graph -&gt; IntMat.t
  val <a href="#val-laplacianmatrix">LaplacianMatrix</a> : graph -&gt; IntMat.t
  val <a href="#val-incidencematrix">IncidenceMatrix</a> : graph -&gt; IntMat.t
  val <a href="#val-completegraph">CompleteGraph</a> : int -&gt; graph
  val <a href="#val-polygongraph">PolygonGraph</a> : int -&gt; graph
  val <a href="#val-pathgraph">PathGraph</a> : int -&gt; graph
  val <a href="#val-completebipartitegraph">CompleteBipartiteGraph</a> : int * int -&gt; graph
  val <a href="#val-petersengraph">PetersenGraph</a> : unit -&gt; graph
  val <a href="#val-cayleygraph">CayleyGraph</a> : {<a href="#fld-cayleygraph.generators">generators</a> : Perm.t list, <a href="#fld-cayleygraph.directed">directed</a> : bool} -&gt; graph
  val <a href="#val-schreiergraph">SchreierGraph</a> : {<a href="#fld-schreiergraph.degree">degree</a> : int, <a href="#fld-schreiergraph.generators">generators</a> : Perm.t list, <a href="#fld-schreiergraph.directed">directed</a> : bool} -&gt; graph
  val <a href="#val-order">Order</a> : graph -&gt; int
  val <a href="#val-numberofvertices">NumberOfVertices</a> : graph -&gt; int
  val <a href="#val-numberofedges">NumberOfEdges</a> : graph -&gt; int
  val <a href="#val-direction">Direction</a> : graph -&gt; direction
  val <a href="#val-neighbours">Neighbours</a> : graph * vertex -&gt; vertex list
  val <a href="#val-degree">Degree</a> : graph * vertex -&gt; int
  val <a href="#val-degreesequence">DegreeSequence</a> : graph -&gt; int list
  val <a href="#val-isregular">IsRegular</a> : graph -&gt; int option
  val <a href="#val-isstronglyregular">IsStronglyRegular</a> : graph -&gt; srg_params option
  val <a href="#val-isdistanceregular">IsDistanceRegular</a> : graph -&gt; int list option
  val <a href="#val-isbipartite">IsBipartite</a> : graph -&gt; (vertex list * vertex list) option
  val <a href="#val-isconnected">IsConnected</a> : graph -&gt; bool
  val <a href="#val-girth">Girth</a> : graph -&gt; int option
  val <a href="#val-diameter">Diameter</a> : graph -&gt; int option
  val <a href="#val-characteristicpolynomial">CharacteristicPolynomial</a> : graph -&gt; IntPoly.t
  val <a href="#val-complement">Complement</a> : graph -&gt; graph
  val <a href="#val-linegraph">LineGraph</a> : graph -&gt; graph
  val <a href="#val-cartesianproduct">CartesianProduct</a> : graph * graph -&gt; graph
  val <a href="#val-automorphismgroup">AutomorphismGroup</a> : graph -&gt; aut_group
  val <a href="#val-isisomorphic">IsIsomorphic</a> : graph * graph -&gt; bool * Perm.t option
  val <a href="#val-canonicalgraph">CanonicalGraph</a> : graph -&gt; graph * Perm.t
  val <a href="#val-chromaticnumber">ChromaticNumber</a> : GraphLimits.limits -&gt; graph -&gt; int
  val <a href="#val-chromaticpolynomial">ChromaticPolynomial</a> : graph -&gt; IntPoly.t
  val <a href="#val-tuttepolynomial">TuttePolynomial</a> : graph -&gt; IntInf.int MPoly.mpoly
  val <a href="#val-cliquenumber">CliqueNumber</a> : GraphLimits.limits -&gt; graph -&gt; int
  val <a href="#val-maximumclique">MaximumClique</a> : GraphLimits.limits -&gt; graph -&gt; vertex list
  val <a href="#val-independencenumber">IndependenceNumber</a> : GraphLimits.limits -&gt; graph -&gt; int
end
</pre>

### <a name="type-graph"></a>`graph`

```sml
type graph
```

Simple algebraic graph handle ([`AlgGraph.t`](../../../math/comb/sig/ALG_GRAPH.md#type-t), refined via `where type`).

### <a name="type-direction"></a>`direction`

```sml
type direction = AlgGraph.direction
```

Edge directionality ([`AlgGraph.direction`](../../../math/comb/sig/ALG_GRAPH.md#val-direction)).

### <a name="type-vertex"></a>`vertex`

```sml
type vertex = AlgGraph.vertex
```

1-based vertex identifier ([`AlgGraph.vertex`](../../../math/comb/sig/ALG_GRAPH.md#type-vertex)).

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = AlgGraph.aut_group
```

Automorphism group summary ([`AlgGraph.aut_group`](../../../math/comb/sig/ALG_GRAPH.md#type-aut_group)).

### <a name="type-srg_params"></a>`srg_params`

```sml
type srg_params = AlgGraph.srg_params
```

Strongly regular graph parameters ([`AlgGraph.srg_params`](../../../math/comb/sig/ALG_GRAPH.md#type-srg_params)).

### <a name="val-graph"></a>`Graph`

```sml
val Graph : int * (vertex * vertex) list -> graph
```

`Graph (n, edges)` constructs a simple undirected graph on `1..n`.

### <a name="val-digraph"></a>`Digraph`

```sml
val Digraph : int * (vertex * vertex) list -> graph
```

`Digraph (n, edges)` constructs a simple directed graph on `1..n`.

### <a name="val-graphwithdirection"></a>`GraphWithDirection`

```sml
val GraphWithDirection : direction -> int * (vertex * vertex) list -> graph
```

`GraphWithDirection dir (n, edges)` constructs a simple graph with explicit directionality `dir`.

### <a name="val-fromcsr"></a>`FromCsr`

```sml
val FromCsr : GraphCsr.t -> graph
```

`FromCsr csr` wraps a [`GraphCsr.t`](../../../graph/sig/GRAPH_CSR.md#type-t) as a 1-based algebraic graph.

### <a name="val-tocsr"></a>`ToCsr`

```sml
val ToCsr : graph -> GraphCsr.t
```

`ToCsr g` exposes the underlying 0-based [`GraphCsr.t`](../../../graph/sig/GRAPH_CSR.md#type-t) of `g`.

### <a name="val-fromadjacencymatrix"></a>`FromAdjacencyMatrix`

```sml
val FromAdjacencyMatrix : IntMat.t -> graph
```

`FromAdjacencyMatrix m` builds a graph from 0-1 adjacency matrix `m`.

### <a name="val-adjacencymatrix"></a>`AdjacencyMatrix`

```sml
val AdjacencyMatrix : graph -> IntMat.t
```

`AdjacencyMatrix g` returns the `n`\-by-`n` adjacency matrix of `g`.

### <a name="val-laplacianmatrix"></a>`LaplacianMatrix`

```sml
val LaplacianMatrix : graph -> IntMat.t
```

`LaplacianMatrix g` returns the Laplacian `D - A` of undirected `g`.

### <a name="val-incidencematrix"></a>`IncidenceMatrix`

```sml
val IncidenceMatrix : graph -> IntMat.t
```

`IncidenceMatrix g` returns the vertex-edge incidence matrix of `g`.

### <a name="val-completegraph"></a>`CompleteGraph`

```sml
val CompleteGraph : int -> graph
```

`CompleteGraph n` constructs `K_n`.

### <a name="val-polygongraph"></a>`PolygonGraph`

```sml
val PolygonGraph : int -> graph
```

`PolygonGraph n` constructs the cycle graph `C_n` (`n >= 3`).

### <a name="val-pathgraph"></a>`PathGraph`

```sml
val PathGraph : int -> graph
```

`PathGraph n` constructs the path graph `P_n` (`n >= 1`).

### <a name="val-completebipartitegraph"></a>`CompleteBipartiteGraph`

```sml
val CompleteBipartiteGraph : int * int -> graph
```

`CompleteBipartiteGraph (m, n)` constructs `K_{m, n}`.

### <a name="val-petersengraph"></a>`PetersenGraph`

```sml
val PetersenGraph : unit -> graph
```

`PetersenGraph ()` constructs the 10-vertex Petersen graph.

### <a name="val-cayleygraph"></a>`CayleyGraph`

```sml
val CayleyGraph : {generators : Perm.t list, directed : bool} -> graph
```

`CayleyGraph spec` constructs the Cayley graph of a permutation group.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cayleygraph.generators"></a>`generators` | `Perm.t list` |  |
| <a name="fld-cayleygraph.directed"></a>`directed` | `bool` |  |

### <a name="val-schreiergraph"></a>`SchreierGraph`

```sml
val SchreierGraph : {degree : int, generators : Perm.t list, directed : bool} -> graph
```

`SchreierGraph spec` constructs the Schreier orbital graph on `{1..degree}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schreiergraph.degree"></a>`degree` | `int` |  |
| <a name="fld-schreiergraph.generators"></a>`generators` | `Perm.t list` |  |
| <a name="fld-schreiergraph.directed"></a>`directed` | `bool` |  |

### <a name="val-order"></a>`Order`

```sml
val Order : graph -> int
```

`Order g` returns the vertex count `n`.

### <a name="val-numberofvertices"></a>`NumberOfVertices`

```sml
val NumberOfVertices : graph -> int
```

`NumberOfVertices g` returns the vertex count `n`.

### <a name="val-numberofedges"></a>`NumberOfEdges`

```sml
val NumberOfEdges : graph -> int
```

`NumberOfEdges g` returns the edge count `m`.

### <a name="val-direction"></a>`Direction`

```sml
val Direction : graph -> direction
```

`Direction g` returns the directionality mode of `g`.

### <a name="val-neighbours"></a>`Neighbours`

```sml
val Neighbours : graph * vertex -> vertex list
```

`Neighbours (g, u)` returns sorted 1-based neighbors of vertex `u`.

### <a name="val-degree"></a>`Degree`

```sml
val Degree : graph * vertex -> int
```

`Degree (g, u)` returns the degree of vertex `u`.

### <a name="val-degreesequence"></a>`DegreeSequence`

```sml
val DegreeSequence : graph -> int list
```

`DegreeSequence g` returns the sorted non-increasing degree sequence of `g`.

### <a name="val-isregular"></a>`IsRegular`

```sml
val IsRegular : graph -> int option
```

`IsRegular g` returns `SOME k` iff `g` is `k`\-regular, else `NONE`.

### <a name="val-isstronglyregular"></a>`IsStronglyRegular`

```sml
val IsStronglyRegular : graph -> srg_params option
```

`IsStronglyRegular g` returns `SOME params` iff `g` is strongly regular, else `NONE`.

### <a name="val-isdistanceregular"></a>`IsDistanceRegular`

```sml
val IsDistanceRegular : graph -> int list option
```

`IsDistanceRegular g` returns `SOME array` iff `g` is distance-regular, else `NONE`.

### <a name="val-isbipartite"></a>`IsBipartite`

```sml
val IsBipartite : graph -> (vertex list * vertex list) option
```

`IsBipartite g` returns `SOME (partA, partB)` iff `g` is bipartite, else `NONE`.

### <a name="val-isconnected"></a>`IsConnected`

```sml
val IsConnected : graph -> bool
```

`IsConnected g` returns `true` iff `g` is connected.

### <a name="val-girth"></a>`Girth`

```sml
val Girth : graph -> int option
```

`Girth g` returns `SOME len` for shortest cycle length, or `NONE` if acyclic.

### <a name="val-diameter"></a>`Diameter`

```sml
val Diameter : graph -> int option
```

`Diameter g` returns `SOME d` for connected `g`, or `NONE` if disconnected.

### <a name="val-characteristicpolynomial"></a>`CharacteristicPolynomial`

```sml
val CharacteristicPolynomial : graph -> IntPoly.t
```

`CharacteristicPolynomial g` returns `det(x * I - A)` in `Z[x]`.

### <a name="val-complement"></a>`Complement`

```sml
val Complement : graph -> graph
```

`Complement g` returns the complement graph of `g`.

### <a name="val-linegraph"></a>`LineGraph`

```sml
val LineGraph : graph -> graph
```

`LineGraph g` returns the line graph `L(g)`.

### <a name="val-cartesianproduct"></a>`CartesianProduct`

```sml
val CartesianProduct : graph * graph -> graph
```

`CartesianProduct (g1, g2)` returns `g1 [] g2`.

### <a name="val-automorphismgroup"></a>`AutomorphismGroup`

```sml
val AutomorphismGroup : graph -> aut_group
```

`AutomorphismGroup g` computes `Aut(g)` via [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty).

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : graph * graph -> bool * Perm.t option
```

`IsIsomorphic (g1, g2)` returns `(true, SOME perm)` if `g1` and `g2` are isomorphic, else `(false, NONE)`.

### <a name="val-canonicalgraph"></a>`CanonicalGraph`

```sml
val CanonicalGraph : graph -> graph * Perm.t
```

`CanonicalGraph g` returns `(gCanon, perm)` via McKay canonical labeling.

### <a name="val-chromaticnumber"></a>`ChromaticNumber`

```sml
val ChromaticNumber : GraphLimits.limits -> graph -> int
```

`ChromaticNumber lim g` computes exact chromatic number `chi(g)`.

### <a name="val-chromaticpolynomial"></a>`ChromaticPolynomial`

```sml
val ChromaticPolynomial : graph -> IntPoly.t
```

`ChromaticPolynomial g` computes exact chromatic polynomial `P(g, x)` in `Z[x]`.

### <a name="val-tuttepolynomial"></a>`TuttePolynomial`

```sml
val TuttePolynomial : graph -> IntInf.int MPoly.mpoly
```

`TuttePolynomial g` computes exact bivariate Tutte polynomial `T(g; x, y)`.

### <a name="val-cliquenumber"></a>`CliqueNumber`

```sml
val CliqueNumber : GraphLimits.limits -> graph -> int
```

`CliqueNumber lim g` computes exact clique number `omega(g)`.

### <a name="val-maximumclique"></a>`MaximumClique`

```sml
val MaximumClique : GraphLimits.limits -> graph -> vertex list
```

`MaximumClique lim g` returns a maximum clique of 1-based vertices.

### <a name="val-independencenumber"></a>`IndependenceNumber`

```sml
val IndependenceNumber : GraphLimits.limits -> graph -> int
```

`IndependenceNumber lim g` computes exact independence number `alpha(g)`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml; do not edit.</sub>
