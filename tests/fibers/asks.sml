(* A fiber that an operation holds, and its wait (runtime/fiber.h,
   FIBER_ASKS): a value given to the wait of a fiber that is in an operation
   is kept with the fiber until it parks, and the place on its stack that a
   parked fiber's value goes to is the operation's. The operations are a
   write to a pipe that is full, a read of one that is empty, and a sleep;
   and what a fiber in an operation holds is alive though nothing in the
   program names the fiber. A sleep ends by the clock, however slowly this
   program runs: that the fiber is still in it is asked only where the time is
   not over. *)
val stat = _prim "fiber_stat" : int -> int
val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
fun say s = print (s ^ "\n")
fun fresh k = List.tabulate (k, fn i => i)   (* made where it is called, so that a collection moves it *)
fun total l = List.foldl op + 0 l
fun shown NONE = "none" | shown (SOME n) = Int.toString n

structure IO = Posix.IO
fun write (fd, s) = IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes s))
fun read (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
fun readAll (fd, n) = if n = 0 then "" else let val s = read (fd, n) in s ^ readAll (fd, n - size s) end
val big = 300000
(* n bytes of a text said again and again, made of few objects *)
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
val seed = CharVector.tabulate (996, fn i => Char.chr (97 + i mod 23))
fun long c = again (str c ^ seed, big)

(* each: begins (the fiber, up to where the operation holds it), and lets
   it go on (from outside the fiber); and whether it may be over by itself,
   begun after the time given *)
fun never (_ : Time.time) = false
val nap = Time.fromMilliseconds 50
val writes =
  ("a write to a full pipe", fn () =>
     let val {infd, outfd} = IO.pipe ()
     in {holds = fn () => Int.toString (write (outfd, long #"w")),
         frees = fn () => if readAll (infd, big) = long #"w" then () else say "WRONG: other bytes", ends = fn () => List.app IO.close [infd, outfd], over = never} end)
val reads =
  ("a read of an empty pipe", fn () =>
     let val {infd, outfd} = IO.pipe ()
     in {holds = fn () => read (infd, 100), frees = fn () => ignore (write (outfd, "some")), ends = fn () => List.app IO.close [infd, outfd], over = never} end)
val sleeps =
  ("a sleep", fn () => {holds = fn () => (OS.Process.sleep nap; "slept"), frees = fn () => (), ends = fn () => (),
                        over = fn since => Time.>= (Time.- (Runtime.clock (), since), nap)})

(* a value given to w by `give`, while the fiber is in the operation *)
fun case_ (collects, parks) (name, operation) =
  let
    val {holds, frees, ends, over} = operation ()
    val since = Runtime.clock ()
    val out : string Fiber.wait = Fiber.wait ()
    val its : int list Fiber.wait option ref = ref NONE
    val _ = Fiber.spawn (fn () =>
              let
                val kept = fresh 20
                val w = Fiber.wait ()
                val () = its := SOME w
                val did = holds ()
                val got = parks w
              in ignore (Fiber.unpark (out, did ^ ", " ^ got ^ ", kept " ^ Int.toString (total kept))) end)
    val () = drain ()
    val held = stat outside
    val given = Fiber.unpark (valOf (!its), fresh 10)
    val twice = Fiber.unpark (valOf (!its), fresh 11)
    val () = if collects then (Runtime.collect (); ignore (fresh 100)) else ()
    val still = stat outside
    val late = over since
    val () = frees ()
    val got = Fiber.park out
    val () = ends ()
  in
    say (name ^ ": " ^ got ^ "; " ^ Bool.toString given ^ " " ^ Bool.toString twice ^ ", "
         ^ (if held = 1 andalso still = 1 orelse late then "held" else "WRONG: " ^ Int.toString held ^ " " ^ Int.toString still))
  end
fun plain w = Int.toString (total (Fiber.park w))
fun timed w = shown (Option.map total (Fiber.parkUntil (w, Time.+ (Runtime.clock (), Time.fromSeconds 1000))))
fun past w = shown (Option.map total (Fiber.parkUntil (w, Time.zeroTime)))
val () = List.app (fn how => List.app (case_ how) [writes, reads, sleeps])
                  [(false, plain), (true, plain), (false, timed), (true, timed), (true, past)]

(* a value that is not there when the operation is over is waited for then *)
val () =
  let
    val {infd, outfd} = IO.pipe ()
    val out : string Fiber.wait = Fiber.wait () and its : int list Fiber.wait option ref = ref NONE
    val _ = Fiber.spawn (fn () =>
              let val w = Fiber.wait () val () = its := SOME w val s = read (infd, 10)
              in ignore (Fiber.unpark (out, s ^ " " ^ Int.toString (total (Fiber.park w)))) end)
    val () = drain ()
    val _ = write (outfd, "later")
    fun until () = if stat outside = 0 then drain () else (Fiber.yield (); until ())
    val () = until ()
    val () = Runtime.collect ()
    val a = Fiber.unpark (valOf (!its), fresh 10)
    val got = Fiber.park out
  in IO.close infd; IO.close outfd; say (got ^ " " ^ Bool.toString a) end
