(* Pure immutable HTML Living Standard DOM tree ADT, parser, serializer,
   pretty printer, and XML interop.

   Implements WHATWG sections 13.2, 13.3, and 13.4 tree construction,
   fragment parsing, serialization, Wadler-Lindig pretty printing, html5lib
   tree dumps, and strict or coercing XML conversion.

   Area: XML and Web *)
signature HTML =
sig
  (* XML namespace URI classification for HTML, SVG, and MathML elements. *)
  datatype namespace =
      HtmlNs    (* HTML namespace ("http://www.w3.org/1999/xhtml") *)
    | SvgNs     (* SVG namespace ("http://www.w3.org/2000/svg") *)
    | MathMlNs  (* MathML namespace ("http://www.w3.org/1998/Math/MathML") *)

  (* Namespace classification for element attributes. *)
  datatype attr_ns =
      NoNs      (* Unqualified attribute with no namespace *)
    | XmlNs     (* XML namespace ("http://www.w3.org/XML/1998/namespace") *)
    | XmlnsNs   (* XMLNS namespace ("http://www.w3.org/2000/xmlns/") *)
    | XlinkNs   (* XLink namespace ("http://www.w3.org/1999/xlink") *)

  (* An attribute on an HTML, SVG, or MathML element. *)
  type attribute = {
    ns : attr_ns,
    prefix : string option,
    localName : string,
    value : string
  }

  (* Document quirks mode determined during doctype processing. *)
  datatype quirks_mode =
      NoQuirks       (* Standards mode *)
    | LimitedQuirks  (* Almost standards mode *)
    | Quirks         (* Quirks mode *)

  (* Document type declaration information. *)
  type doctype = {
    name : string option,
    publicId : string option,
    systemId : string option
  }

  (* Generic element data parameterized over its child node type. *)
  type 'node element_data = {
    ns : namespace,
    tag : string,
    attributes : attribute list,
    children : 'node list,
    templateContent : 'node list option
  }

  (* A processing instruction, `<?target data?>`.

     The parser makes one of `<?` followed by a target of ASCII letters,
     digits, `-` and `_` (the first not a digit or `-`), other than `xml` and
     `xml-stylesheet` (WHATWG 13.2.5.72 to 13.2.5.76). *)
  type processing_instruction = {target : string, data : string}

  (* A node inside an HTML element's content or document fragment. *)
  datatype node =
      Element of node element_data
    | Text of string
    | Comment of string
    | ProcessingInstruction of processing_instruction

  (* An HTML element node. *)
  type element = node element_data

  (* A top-level node in an HTML document. *)
  datatype doc_node =
      DocDoctype of doctype
    | DocComment of string
    | DocProcessingInstruction of processing_instruction
    | DocElement of element

  (* A complete parsed HTML document. *)
  type document = {
    quirks : quirks_mode,
    encoding : Encoding.scheme,
    baseUri : string option,
    nodes : doc_node list
  }

  (* Result of parsing an HTML document, pairing the document with syntax errors. *)
  type parse_result = {
    document : document,
    errors : HtmlPos.error list
  }

  (* Result of parsing an HTML fragment, pairing child nodes with syntax errors. *)
  type fragment_result = {
    nodes : node list,
    errors : HtmlPos.error list
  }

  (* ---- Constants ---- *)

  (* `htmlNamespace` is the XML namespace URI string for HTML elements ("http://www.w3.org/1999/xhtml"). *)
  val htmlNamespace : string

  (* `svgNamespace` is the XML namespace URI string for SVG elements ("http://www.w3.org/2000/svg"). *)
  val svgNamespace : string

  (* `mathMlNamespace` is the XML namespace URI string for MathML elements ("http://www.w3.org/1998/Math/MathML"). *)
  val mathMlNamespace : string

  (* `xlinkNamespace` is the XML namespace URI string for XLink attributes ("http://www.w3.org/1999/xlink"). *)
  val xlinkNamespace : string

  (* `namespaceUri ns` is the standard URI string for namespace `ns`. *)
  val namespaceUri : namespace -> string

  (* ---- Parsing ---- *)

  (* `parse s` parses the UTF-8 HTML string `s` into a `document` using default configuration. *)
  val parse : string -> document

  (* `parseWith cfg s` parses the UTF-8 HTML string `s` into a `document` using `cfg`. *)
  val parseWith : HtmlConfig.config -> string -> document

  (* `parseWithErrors cfg s` parses `s`, returning both the `document` and any accumulated errors. *)
  val parseWithErrors : HtmlConfig.config -> string -> parse_result

  (* `parseBytes cfg bytes` parses raw byte vector `bytes` with automatic encoding detection.

     The encoding comes from `HtmlConfig.withEncoding`, a BOM, the `<meta>`
     prescan of the first 1,024 bytes, or the fallback (WHATWG section 13.2.3). A
     later `<meta>` naming another encoding restarts the parse in it unless
     the encoding was certain or `HtmlConfig.withAllowMetaEncodingChange
     false`; `#encoding` of the result is the encoding the document was
     finally decoded with. `parseBytesWithErrors`, `parseBinStream`,
     `parseFile` and `parseFileWithErrors` do the same. *)
  val parseBytes : HtmlConfig.config -> Word8Vector.vector -> document

  (* `parseBytesWithErrors cfg bytes` parses `bytes`, returning the document and accumulated errors. *)
  val parseBytesWithErrors : HtmlConfig.config -> Word8Vector.vector -> parse_result

  (* `parseBinStream cfg strm` parses from binary input stream `strm`. *)
  val parseBinStream : HtmlConfig.config -> BinIO.instream -> document

  (* `parseFile cfg path` parses the HTML file at `path`. *)
  val parseFile : HtmlConfig.config -> string -> document

  (* `parseFileWithErrors cfg path` parses `path`, returning document and errors. *)
  val parseFileWithErrors : HtmlConfig.config -> string -> parse_result

  (* `parseFragment cfg ctx s` parses HTML fragment `s` under context element `ctx` per WHATWG section 13.4. *)
  val parseFragment : HtmlConfig.config -> {contextNs : namespace, contextTag : string} -> string -> node list

  (* `parseFragmentWithErrors cfg ctx s` parses fragment `s`, returning nodes and accumulated errors. *)
  val parseFragmentWithErrors : HtmlConfig.config -> {contextNs : namespace, contextTag : string} -> string -> fragment_result

  (* ---- Inspection Helpers ---- *)

  (* `doctypeOf doc` returns the doctype of `doc`, or `NONE` if none was declared. *)
  val doctypeOf : document -> doctype option

  (* `rootElement doc` returns the root `<html>` element of `doc`, or `NONE` if absent. *)
  val rootElement : document -> element option

  (* `headElement doc` returns the `<head>` element of `doc`, or `NONE` if absent. *)
  val headElement : document -> element option

  (* `bodyElement doc` returns the `<body>` or `<frameset>` element of `doc`, or `NONE` if absent. *)
  val bodyElement : document -> element option

  (* `titleText doc` returns the text content of the `<title>` element, or `NONE` if absent. *)
  val titleText : document -> string option

  (* `textContent n` recursively extracts all text under node `n`. *)
  val textContent : node -> string

  (* `elementText el` recursively extracts all text under element `el`. *)
  val elementText : element -> string

  (* `getAttr (el, name)` returns the value of attribute `name` on `el`, or `NONE`. *)
  val getAttr : element * string -> string option

  (* `getAttrNs (el, ns, name)` returns the value of attribute `name` in namespace `ns`, or `NONE`. *)
  val getAttrNs : element * attr_ns * string -> string option

  (* `hasAttr (el, name)` evaluates to `true` iff `el` has attribute `name`. *)
  val hasAttr : element * string -> bool

  (* `classes el` returns the list of whitespace-separated class names from `el`'s `class` attribute. *)
  val classes : element -> string list

  (* `hasClass (el, cls)` evaluates to `true` iff `el` has class `cls`. *)
  val hasClass : element * string -> bool

  (* ---- Serialization & Pretty Printing ---- *)

  (* Configuration options for HTML serialization per WHATWG section 13.3. *)
  type write_config = {
    escapeNbsp : bool,
    escapeNonAscii : bool,
    minimizeBooleanAttrs : bool,
    preservePreNewline : bool,
    scripting : bool
  }

  (* `defaultWriteConfig` contains the standard WHATWG serialization defaults. *)
  val defaultWriteConfig : write_config

  (* `toString doc` serializes `doc` to standard HTML5 string using `defaultWriteConfig`. *)
  val toString : document -> string

  (* `write cfg doc` serializes `doc` to an HTML string according to `cfg`. *)
  val write : write_config -> document -> string

  (* `writeElement cfg el` serializes element `el` and its subtree to an HTML string. *)
  val writeElement : write_config -> element -> string

  (* `writeNode cfg n` serializes node `n` to an HTML string. *)
  val writeNode : write_config -> node -> string

  (* `writeFragment cfg nodes` serializes a list of fragment `nodes` to an HTML string. *)
  val writeFragment : write_config -> node list -> string

  (* `writeTo (cfg, out, doc)` writes serialized `doc` to text output stream `out`. *)
  val writeTo : write_config * TextIO.outstream * document -> unit

  (* `toBytes doc` serializes `doc` with `defaultWriteConfig` and encodes the
     output bytes using `#encoding doc`. *)
  val toBytes : document -> Word8Vector.vector

  (* `writeBytes (cfg, enc) doc` serializes `doc` with `cfg` and encodes the
     output bytes using `enc`. *)
  val writeBytes : write_config * Encoding.scheme -> document -> Word8Vector.vector

  (* `writeFile cfg path doc` atomically writes `doc` (encoded in
     `#encoding doc`) to `path` via `FileIo.writeBytesAtomic`. *)
  val writeFile : write_config -> string -> document -> unit

  (* Syntactic roles for syntax highlighting in pretty-printed HTML. *)
  datatype role =
      TagRole
    | AttrNameRole
    | AttrValueRole
    | CommentRole
    | ProcessingInstructionRole
    | DoctypeRole
    | RawTextRole

  (* Configuration options for Wadler-Lindig pretty printing. *)
  type pretty_config = {
    indent : int,
    escapeNbsp : bool,
    minimizeBooleanAttrs : bool,
    trimIgnorableWhitespace : bool
  }

  (* `defaultPrettyConfig` contains default pretty printing settings (2-space indent). *)
  val defaultPrettyConfig : pretty_config

  (* `toDoc cfg doc` formats `doc` into an annotated `Pretty.doc` with syntax roles. *)
  val toDoc : pretty_config -> document -> role Pretty.doc

  (* `pretty width doc` renders `doc` at line `width` using `defaultPrettyConfig`. *)
  val pretty : int -> document -> string

  (* `prettyWith cfg width doc` renders `doc` at line `width` using `cfg`. *)
  val prettyWith : pretty_config -> int -> document -> string

  (* ---- Conformance Dump ---- *)

  (* `html5libTreeFormat doc` formats `doc` into the canonical `html5lib-tests` tree format. *)
  val html5libTreeFormat : document -> string

  (* `html5libFragmentFormat nodes` formats fragment `nodes` into the canonical `html5lib-tests` format. *)
  val html5libFragmentFormat : node list -> string

  (* ---- XML Interop ---- *)

  (* `toXml doc` strictly converts `doc` into an `Xml.document`. Raises `HtmlPos.HtmlError` if names or text are invalid XML.

     A processing instruction becomes an XML one; its target must be an XML
     name other than `xml` in any case, and its data must not contain `?>`
     (error codes `invalid-xml-pi-target` and `invalid-xml-pi-data`). *)
  val toXml : document -> Xml.document

  (* `toXmlCoerce doc` converts `doc` into an `Xml.document`, safely coercing invalid names and characters.

     A processing instruction whose target is not an XML name is dropped, and
     `?>` in the data of one becomes `? >`. *)
  val toXmlCoerce : document -> Xml.document

  (* `fromXml xmlDoc` converts an `Xml.document` into an `Html.document`. XML processing instructions become `ProcessingInstruction` nodes. *)
  val fromXml : Xml.document -> document
end
