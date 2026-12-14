(* Grove-ready ISO 8879 SGML ADT, normalized emission, Wadler-Lindig Pretty
   layout, OpenSP ESIS, ISO/IEC 13673 RAST, and bidirectional `lib/xml` bridge.

   Retains every SGML Property Set field needed by future DSSSL, HyTime, and
   SDIF roadmaps while staying pure, immutable, and cycle-free.

   Area: XML and Web *)
signature SGML =
sig
  (* An element attribute value with type and specification metadata. *)
  type attribute = SgmlStream.attr_value

  (* Element record parameterized by its child node type (SML '97 avoids
     `withtype` inside signatures). *)
  type 'node element_data = {
    gi : string,
    attributes : attribute list,
    linkAttributes : (string * attribute list) list,
    children : 'node list,
    omittedStart : bool,
    omittedEnd : bool,
    included : bool
  }

  (* An accessed entity recorded for future SDIF (ISO 9069) & FSI packaging. *)
  type entity_record = {
    name : string,
    kind : SgmlConfig.entity_kind,
    publicId : string option,
    systemId : string option,
    encoding : Encoding.scheme option,
    notation : string option,
    dataAttrs : (string * string) list
  }

  (* A comment or processing instruction in the prolog or epilog. *)
  datatype prolog_item =
      PrologComment of string
    | PrologPI of string

  (* A node in SGML element content, mutually recursive with `SUBDOC` documents. *)
  datatype node =
      Element of node element_data
    | Text of string
    | Sdata of {entityName : string, text : string}
    | ExternalData of string
    | Subdoc of {entityName : string, doc : document_rec}
    | Comment of string
    | PI of string

  (* A complete SGML document (or subdocument). *)
  and document_rec = DocumentRec of {
    decl : SgmlDecl.decl,
    encoding : Encoding.scheme option,
    baseUri : string option,
    prolog : prolog_item list,
    doctypeName : string option,
    publicId : string option,
    systemId : string option,
    dtd : SgmlDtd.dtd,
    root : node element_data,
    concur : (string * node element_data) list,
    epilog : prolog_item list,
    entityInventory : entity_record list
  }

  (* An SGML element node payload. *)
  type element = node element_data

  (* A parsed or constructed SGML document. *)
  type document = document_rec

  (* ---- Parsing ---- *)

  (* `parse s` parses UTF-8 SGML document `s` using `SgmlConfig.default`.

     Example: `#gi (Sgml.rootOf (Sgml.parse "<!DOCTYPE a [<!ELEMENT a - - (#PCDATA)>]><a>hi</a>")) = "A"` *)
  val parse : string -> document

  (* `parseWith cfg s` parses UTF-8 SGML document `s` using `cfg`. *)
  val parseWith : SgmlConfig.config -> string -> document

  (* `parseBytes cfg bv` parses raw bytes `bv` using `cfg`. *)
  val parseBytes : SgmlConfig.config -> Word8Vector.vector -> document

  (* `parseBinStream cfg ins` parses an SGML document from binary stream `ins`. *)
  val parseBinStream : SgmlConfig.config -> BinIO.instream -> document

  (* `parseFile cfg path` reads and parses the SGML file at `path`. *)
  val parseFile : SgmlConfig.config -> string -> document

  (* ---- Inspection & equality ---- *)

  (* `declOf d` returns the active `SgmlDecl.decl` of `d`. *)
  val declOf : document -> SgmlDecl.decl

  (* `dtdOf d` returns the compiled governing `SgmlDtd.dtd` of `d`. *)
  val dtdOf : document -> SgmlDtd.dtd

  (* `rootOf d` returns the governing root element of `d`. *)
  val rootOf : document -> element

  (* `concurOf d` returns any concurrent (`CONCUR`) document instances. *)
  val concurOf : document -> (string * element) list

  (* `entityInventoryOf d` returns all entities accessed while parsing `d`. *)
  val entityInventoryOf : document -> entity_record list

  (* `attrOf (e, name)` looks up attribute `name` on element `e`. *)
  val attrOf : element * string -> string option

  (* `textContent e` concatenates all descendant `Text` and `Sdata` strings. *)
  val textContent : element -> string

  (* `equal (d1, d2)` tests structural ESIS-level equality of `d1` and `d2`. *)
  val equal : document * document -> bool

  (* ---- Normalized SGML serialization (`osgmlnorm`-style) ---- *)

  (* Tag-emission policy for normalized SGML output. *)
  datatype tag_style = FullTags | MinimalSafe

  (* Configuration for `write`, `toBytes`, and `writeFile`. *)
  type write_config = {
    writeDecl : bool,
    writeDoctype : bool,
    tagStyle : tag_style,
    quoteAttrsAlways : bool,
    lineEnding : string
  }

  (* Default normalized write configuration (`FullTags`, quoted attributes, LF). *)
  val defaultWriteConfig : write_config

  (* `toString d` serializes `d` as normalized SGML using `defaultWriteConfig`. *)
  val toString : document -> string

  (* `write wcfg d` serializes `d` according to `wcfg`. *)
  val write : write_config -> document -> string

  (* `toBytes wcfg enc d` serializes `d` and encodes it with `lib/encoding`. *)
  val toBytes : write_config -> Encoding.scheme -> document -> Word8Vector.vector

  (* `writeFile wcfg path d` atomically persists `d` to `path` via temp file,
     `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : write_config -> string -> document -> unit

  (* ---- Syntax-annotated Wadler-Lindig Pretty layout (`lib/pretty`) ---- *)

  (* Semantic syntax-highlighting roles emitted by `toDoc`. *)
  datatype role =
      TagRole | AttrNameRole | AttrValueRole | CommentRole
    | PIRole | DeclRole | EntityRole | SdataRole

  (* Options for mixed-content-safe SGML pretty printing. *)
  type pretty_config = {
    indent : int,
    writeDecl : bool,
    writeDoctype : bool
  }

  (* Default pretty-print options (2-space indent, omit `<!SGML>`). *)
  val defaultPrettyConfig : pretty_config

  (* `toDoc pcfg d` renders `d` as a mixed-content-safe `role Pretty.doc`. *)
  val toDoc : pretty_config -> document -> role Pretty.doc

  (* `pretty width d` pretty-prints `d` to line width `width`. *)
  val pretty : int -> document -> string

  (* `prettyWith pcfg width d` pretty-prints `d` using `pcfg` and `width`. *)
  val prettyWith : pretty_config -> int -> document -> string

  (* ---- OpenSP ESIS & ISO/IEC 13673 RAST ---- *)

  (* `toEsis d` formats `d` in exact OpenSP `onsgmls` ESIS line format. *)
  val toEsis : document -> string

  (* `parseEsis s` parses an OpenSP ESIS transcript `s` into an `Sgml.document`. *)
  val parseEsis : string -> document

  (* `toRast d` formats `d` in exact ISO/IEC 13673 RAST format (`onsgmls -t`). *)
  val toRast : document -> string

  (* ---- Bidirectional `lib/xml` bridge (`osx`-style) ---- *)

  (* Options controlling SGML-to-XML conversion. *)
  type xml_bridge_config = {
    lowercaseNames : bool,
    mapSdataViaEntities : bool,
    sdataFallbackPI : bool
  }

  (* Default XML bridge options: lowercase uppercase-folded GIs, map ISO SDATA
     via `lib/entities`, and emit `<?sdata ...?>` PI for unmapped SDATA. *)
  val defaultXmlBridgeConfig : xml_bridge_config

  (* `toXml cfg d` converts `d` into a well-formed `Xml.document`. *)
  val toXml : xml_bridge_config -> document -> Xml.document

  (* `fromXml xdoc` converts `Xml.document` into an `Sgml.document` under
     `SgmlDecl.xml10`. *)
  val fromXml : Xml.document -> document
end
