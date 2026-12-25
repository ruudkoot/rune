(* The token of shared/concurrent-ring.sml, handed from member to member by a
   loop. *)
structure Benchmark =
struct
  val name = "ring-sequential"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val fibers = Int.max (1, fibers)
      fun go (me, token : Ring.token) =
        if #hops token = 0 then token else go (if me + 1 = fibers then 0 else me + 1, Ring.hop (me, grain, token))
    in Ring.result (fibers, size, go (1 mod fibers, Ring.start size)) end
end
