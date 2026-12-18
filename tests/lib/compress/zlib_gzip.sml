(* libraries: test/unit checksum *)
(* Zlib (RFC 1950) and Gzip (RFC 1952): headers, flags (FTEXT, FHCRC, FEXTRA,
   FNAME, FCOMMENT), determinism, multi-member streams, and all compression levels. *)
structure CompressZlibGzipTests =
struct
  val check = Expect.that

  fun hexVal c =
    if c >= #"0" andalso c <= #"9" then Char.ord c - Char.ord #"0"
    else if c >= #"a" andalso c <= #"f" then Char.ord c - Char.ord #"a" + 10
    else if c >= #"A" andalso c <= #"F" then Char.ord c - Char.ord #"A" + 10
    else raise Fail ("bad hex: " ^ Char.toString c)

  fun fromHex s =
    let val n = String.size s div 2
    in
      Word8Vector.tabulate (n, fn i =>
        Word8.fromInt (hexVal (String.sub (s, 2 * i)) * 16 + hexVal (String.sub (s, 2 * i + 1))))
    end

  fun testZlibHeadersAndVectors () =
    let
      val pyVec = fromHex "789ccb48cdc9c957a8cac94c0200159503e6"
      val payload = Byte.stringToBytes "hello zlib"
      val zStore = Zlib.compress Deflate.Store payload
      val zFast = Zlib.compress Deflate.Fast payload
      val zDef = Zlib.compress Deflate.Default payload
      val zBest = Zlib.compress Deflate.Best payload
      (* Valid header with FDICT=1: 0x78 0xBB -> (120*256 + 187) = 30907 = 997 * 31 *)
      val fdictHdr = Word8Vector.fromList [0wx78, 0wxBB]
      (* Valid small windowBits=8 (CINFO=0): 0x08 0x1D -> 2077 = 67 * 31 *)
      val smallWinHdr = Word8Vector.fromList [0wx08, 0wx1D]
    in
      check ("Python zlib vector decodes", Zlib.decompress pyVec = payload);
      check ("inspectHeader Store",
        Zlib.inspectHeader zStore = SOME {windowBits = 15, flevel = 0, hasDict = false});
      check ("inspectHeader Fast",
        Zlib.inspectHeader zFast = SOME {windowBits = 15, flevel = 1, hasDict = false});
      check ("inspectHeader Default",
        Zlib.inspectHeader zDef = SOME {windowBits = 15, flevel = 2, hasDict = false});
      check ("inspectHeader Best",
        Zlib.inspectHeader zBest = SOME {windowBits = 15, flevel = 3, hasDict = false});
      check ("inspectHeader FDICT=1",
        Zlib.inspectHeader fdictHdr = SOME {windowBits = 15, flevel = 2, hasDict = true});
      check ("inspectHeader windowBits=8",
        Zlib.inspectHeader smallWinHdr = SOME {windowBits = 8, flevel = 0, hasDict = false});
      check ("inspectHeader rejects empty", Zlib.inspectHeader (Word8Vector.fromList []) = NONE);
      check ("inspectHeader rejects 1 byte", Zlib.inspectHeader (Word8Vector.fromList [0wx78]) = NONE);
      check ("inspectHeader rejects bad CM", Zlib.inspectHeader (Word8Vector.fromList [0wx79, 0wx9C]) = NONE);
      check ("inspectHeader rejects CINFO>7", Zlib.inspectHeader (Word8Vector.fromList [0wx88, 0wx00]) = NONE);
      check ("inspectHeader rejects bad FCHECK", Zlib.inspectHeader (Word8Vector.fromList [0wx78, 0wx9D]) = NONE);
      check ("Zlib Store round-trip", Zlib.decompress zStore = payload);
      check ("Zlib Fast round-trip", Zlib.decompress zFast = payload);
      check ("Zlib Default round-trip", Zlib.decompress zDef = payload);
      check ("Zlib Best round-trip", Zlib.decompress zBest = payload);
      check ("Zlib empty round-trip",
        Zlib.decompress (Zlib.compress Deflate.Default (Byte.stringToBytes "")) = Byte.stringToBytes "");
      check ("Zlib exact output limit succeeds",
        Zlib.decompressWithLimit (SOME (Word8Vector.length payload)) zDef = payload);
      check ("Zlib NONE output limit succeeds",
        Zlib.decompressWithLimit NONE zDef = payload)
    end

  fun testGzipVectorsAndHeaders () =
    let
      val pyVec =
        fromHex "1f8b080800f1536502ff746573742e73766700cb48cdc9c95748afca2c0000196ad2df0a000000"
      val {header = pyHdr, data = pyData} = Gzip.decompressWithHeader (SOME Deflate.defaultMaxOutput) pyVec
      val customHdr : Gzip.header = {
        mtime = 0w1700000000,
        os = 0w3,
        filename = SOME "chart.svg",
        comment = SOME "Rune SVG plot",
        extra = SOME (Word8Vector.fromList [0w65, 0w66, 0w2, 0w0, 0w11, 0w22])
      }
      val payload = Byte.stringToBytes "<svg xmlns=\"http://www.w3.org/2000/svg\"/>"
      val g1 = Gzip.compress Deflate.Default payload
      val g2 = Gzip.compress Deflate.Default payload
      val gCustom = Gzip.compressWithHeader (Deflate.Best, customHdr) payload
      val {header = gotHdr, data = gotData} =
        Gzip.decompressWithHeader (SOME Deflate.defaultMaxOutput) gCustom
    in
      check ("defaultHeader mtime=0 os=255",
        #mtime Gzip.defaultHeader = 0w0 andalso
        #os Gzip.defaultHeader = 0w255 andalso
        #filename Gzip.defaultHeader = NONE andalso
        #comment Gzip.defaultHeader = NONE andalso
        #extra Gzip.defaultHeader = NONE);
      check ("isGzip true on GZIP", Gzip.isGzip g1);
      check ("isGzip false on empty", not (Gzip.isGzip (Byte.stringToBytes "")));
      check ("isGzip false on ZLIB", not (Gzip.isGzip (Zlib.compress Deflate.Default payload)));
      check ("deterministic default compress", g1 = g2);
      check ("Python gzip vector payload", Byte.bytesToString pyData = "hello gzip");
      check ("Python gzip vector filename", #filename pyHdr = SOME "test.svg");
      check ("Python gzip vector mtime", #mtime pyHdr = 0w1700000000);
      check ("Python gzip vector os", #os pyHdr = 0w255);
      check ("custom header round-trip data", gotData = payload);
      check ("custom header round-trip metadata", gotHdr = customHdr)
    end

  (* Construct a valid GZIP member with ALL 5 flags set:
     FTEXT (0x01) | FHCRC (0x02) | FEXTRA (0x04) | FNAME (0x08) | FCOMMENT (0x10) = 0x1F *)
  fun testGzipAllFlagsIncludingFhcrc () =
    let
      val payload = Byte.stringToBytes "all flags gzip payload"
      val extraBytes = Word8Vector.fromList [0w82, 0w78, 0w1, 0w0, 0w99]
      val hdrPreHcrc =
        Word8Vector.concat [
          Word8Vector.fromList [0wx1F, 0wx8B, 0wx08, 0wx1F, 0w1, 0w2, 0w3, 0w4, 0w0, 0w3],
          Word8Vector.fromList [0w5, 0w0],
          extraBytes,
          Byte.stringToBytes "doc.svg", Word8Vector.fromList [0w0],
          Byte.stringToBytes "comment text", Word8Vector.fromList [0w0]
        ]
      val hcrc32 = Crc32.compute hdrPreHcrc
      val hcrc16 = Word32.toInt (Word32.andb (hcrc32, 0wxFFFF))
      val hcrcBytes = Word8Vector.fromList [Word8.fromInt (hcrc16 mod 256), Word8.fromInt (hcrc16 div 256)]
      val body = Deflate.compress Deflate.Default payload
      val crc = Crc32.compute payload
      val len = Word32.fromInt (Word8Vector.length payload)
      fun u32le w =
        Word8Vector.fromList [
          Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF))),
          Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))),
          Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))),
          Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF)))
        ]
      val full = Word8Vector.concat [hdrPreHcrc, hcrcBytes, body, u32le crc, u32le len]
      val {header, data} = Gzip.decompressWithHeader (SOME Deflate.defaultMaxOutput) full
    in
      check ("all-flags data matches", data = payload);
      check ("all-flags filename", #filename header = SOME "doc.svg");
      check ("all-flags comment", #comment header = SOME "comment text");
      check ("all-flags extra", #extra header = SOME extraBytes);
      check ("all-flags mtime", #mtime header = 0wx04030201);
      check ("all-flags os", #os header = 0w3)
    end

  fun testGzipMultiMember () =
    let
      val h1 : Gzip.header = {
        mtime = 0w100, os = 0w3, filename = SOME "first.txt", comment = NONE, extra = NONE
      }
      val h2 : Gzip.header = {
        mtime = 0w200, os = 0w3, filename = SOME "second.txt", comment = NONE, extra = NONE
      }
      val m1 = Gzip.compressWithHeader (Deflate.Fast, h1) (Byte.stringToBytes "Hello, ")
      val m2 = Gzip.compress Deflate.Store (Byte.stringToBytes "")
      val m3 = Gzip.compressWithHeader (Deflate.Best, h2) (Byte.stringToBytes "multi-member GZIP!")
      val combined = Word8Vector.concat [m1, m2, m3]
      val {header, data} = Gzip.decompressWithHeader (SOME Deflate.defaultMaxOutput) combined
      val expected = Byte.stringToBytes "Hello, multi-member GZIP!"
    in
      check ("multi-member decompress", Gzip.decompress combined = expected);
      check ("multi-member returns first header", header = h1);
      check ("multi-member data matches", data = expected);
      check ("multi-member exact limit succeeds",
        Gzip.decompressWithLimit (SOME (Word8Vector.length expected)) combined = expected)
    end

  fun testAllLevels () =
    let
      val levels = [Deflate.Store, Deflate.Fast, Deflate.Default, Deflate.Best]
      val data = Byte.stringToBytes (String.concat (List.tabulate (300, fn i =>
        "item-" ^ Int.toString (i mod 17) ^ "=<rect width=\"10\" height=\"20\"/>\n")))
    in
      List.app (fn lvl =>
        (check ("zlib level round-trip", Zlib.decompress (Zlib.compress lvl data) = data);
         check ("gzip level round-trip", Gzip.decompress (Gzip.compress lvl data) = data)))
        levels
    end

  val tests =
    Test.describe "compress/zlib_gzip"
      [Test.it "zlib-headers-and-vectors" testZlibHeadersAndVectors,
       Test.it "gzip-vectors-and-headers" testGzipVectorsAndHeaders,
       Test.it "gzip-all-flags-fhcrc" testGzipAllFlagsIncludingFhcrc,
       Test.it "gzip-multi-member" testGzipMultiMember,
       Test.it "all-levels" testAllLevels]
end

structure CompressZlibGzipMain =
  Main (struct val name = "compress/zlib_gzip" val tests = CompressZlibGzipTests.tests end)
val () = CompressZlibGzipMain.main ()
