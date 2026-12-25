(* The requests of shared/concurrent-server.sml, each served where it is made. *)
structure Benchmark =
struct
  val name = "server-sequential"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val table = Server.table ()
      val clients = Server.clients fibers
      val per = size div clients
      fun client (c, i, sum) =
        if i = per then sum else client (c, i + 1, Server.add (Server.serve (table, grain, Server.request (c, i)), sum))
      fun go (c, sum) = if c = clients then sum else go (c + 1, client (c, 0, sum))
    in Server.result (fibers, per * clients, go (0, 0)) end
end
