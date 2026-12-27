# signature ODF_META

[OpenDocument Format Packaging](../README.md) &rsaquo; Data formats &rsaquo; **ODF_META**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/odf/package/odf\_meta\_sig.sml](../../../../lib/odf/package/odf_meta_sig.sml) |

## Synopsis

```sml
signature ODF_META
structure OdfMeta :> ODF_META
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OdfMeta`](../str/OdfMeta.md) | ODF Part 3 section 4 Metadata (meta.xml) and Part 2 section 3.6 manifest.rdf codecs (docs/plans/lib/odf.md, M2). | [lib/odf/package/odf\_meta.sml](../../../../lib/odf/package/odf_meta.sml) |

ODF Part 3 section 4 Metadata (meta.xml), settings.xml config helpers,
and Part 2 section 3.6 manifest.rdf / RDFa metadata codecs.

## Interface

<pre>
signature ODF_META =
sig
  datatype <a href="#type-user_value">user_value</a> =
      <a href="#con-userstring">UserString</a> of string
    | <a href="#con-userfloat">UserFloat</a> of real
    | <a href="#con-userdate">UserDate</a> of DateTime.instant
    | <a href="#con-usertime">UserTime</a> of DateTime.duration
    | <a href="#con-userbool">UserBool</a> of bool
  type <a href="#type-user_defined">user_defined</a> = {<a href="#fld-user_defined.name">name</a> : string, <a href="#fld-user_defined.value">value</a> : user_value}
  type <a href="#type-statistics">statistics</a> = {
    <a href="#fld-statistics.tablecount">tableCount</a> : int option,
    <a href="#fld-statistics.imagecount">imageCount</a> : int option,
    <a href="#fld-statistics.objectcount">objectCount</a> : int option,
    <a href="#fld-statistics.pagecount">pageCount</a> : int option,
    <a href="#fld-statistics.paragraphcount">paragraphCount</a> : int option,
    <a href="#fld-statistics.wordcount">wordCount</a> : int option,
    <a href="#fld-statistics.charactercount">characterCount</a> : int option,
    <a href="#fld-statistics.cellcount">cellCount</a> : int option
  }
  type <a href="#type-metadata">metadata</a> = {
    <a href="#fld-metadata.generator">generator</a> : string option,
    <a href="#fld-metadata.title">title</a> : string option,
    <a href="#fld-metadata.description">description</a> : string option,
    <a href="#fld-metadata.subject">subject</a> : string option,
    <a href="#fld-metadata.keywords">keywords</a> : string list,
    <a href="#fld-metadata.initialcreator">initialCreator</a> : string option,
    <a href="#fld-metadata.creator">creator</a> : string option,
    <a href="#fld-metadata.printedby">printedBy</a> : string option,
    <a href="#fld-metadata.creationdate">creationDate</a> : DateTime.instant option,
    <a href="#fld-metadata.date">date</a> : DateTime.instant option,
    <a href="#fld-metadata.printdate">printDate</a> : DateTime.instant option,
    <a href="#fld-metadata.language">language</a> : string option,
    <a href="#fld-metadata.editingcycles">editingCycles</a> : int option,
    <a href="#fld-metadata.editingduration">editingDuration</a> : DateTime.duration option,
    <a href="#fld-metadata.templatehref">templateHref</a> : string option,
    <a href="#fld-metadata.statistics">statistics</a> : statistics option,
    <a href="#fld-metadata.userdefined">userDefined</a> : user_defined list
  }
  val <a href="#val-emptymeta">emptyMeta</a> : metadata
  val <a href="#val-parsemeta">parseMeta</a> : Xml.document -&gt; metadata
  val <a href="#val-parsemetaelement">parseMetaElement</a> : Xml.element -&gt; metadata
  val <a href="#val-writemeta">writeMeta</a> : OdfNs.odf_version -&gt; metadata -&gt; Xml.document
  val <a href="#val-buildmetaelement">buildMetaElement</a> : metadata -&gt; Xml.element
  type <a href="#type-rdf_part">rdf_part</a> = {
    <a href="#fld-rdf_part.path">path</a> : string,
    <a href="#fld-rdf_part.rdftype">rdfType</a> : string,
    <a href="#fld-rdf_part.about">about</a> : string option
  }
  val <a href="#val-parsemanifestrdf">parseManifestRdf</a> : Xml.document -&gt; rdf_part list
  val <a href="#val-writemanifestrdf">writeManifestRdf</a> : rdf_part list -&gt; Xml.document
  val <a href="#val-parserdfmetadata">parseRdfMetadata</a> : Xml.document -&gt; RdfGraph.graph
  val <a href="#val-writerdfmetadata">writeRdfMetadata</a> : RdfGraph.graph -&gt; Xml.document
  val <a href="#val-extractrdfa">extractRdfa</a> : {<a href="#fld-extractrdfa.baseiri">baseIri</a> : string} -&gt; Xml.document -&gt; RdfGraph.graph
end
</pre>

### <a name="type-user_value"></a>`user_value`

```sml
datatype user_value =
    UserString of string
  | UserFloat of real
  | UserDate of DateTime.instant
  | UserTime of DateTime.duration
  | UserBool of bool
```

Typed value of a `<meta:user-defined>` property.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-userstring"></a>`UserString` | `string` |  |
| <a name="con-userfloat"></a>`UserFloat` | `real` |  |
| <a name="con-userdate"></a>`UserDate` | `DateTime.instant` |  |
| <a name="con-usertime"></a>`UserTime` | `DateTime.duration` |  |
| <a name="con-userbool"></a>`UserBool` | `bool` |  |

### <a name="type-user_defined"></a>`user_defined`

```sml
type user_defined = {name : string, value : user_value}
```

One user-defined custom metadata property.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-user_defined.name"></a>`name` | `string` |  |
| <a name="fld-user_defined.value"></a>`value` | `user_value` |  |

### <a name="type-statistics"></a>`statistics`

```sml
type statistics = {
  tableCount : int option,
  imageCount : int option,
  objectCount : int option,
  pageCount : int option,
  paragraphCount : int option,
  wordCount : int option,
  characterCount : int option,
  cellCount : int option
}
```

`<meta:document-statistic>` counts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-statistics.tablecount"></a>`tableCount` | `int option` |  |
| <a name="fld-statistics.imagecount"></a>`imageCount` | `int option` |  |
| <a name="fld-statistics.objectcount"></a>`objectCount` | `int option` |  |
| <a name="fld-statistics.pagecount"></a>`pageCount` | `int option` |  |
| <a name="fld-statistics.paragraphcount"></a>`paragraphCount` | `int option` |  |
| <a name="fld-statistics.wordcount"></a>`wordCount` | `int option` |  |
| <a name="fld-statistics.charactercount"></a>`characterCount` | `int option` |  |
| <a name="fld-statistics.cellcount"></a>`cellCount` | `int option` |  |

### <a name="type-metadata"></a>`metadata`

```sml
type metadata = {
  generator : string option,
  title : string option,
  description : string option,
  subject : string option,
  keywords : string list,
  initialCreator : string option,
  creator : string option,
  printedBy : string option,
  creationDate : DateTime.instant option,
  date : DateTime.instant option,
  printDate : DateTime.instant option,
  language : string option,
  editingCycles : int option,
  editingDuration : DateTime.duration option,
  templateHref : string option,
  statistics : statistics option,
  userDefined : user_defined list
}
```

Parsed meta.xml document metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata.generator"></a>`generator` | `string option` |  |
| <a name="fld-metadata.title"></a>`title` | `string option` |  |
| <a name="fld-metadata.description"></a>`description` | `string option` |  |
| <a name="fld-metadata.subject"></a>`subject` | `string option` |  |
| <a name="fld-metadata.keywords"></a>`keywords` | `string list` |  |
| <a name="fld-metadata.initialcreator"></a>`initialCreator` | `string option` |  |
| <a name="fld-metadata.creator"></a>`creator` | `string option` |  |
| <a name="fld-metadata.printedby"></a>`printedBy` | `string option` |  |
| <a name="fld-metadata.creationdate"></a>`creationDate` | `DateTime.instant option` |  |
| <a name="fld-metadata.date"></a>`date` | `DateTime.instant option` |  |
| <a name="fld-metadata.printdate"></a>`printDate` | `DateTime.instant option` |  |
| <a name="fld-metadata.language"></a>`language` | `string option` |  |
| <a name="fld-metadata.editingcycles"></a>`editingCycles` | `int option` |  |
| <a name="fld-metadata.editingduration"></a>`editingDuration` | `DateTime.duration option` |  |
| <a name="fld-metadata.templatehref"></a>`templateHref` | `string option` |  |
| <a name="fld-metadata.statistics"></a>`statistics` | `statistics option` |  |
| <a name="fld-metadata.userdefined"></a>`userDefined` | `user_defined list` |  |

### <a name="val-emptymeta"></a>`emptyMeta`

```sml
val emptyMeta : metadata
```

Empty metadata record with all optional fields set to `NONE` / `[]`.

**Example** `not (isSome (#title emptyMeta)) andalso null (#keywords emptyMeta)`

### <a name="val-parsemeta"></a>`parseMeta`

```sml
val parseMeta : Xml.document -> metadata
```

`parseMeta doc` parses an ODF meta.xml document (or `<office:meta>` inside Flat ODF).

### <a name="val-parsemetaelement"></a>`parseMetaElement`

```sml
val parseMetaElement : Xml.element -> metadata
```

`parseMetaElement el` parses an `<office:meta>` element directly.

### <a name="val-writemeta"></a>`writeMeta`

```sml
val writeMeta : OdfNs.odf_version -> metadata -> Xml.document
```

`writeMeta ver m` builds a canonical `<office:document-meta>` XML document for version `ver`.

### <a name="val-buildmetaelement"></a>`buildMetaElement`

```sml
val buildMetaElement : metadata -> Xml.element
```

`buildMetaElement m` builds an `<office:meta>` element for embedding inside meta.xml or Flat ODF.

### <a name="type-rdf_part"></a>`rdf_part`

```sml
type rdf_part = {
  path : string,
  rdfType : string,
  about : string option
}
```

One RDF metadata file entry in manifest.rdf.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rdf_part.path"></a>`path` | `string` |  |
| <a name="fld-rdf_part.rdftype"></a>`rdfType` | `string` |  |
| <a name="fld-rdf_part.about"></a>`about` | `string option` |  |

### <a name="val-parsemanifestrdf"></a>`parseManifestRdf`

```sml
val parseManifestRdf : Xml.document -> rdf_part list
```

`parseManifestRdf doc` parses an ODF Part 2 manifest.rdf RDF/XML metadata manifest via `lib/rdf`.

### <a name="val-writemanifestrdf"></a>`writeManifestRdf`

```sml
val writeManifestRdf : rdf_part list -> Xml.document
```

`writeManifestRdf parts` builds a compliant ODF manifest.rdf RDF/XML document.

### <a name="val-parserdfmetadata"></a>`parseRdfMetadata`

```sml
val parseRdfMetadata : Xml.document -> RdfGraph.graph
```

`parseRdfMetadata doc` parses an ODF RDF/XML metadata file into an [`RdfGraph.graph`](../../rdf/sig/RDF_GRAPH.md#type-graph).

### <a name="val-writerdfmetadata"></a>`writeRdfMetadata`

```sml
val writeRdfMetadata : RdfGraph.graph -> Xml.document
```

`writeRdfMetadata g` serializes an [`RdfGraph.graph`](../../rdf/sig/RDF_GRAPH.md#type-graph) as an ODF RDF/XML [`Xml.document`](../../xml/sig/XML.md#type-document).

### <a name="val-extractrdfa"></a>`extractRdfa`

```sml
val extractRdfa : {baseIri : string} -> Xml.document -> RdfGraph.graph
```

`extractRdfa {baseIri} doc` extracts ODF 1.2/1.3/1.4 inline RDFa metadata (`xhtml:about`, `xhtml:property`, etc.) from `doc`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractrdfa.baseiri"></a>`baseIri` | `string` |  |

---

<sub>Generated by runedoc from lib/odf/package/odf\_meta\_sig.sml; do not edit.</sub>
