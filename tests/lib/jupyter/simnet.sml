(* libraries: test/unit binary crypto json net/addr net net/sim zmtp jupyter *)
(* Deterministic SimNet framing test for lib/jupyter and Bug #30 signature
   scheme / constant-time case-insensitive hex verification. *)
structure JupyterSimNetTests =
struct
  val check = Expect.that

  val header = {
    msgId = "m1", session = "s1", username = "u1",
    date = "2026-12-18T00:00:00Z", msgType = "execute_request", version = "5.4"
  }
  val msg = {
    identities = ["jup-cli"],
    header = header,
    parent = Json.Object [],
    metadata = Json.Object [],
    content = Json.Object [("code", Json.String "1 + 2")],
    buffers = ["\000\001\002"]
  }

  fun upperHex s =
    String.map (fn c => if c >= #"a" andalso c <= #"f" then Char.chr (Char.ord c - 32) else c) s

  fun testSignatureSchemesBug30 () =
    let
      val connJson = fn sch =>
        "{\"shell_port\":1,\"iopub_port\":2,\"stdin_port\":3,\"control_port\":4,\"hb_port\":5,\"signature_scheme\":\"" ^ sch ^ "\"}"
      val c512 = Jupyter.readConnection (connJson "HMAC-SHA512")
      val parts512 = Jupyter.encodeWith ("hmac-sha512", "secret") msg
      val parts384 = Jupyter.encodeWith ("hmac-sha384", "secret") msg
      val upperParts = List.take (parts512, 2) @ [upperHex (List.nth (parts512, 2))] @ List.drop (parts512, 3)
      val badSchemeRejected =
        (ignore (Jupyter.readConnection (connJson "hmac-bogus")); false)
        handle Jupyter.Connection _ => true
      val signBadSchemeRejected =
        (ignore (Jupyter.signWith ("hmac-bogus", "secret", ["a"])); false)
        handle Jupyter.Connection _ => true
    in
      check ("readConnection normalizes signature_scheme", #scheme c512 = "hmac-sha512");
      check ("hmac-sha512 encodeWith/decodeWith round-trips",
             Jupyter.decodeWith ("hmac-sha512", "secret") parts512 = SOME msg);
      check ("hmac-sha384 encodeWith/decodeWith round-trips",
             Jupyter.decodeWith ("hmac-sha384", "secret") parts384 = SOME msg);
      check ("cross-scheme decode rejected",
             Jupyter.decodeWith ("hmac-sha256", "secret") parts512 = NONE);
      check ("case-insensitive uppercase hex HMAC accepted",
             Jupyter.decodeWith ("hmac-sha512", "secret") upperParts = SOME msg);
      check ("unsupported signature_scheme raises Connection",
             badSchemeRejected andalso signBadSchemeRejected)
    end

  fun testSimNetSignedTransport () =
    let
      val w = SimNet.world {
        seed = 0w9191,
        latency = (Time.fromMilliseconds (IntInf.fromInt 1), Time.fromMilliseconds (IntInf.fromInt 3)),
        loss = 0.0, reorder = 0.0, mtu = 1500
      }
      val ip = Option.valOf (IpAddr.fromString "10.4.0.1")
      val h = SimNet.host (w, {name = "jupyter.sim", addresses = [ip]})
      val parts = Jupyter.encodeWith ("hmac-sha512", "sim-key") msg
      val decoded = NetDriver.using (SimNet.driver (w, h), fn () =>
        let
          val shell = Zmtp.bind (Zmtp.Router, {host = "10.4.0.1", port = 5556})
          val client = Zmtp.connect (Zmtp.Dealer, {host = "10.4.0.1", port = Zmtp.port shell}, {identity = SOME "jup-cli"})
          val () = Zmtp.send (client, List.tl parts)
          fun recvWait () =
            case Zmtp.receive shell of
              SOME p => SOME p
            | NONE =>
                (case Zmtp.wait ([shell, client], SOME (Time.fromSeconds (IntInf.fromInt 5))) of
                   [] => NONE
                 | _ => Zmtp.receive shell)
          val wireOpt = recvWait ()
          val () = List.app Zmtp.close [shell, client]
        in
          Option.mapPartial (Jupyter.decodeWith ("hmac-sha512", "sim-key")) wireOpt
        end)
    in
      check ("SimNet Zmtp + Jupyter hmac-sha512 round-trip", decoded = SOME msg)
    end

  fun testSessionIdCsprngB17 () =
    let
      fun isHexChar c =
        (c >= #"0" andalso c <= #"9") orelse (c >= #"a" andalso c <= #"f")
      fun isValidHex32 s =
        String.size s = 32 andalso CharVector.all isHexChar s
      val s1 = Hex.encode (CryptoRandom.osBytes 16)
      val s2 = Hex.encode (CryptoRandom.osBytes 16)
      val w = SimNet.world {
        seed = 0w4242,
        latency = (Time.fromMilliseconds (IntInf.fromInt 1), Time.fromMilliseconds (IntInf.fromInt 2)),
        loss = 0.0, reorder = 0.0, mtu = 1500
      }
      val ip1 = Option.valOf (IpAddr.fromString "10.4.0.2")
      val ip2 = Option.valOf (IpAddr.fromString "10.4.0.3")
      val h1 = SimNet.host (w, {name = "k1.sim", addresses = [ip1]})
      val h2 = SimNet.host (w, {name = "k2.sim", addresses = [ip2]})
      fun bindClose (h, ipStr) =
        NetDriver.using (SimNet.driver (w, h), fn () =>
          let
            val conn = Jupyter.readConnection
              ("{\"shell_port\":5551,\"iopub_port\":5552,\"stdin_port\":5553,\"control_port\":5554,\"hb_port\":5555,\"ip\":\"" ^ ipStr ^ "\",\"key\":\"k1\",\"signature_scheme\":\"hmac-sha256\"}")
            val k = Jupyter.bind conn
            val () = Jupyter.close k
          in true end)
    in
      check ("B17: CryptoRandom.osBytes generates distinct 128-bit hex session IDs and Jupyter.bind/close succeed",
             isValidHex32 s1 andalso isValidHex32 s2 andalso s1 <> s2
             andalso bindClose (h1, "10.4.0.2") andalso bindClose (h2, "10.4.0.3"))
    end

  fun testBindCleanupOnFailure () =
    let
      val w = SimNet.world {
        seed = 0w7777,
        latency = (Time.fromMilliseconds (IntInf.fromInt 1), Time.fromMilliseconds (IntInf.fromInt 2)),
        loss = 0.0, reorder = 0.0, mtu = 1500
      }
      val ip = Option.valOf (IpAddr.fromString "10.4.0.9")
      val h = SimNet.host (w, {name = "cleanup.sim", addresses = [ip]})
      val ok = NetDriver.using (SimNet.driver (w, h), fn () =>
        let
          (* Duplicate port 6001 for shell and control forces failure on second bind. *)
          val dupConn = Jupyter.readConnection
            "{\"shell_port\":6001,\"iopub_port\":6002,\"stdin_port\":6003,\"control_port\":6001,\"hb_port\":6005,\"ip\":\"10.4.0.9\",\"key\":\"k\"}"
          val failed =
            (ignore (Jupyter.bind dupConn); false)
            handle Zmtp.Error _ => true
          (* Port 6001 must have been closed on cleanup so re-binding succeeds. *)
          val goodConn = Jupyter.readConnection
            "{\"shell_port\":6001,\"iopub_port\":6002,\"stdin_port\":6003,\"control_port\":6004,\"hb_port\":6005,\"ip\":\"10.4.0.9\",\"key\":\"k\"}"
          val k = Jupyter.bind goodConn
          val () = Jupyter.close k
        in
          failed
        end)
    in
      check ("partial bind failure closes previously bound sockets", ok)
    end

  val tests =
    Test.describe "jupyter/simnet"
      [Test.it "signature-schemes-bug30" testSignatureSchemesBug30,
       Test.it "simnet-signed-transport" testSimNetSignedTransport,
       Test.it "csprng-session-id-b17" testSessionIdCsprngB17,
       Test.it "bind-cleanup-on-failure" testBindCleanupOnFailure]
end

structure JupyterSimNetMain = Main (struct val name = "jupyter/simnet" val tests = JupyterSimNetTests.tests end)
val () = JupyterSimNetMain.main ()
