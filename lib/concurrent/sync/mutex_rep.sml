(* A mutex as this library's own structures have it: a word, and the line of
   who waits for it, which a lock guards.

   Who finds the word free, or lets it go with nobody waiting, does it in one
   step on the word and takes no lock. Who does not find it free says under the
   lock that it is wanted, and from then on the one who lets it go has to take
   the lock, under which it hands the mutex to the first in line: the word stays
   as it is, so nobody comes in between. *)
structure MutexRep =
struct
  datatype state = Free | Held | Wanted   (* held, and somebody may be in line *)
  datatype mutex = Mutex of {state : state Atomic.t, lock : Lock.lock, waiting : unit Fiber.wait Line.line}

  fun new () = Mutex {state = Atomic.new Free, lock = Lock.new (), waiting = Line.new ()}
  fun swap (state, from, to) =
    let val seen = Atomic.ticket state
    in Atomic.value seen = from andalso Atomic.compareAndSet (state, seen, to) end
  fun take (Mutex {state, ...}) = swap (state, Free, Held)
  fun held (Mutex {state, ...}) = Atomic.get state <> Free

  (* false where nobody holds it *)
  fun leaveWanted (Mutex {state, lock, waiting}) =
    let
      fun next () =
        case Line.take waiting of
          NONE => Atomic.set (state, Free)
        | SOME w => if Fiber.unpark (w, ()) then () else next ()
      val was = Lock.mask ()
      val () = Lock.acquire (lock, was)
      val held = Atomic.get state <> Free
    in if held then next () else (); Lock.release lock; Lock.unmask was; held end
  (* let go where nobody wants it *)
  fun leaveAlone (Mutex {state, ...}) = swap (state, Held, Free)
  fun leave m = leaveAlone m orelse leaveWanted m

  (* With the mask on, and on again as it returns: the caller holds the mutex.
     Where an exception comes in place of that, the mask is given back as
     `was`, and the mutex, had it been handed over by then, handed on. *)
  fun enterWanted (m as Mutex {state, lock, waiting}, was) =
    (Lock.acquire (lock, was);
     case Atomic.exchange (state, Wanted) of
       Free => Lock.release lock
     | _ =>
         let val w = Fiber.wait () val place = Line.place ()
         in
           Line.add (waiting, w, place);
           Lock.release lock;
           case Line.hold (w, NONE, place, was) of
             (_, NONE) => ()
           | (given, SOME e) => (if isSome given then ignore (leave m) else (); Lock.unmask was; raise e)
         end)
  fun enter (m, was) = if take m then () else enterWanted (m, was)
end
