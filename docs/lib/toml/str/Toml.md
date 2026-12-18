# structure Toml

[TOML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **Toml**

|  |  |
| --- | --- |
| Signature | [`TOML`](../sig/TOML.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/toml/toml.sml](../../../../lib/toml/toml.sml) |

## Synopsis

```sml
structure Toml :> TOML
```

## Members

What each means is on [`TOML`](../sig/TOML.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`null_policy`](../sig/TOML.md#type-null_policy) | `RejectNull` &#124; `OmitNullFields` &#124; `NullAsEmptyString` |
| datatype | [`role`](../sig/TOML.md#type-role) | `TableHeaderRole` &#124; `KeyRole` &#124; `StringRole` &#124; `NumberRole` &#124; `BoolRole` &#124; `DateTimeRole` &#124; `CommentRole` &#124; `PunctRole` |
| type | [`table`](../sig/TOML.md#type-table) | `(string * value) list` |
| datatype | [`value`](../sig/TOML.md#type-value) | `Bool` &#124; `Int` &#124; `Float` &#124; `String` &#124; `OffsetDateTime` &#124; `LocalDateTime` &#124; `LocalDate` &#124; `LocalTime` &#124; `Array` &#124; `Table` |
| val | [`compare`](../sig/TOML.md#val-compare) | `value * value -> order` |
| val | [`encode`](../sig/TOML.md#val-encode) | `value -> string` |
| val | [`encodeTable`](../sig/TOML.md#val-encodetable) | `{indent : int, inlineTableMaxKeys : int, lineEnding : string, multilineStrings : bool, preferInlineTables : bool, sortKeys : bool, trailingComma : bool, version : TomlConfig.version, width : int} -> table -> string` |
| val | [`encodeWith`](../sig/TOML.md#val-encodewith) | `{indent : int, inlineTableMaxKeys : int, lineEnding : string, multilineStrings : bool, preferInlineTables : bool, sortKeys : bool, trailingComma : bool, version : TomlConfig.version, width : int} -> value -> string` |
| val | [`equal`](../sig/TOML.md#val-equal) | `value * value -> bool` |
| val | [`equalSemantic`](../sig/TOML.md#val-equalsemantic) | `value * value -> bool` |
| val | [`fromJson`](../sig/TOML.md#val-fromjson) | `null_policy -> Json.value -> value` |
| val | [`fromJsonStrict`](../sig/TOML.md#val-fromjsonstrict) | `Json.value -> value` |
| val | [`fromTaggedJson`](../sig/TOML.md#val-fromtaggedjson) | `Json.value -> value` |
| val | [`getField`](../sig/TOML.md#val-getfield) | `string * value -> value option` |
| val | [`getIn`](../sig/TOML.md#val-getin) | `string list * value -> value option` |
| val | [`getIndex`](../sig/TOML.md#val-getindex) | `int * value -> value option` |
| val | [`keys`](../sig/TOML.md#val-keys) | `value -> string list` |
| val | [`parse`](../sig/TOML.md#val-parse) | `string -> value` |
| val | [`parseBytes`](../sig/TOML.md#val-parsebytes) | `TomlConfig.config -> Word8Vector.vector -> value` |
| val | [`parseFile`](../sig/TOML.md#val-parsefile) | `TomlConfig.config -> string -> value` |
| val | [`parseTable`](../sig/TOML.md#val-parsetable) | `TomlConfig.config -> string -> table` |
| val | [`parseWith`](../sig/TOML.md#val-parsewith) | `TomlConfig.config -> string -> value` |
| val | [`pretty`](../sig/TOML.md#val-pretty) | `int -> value -> string` |
| val | [`prettyWith`](../sig/TOML.md#val-prettywith) | `{indent : int, inlineTableMaxKeys : int, lineEnding : string, multilineStrings : bool, preferInlineTables : bool, sortKeys : bool, trailingComma : bool, version : TomlConfig.version, width : int} -> int -> value -> string` |
| val | [`toArray`](../sig/TOML.md#val-toarray) | `value -> value list option` |
| val | [`toBool`](../sig/TOML.md#val-tobool) | `value -> bool option` |
| val | [`toDoc`](../sig/TOML.md#val-todoc) | `{indent : int, inlineTableMaxKeys : int, lineEnding : string, multilineStrings : bool, preferInlineTables : bool, sortKeys : bool, trailingComma : bool, version : TomlConfig.version, width : int} -> value -> role Pretty.doc` |
| val | [`toInt`](../sig/TOML.md#val-toint) | `value -> int option` |
| val | [`toIntInf`](../sig/TOML.md#val-tointinf) | `value -> IntInf.int option` |
| val | [`toJson`](../sig/TOML.md#val-tojson) | `value -> Json.value` |
| val | [`toJsonStrict`](../sig/TOML.md#val-tojsonstrict) | `value -> Json.value` |
| val | [`toLocalDate`](../sig/TOML.md#val-tolocaldate) | `value -> CivilDate.t option` |
| val | [`toLocalDateTime`](../sig/TOML.md#val-tolocaldatetime) | `value -> DateTime.plain option` |
| val | [`toLocalTime`](../sig/TOML.md#val-tolocaltime) | `value -> TimeOfDay.t option` |
| val | [`toOffsetDateTime`](../sig/TOML.md#val-tooffsetdatetime) | `value -> {instant : DateTime.instant, offset : TomlDateTime.offset_style} option` |
| val | [`toReal`](../sig/TOML.md#val-toreal) | `value -> real option` |
| val | [`toStringVal`](../sig/TOML.md#val-tostringval) | `value -> string option` |
| val | [`toTable`](../sig/TOML.md#val-totable) | `value -> table option` |
| val | [`toTaggedJson`](../sig/TOML.md#val-totaggedjson) | `value -> Json.value` |
| val | [`writeFile`](../sig/TOML.md#val-writefile) | `{indent : int, inlineTableMaxKeys : int, lineEnding : string, multilineStrings : bool, preferInlineTables : bool, sortKeys : bool, trailingComma : bool, version : TomlConfig.version, width : int} -> string -> value -> unit` |

---

<sub>Generated by runedoc from lib/toml/toml.sml; do not edit.</sub>
