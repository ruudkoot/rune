(* Structured diagnostic error categories, spans, and formatting for `lib/mesh`,
   `lib/mesh/io`, and `lib/mesh/draw`.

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

  (* Diagnostic payload carried by `MeshError`. *)
  type error = {
    category : category,
    code : string,
    message : string,
    span : SourcePos.span option
  }

  (* Unified exception raised by `lib/mesh`, `lib/mesh/io`, and `lib/mesh/draw`. *)
  exception MeshError of error

  (* ---- Formatting and helpers ---- *)

  (* `categoryToString cat` returns a canonical short ASCII label for `cat`. *)
  val categoryToString : category -> string

  (* `formatError err` renders `err` as a single human-readable diagnostic line. *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, err)` renders `err` with source excerpt and caret underline when `#span err` is present. *)
  val formatErrorWithSource : string * error -> string

  (* `fail (cat, code, msg)` raises `MeshError` with `span = NONE`. *)
  val fail : category * string * string -> 'a

  (* `failAt (cat, code, span, msg)` raises `MeshError` with `span = SOME span`. *)
  val failAt : category * string * SourcePos.span * string -> 'a
end
