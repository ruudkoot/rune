# structure TomlDoc

[TOML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **TomlDoc**

|  |  |
| --- | --- |
| Signature | [`TOML_DOC`](../sig/TOML_DOC.md) |
| Status | required |
| Members | 41 |
| Tests | not listed |
| Source | [lib/toml/toml\_doc.sml](../../../../lib/toml/toml_doc.sml) |

## Synopsis

```sml
structure TomlDoc : TOML_DOC
```

## Members

What each means is on [`TOML_DOC`](../sig/TOML_DOC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`array_layout`](../sig/TOML_DOC.md#type-array_layout) | `SingleLine` &#124; `MultiLine` |
| type | [`diff_stats`](../sig/TOML_DOC.md#type-diff_stats) | `{deletedNodes : int, insertedNodes : int, preservedBytes : int, rewrittenNodes : int, totalBytes : int}` |
| type | [`doc`](../sig/TOML_DOC.md#type-doc) | `{bomBytes : string, cfg : TomlConfig.config, defaultLineEnding : string, deletedCount : int, footerSpan : (int * int) option, footerTrivia : string, insertedCount : int, sections : {cleanSectionSpan : (int * int) option, entries : {cleanLineSpan : (int * int) option, eqRaw : string, headerTrivia : string, indent : string, inlineComment : string option, keyParts : string list, keyRaw : string, lineEnding : string, value : cst_val, wsBeforeComment : string} list, id : int, kind : section_kind, logicalPath : TomlPath.segment list} list, source : string}` |
| datatype | [`table_form`](../sig/TOML_DOC.md#type-table_form) | `StandardHeader` &#124; `DottedKeys` &#124; `InlineTable` &#124; `MultilineInlineTable` |
| val | [`appendArray`](../sig/TOML_DOC.md#val-appendarray) | `doc * TomlPath.path * Toml.value -> doc` |
| val | [`appendTable`](../sig/TOML_DOC.md#val-appendtable) | `doc * TomlPath.path * (string * Toml.value) list -> doc` |
| val | [`delete`](../sig/TOML_DOC.md#val-delete) | `doc * TomlPath.path -> doc` |
| val | [`deleteTableAt`](../sig/TOML_DOC.md#val-deletetableat) | `doc * TomlPath.path * int -> doc` |
| val | [`diffStats`](../sig/TOML_DOC.md#val-diffstats) | `doc -> diff_stats` |
| val | [`ensureTable`](../sig/TOML_DOC.md#val-ensuretable) | `doc * TomlPath.path * table_form -> doc` |
| val | [`exists`](../sig/TOML_DOC.md#val-exists) | `doc * TomlPath.path -> bool` |
| val | [`footerComment`](../sig/TOML_DOC.md#val-footercomment) | `doc -> string option` |
| val | [`fromValue`](../sig/TOML_DOC.md#val-fromvalue) | `{indent : int, inlineTableMaxKeys : int, lineEnding : string, multilineStrings : bool, preferInlineTables : bool, sortKeys : bool, trailingComma : bool, version : TomlConfig.version, width : int} -> Toml.value -> doc` |
| val | [`get`](../sig/TOML_DOC.md#val-get) | `doc * TomlPath.path -> Toml.value option` |
| val | [`headerComment`](../sig/TOML_DOC.md#val-headercomment) | `doc * TomlPath.path -> string option` |
| val | [`inlineComment`](../sig/TOML_DOC.md#val-inlinecomment) | `doc * TomlPath.path -> string option` |
| val | [`insertAfter`](../sig/TOML_DOC.md#val-insertafter) | `doc * TomlPath.path * string * string * Toml.value -> doc` |
| val | [`insertArrayAt`](../sig/TOML_DOC.md#val-insertarrayat) | `doc * TomlPath.path * int * Toml.value -> doc` |
| val | [`insertBefore`](../sig/TOML_DOC.md#val-insertbefore) | `doc * TomlPath.path * string * string * Toml.value -> doc` |
| val | [`keys`](../sig/TOML_DOC.md#val-keys) | `doc * TomlPath.path -> string list` |
| val | [`mergeTable`](../sig/TOML_DOC.md#val-mergetable) | `doc * TomlPath.path * (string * Toml.value) list -> doc` |
| val | [`modify`](../sig/TOML_DOC.md#val-modify) | `doc * TomlPath.path * (Toml.value -> Toml.value) -> doc` |
| val | [`parse`](../sig/TOML_DOC.md#val-parse) | `string -> doc` |
| val | [`parseBytes`](../sig/TOML_DOC.md#val-parsebytes) | `TomlConfig.config -> Word8Vector.vector -> doc` |
| val | [`parseFile`](../sig/TOML_DOC.md#val-parsefile) | `TomlConfig.config -> string -> doc` |
| val | [`parseWith`](../sig/TOML_DOC.md#val-parsewith) | `TomlConfig.config -> string -> doc` |
| val | [`prependArray`](../sig/TOML_DOC.md#val-prependarray) | `doc * TomlPath.path * Toml.value -> doc` |
| val | [`renameKey`](../sig/TOML_DOC.md#val-renamekey) | `doc * TomlPath.path * string * string -> doc` |
| val | [`set`](../sig/TOML_DOC.md#val-set) | `doc * TomlPath.path * Toml.value -> doc` |
| val | [`setArrayLayout`](../sig/TOML_DOC.md#val-setarraylayout) | `doc * TomlPath.path * array_layout -> doc` |
| val | [`setFooterComment`](../sig/TOML_DOC.md#val-setfootercomment) | `doc * string option -> doc` |
| val | [`setHeaderComment`](../sig/TOML_DOC.md#val-setheadercomment) | `doc * TomlPath.path * string option -> doc` |
| val | [`setInlineComment`](../sig/TOML_DOC.md#val-setinlinecomment) | `doc * TomlPath.path * string option -> doc` |
| val | [`setIntRadix`](../sig/TOML_DOC.md#val-setintradix) | `doc * TomlPath.path * TomlStream.int_radix -> doc` |
| val | [`setStringStyle`](../sig/TOML_DOC.md#val-setstringstyle) | `doc * TomlPath.path * TomlStream.string_style -> doc` |
| val | [`setTableForm`](../sig/TOML_DOC.md#val-settableform) | `doc * TomlPath.path * table_form -> doc` |
| val | [`toBytes`](../sig/TOML_DOC.md#val-tobytes) | `doc -> Word8Vector.vector` |
| val | [`toString`](../sig/TOML_DOC.md#val-tostring) | `doc -> string` |
| val | [`toValue`](../sig/TOML_DOC.md#val-tovalue) | `doc -> Toml.value` |
| val | [`updateFile`](../sig/TOML_DOC.md#val-updatefile) | `TomlConfig.config -> string -> (doc -> doc) -> diff_stats` |
| val | [`writeFile`](../sig/TOML_DOC.md#val-writefile) | `string -> doc -> unit` |

---

<sub>Generated by runedoc from lib/toml/toml\_doc.sml; do not edit.</sub>
