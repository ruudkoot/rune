(* dump: --target=registers --passes=shake,workers,simplify,results --dump-after=lower *)
(* A constructor over a tuple returned (ir-and-optimization M8, D16 B:
   NEST): every return of SOME in `next` makes its argument there, a pair,
   so `next` returns SOME's tag and the pair's two fields in the return
   area (returnn v16 v13 v15), and makes neither the box nor the pair; its
   call in `sum` takes the argument apart and reads the fields at once
   (extra 1, extra 2), and the pair is not made there either. *)
datatype 'a option = NONE | SOME of 'a
fun next (i : int, n : int) =
  if i >= n then NONE
  else if i mod 3 = 0 then next (i + 1, n)
  else SOME (i * i, i + 1)
fun sum (i : int, n : int, acc : int) =
  case next (i, n) of
    NONE => acc
  | SOME (x, j) => sum (j, n, acc + x)
val r = sum (0, 10, 0)
