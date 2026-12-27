(* MVar: a cell that is full or empty, and two lines: who waits for a value
   while it is empty, and who waits to put one in while it is full.

   Implements: MVAR *)
structure MVar :> MVAR =
struct
  datatype 'a taker = Takes of 'a Fiber.wait | Reads of 'a Fiber.wait
  datatype 'a mvar =
    MVar of {lock : Lock.lock, value : 'a option ref,
             takers : 'a taker Line.line, putters : ('a * unit Fiber.wait) Line.line}
  fun make value = MVar {lock = Lock.new (), value = ref value, takers = Line.new (), putters = Line.new ()}
  fun empty () = make NONE
  fun new x = make (SOME x)

  (* For who holds the lock. x to those who wait to read a value and to the
     first who waits to take one, or into the cell, which is empty *)
  fun give (value, takers, x) =
    if Line.isEmpty takers then value := SOME x
    else
      case Line.take takers of
        NONE => value := SOME x
      | SOME (Reads w) => (ignore (Fiber.unpark (w, x)); give (value, takers, x))
      | SOME (Takes w) => if Fiber.unpark (w, x) then () else give (value, takers, x)
  (* the value was taken: the first who waits to put one in does, and nobody
     waits to take that, since the cell was full *)
  fun refill (value, putters) =
    if Line.isEmpty putters then value := NONE
    else
      case Line.take putters of
        NONE => value := NONE
      | SOME (x, w) => if Fiber.unpark (w, ()) then value := SOME x else refill (value, putters)

  fun take (MVar {lock, value, takers, putters}) =
    let val was = Lock.mask ()
    in
      Lock.acquire (lock, was);
      case !value of
        SOME x => (refill (value, putters); Lock.release lock; Lock.unmask was; x)
      | NONE =>
          let val w = Fiber.wait () val place = Line.place ()
          in Line.add (takers, Takes w, place); Lock.release lock; Line.park (w, place, was) end
    end
  fun read (MVar {lock, value, takers, ...}) =
    let val was = Lock.mask ()
    in
      Lock.acquire (lock, was);
      case !value of
        SOME x => (Lock.release lock; Lock.unmask was; x)
      | NONE =>
          let val w = Fiber.wait () val place = Line.place ()
          in Line.add (takers, Reads w, place); Lock.release lock; Line.park (w, place, was) end
    end
  fun put (MVar {lock, value, takers, putters}, x) =
    let val was = Lock.mask ()
    in
      Lock.acquire (lock, was);
      case !value of
        NONE => (give (value, takers, x); Lock.release lock; Lock.unmask was)
      | SOME _ =>
          let val w = Fiber.wait () val place = Line.place ()
          in Line.add (putters, (x, w), place); Lock.release lock; Line.park (w, place, was) end
    end

  fun tryTake (MVar {lock, value, putters, ...}) =
    let val was = Lock.mask () val () = Lock.acquire (lock, was) val x = !value
    in if isSome x then refill (value, putters) else (); Lock.release lock; Lock.unmask was; x end
  fun tryPut (MVar {lock, value, takers, ...}, x) =
    let val was = Lock.mask () val () = Lock.acquire (lock, was) val full = isSome (!value)
    in if full then () else give (value, takers, x); Lock.release lock; Lock.unmask was; not full end

  (* The value taken with the mask on, which is on again as it returns; and the
     exception that came as it was given. *)
  fun obtain (MVar {lock, value, takers, putters}, was) =
    (Lock.acquire (lock, was);
     case !value of
       SOME x => (refill (value, putters); Lock.release lock; (x, NONE))
     | NONE =>
         let val w = Fiber.wait () val place = Line.place ()
         in
           Line.add (takers, Takes w, place);
           Lock.release lock;
           case Line.hold (w, NONE, place, was) of
             (SOME x, raised) => (x, raised)
           | (NONE, raised) => (Lock.unmask was; raise valOf raised)
         end)
  (* The mask is on between the value and the handler that puts it back, on
     either side of `f`, and while one is put back. *)
  fun modify (m, f) =
    let
      val was = Lock.mask ()
      val (x, raised) = obtain (m, was)
      val y = (Lock.unmask was;
               case raised of SOME e => raise e | NONE => ();
               let val y = f x in ignore (Lock.mask ()); y end)
              handle e => (ignore (Lock.mask ()); put (m, x); Lock.unmask was; raise e)
    in put (m, y); Lock.unmask was end
end
