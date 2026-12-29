(* Times (runtime/fiber.c, waits_for_time): a fiber that sleeps, and one that
   waits for a value until a time, leave the machine to the others and wake
   in the order of their times. Every line is so however slow the machine is,
   but for a bound on the sum of what overlaps, which is generous, and on
   several workers (runevm --workers=N) for that order, which is of one
   worker's: each has the times of the fibers that it ran. *)
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
fun say s = print (s ^ "\n")
fun yes (name, b) = say (name ^ ": " ^ Bool.toString b)
val ms = Time.fromMilliseconds
fun after n = Time.+ (Runtime.clock (), ms n)
fun fresh k = List.tabulate (k, fn i => i)   (* made where it is called, so that a collection moves it *)
fun total l = List.foldl op + 0 l
fun shown NONE = "none" | shown (SOME n) = Int.toString n

(* so many fibers do f, and this one waits until the last is over *)
fun together (n, f) =
  let
    val left = Atomic.new n and all : unit Fiber.wait = Fiber.wait ()
    fun one i () = (f i; if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (all, ())) else ())
  in List.app (fn i => ignore (Fiber.spawn (one i))) (List.tabulate (n, fn i => i)); Fiber.park all end

(* alone, before any fiber was made: in place *)
val start = Runtime.clock ()
val w : int Fiber.wait = Fiber.wait ()
val got = Fiber.parkUntil (w, after 20)
val () = yes ("alone, until a time: " ^ shown got, Time.>= (Time.- (Runtime.clock (), start), ms 20) andalso not (Fiber.unpark (w, 1)))
val () = OS.Process.sleep (ms 1)

(* a hundred that sleep the same time sleep it at once *)
val start = Runtime.clock ()
val () = together (100, fn _ => OS.Process.sleep (ms 60))
val took = Time.- (Runtime.clock (), start)
val () = yes ("a hundred slept", Time.>= (took, ms 60) andalso Time.< (took, ms 3000))
val () = yes ("nothing is waited for", stat outside = 0)

(* in the order of their times, whatever the order they began in. Those whose
   time had come before all had begun say nothing of that order: again, later.
   A turn may end between a fiber's wake and the line that says so, which puts
   it behind those that woke with it; and where the clock's ticks are long, as
   on Windows, the turns are asked for as the times come, on the same tick, and
   it is so every time. A tick has one turn to ask for, and here there are few *)
fun kept l =
  let fun longest (x, runs) = (x, 1 + List.foldl (fn ((y, k), m) => if y < x then Int.max (k, m) else m) 0 runs) :: runs
  in List.foldl (fn ((_, k), m) => Int.max (k, m)) 0 (List.foldl longest [] l) end
fun all (n, l) =
  length l = n andalso List.all (fn i => List.exists (fn j => i = j) l) (fresh n) andalso (Fiber.workers () > 1 orelse kept l >= n - 3)
fun ordered lead =
  let
    val n = 40
    val base = after lead
    val woke = Atomic.new [] and late = ref false
    fun wakes i = let val k = Atomic.ticket woke in if Atomic.compareAndSet (woke, k, i :: Atomic.value k) then () else wakes i end
    fun time i = Time.+ (base, Time.fromMicroseconds (IntInf.fromInt (700 * (i * 17 mod n))))
    fun one i =
      let val w : int Fiber.wait = Fiber.wait ()
      in
        if Time.>= (Runtime.clock (), base) then late := true else ();
        case Fiber.parkUntil (w, time i) of NONE => () | SOME _ => say "WRONG: a value nobody gave";
        if Time.< (Runtime.clock (), time i) then say "WRONG: too early" else ();
        wakes (i * 17 mod n)
      end
    val () = together (n, one)
  in if !late andalso lead < 60000 then ordered (4 * lead) else all (n, List.rev (Atomic.get woke)) end
(* (again where it was not so, on a machine with more to do than this) *)
fun soon k = ordered 30 orelse (k > 0 andalso soon (k - 1))
val () = yes ("in the order of their times", soon 20)

(* a value before the time, as it waits, after it, and to what is over *)
fun until (name, t, give) =
  let
    val out : int option Fiber.wait = Fiber.wait ()
    val its : int list Fiber.wait option ref = ref NONE
    val _ = Fiber.spawn (fn () =>
              let
                val w = Fiber.wait ()
                val () = its := SOME w
                val () = if give = 0 then ignore (Fiber.unpark (w, fresh 5)) else ()
                val got = Fiber.parkUntil (w, t ())
              in ignore (Fiber.unpark (out, Option.map total got)) end)
    fun begun () = (Fiber.yield (); if isSome (!its) then () else begun ())
    val () = begun ()
    val given = give = 1 andalso Fiber.unpark (valOf (!its), fresh 10)
    val got = Fiber.park out
    val again = Fiber.unpark (valOf (!its), fresh 11)
  in say (name ^ ": " ^ shown got ^ " " ^ Bool.toString given ^ " " ^ Bool.toString again ^ ", " ^ Int.toString (stat outside)) end
fun never () = after 1000000000
val () = until ("a value that was there", never, 0)
val () = until ("a value that was there, and a time that passed", fn () => Time.zeroTime, 0)
val () = until ("a value while it waits", never, 1)
val () = until ("no value", fn () => after 5, 2)
val () = until ("no value, and a time that passed", fn () => Time.- (Time.zeroTime, never ()), 2)

(* collections while fibers wait for a time alone, which nothing in the
   program holds, with values of theirs that move *)
val sums = Atomic.new 0
val () = together (20, fn i =>
          let val l = fresh (10 + i)
          in
            if i mod 2 = 0 then OS.Process.sleep (ms (5 + IntInf.fromInt i))
            else (case Fiber.parkUntil (Fiber.wait () : int Fiber.wait, after (5 + IntInf.fromInt i)) of NONE => () | SOME _ => say "WRONG: a value");
            Runtime.collect ();
            ignore (Atomic.fetchAdd (sums, total l))
          end)
val () = say ("through collections: " ^ Int.toString (Atomic.get sums))

(* one that sleeps wakes though another never has to wait *)
val woke = ref false
val _ = Fiber.spawn (fn () => (OS.Process.sleep (ms 10); woke := true))
fun busy () = if !woke then () else (Fiber.yield (); busy ())
val () = busy ()
val () = yes ("beside one that is always ready", !woke)

(* no time at all, and the past *)
val () = together (3, fn i => OS.Process.sleep (Time.fromReal (Real.fromInt (0 - i))))
val () = yes ("nothing is waited for", stat outside = 0)

(* a wait with a time refuses what one without does *)
fun raised f = (ignore (f ()); "no exception") handle Fail s => s
val old : int Fiber.wait = Fiber.wait ()
val new : int Fiber.wait = Fiber.wait ()
val () = say (raised (fn () => Fiber.parkUntil (old, never ())))
val () = say (shown (Fiber.parkUntil (new, after 1)))
val () = say (raised (fn () => Fiber.parkUntil (new, never ())))
val () = drain ()
val () = say (Int.toString (stat live) ^ " fiber is left")
(* one that sleeps does not keep the program, whose end is this one's *)
val _ = Fiber.spawn (fn () => (OS.Process.sleep (Time.fromSeconds 1000); say "WRONG: it slept"))
val () = drain ()
