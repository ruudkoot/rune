(* The child of a fork, made just after another worker has woken fibers that a
   cycle of the low-pause collector has not come to: it was told their names,
   and the child has none of these fibers any more. They are named by nothing
   but the end of a long list, and while the workers have fibers to run that
   allocate nothing, only a stop marks: so the cycle is a long time at the
   list. Under --gc-stress 5 --gc-stress-cycles, on several workers. *)
structure P = Posix.Process
val get = _prim "atomic_get" : int ref -> int
val add = _prim "atomic_add" : int ref * int -> int
datatype data = End of unit Fiber.wait option array | Cell of int * data
val rounds = 6
val asked = ref 0 and woken = ref 0 and ended = ref 0 and over = ref 0
val several = Fiber.workers () > 1
(* (which allocates nothing, and leaves no worker without a fiber to run) *)
fun spin f = if f () then () else (if several then () else Fiber.yield (); spin f)

(* what the cycle has to go along *)
fun long (0, l) = l | long (n, l) = long (n - 1, Cell (n, l))
fun waits (End a) = Array.foldl (fn (SOME w, l) => w :: l | (NONE, l) => l) [] a | waits (Cell (_, l)) = waits l
val parked = 8
fun parks (a, i) () =
  let val w = Fiber.wait () in Array.update (a, i, SOME w); Fiber.park w; ignore (add (ended, 1)) end
fun data () =
  let val a = Array.array (parked, NONE)
      fun all () = if Array.exists (not o isSome) a then (Fiber.yield (); all ()) else ()
  in List.app (fn i => ignore (Fiber.spawn (parks (a, i)))) (List.tabulate (parked, fn i => i)); all (); long (1000, End a) end
val now = ref (End (Array.fromList []))

(* wakes the parked ones of a round when it is asked to, and allocates nothing before it is asked again *)
fun wakes n =
  if n > rounds then ()
  else
    (spin (fn () => get asked >= n);
     List.app (fn w => ignore (Fiber.unpark (w, ()))) (waits (!now));
     ignore (add (woken, 1));
     spin (fn () => get over >= n);
     wakes (n + 1))
val _ = Fiber.spawn (fn () => wakes 1)

fun small n = List.length (List.tabulate (n, fn i => [i]))
(* the child marks what is left of the cycle by those of its workers that have nothing to do *)
fun child () =
  let
    val good = ref 0
    val () = List.app (fn n => ignore (Fiber.spawn (fn () => if small n = n then ignore (add (good, 1)) else ()))) [100, 200]
    fun until 0 = () | until n = if get good = 2 then () else (OS.Process.sleep (Time.fromMilliseconds 1); until (n - 1))
  in until 30000; P.exit (if small 100 = 100 andalso get good = 2 then 0w0 else 0w1) end
fun round n =
  if n > rounds then 0
  else
    let
      val () = now := data ()
      (* (cycles begin, and are at the list) *)
      val () = ignore (small (50 + 7 * n))
      val () = ignore (add (asked, 1))
      val () = spin (fn () => get woken >= n)
      val good = case P.fork () of NONE => child () | SOME pid => (case #2 (P.waitpid (P.W_CHILD pid, [])) of P.W_EXITED => 1 | _ => 0)
      val () = ignore (add (over, 1))
      fun until () = if get ended >= n * parked then () else (Fiber.yield (); until ())
      val () = until ()
    in good + round (n + 1) end
val good = round 1
val () = print (Int.toString good ^ " of " ^ Int.toString rounds ^ " children were right\n")
