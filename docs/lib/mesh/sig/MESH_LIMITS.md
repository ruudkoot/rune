# signature MESH_LIMITS

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **MESH_LIMITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/mesh/mesh\_limits\_sig.sml](../../../../lib/mesh/mesh_limits_sig.sml) |

## Synopsis

```sml
signature MESH_LIMITS
structure MeshLimits :> MESH_LIMITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshLimits`](../str/MeshLimits.md) |  | [lib/mesh/mesh\_limits.sml](../../../../lib/mesh/mesh_limits.sml) |

Pre-allocation, recursion, and algorithmic complexity budgets protecting
mesh construction, BVH/octree traversal, CSG, and voxelization against
adversarial inputs and out-of-memory bombs.

## Contents

[Types](#types) &middot;
[Preset budgets](#preset-budgets) &middot;
[Validation and pre-allocation guard helpers](#validation-and-pre-allocation-guard-helpers)

## Interface

<pre>
signature MESH_LIMITS =
sig
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxvertices">maxVertices</a> : int,
    <a href="#fld-limits.maxtriangles">maxTriangles</a> : int,
    <a href="#fld-limits.maxpolygons">maxPolygons</a> : int,
    <a href="#fld-limits.maxpolygonarity">maxPolygonArity</a> : int,
    <a href="#fld-limits.maxattributes">maxAttributes</a> : int,
    <a href="#fld-limits.maxmorphtargets">maxMorphTargets</a> : int,
    <a href="#fld-limits.maxscenenodes">maxSceneNodes</a> : int,
    <a href="#fld-limits.maxscenedepth">maxSceneDepth</a> : int,
    <a href="#fld-limits.maxbuffers">maxBuffers</a> : int,
    <a href="#fld-limits.maxbvhdepth">maxBvhDepth</a> : int,
    <a href="#fld-limits.maxoctreedepth">maxOctreeDepth</a> : int,
    <a href="#fld-limits.maxcsgtriangles">maxCsgTriangles</a> : int,
    <a href="#fld-limits.maxvoxelcells">maxVoxelCells</a> : int
  }
  val <a href="#val-default">default</a> : limits
  val <a href="#val-strict">strict</a> : limits
  val <a href="#val-permissive">permissive</a> : limits
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-validate">validate</a> : limits -&gt; unit
  val <a href="#val-checkvertices">checkVertices</a> : limits * int -&gt; unit
  val <a href="#val-checktriangles">checkTriangles</a> : limits * int -&gt; unit
  val <a href="#val-checkpolygons">checkPolygons</a> : limits * int -&gt; unit
  val <a href="#val-checkpolygonarity">checkPolygonArity</a> : limits * int -&gt; unit
  val <a href="#val-checkscenedepth">checkSceneDepth</a> : limits * int -&gt; unit
  val <a href="#val-checkvoxelcells">checkVoxelCells</a> : limits * int * int * int -&gt; unit
end
</pre>

## Types

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxVertices : int,
  maxTriangles : int,
  maxPolygons : int,
  maxPolygonArity : int,
  maxAttributes : int,
  maxMorphTargets : int,
  maxSceneNodes : int,
  maxSceneDepth : int,
  maxBuffers : int,
  maxBvhDepth : int,
  maxOctreeDepth : int,
  maxCsgTriangles : int,
  maxVoxelCells : int
}
```

Hard resource caps enforced before allocating buffers or expanding graphs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxvertices"></a>`maxVertices` | `int` |  |
| <a name="fld-limits.maxtriangles"></a>`maxTriangles` | `int` |  |
| <a name="fld-limits.maxpolygons"></a>`maxPolygons` | `int` |  |
| <a name="fld-limits.maxpolygonarity"></a>`maxPolygonArity` | `int` |  |
| <a name="fld-limits.maxattributes"></a>`maxAttributes` | `int` |  |
| <a name="fld-limits.maxmorphtargets"></a>`maxMorphTargets` | `int` |  |
| <a name="fld-limits.maxscenenodes"></a>`maxSceneNodes` | `int` |  |
| <a name="fld-limits.maxscenedepth"></a>`maxSceneDepth` | `int` |  |
| <a name="fld-limits.maxbuffers"></a>`maxBuffers` | `int` |  |
| <a name="fld-limits.maxbvhdepth"></a>`maxBvhDepth` | `int` |  |
| <a name="fld-limits.maxoctreedepth"></a>`maxOctreeDepth` | `int` |  |
| <a name="fld-limits.maxcsgtriangles"></a>`maxCsgTriangles` | `int` |  |
| <a name="fld-limits.maxvoxelcells"></a>`maxVoxelCells` | `int` |  |

## Preset budgets

### <a name="val-default"></a>`default`

```sml
val default : limits
```

Balanced default safety limits suitable for desktop and server asset processing.

### <a name="val-strict"></a>`strict`

```sml
val strict : limits
```

Conservative limits intended for untrusted network or sandboxed uploads.

### <a name="val-permissive"></a>`permissive`

```sml
val permissive : limits
```

Raised limits for large scientific, photogrammetry, or high-poly CAD meshes.

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

Unbounded limits (only bounded by host memory) for trusted local offline tools.

## Validation and pre-allocation guard helpers

### <a name="val-validate"></a>`validate`

```sml
val validate : limits -> unit
```

`validate lim` checks that every cap in `lim` is strictly positive (`> 0`).

**Raises** [`MeshError.MeshError`](../sig/MESH_ERROR.md#exn-mesherror) with `LimitExceeded` if any cap is `<= 0`.

### <a name="val-checkvertices"></a>`checkVertices`

```sml
val checkVertices : limits * int -> unit
```

`checkVertices (lim, n)` raises [`MeshError.LimitExceeded`](../sig/MESH_ERROR.md#con-limitexceeded) if `n < 0` or `n > #maxVertices lim`.

### <a name="val-checktriangles"></a>`checkTriangles`

```sml
val checkTriangles : limits * int -> unit
```

`checkTriangles (lim, n)` raises [`MeshError.LimitExceeded`](../sig/MESH_ERROR.md#con-limitexceeded) if `n < 0` or `n > #maxTriangles lim`.

### <a name="val-checkpolygons"></a>`checkPolygons`

```sml
val checkPolygons : limits * int -> unit
```

`checkPolygons (lim, n)` raises [`MeshError.LimitExceeded`](../sig/MESH_ERROR.md#con-limitexceeded) if `n < 0` or `n > #maxPolygons lim`.

### <a name="val-checkpolygonarity"></a>`checkPolygonArity`

```sml
val checkPolygonArity : limits * int -> unit
```

`checkPolygonArity (lim, arity)` raises [`MeshError.LimitExceeded`](../sig/MESH_ERROR.md#con-limitexceeded) if `arity < 3` or `arity > #maxPolygonArity lim`.

### <a name="val-checkscenedepth"></a>`checkSceneDepth`

```sml
val checkSceneDepth : limits * int -> unit
```

`checkSceneDepth (lim, depth)` raises [`MeshError.LimitExceeded`](../sig/MESH_ERROR.md#con-limitexceeded) if `depth < 0` or `depth > #maxSceneDepth lim`.

### <a name="val-checkvoxelcells"></a>`checkVoxelCells`

```sml
val checkVoxelCells : limits * int * int * int -> unit
```

`checkVoxelCells (lim, nx, ny, nz)` checks overflow-safe `nx * ny * nz <= #maxVoxelCells lim`.

---

<sub>Generated by runedoc from lib/mesh/mesh\_limits\_sig.sml; do not edit.</sub>
