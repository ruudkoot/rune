# signature HTML_DOC

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; **HTML_DOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/html/html\_doc\_sig.sml](../../../../lib/html/html_doc_sig.sml) |

## Synopsis

```sml
signature HTML_DOC
structure HtmlDoc :> HTML_DOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HtmlDoc`](../str/HtmlDoc.md) |  | [lib/html/html\_doc.sml](../../../../lib/html/html_doc.sml) |

Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff
editing of HTML documents (`HtmlDoc.toString (HtmlDoc.parse s) = s` on zero
edits).

Untouched elements, attributes, quote styles (`"` vs `'`), unquoted
attributes, minimized boolean attributes, character references, comments,
processing instructions, DOCTYPE declarations, whitespace, indentation, and
CRLF/LF line endings are preserved verbatim across surgical updates.

## Contents

[Parsing &amp; construction](#parsing--construction) &middot;
[Projection, queries &amp; rendering](#projection-queries--rendering) &middot;
[Surgical minimal-diff edits](#surgical-minimal-diff-edits) &middot;
[Atomic file persistence](#atomic-file-persistence)

## Interface

<pre>
signature HTML_DOC =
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
  val <a href="#val-parsewith">parseWith</a> : HtmlConfig.config -&gt; string -&gt; doc
  val <a href="#val-parsebytes">parseBytes</a> : HtmlConfig.config -&gt; Word8Vector.vector -&gt; doc
  val <a href="#val-parsefile">parseFile</a> : HtmlConfig.config -&gt; string -&gt; doc
  val <a href="#val-fromdocument">fromDocument</a> : Html.write_config -&gt; Html.document -&gt; doc
  val <a href="#val-todocument">toDocument</a> : doc -&gt; Html.document
  val <a href="#val-tostring">toString</a> : doc -&gt; string
  val <a href="#val-tobytes">toBytes</a> : doc -&gt; Word8Vector.vector
  val <a href="#val-diffstats">diffStats</a> : doc -&gt; diff_stats
  val <a href="#val-findbyid">findById</a> : doc * string -&gt; path option
  val <a href="#val-findelements">findElements</a> : doc * string -&gt; path list
  val <a href="#val-setattr">setAttr</a> : doc * path * string * string -&gt; doc
  val <a href="#val-removeattr">removeAttr</a> : doc * path * string -&gt; doc
  val <a href="#val-settext">setText</a> : doc * path * string -&gt; doc
  val <a href="#val-appendchild">appendChild</a> : doc * path * Html.node -&gt; doc
  val <a href="#val-prependchild">prependChild</a> : doc * path * Html.node -&gt; doc
  val <a href="#val-insertbefore">insertBefore</a> : doc * path * Html.node -&gt; doc
  val <a href="#val-insertafter">insertAfter</a> : doc * path * Html.node -&gt; doc
  val <a href="#val-replacenode">replaceNode</a> : doc * path * Html.node -&gt; doc
  val <a href="#val-deletenode">deleteNode</a> : doc * path -&gt; doc
  val <a href="#val-writefile">writeFile</a> : string -&gt; doc -&gt; unit
  val <a href="#val-updatefile">updateFile</a> : HtmlConfig.config -&gt; string -&gt; (doc -&gt; doc) -&gt; diff_stats
end
</pre>

### <a name="type-doc"></a>`doc`

```sml
type doc
```

Immutable lossless HTML Concrete Syntax Tree.

### <a name="type-path"></a>`path`

```sml
type path = int list
```

0-based child-element index path from the governing root element (`[]` is
the document's primary element).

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

`parse s` parses a lossless HTML CST from `s` under [`HtmlConfig.default`](../sig/HTML_CONFIG.md#val-default).

Satisfies `toString (parse s) = s` verbatim on zero edits.

**Example** `let val s = "<!DOCTYPE html>\n<div id=\"x\" disabled>\n  <!-- keep -->\n  <p class='hi'>hello</p>\n</div>\n" in HtmlDoc.toString (HtmlDoc.parse s) = s end`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : HtmlConfig.config -> string -> doc
```

`parseWith cfg s` parses a lossless HTML CST under `cfg`.

**Raises** [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) when strict errors or resource limits are
exceeded.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : HtmlConfig.config -> Word8Vector.vector -> doc
```

`parseBytes cfg bytes` parses a lossless HTML CST from raw `bytes`,
preserving original bytes on zero-edit [`toBytes`](#val-tobytes).

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : HtmlConfig.config -> string -> doc
```

`parseFile cfg path` reads and parses a lossless HTML CST from `path` via
[`FileIo`](../../io/str/FileIo.md), honoring `maxInputBytes`.

### <a name="val-fromdocument"></a>`fromDocument`

```sml
val fromDocument : Html.write_config -> Html.document -> doc
```

`fromDocument wcfg doc` constructs a fresh `doc` formatted via
`Html.write wcfg doc`.

## Projection, queries &amp; rendering

### <a name="val-todocument"></a>`toDocument`

```sml
val toDocument : doc -> Html.document
```

`toDocument d` projects `d` to its current logical [`Html.document`](../sig/HTML.md#type-document).

### <a name="val-tostring"></a>`toString`

```sml
val toString : doc -> string
```

`toString d` renders `d` as UTF-8 text, copying untouched spans verbatim.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : doc -> Word8Vector.vector
```

`toBytes d` renders `d` as raw bytes (preserving original bytes when
parsed from bytes and unedited, otherwise encoding via `#encoding`).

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
carrying an `id` attribute equal to `id`, or `NONE`.

### <a name="val-findelements"></a>`findElements`

```sml
val findElements : doc * string -> path list
```

`findElements (d, tag)` returns paths of all elements in `d` matching
`tag` ASCII case-insensitively in document order.

## Surgical minimal-diff edits

### <a name="val-setattr"></a>`setAttr`

```sml
val setAttr : doc * path * string * string -> doc
```

`setAttr (d, p, name, value)` sets or updates attribute `name` on element `p`.

Preserves quote style when updating and keeps all other attributes and
elements verbatim.

**Raises** [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) (`Serialization`) if `p` is invalid or `name`
is empty.

### <a name="val-removeattr"></a>`removeAttr`

```sml
val removeAttr : doc * path * string -> doc
```

`removeAttr (d, p, name)` removes attribute `name` from the element at `p`.

**Raises** [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) (`Serialization`) if `p` is invalid.

### <a name="val-settext"></a>`setText`

```sml
val setText : doc * path * string -> doc
```

`setText (d, p, text)` replaces the content inside element `p` with
escaped text `text` (raw text for raw-text elements).

**Raises** [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) (`Serialization`) if `p` is invalid or `p`
names a void element.

### <a name="val-appendchild"></a>`appendChild`

```sml
val appendChild : doc * path * Html.node -> doc
```

`appendChild (d, p, node)` appends `node` as the last child of element `p`.

**Raises** [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) (`Serialization`) if `p` is invalid or `p`
names a void element.

### <a name="val-prependchild"></a>`prependChild`

```sml
val prependChild : doc * path * Html.node -> doc
```

`prependChild (d, p, node)` prepends `node` as the first child of element `p`.

**Raises** [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) (`Serialization`) if `p` is invalid or `p`
names a void element.

### <a name="val-insertbefore"></a>`insertBefore`

```sml
val insertBefore : doc * path * Html.node -> doc
```

`insertBefore (d, p, node)` inserts `node` immediately before element `p`.

**Raises** [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) (`Serialization`) at root path `[]` or if `p`
is invalid.

### <a name="val-insertafter"></a>`insertAfter`

```sml
val insertAfter : doc * path * Html.node -> doc
```

`insertAfter (d, p, node)` inserts `node` immediately after element `p`.

**Raises** [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) (`Serialization`) at root path `[]` or if `p`
is invalid.

### <a name="val-replacenode"></a>`replaceNode`

```sml
val replaceNode : doc * path * Html.node -> doc
```

`replaceNode (d, p, node)` replaces the element at `p` with `node`.

**Raises** [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) (`Serialization`) if `p = []` and `node` is
not an [`Html.Element`](../sig/HTML.md#con-element), or if `p` is invalid.

### <a name="val-deletenode"></a>`deleteNode`

```sml
val deleteNode : doc * path -> doc
```

`deleteNode (d, p)` removes the element at `p` cleanly.

**Raises** [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) (`Serialization`) at root path `[]` or if `p`
is invalid.

## Atomic file persistence

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> doc -> unit
```

`writeFile path d` atomically writes `toBytes d` to `path` via
[`FileIo.writeBytesAtomic`](../../io/sig/FILE_IO.md#val-writebytesatomic).

### <a name="val-updatefile"></a>`updateFile`

```sml
val updateFile : HtmlConfig.config -> string -> (doc -> doc) -> diff_stats
```

`updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
and atomically writes back only when modified, returning [`diffStats`](#val-diffstats).

---

<sub>Generated by runedoc from lib/html/html\_doc\_sig.sml; do not edit.</sub>
