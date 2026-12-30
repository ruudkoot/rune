(* libraries: test/unit binary ogg *)
(* Unit tests for lib/ogg: RFC 3533 Ogg pages, Ogg CRC-32, multi-page packet
   segmentation & reassembly, capture resynchronization, and shared Vorbis
   Comment codec (docs/plans/lib/flac.md, M1 & M7). *)
structure OggSuiteTests =
struct
  val check = Expect.that

  fun testPagesPacketsAndCrc () =
    let
      val small = Byte.stringToBytes "hello ogg"
      val large = Word8Vector.tabulate (1200, fn i => Word8.fromInt ((i * 31 + 7) mod 256))
      val raw = Ogg.encodePackets {
        serial = 0wxCAFEBABE,
        packets = [(IntInf.fromInt 0, small), (IntInf.fromInt 4096, large)]
      }
      val pages = Ogg.decodePages Ogg.defaultLimits raw
      val pkts = Ogg.decodePackets Ogg.defaultLimits raw

      (* Flip one bit -> CRC-32 verification MUST reject *)
      val arr = Word8Array.tabulate (Word8Vector.length raw, fn i => Word8Vector.sub (raw, i))
      val () = Word8Array.update (arr, Word8Vector.length raw - 1, Word8.xorb (Word8Array.sub (arr, Word8Vector.length raw - 1), 0w1))
      val crcFails =
        (ignore (Ogg.decodePages Ogg.defaultLimits (Word8Array.vector arr)); false)
        handle Ogg.OggError {code = Ogg.BadCrc, ...} => true | _ => false
    in
      check ("Ogg multi-segment packet encode/decode preserves serial, granulePos, BOS/EOS, and payload",
             Ogg.isOgg raw andalso length pages = 2 andalso length pkts = 2
             andalso #bos (List.nth (pkts, 0))
             andalso #eos (List.nth (pkts, 1))
             andalso #serial (List.nth (pkts, 1)) = 0wxCAFEBABE
             andalso #granulePos (List.nth (pkts, 1)) = IntInf.fromInt 4096
             andalso #data (List.nth (pkts, 0)) = small
             andalso #data (List.nth (pkts, 1)) = large);
      check ("Ogg CRC-32 catches single-bit corruption", crcFails)
    end

  fun testGoldenRfc3533Vectors () =
    let
      (* Python-verified RFC 3533 page: BOS, granulePos = -1 (0xFFFFFFFFFFFFFFFF),
         serial = 0x01020304, seq = 0, single 0-byte packet (lacing [0]), CRC = 0x03BBD4F2 *)
      val emptyPage = Ogg.encodePage {
        continued = false, bos = true, eos = false,
        granulePos = IntInf.fromInt ~1,
        serial = 0wx01020304,
        pageSeq = 0w0,
        segments = [Word8Vector.fromList []]
      }
      val expectedEmptyPage = Word8Vector.fromList [
        0wx4F, 0wx67, 0wx67, 0wx53, 0wx00, 0wx02,
        0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wxFF,
        0wx04, 0wx03, 0wx02, 0wx01,
        0wx00, 0wx00, 0wx00, 0wx00,
        0wxF2, 0wxD4, 0wxBB, 0wx03,
        0wx01, 0wx00
      ]
      val decodedEmptyPages = Ogg.decodePages Ogg.defaultLimits emptyPage
      val decodedEmptyPkts = Ogg.decodePackets Ogg.defaultLimits emptyPage

      (* Python-verified 255-byte packet page: BOS|EOS (0x06), granulePos = 48000,
         serial = 0x11223344, seq = 1, lacing [255, 0], CRC = 0x5F085576 *)
      val payload255 = Word8Vector.tabulate (255, fn i => Word8.fromInt i)
      val page255 = Ogg.encodePage {
        continued = false, bos = true, eos = true,
        granulePos = IntInf.fromInt 48000,
        serial = 0wx11223344,
        pageSeq = 0w1,
        segments = [payload255, Word8Vector.fromList []]
      }
      val crc255 = Binary.getU32LE (page255, 22)
      val pkts255 = Ogg.decodePackets Ogg.defaultLimits page255

      (* Exact multiple of 255*255 = 65025 bytes spans 2 pages with terminating 0-byte lacing on page 2 *)
      val exact65025 = Word8Vector.tabulate (65025, fn i => Word8.fromInt ((i * 13 + 5) mod 256))
      val raw65025 = Ogg.encodePackets {
        serial = 0wxABCDEF01,
        packets = [(IntInf.fromInt 999999, exact65025)]
      }
      val pages65025 = Ogg.decodePages Ogg.defaultLimits raw65025
      val pkts65025 = Ogg.decodePackets Ogg.defaultLimits raw65025
    in
      check ("RFC 3533 golden empty-packet page with granulePos = -1 matches byte-for-byte",
             emptyPage = expectedEmptyPage
             andalso length decodedEmptyPages = 1
             andalso #granulePos (hd decodedEmptyPages) = IntInf.fromInt ~1
             andalso length decodedEmptyPkts = 1
             andalso Word8Vector.length (#data (hd decodedEmptyPkts)) = 0
             andalso #granulePos (hd decodedEmptyPkts) = IntInf.fromInt ~1);
      check ("RFC 3533 golden 255-byte packet lacing [255, 0] and CRC = 0x5F085576",
             crc255 = 0wx5F085576
             andalso length pkts255 = 1
             andalso #data (hd pkts255) = payload255);
      check ("65025-byte (255*255) packet spans two pages with BOS/EOS and granulePos=-1 on page 0",
             length pages65025 = 2
             andalso #bos (List.nth (pages65025, 0))
             andalso not (#eos (List.nth (pages65025, 0)))
             andalso #granulePos (List.nth (pages65025, 0)) = IntInf.fromInt ~1
             andalso #continued (List.nth (pages65025, 1))
             andalso #eos (List.nth (pages65025, 1))
             andalso #granulePos (List.nth (pages65025, 1)) = IntInf.fromInt 999999
             andalso length pkts65025 = 1
             andalso #bos (hd pkts65025)
             andalso #eos (hd pkts65025)
             andalso #granulePos (hd pkts65025) = IntInf.fromInt 999999
             andalso #data (hd pkts65025) = exact65025)
    end

  fun testMultiPacketGranuleAndContinuations () =
    let
      (* Multi-packet page: only the LAST completed packet gets the page granulePos; earlier get ~1 *)
      val s1 = Byte.stringToBytes "pkt1"
      val s2 = Byte.stringToBytes "pkt2"
      val s3 = Byte.stringToBytes "pkt3"
      val multiPg = Ogg.encodePage {
        continued = false, bos = true, eos = true,
        granulePos = IntInf.fromInt 12345,
        serial = 0wx42, pageSeq = 0w0,
        segments = [s1, s2, s3]
      }
      val multiPkts = Ogg.decodePackets Ogg.defaultLimits multiPg

      (* Orphaned continued=true page at stream start MUST be skipped, preserving following packet *)
      val orphanPg = Ogg.encodePage {
        continued = true, bos = false, eos = false,
        granulePos = IntInf.fromInt 500,
        serial = 0wx99, pageSeq = 0w5,
        segments = [Byte.stringToBytes "orphan-tail", Byte.stringToBytes "good-pkt"]
      }
      val orphanPkts = Ogg.decodePackets Ogg.defaultLimits orphanPg

      (* Dropped intermediate page (pageSeq gap 0 -> 2) MUST NOT splice page 0 head with page 2 tail *)
      val seg255 = Word8Vector.tabulate (255, fn i => Word8.fromInt (i mod 251))
      val gapP0 = Ogg.encodePage {
        continued = false, bos = true, eos = false,
        granulePos = IntInf.fromInt ~1,
        serial = 0wx77, pageSeq = 0w0,
        segments = [seg255]
      }
      val gapP2 = Ogg.encodePage {
        continued = true, bos = false, eos = true,
        granulePos = IntInf.fromInt 900,
        serial = 0wx77, pageSeq = 0w2,
        segments = [Byte.stringToBytes "dropped-tail", Byte.stringToBytes "recovered"]
      }
      val gapPkts = Ogg.decodePackets Ogg.defaultLimits (Word8Vector.concat [gapP0, gapP2])
    in
      check ("Multi-packet page assigns granulePos=-1 to earlier packets and page granulePos to last",
             length multiPkts = 3
             andalso #granulePos (List.nth (multiPkts, 0)) = IntInf.fromInt ~1
             andalso #granulePos (List.nth (multiPkts, 1)) = IntInf.fromInt ~1
             andalso #granulePos (List.nth (multiPkts, 2)) = IntInf.fromInt 12345
             andalso #bos (List.nth (multiPkts, 0))
             andalso not (#bos (List.nth (multiPkts, 1)))
             andalso not (#eos (List.nth (multiPkts, 0)))
             andalso #eos (List.nth (multiPkts, 2)));
      check ("Orphaned continued=true fragment is skipped while subsequent packet is emitted",
             length orphanPkts = 1
             andalso Byte.bytesToString (#data (hd orphanPkts)) = "good-pkt"
             andalso #granulePos (hd orphanPkts) = IntInf.fromInt 500);
      check ("Dropped intermediate page (pageSeq gap) discards broken continuation instead of splicing",
             length gapPkts = 1
             andalso Byte.bytesToString (#data (hd gapPkts)) = "recovered")
    end

  fun testSyncRecoveryAndLimits () =
    let
      val p1 = Ogg.encodePage {
        continued = false, bos = true, eos = false,
        granulePos = IntInf.fromInt 10, serial = 0wx55, pageSeq = 0w0,
        segments = [Byte.stringToBytes "first"]
      }
      val p2 = Ogg.encodePage {
        continued = false, bos = false, eos = true,
        granulePos = IntInf.fromInt 20, serial = 0wx55, pageSeq = 0w1,
        segments = [Byte.stringToBytes "second"]
      }
      (* Embed leading junk and a fake "OggS\000" header with bad CRC between p1 and p2 *)
      val junk = Byte.stringToBytes "garbage-prefix-OggS\000short"
      val fakeMid = Word8Vector.tabulate (Word8Vector.length p1, fn i =>
        if i = Word8Vector.length p1 - 1 then Word8.xorb (Word8Vector.sub (p1, i), 0wxFF)
        else Word8Vector.sub (p1, i))
      val corruptedStream = Word8Vector.concat [junk, p1, fakeMid, Byte.stringToBytes "OggS\000", p2]
      val syncedPages = Ogg.syncPages Ogg.defaultLimits corruptedStream
      val syncedPkts = Ogg.syncPackets Ogg.defaultLimits corruptedStream

      (* Truncation and limit checks *)
      val truncHdr =
        (ignore (Ogg.decodePages Ogg.defaultLimits (Byte.stringToBytes "OggS\000\000")); false)
        handle Ogg.OggError {code = Ogg.TruncatedData, ...} => true | _ => false
      val truncBody =
        (ignore (Ogg.decodePages Ogg.defaultLimits (Word8VectorSlice.vector (Word8VectorSlice.slice (p1, 0, SOME (Word8Vector.length p1 - 1))))); false)
        handle Ogg.OggError {code = Ogg.TruncatedData, ...} => true | _ => false
      val badVer =
        let
          val arr = Word8Array.tabulate (Word8Vector.length p1, fn i => Word8Vector.sub (p1, i))
          val () = Word8Array.update (arr, 4, 0w1)
        in
          (ignore (Ogg.decodePages Ogg.defaultLimits (Word8Array.vector arr)); false)
          handle Ogg.OggError {code = Ogg.InvalidCapture, ...} => true | _ => false
        end
      val maxPagesHit =
        (ignore (Ogg.decodePages {verifyCrc = true, maxPages = 1, maxPacketBytes = 1024} (Word8Vector.concat [p1, p2])); false)
        handle Ogg.OggError {code = Ogg.LimitExceeded, ...} => true | _ => false
      val maxPktHit =
        (ignore (Ogg.decodePackets {verifyCrc = true, maxPages = 10, maxPacketBytes = 4} p1); false)
        handle Ogg.OggError {code = Ogg.LimitExceeded, ...} => true | _ => false
      val segTooBig =
        (ignore (Ogg.encodePage {
          continued = false, bos = true, eos = true,
          granulePos = IntInf.fromInt 0, serial = 0w1, pageSeq = 0w0,
          segments = [Word8Vector.tabulate (256, fn _ => 0w0)]
        }); false)
        handle Ogg.OggError {code = Ogg.LimitExceeded, ...} => true | _ => false
      val tooManySegs =
        (ignore (Ogg.encodePage {
          continued = false, bos = true, eos = true,
          granulePos = IntInf.fromInt 0, serial = 0w1, pageSeq = 0w0,
          segments = List.tabulate (256, fn _ => Word8Vector.fromList [])
        }); false)
        handle Ogg.OggError {code = Ogg.LimitExceeded, ...} => true | _ => false
    in
      check ("syncPages and syncPackets resynchronize past junk and fake/corrupted OggS pages",
             length syncedPages = 2
             andalso length syncedPkts = 2
             andalso Byte.bytesToString (#data (List.nth (syncedPkts, 0))) = "first"
             andalso Byte.bytesToString (#data (List.nth (syncedPkts, 1))) = "second");
      check ("decodePages/decodePackets/encodePage enforce truncation, version, and size limits",
             truncHdr andalso truncBody andalso badVer
             andalso maxPagesHit andalso maxPktHit
             andalso segTooBig andalso tooManySegs)
    end

  fun testVorbisComment () =
    let
      val vc0 = Ogg.setTag ("title", "Moonlight Sonata",
                  Ogg.setTag ("ARTIST", "Beethoven",
                    {vendor = "Rune lib/ogg", comments = [("GENRE", "Classical"), ("GENRE", "Piano")]}))
      val encoded = Ogg.encodeVorbisComment vc0
      val rt = Ogg.parseVorbisComment encoded
      val vc1 = Ogg.removeTag ("genre", rt)
      (* Trailing Ogg Vorbis framing byte 0x01 should be tolerated *)
      val withFraming = Word8Vector.concat [encoded, Word8Vector.fromList [0w1]]
      val rtFraming = Ogg.parseVorbisComment withFraming

      fun makeRawComment (entry : string) : Word8Vector.vector =
        let
          val eb = Byte.stringToBytes entry
          val b = ByteBuf.new 32
        in
          ByteBuf.pushU32LE (b, 0w0);
          ByteBuf.pushU32LE (b, 0w1);
          ByteBuf.pushU32LE (b, Word32.fromInt (Word8Vector.length eb));
          ByteBuf.pushBytes (b, eb);
          ByteBuf.toVector b
        end
      val noEqRej =
        (ignore (Ogg.parseVorbisComment (makeRawComment "MISSINGEQUALS")); false)
        handle Ogg.OggError {code = Ogg.InvalidComment, ...} => true | _ => false
      val emptyKeyRej =
        (ignore (Ogg.parseVorbisComment (makeRawComment "=value")); false)
        handle Ogg.OggError {code = Ogg.InvalidComment, ...} => true | _ => false
      val badKeyCharRej =
        (ignore (Ogg.parseVorbisComment (makeRawComment "BAD~KEY=val")); false)
        handle Ogg.OggError {code = Ogg.InvalidComment, ...} => true | _ => false
      val encBadKeyRej =
        (ignore (Ogg.encodeVorbisComment {vendor = "v", comments = [("A=B", "C")]}); false)
        handle Ogg.OggError {code = Ogg.InvalidComment, ...} => true | _ => false
      val encBadUtf8Rej =
        (ignore (Ogg.encodeVorbisComment {vendor = Byte.bytesToString (Word8Vector.fromList [0wxFF, 0wxFE]), comments = []}); false)
        handle Ogg.OggError {code = Ogg.InvalidComment, ...} => true | _ => false
    in
      check ("Vorbis Comment binary roundtrip, framing byte tolerance, and tag helpers",
             rt = vc0
             andalso rtFraming = vc0
             andalso Ogg.findTag ("TITLE", rt) = SOME "Moonlight Sonata"
             andalso Ogg.findAllTags ("genre", rt) = ["Classical", "Piano"]
             andalso null (Ogg.findAllTags ("GENRE", vc1)));
      check ("Vorbis Comment rejects missing '=', empty/invalid field names, and invalid UTF-8 on encode",
             noEqRej andalso emptyKeyRej andalso badKeyCharRej
             andalso encBadKeyRej andalso encBadUtf8Rej)
    end

  fun testMultiStreamAndInvalidUtf8 () =
    let
      (* Two interleaved logical bitstreams must reassemble independently *)
      val seg1a = Word8Vector.tabulate (255, fn i => Word8.fromInt ((i + 1) mod 251))
      val seg1b = Byte.stringToBytes "stream1-tail"
      val seg2 = Byte.stringToBytes "stream2-whole"
      val p1a = Ogg.encodePage {
        continued = false, bos = true, eos = false,
        granulePos = IntInf.fromInt 0, serial = 0wx11111111, pageSeq = 0w0,
        segments = [seg1a]
      }
      val p2 = Ogg.encodePage {
        continued = false, bos = true, eos = true,
        granulePos = IntInf.fromInt 128, serial = 0wx22222222, pageSeq = 0w0,
        segments = [seg2]
      }
      val p1b = Ogg.encodePage {
        continued = true, bos = false, eos = true,
        granulePos = IntInf.fromInt 256, serial = 0wx11111111, pageSeq = 0w1,
        segments = [seg1b]
      }
      val pkts = Ogg.decodePackets Ogg.defaultLimits (Word8Vector.concat [p1a, p2, p1b])

      (* Many distinct serials exercise hash-table stream map without quadratic blowup *)
      val manyPages = Word8Vector.concat (List.tabulate (500, fn i =>
        Ogg.encodePage {
          continued = false, bos = true, eos = true,
          granulePos = IntInf.fromInt i,
          serial = Word32.fromInt (i + 1),
          pageSeq = 0w0,
          segments = [Byte.stringToBytes "x"]
        }))
      val manyPkts = Ogg.decodePackets Ogg.defaultLimits manyPages

      (* Invalid UTF-8 bytes in Vorbis Comment vendor string MUST raise InvalidComment *)
      val badUtf8 = Word8Vector.fromList [0w4,0w0,0w0,0w0, 0wxFF,0wxFE,0wxC3,0wx28, 0w0,0w0,0w0,0w0]
      val utf8Rejected =
        (ignore (Ogg.parseVorbisComment badUtf8); false)
        handle Ogg.OggError {code = Ogg.InvalidComment, ...} => true | _ => false
    in
      check ("Interleaved Ogg multi-serial packets do not cross-contaminate",
             length pkts = 2
             andalso #serial (List.nth (pkts, 0)) = 0wx22222222
             andalso #data (List.nth (pkts, 0)) = seg2
             andalso #serial (List.nth (pkts, 1)) = 0wx11111111
             andalso #data (List.nth (pkts, 1)) = Word8Vector.concat [seg1a, seg1b]);
      check ("500 distinct logical bitstreams decode cleanly via hash-table stream map",
             length manyPkts = 500
             andalso #serial (List.nth (manyPkts, 499)) = 0w500);
      check ("Vorbis Comment rejects invalid UTF-8", utf8Rejected)
    end

  val tests =
    Test.describe "ogg/ogg_suite"
      [Test.it "pages-packets-and-crc" testPagesPacketsAndCrc,
       Test.it "golden-rfc3533-vectors" testGoldenRfc3533Vectors,
       Test.it "multi-packet-granule-and-continuations" testMultiPacketGranuleAndContinuations,
       Test.it "sync-recovery-and-limits" testSyncRecoveryAndLimits,
       Test.it "vorbis-comment" testVorbisComment,
       Test.it "multi-stream-and-invalid-utf8" testMultiStreamAndInvalidUtf8]
end

structure OggSuiteMain = Main (struct val name = "ogg/ogg_suite" val tests = OggSuiteTests.tests end)
val () = OggSuiteMain.main ()
