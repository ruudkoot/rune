(* Two fibers that hand to and fro for ever, each waking the other as it
   parks, and what else there is to run or to hear of (docs/runtime.md, Where a
   task waits its turn and Interrupts and fibers). The next of the two is always
   in the worker's own slot, which it asks first. Every worker has such a pair,
   and all the same the others come to their turns: one that says each time that
   another may run, more than a worker's own queue holds, and one that sleeps.
   Then the user's interrupt, which the first worker is to find, while all
   workers but one are in a call of C's or wait for one: with a pair on the one
   that is left, and with a fiber there that sleeps again and again. No turn is
   ended by the clock here (--quantum=0): what a pair would keep waiting it
   keeps waiting for ever. A build without the foreign functions has no worker
   in C. Named libc.so.6, so for this system alone. *)
structure R = RuneForeign
structure P = Posix
val n = Fiber.workers ()
fun upto k = List.tabulate (k, fn i => i)
fun milliseconds k = Time.fromMilliseconds (Int.toLarge k)
fun from t = Time.+ (Runtime.clock (), t)
fun past t = Time.> (Runtime.clock (), t)
fun wrong what = (print ("WRONG: " ^ what ^ "\n"); OS.Process.exit OS.Process.failure)
fun waits c = if c () then () else (Fiber.yield (); waits c)
(* a pair until `over`, which counts its times in `count`; `late` is called when that takes longer than `most` *)
fun pair {over, count, most, late} =
  let
    val a : unit Fiber.wait list ref = ref [] and b : unit Fiber.wait list ref = ref []
    val until = from most
    fun wakes other = List.app (fn w => ignore (Fiber.unpark (w, ()))) other
    fun side (mine, other) k =
      if over () then wakes (!other)
      else
        let
          val () = if k mod 4096 = 0 andalso past until then late () else ()
          val w = Fiber.wait () and next = !other
        in mine := [w]; Atomic.set (count, k); wakes next; Fiber.park w; side (mine, other) (k + 1) end
    fun second () =
      let val w = Fiber.wait ()
      in b := [w]; ignore (Fiber.spawn (fn () => side (a, b) 1)); Fiber.park w; side (b, a) 1 end
  in ignore (Fiber.spawn second) end

(* the turns of others *)
val left = Atomic.new 3
val counts = List.map (fn _ => Atomic.new 0) (upto n)
val () = List.app (fn c => pair {over = fn () => Atomic.get left = 0, count = c, most = Time.fromSeconds 60, late = fn () => wrong "a pair keeps the others waiting"}) counts
val () = waits (fn () => List.all (fn c => Atomic.get c > 1000) counts)
val many = 700
val all : unit Fiber.wait = Fiber.wait ()
fun done () = if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (all, ())) else ()
val ended = Atomic.new 0
val () = List.app (fn _ => ignore (Fiber.spawn (fn () => if Atomic.fetchAdd (ended, 1) = many - 1 then done () else ()))) (upto many)
val _ = Fiber.spawn (fn () => (List.app (fn _ => OS.Process.sleep (milliseconds 1)) (upto 5); done ()))
val () = List.app (fn _ => Fiber.yield ()) (upto 1000)
val () = done ()
(* (this one waits, so that a worker with nothing to run takes the oldest of another's queue: two pairs there would keep that waiting) *)
val () = Fiber.park all
val () = print "beside a pair on each worker the others had their turns\n"

(* The user's interrupt: whether it is raised while the others are in C *)
(* (the call is prepared before any is made: of those that are not declared `blocking` one is under way at a time) *)
val read =
  if n > 1 andalso R.available () then
    SOME (R.prepare {symbol = R.symbol (R.openLibrary "libc.so.6", "read"), abi = 0, result = R.SInt64, arguments = [R.SInt32, R.Pointer, R.UInt64]})
  else NONE
val me = P.ProcEnv.getpid ()
fun interrupted busy =
  let
    val {infd = empty, outfd = full} = P.IO.pipe ()
    val calls = Atomic.new 0 and returned = Atomic.new 0 and away = if isSome read then n - 1 else 0
    fun call read space () =
      let
        val () = ignore (Atomic.fetchAdd (calls, 1))
        val _ = R.invoke (read, [R.Signed (Int64.fromLarge (SysWord.toLargeInt (P.FileSys.fdToWord empty))), R.Address (SOME space), R.Unsigned 0w1])
      in ignore (Atomic.fetchAdd (returned, 1)) end
    val () = case read of NONE => () | SOME r => List.app (fn space => ignore (Fiber.spawn (call r space))) (List.map (fn _ => R.allocate 0w8) (upto away))
    val () = waits (fn () => Atomic.get calls = away)
    val soon = from (milliseconds 5)
    val () = waits (fn () => past soon)
    val asked = Atomic.new false and had = Atomic.new false and lost = Atomic.new false and count = Atomic.new 0
    val all : unit Fiber.wait = Fiber.wait ()
    fun catches () = (ignore (Runtime.catchInterrupt ()); Atomic.set (asked, true); Fiber.park (Fiber.wait ()))
                     handle SML90.Interrupt => (Atomic.set (had, true); ignore (Fiber.unpark (all, ())))
    val _ = Fiber.spawn catches
    val () = waits (fn () => Atomic.get asked)
    fun back () = List.app (fn _ => ignore (P.IO.writeVec (full, Word8VectorSlice.full (Word8Vector.fromList [0w1])))) (upto away)
    val () = busy {over = fn () => Atomic.get had orelse Atomic.get lost, count = count, most = Time.fromSeconds 1,
                   late = fn () => if Atomic.exchange (lost, true) then () else back ()}
    val () = waits (fn () => Atomic.get count > 10)
    val () = P.Process.kill (P.Process.K_PROC me, P.Signal.int)
    val () = Fiber.park all
    val () = if Atomic.get lost then () else back ()
    val () = waits (fn () => Atomic.get returned = away)
  in P.IO.close empty; P.IO.close full; not (Atomic.get lost) end
fun sleeper {over, count, most, late} =
  let
    val until = from most
    fun go k = if over () then () else (if past until then late () else (); OS.Process.sleep (milliseconds 1); Atomic.set (count, k); go (k + 1))
  in ignore (Fiber.spawn (fn () => go 1)) end
(* (one that a worker finds on its way into C, where nobody knows that it is not yet, comes to its fiber as that worker is back) *)
fun rounds (what, busy) =
  if length (List.filter (fn _ => not (interrupted busy)) (upto 8)) < 2 then () else wrong (what ^ " keeps the interrupt waiting")
val () = rounds ("a pair", pair)
val () = rounds ("a worker that sleeps", sleeper)
val () = print "and the interrupts were raised, whoever was in C\n"
