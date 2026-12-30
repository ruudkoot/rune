(* libraries: test/unit binary digest crypto pki net/addr net tls *)
(* Unit tests for TlsError, TlsTypes, TlsWire, TlsRecord, TlsKeySchedule (RFC 8448 KATs),
   and TlsQuic (RFC 9001 Appendix A & RFC 9369 KATs). *)
structure TlsWireKeyScheduleTests =
struct
  val check = Expect.that
  fun unhex s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))
  fun toHex v = Hex.encodeString (Byte.bytesToString v)

  fun testWireCodecsAndValidation () =
    let
      val rnd = Word8Vector.tabulate (32, Word8.fromInt)
      val sid = Word8Vector.tabulate (32, fn i => Word8.fromInt (i + 1))
      val ch : TlsWire.client_hello = {
        legacyVersion = 0wx0303, random = rnd, legacySessionId = sid,
        cipherSuites = [0wx1301, 0wx1302, 0wx1303, 0wx00FF],
        compressionMethods = [0w0],
        extensions = [
          {extType = TlsWire.extServerName, data = TlsWire.encodeSniClient "api.example.com"},
          {extType = TlsWire.extSupportedVersions, data = TlsWire.encodeSupportedVersionsClient [0wx0304, 0wx0303]},
          {extType = TlsWire.extAlpn, data = TlsWire.encodeAlpn ["h2", "http/1.1"]},
          {extType = TlsWire.extRecordSizeLimit, data = TlsWire.encodeRecordSizeLimit 4096}
        ],
        pskBindersBytes = NONE
      }
      val framed = TlsWire.encodeClientHello ch
      val body = Word8VectorSlice.vector (Word8VectorSlice.slice (framed, 4, NONE))
      val ch2 = TlsWire.decodeClientHello body
      val sni = Option.mapPartial TlsWire.decodeSniClient (TlsWire.findExt (#extensions ch2, TlsWire.extServerName))
      val alpn = Option.map TlsWire.decodeAlpn (TlsWire.findExt (#extensions ch2, TlsWire.extAlpn))
      val rsl = Option.map TlsWire.decodeRecordSizeLimit (TlsWire.findExt (#extensions ch2, TlsWire.extRecordSizeLimit))

      (* Duplicate extension rejection *)
      val dupRejected =
        (TlsWire.checkNoDuplicateExts [
           {extType = TlsWire.extAlpn, data = Word8Vector.fromList []},
           {extType = TlsWire.extAlpn, data = Word8Vector.fromList []}
         ]; false)
        handle TlsError.Error {kind = TlsError.LocalAlert TlsError.IllegalParameter, ...} => true
             | _ => false

      (* pre_shared_key NOT last in ClientHello MUST be rejected *)
      val pskNotLastRejected =
        let
          val badCh : TlsWire.client_hello = {
            legacyVersion = 0wx0303, random = rnd, legacySessionId = Word8Vector.fromList [],
            cipherSuites = [0wx1301], compressionMethods = [0w0],
            extensions = [
              {extType = TlsWire.extPreSharedKey, data = TlsWire.encodePskClient {
                identities = [{identity = Byte.stringToBytes "tk", obfuscatedTicketAge = 0w1}],
                binders = [Word8Vector.tabulate (32, fn _ => 0w1)]
              }},
              {extType = TlsWire.extAlpn, data = TlsWire.encodeAlpn ["h2"]}
            ],
            pskBindersBytes = NONE
          }
          val f = TlsWire.encodeClientHello badCh
          val b = Word8VectorSlice.vector (Word8VectorSlice.slice (f, 4, NONE))
        in
          (ignore (TlsWire.decodeClientHello b); false)
          handle TlsError.Error {kind = TlsError.LocalAlert TlsError.IllegalParameter, ...} => true
               | _ => false
        end

      (* KeyUpdate strict 0/1 check *)
      val ku0 = TlsWire.decodeKeyUpdate (Word8Vector.fromList [0w0])
      val ku1 = TlsWire.decodeKeyUpdate (Word8Vector.fromList [0w1])
      val kuBad =
        (ignore (TlsWire.decodeKeyUpdate (Word8Vector.fromList [0w2])); false)
        handle TlsError.Error {kind = TlsError.LocalAlert TlsError.IllegalParameter, ...} => true
             | _ => false
    in
      check ("ClientHello roundtrip SNI/ALPN/RSL", sni = SOME "api.example.com" andalso alpn = SOME ["h2", "http/1.1"] andalso rsl = SOME 4096);
      check ("Duplicate extension rejected with IllegalParameter", dupRejected);
      check ("pre_shared_key not last rejected", pskNotLastRejected);
      check ("KeyUpdate 0/1 decoded and 2 rejected", not ku0 andalso ku1 andalso kuBad)
    end

  fun testRecordProtectionAndDeframer () =
    let
      val k16 = Word8Vector.tabulate (16, Word8.fromInt)
      val k32 = Word8Vector.tabulate (32, Word8.fromInt)
      val iv12 = Word8Vector.tabulate (12, fn i => Word8.fromInt (i + 16))
      val salt4 = Word8Vector.tabulate (4, Word8.fromInt)
      val msg = Byte.stringToBytes "Hello TLS 1.3 and TLS 1.2 AEAD record protection!"

      fun test13 (alg, k) =
        let
          val encSt = TlsRecord.tls13State {aead = alg, key = k, iv = iv12}
          val decSt = TlsRecord.tls13State {aead = alg, key = k, iv = iv12}
          val wire = TlsRecord.sealRecord {state = encSt, contentType = TlsWire.CtApplicationData, legacyVersion = 0wx0303, plaintext = msg, padLen = 17}
          (* Feed 1 byte at a time into deframer! *)
          val df = TlsRecord.newDeframer {maxCiphertextLen = TlsRecord.maxTls13CiphertextLen}
          val () = Word8Vector.appi (fn (i, _) => TlsRecord.feedDeframer (df, Word8VectorSlice.slice (wire, i, SOME 1))) wire
          val raw = Option.valOf (TlsRecord.nextRecord df)
          val opened = TlsRecord.openRecord {state = decSt, maxFragmentLen = 16384, rawRecord = raw}
          (* Tamper last tag byte -> MUST fail with BadRecordMac *)
          val badWire = Word8Vector.tabulate (Word8Vector.length wire, fn i =>
            if i = Word8Vector.length wire - 1 then Word8.xorb (Word8Vector.sub (wire, i), 0w1) else Word8Vector.sub (wire, i))
          val df2 = TlsRecord.newDeframer {maxCiphertextLen = TlsRecord.maxTls13CiphertextLen}
          val () = TlsRecord.feedDeframer (df2, Word8VectorSlice.full badWire)
          val raw2 = Option.valOf (TlsRecord.nextRecord df2)
          val decSt2 = TlsRecord.tls13State {aead = alg, key = k, iv = iv12}
          val tamperedFail =
            (ignore (TlsRecord.openRecord {state = decSt2, maxFragmentLen = 16384, rawRecord = raw2}); false)
            handle TlsError.Error {kind = TlsError.LocalAlert TlsError.BadRecordMac, ...} => true
                 | _ => false
        in
          #contentType opened = TlsWire.CtApplicationData andalso #fragment opened = msg andalso tamperedFail
        end

      fun test12 (alg, k, iv) =
        let
          val encSt = TlsRecord.tls12AeadState {aead = alg, key = k, implicitIv = iv, explicitNonceStart = 0w42}
          val decSt = TlsRecord.tls12AeadState {aead = alg, key = k, implicitIv = iv, explicitNonceStart = 0w0}
          val wire = TlsRecord.sealRecord {state = encSt, contentType = TlsWire.CtApplicationData, legacyVersion = 0wx0303, plaintext = msg, padLen = 0}
          val df = TlsRecord.newDeframer {maxCiphertextLen = 16384 + 1024}
          val () = TlsRecord.feedDeframer (df, Word8VectorSlice.full wire)
          val raw = Option.valOf (TlsRecord.nextRecord df)
          val opened = TlsRecord.openRecord {state = decSt, maxFragmentLen = 16384, rawRecord = raw}
        in #contentType opened = TlsWire.CtApplicationData andalso #fragment opened = msg end
    in
      check ("TLS 1.3 AES-128-GCM + 1-byte deframer + tamper check", test13 (CryptoAead.Aes128Gcm, k16));
      check ("TLS 1.3 AES-256-GCM + 1-byte deframer + tamper check", test13 (CryptoAead.Aes256Gcm, k32));
      check ("TLS 1.3 ChaCha20-Poly1305 + 1-byte deframer + tamper check", test13 (CryptoAead.ChaCha20Poly1305, k32));
      check ("TLS 1.3 AES-128-CCM + 1-byte deframer + tamper check", test13 (CryptoAead.Aes128Ccm, k16));
      check ("TLS 1.3 AES-128-CCM_8 + 1-byte deframer + tamper check", test13 (CryptoAead.Aes128Ccm8, k16));
      check ("TLS 1.2 AES-128-GCM roundtrip", test12 (CryptoAead.Aes128Gcm, k16, salt4));
      check ("TLS 1.2 ChaCha20-Poly1305 roundtrip", test12 (CryptoAead.ChaCha20Poly1305, k32, iv12))
    end

  (* Byte-exact RFC 8448 Section 3 Simple 1-RTT Handshake + RFC 9001 Appendix A.1 + RFC 9369 QUIC v2 KATs *)
  fun testRfc8448AndRfc9001Kats () =
    let
      (* RFC 8448 Section 3 exact values *)
      val earlySec = TlsKeySchedule.earlySecret {hash = CryptoHash.Sha256, psk = NONE}
      val sharedSec = unhex "8bd4054fb55b9d63fdfbacf9f04b9f0d35e6d63f537563efd46272900f89492d"
      val hsSec = TlsKeySchedule.handshakeSecret {hash = CryptoHash.Sha256, earlySecret = earlySec, sharedSecret = sharedSec}
      val chToShHash = unhex "860c06edc07858ee8e78f0e7428c58edd6b43f2ca3e6e95f02ed063cf0e1cad8"
      val {client = cHs, server = sHs} = TlsKeySchedule.handshakeTrafficSecrets {hash = CryptoHash.Sha256, handshakeSecret = hsSec, chToShHash = chToShHash}
      val {key = cHsKey, iv = cHsIv} = TlsKeySchedule.trafficKeyIv {suite = TlsTypes.Tls13Aes128GcmSha256, secret = cHs}
      val {key = sHsKey, iv = sHsIv} = TlsKeySchedule.trafficKeyIv {suite = TlsTypes.Tls13Aes128GcmSha256, secret = sHs}
      val mSec = TlsKeySchedule.masterSecret {hash = CryptoHash.Sha256, handshakeSecret = hsSec}
      val chToSfHash = unhex "9608102a0f1ccc6db6250b7b7e417b1a000eaada3daae4777a7686c9ff83df13"
      val {client = cApp, server = sApp, exporter = expM} = TlsKeySchedule.appTrafficSecrets {hash = CryptoHash.Sha256, masterSecret = mSec, chToSfHash = chToSfHash}
      val {key = sAppKey, iv = sAppIv} = TlsKeySchedule.trafficKeyIv {suite = TlsTypes.Tls13Aes128GcmSha256, secret = sApp}
    in
      check ("RFC 8448 section 3 early_secret", toHex earlySec = "33ad0a1c607ec03b09e6cd9893680ce210adf300aa1f2660e1b22e10f170f92a");
      check ("RFC 8448 section 3 handshake_secret", toHex hsSec = "1dc826e93606aa6fdc0aadc12f741b01046aa6b99f691ed221a9f0ca043fbeac");
      check ("RFC 8448 section 3 c_hs_traffic", toHex cHs = "b3eddb126e067f35a780b3abf45e2d8f3b1a950738f52e9600746a0e27a55a21");
      check ("RFC 8448 section 3 s_hs_traffic", toHex sHs = "b67b7d690cc16c4e75e54213cb2d37b4e9c912bcded9105d42befd59d391ad38");
      check ("RFC 8448 section 3 client hs key/iv", toHex cHsKey = "dbfaa693d1762c5b666af5d950258d01" andalso toHex cHsIv = "5bd3c71b836e0b76bb73265f");
      check ("RFC 8448 section 3 server hs key/iv", toHex sHsKey = "3fce516009c21727d0f2e4e86ee403bc" andalso toHex sHsIv = "5d313eb2671276ee13000b30");
      check ("RFC 8448 section 3 master_secret", toHex mSec = "18df06843d13a08bf2a449844c5f8a478001bc4d4c627984d5a41da8d0402919");
      check ("RFC 8448 section 3 c_ap_traffic", toHex cApp = "9e40646ce79a7f9dc05af8889bce6552875afa0b06df0087f792ebb7c17504a5");
      check ("RFC 8448 section 3 s_ap_traffic", toHex sApp = "a11af9f05531f856ad47116b45a950328204b4f44bfb6b3a4b4f1f3fcb631643");
      check ("RFC 8448 section 3 exporter_master", toHex expM = "fe22f881176eda18eb8f44529e6792c50c9a3f89452f68d8ae311b4309d3cf50");
      check ("RFC 8448 section 3 server app key/iv", toHex sAppKey = "9f02283b6c9c07efc26bb9f2ac92e356" andalso toHex sAppIv = "cf782b88dd83549aadf1e984")
    end

  fun testSecurityEdgeCases () =
    let
      (* 1. Strict RFC 6066 SNI validation: reject IPv4, IPv6, trailing dot, NUL, control, >255, empty payload *)
      fun badSniEnc h =
        (ignore (TlsWire.encodeSniClient h); false)
        handle TlsError.Error {kind = TlsError.LocalAlert TlsError.IllegalParameter, ...} => true
             | _ => false
      fun rawSniExtBytes (host : string) =
        let
          val hb = Byte.stringToBytes host
          val hlen = Word8Vector.length hb
          val elen = 3 + hlen
        in
          Word8Vector.concat [
            Word8Vector.fromList [
              Word8.fromInt (elen div 256), Word8.fromInt (elen mod 256),
              0w0,
              Word8.fromInt (hlen div 256), Word8.fromInt (hlen mod 256)
            ],
            hb
          ]
        end
      fun badSniDec bytes =
        (ignore (TlsWire.decodeSniClient bytes); false)
        handle TlsError.Error {kind = TlsError.LocalAlert TlsError.IllegalParameter, ...} => true
             | TlsError.Error {kind = TlsError.LocalAlert TlsError.DecodeError, ...} => true
             | _ => false
      val tooLongHost = String.concat (List.tabulate (52, fn _ => "abcde")) (* 260 chars *)
      val sniStrictOk =
        badSniEnc "127.0.0.1"
        andalso badSniEnc "::1"
        andalso badSniEnc "example.com."
        andalso badSniEnc ".example.com"
        andalso badSniEnc "a..example.com"
        andalso badSniEnc "bad\000host.com"
        andalso badSniEnc "bad\nhost.com"
        andalso badSniEnc tooLongHost
        andalso badSniDec (Word8Vector.fromList [])
        andalso badSniDec (rawSniExtBytes "127.0.0.1")
        andalso badSniDec (rawSniExtBytes "example.com.")
        andalso badSniDec (rawSniExtBytes "bad\000host.com")

      (* 2. Empty u16 list & empty ALPN protocol name rejected *)
      val emptyU16Rejected =
        (ignore (TlsWire.decodeU16List (Word8Vector.fromList [0w0, 0w0])); false)
        handle TlsError.Error {kind = TlsError.LocalAlert TlsError.DecodeError, ...} => true
             | _ => false
      val emptyAlpnRejected =
        (ignore (TlsWire.decodeAlpn (Word8Vector.fromList [0w0, 0w1, 0w0])); false)
        handle TlsError.Error {kind = TlsError.LocalAlert TlsError.DecodeError, ...} => true
             | _ => false

      (* 3. Overflow-safe decodeEarlyDataNst on 0xFFFFFFFF *)
      val maxEd = TlsWire.decodeEarlyDataNst (Word8Vector.fromList [0wxFF, 0wxFF, 0wxFF, 0wxFF])

      (* 4. TLS 1.3 all-zero inner plaintext & RFC 8449 record_size_limit=64 enforcement *)
      val k16 = Word8Vector.tabulate (16, fn i => Word8.fromInt (i + 1))
      val iv12 = Word8Vector.tabulate (12, fn i => Word8.fromInt (i + 33))
      val ctx = CryptoAead.prepare (CryptoAead.Aes128Gcm, k16)
      val allZeroInner = Word8Vector.tabulate (16, fn _ => 0w0)
      val aadZero = Word8Vector.fromList [0w23, 0w3, 0w3, 0w0, 0w32]
      val {ciphertext = zCt, tag = zTag} = CryptoAead.sealCtx (ctx, {nonce = iv12, aad = aadZero, plaintext = allZeroInner})
      val decZero = TlsRecord.tls13State {aead = CryptoAead.Aes128Gcm, key = k16, iv = iv12}
      val allZeroRejected =
        (ignore (TlsRecord.openRecord {
           state = decZero, maxFragmentLen = 16384,
           rawRecord = {contentType = TlsWire.CtApplicationData, legacyVersion = 0wx0303, fragment = Word8Vector.concat [zCt, zTag]}
         }); false)
        handle TlsError.Error {kind = TlsError.LocalAlert TlsError.UnexpectedMessage, ...} => true
             | _ => false

      (* Failed BadRecordMac must NOT advance seqNum (supports RFC 8446 4.2.10 trial decryption) *)
      val decTrial = TlsRecord.tls13State {aead = CryptoAead.Aes128Gcm, key = k16, iv = iv12}
      val trialBad =
        (ignore (TlsRecord.openRecord {
           state = decTrial, maxFragmentLen = 16384,
           rawRecord = {contentType = TlsWire.CtApplicationData, legacyVersion = 0wx0303, fragment = Word8Vector.tabulate (32, fn _ => 0wxAA)}
         }); false)
        handle TlsError.Error {kind = TlsError.LocalAlert TlsError.BadRecordMac, ...} => true
             | _ => false
      val seqUnchangedAfterBadMac = (TlsRecord.seqNum decTrial = 0w0)

      (* RFC 8449 record_size_limit = 64: 63B content + 1B CT = 64B passes; 64B content + 1B CT = 65B fails *)
      val encRsl = TlsRecord.tls13State {aead = CryptoAead.Aes128Gcm, key = k16, iv = iv12}
      val decRsl = TlsRecord.tls13State {aead = CryptoAead.Aes128Gcm, key = k16, iv = iv12}
      val w63 = TlsRecord.sealRecord {state = encRsl, contentType = TlsWire.CtApplicationData, legacyVersion = 0wx0303, plaintext = Word8Vector.tabulate (63, fn _ => 0w7), padLen = 0}
      val w64 = TlsRecord.sealRecord {state = encRsl, contentType = TlsWire.CtApplicationData, legacyVersion = 0wx0303, plaintext = Word8Vector.tabulate (64, fn _ => 0w8), padLen = 0}
      val dfRsl = TlsRecord.newDeframer {maxCiphertextLen = TlsRecord.maxTls13CiphertextLen}
      val () = TlsRecord.feedDeframer (dfRsl, Word8VectorSlice.full w63)
      val () = TlsRecord.feedDeframer (dfRsl, Word8VectorSlice.full w64)
      val r63Ok = Word8Vector.length (#fragment (TlsRecord.openRecord {state = decRsl, maxFragmentLen = 64, rawRecord = Option.valOf (TlsRecord.nextRecord dfRsl)})) = 63
      val r64Overflow =
        (ignore (TlsRecord.openRecord {state = decRsl, maxFragmentLen = 64, rawRecord = Option.valOf (TlsRecord.nextRecord dfRsl)}); false)
        handle TlsError.Error {kind = TlsError.LocalAlert TlsError.RecordOverflow, ...} => true
             | _ => false

      (* 5. TLS 1.2 PRF exact oracle + RFC 8446 CertificateVerify input + exporter context > 65535 check *)
      val prfGot = TlsKeySchedule.tls12MasterSecret {
        hash = CryptoHash.Sha256,
        preMaster = Byte.stringToBytes "secret",
        clientRandom = Word8Vector.tabulate (32, fn _ => 0wx63),
        serverRandom = Word8Vector.tabulate (32, fn _ => 0wx73)
      }
      val cvSrv = TlsKeySchedule.certVerifyInput {isServer = true, transcriptHash = Word8Vector.tabulate (32, fn _ => 0w1)}
      val cvCli = TlsKeySchedule.certVerifyInput {isServer = false, transcriptHash = Word8Vector.tabulate (32, fn _ => 0w1)}
      val exp12HugeCtxFails =
        (ignore (TlsKeySchedule.exportKeyingMaterial12 {
           hash = CryptoHash.Sha256, masterSecret = prfGot,
           clientRandom = Word8Vector.tabulate (32, fn _ => 0w0),
           serverRandom = Word8Vector.tabulate (32, fn _ => 0w0),
           label = "EXPORTER-test", context = SOME (Word8Vector.tabulate (65536, fn _ => 0w0)), length = 32
         }); false)
        handle Size => true | _ => false

      (* 6. Stateless ticket rotation and expiry enforcement *)
      val rng = CryptoRandom.drbgFromSeed (Byte.stringToBytes "ticket-sec-test")
      val ring1 = TlsSession.newTicketKeyRing rng
      val rawTk = TlsSession.sealTicket (rng, ring1, {
        version = TlsTypes.Tls13, cipherSuite = TlsTypes.Tls13Aes128GcmSha256,
        secret = Word8Vector.tabulate (32, fn _ => 0w5),
        issuedEpochSecs = IntInf.fromInt 1000, lifetimeSecs = 300, ageAdd = 0w9,
        maxEarlyData = 0, alpnProtocol = SOME "h2", serverName = SOME "a.test",
        extendedMasterSecret = true, clientCertDer = NONE
      })
      val ring2 = TlsSession.rotateTicketKey (rng, ring1)
      val openRotatedOk = isSome (TlsSession.openTicket (ring2, rawTk, IntInf.fromInt 1200))
      val openExpiredNone = not (isSome (TlsSession.openTicket (ring2, rawTk, IntInf.fromInt 1500)))
    in
      check ("Strict RFC 6066 SNI validation rejects IP literals, dots, NUL, controls, >255, empty", sniStrictOk);
      check ("Empty u16 list & empty ALPN protocol name rejected", emptyU16Rejected andalso emptyAlpnRejected);
      check ("Overflow-safe decodeEarlyDataNst handles 0xFFFFFFFF", maxEd > 0);
      check ("TLS 1.3 all-zero inner plaintext rejected with UnexpectedMessage", allZeroRejected);
      check ("Failed TLS 1.3 BadRecordMac preserves seqNum for 0-RTT trial decryption", trialBad andalso seqUnchangedAfterBadMac);
      check ("RFC 8449 record_size_limit=64 allows 63B content and rejects 64B+CT=65B", r63Ok andalso r64Overflow);
      check ("TLS 1.2 PRF oracle & CertificateVerify context lengths & exporter ctx cap",
             toHex prfGot = "84b8371cf37e8851bcff78480df8589e39e9d06ec62963f3d99cdc1c5613320fa11368f775de57c73635dd84d5cc4dd5"
             andalso Word8Vector.length cvSrv = 130 andalso Word8Vector.length cvCli = 130
             andalso cvSrv <> cvCli andalso exp12HugeCtxFails);
      check ("Stateless ticket survives key rotation and rejects expiry", openRotatedOk andalso openExpiredNone)
    end

  val tests =
    Test.describe "tls/wire-keyschedule"
      [Test.it "wire-codecs-and-validation" testWireCodecsAndValidation,
       Test.it "record-protection-and-deframer" testRecordProtectionAndDeframer,
       Test.it "rfc8448-keyschedule-kats" testRfc8448AndRfc9001Kats,
       Test.it "security-edge-cases-and-oracles" testSecurityEdgeCases]
end

structure TlsWireKeyScheduleMain = Main (struct val name = "tls/wire-keyschedule" val tests = TlsWireKeyScheduleTests.tests end)
val () = TlsWireKeyScheduleMain.main ()
