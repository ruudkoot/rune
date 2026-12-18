# signature MATHML_XML

[Mathematical Markup Language](../README.md) &rsaquo; XML and Web &rsaquo; **MATHML_XML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/mathml/mathml\_xml\_sig.sml](../../../../lib/mathml/mathml_xml_sig.sml) |

## Synopsis

```sml
signature MATHML_XML
structure MathmlXml :> MATHML_XML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathmlXml`](../str/MathmlXml.md) | MathmlXml: W3C MathML 3.0 / Core / 4.0 XML parser, serializer, section 2.1.7 whitespace normalizer, \<mfenced\> expander, and parallel-markup id/xref navigator built on lib/xml and lib/entities (docs/plans/lib/mathml.md, M3). | [lib/mathml/mathml\_xml.sml](../../../../lib/mathml/mathml_xml.sml) |

W3C MathML 3.0, MathML Core, and MathML 4.0 XML parser, serializer,
whitespace normalizer, `<mfenced>` expander, and parallel-markup `id`/`xref`
navigator built over `lib/xml` and `lib/entities`.

## Interface

<pre>
signature MATHML_XML =
sig
  datatype <a href="#type-ns_mode">ns_mode</a> =
      <a href="#con-defaultnamespace">DefaultNamespace</a>
    | <a href="#con-prefixednamespace">PrefixedNamespace</a> of string
    | <a href="#con-nonamespace">NoNamespace</a>
  type <a href="#type-parse_options">parse_options</a> = {
    <a href="#fld-parse_options.limits">limits</a> : MathmlLimits.limits,
    <a href="#fld-parse_options.htmlentities">htmlEntities</a> : bool,
    <a href="#fld-parse_options.normalizewhitespace">normalizeWhitespace</a> : bool
  }
  val <a href="#val-defaultparseoptions">defaultParseOptions</a> : parse_options
  val <a href="#val-htmlparseoptions">htmlParseOptions</a> : parse_options
  val <a href="#val-parsewith">parseWith</a> : parse_options -&gt; string -&gt; MathmlTypes.document
  val <a href="#val-parse">parse</a> : string -&gt; MathmlTypes.document
  val <a href="#val-parsehtmlfragment">parseHtmlFragment</a> : string -&gt; MathmlTypes.document
  val <a href="#val-parsexml">parseXml</a> : MathmlLimits.limits -&gt; Xml.document -&gt; MathmlTypes.document
  val <a href="#val-parseelement">parseElement</a> : MathmlLimits.limits -&gt; Xml.element -&gt; MathmlTypes.node
  val <a href="#val-toxml">toXml</a> : {<a href="#fld-toxml.namespacemode">namespaceMode</a> : ns_mode} -&gt; MathmlTypes.document -&gt; Xml.document
  val <a href="#val-tostring">toString</a> : MathmlTypes.document -&gt; string
  val <a href="#val-toprettystring">toPrettyString</a> : int -&gt; MathmlTypes.document -&gt; string
  val <a href="#val-tohtmlstring">toHtmlString</a> : MathmlTypes.document -&gt; string
  val <a href="#val-expandmfenced">expandMfenced</a> : MathmlTypes.node -&gt; MathmlTypes.node
  val <a href="#val-findbyid">findById</a> : MathmlTypes.document * string -&gt; MathmlTypes.node option
  val <a href="#val-resolvexref">resolveXref</a> : MathmlTypes.document * MathmlTypes.node -&gt; MathmlTypes.node option
end
</pre>

### <a name="type-ns_mode"></a>`ns_mode`

```sml
datatype ns_mode =
    DefaultNamespace
  | PrefixedNamespace of string
  | NoNamespace
```

XML namespace emission mode for serialization.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-defaultnamespace"></a>`DefaultNamespace` |  | `<math xmlns="http://www.w3.org/1998/Math/MathML">` |
| <a name="con-prefixednamespace"></a>`PrefixedNamespace` | `string` | `<m:math xmlns:m="...">` |
| <a name="con-nonamespace"></a>`NoNamespace` |  | Bare `<math>` for HTML5 embedding |

### <a name="type-parse_options"></a>`parse_options`

```sml
type parse_options = {
  limits : MathmlLimits.limits,
  htmlEntities : bool,
  normalizeWhitespace : bool
}
```

Options controlling [`parseWith`](#val-parsewith).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse_options.limits"></a>`limits` | `MathmlLimits.limits` |  |
| <a name="fld-parse_options.htmlentities"></a>`htmlEntities` | `bool` |  |
| <a name="fld-parse_options.normalizewhitespace"></a>`normalizeWhitespace` | `bool` |  |

### <a name="val-defaultparseoptions"></a>`defaultParseOptions`

```sml
val defaultParseOptions : parse_options
```

Default strict XML parsing options ([`XmlConfig.W3cCatalog`](../../xml/sig/XML_CONFIG.md#con-w3ccatalog), section 2.1.7 whitespace normalization enabled).

### <a name="val-htmlparseoptions"></a>`htmlParseOptions`

```sml
val htmlParseOptions : parse_options
```

HTML5 / MathML Core fragment parsing options (pre-seeds all 2,125 [`Entities.entries`](../../entities/sig/ENTITIES.md#val-entries)).

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : parse_options -> string -> MathmlTypes.document
```

`parseWith opts src` parses MathML XML string `src` under `opts`.

**Raises** [`MathmlError.Error`](../sig/MATHML_ERROR.md#exn-error) (`XmlError`, `AttributeError`, `LimitExceeded`) on malformed XML or resource breach.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> MathmlTypes.document
```

`parse src` parses strict MathML XML string `src` under [`defaultParseOptions`](#val-defaultparseoptions).

**Example** `length (#body (MathmlXml.parse "<math><mi>x</mi></math>")) = 1`

### <a name="val-parsehtmlfragment"></a>`parseHtmlFragment`

```sml
val parseHtmlFragment : string -> MathmlTypes.document
```

`parseHtmlFragment src` parses a DTD-less HTML5 / MathML Core fragment resolving all 2,125 HTML5/MathML named character entities.

### <a name="val-parsexml"></a>`parseXml`

```sml
val parseXml : MathmlLimits.limits -> Xml.document -> MathmlTypes.document
```

`parseXml limits xmlDoc` converts a parsed [`Xml.document`](../../xml/sig/XML.md#type-document) into a [`MathmlTypes.document`](../sig/MATHML_TYPES.md#type-document).

### <a name="val-parseelement"></a>`parseElement`

```sml
val parseElement : MathmlLimits.limits -> Xml.element -> MathmlTypes.node
```

`parseElement limits elem` parses a `<math>` or subexpression [`Xml.element`](../../xml/sig/XML.md#type-element).

### <a name="val-toxml"></a>`toXml`

```sml
val toXml : {namespaceMode : ns_mode} -> MathmlTypes.document -> Xml.document
```

`toXml {namespaceMode} doc` serializes `doc` into an [`Xml.document`](../../xml/sig/XML.md#type-document).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toxml.namespacemode"></a>`namespaceMode` | `ns_mode` |  |

### <a name="val-tostring"></a>`toString`

```sml
val toString : MathmlTypes.document -> string
```

`toString doc` serializes `doc` to compact XML with default MathML namespace.

### <a name="val-toprettystring"></a>`toPrettyString`

```sml
val toPrettyString : int -> MathmlTypes.document -> string
```

`toPrettyString width doc` pretty-prints `doc` at column `width`.

### <a name="val-tohtmlstring"></a>`toHtmlString`

```sml
val toHtmlString : MathmlTypes.document -> string
```

`toHtmlString doc` serializes `doc` as an HTML5-embeddable `<math>` fragment (without XML declaration or namespace clutter).

### <a name="val-expandmfenced"></a>`expandMfenced`

```sml
val expandMfenced : MathmlTypes.node -> MathmlTypes.node
```

`expandMfenced node` recursively expands every `<mfenced>` element into its normative MathML 3.0 section 3.3.8.1 `<mrow>`/`<mo>` form.

### <a name="val-findbyid"></a>`findById`

```sml
val findById : MathmlTypes.document * string -> MathmlTypes.node option
```

`findById (doc, id)` finds the first node in `doc` carrying `id = SOME id` (for parallel markup and `<share>` resolution).

### <a name="val-resolvexref"></a>`resolveXref`

```sml
val resolveXref : MathmlTypes.document * MathmlTypes.node -> MathmlTypes.node option
```

`resolveXref (doc, node)` follows `#xref` on `node` to its linked node in `doc`, if present.

## See also

[`MATHML_TYPES`](../sig/MATHML_TYPES.md), [`MATHML_BUILD`](../sig/MATHML_BUILD.md), `XML`, `ENTITIES`

---

<sub>Generated by runedoc from lib/mathml/mathml\_xml\_sig.sml; do not edit.</sub>
