# signature INI_DOC

[INI](../README.md) &rsaquo; INI &rsaquo; **INI_DOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/ini/ini\_doc\_sig.sml](../../../../lib/ini/ini_doc_sig.sml) |

## Synopsis

```sml
signature INI_DOC
structure IniDoc :> INI_DOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IniDoc`](../str/IniDoc.md) |  | [lib/ini/ini\_doc.sml](../../../../lib/ini/ini_doc.sml) |

Lossless dual physical/logical span-preserving Concrete Syntax Tree (CST) for
minimal-diff updates of real-world INI files across all supported dialects.

Untouched sections, entries, comments (file banner, section header, inline,
footer, and disabled `# key = val` / `; key = val` lines), blank lines,
indentation, `=` vs `:` delimiters, column alignment, quote styles,
multi-line continuations, split sections, BOMs, character encodings, and
CRLF/LF line endings re-emit byte-for-byte verbatim:
`IniDoc.toString (IniDoc.parse s) = s` and
`IniDoc.toBytes (IniDoc.parseBytes cfg b) = b`.

## Contents

[Parsing &amp; construction](#parsing--construction) &middot;
[Projection &amp; querying](#projection--querying) &middot;
[Surgical minimal-diff updates](#surgical-minimal-diff-updates) &middot;
[Comment &amp; disabled-entry (\`\# key = val\`) updates](#comment--disabled-entry--key--val-updates) &middot;
[Rendering &amp; atomic file persistence](#rendering--atomic-file-persistence)

## Interface

<pre>
signature INI_DOC =
sig
  type <a href="#type-doc">doc</a>
  type <a href="#type-diff_stats">diff_stats</a> = {
    <a href="#fld-diff_stats.totalbytes">totalBytes</a> : int,
    <a href="#fld-diff_stats.preservedbytes">preservedBytes</a> : int,
    <a href="#fld-diff_stats.rewrittenitems">rewrittenItems</a> : int,
    <a href="#fld-diff_stats.inserteditems">insertedItems</a> : int,
    <a href="#fld-diff_stats.deleteditems">deletedItems</a> : int
  }
  val <a href="#val-parse">parse</a> : string -&gt; doc
  val <a href="#val-parsewith">parseWith</a> : IniConfig.config -&gt; string -&gt; doc
  val <a href="#val-parsebytes">parseBytes</a> : IniConfig.config -&gt; Word8Vector.vector -&gt; doc
  val <a href="#val-parsefile">parseFile</a> : IniConfig.config -&gt; string -&gt; doc
  val <a href="#val-fromdocument">fromDocument</a> : IniConfig.emit_config -&gt; Ini.document -&gt; doc
  val <a href="#val-todocument">toDocument</a> : doc -&gt; Ini.document
  val <a href="#val-configof">configOf</a> : doc -&gt; IniConfig.config
  val <a href="#val-encodingof">encodingOf</a> : doc -&gt; {<a href="#fld-encodingof.scheme">scheme</a> : Encoding.scheme, <a href="#fld-encodingof.hasbom">hasBom</a> : bool}
  val <a href="#val-lineendingof">lineEndingOf</a> : doc -&gt; string
  val <a href="#val-get">get</a> : doc * IniPath.path -&gt; string option
  val <a href="#val-getall">getAll</a> : doc * IniPath.path -&gt; string list
  val <a href="#val-exists">exists</a> : doc * IniPath.path -&gt; bool
  val <a href="#val-sections">sections</a> : doc -&gt; Ini.section_key list
  val <a href="#val-keys">keys</a> : doc * Ini.section_key -&gt; string list
  val <a href="#val-set">set</a> : doc * Ini.section_key * string * string -&gt; doc
  val <a href="#val-setraw">setRaw</a> : doc * Ini.section_key * string * string -&gt; doc
  val <a href="#val-setat">setAt</a> : doc * IniPath.path * string -&gt; doc
  val <a href="#val-modify">modify</a> : doc * Ini.section_key * string * (string -&gt; string) -&gt; doc
  val <a href="#val-setall">setAll</a> : doc * Ini.section_key * string * string list -&gt; doc
  val <a href="#val-addentry">addEntry</a> : doc * Ini.section_key * string * string -&gt; doc
  val <a href="#val-delete">delete</a> : doc * IniPath.path -&gt; doc
  val <a href="#val-deleteall">deleteAll</a> : doc * Ini.section_key * string -&gt; doc
  val <a href="#val-insertbefore">insertBefore</a> : doc * Ini.section_key * string * string * string -&gt; doc
  val <a href="#val-insertafter">insertAfter</a> : doc * Ini.section_key * string * string * string -&gt; doc
  val <a href="#val-renamekey">renameKey</a> : doc * Ini.section_key * string * string -&gt; doc
  val <a href="#val-ensuresection">ensureSection</a> : doc * Ini.section_key -&gt; doc
  val <a href="#val-deletesection">deleteSection</a> : doc * Ini.section_key -&gt; doc
  val <a href="#val-renamesection">renameSection</a> : doc * Ini.section_key * Ini.section_key -&gt; doc
  val <a href="#val-headercomment">headerComment</a> : doc * IniPath.path -&gt; string option
  val <a href="#val-setheadercomment">setHeaderComment</a> : doc * IniPath.path * string option -&gt; doc
  val <a href="#val-inlinecomment">inlineComment</a> : doc * IniPath.path -&gt; string option
  val <a href="#val-setinlinecomment">setInlineComment</a> : doc * IniPath.path * string option -&gt; doc
  val <a href="#val-footercomment">footerComment</a> : doc -&gt; string option
  val <a href="#val-setfootercomment">setFooterComment</a> : doc * string option -&gt; doc
  val <a href="#val-commentoutkey">commentOutKey</a> : doc * Ini.section_key * string -&gt; doc
  val <a href="#val-uncommentkey">uncommentKey</a> : doc * Ini.section_key * string * string option -&gt; doc
  val <a href="#val-tostring">toString</a> : doc -&gt; string
  val <a href="#val-tobytes">toBytes</a> : doc -&gt; Word8Vector.vector
  val <a href="#val-diffstats">diffStats</a> : doc -&gt; diff_stats
  val <a href="#val-writefile">writeFile</a> : string -&gt; doc -&gt; unit
  val <a href="#val-updatefile">updateFile</a> : IniConfig.config -&gt; string -&gt; (doc -&gt; doc) -&gt; diff_stats
end
</pre>

### <a name="type-doc"></a>`doc`

```sml
type doc
```

An immutable lossless CST for an INI document.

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

`parse s` parses a lossless CST from UTF-8 string `s` under [`IniConfig.default`](../sig/INI_CONFIG.md#val-default).

Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

**Raises** [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) on lexical, syntax, UTF-8, duplicate, or limit errors.

**Example** `let val s = "; header\n[db]\nhost = localhost  ; local\n" in IniDoc.toString (IniDoc.parse s) = s end`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : IniConfig.config -> string -> doc
```

`parseWith cfg s` parses a lossless CST from `s` under `cfg`.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : IniConfig.config -> Word8Vector.vector -> doc
```

`parseBytes cfg bytes` parses a lossless CST from encoded `bytes`,
recording the detected [`Encoding.scheme`](../../encoding/sig/ENCODING.md#type-scheme) and BOM for lossless [`toBytes`](#val-tobytes).

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : IniConfig.config -> string -> doc
```

`parseFile cfg path` reads and parses a lossless CST from `path`.

### <a name="val-fromdocument"></a>`fromDocument`

```sml
val fromDocument : IniConfig.emit_config -> Ini.document -> doc
```

`fromDocument opts d` constructs a fresh [`doc`](#type-doc) formatted according to `opts`.

## Projection &amp; querying

### <a name="val-todocument"></a>`toDocument`

```sml
val toDocument : doc -> Ini.document
```

`toDocument d` projects `d` into a resolved [`Ini.document`](../sig/INI.md#type-document).

### <a name="val-configof"></a>`configOf`

```sml
val configOf : doc -> IniConfig.config
```

`configOf d` returns the active [`IniConfig.config`](../sig/INI_CONFIG.md#type-config) of `d`.

### <a name="val-encodingof"></a>`encodingOf`

```sml
val encodingOf : doc -> {scheme : Encoding.scheme, hasBom : bool}
```

`encodingOf d` returns the preserved `(scheme, hasBom)` metadata of `d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodingof.scheme"></a>`scheme` | `Encoding.scheme` |  |
| <a name="fld-encodingof.hasbom"></a>`hasBom` | `bool` |  |

### <a name="val-lineendingof"></a>`lineEndingOf`

```sml
val lineEndingOf : doc -> string
```

`lineEndingOf d` returns the detected dominant line ending (`"\n"` or `"\r\n"`).

### <a name="val-get"></a>`get`

```sml
val get : doc * IniPath.path -> string option
```

`get (d, p)` returns the resolved string value at `p`, or `NONE`.

### <a name="val-getall"></a>`getAll`

```sml
val getAll : doc * IniPath.path -> string list
```

`getAll (d, p)` returns all values matched by `p` in document order.

### <a name="val-exists"></a>`exists`

```sml
val exists : doc * IniPath.path -> bool
```

`exists (d, p)` is `true` iff `p` resolves to an existing section/key/index in `d`.

### <a name="val-sections"></a>`sections`

```sml
val sections : doc -> Ini.section_key list
```

`sections d` returns logical section keys in first-seen physical order.

### <a name="val-keys"></a>`keys`

```sml
val keys : doc * Ini.section_key -> string list
```

`keys (d, s)` returns key names in section `s` in physical order.

## Surgical minimal-diff updates

### <a name="val-set"></a>`set`

```sml
val set : doc * Ini.section_key * string * string -> doc
```

`set (d, s, k, v)` updates key `k` in section `s` to `v` in place.

Preserves key casing, delimiter, alignment spacing, compatible quoting,
and inline comment, or inserts `k` (and section `s` if absent) matching
local formatting style.

### <a name="val-setraw"></a>`setRaw`

```sml
val setRaw : doc * Ini.section_key * string * string -> doc
```

`setRaw (d, s, k, rawVal)` updates `(s, k)` with verbatim raw value text
`rawVal` without re-quoting or re-escaping.

### <a name="val-setat"></a>`setAt`

```sml
val setAt : doc * IniPath.path * string -> doc
```

`setAt (d, p, v)` updates the key or specific multi-valued occurrence at `p`.

### <a name="val-modify"></a>`modify`

```sml
val modify : doc * Ini.section_key * string * (string -> string) -> doc
```

`modify (d, s, k, f)` replaces the existing value `v` of `(s, k)` with `f v`.

### <a name="val-setall"></a>`setAll`

```sml
val setAll : doc * Ini.section_key * string * string list -> doc
```

`setAll (d, s, k, vs)` sets multi-valued key `(s, k)` to `vs`, updating
existing occurrences in place, appending extras, or removing surplus ones.

### <a name="val-addentry"></a>`addEntry`

```sml
val addEntry : doc * Ini.section_key * string * string -> doc
```

`addEntry (d, s, k, v)` appends a new `k = v` entry to section `s`
(ideal for Git multi-values and systemd directives).

### <a name="val-delete"></a>`delete`

```sml
val delete : doc * IniPath.path -> doc
```

`delete (d, p)` deletes the targeted entry occurrence, key, or section at `p`.

### <a name="val-deleteall"></a>`deleteAll`

```sml
val deleteAll : doc * Ini.section_key * string -> doc
```

`deleteAll (d, s, k)` deletes every occurrence of key `k` in section `s`.

### <a name="val-insertbefore"></a>`insertBefore`

```sml
val insertBefore : doc * Ini.section_key * string * string * string -> doc
```

`insertBefore (d, s, existingKey, newKey, v)` inserts `newKey = v` directly
before `existingKey` inside section `s`.

### <a name="val-insertafter"></a>`insertAfter`

```sml
val insertAfter : doc * Ini.section_key * string * string * string -> doc
```

`insertAfter (d, s, existingKey, newKey, v)` inserts `newKey = v` directly
after `existingKey` inside section `s`.

### <a name="val-renamekey"></a>`renameKey`

```sml
val renameKey : doc * Ini.section_key * string * string -> doc
```

`renameKey (d, s, oldKey, newKey)` renames `oldKey` to `newKey` in place
without disturbing its delimiter, spacing, value, or comments.

### <a name="val-ensuresection"></a>`ensureSection`

```sml
val ensureSection : doc * Ini.section_key -> doc
```

`ensureSection (d, s)` ensures section `s` exists, appending it cleanly at
EOF if absent.

### <a name="val-deletesection"></a>`deleteSection`

```sml
val deleteSection : doc * Ini.section_key -> doc
```

`deleteSection (d, s)` deletes all physical blocks of section `s`.

### <a name="val-renamesection"></a>`renameSection`

```sml
val renameSection : doc * Ini.section_key * Ini.section_key -> doc
```

`renameSection (d, oldSec, newSec)` renames section header `oldSec` to
`newSec` in place while keeping its body and comments verbatim.

## Comment &amp; disabled-entry (\`\# key = val\`) updates

### <a name="val-headercomment"></a>`headerComment`

```sml
val headerComment : doc * IniPath.path -> string option
```

`headerComment (d, p)` returns the comment block immediately preceding `p`.

### <a name="val-setheadercomment"></a>`setHeaderComment`

```sml
val setHeaderComment : doc * IniPath.path * string option -> doc
```

`setHeaderComment (d, p, c)` sets or removes the comment block above `p`.

### <a name="val-inlinecomment"></a>`inlineComment`

```sml
val inlineComment : doc * IniPath.path -> string option
```

`inlineComment (d, p)` returns the trailing inline comment on `p`'s line.

### <a name="val-setinlinecomment"></a>`setInlineComment`

```sml
val setInlineComment : doc * IniPath.path * string option -> doc
```

`setInlineComment (d, p, c)` sets or removes the trailing inline comment on `p`.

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

### <a name="val-commentoutkey"></a>`commentOutKey`

```sml
val commentOutKey : doc * Ini.section_key * string -> doc
```

`commentOutKey (d, s, k)` comments out active key `k` in section `s` in
place using the dialect's comment prefix, preserving value and alignment.

### <a name="val-uncommentkey"></a>`uncommentKey`

```sml
val uncommentKey : doc * Ini.section_key * string * string option -> doc
```

`uncommentKey (d, s, k, newValOpt)` uncomments a disabled entry for `k`
in section `s` in place, optionally updating its value to `newValOpt`.

Locates a commented-out entry such as `; memory_limit = 128M` and restores
it in place. Raises [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) (`Patch`) if neither active nor
commented `k` exists.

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

`toBytes d` renders `d` in its preserved [`Encoding.scheme`](../../encoding/sig/ENCODING.md#type-scheme) and BOM setting.

### <a name="val-diffstats"></a>`diffStats`

```sml
val diffStats : doc -> diff_stats
```

`diffStats d` reports preserved-vs-rewritten byte and item counts for `d`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> doc -> unit
```

`writeFile path d` atomically writes `toBytes d` to `path` via sibling
temp file, [`Posix.IO.fsync`](../../basis/sig/POSIX_IO.md#val-fsync), and [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename).

### <a name="val-updatefile"></a>`updateFile`

```sml
val updateFile : IniConfig.config -> string -> (doc -> doc) -> diff_stats
```

`updateFile cfg path f` reads `path` via `parseFile cfg`, applies pure
edit `f`, and atomically writes back only if modified.

---

<sub>Generated by runedoc from lib/ini/ini\_doc\_sig.sml; do not edit.</sub>
