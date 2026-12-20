# structure IniDoc

[INI](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **IniDoc**

|  |  |
| --- | --- |
| Signature | [`INI_DOC`](../sig/INI_DOC.md) |
| Status | required |
| Members | 43 |
| Tests | not listed |
| Source | [lib/ini/ini\_doc.sml](../../../../lib/ini/ini_doc.sml) |

## Synopsis

```sml
structure IniDoc : INI_DOC
```

## Members

What each means is on [`INI_DOC`](../sig/INI_DOC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`diff_stats`](../sig/INI_DOC.md#type-diff_stats) | `{deletedNodes : int, insertedNodes : int, preservedBytes : int, rewrittenNodes : int, totalBytes : int}` |
| type | [`doc`](../sig/INI_DOC.md#type-doc) | `{blocks : {header : Ini.section_key, headerNode : {beforeCommentWs : string, eol : string, header : Ini.section_key, indent : string, inlineComment : (char * string) option, raw : span_text} option, items : item list} list, cfg : IniConfig.config, deletedNodes : int, encoding : Encoding.scheme, hasBom : bool, insertedNodes : int, lineEnding : string, rewrittenNodes : int, source : string}` |
| val | [`addEntry`](../sig/INI_DOC.md#val-addentry) | `doc * Ini.section_key * string * string -> doc` |
| val | [`commentOutKey`](../sig/INI_DOC.md#val-commentoutkey) | `doc * Ini.section_key * string -> doc` |
| val | [`configOf`](../sig/INI_DOC.md#val-configof) | `doc -> IniConfig.config` |
| val | [`delete`](../sig/INI_DOC.md#val-delete) | `doc * IniPath.path -> doc` |
| val | [`deleteAll`](../sig/INI_DOC.md#val-deleteall) | `doc * Ini.section_key * string -> doc` |
| val | [`deleteSection`](../sig/INI_DOC.md#val-deletesection) | `doc * Ini.section_key -> doc` |
| val | [`diffStats`](../sig/INI_DOC.md#val-diffstats) | `doc -> diff_stats` |
| val | [`encodingOf`](../sig/INI_DOC.md#val-encodingof) | `doc -> {hasBom : bool, scheme : Encoding.scheme}` |
| val | [`ensureSection`](../sig/INI_DOC.md#val-ensuresection) | `doc * Ini.section_key -> doc` |
| val | [`exists`](../sig/INI_DOC.md#val-exists) | `doc * IniPath.path -> bool` |
| val | [`footerComment`](../sig/INI_DOC.md#val-footercomment) | `doc -> string option` |
| val | [`fromDocument`](../sig/INI_DOC.md#val-fromdocument) | `{blankLineBetweenSections : bool, commentPrefix : char, delimiter : char, dialect : IniConfig.dialect, emitBom : bool, encoding : Encoding.scheme, indent : string, lineEnding : string, quoteValues : bool, sortKeys : bool, sortSections : bool, spaceAroundDelimiter : bool} -> Ini.document -> doc` |
| val | [`get`](../sig/INI_DOC.md#val-get) | `doc * IniPath.path -> string option` |
| val | [`getAll`](../sig/INI_DOC.md#val-getall) | `doc * IniPath.path -> string list` |
| val | [`headerComment`](../sig/INI_DOC.md#val-headercomment) | `doc * IniPath.path -> string option` |
| val | [`inlineComment`](../sig/INI_DOC.md#val-inlinecomment) | `doc * IniPath.path -> string option` |
| val | [`insertAfter`](../sig/INI_DOC.md#val-insertafter) | `doc * Ini.section_key * string * string * string -> doc` |
| val | [`insertBefore`](../sig/INI_DOC.md#val-insertbefore) | `doc * Ini.section_key * string * string * string -> doc` |
| val | [`keys`](../sig/INI_DOC.md#val-keys) | `doc * Ini.section_key -> string list` |
| val | [`lineEndingOf`](../sig/INI_DOC.md#val-lineendingof) | `doc -> string` |
| val | [`modify`](../sig/INI_DOC.md#val-modify) | `doc * Ini.section_key * string * (string -> string) -> doc` |
| val | [`parse`](../sig/INI_DOC.md#val-parse) | `string -> doc` |
| val | [`parseBytes`](../sig/INI_DOC.md#val-parsebytes) | `IniConfig.config -> Word8Vector.vector -> doc` |
| val | [`parseFile`](../sig/INI_DOC.md#val-parsefile) | `IniConfig.config -> string -> doc` |
| val | [`parseWith`](../sig/INI_DOC.md#val-parsewith) | `IniConfig.config -> string -> doc` |
| val | [`renameKey`](../sig/INI_DOC.md#val-renamekey) | `doc * Ini.section_key * string * string -> doc` |
| val | [`renameSection`](../sig/INI_DOC.md#val-renamesection) | `doc * Ini.section_key * Ini.section_key -> doc` |
| val | [`sections`](../sig/INI_DOC.md#val-sections) | `doc -> Ini.section_key list` |
| val | [`set`](../sig/INI_DOC.md#val-set) | `doc * Ini.section_key * string * string -> doc` |
| val | [`setAll`](../sig/INI_DOC.md#val-setall) | `doc * Ini.section_key * string * string list -> doc` |
| val | [`setAt`](../sig/INI_DOC.md#val-setat) | `doc * IniPath.path * string -> doc` |
| val | [`setFooterComment`](../sig/INI_DOC.md#val-setfootercomment) | `doc * string option -> doc` |
| val | [`setHeaderComment`](../sig/INI_DOC.md#val-setheadercomment) | `doc * IniPath.path * string option -> doc` |
| val | [`setInlineComment`](../sig/INI_DOC.md#val-setinlinecomment) | `doc * IniPath.path * string option -> doc` |
| val | [`setRaw`](../sig/INI_DOC.md#val-setraw) | `doc * Ini.section_key * string * string -> doc` |
| val | [`toBytes`](../sig/INI_DOC.md#val-tobytes) | `doc -> Word8Vector.vector` |
| val | [`toDocument`](../sig/INI_DOC.md#val-todocument) | `doc -> Ini.document` |
| val | [`toString`](../sig/INI_DOC.md#val-tostring) | `doc -> string` |
| val | [`uncommentKey`](../sig/INI_DOC.md#val-uncommentkey) | `doc * Ini.section_key * string * string option -> doc` |
| val | [`updateFile`](../sig/INI_DOC.md#val-updatefile) | `IniConfig.config -> string -> (doc -> doc) -> diff_stats` |
| val | [`writeFile`](../sig/INI_DOC.md#val-writefile) | `string -> doc -> unit` |

---

<sub>Generated by runedoc from lib/ini/ini\_doc.sml; do not edit.</sub>
