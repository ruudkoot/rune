(* Children of forks that force the suspensions which other fibers were about
   to evaluate, on several workers (runtime/fiber.c, alone). A child has the
   fiber that forked and no other: what another evaluated there has nobody's
   name, and is Loop; but one that was claimed, and whose code had not begun,
   is the child's to evaluate. The world stops between the two where the call
   compiles that code, or takes it away (--jit-stress). A child that waits for
   it for ever is ended by its alarm. *)
structure P = Posix.Process
structure D =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
end
val get = _prim "atomic_get" : int ref -> int
val add = _prim "atomic_add" : int ref * int -> int
val cells = List.tabulate (3, fn _ => Atomic.new (D.delay (fn () => 0)))
val stop = ref 0 and ended = ref 0
fun works c =
  let
    fun go k =
      if get stop = 1 then ignore (add (ended, 1))
      else
        let val s = D.delay (fn () => k + 1)
        in Atomic.set (c, s); if D.force s = k + 1 then (Fiber.yield (); go (k + 1)) else print "another value\n" end
  in go 0 end
val () = List.app (fn c => ignore (Fiber.spawn (fn () => works c))) cells
fun child () =
  (ignore (P.alarm (Time.fromSeconds 20));
   List.app (fn c => ignore (D.force (Atomic.get c)) handle Loop => ()) cells;
   P.exit 0w0)
fun once () =
  case P.fork () of
    NONE => child ()
  | SOME pid => (case #2 (P.waitpid (P.W_CHILD pid, [])) of P.W_EXITED => 1 | _ => 0)
(* (no more once one did not end) *)
fun rounds 0 = "every child ended" | rounds n = (Fiber.yield (); if once () = 1 then rounds (n - 1) else "a child did not end")
val said = rounds 30
val () = ignore (add (stop, 1))
fun waits () = if get ended < List.length cells then (Fiber.yield (); waits ()) else ()
val () = waits ()
val () = print (said ^ "\n")
