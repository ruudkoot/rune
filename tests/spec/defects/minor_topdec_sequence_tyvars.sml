(* Item: Section 3.4, Figure 8 [minor]. A sequence strdec1 strdec2 reduces
   to a topdec either by first reducing to strdec, or to strdec1 topdec2;
   "the latter is more restrictive with respect to free type variables".
   Book: ambiguous(prints:ok/reject(toplevel-free-tyvar)) -- as one strdec,
   rule 87 checks tyvars(E1 + E2) = {} once, and the second E hides the
   first; as strdec1 topdec2 it checks E1 alone, whose E has the free 'a.
   Fix:  reject(toplevel-free-tyvar) -- no fix proposed for the ambiguity;
   HaMLet reduces to topdec as early as possible and rejects E1.
   Tests: an exception with a free type variable, shadowed by the next
   declaration without a semicolon between them. *)
exception E of 'a
exception E of int
val () = print "ok\n"
