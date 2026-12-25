(* Source-span diagnostic helpers for `lib/mesh/io` text parsers.

   Implements: MESH_IO_ERROR *)
structure MeshIoError :> MESH_IO_ERROR =
struct
  fun lineSpan (lineNo : int) : SourcePos.span =
    let
      val p = {byteOffset = IntInf.fromInt 0, bitOffset = 0, line = lineNo, column = 1}
    in
      {source = NONE, startPos = p, endPos = p}
    end

  fun failAt (cat : MeshError.category, code : string, sp : SourcePos.span, msg : string) =
    MeshError.fail (cat, code, SourcePos.formatSpan sp ^ ": " ^ msg)

  fun formatErrorWithSource (src : string, {category, code, message} : MeshError.error, sp : SourcePos.span) : string =
    SourcePos.formatDiagnosticWithSource MeshError.categoryToString (src, {
      category = category,
      code = code,
      message = message,
      span = sp,
      context = NONE
    })
end
