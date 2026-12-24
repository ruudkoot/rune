(* Structured diagnostic error taxonomy, source spans, and caret-underlined
   formatting shared across `lib/units` and all sibling bridge libraries.

   Implements: UNIT_ERROR *)
structure UnitError :> UNIT_ERROR =
struct
  datatype code =
      DimensionMismatch
    | KindMismatch
    | AffineScaleError
    | LogScaleError
    | UnknownUnit
    | ParseError
    | CyclicDefinition
    | NonExactConversion
    | SingularSystem
    | Overflow
    | LimitExceeded
    | InvalidArgument

  type detail = {
    code : code,
    message : string,
    span : SourcePos.span option,
    context : string option
  }

  exception Error of detail

  fun codeToString c =
    case c of
      DimensionMismatch => "DimensionMismatch"
    | KindMismatch => "KindMismatch"
    | AffineScaleError => "AffineScaleError"
    | LogScaleError => "LogScaleError"
    | UnknownUnit => "UnknownUnit"
    | ParseError => "ParseError"
    | CyclicDefinition => "CyclicDefinition"
    | NonExactConversion => "NonExactConversion"
    | SingularSystem => "SingularSystem"
    | Overflow => "Overflow"
    | LimitExceeded => "LimitExceeded"
    | InvalidArgument => "InvalidArgument"

  fun make {code, message, span, context} =
    {code = code, message = message, span = span, context = context}

  fun fail (code, message) =
    raise Error {
      code = code,
      message = message,
      span = NONE,
      context = NONE
    }

  fun failAt (code, span, message) =
    raise Error {
      code = code,
      message = message,
      span = SOME span,
      context = NONE
    }

  fun toSourceDiagnostic d =
    {
      category = #code d,
      code = codeToString (#code d),
      message = #message d,
      span = Option.getOpt (#span d, SourcePos.emptySpan),
      context = #context d
    }

  fun format d =
    case #span d of
      SOME _ => SourcePos.formatDiagnostic codeToString (toSourceDiagnostic d)
    | NONE =>
        let
          val base = "[" ^ codeToString (#code d) ^ "] " ^ #message d
        in
          case #context d of
            NONE => base
          | SOME ctx => base ^ " (" ^ ctx ^ ")"
        end

  fun formatWithSource (src, d) =
    case #span d of
      SOME _ => SourcePos.formatDiagnosticWithSource codeToString (src, toSourceDiagnostic d)
    | NONE => format d
end
