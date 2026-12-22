(* dump: --target=registers --passes=shake,workers,simplify,results --dump-after=lower *)
(* A tail call from outside the area, made a call and the value made after
   it (ir-and-optimization M8, D16 B: UQ with REBUILD). `find` returns its
   option in the return area (returnn). `pick`, which returns its parameter
   too, returns otherwise, and calls `find` in tail position: that call is
   a call (callk), which reads the place `find` fills (extra 1) and makes
   the option from the tag (iftag, con0, con), which `pick` returns. Of the
   calls of `find`, that one makes the value, no more than a quarter, so
   `find` is chosen; its calls in `three` take the option apart, and each
   reads the place alone. *)
datatype 'a option = NONE | SOME of 'a
fun find (k : int, l : (int * int) list) =
  case l of
    [] => NONE
  | (k', v) :: rest => if k = k' then SOME v else find (k, rest)
val table = [(1, 10), (2, 20), (3, 30)]
fun three k =
  (case find (k, table) of NONE => 0 | SOME v => v)
  + (case find (k + 1, table) of NONE => 0 | SOME v => v)
  + (case find (k + 2, table) of NONE => 0 | SOME v => v)
fun pick (k, d) = if k < 0 then d else find (k, table)
val r = (three 1, pick (4, SOME 0))
