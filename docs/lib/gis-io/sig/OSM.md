# signature OSM

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **OSM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 48 of 48 entries documented |
| Tests | not listed |
| Source | [lib/gis/io/osm\_sig.sml](../../../../lib/gis/io/osm_sig.sml) |

## Synopsis

```sml
signature OSM
structure Osm :> OSM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Osm`](../str/Osm.md) | OpenStreetMap .osm.pbf and .osm XML streaming reader, writer, and geometry assembler (docs/plans/lib/gis.md, M11). | [lib/gis/io/osm.sml](../../../../lib/gis/io/osm.sml) |

OpenStreetMap `.osm.pbf` and `.osm` XML streaming reader, writer, and geometry
assembler for `lib/gis/io`.

## Contents

[Whole-document codecs](#whole-document-codecs) &middot;
[Bounded-memory streaming reader and writer](#bounded-memory-streaming-reader-and-writer) &middot;
[Geometry assembly](#geometry-assembly)

## Interface

<pre>
signature OSM =
sig
  datatype <a href="#type-format">format</a> =
      <a href="#con-pbf">Pbf</a>
    | <a href="#con-osmxml">OsmXml</a>
  datatype <a href="#type-compression">compression</a> =
      <a href="#con-raw">Raw</a>
    | <a href="#con-zlib">Zlib</a>
    | <a href="#con-lz4">Lz4</a>
    | <a href="#con-zstd">Zstd</a>
  datatype <a href="#type-member_type">member_type</a> =
      <a href="#con-nodemember">NodeMember</a>
    | <a href="#con-waymember">WayMember</a>
    | <a href="#con-relationmember">RelationMember</a>
  type <a href="#type-info">info</a> = {
    <a href="#fld-info.version">version</a> : int option,
    <a href="#fld-info.timestamp">timestamp</a> : DateTime.instant option,
    <a href="#fld-info.changeset">changeset</a> : IntInf.int option,
    <a href="#fld-info.uid">uid</a> : int option,
    <a href="#fld-info.user">user</a> : string option,
    <a href="#fld-info.visible">visible</a> : bool option
  }
  type <a href="#type-node">node</a> = {
    <a href="#fld-node.id">id</a> : IntInf.int,
    <a href="#fld-node.lat">lat</a> : real,
    <a href="#fld-node.lon">lon</a> : real,
    <a href="#fld-node.tags">tags</a> : (string * string) list,
    <a href="#fld-node.info">info</a> : info option
  }
  type <a href="#type-way">way</a> = {
    <a href="#fld-way.id">id</a> : IntInf.int,
    <a href="#fld-way.refs">refs</a> : IntInf.int vector,
    <a href="#fld-way.tags">tags</a> : (string * string) list,
    <a href="#fld-way.info">info</a> : info option
  }
  type <a href="#type-relation_member">relation_member</a> = {
    <a href="#fld-relation_member.membertype">memberType</a> : member_type,
    <a href="#fld-relation_member.refid">refId</a> : IntInf.int,
    <a href="#fld-relation_member.role">role</a> : string
  }
  type <a href="#type-relation">relation</a> = {
    <a href="#fld-relation.id">id</a> : IntInf.int,
    <a href="#fld-relation.members">members</a> : relation_member list,
    <a href="#fld-relation.tags">tags</a> : (string * string) list,
    <a href="#fld-relation.info">info</a> : info option
  }
  type <a href="#type-changeset">changeset</a> = {
    <a href="#fld-changeset.id">id</a> : IntInf.int,
    <a href="#fld-changeset.uid">uid</a> : int option,
    <a href="#fld-changeset.user">user</a> : string option,
    <a href="#fld-changeset.createdat">createdAt</a> : DateTime.instant option,
    <a href="#fld-changeset.closedat">closedAt</a> : DateTime.instant option,
    <a href="#fld-changeset.openflag">openFlag</a> : bool option,
    <a href="#fld-changeset.minlat">minLat</a> : real option,
    <a href="#fld-changeset.minlon">minLon</a> : real option,
    <a href="#fld-changeset.maxlat">maxLat</a> : real option,
    <a href="#fld-changeset.maxlon">maxLon</a> : real option,
    <a href="#fld-changeset.numchanges">numChanges</a> : int option,
    <a href="#fld-changeset.commentscount">commentsCount</a> : int option,
    <a href="#fld-changeset.tags">tags</a> : (string * string) list
  }
  type <a href="#type-header_bbox">header_bbox</a> = {
    <a href="#fld-header_bbox.left">left</a> : real,
    <a href="#fld-header_bbox.right">right</a> : real,
    <a href="#fld-header_bbox.top">top</a> : real,
    <a href="#fld-header_bbox.bottom">bottom</a> : real
  }
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.bbox">bbox</a> : header_bbox option,
    <a href="#fld-header.requiredfeatures">requiredFeatures</a> : string list,
    <a href="#fld-header.optionalfeatures">optionalFeatures</a> : string list,
    <a href="#fld-header.writingprogram">writingProgram</a> : string option,
    <a href="#fld-header.source">source</a> : string option,
    <a href="#fld-header.osmosisreplicationtimestamp">osmosisReplicationTimestamp</a> : IntInf.int option,
    <a href="#fld-header.osmosisreplicationseqnum">osmosisReplicationSeqNum</a> : IntInf.int option,
    <a href="#fld-header.osmosisreplicationbaseurl">osmosisReplicationBaseUrl</a> : string option
  }
  datatype <a href="#type-element">element</a> =
      <a href="#con-nodeelem">NodeElem</a> of node
    | <a href="#con-wayelem">WayElem</a> of way
    | <a href="#con-relationelem">RelationElem</a> of relation
    | <a href="#con-changesetelem">ChangesetElem</a> of changeset
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.header">header</a> : header option,
    <a href="#fld-document.nodes">nodes</a> : node list,
    <a href="#fld-document.ways">ways</a> : way list,
    <a href="#fld-document.relations">relations</a> : relation list,
    <a href="#fld-document.changesets">changesets</a> : changeset list
  }
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : GisLimits.limits,
    <a href="#fld-read_options.includeinfo">includeInfo</a> : bool
  }
  type <a href="#type-pbf_write_options">pbf_write_options</a> = {
    <a href="#fld-pbf_write_options.compression">compression</a> : compression,
    <a href="#fld-pbf_write_options.usedensenodes">useDenseNodes</a> : bool,
    <a href="#fld-pbf_write_options.granularity">granularity</a> : int,
    <a href="#fld-pbf_write_options.dategranularity">dateGranularity</a> : int,
    <a href="#fld-pbf_write_options.blocksize">blockSize</a> : int
  }
  type <a href="#type-xml_write_options">xml_write_options</a> = {
    <a href="#fld-xml_write_options.pretty">pretty</a> : bool,
    <a href="#fld-xml_write_options.writexmldecl">writeXmlDecl</a> : bool,
    <a href="#fld-xml_write_options.generator">generator</a> : string
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  val <a href="#val-defaultpbfwriteoptions">defaultPbfWriteOptions</a> : pbf_write_options
  val <a href="#val-defaultxmlwriteoptions">defaultXmlWriteOptions</a> : xml_write_options
  val <a href="#val-empty">empty</a> : document
  val <a href="#val-decodepbf">decodePbf</a> : Word8Vector.vector -&gt; document
  val <a href="#val-decodepbfwith">decodePbfWith</a> : read_options -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-encodepbf">encodePbf</a> : document -&gt; Word8Vector.vector
  val <a href="#val-encodepbfwith">encodePbfWith</a> : pbf_write_options -&gt; document -&gt; Word8Vector.vector
  val <a href="#val-decodexml">decodeXml</a> : string -&gt; document
  val <a href="#val-decodexmlwith">decodeXmlWith</a> : read_options -&gt; string -&gt; document
  val <a href="#val-encodexml">encodeXml</a> : document -&gt; string
  val <a href="#val-encodexmlwith">encodeXmlWith</a> : xml_write_options -&gt; document -&gt; string
  val <a href="#val-readfile">readFile</a> : format -&gt; string -&gt; document
  val <a href="#val-readfilewith">readFileWith</a> : format * read_options -&gt; string -&gt; document
  val <a href="#val-writepbffile">writePbfFile</a> : pbf_write_options -&gt; string -&gt; document -&gt; unit
  val <a href="#val-writexmlfile">writeXmlFile</a> : xml_write_options -&gt; string -&gt; document -&gt; unit
  type <a href="#type-stream_reader">stream_reader</a>
  type <a href="#type-stream_writer">stream_writer</a>
  val <a href="#val-openreader">openReader</a> : {<a href="#fld-openreader.format">format</a> : format, <a href="#fld-openreader.options">options</a> : read_options} -&gt; ByteSource.source -&gt; stream_reader
  val <a href="#val-readerheader">readerHeader</a> : stream_reader -&gt; header option
  val <a href="#val-nextelement">nextElement</a> : stream_reader -&gt; element option
  val <a href="#val-foldelements">foldElements</a> : {<a href="#fld-foldelements.format">format</a> : format, <a href="#fld-foldelements.options">options</a> : read_options} -&gt; ByteSource.source -&gt; (element * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-appelements">appElements</a> : {<a href="#fld-appelements.format">format</a> : format, <a href="#fld-appelements.options">options</a> : read_options} -&gt; ByteSource.source -&gt; (element -&gt; unit) -&gt; unit
  val <a href="#val-closereader">closeReader</a> : stream_reader -&gt; unit
  val <a href="#val-openpbfwriter">openPbfWriter</a> : pbf_write_options -&gt; header option -&gt; ByteSink.sink -&gt; stream_writer
  val <a href="#val-openxmlwriter">openXmlWriter</a> : xml_write_options -&gt; header option -&gt; ByteSink.sink -&gt; stream_writer
  val <a href="#val-writeelement">writeElement</a> : stream_writer * element -&gt; unit
  val <a href="#val-closewriter">closeWriter</a> : stream_writer -&gt; unit
  val <a href="#val-waytolinestring">wayToLineString</a> : (IntInf.int -&gt; (real * real) option) -&gt; way -&gt; GeoGeom.t option
  val <a href="#val-waytopolygon">wayToPolygon</a> : (IntInf.int -&gt; (real * real) option) -&gt; way -&gt; GeoGeom.t option
  val <a href="#val-relationtomultipolygon">relationToMultiPolygon</a> :
    (IntInf.int -&gt; (real * real) option) * (IntInf.int -&gt; way option) -&gt; relation -&gt; GeoGeom.t option
  val <a href="#val-assemblefeatures">assembleFeatures</a> : document -&gt; GeoGeom.feature list
end
</pre>

### <a name="type-format"></a>`format`

```sml
datatype format =
    Pbf
  | OsmXml
```

Wire format selector for OSM streams and files.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pbf"></a>`Pbf` |  | Binary OpenStreetMap Protocolbuffer Binary Format (`.osm.pbf`). |
| <a name="con-osmxml"></a>`OsmXml` |  | OpenStreetMap XML 0.6 format (`.osm`). |

### <a name="type-compression"></a>`compression`

```sml
datatype compression =
    Raw
  | Zlib
  | Lz4
  | Zstd
```

Payload compression codec used inside `.osm.pbf` Blob blocks.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-raw"></a>`Raw` |  | Uncompressed raw Protobuf bytes. |
| <a name="con-zlib"></a>`Zlib` |  | RFC 1950 zlib compression. |
| <a name="con-lz4"></a>`Lz4` |  | LZ4 block/frame compression. |
| <a name="con-zstd"></a>`Zstd` |  | Zstandard compression. |

### <a name="type-member_type"></a>`member_type`

```sml
datatype member_type =
    NodeMember
  | WayMember
  | RelationMember
```

Target element kind referenced by an OSM relation member.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nodemember"></a>`NodeMember` |  |  |
| <a name="con-waymember"></a>`WayMember` |  |  |
| <a name="con-relationmember"></a>`RelationMember` |  |  |

### <a name="type-info"></a>`info`

```sml
type info = {
  version : int option,
  timestamp : DateTime.instant option,
  changeset : IntInf.int option,
  uid : int option,
  user : string option,
  visible : bool option
}
```

Optional OSM changeset and attribution metadata attached to primitives.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.version"></a>`version` | `int option` |  |
| <a name="fld-info.timestamp"></a>`timestamp` | `DateTime.instant option` |  |
| <a name="fld-info.changeset"></a>`changeset` | `IntInf.int option` |  |
| <a name="fld-info.uid"></a>`uid` | `int option` |  |
| <a name="fld-info.user"></a>`user` | `string option` |  |
| <a name="fld-info.visible"></a>`visible` | `bool option` |  |

### <a name="type-node"></a>`node`

```sml
type node = {
  id : IntInf.int,
  lat : real,
  lon : real,
  tags : (string * string) list,
  info : info option
}
```

OSM point primitive ([`node`](#type-node)) with WGS 84 latitude and longitude in degrees.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-node.id"></a>`id` | `IntInf.int` |  |
| <a name="fld-node.lat"></a>`lat` | `real` |  |
| <a name="fld-node.lon"></a>`lon` | `real` |  |
| <a name="fld-node.tags"></a>`tags` | `(string * string) list` |  |
| <a name="fld-node.info"></a>`info` | `info option` |  |

### <a name="type-way"></a>`way`

```sml
type way = {
  id : IntInf.int,
  refs : IntInf.int vector,
  tags : (string * string) list,
  info : info option
}
```

OSM ordered polyline/area primitive ([`way`](#type-way)) referencing node IDs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-way.id"></a>`id` | `IntInf.int` |  |
| <a name="fld-way.refs"></a>`refs` | `IntInf.int vector` |  |
| <a name="fld-way.tags"></a>`tags` | `(string * string) list` |  |
| <a name="fld-way.info"></a>`info` | `info option` |  |

### <a name="type-relation_member"></a>`relation_member`

```sml
type relation_member = {
  memberType : member_type,
  refId : IntInf.int,
  role : string
}
```

Single member reference inside an OSM relation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-relation_member.membertype"></a>`memberType` | `member_type` |  |
| <a name="fld-relation_member.refid"></a>`refId` | `IntInf.int` |  |
| <a name="fld-relation_member.role"></a>`role` | `string` |  |

### <a name="type-relation"></a>`relation`

```sml
type relation = {
  id : IntInf.int,
  members : relation_member list,
  tags : (string * string) list,
  info : info option
}
```

OSM grouping primitive ([`relation`](#type-relation)) linking ordered typed members.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-relation.id"></a>`id` | `IntInf.int` |  |
| <a name="fld-relation.members"></a>`members` | `relation_member list` |  |
| <a name="fld-relation.tags"></a>`tags` | `(string * string) list` |  |
| <a name="fld-relation.info"></a>`info` | `info option` |  |

### <a name="type-changeset"></a>`changeset`

```sml
type changeset = {
  id : IntInf.int,
  uid : int option,
  user : string option,
  createdAt : DateTime.instant option,
  closedAt : DateTime.instant option,
  openFlag : bool option,
  minLat : real option,
  minLon : real option,
  maxLat : real option,
  maxLon : real option,
  numChanges : int option,
  commentsCount : int option,
  tags : (string * string) list
}
```

OSM changeset primitive summarizing an edit transaction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-changeset.id"></a>`id` | `IntInf.int` |  |
| <a name="fld-changeset.uid"></a>`uid` | `int option` |  |
| <a name="fld-changeset.user"></a>`user` | `string option` |  |
| <a name="fld-changeset.createdat"></a>`createdAt` | `DateTime.instant option` |  |
| <a name="fld-changeset.closedat"></a>`closedAt` | `DateTime.instant option` |  |
| <a name="fld-changeset.openflag"></a>`openFlag` | `bool option` |  |
| <a name="fld-changeset.minlat"></a>`minLat` | `real option` |  |
| <a name="fld-changeset.minlon"></a>`minLon` | `real option` |  |
| <a name="fld-changeset.maxlat"></a>`maxLat` | `real option` |  |
| <a name="fld-changeset.maxlon"></a>`maxLon` | `real option` |  |
| <a name="fld-changeset.numchanges"></a>`numChanges` | `int option` |  |
| <a name="fld-changeset.commentscount"></a>`commentsCount` | `int option` |  |
| <a name="fld-changeset.tags"></a>`tags` | `(string * string) list` |  |

### <a name="type-header_bbox"></a>`header_bbox`

```sml
type header_bbox = {
  left : real,
  right : real,
  top : real,
  bottom : real
}
```

Geographic bounding box in WGS 84 degrees declared in an OSM header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header_bbox.left"></a>`left` | `real` |  |
| <a name="fld-header_bbox.right"></a>`right` | `real` |  |
| <a name="fld-header_bbox.top"></a>`top` | `real` |  |
| <a name="fld-header_bbox.bottom"></a>`bottom` | `real` |  |

### <a name="type-header"></a>`header`

```sml
type header = {
  bbox : header_bbox option,
  requiredFeatures : string list,
  optionalFeatures : string list,
  writingProgram : string option,
  source : string option,
  osmosisReplicationTimestamp : IntInf.int option,
  osmosisReplicationSeqNum : IntInf.int option,
  osmosisReplicationBaseUrl : string option
}
```

File/stream header metadata from `OSMHeader` or `<osm>` attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.bbox"></a>`bbox` | `header_bbox option` |  |
| <a name="fld-header.requiredfeatures"></a>`requiredFeatures` | `string list` |  |
| <a name="fld-header.optionalfeatures"></a>`optionalFeatures` | `string list` |  |
| <a name="fld-header.writingprogram"></a>`writingProgram` | `string option` |  |
| <a name="fld-header.source"></a>`source` | `string option` |  |
| <a name="fld-header.osmosisreplicationtimestamp"></a>`osmosisReplicationTimestamp` | `IntInf.int option` |  |
| <a name="fld-header.osmosisreplicationseqnum"></a>`osmosisReplicationSeqNum` | `IntInf.int option` |  |
| <a name="fld-header.osmosisreplicationbaseurl"></a>`osmosisReplicationBaseUrl` | `string option` |  |

### <a name="type-element"></a>`element`

```sml
datatype element =
    NodeElem of node
  | WayElem of way
  | RelationElem of relation
  | ChangesetElem of changeset
```

Sum type yielded by streaming OSM element readers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nodeelem"></a>`NodeElem` | `node` |  |
| <a name="con-wayelem"></a>`WayElem` | `way` |  |
| <a name="con-relationelem"></a>`RelationElem` | `relation` |  |
| <a name="con-changesetelem"></a>`ChangesetElem` | `changeset` |  |

### <a name="type-document"></a>`document`

```sml
type document = {
  header : header option,
  nodes : node list,
  ways : way list,
  relations : relation list,
  changesets : changeset list
}
```

Complete in-memory OSM document with optional header and collected primitives.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.header"></a>`header` | `header option` |  |
| <a name="fld-document.nodes"></a>`nodes` | `node list` |  |
| <a name="fld-document.ways"></a>`ways` | `way list` |  |
| <a name="fld-document.relations"></a>`relations` | `relation list` |  |
| <a name="fld-document.changesets"></a>`changesets` | `changeset list` |  |

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : GisLimits.limits,
  includeInfo : bool
}
```

Options controlling OSM PBF/XML parsing limits and metadata extraction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `GisLimits.limits` |  |
| <a name="fld-read_options.includeinfo"></a>`includeInfo` | `bool` |  |

### <a name="type-pbf_write_options"></a>`pbf_write_options`

```sml
type pbf_write_options = {
  compression : compression,
  useDenseNodes : bool,
  granularity : int,
  dateGranularity : int,
  blockSize : int
}
```

Options controlling `.osm.pbf` encoding, compression, and block sizing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pbf_write_options.compression"></a>`compression` | `compression` |  |
| <a name="fld-pbf_write_options.usedensenodes"></a>`useDenseNodes` | `bool` |  |
| <a name="fld-pbf_write_options.granularity"></a>`granularity` | `int` |  |
| <a name="fld-pbf_write_options.dategranularity"></a>`dateGranularity` | `int` |  |
| <a name="fld-pbf_write_options.blocksize"></a>`blockSize` | `int` |  |

### <a name="type-xml_write_options"></a>`xml_write_options`

```sml
type xml_write_options = {
  pretty : bool,
  writeXmlDecl : bool,
  generator : string
}
```

Options controlling `.osm` XML serialization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xml_write_options.pretty"></a>`pretty` | `bool` |  |
| <a name="fld-xml_write_options.writexmldecl"></a>`writeXmlDecl` | `bool` |  |
| <a name="fld-xml_write_options.generator"></a>`generator` | `string` |  |

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default reader options using [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults) and `includeInfo = true`.

**Example** `#includeInfo Osm.defaultReadOptions`

### <a name="val-defaultpbfwriteoptions"></a>`defaultPbfWriteOptions`

```sml
val defaultPbfWriteOptions : pbf_write_options
```

Default PBF writer options using [`Zlib`](#con-zlib), `DenseNodes`, and 8000-element blocks.

**Example** `#compression Osm.defaultPbfWriteOptions = Osm.Zlib`

### <a name="val-defaultxmlwriteoptions"></a>`defaultXmlWriteOptions`

```sml
val defaultXmlWriteOptions : xml_write_options
```

Default XML writer options emitting compact XML with an XML declaration.

**Example** `#writeXmlDecl Osm.defaultXmlWriteOptions`

### <a name="val-empty"></a>`empty`

```sml
val empty : document
```

Empty OSM document with no header or primitives.

**Example** `length (#nodes Osm.empty) = 0`

## Whole-document codecs

### <a name="val-decodepbf"></a>`decodePbf`

```sml
val decodePbf : Word8Vector.vector -> document
```

`decodePbf bytes` decodes an `.osm.pbf` buffer using [`defaultReadOptions`](#val-defaultreadoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

**Example** `let val n : Osm.node = {id = IntInf.fromInt 1, lat = 52.0, lon = 4.0, tags = [("name", "A")], info = NONE} val d = {header = NONE, nodes = [n], ways = [], relations = [], changesets = []} in length (#nodes (Osm.decodePbf (Osm.encodePbf d))) = 1 end`

### <a name="val-decodepbfwith"></a>`decodePbfWith`

```sml
val decodePbfWith : read_options -> Word8Vector.vector -> document
```

`decodePbfWith opts bytes` decodes an `.osm.pbf` buffer enforcing `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-encodepbf"></a>`encodePbf`

```sml
val encodePbf : document -> Word8Vector.vector
```

`encodePbf doc` encodes `doc` as `.osm.pbf` bytes using [`defaultPbfWriteOptions`](#val-defaultpbfwriteoptions).

### <a name="val-encodepbfwith"></a>`encodePbfWith`

```sml
val encodePbfWith : pbf_write_options -> document -> Word8Vector.vector
```

`encodePbfWith opts doc` encodes `doc` as `.osm.pbf` bytes according to `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on invalid coordinates or block parameters.

### <a name="val-decodexml"></a>`decodeXml`

```sml
val decodeXml : string -> document
```

`decodeXml xml` decodes an `.osm` XML 0.6 document using [`defaultReadOptions`](#val-defaultreadoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

**Example** `length (#nodes (Osm.decodeXml "<osm version=\"0.6\"><node id=\"1\" lat=\"10.0\" lon=\"20.0\"/></osm>")) = 1`

### <a name="val-decodexmlwith"></a>`decodeXmlWith`

```sml
val decodeXmlWith : read_options -> string -> document
```

`decodeXmlWith opts xml` decodes an `.osm` XML document enforcing `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-encodexml"></a>`encodeXml`

```sml
val encodeXml : document -> string
```

`encodeXml doc` serializes `doc` to `.osm` XML 0.6 text using [`defaultXmlWriteOptions`](#val-defaultxmlwriteoptions).

**Example** `String.isSubstring "<osm" (Osm.encodeXml Osm.empty)`

### <a name="val-encodexmlwith"></a>`encodeXmlWith`

```sml
val encodeXmlWith : xml_write_options -> document -> string
```

`encodeXmlWith opts doc` serializes `doc` to `.osm` XML text according to `opts`.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : format -> string -> document
```

`readFile fmt path` reads and decodes an `.osm.pbf` or `.osm` file from `path`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed input or limit overflow, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file error.

### <a name="val-readfilewith"></a>`readFileWith`

```sml
val readFileWith : format * read_options -> string -> document
```

`readFileWith (fmt, opts) path` reads and decodes `path` under explicit `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed input or limit overflow, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file error.

### <a name="val-writepbffile"></a>`writePbfFile`

```sml
val writePbfFile : pbf_write_options -> string -> document -> unit
```

`writePbfFile opts path doc` atomically writes `.osm.pbf` bytes of `doc` to `path`.

### <a name="val-writexmlfile"></a>`writeXmlFile`

```sml
val writeXmlFile : xml_write_options -> string -> document -> unit
```

`writeXmlFile opts path doc` atomically writes `.osm` XML text of `doc` to `path`.

## Bounded-memory streaming reader and writer

### <a name="type-stream_reader"></a>`stream_reader`

```sml
type stream_reader
```

Pull-based streaming reader over `.osm.pbf` or `.osm` XML sources.

### <a name="type-stream_writer"></a>`stream_writer`

```sml
type stream_writer
```

Push-based streaming writer targeting `.osm.pbf` or `.osm` XML sinks.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : {format : format, options : read_options} -> ByteSource.source -> stream_reader
```

`openReader {format, options} src` opens a streaming OSM reader over [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) `src`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openreader.format"></a>`format` | `format` |  |
| <a name="fld-openreader.options"></a>`options` | `read_options` |  |

### <a name="val-readerheader"></a>`readerHeader`

```sml
val readerHeader : stream_reader -> header option
```

`readerHeader r` returns the parsed OSM header metadata of `r`, if present.

### <a name="val-nextelement"></a>`nextElement`

```sml
val nextElement : stream_reader -> element option
```

`nextElement r` pulls the next [`element`](#type-element) from `r`, or `NONE` at EOF.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-foldelements"></a>`foldElements`

```sml
val foldElements : {format : format, options : read_options} -> ByteSource.source -> (element * 'a -> 'a) -> 'a -> 'a
```

`foldElements spec src f init` folds `f` left-to-right over every element in `src`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-foldelements.format"></a>`format` | `format` |  |
| <a name="fld-foldelements.options"></a>`options` | `read_options` |  |

### <a name="val-appelements"></a>`appElements`

```sml
val appElements : {format : format, options : read_options} -> ByteSource.source -> (element -> unit) -> unit
```

`appElements spec src f` applies `f` to every element in `src`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-appelements.format"></a>`format` | `format` |  |
| <a name="fld-appelements.options"></a>`options` | `read_options` |  |

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : stream_reader -> unit
```

`closeReader r` marks `r` closed and releases buffered state (idempotent).

### <a name="val-openpbfwriter"></a>`openPbfWriter`

```sml
val openPbfWriter : pbf_write_options -> header option -> ByteSink.sink -> stream_writer
```

`openPbfWriter opts hdrOpt sink` opens a streaming `.osm.pbf` writer targeting `sink`.

### <a name="val-openxmlwriter"></a>`openXmlWriter`

```sml
val openXmlWriter : xml_write_options -> header option -> ByteSink.sink -> stream_writer
```

`openXmlWriter opts hdrOpt sink` opens a streaming `.osm` XML writer targeting `sink`.

### <a name="val-writeelement"></a>`writeElement`

```sml
val writeElement : stream_writer * element -> unit
```

`writeElement (w, elem)` encodes and writes `elem` to `w`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) if `w` is closed or `elem` is invalid.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : stream_writer -> unit
```

`closeWriter w` flushes any buffered block/closing tag and seals `w` without closing `sink`.

## Geometry assembly

### <a name="val-waytolinestring"></a>`wayToLineString`

```sml
val wayToLineString : (IntInf.int -> (real * real) option) -> way -> GeoGeom.t option
```

`wayToLineString lookupNode way` resolves `way` node IDs into a WGS 84 [`GeoGeom.LineString`](../../gis/sig/GEO_GEOM.md#con-linestring).

### <a name="val-waytopolygon"></a>`wayToPolygon`

```sml
val wayToPolygon : (IntInf.int -> (real * real) option) -> way -> GeoGeom.t option
```

`wayToPolygon lookupNode way` resolves a closed `way` into a WGS 84 [`GeoGeom.Polygon`](../../gis/sig/GEO_GEOM.md#con-polygon).

### <a name="val-relationtomultipolygon"></a>`relationToMultiPolygon`

```sml
val relationToMultiPolygon :
  (IntInf.int -> (real * real) option) * (IntInf.int -> way option) -> relation -> GeoGeom.t option
```

`relationToMultiPolygon (lookupNode, lookupWay) rel` stitches outer and inner rings into a WGS 84 polygon or multipolygon.

### <a name="val-assemblefeatures"></a>`assembleFeatures`

```sml
val assembleFeatures : document -> GeoGeom.feature list
```

`assembleFeatures doc` resolves tagged nodes, ways, and multipolygon relations in `doc` into `GeoGeom.feature list`.

**Example** `let val n : Osm.node = {id = IntInf.fromInt 7, lat = 51.5, lon = ~0.1, tags = [("amenity", "cafe")], info = NONE} in length (Osm.assembleFeatures {header = NONE, nodes = [n], ways = [], relations = [], changesets = []}) = 1 end`

## See also

`GEO_GEOM`, [`GPX`](../sig/GPX.md), `GIS_LIMITS`

---

<sub>Generated by runedoc from lib/gis/io/osm\_sig.sml; do not edit.</sub>
