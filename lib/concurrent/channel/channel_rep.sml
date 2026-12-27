(* A channel as this library's own structures have it: who waits on either
   side, and the number that a choice orders the locks of its channels by.
   Whoever waits has left a function that gives it what it waits for, and is
   false where it waits no more. Not both lines have somebody waiting, but for
   one fiber that offers both sides of a channel in one choice. *)
structure ChannelRep =
struct
  datatype 'a channel =
    Channel of {number : int, lock : Lock.lock,
                receivers : ('a -> bool) Line.line, senders : ('a * (unit -> bool)) Line.line}
  (* no two have one number: the addition raises Overflow past the last *)
  val numbers = Atomic.new (valOf Int.minInt)
  fun new () =
    Channel {number = Atomic.fetchAdd (numbers, 1), lock = Lock.new (), receivers = Line.new (), senders = Line.new ()}

  (* For who holds the lock: whether a fiber that waits to receive took x, and
     what one that waits to send had to give. Mostly nobody waits, which is
     asked where it is wanted. *)
  fun giveOne (receivers, x) =
    case Line.take receivers of
      NONE => false
    | SOME take => take x orelse giveOne (receivers, x)
  fun give (receivers, x) = not (Line.isEmpty receivers) andalso giveOne (receivers, x)
  fun getOne senders =
    case Line.take senders of
      NONE => NONE
    | SOME (x, taken) => if taken () then SOME x else getOne senders
  fun get senders = if Line.isEmpty senders then NONE else getOne senders
end
