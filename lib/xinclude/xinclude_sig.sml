(* W3C XML Inclusions (XInclude) Version 1.1 and W3C XPointer Framework
   processor over XML Infoset documents, URIs and character encodings.

   Expands `<xi:include>` elements with offline-safe default resource denial,
   XML and text inclusion, `xpointer` and `fragid`, `set-xml-id`, local and
   foreign attribute copying, `<xi:fallback>` recovery, circular loop and
   depth guards, `xml:base` and `xml:lang` fixup, and pluggable XPointer
   schemes.

   Area: XML and Web *)
signature XINCLUDE =
sig
  (* The W3C XInclude namespace URI (`"http://www.w3.org/2001/XInclude"`).

     Example: `xincludeNamespace = "http://www.w3.org/2001/XInclude"` *)
  val xincludeNamespace : string

  (* The XInclude 1.1 local-attributes namespace URI
     (`"http://www.w3.org/2001/XInclude/local-attributes"`).

     Example: `localAttrNamespace = "http://www.w3.org/2001/XInclude/local-attributes"` *)
  val localAttrNamespace : string

  (* A resource fetch request passed to the configured XInclude resolver,
     carrying the resolved target URI and optional HTTP negotiation hints. *)
  type resource_request = {
    uri : Uri.t,
    accept : string option,
    acceptLanguage : string option
  }

  (* Raw resource bytes supplied by an XInclude resolver, tagged as XML or
     text with optional transport encoding and overridden base URI. *)
  datatype resource_content =
      XmlBytes of {bytes : Word8Vector.vector, encoding : Encoding.scheme option, baseUri : Uri.t option}
    | TextBytes of {bytes : Word8Vector.vector, encoding : Encoding.scheme option}

  (* A pluggable XPointer scheme evaluator receiving the target document, the
     in-scope `xmlns()` prefix bindings, and the unescaped scheme data. *)
  type scheme_handler = {
    scheme : string,
    select : Xml.document * (string * string) list * string -> Xml.node list
  }

  (* An immutable XInclude processor configuration. *)
  type config

  (* Default offline-safe configuration: denies external resources, enables
     `xml:base`/`xml:lang` fixup, and caps depth (64), nodes (100000) and
     bytes (32 MiB). *)
  val default : config

  (* `withResolver r cfg` sets the external resource resolver function of
     `cfg` to `r`. *)
  val withResolver : (resource_request -> resource_content option) -> config -> config

  (* `withXmlConfig xc cfg` sets the XML parser configuration used when parsing
     included XML documents in `cfg`. *)
  val withXmlConfig : XmlConfig.config -> config -> config

  (* `withSchemeHandlers hs cfg` registers custom XPointer scheme handlers
     `hs` in `cfg`. *)
  val withSchemeHandlers : scheme_handler list -> config -> config

  (* `withBaseFixup b cfg` enables or disables Infoset `xml:base` fixup on
     top-level included elements. *)
  val withBaseFixup : bool -> config -> config

  (* `withLangFixup b cfg` enables or disables Infoset `xml:lang` fixup on
     top-level included elements. *)
  val withLangFixup : bool -> config -> config

  (* `withMaxDepth d cfg` sets the maximum nested inclusion depth of `cfg`
     (`NONE` disables the cap). *)
  val withMaxDepth : int option -> config -> config

  (* `withMaxNodes n cfg` sets the cumulative expanded node budget of `cfg`
     (`NONE` disables the cap). *)
  val withMaxNodes : int option -> config -> config

  (* `withMaxExpandedBytes n cfg` sets the cumulative expanded byte budget of
     `cfg` (`NONE` disables the cap). *)
  val withMaxExpandedBytes : int option -> config -> config

  (* Raised on fatal XInclude errors, unrecovered resource errors, or
     syntactically invalid XPointer expressions. *)
  exception XIncludeError of {code : string, message : string, uri : string option}

  (* `evaluateXPointer handlers (doc, ptr)` evaluates W3C XPointer Framework
     expression `ptr` against `doc`, dispatching custom schemes to `handlers`.

     Supports shorthand ID pointers (`xml:id` and DTD `ID`), `element()`,
     `xmlns()`, balanced-parenthesis circumflex escaping, and left-to-right
     fallthrough across pointer parts.

     Raises: `XIncludeError` if `ptr` violates the XPointer Framework syntax.

     Example: `case evaluateXPointer [] (Xml.parse "<a><b/><c>ok</c></a>", "element(/1/2)") of [Xml.Element e] => #localName (#name e) = "c" | _ => false` *)
  val evaluateXPointer : scheme_handler list -> Xml.document * string -> Xml.node list

  (* `process cfg doc` expands all `<xi:include>` elements in `doc` according
     to `cfg` and returns the resulting XML Infoset document.

     Raises: `XIncludeError` on fatal XInclude errors, circular inclusions,
     exceeded depth or expansion limits, or unrecovered resource errors.

     Example: `Xml.toString (process default (Xml.parse "<doc xmlns:xi=\"http://www.w3.org/2001/XInclude\"><xi:include href=\"missing.xml\"><xi:fallback>ok</xi:fallback></xi:include></doc>")) = "<doc xmlns:xi=\"http://www.w3.org/2001/XInclude\">ok</doc>"` *)
  val process : config -> Xml.document -> Xml.document
end
