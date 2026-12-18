(* Standalone W3C XML Schema 1.0 / 1.1 Part 2 built-in datatype validation,
   constraining facet parameters, exact value-space equality, and ID-type
   classification over `XsdSimple` and `XdmAtomic`.

   Implements the concrete built-in atomic XSD datatypes plus the three
   built-in list types (`NMTOKENS`, `IDREFS`, `ENTITIES`), following the
   OASIS Guidelines for Using W3C XML Schema Datatypes with RELAX NG
   (conjunctive `pattern` parameters, per-type facet applicability, and
   rejecting `whiteSpace`/`enumeration` parameters).

   Area: XML and Web *)
signature XSD_DATATYPES =
sig
  (* The W3C XML Schema Part 2 datatype library URI
     (`"http://www.w3.org/2001/XMLSchema-datatypes"`).

     Example: `datatypesUri = "http://www.w3.org/2001/XMLSchema-datatypes"` *)
  val datatypesUri : string

  (* DTD-Compatibility ID classification for an XSD Part 2 datatype. *)
  datatype id_kind =
      IdNone
    | IdType
    | IdRefType
    | IdRefsType

  (* Evaluation context for context-sensitive XSD types (`QName`, `NOTATION`,
     `ENTITY`, `ENTITIES`). *)
  type datatype_context = {
    namespaces : (string option * string) list,
    unparsedEntities : string list,
    notations : string list
  }

  (* Empty datatype context with no namespaces, entities, or notations.

     Example: `null (#namespaces emptyContext) andalso null (#unparsedEntities emptyContext)` *)
  val emptyContext : datatype_context

  (* `isKnownType name` is `true` iff `name` is a concrete built-in XSD
     Part 2 datatype.

     Accepts all built-in atomic types plus `NMTOKENS`, `IDREFS`, and
     `ENTITIES`, excluding `anySimpleType`, `anyAtomicType`, and
     `untypedAtomic`.

     Example: `isKnownType "integer" andalso isKnownType "NMTOKENS" andalso not (isKnownType "anySimpleType")` *)
  val isKnownType : string -> bool

  (* `idKindOf name` returns `IdType` for `"ID"`, `IdRefType` for `"IDREF"`,
     `IdRefsType` for `"IDREFS"`, and `IdNone` otherwise.

     Example: `idKindOf "ID" = IdType andalso idKindOf "IDREFS" = IdRefsType andalso idKindOf "string" = IdNone` *)
  val idKindOf : string -> id_kind

  (* `isContextDependent name` is `true` for `"QName"`, `"NOTATION"`,
     `"ENTITY"`, and `"ENTITIES"`.

     Example: `isContextDependent "QName" andalso isContextDependent "ENTITY" andalso not (isContextDependent "integer")` *)
  val isContextDependent : string -> bool

  (* `checkParams {xsd1_0, typeName, params}` validates constraining facet
     parameters for `typeName`.

     Follows W3C XML Schema Part 2 and the OASIS RELAX NG XSD Guidelines.

     Example: `case checkParams {xsd1_0 = true, typeName = "integer", params = [("minInclusive", "0"), ("maxInclusive", "100")]} of Xsd.Ok () => true | Xsd.Err _ => false` *)
  val checkParams : {
    xsd1_0 : bool,
    typeName : string,
    params : (string * string) list
  } -> (unit, string) Xsd.result

  (* `validate {xsd1_0, typeName, params, context} lexical` checks whether
     `lexical` is valid for `typeName` restricted by `params` under `context`.

     Example: `case validate {xsd1_0 = true, typeName = "int", params = [("minInclusive", "1")], context = emptyContext} "42" of Xsd.Ok () => true | Xsd.Err _ => false` *)
  val validate : {
    xsd1_0 : bool,
    typeName : string,
    params : (string * string) list,
    context : datatype_context
  } -> string -> (unit, string) Xsd.result

  (* `valueEqual {xsd1_0, typeName, context1, value1, context2, value2}` tests
     exact W3C XSD Part 2 value-space equality between `value1` and `value2`.

     `decimal "1.0"` equals `"01.00"`, `QName` resolves prefixes via each
     context, and `float`/`double` equate `NaN` with `NaN` and `-0.0` with `0.0`.

     Example: `valueEqual {xsd1_0 = true, typeName = "decimal", context1 = emptyContext, value1 = "1.0", context2 = emptyContext, value2 = "01.00"}` *)
  val valueEqual : {
    xsd1_0 : bool,
    typeName : string,
    context1 : datatype_context,
    value1 : string,
    context2 : datatype_context,
    value2 : string
  } -> bool
end
