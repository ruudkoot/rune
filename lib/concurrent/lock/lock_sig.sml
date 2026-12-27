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
           val () = acquire lock
           val n = !count
         in count := n + 1; release lock; unmask was; n end

   Nothing under the mask may raise an exception of its own.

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

     Example: `let val was = mask () val again = mask () in unmask again;
     unmask was; (was, again) end = (false, true)` *)
  val mask : unit -> bool

  (* `unmask was` makes the mask what `mask ()` said it was.

     Raises: `SML90.Interrupt` where an interrupt of the program's user waited
     for it, and the exception of a limit that the program catches where that
     did. *)
  val unmask : bool -> unit

  (* `acquire l` takes `l`, once nobody else holds it.

     Where another fiber does, it has lost its turn within its few
     instructions: the caller gives its own turn away until the lock is free.
     The caller has masked the interrupt. A fiber that holds `l` and
     takes it again waits for itself for good. *)
  val acquire : lock -> unit

  (* `release l` lets `l`, which the caller holds, go. What the holder wrote is
     there for the next one.

     Example: `let val l = new () val was = mask () in acquire l; release l;
     acquire l; release l; unmask was; true end` *)
  val release : lock -> unit
end
