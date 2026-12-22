# signature GRAPH_STRUCT

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_STRUCT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_struct\_sig.sml](../../../../lib/graph/graph_struct_sig.sml) |

## Synopsis

```sml
signature GRAPH_STRUCT
structure GraphStruct :> GRAPH_STRUCT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphStruct`](../str/GraphStruct.md) | Structural graph classes and decompositions: series-parallel recognition, chordal PEO/LexBFS/MCS, vertex and edge coloring, cliques, cover, and MIS. | [lib/graph/graph\_struct.sml](../../../../lib/graph/graph_struct.sml) |

Structural graph classes and decompositions: series-parallel recognition,
chordal PEO/LexBFS/MCS, vertex and edge coloring, cliques, cover, and MIS.

## Interface

<pre>
signature GRAPH_STRUCT =
sig
  type <a href="#type-node_id">node_id</a> = GraphCsr.node_id
  type <a href="#type-edge_id">edge_id</a> = GraphCsr.edge_id
  datatype <a href="#type-sp_tree">sp_tree</a> =
      <a href="#con-spempty">SpEmpty</a>
    | <a href="#con-spvertex">SpVertex</a> of node_id
    | <a href="#con-spleaf">SpLeaf</a> of {<a href="#fld-spleaf.edge">edge</a> : edge_id, <a href="#fld-spleaf.src">src</a> : node_id, <a href="#fld-spleaf.dst">dst</a> : node_id}
    | <a href="#con-spseries">SpSeries</a> of {<a href="#fld-spseries.junction">junction</a> : node_id, <a href="#fld-spseries.left">left</a> : sp_tree, <a href="#fld-spseries.right">right</a> : sp_tree}
    | <a href="#con-spparallel">SpParallel</a> of {<a href="#fld-spparallel.u">u</a> : node_id, <a href="#fld-spparallel.v">v</a> : node_id, <a href="#fld-spparallel.branches">branches</a> : sp_tree list}
    | <a href="#con-sppendant">SpPendant</a> of {<a href="#fld-sppendant.leaf">leaf</a> : node_id, <a href="#fld-sppendant.attach">attach</a> : node_id, <a href="#fld-sppendant.edge">edge</a> : sp_tree, <a href="#fld-sppendant.rest">rest</a> : sp_tree}
    | <a href="#con-spcomponent">SpComponent</a> of sp_tree list
  datatype <a href="#type-sp_result">sp_result</a> =
      <a href="#con-seriesparallel">SeriesParallel</a> of sp_tree
    | <a href="#con-notseriesparallel">NotSeriesParallel</a>
  type <a href="#type-chordal_result">chordal_result</a> = {
    <a href="#fld-chordal_result.ischordal">isChordal</a> : bool,
    <a href="#fld-chordal_result.peo">peo</a> : node_id list option,
    <a href="#fld-chordal_result.nonchordalwitness">nonChordalWitness</a> : (node_id * node_id * node_id) option
  }
  type <a href="#type-vertex_coloring">vertex_coloring</a> = {
    <a href="#fld-vertex_coloring.numcolors">numColors</a> : int,
    <a href="#fld-vertex_coloring.colors">colors</a> : int vector
  }
  type <a href="#type-edge_coloring">edge_coloring</a> = {
    <a href="#fld-edge_coloring.numcolors">numColors</a> : int,
    <a href="#fld-edge_coloring.edgecolors">edgeColors</a> : int vector
  }
  type <a href="#type-cycle">cycle</a> = {
    <a href="#fld-cycle.nodes">nodes</a> : node_id list,
    <a href="#fld-cycle.edges">edges</a> : edge_id list
  }
  val <a href="#val-seriesparallel">seriesParallel</a> : GraphCsr.view -&gt; sp_result
  val <a href="#val-twoterminalseriesparallel">twoTerminalSeriesParallel</a> : GraphCsr.view * node_id * node_id -&gt; sp_tree option
  val <a href="#val-lexbfs">lexBfs</a> : GraphCsr.view -&gt; node_id list
  val <a href="#val-mcsorder">mcsOrder</a> : GraphCsr.view -&gt; node_id list
  val <a href="#val-chordalpeq">chordalPeq</a> : GraphCsr.view -&gt; chordal_result
  val <a href="#val-dsaturcolor">dsaturColor</a> : GraphCsr.view -&gt; vertex_coloring
  val <a href="#val-welshpowellcolor">welshPowellColor</a> : GraphCsr.view -&gt; vertex_coloring
  val <a href="#val-vizingedgecolor">vizingEdgeColor</a> : GraphCsr.view -&gt; edge_coloring
  val <a href="#val-maximalcliques">maximalCliques</a> : GraphCsr.view -&gt; node_id list list
  val <a href="#val-approxvertexcover">approxVertexCover</a> : GraphCsr.view -&gt; node_id list
  val <a href="#val-greedyindependentset">greedyIndependentSet</a> : GraphCsr.view -&gt; node_id list
  val <a href="#val-minimumcyclebasis">minimumCycleBasis</a> : GraphCsr.view -&gt; {<a href="#fld-minimumcyclebasis.cycles">cycles</a> : cycle list, <a href="#fld-minimumcyclebasis.rank">rank</a> : int}
  val <a href="#val-relevantcycles">relevantCycles</a> : GraphCsr.view -&gt; {<a href="#fld-relevantcycles.cycles">cycles</a> : cycle list, <a href="#fld-relevantcycles.mcbrank">mcbRank</a> : int}
end
</pre>

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = GraphCsr.node_id
```

Dense 0-based vertex identifier shared with [`GraphCsr`](../str/GraphCsr.md).

### <a name="type-edge_id"></a>`edge_id`

```sml
type edge_id = GraphCsr.edge_id
```

Dense 0-based edge identifier shared with [`GraphCsr`](../str/GraphCsr.md).

### <a name="type-sp_tree"></a>`sp_tree`

```sml
datatype sp_tree =
    SpEmpty
  | SpVertex of node_id
  | SpLeaf of {edge : edge_id, src : node_id, dst : node_id}
  | SpSeries of {junction : node_id, left : sp_tree, right : sp_tree}
  | SpParallel of {u : node_id, v : node_id, branches : sp_tree list}
  | SpPendant of {leaf : node_id, attach : node_id, edge : sp_tree, rest : sp_tree}
  | SpComponent of sp_tree list
```

Recursive decomposition tree of a series-parallel (K4-minor-free) graph.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-spempty"></a>`SpEmpty` |  |  |
| <a name="con-spvertex"></a>`SpVertex` | `node_id` |  |
| <a name="con-spleaf"></a>`SpLeaf` | `{edge : edge_id, src : node_id, dst : node_id}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-spleaf.edge"></a>`edge` | `edge_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-spleaf.src"></a>`src` | `node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-spleaf.dst"></a>`dst` | `node_id` |  |
| <a name="con-spseries"></a>`SpSeries` | `{junction : node_id, left : sp_tree, right : sp_tree}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-spseries.junction"></a>`junction` | `node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-spseries.left"></a>`left` | `sp_tree` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-spseries.right"></a>`right` | `sp_tree` |  |
| <a name="con-spparallel"></a>`SpParallel` | `{u : node_id, v : node_id, branches : sp_tree list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-spparallel.u"></a>`u` | `node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-spparallel.v"></a>`v` | `node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-spparallel.branches"></a>`branches` | `sp_tree list` |  |
| <a name="con-sppendant"></a>`SpPendant` | `{leaf : node_id, attach : node_id, edge : sp_tree, rest : sp_tree}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sppendant.leaf"></a>`leaf` | `node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sppendant.attach"></a>`attach` | `node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sppendant.edge"></a>`edge` | `sp_tree` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sppendant.rest"></a>`rest` | `sp_tree` |  |
| <a name="con-spcomponent"></a>`SpComponent` | `sp_tree list` |  |

### <a name="type-sp_result"></a>`sp_result`

```sml
datatype sp_result =
    SeriesParallel of sp_tree
  | NotSeriesParallel
```

Result of generalized series-parallel recognition and SP-tree decomposition.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-seriesparallel"></a>`SeriesParallel` | `sp_tree` |  |
| <a name="con-notseriesparallel"></a>`NotSeriesParallel` |  |  |

### <a name="type-chordal_result"></a>`chordal_result`

```sml
type chordal_result = {
  isChordal : bool,
  peo : node_id list option,
  nonChordalWitness : (node_id * node_id * node_id) option
}
```

Result of chordal graph recognition and perfect elimination ordering.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chordal_result.ischordal"></a>`isChordal` | `bool` |  |
| <a name="fld-chordal_result.peo"></a>`peo` | `node_id list option` |  |
| <a name="fld-chordal_result.nonchordalwitness"></a>`nonChordalWitness` | `(node_id * node_id * node_id) option` |  |

### <a name="type-vertex_coloring"></a>`vertex_coloring`

```sml
type vertex_coloring = {
  numColors : int,
  colors : int vector
}
```

Vertex coloring assigning non-negative color indices to active vertices (`~1` if filtered).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vertex_coloring.numcolors"></a>`numColors` | `int` |  |
| <a name="fld-vertex_coloring.colors"></a>`colors` | `int vector` |  |

### <a name="type-edge_coloring"></a>`edge_coloring`

```sml
type edge_coloring = {
  numColors : int,
  edgeColors : int vector
}
```

Proper edge coloring assigning non-negative color indices to active edges (`~1` if filtered).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_coloring.numcolors"></a>`numColors` | `int` |  |
| <a name="fld-edge_coloring.edgecolors"></a>`edgeColors` | `int vector` |  |

### <a name="type-cycle"></a>`cycle`

```sml
type cycle = {
  nodes : node_id list,
  edges : edge_id list
}
```

Canonical simple cycle with `length nodes = length edges >= 3`.

Rotated to start at its smallest [`node_id`](#type-node_id) oriented toward its smaller
adjacent neighbor, with `edges[k]` connecting `nodes[k]` and
`nodes[(k + 1) mod length nodes]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cycle.nodes"></a>`nodes` | `node_id list` |  |
| <a name="fld-cycle.edges"></a>`edges` | `edge_id list` |  |

### <a name="val-seriesparallel"></a>`seriesParallel`

```sml
val seriesParallel : GraphCsr.view -> sp_result
```

`seriesParallel vw` tests if `vw` is series-parallel (K4-minor-free) and builds an SP-tree.

**Example** `case seriesParallel (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (3, 0), (0, 2)]})) of SeriesParallel _ => true | NotSeriesParallel => false`

### <a name="val-twoterminalseriesparallel"></a>`twoTerminalSeriesParallel`

```sml
val twoTerminalSeriesParallel : GraphCsr.view * node_id * node_id -> sp_tree option
```

`twoTerminalSeriesParallel (vw, s, t)` tests strict two-terminal SP structure between `s` and `t`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `s` or `t` is out of range or filtered out.

**Example** `Option.isSome (twoTerminalSeriesParallel (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 3), (0, 2), (2, 3)]}), 0, 3))`

### <a name="val-lexbfs"></a>`lexBfs`

```sml
val lexBfs : GraphCsr.view -> node_id list
```

`lexBfs vw` computes a lexicographic breadth-first search vertex ordering in O(V + E) time.

**Example** `length (lexBfs (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]}))) = 3`

### <a name="val-mcsorder"></a>`mcsOrder`

```sml
val mcsOrder : GraphCsr.view -> node_id list
```

`mcsOrder vw` computes a maximum cardinality search vertex ordering in O(V + E) time.

### <a name="val-chordalpeq"></a>`chordalPeq`

```sml
val chordalPeq : GraphCsr.view -> chordal_result
```

`chordalPeq vw` recognizes chordality via MCS and returns a perfect elimination ordering or witness.

**Example** `not (#isChordal (chordalPeq (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (3, 0)]}))))`

### <a name="val-dsaturcolor"></a>`dsaturColor`

```sml
val dsaturColor : GraphCsr.view -> vertex_coloring
```

`dsaturColor vw` computes a greedy vertex coloring using Brelaz's DSATUR heuristic.

**Example** `#numColors (dsaturColor (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (3, 0)]}))) = 2`

### <a name="val-welshpowellcolor"></a>`welshPowellColor`

```sml
val welshPowellColor : GraphCsr.view -> vertex_coloring
```

`welshPowellColor vw` computes a greedy vertex coloring by descending vertex degree.

### <a name="val-vizingedgecolor"></a>`vizingEdgeColor`

```sml
val vizingEdgeColor : GraphCsr.view -> edge_coloring
```

`vizingEdgeColor vw` computes a proper edge coloring with at most `Delta + 1` colors via Misra-Gries.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `vw` has self-loops or parallel edges.

**Example** `#numColors (vizingEdgeColor (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]}))) = 3`

### <a name="val-maximalcliques"></a>`maximalCliques`

```sml
val maximalCliques : GraphCsr.view -> node_id list list
```

`maximalCliques vw` enumerates all maximal cliques iteratively via Tomita Bron-Kerbosch and degeneracy ordering.

**Example** `length (maximalCliques (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (2, 3)]}))) = 2`

### <a name="val-approxvertexcover"></a>`approxVertexCover`

```sml
val approxVertexCover : GraphCsr.view -> node_id list
```

`approxVertexCover vw` returns a sorted 2-approximate vertex cover via maximal matching.

**Example** `length (approxVertexCover (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3)]}))) <= 4`

### <a name="val-greedyindependentset"></a>`greedyIndependentSet`

```sml
val greedyIndependentSet : GraphCsr.view -> node_id list
```

`greedyIndependentSet vw` returns a sorted maximal independent set via minimum-degree greedy selection.

**Example** `length (greedyIndependentSet (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3)]}))) >= 2`

### <a name="val-minimumcyclebasis"></a>`minimumCycleBasis`

```sml
val minimumCycleBasis : GraphCsr.view -> {cycles : cycle list, rank : int}
```

`minimumCycleBasis vw` computes an exact GF(2) minimum-weight cycle basis of `vw`.

Projects `vw` onto its active simple undirected graph (ignoring filtered nodes/edges,
dropping self-loops, and keeping the minimum-weight edge with smallest [`edge_id`](#type-edge_id) among
parallel edges). Returns `rank = |E_simple| - |V_active| + num_components` and `cycles`
sorted by ascending length then lexicographical `nodes` and `edges`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if any active edge has a negative or non-finite weight.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (3, 0), (0, 2)]} val r = minimumCycleBasis (GraphCsr.fullView g) in #rank r = 2 andalso length (#cycles r) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minimumcyclebasis.cycles"></a>`cycles` | `cycle list` |  |
| <a name="fld-minimumcyclebasis.rank"></a>`rank` | `int` |  |

### <a name="val-relevantcycles"></a>`relevantCycles`

```sml
val relevantCycles : GraphCsr.view -> {cycles : cycle list, mcbRank : int}
```

`relevantCycles vw` computes Vismara's exact union of all minimum cycle bases of `vw`.

Projects `vw` onto its active simple undirected graph as in [`minimumCycleBasis`](#val-minimumcyclebasis) and returns
every simple cycle not expressible as a GF(2) sum of strictly shorter cycles, together
with the MCB cyclomatic number `mcbRank`. Cycles are canonicalized and sorted by ascending
length then lexicographical `nodes` and `edges`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if any active edge has a negative or non-finite weight.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (0, 3), (1, 3), (2, 3)]} val r = relevantCycles (GraphCsr.fullView g) in #mcbRank r = 3 andalso length (#cycles r) = 4 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-relevantcycles.cycles"></a>`cycles` | `cycle list` |  |
| <a name="fld-relevantcycles.mcbrank"></a>`mcbRank` | `int` |  |

---

<sub>Generated by runedoc from lib/graph/graph\_struct\_sig.sml; do not edit.</sub>
