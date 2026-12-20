(* libraries: test/unit unicode encoding uri pretty compress xml xlink color geom2d css *)
(* Svg (.svgz): deterministic RFC 1952 GZIP output across DEFLATE levels,
   transparent .svg/.svgz reading via parseBytes and parseFile, allowSvgz
   policy enforcement, and decompression-bomb output cap enforcement. *)
structure SvgSvgzTests =
struct
  val check = Expect.that

  fun raisesSvgCode (wantCode : string) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Svg.SvgError {code, ...} => code = wantCode

  fun sampleDoc () =
    Svg.parse (String.concat [
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"120\" height=\"80\" viewBox=\"0 0 120 80\">",
      "<rect x=\"5\" y=\"5\" width=\"110\" height=\"70\" fill=\"#2a6f97\" rx=\"6\"/>",
      "<text x=\"60\" y=\"45\" text-anchor=\"middle\" fill=\"#ffffff\">SVGZ OK</text>",
      "</svg>"
    ])

  fun deterministicSvgzAndLevels () =
    let
      val doc = sampleDoc ()
      val levels = [Deflate.Store, Deflate.Fast, Deflate.Default, Deflate.Best]
      fun mkCfg lvl : Svg.write_config = {
        profile = Svg.Svg2,
        precision = 6,
        writeXmlDecl = true,
        pretty = false,
        prettyWidth = 80,
        compactPaths = false,
        gzipLevel = lvl
      }
      val expectedXml = Svg.write (mkCfg Deflate.Default) doc
      val gz1 = Svg.toSvgz (mkCfg Deflate.Default) doc
      val gz2 = Svg.toSvgz (mkCfg Deflate.Default) doc
    in
      check ("toSvgz has GZIP magic header", Gzip.isGzip gz1);
      check ("toSvgz is byte-for-byte deterministic", gz1 = gz2);
      check ("all 4 DEFLATE levels round-trip to exact XML and DOM",
             List.all
               (fn lvl =>
                 let
                   val gz = Svg.toSvgz (mkCfg lvl) doc
                   val inflated = Byte.bytesToString (Gzip.decompress gz)
                   val parsed = Svg.parseBytes Svg.defaultParseConfig gz
                 in
                   Gzip.isGzip gz
                   andalso inflated = expectedXml
                   andalso Svg.toString parsed = Svg.toString doc
                 end)
               levels)
    end

  fun transparentParseBytesAndPolicy () =
    let
      val doc = sampleDoc ()
      val plainBytes = Byte.stringToBytes (Svg.toString doc)
      val gzBytes = Svg.toSvgz Svg.defaultWriteConfig doc
      val noSvgzCfg : Svg.parse_config = {
        profile = Svg.Auto,
        xmlConfig = XmlConfig.default,
        allowSvgz = false,
        maxDecompressedBytes = SOME (1024 * 1024)
      }
      val corruptGzip = Word8Vector.fromList [0wx1F, 0wx8B, 0wx08, 0wx00, 0wx00, 0wxFF]
    in
      check ("parseBytes reads plain UTF-8 .svg bytes",
             Svg.toString (Svg.parseBytes Svg.defaultParseConfig plainBytes) = Svg.toString doc);
      check ("parseBytes reads .svgz bytes transparently",
             Svg.toString (Svg.parseBytes Svg.defaultParseConfig gzBytes) = Svg.toString doc);
      check ("allowSvgz=false still accepts plain .svg bytes",
             Svg.toString (Svg.parseBytes noSvgzCfg plainBytes) = Svg.toString doc);
      check ("allowSvgz=false rejects .svgz with SVGZ-DISALLOWED",
             raisesSvgCode "SVGZ-DISALLOWED" (fn () => Svg.parseBytes noSvgzCfg gzBytes));
      check ("corrupt GZIP raises SVGZ-DECOMPRESS",
             raisesSvgCode "SVGZ-DECOMPRESS"
               (fn () => Svg.parseBytes Svg.defaultParseConfig corruptGzip))
    end

  fun zipBombRejection () =
    let
      fun repeatRects (0, acc) = String.concat acc
        | repeatRects (n, acc) =
            repeatRects (n - 1, "<rect x=\"0\" y=\"0\" width=\"10\" height=\"10\" fill=\"#000000\"/>" :: acc)
      val bigXml =
        "<svg xmlns=\"http://www.w3.org/2000/svg\">" ^ repeatRects (1200, []) ^ "</svg>"
      val bigBytes = Byte.stringToBytes bigXml
      val bombGz = Gzip.compress Deflate.Default bigBytes
      val tightCfg : Svg.parse_config = {
        profile = Svg.Auto,
        xmlConfig = XmlConfig.default,
        allowSvgz = true,
        maxDecompressedBytes = SOME 4096
      }
    in
      check ("repetitive SVG compresses tightly (< 2 KB from > 60 KB)",
             Word8Vector.length bigBytes > 60000 andalso Word8Vector.length bombGz < 2048);
      check ("maxDecompressedBytes rejects oversized .svgz with SVGZ-DECOMPRESS",
             raisesSvgCode "SVGZ-DECOMPRESS" (fn () => Svg.parseBytes tightCfg bombGz));
      check ("default 64 MiB limit accepts valid large .svgz",
             List.length (#children (#root (Svg.parseBytes Svg.defaultParseConfig bombGz))) = 1200)
    end

  fun fileRoundTrips () =
    let
      val doc = sampleDoc ()
      val svgPath = OS.FileSys.tmpName () ^ ".svg"
      val svgzPath = OS.FileSys.tmpName () ^ ".svgz"
      fun cleanup () =
        ((OS.FileSys.remove svgPath handle _ => ());
         (OS.FileSys.remove svgzPath handle _ => ()))
    in
      (let
         val () = Svg.writeFile Svg.defaultWriteConfig (svgPath, doc)
         val () = Svg.writeSvgzFile Svg.defaultWriteConfig (svgzPath, doc)
         val dPlain = Svg.parseFile Svg.defaultParseConfig svgPath
         val dGz = Svg.parseFile Svg.defaultParseConfig svgzPath
         val ins = BinIO.openIn svgzPath
         val diskBytes = BinIO.inputAll ins
           handle ex => (BinIO.closeIn ins; raise ex)
         val () = BinIO.closeIn ins
         val svgLim = {
           profile = #profile Svg.defaultParseConfig,
           xmlConfig = #xmlConfig Svg.defaultParseConfig,
           allowSvgz = false,
           maxDecompressedBytes = SOME 16
         }
         val svgFileLimRej =
           raisesSvgCode "SVG-LIMIT" (fn () => Svg.parseFile svgLim svgPath)
       in
         check ("writeFile -> parseFile round-trip",
                Svg.toString dPlain = Svg.toString doc);
         check ("writeSvgzFile writes valid GZIP bytes to disk",
                Gzip.isGzip diskBytes andalso diskBytes = Svg.toSvgz Svg.defaultWriteConfig doc);
         check ("writeSvgzFile -> parseFile transparent round-trip",
                Svg.toString dGz = Svg.toString doc);
         check ("B7: Svg.parseFile enforces maxDecompressedBytes bounded file read", svgFileLimRej);
         cleanup ()
       end)
      handle ex => (cleanup (); raise ex)
    end

  val tests =
    Test.describe "svg/svgz"
      [Test.it "deterministic-svgz-and-levels" deterministicSvgzAndLevels,
       Test.it "transparent-parseBytes-and-policy" transparentParseBytesAndPolicy,
       Test.it "zip-bomb-rejection" zipBombRejection,
       Test.it "file-round-trips" fileRoundTrips]
end

structure SvgSvgzTestsMain = Main (struct val name = "svg/svgz" val tests = SvgSvgzTests.tests end)
val () = SvgSvgzTestsMain.main ()
