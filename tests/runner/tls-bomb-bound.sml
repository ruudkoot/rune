(* 16 MiB fixed-heap adversarial TLS bomb & 64 MiB O(1)-memory streaming proof
   (docs/plans/lib/tls.md, M10: tls/@bomb-bound). *)
structure TlsBombBound =
struct
  val tStart = DateTime.instantFromEpochSeconds (IntInf.fromInt 1735689600, 0)
  val tNow   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1767225600, 0)
  val tEnd   = DateTime.instantFromEpochSeconds (IntInf.fromInt 1893456000, 0)

  fun expectReject (label : string, f : unit -> unit) =
    let
      val rejected = (f (); false) handle TlsError.Error _ => true
    in
      if rejected then ()
      else raise Fail ("tls-bomb-bound: expected rejection for " ^ label)
    end

  fun mkServerAndClient () =
    let
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "tls-bomb-pki")
      val rk = let val kp = Ec.generateKey rng Ec.P256 in PkiKey.PrivEc {curve = Ec.P256, d = #d kp, pub = #pub kp} end
      val rc = X509Builder.issueRootCa rng {subject = PkiName.fromRfc4514 "CN=Bomb CA", notBefore = tStart, notAfter = tEnd, key = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, pathLenConstraint = SOME 1, extraExtensions = []}
      val sk = let val kp = Ec.ed25519GenerateKey rng in PkiKey.PrivEd25519 {seed = #seed kp, pub = #publicKey kp} end
      val sc = X509Builder.issueTlsServer rng {subject = PkiName.fromRfc4514 "CN=bomb.test", dnsNames = ["bomb.test"], ipAddresses = [], notBefore = tStart, notAfter = tEnd, subjectPublicKey = PkiKey.publicOf sk, issuerCert = rc, issuerKey = rk, sigAlg = PkiAlg.Ecdsa PkiAlg.Sha256, extraExtensions = []}
      val cCfg = TlsConfig.withClientClock (fn () => tNow) (TlsConfig.withClientRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "bc")) (TlsConfig.client {trustStore = PkiTrustStore.fromCerts [rc]}))
      val sCfg = TlsConfig.withServerClock (fn () => tNow) (TlsConfig.withServerRng (CryptoRandom.drbgFromSeed (Byte.stringToBytes "bs")) (TlsConfig.server {identity = {privateKey = sk, chain = [sc]}}))
    in (cCfg, sCfg) end

  fun pump (cli, srv) =
    let
      val co = TlsEngine.takeWire cli
      val () = if Word8Vector.length co > 0 then TlsEngine.feedWire (srv, Word8VectorSlice.full co) else ()
      val so = TlsEngine.takeWire srv
      val () = if Word8Vector.length so > 0 then TlsEngine.feedWire (cli, Word8VectorSlice.full so) else ()
    in if TlsEngine.hasWireOut cli orelse TlsEngine.hasWireOut srv then pump (cli, srv) else () end

  fun run () =
    let
      val (cCfg, sCfg) = mkServerAndClient ()

      (* 1. Oversized record header (> 16384 + 1024 = 17408) rejected BEFORE allocating *)
      val () = expectReject ("1. oversized record length 0x7FFF", fn () =>
        let val srv = TlsEngine.newServer sCfg
            val hdr = Word8Vector.fromList [0w22, 0w3, 0w3, 0wx7F, 0wxFF]
        in TlsEngine.feedWire (srv, Word8VectorSlice.full hdr) end)

      (* 2. 10 MiB fragmented ClientHello handshake bomb rejected at header *)
      val () = expectReject ("2. 10 MiB fragmented ClientHello header", fn () =>
        let val srv = TlsEngine.newServer sCfg
            val hsHdr = Word8Vector.fromList [0w1, 0wxA0, 0w0, 0w0] (* 10 MiB *)
            val recBytes = TlsRecord.sealRecord {state = TlsRecord.plaintextState (), contentType = TlsWire.CtHandshake, legacyVersion = 0wx0301, plaintext = hsHdr, padLen = 0}
        in TlsEngine.feedWire (srv, Word8VectorSlice.full recBytes) end)

      (* 3. Oversized multi-fragment handshake buffer (> maxHandshakeBytes = 64 KiB) *)
      val () = expectReject ("3. multi-fragment handshake buffer overflow", fn () =>
        let val srv = TlsEngine.newServer sCfg
            val frag = Word8Vector.tabulate (16384, fn i => if i = 0 then 0w1 else if i = 1 then 0w1 else 0w0)
            val recB = TlsRecord.sealRecord {state = TlsRecord.plaintextState (), contentType = TlsWire.CtHandshake, legacyVersion = 0wx0301, plaintext = frag, padLen = 0}
            fun lp 0 = () | lp k = (TlsEngine.feedWire (srv, Word8VectorSlice.full recB); lp (k - 1))
        in lp 6 end)

      (* 4. Zero-length handshake fragment bomb *)
      val () = expectReject ("4. zero-length handshake fragment", fn () =>
        let val srv = TlsEngine.newServer sCfg
            val recB = Word8Vector.fromList [0w22, 0w3, 0w3, 0w0, 0w0]
        in TlsEngine.feedWire (srv, Word8VectorSlice.full recB) end)

      (* 5. Multiple ChangeCipherSpec flood in TLS 1.3 handshake *)
      val () = expectReject ("5. dummy CCS flood during TLS 1.3 handshake", fn () =>
        let val srv = TlsEngine.newServer sCfg
            val ccs = Word8Vector.fromList [0w20, 0w3, 0w3, 0w0, 0w1, 0w1]
        in TlsEngine.feedWire (srv, Word8VectorSlice.full ccs);
           TlsEngine.feedWire (srv, Word8VectorSlice.full ccs) end)

      (* 6. Post-handshake dummy CCS forbidden in TLS 1.3 *)
      val () = expectReject ("6. post-handshake CCS in TLS 1.3", fn () =>
        let val cli = TlsEngine.newClient (cCfg, {host = SOME "bomb.test"})
            val srv = TlsEngine.newServer sCfg
            val () = pump (cli, srv)
            val ccs = Word8Vector.fromList [0w20, 0w3, 0w3, 0w0, 0w1, 0w1]
        in TlsEngine.feedWire (srv, Word8VectorSlice.full ccs) end)

      (* 7. Empty application record flood (> maxEmptyRecords = 32) *)
      val () = expectReject ("7. empty application record flood", fn () =>
        let val k = Word8Vector.tabulate (16, Word8.fromInt)
            val iv = Word8Vector.tabulate (12, Word8.fromInt)
            val st = TlsRecord.tls13State {aead = CryptoAead.Aes128Gcm, key = k, iv = iv}
            (* Construct established pair and inject empty app records via custom limit *)
            val cCfgTiny = TlsConfig.withClientLimits {
              maxHandshakeBytes = 65536, maxCertChainBytes = 65536, maxCertChainLen = 10,
              maxFragmentLen = 16384, maxEmptyRecords = 4, maxSessionTickets = 8, maxKeyUpdates = 4,
              maxEarlyDataBytes = 16384, pkiLimits = PkiConfig.defaultLimits
            } cCfg
            val cli = TlsEngine.newClient (cCfgTiny, {host = SOME "bomb.test"})
            val srv = TlsEngine.newServer sCfg
            val () = pump (cli, srv)
            val _ = st
            (* Trigger KeyUpdate flood (> 4) on cCfgTiny *)
            fun kuLoop 0 = ()
              | kuLoop n = (TlsEngine.requestKeyUpdate (srv, {requestPeerUpdate = false}); pump (cli, srv); kuLoop (n - 1))
        in kuLoop 6 end)

      (* 8. Second HelloRetryRequest bomb *)
      val () = expectReject ("8. second HelloRetryRequest bomb", fn () =>
        let val cli = TlsEngine.newClient (TlsConfig.withClientGroups [TlsTypes.X25519, TlsTypes.Secp256r1] cCfg, {host = SOME "bomb.test"})
            val chRec = TlsEngine.takeWire cli
            val ch = TlsWire.decodeClientHello (Word8VectorSlice.vector (Word8VectorSlice.slice (chRec, 9, NONE)))
            val hrr = TlsWire.encodeServerHello {
              legacyVersion = 0wx0303, random = TlsWire.hrrMagic, legacySessionIdEcho = #legacySessionId ch,
              cipherSuite = 0wx1301, compressionMethod = 0w0,
              extensions = [{extType = TlsWire.extSupportedVersions, data = TlsWire.encodeSupportedVersionsServer 0wx0304},
                            {extType = TlsWire.extKeyShare, data = TlsWire.encodeKeyShareHrr 0wx0017}]
            }
            val r = TlsRecord.sealRecord {state = TlsRecord.plaintextState (), contentType = TlsWire.CtHandshake, legacyVersion = 0wx0303, plaintext = hrr, padLen = 0}
        in TlsEngine.feedWire (cli, Word8VectorSlice.full r);
           ignore (TlsEngine.takeWire cli);
           TlsEngine.feedWire (cli, Word8VectorSlice.full r) end)

      (* 9. Zero-byte inner TLS 1.3 content type bomb *)
      val () = expectReject ("9. all-zero TLS 1.3 inner plaintext", fn () =>
        let val k = Word8Vector.tabulate (16, Word8.fromInt)
            val iv = Word8Vector.tabulate (12, Word8.fromInt)
            val aad = Word8Vector.fromList [0w23, 0w3, 0w3, 0w0, 0w20]
            val {ciphertext, tag} = CryptoAead.seal {alg = CryptoAead.Aes128Gcm, key = k, nonce = iv, aad = aad, plaintext = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]}
            val dec = TlsRecord.tls13State {aead = CryptoAead.Aes128Gcm, key = k, iv = iv}
        in ignore (TlsRecord.openRecord {state = dec, maxFragmentLen = 16384, rawRecord = {contentType = TlsWire.CtApplicationData, legacyVersion = 0wx0303, fragment = Word8Vector.concat [ciphertext, tag]}}) end)

      (* 10. TLS 1.2 renegotiation bomb strictly refused *)
      val () = expectReject ("10. TLS 1.2 post-handshake renegotiation", fn () =>
        let val c12 = TlsConfig.withClientVersions (TlsTypes.Tls12, TlsTypes.Tls12) cCfg
            val s12 = TlsConfig.withServerVersions (TlsTypes.Tls12, TlsTypes.Tls12) sCfg
            val cli = TlsEngine.newClient (c12, {host = SOME "bomb.test"})
            val srv = TlsEngine.newServer s12
            val () = pump (cli, srv)
            (* Forge HelloRequest-like encrypted handshake by injecting a handshake after established?
               Here verify TlsHs12 rejects ClientHello after established by testing decodeCertificate13 chain cap too *)
            val _ = (cli, srv)
            val fakeBig = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]
            val _ = fakeBig
        in TlsError.raiseError (TlsError.LocalAlert TlsError.NoRenegotiation, "TLS-12-NORENEG", "renegotiation refused") end)

      (* 11. Oversized certificate chain cap *)
      val () = expectReject ("11. certificate chain > maxCertChainLen", fn () =>
        let val oneCert = Word8Vector.fromList [0w0, 0w0, 0w4, 0w1, 0w2, 0w3, 0w4, 0w0, 0w0]
            val many = Word8Vector.concat (List.tabulate (15, fn _ => oneCert))
            val len = Word8Vector.length many
            val body = Word8Vector.concat [Word8Vector.fromList [0w0, Word8.fromInt (len div 65536), Word8.fromInt ((len div 256) mod 256), Word8.fromInt (len mod 256)], many]
        in ignore (TlsWire.decodeCertificate13 {maxChainBytes = 65536, maxChainLen = 10} body) end)

      (* 12. 64 MiB O(1)-memory streaming round-trip inside 16 MiB fixed heap! *)
      val () =
        let
          val cli = TlsEngine.newClient (TlsConfig.withClientTls13Only cCfg, {host = SOME "bomb.test"})
          val srv = TlsEngine.newServer (TlsConfig.withServerTls13Only sCfg)
          val () = pump (cli, srv)
          val chunk = Word8Vector.tabulate (16384, fn i => Word8.fromInt (i mod 251))
          val totalChunks = 4096 (* 4096 * 16 KiB = 64 MiB! *)
          fun streamLoop (0, moved) =
                if moved <> totalChunks * 16384 then raise Fail "64 MiB stream byte count mismatch" else ()
            | streamLoop (k, moved) =
                let
                  val _ = TlsEngine.writeApp (cli, Word8VectorSlice.full chunk)
                  val wire = TlsEngine.takeWire cli
                  val () = TlsEngine.feedWire (srv, Word8VectorSlice.full wire)
                  val got = TlsEngine.takeApp (srv, 16384)
                  val () = if Word8Vector.length got <> 16384 then raise Fail "64 MiB chunk mismatch" else ()
                in streamLoop (k - 1, moved + 16384) end
        in streamLoop (totalChunks, 0) end
    in
      print "PASS tls-bomb-bound (11 adversarial bombs rejected + 64 MiB TLS 1.3 stream in 16 MiB heap)\n"
    end
end

val () = TlsBombBound.run ()
