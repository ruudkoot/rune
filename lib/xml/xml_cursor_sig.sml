(* Pure functional Huet zipper over `Xml.document` and `Xml.element`.

   Provides O(1) parent, child and sibling navigation, all XPath document-order
   axes, inherited Infoset / XDM context (`inScopeNamespaces`, `resolveQName`,
   `baseUri`, `xmlLang`, `preserveSpace`), ID lookup and immutable tree edits
   without introducing cyclic `ref` pointers into `Xml.node`.

   Area: XML *)
signature XML_CURSOR =
sig
  (* A pure cursor focused on a node inside an XML tree. *)
  type cursor

  (* `fromDocument doc` focuses on the root element of `doc`, retaining
     `#baseUri doc` for `baseUri` resolution.

     Example: `case currentElement (fromDocument (Xml.parse "<a/>")) of SOME e => #localName (#name e) = "a" | NONE => false` *)
  val fromDocument : Xml.document -> cursor

  (* `fromElement elem` focuses on `elem` as a standalone root element. *)
  val fromElement : Xml.element -> cursor

  (* ---- Focus inspection and O(1) local navigation ---- *)

  (* `current c` is the `Xml.node` currently focused by `c`. *)
  val current : cursor -> Xml.node

  (* `currentElement c` is `SOME e` when `current c` is `Xml.Element e`,
     or `NONE` otherwise. *)
  val currentElement : cursor -> Xml.element option

  (* `parent c` moves up to the enclosing element, or returns `NONE` at the root. *)
  val parent : cursor -> cursor option

  (* `root c` moves up to the root element of the tree. *)
  val root : cursor -> cursor

  (* `firstChild c` moves to the first child of the focused element, or `NONE`. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last child of the focused element, or `NONE`. *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the immediately following sibling, or `NONE`. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the immediately preceding sibling, or `NONE`. *)
  val prevSibling : cursor -> cursor option

  (* ---- XPath-aligned axes ---- *)

  (* `children c` lists cursors for every direct child of `c` in document order. *)
  val children : cursor -> cursor list

  (* `childElements c` lists cursors for direct `Xml.Element` children of `c`. *)
  val childElements : cursor -> cursor list

  (* `ancestors c` lists cursors for every ancestor of `c`, nearest parent first. *)
  val ancestors : cursor -> cursor list

  (* `ancestorsOrSelf c` is `c :: ancestors c`. *)
  val ancestorsOrSelf : cursor -> cursor list

  (* `descendants c` lists cursors for every strict descendant of `c` in
     document (preorder) order. *)
  val descendants : cursor -> cursor list

  (* `descendantsOrSelf c` is `c :: descendants c`. *)
  val descendantsOrSelf : cursor -> cursor list

  (* `precedingSiblings c` lists sibling cursors before `c` in document order. *)
  val precedingSiblings : cursor -> cursor list

  (* `followingSiblings c` lists sibling cursors after `c` in document order. *)
  val followingSiblings : cursor -> cursor list

  (* `preceding c` lists all non-ancestor cursors occurring before `c` in
     document order. *)
  val preceding : cursor -> cursor list

  (* `following c` lists all non-descendant cursors occurring after `c` in
     document order. *)
  val following : cursor -> cursor list

  (* ---- Inherited Infoset / XDM context ---- *)

  (* `inScopeNamespaces c` returns all non-empty in-scope `(prefixOpt, uri)`
     bindings at `c`, including the implicit `xml` binding. *)
  val inScopeNamespaces : cursor -> (string option * string) list

  (* `lookupNamespaceUri (c, prefixOpt)` resolves `prefixOpt` (`NONE` for
     default namespace) in the in-scope namespaces of `c`.

     Example: `lookupNamespaceUri (fromDocument (Xml.parse "<a xmlns:p=\"urn:x\"/>"), SOME "p") = SOME "urn:x"` *)
  val lookupNamespaceUri : cursor * string option -> string option

  (* `resolveQName (c, {useDefault}, qstr)` resolves lexical QName `qstr`
     against `inScopeNamespaces c`.

     Unprefixed names use the default namespace only when `useDefault = true`. *)
  val resolveQName : cursor * {useDefault : bool} * string -> XmlName.qname option

  (* `baseUri c` computes the effective XML Base URI at `c` by resolving
     inherited `xml:base` attributes against the document base URI via `Uri.resolve`. *)
  val baseUri : cursor -> Uri.t option

  (* `xmlLang c` returns the effective inherited `xml:lang` value at `c`, or
     `NONE` when unset or reset to `""`. *)
  val xmlLang : cursor -> string option

  (* `preserveSpace c` is whether the nearest inherited `xml:space` is `"preserve"`. *)
  val preserveSpace : cursor -> bool

  (* `findById (doc, id)` locates the first element in `doc` carrying an `ID`
     or `xml:id` attribute equal to `id`.

     Example: `isSome (findById (Xml.parse "<a xml:id=\"x1\"/>", "x1"))` *)
  val findById : Xml.document * string -> cursor option

  (* ---- Functional editing and tree reconstruction ---- *)

  (* `replace n c` returns a new cursor with `current` replaced by `n`. *)
  val replace : Xml.node -> cursor -> cursor

  (* `toElement c` zips back to the root and returns the reconstructed root
     `Xml.element`. *)
  val toElement : cursor -> Xml.element
end
