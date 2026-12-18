(* RELAX NG pluggable datatype library interface, built-in `""` library
   (`string`, `token`), and W3C XML Schema Part 2 libraries over `XsdDatatypes`.

   Area: XML and Web *)
signature RNG_DATATYPE =
sig
  (* DTD-Compatibility ID classification for a datatype. *)
  datatype id_kind = datatype XsdDatatypes.id_kind

  (* Evaluation context for context-sensitive datatypes (`QName`, `NOTATION`,
     `ENTITY`, `ENTITIES`). *)
  type context = XsdDatatypes.datatype_context

  (* A pluggable RELAX NG datatype library implementation. *)
  type library = {
    uri : string,
    isKnownType : string -> bool,
    idKindOf : string -> id_kind,
    isContextDependent : string -> bool,
    checkParams : {typeName : string, params : (string * string) list} -> (unit, string) Xsd.result,
    validate : {typeName : string, params : (string * string) list, context : context} -> string -> (unit, string) Xsd.result,
    valueEqual : {typeName : string, context1 : context, value1 : string, context2 : context, value2 : string} -> bool
  }

  (* Immutable map from datatype library URI to `library`. *)
  type registry

  (* ISO/IEC 19757-2 built-in datatype library (`uri = ""`: `string` and `token`).

     Example: `#uri builtinLibrary = "" andalso #isKnownType builtinLibrary "token"` *)
  val builtinLibrary : library

  (* W3C XML Schema 1.0 Part 2 datatype library
     (`"http://www.w3.org/2001/XMLSchema-datatypes"`) via `XsdDatatypes`.

     Example: `#uri xsdLibrary = XsdDatatypes.datatypesUri andalso #isKnownType xsdLibrary "integer"` *)
  val xsdLibrary : library

  (* W3C XML Schema 1.1 Part 2 datatype library (allows XSD 1.1 year `0000`
     and `explicitTimezone` facet).

     Example: `#isKnownType xsd11Library "dateTimeStamp"` *)
  val xsd11Library : library

  (* Default registry containing `builtinLibrary` and `xsdLibrary`.

     Example: `isSome (find (defaultRegistry, "")) andalso isSome (find (defaultRegistry, XsdDatatypes.datatypesUri))` *)
  val defaultRegistry : registry

  (* `register (reg, lib)` adds or overrides `lib` in `reg` by `#uri lib`. *)
  val register : registry * library -> registry

  (* `find (reg, uri)` looks up the datatype library registered for `uri`. *)
  val find : registry * string -> library option

  (* `normalizeToken s` collapses XML whitespace (`#x20`, `#x9`, `#xD`, `#xA`)
     per ISO/IEC 19757-2 built-in `token` semantics.

     Example: `normalizeToken "  a\t\n b  " = "a b"` *)
  val normalizeToken : string -> string
end
