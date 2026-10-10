(* Item: Section 3.4, Figure 7 [minor]. "type t type u sharing type t = u can
   be parsed in at least three ways, with the sharing constraint taking
   scope over either both, or only one, or neither type specification";
   only the first elaborates.
   Book: ambiguous(prints:ok/reject(unbound-identifier)) -- the validity of
   the program depends on how the ambiguity is resolved.
   Fix:  prints:ok -- sequential and sharing specifications left
   associative at one precedence: "the spec2 in a sequential specification
   may not contain a sharing specification".
   Tests: the sharing constraint after both type specifications it names. *)
signature S = sig
  type t
  type u
  sharing type t = u
end
structure X : S = struct type t = int type u = int end
val () = print "ok\n"
