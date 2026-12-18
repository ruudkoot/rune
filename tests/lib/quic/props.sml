(* libraries: test/unit test/property binary collections unicode digest calendar pretty crypto pki net/addr net tls quic *)
(* QuickCheck property tests for lib/quic: varint roundtrip, packet number
   reconstruction, frame roundtrip, and packet seal/open (docs/plans/lib/http.md, M10). *)
structure QuicPropsTests =
struct
  val cfg = {
    tests = 40, maxSize = 32, maxDiscards = 100, maxShrinks = 10,
    seed = SOME (0w20261215 : Word64.word), exhaustiveBelow = 0, smallScope = 10
  }

  val arbNonNeg = Arb.intRange (0, 2000000000)

  val arbSmallBytes : Word8Vector.vector Arb.arb = {
    gen = Gen.map (fn xs => Word8Vector.fromList (List.map Word8.fromInt xs))
            (Gen.listOf (Gen.intRange (0, 64)) (Gen.intRange (0, 255))),
    co = Co.string o Byte.bytesToString,
    show = fn v => "bytes(" ^ Int.toString (Word8Vector.length v) ^ ")",
    eq = SOME (op=)
  }

  fun propVarInt () =
    Expect.that ("varint roundtrip + exact length",
      Check.passed (Check.check cfg "quic-varint" (Prop.forAll arbNonNeg (fn n =>
        let
          val ni = IntInf.fromInt n
          val enc = QuicTypes.encodeVarInt ni
          val (dec, nxt) = QuicTypes.decodeVarInt (enc, 0)
        in Prop.holds (dec = ni andalso nxt = Word8Vector.length enc andalso nxt = QuicTypes.varIntSize ni) end))))

  fun propPacketNumber () =
    Expect.that ("packet number encode/reconstruct roundtrip",
      Check.passed (Check.check cfg "quic-pn" (Prop.forAll arbNonNeg (fn base =>
        let
          val largest = IntInf.fromInt base
          val pn = IntInf.+ (largest, IntInf.fromInt ((base mod 50000) + 1))
          val (trunc, pnLen) = QuicPacket.encodePacketNumber {pn = pn, largestAcked = SOME largest}
          val recov = QuicPacket.reconstructPacketNumber {largestPn = largest, truncatedPn = trunc, pnLen = pnLen}
        in Prop.holds (recov = pn) end))))

  fun propStreamFrame () =
    Expect.that ("STREAM frame encode/decode roundtrip",
      Check.passed (Check.check cfg "quic-stream-frame" (Prop.forAll arbSmallBytes (fn data =>
        let
          val f = QuicFrame.Stream {streamId = IntInf.fromInt 4, offset = IntInf.fromInt 123, fin = true, data = data}
          val enc = QuicFrame.encodeFrame f
          val dec = QuicFrame.decodeAllFrames (QuicFrame.AppSpace, enc)
        in Prop.holds (dec = [f]) end))))

  fun propPacketSealOpen () =
    let
      val dcid = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5, 0w6, 0w7, 0w8]
      val {clientInitialSecret = sec, ...} = QuicCrypto.deriveInitialSecrets {version = TlsQuic.quicVersion1, dcid = dcid}
      val c = QuicCrypto.preparePacketCipher {version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = sec}
    in
      Expect.that ("1-RTT Short packet seal/open roundtrip",
        Check.passed (Check.check cfg "quic-short-pkt" (Prop.forAll arbSmallBytes (fn data =>
          let
            val pay = QuicFrame.encodeFrame (QuicFrame.Datagram data)
            val wire = QuicPacket.sealProtectedPacket {
              cipher = c, pktType = QuicPacket.Short, version = TlsQuic.quicVersion1,
              dcid = dcid, scid = dcid, token = Word8Vector.fromList [],
              packetNumber = IntInf.fromInt 17, largestAcked = SOME (IntInf.fromInt 10),
              keyPhase = false, spinBit = true, payload = pay, minTotalSize = NONE
            }
          in
            Prop.holds (
              case QuicPacket.openProtectedPacket {cipher = c, bytes = wire, shortDcidLen = 8, largestPn = SOME (IntInf.fromInt 10)} of
                SOME opkt =>
                  #packetNumber opkt = IntInf.fromInt 17
                  andalso List.filter (fn QuicFrame.Padding _ => false | _ => true)
                            (QuicFrame.decodeAllFrames (QuicFrame.AppSpace, #payload opkt)) = [QuicFrame.Datagram data]
              | NONE => false)
          end))))
    end

  val tests =
    Test.describe "quic/props"
      [Test.it "varint-roundtrip" propVarInt,
       Test.it "pn-reconstruct" propPacketNumber,
       Test.it "stream-frame-roundtrip" propStreamFrame,
       Test.it "packet-seal-open-roundtrip" propPacketSealOpen]
end

structure QuicPropsMain = Main (struct val name = "quic/props" val tests = QuicPropsTests.tests end)
val () = QuicPropsMain.main ()
