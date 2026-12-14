(* RELAX NG pluggable datatype library registry, built-in "" library (string,
   token), and W3C XML Schema Part 2 integration via XsdDatatypes
   (docs/plans/lib/relaxng.md, M2).

   Implements: RNG_DATATYPE *)
structure RngDatatype :> RNG_DATATYPE =
struct
  datatype id_kind = datatype XsdDatatypes.id_kind
  type context = XsdDatatypes.datatype_context

  type library = {
    uri : string,
    isKnownType : string -> bool,
    idKindOf : string -> id_kind,
    isContextDependent : string -> bool,
    checkParams : {typeName : string, params : (string * string) list} -> (unit, string) Xsd.result,
    validate : {typeName : string, params : (string * string) list, context : context} -> string -> (unit, string) Xsd.result,
    valueEqual : {typeName : string, context1 : context, value1 : string, context2 : context, value2 : string} -> bool
  }

  type registry = library StringMap.map

  fun isXmlSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun normalizeToken (s : string) : string =
    let
      val n = size s
      fun loop (i, inSpace, started, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (s, i)
          in
            if isXmlSpace c then loop (i + 1, started, started, acc)
            else if inSpace then loop (i + 1, false, true, c :: #" " :: acc)
            else loop (i + 1, false, true, c :: acc)
          end
    in
      loop (0, false, false, [])
    end

  val builtinLibrary : library = {
    uri = "",
    isKnownType = fn t => t = "string" orelse t = "token",
    idKindOf = fn _ => IdNone,
    isContextDependent = fn _ => false,
    checkParams = fn {typeName, params} =>
      if typeName <> "string" andalso typeName <> "token" then
        Xsd.Err ("Unknown built-in RELAX NG datatype '" ^ typeName ^ "'")
      else if null params then Xsd.Ok ()
      else Xsd.Err ("Built-in RELAX NG datatype '" ^ typeName ^ "' accepts no parameters"),
    validate = fn {typeName, params, context = _} => fn _ =>
      if typeName <> "string" andalso typeName <> "token" then
        Xsd.Err ("Unknown built-in RELAX NG datatype '" ^ typeName ^ "'")
      else if not (null params) then
        Xsd.Err ("Built-in RELAX NG datatype '" ^ typeName ^ "' accepts no parameters")
      else Xsd.Ok (),
    valueEqual = fn {typeName, context1 = _, value1, context2 = _, value2} =>
      case typeName of
        "string" => value1 = value2
      | "token" => normalizeToken value1 = normalizeToken value2
      | _ => false
  }

  fun mkXsdLibrary (xsd1_0 : bool) : library = {
    uri = XsdDatatypes.datatypesUri,
    isKnownType = XsdDatatypes.isKnownType,
    idKindOf = XsdDatatypes.idKindOf,
    isContextDependent = XsdDatatypes.isContextDependent,
    checkParams = fn {typeName, params} =>
      XsdDatatypes.checkParams {xsd1_0 = xsd1_0, typeName = typeName, params = params},
    validate = fn {typeName, params, context} =>
      XsdDatatypes.validate {xsd1_0 = xsd1_0, typeName = typeName, params = params, context = context},
    valueEqual = fn {typeName, context1, value1, context2, value2} =>
      XsdDatatypes.valueEqual {
        xsd1_0 = xsd1_0,
        typeName = typeName,
        context1 = context1,
        value1 = value1,
        context2 = context2,
        value2 = value2
      }
  }

  val xsdLibrary : library = mkXsdLibrary true
  val xsd11Library : library = mkXsdLibrary false

  fun register (reg : registry, lib : library) : registry =
    StringMap.insert (reg, #uri lib, lib)

  fun find (reg : registry, uri : string) : library option =
    StringMap.find (reg, uri)

  val defaultRegistry : registry =
    register (register (StringMap.empty, builtinLibrary), xsdLibrary)
end
