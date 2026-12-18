# signature CSS_DOC

[CSS](../README.md) &rsaquo; XML and Web &rsaquo; **CSS_DOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/css/css\_doc\_sig.sml](../../../../lib/css/css_doc_sig.sml) |

## Synopsis

```sml
signature CSS_DOC
structure CssDoc : CSS_DOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CssDoc`](../str/CssDoc.md) |  | [lib/css/css\_doc.sml](../../../../lib/css/css_doc.sml) |

Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff
editing of CSS stylesheets (`CssDoc.toString (CssDoc.parse s) = s` on zero
edits).

Untouched rules, declarations, `/* ... */` comments, whitespace,
indentation, CRLF/LF line endings, and custom formatting are preserved
verbatim across surgical updates.

## Contents

[Parsing &amp; construction](#parsing--construction) &middot;
[Projection, inspection &amp; rendering](#projection-inspection--rendering) &middot;
[Surgical minimal-diff edits](#surgical-minimal-diff-edits) &middot;
[Atomic file persistence](#atomic-file-persistence)

## Interface

<pre>
signature CSS_DOC =
sig
  type <a href="#type-doc">doc</a>
  type <a href="#type-diff_stats">diff_stats</a> = {
    <a href="#fld-diff_stats.totalbytes">totalBytes</a> : int,
    <a href="#fld-diff_stats.preservedbytes">preservedBytes</a> : int,
    <a href="#fld-diff_stats.rewrittennodes">rewrittenNodes</a> : int,
    <a href="#fld-diff_stats.insertednodes">insertedNodes</a> : int,
    <a href="#fld-diff_stats.deletednodes">deletedNodes</a> : int
  }
  val <a href="#val-parse">parse</a> : string -&gt; doc
  val <a href="#val-parsewith">parseWith</a> : CssConfig.config -&gt; string -&gt; doc
  val <a href="#val-parsebytes">parseBytes</a> : CssConfig.config -&gt; Word8Vector.vector -&gt; doc
  val <a href="#val-parsefile">parseFile</a> : CssConfig.config -&gt; string -&gt; doc
  val <a href="#val-fromsheet">fromSheet</a> : CssConfig.emit_config -&gt; CssSheet.t -&gt; doc
  val <a href="#val-tosheet">toSheet</a> : doc -&gt; CssSheet.t
  val <a href="#val-tostring">toString</a> : doc -&gt; string
  val <a href="#val-tobytes">toBytes</a> : doc -&gt; Word8Vector.vector
  val <a href="#val-diffstats">diffStats</a> : doc -&gt; diff_stats
  val <a href="#val-rulecount">ruleCount</a> : doc -&gt; int
  val <a href="#val-getrule">getRule</a> : doc * int -&gt; CssSheet.sheet_item option
  val <a href="#val-findrules">findRules</a> : doc * string -&gt; int list
  val <a href="#val-setdeclaration">setDeclaration</a> : doc * int * string * string * bool -&gt; doc
  val <a href="#val-removedeclaration">removeDeclaration</a> : doc * int * string -&gt; doc
  val <a href="#val-appenditem">appendItem</a> : doc * CssSheet.sheet_item -&gt; doc
  val <a href="#val-removeitem">removeItem</a> : doc * int -&gt; doc
  val <a href="#val-writefile">writeFile</a> : string -&gt; doc -&gt; unit
  val <a href="#val-updatefile">updateFile</a> : CssConfig.config -&gt; string -&gt; (doc -&gt; doc) -&gt; diff_stats
end
</pre>

### <a name="type-doc"></a>`doc`

```sml
type doc
```

Immutable lossless CSS stylesheet Concrete Syntax Tree.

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

`parse s` parses a lossless CSS CST from `s` under [`CssConfig.default`](../sig/CSS_CONFIG.md#val-default).

Satisfies `toString (parse s) = s` verbatim on zero edits.

**Example** `let val s = "/* hdr */\na { color: red; }\n" in CssDoc.toString (CssDoc.parse s) = s end`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : CssConfig.config -> string -> doc
```

`parseWith cfg s` parses a lossless CSS CST under `cfg`.

**Raises** [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) on limit breach or strict syntax/selector errors.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : CssConfig.config -> Word8Vector.vector -> doc
```

`parseBytes cfg bytes` parses a lossless CSS CST from UTF-8 `bytes`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : CssConfig.config -> string -> doc
```

`parseFile cfg path` reads and parses a CSS CST from `path` via [`FileIo`](../../io/str/FileIo.md).

**Raises** [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) on I/O, limit, or strict parse errors.

### <a name="val-fromsheet"></a>`fromSheet`

```sml
val fromSheet : CssConfig.emit_config -> CssSheet.t -> doc
```

`fromSheet emit sheet` constructs a fresh [`doc`](#type-doc) formatted according to `emit`.

## Projection, inspection &amp; rendering

### <a name="val-tosheet"></a>`toSheet`

```sml
val toSheet : doc -> CssSheet.t
```

`toSheet d` projects `d` into a structured [`CssSheet.t`](../sig/CSS_SHEET.md#type-t).

### <a name="val-tostring"></a>`toString`

```sml
val toString : doc -> string
```

`toString d` renders `d` to CSS text, copying untouched spans verbatim.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : doc -> Word8Vector.vector
```

`toBytes d` renders `d` as UTF-8 bytes.

### <a name="val-diffstats"></a>`diffStats`

```sml
val diffStats : doc -> diff_stats
```

`diffStats d` reports preserved-vs-rewritten byte and node counts for `d`.

### <a name="val-rulecount"></a>`ruleCount`

```sml
val ruleCount : doc -> int
```

`ruleCount d` returns the number of top-level rule entries in `d`.

### <a name="val-getrule"></a>`getRule`

```sml
val getRule : doc * int -> CssSheet.sheet_item option
```

`getRule (d, idx)` returns the 0-based top-level [`CssSheet.sheet_item`](../sig/CSS_SHEET.md#type-sheet_item), or `NONE`.

### <a name="val-findrules"></a>`findRules`

```sml
val findRules : doc * string -> int list
```

`findRules (d, selectorText)` returns 0-based indices of top-level style rules
whose formatted or source selector equals `selectorText`.

## Surgical minimal-diff edits

### <a name="val-setdeclaration"></a>`setDeclaration`

```sml
val setDeclaration : doc * int * string * string * bool -> doc
```

`setDeclaration (d, ruleIdx, prop, valueText, important)` updates or adds
declaration `prop` in style rule `ruleIdx`.

Preserves all other rules, declarations, comments, and whitespace verbatim.

**Raises** [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) (`Syntax`) if `ruleIdx` is out of range or not a style rule.

### <a name="val-removedeclaration"></a>`removeDeclaration`

```sml
val removeDeclaration : doc * int * string -> doc
```

`removeDeclaration (d, ruleIdx, prop)` removes declaration `prop` from top-level
style rule `ruleIdx`.

### <a name="val-appenditem"></a>`appendItem`

```sml
val appendItem : doc * CssSheet.sheet_item -> doc
```

`appendItem (d, item)` appends a [`CssSheet.sheet_item`](../sig/CSS_SHEET.md#type-sheet_item) to the end of `d`.

### <a name="val-removeitem"></a>`removeItem`

```sml
val removeItem : doc * int -> doc
```

`removeItem (d, idx)` removes the 0-based top-level item `idx` from `d`.

## Atomic file persistence

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> doc -> unit
```

`writeFile path d` atomically writes `d` to `path` via [`FileIo.writeBytesAtomic`](../../io/sig/FILE_IO.md#val-writebytesatomic).

### <a name="val-updatefile"></a>`updateFile`

```sml
val updateFile : CssConfig.config -> string -> (doc -> doc) -> diff_stats
```

`updateFile cfg path f` parses `path` under `cfg`, applies `f`, and commits atomically.

---

<sub>Generated by runedoc from lib/css/css\_doc\_sig.sml; do not edit.</sub>
