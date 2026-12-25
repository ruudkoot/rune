# signature GRAPH_COMMUNITY_SPECTRAL

[Graph Sparse](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_COMMUNITY_SPECTRAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 4 of 4 entries documented |
| Tests | not listed |
| Source | [lib/graph/sparse/graph\_community\_spectral\_sig.sml](../../../../lib/graph/sparse/graph_community_spectral_sig.sml) |

## Synopsis

```sml
signature GRAPH_COMMUNITY_SPECTRAL
structure GraphCommunitySpectral :> GRAPH_COMMUNITY_SPECTRAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphCommunitySpectral`](../str/GraphCommunitySpectral.md) | Spectral community detection algorithms ([`spectralBipartition`](#val-spectralbipartition), [`spectralKWay`](#val-spectralkway)) over [`GraphSparse.laplacian`](../sig/GRAPH_SPARSE.md#val-laplacian) and `SparseEigen.eigsh`. | [lib/graph/sparse/graph\_community\_spectral.sml](../../../../lib/graph/sparse/graph_community_spectral.sml) |

Spectral community detection algorithms ([`spectralBipartition`](#val-spectralbipartition), [`spectralKWay`](#val-spectralkway))
for `lib/graph` over [`GraphSparse.laplacian`](../sig/GRAPH_SPARSE.md#val-laplacian) and [`SparseEigen.eigsh`](../../sparse/sig/SPARSE_EIGEN.md#val-eigsh).

**Equivalents** scikit-learn `SpectralClustering`; NetworkX `fiedler_vector`;
igraph `community_leading_eigenvector`.

## Interface

<pre>
signature GRAPH_COMMUNITY_SPECTRAL =
sig
  type <a href="#type-node_id">node_id</a> = GraphCsr.node_id
  type <a href="#type-partition_result">partition_result</a> = GraphCommunity.partition_result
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
end
</pre>

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = GraphCsr.node_id
```

Dense 0-based vertex identifier shared with [`GraphCsr`](../../graph/str/GraphCsr.md).

### <a name="type-partition_result"></a>`partition_result`

```sml
type partition_result = GraphCommunity.partition_result
```

Vertex community partition with modularity score and coarsening hierarchy.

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

`spectralBipartition opts vw` partitions `vw` into two communities via the Laplacian Fiedler vector and sweep cut.

Computes the Fiedler vector of [`GraphSparse.laplacian`](../sig/GRAPH_SPARSE.md#val-laplacian) using [`SparseEigen.eigsh`](../../sparse/sig/SPARSE_EIGEN.md#val-eigsh).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on invalid options or negative weights.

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

`spectralKWay opts vw` partitions `vw` into `k` communities via Laplacian eigenvectors and k-means++ clustering.

Computes the smallest eigenvectors of [`GraphSparse.laplacian`](../sig/GRAPH_SPARSE.md#val-laplacian) using [`SparseEigen.eigsh`](../../sparse/sig/SPARSE_EIGEN.md#val-eigsh).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on `k <= 0`, invalid tolerances, or negative weights.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (0, 2), (3, 4), (4, 5), (3, 5)]} val r = spectralKWay {k = 2, normalized = true, tol = 1.0e~10, maxIter = 500, seed = 0w1, weighted = false} (GraphCsr.fullView g) in #count r = 2 andalso Vector.sub (#communityOf r, 0) = Vector.sub (#communityOf r, 1) andalso Vector.sub (#communityOf r, 0) <> Vector.sub (#communityOf r, 3) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectralkway.k"></a>`k` | `int` |  |
| <a name="fld-spectralkway.normalized"></a>`normalized` | `bool` |  |
| <a name="fld-spectralkway.tol"></a>`tol` | `real` |  |
| <a name="fld-spectralkway.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-spectralkway.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-spectralkway.weighted"></a>`weighted` | `bool` |  |

---

<sub>Generated by runedoc from lib/graph/sparse/graph\_community\_spectral\_sig.sml; do not edit.</sub>
