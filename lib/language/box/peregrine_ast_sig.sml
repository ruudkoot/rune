(* The `.ast` files of Peregrine, a compiler for the erased programs of Rocq,
   Lean and Agda: a program of the untyped or of the typed erased language as
   an S-expression.

   The reader and the writer are still to be made
   (`docs/plans/language/rtt.md`, M12). What is here tells such a file from
   others.

   Area: Compiler and languages *)
signature PEREGRINE_AST =
sig
  (* `recognise start` is whether a file that starts so is an `.ast`: its first
     word, after a bracket, is `Untyped` or `Typed`.

     Example: `recognise "(Untyped () None)" andalso not (recognise "(Other)")` *)
  val recognise : string -> bool
end
