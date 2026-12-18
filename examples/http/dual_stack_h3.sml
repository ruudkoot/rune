(* Example: Dual-stack HTTPS (HTTP/1.1 + HTTP/2) and HTTP/3 (QUIC) server with automatic Alt-Svc upgrade. *)
structure HttpDualStackH3Example =
struct
  fun main () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "example-dual-h3")
      val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
      val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
      val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rc = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Dual H3 CA", notBefore = tStart, notAfter = tEnd,
        key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []
      }
      val sk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val sc = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 "CN=h3.example.test", dnsNames = ["h3.example.test"], ipAddresses = [],
        notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf sk,
        issuerCert = rc, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
      val cTls = TlsConfig.withClientClock (fn () => tNow) (TlsConfig.client {trustStore = PkiTrustStore.fromCerts [rc]})
      val sTls = TlsConfig.server {identity = {chain = [sc], privateKey = sk}}
      val w = SimNet.world {seed = 0w9, latency = (Time.fromMilliseconds (IntInf.fromInt 3), Time.fromMilliseconds (IntInf.fromInt 6)), loss = 0.0, reorder = 0.0, mtu = 1400}
      val ip1 = Option.valOf (IpAddr.fromString "10.8.0.1")
      val ip2 = Option.valOf (IpAddr.fromString "10.8.0.2")
      val hCli = SimNet.host (w, {name = "cli", addresses = [ip1]})
      val hSrv = SimNet.host (w, {name = "h3.example.test", addresses = [ip2]})
      val lp = SimNet.loop w
      val d = HttpServer.defaultConfig ()
      val sCfg : HttpServer.server_config = {
        tls = SOME sTls, enableHttp1 = true, enableHttp2 = true, enableHttp3 = true,
        advertiseAltSvc = true, autoCompress = false, requireQuicRetry = false,
        limits = #limits d, clock = fn () => tNow
      }
      val srv = NetDriver.using (SimNet.driver (w, hSrv), fn () =>
        HttpServer.listenAll (lp, {
          addr = SockAddr.ip (ip2, 8443), config = sCfg,
          handler = fn req => HttpTypes.textResponse (HttpTypes.statusOk, HttpTypes.versionToString (#version req))
        }))
      val (v1, v2) = NetDriver.using (SimNet.driver (w, hCli), fn () =>
        let
          val cd = HttpClient.defaultConfig ()
          val cli = HttpClient.new {
            tls = SOME cTls, quicVersion = TlsQuic.quicVersion1, resolver = SimNet.resolver w,
            protocolPolicy = HttpClient.Auto, enableAltSvc = true, cookieJar = NONE,
            proxy = HttpClient.NoProxy, followRedirects = true, maxRedirects = 5,
            autoDecompress = true, defaultHeaders = #defaultHeaders cd,
            connectTimeout = #connectTimeout cd, requestTimeout = #requestTimeout cd,
            limits = #limits cd, clock = fn () => tNow
          }
          val r1 = HttpClient.get (cli, "https://h3.example.test:8443/")
          val r2 = HttpClient.get (cli, "https://h3.example.test:8443/")
        in (HttpTypes.readBodyText {maxBytes = 64} (#body r1), HttpTypes.readBodyText {maxBytes = 64} (#body r2)) end)
      val () = NetDriver.using (SimNet.driver (w, hSrv), fn () => HttpServer.shutdown srv)
    in
      print ("first=" ^ v1 ^ " second=" ^ v2 ^ "\n")
    end
end
val () = HttpDualStackH3Example.main ()
