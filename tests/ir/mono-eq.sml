(* dump: --passes=shake,lift,mono,workers,simplify,inline,specialise,equality --dump-after=mono --dump-after=simplify *)
(* The pass mono (ir-and-optimization M3, D13 B), life's shape: same
   tests `=` at its type variable, so it is copied at int * int, the
   closed type it is used at, and in the copy simplify's equality compares
   the pairs' fields (imm_eq) in place of the runtime's walk of the values
   (poly_eq), and puts the copy where it is called. The polymorphic same
   stays, for uses at a type variable, which shake would remove. *)
fun same (x, y) = x = y
val r = same ((1, 2), (1, 2))
