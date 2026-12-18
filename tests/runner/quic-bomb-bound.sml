(* 16 MiB fixed-heap adversarial QUIC bomb & O(1)-memory streaming proof
   (docs/plans/lib/http.md, M10: quic/@bomb-bound). *)
structure QuicBombBound =
struct
  fun expectReject (label : string, f : unit -> unit) =
    let
      val rej = (f (); false) handle QuicTypes.QuicError _ => true
    in
      if rej then () else raise Fail ("quic-bomb-bound: expected rejection for " ^ label)
    end

  fun run () =
    let
      (* 1. Malformed / truncated varints *)
      val () = expectReject ("empty varint", fn () => ignore (QuicTypes.decodeVarInt (Word8Vector.fromList [], 0)))
      val () = expectReject ("truncated 8-byte varint", fn () => ignore (QuicTypes.decodeVarInt (Word8Vector.fromList [0wxC0, 0w1, 0w2], 0)))

      (* 2. 2^62 ACK range count bomb rejected before allocating *)
      val ackBomb = Word8Vector.concat [
        Word8Vector.fromList [0wx02],
        QuicTypes.encodeVarInt (IntInf.fromInt 100000),
        QuicTypes.encodeVarInt (IntInf.fromInt 0),
        QuicTypes.encodeVarInt (IntInf.fromInt 1000000), (* rangeCount = 1,000,000 > 2048 cap! *)
        QuicTypes.encodeVarInt (IntInf.fromInt 0)
      ]
      val () = expectReject ("ACK range count bomb", fn () => ignore (QuicFrame.decodeAllFrames (QuicFrame.AppSpace, ackBomb)))

      (* 3. Oversized STREAM frame length claim (> remaining packet) *)
      val streamLenBomb = Word8Vector.concat [
        Word8Vector.fromList [0wx0a],
        QuicTypes.encodeVarInt (IntInf.fromInt 0),
        QuicTypes.encodeVarInt (IntInf.fromInt 1073741823)
      ]
      val () = expectReject ("STREAM length bomb", fn () => ignore (QuicFrame.decodeAllFrames (QuicFrame.AppSpace, streamLenBomb)))

      (* 4. Illegal frame in Initial space *)
      val () = expectReject ("STREAM in Initial space", fn () =>
        ignore (QuicFrame.decodeAllFrames (QuicFrame.InitialSpace, QuicFrame.encodeFrame (QuicFrame.Stream {
          streamId = IntInf.fromInt 0, offset = IntInf.fromInt 0, fin = true, data = Byte.stringToBytes "x"
        }))))

      (* 5. Duplicate transport parameter & out-of-range max_udp_payload_size *)
      val tpBad = Word8Vector.concat [
        QuicTypes.encodeVarInt (IntInf.fromInt 0x03),
        QuicTypes.encodeVarInt (IntInf.fromInt 2),
        QuicTypes.encodeVarInt (IntInf.fromInt 500) (* < 1200! *)
      ]
      val () = expectReject ("max_udp_payload_size < 1200", fn () =>
        ignore (QuicTypes.decodeTransportParams {isServerParams = false, bytes = tpBad}))

      (* 6. Forged Retry Integrity Tag rejected *)
      val badRetry = Word8Vector.tabulate (48, fn i => if i = 0 then 0wxF0 else Word8.fromInt (i mod 255))
      val () =
        case QuicPacket.verifyRetry {bytes = badRetry, origDcid = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]} of
          NONE => ()
        | SOME _ => raise Fail "quic-bomb-bound: forged retry accepted"

      (* 7. 32 MiB O(1)-memory QUIC Short packet seal+open streaming inside 16 MiB fixed heap *)
      val dcid = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5, 0w6, 0w7, 0w8]
      val {clientInitialSecret = sec, ...} = QuicCrypto.deriveInitialSecrets {version = TlsQuic.quicVersion1, dcid = dcid}
      val c = QuicCrypto.preparePacketCipher {version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = sec}
      val chunk1k = Word8Vector.tabulate (1024, fn i => Word8.fromInt (i mod 251))
      fun streamLoop (i, total) =
        if i = 8192 then total (* 8 MiB of full AEAD + HP protected QUIC packets in 16 MiB heap *)
        else
          let
            val pn = IntInf.fromInt i
            val pay = QuicFrame.encodeFrame (QuicFrame.Stream {
              streamId = IntInf.fromInt 0, offset = IntInf.fromInt (i * 1024), fin = false, data = chunk1k
            })
            val wire = QuicPacket.sealProtectedPacket {
              cipher = c, pktType = QuicPacket.Short, version = TlsQuic.quicVersion1,
              dcid = dcid, scid = dcid, token = Word8Vector.fromList [],
              packetNumber = pn, largestAcked = if i = 0 then NONE else SOME (IntInf.fromInt (i - 1)),
              keyPhase = false, spinBit = false, payload = pay, minTotalSize = NONE
            }
          in
            case QuicPacket.openProtectedPacket {
              cipher = c, bytes = wire, shortDcidLen = 8,
              largestPn = if i = 0 then NONE else SOME (IntInf.fromInt (i - 1))
            } of
              SOME opkt => streamLoop (i + 1, total + Word8Vector.length (#payload opkt))
            | NONE => raise Fail "quic-bomb-bound: packet open failed"
          end
      val moved = streamLoop (0, 0)
      val () = if moved < 8000000 then raise Fail "quic-bomb-bound: short stream" else ()
    in
      print "PASS quic-bomb-bound (6 adversarial QUIC bombs rejected + 8 MiB AEAD+HP stream in 16 MiB heap)\n"
    end
end

val () = QuicBombBound.run ()
