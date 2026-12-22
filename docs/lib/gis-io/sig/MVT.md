# signature MVT

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **MVT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/gis/io/mvt\_sig.sml](../../../../lib/gis/io/mvt_sig.sml) |

## Synopsis

```sml
signature MVT
structure Mvt :> MVT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Mvt`](../str/Mvt.md) | Mapbox Vector Tiles (MVT) v2.1 encoder, decoder, and tile feature clipper (docs/plans/lib/gis.md, M11). | [lib/gis/io/mvt.sml](../../../../lib/gis/io/mvt.sml) |

Mapbox Vector Tiles (MVT) v2.1 encoder, decoder, and tile feature clipper
for `lib/gis/io`.

## Interface

<pre>
signature MVT =
sig
  datatype <a href="#type-prop_value">prop_value</a> =
      <a href="#con-stringval">StringVal</a> of string
    | <a href="#con-floatval">FloatVal</a> of real
    | <a href="#con-doubleval">DoubleVal</a> of real
    | <a href="#con-intval">IntVal</a> of IntInf.int
    | <a href="#con-uintval">UintVal</a> of IntInf.int
    | <a href="#con-sintval">SintVal</a> of IntInf.int
    | <a href="#con-boolval">BoolVal</a> of bool
  datatype <a href="#type-geom_type">geom_type</a> =
      <a href="#con-unknowngeom">UnknownGeom</a>
    | <a href="#con-pointgeom">PointGeom</a>
    | <a href="#con-linestringgeom">LineStringGeom</a>
    | <a href="#con-polygongeom">PolygonGeom</a>
  datatype <a href="#type-geometry">geometry</a> =
      <a href="#con-unknowndata">UnknownData</a> of (int * int) vector
    | <a href="#con-points">Points</a> of (int * int) vector
    | <a href="#con-lines">Lines</a> of (int * int) vector vector
    | <a href="#con-polygons">Polygons</a> of {exterior : (int * int) vector, holes : (int * int) vector vector} vector
  type <a href="#type-feature">feature</a> = {
    <a href="#fld-feature.id">id</a> : IntInf.int option,
    <a href="#fld-feature.tags">tags</a> : (string * prop_value) list,
    <a href="#fld-feature.geomtype">geomType</a> : geom_type,
    <a href="#fld-feature.geometry">geometry</a> : geometry
  }
  type <a href="#type-layer">layer</a> = {
    <a href="#fld-layer.version">version</a> : int,
    <a href="#fld-layer.name">name</a> : string,
    <a href="#fld-layer.extent">extent</a> : int,
    <a href="#fld-layer.features">features</a> : feature list
  }
  type <a href="#type-tile">tile</a> = {
    <a href="#fld-tile.layers">layers</a> : layer list
  }
  type <a href="#type-decode_options">decode_options</a> = {
    <a href="#fld-decode_options.limits">limits</a> : GisLimits.limits
  }
  type <a href="#type-encode_options">encode_options</a> = {
    <a href="#fld-encode_options.extent">extent</a> : int,
    <a href="#fld-encode_options.buffer">buffer</a> : int,
    <a href="#fld-encode_options.simplifytolerance">simplifyTolerance</a> : real option,
    <a href="#fld-encode_options.version">version</a> : int
  }
  val <a href="#val-defaultdecodeoptions">defaultDecodeOptions</a> : decode_options
  val <a href="#val-defaultencodeoptions">defaultEncodeOptions</a> : encode_options
  val <a href="#val-emptytile">emptyTile</a> : tile
  val <a href="#val-propvalueequal">propValueEqual</a> : prop_value * prop_value -&gt; bool
  val <a href="#val-decode">decode</a> : Word8Vector.vector -&gt; tile
  val <a href="#val-decodewith">decodeWith</a> : decode_options -&gt; Word8Vector.vector -&gt; tile
  val <a href="#val-encode">encode</a> : tile -&gt; Word8Vector.vector
  val <a href="#val-fromfeatures">fromFeatures</a> : encode_options -&gt; TileGrid.tile -&gt; (string * GeoGeom.feature list) list -&gt; tile
  val <a href="#val-tofeatures">toFeatures</a> : TileGrid.tile -&gt; layer -&gt; GeoGeom.feature list
  val <a href="#val-tofeaturesincrs">toFeaturesInCrs</a> : int -&gt; TileGrid.tile -&gt; layer -&gt; GeoGeom.feature list
end
</pre>

### <a name="type-prop_value"></a>`prop_value`

```sml
datatype prop_value =
    StringVal of string
  | FloatVal of real
  | DoubleVal of real
  | IntVal of IntInf.int
  | UintVal of IntInf.int
  | SintVal of IntInf.int
  | BoolVal of bool
```

Typed attribute value stored in an MVT layer's deduplicated value table.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stringval"></a>`StringVal` | `string` |  |
| <a name="con-floatval"></a>`FloatVal` | `real` |  |
| <a name="con-doubleval"></a>`DoubleVal` | `real` |  |
| <a name="con-intval"></a>`IntVal` | `IntInf.int` |  |
| <a name="con-uintval"></a>`UintVal` | `IntInf.int` |  |
| <a name="con-sintval"></a>`SintVal` | `IntInf.int` |  |
| <a name="con-boolval"></a>`BoolVal` | `bool` |  |

### <a name="type-geom_type"></a>`geom_type`

```sml
datatype geom_type =
    UnknownGeom
  | PointGeom
  | LineStringGeom
  | PolygonGeom
```

MVT feature geometry classification (vector\_tile.proto GeomType).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unknowngeom"></a>`UnknownGeom` |  |  |
| <a name="con-pointgeom"></a>`PointGeom` |  |  |
| <a name="con-linestringgeom"></a>`LineStringGeom` |  |  |
| <a name="con-polygongeom"></a>`PolygonGeom` |  |  |

### <a name="type-geometry"></a>`geometry`

```sml
datatype geometry =
    UnknownData of (int * int) vector
  | Points of (int * int) vector
  | Lines of (int * int) vector vector
  | Polygons of {exterior : (int * int) vector, holes : (int * int) vector vector} vector
```

Decoded MVT integer tile-grid geometry payload.

Polygon exterior rings have positive shoelace area (CW in Y-down tile space)
and interior holes have negative shoelace area (CCW in Y-down tile space).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unknowndata"></a>`UnknownData` | `(int * int) vector` |  |
| <a name="con-points"></a>`Points` | `(int * int) vector` |  |
| <a name="con-lines"></a>`Lines` | `(int * int) vector vector` |  |
| <a name="con-polygons"></a>`Polygons` | `{exterior : (int * int) vector, holes : (int * int) vector vector} vector` |  |

### <a name="type-feature"></a>`feature`

```sml
type feature = {
  id : IntInf.int option,
  tags : (string * prop_value) list,
  geomType : geom_type,
  geometry : geometry
}
```

A single feature inside an MVT layer with optional numeric ID and typed tags.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feature.id"></a>`id` | `IntInf.int option` |  |
| <a name="fld-feature.tags"></a>`tags` | `(string * prop_value) list` |  |
| <a name="fld-feature.geomtype"></a>`geomType` | `geom_type` |  |
| <a name="fld-feature.geometry"></a>`geometry` | `geometry` |  |

### <a name="type-layer"></a>`layer`

```sml
type layer = {
  version : int,
  name : string,
  extent : int,
  features : feature list
}
```

Named MVT layer with version (v2.1 = `2`), coordinate extent (default `4096`), and features.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layer.version"></a>`version` | `int` |  |
| <a name="fld-layer.name"></a>`name` | `string` |  |
| <a name="fld-layer.extent"></a>`extent` | `int` |  |
| <a name="fld-layer.features"></a>`features` | `feature list` |  |

### <a name="type-tile"></a>`tile`

```sml
type tile = {
  layers : layer list
}
```

Complete Mapbox Vector Tile consisting of zero or more named layers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tile.layers"></a>`layers` | `layer list` |  |

### <a name="type-decode_options"></a>`decode_options`

```sml
type decode_options = {
  limits : GisLimits.limits
}
```

Options controlling MVT Protobuf decoding and resource caps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_options.limits"></a>`limits` | `GisLimits.limits` |  |

### <a name="type-encode_options"></a>`encode_options`

```sml
type encode_options = {
  extent : int,
  buffer : int,
  simplifyTolerance : real option,
  version : int
}
```

Options controlling vector feature clipping, simplification, and quantization into MVT layers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_options.extent"></a>`extent` | `int` |  |
| <a name="fld-encode_options.buffer"></a>`buffer` | `int` |  |
| <a name="fld-encode_options.simplifytolerance"></a>`simplifyTolerance` | `real option` |  |
| <a name="fld-encode_options.version"></a>`version` | `int` |  |

### <a name="val-defaultdecodeoptions"></a>`defaultDecodeOptions`

```sml
val defaultDecodeOptions : decode_options
```

Default decoder options enforcing [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults).

**Example** `#maxNestingDepth (#limits Mvt.defaultDecodeOptions) = 64`

### <a name="val-defaultencodeoptions"></a>`defaultEncodeOptions`

```sml
val defaultEncodeOptions : encode_options
```

Default MVT v2.1 encoder options (`extent = 4096`, `buffer = 64`, `simplifyTolerance = SOME 0.5`, `version = 2`).

**Example** `#extent Mvt.defaultEncodeOptions = 4096 andalso #version Mvt.defaultEncodeOptions = 2`

### <a name="val-emptytile"></a>`emptyTile`

```sml
val emptyTile : tile
```

Empty MVT tile with no layers.

**Example** `length (#layers Mvt.emptyTile) = 0`

### <a name="val-propvalueequal"></a>`propValueEqual`

```sml
val propValueEqual : prop_value * prop_value -> bool
```

`propValueEqual (a, b)` tests equality of two MVT property values using [`Real.==`](../../basis/sig/REAL.md#val-op-eq-eq) for floats.

**Example** `Mvt.propValueEqual (Mvt.DoubleVal 1.5, Mvt.DoubleVal 1.5)`

### <a name="val-decode"></a>`decode`

```sml
val decode : Word8Vector.vector -> tile
```

`decode bytes` decodes raw MVT Protobuf bytes using [`defaultDecodeOptions`](#val-defaultdecodeoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

**Example** `let val l : Mvt.layer = {version = 2, name = "pts", extent = 4096, features = [{id = SOME (IntInf.fromInt 1), tags = [("name", Mvt.StringVal "A")], geomType = Mvt.PointGeom, geometry = Mvt.Points (Vector.fromList [(100, 200)])}]} val t = Mvt.decode (Mvt.encode {layers = [l]}) in length (#layers t) = 1 end`

### <a name="val-decodewith"></a>`decodeWith`

```sml
val decodeWith : decode_options -> Word8Vector.vector -> tile
```

`decodeWith opts bytes` decodes raw MVT Protobuf bytes enforcing `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-encode"></a>`encode`

```sml
val encode : tile -> Word8Vector.vector
```

`encode tile` encodes `tile` to MVT v2.1 Protobuf bytes with deduplicated key/value tables.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on invalid extents, negative tag values, or non-finite floats.

### <a name="val-fromfeatures"></a>`fromFeatures`

```sml
val fromFeatures : encode_options -> TileGrid.tile -> (string * GeoGeom.feature list) list -> tile
```

`fromFeatures opts xyz layers` clips, simplifies, and quantizes [`GeoGeom.feature`](../../gis/sig/GEO_GEOM.md#type-feature) lists onto tile `xyz`.

Accepts WGS 84 (`NONE` / `SOME 4326`) or Web Mercator (`SOME 3857`) geometries.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell`, `InvalidCrs`, or `FormatError`.

**Example** `let val f : GeoGeom.feature = {id = SOME "1", geometry = SOME (GeoGeom.point (GeoGeom.xy (0.0, 0.0))), props = [("k", "v")]} val t = Mvt.fromFeatures Mvt.defaultEncodeOptions {z = 0, x = 0, y = 0} [("world", [f])] in length (#layers t) = 1 end`

### <a name="val-tofeatures"></a>`toFeatures`

```sml
val toFeatures : TileGrid.tile -> layer -> GeoGeom.feature list
```

`toFeatures xyz layer` unprojects an MVT `layer` at tile `xyz` into WGS 84 (`srid = SOME 4326`) `GeoGeom.feature list`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` or `FormatError`.

### <a name="val-tofeaturesincrs"></a>`toFeaturesInCrs`

```sml
val toFeaturesInCrs : int -> TileGrid.tile -> layer -> GeoGeom.feature list
```

`toFeaturesInCrs srid xyz layer` unprojects an MVT `layer` into `GeoGeom.feature list` in EPSG `4326` or `3857`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell`, `InvalidCrs`, or `FormatError`.

## See also

`TILE_GRID`, `GEO_GEOM`, `GEO_OVERLAY`, `GEO_VALID`, `GIS_LIMITS`

---

<sub>Generated by runedoc from lib/gis/io/mvt\_sig.sml; do not edit.</sub>
