# structure YamlCursor

[YAML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **YamlCursor**

|  |  |
| --- | --- |
| Signature | [`YAML_CURSOR`](../sig/YAML_CURSOR.md) |
| Status | required |
| Members | 28 |
| Tests | not listed |
| Source | [lib/yaml/yaml\_cursor.sml](../../../../lib/yaml/yaml_cursor.sml) |

## Synopsis

```sml
structure YamlCursor :> YAML_CURSOR
```

## Members

What each means is on [`YAML_CURSOR`](../sig/YAML_CURSOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cursor`](../sig/YAML_CURSOR.md#type-cursor) | *a type of its own* |
| val | [`children`](../sig/YAML_CURSOR.md#val-children) | `cursor -> cursor list` |
| val | [`currentIndex`](../sig/YAML_CURSOR.md#val-currentindex) | `cursor -> int option` |
| val | [`currentKey`](../sig/YAML_CURSOR.md#val-currentkey) | `cursor -> Yaml.value option` |
| val | [`currentNode`](../sig/YAML_CURSOR.md#val-currentnode) | `cursor -> YamlNode.node` |
| val | [`currentValue`](../sig/YAML_CURSOR.md#val-currentvalue) | `YamlConfig.config -> cursor -> Yaml.value` |
| val | [`delete`](../sig/YAML_CURSOR.md#val-delete) | `cursor -> cursor option` |
| val | [`downIndex`](../sig/YAML_CURSOR.md#val-downindex) | `cursor * int -> cursor option` |
| val | [`downKey`](../sig/YAML_CURSOR.md#val-downkey) | `cursor * string -> cursor option` |
| val | [`downValueKey`](../sig/YAML_CURSOR.md#val-downvaluekey) | `cursor * Yaml.value -> cursor option` |
| val | [`firstChild`](../sig/YAML_CURSOR.md#val-firstchild) | `cursor -> cursor option` |
| val | [`fromDoc`](../sig/YAML_CURSOR.md#val-fromdoc) | `{cfg : YamlConfig.config, defaultIndent : int, deleted : int, dirty : bool, docSpan : (int * int) option, emitOpts : {canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int}, explicitEnd : bool, explicitStart : bool, footerSpan : (int * int) option, headerSpan : (int * int) option, inserted : int, lineEnding : string, root : cst_node, source : string, tags : {handleName : string, prefix : string} list, version : {major : int, minor : int} option} -> cursor` |
| val | [`fromStream`](../sig/YAML_CURSOR.md#val-fromstream) | `{bom : Encoding.bom option, cfg : YamlConfig.config, deleted : int, dirty : bool, docs : {cfg : YamlConfig.config, defaultIndent : int, deleted : int, dirty : bool, docSpan : (int * int) option, emitOpts : {canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int}, explicitEnd : bool, explicitStart : bool, footerSpan : (int * int) option, headerSpan : (int * int) option, inserted : int, lineEnding : string, root : cst_node, source : string, tags : {handleName : string, prefix : string} list, version : {major : int, minor : int} option} list, encoding : Encoding.scheme, inserted : int, lineEnding : string, source : string} * int -> cursor` |
| val | [`insertAfterMap`](../sig/YAML_CURSOR.md#val-insertaftermap) | `string * Yaml.value -> cursor -> cursor` |
| val | [`insertAfterSeq`](../sig/YAML_CURSOR.md#val-insertafterseq) | `Yaml.value -> cursor -> cursor` |
| val | [`lastChild`](../sig/YAML_CURSOR.md#val-lastchild) | `cursor -> cursor option` |
| val | [`modifyValue`](../sig/YAML_CURSOR.md#val-modifyvalue) | `YamlConfig.config -> (Yaml.value -> Yaml.value) -> cursor -> cursor` |
| val | [`nextSibling`](../sig/YAML_CURSOR.md#val-nextsibling) | `cursor -> cursor option` |
| val | [`parent`](../sig/YAML_CURSOR.md#val-parent) | `cursor -> cursor option` |
| val | [`path`](../sig/YAML_CURSOR.md#val-path) | `cursor -> YamlPath.path` |
| val | [`prevSibling`](../sig/YAML_CURSOR.md#val-prevsibling) | `cursor -> cursor option` |
| val | [`replaceNode`](../sig/YAML_CURSOR.md#val-replacenode) | `YamlNode.node -> cursor -> cursor` |
| val | [`replaceValue`](../sig/YAML_CURSOR.md#val-replacevalue) | `Yaml.value -> cursor -> cursor` |
| val | [`root`](../sig/YAML_CURSOR.md#val-root) | `cursor -> cursor` |
| val | [`setHeaderComment`](../sig/YAML_CURSOR.md#val-setheadercomment) | `string option -> cursor -> cursor` |
| val | [`setInlineComment`](../sig/YAML_CURSOR.md#val-setinlinecomment) | `string option -> cursor -> cursor` |
| val | [`toDoc`](../sig/YAML_CURSOR.md#val-todoc) | `cursor -> {cfg : YamlConfig.config, defaultIndent : int, deleted : int, dirty : bool, docSpan : (int * int) option, emitOpts : {canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int}, explicitEnd : bool, explicitStart : bool, footerSpan : (int * int) option, headerSpan : (int * int) option, inserted : int, lineEnding : string, root : cst_node, source : string, tags : {handleName : string, prefix : string} list, version : {major : int, minor : int} option}` |
| val | [`toStream`](../sig/YAML_CURSOR.md#val-tostream) | `cursor -> {bom : Encoding.bom option, cfg : YamlConfig.config, deleted : int, dirty : bool, docs : {cfg : YamlConfig.config, defaultIndent : int, deleted : int, dirty : bool, docSpan : (int * int) option, emitOpts : {canonical : bool, encoding : Encoding.scheme, explicitEnd : bool, explicitStart : bool, flowLevel : int option, indent : int, lineEnding : string, safeForYaml11 : bool, sortKeys : bool, width : int}, explicitEnd : bool, explicitStart : bool, footerSpan : (int * int) option, headerSpan : (int * int) option, inserted : int, lineEnding : string, root : cst_node, source : string, tags : {handleName : string, prefix : string} list, version : {major : int, minor : int} option} list, encoding : Encoding.scheme, inserted : int, lineEnding : string, source : string}` |

---

<sub>Generated by runedoc from lib/yaml/yaml\_cursor.sml; do not edit.</sub>
