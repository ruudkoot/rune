(* The user's interrupt and the alarm where fibers wait (runtime/fiber.c,
   idle, fiber_cut): the interrupt is for the fiber that asked for it last,
   whatever that waits for and whichever runs, and nothing that arrives is
   lost by it; masked, it waits; and an alarm interrupts the fiber that set
   it. *)
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
fun say s = print (s ^ "\n")
structure IO = Posix.IO
structure P = Posix.Process
val ms = Time.fromMilliseconds
fun after n = Time.+ (Runtime.clock (), ms n)
fun write (fd, s) = IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes s))
fun read (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
(* n bytes of a text said again and again, made of few objects *)
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
fun caught f = f () handle SML90.Interrupt => "interrupted"
val () = say ("catches: " ^ Bool.toString (Runtime.catchInterrupt ()))

(* Ctrl-C a little later, from outside: asked for by a fiber, which runs once
   this one waits or gives up its turn, since a slow machine may take longer to
   get there than the interrupt does *)
val spawn = _prim "posix_spawn" : string * string list * string list * int * int list -> int
fun soon () =
  let val pid = ref NONE
  in ignore (Fiber.spawn (fn () => pid := SOME (P.wordToPid (SysWord.fromInt (spawn ("/bin/sh", ["sh", "-c", "sleep 0.1; kill -INT $PPID"], [], 0, [~1, ~1, ~1]))))));
     pid
  end
fun reaped pid = case !pid of SOME p => ignore (P.waitpid (P.W_CHILD p, [])) | NONE => (Fiber.yield (); reaped pid)
fun sleeper () = ignore (Fiber.spawn (fn () => OS.Process.sleep (Time.fromSeconds 100000)))
val () = sleeper ()

(* in a park, whose wait is over then; in one with a time *)
val w : int Fiber.wait = Fiber.wait ()
val pid = soon ()
val () = say ("a park: " ^ caught (fn () => Int.toString (Fiber.park w)) ^ ", " ^ Bool.toString (Fiber.unpark (w, 1)))
val () = reaped pid
val w : int Fiber.wait = Fiber.wait ()
val pid = soon ()
val () = say ("until a time: " ^ caught (fn () => Bool.toString (isSome (Fiber.parkUntil (w, after 100000000)))) ^ ", " ^ Bool.toString (Fiber.unpark (w, 1))
              ^ ", " ^ Int.toString (stat outside))
val () = reaped pid

(* in a sleep; in a read, and what comes after it is the next read's; in a
   write, which says how much had gone, and the exception comes after that.
   (The primitives alone: it is raised at the next call, which at -O0 is one
   of writeVec's own, and what that has written is then nobody's.) *)
val pid = soon ()
val () = say ("a sleep: " ^ caught (fn () => (OS.Process.sleep (Time.fromSeconds 100000); "slept")))
val () = reaped pid
val {infd, outfd} = IO.pipe ()
val pid = soon ()
val () = say ("a read: " ^ caught (fn () => read (infd, 10)))
val () = reaped pid
val _ = write (outfd, "after")
val () = say ("the next: " ^ read (infd, 10))
val gone = ref 0 and fd = SysWord.toInt (Posix.FileSys.fdToWord outfd)
fun spin n = if n < 0 then "WRONG" else (Fiber.yield (); spin (n + 1))
val text = again ("x", 1000000)
val pid = soon ()
val () = say ("a write: " ^ caught (fn () => ((_prim "ref_set" : int ref * int -> unit) (gone, (_prim "posix_write" : int * string -> int) (fd, text)); spin 0))
              ^ ", " ^ (if !gone > 0 andalso !gone < size text then "some of it gone" else "WRONG: " ^ Int.toString (!gone)))
val () = reaped pid
val () = List.app IO.close [infd, outfd]

(* masked, it waits for the mask to go: that of the fiber it is for *)
val _ = Runtime.maskInterrupt true
val pid = soon ()
val () = say (caught (fn () => (reaped pid; OS.Process.sleep (ms 1); "slept through")))
(* (at once; but one from outside is brought by the first worker's thread,
   which may not have run yet when another worker sees that its sender ended) *)
fun missed () = if Fiber.workers () = 1 then "missed" else spin 0
val () = say ("the mask gone: " ^ caught (fn () => (ignore (Runtime.maskInterrupt false); missed ())))

(* two fibers that each write one thing and then read the other's: a call of
   the runtime between, so that of two workers' at least one sees both *)
fun met () = ignore ((_prim "fiber_stat" : int -> int) 0)
(* f in a fiber of its own, and what waits for what it gives *)
fun apart f =
  let
    val got = ref NONE and who = ref NONE
    fun get () = case !got of SOME s => s | NONE => let val w = Fiber.wait () in who := SOME w; met (); case !got of SOME s => s | NONE => Fiber.park w end
  in
    ignore (Fiber.spawn (fn () => let val s = caught f in got := SOME s; met (); case !who of SOME w => ignore (Fiber.unpark (w, s)) | NONE => () end));
    get
  end
(* found by the poll of another, which masks it and goes on: here with the
   fiber it is for in a park, in what comes back from a poll, and masked *)
val stop = ref false
fun busy () = ignore (Fiber.spawn (fn () =>
  let val _ = Runtime.maskInterrupt true
      fun spin n = if !stop then () else (if n mod 1000 = 0 then Fiber.yield () else (); spin (n + 1))
  in spin 1 end))
val () = busy ()
val pid = soon ()
val () = say ("while another runs: " ^ caught (fn () => Int.toString (Fiber.park (Fiber.wait ()))))
val () = reaped pid
val pid = soon ()
val () = say ("and it computes too: " ^ caught (fn () => let fun spin n = spin (n + 1) in Fiber.yield (); spin 0 end))
val () = reaped pid
val _ = Runtime.maskInterrupt true
val pid = soon ()
val () = say (caught (fn () => (reaped pid; Fiber.yield (); "masked")) ^ ", " ^ caught (fn () => (ignore (Runtime.maskInterrupt false); missed ())))

(* another asks for it, and is kept for that where nothing else has its name;
   once it has ended this one asks again *)
val collect = _prim "rt_collect" : unit -> unit
val a = apart (fn () => (ignore (Runtime.catchInterrupt ()); Int.toString (Fiber.park (Fiber.wait ()))))
(* (until it waits: this fiber, the one that sleeps and that one are then all
   but the busy one, which is always ready) *)
fun parked () = if stat live - stat ready < 3 then (Fiber.yield (); parked ()) else ()
val () = parked ()
val () = collect ()
val pid = soon ()
val () = say ("another asked: " ^ a ())
val () = reaped pid
val () = say ("again: " ^ Bool.toString (Runtime.catchInterrupt ()))
val pid = soon ()
val () = say ("and it is this one's: " ^ caught (fn () => Int.toString (Fiber.park (Fiber.wait ()))))
val () = reaped pid
val () = (stop := true; drain ())

(* a pause: of the fiber alone, until an interrupt is for it, whether that is
   raised in it or its mask keeps it; one for another is none of its *)
val who = ref (Fiber.self ())
val a = apart (fn () => (who := Fiber.self (); P.pause (); "WRONG"))
val () = drain ()
val pid = soon ()
val () = say ("a pause: " ^ caught (fn () => (P.pause (); "WRONG")) ^ ", with another's " ^ Int.toString (stat outside) ^ " wait")
val () = reaped pid
val () = Fiber.interrupt (!who)
val () = say ("another's: " ^ a ())
val a = apart (fn () => (ignore (Runtime.maskInterrupt true); who := Fiber.self (); P.pause ();
                         "on, " ^ caught (fn () => (Fiber.yield (); "masked")) ^ ", " ^ caught (fn () => (ignore (Runtime.maskInterrupt false); Fiber.yield (); "missed"))))
val () = drain ()
val () = Fiber.interrupt (!who)
val () = say ("a masked one's: " ^ a ())

(* an alarm: of the fiber that set it, in what it waits for and in what it
   does, the others going on; taken back; and set again *)
val second = Time.fromSeconds 1
val a = apart (fn () => (ignore (P.alarm second); OS.Process.sleep (Time.fromSeconds 100000); "slept"))
val () = say ("an alarm: " ^ a ())
val a = apart (fn () => (ignore (P.alarm second); P.pause (); "paused"))
val () = (drain (); Runtime.collect ())   (* nothing names it but what will wake it *)
val () = say ("in a pause: " ^ a ())
val a = apart (fn () => (ignore (P.alarm (Time.fromSeconds 100)); let val left = P.alarm Time.zeroTime in "taken back, of " ^ Time.fmt 0 left end))
val () = say (a ())
val () = say ("none: " ^ Time.fmt 0 (P.alarm Time.zeroTime))
val a = apart (fn () => (ignore (P.alarm second); spin 0))
val b = apart (fn () => (OS.Process.sleep (ms 1200); "the other goes on"))
val () = say ("in what it does: " ^ a () ^ ", " ^ b ())
(* and in a park, while another is always ready: a switch that compiled code
   makes by itself, and the place where it would go on is then not where the
   exception goes *)
val () = stop := false
val a = apart (fn () => (ignore (P.alarm second); ignore (Fiber.park (Fiber.wait () : int Fiber.wait)); "WRONG"))
val _ = Fiber.spawn (fn () => let fun spin () = if !stop then () else (Fiber.yield (); spin ()) in spin () end)
val () = (say ("in a park beside another: " ^ a ()); stop := true; drain ())
(* one that comes as the operation is over takes nothing of what that brought:
   the bytes were there before the time, and nobody looked until after it *)
val {infd, outfd} = IO.pipe ()
val came = ref "nothing" and fd = SysWord.toInt (Posix.FileSys.fdToWord infd)
val until = after 1050
val a = apart (fn () => (ignore (P.alarm second); (_prim "ref_set" : string ref * string -> unit) (came, (_prim "posix_read" : int * int -> string) (fd, 10)); spin 0))
val () = drain ()
val _ = write (outfd, "in time")
fun hold () = if Time.< (Runtime.clock (), until) then hold () else ()
val () = hold ()
val () = say ("after what had come: " ^ a () ^ ", " ^ !came)
val () = (List.app IO.close [infd, outfd]; drain ())
val () = say (Int.toString (stat outside) ^ " waits, " ^ Int.toString (stat live) ^ " fibers")
