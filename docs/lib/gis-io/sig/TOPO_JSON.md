# signature TOPO_JSON

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **TOPO_JSON**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/gis/io/topojson\_sig.sml](../../../../lib/gis/io/topojson_sig.sml) |

## Synopsis

```sml
signature TOPO_JSON
structure TopoJson :> TOPO_JSON
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TopoJson`](../str/TopoJson.md) | TopoJSON v1 parser, serializer, quantizer, shared-arc topology builder, and client topology operations ([`neighbors`](#val-neighbors), [`merge`](#val-merge), [`mesh`](#val-mesh)). | [lib/gis/io/topojson.sml](../../../../lib/gis/io/topojson.sml) |

TopoJSON v1 parser, serializer, quantizer, shared-arc topology builder,
and client topology operations ([`neighbors`](#val-neighbors), [`merge`](#val-merge), [`mesh`](#val-mesh)).

## Contents

[JSON decoding and encoding](#json-decoding-and-encoding) &middot;
[Shared-arc topology construction and GeoJSON conversion](#shared-arc-topology-construction-and-geojson-conversion) &middot;
[Client topology operations](#client-topology-operations)

## Interface

<pre>
signature TOPO_JSON =
sig
  type <a href="#type-transform">transform</a> = {
    <a href="#fld-transform.scale">scale</a> : real * real,
    <a href="#fld-transform.translate">translate</a> : real * real
  }
  datatype <a href="#type-geom_data">geom_data</a> =
      <a href="#con-nullgeom">NullGeom</a>
    | <a href="#con-point">Point</a> of GeoGeom.coord
    | <a href="#con-multipoint">MultiPoint</a> of GeoGeom.coord vector
    | <a href="#con-linestring">LineString</a> of int list
    | <a href="#con-multilinestring">MultiLineString</a> of int list list
    | <a href="#con-polygon">Polygon</a> of int list list
    | <a href="#con-multipolygon">MultiPolygon</a> of int list list list
    | <a href="#con-geometrycollection">GeometryCollection</a> of geom_obj list
  and <a href="#type-geom_obj">geom_obj</a> = <a href="#con-geomobj">GeomObj</a> of {
    <a href="#fld-geomobj.id">id</a> : GeoJson.feature_id option,
    <a href="#fld-geomobj.properties">properties</a> : (string * Json.value) list,
    <a href="#fld-geomobj.bbox">bbox</a> : GeoGeom.bbox option,
    <a href="#fld-geomobj.foreign">foreign</a> : (string * Json.value) list,
    <a href="#fld-geomobj.geom">geom</a> : geom_data
  }
  type <a href="#type-topology">topology</a> = {
    <a href="#fld-topology.transform">transform</a> : transform option,
    <a href="#fld-topology.arcs">arcs</a> : GeoGeom.coord vector vector,
    <a href="#fld-topology.objects">objects</a> : (string * geom_obj) list,
    <a href="#fld-topology.bbox">bbox</a> : GeoGeom.bbox option,
    <a href="#fld-topology.foreign">foreign</a> : (string * Json.value) list
  }
  type <a href="#type-build_options">build_options</a> = {
    <a href="#fld-build_options.quantize">quantize</a> : int option,
    <a href="#fld-build_options.limits">limits</a> : GisLimits.limits
  }
  val <a href="#val-defaultbuildoptions">defaultBuildOptions</a> : build_options
  val <a href="#val-unquantizedbuildoptions">unquantizedBuildOptions</a> : build_options
  val <a href="#val-fromjson">fromJson</a> : GisLimits.limits -&gt; Json.value -&gt; topology
  val <a href="#val-tojson">toJson</a> : topology -&gt; Json.value
  val <a href="#val-decode">decode</a> : string -&gt; topology
  val <a href="#val-decodewith">decodeWith</a> : GisLimits.limits -&gt; string -&gt; topology
  val <a href="#val-encode">encode</a> : topology -&gt; string
  val <a href="#val-encodepretty">encodePretty</a> : int -&gt; topology -&gt; string
  val <a href="#val-fromgeojsonwith">fromGeoJsonWith</a> : build_options -&gt; (string * GeoJson.object) list -&gt; topology
  val <a href="#val-fromgeojson">fromGeoJson</a> : (string * GeoJson.object) list -&gt; topology
  val <a href="#val-fromfeatureswith">fromFeaturesWith</a> : build_options -&gt; string -&gt; GeoJson.feature list -&gt; topology
  val <a href="#val-fromfeatures">fromFeatures</a> : string -&gt; GeoJson.feature list -&gt; topology
  val <a href="#val-togeojson">toGeoJson</a> : topology * string -&gt; GeoJson.object
  val <a href="#val-objecttogeogeom">objectToGeoGeom</a> : topology * geom_obj -&gt; GeoGeom.t
  val <a href="#val-neighbors">neighbors</a> : topology * geom_obj list -&gt; int list list
  val <a href="#val-merge">merge</a> : topology * geom_obj list -&gt; GeoGeom.t
  val <a href="#val-mesh">mesh</a> : topology * geom_obj -&gt; GeoGeom.t
  val <a href="#val-meshinterior">meshInterior</a> : topology * geom_obj -&gt; GeoGeom.t
  val <a href="#val-meshexterior">meshExterior</a> : topology * geom_obj -&gt; GeoGeom.t
  val <a href="#val-meshfilter">meshFilter</a> : ({<a href="#fld-meshfilter.same">same</a> : bool, <a href="#fld-meshfilter.a">a</a> : geom_obj, <a href="#fld-meshfilter.b">b</a> : geom_obj} -&gt; bool) -&gt; topology * geom_obj -&gt; GeoGeom.t
end
</pre>

### <a name="type-transform"></a>`transform`

```sml
type transform = {
  scale : real * real,
  translate : real * real
}
```

Affine quantization transform mapping integer grid coordinates to world coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transform.scale"></a>`scale` | `real * real` |  |
| <a name="fld-transform.translate"></a>`translate` | `real * real` |  |

### <a name="type-geom_data"></a>`geom_data`

```sml
datatype geom_data =
    NullGeom
  | Point of GeoGeom.coord
  | MultiPoint of GeoGeom.coord vector
  | LineString of int list
  | MultiLineString of int list list
  | Polygon of int list list
  | MultiPolygon of int list list list
  | GeometryCollection of geom_obj list
```

Geometry payload of a TopoJSON object referencing shared arcs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nullgeom"></a>`NullGeom` |  |  |
| <a name="con-point"></a>`Point` | `GeoGeom.coord` |  |
| <a name="con-multipoint"></a>`MultiPoint` | `GeoGeom.coord vector` |  |
| <a name="con-linestring"></a>`LineString` | `int list` |  |
| <a name="con-multilinestring"></a>`MultiLineString` | `int list list` |  |
| <a name="con-polygon"></a>`Polygon` | `int list list` |  |
| <a name="con-multipolygon"></a>`MultiPolygon` | `int list list list` |  |
| <a name="con-geometrycollection"></a>`GeometryCollection` | `geom_obj list` |  |

### <a name="type-geom_obj"></a>`geom_obj`

```sml
datatype geom_obj = GeomObj of {
  id : GeoJson.feature_id option,
  properties : (string * Json.value) list,
  bbox : GeoGeom.bbox option,
  foreign : (string * Json.value) list,
  geom : geom_data
}
```

A named or nested TopoJSON geometry object with optional metadata and foreign members.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-geomobj"></a>`GeomObj` | `{ id : GeoJson.feature_id option, properties : (string * Json.value) list, bbox : GeoGeom.bbox option, foreign : (string * Json.value) list, geom : geom_data }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geomobj.id"></a>`id` | `GeoJson.feature_id option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geomobj.properties"></a>`properties` | `(string * Json.value) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geomobj.bbox"></a>`bbox` | `GeoGeom.bbox option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geomobj.foreign"></a>`foreign` | `(string * Json.value) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geomobj.geom"></a>`geom` | `geom_data` |  |

### <a name="type-topology"></a>`topology`

```sml
type topology = {
  transform : transform option,
  arcs : GeoGeom.coord vector vector,
  objects : (string * geom_obj) list,
  bbox : GeoGeom.bbox option,
  foreign : (string * Json.value) list
}
```

Complete TopoJSON v1 Topology container.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-topology.transform"></a>`transform` | `transform option` |  |
| <a name="fld-topology.arcs"></a>`arcs` | `GeoGeom.coord vector vector` |  |
| <a name="fld-topology.objects"></a>`objects` | `(string * geom_obj) list` |  |
| <a name="fld-topology.bbox"></a>`bbox` | `GeoGeom.bbox option` |  |
| <a name="fld-topology.foreign"></a>`foreign` | `(string * Json.value) list` |  |

### <a name="type-build_options"></a>`build_options`

```sml
type build_options = {
  quantize : int option,
  limits : GisLimits.limits
}
```

Options for constructing a TopoJSON topology from GeoJSON or features.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-build_options.quantize"></a>`quantize` | `int option` |  |
| <a name="fld-build_options.limits"></a>`limits` | `GisLimits.limits` |  |

### <a name="val-defaultbuildoptions"></a>`defaultBuildOptions`

```sml
val defaultBuildOptions : build_options
```

Default topology builder options with `quantize = SOME 10000` and [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults).

**Example** `#quantize TopoJson.defaultBuildOptions = SOME 10000`

### <a name="val-unquantizedbuildoptions"></a>`unquantizedBuildOptions`

```sml
val unquantizedBuildOptions : build_options
```

Topology builder options preserving exact floating-point coordinates (`quantize = NONE`).

**Example** `#quantize TopoJson.unquantizedBuildOptions = NONE`

## JSON decoding and encoding

### <a name="val-fromjson"></a>`fromJson`

```sml
val fromJson : GisLimits.limits -> Json.value -> topology
```

`fromJson lim v` decodes a TopoJSON [`Json.value`](../../json/sig/JSON.md#type-value) under resource limits `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-tojson"></a>`toJson`

```sml
val toJson : topology -> Json.value
```

`toJson topo` encodes `topo` into a TopoJSON v1 [`Json.value`](../../json/sig/JSON.md#type-value) (delta-quantized if [`transform`](#type-transform) is `SOME _`).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `InvalidGeometry` on invalid arcs or coordinates.

### <a name="val-decode"></a>`decode`

```sml
val decode : string -> topology
```

`decode s` parses TopoJSON v1 text `s` using [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

**Example** `length (#objects (TopoJson.decode "{\"type\":\"Topology\",\"objects\":{\"p\":{\"type\":\"Point\",\"coordinates\":[1,2]}},\"arcs\":[]}")) = 1`

### <a name="val-decodewith"></a>`decodeWith`

```sml
val decodeWith : GisLimits.limits -> string -> topology
```

`decodeWith lim s` parses TopoJSON v1 text `s` under explicit resource limits `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-encode"></a>`encode`

```sml
val encode : topology -> string
```

`encode topo` serializes `topo` as compact TopoJSON v1 text.

**Example** `String.isSubstring "\"Topology\"" (TopoJson.encode (TopoJson.fromGeoJson [("p", GeoJson.GeomObject {geometry = GeoGeom.point (GeoGeom.xy (1.0, 2.0)), bbox = NONE, foreign = []})]))`

### <a name="val-encodepretty"></a>`encodePretty`

```sml
val encodePretty : int -> topology -> string
```

`encodePretty indent topo` serializes `topo` as indented TopoJSON v1 text with `indent` spaces per level.

## Shared-arc topology construction and GeoJSON conversion

### <a name="val-fromgeojsonwith"></a>`fromGeoJsonWith`

```sml
val fromGeoJsonWith : build_options -> (string * GeoJson.object) list -> topology
```

`fromGeoJsonWith opts namedObjs` builds a shared-arc [`topology`](#type-topology) from named GeoJSON objects under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError`, `InvalidGeometry`, or `LimitExceeded`.

### <a name="val-fromgeojson"></a>`fromGeoJson`

```sml
val fromGeoJson : (string * GeoJson.object) list -> topology
```

`fromGeoJson namedObjs` builds a quantized shared-arc [`topology`](#type-topology) using [`defaultBuildOptions`](#val-defaultbuildoptions).

**Example** `Vector.length (#arcs (TopoJson.fromGeoJson [("fc", GeoJson.FeatureCollectionObject (GeoJson.makeFeatureCollection [GeoJson.makeFeature (SOME (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (1.0, 0.0), GeoGeom.xy (1.0, 1.0), GeoGeom.xy (0.0, 1.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}), []), GeoJson.makeFeature (SOME (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (1.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 1.0), GeoGeom.xy (1.0, 1.0), GeoGeom.xy (1.0, 0.0)], holes = Vector.fromList []}), [])]))])) = 3`

### <a name="val-fromfeatureswith"></a>`fromFeaturesWith`

```sml
val fromFeaturesWith : build_options -> string -> GeoJson.feature list -> topology
```

`fromFeaturesWith opts name feats` builds a shared-arc [`topology`](#type-topology) with object `name` from GeoJSON features.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError`, `InvalidGeometry`, or `LimitExceeded`.

### <a name="val-fromfeatures"></a>`fromFeatures`

```sml
val fromFeatures : string -> GeoJson.feature list -> topology
```

`fromFeatures name feats` builds a quantized [`topology`](#type-topology) with object `name` from GeoJSON features.

### <a name="val-togeojson"></a>`toGeoJson`

```sml
val toGeoJson : topology * string -> GeoJson.object
```

`toGeoJson (topo, objectName)` converts named object `objectName` in `topo` to a [`GeoJson.object`](../sig/GEO_JSON.md#type-object).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` if `objectName` is absent or arc indices are invalid.

**Example** `case TopoJson.toGeoJson (TopoJson.fromGeoJson [("p", GeoJson.GeomObject {geometry = GeoGeom.point (GeoGeom.xy (3.0, 4.0)), bbox = NONE, foreign = []})], "p") of GeoJson.GeomObject {geometry, ...} => GeoGeom.geomTypeName geometry = "Point" | _ => false`

### <a name="val-objecttogeogeom"></a>`objectToGeoGeom`

```sml
val objectToGeoGeom : topology * geom_obj -> GeoGeom.t
```

`objectToGeoGeom (topo, obj)` extracts `obj` in `topo` as a planar [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` if an arc index is out of bounds.

## Client topology operations

### <a name="val-neighbors"></a>`neighbors`

```sml
val neighbors : topology * geom_obj list -> int list list
```

`neighbors (topo, objs)` returns for each object `i` in `objs` the sorted indices of other objects sharing an arc.

**Example** `let val t = TopoJson.fromFeatures "s" [GeoJson.makeFeature (SOME (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (1.0, 0.0), GeoGeom.xy (1.0, 1.0), GeoGeom.xy (0.0, 1.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}), []), GeoJson.makeFeature (SOME (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (1.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 1.0), GeoGeom.xy (1.0, 1.0), GeoGeom.xy (1.0, 0.0)], holes = Vector.fromList []}), [])] in case List.find (fn (k, _) => k = "s") (#objects t) of SOME (_, TopoJson.GeomObj {geom = TopoJson.GeometryCollection gs, ...}) => TopoJson.neighbors (t, gs) = [[1], [0]] | _ => false end`

### <a name="val-merge"></a>`merge`

```sml
val merge : topology * geom_obj list -> GeoGeom.t
```

`merge (topo, objs)` merges polygon objects `objs` by canceling shared internal arcs and stitching outer rings.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` if an arc index is out of bounds.

**Example** `let val t = TopoJson.fromFeatures "s" [GeoJson.makeFeature (SOME (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (1.0, 0.0), GeoGeom.xy (1.0, 1.0), GeoGeom.xy (0.0, 1.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}), []), GeoJson.makeFeature (SOME (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (1.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 1.0), GeoGeom.xy (1.0, 1.0), GeoGeom.xy (1.0, 0.0)], holes = Vector.fromList []}), [])] in case List.find (fn (k, _) => k = "s") (#objects t) of SOME (_, TopoJson.GeomObj {geom = TopoJson.GeometryCollection gs, ...}) => Real.abs (GeoTopo.area (TopoJson.merge (t, gs)) - 2.0) < 1.0e~3 | _ => false end`

### <a name="val-mesh"></a>`mesh`

```sml
val mesh : topology * geom_obj -> GeoGeom.t
```

`mesh (topo, obj)` extracts all unique arcs referenced by `obj` as a [`GeoGeom.MultiLineString`](../../gis/sig/GEO_GEOM.md#con-multilinestring).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` if an arc index is out of bounds.

### <a name="val-meshinterior"></a>`meshInterior`

```sml
val meshInterior : topology * geom_obj -> GeoGeom.t
```

`meshInterior (topo, obj)` extracts only arcs shared between distinct geometry objects inside `obj`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` if an arc index is out of bounds.

### <a name="val-meshexterior"></a>`meshExterior`

```sml
val meshExterior : topology * geom_obj -> GeoGeom.t
```

`meshExterior (topo, obj)` extracts only unshared exterior boundary arcs inside `obj`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` if an arc index is out of bounds.

### <a name="val-meshfilter"></a>`meshFilter`

```sml
val meshFilter : ({same : bool, a : geom_obj, b : geom_obj} -> bool) -> topology * geom_obj -> GeoGeom.t
```

`meshFilter pred (topo, obj)` extracts arcs inside `obj` satisfying `pred {same, a, b}`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` if an arc index is out of bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meshfilter.same"></a>`same` | `bool` |  |
| <a name="fld-meshfilter.a"></a>`a` | `geom_obj` |  |
| <a name="fld-meshfilter.b"></a>`b` | `geom_obj` |  |

## See also

[`GEO_JSON`](../sig/GEO_JSON.md), `GEO_GEOM`, `GIS_LIMITS`

---

<sub>Generated by runedoc from lib/gis/io/topojson\_sig.sml; do not edit.</sub>
