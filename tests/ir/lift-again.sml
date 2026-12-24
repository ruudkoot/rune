(* dump: --passes=shake,lift,workers,simplify,inline --dump-after=lift *)
(* Lift again after Simplify (ir-and-optimization M1, D15 A): find, local
   to finder, escapes -- finder returns it -- and captures k, so the first
   Lift leaves it a closure; Simplify puts finder in get, and get in r, where
   find is then made and called in one body, by name only, so the second Lift
   makes it a function of the top level, given k, and its calls known calls,
   not calls of a closure (boyer's get_rec, 83.5% of its unknown calls). Its
   call is no tail call, which would make it a join point (contify.sml). *)
fun finder (k : int) =
  let
    fun find [] = 0
      | find ((k', v : int) :: rest) = if k = k' then v else find rest
  in find end
fun get (k, xs) = finder k xs + 1
val key = ref 2
val r = get (!key, [(1, 10), (2, 20)])
