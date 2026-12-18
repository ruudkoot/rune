# structure Ini

[INI](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **Ini**

|  |  |
| --- | --- |
| Signature | [`INI`](../sig/INI.md) |
| Status | required |
| Members | 51 |
| Tests | not listed |
| Source | [lib/ini/ini.sml](../../../../lib/ini/ini.sml) |

## Synopsis

```sml
structure Ini :> INI
```

## Members

What each means is on [`INI`](../sig/INI.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`diff_entry`](../sig/INI.md#type-diff_entry) | `AddedSection` &#124; `RemovedSection` &#124; `AddedKey` &#124; `RemovedKey` &#124; `ChangedKey` |
| type | [`document`](../sig/INI.md#type-document) | *a type of its own* |
| type | [`entry`](../sig/INI.md#type-entry) | `{arrayKey : IniStream.array_key option, key : string, rawValue : string option, value : string option}` |
| datatype | [`json_multi_policy`](../sig/INI.md#type-json_multi_policy) | `JsonLastValue` &#124; `JsonArrayOnMulti` &#124; `JsonAlwaysArray` |
| datatype | [`role`](../sig/INI.md#type-role) | `SectionRole` &#124; `SubsectionRole` &#124; `KeyRole` &#124; `DelimiterRole` &#124; `ValueRole` &#124; `CommentRole` &#124; `PunctRole` |
| type | [`section`](../sig/INI.md#type-section) | `{entries : entry list, header : section_key}` |
| datatype | [`section_key`](../sig/INI.md#type-section_key) | `Root` &#124; `Section` |
| val | [`add`](../sig/INI.md#val-add) | `document * section_key * string * string -> document` |
| val | [`compare`](../sig/INI.md#val-compare) | `document * document -> order` |
| val | [`configOf`](../sig/INI.md#val-configof) | `document -> IniConfig.config` |
| val | [`diff`](../sig/INI.md#val-diff) | `document * document -> diff_entry list` |
| val | [`empty`](../sig/INI.md#val-empty) | `IniConfig.config -> document` |
| val | [`encode`](../sig/INI.md#val-encode) | `document -> string` |
| val | [`encodeWith`](../sig/INI.md#val-encodewith) | `{blankLineBetweenSections : bool, commentPrefix : char, delimiter : char, dialect : IniConfig.dialect, emitBom : bool, encoding : Encoding.scheme, indent : string, lineEnding : string, quoteValues : bool, sortKeys : bool, sortSections : bool, spaceAroundDelimiter : bool} -> document -> string` |
| val | [`entries`](../sig/INI.md#val-entries) | `document * section_key -> entry list` |
| val | [`equal`](../sig/INI.md#val-equal) | `document * document -> bool` |
| val | [`fromJson`](../sig/INI.md#val-fromjson) | `IniConfig.config -> Json.value -> document` |
| val | [`get`](../sig/INI.md#val-get) | `document * section_key * string -> string option` |
| val | [`getAll`](../sig/INI.md#val-getall) | `document * section_key * string -> string list` |
| val | [`getBool`](../sig/INI.md#val-getbool) | `document * section_key * string -> bool option` |
| val | [`getGitInt`](../sig/INI.md#val-getgitint) | `document * section_key * string -> IntInf.int option` |
| val | [`getInt`](../sig/INI.md#val-getint) | `document * section_key * string -> int option` |
| val | [`getIntInf`](../sig/INI.md#val-getintinf) | `document * section_key * string -> IntInf.int option` |
| val | [`getList`](../sig/INI.md#val-getlist) | `char -> document * section_key * string -> string list option` |
| val | [`getLocalized`](../sig/INI.md#val-getlocalized) | `document * section_key * string * string -> string option` |
| val | [`getOr`](../sig/INI.md#val-getor) | `document * section_key * string * string -> string` |
| val | [`getRaw`](../sig/INI.md#val-getraw) | `document * section_key * string -> string option option` |
| val | [`getReal`](../sig/INI.md#val-getreal) | `document * section_key * string -> real option` |
| val | [`hasKey`](../sig/INI.md#val-haskey) | `document * section_key * string -> bool` |
| val | [`hasSection`](../sig/INI.md#val-hassection) | `document * section_key -> bool` |
| val | [`keys`](../sig/INI.md#val-keys) | `document * section_key -> string list` |
| val | [`merge`](../sig/INI.md#val-merge) | `document * document -> document` |
| val | [`parse`](../sig/INI.md#val-parse) | `string -> document` |
| val | [`parseBytes`](../sig/INI.md#val-parsebytes) | `IniConfig.config -> Word8Vector.vector -> document` |
| val | [`parseFile`](../sig/INI.md#val-parsefile) | `IniConfig.config -> string -> document` |
| val | [`parseWith`](../sig/INI.md#val-parsewith) | `IniConfig.config -> string -> document` |
| val | [`pretty`](../sig/INI.md#val-pretty) | `int -> document -> string` |
| val | [`prettyWith`](../sig/INI.md#val-prettywith) | `{blankLineBetweenSections : bool, commentPrefix : char, delimiter : char, dialect : IniConfig.dialect, emitBom : bool, encoding : Encoding.scheme, indent : string, lineEnding : string, quoteValues : bool, sortKeys : bool, sortSections : bool, spaceAroundDelimiter : bool} -> int -> document -> string` |
| val | [`remove`](../sig/INI.md#val-remove) | `document * section_key * string -> document` |
| val | [`removeSection`](../sig/INI.md#val-removesection) | `document * section_key -> document` |
| val | [`resolveWith`](../sig/INI.md#val-resolvewith) | `{fallback : (string option * string -> string option) option, maxDepth : int, maxExpandedBytes : int, mode : IniConfig.interpolation_mode} -> document -> document` |
| val | [`sec`](../sig/INI.md#val-sec) | `string -> section_key` |
| val | [`sections`](../sig/INI.md#val-sections) | `document -> section_key list` |
| val | [`set`](../sig/INI.md#val-set) | `document * section_key * string * string -> document` |
| val | [`setAll`](../sig/INI.md#val-setall) | `document * section_key * string * string list -> document` |
| val | [`subsec`](../sig/INI.md#val-subsec) | `string * string -> section_key` |
| val | [`toBytes`](../sig/INI.md#val-tobytes) | `{blankLineBetweenSections : bool, commentPrefix : char, delimiter : char, dialect : IniConfig.dialect, emitBom : bool, encoding : Encoding.scheme, indent : string, lineEnding : string, quoteValues : bool, sortKeys : bool, sortSections : bool, spaceAroundDelimiter : bool} -> document -> Word8Vector.vector` |
| val | [`toDoc`](../sig/INI.md#val-todoc) | `{blankLineBetweenSections : bool, commentPrefix : char, delimiter : char, dialect : IniConfig.dialect, emitBom : bool, encoding : Encoding.scheme, indent : string, lineEnding : string, quoteValues : bool, sortKeys : bool, sortSections : bool, spaceAroundDelimiter : bool} -> document -> role Pretty.doc` |
| val | [`toJson`](../sig/INI.md#val-tojson) | `json_multi_policy -> document -> Json.value` |
| val | [`toList`](../sig/INI.md#val-tolist) | `document -> section list` |
| val | [`writeFile`](../sig/INI.md#val-writefile) | `{blankLineBetweenSections : bool, commentPrefix : char, delimiter : char, dialect : IniConfig.dialect, emitBom : bool, encoding : Encoding.scheme, indent : string, lineEnding : string, quoteValues : bool, sortKeys : bool, sortSections : bool, spaceAroundDelimiter : bool} -> string -> document -> unit` |

---

<sub>Generated by runedoc from lib/ini/ini.sml; do not edit.</sub>
