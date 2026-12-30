# signature XDM_SERIALIZE

[XDM](../README.md) &rsaquo; XML and Web &rsaquo; **XDM_SERIALIZE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/xdm/xdm\_serialize\_sig.sml](../../../../lib/xdm/xdm_serialize_sig.sml) |

## Synopsis

```sml
signature XDM_SERIALIZE
structure XdmSerialize :> XDM_SERIALIZE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XdmSerialize`](../str/XdmSerialize.md) |  | [lib/xdm/xdm\_serialize.sml](../../../../lib/xdm/xdm_serialize.sml) |

XSLT and XQuery Serialization 3.1 across all six standard output methods.

Implements sequence normalization, character maps, Unicode normalization
(`NFC`/`NFD`/`fully-normalized`), target character encoding with numeric
character reference fallback and optional BOM, and the `xml`, `xhtml`,
`html` (4.01 and 5.0), `text`, `json` and `adaptive` output methods.

## Interface

<pre>
signature XDM_SERIALIZE =
sig
  datatype <a href="#type-method">method</a> = <a href="#con-xml">Xml</a> | <a href="#con-xhtml">Xhtml</a> | <a href="#con-html">Html</a> | <a href="#con-text">Text</a> | <a href="#con-json">Json</a> | <a href="#con-adaptive">Adaptive</a>
  type <a href="#type-params">params</a>
  val <a href="#val-default">default</a> : params
  val <a href="#val-withmethod">withMethod</a> : method -&gt; params -&gt; params
  val <a href="#val-withversion">withVersion</a> : string -&gt; params -&gt; params
  val <a href="#val-withhtmlversion">withHtmlVersion</a> : string -&gt; params -&gt; params
  val <a href="#val-withencoding">withEncoding</a> : Encoding.scheme -&gt; params -&gt; params
  val <a href="#val-withindent">withIndent</a> : bool -&gt; params -&gt; params
  val <a href="#val-withomitxmldecl">withOmitXmlDecl</a> : bool -&gt; params -&gt; params
  val <a href="#val-withstandalone">withStandalone</a> : bool option -&gt; params -&gt; params
  val <a href="#val-withdoctype">withDoctype</a> : {<a href="#fld-withdoctype.publicid">publicId</a> : string option, <a href="#fld-withdoctype.systemid">systemId</a> : string option} option -&gt; params -&gt; params
  val <a href="#val-withcdataelements">withCdataElements</a> : XmlName.qname list -&gt; params -&gt; params
  val <a href="#val-withsuppressindentation">withSuppressIndentation</a> : XmlName.qname list -&gt; params -&gt; params
  val <a href="#val-withcharactermap">withCharacterMap</a> : (int * string) list -&gt; params -&gt; params
  val <a href="#val-withitemseparator">withItemSeparator</a> : string option -&gt; params -&gt; params
  val <a href="#val-withallowduplicatenames">withAllowDuplicateNames</a> : bool -&gt; params -&gt; params
  val <a href="#val-withnormalizationform">withNormalizationForm</a> : string option -&gt; params -&gt; params
  val <a href="#val-withbyteordermark">withByteOrderMark</a> : bool -&gt; params -&gt; params
  val <a href="#val-withundeclareprefixes">withUndeclarePrefixes</a> : bool -&gt; params -&gt; params
  val <a href="#val-withincludecontenttype">withIncludeContentType</a> : bool -&gt; params -&gt; params
  val <a href="#val-withjsonnodeoutputmethod">withJsonNodeOutputMethod</a> : method -&gt; params -&gt; params
  val <a href="#val-methodfromstring">methodFromString</a> : string -&gt; method option
  val <a href="#val-applyparam">applyParam</a> : (string * string) * params -&gt; params
  val <a href="#val-frompairs">fromPairs</a> : (string * string) list -&gt; params
  exception <a href="#exn-serializationerror">SerializationError</a> of {<a href="#fld-serializationerror.code">code</a> : string, <a href="#fld-serializationerror.message">message</a> : string}
  val <a href="#val-serializestring">serializeString</a> : params -&gt; Xdm.seq -&gt; string
  val <a href="#val-serializebytes">serializeBytes</a> : params -&gt; Xdm.seq -&gt; Word8Vector.vector
  val <a href="#val-serializetostream">serializeToStream</a> : params * BinIO.outstream * Xdm.seq -&gt; unit
end
</pre>

### <a name="type-method"></a>`method`

```sml
datatype method = Xml | Xhtml | Html | Text | Json | Adaptive
```

The six W3C Serialization 3.1 output methods.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-xml"></a>`Xml` |  |  |
| <a name="con-xhtml"></a>`Xhtml` |  |  |
| <a name="con-html"></a>`Html` |  |  |
| <a name="con-text"></a>`Text` |  |  |
| <a name="con-json"></a>`Json` |  |  |
| <a name="con-adaptive"></a>`Adaptive` |  |  |

### <a name="type-params"></a>`params`

```sml
type params
```

Immutable serialization parameter bundle configured via `with*` modifiers.

### <a name="val-default"></a>`default`

```sml
val default : params
```

Default serialization parameters ([`Xml`](#con-xml), version `"1.0"`, UTF-8, unindented).

**Example** `serializeString (withOmitXmlDecl true default) (Xdm.singleton (Xdm.Node (Xdm.fromDocument (Xml.parse "<a/>")))) = "<a/>"`

### <a name="val-withmethod"></a>`withMethod`

```sml
val withMethod : method -> params -> params
```

`withMethod m p` sets the serialization output method to `m`.

**Example** `serializeString (withMethod Text default) (Xdm.fromList [Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "1")), Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Integer, "2"))]) = "1 2"`

### <a name="val-withversion"></a>`withVersion`

```sml
val withVersion : string -> params -> params
```

`withVersion v p` sets the output specification version (e.g. `"1.0"`, `"1.1"`).

### <a name="val-withhtmlversion"></a>`withHtmlVersion`

```sml
val withHtmlVersion : string -> params -> params
```

`withHtmlVersion v p` sets the HTML version for [`Html`](#con-html) and [`Xhtml`](#con-xhtml) (e.g. `"5.0"`, `"4.01"`).

### <a name="val-withencoding"></a>`withEncoding`

```sml
val withEncoding : Encoding.scheme -> params -> params
```

`withEncoding enc p` sets the target character encoding scheme.

### <a name="val-withindent"></a>`withIndent`

```sml
val withIndent : bool -> params -> params
```

`withIndent b p` enables or disables whitespace indentation of output.

### <a name="val-withomitxmldecl"></a>`withOmitXmlDecl`

```sml
val withOmitXmlDecl : bool -> params -> params
```

`withOmitXmlDecl b p` controls whether the XML declaration is omitted.

### <a name="val-withstandalone"></a>`withStandalone`

```sml
val withStandalone : bool option -> params -> params
```

`withStandalone s p` sets the `standalone` XML declaration flag (`SOME true/false` or `NONE`).

### <a name="val-withdoctype"></a>`withDoctype`

```sml
val withDoctype : {publicId : string option, systemId : string option} option -> params -> params
```

`withDoctype dt p` sets optional DOCTYPE public and system identifiers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withdoctype.publicid"></a>`publicId` | `string option` |  |
| <a name="fld-withdoctype.systemid"></a>`systemId` | `string option` |  |

### <a name="val-withcdataelements"></a>`withCdataElements`

```sml
val withCdataElements : XmlName.qname list -> params -> params
```

`withCdataElements qs p` lists element QNames whose text children use CDATA sections.

### <a name="val-withsuppressindentation"></a>`withSuppressIndentation`

```sml
val withSuppressIndentation : XmlName.qname list -> params -> params
```

`withSuppressIndentation qs p` lists element QNames exempt from indentation.

### <a name="val-withcharactermap"></a>`withCharacterMap`

```sml
val withCharacterMap : (int * string) list -> params -> params
```

`withCharacterMap pairs p` sets raw `(codePoint, replacement)` character-map entries.

### <a name="val-withitemseparator"></a>`withItemSeparator`

```sml
val withItemSeparator : string option -> params -> params
```

`withItemSeparator sep p` sets the separator inserted between serialized items.

### <a name="val-withallowduplicatenames"></a>`withAllowDuplicateNames`

```sml
val withAllowDuplicateNames : bool -> params -> params
```

`withAllowDuplicateNames b p` controls whether duplicate JSON object keys are permitted.

### <a name="val-withnormalizationform"></a>`withNormalizationForm`

```sml
val withNormalizationForm : string option -> params -> params
```

`withNormalizationForm nf p` sets Unicode normalization (`"NFC"`, `"NFD"`, `"NFKC"`, `"NFKD"`, `"fully-normalized"` or `"none"`).

### <a name="val-withbyteordermark"></a>`withByteOrderMark`

```sml
val withByteOrderMark : bool -> params -> params
```

`withByteOrderMark b p` controls whether [`serializeBytes`](#val-serializebytes) prepends a BOM.

### <a name="val-withundeclareprefixes"></a>`withUndeclarePrefixes`

```sml
val withUndeclarePrefixes : bool -> params -> params
```

`withUndeclarePrefixes b p` enables XML 1.1 `xmlns:p=""` prefix undeclaration.

### <a name="val-withincludecontenttype"></a>`withIncludeContentType`

```sml
val withIncludeContentType : bool -> params -> params
```

`withIncludeContentType b p` controls `<meta>` Content-Type injection in [`Xhtml`](#con-xhtml)/[`Html`](#con-html).

### <a name="val-withjsonnodeoutputmethod"></a>`withJsonNodeOutputMethod`

```sml
val withJsonNodeOutputMethod : method -> params -> params
```

`withJsonNodeOutputMethod m p` sets the output method used to serialize nodes inside [`Json`](#con-json).

### <a name="val-methodfromstring"></a>`methodFromString`

```sml
val methodFromString : string -> method option
```

`methodFromString s` parses a W3C Serialization 3.1 output method name case-insensitively.

Accepts `"xml"`, `"xhtml"`, `"html"`, `"text"`, `"json"`, or `"adaptive"`,
returning `NONE` if unrecognized.

**Example** `methodFromString "HTML" = SOME Html andalso methodFromString "unknown" = NONE`

### <a name="val-applyparam"></a>`applyParam`

```sml
val applyParam : (string * string) * params -> params
```

`applyParam ((name, value), p)` applies one W3C Serialization 3.1 parameter pair onto `p`.

Supports [`method`](#type-method), `version`, `html-version`, `encoding`, `indent`,
`omit-xml-declaration`, `standalone`, `doctype-public`, `doctype-system`,
`cdata-section-elements`, `suppress-indentation`, `item-separator`,
`allow-duplicate-names`, `normalization-form`, `byte-order-mark`,
`undeclare-prefixes`, `include-content-type`, `json-node-output-method`,
and `media-type`.

**Raises** [`SerializationError`](#exn-serializationerror) (`SEPM0016`, `SESU0007`) on invalid method,
boolean, or encoding values.

**Example** `serializeString (applyParam (("omit-xml-declaration", "yes"), default)) (Xdm.singleton (Xdm.Node (Xdm.fromDocument (Xml.parse "<a/>")))) = "<a/>"`

### <a name="val-frompairs"></a>`fromPairs`

```sml
val fromPairs : (string * string) list -> params
```

`fromPairs kvs` constructs a [`params`](#type-params) bundle by folding [`applyParam`](#val-applyparam) over
`kvs` starting from [`default`](#val-default).

**Raises** [`SerializationError`](#exn-serializationerror) (`SEPM0016`, `SESU0007`) on invalid parameter values.

**Example** `serializeString (fromPairs [("method", "xml"), ("omit-xml-declaration", "yes")]) (Xdm.singleton (Xdm.Node (Xdm.fromDocument (Xml.parse "<x/>")))) = "<x/>"`

### <a name="exn-serializationerror"></a>`SerializationError`

```sml
exception SerializationError of {code : string, message : string}
```

Raised on serialization parameter conflicts or unserializable items.

Carries standard W3C Serialization 3.1 error codes (`SENR0001`,
`SEPM0009`, `SEPM0010`, `SERE0003`, `SERE0006`, `SERE0008`, `SERE0012`,
`SERE0020`..`SERE0023`, `SESU0011`, `SESU0013`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-serializationerror.code"></a>`code` | `string` |  |
| <a name="fld-serializationerror.message"></a>`message` | `string` |  |

### <a name="val-serializestring"></a>`serializeString`

```sml
val serializeString : params -> Xdm.seq -> string
```

`serializeString p seq` serializes `seq` to a UTF-8 string under `p`.

**Raises** [`SerializationError`](#exn-serializationerror) on invalid parameters or unserializable items.

**Example** `serializeString (withMethod Json default) Xdm.empty = "null"`

### <a name="val-serializebytes"></a>`serializeBytes`

```sml
val serializeBytes : params -> Xdm.seq -> Word8Vector.vector
```

`serializeBytes p seq` serializes `seq` and encodes it under `#encoding` of `p`.

**Raises** [`SerializationError`](#exn-serializationerror) if serialization or target encoding fails.

### <a name="val-serializetostream"></a>`serializeToStream`

```sml
val serializeToStream : params * BinIO.outstream * Xdm.seq -> unit
```

`serializeToStream (p, outs, seq)` writes `serializeBytes p seq` to `outs`.

**Raises** [`SerializationError`](#exn-serializationerror) if serialization or target encoding fails.

---

<sub>Generated by runedoc from lib/xdm/xdm\_serialize\_sig.sml; do not edit.</sub>
