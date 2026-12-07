(* libraries: test/unit unicode *)
(* Encoding: unit tests for all 11 schemes, BOM sniffing, IANA names,
   streaming chunk boundaries and strict error rejection. *)
structure EncodingSuite =
struct
  val check = Expect.that
  fun bytes xs = Word8Vector.fromList (List.map Word8.fromInt xs)

  fun raisesEncoding (label, f) =
    Expect.raises (label, fn Encoding.EncodingError _ => true | _ => false, f)

  fun ianaNames () =
    (check ("utf-8", Encoding.fromName "UTF-8" = SOME Encoding.Utf8
                     andalso Encoding.fromName "utf8" = SOME Encoding.Utf8
                     andalso Encoding.fromName "Utf-8" = SOME Encoding.Utf8);
     check ("utf-16", Encoding.fromName "UTF-16" = SOME Encoding.Utf16
                      andalso Encoding.fromName "utf-16be" = SOME Encoding.Utf16BE
                      andalso Encoding.fromName "UTF-16LE" = SOME Encoding.Utf16LE);
     check ("utf-32", Encoding.fromName "UTF-32" = SOME Encoding.Utf32
                      andalso Encoding.fromName "UCS-4" = SOME Encoding.Utf32
                      andalso Encoding.fromName "utf-32be" = SOME Encoding.Utf32BE
                      andalso Encoding.fromName "utf-32le" = SOME Encoding.Utf32LE);
     check ("single byte", Encoding.fromName "US-ASCII" = SOME Encoding.Ascii
                           andalso Encoding.fromName "latin1" = SOME Encoding.Iso8859_1
                           andalso Encoding.fromName "ISO-8859-1" = SOME Encoding.Iso8859_1
                           andalso Encoding.fromName "ISO-8859-15" = SOME Encoding.Iso8859_15
                           andalso Encoding.fromName "windows-1252" = SOME Encoding.Windows1252
                           andalso Encoding.fromName "cp1252" = SOME Encoding.Windows1252);
     check ("unknown", Encoding.fromName "ebcdic-cp-us" = NONE andalso Encoding.fromName "" = NONE);
     check ("canonical names round-trip",
            List.all (fn s => Encoding.fromName (Encoding.name s) = SOME s)
              [Encoding.Utf8, Encoding.Utf16, Encoding.Utf16BE, Encoding.Utf16LE,
               Encoding.Utf32, Encoding.Utf32BE, Encoding.Utf32LE,
               Encoding.Ascii, Encoding.Iso8859_1, Encoding.Iso8859_15, Encoding.Windows1252]))

  fun bomSniffing () =
    (check ("utf-8 bom", Encoding.sniffBom (Word8VectorSlice.full (bytes [0xEF, 0xBB, 0xBF, 0x3C])) = SOME (Encoding.BomUtf8, 3));
     check ("utf-16be bom", Encoding.sniffBom (Word8VectorSlice.full (bytes [0xFE, 0xFF, 0x00, 0x3C])) = SOME (Encoding.BomUtf16BE, 2));
     check ("utf-16le bom", Encoding.sniffBom (Word8VectorSlice.full (bytes [0xFF, 0xFE, 0x3C, 0x00])) = SOME (Encoding.BomUtf16LE, 2));
     check ("utf-32be bom", Encoding.sniffBom (Word8VectorSlice.full (bytes [0x00, 0x00, 0xFE, 0xFF])) = SOME (Encoding.BomUtf32BE, 4));
     check ("utf-32le beats utf-16le",
            Encoding.sniffBom (Word8VectorSlice.full (bytes [0xFF, 0xFE, 0x00, 0x00, 0x3C, 0x00, 0x00, 0x00])) = SOME (Encoding.BomUtf32LE, 4));
     check ("none on ascii", Encoding.sniffBom (Word8VectorSlice.full (bytes [0x3C, 0x3F, 0x78, 0x6D])) = NONE);
     check ("none on short", Encoding.sniffBom (Word8VectorSlice.full (bytes [0xEF])) = NONE))

  fun utf8Cases () =
    let val sample = "A\195\169\226\130\172\240\159\152\128" (* A, e-acute, euro, grinning face *)
    in
      check ("utf-8 roundtrip", Encoding.decodeBytes (Encoding.Utf8, Encoding.encodeString (Encoding.Utf8, sample)) = sample);
      raisesEncoding ("overlong 2-byte", fn () => Encoding.decodeBytes (Encoding.Utf8, bytes [0xC0, 0x80]));
      raisesEncoding ("overlong 3-byte", fn () => Encoding.decodeBytes (Encoding.Utf8, bytes [0xE0, 0x80, 0x80]));
      raisesEncoding ("surrogate in utf-8", fn () => Encoding.decodeBytes (Encoding.Utf8, bytes [0xED, 0xA0, 0x80]));
      raisesEncoding ("above 0x10FFFF", fn () => Encoding.decodeBytes (Encoding.Utf8, bytes [0xF4, 0x90, 0x80, 0x80]));
      raisesEncoding ("lone continuation", fn () => Encoding.decodeBytes (Encoding.Utf8, bytes [0x80]));
      raisesEncoding ("truncated 3-byte", fn () => Encoding.decodeBytes (Encoding.Utf8, bytes [0xE2, 0x82]));
      raisesEncoding ("encode bad utf-8", fn () => Encoding.encodeString (Encoding.Utf8, "\255"))
    end

  fun utf16And32 () =
    let val sample = "Hi \195\169 \226\130\172 \240\157\132\158" (* includes U+1D11E musical G clef *)
    in
      check ("utf-16 auto BOM", Encoding.decodeBytes (Encoding.Utf16, Encoding.encodeString (Encoding.Utf16, sample)) = sample);
      check ("utf-16be", Encoding.decodeBytes (Encoding.Utf16BE, Encoding.encodeString (Encoding.Utf16BE, sample)) = sample);
      check ("utf-16le", Encoding.decodeBytes (Encoding.Utf16LE, Encoding.encodeString (Encoding.Utf16LE, sample)) = sample);
      check ("utf-16le with BOM via Utf16",
             Encoding.decodeBytes (Encoding.Utf16, bytes [0xFF, 0xFE, 0x41, 0x00, 0x3D, 0xD8, 0x00, 0xDE]) = "A\240\159\152\128");
      check ("utf-16be keeps FEFF",
             Encoding.decodeBytes (Encoding.Utf16BE, bytes [0xFE, 0xFF, 0x00, 0x41]) = "\239\187\191A");
      check ("utf-32 auto BOM", Encoding.decodeBytes (Encoding.Utf32, Encoding.encodeString (Encoding.Utf32, sample)) = sample);
      check ("utf-32be", Encoding.decodeBytes (Encoding.Utf32BE, Encoding.encodeString (Encoding.Utf32BE, sample)) = sample);
      check ("utf-32le", Encoding.decodeBytes (Encoding.Utf32LE, Encoding.encodeString (Encoding.Utf32LE, sample)) = sample);
      check ("utf-32le with BOM via Utf32",
             Encoding.decodeBytes (Encoding.Utf32, bytes [0xFF, 0xFE, 0x00, 0x00, 0x41, 0x00, 0x00, 0x00]) = "A");
      raisesEncoding ("utf-16 lone high", fn () => Encoding.decodeBytes (Encoding.Utf16BE, bytes [0xD8, 0x00, 0x00, 0x41]));
      raisesEncoding ("utf-16 lone high at EOF", fn () => Encoding.decodeBytes (Encoding.Utf16BE, bytes [0xD8, 0x00]));
      raisesEncoding ("utf-16 lone low", fn () => Encoding.decodeBytes (Encoding.Utf16BE, bytes [0xDC, 0x00]));
      raisesEncoding ("utf-16 odd byte", fn () => Encoding.decodeBytes (Encoding.Utf16BE, bytes [0x00, 0x41, 0x00]));
      raisesEncoding ("utf-32 surrogate", fn () => Encoding.decodeBytes (Encoding.Utf32BE, bytes [0x00, 0x00, 0xD8, 0x00]));
      raisesEncoding ("utf-32 > 0x10FFFF", fn () => Encoding.decodeBytes (Encoding.Utf32BE, bytes [0x00, 0x11, 0x00, 0x00]));
      raisesEncoding ("utf-32 high byte nonzero", fn () => Encoding.decodeBytes (Encoding.Utf32BE, bytes [0x80, 0x00, 0x00, 0x41]));
      raisesEncoding ("utf-32 truncated", fn () => Encoding.decodeBytes (Encoding.Utf32LE, bytes [0x41, 0x00, 0x00]))
    end

  fun singleByteEncodings () =
    (check ("ascii", Encoding.decodeBytes (Encoding.Ascii, Byte.stringToBytes "hello 123") = "hello 123");
     raisesEncoding ("ascii rejects 0x80", fn () => Encoding.decodeBytes (Encoding.Ascii, bytes [0x80]));
     raisesEncoding ("ascii encode rejects non-ascii", fn () => Encoding.encodeString (Encoding.Ascii, "\195\169"));
     check ("latin1", Encoding.decodeBytes (Encoding.Iso8859_1, bytes [0x63, 0x61, 0x66, 0xE9, 0xA4]) = "caf\195\169\194\164");
     raisesEncoding ("latin1 encode rejects euro", fn () => Encoding.encodeString (Encoding.Iso8859_1, "\226\130\172"));
     check ("latin9 euro and oe",
            Encoding.decodeBytes (Encoding.Iso8859_15, bytes [0xA4, 0xBC, 0xBD, 0xBE]) = "\226\130\172\197\146\197\147\197\184");
     check ("latin9 encode roundtrip",
            Encoding.decodeBytes (Encoding.Iso8859_15, Encoding.encodeString (Encoding.Iso8859_15, "\226\130\172\197\146\195\169"))
            = "\226\130\172\197\146\195\169");
     raisesEncoding ("latin9 rejects currency sign", fn () => Encoding.encodeString (Encoding.Iso8859_15, "\194\164"));
     check ("cp1252",
            Encoding.decodeBytes (Encoding.Windows1252, bytes [0x80, 0x93, 0x94, 0x99]) = "\226\130\172\226\128\156\226\128\157\226\132\162");
     raisesEncoding ("cp1252 rejects 0x81", fn () => Encoding.decodeBytes (Encoding.Windows1252, bytes [0x81]));
     raisesEncoding ("cp1252 rejects 0x8D", fn () => Encoding.decodeBytes (Encoding.Windows1252, bytes [0x8D]));
     raisesEncoding ("cp1252 rejects 0x90", fn () => Encoding.decodeBytes (Encoding.Windows1252, bytes [0x90]));
     raisesEncoding ("cp1252 encode rejects C1", fn () => Encoding.encodeString (Encoding.Windows1252, "\194\128")))

  fun oneByteStreaming () =
    let
      val sample = "A\195\169\226\130\172\240\159\152\128Z"
      fun streamByOne s =
        let
          val raw = Encoding.encodeString (s, sample)
          val n = Word8Vector.length raw
          fun go (i, d, acc) =
            if i >= n then String.concat (List.rev (Encoding.finishDecode d :: acc))
            else
              let val (chunk, d') = Encoding.decodeChunk (d, Word8VectorSlice.slice (raw, i, SOME 1))
              in go (i + 1, d', chunk :: acc) end
        in
          go (0, Encoding.decoder s, [])
        end
    in
      List.app (fn s => check ("1-byte chunks " ^ Encoding.name s, streamByOne s = sample))
        [Encoding.Utf8, Encoding.Utf16, Encoding.Utf16BE, Encoding.Utf16LE,
         Encoding.Utf32, Encoding.Utf32BE, Encoding.Utf32LE]
    end

  val tests =
    Test.describe "encoding/suite"
      [Test.it "iana-names" ianaNames,
       Test.it "bom-sniffing" bomSniffing,
       Test.it "utf8" utf8Cases,
       Test.it "utf16-and-utf32" utf16And32,
       Test.it "single-byte" singleByteEncodings,
       Test.it "one-byte-streaming" oneByteStreaming]
end

structure EncodingSuiteMain = Main (struct val name = "encoding/suite" val tests = EncodingSuite.tests end)
val () = EncodingSuiteMain.main ()
