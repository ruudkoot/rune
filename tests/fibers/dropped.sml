(* Fibers that wait for what nobody will give them, dropped by the program:
   their stacks are none of the heap's, so it is the memory that they hold
   which has to bring the collection that lets them go, though the heap has
   hardly filled. What it takes to bring the next is what those hold that are
   left, and not also what those did that went: or each would come at twice the
   memory of the one before it, for as long as the program goes on.
   The argument is how many times 6,000 are spawned. Under --gc low-pause of
   several workers cycles let them go (tests/runner/workers.sml, paced) *)
val stat = _prim "fiber_stat" : int -> int
val add = _prim "atomic_add" : int ref * int -> int
val get = _prim "atomic_get" : int ref -> int
val bytes = 6
val fibers = 6000 and rounds = case CommandLine.arguments () of r :: _ => valOf (Int.fromString r) | [] => 16
val begun = ref 0
fun waits () = (ignore (add (begun, 1)); ignore (Fiber.park (Fiber.wait () : unit Fiber.wait)))
fun spawns 0 = () | spawns n = (ignore (Fiber.spawn waits); spawns (n - 1))
(* the most that the fibers held at the end of a round *)
fun go (0, most) = most
  | go (r, most) =
      let
        val () = spawns fibers
        fun until () = if get begun = fibers * (rounds + 1 - r) then () else (Fiber.yield (); until ())
        val () = until ()
      in go (r - 1, Int.max (most, stat bytes)) end
val most = go (rounds, 0)
(* the first collection comes at 16 MiB, a cycle has half of that more to end in, and as much again is to spare *)
val () = print (if most <= 32 * 1024 * 1024 then "their memory came back\n" else "they held " ^ Int.toString most ^ " bytes\n")
