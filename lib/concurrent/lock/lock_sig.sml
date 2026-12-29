(* A lock of a few instructions, for who writes a structure that fibers share.

   What two fibers use at once and is more than one word is guarded by a
   lock, held while the words are read and written and never while its holder
   waits. A program that locks for longer, or waits for something while it
   does, takes a `Mutex` (`concurrent/sync`).

   An exception must not leave the lock taken, and the fiber that catches the
   user's interrupt may have it raised at any call. So the interrupt is masked
   first and the mask given back last, as it was: `mask`, `acquire`, what is
   to be done, `release`, `unmask`. One mask serves a whole operation, however
   many locks that takes.

       fun next (lock, count) =
         let
           val was = mask ()
           val () = acquire (lock, was)
           val n = !count
         in count := n + 1; release lock; unmask was; n end

   Nothing under the mask may raise an exception of its own, and so nothing
   there calls a function of the program or makes an array as large as the
   program asks: `Size` would leave the lock held.

   In a function that foreign code has called back, no other fiber of its worker
   runs until it returns, so one that lost its turn with the lock cannot let it
   go. `acquire` raises `Fail` there, and has given the mask back: at once with one
   worker, and with several (`Fiber.workers`), where whoever has the lock may go on
   at another, after it has looked for up to 200 milliseconds.

   Area: Concurrency

   Status: extension

   See also: `LINE`, `FIBER`, `ATOMIC` *)
signature LOCK =
sig
  (* A lock, held or free. *)
  type lock

  (* `new ()` is a lock that nobody holds. *)
  val new : unit -> lock

  (* `mask ()` puts off what may interrupt the calling fiber, and is whether
     that was put off already, for `unmask`.

     A handler that has something to give back masks first, as `handle e =>
     (ignore (mask ()); ...)`. Compiled at `-O1`, which is the default, or
     above, nothing comes before the mask. At `-O0` this is a call like any
     other, and an exception raised there leaves the handler with nothing done:
     an interrupt, in the fiber that catches the user's; and in any fiber an
     alarm that it set, a limit that the program catches, and an interrupt where
     it waits for the reader of what it printed.

     Example: `let val was = mask () val again = mask () in unmask again;
     unmask was; (was, again) end = (false, true)` *)
  val mask : unit -> bool

  (* `unmask was` makes the mask what `mask ()` said it was.

     Raises: `SML90.Interrupt` where an interrupt of the program's user waited
     for it, and the exception of a limit that the program catches where that
     did. *)
  val unmask : bool -> unit

  (* `acquire (l, was)` takes `l`, once nobody else holds it.

     Where another fiber does, it has lost its turn within its few
     instructions, or is at them on another worker: the caller gives its own turn
     away until the lock is free.
     The caller has masked the interrupt, and `was` is what `mask ()` gave. A
     fiber that holds `l` and takes it again waits for itself for good.

     Raises: `Fail` where another fiber has `l` and the caller is in a function
     that foreign code has called back; with several workers, where it has it for
     200 milliseconds more. The mask is then `was` again. A caller
     that holds other locks lets them go. *)
  val acquire : lock * bool -> unit

  (* `tryAcquire l` takes `l` where nobody holds it, and is whether it did. The
     caller has masked the interrupt.

     Example: `let val l = new () val was = mask () val a = tryAcquire l val b =
     tryAcquire l in release l; unmask was; (a, b) end = (true, false)` *)
  val tryAcquire : lock -> bool

  (* `release l` lets `l`, which the caller holds, go. What the holder wrote is
     there for the next one.

     Example: `let val l = new () val was = mask () in acquire (l, was); release
     l; acquire (l, was); release l; unmask was; true end` *)
  val release : lock -> unit
end
