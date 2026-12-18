# structure YamlStream

[YAML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **YamlStream**

|  |  |
| --- | --- |
| Signature | [`YAML_STREAM`](../sig/YAML_STREAM.md) |
| Status | required |
| Members | 26 |
| Tests | not listed |
| Source | [lib/yaml/yaml\_stream.sml](../../../../lib/yaml/yaml_stream.sml) |

## Synopsis

```sml
structure YamlStream :> YAML_STREAM
```

## Members

What each means is on [`YAML_STREAM`](../sig/YAML_STREAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`event`](../sig/YAML_STREAM.md#type-event) | `StreamStart` &#124; `StreamEnd` &#124; `DocumentStart` &#124; `DocumentEnd` &#124; `Alias` &#124; `Scalar` &#124; `SequenceStart` &#124; `SequenceEnd` &#124; `MappingStart` &#124; `MappingEnd` &#124; `Comment` |
| type | [`push_decoder`](../sig/YAML_STREAM.md#type-push_decoder) | *a type of its own* |
| type | [`reader`](../sig/YAML_STREAM.md#type-reader) | *a type of its own* |
| type | [`tag_directive`](../sig/YAML_STREAM.md#type-tag_directive) | `{handleName : string, prefix : string}` |
| type | [`version`](../sig/YAML_STREAM.md#type-version) | `{major : int, minor : int}` |
| type | [`writer`](../sig/YAML_STREAM.md#type-writer) | *a type of its own* |
| val | [`app`](../sig/YAML_STREAM.md#val-app) | `(event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} -> unit) -> reader -> unit` |
| val | [`feed`](../sig/YAML_STREAM.md#val-feed) | `push_decoder * Word8VectorSlice.slice -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list * push_decoder` |
| val | [`finishPush`](../sig/YAML_STREAM.md#val-finishpush) | `push_decoder -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list` |
| val | [`finishWriter`](../sig/YAML_STREAM.md#val-finishwriter) | `writer -> unit` |
| val | [`fold`](../sig/YAML_STREAM.md#val-fold) | `(event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} * 'a -> 'a) -> 'a -> reader -> 'a` |
| val | [`fromBinStream`](../sig/YAML_STREAM.md#val-frombinstream) | `YamlConfig.config -> BinIO.instream -> reader` |
| val | [`fromBytes`](../sig/YAML_STREAM.md#val-frombytes) | `YamlConfig.config -> Word8Vector.vector -> reader` |
| val | [`fromChunks`](../sig/YAML_STREAM.md#val-fromchunks) | `YamlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader` |
| val | [`fromString`](../sig/YAML_STREAM.md#val-fromstring) | `YamlConfig.config -> string -> reader` |
| val | [`fromSubstring`](../sig/YAML_STREAM.md#val-fromsubstring) | `YamlConfig.config -> Substring.substring -> reader` |
| val | [`fromTextStream`](../sig/YAML_STREAM.md#val-fromtextstream) | `YamlConfig.config -> TextIO.instream -> reader` |
| val | [`next`](../sig/YAML_STREAM.md#val-next) | `reader -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) option` |
| val | [`parseTestEvents`](../sig/YAML_STREAM.md#val-parsetestevents) | `string -> event list` |
| val | [`pushDecoder`](../sig/YAML_STREAM.md#val-pushdecoder) | `YamlConfig.config -> push_decoder` |
| val | [`toList`](../sig/YAML_STREAM.md#val-tolist) | `reader -> (event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list` |
| val | [`toTestEvents`](../sig/YAML_STREAM.md#val-totestevents) | `event list -> string` |
| val | [`writeEvent`](../sig/YAML_STREAM.md#val-writeevent) | `writer * event -> unit` |
| val | [`writerToBinStream`](../sig/YAML_STREAM.md#val-writertobinstream) | `{canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int} -> BinIO.outstream -> writer` |
| val | [`writerToSink`](../sig/YAML_STREAM.md#val-writertosink) | `{canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int} -> (string -> unit) -> writer` |
| val | [`writerToTextStream`](../sig/YAML_STREAM.md#val-writertotextstream) | `{canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int} -> TextIO.outstream -> writer` |

---

<sub>Generated by runedoc from lib/yaml/yaml\_stream.sml; do not edit.</sub>
