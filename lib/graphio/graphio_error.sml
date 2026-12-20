(* Structured error codes, positions, and exceptions for `lib/graphio`.

   Implements: GRAPH_IO_ERROR *)
structure GraphIoError :> GRAPH_IO_ERROR =
struct
  datatype error_code =
      SyntaxError
    | ValidationError
    | LimitExceeded
    | UnsupportedFeature
    | IoError

  type error_info = {
    code : error_code,
    format : string,
    message : string,
    pos : SourcePos.pos option
  }

  exception GraphIoError of error_info

  fun codeToString SyntaxError = "SyntaxError"
    | codeToString ValidationError = "ValidationError"
    | codeToString LimitExceeded = "LimitExceeded"
    | codeToString UnsupportedFeature = "UnsupportedFeature"
    | codeToString IoError = "IoError"

  fun formatError {code, format, message, pos} =
    let
      val prefix =
        case pos of
          NONE => "[" ^ format ^ "/" ^ codeToString code ^ "] "
        | SOME p =>
            SourcePos.formatPos p ^ ": [" ^ format ^ "/" ^ codeToString code ^ "] "
    in
      prefix ^ message
    end

  fun fail (code, format, msg) =
    raise GraphIoError {code = code, format = format, message = msg, pos = NONE}

  fun failAt (code, format, msg, p) =
    raise GraphIoError {code = code, format = format, message = msg, pos = SOME p}
end
