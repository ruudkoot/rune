(* Structured error codes and uniform exception for `lib/logic/sat`.

   Implements: SAT_ERROR *)
structure SatError :> SAT_ERROR =
struct
  datatype error_code =
      InvalidLiteral
    | InvalidFormula
    | InvalidConfig
    | InvalidProof
    | CodecError
    | LimitExceeded

  type info = {code : error_code, message : string}

  exception Error of info

  fun codeToString code =
    case code of
      InvalidLiteral => "InvalidLiteral"
    | InvalidFormula => "InvalidFormula"
    | InvalidConfig => "InvalidConfig"
    | InvalidProof => "InvalidProof"
    | CodecError => "CodecError"
    | LimitExceeded => "LimitExceeded"

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code : error_code, message : string) : 'a =
    raise Error {code = code, message = message}
end
