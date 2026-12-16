# signature RDF_XML

[Resource Description Framework](../README.md) &rsaquo; XML and Web &rsaquo; **RDF_XML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/rdf/rdf\_xml\_sig.sml](../../../../lib/rdf/rdf_xml_sig.sml) |

## Synopsis

```sml
signature RDF_XML
structure RdfXml :> RDF_XML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RdfXml`](../str/RdfXml.md) | W3C RDF/XML 1.1 &amp; 1.2 parser and serializer over lib/xml (docs/plans/lib/rdf.md, M6). | [lib/rdf/rdf\_xml.sml](../../../../lib/rdf/rdf_xml.sml) |

W3C RDF/XML 1.1 and RDF 1.2 (`application/rdf+xml`) parser and striped
serializer built over `lib/xml` ([`Xml`](../../xml/str/Xml.md), [`XmlBuild`](../../xml/str/XmlBuild.md), [`Xml.canonicalNodes`](../../xml/sig/XML.md#val-canonicalnodes)
Exclusive C14N 1.0 for `rdf:XMLLiteral`, [`XmlName.isNCName`](../../xml/sig/XML_NAME.md#val-isncname)).

## Interface

<pre>
signature RDF_XML =
sig
  type <a href="#type-parse_options">parse_options</a> = {
    <a href="#fld-parse_options.baseiri">baseIri</a> : string option,
    <a href="#fld-parse_options.profile">profile</a> : RdfTerm.profile,
    <a href="#fld-parse_options.limits">limits</a> : RdfLimits.limits
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.baseiri">baseIri</a> : string option,
    <a href="#fld-write_options.prefixes">prefixes</a> : (string * string) list
  }
  val <a href="#val-defaultparseoptions">defaultParseOptions</a> : parse_options
  val <a href="#val-rdf11parseoptions">rdf11ParseOptions</a> : parse_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-parsexml">parseXml</a> : parse_options -&gt; Xml.document -&gt; RdfGraph.graph
  val <a href="#val-parse">parse</a> : parse_options -&gt; string -&gt; RdfGraph.graph
  val <a href="#val-toxml">toXml</a> : write_options -&gt; RdfGraph.graph -&gt; Xml.document
  val <a href="#val-tostring">toString</a> : write_options -&gt; RdfGraph.graph -&gt; string
  val <a href="#val-toprettystring">toPrettyString</a> : write_options -&gt; int -&gt; RdfGraph.graph -&gt; string
end
</pre>

### <a name="type-parse_options"></a>`parse_options`

```sml
type parse_options = {
  baseIri : string option,
  profile : RdfTerm.profile,
  limits : RdfLimits.limits
}
```

Options controlling RDF/XML parsing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse_options.baseiri"></a>`baseIri` | `string option` |  |
| <a name="fld-parse_options.profile"></a>`profile` | `RdfTerm.profile` |  |
| <a name="fld-parse_options.limits"></a>`limits` | `RdfLimits.limits` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  baseIri : string option,
  prefixes : (string * string) list
}
```

Options controlling RDF/XML serialization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.baseiri"></a>`baseIri` | `string option` |  |
| <a name="fld-write_options.prefixes"></a>`prefixes` | `(string * string) list` |  |

### <a name="val-defaultparseoptions"></a>`defaultParseOptions`

```sml
val defaultParseOptions : parse_options
```

Default parse options (`baseIri = NONE`, [`RdfTerm.Rdf1_2`](../sig/RDF_TERM.md#con-rdf1_2), [`RdfLimits.defaults`](../sig/RDF_LIMITS.md#val-defaults)).

### <a name="val-rdf11parseoptions"></a>`rdf11ParseOptions`

```sml
val rdf11ParseOptions : parse_options
```

Strict RDF 1.1 parse options.

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default write options (`baseIri = NONE`, [`RdfVocab.standardPrefixes`](../sig/RDF_VOCAB.md#val-standardprefixes)).

### <a name="val-parsexml"></a>`parseXml`

```sml
val parseXml : parse_options -> Xml.document -> RdfGraph.graph
```

`parseXml opts doc` parses an [`Xml.document`](../../xml/sig/XML.md#type-document) as W3C RDF/XML into an [`RdfGraph.graph`](../sig/RDF_GRAPH.md#type-graph).

### <a name="val-parse"></a>`parse`

```sml
val parse : parse_options -> string -> RdfGraph.graph
```

`parse opts s` parses an RDF/XML string `s` into an [`RdfGraph.graph`](../sig/RDF_GRAPH.md#type-graph).

### <a name="val-toxml"></a>`toXml`

```sml
val toXml : write_options -> RdfGraph.graph -> Xml.document
```

`toXml opts g` serializes `g` into a striped `<rdf:RDF>` [`Xml.document`](../../xml/sig/XML.md#type-document).

### <a name="val-tostring"></a>`toString`

```sml
val toString : write_options -> RdfGraph.graph -> string
```

`toString opts g` serializes `g` as a lossless RDF/XML string.

### <a name="val-toprettystring"></a>`toPrettyString`

```sml
val toPrettyString : write_options -> int -> RdfGraph.graph -> string
```

`toPrettyString opts width g` formats `g` as pretty-printed RDF/XML.

## See also

[`RDF_TERM`](../sig/RDF_TERM.md), [`RDF_GRAPH`](../sig/RDF_GRAPH.md), `XML`, [`RDF_RDFA`](../sig/RDF_RDFA.md)

---

<sub>Generated by runedoc from lib/rdf/rdf\_xml\_sig.sml; do not edit.</sub>
