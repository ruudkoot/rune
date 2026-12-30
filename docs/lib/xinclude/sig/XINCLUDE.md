# signature XINCLUDE

[XInclude](../README.md) &rsaquo; XML and Web &rsaquo; **XINCLUDE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/xinclude/xinclude\_sig.sml](../../../../lib/xinclude/xinclude_sig.sml) |

## Synopsis

```sml
signature XINCLUDE
structure XInclude :> XINCLUDE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XInclude`](../str/XInclude.md) |  | [lib/xinclude/xinclude.sml](../../../../lib/xinclude/xinclude.sml) |

W3C XML Inclusions (XInclude) Version 1.1 and W3C XPointer Framework
processor over XML Infoset documents, URIs and character encodings.

Expands `<xi:include>` elements with offline-safe default resource denial,
XML and text inclusion, `xpointer` and `fragid`, `set-xml-id`, local and
foreign attribute copying, `<xi:fallback>` recovery, circular loop and
depth guards, `xml:base` and `xml:lang` fixup, and pluggable XPointer
schemes.

## Interface

<pre>
signature XINCLUDE =
sig
  val <a href="#val-xincludenamespace">xincludeNamespace</a> : string
  val <a href="#val-localattrnamespace">localAttrNamespace</a> : string
  type <a href="#type-resource_request">resource_request</a> = {
    <a href="#fld-resource_request.uri">uri</a> : Uri.t,
    <a href="#fld-resource_request.accept">accept</a> : string option,
    <a href="#fld-resource_request.acceptlanguage">acceptLanguage</a> : string option
  }
  datatype <a href="#type-resource_content">resource_content</a> =
      <a href="#con-xmlbytes">XmlBytes</a> of {<a href="#fld-xmlbytes.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-xmlbytes.encoding">encoding</a> : Encoding.scheme option, <a href="#fld-xmlbytes.baseuri">baseUri</a> : Uri.t option}
    | <a href="#con-textbytes">TextBytes</a> of {<a href="#fld-textbytes.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-textbytes.encoding">encoding</a> : Encoding.scheme option}
  type <a href="#type-scheme_handler">scheme_handler</a> = {
    <a href="#fld-scheme_handler.scheme">scheme</a> : string,
    <a href="#fld-scheme_handler.select">select</a> : Xml.document * (string * string) list * string -&gt; Xml.node list
  }
  type <a href="#type-config">config</a>
  val <a href="#val-default">default</a> : config
  val <a href="#val-withresolver">withResolver</a> : (resource_request -&gt; resource_content option) -&gt; config -&gt; config
  val <a href="#val-withxmlconfig">withXmlConfig</a> : XmlConfig.config -&gt; config -&gt; config
  val <a href="#val-withschemehandlers">withSchemeHandlers</a> : scheme_handler list -&gt; config -&gt; config
  val <a href="#val-withbasefixup">withBaseFixup</a> : bool -&gt; config -&gt; config
  val <a href="#val-withlangfixup">withLangFixup</a> : bool -&gt; config -&gt; config
  val <a href="#val-withmaxdepth">withMaxDepth</a> : int option -&gt; config -&gt; config
  val <a href="#val-withmaxnodes">withMaxNodes</a> : int option -&gt; config -&gt; config
  val <a href="#val-withmaxexpandedbytes">withMaxExpandedBytes</a> : int option -&gt; config -&gt; config
  exception <a href="#exn-xincludeerror">XIncludeError</a> of {<a href="#fld-xincludeerror.code">code</a> : string, <a href="#fld-xincludeerror.message">message</a> : string, <a href="#fld-xincludeerror.uri">uri</a> : string option}
  val <a href="#val-evaluatexpointer">evaluateXPointer</a> : scheme_handler list -&gt; Xml.document * string -&gt; Xml.node list
  val <a href="#val-process">process</a> : config -&gt; Xml.document -&gt; Xml.document
end
</pre>

### <a name="val-xincludenamespace"></a>`xincludeNamespace`

```sml
val xincludeNamespace : string
```

The W3C XInclude namespace URI (`"http://www.w3.org/2001/XInclude"`).

**Example** `xincludeNamespace = "http://www.w3.org/2001/XInclude"`

### <a name="val-localattrnamespace"></a>`localAttrNamespace`

```sml
val localAttrNamespace : string
```

The XInclude 1.1 local-attributes namespace URI
(`"http://www.w3.org/2001/XInclude/local-attributes"`).

**Example** `localAttrNamespace = "http://www.w3.org/2001/XInclude/local-attributes"`

### <a name="type-resource_request"></a>`resource_request`

```sml
type resource_request = {
  uri : Uri.t,
  accept : string option,
  acceptLanguage : string option
}
```

A resource fetch request passed to the configured XInclude resolver,
carrying the resolved target URI and optional HTTP negotiation hints.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resource_request.uri"></a>`uri` | `Uri.t` |  |
| <a name="fld-resource_request.accept"></a>`accept` | `string option` |  |
| <a name="fld-resource_request.acceptlanguage"></a>`acceptLanguage` | `string option` |  |

### <a name="type-resource_content"></a>`resource_content`

```sml
datatype resource_content =
    XmlBytes of {bytes : Word8Vector.vector, encoding : Encoding.scheme option, baseUri : Uri.t option}
  | TextBytes of {bytes : Word8Vector.vector, encoding : Encoding.scheme option}
```

Raw resource bytes supplied by an XInclude resolver, tagged as XML or
text with optional transport encoding and overridden base URI.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-xmlbytes"></a>`XmlBytes` | `{bytes : Word8Vector.vector, encoding : Encoding.scheme option, baseUri : Uri.t option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-xmlbytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-xmlbytes.encoding"></a>`encoding` | `Encoding.scheme option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-xmlbytes.baseuri"></a>`baseUri` | `Uri.t option` |  |
| <a name="con-textbytes"></a>`TextBytes` | `{bytes : Word8Vector.vector, encoding : Encoding.scheme option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textbytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textbytes.encoding"></a>`encoding` | `Encoding.scheme option` |  |

### <a name="type-scheme_handler"></a>`scheme_handler`

```sml
type scheme_handler = {
  scheme : string,
  select : Xml.document * (string * string) list * string -> Xml.node list
}
```

A pluggable XPointer scheme evaluator receiving the target document, the
in-scope `xmlns()` prefix bindings, and the unescaped scheme data.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scheme_handler.scheme"></a>`scheme` | `string` |  |
| <a name="fld-scheme_handler.select"></a>`select` | `Xml.document * (string * string) list * string -> Xml.node list` |  |

### <a name="type-config"></a>`config`

```sml
type config
```

An immutable XInclude processor configuration.

### <a name="val-default"></a>`default`

```sml
val default : config
```

Default offline-safe configuration: denies external resources, enables
`xml:base`/`xml:lang` fixup, and caps depth (64), nodes (100000) and
bytes (32 MiB).

### <a name="val-withresolver"></a>`withResolver`

```sml
val withResolver : (resource_request -> resource_content option) -> config -> config
```

`withResolver r cfg` sets the external resource resolver function of
`cfg` to `r`.

### <a name="val-withxmlconfig"></a>`withXmlConfig`

```sml
val withXmlConfig : XmlConfig.config -> config -> config
```

`withXmlConfig xc cfg` sets the XML parser configuration used when parsing
included XML documents in `cfg`.

### <a name="val-withschemehandlers"></a>`withSchemeHandlers`

```sml
val withSchemeHandlers : scheme_handler list -> config -> config
```

`withSchemeHandlers hs cfg` registers custom XPointer scheme handlers
`hs` in `cfg`.

### <a name="val-withbasefixup"></a>`withBaseFixup`

```sml
val withBaseFixup : bool -> config -> config
```

`withBaseFixup b cfg` enables or disables Infoset `xml:base` fixup on
top-level included elements.

### <a name="val-withlangfixup"></a>`withLangFixup`

```sml
val withLangFixup : bool -> config -> config
```

`withLangFixup b cfg` enables or disables Infoset `xml:lang` fixup on
top-level included elements.

### <a name="val-withmaxdepth"></a>`withMaxDepth`

```sml
val withMaxDepth : int option -> config -> config
```

`withMaxDepth d cfg` sets the maximum nested inclusion depth of `cfg`
(`NONE` disables the cap).

### <a name="val-withmaxnodes"></a>`withMaxNodes`

```sml
val withMaxNodes : int option -> config -> config
```

`withMaxNodes n cfg` sets the cumulative expanded node budget of `cfg`
(`NONE` disables the cap).

### <a name="val-withmaxexpandedbytes"></a>`withMaxExpandedBytes`

```sml
val withMaxExpandedBytes : int option -> config -> config
```

`withMaxExpandedBytes n cfg` sets the cumulative expanded byte budget of
`cfg` (`NONE` disables the cap).

### <a name="exn-xincludeerror"></a>`XIncludeError`

```sml
exception XIncludeError of {code : string, message : string, uri : string option}
```

Raised on fatal XInclude errors, unrecovered resource errors, or
syntactically invalid XPointer expressions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xincludeerror.code"></a>`code` | `string` |  |
| <a name="fld-xincludeerror.message"></a>`message` | `string` |  |
| <a name="fld-xincludeerror.uri"></a>`uri` | `string option` |  |

### <a name="val-evaluatexpointer"></a>`evaluateXPointer`

```sml
val evaluateXPointer : scheme_handler list -> Xml.document * string -> Xml.node list
```

`evaluateXPointer handlers (doc, ptr)` evaluates W3C XPointer Framework
expression `ptr` against `doc`, dispatching custom schemes to `handlers`.

Supports shorthand ID pointers (`xml:id` and DTD `ID`), `element()`,
`xmlns()`, balanced-parenthesis circumflex escaping, and left-to-right
fallthrough across pointer parts.

**Raises** [`XIncludeError`](#exn-xincludeerror) if `ptr` violates the XPointer Framework syntax.

**Example** `case evaluateXPointer [] (Xml.parse "<a><b/><c>ok</c></a>", "element(/1/2)") of [Xml.Element e] => #localName (#name e) = "c" | _ => false`

### <a name="val-process"></a>`process`

```sml
val process : config -> Xml.document -> Xml.document
```

`process cfg doc` expands all `<xi:include>` elements in `doc` according
to `cfg` and returns the resulting XML Infoset document.

**Raises** [`XIncludeError`](#exn-xincludeerror) on fatal XInclude errors, circular inclusions,
exceeded depth or expansion limits, or unrecovered resource errors.

**Example** `Xml.toString (process default (Xml.parse "<doc xmlns:xi=\"http://www.w3.org/2001/XInclude\"><xi:include href=\"missing.xml\"><xi:fallback>ok</xi:fallback></xi:include></doc>")) = "<doc xmlns:xi=\"http://www.w3.org/2001/XInclude\">ok</doc>"`

---

<sub>Generated by runedoc from lib/xinclude/xinclude\_sig.sml; do not edit.</sub>
