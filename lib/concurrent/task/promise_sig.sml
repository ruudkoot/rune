(* A value that is there later: it is given once, and any number of fibers wait
   for it.

   A promise may be given an exception in place of the value, which is raised in
   whoever asks. `async` gives one the value of a function done in a fiber of its
   own, and is what a `Task` is but for the times: `awaitUntil` waits so long and
   no longer.

   A fiber that waits is interrupted where it waits, and the promise is what it
   was. In a function that foreign code has called back no other fiber of its
   worker runs until it returns: a wait raises `Fail` there, and `fulfil` and
   `break` may, where another fiber is in the middle of an operation on the
   promise. It has been given nothing then.

   Area: Concurrency

   Status: extension

   See also: `TASK` *)
signature PROMISE =
sig
  (* A promise of a value of type `'a`. *)
  type 'a promise

  (* What a promise raises that is given a second value. *)
  exception Twice

  (* `new ()` is a promise that nobody has given anything yet. *)
  val new : unit -> 'a promise

  (* `fulfil (p, x)` gives `x` to `p`, and to all who wait for it.

     Raises: `Twice` where `p` was given a value or an exception before.

     Example: `let val p = new () in fulfil (p, 1); (await p, (fulfil (p, 2);
     "again") handle Twice => "once") end = (1, "once")` *)
  val fulfil : 'a promise * 'a -> unit

  (* `break (p, e)` gives `p` the exception `e`, which is raised in all who
     wait for it and all who ask later.

     Raises: `Twice` where `p` was given a value or an exception before.

     Example: `let val p : int promise = new () in break (p, Empty); (await p
     handle Empty => 0) end = 0` *)
  val break : 'a promise * exn -> unit

  (* `await p` is the value of `p`, once there is one.

     It raises the exception that `p` was given.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits. *)
  val await : 'a promise -> 'a

  (* `awaitUntil (p, t)` is `SOME` of the value of `p`, and `NONE` where the clock
     of `Runtime.clock` reaches `t` before there is one.

     A value that is there is given though the time has passed.

     It raises what `await p` does.

     Example: `awaitUntil (new () : int promise, Time.zeroTime) = NONE` *)
  val awaitUntil : 'a promise * Time.time -> 'a option

  (* `poll p` is `SOME` of the value of `p` where there is one, and `NONE` where
     there is none yet.

     It raises the exception that `p` was given. *)
  val poll : 'a promise -> 'a option

  (* `async f` is a promise of what `f ()` gives or raises, done in a fiber of its
     own.

     Raises: `Fail` where the program runs one fiber alone (`Fiber.spawn`).

     Example: `await (async (fn () => 6 * 7)) = 42` *)
  val async : (unit -> 'a) -> 'a promise
end
