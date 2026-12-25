(* Source-span diagnostic helpers for `lib/mesh/io` text parsers (OBJ, MTL,
   and ASCII STL), formatting `SourcePos.span` locations into `MeshError.MeshError`.

   Area: Graphics *)
signature MESH_IO_ERROR =
sig
  (* `lineSpan lineNo` constructs a zero-width `SourcePos.span` at 1-based line `lineNo`. *)
  val lineSpan : int -> SourcePos.span

  (* `failAt (cat, code, span, msg)` raises `MeshError.MeshError` with `SourcePos.formatSpan span` prefixed to `#message`. *)
  val failAt : MeshError.category * string * SourcePos.span * string -> 'a

  (* `formatErrorWithSource (src, err, span)` renders `err` with source excerpt and caret underline at `span`. *)
  val formatErrorWithSource : string * MeshError.error * SourcePos.span -> string
end
