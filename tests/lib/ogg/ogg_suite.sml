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

  val tests =
    Test.describe "ogg/ogg_suite"
      [Test.it "pages-packets-and-crc" testPagesPacketsAndCrc,
       Test.it "vorbis-comment" testVorbisComment]
end

structure OggSuiteMain = Main (struct val name = "ogg/ogg_suite" val tests = OggSuiteTests.tests end)
val () = OggSuiteMain.main ()
