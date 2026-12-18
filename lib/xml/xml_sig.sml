(* Pure XML Information Set (Second Edition) / XDM-ready tree representation,
   parsing, lossless serialization, pretty printing and Canonical XML.

   `document`, `element` and `node` are immutable, cycle-free and admit SML
   polymorphic equality (`=`). Text nodes satisfy XDM 3.1 section 6.7
   invariants: no empty `Text ""` nodes and no adjacent `Text` siblings.

   Area: XML and Web *)
signature XML =
sig
  (* An ordinary element attribute (excluding `xmlns` declarations, which live
     in `namespaces` on `element_data`). *)
  type attribute = {
    name : XmlName.qname,
    value : string,
    attrType : XmlDtd.attr_type,
    specified : bool
  }

  (* Element record parameterized by its child node type (SML '97 forbids
     `withtype` inside signatures; see `type element` below). *)
  type 'node element_data = {
    name : XmlName.qname,
    namespaces : XmlStream.ns_decl list,
    attributes : attribute list,
    children : 'node list
  }

  (* A node inside an XML element's content or an XML fragment. *)
  datatype node =
      Element of node element_data
    | Text of string
    | Comment of string
    | PI of {target : string, data : string}
    | UnexpandedEntity of string

  (* An XML Element Information Item. *)
  type element = node element_data

  (* A comment or processing instruction appearing in a document's prolog or
     epilog. *)
  datatype prolog_item =
      PrologComment of string
    | PrologPI of {target : string, data : string}

  (* Document Type Declaration Information Item carried on `document`. *)
  type doctype_decl = {
    name : string,
    publicId : string option,
    systemId : string option,
    notations : XmlDtd.notation_info list,
    unparsedEntities : XmlDtd.unparsed_entity_info list
  }

  (* A complete XML Document Information Item. *)
  type document = {
    version : XmlName.version,
    encoding : string option,
    standalone : bool option,
    baseUri : string option,
    prolog : prolog_item list,
    doctype : doctype_decl option,
    root : element,
    epilog : prolog_item list
  }

  (* ---- Parsing (built directly on XmlStream) ---- *)

  (* `parse s` parses UTF-8 XML document `s` using `XmlConfig.default`.

     Example: `#localName (#name (#root (parse "<root>hi</root>"))) = "root"` *)
  val parse : string -> document

  (* `parseWith cfg s` parses UTF-8 XML document `s` using configuration `cfg`.

     Example: `parseWith XmlConfig.default "<a/>" = parse "<a></a>"` *)
  val parseWith : XmlConfig.config -> string -> document

  (* `parseBytes cfg bv` parses raw bytes `bv` using `cfg` and XML Appendix F
     encoding autodetection. *)
  val parseBytes : XmlConfig.config -> Word8Vector.vector -> document

  (* `parseBinStream cfg ins` parses an XML document from binary stream `ins`. *)
  val parseBinStream : XmlConfig.config -> BinIO.instream -> document

  (* `parseChunks cfg refill` parses an XML document directly from byte-slice
     producer `refill ()` until it returns `NONE`. *)
  val parseChunks : XmlConfig.config -> (unit -> Word8VectorSlice.slice option) -> document

  (* `parseFile cfg path` opens and parses the XML file at `path`. *)
  val parseFile : XmlConfig.config -> string -> document

  (* `parseFragment cfg s` parses an XML external parsed general entity /
     fragment (`[78] extParsedEnt`) into a list of XDM-coalesced nodes.

     Example: `length (parseFragment XmlConfig.default "hi<b/>there") = 3` *)
  val parseFragment : XmlConfig.config -> string -> node list

  (* ---- Lossless serialization ---- *)

  (* Options controlling exact, lossless XML serialization. *)
  type write_config = {
    writeXmlDecl : bool,
    emptyElementSyntax : bool,
    escapeNonAscii : bool
  }

  (* Default lossless write options: omit XMLDecl (except XML 1.1), use `<e/>`,
     keep UTF-8 non-ASCII characters unescaped. *)
  val defaultWriteConfig : write_config

  (* `toString doc` serializes `doc` losslessly with `defaultWriteConfig`.

     Example: `toString (parse "<a x=\"1\">hi</a>") = "<a x=\"1\">hi</a>"` *)
  val toString : document -> string

  (* `write wcfg doc` serializes `doc` losslessly according to `wcfg`. *)
  val write : write_config -> document -> string

  (* `writeFragment wcfg ver nodes` serializes fragment `nodes` for XML
     version `ver`. *)
  val writeFragment : write_config -> XmlName.version -> node list -> string

  (* `writeTo (wcfg, outs, doc)` writes lossless serialization of `doc` to
     text output stream `outs`. *)
  val writeTo : write_config * TextIO.outstream * document -> unit

  (* `writeBytes (wcfg, enc) doc` serializes `doc` losslessly and encodes the
     output bytes using `enc` (emitting a BOM for UTF-16/UTF-32 schemes). *)
  val writeBytes : write_config * Encoding.scheme -> document -> Word8Vector.vector

  (* `writeFile wcfg path doc` atomically writes `write wcfg doc` to `path`
     via `FileIo.writeTextAtomic`. *)
  val writeFile : write_config -> string -> document -> unit

  (* ---- Namespace-aware element query helpers ---- *)

  (* `attrVal (elem, localName)` returns the value of the first unnamespaced
     attribute named `localName` on `elem`, or `NONE`.

     Example: `attrVal (#root (parse "<a k=\"v\"/>"), "k") = SOME "v"` *)
  val attrVal : element * string -> string option

  (* `attrValQ (elem, {uri, localName})` returns the value of the first
     attribute matching expanded name `(uri, localName)` on `elem`, or `NONE`. *)
  val attrValQ : element * {uri : string option, localName : string} -> string option

  (* `childElements elem` returns the direct `Element` children of `elem` in
     document order. *)
  val childElements : element -> element list

  (* `findChild (elem, {uri, localName})` returns the first direct child
     element matching expanded name `(uri, localName)`, or `NONE`. *)
  val findChild : element * {uri : string option, localName : string} -> element option

  (* `findChildren (elem, {uri, localName})` returns all direct child elements
     matching expanded name `(uri, localName)` in document order. *)
  val findChildren : element * {uri : string option, localName : string} -> element list

  (* `textContent elem` returns the concatenation of all descendant `Text`
     nodes of `elem` in document order.

     Example: `textContent (#root (parse "<p>a<b>b</b>c</p>")) = "abc"` *)
  val textContent : element -> string

  (* ---- Pretty printing over lib/pretty ---- *)

  (* Syntax-highlighting annotation roles emitted by `toDoc`. *)
  datatype role =
      TagRole
    | AttrNameRole
    | AttrValueRole
    | CommentRole
    | PIRole
    | DeclRole
    | EntityRole

  (* Configuration for whitespace-safe XML pretty printing. *)
  type pretty_config = {
    indent : int,
    writeXmlDecl : bool,
    emptyElementSyntax : bool,
    trimIgnorableWhitespace : bool
  }

  (* Default pretty-print options: 2-space indent, no XMLDecl (except 1.1),
     `<e/>` empty elements, trim ignorable element-only whitespace. *)
  val defaultPrettyConfig : pretty_config

  (* `toDoc pcfg doc` renders `doc` as a Wadler-Lindig `role Pretty.doc`.

     Mixed-content elements and `xml:space="preserve"` subtrees are never
     re-indented. *)
  val toDoc : pretty_config -> document -> role Pretty.doc

  (* `pretty width doc` pretty-prints `doc` to target line width `width` using
     `defaultPrettyConfig`. *)
  val pretty : int -> document -> string

  (* `prettyWith pcfg width doc` pretty-prints `doc` to target line width
     `width` using `pcfg`. *)
  val prettyWith : pretty_config -> int -> document -> string

  (* ---- Canonical XML (for deterministic output and xmlconf oracles) ---- *)

  (* Canonical XML serialization profile. *)
  datatype canonical_form =
      JamesClarkXmlTest
    | W3cC14n1_0 of {withComments : bool}
    | W3cC14n1_1 of {withComments : bool}
    | W3cExcC14n1_0 of {withComments : bool, inclusivePrefixes : string list}

  (* `canonical form doc` serializes `doc` in canonical form `form`.

     Example: `canonical JamesClarkXmlTest (parse "<a b=\"2\" a=\"1\"/>") = "<a a=\"1\" b=\"2\"></a>"` *)
  val canonical : canonical_form -> document -> string

  (* `canonicalElement (form, inheritedNs) elem` canonicalizes element subtree
     `elem` given ancestor in-scope namespace bindings `inheritedNs`.

     Used by W3C XML Signature (`xml-exc-c14n#` / `c14n`) to canonicalize
     embedded `<ds:SignedInfo>` and `<ds:Object>` subtrees. *)
  val canonicalElement : canonical_form * (string option * string) list -> element -> string

  (* `canonicalNodes (form, inheritedNs) nodes` canonicalizes node sequence
     `nodes` given ancestor in-scope namespace bindings `inheritedNs`.

     Used by W3C RDF 1.1/1.2 `rdf:XMLLiteral` (`rdf:parseType="Literal"`) to
     apply Exclusive XML C14N 1.0 without comments to a property element's
     children.

     Example: `canonicalNodes (W3cExcC14n1_0 {withComments = false, inclusivePrefixes = []}, [(SOME "ex", "http://example.org/")]) (#children (#root (parse "<p xmlns:ex=\"http://example.org/\"><ex:a b=\"2\" a=\"1\"/></p>"))) = "<ex:a xmlns:ex=\"http://example.org/\" a=\"1\" b=\"2\"></ex:a>"` *)
  val canonicalNodes : canonical_form * (string option * string) list -> node list -> string

  (* `inScopeNamespaces (inheritedNs, elem)` computes the updated in-scope
     namespace bindings active inside `elem` after applying `#namespaces elem`
     to `inheritedNs`. *)
  val inScopeNamespaces : (string option * string) list * element -> (string option * string) list
end
