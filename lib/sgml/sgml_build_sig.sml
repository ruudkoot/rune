(* Validating SML '97 combinators for authoring ISO 8879 SGML documents,
   elements, and fragments.

   Area: XML and Web *)
signature SGML_BUILD =
sig
  (* `attr (name, value)` builds a specified `CDATA` attribute.

     Example: `#name (SgmlBuild.attr ("id", "x1")) = "id"` *)
  val attr : string * string -> Sgml.attribute

  (* `tokenAttr (name, value)` builds a specified `NMTOKEN` attribute. *)
  val tokenAttr : string * string -> Sgml.attribute

  (* `idAttr (name, id)` builds a validated `ID` attribute. *)
  val idAttr : string * string -> Sgml.attribute

  (* `boolAttr token` builds a minimized name-token attribute (e.g. `NOWRAP`). *)
  val boolAttr : string -> Sgml.attribute

  (* `el gi attrs children` builds a validated `Sgml.element`.

     Example: `#gi (SgmlBuild.el "P" [] [SgmlBuild.txt "hi"]) = "P"` *)
  val el : string -> Sgml.attribute list -> Sgml.node list -> Sgml.element

  (* `emptyEl gi attrs` builds an empty `Sgml.element`. *)
  val emptyEl : string -> Sgml.attribute list -> Sgml.element

  (* `node e` wraps element `e` as `Sgml.Element e`. *)
  val node : Sgml.element -> Sgml.node

  (* `txt s` builds a `Sgml.Text s` node. *)
  val txt : string -> Sgml.node

  (* `sdata (entityName, text)` builds a `Sgml.Sdata` node. *)
  val sdata : string * string -> Sgml.node

  (* `externalData entityName` builds a `Sgml.ExternalData` reference node. *)
  val externalData : string -> Sgml.node

  (* `comment s` builds a validated `Sgml.Comment s` node (rejecting `"--"`). *)
  val comment : string -> Sgml.node

  (* `pi data` builds a validated `Sgml.PI data` node. *)
  val pi : string -> Sgml.node

  (* `frag nodes` coalesces adjacent `Text` nodes and drops empty `Text ""`. *)
  val frag : Sgml.node list -> Sgml.node list

  (* `doc root` wraps `root` in a default `Sgml.document`. *)
  val doc : Sgml.element -> Sgml.document

  (* `docWith opts root` wraps `root` with explicit declaration, DOCTYPE, DTD,
     prolog, and epilog. *)
  val docWith : {
    decl : SgmlDecl.decl,
    doctypeName : string option,
    publicId : string option,
    systemId : string option,
    dtd : SgmlDtd.dtd,
    prolog : Sgml.prolog_item list,
    epilog : Sgml.prolog_item list
  } -> Sgml.element -> Sgml.document

  (* `validate d` validates `d` against its attached `SgmlDecl.decl` and
     `SgmlDtd.dtd`, returning `d` or raising `SgmlPos.SgmlError`. *)
  val validate : Sgml.document -> Sgml.document
end
