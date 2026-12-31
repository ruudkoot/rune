(* Fibers that a part of a program begins, and that are over when it is.

       run (fn s =>
         (List.app (fn url => fork (s, fn () => fetch url)) urls;
          summary ()))

   returns once every page is there: `run` waits for all that was begun in its
   scope, whatever happens. Where one of them raises an exception the others
   are cancelled, and `run` raises it once they have ended. So no fiber is left
   behind and no exception is lost, and a scope can be begun within another.

   What a cancelled fiber gets is `SML90.Interrupt`, raised where it waits or
   next comes to wait (`Fiber.interrupt`): at a channel, a mutex, a sleep, or a
   scope of its own, which passes it on to its fibers. It may handle it to put
   something in order, and should end then. A fiber that computes for long asks
   for it with `check`. One that does neither is waited for.

   What the fiber of a scope begins with `Fiber.spawn` or `Task.fork` is not of
   the scope.

   In a function that foreign code has called back, no other fiber of its worker
   runs until it returns, and `run` cannot wait for those of its scope. It is the
   one case in which it leaves fibers behind. The scope is cancelled and over
   then, nothing can be begun in it any more, and its fibers get their
   `SML90.Interrupt` once the foreign function has returned. `fork` and `cancel`
   of a scope outside the call may raise `Fail` as well, where a fiber of it lost
   its turn as it began or ended, and have done nothing then.

   Area: Concurrency

   Status: extension

   See also: `TASK`, `FIBER` *)
signature SCOPE =
sig
  (* What fibers are begun in. *)
  type scope

  (* What `run` raises where its scope was cancelled (`cancel`) and its body
     has given no value. *)
  exception Cancelled

  (* What `runUntil` raises where the time came first. *)
  exception Deadline

  (* `run body` is `body s` for a new scope `s`, once the body and all that was
     begun in `s` have ended.

     The first exception, of the body or of a fiber of the scope, cancels it,
     and is raised once all have ended; what is raised after that is not heard.
     An interrupt that comes to the caller, in the body or while it waits for
     the others, cancels it as well, and `SML90.Interrupt` is raised once all
     have ended: however many come, `run` does not leave a fiber behind. No two
     interrupts of a fiber are kept apart, so one that somebody else sends the
     caller just as the scope is cancelled is taken for the scope's.

     Raises: `Cancelled` where `cancel` ended it.

     Raises: `Fail` in a function that foreign code has called back, where fibers
     of the scope have not ended and the body has raised nothing.

     Example: `let val n = Atomic.new 0 in run (fn s => List.app (fn i => fork (s, fn
     () => ignore (Atomic.fetchAdd (n, i)))) [1, 2, 3]); Atomic.get n end = 6`

     Example: `(run (fn s => (fork (s, fn () => raise Empty); Fiber.park
     (Fiber.wait ()))) handle Empty => "ended") = "ended"` *)
  val run : (scope -> 'a) -> 'a

  (* `runUntil (t, body)` is `run body`, whose scope is cancelled as the clock of
     `Runtime.clock` reaches `t`.

     Where all have ended by then nothing comes of the time. Where `t` has passed
     before it begins, nothing is begun.

     It raises what `run body` does.

     Raises: `Deadline` where the time came before all had ended.

     Example: `(runUntil (Time.zeroTime, fn _ => Fiber.park (Fiber.wait ()))
     handle Deadline => "late") = "late"` *)
  val runUntil : Time.time * (scope -> 'a) -> 'a

  (* `fork (s, f)` has `f ()` done in a fiber of its own, of the scope `s`.

     Any fiber of `s` may do it, and the body. In a scope that was cancelled the
     fiber begins all the same, interrupted already: its first wait raises
     `SML90.Interrupt`, as if the scope had been cancelled just after. So `f` runs
     up to its first wait wherever it was handed over, and its own handlers give
     back what it was given. One that never waits computes to its end, unless it
     asks `check`. `run` waits for it as for any other.

     Raises: `Fail` where `s` is over, and where the program runs one fiber
     alone (`Fiber.spawn`). `f` has not begun then, and what it was to be given
     is still the caller's.

     Example: `let val closed = ref false in run (fn s => (cancel s; fork (s, fn
     () => Fiber.park (Fiber.wait ()) handle SML90.Interrupt => closed := true)));
     !closed end` *)
  val fork : scope * (unit -> unit) -> unit

  (* `cancel s` says that what is left of `s` is not wanted: every fiber of it,
     and the body, is interrupted, but for the one that calls it.

     It does not wait for them, as `run` does. What the body gives as its value
     in spite of it is what `run` gives. A body or a fiber that handles the
     interrupt and waits again is interrupted by another `cancel s`.

     Example: `run (fn s => (fork (s, fn () => Fiber.park (Fiber.wait ()));
     cancel s; "done")) = "done"` *)
  val cancel : scope -> unit

  (* `check ()` raises `SML90.Interrupt` where a scope that the calling fiber is
     in, or one around that, was cancelled, and does nothing else.

     Raises: `SML90.Interrupt`. *)
  val check : unit -> unit

  (* `first fs` does all of `fs` at once and is the value of the first that
     gives one.

     The others are cancelled, and have ended as it returns. None is begun once
     there is a value.

     Where one raises an exception before any gives a value, that comes first
     and is raised.

     Raises: `Empty` where `fs` is `[]`.

     Example: `first [fn () => Fiber.park (Fiber.wait ()), fn () => 2] = 2` *)
  val first : (unit -> 'a) list -> 'a
end
