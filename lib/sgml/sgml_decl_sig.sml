(* ISO 8879 SGML Declaration representation, parser, serializer, and curated
   built-in declarations.

   Supports ISO 8879:1986, Amendment 1, TC1 (Annex J extended naming), and TC2
   (Annex K WebSGML).

   Area: XML and Web *)
signature SGML_DECL =
sig
  (* Mapping target of a character range in a `CHARSET` or `SYNTAX` `DESCSET`. *)
  datatype desc_target =
      BaseChar of int
    | Unused
    | LiteralDesc of string

  (* A contiguous character-number range inside `DESCSET`. *)
  type desc_range = {
    first : int,
    count : int,
    target : desc_target
  }

  (* A `BASESET` public identifier paired with its `DESCSET` character ranges. *)
  type baseset_block = {
    publicId : string,
    ranges : desc_range list
  }

  (* A complete `CHARSET` character-set description. *)
  type charset = baseset_block list

  (* `CAPACITY` specification (classic `SGMLREF`/`PUBLIC` or TC2 `NONE`). *)
  datatype capacity =
      CapacityNone
    | CapacityPublic of string
    | CapacityTable of (string * int) list

  (* `SCOPE` of the declared concrete syntax (`DOCUMENT` or `INSTANCE`). *)
  datatype scope = ScopeDocument | ScopeInstance

  (* `SHUNCHAR` specification. *)
  datatype shunchar =
      ShuncharNone
    | ShuncharSpec of {controls : bool, chars : int list}

  (* Function-character classes declared in `SYNTAX FUNCTION`. *)
  datatype function_class =
      FunChar | MsiChar | MsoChar | MssChar | SepChar

  (* `SYNTAX FUNCTION` bindings (`RE`, `RS`, `SPACE`, plus custom classes). *)
  type function_set = {
    re : int,
    rs : int,
    space : int,
    extras : (string * function_class * int) list
  }

  (* Inclusive character-number code range `(lo, hi)`. *)
  type code_range = int * int

  (* `SYNTAX NAMING` including TC1 Annex J Extended Naming Rules (`NAMESTRT`/
     `NAMECHAR` ranges) and `NAMECASE` folding policies. *)
  type naming = {
    lcnmstrt : int list,
    ucnmstrt : int list,
    lcnmchar : int list,
    ucnmchar : int list,
    namestrtRanges : code_range list,
    namecharRanges : code_range list,
    generalCaseFold : bool,
    entityCaseFold : bool
  }

  (* All ISO 8879 + TC2 general delimiter roles. *)
  datatype delim_role =
      AND | COM | CRO | DSC | DSO | DTGC | DTGO | ERO | ETAGO
    | GRPC | GRPO | HCRO | LIT | LITA | MDC | MDO | MINUS | MSC
    | NESTC | NET | OPT | OR | PERO | PIC | PIO | PLUS | REFC
    | REP | RNI | SEQ | STAGO | TAGC | VI

  (* `SYNTAX DELIM` general and short-reference delimiter table. *)
  type delim_set = {
    general : (delim_role * string) list,
    shortrefNone : bool,
    shortrefAdd : string list
  }

  (* `SYNTAX QUANTITY` limits (classic table or TC2 `NONE`). *)
  datatype quantity =
      QuantityNone
    | QuantityTable of (string * int) list

  (* Complete concrete `SYNTAX` specification. *)
  type syntax = {
    publicId : string option,
    shunchar : shunchar,
    charset : charset,
    functions : function_set,
    naming : naming,
    delims : delim_set,
    reservedNames : (string * string) list,
    quantity : quantity,
    switches : (int * int) list,
    syntaxEntities : (string * int) list
  }

  (* TC2 Annex K `SHORTTAG STARTTAG NETENABL` setting. *)
  datatype netenabl = NetNone | NetImmed | NetAll

  (* TC2 Annex K `IMPLYDEF ELEMENT` setting. *)
  datatype imply_element = ImplyElemNo | ImplyElemYes | ImplyElemAnyOther

  (* TC2 Annex K `OTHER VALIDITY` setting. *)
  datatype validity_mode = ValidityType | ValidityNoAssert

  (* TC2 Annex K `OTHER ENTITIES REF` setting. *)
  datatype ent_ref_mode = EntRefAny | EntRefInternal | EntRefNone

  (* Granular `SHORTTAG` feature flags (subsuming classic `SHORTTAG YES|NO`). *)
  type shorttag_spec = {
    startEmpty : bool,
    startUnclosed : bool,
    startNetenabl : netenabl,
    endEmpty : bool,
    endUnclosed : bool,
    attrDefault : bool,
    attrOmitName : bool,
    attrValue : bool
  }

  (* TC2 Annex K `IMPLYDEF` flags for DTD-less / partial-DTD WebSGML. *)
  type implydef_spec = {
    attlist : bool,
    doctype : bool,
    element : imply_element,
    entity : bool,
    notation : bool
  }

  (* Complete `FEATURES` specification covering ISO 8879 + Amd 1 + TC2. *)
  type features = {
    datatag : bool,
    omittag : bool,
    rank : bool,
    shorttag : shorttag_spec,
    emptynrm : bool,
    implydef : implydef_spec,
    linkSimple : int option,
    linkImplicit : bool,
    linkExplicit : int option,
    concur : int option,
    subdoc : int option,
    formal : bool,
    urn : bool,
    keepRsRe : bool,
    validity : validity_mode,
    entitiesRef : ent_ref_mode,
    entitiesIntegral : bool
  }

  (* An immutable SGML Declaration (`<!SGML ...>`). *)
  type decl

  (* ISO 8879 Reference Concrete Syntax declaration (minimal features off).

     Example: `SgmlDecl.isoVersionOf SgmlDecl.reference = "ISO 8879:1986"` *)
  val reference : decl

  (* Basic SGML document declaration (`OMITTAG YES`, `SHORTTAG YES`). *)
  val basic : decl

  (* OpenSP implied SGML declaration (relaxed quantities, full Unicode data). *)
  val openspImplied : decl

  (* W3C HTML 4.01 SGML declaration. *)
  val html4 : decl

  (* OASIS DocBook 4.5 SGML declaration. *)
  val docbook4 : decl

  (* ISO/IEC 15445:2000 (ISO-HTML) SGML declaration. *)
  val iso15445 : decl

  (* ISO 8879 TC2 Annex K WebSGML declaration with `IMPLYDEF` enabled. *)
  val webSgml : decl

  (* ISO 8879 TC2 Annex L.2 SGML declaration for XML 1.0. *)
  val xml10 : decl

  (* `parse s` parses an SGML declaration `<!SGML ...>` from `s`.

     Example: `SgmlDecl.isoVersionOf (SgmlDecl.parse (SgmlDecl.toString SgmlDecl.basic)) = "ISO 8879:1986"` *)
  val parse : string -> decl

  (* `toString d` serializes `d` as a conformant `<!SGML ...>` declaration. *)
  val toString : decl -> string

  (* `isoVersionOf d` returns the minimum literal version (e.g. `"ISO 8879:1986"`). *)
  val isoVersionOf : decl -> string

  (* `charsetOf d` returns the document `CHARSET` of `d`. *)
  val charsetOf : decl -> charset

  (* `capacityOf d` returns the `CAPACITY` set of `d`. *)
  val capacityOf : decl -> capacity

  (* `scopeOf d` returns the `SCOPE` (`ScopeDocument` or `ScopeInstance`). *)
  val scopeOf : decl -> scope

  (* `syntaxOf d` returns the declared concrete `SYNTAX` of `d`. *)
  val syntaxOf : decl -> syntax

  (* `featuresOf d` returns the enabled `FEATURES` of `d`. *)
  val featuresOf : decl -> features

  (* `appinfoOf d` returns the `APPINFO` string, or `NONE` for `APPINFO NONE`. *)
  val appinfoOf : decl -> string option

  (* `seeAlsoOf d` returns any TC2 `SEEALSO` public identifiers. *)
  val seeAlsoOf : decl -> string list

  (* `withFeatures f d` returns `d` with features replaced by `f`. *)
  val withFeatures : features -> decl -> decl

  (* `withSyntax s d` returns `d` with concrete syntax replaced by `s`. *)
  val withSyntax : syntax -> decl -> decl

  (* `withScope sc d` returns `d` with scope replaced by `sc`. *)
  val withScope : scope -> decl -> decl

  (* `withAppinfo a d` returns `d` with `APPINFO` replaced by `a`. *)
  val withAppinfo : string option -> decl -> decl

  (* `delimOf (syn, role)` returns the concrete delimiter string for `role`.

     Example: `SgmlDecl.delimOf (SgmlDecl.syntaxOf SgmlDecl.reference, SgmlDecl.STAGO) = SOME "<"` *)
  val delimOf : syntax * delim_role -> string option

  (* `foldGeneralName syn s` applies `NAMECASE GENERAL` folding to `s`.

     Example: `SgmlDecl.foldGeneralName (SgmlDecl.syntaxOf SgmlDecl.reference) "div" = "DIV"` *)
  val foldGeneralName : syntax -> string -> string

  (* `foldEntityName syn s` applies `NAMECASE ENTITY` folding to `s`.

     Example: `SgmlDecl.foldEntityName (SgmlDecl.syntaxOf SgmlDecl.reference) "eacute" = "eacute"` *)
  val foldEntityName : syntax -> string -> string

  (* `isNameStart (syn, cp)` tests whether code point `cp` is a name start char.

     Example: `SgmlDecl.isNameStart (SgmlDecl.syntaxOf SgmlDecl.reference, Char.ord #"a")` *)
  val isNameStart : syntax * int -> bool

  (* `isNameChar (syn, cp)` tests whether code point `cp` is a name char.

     Example: `SgmlDecl.isNameChar (SgmlDecl.syntaxOf SgmlDecl.reference, Char.ord #"-")` *)
  val isNameChar : syntax * int -> bool
end
