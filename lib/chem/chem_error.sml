(* Structured chemistry error categories and `SourcePos` diagnostic helpers.

   Implements: CHEM_ERROR *)
structure ChemError :> CHEM_ERROR =
struct
  datatype category =
      Syntax
    | Valence
    | Aromaticity
    | Stereo
    | Format
    | LimitExceeded
    | Convergence
    | Symmetry
    | Reaction
    | Unsupported

  exception Error of category SourcePos.diagnostic

  fun categoryToString (cat : category) : string =
    case cat of
      Syntax => "Syntax"
    | Valence => "Valence"
    | Aromaticity => "Aromaticity"
    | Stereo => "Stereo"
    | Format => "Format"
    | LimitExceeded => "LimitExceeded"
    | Convergence => "Convergence"
    | Symmetry => "Symmetry"
    | Reaction => "Reaction"
    | Unsupported => "Unsupported"

  fun fail (cat : category, code : string, message : string) : 'a =
    raise Error {
      category = cat,
      code = code,
      message = message,
      span = SourcePos.emptySpan,
      context = NONE
    }

  fun failAt (cat : category, code : string, span : SourcePos.span, message : string) : 'a =
    raise Error {
      category = cat,
      code = code,
      message = message,
      span = span,
      context = NONE
    }

  fun toString (diag : category SourcePos.diagnostic) : string =
    SourcePos.formatDiagnostic categoryToString diag
end
