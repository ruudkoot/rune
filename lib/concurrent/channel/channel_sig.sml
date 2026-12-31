(* Channels on which two fibers meet: a value goes from who sends it to who
   receives it once both are there.

   Whoever comes first waits, and those that wait on one side are served in the
   order they came. A channel holds nothing itself, so that a fiber that has
   sent a value knows that it was received. `BUFFER` has room between the two,
   `MAILBOX` as much as is wanted, and `EVENT` waits for whichever of several
   channels, or a time, comes first.

       val c = Channel.new ()
       val _ = Fiber.spawn (fn () => List.app (fn i => Channel.send (c, i)) [1, 2, 3])
       val sum = Channel.receive c + Channel.receive c + Channel.receive c

   An interrupt (`Fiber.interrupt`) is raised where a fiber waits here, and what
   it was to send or receive has not been then. The fiber that catches the
   user's interrupt may have it raised at any call, so just after a value
   went as well: one that has to know masks it (`Runtime.maskInterrupt`), as
   anywhere else. Where a fiber waits for good and nothing else runs the
   program ends, as `Fiber.park` says.

   In a function that foreign code has called back, no other fiber of its worker
   runs until it returns (`Fiber.yield`). So what would wait here raises `Fail`,
   and what would not may raise it too: where another fiber lost its turn in the
   middle of an operation on the same structure, nobody else can use that before
   the fiber goes on. Nothing has been sent or received then, no wait is left
   behind and the mask is as it was, but trying again in the same function is of
   no use. Such a function sends to an `Actor` (`concurrent/actor`), whose `send`
   always succeeds, or keeps what it has for its caller, which sends it once the
   foreign function has returned.

   Area: Concurrency

   Status: extension

   See also: `BUFFER`, `MAILBOX`, `EVENT`, `FIBER` *)
signature CHANNEL =
sig
  (* A channel for values of type `'a`, which any number of fibers send to and
     receive from. *)
  type 'a channel

  (* `new ()` is a new channel.

     Raises: `Overflow` where the program has made as many channels as there
     are integers of type `int`: each has a number that no other has. *)
  val new : unit -> 'a channel

  (* `send (c, x)` gives `x` to a fiber that receives from `c`, and returns once
     one has taken it.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits; `x` was
     not received then.

     Example: `let val c = new () in ignore (Fiber.spawn (fn () => send (c,
     "a value"))); receive c end = "a value"` *)
  val send : 'a channel * 'a -> unit

  (* `receive c` is the value that a fiber sends to `c`, once one does.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits; no
     value was taken then. *)
  val receive : 'a channel -> 'a
end
