(* OASIS RELAX NG DTD Compatibility 1.0 (`a:documentation`, `a:defaultValue`,
   and `ID`/`IDREF`/`IDREFS`) static compatibility checker and `XmlCursor`-based
   Infoset augmenter.

   Area: XML and Web *)
signature RNG_DTD_COMPAT =
sig
  (* A declared `a:defaultValue` attribute rule for an expanded element name. *)
  type default_attr = {
    elemUri : string,
    elemLocal : string,
    attrUri : string,
    attrLocal : string,
    value : string
  }

  (* Compiled DTD Compatibility metadata (`a:defaultValue` and `ID`/`IDREF`/`IDREFS` tables). *)
  type compat_info

  (* Empty DTD Compatibility info with no default values or ID-typed attributes.

     Example: `null (defaultAttributes empty)` *)
  val empty : compat_info

  (* `checkAndExtract reg doc` checks OASIS RELAX NG DTD Compatibility 1.0
     rules for `doc` under datatype registry `reg`.

     Simplifies `doc`, verifies `a:defaultValue` and `ID`/`IDREF`/`IDREFS`
     static constraints, and returns `Xsd.Ok compat_info` or `Xsd.Err errors`.

     Example: `case checkAndExtract RngDatatype.defaultRegistry (RngXml.parseString "<element name=\"a\" xmlns=\"http://relaxng.org/ns/structure/1.0\" xmlns:a=\"http://relaxng.org/ns/compatibility/annotations/1.0\"><optional><attribute name=\"v\" a:defaultValue=\"1\"/></optional></element>") of Xsd.Ok ci => length (defaultAttributes ci) = 1 | Xsd.Err _ => false` *)
  val checkAndExtract : RngDatatype.registry -> RngAst.schema_doc -> (compat_info, string list) Xsd.result

  (* `checkWithConfig cfg doc` simplifies `doc` under full `cfg` (supporting
     `<include>` and `<externalRef>` resolvers) and checks OASIS DTD Compatibility 1.0. *)
  val checkWithConfig : RngConfig.config -> RngAst.schema_doc -> (compat_info, string list) Xsd.result

  (* `defaultAttributes info` returns all statically checked `a:defaultValue` rules. *)
  val defaultAttributes : compat_info -> default_attr list

  (* `idKindFor info {elemUri, elemLocal, attrUri, attrLocal}` returns the
     DTD-Compatibility ID-type for the given element/attribute pair.

     Returns `IdType`, `IdRefType`, `IdRefsType`, or `IdNone`. *)
  val idKindFor : compat_info -> {
    elemUri : string,
    elemLocal : string,
    attrUri : string,
    attrLocal : string
  } -> RngDatatype.id_kind

  (* `defaultsForElement info {uri, localName}` returns all `a:defaultValue`
     entries applicable to element `(uri, localName)`. *)
  val defaultsForElement : compat_info -> {uri : string, localName : string} -> default_attr list

  (* `augmentDocument info doc` returns a new `Xml.document` with missing
     `a:defaultValue` attributes inserted (`specified = false`) using `XmlCursor`. *)
  val augmentDocument : compat_info -> Xml.document -> Xml.document
end
