# signature TOML_DOC

[TOML](../README.md) &rsaquo; TOML &rsaquo; **TOML_DOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/toml/toml\_doc\_sig.sml](../../../../lib/toml/toml_doc_sig.sml) |

## Synopsis

```sml
signature TOML_DOC
structure TomlDoc :> TOML_DOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TomlDoc`](../str/TomlDoc.md) |  | [lib/toml/toml\_doc.sml](../../../../lib/toml/toml_doc.sml) |

Lossless dual physical/logical span-preserving Concrete Syntax Tree (CST) for
minimal-diff updates of TOML 1.1.0 and 1.0.0 files.

Untouched sections, entries, comments (header, section, inline, array-item,
multiline-inline-table, footer), blank lines, key quoting, string styles,
integer radices/underscores, and CRLF/LF line endings re-emit byte-for-byte
verbatim (`TomlDoc.toString (TomlDoc.parse s) = s`). Modified values and
inserted items match surrounding formatting cleanly.

## Contents

[Parsing &amp; construction](#parsing--construction) &middot;
[Projection &amp; querying](#projection--querying) &middot;
[Surgical minimal-diff value &amp; structure updates](#surgical-minimal-diff-value--structure-updates) &middot;
[Comment &amp; presentation style updates](#comment--presentation-style-updates) &middot;
[Rendering &amp; atomic file persistence](#rendering--atomic-file-persistence)

## Interface

<pre>
signature TOML_DOC =
sig
  type <a href="#type-doc">doc</a>
  datatype <a href="#type-table_form">table_form</a> =
      <a href="#con-standardheader">StandardHeader</a>
    | <a href="#con-dottedkeys">DottedKeys</a>
    | <a href="#con-inlinetable">InlineTable</a>
    | <a href="#con-multilineinlinetable">MultilineInlineTable</a>
  datatype <a href="#type-array_layout">array_layout</a> =
      <a href="#con-singleline">SingleLine</a>
    | <a href="#con-multiline">MultiLine</a>
  type <a href="#type-diff_stats">diff_stats</a> = {
    <a href="#fld-diff_stats.totalbytes">totalBytes</a> : int,
    <a href="#fld-diff_stats.preservedbytes">preservedBytes</a> : int,
    <a href="#fld-diff_stats.rewrittenitems">rewrittenItems</a> : int,
    <a href="#fld-diff_stats.inserteditems">insertedItems</a> : int,
    <a href="#fld-diff_stats.deleteditems">deletedItems</a> : int
  }
  val <a href="#val-parse">parse</a> : string -&gt; doc
  val <a href="#val-parsewith">parseWith</a> : TomlConfig.config -&gt; string -&gt; doc
  val <a href="#val-parsebytes">parseBytes</a> : TomlConfig.config -&gt; Word8Vector.vector -&gt; doc
  val <a href="#val-parsefile">parseFile</a> : TomlConfig.config -&gt; string -&gt; doc
  val <a href="#val-fromvalue">fromValue</a> : TomlConfig.emit_config -&gt; Toml.value -&gt; doc
  val <a href="#val-tovalue">toValue</a> : doc -&gt; Toml.value
  val <a href="#val-get">get</a> : doc * TomlPath.path -&gt; Toml.value option
  val <a href="#val-exists">exists</a> : doc * TomlPath.path -&gt; bool
  val <a href="#val-keys">keys</a> : doc * TomlPath.path -&gt; string list
  val <a href="#val-set">set</a> : doc * TomlPath.path * Toml.value -&gt; doc
  val <a href="#val-modify">modify</a> : doc * TomlPath.path * (Toml.value -&gt; Toml.value) -&gt; doc
  val <a href="#val-delete">delete</a> : doc * TomlPath.path -&gt; doc
  val <a href="#val-insertbefore">insertBefore</a> : doc * TomlPath.path * string * string * Toml.value -&gt; doc
  val <a href="#val-insertafter">insertAfter</a> : doc * TomlPath.path * string * string * Toml.value -&gt; doc
  val <a href="#val-renamekey">renameKey</a> : doc * TomlPath.path * string * string -&gt; doc
  val <a href="#val-mergetable">mergeTable</a> : doc * TomlPath.path * Toml.table -&gt; doc
  val <a href="#val-ensuretable">ensureTable</a> : doc * TomlPath.path * table_form -&gt; doc
  val <a href="#val-appendarray">appendArray</a> : doc * TomlPath.path * Toml.value -&gt; doc
  val <a href="#val-prependarray">prependArray</a> : doc * TomlPath.path * Toml.value -&gt; doc
  val <a href="#val-insertarrayat">insertArrayAt</a> : doc * TomlPath.path * int * Toml.value -&gt; doc
  val <a href="#val-appendtable">appendTable</a> : doc * TomlPath.path * Toml.table -&gt; doc
  val <a href="#val-deletetableat">deleteTableAt</a> : doc * TomlPath.path * int -&gt; doc
  val <a href="#val-headercomment">headerComment</a> : doc * TomlPath.path -&gt; string option
  val <a href="#val-setheadercomment">setHeaderComment</a> : doc * TomlPath.path * string option -&gt; doc
  val <a href="#val-inlinecomment">inlineComment</a> : doc * TomlPath.path -&gt; string option
  val <a href="#val-setinlinecomment">setInlineComment</a> : doc * TomlPath.path * string option -&gt; doc
  val <a href="#val-footercomment">footerComment</a> : doc -&gt; string option
  val <a href="#val-setfootercomment">setFooterComment</a> : doc * string option -&gt; doc
  val <a href="#val-setstringstyle">setStringStyle</a> : doc * TomlPath.path * TomlStream.string_style -&gt; doc
  val <a href="#val-setintradix">setIntRadix</a> : doc * TomlPath.path * TomlStream.int_radix -&gt; doc
  val <a href="#val-settableform">setTableForm</a> : doc * TomlPath.path * table_form -&gt; doc
  val <a href="#val-setarraylayout">setArrayLayout</a> : doc * TomlPath.path * array_layout -&gt; doc
  val <a href="#val-tostring">toString</a> : doc -&gt; string
  val <a href="#val-tobytes">toBytes</a> : doc -&gt; Word8Vector.vector
  val <a href="#val-diffstats">diffStats</a> : doc -&gt; diff_stats
  val <a href="#val-writefile">writeFile</a> : string -&gt; doc -&gt; unit
  val <a href="#val-updatefile">updateFile</a> : TomlConfig.config -&gt; string -&gt; (doc -&gt; doc) -&gt; diff_stats
end
</pre>

### <a name="type-doc"></a>`doc`

```sml
type doc
```

An immutable lossless CST for a TOML document.

### <a name="type-table_form"></a>`table_form`

```sml
datatype table_form =
    StandardHeader
  | DottedKeys
  | InlineTable
  | MultilineInlineTable
```

Physical presentation form of a table inside a TOML document.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-standardheader"></a>`StandardHeader` |  | `[a.b]` section block. |
| <a name="con-dottedkeys"></a>`DottedKeys` |  | `a.b.k = v` dotted-key entries in enclosing table. |
| <a name="con-inlinetable"></a>`InlineTable` |  | `{ k = v, ... }` single-line inline table. |
| <a name="con-multilineinlinetable"></a>`MultilineInlineTable` |  | TOML 1.1.0 multiline `{ \n  k = v,\n }` inline table. |

### <a name="type-array_layout"></a>`array_layout`

```sml
datatype array_layout =
    SingleLine
  | MultiLine
```

Physical presentation layout of an array literal.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-singleline"></a>`SingleLine` |  | `[1, 2, 3]` |
| <a name="con-multiline"></a>`MultiLine` |  | One element per indented line with trailing comma. |

### <a name="type-diff_stats"></a>`diff_stats`

```sml
type diff_stats = {
  totalBytes : int,
  preservedBytes : int,
  rewrittenItems : int,
  insertedItems : int,
  deletedItems : int
}
```

Diff summary reporting how much of the original source stayed verbatim.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diff_stats.totalbytes"></a>`totalBytes` | `int` |  |
| <a name="fld-diff_stats.preservedbytes"></a>`preservedBytes` | `int` |  |
| <a name="fld-diff_stats.rewrittenitems"></a>`rewrittenItems` | `int` |  |
| <a name="fld-diff_stats.inserteditems"></a>`insertedItems` | `int` |  |
| <a name="fld-diff_stats.deleteditems"></a>`deletedItems` | `int` |  |

## Parsing &amp; construction

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> doc
```

`parse s` parses a lossless CST from `s` under [`TomlConfig.default`](../sig/TOML_CONFIG.md#val-default).

Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) on syntax, UTF-8, provenance, or limit errors.

**Example** `let val s = "# header\n[pkg]\nname = \"rune\"  # inline\n" in TomlDoc.toString (TomlDoc.parse s) = s end`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : TomlConfig.config -> string -> doc
```

`parseWith cfg s` parses a lossless CST from `s` under `cfg`.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : TomlConfig.config -> Word8Vector.vector -> doc
```

`parseBytes cfg bytes` parses a lossless CST from UTF-8 `bytes`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : TomlConfig.config -> string -> doc
```

`parseFile cfg path` reads and parses a lossless CST from `path`.

### <a name="val-fromvalue"></a>`fromValue`

```sml
val fromValue : TomlConfig.emit_config -> Toml.value -> doc
```

`fromValue opts v` constructs a fresh [`doc`](#type-doc) formatted according to `opts`.

## Projection &amp; querying

### <a name="val-tovalue"></a>`toValue`

```sml
val toValue : doc -> Toml.value
```

`toValue d` resolves `d` into a [`Toml.value`](../sig/TOML.md#type-value) (`Table _`).

### <a name="val-get"></a>`get`

```sml
val get : doc * TomlPath.path -> Toml.value option
```

`get (d, p)` returns the resolved [`Toml.value`](../sig/TOML.md#type-value) at concrete path `p`, or `NONE`.

### <a name="val-exists"></a>`exists`

```sml
val exists : doc * TomlPath.path -> bool
```

`exists (d, p)` is `true` iff `p` resolves to a node in `d`.

### <a name="val-keys"></a>`keys`

```sml
val keys : doc * TomlPath.path -> string list
```

`keys (d, p)` returns the table keys at `p` in physical source order.

## Surgical minimal-diff value &amp; structure updates

### <a name="val-set"></a>`set`

```sml
val set : doc * TomlPath.path * Toml.value -> doc
```

`set (d, p, v)` updates or inserts `v` at concrete path `p`, preserving
untouched sections, key quoting, `=` spacing, and any inline comment.

**Raises** [`TomlPos.TomlError`](../sig/TOML_POS.md#exn-tomlerror) (`Path` or `Patch`) if an ancestor is not a
table/array or `p` is non-concrete.

### <a name="val-modify"></a>`modify`

```sml
val modify : doc * TomlPath.path * (Toml.value -> Toml.value) -> doc
```

`modify (d, p, f)` replaces the existing value `v` at `p` with `f v`.

### <a name="val-delete"></a>`delete`

```sml
val delete : doc * TomlPath.path -> doc
```

`delete (d, p)` deletes the key, table section, or array element at `p`.

### <a name="val-insertbefore"></a>`insertBefore`

```sml
val insertBefore : doc * TomlPath.path * string * string * Toml.value -> doc
```

`insertBefore (d, tblPath, existingKey, newKey, v)` inserts `(newKey, v)`
directly before `existingKey` inside the table at `tblPath`.

### <a name="val-insertafter"></a>`insertAfter`

```sml
val insertAfter : doc * TomlPath.path * string * string * Toml.value -> doc
```

`insertAfter (d, tblPath, existingKey, newKey, v)` inserts `(newKey, v)`
directly after `existingKey` inside the table at `tblPath`.

### <a name="val-renamekey"></a>`renameKey`

```sml
val renameKey : doc * TomlPath.path * string * string -> doc
```

`renameKey (d, tblPath, oldKey, newKey)` renames `oldKey` to `newKey` in
place without disturbing its value, indentation, or comments.

### <a name="val-mergetable"></a>`mergeTable`

```sml
val mergeTable : doc * TomlPath.path * Toml.table -> doc
```

`mergeTable (d, tblPath, entries)` updates existing keys in place and
appends new keys at the end of the table at `tblPath`.

### <a name="val-ensuretable"></a>`ensureTable`

```sml
val ensureTable : doc * TomlPath.path * table_form -> doc
```

`ensureTable (d, tblPath, form)` ensures a table exists at `tblPath`,
creating it in presentation `form` if absent.

### <a name="val-appendarray"></a>`appendArray`

```sml
val appendArray : doc * TomlPath.path * Toml.value -> doc
```

`appendArray (d, arrPath, v)` appends `v` to the array at `arrPath`.

### <a name="val-prependarray"></a>`prependArray`

```sml
val prependArray : doc * TomlPath.path * Toml.value -> doc
```

`prependArray (d, arrPath, v)` prepends `v` to the array at `arrPath`.

### <a name="val-insertarrayat"></a>`insertArrayAt`

```sml
val insertArrayAt : doc * TomlPath.path * int * Toml.value -> doc
```

`insertArrayAt (d, arrPath, idx, v)` inserts `v` at index `idx` of `arrPath`.

### <a name="val-appendtable"></a>`appendTable`

```sml
val appendTable : doc * TomlPath.path * Toml.table -> doc
```

`appendTable (d, aotPath, tbl)` appends a new `[[aotPath]]` table section
right after the existing array-of-tables block (or creates it if absent).

### <a name="val-deletetableat"></a>`deleteTableAt`

```sml
val deleteTableAt : doc * TomlPath.path * int -> doc
```

`deleteTableAt (d, aotPath, idx)` deletes element `idx` of an array of tables.

## Comment &amp; presentation style updates

### <a name="val-headercomment"></a>`headerComment`

```sml
val headerComment : doc * TomlPath.path -> string option
```

`headerComment (d, p)` returns the comment block immediately preceding `p`.

### <a name="val-setheadercomment"></a>`setHeaderComment`

```sml
val setHeaderComment : doc * TomlPath.path * string option -> doc
```

`setHeaderComment (d, p, c)` sets or removes the header comment above `p`.

### <a name="val-inlinecomment"></a>`inlineComment`

```sml
val inlineComment : doc * TomlPath.path -> string option
```

`inlineComment (d, p)` returns the trailing `# ...` comment on the line of `p`.

### <a name="val-setinlinecomment"></a>`setInlineComment`

```sml
val setInlineComment : doc * TomlPath.path * string option -> doc
```

`setInlineComment (d, p, c)` sets or removes the inline comment at `p`.

### <a name="val-footercomment"></a>`footerComment`

```sml
val footerComment : doc -> string option
```

`footerComment d` returns the trailing file-footer comment block of `d`.

### <a name="val-setfootercomment"></a>`setFooterComment`

```sml
val setFooterComment : doc * string option -> doc
```

`setFooterComment (d, c)` sets or removes the trailing file-footer comment.

### <a name="val-setstringstyle"></a>`setStringStyle`

```sml
val setStringStyle : doc * TomlPath.path * TomlStream.string_style -> doc
```

`setStringStyle (d, p, style)` changes the string presentation style at `p`.

### <a name="val-setintradix"></a>`setIntRadix`

```sml
val setIntRadix : doc * TomlPath.path * TomlStream.int_radix -> doc
```

`setIntRadix (d, p, radix)` changes the integer radix formatting at `p`.

### <a name="val-settableform"></a>`setTableForm`

```sml
val setTableForm : doc * TomlPath.path * table_form -> doc
```

`setTableForm (d, p, form)` converts the table at `p` to `form`.

### <a name="val-setarraylayout"></a>`setArrayLayout`

```sml
val setArrayLayout : doc * TomlPath.path * array_layout -> doc
```

`setArrayLayout (d, p, layout)` switches the array at `p` between
[`SingleLine`](#con-singleline) and [`MultiLine`](#con-multiline) layout.

## Rendering &amp; atomic file persistence

### <a name="val-tostring"></a>`toString`

```sml
val toString : doc -> string
```

`toString d` renders `d` as UTF-8 TOML, copying untouched spans verbatim.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : doc -> Word8Vector.vector
```

`toBytes d` renders `d` as UTF-8 bytes (preserving leading BOM if parsed with one).

### <a name="val-diffstats"></a>`diffStats`

```sml
val diffStats : doc -> diff_stats
```

`diffStats d` reports preserved-vs-rewritten byte and item counts for `d`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> doc -> unit
```

`writeFile path d` atomically writes `d` to `path` via sibling temp file,
[`Posix.IO.fsync`](../../basis/sig/POSIX_IO.md#val-fsync), and [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename).

### <a name="val-updatefile"></a>`updateFile`

```sml
val updateFile : TomlConfig.config -> string -> (doc -> doc) -> diff_stats
```

`updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
and atomically writes back only if modified.

---

<sub>Generated by runedoc from lib/toml/toml\_doc\_sig.sml; do not edit.</sub>
