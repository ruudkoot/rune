(* The child of a fork has the fiber that asked for it, and no other (D52):
   that one is its first, by the name it had, with the wait it had begun and
   what it keeps, whichever it was in the parent; of the others there is
   nothing, neither what they waited for nor what they evaluated; and what it
   returns from is the end of the child, as of any program. *)
structure P = Posix.Process
structure IO = Posix.IO
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
fun say s = print (s ^ "\n")
fun how P.W_EXITED = "exited" | how (P.W_EXITSTATUS w) = "exited " ^ Word8.toString w
  | how (P.W_SIGNALED s) = "by signal " ^ SysWord.toString (Posix.Signal.toWord s)
  | how (P.W_STOPPED s) = "stopped by " ^ SysWord.toString (Posix.Signal.toWord s)
(* f in the child; how that ended *)
fun forked f = case P.fork () of NONE => f () | SOME pid => how (#2 (P.waitpid (P.W_CHILD pid, [])))
(* f in a fiber of its own, and its value *)
fun inOne f =
  let val got = ref NONE and w : unit Fiber.wait = Fiber.wait ()
  in ignore (Fiber.spawn (fn () => (got := SOME (f ()); ignore (Fiber.unpark (w, ()))))); Fiber.park w; valOf (!got) end
fun figures () = "fibers " ^ Int.toString (stat live) ^ ", ready " ^ Int.toString (stat ready) ^ ", waits " ^ Int.toString (stat outside)
(* a suspension as ML's lazy front ends make them (tests/fibers/thunks.sml) *)
structure D =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
end

(* the others: one parked, one in an operation, one asleep, one that is
   ready, one that evaluates and one that waits for it. What each has to say
   at its end is said by the first, in this order whichever ends first *)
val ends = Array.array (4, "")
fun ended (i, s) = Array.update (ends, i, s)
val key : string Fiber.key = Fiber.key ()
val its : int Fiber.wait option ref = ref NONE
val parked = Fiber.spawn (fn () => let val w = Fiber.wait () in its := SOME w; ignore (Fiber.park w); ended (0, "the parked one is over") end)
val {infd, outfd} = IO.pipe ()
val _ = Fiber.spawn (fn () => (ignore (IO.readVec (infd, 10)); ended (3, "the one that read is over")))
val nap : unit Fiber.wait = Fiber.wait ()
val _ = Fiber.spawn (fn () => ignore (Fiber.parkUntil (Fiber.wait (), Time.+ (Time.now (), Time.fromSeconds 100000)) : unit option))
val gate : int Fiber.wait option ref = ref NONE
val lazyOne = D.delay (fn () => let val w = Fiber.wait () in gate := SOME w; Fiber.park w end)
fun tried s = Int.toString (D.force s) handle e => "raises " ^ General.exnName e
val _ = Fiber.spawn (fn () => ended (1, "the evaluator has " ^ tried lazyOne))
val _ = Fiber.spawn (fn () => ended (2, "who waited has " ^ tried lazyOne))
val () = drain ()
val ran = ref 0
val _ = Fiber.spawn (fn () => ran := !ran + 1)

(* by the first fiber *)
val () = say ("by the first: " ^ forked (fn () =>
  (say ("  in the child: " ^ figures () ^ "; the parked one's wait " ^ Bool.toString (Fiber.unpark (valOf (!its), 1))
        ^ ", what another evaluated " ^ tried lazyOne);
   Fiber.interrupt parked;
   OS.Process.exit OS.Process.success)))
(* by another, that goes on in a new one there, sleeps there, and returns *)
val () = OS.Process.atExit (fn () => say "  an action at the end")
val () = say ("by another: " ^ inOne (fn () =>
  let
    val me = Fiber.self ()
    val () = Fiber.setLocal (key, "its own")
    val w : string Fiber.wait = Fiber.wait ()
    val given = Fiber.unpark (w, "given before")
    val mine = D.delay (fn () => forked (fn () => "of the child"))
  in
    forked (fn () =>
      (say ("  in the child: " ^ figures () ^ "; " ^ Bool.toString (me = Fiber.self ()) ^ ", " ^ valOf (Fiber.getLocal key) ^ ", " ^ Fiber.park w);
       say ("  another there: " ^ inOne (fn () => (OS.Process.sleep (Time.fromMilliseconds 5); figures ())));
       (* in what it evaluates itself *)
       say ("  a child's child: " ^ D.force mine);
       "returned")) before ignore given
  end))
(* in the middle of what it evaluates, for which another waits *)
val deep : string D.susp = D.delay (fn () => let val () = Fiber.yield () in forked (fn () => "the child's") end)
val a = ref "" and b = ref ""
fun forces r = (r := D.force deep; if String.isPrefix "the child" (!r) then say ("  evaluated: " ^ !r ^ ", again " ^ D.force deep ^ "; " ^ figures ()) else ())
val _ = Fiber.spawn (fn () => forces a)
val _ = Fiber.spawn (fn () => forces b)
val () = Fiber.yield ()
val () = while !a = "" orelse !b = "" do Fiber.yield ()
val () = say ("in what it evaluates: " ^ !a ^ ", " ^ !b)
(* an exception that the child's fiber does not handle *)
val () = say ("raised: " ^ inOne (fn () => forked (fn () => raise Fail "in the child")))

(* A lock that one has and another waits for: the word of it, which is then
   not its owner's name, is in the child of an image as well *)
type lock = int ref
val refused = (Fail "alone", Fail "its own")
fun take (l : lock) = (_prim "lock_take" : int ref * (exn * exn) -> unit) (l, refused)
fun give (l : lock) = (_prim "lock_give" : int ref -> unit) l
val l : lock = ref 0
val order = ref ""
fun mark s = order := !order ^ s
(* (whoever's turn ends where: the one has it before the other asks, which the
   word tells) *)
val _ = Fiber.spawn (fn () => (take l; while not (!order = "ready") do Fiber.yield (); mark " one"; give l))
val () = while !l = 0 do Fiber.yield ()
val its' = !l
val _ = Fiber.spawn (fn () => (take l; mark " another"; give l))
val () = while !l = its' do Fiber.yield ()
val () = say ("a lock: " ^ forked (fn () => (take l; give l; take l; say "  the child has it"; give l; OS.Process.exit OS.Process.success)))
val () = mark "ready"
val () = (take l; say ("the parent's:" ^ String.extract (!order, 5, NONE)); give l)

(* What a fiber writes that waits for room, which another reads: the fork, a
   command and another program wait for it as their fiber, so that it is read,
   and nothing is written twice *)
fun name fd = "/dev/fd/" ^ SysWord.fmt StringCvt.DEC (Posix.FileSys.fdToWord fd)
fun much k = CharVector.tabulate (300000 + k, fn _ => #"x")
fun reads (fd, n) = if n = 0 then 0 else case Word8Vector.length (IO.readVec (fd, Int.min (n, 65536))) of 0 => n | k => reads (fd, n - k)
(* one that writes three times, each time more than there is room for, and one
   that reads all of it; how much was not read, once it is over *)
fun writing () =
  let
    val {infd, outfd} = IO.pipe ()
    val out = TextIO.openOut (name outfd)
    val left = ref ~1
    val _ = Fiber.spawn (fn () => List.app (fn k => (TextIO.output (out, much k); TextIO.flushOut out)) [1, 2, 3])
    val () = Fiber.yield ()
    val _ = Fiber.spawn (fn () => left := reads (infd, 900006))
  in
    fn () => (while !left < 0 do Fiber.yield ();
              TextIO.closeOut out; IO.close outfd;
              Int.toString (!left) ^ " left, then " ^ Int.toString (1000 - reads (infd, 1000)) before IO.close infd)
  end
val left = writing ()
val () = say ("as another writes: " ^ forked (fn () => OS.Process.exit OS.Process.success))
val () = say ("  what it wrote: " ^ left ())
val () = say ("another program: " ^ forked (fn () => (ignore (writing ()); print "  before it\n"; P.exec ("/bin/echo", ["echo", "  the program"]))))
val () = say ("a command, as another prints: " ^ forked (fn () =>
  let
    val {infd, outfd} = IO.pipe ()
    val () = IO.dup2 {old = outfd, new = Posix.FileSys.stdout}
    val left = ref ~1
    val _ = Fiber.spawn (fn () => List.app (print o much) [1, 2, 3])
    val () = Fiber.yield ()
    val _ = Fiber.spawn (fn () => left := reads (infd, 900006))
    val ran = OS.Process.isSuccess (OS.Process.system "exit 0")
  in
    while !left < 0 do Fiber.yield ();
    P.exit (if ran andalso !left = 0 then 0w7 else 0w1)
  end))

(* the parent is as it was *)
val () = drain ()
val () = say ("the parent: " ^ figures () ^ "; the ready one ran " ^ Int.toString (!ran))
val () = ignore (Fiber.unpark (valOf (!its), 2))
val () = ignore (Fiber.unpark (valOf (!gate), 7))
val () = ignore (IO.writeVec (outfd, Word8VectorSlice.full (Byte.stringToBytes "x")))
val () = while Array.exists (fn s => s = "") ends do OS.Process.sleep (Time.fromMilliseconds 1)
val () = Array.app say ends
val () = say "over"
