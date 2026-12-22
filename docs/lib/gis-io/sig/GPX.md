# signature GPX

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GPX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/gis/io/gpx\_sig.sml](../../../../lib/gis/io/gpx_sig.sml) |

## Synopsis

```sml
signature GPX
structure Gpx :> GPX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Gpx`](../str/Gpx.md) | GPX 1.0 and 1.1 reader, writer, and GeoGeom converter (docs/plans/lib/gis.md, M10). | [lib/gis/io/gpx.sml](../../../../lib/gis/io/gpx.sml) |

GPX 1.0 and 1.1 reader, writer, and [`GeoGeom`](../../gis/str/GeoGeom.md) converter for `lib/gis/io`.

## Interface

<pre>
signature GPX =
sig
  datatype <a href="#type-version">version</a> =
      <a href="#con-v1_0">V1_0</a>
    | <a href="#con-v1_1">V1_1</a>
  type <a href="#type-bounds">bounds</a> = {
    <a href="#fld-bounds.minlat">minLat</a> : real,
    <a href="#fld-bounds.minlon">minLon</a> : real,
    <a href="#fld-bounds.maxlat">maxLat</a> : real,
    <a href="#fld-bounds.maxlon">maxLon</a> : real
  }
  type <a href="#type-link">link</a> = {
    <a href="#fld-link.href">href</a> : string,
    <a href="#fld-link.text">text</a> : string option,
    <a href="#fld-link.linktype">linkType</a> : string option
  }
  type <a href="#type-person">person</a> = {
    <a href="#fld-person.name">name</a> : string option,
    <a href="#fld-person.email">email</a> : string option,
    <a href="#fld-person.link">link</a> : link option
  }
  type <a href="#type-copyright">copyright</a> = {
    <a href="#fld-copyright.author">author</a> : string,
    <a href="#fld-copyright.year">year</a> : int option,
    <a href="#fld-copyright.license">license</a> : string option
  }
  type <a href="#type-metadata">metadata</a> = {
    <a href="#fld-metadata.name">name</a> : string option,
    <a href="#fld-metadata.desc">desc</a> : string option,
    <a href="#fld-metadata.author">author</a> : person option,
    <a href="#fld-metadata.copyright">copyright</a> : copyright option,
    <a href="#fld-metadata.links">links</a> : link list,
    <a href="#fld-metadata.time">time</a> : DateTime.instant option,
    <a href="#fld-metadata.keywords">keywords</a> : string option,
    <a href="#fld-metadata.bounds">bounds</a> : bounds option,
    <a href="#fld-metadata.extensions">extensions</a> : Xml.element list
  }
  type <a href="#type-waypoint">waypoint</a> = {
    <a href="#fld-waypoint.lat">lat</a> : real,
    <a href="#fld-waypoint.lon">lon</a> : real,
    <a href="#fld-waypoint.ele">ele</a> : real option,
    <a href="#fld-waypoint.time">time</a> : DateTime.instant option,
    <a href="#fld-waypoint.magvar">magVar</a> : real option,
    <a href="#fld-waypoint.geoidheight">geoidHeight</a> : real option,
    <a href="#fld-waypoint.name">name</a> : string option,
    <a href="#fld-waypoint.cmt">cmt</a> : string option,
    <a href="#fld-waypoint.desc">desc</a> : string option,
    <a href="#fld-waypoint.src">src</a> : string option,
    <a href="#fld-waypoint.links">links</a> : link list,
    <a href="#fld-waypoint.sym">sym</a> : string option,
    <a href="#fld-waypoint.wpttype">wptType</a> : string option,
    <a href="#fld-waypoint.fix">fix</a> : string option,
    <a href="#fld-waypoint.sat">sat</a> : int option,
    <a href="#fld-waypoint.hdop">hdop</a> : real option,
    <a href="#fld-waypoint.vdop">vdop</a> : real option,
    <a href="#fld-waypoint.pdop">pdop</a> : real option,
    <a href="#fld-waypoint.ageofdgpsdata">ageOfDgpsData</a> : real option,
    <a href="#fld-waypoint.dgpsid">dgpsId</a> : int option,
    <a href="#fld-waypoint.extensions">extensions</a> : Xml.element list
  }
  type <a href="#type-route">route</a> = {
    <a href="#fld-route.name">name</a> : string option,
    <a href="#fld-route.cmt">cmt</a> : string option,
    <a href="#fld-route.desc">desc</a> : string option,
    <a href="#fld-route.src">src</a> : string option,
    <a href="#fld-route.links">links</a> : link list,
    <a href="#fld-route.number">number</a> : int option,
    <a href="#fld-route.rtetype">rteType</a> : string option,
    <a href="#fld-route.extensions">extensions</a> : Xml.element list,
    <a href="#fld-route.points">points</a> : waypoint list
  }
  type <a href="#type-track_segment">track_segment</a> = {
    <a href="#fld-track_segment.points">points</a> : waypoint list,
    <a href="#fld-track_segment.extensions">extensions</a> : Xml.element list
  }
  type <a href="#type-track">track</a> = {
    <a href="#fld-track.name">name</a> : string option,
    <a href="#fld-track.cmt">cmt</a> : string option,
    <a href="#fld-track.desc">desc</a> : string option,
    <a href="#fld-track.src">src</a> : string option,
    <a href="#fld-track.links">links</a> : link list,
    <a href="#fld-track.number">number</a> : int option,
    <a href="#fld-track.trktype">trkType</a> : string option,
    <a href="#fld-track.extensions">extensions</a> : Xml.element list,
    <a href="#fld-track.segments">segments</a> : track_segment list
  }
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.version">version</a> : version,
    <a href="#fld-t.creator">creator</a> : string,
    <a href="#fld-t.metadata">metadata</a> : metadata option,
    <a href="#fld-t.waypoints">waypoints</a> : waypoint list,
    <a href="#fld-t.routes">routes</a> : route list,
    <a href="#fld-t.tracks">tracks</a> : track list,
    <a href="#fld-t.extensions">extensions</a> : Xml.element list
  }
  type <a href="#type-parse_options">parse_options</a> = {
    <a href="#fld-parse_options.limits">limits</a> : GisLimits.limits
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.pretty">pretty</a> : bool,
    <a href="#fld-write_options.writexmldecl">writeXmlDecl</a> : bool
  }
  val <a href="#val-defaultparseoptions">defaultParseOptions</a> : parse_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-makewaypoint">makeWaypoint</a> : real * real -&gt; waypoint
  val <a href="#val-empty">empty</a> : string -&gt; t
  val <a href="#val-parse">parse</a> : string -&gt; t
  val <a href="#val-parsewith">parseWith</a> : parse_options -&gt; string -&gt; t
  val <a href="#val-parsefile">parseFile</a> : string -&gt; t
  val <a href="#val-parsefilewith">parseFileWith</a> : parse_options -&gt; string -&gt; t
  val <a href="#val-fromxmldoc">fromXmlDoc</a> : parse_options -&gt; Xml.document -&gt; t
  val <a href="#val-toxmldoc">toXmlDoc</a> : write_options -&gt; t -&gt; Xml.document
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-tostringwith">toStringWith</a> : write_options -&gt; t -&gt; string
  val <a href="#val-writefile">writeFile</a> : string -&gt; t -&gt; unit
  val <a href="#val-writefilewith">writeFileWith</a> : write_options -&gt; string -&gt; t -&gt; unit
  val <a href="#val-waypointtocoord">waypointToCoord</a> : waypoint -&gt; GeoGeom.coord
  val <a href="#val-waypointtogeom">waypointToGeom</a> : waypoint -&gt; GeoGeom.t
  val <a href="#val-routetogeom">routeToGeom</a> : route -&gt; GeoGeom.t
  val <a href="#val-tracktogeom">trackToGeom</a> : track -&gt; GeoGeom.t
  val <a href="#val-togeogeom">toGeoGeom</a> : t -&gt; GeoGeom.t
  val <a href="#val-fromgeogeom">fromGeoGeom</a> : {<a href="#fld-fromgeogeom.creator">creator</a> : string, <a href="#fld-fromgeogeom.name">name</a> : string option} -&gt; GeoGeom.t -&gt; t
  val <a href="#val-tofeatures">toFeatures</a> : t -&gt; GeoGeom.feature list
  val <a href="#val-fromfeatures">fromFeatures</a> : {<a href="#fld-fromfeatures.creator">creator</a> : string} -&gt; GeoGeom.feature list -&gt; t
end
</pre>

### <a name="type-version"></a>`version`

```sml
datatype version =
    V1_0
  | V1_1
```

GPX schema version (`1.0` or `1.1`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-v1_0"></a>`V1_0` |  | GPX 1.0 (`http://www.topografix.com/GPX/1/0`). |
| <a name="con-v1_1"></a>`V1_1` |  | GPX 1.1 (`http://www.topografix.com/GPX/1/1`). |

### <a name="type-bounds"></a>`bounds`

```sml
type bounds = {
  minLat : real,
  minLon : real,
  maxLat : real,
  maxLon : real
}
```

Geographic bounding box in WGS 84 degrees.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bounds.minlat"></a>`minLat` | `real` |  |
| <a name="fld-bounds.minlon"></a>`minLon` | `real` |  |
| <a name="fld-bounds.maxlat"></a>`maxLat` | `real` |  |
| <a name="fld-bounds.maxlon"></a>`maxLon` | `real` |  |

### <a name="type-link"></a>`link`

```sml
type link = {
  href : string,
  text : string option,
  linkType : string option
}
```

External hyperlink attached to GPX metadata, waypoints, routes, or tracks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-link.href"></a>`href` | `string` |  |
| <a name="fld-link.text"></a>`text` | `string option` |  |
| <a name="fld-link.linktype"></a>`linkType` | `string option` |  |

### <a name="type-person"></a>`person`

```sml
type person = {
  name : string option,
  email : string option,
  link : link option
}
```

Author or contact person metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-person.name"></a>`name` | `string option` |  |
| <a name="fld-person.email"></a>`email` | `string option` |  |
| <a name="fld-person.link"></a>`link` | `link option` |  |

### <a name="type-copyright"></a>`copyright`

```sml
type copyright = {
  author : string,
  year : int option,
  license : string option
}
```

Copyright attribution metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-copyright.author"></a>`author` | `string` |  |
| <a name="fld-copyright.year"></a>`year` | `int option` |  |
| <a name="fld-copyright.license"></a>`license` | `string option` |  |

### <a name="type-metadata"></a>`metadata`

```sml
type metadata = {
  name : string option,
  desc : string option,
  author : person option,
  copyright : copyright option,
  links : link list,
  time : DateTime.instant option,
  keywords : string option,
  bounds : bounds option,
  extensions : Xml.element list
}
```

Document-level GPX metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata.name"></a>`name` | `string option` |  |
| <a name="fld-metadata.desc"></a>`desc` | `string option` |  |
| <a name="fld-metadata.author"></a>`author` | `person option` |  |
| <a name="fld-metadata.copyright"></a>`copyright` | `copyright option` |  |
| <a name="fld-metadata.links"></a>`links` | `link list` |  |
| <a name="fld-metadata.time"></a>`time` | `DateTime.instant option` |  |
| <a name="fld-metadata.keywords"></a>`keywords` | `string option` |  |
| <a name="fld-metadata.bounds"></a>`bounds` | `bounds option` |  |
| <a name="fld-metadata.extensions"></a>`extensions` | `Xml.element list` |  |

### <a name="type-waypoint"></a>`waypoint`

```sml
type waypoint = {
  lat : real,
  lon : real,
  ele : real option,
  time : DateTime.instant option,
  magVar : real option,
  geoidHeight : real option,
  name : string option,
  cmt : string option,
  desc : string option,
  src : string option,
  links : link list,
  sym : string option,
  wptType : string option,
  fix : string option,
  sat : int option,
  hdop : real option,
  vdop : real option,
  pdop : real option,
  ageOfDgpsData : real option,
  dgpsId : int option,
  extensions : Xml.element list
}
```

Waypoint, route point, or track point (`wpt`, `rtept`, `trkpt`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-waypoint.lat"></a>`lat` | `real` |  |
| <a name="fld-waypoint.lon"></a>`lon` | `real` |  |
| <a name="fld-waypoint.ele"></a>`ele` | `real option` |  |
| <a name="fld-waypoint.time"></a>`time` | `DateTime.instant option` |  |
| <a name="fld-waypoint.magvar"></a>`magVar` | `real option` |  |
| <a name="fld-waypoint.geoidheight"></a>`geoidHeight` | `real option` |  |
| <a name="fld-waypoint.name"></a>`name` | `string option` |  |
| <a name="fld-waypoint.cmt"></a>`cmt` | `string option` |  |
| <a name="fld-waypoint.desc"></a>`desc` | `string option` |  |
| <a name="fld-waypoint.src"></a>`src` | `string option` |  |
| <a name="fld-waypoint.links"></a>`links` | `link list` |  |
| <a name="fld-waypoint.sym"></a>`sym` | `string option` |  |
| <a name="fld-waypoint.wpttype"></a>`wptType` | `string option` |  |
| <a name="fld-waypoint.fix"></a>`fix` | `string option` |  |
| <a name="fld-waypoint.sat"></a>`sat` | `int option` |  |
| <a name="fld-waypoint.hdop"></a>`hdop` | `real option` |  |
| <a name="fld-waypoint.vdop"></a>`vdop` | `real option` |  |
| <a name="fld-waypoint.pdop"></a>`pdop` | `real option` |  |
| <a name="fld-waypoint.ageofdgpsdata"></a>`ageOfDgpsData` | `real option` |  |
| <a name="fld-waypoint.dgpsid"></a>`dgpsId` | `int option` |  |
| <a name="fld-waypoint.extensions"></a>`extensions` | `Xml.element list` |  |

### <a name="type-route"></a>`route`

```sml
type route = {
  name : string option,
  cmt : string option,
  desc : string option,
  src : string option,
  links : link list,
  number : int option,
  rteType : string option,
  extensions : Xml.element list,
  points : waypoint list
}
```

Ordered sequence of route waypoints (`rte`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-route.name"></a>`name` | `string option` |  |
| <a name="fld-route.cmt"></a>`cmt` | `string option` |  |
| <a name="fld-route.desc"></a>`desc` | `string option` |  |
| <a name="fld-route.src"></a>`src` | `string option` |  |
| <a name="fld-route.links"></a>`links` | `link list` |  |
| <a name="fld-route.number"></a>`number` | `int option` |  |
| <a name="fld-route.rtetype"></a>`rteType` | `string option` |  |
| <a name="fld-route.extensions"></a>`extensions` | `Xml.element list` |  |
| <a name="fld-route.points"></a>`points` | `waypoint list` |  |

### <a name="type-track_segment"></a>`track_segment`

```sml
type track_segment = {
  points : waypoint list,
  extensions : Xml.element list
}
```

Continuous track segment (`trkseg`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-track_segment.points"></a>`points` | `waypoint list` |  |
| <a name="fld-track_segment.extensions"></a>`extensions` | `Xml.element list` |  |

### <a name="type-track"></a>`track`

```sml
type track = {
  name : string option,
  cmt : string option,
  desc : string option,
  src : string option,
  links : link list,
  number : int option,
  trkType : string option,
  extensions : Xml.element list,
  segments : track_segment list
}
```

Track composed of ordered track segments (`trk`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-track.name"></a>`name` | `string option` |  |
| <a name="fld-track.cmt"></a>`cmt` | `string option` |  |
| <a name="fld-track.desc"></a>`desc` | `string option` |  |
| <a name="fld-track.src"></a>`src` | `string option` |  |
| <a name="fld-track.links"></a>`links` | `link list` |  |
| <a name="fld-track.number"></a>`number` | `int option` |  |
| <a name="fld-track.trktype"></a>`trkType` | `string option` |  |
| <a name="fld-track.extensions"></a>`extensions` | `Xml.element list` |  |
| <a name="fld-track.segments"></a>`segments` | `track_segment list` |  |

### <a name="type-t"></a>`t`

```sml
type t = {
  version : version,
  creator : string,
  metadata : metadata option,
  waypoints : waypoint list,
  routes : route list,
  tracks : track list,
  extensions : Xml.element list
}
```

Complete parsed GPX document.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.version"></a>`version` | `version` |  |
| <a name="fld-t.creator"></a>`creator` | `string` |  |
| <a name="fld-t.metadata"></a>`metadata` | `metadata option` |  |
| <a name="fld-t.waypoints"></a>`waypoints` | `waypoint list` |  |
| <a name="fld-t.routes"></a>`routes` | `route list` |  |
| <a name="fld-t.tracks"></a>`tracks` | `track list` |  |
| <a name="fld-t.extensions"></a>`extensions` | `Xml.element list` |  |

### <a name="type-parse_options"></a>`parse_options`

```sml
type parse_options = {
  limits : GisLimits.limits
}
```

Options controlling GPX XML parsing and resource bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse_options.limits"></a>`limits` | `GisLimits.limits` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  pretty : bool,
  writeXmlDecl : bool
}
```

Options controlling GPX XML serialization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.pretty"></a>`pretty` | `bool` |  |
| <a name="fld-write_options.writexmldecl"></a>`writeXmlDecl` | `bool` |  |

### <a name="val-defaultparseoptions"></a>`defaultParseOptions`

```sml
val defaultParseOptions : parse_options
```

Default parser options enforcing [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults).

**Example** `#maxNestingDepth (#limits defaultParseOptions) = 64`

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default writer options emitting compact XML with an XML declaration.

**Example** `#writeXmlDecl defaultWriteOptions`

### <a name="val-makewaypoint"></a>`makeWaypoint`

```sml
val makeWaypoint : real * real -> waypoint
```

`makeWaypoint (lat, lon)` constructs a minimal waypoint at `(lat, lon)`.

**Example** `Real.== (#lat (makeWaypoint (37.77, ~122.41)), 37.77)`

### <a name="val-empty"></a>`empty`

```sml
val empty : string -> t
```

`empty creator` constructs an empty GPX 1.1 document with the given `creator` string.

**Example** `length (#waypoints (empty "rune")) = 0`

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> t
```

`parse xml` parses a GPX 1.0 or 1.1 XML string using [`defaultParseOptions`](#val-defaultparseoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

**Example** `#creator (parse "<gpx version=\"1.1\" creator=\"test\"/>") = "test"`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : parse_options -> string -> t
```

`parseWith opts xml` parses a GPX 1.0 or 1.1 XML string under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : string -> t
```

`parseFile path` reads and parses a GPX file from `path` under [`defaultParseOptions`](#val-defaultparseoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed XML or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file error.

### <a name="val-parsefilewith"></a>`parseFileWith`

```sml
val parseFileWith : parse_options -> string -> t
```

`parseFileWith opts path` reads and parses a GPX file from `path` under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed XML or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file error.

### <a name="val-fromxmldoc"></a>`fromXmlDoc`

```sml
val fromXmlDoc : parse_options -> Xml.document -> t
```

`fromXmlDoc opts doc` decodes a GPX document from a parsed [`Xml.document`](../../xml/sig/XML.md#type-document).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-toxmldoc"></a>`toXmlDoc`

```sml
val toXmlDoc : write_options -> t -> Xml.document
```

`toXmlDoc opts gpx` serializes `gpx` into an [`Xml.document`](../../xml/sig/XML.md#type-document).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on invalid coordinates.

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString gpx` serializes `gpx` to XML text using [`defaultWriteOptions`](#val-defaultwriteoptions).

**Example** `String.isSubstring "<gpx" (toString (empty "rune"))`

### <a name="val-tostringwith"></a>`toStringWith`

```sml
val toStringWith : write_options -> t -> string
```

`toStringWith opts gpx` serializes `gpx` to XML text according to `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on invalid coordinates.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> t -> unit
```

`writeFile path gpx` atomically writes `toString gpx` to `path`.

### <a name="val-writefilewith"></a>`writeFileWith`

```sml
val writeFileWith : write_options -> string -> t -> unit
```

`writeFileWith opts path gpx` atomically writes `toStringWith opts gpx` to `path`.

### <a name="val-waypointtocoord"></a>`waypointToCoord`

```sml
val waypointToCoord : waypoint -> GeoGeom.coord
```

`waypointToCoord wpt` converts `wpt` to a [`GeoGeom.coord`](../../gis/sig/GEO_GEOM.md#type-coord) (`x = lon`, `y = lat`, `z = ele`, `m = epochSec`).

### <a name="val-waypointtogeom"></a>`waypointToGeom`

```sml
val waypointToGeom : waypoint -> GeoGeom.t
```

`waypointToGeom wpt` converts `wpt` to a [`GeoGeom.Point`](../../gis/sig/GEO_GEOM.md#con-point) with `srid = SOME 4326`.

**Example** `#srid (waypointToGeom (makeWaypoint (10.0, 20.0))) = SOME 4326`

### <a name="val-routetogeom"></a>`routeToGeom`

```sml
val routeToGeom : route -> GeoGeom.t
```

`routeToGeom rte` converts `rte` to a [`GeoGeom.LineString`](../../gis/sig/GEO_GEOM.md#con-linestring) with `srid = SOME 4326`.

### <a name="val-tracktogeom"></a>`trackToGeom`

```sml
val trackToGeom : track -> GeoGeom.t
```

`trackToGeom trk` converts `trk` to a [`GeoGeom.LineString`](../../gis/sig/GEO_GEOM.md#con-linestring) (1 segment) or [`GeoGeom.MultiLineString`](../../gis/sig/GEO_GEOM.md#con-multilinestring) with `srid = SOME 4326`.

### <a name="val-togeogeom"></a>`toGeoGeom`

```sml
val toGeoGeom : t -> GeoGeom.t
```

`toGeoGeom gpx` converts all waypoints, routes, and tracks of `gpx` into a single [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t) (`srid = SOME 4326`).

### <a name="val-fromgeogeom"></a>`fromGeoGeom`

```sml
val fromGeoGeom : {creator : string, name : string option} -> GeoGeom.t -> t
```

`fromGeoGeom {creator, name} geom` converts a [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t) into a GPX 1.1 document of waypoints and tracks.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on non-finite or out-of-range WGS 84 coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgeogeom.creator"></a>`creator` | `string` |  |
| <a name="fld-fromgeogeom.name"></a>`name` | `string option` |  |

### <a name="val-tofeatures"></a>`toFeatures`

```sml
val toFeatures : t -> GeoGeom.feature list
```

`toFeatures gpx` extracts waypoints, routes, and tracks as `GeoGeom.feature list` with `srid = SOME 4326`.

### <a name="val-fromfeatures"></a>`fromFeatures`

```sml
val fromFeatures : {creator : string} -> GeoGeom.feature list -> t
```

`fromFeatures {creator} fs` builds a GPX 1.1 document from `GeoGeom.feature list`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on invalid coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromfeatures.creator"></a>`creator` | `string` |  |

## See also

`GEO_GEOM`, [`KML`](../sig/KML.md), [`GEO_GML`](../sig/GEO_GML.md), `GIS_LIMITS`

---

<sub>Generated by runedoc from lib/gis/io/gpx\_sig.sml; do not edit.</sub>
