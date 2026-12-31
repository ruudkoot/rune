(* Children of forks that are made while the other workers sleep in C: where
   native code called it, it said where it goes on with the fiber that waits
   (VM.landing), and in the child nobody comes back from there. The first
   fiber that a worker runs in the child is one that the interpreter runs,
   which native code has nothing of: a function with a suspension
   (docs/native.md). It gives way, and has to come back to where it was. *)
structure P = Posix.Process
val stat = _prim "fiber_stat" : int -> int
val ready = 1
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
val get = _prim "atomic_get" : int ref -> int
val add = _prim "atomic_add" : int ref * int -> int
structure D =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
end

(* long enough that the other workers take their part *)
fun fib n = if n < 2 then n else fib (n - 1) + fib (n - 2)

(* these wait until the end, each where native code left it *)
val over : unit Fiber.wait list ref = ref []
fun waits k = let val w : unit Fiber.wait = Fiber.wait () in over := w :: !over; Fiber.yield (); ignore (fib 22); Fiber.park w end
val () = List.app (fn k => ignore (Fiber.spawn (fn () => waits k))) (List.tabulate (12, fn k => k))

val good = ref 0
(* (the primitive, since OS.Process.sleep is native code, which says where it
   goes on. And no yield: a fiber behind which no other is ready goes on at once) *)
val naps = _prim "time_sleep" : int -> unit
fun one k =
  let
    val twice = D.delay (fn () => 2 * k)
    fun turns 0 = ()
      | turns n =
          let val () = ignore (fib 18) val () = naps 200
          in (if D.force twice + n = 2 * k + n then ignore (add (good, 1)) else ()); turns (n - 1) end
  in turns 20 end
val fibers = 8
fun child () =
  let
    val () = List.app (fn k => ignore (Fiber.spawn (fn () => one k))) (List.tabulate (fibers, fn k => k))
    (* (half a minute, on a machine that others have as well) *)
    fun waits 0 = false | waits n = get good = 20 * fibers orelse (OS.Process.sleep (Time.fromMilliseconds 1); waits (n - 1))
  in P.exit (if waits 30000 then 0w0 else 0w1) end
fun forks 0 = 0
  | forks n =
      (drain ();
       case P.fork () of
         NONE => child ()
       | SOME pid => (case #2 (P.waitpid (P.W_CHILD pid, [])) of P.W_EXITED => 1 + forks (n - 1) | _ => 0))
val children = 10
val () = print (Int.toString (forks children) ^ " of " ^ Int.toString children ^ " children were right\n")
val () = List.app (fn w => ignore (Fiber.unpark (w, ()))) (!over)
