(* Item: Section 5.7, rules 64 and 78 [minor]. The same missing side
   condition on rule 78: sharing type t = u with t and u of different
   arities builds a realisation {t |-> u-of-the-wrong-arity}.
   Book: ill-defined -- Section 5.2 admits no such realisation; rule 78 has
   no side condition saying so.
   Fix:  reject(type-arity) -- t_i in TyName(k), i = 1..n (HaMLet).
   Tests: sharing between types of arities 1 and 0. *)
signature S = sig
  type 'a t
  type u
  sharing type t = u
end
val () = print "ok\n"
