(* libraries: test/unit encoding unicode *)
(* WHATWG Encoding Standard compliance test suite *)
structure WhatwgSuite =
struct
  val check = Expect.that
  fun bytes xs = Word8Vector.fromList (List.map Word8.fromInt xs)
  fun sliceOf xs = Word8VectorSlice.full (bytes xs)

  fun raisesEncoding (label, f) =
    Expect.raises (label, fn Encoding.EncodingError _ => true | _ => false, f)

  val allEncodings =
    [Encoding.Utf8,
     Encoding.Ibm866,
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

  fun testLabels () =
    let
      val fromLabel = Encoding.fromWhatwgLabel
      val name = Encoding.name
    in
      (* Canonical names *)
      check ("utf-8", fromLabel "utf-8" = SOME Encoding.Utf8);
      check ("gbk", fromLabel "gbk" = SOME Encoding.Gbk);
      check ("gb18030", fromLabel "gb18030" = SOME Encoding.Gb18030);
      check ("big5", fromLabel "big5" = SOME Encoding.Big5);
      check ("shift_jis", fromLabel "shift_jis" = SOME Encoding.ShiftJis);
      check ("euc-jp", fromLabel "euc-jp" = SOME Encoding.EucJp);
      check ("iso-2022-jp", fromLabel "iso-2022-jp" = SOME Encoding.Iso2022Jp);
      check ("euc-kr", fromLabel "euc-kr" = SOME Encoding.EucKr);
      check ("windows-1252", fromLabel "windows-1252" = SOME Encoding.Windows1252);
      check ("replacement", fromLabel "replacement" = SOME Encoding.Replacement);

      (* Case insensitivity *)
      check ("case: UTF-8", fromLabel "UTF-8" = SOME Encoding.Utf8);
      check ("case: Shift_JIS", fromLabel "Shift_JIS" = SOME Encoding.ShiftJis);
      check ("case: EUC-KR", fromLabel "EUC-KR" = SOME Encoding.EucKr);
      check ("case: BiG5", fromLabel "BiG5" = SOME Encoding.Big5);
      check ("case: GbK", fromLabel "GbK" = SOME Encoding.Gbk);

      (* Whitespace stripping *)
      check ("whitespace", fromLabel "  \t\r\nutf-8  \t " = SOME Encoding.Utf8);
      check ("whitespace shift_jis", fromLabel "\n\tshift_jis \r" = SOME Encoding.ShiftJis);

      (* Aliases including WHATWG living standard additions *)
      check ("alias: sjis", fromLabel "sjis" = SOME Encoding.ShiftJis);
      check ("alias: ms932", fromLabel "ms932" = SOME Encoding.ShiftJis);
      check ("alias: windows-31j", fromLabel "windows-31j" = SOME Encoding.ShiftJis);
      check ("alias: ms_kanji", fromLabel "ms_kanji" = SOME Encoding.ShiftJis);
      check ("alias: korean", fromLabel "korean" = SOME Encoding.EucKr);
      check ("alias: windows-949", fromLabel "windows-949" = SOME Encoding.EucKr);
      check ("alias: latin1", fromLabel "latin1" = SOME Encoding.Windows1252);
      check ("alias: ascii", fromLabel "ascii" = SOME Encoding.Windows1252);
      check ("alias: us-ascii", fromLabel "us-ascii" = SOME Encoding.Windows1252);
      check ("alias: x-cp1251", fromLabel "x-cp1251" = SOME Encoding.Windows1251);
      check ("alias: koi8-ru", fromLabel "koi8-ru" = SOME Encoding.Koi8U);
      check ("alias: utf-8 modern aliases",
             fromLabel "unicode11utf8" = SOME Encoding.Utf8 andalso
             fromLabel "unicode20utf8" = SOME Encoding.Utf8 andalso
             fromLabel "x-unicode20utf8" = SOME Encoding.Utf8);
      check ("alias: utf-16be unicodefffe",
             fromLabel "unicodefffe" = SOME Encoding.Utf16BE);
      check ("alias: utf-16le legacy aliases",
             fromLabel "csunicode" = SOME Encoding.Utf16LE andalso
             fromLabel "iso-10646-ucs-2" = SOME Encoding.Utf16LE andalso
             fromLabel "ucs-2" = SOME Encoding.Utf16LE andalso
             fromLabel "unicode" = SOME Encoding.Utf16LE andalso
             fromLabel "unicodefeff" = SOME Encoding.Utf16LE);

      (* Replacement aliases *)
      check ("replacement: csiso2022kr", fromLabel "csiso2022kr" = SOME Encoding.Replacement);
      check ("replacement: hz-gb-2312", fromLabel "hz-gb-2312" = SOME Encoding.Replacement);
      check ("replacement: iso-2022-cn", fromLabel "iso-2022-cn" = SOME Encoding.Replacement);
      check ("replacement: iso-2022-cn-ext", fromLabel "iso-2022-cn-ext" = SOME Encoding.Replacement);

      (* Unknown *)
      check ("unknown", fromLabel "ebcdic-cp-us" = NONE andalso fromLabel "" = NONE);

      (* Canonical name round-trips *)
      check ("all 40 canonical round-trip",
             List.all (fn enc => fromLabel (name enc) = SOME enc) allEncodings)
    end

  fun testBom () =
    let
      val u8 = Encoding.Utf8
      val sjis = Encoding.ShiftJis
    in
      (* sniffBom *)
      check ("bom utf8", Encoding.sniffBom (sliceOf [0xEF, 0xBB, 0xBF, 0x41]) = SOME (Encoding.BomUtf8, 3));
      check ("bom utf16be", Encoding.sniffBom (sliceOf [0xFE, 0xFF, 0x00, 0x41]) = SOME (Encoding.BomUtf16BE, 2));
      check ("bom utf16le", Encoding.sniffBom (sliceOf [0xFF, 0xFE, 0x41, 0x00]) = SOME (Encoding.BomUtf16LE, 2));
      check ("bom utf32be", Encoding.sniffBom (sliceOf [0x00, 0x00, 0xFE, 0xFF, 0x00]) = SOME (Encoding.BomUtf32BE, 4));
      check ("bom utf32le", Encoding.sniffBom (sliceOf [0xFF, 0xFE, 0x00, 0x00, 0x41]) = SOME (Encoding.BomUtf32LE, 4));
      check ("bom none", Encoding.sniffBom (sliceOf [0x41, 0x42, 0x43]) = NONE);
      check ("bom short", Encoding.sniffBom (sliceOf [0xEF, 0xBB]) = NONE);

      (* decodeWithBom *)
      check ("decodeWithBom u8",
             Encoding.decodeWithBom (sjis, bytes [0xEF, 0xBB, 0xBF, 0x48, 0x69]) = (Encoding.Utf8, "Hi"));
      check ("decodeWithBom utf16le override",
             Encoding.decodeWithBom (u8, bytes [0xFF, 0xFE, 0x41, 0x00, 0x42, 0x00]) = (Encoding.Utf16LE, "AB"));
      check ("decodeWithBom utf16be override",
             Encoding.decodeWithBom (u8, bytes [0xFE, 0xFF, 0x00, 0x41, 0x00, 0x42]) = (Encoding.Utf16BE, "AB"));
      check ("decodeWithBom fallback",
             Encoding.decodeWithBom (sjis, bytes [0x82, 0xA0]) = (sjis, "\227\129\130")) (* U+3042 *)
    end

  fun testSingleByte () =
    let
      val w1252 = Encoding.Windows1252
      val rep = Encoding.Replace
      val strict = Encoding.Strict
      val xuser = Encoding.XUserDefined
    in
      (* Windows-1252: WHATWG maps unassigned C1 bytes 0x81/8D/8F/90/9D to U+0081..U+009D *)
      check ("w1252 ascii", Encoding.decodeBytes (w1252, bytes [0x41, 0x42]) = "AB");
      check ("w1252 euro 0x80", Encoding.decodeBytes (w1252, bytes [0x80]) = "\226\130\172");
      check ("w1252 WHATWG C1 controls",
             Encoding.decodeBytesWith (w1252, strict, bytes [0x81, 0x8D, 0x8F, 0x90, 0x9D])
               = Utf8.implode [0x0081, 0x008D, 0x008F, 0x0090, 0x009D]);
      check ("other Windows code pages C1 controls",
             Encoding.decodeBytes (Encoding.Windows1250, bytes [0x81, 0x83, 0x88, 0x90, 0x98])
               = Utf8.implode [0x0081, 0x0083, 0x0088, 0x0090, 0x0098] andalso
             Encoding.decodeBytes (Encoding.Windows1251, bytes [0x98]) = Utf8.encode 0x0098 andalso
             Encoding.decodeBytes (Encoding.Windows1253, bytes [0x81, 0x9F])
               = Utf8.implode [0x0081, 0x009F] andalso
             Encoding.decodeBytes (Encoding.Windows1254, bytes [0x81, 0x9E])
               = Utf8.implode [0x0081, 0x009E] andalso
             Encoding.decodeBytes (Encoding.Windows1255, bytes [0x81, 0xCA])
               = Utf8.implode [0x0081, 0x05BA] andalso
             Encoding.decodeBytes (Encoding.Windows1257, bytes [0x81, 0x9F])
               = Utf8.implode [0x0081, 0x009F] andalso
             Encoding.decodeBytes (Encoding.Windows1258, bytes [0x81, 0x9E])
               = Utf8.implode [0x0081, 0x009E] andalso
             Encoding.decodeBytes (Encoding.Windows874, bytes [0x81, 0x9F])
               = Utf8.implode [0x0081, 0x009F]);
      (* Non-C1 unmapped single-byte holes still trigger Replace / Strict errors *)
      check ("w1253 unmapped 0xAA replace",
             Encoding.decodeBytesWith (Encoding.Windows1253, rep, bytes [0xAA]) = "\239\191\189");
      raisesEncoding ("w1253 unmapped 0xAA strict",
                      fn () => Encoding.decodeBytesWith (Encoding.Windows1253, strict, bytes [0xAA]));
      check ("w874 unmapped 0xDB replace",
             Encoding.decodeBytesWith (Encoding.Windows874, rep, bytes [0xDB]) = "\239\191\189");
      raisesEncoding ("w874 unmapped 0xDB strict",
                      fn () => Encoding.decodeBytesWith (Encoding.Windows874, strict, bytes [0xDB]));
      check ("iso8859-8 unmapped 0xA1 replace",
             Encoding.decodeBytesWith (Encoding.Iso8859_8, rep, bytes [0xA1]) = "\239\191\189");
      raisesEncoding ("iso8859-8 unmapped 0xA1 strict",
                      fn () => Encoding.decodeBytesWith (Encoding.Iso8859_8, strict, bytes [0xA1]));

      (* x-user-defined *)
      check ("xuser ascii", Encoding.decodeBytes (xuser, bytes [0x41]) = "A");
      check ("xuser 0x80 -> U+F780",
             Encoding.decodeBytes (xuser, bytes [0x80]) = Utf8.encode 0xF780);
      check ("xuser 0xFF -> U+F7FF",
             Encoding.decodeBytes (xuser, bytes [0xFF]) = Utf8.encode 0xF7FF);
      check ("xuser round-trip",
             Encoding.encodeStringWith (xuser, Encoding.EncodeFatal, Utf8.encode 0xF7A0) = bytes [0xA0])
    end

  fun testCjkDecoders () =
    let
      val rep = Encoding.Replace
    in
      (* GBK & GB18030 *)
      check ("gbk 2-byte nihao",
             Encoding.decodeBytesWith (Encoding.Gbk, rep, bytes [0xC4, 0xE3, 0xBA, 0xC3]) = "\228\189\160\229\165\189"); (* U+4F60 U+597D *)
      check ("gb18030 2-byte nihao",
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0xC4, 0xE3, 0xBA, 0xC3]) = "\228\189\160\229\165\189"); (* U+4F60 U+597D *)
      check ("gb18030 4-byte U+0080",
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0x81, 0x30, 0x81, 0x30]) = Utf8.encode 0x80);
      check ("gb18030 4-byte U+10000",
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0x90, 0x30, 0x81, 0x30]) = Utf8.encode 0x10000);
      check ("gb18030 euro 0x80",
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0x80]) = "\226\130\172");

      (* Big5 *)
      check ("big5 2-byte yi",
             Encoding.decodeBytesWith (Encoding.Big5, rep, bytes [0xA4, 0x40]) = "\228\184\128"); (* U+4E00 *)
      (* Big5 2-codepoint sequences *)
      check ("big5 ptr 1133 U+00CA U+0304",
             Encoding.decodeBytesWith (Encoding.Big5, rep, bytes [0x88, 0x62]) = Utf8.encode 0x00CA ^ Utf8.encode 0x0304);
      check ("big5 ptr 1135 U+00CA U+030C",
             Encoding.decodeBytesWith (Encoding.Big5, rep, bytes [0x88, 0x64]) = Utf8.encode 0x00CA ^ Utf8.encode 0x030C);
      check ("big5 ptr 1164 U+00EA U+0304",
             Encoding.decodeBytesWith (Encoding.Big5, rep, bytes [0x88, 0xA3]) = Utf8.encode 0x00EA ^ Utf8.encode 0x0304);
      check ("big5 ptr 1166 U+00EA U+030C",
             Encoding.decodeBytesWith (Encoding.Big5, rep, bytes [0x88, 0xA5]) = Utf8.encode 0x00EA ^ Utf8.encode 0x030C);

      (* Shift_JIS *)
      check ("shift_jis 2-byte a",
             Encoding.decodeBytesWith (Encoding.ShiftJis, rep, bytes [0x82, 0xA0]) = "\227\129\130");
      check ("shift_jis 0x80 -> U+0080",
             Encoding.decodeBytesWith (Encoding.ShiftJis, Encoding.Strict, bytes [0x80]) = Utf8.encode 0x0080);
      check ("shift_jis half-width katakana 0xA1",
             Encoding.decodeBytesWith (Encoding.ShiftJis, rep, bytes [0xA1]) = Utf8.encode 0xFF61);
      check ("shift_jis backslash 0x5C",
             Encoding.decodeBytesWith (Encoding.ShiftJis, rep, bytes [0x5C]) = String.str (Char.chr 0x5C));
      check ("shift_jis NEC-selected IBM ext 0xED,0x40 -> U+7E8A and 0xEE,0xFC -> U+FF02",
             Encoding.decodeBytes (Encoding.ShiftJis, bytes [0xED, 0x40, 0xEE, 0xFC])
               = Utf8.implode [0x7E8A, 0xFF02]);
      check ("shift_jis EUDC 0xF0,0x40 -> U+E000 and 0xF9,0xFC -> U+E757",
             Encoding.decodeBytes (Encoding.ShiftJis, bytes [0xF0, 0x40, 0xF9, 0xFC])
               = Utf8.implode [0xE000, 0xE757]);
      check ("shift_jis IBM ext 0xFA,0x40 -> U+2170 and 0xFC,0x4B -> U+9ED1",
             Encoding.decodeBytes (Encoding.ShiftJis, bytes [0xFA, 0x40, 0xFC, 0x4B])
               = Utf8.implode [0x2170, 0x9ED1]);

      (* EUC-JP *)
      check ("euc-jp 2-byte a",
             Encoding.decodeBytesWith (Encoding.EucJp, rep, bytes [0xA4, 0xA2]) = "\227\129\130");
      check ("euc-jp halfwidth katakana 0x8E,0xA1",
             Encoding.decodeBytesWith (Encoding.EucJp, rep, bytes [0x8E, 0xA1]) = Utf8.encode 0xFF61);
      check ("euc-jp jis0212 0x8F,0xB0,0xA1 -> U+4E02",
             Encoding.decodeBytes (Encoding.EucJp, bytes [0x8F, 0xB0, 0xA1]) = Utf8.encode 0x4E02);

      (* ISO-2022-JP *)
      check ("iso-2022-jp switch and text",
             Encoding.decodeBytesWith (Encoding.Iso2022Jp, rep,
                                       bytes [0x1B, 0x24, 0x42, 0x24, 0x22, 0x1B, 0x28, 0x42, 0x41]) = "\227\129\130A"); (* U+3042 A *)

      (* EUC-KR *)
      check ("euc-kr 2-byte ga",
             Encoding.decodeBytesWith (Encoding.EucKr, rep, bytes [0xB0, 0xA1]) = "\234\176\128") (* U+AC00 *)
    end

  fun testAntiXssAsciiSwallowing () =
    let
      val uFFFD = Utf8.encode 0xFFFD
      val rep = Encoding.Replace
      val strict = Encoding.Strict
      (* Feed 0x81 (lead byte) followed by "<script>" (0x3C is not a valid trail byte) *)
      val input = bytes [0x81, 0x3C, 0x73, 0x63, 0x72, 0x69, 0x70, 0x74, 0x3E]
    in
      (* Shift_JIS: 0x81 is lead, 0x3C is invalid trail -> emits U+FFFD and '<script>' *)
      check ("shift_jis anti-xss",
             Encoding.decodeBytesWith (Encoding.ShiftJis, rep, input) = uFFFD ^ "<script>");

      (* GBK: 0x81 is lead, 0x3C is invalid trail *)
      check ("gbk anti-xss",
             Encoding.decodeBytesWith (Encoding.Gbk, rep, input) = uFFFD ^ "<script>");

      (* Big5: 0x81 is lead, 0x3C is invalid trail *)
      check ("big5 anti-xss",
             Encoding.decodeBytesWith (Encoding.Big5, rep, input) = uFFFD ^ "<script>");

      (* EUC-KR: 0x81 is lead, 0x3C is invalid trail *)
      check ("euc-kr anti-xss",
             Encoding.decodeBytesWith (Encoding.EucKr, rep, input) = uFFFD ^ "<script>");

      (* EUC-JP: 0xA4 is lead, 0x3C is invalid trail *)
      check ("euc-jp anti-xss",
             Encoding.decodeBytesWith (Encoding.EucJp, rep, bytes [0xA4, 0x3C, 0x61]) = uFFFD ^ "<a");

      (* GB18030 4-byte candidate invalid 3rd byte: 0x81 0x30 <script> *)
      check ("gb18030 anti-xss 3rd byte",
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0x81, 0x30, 0x3C, 0x73, 0x63, 0x72, 0x69, 0x70, 0x74, 0x3E]) = uFFFD ^ "0<script>");

      (* GB18030 4-byte candidate invalid 4th byte: 0x81 0x30 0x81 <script> *)
      check ("gb18030 anti-xss 4th byte",
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0x81, 0x30, 0x81, 0x3C, 0x73, 0x63, 0x72, 0x69, 0x70, 0x74, 0x3E]) = uFFFD ^ "0" ^ uFFFD ^ "<script>");

      (* GB18030 truncated at EOF: WHATWG section 10.2.1 emits a single error *)
      check ("gb18030 eof 2-byte replace",
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0x81, 0x30]) = uFFFD);
      check ("gb18030 eof 3-byte replace",
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0x81, 0x30, 0x81]) = uFFFD);
      raisesEncoding ("gb18030 eof 2-byte strict",
                      fn () => Encoding.decodeBytesWith (Encoding.Gb18030, strict, bytes [0x81, 0x30]));
      raisesEncoding ("gb18030 eof 3-byte strict",
                      fn () => Encoding.decodeBytesWith (Encoding.Gb18030, strict, bytes [0x81, 0x30, 0x81]))
    end

  fun testChunkInvariance () =
    let
      val input = bytes [0xC4, 0xE3, 0xBA, 0xC3, 0x48, 0x65, 0x6C, 0x6C, 0x6F] (* U+4F60 U+597D Hello in GB18030 *)
      val whole = Encoding.decodeBytes (Encoding.Gb18030, input)

      fun decodeInChunks chunkSize =
        let
          val dec = Encoding.decoderWith (Encoding.Gb18030, Encoding.Replace)
          val total = Word8Vector.length input
          fun loop (offset, d, acc) =
            if offset >= total then
              String.concat (List.rev (Encoding.finishDecode d :: acc))
            else
              let
                val sz = Int.min (chunkSize, total - offset)
                val sl = Word8VectorSlice.slice (input, offset, SOME sz)
                val (str, d') = Encoding.decodeChunk (d, sl)
              in
                loop (offset + sz, d', str :: acc)
              end
        in
          loop (0, dec, [])
        end
    in
      check ("chunk sz 1", decodeInChunks 1 = whole);
      check ("chunk sz 2", decodeInChunks 2 = whole);
      check ("chunk sz 3", decodeInChunks 3 = whole);
      check ("chunk sz 5", decodeInChunks 5 = whole);
      check ("chunk sz 7", decodeInChunks 7 = whole)
    end

  fun testEncoders () =
    let
      val gbk = Encoding.Gbk
      val big5 = Encoding.Big5
      val sjis = Encoding.ShiftJis
      val fatal = Encoding.EncodeFatal
      val html = Encoding.EncodeHtmlNumeric
    in
      (* GBK encoding *)
      check ("gbk encode nihao",
             Encoding.encodeStringWith (gbk, fatal, "\228\189\160\229\165\189") = bytes [0xC4, 0xE3, 0xBA, 0xC3]);

      (* GBK unmappable in fatal mode *)
      raisesEncoding ("gbk unmappable fatal",
                      fn () => Encoding.encodeStringWith (gbk, fatal, Utf8.encode 0x1F600));

      (* GBK unmappable in HTML numeric mode *)
      check ("gbk unmappable html",
             Encoding.encodeStringWith (gbk, html, Utf8.encode 0x1F600) = bytes (List.map Char.ord (String.explode "&#128512;")));

      (* Ascii / Windows1252 unmappable in HTML numeric mode *)
      check ("ascii unmappable html",
             Encoding.encodeStringWith (Encoding.Ascii, html, "A" ^ Utf8.encode 0x1F600 ^ "B") =
             bytes (List.map Char.ord (String.explode "A&#128512;B")));
      check ("w1252 unmappable html",
             Encoding.encodeStringWith (Encoding.Windows1252, html, Utf8.encode 0x03BB) =
             bytes (List.map Char.ord (String.explode "&#955;")));

      (* Big5 WHATWG section 11.2.2 encoder: excludes HKSCS (< 5024), last-ptr for 6 chars, first-ptr otherwise *)
      raisesEncoding ("big5 encode rejects HKSCS-only U+3875",
                      fn () => Encoding.encodeStringWith (big5, fatal, Utf8.encode 0x3875));
      raisesEncoding ("big5 encode rejects 2-cp HKSCS U+00CA U+0304",
                      fn () => Encoding.encodeStringWith (big5, fatal, Utf8.encode 0x00CA ^ Utf8.encode 0x0304));
      check ("big5 encode last-pointer special 6 chars",
             Encoding.encodeStringWith (big5, fatal, Utf8.encode 0x2550) = bytes [0xF9, 0xF9] andalso
             Encoding.encodeStringWith (big5, fatal, Utf8.encode 0x255E) = bytes [0xF9, 0xE9] andalso
             Encoding.encodeStringWith (big5, fatal, Utf8.encode 0x2561) = bytes [0xF9, 0xEB] andalso
             Encoding.encodeStringWith (big5, fatal, Utf8.encode 0x256A) = bytes [0xF9, 0xEA] andalso
             Encoding.encodeStringWith (big5, fatal, Utf8.encode 0x5341) = bytes [0xA4, 0x51] andalso
             Encoding.encodeStringWith (big5, fatal, Utf8.encode 0x5345) = bytes [0xA4, 0xCA]);
      check ("big5 encode first-pointer duplicates & skips HKSCS duplicates",
             Encoding.encodeStringWith (big5, fatal, Utf8.encode 0x8005) = bytes [0xAA, 0xCC] andalso
             Encoding.encodeStringWith (big5, fatal, Utf8.encode 0x256D) = bytes [0xA2, 0x7E]);

      (* Shift_JIS encoding *)
      check ("shift_jis encode a, 0x80, yen, overline, minus sign, IBM ext",
             Encoding.encodeStringWith (sjis, fatal, "\227\129\130") = bytes [0x82, 0xA0] andalso
             Encoding.encodeStringWith (sjis, fatal, Utf8.encode 0x0080) = bytes [0x80] andalso
             Encoding.encodeStringWith (sjis, fatal, Utf8.encode 0x00A5) = bytes [0x5C] andalso
             Encoding.encodeStringWith (sjis, fatal, Utf8.encode 0x203E) = bytes [0x7E] andalso
             Encoding.encodeStringWith (sjis, fatal, Utf8.encode 0x2212) = bytes [0x81, 0x7C] andalso
             Encoding.encodeStringWith (sjis, fatal, Utf8.encode 0x2160) = bytes [0x87, 0x54] andalso
             Encoding.encodeStringWith (sjis, fatal, Utf8.encode 0x2170) = bytes [0xFA, 0x40] andalso
             Encoding.encodeStringWith (sjis, fatal, Utf8.encode 0x7E8A) = bytes [0xFA, 0x5C] andalso
             Encoding.encodeStringWith (sjis, fatal, Utf8.encode 0x9ED1) = bytes [0xFC, 0x4B]);
      raisesEncoding ("shift_jis encode rejects PUA U+E000",
                      fn () => Encoding.encodeStringWith (sjis, fatal, Utf8.encode 0xE000));

      (* EUC-JP encoding: U+2212 -> U+FF0D and NO JIS0212 encoding *)
      check ("euc-jp encode U+2212 -> 0xA1,0xDD",
             Encoding.encodeStringWith (Encoding.EucJp, fatal, Utf8.encode 0x2212) = bytes [0xA1, 0xDD]);
      raisesEncoding ("euc-jp encode rejects JIS0212-only U+4E02",
                      fn () => Encoding.encodeStringWith (Encoding.EucJp, fatal, Utf8.encode 0x4E02));

      (* GBK vs GB18030 encoder differences: U+20AC, U+E5E5, U+E7C7, U+3000 *)
      check ("gbk vs gb18030 euro and U+3000 and U+E7C7",
             Encoding.encodeStringWith (Encoding.Gbk, fatal, Utf8.encode 0x20AC) = bytes [0x80] andalso
             Encoding.encodeStringWith (Encoding.Gb18030, fatal, Utf8.encode 0x20AC) = bytes [0xA2, 0xE3] andalso
             Encoding.encodeStringWith (Encoding.Gb18030, fatal, Utf8.encode 0x3000) = bytes [0xA1, 0xA1] andalso
             Encoding.encodeStringWith (Encoding.Gbk, fatal, Utf8.encode 0x3000) = bytes [0xA1, 0xA1] andalso
             Encoding.encodeStringWith (Encoding.Gb18030, fatal, Utf8.encode 0xE7C7) = bytes [0x81, 0x35, 0xF4, 0x37] andalso
             Encoding.decodeBytes (Encoding.Gb18030, bytes [0x81, 0x35, 0xF4, 0x37]) = Utf8.encode 0xE7C7 andalso
             Encoding.decodeBytes (Encoding.Gb18030, bytes [0xA8, 0xBC]) = Utf8.encode 0x1E3F);
      raisesEncoding ("gbk rejects U+E5E5",
                      fn () => Encoding.encodeStringWith (Encoding.Gbk, fatal, Utf8.encode 0xE5E5));
      raisesEncoding ("gb18030 rejects U+E5E5",
                      fn () => Encoding.encodeStringWith (Encoding.Gb18030, fatal, Utf8.encode 0xE5E5));

      (* UTF-16LE / BE *)
      check ("utf-16le encode AB",
             Encoding.encodeStringWith (Encoding.Utf16LE, fatal, "AB") = bytes [0x41, 0x00, 0x42, 0x00]);
      check ("utf-16be encode AB",
             Encoding.encodeStringWith (Encoding.Utf16BE, fatal, "AB") = bytes [0x00, 0x41, 0x00, 0x42])
    end

  fun testGb18030RangesAndCjkPrepend () =
    let
      val r = Utf8.encode 0xFFFD
      val rep = Encoding.Replace
      val strict = Encoding.Strict
    in
      (* GB18030 4-byte boundary & unassigned gap (39420..188999) and >1237575 *)
      check ("gb18030 ptr 39419 -> U+FFFF",
             Encoding.decodeBytes (Encoding.Gb18030, bytes [0x84, 0x31, 0xA4, 0x39]) = Utf8.encode 0xFFFF);
      check ("gb18030 ptr 39420 gap -> single U+FFFD",
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0x84, 0x31, 0xA5, 0x30]) = r);
      raisesEncoding ("gb18030 ptr 39420 gap strict",
                      fn () => Encoding.decodeBytesWith (Encoding.Gb18030, strict, bytes [0x84, 0x31, 0xA5, 0x30]));
      check ("gb18030 ptr 188999 gap -> single U+FFFD",
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0x8F, 0x39, 0xFE, 0x39]) = r);
      check ("gb18030 ptr 1237575 -> U+10FFFF",
             Encoding.decodeBytes (Encoding.Gb18030, bytes [0xE3, 0x32, 0x9A, 0x35]) = Utf8.encode 0x10FFFF);
      check ("gb18030 ptr 1237576 overflow -> single U+FFFD",
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0xE3, 0x32, 0x9A, 0x36]) = r);
      (* Invalid 4th byte restores b2, b3, b: 0x81 0x30 0x81 0x41 -> U+FFFD "0" U+4E04 *)
      check ("gb18030 invalid 4th byte restores b2 b3 b",
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0x81, 0x30, 0x81, 0x41])
               = r ^ "0" ^ Utf8.encode 0x4E04);

      (* Non-ASCII invalid/unassigned trail bytes MUST NOT be prepended in CJK decoders *)
      check ("gb18030 non-ASCII invalid trail 0xFF not prepended",
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0x81, 0xFF]) = r andalso
             Encoding.decodeBytesWith (Encoding.Gb18030, rep, bytes [0x81, 0x7F]) = r ^ "\127");
      check ("big5 non-ASCII unassigned/invalid trail not prepended",
             Encoding.decodeBytesWith (Encoding.Big5, rep, bytes [0x81, 0x40]) = r ^ "@" andalso
             Encoding.decodeBytesWith (Encoding.Big5, rep, bytes [0x81, 0xA4, 0x40]) = r ^ "@" andalso
             Encoding.decodeBytesWith (Encoding.Big5, rep, bytes [0x81, 0x80]) = r);
      check ("shift_jis non-ASCII unassigned/invalid trail not prepended",
             Encoding.decodeBytesWith (Encoding.ShiftJis, rep, bytes [0x81, 0x7F]) = r ^ "\127" andalso
             Encoding.decodeBytesWith (Encoding.ShiftJis, rep, bytes [0x81, 0xFF]) = r andalso
             Encoding.decodeBytesWith (Encoding.ShiftJis, rep, bytes [0x81, 0xAD, 0x41]) = r ^ "A" andalso
             Encoding.decodeBytesWith (Encoding.ShiftJis, rep, bytes [0x82, 0x40]) = r ^ "@");
      check ("euc-jp prepend rules for 0x8E, 0x8F, jis0208, jis0212",
             Encoding.decodeBytesWith (Encoding.EucJp, rep, bytes [0x8E, 0x41]) = r ^ "A" andalso
             Encoding.decodeBytesWith (Encoding.EucJp, rep, bytes [0x8E, 0xE0]) = r andalso
             Encoding.decodeBytesWith (Encoding.EucJp, rep, bytes [0x8F, 0x41]) = r ^ "A" andalso
             Encoding.decodeBytesWith (Encoding.EucJp, rep, bytes [0x8F, 0x80]) = r andalso
             Encoding.decodeBytesWith (Encoding.EucJp, rep, bytes [0x8F, 0xA1, 0xA1]) = r andalso
             Encoding.decodeBytesWith (Encoding.EucJp, rep, bytes [0x8F, 0xA1, 0x41]) = r ^ "A" andalso
             Encoding.decodeBytesWith (Encoding.EucJp, rep, bytes [0x8F, 0xA1, 0x80]) = r andalso
             Encoding.decodeBytesWith (Encoding.EucJp, rep, bytes [0xA2, 0xAF, 0xA4, 0xA2]) = r ^ "\227\129\130");
      check ("euc-kr non-ASCII unassigned/invalid trail not prepended",
             Encoding.decodeBytesWith (Encoding.EucKr, rep, bytes [0x81, 0x40]) = r ^ "@" andalso
             Encoding.decodeBytesWith (Encoding.EucKr, rep, bytes [0x81, 0xFF]) = r andalso
             Encoding.decodeBytesWith (Encoding.EucKr, rep, bytes [0xC7, 0x41]) = r ^ "A" andalso
             Encoding.decodeBytesWith (Encoding.EucKr, rep, bytes [0xC9, 0xA1, 0xB0, 0xA1]) = r ^ "\234\176\128")
    end

  fun testIso2022JpStateMachine () =
    let
      val r = Utf8.encode 0xFFFD
      val rep = Encoding.Replace
      val strict = Encoding.Strict
      val fatal = Encoding.EncodeFatal
      val html = Encoding.EncodeHtmlNumeric

      fun stream1 raw =
        let
          val n = Word8Vector.length raw
          fun go (i, d, acc) =
            if i >= n then String.concat (List.rev (Encoding.finishDecode d :: acc))
            else
              let val (c, d') = Encoding.decodeChunk (d, Word8VectorSlice.slice (raw, i, SOME 1))
              in go (i + 1, d', c :: acc) end
        in
          go (0, Encoding.decoderWith (Encoding.Iso2022Jp, rep), [])
        end

      fun checkBoth (label, rawList, expected) =
        let val raw = bytes rawList
        in
          check (label ^ " (whole)", Encoding.decodeBytesWith (Encoding.Iso2022Jp, rep, raw) = expected);
          check (label ^ " (1-byte)", stream1 raw = expected)
        end
    in
      (* Decoder: 0x0E and 0x0F rejected in ASCII and Roman *)
      checkBoth ("iso2022jp 0x0E/0x0F rejected in ASCII", [0x41, 0x0E, 0x0F, 0x42], "A" ^ r ^ r ^ "B");
      raisesEncoding ("iso2022jp 0x0E strict",
                      fn () => Encoding.decodeBytesWith (Encoding.Iso2022Jp, strict, bytes [0x0E]));
      checkBoth ("iso2022jp 0x0E rejected in Roman", [0x1B, 0x28, 0x4A, 0x5C, 0x0E, 0x7E],
                 Utf8.encode 0x00A5 ^ r ^ Utf8.encode 0x203E);

      (* Decoder: consecutive empty escapes emit error via output flag *)
      checkBoth ("iso2022jp consecutive empty escapes", [0x1B, 0x24, 0x42, 0x1B, 0x28, 0x42], r);
      raisesEncoding ("iso2022jp consecutive empty escapes strict",
                      fn () => Encoding.decodeBytesWith (Encoding.Iso2022Jp, strict,
                                                         bytes [0x1B, 0x24, 0x42, 0x1B, 0x28, 0x42]));

      (* Decoder: 0x0A in LeadByte is error, stays in JIS0208 *)
      checkBoth ("iso2022jp 0x0A in LeadByte is error",
                 [0x1B, 0x24, 0x42, 0x0A, 0x24, 0x22], r ^ "\227\129\130");

      (* Decoder: ESC inside TrailByte emits error and enters EscapeStart *)
      checkBoth ("iso2022jp ESC in TrailByte",
                 [0x1B, 0x24, 0x42, 0x24, 0x1B, 0x28, 0x42, 0x41], r ^ "A");

      (* Decoder: invalid Escape third byte restores lead and byte *)
      checkBoth ("iso2022jp ESC ( X restores ( and X", [0x1B, 0x28, 0x58], r ^ "(X");
      checkBoth ("iso2022jp ESC $ X restores $ and X", [0x1B, 0x24, 0x58], r ^ "$X");
      checkBoth ("iso2022jp double ESC recovers", [0x1B, 0x1B, 0x24, 0x42, 0x24, 0x22], r ^ "\227\129\130");

      (* Decoder: truncated Escape at EOF restores lead per WHATWG *)
      checkBoth ("iso2022jp EOF after ESC (", [0x1B, 0x28], r ^ "(");
      checkBoth ("iso2022jp EOF after ESC $ in LeadByte", [0x1B, 0x24, 0x42, 0x1B, 0x24], r ^ r);
      checkBoth ("iso2022jp EOF after ESC ( in Katakana",
                 [0x1B, 0x28, 0x49, 0x1B, 0x28], r ^ Utf8.encode 0xFF68);
      raisesEncoding ("iso2022jp EOF after ESC ( strict",
                      fn () => Encoding.decodeBytesWith (Encoding.Iso2022Jp, strict, bytes [0x1B, 0x28]));

      (* Encoder: security rejection of U+000E, U+000F, U+001B *)
      raisesEncoding ("iso2022jp encode rejects 0x0E fatal",
                      fn () => Encoding.encodeStringWith (Encoding.Iso2022Jp, fatal, "\014"));
      raisesEncoding ("iso2022jp encode rejects 0x0F fatal",
                      fn () => Encoding.encodeStringWith (Encoding.Iso2022Jp, fatal, "\015"));
      raisesEncoding ("iso2022jp encode rejects 0x1B fatal",
                      fn () => Encoding.encodeStringWith (Encoding.Iso2022Jp, fatal, "\027"));
      check ("iso2022jp encode 0x0E/0x0F/0x1B html numeric emits &#65533;",
             Encoding.encodeStringWith (Encoding.Iso2022Jp, html, "\014\015\027")
               = Byte.stringToBytes "&#65533;&#65533;&#65533;");

      (* Encoder: stateful JIS0208, Roman, Katakana, U+2212, and ASCII return before HTML numeric *)
      check ("iso2022jp stateful encode 3 kana",
             Encoding.encodeStringWith (Encoding.Iso2022Jp, fatal, Utf8.implode [0x3042, 0x3044, 0x3046])
               = bytes [0x1B, 0x24, 0x42, 0x24, 0x22, 0x24, 0x24, 0x24, 0x26, 0x1B, 0x28, 0x42]);
      check ("iso2022jp stateful Roman encode + backslash switch to ASCII",
             Encoding.encodeStringWith (Encoding.Iso2022Jp, fatal, Utf8.encode 0x00A5 ^ "a\\")
               = bytes [0x1B, 0x28, 0x4A, 0x5C, 0x61, 0x1B, 0x28, 0x42, 0x5C]);
      check ("iso2022jp encode half-width katakana & U+2212",
             Encoding.encodeStringWith (Encoding.Iso2022Jp, fatal, Utf8.implode [0xFF71, 0xFF9E, 0xFF9F, 0x2212])
               = bytes [0x1B, 0x24, 0x42, 0x25, 0x22, 0x21, 0x2B, 0x21, 0x2C, 0x21, 0x5D, 0x1B, 0x28, 0x42]);
      check ("iso2022jp switches to ASCII before HTML numeric after kanji",
             let
               val encoded = Encoding.encodeStringWith (Encoding.Iso2022Jp, html, Utf8.implode [0x3042, 0x1F600])
               val decoded = Encoding.decodeBytes (Encoding.Iso2022Jp, encoded)
             in
               decoded = Utf8.encode 0x3042 ^ "&#128512;"
             end)
    end

  val tests =
    Test.describe "encoding/whatwg"
      [Test.it "labels" testLabels,
       Test.it "bom" testBom,
       Test.it "single-byte" testSingleByte,
       Test.it "cjk-decoders" testCjkDecoders,
       Test.it "anti-xss" testAntiXssAsciiSwallowing,
       Test.it "chunk-invariance" testChunkInvariance,
       Test.it "encoders" testEncoders,
       Test.it "gb18030-ranges-and-cjk-prepend" testGb18030RangesAndCjkPrepend,
       Test.it "iso2022jp-state-machine" testIso2022JpStateMachine]
end

structure WhatwgSuiteMain = Main (struct val name = "encoding/whatwg" val tests = WhatwgSuite.tests end)
val () = WhatwgSuiteMain.main ()
