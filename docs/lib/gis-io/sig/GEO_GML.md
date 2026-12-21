# signature GEO_GML

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_GML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/gis/io/geo\_gml\_sig.sml](../../../../lib/gis/io/geo_gml_sig.sml) |

## Synopsis

```sml
signature GEO_GML
structure GeoGml :> GEO_GML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoGml`](../str/GeoGml.md) | OGC GML 3.2 Simple Features Profile (Level 0/1) XML geometry and FeatureCollection reader/writer (docs/plans/lib/gis.md, M10). | [lib/gis/io/geo\_gml.sml](../../../../lib/gis/io/geo_gml.sml) |

OGC GML 3.2 Simple Features Profile (Level 0/1) XML geometry and
`FeatureCollection` reader/writer for `lib/gis/io`.

Named [`GeoGml`](../str/GeoGml.md) to avoid colliding with `lib/graphio`'s `Gml`.

## Interface

<pre>
signature GEO_GML =
sig
  datatype <a href="#type-axis_order_mode">axis_order_mode</a> =
      <a href="#con-authorityorder">AuthorityOrder</a>
    | <a href="#con-forcelonlat">ForceLonLat</a>
  datatype <a href="#type-srs_format">srs_format</a> =
      <a href="#con-urnogc">UrnOgc</a>
    | <a href="#con-httpogc">HttpOgc</a>
    | <a href="#con-shortepsg">ShortEpsg</a>
  type <a href="#type-srs_info">srs_info</a> = {
    <a href="#fld-srs_info.crs">crs</a> : Crs.t option,
    <a href="#fld-srs_info.srid">srid</a> : int option,
    <a href="#fld-srs_info.swapaxes">swapAxes</a> : bool
  }
  type <a href="#type-parse_options">parse_options</a> = {
    <a href="#fld-parse_options.limits">limits</a> : GisLimits.limits,
    <a href="#fld-parse_options.axisorder">axisOrder</a> : axis_order_mode,
    <a href="#fld-parse_options.arcsegments">arcSegments</a> : int,
    <a href="#fld-parse_options.arctolerance">arcTolerance</a> : real option
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.pretty">pretty</a> : bool,
    <a href="#fld-write_options.writexmldecl">writeXmlDecl</a> : bool,
    <a href="#fld-write_options.axisorder">axisOrder</a> : axis_order_mode,
    <a href="#fld-write_options.srsformat">srsFormat</a> : srs_format,
    <a href="#fld-write_options.emitboundedby">emitBoundedBy</a> : bool,
    <a href="#fld-write_options.idprefix">idPrefix</a> : string
  }
  type <a href="#type-feature_collection">feature_collection</a> = {
    <a href="#fld-feature_collection.id">id</a> : string option,
    <a href="#fld-feature_collection.srid">srid</a> : int option,
    <a href="#fld-feature_collection.bounds">bounds</a> : GeoGeom.bbox option,
    <a href="#fld-feature_collection.features">features</a> : GeoGeom.feature list
  }
  val <a href="#val-defaultparseoptions">defaultParseOptions</a> : parse_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-parsesrsname">parseSrsName</a> : string -&gt; srs_info
  val <a href="#val-formatsrsname">formatSrsName</a> : srs_format -&gt; int -&gt; string
  val <a href="#val-parsegeom">parseGeom</a> : string -&gt; GeoGeom.t
  val <a href="#val-parsegeomwith">parseGeomWith</a> : parse_options -&gt; string -&gt; GeoGeom.t
  val <a href="#val-geomfromxmlelem">geomFromXmlElem</a> : parse_options -&gt; Xml.element -&gt; GeoGeom.t
  val <a href="#val-togeomxmlelem">toGeomXmlElem</a> : write_options -&gt; GeoGeom.t -&gt; Xml.element
  val <a href="#val-togeomstring">toGeomString</a> : GeoGeom.t -&gt; string
  val <a href="#val-togeomstringwith">toGeomStringWith</a> : write_options -&gt; GeoGeom.t -&gt; string
  val <a href="#val-parsefeaturecollection">parseFeatureCollection</a> : string -&gt; feature_collection
  val <a href="#val-parsefeaturecollectionwith">parseFeatureCollectionWith</a> : parse_options -&gt; string -&gt; feature_collection
  val <a href="#val-parsefile">parseFile</a> : string -&gt; feature_collection
  val <a href="#val-parsefilewith">parseFileWith</a> : parse_options -&gt; string -&gt; feature_collection
  val <a href="#val-tofeaturecollectionxmldoc">toFeatureCollectionXmlDoc</a> : write_options -&gt; feature_collection -&gt; Xml.document
  val <a href="#val-tofeaturecollectionstring">toFeatureCollectionString</a> : feature_collection -&gt; string
  val <a href="#val-tofeaturecollectionstringwith">toFeatureCollectionStringWith</a> : write_options -&gt; feature_collection -&gt; string
  val <a href="#val-writefile">writeFile</a> : string -&gt; feature_collection -&gt; unit
  val <a href="#val-writefilewith">writeFileWith</a> : write_options -&gt; string -&gt; feature_collection -&gt; unit
end
</pre>

### <a name="type-axis_order_mode"></a>`axis_order_mode`

```sml
datatype axis_order_mode =
    AuthorityOrder
  | ForceLonLat
```

Axis ordering policy when mapping GML coordinates to [`GeoGeom`](../../gis/str/GeoGeom.md) `(x, y)` order.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-authorityorder"></a>`AuthorityOrder` |  | Respect `Crs.isLatLonOrder` on `srsName` (e.g. swap EPSG:4326 lat/lon). |
| <a name="con-forcelonlat"></a>`ForceLonLat` |  | Always read and write coordinates as `(x, y)` / `(lon, lat)`. |

### <a name="type-srs_format"></a>`srs_format`

```sml
datatype srs_format =
    UrnOgc
  | HttpOgc
  | ShortEpsg
```

Canonical `srsName` formatting style used when serializing SRIDs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-urnogc"></a>`UrnOgc` |  | `"urn:ogc:def:crs:EPSG::4326"`. |
| <a name="con-httpogc"></a>`HttpOgc` |  | `"http://www.opengis.net/def/crs/EPSG/0/4326"`. |
| <a name="con-shortepsg"></a>`ShortEpsg` |  | `"EPSG:4326"`. |

### <a name="type-srs_info"></a>`srs_info`

```sml
type srs_info = {
  crs : Crs.t option,
  srid : int option,
  swapAxes : bool
}
```

Decoded `srsName` metadata pairing optional [`Crs.t`](../../gis/sig/CRS.md#type-t), numeric SRID, and axis-swap flag.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-srs_info.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-srs_info.srid"></a>`srid` | `int option` |  |
| <a name="fld-srs_info.swapaxes"></a>`swapAxes` | `bool` |  |

### <a name="type-parse_options"></a>`parse_options`

```sml
type parse_options = {
  limits : GisLimits.limits,
  axisOrder : axis_order_mode,
  arcSegments : int,
  arcTolerance : real option
}
```

Options controlling GML XML parsing, axis order, curve linearization, and resource bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse_options.limits"></a>`limits` | `GisLimits.limits` |  |
| <a name="fld-parse_options.axisorder"></a>`axisOrder` | `axis_order_mode` |  |
| <a name="fld-parse_options.arcsegments"></a>`arcSegments` | `int` |  |
| <a name="fld-parse_options.arctolerance"></a>`arcTolerance` | `real option` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  pretty : bool,
  writeXmlDecl : bool,
  axisOrder : axis_order_mode,
  srsFormat : srs_format,
  emitBoundedBy : bool,
  idPrefix : string
}
```

Options controlling GML 3.2 serialization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.pretty"></a>`pretty` | `bool` |  |
| <a name="fld-write_options.writexmldecl"></a>`writeXmlDecl` | `bool` |  |
| <a name="fld-write_options.axisorder"></a>`axisOrder` | `axis_order_mode` |  |
| <a name="fld-write_options.srsformat"></a>`srsFormat` | `srs_format` |  |
| <a name="fld-write_options.emitboundedby"></a>`emitBoundedBy` | `bool` |  |
| <a name="fld-write_options.idprefix"></a>`idPrefix` | `string` |  |

### <a name="type-feature_collection"></a>`feature_collection`

```sml
type feature_collection = {
  id : string option,
  srid : int option,
  bounds : GeoGeom.bbox option,
  features : GeoGeom.feature list
}
```

GML `FeatureCollection` container with optional identifier, CRS, envelope, and features.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feature_collection.id"></a>`id` | `string option` |  |
| <a name="fld-feature_collection.srid"></a>`srid` | `int option` |  |
| <a name="fld-feature_collection.bounds"></a>`bounds` | `GeoGeom.bbox option` |  |
| <a name="fld-feature_collection.features"></a>`features` | `GeoGeom.feature list` |  |

### <a name="val-defaultparseoptions"></a>`defaultParseOptions`

```sml
val defaultParseOptions : parse_options
```

Default parser options ([`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults), [`AuthorityOrder`](#con-authorityorder), `16` arc segments per quadrant).

**Example** `#axisOrder defaultParseOptions = AuthorityOrder`

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default writer options (compact XML, [`AuthorityOrder`](#con-authorityorder), [`UrnOgc`](#con-urnogc) `srsName`).

**Example** `#srsFormat defaultWriteOptions = UrnOgc`

### <a name="val-parsesrsname"></a>`parseSrsName`

```sml
val parseSrsName : string -> srs_info
```

`parseSrsName srs` resolves an EPSG/URN/HTTP/CRS84 `srsName` string to `{crs, srid, swapAxes}`.

**Example** `#srid (parseSrsName "urn:ogc:def:crs:EPSG::4326") = SOME 4326 andalso #swapAxes (parseSrsName "urn:ogc:def:crs:EPSG::4326")`

### <a name="val-formatsrsname"></a>`formatSrsName`

```sml
val formatSrsName : srs_format -> int -> string
```

`formatSrsName fmt srid` formats `srid` using `fmt`.

**Example** `formatSrsName UrnOgc 4326 = "urn:ogc:def:crs:EPSG::4326"`

### <a name="val-parsegeom"></a>`parseGeom`

```sml
val parseGeom : string -> GeoGeom.t
```

`parseGeom xml` parses a GML 3.2/3.1 geometry element using [`defaultParseOptions`](#val-defaultparseoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError`, `InvalidCrs`, or `LimitExceeded`.

**Example** `GeoGeom.geomTypeName (parseGeom "<gml:Point xmlns:gml=\"http://www.opengis.net/gml/3.2\" srsName=\"CRS:84\"><gml:pos>10 20</gml:pos></gml:Point>") = "Point"`

### <a name="val-parsegeomwith"></a>`parseGeomWith`

```sml
val parseGeomWith : parse_options -> string -> GeoGeom.t
```

`parseGeomWith opts xml` parses a GML geometry element under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError`, `InvalidCrs`, or `LimitExceeded`.

### <a name="val-geomfromxmlelem"></a>`geomFromXmlElem`

```sml
val geomFromXmlElem : parse_options -> Xml.element -> GeoGeom.t
```

`geomFromXmlElem opts elem` decodes a GML geometry from a parsed [`Xml.element`](../../xml/sig/XML.md#type-element).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError`, `InvalidCrs`, or `LimitExceeded`.

### <a name="val-togeomxmlelem"></a>`toGeomXmlElem`

```sml
val toGeomXmlElem : write_options -> GeoGeom.t -> Xml.element
```

`toGeomXmlElem opts geom` serializes `geom` to a GML 3.2 [`Xml.element`](../../xml/sig/XML.md#type-element).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` or `FormatError`.

### <a name="val-togeomstring"></a>`toGeomString`

```sml
val toGeomString : GeoGeom.t -> string
```

`toGeomString geom` serializes `geom` to a standalone GML 3.2 XML string using [`defaultWriteOptions`](#val-defaultwriteoptions).

**Example** `String.isSubstring "gml:Point" (toGeomString (GeoGeom.point (GeoGeom.xy (1.0, 2.0))))`

### <a name="val-togeomstringwith"></a>`toGeomStringWith`

```sml
val toGeomStringWith : write_options -> GeoGeom.t -> string
```

`toGeomStringWith opts geom` serializes `geom` to a GML 3.2 XML string according to `opts`.

### <a name="val-parsefeaturecollection"></a>`parseFeatureCollection`

```sml
val parseFeatureCollection : string -> feature_collection
```

`parseFeatureCollection xml` parses a GML 3.2/3.1 `FeatureCollection` XML string using [`defaultParseOptions`](#val-defaultparseoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError`, `InvalidCrs`, or `LimitExceeded`.

### <a name="val-parsefeaturecollectionwith"></a>`parseFeatureCollectionWith`

```sml
val parseFeatureCollectionWith : parse_options -> string -> feature_collection
```

`parseFeatureCollectionWith opts xml` parses a GML `FeatureCollection` XML string under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError`, `InvalidCrs`, or `LimitExceeded`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : string -> feature_collection
```

`parseFile path` reads and parses a GML `FeatureCollection` file from `path` under [`defaultParseOptions`](#val-defaultparseoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed XML/GML or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file error.

### <a name="val-parsefilewith"></a>`parseFileWith`

```sml
val parseFileWith : parse_options -> string -> feature_collection
```

`parseFileWith opts path` reads and parses a GML `FeatureCollection` file from `path` under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed XML/GML or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file error.

### <a name="val-tofeaturecollectionxmldoc"></a>`toFeatureCollectionXmlDoc`

```sml
val toFeatureCollectionXmlDoc : write_options -> feature_collection -> Xml.document
```

`toFeatureCollectionXmlDoc opts fc` serializes `fc` into a GML 3.2 [`Xml.document`](../../xml/sig/XML.md#type-document).

### <a name="val-tofeaturecollectionstring"></a>`toFeatureCollectionString`

```sml
val toFeatureCollectionString : feature_collection -> string
```

`toFeatureCollectionString fc` serializes `fc` to a GML 3.2 XML string using [`defaultWriteOptions`](#val-defaultwriteoptions).

**Example** `String.isSubstring "FeatureCollection" (toFeatureCollectionString {id = NONE, srid = SOME 4326, bounds = NONE, features = []})`

### <a name="val-tofeaturecollectionstringwith"></a>`toFeatureCollectionStringWith`

```sml
val toFeatureCollectionStringWith : write_options -> feature_collection -> string
```

`toFeatureCollectionStringWith opts fc` serializes `fc` to a GML 3.2 XML string according to `opts`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> feature_collection -> unit
```

`writeFile path fc` atomically writes `toFeatureCollectionString fc` to `path`.

### <a name="val-writefilewith"></a>`writeFileWith`

```sml
val writeFileWith : write_options -> string -> feature_collection -> unit
```

`writeFileWith opts path fc` atomically writes `toFeatureCollectionStringWith opts fc` to `path`.

## See also

`GEO_GEOM`, `CRS`, [`GPX`](../sig/GPX.md), [`KML`](../sig/KML.md)

---

<sub>Generated by runedoc from lib/gis/io/geo\_gml\_sig.sml; do not edit.</sub>
