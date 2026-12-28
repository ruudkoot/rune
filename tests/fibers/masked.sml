(* The end of a fiber's turn, among several workers, where the fiber has its
   mask on: it is put off, once, until the mask goes, since what is done under
   the mask is short, and others may wait for it (docs/runtime.md, What the
   workers share). It comes then, and not a quantum later. It is no more than
   that: a fiber that keeps its mask on loses its turn all the same. One worker
   keeps its schedule as it is. *)
val stat = _prim "fiber_stat" : int -> int
val putOff = 13 and late = 14
fun work n = if n = 0 then () else work (n - 1)
(* until so many have been put off, and have come, or, if none ever is, for some seconds *)
val until = Time.+ (Runtime.clock (), Time.fromSeconds 20)
fun enough () = Fiber.workers () = 1 orelse (stat putOff >= 20 andalso stat late >= 10) orelse Time.> (Runtime.clock (), until)
val left = Atomic.new 12 and over : unit Fiber.wait = Fiber.wait ()
fun ends () = if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (over, ())) else ()
(* far shorter than a quantum; and what follows the mask is as long, and has polls in it *)
fun short () =
  if enough () then ends ()
  else (ignore (Runtime.maskInterrupt true); work 2000; ignore (Runtime.maskInterrupt false); work 2000; short ())
val () = List.app (fn _ => ignore (Fiber.spawn short)) (List.tabulate (12, fn i => i))
val () = Fiber.park over
val () = print (if (stat putOff > 0) = (Fiber.workers () > 1) then "put off by several, and by one worker never\n" else "WRONG: " ^ Int.toString (stat putOff) ^ "\n")
(* (not all: a worker that the system holds up under the mask is asked again before it goes. And a few come so even where
   the loop does not see it: where something else is asked of the worker just then) *)
val () = print (if (50 * stat late > stat putOff) = (Fiber.workers () > 1) then "until the mask went\n" else "WRONG: " ^ Int.toString (stat late) ^ " of " ^ Int.toString (stat putOff) ^ "\n")
(* as many fibers as there are workers that never take their mask off, and one more *)
val seen = Atomic.new false
fun long () = (ignore (Runtime.maskInterrupt true); let fun on () = if Atomic.get seen then () else on () in on () end)
val () = List.app (fn _ => ignore (Fiber.spawn long)) (List.tabulate (Fiber.workers (), fn i => i))
val () = OS.Process.sleep (Time.fromMilliseconds 30)
val () = Atomic.set (seen, true)
val () = print "and another has its turn beside those that keep the mask on\n"
