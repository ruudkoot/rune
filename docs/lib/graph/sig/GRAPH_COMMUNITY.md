# signature GRAPH_COMMUNITY

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_COMMUNITY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_community\_sig.sml](../../../../lib/graph/graph_community_sig.sml) |

## Synopsis

```sml
signature GRAPH_COMMUNITY
structure GraphCommunity :> GRAPH_COMMUNITY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphCommunity`](../str/GraphCommunity.md) | Community detection, spectral clustering, k-core/k-truss, triangles, structural cohesion, link prediction, and multilevel coarsening. | [lib/graph/graph\_community.sml](../../../../lib/graph/graph_community.sml) |

Community detection, spectral clustering, k-core/k-truss, triangles,
structural cohesion, link prediction, and multilevel coarsening.

## Interface

<pre>
signature GRAPH_COMMUNITY =
sig
  type <a href="#type-node_id">node_id</a> = GraphCsr.node_id
  type <a href="#type-edge_id">edge_id</a> = GraphCsr.edge_id
  type <a href="#type-community_options">community_options</a> = {
    <a href="#fld-community_options.resolution">resolution</a> : real,
    <a href="#fld-community_options.maxlevels">maxLevels</a> : int,
    <a href="#fld-community_options.maxiter">maxIter</a> : int,
    <a href="#fld-community_options.seed">seed</a> : Word64.word,
    <a href="#fld-community_options.weighted">weighted</a> : bool
  }
  type <a href="#type-leiden_options">leiden_options</a> = {
    <a href="#fld-leiden_options.resolution">resolution</a> : real,
    <a href="#fld-leiden_options.theta">theta</a> : real,
    <a href="#fld-leiden_options.maxlevels">maxLevels</a> : int,
    <a href="#fld-leiden_options.maxiter">maxIter</a> : int,
    <a href="#fld-leiden_options.seed">seed</a> : Word64.word,
    <a href="#fld-leiden_options.weighted">weighted</a> : bool
  }
  type <a href="#type-partition_result">partition_result</a> = {
    <a href="#fld-partition_result.communityof">communityOf</a> : int vector,
    <a href="#fld-partition_result.communities">communities</a> : node_id list vector,
    <a href="#fld-partition_result.count">count</a> : int,
    <a href="#fld-partition_result.modularity">modularity</a> : real,
    <a href="#fld-partition_result.hierarchy">hierarchy</a> : GraphHierarchy.t
  }
  datatype <a href="#type-link_metric">link_metric</a> =
      <a href="#con-commonneighbors">CommonNeighbors</a>
    | <a href="#con-jaccard">Jaccard</a>
    | <a href="#con-adamicadar">AdamicAdar</a>
    | <a href="#con-resourceallocation">ResourceAllocation</a>
    | <a href="#con-preferentialattachment">PreferentialAttachment</a>
    | <a href="#con-simrank">SimRank</a> of {<a href="#fld-simrank.decay">decay</a> : real, <a href="#fld-simrank.maxiter">maxIter</a> : int, <a href="#fld-simrank.tol">tol</a> : real}
  datatype <a href="#type-coarsen_strategy">coarsen_strategy</a> =
      <a href="#con-heavyedgematching">HeavyEdgeMatching</a>
    | <a href="#con-walshawhu">WalshawHu</a>
    | <a href="#con-algebraicdistance">AlgebraicDistance</a> of {<a href="#fld-algebraicdistance.rounds">rounds</a> : int, <a href="#fld-algebraicdistance.omega">omega</a> : real, <a href="#fld-algebraicdistance.seed">seed</a> : Word64.word}
  type <a href="#type-coarsen_options">coarsen_options</a> = {
    <a href="#fld-coarsen_options.strategy">strategy</a> : coarsen_strategy,
    <a href="#fld-coarsen_options.targetnodes">targetNodes</a> : int,
    <a href="#fld-coarsen_options.maxlevels">maxLevels</a> : int,
    <a href="#fld-coarsen_options.minratio">minRatio</a> : real,
    <a href="#fld-coarsen_options.weighted">weighted</a> : bool
  }
  val <a href="#val-defaultcommunity">defaultCommunity</a> : community_options
  val <a href="#val-defaultleiden">defaultLeiden</a> : leiden_options
  val <a href="#val-defaultcoarsen">defaultCoarsen</a> : coarsen_options
  val <a href="#val-louvain">louvain</a> : community_options -&gt; GraphCsr.view -&gt; partition_result
  val <a href="#val-leiden">leiden</a> : leiden_options -&gt; GraphCsr.view -&gt; partition_result
  val <a href="#val-labelpropagation">labelPropagation</a> : {<a href="#fld-labelpropagation.maxiter">maxIter</a> : int, <a href="#fld-labelpropagation.seed">seed</a> : Word64.word, <a href="#fld-labelpropagation.weighted">weighted</a> : bool} -&gt; GraphCsr.view -&gt; partition_result
  val <a href="#val-girvannewman">girvanNewman</a> : {<a href="#fld-girvannewman.k">k</a> : int option, <a href="#fld-girvannewman.weighted">weighted</a> : bool} -&gt; GraphCsr.view -&gt; {
    best : partition_result,
    dendrogram : GraphHierarchy.t,
    levels : {count : int, modularity : real, communityOf : int vector} list
  }
  val <a href="#val-spectralbipartition">spectralBipartition</a> : {
    <a href="#fld-spectralbipartition.normalized">normalized</a> : bool,
    <a href="#fld-spectralbipartition.tol">tol</a> : real,
    <a href="#fld-spectralbipartition.maxiter">maxIter</a> : int,
    <a href="#fld-spectralbipartition.seed">seed</a> : Word64.word,
    <a href="#fld-spectralbipartition.weighted">weighted</a> : bool
  } -&gt; GraphCsr.view -&gt; partition_result
  val <a href="#val-spectralkway">spectralKWay</a> : {
    <a href="#fld-spectralkway.k">k</a> : int,
    <a href="#fld-spectralkway.normalized">normalized</a> : bool,
    <a href="#fld-spectralkway.tol">tol</a> : real,
    <a href="#fld-spectralkway.maxiter">maxIter</a> : int,
    <a href="#fld-spectralkway.seed">seed</a> : Word64.word,
    <a href="#fld-spectralkway.weighted">weighted</a> : bool
  } -&gt; GraphCsr.view -&gt; partition_result
  val <a href="#val-kcore">kCore</a> : GraphCsr.view -&gt; {
    <a href="#fld-kcore.coreness">coreness</a> : int vector,
    <a href="#fld-kcore.maxcore">maxCore</a> : int,
    <a href="#fld-kcore.shells">shells</a> : node_id list vector
  }
  val <a href="#val-ktruss">kTruss</a> : GraphCsr.view -&gt; {
    <a href="#fld-ktruss.edgetruss">edgeTruss</a> : int vector,
    <a href="#fld-ktruss.nodetruss">nodeTruss</a> : int vector,
    <a href="#fld-ktruss.maxtruss">maxTruss</a> : int
  }
  val <a href="#val-triangles">triangles</a> : GraphCsr.view -&gt; {<a href="#fld-triangles.total">total</a> : int, <a href="#fld-triangles.pernode">perNode</a> : int vector}
  val <a href="#val-clusteringcoeff">clusteringCoeff</a> : GraphCsr.view -&gt; {
    <a href="#fld-clusteringcoeff.localcoeff">localCoeff</a> : real vector,
    <a href="#fld-clusteringcoeff.average">average</a> : real,
    <a href="#fld-clusteringcoeff.transitivity">transitivity</a> : real
  }
  val <a href="#val-assortativity">assortativity</a> : {<a href="#fld-assortativity.weighted">weighted</a> : bool} -&gt; GraphCsr.view -&gt; real
  val <a href="#val-reciprocity">reciprocity</a> : GraphCsr.view -&gt; real
  val <a href="#val-richclub">richClub</a> : GraphCsr.view -&gt; (int * real) list
  val <a href="#val-modularity">modularity</a> : {<a href="#fld-modularity.resolution">resolution</a> : real, <a href="#fld-modularity.weighted">weighted</a> : bool} -&gt; GraphCsr.view * int vector -&gt; real
  val <a href="#val-nmi">nmi</a> : int vector * int vector -&gt; real
  val <a href="#val-ari">ari</a> : int vector * int vector -&gt; real
  val <a href="#val-linkprediction">linkPrediction</a> : link_metric -&gt; GraphCsr.view * (node_id * node_id) list -&gt; real list
  val <a href="#val-coarsen">coarsen</a> : coarsen_options -&gt; GraphCsr.view -&gt; GraphHierarchy.t * GraphCsr.t list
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

### <a name="type-community_options"></a>`community_options`

```sml
type community_options = {
  resolution : real,
  maxLevels : int,
  maxIter : int,
  seed : Word64.word,
  weighted : bool
}
```

Configuration for Louvain modularity optimization ([`louvain`](#val-louvain)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-community_options.resolution"></a>`resolution` | `real` | Modularity resolution parameter `gamma > 0.0`, default `1.0`. |
| <a name="fld-community_options.maxlevels"></a>`maxLevels` | `int` | Maximum number of coarsening aggregation levels. |
| <a name="fld-community_options.maxiter"></a>`maxIter` | `int` | Maximum local-moving sweeps per level. |
| <a name="fld-community_options.seed"></a>`seed` | `Word64.word` | Deterministic PRNG seed for vertex visit order. |
| <a name="fld-community_options.weighted"></a>`weighted` | `bool` | Whether to weight modularity by edge weights. |

### <a name="type-leiden_options"></a>`leiden_options`

```sml
type leiden_options = {
  resolution : real,
  theta : real,
  maxLevels : int,
  maxIter : int,
  seed : Word64.word,
  weighted : bool
}
```

Configuration for Leiden community detection ([`leiden`](#val-leiden)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-leiden_options.resolution"></a>`resolution` | `real` | Modularity resolution parameter `gamma > 0.0`, default `1.0`. |
| <a name="fld-leiden_options.theta"></a>`theta` | `real` | Refinement randomness parameter `theta > 0.0`, default `0.01`. |
| <a name="fld-leiden_options.maxlevels"></a>`maxLevels` | `int` | Maximum number of coarsening aggregation levels. |
| <a name="fld-leiden_options.maxiter"></a>`maxIter` | `int` | Maximum local-moving sweeps per level. |
| <a name="fld-leiden_options.seed"></a>`seed` | `Word64.word` | Deterministic PRNG seed for vertex order and refinement sampling. |
| <a name="fld-leiden_options.weighted"></a>`weighted` | `bool` | Whether to weight modularity by edge weights. |

### <a name="type-partition_result"></a>`partition_result`

```sml
type partition_result = {
  communityOf : int vector,
  communities : node_id list vector,
  count : int,
  modularity : real,
  hierarchy : GraphHierarchy.t
}
```

Vertex community partition with modularity score and coarsening hierarchy.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partition_result.communityof"></a>`communityOf` | `int vector` | Community index `0 .. count - 1` per node (`~1` if filtered). |
| <a name="fld-partition_result.communities"></a>`communities` | `node_id list vector` | Sorted vertex lists per community. |
| <a name="fld-partition_result.count"></a>`count` | `int` | Number of non-empty communities. |
| <a name="fld-partition_result.modularity"></a>`modularity` | `real` | Newman-Girvan modularity `Q` of the partition. |
| <a name="fld-partition_result.hierarchy"></a>`hierarchy` | `GraphHierarchy.t` | Multilevel cluster hierarchy of the communities. |

### <a name="type-link_metric"></a>`link_metric`

```sml
datatype link_metric =
    CommonNeighbors
  | Jaccard
  | AdamicAdar
  | ResourceAllocation
  | PreferentialAttachment
  | SimRank of {decay : real, maxIter : int, tol : real}
```

Similarity metric for pairwise link prediction ([`linkPrediction`](#val-linkprediction)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-commonneighbors"></a>`CommonNeighbors` |  | Number of shared undirected neighbors `\|N(u) intersect N(v)\|`. |
| <a name="con-jaccard"></a>`Jaccard` |  | Jaccard coefficient `\|N(u) intersect N(v)\| / \|N(u) union N(v)\|`. |
| <a name="con-adamicadar"></a>`AdamicAdar` |  | Sum of `1 / ln(deg(w))` over shared neighbors `w`. |
| <a name="con-resourceallocation"></a>`ResourceAllocation` |  | Sum of `1 / deg(w)` over shared neighbors `w`. |
| <a name="con-preferentialattachment"></a>`PreferentialAttachment` |  | Product of degrees `deg(u) * deg(v)`. |
| <a name="con-simrank"></a>`SimRank` | `{decay : real, maxIter : int, tol : real}` | Structural SimRank similarity. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-simrank.decay"></a>`decay` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-simrank.maxiter"></a>`maxIter` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-simrank.tol"></a>`tol` | `real` |  |

### <a name="type-coarsen_strategy"></a>`coarsen_strategy`

```sml
datatype coarsen_strategy =
    HeavyEdgeMatching
  | WalshawHu
  | AlgebraicDistance of {rounds : int, omega : real, seed : Word64.word}
```

Matching or relaxation strategy for multilevel graph coarsening ([`coarsen`](#val-coarsen)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-heavyedgematching"></a>`HeavyEdgeMatching` |  | Match each vertex with its heaviest unmatched neighbor. |
| <a name="con-walshawhu"></a>`WalshawHu` |  | Size-balanced heavy-edge matching (Walshaw / Yifan Hu). |
| <a name="con-algebraicdistance"></a>`AlgebraicDistance` | `{rounds : int, omega : real, seed : Word64.word}` | Relaxation coupling matching. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-algebraicdistance.rounds"></a>`rounds` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-algebraicdistance.omega"></a>`omega` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-algebraicdistance.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-coarsen_options"></a>`coarsen_options`

```sml
type coarsen_options = {
  strategy : coarsen_strategy,
  targetNodes : int,
  maxLevels : int,
  minRatio : real,
  weighted : bool
}
```

Configuration for multilevel graph coarsening ([`coarsen`](#val-coarsen)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coarsen_options.strategy"></a>`strategy` | `coarsen_strategy` | Matching or relaxation coarsening strategy. |
| <a name="fld-coarsen_options.targetnodes"></a>`targetNodes` | `int` | Stop coarsening once coarse graph reaches `<= targetNodes`. |
| <a name="fld-coarsen_options.maxlevels"></a>`maxLevels` | `int` | Maximum number of coarsening levels to produce. |
| <a name="fld-coarsen_options.minratio"></a>`minRatio` | `real` | Stop if `coarseCount / fineCount > minRatio` (in `(0, 1]`). |
| <a name="fld-coarsen_options.weighted"></a>`weighted` | `bool` | Whether to propagate and sum edge weights across levels. |

### <a name="val-defaultcommunity"></a>`defaultCommunity`

```sml
val defaultCommunity : community_options
```

Default Louvain options (`resolution = 1.0`, `maxLevels = 32`, `maxIter = 50`).

### <a name="val-defaultleiden"></a>`defaultLeiden`

```sml
val defaultLeiden : leiden_options
```

Default Leiden options (`resolution = 1.0`, `theta = 0.01`, `maxLevels = 32`).

### <a name="val-defaultcoarsen"></a>`defaultCoarsen`

```sml
val defaultCoarsen : coarsen_options
```

Default multilevel coarsening options ([`HeavyEdgeMatching`](#con-heavyedgematching), `targetNodes = 50`).

### <a name="val-louvain"></a>`louvain`

```sml
val louvain : community_options -> GraphCsr.view -> partition_result
```

`louvain opts vw` detects communities via Blondel et al.'s multilevel Louvain modularity optimization.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid options or negative weights.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (0, 2), (3, 4), (4, 5), (3, 5), (2, 3)]} val r = louvain defaultCommunity (GraphCsr.fullView g) in #count r = 2 andalso Vector.sub (#communityOf r, 0) = Vector.sub (#communityOf r, 1) andalso Vector.sub (#communityOf r, 0) <> Vector.sub (#communityOf r, 3) end`

### <a name="val-leiden"></a>`leiden`

```sml
val leiden : leiden_options -> GraphCsr.view -> partition_result
```

`leiden opts vw` detects strictly connected communities via Traag-Waltman-van Eck Leiden refinement.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid options or negative weights.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (0, 2), (3, 4), (4, 5), (3, 5), (2, 3)]} val r = leiden defaultLeiden (GraphCsr.fullView g) in #count r = 2 andalso #modularity r > 0.3 end`

### <a name="val-labelpropagation"></a>`labelPropagation`

```sml
val labelPropagation : {maxIter : int, seed : Word64.word, weighted : bool} -> GraphCsr.view -> partition_result
```

`labelPropagation opts vw` detects communities via asynchronous randomized label propagation.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on negative `maxIter` or negative weights.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (2, 3)]} val r = labelPropagation {maxIter = 20, seed = 0w1, weighted = false} (GraphCsr.fullView g) in #count r = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-labelpropagation.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-labelpropagation.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-labelpropagation.weighted"></a>`weighted` | `bool` |  |

### <a name="val-girvannewman"></a>`girvanNewman`

```sml
val girvanNewman : {k : int option, weighted : bool} -> GraphCsr.view -> {
  best : partition_result,
  dendrogram : GraphHierarchy.t,
  levels : {count : int, modularity : real, communityOf : int vector} list
}
```

`girvanNewman {k, weighted} vw` computes hierarchical community splits by iteratively removing maximum-betweenness edges.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid `k` or non-positive weights when `weighted` is true.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (0, 2), (3, 4), (4, 5), (3, 5), (2, 3)]} val r = girvanNewman {k = SOME 2, weighted = false} (GraphCsr.fullView g) in #count (#best r) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-girvannewman.k"></a>`k` | `int option` |  |
| <a name="fld-girvannewman.weighted"></a>`weighted` | `bool` |  |

### <a name="val-spectralbipartition"></a>`spectralBipartition`

```sml
val spectralBipartition : {
  normalized : bool,
  tol : real,
  maxIter : int,
  seed : Word64.word,
  weighted : bool
} -> GraphCsr.view -> partition_result
```

`spectralBipartition opts vw` partitions `vw` into two communities via the Laplacian Fiedler vector and [`SparseEigen.eigsh`](../../sparse/sig/SPARSE_EIGEN.md#val-eigsh).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid options or negative weights.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (0, 2), (3, 4), (4, 5), (3, 5), (2, 3)]} val r = spectralBipartition {normalized = true, tol = 1.0e~10, maxIter = 500, seed = 0w1, weighted = false} (GraphCsr.fullView g) in #count r = 2 andalso Vector.sub (#communityOf r, 0) <> Vector.sub (#communityOf r, 3) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectralbipartition.normalized"></a>`normalized` | `bool` |  |
| <a name="fld-spectralbipartition.tol"></a>`tol` | `real` |  |
| <a name="fld-spectralbipartition.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-spectralbipartition.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-spectralbipartition.weighted"></a>`weighted` | `bool` |  |

### <a name="val-spectralkway"></a>`spectralKWay`

```sml
val spectralKWay : {
  k : int,
  normalized : bool,
  tol : real,
  maxIter : int,
  seed : Word64.word,
  weighted : bool
} -> GraphCsr.view -> partition_result
```

`spectralKWay opts vw` partitions `vw` into `k` communities via Laplacian eigenvectors and k-means clustering.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on `k <= 0`, invalid tolerances, or negative weights.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (0, 2), (3, 4), (4, 5), (3, 5)]} val r = spectralKWay {k = 2, normalized = true, tol = 1.0e~10, maxIter = 500, seed = 0w1, weighted = false} (GraphCsr.fullView g) in #count r = 2 andalso Vector.sub (#communityOf r, 0) = Vector.sub (#communityOf r, 1) andalso Vector.sub (#communityOf r, 0) <> Vector.sub (#communityOf r, 3) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectralkway.k"></a>`k` | `int` |  |
| <a name="fld-spectralkway.normalized"></a>`normalized` | `bool` |  |
| <a name="fld-spectralkway.tol"></a>`tol` | `real` |  |
| <a name="fld-spectralkway.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-spectralkway.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-spectralkway.weighted"></a>`weighted` | `bool` |  |

### <a name="val-kcore"></a>`kCore`

```sml
val kCore : GraphCsr.view -> {
  coreness : int vector,
  maxCore : int,
  shells : node_id list vector
}
```

`kCore vw` computes the O(V + E) Batagelj-Zaversnik core decomposition and shell lists.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (2, 3)]} val r = kCore (GraphCsr.fullView g) in #maxCore r = 2 andalso Vector.sub (#coreness r, 3) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kcore.coreness"></a>`coreness` | `int vector` |  |
| <a name="fld-kcore.maxcore"></a>`maxCore` | `int` |  |
| <a name="fld-kcore.shells"></a>`shells` | `node_id list vector` |  |

### <a name="val-ktruss"></a>`kTruss`

```sml
val kTruss : GraphCsr.view -> {
  edgeTruss : int vector,
  nodeTruss : int vector,
  maxTruss : int
}
```

`kTruss vw` computes the trussness number for every simple edge and vertex (`0` for loops or filtered edges).

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (0, 3), (1, 3), (2, 3)]} val r = kTruss (GraphCsr.fullView g) in #maxTruss r = 4 andalso Vector.sub (#edgeTruss r, 0) = 4 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ktruss.edgetruss"></a>`edgeTruss` | `int vector` |  |
| <a name="fld-ktruss.nodetruss"></a>`nodeTruss` | `int vector` |  |
| <a name="fld-ktruss.maxtruss"></a>`maxTruss` | `int` |  |

### <a name="val-triangles"></a>`triangles`

```sml
val triangles : GraphCsr.view -> {total : int, perNode : int vector}
```

`triangles vw` counts total and per-vertex triangles using Chiba-Nishizeki orientation.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]} val r = triangles (GraphCsr.fullView g) in #total r = 1 andalso Vector.sub (#perNode r, 0) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-triangles.total"></a>`total` | `int` |  |
| <a name="fld-triangles.pernode"></a>`perNode` | `int vector` |  |

### <a name="val-clusteringcoeff"></a>`clusteringCoeff`

```sml
val clusteringCoeff : GraphCsr.view -> {
  localCoeff : real vector,
  average : real,
  transitivity : real
}
```

`clusteringCoeff vw` computes local clustering coefficients, average local clustering, and global transitivity.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]} val r = clusteringCoeff (GraphCsr.fullView g) in Real.== (#transitivity r, 1.0) andalso Real.== (#average r, 1.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clusteringcoeff.localcoeff"></a>`localCoeff` | `real vector` |  |
| <a name="fld-clusteringcoeff.average"></a>`average` | `real` |  |
| <a name="fld-clusteringcoeff.transitivity"></a>`transitivity` | `real` |  |

### <a name="val-assortativity"></a>`assortativity`

```sml
val assortativity : {weighted : bool} -> GraphCsr.view -> real
```

`assortativity {weighted} vw` computes Newman's degree assortativity correlation coefficient across visible edges.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `weighted` is true and any visible weight is `< 0.0`.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (0, 2), (0, 3)]} in assortativity {weighted = false} (GraphCsr.fullView g) <= 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-assortativity.weighted"></a>`weighted` | `bool` |  |

### <a name="val-reciprocity"></a>`reciprocity`

```sml
val reciprocity : GraphCsr.view -> real
```

`reciprocity vw` computes the fraction of directed non-loop edges whose reverse directed edge also exists.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 2, edges = [(0, 1), (1, 0)]} in Real.== (reciprocity (GraphCsr.fullView g), 1.0) end`

### <a name="val-richclub"></a>`richClub`

```sml
val richClub : GraphCsr.view -> (int * real) list
```

`richClub vw` computes the rich-club coefficient `(k, phi(k))` for each degree threshold `k` with `N_{>k} >= 2`.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (1, 2), (2, 0), (0, 3), (1, 3), (2, 3), (3, 4)]} in case richClub (GraphCsr.fullView g) of [(1, phi)] => Real.== (phi, 1.0) | _ => false end`

### <a name="val-modularity"></a>`modularity`

```sml
val modularity : {resolution : real, weighted : bool} -> GraphCsr.view * int vector -> real
```

`modularity {resolution, weighted} (vw, communityOf)` computes modularity `Q` for the vertex partition `communityOf`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on length mismatch, negative resolution, or negative weights.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (2, 3)]} in Real.== (modularity {resolution = 1.0, weighted = false} (GraphCsr.fullView g, Vector.fromList [0, 0, 1, 1]), 0.5) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-modularity.resolution"></a>`resolution` | `real` |  |
| <a name="fld-modularity.weighted"></a>`weighted` | `bool` |  |

### <a name="val-nmi"></a>`nmi`

```sml
val nmi : int vector * int vector -> real
```

`nmi (a, b)` computes Normalized Mutual Information in `[0, 1]` between two clusterings (`~1` entries ignored).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `Vector.length a <> Vector.length b`.

**Example** `Real.== (nmi (Vector.fromList [0, 0, 1, 1], Vector.fromList [2, 2, 5, 5]), 1.0)`

### <a name="val-ari"></a>`ari`

```sml
val ari : int vector * int vector -> real
```

`ari (a, b)` computes the Hubert-Arabie Adjusted Rand Index between two clusterings (`~1` entries ignored).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `Vector.length a <> Vector.length b`.

**Example** `Real.== (ari (Vector.fromList [0, 0, 1, 1], Vector.fromList [1, 1, 0, 0]), 1.0)`

### <a name="val-linkprediction"></a>`linkPrediction`

```sml
val linkPrediction : link_metric -> GraphCsr.view * (node_id * node_id) list -> real list
```

`linkPrediction metric (vw, pairs)` evaluates similarity scores for each queried vertex pair `(u, v)`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` on out-of-range pairs or `InvalidArgument` on invalid [`SimRank`](#con-simrank) options.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} in case linkPrediction CommonNeighbors (GraphCsr.fullView g, [(0, 2)]) of [x] => Real.== (x, 1.0) | _ => false end`

### <a name="val-coarsen"></a>`coarsen`

```sml
val coarsen : coarsen_options -> GraphCsr.view -> GraphHierarchy.t * GraphCsr.t list
```

`coarsen opts vw` constructs a multilevel coarsening hierarchy and sequence of CSR graphs from finest to coarsest.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid options or negative edge weights.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5)]} val (h, levels) = coarsen {strategy = HeavyEdgeMatching, targetNodes = 2, maxLevels = 5, minRatio = 0.9, weighted = false} (GraphCsr.fullView g) in length levels >= 2 andalso GraphHierarchy.nodeCount h = 6 end`

---

<sub>Generated by runedoc from lib/graph/graph\_community\_sig.sml; do not edit.</sub>
