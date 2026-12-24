(* Structured diagnostic error categories, spans, and formatting for `lib/mesh`,
   `lib/mesh/io`, and `lib/mesh/draw`. *)

(* Implements: MESH_ERROR *)
structure MeshError :> MESH_ERROR =
struct
  datatype category =
      Syntax
    | Format
    | Topology
    | NonManifold
    | Degenerate
    | InvalidAttribute
    | InvalidIndex
    | Unsupported
    | LimitExceeded
    | Convergence
    | CsgFailure
    | Compression
    | ExternalRef
    | IoError

  type error = {
    category : category,
    code : string,
    message : string,
    span : SourcePos.span option
  }

  exception MeshError of error

  fun categoryToString cat =
    case cat of
      Syntax => "Syntax"
    | Format => "Format"
    | Topology => "Topology"
    | NonManifold => "NonManifold"
    | Degenerate => "Degenerate"
    | InvalidAttribute => "InvalidAttribute"
    | InvalidIndex => "InvalidIndex"
    | Unsupported => "Unsupported"
    | LimitExceeded => "LimitExceeded"
    | Convergence => "Convergence"
    | CsgFailure => "CsgFailure"
    | Compression => "Compression"
    | ExternalRef => "ExternalRef"
    | IoError => "IoError"

  fun toDiag ({category, code, message, span} : error, sp : SourcePos.span) : category SourcePos.diagnostic =
    {
      category = category,
      code = code,
      message = message,
      span = sp,
      context = NONE
    }

  fun formatError (err as {category, code, message, span} : error) : string =
    case span of
      NONE => "[" ^ categoryToString category ^ "/" ^ code ^ "] " ^ message
    | SOME sp => SourcePos.formatDiagnostic categoryToString (toDiag (err, sp))

  fun formatErrorWithSource (src : string, err as {span, ...} : error) : string =
    case span of
      NONE => formatError err
    | SOME sp => SourcePos.formatDiagnosticWithSource categoryToString (src, toDiag (err, sp))

  fun fail (cat, code, msg) =
    raise MeshError {category = cat, code = code, message = msg, span = NONE}

  fun failAt (cat, code, sp, msg) =
    raise MeshError {category = cat, code = code, message = msg, span = SOME sp}
end
