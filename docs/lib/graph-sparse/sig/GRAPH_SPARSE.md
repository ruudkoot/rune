# signature GRAPH_SPARSE

[Graph Sparse](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_SPARSE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/graph/sparse/graph\_sparse\_sig.sml](../../../../lib/graph/sparse/graph_sparse_sig.sml) |

## Synopsis

```sml
signature GRAPH_SPARSE
structure GraphSparse :> GRAPH_SPARSE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphSparse`](../str/GraphSparse.md) | Bridges between `GraphCsr.view` graph projections and `SparseMat.f64` matrices. | [lib/graph/sparse/graph\_sparse.sml](../../../../lib/graph/sparse/graph_sparse.sml) |

Bridges between [`GraphCsr.view`](../../graph/sig/GRAPH_CSR.md#type-view) graph projections and [`SparseMat.f64`](../../sparse/sig/SPARSE_MAT.md#type-f64) matrices
for adjacency, combinatorial and normalized Laplacians, incidence, and
Markov transition matrices, plus graph construction from sparse adjacency.

External equivalents: NetworkX `to_scipy_sparse_array`, `laplacian_matrix`,
`normalized_laplacian_matrix`, `incidence_matrix`, `from_scipy_sparse_array`,
igraph `get_adjacency_sparse`.

## Interface

<pre>
signature GRAPH_SPARSE =
sig
  val <a href="#val-adjacencymatrix">adjacencyMatrix</a> : {<a href="#fld-adjacencymatrix.weighted">weighted</a> : bool, <a href="#fld-adjacencymatrix.transpose">transpose</a> : bool} -&gt; GraphCsr.view -&gt; SparseMat.f64
  val <a href="#val-laplacian">laplacian</a> : {<a href="#fld-laplacian.normalized">normalized</a> : bool, <a href="#fld-laplacian.weighted">weighted</a> : bool} -&gt; GraphCsr.view -&gt; SparseMat.f64
  val <a href="#val-normalizedlaplacian">normalizedLaplacian</a> : {<a href="#fld-normalizedlaplacian.weighted">weighted</a> : bool} -&gt; GraphCsr.view -&gt; SparseMat.f64
  val <a href="#val-randomwalklaplacian">randomWalkLaplacian</a> : {<a href="#fld-randomwalklaplacian.weighted">weighted</a> : bool} -&gt; GraphCsr.view -&gt; SparseMat.f64
  val <a href="#val-incidencematrix">incidenceMatrix</a> : {<a href="#fld-incidencematrix.weighted">weighted</a> : bool} -&gt; GraphCsr.view -&gt; SparseMat.f64
  val <a href="#val-transitionmatrix">transitionMatrix</a> : {<a href="#fld-transitionmatrix.weighted">weighted</a> : bool} -&gt; GraphCsr.view -&gt; SparseMat.f64
  val <a href="#val-fromsparseadjacency">fromSparseAdjacency</a> : {<a href="#fld-fromsparseadjacency.direction">direction</a> : GraphCsr.direction, <a href="#fld-fromsparseadjacency.tol">tol</a> : real} -&gt; SparseMat.f64 -&gt; GraphCsr.t
end
</pre>

### <a name="val-adjacencymatrix"></a>`adjacencyMatrix`

```sml
val adjacencyMatrix : {weighted : bool, transpose : bool} -> GraphCsr.view -> SparseMat.f64
```

`adjacencyMatrix {weighted, transpose} vw` builds the `[n, n]` CSR adjacency matrix of `vw`.

Undirected visible edges are symmetrized across `(u, v)` and `(v, u)`; directed
edges emit `(u, v)` (or `(v, u)` when `transpose` is `true`). Parallel edges
are summed.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if any visible edge has a non-finite weight.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adjacencymatrix.weighted"></a>`weighted` | `bool` |  |
| <a name="fld-adjacencymatrix.transpose"></a>`transpose` | `bool` |  |

### <a name="val-laplacian"></a>`laplacian`

```sml
val laplacian : {normalized : bool, weighted : bool} -> GraphCsr.view -> SparseMat.f64
```

`laplacian {normalized, weighted} vw` builds the combinatorial (`D - A`) or normalized graph Laplacian.

When `normalized` is `true`, delegates to `normalizedLaplacian {weighted} vw`.
Self-loops cancel in `D - A`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if any visible edge weight is negative or non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-laplacian.normalized"></a>`normalized` | `bool` |  |
| <a name="fld-laplacian.weighted"></a>`weighted` | `bool` |  |

### <a name="val-normalizedlaplacian"></a>`normalizedLaplacian`

```sml
val normalizedLaplacian : {weighted : bool} -> GraphCsr.view -> SparseMat.f64
```

`normalizedLaplacian {weighted} vw` builds the symmetric normalized Laplacian `I - D^(-1/2) A D^(-1/2)`.

Non-isolated vertices have diagonal `1.0` and off-diagonal entries `-w / sqrt(d_u * d_v)`;
isolated vertices have zero rows (Chung convention).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if any visible edge weight is negative or non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normalizedlaplacian.weighted"></a>`weighted` | `bool` |  |

### <a name="val-randomwalklaplacian"></a>`randomWalkLaplacian`

```sml
val randomWalkLaplacian : {weighted : bool} -> GraphCsr.view -> SparseMat.f64
```

`randomWalkLaplacian {weighted} vw` builds the random-walk Laplacian `I - D^(-1) A`.

Non-isolated vertices have diagonal `1.0` and off-diagonal entries `-w / d_u`;
isolated vertices have zero rows.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if any visible edge weight is negative or non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-randomwalklaplacian.weighted"></a>`weighted` | `bool` |  |

### <a name="val-incidencematrix"></a>`incidenceMatrix`

```sml
val incidenceMatrix : {weighted : bool} -> GraphCsr.view -> SparseMat.f64
```

`incidenceMatrix {weighted} vw` builds the `[n, m]` oriented node-by-edge incidence matrix of `vw`.

Each visible non-loop edge `e` between `u` and `v` contributes `-s` at source `u`
and `+s` at target `v` where `s = sqrt(w)` if `weighted` else `1.0`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if any visible edge weight is negative or non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-incidencematrix.weighted"></a>`weighted` | `bool` |  |

### <a name="val-transitionmatrix"></a>`transitionMatrix`

```sml
val transitionMatrix : {weighted : bool} -> GraphCsr.view -> SparseMat.f64
```

`transitionMatrix {weighted} vw` builds the row-stochastic Markov transition matrix `D^(-1) A`.

Vertices with zero outgoing weight have zero rows.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if any visible edge weight is negative or non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transitionmatrix.weighted"></a>`weighted` | `bool` |  |

### <a name="val-fromsparseadjacency"></a>`fromSparseAdjacency`

```sml
val fromSparseAdjacency : {direction : GraphCsr.direction, tol : real} -> SparseMat.f64 -> GraphCsr.t
```

`fromSparseAdjacency {direction, tol} mat` constructs a [`GraphCsr.t`](../../graph/sig/GRAPH_CSR.md#type-t) from square sparse matrix `mat`.

Entries with `|v| > tol` become weighted edges. For [`GraphCsr.Undirected`](../../graph/sig/GRAPH_CSR.md#con-undirected),
symmetric `(r, c)` / `(c, r)` pairs are deduplicated into one undirected edge.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `mat` is not square,
`tol < 0.0`, or any stored entry is non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsparseadjacency.direction"></a>`direction` | `GraphCsr.direction` |  |
| <a name="fld-fromsparseadjacency.tol"></a>`tol` | `real` |  |

---

<sub>Generated by runedoc from lib/graph/sparse/graph\_sparse\_sig.sml; do not edit.</sub>
