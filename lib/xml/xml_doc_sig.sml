(* Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff
   editing of XML documents (`XmlDoc.toString (XmlDoc.parse s) = s` on zero
   edits).

   Untouched elements, attributes, quote styles (`"` vs `'`), entity
   references, character references, comments, processing instructions,
   CDATA sections, DOCTYPE internal subsets, whitespace, indentation, and
   CRLF/LF line endings are preserved verbatim across surgical updates.

   Area: XML and Web *)
signature XML_DOC =
sig
  (* Immutable lossless XML Concrete Syntax Tree. *)
  type doc

  (* 0-based child-element index path from the root element (`[]` is root). *)
  type path = int list

  (* Uniform diff summary reporting preserved-vs-rewritten bytes and node counts. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  (* ---- Parsing & construction ---- *)

  (* `parse s` parses a lossless XML CST from `s` under `XmlConfig.default`.

     Satisfies `toString (parse s) = s` verbatim on zero edits.

     Example: `let val s = "<root a='1'>\n  <!-- keep -->\n  <item xml:id=\"x\">hi</item>\n</root>\n" in XmlDoc.toString (XmlDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses a lossless XML CST under `cfg`.

     Raises: `XmlPos.XmlError` on any well-formedness, namespace, validity,
     or resource-limit violation. *)
  val parseWith : XmlConfig.config -> string -> doc

  (* `parseBytes cfg bytes` parses a lossless XML CST from raw `bytes`,
     preserving leading BOM and character encoding on zero-edit `toBytes`. *)
  val parseBytes : XmlConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses a lossless XML CST from `path` via
     `FileIo`. *)
  val parseFile : XmlConfig.config -> string -> doc

  (* `fromDocument wcfg doc` constructs a fresh `doc` formatted via
     `Xml.write wcfg doc`. *)
  val fromDocument : Xml.write_config -> Xml.document -> doc

  (* ---- Projection, queries & rendering ---- *)

  (* `toDocument d` projects `d` to its current logical `Xml.document`. *)
  val toDocument : doc -> Xml.document

  (* `toString d` renders `d` as UTF-8 text, copying untouched spans verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` as raw bytes (preserving BOM and encoding when
     originally parsed from bytes). *)
  val toBytes : doc -> Word8Vector.vector

  (* `diffStats d` reports preserved-vs-rewritten byte and node counts for `d`. *)
  val diffStats : doc -> diff_stats

  (* `findById (d, id)` returns the element path of the first element in `d`
     carrying `id` or `xml:id` equal to `id`, or `NONE`. *)
  val findById : doc * string -> path option

  (* `findElements (d, {uri, localName})` returns paths of all elements in `d`
     matching expanded name `(uri, localName)` in document order. *)
  val findElements : doc * {uri : string option, localName : string} -> path list

  (* ---- Surgical minimal-diff edits ---- *)

  (* `setAttr (d, p, qname, value)` sets or updates attribute `qname` on `p`.

     Preserves quote style when updating and keeps all other attributes and
     elements verbatim.

     Raises: `XmlPos.XmlError` (`Serialization`) if `p` is invalid or `qname`
     / `value` is illegal XML. *)
  val setAttr : doc * path * XmlName.qname * string -> doc

  (* `removeAttr (d, p, qname)` removes attribute `qname` from the element at `p`. *)
  val removeAttr : doc * path * XmlName.qname -> doc

  (* `setText (d, p, text)` replaces the content inside element `p` with
     escaped text `text`. *)
  val setText : doc * path * string -> doc

  (* `appendChild (d, p, node)` appends `node` as the last child of element `p`
     (materializing `<e/>` to `<e>...</e>` when needed). *)
  val appendChild : doc * path * Xml.node -> doc

  (* `prependChild (d, p, node)` prepends `node` as the first child of element `p`. *)
  val prependChild : doc * path * Xml.node -> doc

  (* `insertBefore (d, p, node)` inserts `node` immediately before element `p`.

     Raises: `XmlPos.XmlError` (`Serialization`) at root path `[]`. *)
  val insertBefore : doc * path * Xml.node -> doc

  (* `insertAfter (d, p, node)` inserts `node` immediately after element `p`.

     Raises: `XmlPos.XmlError` (`Serialization`) at root path `[]`. *)
  val insertAfter : doc * path * Xml.node -> doc

  (* `replaceNode (d, p, node)` replaces the element at `p` with `node`.

     Raises: `XmlPos.XmlError` (`Serialization`) if `p = []` and `node` is not an `Element`. *)
  val replaceNode : doc * path * Xml.node -> doc

  (* `deleteNode (d, p)` removes the element at `p` cleanly.

     Raises: `XmlPos.XmlError` (`Serialization`) at root path `[]`. *)
  val deleteNode : doc * path -> doc

  (* ---- Atomic file persistence ---- *)

  (* `writeFile path d` atomically writes `toBytes d` to `path` via
     `FileIo.writeBytesAtomic`. *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
     and atomically writes back only when modified, returning `diffStats`. *)
  val updateFile : XmlConfig.config -> string -> (doc -> doc) -> diff_stats
end
