(* XML source positions and structured errors (docs/plans/lib/xml.md, M4). *)

(* Implements: XML_POS *)
structure XmlPos :> XML_POS =
struct
  type pos = {byteOffset : IntInf.int, line : int, column : int}
  type span = {source : string option, startPos : pos, endPos : pos}

  datatype error_category =
      Lexical
    | WellFormedness
    | Namespace
    | Validity
    | Encoding
    | Normalization
    | Limit
    | ExternalEntity
    | Serialization

  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    entityStack : string list
  }

  exception XmlError of error

  val start : pos = {byteOffset = IntInf.fromInt 0, line = 1, column = 1}

  fun formatPos ({line, column, ...} : pos) =
    Int.toString line ^ ":" ^ Int.toString column

  fun categoryName c =
    case c of
      Lexical => "Lexical"
    | WellFormedness => "WellFormedness"
    | Namespace => "Namespace"
    | Validity => "Validity"
    | Encoding => "Encoding"
    | Normalization => "Normalization"
    | Limit => "Limit"
    | ExternalEntity => "ExternalEntity"
    | Serialization => "Serialization"

  fun formatError ({category, code, message, span, entityStack} : error) =
    let
      val src = case #source span of SOME s => s ^ ":" | NONE => ""
      val stackStr =
        case entityStack of
          [] => ""
        | xs => " (in entity " ^ String.concatWith " -> " xs ^ ")"
    in
      src ^ formatPos (#startPos span) ^ ": [" ^ categoryName category ^ "/" ^ code ^ "] " ^ message ^ stackStr
    end
end
