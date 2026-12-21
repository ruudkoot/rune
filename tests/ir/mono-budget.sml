(* dump: --passes=shake,lift,mono --copy-budget=100 --dump-after=mono *)
(* The pass mono (ir-and-optimization M3, D13 B) over its budget: same
   tests `=` at its type variable and is used twice before the pass, both
   times by has, so at a budget of 100% it is copied twice at most. has,
   used three times, is copied at int, string and char, in that order; its
   copies at int and string call same's copies at those types, and its
   copy at char, past the budget, the polymorphic same at char. *)
fun same (x, y) = x = y
fun has (x, y) = same (x, y) orelse same (y, x)
val a = has (1, 2)
val b = has ("a", "b")
val c = has (#"c", #"d")
