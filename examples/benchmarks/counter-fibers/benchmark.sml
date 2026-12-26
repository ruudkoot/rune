(* FIBERS workers add to two counters, SIZE additions in all: one to the first,
   by a compare-and-set, and two to the second in one step. A worker lets the
   others run after every GRAIN additions, and now and then between its read of
   the first counter and its store, which then fails where another has added,
   and is tried again. *)
structure Benchmark =
struct
  val name = "counter-fibers"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val fibers = Int.max (1, fibers)
      val grain = Int.max (1, grain)
      val counter = Atomic.new 0
      val ticks = Atomic.new 0
      val failed = Atomic.new 0
      fun add between =
        let
          val k = Atomic.ticket counter
          val () = if between then Fiber.yield () else ()
        in
          if Atomic.compareAndSet (counter, k, Atomic.value k + 1) then ()
          else (ignore (Atomic.fetchAdd (failed, 1)); add false)
        end
      fun worker _ =
        Concurrent.upto (0, size div fibers, fn i =>
          (add (i mod (2 * grain + 1) = 0);
           ignore (Atomic.fetchAdd (ticks, 2));
           if i mod grain = 0 then Fiber.yield () else ()))
    in
      ignore (Fibers.each (fibers, worker));
      Fibers.tell ("failed swaps", Atomic.get failed);
      "counter: " ^ Int.toString fibers ^ " fibers, counter " ^ Int.toString (Atomic.get counter) ^ " ticks "
      ^ Int.toString (Atomic.get ticks)
    end
end
