(* Item: Appendix A, Figure 19 [minor]. The derived form for definitional
   type specifications joined by and "makes its scoping rules inconsistent
   with all other occurrences of and in the language": in type t = bool and
   u = t inside a signature, "type u will be equal to bool, not int like in
   equivalent declarations".
   Book: reject(signature-mismatch) -- u is bool (the form expands
   sequentially), and X's u is int.
   Fix:  prints:ok -- Rossberg's rewrite (one include of the names, then
   the where types) makes u the outer t, int (HaMLet implements the book:
   "a design error, but HaMLet implements it").
   Tests: a structure whose u is the outer t, ascribed the signature. *)
type t = int
signature S = sig
  type t = bool
  and u = t
end
structure X : S = struct
  type t = bool
  type u = int
end
val () = print "ok\n"
