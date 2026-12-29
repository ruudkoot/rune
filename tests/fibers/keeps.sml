(* A fiber that nothing can wake is dropped by a collection, and what it has
   locked stays locked (docs/runtime.md, The library's locks): who waits for it
   waits, whether or not a collection came, and is told so once nothing else
   can run. Here a stream's reader waits for what nobody gives, with the
   stream's lock; another fiber wants a line of the stream; a third goes on. *)
structure P = Posix.Process
fun reader () = TextPrimIO.RD
  {name = "waits", chunkSize = 16, readVec = SOME (fn _ => (Fiber.park (Fiber.wait () : string Fiber.wait))), readArr = NONE, readVecNB = NONE, readArrNB = NONE,
   block = NONE, canInput = NONE, avail = fn () => NONE, getPos = NONE, setPos = NONE, endPos = NONE, verifyPos = NONE, close = fn () => (), ioDesc = NONE}
fun case' collects =
  let
    val ins = TextIO.mkInstream (TextIO.StreamIO.mkInstream (reader (), ""))
    val got = Atomic.new false and over : unit Fiber.wait = Fiber.wait ()
    fun wants () = (ignore (TextIO.inputLine ins); Atomic.set (got, true))
    val _ = Fiber.spawn wants
    fun turns n = if n = 0 then () else (Fiber.yield (); turns (n - 1))
    val () = OS.Process.sleep (Time.fromMilliseconds 20)
    val _ = Fiber.spawn wants
    val () = OS.Process.sleep (Time.fromMilliseconds 20)
    val () = if collects then (Runtime.collect (); Runtime.collect ()) else ()
    val _ = Fiber.spawn (fn () => (turns 100; ignore (Fiber.unpark (over, ()))))
    val () = Fiber.park over
    val () = print ("a third goes on, " ^ (if Atomic.get got then "WRONG" else "the others wait") ^ "\n")
  in Fiber.park (Fiber.wait () : unit Fiber.wait) end
fun child collects =
  case P.fork () of
    NONE => (case' collects; P.exit 0w0)
  | SOME pid => (case #2 (P.waitpid (P.W_CHILD pid, [])) of P.W_EXITSTATUS w => "exited " ^ Word8.toString w | _ => "WRONG")
val () = List.app (fn (what, collects) => print (what ^ ": " ^ child collects ^ "\n")) [("without a collection", false), ("with one", true)]
