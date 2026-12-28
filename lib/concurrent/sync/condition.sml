(* Condition: a line of fibers that each hold a mutex when they come and when
   they go.

   Implements: CONDITION *)
structure Condition :> CONDITION where type mutex = MutexRep.mutex =
struct
  structure M = MutexRep
  type mutex = M.mutex
  datatype condition = Condition of {lock : Lock.lock, waiting : unit Fiber.wait Line.line, count : Line.count}
  fun new () =
    let val waiting = Line.new ()
    in Condition {lock = Lock.new (), waiting = waiting, count = Line.count waiting} end

  fun serve (Condition {lock, waiting, ...}, all) =
    let
      fun next () =
        case Line.take waiting of
          NONE => ()
        | SOME w => if Fiber.unpark (w, ()) andalso not all then () else next ()
      val was = Lock.mask ()
    in Lock.acquire (lock, was); next (); Lock.release lock; Lock.unmask was end
  (* A fiber gets in line while it holds the mutex under which it looked. So
     who has held that mutex since sees it in the count, and who sees nobody
     has nobody to wake. *)
  fun signal (c as Condition {count, ...}) = if Line.none count then () else serve (c, false)
  fun broadcast (c as Condition {count, ...}) = if Line.none count then () else serve (c, true)

  (* in line before the mutex goes, and the mutex again before anything is
     raised; a signal that a fiber was given as an exception came to it goes to
     the next, and so does one after which an exception came before the mask
     goes, while the fiber waited for the mutex say *)
  fun sleep (c as Condition {lock, waiting, ...}, m, until) =
    let
      val () = if M.held m then () else raise Fail "Condition.wait: nobody holds the mutex"
      val was = Lock.mask ()
      val () = Lock.acquire (lock, was)
      val w = Fiber.wait () val place = Line.place ()
      val () = Line.add (waiting, w, place)
      val () = Lock.release lock
      (* A wait in a function that foreign code has called back raises an
         exception, and the mutex is to be this fiber's then. With one worker
         it has it again at once where nobody wanted it. From who did, or who
         takes it at another worker meanwhile, it would not come back, so the
         exception comes first: it is the yield's. *)
      val () =
        if Fiber.workers () = 1 andalso M.leaveAlone m then ()
        else (Fiber.yield () handle e => (Line.leave place; Lock.unmask was; raise e); ignore (M.leave m))
      val (given, raised) = Line.hold (w, until, place, was)
      val () = if isSome given andalso isSome raised then signal c else ()
    in
      M.enter (m, true);
      Lock.unmask was
        handle e => (ignore (Lock.mask ()); if isSome given andalso not (isSome raised) then signal c else (); Lock.unmask was; raise e);
      case raised of SOME e => raise e | NONE => isSome given
    end
  fun wait (c, m) = ignore (sleep (c, m, NONE))
  fun waitUntil (c, m, t) = sleep (c, m, SOME t)
end
