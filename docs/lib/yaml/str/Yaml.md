# structure Yaml

[YAML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **Yaml**

|  |  |
| --- | --- |
| Signature | [`YAML`](../sig/YAML.md) |
| Status | required |
| Members | 42 |
| Tests | not listed |
| Source | [lib/yaml/yaml.sml](../../../../lib/yaml/yaml.sml) |

## Synopsis

```sml
structure Yaml :> YAML
```

## Members

What each means is on [`YAML`](../sig/YAML.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`role`](../sig/YAML.md#type-role) | `KeyRole` &#124; `StringRole` &#124; `NumberRole` &#124; `BoolRole` &#124; `NullRole` &#124; `TagRole` &#124; `AnchorRole` &#124; `AliasRole` &#124; `CommentRole` &#124; `PunctRole` &#124; `DirectiveRole` |
| datatype | [`timestamp`](../sig/YAML.md#type-timestamp) | `Date` &#124; `PlainDateTime` &#124; `ZonedDateTime` |
| datatype | [`value`](../sig/YAML.md#type-value) | `Null` &#124; `Bool` &#124; `Int` &#124; `Float` &#124; `String` &#124; `Bytes` &#124; `Timestamp` &#124; `Seq` &#124; `Map` |
| val | [`compare`](../sig/YAML.md#val-compare) | `value * value -> order` |
| val | [`encode`](../sig/YAML.md#val-encode) | `value -> string` |
| val | [`encodeAll`](../sig/YAML.md#val-encodeall) | `value list -> string` |
| val | [`encodeAllWith`](../sig/YAML.md#val-encodeallwith) | `{canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int} -> value list -> string` |
| val | [`encodeWith`](../sig/YAML.md#val-encodewith) | `{canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int} -> value -> string` |
| val | [`equal`](../sig/YAML.md#val-equal) | `value * value -> bool` |
| val | [`fromJson`](../sig/YAML.md#val-fromjson) | `Json.value -> value` |
| val | [`fromNode`](../sig/YAML.md#val-fromnode) | `YamlConfig.config -> {explicitEnd : bool, explicitStart : bool, root : YamlNode.node, span : {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}}, tags : {handleName : string, prefix : string} list, version : {major : int, minor : int} option} -> value` |
| val | [`getField`](../sig/YAML.md#val-getfield) | `string * value -> value option` |
| val | [`getIn`](../sig/YAML.md#val-getin) | `string list * value -> value option` |
| val | [`getIndex`](../sig/YAML.md#val-getindex) | `int * value -> value option` |
| val | [`getKey`](../sig/YAML.md#val-getkey) | `value * value -> value option` |
| val | [`isNull`](../sig/YAML.md#val-isnull) | `value -> bool` |
| val | [`keys`](../sig/YAML.md#val-keys) | `value -> value list` |
| val | [`parse`](../sig/YAML.md#val-parse) | `string -> value` |
| val | [`parseAll`](../sig/YAML.md#val-parseall) | `string -> value list` |
| val | [`parseAllBytes`](../sig/YAML.md#val-parseallbytes) | `YamlConfig.config -> Word8Vector.vector -> value list` |
| val | [`parseAllFile`](../sig/YAML.md#val-parseallfile) | `YamlConfig.config -> string -> value list` |
| val | [`parseAllWith`](../sig/YAML.md#val-parseallwith) | `YamlConfig.config -> string -> value list` |
| val | [`parseBytes`](../sig/YAML.md#val-parsebytes) | `YamlConfig.config -> Word8Vector.vector -> value` |
| val | [`parseFile`](../sig/YAML.md#val-parsefile) | `YamlConfig.config -> string -> value` |
| val | [`parseWith`](../sig/YAML.md#val-parsewith) | `YamlConfig.config -> string -> value` |
| val | [`pretty`](../sig/YAML.md#val-pretty) | `int -> value -> string` |
| val | [`prettyWith`](../sig/YAML.md#val-prettywith) | `{canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int} -> int -> value -> string` |
| val | [`toBool`](../sig/YAML.md#val-tobool) | `value -> bool option` |
| val | [`toBytes`](../sig/YAML.md#val-tobytes) | `value -> Word8Vector.vector option` |
| val | [`toDoc`](../sig/YAML.md#val-todoc) | `{canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int} -> value -> role Pretty.doc` |
| val | [`toInt`](../sig/YAML.md#val-toint) | `value -> int option` |
| val | [`toIntInf`](../sig/YAML.md#val-tointinf) | `value -> IntInf.int option` |
| val | [`toJson`](../sig/YAML.md#val-tojson) | `value -> Json.value` |
| val | [`toJsonStrict`](../sig/YAML.md#val-tojsonstrict) | `value -> Json.value` |
| val | [`toMap`](../sig/YAML.md#val-tomap) | `value -> (value * value) list option` |
| val | [`toNode`](../sig/YAML.md#val-tonode) | `value -> YamlNode.node` |
| val | [`toReal`](../sig/YAML.md#val-toreal) | `value -> real option` |
| val | [`toSeq`](../sig/YAML.md#val-toseq) | `value -> value list option` |
| val | [`toStringVal`](../sig/YAML.md#val-tostringval) | `value -> string option` |
| val | [`toTimestamp`](../sig/YAML.md#val-totimestamp) | `value -> timestamp option` |
| val | [`writeAllFile`](../sig/YAML.md#val-writeallfile) | `{canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int} -> string -> value list -> unit` |
| val | [`writeFile`](../sig/YAML.md#val-writefile) | `{canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int} -> string -> value -> unit` |

---

<sub>Generated by runedoc from lib/yaml/yaml.sml; do not edit.</sub>
