(* Item: Section 3.4, Figure 6 [minor]. A structure-level local declaration
   containing only core declarations parses as a dec or as a strdec, "the
   same semantic ambiguity" as dec1 dec2 (the overloading context).
   Book: ambiguous(prints:ok/reject(type-mismatch)) -- both parses are in
   the grammar.
   Fix:  reject(type-mismatch) -- the smallest enclosing core declaration
   defaults + to int before the use at real (HaMLet reduces to strdec first).
   Tests: an overloaded + inside local, determined only by the in part. *)
local
  fun double x = x + x
in
  val y = double 2.0
end
val () = print "ok\n"
