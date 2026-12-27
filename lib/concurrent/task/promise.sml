(* Promise: a cell written once, and the line of who waits for that. It is read
   without the lock, and written under it, so that nobody gets in line after
   those in it were served.

   Implements: PROMISE *)
structure Promise :> PROMISE =
struct
  structure O = Outcome
  datatype 'a promise =
    Promise of {state : 'a O.outcome option Atomic.t, lock : Lock.lock, waiting : 'a O.outcome Fiber.wait Line.line}
  exception Twice

  fun new () = Promise {state = Atomic.new NONE, lock = Lock.new (), waiting = Line.new ()}
  fun settle (Promise {state, lock, waiting}, outcome) =
    let
      fun serve () = case Line.take waiting of NONE => () | SOME w => (ignore (Fiber.unpark (w, outcome)); serve ())
      val was = Lock.mask ()
      val () = Lock.acquire (lock, was)
      val first = not (isSome (Atomic.get state))
    in
      if first then (Atomic.set (state, SOME outcome); serve ()) else ();
      Lock.release lock;
      Lock.unmask was;
      first
    end
  fun fulfil (p, x) = if settle (p, O.Value x) then () else raise Twice
  fun break (p, e) = if settle (p, O.Raised e) then () else raise Twice
  fun async f =
    let val p = new ()
    in ignore (Fiber.spawn (fn () => ignore (settle (p, O.of' f)))); p end

  fun poll (Promise {state, ...}) = Option.map O.get (Atomic.get state)
  (* `there` of the outcome, or what `park` makes of a wait in line for it *)
  fun outcome (Promise {state, lock, waiting}, there, park) =
    case Atomic.get state of
      SOME outcome => there outcome
    | NONE =>
        let
          val was = Lock.mask ()
          val () = Lock.acquire (lock, was)
        in
          case Atomic.get state of
            SOME outcome => (Lock.release lock; Lock.unmask was; there outcome)
          | NONE =>
              let val w = Fiber.wait () val place = Line.place ()
              in Line.add (waiting, w, place); Lock.release lock; park (w, place, was) end
        end
  fun await p = O.get (outcome (p, fn x => x, Line.park))
  fun awaitUntil (p, t) = Option.map O.get (outcome (p, SOME, fn (w, place, was) => Line.parkUntil (w, t, place, was)))
end
