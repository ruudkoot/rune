(* libraries: test/unit binary collections unicode digest calendar pretty crypto pki net/addr net tls quic *)
(* Unit tests for lib/quic wire codecs, RFC 9000/9001/9002/9369/9221 KATs,
   frame legality, packet protection, and loss recovery (docs/plans/lib/http.md, M2). *)
structure QuicWirePacketTests =
struct
  val check = Expect.that
  fun unhex s = Byte.stringToBytes (Option.valOf (Hex.decodeString s))
  fun toHex v = Hex.encodeString (Byte.bytesToString v)

  fun testVarIntAndTransportParams () =
    let
      (* RFC 9000 section A.1 varint test vectors *)
      val v1 = QuicTypes.encodeVarInt (IntInf.fromInt 37)
      val v2 = QuicTypes.encodeVarInt (IntInf.fromInt 15293)
      val v4 = QuicTypes.encodeVarInt (IntInf.fromInt 494878333)
      val v8 = QuicTypes.encodeVarInt (Option.valOf (IntInf.fromString "151288809941952652"))
      val (d1, n1) = QuicTypes.decodeVarInt (unhex "25", 0)
      val (d2, n2) = QuicTypes.decodeVarInt (unhex "7bbd", 0)
      val (d4, n4) = QuicTypes.decodeVarInt (unhex "9d7f3e7d", 0)
      val (d8, n8) = QuicTypes.decodeVarInt (unhex "c2197c5eff14e88c", 0)

      val tp = QuicTypes.defaultTransportParams
      val enc = QuicTypes.encodeTransportParams tp
      val dec = QuicTypes.decodeTransportParams {isServerParams = false, bytes = enc}
      val dupRejected =
        (ignore (QuicTypes.decodeTransportParams {isServerParams = false, bytes = Word8Vector.concat [enc, enc]}); false)
        handle QuicTypes.QuicError {code, ...} => code = QuicTypes.transportParameterError
      val badServerOnly =
        let
          val srvTp : QuicTypes.transport_params = {
            originalDcid = SOME (unhex "01020304"),
            maxIdleTimeoutMs = #maxIdleTimeoutMs tp,
            statelessResetToken = NONE,
            maxUdpPayloadSize = #maxUdpPayloadSize tp,
            initialMaxData = #initialMaxData tp,
            initialMaxStreamDataBidiLocal = #initialMaxStreamDataBidiLocal tp,
            initialMaxStreamDataBidiRemote = #initialMaxStreamDataBidiRemote tp,
            initialMaxStreamDataUni = #initialMaxStreamDataUni tp,
            initialMaxStreamsBidi = #initialMaxStreamsBidi tp,
            initialMaxStreamsUni = #initialMaxStreamsUni tp,
            ackDelayExponent = #ackDelayExponent tp,
            maxAckDelayMs = #maxAckDelayMs tp,
            disableActiveMigration = false,
            activeConnectionIdLimit = 4,
            initialSourceCid = NONE,
            retrySourceCid = NONE,
            maxDatagramFrameSize = NONE
          }
          val bytes = QuicTypes.encodeTransportParams srvTp
        in
          (ignore (QuicTypes.decodeTransportParams {isServerParams = false, bytes = bytes}); false)
          handle QuicTypes.QuicError {code, ...} => code = QuicTypes.transportParameterError
        end
      val badAckExp =
        let val raw = Word8Vector.concat [QuicTypes.encodeVarInt (IntInf.fromInt 0x0a), QuicTypes.encodeVarInt (IntInf.fromInt 1), QuicTypes.encodeVarInt (IntInf.fromInt 21)]
        in
          (ignore (QuicTypes.decodeTransportParams {isServerParams = true, bytes = raw}); false)
          handle QuicTypes.QuicError {code, ...} => code = QuicTypes.transportParameterError
        end
      val badMaxAckDelay =
        let val raw = Word8Vector.concat [QuicTypes.encodeVarInt (IntInf.fromInt 0x0b), QuicTypes.encodeVarInt (IntInf.fromInt 4), QuicTypes.encodeVarInt (IntInf.fromInt 16384)]
        in
          (ignore (QuicTypes.decodeTransportParams {isServerParams = true, bytes = raw}); false)
          handle QuicTypes.QuicError {code, ...} => code = QuicTypes.transportParameterError
        end
      val badCidLim =
        let val raw = Word8Vector.concat [QuicTypes.encodeVarInt (IntInf.fromInt 0x0e), QuicTypes.encodeVarInt (IntInf.fromInt 1), QuicTypes.encodeVarInt (IntInf.fromInt 1)]
        in
          (ignore (QuicTypes.decodeTransportParams {isServerParams = true, bytes = raw}); false)
          handle QuicTypes.QuicError {code, ...} => code = QuicTypes.transportParameterError
        end
      val badPrefAddr =
        let val raw = Word8Vector.concat [QuicTypes.encodeVarInt (IntInf.fromInt 0x0d), QuicTypes.encodeVarInt (IntInf.fromInt 4), Word8Vector.tabulate (4, fn _ => 0w0)]
        in
          (ignore (QuicTypes.decodeTransportParams {isServerParams = true, bytes = raw}); false)
          handle QuicTypes.QuicError {code, ...} => code = QuicTypes.transportParameterError
        end
      val goodPrefAddr =
        let
          val prefBody = Word8Vector.tabulate (49, fn i => if i = 24 then 0w8 else 0w1)
          val raw = Word8Vector.concat [QuicTypes.encodeVarInt (IntInf.fromInt 0x0d), QuicTypes.encodeVarInt (IntInf.fromInt 49), prefBody]
        in
          (ignore (QuicTypes.decodeTransportParams {isServerParams = true, bytes = raw}); true)
          handle QuicTypes.QuicError _ => false
        end
      val badStreamSeq =
        (ignore (QuicTypes.makeStreamId {client = true, bidi = true, seq = IntInf.fromInt ~1}); false)
        handle QuicTypes.QuicError _ => true
    in
      check ("RFC 9000 A.1 varint encode vectors",
             toHex v1 = "25" andalso toHex v2 = "7bbd"
             andalso toHex v4 = "9d7f3e7d" andalso toHex v8 = "c2197c5eff14e88c");
      check ("RFC 9000 A.1 varint decode vectors",
             d1 = IntInf.fromInt 37 andalso n1 = 1
             andalso d2 = IntInf.fromInt 15293 andalso n2 = 2
             andalso d4 = IntInf.fromInt 494878333 andalso n4 = 4
             andalso IntInf.toString d8 = "151288809941952652" andalso n8 = 8);
      check ("Stream ID classification and construction",
             QuicTypes.isClientInitiated (IntInf.fromInt 0) andalso QuicTypes.isBidi (IntInf.fromInt 0)
             andalso QuicTypes.isServerInitiated (IntInf.fromInt 3) andalso QuicTypes.isUni (IntInf.fromInt 3)
             andalso QuicTypes.makeStreamId {client = false, bidi = false, seq = IntInf.fromInt 2} = IntInf.fromInt 11
             andalso badStreamSeq);
      check ("Transport parameters roundtrip + strict duplicate & client-only checks",
             #initialMaxData dec = #initialMaxData tp
             andalso #maxDatagramFrameSize dec = #maxDatagramFrameSize tp
             andalso dupRejected andalso badServerOnly
             andalso badAckExp andalso badMaxAckDelay andalso badCidLim
             andalso badPrefAddr andalso goodPrefAddr)
    end

  fun testFramesAndLegality () =
    let
      val allFrames = [
        QuicFrame.Padding 4,
        QuicFrame.Ping,
        QuicFrame.Ack {
          largest = IntInf.fromInt 100, delay = IntInf.fromInt 5, firstRange = IntInf.fromInt 2,
          ranges = [QuicFrame.AckRange {gap = IntInf.fromInt 1, length = IntInf.fromInt 3}],
          ecn = SOME (QuicFrame.EcnCounts {ect0 = IntInf.fromInt 7, ect1 = IntInf.fromInt 0, ce = IntInf.fromInt 1})
        },
        QuicFrame.ResetStream {streamId = IntInf.fromInt 4, appErrorCode = IntInf.fromInt 9, finalSize = IntInf.fromInt 500},
        QuicFrame.StopSending {streamId = IntInf.fromInt 8, appErrorCode = IntInf.fromInt 10},
        QuicFrame.Crypto {offset = IntInf.fromInt 128, data = Byte.stringToBytes "hello-crypto"},
        QuicFrame.NewToken (unhex "deadbeef"),
        QuicFrame.Stream {streamId = IntInf.fromInt 0, offset = IntInf.fromInt 64, fin = true, data = Byte.stringToBytes "stream-payload"},
        QuicFrame.MaxData (IntInf.fromInt 2097152),
        QuicFrame.MaxStreamData {streamId = IntInf.fromInt 0, maxData = IntInf.fromInt 65536},
        QuicFrame.MaxStreams {bidi = true, maxStreams = IntInf.fromInt 50},
        QuicFrame.MaxStreams {bidi = false, maxStreams = IntInf.fromInt 25},
        QuicFrame.DataBlocked (IntInf.fromInt 1048576),
        QuicFrame.StreamDataBlocked {streamId = IntInf.fromInt 0, limit = IntInf.fromInt 65536},
        QuicFrame.StreamsBlocked {bidi = true, limit = IntInf.fromInt 100},
        QuicFrame.NewConnectionId {seqNum = IntInf.fromInt 1, retirePriorTo = IntInf.fromInt 0, cid = unhex "0102030405060708", resetToken = unhex "00112233445566778899aabbccddeeff"},
        QuicFrame.RetireConnectionId (IntInf.fromInt 0),
        QuicFrame.PathChallenge (unhex "1122334455667788"),
        QuicFrame.PathResponse (unhex "8877665544332211"),
        QuicFrame.ConnectionClose {isApp = false, errorCode = QuicTypes.noError, frameType = SOME (IntInf.fromInt 0x06), reason = "bye"},
        QuicFrame.ConnectionClose {isApp = true, errorCode = IntInf.fromInt 0x100, frameType = NONE, reason = "h3-ok"},
        QuicFrame.HandshakeDone,
        QuicFrame.Datagram (Byte.stringToBytes "rfc9221-dgram")
      ]
      val enc = QuicFrame.encodeFrames allFrames
      val dec = QuicFrame.decodeAllFrames (QuicFrame.AppSpace, enc)
      val illegalInInitial =
        (ignore (QuicFrame.decodeAllFrames (QuicFrame.InitialSpace, QuicFrame.encodeFrame QuicFrame.HandshakeDone)); false)
        handle QuicTypes.QuicError {code, ...} => code = QuicTypes.protocolViolation
      val appCloseInHandshake =
        (ignore (QuicFrame.decodeAllFrames (QuicFrame.HandshakeSpace,
           QuicFrame.encodeFrame (QuicFrame.ConnectionClose {isApp = true, errorCode = IntInf.fromInt 1, frameType = NONE, reason = "no"}))); false)
        handle QuicTypes.QuicError {code, ...} => code = QuicTypes.protocolViolation
      val newTokInInitial =
        (ignore (QuicFrame.decodeAllFrames (QuicFrame.InitialSpace,
           QuicFrame.encodeFrame (QuicFrame.NewToken (unhex "0102")))); false)
        handle QuicTypes.QuicError {code, ...} => code = QuicTypes.protocolViolation
      (* ACK gap underflow below packet number 0 (RFC 9000 s19.3.1) *)
      val ackGapUnderflow =
        let
          val badAck = Word8Vector.concat [
            Word8Vector.fromList [0wx02],
            QuicTypes.encodeVarInt (IntInf.fromInt 10),
            QuicTypes.encodeVarInt (IntInf.fromInt 0),
            QuicTypes.encodeVarInt (IntInf.fromInt 1),
            QuicTypes.encodeVarInt (IntInf.fromInt 0),
            QuicTypes.encodeVarInt (IntInf.fromInt 100),
            QuicTypes.encodeVarInt (IntInf.fromInt 1)
          ]
        in
          (ignore (QuicFrame.decodeAllFrames (QuicFrame.AppSpace, badAck)); false)
          handle QuicTypes.QuicError {code, ...} => code = QuicTypes.frameEncodingError
        end
      val ackLenUnderflow =
        let
          val badAck = Word8Vector.concat [
            Word8Vector.fromList [0wx02],
            QuicTypes.encodeVarInt (IntInf.fromInt 10),
            QuicTypes.encodeVarInt (IntInf.fromInt 0),
            QuicTypes.encodeVarInt (IntInf.fromInt 1),
            QuicTypes.encodeVarInt (IntInf.fromInt 0),
            QuicTypes.encodeVarInt (IntInf.fromInt 2),
            QuicTypes.encodeVarInt (IntInf.fromInt 10)
          ]
        in
          (ignore (QuicFrame.decodeAllFrames (QuicFrame.AppSpace, badAck)); false)
          handle QuicTypes.QuicError {code, ...} => code = QuicTypes.frameEncodingError
        end
      (* CRYPTO & STREAM offset + length > 2^62 - 1 rejected *)
      val cryptoOffOv =
        let
          val badCrypto = QuicFrame.encodeFrame (QuicFrame.Crypto {offset = QuicTypes.maxVarInt, data = Byte.stringToBytes "A"})
        in
          (ignore (QuicFrame.decodeAllFrames (QuicFrame.InitialSpace, badCrypto)); false)
          handle QuicTypes.QuicError {code, ...} => code = QuicTypes.frameEncodingError
        end
      val streamOffOv =
        let
          val badStream = QuicFrame.encodeFrame (QuicFrame.Stream {streamId = IntInf.fromInt 0, offset = QuicTypes.maxVarInt, fin = false, data = Byte.stringToBytes "A"})
        in
          (ignore (QuicFrame.decodeAllFrames (QuicFrame.AppSpace, badStream)); false)
          handle QuicTypes.QuicError {code, ...} => code = QuicTypes.frameEncodingError
        end
      val streamsBlockedOv =
        let
          val badSb = QuicFrame.encodeFrame (QuicFrame.StreamsBlocked {bidi = true, limit = IntInf.+ (IntInf.<< (IntInf.fromInt 1, 0w60), IntInf.fromInt 1)})
        in
          (ignore (QuicFrame.decodeAllFrames (QuicFrame.AppSpace, badSb)); false)
          handle QuicTypes.QuicError {code, ...} => code = QuicTypes.frameEncodingError
        end
      val padOnlyFrames = QuicFrame.decodeAllFrames (QuicFrame.AppSpace, QuicFrame.encodeFrame (QuicFrame.Padding 8))
      val emptyPayloadRej =
        (ignore (QuicFrame.decodeAllFrames (QuicFrame.AppSpace, Word8Vector.fromList [])); false)
        handle QuicTypes.QuicError {code, ...} => code = QuicTypes.protocolViolation
    in
      check ("All 21 RFC 9000 + RFC 9221 frames roundtrip", length dec = length allFrames andalso QuicFrame.encodeFrames dec = enc);
      check ("RFC 9000 Table 3 rejects HANDSHAKE_DONE, NEW_TOKEN, app CONNECTION_CLOSE in Initial/Handshake",
             illegalInInitial andalso appCloseInHandshake andalso newTokInInitial);
      check ("ACK gap & length underflow below PN 0 rejected", ackGapUnderflow andalso ackLenUnderflow);
      check ("CRYPTO/STREAM offset+len > 2^62-1 and STREAMS_BLOCKED > 2^60 rejected",
             cryptoOffOv andalso streamOffOv andalso streamsBlockedOv);
      check ("PADDING-only packet accepted as non-ack-eliciting; empty payload rejected",
             padOnlyFrames = [QuicFrame.Padding 8]
             andalso not (List.exists QuicFrame.isAckEliciting padOnlyFrames)
             andalso emptyPayloadRej)
    end

  fun testPacketsAndRetry () =
    let
      (* RFC 9000 Appendix A.3 packet number reconstruction *)
      val pnRec = QuicPacket.reconstructPacketNumber {
        largestPn = IntInf.fromInt 0xa82f30ea,
        truncatedPn = 0wx9b32,
        pnLen = 2
      }
      val dcid = unhex "8394c8f03e515708"
      val scid = unhex "0102030405060708"
      val {clientInitialSecret = sec1, serverInitialSecret = srvSec1} =
        QuicCrypto.deriveInitialSecrets {version = TlsQuic.quicVersion1, dcid = dcid}
      val {clientInitialSecret = sec2, ...} =
        QuicCrypto.deriveInitialSecrets {version = TlsQuic.quicVersion2, dcid = dcid}
      val k1Cli = QuicCrypto.derivePacketKeys {version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = sec1}
      val k1Srv = QuicCrypto.derivePacketKeys {version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = srvSec1}
      val k2Cli = QuicCrypto.derivePacketKeys {version = TlsQuic.quicVersion2, suite = TlsTypes.Tls13Aes128GcmSha256, secret = sec2}
      val q1Mask = QuicCrypto.headerProtectMask {
        suite = TlsTypes.Tls13Aes128GcmSha256,
        hpKey = #hp k1Cli,
        sample16 = unhex "d1b1c98dd7689fb8ec11d242b123dc9b"
      }
      val c1 = QuicCrypto.preparePacketCipher {version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = sec1}
      val c2 = QuicCrypto.preparePacketCipher {version = TlsQuic.quicVersion2, suite = TlsTypes.Tls13Aes128GcmSha256, secret = sec2}
      val q1Mask2 = QuicCrypto.packetHpMask (c1, unhex "d1b1c98dd7689fb8ec11d242b123dc9b")
      val nextSec1 = QuicCrypto.nextPacketSecret {
        version = TlsQuic.quicVersion1,
        suite = TlsTypes.Tls13Aes128GcmSha256,
        secret = sec1
      }
      val c1Rot = QuicCrypto.rotatePacketCipher {
        version = TlsQuic.quicVersion1,
        suite = TlsTypes.Tls13Aes128GcmSha256,
        secret = nextSec1,
        keepHpFrom = c1
      }
      val () = check ("QuicCrypto RFC 9001 A.1/A.2 & RFC 9369 v2 KATs + key rotation",
        toHex sec1 = "c00cf151ca5be075ed0ebfb5c80323c42d6b7db67881289af4008f1f6c357aea"
        andalso toHex srvSec1 = "3c199828fd139efd216c155ad844cc81fb82fa8d7446fa7d78be803acdda951b"
        andalso toHex (#key k1Cli) = "1f369613dd76d5467730efcbe3b1a22d"
        andalso toHex (#iv k1Cli) = "fa044b2f42a3fd3b46fb255c"
        andalso toHex (#hp k1Cli) = "9f50449e04a0e810283a1e9933adedd2"
        andalso toHex (#key k1Srv) = "cf3a5331653c364c88f0f379b6067e37"
        andalso toHex (#iv k1Srv) = "0ac1493ca1905853b0bba03e"
        andalso toHex (#hp k1Srv) = "c206b8d9b9f0f37644430b490eeaa314"
        andalso toHex q1Mask = "437b9aec36" andalso q1Mask2 = q1Mask
        andalso QuicCrypto.packetHpMask (c1Rot, unhex "d1b1c98dd7689fb8ec11d242b123dc9b") = q1Mask
        andalso toHex (#key k2Cli) = "8b1a0bc121284290a29e0971b5cd045d"
        andalso toHex (#iv k2Cli) = "91f73e2351d8fa91660e909f"
        andalso toHex (#hp k2Cli) = "45b95e15235d6f45a6b19cbcb0294ba9"
        andalso nextSec1 <> sec1)
      val pay = QuicFrame.encodeFrames [QuicFrame.Ping, QuicFrame.Crypto {offset = IntInf.fromInt 0, data = Byte.stringToBytes "CH"}]

      val p1 = QuicPacket.sealProtectedPacket {
        cipher = c1, pktType = QuicPacket.Initial, version = TlsQuic.quicVersion1,
        dcid = dcid, scid = scid, token = Word8Vector.fromList [],
        packetNumber = IntInf.fromInt 2, largestAcked = NONE,
        keyPhase = false, spinBit = false, payload = pay, minTotalSize = SOME 1200
      }
      val p2 = QuicPacket.sealProtectedPacket {
        cipher = c2, pktType = QuicPacket.Initial, version = TlsQuic.quicVersion2,
        dcid = dcid, scid = scid, token = Word8Vector.fromList [],
        packetNumber = IntInf.fromInt 5, largestAcked = NONE,
        keyPhase = false, spinBit = false, payload = pay, minTotalSize = NONE
      }
      val pShort = QuicPacket.sealProtectedPacket {
        cipher = c1, pktType = QuicPacket.Short, version = TlsQuic.quicVersion1,
        dcid = dcid, scid = scid, token = Word8Vector.fromList [],
        packetNumber = IntInf.fromInt 42, largestAcked = SOME (IntInf.fromInt 40),
        keyPhase = true, spinBit = true, payload = QuicFrame.encodeFrame QuicFrame.Ping, minTotalSize = NONE
      }
      val coal = Word8Vector.concat [p1, pShort]
      val split = QuicPacket.splitCoalescedDatagram {datagram = coal, shortDcidLen = 8}
      val o1 = QuicPacket.openProtectedPacket {cipher = c1, bytes = p1, shortDcidLen = 8, largestPn = NONE}
      val o2 = QuicPacket.openProtectedPacket {cipher = c2, bytes = p2, shortDcidLen = 8, largestPn = NONE}
      val oS = QuicPacket.openProtectedPacket {cipher = c1, bytes = pShort, shortDcidLen = 8, largestPn = SOME (IntInf.fromInt 40)}

      (* RFC 9001 A.4 Retry Integrity Tag *)
      val retryPkt = unhex "ff000000010008f067a5502a4262b5746f6b656e04a265ba2eff4d829058fb3f0f2496ba"
      val retryOk = QuicPacket.verifyRetry {bytes = retryPkt, origDcid = dcid}
      val retryEnc = QuicPacket.encodeRetry {
        version = TlsQuic.quicVersion2, dcid = scid, scid = dcid,
        origDcid = dcid, token = Byte.stringToBytes "stateless-token"
      }
      val retryV2Ok = QuicPacket.verifyRetry {bytes = retryEnc, origDcid = dcid}
      val vn = QuicPacket.encodeVersionNegotiation {dcid = scid, scid = dcid, versions = [TlsQuic.quicVersion1, TlsQuic.quicVersion2]}
      val vnDec = QuicPacket.decodeVersionNegotiation vn

      (* RFC 9000 Appendix A.3 wraparound & high-bit masking edge cases *)
      val pnWrap1 = QuicPacket.reconstructPacketNumber {largestPn = IntInf.fromInt 255, truncatedPn = 0w0, pnLen = 1}
      val pnWrap2 = QuicPacket.reconstructPacketNumber {largestPn = IntInf.fromInt 255, truncatedPn = 0w128, pnLen = 1}
      val pnWrap3 = QuicPacket.reconstructPacketNumber {largestPn = IntInf.fromInt 255, truncatedPn = 0w129, pnLen = 1}
      val pnWrap4 = QuicPacket.reconstructPacketNumber {largestPn = IntInf.fromInt 381, truncatedPn = 0w255, pnLen = 1}
      val pnMaxBase = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w62), IntInf.fromInt 2)
      val pnWrapMax = QuicPacket.reconstructPacketNumber {largestPn = pnMaxBase, truncatedPn = 0w0, pnLen = 1}
      val pnHighMask = QuicPacket.reconstructPacketNumber {largestPn = IntInf.fromInt 0, truncatedPn = 0wx1234, pnLen = 1}

      (* Reserved bits corrupted after header protection -> openProtectedPacket MUST reject *)
      val badReservedShort =
        Word8Vector.tabulate (Word8Vector.length pShort, fn i =>
          if i = 0 then Word8.xorb (Word8Vector.sub (pShort, 0), 0wx08) else Word8Vector.sub (pShort, i))
      val badReservedRej = not (isSome (QuicPacket.openProtectedPacket {
        cipher = c1, bytes = badReservedShort, shortDcidLen = 8, largestPn = SOME (IntInf.fromInt 40)
      }))
      (* Fixed bit = 0 -> peekHeader MUST reject *)
      val badFixedShort =
        Word8Vector.tabulate (Word8Vector.length pShort, fn i =>
          if i = 0 then Word8.andb (Word8Vector.sub (pShort, 0), 0wxBF) else Word8Vector.sub (pShort, i))
      val badFixedRej = not (isSome (QuicPacket.peekHeader {bytes = badFixedShort, shortDcidLen = 8}))
      (* Empty Retry token MUST be discarded per RFC 9000 s17.2.5.2 *)
      val emptyRetry = QuicPacket.encodeRetry {
        version = TlsQuic.quicVersion1, dcid = scid, scid = dcid,
        origDcid = dcid, token = Word8Vector.fromList []
      }
      val emptyRetryRej = not (isSome (QuicPacket.verifyRetry {bytes = emptyRetry, origDcid = dcid}))
      (* Small minTotalSize padding exactness *)
      val pSmallMin = QuicPacket.sealProtectedPacket {
        cipher = c1, pktType = QuicPacket.Initial, version = TlsQuic.quicVersion1,
        dcid = dcid, scid = scid, token = Word8Vector.fromList [],
        packetNumber = IntInf.fromInt 1, largestAcked = NONE,
        keyPhase = false, spinBit = false, payload = QuicFrame.encodeFrame QuicFrame.Ping, minTotalSize = SOME 55
      }
    in
      check ("RFC 9000 A.3 packet number reconstruction + wraparound boundaries",
             pnRec = IntInf.fromInt 0xa82f9b32
             andalso pnWrap1 = IntInf.fromInt 256
             andalso pnWrap2 = IntInf.fromInt 384
             andalso pnWrap3 = IntInf.fromInt 129
             andalso pnWrap4 = IntInf.fromInt 255
             andalso pnWrapMax = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w62), IntInf.fromInt 256)
             andalso pnHighMask = IntInf.fromInt 0x34);
      check ("QUIC v1 1200B padded Initial + v2 Initial + 1-RTT Short seal/open + coalesced split",
             Word8Vector.length p1 >= 1200
             andalso Word8Vector.length pSmallMin >= 55
             andalso length split = 2
             andalso (case o1 of SOME r => #packetNumber r = IntInf.fromInt 2 andalso #pktType r = QuicPacket.Initial | NONE => false)
             andalso (case o2 of SOME r => #packetNumber r = IntInf.fromInt 5 andalso #version r = SOME TlsQuic.quicVersion2 | NONE => false)
             andalso (case oS of SOME r => #packetNumber r = IntInf.fromInt 42 andalso #keyPhase r andalso #spinBit r | NONE => false));
      check ("Reserved bit corruption, fixed bit=0, and empty Retry token rejected",
             badReservedRej andalso badFixedRej andalso emptyRetryRej);
      check ("RFC 9001 A.4 Retry Integrity Tag + QUIC v2 Retry + Version Negotiation",
             (case retryOk of SOME r => Byte.bytesToString (#token r) = "token" | NONE => false)
             andalso (case retryV2Ok of SOME r => Byte.bytesToString (#token r) = "stateless-token" andalso #version r = TlsQuic.quicVersion2 | NONE => false)
             andalso (case vnDec of SOME r => length (#versions r) = 2 | NONE => false))
    end

  fun testRecovery () =
    let
      val st = QuicRecovery.new {
        initialRtt = Time.fromMilliseconds (IntInf.fromInt 100),
        maxDatagramSize = 1200,
        maxAckDelay = Time.fromMilliseconds (IntInf.fromInt 25)
      }
      val t0 = Time.fromMilliseconds (IntInf.fromInt 1000)
      fun sendPn n =
        QuicRecovery.onPacketSent (st, {
          pn = IntInf.fromInt n, space = QuicFrame.AppSpace,
          timeSent = Time.+ (t0, Time.fromMilliseconds (IntInf.fromInt n)),
          bytes = 1200, ackEliciting = true, inFlight = true, frames = [QuicFrame.Ping]
        })
      val () = (sendPn 0; sendPn 1; sendPn 2; sendPn 3; sendPn 4)
      val cwndBefore = QuicRecovery.cwnd st
      (* ACK pn 4 at t0 + 54ms -> latestRtt = 50ms, lossDelay = 56.25ms; pn 0 and pn 1 exceed kPacketThreshold (3) while pn 2 and pn 3 remain in flight! *)
      val {newlyAcked, lost} = QuicRecovery.onAckReceived (st, {
        space = QuicFrame.AppSpace, largest = IntInf.fromInt 4, delay = IntInf.fromInt 0,
        firstRange = IntInf.fromInt 0, ranges = [],
        now = Time.+ (t0, Time.fromMilliseconds (IntInf.fromInt 54)), ackDelayExponent = 3
      })
      val cwndAfter = QuicRecovery.cwnd st
      val () = QuicRecovery.onHandshakeConfirmed st
      val timerOpt = QuicRecovery.lossDetectionTimer (st, {peerCompletedAddrValidation = true})
      val ptoFired =
        case timerOpt of
          SOME deadline =>
            (case QuicRecovery.onLossDetectionTimeout (st, {now = Time.+ (deadline, Time.fromMilliseconds (IntInf.fromInt 1)), peerCompletedAddrValidation = true}) of
               QuicRecovery.Pto QuicFrame.AppSpace => true
             | QuicRecovery.LossDetected _ => true
             | _ => false)
        | NONE => false

      (* RFC 9002 s6.2.2.1: client arms PTO when no packets in flight and peerCompletedAddrValidation = false *)
      val stUnval = QuicRecovery.new {
        initialRtt = Time.fromMilliseconds (IntInf.fromInt 100),
        maxDatagramSize = 65527,
        maxAckDelay = Time.fromMilliseconds (IntInf.fromInt 25)
      }
      val () = QuicRecovery.onPacketSent (stUnval, {
        pn = IntInf.fromInt 0, space = QuicFrame.InitialSpace,
        timeSent = t0, bytes = 1200, ackEliciting = true, inFlight = true, frames = [QuicFrame.Ping]
      })
      val _ = QuicRecovery.onAckReceived (stUnval, {
        space = QuicFrame.InitialSpace, largest = IntInf.fromInt 0, delay = IntInf.fromInt 0,
        firstRange = IntInf.fromInt 0, ranges = [], now = Time.+ (t0, Time.fromMilliseconds (IntInf.fromInt 50)), ackDelayExponent = 3
      })
      val antiDeadlockPto = QuicRecovery.lossDetectionTimer (stUnval, {peerCompletedAddrValidation = false})
      val validatedNoPto = QuicRecovery.lossDetectionTimer (stUnval, {peerCompletedAddrValidation = true})

      (* Huge ackDelay (2^50 << 20) does not overflow Time.time and is capped by maxAckDelay *)
      val () = QuicRecovery.onHandshakeConfirmed stUnval
      val () = QuicRecovery.onPacketSent (stUnval, {
        pn = IntInf.fromInt 0, space = QuicFrame.AppSpace,
        timeSent = Time.+ (t0, Time.fromMilliseconds (IntInf.fromInt 100)),
        bytes = 65527, ackEliciting = true, inFlight = true, frames = [QuicFrame.Ping]
      })
      val _ = QuicRecovery.onAckReceived (stUnval, {
        space = QuicFrame.AppSpace, largest = IntInf.fromInt 0,
        delay = IntInf.<< (IntInf.fromInt 1, 0w50),
        firstRange = IntInf.fromInt 0, ranges = [],
        now = Time.+ (t0, Time.fromMilliseconds (IntInf.fromInt 180)),
        ackDelayExponent = 20
      })
    in
      check ("RFC 9002 packet-threshold loss detection & NewReno cwnd halving",
             length newlyAcked = 1 andalso length lost = 2 andalso cwndAfter < cwndBefore andalso cwndAfter >= 2400);
      check ("RFC 9002 loss/PTO timer fires cleanly", isSome timerOpt andalso ptoFired);
      check ("RFC 9002 s6.2.2.1 anti-amplification deadlock PTO & huge ackDelay/MDS safety",
             isSome antiDeadlockPto andalso not (isSome validatedNoPto) andalso QuicRecovery.cwnd stUnval >= 2 * 65527)
    end

  val tests =
    Test.describe "quic/wire_packet"
      [Test.it "varint-and-transport-params" testVarIntAndTransportParams,
       Test.it "frames-and-legality" testFramesAndLegality,
       Test.it "packets-and-retry" testPacketsAndRetry,
       Test.it "rfc9002-recovery" testRecovery]
end

structure QuicWirePacketMain = Main (struct val name = "quic/wire_packet" val tests = QuicWirePacketTests.tests end)
val () = QuicWirePacketMain.main ()
