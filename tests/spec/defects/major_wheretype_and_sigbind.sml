(* Item: Appendix A, Figure 19 [major], the second half: "several systems
   implement it in a way that leads to rejection of programs not using the
   form", HaMLet's example signature A = S where type t = u and B = T.
   Book: prints:ok -- the and here joins two sigbinds.
   Fix:  prints:ok -- the program does not use the deleted form.
   Tests: a where type followed by and that binds a second signature. *)
signature S = sig type t end
signature T = S where type t = int
and U = S where type t = bool
structure X : T = struct type t = int end
structure Y : U = struct type t = bool end
val () = print "ok\n"
