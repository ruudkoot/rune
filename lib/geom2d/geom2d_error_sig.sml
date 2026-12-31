(* Structured diagnostic error codes and formatting for `lib/geom2d` (including
   2D FEM mesh generation and CDT refinement for NAG `D06`).

   Replaces raw Basis `Domain` raises in `Geom2dMesh` with Rune's canonical
   `<Lib>Error.Error` convention.

   Area: Graphics

   Equivalents: `MeshError`; CGAL exception hierarchy. *)
signature GEOM2D_ERROR =
sig
  (* Diagnostic error classification for 2D computational geometry and planar meshing. *)
  datatype error_code =
      InvalidInput         (* Malformed parameter, empty point set, or invalid quality threshold. *)
    | DegenerateGeometry   (* Coincident vertices, zero-length boundary edge, or zero-area triangle. *)
    | NonSimplePolygon     (* Self-intersecting boundary or intersecting constrained segments. *)
    | NonFiniteInput       (* Coordinate or metric value is `NaN` or infinite. *)
    | ConvergenceFailure   (* Iterative Ruppert/Chew refinement, smoothing, or VPSC solver did not converge. *)
    | LimitExceeded        (* Pre-allocation vertex, triangle, or iteration cap exceeded. *)
    | UnsupportedOperation (* Unsupported planar meshing or geometry option. *)

  (* Structured diagnostic payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Canonical exception raised across `lib/geom2d`. *)
  exception Error of info

  (* `codeToString code` returns a canonical short ASCII label for `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
