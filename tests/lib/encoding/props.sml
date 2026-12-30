(* libraries: test/unit random unicode encoding *)
(* Encoding: property-style random round-trip and arbitrary chunk-split tests
   across all Unicode and single-byte schemes. *)
structure EncodingProps =
struct
  val check = Expect.that

  fun drawString (g, maxLen, asciiOnly) =
    let
      val (n, g) = Random.int (0, maxLen) g
      fun go (0, g, acc) = (Utf8.implode (List.rev acc), g)
        | go (k, g, acc) =
            if asciiOnly then
              let val (c, g) = Random.int (0, 0x7F) g
              in go (k - 1, g, c :: acc) end
            else
              let
                val (band, g) = Random.int (0, 4) g
                val (c, g) =
                  case band of
                    0 => Random.int (0, 0x7F) g
                  | 1 => Random.int (0x80, 0x7FF) g
                  | 2 => Random.int (0x800, 0xD7FF) g
                  | 3 => Random.int (0xE000, 0xFFFF) g
                  | _ => Random.int (0x10000, 0x10FFFF) g
              in
                go (k - 1, g, c :: acc)
              end
    in
      go (n, g, [])
    end

  fun decodeRandomChunksWith (scheme, mode, raw, g) =
    let
      val total = Word8Vector.length raw
      fun go (i, d, g, acc) =
        if i >= total then
          (String.concat (List.rev (Encoding.finishDecode d :: acc)), g)
        else
          let
            val (step, g) = Random.int (0, 7) g
            val take = Int.min (step, total - i)
            val (chunk, d') = Encoding.decodeChunk (d, Word8VectorSlice.slice (raw, i, SOME take))
          in
            go (i + take, d', g, chunk :: acc)
          end
    in
      go (0, Encoding.decoderWith (scheme, mode), g, [])
    end

  fun decodeRandomChunks (scheme, raw, g) =
    decodeRandomChunksWith (scheme, Encoding.Strict, raw, g)

  fun unicodeRoundTrip () =
    let
      val schemes = [Encoding.Utf8, Encoding.Utf16, Encoding.Utf16BE, Encoding.Utf16LE,
                     Encoding.Utf32, Encoding.Utf32BE, Encoding.Utf32LE]
      fun go (0, _) = true
        | go (k, g) =
            let
              val (s, g) = drawString (g, 40, false)
              fun one (scheme, (ok, g)) =
                if not ok then (false, g)
                else
                  let
                    val raw = Encoding.encodeString (scheme, s)
                    val whole = Encoding.decodeBytes (scheme, raw)
                    val (streamed, g') = decodeRandomChunks (scheme, raw, g)
                  in
                    (whole = s andalso streamed = s, g')
                  end
              val (ok, g') = List.foldl one (true, g) schemes
            in
              ok andalso go (k - 1, g')
            end
    in
      check ("random unicode strings round-trip whole and chunked", go (300, Random.fromSeed 0w20261206))
    end

  fun latinRoundTrip () =
    let
      fun go (0, _) = true
        | go (k, g) =
            let
              val (n, g) = Random.int (0, 32) g
              fun mkBytes (0, g, acc) = (Word8Vector.fromList (List.rev acc), g)
                | mkBytes (m, g, acc) =
                    let val (b, g) = Random.int (0, 255) g
                    in mkBytes (m - 1, g, Word8.fromInt b :: acc) end
              val (raw, g) = mkBytes (n, g, [])
              val s1 = Encoding.decodeBytes (Encoding.Iso8859_1, raw)
              val (s1c, g) = decodeRandomChunks (Encoding.Iso8859_1, raw, g)
              val r1 = Encoding.encodeString (Encoding.Iso8859_1, s1)
              val s15 = Encoding.decodeBytes (Encoding.Iso8859_15, raw)
              val (s15c, g) = decodeRandomChunks (Encoding.Iso8859_15, raw, g)
              val r15 = Encoding.encodeString (Encoding.Iso8859_15, s15)
              val smac = Encoding.decodeBytes (Encoding.MacRoman, raw)
              val (smacc, g) = decodeRandomChunks (Encoding.MacRoman, raw, g)
              val rmac = Encoding.encodeString (Encoding.MacRoman, smac)
              val scp = Encoding.decodeBytes (Encoding.Cp437, raw)
              val (scpc, g) = decodeRandomChunks (Encoding.Cp437, raw, g)
              val rcp = Encoding.encodeString (Encoding.Cp437, scp)
            in
              s1 = s1c andalso r1 = raw
              andalso s15 = s15c andalso r15 = raw
              andalso smac = smacc andalso rmac = raw
              andalso scp = scpc andalso rcp = raw
              andalso go (k - 1, g)
            end
    in
      check ("random bytes round-trip in ISO-8859-1, ISO-8859-15, MacRoman, and CP437",
             go (300, Random.fromSeed 0w918273))
    end

  fun replaceChunkInvariance () =
    let
      val schemes = [Encoding.Utf8, Encoding.Utf16, Encoding.Utf16BE, Encoding.Utf16LE,
                     Encoding.Utf32, Encoding.Utf32BE, Encoding.Utf32LE,
                     Encoding.Ascii, Encoding.Windows1252, Encoding.MacRoman, Encoding.Cp437]
      fun mkBytes (0, g, acc) = (Word8Vector.fromList (List.rev acc), g)
        | mkBytes (m, g, acc) =
            let val (b, g) = Random.int (0, 255) g
            in mkBytes (m - 1, g, Word8.fromInt b :: acc) end
      fun go (0, _) = true
        | go (k, g) =
            let
              val (n, g) = Random.int (0, 24) g
              val (raw, g) = mkBytes (n, g, [])
              val utf8Oracle = Utf8.implode (Utf8.explode (Byte.bytesToString raw))
              fun one (scheme, (ok, g)) =
                if not ok then (false, g)
                else
                  let
                    val whole = Encoding.decodeBytesWith (scheme, Encoding.Replace, raw)
                    val (streamed, g') = decodeRandomChunksWith (scheme, Encoding.Replace, raw, g)
                    val matchOracle =
                      case scheme of
                        Encoding.Utf8 => whole = utf8Oracle
                      | _ => true
                  in
                    (whole = streamed andalso Utf8.isValid whole andalso matchOracle, g')
                  end
              val (ok, g') = List.foldl one (true, g) schemes
            in
              ok andalso go (k - 1, g')
            end
    in
      check ("Replace mode matches random chunk splits, always yields valid UTF-8, and matches Utf8.explode",
             go (250, Random.fromSeed 0w445566))
    end

  (* ====================================================================
     WHATWG Encoding Property Laws (Family 8 Encoding Side)
     ==================================================================== *)

  val all40WhatwgEncodings = [
    Encoding.Utf8,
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
    Encoding.XUserDefined
  ]

  fun decodeWhatwgChunksWith (enc, mode, raw, g) =
    let
      val total = Word8Vector.length raw
      fun go (i, d, g, acc) =
        if i >= total then
          (String.concat (List.rev (Encoding.finishDecode d :: acc)), g)
        else
          let
            val (step, g) = Random.int (0, 5) g
            val take = Int.min (step, total - i)
            val (chunk, d') = Encoding.decodeChunk (d, Word8VectorSlice.slice (raw, i, SOME take))
          in
            go (i + take, d', g, chunk :: acc)
          end
    in
      go (0, Encoding.decoderWith (enc, mode), g, [])
    end

  fun whatwgAll40ChunkInvariance () =
    let
      fun genSampleBytes (0, g, acc) = (Word8Vector.fromList (List.rev acc), g)
        | genSampleBytes (m, g, acc) =
            let
              val (kind, g) = Random.int (0, 4) g
              val (b, g) =
                case kind of
                    0 => Random.int (0x20, 0x7E) g (* ASCII *)
                  | 1 => Random.int (0x80, 0xFE) g (* Lead / C1 / trail *)
                  | 2 => (0x1B, g)                 (* ESC for ISO-2022-JP *)
                  | 3 => Random.int (0x00, 0x1F) g (* Control bytes *)
                  | _ => Random.int (0x00, 0xFF) g (* Arbitrary *)
            in
              genSampleBytes (m - 1, g, Word8.fromInt b :: acc)
            end

      fun verifyOneEnc (enc, (ok, g)) =
        if not ok then (false, g)
        else
          let
            val (len, g) = Random.int (0, 32) g
            val (raw, g) = genSampleBytes (len, g, [])
            val whole = Encoding.decodeBytesWith (enc, Encoding.Replace, raw)
            val (chunked, g) = decodeWhatwgChunksWith (enc, Encoding.Replace, raw, g)
            val validUtf8 = Utf8.isValid whole andalso Utf8.isValid chunked
            val equiv = (whole = chunked)
          in
            (equiv andalso validUtf8, g)
          end

      fun runIters (0, _) = true
        | runIters (k, g) =
            let
              val (ok, g) = List.foldl verifyOneEnc (true, g) all40WhatwgEncodings
            in
              ok andalso runIters (k - 1, g)
            end
    in
      check ("whatwg-all-40-chunk-invariance-and-valid-utf8", runIters (20, Random.fromSeed 0w20261211))
    end

  fun whatwgEncodeDecodeRoundTrip () =
    let
      val fullUnicodeEncs = [Encoding.Utf8, Encoding.Utf16BE, Encoding.Utf16LE, Encoding.Gb18030]

      fun testFullUnicode (0, _) = true
        | testFullUnicode (k, g) =
            let
              val (s, g) = drawString (g, 30, false)
              fun checkEnc enc =
                let
                  val encoded = Encoding.encodeStringWith (enc, Encoding.EncodeFatal, s)
                  val decoded = Encoding.decodeBytesWith (enc, Encoding.Replace, encoded)
                in
                  decoded = s
                end
              val ok = List.all checkEnc fullUnicodeEncs
            in
              ok andalso testFullUnicode (k - 1, g)
            end

      (* ASCII round-trip across all ASCII-compatible encodings *)
      val asciiEncs = List.filter Encoding.isAsciiCompatible all40WhatwgEncodings
      fun testAscii (0, _) = true
        | testAscii (k, g) =
            let
              (* Generate ASCII string without \ and ~ because Shift_JIS maps \ to Yen and ~ to Overline *)
              val (len, g) = Random.int (0, 30) g
              fun mkAscii (0, g, acc) = (String.implode (List.rev acc), g)
                | mkAscii (m, g, acc) =
                    let
                      val (c, g) = Random.int (0x20, 0x7D) g
                      val ch = if c = 0x5C then #"/" else chr c
                    in
                      mkAscii (m - 1, g, ch :: acc)
                    end
              val (s, g) = mkAscii (len, g, [])
              fun checkEnc enc =
                let
                  val encoded = Encoding.encodeStringWith (enc, Encoding.EncodeFatal, s)
                  val decoded = Encoding.decodeBytesWith (enc, Encoding.Replace, encoded)
                in
                  decoded = s
                end
              val ok = List.all checkEnc asciiEncs
            in
              ok andalso testAscii (k - 1, g)
            end

      (* Representable CJK strings round-trip (including stateful ISO-2022-JP and GB18030 edge code points) *)
      val cjkSamples = [
        (Encoding.Gbk, Utf8.implode [0x4E2D, 0x6587, 0x6D4B, 0x8BD5, 0x20AC, 0x3000, 0x20, 0x31, 0x32, 0x33]),
        (Encoding.Gb18030, Utf8.implode [0x0080, 0x1E3F, 0x20AC, 0x3000, 0xE7C7, 0xFFFF, 0x10000, 0x10FFFF]),
        (Encoding.Big5, Utf8.implode [0x7E41, 0x9AD4, 0x4E2D, 0x6587, 0x6E2C, 0x8A66, 0x5341, 0x8005, 0x20, 0x31]),
        (Encoding.ShiftJis, Utf8.implode [0x0080, 0x65E5, 0x672C, 0x8A9E, 0x30C6, 0x2170, 0x7E8A, 0x20, 0x31]),
        (Encoding.EucJp, Utf8.implode [0x65E5, 0x672C, 0x8A9E, 0x30C6, 0x30B9, 0x30C8, 0xFF71, 0x20, 0x31]),
        (Encoding.Iso2022Jp, Utf8.implode [0x41, 0x00A5, 0x61, 0x5C, 0x65E5, 0x672C, 0x8A9E, 0x3042, 0x203E, 0x7E]),
        (Encoding.EucKr, Utf8.implode [0xD55C, 0xAD6D, 0xC5B4, 0x20, 0xD14C, 0xC2A4, 0xD2B8, 0x20, 0x31, 0x32, 0x33])
      ]
      val cjkOk = List.all (fn (enc, s) =>
        let
          val encoded = Encoding.encodeStringWith (enc, Encoding.EncodeFatal, s)
          val decoded = Encoding.decodeBytesWith (enc, Encoding.Strict, encoded)
        in
          decoded = s
        end) cjkSamples
    in
      check ("whatwg-full-unicode-roundtrip", testFullUnicode (50, Random.fromSeed 0w112233));
      check ("whatwg-ascii-roundtrip", testAscii (50, Random.fromSeed 0w334455));
      check ("whatwg-cjk-roundtrip", cjkOk)
    end

  fun whatwgLabelNormalizationInvariance () =
    let
      val testLabels = [
        "utf-8", "UTF-8", "Utf-8",
        "shift_jis", "Shift_JIS", "sjis", "windows-31j", "ms_kanji", "x-sjis",
        "gbk", "GBK", "gb2312", "chinese", "csgb2312",
        "gb18030", "GB18030",
        "big5", "Big5", "big5-hkscs", "cn-big5", "x-x-big5",
        "euc-jp", "EUC-JP", "x-euc-jp",
        "iso-2022-jp", "ISO-2022-JP", "csiso2022jp",
        "euc-kr", "EUC-KR", "korean", "windows-949",
        "windows-1252", "latin1", "ascii", "us-ascii", "iso-8859-1",
        "windows-1250", "x-cp1250", "windows-1251", "x-cp1251",
        "koi8-r", "cskoi8r", "koi8-u",
        "macintosh", "mac", "x-mac-roman",
        "replacement", "csiso2022kr", "hz-gb-2312", "iso-2022-cn"
      ]

      val wsChars = [#" ", #"\t", #"\n", #"\r", #"\012"]

      fun flipCase (c, g) =
        if c >= #"a" andalso c <= #"z" then
          let val (flip, g) = Random.int (0, 1) g
          in if flip = 1 then (chr (ord c - 32), g) else (c, g) end
        else if c >= #"A" andalso c <= #"Z" then
          let val (flip, g) = Random.int (0, 1) g
          in if flip = 1 then (chr (ord c + 32), g) else (c, g) end
        else (c, g)

      fun mutateLabel (lbl, g) =
        let
          val (preLen, g) = Random.int (0, 4) g
          val (postLen, g) = Random.int (0, 4) g
          fun genWs (0, g, acc) = (String.implode acc, g)
            | genWs (k, g, acc) =
                let
                  val (idx, g) = Random.int (0, List.length wsChars - 1) g
                  val ch = List.nth (wsChars, idx)
                in
                  genWs (k - 1, g, ch :: acc)
                end
          val (pre, g) = genWs (preLen, g, [])
          val (post, g) = genWs (postLen, g, [])
          fun mapChars ([], g, acc) = (String.implode (List.rev acc), g)
            | mapChars (c :: cs, g, acc) =
                let val (c', g) = flipCase (c, g)
                in mapChars (cs, g, c' :: acc) end
          val (body, g) = mapChars (String.explode lbl, g, [])
        in
          (pre ^ body ^ post, g)
        end

      fun verifyLabel lbl =
        let
          val expected = Encoding.fromWhatwgLabel lbl
          fun checkMutations (0, _) = true
            | checkMutations (k, g) =
                let
                  val (mutated, g) = mutateLabel (lbl, g)
                  val actual = Encoding.fromWhatwgLabel mutated
                in
                  (actual = expected) andalso checkMutations (k - 1, g)
                end
        in
          checkMutations (15, Random.fromSeed 0w778899)
        end
    in
      check ("whatwg-label-normalization-invariance", List.all verifyLabel testLabels)
    end

  fun whatwgAntiXssAsciiRecovery () =
    let
      val asciiDelims = [#"<", #">", #"\"", #"'", #"&", #"/"]

      fun testLeadAndDelim (enc, leadByte, delim) =
        let
          val raw = Word8Vector.fromList [Word8.fromInt leadByte, Word8.fromInt (ord delim)]
          val decoded = Encoding.decodeBytesWith (enc, Encoding.Replace, raw)
          val n = size decoded
        in
          n >= 1 andalso String.sub (decoded, n - 1) = delim
        end

      val testCases = [
        (Encoding.ShiftJis, [0xFF, 0x81]),
        (Encoding.Gbk, [0xFF, 0x81]),
        (Encoding.Gb18030, [0xFF, 0x81]),
        (Encoding.Big5, [0xFF, 0xA1]),
        (Encoding.EucJp, [0xFF, 0xA1]),
        (Encoding.EucKr, [0xFF, 0xA1])
      ]

      fun checkEncodingCase (enc, leadBytes) =
        List.all (fn lead =>
          List.all (fn delim =>
            testLeadAndDelim (enc, lead, delim)) asciiDelims) leadBytes
    in
      check ("whatwg-anti-xss-ascii-recovery", List.all checkEncodingCase testCases)
    end

  fun iso2022JpEscapeChunkInvariance () =
    let
      val palette = Vector.fromList
        [0x1B, 0x24, 0x28, 0x40, 0x42, 0x49, 0x4A, 0x5C, 0x7E,
         0x0E, 0x0F, 0x0A, 0x21, 0x24, 0x22, 0x5F, 0x7E, 0x80, 0xFF]
      val plen = Vector.length palette
      fun genBytes (0, g, acc) = (Word8Vector.fromList (List.rev acc), g)
        | genBytes (k, g, acc) =
            let
              val (idx, g) = Random.int (0, plen - 1) g
              val b = Vector.sub (palette, idx)
            in
              genBytes (k - 1, g, Word8.fromInt b :: acc)
            end
      fun run (0, _) = true
        | run (k, g) =
            let
              val (n, g) = Random.int (0, 28) g
              val (raw, g) = genBytes (n, g, [])
              val whole = Encoding.decodeBytesWith (Encoding.Iso2022Jp, Encoding.Replace, raw)
              val (chunked, g) = decodeWhatwgChunksWith (Encoding.Iso2022Jp, Encoding.Replace, raw, g)
            in
              whole = chunked andalso Utf8.isValid whole andalso run (k - 1, g)
            end
    in
      check ("iso2022jp-escape-dense-chunk-invariance", run (200, Random.fromSeed 0w556677))
    end

  val tests =
    Test.describe "encoding/props"
      [Test.it "unicode-roundtrip-chunked" unicodeRoundTrip,
       Test.it "latin-roundtrip-chunked" latinRoundTrip,
       Test.it "replace-chunk-invariance" replaceChunkInvariance,
       Test.it "whatwg-all-40-chunk-invariance" whatwgAll40ChunkInvariance,
       Test.it "whatwg-encode-decode-roundtrip" whatwgEncodeDecodeRoundTrip,
       Test.it "whatwg-label-normalization-invariance" whatwgLabelNormalizationInvariance,
       Test.it "whatwg-anti-xss-ascii-recovery" whatwgAntiXssAsciiRecovery,
       Test.it "iso2022jp-escape-dense-chunk-invariance" iso2022JpEscapeChunkInvariance]
end

structure EncodingPropsMain = Main (struct val name = "encoding/props" val tests = EncodingProps.tests end)
val () = EncodingPropsMain.main ()
