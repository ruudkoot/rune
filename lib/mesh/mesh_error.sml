(* Structured diagnostic error categories and formatting for `lib/mesh`,
   `lib/mesh/csg`, `lib/mesh/geom`, `lib/mesh/io`, and `lib/mesh/draw`. *)

(* Implements: MESH_ERROR *)
structure MeshError :> MESH_ERROR =
struct
  datatype category =
      Syntax
    | Format
    | Topology
    | NonManifold
    | Degenerate
    | InvalidAttribute
    | InvalidIndex
    | Unsupported
    | LimitExceeded
    | Convergence
    | CsgFailure
    | Compression
    | ExternalRef
    | IoError

  type error = {
    category : category,
    code : string,
    message : string
  }

  exception MeshError of error
  exception Error = MeshError

  fun categoryToString cat =
    case cat of
      Syntax => "Syntax"
    | Format => "Format"
    | Topology => "Topology"
    | NonManifold => "NonManifold"
    | Degenerate => "Degenerate"
    | InvalidAttribute => "InvalidAttribute"
    | InvalidIndex => "InvalidIndex"
    | Unsupported => "Unsupported"
    | LimitExceeded => "LimitExceeded"
    | Convergence => "Convergence"
    | CsgFailure => "CsgFailure"
    | Compression => "Compression"
    | ExternalRef => "ExternalRef"
    | IoError => "IoError"

  fun formatError ({category, code, message} : error) : string =
    "[" ^ categoryToString category ^ "/" ^ code ^ "] " ^ message

  fun fail (cat, code, msg) =
    raise MeshError {category = cat, code = code, message = msg}
end
