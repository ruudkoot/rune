# structure TomlStream

[TOML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **TomlStream**

|  |  |
| --- | --- |
| Signature | [`TOML_STREAM`](../sig/TOML_STREAM.md) |
| Status | required |
| Members | 26 |
| Tests | not listed |
| Source | [lib/toml/toml\_stream.sml](../../../../lib/toml/toml_stream.sml) |

## Synopsis

```sml
structure TomlStream :> TOML_STREAM
```

## Members

What each means is on [`TOML_STREAM`](../sig/TOML_STREAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`event`](../sig/TOML_STREAM.md#type-event) | `DocumentStart` &#124; `DocumentEnd` &#124; `TableHeader` &#124; `ArrayTableHeader` &#124; `Key` &#124; `BoolVal` &#124; `IntVal` &#124; `FloatVal` &#124; `StringVal` &#124; `TemporalVal` &#124; `ArrayStart` &#124; `ArrayEnd` &#124; `InlineTableStart` &#124; `InlineTableEnd` &#124; `Comment` |
| datatype | [`int_radix`](../sig/TOML_STREAM.md#type-int_radix) | `Decimal` &#124; `Hex` &#124; `Octal` &#124; `Binary` |
| type | [`key_part`](../sig/TOML_STREAM.md#type-key_part) | `{name : string, style : key_style}` |
| datatype | [`key_style`](../sig/TOML_STREAM.md#type-key_style) | `BareKey` &#124; `BasicKey` &#124; `LiteralKey` |
| type | [`push_decoder`](../sig/TOML_STREAM.md#type-push_decoder) | *a type of its own* |
| type | [`reader`](../sig/TOML_STREAM.md#type-reader) | *a type of its own* |
| datatype | [`string_style`](../sig/TOML_STREAM.md#type-string_style) | `Basic` &#124; `MultilineBasic` &#124; `Literal` &#124; `MultilineLiteral` |
| type | [`writer`](../sig/TOML_STREAM.md#type-writer) | *a type of its own* |
| val | [`app`](../sig/TOML_STREAM.md#val-app) | `(event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} -> unit) -> reader -> unit` |
| val | [`feed`](../sig/TOML_STREAM.md#val-feed) | `push_decoder * Word8VectorSlice.slice -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list * push_decoder` |
| val | [`finishPush`](../sig/TOML_STREAM.md#val-finishpush) | `push_decoder -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list` |
| val | [`finishWriter`](../sig/TOML_STREAM.md#val-finishwriter) | `writer -> unit` |
| val | [`fold`](../sig/TOML_STREAM.md#val-fold) | `(event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} * 'a -> 'a) -> 'a -> reader -> 'a` |
| val | [`fromBinStream`](../sig/TOML_STREAM.md#val-frombinstream) | `TomlConfig.config -> BinIO.instream -> reader` |
| val | [`fromBytes`](../sig/TOML_STREAM.md#val-frombytes) | `TomlConfig.config -> Word8Vector.vector -> reader` |
| val | [`fromChunks`](../sig/TOML_STREAM.md#val-fromchunks) | `TomlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader` |
| val | [`fromString`](../sig/TOML_STREAM.md#val-fromstring) | `TomlConfig.config -> string -> reader` |
| val | [`fromSubstring`](../sig/TOML_STREAM.md#val-fromsubstring) | `TomlConfig.config -> Substring.substring -> reader` |
| val | [`fromTextStream`](../sig/TOML_STREAM.md#val-fromtextstream) | `TomlConfig.config -> TextIO.instream -> reader` |
| val | [`next`](../sig/TOML_STREAM.md#val-next) | `reader -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) option` |
| val | [`pushDecoder`](../sig/TOML_STREAM.md#val-pushdecoder) | `TomlConfig.config -> push_decoder` |
| val | [`toList`](../sig/TOML_STREAM.md#val-tolist) | `reader -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list` |
| val | [`writeEvent`](../sig/TOML_STREAM.md#val-writeevent) | `writer * event -> unit` |
| val | [`writerToBinStream`](../sig/TOML_STREAM.md#val-writertobinstream) | `{indent : int, inlineTableMaxKeys : int, lineEnding : string, multilineStrings : bool, preferInlineTables : bool, sortKeys : bool, trailingComma : bool, version : TomlConfig.version, width : int} -> BinIO.outstream -> writer` |
| val | [`writerToSink`](../sig/TOML_STREAM.md#val-writertosink) | `{indent : int, inlineTableMaxKeys : int, lineEnding : string, multilineStrings : bool, preferInlineTables : bool, sortKeys : bool, trailingComma : bool, version : TomlConfig.version, width : int} -> (string -> unit) -> writer` |
| val | [`writerToTextStream`](../sig/TOML_STREAM.md#val-writertotextstream) | `{indent : int, inlineTableMaxKeys : int, lineEnding : string, multilineStrings : bool, preferInlineTables : bool, sortKeys : bool, trailingComma : bool, version : TomlConfig.version, width : int} -> TextIO.outstream -> writer` |

---

<sub>Generated by runedoc from lib/toml/toml\_stream.sml; do not edit.</sub>
