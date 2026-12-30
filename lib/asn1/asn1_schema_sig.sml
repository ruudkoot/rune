(* Full ITU-T X.680-X.683 ASN.1 module parser, compiler, and validator.

   Provides multi-module linking, tag-environment resolution, subtype
   constraint evaluation, value validation, and `lib/pretty` `.asn` printing.

   Area: Data formats *)
signature ASN1_SCHEMA =
sig
  (* Module-level default tagging mode (`EXPLICIT TAGS` is the X.680 default). *)
  datatype default_tags =
      ExplicitTags
    | ImplicitTags
    | AutomaticTags

  (* Integer or value endpoint in a subtype range constraint. *)
  datatype endpoint =
      EpMin
    | EpMax
    | EpValue of Asn1.value

  (* Subtype constraint AST (ITU-T X.680 sections 49-51 and X.682). *)
  datatype constraint =
      CSingleValue of Asn1.value
    | CValueRange of {low : endpoint, lowOpen : bool, high : endpoint, highOpen : bool}
    | CSize of constraint
    | CFrom of constraint
    | CContainedSubtype of string
    | CPattern of string
    | CInnerType of (string * component_presence * constraint option) list
    | CTable of {objectSet : string, relation : string list}
    | CUnion of constraint list
    | CIntersection of constraint list
    | CExcept of constraint * constraint
    | CExtensible of {root : constraint, extension : constraint option}

  (* Component presence specification inside `WITH COMPONENTS`. *)
  and component_presence = Present | Absent | OptionalPresence

  (* Named integer, enumerated, or bit-string item. *)
  type named_num = {name : string, value : IntInf.int}

  (* Component specification parameterized by its type AST. *)
  type 't component_data = {
    name : string,
    typ : 't,
    optional : bool,
    defaultVal : Asn1.value option,
    extensionGroup : int option
  }

  (* Choice alternative parameterized by its type AST. *)
  type 't choice_alt_data = {
    name : string,
    typ : 't,
    extensionGroup : int option
  }

  (* Full ITU-T X.680-X.683 type expression AST. *)
  datatype asn_type =
      TBoolean
    | TInteger of {named : named_num list}
    | TEnumerated of {root : named_num list, extensible : bool, extensions : named_num list}
    | TBitString of {named : named_num list}
    | TOctetString
    | TNull
    | TOid
    | TRelOid
    | TReal
    | TString of Asn1Tag.tag
    | TUtcTime
    | TGeneralizedTime
    | TTime
    | TDate
    | TTimeOfDay
    | TDateTime
    | TDuration
    | TAny of {definedBy : string option}
    | TOpenType of {className : string, fieldName : string}
    | TSequence of {components : asn_type component_data list, extensible : bool}
    | TSet of {components : asn_type component_data list, extensible : bool}
    | TSequenceOf of {elemName : string option, elemType : asn_type}
    | TSetOf of {elemName : string option, elemType : asn_type}
    | TChoice of {alternatives : asn_type choice_alt_data list, extensible : bool}
    | TTagged of {tagClass : Asn1Tag.tag_class, number : IntInf.int, mode : Asn1Tag.tag_mode option, inner : asn_type}
    | TConstrained of {base : asn_type, constraints : constraint list}
    | TRef of {moduleName : string option, typeName : string, actualParams : asn_type list}
    | TSelection of {fieldName : string, choiceType : asn_type}

  (* A `SEQUENCE` or `SET` component specification. *)
  type component = asn_type component_data

  (* A `CHOICE` alternative specification. *)
  type choice_alt = asn_type choice_alt_data

  (* Information Object Class field specification (ITU-T X.681). *)
  datatype class_field =
      TypeField of {name : string, optional : bool, defaultType : asn_type option}
    | FixedTypeValueField of {name : string, typ : asn_type, unique : bool, optional : bool}
    | VariableTypeValueField of {name : string, typeField : string, optional : bool}
    | ObjectSetField of {name : string, className : string, optional : bool}

  (* Top-level module assignment. *)
  datatype assignment =
      TypeAssign of {name : string, params : string list, typ : asn_type, span : Asn1Pos.span}
    | ValueAssign of {name : string, typ : asn_type, value : Asn1.value, span : Asn1Pos.span}
    | ClassAssign of {name : string, fields : class_field list, span : Asn1Pos.span}
    | ObjectAssign of {name : string, className : string, bindings : (string * object_entry) list, span : Asn1Pos.span}
    | ObjectSetAssign of {name : string, className : string, objects : string list, extensible : bool, span : Asn1Pos.span}

  (* Information object field binding (type or value entry). *)
  and object_entry =
      ObjType of asn_type
    | ObjValue of Asn1.value

  (* Import clause `SYMBOLS FROM ModuleName [oid]`. *)
  type import_group = {
    symbols : string list,
    fromModule : string,
    fromOid : Asn1Oid.oid option
  }

  (* Parsed ASN.1 module AST. *)
  type module_ast = {
    name : string,
    oid : Asn1Oid.oid option,
    defaultTags : default_tags,
    extensibilityImplied : bool,
    exports : string list option,
    imports : import_group list,
    assignments : assignment list,
    span : Asn1Pos.span
  }

  (* Compiled, linked, tag-resolved, constraint-normalized schema environment. *)
  type schema

  (* Effective PER/OER numeric or size constraint bounds computed by the compiler. *)
  type effective_bounds = {
    lower : IntInf.int option,
    upper : IntInf.int option,
    extensible : bool
  }

  (* `parseModules cfg text` parses one or more `.asn` modules from `text`.

     Raises: `Asn1Pos.Asn1Error` (`Lexical`, `Schema`, or `Limit`). *)
  val parseModules : Asn1Config.config -> string -> module_ast list

  (* `parseFile cfg path` reads and parses a `.asn`/`.asn1` source file. *)
  val parseFile : Asn1Config.config -> string -> module_ast list

  (* `compile cfg modules` links and compiles `modules` into a tag-resolved schema.

     Expands `IMPORTS`/`EXPORTS`, `COMPONENTS OF`, and X.683 parameterized
     instantiations, applies `EXPLICIT`/`IMPLICIT`/`AUTOMATIC TAGS` (enforcing
     X.680 section 31.2.7 on `CHOICE`/open types), resolves X.681 object sets,
     and detects cyclic type aliases.

     Raises: `Asn1Pos.Asn1Error` (`Schema` or `Limit`) on unresolved symbols or cycles. *)
  val compile : Asn1Config.config -> module_ast list -> schema

  (* `compileString cfg text` parses and compiles one or more modules in one step.

     Example: `Asn1Schema.moduleNames (Asn1Schema.compileString Asn1Config.der "M DEFINITIONS ::= BEGIN A ::= INTEGER END") = ["M"]` *)
  val compileString : Asn1Config.config -> string -> schema

  (* `compileFiles cfg paths` parses and links multiple `.asn` files together. *)
  val compileFiles : Asn1Config.config -> string list -> schema

  (* `moduleNames s` returns all compiled module names in `s`. *)
  val moduleNames : schema -> string list

  (* `typeNames (s, modName)` returns all type assignment names in `modName`. *)
  val typeNames : schema * string -> string list

  (* `lookupType (s, name)` resolves `"TypeName"` or `"ModuleName.TypeName"`. *)
  val lookupType : schema * string -> asn_type option

  (* `lookupValue (s, name)` resolves a compiled value assignment. *)
  val lookupValue : schema * string -> Asn1.value option

  (* `resolveOpenType (s, objectSetName, keyVal)` resolves an X.681 open type in
     `objectSetName` matching `UNIQUE` key `keyVal`, or `NONE`. *)
  val resolveOpenType : schema * string * Asn1.value -> asn_type option

  (* `effectiveBounds (s, typ)` computes effective PER/OER integer or `SIZE` bounds. *)
  val effectiveBounds : schema * asn_type -> effective_bounds

  (* `validate {schema, typeName, value}` checks `value` against `typeName`.

     Returns diagnostic errors for any type or subtype constraint violation
     (the empty list indicates a valid value). *)
  val validate : {schema : schema, typeName : string, value : Asn1.value} -> Asn1Pos.error list

  (* `moduleToDoc emit m` renders `m` as a syntax-annotated `Asn1.role Pretty.doc`. *)
  val moduleToDoc : Asn1Config.emit_config -> module_ast -> Asn1.role Pretty.doc

  (* `formatModule emit m` renders `m` back to formatted `.asn` source text. *)
  val formatModule : Asn1Config.emit_config -> module_ast -> string
end
