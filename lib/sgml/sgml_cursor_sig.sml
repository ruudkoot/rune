(* Pure functional Huet zipper over `SgmlDoc.doc` (supporting local surgical
   lossless CST edits) and `Sgml.document` (read-only grove-ready navigation).

   Provides O(1) parent, child, and sibling movement, document-order axes,
   ID and `treeloc` addressing, and inherited SGML context without mutable
   parent pointers, mirroring `XmlCursor`, `YamlCursor`, `TomlCursor`,
   `JsonCursor`, `MarkdownCursor`, `Asn1Cursor`, and `IniCursor`.

   Area: XML and Web *)
signature SGML_CURSOR =
sig
  (* A pure cursor focused on a node in an SGML tree or CST document. *)
  type cursor

  (* `fromDoc d` focuses on the governing root element of lossless CST `d`.

     Example: `Option.map #gi (SgmlCursor.currentElement (SgmlCursor.fromDoc (SgmlDoc.parse "<!DOCTYPE a [<!ELEMENT a - - (#PCDATA)>]><a>hi</a>"))) = SOME "A"` *)
  val fromDoc : SgmlDoc.doc -> cursor

  (* `fromDocument d` focuses on the governing root element of `Sgml.document`. *)
  val fromDocument : Sgml.document -> cursor

  (* ---- O(1) focus inspection & local navigation ---- *)

  (* `current c` returns the `Sgml.node` focused by `c`. *)
  val current : cursor -> Sgml.node

  (* `currentElement c` returns `SOME e` when `current c` is `Sgml.Element e`. *)
  val currentElement : cursor -> Sgml.element option

  (* `parent c` moves to the enclosing element, or `NONE` at the root. *)
  val parent : cursor -> cursor option

  (* `root c` moves back to the root element. *)
  val root : cursor -> cursor

  (* `firstChild c` moves to the first child of `c`, or `NONE`. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last child of `c`, or `NONE`. *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the immediately following sibling, or `NONE`. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the immediately preceding sibling, or `NONE`. *)
  val prevSibling : cursor -> cursor option

  (* ---- Document-order axes & HyTime-aligned addressing ---- *)

  (* `children c` lists cursors for every direct child of `c`. *)
  val children : cursor -> cursor list

  (* `childElements c` lists cursors for direct `Sgml.Element` children of `c`. *)
  val childElements : cursor -> cursor list

  (* `ancestors c` lists cursors for every ancestor of `c`, nearest parent first. *)
  val ancestors : cursor -> cursor list

  (* `ancestorsOrSelf c` lists `c` followed by `ancestors c`. *)
  val ancestorsOrSelf : cursor -> cursor list

  (* `descendants c` lists cursors for every strict descendant in preorder. *)
  val descendants : cursor -> cursor list

  (* `descendantsOrSelf c` lists `c` followed by `descendants c` in preorder. *)
  val descendantsOrSelf : cursor -> cursor list

  (* `precedingSiblings c` lists preceding siblings in document order. *)
  val precedingSiblings : cursor -> cursor list

  (* `followingSiblings c` lists following siblings in document order. *)
  val followingSiblings : cursor -> cursor list

  (* `preceding c` lists all nodes preceding `c` in document order excluding
     ancestors of `c`. *)
  val preceding : cursor -> cursor list

  (* `following c` lists all nodes following `c` in document order excluding
     descendants of `c`. *)
  val following : cursor -> cursor list

  (* `findById (doc, id)` locates the first element in `doc` carrying an
     `ID` attribute equal to `id`.

     Example: `isSome (SgmlCursor.findById (Sgml.parse "<!DOCTYPE a [<!ELEMENT a - - (#PCDATA)><!ATTLIST a id ID #REQUIRED>]><a id=\"x1\">hi</a>", "x1"))` *)
  val findById : Sgml.document * string -> cursor option

  (* `treeLocOf c` returns the 1-based child-node index path from root to `c`,
     counting all sibling node kinds (`Element`, `Text`, `Comment`, `PI`, etc.). *)
  val treeLocOf : cursor -> int list

  (* ---- Inherited SGML context ---- *)

  (* `activeUseMap c` returns the active `SHORTREF` map name in scope at `c`. *)
  val activeUseMap : cursor -> string option

  (* `inScopeInclusions c` returns inherited `+(...)` included element GIs. *)
  val inScopeInclusions : cursor -> string list

  (* `inScopeExclusions c` returns inherited `-(...)` excluded element GIs. *)
  val inScopeExclusions : cursor -> string list

  (* ---- Local surgical lossless edits & reconstruction ---- *)

  (* `setAttr (name, value) c` updates attribute `name` on the focused element. *)
  val setAttr : string * string -> cursor -> cursor

  (* `removeAttr name c` removes attribute `name` from the focused element. *)
  val removeAttr : string -> cursor -> cursor

  (* `setText text c` replaces direct text content of the focused element. *)
  val setText : string -> cursor -> cursor

  (* `replace n c` replaces the focused node with `n`. *)
  val replace : Sgml.node -> cursor -> cursor

  (* `insertBefore n c` inserts `n` immediately before the focused node. *)
  val insertBefore : Sgml.node -> cursor -> cursor

  (* `insertAfter n c` inserts `n` immediately after the focused node. *)
  val insertAfter : Sgml.node -> cursor -> cursor

  (* `delete c` removes the focused node and moves focus to its parent. *)
  val delete : cursor -> cursor option

  (* `toDoc c` zips back to root and returns `SOME doc` when `c` originated
     from `fromDoc` (or `NONE` for a read-only `fromDocument` cursor). *)
  val toDoc : cursor -> SgmlDoc.doc option

  (* `toDocument c` zips back to root and returns the logical `Sgml.document`. *)
  val toDocument : cursor -> Sgml.document
end
