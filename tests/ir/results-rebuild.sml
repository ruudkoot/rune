(* dump: --target=registers --passes=shake,workers,simplify,results --dump-after=lower *)
(* A call that needs the value whole, which makes it after the call
   (ir-and-optimization M8, D16 B: UQ with REBUILD). `find` returns its
   option in the return area (returnn). Of its four calls three take the
   option apart, each reading the place alone (extra 1); `keep`'s needs it
   whole, to put it in a pair, and makes it from the tag and the place
   (callk, extra 1, iftag, con0, con, and the block after them whose
   parameter it is). One call in four makes the value, no more than a
   quarter, so `find` is chosen. *)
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
fun keep k = let val r = find (k, table) in (k, r) end
val r = (three 1, keep 2)
