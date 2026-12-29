(* libraries: test/unit binary digest calendar crypto pki net/addr net tls *)
(* Comprehensive sans-I/O TLS 1.3, TLS 1.2, and RFC 9001 QUIC-TLS handshake tests. *)
structure TlsHandshakeTests =
struct
  val check = Expect.that

  val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0) (* 2025-01-01 *)
  val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0) (* 2026-01-01 *)
  val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0) (* 2030-01-01 *)
  fun fixedClock () = tNow

  fun mkRng seed = CryptoRandom.drbgFromSeed (Byte.stringToBytes seed)

  fun genEcP256 rng =
    let val kp = Ec.generateKey rng Ec.P256
    in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end

  fun genEd25519 rng =
    let val kp = Ec.ed25519GenerateKey rng
    in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end

  fun genRsa2048 rng = PkiKey.PrivRsa (Rsa.generateKey rng {bits = 2048, e = IntInf.fromInt 65537})

  (* Build a reusable test PKI: Root CA + ECDSA server + Ed25519 server + RSA server + mTLS client *)
  val pkiFixture =
    let
      val rng = mkRng "tls-test-pki-fixture-v1"
      val rootKey = genEcP256 rng
      val rootCert = X509Builder.issueRootCa rng {
        subject = PkiName.fromRfc4514 "CN=Rune Test Root CA,O=Rune",
        notBefore = tStart, notAfter = tEnd,
        key = rootKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1,
        extraExtensions = []
      }
      val srvEcKey = genEcP256 rng
      val srvEcCert = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 "CN=alpha.example.com",
        dnsNames = ["alpha.example.com", "*.alpha.example.com"],
        ipAddresses = [Word8Vector.fromList [0w127, 0w0, 0w0, 0w1]],
        notBefore = tStart, notAfter = tEnd,
        subjectPublicKey = PkiKey.publicOf srvEcKey,
        issuerCert = rootCert, issuerKey = rootKey,
        sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
      val srvEdKey = genEd25519 rng
      val srvEdCert = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 "CN=beta.example.com",
        dnsNames = ["beta.example.com"], ipAddresses = [],
        notBefore = tStart, notAfter = tEnd,
        subjectPublicKey = PkiKey.publicOf srvEdKey,
        issuerCert = rootCert, issuerKey = rootKey,
        sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        extraExtensions = [X509Ext.make {critical = false, value = X509Ext.ExtTlsFeature [5]}]
      }
      val srvRsaKey = genRsa2048 rng
      val srvRsaCert = X509Builder.issueTlsServer rng {
        subject = PkiName.fromRfc4514 "CN=rsa.example.com",
        dnsNames = ["rsa.example.com"], ipAddresses = [],
        notBefore = tStart, notAfter = tEnd,
        subjectPublicKey = PkiKey.publicOf srvRsaKey,
        issuerCert = rootCert, issuerKey = rootKey,
        sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []
      }
      val cliKey = genEcP256 rng
      val cliCert = X509Builder.issueTlsClient rng {
        subject = PkiName.fromRfc4514 "CN=client1.example.com",
        notBefore = tStart, notAfter = tEnd,
        subjectPublicKey = PkiKey.publicOf cliKey,
        issuerCert = rootCert, issuerKey = rootKey,
        sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        sans = [], extraExtensions = []
      }
      val store = PkiTrustStore.fromCerts [rootCert]
      (* Valid Good OCSP staple for srvEdCert (Must-Staple!) *)
      val cidEd = X509Ocsp.makeCertId {hash = PkiAlg.Sha256, issuer = rootCert, subject = srvEdCert}
      val ocspGoodEd = X509Ocsp.issueBasicResponse rng {
        responderCert = rootCert, responderKey = rootKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        producedAt = tNow,
        responses = [{certId = cidEd, status = X509Ocsp.Good, thisUpdate = tStart, nextUpdate = SOME tEnd}],
        nonce = NONE, includeCerts = []
      }
      val ocspRevokedEd = X509Ocsp.issueBasicResponse rng {
        responderCert = rootCert, responderKey = rootKey, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256,
        producedAt = tNow,
        responses = [{certId = cidEd, status = X509Ocsp.Revoked {revocationTime = tStart, reason = SOME X509Crl.KeyCompromise}, thisUpdate = tStart, nextUpdate = SOME tEnd}],
        nonce = NONE, includeCerts = []
      }
      (* CT log & SCT for srvEcCert *)
      val ctLogKey = genEcP256 rng
      val ctLog = PkiCt.makeLog (PkiKey.publicOf ctLogKey)
      val sct1 = PkiCt.issueSct rng {logKey = ctLogKey, cert = srvEcCert, origin = PkiCt.TlsOrOcsp, timestampMs = IntInf.fromInt 1767225600000}
      val sctListEc = PkiCt.encodeSctList [sct1]
    in {
      rootCert = rootCert, rootKey = rootKey, store = store,
      srvEcId = {privateKey = srvEcKey, chain = [srvEcCert]},
      srvEdId = {privateKey = srvEdKey, chain = [srvEdCert]},
      srvRsaId = {privateKey = srvRsaKey, chain = [srvRsaCert]},
      cliId = {privateKey = cliKey, chain = [cliCert]},
      srvEcCert = srvEcCert, srvEdCert = srvEdCert,
      ocspGoodEd = ocspGoodEd, ocspRevokedEd = ocspRevokedEd,
      ctLog = ctLog, sctListEc = sctListEc
    } end

  fun pumpEngines (cli : TlsEngine.engine, srv : TlsEngine.engine) =
    let
      fun lp 0 = raise Fail "TLS engine pump did not converge"
        | lp k =
            let
              val cOut = TlsEngine.takeWire cli
              val () = if Word8Vector.length cOut > 0 then TlsEngine.feedWire (srv, Word8VectorSlice.full cOut) else ()
              val sOut = TlsEngine.takeWire srv
              val () = if Word8Vector.length sOut > 0 then TlsEngine.feedWire (cli, Word8VectorSlice.full sOut) else ()
            in
              if TlsEngine.hasWireOut cli orelse TlsEngine.hasWireOut srv then lp (k - 1) else ()
            end
    in lp 32 end

  fun exchangeApp (cli, srv, msg1, msg2) =
    let
      val _ = TlsEngine.writeApp (cli, Word8VectorSlice.full msg1)
      val () = pumpEngines (cli, srv)
      val gotSrv = TlsEngine.takeApp (srv, Word8Vector.length msg1 + 16)
      val _ = TlsEngine.writeApp (srv, Word8VectorSlice.full msg2)
      val () = pumpEngines (cli, srv)
      val gotCli = TlsEngine.takeApp (cli, Word8Vector.length msg2 + 16)
    in gotSrv = msg1 andalso gotCli = msg2 end

  fun baseClient () =
    TlsConfig.withClientClock fixedClock (TlsConfig.withClientRng (mkRng "cli") (TlsConfig.client {trustStore = #store pkiFixture}))

  fun baseServer id =
    TlsConfig.withServerClock fixedClock (TlsConfig.withServerRng (mkRng "srv") (TlsConfig.server {identity = id}))

  fun testTls13SuitesGroupsHrrAndFeatures () =
    let
      (* 1. All 5 TLS 1.3 cipher suites *)
      val all5Suites = [
        TlsTypes.Tls13Aes128GcmSha256, TlsTypes.Tls13Aes256GcmSha384,
        TlsTypes.Tls13ChaCha20Poly1305Sha256, TlsTypes.Tls13Aes128CcmSha256, TlsTypes.Tls13Aes128Ccm8Sha256
      ]
      val suitesOk = List.all (fn su =>
        let
          val cCfg = TlsConfig.withClientSuites [su] (TlsConfig.withClientTls13Only (baseClient ()))
          val sCfg = TlsConfig.withServerSuites [su] (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture)))
          val cli = TlsEngine.newClient (cCfg, {host = SOME "alpha.example.com"})
          val srv = TlsEngine.newServer sCfg
          val () = pumpEngines (cli, srv)
          val ok = exchangeApp (cli, srv, Byte.stringToBytes "ping", Byte.stringToBytes "pong")
          val info = Option.valOf (TlsEngine.connectionInfo cli)
        in ok andalso #version info = TlsTypes.Tls13 andalso #cipherSuite info = su end) all5Suites

      (* 2. HelloRetryRequest + Secp384r1 + X448 + Ffdhe2048 *)
      val hrrOk =
        let
          (* Client offers X25519 key_share first, Secp384r1 in supported_groups; server requires Secp384r1 -> HRR! *)
          val cCfg = TlsConfig.withClientGroups [TlsTypes.X25519, TlsTypes.Secp384r1] (TlsConfig.withClientTls13Only (baseClient ()))
          val sCfg = TlsConfig.withServerGroups [TlsTypes.Secp384r1] (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture)))
          val cli = TlsEngine.newClient (cCfg, {host = SOME "alpha.example.com"})
          val srv = TlsEngine.newServer sCfg
          val () = pumpEngines (cli, srv)
          val info = Option.valOf (TlsEngine.connectionInfo cli)
        in #namedGroup info = SOME TlsTypes.Secp384r1 andalso exchangeApp (cli, srv, Byte.stringToBytes "hrr-ok", Byte.stringToBytes "yes") end

      val x448FfdheOk = List.all (fn g =>
        let
          val cCfg = TlsConfig.withClientGroups [g] (TlsConfig.withClientTls13Only (baseClient ()))
          val sCfg = TlsConfig.withServerGroups [g] (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture)))
          val cli = TlsEngine.newClient (cCfg, {host = SOME "alpha.example.com"})
          val srv = TlsEngine.newServer sCfg
          val () = pumpEngines (cli, srv)
        in #namedGroup (Option.valOf (TlsEngine.connectionInfo cli)) = SOME g end) [TlsTypes.X448, TlsTypes.Secp521r1, TlsTypes.Ffdhe2048]

      (* 3. SNI virtual hosting + ALPN + OCSP Must-Staple + CT SCTs + SPKI pin + KeyUpdate + Exporter + SSLKEYLOGFILE *)
      val keyLogs = ref ([] : string list)
      val ecSi : TlsConfig.server_identity = {identity = #srvEcId pkiFixture, ocspStaple = NONE, sctList = SOME (#sctListEc pkiFixture)}
      val edSi : TlsConfig.server_identity = {identity = #srvEdId pkiFixture, ocspStaple = SOME (#ocspGoodEd pkiFixture), sctList = NONE}
      val sniSel = TlsConfig.sniMap {default = NONE, hosts = [("alpha.example.com", ecSi), ("beta.example.com", edSi)]}
      val vhostSrv =
        TlsConfig.withServerAlpn ["h2", "http/1.1"]
          (TlsConfig.withServerRequireAlpn true
            (TlsConfig.withServerClock fixedClock
              (TlsConfig.withServerRng (mkRng "vhost") (TlsConfig.serverDynamic {selectIdentity = sniSel}))))

      (* Connect to alpha.example.com with CT log + SPKI pin + KeyLog *)
      val pinAlpha = X509.spkiSha256 (#srvEcCert pkiFixture)
      val cAlphaCfg =
        TlsConfig.withClientKeyLog (SOME (fn l => keyLogs := l :: !keyLogs))
          (TlsConfig.withClientSpkiPins [pinAlpha]
            (TlsConfig.withClientCt {logs = [#ctLog pkiFixture], requireScts = 1}
              (TlsConfig.withClientAlpn ["h2", "http/1.1"] (baseClient ()))))
      val cAlpha = TlsEngine.newClient (cAlphaCfg, {host = SOME "alpha.example.com"})
      val sAlpha = TlsEngine.newServer vhostSrv
      val () = pumpEngines (cAlpha, sAlpha)
      val infoAlpha = Option.valOf (TlsEngine.connectionInfo cAlpha)
      (* Bidirectional KeyUpdate + RFC 9266 exporter *)
      val () = TlsEngine.requestKeyUpdate (cAlpha, {requestPeerUpdate = true})
      val () = pumpEngines (cAlpha, sAlpha)
      val kuDataOk = exchangeApp (cAlpha, sAlpha, Byte.stringToBytes "post-keyupdate-1", Byte.stringToBytes "post-keyupdate-2")
      val expC = TlsEngine.exportKeyingMaterial (cAlpha, {label = "EXPORTER-Channel-Binding", context = SOME (Word8Vector.fromList []), length = 32})
      val expS = TlsEngine.exportKeyingMaterial (sAlpha, {label = "EXPORTER-Channel-Binding", context = SOME (Word8Vector.fromList []), length = 32})

      (* Post-handshake auth MUST be refused on h2 (RFC 9113 section 9.2.1)! *)
      val phaH2Refused =
        (TlsEngine.requestPostHandshakeAuth sAlpha; false)
        handle TlsError.Error {code = "TLS-PHA-H2", ...} => true | _ => false

      (* Connect to beta.example.com (Ed25519 + OCSP Must-Staple) *)
      val cBeta = TlsEngine.newClient (TlsConfig.withClientAlpn ["http/1.1"] (baseClient ()), {host = SOME "beta.example.com"})
      val sBeta = TlsEngine.newServer vhostSrv
      val () = pumpEngines (cBeta, sBeta)
      val infoBeta = Option.valOf (TlsEngine.connectionInfo cBeta)

      (* Missing OCSP staple on Must-Staple cert MUST fail! *)
      val badBetaSrv = TlsConfig.withServerIdentity (TlsConfig.staticIdentity (#srvEdId pkiFixture)) (baseServer (#srvEdId pkiFixture))
      val mustStapleRejected =
        let val c = TlsEngine.newClient (baseClient (), {host = SOME "beta.example.com"})
            val s = TlsEngine.newServer badBetaSrv
        in (pumpEngines (c, s); false) handle TlsError.Error {kind = TlsError.CertificateError _, ...} => true | _ => false end

      (* Revoked OCSP staple MUST fail! *)
      val revBetaSrv = TlsConfig.withServerIdentity {identity = #srvEdId pkiFixture, ocspStaple = SOME (#ocspRevokedEd pkiFixture), sctList = NONE} (baseServer (#srvEdId pkiFixture))
      val revokedRejected =
        let val c = TlsEngine.newClient (baseClient (), {host = SOME "beta.example.com"})
            val s = TlsEngine.newServer revBetaSrv
        in (pumpEngines (c, s); false) handle TlsError.Error {kind = TlsError.CertificateError _, ...} => true | _ => false end

      (* RSA-PSS server cert in TLS 1.3 *)
      val rsa13Ok =
        let val c = TlsEngine.newClient (TlsConfig.withClientTls13Only (baseClient ()), {host = SOME "rsa.example.com"})
            val s = TlsEngine.newServer (TlsConfig.withServerTls13Only (baseServer (#srvRsaId pkiFixture)))
        in pumpEngines (c, s); TlsEngine.isEstablished c andalso exchangeApp (c, s, Byte.stringToBytes "rsa-pss", Byte.stringToBytes "ok") end
    in
      check ("All 5 TLS 1.3 AEAD cipher suites pass", suitesOk);
      check ("TLS 1.3 HelloRetryRequest (X25519 -> Secp384r1) passes", hrrOk);
      check ("TLS 1.3 X448, Secp521r1, Ffdhe2048 pass", x448FfdheOk);
      check ("SNI vhost + ALPN h2 + CT SCT + SPKI pin + KeyUpdate + Exporter + KeyLog",
             #alpnProtocol infoAlpha = SOME "h2" andalso #validScts infoAlpha = 1
             andalso kuDataOk andalso expC = expS andalso length (!keyLogs) >= 5);
      check ("Post-handshake auth strictly forbidden on ALPN h2", phaH2Refused);
      check ("Ed25519 + OCSP Must-Staple Good passes", #ocspStatus infoBeta = SOME X509Ocsp.Good);
      check ("OCSP Must-Staple missing staple rejected", mustStapleRejected);
      check ("OCSP stapled Revoked rejected", revokedRejected);
      check ("TLS 1.3 RSA-PSS server certificate passes", rsa13Ok)
    end

  fun testResumption0RttMtlsAndPha () =
    let
      val ring = TlsSession.newTicketKeyRing (mkRng "ticket-ring")
      val cache = TlsSession.inMemoryClientCache {maxEntries = 16}
      val ar = TlsSession.newAntiReplay {windowSecs = 60, maxEntries = 64}
      val cCfg =
        TlsConfig.withClientEarlyData true
          (TlsConfig.withClientSessionCache (SOME cache)
            (TlsConfig.withClientIdentity (#cliId pkiFixture)
              (TlsConfig.withClientAlpn ["http/1.1"] (TlsConfig.withClientTls13Only (baseClient ())))))
      val sCfg =
        TlsConfig.withServerEarlyData {maxBytes = 4096, antiReplay = SOME ar}
          (TlsConfig.withServerTicketKeyRing (SOME ring)
            (TlsConfig.withServerClientAuth {mode = TlsConfig.RequireAndVerifyClientCert, trustStore = #store pkiFixture, caNames = NONE}
              (TlsConfig.withServerAlpn ["http/1.1"] (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture))))))

      (* Initial full 1-RTT mTLS handshake -> server issues 2 NewSessionTickets *)
      val c1 = TlsEngine.newClient (cCfg, {host = SOME "alpha.example.com"})
      val s1 = TlsEngine.newServer sCfg
      val () = pumpEngines (c1, s1)
      val i1 = Option.valOf (TlsEngine.connectionInfo s1)

      (* Second connection resumes with PSK + 0-RTT early data! *)
      val c2 = TlsEngine.newClient (cCfg, {host = SOME "alpha.example.com"})
      val edPayload = Byte.stringToBytes "GET /status HTTP/1.1\r\n\r\n"
      val edSent = TlsEngine.writeEarlyData (c2, Word8VectorSlice.full edPayload)
      val s2 = TlsEngine.newServer sCfg
      val () = pumpEngines (c2, s2)
      val edRecv = TlsEngine.takeEarlyData (s2, 1024)
      val i2c = Option.valOf (TlsEngine.connectionInfo c2)
      val i2s = Option.valOf (TlsEngine.connectionInfo s2)

      (* Post-handshake auth on HTTP/1.1 (no mTLS during initial handshake, then PHA!) *)
      val sPhaCfg =
        TlsConfig.withServerClientAuth {mode = TlsConfig.NoClientAuth, trustStore = #store pkiFixture, caNames = NONE}
          (TlsConfig.withServerAlpn ["http/1.1"] (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture))))
      val cPha = TlsEngine.newClient (TlsConfig.withClientIdentity (#cliId pkiFixture) (TlsConfig.withClientAlpn ["http/1.1"] (TlsConfig.withClientTls13Only (baseClient ()))), {host = SOME "alpha.example.com"})
      val sPha = TlsEngine.newServer sPhaCfg
      val () = pumpEngines (cPha, sPha)
      val beforePha = length (#peerCertificates (Option.valOf (TlsEngine.connectionInfo sPha)))
      val () = TlsEngine.requestPostHandshakeAuth sPha
      val () = pumpEngines (cPha, sPha)
      val afterPha = length (#peerCertificates (Option.valOf (TlsEngine.connectionInfo sPha)))
    in
      check ("Initial TLS 1.3 mTLS verified client cert", length (#verifiedChain i1) = 2 andalso not (#resumed i1));
      check ("Resumed TLS 1.3 + 0-RTT early data delivered cleanly",
             edSent = Word8Vector.length edPayload andalso edRecv = edPayload
             andalso #resumed i2c andalso #earlyDataAccepted i2c andalso #earlyDataAccepted i2s
             andalso exchangeApp (c2, s2, Byte.stringToBytes "1rtt", Byte.stringToBytes "ack"));
      check ("TLS 1.3 Post-Handshake Client Auth on HTTP/1.1", beforePha = 0 andalso afterPha = 1)
    end

  fun testTls12AndQuic () =
    let
      (* All 6 TLS 1.2 PFS+AEAD suites (ECDSA + RSA certs) *)
      val ecSuites = [TlsTypes.Tls12EcdheEcdsaAes128GcmSha256, TlsTypes.Tls12EcdheEcdsaAes256GcmSha384, TlsTypes.Tls12EcdheEcdsaChaCha20Poly1305Sha256]
      val rsaSuites = [TlsTypes.Tls12EcdheRsaAes128GcmSha256, TlsTypes.Tls12EcdheRsaAes256GcmSha384, TlsTypes.Tls12EcdheRsaChaCha20Poly1305Sha256]
      fun run12 (id, host, su) =
        let
          val cCfg = TlsConfig.withClientSuites [su] (TlsConfig.withClientVersions (TlsTypes.Tls12, TlsTypes.Tls12) (baseClient ()))
          val sCfg = TlsConfig.withServerSuites [su] (TlsConfig.withServerVersions (TlsTypes.Tls12, TlsTypes.Tls12) (baseServer id))
          val cli = TlsEngine.newClient (cCfg, {host = SOME host})
          val srv = TlsEngine.newServer sCfg
          val () = pumpEngines (cli, srv)
          val info = Option.valOf (TlsEngine.connectionInfo cli)
        in #version info = TlsTypes.Tls12 andalso #cipherSuite info = su andalso #extendedMasterSecret info
           andalso exchangeApp (cli, srv, Byte.stringToBytes "tls12-req", Byte.stringToBytes "tls12-resp") end

      val ec12Ok = List.all (fn su => run12 (#srvEcId pkiFixture, "alpha.example.com", su)) ecSuites
      val rsa12Ok = List.all (fn su => run12 (#srvRsaId pkiFixture, "rsa.example.com", su)) rsaSuites

      (* TLS 1.2 mTLS + RFC 5077 ticket resumption + Exporter *)
      val ring12 = TlsSession.newTicketKeyRing (mkRng "ring12")
      val cache12 = TlsSession.inMemoryClientCache {maxEntries = 8}
      val c12Cfg =
        TlsConfig.withClientSessionCache (SOME cache12)
          (TlsConfig.withClientIdentity (#cliId pkiFixture)
            (TlsConfig.withClientVersions (TlsTypes.Tls12, TlsTypes.Tls12) (baseClient ())))
      val s12Cfg =
        TlsConfig.withServerTicketKeyRing (SOME ring12)
          (TlsConfig.withServerClientAuth {mode = TlsConfig.RequireAndVerifyClientCert, trustStore = #store pkiFixture, caNames = NONE}
            (TlsConfig.withServerVersions (TlsTypes.Tls12, TlsTypes.Tls12) (baseServer (#srvEcId pkiFixture))))
      val c12a = TlsEngine.newClient (c12Cfg, {host = SOME "alpha.example.com"})
      val s12a = TlsEngine.newServer s12Cfg
      val () = pumpEngines (c12a, s12a)
      val exp12c = TlsEngine.exportKeyingMaterial (c12a, {label = "EXPORTER-test", context = SOME (Byte.stringToBytes "ctx"), length = 32})
      val exp12s = TlsEngine.exportKeyingMaterial (s12a, {label = "EXPORTER-test", context = SOME (Byte.stringToBytes "ctx"), length = 32})

      (* RFC 8446 section 4.1.3 Downgrade sentinel attack: dual-version client talking to dual-version server forced to TLS 1.2 MUST abort! *)
      val downgradeCaught =
        let
          (* Server supports TLS 1.2..1.3 (so emits DOWNGRD\x01 in ServerHello.random when answering TLS 1.2);
             dual-version client sends TLS 1.2-only ClientHello? No, test with TLS 1.2-only server emitting DOWNGRD\x01:
             use dual-version client and simulate MITM stripping supported_versions=0x0304 from ClientHello! *)
          val dualCli = TlsEngine.newClient (baseClient (), {host = SOME "alpha.example.com"})
          val dualSrv = TlsEngine.newServer (baseServer (#srvEcId pkiFixture))
          val chRec = TlsEngine.takeWire dualCli
          (* Strip supported_versions extension from ClientHello so dualSrv negotiates TLS 1.2 and inserts DOWNGRD\x01! *)
          val chBody = Word8VectorSlice.vector (Word8VectorSlice.slice (chRec, 9, NONE))
          val ch = TlsWire.decodeClientHello chBody
          val chDowngraded = TlsWire.encodeClientHello {
            legacyVersion = #legacyVersion ch, random = #random ch, legacySessionId = #legacySessionId ch,
            cipherSuites = #cipherSuites ch, compressionMethods = #compressionMethods ch,
            extensions = List.filter (fn e => #extType e <> TlsWire.extSupportedVersions) (#extensions ch),
            pskBindersBytes = NONE
          }
          val recDowngraded = TlsRecord.sealRecord {
            state = TlsRecord.plaintextState (), contentType = TlsWire.CtHandshake, legacyVersion = 0wx0301,
            plaintext = chDowngraded, padLen = 0
          }
          val () = TlsEngine.feedWire (dualSrv, Word8VectorSlice.full recDowngraded)
          val srvFlight = TlsEngine.takeWire dualSrv
        in
          (TlsEngine.feedWire (dualCli, Word8VectorSlice.full srvFlight); false)
          handle TlsError.Error {code = "TLS-DOWNGRADE", ...} => true
               | _ => false
        end

      (* RFC 9001 TlsQuic handshake over CRYPTO frames *)
      val qCliTp = Byte.stringToBytes "client-quic-tp-v1"
      val qSrvTp = Byte.stringToBytes "server-quic-tp-v1"
      val qCli = TlsQuic.newClient (TlsConfig.withClientAlpn ["h3"] (TlsConfig.withClientTls13Only (baseClient ())), {host = SOME "alpha.example.com", transportParams = qCliTp})
      val qSrv = TlsQuic.newServer (TlsConfig.withServerAlpn ["h3"] (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture))), {transportParams = qSrvTp})
      val cAppW = ref (NONE : Word8Vector.vector option)
      val sAppR = ref (NONE : Word8Vector.vector option)
      fun driveQuic 0 = ()
        | driveQuic k =
            let
              val cEvs = TlsQuic.pollEvents qCli
              val () = List.app (fn TlsQuic.CryptoData (lvl, d) => TlsQuic.feedCrypto (qSrv, lvl, Word8VectorSlice.full d)
                                  | TlsQuic.WriteSecret (TlsQuic.Application, _, sec) => cAppW := SOME sec
                                  | _ => ()) cEvs
              val sEvs = TlsQuic.pollEvents qSrv
              val () = List.app (fn TlsQuic.CryptoData (lvl, d) => TlsQuic.feedCrypto (qCli, lvl, Word8VectorSlice.full d)
                                  | TlsQuic.ReadSecret (TlsQuic.Application, _, sec) => sAppR := SOME sec
                                  | _ => ()) sEvs
            in if null cEvs andalso null sEvs then () else driveQuic (k - 1) end
      val () = driveQuic 16
    in
      check ("All 3 TLS 1.2 ECDHE-ECDSA AEAD suites pass", ec12Ok);
      check ("All 3 TLS 1.2 ECDHE-RSA AEAD suites pass", rsa12Ok);
      check ("TLS 1.2 mTLS + RFC 5705 Exporter parity",
             length (#verifiedChain (Option.valOf (TlsEngine.connectionInfo s12a))) = 2 andalso exp12c = exp12s);
      check ("RFC 8446 section 4.1.3 TLS 1.3->1.2 downgrade sentinel detected & rejected", downgradeCaught);
      check ("RFC 9001 TlsQuic handshake + transport params + symmetric Application secrets",
             isSome (TlsQuic.connectionInfo qCli) andalso isSome (TlsQuic.connectionInfo qSrv)
             andalso TlsQuic.peerTransportParams qCli = SOME qSrvTp
             andalso TlsQuic.peerTransportParams qSrv = SOME qCliTp
             andalso isSome (!cAppW) andalso !cAppW = !sAppR)
    end

  fun testSessionLruAndEngineQueueB50B51 () =
    let
      val cache = TlsSession.inMemoryClientCache {maxEntries = 4}
      fun mkTicket (i : int) : TlsSession.client_ticket = {
        version = TlsTypes.Tls13,
        cipherSuite = TlsTypes.Tls13Aes128GcmSha256,
        ticket = Byte.stringToBytes ("tk-" ^ Int.toString i),
        sessionId = Word8Vector.fromList [],
        secret = Byte.stringToBytes "secret",
        ageAdd = 0w1,
        lifetimeSecs = 3600,
        issuedMonotonic = Time.zeroTime,
        issuedWall = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0),
        maxEarlyData = 0,
        alpnProtocol = SOME "h2",
        serverName = SOME ("h" ^ Int.toString i ^ ".test"),
        extendedMasterSecret = true,
        peerCertificates = []
      }
      fun fill 0 = ()
        | fill k = (#put cache ("k" ^ Int.toString k, mkTicket k); fill (k - 1))
      val () = fill 400
      val oldestEvicted = not (Option.isSome (#get cache "k400"))
      val newestPresent = Option.isSome (#get cache "k1")

      val cli = TlsEngine.newClient (TlsConfig.withClientTls13Only (baseClient ()), {host = SOME "alpha.example.com"})
      val srv = TlsEngine.newServer (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture)))
      val () = pumpEngines (cli, srv)
      val chunk = Byte.stringToBytes "0123456789"
      fun sendMany 0 = ()
        | sendMany k = (ignore (TlsEngine.writeApp (cli, Word8VectorSlice.full chunk)); sendMany (k - 1))
      val () = sendMany 600
      val () = pumpEngines (cli, srv)
      fun takeAll acc =
        let val v = TlsEngine.takeApp (srv, 4096)
        in if Word8Vector.length v = 0 then acc else takeAll (acc + Word8Vector.length v) end
      val gotBytes = takeAll 0
    in
      check ("B50: TlsSession.inMemoryClientCache evicts oldest at maxEntries",
             oldestEvicted andalso newestPresent);
      check ("B51: TlsEngine Queue delivers 600 queued writes intact",
             gotBytes = 600 * Word8Vector.length chunk)
    end

  fun testAdversarialSecurityRegressions () =
    let
      (* 1. Zero-length handshake record rejected *)
      val zeroHsRejected =
        let
          val srv = TlsEngine.newServer (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture)))
          val rec0 = Word8Vector.fromList [0w22, 0w3, 0w3, 0w0, 0w0]
        in
          (TlsEngine.feedWire (srv, Word8VectorSlice.full rec0); false)
          handle TlsError.Error {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, ...} => true
               | _ => false
        end

      (* 2. Pre-ClientHello ChangeCipherSpec rejected *)
      val preChCcsRejected =
        let
          val srv = TlsEngine.newServer (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture)))
          val ccsRec = Word8Vector.fromList [0w20, 0w3, 0w3, 0w0, 0w1, 0w1]
        in
          (TlsEngine.feedWire (srv, Word8VectorSlice.full ccsRec); false)
          handle TlsError.Error {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, ...} => true
               | _ => false
        end

      (* 3. ChangeCipherSpec flood (>1 dummy CCS) during handshake rejected *)
      val ccsFloodRejected =
        let
          val cli = TlsEngine.newClient (TlsConfig.withClientTls13Only (baseClient ()), {host = SOME "alpha.example.com"})
          val srv = TlsEngine.newServer (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture)))
          val chWire = TlsEngine.takeWire cli
          val ccsRec = Word8Vector.fromList [0w20, 0w3, 0w3, 0w0, 0w1, 0w1]
          val () = TlsEngine.feedWire (srv, Word8VectorSlice.full chWire)
          val () = TlsEngine.feedWire (srv, Word8VectorSlice.full ccsRec)
        in
          (TlsEngine.feedWire (srv, Word8VectorSlice.full ccsRec); false)
          handle TlsError.Error {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, ...} => true
               | _ => false
        end

      (* 4. Premature ApplicationData before handshake completes rejected *)
      val prematureAppRejected =
        let
          val srv = TlsEngine.newServer (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture)))
          val appRec = TlsRecord.sealRecord {
            state = TlsRecord.plaintextState (), contentType = TlsWire.CtApplicationData,
            legacyVersion = 0wx0303, plaintext = Byte.stringToBytes "early", padLen = 0
          }
        in
          (TlsEngine.feedWire (srv, Word8VectorSlice.full appRec); false)
          handle TlsError.Error {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, ...} => true
               | _ => false
        end

      (* 5. Out-of-order EncryptedExtensions before ServerHello rejected *)
      val oooEeRejected =
        let
          val cli = TlsEngine.newClient (TlsConfig.withClientTls13Only (baseClient ()), {host = SOME "alpha.example.com"})
          val _ = TlsEngine.takeWire cli
          val eeMsg = TlsWire.encodeEncryptedExtensions []
          val eeRec = TlsRecord.sealRecord {
            state = TlsRecord.plaintextState (), contentType = TlsWire.CtHandshake,
            legacyVersion = 0wx0303, plaintext = eeMsg, padLen = 0
          }
        in
          (TlsEngine.feedWire (cli, Word8VectorSlice.full eeRec); false)
          handle TlsError.Error {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, ...} => true
               | _ => false
        end

      (* 6. Second HelloRetryRequest rejected with UnexpectedMessage *)
      val secondHrrRejected =
        let
          val cCfg = TlsConfig.withClientGroups [TlsTypes.X25519, TlsTypes.Secp384r1] (TlsConfig.withClientTls13Only (baseClient ()))
          val cli = TlsEngine.newClient (cCfg, {host = SOME "alpha.example.com"})
          val ch1Wire = TlsEngine.takeWire cli
          val ch1 = TlsWire.decodeClientHello (Word8VectorSlice.vector (Word8VectorSlice.slice (ch1Wire, 9, NONE)))
          val hrrMsg = TlsWire.encodeServerHello {
            legacyVersion = 0wx0303, random = TlsWire.hrrMagic, legacySessionIdEcho = #legacySessionId ch1,
            cipherSuite = TlsTypes.suiteCode TlsTypes.Tls13Aes128GcmSha256, compressionMethod = 0w0,
            extensions = [
              {extType = TlsWire.extSupportedVersions, data = TlsWire.encodeSupportedVersionsServer 0wx0304},
              {extType = TlsWire.extKeyShare, data = TlsWire.encodeKeyShareHrr (TlsTypes.groupCode TlsTypes.Secp384r1)}
            ]
          }
          val hrrRec = TlsRecord.sealRecord {
            state = TlsRecord.plaintextState (), contentType = TlsWire.CtHandshake,
            legacyVersion = 0wx0303, plaintext = hrrMsg, padLen = 0
          }
          val () = TlsEngine.feedWire (cli, Word8VectorSlice.full hrrRec)
          val _ = TlsEngine.takeWire cli
        in
          (TlsEngine.feedWire (cli, Word8VectorSlice.full hrrRec); false)
          handle TlsError.Error {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, ...} => true
               | _ => false
        end

      (* 7. ServerHello with supported_versions=0x0303 rejected with IllegalParameter (RFC 8446 4.2.1) *)
      val badSvShRejected =
        let
          val cli = TlsEngine.newClient (baseClient (), {host = SOME "alpha.example.com"})
          val chWire = TlsEngine.takeWire cli
          val ch = TlsWire.decodeClientHello (Word8VectorSlice.vector (Word8VectorSlice.slice (chWire, 9, NONE)))
          val shMsg = TlsWire.encodeServerHello {
            legacyVersion = 0wx0303, random = Word8Vector.tabulate (32, fn _ => 0w9),
            legacySessionIdEcho = #legacySessionId ch,
            cipherSuite = TlsTypes.suiteCode TlsTypes.Tls12EcdheEcdsaAes128GcmSha256, compressionMethod = 0w0,
            extensions = [
              {extType = TlsWire.extSupportedVersions, data = TlsWire.encodeSupportedVersionsServer 0wx0303}
            ]
          }
          val shRec = TlsRecord.sealRecord {
            state = TlsRecord.plaintextState (), contentType = TlsWire.CtHandshake,
            legacyVersion = 0wx0303, plaintext = shMsg, padLen = 0
          }
        in
          (TlsEngine.feedWire (cli, Word8VectorSlice.full shRec); false)
          handle TlsError.Error {kind = TlsError.LocalAlert TlsError.IllegalParameter, ...} => true
               | _ => false
        end

      (* 8. Post-Handshake Auth (PHA) CertificateVerify skip attack MUST be rejected *)
      val phaBypassRejected =
        let
          val cAppSecRef = ref (NONE : Word8Vector.vector option)
          val sAppSecRef = ref (NONE : Word8Vector.vector option)
          fun onKeyLog line =
            case String.tokens (fn c => c = #" ") line of
              ["CLIENT_TRAFFIC_SECRET_0", _, hexSec] => cAppSecRef := Hex.decode hexSec
            | ["SERVER_TRAFFIC_SECRET_0", _, hexSec] => sAppSecRef := Hex.decode hexSec
            | _ => ()
          val cCfg = TlsConfig.withClientKeyLog (SOME onKeyLog)
            (TlsConfig.withClientSuites [TlsTypes.Tls13Aes128GcmSha256]
              (TlsConfig.withClientAlpn ["http/1.1"] (TlsConfig.withClientTls13Only (baseClient ()))))
          val sCfg = TlsConfig.withServerSuites [TlsTypes.Tls13Aes128GcmSha256]
            (TlsConfig.withServerClientAuth {mode = TlsConfig.NoClientAuth, trustStore = #store pkiFixture, caNames = NONE}
              (TlsConfig.withServerAlpn ["http/1.1"] (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture)))))
          val cli = TlsEngine.newClient (cCfg, {host = SOME "alpha.example.com"})
          val srv = TlsEngine.newServer sCfg
          val () = pumpEngines (cli, srv)
          val () = TlsEngine.requestPostHandshakeAuth srv
          val crWire = TlsEngine.takeWire srv
          (* Decrypt server's CertificateRequest to extract the exact PHA context *)
          val sKeys = TlsKeySchedule.trafficKeyIv {suite = TlsTypes.Tls13Aes128GcmSha256, secret = Option.valOf (!sAppSecRef)}
          val sDec = TlsRecord.tls13State {aead = CryptoAead.Aes128Gcm, key = #key sKeys, iv = #iv sKeys}
          val dfCr = TlsRecord.newDeframer {maxCiphertextLen = TlsRecord.maxTls13CiphertextLen}
          val () = TlsRecord.feedDeframer (dfCr, Word8VectorSlice.full crWire)
          val openedCr = TlsRecord.openRecord {state = sDec, maxFragmentLen = 16384, rawRecord = Option.valOf (TlsRecord.nextRecord dfCr)}
          val crBody = Word8VectorSlice.vector (Word8VectorSlice.slice (#fragment openedCr, 4, NONE))
          val {context = phaCtx, ...} = TlsWire.decodeCertificateRequest13 crBody
          (* Forge client Certificate (victim's valid cert) + Finished WITHOUT CertificateVerify! *)
          val cKeys = TlsKeySchedule.trafficKeyIv {suite = TlsTypes.Tls13Aes128GcmSha256, secret = Option.valOf (!cAppSecRef)}
          val cEnc = TlsRecord.tls13State {aead = CryptoAead.Aes128Gcm, key = #key cKeys, iv = #iv cKeys}
          val victimEntries = List.map (fn c => {certDer = #rawDer c, extensions = []}) (#chain (#cliId pkiFixture))
          val certMsg = TlsWire.encodeCertificate13 {context = phaCtx, entries = victimEntries}
          val fakeFin = TlsWire.encodeFinished (Word8Vector.tabulate (32, fn _ => 0w1))
          val r1 = TlsRecord.sealRecord {state = cEnc, contentType = TlsWire.CtHandshake, legacyVersion = 0wx0303, plaintext = certMsg, padLen = 0}
          val r2 = TlsRecord.sealRecord {state = cEnc, contentType = TlsWire.CtHandshake, legacyVersion = 0wx0303, plaintext = fakeFin, padLen = 0}
          val () = TlsEngine.feedWire (srv, Word8VectorSlice.full r1)
        in
          (TlsEngine.feedWire (srv, Word8VectorSlice.full r2); false)
          handle TlsError.Error {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, ...} => true
               | _ => false
        end

      (* 9. 0-RTT Replay Rejection (RFC 8446 4.2.10 trial-decryption skip): handshake succeeds in 1-RTT with earlyDataAccepted=false *)
      val zeroRttReplayRejectedCleanly =
        let
          val ring = TlsSession.newTicketKeyRing (mkRng "replay-ring")
          val ar = TlsSession.newAntiReplay {windowSecs = 60, maxEntries = 64}
          (* Custom replay cache that deliberately returns the same TLS 1.3 ticket twice *)
          val savedTk = ref (NONE : TlsSession.client_ticket option)
          val replayCache : TlsSession.client_cache = {
            get = fn _ => !savedTk,
            put = fn (_, tk) => if not (isSome (!savedTk)) then savedTk := SOME tk else (),
            remove = fn _ => savedTk := NONE
          }
          val cCfg =
            TlsConfig.withClientEarlyData true
              (TlsConfig.withClientSessionCache (SOME replayCache)
                (TlsConfig.withClientAlpn ["http/1.1"] (TlsConfig.withClientTls13Only (baseClient ()))))
          val sCfg =
            TlsConfig.withServerEarlyData {maxBytes = 4096, antiReplay = SOME ar}
              (TlsConfig.withServerTicketKeyRing (SOME ring)
                (TlsConfig.withServerAlpn ["http/1.1"] (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture)))))
          val c0 = TlsEngine.newClient (cCfg, {host = SOME "alpha.example.com"})
          val s0 = TlsEngine.newServer sCfg
          val () = pumpEngines (c0, s0)
          (* First 0-RTT use: accepted *)
          val c1 = TlsEngine.newClient (cCfg, {host = SOME "alpha.example.com"})
          val _ = TlsEngine.writeEarlyData (c1, Word8VectorSlice.full (Byte.stringToBytes "early-once"))
          val s1 = TlsEngine.newServer sCfg
          val () = pumpEngines (c1, s1)
          val firstOk = #earlyDataAccepted (Option.valOf (TlsEngine.connectionInfo s1))
          (* Second (REPLAYED!) 0-RTT use: server MUST reject 0-RTT, skip 0-RTT records, and complete 1-RTT cleanly! *)
          val c2 = TlsEngine.newClient (cCfg, {host = SOME "alpha.example.com"})
          val _ = TlsEngine.writeEarlyData (c2, Word8VectorSlice.full (Byte.stringToBytes "replayed-early-data"))
          val s2 = TlsEngine.newServer sCfg
          val () = pumpEngines (c2, s2)
          val i2c = Option.valOf (TlsEngine.connectionInfo c2)
          val i2s = Option.valOf (TlsEngine.connectionInfo s2)
          val noReplayedData = Word8Vector.length (TlsEngine.takeEarlyData (s2, 1024)) = 0
        in
          firstOk andalso (not (#earlyDataAccepted i2c)) andalso (not (#earlyDataAccepted i2s))
          andalso noReplayedData andalso exchangeApp (c2, s2, Byte.stringToBytes "after-reject", Byte.stringToBytes "ok")
        end

      (* 10. TLS 1.2-only RFC 5077 stateless ticket resumption actually resumes *)
      val tls12TicketResumed =
        let
          val ring12 = TlsSession.newTicketKeyRing (mkRng "tls12-res-ring")
          val cache12 = TlsSession.inMemoryClientCache {maxEntries = 8}
          val cCfg = TlsConfig.withClientSessionCache (SOME cache12) (TlsConfig.withClientVersions (TlsTypes.Tls12, TlsTypes.Tls12) (baseClient ()))
          val sCfg = TlsConfig.withServerTicketKeyRing (SOME ring12) (TlsConfig.withServerVersions (TlsTypes.Tls12, TlsTypes.Tls12) (baseServer (#srvEcId pkiFixture)))
          val c1 = TlsEngine.newClient (cCfg, {host = SOME "alpha.example.com"})
          val s1 = TlsEngine.newServer sCfg
          val () = pumpEngines (c1, s1)
          val c2 = TlsEngine.newClient (cCfg, {host = SOME "alpha.example.com"})
          val s2 = TlsEngine.newServer sCfg
          val () = pumpEngines (c2, s2)
          val i2c = Option.valOf (TlsEngine.connectionInfo c2)
          val i2s = Option.valOf (TlsEngine.connectionInfo s2)
        in
          #resumed i2c andalso #resumed i2s andalso exchangeApp (c2, s2, Byte.stringToBytes "res12", Byte.stringToBytes "ok12")
        end

      (* 11. RFC 8449 record_size_limit=64 end-to-end TLS 1.3 handshake + multi-record transfer *)
      val rsl64Ok =
        let
          val cCfg = TlsConfig.withClientRecordSizeLimit (SOME 64) (TlsConfig.withClientTls13Only (baseClient ()))
          val sCfg = TlsConfig.withServerRecordSizeLimit (SOME 64) (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture)))
          val cli = TlsEngine.newClient (cCfg, {host = SOME "alpha.example.com"})
          val srv = TlsEngine.newServer sCfg
          val () = pumpEngines (cli, srv)
          val big = Word8Vector.tabulate (300, fn i => Word8.fromInt (i mod 251))
        in exchangeApp (cli, srv, big, big) end

      (* 12. KeyUpdate flood cap + mid-record truncation detection *)
      val (kuFloodCaught, partialDetected) =
        let
          val lim = TlsConfig.defaultLimits
          val tightLim : TlsConfig.limits = {
            maxHandshakeBytes = #maxHandshakeBytes lim, maxCertChainBytes = #maxCertChainBytes lim,
            maxCertChainLen = #maxCertChainLen lim, maxFragmentLen = #maxFragmentLen lim,
            maxEmptyRecords = #maxEmptyRecords lim, maxSessionTickets = #maxSessionTickets lim,
            maxKeyUpdates = 2, maxEarlyDataBytes = #maxEarlyDataBytes lim, pkiLimits = #pkiLimits lim
          }
          val cli = TlsEngine.newClient (TlsConfig.withClientTls13Only (baseClient ()), {host = SOME "alpha.example.com"})
          val srv = TlsEngine.newServer (TlsConfig.withServerLimits tightLim (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture))))
          val () = pumpEngines (cli, srv)
          val () = TlsEngine.requestKeyUpdate (cli, {requestPeerUpdate = false})
          val () = pumpEngines (cli, srv)
          val () = TlsEngine.requestKeyUpdate (cli, {requestPeerUpdate = false})
          val () = pumpEngines (cli, srv)
          val () = TlsEngine.requestKeyUpdate (cli, {requestPeerUpdate = false})
          val kuCaught =
            (pumpEngines (cli, srv); false)
            handle TlsError.Error {kind = TlsError.LimitExceeded _, ...} => true | _ => false

          (* Mid-record truncation check *)
          val c2 = TlsEngine.newClient (TlsConfig.withClientTls13Only (baseClient ()), {host = SOME "alpha.example.com"})
          val s2 = TlsEngine.newServer (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture)))
          val () = pumpEngines (c2, s2)
          val _ = TlsEngine.writeApp (c2, Word8VectorSlice.full (Byte.stringToBytes "hello-world"))
          val wire = TlsEngine.takeWire c2
          val partial = Word8VectorSlice.slice (wire, 0, SOME 7)
          val () = TlsEngine.feedWire (s2, partial)
        in (kuCaught, TlsEngine.hasPartialData s2) end

      (* 13. TLS 1.3 forbids RSA-PKCS1v1.5 CertificateVerify *)
      val rsaPkcs1ForbiddenIn13 =
        let
          val cCfg = TlsConfig.withClientSigSchemes [PkiAlg.TlsRsaPkcs1Sha256] (TlsConfig.withClientTls13Only (baseClient ()))
          val sCfg = TlsConfig.withServerTls13Only (baseServer (#srvRsaId pkiFixture))
          val cli = TlsEngine.newClient (cCfg, {host = SOME "rsa.example.com"})
          val srv = TlsEngine.newServer sCfg
        in
          (pumpEngines (cli, srv); false)
          handle TlsError.Error {kind = TlsError.LocalAlert TlsError.HandshakeFailure, ...} => true
               | _ => false
        end

      (* 14. TlsQuic security: no post_handshake_auth in CH, KeyUpdate rejected with Alert event, past Initial level rejected *)
      val quicSecOk =
        let
          val qCli = TlsQuic.newClient (TlsConfig.withClientAlpn ["h3"] (TlsConfig.withClientTls13Only (baseClient ())),
                                        {host = SOME "alpha.example.com", transportParams = Byte.stringToBytes "ctp"})
          val qSrv = TlsQuic.newServer (TlsConfig.withServerAlpn ["h3"] (TlsConfig.withServerTls13Only (baseServer (#srvEcId pkiFixture))),
                                        {transportParams = Byte.stringToBytes "stp"})
          val chNoPha = ref false
          fun drive 0 = ()
            | drive k =
                let
                  val cEvs = TlsQuic.pollEvents qCli
                  val () = List.app (fn TlsQuic.CryptoData (lvl, d) =>
                                          (if lvl = TlsQuic.Initial andalso Word8Vector.length d > 4 then
                                             let val ch = TlsWire.decodeClientHello (Word8VectorSlice.vector (Word8VectorSlice.slice (d, 4, NONE)))
                                             in chNoPha := not (isSome (TlsWire.findExt (#extensions ch, TlsWire.extPostHandshakeAuth))) end
                                           else ();
                                           TlsQuic.feedCrypto (qSrv, lvl, Word8VectorSlice.full d))
                                      | _ => ()) cEvs
                  val sEvs = TlsQuic.pollEvents qSrv
                  val () = List.app (fn TlsQuic.CryptoData (lvl, d) => TlsQuic.feedCrypto (qCli, lvl, Word8VectorSlice.full d)
                                      | _ => ()) sEvs
                in if null cEvs andalso null sEvs then () else drive (k - 1) end
          val () = drive 16
          (* Stale Initial CRYPTO frame after handshake completes MUST be rejected *)
          val pastLvlRejected =
            (TlsQuic.feedCrypto (qSrv, TlsQuic.Initial, Word8VectorSlice.full (Word8Vector.fromList [0w1, 0w0, 0w0, 0w0])); false)
            handle TlsError.Error {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, ...} => true | _ => false
          val _ = TlsQuic.pollEvents qSrv
          (* TLS KeyUpdate in QUIC MUST be rejected AND enqueue Alert event *)
          val kuQuicRejected =
            (TlsQuic.feedCrypto (qSrv, TlsQuic.Application, Word8VectorSlice.full (TlsWire.encodeKeyUpdate false)); false)
            handle TlsError.Error {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, ...} => true | _ => false
          val alertQueued =
            List.exists (fn TlsQuic.Alert TlsError.UnexpectedMessage => true | _ => false) (TlsQuic.pollEvents qSrv)
        in !chNoPha andalso pastLvlRejected andalso kuQuicRejected andalso alertQueued end
    in
      check ("Zero-length handshake record rejected", zeroHsRejected);
      check ("Pre-ClientHello ChangeCipherSpec rejected", preChCcsRejected);
      check ("ChangeCipherSpec flood during TLS 1.3 handshake rejected", ccsFloodRejected);
      check ("Premature ApplicationData before handshake complete rejected", prematureAppRejected);
      check ("Out-of-order EncryptedExtensions before ServerHello rejected", oooEeRejected);
      check ("Second HelloRetryRequest rejected", secondHrrRejected);
      check ("ServerHello supported_versions=0x0303 rejected", badSvShRejected);
      check ("PHA CertificateVerify skip authentication bypass rejected", phaBypassRejected);
      check ("0-RTT replay rejected cleanly with trial-decryption skip to 1-RTT", zeroRttReplayRejectedCleanly);
      check ("TLS 1.2-only RFC 5077 stateless ticket resumption works", tls12TicketResumed);
      check ("RFC 8449 record_size_limit=64 end-to-end TLS 1.3 works", rsl64Ok);
      check ("KeyUpdate flood limit enforced and mid-record partial data detected", kuFloodCaught andalso partialDetected);
      check ("TLS 1.3 forbids RSA-PKCS1v1.5 CertificateVerify", rsaPkcs1ForbiddenIn13);
      check ("TlsQuic forbids post_handshake_auth, KeyUpdate (+Alert event), and stale Initial level", quicSecOk)
    end

  val tests =
    Test.describe "tls/handshakes"
      [Test.it "tls13-suites-groups-hrr-vhost-ocsp-ct-keyupdate" testTls13SuitesGroupsHrrAndFeatures,
       Test.it "tls13-resumption-0rtt-mtls-pha" testResumption0RttMtlsAndPha,
       Test.it "tls12-aead-downgrade-and-rfc9001-quic" testTls12AndQuic,
       Test.it "tls-session-lru-and-engine-queue-b50-b51" testSessionLruAndEngineQueueB50B51,
       Test.it "adversarial-security-regressions" testAdversarialSecurityRegressions]
end

structure TlsHandshakeTestsMain = Main (struct val name = "tls/handshakes" val tests = TlsHandshakeTests.tests end)
val () = TlsHandshakeTestsMain.main ()
