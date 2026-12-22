(* dump: --target=registers --passes=shake,workers,simplify,results --dump-after=lower *)
(* The guard of a constructor over a tuple returned (ir-and-optimization
   M8, D16 B): `split` returns SOME of a pair made there, but of the two
   calls that take its argument apart, `whole`'s returns the pair whole,
   and would make it again from the fields; more than a quarter of them, so
   SOME's argument is not returned as its fields: `split` makes the pair
   and returns it in the area beside the tag (returnn v14 v13), and
   `parts` takes its fields out of it (select). *)
datatype 'a option = NONE | SOME of 'a
fun split (i : int) =
  if i < 0 then split (~i)
  else if i = 0 then NONE
  else SOME (i div 2, i mod 2)
fun whole i = case split i of NONE => (0, 0) | SOME p => p
fun parts i = case split i of NONE => 0 | SOME (a, b) => a + b
val r = (whole 7, parts 9)
