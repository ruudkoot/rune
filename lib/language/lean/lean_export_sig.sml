(* The files that `lean4export` writes: declarations of Lean as JSON, a value
   a line.

   The reader is still to be written (`docs/plans/language/rtt.md`, M2). What
   is here tells such a file from others.

   Area: Compiler and languages *)
signature LEAN_EXPORT =
sig
  (* `recognise start` is whether a file that starts so can be an export. Its
     first line is an object of JSON, with what the exporter says of itself.

     Example: `recognise "{\"meta\":{}}\n" andalso not (recognise "Coq!")` *)
  val recognise : string -> bool
end
