(* Structured diagnostic error codes and uniform exception for `lib/math/routing`.

   Implements: ROUTING_ERROR *)
structure RoutingError :> ROUTING_ERROR =
struct
  datatype error_code =
      InvalidConfig
    | InvalidModel
    | InvalidNode
    | InvalidVehicle
    | InvalidDimension
    | InvalidRoute
    | CodecError
    | LimitExceeded

  type info = {code : error_code, message : string}

  exception Error of info

  fun codeToString code =
    case code of
      InvalidConfig => "InvalidConfig"
    | InvalidModel => "InvalidModel"
    | InvalidNode => "InvalidNode"
    | InvalidVehicle => "InvalidVehicle"
    | InvalidDimension => "InvalidDimension"
    | InvalidRoute => "InvalidRoute"
    | CodecError => "CodecError"
    | LimitExceeded => "LimitExceeded"

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code : error_code, message : string) : 'a =
    raise Error {code = code, message = message}
end
