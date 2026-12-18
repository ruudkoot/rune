(* W3C MathML 3.0, MathML Core, and MathML 4.0 XML parser, serializer,
   whitespace normalizer, `<mfenced>` expander, and parallel-markup `id`/`xref`
   navigator built over `lib/xml` and `lib/entities`.

   Area: XML and Web

   See also: `MATHML_TYPES`, `MATHML_BUILD`, `XML`, `ENTITIES` *)
signature MATHML_XML =
sig
  (* XML namespace emission mode for serialization. *)
  datatype ns_mode =
      DefaultNamespace   (* `<math xmlns="http://www.w3.org/1998/Math/MathML">` *)
    | PrefixedNamespace of string (* `<m:math xmlns:m="...">` *)
    | NoNamespace        (* Bare `<math>` for HTML5 embedding *)

  (* Options controlling `parseWith`. *)
  type parse_options = {
    limits : MathmlLimits.limits,
    htmlEntities : bool,
    normalizeWhitespace : bool
  }

  (* Default strict XML parsing options (`XmlConfig.W3cCatalog`, section 2.1.7 whitespace normalization enabled). *)
  val defaultParseOptions : parse_options

  (* HTML5 / MathML Core fragment parsing options (pre-seeds all 2,125 `Entities.entries`). *)
  val htmlParseOptions : parse_options

  (* `parseWith opts src` parses MathML XML string `src` under `opts`.

     Raises: `MathmlError.Error` (`XmlError`, `AttributeError`, `LimitExceeded`) on malformed XML or resource breach. *)
  val parseWith : parse_options -> string -> MathmlTypes.document

  (* `parse src` parses strict MathML XML string `src` under `defaultParseOptions`.

     Example: `length (#body (MathmlXml.parse "<math><mi>x</mi></math>")) = 1` *)
  val parse : string -> MathmlTypes.document

  (* `parseHtmlFragment src` parses a DTD-less HTML5 / MathML Core fragment resolving all 2,125 HTML5/MathML named character entities. *)
  val parseHtmlFragment : string -> MathmlTypes.document

  (* `parseXml limits xmlDoc` converts a parsed `Xml.document` into a `MathmlTypes.document`. *)
  val parseXml : MathmlLimits.limits -> Xml.document -> MathmlTypes.document

  (* `parseElement limits elem` parses a `<math>` or subexpression `Xml.element`. *)
  val parseElement : MathmlLimits.limits -> Xml.element -> MathmlTypes.node

  (* `toXml {namespaceMode} doc` serializes `doc` into an `Xml.document`. *)
  val toXml : {namespaceMode : ns_mode} -> MathmlTypes.document -> Xml.document

  (* `toString doc` serializes `doc` to compact XML with default MathML namespace. *)
  val toString : MathmlTypes.document -> string

  (* `toPrettyString width doc` pretty-prints `doc` at column `width`. *)
  val toPrettyString : int -> MathmlTypes.document -> string

  (* `toHtmlString doc` serializes `doc` as an HTML5-embeddable `<math>` fragment (without XML declaration or namespace clutter). *)
  val toHtmlString : MathmlTypes.document -> string

  (* `expandMfenced node` recursively expands every `<mfenced>` element into its normative MathML 3.0 section 3.3.8.1 `<mrow>`/`<mo>` form. *)
  val expandMfenced : MathmlTypes.node -> MathmlTypes.node

  (* `findById (doc, id)` finds the first node in `doc` carrying `id = SOME id` (for parallel markup and `<share>` resolution). *)
  val findById : MathmlTypes.document * string -> MathmlTypes.node option

  (* `resolveXref (doc, node)` follows `#xref` on `node` to its linked node in `doc`, if present. *)
  val resolveXref : MathmlTypes.document * MathmlTypes.node -> MathmlTypes.node option
end
