# signature OPC_MCE

[Open Packaging Conventions](../README.md) &rsaquo; Data formats &rsaquo; **OPC_MCE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/opc/opc\_mce\_sig.sml](../../../../lib/opc/opc_mce_sig.sml) |

## Synopsis

```sml
signature OPC_MCE
structure OpcMce :> OPC_MCE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OpcMce`](../str/OpcMce.md) | ISO/IEC 29500-3:2015 Markup Compatibility and Extensibility (MCE) tree and streaming preprocessor (docs/plans/lib/ooxml.md, M2). | [lib/opc/opc\_mce.sml](../../../../lib/opc/opc_mce.sml) |

ISO/IEC 29500-3:2015 Markup Compatibility and Extensibility (MCE)
non-destructive tree and bounded-memory streaming preprocessor.

Supports `mc:Ignorable`, `mc:ProcessContent` (qualified names and `prefix:*`
wildcards), `mc:MustUnderstand`, `mc:PreserveElements`, `mc:PreserveAttributes`,
and `<mc:AlternateContent>` / `<mc:Choice Requires="...">` / `<mc:Fallback>`.

## Interface

<pre>
signature OPC_MCE =
sig
  val <a href="#val-mcenamespace">mceNamespace</a> : string
  datatype <a href="#type-mce_error_kind">mce_error_kind</a> =
      <a href="#con-mustunderstandunsupported">MustUnderstandUnsupported</a> of string
    | <a href="#con-invalidalternatecontent">InvalidAlternateContent</a>
    | <a href="#con-invalidprefixlist">InvalidPrefixList</a> of string
    | <a href="#con-unboundprefix">UnboundPrefix</a> of string
    | <a href="#con-misplacedmceattribute">MisplacedMceAttribute</a> of string
  exception <a href="#exn-mceerror">MceError</a> of {
    <a href="#fld-mceerror.kind">kind</a> : mce_error_kind,
    <a href="#fld-mceerror.message">message</a> : string
  }
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.understoodnamespaces">understoodNamespaces</a> : string list,
    <a href="#fld-config.applicationdefinedextelements">applicationDefinedExtElements</a> : {uri : string, localName : string} list,
    <a href="#fld-config.preserveignorablewhenmarked">preserveIgnorableWhenMarked</a> : bool,
    <a href="#fld-config.strictstructuralchecks">strictStructuralChecks</a> : bool
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : string list -&gt; config
  val <a href="#val-preprocessdocument">preprocessDocument</a> : config -&gt; Xml.document -&gt; Xml.document
  val <a href="#val-preprocesselement">preprocessElement</a> : config * (string option * string) list -&gt; Xml.element -&gt; Xml.node list
  type <a href="#type-stream_reader">stream_reader</a>
  val <a href="#val-filterstream">filterStream</a> : config -&gt; XmlStream.reader -&gt; stream_reader
  val <a href="#val-nextevent">nextEvent</a> : stream_reader -&gt; (XmlStream.event * XmlPos.span) option
  val <a href="#val-foldstream">foldStream</a> : (XmlStream.event * XmlPos.span * 'a -&gt; 'a) -&gt; 'a -&gt; stream_reader -&gt; 'a
end
</pre>

### <a name="val-mcenamespace"></a>`mceNamespace`

```sml
val mceNamespace : string
```

MCE namespace URI: `"http://schemas.openxmlformats.org/markup-compatibility/2006"`.

### <a name="type-mce_error_kind"></a>`mce_error_kind`

```sml
datatype mce_error_kind =
    MustUnderstandUnsupported of string
  | InvalidAlternateContent
  | InvalidPrefixList of string
  | UnboundPrefix of string
  | MisplacedMceAttribute of string
```

Failure categories for ISO/IEC 29500-3 structural and compatibility checks.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mustunderstandunsupported"></a>`MustUnderstandUnsupported` | `string` |  |
| <a name="con-invalidalternatecontent"></a>`InvalidAlternateContent` |  |  |
| <a name="con-invalidprefixlist"></a>`InvalidPrefixList` | `string` |  |
| <a name="con-unboundprefix"></a>`UnboundPrefix` | `string` |  |
| <a name="con-misplacedmceattribute"></a>`MisplacedMceAttribute` | `string` |  |

### <a name="exn-mceerror"></a>`MceError`

```sml
exception MceError of {
  kind : mce_error_kind,
  message : string
}
```

Raised when `mc:MustUnderstand` requires an unsupported namespace or MCE
markup violates ISO/IEC 29500-3.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mceerror.kind"></a>`kind` | `mce_error_kind` |  |
| <a name="fld-mceerror.message"></a>`message` | `string` |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  understoodNamespaces : string list,
  applicationDefinedExtElements : {uri : string, localName : string} list,
  preserveIgnorableWhenMarked : bool,
  strictStructuralChecks : bool
}
```

Preprocessor configuration naming understood namespaces and preservation behavior.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.understoodnamespaces"></a>`understoodNamespaces` | `string list` |  |
| <a name="fld-config.applicationdefinedextelements"></a>`applicationDefinedExtElements` | `{uri : string, localName : string} list` |  |
| <a name="fld-config.preserveignorablewhenmarked"></a>`preserveIgnorableWhenMarked` | `bool` |  |
| <a name="fld-config.strictstructuralchecks"></a>`strictStructuralChecks` | `bool` |  |

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : string list -> config
```

`defaultConfig understood` constructs an ISO/IEC 29500-3 config for `understood` namespace URIs.

**Example** `length (#understoodNamespaces (defaultConfig ["urn:a"])) = 1`

### <a name="val-preprocessdocument"></a>`preprocessDocument`

```sml
val preprocessDocument : config -> Xml.document -> Xml.document
```

`preprocessDocument cfg doc` returns a new [`Xml.document`](../../xml/sig/XML.md#type-document) with MCE
evaluated non-destructively (leaving `doc` untouched).

**Example** `let val d = Xml.parse "<r xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" xmlns:x=\"urn:x\" mc:Ignorable=\"x\"><x:drop/><keep/></r>" in length (Xml.childElements (#root (preprocessDocument (defaultConfig []) d))) = 1 end`

### <a name="val-preprocesselement"></a>`preprocessElement`

```sml
val preprocessElement : config * (string option * string) list -> Xml.element -> Xml.node list
```

`preprocessElement (cfg, inheritedNs) elem` evaluates MCE on subtree `elem`
given inherited `(prefixOpt, uri)` namespace bindings.

### <a name="type-stream_reader"></a>`stream_reader`

```sml
type stream_reader
```

Bounded-memory streaming MCE pull reader wrapping [`XmlStream.reader`](../../xml/sig/XML_STREAM.md#type-reader).

### <a name="val-filterstream"></a>`filterStream`

```sml
val filterStream : config -> XmlStream.reader -> stream_reader
```

`filterStream cfg reader` wraps `reader` in an \$O(\\text{depth})\$-memory MCE stream filter.

### <a name="val-nextevent"></a>`nextEvent`

```sml
val nextEvent : stream_reader -> (XmlStream.event * XmlPos.span) option
```

`nextEvent sr` returns the next MCE-preprocessed `(event, span)`, or `NONE` at EOF.

### <a name="val-foldstream"></a>`foldStream`

```sml
val foldStream : (XmlStream.event * XmlPos.span * 'a -> 'a) -> 'a -> stream_reader -> 'a
```

`foldStream f init sr` folds `f (ev, span, acc)` over every filtered event of `sr`.

---

<sub>Generated by runedoc from lib/opc/opc\_mce\_sig.sml; do not edit.</sub>
