# structure Xdm

[XDM](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **Xdm**

|  |  |
| --- | --- |
| Signature | [`XDM`](../sig/XDM.md) |
| Status | required |
| Members | 88 |
| Tests | not listed |
| Source | [lib/xdm/xdm.sml](../../../../lib/xdm/xdm.sml) |

## Synopsis

```sml
structure Xdm :> XDM
```

## Members

What each means is on [`XDM`](../sig/XDM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`func_item`](../sig/XDM.md#type-func_item) | *a type of its own* |
| datatype | [`item`](../sig/XDM.md#type-item) | `Node` &#124; `Atomic` &#124; `Map` &#124; `Array` &#124; `Func` |
| type | [`node`](../sig/XDM.md#type-node) | *a type of its own* |
| datatype | [`node_kind`](../sig/XDM.md#type-node_kind) | `DocumentNode` &#124; `ElementNode` &#124; `AttributeNode` &#124; `NamespaceNode` &#124; `TextNode` &#124; `CommentNode` &#124; `PINode` |
| type | [`psvi_annotation`](../sig/XDM.md#type-psvi_annotation) | `{isId : bool, isIdrefs : bool, nilled : bool, typeName : {localName : string, prefix : string option, uri : string option}, typedValue : {builtin : XdmAtomic.builtin_type, typeName : {localName : string, prefix : string option, uri : string option} option, value : XdmAtomic.primitive_val} list}` |
| type | [`seq`](../sig/XDM.md#type-seq) | *a type of its own* |
| type | [`xdm_array`](../sig/XDM.md#type-xdm_array) | *a type of its own* |
| type | [`xdm_map`](../sig/XDM.md#type-xdm_map) | *a type of its own* |
| val | [`ancestors`](../sig/XDM.md#val-ancestors) | `node -> node list` |
| val | [`append`](../sig/XDM.md#val-append) | `seq * seq -> seq` |
| val | [`arrayAppend`](../sig/XDM.md#val-arrayappend) | `xdm_array * seq -> xdm_array` |
| val | [`arrayEmpty`](../sig/XDM.md#val-arrayempty) | `xdm_array` |
| val | [`arrayFromList`](../sig/XDM.md#val-arrayfromlist) | `seq list -> xdm_array` |
| val | [`arrayGet`](../sig/XDM.md#val-arrayget) | `xdm_array * int -> seq` |
| val | [`arrayPut`](../sig/XDM.md#val-arrayput) | `xdm_array * int * seq -> xdm_array` |
| val | [`arraySize`](../sig/XDM.md#val-arraysize) | `xdm_array -> int` |
| val | [`arraySubarray`](../sig/XDM.md#val-arraysubarray) | `xdm_array * int * int -> xdm_array` |
| val | [`arrayToList`](../sig/XDM.md#val-arraytolist) | `xdm_array -> seq list` |
| val | [`attributes`](../sig/XDM.md#val-attributes) | `node -> node list` |
| val | [`baseUri`](../sig/XDM.md#val-baseuri) | `node -> Uri.t option` |
| val | [`callFunc`](../sig/XDM.md#val-callfunc) | `func_item * seq list -> seq` |
| val | [`children`](../sig/XDM.md#val-children) | `node -> node list` |
| val | [`compareOrder`](../sig/XDM.md#val-compareorder) | `node * node -> order` |
| val | [`concatMapSeq`](../sig/XDM.md#val-concatmapseq) | `(item -> seq) -> seq -> seq` |
| val | [`copySubtree`](../sig/XDM.md#val-copysubtree) | `node -> node` |
| val | [`count`](../sig/XDM.md#val-count) | `seq -> int` |
| val | [`descendants`](../sig/XDM.md#val-descendants) | `node -> node list` |
| val | [`documentUri`](../sig/XDM.md#val-documenturi) | `node -> Uri.t option` |
| val | [`dropSeq`](../sig/XDM.md#val-dropseq) | `int * seq -> seq` |
| val | [`empty`](../sig/XDM.md#val-empty) | `seq` |
| val | [`filterSeq`](../sig/XDM.md#val-filterseq) | `(item -> bool) -> seq -> seq` |
| val | [`following`](../sig/XDM.md#val-following) | `node -> node list` |
| val | [`followingSiblings`](../sig/XDM.md#val-followingsiblings) | `node -> node list` |
| val | [`fromDocument`](../sig/XDM.md#val-fromdocument) | `{baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> node` |
| val | [`fromList`](../sig/XDM.md#val-fromlist) | `item list -> seq` |
| val | [`fromStream`](../sig/XDM.md#val-fromstream) | `{baseUri : string option, keepSpans : bool} -> XmlStream.reader -> node` |
| val | [`fromThunk`](../sig/XDM.md#val-fromthunk) | `(unit -> (item * seq) option) -> seq` |
| val | [`funcArity`](../sig/XDM.md#val-funcarity) | `func_item -> int` |
| val | [`funcName`](../sig/XDM.md#val-funcname) | `func_item -> {localName : string, prefix : string option, uri : string option} option` |
| val | [`head`](../sig/XDM.md#val-head) | `seq -> item option` |
| val | [`isEmpty`](../sig/XDM.md#val-isempty) | `seq -> bool` |
| val | [`isId`](../sig/XDM.md#val-isid) | `node -> bool` |
| val | [`isIdrefs`](../sig/XDM.md#val-isidrefs) | `node -> bool` |
| val | [`isNilled`](../sig/XDM.md#val-isnilled) | `node -> bool` |
| val | [`makeAttribute`](../sig/XDM.md#val-makeattribute) | `{name : {localName : string, prefix : string option, uri : string option}, value : string} -> node` |
| val | [`makeComment`](../sig/XDM.md#val-makecomment) | `string -> node` |
| val | [`makeDocument`](../sig/XDM.md#val-makedocument) | `{baseUri : Uri.t option, children : node list} -> node` |
| val | [`makeElement`](../sig/XDM.md#val-makeelement) | `{attributes : node list, baseUri : Uri.t option, children : node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : (string option * string) list} -> node` |
| val | [`makeFunc`](../sig/XDM.md#val-makefunc) | `{arity : int, call : seq list -> seq, name : {localName : string, prefix : string option, uri : string option} option} -> func_item` |
| val | [`makeNamespace`](../sig/XDM.md#val-makenamespace) | `{prefix : string option, uri : string} -> node` |
| val | [`makePI`](../sig/XDM.md#val-makepi) | `{data : string, target : string} -> node` |
| val | [`makeText`](../sig/XDM.md#val-maketext) | `string -> node` |
| val | [`mapContains`](../sig/XDM.md#val-mapcontains) | `xdm_map * {builtin : XdmAtomic.builtin_type, typeName : {localName : string, prefix : string option, uri : string option} option, value : XdmAtomic.primitive_val} -> bool` |
| val | [`mapEmpty`](../sig/XDM.md#val-mapempty) | `xdm_map` |
| val | [`mapEntries`](../sig/XDM.md#val-mapentries) | `xdm_map -> ({builtin : XdmAtomic.builtin_type, typeName : {localName : string, prefix : string option, uri : string option} option, value : XdmAtomic.primitive_val} * seq) list` |
| val | [`mapGet`](../sig/XDM.md#val-mapget) | `xdm_map * {builtin : XdmAtomic.builtin_type, typeName : {localName : string, prefix : string option, uri : string option} option, value : XdmAtomic.primitive_val} -> seq option` |
| val | [`mapKeys`](../sig/XDM.md#val-mapkeys) | `xdm_map -> {builtin : XdmAtomic.builtin_type, typeName : {localName : string, prefix : string option, uri : string option} option, value : XdmAtomic.primitive_val} list` |
| val | [`mapPut`](../sig/XDM.md#val-mapput) | `xdm_map * {builtin : XdmAtomic.builtin_type, typeName : {localName : string, prefix : string option, uri : string option} option, value : XdmAtomic.primitive_val} * seq -> xdm_map` |
| val | [`mapRemove`](../sig/XDM.md#val-mapremove) | `xdm_map * {builtin : XdmAtomic.builtin_type, typeName : {localName : string, prefix : string option, uri : string option} option, value : XdmAtomic.primitive_val} -> xdm_map` |
| val | [`mapSeq`](../sig/XDM.md#val-mapseq) | `(item -> item) -> seq -> seq` |
| val | [`mapSize`](../sig/XDM.md#val-mapsize) | `xdm_map -> int` |
| val | [`namespaceNodes`](../sig/XDM.md#val-namespacenodes) | `node -> node list` |
| val | [`namespaces`](../sig/XDM.md#val-namespaces) | `node -> (string option * string) list` |
| val | [`nodeKind`](../sig/XDM.md#val-nodekind) | `node -> node_kind` |
| val | [`nodeName`](../sig/XDM.md#val-nodename) | `node -> {localName : string, prefix : string option, uri : string option} option` |
| val | [`nsPrefix`](../sig/XDM.md#val-nsprefix) | `node -> string option` |
| val | [`nsUri`](../sig/XDM.md#val-nsuri) | `node -> string option` |
| val | [`parent`](../sig/XDM.md#val-parent) | `node -> node option` |
| val | [`piTarget`](../sig/XDM.md#val-pitarget) | `node -> string option` |
| val | [`preceding`](../sig/XDM.md#val-preceding) | `node -> node list` |
| val | [`precedingSiblings`](../sig/XDM.md#val-precedingsiblings) | `node -> node list` |
| val | [`root`](../sig/XDM.md#val-root) | `node -> node` |
| val | [`sameNode`](../sig/XDM.md#val-samenode) | `node * node -> bool` |
| val | [`singleton`](../sig/XDM.md#val-singleton) | `item -> seq` |
| val | [`sourceSpan`](../sig/XDM.md#val-sourcespan) | `node -> {endPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}, source : string option, startPos : {bitOffset : int, byteOffset : IntInf.int, column : int, line : int}} option` |
| val | [`stringValue`](../sig/XDM.md#val-stringvalue) | `node -> string` |
| val | [`takeSeq`](../sig/XDM.md#val-takeseq) | `int * seq -> seq` |
| val | [`toList`](../sig/XDM.md#val-tolist) | `seq -> item list` |
| val | [`toXmlDocument`](../sig/XDM.md#val-toxmldocument) | `node -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`toXmlNode`](../sig/XDM.md#val-toxmlnode) | `node -> Xml.node option` |
| val | [`treeId`](../sig/XDM.md#val-treeid) | `node -> int` |
| val | [`typeName`](../sig/XDM.md#val-typename) | `node -> {localName : string, prefix : string option, uri : string option}` |
| val | [`typedValue`](../sig/XDM.md#val-typedvalue) | `node -> {builtin : XdmAtomic.builtin_type, typeName : {localName : string, prefix : string option, uri : string option} option, value : XdmAtomic.primitive_val} list` |
| val | [`uncons`](../sig/XDM.md#val-uncons) | `seq -> (item * seq) option` |
| val | [`unparsedEntities`](../sig/XDM.md#val-unparsedentities) | `node -> {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list` |
| val | [`unparsedEntityPublicId`](../sig/XDM.md#val-unparsedentitypublicid) | `node * string -> string option` |
| val | [`unparsedEntitySystemId`](../sig/XDM.md#val-unparsedentitysystemid) | `node * string -> string option` |
| val | [`withPsvi`](../sig/XDM.md#val-withpsvi) | `(node -> psvi_annotation option) -> node -> node` |

---

<sub>Generated by runedoc from lib/xdm/xdm.sml; do not edit.</sub>
