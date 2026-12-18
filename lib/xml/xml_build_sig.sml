(* Validating SML '97 combinators for constructing well-formed XML documents
   and fragments.

   Every constructor checks XML name, namespace, comment, PI and character
   invariants (raising `XmlPos.XmlError` with `Serialization` on violation)
   and coalesces adjacent `Xml.Text` nodes so serialized output is guaranteed
   well-formed.

   Area: XML and Web *)
signature XML_BUILD =
sig
  (* Unified attribute or namespace-declaration item for element combinators. *)
  datatype attr_item =
      Attr of Xml.attribute
    | NsDecl of XmlStream.ns_decl

  (* `uname localName` constructs an unprefixed, unnamespaced `XmlName.qname`.

     Example: `#localName (uname "item") = "item"` *)
  val uname : string -> XmlName.qname

  (* `qname {uri, prefix, localName}` constructs a validated `XmlName.qname`. *)
  val qname : {uri : string option, prefix : string option, localName : string} -> XmlName.qname

  (* `ns {prefix, uri}` returns a scoped namespace builder factory (`decl`,
     `qname`, `el`, `node`, `attr`) bound to `prefix` and `uri`.

     Example: `let val svg = ns {prefix = NONE, uri = "http://www.w3.org/2000/svg"} in #uri (#name (#el svg "svg" [#decl svg] [])) = SOME "http://www.w3.org/2000/svg" end` *)
  val ns : {prefix : string option, uri : string} -> {
    decl : attr_item,
    qname : string -> XmlName.qname,
    el : string -> attr_item list -> Xml.node list -> Xml.element,
    node : string -> attr_item list -> Xml.node list -> Xml.node,
    attr : string * string -> attr_item
  }

  (* `attr (name, value)` constructs an unnamespaced attribute item. *)
  val attr : string * string -> attr_item

  (* `attrQ (q, value)` constructs an attribute item with expanded name `q`. *)
  val attrQ : XmlName.qname * string -> attr_item

  (* `xmlns uri` constructs a default namespace declaration (`xmlns="uri"`). *)
  val xmlns : string -> attr_item

  (* `xmlnsPrefix (prefix, uri)` constructs a prefixed namespace declaration
     (`xmlns:prefix="uri"`). *)
  val xmlnsPrefix : string * string -> attr_item

  (* `xmlLang lang` constructs an `xml:lang` attribute item. *)
  val xmlLang : string -> attr_item

  (* `xmlSpace preserve` constructs `xml:space="preserve"` when `true`, or
     `xml:space="default"` when `false`. *)
  val xmlSpace : bool -> attr_item

  (* `xmlBase uri` constructs an `xml:base` attribute item. *)
  val xmlBase : string -> attr_item

  (* `xmlId id` constructs a validated `xml:id` attribute item (`XmlDtd.Id`). *)
  val xmlId : string -> attr_item

  (* `el name attrs children` builds an unnamespaced `Xml.element`, coalescing
     adjacent `Text` children.

     Example: `Xml.toString (doc (el "a" [attr ("x", "1")] [txt "hi"])) = "<a x=\"1\">hi</a>"` *)
  val el : string -> attr_item list -> Xml.node list -> Xml.element

  (* `elQ q attrs children` builds an `Xml.element` with expanded name `q`. *)
  val elQ : XmlName.qname -> attr_item list -> Xml.node list -> Xml.element

  (* `node e` wraps element `e` as `Xml.Element e`. *)
  val node : Xml.element -> Xml.node

  (* `txt s` constructs a validated `Xml.Text s` node. *)
  val txt : string -> Xml.node

  (* `intText n` constructs `Xml.Text (Int.toString n)` with ASCII `-` for
     negative integers.

     Example: `intText ~42 = Xml.Text "-42"` *)
  val intText : int -> Xml.node

  (* `comment s` constructs a validated `Xml.Comment s` node (rejecting `"--"`
     and trailing `"-"`). *)
  val comment : string -> Xml.node

  (* `pi (target, data)` constructs a validated `Xml.PI` node (rejecting
     reserved `"xml"` targets and `"?>"` in `data`). *)
  val pi : string * string -> Xml.node

  (* `frag nodes` coalesces adjacent `Xml.Text` nodes and drops empty `Xml.Text ""`.

     Example: `frag [txt "a", txt "", txt "b"] = [Xml.Text "ab"]` *)
  val frag : Xml.node list -> Xml.node list

  (* `doc root` wraps `root` in a default XML 1.0 `Xml.document`. *)
  val doc : Xml.element -> Xml.document

  (* `docWith opts root` wraps `root` in an `Xml.document` with explicit
     version, standalone flag, prolog, DOCTYPE and epilog. *)
  val docWith : {
    version : XmlName.version,
    standalone : bool option,
    prolog : Xml.prolog_item list,
    doctype : Xml.doctype_decl option,
    epilog : Xml.prolog_item list
  } -> Xml.element -> Xml.document
end
