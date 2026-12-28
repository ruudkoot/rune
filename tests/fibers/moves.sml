(* An interrupt is its fiber's, wherever that runs by then. One fiber is
   interrupted again and again while it goes from worker to worker: it yields,
   and it waits for what others give it, and whoever has nothing to run takes
   it. Each interrupt comes to it once; to those beside it, which wait as it
   does and run where it has just run, none ever does, nor to the one that
   sends them. *)
val times = 2000
val over = Atomic.new false and wrong = Atomic.new 0 and had = Atomic.new 0
(* the waits that somebody is to end, one a place. The last of each is ended by
   who says that it is over, or by itself where it has seen that *)
val places = 4
val waits : unit Fiber.wait option Atomic.Array.array = Atomic.Array.array (places, NONE)
fun gives i = case Atomic.Array.exchange (waits, i, NONE) of SOME w => ignore (Fiber.unpark (w, ())) | NONE => ()
fun rests i =
  let val w = Fiber.wait ()
  in Atomic.Array.set (waits, i, SOME w); if Atomic.get over then gives i else (); Fiber.park w end

(* the one that is interrupted *)
fun one k = if k = times then () else (go k handle SML90.Interrupt => (ignore (Atomic.fetchAdd (had, 1)); one (k + 1)))
and go i = (if i mod 2 = 0 then Fiber.yield () else rests 0; go (i + 1))
val it = Fiber.spawn (fn () => one 0)

(* those beside it *)
val left = Atomic.new places and all : unit Fiber.wait = Fiber.wait ()
fun ends () = if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (all, ())) else ()
fun another f = f () handle SML90.Interrupt => ignore (Atomic.fetchAdd (wrong, 1))
fun beside i k =
  if Atomic.get over then ends ()
  else (another (fn () => (if k mod 3 = 0 then rests i else Fiber.yield (); gives ((i + k) mod places))); beside i (k + 1))
val () = List.app (fn i => ignore (Fiber.spawn (fn () => beside i 0))) (List.tabulate (places - 1, fn i => i + 1))

(* each once the one before was had *)
fun until k =
  case Int.compare (Atomic.get had, k) of
    LESS => (Fiber.yield (); until k)
  | EQUAL => ()
  | GREATER => (print "WRONG: one was had twice\n"; OS.Process.exit OS.Process.failure)
fun send k = if k = times then () else (Fiber.interrupt it; until (k + 1); send (k + 1))
val _ = Fiber.spawn (fn () => (another (fn () => send 0); Atomic.set (over, true); List.app gives (List.tabulate (places, fn i => i)); ends ()))
val () = Fiber.park all
val () = print (Int.toString (Atomic.get had) ^ " interrupts, " ^ Int.toString (Atomic.get wrong) ^ " of them had by another\n")
