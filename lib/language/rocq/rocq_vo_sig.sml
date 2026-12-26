(* The compiled libraries of Rocq, `.vo` files: OCaml values in segments, after
   a header.

   The reader is still to be written (`docs/plans/language/rtt.md`, M3). What
   is here reads the header.

   Area: Compiler and languages *)
signature ROCQ_VO =
sig
  (* `recognise start` is whether a file that starts so is a `.vo`: its first
     four bytes are `Coq!`.

     Example: `recognise "Coq!\000\001\096\189" andalso not (recognise "{}")` *)
  val recognise : string -> bool

  (* `version start` is the number that says which version of Rocq wrote the
     file, from its first eight bytes, or `NONE` where they are not those of a
     `.vo` or it does not fit an `int`.

     Example: `version "Coq!\000\001\096\189" = SOME 90301` *)
  val version : string -> int option

  (* `release v` is the version of Rocq whose number is `v`, in words.

     Example: `release 90301 = "9.3.1"` *)
  val release : int -> string
end
