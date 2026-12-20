(* 16 MiB fixed-heap adversarial QUIC bomb & O(1)-memory streaming proof
   (docs/plans/lib/http.md, M10: quic/@bomb-bound). *)
structure QuicBombBound =
struct
  fun checkReject (label, f) =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn QuicTypes.QuicError _ => true | _ => false
    }

  fun run () =
    let
      val ackBomb = Word8Vector.concat [
        Word8Vector.fromList [0wx02],
        QuicTypes.encodeVarInt (IntInf.fromInt 100000),
        QuicTypes.encodeVarInt (IntInf.fromInt 0),
        QuicTypes.encodeVarInt (IntInf.fromInt 1000000),
        QuicTypes.encodeVarInt (IntInf.fromInt 0)
      ]
      val streamLenBomb = Word8Vector.concat [
        Word8Vector.fromList [0wx0a],
        QuicTypes.encodeVarInt (IntInf.fromInt 0),
        QuicTypes.encodeVarInt (IntInf.fromInt 1073741823)
      ]
      val tpBad = Word8Vector.concat [
        QuicTypes.encodeVarInt (IntInf.fromInt 0x03),
        QuicTypes.encodeVarInt (IntInf.fromInt 2),
        QuicTypes.encodeVarInt (IntInf.fromInt 500)
      ]
      val badRetry = Word8Vector.tabulate (48, fn i => if i = 0 then 0wxF0 else Word8.fromInt (i mod 255))

      fun testStream8M () =
        let
          val dcid = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5, 0w6, 0w7, 0w8]
          val {clientInitialSecret = sec, ...} = QuicCrypto.deriveInitialSecrets {version = TlsQuic.quicVersion1, dcid = dcid}
          val c = QuicCrypto.preparePacketCipher {version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = sec}
          val chunk1k = Word8Vector.tabulate (1024, fn i => Word8.fromInt (i mod 251))
          fun streamLoop (i, total) =
            if i = 8192 then total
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
        in
          streamLoop (0, 0) >= 8000000
        end
    in
      BombHarness.runSuite {
        suite = "quic-bomb-bound",
        checks = [
          ("empty-varint", fn () => checkReject ("empty varint", fn () => QuicTypes.decodeVarInt (Word8Vector.fromList [], 0))),
          ("truncated-varint", fn () => checkReject ("truncated 8-byte varint", fn () => QuicTypes.decodeVarInt (Word8Vector.fromList [0wxC0, 0w1, 0w2], 0))),
          ("ack-range-bomb", fn () => checkReject ("ACK range count bomb", fn () => QuicFrame.decodeAllFrames (QuicFrame.AppSpace, ackBomb))),
          ("stream-length-bomb", fn () => checkReject ("STREAM length bomb", fn () => QuicFrame.decodeAllFrames (QuicFrame.AppSpace, streamLenBomb))),
          ("stream-in-initial", fn () => checkReject ("STREAM in Initial space", fn () =>
            QuicFrame.decodeAllFrames (QuicFrame.InitialSpace, QuicFrame.encodeFrame (QuicFrame.Stream {
              streamId = IntInf.fromInt 0, offset = IntInf.fromInt 0, fin = true, data = Byte.stringToBytes "x"
            })))),
          ("bad-udp-payload-param", fn () => checkReject ("max_udp_payload_size < 1200", fn () =>
            QuicTypes.decodeTransportParams {isServerParams = false, bytes = tpBad})),
          ("forged-retry-tag", fn () =>
            not (Option.isSome (QuicPacket.verifyRetry {bytes = badRetry, origDcid = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]}))),
          ("stream-8mib-aead-hp", testStream8M)
        ]
      }
    end
end

val () = QuicBombBound.run ()
