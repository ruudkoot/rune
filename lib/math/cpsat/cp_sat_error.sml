(* Structured diagnostic error codes and uniform exception for `lib/math/cpsat`.

   Implements: CPSAT_ERROR *)
structure CpSatError :> CPSAT_ERROR =
struct
  datatype error_code =
      InvalidConfig
    | InvalidModel
    | InvalidVar
    | InvalidDomain
    | InvalidConstraint
    | CodecError
    | LimitExceeded

  type info = {code : error_code, message : string}

  exception Error of info

  fun codeToString code =
    case code of
      InvalidConfig => "InvalidConfig"
    | InvalidModel => "InvalidModel"
    | InvalidVar => "InvalidVar"
    | InvalidDomain => "InvalidDomain"
    | InvalidConstraint => "InvalidConstraint"
    | CodecError => "CodecError"
    | LimitExceeded => "LimitExceeded"

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code : error_code, message : string) : 'a =
    raise Error {code = code, message = message}
end
