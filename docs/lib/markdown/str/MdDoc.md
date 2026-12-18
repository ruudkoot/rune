# structure MdDoc

[Markdown](../README.md) &rsaquo; Text and terminals &rsaquo; [Structures](../structures.md) &rsaquo; **MdDoc**

|  |  |
| --- | --- |
| Signature | [`MD_DOC`](../sig/MD_DOC.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/markdown/md\_doc.sml](../../../../lib/markdown/md_doc.sml) |

## Synopsis

```sml
structure MdDoc : MD_DOC
```

## Members

What each means is on [`MD_DOC`](../sig/MD_DOC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`diff_stats`](../sig/MD_DOC.md#type-diff_stats) | `{deletedNodes : int, insertedNodes : int, preservedBytes : int, rewrittenNodes : int, totalBytes : int}` |
| type | [`doc`](../sig/MD_DOC.md#type-doc) | `{blocks : {astBlock : MdAst.block, bodyText : string, cleanSpan : (int * int) option, leadingTrivia : string, trailingNl : string} list, bomBytes : string, cfg : MdConfig.config, defaultLineEnding : string, deletedCount : int, fmTouched : bool, footerSpan : (int * int) option, footerTrivia : string, frontmatter : cst_fm option, insertedCount : int, source : string}` |
| val | [`appendBlock`](../sig/MD_DOC.md#val-appendblock) | `doc * MdAst.block -> doc` |
| val | [`appendTableRow`](../sig/MD_DOC.md#val-appendtablerow) | `doc * int * MdAst.inline list list -> doc` |
| val | [`appendToSection`](../sig/MD_DOC.md#val-appendtosection) | `doc * MdPath.path * MdAst.block -> doc` |
| val | [`blockAt`](../sig/MD_DOC.md#val-blockat) | `doc * int -> MdAst.block option` |
| val | [`blockCount`](../sig/MD_DOC.md#val-blockcount) | `doc -> int` |
| val | [`deleteBlock`](../sig/MD_DOC.md#val-deleteblock) | `doc * int -> doc` |
| val | [`deleteFrontmatter`](../sig/MD_DOC.md#val-deletefrontmatter) | `doc -> doc` |
| val | [`deleteLinkDef`](../sig/MD_DOC.md#val-deletelinkdef) | `doc * string -> doc` |
| val | [`deleteSection`](../sig/MD_DOC.md#val-deletesection) | `doc * MdPath.path -> doc` |
| val | [`deleteTableRow`](../sig/MD_DOC.md#val-deletetablerow) | `doc * int * int -> doc` |
| val | [`diffStats`](../sig/MD_DOC.md#val-diffstats) | `doc -> diff_stats` |
| val | [`fromAst`](../sig/MD_DOC.md#val-fromast) | `{alignTables : bool, bullet : MdConfig.bullet_char, emphasis : MdConfig.emphasis_char, fence : MdConfig.fence_char, headingStyle : MdConfig.heading_style, lineEnding : string, width : int} -> {blocks : MdAst.block list, footnotes : {blocks : MdAst.block list, label : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} list, frontmatter : {kind : MdAst.fm_kind, raw : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} option, linkDefs : {destination : string, label : string, normalized : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, title : string option} list, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} -> doc` |
| val | [`frontmatter`](../sig/MD_DOC.md#val-frontmatter) | `doc -> {kind : MdAst.fm_kind, raw : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} option` |
| val | [`insertBlockAfter`](../sig/MD_DOC.md#val-insertblockafter) | `doc * int * MdAst.block -> doc` |
| val | [`insertBlockBefore`](../sig/MD_DOC.md#val-insertblockbefore) | `doc * int * MdAst.block -> doc` |
| val | [`insertSectionAfter`](../sig/MD_DOC.md#val-insertsectionafter) | `doc * MdPath.path * MdAst.block * MdAst.block list -> doc` |
| val | [`parse`](../sig/MD_DOC.md#val-parse) | `string -> doc` |
| val | [`parseBytes`](../sig/MD_DOC.md#val-parsebytes) | `MdConfig.config -> Word8Vector.vector -> doc` |
| val | [`parseFile`](../sig/MD_DOC.md#val-parsefile) | `MdConfig.config -> string -> doc` |
| val | [`parseWith`](../sig/MD_DOC.md#val-parsewith) | `MdConfig.config -> string -> doc` |
| val | [`renameHeading`](../sig/MD_DOC.md#val-renameheading) | `doc * MdPath.path * MdAst.inline list -> doc` |
| val | [`rewriteImages`](../sig/MD_DOC.md#val-rewriteimages) | `doc * (string -> string) -> doc` |
| val | [`rewriteLinks`](../sig/MD_DOC.md#val-rewritelinks) | `doc * (string -> string) -> doc` |
| val | [`setBlock`](../sig/MD_DOC.md#val-setblock) | `doc * int * MdAst.block -> doc` |
| val | [`setFrontmatter`](../sig/MD_DOC.md#val-setfrontmatter) | `doc * {kind : MdAst.fm_kind, raw : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} -> doc` |
| val | [`setLinkDef`](../sig/MD_DOC.md#val-setlinkdef) | `doc * string * string * string option -> doc` |
| val | [`setSection`](../sig/MD_DOC.md#val-setsection) | `doc * MdPath.path * MdAst.block list -> doc` |
| val | [`setTableCell`](../sig/MD_DOC.md#val-settablecell) | `doc * int * int * int * MdAst.inline list -> doc` |
| val | [`setTaskChecked`](../sig/MD_DOC.md#val-settaskchecked) | `doc * int * bool -> doc` |
| val | [`toAst`](../sig/MD_DOC.md#val-toast) | `doc -> {blocks : MdAst.block list, footnotes : {blocks : MdAst.block list, label : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} list, frontmatter : {kind : MdAst.fm_kind, raw : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} option, linkDefs : {destination : string, label : string, normalized : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, title : string option} list, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}}` |
| val | [`toBytes`](../sig/MD_DOC.md#val-tobytes) | `doc -> Word8Vector.vector` |
| val | [`toString`](../sig/MD_DOC.md#val-tostring) | `doc -> string` |
| val | [`toc`](../sig/MD_DOC.md#val-toc) | `doc -> {level : int, slug : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, text : string} list` |
| val | [`updateFile`](../sig/MD_DOC.md#val-updatefile) | `MdConfig.config -> string -> (doc -> doc) -> diff_stats` |
| val | [`updateFrontmatterRaw`](../sig/MD_DOC.md#val-updatefrontmatterraw) | `doc * MdAst.fm_kind * (string -> string * int) -> doc` |
| val | [`updateToc`](../sig/MD_DOC.md#val-updatetoc) | `doc * int -> doc` |
| val | [`writeFile`](../sig/MD_DOC.md#val-writefile) | `string -> doc -> unit` |

---

<sub>Generated by runedoc from lib/markdown/md\_doc.sml; do not edit.</sub>
