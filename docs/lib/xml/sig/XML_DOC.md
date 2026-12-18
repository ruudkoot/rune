# signature XML_DOC

[XML](../README.md) &rsaquo; XML and Web &rsaquo; **XML_DOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/xml/xml\_doc\_sig.sml](../../../../lib/xml/xml_doc_sig.sml) |

## Synopsis

```sml
signature XML_DOC
structure XmlDoc :> XML_DOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XmlDoc`](../str/XmlDoc.md) |  | [lib/xml/xml\_doc.sml](../../../../lib/xml/xml_doc.sml) |

Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff
editing of XML documents (`XmlDoc.toString (XmlDoc.parse s) = s` on zero
edits).

Untouched elements, attributes, quote styles (`"` vs `'`), entity
references, character references, comments, processing instructions,
CDATA sections, DOCTYPE internal subsets, whitespace, indentation, and
CRLF/LF line endings are preserved verbatim across surgical updates.

## Contents

[Parsing &amp; construction](#parsing--construction) &middot;
[Projection, queries &amp; rendering](#projection-queries--rendering) &middot;
[Surgical minimal-diff edits](#surgical-minimal-diff-edits) &middot;
[Atomic file persistence](#atomic-file-persistence)

## Interface

<pre>
signature XML_DOC =
sig
  type <a href="#type-doc">doc</a>
  type <a href="#type-path">path</a> = int list
  type <a href="#type-diff_stats">diff_stats</a> = {
    <a href="#fld-diff_stats.totalbytes">totalBytes</a> : int,
    <a href="#fld-diff_stats.preservedbytes">preservedBytes</a> : int,
    <a href="#fld-diff_stats.rewrittennodes">rewrittenNodes</a> : int,
    <a href="#fld-diff_stats.insertednodes">insertedNodes</a> : int,
    <a href="#fld-diff_stats.deletednodes">deletedNodes</a> : int
  }
  val <a href="#val-parse">parse</a> : string -&gt; doc
  val <a href="#val-parsewith">parseWith</a> : XmlConfig.config -&gt; string -&gt; doc
  val <a href="#val-parsebytes">parseBytes</a> : XmlConfig.config -&gt; Word8Vector.vector -&gt; doc
  val <a href="#val-parsefile">parseFile</a> : XmlConfig.config -&gt; string -&gt; doc
  val <a href="#val-fromdocument">fromDocument</a> : Xml.write_config -&gt; Xml.document -&gt; doc
  val <a href="#val-todocument">toDocument</a> : doc -&gt; Xml.document
  val <a href="#val-tostring">toString</a> : doc -&gt; string
  val <a href="#val-tobytes">toBytes</a> : doc -&gt; Word8Vector.vector
  val <a href="#val-diffstats">diffStats</a> : doc -&gt; diff_stats
  val <a href="#val-findbyid">findById</a> : doc * string -&gt; path option
  val <a href="#val-findelements">findElements</a> : doc * {<a href="#fld-findelements.uri">uri</a> : string option, <a href="#fld-findelements.localname">localName</a> : string} -&gt; path list
  val <a href="#val-setattr">setAttr</a> : doc * path * XmlName.qname * string -&gt; doc
  val <a href="#val-removeattr">removeAttr</a> : doc * path * XmlName.qname -&gt; doc
  val <a href="#val-settext">setText</a> : doc * path * string -&gt; doc
  val <a href="#val-appendchild">appendChild</a> : doc * path * Xml.node -&gt; doc
  val <a href="#val-prependchild">prependChild</a> : doc * path * Xml.node -&gt; doc
  val <a href="#val-insertbefore">insertBefore</a> : doc * path * Xml.node -&gt; doc
  val <a href="#val-insertafter">insertAfter</a> : doc * path * Xml.node -&gt; doc
  val <a href="#val-replacenode">replaceNode</a> : doc * path * Xml.node -&gt; doc
  val <a href="#val-deletenode">deleteNode</a> : doc * path -&gt; doc
  val <a href="#val-writefile">writeFile</a> : string -&gt; doc -&gt; unit
  val <a href="#val-updatefile">updateFile</a> : XmlConfig.config -&gt; string -&gt; (doc -&gt; doc) -&gt; diff_stats
end
</pre>

### <a name="type-doc"></a>`doc`

```sml
type doc
```

Immutable lossless XML Concrete Syntax Tree.

### <a name="type-path"></a>`path`

```sml
type path = int list
```

0-based child-element index path from the root element (`[]` is root).

### <a name="type-diff_stats"></a>`diff_stats`

```sml
type diff_stats = {
  totalBytes : int,
  preservedBytes : int,
  rewrittenNodes : int,
  insertedNodes : int,
  deletedNodes : int
}
```

Uniform diff summary reporting preserved-vs-rewritten bytes and node counts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diff_stats.totalbytes"></a>`totalBytes` | `int` |  |
| <a name="fld-diff_stats.preservedbytes"></a>`preservedBytes` | `int` |  |
| <a name="fld-diff_stats.rewrittennodes"></a>`rewrittenNodes` | `int` |  |
| <a name="fld-diff_stats.insertednodes"></a>`insertedNodes` | `int` |  |
| <a name="fld-diff_stats.deletednodes"></a>`deletedNodes` | `int` |  |

## Parsing &amp; construction

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> doc
```

`parse s` parses a lossless XML CST from `s` under [`XmlConfig.default`](../sig/XML_CONFIG.md#val-default).

Satisfies `toString (parse s) = s` verbatim on zero edits.

**Example** `let val s = "<root a='1'>\n  <!-- keep -->\n  <item xml:id=\"x\">hi</item>\n</root>\n" in XmlDoc.toString (XmlDoc.parse s) = s end`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : XmlConfig.config -> string -> doc
```

`parseWith cfg s` parses a lossless XML CST under `cfg`.

**Raises** [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) on any well-formedness, namespace, validity,
or resource-limit violation.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : XmlConfig.config -> Word8Vector.vector -> doc
```

`parseBytes cfg bytes` parses a lossless XML CST from raw `bytes`,
preserving leading BOM and character encoding on zero-edit [`toBytes`](#val-tobytes).

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : XmlConfig.config -> string -> doc
```

`parseFile cfg path` reads and parses a lossless XML CST from `path` via
[`FileIo`](../../io/str/FileIo.md).

### <a name="val-fromdocument"></a>`fromDocument`

```sml
val fromDocument : Xml.write_config -> Xml.document -> doc
```

`fromDocument wcfg doc` constructs a fresh `doc` formatted via
`Xml.write wcfg doc`.

## Projection, queries &amp; rendering

### <a name="val-todocument"></a>`toDocument`

```sml
val toDocument : doc -> Xml.document
```

`toDocument d` projects `d` to its current logical [`Xml.document`](../sig/XML.md#type-document).

### <a name="val-tostring"></a>`toString`

```sml
val toString : doc -> string
```

`toString d` renders `d` as UTF-8 text, copying untouched spans verbatim.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : doc -> Word8Vector.vector
```

`toBytes d` renders `d` as raw bytes (preserving BOM and encoding when
originally parsed from bytes).

### <a name="val-diffstats"></a>`diffStats`

```sml
val diffStats : doc -> diff_stats
```

`diffStats d` reports preserved-vs-rewritten byte and node counts for `d`.

### <a name="val-findbyid"></a>`findById`

```sml
val findById : doc * string -> path option
```

`findById (d, id)` returns the element path of the first element in `d`
carrying `id` or `xml:id` equal to `id`, or `NONE`.

### <a name="val-findelements"></a>`findElements`

```sml
val findElements : doc * {uri : string option, localName : string} -> path list
```

`findElements (d, {uri, localName})` returns paths of all elements in `d`
matching expanded name `(uri, localName)` in document order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findelements.uri"></a>`uri` | `string option` |  |
| <a name="fld-findelements.localname"></a>`localName` | `string` |  |

## Surgical minimal-diff edits

### <a name="val-setattr"></a>`setAttr`

```sml
val setAttr : doc * path * XmlName.qname * string -> doc
```

`setAttr (d, p, qname, value)` sets or updates attribute `qname` on `p`.

Preserves quote style when updating and keeps all other attributes and
elements verbatim.

**Raises** [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) (`Serialization`) if `p` is invalid or `qname`
/ `value` is illegal XML.

### <a name="val-removeattr"></a>`removeAttr`

```sml
val removeAttr : doc * path * XmlName.qname -> doc
```

`removeAttr (d, p, qname)` removes attribute `qname` from the element at `p`.

### <a name="val-settext"></a>`setText`

```sml
val setText : doc * path * string -> doc
```

`setText (d, p, text)` replaces the content inside element `p` with
escaped text `text`.

### <a name="val-appendchild"></a>`appendChild`

```sml
val appendChild : doc * path * Xml.node -> doc
```

`appendChild (d, p, node)` appends `node` as the last child of element `p`
(materializing `<e/>` to `<e>...</e>` when needed).

### <a name="val-prependchild"></a>`prependChild`

```sml
val prependChild : doc * path * Xml.node -> doc
```

`prependChild (d, p, node)` prepends `node` as the first child of element `p`.

### <a name="val-insertbefore"></a>`insertBefore`

```sml
val insertBefore : doc * path * Xml.node -> doc
```

`insertBefore (d, p, node)` inserts `node` immediately before element `p`.

**Raises** [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) (`Serialization`) at root path `[]`.

### <a name="val-insertafter"></a>`insertAfter`

```sml
val insertAfter : doc * path * Xml.node -> doc
```

`insertAfter (d, p, node)` inserts `node` immediately after element `p`.

**Raises** [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) (`Serialization`) at root path `[]`.

### <a name="val-replacenode"></a>`replaceNode`

```sml
val replaceNode : doc * path * Xml.node -> doc
```

`replaceNode (d, p, node)` replaces the element at `p` with `node`.

**Raises** [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) (`Serialization`) if `p = []` and `node` is not an `Element`.

### <a name="val-deletenode"></a>`deleteNode`

```sml
val deleteNode : doc * path -> doc
```

`deleteNode (d, p)` removes the element at `p` cleanly.

**Raises** [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) (`Serialization`) at root path `[]`.

## Atomic file persistence

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> doc -> unit
```

`writeFile path d` atomically writes `toBytes d` to `path` via
[`FileIo.writeBytesAtomic`](../../io/sig/FILE_IO.md#val-writebytesatomic).

### <a name="val-updatefile"></a>`updateFile`

```sml
val updateFile : XmlConfig.config -> string -> (doc -> doc) -> diff_stats
```

`updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
and atomically writes back only when modified, returning [`diffStats`](#val-diffstats).

---

<sub>Generated by runedoc from lib/xml/xml\_doc\_sig.sml; do not edit.</sub>
