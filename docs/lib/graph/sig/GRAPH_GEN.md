# signature GRAPH_GEN

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_GEN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_gen\_sig.sml](../../../../lib/graph/graph_gen_sig.sml) |

## Synopsis

```sml
signature GRAPH_GEN
structure GraphGen :> GRAPH_GEN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphGen`](../str/GraphGen.md) | Classic, tree/DAG/planar, and huge-network random graph generators producing compact [`GraphCsr.t`](../sig/GRAPH_CSR.md#type-t) topologies via deterministic `Random.gen`. | [lib/graph/graph\_gen.sml](../../../../lib/graph/graph_gen.sml) |

Classic, tree/DAG/planar, and huge-network random graph generators
producing compact [`GraphCsr.t`](../sig/GRAPH_CSR.md#type-t) topologies via deterministic [`Random.gen`](../../random/sig/RANDOM.md#type-gen).

## Contents

[Classic deterministic graphs](#classic-deterministic-graphs) &middot;
[Trees, DAGs, series-parallel, and planar graphs](#trees-dags-series-parallel-and-planar-graphs) &middot;
[Random and huge-network models](#random-and-huge-network-models)

## Interface

<pre>
signature GRAPH_GEN =
sig
  datatype <a href="#type-platonic_solid">platonic_solid</a> =
      <a href="#con-tetrahedron">Tetrahedron</a>
    | <a href="#con-cube">Cube</a>
    | <a href="#con-octahedron">Octahedron</a>
    | <a href="#con-dodecahedron">Dodecahedron</a>
    | <a href="#con-icosahedron">Icosahedron</a>
  val <a href="#val-complete">complete</a> : GraphCsr.direction * int -&gt; GraphCsr.t
  val <a href="#val-cycle">cycle</a> : GraphCsr.direction * int -&gt; GraphCsr.t
  val <a href="#val-path">path</a> : GraphCsr.direction * int -&gt; GraphCsr.t
  val <a href="#val-wheel">wheel</a> : GraphCsr.direction * int -&gt; GraphCsr.t
  val <a href="#val-star">star</a> : GraphCsr.direction * int -&gt; GraphCsr.t
  val <a href="#val-completebipartite">completeBipartite</a> : GraphCsr.direction * int * int -&gt; GraphCsr.t
  val <a href="#val-grid">grid</a> : GraphCsr.direction * {<a href="#fld-grid.rows">rows</a> : int, <a href="#fld-grid.cols">cols</a> : int} -&gt; GraphCsr.t
  val <a href="#val-torus">torus</a> : GraphCsr.direction * {<a href="#fld-torus.rows">rows</a> : int, <a href="#fld-torus.cols">cols</a> : int} -&gt; GraphCsr.t
  val <a href="#val-hypercube">hypercube</a> : GraphCsr.direction * int -&gt; GraphCsr.t
  val <a href="#val-petersen">petersen</a> : GraphCsr.direction -&gt; GraphCsr.t
  val <a href="#val-platonic">platonic</a> : GraphCsr.direction * platonic_solid -&gt; GraphCsr.t
  val <a href="#val-randomtree">randomTree</a> : GraphCsr.direction * int -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
  val <a href="#val-randomdag">randomDag</a> : {<a href="#fld-randomdag.n">n</a> : int, <a href="#fld-randomdag.edgeprob">edgeProb</a> : real, <a href="#fld-randomdag.permute">permute</a> : bool} -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
  val <a href="#val-seriesparallel">seriesParallel</a> : GraphCsr.direction * int -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
  val <a href="#val-maximalplanar">maximalPlanar</a> : GraphCsr.direction * int -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
  val <a href="#val-erdosrenyignp">erdosRenyiGnp</a> : {
    <a href="#fld-erdosrenyignp.direction">direction</a> : GraphCsr.direction,
    <a href="#fld-erdosrenyignp.n">n</a> : int,
    <a href="#fld-erdosrenyignp.p">p</a> : real,
    <a href="#fld-erdosrenyignp.selfloops">selfLoops</a> : bool
  } -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
  val <a href="#val-erdosrenyignm">erdosRenyiGnm</a> : {
    <a href="#fld-erdosrenyignm.direction">direction</a> : GraphCsr.direction,
    <a href="#fld-erdosrenyignm.n">n</a> : int,
    <a href="#fld-erdosrenyignm.m">m</a> : int,
    <a href="#fld-erdosrenyignm.selfloops">selfLoops</a> : bool
  } -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
  val <a href="#val-wattsstrogatz">wattsStrogatz</a> : {
    <a href="#fld-wattsstrogatz.direction">direction</a> : GraphCsr.direction,
    <a href="#fld-wattsstrogatz.n">n</a> : int,
    <a href="#fld-wattsstrogatz.k">k</a> : int,
    <a href="#fld-wattsstrogatz.beta">beta</a> : real
  } -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
  val <a href="#val-barabasialbert">barabasiAlbert</a> : {
    <a href="#fld-barabasialbert.direction">direction</a> : GraphCsr.direction,
    <a href="#fld-barabasialbert.n">n</a> : int,
    <a href="#fld-barabasialbert.m">m</a> : int
  } -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
  val <a href="#val-sbm">sbm</a> : {
    <a href="#fld-sbm.direction">direction</a> : GraphCsr.direction,
    <a href="#fld-sbm.sizes">sizes</a> : int list,
    <a href="#fld-sbm.probs">probs</a> : real vector vector
  } -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
  val <a href="#val-sbmwithtruth">sbmWithTruth</a> : {
    <a href="#fld-sbmwithtruth.direction">direction</a> : GraphCsr.direction,
    <a href="#fld-sbmwithtruth.sizes">sizes</a> : int list,
    <a href="#fld-sbmwithtruth.probs">probs</a> : real vector vector
  } -&gt; Random.gen -&gt; {graph : GraphCsr.t, communities : int vector} * Random.gen
  val <a href="#val-lfr">lfr</a> : {
    <a href="#fld-lfr.n">n</a> : int,
    <a href="#fld-lfr.tau1">tau1</a> : real,
    <a href="#fld-lfr.tau2">tau2</a> : real,
    <a href="#fld-lfr.mu">mu</a> : real,
    <a href="#fld-lfr.avgdegree">avgDegree</a> : real,
    <a href="#fld-lfr.maxdegree">maxDegree</a> : int,
    <a href="#fld-lfr.mincomm">minComm</a> : int,
    <a href="#fld-lfr.maxcomm">maxComm</a> : int
  } -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
  val <a href="#val-lfrwithtruth">lfrWithTruth</a> : {
    <a href="#fld-lfrwithtruth.n">n</a> : int,
    <a href="#fld-lfrwithtruth.tau1">tau1</a> : real,
    <a href="#fld-lfrwithtruth.tau2">tau2</a> : real,
    <a href="#fld-lfrwithtruth.mu">mu</a> : real,
    <a href="#fld-lfrwithtruth.avgdegree">avgDegree</a> : real,
    <a href="#fld-lfrwithtruth.maxdegree">maxDegree</a> : int,
    <a href="#fld-lfrwithtruth.mincomm">minComm</a> : int,
    <a href="#fld-lfrwithtruth.maxcomm">maxComm</a> : int
  } -&gt; Random.gen -&gt; {graph : GraphCsr.t, communities : int vector} * Random.gen
  val <a href="#val-chunglu">chungLu</a> : {
    <a href="#fld-chunglu.direction">direction</a> : GraphCsr.direction,
    <a href="#fld-chunglu.expecteddegrees">expectedDegrees</a> : real vector
  } -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
  val <a href="#val-rgg">rgg</a> : {
    <a href="#fld-rgg.n">n</a> : int,
    <a href="#fld-rgg.radius">radius</a> : real,
    <a href="#fld-rgg.torus">torus</a> : bool
  } -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
  val <a href="#val-hyperbolic">hyperbolic</a> : {
    <a href="#fld-hyperbolic.n">n</a> : int,
    <a href="#fld-hyperbolic.avgdegree">avgDegree</a> : real,
    <a href="#fld-hyperbolic.gamma">gamma</a> : real,
    <a href="#fld-hyperbolic.temp">temp</a> : real
  } -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
  val <a href="#val-kroneckerrmat">kroneckerRmat</a> : {
    <a href="#fld-kroneckerrmat.direction">direction</a> : GraphCsr.direction,
    <a href="#fld-kroneckerrmat.log2nodes">log2Nodes</a> : int,
    <a href="#fld-kroneckerrmat.edgecount">edgeCount</a> : int,
    <a href="#fld-kroneckerrmat.a">a</a> : real,
    <a href="#fld-kroneckerrmat.b">b</a> : real,
    <a href="#fld-kroneckerrmat.c">c</a> : real,
    <a href="#fld-kroneckerrmat.d">d</a> : real,
    <a href="#fld-kroneckerrmat.scramble">scramble</a> : bool
  } -&gt; Random.gen -&gt; GraphCsr.t * Random.gen
end
</pre>

### <a name="type-platonic_solid"></a>`platonic_solid`

```sml
datatype platonic_solid =
    Tetrahedron
  | Cube
  | Octahedron
  | Dodecahedron
  | Icosahedron
```

Platonic solid polyhedron skeletons.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tetrahedron"></a>`Tetrahedron` |  | 4 vertices, 6 edges, 3-regular (`K4`). |
| <a name="con-cube"></a>`Cube` |  | 8 vertices, 12 edges, 3-regular (`Q3`). |
| <a name="con-octahedron"></a>`Octahedron` |  | 6 vertices, 12 edges, 4-regular. |
| <a name="con-dodecahedron"></a>`Dodecahedron` |  | 20 vertices, 30 edges, 3-regular. |
| <a name="con-icosahedron"></a>`Icosahedron` |  | 12 vertices, 30 edges, 5-regular. |

## Classic deterministic graphs

### <a name="val-complete"></a>`complete`

```sml
val complete : GraphCsr.direction * int -> GraphCsr.t
```

`complete (dir, n)` builds the complete graph `K_n`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0`.

**Example** `GraphCsr.edgeCount (complete (GraphCsr.Undirected, 5)) = 10`

### <a name="val-cycle"></a>`cycle`

```sml
val cycle : GraphCsr.direction * int -> GraphCsr.t
```

`cycle (dir, n)` builds the cycle graph `C_n`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0`.

**Example** `GraphCsr.edgeCount (cycle (GraphCsr.Undirected, 6)) = 6`

### <a name="val-path"></a>`path`

```sml
val path : GraphCsr.direction * int -> GraphCsr.t
```

`path (dir, n)` builds the path graph `P_n` on `n` vertices.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0`.

**Example** `GraphCsr.edgeCount (path (GraphCsr.Undirected, 5)) = 4`

### <a name="val-wheel"></a>`wheel`

```sml
val wheel : GraphCsr.direction * int -> GraphCsr.t
```

`wheel (dir, n)` builds the wheel graph `W_n` with hub `0` and `n - 1` rim vertices.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0`.

**Example** `GraphCsr.edgeCount (wheel (GraphCsr.Undirected, 5)) = 8`

### <a name="val-star"></a>`star`

```sml
val star : GraphCsr.direction * int -> GraphCsr.t
```

`star (dir, n)` builds the star graph on `n` vertices centered at vertex `0`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0`.

**Example** `GraphCsr.edgeCount (star (GraphCsr.Undirected, 5)) = 4`

### <a name="val-completebipartite"></a>`completeBipartite`

```sml
val completeBipartite : GraphCsr.direction * int * int -> GraphCsr.t
```

`completeBipartite (dir, n1, n2)` builds `K_{n1,n2}`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n1 < 0` or `n2 < 0`.

**Example** `GraphCsr.edgeCount (completeBipartite (GraphCsr.Undirected, 3, 4)) = 12`

### <a name="val-grid"></a>`grid`

```sml
val grid : GraphCsr.direction * {rows : int, cols : int} -> GraphCsr.t
```

`grid (dir, {rows, cols})` builds a 2D `rows x cols` grid graph.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `rows < 0` or `cols < 0`.

**Example** `GraphCsr.edgeCount (grid (GraphCsr.Undirected, {rows = 3, cols = 4})) = 17`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grid.rows"></a>`rows` | `int` |  |
| <a name="fld-grid.cols"></a>`cols` | `int` |  |

### <a name="val-torus"></a>`torus`

```sml
val torus : GraphCsr.direction * {rows : int, cols : int} -> GraphCsr.t
```

`torus (dir, {rows, cols})` builds a periodic 2D `rows x cols` torus graph.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `rows < 0` or `cols < 0`.

**Example** `GraphCsr.edgeCount (torus (GraphCsr.Undirected, {rows = 4, cols = 4})) = 32`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-torus.rows"></a>`rows` | `int` |  |
| <a name="fld-torus.cols"></a>`cols` | `int` |  |

### <a name="val-hypercube"></a>`hypercube`

```sml
val hypercube : GraphCsr.direction * int -> GraphCsr.t
```

`hypercube (dir, d)` builds the `d`\-dimensional hypercube `Q_d` with `2^d` vertices.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `d < 0` or `d > 20`.

**Example** `GraphCsr.nodeCount (hypercube (GraphCsr.Undirected, 3)) = 8 andalso GraphCsr.edgeCount (hypercube (GraphCsr.Undirected, 3)) = 12`

### <a name="val-petersen"></a>`petersen`

```sml
val petersen : GraphCsr.direction -> GraphCsr.t
```

`petersen dir` builds the 10-vertex, 15-edge Petersen graph.

**Example** `GraphCsr.nodeCount (petersen GraphCsr.Undirected) = 10 andalso GraphCsr.edgeCount (petersen GraphCsr.Undirected) = 15`

### <a name="val-platonic"></a>`platonic`

```sml
val platonic : GraphCsr.direction * platonic_solid -> GraphCsr.t
```

`platonic (dir, solid)` builds the graph skeleton of the named Platonic solid.

**Example** `GraphCsr.nodeCount (platonic (GraphCsr.Undirected, Dodecahedron)) = 20 andalso GraphCsr.edgeCount (platonic (GraphCsr.Undirected, Dodecahedron)) = 30`

## Trees, DAGs, series-parallel, and planar graphs

### <a name="val-randomtree"></a>`randomTree`

```sml
val randomTree : GraphCsr.direction * int -> Random.gen -> GraphCsr.t * Random.gen
```

`randomTree (dir, n) rng` samples a uniformly random labeled tree via Prufer sequence in O(n) time.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0`.

**Example** `let val (g, _) = randomTree (GraphCsr.Undirected, 10) (Random.fromSeed 0w1) in GraphCsr.nodeCount g = 10 andalso GraphCsr.edgeCount g = 9 end`

### <a name="val-randomdag"></a>`randomDag`

```sml
val randomDag : {n : int, edgeProb : real, permute : bool} -> Random.gen -> GraphCsr.t * Random.gen
```

`randomDag opts rng` samples a random directed acyclic graph with `n` vertices and edge probability `edgeProb`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0` or `edgeProb` is outside `[0, 1]`.

**Example** `let val (g, _) = randomDag {n = 12, edgeProb = 0.3, permute = true} (Random.fromSeed 0w2) in case GraphTraverse.topoSort (GraphCsr.fullView g) of GraphTraverse.TopoOrder ord => length ord = 12 | _ => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-randomdag.n"></a>`n` | `int` |  |
| <a name="fld-randomdag.edgeprob"></a>`edgeProb` | `real` |  |
| <a name="fld-randomdag.permute"></a>`permute` | `bool` |  |

### <a name="val-seriesparallel"></a>`seriesParallel`

```sml
val seriesParallel : GraphCsr.direction * int -> Random.gen -> GraphCsr.t * Random.gen
```

`seriesParallel (dir, n) rng` generates a random series-parallel graph with `n` vertices.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0`.

**Example** `let val (g, _) = seriesParallel (GraphCsr.Undirected, 12) (Random.fromSeed 0w3) in case GraphStruct.seriesParallel (GraphCsr.fullView g) of GraphStruct.SeriesParallel _ => true | _ => false end`

### <a name="val-maximalplanar"></a>`maximalPlanar`

```sml
val maximalPlanar : GraphCsr.direction * int -> Random.gen -> GraphCsr.t * Random.gen
```

`maximalPlanar (dir, n) rng` generates a maximal planar triangulation on `n` vertices with `3n - 6` edges (`n >= 3`).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0`.

**Example** `let val (g, _) = maximalPlanar (GraphCsr.Undirected, 10) (Random.fromSeed 0w4) in GraphCsr.edgeCount g = 24 end`

## Random and huge-network models

### <a name="val-erdosrenyignp"></a>`erdosRenyiGnp`

```sml
val erdosRenyiGnp : {
  direction : GraphCsr.direction,
  n : int,
  p : real,
  selfLoops : bool
} -> Random.gen -> GraphCsr.t * Random.gen
```

`erdosRenyiGnp opts rng` generates an Erdos-Renyi `G(n, p)` graph in O(n + m) expected time via Batagelj-Brandes skip.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0` or `p` is outside `[0, 1]`.

**Example** `let val (g, _) = erdosRenyiGnp {direction = GraphCsr.Undirected, n = 50, p = 0.2, selfLoops = false} (Random.fromSeed 0w5) in GraphCsr.nodeCount g = 50 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-erdosrenyignp.direction"></a>`direction` | `GraphCsr.direction` |  |
| <a name="fld-erdosrenyignp.n"></a>`n` | `int` |  |
| <a name="fld-erdosrenyignp.p"></a>`p` | `real` |  |
| <a name="fld-erdosrenyignp.selfloops"></a>`selfLoops` | `bool` |  |

### <a name="val-erdosrenyignm"></a>`erdosRenyiGnm`

```sml
val erdosRenyiGnm : {
  direction : GraphCsr.direction,
  n : int,
  m : int,
  selfLoops : bool
} -> Random.gen -> GraphCsr.t * Random.gen
```

`erdosRenyiGnm opts rng` samples a uniform Erdos-Renyi `G(n, m)` graph with exact edge count `m`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0`, `m < 0`, or `m` exceeds simple graph capacity.

**Example** `let val (g, _) = erdosRenyiGnm {direction = GraphCsr.Undirected, n = 20, m = 45, selfLoops = false} (Random.fromSeed 0w6) in GraphCsr.edgeCount g = 45 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-erdosrenyignm.direction"></a>`direction` | `GraphCsr.direction` |  |
| <a name="fld-erdosrenyignm.n"></a>`n` | `int` |  |
| <a name="fld-erdosrenyignm.m"></a>`m` | `int` |  |
| <a name="fld-erdosrenyignm.selfloops"></a>`selfLoops` | `bool` |  |

### <a name="val-wattsstrogatz"></a>`wattsStrogatz`

```sml
val wattsStrogatz : {
  direction : GraphCsr.direction,
  n : int,
  k : int,
  beta : real
} -> Random.gen -> GraphCsr.t * Random.gen
```

`wattsStrogatz opts rng` generates a small-world graph on `n` nodes with ring degree `k` and rewiring probability `beta`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid `n`, odd/out-of-range `k`, or `beta` outside `[0, 1]`.

**Example** `let val (g, _) = wattsStrogatz {direction = GraphCsr.Undirected, n = 20, k = 4, beta = 0.2} (Random.fromSeed 0w7) in GraphCsr.edgeCount g = 40 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wattsstrogatz.direction"></a>`direction` | `GraphCsr.direction` |  |
| <a name="fld-wattsstrogatz.n"></a>`n` | `int` |  |
| <a name="fld-wattsstrogatz.k"></a>`k` | `int` |  |
| <a name="fld-wattsstrogatz.beta"></a>`beta` | `real` |  |

### <a name="val-barabasialbert"></a>`barabasiAlbert`

```sml
val barabasiAlbert : {
  direction : GraphCsr.direction,
  n : int,
  m : int
} -> Random.gen -> GraphCsr.t * Random.gen
```

`barabasiAlbert opts rng` generates a scale-free preferential attachment graph on `n` nodes adding `m` edges per step.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0`, `m < 0`, or `m >= n` (when `n > 0`).

**Example** `let val (g, _) = barabasiAlbert {direction = GraphCsr.Undirected, n = 30, m = 2} (Random.fromSeed 0w8) in GraphCsr.nodeCount g = 30 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-barabasialbert.direction"></a>`direction` | `GraphCsr.direction` |  |
| <a name="fld-barabasialbert.n"></a>`n` | `int` |  |
| <a name="fld-barabasialbert.m"></a>`m` | `int` |  |

### <a name="val-sbm"></a>`sbm`

```sml
val sbm : {
  direction : GraphCsr.direction,
  sizes : int list,
  probs : real vector vector
} -> Random.gen -> GraphCsr.t * Random.gen
```

`sbm opts rng` generates a Stochastic Block Model graph for block `sizes` and inter-block edge probabilities `probs`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on negative sizes, dimension mismatch, or invalid probabilities.

**Example** `let val p = Vector.fromList [Vector.fromList [0.8, 0.05], Vector.fromList [0.05, 0.8]] val (g, _) = sbm {direction = GraphCsr.Undirected, sizes = [10, 10], probs = p} (Random.fromSeed 0w9) in GraphCsr.nodeCount g = 20 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sbm.direction"></a>`direction` | `GraphCsr.direction` |  |
| <a name="fld-sbm.sizes"></a>`sizes` | `int list` |  |
| <a name="fld-sbm.probs"></a>`probs` | `real vector vector` |  |

### <a name="val-sbmwithtruth"></a>`sbmWithTruth`

```sml
val sbmWithTruth : {
  direction : GraphCsr.direction,
  sizes : int list,
  probs : real vector vector
} -> Random.gen -> {graph : GraphCsr.t, communities : int vector} * Random.gen
```

`sbmWithTruth opts rng` generates an SBM graph together with its ground-truth block label vector.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid block sizes or probability matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sbmwithtruth.direction"></a>`direction` | `GraphCsr.direction` |  |
| <a name="fld-sbmwithtruth.sizes"></a>`sizes` | `int list` |  |
| <a name="fld-sbmwithtruth.probs"></a>`probs` | `real vector vector` |  |

### <a name="val-lfr"></a>`lfr`

```sml
val lfr : {
  n : int,
  tau1 : real,
  tau2 : real,
  mu : real,
  avgDegree : real,
  maxDegree : int,
  minComm : int,
  maxComm : int
} -> Random.gen -> GraphCsr.t * Random.gen
```

`lfr opts rng` generates an LFR power-law community benchmark graph with mixing parameter `mu`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid parameter ranges.

**Example** `let val (g, _) = lfr {n = 40, tau1 = 2.5, tau2 = 1.5, mu = 0.2, avgDegree = 6.0, maxDegree = 12, minComm = 8, maxComm = 16} (Random.fromSeed 0w10) in GraphCsr.nodeCount g = 40 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lfr.n"></a>`n` | `int` |  |
| <a name="fld-lfr.tau1"></a>`tau1` | `real` |  |
| <a name="fld-lfr.tau2"></a>`tau2` | `real` |  |
| <a name="fld-lfr.mu"></a>`mu` | `real` |  |
| <a name="fld-lfr.avgdegree"></a>`avgDegree` | `real` |  |
| <a name="fld-lfr.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-lfr.mincomm"></a>`minComm` | `int` |  |
| <a name="fld-lfr.maxcomm"></a>`maxComm` | `int` |  |

### <a name="val-lfrwithtruth"></a>`lfrWithTruth`

```sml
val lfrWithTruth : {
  n : int,
  tau1 : real,
  tau2 : real,
  mu : real,
  avgDegree : real,
  maxDegree : int,
  minComm : int,
  maxComm : int
} -> Random.gen -> {graph : GraphCsr.t, communities : int vector} * Random.gen
```

`lfrWithTruth opts rng` generates an LFR benchmark graph together with its ground-truth community assignment.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid parameter ranges.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lfrwithtruth.n"></a>`n` | `int` |  |
| <a name="fld-lfrwithtruth.tau1"></a>`tau1` | `real` |  |
| <a name="fld-lfrwithtruth.tau2"></a>`tau2` | `real` |  |
| <a name="fld-lfrwithtruth.mu"></a>`mu` | `real` |  |
| <a name="fld-lfrwithtruth.avgdegree"></a>`avgDegree` | `real` |  |
| <a name="fld-lfrwithtruth.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-lfrwithtruth.mincomm"></a>`minComm` | `int` |  |
| <a name="fld-lfrwithtruth.maxcomm"></a>`maxComm` | `int` |  |

### <a name="val-chunglu"></a>`chungLu`

```sml
val chungLu : {
  direction : GraphCsr.direction,
  expectedDegrees : real vector
} -> Random.gen -> GraphCsr.t * Random.gen
```

`chungLu opts rng` generates an expected-degree Chung-Lu random graph in O(n + m) time.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on negative or non-finite expected degrees.

**Example** `let val (g, _) = chungLu {direction = GraphCsr.Undirected, expectedDegrees = Vector.tabulate (20, fn _ => 4.0)} (Random.fromSeed 0w11) in GraphCsr.nodeCount g = 20 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chunglu.direction"></a>`direction` | `GraphCsr.direction` |  |
| <a name="fld-chunglu.expecteddegrees"></a>`expectedDegrees` | `real vector` |  |

### <a name="val-rgg"></a>`rgg`

```sml
val rgg : {
  n : int,
  radius : real,
  torus : bool
} -> Random.gen -> GraphCsr.t * Random.gen
```

`rgg opts rng` generates a 2D Random Geometric Graph in `[0, 1]^2` using a spatial grid hash in O(n + m) time.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0` or `radius < 0.0` or non-finite.

**Example** `let val (g, _) = rgg {n = 40, radius = 0.25, torus = false} (Random.fromSeed 0w12) in GraphCsr.nodeCount g = 40 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rgg.n"></a>`n` | `int` |  |
| <a name="fld-rgg.radius"></a>`radius` | `real` |  |
| <a name="fld-rgg.torus"></a>`torus` | `bool` |  |

### <a name="val-hyperbolic"></a>`hyperbolic`

```sml
val hyperbolic : {
  n : int,
  avgDegree : real,
  gamma : real,
  temp : real
} -> Random.gen -> GraphCsr.t * Random.gen
```

`hyperbolic opts rng` generates a scale-free Hyperbolic Random Graph in the native disk model.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid `n`, `avgDegree`, `gamma <= 2.0`, or `temp < 0.0`.

**Example** `let val (g, _) = hyperbolic {n = 40, avgDegree = 6.0, gamma = 2.5, temp = 0.0} (Random.fromSeed 0w13) in GraphCsr.nodeCount g = 40 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hyperbolic.n"></a>`n` | `int` |  |
| <a name="fld-hyperbolic.avgdegree"></a>`avgDegree` | `real` |  |
| <a name="fld-hyperbolic.gamma"></a>`gamma` | `real` |  |
| <a name="fld-hyperbolic.temp"></a>`temp` | `real` |  |

### <a name="val-kroneckerrmat"></a>`kroneckerRmat`

```sml
val kroneckerRmat : {
  direction : GraphCsr.direction,
  log2Nodes : int,
  edgeCount : int,
  a : real,
  b : real,
  c : real,
  d : real,
  scramble : bool
} -> Random.gen -> GraphCsr.t * Random.gen
```

`kroneckerRmat opts rng` generates a Kronecker/R-MAT graph on `2^log2Nodes` vertices with `edgeCount` edges.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid quadrant probabilities, `log2Nodes`, or `edgeCount`.

**Example** `let val (g, _) = kroneckerRmat {direction = GraphCsr.Directed, log2Nodes = 6, edgeCount = 200, a = 0.45, b = 0.2, c = 0.2, d = 0.15, scramble = true} (Random.fromSeed 0w14) in GraphCsr.nodeCount g = 64 andalso GraphCsr.edgeCount g = 200 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kroneckerrmat.direction"></a>`direction` | `GraphCsr.direction` |  |
| <a name="fld-kroneckerrmat.log2nodes"></a>`log2Nodes` | `int` |  |
| <a name="fld-kroneckerrmat.edgecount"></a>`edgeCount` | `int` |  |
| <a name="fld-kroneckerrmat.a"></a>`a` | `real` |  |
| <a name="fld-kroneckerrmat.b"></a>`b` | `real` |  |
| <a name="fld-kroneckerrmat.c"></a>`c` | `real` |  |
| <a name="fld-kroneckerrmat.d"></a>`d` | `real` |  |
| <a name="fld-kroneckerrmat.scramble"></a>`scramble` | `bool` |  |

---

<sub>Generated by runedoc from lib/graph/graph\_gen\_sig.sml; do not edit.</sub>
