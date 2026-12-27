(* Channels with room for so many values: who sends waits only while the buffer
   is full, and who receives only while it is empty.

   Values come out in the order they went in, and those who wait are served in
   the order they came. The room is what keeps a fiber that makes values from
   running ahead of one that uses them by more than that.

   A fiber that waits here is interrupted as one that waits at a `CHANNEL` is,
   and in a function that foreign code has called back any operation may raise
   `Fail`, as there.

   Area: Concurrency

   Status: extension

   See also: `CHANNEL`, `MAILBOX` *)
signature BUFFER =
sig
  (* A buffer of values of type `'a`, which any number of fibers send to and
     receive from. *)
  type 'a buffer

  (* `new n` is a buffer with room for `n` values, and nothing in it. It
     takes the room when the first value is sent.

     Raises: `Size` where `n` is below 1 or above `Array.maxLen`. A channel
     without room is a `Channel.channel`. *)
  val new : int -> 'a buffer

  (* `send (b, x)` puts `x` in `b`, once there is room for it.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits; `x` was
     not put in then.

     Raises: `Size` where `x` is the first value and the heap has no room for as
     many as `b` is to hold. Nothing was put in then, and the next `send` tries
     again.

     Example: `let val b = new 2 in send (b, 1); send (b, 2); (receive b,
     receive b) end = (1, 2)` *)
  val send : 'a buffer * 'a -> unit

  (* `receive b` takes the first value out of `b`, once there is one. The
     buffer may keep the value reachable until another takes its place.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits; no
     value was taken then. *)
  val receive : 'a buffer -> 'a

  (* `trySend (b, x)` puts `x` in `b` and is `true` where there is room now,
     and is `false` where there is none.

     Raises: `Size` where `send` does.

     Example: `let val b = new 1 in (trySend (b, 1), trySend (b, 2), receive b)
     end = (true, false, 1)` *)
  val trySend : 'a buffer * 'a -> bool

  (* `tryReceive b` is `SOME` of the first value of `b`, taken out, and `NONE`
     where it is empty.

     Example: `let val b = new 1 val none = tryReceive b in send (b, 1); (none,
     tryReceive b) end = (NONE, SOME 1)` *)
  val tryReceive : 'a buffer -> 'a option
end
