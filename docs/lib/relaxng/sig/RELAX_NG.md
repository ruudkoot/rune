# signature RELAX_NG

[RELAX NG](../README.md) &rsaquo; XML and Web &rsaquo; **RELAX_NG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/relaxng/relax\_ng\_sig.sml](../../../../lib/relaxng/relax_ng_sig.sml) |

## Synopsis

```sml
signature RELAX_NG
structure RelaxNg :> RELAX_NG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RelaxNg`](../str/RelaxNg.md) | Primary ISO/IEC 19757-2 RELAX NG facade compiling XML (.rng) and Compact (.rnc) schemas and running hash-consed memoized Brzozowski derivative validation (docs/plans/lib/relaxng.md, M4). | [lib/relaxng/relax\_ng.sml](../../../../lib/relaxng/relax_ng.sml) |

Primary ISO/IEC 19757-2 RELAX NG facade: compiling XML (`.rng`) and Compact
Syntax (`.rnc`) schemas, full section 4 simplification and section 7 static
restriction checking, OASIS DTD Compatibility 1.0, and hash-consed memoized
Brzozowski derivative validation over documents, streams, and XDM trees.

## Contents

[Schema Compilation](#schema-compilation) &middot;
[Instance Validation](#instance-validation)

## Interface

<pre>
signature RELAX_NG =
sig
  type <a href="#type-schema">schema</a>
  exception <a href="#exn-schemaerror">SchemaError</a> of {
    <a href="#fld-schemaerror.code">code</a> : string,
    <a href="#fld-schemaerror.message">message</a> : string,
    <a href="#fld-schemaerror.span">span</a> : XmlPos.span option
  }
  type <a href="#type-validation_error">validation_error</a> = {
    <a href="#fld-validation_error.code">code</a> : string,
    <a href="#fld-validation_error.message">message</a> : string,
    <a href="#fld-validation_error.expected">expected</a> : string list,
    <a href="#fld-validation_error.span">span</a> : XmlPos.span option,
    <a href="#fld-validation_error.path">path</a> : string
  }
  type <a href="#type-validation_result">validation_result</a> = {
    <a href="#fld-validation_result.valid">valid</a> : bool,
    <a href="#fld-validation_result.errors">errors</a> : validation_error list,
    <a href="#fld-validation_result.warnings">warnings</a> : validation_error list,
    <a href="#fld-validation_result.augmented">augmented</a> : Xml.document option
  }
  val <a href="#val-compileast">compileAst</a> : RngConfig.config -&gt; RngAst.schema_doc -&gt; schema
  val <a href="#val-compilexmldocument">compileXmlDocument</a> : RngConfig.config -&gt; Xml.document -&gt; schema
  val <a href="#val-compilexmlstring">compileXmlString</a> : RngConfig.config -&gt; string -&gt; schema
  val <a href="#val-compilecompactstring">compileCompactString</a> : RngConfig.config -&gt; string -&gt; schema
  val <a href="#val-compilefile">compileFile</a> : RngConfig.config -&gt; string -&gt; schema
  val <a href="#val-simplifiedxml">simplifiedXml</a> : schema -&gt; Xml.document
  val <a href="#val-formaterror">formatError</a> : validation_error -&gt; string
  val <a href="#val-validatedocument">validateDocument</a> : schema -&gt; Xml.document -&gt; validation_result
  val <a href="#val-validatestring">validateString</a> : schema -&gt; string -&gt; validation_result
  val <a href="#val-validatebytes">validateBytes</a> : schema -&gt; Word8Vector.vector -&gt; validation_result
  val <a href="#val-validatefile">validateFile</a> : schema -&gt; string -&gt; validation_result
  val <a href="#val-validatestream">validateStream</a> : schema -&gt; XmlStream.reader -&gt; validation_result
  val <a href="#val-validatexdmnode">validateXdmNode</a> : schema -&gt; Xdm.node -&gt; validation_result
end
</pre>

### <a name="type-schema"></a>`schema`

```sml
type schema
```

A compiled, immutable, hash-consed RELAX NG schema ready for repeated validation.

### <a name="exn-schemaerror"></a>`SchemaError`

```sml
exception SchemaError of {
  code : string,
  message : string,
  span : XmlPos.span option
}
```

Structured schema-compilation error (syntax, section 4 simplification,
section 7 restrictions, or DTD compatibility).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schemaerror.code"></a>`code` | `string` |  |
| <a name="fld-schemaerror.message"></a>`message` | `string` |  |
| <a name="fld-schemaerror.span"></a>`span` | `XmlPos.span option` |  |

### <a name="type-validation_error"></a>`validation_error`

```sml
type validation_error = {
  code : string,
  message : string,
  expected : string list,
  span : XmlPos.span option,
  path : string
}
```

One structured validation error with machine code, message, expected names,
optional source span, and element path.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validation_error.code"></a>`code` | `string` |  |
| <a name="fld-validation_error.message"></a>`message` | `string` |  |
| <a name="fld-validation_error.expected"></a>`expected` | `string list` |  |
| <a name="fld-validation_error.span"></a>`span` | `XmlPos.span option` |  |
| <a name="fld-validation_error.path"></a>`path` | `string` |  |

### <a name="type-validation_result"></a>`validation_result`

```sml
type validation_result = {
  valid : bool,
  errors : validation_error list,
  warnings : validation_error list,
  augmented : Xml.document option
}
```

Outcome of validating an XML document, stream, or XDM node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validation_result.valid"></a>`valid` | `bool` |  |
| <a name="fld-validation_result.errors"></a>`errors` | `validation_error list` |  |
| <a name="fld-validation_result.warnings"></a>`warnings` | `validation_error list` |  |
| <a name="fld-validation_result.augmented"></a>`augmented` | `Xml.document option` |  |

## Schema Compilation

### <a name="val-compileast"></a>`compileAst`

```sml
val compileAst : RngConfig.config -> RngAst.schema_doc -> schema
```

`compileAst cfg doc` simplifies, checks section 7 restrictions (and DTD
Compatibility when enabled on `cfg`), and compiles `doc`.

**Raises** [`SchemaError`](#exn-schemaerror) if the schema is invalid.

### <a name="val-compilexmldocument"></a>`compileXmlDocument`

```sml
val compileXmlDocument : RngConfig.config -> Xml.document -> schema
```

`compileXmlDocument cfg doc` compiles a RELAX NG XML syntax [`Xml.document`](../../xml/sig/XML.md#type-document).

**Example** `let val s = compileXmlDocument RngConfig.default (Xml.parse "<element name=\"a\" xmlns=\"http://relaxng.org/ns/structure/1.0\"><empty/></element>") in #valid (validateString s "<a/>") end`

### <a name="val-compilexmlstring"></a>`compileXmlString`

```sml
val compileXmlString : RngConfig.config -> string -> schema
```

`compileXmlString cfg s` parses and compiles a UTF-8 RELAX NG `.rng` string.

**Example** `let val s = compileXmlString RngConfig.default "<element name=\"ok\" xmlns=\"http://relaxng.org/ns/structure/1.0\"><text/></element>" in #valid (validateString s "<ok>yes</ok>") end`

### <a name="val-compilecompactstring"></a>`compileCompactString`

```sml
val compileCompactString : RngConfig.config -> string -> schema
```

`compileCompactString cfg s` parses and compiles a Compact Syntax `.rnc` string.

**Example** `let val s = compileCompactString RngConfig.default "element n { xsd:integer }" in #valid (validateString s "<n>42</n>") andalso not (#valid (validateString s "<n>abc</n>")) end`

### <a name="val-compilefile"></a>`compileFile`

```sml
val compileFile : RngConfig.config -> string -> schema
```

`compileFile cfg path` reads, auto-detects (`.rnc` vs `.rng`), and compiles
the schema file at `path`.

### <a name="val-simplifiedxml"></a>`simplifiedXml`

```sml
val simplifiedXml : schema -> Xml.document
```

`simplifiedXml schema` returns the canonical ISO/IEC 19757-2 section 4.22
simplified normal form of `schema` as an [`Xml.document`](../../xml/sig/XML.md#type-document).

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : validation_error -> string
```

`formatError err` renders a human-readable single-line diagnostic for `err`.

## Instance Validation

### <a name="val-validatedocument"></a>`validateDocument`

```sml
val validateDocument : schema -> Xml.document -> validation_result
```

`validateDocument schema doc` validates [`Xml.document`](../../xml/sig/XML.md#type-document) `doc`, populating
`#augmented` when `RngConfig.withApplyDefaultValues true` was configured.

### <a name="val-validatestring"></a>`validateString`

```sml
val validateString : schema -> string -> validation_result
```

`validateString schema s` streams and validates UTF-8 XML string `s` with
exact source spans.

### <a name="val-validatebytes"></a>`validateBytes`

```sml
val validateBytes : schema -> Word8Vector.vector -> validation_result
```

`validateBytes schema bv` streams and validates raw XML bytes `bv` with
XML Appendix F encoding autodetection.

### <a name="val-validatefile"></a>`validateFile`

```sml
val validateFile : schema -> string -> validation_result
```

`validateFile schema path` opens and streams the XML file at `path` in
O(depth) memory.

### <a name="val-validatestream"></a>`validateStream`

```sml
val validateStream : schema -> XmlStream.reader -> validation_result
```

`validateStream schema reader` performs single-pass O(depth)-memory
validation directly over [`XmlStream.reader`](../../xml/sig/XML_STREAM.md#type-reader).

### <a name="val-validatexdmnode"></a>`validateXdmNode`

```sml
val validateXdmNode : schema -> Xdm.node -> validation_result
```

`validateXdmNode schema node` validates an [`Xdm.node`](../../xdm/sig/XDM.md#type-node) document or element.

---

<sub>Generated by runedoc from lib/relaxng/relax\_ng\_sig.sml; do not edit.</sub>
