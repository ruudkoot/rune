(* Lock: a word that is true while the lock is held, by an exchange and a
   store.

   Implements: LOCK *)
structure Lock :> LOCK =
struct
  type lock = bool Atomic.t
  fun new () = Atomic.new false
  fun mask () = Runtime.maskInterrupt true
  fun unmask was = ignore (Runtime.maskInterrupt was)
  (* Who holds it has lost its turn within its few instructions, and has it
     again only once this one gives its own away. It cannot in a function that
     foreign code has called back, and that raises an exception. *)
  fun wait lock = (Fiber.yield (); if Atomic.exchange (lock, true) then wait lock else ())
  fun waitOr (lock, was) = wait lock handle e => (unmask was; raise e)
  fun acquire (lock, was) = if Atomic.exchange (lock, true) then waitOr (lock, was) else ()
  fun tryAcquire lock = not (Atomic.exchange (lock, true))
  fun release lock = Atomic.set (lock, false)
end
