# signature GRAPH_CENTRALITY

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_CENTRALITY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_centrality\_sig.sml](../../../../lib/graph/graph_centrality_sig.sml) |

## Synopsis

```sml
signature GRAPH_CENTRALITY
structure GraphCentrality :> GRAPH_CENTRALITY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphCentrality`](../str/GraphCentrality.md) | Degree, PageRank, HITS, eigenvector, Katz, exact Brandes, adaptive Kadabra betweenness, closeness, harmonic, eccentricity, and coreness centralities. | [lib/graph/graph\_centrality.sml](../../../../lib/graph/graph_centrality.sml) |

Degree, PageRank, HITS, eigenvector, Katz, exact Brandes, adaptive Kadabra
betweenness, closeness, harmonic, eccentricity, and coreness centralities.

## Interface

<pre>
signature GRAPH_CENTRALITY =
sig
  type <a href="#type-node_id">node_id</a> = GraphCsr.node_id
  type <a href="#type-edge_id">edge_id</a> = GraphCsr.edge_id
  datatype <a href="#type-degree_mode">degree_mode</a> =
      <a href="#con-indegree">InDegree</a>
    | <a href="#con-outdegree">OutDegree</a>
    | <a href="#con-totaldegree">TotalDegree</a>
  type <a href="#type-pagerank_options">pagerank_options</a> = {
    <a href="#fld-pagerank_options.damping">damping</a> : real,
    <a href="#fld-pagerank_options.tol">tol</a> : real,
    <a href="#fld-pagerank_options.maxiter">maxIter</a> : int,
    <a href="#fld-pagerank_options.teleport">teleport</a> : real vector option,
    <a href="#fld-pagerank_options.weighted">weighted</a> : bool
  }
  type <a href="#type-eigen_options">eigen_options</a> = {
    <a href="#fld-eigen_options.tol">tol</a> : real,
    <a href="#fld-eigen_options.maxiter">maxIter</a> : int,
    <a href="#fld-eigen_options.seed">seed</a> : Word64.word
  }
  type <a href="#type-katz_options">katz_options</a> = {
    <a href="#fld-katz_options.alpha">alpha</a> : real,
    <a href="#fld-katz_options.beta">beta</a> : real vector option,
    <a href="#fld-katz_options.tol">tol</a> : real,
    <a href="#fld-katz_options.maxiter">maxIter</a> : int,
    <a href="#fld-katz_options.normalized">normalized</a> : bool
  }
  type <a href="#type-kadabra_options">kadabra_options</a> = {
    <a href="#fld-kadabra_options.epsilon">epsilon</a> : real,
    <a href="#fld-kadabra_options.delta">delta</a> : real,
    <a href="#fld-kadabra_options.seed">seed</a> : Word64.word,
    <a href="#fld-kadabra_options.normalized">normalized</a> : bool,
    <a href="#fld-kadabra_options.weighted">weighted</a> : bool,
    <a href="#fld-kadabra_options.maxsamples">maxSamples</a> : int option
  }
  type <a href="#type-hits_result">hits_result</a> = {
    <a href="#fld-hits_result.hubs">hubs</a> : real vector,
    <a href="#fld-hits_result.authorities">authorities</a> : real vector,
    <a href="#fld-hits_result.iterations">iterations</a> : int,
    <a href="#fld-hits_result.converged">converged</a> : bool
  }
  type <a href="#type-iterative_result">iterative_result</a> = {
    <a href="#fld-iterative_result.scores">scores</a> : real vector,
    <a href="#fld-iterative_result.iterations">iterations</a> : int,
    <a href="#fld-iterative_result.residual">residual</a> : real,
    <a href="#fld-iterative_result.converged">converged</a> : bool
  }
  type <a href="#type-betweenness_result">betweenness_result</a> = {
    <a href="#fld-betweenness_result.nodes">nodes</a> : real vector,
    <a href="#fld-betweenness_result.edges">edges</a> : real vector
  }
  type <a href="#type-kadabra_result">kadabra_result</a> = {
    <a href="#fld-kadabra_result.scores">scores</a> : real vector,
    <a href="#fld-kadabra_result.samples">samples</a> : int,
    <a href="#fld-kadabra_result.epsilon">epsilon</a> : real,
    <a href="#fld-kadabra_result.delta">delta</a> : real
  }
  val <a href="#val-defaultpagerank">defaultPagerank</a> : pagerank_options
  val <a href="#val-defaulteigen">defaultEigen</a> : eigen_options
  val <a href="#val-defaultkatz">defaultKatz</a> : katz_options
  val <a href="#val-defaultkadabra">defaultKadabra</a> : kadabra_options
  val <a href="#val-degree">degree</a> : degree_mode -&gt; GraphCsr.view -&gt; int vector
  val <a href="#val-weightedstrength">weightedStrength</a> : degree_mode -&gt; GraphCsr.view -&gt; real vector
  val <a href="#val-pagerank">pageRank</a> : pagerank_options -&gt; GraphCsr.view -&gt; iterative_result
  val <a href="#val-hits">hits</a> : eigen_options -&gt; GraphCsr.view -&gt; hits_result
  val <a href="#val-eigenvectorcentrality">eigenvectorCentrality</a> : eigen_options -&gt; GraphCsr.view -&gt; iterative_result
  val <a href="#val-katzcentrality">katzCentrality</a> : katz_options -&gt; GraphCsr.view -&gt; iterative_result
  val <a href="#val-betweennessexact">betweennessExact</a> : {<a href="#fld-betweennessexact.normalized">normalized</a> : bool, <a href="#fld-betweennessexact.weighted">weighted</a> : bool} -&gt; GraphCsr.view -&gt; betweenness_result
  val <a href="#val-betweennesskadabra">betweennessKadabra</a> : kadabra_options -&gt; GraphCsr.view -&gt; kadabra_result
  val <a href="#val-closenessexact">closenessExact</a> : {<a href="#fld-closenessexact.harmonic">harmonic</a> : bool, <a href="#fld-closenessexact.normalized">normalized</a> : bool, <a href="#fld-closenessexact.weighted">weighted</a> : bool} -&gt; GraphCsr.view -&gt; real vector
  val <a href="#val-closenesspivot">closenessPivot</a> : {<a href="#fld-closenesspivot.pivots">pivots</a> : int, <a href="#fld-closenesspivot.seed">seed</a> : Word64.word, <a href="#fld-closenesspivot.normalized">normalized</a> : bool, <a href="#fld-closenesspivot.weighted">weighted</a> : bool} -&gt; GraphCsr.view -&gt; real vector
  val <a href="#val-harmoniccentrality">harmonicCentrality</a> : {<a href="#fld-harmoniccentrality.normalized">normalized</a> : bool, <a href="#fld-harmoniccentrality.weighted">weighted</a> : bool} -&gt; GraphCsr.view -&gt; real vector
  val <a href="#val-eccentricity">eccentricity</a> : {<a href="#fld-eccentricity.weighted">weighted</a> : bool} -&gt; GraphCsr.view -&gt; real vector
  val <a href="#val-coreness">coreness</a> : GraphCsr.view -&gt; int vector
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

### <a name="type-degree_mode"></a>`degree_mode`

```sml
datatype degree_mode =
    InDegree
  | OutDegree
  | TotalDegree
```

Edge direction filter for degree and weighted strength queries.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-indegree"></a>`InDegree` |  | Count or sum incoming visible edges (incident if undirected). |
| <a name="con-outdegree"></a>`OutDegree` |  | Count or sum outgoing visible edges (incident if undirected). |
| <a name="con-totaldegree"></a>`TotalDegree` |  | Count or sum all incident visible edges. |

### <a name="type-pagerank_options"></a>`pagerank_options`

```sml
type pagerank_options = {
  damping : real,
  tol : real,
  maxIter : int,
  teleport : real vector option,
  weighted : bool
}
```

Configuration for PageRank power iteration ([`pageRank`](#val-pagerank)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pagerank_options.damping"></a>`damping` | `real` | Damping factor in `(0, 1)`, typically `0.85`. |
| <a name="fld-pagerank_options.tol"></a>`tol` | `real` | L1 convergence residual tolerance, e.g. `1.0e~10`. |
| <a name="fld-pagerank_options.maxiter"></a>`maxIter` | `int` | Maximum number of power iterations. |
| <a name="fld-pagerank_options.teleport"></a>`teleport` | `real vector option` | Optional personalized teleport preference vector. |
| <a name="fld-pagerank_options.weighted"></a>`weighted` | `bool` | Whether to weight transitions by edge weights. |

### <a name="type-eigen_options"></a>`eigen_options`

```sml
type eigen_options = {
  tol : real,
  maxIter : int,
  seed : Word64.word
}
```

Configuration for HITS and eigenvector centrality ([`hits`](#val-hits), [`eigenvectorCentrality`](#val-eigenvectorcentrality)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eigen_options.tol"></a>`tol` | `real` | Convergence residual tolerance. |
| <a name="fld-eigen_options.maxiter"></a>`maxIter` | `int` | Maximum number of power iterations. |
| <a name="fld-eigen_options.seed"></a>`seed` | `Word64.word` | Deterministic PRNG seed for eigenvector initialization. |

### <a name="type-katz_options"></a>`katz_options`

```sml
type katz_options = {
  alpha : real,
  beta : real vector option,
  tol : real,
  maxIter : int,
  normalized : bool
}
```

Configuration for Katz centrality ([`katzCentrality`](#val-katzcentrality)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-katz_options.alpha"></a>`alpha` | `real` | Attenuation factor multiplying adjacency weights. |
| <a name="fld-katz_options.beta"></a>`beta` | `real vector option` | Optional exogenous centrality vector (defaults to 1.0). |
| <a name="fld-katz_options.tol"></a>`tol` | `real` | Convergence tolerance. |
| <a name="fld-katz_options.maxiter"></a>`maxIter` | `int` | Maximum number of iterations. |
| <a name="fld-katz_options.normalized"></a>`normalized` | `bool` | Whether to L2-normalize the resulting centrality vector. |

### <a name="type-kadabra_options"></a>`kadabra_options`

```sml
type kadabra_options = {
  epsilon : real,
  delta : real,
  seed : Word64.word,
  normalized : bool,
  weighted : bool,
  maxSamples : int option
}
```

Configuration for adaptive Kadabra betweenness ([`betweennessKadabra`](#val-betweennesskadabra)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kadabra_options.epsilon"></a>`epsilon` | `real` | Additive error bound `epsilon > 0.0`. |
| <a name="fld-kadabra_options.delta"></a>`delta` | `real` | Failure probability `0.0 < delta < 1.0`. |
| <a name="fld-kadabra_options.seed"></a>`seed` | `Word64.word` | Deterministic PRNG seed for vertex-pair sampling. |
| <a name="fld-kadabra_options.normalized"></a>`normalized` | `bool` | Whether to normalize scores into `[0, 1]`. |
| <a name="fld-kadabra_options.weighted"></a>`weighted` | `bool` | Whether to use positive edge weights via Dijkstra. |
| <a name="fld-kadabra_options.maxsamples"></a>`maxSamples` | `int option` | Optional hard cap on sampled vertex pairs. |

### <a name="type-hits_result"></a>`hits_result`

```sml
type hits_result = {
  hubs : real vector,
  authorities : real vector,
  iterations : int,
  converged : bool
}
```

Result returned by [`hits`](#val-hits).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hits_result.hubs"></a>`hubs` | `real vector` | L2-normalized hub score per vertex. |
| <a name="fld-hits_result.authorities"></a>`authorities` | `real vector` | L2-normalized authority score per vertex. |
| <a name="fld-hits_result.iterations"></a>`iterations` | `int` | Number of iterations performed. |
| <a name="fld-hits_result.converged"></a>`converged` | `bool` | True iff convergence tolerance was reached. |

### <a name="type-iterative_result"></a>`iterative_result`

```sml
type iterative_result = {
  scores : real vector,
  iterations : int,
  residual : real,
  converged : bool
}
```

Result returned by iterative centrality solvers ([`pageRank`](#val-pagerank), [`eigenvectorCentrality`](#val-eigenvectorcentrality), [`katzCentrality`](#val-katzcentrality)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-iterative_result.scores"></a>`scores` | `real vector` | Centrality score per vertex (`0.0` if filtered out). |
| <a name="fld-iterative_result.iterations"></a>`iterations` | `int` | Number of solver iterations executed. |
| <a name="fld-iterative_result.residual"></a>`residual` | `real` | Final convergence residual norm. |
| <a name="fld-iterative_result.converged"></a>`converged` | `bool` | True iff the solver reached `tol`. |

### <a name="type-betweenness_result"></a>`betweenness_result`

```sml
type betweenness_result = {
  nodes : real vector,
  edges : real vector
}
```

Exact node and edge betweenness centrality scores from [`betweennessExact`](#val-betweennessexact).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-betweenness_result.nodes"></a>`nodes` | `real vector` | Betweenness score per vertex (`0.0` if filtered out). |
| <a name="fld-betweenness_result.edges"></a>`edges` | `real vector` | Betweenness score per edge (`0.0` if filtered out). |

### <a name="type-kadabra_result"></a>`kadabra_result`

```sml
type kadabra_result = {
  scores : real vector,
  samples : int,
  epsilon : real,
  delta : real
}
```

Result returned by [`betweennessKadabra`](#val-betweennesskadabra).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kadabra_result.scores"></a>`scores` | `real vector` | Estimated betweenness score per vertex. |
| <a name="fld-kadabra_result.samples"></a>`samples` | `int` | Total vertex pairs sampled before stopping. |
| <a name="fld-kadabra_result.epsilon"></a>`epsilon` | `real` | Target additive error bound used. |
| <a name="fld-kadabra_result.delta"></a>`delta` | `real` | Target failure probability used. |

### <a name="val-defaultpagerank"></a>`defaultPagerank`

```sml
val defaultPagerank : pagerank_options
```

Default PageRank options (`damping = 0.85`, `tol = 1.0e~10`, `maxIter = 200`).

### <a name="val-defaulteigen"></a>`defaultEigen`

```sml
val defaultEigen : eigen_options
```

Default eigen-centrality options (`tol = 1.0e~10`, `maxIter = 500`, `seed = 0w1`).

### <a name="val-defaultkatz"></a>`defaultKatz`

```sml
val defaultKatz : katz_options
```

Default Katz options (`alpha = 0.1`, `tol = 1.0e~10`, `maxIter = 500`).

### <a name="val-defaultkadabra"></a>`defaultKadabra`

```sml
val defaultKadabra : kadabra_options
```

Default Kadabra adaptive betweenness options (`epsilon = 0.05`, `delta = 0.05`).

### <a name="val-degree"></a>`degree`

```sml
val degree : degree_mode -> GraphCsr.view -> int vector
```

`degree mode vw` returns the vertex degree vector according to `mode`.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (0, 2)]} in Vector.sub (degree OutDegree (GraphCsr.fullView g), 0) = 2 end`

### <a name="val-weightedstrength"></a>`weightedStrength`

```sml
val weightedStrength : degree_mode -> GraphCsr.view -> real vector
```

`weightedStrength mode vw` sums incident visible edge weights per vertex according to `mode`.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = 2, edges = [{src = 0, dst = 1, weight = 3.5, directed = false}]} in Real.== (Vector.sub (weightedStrength TotalDegree (GraphCsr.fullView g), 0), 3.5) end`

### <a name="val-pagerank"></a>`pageRank`

```sml
val pageRank : pagerank_options -> GraphCsr.view -> iterative_result
```

`pageRank opts vw` computes PageRank scores via CSR power iteration.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid options, negative weights, or bad `teleport`.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]} val r = pageRank defaultPagerank (GraphCsr.fullView g) in #converged r andalso Real.abs (Vector.sub (#scores r, 0) - 1.0 / 3.0) < 1.0e~9 end`

### <a name="val-hits"></a>`hits`

```sml
val hits : eigen_options -> GraphCsr.view -> hits_result
```

`hits opts vw` computes Kleinberg hub and authority vectors via [`GraphSparse`](../str/GraphSparse.md) and [`SparseMat`](../../sparse/str/SparseMat.md).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `tol <= 0.0`, `maxIter < 0`, or weights are negative.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (0, 2)]} val r = hits defaultEigen (GraphCsr.fullView g) in #converged r andalso Vector.sub (#hubs r, 0) > Vector.sub (#hubs r, 1) end`

### <a name="val-eigenvectorcentrality"></a>`eigenvectorCentrality`

```sml
val eigenvectorCentrality : eigen_options -> GraphCsr.view -> iterative_result
```

`eigenvectorCentrality opts vw` computes dominant eigenvector centrality via [`GraphSparse`](../str/GraphSparse.md) and [`SparseMat`](../../sparse/str/SparseMat.md).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid options or negative weights.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (0, 2)]} val r = eigenvectorCentrality defaultEigen (GraphCsr.fullView g) in #converged r andalso Real.abs (Vector.sub (#scores r, 0) - Vector.sub (#scores r, 1)) < 1.0e~8 end`

### <a name="val-katzcentrality"></a>`katzCentrality`

```sml
val katzCentrality : katz_options -> GraphCsr.view -> iterative_result
```

`katzCentrality opts vw` computes Katz centrality solving `(I - alpha * A^T) x = beta` via [`SparseKrylov.cg`](../../sparse/sig/SPARSE_KRYLOV.md#val-cg).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if options are invalid or the series diverges.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} val r = katzCentrality defaultKatz (GraphCsr.fullView g) in #converged r andalso Vector.sub (#scores r, 1) > Vector.sub (#scores r, 0) end`

### <a name="val-betweennessexact"></a>`betweennessExact`

```sml
val betweennessExact : {normalized : bool, weighted : bool} -> GraphCsr.view -> betweenness_result
```

`betweennessExact {normalized, weighted} vw` computes exact node and edge betweenness via Brandes' algorithm.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `weighted` is true and any visible weight is `<= 0.0`.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} val r = betweennessExact {normalized = false, weighted = false} (GraphCsr.fullView g) in Real.== (Vector.sub (#nodes r, 1), 1.0) andalso Real.== (Vector.sub (#nodes r, 0), 0.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-betweennessexact.normalized"></a>`normalized` | `bool` |  |
| <a name="fld-betweennessexact.weighted"></a>`weighted` | `bool` |  |

### <a name="val-betweennesskadabra"></a>`betweennessKadabra`

```sml
val betweennessKadabra : kadabra_options -> GraphCsr.view -> kadabra_result
```

`betweennessKadabra opts vw` estimates node betweenness via Kadabra adaptive bidirectional sampling.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `epsilon <= 0.0`, `delta` is outside `(0, 1)`, or weights are `<= 0.0`.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (1, 2), (2, 3), (3, 4)]} val r = betweennessKadabra {epsilon = 0.05, delta = 0.05, seed = 0w7, normalized = true, weighted = false, maxSamples = SOME 200} (GraphCsr.fullView g) in Vector.sub (#scores r, 2) > Vector.sub (#scores r, 0) end`

### <a name="val-closenessexact"></a>`closenessExact`

```sml
val closenessExact : {harmonic : bool, normalized : bool, weighted : bool} -> GraphCsr.view -> real vector
```

`closenessExact {harmonic, normalized, weighted} vw` computes exact closeness or harmonic centrality per vertex.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `weighted` is true and any visible weight is `< 0.0`.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} val v = closenessExact {harmonic = false, normalized = true, weighted = false} (GraphCsr.fullView g) in Real.== (Vector.sub (v, 1), 1.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-closenessexact.harmonic"></a>`harmonic` | `bool` |  |
| <a name="fld-closenessexact.normalized"></a>`normalized` | `bool` |  |
| <a name="fld-closenessexact.weighted"></a>`weighted` | `bool` |  |

### <a name="val-closenesspivot"></a>`closenessPivot`

```sml
val closenessPivot : {pivots : int, seed : Word64.word, normalized : bool, weighted : bool} -> GraphCsr.view -> real vector
```

`closenessPivot {pivots, seed, normalized, weighted} vw` estimates closeness centrality from `pivots` random sources.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `pivots <= 0` or any visible weight is `< 0.0`.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3)]} val v = closenessPivot {pivots = 4, seed = 0w1, normalized = true, weighted = false} (GraphCsr.fullView g) in Vector.sub (v, 1) > Vector.sub (v, 0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-closenesspivot.pivots"></a>`pivots` | `int` |  |
| <a name="fld-closenesspivot.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-closenesspivot.normalized"></a>`normalized` | `bool` |  |
| <a name="fld-closenesspivot.weighted"></a>`weighted` | `bool` |  |

### <a name="val-harmoniccentrality"></a>`harmonicCentrality`

```sml
val harmonicCentrality : {normalized : bool, weighted : bool} -> GraphCsr.view -> real vector
```

`harmonicCentrality {normalized, weighted} vw` computes exact harmonic closeness centrality per vertex.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `weighted` is true and any visible weight is `< 0.0`.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} val v = harmonicCentrality {normalized = true, weighted = false} (GraphCsr.fullView g) in Real.== (Vector.sub (v, 1), 1.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-harmoniccentrality.normalized"></a>`normalized` | `bool` |  |
| <a name="fld-harmoniccentrality.weighted"></a>`weighted` | `bool` |  |

### <a name="val-eccentricity"></a>`eccentricity`

```sml
val eccentricity : {weighted : bool} -> GraphCsr.view -> real vector
```

`eccentricity {weighted} vw` computes per-vertex eccentricity ([`Real.posInf`](../../basis/sig/REAL.md#val-posinf) if disconnected from any active vertex).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `weighted` is true and any visible weight is `< 0.0`.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} val v = eccentricity {weighted = false} (GraphCsr.fullView g) in Real.== (Vector.sub (v, 1), 1.0) andalso Real.== (Vector.sub (v, 0), 2.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eccentricity.weighted"></a>`weighted` | `bool` |  |

### <a name="val-coreness"></a>`coreness`

```sml
val coreness : GraphCsr.view -> int vector
```

`coreness vw` computes the O(V + E) Batagelj-Zaversnik k-core index per vertex (`~1` if filtered out).

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (2, 3)]} val v = coreness (GraphCsr.fullView g) in Vector.sub (v, 0) = 2 andalso Vector.sub (v, 3) = 1 end`

---

<sub>Generated by runedoc from lib/graph/graph\_centrality\_sig.sml; do not edit.</sub>
