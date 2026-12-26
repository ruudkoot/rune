(* Structured error codes and exceptions for lib/gis (docs/plans/lib/gis.md, M3).

   Implements: GIS_ERROR *)
structure GisError :> GIS_ERROR =
struct
  datatype error_code =
      InvalidGeometry
    | InvalidWkt
    | InvalidWkb
    | InvalidCrs
    | ProjectionDomain
    | DatumUnsupported
    | InvalidGridCell
    | TopologyError
    | LimitExceeded
    | FormatError
    | InvalidConfig
    | InvalidInput

  type error = {
    code : error_code,
    message : string,
    detail : string option
  }

  exception GisError of error

  fun codeName c =
    case c of
      InvalidGeometry => "InvalidGeometry"
    | InvalidWkt => "InvalidWkt"
    | InvalidWkb => "InvalidWkb"
    | InvalidCrs => "InvalidCrs"
    | ProjectionDomain => "ProjectionDomain"
    | DatumUnsupported => "DatumUnsupported"
    | InvalidGridCell => "InvalidGridCell"
    | TopologyError => "TopologyError"
    | LimitExceeded => "LimitExceeded"
    | FormatError => "FormatError"
    | InvalidConfig => "InvalidConfig"
    | InvalidInput => "InvalidInput"

  fun toString ({code, message, detail} : error) : string =
    case detail of
      NONE => codeName code ^ ": " ^ message
    | SOME d => codeName code ^ ": " ^ message ^ " (" ^ d ^ ")"

  fun exnToString (GisError err) = toString err
    | exnToString ex = General.exnMessage ex

  fun fail (code, message) =
    raise GisError {code = code, message = message, detail = NONE}

  fun failDetail (code, message, det) =
    raise GisError {code = code, message = message, detail = SOME det}
end
