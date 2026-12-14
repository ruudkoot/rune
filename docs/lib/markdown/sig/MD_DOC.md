# signature MD_DOC

[Markdown](../README.md) &rsaquo; Markdown &rsaquo; **MD_DOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/markdown/md\_doc\_sig.sml](../../../../lib/markdown/md_doc_sig.sml) |

## Synopsis

```sml
signature MD_DOC
structure MdDoc :> MD_DOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MdDoc`](../str/MdDoc.md) |  | [lib/markdown/md\_doc.sml](../../../../lib/markdown/md_doc.sml) |

Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff updates
of CommonMark, GFM, and YAML/TOML-frontmatter Markdown files.

Untouched blocks, sections, prose wrapping, heading/bullet/fence styles,
HTML comments, blank lines, line endings, and frontmatter comments re-emit
byte-for-byte verbatim (`MdDoc.toString (MdDoc.parse s) = s`).

## Contents

[Parsing &amp; construction](#parsing--construction) &middot;
[Projection &amp; inspection](#projection--inspection) &middot;
[Lossless frontmatter edits (direct YamlDoc &amp; TomlDoc bridges)](#lossless-frontmatter-edits-direct-yamldoc--tomldoc-bridges) &middot;
[Surgical block &amp; heading-section updates](#surgical-block--heading-section-updates) &middot;
[Task list, table, link &amp; TOC surgical helpers](#task-list-table-link--toc-surgical-helpers) &middot;
[Rendering &amp; atomic file persistence](#rendering--atomic-file-persistence)

## Interface

<pre>
signature MD_DOC =
sig
  type <a href="#type-doc">doc</a>
  type <a href="#type-diff_stats">diff_stats</a> = {
    <a href="#fld-diff_stats.totalbytes">totalBytes</a> : int,
    <a href="#fld-diff_stats.preservedbytes">preservedBytes</a> : int,
    <a href="#fld-diff_stats.rewrittenblocks">rewrittenBlocks</a> : int,
    <a href="#fld-diff_stats.insertedblocks">insertedBlocks</a> : int,
    <a href="#fld-diff_stats.deletedblocks">deletedBlocks</a> : int,
    <a href="#fld-diff_stats.frontmattertouched">frontmatterTouched</a> : bool
  }
  val <a href="#val-parse">parse</a> : string -&gt; doc
  val <a href="#val-parsewith">parseWith</a> : MdConfig.config -&gt; string -&gt; doc
  val <a href="#val-parsebytes">parseBytes</a> : MdConfig.config -&gt; Word8Vector.vector -&gt; doc
  val <a href="#val-parsefile">parseFile</a> : MdConfig.config -&gt; string -&gt; doc
  val <a href="#val-fromast">fromAst</a> : MdConfig.emit_config -&gt; MdAst.document -&gt; doc
  val <a href="#val-toast">toAst</a> : doc -&gt; MdAst.document
  val <a href="#val-frontmatter">frontmatter</a> : doc -&gt; MdAst.frontmatter option
  val <a href="#val-yamlfrontmatter">yamlFrontmatter</a> : doc -&gt; Yaml.value option
  val <a href="#val-tomlfrontmatter">tomlFrontmatter</a> : doc -&gt; Toml.value option
  val <a href="#val-jsonfrontmatter">jsonFrontmatter</a> : doc -&gt; Json.value option
  val <a href="#val-blockcount">blockCount</a> : doc -&gt; int
  val <a href="#val-blockat">blockAt</a> : doc * int -&gt; MdAst.block option
  val <a href="#val-toc">toc</a> : doc -&gt; MdAst.toc_entry list
  val <a href="#val-updateyamlfrontmatter">updateYamlFrontmatter</a> : doc * (YamlDoc.doc -&gt; YamlDoc.doc) -&gt; doc
  val <a href="#val-updatetomlfrontmatter">updateTomlFrontmatter</a> : doc * (TomlDoc.doc -&gt; TomlDoc.doc) -&gt; doc
  val <a href="#val-setfrontmatter">setFrontmatter</a> : doc * MdAst.frontmatter -&gt; doc
  val <a href="#val-deletefrontmatter">deleteFrontmatter</a> : doc -&gt; doc
  val <a href="#val-setblock">setBlock</a> : doc * int * MdAst.block -&gt; doc
  val <a href="#val-insertblockbefore">insertBlockBefore</a> : doc * int * MdAst.block -&gt; doc
  val <a href="#val-insertblockafter">insertBlockAfter</a> : doc * int * MdAst.block -&gt; doc
  val <a href="#val-appendblock">appendBlock</a> : doc * MdAst.block -&gt; doc
  val <a href="#val-deleteblock">deleteBlock</a> : doc * int -&gt; doc
  val <a href="#val-setsection">setSection</a> : doc * MdPath.path * MdAst.block list -&gt; doc
  val <a href="#val-appendtosection">appendToSection</a> : doc * MdPath.path * MdAst.block -&gt; doc
  val <a href="#val-insertsectionafter">insertSectionAfter</a> : doc * MdPath.path * MdAst.block * MdAst.block list -&gt; doc
  val <a href="#val-deletesection">deleteSection</a> : doc * MdPath.path -&gt; doc
  val <a href="#val-renameheading">renameHeading</a> : doc * MdPath.path * MdAst.inline list -&gt; doc
  val <a href="#val-settaskchecked">setTaskChecked</a> : doc * int * bool -&gt; doc
  val <a href="#val-settablecell">setTableCell</a> : doc * int * int * int * MdAst.inline list -&gt; doc
  val <a href="#val-appendtablerow">appendTableRow</a> : doc * int * MdAst.inline list list -&gt; doc
  val <a href="#val-deletetablerow">deleteTableRow</a> : doc * int * int -&gt; doc
  val <a href="#val-setlinkdef">setLinkDef</a> : doc * string * string * string option -&gt; doc
  val <a href="#val-deletelinkdef">deleteLinkDef</a> : doc * string -&gt; doc
  val <a href="#val-rewritelinks">rewriteLinks</a> : doc * (string -&gt; string) -&gt; doc
  val <a href="#val-rewriteimages">rewriteImages</a> : doc * (string -&gt; string) -&gt; doc
  val <a href="#val-updatetoc">updateToc</a> : doc * int -&gt; doc
  val <a href="#val-tostring">toString</a> : doc -&gt; string
  val <a href="#val-tobytes">toBytes</a> : doc -&gt; Word8Vector.vector
  val <a href="#val-diffstats">diffStats</a> : doc -&gt; diff_stats
  val <a href="#val-writefile">writeFile</a> : string -&gt; doc -&gt; unit
  val <a href="#val-updatefile">updateFile</a> : MdConfig.config -&gt; string -&gt; (doc -&gt; doc) -&gt; diff_stats
end
</pre>

### <a name="type-doc"></a>`doc`

```sml
type doc
```

An immutable lossless CST for a Markdown document.

### <a name="type-diff_stats"></a>`diff_stats`

```sml
type diff_stats = {
  totalBytes : int,
  preservedBytes : int,
  rewrittenBlocks : int,
  insertedBlocks : int,
  deletedBlocks : int,
  frontmatterTouched : bool
}
```

Diff summary reporting how much of the original source stayed verbatim.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diff_stats.totalbytes"></a>`totalBytes` | `int` |  |
| <a name="fld-diff_stats.preservedbytes"></a>`preservedBytes` | `int` |  |
| <a name="fld-diff_stats.rewrittenblocks"></a>`rewrittenBlocks` | `int` |  |
| <a name="fld-diff_stats.insertedblocks"></a>`insertedBlocks` | `int` |  |
| <a name="fld-diff_stats.deletedblocks"></a>`deletedBlocks` | `int` |  |
| <a name="fld-diff_stats.frontmattertouched"></a>`frontmatterTouched` | `bool` |  |

## Parsing &amp; construction

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> doc
```

`parse s` parses a lossless CST from `s` under [`MdConfig.full`](../sig/MD_CONFIG.md#val-full).

Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

**Raises** [`MdPos.MdError`](../sig/MD_POS.md#exn-mderror) on UTF-8, frontmatter, or resource limit errors.

**Example** `let val s = "# Hi\n\nKeep *exact* formatting.\n" in MdDoc.toString (MdDoc.parse s) = s end`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : MdConfig.config -> string -> doc
```

`parseWith cfg s` parses a lossless CST from `s` under `cfg`.

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : MdConfig.config -> Word8Vector.vector -> doc
```

`parseBytes cfg bytes` parses a lossless CST from UTF-8 `bytes`.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : MdConfig.config -> string -> doc
```

`parseFile cfg path` reads and parses a lossless CST from `path`.

### <a name="val-fromast"></a>`fromAst`

```sml
val fromAst : MdConfig.emit_config -> MdAst.document -> doc
```

`fromAst opts d` constructs a fresh [`doc`](#type-doc) formatted according to `opts`.

## Projection &amp; inspection

### <a name="val-toast"></a>`toAst`

```sml
val toAst : doc -> MdAst.document
```

`toAst d` parses/projects `d` into a full [`MdAst.document`](../sig/MD_AST.md#type-document).

### <a name="val-frontmatter"></a>`frontmatter`

```sml
val frontmatter : doc -> MdAst.frontmatter option
```

`frontmatter d` returns the raw frontmatter record of `d`, if present.

### <a name="val-yamlfrontmatter"></a>`yamlFrontmatter`

```sml
val yamlFrontmatter : doc -> Yaml.value option
```

`yamlFrontmatter d` parses `d`'s YAML frontmatter into a [`Yaml.value`](../../yaml/sig/YAML.md#type-value), or `NONE`.

### <a name="val-tomlfrontmatter"></a>`tomlFrontmatter`

```sml
val tomlFrontmatter : doc -> Toml.value option
```

`tomlFrontmatter d` parses `d`'s TOML frontmatter into a [`Toml.value`](../../toml/sig/TOML.md#type-value), or `NONE`.

### <a name="val-jsonfrontmatter"></a>`jsonFrontmatter`

```sml
val jsonFrontmatter : doc -> Json.value option
```

`jsonFrontmatter d` parses `d`'s JSON frontmatter into a [`Json.value`](../../json/sig/JSON.md#type-value), or `NONE`.

### <a name="val-blockcount"></a>`blockCount`

```sml
val blockCount : doc -> int
```

`blockCount d` returns the number of top-level blocks in `d`.

### <a name="val-blockat"></a>`blockAt`

```sml
val blockAt : doc * int -> MdAst.block option
```

`blockAt (d, idx)` returns top-level block `idx` (0-based), or `NONE`.

### <a name="val-toc"></a>`toc`

```sml
val toc : doc -> MdAst.toc_entry list
```

`toc d` extracts deduplicated TOC entries from `d`.

## Lossless frontmatter edits (direct YamlDoc &amp; TomlDoc bridges)

### <a name="val-updateyamlfrontmatter"></a>`updateYamlFrontmatter`

```sml
val updateYamlFrontmatter : doc * (YamlDoc.doc -> YamlDoc.doc) -> doc
```

`updateYamlFrontmatter (d, f)` applies lossless [`YamlDoc`](../../yaml/str/YamlDoc.md) edit `f` to `d`'s
`---` YAML frontmatter, preserving frontmatter comments and 100% of body bytes.

**Raises** [`MdPos.MdError`](../sig/MD_POS.md#exn-mderror) (`Frontmatter`) if `d` lacks YAML frontmatter.

### <a name="val-updatetomlfrontmatter"></a>`updateTomlFrontmatter`

```sml
val updateTomlFrontmatter : doc * (TomlDoc.doc -> TomlDoc.doc) -> doc
```

`updateTomlFrontmatter (d, f)` applies lossless [`TomlDoc`](../../toml/str/TomlDoc.md) edit `f` to `d`'s
`+++` TOML frontmatter, preserving frontmatter comments and 100% of body bytes.

**Raises** [`MdPos.MdError`](../sig/MD_POS.md#exn-mderror) (`Frontmatter`) if `d` lacks TOML frontmatter.

### <a name="val-setfrontmatter"></a>`setFrontmatter`

```sml
val setFrontmatter : doc * MdAst.frontmatter -> doc
```

`setFrontmatter (d, fm)` replaces or inserts typed frontmatter `fm` at top.

### <a name="val-deletefrontmatter"></a>`deleteFrontmatter`

```sml
val deleteFrontmatter : doc -> doc
```

`deleteFrontmatter d` removes frontmatter from `d`, keeping body verbatim.

## Surgical block &amp; heading-section updates

### <a name="val-setblock"></a>`setBlock`

```sml
val setBlock : doc * int * MdAst.block -> doc
```

`setBlock (d, idx, b)` replaces top-level block `idx` with `b`.

### <a name="val-insertblockbefore"></a>`insertBlockBefore`

```sml
val insertBlockBefore : doc * int * MdAst.block -> doc
```

`insertBlockBefore (d, idx, b)` inserts `b` before top-level block `idx`.

### <a name="val-insertblockafter"></a>`insertBlockAfter`

```sml
val insertBlockAfter : doc * int * MdAst.block -> doc
```

`insertBlockAfter (d, idx, b)` inserts `b` after top-level block `idx`.

### <a name="val-appendblock"></a>`appendBlock`

```sml
val appendBlock : doc * MdAst.block -> doc
```

`appendBlock (d, b)` appends `b` at the end of `d`.

### <a name="val-deleteblock"></a>`deleteBlock`

```sml
val deleteBlock : doc * int -> doc
```

`deleteBlock (d, idx)` deletes top-level block `idx`.

### <a name="val-setsection"></a>`setSection`

```sml
val setSection : doc * MdPath.path * MdAst.block list -> doc
```

`setSection (d, p, bodyBlocks)` replaces the body blocks under section `p`
while keeping its heading and all sibling sections verbatim.

### <a name="val-appendtosection"></a>`appendToSection`

```sml
val appendToSection : doc * MdPath.path * MdAst.block -> doc
```

`appendToSection (d, p, b)` appends `b` to the end of section `p`.

### <a name="val-insertsectionafter"></a>`insertSectionAfter`

```sml
val insertSectionAfter : doc * MdPath.path * MdAst.block * MdAst.block list -> doc
```

`insertSectionAfter (d, p, heading, body)` inserts a new section directly
after section `p`.

### <a name="val-deletesection"></a>`deleteSection`

```sml
val deleteSection : doc * MdPath.path -> doc
```

`deleteSection (d, p)` deletes section `p` and all its nested subsections.

### <a name="val-renameheading"></a>`renameHeading`

```sml
val renameHeading : doc * MdPath.path * MdAst.inline list -> doc
```

`renameHeading (d, p, newTitle)` renames section `p`'s heading text in place,
preserving its heading level and ATX/Setext presentation style.

## Task list, table, link &amp; TOC surgical helpers

### <a name="val-settaskchecked"></a>`setTaskChecked`

```sml
val setTaskChecked : doc * int * bool -> doc
```

`setTaskChecked (d, taskIdx, checked)` toggles the `taskIdx`\-th GFM task
checkbox (`[ ]` \<-\> `[x]`) in place with a 1-byte minimal diff.

### <a name="val-settablecell"></a>`setTableCell`

```sml
val setTableCell : doc * int * int * int * MdAst.inline list -> doc
```

`setTableCell (d, tableBlockIdx, rowIdx, colIdx, cell)` updates one cell of
the GFM table at `tableBlockIdx` (`rowIdx = ~1` targets header).

### <a name="val-appendtablerow"></a>`appendTableRow`

```sml
val appendTableRow : doc * int * MdAst.inline list list -> doc
```

`appendTableRow (d, tableBlockIdx, row)` appends a formatted row to the
GFM table at `tableBlockIdx`.

### <a name="val-deletetablerow"></a>`deleteTableRow`

```sml
val deleteTableRow : doc * int * int -> doc
```

`deleteTableRow (d, tableBlockIdx, rowIdx)` deletes body row `rowIdx` from
the GFM table at `tableBlockIdx`.

### <a name="val-setlinkdef"></a>`setLinkDef`

```sml
val setLinkDef : doc * string * string * string option -> doc
```

`setLinkDef (d, label, destination, title)` updates an existing `[label]:`
definition in place or appends a new one at the link-definition footer.

### <a name="val-deletelinkdef"></a>`deleteLinkDef`

```sml
val deleteLinkDef : doc * string -> doc
```

`deleteLinkDef (d, label)` deletes the `[label]:` link reference definition.

### <a name="val-rewritelinks"></a>`rewriteLinks`

```sml
val rewriteLinks : doc * (string -> string) -> doc
```

`rewriteLinks (d, f)` rewrites link destinations across `d` via `f`,
leaving blocks without changed links byte-for-byte untouched.

### <a name="val-rewriteimages"></a>`rewriteImages`

```sml
val rewriteImages : doc * (string -> string) -> doc
```

`rewriteImages (d, f)` rewrites image sources across `d` via `f`,
leaving blocks without changed images byte-for-byte untouched.

### <a name="val-updatetoc"></a>`updateToc`

```sml
val updateToc : doc * int -> doc
```

`updateToc (d, maxLevel)` replaces content between `<!-- TOC -->` and
`<!-- /TOC -->` markers with an updated nested heading list up to `maxLevel`.

## Rendering &amp; atomic file persistence

### <a name="val-tostring"></a>`toString`

```sml
val toString : doc -> string
```

`toString d` renders `d` as UTF-8 Markdown, copying untouched spans verbatim.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : doc -> Word8Vector.vector
```

`toBytes d` renders `d` as UTF-8 bytes (preserving leading BOM if present).

### <a name="val-diffstats"></a>`diffStats`

```sml
val diffStats : doc -> diff_stats
```

`diffStats d` reports preserved-vs-rewritten byte and block counts for `d`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string -> doc -> unit
```

`writeFile path d` atomically writes `d` to `path` via sibling temp file,
[`Posix.IO.fsync`](../../basis/sig/POSIX_IO.md#val-fsync), and [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename).

### <a name="val-updatefile"></a>`updateFile`

```sml
val updateFile : MdConfig.config -> string -> (doc -> doc) -> diff_stats
```

`updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
and atomically writes back only if modified.

---

<sub>Generated by runedoc from lib/markdown/md\_doc\_sig.sml; do not edit.</sub>
