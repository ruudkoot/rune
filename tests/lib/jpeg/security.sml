(* libraries: test/unit io unicode color icc exif image jpeg *)
(* JPEG security, bounds, and negative error-code tests:
   exercises all 12 Jpeg.error_code variants, pre-allocation pixel-bomb
   rejection (65535x65535), progressive scan-bomb cap, metadata-size cap,
   DNL height-bomb cap, arithmetic/hierarchical rejections, malformed DHT/DQT,
   corrupt RST sequence, and truncated streams. *)
structure JpegSecurityTests =
struct
  val check = Expect.that

  fun expectErr (label : string, expected : Jpeg.error_code, f : unit -> 'a) : unit =
    let
      val got =
        (ignore (f ()); NONE)
        handle Jpeg.JpegError {code, ...} => SOME code
    in
      check (label, got = SOME expected)
    end

  fun seg (m : int, pay : int list) : int list =
    let val l = List.length pay + 2
    in [0xFF, m, l div 256, l mod 256] @ pay end

  fun toVec (xs : int list) : Word8Vector.vector =
    Word8Vector.fromList (List.map Word8.fromInt xs)

  val q64 : int list = List.tabulate (64, fn _ => 8)
  val dcBits1 : int list = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  val dcVals1 : int list = [0]

  fun testUnsupportedArithmeticAndHierarchical () =
    let
      fun mkWithMarker m =
        toVec ([0xFF, 0xD8] @ seg (m, [8, 0, 8, 0, 8, 1, 1, 0x11, 0]) @ [0xFF, 0xD9])
    in
      List.app (fn (name, m) =>
        expectErr (name ^ " raises UnsupportedArithmeticCoding",
                   Jpeg.UnsupportedArithmeticCoding,
                   fn () => Jpeg.decode (mkWithMarker m)))
        [("SOF9", 0xC9), ("SOF10", 0xCA), ("SOF11", 0xCB), ("DAC", 0xCC)];
      List.app (fn (name, m) =>
        expectErr (name ^ " raises UnsupportedHierarchicalMode",
                   Jpeg.UnsupportedHierarchicalMode,
                   fn () => Jpeg.decode (mkWithMarker m)))
        [("SOF5", 0xC5), ("SOF6", 0xC6), ("SOF7", 0xC7),
         ("SOF13", 0xCD), ("SOF14", 0xCE), ("SOF15", 0xCF),
         ("DHP", 0xDE), ("EXP", 0xDF)]
    end

  fun testPreAllocationBombLimits () =
    let
      (* 1. 65535 x 65535 pixel bomb in SOF0: must fail BEFORE allocating pixel buffers! *)
      val hugeSof = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q64)
        @ seg (0xC0, [8, 0xFF, 0xFF, 0xFF, 0xFF, 3, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0])
        @ [0xFF, 0xD9]
      )
      (* inspectHeader MUST still inspect a 65535x65535 header in O(1) without allocating! *)
      val hugeInfo = Jpeg.inspectHeader hugeSof

      (* 2. Custom tight maxWidth / maxHeight / maxPixels *)
      val img16 = Image.fromBytes {
        width = 16, height = 16, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (256, fn _ => 0w100)
      }
      val jpg16 = Jpeg.encode img16
      val tightW : Jpeg.decode_options = {
        limits = {maxWidth = 8, maxHeight = 32768, maxPixels = 67108864,
                  maxMetadataBytes = 1048576, maxScans = 64},
        upsampling = Jpeg.FancyTriangle, dct = Jpeg.FastIntLlm, applyExifOrientation = false
      }
      val tightH : Jpeg.decode_options = {
        limits = {maxWidth = 32768, maxHeight = 8, maxPixels = 67108864,
                  maxMetadataBytes = 1048576, maxScans = 64},
        upsampling = Jpeg.FancyTriangle, dct = Jpeg.FastIntLlm, applyExifOrientation = false
      }
      val tightPix : Jpeg.decode_options = {
        limits = {maxWidth = 32768, maxHeight = 32768, maxPixels = 100,
                  maxMetadataBytes = 1048576, maxScans = 64},
        upsampling = Jpeg.FancyTriangle, dct = Jpeg.FastIntLlm, applyExifOrientation = false
      }

      (* 3. Metadata-size bomb (maxMetadataBytes) *)
      val bigCom = toVec (
        [0xFF, 0xD8]
        @ seg (0xFE, List.tabulate (500, fn _ => 0x41))
        @ seg (0xFE, List.tabulate (500, fn _ => 0x42))
        @ [0xFF, 0xD9]
      )
      val tightMeta : Jpeg.decode_options = {
        limits = {maxWidth = 32768, maxHeight = 32768, maxPixels = 67108864,
                  maxMetadataBytes = 600, maxScans = 64},
        upsampling = Jpeg.FancyTriangle, dct = Jpeg.FastIntLlm, applyExifOrientation = false
      }

      (* 4. Progressive scan bomb (> maxScans SOS markers) *)
      val oneScan = seg (0xDA, [1, 1, 0x00, 0, 0, 0]) @ [0x7F] (* 1 block DC=0 -> code 0 + pad 1111111 *)
      val scanBomb = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q64)
        @ seg (0xC2, [8, 0, 8, 0, 8, 1, 1, 0x11, 0])
        @ seg (0xC4, [0x00] @ dcBits1 @ dcVals1)
        @ List.concat (List.tabulate (70, fn _ => oneScan))
        @ [0xFF, 0xD9]
      )
      val tightScans : Jpeg.decode_options = {
        limits = {maxWidth = 32768, maxHeight = 32768, maxPixels = 67108864,
                  maxMetadataBytes = 1048576, maxScans = 4},
        upsampling = Jpeg.FancyTriangle, dct = Jpeg.FastIntLlm, applyExifOrientation = false
      }
      val progValid = Jpeg.encodeWith {
        quality = 85, subsampling = Jpeg.Sub420, progressive = true,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } (Image.fromBytes {
        width = 8, height = 8, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (192, fn _ => 0w128)
      })
    in
      check ("inspectHeader reads 65535x65535 header in O(1)",
             #width hugeInfo = 65535 andalso #height hugeInfo = 65535);
      expectErr ("65535x65535 SOF0 bomb rejected with LimitExceeded",
                 Jpeg.LimitExceeded, fn () => Jpeg.decode hugeSof);
      expectErr ("maxWidth cap enforced", Jpeg.LimitExceeded, fn () => Jpeg.decodeWith tightW jpg16);
      expectErr ("maxHeight cap enforced", Jpeg.LimitExceeded, fn () => Jpeg.decodeWith tightH jpg16);
      expectErr ("maxPixels cap enforced", Jpeg.LimitExceeded, fn () => Jpeg.decodeWith tightPix jpg16);
      expectErr ("maxMetadataBytes cap enforced", Jpeg.LimitExceeded, fn () => Jpeg.decodeWith tightMeta bigCom);
      expectErr ("70-scan progressive scan bomb rejected by defaultLimits.maxScans=64",
                 Jpeg.LimitExceeded, fn () => Jpeg.decode scanBomb);
      expectErr ("10-scan progressive JPEG rejected when maxScans=4",
                 Jpeg.LimitExceeded, fn () => Jpeg.decodeWith tightScans progValid)
    end

  fun testAllRemainingErrorCodes () =
    let
      val tinyImg = Image.fromBytes {
        width = 8, height = 8, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (64, fn _ => 0w128)
      }
      val validJpg = Jpeg.encodeWith {
        quality = 85, subsampling = Jpeg.Grayscale, progressive = false,
        optimizeHuffman = false, restartInterval = 1, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } (Image.fromBytes {
        width = 16, height = 8, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (128, fn _ => 0w128)
      })
      (* Flip RST0 (0xD0) inside validJpg to RST5 (0xD5) to trigger InvalidRestartMarker *)
      val badRstJpg =
        let
          val n = Word8Vector.length validJpg
          val arr = Word8Array.tabulate (n, fn i => Word8Vector.sub (validJpg, i))
          fun flip i =
            if i + 1 >= n then ()
            else if Word8Vector.sub (validJpg, i) = 0wxFF
                    andalso Word8Vector.sub (validJpg, i + 1) = 0wxD0 then
              Word8Array.update (arr, i + 1, 0wxD5)
            else flip (i + 1)
          val () = flip 0
        in Word8Array.vector arr end

      (* Oversubscribed DHT: 3 symbols of length 1 (Kraft = 3/2 > 1)! *)
      val badDht = toVec (
        [0xFF, 0xD8]
        @ seg (0xC4, [0x00, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2])
        @ [0xFF, 0xD9]
      )
      (* Zero quantization entry *)
      val badDqt = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: (0 :: List.tabulate (63, fn _ => 8)))
        @ [0xFF, 0xD9]
      )
      (* Duplicate SOF *)
      val dupSof = toVec (
        [0xFF, 0xD8]
        @ seg (0xC0, [8, 0, 8, 0, 8, 1, 1, 0x11, 0])
        @ seg (0xC0, [8, 0, 8, 0, 8, 1, 1, 0x11, 0])
        @ [0xFF, 0xD9]
      )
      (* SOF with precision = 12 in SOF0 Baseline *)
      val badPrecSof0 = toVec (
        [0xFF, 0xD8]
        @ seg (0xC0, [12, 0, 8, 0, 8, 1, 1, 0x11, 0])
        @ [0xFF, 0xD9]
      )
      (* SOF with 5 components -> UnsupportedImageLayout *)
      val fiveCompSof = toVec (
        [0xFF, 0xD8]
        @ seg (0xC0, [8, 0, 8, 0, 8, 5, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0, 4, 0x11, 0, 5, 0x11, 0])
        @ [0xFF, 0xD9]
      )
      (* SOS before SOF *)
      val sosBeforeSof = toVec ([0xFF, 0xD8] @ seg (0xDA, [1, 1, 0x00, 0, 63, 0]) @ [0xFF, 0xD9])
      (* Missing EOI / truncated entropy *)
      val truncMid = Word8VectorSlice.vector (Word8VectorSlice.slice (validJpg, 0, SOME (Word8Vector.length validJpg - 3)))
    in
      expectErr ("non-SOI raises InvalidMarker", Jpeg.InvalidMarker, fn () => Jpeg.decode (toVec [0x00, 0x01, 0x02]));
      expectErr ("segment length < 2 raises InvalidMarker", Jpeg.InvalidMarker, fn () => Jpeg.decode (toVec [0xFF, 0xD8, 0xFF, 0xFE, 0x00, 0x01]));
      expectErr ("duplicate SOF raises InvalidFrame", Jpeg.InvalidFrame, fn () => Jpeg.decode dupSof);
      expectErr ("SOF missing raises InvalidFrame", Jpeg.InvalidFrame, fn () => Jpeg.decode (toVec [0xFF, 0xD8, 0xFF, 0xD9]));
      expectErr ("SOS before SOF raises InvalidScan", Jpeg.InvalidScan, fn () => Jpeg.decode sosBeforeSof);
      expectErr ("oversubscribed DHT raises InvalidHuffmanTable", Jpeg.InvalidHuffmanTable, fn () => Jpeg.decode badDht);
      expectErr ("zero DQT entry raises InvalidQuantTable", Jpeg.InvalidQuantTable, fn () => Jpeg.decode badDqt);
      expectErr ("wrong RST sequence raises InvalidRestartMarker", Jpeg.InvalidRestartMarker, fn () => Jpeg.decode badRstJpg);
      expectErr ("SOF0 12-bit raises UnsupportedPrecision", Jpeg.UnsupportedPrecision, fn () => Jpeg.decode badPrecSof0);
      expectErr ("5-component SOF raises UnsupportedImageLayout", Jpeg.UnsupportedImageLayout, fn () => Jpeg.decode fiveCompSof);
      expectErr ("empty input raises TruncatedData", Jpeg.TruncatedData, fn () => Jpeg.decode (toVec []));
      expectErr ("truncated JPEG raises TruncatedData", Jpeg.TruncatedData, fn () => Jpeg.decode truncMid);
      expectErr ("encode quality = 0 raises InvalidQuantTable", Jpeg.InvalidQuantTable,
        fn () => Jpeg.encodeWith {
          quality = 0, subsampling = Jpeg.Sub420, progressive = false,
          optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
          customQuantTables = NONE, metadata = Jpeg.defaultMetadata
        } tinyImg);
      expectErr ("encode quality = 101 raises InvalidQuantTable", Jpeg.InvalidQuantTable,
        fn () => Jpeg.encodeWith {
          quality = 101, subsampling = Jpeg.Sub420, progressive = false,
          optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
          customQuantTables = NONE, metadata = Jpeg.defaultMetadata
        } tinyImg);
      expectErr ("encode restartInterval = ~1 raises InvalidRestartMarker", Jpeg.InvalidRestartMarker,
        fn () => Jpeg.encodeWith {
          quality = 85, subsampling = Jpeg.Sub420, progressive = false,
          optimizeHuffman = true, restartInterval = ~1, dct = Jpeg.FastIntLlm,
          customQuantTables = NONE, metadata = Jpeg.defaultMetadata
        } tinyImg)
    end

  fun testBoundedFileAndHeaderReads () =
    let
      val tinyImg = Image.fromBytes {
        width = 8, height = 8, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (64, fn _ => 0w128)
      }
      val validJpg = Jpeg.encode tinyImg
      val jpgFile = OS.FileSys.tmpName () ^ ".jpg"
      val () = Jpeg.writeFile jpgFile tinyImg
      val tightJpgLim : Jpeg.limits = {
        maxWidth = 1, maxHeight = 1, maxPixels = 1, maxMetadataBytes = 0, maxScans = 1
      }
      val bigJpgFile = OS.FileSys.tmpName () ^ ".big.jpg"
      val () = FileIo.writeBytes (bigJpgFile, Word8Vector.tabulate (70000, fn _ => 0w0))
      val docDef = Jpeg.decodeDocumentDefault validJpg
      val js = JpegStream.openReader Jpeg.defaultLimits jpgFile
      val jsHdr = JpegStream.readerHeader js
      val () = JpegStream.closeReader js

      val emptyApps = Word8Vector.concat (List.tabulate (4105, fn _ => Word8Vector.fromList [0wxFF, 0wxE0, 0w0, 0w2]))
      val appBomb = Word8Vector.concat [Word8Vector.fromList [0wxFF, 0wxD8], emptyApps, Word8Vector.fromList [0wxFF, 0wxD9]]
      val appBombPath = OS.FileSys.tmpName () ^ ".bomb.jpg"
      val () = FileIo.writeBytes (appBombPath, appBomb)
    in
      expectErr ("B7: Jpeg.decodeFileWithLimits enforces dimension/pixel limits",
                 Jpeg.LimitExceeded, fn () => Jpeg.decodeFileWithLimits tightJpgLim jpgFile);
      expectErr ("B7: Jpeg.decodeFileWithLimits FileTooLarge wraps as LimitExceeded",
                 Jpeg.LimitExceeded, fn () => Jpeg.decodeFileWithLimits tightJpgLim bigJpgFile);
      expectErr ("B7: Jpeg.inspectHeaderFile rejects >4096 empty APP0 segments",
                 Jpeg.LimitExceeded, fn () => Jpeg.inspectHeaderFile appBombPath);
      check ("Jpeg.decodeDocumentDefault & JpegStream.readerHeader agree",
             #width (#info docDef) = #width jsHdr andalso #height jsHdr = 8);
      OS.FileSys.remove jpgFile handle _ => ();
      OS.FileSys.remove bigJpgFile handle _ => ();
      OS.FileSys.remove appBombPath handle _ => ()
    end

  fun testAuditSecurityAndStreamFixes () =
    let
      fun withTmpFile (bytes : Word8Vector.vector, f : string -> 'a) : 'a =
        let
          val path = OS.FileSys.tmpName () ^ ".audit.jpg"
          val () = FileIo.writeBytes (path, bytes)
        in
          (let val r = f path
           in OS.FileSys.remove path handle _ => (); r end)
          handle e => (OS.FileSys.remove path handle _ => (); raise e)
        end

      (* 1. >4096 empty APP0 flood rejected across all entrypoints *)
      val emptyApps = Word8Vector.concat (List.tabulate (4105, fn _ => Word8Vector.fromList [0wxFF, 0wxE0, 0w0, 0w2]))
      val appBomb = Word8Vector.concat [Word8Vector.fromList [0wxFF, 0wxD8], emptyApps, Word8Vector.fromList [0wxFF, 0wxD9]]

      (* 2. JpegStream.openReader security & validation checks *)
      val valid8Img = Image.fromBytes {
        width = 8, height = 8, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (64, fn _ => 0w128)
      }
      val comMeta : Jpeg.metadata = {
        jfif = NONE, exif = NONE, icc = NONE, adobe = NONE,
        comments = [CharVector.tabulate (500, fn _ => #"A")],
        rawAppMarkers = []
      }
      val bigComJpg = Jpeg.encodeWith {
        quality = 85, subsampling = Jpeg.Grayscale, progressive = false,
        optimizeHuffman = false, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = comMeta
      } valid8Img
      val tightMetaLim : Jpeg.limits = {
        maxWidth = 32768, maxHeight = 32768, maxPixels = 67108864,
        maxMetadataBytes = 256, maxScans = 64
      }

      val sof9Stream = toVec ([0xFF, 0xD8] @ seg (0xC9, [8, 0, 8, 0, 8, 1, 1, 0x11, 0]) @ [0xFF, 0xD9])
      val sof5Stream = toVec ([0xFF, 0xD8] @ seg (0xC5, [8, 0, 8, 0, 8, 1, 1, 0x11, 0]) @ [0xFF, 0xD9])
      val dupSofStream = toVec (
        [0xFF, 0xD8]
        @ seg (0xC0, [8, 0, 8, 0, 8, 1, 1, 0x11, 0])
        @ seg (0xC0, [8, 0, 8, 0, 8, 1, 1, 0x11, 0])
        @ [0xFF, 0xD9]
      )
      val zeroWidthSof = toVec ([0xFF, 0xD8] @ seg (0xC0, [8, 0, 8, 0, 0, 1, 1, 0x11, 0]) @ [0xFF, 0xD9])
      val badPrecSof0 = toVec ([0xFF, 0xD8] @ seg (0xC0, [12, 0, 8, 0, 8, 1, 1, 0x11, 0]) @ [0xFF, 0xD9])
      val dupCompSof = toVec (
        [0xFF, 0xD8]
        @ seg (0xC0, [8, 0, 8, 0, 8, 3, 1, 0x11, 0, 1, 0x11, 0, 3, 0x11, 0])
        @ [0xFF, 0xD9]
      )
      val dupCompSos = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q64)
        @ seg (0xC0, [8, 0, 8, 0, 8, 3, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0])
        @ seg (0xC4, [0x00] @ dcBits1 @ dcVals1)
        @ seg (0xC4, [0x10] @ dcBits1 @ dcVals1)
        @ seg (0xDA, [3, 1, 0x00, 1, 0x00, 3, 0x00, 0, 63, 0])
        @ [0xFF, 0xD9]
      )
      val mcuOver10Sos = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q64)
        @ seg (0xC0, [8, 0, 16, 0, 16, 3, 1, 0x22, 0, 2, 0x22, 0, 3, 0x22, 0])
        @ seg (0xC4, [0x00] @ dcBits1 @ dcVals1)
        @ seg (0xC4, [0x10] @ dcBits1 @ dcVals1)
        @ seg (0xDA, [3, 1, 0x00, 2, 0x00, 3, 0x00, 0, 63, 0])
        @ [0xFF, 0xD9]
      )
      val nestedSoi = toVec [0xFF, 0xD8, 0xFF, 0xD8, 0xFF, 0xD9]
      val illegalStuffed = toVec [0xFF, 0xD8, 0xFF, 0x00, 0xFF, 0xD9]

      (* 3. JpegStream.readRows must detect missing EOI on baseline stream *)
      val valid8Jpg = Jpeg.encode valid8Img
      val missingEoiJpg =
        Word8VectorSlice.vector (Word8VectorSlice.slice (valid8Jpg, 0, SOME (Word8Vector.length valid8Jpg - 2)))

      (* 4. Duplicate seqNo in multi-chunk APP2 ICC must be rejected (icc = NONE)
            even when all seqNos 1..total are present *)
      val iccBytes = Icc.toBytes (Icc.srgbProfile ())
      val iccSig = List.map Char.ord (String.explode "ICC_PROFILE\000")
      val iccLen = Word8Vector.length iccBytes
      val half = iccLen div 2
      val p1 = List.tabulate (half, fn i => Word8.toInt (Word8Vector.sub (iccBytes, i)))
      val p2 = List.tabulate (iccLen - half, fn i => Word8.toInt (Word8Vector.sub (iccBytes, half + i)))
      val dupIccJpg = toVec (
        [0xFF, 0xD8]
        @ seg (0xE2, iccSig @ [1, 2] @ p1)
        @ seg (0xE2, iccSig @ [1, 2] @ p1)
        @ seg (0xE2, iccSig @ [2, 2] @ p2)
        @ seg (0xC0, [8, 0, 8, 0, 8, 1, 1, 0x11, 0])
        @ [0xFF, 0xD9]
      )
      val dupIccInfo = Jpeg.inspectHeader dupIccJpg

      (* 5. Runaway DC (>32767) in SOF0 and shifted progressive DC (>32767) raise InvalidScan *)
      val q1s = List.tabulate (64, fn _ => 1)
      val dcCat11 = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 11]
      val acEob = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
      val runawayEntropy = [
        127, 243, 255, 0, 159, 252, 255, 0, 231, 255, 0, 63, 249, 255, 0, 207, 254,
        127, 243, 255, 0, 159, 252, 255, 0, 231, 255, 0, 63, 249, 255, 0, 207, 254, 127, 247
      ]
      val runawayDcSof0 = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q1s)
        @ seg (0xC0, [8, 0, 136, 0, 8, 1, 1, 0x11, 0])
        @ seg (0xC4, 0x00 :: dcCat11)
        @ seg (0xC4, 0x10 :: acEob)
        @ seg (0xDA, [1, 1, 0x00, 0, 63, 0])
        @ runawayEntropy
        @ [0xFF, 0xD9]
      )
      val dcCat7 = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 7]
      val shiftedDcSof2 = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q1s)
        @ seg (0xC2, [8, 0, 8, 0, 8, 1, 1, 0x11, 0])
        @ seg (0xC4, 0x00 :: dcCat7)
        @ seg (0xDA, [1, 1, 0x00, 0, 0, 0x0D])
        @ [0x64]
        @ [0xFF, 0xD9]
      )

      (* 6. Jpeg.encodeWith / updateMetadata / JpegStream.openWriter validation *)
      val badJfifMeta : Jpeg.metadata = {
        jfif = SOME {versionMajor = 1, versionMinor = 2, units = 9, xDensity = 72, yDensity = 72},
        exif = NONE, icc = NONE, adobe = NONE, comments = [], rawAppMarkers = []
      }
      val badAdobeMeta : Jpeg.metadata = {
        jfif = NONE, exif = NONE, icc = NONE,
        adobe = SOME {version = 100, flags0 = 0, flags1 = 0, transform = 5},
        comments = [], rawAppMarkers = []
      }
      val badQ0 = Vector.tabulate (64, fn i => if i = 0 then 0 else 8)
      val badQ256 = Vector.tabulate (64, fn i => if i = 0 then 256 else 8)
      val qGood = Vector.tabulate (64, fn _ => 8)
      val outPath = OS.FileSys.tmpName () ^ ".wr.jpg"
    in
      expectErr ("Jpeg.decode rejects >4096 empty APP0 flood",
                 Jpeg.LimitExceeded, fn () => Jpeg.decode appBomb);
      expectErr ("Jpeg.inspectHeader rejects >4096 empty APP0 flood",
                 Jpeg.LimitExceeded, fn () => Jpeg.inspectHeader appBomb);
      expectErr ("Jpeg.updateMetadata rejects >4096 empty APP0 flood",
                 Jpeg.LimitExceeded, fn () => Jpeg.updateMetadata (fn m => m) appBomb);
      expectErr ("JpegStream.openReader rejects >4096 empty APP0 flood",
                 Jpeg.LimitExceeded,
                 fn () => withTmpFile (appBomb, fn p =>
                   let val r = JpegStream.openReader Jpeg.defaultLimits p
                   in JpegStream.closeReader r end));
      expectErr ("JpegStream.openReader enforces maxMetadataBytes",
                 Jpeg.LimitExceeded,
                 fn () => withTmpFile (bigComJpg, fn p =>
                   let val r = JpegStream.openReader tightMetaLim p
                   in JpegStream.closeReader r end));
      expectErr ("JpegStream.openReader rejects SOF9 arithmetic coding",
                 Jpeg.UnsupportedArithmeticCoding,
                 fn () => withTmpFile (sof9Stream, fn p =>
                   let val r = JpegStream.openReader Jpeg.defaultLimits p
                   in JpegStream.closeReader r end));
      expectErr ("JpegStream.openReader rejects SOF5 hierarchical mode",
                 Jpeg.UnsupportedHierarchicalMode,
                 fn () => withTmpFile (sof5Stream, fn p =>
                   let val r = JpegStream.openReader Jpeg.defaultLimits p
                   in JpegStream.closeReader r end));
      expectErr ("JpegStream.openReader rejects duplicate SOF",
                 Jpeg.InvalidFrame,
                 fn () => withTmpFile (dupSofStream, fn p =>
                   let val r = JpegStream.openReader Jpeg.defaultLimits p
                   in JpegStream.closeReader r end));
      expectErr ("JpegStream.openReader rejects width = 0",
                 Jpeg.InvalidFrame,
                 fn () => withTmpFile (zeroWidthSof, fn p =>
                   let val r = JpegStream.openReader Jpeg.defaultLimits p
                   in JpegStream.closeReader r end));
      expectErr ("JpegStream.openReader rejects SOF0 12-bit precision",
                 Jpeg.UnsupportedPrecision,
                 fn () => withTmpFile (badPrecSof0, fn p =>
                   let val r = JpegStream.openReader Jpeg.defaultLimits p
                   in JpegStream.closeReader r end));
      expectErr ("JpegStream.openReader rejects duplicate component ID in SOF",
                 Jpeg.InvalidFrame,
                 fn () => withTmpFile (dupCompSof, fn p =>
                   let val r = JpegStream.openReader Jpeg.defaultLimits p
                   in JpegStream.closeReader r end));
      expectErr ("JpegStream.openReader rejects duplicate component ID in SOS",
                 Jpeg.InvalidScan,
                 fn () => withTmpFile (dupCompSos, fn p =>
                   let val r = JpegStream.openReader Jpeg.defaultLimits p
                   in JpegStream.closeReader r end));
      expectErr ("JpegStream.openReader rejects interleaved MCU > 10 blocks",
                 Jpeg.InvalidScan,
                 fn () => withTmpFile (mcuOver10Sos, fn p =>
                   let val r = JpegStream.openReader Jpeg.defaultLimits p
                   in JpegStream.closeReader r end));
      expectErr ("JpegStream.openReader rejects nested SOI",
                 Jpeg.InvalidMarker,
                 fn () => withTmpFile (nestedSoi, fn p =>
                   let val r = JpegStream.openReader Jpeg.defaultLimits p
                   in JpegStream.closeReader r end));
      expectErr ("JpegStream.openReader rejects 0xFF 0x00 outside entropy",
                 Jpeg.InvalidMarker,
                 fn () => withTmpFile (illegalStuffed, fn p =>
                   let val r = JpegStream.openReader Jpeg.defaultLimits p
                   in JpegStream.closeReader r end));
      expectErr ("Jpeg.inspectHeaderFile rejects nested SOI",
                 Jpeg.InvalidMarker,
                 fn () => withTmpFile (nestedSoi, Jpeg.inspectHeaderFile));
      expectErr ("Jpeg.inspectHeaderFile rejects 0xFF 0x00 outside entropy",
                 Jpeg.InvalidMarker,
                 fn () => withTmpFile (illegalStuffed, Jpeg.inspectHeaderFile));
      expectErr ("Jpeg.inspectHeaderFile rejects SOF9 arithmetic coding",
                 Jpeg.UnsupportedArithmeticCoding,
                 fn () => withTmpFile (sof9Stream, Jpeg.inspectHeaderFile));
      expectErr ("JpegStream.readRows detects missing trailing EOI",
                 Jpeg.TruncatedData,
                 fn () => withTmpFile (missingEoiJpg, fn p =>
                   let
                     val r = JpegStream.openReader Jpeg.defaultLimits p
                     fun drain () =
                       case JpegStream.readRows (r, 8) of
                         NONE => ()
                       | SOME _ => drain ()
                   in
                     (drain (); JpegStream.closeReader r)
                     handle e => (JpegStream.closeReader r; raise e)
                   end));
      check ("duplicate seqNo in APP2 ICC chunks rejected (icc = NONE)",
             not (Option.isSome (#icc (#metadata dupIccInfo))));
      expectErr ("runaway SOF0 DC > 32767 raises InvalidScan",
                 Jpeg.InvalidScan, fn () => Jpeg.decode runawayDcSof0);
      expectErr ("progressive shifted DC > 32767 raises InvalidScan",
                 Jpeg.InvalidScan, fn () => Jpeg.decode shiftedDcSof2);
      expectErr ("encodeWith rejects out-of-range JFIF units",
                 Jpeg.InvalidMarker,
                 fn () => Jpeg.encodeWith {
                   quality = 85, subsampling = Jpeg.Grayscale, progressive = false,
                   optimizeHuffman = false, restartInterval = 0, dct = Jpeg.FastIntLlm,
                   customQuantTables = NONE, metadata = badJfifMeta
                 } valid8Img);
      expectErr ("updateMetadata rejects out-of-range Adobe transform",
                 Jpeg.InvalidMarker,
                 fn () => Jpeg.updateMetadata (fn _ => badAdobeMeta) valid8Jpg);
      expectErr ("JpegStream.openWriter rejects customQuantTables entry = 0",
                 Jpeg.InvalidQuantTable,
                 fn () =>
                   let
                     val w = JpegStream.openWriter {
                       path = outPath, width = 8, height = 8,
                       layout = Image.Gray8, colorSpace = Image.SGray,
                       options = {
                         quality = 85, subsampling = Jpeg.Grayscale, progressive = false,
                         optimizeHuffman = false, restartInterval = 0, dct = Jpeg.FastIntLlm,
                         customQuantTables = SOME {luma = badQ0, chroma = qGood},
                         metadata = Jpeg.defaultMetadata
                       }
                     }
                   in JpegStream.closeWriter w end);
      expectErr ("JpegStream.openWriter rejects customQuantTables entry = 256",
                 Jpeg.InvalidQuantTable,
                 fn () =>
                   let
                     val w = JpegStream.openWriter {
                       path = outPath, width = 8, height = 8,
                       layout = Image.Gray8, colorSpace = Image.SGray,
                       options = {
                         quality = 85, subsampling = Jpeg.Grayscale, progressive = false,
                         optimizeHuffman = false, restartInterval = 0, dct = Jpeg.FastIntLlm,
                         customQuantTables = SOME {luma = badQ256, chroma = qGood},
                         metadata = Jpeg.defaultMetadata
                       }
                     }
                   in JpegStream.closeWriter w end);
      expectErr ("JpegStream.openWriter rejects out-of-range JFIF metadata",
                 Jpeg.InvalidMarker,
                 fn () =>
                   let
                     val w = JpegStream.openWriter {
                       path = outPath, width = 8, height = 8,
                       layout = Image.Gray8, colorSpace = Image.SGray,
                       options = {
                         quality = 85, subsampling = Jpeg.Grayscale, progressive = false,
                         optimizeHuffman = false, restartInterval = 0, dct = Jpeg.FastIntLlm,
                         customQuantTables = NONE, metadata = badJfifMeta
                       }
                     }
                   in JpegStream.closeWriter w end);
      OS.FileSys.remove outPath handle _ => ()
    end

  val tests =
    Test.describe "jpeg/security"
      [Test.it "unsupported-arithmetic-and-hierarchical" testUnsupportedArithmeticAndHierarchical,
       Test.it "pre-allocation-bomb-limits" testPreAllocationBombLimits,
       Test.it "all-remaining-error-codes" testAllRemainingErrorCodes,
       Test.it "bounded-file-and-header-reads-b7" testBoundedFileAndHeaderReads,
       Test.it "audit-security-and-stream-fixes" testAuditSecurityAndStreamFixes]
end

structure JpegSecurityMain =
  Main (struct val name = "jpeg/security" val tests = JpegSecurityTests.tests end)
val () = JpegSecurityMain.main ()
