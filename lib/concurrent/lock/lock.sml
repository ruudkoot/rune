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
     again only once this one gives its own away; or it is at them on another
     worker, and has done with them before this one's turn comes again. *)
  fun wait lock = (Fiber.yield (); if Atomic.exchange (lock, true) then wait lock else ())
  (* A turn cannot be given away in a function that foreign code has called back,
     and that raises an exception. But on another worker the holder goes on
     meanwhile, or somebody runs it, unless it waits for foreign code itself: it is
     looked for as long as a few turns last. *)
  fun comes lock =
    let
      val until = Time.+ (Runtime.clock (), Time.fromMilliseconds 200)
      fun look () = not (Atomic.exchange (lock, true)) orelse Time.< (Runtime.clock (), until) andalso look ()
    in look () end
  fun waitOr (lock, was) = wait lock handle e => if Fiber.workers () > 1 andalso comes lock then () else (unmask was; raise e)
  fun acquire (lock, was) = if Atomic.exchange (lock, true) then waitOr (lock, was) else ()
  fun tryAcquire lock = not (Atomic.exchange (lock, true))
  fun release lock = Atomic.set (lock, false)
end
