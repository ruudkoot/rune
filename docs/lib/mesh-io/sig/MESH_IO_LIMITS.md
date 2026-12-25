# signature MESH_IO_LIMITS

[3D Asset and Mesh I/O](../README.md) &rsaquo; Graphics &rsaquo; **MESH_IO_LIMITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/mesh/io/mesh\_io\_limits\_sig.sml](../../../../lib/mesh/io/mesh_io_limits_sig.sml) |

## Synopsis

```sml
signature MESH_IO_LIMITS
structure MeshIoLimits :> MESH_IO_LIMITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshIoLimits`](../str/MeshIoLimits.md) |  | [lib/mesh/io/mesh\_io\_limits.sml](../../../../lib/mesh/io/mesh_io_limits.sml) |

Pre-allocation, decompression, and bitstream resource budgets for `lib/mesh/io`
codecs, wrapping core [`MeshLimits.limits`](../../mesh/sig/MESH_LIMITS.md#type-limits) with codec-specific byte, ZIP-entry,
and Draco symbol caps.

## Contents

[Types](#types) &middot;
[Preset budgets](#preset-budgets) &middot;
[Validation and pre-allocation guard helpers](#validation-and-pre-allocation-guard-helpers)

## Interface

<pre>
signature MESH_IO_LIMITS =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.core">core</a> : MeshLimits.limits,
    <a href="#fld-t.maxbufferbytes">maxBufferBytes</a> : IntInf.int,
    <a href="#fld-t.maxdecompressedbytes">maxDecompressedBytes</a> : IntInf.int,
    <a href="#fld-t.maxtexturebytes">maxTextureBytes</a> : IntInf.int,
    <a href="#fld-t.maxzipentries">maxZipEntries</a> : int,
    <a href="#fld-t.maxdracosymbols">maxDracoSymbols</a> : int
  }
  type <a href="#type-limits">limits</a> = t
  val <a href="#val-default">default</a> : t
  val <a href="#val-strict">strict</a> : t
  val <a href="#val-permissive">permissive</a> : t
  val <a href="#val-unlimited">unlimited</a> : t
  val <a href="#val-core">core</a> : t -&gt; MeshLimits.limits
  val <a href="#val-validate">validate</a> : t -&gt; unit
  val <a href="#val-checkvertices">checkVertices</a> : t * int -&gt; unit
  val <a href="#val-checktriangles">checkTriangles</a> : t * int -&gt; unit
  val <a href="#val-checkpolygons">checkPolygons</a> : t * int -&gt; unit
  val <a href="#val-checkpolygonarity">checkPolygonArity</a> : t * int -&gt; unit
  val <a href="#val-checkscenedepth">checkSceneDepth</a> : t * int -&gt; unit
  val <a href="#val-checkbufferbytes">checkBufferBytes</a> : t * IntInf.int -&gt; unit
  val <a href="#val-checkdecompressedbytes">checkDecompressedBytes</a> : t * IntInf.int -&gt; unit
  val <a href="#val-checkdracosymbols">checkDracoSymbols</a> : t * int -&gt; unit
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t = {
  core : MeshLimits.limits,
  maxBufferBytes : IntInf.int,
  maxDecompressedBytes : IntInf.int,
  maxTextureBytes : IntInf.int,
  maxZipEntries : int,
  maxDracoSymbols : int
}
```

Resource caps combining core mesh budgets with codec byte, ZIP-entry, and Draco symbol caps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.core"></a>`core` | `MeshLimits.limits` |  |
| <a name="fld-t.maxbufferbytes"></a>`maxBufferBytes` | `IntInf.int` |  |
| <a name="fld-t.maxdecompressedbytes"></a>`maxDecompressedBytes` | `IntInf.int` |  |
| <a name="fld-t.maxtexturebytes"></a>`maxTextureBytes` | `IntInf.int` |  |
| <a name="fld-t.maxzipentries"></a>`maxZipEntries` | `int` |  |
| <a name="fld-t.maxdracosymbols"></a>`maxDracoSymbols` | `int` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = t
```

Alias for [`t`](#type-t) matching [`MeshLimits.limits`](../../mesh/sig/MESH_LIMITS.md#type-limits).

## Preset budgets

### <a name="val-default"></a>`default`

```sml
val default : t
```

Balanced default safety limits suitable for desktop and server asset processing.

### <a name="val-strict"></a>`strict`

```sml
val strict : t
```

Conservative limits intended for untrusted network or sandboxed uploads.

### <a name="val-permissive"></a>`permissive`

```sml
val permissive : t
```

Raised limits for large scientific, photogrammetry, or high-poly CAD assets.

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : t
```

Unbounded limits (only bounded by host memory) for trusted local offline tools.

## Validation and pre-allocation guard helpers

### <a name="val-core"></a>`core`

```sml
val core : t -> MeshLimits.limits
```

`core lim` extracts the underlying [`MeshLimits.limits`](../../mesh/sig/MESH_LIMITS.md#type-limits) budget from `lim`.

### <a name="val-validate"></a>`validate`

```sml
val validate : t -> unit
```

`validate lim` checks that every core and codec cap in `lim` is strictly positive (`> 0`).

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `LimitExceeded` if any cap is `<= 0`.

### <a name="val-checkvertices"></a>`checkVertices`

```sml
val checkVertices : t * int -> unit
```

`checkVertices (lim, n)` raises [`MeshError.LimitExceeded`](../../mesh/sig/MESH_ERROR.md#con-limitexceeded) if `n < 0` or `n > #maxVertices (#core lim)`.

### <a name="val-checktriangles"></a>`checkTriangles`

```sml
val checkTriangles : t * int -> unit
```

`checkTriangles (lim, n)` raises [`MeshError.LimitExceeded`](../../mesh/sig/MESH_ERROR.md#con-limitexceeded) if `n < 0` or `n > #maxTriangles (#core lim)`.

### <a name="val-checkpolygons"></a>`checkPolygons`

```sml
val checkPolygons : t * int -> unit
```

`checkPolygons (lim, n)` raises [`MeshError.LimitExceeded`](../../mesh/sig/MESH_ERROR.md#con-limitexceeded) if `n < 0` or `n > #maxPolygons (#core lim)`.

### <a name="val-checkpolygonarity"></a>`checkPolygonArity`

```sml
val checkPolygonArity : t * int -> unit
```

`checkPolygonArity (lim, arity)` raises [`MeshError.LimitExceeded`](../../mesh/sig/MESH_ERROR.md#con-limitexceeded) if `arity < 3` or `arity > #maxPolygonArity (#core lim)`.

### <a name="val-checkscenedepth"></a>`checkSceneDepth`

```sml
val checkSceneDepth : t * int -> unit
```

`checkSceneDepth (lim, depth)` raises [`MeshError.LimitExceeded`](../../mesh/sig/MESH_ERROR.md#con-limitexceeded) if `depth < 0` or `depth > #maxSceneDepth (#core lim)`.

### <a name="val-checkbufferbytes"></a>`checkBufferBytes`

```sml
val checkBufferBytes : t * IntInf.int -> unit
```

`checkBufferBytes (lim, bytes)` raises [`MeshError.LimitExceeded`](../../mesh/sig/MESH_ERROR.md#con-limitexceeded) if `bytes < 0` or `bytes > #maxBufferBytes lim`.

### <a name="val-checkdecompressedbytes"></a>`checkDecompressedBytes`

```sml
val checkDecompressedBytes : t * IntInf.int -> unit
```

`checkDecompressedBytes (lim, bytes)` raises [`MeshError.LimitExceeded`](../../mesh/sig/MESH_ERROR.md#con-limitexceeded) if `bytes < 0` or `bytes > #maxDecompressedBytes lim`.

### <a name="val-checkdracosymbols"></a>`checkDracoSymbols`

```sml
val checkDracoSymbols : t * int -> unit
```

`checkDracoSymbols (lim, n)` raises [`MeshError.LimitExceeded`](../../mesh/sig/MESH_ERROR.md#con-limitexceeded) if `n < 0` or `n > #maxDracoSymbols lim`.

---

<sub>Generated by runedoc from lib/mesh/io/mesh\_io\_limits\_sig.sml; do not edit.</sub>
