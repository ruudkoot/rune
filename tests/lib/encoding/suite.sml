(* libraries: test/unit unicode *)
(* Encoding: unit tests for all 12 schemes (including MacRoman), BOM sniffing,
   IANA names, streaming chunk boundaries, and Strict vs Replace error modes. *)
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
                           andalso Encoding.fromName "cp1252" = SOME Encoding.Windows1252
                           andalso Encoding.fromName "macintosh" = SOME Encoding.MacRoman
                           andalso Encoding.fromName "mac" = SOME Encoding.MacRoman
                           andalso Encoding.fromName "csMacintosh" = SOME Encoding.MacRoman
                           andalso Encoding.fromName "x-mac-roman" = SOME Encoding.MacRoman
                           andalso Encoding.fromName "MacRoman" = SOME Encoding.MacRoman
                           andalso Encoding.fromName "mac-roman" = SOME Encoding.MacRoman
                           andalso Encoding.fromName "IBM437" = SOME Encoding.Cp437
                           andalso Encoding.fromName "cp437" = SOME Encoding.Cp437
                           andalso Encoding.fromName "437" = SOME Encoding.Cp437
                           andalso Encoding.fromName "csPC8CodePage437" = SOME Encoding.Cp437
                           andalso Encoding.fromName "dos-437" = SOME Encoding.Cp437);
     check ("unknown", Encoding.fromName "ebcdic-cp-us" = NONE andalso Encoding.fromName "" = NONE);
     check ("canonical names round-trip",
            List.all (fn s => Encoding.fromName (Encoding.name s) = SOME s)
              [Encoding.Utf8, Encoding.Utf16, Encoding.Utf16BE, Encoding.Utf16LE,
               Encoding.Utf32, Encoding.Utf32BE, Encoding.Utf32LE,
               Encoding.Ascii, Encoding.Iso8859_1, Encoding.Iso8859_15,
               Encoding.Windows1252, Encoding.MacRoman, Encoding.Cp437]))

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
     check ("cp1252 WHATWG C1 controls round-trip",
            Encoding.decodeBytes (Encoding.Windows1252, bytes [0x81, 0x8D, 0x8F, 0x90, 0x9D])
              = Utf8.implode [0x0081, 0x008D, 0x008F, 0x0090, 0x009D] andalso
            Encoding.encodeString (Encoding.Windows1252, Utf8.implode [0x0081, 0x008D, 0x008F, 0x0090, 0x009D])
              = bytes [0x81, 0x8D, 0x8F, 0x90, 0x9D]);
     raisesEncoding ("cp1252 encode rejects U+0080", fn () => Encoding.encodeString (Encoding.Windows1252, "\194\128"));
     raisesEncoding ("cp1253 rejects unmapped 0xAA", fn () => Encoding.decodeBytes (Encoding.Windows1253, bytes [0xAA]));
     raisesEncoding ("cp1257 rejects unmapped 0xA1", fn () => Encoding.decodeBytes (Encoding.Windows1257, bytes [0xA1])))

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

  fun macRomanCases () =
    let
      val expectedHi = [
        0x00C4, 0x00C5, 0x00C7, 0x00C9, 0x00D1, 0x00D6, 0x00DC, 0x00E1,
        0x00E0, 0x00E2, 0x00E4, 0x00E3, 0x00E5, 0x00E7, 0x00E9, 0x00E8,
        0x00EA, 0x00EB, 0x00ED, 0x00EC, 0x00EE, 0x00EF, 0x00F1, 0x00F3,
        0x00F2, 0x00F4, 0x00F6, 0x00F5, 0x00FA, 0x00F9, 0x00FB, 0x00FC,
        0x2020, 0x00B0, 0x00A2, 0x00A3, 0x00A7, 0x2022, 0x00B6, 0x00DF,
        0x00AE, 0x00A9, 0x2122, 0x00B4, 0x00A8, 0x2260, 0x00C6, 0x00D8,
        0x221E, 0x00B1, 0x2264, 0x2265, 0x00A5, 0x00B5, 0x2202, 0x2211,
        0x220F, 0x03C0, 0x222B, 0x00AA, 0x00BA, 0x03A9, 0x00E6, 0x00F8,
        0x00BF, 0x00A1, 0x00AC, 0x221A, 0x0192, 0x2248, 0x2206, 0x00AB,
        0x00BB, 0x2026, 0x00A0, 0x00C0, 0x00C3, 0x00D5, 0x0152, 0x0153,
        0x2013, 0x2014, 0x201C, 0x201D, 0x2018, 0x2019, 0x00F7, 0x25CA,
        0x00FF, 0x0178, 0x2044, 0x20AC, 0x2039, 0x203A, 0xFB01, 0xFB02,
        0x2021, 0x00B7, 0x201A, 0x201E, 0x2030, 0x00C2, 0x00CA, 0x00C1,
        0x00CB, 0x00C8, 0x00CD, 0x00CE, 0x00CF, 0x00CC, 0x00D3, 0x00D4,
        0xF8FF, 0x00D2, 0x00DA, 0x00DB, 0x00D9, 0x0131, 0x02C6, 0x02DC,
        0x00AF, 0x02D8, 0x02D9, 0x02DA, 0x00B8, 0x02DD, 0x02DB, 0x02C7
      ]
      val allAscii = Word8Vector.tabulate (128, Word8.fromInt)
      val allHi = Word8Vector.tabulate (128, fn i => Word8.fromInt (0x80 + i))
      val all256 = Word8Vector.tabulate (256, Word8.fromInt)
      val decAscii = Encoding.decodeBytes (Encoding.MacRoman, allAscii)
      val decHi = Encoding.decodeBytes (Encoding.MacRoman, allHi)
      val decAll = Encoding.decodeBytes (Encoding.MacRoman, all256)
      val decAllRep = Encoding.decodeBytesWith (Encoding.MacRoman, Encoding.Replace, all256)
    in
      check ("MacRoman 0x00..0x7F identity",
             Utf8.explode decAscii = List.tabulate (128, fn i => i));
      check ("MacRoman all 128 high bytes match Apple/Unicode table",
             Utf8.explode decHi = expectedHi);
      check ("MacRoman 0xDB is Euro and 0xF0 is Apple logo",
             Encoding.decodeBytes (Encoding.MacRoman, bytes [0xDB, 0xF0])
             = Utf8.implode [0x20AC, 0xF8FF]);
      check ("MacRoman 256-byte round-trip",
             Encoding.encodeString (Encoding.MacRoman, decAll) = all256);
      check ("MacRoman Strict and Replace match on all 256 bytes", decAll = decAllRep);
      raisesEncoding ("MacRoman encode rejects unmappable U+0100",
        fn () => Encoding.encodeString (Encoding.MacRoman, Utf8.encode 0x0100));
      raisesEncoding ("MacRoman encode rejects emoji U+1F600",
        fn () => Encoding.encodeString (Encoding.MacRoman, Utf8.encode 0x1F600))
    end

  fun cp437Cases () =
    let
      val expectedHi = [
        0x00C7, 0x00FC, 0x00E9, 0x00E2, 0x00E4, 0x00E0, 0x00E5, 0x00E7,
        0x00EA, 0x00EB, 0x00E8, 0x00EF, 0x00EE, 0x00EC, 0x00C4, 0x00C5,
        0x00C9, 0x00E6, 0x00C6, 0x00F4, 0x00F6, 0x00F2, 0x00FB, 0x00F9,
        0x00FF, 0x00D6, 0x00DC, 0x00A2, 0x00A3, 0x00A5, 0x20A7, 0x0192,
        0x00E1, 0x00ED, 0x00F3, 0x00FA, 0x00F1, 0x00D1, 0x00AA, 0x00BA,
        0x00BF, 0x2310, 0x00AC, 0x00BD, 0x00BC, 0x00A1, 0x00AB, 0x00BB,
        0x2591, 0x2592, 0x2593, 0x2502, 0x2524, 0x2561, 0x2562, 0x2556,
        0x2555, 0x2563, 0x2551, 0x2557, 0x255D, 0x255C, 0x255B, 0x2510,
        0x2514, 0x2534, 0x252C, 0x251C, 0x2500, 0x253C, 0x255E, 0x255F,
        0x255A, 0x2554, 0x2569, 0x2566, 0x2560, 0x2550, 0x256C, 0x2567,
        0x2568, 0x2564, 0x2565, 0x2559, 0x2558, 0x2552, 0x2553, 0x256B,
        0x256A, 0x2518, 0x250C, 0x2588, 0x2584, 0x258C, 0x2590, 0x2580,
        0x03B1, 0x00DF, 0x0393, 0x03C0, 0x03A3, 0x03C3, 0x00B5, 0x03C4,
        0x03A6, 0x0398, 0x03A9, 0x03B4, 0x221E, 0x03C6, 0x03B5, 0x2229,
        0x2261, 0x00B1, 0x2265, 0x2264, 0x2320, 0x2321, 0x00F7, 0x2248,
        0x00B0, 0x2219, 0x00B7, 0x221A, 0x207F, 0x00B2, 0x25A0, 0x00A0
      ]
      val allAscii = Word8Vector.tabulate (128, Word8.fromInt)
      val allHi = Word8Vector.tabulate (128, fn i => Word8.fromInt (0x80 + i))
      val all256 = Word8Vector.tabulate (256, Word8.fromInt)
      val decAscii = Encoding.decodeBytes (Encoding.Cp437, allAscii)
      val decHi = Encoding.decodeBytes (Encoding.Cp437, allHi)
      val decAll = Encoding.decodeBytes (Encoding.Cp437, all256)
      val decAllRep = Encoding.decodeBytesWith (Encoding.Cp437, Encoding.Replace, all256)
    in
      check ("Cp437 0x00..0x7F identity",
             Utf8.explode decAscii = List.tabulate (128, fn i => i));
      check ("Cp437 all 128 high bytes match Unicode CP437.TXT",
             Utf8.explode decHi = expectedHi);
      check ("Cp437 0x82 is e-acute and 0xE1 is sharp-s",
             Encoding.decodeBytes (Encoding.Cp437, bytes [0x82, 0xE1])
             = Utf8.implode [0x00E9, 0x00DF]);
      check ("Cp437 256-byte round-trip",
             Encoding.encodeString (Encoding.Cp437, decAll) = all256);
      check ("Cp437 Strict and Replace match on all 256 bytes", decAll = decAllRep);
      raisesEncoding ("Cp437 encode rejects Euro U+20AC",
        fn () => Encoding.encodeString (Encoding.Cp437, Utf8.encode 0x20AC));
      raisesEncoding ("Cp437 encode rejects emoji U+1F600",
        fn () => Encoding.encodeString (Encoding.Cp437, Utf8.encode 0x1F600))
    end

  fun replaceModes () =
    let
      val r = "\239\191\189" (* U+FFFD *)
      fun streamOne (scheme, mode, raw) =
        let
          val n = Word8Vector.length raw
          fun go (i, d, acc) =
            if i >= n then String.concat (List.rev (Encoding.finishDecode d :: acc))
            else
              let val (chunk, d') = Encoding.decodeChunk (d, Word8VectorSlice.slice (raw, i, SOME 1))
              in go (i + 1, d', chunk :: acc) end
        in
          go (0, Encoding.decoderWith (scheme, mode), [])
        end
      fun checkReplace (label, scheme, rawList, expected) =
        let
          val raw = bytes rawList
          val whole = Encoding.decodeBytesWith (scheme, Encoding.Replace, raw)
          val streamed = streamOne (scheme, Encoding.Replace, raw)
        in
          check (label ^ " (whole)", whole = expected);
          check (label ^ " (1-byte stream)", streamed = expected);
          raisesEncoding (label ^ " (Strict rejects)",
            fn () => Encoding.decodeBytesWith (scheme, Encoding.Strict, raw))
        end
    in
      (* UTF-8 maximal subpart replacement *)
      checkReplace ("utf8 overlong 2-byte", Encoding.Utf8, [0xC0, 0xAF], r ^ r);
      checkReplace ("utf8 overlong 3-byte", Encoding.Utf8, [0xE0, 0x80, 0xAF], r ^ r ^ r);
      checkReplace ("utf8 overlong 4-byte", Encoding.Utf8, [0xF0, 0x80, 0x80, 0xAF], r ^ r ^ r ^ r);
      checkReplace ("utf8 surrogate", Encoding.Utf8, [0xED, 0xA0, 0x80], r ^ r ^ r);
      checkReplace ("utf8 above 0x10FFFF", Encoding.Utf8, [0xF4, 0x90, 0x80, 0x80], r ^ r ^ r ^ r);
      checkReplace ("utf8 truncated then ASCII", Encoding.Utf8, [0xE2, 0x82, 0x41], r ^ "A");
      checkReplace ("utf8 truncated at EOF", Encoding.Utf8, [0x41, 0xF0, 0x9F, 0x98], "A" ^ r);
      checkReplace ("utf8 Unicode Table 3-11", Encoding.Utf8,
                    [0xE1, 0x80, 0xE2, 0xF0, 0x91, 0x92, 0xF1, 0xBF, 0x41],
                    r ^ r ^ r ^ r ^ "A");
      (* UTF-16BE / UTF-16LE / UTF-16 surrogate & odd-byte replacement *)
      checkReplace ("utf16be lone high + ASCII", Encoding.Utf16BE,
                    [0xD8, 0x00, 0x00, 0x41], r ^ "A");
      checkReplace ("utf16be lone high at EOF", Encoding.Utf16BE,
                    [0x00, 0x41, 0xD8, 0x00], "A" ^ r);
      checkReplace ("utf16be double high + valid low", Encoding.Utf16BE,
                    [0xD8, 0x00, 0xD8, 0x3D, 0xDE, 0x00], r ^ "\240\159\152\128");
      checkReplace ("utf16be lone low", Encoding.Utf16BE,
                    [0x00, 0x41, 0xDC, 0x00, 0x00, 0x42], "A" ^ r ^ "B");
      checkReplace ("utf16be reversed surrogate pair", Encoding.Utf16BE,
                    [0xDC, 0x00, 0xD8, 0x00], r ^ r);
      checkReplace ("utf16be trailing odd byte", Encoding.Utf16BE,
                    [0x00, 0x41, 0x00], "A" ^ r);
      checkReplace ("utf16be lone high + odd byte", Encoding.Utf16BE,
                    [0xD8, 0x00, 0x00], r ^ r);
      checkReplace ("utf16le lone low + valid pair", Encoding.Utf16LE,
                    [0x00, 0xDC, 0x3D, 0xD8, 0x00, 0xDE], r ^ "\240\159\152\128");
      checkReplace ("utf16le lone high + ASCII", Encoding.Utf16LE,
                    [0x00, 0xD8, 0x41, 0x00], r ^ "A");
      checkReplace ("utf16 auto-BOM single byte", Encoding.Utf16, [0xFE], r);
      (* UTF-32 *)
      checkReplace ("utf32be surrogate + valid", Encoding.Utf32BE,
                    [0x00, 0x00, 0xD8, 0x00, 0x00, 0x00, 0x00, 0x41], r ^ "A");
      checkReplace ("utf32be > 0x10FFFF", Encoding.Utf32BE,
                    [0x00, 0x11, 0x00, 0x00], r);
      checkReplace ("utf32le truncated", Encoding.Utf32LE,
                    [0x41, 0x00, 0x00, 0x00, 0x42, 0x00], "A" ^ r);
      (* Single-byte Ascii and unmapped holes in Windows-1253 / Windows-1257 *)
      checkReplace ("ascii non-ascii bytes", Encoding.Ascii,
                    [0x41, 0x80, 0xFF, 0x42], "A" ^ r ^ r ^ "B");
      checkReplace ("cp1253 undefined bytes", Encoding.Windows1253,
                    [0x41, 0xAA, 0xD2, 0xFF, 0x42],
                    "A" ^ r ^ r ^ r ^ "B");
      checkReplace ("cp1257 undefined bytes", Encoding.Windows1257,
                    [0x41, 0xA1, 0xA5, 0x42],
                    "A" ^ r ^ r ^ "B");
      checkReplace ("shift_jis truncated lead + ASCII", Encoding.ShiftJis,
                    [0x81, 0x20, 0x41], r ^ " A");
      checkReplace ("shift_jis trailing lone lead", Encoding.ShiftJis,
                    [0x41, 0x95], "A" ^ r)
    end

  fun shiftJisCases () =
    let
      (* Trail-byte 0x5C kanji: U+8868 (0x95 0x5C), U+7533 (0x90 0x5C), U+80FD (0x94 0x5C), U+5341 (0x8F 0x5C) *)
      val trail5cBytes = bytes [0x95, 0x5C, 0x90, 0x5C, 0x94, 0x5C, 0x8F, 0x5C, 0x2E, 0x74, 0x78, 0x74]
      val trail5cExp = Utf8.implode [0x8868, 0x7533, 0x80FD, 0x5341, 0x2E, 0x74, 0x78, 0x74]
      val halfKanaBytes = bytes [0xB1, 0xB2, 0xB3] (* U+FF71..U+FF73 *)
      val halfKanaExp = Utf8.implode [0xFF71, 0xFF72, 0xFF73]
      val dec5c = Encoding.decodeBytes (Encoding.ShiftJis, trail5cBytes)
      val decKana = Encoding.decodeBytes (Encoding.ShiftJis, halfKanaBytes)
      (* 1-byte chunk streaming across lead/trail boundary *)
      fun stream1 raw =
        let
          val n = Word8Vector.length raw
          fun go (i, d, acc) =
            if i >= n then String.concat (List.rev (Encoding.finishDecode d :: acc))
            else
              let val (c, d') = Encoding.decodeChunk (d, Word8VectorSlice.slice (raw, i, SOME 1))
              in go (i + 1, d', c :: acc) end
        in go (0, Encoding.decoder Encoding.ShiftJis, []) end
    in
      check ("ShiftJis IANA lookup",
             Encoding.fromName "shift_jis" = SOME Encoding.ShiftJis andalso
             Encoding.fromName "CP932" = SOME Encoding.ShiftJis andalso
             Encoding.fromName "sjis" = SOME Encoding.ShiftJis andalso
             Encoding.name Encoding.ShiftJis = "Shift_JIS");
      check ("ShiftJis 0x5C trail-byte kanji decode", dec5c = trail5cExp);
      check ("ShiftJis 0x5C trail-byte kanji 1-byte stream", stream1 trail5cBytes = trail5cExp);
      check ("ShiftJis 0x5C trail-byte kanji round-trip encode",
             Encoding.encodeString (Encoding.ShiftJis, trail5cExp) = trail5cBytes);
      check ("ShiftJis half-width katakana decode", decKana = halfKanaExp);
      check ("ShiftJis half-width katakana encode",
             Encoding.encodeString (Encoding.ShiftJis, halfKanaExp) = halfKanaBytes);
      raisesEncoding ("ShiftJis encode rejects emoji U+1F600",
        fn () => Encoding.encodeString (Encoding.ShiftJis, Utf8.encode 0x1F600))
    end

  fun unifiedWhatwgAndBom () =
    let
      val uFFFD = Utf8.encode 0xFFFD
      val allWhatwgInEncoding =
        [Encoding.Utf8, Encoding.Ibm866,
         Encoding.Iso8859_2, Encoding.Iso8859_3, Encoding.Iso8859_4,
         Encoding.Iso8859_5, Encoding.Iso8859_6, Encoding.Iso8859_7,
         Encoding.Iso8859_8, Encoding.Iso8859_8I, Encoding.Iso8859_10,
         Encoding.Iso8859_13, Encoding.Iso8859_14, Encoding.Iso8859_15,
         Encoding.Iso8859_16,
         Encoding.Koi8R, Encoding.Koi8U, Encoding.Macintosh,
         Encoding.Windows874,
         Encoding.Windows1250, Encoding.Windows1251, Encoding.Windows1252,
         Encoding.Windows1253, Encoding.Windows1254, Encoding.Windows1255,
         Encoding.Windows1256, Encoding.Windows1257, Encoding.Windows1258,
         Encoding.XMacCyrillic,
         Encoding.Gbk, Encoding.Gb18030, Encoding.Big5,
         Encoding.EucJp, Encoding.Iso2022Jp, Encoding.ShiftJis,
         Encoding.EucKr,
         Encoding.Replacement, Encoding.Utf16BE, Encoding.Utf16LE,
         Encoding.XUserDefined]
      val allCanonicalInName =
        [Encoding.Utf16, Encoding.Utf32, Encoding.Utf32BE, Encoding.Utf32LE,
         Encoding.Ascii, Encoding.Iso8859_1, Encoding.MacRoman, Encoding.Cp437]
      val allBoms =
        [(Encoding.BomUtf8, [0xEF, 0xBB, 0xBF]),
         (Encoding.BomUtf16BE, [0xFE, 0xFF]),
         (Encoding.BomUtf16LE, [0xFF, 0xFE]),
         (Encoding.BomUtf32BE, [0x00, 0x00, 0xFE, 0xFF]),
         (Encoding.BomUtf32LE, [0xFF, 0xFE, 0x00, 0x00])]
    in
      (* WHATWG label lookup vs strict IANA fromName *)
      check ("fromWhatwgLabel trims and folds",
             Encoding.fromWhatwgLabel "  \t\n\rlatin1 \012" = SOME Encoding.Windows1252 andalso
             Encoding.fromWhatwgLabel "US-ASCII" = SOME Encoding.Windows1252 andalso
             Encoding.fromWhatwgLabel "utf-16" = SOME Encoding.Utf16LE andalso
             Encoding.fromWhatwgLabel "macintosh" = SOME Encoding.Macintosh andalso
             Encoding.fromWhatwgLabel "gb2312" = SOME Encoding.Gbk andalso
             Encoding.fromWhatwgLabel "iso-8859-9" = SOME Encoding.Windows1254 andalso
             Encoding.fromWhatwgLabel "iso-8859-8-i" = SOME Encoding.Iso8859_8I andalso
             Encoding.fromWhatwgLabel "hz-gb-2312" = SOME Encoding.Replacement andalso
             Encoding.fromWhatwgLabel "x-user-defined" = SOME Encoding.XUserDefined andalso
             Encoding.fromWhatwgLabel "unknown-charset" = NONE);
      check ("fromWhatwgLabel round-trips all 40 WHATWG schemes",
             List.all (fn s => Encoding.fromWhatwgLabel (Encoding.name s) = SOME s) allWhatwgInEncoding);
      check ("fromName round-trips non-Macintosh unified schemes",
             List.all (fn s => s = Encoding.Macintosh orelse Encoding.fromName (Encoding.name s) = SOME s)
               (allCanonicalInName @ allWhatwgInEncoding));

      (* isAsciiCompatible *)
      check ("isAsciiCompatible false on UTF-16/32, ISO-2022-JP, replacement",
             List.all (fn s => not (Encoding.isAsciiCompatible s))
               [Encoding.Utf16, Encoding.Utf16BE, Encoding.Utf16LE,
                Encoding.Utf32, Encoding.Utf32BE, Encoding.Utf32LE,
                Encoding.Iso2022Jp, Encoding.Replacement]);
      check ("isAsciiCompatible true on ASCII-compatible schemes",
             List.all Encoding.isAsciiCompatible
               [Encoding.Utf8, Encoding.Ascii, Encoding.Iso8859_1, Encoding.Iso8859_15,
                Encoding.Windows1252, Encoding.MacRoman, Encoding.Macintosh, Encoding.Cp437,
                Encoding.ShiftJis, Encoding.Gbk, Encoding.Gb18030, Encoding.Big5,
                Encoding.EucJp, Encoding.EucKr, Encoding.XUserDefined, Encoding.Ibm866,
                Encoding.Koi8R, Encoding.Windows1251]);

      (* bomBytes & sniffBom round-trip *)
      check ("bomBytes exact and round-trips sniffBom",
             List.all (fn (b, expected) =>
               let val bv = Encoding.bomBytes b
               in
                 bv = bytes expected andalso
                 Encoding.sniffBom (Word8VectorSlice.full bv) = SOME (b, List.length expected)
               end) allBoms);

      (* decodeWithBom across all 5 BOMs + fallback + strictness *)
      check ("decodeWithBom utf8",
             Encoding.decodeWithBom (Encoding.ShiftJis, bytes [0xEF, 0xBB, 0xBF, 0x48, 0x69]) = (Encoding.Utf8, "Hi"));
      check ("decodeWithBom utf16be",
             Encoding.decodeWithBom (Encoding.Utf8, bytes [0xFE, 0xFF, 0x00, 0x41, 0x00, 0x42]) = (Encoding.Utf16BE, "AB"));
      check ("decodeWithBom utf16le",
             Encoding.decodeWithBom (Encoding.Utf8, bytes [0xFF, 0xFE, 0x41, 0x00, 0x42, 0x00]) = (Encoding.Utf16LE, "AB"));
      check ("decodeWithBom utf32be",
             Encoding.decodeWithBom (Encoding.Utf8, bytes [0x00, 0x00, 0xFE, 0xFF, 0x00, 0x00, 0x00, 0x41]) = (Encoding.Utf32BE, "A"));
      check ("decodeWithBom utf32le precedence",
             Encoding.decodeWithBom (Encoding.Utf8, bytes [0xFF, 0xFE, 0x00, 0x00, 0x41, 0x00, 0x00, 0x00]) = (Encoding.Utf32LE, "A"));
      check ("decodeWithBom fallback",
             Encoding.decodeWithBom (Encoding.Gbk, bytes [0xC4, 0xE3, 0xBA, 0xC3]) = (Encoding.Gbk, "\228\189\160\229\165\189"));
      raisesEncoding ("decodeWithBom strict on invalid body",
        fn () => Encoding.decodeWithBom (Encoding.ShiftJis, bytes [0xEF, 0xBB, 0xBF, 0x80]));
      check ("decodeWithBom error offset includes BOM length",
             (ignore (Encoding.decodeWithBom (Encoding.ShiftJis, bytes [0xEF, 0xBB, 0xBF, 0x41, 0x80])); false)
             handle Encoding.EncodingError {offset, scheme, ...} => offset = 4 andalso scheme = Encoding.Utf8);

      (* encodeStringWith EncodeFatal vs EncodeHtmlNumeric *)
      raisesEncoding ("encodeStringWith fatal on emoji in GBK",
        fn () => Encoding.encodeStringWith (Encoding.Gbk, Encoding.EncodeFatal, Utf8.encode 0x1F600));
      raisesEncoding ("encodeStringWith rejects ill-formed UTF-8 in Utf16BE EncodeHtmlNumeric",
        fn () => Encoding.encodeStringWith (Encoding.Utf16BE, Encoding.EncodeHtmlNumeric, "\255"));
      raisesEncoding ("encodeStringWith rejects ill-formed UTF-8 in Ascii EncodeHtmlNumeric",
        fn () => Encoding.encodeStringWith (Encoding.Ascii, Encoding.EncodeHtmlNumeric, "\237\160\128"));
      check ("encodeStringWith html numeric on Ascii/Windows1252/Gbk/Cp437/MacRoman/ShiftJis",
             Encoding.encodeStringWith (Encoding.Ascii, Encoding.EncodeHtmlNumeric, "A" ^ Utf8.encode 0x1F600)
               = Byte.stringToBytes "A&#128512;" andalso
             Encoding.encodeStringWith (Encoding.Windows1252, Encoding.EncodeHtmlNumeric, Utf8.encode 0x2603)
               = Byte.stringToBytes "&#9731;" andalso
             Encoding.encodeStringWith (Encoding.Gbk, Encoding.EncodeHtmlNumeric, Utf8.encode 0x1F600)
               = Byte.stringToBytes "&#128512;" andalso
             Encoding.encodeStringWith (Encoding.Cp437, Encoding.EncodeHtmlNumeric, Utf8.encode 0x20AC)
               = Byte.stringToBytes "&#8364;" andalso
             Encoding.encodeStringWith (Encoding.MacRoman, Encoding.EncodeHtmlNumeric, Utf8.encode 0x0100)
               = Byte.stringToBytes "&#256;" andalso
             Encoding.encodeStringWith (Encoding.ShiftJis, Encoding.EncodeHtmlNumeric, Utf8.encode 0x1F600)
               = Byte.stringToBytes "&#128512;");

      (* Unified Encoding WHATWG vectors *)
      check ("Encoding.Gb18030 2-byte, 4-byte, euro",
             Encoding.decodeBytes (Encoding.Gb18030, bytes [0x80, 0xC4, 0xE3, 0x81, 0x30, 0x81, 0x30, 0x90, 0x30, 0x81, 0x30])
               = Utf8.encode 0x20AC ^ "\228\189\160" ^ Utf8.encode 0x80 ^ Utf8.encode 0x10000);
      check ("Encoding.Big5 2-cp decode and canonical encode",
             Encoding.decodeBytes (Encoding.Big5, bytes [0x88, 0x62]) = Utf8.encode 0x00CA ^ Utf8.encode 0x0304 andalso
             Encoding.encodeString (Encoding.Big5, Utf8.encode 0x5341) = bytes [0xA4, 0x51]);
      check ("Encoding.EucJp + EucKr + Iso2022Jp",
             Encoding.decodeBytes (Encoding.EucJp, bytes [0xA4, 0xA2, 0x8E, 0xA1]) = "\227\129\130" ^ Utf8.encode 0xFF61 andalso
             Encoding.decodeBytes (Encoding.EucKr, bytes [0xB0, 0xA1]) = "\234\176\128" andalso
             Encoding.decodeBytes (Encoding.Iso2022Jp, bytes [0x1B, 0x24, 0x42, 0x24, 0x22, 0x1B, 0x28, 0x42, 0x41]) = "\227\129\130A");
      check ("Encoding.ShiftJis PUA, NEC/IBM ext, and Yen encode",
             Encoding.decodeBytes (Encoding.ShiftJis, bytes [0xF0, 0x40]) = Utf8.encode 0xE000 andalso
             Encoding.decodeBytes (Encoding.ShiftJis, bytes [0xED, 0x40]) = Utf8.encode 0x7E8A andalso
             Encoding.decodeBytes (Encoding.ShiftJis, bytes [0xFA, 0x40]) = Utf8.encode 0x2170 andalso
             Encoding.encodeString (Encoding.ShiftJis, Utf8.encode 0x00A5) = bytes [0x5C]);
      check ("Encoding.Macintosh vs MacRoman 0xF0",
             Encoding.decodeBytes (Encoding.MacRoman, bytes [0xF0]) = Utf8.encode 0xF8FF andalso
             Encoding.decodeBytesWith (Encoding.Macintosh, Encoding.Replace, bytes [0xF0]) = uFFFD);
      raisesEncoding ("Encoding.Macintosh 0xF0 strict rejects",
        fn () => Encoding.decodeBytes (Encoding.Macintosh, bytes [0xF0]));
      raisesEncoding ("Encoding.Replacement strict rejects",
        fn () => Encoding.decodeBytes (Encoding.Replacement, bytes [0x41]));
      check ("Encoding.Replacement replace collapses stream to single U+FFFD",
             Encoding.decodeBytesWith (Encoding.Replacement, Encoding.Replace, bytes [0x41, 0x42, 0x43]) = uFFFD andalso
             Encoding.decodeBytesWith (Encoding.Replacement, Encoding.Replace, Word8Vector.tabulate (4096, fn _ => 0wx41)) = uFFFD);
      check ("fromName does not inconsistently trim whitespace",
             Encoding.fromName "  utf-8  " = NONE andalso Encoding.fromName "  gbk  " = NONE);
      check ("Encoding.XUserDefined round-trip",
             Encoding.decodeBytes (Encoding.XUserDefined, bytes [0x41, 0x80, 0xFF])
               = "A" ^ Utf8.encode 0xF780 ^ Utf8.encode 0xF7FF andalso
             Encoding.encodeString (Encoding.XUserDefined, Utf8.encode 0xF7A0) = bytes [0xA0])
    end

  val tests =
    Test.describe "encoding/suite"
      [Test.it "iana-names" ianaNames,
       Test.it "bom-sniffing" bomSniffing,
       Test.it "utf8" utf8Cases,
       Test.it "utf16-and-utf32" utf16And32,
       Test.it "single-byte" singleByteEncodings,
       Test.it "mac-roman" macRomanCases,
       Test.it "cp437" cp437Cases,
       Test.it "shift-jis" shiftJisCases,
       Test.it "replace-modes" replaceModes,
       Test.it "one-byte-streaming" oneByteStreaming,
       Test.it "unified-whatwg-and-bom" unifiedWhatwgAndBom]
end

structure EncodingSuiteMain = Main (struct val name = "encoding/suite" val tests = EncodingSuite.tests end)
val () = EncodingSuiteMain.main ()
