(* libraries: test/unit binary compress ogg *)
(* Unit tests for lib/ogg: RFC 3533 Ogg pages, Ogg CRC-32, multi-page packet
   segmentation & reassembly, and shared Vorbis Comment codec
   (docs/plans/lib/flac.md, M1 & M7). *)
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

  fun testVorbisComment () =
    let
      val vc0 = Ogg.setTag ("title", "Moonlight Sonata",
                  Ogg.setTag ("ARTIST", "Beethoven",
                    {vendor = "Rune lib/ogg", comments = [("GENRE", "Classical"), ("GENRE", "Piano")]}))
      val rt = Ogg.parseVorbisComment (Ogg.encodeVorbisComment vc0)
      val vc1 = Ogg.removeTag ("genre", rt)
    in
      check ("Vorbis Comment binary roundtrip and case-insensitive tag lookup/update/remove",
             rt = vc0
             andalso Ogg.findTag ("TITLE", rt) = SOME "Moonlight Sonata"
             andalso Ogg.findAllTags ("genre", rt) = ["Classical", "Piano"]
             andalso null (Ogg.findAllTags ("GENRE", vc1)))
    end

  fun testMultiStreamAndInvalidUtf8 () =
    let
      (* Bug #16: two interleaved logical bitstreams must reassemble independently *)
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

      (* Invalid UTF-8 bytes in Vorbis Comment vendor string MUST raise InvalidComment *)
      val badUtf8 = Word8Vector.fromList [0w4,0w0,0w0,0w0, 0wxFF,0wxFE,0wxC3,0wx28, 0w0,0w0,0w0,0w0]
      val utf8Rejected =
        (ignore (Ogg.parseVorbisComment badUtf8); false)
        handle Ogg.OggError {code = Ogg.InvalidComment, ...} => true | _ => false
    in
      check ("Bug #16 interleaved Ogg multi-serial packets do not cross-contaminate",
             length pkts = 2
             andalso #serial (List.nth (pkts, 0)) = 0wx22222222
             andalso #data (List.nth (pkts, 0)) = seg2
             andalso #serial (List.nth (pkts, 1)) = 0wx11111111
             andalso #data (List.nth (pkts, 1)) = Word8Vector.concat [seg1a, seg1b]);
      check ("Bug #16 Vorbis Comment rejects invalid UTF-8", utf8Rejected)
    end

  val tests =
    Test.describe "ogg/ogg_suite"
      [Test.it "pages-packets-and-crc" testPagesPacketsAndCrc,
       Test.it "vorbis-comment" testVorbisComment,
       Test.it "multi-stream-and-invalid-utf8" testMultiStreamAndInvalidUtf8]
end

structure OggSuiteMain = Main (struct val name = "ogg/ogg_suite" val tests = OggSuiteTests.tests end)
val () = OggSuiteMain.main ()
