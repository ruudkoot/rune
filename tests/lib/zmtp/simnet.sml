(* libraries: test/unit net/addr net net/sim zmtp *)
(* Deterministic SimNet tests for lib/zmtp and Bug #30 ZmtpWire bounds. *)
structure ZmtpSimNetTests =
struct
  val check = Expect.that

  fun testSimNetExchange () =
    let
      fun runOnce () =
        let
          val w = SimNet.world {
            seed = 0w4242,
            latency = (Time.fromMilliseconds (IntInf.fromInt 2), Time.fromMilliseconds (IntInf.fromInt 4)),
            loss = 0.0, reorder = 0.0, mtu = 1500
          }
          val ip = Option.valOf (IpAddr.fromString "10.3.0.1")
          val h = SimNet.host (w, {name = "zmtp.sim", addresses = [ip]})
          val r = NetDriver.using (SimNet.driver (w, h), fn () =>
            let
              val router = Zmtp.bind (Zmtp.Router, {host = "10.3.0.1", port = 5555})
              val dealer = Zmtp.connect (Zmtp.Dealer, {host = "10.3.0.1", port = Zmtp.port router}, {identity = SOME "cli1"})
              fun until (ss, s) =
                case Zmtp.receive s of
                  SOME m => SOME m
                | NONE =>
                    (case Zmtp.wait (ss, SOME (Time.fromSeconds (IntInf.fromInt 5))) of
                       [] => NONE
                     | _ => Zmtp.receive s)
              val () = Zmtp.send (dealer, ["ping", "simnet"])
              val got = until ([router, dealer], router)
              val () = Zmtp.send (router, ["cli1", "pong", "simnet"])
              val back = until ([router, dealer], dealer)
              val () = List.app Zmtp.close [router, dealer]
            in
              (got, back, SimNet.trace w)
            end)
        in
          r
        end
      val (g1, b1, tr1) = runOnce ()
      val (g2, b2, tr2) = runOnce ()
    in
      check ("SimNet ROUTER/DEALER round-trip succeeds",
             g1 = SOME ["cli1", "ping", "simnet"] andalso b1 = SOME ["pong", "simnet"]);
      check ("SimNet ZMTP trace is deterministic",
             g1 = g2 andalso b1 = b2 andalso tr1 = tr2 andalso not (null tr1))
    end

  fun testWireBoundsBug30 () =
    let
      val longName = CharVector.tabulate (256, fn _ => #"A")
      val longCmdRejected =
        (ignore (ZmtpWire.encode (ZmtpWire.Command {name = longName, data = ""})); false)
        handle ZmtpWire.Malformed _ => true
             | Chr => false
      (* Forged 4 GiB ZMTP long-frame header (flags=0x02, length=0x0000000100000000) *)
      val hugeFrameHdr = "\002\000\000\000\001\000\000\000\000"
      val hugeFrameRejected =
        (ignore (ZmtpWire.feed (ZmtpWire.reader, hugeFrameHdr)); false)
        handle ZmtpWire.Malformed _ => true
    in
      check ("ZmtpWire rejects >255-byte command name with Malformed (not Chr)", longCmdRejected);
      check ("ZmtpWire rejects >maxFrameBytes length prefix immediately", hugeFrameRejected)
    end

  fun testTwoHostLossyBackpressure () =
    let
      val w = SimNet.world {
        seed = 0w99,
        latency = (Time.fromMilliseconds (IntInf.fromInt 5), Time.fromMilliseconds (IntInf.fromInt 10)),
        loss = 0.1, reorder = 0.0, mtu = 1500
      }
      val ipA = Option.valOf (IpAddr.fromString "10.3.1.1")
      val ipB = Option.valOf (IpAddr.fromString "10.3.1.2")
      val hA = SimNet.host (w, {name = "router.sim", addresses = [ipA]})
      val hB = SimNet.host (w, {name = "dealer.sim", addresses = [ipB]})
      val router = NetDriver.using (SimNet.driver (w, hA), fn () =>
        Zmtp.bind (Zmtp.Router, {host = "10.3.1.1", port = 5560}))
      val dealer = NetDriver.using (SimNet.driver (w, hB), fn () =>
        Zmtp.connect (Zmtp.Dealer, {host = "10.3.1.1", port = 5560}, {identity = SOME "big-cli"}))
      (* 240 KiB exceeds SimNet's 128 KiB TCP window, forcing multiple partial writes *)
      val big = CharVector.tabulate (240000, fn i => Char.chr (32 + (i mod 95)))
      val () = Zmtp.send (dealer, ["head", big])
      fun recvOne (s, tries) =
        case Zmtp.receive s of
          SOME m => SOME m
        | NONE =>
            if tries <= 0 then NONE
            else (ignore (Zmtp.wait ([router, dealer], SOME (Time.fromSeconds (IntInf.fromInt 5))));
                  recvOne (s, tries - 1))
      val got = recvOne (router, 20)
      val () = Zmtp.send (router, ["big-cli", "ack"])
      val () = Zmtp.flush (router, SOME (Time.fromSeconds (IntInf.fromInt 5)))
      val ack = recvOne (dealer, 10)
      val () = List.app Zmtp.close [router, dealer]
    in
      check ("2-host lossy SimNet delivers 240 KiB message intact across partial writes",
             got = SOME ["big-cli", "head", big] andalso ack = SOME ["ack"])
    end

  fun testAdversarialHandshakeAndDos () =
    let
      fun runRaw (payload : string) : string list option * bool =
        let
          val w = SimNet.world {
            seed = 0w7,
            latency = (Time.fromMilliseconds (IntInf.fromInt 1), Time.fromMilliseconds (IntInf.fromInt 1)),
            loss = 0.0, reorder = 0.0, mtu = 1500
          }
          val ipS = Option.valOf (IpAddr.fromString "10.3.2.1")
          val ipC = Option.valOf (IpAddr.fromString "10.3.2.2")
          val hS = SimNet.host (w, {name = "srv", addresses = [ipS]})
          val hC = SimNet.host (w, {name = "cli", addresses = [ipC]})
          val router = NetDriver.using (SimNet.driver (w, hS), fn () =>
            Zmtp.bind (Zmtp.Router, {host = "10.3.2.1", port = 5570}))
          val rawConn = NetDriver.using (SimNet.driver (w, hC), fn () =>
            Tcp.connect (SockAddr.ip (ipS, 5570)))
          val () = NetDriver.using (SimNet.driver (w, hC), fn () =>
            NetConn.writeString (rawConn, payload))
          val () = ignore (Zmtp.wait ([router], SOME (Time.fromMilliseconds (IntInf.fromInt 20))))
          val msg = Zmtp.receive router
          (* Check whether router closed the peer connection *)
          val closedByPeer =
            NetDriver.using (SimNet.driver (w, hC), fn () =>
              let
                val buf = Word8Array.array (1024, 0w0)
                val () = NetConn.setReadDeadline (rawConn, NetDeadline.after (Time.fromMilliseconds (IntInf.fromInt 20)))
                fun drain () =
                  case NetConn.read (rawConn, Word8ArraySlice.full buf) of
                    0 => true
                  | _ => drain ()
              in
                drain ()
                handle NetError.Error {kind = NetError.Reset, ...} => true
                     | NetError.Error {kind = NetError.TimedOut, ...} => false
              end)
          val () = (NetConn.close rawConn; Zmtp.close router)
        in
          (msg, closedByPeer)
        end
      val gOk = ZmtpWire.greeting {mechanism = "NULL", server = false}
      val gSrv = ZmtpWire.greeting {mechanism = "NULL", server = true}
      val readyDealer = ZmtpWire.encode (ZmtpWire.ready [("Socket-Type", "DEALER"), ("Identity", "ok")])
      val readyLower = ZmtpWire.encode (ZmtpWire.ready [("socket-type", "dealer"), ("identity", "ci")])
      val readyPub = ZmtpWire.encode (ZmtpWire.ready [("Socket-Type", "PUB")])
      val readyCorrupt = ZmtpWire.encode (ZmtpWire.Command {name = "READY", data = "\005abc"})
      val dataHello = ZmtpWire.message ["hello"]
      val bigPing = ZmtpWire.encode (ZmtpWire.Command {name = "PING", data = CharVector.tabulate (30, fn _ => #"p")})
      val moreBomb = String.concat (List.tabulate (1030, fn _ => ZmtpWire.encode (ZmtpWire.Data {more = true, body = "x"})))
      val (m1, c1) = runRaw (gSrv ^ readyDealer ^ dataHello)
      val (m2, c2) = runRaw (gOk ^ dataHello)
      val (m3, c3) = runRaw (gOk ^ readyPub ^ dataHello)
      val (m4, c4) = runRaw (gOk ^ readyCorrupt ^ dataHello)
      val (m5, c5) = runRaw (gOk ^ readyDealer ^ bigPing)
      val (m6, c6) = runRaw (gOk ^ readyDealer ^ moreBomb)
      val (m7, c7) = runRaw (gOk ^ readyLower ^ dataHello)
    in
      check ("NULL greeting with as-server=1 disconnects peer", m1 = NONE andalso c1);
      check ("data frame before READY disconnects peer", m2 = NONE andalso c2);
      check ("incompatible Socket-Type (PUB -> ROUTER) disconnects peer", m3 = NONE andalso c3);
      check ("corrupt READY metadata disconnects peer", m4 = NONE andalso c4);
      check ("oversized PING (>18 bytes) disconnects peer", m5 = NONE andalso c5);
      check ("multipart >1024 MORE frames disconnects peer", m6 = NONE andalso c6);
      check ("case-insensitive Socket-Type and Identity accepted", m7 = SOME ["ci", "hello"] andalso not c7)
    end

  val tests =
    Test.describe "zmtp/simnet"
      [Test.it "simnet-exchange" testSimNetExchange,
       Test.it "wire-bounds-bug30" testWireBoundsBug30,
       Test.it "two-host-lossy-backpressure" testTwoHostLossyBackpressure,
       Test.it "adversarial-handshake-and-dos" testAdversarialHandshakeAndDos]
end

structure ZmtpSimNetMain = Main (struct val name = "zmtp/simnet" val tests = ZmtpSimNetTests.tests end)
val () = ZmtpSimNetMain.main ()
