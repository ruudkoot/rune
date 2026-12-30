(* Structured diagnostic error categories and formatting for `lib/mesh`,
   `lib/mesh/csg`, `lib/mesh/geom`, `lib/mesh/io`, and `lib/mesh/draw`.

   Normalizes the canonical `Error` exception alias alongside `MeshError` so
   `lib/mesh` matches Rune's `<Lib>Error.Error` convention.

   Area: Graphics *)
signature MESH_ERROR =
sig
  (* ---- Types and exceptions ---- *)

  (* Structured error classification across geometry, topology, CSG, codecs, and rendering. *)
  datatype category =
      Syntax           (* Lexical or grammatical error in a text mesh or scene format. *)
    | Format           (* Structural violation of a binary or container mesh specification. *)
    | Topology         (* Invalid topological invariant such as inconsistent orientation or broken links. *)
    | NonManifold      (* Non-manifold edge, vertex, or face encountered where a manifold surface is required. *)
    | Degenerate       (* Degenerate geometry such as zero-area triangles, NaN/Inf coordinates, or singular transforms. *)
    | InvalidAttribute (* Mismatched attribute channel length, stride, component count, or normalization. *)
    | InvalidIndex     (* Vertex, face, material, node, skin, or buffer index out of range. *)
    | Unsupported      (* Unrecognized format version, extension, compression scheme, or pixel layout. *)
    | LimitExceeded    (* Pre-allocation or recursion budget exceeded under `MeshLimits.limits`. *)
    | Convergence      (* Iterative numerical solver or registration failed to converge. *)
    | CsgFailure       (* CSG arrangement or classification encountered an unrecoverable invalid input. *)
    | Compression      (* Corrupted or unsupported Draco, meshopt, zlib, or ZIP compressed bitstream. *)
    | ExternalRef      (* Blocked, missing, or path-traversing external buffer, MTL, or texture URI. *)
    | IoError          (* Underlying file or stream read/write error. *)

  (* Diagnostic payload carried by `Error` and `MeshError`. *)
  type error = {
    category : category,
    code : string,
    message : string
  }

  (* Canonical exception raised across `lib/mesh*` (identical to `MeshError`). *)
  exception Error of error

  (* Legacy exception alias for `Error` preserved for existing callers. *)
  exception MeshError of error

  (* ---- Formatting and helpers ---- *)

  (* `categoryToString cat` returns a canonical short ASCII label for `cat`. *)
  val categoryToString : category -> string

  (* `formatError err` renders `err` as a single human-readable diagnostic line. *)
  val formatError : error -> string

  (* `fail (cat, code, msg)` raises `Error` (`MeshError`).

     Raises: `Error` unconditionally. *)
  val fail : category * string * string -> 'a
end
