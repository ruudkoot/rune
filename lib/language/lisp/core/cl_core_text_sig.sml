(* Deterministic S-expression text codec for ClCore
   (docs/plans/language/lisp.md, M6).

   Provides lossless `toString` and `fromString` functions satisfying
   `toString (fromString (toString p)) = toString p` across all `ClCore` forms,
   including cyclic `CGraph` literals, bit-vectors, ratios, single/double IEEE
   floats, complex numbers, `lambda_spec`, and spans, plus `stripSpans` for
   path-independent `ClIface` / `ClStore` serialization.

   Area: Compiler and languages *)
signature CL_CORE_TEXT =
sig
  (* Raised on malformed S-expression syntax with 0-based byte offset and reason. *)
  exception ParseError of int * string

  (* `toString prog` renders `prog` as a deterministic S-expression string. *)
  val toString : ClCore.program -> string

  (* `fromString s` parses a `program` from `s`.

     Raises: `ParseError` on invalid syntax or trailing tokens. *)
  val fromString : string -> ClCore.program

  (* `expToString e` renders a `cl_exp` as a deterministic S-expression string. *)
  val expToString : ClCore.cl_exp -> string

  (* `expFromString s` parses a `cl_exp` from `s`.

     Raises: `ParseError` on invalid syntax or trailing tokens. *)
  val expFromString : string -> ClCore.cl_exp

  (* `constToString d` renders a `const_datum` as a deterministic S-expression string. *)
  val constToString : ClCore.const_datum -> string

  (* `constFromString s` parses a `const_datum` from `s`.

     Raises: `ParseError` on invalid syntax or trailing tokens. *)
  val constFromString : string -> ClCore.const_datum

  (* `stripSpansExp e` replaces all source spans inside `e` with `ClCore.noSpan`. *)
  val stripSpansExp : ClCore.cl_exp -> ClCore.cl_exp

  (* `stripSpans prog` replaces all source spans inside `prog` with `ClCore.noSpan`. *)
  val stripSpans : ClCore.program -> ClCore.program
end
