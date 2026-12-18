(* libraries: test/unit encoding unicode *)
(* WHATWG Encoding Standard compliance test suite *)
structure WhatwgSuite =
struct
  val check = Expect.that
  fun bytes xs = Word8Vector.fromList (List.map Word8.fromInt xs)
  fun sliceOf xs = Word8VectorSlice.full (bytes xs)

  fun raisesEncoding (label, f) =
    Expect.raises (label, fn WhatwgEncoding.WhatwgEncodingError _ => true | _ => false, f)

  val allEncodings =
    [WhatwgEncoding.Utf8,
     WhatwgEncoding.Ibm866,
     WhatwgEncoding.Iso8859_2, WhatwgEncoding.Iso8859_3, WhatwgEncoding.Iso8859_4,
     WhatwgEncoding.Iso8859_5, WhatwgEncoding.Iso8859_6, WhatwgEncoding.Iso8859_7,
     WhatwgEncoding.Iso8859_8, WhatwgEncoding.Iso8859_8I, WhatwgEncoding.Iso8859_10,
     WhatwgEncoding.Iso8859_13, WhatwgEncoding.Iso8859_14, WhatwgEncoding.Iso8859_15,
     WhatwgEncoding.Iso8859_16,
     WhatwgEncoding.Koi8R, WhatwgEncoding.Koi8U, WhatwgEncoding.Macintosh,
     WhatwgEncoding.Windows874,
     WhatwgEncoding.Windows1250, WhatwgEncoding.Windows1251, WhatwgEncoding.Windows1252,
     WhatwgEncoding.Windows1253, WhatwgEncoding.Windows1254, WhatwgEncoding.Windows1255,
     WhatwgEncoding.Windows1256, WhatwgEncoding.Windows1257, WhatwgEncoding.Windows1258,
     WhatwgEncoding.XMacCyrillic,
     WhatwgEncoding.Gbk, WhatwgEncoding.Gb18030, WhatwgEncoding.Big5,
     WhatwgEncoding.EucJp, WhatwgEncoding.Iso2022Jp, WhatwgEncoding.ShiftJis,
     WhatwgEncoding.EucKr,
     WhatwgEncoding.Replacement, WhatwgEncoding.Utf16BE, WhatwgEncoding.Utf16LE,
     WhatwgEncoding.XUserDefined]

  fun testLabels () =
    let
      val fromLabel = WhatwgEncoding.fromLabel
      val name = WhatwgEncoding.name
    in
      (* Canonical names *)
      check ("utf-8", fromLabel "utf-8" = SOME WhatwgEncoding.Utf8);
      check ("gbk", fromLabel "gbk" = SOME WhatwgEncoding.Gbk);
      check ("gb18030", fromLabel "gb18030" = SOME WhatwgEncoding.Gb18030);
      check ("big5", fromLabel "big5" = SOME WhatwgEncoding.Big5);
      check ("shift_jis", fromLabel "shift_jis" = SOME WhatwgEncoding.ShiftJis);
      check ("euc-jp", fromLabel "euc-jp" = SOME WhatwgEncoding.EucJp);
      check ("iso-2022-jp", fromLabel "iso-2022-jp" = SOME WhatwgEncoding.Iso2022Jp);
      check ("euc-kr", fromLabel "euc-kr" = SOME WhatwgEncoding.EucKr);
      check ("windows-1252", fromLabel "windows-1252" = SOME WhatwgEncoding.Windows1252);
      check ("replacement", fromLabel "replacement" = SOME WhatwgEncoding.Replacement);

      (* Case insensitivity *)
      check ("case: UTF-8", fromLabel "UTF-8" = SOME WhatwgEncoding.Utf8);
      check ("case: Shift_JIS", fromLabel "Shift_JIS" = SOME WhatwgEncoding.ShiftJis);
      check ("case: EUC-KR", fromLabel "EUC-KR" = SOME WhatwgEncoding.EucKr);
      check ("case: BiG5", fromLabel "BiG5" = SOME WhatwgEncoding.Big5);
      check ("case: GbK", fromLabel "GbK" = SOME WhatwgEncoding.Gbk);

      (* Whitespace stripping *)
      check ("whitespace", fromLabel "  \t\r\nutf-8  \t " = SOME WhatwgEncoding.Utf8);
      check ("whitespace shift_jis", fromLabel "\n\tshift_jis \r" = SOME WhatwgEncoding.ShiftJis);

      (* Aliases *)
      check ("alias: sjis", fromLabel "sjis" = SOME WhatwgEncoding.ShiftJis);
      check ("alias: windows-31j", fromLabel "windows-31j" = SOME WhatwgEncoding.ShiftJis);
      check ("alias: ms_kanji", fromLabel "ms_kanji" = SOME WhatwgEncoding.ShiftJis);
      check ("alias: korean", fromLabel "korean" = SOME WhatwgEncoding.EucKr);
      check ("alias: windows-949", fromLabel "windows-949" = SOME WhatwgEncoding.EucKr);
      check ("alias: latin1", fromLabel "latin1" = SOME WhatwgEncoding.Windows1252);
      check ("alias: ascii", fromLabel "ascii" = SOME WhatwgEncoding.Windows1252);
      check ("alias: us-ascii", fromLabel "us-ascii" = SOME WhatwgEncoding.Windows1252);
      check ("alias: x-cp1251", fromLabel "x-cp1251" = SOME WhatwgEncoding.Windows1251);

      (* Replacement aliases *)
      check ("replacement: csiso2022kr", fromLabel "csiso2022kr" = SOME WhatwgEncoding.Replacement);
      check ("replacement: hz-gb-2312", fromLabel "hz-gb-2312" = SOME WhatwgEncoding.Replacement);
      check ("replacement: iso-2022-cn", fromLabel "iso-2022-cn" = SOME WhatwgEncoding.Replacement);
      check ("replacement: iso-2022-cn-ext", fromLabel "iso-2022-cn-ext" = SOME WhatwgEncoding.Replacement);

      (* Unknown *)
      check ("unknown", fromLabel "ebcdic-cp-us" = NONE andalso fromLabel "" = NONE);

      (* Canonical name round-trips *)
      check ("all 40 canonical round-trip",
             List.all (fn enc => fromLabel (name enc) = SOME enc) allEncodings)
    end

  fun testBom () =
    let
      val u8 = WhatwgEncoding.Utf8
      val sjis = WhatwgEncoding.ShiftJis
    in
      (* sniffBom *)
      check ("bom utf8", WhatwgEncoding.sniffBom (sliceOf [0xEF, 0xBB, 0xBF, 0x41]) = SOME (WhatwgEncoding.Utf8, 3));
      check ("bom utf16be", WhatwgEncoding.sniffBom (sliceOf [0xFE, 0xFF, 0x00, 0x41]) = SOME (WhatwgEncoding.Utf16BE, 2));
      check ("bom utf16le", WhatwgEncoding.sniffBom (sliceOf [0xFF, 0xFE, 0x41, 0x00]) = SOME (WhatwgEncoding.Utf16LE, 2));
      check ("bom none", WhatwgEncoding.sniffBom (sliceOf [0x41, 0x42, 0x43]) = NONE);
      check ("bom short", WhatwgEncoding.sniffBom (sliceOf [0xEF, 0xBB]) = NONE);

      (* decodeWithBom *)
      check ("decodeWithBom u8",
             WhatwgEncoding.decodeWithBom (sjis, bytes [0xEF, 0xBB, 0xBF, 0x48, 0x69]) = (WhatwgEncoding.Utf8, "Hi"));
      check ("decodeWithBom utf16le override",
             WhatwgEncoding.decodeWithBom (u8, bytes [0xFF, 0xFE, 0x41, 0x00, 0x42, 0x00]) = (WhatwgEncoding.Utf16LE, "AB"));
      check ("decodeWithBom utf16be override",
             WhatwgEncoding.decodeWithBom (u8, bytes [0xFE, 0xFF, 0x00, 0x41, 0x00, 0x42]) = (WhatwgEncoding.Utf16BE, "AB"));
      check ("decodeWithBom fallback",
             WhatwgEncoding.decodeWithBom (sjis, bytes [0x82, 0xA0]) = (sjis, "\227\129\130")) (* あ *)
    end

  fun testSingleByte () =
    let
      val w1252 = WhatwgEncoding.Windows1252
      val rep = WhatwgEncoding.Replace
      val fatal = WhatwgEncoding.Fatal
      val xuser = WhatwgEncoding.XUserDefined
    in
      (* Windows-1252 *)
      check ("w1252 ascii", WhatwgEncoding.decodeBytes (w1252, bytes [0x41, 0x42]) = "AB");
      check ("w1252 euro 0x80", WhatwgEncoding.decodeBytes (w1252, bytes [0x80]) = "\226\130\172"); (* € *)
      check ("w1252 unmapped 0x81 replace",
             WhatwgEncoding.decodeBytesWith (w1252, rep, bytes [0x81]) = "\239\191\189");
      raisesEncoding ("w1252 unmapped 0x81 fatal",
                      fn () => WhatwgEncoding.decodeBytesWith (w1252, fatal, bytes [0x81]));

      (* x-user-defined *)
      check ("xuser ascii", WhatwgEncoding.decodeBytes (xuser, bytes [0x41]) = "A");
      check ("xuser 0x80 -> U+F780",
             WhatwgEncoding.decodeBytes (xuser, bytes [0x80]) = Utf8.encode 0xF780);
      check ("xuser 0xFF -> U+F7FF",
             WhatwgEncoding.decodeBytes (xuser, bytes [0xFF]) = Utf8.encode 0xF7FF);
      check ("xuser round-trip",
             WhatwgEncoding.encodeString (xuser, WhatwgEncoding.EncodeFatal, Utf8.encode 0xF7A0) = bytes [0xA0])
    end

  fun testCjkDecoders () =
    let
      val rep = WhatwgEncoding.Replace
    in
      (* GBK & GB18030 *)
      check ("gbk 2-byte nihao",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Gbk, bytes [0xC4, 0xE3, 0xBA, 0xC3]) = "\228\189\160\229\165\189"); (* 你好 *)
      check ("gb18030 2-byte nihao",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Gb18030, bytes [0xC4, 0xE3, 0xBA, 0xC3]) = "\228\189\160\229\165\189"); (* 你好 *)
      check ("gb18030 4-byte U+0080",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Gb18030, bytes [0x81, 0x30, 0x81, 0x30]) = Utf8.encode 0x80);
      check ("gb18030 4-byte U+10000",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Gb18030, bytes [0x90, 0x30, 0x81, 0x30]) = Utf8.encode 0x10000);
      check ("gb18030 euro 0x80",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Gb18030, bytes [0x80]) = "\226\130\172");

      (* Big5 *)
      check ("big5 2-byte yi",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Big5, bytes [0xA4, 0x40]) = "\228\184\128"); (* 一 *)
      (* Big5 2-codepoint sequences *)
      check ("big5 ptr 1133 U+00CA U+0304",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Big5, bytes [0x88, 0x62]) = Utf8.encode 0x00CA ^ Utf8.encode 0x0304);
      check ("big5 ptr 1135 U+00CA U+030C",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Big5, bytes [0x88, 0x64]) = Utf8.encode 0x00CA ^ Utf8.encode 0x030C);
      check ("big5 ptr 1164 U+00EA U+0304",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Big5, bytes [0x88, 0xA3]) = Utf8.encode 0x00EA ^ Utf8.encode 0x0304);
      check ("big5 ptr 1166 U+00EA U+030C",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Big5, bytes [0x88, 0xA5]) = Utf8.encode 0x00EA ^ Utf8.encode 0x030C);

      (* Shift_JIS *)
      check ("shift_jis 2-byte a",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.ShiftJis, bytes [0x82, 0xA0]) = "\227\129\130"); (* あ *)
      check ("shift_jis half-width katakana 0xA1",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.ShiftJis, bytes [0xA1]) = Utf8.encode 0xFF61);
      check ("shift_jis backslash 0x5C",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.ShiftJis, bytes [0x5C]) = String.str (Char.chr 0x5C));
      check ("shift_jis PUA 0xED,0x40 -> U+E000",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.ShiftJis, bytes [0xED, 0x40]) = Utf8.encode 0xE000);

      (* EUC-JP *)
      check ("euc-jp 2-byte a",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.EucJp, bytes [0xA4, 0xA2]) = "\227\129\130"); (* あ *)
      check ("euc-jp halfwidth katakana 0x8E,0xA1",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.EucJp, bytes [0x8E, 0xA1]) = Utf8.encode 0xFF61);

      (* ISO-2022-JP *)
      check ("iso-2022-jp switch and text",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Iso2022Jp,
                                         bytes [0x1B, 0x24, 0x42, 0x24, 0x22, 0x1B, 0x28, 0x42, 0x41]) = "\227\129\130A"); (* あA *)

      (* EUC-KR *)
      check ("euc-kr 2-byte ga",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.EucKr, bytes [0xB0, 0xA1]) = "\234\176\128") (* 가 *)
    end

  fun testAntiXssAsciiSwallowing () =
    let
      val uFFFD = Utf8.encode 0xFFFD
      (* Feed 0x81 (lead byte) followed by "<script>" (0x3C is not a valid trail byte) *)
      val input = bytes [0x81, 0x3C, 0x73, 0x63, 0x72, 0x69, 0x70, 0x74, 0x3E]
    in
      (* Shift_JIS: 0x81 is lead, 0x3C is invalid trail -> emits U+FFFD and '<script>' *)
      check ("shift_jis anti-xss",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.ShiftJis, input) = uFFFD ^ "<script>");

      (* GBK: 0x81 is lead, 0x3C is invalid trail *)
      check ("gbk anti-xss",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Gbk, input) = uFFFD ^ "<script>");

      (* Big5: 0x81 is lead, 0x3C is invalid trail *)
      check ("big5 anti-xss",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Big5, input) = uFFFD ^ "<script>");

      (* EUC-KR: 0x81 is lead, 0x3C is invalid trail *)
      check ("euc-kr anti-xss",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.EucKr, input) = uFFFD ^ "<script>");

      (* EUC-JP: 0xA4 is lead, 0x3C is invalid trail *)
      check ("euc-jp anti-xss",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.EucJp, bytes [0xA4, 0x3C, 0x61]) = uFFFD ^ "<a");

      (* GB18030 4-byte candidate invalid 3rd byte: 0x81 0x30 <script> *)
      check ("gb18030 anti-xss 3rd byte",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Gb18030, bytes [0x81, 0x30, 0x3C, 0x73, 0x63, 0x72, 0x69, 0x70, 0x74, 0x3E]) = uFFFD ^ "0<script>");

      (* GB18030 4-byte candidate invalid 4th byte: 0x81 0x30 0x81 <script> *)
      check ("gb18030 anti-xss 4th byte",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Gb18030, bytes [0x81, 0x30, 0x81, 0x3C, 0x73, 0x63, 0x72, 0x69, 0x70, 0x74, 0x3E]) = uFFFD ^ "0" ^ uFFFD ^ "<script>");

      (* GB18030 truncated at EOF with pending 2nd/3rd bytes *)
      check ("gb18030 eof 2-byte replace",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Gb18030, bytes [0x81, 0x30]) = uFFFD ^ "0");
      check ("gb18030 eof 3-byte replace",
             WhatwgEncoding.decodeBytes (WhatwgEncoding.Gb18030, bytes [0x81, 0x30, 0x81]) = uFFFD ^ "0" ^ uFFFD);
      raisesEncoding ("gb18030 eof 2-byte fatal",
                      fn () => WhatwgEncoding.decodeBytesWith (WhatwgEncoding.Gb18030, WhatwgEncoding.Fatal, bytes [0x81, 0x30]));
      raisesEncoding ("gb18030 eof 3-byte fatal",
                      fn () => WhatwgEncoding.decodeBytesWith (WhatwgEncoding.Gb18030, WhatwgEncoding.Fatal, bytes [0x81, 0x30, 0x81]))
    end

  fun testChunkInvariance () =
    let
      val input = bytes [0xC4, 0xE3, 0xBA, 0xC3, 0x48, 0x65, 0x6C, 0x6C, 0x6F] (* 你好Hello in GB18030 *)
      val whole = WhatwgEncoding.decodeBytes (WhatwgEncoding.Gb18030, input)

      fun decodeInChunks chunkSize =
        let
          val dec = WhatwgEncoding.decoderWith (WhatwgEncoding.Gb18030, WhatwgEncoding.Replace)
          val total = Word8Vector.length input
          fun loop (offset, d, acc) =
            if offset >= total then
              String.concat (List.rev (WhatwgEncoding.finishDecode d :: acc))
            else
              let
                val sz = Int.min (chunkSize, total - offset)
                val sl = Word8VectorSlice.slice (input, offset, SOME sz)
                val (str, d') = WhatwgEncoding.decodeChunk (d, sl)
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
      val gbk = WhatwgEncoding.Gbk
      val big5 = WhatwgEncoding.Big5
      val sjis = WhatwgEncoding.ShiftJis
      val fatal = WhatwgEncoding.EncodeFatal
      val html = WhatwgEncoding.EncodeHtmlNumeric
    in
      (* GBK encoding *)
      check ("gbk encode nihao",
             WhatwgEncoding.encodeString (gbk, fatal, "\228\189\160\229\165\189") = bytes [0xC4, 0xE3, 0xBA, 0xC3]);

      (* GBK unmappable in fatal mode *)
      raisesEncoding ("gbk unmappable fatal",
                      fn () => WhatwgEncoding.encodeString (gbk, fatal, Utf8.encode 0x1F600));

      (* GBK unmappable in HTML numeric mode *)
      check ("gbk unmappable html",
             WhatwgEncoding.encodeString (gbk, html, Utf8.encode 0x1F600) = bytes (List.map Char.ord (String.explode "&#128512;")));

      (* Big5 2-codepoint encoding *)
      check ("big5 encode 2-cp ptr 1133",
             WhatwgEncoding.encodeString (big5, fatal, Utf8.encode 0x00CA ^ Utf8.encode 0x0304) = bytes [0x88, 0x62]);

      (* Shift_JIS encoding *)
      check ("shift_jis encode a",
             WhatwgEncoding.encodeString (sjis, fatal, "\227\129\130") = bytes [0x82, 0xA0]);
      check ("shift_jis encode yen",
             WhatwgEncoding.encodeString (sjis, fatal, Utf8.encode 0x00A5) = bytes [0x5C]);

      (* UTF-16LE / BE *)
      check ("utf-16le encode AB",
             WhatwgEncoding.encodeString (WhatwgEncoding.Utf16LE, fatal, "AB") = bytes [0x41, 0x00, 0x42, 0x00]);
      check ("utf-16be encode AB",
             WhatwgEncoding.encodeString (WhatwgEncoding.Utf16BE, fatal, "AB") = bytes [0x00, 0x41, 0x00, 0x42])
    end

  val tests =
    Test.describe "encoding/whatwg"
      [Test.it "labels" testLabels,
       Test.it "bom" testBom,
       Test.it "single-byte" testSingleByte,
       Test.it "cjk-decoders" testCjkDecoders,
       Test.it "anti-xss" testAntiXssAsciiSwallowing,
       Test.it "chunk-invariance" testChunkInvariance,
       Test.it "encoders" testEncoders]
end

structure WhatwgSuiteMain = Main (struct val name = "encoding/whatwg" val tests = WhatwgSuite.tests end)
val () = WhatwgSuiteMain.main ()
