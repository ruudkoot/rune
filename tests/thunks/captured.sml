(* Old suspensions that captured an old list and whose value is that list,
   forced while the low-pause collector's cycle marks, with allocation
   between BLACKHOLE and UPDATE: the marker that meets a suspension under
   evaluation follows none of its fields, so what it captured is reached by
   the shade that going under evaluation gives it alone (vm_blackhole,
   runtime/vm.h). Without that shade the cycle's end frees the list, which
   --gc-verify says, or the sum is wrong: the seed no_shade of
   tests/concurrency/models/Thunk.tla. args: n rounds *)
structure D =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
end
val (n, rounds) = case List.map (valOf o Int.fromString) (CommandLine.arguments ()) of [n, r] => (n, r) | _ => raise Fail "args"
fun churn k = let fun go (0, acc) = acc | go (i, acc) = go (i - 1, if i mod 7 = 0 then [i] else i :: acc) in length (go (k, [])) end
fun round r =
  let
    val a = Array.tabulate (n, fn i => let val xs = List.tabulate (5, fn j => i + j + r) in D.delay (fn () => if churn 60 >= 0 then xs else []) end)
    val c1 = churn (8 * n)
    val _ = Array.app (fn t => ignore (D.force t)) a
    val c2 = churn (8 * n)
    val s = Array.foldl (fn (t, acc) => List.foldl (op +) acc (D.force t)) 0 a
  in s + c1 - c1 + c2 - c2 end
fun loop (0, acc) = acc | loop (r, acc) = loop (r - 1, acc + round r)
val () = print ("captured " ^ Int.toString (loop (rounds, 0)) ^ "\n")
