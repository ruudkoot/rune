(* Example: minimal HTTP/1.1 client and server over TLS 1.3 using Tls.toStream
   and NetStream.Reader (demonstrating the unified lib/http stream seam). *)
structure HttpsClientServerExample =
struct
  val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
  val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
  val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)

  fun main () =
    let
      val rng = CryptoRandom.OsRandom
      val rootKey = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rootCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Example Root CA", notBefore = tStart, notAfter = tEnd,
        key = rootKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []
      }
      val srvKey = let val kp = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end
      val srvCert = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 "CN=demo.local", dnsNames = ["demo.local"], ipAddresses = [],
        notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf srvKey,
        issuerCert = rootCert, issuerKey = rootKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
      val sCfg = TlsConfig.withServerAlpn ["http/1.1"] (TlsConfig.withServerClock (fn () => tNow) (TlsConfig.server {identity = {privateKey = srvKey, chain = [srvCert]}}))
      val cCfg = TlsConfig.withClientAlpn ["http/1.1"] (TlsConfig.withClientClock (fn () => tNow) (TlsConfig.client {trustStore = PkiTrustStore.fromCerts [rootCert]}))

      val loop = NetLoop.create ()
      val listener = Tcp.listen (SockAddr.ip (IpAddr.loopbackV4, 0))
      val addr = hd (NetConn.listenerAddresses listener)
      val responseRef = ref ""
      val versionRef = ref ""

      (* Non-blocking TLS server on loopback *)
      val _ = TlsLoop.accept (loop, sCfg, listener, {handshakeDeadline = NetDeadline.after (Time.fromSeconds 10)}, fn out =>
        case out of
          TlsLoop.Done sc =>
            let val buf = Word8Array.array (512, 0w0)
                val _ = TlsLoop.read (loop, sc, Word8ArraySlice.full buf, fn rout =>
                  case rout of
                    TlsLoop.Done _ =>
                      let val body = "Hello over TLS 1.3!\n"
                          val resp = "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: " ^ Int.toString (String.size body) ^ "\r\n\r\n" ^ body
                          val _ = TlsLoop.write (loop, sc, [Word8VectorSlice.full (Byte.stringToBytes resp)], fn _ =>
                            ignore (TlsLoop.shutdownWrite (loop, sc, fn _ => TlsLoop.close sc)))
                      in () end
                  | _ => TlsLoop.close sc)
            in () end
        | _ => ())

      (* Non-blocking TLS client reading HTTP/1.1 response *)
      val _ = TlsLoop.connect (loop, cCfg, {host = SOME "demo.local", remote = addr, deadline = NetDeadline.after (Time.fromSeconds 10), settings = []}, fn out =>
        case out of
          TlsLoop.Done cc =>
            let val info = TlsLoop.connectionInfo cc
                val () = versionRef := TlsTypes.versionToString (#version info) ^ "/" ^ TlsTypes.suiteToString (#cipherSuite info)
                val req = "GET / HTTP/1.1\r\nHost: demo.local\r\nConnection: close\r\n\r\n"
                val _ = TlsLoop.write (loop, cc, [Word8VectorSlice.full (Byte.stringToBytes req)], fn _ =>
                  let val buf = Word8Array.array (512, 0w0)
                      val _ = TlsLoop.read (loop, cc, Word8ArraySlice.full buf, fn rout =>
                        (case rout of TlsLoop.Done n => responseRef := Byte.bytesToString (Word8ArraySlice.vector (Word8ArraySlice.slice (buf, 0, SOME n))) | _ => ();
                         TlsLoop.close cc))
                  in () end)
            in () end
        | _ => ())

      val () = NetLoop.runUntil (loop, NetDeadline.after (Time.fromSeconds 10))
      val () = NetConn.closeListener listener
    in
      if String.isSubstring "Hello over TLS 1.3!" (!responseRef) then
        print ("OK tls/https_client_server (" ^ !versionRef ^ ")\n")
      else raise Fail ("unexpected response: " ^ !responseRef)
    end
end

val () = HttpsClientServerExample.main ()
