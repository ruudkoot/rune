(* dump: --target=registers --passes=shake,workers,simplify,results --dump-after=lower *)
(* Results in globals on the register target (mid-proposals M6): the
   program of results.sml, whose values go through the VM's return area
   instead of globals. `div2` returns both fields (returnn), and the call
   reads the second at once (extra 1); `find` returns the tag and the
   argument of SOME (returnn), and a nullary constructor alone (return),
   and the call reads place 1 whatever the constructor. No global is set
   before anything runs. *)
datatype 'a option = NONE | SOME of 'a
fun div2 (n : int) = (n div 2, n mod 2)
fun find (k : int, l : (int * int) list) =
  case l of
    [] => NONE
  | (k', v) :: rest => if k = k' then SOME v else find (k, rest)
fun f n = let val (q, r) = div2 n in q + r end
fun g n = case find (n, [(1, 10), (2, 20)]) of NONE => 0 | SOME v => v
val r = (f 7, g 2, g 3)
