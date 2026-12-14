(* Example: deterministic TLS 1.3 handshake and KeyUpdate under SimNet with
   10% packet loss, simulated latency, and bit-for-bit reproducible trace. *)
structure SimNetFaultHandshakeExample =
struct
  val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
  val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
  val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)

  fun runOnce () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "simnet-ex-pki")
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rc = X509Builder.issueRootCa rng {subject = PkiName.fromRfc4514 "CN=Sim CA", notBefore = tStart, notAfter = tEnd, key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []}
      val sk = let val kp = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end
      val sc = X509Builder.issueTlsServer rng {subject = PkiName.fromRfc4514 "CN=sim.example", dnsNames = ["sim.example"], ipAddresses = [], notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf sk, issuerCert = rc, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []}

      val w = SimNet.world {seed = 0w4242, latency = (Time.fromMilliseconds 10, Time.fromMilliseconds 25), loss = 0.10, reorder = 0.0, mtu = 1500}
      val sHost = SimNet.host (w, {name = "sim.example", addresses = [IpAddr.v4 (0w10, 0w1, 0w0, 0w1)]})
      val cHost = SimNet.host (w, {name = "client.example", addresses = [IpAddr.v4 (0w10, 0w1, 0w0, 0w2)]})
      val loop = SimNet.loop w
      val sCfg = TlsConfig.withServerClock (fn () => tNow) (TlsConfig.withServerRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "s")) (TlsConfig.server {identity = {privateKey = sk, chain = [sc]}}))
      val cCfg = TlsConfig.withClientClock (fn () => tNow) (TlsConfig.withClientRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "c")) (TlsConfig.client {trustStore = PkiTrustStore.fromCerts [rc]}))

      val l = NetDriver.using (SimNet.driver (w, sHost), fn () => Tcp.listen (SockAddr.ip (IpAddr.v4 (0w10, 0w1, 0w0, 0w1), 443)))
      val _ = TlsLoop.accept (loop, sCfg, l, {handshakeDeadline = NetDeadline.never}, fn out =>
        case out of
          TlsLoop.Done sc =>
            let val b = Word8Array.array (128, 0w0)
                val _ = TlsLoop.read (loop, sc, Word8ArraySlice.full b, fn rout =>
                  case rout of
                    TlsLoop.Done n =>
                      let val v = Word8ArraySlice.vector (Word8ArraySlice.slice (b, 0, SOME n))
                      in ignore (TlsLoop.write (loop, sc, [Word8VectorSlice.full v], fn _ =>
                           ignore (TlsLoop.shutdownWrite (loop, sc, fn _ => TlsLoop.close sc)))) end
                  | _ => TlsLoop.close sc)
            in () end
        | _ => ())

      val echoed = SimNet.run (w, fn () =>
        NetDriver.using (SimNet.driver (w, cHost), fn () =>
          let
            val conn = Tls.connectHost' (cCfg, {
              host = "sim.example", port = 443, resolver = SimNet.resolver w,
              family = NetResolver.AnyFamily, deadline = NetDeadline.after (Time.fromSeconds 30),
              attemptDelay = Tcp.defaultAttemptDelay, settings = []
            })
            val () = Tls.keyUpdate (conn, {requestPeerUpdate = true})
            val () = Tls.writeString (conn, "deterministic-tls13")
            val got = Byte.bytesToString (Tls.readVec (conn, 64))
            val () = Tls.close conn
          in got end))
      val () = NetConn.closeListener l
    in (echoed, SimNet.trace w) end

  fun main () =
    let
      val (e1, tr1) = runOnce ()
      val (e2, tr2) = runOnce ()
    in
      if e1 = "deterministic-tls13" andalso e1 = e2 andalso tr1 = tr2 then
        print ("OK tls/simnet_fault_handshake (" ^ Int.toString (length tr1) ^ " deterministic events)\n")
      else raise Fail "SimNet determinism or echo mismatch"
    end
end

val () = SimNetFaultHandshakeExample.main ()
