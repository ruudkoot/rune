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

  (* A top-level or nested link extracted from an XML document or stream. *)
  datatype link =
      SimpleLink of simple_link
    | ExtendedLink of extended_link

  (* Raised by `extractDocument` and `extractStream` on malformed XLink
     attributes or missing required attributes. *)
  exception XLinkError of {code : string, message : string, span : XmlPos.span option}

  (* `extractDocument doc` extracts all XLink simple and extended links from
     `doc` in document start-element order.

     Raises: `XLinkError` if an element has an invalid `xlink:type`,
     `xlink:show`, `xlink:actuate`, non-NCName label/from/to, or a locator
     missing `xlink:href`.

     Example: `case extractDocument (Xml.parse "<a xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:href=\"https://example.org/\"/>") of [SimpleLink s] => #href s = SOME "https://example.org/" | _ => false` *)
  val extractDocument : Xml.document -> link list

  (* `extractStream r` extracts all XLink simple and extended links from pull
     reader `r` in document start-element order.

     Raises: `XLinkError` with the offending element span on malformed XLink
     attributes or a locator missing `xlink:href`.

     Example: `extractStream (XmlStream.fromString XmlConfig.default "<a xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:href=\"u\"/>") = extractDocument (Xml.parse "<a xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:href=\"u\"/>")` *)
  val extractStream : XmlStream.reader -> link list

  (* `validateDocument doc` checks all XLink 1.1 attribute and structural
     constraints on `doc` and returns every violation as `{code, message}`.

     Example: `null (validateDocument (Xml.parse "<a xmlns:xl=\"http://www.w3.org/1999/xlink\" xl:href=\"https://example.org/\" xl:show=\"new\"/>"))` *)
  val validateDocument : Xml.document -> {code : string, message : string} list
end
