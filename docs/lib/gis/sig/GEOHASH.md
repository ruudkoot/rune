# signature GEOHASH

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEOHASH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/gis/geohash\_sig.sml](../../../../lib/gis/geohash_sig.sml) |

## Synopsis

```sml
signature GEOHASH
structure Geohash :> GEOHASH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Geohash`](../str/Geohash.md) | Base32 and 64-bit integer Geohash spatial encoding, neighbors, hierarchy, and polygon covering for `lib/gis` (docs/plans/lib/gis.md, M8). | [lib/gis/geohash.sml](../../../../lib/gis/geohash.sml) |

Base32 and 64-bit integer Geohash spatial encoding, neighbors, hierarchy,
and polygon covering for `lib/gis`.

## Contents

[Base32 Geohash encoding and decoding](#base32-geohash-encoding-and-decoding) &middot;
[Hierarchy and neighbors](#hierarchy-and-neighbors) &middot;
[64-bit integer Geohash](#64-bit-integer-geohash) &middot;
[Polygon and bounding-box covering](#polygon-and-bounding-box-covering)

## Interface

<pre>
signature GEOHASH =
sig
  datatype <a href="#type-direction">direction</a> =
      <a href="#con-n">N</a>
    | <a href="#con-ne">NE</a>
    | <a href="#con-e">E</a>
    | <a href="#con-se">SE</a>
    | <a href="#con-s">S</a>
    | <a href="#con-sw">SW</a>
    | <a href="#con-w">W</a>
    | <a href="#con-nw">NW</a>
  type <a href="#type-decoded">decoded</a> = {
    <a href="#fld-decoded.londeg">lonDeg</a> : real,
    <a href="#fld-decoded.latdeg">latDeg</a> : real,
    <a href="#fld-decoded.lonerrdeg">lonErrDeg</a> : real,
    <a href="#fld-decoded.laterrdeg">latErrDeg</a> : real,
    <a href="#fld-decoded.bbox">bbox</a> : GeoGeom.bbox
  }
  type <a href="#type-neighbors_record">neighbors_record</a> = {
    <a href="#fld-neighbors_record.n">n</a> : string,
    <a href="#fld-neighbors_record.ne">ne</a> : string,
    <a href="#fld-neighbors_record.e">e</a> : string,
    <a href="#fld-neighbors_record.se">se</a> : string,
    <a href="#fld-neighbors_record.s">s</a> : string,
    <a href="#fld-neighbors_record.sw">sw</a> : string,
    <a href="#fld-neighbors_record.w">w</a> : string,
    <a href="#fld-neighbors_record.nw">nw</a> : string
  }
  val <a href="#val-encode">encode</a> : int -&gt; real * real -&gt; string
  val <a href="#val-isvalid">isValid</a> : string -&gt; bool
  val <a href="#val-bounds">bounds</a> : string -&gt; GeoGeom.bbox
  val <a href="#val-decode">decode</a> : string -&gt; decoded
  val <a href="#val-decodepoint">decodePoint</a> : string -&gt; real * real
  val <a href="#val-parent">parent</a> : string -&gt; string
  val <a href="#val-children">children</a> : string -&gt; string vector
  val <a href="#val-neighbor">neighbor</a> : string * direction -&gt; string
  val <a href="#val-neighbors">neighbors</a> : string -&gt; neighbors_record
  val <a href="#val-encodeint">encodeInt</a> : int -&gt; real * real -&gt; Word64.word
  val <a href="#val-boundsint">boundsInt</a> : int -&gt; Word64.word -&gt; GeoGeom.bbox
  val <a href="#val-decodeint">decodeInt</a> : int -&gt; Word64.word -&gt; decoded
  val <a href="#val-decodeintpoint">decodeIntPoint</a> : int -&gt; Word64.word -&gt; real * real
  val <a href="#val-toword64">toWord64</a> : string -&gt; Word64.word
  val <a href="#val-fromword64">fromWord64</a> : int -&gt; Word64.word -&gt; string
  val <a href="#val-coverbbox">coverBbox</a> : int -&gt; GeoGeom.bbox -&gt; string vector
  val <a href="#val-coverpolygon">coverPolygon</a> : int * GeoGeom.t -&gt; string vector
  val <a href="#val-coverpolygonwith">coverPolygonWith</a> : GisLimits.limits -&gt; int * GeoGeom.t -&gt; string vector
end
</pre>

### <a name="type-direction"></a>`direction`

```sml
datatype direction =
    N
  | NE
  | E
  | SE
  | S
  | SW
  | W
  | NW
```

Cardinal and intercardinal neighbor directions on the Geohash grid.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-n"></a>`N` |  |  |
| <a name="con-ne"></a>`NE` |  |  |
| <a name="con-e"></a>`E` |  |  |
| <a name="con-se"></a>`SE` |  |  |
| <a name="con-s"></a>`S` |  |  |
| <a name="con-sw"></a>`SW` |  |  |
| <a name="con-w"></a>`W` |  |  |
| <a name="con-nw"></a>`NW` |  |  |

### <a name="type-decoded"></a>`decoded`

```sml
type decoded = {
  lonDeg : real,
  latDeg : real,
  lonErrDeg : real,
  latErrDeg : real,
  bbox : GeoGeom.bbox
}
```

Decoded Geohash cell center, half-extents, and bounding box in degrees.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decoded.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-decoded.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-decoded.lonerrdeg"></a>`lonErrDeg` | `real` |  |
| <a name="fld-decoded.laterrdeg"></a>`latErrDeg` | `real` |  |
| <a name="fld-decoded.bbox"></a>`bbox` | `GeoGeom.bbox` |  |

### <a name="type-neighbors_record"></a>`neighbors_record`

```sml
type neighbors_record = {
  n : string,
  ne : string,
  e : string,
  se : string,
  s : string,
  sw : string,
  w : string,
  nw : string
}
```

Eight adjacent Geohash cells surrounding a cell.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-neighbors_record.n"></a>`n` | `string` |  |
| <a name="fld-neighbors_record.ne"></a>`ne` | `string` |  |
| <a name="fld-neighbors_record.e"></a>`e` | `string` |  |
| <a name="fld-neighbors_record.se"></a>`se` | `string` |  |
| <a name="fld-neighbors_record.s"></a>`s` | `string` |  |
| <a name="fld-neighbors_record.sw"></a>`sw` | `string` |  |
| <a name="fld-neighbors_record.w"></a>`w` | `string` |  |
| <a name="fld-neighbors_record.nw"></a>`nw` | `string` |  |

## Base32 Geohash encoding and decoding

### <a name="val-encode"></a>`encode`

```sml
val encode : int -> real * real -> string
```

`encode precision (lonDeg, latDeg)` encodes `(lonDeg, latDeg)` to a Base32 Geohash of length `precision`.

Precision must be in `1..18`. Longitudes wrap into `[-180, 180]` and latitudes must be in `[-90, 90]`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` on invalid precision or non-finite/out-of-range coordinates.

**Example** `encode 9 (~122.4194, 37.7749) = "9q8yyk8yt"`

### <a name="val-isvalid"></a>`isValid`

```sml
val isValid : string -> bool
```

`isValid hash` returns `true` iff `hash` is a non-empty valid Base32 Geohash of length at most `18`.

**Example** `isValid "u4pruydqqvj" andalso not (isValid "invalid!")`

### <a name="val-bounds"></a>`bounds`

```sml
val bounds : string -> GeoGeom.bbox
```

`bounds hash` returns the exact WGS84 degree bounding box `{minX, minY, maxX, maxY}` of `hash`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `hash` is empty, too long, or contains invalid characters.

**Example** `let val b = bounds "ezs42" in #minX b < ~5.0 andalso #maxY b > 42.0 end`

### <a name="val-decode"></a>`decode`

```sml
val decode : string -> decoded
```

`decode hash` returns the center point, half-widths, and bounding box of `hash`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `hash` is invalid.

**Example** `let val d = decode "ezs42" in Real.abs (#latDeg d - 42.605) < 0.01 andalso Real.abs (#lonDeg d + 5.603) < 0.01 end`

### <a name="val-decodepoint"></a>`decodePoint`

```sml
val decodePoint : string -> real * real
```

`decodePoint hash` returns the center `(lonDeg, latDeg)` of `hash`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `hash` is invalid.

**Example** `let val (lon, lat) = decodePoint "9q8yyk8yt" in Real.abs (lon + 122.4194) < 0.001 andalso Real.abs (lat - 37.7749) < 0.001 end`

## Hierarchy and neighbors

### <a name="val-parent"></a>`parent`

```sml
val parent : string -> string
```

`parent hash` returns the prefix Geohash one precision level coarser than `hash`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `hash` is invalid or has length `1`.

**Example** `parent "9q8yy" = "9q8y"`

### <a name="val-children"></a>`children`

```sml
val children : string -> string vector
```

`children hash` returns all 32 Base32 child Geohashes of `hash` in canonical alphabet order.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `hash` is invalid or already at maximum length `18`.

**Example** `Vector.length (children "9q8y") = 32`

### <a name="val-neighbor"></a>`neighbor`

```sml
val neighbor : string * direction -> string
```

`neighbor (hash, dir)` returns the adjacent Geohash cell in direction `dir`.

Wraps east/west across the antimeridian and reflects across the poles.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `hash` is invalid.

**Example** `neighbor ("ezs42", N) = "ezs48"`

### <a name="val-neighbors"></a>`neighbors`

```sml
val neighbors : string -> neighbors_record
```

`neighbors hash` returns all 8 adjacent Geohash cells around `hash`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `hash` is invalid.

**Example** `#n (neighbors "ezs42") = "ezs48"`

## 64-bit integer Geohash

### <a name="val-encodeint"></a>`encodeInt`

```sml
val encodeInt : int -> real * real -> Word64.word
```

`encodeInt bitDepth (lonDeg, latDeg)` encodes `(lonDeg, latDeg)` into `bitDepth` interleaved bits in [`Word64.word`](../../basis/sig/WORD.md#type-word).

`bitDepth` must be in `1..64`. Longitude and latitude bits alternate MSB-first (longitude bit first).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` on invalid `bitDepth` or coordinates.

**Example** `encodeInt 45 (~122.4194, 37.7749) = toWord64 "9q8yyk8yt"`

### <a name="val-boundsint"></a>`boundsInt`

```sml
val boundsInt : int -> Word64.word -> GeoGeom.bbox
```

`boundsInt bitDepth code` decodes a `bitDepth`\-bit integer Geohash to its degree bounding box.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `bitDepth` is outside `1..64`.

### <a name="val-decodeint"></a>`decodeInt`

```sml
val decodeInt : int -> Word64.word -> decoded
```

`decodeInt bitDepth code` decodes a `bitDepth`\-bit integer Geohash to center, errors, and bounding box.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `bitDepth` is outside `1..64`.

### <a name="val-decodeintpoint"></a>`decodeIntPoint`

```sml
val decodeIntPoint : int -> Word64.word -> real * real
```

`decodeIntPoint bitDepth code` returns the center `(lonDeg, latDeg)` of a `bitDepth`\-bit integer Geohash.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `bitDepth` is outside `1..64`.

### <a name="val-toword64"></a>`toWord64`

```sml
val toWord64 : string -> Word64.word
```

`toWord64 hash` packs a Base32 Geohash of length `1..12` into a [`Word64.word`](../../basis/sig/WORD.md#type-word) (`5 * len` bits).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `hash` is invalid or longer than `12`.

**Example** `fromWord64 9 (toWord64 "9q8yyk8yt") = "9q8yyk8yt"`

### <a name="val-fromword64"></a>`fromWord64`

```sml
val fromWord64 : int -> Word64.word -> string
```

`fromWord64 precision code` unpacks `5 * precision` bits from `code` into a Base32 Geohash (`1..12`).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `precision` is outside `1..12`.

## Polygon and bounding-box covering

### <a name="val-coverbbox"></a>`coverBbox`

```sml
val coverBbox : int -> GeoGeom.bbox -> string vector
```

`coverBbox precision bbox` returns all Geohashes of length `precision` intersecting `bbox`.

Enforces [`GisLimits.defaults`](../sig/GIS_LIMITS.md#val-defaults) (`#maxGridCells`).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell`, `InvalidGeometry`, or `LimitExceeded`.

**Example** `Vector.length (coverBbox 3 {minX = ~0.5, minY = 51.0, maxX = 0.5, maxY = 52.0}) >= 1`

### <a name="val-coverpolygon"></a>`coverPolygon`

```sml
val coverPolygon : int * GeoGeom.t -> string vector
```

`coverPolygon (precision, geom)` returns all Geohashes of length `precision` intersecting `geom`.

Enforces [`GisLimits.defaults`](../sig/GIS_LIMITS.md#val-defaults) (`#maxGridCells`).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell`, `InvalidGeometry`, or `LimitExceeded`.

**Example** `Vector.length (coverPolygon (4, Wkt.fromString "POLYGON ((0 0, 0.5 0, 0.5 0.5, 0 0.5, 0 0))")) >= 1`

### <a name="val-coverpolygonwith"></a>`coverPolygonWith`

```sml
val coverPolygonWith : GisLimits.limits -> int * GeoGeom.t -> string vector
```

`coverPolygonWith lim (precision, geom)` returns Geohashes covering `geom` under explicit limits `lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell`, `InvalidGeometry`, or `LimitExceeded`.

## See also

[`TILE_GRID`](../sig/TILE_GRID.md), [`S2_CELL`](../sig/S2_CELL.md), [`H3`](../sig/H3.md), [`GEO_INDEX`](../sig/GEO_INDEX.md)

---

<sub>Generated by runedoc from lib/gis/geohash\_sig.sml; do not edit.</sub>
