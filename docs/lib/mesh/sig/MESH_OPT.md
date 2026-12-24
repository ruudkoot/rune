# signature MESH_OPT

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **MESH_OPT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/mesh/mesh\_opt\_sig.sml](../../../../lib/mesh/mesh_opt_sig.sml) |

## Synopsis

```sml
signature MESH_OPT
structure MeshOpt :> MESH_OPT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshOpt`](../str/MeshOpt.md) |  | [lib/mesh/mesh\_opt.sml](../../../../lib/mesh/mesh_opt.sml) |

GPU-ready and storage mesh optimization algorithms: attribute-aware vertex
reindexing, Forsyth post-transform vertex-cache optimization, overdraw
reduction, linear vertex-fetch reordering, and spatial meshlet generation.

## Contents

[Types](#types) &middot;
[Optimization passes](#optimization-passes)

## Interface

<pre>
signature MESH_OPT =
sig
  type <a href="#type-cache_stats">cache_stats</a> = {
    <a href="#fld-cache_stats.cachesize">cacheSize</a> : int,
    <a href="#fld-cache_stats.verticestransformed">verticesTransformed</a> : int,
    <a href="#fld-cache_stats.acmr">acmr</a> : real,
    <a href="#fld-cache_stats.atvr">atvr</a> : real,
    <a href="#fld-cache_stats.fetchbytesratio">fetchBytesRatio</a> : real
  }
  type <a href="#type-meshlet">meshlet</a> = {
    <a href="#fld-meshlet.vertexindices">vertexIndices</a> : int vector,
    <a href="#fld-meshlet.localtriangles">localTriangles</a> : (int * int * int) vector,
    <a href="#fld-meshlet.boundcenter">boundCenter</a> : Geom3d.point3,
    <a href="#fld-meshlet.boundradius">boundRadius</a> : real,
    <a href="#fld-meshlet.coneapex">coneApex</a> : Geom3d.point3,
    <a href="#fld-meshlet.coneaxis">coneAxis</a> : Geom3d.vec3,
    <a href="#fld-meshlet.conecutoff">coneCutoff</a> : real
  }
  val <a href="#val-reindex">reindex</a> : Mesh.t -&gt; Mesh.t
  val <a href="#val-optimizevertexcache">optimizeVertexCache</a> : {<a href="#fld-optimizevertexcache.cachesize">cacheSize</a> : int} -&gt; Mesh.t -&gt; Mesh.t
  val <a href="#val-optimizeoverdraw">optimizeOverdraw</a> : {<a href="#fld-optimizeoverdraw.threshold">threshold</a> : real} -&gt; Mesh.t -&gt; Mesh.t
  val <a href="#val-optimizevertexfetch">optimizeVertexFetch</a> : Mesh.t -&gt; Mesh.t
  val <a href="#val-optimizeall">optimizeAll</a> : {<a href="#fld-optimizeall.cachesize">cacheSize</a> : int, <a href="#fld-optimizeall.overdrawthreshold">overdrawThreshold</a> : real} -&gt; Mesh.t -&gt; Mesh.t
  val <a href="#val-buildmeshlets">buildMeshlets</a> : {
    <a href="#fld-buildmeshlets.maxvertices">maxVertices</a> : int,
    <a href="#fld-buildmeshlets.maxtriangles">maxTriangles</a> : int,
    <a href="#fld-buildmeshlets.coneweight">coneWeight</a> : real
  } -&gt; Mesh.t -&gt; meshlet vector
  val <a href="#val-computecachestats">computeCacheStats</a> : {<a href="#fld-computecachestats.cachesize">cacheSize</a> : int} -&gt; Mesh.t -&gt; cache_stats
end
</pre>

## Types

### <a name="type-cache_stats"></a>`cache_stats`

```sml
type cache_stats = {
  cacheSize : int,
  verticesTransformed : int,
  acmr : real,
  atvr : real,
  fetchBytesRatio : real
}
```

Post-transform vertex cache and fetch locality metrics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cache_stats.cachesize"></a>`cacheSize` | `int` |  |
| <a name="fld-cache_stats.verticestransformed"></a>`verticesTransformed` | `int` |  |
| <a name="fld-cache_stats.acmr"></a>`acmr` | `real` |  |
| <a name="fld-cache_stats.atvr"></a>`atvr` | `real` |  |
| <a name="fld-cache_stats.fetchbytesratio"></a>`fetchBytesRatio` | `real` |  |

### <a name="type-meshlet"></a>`meshlet`

```sml
type meshlet = {
  vertexIndices : int vector,
  localTriangles : (int * int * int) vector,
  boundCenter : Geom3d.point3,
  boundRadius : real,
  coneApex : Geom3d.point3,
  coneAxis : Geom3d.vec3,
  coneCutoff : real
}
```

Spatial GPU triangle cluster (meshlet) with bounding sphere and backface culling cone.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meshlet.vertexindices"></a>`vertexIndices` | `int vector` |  |
| <a name="fld-meshlet.localtriangles"></a>`localTriangles` | `(int * int * int) vector` |  |
| <a name="fld-meshlet.boundcenter"></a>`boundCenter` | `Geom3d.point3` |  |
| <a name="fld-meshlet.boundradius"></a>`boundRadius` | `real` |  |
| <a name="fld-meshlet.coneapex"></a>`coneApex` | `Geom3d.point3` |  |
| <a name="fld-meshlet.coneaxis"></a>`coneAxis` | `Geom3d.vec3` |  |
| <a name="fld-meshlet.conecutoff"></a>`coneCutoff` | `real` |  |

## Optimization passes

### <a name="val-reindex"></a>`reindex`

```sml
val reindex : Mesh.t -> Mesh.t
```

`reindex m` deduplicates vertices with bit-identical positions and present attribute channels, remapping all triangle indices.

### <a name="val-optimizevertexcache"></a>`optimizeVertexCache`

```sml
val optimizeVertexCache : {cacheSize : int} -> Mesh.t -> Mesh.t
```

`optimizeVertexCache {cacheSize} m` reorders triangles via Forsyth's linear-speed vertex-cache optimization algorithm.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-optimizevertexcache.cachesize"></a>`cacheSize` | `int` |  |

### <a name="val-optimizeoverdraw"></a>`optimizeOverdraw`

```sml
val optimizeOverdraw : {threshold : real} -> Mesh.t -> Mesh.t
```

`optimizeOverdraw {threshold} m` reorders vertex-cache clusters to minimize pixel overdraw while bounding ACMR increase by `threshold` (e.g. `1.05`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-optimizeoverdraw.threshold"></a>`threshold` | `real` |  |

### <a name="val-optimizevertexfetch"></a>`optimizeVertexFetch`

```sml
val optimizeVertexFetch : Mesh.t -> Mesh.t
```

`optimizeVertexFetch m` reorders the vertex buffer in first-reference index order for sequential cache-line fetches.

### <a name="val-optimizeall"></a>`optimizeAll`

```sml
val optimizeAll : {cacheSize : int, overdrawThreshold : real} -> Mesh.t -> Mesh.t
```

`optimizeAll {cacheSize, overdrawThreshold} m` runs `reindex -> optimizeVertexCache -> optimizeOverdraw -> optimizeVertexFetch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-optimizeall.cachesize"></a>`cacheSize` | `int` |  |
| <a name="fld-optimizeall.overdrawthreshold"></a>`overdrawThreshold` | `real` |  |

### <a name="val-buildmeshlets"></a>`buildMeshlets`

```sml
val buildMeshlets : {
  maxVertices : int,
  maxTriangles : int,
  coneWeight : real
} -> Mesh.t -> meshlet vector
```

`buildMeshlets {maxVertices, maxTriangles, coneWeight} m` partitions `m` into spatial GPU meshlets (typical limits `maxVertices = 64`, `maxTriangles = 126`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildmeshlets.maxvertices"></a>`maxVertices` | `int` |  |
| <a name="fld-buildmeshlets.maxtriangles"></a>`maxTriangles` | `int` |  |
| <a name="fld-buildmeshlets.coneweight"></a>`coneWeight` | `real` |  |

### <a name="val-computecachestats"></a>`computeCacheStats`

```sml
val computeCacheStats : {cacheSize : int} -> Mesh.t -> cache_stats
```

`computeCacheStats {cacheSize} m` simulates a FIFO post-transform vertex cache of `cacheSize` entries and computes ACMR and ATVR.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-computecachestats.cachesize"></a>`cacheSize` | `int` |  |

---

<sub>Generated by runedoc from lib/mesh/mesh\_opt\_sig.sml; do not edit.</sub>
