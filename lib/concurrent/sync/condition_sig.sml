(* A condition: where fibers wait until something that a mutex guards has
   changed.

   Who waits holds the mutex under which it looked, and looks again once it is
   woken, since another fiber may have come before it:

       (* the next of a queue, once there is one *)
       fun next () =
         protect (m, fn () =>
           let
             fun look () = case !queue of [] => (wait (some, m); look ())
                                        | x :: rest => (queue := rest; x)
           in look () end)
       fun add x = (protect (m, fn () => queue := !queue @ [x]); signal some)

   Who changes it holds the same mutex while it does, and signals then or
   after. So nobody sleeps through it: the mutex is let go only once its fiber is
   in line.

   In a function that foreign code has called back, no other fiber of its worker
   runs until it returns. So a wait raises `Fail` there, with the mutex held as
   with any other exception, and `signal` and `broadcast` may, where another fiber
   is in the middle of an operation on the condition: nobody was woken then.

   Area: Concurrency

   Status: extension

   See also: `MUTEX` *)
signature CONDITION =
sig
  (* What fibers wait at. *)
  type condition

  (* The mutexes of `MUTEX`. *)
  type mutex

  (* `new ()` is a condition that nobody waits at. *)
  val new : unit -> condition

  (* `wait (c, m)` unlocks `m`, which the caller holds, waits for a signal at
     `c`, and locks `m` again.

     The caller holds `m` as it returns and as it raises an exception. An
     interrupt ends the wait for the signal, and not that for `m`. A signal that
     comes with an interrupt goes to the next who waits.

     On several workers (`Fiber.workers`) a wait costs one turn more: the caller
     gives its own away once before it unlocks `m`, so that the `Fail` of a function
     that foreign code has called back comes while it holds `m`.

     Raises: `SML90.Interrupt` where an interrupt comes while it waits.

     Raises: `Fail` where nobody holds `m`. *)
  val wait : condition * mutex -> unit

  (* `waitUntil (c, m, t)` is `wait (c, m)`, but for no longer than until the
     clock of `Runtime.clock` reaches `t`, and is whether a signal came.

     Where `t` has passed it unlocks and locks `m` and is false.

     It raises what `wait (c, m)` does.

     Example: `let val m = Mutex.new () in Mutex.protect (m, fn () =>
     waitUntil (new (), m, Time.zeroTime)) end = false` *)
  val waitUntil : condition * mutex * Time.time -> bool

  (* `signal c` wakes the first who waits at `c`, where anybody does. *)
  val signal : condition -> unit

  (* `broadcast c` wakes all who wait at `c`. *)
  val broadcast : condition -> unit
end
