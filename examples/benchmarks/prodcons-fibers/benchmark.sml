(* The producers and consumers of shared/concurrent-prodcons.sml, a fiber for
   each, at one buffer of GRAIN places with a mutex and two conditions. *)
structure Benchmark =
struct
  structure Buffer = Fibers.Buffer

  val name = "prodcons-fibers"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val producers = Prodcons.producers fibers
      val consumers = Prodcons.consumers fibers
      val per = size div producers
      val buffer : Prodcons.item option Buffer.buffer = Buffer.new (Int.max (1, grain))   (* NONE after the last *)
      val producing = Atomic.new producers
      fun producer p =
        (Concurrent.upto (0, per, fn i => Buffer.put (buffer, SOME (Prodcons.item (p, i))));
         (* the last to be done tells every consumer *)
         if Atomic.fetchAdd (producing, ~1) = 1 then Concurrent.upto (0, consumers, fn _ => Buffer.put (buffer, NONE)) else ();
         0)
      fun consumer sum = case Buffer.take buffer of NONE => sum | SOME item => consumer (Prodcons.add (item, sum))
      val sums = Fibers.each (producers + consumers, fn i => if i < producers then producer i else consumer 0)
    in Prodcons.result (fibers, per * producers, List.foldl (fn (a, b) => (a + b) mod Concurrent.modulus) 0 sums) end
end
