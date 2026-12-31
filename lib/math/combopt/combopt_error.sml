(* Structured diagnostic error codes and uniform exception for combinatorial OR.

   Implements: COMBOPT_ERROR *)
structure CombOptError :> COMBOPT_ERROR =
struct
  datatype error_code =
      InvalidConfig
    | InvalidModel
    | InvalidIndex
    | CyclicGraph
    | UnsupportedAlgo
    | CodecError
    | LimitExceeded

  type info = {
    code : error_code,
    message : string
  }

  exception Error of info

  fun codeToString code =
    case code of
      InvalidConfig => "InvalidConfig"
    | InvalidModel => "InvalidModel"
    | InvalidIndex => "InvalidIndex"
    | CyclicGraph => "CyclicGraph"
    | UnsupportedAlgo => "UnsupportedAlgo"
    | CodecError => "CodecError"
    | LimitExceeded => "LimitExceeded"

  fun format {code, message} =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code, msg) =
    raise Error {code = code, message = msg}
end
