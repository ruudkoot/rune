(* XQuery and XPath Data Model (XDM) 3.1: immutable preorder-indexed TinyTree
   nodes, lazy sequences, persistent maps and arrays, and function items.

   Every document or constructed node lives in an immutable TinyTree backed by
   flat dense preorder vectors with a globally unique tree identifier, giving
   O(1) node identity (`sameNode`), O(1) document order (`compareOrder`),
   O(depth) ancestor walks, and contiguous linear scans for descendants and
   following nodes.

   Area: XML and Web *)
signature XDM =
sig
  (* The seven XDM 3.1 node kinds. *)
  datatype node_kind =
      DocumentNode
    | ElementNode
    | AttributeNode
    | NamespaceNode
    | TextNode
    | CommentNode
    | PINode

  (* Immutable handle into a preorder-indexed TinyTree with global identity. *)
  type node

  (* Persistent XDM 3.1 map keyed by `XdmAtomic.sameKey`. *)
  type xdm_map

  (* Persistent XDM 3.1 array with 1-based indexing. *)
  type xdm_array

  (* First-class XDM 3.1 function item. *)
  type func_item

  (* An XDM 3.1 item: node, atomic value, map, array or function item. *)
  datatype item =
      Node of node
    | Atomic of XdmAtomic.atomic
    | Map of xdm_map
    | Array of xdm_array
    | Func of func_item

  (* Memoized lazy XDM 3.1 sequence supporting O(1) short-circuiting. *)
  type seq

  (* PSVI type annotation attachable to element and attribute nodes. *)
  type psvi_annotation = {
    typeName : XmlName.qname,
    typedValue : XdmAtomic.atomic list,
    nilled : bool,
    isId : bool,
    isIdrefs : bool
  }

  (* ---- Sequences ---- *)

  (* The empty XDM sequence `()`.

     Example: `isEmpty empty andalso count empty = 0` *)
  val empty : seq

  (* `singleton x` creates a one-item sequence containing `x`. *)
  val singleton : item -> seq

  (* `fromList xs` converts item list `xs` into an XDM sequence. *)
  val fromList : item list -> seq

  (* `fromThunk f` creates a memoized lazy sequence driven by thunk `f`. *)
  val fromThunk : (unit -> (item * seq) option) -> seq

  (* `toList s` materializes every item of sequence `s` into a list. *)
  val toList : seq -> item list

  (* `append (a, b)` lazily concatenates sequence `a` followed by `b`. *)
  val append : seq * seq -> seq

  (* `uncons s` forces and splits `s` into `SOME (head, tail)` or `NONE`. *)
  val uncons : seq -> (item * seq) option

  (* `isEmpty s` is `true` when sequence `s` has no items. *)
  val isEmpty : seq -> bool

  (* `head s` returns the first item of `s`, or `NONE` if empty. *)
  val head : seq -> item option

  (* `count s` returns the number of items in `s`. *)
  val count : seq -> int

  (* `mapSeq f s` lazily applies `f` to every item of `s`. *)
  val mapSeq : (item -> item) -> seq -> seq

  (* `concatMapSeq f s` lazily maps `f` over `s` and concatenates results. *)
  val concatMapSeq : (item -> seq) -> seq -> seq

  (* `filterSeq p s` lazily retains only items of `s` satisfying `p`. *)
  val filterSeq : (item -> bool) -> seq -> seq

  (* `takeSeq (n, s)` lazily yields at most the first `n` items of `s`. *)
  val takeSeq : int * seq -> seq

  (* `dropSeq (n, s)` lazily skips the first `n` items of `s`. *)
  val dropSeq : int * seq -> seq

  (* ---- Tree construction and conversion ---- *)

  (* `fromDocument doc` builds a TinyTree `DocumentNode` from an XML document.

     Example: `stringValue (fromDocument (Xml.parse "<a>hi<b>!</b></a>")) = "hi!"` *)
  val fromDocument : Xml.document -> node

  (* `fromStream opts reader` builds a TinyTree in one pass over `reader`.

     Coalesces adjacent text nodes, drops empty text nodes, resolves inherited
     namespaces and `xml:base`, and records source spans when `keepSpans` is
     `true`. *)
  val fromStream : {keepSpans : bool, baseUri : string option} -> XmlStream.reader -> node

  (* `toXmlDocument n` converts a `DocumentNode` or `ElementNode` to an XML document.

     Raises: `Domain` if `n` has no document element or is another node kind. *)
  val toXmlDocument : node -> Xml.document

  (* `toXmlNode n` converts an element, text, comment or PI node to an XML node. *)
  val toXmlNode : node -> Xml.node option

  (* `makeDocument opts` builds a fresh immutable `DocumentNode` TinyTree.

     Deep-copies `children`, coalesces adjacent text nodes and drops empty
     text nodes.

     Raises: `Domain` if `children` contains an attribute or namespace node. *)
  val makeDocument : {baseUri : Uri.t option, children : node list} -> node

  (* `makeElement opts` builds a fresh parentless `ElementNode` TinyTree.

     Deep-copies `children` (unwrapping `DocumentNode` children), installs
     `attributes` and in-scope `namespaces`, and coalesces adjacent text.

     Raises: `Domain` if `attributes` contains a non-attribute node or if
     `children` contains an attribute or namespace node. *)
  val makeElement : {
    name : XmlName.qname,
    attributes : node list,
    namespaces : (string option * string) list,
    children : node list,
    baseUri : Uri.t option
  } -> node

  (* `makeAttribute opts` builds a standalone parentless `AttributeNode`. *)
  val makeAttribute : {name : XmlName.qname, value : string} -> node

  (* `makeNamespace opts` builds a standalone parentless `NamespaceNode`. *)
  val makeNamespace : {prefix : string option, uri : string} -> node

  (* `makeText s` builds a standalone parentless `TextNode` containing `s`. *)
  val makeText : string -> node

  (* `makeComment s` builds a standalone parentless `CommentNode`. *)
  val makeComment : string -> node

  (* `makePI opts` builds a standalone parentless `PINode`. *)
  val makePI : {target : string, data : string} -> node

  (* `copySubtree n` deep-copies `n` into a fresh TinyTree with new identity.

     Example: `let val d = fromDocument (Xml.parse "<a/>") in not (sameNode (d, copySubtree d)) end` *)
  val copySubtree : node -> node

  (* `withPsvi annotate n` returns a fresh tree with PSVI annotations attached.

     Calls `annotate` on each element and attribute node in `n`'s tree. *)
  val withPsvi : (node -> psvi_annotation option) -> node -> node

  (* ---- Identity, document order and Infoset/PSVI accessors ---- *)

  (* `nodeKind n` returns which of the seven XDM 3.1 node kinds `n` is. *)
  val nodeKind : node -> node_kind

  (* `treeId n` returns the unique integer identifier of `n`'s TinyTree. *)
  val treeId : node -> int

  (* `sameNode (a, b)` is XPath `is` node identity comparison in O(1). *)
  val sameNode : node * node -> bool

  (* `compareOrder (a, b)` compares `a` and `b` in total XDM document order.

     Within one tree, an element precedes its namespace nodes, which precede
     its attribute nodes, which precede its children and descendants. *)
  val compareOrder : node * node -> order

  (* `nodeName n` returns the expanded name of `n`, or `NONE` when unnamed. *)
  val nodeName : node -> XmlName.qname option

  (* `stringValue n` returns the XDM 3.1 `dm:string-value` of `n`. *)
  val stringValue : node -> string

  (* `typedValue n` returns the XDM 3.1 `dm:typed-value` atomic list of `n`. *)
  val typedValue : node -> XdmAtomic.atomic list

  (* `typeName n` returns the XDM 3.1 `dm:type-name` of `n`. *)
  val typeName : node -> XmlName.qname

  (* `isNilled n` returns the XDM 3.1 `dm:nilled` property of `n`. *)
  val isNilled : node -> bool

  (* `isId n` returns the XDM 3.1 `dm:is-id` property of `n`. *)
  val isId : node -> bool

  (* `isIdrefs n` returns the XDM 3.1 `dm:is-idrefs` property of `n`. *)
  val isIdrefs : node -> bool

  (* `piTarget n` returns `SOME target` when `n` is a `PINode`, else `NONE`. *)
  val piTarget : node -> string option

  (* `nsPrefix n` returns the bound prefix when `n` is a `NamespaceNode`. *)
  val nsPrefix : node -> string option

  (* `nsUri n` returns the namespace URI when `n` is a `NamespaceNode`. *)
  val nsUri : node -> string option

  (* `baseUri n` returns the effective XML Base URI of `n`, if known. *)
  val baseUri : node -> Uri.t option

  (* `documentUri n` returns the document URI for a `DocumentNode`, else `NONE`. *)
  val documentUri : node -> Uri.t option

  (* `sourceSpan n` returns the original XML source span of `n`, if recorded. *)
  val sourceSpan : node -> XmlPos.span option

  (* `unparsedEntities n` lists DTD unparsed entities declared on `n`'s document. *)
  val unparsedEntities : node -> XmlDtd.unparsed_entity_info list

  (* `unparsedEntitySystemId (n, name)` resolves the system ID of entity `name`. *)
  val unparsedEntitySystemId : node * string -> string option

  (* `unparsedEntityPublicId (n, name)` resolves the public ID of entity `name`. *)
  val unparsedEntityPublicId : node * string -> string option

  (* ---- TinyTree axes (all list axes return nodes in document order) ---- *)

  (* `parent n` returns the parent node of `n`, or `NONE` if `n` is a root. *)
  val parent : node -> node option

  (* `root n` returns the root node of `n`'s TinyTree in O(1). *)
  val root : node -> node

  (* `children n` lists direct children of `n` in document order. *)
  val children : node -> node list

  (* `attributes n` lists `AttributeNode`s of element `n` in document order. *)
  val attributes : node -> node list

  (* `namespaces n` lists all in-scope `(prefixOpt, uri)` bindings of `n`.

     Includes the implicit `xml` namespace binding on every element node. *)
  val namespaces : node -> (string option * string) list

  (* `namespaceNodes n` lists `NamespaceNode` handles for element `n`. *)
  val namespaceNodes : node -> node list

  (* `ancestors n` lists strict ancestors of `n` in document order (root first).

     Reverse the list to obtain XPath reverse-axis proximity order. *)
  val ancestors : node -> node list

  (* `descendants n` lists strict descendants of `n` in document order. *)
  val descendants : node -> node list

  (* `precedingSiblings n` lists siblings before `n` in document order.

     Reverse the list to obtain XPath reverse-axis proximity order. *)
  val precedingSiblings : node -> node list

  (* `followingSiblings n` lists siblings after `n` in document order. *)
  val followingSiblings : node -> node list

  (* `preceding n` lists non-ancestor nodes before `n` in document order.

     Reverse the list to obtain XPath reverse-axis proximity order. *)
  val preceding : node -> node list

  (* `following n` lists non-descendant nodes after `n` in document order. *)
  val following : node -> node list

  (* ---- Persistent maps (keyed by XdmAtomic.sameKey) ---- *)

  (* The empty persistent XDM map.

     Example: `mapSize mapEmpty = 0` *)
  val mapEmpty : xdm_map

  (* `mapSize m` returns the number of entries in `m` in O(1). *)
  val mapSize : xdm_map -> int

  (* `mapGet (m, k)` looks up key `k` in `m` under `XdmAtomic.sameKey`. *)
  val mapGet : xdm_map * XdmAtomic.atomic -> seq option

  (* `mapContains (m, k)` is whether `m` contains a key matching `k`. *)
  val mapContains : xdm_map * XdmAtomic.atomic -> bool

  (* `mapPut (m, k, v)` returns a new map with `k` bound to `v`.

     Example: `mapSize (mapPut (mapEmpty, XdmAtomic.parseLexical (XdmAtomic.Integer, "1"), empty)) = 1` *)
  val mapPut : xdm_map * XdmAtomic.atomic * seq -> xdm_map

  (* `mapRemove (m, k)` returns a new map with any entry matching `k` removed. *)
  val mapRemove : xdm_map * XdmAtomic.atomic -> xdm_map

  (* `mapKeys m` returns all keys of `m` ordered by `XdmAtomic.compareSameKey`. *)
  val mapKeys : xdm_map -> XdmAtomic.atomic list

  (* `mapEntries m` returns all `(key, value)` pairs of `m` in key order. *)
  val mapEntries : xdm_map -> (XdmAtomic.atomic * seq) list

  (* ---- Persistent arrays (1-based indexing) ---- *)

  (* The empty persistent XDM array.

     Example: `arraySize arrayEmpty = 0` *)
  val arrayEmpty : xdm_array

  (* `arrayFromList xs` builds a persistent array from sequence list `xs`. *)
  val arrayFromList : seq list -> xdm_array

  (* `arrayToList a` returns all member sequences of `a` in order. *)
  val arrayToList : xdm_array -> seq list

  (* `arraySize a` returns the number of members in `a` in O(1). *)
  val arraySize : xdm_array -> int

  (* `arrayGet (a, i)` returns the 1-based `i`-th member of `a`.

     Raises: `Subscript` if `i < 1` or `i > arraySize a`. *)
  val arrayGet : xdm_array * int -> seq

  (* `arrayPut (a, i, v)` returns a new array with 1-based slot `i` set to `v`.

     Raises: `Subscript` if `i < 1` or `i > arraySize a`. *)
  val arrayPut : xdm_array * int * seq -> xdm_array

  (* `arrayAppend (a, v)` returns a new array with `v` appended at the end. *)
  val arrayAppend : xdm_array * seq -> xdm_array

  (* `arraySubarray (a, start, len)` extracts `len` members starting at 1-based `start`.

     Raises: `Subscript` if `start < 1`, `len < 0` or `start - 1 + len > arraySize a`. *)
  val arraySubarray : xdm_array * int * int -> xdm_array

  (* ---- Function items ---- *)

  (* `makeFunc spec` creates a first-class XDM 3.1 function item. *)
  val makeFunc : {
    name : XmlName.qname option,
    arity : int,
    call : seq list -> seq
  } -> func_item

  (* `funcName f` returns the optional QName of function item `f`. *)
  val funcName : func_item -> XmlName.qname option

  (* `funcArity f` returns the declared arity of function item `f`. *)
  val funcArity : func_item -> int

  (* `callFunc (f, args)` invokes function item `f` with argument sequences `args`.

     Raises: `Domain` if `length args <> funcArity f`. *)
  val callFunc : func_item * seq list -> seq
end
