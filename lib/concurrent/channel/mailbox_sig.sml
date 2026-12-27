(* Channels with all the room that is wanted: who sends never waits.

   Values come out in the order they went in, and those who wait for one are
   served in the order they came. Nothing holds back a fiber that sends faster
   than others receive, and what waits in the mailbox is kept until then; where
   that matters a `BUFFER` has a bound.

   A fiber that waits here is interrupted as one that waits at a `CHANNEL` is.
   In a function that foreign code has called back any operation may raise `Fail`,
   as there, and `send` and `tryReceive` too, which wait for nobody elsewhere: it
   has done nothing then. A `send` that always succeeds there is that of an
   `Actor` (`concurrent/actor`).

   Area: Concurrency

   Status: extension

   See also: `BUFFER`, `CHANNEL` *)
signature MAILBOX =
sig
  (* A mailbox of values of type `'a`, which any number of fibers send to and
     receive from. *)
  type 'a mailbox

  (* `new ()` is a mailbox with nothing in it. *)
  val new : unit -> 'a mailbox

  (* `send (m, x)` puts `x` in `m`. It does not wait.

     Raises: `Fail` in a function that foreign code has called back, where
     another fiber is in the middle of an operation on `m`; `x` was not put in
     then.

     Example: `let val m = new () in send (m, 1); send (m, 2); (receive m,
     receive m) end = (1, 2)` *)
  val send : 'a mailbox * 'a -> unit

  (* `receive m` takes the first value out of `m`, once there is one.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits; no
     value was taken then. *)
  val receive : 'a mailbox -> 'a

  (* `receiveUntil (m, t)` is `SOME` of the first value of `m`, taken out, and
     `NONE` where the clock of `Runtime.clock` reaches `t` before there is one.

     A value that is there is taken though the time has passed.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits; no
     value was taken then.

     Example: `let val m = new () in send (m, 1); (receiveUntil (m,
     Time.zeroTime), receiveUntil (m, Time.zeroTime)) end = (SOME 1, NONE)` *)
  val receiveUntil : 'a mailbox * Time.time -> 'a option

  (* `tryReceive m` is `SOME` of the first value of `m`, taken out, and `NONE`
     where it is empty.

     Example: `tryReceive (new () : int mailbox) = NONE` *)
  val tryReceive : 'a mailbox -> 'a option
end
