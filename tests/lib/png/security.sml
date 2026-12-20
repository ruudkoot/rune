(* libraries: test/unit io unicode checksum compress color icc exif image png *)
(* PNG M5-M6 security and bomb-resistance tests: pre-allocation IHDR dimension
   and pixel-count limits, bounded ZLIB decompression bombs in IDAT/zTXt/iTXt/iCCP,
   metadata byte-budget caps, APNG maxFrames bomb, out-of-range indexed pixels,
   truncated streams, and malformed ZLIB streams. *)
structure PngSecurityTests =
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

  fun mkIhdr (w, h, bd, ct) =
    mkChunk ("IHDR", Word8Vector.concat [
      be32 w, be32 h,
      Word8Vector.fromList [Word8.fromInt bd, Word8.fromInt ct, 0w0, 0w0, 0w0]
    ])

  fun mkIend () = mkChunk ("IEND", Word8Vector.fromList [])

  fun testIhdrDimensionAndPixelBombs () =
    let
      val tinyIdat = mkChunk ("IDAT", Zlib.compress Deflate.Default (Word8Vector.fromList [0w0]))
      val iend = mkIend ()

      (* 65535 x 65535 exceeds default maxWidth (32768) and maxPixels (64M) BEFORE allocation *)
      val hugeBomb = Word8Vector.concat [pngSig, mkIhdr (65535, 65535, 8, 6), tinyIdat, iend]
      val () = expectError ("65535x65535 rejected by defaultLimits",
                            Png.LimitExceeded, fn () => Png.decode hugeBomb)

      (* 10000 x 10000 = 100 MP <= 32768 width/height, but exceeds default maxPixels (64 MP) *)
      val pixelBomb = Word8Vector.concat [pngSig, mkIhdr (10000, 10000, 8, 6), tinyIdat, iend]
      val () = expectError ("100MP rejected by default maxPixels",
                            Png.LimitExceeded, fn () => Png.decode pixelBomb)

      (* Custom tight limits *)
      val tight : Png.limits = {
        maxWidth = 10, maxHeight = 10, maxPixels = 50,
        maxMetadataBytes = 1024, maxFrames = 4
      }
      val wide = Word8Vector.concat [pngSig, mkIhdr (11, 2, 8, 0), tinyIdat, iend]
      val tall = Word8Vector.concat [pngSig, mkIhdr (2, 11, 8, 0), tinyIdat, iend]
      val manyPix = Word8Vector.concat [pngSig, mkIhdr (8, 8, 8, 0), tinyIdat, iend]
    in
      expectError ("tight maxWidth rejects 11x2", Png.LimitExceeded, fn () => Png.decodeWithLimits tight wide);
      expectError ("tight maxHeight rejects 2x11", Png.LimitExceeded, fn () => Png.decodeWithLimits tight tall);
      expectError ("tight maxPixels rejects 8x8", Png.LimitExceeded, fn () => Png.decodeWithLimits tight manyPix)
    end

  fun testZlibDecompressionBombs () =
    let
      (* 1x1 Gray8 expects exactly 2 unfiltered bytes, but IDAT inflates to 65536 zero bytes! *)
      val bombPayload = Word8Vector.tabulate (65536, fn _ => 0w0)
      val bombZlib = Zlib.compress Deflate.Best bombPayload
      val idatBomb = Word8Vector.concat [
        pngSig, mkIhdr (1, 1, 8, 0), mkChunk ("IDAT", bombZlib), mkIend ()
      ]
      val () = expectError ("IDAT ZLIB bomb rejected with LimitExceeded",
                            Png.LimitExceeded, fn () => Png.decode idatBomb)

      (* Metadata ZLIB bombs in zTXt, iTXt, and iCCP with tight maxMetadataBytes = 512 *)
      val tightMeta : Png.limits = {
        maxWidth = 64, maxHeight = 64, maxPixels = 4096,
        maxMetadataBytes = 512, maxFrames = 4
      }
      val goodIdat = mkChunk ("IDAT", Zlib.compress Deflate.Default (Word8Vector.fromList [0w0, 0w7]))
      val ihdr1x1 = mkIhdr (1, 1, 8, 0)
      val iend = mkIend ()

      val ztxtBomb = Word8Vector.concat [
        pngSig, ihdr1x1,
        mkChunk ("zTXt", Word8Vector.concat [Byte.stringToBytes "Bomb", Word8Vector.fromList [0w0, 0w0], bombZlib]),
        goodIdat, iend
      ]
      val () = expectError ("zTXt ZLIB bomb rejected with LimitExceeded",
                            Png.LimitExceeded, fn () => Png.decodeWithLimits tightMeta ztxtBomb)

      val itxtBomb = Word8Vector.concat [
        pngSig, ihdr1x1,
        mkChunk ("iTXt", Word8Vector.concat [
          Byte.stringToBytes "Bomb", Word8Vector.fromList [0w0, 0w1, 0w0, 0w0, 0w0], bombZlib
        ]),
        goodIdat, iend
      ]
      val () = expectError ("iTXt ZLIB bomb rejected with LimitExceeded",
                            Png.LimitExceeded, fn () => Png.decodeWithLimits tightMeta itxtBomb)

      val iccpBomb = Word8Vector.concat [
        pngSig, ihdr1x1,
        mkChunk ("iCCP", Word8Vector.concat [
          Byte.stringToBytes "Bomb", Word8Vector.fromList [0w0, 0w0], bombZlib
        ]),
        goodIdat, iend
      ]
      val () = expectError ("iCCP ZLIB bomb rejected with LimitExceeded",
                            Png.LimitExceeded, fn () => Png.decodeWithLimits tightMeta iccpBomb)

      (* Raw unknown ancillary chunk exceeding maxMetadataBytes *)
      val rawBig = Word8Vector.concat [
        pngSig, ihdr1x1,
        mkChunk ("tEST", Word8Vector.tabulate (600, fn _ => 0w1)),
        goodIdat, iend
      ]
      val () = expectError ("raw chunk exceeding maxMetadataBytes rejected",
                            Png.LimitExceeded, fn () => Png.decodeWithLimits tightMeta rawBig)

      (* APNG numFrames > maxFrames bomb *)
      val frameBomb = Word8Vector.concat [
        pngSig, ihdr1x1,
        mkChunk ("acTL", Word8Vector.concat [be32 100, be32 0]),
        goodIdat, iend
      ]
      val () = expectError ("APNG numFrames=100 rejected by default maxFrames=64",
                            Png.LimitExceeded, fn () => Png.decodeDocument frameBomb)
    in
      ()
    end

  fun testTruncationAndMalformedPayloads () =
    let
      val img = Image.fromBytes {
        width = 2, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (12, Word8.fromInt)
      }
      val valid = Png.encode img
      val n = Word8Vector.length valid

      (* Truncating at EVERY single byte prefix 0 .. n-1 must raise PngError (never Subscript!) *)
      fun checkPrefix len =
        let
          val pref = Word8VectorSlice.vector (Word8VectorSlice.slice (valid, 0, SOME len))
          val raisedPngErr =
            (ignore (Png.decode pref); false)
            handle Png.PngError _ => true
        in
          if raisedPngErr then ()
          else check ("truncated prefix len=" ^ Int.toString len ^ " must raise PngError", false)
        end
      val () = List.app checkPrefix (List.tabulate (n, fn i => i))
      val () = check ("all " ^ Int.toString n ^ " truncated prefixes cleanly rejected", true)

      (* Truncated unfiltered scanline data inside valid ZLIB stream *)
      val shortRaw = Word8Vector.concat [
        pngSig, mkIhdr (2, 2, 8, 0),
        mkChunk ("IDAT", Zlib.compress Deflate.Default (Word8Vector.fromList [0w0, 0w1, 0w2])),
        mkIend ()
      ]
      val () = expectError ("short inflated scanlines rejected with TruncatedData",
                            Png.TruncatedData, fn () => Png.decode shortRaw)

      (* Corrupted ZLIB stream *)
      val badZlib = Word8Vector.concat [
        pngSig, mkIhdr (1, 1, 8, 0),
        mkChunk ("IDAT", Word8Vector.fromList [0wx78, 0wx9C, 0wxFF, 0wxFF, 0wx00]),
        mkIend ()
      ]
      val () = expectError ("corrupted ZLIB stream rejected with InvalidZlib",
                            Png.InvalidZlib, fn () => Png.decode badZlib)

      (* Out-of-range indexed pixel index (PLTE has 2 entries, pixel has index 5) *)
      val badIdx = Word8Vector.concat [
        pngSig, mkIhdr (1, 1, 8, 3),
        mkChunk ("PLTE", Word8Vector.fromList [0w0,0w0,0w0, 0w255,0w255,0w255]),
        mkChunk ("IDAT", Zlib.compress Deflate.Default (Word8Vector.fromList [0w0, 0w5])),
        mkIend ()
      ]
      val () = expectError ("out-of-range palette pixel rejected with InvalidPalette",
                            Png.InvalidPalette, fn () => Png.decode badIdx)

      (* Forbidden tRNS on colorType 4 and 6 *)
      val trnsOnRgba = Word8Vector.concat [
        pngSig, mkIhdr (1, 1, 8, 6),
        mkChunk ("tRNS", Word8Vector.fromList [0w0, 0w0]),
        mkChunk ("IDAT", Zlib.compress Deflate.Default (Word8Vector.fromList [0w0, 0w1, 0w2, 0w3, 0w4])),
        mkIend ()
      ]
      val () = expectError ("tRNS forbidden on colorType 6", Png.InvalidChunk, fn () => Png.decode trnsOnRgba)
    in
      ()
    end

  fun testBoundedFileAndStreamGuards () =
    let
      val tmpPng = OS.FileSys.tmpName () ^ ".png"
      val tinyImg = Image.fromBytes {
        width = 2, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (12, Word8.fromInt)
      }
      val interlacedPng = Png.encodeWith {
        compression = Deflate.Fast, filter = Png.FilterPaeth, interlace = true, metadata = Png.defaultMetadata
      } tinyImg
      val () = Png.writeFile tmpPng (Image.fromBytes {
        width = 8, height = 8, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (192, Word8.fromInt)
      })
      val tightPngLim : Png.limits = {
        maxWidth = 1, maxHeight = 1, maxPixels = 1, maxMetadataBytes = 0, maxFrames = 1
      }
      val bigPngFile = OS.FileSys.tmpName () ^ ".big.png"
      val () = FileIo.writeBytes (bigPngFile, Word8Vector.tabulate (70000, fn _ => 0w0))
      val () = expectError ("B7: Png.decodeFileWithLimits bounded file read raises LimitExceeded",
                            Png.LimitExceeded, fn () => Png.decodeFileWithLimits tightPngLim tmpPng)
      val () = expectError ("B7: Png.decodeFileWithLimits FileTooLarge wraps as LimitExceeded",
                            Png.LimitExceeded, fn () => Png.decodeFileWithLimits tightPngLim bigPngFile)
      val () = (OS.FileSys.remove tmpPng handle _ => ())
      val () = (OS.FileSys.remove bigPngFile handle _ => ())

      val zeroChunks = List.tabulate (4105, fn _ => mkChunk ("tEXt", Word8Vector.fromList []))
      val chunkBombPng = Word8Vector.concat ([pngSig, mkIhdr (1, 1, 8, 0)] @ zeroChunks @ [mkIend ()])
      val bombPath = OS.FileSys.tmpName () ^ ".bomb.png"
      val () = FileIo.writeBytes (bombPath, chunkBombPng)
      val () = expectError ("B7: PngStream.openReader rejects >4096 pre-IDAT 0-byte chunks",
                            Png.LimitExceeded, fn () => PngStream.openReader Png.defaultLimits bombPath)
      val () = (OS.FileSys.remove bombPath handle _ => ())

      val ilPath = OS.FileSys.tmpName () ^ ".il.png"
      val () = FileIo.writeBytes (ilPath, interlacedPng)
      val ilR = PngStream.openReader Png.defaultLimits ilPath
      val ilRow1 = PngStream.readRows (ilR, 1)
      val () = PngStream.closeReader ilR
      val () = (OS.FileSys.remove ilPath handle _ => ())
      val () = check ("PngStream reads interlaced PNG strips",
                      Option.isSome ilRow1 andalso Image.height (Option.valOf ilRow1) = 1)
    in
      ()
    end

  val tests =
    Test.describe "png/security"
      [Test.it "ihdr-dimension-and-pixel-bombs" testIhdrDimensionAndPixelBombs,
       Test.it "zlib-metadata-and-apng-frame-bombs" testZlibDecompressionBombs,
       Test.it "truncation-and-malformed-payloads" testTruncationAndMalformedPayloads,
       Test.it "bounded-file-and-stream-guards-b7" testBoundedFileAndStreamGuards]
end

structure PngSecurityTestsMain =
  Main (struct val name = "png/security" val tests = PngSecurityTests.tests end)
val () = PngSecurityTestsMain.main ()
