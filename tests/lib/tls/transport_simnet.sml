(* libraries: test/unit binary digest calendar crypto pki net/addr net net/sim tls *)
(* Direct-style Tls (NetStream + Tcp) and non-blocking TlsLoop over deterministic SimNet. *)
structure TlsTransportSimNetTests =
struct
  val check = Expect.that

  val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
  val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
  val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)
  fun fixedClock () = tNow

  fun mkFixture () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "simnet-tls-pki")
      val rootKey = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rootCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=SimNet Root CA",
        notBefore = tStart, notAfter = tEnd, key = rootKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []
      }
      val srvKey = let val kp = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end
      val srvCert = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 "CN=api.sim.test",
        dnsNames = ["api.sim.test"], ipAddresses = [],
        notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf srvKey,
        issuerCert = rootCert, issuerKey = rootKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
    in {store = PkiTrustStore.fromCerts [rootCert], srvId = {privateKey = srvKey, chain = [srvCert]}} end

  val fix = mkFixture ()

  (* Run a full HTTPS-like exchange in SimNet with latency, loss, and bandwidth limit,
     returning (responseText, negotiatedAlpn, trace) *)
  fun runSimScenario (seed : Word64.word, loss : real) =
    let
      val w = SimNet.world {seed = seed, latency = (Time.fromMilliseconds 5, Time.fromMilliseconds 15), loss = loss, reorder = 0.0, mtu = 1500}
      val srvHost = SimNet.host (w, {name = "api.sim.test", addresses = [IpAddr.v4 (0w10, 0w0, 0w0, 0w1)]})
      val cliHost = SimNet.host (w, {name = "client.sim.test", addresses = [IpAddr.v4 (0w10, 0w0, 0w0, 0w2)]})
      val () = SimNet.link (w, cliHost, srvHost, {latency = Time.fromMilliseconds 10, loss = loss, bandwidth = SOME 262144})
      val loop = SimNet.loop w

      val sCfg =
        TlsConfig.withServerAlpn ["http/1.1"]
          (TlsConfig.withServerClock fixedClock
            (TlsConfig.withServerRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "sim-srv"))
              (TlsConfig.server {identity = #srvId fix})))
      val cCfg =
        TlsConfig.withClientAlpn ["http/1.1"]
          (TlsConfig.withClientClock fixedClock
            (TlsConfig.withClientRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "sim-cli"))
              (TlsConfig.client {trustStore = #store fix})))

      val listener = NetDriver.using (SimNet.driver (w, srvHost), fn () =>
        Tcp.listen (SockAddr.ip (IpAddr.v4 (0w10, 0w0, 0w0, 0w1), 443)))

      (* Server runs non-blocking TlsLoop on SimNet's shared event loop *)
      val acceptTk = TlsLoop.accept (loop, sCfg, listener, {handshakeDeadline = NetDeadline.never}, fn out =>
        case out of
          TlsLoop.Done tc =>
            let
              val buf = Word8Array.array (1024, 0w0)
              val _ = TlsLoop.read (loop, tc, Word8ArraySlice.full buf, fn rout =>
                case rout of
                  TlsLoop.Done n =>
                    let
                      val req = Byte.bytesToString (Word8ArraySlice.vector (Word8ArraySlice.slice (buf, 0, SOME n)))
                      val resp = "HTTP/1.1 200 OK\r\nContent-Length: " ^ Int.toString (String.size req) ^ "\r\n\r\n" ^ req
                      val _ = TlsLoop.write (loop, tc, [Word8VectorSlice.full (Byte.stringToBytes resp)], fn _ =>
                        let val _ = TlsLoop.shutdownWrite (loop, tc, fn _ => TlsLoop.close tc) in () end)
                    in () end
                | _ => TlsLoop.close tc)
            in () end
        | _ => ())
      val _ = acceptTk

      (* Client runs direct-style Tls.connectHost + Tls.toStream + NetStream.Reader! *)
      val (respLine, respBody, alpn) = SimNet.run (w, fn () =>
        NetDriver.using (SimNet.driver (w, cliHost), fn () =>
          let
            val conn = Tls.connectHost' (cCfg, {
              host = "api.sim.test", port = 443, resolver = SimNet.resolver w,
              family = NetResolver.AnyFamily, deadline = NetDeadline.after (Time.fromSeconds 30),
              attemptDelay = Tcp.defaultAttemptDelay, settings = []
            })
            val info = Tls.connectionInfo conn
            val stream = Tls.toStream conn
            val () = NetStream.writeString (stream, "GET /hello HTTP/1.1\r\nHost: api.sim.test\r\n\r\n")
            val rdr = NetStream.Reader.new (stream, 256)
            val statusLine = Option.valOf (NetStream.Reader.line (rdr, 1024))
            val _ = NetStream.Reader.line (rdr, 1024) (* Content-Length *)
            val _ = NetStream.Reader.line (rdr, 1024) (* empty line *)
            val body = Byte.bytesToString (NetStream.readAll {maxBytes = 65536} (NetStream.Reader.rest rdr))
            val () = Tls.close conn
          in (statusLine, body, #alpnProtocol info) end))
      val () = NetConn.closeListener listener
    in (respLine, respBody, alpn, SimNet.trace w) end

  fun testSimNetAndDeterminism () =
    let
      val (l1, b1, a1, tr1) = runSimScenario (0w12345, 0.0)
      val (l2, b2, a2, tr2) = runSimScenario (0w12345, 0.0)
      val (l3, b3, a3, _)   = runSimScenario (0w99999, 0.15) (* 15% packet loss! *)
      val req = "GET /hello HTTP/1.1\r\nHost: api.sim.test\r\n\r\n"
    in
      check ("SimNet direct Tls + TlsLoop HTTPS exchange succeeds",
             l1 = "HTTP/1.1 200 OK" andalso b1 = req andalso a1 = SOME "http/1.1");
      check ("SimNet + CryptoRandom DRBG produces bit-for-bit identical traces",
             l1 = l2 andalso b1 = b2 andalso a1 = a2 andalso tr1 = tr2 andalso not (null tr1));
      check ("SimNet survives 15% TCP packet loss during TLS 1.3 handshake + transfer",
             l3 = "HTTP/1.1 200 OK" andalso b3 = req andalso a3 = SOME "http/1.1");
      (* Scatter-gather Tls.write across multiple slices *)
      let
        val w = SimNet.world {seed = 0w5555, latency = (Time.fromMilliseconds 2, Time.fromMilliseconds 5), loss = 0.0, reorder = 0.0, mtu = 1500}
        val srvHost = SimNet.host (w, {name = "api.sim.test", addresses = [IpAddr.v4 (0w10, 0w0, 0w2, 0w1)]})
        val cliHost = SimNet.host (w, {name = "sgcli.sim.test", addresses = [IpAddr.v4 (0w10, 0w0, 0w2, 0w2)]})
        val loop = SimNet.loop w
        val sCfg =
          TlsConfig.withServerClock fixedClock
            (TlsConfig.withServerRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "sg-srv"))
              (TlsConfig.server {identity = #srvId fix}))
        val cCfg =
          TlsConfig.withClientClock fixedClock
            (TlsConfig.withClientRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "sg-cli"))
              (TlsConfig.client {trustStore = #store fix}))
        val listener = NetDriver.using (SimNet.driver (w, srvHost), fn () =>
          Tcp.listen (SockAddr.ip (IpAddr.v4 (0w10, 0w0, 0w2, 0w1), 443)))
        val srvRec = ByteBuf.new 64
        val _ = TlsLoop.accept (loop, sCfg, listener, {handshakeDeadline = NetDeadline.never}, fn out =>
          case out of
            TlsLoop.Done tc =>
              let
                val buf = Word8Array.array (256, 0w0)
                fun rdLoop () =
                  ignore (TlsLoop.read (loop, tc, Word8ArraySlice.full buf, fn rout =>
                    case rout of
                      TlsLoop.Done 0 =>
                        ignore (TlsLoop.write (loop, tc, [Word8VectorSlice.full (ByteBuf.toVector srvRec)], fn _ =>
                          ignore (TlsLoop.shutdownWrite (loop, tc, fn _ => TlsLoop.close tc))))
                    | TlsLoop.Done n =>
                        (ByteBuf.pushBytes (srvRec, Word8ArraySlice.vector (Word8ArraySlice.slice (buf, 0, SOME n)));
                         rdLoop ())
                    | _ => TlsLoop.close tc))
              in rdLoop () end
          | _ => ())
        val sgEcho = SimNet.run (w, fn () =>
          NetDriver.using (SimNet.driver (w, cliHost), fn () =>
            let
              val conn = Tls.connectHost' (cCfg, {
                host = "api.sim.test", port = 443, resolver = SimNet.resolver w,
                family = NetResolver.AnyFamily, deadline = NetDeadline.after (Time.fromSeconds 10),
                attemptDelay = Tcp.defaultAttemptDelay, settings = []
              })
              val n = Tls.write (conn, [
                Word8VectorSlice.full (Byte.stringToBytes "part1-"),
                Word8VectorSlice.full (Byte.stringToBytes "part2-"),
                Word8VectorSlice.full (Byte.stringToBytes "part3")
              ])
              val () = Tls.shutdownWrite conn
              val got = Byte.bytesToString (NetStream.readAll {maxBytes = 65536} (Tls.toStream conn))
              val () = Tls.close conn
            in (n, got) end))
        val () = NetConn.closeListener listener
      in
        check ("Tls.write scatter-gather slice list", sgEcho = (17, "part1-part2-part3"))
      end
    end

  fun testSimNetPartitionAndTimeout () =
    let
      val w = SimNet.world {seed = 0w77, latency = (Time.fromMilliseconds 5, Time.fromMilliseconds 5), loss = 0.0, reorder = 0.0, mtu = 1500}
      val srvHost = SimNet.host (w, {name = "api.sim.test", addresses = [IpAddr.v4 (0w10, 0w0, 0w1, 0w1)]})
      val cliHost = SimNet.host (w, {name = "cli.sim.test", addresses = [IpAddr.v4 (0w10, 0w0, 0w1, 0w2)]})
      val () = SimNet.partition (w, [cliHost], [srvHost])
      val cCfg = TlsConfig.withClientClock fixedClock (TlsConfig.withClientRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "t")) (TlsConfig.client {trustStore = #store fix}))
      val timedOut = SimNet.run (w, fn () =>
        NetDriver.using (SimNet.driver (w, cliHost), fn () =>
          (ignore (Tls.connect (cCfg, {host = SOME "api.sim.test", remote = SockAddr.ip (IpAddr.v4 (0w10, 0w0, 0w1, 0w1), 443), deadline = NetDeadline.after (Time.fromMilliseconds 250)}));
           false)
          handle NetError.Error {kind = NetError.TimedOut, ...} => true
               | _ => false))
    in
      check ("Partitioned TLS handshake fires virtual-clock NetError.TimedOut", timedOut)
    end

  fun testRealLoopbackTlsAndTlsLoop () =
    let
      val loop = NetLoop.create ()
      val sCfg = TlsConfig.withServerAlpn ["h2"] (TlsConfig.withServerClock fixedClock (TlsConfig.server {identity = #srvId fix}))
      val cCfg = TlsConfig.withClientAlpn ["h2"] (TlsConfig.withClientClock fixedClock (TlsConfig.client {trustStore = #store fix}))
      val l = Tcp.listen (SockAddr.ip (IpAddr.loopbackV4, 0))
      val addr = hd (NetConn.listenerAddresses l)
      val gotRef = ref ""
      val alpnRef = ref (NONE : string option)
      val _ = TlsLoop.accept (loop, sCfg, l, {handshakeDeadline = NetDeadline.after (Time.fromSeconds 10)}, fn out =>
        case out of
          TlsLoop.Done sc =>
            let val b = Word8Array.array (128, 0w0)
                val _ = TlsLoop.read (loop, sc, Word8ArraySlice.full b, fn rout =>
                  case rout of
                    TlsLoop.Done n =>
                      let val msg = Word8ArraySlice.vector (Word8ArraySlice.slice (b, 0, SOME n))
                          val _ = TlsLoop.write (loop, sc, [Word8VectorSlice.full msg], fn _ =>
                            let val _ = TlsLoop.shutdownWrite (loop, sc, fn _ => TlsLoop.close sc) in () end)
                      in () end
                  | _ => TlsLoop.close sc)
            in () end
        | _ => ())
      val _ = TlsLoop.connect (loop, cCfg, {host = SOME "api.sim.test", remote = addr, deadline = NetDeadline.after (Time.fromSeconds 10), settings = []}, fn out =>
        case out of
          TlsLoop.Done cc =>
            (alpnRef := #alpnProtocol (TlsLoop.connectionInfo cc);
             ignore (TlsLoop.write (loop, cc, [Word8VectorSlice.full (Byte.stringToBytes "loopback-h2")], fn _ =>
               let val b = Word8Array.array (128, 0w0)
               in ignore (TlsLoop.read (loop, cc, Word8ArraySlice.full b, fn rout =>
                 (case rout of TlsLoop.Done n => gotRef := Byte.bytesToString (Word8ArraySlice.vector (Word8ArraySlice.slice (b, 0, SOME n))) | _ => ();
                  TlsLoop.close cc))) end)))
        | _ => ())
      val () = NetLoop.runUntil (loop, NetDeadline.after (Time.fromSeconds 10))
      val () = NetConn.closeListener l
    in
      check ("Real loopback epoll/poll TlsLoop client <-> server ALPN h2 echo",
             !gotRef = "loopback-h2" andalso !alpnRef = SOME "h2")
    end

  val tests =
    Test.describe "tls/transport-simnet"
      [Test.it "simnet-https-and-trace-determinism" testSimNetAndDeterminism,
       Test.it "simnet-partition-deadline" testSimNetPartitionAndTimeout,
       Test.it "real-loopback-tlsloop" testRealLoopbackTlsAndTlsLoop]
end

structure TlsTransportSimNetMain = Main (struct val name = "tls/transport-simnet" val tests = TlsTransportSimNetTests.tests end)
val () = TlsTransportSimNetMain.main ()
