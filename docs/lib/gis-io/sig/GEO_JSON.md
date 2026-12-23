# signature GEO_JSON

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_JSON**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 48 of 48 entries documented |
| Tests | not listed |
| Source | [lib/gis/io/geojson\_sig.sml](../../../../lib/gis/io/geojson_sig.sml) |

## Synopsis

```sml
signature GEO_JSON
structure GeoJson :> GEO_JSON
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoJson`](../str/GeoJson.md) | RFC 7946 GeoJSON and RFC 8142 GeoJSON Text Sequences / NDJSON streaming codec. | [lib/gis/io/geojson.sml](../../../../lib/gis/io/geojson.sml) |

RFC 7946 GeoJSON and RFC 8142 GeoJSON Text Sequences / NDJSON streaming codec.

## Contents

[Feature and object helpers](#feature-and-object-helpers) &middot;
[JSON value conversion](#json-value-conversion) &middot;
[Whole-document decoding and encoding](#whole-document-decoding-and-encoding) &middot;
[RFC 8142 GeoJSON Text Sequences and NDJSON](#rfc-8142-geojson-text-sequences-and-ndjson) &middot;
[O(1)-memory streaming reader and writer](#o1-memory-streaming-reader-and-writer)

## Interface

<pre>
signature GEO_JSON =
sig
  datatype <a href="#type-feature_id">feature_id</a> =
      <a href="#con-stringid">StringId</a> of string
    | <a href="#con-numberid">NumberId</a> of string
  type <a href="#type-feature">feature</a> = {
    <a href="#fld-feature.id">id</a> : feature_id option,
    <a href="#fld-feature.geometry">geometry</a> : GeoGeom.t option,
    <a href="#fld-feature.properties">properties</a> : (string * Json.value) list,
    <a href="#fld-feature.bbox">bbox</a> : GeoGeom.bbox option,
    <a href="#fld-feature.foreign">foreign</a> : (string * Json.value) list
  }
  type <a href="#type-feature_collection">feature_collection</a> = {
    <a href="#fld-feature_collection.features">features</a> : feature list,
    <a href="#fld-feature_collection.bbox">bbox</a> : GeoGeom.bbox option,
    <a href="#fld-feature_collection.foreign">foreign</a> : (string * Json.value) list
  }
  datatype <a href="#type-object">object</a> =
      <a href="#con-geomobject">GeomObject</a> of {
        <a href="#fld-geomobject.geometry">geometry</a> : GeoGeom.t,
        <a href="#fld-geomobject.bbox">bbox</a> : GeoGeom.bbox option,
        <a href="#fld-geomobject.foreign">foreign</a> : (string * Json.value) list
      }
    | <a href="#con-featureobject">FeatureObject</a> of feature
    | <a href="#con-featurecollectionobject">FeatureCollectionObject</a> of feature_collection
  datatype <a href="#type-seq_format">seq_format</a> =
      <a href="#con-geojsonseq">GeoJsonSeq</a>
    | <a href="#con-ndjson">Ndjson</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.limits">limits</a> : GisLimits.limits,
    <a href="#fld-options.normalizewinding">normalizeWinding</a> : bool,
    <a href="#fld-options.splitantimeridian">splitAntimeridian</a> : bool,
    <a href="#fld-options.emitbbox">emitBbox</a> : bool,
    <a href="#fld-options.precision">precision</a> : int option
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-strictrfc7946options">strictRfc7946Options</a> : options
  val <a href="#val-makefeature">makeFeature</a> : GeoGeom.t option * (string * Json.value) list -&gt; feature
  val <a href="#val-makefeaturecollection">makeFeatureCollection</a> : feature list -&gt; feature_collection
  val <a href="#val-togeogeomfeature">toGeoGeomFeature</a> : feature -&gt; GeoGeom.feature
  val <a href="#val-fromgeogeomfeature">fromGeoGeomFeature</a> : GeoGeom.feature -&gt; feature
  val <a href="#val-fromjson">fromJson</a> : options -&gt; Json.value -&gt; object
  val <a href="#val-tojson">toJson</a> : options -&gt; object -&gt; Json.value
  val <a href="#val-geomfromjson">geomFromJson</a> : options -&gt; Json.value -&gt; GeoGeom.t
  val <a href="#val-geomtojson">geomToJson</a> : options -&gt; GeoGeom.t -&gt; Json.value
  val <a href="#val-decode">decode</a> : string -&gt; object
  val <a href="#val-decodewith">decodeWith</a> : options -&gt; string -&gt; object
  val <a href="#val-decodegeom">decodeGeom</a> : string -&gt; GeoGeom.t
  val <a href="#val-decodegeomwith">decodeGeomWith</a> : options -&gt; string -&gt; GeoGeom.t
  val <a href="#val-decodefeatures">decodeFeatures</a> : string -&gt; feature list
  val <a href="#val-decodefeatureswith">decodeFeaturesWith</a> : options -&gt; string -&gt; feature list
  val <a href="#val-encode">encode</a> : object -&gt; string
  val <a href="#val-encodewith">encodeWith</a> : options -&gt; object -&gt; string
  val <a href="#val-encodepretty">encodePretty</a> : int -&gt; object -&gt; string
  val <a href="#val-encodegeom">encodeGeom</a> : GeoGeom.t -&gt; string
  val <a href="#val-encodegeomwith">encodeGeomWith</a> : options -&gt; GeoGeom.t -&gt; string
  val <a href="#val-encodefeatures">encodeFeatures</a> : feature list -&gt; string
  val <a href="#val-encodefeatureswith">encodeFeaturesWith</a> : options -&gt; feature list -&gt; string
  val <a href="#val-decodeseq">decodeSeq</a> : string -&gt; feature list
  val <a href="#val-decodeseqwith">decodeSeqWith</a> : options -&gt; string -&gt; feature list
  val <a href="#val-encodeseq">encodeSeq</a> : feature list -&gt; string
  val <a href="#val-encodeseqwith">encodeSeqWith</a> : options -&gt; feature list -&gt; string
  val <a href="#val-decodendjson">decodeNdjson</a> : string -&gt; feature list
  val <a href="#val-decodendjsonwith">decodeNdjsonWith</a> : options -&gt; string -&gt; feature list
  val <a href="#val-encodendjson">encodeNdjson</a> : feature list -&gt; string
  val <a href="#val-encodendjsonwith">encodeNdjsonWith</a> : options -&gt; feature list -&gt; string
  type <a href="#type-stream_reader">stream_reader</a>
  type <a href="#type-stream_writer">stream_writer</a>
  val <a href="#val-openstreamreader">openStreamReader</a> : {<a href="#fld-openstreamreader.format">format</a> : seq_format, <a href="#fld-openstreamreader.options">options</a> : options} -&gt; ByteSource.source -&gt; stream_reader
  val <a href="#val-openfeaturecollectionreader">openFeatureCollectionReader</a> : options -&gt; ByteSource.source -&gt; stream_reader
  val <a href="#val-nextfeature">nextFeature</a> : stream_reader -&gt; feature option
  val <a href="#val-foldstreamfeatures">foldStreamFeatures</a> : {<a href="#fld-foldstreamfeatures.format">format</a> : seq_format, <a href="#fld-foldstreamfeatures.options">options</a> : options} -&gt; ByteSource.source -&gt; (feature * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-appstreamfeatures">appStreamFeatures</a> : {<a href="#fld-appstreamfeatures.format">format</a> : seq_format, <a href="#fld-appstreamfeatures.options">options</a> : options} -&gt; ByteSource.source -&gt; (feature -&gt; unit) -&gt; unit
  val <a href="#val-closestreamreader">closeStreamReader</a> : stream_reader -&gt; unit
  val <a href="#val-openstreamwriter">openStreamWriter</a> : {<a href="#fld-openstreamwriter.format">format</a> : seq_format, <a href="#fld-openstreamwriter.options">options</a> : options} -&gt; ByteSink.sink -&gt; stream_writer
  val <a href="#val-writefeature">writeFeature</a> : stream_writer * feature -&gt; unit
  val <a href="#val-closestreamwriter">closeStreamWriter</a> : stream_writer -&gt; unit
end
</pre>

### <a name="type-feature_id"></a>`feature_id`

```sml
datatype feature_id =
    StringId of string
  | NumberId of string
```

Feature identifier allowed by RFC 7946 (string or JSON number).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stringid"></a>`StringId` | `string` |  |
| <a name="con-numberid"></a>`NumberId` | `string` |  |

### <a name="type-feature"></a>`feature`

```sml
type feature = {
  id : feature_id option,
  geometry : GeoGeom.t option,
  properties : (string * Json.value) list,
  bbox : GeoGeom.bbox option,
  foreign : (string * Json.value) list
}
```

A GeoJSON Feature with optional identifier, geometry, properties, bbox, and foreign members.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feature.id"></a>`id` | `feature_id option` |  |
| <a name="fld-feature.geometry"></a>`geometry` | `GeoGeom.t option` |  |
| <a name="fld-feature.properties"></a>`properties` | `(string * Json.value) list` |  |
| <a name="fld-feature.bbox"></a>`bbox` | `GeoGeom.bbox option` |  |
| <a name="fld-feature.foreign"></a>`foreign` | `(string * Json.value) list` |  |

### <a name="type-feature_collection"></a>`feature_collection`

```sml
type feature_collection = {
  features : feature list,
  bbox : GeoGeom.bbox option,
  foreign : (string * Json.value) list
}
```

A GeoJSON FeatureCollection with optional bbox and foreign members.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feature_collection.features"></a>`features` | `feature list` |  |
| <a name="fld-feature_collection.bbox"></a>`bbox` | `GeoGeom.bbox option` |  |
| <a name="fld-feature_collection.foreign"></a>`foreign` | `(string * Json.value) list` |  |

### <a name="type-object"></a>`object`

```sml
datatype object =
    GeomObject of {
      geometry : GeoGeom.t,
      bbox : GeoGeom.bbox option,
      foreign : (string * Json.value) list
    }
  | FeatureObject of feature
  | FeatureCollectionObject of feature_collection
```

Top-level GeoJSON object: Geometry, Feature, or FeatureCollection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-geomobject"></a>`GeomObject` | `{ geometry : GeoGeom.t, bbox : GeoGeom.bbox option, foreign : (string * Json.value) list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geomobject.geometry"></a>`geometry` | `GeoGeom.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geomobject.bbox"></a>`bbox` | `GeoGeom.bbox option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geomobject.foreign"></a>`foreign` | `(string * Json.value) list` |  |
| <a name="con-featureobject"></a>`FeatureObject` | `feature` |  |
| <a name="con-featurecollectionobject"></a>`FeatureCollectionObject` | `feature_collection` |  |

### <a name="type-seq_format"></a>`seq_format`

```sml
datatype seq_format =
    GeoJsonSeq
  | Ndjson
```

Streaming line/record framing mode for GeoJSON feature sequences.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-geojsonseq"></a>`GeoJsonSeq` |  | RFC 8142 `0x1E` RS-delimited GeoJSON Text Sequences. |
| <a name="con-ndjson"></a>`Ndjson` |  | Newline-delimited GeoJSON Lines. |

### <a name="type-options"></a>`options`

```sml
type options = {
  limits : GisLimits.limits,
  normalizeWinding : bool,
  splitAntimeridian : bool,
  emitBbox : bool,
  precision : int option
}
```

Options controlling coordinate limits, RFC 7946 winding/antimeridian normalization, and emission.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.limits"></a>`limits` | `GisLimits.limits` |  |
| <a name="fld-options.normalizewinding"></a>`normalizeWinding` | `bool` |  |
| <a name="fld-options.splitantimeridian"></a>`splitAntimeridian` | `bool` |  |
| <a name="fld-options.emitbbox"></a>`emitBbox` | `bool` |  |
| <a name="fld-options.precision"></a>`precision` | `int option` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default options using [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults) without mutating ring winding or antimeridian geometry.

**Example** `not (#normalizeWinding GeoJson.defaultOptions)`

### <a name="val-strictrfc7946options"></a>`strictRfc7946Options`

```sml
val strictRfc7946Options : options
```

Strict RFC 7946 preset enabling right-hand-rule ring winding and antimeridian splitting.

**Example** `#normalizeWinding GeoJson.strictRfc7946Options andalso #splitAntimeridian GeoJson.strictRfc7946Options`

## Feature and object helpers

### <a name="val-makefeature"></a>`makeFeature`

```sml
val makeFeature : GeoGeom.t option * (string * Json.value) list -> feature
```

`makeFeature (geomOpt, props)` constructs a [`feature`](#type-feature) with no id, bbox, or foreign members.

**Example** `length (#properties (GeoJson.makeFeature (NONE, [("k", Json.String "v")]))) = 1`

### <a name="val-makefeaturecollection"></a>`makeFeatureCollection`

```sml
val makeFeatureCollection : feature list -> feature_collection
```

`makeFeatureCollection features` constructs a [`feature_collection`](#type-feature_collection) with no bbox or foreign members.

### <a name="val-togeogeomfeature"></a>`toGeoGeomFeature`

```sml
val toGeoGeomFeature : feature -> GeoGeom.feature
```

`toGeoGeomFeature f` converts a GeoJSON [`feature`](#type-feature) into a string-property [`GeoGeom.feature`](../../gis/sig/GEO_GEOM.md#type-feature).

### <a name="val-fromgeogeomfeature"></a>`fromGeoGeomFeature`

```sml
val fromGeoGeomFeature : GeoGeom.feature -> feature
```

`fromGeoGeomFeature f` converts a [`GeoGeom.feature`](../../gis/sig/GEO_GEOM.md#type-feature) into a GeoJSON [`feature`](#type-feature).

## JSON value conversion

### <a name="val-fromjson"></a>`fromJson`

```sml
val fromJson : options -> Json.value -> object
```

`fromJson opts v` decodes a [`Json.value`](../../json/sig/JSON.md#type-value) into a GeoJSON [`object`](#type-object) under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-tojson"></a>`toJson`

```sml
val toJson : options -> object -> Json.value
```

`toJson opts obj` encodes a GeoJSON [`object`](#type-object) into a [`Json.value`](../../json/sig/JSON.md#type-value) under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` or `FormatError` on non-finite coordinates.

### <a name="val-geomfromjson"></a>`geomFromJson`

```sml
val geomFromJson : options -> Json.value -> GeoGeom.t
```

`geomFromJson opts v` decodes a GeoJSON geometry [`Json.value`](../../json/sig/JSON.md#type-value) into [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-geomtojson"></a>`geomToJson`

```sml
val geomToJson : options -> GeoGeom.t -> Json.value
```

`geomToJson opts g` encodes a [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t) into a GeoJSON geometry [`Json.value`](../../json/sig/JSON.md#type-value).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on non-finite coordinates.

## Whole-document decoding and encoding

### <a name="val-decode"></a>`decode`

```sml
val decode : string -> object
```

`decode s` parses RFC 7946 GeoJSON text `s` using [`defaultOptions`](#val-defaultoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

**Example** `case GeoJson.decode "{\"type\":\"Point\",\"coordinates\":[1,2]}" of GeoJson.GeomObject {geometry, ...} => GeoGeom.geomTypeName geometry = "Point" | _ => false`

### <a name="val-decodewith"></a>`decodeWith`

```sml
val decodeWith : options -> string -> object
```

`decodeWith opts s` parses GeoJSON text `s` under explicit `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-decodegeom"></a>`decodeGeom`

```sml
val decodeGeom : string -> GeoGeom.t
```

`decodeGeom s` parses any GeoJSON geometry, feature, or collection into a single [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

**Example** `GeoGeom.geomTypeName (GeoJson.decodeGeom "{\"type\":\"Point\",\"coordinates\":[3,4]}") = "Point"`

### <a name="val-decodegeomwith"></a>`decodeGeomWith`

```sml
val decodeGeomWith : options -> string -> GeoGeom.t
```

`decodeGeomWith opts s` parses GeoJSON `s` into [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t) under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-decodefeatures"></a>`decodeFeatures`

```sml
val decodeFeatures : string -> feature list
```

`decodeFeatures s` parses a Feature, FeatureCollection, or Geometry into a `feature list`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-decodefeatureswith"></a>`decodeFeaturesWith`

```sml
val decodeFeaturesWith : options -> string -> feature list
```

`decodeFeaturesWith opts s` parses features from `s` under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-encode"></a>`encode`

```sml
val encode : object -> string
```

`encode obj` serializes `obj` as compact GeoJSON text using [`defaultOptions`](#val-defaultoptions).

**Example** `String.isSubstring "\"Point\"" (GeoJson.encode (GeoJson.GeomObject {geometry = GeoGeom.point (GeoGeom.xy (1.0, 2.0)), bbox = NONE, foreign = []}))`

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : options -> object -> string
```

`encodeWith opts obj` serializes `obj` as compact GeoJSON text under `opts`.

### <a name="val-encodepretty"></a>`encodePretty`

```sml
val encodePretty : int -> object -> string
```

`encodePretty indent obj` serializes `obj` as indented GeoJSON text with `indent` spaces per level.

### <a name="val-encodegeom"></a>`encodeGeom`

```sml
val encodeGeom : GeoGeom.t -> string
```

`encodeGeom g` serializes `g` as compact GeoJSON geometry text using [`defaultOptions`](#val-defaultoptions).

**Example** `GeoGeom.equalsExact 1.0e~12 (GeoJson.decodeGeom (GeoJson.encodeGeom (GeoGeom.point (GeoGeom.xy (1.0, 2.0)))), GeoGeom.point (GeoGeom.xy (1.0, 2.0)))`

### <a name="val-encodegeomwith"></a>`encodeGeomWith`

```sml
val encodeGeomWith : options -> GeoGeom.t -> string
```

`encodeGeomWith opts g` serializes `g` as compact GeoJSON geometry text under `opts`.

### <a name="val-encodefeatures"></a>`encodeFeatures`

```sml
val encodeFeatures : feature list -> string
```

`encodeFeatures fs` serializes `fs` as a compact GeoJSON FeatureCollection.

### <a name="val-encodefeatureswith"></a>`encodeFeaturesWith`

```sml
val encodeFeaturesWith : options -> feature list -> string
```

`encodeFeaturesWith opts fs` serializes `fs` as a compact GeoJSON FeatureCollection under `opts`.

## RFC 8142 GeoJSON Text Sequences and NDJSON

### <a name="val-decodeseq"></a>`decodeSeq`

```sml
val decodeSeq : string -> feature list
```

`decodeSeq s` parses an RFC 8142 `0x1E`\-delimited GeoJSON Text Sequence string.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-decodeseqwith"></a>`decodeSeqWith`

```sml
val decodeSeqWith : options -> string -> feature list
```

`decodeSeqWith opts s` parses an RFC 8142 GeoJSON Text Sequence under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-encodeseq"></a>`encodeSeq`

```sml
val encodeSeq : feature list -> string
```

`encodeSeq fs` encodes features `fs` as an RFC 8142 `0x1E` GeoJSON Text Sequence.

**Example** `length (GeoJson.decodeSeq (GeoJson.encodeSeq [GeoJson.makeFeature (SOME (GeoGeom.point (GeoGeom.xy (1.0, 2.0))), [])])) = 1`

### <a name="val-encodeseqwith"></a>`encodeSeqWith`

```sml
val encodeSeqWith : options -> feature list -> string
```

`encodeSeqWith opts fs` encodes `fs` as an RFC 8142 GeoJSON Text Sequence under `opts`.

### <a name="val-decodendjson"></a>`decodeNdjson`

```sml
val decodeNdjson : string -> feature list
```

`decodeNdjson s` parses newline-delimited GeoJSON lines into a `feature list`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-decodendjsonwith"></a>`decodeNdjsonWith`

```sml
val decodeNdjsonWith : options -> string -> feature list
```

`decodeNdjsonWith opts s` parses NDJSON GeoJSON lines under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-encodendjson"></a>`encodeNdjson`

```sml
val encodeNdjson : feature list -> string
```

`encodeNdjson fs` encodes features `fs` as newline-delimited NDJSON.

**Example** `length (GeoJson.decodeNdjson (GeoJson.encodeNdjson [GeoJson.makeFeature (SOME (GeoGeom.point (GeoGeom.xy (1.0, 2.0))), [])])) = 1`

### <a name="val-encodendjsonwith"></a>`encodeNdjsonWith`

```sml
val encodeNdjsonWith : options -> feature list -> string
```

`encodeNdjsonWith opts fs` encodes `fs` as NDJSON under `opts`.

## O(1)-memory streaming reader and writer

### <a name="type-stream_reader"></a>`stream_reader`

```sml
type stream_reader
```

Pull-based constant-memory GeoJSON feature stream reader.

### <a name="type-stream_writer"></a>`stream_writer`

```sml
type stream_writer
```

Push-based constant-memory GeoJSON feature sequence writer.

### <a name="val-openstreamreader"></a>`openStreamReader`

```sml
val openStreamReader : {format : seq_format, options : options} -> ByteSource.source -> stream_reader
```

`openStreamReader {format, options} src` opens an O(1)-memory streaming reader over [`GeoJsonSeq`](#con-geojsonseq) or [`Ndjson`](#con-ndjson).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openstreamreader.format"></a>`format` | `seq_format` |  |
| <a name="fld-openstreamreader.options"></a>`options` | `options` |  |

### <a name="val-openfeaturecollectionreader"></a>`openFeatureCollectionReader`

```sml
val openFeatureCollectionReader : options -> ByteSource.source -> stream_reader
```

`openFeatureCollectionReader opts src` streams features one-by-one from a GeoJSON FeatureCollection in O(1) memory.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-nextfeature"></a>`nextFeature`

```sml
val nextFeature : stream_reader -> feature option
```

`nextFeature r` pulls and decodes the next [`feature`](#type-feature) from `r`, or `NONE` at EOF.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-foldstreamfeatures"></a>`foldStreamFeatures`

```sml
val foldStreamFeatures : {format : seq_format, options : options} -> ByteSource.source -> (feature * 'a -> 'a) -> 'a -> 'a
```

`foldStreamFeatures spec src f init` folds `f` left-to-right over every streamed feature in `src`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-foldstreamfeatures.format"></a>`format` | `seq_format` |  |
| <a name="fld-foldstreamfeatures.options"></a>`options` | `options` |  |

### <a name="val-appstreamfeatures"></a>`appStreamFeatures`

```sml
val appStreamFeatures : {format : seq_format, options : options} -> ByteSource.source -> (feature -> unit) -> unit
```

`appStreamFeatures spec src f` applies `f` to every streamed feature in `src`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-appstreamfeatures.format"></a>`format` | `seq_format` |  |
| <a name="fld-appstreamfeatures.options"></a>`options` | `options` |  |

### <a name="val-closestreamreader"></a>`closeStreamReader`

```sml
val closeStreamReader : stream_reader -> unit
```

`closeStreamReader r` marks `r` closed and releases underlying state (idempotent).

### <a name="val-openstreamwriter"></a>`openStreamWriter`

```sml
val openStreamWriter : {format : seq_format, options : options} -> ByteSink.sink -> stream_writer
```

`openStreamWriter {format, options} sink` opens an O(1)-memory streaming writer targeting `sink`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openstreamwriter.format"></a>`format` | `seq_format` |  |
| <a name="fld-openstreamwriter.options"></a>`options` | `options` |  |

### <a name="val-writefeature"></a>`writeFeature`

```sml
val writeFeature : stream_writer * feature -> unit
```

`writeFeature (w, feat)` encodes and writes a single feature record to `w`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `w` is already closed or `feat` contains non-finite coordinates.

### <a name="val-closestreamwriter"></a>`closeStreamWriter`

```sml
val closeStreamWriter : stream_writer -> unit
```

`closeStreamWriter w` flushes and closes `w` without closing the caller's underlying sink.

## See also

`GEO_GEOM`, `GEO_OVERLAY`, `GIS_LIMITS`

---

<sub>Generated by runedoc from lib/gis/io/geojson\_sig.sml; do not edit.</sub>
