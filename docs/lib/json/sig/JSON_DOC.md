# signature JSON_DOC

[JSON](../README.md) &rsaquo; Data formats &rsaquo; **JSON_DOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/json/json\_doc\_sig.sml](../../../../lib/json/json_doc_sig.sml) |

## Synopsis

```sml
signature JSON_DOC
structure JsonDoc :> JSON_DOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`JsonDoc`](../str/JsonDoc.md) |  | [lib/json/json\_doc.sml](../../../../lib/json/json_doc.sml) |

Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff updates
of RFC 8259 JSON, JSONC (such as tsconfig and settings files), and JSON5.

Untouched values, whitespace, indentation, key order, numeric spellings,
unicode escapes, trailing commas, CRLF/LF endings, and `//`/`/* */` comments
re-emit verbatim (`JsonDoc.toString (JsonDoc.parse s) = s`).

## Contents

[Parsing &amp; construction](#parsing--construction) &middot;
[Projection &amp; querying](#projection--querying) &middot;
[Surgical minimal-diff updates &amp; lossless RFC 6902/7396 patching](#surgical-minimal-diff-updates--lossless-rfc-69027396-patching) &middot;
[JSONC / JSON5 comment helpers](#jsonc--json5-comment-helpers) &middot;
[Rendering &amp; atomic file persistence](#rendering--atomic-file-persistence)

## Interface

<pre>
signature JSON_DOC =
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
  val <a href="#val-parsewith">parseWith</a> : JsonConfig.config -&gt; string -&gt; doc
  val <a href="#val-parsebytes">parseBytes</a> : JsonConfig.config -&gt; Word8Vector.vector -&gt; doc
  val <a href="#val-parsefile">parseFile</a> : JsonConfig.config -&gt; string -&gt; doc
  val <a href="#val-fromvalue">fromValue</a> : JsonConfig.emit_config -&gt; Json.value -&gt; doc
  val <a href="#val-tovalue">toValue</a> : doc -&gt; Json.value
  val <a href="#val-get">get</a> : doc * JsonPointer.pointer -&gt; Json.value option
  val <a href="#val-exists">exists</a> : doc * JsonPointer.pointer -&gt; bool
  val <a href="#val-keys">keys</a> : doc * JsonPointer.pointer -&gt; string list
  val <a href="#val-set">set</a> : doc * JsonPointer.pointer * Json.value -&gt; doc
  val <a href="#val-modify">modify</a> : doc * JsonPointer.pointer * (Json.value -&gt; Json.value) -&gt; doc
  val <a href="#val-delete">delete</a> : doc * JsonPointer.pointer -&gt; doc
  val <a href="#val-insertbefore">insertBefore</a> : doc * JsonPointer.pointer * string * string * Json.value -&gt; doc
  val <a href="#val-insertafter">insertAfter</a> : doc * JsonPointer.pointer * string * string * Json.value -&gt; doc
  val <a href="#val-renamekey">renameKey</a> : doc * JsonPointer.pointer * string * string -&gt; doc
  val <a href="#val-mergeobject">mergeObject</a> : doc * JsonPointer.pointer * (string * Json.value) list -&gt; doc
  val <a href="#val-appendarray">appendArray</a> : doc * JsonPointer.pointer * Json.value -&gt; doc
  val <a href="#val-prependarray">prependArray</a> : doc * JsonPointer.pointer * Json.value -&gt; doc
  val <a href="#val-insertarrayat">insertArrayAt</a> : doc * JsonPointer.pointer * int * Json.value -&gt; doc
  val <a href="#val-applypatch">applyPatch</a> : doc * JsonPatch.patch -&gt; doc
  val <a href="#val-applymergepatch">applyMergePatch</a> : doc * Json.value -&gt; doc
  val <a href="#val-headercomment">headerComment</a> : doc * JsonPointer.pointer -&gt; string option
  val <a href="#val-setheadercomment">setHeaderComment</a> : doc * JsonPointer.pointer * string option -&gt; doc
  val <a href="#val-inlinecomment">inlineComment</a> : doc * JsonPointer.pointer -&gt; string option
  val <a href="#val-setinlinecomment">setInlineComment</a> : doc * JsonPointer.pointer * string option -&gt; doc
  val <a href="#val-tostring">toString</a> : doc -&gt; string
  val <a href="#val-tobytes">toBytes</a> : doc -&gt; Word8Vector.vector
  val <a href="#val-diffstats">diffStats</a> : doc -&gt; diff_stats
  val <a href="#val-writefile">writeFile</a> : string -&gt; doc -&gt; unit
  val <a href="#val-updatefile">updateFile</a> : JsonConfig.config -&gt; string -&gt; (doc -&gt; doc) -&gt; diff_stats
end
</pre>

### <a name="type-doc"></a>`doc`

```sml
type doc
```

An immutable lossless CST for a JSON / JSONC / JSON5 document.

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

Diff summary reporting how much of the original source stayed verbatim.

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

`parse s` parses a lossless CST from `s` under [`JsonConfig.rfc8259`](../sig/JSON_CONFIG.md#val-rfc8259).

Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

**Example** `let val s = "{\n  \"a\": 1.00,\n  \"b\": [1, 2]\n}\n" in JsonDoc.toString (JsonDoc.parse s) = s end`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : JsonConfig.config -> string -> doc
```

`parseWith cfg s` parses a lossless CST under `cfg` (`rfc8259`, `jsonc`, or `json5`).

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : JsonConfig.config -> Word8Vector.vector -> doc
```

`parseBytes cfg bytes` parses a lossless CST from UTF-8 `bytes`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : JsonConfig.config -> string -> doc
```

`parseFile cfg path` reads and parses a lossless CST from `path`.

### <a name="val-fromvalue"></a>`fromValue`

```sml
val fromValue : JsonConfig.emit_config -> Json.value -> doc
```

`fromValue opts v` constructs a fresh [`doc`](#type-doc) formatted according to `opts`.

## Projection &amp; querying

### <a name="val-tovalue"></a>`toValue`

```sml
val toValue : doc -> Json.value
```

`toValue d` projects `d` into a [`Json.value`](../sig/JSON.md#type-value).

### <a name="val-get"></a>`get`

```sml
val get : doc * JsonPointer.pointer -> Json.value option
```

`get (d, p)` resolves RFC 6901 pointer `p` in `d`, returning `SOME v` or `NONE`.

### <a name="val-exists"></a>`exists`

```sml
val exists : doc * JsonPointer.pointer -> bool
```

`exists (d, p)` is `true` iff pointer `p` exists in `d`.

### <a name="val-keys"></a>`keys`

```sml
val keys : doc * JsonPointer.pointer -> string list
```

`keys (d, p)` returns the object keys at `p` in source order.

## Surgical minimal-diff updates &amp; lossless RFC 6902/7396 patching

### <a name="val-set"></a>`set`

```sml
val set : doc * JsonPointer.pointer * Json.value -> doc
```

`set (d, p, v)` updates or inserts `v` at pointer `p`, preserving untouched
siblings, indentation, inline comments, and trailing comma conventions.

### <a name="val-modify"></a>`modify`

```sml
val modify : doc * JsonPointer.pointer * (Json.value -> Json.value) -> doc
```

`modify (d, p, f)` replaces the existing value `v` at `p` with `f v`.

### <a name="val-delete"></a>`delete`

```sml
val delete : doc * JsonPointer.pointer -> doc
```

`delete (d, p)` removes the member or array element at `p` with clean comma fixup.

### <a name="val-insertbefore"></a>`insertBefore`

```sml
val insertBefore : doc * JsonPointer.pointer * string * string * Json.value -> doc
```

`insertBefore (d, objPtr, existingKey, newKey, v)` inserts `(newKey, v)`
directly before `existingKey` inside the object at `objPtr`.

### <a name="val-insertafter"></a>`insertAfter`

```sml
val insertAfter : doc * JsonPointer.pointer * string * string * Json.value -> doc
```

`insertAfter (d, objPtr, existingKey, newKey, v)` inserts `(newKey, v)`
directly after `existingKey` inside the object at `objPtr`.

### <a name="val-renamekey"></a>`renameKey`

```sml
val renameKey : doc * JsonPointer.pointer * string * string -> doc
```

`renameKey (d, objPtr, oldKey, newKey)` renames `oldKey` to `newKey` in place
without disturbing its value, indentation, or comments.

### <a name="val-mergeobject"></a>`mergeObject`

```sml
val mergeObject : doc * JsonPointer.pointer * (string * Json.value) list -> doc
```

`mergeObject (d, objPtr, entries)` updates existing keys in place and
appends new keys at the end of the object at `objPtr`.

### <a name="val-appendarray"></a>`appendArray`

```sml
val appendArray : doc * JsonPointer.pointer * Json.value -> doc
```

`appendArray (d, arrPtr, v)` appends `v` to the array at `arrPtr`.

### <a name="val-prependarray"></a>`prependArray`

```sml
val prependArray : doc * JsonPointer.pointer * Json.value -> doc
```

`prependArray (d, arrPtr, v)` prepends `v` to the array at `arrPtr`.

### <a name="val-insertarrayat"></a>`insertArrayAt`

```sml
val insertArrayAt : doc * JsonPointer.pointer * int * Json.value -> doc
```

`insertArrayAt (d, arrPtr, idx, v)` inserts `v` at index `idx` of `arrPtr`.

### <a name="val-applypatch"></a>`applyPatch`

```sml
val applyPatch : doc * JsonPatch.patch -> doc
```

`applyPatch (d, patch)` atomically applies an RFC 6902 JSON Patch directly
to `d`, preserving formatting and comments of every untouched node.

### <a name="val-applymergepatch"></a>`applyMergePatch`

```sml
val applyMergePatch : doc * Json.value -> doc
```

`applyMergePatch (d, mergePatch)` applies an RFC 7396 Merge Patch directly
to `d` while preserving untouched members and comments verbatim.

## JSONC / JSON5 comment helpers

### <a name="val-headercomment"></a>`headerComment`

```sml
val headerComment : doc * JsonPointer.pointer -> string option
```

`headerComment (d, p)` returns the comment block immediately preceding `p`.

### <a name="val-setheadercomment"></a>`setHeaderComment`

```sml
val setHeaderComment : doc * JsonPointer.pointer * string option -> doc
```

`setHeaderComment (d, p, c)` sets or removes a `//` header comment above `p`
(requires JSONC or JSON5 config).

### <a name="val-inlinecomment"></a>`inlineComment`

```sml
val inlineComment : doc * JsonPointer.pointer -> string option
```

`inlineComment (d, p)` returns the trailing `//` comment on the line of `p`.

### <a name="val-setinlinecomment"></a>`setInlineComment`

```sml
val setInlineComment : doc * JsonPointer.pointer * string option -> doc
```

`setInlineComment (d, p, c)` sets or removes a trailing `//` comment at `p`
(requires JSONC or JSON5 config).

## Rendering &amp; atomic file persistence

### <a name="val-tostring"></a>`toString`

```sml
val toString : doc -> string
```

`toString d` renders `d` as UTF-8 text, copying untouched spans verbatim.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : doc -> Word8Vector.vector
```

`toBytes d` renders `d` as UTF-8 bytes (preserving leading BOM if present).

### <a name="val-diffstats"></a>`diffStats`

```sml
val diffStats : doc -> diff_stats
```

`diffStats d` reports preserved-vs-rewritten byte and node counts for `d`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> doc -> unit
```

`writeFile path d` atomically writes `d` to `path` via a sibling temporary
file, [`BinIO.flushOut`](../../basis/sig/IMPERATIVE_IO.md#val-flushout), and [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename).

### <a name="val-updatefile"></a>`updateFile`

```sml
val updateFile : JsonConfig.config -> string -> (doc -> doc) -> diff_stats
```

`updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
and atomically writes back only if modified.

---

<sub>Generated by runedoc from lib/json/json\_doc\_sig.sml; do not edit.</sub>
