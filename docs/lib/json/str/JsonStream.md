# structure JsonStream

[JSON](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **JsonStream**

|  |  |
| --- | --- |
| Signature | [`JSON_STREAM`](../sig/JSON_STREAM.md) |
| Status | required |
| Members | 27 |
| Tests | not listed |
| Source | [lib/json/json\_stream.sml](../../../../lib/json/json_stream.sml) |

## Synopsis

```sml
structure JsonStream :> JSON_STREAM
```

## Members

What each means is on [`JSON_STREAM`](../sig/JSON_STREAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`comment_kind`](../sig/JSON_STREAM.md#type-comment_kind) | `LineComment` &#124; `BlockComment` |
| datatype | [`event`](../sig/JSON_STREAM.md#type-event) | `NullVal` &#124; `BoolVal` &#124; `NumberVal` &#124; `StringVal` &#124; `ArrayStart` &#124; `ArrayEnd` &#124; `ObjectStart` &#124; `ObjectKey` &#124; `ObjectEnd` &#124; `Comment` |
| type | [`push_decoder`](../sig/JSON_STREAM.md#type-push_decoder) | *a type of its own* |
| type | [`reader`](../sig/JSON_STREAM.md#type-reader) | *a type of its own* |
| datatype | [`stream_mode`](../sig/JSON_STREAM.md#type-stream_mode) | `SingleValue` &#124; `Ndjson` &#124; `Rfc7464Seq` |
| type | [`writer`](../sig/JSON_STREAM.md#type-writer) | *a type of its own* |
| val | [`app`](../sig/JSON_STREAM.md#val-app) | `(event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} -> unit) -> reader -> unit` |
| val | [`feed`](../sig/JSON_STREAM.md#val-feed) | `push_decoder * Word8VectorSlice.slice -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list * push_decoder` |
| val | [`finishPush`](../sig/JSON_STREAM.md#val-finishpush) | `push_decoder -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list` |
| val | [`finishWriter`](../sig/JSON_STREAM.md#val-finishwriter) | `writer -> unit` |
| val | [`fold`](../sig/JSON_STREAM.md#val-fold) | `(event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} * 'a -> 'a) -> 'a -> reader -> 'a` |
| val | [`fromBinStream`](../sig/JSON_STREAM.md#val-frombinstream) | `JsonConfig.config -> BinIO.instream -> reader` |
| val | [`fromBytes`](../sig/JSON_STREAM.md#val-frombytes) | `JsonConfig.config -> Word8Vector.vector -> reader` |
| val | [`fromChunks`](../sig/JSON_STREAM.md#val-fromchunks) | `JsonConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader` |
| val | [`fromChunksMode`](../sig/JSON_STREAM.md#val-fromchunksmode) | `stream_mode -> JsonConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader` |
| val | [`fromString`](../sig/JSON_STREAM.md#val-fromstring) | `JsonConfig.config -> string -> reader` |
| val | [`fromStringMode`](../sig/JSON_STREAM.md#val-fromstringmode) | `stream_mode -> JsonConfig.config -> string -> reader` |
| val | [`fromSubstring`](../sig/JSON_STREAM.md#val-fromsubstring) | `JsonConfig.config -> Substring.substring -> reader` |
| val | [`fromTextStream`](../sig/JSON_STREAM.md#val-fromtextstream) | `JsonConfig.config -> TextIO.instream -> reader` |
| val | [`next`](../sig/JSON_STREAM.md#val-next) | `reader -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) option` |
| val | [`pushDecoder`](../sig/JSON_STREAM.md#val-pushdecoder) | `JsonConfig.config -> push_decoder` |
| val | [`pushDecoderMode`](../sig/JSON_STREAM.md#val-pushdecodermode) | `stream_mode -> JsonConfig.config -> push_decoder` |
| val | [`toList`](../sig/JSON_STREAM.md#val-tolist) | `reader -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list` |
| val | [`writeEvent`](../sig/JSON_STREAM.md#val-writeevent) | `writer * event -> unit` |
| val | [`writerToBinStream`](../sig/JSON_STREAM.md#val-writertobinstream) | `{asciiOnly : bool, canonical : bool, indent : int option, lineEnding : string, sortKeys : bool, trailingComma : bool, width : int} -> BinIO.outstream -> writer` |
| val | [`writerToSink`](../sig/JSON_STREAM.md#val-writertosink) | `{asciiOnly : bool, canonical : bool, indent : int option, lineEnding : string, sortKeys : bool, trailingComma : bool, width : int} -> (string -> unit) -> writer` |
| val | [`writerToTextStream`](../sig/JSON_STREAM.md#val-writertotextstream) | `{asciiOnly : bool, canonical : bool, indent : int option, lineEnding : string, sortKeys : bool, trailingComma : bool, width : int} -> TextIO.outstream -> writer` |

---

<sub>Generated by runedoc from lib/json/json\_stream.sml; do not edit.</sub>
