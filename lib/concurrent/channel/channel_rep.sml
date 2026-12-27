(* A channel as this library's own structures have it: who waits on either
   side, and the number that a choice orders the locks of its channels by.
   Whoever waits has left its wait, or, in a choice, a function that gives it
   what it waits for, and is false where it waits no more. Not both lines have
   somebody waiting, but for one fiber that offers both sides of a channel in
   one choice. *)
structure ChannelRep =
struct
  datatype 'a receiver = Receives of 'a Fiber.wait | MayReceive of 'a -> bool
  datatype 'a sender = Sends of 'a * unit Fiber.wait | MaySend of 'a * (unit -> bool)
  datatype 'a channel =
    Channel of {number : int, lock : Lock.lock, receivers : 'a receiver Line.line, senders : 'a sender Line.line}
  (* no two have one number: the addition raises Overflow past the last *)
  val numbers = Atomic.new (valOf Int.minInt)
  fun new () =
    Channel {number = Atomic.fetchAdd (numbers, 1), lock = Lock.new (), receivers = Line.new (), senders = Line.new ()}

  (* For who holds the lock: whether a fiber that waits to receive took x, and
     what one that waits to send had to give. Mostly nobody waits, which is
     asked where it is wanted. *)
  fun giveOne (receivers, x) =
    case Line.take receivers of
      SOME (Receives w) => Fiber.unpark (w, x) orelse giveOne (receivers, x)
    | SOME (MayReceive take) => take x orelse giveOne (receivers, x)
    | NONE => false
  fun give (receivers, x) = not (Line.isEmpty receivers) andalso giveOne (receivers, x)
  fun getOne senders =
    case Line.take senders of
      SOME (Sends (x, w)) => if Fiber.unpark (w, ()) then SOME x else getOne senders
    | SOME (MaySend (x, taken)) => if taken () then SOME x else getOne senders
    | NONE => NONE
  fun get senders = if Line.isEmpty senders then NONE else getOne senders
end
