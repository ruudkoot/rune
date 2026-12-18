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

  val tests =
    Test.describe "zmtp/simnet"
      [Test.it "simnet-exchange" testSimNetExchange,
       Test.it "wire-bounds-bug30" testWireBoundsBug30]
end

structure ZmtpSimNetMain = Main (struct val name = "zmtp/simnet" val tests = ZmtpSimNetTests.tests end)
val () = ZmtpSimNetMain.main ()
