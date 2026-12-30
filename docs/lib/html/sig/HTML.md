# signature HTML

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; **HTML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 62 of 62 entries documented |
| Tests | not listed |
| Source | [lib/html/html\_sig.sml](../../../../lib/html/html_sig.sml) |

## Synopsis

```sml
signature HTML
structure Html :> HTML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Html`](../str/Html.md) | Pure immutable HTML Living Standard DOM tree ADT, section 13.2 / section 13.4 parser, section 13.3 serializer, Wadler-Lindig pretty printing, html5lib test formatting, and XML interop. | [lib/html/html.sml](../../../../lib/html/html.sml) |

Pure immutable HTML Living Standard DOM tree ADT, parser, serializer,
pretty printer, and XML interop.

Implements WHATWG sections 13.2, 13.3, and 13.4 tree construction,
fragment parsing, serialization, Wadler-Lindig pretty printing, html5lib
tree dumps, and strict or coercing XML conversion.

## Contents

[Constants](#constants) &middot;
[Parsing](#parsing) &middot;
[Inspection Helpers](#inspection-helpers) &middot;
[Serialization &amp; Pretty Printing](#serialization--pretty-printing) &middot;
[Conformance Dump](#conformance-dump) &middot;
[XML Interop](#xml-interop)

## Interface

<pre>
signature HTML =
sig
  datatype <a href="#type-namespace">namespace</a> =
      <a href="#con-htmlns">HtmlNs</a>
    | <a href="#con-svgns">SvgNs</a>
    | <a href="#con-mathmlns">MathMlNs</a>
  datatype <a href="#type-attr_ns">attr_ns</a> =
      <a href="#con-nons">NoNs</a>
    | <a href="#con-xmlns">XmlNs</a>
    | <a href="#con-xmlnsns">XmlnsNs</a>
    | <a href="#con-xlinkns">XlinkNs</a>
  type <a href="#type-attribute">attribute</a> = {
    <a href="#fld-attribute.ns">ns</a> : attr_ns,
    <a href="#fld-attribute.prefix">prefix</a> : string option,
    <a href="#fld-attribute.localname">localName</a> : string,
    <a href="#fld-attribute.value">value</a> : string
  }
  datatype <a href="#type-quirks_mode">quirks_mode</a> =
      <a href="#con-noquirks">NoQuirks</a>
    | <a href="#con-limitedquirks">LimitedQuirks</a>
    | <a href="#con-quirks">Quirks</a>
  type <a href="#type-doctype">doctype</a> = {
    <a href="#fld-doctype.name">name</a> : string option,
    <a href="#fld-doctype.publicid">publicId</a> : string option,
    <a href="#fld-doctype.systemid">systemId</a> : string option
  }
  type 'node <a href="#type-element_data">element_data</a> = {
    <a href="#fld-element_data.ns">ns</a> : namespace,
    <a href="#fld-element_data.tag">tag</a> : string,
    <a href="#fld-element_data.attributes">attributes</a> : attribute list,
    <a href="#fld-element_data.children">children</a> : 'node list,
    <a href="#fld-element_data.templatecontent">templateContent</a> : 'node list option
  }
  type <a href="#type-processing_instruction">processing_instruction</a> = {<a href="#fld-processing_instruction.target">target</a> : string, <a href="#fld-processing_instruction.data">data</a> : string}
  datatype <a href="#type-node">node</a> =
      <a href="#con-element">Element</a> of node element_data
    | <a href="#con-text">Text</a> of string
    | <a href="#con-comment">Comment</a> of string
    | <a href="#con-processinginstruction">ProcessingInstruction</a> of processing_instruction
  type <a href="#type-element">element</a> = node element_data
  datatype <a href="#type-doc_node">doc_node</a> =
      <a href="#con-docdoctype">DocDoctype</a> of doctype
    | <a href="#con-doccomment">DocComment</a> of string
    | <a href="#con-docprocessinginstruction">DocProcessingInstruction</a> of processing_instruction
    | <a href="#con-docelement">DocElement</a> of element
  type <a href="#type-document">document</a> = {
    <a href="#fld-document.quirks">quirks</a> : quirks_mode,
    <a href="#fld-document.encoding">encoding</a> : Encoding.scheme,
    <a href="#fld-document.baseuri">baseUri</a> : string option,
    <a href="#fld-document.nodes">nodes</a> : doc_node list
  }
  type <a href="#type-parse_result">parse_result</a> = {
    <a href="#fld-parse_result.document">document</a> : document,
    <a href="#fld-parse_result.errors">errors</a> : HtmlPos.error list
  }
  type <a href="#type-fragment_result">fragment_result</a> = {
    <a href="#fld-fragment_result.nodes">nodes</a> : node list,
    <a href="#fld-fragment_result.errors">errors</a> : HtmlPos.error list
  }
  val <a href="#val-htmlnamespace">htmlNamespace</a> : string
  val <a href="#val-svgnamespace">svgNamespace</a> : string
  val <a href="#val-mathmlnamespace">mathMlNamespace</a> : string
  val <a href="#val-xlinknamespace">xlinkNamespace</a> : string
  val <a href="#val-namespaceuri">namespaceUri</a> : namespace -&gt; string
  val <a href="#val-parse">parse</a> : string -&gt; document
  val <a href="#val-parsewith">parseWith</a> : HtmlConfig.config -&gt; string -&gt; document
  val <a href="#val-parsewitherrors">parseWithErrors</a> : HtmlConfig.config -&gt; string -&gt; parse_result
  val <a href="#val-parsebytes">parseBytes</a> : HtmlConfig.config -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-parsebyteswitherrors">parseBytesWithErrors</a> : HtmlConfig.config -&gt; Word8Vector.vector -&gt; parse_result
  val <a href="#val-parsebinstream">parseBinStream</a> : HtmlConfig.config -&gt; BinIO.instream -&gt; document
  val <a href="#val-parsefile">parseFile</a> : HtmlConfig.config -&gt; string -&gt; document
  val <a href="#val-parsefilewitherrors">parseFileWithErrors</a> : HtmlConfig.config -&gt; string -&gt; parse_result
  val <a href="#val-parsefragment">parseFragment</a> : HtmlConfig.config -&gt; {<a href="#fld-parsefragment.contextns">contextNs</a> : namespace, <a href="#fld-parsefragment.contexttag">contextTag</a> : string} -&gt; string -&gt; node list
  val <a href="#val-parsefragmentwitherrors">parseFragmentWithErrors</a> : HtmlConfig.config -&gt; {<a href="#fld-parsefragmentwitherrors.contextns">contextNs</a> : namespace, <a href="#fld-parsefragmentwitherrors.contexttag">contextTag</a> : string} -&gt; string -&gt; fragment_result
  val <a href="#val-doctypeof">doctypeOf</a> : document -&gt; doctype option
  val <a href="#val-rootelement">rootElement</a> : document -&gt; element option
  val <a href="#val-headelement">headElement</a> : document -&gt; element option
  val <a href="#val-bodyelement">bodyElement</a> : document -&gt; element option
  val <a href="#val-titletext">titleText</a> : document -&gt; string option
  val <a href="#val-textcontent">textContent</a> : node -&gt; string
  val <a href="#val-elementtext">elementText</a> : element -&gt; string
  val <a href="#val-getattr">getAttr</a> : element * string -&gt; string option
  val <a href="#val-getattrns">getAttrNs</a> : element * attr_ns * string -&gt; string option
  val <a href="#val-hasattr">hasAttr</a> : element * string -&gt; bool
  val <a href="#val-classes">classes</a> : element -&gt; string list
  val <a href="#val-hasclass">hasClass</a> : element * string -&gt; bool
  type <a href="#type-write_config">write_config</a> = {
    <a href="#fld-write_config.escapenbsp">escapeNbsp</a> : bool,
    <a href="#fld-write_config.escapenonascii">escapeNonAscii</a> : bool,
    <a href="#fld-write_config.minimizebooleanattrs">minimizeBooleanAttrs</a> : bool,
    <a href="#fld-write_config.preserveprenewline">preservePreNewline</a> : bool,
    <a href="#fld-write_config.scripting">scripting</a> : bool
  }
  val <a href="#val-defaultwriteconfig">defaultWriteConfig</a> : write_config
  val <a href="#val-tostring">toString</a> : document -&gt; string
  val <a href="#val-write">write</a> : write_config -&gt; document -&gt; string
  val <a href="#val-writeelement">writeElement</a> : write_config -&gt; element -&gt; string
  val <a href="#val-writenode">writeNode</a> : write_config -&gt; node -&gt; string
  val <a href="#val-writefragment">writeFragment</a> : write_config -&gt; node list -&gt; string
  val <a href="#val-writeto">writeTo</a> : write_config * TextIO.outstream * document -&gt; unit
  val <a href="#val-tobytes">toBytes</a> : document -&gt; Word8Vector.vector
  val <a href="#val-writebytes">writeBytes</a> : write_config * Encoding.scheme -&gt; document -&gt; Word8Vector.vector
  val <a href="#val-writefile">writeFile</a> : write_config -&gt; string -&gt; document -&gt; unit
  datatype <a href="#type-role">role</a> =
      <a href="#con-tagrole">TagRole</a>
    | <a href="#con-attrnamerole">AttrNameRole</a>
    | <a href="#con-attrvaluerole">AttrValueRole</a>
    | <a href="#con-commentrole">CommentRole</a>
    | <a href="#con-processinginstructionrole">ProcessingInstructionRole</a>
    | <a href="#con-doctyperole">DoctypeRole</a>
    | <a href="#con-rawtextrole">RawTextRole</a>
  type <a href="#type-pretty_config">pretty_config</a> = {
    <a href="#fld-pretty_config.indent">indent</a> : int,
    <a href="#fld-pretty_config.escapenbsp">escapeNbsp</a> : bool,
    <a href="#fld-pretty_config.minimizebooleanattrs">minimizeBooleanAttrs</a> : bool,
    <a href="#fld-pretty_config.trimignorablewhitespace">trimIgnorableWhitespace</a> : bool
  }
  val <a href="#val-defaultprettyconfig">defaultPrettyConfig</a> : pretty_config
  val <a href="#val-todoc">toDoc</a> : pretty_config -&gt; document -&gt; role Pretty.doc
  val <a href="#val-pretty">pretty</a> : int -&gt; document -&gt; string
  val <a href="#val-prettywith">prettyWith</a> : pretty_config -&gt; int -&gt; document -&gt; string
  val <a href="#val-html5libtreeformat">html5libTreeFormat</a> : document -&gt; string
  val <a href="#val-html5libfragmentformat">html5libFragmentFormat</a> : node list -&gt; string
  val <a href="#val-toxml">toXml</a> : document -&gt; Xml.document
  val <a href="#val-toxmlcoerce">toXmlCoerce</a> : document -&gt; Xml.document
  val <a href="#val-fromxml">fromXml</a> : Xml.document -&gt; document
end
</pre>

### <a name="type-namespace"></a>`namespace`

```sml
datatype namespace =
    HtmlNs
  | SvgNs
  | MathMlNs
```

XML namespace URI classification for HTML, SVG, and MathML elements.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-htmlns"></a>`HtmlNs` |  | HTML namespace ("<http://www.w3.org/1999/xhtml">) |
| <a name="con-svgns"></a>`SvgNs` |  | SVG namespace ("<http://www.w3.org/2000/svg">) |
| <a name="con-mathmlns"></a>`MathMlNs` |  | MathML namespace ("<http://www.w3.org/1998/Math/MathML">) |

### <a name="type-attr_ns"></a>`attr_ns`

```sml
datatype attr_ns =
    NoNs
  | XmlNs
  | XmlnsNs
  | XlinkNs
```

Namespace classification for element attributes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nons"></a>`NoNs` |  | Unqualified attribute with no namespace |
| <a name="con-xmlns"></a>`XmlNs` |  | XML namespace ("<http://www.w3.org/XML/1998/namespace">) |
| <a name="con-xmlnsns"></a>`XmlnsNs` |  | XMLNS namespace ("<http://www.w3.org/2000/xmlns/">) |
| <a name="con-xlinkns"></a>`XlinkNs` |  | XLink namespace ("<http://www.w3.org/1999/xlink">) |

### <a name="type-attribute"></a>`attribute`

```sml
type attribute = {
  ns : attr_ns,
  prefix : string option,
  localName : string,
  value : string
}
```

An attribute on an HTML, SVG, or MathML element.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-attribute.ns"></a>`ns` | `attr_ns` |  |
| <a name="fld-attribute.prefix"></a>`prefix` | `string option` |  |
| <a name="fld-attribute.localname"></a>`localName` | `string` |  |
| <a name="fld-attribute.value"></a>`value` | `string` |  |

### <a name="type-quirks_mode"></a>`quirks_mode`

```sml
datatype quirks_mode =
    NoQuirks
  | LimitedQuirks
  | Quirks
```

Document quirks mode determined during doctype processing.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noquirks"></a>`NoQuirks` |  | Standards mode |
| <a name="con-limitedquirks"></a>`LimitedQuirks` |  | Almost standards mode |
| <a name="con-quirks"></a>`Quirks` |  | Quirks mode |

### <a name="type-doctype"></a>`doctype`

```sml
type doctype = {
  name : string option,
  publicId : string option,
  systemId : string option
}
```

Document type declaration information.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-doctype.name"></a>`name` | `string option` |  |
| <a name="fld-doctype.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-doctype.systemid"></a>`systemId` | `string option` |  |

### <a name="type-element_data"></a>`element_data`

```sml
type 'node element_data = {
  ns : namespace,
  tag : string,
  attributes : attribute list,
  children : 'node list,
  templateContent : 'node list option
}
```

Generic element data parameterized over its child node type.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-element_data.ns"></a>`ns` | `namespace` |  |
| <a name="fld-element_data.tag"></a>`tag` | `string` |  |
| <a name="fld-element_data.attributes"></a>`attributes` | `attribute list` |  |
| <a name="fld-element_data.children"></a>`children` | `'node list` |  |
| <a name="fld-element_data.templatecontent"></a>`templateContent` | `'node list option` |  |

### <a name="type-processing_instruction"></a>`processing_instruction`

```sml
type processing_instruction = {target : string, data : string}
```

A processing instruction, `<?target data?>`.

The parser makes one of `<?` followed by a target of ASCII letters,
digits, `-` and `_` (the first not a digit or `-`), other than `xml` and
`xml-stylesheet` (WHATWG 13.2.5.72 to 13.2.5.76).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-processing_instruction.target"></a>`target` | `string` |  |
| <a name="fld-processing_instruction.data"></a>`data` | `string` |  |

### <a name="type-node"></a>`node`

```sml
datatype node =
    Element of node element_data
  | Text of string
  | Comment of string
  | ProcessingInstruction of processing_instruction
```

A node inside an HTML element's content or document fragment.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-element"></a>`Element` | `node element_data` |  |
| <a name="con-text"></a>`Text` | `string` |  |
| <a name="con-comment"></a>`Comment` | `string` |  |
| <a name="con-processinginstruction"></a>`ProcessingInstruction` | `processing_instruction` |  |

### <a name="type-element"></a>`element`

```sml
type element = node element_data
```

An HTML element node.

### <a name="type-doc_node"></a>`doc_node`

```sml
datatype doc_node =
    DocDoctype of doctype
  | DocComment of string
  | DocProcessingInstruction of processing_instruction
  | DocElement of element
```

A top-level node in an HTML document.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-docdoctype"></a>`DocDoctype` | `doctype` |  |
| <a name="con-doccomment"></a>`DocComment` | `string` |  |
| <a name="con-docprocessinginstruction"></a>`DocProcessingInstruction` | `processing_instruction` |  |
| <a name="con-docelement"></a>`DocElement` | `element` |  |

### <a name="type-document"></a>`document`

```sml
type document = {
  quirks : quirks_mode,
  encoding : Encoding.scheme,
  baseUri : string option,
  nodes : doc_node list
}
```

A complete parsed HTML document.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-document.quirks"></a>`quirks` | `quirks_mode` |  |
| <a name="fld-document.encoding"></a>`encoding` | `Encoding.scheme` |  |
| <a name="fld-document.baseuri"></a>`baseUri` | `string option` |  |
| <a name="fld-document.nodes"></a>`nodes` | `doc_node list` |  |

### <a name="type-parse_result"></a>`parse_result`

```sml
type parse_result = {
  document : document,
  errors : HtmlPos.error list
}
```

Result of parsing an HTML document, pairing the document with syntax errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse_result.document"></a>`document` | `document` |  |
| <a name="fld-parse_result.errors"></a>`errors` | `HtmlPos.error list` |  |

### <a name="type-fragment_result"></a>`fragment_result`

```sml
type fragment_result = {
  nodes : node list,
  errors : HtmlPos.error list
}
```

Result of parsing an HTML fragment, pairing child nodes with syntax errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fragment_result.nodes"></a>`nodes` | `node list` |  |
| <a name="fld-fragment_result.errors"></a>`errors` | `HtmlPos.error list` |  |

## Constants

### <a name="val-htmlnamespace"></a>`htmlNamespace`

```sml
val htmlNamespace : string
```

[`htmlNamespace`](#val-htmlnamespace) is the XML namespace URI string for HTML elements ("<http://www.w3.org/1999/xhtml">).

### <a name="val-svgnamespace"></a>`svgNamespace`

```sml
val svgNamespace : string
```

[`svgNamespace`](#val-svgnamespace) is the XML namespace URI string for SVG elements ("<http://www.w3.org/2000/svg">).

### <a name="val-mathmlnamespace"></a>`mathMlNamespace`

```sml
val mathMlNamespace : string
```

[`mathMlNamespace`](#val-mathmlnamespace) is the XML namespace URI string for MathML elements ("<http://www.w3.org/1998/Math/MathML">).

### <a name="val-xlinknamespace"></a>`xlinkNamespace`

```sml
val xlinkNamespace : string
```

[`xlinkNamespace`](#val-xlinknamespace) is the XML namespace URI string for XLink attributes ("<http://www.w3.org/1999/xlink">).

### <a name="val-namespaceuri"></a>`namespaceUri`

```sml
val namespaceUri : namespace -> string
```

`namespaceUri ns` is the standard URI string for namespace `ns`.

## Parsing

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> document
```

`parse s` parses the UTF-8 HTML string `s` into a [`document`](#type-document) using default configuration.

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : HtmlConfig.config -> string -> document
```

`parseWith cfg s` parses the UTF-8 HTML string `s` into a [`document`](#type-document) using `cfg`.

### <a name="val-parsewitherrors"></a>`parseWithErrors`

```sml
val parseWithErrors : HtmlConfig.config -> string -> parse_result
```

`parseWithErrors cfg s` parses `s`, returning both the [`document`](#type-document) and any accumulated errors.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : HtmlConfig.config -> Word8Vector.vector -> document
```

`parseBytes cfg bytes` parses raw byte vector `bytes` with automatic encoding detection.

The encoding comes from [`HtmlConfig.withEncoding`](../sig/HTML_CONFIG.md#val-withencoding), a BOM, the `<meta>`
prescan of the first 1,024 bytes, or the fallback (WHATWG section 13.2.3). A
later `<meta>` naming another encoding restarts the parse in it unless
the encoding was certain or `HtmlConfig.withAllowMetaEncodingChange false`; `#encoding` of the result is the encoding the document was
finally decoded with. [`parseBytesWithErrors`](#val-parsebyteswitherrors), [`parseBinStream`](#val-parsebinstream),
[`parseFile`](#val-parsefile) and [`parseFileWithErrors`](#val-parsefilewitherrors) do the same.

### <a name="val-parsebyteswitherrors"></a>`parseBytesWithErrors`

```sml
val parseBytesWithErrors : HtmlConfig.config -> Word8Vector.vector -> parse_result
```

`parseBytesWithErrors cfg bytes` parses `bytes`, returning the document and accumulated errors.

### <a name="val-parsebinstream"></a>`parseBinStream`

```sml
val parseBinStream : HtmlConfig.config -> BinIO.instream -> document
```

`parseBinStream cfg strm` parses from binary input stream `strm`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : HtmlConfig.config -> string -> document
```

`parseFile cfg path` parses the HTML file at `path`.

### <a name="val-parsefilewitherrors"></a>`parseFileWithErrors`

```sml
val parseFileWithErrors : HtmlConfig.config -> string -> parse_result
```

`parseFileWithErrors cfg path` parses `path`, returning document and errors.

### <a name="val-parsefragment"></a>`parseFragment`

```sml
val parseFragment : HtmlConfig.config -> {contextNs : namespace, contextTag : string} -> string -> node list
```

`parseFragment cfg ctx s` parses HTML fragment `s` under context element `ctx` per WHATWG section 13.4.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsefragment.contextns"></a>`contextNs` | `namespace` |  |
| <a name="fld-parsefragment.contexttag"></a>`contextTag` | `string` |  |

### <a name="val-parsefragmentwitherrors"></a>`parseFragmentWithErrors`

```sml
val parseFragmentWithErrors : HtmlConfig.config -> {contextNs : namespace, contextTag : string} -> string -> fragment_result
```

`parseFragmentWithErrors cfg ctx s` parses fragment `s`, returning nodes and accumulated errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parsefragmentwitherrors.contextns"></a>`contextNs` | `namespace` |  |
| <a name="fld-parsefragmentwitherrors.contexttag"></a>`contextTag` | `string` |  |

## Inspection Helpers

### <a name="val-doctypeof"></a>`doctypeOf`

```sml
val doctypeOf : document -> doctype option
```

`doctypeOf doc` returns the doctype of `doc`, or `NONE` if none was declared.

### <a name="val-rootelement"></a>`rootElement`

```sml
val rootElement : document -> element option
```

`rootElement doc` returns the root `<html>` element of `doc`, or `NONE` if absent.

### <a name="val-headelement"></a>`headElement`

```sml
val headElement : document -> element option
```

`headElement doc` returns the `<head>` element of `doc`, or `NONE` if absent.

### <a name="val-bodyelement"></a>`bodyElement`

```sml
val bodyElement : document -> element option
```

`bodyElement doc` returns the `<body>` or `<frameset>` element of `doc`, or `NONE` if absent.

### <a name="val-titletext"></a>`titleText`

```sml
val titleText : document -> string option
```

`titleText doc` returns the text content of the `<title>` element, or `NONE` if absent.

### <a name="val-textcontent"></a>`textContent`

```sml
val textContent : node -> string
```

`textContent n` recursively extracts all text under node `n`.

### <a name="val-elementtext"></a>`elementText`

```sml
val elementText : element -> string
```

`elementText el` recursively extracts all text under element `el`.

### <a name="val-getattr"></a>`getAttr`

```sml
val getAttr : element * string -> string option
```

`getAttr (el, name)` returns the value of attribute `name` on `el`, or `NONE`.

### <a name="val-getattrns"></a>`getAttrNs`

```sml
val getAttrNs : element * attr_ns * string -> string option
```

`getAttrNs (el, ns, name)` returns the value of attribute `name` in namespace `ns`, or `NONE`.

### <a name="val-hasattr"></a>`hasAttr`

```sml
val hasAttr : element * string -> bool
```

`hasAttr (el, name)` evaluates to `true` iff `el` has attribute `name`.

### <a name="val-classes"></a>`classes`

```sml
val classes : element -> string list
```

`classes el` returns the list of whitespace-separated class names from `el`'s `class` attribute.

### <a name="val-hasclass"></a>`hasClass`

```sml
val hasClass : element * string -> bool
```

`hasClass (el, cls)` evaluates to `true` iff `el` has class `cls`.

## Serialization &amp; Pretty Printing

### <a name="type-write_config"></a>`write_config`

```sml
type write_config = {
  escapeNbsp : bool,
  escapeNonAscii : bool,
  minimizeBooleanAttrs : bool,
  preservePreNewline : bool,
  scripting : bool
}
```

Configuration options for HTML serialization per WHATWG section 13.3.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_config.escapenbsp"></a>`escapeNbsp` | `bool` |  |
| <a name="fld-write_config.escapenonascii"></a>`escapeNonAscii` | `bool` |  |
| <a name="fld-write_config.minimizebooleanattrs"></a>`minimizeBooleanAttrs` | `bool` |  |
| <a name="fld-write_config.preserveprenewline"></a>`preservePreNewline` | `bool` |  |
| <a name="fld-write_config.scripting"></a>`scripting` | `bool` |  |

### <a name="val-defaultwriteconfig"></a>`defaultWriteConfig`

```sml
val defaultWriteConfig : write_config
```

[`defaultWriteConfig`](#val-defaultwriteconfig) contains the standard WHATWG serialization defaults.

### <a name="val-tostring"></a>`toString`

```sml
val toString : document -> string
```

`toString doc` serializes `doc` to standard HTML5 string using [`defaultWriteConfig`](#val-defaultwriteconfig).

### <a name="val-write"></a>`write`

```sml
val write : write_config -> document -> string
```

`write cfg doc` serializes `doc` to an HTML string according to `cfg`.

### <a name="val-writeelement"></a>`writeElement`

```sml
val writeElement : write_config -> element -> string
```

`writeElement cfg el` serializes element `el` and its subtree to an HTML string.

### <a name="val-writenode"></a>`writeNode`

```sml
val writeNode : write_config -> node -> string
```

`writeNode cfg n` serializes node `n` to an HTML string.

### <a name="val-writefragment"></a>`writeFragment`

```sml
val writeFragment : write_config -> node list -> string
```

`writeFragment cfg nodes` serializes a list of fragment `nodes` to an HTML string.

### <a name="val-writeto"></a>`writeTo`

```sml
val writeTo : write_config * TextIO.outstream * document -> unit
```

`writeTo (cfg, out, doc)` writes serialized `doc` to text output stream `out`.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : document -> Word8Vector.vector
```

`toBytes doc` serializes `doc` with [`defaultWriteConfig`](#val-defaultwriteconfig) and encodes the
output bytes using `#encoding doc`.

### <a name="val-writebytes"></a>`writeBytes`

```sml
val writeBytes : write_config * Encoding.scheme -> document -> Word8Vector.vector
```

`writeBytes (cfg, enc) doc` serializes `doc` with `cfg` and encodes the
output bytes using `enc`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : write_config -> string -> document -> unit
```

`writeFile cfg path doc` atomically writes `doc` (encoded in
`#encoding doc`) to `path` via [`FileIo.writeBytesAtomic`](../../io/sig/FILE_IO.md#val-writebytesatomic).

### <a name="type-role"></a>`role`

```sml
datatype role =
    TagRole
  | AttrNameRole
  | AttrValueRole
  | CommentRole
  | ProcessingInstructionRole
  | DoctypeRole
  | RawTextRole
```

Syntactic roles for syntax highlighting in pretty-printed HTML.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tagrole"></a>`TagRole` |  |  |
| <a name="con-attrnamerole"></a>`AttrNameRole` |  |  |
| <a name="con-attrvaluerole"></a>`AttrValueRole` |  |  |
| <a name="con-commentrole"></a>`CommentRole` |  |  |
| <a name="con-processinginstructionrole"></a>`ProcessingInstructionRole` |  |  |
| <a name="con-doctyperole"></a>`DoctypeRole` |  |  |
| <a name="con-rawtextrole"></a>`RawTextRole` |  |  |

### <a name="type-pretty_config"></a>`pretty_config`

```sml
type pretty_config = {
  indent : int,
  escapeNbsp : bool,
  minimizeBooleanAttrs : bool,
  trimIgnorableWhitespace : bool
}
```

Configuration options for Wadler-Lindig pretty printing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pretty_config.indent"></a>`indent` | `int` |  |
| <a name="fld-pretty_config.escapenbsp"></a>`escapeNbsp` | `bool` |  |
| <a name="fld-pretty_config.minimizebooleanattrs"></a>`minimizeBooleanAttrs` | `bool` |  |
| <a name="fld-pretty_config.trimignorablewhitespace"></a>`trimIgnorableWhitespace` | `bool` |  |

### <a name="val-defaultprettyconfig"></a>`defaultPrettyConfig`

```sml
val defaultPrettyConfig : pretty_config
```

[`defaultPrettyConfig`](#val-defaultprettyconfig) contains default pretty printing settings (2-space indent).

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : pretty_config -> document -> role Pretty.doc
```

`toDoc cfg doc` formats `doc` into an annotated [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) with syntax roles.

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int -> document -> string
```

`pretty width doc` renders `doc` at line `width` using [`defaultPrettyConfig`](#val-defaultprettyconfig).

### <a name="val-prettywith"></a>`prettyWith`

```sml
val prettyWith : pretty_config -> int -> document -> string
```

`prettyWith cfg width doc` renders `doc` at line `width` using `cfg`.

## Conformance Dump

### <a name="val-html5libtreeformat"></a>`html5libTreeFormat`

```sml
val html5libTreeFormat : document -> string
```

`html5libTreeFormat doc` formats `doc` into the canonical `html5lib-tests` tree format.

### <a name="val-html5libfragmentformat"></a>`html5libFragmentFormat`

```sml
val html5libFragmentFormat : node list -> string
```

`html5libFragmentFormat nodes` formats fragment `nodes` into the canonical `html5lib-tests` format.

## XML Interop

### <a name="val-toxml"></a>`toXml`

```sml
val toXml : document -> Xml.document
```

`toXml doc` strictly converts `doc` into an [`Xml.document`](../../xml/sig/XML.md#type-document). Raises [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) if names or text are invalid XML.

A processing instruction becomes an XML one; its target must be an XML
name other than `xml` in any case, and its data must not contain `?>`
(error codes `invalid-xml-pi-target` and `invalid-xml-pi-data`).

### <a name="val-toxmlcoerce"></a>`toXmlCoerce`

```sml
val toXmlCoerce : document -> Xml.document
```

`toXmlCoerce doc` converts `doc` into an [`Xml.document`](../../xml/sig/XML.md#type-document), safely coercing invalid names and characters.

A processing instruction whose target is not an XML name is dropped, and
`?>` in the data of one becomes `? >`.

### <a name="val-fromxml"></a>`fromXml`

```sml
val fromXml : Xml.document -> document
```

`fromXml xmlDoc` converts an [`Xml.document`](../../xml/sig/XML.md#type-document) into an [`Html.document`](#type-document). XML processing instructions become [`ProcessingInstruction`](#con-processinginstruction) nodes.

---

<sub>Generated by runedoc from lib/html/html\_sig.sml; do not edit.</sub>
