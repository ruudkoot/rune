# signature XML_BUILD

[XML](../README.md) &rsaquo; XML and Web &rsaquo; **XML_BUILD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/xml/xml\_build\_sig.sml](../../../../lib/xml/xml_build_sig.sml) |

## Synopsis

```sml
signature XML_BUILD
structure XmlBuild :> XML_BUILD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XmlBuild`](../str/XmlBuild.md) |  | [lib/xml/xml\_build.sml](../../../../lib/xml/xml_build.sml) |

Validating SML '97 combinators for constructing well-formed XML documents
and fragments.

Every constructor checks XML name, namespace, comment, PI and character
invariants (raising [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) with `Serialization` on violation)
and coalesces adjacent [`Xml.Text`](../sig/XML.md#con-text) nodes so serialized output is guaranteed
well-formed.

## Interface

<pre>
signature XML_BUILD =
sig
  datatype <a href="#type-attr_item">attr_item</a> =
      <a href="#con-attr">Attr</a> of Xml.attribute
    | <a href="#con-nsdecl">NsDecl</a> of XmlStream.ns_decl
  val <a href="#val-uname">uname</a> : string -&gt; XmlName.qname
  val <a href="#val-qname">qname</a> : {<a href="#fld-qname.uri">uri</a> : string option, <a href="#fld-qname.prefix">prefix</a> : string option, <a href="#fld-qname.localname">localName</a> : string} -&gt; XmlName.qname
  val <a href="#val-ns">ns</a> : {<a href="#fld-ns.prefix">prefix</a> : string option, <a href="#fld-ns.uri">uri</a> : string} -&gt; {
    decl : attr_item,
    qname : string -&gt; XmlName.qname,
    el : string -&gt; attr_item list -&gt; Xml.node list -&gt; Xml.element,
    node : string -&gt; attr_item list -&gt; Xml.node list -&gt; Xml.node,
    attr : string * string -&gt; attr_item
  }
  val <a href="#val-attr">attr</a> : string * string -&gt; attr_item
  val <a href="#val-attrq">attrQ</a> : XmlName.qname * string -&gt; attr_item
  val <a href="#val-xmlns">xmlns</a> : string -&gt; attr_item
  val <a href="#val-xmlnsprefix">xmlnsPrefix</a> : string * string -&gt; attr_item
  val <a href="#val-xmllang">xmlLang</a> : string -&gt; attr_item
  val <a href="#val-xmlspace">xmlSpace</a> : bool -&gt; attr_item
  val <a href="#val-xmlbase">xmlBase</a> : string -&gt; attr_item
  val <a href="#val-xmlid">xmlId</a> : string -&gt; attr_item
  val <a href="#val-el">el</a> : string -&gt; attr_item list -&gt; Xml.node list -&gt; Xml.element
  val <a href="#val-elq">elQ</a> : XmlName.qname -&gt; attr_item list -&gt; Xml.node list -&gt; Xml.element
  val <a href="#val-node">node</a> : Xml.element -&gt; Xml.node
  val <a href="#val-txt">txt</a> : string -&gt; Xml.node
  val <a href="#val-inttext">intText</a> : int -&gt; Xml.node
  val <a href="#val-comment">comment</a> : string -&gt; Xml.node
  val <a href="#val-pi">pi</a> : string * string -&gt; Xml.node
  val <a href="#val-frag">frag</a> : Xml.node list -&gt; Xml.node list
  val <a href="#val-doc">doc</a> : Xml.element -&gt; Xml.document
  val <a href="#val-docwith">docWith</a> : {
    <a href="#fld-docwith.version">version</a> : XmlName.version,
    <a href="#fld-docwith.standalone">standalone</a> : bool option,
    <a href="#fld-docwith.prolog">prolog</a> : Xml.prolog_item list,
    <a href="#fld-docwith.doctype">doctype</a> : Xml.doctype_decl option,
    <a href="#fld-docwith.epilog">epilog</a> : Xml.prolog_item list
  } -&gt; Xml.element -&gt; Xml.document
end
</pre>

### <a name="type-attr_item"></a>`attr_item`

```sml
datatype attr_item =
    Attr of Xml.attribute
  | NsDecl of XmlStream.ns_decl
```

Unified attribute or namespace-declaration item for element combinators.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-attr"></a>`Attr` | `Xml.attribute` |  |
| <a name="con-nsdecl"></a>`NsDecl` | `XmlStream.ns_decl` |  |

### <a name="val-uname"></a>`uname`

```sml
val uname : string -> XmlName.qname
```

`uname localName` constructs an unprefixed, unnamespaced [`XmlName.qname`](../sig/XML_NAME.md#type-qname).

**Example** `#localName (uname "item") = "item"`

### <a name="val-qname"></a>`qname`

```sml
val qname : {uri : string option, prefix : string option, localName : string} -> XmlName.qname
```

`qname {uri, prefix, localName}` constructs a validated [`XmlName.qname`](../sig/XML_NAME.md#type-qname).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qname.uri"></a>`uri` | `string option` |  |
| <a name="fld-qname.prefix"></a>`prefix` | `string option` |  |
| <a name="fld-qname.localname"></a>`localName` | `string` |  |

### <a name="val-ns"></a>`ns`

```sml
val ns : {prefix : string option, uri : string} -> {
  decl : attr_item,
  qname : string -> XmlName.qname,
  el : string -> attr_item list -> Xml.node list -> Xml.element,
  node : string -> attr_item list -> Xml.node list -> Xml.node,
  attr : string * string -> attr_item
}
```

`ns {prefix, uri}` returns a scoped namespace builder factory (`decl`,
[`qname`](#val-qname), [`el`](#val-el), [`node`](#val-node), [`attr`](#val-attr)) bound to `prefix` and `uri`.

**Example** `let val svg = ns {prefix = NONE, uri = "http://www.w3.org/2000/svg"} in #uri (#name (#el svg "svg" [#decl svg] [])) = SOME "http://www.w3.org/2000/svg" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ns.prefix"></a>`prefix` | `string option` |  |
| <a name="fld-ns.uri"></a>`uri` | `string` |  |

### <a name="val-attr"></a>`attr`

```sml
val attr : string * string -> attr_item
```

`attr (name, value)` constructs an unnamespaced attribute item.

### <a name="val-attrq"></a>`attrQ`

```sml
val attrQ : XmlName.qname * string -> attr_item
```

`attrQ (q, value)` constructs an attribute item with expanded name `q`.

### <a name="val-xmlns"></a>`xmlns`

```sml
val xmlns : string -> attr_item
```

`xmlns uri` constructs a default namespace declaration (`xmlns="uri"`).

### <a name="val-xmlnsprefix"></a>`xmlnsPrefix`

```sml
val xmlnsPrefix : string * string -> attr_item
```

`xmlnsPrefix (prefix, uri)` constructs a prefixed namespace declaration
(`xmlns:prefix="uri"`).

### <a name="val-xmllang"></a>`xmlLang`

```sml
val xmlLang : string -> attr_item
```

`xmlLang lang` constructs an `xml:lang` attribute item.

### <a name="val-xmlspace"></a>`xmlSpace`

```sml
val xmlSpace : bool -> attr_item
```

`xmlSpace preserve` constructs `xml:space="preserve"` when `true`, or
`xml:space="default"` when `false`.

### <a name="val-xmlbase"></a>`xmlBase`

```sml
val xmlBase : string -> attr_item
```

`xmlBase uri` constructs an `xml:base` attribute item.

### <a name="val-xmlid"></a>`xmlId`

```sml
val xmlId : string -> attr_item
```

`xmlId id` constructs a validated `xml:id` attribute item ([`XmlDtd.Id`](../sig/XML_DTD.md#con-id)).

### <a name="val-el"></a>`el`

```sml
val el : string -> attr_item list -> Xml.node list -> Xml.element
```

`el name attrs children` builds an unnamespaced [`Xml.element`](../sig/XML.md#type-element), coalescing
adjacent [`Text`](../../basis/str/Text.md) children.

**Example** `Xml.toString (doc (el "a" [attr ("x", "1")] [txt "hi"])) = "<a x=\"1\">hi</a>"`

### <a name="val-elq"></a>`elQ`

```sml
val elQ : XmlName.qname -> attr_item list -> Xml.node list -> Xml.element
```

`elQ q attrs children` builds an [`Xml.element`](../sig/XML.md#type-element) with expanded name `q`.

### <a name="val-node"></a>`node`

```sml
val node : Xml.element -> Xml.node
```

`node e` wraps element `e` as `Xml.Element e`.

### <a name="val-txt"></a>`txt`

```sml
val txt : string -> Xml.node
```

`txt s` constructs a validated `Xml.Text s` node.

### <a name="val-inttext"></a>`intText`

```sml
val intText : int -> Xml.node
```

`intText n` constructs `Xml.Text (Int.toString n)` with ASCII `-` for
negative integers.

**Example** `intText ~42 = Xml.Text "-42"`

### <a name="val-comment"></a>`comment`

```sml
val comment : string -> Xml.node
```

`comment s` constructs a validated `Xml.Comment s` node (rejecting `"--"`
and trailing `"-"`).

### <a name="val-pi"></a>`pi`

```sml
val pi : string * string -> Xml.node
```

`pi (target, data)` constructs a validated [`Xml.PI`](../sig/XML.md#con-pi) node (rejecting
reserved `"xml"` targets and `"?>"` in `data`).

### <a name="val-frag"></a>`frag`

```sml
val frag : Xml.node list -> Xml.node list
```

`frag nodes` coalesces adjacent [`Xml.Text`](../sig/XML.md#con-text) nodes and drops empty `Xml.Text ""`.

**Example** `frag [txt "a", txt "", txt "b"] = [Xml.Text "ab"]`

### <a name="val-doc"></a>`doc`

```sml
val doc : Xml.element -> Xml.document
```

`doc root` wraps `root` in a default XML 1.0 [`Xml.document`](../sig/XML.md#type-document).

### <a name="val-docwith"></a>`docWith`

```sml
val docWith : {
  version : XmlName.version,
  standalone : bool option,
  prolog : Xml.prolog_item list,
  doctype : Xml.doctype_decl option,
  epilog : Xml.prolog_item list
} -> Xml.element -> Xml.document
```

`docWith opts root` wraps `root` in an [`Xml.document`](../sig/XML.md#type-document) with explicit
version, standalone flag, prolog, DOCTYPE and epilog.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-docwith.version"></a>`version` | `XmlName.version` |  |
| <a name="fld-docwith.standalone"></a>`standalone` | `bool option` |  |
| <a name="fld-docwith.prolog"></a>`prolog` | `Xml.prolog_item list` |  |
| <a name="fld-docwith.doctype"></a>`doctype` | `Xml.doctype_decl option` |  |
| <a name="fld-docwith.epilog"></a>`epilog` | `Xml.prolog_item list` |  |

---

<sub>Generated by runedoc from lib/xml/xml\_build\_sig.sml; do not edit.</sub>
