(* The election of shared/concurrent-election.sml, each message followed round
   the ring until it stops. *)
structure Benchmark =
struct
  val name = "election-sequential"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val fibers = Election.members (name, fibers)
      fun election (e, part) =
        let
          val number = Election.number (fibers, e)
          fun follow (from, message, part) =
            let val me = if from + 1 = fibers then 0 else from + 1
            in
              case Election.receive (me, grain, number me, message, part) of
                (SOME message, part) => follow (me, message, part)
              | (NONE, part) => part
            end
          fun go (me, part) = if me = fibers then part else go (me + 1, follow (me, Election.Number (number me), part))
        in go (0, part) end
      fun all (e, part) = if e = size then part else all (e + 1, election (e, part))
    in Election.result (fibers, size, all (0, Election.none)) end
end
