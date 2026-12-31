(* How a program with fibers ends: ends WHAT. The first fiber's return is
   the program's, whatever the others do (D12); an exception that a fiber
   does not handle ends it, the fiber named in the trace; and where no
   fiber can run it is over, told so. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
structure Fiber =
struct
  exception Blocked and Refused
  type fiber = unit ref
  type 'a wait = 'a ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  val self : unit -> fiber = _prim "fiber_self" : unit -> unit ref
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
  val wait : unit -> 'a wait = _prim "fiber_wait" : unit -> 'a ref
  fun park (w : 'a wait) = (_prim "fiber_wait_park" : 'a ref * (exn * exn) -> 'a) (w, (Refused, Blocked))
  val unpark : 'a wait * 'a -> bool = _prim "fiber_wait_unpark" : 'a ref * 'a -> bool
  val local_ : unit -> 'a = _prim "fiber_local" : unit -> 'a
  val setLocal : 'a -> unit = _prim "fiber_local_set" : 'a -> unit
  val stat : int -> int = _prim "fiber_stat" : int -> int
  val live = 0 val ready = 1 val created = 2 val ended = 3 val collected = 4 val switches = 5 val bytes = 6 val structs = 7
  (* until every fiber but this one waits or is over *)
  fun drain () = if stat ready > 0 then (yield (); drain ()) else ()
end
exception Lost of int
fun wait k = if k = 0 then (Fiber.park (Fiber.wait ()) : int) else 1 + wait (k - 1)
fun fails k = if k = 0 then raise Lost 7 else 1 + fails (k - 1)
val () = print "begins\n"
val () =
  case hd (CommandLine.arguments ()) of
    "return" => (ignore (Fiber.spawn (fn () => (print "runs\n"; Fiber.yield (); print "NOT REACHED\n"))); Fiber.yield (); print "returns\n")
  | "exit" => (ignore (Fiber.spawn (fn () => (print "exits\n"; OS.Process.exit OS.Process.success))); ignore (wait 2))
  | "atexit" => (OS.Process.atExit (fn () => (ignore (Fiber.spawn (fn () => print "a fiber of the exit's\n")); Fiber.yield (); print "at the exit\n")); print "returns\n")
  | "uncaught" => (ignore (Fiber.spawn (fn () => ignore (fails 3))); Fiber.yield (); ignore (wait 0); print "NOT REACHED\n")   (* (another worker's may take its time) *)
  | "caught" => (ignore (Fiber.spawn (fn () => ignore (fails 3) handle Lost n => print ("lost " ^ Int.toString n ^ "\n"))); Fiber.yield ())
  | "cut" => let val f = Fiber.spawn (fn () => ignore (wait 3)) in Fiber.yield (); (_prim "fiber_interrupt" : unit ref * exn -> unit) (f, Lost 1); Fiber.yield (); print "NOT REACHED\n" end
  | "interrupt" =>
      (* the fiber that asked for the user's has ended: it ends the program *)
      let
        val pid = _prim "posix_getpid" : unit -> int
        val kill = _prim "posix_kill" : int * int -> int
      in
        ignore (Fiber.spawn (fn () => ignore ((_prim "rt_interrupt_catch" : exn -> bool) (Lost 2))));
        Fiber.yield ();
        ignore (kill (pid (), 2));
        ignore (Fiber.yield ());
        print "NOT REACHED\n"
      end
  | "once" =>
      (* one exits, whose action gives way; the first returns meanwhile, and
         one more exits, which nothing brings back from there *)
      let
        fun say s = print (s ^ "\n")
        val third = Fiber.spawn (fn () => (Fiber.yield (); say "the third exits"; OS.Process.exit OS.Process.success))
      in
        OS.Process.atExit (fn () =>
          (say "an action"; Fiber.yield (); Fiber.yield ();
           (_prim "fiber_interrupt" : unit ref * exn -> unit) (third, Lost 3); Fiber.yield (); Fiber.yield (); say "its end"));
        ignore (Fiber.spawn (fn () => (say "another exits"; OS.Process.exit OS.Process.failure)));
        Fiber.yield ();
        say "the first returns"
      end
  | "nested" =>
      (OS.Process.atExit (fn () => print "the first action\n");
       OS.Process.atExit (fn () => (ignore (Fiber.spawn (fn () => let fun turns () = (Fiber.yield (); turns ()) in turns () end)); print "an action exits\n"; OS.Process.exit OS.Process.failure));
       ignore (Fiber.spawn (fn () => OS.Process.exit OS.Process.success)); ignore (wait 1))
  | "first" => ignore (wait 2)
  | "spawned" => (ignore (Fiber.spawn (fn () => (ignore (wait 3); print "NOT REACHED\n"))); ignore (wait 2))
  | "ended" => (ignore (Fiber.spawn (fn () => print "over\n")); ignore (wait 2))
  | _ => print "ends WHAT\n"
