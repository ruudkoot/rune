# structure YamlNode

[YAML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **YamlNode**

|  |  |
| --- | --- |
| Signature | [`YAML_NODE`](../sig/YAML_NODE.md) |
| Status | required |
| Members | 25 |
| Tests | not listed |
| Source | [lib/yaml/yaml\_node.sml](../../../../lib/yaml/yaml_node.sml) |

## Synopsis

```sml
structure YamlNode :> YAML_NODE
```

## Members

What each means is on [`YAML_NODE`](../sig/YAML_NODE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`document`](../sig/YAML_NODE.md#type-document) | `{explicitEnd : bool, explicitStart : bool, root : node, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, tags : {handleName : string, prefix : string} list, version : {major : int, minor : int} option}` |
| type | [`map_data`](../sig/YAML_NODE.md#type-map_data) | `{anchor : string option, entries : 'a map_entry_data list, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, style : YamlSchema.collection_style, tag : string option}` |
| type | [`map_entry`](../sig/YAML_NODE.md#type-map_entry) | `{key : node, value : node}` |
| type | [`map_entry_data`](../sig/YAML_NODE.md#type-map_entry_data) | `{key : 'a, value : 'a}` |
| type | [`map_node`](../sig/YAML_NODE.md#type-map_node) | `{anchor : string option, entries : map_entry list, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, style : YamlSchema.collection_style, tag : string option}` |
| datatype | [`node`](../sig/YAML_NODE.md#type-node) | `Scalar` &#124; `Seq` &#124; `Map` &#124; `Alias` |
| type | [`scalar_data`](../sig/YAML_NODE.md#type-scalar_data) | `{anchor : string option, chomp : YamlSchema.chomp, plainImplicit : bool, quotedImplicit : bool, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, style : YamlSchema.scalar_style, tag : string option, value : string}` |
| type | [`seq_data`](../sig/YAML_NODE.md#type-seq_data) | `{anchor : string option, items : 'a list, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, style : YamlSchema.collection_style, tag : string option}` |
| type | [`seq_node`](../sig/YAML_NODE.md#type-seq_node) | `{anchor : string option, items : node list, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, style : YamlSchema.collection_style, tag : string option}` |
| type | [`stream`](../sig/YAML_NODE.md#type-stream) | `{documents : document list, encoding : Encoding.scheme}` |
| val | [`anchorOf`](../sig/YAML_NODE.md#val-anchorof) | `node -> string option` |
| val | [`anchorsOf`](../sig/YAML_NODE.md#val-anchorsof) | `document -> (string * node) list` |
| val | [`encode`](../sig/YAML_NODE.md#val-encode) | `{canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int} -> stream -> string` |
| val | [`encodeDoc`](../sig/YAML_NODE.md#val-encodedoc) | `{canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int} -> document -> string` |
| val | [`fromEvents`](../sig/YAML_NODE.md#val-fromevents) | `(YamlStream.event * {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}) list -> stream` |
| val | [`hasCycles`](../sig/YAML_NODE.md#val-hascycles) | `document -> bool` |
| val | [`parse`](../sig/YAML_NODE.md#val-parse) | `string -> document` |
| val | [`parseBytes`](../sig/YAML_NODE.md#val-parsebytes) | `YamlConfig.config -> Word8Vector.vector -> stream` |
| val | [`parseFile`](../sig/YAML_NODE.md#val-parsefile) | `YamlConfig.config -> string -> stream` |
| val | [`parseStream`](../sig/YAML_NODE.md#val-parsestream) | `string -> stream` |
| val | [`parseStreamWith`](../sig/YAML_NODE.md#val-parsestreamwith) | `YamlConfig.config -> string -> stream` |
| val | [`parseWith`](../sig/YAML_NODE.md#val-parsewith) | `YamlConfig.config -> string -> document` |
| val | [`spanOf`](../sig/YAML_NODE.md#val-spanof) | `node -> {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}` |
| val | [`tagOf`](../sig/YAML_NODE.md#val-tagof) | `node -> string option` |
| val | [`toEvents`](../sig/YAML_NODE.md#val-toevents) | `stream -> YamlStream.event list` |

---

<sub>Generated by runedoc from lib/yaml/yaml\_node.sml; do not edit.</sub>
