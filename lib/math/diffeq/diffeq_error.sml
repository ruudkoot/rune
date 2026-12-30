(* Structured diagnostic error codes and uniform exception for `lib/math/diffeq`.

   Implements: DIFFEQ_ERROR *)
structure DiffEqError :> DIFFEQ_ERROR =
struct
  datatype error_code =
      InvalidConfig
    | InvalidInput
    | DimensionMismatch
    | SingularJacobian
    | InconsistentInitial
    | StepUnderflow
    | ConvergenceFailure
    | LimitExceeded
    | NonFiniteInput

  type info = {code : error_code, message : string}

  exception Error of info

  fun codeToString code =
    case code of
      InvalidConfig => "InvalidConfig"
    | InvalidInput => "InvalidInput"
    | DimensionMismatch => "DimensionMismatch"
    | SingularJacobian => "SingularJacobian"
    | InconsistentInitial => "InconsistentInitial"
    | StepUnderflow => "StepUnderflow"
    | ConvergenceFailure => "ConvergenceFailure"
    | LimitExceeded => "LimitExceeded"
    | NonFiniteInput => "NonFiniteInput"

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code : error_code, message : string) : 'a =
    raise Error {code = code, message = message}
end
