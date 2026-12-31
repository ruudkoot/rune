(* What a fiber does that waits for a lock whose holder's turn was ended
   (tests/runner/concurrent.sml, `waiting`): this fiber takes a lock and makes N
   calls before it lets it go, each of which may end its turn, and another wants
   it meanwhile, by HOW: `lock`, as Lock.acquire does; `yields`, a look and the
   turn given away, which is the least that it can do; `spins`, looks alone,
   which it is not to do. Prints N. *)
val (how, n) = case CommandLine.arguments () of [how, n] => (how, valOf (Int.fromString n)) | _ => raise Fail "waiting HOW N"
val lock = Lock.new () and free = Atomic.new false and over = Atomic.new false
fun yields () = if Atomic.get free then () else (Fiber.yield (); yields ())
fun spins () = if Atomic.get free then () else spins ()
fun wait "lock" = (Lock.acquire (lock, false); Lock.release lock)
  | wait "yields" = yields ()
  | wait _ = spins ()
fun held (0, sum) = sum | held (k, sum) = held (k - 1, sum + 1)
val was = Lock.mask ()
val () = Lock.acquire (lock, was)
val _ = Fiber.spawn (fn () => (wait how; Atomic.set (over, true)))
val sum = held (n, 0)
val () = (Atomic.set (free, true); Lock.release lock; Lock.unmask was)
fun until () = if Atomic.get over then () else (Fiber.yield (); until ())
val () = (until (); print (Int.toString sum ^ "\n"))
