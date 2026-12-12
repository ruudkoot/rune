(* libraries: test/unit random unicode *)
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

  val tests =
    Test.describe "encoding/props"
      [Test.it "unicode-roundtrip-chunked" unicodeRoundTrip,
       Test.it "latin-roundtrip-chunked" latinRoundTrip,
       Test.it "replace-chunk-invariance" replaceChunkInvariance]
end

structure EncodingPropsMain = Main (struct val name = "encoding/props" val tests = EncodingProps.tests end)
val () = EncodingPropsMain.main ()
