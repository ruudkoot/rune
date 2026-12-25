(* The producers and consumers of shared/concurrent-prodcons.sml in one loop:
   the producers put an item each by turns until the buffer is full, and it is
   emptied. *)
structure Benchmark =
struct
  val name = "prodcons-sequential"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val producers = Prodcons.producers fibers
      val per = size div producers
      val room = Int.max (1, grain)
      val buffer : Prodcons.item option array = Array.array (room, NONE)
      val count = ref 0
      val sum = ref 0
      fun empty () =
        (Concurrent.upto (0, !count, fn i =>
           (case Array.sub (buffer, i) of
              SOME item => sum := Prodcons.add (item, !sum)
            | NONE => raise Fail "an empty place in the buffer";
            Array.update (buffer, i, NONE)));
         count := 0)
      fun put item =
        (if !count = room then empty () else ();
         Array.update (buffer, !count, SOME item);
         count := !count + 1)
    in
      Concurrent.upto (0, per, fn i => Concurrent.upto (0, producers, fn p => put (Prodcons.item (p, i))));
      empty ();
      Prodcons.result (fibers, per * producers, !sum)
    end
end
