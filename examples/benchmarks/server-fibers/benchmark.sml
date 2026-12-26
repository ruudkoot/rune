(* The requests of shared/concurrent-server.sml: a fiber for each client, with
   four requests under way, one that hands each request to the worker of its
   key, and a fiber for each worker. All have a mailbox, a client's for its
   replies, and all workers read one table. *)
structure Benchmark =
struct
  structure Mailbox = Fibers.Mailbox

  val name = "server-fibers"
  fun run args =
    let
      val (fibers, grain, size) = Concurrent.arguments name args
      val () = if fibers = 0 then raise Fail (name ^ " wants a worker") else ()
      val table = Server.table ()
      val clients = Server.clients fibers
      val per = size div clients
      type request = Server.request * Server.reply Mailbox.mailbox
      val desk : request Mailbox.mailbox = Mailbox.new ()
      val inboxes : request Mailbox.mailbox vector = Vector.tabulate (fibers, fn _ => Mailbox.new ())
      fun worker inbox () =
        let val (request, client) = Mailbox.receive inbox
        in Mailbox.send (client, Server.serve (table, grain, request)); worker inbox () end
      fun dispatcher () =
        let val request as ({key, ...}, _) = Mailbox.receive desk
        in Mailbox.send (Vector.sub (inboxes, key mod fibers), request); dispatcher () end
      fun client c =
        let
          val mine = Mailbox.new ()
          fun go (sent, got, sum) =
            if got = per then sum
            else if sent < per andalso sent - got < 4 then
              (Mailbox.send (desk, (Server.request (c, sent), mine)); go (sent + 1, got, sum))
            else go (sent, got + 1, Server.add (Mailbox.receive mine, sum))
        in go (0, 0, 0) end
    in
      Vector.app (fn inbox => ignore (Fiber.spawn (worker inbox))) inboxes;
      ignore (Fiber.spawn dispatcher);
      Server.result (fibers, per * clients,
                     List.foldl (fn (a, b) => (a + b) mod Concurrent.modulus) 0 (Fibers.each (clients, client)))
    end
end
