(* Structured diagnostic error codes and uniform exception for `lib/math/pde`.

   Implements: PDE_ERROR *)
structure PdeError :> PDE_ERROR =
struct
  datatype error_code =
      InvalidConfig
    | InvalidDomain
    | InvalidBoundary
    | CflViolation
    | SingularSystem
    | ConvergenceFailure
    | LimitExceeded
    | NonFiniteInput

  type info = {code : error_code, message : string}

  exception Error of info

  fun codeToString code =
    case code of
      InvalidConfig => "InvalidConfig"
    | InvalidDomain => "InvalidDomain"
    | InvalidBoundary => "InvalidBoundary"
    | CflViolation => "CflViolation"
    | SingularSystem => "SingularSystem"
    | ConvergenceFailure => "ConvergenceFailure"
    | LimitExceeded => "LimitExceeded"
    | NonFiniteInput => "NonFiniteInput"

  fun format {code, message} =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code, msg) =
    raise Error {code = code, message = msg}
end
