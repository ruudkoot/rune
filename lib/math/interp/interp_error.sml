(* Structured diagnostic error codes and uniform exception for `lib/math/interp`.

   Implements: INTERP_ERROR *)
structure InterpError :> INTERP_ERROR =
struct
  datatype error_code =
      InvalidConfig
    | InvalidInput
    | UnsortedNodes
    | DuplicateNodes
    | InsufficientData
    | SingularSystem
    | ConvergenceFailure
    | LimitExceeded
    | NonFiniteInput

  type info = {code : error_code, message : string}

  exception Error of info

  fun codeToString code =
    case code of
      InvalidConfig => "InvalidConfig"
    | InvalidInput => "InvalidInput"
    | UnsortedNodes => "UnsortedNodes"
    | DuplicateNodes => "DuplicateNodes"
    | InsufficientData => "InsufficientData"
    | SingularSystem => "SingularSystem"
    | ConvergenceFailure => "ConvergenceFailure"
    | LimitExceeded => "LimitExceeded"
    | NonFiniteInput => "NonFiniteInput"

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code : error_code, message : string) : 'a =
    raise Error {code = code, message = message}
end
