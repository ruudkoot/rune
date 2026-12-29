(* Fibers that sleep beside fibers that compute, which say nowhere that
   another may run (docs/runtime.md, Turns): a time that comes ends the turn
   of whoever has it, at the latest a quantum later, and where every fiber
   sleeps the worker does too, and is not asked for a turn. What is printed
   holds in every order. Without turns that end so the program never ends. *)
fun say s = print (s ^ "\n")
val ms = Time.fromMilliseconds
fun fib n = if n < 2 then n else fib (n - 1) + fib (n - 2)

(* n fibers do f, and this one waits until the last is over *)
fun together (n, f) =
  let
    val left = Atomic.new n and all : unit Fiber.wait = Fiber.wait ()
    fun one i () = (f i; if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (all, ())) else ())
  in List.app (fn i => ignore (Fiber.spawn (one i))) (List.tabulate (n, fn i => i)); Fiber.park all end

(* one that computes until another has slept *)
fun until flag = if Atomic.get flag then () else (ignore (fib 10); until flag)
val awake = Atomic.new false
val _ = Fiber.spawn (fn () => (OS.Process.sleep (ms 3); Atomic.set (awake, true)))
val () = until awake
val () = say "one that slept woke beside one that computes"

(* all of them asleep, then one awake that computes for long, again and again *)
val awake = Atomic.new 0
val _ = Fiber.spawn (fn () =>
          let fun go 0 = () | go k = (OS.Process.sleep (ms 1); ignore (Atomic.fetchAdd (awake, 1)); go (k - 1)) in go 20 end)
fun turns 20 = () | turns k = (OS.Process.sleep (ms (IntInf.fromInt (k mod 3))); ignore (fib 15); turns (k + 1))
val () = turns 0
fun rest () = if Atomic.get awake = 20 then () else (ignore (fib 10); rest ())
val () = rest ()
val () = say "and twenty times"

(* some that sleep, some that wait until a time, some that compute *)
val sum = Atomic.new 0
val () = together (12, fn i =>
          let
            fun go 0 = ()
              | go k =
                  ((case i mod 3 of
                      0 => OS.Process.sleep (ms 1)
                    | 1 => (case Fiber.parkUntil (Fiber.wait () : int Fiber.wait, Time.+ (Runtime.clock (), ms 2)) of NONE => () | SOME _ => say "WRONG: a value")
                    | _ => ());
                   ignore (Atomic.fetchAdd (sum, fib (10 + i mod 3)));
                   go (k - 1))
          in go 10 end)
val () = say ("what they made: " ^ Int.toString (Atomic.get sum))

(* all of them asleep for many quanta, then one more than there are workers,
   each of which computes until all have begun *)
val () = OS.Process.sleep (ms 60)
val begun = Atomic.new 0
val many = Fiber.workers () + 1
val () = together (many, fn _ =>
          let fun all () = if Atomic.get begun = many then () else (ignore (fib 10); all ())
          in ignore (Atomic.fetchAdd (begun, 1)); all () end)
val () = say "after a long sleep each had its turn"
