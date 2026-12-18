# signature RNG_DTD_COMPAT

[RELAX NG](../README.md) &rsaquo; XML and Web &rsaquo; **RNG_DTD_COMPAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/relaxng/rng\_dtd\_compat\_sig.sml](../../../../lib/relaxng/rng_dtd_compat_sig.sml) |

## Synopsis

```sml
signature RNG_DTD_COMPAT
structure RngDtdCompat :> RNG_DTD_COMPAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RngDtdCompat`](../str/RngDtdCompat.md) | OASIS RELAX NG DTD Compatibility 1.0 static compatibility checker and Infoset default-attribute augmenter (docs/plans/lib/relaxng.md, M6). | [lib/relaxng/rng\_dtd\_compat.sml](../../../../lib/relaxng/rng_dtd_compat.sml) |

OASIS RELAX NG DTD Compatibility 1.0 (`a:documentation`, `a:defaultValue`,
and `ID`/`IDREF`/`IDREFS`) static compatibility checker and [`XmlCursor`](../../xml/str/XmlCursor.md)\-based
Infoset augmenter.

## Interface

<pre>
signature RNG_DTD_COMPAT =
sig
  type <a href="#type-default_attr">default_attr</a> = {
    <a href="#fld-default_attr.elemuri">elemUri</a> : string,
    <a href="#fld-default_attr.elemlocal">elemLocal</a> : string,
    <a href="#fld-default_attr.attruri">attrUri</a> : string,
    <a href="#fld-default_attr.attrlocal">attrLocal</a> : string,
    <a href="#fld-default_attr.value">value</a> : string
  }
  type <a href="#type-compat_info">compat_info</a>
  val <a href="#val-empty">empty</a> : compat_info
  val <a href="#val-checkandextract">checkAndExtract</a> : RngDatatype.registry -&gt; RngAst.schema_doc -&gt; (compat_info, string list) Xsd.result
  val <a href="#val-checkwithconfig">checkWithConfig</a> : RngConfig.config -&gt; RngAst.schema_doc -&gt; (compat_info, string list) Xsd.result
  val <a href="#val-defaultattributes">defaultAttributes</a> : compat_info -&gt; default_attr list
  val <a href="#val-idkindfor">idKindFor</a> : compat_info -&gt; {
    <a href="#fld-idkindfor.elemuri">elemUri</a> : string,
    <a href="#fld-idkindfor.elemlocal">elemLocal</a> : string,
    <a href="#fld-idkindfor.attruri">attrUri</a> : string,
    <a href="#fld-idkindfor.attrlocal">attrLocal</a> : string
  } -&gt; RngDatatype.id_kind
  val <a href="#val-defaultsforelement">defaultsForElement</a> : compat_info -&gt; {<a href="#fld-defaultsforelement.uri">uri</a> : string, <a href="#fld-defaultsforelement.localname">localName</a> : string} -&gt; default_attr list
  val <a href="#val-augmentdocument">augmentDocument</a> : compat_info -&gt; Xml.document -&gt; Xml.document
end
</pre>

### <a name="type-default_attr"></a>`default_attr`

```sml
type default_attr = {
  elemUri : string,
  elemLocal : string,
  attrUri : string,
  attrLocal : string,
  value : string
}
```

A declared `a:defaultValue` attribute rule for an expanded element name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-default_attr.elemuri"></a>`elemUri` | `string` |  |
| <a name="fld-default_attr.elemlocal"></a>`elemLocal` | `string` |  |
| <a name="fld-default_attr.attruri"></a>`attrUri` | `string` |  |
| <a name="fld-default_attr.attrlocal"></a>`attrLocal` | `string` |  |
| <a name="fld-default_attr.value"></a>`value` | `string` |  |

### <a name="type-compat_info"></a>`compat_info`

```sml
type compat_info
```

Compiled DTD Compatibility metadata (`a:defaultValue` and `ID`/`IDREF`/`IDREFS` tables).

### <a name="val-empty"></a>`empty`

```sml
val empty : compat_info
```

Empty DTD Compatibility info with no default values or ID-typed attributes.

**Example** `null (defaultAttributes empty)`

### <a name="val-checkandextract"></a>`checkAndExtract`

```sml
val checkAndExtract : RngDatatype.registry -> RngAst.schema_doc -> (compat_info, string list) Xsd.result
```

`checkAndExtract reg doc` checks OASIS RELAX NG DTD Compatibility 1.0
rules for `doc` under datatype registry `reg`.

Simplifies `doc`, verifies `a:defaultValue` and `ID`/`IDREF`/`IDREFS`
static constraints, and returns `Xsd.Ok compat_info` or `Xsd.Err errors`.

**Example** `case checkAndExtract RngDatatype.defaultRegistry (RngXml.parseString "<element name=\"a\" xmlns=\"http://relaxng.org/ns/structure/1.0\" xmlns:a=\"http://relaxng.org/ns/compatibility/annotations/1.0\"><optional><attribute name=\"v\" a:defaultValue=\"1\"/></optional></element>") of Xsd.Ok ci => length (defaultAttributes ci) = 1 | Xsd.Err _ => false`

### <a name="val-checkwithconfig"></a>`checkWithConfig`

```sml
val checkWithConfig : RngConfig.config -> RngAst.schema_doc -> (compat_info, string list) Xsd.result
```

`checkWithConfig cfg doc` simplifies `doc` under full `cfg` (supporting
`<include>` and `<externalRef>` resolvers) and checks OASIS DTD Compatibility 1.0.

### <a name="val-defaultattributes"></a>`defaultAttributes`

```sml
val defaultAttributes : compat_info -> default_attr list
```

`defaultAttributes info` returns all statically checked `a:defaultValue` rules.

### <a name="val-idkindfor"></a>`idKindFor`

```sml
val idKindFor : compat_info -> {
  elemUri : string,
  elemLocal : string,
  attrUri : string,
  attrLocal : string
} -> RngDatatype.id_kind
```

`idKindFor info {elemUri, elemLocal, attrUri, attrLocal}` returns the
DTD-Compatibility ID-type for the given element/attribute pair.

Returns `IdType`, `IdRefType`, `IdRefsType`, or `IdNone`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-idkindfor.elemuri"></a>`elemUri` | `string` |  |
| <a name="fld-idkindfor.elemlocal"></a>`elemLocal` | `string` |  |
| <a name="fld-idkindfor.attruri"></a>`attrUri` | `string` |  |
| <a name="fld-idkindfor.attrlocal"></a>`attrLocal` | `string` |  |

### <a name="val-defaultsforelement"></a>`defaultsForElement`

```sml
val defaultsForElement : compat_info -> {uri : string, localName : string} -> default_attr list
```

`defaultsForElement info {uri, localName}` returns all `a:defaultValue`
entries applicable to element `(uri, localName)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultsforelement.uri"></a>`uri` | `string` |  |
| <a name="fld-defaultsforelement.localname"></a>`localName` | `string` |  |

### <a name="val-augmentdocument"></a>`augmentDocument`

```sml
val augmentDocument : compat_info -> Xml.document -> Xml.document
```

`augmentDocument info doc` returns a new [`Xml.document`](../../xml/sig/XML.md#type-document) with missing
`a:defaultValue` attributes inserted (`specified = false`) using [`XmlCursor`](../../xml/str/XmlCursor.md).

---

<sub>Generated by runedoc from lib/relaxng/rng\_dtd\_compat\_sig.sml; do not edit.</sub>
