(* libraries: test/unit unicode compress color icc exif image jpeg io *)
(* Security, malformed inputs, IFD cycle detection, 64-bit BigTIFF overflow
   guards, pre-allocation limits, decompression bomb caps, and truncation checks. *)
structure TiffSecurityTests =
struct
  val check = Expect.that

  fun expectErr (label : string, expected : Tiff.error_code, f : unit -> 'a) : unit =
    let
      val ok =
        (ignore (f ()); false)
        handle Tiff.TiffError {code, ...} => code = expected
             | _ => false
    in
      check (label, ok)
    end

  fun expectOneOf (label : string, codes : Tiff.error_code list, f : unit -> 'a) : unit =
    let
      val ok =
        (ignore (f ()); false)
        handle Tiff.TiffError {code, ...} => List.exists (fn c => c = code) codes
             | _ => false
    in
      check (label, ok)
    end

  fun bytesOf (xs : int list) = Word8Vector.fromList (List.map Word8.fromInt xs)

  fun testInvalidHeadersAndTruncation () =
    (expectErr ("empty buffer -> TruncatedData", Tiff.TruncatedData, fn () => Tiff.decode (bytesOf []));
     expectErr ("7-byte buffer -> TruncatedData", Tiff.TruncatedData,
       fn () => Tiff.decode (bytesOf [0x49, 0x49, 42, 0, 8, 0, 0]));
     expectErr ("bad byte order XX -> InvalidHeader", Tiff.InvalidHeader,
       fn () => Tiff.decode (bytesOf [0x58, 0x58, 42, 0, 8, 0, 0, 0]));
     expectErr ("bad magic 0x002C -> InvalidHeader", Tiff.InvalidHeader,
       fn () => Tiff.decode (bytesOf [0x49, 0x49, 44, 0, 8, 0, 0, 0]));
     expectErr ("zero firstIfd -> InvalidIfd", Tiff.InvalidIfd,
       fn () => Tiff.decode (bytesOf [0x49, 0x49, 42, 0, 0, 0, 0, 0]));
     expectErr ("firstIfd inside header -> InvalidIfd", Tiff.InvalidIfd,
       fn () => Tiff.decode (bytesOf [0x49, 0x49, 42, 0, 4, 0, 0, 0]));
     expectErr ("BigTIFF truncated 12B -> TruncatedData", Tiff.TruncatedData,
       fn () => Tiff.decode (bytesOf [0x49, 0x49, 43, 0, 8, 0, 0, 0, 16, 0, 0, 0]));
     expectErr ("BigTIFF offsetSize <> 8 -> InvalidHeader", Tiff.InvalidHeader,
       fn () => Tiff.decode (bytesOf [0x49, 0x49, 43, 0, 4, 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0]));
     expectErr ("BigTIFF reserved <> 0 -> InvalidHeader", Tiff.InvalidHeader,
       fn () => Tiff.decode (bytesOf [0x49, 0x49, 43, 0, 8, 0, 1, 0, 16, 0, 0, 0, 0, 0, 0, 0])))

  fun testCyclicIfds () =
    let
      (* Classic TIFF self-loop: IFD0 at 8 has 0 entries and nextIfd = 8 *)
      val selfLoop = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        0, 0, 8, 0, 0, 0
      ]
      (* Classic TIFF 2-cycle: IFD0 at 8 -> IFD1 at 14 -> IFD0 at 8 *)
      val twoCycle = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        0, 0, 14, 0, 0, 0,
        0, 0, 8, 0, 0, 0
      ]
      (* BigTIFF self-loop: IFD0 at 16 has 0 entries and nextIfd = 16 *)
      val bigLoop = bytesOf [
        0x49, 0x49, 43, 0, 8, 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,
        16, 0, 0, 0, 0, 0, 0, 0
      ]
      (* ExifIFD sub-IFD cycle pointing back to IFD0 (offset 8)! *)
      val subIfdCycle = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        6, 0,
        (* 256 Width=1 *) 0x00,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        (* 257 Height=1 *) 0x01,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        (* 258 BPS=8 *) 0x02,0x01, 3,0, 1,0,0,0, 8,0,0,0,
        (* 262 Photo=1 *) 0x06,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        (* 273 StripOff=86 *) 0x11,0x01, 4,0, 1,0,0,0, 86,0,0,0,
        (* 34665 ExifIFD=8 (cycle!) *) 0x69,0x87, 4,0, 1,0,0,0, 8,0,0,0,
        0, 0, 0, 0,
        0x42
      ]
    in
      expectErr ("self-loop IFD0 -> CyclicIfd (inspectHeaders)", Tiff.CyclicIfd,
        fn () => Tiff.inspectHeaders selfLoop);
      expectErr ("self-loop IFD0 -> CyclicIfd (decode)", Tiff.CyclicIfd,
        fn () => Tiff.decode selfLoop);
      expectErr ("2-cycle IFD0->IFD1->IFD0 -> CyclicIfd", Tiff.CyclicIfd,
        fn () => Tiff.inspectHeaders twoCycle);
      expectErr ("BigTIFF self-loop -> CyclicIfd", Tiff.CyclicIfd,
        fn () => Tiff.inspectHeaders bigLoop);
      expectErr ("ExifIFD pointing to IFD0 -> CyclicIfd", Tiff.CyclicIfd,
        fn () => Tiff.decode subIfdCycle)
    end

  fun testBigTiff64BitOverflowGuards () =
    let
      (* Huge firstIfd = 0xFFFFFFFFFFFFFFFF *)
      val hugeFirstIfd = bytesOf [
        0x49, 0x49, 43, 0, 8, 0, 0, 0,
        0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF
      ]
      (* Huge IFD entry count = 0xFFFFFFFFFFFFFFFF *)
      val hugeEntryCount = bytesOf [
        0x49, 0x49, 43, 0, 8, 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0,
        0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
        0, 0, 0, 0, 0, 0, 0, 0
      ]
      (* Huge tag element count = 0x7FFFFFFFFFFFFFFF (DOUBLE 8B -> overflows 63-bit int!) *)
      val hugeTagCount = bytesOf [
        0x49, 0x49, 43, 0, 8, 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0,
        1, 0, 0, 0, 0, 0, 0, 0,
        0x00, 0x01, 12, 0,
        0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x7F,
        16, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0
      ]
      (* Huge out-of-line tag offset = 0x8000000000000000 *)
      val hugeTagOffset = bytesOf [
        0x49, 0x49, 43, 0, 8, 0, 0, 0, 16, 0, 0, 0, 0, 0, 0, 0,
        1, 0, 0, 0, 0, 0, 0, 0,
        0x00, 0x01, 1, 0,
        16, 0, 0, 0, 0, 0, 0, 0,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x80,
        0, 0, 0, 0, 0, 0, 0, 0
      ]
    in
      expectOneOf ("BigTIFF u64 max firstIfd -> InvalidIfd/LimitExceeded",
        [Tiff.InvalidIfd, Tiff.LimitExceeded], fn () => Tiff.decode hugeFirstIfd);
      expectOneOf ("BigTIFF u64 max entry count -> LimitExceeded/InvalidIfd",
        [Tiff.LimitExceeded, Tiff.InvalidIfd], fn () => Tiff.decode hugeEntryCount);
      expectOneOf ("BigTIFF u64 max tag count -> LimitExceeded/InvalidIfd",
        [Tiff.LimitExceeded, Tiff.InvalidIfd], fn () => Tiff.decode hugeTagCount);
      expectOneOf ("BigTIFF u64 huge out-of-line offset -> InvalidIfd/LimitExceeded",
        [Tiff.InvalidIfd, Tiff.LimitExceeded], fn () => Tiff.decode hugeTagOffset)
    end

  fun testPreAllocationLimitsAndBombs () =
    let
      val img = Image.fromBytes {
        width = 16, height = 12, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (16 * 12 * 3, fn _ => 0w0)
      }
      val enc = Tiff.encode img
      val twoPages = Tiff.encodeDocument [(Tiff.defaultEncodeOptions, img), (Tiff.defaultEncodeOptions, img)]
      val withIcc = Tiff.encodeWith {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Deflate, predictor = Tiff.PredNone,
        storage = Tiff.Strips 12, jpegQuality = 85,
        dpi = NONE, orientation = NONE, exif = NONE,
        icc = SOME (Icc.srgbProfile ()), extraTags = []
      } img

      (* ZLIB decompression bomb: claims 2x2 (4 bytes) but strip decompresses to 2000 bytes! *)
      val bombPayload = Zlib.compress Deflate.Best (Word8Vector.tabulate (2000, fn _ => 0w65))
      val bLen = Word8Vector.length bombPayload
      val stripOff = 8 + 2 + 8 * 12 + 4
      val bombTiff = Word8Vector.concat [
        bytesOf [
          0x49, 0x49, 42, 0, 8, 0, 0, 0,
          8, 0,
          0x00,0x01, 4,0, 1,0,0,0, 2,0,0,0,
          0x01,0x01, 4,0, 1,0,0,0, 2,0,0,0,
          0x02,0x01, 3,0, 1,0,0,0, 8,0,0,0,
          0x03,0x01, 3,0, 1,0,0,0, 8,0,0,0,
          0x06,0x01, 3,0, 1,0,0,0, 1,0,0,0,
          0x11,0x01, 4,0, 1,0,0,0, stripOff,0,0,0,
          0x16,0x01, 4,0, 1,0,0,0, 2,0,0,0,
          0x17,0x01, 4,0, 1,0,0,0, bLen mod 256, bLen div 256, 0, 0,
          0, 0, 0, 0
        ],
        bombPayload
      ]

      (* PackBits bomb: claims 2x2 (4 bytes) but strip expands to 128 bytes *)
      val pbBomb = Word8Vector.fromList [0wx81, 0wx41] (* 128 copies of 'A' *)
      val pbTiff = Word8Vector.concat [
        bytesOf [
          0x49, 0x49, 42, 0, 8, 0, 0, 0,
          8, 0,
          0x00,0x01, 4,0, 1,0,0,0, 2,0,0,0,
          0x01,0x01, 4,0, 1,0,0,0, 2,0,0,0,
          0x02,0x01, 3,0, 1,0,0,0, 8,0,0,0,
          0x03,0x01, 3,0, 1,0,0,0, 0x05,0x80,0,0, (* 32773 *)
          0x06,0x01, 3,0, 1,0,0,0, 1,0,0,0,
          0x11,0x01, 4,0, 1,0,0,0, stripOff,0,0,0,
          0x16,0x01, 4,0, 1,0,0,0, 2,0,0,0,
          0x17,0x01, 4,0, 1,0,0,0, 2,0,0,0,
          0, 0, 0, 0
        ],
        pbBomb
      ]

      (* Corrupt Deflate strip -> DecompressionFailed *)
      val badDeflTiff = Word8Vector.concat [
        bytesOf [
          0x49, 0x49, 42, 0, 8, 0, 0, 0,
          8, 0,
          0x00,0x01, 4,0, 1,0,0,0, 2,0,0,0,
          0x01,0x01, 4,0, 1,0,0,0, 2,0,0,0,
          0x02,0x01, 3,0, 1,0,0,0, 8,0,0,0,
          0x03,0x01, 3,0, 1,0,0,0, 8,0,0,0,
          0x06,0x01, 3,0, 1,0,0,0, 1,0,0,0,
          0x11,0x01, 4,0, 1,0,0,0, stripOff,0,0,0,
          0x16,0x01, 4,0, 1,0,0,0, 2,0,0,0,
          0x17,0x01, 4,0, 1,0,0,0, 4,0,0,0,
          0, 0, 0, 0
        ],
        bytesOf [0x78, 0x9C, 0xFF, 0xFF]
      ]
    in
      expectErr ("maxWidth enforced -> LimitExceeded", Tiff.LimitExceeded,
        fn () => Tiff.decodeWithLimits {maxWidth = 8, maxHeight = 100, maxPixels = 10000, maxPages = 10, maxMetadataBytes = 10000} enc);
      expectErr ("maxHeight enforced -> LimitExceeded", Tiff.LimitExceeded,
        fn () => Tiff.decodeWithLimits {maxWidth = 100, maxHeight = 8, maxPixels = 10000, maxPages = 10, maxMetadataBytes = 10000} enc);
      expectErr ("maxPixels enforced -> LimitExceeded", Tiff.LimitExceeded,
        fn () => Tiff.decodeWithLimits {maxWidth = 100, maxHeight = 100, maxPixels = 100, maxPages = 10, maxMetadataBytes = 10000} enc);
      expectErr ("maxPages enforced -> LimitExceeded", Tiff.LimitExceeded,
        fn () => Tiff.decodeDocumentWithLimits {maxWidth = 100, maxHeight = 100, maxPixels = 10000, maxPages = 1, maxMetadataBytes = 10000} twoPages);
      expectErr ("maxMetadataBytes enforced on ICC -> LimitExceeded", Tiff.LimitExceeded,
        fn () => Tiff.decodeWithLimits {maxWidth = 100, maxHeight = 100, maxPixels = 10000, maxPages = 10, maxMetadataBytes = 64} withIcc);
      expectErr ("ZLIB strip bomb -> LimitExceeded", Tiff.LimitExceeded,
        fn () => Tiff.decode bombTiff);
      expectErr ("PackBits strip bomb -> LimitExceeded", Tiff.LimitExceeded,
        fn () => Tiff.decode pbTiff);
      expectErr ("corrupt ZLIB strip -> DecompressionFailed", Tiff.DecompressionFailed,
        fn () => Tiff.decode badDeflTiff)
    end

  fun testMissingTagsAndUnsupportedVariants () =
    let
      (* Missing PhotometricInterpretation (262) *)
      val noPhoto = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        2, 0,
        0x00,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x01,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0, 0, 0, 0
      ]
      (* Unsupported Compression = 99 *)
      val badComp = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        4, 0,
        0x00,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x01,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x03,0x01, 3,0, 1,0,0,0, 99,0,0,0,
        0x06,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0, 0, 0, 0
      ]
      (* Unsupported Photometric = 99 *)
      val badPhoto = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        4, 0,
        0x00,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x01,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x02,0x01, 3,0, 1,0,0,0, 8,0,0,0,
        0x06,0x01, 3,0, 1,0,0,0, 99,0,0,0,
        0, 0, 0, 0
      ]
      (* Unsupported BitsPerSample = 24 *)
      val badBps = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        4, 0,
        0x00,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x01,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x02,0x01, 3,0, 1,0,0,0, 24,0,0,0,
        0x06,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0, 0, 0, 0
      ]
      (* PaletteColor missing ColorMap (320) *)
      val noColorMap = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        4, 0,
        0x00,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x01,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0x02,0x01, 3,0, 1,0,0,0, 8,0,0,0,
        0x06,0x01, 3,0, 1,0,0,0, 3,0,0,0,
        0, 0, 0, 0
      ]
      val dummyImg = Image.fromBytes {
        width = 2, height = 2, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w0,0w1,0w2,0w3]
      }
      val tiffFile = OS.FileSys.tmpName () ^ ".tiff"
      val bigDummy = Image.fromBytes {
        width = 32, height = 32, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (1024, fn i => Word8.fromInt (i mod 251))
      }
      val () = Tiff.writeFile tiffFile bigDummy
      val tightTiffLim : Tiff.limits = {
        maxWidth = 1, maxHeight = 1, maxPixels = 1, maxPages = 1, maxMetadataBytes = 0
      }
      val tiffBigFile = OS.FileSys.tmpName () ^ ".big.tiff"
      val out = BinIO.openOut tiffBigFile
      val () = (BinIO.output (out, Word8Vector.tabulate (70000, fn _ => 0w0)); BinIO.closeOut out)
               handle e => (BinIO.closeOut out handle _ => (); raise e)
    in
      expectErr ("missing Photometric -> MissingRequiredTag", Tiff.MissingRequiredTag,
        fn () => Tiff.inspectHeaders noPhoto);
      expectErr ("unknown Compression 99 -> UnsupportedCompression", Tiff.UnsupportedCompression,
        fn () => Tiff.inspectHeaders badComp);
      expectErr ("unknown Photometric 99 -> UnsupportedPhotometric", Tiff.UnsupportedPhotometric,
        fn () => Tiff.decode badPhoto);
      expectErr ("unsupported BitsPerSample 24 -> UnsupportedBitDepth", Tiff.UnsupportedBitDepth,
        fn () => Tiff.decode badBps);
      expectErr ("PaletteColor without ColorMap -> MissingRequiredTag", Tiff.MissingRequiredTag,
        fn () => Tiff.decode noColorMap);
      expectErr ("encodeDocument [] -> InvalidIfd", Tiff.InvalidIfd,
        fn () => Tiff.encodeDocument []);
      expectErr ("PredFloatingPoint on Gray8 -> UnsupportedBitDepth", Tiff.UnsupportedBitDepth,
        fn () => Tiff.encodeWith {
          byteOrder = Tiff.LittleEndian, bigTiff = false,
          compression = Tiff.Deflate, predictor = Tiff.PredFloatingPoint,
          storage = Tiff.Strips 2, jpegQuality = 85,
          dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
        } dummyImg);
      expectErr ("B7: Tiff.decodeFileWithLimits enforces bounded file read",
        Tiff.LimitExceeded, fn () => Tiff.decodeFileWithLimits tightTiffLim tiffFile);
      expectErr ("B7: Tiff.decodeFileWithLimits FileTooLarge wraps as LimitExceeded",
        Tiff.LimitExceeded, fn () => Tiff.decodeFileWithLimits tightTiffLim tiffBigFile);
      expectErr ("B7: Tiff.decodeDocumentFileWithLimits FileTooLarge wraps as LimitExceeded",
        Tiff.LimitExceeded, fn () => Tiff.decodeDocumentFileWithLimits tightTiffLim tiffBigFile);
      OS.FileSys.remove tiffFile handle _ => ();
      OS.FileSys.remove tiffBigFile handle _ => ()
    end

  fun testAuditHardeningRegressions () =
    let
      (* 1. 48-byte SamplesPerPixel = 200,000,000 OOM bomb *)
      val sppBomb = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        4, 0,
        (* 256 ImageWidth = 1 *) 0x00,0x01, 4,0, 1,0,0,0, 1,0,0,0,
        (* 257 ImageLength = 1 *) 0x01,0x01, 4,0, 1,0,0,0, 1,0,0,0,
        (* 262 Photometric = 1 *) 0x06,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        (* 277 SamplesPerPixel = 200000000 *) 0x15,0x01, 4,0, 1,0,0,0, 0x00,0xC2,0xEB,0x0B,
        0, 0, 0, 0
      ]

      (* 2. Oversized scalar structural tag (ImageWidth count = 2000) -> LimitExceeded *)
      val wideScalarOff = 8 + 2 + 12 + 4
      val wideScalarTag = Word8Vector.concat [
        bytesOf [
          0x49, 0x49, 42, 0, 8, 0, 0, 0,
          1, 0,
          (* 256 ImageWidth, LONG, count=2000 *) 0x00,0x01, 4,0, 0xD0,0x07,0,0, wideScalarOff,0,0,0,
          0, 0, 0, 0
        ],
        Word8Vector.tabulate (8000, fn _ => 0w0)
      ]

      (* 3. Duplicate structural tag amplification (2000 duplicate ColorMap tags pointing to same 1536B) *)
      val nDup = 2000
      val nEnt = 7 + nDup
      val cmapOff = 8 + 2 + nEnt * 12 + 4
      val pxOff = cmapOff + 1536
      fun le16 x = [x mod 256, (x div 256) mod 256]
      fun le32 x = [x mod 256, (x div 256) mod 256, (x div 65536) mod 256, (x div 16777216) mod 256]
      fun entry (tag, ftype, cnt, v32) =
        bytesOf (le16 tag @ le16 ftype @ le32 cnt @ le32 v32)
      val dupCmapEntries =
        List.tabulate (nDup, fn _ => entry (320, 3, 768, cmapOff))
      val dupTiff = Word8Vector.concat (
        [bytesOf ([0x49, 0x49, 42, 0, 8, 0, 0, 0] @ le16 nEnt),
         entry (256, 4, 1, 1),
         entry (257, 4, 1, 1),
         entry (258, 3, 1, 8),
         entry (259, 3, 1, 1),
         entry (262, 3, 1, 3),
         entry (273, 4, 1, pxOff),
         entry (279, 4, 1, 1)]
        @ dupCmapEntries
        @ [bytesOf [0, 0, 0, 0],
           Word8Vector.tabulate (1536, fn _ => 0w0),
           bytesOf [0]])

      (* 4. ExifIFD -> IFD0 cycle via TiffStream.openReader *)
      val subIfdCycle = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        6, 0,
        0x00,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x01,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x02,0x01, 3,0, 1,0,0,0, 8,0,0,0,
        0x06,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x11,0x01, 4,0, 1,0,0,0, 86,0,0,0,
        0x69,0x87, 4,0, 1,0,0,0, 8,0,0,0,
        0, 0, 0, 0,
        0x42
      ]
      val cycPath = OS.FileSys.tmpName () ^ ".exifcyc.tif"
      val outC = BinIO.openOut cycPath
      val () = (BinIO.output (outC, subIfdCycle); BinIO.closeOut outC)
               handle e => (BinIO.closeOut outC handle _ => (); raise e)

      (* 5. Crafted YCbCr with extreme YCbCrCoefficients -> must NOT raise Overflow *)
      val ycbcrExtreme = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        10, 0,
        (* 256 Width=2 *) 0x00,0x01, 3,0, 1,0,0,0, 2,0,0,0,
        (* 257 Height=2 *) 0x01,0x01, 3,0, 1,0,0,0, 2,0,0,0,
        (* 258 BPS=[8,8,8] at 134 *) 0x02,0x01, 3,0, 3,0,0,0, 134,0,0,0,
        (* 259 Comp=1 *) 0x03,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        (* 262 Photo=6 *) 0x06,0x01, 3,0, 1,0,0,0, 6,0,0,0,
        (* 273 StripOff=164 *) 0x11,0x01, 4,0, 1,0,0,0, 164,0,0,0,
        (* 277 SPP=3 *) 0x15,0x01, 3,0, 1,0,0,0, 3,0,0,0,
        (* 279 StripCnt=12 *) 0x17,0x01, 4,0, 1,0,0,0, 12,0,0,0,
        (* 529 YCbCrCoeffs at 140 *) 0x11,0x02, 5,0, 3,0,0,0, 140,0,0,0,
        (* 530 YCbCrSub=[1,1] *) 0x12,0x02, 3,0, 2,0,0,0, 1,0,1,0,
        0, 0, 0, 0,
        (* 134: BPS *) 8,0, 8,0, 8,0,
        (* 140: Coeffs: (0xFFFFFFFF,1), (1,100000), (0xFFFFFFFF,1) *)
        0xFF,0xFF,0xFF,0xFF, 1,0,0,0,
        1,0,0,0, 0xA0,0x86,0x01,0x00,
        0xFF,0xFF,0xFF,0xFF, 1,0,0,0,
        (* 164: 4 pixels of Y=128,Cb=128,Cr=128 *)
        128,128,128, 128,128,128, 128,128,128, 128,128,128
      ]

      (* 6. Crafted YCbCr with spp=1 / bpc=16 via TiffStream.readWindowBands -> TiffError, not Subscript *)
      val ycbcrSpp1 = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        8, 0,
        0x00,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x01,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x02,0x01, 3,0, 1,0,0,0, 8,0,0,0,
        0x03,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x06,0x01, 3,0, 1,0,0,0, 6,0,0,0,
        0x11,0x01, 4,0, 1,0,0,0, 110,0,0,0,
        0x15,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x17,0x01, 4,0, 1,0,0,0, 3,0,0,0,
        0, 0, 0, 0,
        128, 128, 128
      ]
      val ycbcrBpc16 = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        8, 0,
        0x00,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x01,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x02,0x01, 3,0, 3,0,0,0, 110,0,0,0,
        0x03,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x06,0x01, 3,0, 1,0,0,0, 6,0,0,0,
        0x11,0x01, 4,0, 1,0,0,0, 116,0,0,0,
        0x15,0x01, 3,0, 1,0,0,0, 3,0,0,0,
        0x17,0x01, 4,0, 1,0,0,0, 6,0,0,0,
        0, 0, 0, 0,
        16,0, 16,0, 16,0,
        0,0, 0,0, 0,0
      ]

      (* 7. Crafted CCITT Group 4 with BitsPerSample = 8 -> UnsupportedBitDepth *)
      val ccittBps8 = bytesOf [
        0x49, 0x49, 42, 0, 8, 0, 0, 0,
        7, 0,
        0x00,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x01,0x01, 3,0, 1,0,0,0, 1,0,0,0,
        0x02,0x01, 3,0, 1,0,0,0, 8,0,0,0,
        0x03,0x01, 3,0, 1,0,0,0, 4,0,0,0,
        0x06,0x01, 3,0, 1,0,0,0, 0,0,0,0,
        0x11,0x01, 4,0, 1,0,0,0, 98,0,0,0,
        0x17,0x01, 4,0, 1,0,0,0, 2,0,0,0,
        0, 0, 0, 0,
        0x00, 0x00
      ]

      val tinyGray = Image.fromBytes {
        width = 1, height = 1, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w42]
      }
      val badRawTag : Tiff.raw_tag = {
        tag = 65000, fieldType = 4,
        count = Option.getOpt (Int.maxInt, 1073741823),
        bytes = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]
      }
      val ycbcrDec = Tiff.decode ycbcrExtreme
      val dupDec = Tiff.decode dupTiff
    in
      expectErr ("48-byte SamplesPerPixel=200M bomb -> LimitExceeded (inspectHeaders)",
        Tiff.LimitExceeded, fn () => Tiff.inspectHeaders sppBomb);
      expectErr ("48-byte SamplesPerPixel=200M bomb -> LimitExceeded (decode)",
        Tiff.LimitExceeded, fn () => Tiff.decode sppBomb);
      expectErr ("oversized scalar structural tag count -> LimitExceeded",
        Tiff.LimitExceeded, fn () => Tiff.inspectHeaders wideScalarTag);
      check ("2000 duplicate ColorMap tags bounded & decode cleanly",
        Image.width dupDec = 1 andalso Image.height dupDec = 1);
      expectErr ("TiffStream.openReader catches ExifIFD->IFD0 cycle -> CyclicIfd",
        Tiff.CyclicIfd, fn () => TiffStream.openReader Tiff.defaultLimits cycPath);
      OS.FileSys.remove cycPath handle _ => ();
      check ("extreme YCbCrCoefficients decodes cleanly without Overflow",
        Image.width ycbcrDec = 2 andalso Image.height ycbcrDec = 2);
      let
        val r1 = TiffStream.openTiledReaderFromSource Tiff.defaultLimits (ByteSource.fromBytes ycbcrSpp1)
        val () = expectErr ("readWindowBands YCbCr spp=1 -> InvalidIfd (not Subscript)",
          Tiff.InvalidIfd,
          fn () => TiffStream.readWindowBands (r1, 0, {x = 0, y = 0, width = 1, height = 1}))
        val () = TiffStream.closeTiledReader r1
        val r2 = TiffStream.openTiledReaderFromSource Tiff.defaultLimits (ByteSource.fromBytes ycbcrBpc16)
        val () = expectErr ("readWindowBands YCbCr bpc=16 -> UnsupportedBitDepth (not Subscript)",
          Tiff.UnsupportedBitDepth,
          fn () => TiffStream.readWindowBands (r2, 0, {x = 0, y = 0, width = 1, height = 1}))
        val () = TiffStream.closeTiledReader r2
      in () end;
      expectErr ("CCITT Group 4 with BitsPerSample=8 -> UnsupportedBitDepth",
        Tiff.UnsupportedBitDepth, fn () => Tiff.decode ccittBps8);
      expectErr ("huge raw_tag count in extraTags -> InvalidIfd (not Overflow)",
        Tiff.InvalidIfd,
        fn () => Tiff.encodeWith {
          byteOrder = Tiff.LittleEndian, bigTiff = false,
          compression = Tiff.Uncompressed, predictor = Tiff.PredNone,
          storage = Tiff.Strips 1, jpegQuality = 85,
          dpi = NONE, orientation = NONE, exif = NONE, icc = NONE,
          extraTags = [badRawTag]
        } tinyGray)
    end

  val tests =
    Test.describe "tiff/security"
      [Test.it "invalid-headers-and-truncation" testInvalidHeadersAndTruncation,
       Test.it "cyclic-ifds-classic-bigtiff-subifd" testCyclicIfds,
       Test.it "bigtiff-64bit-overflow-guards" testBigTiff64BitOverflowGuards,
       Test.it "preallocation-limits-and-decompression-bombs" testPreAllocationLimitsAndBombs,
       Test.it "missing-tags-and-unsupported-variants" testMissingTagsAndUnsupportedVariants,
       Test.it "audit-hardening-regressions" testAuditHardeningRegressions]
end

structure TiffSecurityTestsMain =
  Main (struct val name = "tiff/security" val tests = TiffSecurityTests.tests end)
val () = TiffSecurityTestsMain.main ()
