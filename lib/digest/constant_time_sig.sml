(* Constant-time byte-sequence comparison avoiding early-exit timing leaks.

   Area: Digests *)
signature CONSTANT_TIME =
sig
  (* `equal (a, b)` tests byte-string equality inspecting every byte when lengths match.

     Example: `ConstantTime.equal ("abc", "abc") andalso not (ConstantTime.equal ("abc", "abd"))` *)
  val equal : string * string -> bool

  (* `equalBytes (a, b)` tests `Word8Vector.vector` equality inspecting every byte when lengths match. *)
  val equalBytes : Word8Vector.vector * Word8Vector.vector -> bool
end
