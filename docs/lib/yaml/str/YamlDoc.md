# structure YamlDoc

[YAML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **YamlDoc**

|  |  |
| --- | --- |
| Signature | [`YAML_DOC`](../sig/YAML_DOC.md) |
| Status | required |
| Members | 54 |
| Tests | not listed |
| Source | [lib/yaml/yaml\_doc.sml](../../../../lib/yaml/yaml_doc.sml) |

## Synopsis

```sml
structure YamlDoc : YAML_DOC
```

## Members

What each means is on [`YAML_DOC`](../sig/YAML_DOC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`anchor_policy`](../sig/YAML_DOC.md#type-anchor_policy) | `UpdateAnchorInPlace` &#124; `DetachAlias` &#124; `RejectDanglingAnchor` &#124; `InlineBeforeDelete` |
| type | [`diff_stats`](../sig/YAML_DOC.md#type-diff_stats) | `{deletedNodes : int, insertedNodes : int, preservedBytes : int, rewrittenNodes : int, totalBytes : int}` |
| type | [`doc`](../sig/YAML_DOC.md#type-doc) | `{cfg : YamlConfig.config, defaultIndent : int, deleted : int, dirty : bool, docSpan : (int * int) option, emitOpts : {canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int}, explicitEnd : bool, explicitStart : bool, footerSpan : (int * int) option, headerSpan : (int * int) option, inserted : int, lineEnding : string, root : cst_node, source : string, tags : {handleName : string, prefix : string} list, version : {major : int, minor : int} option}` |
| type | [`stream`](../sig/YAML_DOC.md#type-stream) | `{bom : Encoding.bom option, cfg : YamlConfig.config, deleted : int, dirty : bool, docs : doc list, encoding : Encoding.scheme, inserted : int, lineEnding : string, source : string}` |
| val | [`appendDocument`](../sig/YAML_DOC.md#val-appenddocument) | `stream * doc -> stream` |
| val | [`appendSeq`](../sig/YAML_DOC.md#val-appendseq) | `doc * YamlPath.path * Yaml.value -> doc` |
| val | [`delete`](../sig/YAML_DOC.md#val-delete) | `doc * YamlPath.path -> doc` |
| val | [`deleteDocumentAt`](../sig/YAML_DOC.md#val-deletedocumentat) | `stream * int -> stream` |
| val | [`deleteWithPolicy`](../sig/YAML_DOC.md#val-deletewithpolicy) | `doc * anchor_policy * YamlPath.path -> doc` |
| val | [`diffStats`](../sig/YAML_DOC.md#val-diffstats) | `stream -> diff_stats` |
| val | [`documentAt`](../sig/YAML_DOC.md#val-documentat) | `stream * int -> doc` |
| val | [`documentCount`](../sig/YAML_DOC.md#val-documentcount) | `stream -> int` |
| val | [`documents`](../sig/YAML_DOC.md#val-documents) | `stream -> doc list` |
| val | [`exists`](../sig/YAML_DOC.md#val-exists) | `doc * YamlPath.path -> bool` |
| val | [`footerComment`](../sig/YAML_DOC.md#val-footercomment) | `doc * YamlPath.path -> string option` |
| val | [`fromNode`](../sig/YAML_DOC.md#val-fromnode) | `{canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int} -> {explicitEnd : bool, explicitStart : bool, root : YamlNode.node, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, tags : {handleName : string, prefix : string} list, version : {major : int, minor : int} option} -> doc` |
| val | [`fromValue`](../sig/YAML_DOC.md#val-fromvalue) | `{canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int} -> Yaml.value -> doc` |
| val | [`get`](../sig/YAML_DOC.md#val-get) | `doc * YamlPath.path -> Yaml.value option` |
| val | [`getNode`](../sig/YAML_DOC.md#val-getnode) | `doc * YamlPath.path -> YamlNode.node option` |
| val | [`headerComment`](../sig/YAML_DOC.md#val-headercomment) | `doc * YamlPath.path -> string option` |
| val | [`inlineComment`](../sig/YAML_DOC.md#val-inlinecomment) | `doc * YamlPath.path -> string option` |
| val | [`insertDocumentAt`](../sig/YAML_DOC.md#val-insertdocumentat) | `stream * int * doc -> stream` |
| val | [`insertMapAfter`](../sig/YAML_DOC.md#val-insertmapafter) | `doc * YamlPath.path * string * string * Yaml.value -> doc` |
| val | [`insertMapBefore`](../sig/YAML_DOC.md#val-insertmapbefore) | `doc * YamlPath.path * string * string * Yaml.value -> doc` |
| val | [`insertSeqAt`](../sig/YAML_DOC.md#val-insertseqat) | `doc * YamlPath.path * int * Yaml.value -> doc` |
| val | [`keys`](../sig/YAML_DOC.md#val-keys) | `doc * YamlPath.path -> Yaml.value list` |
| val | [`mapDocumentAt`](../sig/YAML_DOC.md#val-mapdocumentat) | `stream * int * (doc -> doc) -> stream` |
| val | [`mergeMap`](../sig/YAML_DOC.md#val-mergemap) | `doc * YamlPath.path * (string * Yaml.value) list -> doc` |
| val | [`modify`](../sig/YAML_DOC.md#val-modify) | `doc * YamlPath.path * (Yaml.value -> Yaml.value) -> doc` |
| val | [`parse`](../sig/YAML_DOC.md#val-parse) | `string -> doc` |
| val | [`parseBytes`](../sig/YAML_DOC.md#val-parsebytes) | `YamlConfig.config -> Word8Vector.vector -> stream` |
| val | [`parseFile`](../sig/YAML_DOC.md#val-parsefile) | `YamlConfig.config -> string -> stream` |
| val | [`parseStream`](../sig/YAML_DOC.md#val-parsestream) | `string -> stream` |
| val | [`parseStreamWith`](../sig/YAML_DOC.md#val-parsestreamwith) | `YamlConfig.config -> string -> stream` |
| val | [`parseWith`](../sig/YAML_DOC.md#val-parsewith) | `YamlConfig.config -> string -> doc` |
| val | [`prependSeq`](../sig/YAML_DOC.md#val-prependseq) | `doc * YamlPath.path * Yaml.value -> doc` |
| val | [`renameKey`](../sig/YAML_DOC.md#val-renamekey) | `doc * YamlPath.path * string * string -> doc` |
| val | [`set`](../sig/YAML_DOC.md#val-set) | `doc * YamlPath.path * Yaml.value -> doc` |
| val | [`setAnchor`](../sig/YAML_DOC.md#val-setanchor) | `doc * YamlPath.path * string option -> doc` |
| val | [`setCollectionStyle`](../sig/YAML_DOC.md#val-setcollectionstyle) | `doc * YamlPath.path * YamlSchema.collection_style -> doc` |
| val | [`setFooterComment`](../sig/YAML_DOC.md#val-setfootercomment) | `doc * YamlPath.path * string option -> doc` |
| val | [`setHeaderComment`](../sig/YAML_DOC.md#val-setheadercomment) | `doc * YamlPath.path * string option -> doc` |
| val | [`setInlineComment`](../sig/YAML_DOC.md#val-setinlinecomment) | `doc * YamlPath.path * string option -> doc` |
| val | [`setNode`](../sig/YAML_DOC.md#val-setnode) | `doc * YamlPath.path * YamlNode.node -> doc` |
| val | [`setScalarStyle`](../sig/YAML_DOC.md#val-setscalarstyle) | `doc * YamlPath.path * YamlSchema.scalar_style -> doc` |
| val | [`setTag`](../sig/YAML_DOC.md#val-settag) | `doc * YamlPath.path * string option -> doc` |
| val | [`setWithPolicy`](../sig/YAML_DOC.md#val-setwithpolicy) | `doc * anchor_policy * YamlPath.path * Yaml.value -> doc` |
| val | [`streamToBytes`](../sig/YAML_DOC.md#val-streamtobytes) | `stream -> Word8Vector.vector` |
| val | [`streamToString`](../sig/YAML_DOC.md#val-streamtostring) | `stream -> string` |
| val | [`toNode`](../sig/YAML_DOC.md#val-tonode) | `doc -> {explicitEnd : bool, explicitStart : bool, root : YamlNode.node, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, tags : {handleName : string, prefix : string} list, version : {major : int, minor : int} option}` |
| val | [`toString`](../sig/YAML_DOC.md#val-tostring) | `doc -> string` |
| val | [`toValue`](../sig/YAML_DOC.md#val-tovalue) | `YamlConfig.config -> doc -> Yaml.value` |
| val | [`updateFile`](../sig/YAML_DOC.md#val-updatefile) | `YamlConfig.config -> string -> (stream -> stream) -> diff_stats` |
| val | [`writeFile`](../sig/YAML_DOC.md#val-writefile) | `string -> stream -> unit` |

---

<sub>Generated by runedoc from lib/yaml/yaml\_doc.sml; do not edit.</sub>
