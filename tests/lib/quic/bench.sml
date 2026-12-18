(* libraries: test/unit binary collections unicode digest calendar pretty crypto pki net/addr net tls quic *)
(* Deterministic micro-benchmark for lib/quic packet protection & frame codecs
   (docs/plans/lib/http.md, M10). *)
structure QuicBench =
struct
  val check = Expect.that

  fun benchPackets () =
    let
      val dcid = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5, 0w6, 0w7, 0w8]
      val {clientInitialSecret = sec, ...} = QuicCrypto.deriveInitialSecrets {version = TlsQuic.quicVersion1, dcid = dcid}
      val c = QuicCrypto.preparePacketCipher {version = TlsQuic.quicVersion1, suite = TlsTypes.Tls13Aes128GcmSha256, secret = sec}
      val payload = QuicFrame.encodeFrame (QuicFrame.Stream {
        streamId = IntInf.fromInt 0, offset = IntInf.fromInt 0, fin = false,
        data = Word8Vector.tabulate (1024, fn i => Word8.fromInt (i mod 251))
      })
      val nPkts = 128
      val ok = ref true
      fun lp i =
        if i = nPkts then ()
        else
          let
            val pn = IntInf.fromInt i
            val w = QuicPacket.sealProtectedPacket {
              cipher = c, pktType = QuicPacket.Short, version = TlsQuic.quicVersion1,
              dcid = dcid, scid = dcid, token = Word8Vector.fromList [],
              packetNumber = pn, largestAcked = if i = 0 then NONE else SOME (IntInf.fromInt (i - 1)),
              keyPhase = false, spinBit = false, payload = payload, minTotalSize = NONE
            }
          in
            (case QuicPacket.openProtectedPacket {
               cipher = c, bytes = w, shortDcidLen = 8,
               largestPn = if i = 0 then NONE else SOME (IntInf.fromInt (i - 1))
             } of
               SOME opkt => if #packetNumber opkt <> pn then ok := false else ()
             | NONE => ok := false);
            lp (i + 1)
          end
      val () = lp 0
    in
      check ("QUIC 128 x 1 KiB Short packet seal+open benchmark", !ok)
    end

  val tests = Test.describe "quic/bench" [Test.it "short-packet-128kb" benchPackets]
end

structure QuicBenchMain = Main (struct val name = "quic/bench" val tests = QuicBench.tests end)
val () = QuicBenchMain.main ()
