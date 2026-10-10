(* Item: Appendix A, Figure 17 [minor]. "The syntax of fvalbinds as given in
   the Definition enforces that all type annotations are syntactically
   equal, if given. This is unnecessarily restrictive and almost impossible
   to implement."
   Book: reject(syntax) -- the clauses carry the annotations int and i,
   which are not the same ty.
   Fix:  prints:5 -- one <: ty_i> per clause (HaMLet's grammar).
   Tests: two clauses annotated with two spellings of one type. *)
type i = int
fun f 0 : int = 0
  | f n : i = n
val () = print (Int.toString (f 5) ^ "\n")
