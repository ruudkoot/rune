(* W3C XML Linking Language (XLink) Version 1.1 extraction and validation over
   XML Infoset documents and streaming XML readers.

   Supports XLink 1.1 implicit simple links (elements carrying `xlink:href`
   without `xlink:type`), `xlink:type="none"` suppression, extended links with
   locators, resources, arcs and titles, `xml:base` inheritance and full
   document validation.

   Area: XML and Web *)
signature XLINK =
sig
  (* The W3C XLink namespace URI (`"http://www.w3.org/1999/xlink"`).

     Example: `xlinkNamespace = "http://www.w3.org/1999/xlink"` *)
  val xlinkNamespace : string

  (* The kind of an XLink element as determined by `xlink:type` or the XLink
     1.1 implicit `Simple` rule. *)
  datatype link_type =
      Simple
    | Extended
    | Locator
    | Arc
    | Resource
    | Title
    | NoLink

  (* Values of the `xlink:show` behavior attribute (`new`, `replace`, `embed`,
     `other`, `none`). *)
  datatype show = New | Replace | Embed | OtherShow | NoneShow

  (* Values of the `xlink:actuate` behavior attribute (`onLoad`, `onRequest`,
     `other`, `none`). *)
  datatype actuate = OnLoad | OnRequest | OtherActuate | NoneActuate

  (* An extracted XLink simple link together with its inherited `xml:base` URI
     and carrying element QName. *)
  type simple_link = {
    href : string option,
    role : string option,
    arcrole : string option,
    title : string option,
    show : show option,
    actuate : actuate option,
    baseUri : Uri.t option,
    element : XmlName.qname
  }

  (* A traversal arc child (`xlink:type="arc"`) of an extended link. *)
  type arc_traversal = {
    fromLabel : string option,
    toLabel : string option,
    arcrole : string option,
    title : string option,
    show : show option,
    actuate : actuate option
  }

  (* An extracted XLink extended link with its direct locator, resource and arc
     children, inherited `xml:base` URI and carrying element QName. *)
  type extended_link = {
    role : string option,
    title : string option,
    locators : {label : string option, href : string, role : string option, title : string option} list,
    resources : {label : string option, role : string option, title : string option} list,
    arcs : arc_traversal list,
    baseUri : Uri.t option,
    element : XmlName.qname
  }

  (* A participating endpoint of an extended link: either a remote locator or a
     local resource. *)
  datatype endpoint =
      RemoteEndpoint of {label : string option, href : string, role : string option, title : string option}
    | LocalEndpoint of {label : string option, role : string option, title : string option}

  (* A resolved traversal connecting a starting endpoint to an ending endpoint
     under a specific arc of an extended link. *)
  type traversal = {
    arc : arc_traversal,
    from : endpoint,
    to : endpoint
  }

  (* A top-level or nested link extracted from an XML document or stream. *)
  datatype link =
      SimpleLink of simple_link
    | ExtendedLink of extended_link

  (* Raised by `extractDocument` and `extractStream` on malformed XLink
     attributes, missing required attributes, or duplicate arc pairs. *)
  exception XLinkError of {code : string, message : string, span : XmlPos.span option}

  (* `extractDocument doc` extracts all XLink simple and extended links from
     `doc` in document start-element order.

     Raises: `XLinkError` if an element has an invalid `xlink:type`,
     `xlink:show`, `xlink:actuate`, non-NCName label/from/to, a locator
     missing `xlink:href`, or duplicate `(from, to)` arc pairs in an extended
     link.

     Example: `case extractDocument (Xml.parse "<a xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:href=\"https://example.org/\"/>") of [SimpleLink s] => #href s = SOME "https://example.org/" | _ => false` *)
  val extractDocument : Xml.document -> link list

  (* `extractStream r` extracts all XLink simple and extended links from pull
     reader `r` in document start-element order.

     Raises: `XLinkError` with the offending element span on malformed XLink
     attributes, a locator missing `xlink:href`, or duplicate `(from, to)` arc
     pairs in an extended link.

     Example: `extractStream (XmlStream.fromString XmlConfig.default "<a xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:href=\"u\"/>") = extractDocument (Xml.parse "<a xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:href=\"u\"/>")` *)
  val extractStream : XmlStream.reader -> link list

  (* `validateDocument doc` checks all XLink 1.1 attribute and structural
     constraints on `doc` and returns every violation as `{code, message}`.

     Example: `null (validateDocument (Xml.parse "<a xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:href=\"https://example.org/\" xl:show=\"new\"/>"))` *)
  val validateDocument : Xml.document -> {code : string, message : string} list

  (* `resolveHref (baseUri, href)` resolves IRI reference `href` against
     optional `baseUri`, returning `NONE` if `href` is not a valid RFC 3987 IRI.

     Example: `Option.map Uri.toString (resolveHref (SOME (Uri.parse (Uri.Rfc3987, "https://example.org/a/b.xml")), "../c.xml")) = SOME "https://example.org/c.xml"` *)
  val resolveHref : Uri.t option * string -> Uri.t option

  (* `resolveArcs ext` resolves all traversal arcs of extended link `ext` into
     concrete `(from, to)` endpoint pairs per XLink 1.1 section 5.1.3.

     Omitted `from` or `to` labels match all participating locators and
     resources of `ext` in document order.

     Example: `case extractDocument (Xml.parse "<e xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:type=\"extended\"><l xl:type=\"locator\" xl:href=\"u\" xl:label=\"a\"/><r xl:type=\"resource\" xl:label=\"b\"/><a xl:type=\"arc\" xl:from=\"b\" xl:to=\"a\"/></e>") of [ExtendedLink e] => List.length (resolveArcs e) = 1 | _ => false` *)
  val resolveArcs : extended_link -> traversal list
end
