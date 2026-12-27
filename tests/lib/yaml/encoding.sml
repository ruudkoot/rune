(* libraries: test/unit encoding yaml *)
(* Character encodings (UTF-8, UTF-16BE/LE, UTF-32BE/LE with & without BOM),
   c-printable validation, and push-decoder chunk invariance (docs/plans/lib/yaml.md, M9). *)
structure YamlEncodingTest =
struct
  val check = Expect.that

  fun raisesEncOrLex (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle YamlPos.YamlError e =>
      #category e = YamlPos.Encoding orelse #category e = YamlPos.Lexical

  fun pushChunks (cfg, bytes, chunkSize) =
    let
      val n = Word8Vector.length bytes
      fun loop (i, dec, acc) =
        if i >= n then List.concat (List.rev (YamlStream.finishPush dec :: acc))
        else
          let
            val len = Int.min (chunkSize, n - i)
            val sl = Word8VectorSlice.slice (bytes, i, SOME len)
            val (evs, dec') = YamlStream.feed (dec, sl)
          in
            loop (i + len, dec', evs :: acc)
          end
    in
      List.map #1 (loop (0, YamlStream.pushDecoder cfg, []))
    end

  val sample = "title: \"caf\195\169\"\ncount: 42\nitems:\n  - one\n  - two\n"

  val tests = Test.describe "yaml/encoding" [
    Test.it "UTF-8 with and without BOM" (fn () =>
      let
        val raw = Byte.stringToBytes sample
        val bom = Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF]
        val withBom = Word8Vector.concat [bom, raw]
        val v1 = Yaml.parseBytes YamlConfig.default raw
        val v2 = Yaml.parseBytes YamlConfig.default withBom
      in
        check ("same value", Yaml.equal (v1, v2));
        check ("utf-8 scalar", case Yaml.getField ("title", v2) of SOME (Yaml.String "caf\195\169") => true | _ => false)
      end),

    Test.it "UTF-16BE and UTF-16LE with BOM and BOM-less" (fn () =>
      let
        val beNoBom = Encoding.encodeString (Encoding.Utf16BE, sample)
        val leNoBom = Encoding.encodeString (Encoding.Utf16LE, sample)
        val beBom = Word8Vector.concat [Word8Vector.fromList [0wxFE, 0wxFF], beNoBom]
        val leBom = Word8Vector.concat [Word8Vector.fromList [0wxFF, 0wxFE], leNoBom]
        val expected = Yaml.parse sample
      in
        check ("UTF-16BE no BOM", Yaml.equal (Yaml.parseBytes YamlConfig.default beNoBom, expected));
        check ("UTF-16LE no BOM", Yaml.equal (Yaml.parseBytes YamlConfig.default leNoBom, expected));
        check ("UTF-16BE BOM", Yaml.equal (Yaml.parseBytes YamlConfig.default beBom, expected));
        check ("UTF-16LE BOM", Yaml.equal (Yaml.parseBytes YamlConfig.default leBom, expected))
      end),

    Test.it "UTF-32BE and UTF-32LE with BOM and BOM-less" (fn () =>
      let
        val beNoBom = Encoding.encodeString (Encoding.Utf32BE, sample)
        val leNoBom = Encoding.encodeString (Encoding.Utf32LE, sample)
        val beBom = Word8Vector.concat [Word8Vector.fromList [0wx00, 0wx00, 0wxFE, 0wxFF], beNoBom]
        val leBom = Word8Vector.concat [Word8Vector.fromList [0wxFF, 0wxFE, 0wx00, 0wx00], leNoBom]
        val expected = Yaml.parse sample
      in
        check ("UTF-32BE no BOM", Yaml.equal (Yaml.parseBytes YamlConfig.default beNoBom, expected));
        check ("UTF-32LE no BOM", Yaml.equal (Yaml.parseBytes YamlConfig.default leNoBom, expected));
        check ("UTF-32BE BOM", Yaml.equal (Yaml.parseBytes YamlConfig.default beBom, expected));
        check ("UTF-32LE BOM", Yaml.equal (Yaml.parseBytes YamlConfig.default leBom, expected))
      end),

    Test.it "reject invalid UTF-8 and non-printable control chars" (fn () =>
      (check ("overlong UTF-8", raisesEncOrLex (fn () => Yaml.parse "\192\128"));
       check ("lone surrogate UTF-8", raisesEncOrLex (fn () => Yaml.parse "\237\160\128"));
       check ("NUL byte in plain text", raisesEncOrLex (fn () => Yaml.parse "a: \000b\n"));
       check ("BEL control char raw", raisesEncOrLex (fn () => Yaml.parse "a: \007b\n"));
       check ("BEL escaped in double quotes allowed",
         Yaml.equal (Yaml.parse "a: \"\\a\"\n", Yaml.Map [(Yaml.String "a", Yaml.String "\007")])))),

    Test.it "push decoder chunk invariance across 1, 2, 3, 7 byte splits (UTF-8 & UTF-16LE)" (fn () =>
      let
        val utf8Bytes = Byte.stringToBytes sample
        val utf16Bytes = Word8Vector.concat [Word8Vector.fromList [0wxFF, 0wxFE],
                                             Encoding.encodeString (Encoding.Utf16LE, sample)]
        val refEvs = List.map #1 (YamlStream.toList (YamlStream.fromBytes YamlConfig.default utf8Bytes))
        val ref16 = List.map #1 (YamlStream.toList (YamlStream.fromBytes YamlConfig.default utf16Bytes))
      in
        check ("UTF-8 1-byte", pushChunks (YamlConfig.default, utf8Bytes, 1) = refEvs);
        check ("UTF-8 2-byte", pushChunks (YamlConfig.default, utf8Bytes, 2) = refEvs);
        check ("UTF-8 3-byte", pushChunks (YamlConfig.default, utf8Bytes, 3) = refEvs);
        check ("UTF-8 7-byte", pushChunks (YamlConfig.default, utf8Bytes, 7) = refEvs);
        check ("UTF-16LE 1-byte", pushChunks (YamlConfig.default, utf16Bytes, 1) = ref16);
        check ("UTF-16LE 3-byte", pushChunks (YamlConfig.default, utf16Bytes, 3) = ref16)
      end),

    Test.it "forced UTF-16BE/LE and UTF-32BE/LE strip matching BOM, maxInputBytes on fromString, UTF-16 writer single BOM" (fn () =>
      let
        val expected = Yaml.parse sample
        val be16Bom = Word8Vector.concat [Word8Vector.fromList [0wxFE, 0wxFF], Encoding.encodeString (Encoding.Utf16BE, sample)]
        val le16Bom = Word8Vector.concat [Word8Vector.fromList [0wxFF, 0wxFE], Encoding.encodeString (Encoding.Utf16LE, sample)]
        val be32Bom = Word8Vector.concat [Word8Vector.fromList [0wx00, 0wx00, 0wxFE, 0wxFF], Encoding.encodeString (Encoding.Utf32BE, sample)]
        val le32Bom = Word8Vector.concat [Word8Vector.fromList [0wxFF, 0wxFE, 0wx00, 0wx00], Encoding.encodeString (Encoding.Utf32LE, sample)]
        val cfgBe16 = YamlConfig.withEncoding (SOME Encoding.Utf16BE) YamlConfig.default
        val cfgLe16 = YamlConfig.withEncoding (SOME Encoding.Utf16LE) YamlConfig.default
        val cfgBe32 = YamlConfig.withEncoding (SOME Encoding.Utf32BE) YamlConfig.default
        val cfgLe32 = YamlConfig.withEncoding (SOME Encoding.Utf32LE) YamlConfig.default

        val lim = {
          maxDepth = SOME 64, maxAliasExpansions = SOME 100,
          maxExpandedNodes = SOME 1000, maxExpandedBytes = SOME 65536,
          maxScalarBytes = SOME 4096, maxSimpleKeyBytes = SOME 1024,
          maxDocuments = SOME 10, maxInputBytes = SOME 16
        }
        val smallCfg = YamlConfig.withLimits lim YamlConfig.default
        val fromStrLimit =
          (ignore (Yaml.parseWith smallCfg sample); false)
          handle YamlPos.YamlError e => #category e = YamlPos.Limit
        val docStrLimit =
          (ignore (YamlDoc.parseWith smallCfg sample); false)
          handle YamlPos.YamlError e => #category e = YamlPos.Limit

        (* writerToBinStream with Encoding.Utf16 must emit only a single leading BOM *)
        val tmpPath = OS.FileSys.tmpName ()
        val opts16 = {
          indent = 2, width = 80, canonical = false, explicitStart = false, explicitEnd = false,
          flowLevel = NONE, safeForYaml11 = true, sortKeys = false, lineEnding = "\n",
          encoding = Encoding.Utf16
        }
        val outs = BinIO.openOut tmpPath
        val w = YamlStream.writerToBinStream opts16 outs
        val evs = List.map #1 (YamlStream.toList (YamlStream.fromString YamlConfig.default sample))
        val () = List.app (fn ev => YamlStream.writeEvent (w, ev)) evs
        val () = YamlStream.finishWriter w
        val () = BinIO.closeOut outs
        val rt16 = Yaml.parseFile YamlConfig.default tmpPath
        val () = OS.FileSys.remove tmpPath handle _ => ()
      in
        check ("forced UTF-16BE with BOM", Yaml.equal (Yaml.parseBytes cfgBe16 be16Bom, expected));
        check ("forced UTF-16LE with BOM", Yaml.equal (Yaml.parseBytes cfgLe16 le16Bom, expected));
        check ("forced UTF-32BE with BOM", Yaml.equal (Yaml.parseBytes cfgBe32 be32Bom, expected));
        check ("forced UTF-32LE with BOM", Yaml.equal (Yaml.parseBytes cfgLe32 le32Bom, expected));
        check ("maxInputBytes enforced in Yaml.parseWith / fromString", fromStrLimit);
        check ("maxInputBytes enforced in YamlDoc.parseWith", docStrLimit);
        check ("writerToBinStream UTF-16 emits single BOM and roundtrips", Yaml.equal (rt16, expected))
      end)
  ]
end

structure YamlEncodingMain = Main (struct val name = "yaml/encoding" val tests = YamlEncodingTest.tests end)
val () = YamlEncodingMain.main ()
