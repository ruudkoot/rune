# signature ALG_GRAPH

[Algebraic Combinatorics](../README.md) &rsaquo; Mathematics &rsaquo; **ALG_GRAPH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 55 of 55 entries documented |
| Tests | not listed |
| Source | [lib/math/comb/alg\_graph\_sig.sml](../../../../../lib/math/comb/alg_graph_sig.sml) |

## Synopsis

```sml
signature ALG_GRAPH
structure AlgGraph :> ALG_GRAPH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AlgGraph`](../str/AlgGraph.md) | Algebraic graph and multigraph layer wrapping `GraphCsr`, `Graph`, `GraphExact`, and `GraphIso.canonicalNauty` with 1-based Magma vertex conventions, permutation automorphism groups, Cayley/Schreier graphs, regularity invariants, and exact chromatic/Tutte polynomials. | [lib/math/comb/alg\_graph.sml](../../../../../lib/math/comb/alg_graph.sml) |

Algebraic graph and multigraph layer wrapping [`GraphCsr`](../../../graph/str/GraphCsr.md), [`Graph`](../../../graph/str/Graph.md),
[`GraphExact`](../../../graph-exact/str/GraphExact.md), and [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty) with 1-based Magma vertex
conventions, permutation automorphism groups, Cayley/Schreier graphs,
regularity invariants, and exact chromatic/Tutte polynomials.

**Equivalents** Magma V2.30 [`Graph`](../../../graph/str/Graph.md), `Digraph`, `MultiGraph`, `MultiDigraph`,
`AdjacencyMatrix`, `AutomorphismGroup`, `IsIsomorphic`, `CanonicalGraph`,
`ChromaticNumber`, `ChromaticPolynomial`, `TuttePolynomial`, `CliqueNumber`,
`IsStronglyRegular`, `IsDistanceRegular`, `CayleyGraph`, `SchreierGraph`.

## Contents

[Types](#types) &middot;
[Simple graph construction and \`lib/graph\` bridges](#simple-graph-construction-and-libgraph-bridges) &middot;
[Structural and algebraic invariants](#structural-and-algebraic-invariants) &middot;
[Isomorphism, automorphisms, colorings, cliques, and graph polynomials](#isomorphism-automorphisms-colorings-cliques-and-graph-polynomials) &middot;
[Multigraphs and multidigraphs (H163)](#multigraphs-and-multidigraphs-h163)

## Interface

<pre>
signature ALG_GRAPH =
sig
  datatype <a href="#type-direction">direction</a> = datatype GraphCsr.direction
  type <a href="#type-vertex">vertex</a> = int
  type <a href="#type-t">t</a>
  type <a href="#type-multi">multi</a>
  type <a href="#type-aut_group">aut_group</a> = {
    <a href="#fld-aut_group.generators">generators</a> : Perm.t list,
    <a href="#fld-aut_group.order">order</a> : IntInf.int,
    <a href="#fld-aut_group.orbits">orbits</a> : int list list
  }
  type <a href="#type-srg_params">srg_params</a> = {
    <a href="#fld-srg_params.n">n</a> : int,
    <a href="#fld-srg_params.k">k</a> : int,
    <a href="#fld-srg_params.lambda">lambda</a> : int,
    <a href="#fld-srg_params.mu">mu</a> : int
  }
  val <a href="#val-fromedges">fromEdges</a> : direction -&gt; int * (vertex * vertex) list -&gt; t
  val <a href="#val-fromcsr">fromCsr</a> : GraphCsr.t -&gt; t
  val <a href="#val-tocsr">toCsr</a> : t -&gt; GraphCsr.t
  val <a href="#val-fromadjacencymatrix">fromAdjacencyMatrix</a> : IntMat.t -&gt; t
  val <a href="#val-adjacencymatrix">adjacencyMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-laplacianmatrix">laplacianMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-incidencematrix">incidenceMatrix</a> : t -&gt; IntMat.t
  val <a href="#val-complete">complete</a> : int -&gt; t
  val <a href="#val-cycle">cycle</a> : int -&gt; t
  val <a href="#val-path">path</a> : int -&gt; t
  val <a href="#val-completebipartite">completeBipartite</a> : int * int -&gt; t
  val <a href="#val-petersen">petersen</a> : unit -&gt; t
  val <a href="#val-cayleygraph">cayleyGraph</a> : {<a href="#fld-cayleygraph.generators">generators</a> : Perm.t list, <a href="#fld-cayleygraph.directed">directed</a> : bool} -&gt; t
  val <a href="#val-schreiergraph">schreierGraph</a> : {<a href="#fld-schreiergraph.degree">degree</a> : int, <a href="#fld-schreiergraph.generators">generators</a> : Perm.t list, <a href="#fld-schreiergraph.directed">directed</a> : bool} -&gt; t
  val <a href="#val-order">order</a> : t -&gt; int
  val <a href="#val-size">size</a> : t -&gt; int
  val <a href="#val-direction">direction</a> : t -&gt; direction
  val <a href="#val-neighbors">neighbors</a> : t * vertex -&gt; vertex list
  val <a href="#val-degree">degree</a> : t * vertex -&gt; int
  val <a href="#val-degreesequence">degreeSequence</a> : t -&gt; int list
  val <a href="#val-isregular">isRegular</a> : t -&gt; int option
  val <a href="#val-isstronglyregular">isStronglyRegular</a> : t -&gt; srg_params option
  val <a href="#val-isdistanceregular">isDistanceRegular</a> : t -&gt; int list option
  val <a href="#val-isbipartite">isBipartite</a> : t -&gt; (vertex list * vertex list) option
  val <a href="#val-isconnected">isConnected</a> : t -&gt; bool
  val <a href="#val-girth">girth</a> : t -&gt; int option
  val <a href="#val-diameter">diameter</a> : t -&gt; int option
  val <a href="#val-spectrum">spectrum</a> : t -&gt; IntPoly.t
  val <a href="#val-complement">complement</a> : t -&gt; t
  val <a href="#val-linegraph">lineGraph</a> : t -&gt; t
  val <a href="#val-cartesianproduct">cartesianProduct</a> : t * t -&gt; t
  val <a href="#val-automorphismgroup">automorphismGroup</a> : t -&gt; aut_group
  val <a href="#val-isisomorphic">isIsomorphic</a> : t * t -&gt; Perm.t option
  val <a href="#val-canonicalform">canonicalForm</a> : t -&gt; t * Perm.t
  val <a href="#val-chromaticnumber">chromaticNumber</a> : GraphLimits.limits -&gt; t -&gt; int
  val <a href="#val-chromaticpolynomial">chromaticPolynomial</a> : t -&gt; IntPoly.t
  val <a href="#val-tuttepolynomial">tuttePolynomial</a> : t -&gt; IntInf.int MPoly.mpoly
  val <a href="#val-cliquenumber">cliqueNumber</a> : GraphLimits.limits -&gt; t -&gt; int
  val <a href="#val-maxclique">maxClique</a> : GraphLimits.limits -&gt; t -&gt; vertex list
  val <a href="#val-independencenumber">independenceNumber</a> : GraphLimits.limits -&gt; t -&gt; int
  val <a href="#val-multifromedges">multiFromEdges</a> : direction -&gt; int * (vertex * vertex) list -&gt; multi
  val <a href="#val-multitograph">multiToGraph</a> : multi -&gt; (int, int) Graph.t
  val <a href="#val-multifromgraph">multiFromGraph</a> : ('n, 'e) Graph.t -&gt; multi
  val <a href="#val-multiorder">multiOrder</a> : multi -&gt; int
  val <a href="#val-multisize">multiSize</a> : multi -&gt; int
  val <a href="#val-multiedgemultiplicity">multiEdgeMultiplicity</a> : multi * vertex * vertex -&gt; int
  val <a href="#val-multiunderlyingsimple">multiUnderlyingSimple</a> : multi -&gt; t
  val <a href="#val-multiisplanar">multiIsPlanar</a> : multi -&gt; bool
  val <a href="#val-multiistriconnected">multiIsTriconnected</a> : multi -&gt; bool
end
</pre>

## Types

### <a name="type-direction"></a>`direction`

```sml
datatype direction = datatype GraphCsr.direction
```

Edge directionality mode shared with [`GraphCsr`](../../../graph/str/GraphCsr.md).

### <a name="type-vertex"></a>`vertex`

```sml
type vertex = int
```

1-based vertex identifier in `1..n` matching Magma conventions.

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable simple algebraic graph or digraph backed by [`GraphCsr.t`](../../../graph/sig/GRAPH_CSR.md#type-t).

### <a name="type-multi"></a>`multi`

```sml
type multi
```

Immutable algebraic multigraph or multidigraph backed by [`Graph.t`](../../../graph/sig/GRAPH.md#type-t).

### <a name="type-aut_group"></a>`aut_group`

```sml
type aut_group = {
  generators : Perm.t list,
  order : IntInf.int,
  orbits : int list list
}
```

Automorphism group summary produced from [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty) with 1-based right-action [`Perm.t`](../../algebra/sig/PERM.md#type-t) generators.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aut_group.generators"></a>`generators` | `Perm.t list` | Strong generating set acting on vertices `1..n`. |
| <a name="fld-aut_group.order"></a>`order` | `IntInf.int` | Exact automorphism group order `\|Aut(G)\|`. |
| <a name="fld-aut_group.orbits"></a>`orbits` | `int list list` | Sorted disjoint vertex orbits in `1..n`. |

### <a name="type-srg_params"></a>`srg_params`

```sml
type srg_params = {
  n : int,
  k : int,
  lambda : int,
  mu : int
}
```

Parameters `(n, k, lambda, mu)` of a strongly regular graph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-srg_params.n"></a>`n` | `int` | Number of vertices. |
| <a name="fld-srg_params.k"></a>`k` | `int` | Common vertex degree. |
| <a name="fld-srg_params.lambda"></a>`lambda` | `int` | Common neighbors of each adjacent pair. |
| <a name="fld-srg_params.mu"></a>`mu` | `int` | Common neighbors of each non-adjacent pair. |

## Simple graph construction and \`lib/graph\` bridges

### <a name="val-fromedges"></a>`fromEdges`

```sml
val fromEdges : direction -> int * (vertex * vertex) list -> t
```

`fromEdges dir (n, edges)` builds a simple graph on `1..n` from 1-based `(u, v)` edges (deduplicating parallel edges).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or any endpoint lies outside `1..n`, or `self-loop` where disallowed.

**Equivalents** Magma V2.30 [`Graph`](../../../graph/str/Graph.md), `Digraph`.

### <a name="val-fromcsr"></a>`fromCsr`

```sml
val fromCsr : GraphCsr.t -> t
```

`fromCsr csr` wraps a [`GraphCsr.t`](../../../graph/sig/GRAPH_CSR.md#type-t) as an algebraic graph shifting `0..n-1` vertices to `1..n`.

### <a name="val-tocsr"></a>`toCsr`

```sml
val toCsr : t -> GraphCsr.t
```

`toCsr g` exposes the underlying 0-based [`GraphCsr.t`](../../../graph/sig/GRAPH_CSR.md#type-t) of `g`.

### <a name="val-fromadjacencymatrix"></a>`fromAdjacencyMatrix`

```sml
val fromAdjacencyMatrix : IntMat.t -> t
```

`fromAdjacencyMatrix m` builds an algebraic graph from a square 0-1 adjacency matrix `m`.

Produces an `Undirected` graph if `m` is symmetric, and `Directed` otherwise.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m` is not square or has entries outside `{0, 1}`.

**Equivalents** Magma V2.30 [`Graph`](../../../graph/str/Graph.md), `Digraph`.

### <a name="val-adjacencymatrix"></a>`adjacencyMatrix`

```sml
val adjacencyMatrix : t -> IntMat.t
```

`adjacencyMatrix g` returns the `n`\-by-`n` integer adjacency matrix of `g`.

**Equivalents** Magma V2.30 `AdjacencyMatrix`.

### <a name="val-laplacianmatrix"></a>`laplacianMatrix`

```sml
val laplacianMatrix : t -> IntMat.t
```

`laplacianMatrix g` returns the combinatorial Laplacian matrix `D - A` of undirected `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is directed.

### <a name="val-incidencematrix"></a>`incidenceMatrix`

```sml
val incidenceMatrix : t -> IntMat.t
```

`incidenceMatrix g` returns the vertex-edge incidence matrix of `g`.

**Equivalents** Magma V2.30 `IncidenceMatrix`.

### <a name="val-complete"></a>`complete`

```sml
val complete : int -> t
```

`complete n` returns the complete undirected graph `K_n` on `1..n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

**Equivalents** Magma V2.30 `CompleteGraph`.

### <a name="val-cycle"></a>`cycle`

```sml
val cycle : int -> t
```

`cycle n` returns the undirected cycle graph `C_n` (`n >= 3`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 3`.

**Equivalents** Magma V2.30 `PolygonGraph`.

### <a name="val-path"></a>`path`

```sml
val path : int -> t
```

`path n` returns the undirected path graph `P_n` on `n >= 1` vertices.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 1`.

**Equivalents** Magma V2.30 `PathGraph`.

### <a name="val-completebipartite"></a>`completeBipartite`

```sml
val completeBipartite : int * int -> t
```

`completeBipartite (m, n)` returns the complete bipartite graph `K_{m, n}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m < 0` or `n < 0`.

**Equivalents** Magma V2.30 `CompleteBipartiteGraph`.

### <a name="val-petersen"></a>`petersen`

```sml
val petersen : unit -> t
```

`petersen ()` returns the 10-vertex Petersen graph `srg(10, 3, 0, 1)`.

### <a name="val-cayleygraph"></a>`cayleyGraph`

```sml
val cayleyGraph : {generators : Perm.t list, directed : bool} -> t
```

`cayleyGraph {generators, directed}` builds the Cayley graph of the finite permutation group generated by `generators`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on mismatched permutation degrees, or `Budget` if group order exceeds budget.

**Equivalents** Magma V2.30 `CayleyGraph`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cayleygraph.generators"></a>`generators` | `Perm.t list` |  |
| <a name="fld-cayleygraph.directed"></a>`directed` | `bool` |  |

### <a name="val-schreiergraph"></a>`schreierGraph`

```sml
val schreierGraph : {degree : int, generators : Perm.t list, directed : bool} -> t
```

`schreierGraph {degree, generators, directed}` builds the Schreier orbital graph on `{1..degree}` under `generators`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `degree < 0` or generator degrees mismatch `degree`.

**Equivalents** Magma V2.30 `SchreierGraph`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schreiergraph.degree"></a>`degree` | `int` |  |
| <a name="fld-schreiergraph.generators"></a>`generators` | `Perm.t list` |  |
| <a name="fld-schreiergraph.directed"></a>`directed` | `bool` |  |

## Structural and algebraic invariants

### <a name="val-order"></a>`order`

```sml
val order : t -> int
```

`order g` returns the vertex count `n`.

**Equivalents** Magma V2.30 `Order`, `NumberOfVertices`.

### <a name="val-size"></a>`size`

```sml
val size : t -> int
```

`size g` returns the edge count `m`.

**Equivalents** Magma V2.30 `NumberOfEdges`.

### <a name="val-direction"></a>`direction`

```sml
val direction : t -> direction
```

`direction g` returns the directionality mode of `g`.

### <a name="val-neighbors"></a>`neighbors`

```sml
val neighbors : t * vertex -> vertex list
```

`neighbors (g, u)` returns the sorted list of 1-based out-neighbors (or neighbors if undirected) of `u`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `u` is outside `1..order g`.

**Equivalents** Magma V2.30 `Neighbours`.

### <a name="val-degree"></a>`degree`

```sml
val degree : t * vertex -> int
```

`degree (g, u)` returns the degree (out-degree if directed) of vertex `u`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `u` is outside `1..order g`.

**Equivalents** Magma V2.30 `Degree`.

### <a name="val-degreesequence"></a>`degreeSequence`

```sml
val degreeSequence : t -> int list
```

`degreeSequence g` returns the sorted non-increasing vertex degree sequence of `g`.

### <a name="val-isregular"></a>`isRegular`

```sml
val isRegular : t -> int option
```

`isRegular g` returns `SOME k` iff every vertex of `g` has degree `k`, or `NONE`.

**Equivalents** Magma V2.30 `IsRegular`.

### <a name="val-isstronglyregular"></a>`isStronglyRegular`

```sml
val isStronglyRegular : t -> srg_params option
```

`isStronglyRegular g` returns `SOME params` iff undirected `g` is strongly regular, or `NONE`.

**Equivalents** Magma V2.30 `IsStronglyRegular`, `StronglyRegularParameters`.

### <a name="val-isdistanceregular"></a>`isDistanceRegular`

```sml
val isDistanceRegular : t -> int list option
```

`isDistanceRegular g` returns `SOME intersectionArray` iff undirected connected `g` is distance-regular, or `NONE`.

**Equivalents** Magma V2.30 `IsDistanceRegular`, `IntersectionArray`.

### <a name="val-isbipartite"></a>`isBipartite`

```sml
val isBipartite : t -> (vertex list * vertex list) option
```

`isBipartite g` returns `SOME (partA, partB)` of 1-based vertex partitions iff `g` is bipartite, or `NONE`.

**Equivalents** Magma V2.30 `IsBipartite`, `Bipartition`.

### <a name="val-isconnected"></a>`isConnected`

```sml
val isConnected : t -> bool
```

`isConnected g` returns `true` iff `g` is connected (weakly connected if directed).

**Equivalents** Magma V2.30 `IsConnected`.

### <a name="val-girth"></a>`girth`

```sml
val girth : t -> int option
```

`girth g` returns `SOME len` for the shortest cycle length in undirected `g`, or `NONE` if acyclic.

**Equivalents** Magma V2.30 `Girth`.

### <a name="val-diameter"></a>`diameter`

```sml
val diameter : t -> int option
```

`diameter g` returns `SOME d` for the maximum shortest-path distance in connected `g`, or `NONE` if disconnected.

**Equivalents** Magma V2.30 `Diameter`.

### <a name="val-spectrum"></a>`spectrum`

```sml
val spectrum : t -> IntPoly.t
```

`spectrum g` computes the characteristic polynomial `det(x * I - A)` of `adjacencyMatrix g` in `Z[x]`.

**Equivalents** Magma V2.30 `CharacteristicPolynomial` on graphs.

### <a name="val-complement"></a>`complement`

```sml
val complement : t -> t
```

`complement g` returns the complement graph of simple `g`.

**Equivalents** Magma V2.30 `Complement`.

### <a name="val-linegraph"></a>`lineGraph`

```sml
val lineGraph : t -> t
```

`lineGraph g` returns the line graph `L(g)` whose vertices represent edges of `g`.

**Equivalents** Magma V2.30 `LineGraph`.

### <a name="val-cartesianproduct"></a>`cartesianProduct`

```sml
val cartesianProduct : t * t -> t
```

`cartesianProduct (g1, g2)` returns the Cartesian product graph `g1 [] g2`.

**Equivalents** Magma V2.30 `CartesianProduct`.

## Isomorphism, automorphisms, colorings, cliques, and graph polynomials

### <a name="val-automorphismgroup"></a>`automorphismGroup`

```sml
val automorphismGroup : t -> aut_group
```

`automorphismGroup g` computes `Aut(g)` via [`GraphIso.canonicalNauty`](../../../graph/sig/GRAPH_ISO.md#val-canonicalnauty) with 1-based right-action [`Perm.t`](../../algebra/sig/PERM.md#type-t) generators.

**Equivalents** Magma V2.30 `AutomorphismGroup`.

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic : t * t -> Perm.t option
```

`isIsomorphic (g1, g2)` returns `SOME perm` mapping `g1` onto `g2` (`1..n`), or `NONE` if non-isomorphic.

**Equivalents** Magma V2.30 `IsIsomorphic`.

### <a name="val-canonicalform"></a>`canonicalForm`

```sml
val canonicalForm : t -> t * Perm.t
```

`canonicalForm g` returns `(gCanon, perm)` where `gCanon` is the McKay canonical relabeling of `g`.

**Equivalents** Magma V2.30 `CanonicalGraph`.

### <a name="val-chromaticnumber"></a>`chromaticNumber`

```sml
val chromaticNumber : GraphLimits.limits -> t -> int
```

`chromaticNumber lim g` computes exact chromatic number `chi(g)` delegating to [`GraphExact.exactColoring`](../../../graph-exact/sig/GRAPH_EXACT.md#val-exactcoloring).

**Raises** [`GraphError.GraphError`](../../../graph/sig/GRAPH_ERROR.md#exn-grapherror) if `#exactBudget lim` is exceeded.

**Equivalents** Magma V2.30 `ChromaticNumber`.

### <a name="val-chromaticpolynomial"></a>`chromaticPolynomial`

```sml
val chromaticPolynomial : t -> IntPoly.t
```

`chromaticPolynomial g` computes the exact chromatic polynomial `P(g, x)` in `Z[x]` via deletion-contraction.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if recursion exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `ChromaticPolynomial`.

### <a name="val-tuttepolynomial"></a>`tuttePolynomial`

```sml
val tuttePolynomial : t -> IntInf.int MPoly.mpoly
```

`tuttePolynomial g` computes the bivariate Tutte polynomial `T(g; x, y)` in `Z[x, y]` via deletion-contraction.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Budget` if recursion exceeds [`MathBudget.default`](../../algebra/sig/MATH_BUDGET.md#val-default).

**Equivalents** Magma V2.30 `TuttePolynomial`.

### <a name="val-cliquenumber"></a>`cliqueNumber`

```sml
val cliqueNumber : GraphLimits.limits -> t -> int
```

`cliqueNumber lim g` computes exact clique number `omega(g)` delegating to [`GraphExact.maxClique`](../../../graph-exact/sig/GRAPH_EXACT.md#val-maxclique).

**Raises** [`GraphError.GraphError`](../../../graph/sig/GRAPH_ERROR.md#exn-grapherror) if `#exactBudget lim` is exceeded.

**Equivalents** Magma V2.30 `CliqueNumber`.

### <a name="val-maxclique"></a>`maxClique`

```sml
val maxClique : GraphLimits.limits -> t -> vertex list
```

`maxClique lim g` returns a maximum-size clique of 1-based vertices delegating to [`GraphExact.maxClique`](../../../graph-exact/sig/GRAPH_EXACT.md#val-maxclique).

**Raises** [`GraphError.GraphError`](../../../graph/sig/GRAPH_ERROR.md#exn-grapherror) if `#exactBudget lim` is exceeded.

**Equivalents** Magma V2.30 `MaximumClique`.

### <a name="val-independencenumber"></a>`independenceNumber`

```sml
val independenceNumber : GraphLimits.limits -> t -> int
```

`independenceNumber lim g` computes exact independence number `alpha(g) = omega(complement g)`.

**Raises** [`GraphError.GraphError`](../../../graph/sig/GRAPH_ERROR.md#exn-grapherror) if `#exactBudget lim` is exceeded.

**Equivalents** Magma V2.30 `IndependenceNumber`.

## Multigraphs and multidigraphs (H163)

### <a name="val-multifromedges"></a>`multiFromEdges`

```sml
val multiFromEdges : direction -> int * (vertex * vertex) list -> multi
```

`multiFromEdges dir (n, edges)` builds a multigraph on `1..n` preserving parallel edges and self-loops.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0` or any endpoint lies outside `1..n`.

**Equivalents** Magma V2.30 `MultiGraph`, `MultiDigraph`.

### <a name="val-multitograph"></a>`multiToGraph`

```sml
val multiToGraph : multi -> (int, int) Graph.t
```

`multiToGraph mg` exposes the underlying polymorphic [`Graph.t`](../../../graph/sig/GRAPH.md#type-t) with 1-based vertex labels and edge ids.

### <a name="val-multifromgraph"></a>`multiFromGraph`

```sml
val multiFromGraph : ('n, 'e) Graph.t -> multi
```

`multiFromGraph g` wraps any [`Graph.t`](../../../graph/sig/GRAPH.md#type-t) as an algebraic multigraph preserving parallel edges and loops.

### <a name="val-multiorder"></a>`multiOrder`

```sml
val multiOrder : multi -> int
```

`multiOrder mg` returns the vertex count of multigraph `mg`.

### <a name="val-multisize"></a>`multiSize`

```sml
val multiSize : multi -> int
```

`multiSize mg` returns the total edge count (counting multiplicities and loops) of `mg`.

### <a name="val-multiedgemultiplicity"></a>`multiEdgeMultiplicity`

```sml
val multiEdgeMultiplicity : multi * vertex * vertex -> int
```

`multiEdgeMultiplicity (mg, u, v)` returns the number of parallel edges between `u` and `v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `u` or `v` is outside `1..multiOrder mg`.

### <a name="val-multiunderlyingsimple"></a>`multiUnderlyingSimple`

```sml
val multiUnderlyingSimple : multi -> t
```

`multiUnderlyingSimple mg` strips self-loops and parallel edges to yield the underlying simple graph.

**Equivalents** Magma V2.30 `UnderlyingGraph`.

### <a name="val-multiisplanar"></a>`multiIsPlanar`

```sml
val multiIsPlanar : multi -> bool
```

`multiIsPlanar mg` tests whether the underlying undirected multigraph of `mg` is planar.

**Equivalents** Magma V2.30 `IsPlanar`.

### <a name="val-multiistriconnected"></a>`multiIsTriconnected`

```sml
val multiIsTriconnected : multi -> bool
```

`multiIsTriconnected mg` tests whether the underlying simple graph of `mg` is 3-vertex-connected.

**Equivalents** Magma V2.30 `IsTriconnected`.

---

<sub>Generated by runedoc from lib/math/comb/alg\_graph\_sig.sml; do not edit.</sub>
