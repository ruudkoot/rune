(* Buffer: a channel with room, a circle of values in an array.

   Implements: BUFFER *)
structure Buffer :> BUFFER =
struct
  datatype 'a buffer =
    Buffer of {capacity : int, lock : Lock.lock,
               items : 'a array ref,   (* of no element until the first is put in *)
               first : int ref, count : int ref,
               receivers : 'a Fiber.wait Line.line, senders : ('a * unit Fiber.wait) Line.line}
  fun new capacity =
    if capacity < 1 orelse capacity > Array.maxLen then raise Size
    else Buffer {capacity = capacity, lock = Lock.new (), items = ref (Array.fromList []), first = ref 0, count = ref 0,
                 receivers = Line.new (), senders = Line.new ()}

  (* For who holds the lock. The value goes to who waits for one, where the
     buffer is empty, or into it: false where it is full *)
  fun giveOne (receivers, x) =
    case Line.take receivers of
      NONE => false
    | SOME w => Fiber.unpark (w, x) orelse giveOne (receivers, x)
  fun give (receivers, x) = not (Line.isEmpty receivers) andalso giveOne (receivers, x)
  fun put (Buffer {capacity, items, first, count, receivers, ...}, x) =
    if !count = capacity then false
    else if !count = 0 andalso give (receivers, x) then true
    else
      let val last = !first + !count
      in
        if Array.length (!items) = 0 then items := Array.array (capacity, x)
        else Array.update (!items, if last >= capacity then last - capacity else last, x);
        count := !count + 1;
        true
      end
  (* the first value out of the buffer, and the first of who waits to put one
     in, let in *)
  fun get (Buffer {capacity, items, first, count, senders, ...}) =
    let
      val at = !first
      val x = Array.sub (!items, at)
      (* who waits to put one in puts it where that was, else there is one less *)
      fun next () =
        case Line.take senders of
          NONE => count := !count - 1
        | SOME (y, w) => if Fiber.unpark (w, ()) then Array.update (!items, at, y) else next ()
    in
      first := (if at + 1 = capacity then 0 else at + 1);
      if Line.isEmpty senders then count := !count - 1 else next ();
      x
    end

  fun send (b as Buffer {lock, senders, ...}, x) =
    let val was = Lock.mask ()
    in
      Lock.acquire (lock, was);
      if put (b, x) then (Lock.release lock; Lock.unmask was)
      else
        let val w = Fiber.wait () val place = Line.place ()
        in Line.add (senders, (x, w), place); Lock.release lock; Line.park (w, place, was) end
    end
  fun receive (b as Buffer {lock, count, receivers, ...}) =
    let val was = Lock.mask ()
    in
      Lock.acquire (lock, was);
      if !count > 0 then let val x = get b in Lock.release lock; Lock.unmask was; x end
      else
        let val w = Fiber.wait () val place = Line.place ()
        in Line.add (receivers, w, place); Lock.release lock; Line.park (w, place, was) end
    end
  fun trySend (b as Buffer {lock, ...}, x) =
    let val was = Lock.mask () val () = Lock.acquire (lock, was) val done = put (b, x)
    in Lock.release lock; Lock.unmask was; done end
  fun tryReceive (b as Buffer {lock, count, ...}) =
    let val was = Lock.mask () val () = Lock.acquire (lock, was) val x = if !count > 0 then SOME (get b) else NONE
    in Lock.release lock; Lock.unmask was; x end
end
