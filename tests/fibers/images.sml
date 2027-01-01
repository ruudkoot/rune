(* An image holds one fiber, the one that saves it, with what it has beside
   its stack (D52): a program that used fibers saves itself once the others
   are over, or where nothing can wake them, and is refused, `busy`, while
   another is there; and so it is where it would become the world of an image.
   images: each image restored by the runner after it, in the order of their
   numbers, and the first by the program as its last act. *)
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val outside = 10
(* (one that waits for what it printed to be written, as on Windows, is not over) *)
fun drain () = if stat ready > 0 orelse stat outside > 0 then (Fiber.yield (); drain ()) else ()
fun say s = print (s ^ "\n")
fun over s = (say s; OS.Process.exit OS.Process.success)
fun refused f = f () handle OS.SysErr (_, SOME e) => OS.errorName e | OS.SysErr (s, NONE) => s
fun file n = "fibers-" ^ Int.toString n ^ ".img"
(* image n of here; restored: what is done in the world that comes from it *)
fun save (n, what, restored) =
  say (Int.toString n ^ " " ^ what ^ ": " ^ refused (fn () => case Runtime.save (file n) of Runtime.Saved => "saved" | Runtime.Restored => over ("  restored: " ^ restored ())))
structure D =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
end
val key : string Fiber.key = Fiber.key ()
val sink : int list ref = ref []
fun churn 0 = () | churn k = (sink := [k]; churn (k - 1))

(* with an object, a value of its own, a wait begun and what was given to it,
   and an interrupt that waits for the mask to go; the alarm is the
   process's, whatever world it is in *)
val me = Fiber.self ()
val () = Fiber.setLocal (key, "its own")
fun interrupted () = (Fiber.yield (); "none") handle SML90.Interrupt => "there"
fun alarm () = Time.> (Posix.Process.alarm Time.zeroTime, Time.zeroTime)
val () = ignore (Runtime.maskInterrupt true)
val given : string Fiber.wait = Fiber.wait ()
val () = Fiber.interrupt me
val _ = Fiber.unpark (given, "given")
val () = save (1, "one that asked who it is", fn () =>
  (churn 100; Runtime.collect ();
   Bool.toString (me = Fiber.self ()) ^ ", " ^ valOf (Fiber.getLocal key) ^ ", " ^ Fiber.park given ^ ", its interrupt "
   ^ (Fiber.yield (); "masked") ^ " " ^ (ignore (Runtime.maskInterrupt false); interrupted ()) ^ ", one more " ^ (Fiber.interrupt me; interrupted ()) ^ ", an alarm " ^ Bool.toString (alarm ())))
val () = ignore (Runtime.maskInterrupt false)
val () = say ("  here: " ^ Fiber.park given ^ ", " ^ interrupted ())

(* others, one parked, and one that saves *)
val w : unit Fiber.wait option ref = ref NONE
val other = Fiber.spawn (fn () => let val mine = Fiber.wait () in w := SOME mine; Fiber.park mine; say "  the other goes on" end)
val _ = Fiber.spawn (fn () => save (0, "one of three", fn () => "WRONG"))
val () = drain ()
val () = save (0, "with one parked", fn () => "WRONG")
val () = say ("  to become another: " ^ refused (fn () => Runtime.restore (file 1)))
val () = ignore (Fiber.unpark (valOf (!w), ()))
val () = drain ()

(* once they are over: the world restored has fibers of its own, which end
   the wait begun before *)
val begun : int Fiber.wait = Fiber.wait ()
val () = save (2, "after them", fn () =>
  (ignore (Fiber.spawn (fn () => ignore (Fiber.unpark (begun, stat live)))); "a new one says " ^ Int.toString (Fiber.park begun) ^ ", and is the other: " ^ Bool.toString (other = me)))
(* with one that a suspension keeps, which it evaluates; and with one that
   nothing can wake, which is none *)
val v : int Fiber.wait option ref = ref NONE
val kept = D.delay (fn () => let val mine = Fiber.wait () in v := SOME mine; Fiber.park mine end)
val () = ignore (Fiber.spawn (fn () => ignore (D.force kept)))
val () = drain ()
val () = save (0, "with one that evaluates", fn () => "WRONG")
val () = ignore (Fiber.unpark (valOf (!v), 1))
val () = ignore (Fiber.spawn (fn () => (Fiber.park (Fiber.wait ()) : unit)))
val () = drain ()

(* in what it evaluates: a loop for it there too, and another there waits *)
val mine : int D.susp option ref = ref NONE
fun tried () = Int.toString (D.force (valOf (!mine))) handle e => "raises " ^ General.exnName e
val got = ref "nothing"
val restored = ref false
fun evaluates () =
  (case Runtime.save (file 3) of
     Runtime.Saved => say "3 in what it evaluates: saved"
   | Runtime.Restored =>
       (restored := true;
        say ("  restored: it " ^ tried ());
        ignore (Fiber.spawn (fn () => got := tried ()));
        drain ();
        say ("  another there has " ^ !got));
   5)
val () = mine := SOME (D.delay evaluates)
val v = tried ()
val () = if !restored then (drain (); over ("  once it is evaluated, " ^ v ^ " and " ^ !got)) else ()

(* the user's interrupt, which one that is over asked for *)
val () = ignore (Fiber.spawn (fn () => ignore (Runtime.catchInterrupt ())))
val () = drain ()
fun ctrlC () = (Posix.Process.kill (Posix.Process.K_PROC (Posix.ProcEnv.getpid ()), Posix.Signal.int); churn 1000; "WRONG")
val () = save (4, "whose interrupt was another's", ctrlC)
val () = ignore (Runtime.catchInterrupt ())
val () = save (5, "that catches it", fn () => ctrlC () handle SML90.Interrupt => "caught")

val _ = Posix.Process.alarm (Time.fromSeconds 1000)
val () = Runtime.restore (file 1)
