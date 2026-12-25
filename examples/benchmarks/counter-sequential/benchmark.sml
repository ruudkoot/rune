(* FIBERS workers add to two counters, SIZE additions in all, one to the first
   and two to the second: here by turns of GRAIN additions, in one loop. *)
structure Benchmark =
struct
  val name = "counter-sequential"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val fibers = Int.max (1, fibers)
      val counter = ref 0
      val ticks = ref 0
    in
      Concurrent.turns (fibers, size div fibers, grain, fn _ => (counter := !counter + 1; ticks := !ticks + 2));
      "counter: " ^ Int.toString fibers ^ " fibers, counter " ^ Int.toString (!counter) ^ " ticks " ^ Int.toString (!ticks)
    end
end
