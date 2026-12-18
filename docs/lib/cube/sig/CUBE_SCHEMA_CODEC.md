# signature CUBE_SCHEMA_CODEC

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CUBE_SCHEMA_CODEC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/cube/cube\_schema\_codec\_sig.sml](../../../../lib/cube/cube_schema_codec_sig.sml) |

## Synopsis

```sml
signature CUBE_SCHEMA_CODEC
structure CubeSchemaCodec :> CUBE_SCHEMA_CODEC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CubeSchemaCodec`](../str/CubeSchemaCodec.md) | Demand-loaded Mondrian 3/4 XML (`lib/xml`) and JSON (`lib/json`) schema parsers and emitters for [`CubeSchema.catalog_def`](../sig/CUBE_SCHEMA.md#type-catalog_def) and [`CubeSchema.cube_def`](../sig/CUBE_SCHEMA.md#type-cube_def). | [lib/cube/cube\_schema\_codec.sml](../../../../lib/cube/cube_schema_codec.sml) |

Demand-loaded Mondrian 3/4 XML (`lib/xml`) and JSON (`lib/json`) schema
parsers and emitters for [`CubeSchema.catalog_def`](../sig/CUBE_SCHEMA.md#type-catalog_def) and [`CubeSchema.cube_def`](../sig/CUBE_SCHEMA.md#type-cube_def).

## Contents

[Mondrian XML Schema (\`lib/xml\`)](#mondrian-xml-schema-libxml) &middot;
[JSON Schema (\`lib/json\`)](#json-schema-libjson)

## Interface

<pre>
signature CUBE_SCHEMA_CODEC =
sig
  exception <a href="#exn-codecerror">CodecError</a> of string
  val <a href="#val-frommondrianxml">fromMondrianXml</a> : string -&gt; CubeSchema.catalog_def
  val <a href="#val-frommondrianxmlwith">fromMondrianXmlWith</a> : CubeVal.limits -&gt; string -&gt; CubeSchema.catalog_def
  val <a href="#val-frommondriandoc">fromMondrianDoc</a> : Xml.document -&gt; CubeSchema.catalog_def
  val <a href="#val-tomondriandoc">toMondrianDoc</a> : CubeSchema.catalog_def -&gt; Xml.document
  val <a href="#val-tomondrianxml">toMondrianXml</a> : CubeSchema.catalog_def -&gt; string
  val <a href="#val-fromjson">fromJson</a> : Json.value -&gt; CubeSchema.catalog_def
  val <a href="#val-fromjsonstring">fromJsonString</a> : string -&gt; CubeSchema.catalog_def
  val <a href="#val-fromjsonstringwith">fromJsonStringWith</a> : CubeVal.limits -&gt; string -&gt; CubeSchema.catalog_def
  val <a href="#val-tojson">toJson</a> : CubeSchema.catalog_def -&gt; Json.value
  val <a href="#val-tojsonstring">toJsonString</a> : CubeSchema.catalog_def -&gt; string
end
</pre>

### <a name="exn-codecerror"></a>`CodecError`

```sml
exception CodecError of string
```

Raised on invalid Mondrian XML or JSON schema structure or exceeded limits.

## Mondrian XML Schema (\`lib/xml\`)

### <a name="val-frommondrianxml"></a>`fromMondrianXml`

```sml
val fromMondrianXml : string -> CubeSchema.catalog_def
```

`fromMondrianXml xml` parses a Mondrian 3/4 XML `<Schema>` string into a [`CubeSchema.catalog_def`](../sig/CUBE_SCHEMA.md#type-catalog_def) under [`CubeVal.defaultLimits`](../sig/CUBE_VAL.md#val-defaultlimits).

**Raises** [`CodecError`](#exn-codecerror) on malformed XML or invalid schema attributes.

### <a name="val-frommondrianxmlwith"></a>`fromMondrianXmlWith`

```sml
val fromMondrianXmlWith : CubeVal.limits -> string -> CubeSchema.catalog_def
```

`fromMondrianXmlWith limits xml` parses a Mondrian XML `<Schema>` string enforcing `limits`.

### <a name="val-frommondriandoc"></a>`fromMondrianDoc`

```sml
val fromMondrianDoc : Xml.document -> CubeSchema.catalog_def
```

`fromMondrianDoc doc` converts a parsed [`Xml.document`](../../xml/sig/XML.md#type-document) into a [`CubeSchema.catalog_def`](../sig/CUBE_SCHEMA.md#type-catalog_def).

### <a name="val-tomondriandoc"></a>`toMondrianDoc`

```sml
val toMondrianDoc : CubeSchema.catalog_def -> Xml.document
```

`toMondrianDoc cat` emits `cat` as a standards-compatible Mondrian XML [`Xml.document`](../../xml/sig/XML.md#type-document).

### <a name="val-tomondrianxml"></a>`toMondrianXml`

```sml
val toMondrianXml : CubeSchema.catalog_def -> string
```

`toMondrianXml cat` serializes `cat` as a UTF-8 Mondrian XML `<Schema>` string.

## JSON Schema (\`lib/json\`)

### <a name="val-fromjson"></a>`fromJson`

```sml
val fromJson : Json.value -> CubeSchema.catalog_def
```

`fromJson v` decodes [`CubeSchema.catalog_def`](../sig/CUBE_SCHEMA.md#type-catalog_def) from [`Json.value`](../../json/sig/JSON.md#type-value) `v`.

**Raises** [`CodecError`](#exn-codecerror) on missing or mistyped JSON fields.

### <a name="val-fromjsonstring"></a>`fromJsonString`

```sml
val fromJsonString : string -> CubeSchema.catalog_def
```

`fromJsonString s` parses JSON text `s` into [`CubeSchema.catalog_def`](../sig/CUBE_SCHEMA.md#type-catalog_def) under [`CubeVal.defaultLimits`](../sig/CUBE_VAL.md#val-defaultlimits).

### <a name="val-fromjsonstringwith"></a>`fromJsonStringWith`

```sml
val fromJsonStringWith : CubeVal.limits -> string -> CubeSchema.catalog_def
```

`fromJsonStringWith limits s` parses JSON text `s` enforcing `limits`.

### <a name="val-tojson"></a>`toJson`

```sml
val toJson : CubeSchema.catalog_def -> Json.value
```

`toJson cat` encodes `cat` as a structured [`Json.value`](../../json/sig/JSON.md#type-value).

### <a name="val-tojsonstring"></a>`toJsonString`

```sml
val toJsonString : CubeSchema.catalog_def -> string
```

`toJsonString cat` serializes `cat` as indented RFC 8259 JSON text.

---

<sub>Generated by runedoc from lib/cube/cube\_schema\_codec\_sig.sml; do not edit.</sub>
