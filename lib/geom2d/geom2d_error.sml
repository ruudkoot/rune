(* Structured diagnostic error codes and formatting for `lib/geom2d`.

   Implements: GEOM2D_ERROR *)
structure Geom2dError :> GEOM2D_ERROR =
struct
  datatype error_code =
      InvalidInput
    | DegenerateGeometry
    | NonSimplePolygon
    | NonFiniteInput
    | ConvergenceFailure
    | LimitExceeded
    | UnsupportedOperation

  type info = {code : error_code, message : string}

  exception Error of info

  fun codeToString (c : error_code) : string =
    case c of
      InvalidInput => "InvalidInput"
    | DegenerateGeometry => "DegenerateGeometry"
    | NonSimplePolygon => "NonSimplePolygon"
    | NonFiniteInput => "NonFiniteInput"
    | ConvergenceFailure => "ConvergenceFailure"
    | LimitExceeded => "LimitExceeded"
    | UnsupportedOperation => "UnsupportedOperation"

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code : error_code, message : string) : 'a =
    raise Error {code = code, message = message}
end
