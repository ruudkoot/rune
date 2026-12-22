# signature GEO_BUFFER

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_BUFFER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/gis/geo\_buffer\_sig.sml](../../../../lib/gis/geo_buffer_sig.sml) |

## Synopsis

```sml
signature GEO_BUFFER
structure GeoBuffer :> GEO_BUFFER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoBuffer`](../str/GeoBuffer.md) | Planar offset-curve buffering and erosion engine (docs/plans/lib/gis.md, M4). | [lib/gis/geo\_buffer.sml](../../../../lib/gis/geo_buffer.sml) |

Planar offset-curve buffering and erosion engine supporting round, flat,
and square end caps, round, mitre, and bevel joins, and single-sided buffers.

## Interface

<pre>
signature GEO_BUFFER =
sig
  datatype <a href="#type-cap_style">cap_style</a> =
      <a href="#con-capround">CapRound</a>
    | <a href="#con-capflat">CapFlat</a>
    | <a href="#con-capsquare">CapSquare</a>
  datatype <a href="#type-join_style">join_style</a> =
      <a href="#con-joinround">JoinRound</a>
    | <a href="#con-joinmitre">JoinMitre</a> of real
    | <a href="#con-joinbevel">JoinBevel</a>
  type <a href="#type-params">params</a> = {
    <a href="#fld-params.quadrantsegments">quadrantSegments</a> : int,
    <a href="#fld-params.cap">cap</a> : cap_style,
    <a href="#fld-params.join">join</a> : join_style,
    <a href="#fld-params.singlesided">singleSided</a> : bool
  }
  val <a href="#val-defaultparams">defaultParams</a> : params
  val <a href="#val-buffer">buffer</a> : real * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-bufferwith">bufferWith</a> : params * real * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-bufferwithlimits">bufferWithLimits</a> : GisLimits.limits -&gt; params * real * GeoGeom.t -&gt; GeoGeom.t
end
</pre>

### <a name="type-cap_style"></a>`cap_style`

```sml
datatype cap_style =
    CapRound
  | CapFlat
  | CapSquare
```

End-cap geometry style applied to open line endpoints and points.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-capround"></a>`CapRound` |  | Semicircular cap of radius `\|dist\|`. |
| <a name="con-capflat"></a>`CapFlat` |  | Butt cap flush with the endpoint normal. |
| <a name="con-capsquare"></a>`CapSquare` |  | Square cap extending `\|dist\|` beyond the endpoint. |

### <a name="type-join_style"></a>`join_style`

```sml
datatype join_style =
    JoinRound
  | JoinMitre of real
  | JoinBevel
```

Corner join style applied between consecutive segments.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-joinround"></a>`JoinRound` |  | Circular arc join of radius `\|dist\|`. |
| <a name="con-joinmitre"></a>`JoinMitre` | `real` | Mitred corner clamped at mitre-limit ratio. |
| <a name="con-joinbevel"></a>`JoinBevel` |  | Straight bevel join connecting segment offsets. |

### <a name="type-params"></a>`params`

```sml
type params = {
  quadrantSegments : int,
  cap : cap_style,
  join : join_style,
  singleSided : bool
}
```

Buffer configuration parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-params.quadrantsegments"></a>`quadrantSegments` | `int` |  |
| <a name="fld-params.cap"></a>`cap` | `cap_style` |  |
| <a name="fld-params.join"></a>`join` | `join_style` |  |
| <a name="fld-params.singlesided"></a>`singleSided` | `bool` |  |

### <a name="val-defaultparams"></a>`defaultParams`

```sml
val defaultParams : params
```

Default buffer parameters (`quadrantSegments = 8`, [`CapRound`](#con-capround), [`JoinRound`](#con-joinround), `singleSided = false`).

**Example** `#quadrantSegments defaultParams = 8`

### <a name="val-buffer"></a>`buffer`

```sml
val buffer : real * GeoGeom.t -> GeoGeom.t
```

`buffer (dist, g)` computes the planar buffer of `g` at distance `dist` using [`defaultParams`](#val-defaultparams).

Positive distances expand geometries; negative distances erode polygons.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` or `LimitExceeded`.

**Example** `Real.abs (GeoTopo.area (buffer (1.0, Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))")) - (12.0 + Math.pi)) < 0.1`

### <a name="val-bufferwith"></a>`bufferWith`

```sml
val bufferWith : params * real * GeoGeom.t -> GeoGeom.t
```

`bufferWith (ps, dist, g)` computes the planar buffer of `g` using explicit parameters `ps`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` or `LimitExceeded`.

**Example** `Real.abs (GeoTopo.area (bufferWith ({quadrantSegments = 4, cap = CapFlat, join = JoinBevel, singleSided = false}, 1.0, Wkt.fromString "LINESTRING (0 0, 3 0)")) - 6.0) < 1.0e~9`

### <a name="val-bufferwithlimits"></a>`bufferWithLimits`

```sml
val bufferWithLimits : GisLimits.limits -> params * real * GeoGeom.t -> GeoGeom.t
```

`bufferWithLimits lim (ps, dist, g)` computes the buffer under explicit resource limits `lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` or `LimitExceeded`.

## See also

[`GEO_GEOM`](../sig/GEO_GEOM.md), [`GEO_OVERLAY`](../sig/GEO_OVERLAY.md), [`GIS_LIMITS`](../sig/GIS_LIMITS.md)

---

<sub>Generated by runedoc from lib/gis/geo\_buffer\_sig.sml; do not edit.</sub>
