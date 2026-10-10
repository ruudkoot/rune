(* Item: Appendix A, Figure 19 [major]. "The derived form for type
   realisations connected by and is not only redundant and alien to the rest
   of the language ... it also is tedious to parse, since this part of the
   grammar is LALR(2) as it stands. Consequently, almost no SML system seems
   to be implementing it correctly."
   Book: prints:ok -- the derived form sigexp where type ... and type ...
   Fix:  reject(syntax) -- the form deleted from the language; HaMLet "goes
   to some length to do it correctly" and accepts.
   Tests: two realisations joined by and type, then an ascription. *)
signature S = sig type t type u end
signature T = S where type t = int and type u = bool
structure X : T = struct type t = int type u = bool end
val () = print "ok\n"
