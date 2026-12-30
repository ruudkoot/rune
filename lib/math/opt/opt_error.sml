(* Structured diagnostic error codes and uniform exception for `lib/math/opt`.

   Implements: OPT_ERROR *)
structure OptError :> OPT_ERROR =
struct
  datatype error_code =
      InvalidConfig
    | InvalidModel
    | ShapeMismatch
    | NonFiniteInput
    | NonConvexProblem
    | SingularKkt
    | UnsupportedProblemClass
    | CodecError
    | LimitExceeded

  type info = {code : error_code, message : string}

  exception Error of info

  fun codeToString code =
    case code of
      InvalidConfig => "InvalidConfig"
    | InvalidModel => "InvalidModel"
    | ShapeMismatch => "ShapeMismatch"
    | NonFiniteInput => "NonFiniteInput"
    | NonConvexProblem => "NonConvexProblem"
    | SingularKkt => "SingularKkt"
    | UnsupportedProblemClass => "UnsupportedProblemClass"
    | CodecError => "CodecError"
    | LimitExceeded => "LimitExceeded"

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code : error_code, message : string) : 'a =
    raise Error {code = code, message = message}
end
