(* libraries: test/unit binary digest crypto pki net/addr net tls *)
(* Unit tests for TlsError, TlsTypes, TlsWire, TlsRecord, TlsKeySchedule (RFC 8448 KATs),
   and TlsQuic (RFC 9001 Appendix A & RFC 9369 KATs). *)
structure TlsWireKeyScheduleTests =
struct
  val check = Expect.that
  fun unhex s = Byte.stringToBytes (Option.valOf (Hex.toBytes s))
  fun toHex v = Hex.fromBytes (Byte.bytesToString v)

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
      val earlySec = TlsKeySchedule.earlySecret {hash = Kdf.KdfSha256, psk = NONE}
      val sharedSec = unhex "8bd4054fb55b9d63fdfbacf9f04b9f0d35e6d63f537563efd46272900f89492d"
      val hsSec = TlsKeySchedule.handshakeSecret {hash = Kdf.KdfSha256, earlySecret = earlySec, sharedSecret = sharedSec}
      val chToShHash = unhex "860c06edc07858ee8e78f0e7428c58edd6b43f2ca3e6e95f02ed063cf0e1cad8"
      val {client = cHs, server = sHs} = TlsKeySchedule.handshakeTrafficSecrets {hash = Kdf.KdfSha256, handshakeSecret = hsSec, chToShHash = chToShHash}
      val {key = cHsKey, iv = cHsIv} = TlsKeySchedule.trafficKeyIv {suite = TlsTypes.Tls13Aes128GcmSha256, secret = cHs}
      val {key = sHsKey, iv = sHsIv} = TlsKeySchedule.trafficKeyIv {suite = TlsTypes.Tls13Aes128GcmSha256, secret = sHs}
      val mSec = TlsKeySchedule.masterSecret {hash = Kdf.KdfSha256, handshakeSecret = hsSec}
      val chToSfHash = unhex "9608102a0f1ccc6db6250b7b7e417b1a000eaada3daae4777a7686c9ff83df13"
      val {client = cApp, server = sApp, exporter = expM} = TlsKeySchedule.appTrafficSecrets {hash = Kdf.KdfSha256, masterSecret = mSec, chToSfHash = chToSfHash}
      val {key = sAppKey, iv = sAppIv} = TlsKeySchedule.trafficKeyIv {suite = TlsTypes.Tls13Aes128GcmSha256, secret = sApp}

      (* RFC 9001 Appendix A.1 QUIC v1 Initial Secrets KAT *)
      val dcid = unhex "8394c8f03e515708"
      val {clientInitialSecret = q1Cli, serverInitialSecret = q1Srv} = TlsQuic.deriveInitialSecrets {version = TlsQuic.quicVersion1, dcid = dcid}
      val q1CliKeys = TlsQuic.derivePacketKeys {version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = q1Cli}
      val q1SrvKeys = TlsQuic.derivePacketKeys {version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = q1Srv}
      (* RFC 9001 Appendix A.2 header protection sample -> mask *)
      val q1Mask = TlsQuic.headerProtectMask {
        suite = TlsTypes.Tls13Aes128GcmSha256,
        hpKey = #hp q1CliKeys,
        sample16 = unhex "d1b1c98dd7689fb8ec11d242b123dc9b"
      }

      (* RFC 9369 Section 3.3 QUIC v2 Initial Secrets KAT *)
      val {clientInitialSecret = q2Cli, ...} = TlsQuic.deriveInitialSecrets {version = TlsQuic.quicVersion2, dcid = dcid}
      val q2CliKeys = TlsQuic.derivePacketKeys {version = TlsQuic.quicVersion2, suite = TlsTypes.Tls13Aes128GcmSha256, secret = q2Cli}

      (* RFC 9001 Appendix A.4 Retry Integrity Tag KAT *)
      val retryBody = unhex "ff000000010008f067a5502a4262b5746f6b656e"
      val retryTag = TlsQuic.retryIntegrityTag {
        version = TlsQuic.quicVersion1,
        origDcid = dcid,
        retryPacketWithoutTag = retryBody
      }
      (* Pre-expanded packet_cipher seal/open + HP mask + key update *)
      val q1Cipher = TlsQuic.preparePacketCipher {version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = q1Cli}
      val q1Mask2 = TlsQuic.packetHpMask (q1Cipher, unhex "d1b1c98dd7689fb8ec11d242b123dc9b")
      val sealedPkt = TlsQuic.sealPacket (q1Cipher, {
        packetNumber = 0w42,
        header = Byte.stringToBytes "quic-hdr",
        plaintext = Byte.stringToBytes "quic-frame-payload"
      })
      val openedPkt = TlsQuic.openPacket (q1Cipher, {
        packetNumber = 0w42,
        header = Byte.stringToBytes "quic-hdr",
        ciphertextAndTag = sealedPkt
      })
      val q1NextSec = TlsQuic.nextPacketSecret {
        version = TlsQuic.quicVersion1,
        suite = TlsTypes.Tls13Aes128GcmSha256,
        secret = q1Cli
      }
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
      check ("RFC 8448 section 3 server app key/iv", toHex sAppKey = "9f02283b6c9c07efc26bb9f2ac92e356" andalso toHex sAppIv = "cf782b88dd83549aadf1e984");
      check ("RFC 9001 A.1 client_initial_secret", toHex q1Cli = "c00cf151ca5be075ed0ebfb5c80323c42d6b7db67881289af4008f1f6c357aea");
      check ("RFC 9001 A.1 server_initial_secret", toHex q1Srv = "3c199828fd139efd216c155ad844cc81fb82fa8d7446fa7d78be803acdda951b");
      check ("RFC 9001 A.1 client key/iv/hp",
             toHex (#key q1CliKeys) = "1f369613dd76d5467730efcbe3b1a22d"
             andalso toHex (#iv q1CliKeys) = "fa044b2f42a3fd3b46fb255c"
             andalso toHex (#hp q1CliKeys) = "9f50449e04a0e810283a1e9933adedd2");
      check ("RFC 9001 A.1 server key/iv/hp",
             toHex (#key q1SrvKeys) = "cf3a5331653c364c88f0f379b6067e37"
             andalso toHex (#iv q1SrvKeys) = "0ac1493ca1905853b0bba03e"
             andalso toHex (#hp q1SrvKeys) = "c206b8d9b9f0f37644430b490eeaa314");
      check ("RFC 9001 A.2 HP mask", toHex q1Mask = "437b9aec36" andalso q1Mask2 = q1Mask);
      check ("RFC 9001 A.4 Retry Integrity Tag KAT", toHex retryTag = "04a265ba2eff4d829058fb3f0f2496ba");
      check ("TlsQuic pre-expanded packet_cipher seal/open + key update",
             openedPkt = SOME (Byte.stringToBytes "quic-frame-payload")
             andalso Word8Vector.length q1NextSec = 32
             andalso q1NextSec <> q1Cli);
      check ("RFC 9369 section 3.3 QUIC v2 client key/iv/hp",
             toHex (#key q2CliKeys) = "8b1a0bc121284290a29e0971b5cd045d"
             andalso toHex (#iv q2CliKeys) = "91f73e2351d8fa91660e909f"
             andalso toHex (#hp q2CliKeys) = "45b95e15235d6f45a6b19cbcb0294ba9")
    end

  val tests =
    Test.describe "tls/wire-keyschedule"
      [Test.it "wire-codecs-and-validation" testWireCodecsAndValidation,
       Test.it "record-protection-and-deframer" testRecordProtectionAndDeframer,
       Test.it "rfc8448-and-rfc9001-kats" testRfc8448AndRfc9001Kats]
end

structure TlsWireKeyScheduleMain = Main (struct val name = "tls/wire-keyschedule" val tests = TlsWireKeyScheduleTests.tests end)
val () = TlsWireKeyScheduleMain.main ()
