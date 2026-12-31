(* The library's lock among several workers: whoever has it is alone. Sixteen
   fibers count in a plain cell while they have the lock, and some give up
   their turn with it, so that others wait in its line; some only try it, and
   some are interrupted as they wait, and leave the line. Then two that meet
   before each time that they take it, so that one often comes as the other takes
   it or gives it back. No count is lost, and nobody is left waiting for a lock
   that is free. And a fiber that nothing can wake goes with a collection, but
   the lock that it had stays held: nobody is let in to what it left half done. *)
exception Blocked and Own
val lock = ref 0 and cell = ref 0
val take = _prim "lock_take" : int ref * (exn * exn) -> unit
val try = _prim "lock_try" : int ref -> bool
val give = _prim "lock_give" : int ref -> unit
val fibers = 16 and times = 2000
val counted = Atomic.new 0 and left = Atomic.new fibers and all : unit Fiber.wait = Fiber.wait ()
fun counts turn = let val n = !cell in if turn then Fiber.yield () else (); cell := n + 1; give lock; ignore (Atomic.fetchAdd (counted, 1)) end
fun one (i, k) =
  if k = times then if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (all, ())) else ()
  else
    ((case (i + k) mod 8 of
        0 => if try lock then counts false else Fiber.yield ()
      | r => (take (lock, (Blocked, Own)); counts false))
     handle SML90.Interrupt => ();   (* (as it waited: it does not have the lock) *)
     one (i, k + 1))
(* one that holds it over its turns, and is not interrupted *)
fun slow k = if k = times then ignore (Atomic.fetchAdd (left, ~1) = 1 andalso Fiber.unpark (all, ())) else (take (lock, (Blocked, Own)); counts true; slow (k + 1))
val all' = List.tabulate (fibers, fn i => Fiber.spawn (fn () => if i mod 4 = 3 then slow 0 else one (i, 0)))
fun cuts k = if Atomic.get left = 0 then () else
  (List.app (fn i => if i mod 4 = 3 then () else Fiber.interrupt (List.nth (all', i))) [k mod fibers, (k + 5) mod fibers]; Fiber.yield (); cuts (k + 1))
val cutter = Fiber.spawn (fn () => cuts 0)
val () = Fiber.park all

val here = Atomic.new 0 and twice = ref 0 and over : unit Fiber.wait = Fiber.wait () and gone = Atomic.new 2
val meetings = 5000
fun await (n, tries) = if Atomic.get here >= n then () else (if tries mod 200 = 0 then Fiber.yield () else (); await (n, tries + 1))
fun delay n = if n = 0 then () else delay (n - 1)
fun meets who k =
  if k = meetings then if Atomic.fetchAdd (gone, ~1) = 1 then ignore (Fiber.unpark (over, ())) else ()
  else
    (ignore (Atomic.fetchAdd (here, 1)); await (2 * (k + 1), 1);
     delay (if who then k mod 5 else k div 5 mod 5);
     take (lock, (Blocked, Own)); twice := !twice + 1; delay (k div 25 mod 40); give lock;
     meets who (k + 1))
val () = List.app (fn who => ignore (Fiber.spawn (fn () => meets who 0))) [true, false]
val () = Fiber.park over
val () = if !twice = 2 * meetings then () else print ("LOST of those that meet: " ^ Int.toString (2 * meetings - !twice) ^ "\n")
val () = print ((if !cell = Atomic.get counted then "every count is there" else "LOST: " ^ Int.toString (!cell) ^ " of " ^ Int.toString (Atomic.get counted))
                ^ ", and the lock is " ^ (if !lock = 0 then "free" else "WRONG") ^ "\n")

val stat = _prim "fiber_stat" : int -> int
val collected = 4
val lost = ref 0 and has = Atomic.new false and heard = Atomic.new false
fun until f = if f () then () else (Fiber.yield (); until f)
val was = stat collected
val () = ignore (Fiber.spawn (fn () => (take (lost, (Blocked, Own)); Atomic.set (has, true); Fiber.park (Fiber.wait () : unit Fiber.wait))))
val () = until (fn () => Atomic.get has)
val () = until (fn () => (Runtime.collect (); stat collected > was))
val waits = Fiber.spawn (fn () => (take (lost, (Blocked, Own)); print "WRONG: the lock was given on\n") handle SML90.Interrupt => Atomic.set (heard, true))
val () = (Fiber.yield (); Runtime.collect ())
val () = until (fn () => (Fiber.interrupt waits; Atomic.get heard))
val () = print ("a lock whose fiber has gone stays held: " ^ Bool.toString (not (try lost)) ^ "\n")
