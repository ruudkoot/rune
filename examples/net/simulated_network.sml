(* A client and a server on a simulated network (net/sim), where time is
   virtual and the same seed gives the same run: the server's IPv6 address
   is cut off by a partition, so the client's Happy Eyeballs connects over
   IPv4 after the attempt delay; a request and its answer cross a lossy
   link, whose lost segments are sent again; then a partition holds the
   answer to a second request until it heals. The program prints the times,
   on the world's clock, and the world's trace. *)
structure SimulatedNetwork =
struct
  fun ms n = Time.fromMilliseconds n
  fun ip s = valOf (IpAddr.fromString s)
  fun stamp w = Time.fmt 3 (SimNet.now w)

  fun main () =
    let
      val w = SimNet.world {seed = 0w6, latency = (ms 15, ms 25), loss = 0.0, reorder = 0.0, mtu = 1500}
      val client = SimNet.host (w, {name = "client", addresses = [ip "10.0.0.1", ip "fd00::1"]})
      val server6 = SimNet.host (w, {name = "www", addresses = [ip "fd00::80"]})
      val server = SimNet.host (w, {name = "www", addresses = [ip "10.0.0.80"]})
      fun at h f = NetDriver.using (SimNet.driver (w, h), f)
      val () = SimNet.link (w, client, server, {latency = ms 20, loss = 0.2, bandwidth = NONE})
      val _ = at server6 (fn () => Tcp.listen (SockAddr.ip (IpAddr.anyV6, 80)))
      val listener = at server (fn () => Tcp.listen (SockAddr.ip (IpAddr.anyV4, 80)))
      val () = SimNet.partition (w, [client], [server6])

      val conn = at client (fn () => Tcp.connectHost ("www", 80))
      val () = print ("connected at " ^ stamp w ^ " s to " ^ SockAddr.toString (NetConn.peerAddr conn) ^ "\n")
      val served = at server (fn () => NetConn.accept listener)

      fun exchange label =
        let
          val () = at client (fn () => NetConn.writeString (conn, label))
          val asked = at server (fn () => Byte.bytesToString (NetConn.readVec (served, 100)))
          val () = at server (fn () => NetConn.writeString (served, "answer to " ^ asked))
          val answer = at client (fn () => Byte.bytesToString (NetConn.readVec (conn, 100)))
        in print (answer ^ " at " ^ stamp w ^ " s\n") end

      val () = exchange "the first request"
      val () = SimNet.partition (w, [client], [server])
      val () = ignore (NetLoop.after (SimNet.loop w, ms 500, fn () => SimNet.heal w))
      val () = exchange "the second request"
    in
      at client (fn () => NetConn.close conn);
      at server (fn () => NetConn.close served);
      print "the trace:\n";
      List.app (fn l => print ("  " ^ l ^ "\n")) (SimNet.trace w)
    end
end

val () = SimulatedNetwork.main ()
