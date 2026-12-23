(* Structured error categories and diagnostics for lib/nlp (docs/plans/lib/nlp.md, M3).

   Implements: NLP_ERROR *)
structure NlpError :> NLP_ERROR =
struct
  datatype category =
      Syntax
    | Utf8
    | Format
    | Vocab
    | Regex
    | Affix
    | Model
    | LimitExceeded
    | Convergence
    | Unsupported

  type info = {
    category : category,
    message : string,
    pos : SourcePos.pos option
  }

  exception Error of info

  fun categoryToString cat =
    case cat of
      Syntax => "Syntax"
    | Utf8 => "Utf8"
    | Format => "Format"
    | Vocab => "Vocab"
    | Regex => "Regex"
    | Affix => "Affix"
    | Model => "Model"
    | LimitExceeded => "LimitExceeded"
    | Convergence => "Convergence"
    | Unsupported => "Unsupported"

  fun format ({category, message, pos} : info) : string =
    case pos of
      NONE => categoryToString category ^ ": " ^ message
    | SOME p => SourcePos.formatPos p ^ ": " ^ categoryToString category ^ ": " ^ message

  fun exnToString (Error info) = format info
    | exnToString ex = General.exnMessage ex

  fun fail (category, message) =
    raise Error {category = category, message = message, pos = NONE}

  fun failAt (category, message, p) =
    raise Error {category = category, message = message, pos = SOME p}
end
