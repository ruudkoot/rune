(* Eight fibers that make lists, every other one four times more slowly than
   the rest: it does as much beside as three more lists would cost. What each
   has read in its lists is the same on any number of workers. And the nursery
   is a pool that whoever allocates draws from, so that no collection comes
   before all of it is used, however unevenly (tests/runner/workers.sml counts
   them). *)
val over = Atomic.new 0
val sums = Atomic.new 0
fun list (0, l) = l | list (n, l) = list (n - 1, n :: l)
fun turn (0, x) = x | turn (n, x) = turn (n - 1, (x * 5 + n) mod 1000003)
fun work (slow, 0, x) = x
  | work (slow, n, x) = work (slow, n - 1, (x * 3 + foldl op+ n (list (100, [])) + (if slow then turn (600, n) else 0)) mod 1000003)
fun fiber i () =
  let val slow = i mod 2 = 0
  in ignore (Atomic.fetchAdd (sums, work (slow, if slow then 10000 else 40000, i))); ignore (Atomic.fetchAdd (over, 1)) end
val () = List.app (fn i => ignore (Fiber.spawn (fiber i))) (List.tabulate (8, fn i => i))
fun until n = if Atomic.get over < n then (Fiber.yield (); until n) else ()
val () = until 8
val () = print (Int.toString (Atomic.get sums) ^ "\n")
