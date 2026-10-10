(* Item: Section 3.4, Figure 6 [minor]. A sequence dec1 dec2 reduces to a
   strdec either via strdec1 strdec2 or via dec; the two give different
   contexts for overloading resolution (Appendix E): "fun f x = x + x val a
   = f 1.0 may be valid if parsed as dec but does not type check if parsed
   as strdec1 strdec2 because overloading of + gets defaulted to int".
   Book: ambiguous(prints:ok/reject(type-mismatch)) -- both parses are in
   the grammar.
   Fix:  reject(type-mismatch) -- the lower bound of Appendix E's item:
   resolve within the smallest enclosing core declaration (HaMLet).
   Tests: the overloaded + of one declaration determined by the next, at
   structure level. *)
structure X = struct
  fun double x = x + x
  val y = double 2.0
end
val () = print "ok\n"
