(* Full ISO 8879 DTD & LPD representation: element content models (including
   AND `&`, inclusions `+(...)`, exclusions `-(...)`, RANK, DATATAG), all 15
   attribute types & 6 defaults (`#CURRENT`, `#CONREF`, `DATA`, `#NOTATION`),
   all entity kinds, notations, SHORTREF/USEMAP, and LINKTYPEs.

   Area: XML and Web *)
signature SGML_DTD =
sig
  (* All 15 ISO 8879 attribute declared values plus TC2 `DATA notation`. *)
  datatype attr_type =
      CData
    | Entity
    | Entities
    | Id
    | IdRef
    | IdRefs
    | Name
    | Names
    | Nmtoken
    | Nmtokens
    | Number
    | Numbers
    | Nutoken
    | Nutokens
    | NotationAttr of string list
    | NameTokenGroup of string list
    | DataNotation of string

  (* All 6 ISO 8879 attribute default-value specifications. *)
  datatype default_decl =
      Required
    | Implied
    | Current
    | ConRef
    | Default of string
    | Fixed of string

  (* A single attribute definition inside `<!ATTLIST ...>`. *)
  type attr_decl = {
    name : string,
    attrType : attr_type,
    default : default_decl
  }

  (* Start-tag or end-tag omission minimization flag (`-` vs `O`). *)
  datatype tag_min = RequiredTag | OmissibleTag

  (* A content-model particle, including SGML `&` (`AndCp`) and `DATATAG`. *)
  datatype content_particle =
      PcDataCp
    | NameCp of string
    | DataTagCp of {gi : string, templates : string list}
    | SeqCp of content_particle list
    | ChoiceCp of content_particle list
    | AndCp of content_particle list
    | OptCp of content_particle
    | StarCp of content_particle
    | PlusCp of content_particle

  (* Declared content or content model with inclusions & exclusions. *)
  datatype content_spec =
      EmptySpec
    | AnySpec
    | CDataSpec
    | RCDataSpec
    | ModelSpec of {
        model : content_particle,
        inclusions : string list,
        exclusions : string list
      }

  (* An `<!ELEMENT ...>` declaration (including optional `RANK` stem/suffix). *)
  type element_decl = {
    gi : string,
    rankStem : string option,
    rankSuffix : string option,
    startMin : tag_min,
    endMin : tag_min,
    content : content_spec
  }

  (* Kind of an internal general or parameter entity. *)
  datatype internal_entity_kind =
      GeneralText
    | CDataEntity
    | SDataEntity
    | PIEntity
    | StartTagEntity
    | EndTagEntity
    | MSEntity
    | MDEntity

  (* Kind of an external entity. *)
  datatype external_entity_kind =
      ParsedExternal
    | NDataExternal of string
    | CDataExternal of string
    | SDataExternal of string
    | SubdocExternal

  (* External identifier (`PUBLIC` and/or `SYSTEM`). *)
  type external_id = {
    publicId : string option,
    systemId : string option
  }

  (* Replacement value or external reference of an entity declaration. *)
  datatype entity_value =
      InternalEntity of {kind : internal_entity_kind, text : string}
    | ExternalEntity of {
        extId : external_id,
        kind : external_entity_kind,
        dataAttrs : (string * string) list
      }

  (* An `<!ENTITY ...>` declaration (including `#DEFAULT`). *)
  type entity_decl = {
    name : string,
    isParameter : bool,
    isDefault : bool,
    value : entity_value
  }

  (* A `<!NOTATION ...>` declaration together with any `#NOTATION` data attrs. *)
  type notation_decl = {
    name : string,
    publicId : string option,
    systemId : string option,
    dataAttrDecls : attr_decl list
  }

  (* A `<!SHORTREF ...>` delimiter-to-entity mapping table. *)
  type shortref_map = {
    name : string,
    mappings : (string * string) list
  }

  (* Link process kind (`SIMPLE`, `IMPLICIT`, or `EXPLICIT`). *)
  datatype link_kind =
      SimpleLink
    | ImplicitLink of {sourceDoctype : string}
    | ExplicitLink of {sourceDoctype : string, resultDoctype : string}

  (* A `<!LINK ...>` or `<!IDLINK ...>` rule. *)
  type link_rule = {
    sourceGi : string,
    resultGi : string option,
    linkAttrs : (string * string) list,
    postLinkSet : string option
  }

  (* A `<!LINKTYPE ...>` Link Process Definition (LPD). *)
  type linktype_decl = {
    name : string,
    kind : link_kind,
    linkSets : (string * link_rule list) list,
    idLinks : (string * link_rule list) list,
    attlists : (string * attr_decl list) list
  }

  (* Opaque compiled DTD holding Glushkov+AND DFAs, OMITTAG tables, entities,
     notations, shortref maps, and LPDs. *)
  type dtd

  (* The empty DTD containing no declarations.

     Example: `null (SgmlDtd.elements SgmlDtd.empty)` *)
  val empty : dtd

  (* `parseDtd cfg text` parses and compiles a standalone DTD subset from `text`.

     Example: `isSome (SgmlDtd.lookupElement (SgmlDtd.parseDtd SgmlConfig.default "<!ELEMENT p - O (#PCDATA)>", "P"))` *)
  val parseDtd : SgmlConfig.config -> string -> dtd

  (* `doctypeName d` returns the declared document type name, if any. *)
  val doctypeName : dtd -> string option

  (* `elements d` lists every element declaration in `d`, ordered by GI. *)
  val elements : dtd -> element_decl list

  (* `lookupElement (d, gi)` looks up element declaration `gi` in `d`. *)
  val lookupElement : dtd * string -> element_decl option

  (* `attlistOf (d, gi)` returns the merged attribute declarations for `gi`
     (including `#ALL` and `#IMPLICIT` defaults where applicable). *)
  val attlistOf : dtd * string -> attr_decl list

  (* `generalEntities d` lists all general entities declared in `d`. *)
  val generalEntities : dtd -> entity_decl list

  (* `parameterEntities d` lists all parameter entities declared in `d`. *)
  val parameterEntities : dtd -> entity_decl list

  (* `defaultEntity d` returns the `#DEFAULT` entity declaration, if declared. *)
  val defaultEntity : dtd -> entity_decl option

  (* `notations d` lists all notations declared in `d`. *)
  val notations : dtd -> notation_decl list

  (* `shortrefMaps d` lists all `SHORTREF` maps declared in `d`. *)
  val shortrefMaps : dtd -> shortref_map list

  (* `useMapOf (d, gi)` returns the DTD-bound `USEMAP` name for element `gi`. *)
  val useMapOf : dtd * string -> string option

  (* `linktypes d` lists all `LINKTYPE` LPDs compiled with `d`. *)
  val linktypes : dtd -> linktype_decl list

  (* `capacityTotals d` returns ISO 8879 Clause 13.2 capacity point totals. *)
  val capacityTotals : dtd -> (string * int) list
end
