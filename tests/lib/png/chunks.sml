(* libraries: test/unit unicode checksum compress color icc exif image *)
(* PNG M5-M6 chunk framing, CRC-32 validation, O(1) inspectHeader, ordering
   rules, split/empty IDATs, PLTE, pHYs, tIME, sBIT, bKGD, tEXt/zTXt/iTXt,
   and unknown ancillary/critical chunk handling. *)
structure PngChunksTests =
struct
  val check = Expect.that

  fun expectError (label : string, expected : Png.error_code, f : unit -> 'a) : unit =
    let
      val got =
        (ignore (f ()); NONE)
        handle Png.PngError {code, ...} => SOME code
    in
      check (label, got = SOME expected)
    end

  val pngSig = Word8Vector.fromList [0wx89, 0wx50, 0wx4E, 0wx47, 0wx0D, 0wx0A, 0wx1A, 0wx0A]

  fun be16 n = Word8Vector.fromList [Word8.fromInt ((n div 256) mod 256), Word8.fromInt (n mod 256)]

  fun be32w w =
    let
      fun b sh = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
    in
      Word8Vector.fromList [b 0w24, b 0w16, b 0w8, b 0w0]
    end

  fun be32 n = be32w (Word32.fromInt n)

  fun mkChunk (tag : string, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val tagB = Byte.stringToBytes tag
      val crc = Crc32.finish (Crc32.update (Crc32.update (Crc32.init, tagB), payload))
    in
      Word8Vector.concat [be32 (Word8Vector.length payload), tagB, payload, be32w crc]
    end

  fun mkIhdr (w, h, bd, ct, interl) =
    mkChunk ("IHDR", Word8Vector.concat [
      be32 w, be32 h,
      Word8Vector.fromList [
        Word8.fromInt bd, Word8.fromInt ct, 0w0, 0w0,
        if interl then 0w1 else 0w0
      ]
    ])

  fun mkIend () = mkChunk ("IEND", Word8Vector.fromList [])

  fun mkSimplePng (w, h, ct, bd, rawRows) =
    let
      val z = Zlib.compress Deflate.Default rawRows
    in
      Word8Vector.concat [pngSig, mkIhdr (w, h, bd, ct, false), mkChunk ("IDAT", z), mkIend ()]
    end

  fun testInspectHeaderO1 () =
    let
      (* Valid signature + IHDR followed by completely broken/truncated IDAT bytes:
         inspectHeader must succeed in O(1) without reading past IHDR! *)
      val brokenTail = Word8Vector.concat [
        pngSig,
        mkIhdr (640, 480, 16, 6, true),
        Word8Vector.fromList [0w0, 0w1, 0w2, 0w3]
      ]
      val hdr = Png.inspectHeader brokenTail
      val () = check ("inspectHeader width=640", #width hdr = 640)
      val () = check ("inspectHeader height=480", #height hdr = 480)
      val () = check ("inspectHeader bitDepth=16", #bitDepth hdr = 16)
      val () = check ("inspectHeader colorType=6", #colorType hdr = 6)
      val () = check ("inspectHeader interlaced=true", #interlaced hdr)

      (* Even a 65535x65535 header inspects cleanly in O(1) without allocating *)
      val hugeHdrBytes = Word8Vector.concat [pngSig, mkIhdr (65535, 65535, 8, 6, false)]
      val h2 = Png.inspectHeader hugeHdrBytes
    in
      check ("inspectHeader 65535x65535 succeeds", #width h2 = 65535 andalso #height h2 = 65535)
    end

  fun testSplitAndEmptyIdat () =
    let
      val z = Zlib.compress Deflate.Default (Word8Vector.fromList [0w0, 0w11, 0w22, 0w33])
      val n = Word8Vector.length z
      val z1 = Word8VectorSlice.vector (Word8VectorSlice.slice (z, 0, SOME (n div 2)))
      val z2 = Word8VectorSlice.vector (Word8VectorSlice.slice (z, n div 2, SOME (n - n div 2)))
      val png = Word8Vector.concat [
        pngSig,
        mkIhdr (1, 1, 8, 2, false),
        mkChunk ("IDAT", Word8Vector.fromList []),
        mkChunk ("IDAT", z1),
        mkChunk ("IDAT", Word8Vector.fromList []),
        mkChunk ("IDAT", z2),
        mkIend ()
      ]
      val img = Png.decode png
    in
      check ("split + empty IDAT pixel exact", Image.getRgba8 (img, 0, 0) = (0w11, 0w22, 0w33, 0w255))
    end

  fun testAncillaryMetadataRoundTrip () =
    let
      val img = Image.fromBytes {
        width = 2, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [
          0w10, 0w20, 0w30, 0w40, 0w50, 0w60,
          0w70, 0w80, 0w90, 0w100, 0w110, 0w120
        ]
      }
      val texts : Png.text_chunk list = [
        {keyword = "Title", text = "Rune PNG-3 Test", compressed = false,
         languageTag = NONE, translatedKeyword = NONE},
        {keyword = "Description", text = "Compressed Latin-1 zTXt payload with repeat repeat repeat",
         compressed = true, languageTag = NONE, translatedKeyword = NONE},
        {keyword = "Comment", text = "Uncompressed iTXt UTF-8", compressed = false,
         languageTag = SOME "en-US", translatedKeyword = SOME "Comment"},
        {keyword = "Author", text = "Compressed iTXt UTF-8 payload payload payload",
         compressed = true, languageTag = SOME "nl", translatedKeyword = SOME "Auteur"},
        {keyword = "Source", text = "Empty lang iTXt", compressed = false,
         languageTag = SOME "", translatedKeyword = SOME ""}
      ]
      val rawChunks : Png.raw_chunk list = [
        {tag = "tEST", data = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]},
        {tag = "zZzz", data = Word8Vector.fromList []}
      ]
      val meta : Png.metadata = {
        cicp = NONE,
        iccp = NONE,
        srgbIntent = SOME Icc.Saturation,
        chrm = NONE,
        gamma = NONE,
        mdcv = NONE,
        clli = NONE,
        exif = NONE,
        phys = SOME {xPerUnit = 2835, yPerUnit = 2835, meterUnit = true},
        time = SOME {year = 2026, month = 12, day = 7, hour = 18, minute = 30, second = 45},
        sbit = SOME {channels = Vector.fromList [8, 8, 8]},
        background = SOME (Png.BgRgb (10, 20, 30)),
        trnsKey = NONE,
        texts = texts,
        rawChunks = rawChunks
      }
      val opts : Png.encode_options = {
        compression = Deflate.Default,
        filter = Png.Adaptive,
        interlace = false,
        metadata = meta
      }
      val encoded = Png.encodeWith opts img
      val doc = Png.decodeDocument encoded
      val dm = #metadata doc
    in
      check ("srgbIntent round-trip", #srgbIntent dm = SOME Icc.Saturation);
      check ("phys round-trip", #phys dm = SOME {xPerUnit = 2835, yPerUnit = 2835, meterUnit = true});
      check ("time round-trip",
             #time dm = SOME {year = 2026, month = 12, day = 7, hour = 18, minute = 30, second = 45});
      check ("sbit round-trip",
             case #sbit dm of
               SOME {channels} => channels = Vector.fromList [8, 8, 8]
             | NONE => false);
      check ("bKGD round-trip", #background dm = SOME (Png.BgRgb (10, 20, 30)));
      check ("all 5 text chunks round-trip", #texts dm = texts);
      check ("rawChunks preserved in order", #rawChunks dm = rawChunks);
      check ("pixels exact", Image.toCompactBytes (#image doc) = Image.toCompactBytes img)
    end

  fun testOrderingAndValidationErrors () =
    let
      val z1x1Gray = Zlib.compress Deflate.Default (Word8Vector.fromList [0w0, 0w42])
      val ihdrGray = mkIhdr (1, 1, 8, 0, false)
      val ihdrRgb = mkIhdr (1, 1, 8, 2, false)
      val ihdrIdx = mkIhdr (1, 1, 8, 3, false)
      val idatGray = mkChunk ("IDAT", z1x1Gray)
      val iend = mkIend ()
      val plte1 = mkChunk ("PLTE", Word8Vector.fromList [0w255, 0w0, 0w0])

      (* Bad signature *)
      val () = expectError ("bad signature", Png.InvalidSignature, fn () =>
        Png.inspectHeader (Word8Vector.fromList [0w0, 0w1, 0w2, 0w3, 0w4, 0w5, 0w6, 0w7]))

      (* Bad CRC *)
      val validPng = mkSimplePng (1, 1, 0, 8, Word8Vector.fromList [0w0, 0w99])
      val badCrc = Word8Vector.tabulate (Word8Vector.length validPng, fn i =>
        let val b = Word8Vector.sub (validPng, i)
        in if i = Word8Vector.length validPng - 1 then Word8.xorb (b, 0w1) else b end)
      val () = expectError ("bad CRC rejected", Png.BadCrc, fn () => Png.decode badCrc)

      (* Non-ASCII chunk type *)
      val badTag = Word8Vector.concat [
        pngSig, ihdrGray,
        Word8Vector.concat [be32 0, Word8Vector.fromList [0w49, 0w50, 0w51, 0w52], be32 0],
        idatGray, iend
      ]
      val () = expectError ("non-ASCII chunk type rejected", Png.InvalidChunk, fn () => Png.decode badTag)

      (* Unknown critical chunk *)
      val unkCrit = Word8Vector.concat [
        pngSig, ihdrGray, mkChunk ("CrIT", Word8Vector.fromList [0w1]), idatGray, iend
      ]
      val () = expectError ("unknown critical chunk rejected", Png.UnknownCriticalChunk, fn () => Png.decode unkCrit)

      (* Non-contiguous IDAT *)
      val nonContig = Word8Vector.concat [
        pngSig, ihdrGray, idatGray, mkChunk ("tEXt", Byte.stringToBytes "K\000V"), idatGray, iend
      ]
      val () = expectError ("non-contiguous IDAT rejected", Png.InvalidOrder, fn () => Png.decode nonContig)

      (* Missing IDAT *)
      val noIdat = Word8Vector.concat [pngSig, ihdrGray, iend]
      val () = expectError ("missing IDAT rejected", Png.InvalidOrder, fn () => Png.decode noIdat)

      (* Trailing data after IEND *)
      val trailing = Word8Vector.concat [validPng, Word8Vector.fromList [0w0]]
      val () = expectError ("trailing bytes after IEND rejected", Png.InvalidOrder, fn () => Png.decode trailing)

      (* Non-empty IEND *)
      val badIend = Word8Vector.concat [pngSig, ihdrGray, idatGray, mkChunk ("IEND", Word8Vector.fromList [0w0])]
      val () = expectError ("non-empty IEND rejected", Png.InvalidChunk, fn () => Png.decode badIend)

      (* PLTE forbidden on colorType 0 *)
      val plteOnGray = Word8Vector.concat [pngSig, ihdrGray, plte1, idatGray, iend]
      val () = expectError ("PLTE forbidden on gray", Png.InvalidPalette, fn () => Png.decode plteOnGray)

      (* PLTE required on colorType 3 *)
      val missingPlte = Word8Vector.concat [pngSig, ihdrIdx, idatGray, iend]
      val () = expectError ("missing PLTE on indexed", Png.InvalidPalette, fn () => Png.decode missingPlte)

      (* PLTE length not divisible by 3 *)
      val badPlteLen = Word8Vector.concat [
        pngSig, ihdrIdx, mkChunk ("PLTE", Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]), idatGray, iend
      ]
      val () = expectError ("PLTE length mod 3 <> 0", Png.InvalidPalette, fn () => Png.decode badPlteLen)

      (* PLTE too large for 1-bit indexed (max 2 entries, gave 3) *)
      val tooBigPlte = Word8Vector.concat [
        pngSig, mkIhdr (1, 1, 1, 3, false),
        mkChunk ("PLTE", Word8Vector.fromList [0w0,0w0,0w0, 0w1,0w1,0w1, 0w2,0w2,0w2]),
        idatGray, iend
      ]
      val () = expectError ("PLTE > 2^bitDepth rejected", Png.InvalidPalette, fn () => Png.decode tooBigPlte)

      (* tRNS before PLTE on indexed *)
      val trnsBeforePlte = Word8Vector.concat [
        pngSig, ihdrIdx, mkChunk ("tRNS", Word8Vector.fromList [0w0]), plte1, idatGray, iend
      ]
      val () = expectError ("tRNS before PLTE rejected", Png.InvalidOrder, fn () => Png.decode trnsBeforePlte)

      (* sRGB after PLTE *)
      val srgbAfterPlte = Word8Vector.concat [
        pngSig, ihdrIdx, plte1, mkChunk ("sRGB", Word8Vector.fromList [0w0]), idatGray, iend
      ]
      val () = expectError ("sRGB after PLTE rejected", Png.InvalidOrder, fn () => Png.decode srgbAfterPlte)

      (* Illegal IHDR colorType/bitDepth combos *)
      val () = expectError ("colorType 2 bitDepth 4 rejected", Png.InvalidHeader, fn () =>
        Png.inspectHeader (Word8Vector.concat [pngSig, mkIhdr (1, 1, 4, 2, false)]))
      val () = expectError ("colorType 3 bitDepth 16 rejected", Png.InvalidHeader, fn () =>
        Png.inspectHeader (Word8Vector.concat [pngSig, mkIhdr (1, 1, 16, 3, false)]))
      val () = expectError ("colorType 6 bitDepth 4 rejected", Png.InvalidHeader, fn () =>
        Png.inspectHeader (Word8Vector.concat [pngSig, mkIhdr (1, 1, 4, 6, false)]))
      val () = expectError ("IHDR width 0 rejected", Png.InvalidHeader, fn () =>
        Png.inspectHeader (Word8Vector.concat [pngSig, mkIhdr (0, 1, 8, 2, false)]))

      (* Duplicate IHDR *)
      val dupIhdr = Word8Vector.concat [pngSig, ihdrRgb, ihdrRgb, idatGray, iend]
      val () = expectError ("duplicate IHDR rejected", Png.InvalidOrder, fn () => Png.decode dupIhdr)
    in
      ()
    end

  fun testPngStreamAndUpdateMetadataFiles () =
    let
      val strip0 = Image.fromBytes {
        width = 4, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (24, fn i => Word8.fromInt ((i * 7 + 1) mod 256))
      }
      val strip1 = Image.fromBytes {
        width = 4, height = 3, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (36, fn i => Word8.fromInt ((i * 11 + 5) mod 256))
      }
      val p = OS.FileSys.tmpName ()
      val w = PngStream.openWriter {
        path = p, width = 4, height = 5, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque, options = Png.defaultEncodeOptions
      }
      val () = PngStream.writeRows (w, strip0)
      val () = PngStream.writeRows (w, strip1)
      val writtenN = PngStream.rowsWritten w
      val () = PngStream.closeWriter w

      val r = PngStream.openReader Png.defaultLimits p
      val hdr = PngStream.readerHeader r
      val _ = PngStream.readerMetadata r
      val rem0 = PngStream.rowsRemaining r
      val sA = Option.valOf (PngStream.readRows (r, 2))
      val rem1 = PngStream.rowsRemaining r
      val sB = Option.valOf (PngStream.readRows (r, 10))
      val sNone = PngStream.readRows (r, 1)
      val domExn = (ignore (PngStream.readRows (r, 0)); false) handle Domain => true | _ => false
      val () = PngStream.closeReader r

      val foldTotal =
        PngStream.foldRows Png.defaultLimits {path = p, stripHeight = 2}
          (fn (img, acc) => acc + Image.height img) 0

      (* Adam7 interlaced PNG streamed transparently via PngStream *)
      val adamOpts : Png.encode_options = {
        compression = #compression Png.defaultEncodeOptions,
        filter = #filter Png.defaultEncodeOptions,
        interlace = true,
        metadata = #metadata Png.defaultEncodeOptions
      }
      val fullImg = Png.decodeFile p
      val pAdam = OS.FileSys.tmpName ()
      val () = Png.writeFileWith adamOpts pAdam fullImg
      val adamRows =
        PngStream.foldRows Png.defaultLimits {path = pAdam, stripHeight = 2}
          (fn (s, acc) => acc + Image.height s) 0
      val () = OS.FileSys.remove pAdam

      (* Lossless updateMetadataFile & updateMetadataAtomic preserve exact decoded pixels *)
      fun setTxt (m : Png.metadata) : Png.metadata = {
        cicp = #cicp m, iccp = #iccp m, srgbIntent = #srgbIntent m, chrm = #chrm m,
        gamma = #gamma m, mdcv = #mdcv m, clli = #clli m, exif = #exif m,
        phys = #phys m, time = #time m, sbit = #sbit m, background = #background m,
        trnsKey = #trnsKey m,
        texts = [{keyword = "Title", text = "Streamed", compressed = false, languageTag = NONE, translatedKeyword = NONE}],
        rawChunks = #rawChunks m
      }
      val () = Png.updateMetadataFile setTxt p
      val docF = Png.decodeDocumentFile p
      val () = Png.updateMetadataAtomic (fn m => {
        cicp = #cicp m, iccp = #iccp m, srgbIntent = #srgbIntent m, chrm = #chrm m,
        gamma = #gamma m, mdcv = #mdcv m, clli = #clli m, exif = #exif m,
        phys = #phys m, time = #time m, sbit = #sbit m, background = #background m,
        trnsKey = #trnsKey m,
        texts = [{keyword = "Author", text = "Rune", compressed = false, languageTag = NONE, translatedKeyword = NONE}],
        rawChunks = #rawChunks m
      }) p
      val docA = Png.decodeDocumentFile p
      val () = OS.FileSys.remove p
    in
      check ("PngStream writer/reader strip accounting",
             writtenN = 5 andalso #width hdr = 4 andalso #height hdr = 5
             andalso rem0 = 5 andalso rem1 = 3 andalso PngStream.rowsRemaining r = 0
             andalso Image.toCompactBytes sA = Image.toCompactBytes strip0
             andalso Image.toCompactBytes sB = Image.toCompactBytes strip1
             andalso not (Option.isSome sNone)
             andalso domExn andalso foldTotal = 5 andalso adamRows = 5);
      check ("Png.updateMetadataFile & updateMetadataAtomic preserve IDAT pixels",
             length (#texts (#metadata docF)) = 1
             andalso length (#texts (#metadata docA)) = 1
             andalso #keyword (hd (#texts (#metadata docA))) = "Author"
             andalso Image.toCompactBytes (#image docA) = Image.toCompactBytes fullImg)
    end

  fun testAuditChunkValidationEdgeCases () =
    let
      val tiny = Image.fromBytes {
        width = 1, height = 1, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w10, 0w20, 0w30]
      }
      fun optsWithMeta m : Png.encode_options = {
        compression = Deflate.Fast, filter = Png.FilterNone,
        interlace = false, metadata = m
      }

      (* 1. mDCV finite huge chromaticity raises PngError InvalidChunk (not Overflow!) *)
      val hugeMdcv : Png.metadata = {
        cicp = NONE, iccp = NONE, srgbIntent = NONE, chrm = NONE, gamma = NONE,
        mdcv = SOME {rx = 1.0e30, ry = 0.3, gx = 0.3, gy = 0.6,
                     bx = 0.15, by = 0.06, wx = 0.3127, wy = 0.329,
                     maxLuminance = 1000.0, minLuminance = 0.01},
        clli = NONE, exif = NONE, phys = NONE, time = NONE, sbit = NONE,
        background = NONE, trnsKey = NONE, texts = [], rawChunks = []
      }
      val () = expectError ("mDCV huge chromaticity raises InvalidChunk (no Overflow)",
                            Png.InvalidChunk, fn () => Png.encodeWith (optsWithMeta hugeMdcv) tiny)

      (* 2. Tiny gAMA underflowing to 0 raises InvalidChunk *)
      val tinyGama : Png.metadata = {
        cicp = NONE, iccp = NONE, srgbIntent = NONE, chrm = NONE, gamma = SOME 1.0e~20,
        mdcv = NONE, clli = NONE, exif = NONE, phys = NONE, time = NONE, sbit = NONE,
        background = NONE, trnsKey = NONE, texts = [], rawChunks = []
      }
      val () = expectError ("gAMA underflowing to zero raises InvalidChunk",
                            Png.InvalidChunk, fn () => Png.encodeWith (optsWithMeta tinyGama) tiny)

      (* 3. iTXt NUL byte in languageTag or translatedKeyword rejected on encode *)
      val badItxtLang : Png.metadata = {
        cicp = NONE, iccp = NONE, srgbIntent = NONE, chrm = NONE, gamma = NONE,
        mdcv = NONE, clli = NONE, exif = NONE, phys = NONE, time = NONE, sbit = NONE,
        background = NONE, trnsKey = NONE,
        texts = [{keyword = "Comment", text = "ok", compressed = false,
                  languageTag = SOME "en\000bad", translatedKeyword = SOME "C"}],
        rawChunks = []
      }
      val () = expectError ("iTXt NUL in languageTag raises InvalidChunk",
                            Png.InvalidChunk, fn () => Png.encodeWith (optsWithMeta badItxtLang) tiny)

      (* 4. Uncompressed iTXt ignores non-zero compression method byte per PNG-3 11.3.4.5 *)
      val itxtUncompNonZeroMethod = Word8Vector.concat [
        pngSig,
        mkIhdr (1, 1, 8, 0, false),
        mkChunk ("iTXt", Byte.stringToBytes "Note\000\000\099en\000Note\000hello"),
        mkChunk ("IDAT", Zlib.compress Deflate.Default (Word8Vector.fromList [0w0, 0w55])),
        mkIend ()
      ]
      val docItxt = Png.decodeDocument itxtUncompNonZeroMethod
      val () = check ("uncompressed iTXt ignores non-zero compression method byte",
                      case #texts (#metadata docItxt) of
                        [tc] => #keyword tc = "Note" andalso #text tc = "hello" andalso not (#compressed tc)
                      | _ => false)

      (* 5. Non-contiguous APNG fdAT chunks rejected with InvalidApng *)
      val z1 = Zlib.compress Deflate.Default (Word8Vector.fromList [0w0, 0w1, 0w2, 0w3, 0w255])
      val z1a = Word8VectorSlice.vector (Word8VectorSlice.slice (z1, 0, SOME 3))
      val z1b = Word8VectorSlice.vector (Word8VectorSlice.slice (z1, 3, SOME (Word8Vector.length z1 - 3)))
      fun mkFctl (seq, w, h) =
        mkChunk ("fcTL", Word8Vector.concat [
          be32 seq, be32 w, be32 h, be32 0, be32 0, be16 1, be16 10,
          Word8Vector.fromList [0w0, 0w0]
        ])
      fun mkFdat (seq, d) = mkChunk ("fdAT", Word8Vector.concat [be32 seq, d])
      val nonContigFdat = Word8Vector.concat [
        pngSig, mkIhdr (1, 1, 8, 6, false),
        mkChunk ("acTL", Word8Vector.concat [be32 2, be32 0]),
        mkFctl (0, 1, 1),
        mkChunk ("IDAT", z1),
        mkFctl (1, 1, 1),
        mkFdat (2, z1a),
        mkChunk ("tEXt", Byte.stringToBytes "Sep\000x"),
        mkFdat (3, z1b),
        mkIend ()
      ]
      val () = expectError ("non-contiguous APNG fdAT rejected with InvalidApng",
                            Png.InvalidApng, fn () => Png.decodeDocument nonContigFdat)

      (* Ancillary chunk between fcTL and its first fdAT IS permitted *)
      val textBeforeFdat = Word8Vector.concat [
        pngSig, mkIhdr (1, 1, 8, 6, false),
        mkChunk ("acTL", Word8Vector.concat [be32 2, be32 0]),
        mkFctl (0, 1, 1),
        mkChunk ("IDAT", z1),
        mkFctl (1, 1, 1),
        mkChunk ("tEXt", Byte.stringToBytes "Sep\000x"),
        mkFdat (2, z1),
        mkIend ()
      ]
      val docOk = Png.decodeDocument textBeforeFdat
      val () = check ("ancillary chunk between fcTL and first fdAT accepted",
                      Option.isSome (#animation docOk))
    in
      ()
    end

  val tests =
    Test.describe "png/chunks"
      [Test.it "inspectHeader-O1" testInspectHeaderO1,
       Test.it "split-and-empty-IDAT" testSplitAndEmptyIdat,
       Test.it "ancillary-metadata-roundtrip" testAncillaryMetadataRoundTrip,
       Test.it "ordering-and-validation-errors" testOrderingAndValidationErrors,
       Test.it "png-stream-and-update-metadata-files" testPngStreamAndUpdateMetadataFiles,
       Test.it "audit-chunk-validation-edge-cases" testAuditChunkValidationEdgeCases]
end

structure PngChunksTestsMain =
  Main (struct val name = "png/chunks" val tests = PngChunksTests.tests end)
val () = PngChunksTestsMain.main ()
