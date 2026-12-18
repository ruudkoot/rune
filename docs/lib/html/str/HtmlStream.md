# structure HtmlStream

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **HtmlStream**

|  |  |
| --- | --- |
| Signature | [`HTML_STREAM`](../sig/HTML_STREAM.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/html/html\_stream.sml](../../../../lib/html/html_stream.sml) |

## Synopsis

```sml
structure HtmlStream :> HTML_STREAM
```

## Members

What each means is on [`HTML_STREAM`](../sig/HTML_STREAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`initial_state`](../sig/HTML_STREAM.md#type-initial_state) | `DataState` &#124; `RcdataState` &#124; `RawtextState` &#124; `ScriptDataState` &#124; `PlaintextState` &#124; `CdataSectionState` |
| type | [`push_decoder`](../sig/HTML_STREAM.md#type-push_decoder) | *a type of its own* |
| type | [`raw_attr`](../sig/HTML_STREAM.md#type-raw_attr) | `{name : string, value : string}` |
| type | [`reader`](../sig/HTML_STREAM.md#type-reader) | *a type of its own* |
| datatype | [`token`](../sig/HTML_STREAM.md#type-token) | `Doctype` &#124; `StartTag` &#124; `EndTag` &#124; `Comment` &#124; `ProcessingInstruction` &#124; `Characters` &#124; `Eof` |
| datatype | [`token_mode`](../sig/HTML_STREAM.md#type-token_mode) | `TrackContext` &#124; `RawSpec` |
| datatype | [`write_event`](../sig/HTML_STREAM.md#type-write_event) | `WriteDoctype` &#124; `WriteStartTag` &#124; `WriteVoidTag` &#124; `WriteEndTag` &#124; `WriteText` &#124; `WriteRawText` &#124; `WriteComment` &#124; `WriteProcessingInstruction` |
| type | [`write_options`](../sig/HTML_STREAM.md#type-write_options) | `{encoding : WhatwgEncoding.encoding, escapeNbsp : bool, escapeNonAscii : bool, minimizeBooleanAttrs : bool, validateBalance : bool}` |
| type | [`writer`](../sig/HTML_STREAM.md#type-writer) | *a type of its own* |
| val | [`app`](../sig/HTML_STREAM.md#val-app) | `(token * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} -> unit) -> reader -> unit` |
| val | [`defaultWriteOptions`](../sig/HTML_STREAM.md#val-defaultwriteoptions) | `write_options` |
| val | [`errors`](../sig/HTML_STREAM.md#val-errors) | `reader -> {category : HtmlPos.error_category, code : string, context : string option, message : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} list` |
| val | [`feed`](../sig/HTML_STREAM.md#val-feed) | `push_decoder * Word8VectorSlice.slice -> (token * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list * push_decoder` |
| val | [`finishPush`](../sig/HTML_STREAM.md#val-finishpush) | `push_decoder -> (token * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list * {category : HtmlPos.error_category, code : string, context : string option, message : string, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}} list` |
| val | [`finishWriter`](../sig/HTML_STREAM.md#val-finishwriter) | `writer -> unit` |
| val | [`fold`](../sig/HTML_STREAM.md#val-fold) | `(token * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} * 'a -> 'a) -> 'a -> reader -> 'a` |
| val | [`fromBinStream`](../sig/HTML_STREAM.md#val-frombinstream) | `HtmlConfig.config -> BinIO.instream -> reader` |
| val | [`fromBytes`](../sig/HTML_STREAM.md#val-frombytes) | `HtmlConfig.config -> Word8Vector.vector -> reader` |
| val | [`fromChunks`](../sig/HTML_STREAM.md#val-fromchunks) | `HtmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader` |
| val | [`fromString`](../sig/HTML_STREAM.md#val-fromstring) | `HtmlConfig.config -> string -> reader` |
| val | [`fromStringWith`](../sig/HTML_STREAM.md#val-fromstringwith) | `HtmlConfig.config -> token_mode -> string -> reader` |
| val | [`fromSubstring`](../sig/HTML_STREAM.md#val-fromsubstring) | `HtmlConfig.config -> Substring.substring -> reader` |
| val | [`fromTextStream`](../sig/HTML_STREAM.md#val-fromtextstream) | `HtmlConfig.config -> TextIO.instream -> reader` |
| val | [`next`](../sig/HTML_STREAM.md#val-next) | `reader -> (token * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) option` |
| val | [`pushDecoder`](../sig/HTML_STREAM.md#val-pushdecoder) | `HtmlConfig.config -> push_decoder` |
| val | [`pushDecoderWith`](../sig/HTML_STREAM.md#val-pushdecoderwith) | `HtmlConfig.config -> token_mode -> push_decoder` |
| val | [`writeEvent`](../sig/HTML_STREAM.md#val-writeevent) | `writer * write_event -> unit` |
| val | [`writerToBinStream`](../sig/HTML_STREAM.md#val-writertobinstream) | `write_options -> BinIO.outstream -> writer` |
| val | [`writerToSink`](../sig/HTML_STREAM.md#val-writertosink) | `write_options -> (string -> unit) -> writer` |
| val | [`writerToTextStream`](../sig/HTML_STREAM.md#val-writertotextstream) | `write_options -> TextIO.outstream -> writer` |

---

<sub>Generated by runedoc from lib/html/html\_stream.sml; do not edit.</sub>
