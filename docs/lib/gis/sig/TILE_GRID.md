# signature TILE_GRID

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **TILE_GRID**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/gis/tile\_grid\_sig.sml](../../../../lib/gis/tile_grid_sig.sml) |

## Synopsis

```sml
signature TILE_GRID
structure TileGrid :> TILE_GRID
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TileGrid`](../str/TileGrid.md) | Web Mercator Slippy Map (XYZ/TMS/Quadkey), Open Location Code (Plus Codes), and Military Grid Reference System (MGRS/UTM/UPS) for `lib/gis` (docs/plans/lib/gis.md, M8). | [lib/gis/tile\_grid.sml](../../../../lib/gis/tile_grid.sml) |

Web Mercator Slippy Map (XYZ/TMS/Quadkey), Open Location Code (Plus Codes),
and Military Grid Reference System (MGRS/UTM/UPS) for `lib/gis`.

## Contents

[Web Mercator Slippy Map (XYZ / TMS / Quadkey)](#web-mercator-slippy-map-xyz--tms--quadkey) &middot;
[Open Location Code (Plus Codes)](#open-location-code-plus-codes) &middot;
[Military Grid Reference System (MGRS / UTM / UPS)](#military-grid-reference-system-mgrs--utm--ups)

## Interface

<pre>
signature TILE_GRID =
sig
  type <a href="#type-tile">tile</a> = {
    <a href="#fld-tile.z">z</a> : int,
    <a href="#fld-tile.x">x</a> : int,
    <a href="#fld-tile.y">y</a> : int
  }
  val <a href="#val-lonlattotile">lonLatToTile</a> : int -&gt; real * real -&gt; tile
  val <a href="#val-tiletobounds">tileToBounds</a> : tile -&gt; GeoGeom.bbox
  val <a href="#val-tiletopolygon">tileToPolygon</a> : tile -&gt; GeoGeom.t
  val <a href="#val-xyztotms">xyzToTms</a> : tile -&gt; tile
  val <a href="#val-tmstoxyz">tmsToXyz</a> : tile -&gt; tile
  val <a href="#val-tiletoquadkey">tileToQuadkey</a> : tile -&gt; string
  val <a href="#val-quadkeytotile">quadkeyToTile</a> : string -&gt; tile
  val <a href="#val-tilesforbounds">tilesForBounds</a> : int -&gt; GeoGeom.bbox -&gt; tile vector
  val <a href="#val-tilesforboundswith">tilesForBoundsWith</a> : GisLimits.limits -&gt; int -&gt; GeoGeom.bbox -&gt; tile vector
  type <a href="#type-olc_area">olc_area</a> = {
    <a href="#fld-olc_area.londeg">lonDeg</a> : real,
    <a href="#fld-olc_area.latdeg">latDeg</a> : real,
    <a href="#fld-olc_area.bbox">bbox</a> : GeoGeom.bbox,
    <a href="#fld-olc_area.codelength">codeLength</a> : int
  }
  val <a href="#val-encodeolc">encodeOlc</a> : int -&gt; real * real -&gt; string
  val <a href="#val-decodeolc">decodeOlc</a> : string -&gt; olc_area
  val <a href="#val-isvalidolc">isValidOlc</a> : string -&gt; bool
  val <a href="#val-isfullolc">isFullOlc</a> : string -&gt; bool
  val <a href="#val-isshortolc">isShortOlc</a> : string -&gt; bool
  val <a href="#val-shortenolc">shortenOlc</a> : string * (real * real) -&gt; string
  val <a href="#val-recovernearestolc">recoverNearestOlc</a> : string * (real * real) -&gt; string
  type <a href="#type-utm_coord">utm_coord</a> = {
    <a href="#fld-utm_coord.zone">zone</a> : int,
    <a href="#fld-utm_coord.isnorth">isNorth</a> : bool,
    <a href="#fld-utm_coord.band">band</a> : char,
    <a href="#fld-utm_coord.easting">easting</a> : real,
    <a href="#fld-utm_coord.northing">northing</a> : real
  }
  type <a href="#type-mgrs_decoded">mgrs_decoded</a> = {
    <a href="#fld-mgrs_decoded.londeg">lonDeg</a> : real,
    <a href="#fld-mgrs_decoded.latdeg">latDeg</a> : real,
    <a href="#fld-mgrs_decoded.bbox">bbox</a> : GeoGeom.bbox,
    <a href="#fld-mgrs_decoded.precision">precision</a> : int
  }
  val <a href="#val-encodemgrs">encodeMgrs</a> : int -&gt; real * real -&gt; string
  val <a href="#val-decodemgrs">decodeMgrs</a> : string -&gt; mgrs_decoded
  val <a href="#val-fromutm">fromUtm</a> : int -&gt; {<a href="#fld-fromutm.zone">zone</a> : int, <a href="#fld-fromutm.isnorth">isNorth</a> : bool, <a href="#fld-fromutm.easting">easting</a> : real, <a href="#fld-fromutm.northing">northing</a> : real} -&gt; string
  val <a href="#val-toutm">toUtm</a> : string -&gt; utm_coord
end
</pre>

## Web Mercator Slippy Map (XYZ / TMS / Quadkey)

### <a name="type-tile"></a>`tile`

```sml
type tile = {
  z : int,
  x : int,
  y : int
}
```

Slippy Map tile coordinate `{z, x, y}` at zoom level `z` in `0..29`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tile.z"></a>`z` | `int` |  |
| <a name="fld-tile.x"></a>`x` | `int` |  |
| <a name="fld-tile.y"></a>`y` | `int` |  |

### <a name="val-lonlattotile"></a>`lonLatToTile`

```sml
val lonLatToTile : int -> real * real -> tile
```

`lonLatToTile zoom (lonDeg, latDeg)` maps WGS84 degrees to the containing XYZ tile at `zoom`.

Clamps latitude to Web Mercator bounds `+/-85.05112877980659` and wraps longitude into `[-180, 180)`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `zoom` is outside `0..29` or coordinates are invalid.

**Example** `lonLatToTile 0 (0.0, 0.0) = {z = 0, x = 0, y = 0}`

### <a name="val-tiletobounds"></a>`tileToBounds`

```sml
val tileToBounds : tile -> GeoGeom.bbox
```

`tileToBounds tile` returns the WGS84 degree bounding box `{minX, minY, maxX, maxY}` of `tile`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `tile` indices are out of range for `z`.

**Example** `let val b = tileToBounds {z = 0, x = 0, y = 0} in Real.abs (#minX b + 180.0) < 1.0e~9 andalso Real.abs (#maxX b - 180.0) < 1.0e~9 end`

### <a name="val-tiletopolygon"></a>`tileToPolygon`

```sml
val tileToPolygon : tile -> GeoGeom.t
```

`tileToPolygon tile` returns the WGS84 `SRID = SOME 4326` polygon boundary of `tile`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `tile` is invalid.

**Example** `GeoGeom.geomTypeName (tileToPolygon {z = 1, x = 0, y = 0}) = "Polygon"`

### <a name="val-xyztotms"></a>`xyzToTms`

```sml
val xyzToTms : tile -> tile
```

`xyzToTms tile` converts an XYZ top-down tile coordinate to a TMS bottom-up tile coordinate.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `tile` is invalid.

**Example** `xyzToTms {z = 2, x = 1, y = 0} = {z = 2, x = 1, y = 3}`

### <a name="val-tmstoxyz"></a>`tmsToXyz`

```sml
val tmsToXyz : tile -> tile
```

`tmsToXyz tile` converts a TMS bottom-up tile coordinate to an XYZ top-down tile coordinate.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `tile` is invalid.

**Example** `tmsToXyz {z = 2, x = 1, y = 3} = {z = 2, x = 1, y = 0}`

### <a name="val-tiletoquadkey"></a>`tileToQuadkey`

```sml
val tileToQuadkey : tile -> string
```

`tileToQuadkey tile` encodes an XYZ tile into a Bing Maps Quadkey string of length `z`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `tile` is invalid.

**Example** `tileToQuadkey {z = 3, x = 3, y = 5} = "213"`

### <a name="val-quadkeytotile"></a>`quadkeyToTile`

```sml
val quadkeyToTile : string -> tile
```

`quadkeyToTile qk` decodes a Bing Maps Quadkey string (digits `'0'..'3'`, length `0..29`) to an XYZ tile.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `qk` contains invalid characters or is too long.

**Example** `quadkeyToTile "213" = {z = 3, x = 3, y = 5}`

### <a name="val-tilesforbounds"></a>`tilesForBounds`

```sml
val tilesForBounds : int -> GeoGeom.bbox -> tile vector
```

`tilesForBounds zoom bbox` returns all XYZ tiles at `zoom` intersecting `bbox`.

Enforces [`GisLimits.defaults`](../sig/GIS_LIMITS.md#val-defaults) (`#maxGridCells`).

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell`, `InvalidGeometry`, or `LimitExceeded`.

**Example** `Vector.length (tilesForBounds 1 {minX = ~10.0, minY = ~10.0, maxX = 10.0, maxY = 10.0}) = 4`

### <a name="val-tilesforboundswith"></a>`tilesForBoundsWith`

```sml
val tilesForBoundsWith : GisLimits.limits -> int -> GeoGeom.bbox -> tile vector
```

`tilesForBoundsWith lim zoom bbox` returns intersecting XYZ tiles under explicit limits `lim`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell`, `InvalidGeometry`, or `LimitExceeded`.

## Open Location Code (Plus Codes)

### <a name="type-olc_area"></a>`olc_area`

```sml
type olc_area = {
  lonDeg : real,
  latDeg : real,
  bbox : GeoGeom.bbox,
  codeLength : int
}
```

Decoded Open Location Code bounds, center, and code length.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-olc_area.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-olc_area.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-olc_area.bbox"></a>`bbox` | `GeoGeom.bbox` |  |
| <a name="fld-olc_area.codelength"></a>`codeLength` | `int` |  |

### <a name="val-encodeolc"></a>`encodeOlc`

```sml
val encodeOlc : int -> real * real -> string
```

`encodeOlc codeLength (lonDeg, latDeg)` encodes WGS84 `(lonDeg, latDeg)` as an Open Location Code.

`codeLength` must be `2`, `4`, `6`, `8`, `10`, or `11..15`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` on invalid `codeLength` or coordinates.

**Example** `encodeOlc 10 (8.536111, 47.365590) = "8FVC9G8P+6C"`

### <a name="val-decodeolc"></a>`decodeOlc`

```sml
val decodeOlc : string -> olc_area
```

`decodeOlc code` decodes a full Open Location Code into center, bounding box, and code length.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `code` is invalid or not a full code.

**Example** `let val a = decodeOlc "8FVC9G8F+6X" in Real.abs (#latDeg a - 47.3655) < 0.001 end`

### <a name="val-isvalidolc"></a>`isValidOlc`

```sml
val isValidOlc : string -> bool
```

`isValidOlc code` returns `true` iff `code` is syntactically a valid full or short Open Location Code.

**Example** `isValidOlc "8FVC9G8F+6X" andalso isValidOlc "9G8F+6X" andalso not (isValidOlc "INVALID")`

### <a name="val-isfullolc"></a>`isFullOlc`

```sml
val isFullOlc : string -> bool
```

`isFullOlc code` returns `true` iff `code` is a valid full Open Location Code.

**Example** `isFullOlc "8FVC9G8F+6X" andalso not (isFullOlc "9G8F+6X")`

### <a name="val-isshortolc"></a>`isShortOlc`

```sml
val isShortOlc : string -> bool
```

`isShortOlc code` returns `true` iff `code` is a valid shortened Open Location Code.

**Example** `isShortOlc "9G8F+6X" andalso not (isShortOlc "8FVC9G8F+6X")`

### <a name="val-shortenolc"></a>`shortenOlc`

```sml
val shortenOlc : string * (real * real) -> string
```

`shortenOlc (code, (refLonDeg, refLatDeg))` trims leading characters of a full OLC near `(refLonDeg, refLatDeg)`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `code` is not a valid full non-padded OLC.

**Example** `shortenOlc ("8FVC9G8F+6X", (8.54, 47.37)) = "9G8F+6X"`

### <a name="val-recovernearestolc"></a>`recoverNearestOlc`

```sml
val recoverNearestOlc : string * (real * real) -> string
```

`recoverNearestOlc (shortCode, (refLonDeg, refLatDeg))` recovers the full OLC nearest to `(refLonDeg, refLatDeg)`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `shortCode` is invalid or reference coordinates are invalid.

**Example** `recoverNearestOlc ("9G8F+6X", (8.54, 47.37)) = "8FVC9G8F+6X"`

## Military Grid Reference System (MGRS / UTM / UPS)

### <a name="type-utm_coord"></a>`utm_coord`

```sml
type utm_coord = {
  zone : int,
  isNorth : bool,
  band : char,
  easting : real,
  northing : real
}
```

UTM or UPS projected grid coordinate (`zone = 0` denotes UPS polar zones `A/B/Y/Z`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-utm_coord.zone"></a>`zone` | `int` |  |
| <a name="fld-utm_coord.isnorth"></a>`isNorth` | `bool` |  |
| <a name="fld-utm_coord.band"></a>`band` | `char` |  |
| <a name="fld-utm_coord.easting"></a>`easting` | `real` |  |
| <a name="fld-utm_coord.northing"></a>`northing` | `real` |  |

### <a name="type-mgrs_decoded"></a>`mgrs_decoded`

```sml
type mgrs_decoded = {
  lonDeg : real,
  latDeg : real,
  bbox : GeoGeom.bbox,
  precision : int
}
```

Decoded MGRS cell center, approximate degree bounding box, and precision digits `0..5`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mgrs_decoded.londeg"></a>`lonDeg` | `real` |  |
| <a name="fld-mgrs_decoded.latdeg"></a>`latDeg` | `real` |  |
| <a name="fld-mgrs_decoded.bbox"></a>`bbox` | `GeoGeom.bbox` |  |
| <a name="fld-mgrs_decoded.precision"></a>`precision` | `int` |  |

### <a name="val-encodemgrs"></a>`encodeMgrs`

```sml
val encodeMgrs : int -> real * real -> string
```

`encodeMgrs precision (lonDeg, latDeg)` encodes WGS84 `(lonDeg, latDeg)` into an MGRS grid string.

`precision` is `0..5` (100 km down to 1 m). Handles Norway `32V`, Svalbard `31X/33X/35X/37X`, and UPS `A/B/Y/Z`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` on invalid precision or coordinates.

**Example** `encodeMgrs 5 (0.0, 0.0) = "31NAA6602100000"`

### <a name="val-decodemgrs"></a>`decodeMgrs`

```sml
val decodeMgrs : string -> mgrs_decoded
```

`decodeMgrs mgrs` decodes an MGRS string to its WGS84 center `(lonDeg, latDeg)`, bounding box, and precision.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` on malformed or out-of-domain MGRS strings.

**Example** `let val d = decodeMgrs "31NAA6602100000" in Real.abs (#lonDeg d) < 1.0e~4 andalso Real.abs (#latDeg d) < 1.0e~4 end`

### <a name="val-fromutm"></a>`fromUtm`

```sml
val fromUtm : int -> {zone : int, isNorth : bool, easting : real, northing : real} -> string
```

`fromUtm precision {zone, isNorth, easting, northing}` formats a UTM (`1..60`) or UPS (`0`) coordinate as MGRS.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` on invalid precision, zone, or coordinates.

**Example** `fromUtm 5 {zone = 31, isNorth = true, easting = 500000.0, northing = 0.0} = "31NEA0000000000"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromutm.zone"></a>`zone` | `int` |  |
| <a name="fld-fromutm.isnorth"></a>`isNorth` | `bool` |  |
| <a name="fld-fromutm.easting"></a>`easting` | `real` |  |
| <a name="fld-fromutm.northing"></a>`northing` | `real` |  |

### <a name="val-toutm"></a>`toUtm`

```sml
val toUtm : string -> utm_coord
```

`toUtm mgrs` converts an MGRS string into UTM (`zone` `1..60`) or UPS (`zone = 0`) coordinates.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` on malformed MGRS strings.

**Example** `let val u = toUtm "31NEA0000000000" in #zone u = 31 andalso Real.abs (#easting u - 500000.0) < 1.0 end`

## See also

[`GEOHASH`](../sig/GEOHASH.md), [`PROJ`](../sig/PROJ.md), [`CRS`](../sig/CRS.md), [`GEO_GEOM`](../sig/GEO_GEOM.md)

---

<sub>Generated by runedoc from lib/gis/tile\_grid\_sig.sml; do not edit.</sub>
