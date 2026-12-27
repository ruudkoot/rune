(* Lock: a word that is true while the lock is held, by an exchange and a
   store.

   Implements: LOCK *)
structure Lock :> LOCK =
struct
  type lock = bool Atomic.t
  fun new () = Atomic.new false
  fun mask () = Runtime.maskInterrupt true
  fun unmask was = ignore (Runtime.maskInterrupt was)
  (* who holds it has lost its turn within its few instructions, and has it
     again only once this one gives its own away *)
  fun wait lock = (Fiber.yield (); if Atomic.exchange (lock, true) then wait lock else ())
  fun acquire lock = if Atomic.exchange (lock, true) then wait lock else ()
  fun release lock = Atomic.set (lock, false)
end
