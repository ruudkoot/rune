(* Example: concurrent TlsLoop server with SNI virtual hosting, ALPN h2/http1.1,
   OCSP stapling, rotating session ticket key ring, and mTLS client authentication. *)
structure ConcurrentMtlsSniServerExample =
struct
  val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
  val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
  val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)

  fun main () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "mtls-sni-ex")
      val rootKey = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rootCert = X509Builder.issueRootCa rng {subject = PkiName.fromRfc4514 "CN=Mesh CA", notBefore = tStart, notAfter = tEnd, key = rootKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []}
      fun mkSrv host =
        let val k = let val kp = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end
            val c = X509Builder.issueTlsServer rng {subject = PkiName.fromRfc4514 ("CN=" ^ host), dnsNames = [host], ipAddresses = [], notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf k, issuerCert = rootCert, issuerKey = rootKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []}
            val cid = X509Ocsp.makeCertId {hash = PkiAlg.Sha256, issuer = rootCert, subject = c}
            val ocsp = X509Ocsp.issueBasicResponse rng {responderCert = rootCert, responderKey = rootKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, producedAt = tNow, responses = [{certId = cid, status = X509Ocsp.Good, thisUpdate = tStart, nextUpdate = SOME tEnd}], nonce = NONE, includeCerts = []}
        in {identity = {privateKey = k, chain = [c]}, ocspStaple = SOME ocsp, sctList = NONE} : TlsConfig.server_identity end
      val cliKey = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val cliCert = X509Builder.issueTlsClient rng {subject = PkiName.fromRfc4514 "CN=svc-worker-1", notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf cliKey, issuerCert = rootCert, issuerKey = rootKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, sans = [], extraExtensions = []}
      val store = PkiTrustStore.fromCerts [rootCert]
      val ring = TlsSession.newTicketKeyRing rng
      val sniSel = TlsConfig.sniMap {default = NONE, hosts = [("a.mesh.internal", mkSrv "a.mesh.internal"), ("b.mesh.internal", mkSrv "b.mesh.internal")]}
      val sCfg =
        TlsConfig.withServerTicketKeyRing (SOME ring)
          (TlsConfig.withServerClientAuth {mode = TlsConfig.RequireAndVerifyClientCert, trustStore = store, caNames = NONE}
            (TlsConfig.withServerAlpn ["h2", "http/1.1"]
              (TlsConfig.withServerClock (fn () => tNow)
                (TlsConfig.serverDynamic {selectIdentity = sniSel}))))
      val cCfg =
        TlsConfig.withClientIdentity {privateKey = cliKey, chain = [cliCert]}
          (TlsConfig.withClientAlpn ["h2", "http/1.1"]
            (TlsConfig.withClientClock (fn () => tNow) (TlsConfig.client {trustStore = store})))

      val loop = NetLoop.create ()
      val l = Tcp.listen (SockAddr.ip (IpAddr.loopbackV4, 0))
      val addr = hd (NetConn.listenerAddresses l)
      val doneCount = ref 0
      val acceptTk = TlsLoop.acceptEach (loop, sCfg, l, {handshakeTimeout = Time.fromSeconds 10}, fn out =>
        case out of
          TlsLoop.Done sc =>
            let val info = TlsLoop.connectionInfo sc
                val tag = Option.getOpt (#serverName info, "?") ^ ":" ^ Option.getOpt (#alpnProtocol info, "?") ^ ":" ^ Int.toString (length (#verifiedChain info))
                val _ = TlsLoop.write (loop, sc, [Word8VectorSlice.full (Byte.stringToBytes tag)], fn _ =>
                  ignore (TlsLoop.shutdownWrite (loop, sc, fn _ => TlsLoop.close sc)))
            in () end
        | _ => ())
      val gotRef = ref ([] : string list)
      fun dial host =
        ignore (TlsLoop.connect (loop, cCfg, {host = SOME host, remote = addr, deadline = NetDeadline.after (Time.fromSeconds 10), settings = []}, fn out =>
          case out of
            TlsLoop.Done cc =>
              let val b = Word8Array.array (128, 0w0)
                  val _ = TlsLoop.read (loop, cc, Word8ArraySlice.full b, fn rout =>
                    (case rout of TlsLoop.Done n => gotRef := Byte.bytesToString (Word8ArraySlice.vector (Word8ArraySlice.slice (b, 0, SOME n))) :: !gotRef | _ => ();
                     TlsLoop.close cc;
                     doneCount := !doneCount + 1;
                     if !doneCount = 2 then NetLoop.cancel acceptTk else ()))
              in () end
          | _ => (doneCount := !doneCount + 1; if !doneCount = 2 then NetLoop.cancel acceptTk else ())))
      val () = (dial "a.mesh.internal"; dial "b.mesh.internal")
      val () = NetLoop.runUntil (loop, NetDeadline.after (Time.fromSeconds 10))
      val () = NetConn.closeListener l
    in
      if List.exists (fn s => s = "a.mesh.internal:h2:2") (!gotRef)
         andalso List.exists (fn s => s = "b.mesh.internal:h2:2") (!gotRef) then
        print "OK tls/concurrent_mtls_sni_server\n"
      else raise Fail ("unexpected vhost results: " ^ String.concatWith "," (!gotRef))
    end
end

val () = ConcurrentMtlsSniServerExample.main ()
