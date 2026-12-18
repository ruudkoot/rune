# signature XML_NAME

[XML](../README.md) &rsaquo; XML and Web &rsaquo; **XML_NAME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/xml/xml\_name\_sig.sml](../../../../lib/xml/xml_name_sig.sml) |

## Synopsis

```sml
signature XML_NAME
structure XmlName :> XML_NAME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XmlName`](../str/XmlName.md) |  | [lib/xml/xml\_name.sml](../../../../lib/xml/xml_name.sml) |

XML character classes, names and expanded QNames for XML 1.0 (Fifth
Edition), XML 1.1 (Second Edition) and Namespaces in XML 1.0 / 1.1.

XML 1.0 Fifth Edition unified `NameStartChar` and `NameChar` with XML 1.1,
so both versions share one 24-range name grammar while differing in [`Char`](../../basis/str/Char.md)
and `RestrictedChar`.

## Interface

<pre>
signature XML_NAME =
sig
  datatype <a href="#type-version">version</a> = <a href="#con-v1_0">V1_0</a> | <a href="#con-v1_1">V1_1</a>
  type <a href="#type-qname">qname</a> = {
    <a href="#fld-qname.uri">uri</a> : string option,
    <a href="#fld-qname.localname">localName</a> : string,
    <a href="#fld-qname.prefix">prefix</a> : string option
  }
  val <a href="#val-xmlnamespace">xmlNamespace</a> : string
  val <a href="#val-xmlnsnamespace">xmlnsNamespace</a> : string
  val <a href="#val-ischar">isChar</a> : version * int -&gt; bool
  val <a href="#val-isrestrictedchar">isRestrictedChar</a> : version * int -&gt; bool
  val <a href="#val-iswhitespace">isWhitespace</a> : int -&gt; bool
  val <a href="#val-isnamestartchar">isNameStartChar</a> : int -&gt; bool
  val <a href="#val-isnamechar">isNameChar</a> : int -&gt; bool
  val <a href="#val-isname">isName</a> : string -&gt; bool
  val <a href="#val-isnmtoken">isNmtoken</a> : string -&gt; bool
  val <a href="#val-isncname">isNCName</a> : string -&gt; bool
  val <a href="#val-splitqname">splitQName</a> : string -&gt; (string option * string) option
  val <a href="#val-equalexpanded">equalExpanded</a> : qname * qname -&gt; bool
  val <a href="#val-compareexpanded">compareExpanded</a> : qname * qname -&gt; order
  val <a href="#val-qualifiedname">qualifiedName</a> : qname -&gt; string
end
</pre>

### <a name="type-version"></a>`version`

```sml
datatype version = V1_0 | V1_1
```

XML specification version.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-v1_0"></a>`V1_0` |  |  |
| <a name="con-v1_1"></a>`V1_1` |  |  |

### <a name="type-qname"></a>`qname`

```sml
type qname = {
  uri : string option,
  localName : string,
  prefix : string option
}
```

An Infoset / XDM expanded name retaining its lexical prefix.

Two expanded names identify the same element or attribute when their
`uri` and `localName` agree ([`equalExpanded`](#val-equalexpanded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qname.uri"></a>`uri` | `string option` |  |
| <a name="fld-qname.localname"></a>`localName` | `string` |  |
| <a name="fld-qname.prefix"></a>`prefix` | `string option` |  |

### <a name="val-xmlnamespace"></a>`xmlNamespace`

```sml
val xmlNamespace : string
```

The reserved namespace URI bound to the `xml` prefix.

**Example** `xmlNamespace = "http://www.w3.org/XML/1998/namespace"`

### <a name="val-xmlnsnamespace"></a>`xmlnsNamespace`

```sml
val xmlnsNamespace : string
```

The reserved namespace URI associated with the `xmlns` prefix.

**Example** `xmlnsNamespace = "http://www.w3.org/2000/xmlns/"`

### <a name="val-ischar"></a>`isChar`

```sml
val isChar : version * int -> bool
```

`isChar (v, cp)` is whether scalar value `cp` matches production `[2] Char`
of version `v`.

**Example** `not (isChar (V1_0, 1)) andalso isChar (V1_1, 1) andalso not (isChar (V1_1, 0))`

### <a name="val-isrestrictedchar"></a>`isRestrictedChar`

```sml
val isRestrictedChar : version * int -> bool
```

`isRestrictedChar (v, cp)` is whether `cp` is a `[2a] RestrictedChar`
of version `v`.

Always `false` in [`V1_0`](#con-v1_0); in [`V1_1`](#con-v1_1), C0 and C1 controls excluding TAB,
LF, CR and NEL, which may appear only via character references.

**Example** `not (isRestrictedChar (V1_0, 0x80)) andalso isRestrictedChar (V1_1, 0x80) andalso not (isRestrictedChar (V1_1, 0x85))`

### <a name="val-iswhitespace"></a>`isWhitespace`

```sml
val isWhitespace : int -> bool
```

`isWhitespace cp` is whether `cp` matches XML `[3] S` (`#x20`, `#x9`,
`#xD`, `#xA`).

**Example** `isWhitespace 0x20 andalso isWhitespace 0x09 andalso not (isWhitespace 0x0C)`

### <a name="val-isnamestartchar"></a>`isNameStartChar`

```sml
val isNameStartChar : int -> bool
```

`isNameStartChar cp` is whether `cp` matches XML 1.0 5e / 1.1 2e
`[4] NameStartChar`.

**Example** `isNameStartChar 0x3A andalso isNameStartChar 0x5F andalso not (isNameStartChar 0x30)`

### <a name="val-isnamechar"></a>`isNameChar`

```sml
val isNameChar : int -> bool
```

`isNameChar cp` is whether `cp` matches XML 1.0 5e / 1.1 2e `[4a] NameChar`.

**Example** `isNameChar 0x30 andalso isNameChar 0x2D andalso isNameChar 0xB7`

### <a name="val-isname"></a>`isName`

```sml
val isName : string -> bool
```

`isName s` is whether UTF-8 string `s` matches XML `[5] Name`.

**Example** `isName "a:b-1" andalso not (isName "1abc") andalso not (isName "")`

### <a name="val-isnmtoken"></a>`isNmtoken`

```sml
val isNmtoken : string -> bool
```

`isNmtoken s` is whether UTF-8 string `s` matches XML `[7] Nmtoken`.

**Example** `isNmtoken "123-abc" andalso not (isNmtoken "")`

### <a name="val-isncname"></a>`isNCName`

```sml
val isNCName : string -> bool
```

`isNCName s` is whether UTF-8 string `s` is a valid Namespaces `NCName`
(a `Name` containing no `':'`).

**Example** `isNCName "item_1" andalso not (isNCName "p:item")`

### <a name="val-splitqname"></a>`splitQName`

```sml
val splitQName : string -> (string option * string) option
```

`splitQName s` splits a valid Namespaces `QName` into
`SOME (prefixOpt, localName)`, or returns `NONE` if `s` is not a valid
`QName`.

**Example** `splitQName "svg:rect" = SOME (SOME "svg", "rect") andalso splitQName "rect" = SOME (NONE, "rect") andalso splitQName "a:b:c" = NONE`

### <a name="val-equalexpanded"></a>`equalExpanded`

```sml
val equalExpanded : qname * qname -> bool
```

`equalExpanded (a, b)` is whether `a` and `b` have the same namespace URI
and local name, ignoring `prefix`.

**Example** `equalExpanded ({uri = SOME "u", localName = "x", prefix = SOME "a"}, {uri = SOME "u", localName = "x", prefix = SOME "b"})`

### <a name="val-compareexpanded"></a>`compareExpanded`

```sml
val compareExpanded : qname * qname -> order
```

`compareExpanded (a, b)` orders `a` and `b` by `(uri, localName)`,
ignoring `prefix`.

### <a name="val-qualifiedname"></a>`qualifiedName`

```sml
val qualifiedName : qname -> string
```

`qualifiedName q` is `"prefix:localName"` when `prefix = SOME p`, or
`localName` when `prefix = NONE`.

**Example** `qualifiedName {uri = SOME "u", localName = "rect", prefix = SOME "svg"} = "svg:rect"`

---

<sub>Generated by runedoc from lib/xml/xml\_name\_sig.sml; do not edit.</sub>
