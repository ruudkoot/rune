# signature XLINK

[XLink](../README.md) &rsaquo; XML and Web &rsaquo; **XLINK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/xlink/xlink\_sig.sml](../../../../lib/xlink/xlink_sig.sml) |

## Synopsis

```sml
signature XLINK
structure XLink :> XLINK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XLink`](../str/XLink.md) |  | [lib/xlink/xlink.sml](../../../../lib/xlink/xlink.sml) |

W3C XML Linking Language (XLink) Version 1.1 extraction and validation over
XML Infoset documents and streaming XML readers.

Supports XLink 1.1 implicit simple links (elements carrying `xlink:href`
without `xlink:type`), `xlink:type="none"` suppression, extended links with
locators, resources, arcs and titles, `xml:base` inheritance and full
document validation.

## Interface

<pre>
signature XLINK =
sig
  val <a href="#val-xlinknamespace">xlinkNamespace</a> : string
  datatype <a href="#type-link_type">link_type</a> =
      <a href="#con-simple">Simple</a>
    | <a href="#con-extended">Extended</a>
    | <a href="#con-locator">Locator</a>
    | <a href="#con-arc">Arc</a>
    | <a href="#con-resource">Resource</a>
    | <a href="#con-title">Title</a>
    | <a href="#con-nolink">NoLink</a>
  datatype <a href="#type-show">show</a> = <a href="#con-new">New</a> | <a href="#con-replace">Replace</a> | <a href="#con-embed">Embed</a> | <a href="#con-othershow">OtherShow</a> | <a href="#con-noneshow">NoneShow</a>
  datatype <a href="#type-actuate">actuate</a> = <a href="#con-onload">OnLoad</a> | <a href="#con-onrequest">OnRequest</a> | <a href="#con-otheractuate">OtherActuate</a> | <a href="#con-noneactuate">NoneActuate</a>
  type <a href="#type-simple_link">simple_link</a> = {
    <a href="#fld-simple_link.href">href</a> : string option,
    <a href="#fld-simple_link.role">role</a> : string option,
    <a href="#fld-simple_link.arcrole">arcrole</a> : string option,
    <a href="#fld-simple_link.title">title</a> : string option,
    <a href="#fld-simple_link.show">show</a> : show option,
    <a href="#fld-simple_link.actuate">actuate</a> : actuate option,
    <a href="#fld-simple_link.baseuri">baseUri</a> : Uri.t option,
    <a href="#fld-simple_link.element">element</a> : XmlName.qname
  }
  type <a href="#type-arc_traversal">arc_traversal</a> = {
    <a href="#fld-arc_traversal.fromlabel">fromLabel</a> : string option,
    <a href="#fld-arc_traversal.tolabel">toLabel</a> : string option,
    <a href="#fld-arc_traversal.arcrole">arcrole</a> : string option,
    <a href="#fld-arc_traversal.title">title</a> : string option,
    <a href="#fld-arc_traversal.show">show</a> : show option,
    <a href="#fld-arc_traversal.actuate">actuate</a> : actuate option
  }
  type <a href="#type-extended_link">extended_link</a> = {
    <a href="#fld-extended_link.role">role</a> : string option,
    <a href="#fld-extended_link.title">title</a> : string option,
    <a href="#fld-extended_link.locators">locators</a> : {label : string option, href : string, role : string option, title : string option} list,
    <a href="#fld-extended_link.resources">resources</a> : {label : string option, role : string option, title : string option} list,
    <a href="#fld-extended_link.arcs">arcs</a> : arc_traversal list,
    <a href="#fld-extended_link.baseuri">baseUri</a> : Uri.t option,
    <a href="#fld-extended_link.element">element</a> : XmlName.qname
  }
  datatype <a href="#type-endpoint">endpoint</a> =
      <a href="#con-remoteendpoint">RemoteEndpoint</a> of {<a href="#fld-remoteendpoint.label">label</a> : string option, <a href="#fld-remoteendpoint.href">href</a> : string, <a href="#fld-remoteendpoint.role">role</a> : string option, <a href="#fld-remoteendpoint.title">title</a> : string option}
    | <a href="#con-localendpoint">LocalEndpoint</a> of {<a href="#fld-localendpoint.label">label</a> : string option, <a href="#fld-localendpoint.role">role</a> : string option, <a href="#fld-localendpoint.title">title</a> : string option}
  type <a href="#type-traversal">traversal</a> = {
    <a href="#fld-traversal.arc">arc</a> : arc_traversal,
    <a href="#fld-traversal.from">from</a> : endpoint,
    <a href="#fld-traversal.to">to</a> : endpoint
  }
  datatype <a href="#type-link">link</a> =
      <a href="#con-simplelink">SimpleLink</a> of simple_link
    | <a href="#con-extendedlink">ExtendedLink</a> of extended_link
  exception <a href="#exn-xlinkerror">XLinkError</a> of {<a href="#fld-xlinkerror.code">code</a> : string, <a href="#fld-xlinkerror.message">message</a> : string, <a href="#fld-xlinkerror.span">span</a> : XmlPos.span option}
  val <a href="#val-extractdocument">extractDocument</a> : Xml.document -&gt; link list
  val <a href="#val-extractstream">extractStream</a> : XmlStream.reader -&gt; link list
  val <a href="#val-validatedocument">validateDocument</a> : Xml.document -&gt; {<a href="#fld-validatedocument.code">code</a> : string, <a href="#fld-validatedocument.message">message</a> : string} list
  val <a href="#val-resolvehref">resolveHref</a> : Uri.t option * string -&gt; Uri.t option
  val <a href="#val-resolvearcs">resolveArcs</a> : extended_link -&gt; traversal list
end
</pre>

### <a name="val-xlinknamespace"></a>`xlinkNamespace`

```sml
val xlinkNamespace : string
```

The W3C XLink namespace URI (`"http://www.w3.org/1999/xlink"`).

**Example** `xlinkNamespace = "http://www.w3.org/1999/xlink"`

### <a name="type-link_type"></a>`link_type`

```sml
datatype link_type =
    Simple
  | Extended
  | Locator
  | Arc
  | Resource
  | Title
  | NoLink
```

The kind of an XLink element as determined by `xlink:type` or the XLink
1\.1 implicit [`Simple`](#con-simple) rule.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-simple"></a>`Simple` |  |  |
| <a name="con-extended"></a>`Extended` |  |  |
| <a name="con-locator"></a>`Locator` |  |  |
| <a name="con-arc"></a>`Arc` |  |  |
| <a name="con-resource"></a>`Resource` |  |  |
| <a name="con-title"></a>`Title` |  |  |
| <a name="con-nolink"></a>`NoLink` |  |  |

### <a name="type-show"></a>`show`

```sml
datatype show = New | Replace | Embed | OtherShow | NoneShow
```

Values of the `xlink:show` behavior attribute (`new`, `replace`, `embed`,
`other`, `none`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-new"></a>`New` |  |  |
| <a name="con-replace"></a>`Replace` |  |  |
| <a name="con-embed"></a>`Embed` |  |  |
| <a name="con-othershow"></a>`OtherShow` |  |  |
| <a name="con-noneshow"></a>`NoneShow` |  |  |

### <a name="type-actuate"></a>`actuate`

```sml
datatype actuate = OnLoad | OnRequest | OtherActuate | NoneActuate
```

Values of the `xlink:actuate` behavior attribute (`onLoad`, `onRequest`,
`other`, `none`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-onload"></a>`OnLoad` |  |  |
| <a name="con-onrequest"></a>`OnRequest` |  |  |
| <a name="con-otheractuate"></a>`OtherActuate` |  |  |
| <a name="con-noneactuate"></a>`NoneActuate` |  |  |

### <a name="type-simple_link"></a>`simple_link`

```sml
type simple_link = {
  href : string option,
  role : string option,
  arcrole : string option,
  title : string option,
  show : show option,
  actuate : actuate option,
  baseUri : Uri.t option,
  element : XmlName.qname
}
```

An extracted XLink simple link together with its inherited `xml:base` URI
and carrying element QName.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simple_link.href"></a>`href` | `string option` |  |
| <a name="fld-simple_link.role"></a>`role` | `string option` |  |
| <a name="fld-simple_link.arcrole"></a>`arcrole` | `string option` |  |
| <a name="fld-simple_link.title"></a>`title` | `string option` |  |
| <a name="fld-simple_link.show"></a>`show` | `show option` |  |
| <a name="fld-simple_link.actuate"></a>`actuate` | `actuate option` |  |
| <a name="fld-simple_link.baseuri"></a>`baseUri` | `Uri.t option` |  |
| <a name="fld-simple_link.element"></a>`element` | `XmlName.qname` |  |

### <a name="type-arc_traversal"></a>`arc_traversal`

```sml
type arc_traversal = {
  fromLabel : string option,
  toLabel : string option,
  arcrole : string option,
  title : string option,
  show : show option,
  actuate : actuate option
}
```

A traversal arc child (`xlink:type="arc"`) of an extended link.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arc_traversal.fromlabel"></a>`fromLabel` | `string option` |  |
| <a name="fld-arc_traversal.tolabel"></a>`toLabel` | `string option` |  |
| <a name="fld-arc_traversal.arcrole"></a>`arcrole` | `string option` |  |
| <a name="fld-arc_traversal.title"></a>`title` | `string option` |  |
| <a name="fld-arc_traversal.show"></a>`show` | `show option` |  |
| <a name="fld-arc_traversal.actuate"></a>`actuate` | `actuate option` |  |

### <a name="type-extended_link"></a>`extended_link`

```sml
type extended_link = {
  role : string option,
  title : string option,
  locators : {label : string option, href : string, role : string option, title : string option} list,
  resources : {label : string option, role : string option, title : string option} list,
  arcs : arc_traversal list,
  baseUri : Uri.t option,
  element : XmlName.qname
}
```

An extracted XLink extended link with its direct locator, resource and arc
children, inherited `xml:base` URI and carrying element QName.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extended_link.role"></a>`role` | `string option` |  |
| <a name="fld-extended_link.title"></a>`title` | `string option` |  |
| <a name="fld-extended_link.locators"></a>`locators` | `{label : string option, href : string, role : string option, title : string option} list` |  |
| <a name="fld-extended_link.resources"></a>`resources` | `{label : string option, role : string option, title : string option} list` |  |
| <a name="fld-extended_link.arcs"></a>`arcs` | `arc_traversal list` |  |
| <a name="fld-extended_link.baseuri"></a>`baseUri` | `Uri.t option` |  |
| <a name="fld-extended_link.element"></a>`element` | `XmlName.qname` |  |

### <a name="type-endpoint"></a>`endpoint`

```sml
datatype endpoint =
    RemoteEndpoint of {label : string option, href : string, role : string option, title : string option}
  | LocalEndpoint of {label : string option, role : string option, title : string option}
```

A participating endpoint of an extended link: either a remote locator or a
local resource.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-remoteendpoint"></a>`RemoteEndpoint` | `{label : string option, href : string, role : string option, title : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-remoteendpoint.label"></a>`label` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-remoteendpoint.href"></a>`href` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-remoteendpoint.role"></a>`role` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-remoteendpoint.title"></a>`title` | `string option` |  |
| <a name="con-localendpoint"></a>`LocalEndpoint` | `{label : string option, role : string option, title : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-localendpoint.label"></a>`label` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-localendpoint.role"></a>`role` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-localendpoint.title"></a>`title` | `string option` |  |

### <a name="type-traversal"></a>`traversal`

```sml
type traversal = {
  arc : arc_traversal,
  from : endpoint,
  to : endpoint
}
```

A resolved traversal connecting a starting endpoint to an ending endpoint
under a specific arc of an extended link.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traversal.arc"></a>`arc` | `arc_traversal` |  |
| <a name="fld-traversal.from"></a>`from` | `endpoint` |  |
| <a name="fld-traversal.to"></a>`to` | `endpoint` |  |

### <a name="type-link"></a>`link`

```sml
datatype link =
    SimpleLink of simple_link
  | ExtendedLink of extended_link
```

A top-level or nested link extracted from an XML document or stream.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-simplelink"></a>`SimpleLink` | `simple_link` |  |
| <a name="con-extendedlink"></a>`ExtendedLink` | `extended_link` |  |

### <a name="exn-xlinkerror"></a>`XLinkError`

```sml
exception XLinkError of {code : string, message : string, span : XmlPos.span option}
```

Raised by [`extractDocument`](#val-extractdocument) and [`extractStream`](#val-extractstream) on malformed XLink
attributes, missing required attributes, or duplicate arc pairs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xlinkerror.code"></a>`code` | `string` |  |
| <a name="fld-xlinkerror.message"></a>`message` | `string` |  |
| <a name="fld-xlinkerror.span"></a>`span` | `XmlPos.span option` |  |

### <a name="val-extractdocument"></a>`extractDocument`

```sml
val extractDocument : Xml.document -> link list
```

`extractDocument doc` extracts all XLink simple and extended links from
`doc` in document start-element order.

**Raises** [`XLinkError`](#exn-xlinkerror) if an element has an invalid `xlink:type`,
`xlink:show`, `xlink:actuate`, non-NCName label/from/to, a locator
missing `xlink:href`, or duplicate `(from, to)` arc pairs in an extended
link.

**Example** `case extractDocument (Xml.parse "<a xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:href=\"https://example.org/\"/>") of [SimpleLink s] => #href s = SOME "https://example.org/" | _ => false`

### <a name="val-extractstream"></a>`extractStream`

```sml
val extractStream : XmlStream.reader -> link list
```

`extractStream r` extracts all XLink simple and extended links from pull
reader `r` in document start-element order.

**Raises** [`XLinkError`](#exn-xlinkerror) with the offending element span on malformed XLink
attributes, a locator missing `xlink:href`, or duplicate `(from, to)` arc
pairs in an extended link.

**Example** `extractStream (XmlStream.fromString XmlConfig.default "<a xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:href=\"u\"/>") = extractDocument (Xml.parse "<a xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:href=\"u\"/>")`

### <a name="val-validatedocument"></a>`validateDocument`

```sml
val validateDocument : Xml.document -> {code : string, message : string} list
```

`validateDocument doc` checks all XLink 1.1 attribute and structural
constraints on `doc` and returns every violation as `{code, message}`.

**Example** `null (validateDocument (Xml.parse "<a xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:href=\"https://example.org/\" xl:show=\"new\"/>"))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validatedocument.code"></a>`code` | `string` |  |
| <a name="fld-validatedocument.message"></a>`message` | `string` |  |

### <a name="val-resolvehref"></a>`resolveHref`

```sml
val resolveHref : Uri.t option * string -> Uri.t option
```

`resolveHref (baseUri, href)` resolves IRI reference `href` against
optional `baseUri`, returning `NONE` if `href` is not a valid RFC 3987 IRI.

**Example** `Option.map Uri.toString (resolveHref (SOME (Uri.parse (Uri.Rfc3987, "https://example.org/a/b.xml")), "../c.xml")) = SOME "https://example.org/c.xml"`

### <a name="val-resolvearcs"></a>`resolveArcs`

```sml
val resolveArcs : extended_link -> traversal list
```

`resolveArcs ext` resolves all traversal arcs of extended link `ext` into
concrete `(from, to)` endpoint pairs per XLink 1.1 section 5.1.3.

Omitted `from` or `to` labels match all participating locators and
resources of `ext` in document order.

**Example** `case extractDocument (Xml.parse "<e xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:type=\"extended\"><l xl:type=\"locator\" xl:href=\"u\" xl:label=\"a\"/><r xl:type=\"resource\" xl:label=\"b\"/><a xl:type=\"arc\" xl:from=\"b\" xl:to=\"a\"/></e>") of [ExtendedLink e] => List.length (resolveArcs e) = 1 | _ => false`

---

<sub>Generated by runedoc from lib/xlink/xlink\_sig.sml; do not edit.</sub>
