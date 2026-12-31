(* A fiber that others send messages to, and that does one after the other what
   they say.

   What an actor keeps is its own, so nothing guards it:

       datatype message = Add of int | Total of int -> unit
       val counter =
         spawn (fn self =>
           let
             fun go n =
               case receive self of
                 Add i => go (n + i)
               | Total reply => (reply n; go n)
           in go 0 end)
       val () = send (counter, Add 1)
       (* an answer, by a function that gives it to whoever asked *)
       val total =
         let val w = Fiber.wait ()
         in send (counter, Total (fn n => ignore (Fiber.unpark (w, n)))); Fiber.park w end

   The messages of one fiber come in the order in which it sent them. They come
   as they are, and not as copies: what is changed after it was sent is changed
   for both. Nothing holds back a fiber that sends faster than an actor
   receives.

   A `Mailbox` of `concurrent/channel` is the same without the fiber, and any
   fiber may receive from it; this one takes no lock. So `send` is what a function
   that foreign code has called back can always do: it neither waits nor needs
   another fiber to go on.

   Area: Concurrency

   Status: extension

   See also: `MAILBOX`, `FIBER` *)
signature ACTOR =
sig
  (* An actor that is sent messages of type `'m`. *)
  type 'm actor

  (* `spawn behaviour` is a new actor, which does `behaviour a` in a fiber of its
     own, `a` being itself.

     It is over as `behaviour` returns, and messages that come after that are
     not received. An exception that `behaviour` does not handle ends the
     program (`Fiber.spawn`).

     Raises: `Fail` where the program runs one fiber alone. *)
  val spawn : ('m actor -> unit) -> 'm actor

  (* `self ()` is a new actor whose fiber is the one that calls it, for a
     fiber that `spawn` did not make to receive messages as well.

     Example: `let val me = self () in send (me, 1); send (me, 2); (receive me,
     receive me) end = (1, 2)` *)
  val self : unit -> 'm actor

  (* `send (a, m)` sends `m` to `a`. It does not wait. *)
  val send : 'm actor * 'm -> unit

  (* `receive a` is the first message that `a`, which is the calling fiber, has
     not received yet, once there is one.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits; no
     message is lost to that.

     Raises: `Fail` where `a` is not the calling fiber. *)
  val receive : 'm actor -> 'm

  (* `receiveUntil (a, t)` is `SOME` of what `receive a` is, and `NONE` where
     the clock of `Runtime.clock` reaches `t` before there is a message.

     One that is there is received though the time has passed.

     It raises what `receive a` does.

     Example: `let val me = self () in send (me, 1); (receiveUntil (me,
     Time.zeroTime), receiveUntil (me, Time.zeroTime)) end = (SOME 1, NONE)` *)
  val receiveUntil : 'm actor * Time.time -> 'm option
end
