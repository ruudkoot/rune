(* The token of shared/concurrent-ring.sml, handed on through channels by a
   fiber for each member. The member that is given the token when it has no hop
   left to make gives it to the program, and the ring waits for ever. *)
structure Benchmark =
struct
  structure Channel = Fibers.Channel

  val name = "ring-fibers"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val () = if fibers < 2 then raise Fail (name ^ " wants two members or more") else ()
      val links : Ring.token Channel.channel vector = Vector.tabulate (fibers, fn _ => Channel.new ())
      val last : Ring.token Channel.channel = Channel.new ()
      fun member me =
        let
          val inp = Vector.sub (links, me)
          val out = Vector.sub (links, (me + 1) mod fibers)
          fun go () =
            let val token = Channel.receive inp
            in if #hops token = 0 then Channel.send (last, token) else (Channel.send (out, Ring.hop (me, grain, token)); go ()) end
        in go end
    in
      Concurrent.upto (0, fibers, fn me => ignore (Fiber.spawn (member me)));
      Channel.send (Vector.sub (links, 1), Ring.start size);
      Ring.result (fibers, size, Channel.receive last)
    end
end
