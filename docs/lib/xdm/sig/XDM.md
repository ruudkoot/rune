# signature XDM

[XDM](../README.md) &rsaquo; XML and Web &rsaquo; **XDM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 88 of 88 entries documented |
| Tests | not listed |
| Source | [lib/xdm/xdm\_sig.sml](../../../../lib/xdm/xdm_sig.sml) |

## Synopsis

```sml
signature XDM
structure Xdm :> XDM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Xdm`](../str/Xdm.md) |  | [lib/xdm/xdm.sml](../../../../lib/xdm/xdm.sml) |

XQuery and XPath Data Model (XDM) 3.1: immutable preorder-indexed TinyTree
nodes, lazy sequences, persistent maps and arrays, and function items.

Every document or constructed node lives in an immutable TinyTree backed by
flat dense preorder vectors with a globally unique tree identifier, giving
O(1) node identity ([`sameNode`](#val-samenode)), O(1) document order ([`compareOrder`](#val-compareorder)),
O(depth) ancestor walks, and contiguous linear scans for descendants and
following nodes.

## Contents

[Sequences](#sequences) &middot;
[Tree construction and conversion](#tree-construction-and-conversion) &middot;
[Identity, document order and Infoset/PSVI accessors](#identity-document-order-and-infosetpsvi-accessors) &middot;
[TinyTree axes (all list axes return nodes in document order)](#tinytree-axes-all-list-axes-return-nodes-in-document-order) &middot;
[Persistent maps (keyed by XdmAtomic.sameKey)](#persistent-maps-keyed-by-xdmatomicsamekey) &middot;
[Persistent arrays (1-based indexing)](#persistent-arrays-1-based-indexing) &middot;
[Function items](#function-items)

## Interface

<pre>
signature XDM =
sig
  datatype <a href="#type-node_kind">node_kind</a> =
      <a href="#con-documentnode">DocumentNode</a>
    | <a href="#con-elementnode">ElementNode</a>
    | <a href="#con-attributenode">AttributeNode</a>
    | <a href="#con-namespacenode">NamespaceNode</a>
    | <a href="#con-textnode">TextNode</a>
    | <a href="#con-commentnode">CommentNode</a>
    | <a href="#con-pinode">PINode</a>
  type <a href="#type-node">node</a>
  type <a href="#type-xdm_map">xdm_map</a>
  type <a href="#type-xdm_array">xdm_array</a>
  type <a href="#type-func_item">func_item</a>
  datatype <a href="#type-item">item</a> =
      <a href="#con-node">Node</a> of node
    | <a href="#con-atomic">Atomic</a> of XdmAtomic.atomic
    | <a href="#con-map">Map</a> of xdm_map
    | <a href="#con-array">Array</a> of xdm_array
    | <a href="#con-func">Func</a> of func_item
  type <a href="#type-seq">seq</a>
  type <a href="#type-psvi_annotation">psvi_annotation</a> = {
    <a href="#fld-psvi_annotation.typename">typeName</a> : XmlName.qname,
    <a href="#fld-psvi_annotation.typedvalue">typedValue</a> : XdmAtomic.atomic list,
    <a href="#fld-psvi_annotation.nilled">nilled</a> : bool,
    <a href="#fld-psvi_annotation.isid">isId</a> : bool,
    <a href="#fld-psvi_annotation.isidrefs">isIdrefs</a> : bool
  }
  val <a href="#val-empty">empty</a> : seq
  val <a href="#val-singleton">singleton</a> : item -&gt; seq
  val <a href="#val-fromlist">fromList</a> : item list -&gt; seq
  val <a href="#val-fromthunk">fromThunk</a> : (unit -&gt; (item * seq) option) -&gt; seq
  val <a href="#val-tolist">toList</a> : seq -&gt; item list
  val <a href="#val-append">append</a> : seq * seq -&gt; seq
  val <a href="#val-uncons">uncons</a> : seq -&gt; (item * seq) option
  val <a href="#val-isempty">isEmpty</a> : seq -&gt; bool
  val <a href="#val-head">head</a> : seq -&gt; item option
  val <a href="#val-count">count</a> : seq -&gt; int
  val <a href="#val-mapseq">mapSeq</a> : (item -&gt; item) -&gt; seq -&gt; seq
  val <a href="#val-concatmapseq">concatMapSeq</a> : (item -&gt; seq) -&gt; seq -&gt; seq
  val <a href="#val-filterseq">filterSeq</a> : (item -&gt; bool) -&gt; seq -&gt; seq
  val <a href="#val-takeseq">takeSeq</a> : int * seq -&gt; seq
  val <a href="#val-dropseq">dropSeq</a> : int * seq -&gt; seq
  val <a href="#val-fromdocument">fromDocument</a> : Xml.document -&gt; node
  val <a href="#val-fromstream">fromStream</a> : {<a href="#fld-fromstream.keepspans">keepSpans</a> : bool, <a href="#fld-fromstream.baseuri">baseUri</a> : string option} -&gt; XmlStream.reader -&gt; node
  val <a href="#val-toxmldocument">toXmlDocument</a> : node -&gt; Xml.document
  val <a href="#val-toxmlnode">toXmlNode</a> : node -&gt; Xml.node option
  val <a href="#val-makedocument">makeDocument</a> : {<a href="#fld-makedocument.baseuri">baseUri</a> : Uri.t option, <a href="#fld-makedocument.children">children</a> : node list} -&gt; node
  val <a href="#val-makeelement">makeElement</a> : {
    <a href="#fld-makeelement.name">name</a> : XmlName.qname,
    <a href="#fld-makeelement.attributes">attributes</a> : node list,
    <a href="#fld-makeelement.namespaces">namespaces</a> : (string option * string) list,
    <a href="#fld-makeelement.children">children</a> : node list,
    <a href="#fld-makeelement.baseuri">baseUri</a> : Uri.t option
  } -&gt; node
  val <a href="#val-makeattribute">makeAttribute</a> : {<a href="#fld-makeattribute.name">name</a> : XmlName.qname, <a href="#fld-makeattribute.value">value</a> : string} -&gt; node
  val <a href="#val-makenamespace">makeNamespace</a> : {<a href="#fld-makenamespace.prefix">prefix</a> : string option, <a href="#fld-makenamespace.uri">uri</a> : string} -&gt; node
  val <a href="#val-maketext">makeText</a> : string -&gt; node
  val <a href="#val-makecomment">makeComment</a> : string -&gt; node
  val <a href="#val-makepi">makePI</a> : {<a href="#fld-makepi.target">target</a> : string, <a href="#fld-makepi.data">data</a> : string} -&gt; node
  val <a href="#val-copysubtree">copySubtree</a> : node -&gt; node
  val <a href="#val-withpsvi">withPsvi</a> : (node -&gt; psvi_annotation option) -&gt; node -&gt; node
  val <a href="#val-nodekind">nodeKind</a> : node -&gt; node_kind
  val <a href="#val-treeid">treeId</a> : node -&gt; int
  val <a href="#val-samenode">sameNode</a> : node * node -&gt; bool
  val <a href="#val-compareorder">compareOrder</a> : node * node -&gt; order
  val <a href="#val-nodename">nodeName</a> : node -&gt; XmlName.qname option
  val <a href="#val-stringvalue">stringValue</a> : node -&gt; string
  val <a href="#val-typedvalue">typedValue</a> : node -&gt; XdmAtomic.atomic list
  val <a href="#val-typename">typeName</a> : node -&gt; XmlName.qname
  val <a href="#val-isnilled">isNilled</a> : node -&gt; bool
  val <a href="#val-isid">isId</a> : node -&gt; bool
  val <a href="#val-isidrefs">isIdrefs</a> : node -&gt; bool
  val <a href="#val-pitarget">piTarget</a> : node -&gt; string option
  val <a href="#val-nsprefix">nsPrefix</a> : node -&gt; string option
  val <a href="#val-nsuri">nsUri</a> : node -&gt; string option
  val <a href="#val-baseuri">baseUri</a> : node -&gt; Uri.t option
  val <a href="#val-documenturi">documentUri</a> : node -&gt; Uri.t option
  val <a href="#val-sourcespan">sourceSpan</a> : node -&gt; XmlPos.span option
  val <a href="#val-unparsedentities">unparsedEntities</a> : node -&gt; XmlDtd.unparsed_entity_info list
  val <a href="#val-unparsedentitysystemid">unparsedEntitySystemId</a> : node * string -&gt; string option
  val <a href="#val-unparsedentitypublicid">unparsedEntityPublicId</a> : node * string -&gt; string option
  val <a href="#val-parent">parent</a> : node -&gt; node option
  val <a href="#val-root">root</a> : node -&gt; node
  val <a href="#val-children">children</a> : node -&gt; node list
  val <a href="#val-attributes">attributes</a> : node -&gt; node list
  val <a href="#val-namespaces">namespaces</a> : node -&gt; (string option * string) list
  val <a href="#val-namespacenodes">namespaceNodes</a> : node -&gt; node list
  val <a href="#val-ancestors">ancestors</a> : node -&gt; node list
  val <a href="#val-descendants">descendants</a> : node -&gt; node list
  val <a href="#val-precedingsiblings">precedingSiblings</a> : node -&gt; node list
  val <a href="#val-followingsiblings">followingSiblings</a> : node -&gt; node list
  val <a href="#val-preceding">preceding</a> : node -&gt; node list
  val <a href="#val-following">following</a> : node -&gt; node list
  val <a href="#val-mapempty">mapEmpty</a> : xdm_map
  val <a href="#val-mapsize">mapSize</a> : xdm_map -&gt; int
  val <a href="#val-mapget">mapGet</a> : xdm_map * XdmAtomic.atomic -&gt; seq option
  val <a href="#val-mapcontains">mapContains</a> : xdm_map * XdmAtomic.atomic -&gt; bool
  val <a href="#val-mapput">mapPut</a> : xdm_map * XdmAtomic.atomic * seq -&gt; xdm_map
  val <a href="#val-mapremove">mapRemove</a> : xdm_map * XdmAtomic.atomic -&gt; xdm_map
  val <a href="#val-mapkeys">mapKeys</a> : xdm_map -&gt; XdmAtomic.atomic list
  val <a href="#val-mapentries">mapEntries</a> : xdm_map -&gt; (XdmAtomic.atomic * seq) list
  val <a href="#val-arrayempty">arrayEmpty</a> : xdm_array
  val <a href="#val-arrayfromlist">arrayFromList</a> : seq list -&gt; xdm_array
  val <a href="#val-arraytolist">arrayToList</a> : xdm_array -&gt; seq list
  val <a href="#val-arraysize">arraySize</a> : xdm_array -&gt; int
  val <a href="#val-arrayget">arrayGet</a> : xdm_array * int -&gt; seq
  val <a href="#val-arrayput">arrayPut</a> : xdm_array * int * seq -&gt; xdm_array
  val <a href="#val-arrayappend">arrayAppend</a> : xdm_array * seq -&gt; xdm_array
  val <a href="#val-arraysubarray">arraySubarray</a> : xdm_array * int * int -&gt; xdm_array
  val <a href="#val-makefunc">makeFunc</a> : {
    <a href="#fld-makefunc.name">name</a> : XmlName.qname option,
    <a href="#fld-makefunc.arity">arity</a> : int,
    <a href="#fld-makefunc.call">call</a> : seq list -&gt; seq
  } -&gt; func_item
  val <a href="#val-funcname">funcName</a> : func_item -&gt; XmlName.qname option
  val <a href="#val-funcarity">funcArity</a> : func_item -&gt; int
  val <a href="#val-callfunc">callFunc</a> : func_item * seq list -&gt; seq
end
</pre>

### <a name="type-node_kind"></a>`node_kind`

```sml
datatype node_kind =
    DocumentNode
  | ElementNode
  | AttributeNode
  | NamespaceNode
  | TextNode
  | CommentNode
  | PINode
```

The seven XDM 3.1 node kinds.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-documentnode"></a>`DocumentNode` |  |  |
| <a name="con-elementnode"></a>`ElementNode` |  |  |
| <a name="con-attributenode"></a>`AttributeNode` |  |  |
| <a name="con-namespacenode"></a>`NamespaceNode` |  |  |
| <a name="con-textnode"></a>`TextNode` |  |  |
| <a name="con-commentnode"></a>`CommentNode` |  |  |
| <a name="con-pinode"></a>`PINode` |  |  |

### <a name="type-node"></a>`node`

```sml
type node
```

Immutable handle into a preorder-indexed TinyTree with global identity.

### <a name="type-xdm_map"></a>`xdm_map`

```sml
type xdm_map
```

Persistent XDM 3.1 map keyed by [`XdmAtomic.sameKey`](../sig/XDM_ATOMIC.md#val-samekey).

### <a name="type-xdm_array"></a>`xdm_array`

```sml
type xdm_array
```

Persistent XDM 3.1 array with 1-based indexing.

### <a name="type-func_item"></a>`func_item`

```sml
type func_item
```

First-class XDM 3.1 function item.

### <a name="type-item"></a>`item`

```sml
datatype item =
    Node of node
  | Atomic of XdmAtomic.atomic
  | Map of xdm_map
  | Array of xdm_array
  | Func of func_item
```

An XDM 3.1 item: node, atomic value, map, array or function item.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-node"></a>`Node` | `node` |  |
| <a name="con-atomic"></a>`Atomic` | `XdmAtomic.atomic` |  |
| <a name="con-map"></a>`Map` | `xdm_map` |  |
| <a name="con-array"></a>`Array` | `xdm_array` |  |
| <a name="con-func"></a>`Func` | `func_item` |  |

### <a name="type-seq"></a>`seq`

```sml
type seq
```

Memoized lazy XDM 3.1 sequence supporting O(1) short-circuiting.

### <a name="type-psvi_annotation"></a>`psvi_annotation`

```sml
type psvi_annotation = {
  typeName : XmlName.qname,
  typedValue : XdmAtomic.atomic list,
  nilled : bool,
  isId : bool,
  isIdrefs : bool
}
```

PSVI type annotation attachable to element and attribute nodes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-psvi_annotation.typename"></a>`typeName` | `XmlName.qname` |  |
| <a name="fld-psvi_annotation.typedvalue"></a>`typedValue` | `XdmAtomic.atomic list` |  |
| <a name="fld-psvi_annotation.nilled"></a>`nilled` | `bool` |  |
| <a name="fld-psvi_annotation.isid"></a>`isId` | `bool` |  |
| <a name="fld-psvi_annotation.isidrefs"></a>`isIdrefs` | `bool` |  |

## Sequences

### <a name="val-empty"></a>`empty`

```sml
val empty : seq
```

The empty XDM sequence `()`.

**Example** `isEmpty empty andalso count empty = 0`

### <a name="val-singleton"></a>`singleton`

```sml
val singleton : item -> seq
```

`singleton x` creates a one-item sequence containing `x`.

### <a name="val-fromlist"></a>`fromList`

```sml
val fromList : item list -> seq
```

`fromList xs` converts item list `xs` into an XDM sequence.

### <a name="val-fromthunk"></a>`fromThunk`

```sml
val fromThunk : (unit -> (item * seq) option) -> seq
```

`fromThunk f` creates a memoized lazy sequence driven by thunk `f`.

### <a name="val-tolist"></a>`toList`

```sml
val toList : seq -> item list
```

`toList s` materializes every item of sequence `s` into a list.

### <a name="val-append"></a>`append`

```sml
val append : seq * seq -> seq
```

`append (a, b)` lazily concatenates sequence `a` followed by `b`.

### <a name="val-uncons"></a>`uncons`

```sml
val uncons : seq -> (item * seq) option
```

`uncons s` forces and splits `s` into `SOME (head, tail)` or `NONE`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : seq -> bool
```

`isEmpty s` is `true` when sequence `s` has no items.

### <a name="val-head"></a>`head`

```sml
val head : seq -> item option
```

`head s` returns the first item of `s`, or `NONE` if empty.

### <a name="val-count"></a>`count`

```sml
val count : seq -> int
```

`count s` returns the number of items in `s`.

### <a name="val-mapseq"></a>`mapSeq`

```sml
val mapSeq : (item -> item) -> seq -> seq
```

`mapSeq f s` lazily applies `f` to every item of `s`.

### <a name="val-concatmapseq"></a>`concatMapSeq`

```sml
val concatMapSeq : (item -> seq) -> seq -> seq
```

`concatMapSeq f s` lazily maps `f` over `s` and concatenates results.

### <a name="val-filterseq"></a>`filterSeq`

```sml
val filterSeq : (item -> bool) -> seq -> seq
```

`filterSeq p s` lazily retains only items of `s` satisfying `p`.

### <a name="val-takeseq"></a>`takeSeq`

```sml
val takeSeq : int * seq -> seq
```

`takeSeq (n, s)` lazily yields at most the first `n` items of `s`.

### <a name="val-dropseq"></a>`dropSeq`

```sml
val dropSeq : int * seq -> seq
```

`dropSeq (n, s)` lazily skips the first `n` items of `s`.

## Tree construction and conversion

### <a name="val-fromdocument"></a>`fromDocument`

```sml
val fromDocument : Xml.document -> node
```

`fromDocument doc` builds a TinyTree [`DocumentNode`](#con-documentnode) from an XML document.

**Example** `stringValue (fromDocument (Xml.parse "<a>hi<b>!</b></a>")) = "hi!"`

### <a name="val-fromstream"></a>`fromStream`

```sml
val fromStream : {keepSpans : bool, baseUri : string option} -> XmlStream.reader -> node
```

`fromStream opts reader` builds a TinyTree in one pass over `reader`.

Coalesces adjacent text nodes, drops empty text nodes, resolves inherited
namespaces and `xml:base`, and records source spans when `keepSpans` is
`true`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromstream.keepspans"></a>`keepSpans` | `bool` |  |
| <a name="fld-fromstream.baseuri"></a>`baseUri` | `string option` |  |

### <a name="val-toxmldocument"></a>`toXmlDocument`

```sml
val toXmlDocument : node -> Xml.document
```

`toXmlDocument n` converts a [`DocumentNode`](#con-documentnode) or [`ElementNode`](#con-elementnode) to an XML document.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `n` has no document element or is another node kind.

### <a name="val-toxmlnode"></a>`toXmlNode`

```sml
val toXmlNode : node -> Xml.node option
```

`toXmlNode n` converts an element, text, comment or PI node to an XML node.

### <a name="val-makedocument"></a>`makeDocument`

```sml
val makeDocument : {baseUri : Uri.t option, children : node list} -> node
```

`makeDocument opts` builds a fresh immutable [`DocumentNode`](#con-documentnode) TinyTree.

Deep-copies [`children`](#val-children), coalesces adjacent text nodes and drops empty
text nodes.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if [`children`](#val-children) contains an attribute or namespace node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makedocument.baseuri"></a>`baseUri` | `Uri.t option` |  |
| <a name="fld-makedocument.children"></a>`children` | `node list` |  |

### <a name="val-makeelement"></a>`makeElement`

```sml
val makeElement : {
  name : XmlName.qname,
  attributes : node list,
  namespaces : (string option * string) list,
  children : node list,
  baseUri : Uri.t option
} -> node
```

`makeElement opts` builds a fresh parentless [`ElementNode`](#con-elementnode) TinyTree.

Deep-copies [`children`](#val-children) (unwrapping [`DocumentNode`](#con-documentnode) children), installs
[`attributes`](#val-attributes) and in-scope [`namespaces`](#val-namespaces), and coalesces adjacent text.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if [`attributes`](#val-attributes) contains a non-attribute node or if
[`children`](#val-children) contains an attribute or namespace node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeelement.name"></a>`name` | `XmlName.qname` |  |
| <a name="fld-makeelement.attributes"></a>`attributes` | `node list` |  |
| <a name="fld-makeelement.namespaces"></a>`namespaces` | `(string option * string) list` |  |
| <a name="fld-makeelement.children"></a>`children` | `node list` |  |
| <a name="fld-makeelement.baseuri"></a>`baseUri` | `Uri.t option` |  |

### <a name="val-makeattribute"></a>`makeAttribute`

```sml
val makeAttribute : {name : XmlName.qname, value : string} -> node
```

`makeAttribute opts` builds a standalone parentless [`AttributeNode`](#con-attributenode).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeattribute.name"></a>`name` | `XmlName.qname` |  |
| <a name="fld-makeattribute.value"></a>`value` | `string` |  |

### <a name="val-makenamespace"></a>`makeNamespace`

```sml
val makeNamespace : {prefix : string option, uri : string} -> node
```

`makeNamespace opts` builds a standalone parentless [`NamespaceNode`](#con-namespacenode).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makenamespace.prefix"></a>`prefix` | `string option` |  |
| <a name="fld-makenamespace.uri"></a>`uri` | `string` |  |

### <a name="val-maketext"></a>`makeText`

```sml
val makeText : string -> node
```

`makeText s` builds a standalone parentless [`TextNode`](#con-textnode) containing `s`.

### <a name="val-makecomment"></a>`makeComment`

```sml
val makeComment : string -> node
```

`makeComment s` builds a standalone parentless [`CommentNode`](#con-commentnode).

### <a name="val-makepi"></a>`makePI`

```sml
val makePI : {target : string, data : string} -> node
```

`makePI opts` builds a standalone parentless [`PINode`](#con-pinode).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makepi.target"></a>`target` | `string` |  |
| <a name="fld-makepi.data"></a>`data` | `string` |  |

### <a name="val-copysubtree"></a>`copySubtree`

```sml
val copySubtree : node -> node
```

`copySubtree n` deep-copies `n` into a fresh TinyTree with new identity.

**Example** `let val d = fromDocument (Xml.parse "<a/>") in not (sameNode (d, copySubtree d)) end`

### <a name="val-withpsvi"></a>`withPsvi`

```sml
val withPsvi : (node -> psvi_annotation option) -> node -> node
```

`withPsvi annotate n` returns a fresh tree with PSVI annotations attached.

Calls `annotate` on each element and attribute node in `n`'s tree.

## Identity, document order and Infoset/PSVI accessors

### <a name="val-nodekind"></a>`nodeKind`

```sml
val nodeKind : node -> node_kind
```

`nodeKind n` returns which of the seven XDM 3.1 node kinds `n` is.

### <a name="val-treeid"></a>`treeId`

```sml
val treeId : node -> int
```

`treeId n` returns the unique integer identifier of `n`'s TinyTree.

### <a name="val-samenode"></a>`sameNode`

```sml
val sameNode : node * node -> bool
```

`sameNode (a, b)` is XPath `is` node identity comparison in O(1).

### <a name="val-compareorder"></a>`compareOrder`

```sml
val compareOrder : node * node -> order
```

`compareOrder (a, b)` compares `a` and `b` in total XDM document order.

Within one tree, an element precedes its namespace nodes, which precede
its attribute nodes, which precede its children and descendants.

### <a name="val-nodename"></a>`nodeName`

```sml
val nodeName : node -> XmlName.qname option
```

`nodeName n` returns the expanded name of `n`, or `NONE` when unnamed.

### <a name="val-stringvalue"></a>`stringValue`

```sml
val stringValue : node -> string
```

`stringValue n` returns the XDM 3.1 `dm:string-value` of `n`.

### <a name="val-typedvalue"></a>`typedValue`

```sml
val typedValue : node -> XdmAtomic.atomic list
```

`typedValue n` returns the XDM 3.1 `dm:typed-value` atomic list of `n`.

### <a name="val-typename"></a>`typeName`

```sml
val typeName : node -> XmlName.qname
```

`typeName n` returns the XDM 3.1 `dm:type-name` of `n`.

### <a name="val-isnilled"></a>`isNilled`

```sml
val isNilled : node -> bool
```

`isNilled n` returns the XDM 3.1 `dm:nilled` property of `n`.

### <a name="val-isid"></a>`isId`

```sml
val isId : node -> bool
```

`isId n` returns the XDM 3.1 `dm:is-id` property of `n`.

### <a name="val-isidrefs"></a>`isIdrefs`

```sml
val isIdrefs : node -> bool
```

`isIdrefs n` returns the XDM 3.1 `dm:is-idrefs` property of `n`.

### <a name="val-pitarget"></a>`piTarget`

```sml
val piTarget : node -> string option
```

`piTarget n` returns `SOME target` when `n` is a [`PINode`](#con-pinode), else `NONE`.

### <a name="val-nsprefix"></a>`nsPrefix`

```sml
val nsPrefix : node -> string option
```

`nsPrefix n` returns the bound prefix when `n` is a [`NamespaceNode`](#con-namespacenode).

### <a name="val-nsuri"></a>`nsUri`

```sml
val nsUri : node -> string option
```

`nsUri n` returns the namespace URI when `n` is a [`NamespaceNode`](#con-namespacenode).

### <a name="val-baseuri"></a>`baseUri`

```sml
val baseUri : node -> Uri.t option
```

`baseUri n` returns the effective XML Base URI of `n`, if known.

### <a name="val-documenturi"></a>`documentUri`

```sml
val documentUri : node -> Uri.t option
```

`documentUri n` returns the document URI for a [`DocumentNode`](#con-documentnode), else `NONE`.

### <a name="val-sourcespan"></a>`sourceSpan`

```sml
val sourceSpan : node -> XmlPos.span option
```

`sourceSpan n` returns the original XML source span of `n`, if recorded.

### <a name="val-unparsedentities"></a>`unparsedEntities`

```sml
val unparsedEntities : node -> XmlDtd.unparsed_entity_info list
```

`unparsedEntities n` lists DTD unparsed entities declared on `n`'s document.

### <a name="val-unparsedentitysystemid"></a>`unparsedEntitySystemId`

```sml
val unparsedEntitySystemId : node * string -> string option
```

`unparsedEntitySystemId (n, name)` resolves the system ID of entity `name`.

### <a name="val-unparsedentitypublicid"></a>`unparsedEntityPublicId`

```sml
val unparsedEntityPublicId : node * string -> string option
```

`unparsedEntityPublicId (n, name)` resolves the public ID of entity `name`.

## TinyTree axes (all list axes return nodes in document order)

### <a name="val-parent"></a>`parent`

```sml
val parent : node -> node option
```

`parent n` returns the parent node of `n`, or `NONE` if `n` is a root.

### <a name="val-root"></a>`root`

```sml
val root : node -> node
```

`root n` returns the root node of `n`'s TinyTree in O(1).

### <a name="val-children"></a>`children`

```sml
val children : node -> node list
```

`children n` lists direct children of `n` in document order.

### <a name="val-attributes"></a>`attributes`

```sml
val attributes : node -> node list
```

`attributes n` lists [`AttributeNode`](#con-attributenode)s of element `n` in document order.

### <a name="val-namespaces"></a>`namespaces`

```sml
val namespaces : node -> (string option * string) list
```

`namespaces n` lists all in-scope `(prefixOpt, uri)` bindings of `n`.

Includes the implicit `xml` namespace binding on every element node.

### <a name="val-namespacenodes"></a>`namespaceNodes`

```sml
val namespaceNodes : node -> node list
```

`namespaceNodes n` lists [`NamespaceNode`](#con-namespacenode) handles for element `n`.

### <a name="val-ancestors"></a>`ancestors`

```sml
val ancestors : node -> node list
```

`ancestors n` lists strict ancestors of `n` in document order (root first).

Reverse the list to obtain XPath reverse-axis proximity order.

### <a name="val-descendants"></a>`descendants`

```sml
val descendants : node -> node list
```

`descendants n` lists strict descendants of `n` in document order.

### <a name="val-precedingsiblings"></a>`precedingSiblings`

```sml
val precedingSiblings : node -> node list
```

`precedingSiblings n` lists siblings before `n` in document order.

Reverse the list to obtain XPath reverse-axis proximity order.

### <a name="val-followingsiblings"></a>`followingSiblings`

```sml
val followingSiblings : node -> node list
```

`followingSiblings n` lists siblings after `n` in document order.

### <a name="val-preceding"></a>`preceding`

```sml
val preceding : node -> node list
```

`preceding n` lists non-ancestor nodes before `n` in document order.

Reverse the list to obtain XPath reverse-axis proximity order.

### <a name="val-following"></a>`following`

```sml
val following : node -> node list
```

`following n` lists non-descendant nodes after `n` in document order.

## Persistent maps (keyed by XdmAtomic.sameKey)

### <a name="val-mapempty"></a>`mapEmpty`

```sml
val mapEmpty : xdm_map
```

The empty persistent XDM map.

**Example** `mapSize mapEmpty = 0`

### <a name="val-mapsize"></a>`mapSize`

```sml
val mapSize : xdm_map -> int
```

`mapSize m` returns the number of entries in `m` in O(1).

### <a name="val-mapget"></a>`mapGet`

```sml
val mapGet : xdm_map * XdmAtomic.atomic -> seq option
```

`mapGet (m, k)` looks up key `k` in `m` under [`XdmAtomic.sameKey`](../sig/XDM_ATOMIC.md#val-samekey).

### <a name="val-mapcontains"></a>`mapContains`

```sml
val mapContains : xdm_map * XdmAtomic.atomic -> bool
```

`mapContains (m, k)` is whether `m` contains a key matching `k`.

### <a name="val-mapput"></a>`mapPut`

```sml
val mapPut : xdm_map * XdmAtomic.atomic * seq -> xdm_map
```

`mapPut (m, k, v)` returns a new map with `k` bound to `v`.

**Example** `mapSize (mapPut (mapEmpty, XdmAtomic.parseLexical (XdmAtomic.Integer, "1"), empty)) = 1`

### <a name="val-mapremove"></a>`mapRemove`

```sml
val mapRemove : xdm_map * XdmAtomic.atomic -> xdm_map
```

`mapRemove (m, k)` returns a new map with any entry matching `k` removed.

### <a name="val-mapkeys"></a>`mapKeys`

```sml
val mapKeys : xdm_map -> XdmAtomic.atomic list
```

`mapKeys m` returns all keys of `m` ordered by [`XdmAtomic.compareSameKey`](../sig/XDM_ATOMIC.md#val-comparesamekey).

### <a name="val-mapentries"></a>`mapEntries`

```sml
val mapEntries : xdm_map -> (XdmAtomic.atomic * seq) list
```

`mapEntries m` returns all `(key, value)` pairs of `m` in key order.

## Persistent arrays (1-based indexing)

### <a name="val-arrayempty"></a>`arrayEmpty`

```sml
val arrayEmpty : xdm_array
```

The empty persistent XDM array.

**Example** `arraySize arrayEmpty = 0`

### <a name="val-arrayfromlist"></a>`arrayFromList`

```sml
val arrayFromList : seq list -> xdm_array
```

`arrayFromList xs` builds a persistent array from sequence list `xs`.

### <a name="val-arraytolist"></a>`arrayToList`

```sml
val arrayToList : xdm_array -> seq list
```

`arrayToList a` returns all member sequences of `a` in order.

### <a name="val-arraysize"></a>`arraySize`

```sml
val arraySize : xdm_array -> int
```

`arraySize a` returns the number of members in `a` in O(1).

### <a name="val-arrayget"></a>`arrayGet`

```sml
val arrayGet : xdm_array * int -> seq
```

`arrayGet (a, i)` returns the 1-based `i`\-th member of `a`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 1` or `i > arraySize a`.

### <a name="val-arrayput"></a>`arrayPut`

```sml
val arrayPut : xdm_array * int * seq -> xdm_array
```

`arrayPut (a, i, v)` returns a new array with 1-based slot `i` set to `v`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 1` or `i > arraySize a`.

### <a name="val-arrayappend"></a>`arrayAppend`

```sml
val arrayAppend : xdm_array * seq -> xdm_array
```

`arrayAppend (a, v)` returns a new array with `v` appended at the end.

### <a name="val-arraysubarray"></a>`arraySubarray`

```sml
val arraySubarray : xdm_array * int * int -> xdm_array
```

`arraySubarray (a, start, len)` extracts `len` members starting at 1-based `start`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `start < 1`, `len < 0` or `start - 1 + len > arraySize a`.

## Function items

### <a name="val-makefunc"></a>`makeFunc`

```sml
val makeFunc : {
  name : XmlName.qname option,
  arity : int,
  call : seq list -> seq
} -> func_item
```

`makeFunc spec` creates a first-class XDM 3.1 function item.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makefunc.name"></a>`name` | `XmlName.qname option` |  |
| <a name="fld-makefunc.arity"></a>`arity` | `int` |  |
| <a name="fld-makefunc.call"></a>`call` | `seq list -> seq` |  |

### <a name="val-funcname"></a>`funcName`

```sml
val funcName : func_item -> XmlName.qname option
```

`funcName f` returns the optional QName of function item `f`.

### <a name="val-funcarity"></a>`funcArity`

```sml
val funcArity : func_item -> int
```

`funcArity f` returns the declared arity of function item `f`.

### <a name="val-callfunc"></a>`callFunc`

```sml
val callFunc : func_item * seq list -> seq
```

`callFunc (f, args)` invokes function item `f` with argument sequences `args`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `length args <> funcArity f`.

---

<sub>Generated by runedoc from lib/xdm/xdm\_sig.sml; do not edit.</sub>
