(* TIFF strip/tile assembly, chunky/planar unpacking and packing, compression
   dispatch (Uncompressed, CCITT 1D/G3/G4, LZW, PackBits, Deflate, Tech Note #2
   JPEG), endian-aware Predictors 2 and 3, and all TIFF photometric codecs. *)
structure TiffSample =
struct
  datatype compression =
      Uncompressed
    | Ccitt1D
    | CcittGroup3
    | CcittGroup4
    | Lzw
    | Jpeg
    | Deflate
    | PackBits

  datatype predictor = PredNone | PredHorizontal | PredFloatingPoint

  datatype storage =
      Strips of int
    | Tiles of {tileWidth : int, tileHeight : int}

  type page_info = {
    width : int,
    height : int,
    samplesPerPixel : int,
    bitsPerSample : int vector,
    sampleFormat : int,
    photometric : int,
    compression : compression,
    planar : bool,
    tiled : bool,
    orientation : int option
  }

  datatype band_data =
      BandU8 of Word8Vector.vector
    | BandS8 of int vector
    | BandU16 of int vector
    | BandS16 of int vector
    | BandU32 of Word32.word vector
    | BandS32 of Int32.int vector
    | BandF32 of real vector
    | BandF64 of real vector

  datatype band_arr =
      ArrU8 of Word8Array.array
    | ArrS8 of int array
    | ArrU16 of int array
    | ArrS16 of int array
    | ArrU32 of Word32.word array
    | ArrS32 of Int32.int array
    | ArrF32 of real array
    | ArrF64 of real array

  type raw_bands = {
    width : int,
    height : int,
    samplesPerPixel : int,
    planar : bool,
    bands : band_data vector
  }

  (* ---- Compression and predictor code mapping ---- *)

  fun compressionFromCode (c : int) : compression =
    case c of
      1 => Uncompressed
    | 2 => Ccitt1D
    | 3 => CcittGroup3
    | 4 => CcittGroup4
    | 5 => Lzw
    | 6 => TiffIfd.fail (TiffIfd.EUnsupportedLegacyJpeg6, NONE,
                         "legacy TIFF Compression = 6 (OJPEG) is unsupported")
    | 7 => Jpeg
    | 8 => Deflate
    | 32946 => Deflate
    | 32773 => PackBits
    | _ => TiffIfd.fail (TiffIfd.EUnsupportedCompression, NONE,
                         "unsupported TIFF compression code " ^ Int.toString c)

  fun compressionToCode (c : compression) : int =
    case c of
      Uncompressed => 1
    | Ccitt1D => 2
    | CcittGroup3 => 3
    | CcittGroup4 => 4
    | Lzw => 5
    | Jpeg => 7
    | Deflate => 8
    | PackBits => 32773

  fun predictorFromCode (p : int) : predictor =
    case p of
      1 => PredNone
    | 2 => PredHorizontal
    | 3 => PredFloatingPoint
    | _ => TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                         "unsupported TIFF Predictor code " ^ Int.toString p)

  fun predictorToCode (p : predictor) : int =
    case p of
      PredNone => 1
    | PredHorizontal => 2
    | PredFloatingPoint => 3

  (* ---- Low-level byte, word, and float helpers ---- *)

  fun wrapCompress (f : unit -> 'a) : 'a =
    f ()
    handle Deflate.CompressError {code = "OUTPUT-LIMIT", message, ...} =>
             TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, message)
         | Deflate.CompressError {code, message, ...} =>
             TiffIfd.fail (TiffIfd.EDecompressionFailed, NONE, code ^ ": " ^ message)

  fun swap16 (v : Word8Vector.vector) : Word8Vector.vector =
    if Word8Vector.length v mod 2 = 0 then Binary.swap16 v
    else TiffIfd.fail (TiffIfd.EDecompressionFailed, NONE, "16-bit strip length is not a multiple of 2")

  fun swap32 (v : Word8Vector.vector) : Word8Vector.vector =
    if Word8Vector.length v mod 4 = 0 then Binary.swap32 v
    else TiffIfd.fail (TiffIfd.EDecompressionFailed, NONE, "32-bit strip length is not a multiple of 4")

  val f32OneLe : Word8Vector.vector =
    BinaryFloat.encodeF32 (Binary.LittleEndian, 1.0)

  val f64OneLe : Word8Vector.vector =
    BinaryFloat.encodeF64 (Binary.LittleEndian, 1.0)

  fun readF32 (order : TiffIfd.byte_order, v : Word8Vector.vector, off : int) : real =
    BinaryFloat.getF32 order (v, off)

  fun readF64 (order : TiffIfd.byte_order, v : Word8Vector.vector, off : int) : real =
    BinaryFloat.getF64 order (v, off)

  fun writeF32Le (arr : Word8Array.array, off : int, x : real) : unit =
    BinaryFloat.setF32LE (arr, off, x)

  fun writeF64Le (arr : Word8Array.array, off : int, x : real) : unit =
    BinaryFloat.setF64LE (arr, off, x)

  fun writeU16Le (arr : Word8Array.array, off : int, n : int) : unit =
    Binary.setU16LE (arr, off, n)

  fun copyFloatElem (srcOrder : TiffIfd.byte_order, dstOrder : TiffIfd.byte_order,
                     src : Word8Vector.vector, sOff : int,
                     dst : Word8Array.array, dOff : int,
                     elemBytes : int) : unit =
    if srcOrder = dstOrder then
      let
        fun go k =
          if k >= elemBytes then ()
          else (Word8Array.update (dst, dOff + k, Word8Vector.sub (src, sOff + k)); go (k + 1))
      in go 0 end
    else
      let
        val last = elemBytes - 1
        fun go k =
          if k >= elemBytes then ()
          else (Word8Array.update (dst, dOff + k, Word8Vector.sub (src, sOff + (last - k)));
                go (k + 1))
      in go 0 end

  val reverseBitsVec : Word8Vector.vector -> Word8Vector.vector =
    Binary.reverseBitsVec

  fun startsWithEol (lsbFirst : bool, v : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length v
      fun getBit bitIdx =
        let
          val byteIdx = bitIdx div 8
        in
          if byteIdx >= n then ~1
          else
            let
              val b = Word8.toInt (Word8Vector.sub (v, byteIdx))
              val pos = bitIdx mod 8
              val shift = if lsbFirst then Word.fromInt pos else Word.fromInt (7 - pos)
            in
              Word.toInt (Word.andb (Word.>> (Word.fromInt b, shift), 0w1))
            end
        end
      fun countZeros (idx, zeros) =
        let val bit = getBit idx
        in
          if bit < 0 then false
          else if bit = 0 then countZeros (idx + 1, zeros + 1)
          else zeros >= 11
        end
    in
      countZeros (0, 0)
    end

  fun clampRealToByte (x : real) : Word8.word =
    if not (Real.isFinite x) orelse x <= 0.0 then 0w0
    else if x >= 255.0 then 0w255
    else Word8.fromInt (Real.round x)

  val maxSamplesPerPixel : int = 4096

  (* ---- Safe overflow-checked multiplication ---- *)

  fun mulChecked (a : int, b : int, msg : string) : int =
    if a < 0 orelse b < 0 then
      TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, msg)
    else if a = 0 orelse b = 0 then 0
    else if a > TiffIfd.maxIntVal div b then
      TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, msg)
    else a * b

  fun rowBytesChecked (cols : int, colors : int, bpc : int) : int =
    let
      val samps = mulChecked (cols, colors, "scanline sample count overflow")
      val bits = mulChecked (samps, bpc, "scanline bit width overflow")
    in
      if bits > TiffIfd.maxIntVal - 7 then
        TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "scanline byte width overflow")
      else
        (bits + 7) div 8
    end

  (* ---- Chunk decompression + predictor reversal ---- *)

  fun decompressChunk {
        compression : compression,
        order : TiffIfd.byte_order,
        predictor : predictor,
        bpc : int,
        chunkW : int,
        chunkH : int,
        chunkColors : int,
        fillOrder : int,
        t4Options : int,
        t6Options : int,
        expectedBytes : int,
        rawChunk : Word8Vector.vector
      } : Word8Vector.vector * TiffIfd.byte_order =
    let
      val lsb = (fillOrder = 2)
      val isCcitt =
        case compression of
          Ccitt1D => true | CcittGroup3 => true | CcittGroup4 => true | _ => false
      val () =
        if isCcitt then
          if bpc <> 1 then
            TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                          "CCITT compression requires 1-bit samples (BitsPerSample = 1)")
          else if chunkColors <> 1 then
            TiffIfd.fail (TiffIfd.EUnsupportedCompression, NONE,
                          "CCITT compression requires 1 sample per strip/plane")
          else if predictor <> PredNone then
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                          "CCITT compression does not support row predictors")
          else ()
        else ()
      val decomp0 =
        case compression of
          Uncompressed =>
            if Word8Vector.length rawChunk < expectedBytes then
              TiffIfd.fail (TiffIfd.ETruncatedData, NONE,
                            "uncompressed TIFF strip/tile shorter than expected")
            else if Word8Vector.length rawChunk = expectedBytes then rawChunk
            else TiffIfd.sliceBytes (rawChunk, 0, expectedBytes)
        | PackBits =>
            wrapCompress (fn () =>
              PackBits.decompressWith {eodOn128 = false, maxOutput = SOME expectedBytes} rawChunk)
        | Lzw =>
            wrapCompress (fn () =>
              Lzw.decompress {earlyChange = true, maxOutput = SOME expectedBytes} rawChunk)
        | Deflate =>
            wrapCompress (fn () =>
              case Zlib.inspectHeader rawChunk of
                SOME _ => Zlib.decompressWithLimit (SOME expectedBytes) rawChunk
              | NONE => Deflate.decompressWithLimit (SOME expectedBytes) rawChunk)
        | Ccitt1D =>
            wrapCompress (fn () =>
              Ccitt.decode {
                mode = Ccitt.ModifiedHuffman1D,
                columns = chunkW,
                rows = SOME chunkH,
                blackIs1 = true,
                endOfLine = false,
                encodedByteAlign = true,
                endOfBlock = false,
                lsbFirst = lsb,
                maxOutput = SOME expectedBytes
              } rawChunk)
        | CcittGroup3 =>
            let
              val is2D = (t4Options mod 2 = 1)
              val uncomp = ((t4Options div 2) mod 2 = 1)
              val byteAlign = ((t4Options div 4) mod 2 = 1)
              val () =
                if uncomp then
                  TiffIfd.fail (TiffIfd.EUnsupportedCompression, NONE,
                                "CCITT Group 3 uncompressed mode extension is unsupported")
                else ()
              val mode = if is2D then Ccitt.Group3_2D 4 else Ccitt.Group3_1D
              val hasEol = if is2D then true else startsWithEol (lsb, rawChunk)
            in
              wrapCompress (fn () =>
                Ccitt.decode {
                  mode = mode,
                  columns = chunkW,
                  rows = SOME chunkH,
                  blackIs1 = true,
                  endOfLine = hasEol,
                  encodedByteAlign = byteAlign,
                  endOfBlock = true,
                  lsbFirst = lsb,
                  maxOutput = SOME expectedBytes
                } rawChunk)
            end
        | CcittGroup4 =>
            let
              val uncomp = ((t6Options div 2) mod 2 = 1)
              val () =
                if uncomp then
                  TiffIfd.fail (TiffIfd.EUnsupportedCompression, NONE,
                                "CCITT Group 4 uncompressed mode extension is unsupported")
                else ()
            in
              wrapCompress (fn () =>
                Ccitt.decode {
                  mode = Ccitt.Group4,
                  columns = chunkW,
                  rows = SOME chunkH,
                  blackIs1 = true,
                  endOfLine = false,
                  encodedByteAlign = false,
                  endOfBlock = true,
                  lsbFirst = lsb,
                  maxOutput = SOME expectedBytes
                } rawChunk)
            end
        | Jpeg =>
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                          "internal error: JPEG chunk dispatched to generic decompressor")

      val decomp =
        let val dLen = Word8Vector.length decomp0
        in
          if dLen < expectedBytes then
            TiffIfd.fail (TiffIfd.EDecompressionFailed, NONE,
                          "decompressed TIFF strip/tile shorter than expected ("
                          ^ Int.toString dLen ^ " < " ^ Int.toString expectedBytes ^ ")")
          else if dLen = expectedBytes then decomp0
          else TiffIfd.sliceBytes (decomp0, 0, expectedBytes)
        end

      (* For non-CCITT FillOrder = 2 sub-byte data, normalize bit order to MSB-first *)
      val decompNorm =
        if not isCcitt andalso lsb andalso bpc < 8 then reverseBitsVec decomp
        else decomp
    in
      case predictor of
        PredNone => (decompNorm, order)
      | PredHorizontal =>
          let
            val () =
              if bpc <> 1 andalso bpc <> 2 andalso bpc <> 4
                 andalso bpc <> 8 andalso bpc <> 16 andalso bpc <> 32 then
                TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                              "Predictor = 2 requires BitsPerSample in {1,2,4,8,16,32}")
              else ()
            val params : Predictor.params = {
              kind = Predictor.TiffHorizontal,
              columns = chunkW,
              colors = chunkColors,
              bitsPerComponent = bpc
            }
          in
            (* LibTIFF stores 16/32-bit horizontal deltas in file byte order.
               Predictor.TiffHorizontal operates on big-endian samples, so swap
               LE inputs first and report effective BigEndian sample order. *)
            if order = TiffIfd.LittleEndian andalso bpc = 16 then
              (wrapCompress (fn () => Predictor.unapply params (swap16 decompNorm)),
               TiffIfd.BigEndian)
            else if order = TiffIfd.LittleEndian andalso bpc = 32 then
              (wrapCompress (fn () => Predictor.unapply params (swap32 decompNorm)),
               TiffIfd.BigEndian)
            else
              (wrapCompress (fn () => Predictor.unapply params decompNorm), order)
          end
      | PredFloatingPoint =>
          let
            val () =
              if bpc <> 32 andalso bpc <> 64 then
                TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                              "Predictor = 3 requires 32-bit or 64-bit floating-point samples")
              else ()
            val params : Predictor.params = {
              kind = Predictor.TiffFloat,
              columns = chunkW,
              colors = chunkColors,
              bitsPerComponent = bpc
            }
          in
            (* Adobe Tech Note #3 / LibTIFF always uses big-endian byte planes in
               both 'II' and 'MM' files, so unapplied sample bytes are BigEndian. *)
            (wrapCompress (fn () => Predictor.unapply params decompNorm),
             TiffIfd.BigEndian)
          end
    end

  (* ---- Tech Note #2 JPEG (Compression = 7) Helpers ---- *)

  val adobeRgbApp14 : Word8Vector.vector =
    Word8Vector.fromList [
      0wxFF, 0wxEE, 0wx00, 0wx0E,
      0wx41, 0wx64, 0wx6F, 0wx62, 0wx65, (* "Adobe" *)
      0wx00, 0wx64,                      (* version 100 *)
      0wx00, 0wx00, 0wx00, 0wx00,        (* flags0, flags1 *)
      0wx00                              (* transform = 0 (RGB) *)
    ]

  fun inspectJpegForRgbHack (v : Word8Vector.vector) : bool =
    let
      val len = Word8Vector.length v
      fun scan (pos, hasJfif, hasAdobe, compIds) =
        if pos + 1 >= len then (hasJfif, hasAdobe, compIds)
        else if Word8Vector.sub (v, pos) <> 0wxFF then (hasJfif, hasAdobe, compIds)
        else
          let
            fun skipFF p =
              if p < len andalso Word8Vector.sub (v, p) = 0wxFF then skipFF (p + 1)
              else p
            val mp = skipFF (pos + 1)
          in
            if mp >= len then (hasJfif, hasAdobe, compIds)
            else
              let val m = Word8.toInt (Word8Vector.sub (v, mp))
              in
                if m = 0xD9 orelse m = 0xDA then (hasJfif, hasAdobe, compIds)
                else if m = 0xD8 orelse m = 0x01 orelse (m >= 0xD0 andalso m <= 0xD7) then
                  scan (mp + 1, hasJfif, hasAdobe, compIds)
                else if mp + 2 >= len then (hasJfif, hasAdobe, compIds)
                else
                  let
                    val segLen = Word8.toInt (Word8Vector.sub (v, mp + 1)) * 256
                                 + Word8.toInt (Word8Vector.sub (v, mp + 2))
                    val payOff = mp + 3
                    val payLen = segLen - 2
                    val nextPos = mp + 1 + segLen
                  in
                    if segLen < 2 orelse nextPos > len then (hasJfif, hasAdobe, compIds)
                    else if m = 0xE0 andalso payLen >= 5
                            andalso Word8Vector.sub (v, payOff) = 0wx4A
                            andalso Word8Vector.sub (v, payOff + 1) = 0wx46
                            andalso Word8Vector.sub (v, payOff + 2) = 0wx49
                            andalso Word8Vector.sub (v, payOff + 3) = 0wx46 then
                      scan (nextPos, true, hasAdobe, compIds)
                    else if m = 0xEE andalso payLen >= 12
                            andalso Word8Vector.sub (v, payOff) = 0wx41
                            andalso Word8Vector.sub (v, payOff + 1) = 0wx64
                            andalso Word8Vector.sub (v, payOff + 2) = 0wx6F
                            andalso Word8Vector.sub (v, payOff + 3) = 0wx62
                            andalso Word8Vector.sub (v, payOff + 4) = 0wx65 then
                      scan (nextPos, hasJfif, true, compIds)
                    else if (m = 0xC0 orelse m = 0xC1 orelse m = 0xC2 orelse m = 0xC3)
                            andalso payLen >= 6 then
                      let
                        val nf = Word8.toInt (Word8Vector.sub (v, payOff + 5))
                        val ids =
                          if payLen >= 6 + nf * 3 then
                            List.tabulate (nf, fn k =>
                              Word8.toInt (Word8Vector.sub (v, payOff + 6 + k * 3)))
                          else compIds
                      in
                        scan (nextPos, hasJfif, hasAdobe, ids)
                      end
                    else
                      scan (nextPos, hasJfif, hasAdobe, compIds)
                  end
              end
          end
      val (hasJfif, hasAdobe, ids) = scan (2, false, false, [])
    in
      not hasJfif andalso not hasAdobe andalso List.length ids = 3 andalso ids <> [82, 71, 66]
    end

  fun combineJpegTablesAndChunk (tablesOpt : Word8Vector.vector option,
                                 chunk : Word8Vector.vector,
                                 photometric : int,
                                 planar : bool) : Word8Vector.vector =
    let
      val base =
        case tablesOpt of
          NONE => chunk
        | SOME jt =>
            let
              val jLen = Word8Vector.length jt
              val cLen = Word8Vector.length chunk
              val () =
                if jLen < 4
                   orelse Word8Vector.sub (jt, 0) <> 0wxFF
                   orelse Word8Vector.sub (jt, 1) <> 0wxD8
                   orelse Word8Vector.sub (jt, jLen - 2) <> 0wxFF
                   orelse Word8Vector.sub (jt, jLen - 1) <> 0wxD9 then
                  TiffIfd.fail (TiffIfd.EDecompressionFailed, NONE,
                                "malformed JPEGTables tag (expected SOI ... EOI)")
                else ()
              val jtBody = TiffIfd.sliceBytes (jt, 0, jLen - 2)
              val chBody =
                if cLen >= 2
                   andalso Word8Vector.sub (chunk, 0) = 0wxFF
                   andalso Word8Vector.sub (chunk, 1) = 0wxD8 then
                  TiffIfd.sliceBytes (chunk, 2, cLen - 2)
                else chunk
            in
              Word8Vector.concat [jtBody, chBody]
            end
    in
      if not planar andalso photometric = 2
         andalso Word8Vector.length base >= 2
         andalso Word8Vector.sub (base, 0) = 0wxFF
         andalso Word8Vector.sub (base, 1) = 0wxD8
         andalso inspectJpegForRgbHack base then
        Word8Vector.concat [
          TiffIfd.sliceBytes (base, 0, 2),
          adobeRgbApp14,
          TiffIfd.sliceBytes (base, 2, Word8Vector.length base - 2)
        ]
      else
        base
    end

  fun decodeJpegChunk {
        tablesOpt : Word8Vector.vector option,
        rawChunk : Word8Vector.vector,
        photometric : int,
        planar : bool,
        chunkW : int,
        chunkH : int,
        maxMetaBytes : int
      } : Image.t =
    let
      val stream = combineJpegTablesAndChunk (tablesOpt, rawChunk, photometric, planar)
      val jOpts : Jpeg.decode_options = {
        limits = {
          maxWidth = chunkW,
          maxHeight = chunkH,
          maxPixels = mulChecked (chunkW, chunkH, "JPEG tile pixel limit overflow"),
          maxMetadataBytes = maxMetaBytes,
          maxScans = 64
        },
        upsampling = Jpeg.FancyTriangle,
        dct = Jpeg.FastIntLlm,
        applyExifOrientation = false
      }
    in
      Jpeg.decodeWith jOpts stream
      handle Jpeg.JpegError {code = Jpeg.LimitExceeded, message, ...} =>
               TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "JPEG-in-TIFF: " ^ message)
           | Jpeg.JpegError {message, ...} =>
               TiffIfd.fail (TiffIfd.EDecompressionFailed, NONE, "JPEG-in-TIFF: " ^ message)
    end

  (* ---- Photometric / Layout Selection on Decode ---- *)

  fun buildPaletteFromColorMap (order : TiffIfd.byte_order, cmTag : TiffIfd.raw_tag, bpc : int)
      : Word8Vector.vector =
    let
      val nEntries =
        case bpc of
          1 => 2
        | 2 => 4
        | 4 => 16
        | 8 => 256
        | _ => TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                             "PaletteColor requires BitsPerSample in {1,2,4,8}")
      val vals = TiffIfd.readUIntList (order, cmTag, 65535)
      val vec = Vector.fromList vals
      val () =
        if Vector.length vec < 3 * nEntries then
          TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                        "ColorMap tag shorter than 3 * 2^BitsPerSample entries")
        else ()
      val arr = Word8Array.array (nEntries * 4, 0w255)
      fun fill i =
        if i >= nEntries then ()
        else
          (* High byte (v div 256) matches both 8-bit*257 (TIFF 6.0) and 8-bit*256 (Pillow) palettes. *)
          (Word8Array.update (arr, i * 4, Word8.fromInt (Vector.sub (vec, i) div 256));
           Word8Array.update (arr, i * 4 + 1, Word8.fromInt (Vector.sub (vec, nEntries + i) div 256));
           Word8Array.update (arr, i * 4 + 2, Word8.fromInt (Vector.sub (vec, 2 * nEntries + i) div 256));
           Word8Array.update (arr, i * 4 + 3, 0w255);
           fill (i + 1))
    in
      fill 0;
      Word8Array.vector arr
    end

  fun resolveDecodeTarget {
        order : TiffIfd.byte_order,
        tags : TiffIfd.raw_tag list,
        photometric : int,
        spp : int,
        bpc : int,
        sampleFormat : int,
        extraSamples : int list,
        iccOpt : Icc.profile option
      } : {
        layout : Image.pixel_layout,
        colorSpace : Image.color_space,
        alpha : Image.alpha_mode,
        paletteOpt : Word8Vector.vector option
      } =
    let
      val () =
        if sampleFormat = 3 then
          if bpc <> 32 andalso bpc <> 64 then
            TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                          "IEEE floating-point TIFF requires 32-bit or 64-bit samples")
          else ()
        else if sampleFormat = 1 orelse sampleFormat = 2 then
          if bpc <> 1 andalso bpc <> 2 andalso bpc <> 4
             andalso bpc <> 8 andalso bpc <> 16 andalso bpc <> 32 then
            TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                          "unsupported integer BitsPerSample " ^ Int.toString bpc)
          else ()
        else
          TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                        "unsupported TIFF SampleFormat " ^ Int.toString sampleFormat)

      fun resolveAlpha (hasExtra : bool) : Image.alpha_mode =
        if not hasExtra then Image.Opaque
        else
          case extraSamples of
            1 :: _ => Image.Premultiplied
          | 2 :: _ => Image.Unassociated
          | 0 :: _ => Image.Opaque
          | [] => Image.Unassociated
          | _ => Image.Unassociated

      fun applyIcc (lay : Image.pixel_layout, defaultCs : Image.color_space) : Image.color_space =
        case iccOpt of
          NONE => defaultCs
        | SOME prof =>
            let
              val cs = Image.IccProfile {profile = prof, intent = Icc.renderingIntent prof}
            in
              if Image.isCompatibleColorSpace (lay, cs) then cs
              else defaultCs
            end
    in
      if sampleFormat = 3 then
        let
          val lay = if bpc = 32 then Image.Float32x4 else Image.Float64x4
        in
          case photometric of
            0 =>
              let
                val am = resolveAlpha (spp >= 2)
              in
                {layout = lay, colorSpace = applyIcc (lay, Image.LinearGray),
                 alpha = am, paletteOpt = NONE}
              end
          | 1 =>
              let
                val am = resolveAlpha (spp >= 2)
              in
                {layout = lay, colorSpace = applyIcc (lay, Image.LinearGray),
                 alpha = am, paletteOpt = NONE}
              end
          | 2 =>
              let
                val () =
                  if spp < 3 then
                    TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "RGB TIFF requires SamplesPerPixel >= 3")
                  else ()
                val am = resolveAlpha (spp >= 4)
              in
                {layout = lay, colorSpace = applyIcc (lay, Image.LinearSRgb),
                 alpha = am, paletteOpt = NONE}
              end
          | 5 =>
              let
                val () =
                  if spp < 4 then
                    TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "CMYK TIFF requires SamplesPerPixel >= 4")
                  else ()
              in
                {layout = lay, colorSpace = applyIcc (lay, Image.DeviceCmyk),
                 alpha = Image.Opaque, paletteOpt = NONE}
              end
          | 8 =>
              let
                val () =
                  if spp < 3 then
                    TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "CIELab TIFF requires SamplesPerPixel >= 3")
                  else ()
                val am = resolveAlpha (spp >= 4)
              in
                {layout = lay, colorSpace = Image.CieLabD50, alpha = am, paletteOpt = NONE}
              end
          | 9 =>
              let
                val () =
                  if spp < 3 then
                    TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "ICCLab TIFF requires SamplesPerPixel >= 3")
                  else ()
                val am = resolveAlpha (spp >= 4)
              in
                {layout = lay, colorSpace = Image.CieLabD50, alpha = am, paletteOpt = NONE}
              end
          | _ =>
              TiffIfd.fail (TiffIfd.EUnsupportedPhotometric, NONE,
                            "unsupported float PhotometricInterpretation " ^ Int.toString photometric)
        end
      else
        case photometric of
          0 =>
            let
              val hasA = spp >= 2
              val lay =
                if bpc <= 8 then (if hasA then Image.GrayAlpha8 else Image.Gray8)
                else (if hasA then Image.GrayAlpha16 else Image.Gray16)
            in
              {layout = lay, colorSpace = applyIcc (lay, Image.SGray),
               alpha = resolveAlpha hasA, paletteOpt = NONE}
            end
        | 1 =>
            let
              val hasA = spp >= 2
              val lay =
                if bpc <= 8 then (if hasA then Image.GrayAlpha8 else Image.Gray8)
                else (if hasA then Image.GrayAlpha16 else Image.Gray16)
            in
              {layout = lay, colorSpace = applyIcc (lay, Image.SGray),
               alpha = resolveAlpha hasA, paletteOpt = NONE}
            end
        | 2 =>
            let
              val () =
                if spp < 3 then
                  TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "RGB TIFF requires SamplesPerPixel >= 3")
                else ()
              val hasA = spp >= 4
              val lay =
                if bpc <= 8 then (if hasA then Image.Rgba8 else Image.Rgb8)
                else (if hasA then Image.Rgba16 else Image.Rgb16)
            in
              {layout = lay, colorSpace = applyIcc (lay, Image.SRgb),
               alpha = resolveAlpha hasA, paletteOpt = NONE}
            end
        | 3 =>
            let
              val cmTag =
                case TiffIfd.findTag (tags, TiffIfd.tagColorMap) of
                  SOME t => t
                | NONE => TiffIfd.fail (TiffIfd.EMissingRequiredTag, NONE,
                                        "PaletteColor TIFF missing ColorMap (320) tag")
              val pal = buildPaletteFromColorMap (order, cmTag, bpc)
              val hasA = spp >= 2
              val lay = if hasA then Image.Rgba8 else Image.Indexed8 pal
            in
              {layout = lay, colorSpace = applyIcc (lay, Image.SRgb),
               alpha = resolveAlpha hasA, paletteOpt = SOME pal}
            end
        | 5 =>
            let
              val () =
                if spp < 4 then
                  TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "CMYK TIFF requires SamplesPerPixel >= 4")
                else ()
              val () =
                case TiffIfd.findTag (tags, TiffIfd.tagInkSet) of
                  NONE => ()
                | SOME t =>
                    (case TiffIfd.readUIntOne (order, t, 65535) of
                       SOME 1 => ()
                     | _ => TiffIfd.fail (TiffIfd.EUnsupportedPhotometric, NONE,
                                          "unsupported Separated InkSet (only CMYK = 1 supported)"))
              val lay = if bpc <= 8 then Image.Cmyk8 else Image.Cmyk16
            in
              {layout = lay, colorSpace = applyIcc (lay, Image.DeviceCmyk),
               alpha = Image.Opaque, paletteOpt = NONE}
            end
        | 6 =>
            let
              val () =
                if spp < 3 then
                  TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "YCbCr TIFF requires SamplesPerPixel >= 3")
                else ()
              val () =
                if bpc <> 8 then
                  TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                                "YCbCr TIFF requires 8-bit samples")
                else ()
            in
              {layout = Image.Rgb8, colorSpace = applyIcc (Image.Rgb8, Image.SRgb),
               alpha = Image.Opaque, paletteOpt = NONE}
            end
        | 8 =>
            let
              val () =
                if spp < 3 then
                  TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "CIELab TIFF requires SamplesPerPixel >= 3")
                else ()
              val () =
                if bpc <> 8 andalso bpc <> 16 then
                  TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                                "CIELab integer TIFF requires 8-bit or 16-bit samples")
                else ()
              val hasA = spp >= 4
            in
              {layout = Image.Float32x4, colorSpace = Image.CieLabD50,
               alpha = resolveAlpha hasA, paletteOpt = NONE}
            end
        | 9 =>
            let
              val () =
                if spp < 3 then
                  TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "ICCLab TIFF requires SamplesPerPixel >= 3")
                else ()
              val () =
                if bpc <> 8 andalso bpc <> 16 then
                  TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                                "ICCLab integer TIFF requires 8-bit or 16-bit samples")
                else ()
              val hasA = spp >= 4
            in
              {layout = Image.Float32x4, colorSpace = Image.CieLabD50,
               alpha = resolveAlpha hasA, paletteOpt = NONE}
            end
        | _ =>
            TiffIfd.fail (TiffIfd.EUnsupportedPhotometric, NONE,
                          "unsupported PhotometricInterpretation " ^ Int.toString photometric)
    end

  (* ---- Unpacking decoded chunk bytes into Image.Buffer ---- *)

  fun initFloatBufferAlpha (buf : Image.Buffer.buffer, is64 : bool) : unit =
    let
      val {bytes = arr, offset = _, pitch} = Image.Buffer.rawArray buf
      val w = Image.Buffer.width buf
      val h = Image.Buffer.height buf
      val bpp = if is64 then 32 else 16
      val c3Off = if is64 then 24 else 12
      val oneBytes = if is64 then f64OneLe else f32OneLe
      val nBytes = if is64 then 8 else 4
      fun row y =
        if y >= h then ()
        else
          let
            val rBase = y * pitch
            fun col x =
              if x >= w then ()
              else
                let
                  val pOff = rBase + x * bpp + c3Off
                  fun cp k =
                    if k >= nBytes then ()
                    else (Word8Array.update (arr, pOff + k, Word8Vector.sub (oneBytes, k)); cp (k + 1))
                in
                  cp 0;
                  col (x + 1)
                end
          in
            col 0;
            row (y + 1)
          end
    in
      row 0
    end

  fun readSampleUInt (order : TiffIfd.byte_order, raw : Word8Vector.vector,
                      rowOff : int, sampleIdx : int, bpc : int) : int =
    case bpc of
      8 => Word8.toInt (Word8Vector.sub (raw, rowOff + sampleIdx))
    | 16 => TiffIfd.u16 (order, raw, rowOff + sampleIdx * 2)
    | 1 =>
        let
          val b = Word8.toInt (Word8Vector.sub (raw, rowOff + (sampleIdx div 8)))
          val shift = Word.fromInt (7 - (sampleIdx mod 8))
        in
          Word.toInt (Word.andb (Word.>> (Word.fromInt b, shift), 0w1))
        end
    | 2 =>
        let
          val b = Word8.toInt (Word8Vector.sub (raw, rowOff + (sampleIdx div 4)))
          val shift = Word.fromInt (6 - (sampleIdx mod 4) * 2)
        in
          Word.toInt (Word.andb (Word.>> (Word.fromInt b, shift), 0w3))
        end
    | 4 =>
        let
          val b = Word8.toInt (Word8Vector.sub (raw, rowOff + (sampleIdx div 2)))
        in
          if sampleIdx mod 2 = 0 then b div 16 else b mod 16
        end
    | _ => 0

  fun scaleSubByteTo8 (bpc : int, sf : int, v : int, isPaletteIdx : bool) : int =
    if isPaletteIdx then v
    else
      case bpc of
        1 => v * 255
      | 2 => v * 85
      | 4 => v * 17
      | 8 => if sf = 2 then (v + 128) mod 256 else v
      | _ => v

  fun readSampleTo16 (order : TiffIfd.byte_order, raw : Word8Vector.vector,
                      rowOff : int, sampleIdx : int, bpc : int, sf : int) : int =
    if bpc = 16 then
      let val u = TiffIfd.u16 (order, raw, rowOff + sampleIdx * 2)
      in if sf = 2 then (u + 32768) mod 65536 else u end
    else
      (* 32-bit integer *)
      let
        val w = TiffIfd.u32w (order, raw, rowOff + sampleIdx * 4)
        val wu = if sf = 2 then Word32.xorb (w, 0wx80000000) else w
      in
        Word32.toInt (Word32.>> (wu, 0w16))
      end

  fun unpackGenericSubChunk {
        buf : Image.Buffer.buffer,
        layout : Image.pixel_layout,
        paletteOpt : Word8Vector.vector option,
        photometric : int,
        spp : int,
        bpc : int,
        sampleFormat : int,
        planar : bool,
        planeIdx : int,
        sampleOrder : TiffIfd.byte_order,
        raw : Word8Vector.vector,
        srcOffX : int,
        srcOffY : int,
        dstOffX : int,
        dstOffY : int,
        chunkW : int,
        copyW : int,
        copyH : int
      } : unit =
    let
      val {bytes = dstArr, offset = _, pitch} = Image.Buffer.rawArray buf
      val bpp = Image.bytesPerPixel layout
      val chunkColors = if planar then 1 else spp
      val srcRowBytes = rowBytesChecked (chunkW, chunkColors, bpc)
    in
      if sampleFormat = 3 then
        (* IEEE-754 32-bit or 64-bit float into Float32x4 / Float64x4 *)
        let
          val is64 = (bpc = 64)
          val elemBytes = if is64 then 8 else 4
          val isGray = (photometric = 0 orelse photometric = 1)
          fun writeFloatVal (dstPixOff : int, ch : int, sOff : int) =
            if isGray then
              if ch = 0 then
                if photometric = 0 then
                  if is64 then
                    let val g = 1.0 - readF64 (sampleOrder, raw, sOff)
                    in
                      writeF64Le (dstArr, dstPixOff, g);
                      writeF64Le (dstArr, dstPixOff + 8, g);
                      writeF64Le (dstArr, dstPixOff + 16, g)
                    end
                  else
                    let val g = 1.0 - readF32 (sampleOrder, raw, sOff)
                    in
                      writeF32Le (dstArr, dstPixOff, g);
                      writeF32Le (dstArr, dstPixOff + 4, g);
                      writeF32Le (dstArr, dstPixOff + 8, g)
                    end
                else
                  (copyFloatElem (sampleOrder, TiffIfd.LittleEndian, raw, sOff, dstArr, dstPixOff, elemBytes);
                   copyFloatElem (sampleOrder, TiffIfd.LittleEndian, raw, sOff, dstArr, dstPixOff + elemBytes, elemBytes);
                   copyFloatElem (sampleOrder, TiffIfd.LittleEndian, raw, sOff, dstArr, dstPixOff + 2 * elemBytes, elemBytes))
              else if ch = 1 then
                copyFloatElem (sampleOrder, TiffIfd.LittleEndian, raw, sOff, dstArr, dstPixOff + 3 * elemBytes, elemBytes)
              else ()
            else if ch < 4 then
              copyFloatElem (sampleOrder, TiffIfd.LittleEndian, raw, sOff, dstArr, dstPixOff + ch * elemBytes, elemBytes)
            else ()
          fun row dy =
            if dy >= copyH then ()
            else
              let
                val sRow = (srcOffY + dy) * srcRowBytes
                val dRow = (dstOffY + dy) * pitch + dstOffX * bpp
                fun col dx =
                  if dx >= copyW then ()
                  else
                    let
                      val sx = srcOffX + dx
                      val dPix = dRow + dx * bpp
                    in
                      if planar then
                        writeFloatVal (dPix, planeIdx, sRow + sx * elemBytes)
                      else
                        let
                          fun chLoop c =
                            if c >= spp then ()
                            else (writeFloatVal (dPix, c, sRow + (sx * spp + c) * elemBytes);
                                  chLoop (c + 1))
                        in chLoop 0 end;
                      col (dx + 1)
                    end
              in
                col 0;
                row (dy + 1)
              end
        in
          row 0
        end
      else if photometric = 8 orelse photometric = 9 then
        (* CIELab (8) or ICCLab (9) integer 8/16-bit into Float32x4 CieLabD50 *)
        let
          fun labChanVal (ch : int, sRow : int, sIdx : int) : real =
            if bpc = 8 then
              let val v = Word8.toInt (Word8Vector.sub (raw, sRow + sIdx))
              in
                if ch = 0 then Real.fromInt v * (100.0 / 255.0)
                else if ch = 1 orelse ch = 2 then
                  if photometric = 8 then Real.fromInt (if v >= 128 then v - 256 else v)
                  else Real.fromInt (v - 128)
                else Real.fromInt v / 255.0
              end
            else
              let val u = TiffIfd.u16 (sampleOrder, raw, sRow + sIdx * 2)
              in
                if ch = 0 then
                  if photometric = 8 then Real.fromInt u * (100.0 / 65535.0)
                  else Real.fromInt u * (100.0 / 65280.0)
                else if ch = 1 orelse ch = 2 then
                  if photometric = 8 then
                    Real.fromInt (if u >= 32768 then u - 65536 else u) / 256.0
                  else
                    Real.fromInt (u - 32768) / 256.0
                else Real.fromInt u / 65535.0
              end
          fun row dy =
            if dy >= copyH then ()
            else
              let
                val sRow = (srcOffY + dy) * srcRowBytes
                val dRow = (dstOffY + dy) * pitch + dstOffX * bpp
                fun col dx =
                  if dx >= copyW then ()
                  else
                    let
                      val sx = srcOffX + dx
                      val dPix = dRow + dx * 16
                    in
                      if planar then
                        if planeIdx < 4 then
                          writeF32Le (dstArr, dPix + planeIdx * 4, labChanVal (planeIdx, sRow, sx))
                        else ()
                      else
                        let
                          val nC = Int.min (spp, 4)
                          fun chLoop c =
                            if c >= nC then ()
                            else (writeF32Le (dstArr, dPix + c * 4, labChanVal (c, sRow, sx * spp + c));
                                  chLoop (c + 1))
                        in chLoop 0 end;
                      col (dx + 1)
                    end
              in
                col 0;
                row (dy + 1)
              end
        in
          row 0
        end
      else if photometric = 3 andalso spp >= 2 then
        (* PaletteColor + ExtraSamples alpha -> Rgba8 *)
        let
          val pal = Option.valOf paletteOpt
          val palEntries = Word8Vector.length pal div 4
          fun writeIdxRgb (dPix : int, idx : int) =
            let
              val safeIdx = if idx < 0 then 0 else if idx >= palEntries then palEntries - 1 else idx
              val pBase = safeIdx * 4
            in
              Word8Array.update (dstArr, dPix, Word8Vector.sub (pal, pBase));
              Word8Array.update (dstArr, dPix + 1, Word8Vector.sub (pal, pBase + 1));
              Word8Array.update (dstArr, dPix + 2, Word8Vector.sub (pal, pBase + 2))
            end
          fun row dy =
            if dy >= copyH then ()
            else
              let
                val sRow = (srcOffY + dy) * srcRowBytes
                val dRow = (dstOffY + dy) * pitch + dstOffX * 4
                fun col dx =
                  if dx >= copyW then ()
                  else
                    let
                      val sx = srcOffX + dx
                      val dPix = dRow + dx * 4
                    in
                      if planar then
                        if planeIdx = 0 then
                          writeIdxRgb (dPix, readSampleUInt (sampleOrder, raw, sRow, sx, bpc))
                        else if planeIdx = 1 then
                          let val a = scaleSubByteTo8 (bpc, sampleFormat,
                                                       readSampleUInt (sampleOrder, raw, sRow, sx, bpc), false)
                          in Word8Array.update (dstArr, dPix + 3, Word8.fromInt a) end
                        else ()
                      else
                        let
                          val idx = readSampleUInt (sampleOrder, raw, sRow, sx * spp, bpc)
                          val a = scaleSubByteTo8 (bpc, sampleFormat,
                                                   readSampleUInt (sampleOrder, raw, sRow, sx * spp + 1, bpc), false)
                        in
                          writeIdxRgb (dPix, idx);
                          Word8Array.update (dstArr, dPix + 3, Word8.fromInt a)
                        end;
                      col (dx + 1)
                    end
              in
                col 0;
                row (dy + 1)
              end
        in
          row 0
        end
      else if bpc <= 8 then
        (* 1/2/4/8-bit integer -> Gray8 / GrayAlpha8 / Rgb8 / Rgba8 / Cmyk8 / Indexed8 *)
        let
          val isPalIdx = (photometric = 3)
          val isWhite0 = (photometric = 0)
          val dstChans = bpp
          fun row dy =
            if dy >= copyH then ()
            else
              let
                val sRow = (srcOffY + dy) * srcRowBytes
                val dRow = (dstOffY + dy) * pitch + dstOffX * bpp
                fun col dx =
                  if dx >= copyW then ()
                  else
                    let
                      val sx = srcOffX + dx
                      val dPix = dRow + dx * bpp
                    in
                      if planar then
                        if planeIdx < dstChans then
                          let
                            val rawV = readSampleUInt (sampleOrder, raw, sRow, sx, bpc)
                            val v0 = scaleSubByteTo8 (bpc, sampleFormat, rawV, isPalIdx)
                            val v = if isWhite0 andalso planeIdx = 0 then 255 - v0 else v0
                          in
                            Word8Array.update (dstArr, dPix + planeIdx, Word8.fromInt v)
                          end
                        else ()
                      else
                        let
                          val nC = Int.min (spp, dstChans)
                          fun chLoop c =
                            if c >= nC then ()
                            else
                              let
                                val rawV = readSampleUInt (sampleOrder, raw, sRow, sx * spp + c, bpc)
                                val v0 = scaleSubByteTo8 (bpc, sampleFormat, rawV, isPalIdx)
                                val v = if isWhite0 andalso c = 0 then 255 - v0 else v0
                              in
                                Word8Array.update (dstArr, dPix + c, Word8.fromInt v);
                                chLoop (c + 1)
                              end
                        in chLoop 0 end;
                      col (dx + 1)
                    end
              in
                col 0;
                row (dy + 1)
              end
        in
          row 0
        end
      else
        (* 16/32-bit integer -> Gray16 / GrayAlpha16 / Rgb16 / Rgba16 / Cmyk16 *)
        let
          val isWhite0 = (photometric = 0)
          val dstChans = bpp div 2
          fun row dy =
            if dy >= copyH then ()
            else
              let
                val sRow = (srcOffY + dy) * srcRowBytes
                val dRow = (dstOffY + dy) * pitch + dstOffX * bpp
                fun col dx =
                  if dx >= copyW then ()
                  else
                    let
                      val sx = srcOffX + dx
                      val dPix = dRow + dx * bpp
                    in
                      if planar then
                        if planeIdx < dstChans then
                          let
                            val v0 = readSampleTo16 (sampleOrder, raw, sRow, sx, bpc, sampleFormat)
                            val v = if isWhite0 andalso planeIdx = 0 then 65535 - v0 else v0
                          in
                            writeU16Le (dstArr, dPix + planeIdx * 2, v)
                          end
                        else ()
                      else
                        let
                          val nC = Int.min (spp, dstChans)
                          fun chLoop c =
                            if c >= nC then ()
                            else
                              let
                                val v0 = readSampleTo16 (sampleOrder, raw, sRow, sx * spp + c, bpc, sampleFormat)
                                val v = if isWhite0 andalso c = 0 then 65535 - v0 else v0
                              in
                                writeU16Le (dstArr, dPix + c * 2, v);
                                chLoop (c + 1)
                              end
                        in chLoop 0 end;
                      col (dx + 1)
                    end
              in
                col 0;
                row (dy + 1)
              end
        in
          row 0
        end
    end

  fun unpackGenericChunk {
        buf : Image.Buffer.buffer,
        layout : Image.pixel_layout,
        paletteOpt : Word8Vector.vector option,
        photometric : int,
        spp : int,
        bpc : int,
        sampleFormat : int,
        planar : bool,
        planeIdx : int,
        sampleOrder : TiffIfd.byte_order,
        raw : Word8Vector.vector,
        x0 : int,
        y0 : int,
        chunkW : int,
        copyW : int,
        copyH : int
      } : unit =
    unpackGenericSubChunk {
      buf = buf, layout = layout, paletteOpt = paletteOpt,
      photometric = photometric, spp = spp, bpc = bpc,
      sampleFormat = sampleFormat, planar = planar, planeIdx = planeIdx,
      sampleOrder = sampleOrder, raw = raw,
      srcOffX = 0, srcOffY = 0, dstOffX = x0, dstOffY = y0,
      chunkW = chunkW, copyW = copyW, copyH = copyH
    }

  (* ---- Non-JPEG YCbCr (Photometric = 6) Unpacking (TIFF 6.0 section 21) ---- *)

  fun ycbcrToRgb (lr : real, lg : real, lb : real, yv : int, cb : int, cr : int)
      : Word8.word * Word8.word * Word8.word =
    let
      val yf = Real.fromInt yv
      val cbf = Real.fromInt (cb - 128)
      val crf = Real.fromInt (cr - 128)
      val rf = yf + (2.0 - 2.0 * lr) * crf
      val bf = yf + (2.0 - 2.0 * lb) * cbf
      val gf = (yf - lr * rf - lb * bf) / lg
    in
      (clampRealToByte rf, clampRealToByte gf, clampRealToByte bf)
    end

  fun unpackYCbCrChunkySub {
        buf : Image.Buffer.buffer,
        raw : Word8Vector.vector,
        srcOffX : int, srcOffY : int,
        dstOffX : int, dstOffY : int,
        chunkW : int, chunkH : int,
        copyW : int, copyH : int,
        sh : int, sv : int,
        lr : real, lg : real, lb : real
      } : unit =
    let
      val {bytes = dstArr, offset = _, pitch} = Image.Buffer.rawArray buf
      val blocksX = (chunkW + sh - 1) div sh
      val blockSize = sh * sv + 2
      val _ = chunkH
      fun row dy =
        if dy >= copyH then ()
        else
          let
            val sy = srcOffY + dy
            val by = sy div sv
            val ssy = sy mod sv
            val dRow = (dstOffY + dy) * pitch + dstOffX * 3
            fun col dx =
              if dx >= copyW then ()
              else
                let
                  val sx = srcOffX + dx
                  val bx = sx div sh
                  val ssx = sx mod sh
                  val base = (by * blocksX + bx) * blockSize
                  val yv = Word8.toInt (Word8Vector.sub (raw, base + ssy * sh + ssx))
                  val cb = Word8.toInt (Word8Vector.sub (raw, base + sh * sv))
                  val cr = Word8.toInt (Word8Vector.sub (raw, base + sh * sv + 1))
                  val (r, g, b) = ycbcrToRgb (lr, lg, lb, yv, cb, cr)
                  val dPix = dRow + dx * 3
                in
                  Word8Array.update (dstArr, dPix, r);
                  Word8Array.update (dstArr, dPix + 1, g);
                  Word8Array.update (dstArr, dPix + 2, b);
                  col (dx + 1)
                end
          in
            col 0;
            row (dy + 1)
          end
    in
      row 0
    end

  fun unpackYCbCrChunky {
        buf : Image.Buffer.buffer,
        raw : Word8Vector.vector,
        x0 : int, y0 : int,
        chunkW : int, chunkH : int,
        copyW : int, copyH : int,
        sh : int, sv : int,
        lr : real, lg : real, lb : real
      } : unit =
    unpackYCbCrChunkySub {
      buf = buf, raw = raw,
      srcOffX = 0, srcOffY = 0, dstOffX = x0, dstOffY = y0,
      chunkW = chunkW, chunkH = chunkH, copyW = copyW, copyH = copyH,
      sh = sh, sv = sv, lr = lr, lg = lg, lb = lb
    }

  fun unpackYCbCrPlanarSub {
        buf : Image.Buffer.buffer,
        yPlane : Word8Vector.vector,
        cbPlane : Word8Vector.vector,
        crPlane : Word8Vector.vector,
        srcOffX : int, srcOffY : int,
        dstOffX : int, dstOffY : int,
        chunkW : int,
        copyW : int, copyH : int,
        sh : int, sv : int,
        lr : real, lg : real, lb : real
      } : unit =
    let
      val {bytes = dstArr, offset = _, pitch} = Image.Buffer.rawArray buf
      val cw = (chunkW + sh - 1) div sh
      fun row dy =
        if dy >= copyH then ()
        else
          let
            val sy = srcOffY + dy
            val cy = sy div sv
            val dRow = (dstOffY + dy) * pitch + dstOffX * 3
            fun col dx =
              if dx >= copyW then ()
              else
                let
                  val sx = srcOffX + dx
                  val yv = Word8.toInt (Word8Vector.sub (yPlane, sy * chunkW + sx))
                  val cx = sx div sh
                  val cb = Word8.toInt (Word8Vector.sub (cbPlane, cy * cw + cx))
                  val cr = Word8.toInt (Word8Vector.sub (crPlane, cy * cw + cx))
                  val (r, g, b) = ycbcrToRgb (lr, lg, lb, yv, cb, cr)
                  val dPix = dRow + dx * 3
                in
                  Word8Array.update (dstArr, dPix, r);
                  Word8Array.update (dstArr, dPix + 1, g);
                  Word8Array.update (dstArr, dPix + 2, b);
                  col (dx + 1)
                end
          in
            col 0;
            row (dy + 1)
          end
    in
      row 0
    end

  fun unpackYCbCrPlanar {
        buf : Image.Buffer.buffer,
        yPlane : Word8Vector.vector,
        cbPlane : Word8Vector.vector,
        crPlane : Word8Vector.vector,
        x0 : int, y0 : int,
        chunkW : int,
        copyW : int, copyH : int,
        sh : int, sv : int,
        lr : real, lg : real, lb : real
      } : unit =
    unpackYCbCrPlanarSub {
      buf = buf, yPlane = yPlane, cbPlane = cbPlane, crPlane = crPlane,
      srcOffX = 0, srcOffY = 0, dstOffX = x0, dstOffY = y0,
      chunkW = chunkW, copyW = copyW, copyH = copyH,
      sh = sh, sv = sv, lr = lr, lg = lg, lb = lb
    }

  (* ---- Blitting decoded JPEG-in-TIFF chunks into Image.Buffer ---- *)

  fun blitJpegSubChunk {
        buf : Image.Buffer.buffer,
        dstLayout : Image.pixel_layout,
        photometric : int,
        planar : bool,
        planeIdx : int,
        jImg : Image.t,
        srcOffX : int, srcOffY : int,
        dstOffX : int, dstOffY : int,
        copyW : int, copyH : int
      } : unit =
    let
      val jw = Image.width jImg
      val jh = Image.height jImg
      val () =
        if jw < srcOffX + copyW orelse jh < srcOffY + copyH then
          TiffIfd.fail (TiffIfd.EDecompressionFailed, NONE,
                        "decoded JPEG strip/tile smaller than expected region")
        else ()
      val {bytes = dstArr, offset = _, pitch = dPitch} = Image.Buffer.rawArray buf
      val dBpp = Image.bytesPerPixel dstLayout
      val jLay = Image.layout jImg
      val {bytes = srcVec, offset = sOff, pitch = sPitch} = Image.rawBytes jImg
      val sBpp = Image.bytesPerPixel jLay
    in
      if planar then
        let
          fun row dy =
            if dy >= copyH then ()
            else
              let
                val sRow = sOff + (srcOffY + dy) * sPitch + srcOffX * sBpp
                val dRow = (dstOffY + dy) * dPitch + dstOffX * dBpp
                fun col dx =
                  if dx >= copyW then ()
                  else
                    let
                      val v0 = Word8.toInt (Word8Vector.sub (srcVec, sRow + dx * sBpp))
                      val v = if photometric = 0 andalso planeIdx = 0 then 255 - v0 else v0
                    in
                      if planeIdx < dBpp then
                        Word8Array.update (dstArr, dRow + dx * dBpp + planeIdx, Word8.fromInt v)
                      else ();
                      col (dx + 1)
                    end
              in
                col 0;
                row (dy + 1)
              end
        in row 0 end
      else if jLay = dstLayout andalso photometric <> 0 then
        let
          val rowLen = copyW * dBpp
          fun row dy =
            if dy >= copyH then ()
            else
              let
                val sl = Word8VectorSlice.slice (
                  srcVec, sOff + (srcOffY + dy) * sPitch + srcOffX * dBpp, SOME rowLen)
              in
                Word8ArraySlice.copyVec {
                  src = sl, dst = dstArr, di = (dstOffY + dy) * dPitch + dstOffX * dBpp};
                row (dy + 1)
              end
        in row 0 end
      else if photometric = 0 andalso dstLayout = Image.Gray8 andalso jLay = Image.Gray8 then
        let
          fun row dy =
            if dy >= copyH then ()
            else
              let
                val sRow = sOff + (srcOffY + dy) * sPitch + srcOffX
                val dRow = (dstOffY + dy) * dPitch + dstOffX
                fun col dx =
                  if dx >= copyW then ()
                  else
                    let val g = 255 - Word8.toInt (Word8Vector.sub (srcVec, sRow + dx))
                    in
                      Word8Array.update (dstArr, dRow + dx, Word8.fromInt g);
                      col (dx + 1)
                    end
              in
                col 0;
                row (dy + 1)
              end
        in row 0 end
      else
        (* Fallback pixel copy via Image.getRgba8 / setRgba8 for mismatched JPEG/TIFF layouts *)
        let
          fun row dy =
            if dy >= copyH then ()
            else
              let
                fun col dx =
                  if dx >= copyW then ()
                  else
                    let
                      val (r, g, b, a) = Image.getRgba8 (jImg, srcOffX + dx, srcOffY + dy)
                      val rgba =
                        if photometric = 0 then
                          let val inv = Word8.fromInt (255 - Word8.toInt r)
                          in (inv, inv, inv, a) end
                        else (r, g, b, a)
                    in
                      Image.Buffer.setRgba8 (buf, dstOffX + dx, dstOffY + dy, rgba);
                      col (dx + 1)
                    end
              in
                col 0;
                row (dy + 1)
              end
        in row 0 end
    end

  fun blitJpegChunk {
        buf : Image.Buffer.buffer,
        dstLayout : Image.pixel_layout,
        photometric : int,
        planar : bool,
        planeIdx : int,
        jImg : Image.t,
        x0 : int, y0 : int,
        copyW : int, copyH : int
      } : unit =
    blitJpegSubChunk {
      buf = buf, dstLayout = dstLayout, photometric = photometric,
      planar = planar, planeIdx = planeIdx, jImg = jImg,
      srcOffX = 0, srcOffY = 0, dstOffX = x0, dstOffY = y0,
      copyW = copyW, copyH = copyH
    }

  (* ---- Raw N-band sample decoding and encoding ---- *)

  fun validateBandSpec (bpc : int, sampleFormat : int) : unit =
    if sampleFormat = 1 then
      if bpc <> 1 andalso bpc <> 2 andalso bpc <> 4
         andalso bpc <> 8 andalso bpc <> 16 andalso bpc <> 32 then
        TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                      "unsupported unsigned BitsPerSample " ^ Int.toString bpc)
      else ()
    else if sampleFormat = 2 then
      if bpc <> 8 andalso bpc <> 16 andalso bpc <> 32 then
        TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                      "unsupported signed BitsPerSample " ^ Int.toString bpc)
      else ()
    else if sampleFormat = 3 then
      if bpc <> 32 andalso bpc <> 64 then
        TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                      "unsupported floating-point BitsPerSample " ^ Int.toString bpc)
      else ()
    else
      TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                    "unsupported TIFF SampleFormat " ^ Int.toString sampleFormat)

  fun allocBandArrays (spp : int, bpc : int, sampleFormat : int, nPixels : int) : band_arr vector =
    let
      val () = validateBandSpec (bpc, sampleFormat)
      val () =
        if nPixels < 0 orelse nPixels > Array.maxLen orelse nPixels > Word8Array.maxLen then
          TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "band pixel count exceeds array limit")
        else ()
      fun one _ =
        if sampleFormat = 1 then
          if bpc <= 8 then ArrU8 (Word8Array.array (nPixels, 0w0))
          else if bpc = 16 then ArrU16 (Array.array (nPixels, 0))
          else ArrU32 (Array.array (nPixels, 0w0))
        else if sampleFormat = 2 then
          if bpc = 8 then ArrS8 (Array.array (nPixels, 0))
          else if bpc = 16 then ArrS16 (Array.array (nPixels, 0))
          else ArrS32 (Array.array (nPixels, Int32.fromInt 0))
        else
          if bpc = 32 then ArrF32 (Array.array (nPixels, 0.0))
          else ArrF64 (Array.array (nPixels, 0.0))
    in
      Vector.tabulate (spp, one)
    end

  fun freezeBandArrays (arrs : band_arr vector) : band_data vector =
    Vector.map (fn a =>
      case a of
        ArrU8 arr => BandU8 (Word8Array.vector arr)
      | ArrS8 arr => BandS8 (Array.vector arr)
      | ArrU16 arr => BandU16 (Array.vector arr)
      | ArrS16 arr => BandS16 (Array.vector arr)
      | ArrU32 arr => BandU32 (Array.vector arr)
      | ArrS32 arr => BandS32 (Array.vector arr)
      | ArrF32 arr => BandF32 (Array.vector arr)
      | ArrF64 arr => BandF64 (Array.vector arr)) arrs

  fun unpackBandsSubChunk {
        dstBands : band_arr vector,
        dstW : int,
        spp : int,
        bpc : int,
        sampleFormat : int,
        planar : bool,
        planeIdx : int,
        sampleOrder : TiffIfd.byte_order,
        raw : Word8Vector.vector,
        srcOffX : int,
        srcOffY : int,
        dstOffX : int,
        dstOffY : int,
        chunkW : int,
        copyW : int,
        copyH : int
      } : unit =
    let
      val chunkColors = if planar then 1 else spp
      val srcRowBytes = rowBytesChecked (chunkW, chunkColors, bpc)
      fun writeOne (band : band_arr, dIdx : int, sRow : int, sIdx : int) : unit =
        case band of
          ArrU8 arr =>
            let val v = readSampleUInt (sampleOrder, raw, sRow, sIdx, bpc)
            in Word8Array.update (arr, dIdx, Word8.fromInt v) end
        | ArrS8 arr =>
            let
              val u = Word8.toInt (Word8Vector.sub (raw, sRow + sIdx))
              val v = if u >= 128 then u - 256 else u
            in Array.update (arr, dIdx, v) end
        | ArrU16 arr =>
            Array.update (arr, dIdx, TiffIfd.u16 (sampleOrder, raw, sRow + sIdx * 2))
        | ArrS16 arr =>
            Array.update (arr, dIdx, TiffIfd.i16 (sampleOrder, raw, sRow + sIdx * 2))
        | ArrU32 arr =>
            Array.update (arr, dIdx, TiffIfd.u32w (sampleOrder, raw, sRow + sIdx * 4))
        | ArrS32 arr =>
            Array.update (arr, dIdx, TiffIfd.word32ToInt32 (TiffIfd.u32w (sampleOrder, raw, sRow + sIdx * 4)))
        | ArrF32 arr =>
            Array.update (arr, dIdx, readF32 (sampleOrder, raw, sRow + sIdx * 4))
        | ArrF64 arr =>
            Array.update (arr, dIdx, readF64 (sampleOrder, raw, sRow + sIdx * 8))

      fun row dy =
        if dy >= copyH then ()
        else
          let
            val sRow = (srcOffY + dy) * srcRowBytes
            val dRow = (dstOffY + dy) * dstW + dstOffX
            fun col dx =
              if dx >= copyW then ()
              else
                let
                  val sx = srcOffX + dx
                  val dIdx = dRow + dx
                in
                  if planar then
                    writeOne (Vector.sub (dstBands, planeIdx), dIdx, sRow, sx)
                  else
                    let
                      fun chLoop c =
                        if c >= spp then ()
                        else (writeOne (Vector.sub (dstBands, c), dIdx, sRow, sx * spp + c);
                              chLoop (c + 1))
                    in chLoop 0 end;
                  col (dx + 1)
                end
          in
            col 0;
            row (dy + 1)
          end
    in
      row 0
    end

  fun blitJpegBandsSubChunk {
        dstBands : band_arr vector,
        dstW : int,
        spp : int,
        planar : bool,
        planeIdx : int,
        jImg : Image.t,
        srcOffX : int, srcOffY : int,
        dstOffX : int, dstOffY : int,
        copyW : int, copyH : int
      } : unit =
    let
      val jw = Image.width jImg
      val jh = Image.height jImg
      val () =
        if jw < srcOffX + copyW orelse jh < srcOffY + copyH then
          TiffIfd.fail (TiffIfd.EDecompressionFailed, NONE,
                        "decoded JPEG strip/tile smaller than expected region")
        else ()
      val jLay = Image.layout jImg
      val {bytes = srcVec, offset = sOff, pitch = sPitch} = Image.rawBytes jImg
      val sBpp = Image.bytesPerPixel jLay
      fun row dy =
        if dy >= copyH then ()
        else
          let
            val sRow = sOff + (srcOffY + dy) * sPitch + srcOffX * sBpp
            val dRow = (dstOffY + dy) * dstW + dstOffX
            fun col dx =
              if dx >= copyW then ()
              else
                let val dIdx = dRow + dx
                in
                  if planar then
                    (case Vector.sub (dstBands, planeIdx) of
                       ArrU8 arr =>
                         Word8Array.update (arr, dIdx, Word8Vector.sub (srcVec, sRow + dx * sBpp))
                     | _ => ())
                  else
                    let
                      val nC = Int.min (spp, sBpp)
                      fun chLoop c =
                        if c >= nC then ()
                        else
                          (case Vector.sub (dstBands, c) of
                             ArrU8 arr =>
                               Word8Array.update (arr, dIdx, Word8Vector.sub (srcVec, sRow + dx * sBpp + c))
                           | _ => ();
                           chLoop (c + 1))
                    in chLoop 0 end;
                  col (dx + 1)
                end
          in
            col 0;
            row (dy + 1)
          end
    in
      row 0
    end

  fun unpackYCbCrChunkyBandsSub {
        dstBands : band_arr vector,
        dstW : int,
        raw : Word8Vector.vector,
        srcOffX : int, srcOffY : int,
        dstOffX : int, dstOffY : int,
        chunkW : int,
        copyW : int, copyH : int,
        sh : int, sv : int,
        lr : real, lg : real, lb : real
      } : unit =
    let
      val blocksX = (chunkW + sh - 1) div sh
      val blockSize = sh * sv + 2
      val arrR = case Vector.sub (dstBands, 0) of ArrU8 a => a | _ => Word8Array.array (0, 0w0)
      val arrG = case Vector.sub (dstBands, 1) of ArrU8 a => a | _ => Word8Array.array (0, 0w0)
      val arrB = case Vector.sub (dstBands, 2) of ArrU8 a => a | _ => Word8Array.array (0, 0w0)
      fun row dy =
        if dy >= copyH then ()
        else
          let
            val sy = srcOffY + dy
            val by = sy div sv
            val ssy = sy mod sv
            val dRow = (dstOffY + dy) * dstW + dstOffX
            fun col dx =
              if dx >= copyW then ()
              else
                let
                  val sx = srcOffX + dx
                  val bx = sx div sh
                  val ssx = sx mod sh
                  val base = (by * blocksX + bx) * blockSize
                  val yv = Word8.toInt (Word8Vector.sub (raw, base + ssy * sh + ssx))
                  val cb = Word8.toInt (Word8Vector.sub (raw, base + sh * sv))
                  val cr = Word8.toInt (Word8Vector.sub (raw, base + sh * sv + 1))
                  val (r, g, b) = ycbcrToRgb (lr, lg, lb, yv, cb, cr)
                  val dIdx = dRow + dx
                in
                  Word8Array.update (arrR, dIdx, r);
                  Word8Array.update (arrG, dIdx, g);
                  Word8Array.update (arrB, dIdx, b);
                  col (dx + 1)
                end
          in
            col 0;
            row (dy + 1)
          end
    in
      row 0
    end

  fun unpackYCbCrPlanarBandsSub {
        dstBands : band_arr vector,
        dstW : int,
        yPlane : Word8Vector.vector,
        cbPlane : Word8Vector.vector,
        crPlane : Word8Vector.vector,
        srcOffX : int, srcOffY : int,
        dstOffX : int, dstOffY : int,
        chunkW : int,
        copyW : int, copyH : int,
        sh : int, sv : int,
        lr : real, lg : real, lb : real
      } : unit =
    let
      val cw = (chunkW + sh - 1) div sh
      val arrR = case Vector.sub (dstBands, 0) of ArrU8 a => a | _ => Word8Array.array (0, 0w0)
      val arrG = case Vector.sub (dstBands, 1) of ArrU8 a => a | _ => Word8Array.array (0, 0w0)
      val arrB = case Vector.sub (dstBands, 2) of ArrU8 a => a | _ => Word8Array.array (0, 0w0)
      fun row dy =
        if dy >= copyH then ()
        else
          let
            val sy = srcOffY + dy
            val cy = sy div sv
            val dRow = (dstOffY + dy) * dstW + dstOffX
            fun col dx =
              if dx >= copyW then ()
              else
                let
                  val sx = srcOffX + dx
                  val yv = Word8.toInt (Word8Vector.sub (yPlane, sy * chunkW + sx))
                  val cx = sx div sh
                  val cb = Word8.toInt (Word8Vector.sub (cbPlane, cy * cw + cx))
                  val cr = Word8.toInt (Word8Vector.sub (crPlane, cy * cw + cx))
                  val (r, g, b) = ycbcrToRgb (lr, lg, lb, yv, cb, cr)
                  val dIdx = dRow + dx
                in
                  Word8Array.update (arrR, dIdx, r);
                  Word8Array.update (arrG, dIdx, g);
                  Word8Array.update (arrB, dIdx, b);
                  col (dx + 1)
                end
          in
            col 0;
            row (dy + 1)
          end
    in
      row 0
    end

  fun packAndCompressTile {
        order : TiffIfd.byte_order,
        compression : compression,
        predictor : predictor,
        planar : bool,
        tileW : int,
        tileH : int,
        spp : int,
        bpc : int,
        sampleFormat : int,
        srcW : int,
        srcH : int,
        bands : band_data vector
      } : Word8Vector.vector list =
    let
      val () = validateBandSpec (bpc, sampleFormat)
      val () =
        case predictor of
          PredNone => ()
        | PredHorizontal =>
            if sampleFormat = 3 then
              TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                            "PredHorizontal is only valid for integer samples")
            else ()
        | PredFloatingPoint =>
            if sampleFormat <> 3 then
              TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                            "PredFloatingPoint requires 32-bit or 64-bit float samples")
            else ()
      val () =
        case compression of
          Uncompressed => ()
        | PackBits => ()
        | Lzw => ()
        | Deflate => ()
        | _ =>
            TiffIfd.fail (TiffIfd.EUnsupportedCompression, NONE,
                          "tiled raw-band writer supports Uncompressed, PackBits, Lzw, and Deflate")
      val packOrder =
        case predictor of
          PredFloatingPoint => TiffIfd.BigEndian
        | PredHorizontal => if bpc >= 16 then TiffIfd.BigEndian else order
        | PredNone => order
      val expectedLen = mulChecked (srcW, srcH, "tile sample count overflow")
      val () =
        if Vector.length bands <> spp then
          TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                        "raw_bands length does not match page samplesPerPixel")
        else
          Vector.app (fn bd =>
            let
              val (okType, len) =
                case (sampleFormat, bpc, bd) of
                  (1, 1, BandU8 v) => (true, Word8Vector.length v)
                | (1, 2, BandU8 v) => (true, Word8Vector.length v)
                | (1, 4, BandU8 v) => (true, Word8Vector.length v)
                | (1, 8, BandU8 v) => (true, Word8Vector.length v)
                | (2, 8, BandS8 v) => (true, Vector.length v)
                | (1, 16, BandU16 v) => (true, Vector.length v)
                | (2, 16, BandS16 v) => (true, Vector.length v)
                | (1, 32, BandU32 v) => (true, Vector.length v)
                | (2, 32, BandS32 v) => (true, Vector.length v)
                | (3, 32, BandF32 v) => (true, Vector.length v)
                | (3, 64, BandF64 v) => (true, Vector.length v)
                | _ => (false, 0)
            in
              if not okType then
                TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                              "band_data constructor does not match page BitsPerSample/SampleFormat")
              else if len <> expectedLen then
                TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                              "band_data length does not match width * height")
              else ()
            end) bands

      fun writeSample (arr : Word8Array.array, rowOff : int, sIdx : int, bd : band_data, pIdx : int) : unit =
        case bd of
          BandU8 v =>
            let val x = Word8.toInt (Word8Vector.sub (v, pIdx))
            in
              case bpc of
                8 => Word8Array.update (arr, rowOff + sIdx, Word8.fromInt x)
              | 1 =>
                  let
                    val bOff = rowOff + (sIdx div 8)
                    val cur = Word8.toInt (Word8Array.sub (arr, bOff))
                    val shift = Word.fromInt (7 - (sIdx mod 8))
                    val bit = Word.<< (Word.fromInt (x mod 2), shift)
                  in
                    Word8Array.update (arr, bOff, Word8.fromInt (Word.toInt (Word.orb (Word.fromInt cur, bit))))
                  end
              | 2 =>
                  let
                    val bOff = rowOff + (sIdx div 4)
                    val cur = Word8.toInt (Word8Array.sub (arr, bOff))
                    val shift = Word.fromInt (6 - (sIdx mod 4) * 2)
                    val bits = Word.<< (Word.fromInt (x mod 4), shift)
                  in
                    Word8Array.update (arr, bOff, Word8.fromInt (Word.toInt (Word.orb (Word.fromInt cur, bits))))
                  end
              | 4 =>
                  let
                    val bOff = rowOff + (sIdx div 2)
                    val cur = Word8.toInt (Word8Array.sub (arr, bOff))
                    val nib = if sIdx mod 2 = 0 then (x mod 16) * 16 else x mod 16
                  in
                    Word8Array.update (arr, bOff, Word8.fromInt (cur + nib))
                  end
              | _ => ()
            end
        | BandS8 v => Binary.setI8 (arr, rowOff + sIdx, Vector.sub (v, pIdx))
        | BandU16 v => Binary.setU16 packOrder (arr, rowOff + sIdx * 2, Vector.sub (v, pIdx))
        | BandS16 v => Binary.setI16 packOrder (arr, rowOff + sIdx * 2, Vector.sub (v, pIdx))
        | BandU32 v => Binary.setU32 packOrder (arr, rowOff + sIdx * 4, Vector.sub (v, pIdx))
        | BandS32 v => Binary.setI32 packOrder (arr, rowOff + sIdx * 4, Vector.sub (v, pIdx))
        | BandF32 v => BinaryFloat.setF32 packOrder (arr, rowOff + sIdx * 4, Vector.sub (v, pIdx))
        | BandF64 v => BinaryFloat.setF64 packOrder (arr, rowOff + sIdx * 8, Vector.sub (v, pIdx))

      fun encodeOneChunk (chunkColors : int, planeOpt : int option) : Word8Vector.vector =
        let
          val rb = rowBytesChecked (tileW, chunkColors, bpc)
          val totalBytes = mulChecked (rb, tileH, "tile buffer byte size overflow")
          val () =
            if totalBytes > Word8Array.maxLen then
              TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "tile buffer exceeds maximum array length")
            else ()
          val arr = Word8Array.array (totalBytes, 0w0)
          fun row dy =
            if dy >= srcH then ()
            else
              let
                val dRow = dy * rb
                val sRow = dy * srcW
                fun col dx =
                  if dx >= srcW then ()
                  else
                    let val pIdx = sRow + dx
                    in
                      case planeOpt of
                        SOME p => writeSample (arr, dRow, dx, Vector.sub (bands, p), pIdx)
                      | NONE =>
                          let
                            fun chLoop c =
                              if c >= spp then ()
                              else (writeSample (arr, dRow, dx * spp + c, Vector.sub (bands, c), pIdx);
                                    chLoop (c + 1))
                          in chLoop 0 end;
                      col (dx + 1)
                    end
              in
                col 0;
                row (dy + 1)
              end
          val () = row 0
          val raw = Word8Array.vector arr
          val pred =
            case predictor of
              PredNone => raw
            | PredHorizontal =>
                let
                  val p = wrapCompress (fn () =>
                    Predictor.apply {
                      kind = Predictor.TiffHorizontal,
                      columns = tileW,
                      colors = chunkColors,
                      bitsPerComponent = bpc
                    } raw)
                in
                  if order = TiffIfd.LittleEndian andalso bpc = 16 then swap16 p
                  else if order = TiffIfd.LittleEndian andalso bpc = 32 then swap32 p
                  else p
                end
            | PredFloatingPoint =>
                wrapCompress (fn () =>
                  Predictor.apply {
                    kind = Predictor.TiffFloat,
                    columns = tileW,
                    colors = chunkColors,
                    bitsPerComponent = bpc
                  } raw)
        in
          case compression of
            Uncompressed => pred
          | PackBits => PackBits.compress pred
          | Lzw => Lzw.compress {earlyChange = true} pred
          | Deflate => Zlib.compress Deflate.Default pred
          | _ => pred
        end
    in
      if planar then
        List.tabulate (spp, fn p => encodeOneChunk (1, SOME p))
      else
        [encodeOneChunk (spp, NONE)]
    end

  (* ---- Encoding Page Pixels into Compressed Chunks ---- *)

  fun alphaModeToExtraSample (am : Image.alpha_mode) : int =
    case am of
      Image.Premultiplied => 1
    | Image.Unassociated => 2
    | Image.Opaque => 0

  fun isAllOpaquePalette (pal : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length pal div 4
      fun go i =
        if i >= n then true
        else Word8Vector.sub (pal, i * 4 + 3) = 0w255 andalso go (i + 1)
    in
      go 0
    end

  fun buildColorMapTag (order : TiffIfd.byte_order, pal : Word8Vector.vector) : TiffIfd.raw_tag =
    let
      val nEntries = Word8Vector.length pal div 4
      val arr = Word8Array.array (256 * 3 * 2, 0w0)
      fun fill i =
        if i >= nEntries orelse i >= 256 then ()
        else
          let
            val r = Word8.toInt (Word8Vector.sub (pal, i * 4)) * 257
            val g = Word8.toInt (Word8Vector.sub (pal, i * 4 + 1)) * 257
            val b = Word8.toInt (Word8Vector.sub (pal, i * 4 + 2)) * 257
          in
            TiffIfd.writeU16 (order, arr, i * 2, r);
            TiffIfd.writeU16 (order, arr, (256 + i) * 2, g);
            TiffIfd.writeU16 (order, arr, (512 + i) * 2, b);
            fill (i + 1)
          end
    in
      fill 0;
      {tag = TiffIfd.tagColorMap, fieldType = 3, count = 768, bytes = Word8Array.vector arr}
    end

  fun extractTileSubImage (img : Image.t, x0 : int, y0 : int, chunkW : int, chunkH : int) : Image.t =
    let
      val w = Image.width img
      val h = Image.height img
    in
      if x0 = 0 andalso chunkW = w andalso y0 + chunkH <= h then
        Image.subimage (img, {x = 0, y = y0, width = w, height = chunkH})
      else
        let
          val lay = Image.layout img
          val bpp = Image.bytesPerPixel lay
          val {bytes = srcVec, offset = sOff, pitch = sPitch} = Image.rawBytes img
          val totalBytes = mulChecked (mulChecked (chunkW, chunkH, "tile pixel count overflow"),
                                       bpp, "tile buffer byte size overflow")
          val () =
            if totalBytes > Word8Array.maxLen then
              TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "tile buffer exceeds maximum array length")
            else ()
          val dstArr = Word8Array.array (totalBytes, 0w0)
          fun row dy =
            if dy >= chunkH then ()
            else
              let
                val sy = Int.min (y0 + dy, h - 1)
                val sRow = sOff + sy * sPitch
                val dRow = dy * chunkW * bpp
                fun col dx =
                  if dx >= chunkW then ()
                  else
                    let
                      val sx = Int.min (x0 + dx, w - 1)
                      val sp = sRow + sx * bpp
                      val dp = dRow + dx * bpp
                      fun cp k =
                        if k >= bpp then ()
                        else (Word8Array.update (dstArr, dp + k, Word8Vector.sub (srcVec, sp + k));
                              cp (k + 1))
                    in
                      cp 0;
                      col (dx + 1)
                    end
              in
                col 0;
                row (dy + 1)
              end
        in
          row 0;
          Image.fromBytes {
            width = chunkW, height = chunkH, layout = lay,
            colorSpace = Image.colorSpace img, alpha = Image.alphaMode img,
            bytes = Word8Array.vector dstArr
          }
        end
    end

  fun encodePageChunks {
        img : Image.t,
        order : TiffIfd.byte_order,
        compression : compression,
        predictor : predictor,
        storage : storage,
        jpegQuality : int
      } : {
        photometric : int,
        spp : int,
        bps : int,
        sampleFormat : int,
        extraSamples : int list,
        colorMapOpt : TiffIfd.raw_tag option,
        ycbcrTags : TiffIfd.raw_tag list,
        faxTags : TiffIfd.raw_tag list,
        effectivePredictor : predictor,
        chunks : Word8Vector.vector list,
        tiled : bool,
        rowsPerStrip : int,
        tileWidth : int,
        tileHeight : int
      } =
    let
      val w = Image.width img
      val h = Image.height img

      val (tiled, rps, tw, th, chunkRegions) =
        case storage of
          Strips reqRps =>
            let
              val () =
                if reqRps <= 0 then
                  TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "Strips rowsPerStrip must be positive")
                else ()
              val effRps = Int.min (reqRps, h)
              val nStrips = (h - 1) div effRps + 1
              val regs = List.tabulate (nStrips, fn s =>
                let val y0 = s * effRps
                in (0, y0, w, Int.min (effRps, h - y0)) end)
            in
              (false, effRps, 0, 0, regs)
            end
        | Tiles {tileWidth, tileHeight} =>
            let
              val () =
                if tileWidth <= 0 orelse tileHeight <= 0 then
                  TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "tileWidth and tileHeight must be positive")
                else ()
              val tilesX = (w - 1) div tileWidth + 1
              val tilesY = (h - 1) div tileHeight + 1
              val _ = mulChecked (tilesX, tilesY, "tile count overflow")
              val regs =
                List.concat (List.tabulate (tilesY, fn ty =>
                  List.tabulate (tilesX, fn tx =>
                    (tx * tileWidth, ty * tileHeight, tileWidth, tileHeight))))
            in
              (true, 0, tileWidth, tileHeight, regs)
            end
    in
      case compression of
        Ccitt1D =>
          let
            val () =
              if predictor <> PredNone then
                TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                              "CCITT compression requires PredNone predictor")
              else ()
            val gImg =
              if Image.layout img = Image.Gray8 then img
              else ImageConvert.convert {layout = Image.Gray8, colorSpace = Image.SGray} img
            val {bytes = srcVec, offset = sOff, pitch = sPitch} = Image.rawBytes gImg
            fun encRegion (x0, y0, cw, ch) =
              let
                val rb = (cw - 1) div 8 + 1
                val totalB = mulChecked (rb, ch, "CCITT region buffer overflow")
                val () =
                  if totalB > Word8Array.maxLen then
                    TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "CCITT region buffer exceeds array limit")
                  else ()
                val rawArr = Word8Array.array (totalB, 0w0)
                fun row dy =
                  if dy >= ch then ()
                  else if y0 + dy >= h then row (dy + 1)
                  else
                    let
                      val sRow = sOff + (y0 + dy) * sPitch
                      val dRow = dy * rb
                      fun colByte bi =
                        if bi >= rb then ()
                        else
                          let
                            fun buildBits (k, acc) =
                              if k >= 8 then acc
                              else
                                let
                                  val dx = bi * 8 + k
                                  val bit =
                                    if dx < cw andalso x0 + dx < w then
                                      if Word8.toInt (Word8Vector.sub (srcVec, sRow + x0 + dx)) < 128
                                      then 1 else 0
                                    else 0
                                in
                                  buildBits (k + 1, acc * 2 + bit)
                                end
                          in
                            Word8Array.update (rawArr, dRow + bi, Word8.fromInt (buildBits (0, 0)));
                            colByte (bi + 1)
                          end
                    in
                      colByte 0;
                      row (dy + 1)
                    end
                val () = row 0
              in
                wrapCompress (fn () =>
                  Ccitt.encode {
                    mode = Ccitt.ModifiedHuffman1D,
                    columns = cw,
                    rows = SOME ch,
                    blackIs1 = true,
                    endOfLine = false,
                    encodedByteAlign = true,
                    endOfBlock = false,
                    lsbFirst = false,
                    maxOutput = NONE
                  } (Word8Array.vector rawArr))
              end
          in
            {
              photometric = 0, spp = 1, bps = 1, sampleFormat = 1,
              extraSamples = [], colorMapOpt = NONE, ycbcrTags = [],
              faxTags = [TiffIfd.makeShortTag (order, TiffIfd.tagFillOrder, [1])],
              effectivePredictor = PredNone,
              chunks = List.map encRegion chunkRegions,
              tiled = tiled, rowsPerStrip = rps, tileWidth = tw, tileHeight = th
            }
          end
      | CcittGroup3 =>
          let
            val () =
              if predictor <> PredNone then
                TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                              "CCITT compression requires PredNone predictor")
              else ()
            val gImg =
              if Image.layout img = Image.Gray8 then img
              else ImageConvert.convert {layout = Image.Gray8, colorSpace = Image.SGray} img
            val {bytes = srcVec, offset = sOff, pitch = sPitch} = Image.rawBytes gImg
            fun encRegion (x0, y0, cw, ch) =
              let
                val rb = (cw - 1) div 8 + 1
                val totalB = mulChecked (rb, ch, "CCITT region buffer overflow")
                val () =
                  if totalB > Word8Array.maxLen then
                    TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "CCITT region buffer exceeds array limit")
                  else ()
                val rawArr = Word8Array.array (totalB, 0w0)
                fun row dy =
                  if dy >= ch then ()
                  else if y0 + dy >= h then row (dy + 1)
                  else
                    let
                      val sRow = sOff + (y0 + dy) * sPitch
                      val dRow = dy * rb
                      fun colByte bi =
                        if bi >= rb then ()
                        else
                          let
                            fun buildBits (k, acc) =
                              if k >= 8 then acc
                              else
                                let
                                  val dx = bi * 8 + k
                                  val bit =
                                    if dx < cw andalso x0 + dx < w then
                                      if Word8.toInt (Word8Vector.sub (srcVec, sRow + x0 + dx)) < 128
                                      then 1 else 0
                                    else 0
                                in
                                  buildBits (k + 1, acc * 2 + bit)
                                end
                          in
                            Word8Array.update (rawArr, dRow + bi, Word8.fromInt (buildBits (0, 0)));
                            colByte (bi + 1)
                          end
                    in
                      colByte 0;
                      row (dy + 1)
                    end
                val () = row 0
              in
                wrapCompress (fn () =>
                  Ccitt.encode {
                    mode = Ccitt.Group3_1D,
                    columns = cw,
                    rows = SOME ch,
                    blackIs1 = true,
                    endOfLine = true,
                    encodedByteAlign = false,
                    endOfBlock = true,
                    lsbFirst = false,
                    maxOutput = NONE
                  } (Word8Array.vector rawArr))
              end
          in
            {
              photometric = 0, spp = 1, bps = 1, sampleFormat = 1,
              extraSamples = [], colorMapOpt = NONE, ycbcrTags = [],
              faxTags = [
                TiffIfd.makeShortTag (order, TiffIfd.tagFillOrder, [1]),
                TiffIfd.makeLongTag (order, TiffIfd.tagT4Options, [0])
              ],
              effectivePredictor = PredNone,
              chunks = List.map encRegion chunkRegions,
              tiled = tiled, rowsPerStrip = rps, tileWidth = tw, tileHeight = th
            }
          end
      | CcittGroup4 =>
          let
            val () =
              if predictor <> PredNone then
                TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                              "CCITT compression requires PredNone predictor")
              else ()
            val gImg =
              if Image.layout img = Image.Gray8 then img
              else ImageConvert.convert {layout = Image.Gray8, colorSpace = Image.SGray} img
            val {bytes = srcVec, offset = sOff, pitch = sPitch} = Image.rawBytes gImg
            fun encRegion (x0, y0, cw, ch) =
              let
                val rb = (cw - 1) div 8 + 1
                val totalB = mulChecked (rb, ch, "CCITT region buffer overflow")
                val () =
                  if totalB > Word8Array.maxLen then
                    TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "CCITT region buffer exceeds array limit")
                  else ()
                val rawArr = Word8Array.array (totalB, 0w0)
                fun row dy =
                  if dy >= ch then ()
                  else if y0 + dy >= h then row (dy + 1)
                  else
                    let
                      val sRow = sOff + (y0 + dy) * sPitch
                      val dRow = dy * rb
                      fun colByte bi =
                        if bi >= rb then ()
                        else
                          let
                            fun buildBits (k, acc) =
                              if k >= 8 then acc
                              else
                                let
                                  val dx = bi * 8 + k
                                  val bit =
                                    if dx < cw andalso x0 + dx < w then
                                      if Word8.toInt (Word8Vector.sub (srcVec, sRow + x0 + dx)) < 128
                                      then 1 else 0
                                    else 0
                                in
                                  buildBits (k + 1, acc * 2 + bit)
                                end
                          in
                            Word8Array.update (rawArr, dRow + bi, Word8.fromInt (buildBits (0, 0)));
                            colByte (bi + 1)
                          end
                    in
                      colByte 0;
                      row (dy + 1)
                    end
                val () = row 0
              in
                wrapCompress (fn () =>
                  Ccitt.encode {
                    mode = Ccitt.Group4,
                    columns = cw,
                    rows = SOME ch,
                    blackIs1 = true,
                    endOfLine = false,
                    encodedByteAlign = false,
                    endOfBlock = true,
                    lsbFirst = false,
                    maxOutput = NONE
                  } (Word8Array.vector rawArr))
              end
          in
            {
              photometric = 0, spp = 1, bps = 1, sampleFormat = 1,
              extraSamples = [], colorMapOpt = NONE, ycbcrTags = [],
              faxTags = [
                TiffIfd.makeShortTag (order, TiffIfd.tagFillOrder, [1]),
                TiffIfd.makeLongTag (order, TiffIfd.tagT6Options, [0])
              ],
              effectivePredictor = PredNone,
              chunks = List.map encRegion chunkRegions,
              tiled = tiled, rowsPerStrip = rps, tileWidth = tw, tileHeight = th
            }
          end
      | Jpeg =>
          let
            val () =
              if predictor <> PredNone then
                TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                              "JPEG-in-TIFF compression requires PredNone predictor")
              else if jpegQuality < 1 orelse jpegQuality > 100 then
                TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "jpegQuality must be in 1..100")
              else ()
            val (prepImg, photo, spp, sub, ycbcrTags) =
              case Image.layout img of
                Image.Gray8 => (img, 1, 1, Jpeg.Grayscale, [])
              | Image.Gray16 =>
                  (ImageConvert.convert {layout = Image.Gray8, colorSpace = Image.SGray} img,
                   1, 1, Jpeg.Grayscale, [])
              | Image.GrayAlpha8 =>
                  (ImageConvert.convert {layout = Image.Gray8, colorSpace = Image.SGray} img,
                   1, 1, Jpeg.Grayscale, [])
              | Image.GrayAlpha16 =>
                  (ImageConvert.convert {layout = Image.Gray8, colorSpace = Image.SGray} img,
                   1, 1, Jpeg.Grayscale, [])
              | Image.Cmyk8 => (img, 5, 4, Jpeg.Sub444, [])
              | Image.Cmyk16 =>
                  (ImageConvert.convert {layout = Image.Cmyk8, colorSpace = Image.DeviceCmyk} img,
                   5, 4, Jpeg.Sub444, [])
              | _ =>
                  let
                    val rgbImg =
                      if Image.layout img = Image.Rgb8 then img
                      else ImageConvert.convert {layout = Image.Rgb8, colorSpace = Image.SRgb} img
                  in
                    (rgbImg, 6, 3, Jpeg.Sub444, [
                      TiffIfd.makeShortTag (order, TiffIfd.tagYCbCrSubSampling, [1, 1]),
                      TiffIfd.makeShortTag (order, TiffIfd.tagYCbCrPositioning, [1])
                    ])
                  end
            val jOpts : Jpeg.encode_options = {
              quality = jpegQuality,
              subsampling = sub,
              progressive = false,
              optimizeHuffman = true,
              restartInterval = 0,
              dct = Jpeg.FastIntLlm,
              customQuantTables = NONE,
              metadata = Jpeg.defaultMetadata
            }
            fun encRegion (x0, y0, cw, ch) =
              let val subImg = extractTileSubImage (prepImg, x0, y0, cw, ch)
              in
                Jpeg.encodeWith jOpts subImg
                handle Jpeg.JpegError {message, ...} =>
                  TiffIfd.fail (TiffIfd.EDecompressionFailed, NONE, "JPEG encode: " ^ message)
              end
          in
            {
              photometric = photo, spp = spp, bps = 8, sampleFormat = 1,
              extraSamples = [], colorMapOpt = NONE, ycbcrTags = ycbcrTags,
              faxTags = [], effectivePredictor = PredNone,
              chunks = List.map encRegion chunkRegions,
              tiled = tiled, rowsPerStrip = rps, tileWidth = tw, tileHeight = th
            }
          end
      | _ =>
          (* Uncompressed, PackBits, Lzw, Deflate *)
          let
            val origLay = Image.layout img
            val origCs = Image.colorSpace img
            val origAm = Image.alphaMode img

            val (workImg, photo, spp, bps, sf, extraSamps, cmOpt, floatChanMap) =
              case origLay of
                Image.Gray8 => (img, 1, 1, 8, 1, [], NONE, [])
              | Image.GrayAlpha8 => (img, 1, 2, 8, 1, [alphaModeToExtraSample origAm], NONE, [])
              | Image.Rgb8 => (img, 2, 3, 8, 1, [], NONE, [])
              | Image.Rgba8 => (img, 2, 4, 8, 1, [alphaModeToExtraSample origAm], NONE, [])
              | Image.Bgra8 =>
                  let
                    val rgba = ImageConvert.convert {layout = Image.Rgba8, colorSpace = origCs} img
                  in
                    (rgba, 2, 4, 8, 1, [alphaModeToExtraSample origAm], NONE, [])
                  end
              | Image.Cmyk8 => (img, 5, 4, 8, 1, [], NONE, [])
              | Image.Indexed8 pal =>
                  if isAllOpaquePalette pal then
                    (img, 3, 1, 8, 1, [], SOME (buildColorMapTag (order, pal)), [])
                  else
                    let
                      val rgba = ImageConvert.convert {layout = Image.Rgba8, colorSpace = Image.SRgb} img
                    in
                      (rgba, 2, 4, 8, 1, [alphaModeToExtraSample (Image.alphaMode rgba)], NONE, [])
                    end
              | Image.Gray16 => (img, 1, 1, 16, 1, [], NONE, [])
              | Image.GrayAlpha16 => (img, 1, 2, 16, 1, [alphaModeToExtraSample origAm], NONE, [])
              | Image.Rgb16 => (img, 2, 3, 16, 1, [], NONE, [])
              | Image.Rgba16 => (img, 2, 4, 16, 1, [alphaModeToExtraSample origAm], NONE, [])
              | Image.Cmyk16 => (img, 5, 4, 16, 1, [], NONE, [])
              | Image.Float32x4 =>
                  let
                    val isGray =
                      case origCs of
                        Image.SGray => true
                      | Image.LinearGray => true
                      | Image.GrayGamma _ => true
                      | Image.IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Gray
                      | _ => false
                    val isCmyk =
                      case origCs of
                        Image.DeviceCmyk => true
                      | Image.IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Cmyk
                      | _ => false
                    val isLab = (case origCs of Image.CieLabD50 => true | _ => false)
                    val hasA = (origAm <> Image.Opaque)
                  in
                    if isGray then
                      if hasA then (img, 1, 2, 32, 3, [alphaModeToExtraSample origAm], NONE, [0, 3])
                      else (img, 1, 1, 32, 3, [], NONE, [0])
                    else if isCmyk then
                      (img, 5, 4, 32, 3, [], NONE, [0, 1, 2, 3])
                    else if isLab then
                      if hasA then (img, 8, 4, 32, 3, [alphaModeToExtraSample origAm], NONE, [0, 1, 2, 3])
                      else (img, 8, 3, 32, 3, [], NONE, [0, 1, 2])
                    else
                      if hasA then (img, 2, 4, 32, 3, [alphaModeToExtraSample origAm], NONE, [0, 1, 2, 3])
                      else (img, 2, 3, 32, 3, [], NONE, [0, 1, 2])
                  end
              | Image.Float64x4 =>
                  let
                    val isGray =
                      case origCs of
                        Image.SGray => true
                      | Image.LinearGray => true
                      | Image.GrayGamma _ => true
                      | Image.IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Gray
                      | _ => false
                    val isCmyk =
                      case origCs of
                        Image.DeviceCmyk => true
                      | Image.IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Cmyk
                      | _ => false
                    val isLab = (case origCs of Image.CieLabD50 => true | _ => false)
                    val hasA = (origAm <> Image.Opaque)
                  in
                    if isGray then
                      if hasA then (img, 1, 2, 64, 3, [alphaModeToExtraSample origAm], NONE, [0, 3])
                      else (img, 1, 1, 64, 3, [], NONE, [0])
                    else if isCmyk then
                      (img, 5, 4, 64, 3, [], NONE, [0, 1, 2, 3])
                    else if isLab then
                      if hasA then (img, 8, 4, 64, 3, [alphaModeToExtraSample origAm], NONE, [0, 1, 2, 3])
                      else (img, 8, 3, 64, 3, [], NONE, [0, 1, 2])
                    else
                      if hasA then (img, 2, 4, 64, 3, [alphaModeToExtraSample origAm], NONE, [0, 1, 2, 3])
                      else (img, 2, 3, 64, 3, [], NONE, [0, 1, 2])
                  end

            val () =
              case predictor of
                PredNone => ()
              | PredHorizontal =>
                  if sf = 3 then
                    TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                                  "PredHorizontal is only valid for integer pixel layouts")
                  else ()
              | PredFloatingPoint =>
                  if sf <> 3 then
                    TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                                  "PredFloatingPoint requires Float32x4 or Float64x4 layout")
                  else ()

            val packOrder =
              case predictor of
                PredFloatingPoint => TiffIfd.BigEndian
              | PredHorizontal => if bps >= 16 then TiffIfd.BigEndian else order
              | PredNone => order

            val {bytes = srcVec, offset = sOff, pitch = sPitch} = Image.rawBytes workImg
            val srcBpp = Image.bytesPerPixel (Image.layout workImg)
            val chanMapVec = Vector.fromList floatChanMap

            fun packRegion (x0, y0, cw, ch) : Word8Vector.vector =
              let
                val elemBytes = bps div 8
                val pixBytes = mulChecked (spp, elemBytes, "pixel byte width overflow")
                val dstRowBytes = mulChecked (cw, pixBytes, "region row byte width overflow")
                val totalBytes = mulChecked (dstRowBytes, ch, "region byte size overflow")
                val () =
                  if totalBytes > Word8Array.maxLen then
                    TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "region buffer exceeds array limit")
                  else ()
                val arr = Word8Array.array (totalBytes, 0w0)
                val copyW = Int.min (cw, w - x0)
                val copyH = Int.min (ch, h - y0)
                fun row dy =
                  if dy >= copyH then ()
                  else
                    let
                      val sRow = sOff + (y0 + dy) * sPitch + x0 * srcBpp
                      val dRow = dy * dstRowBytes
                    in
                      if bps = 8 then
                        let
                          val sl = Word8VectorSlice.slice (srcVec, sRow, SOME (copyW * spp))
                        in
                          Word8ArraySlice.copyVec {src = sl, dst = arr, di = dRow}
                        end
                      else if bps = 16 then
                        if packOrder = TiffIfd.LittleEndian then
                          let
                            val sl = Word8VectorSlice.slice (srcVec, sRow, SOME (copyW * pixBytes))
                          in
                            Word8ArraySlice.copyVec {src = sl, dst = arr, di = dRow}
                          end
                        else
                          let
                            val totalSamps = copyW * spp
                            fun go i =
                              if i >= totalSamps then ()
                              else
                                (Word8Array.update (arr, dRow + i * 2, Word8Vector.sub (srcVec, sRow + i * 2 + 1));
                                 Word8Array.update (arr, dRow + i * 2 + 1, Word8Vector.sub (srcVec, sRow + i * 2));
                                 go (i + 1))
                          in go 0 end
                      else
                        (* Float 32 or 64 *)
                        let
                          fun col dx =
                            if dx >= copyW then ()
                            else
                              let
                                val sPix = sRow + dx * srcBpp
                                val dPix = dRow + dx * pixBytes
                                fun chLoop k =
                                  if k >= spp then ()
                                  else
                                    let val srcChan = Vector.sub (chanMapVec, k)
                                    in
                                      copyFloatElem (TiffIfd.LittleEndian, packOrder,
                                                     srcVec, sPix + srcChan * elemBytes,
                                                     arr, dPix + k * elemBytes, elemBytes);
                                      chLoop (k + 1)
                                    end
                              in
                                chLoop 0;
                                col (dx + 1)
                              end
                        in col 0 end;
                      row (dy + 1)
                    end
              in
                row 0;
                Word8Array.vector arr
              end

            fun applyPredAndCompress (x0, y0, cw, ch) : Word8Vector.vector =
              let
                val raw = packRegion (x0, y0, cw, ch)
                val pred =
                  case predictor of
                    PredNone => raw
                  | PredHorizontal =>
                      let
                        val p = wrapCompress (fn () =>
                          Predictor.apply {
                            kind = Predictor.TiffHorizontal,
                            columns = cw,
                            colors = spp,
                            bitsPerComponent = bps
                          } raw)
                      in
                        if order = TiffIfd.LittleEndian andalso bps = 16 then swap16 p
                        else if order = TiffIfd.LittleEndian andalso bps = 32 then swap32 p
                        else p
                      end
                  | PredFloatingPoint =>
                      wrapCompress (fn () =>
                        Predictor.apply {
                          kind = Predictor.TiffFloat,
                          columns = cw,
                          colors = spp,
                          bitsPerComponent = bps
                        } raw)
              in
                case compression of
                  Uncompressed => pred
                | PackBits => PackBits.compress pred
                | Lzw => Lzw.compress {earlyChange = true} pred
                | Deflate => Zlib.compress Deflate.Default pred
                | _ => pred
              end
          in
            {
              photometric = photo, spp = spp, bps = bps, sampleFormat = sf,
              extraSamples = extraSamps, colorMapOpt = cmOpt, ycbcrTags = [],
              faxTags = [], effectivePredictor = predictor,
              chunks = List.map applyPredAndCompress chunkRegions,
              tiled = tiled, rowsPerStrip = rps, tileWidth = tw, tileHeight = th
            }
          end
    end

  fun requireUInt (order : TiffIfd.byte_order, tags : TiffIfd.raw_tag list, tagId : int, name : string) : int =
    case TiffIfd.findTag (tags, tagId) of
      NONE => TiffIfd.fail (TiffIfd.EMissingRequiredTag, NONE,
                            "missing required TIFF tag " ^ name ^ " (" ^ Int.toString tagId ^ ")")
    | SOME rt =>
        (case TiffIfd.readUIntOne (order, rt, TiffIfd.maxIntVal) of
           SOME v => v
         | NONE => TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                                 "empty TIFF tag " ^ name ^ " (" ^ Int.toString tagId ^ ")"))

  fun optUInt (order : TiffIfd.byte_order, tags : TiffIfd.raw_tag list, tagId : int, default : int) : int =
    case TiffIfd.findTag (tags, tagId) of
      NONE => default
    | SOME rt =>
        (case TiffIfd.readUIntOne (order, rt, TiffIfd.maxIntVal) of
           SOME v => v
         | NONE => default)

  fun inspectPageInfo (order : TiffIfd.byte_order, tags : TiffIfd.raw_tag list) : page_info =
    let
      val w = requireUInt (order, tags, TiffIfd.tagImageWidth, "ImageWidth")
      val h = requireUInt (order, tags, TiffIfd.tagImageLength, "ImageLength")
      val () =
        if w <= 0 orelse h <= 0 then
          TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "ImageWidth and ImageLength must be positive")
        else ()
      val photo = requireUInt (order, tags, TiffIfd.tagPhotometric, "PhotometricInterpretation")
      val spp = optUInt (order, tags, TiffIfd.tagSamplesPerPixel, 1)
      val () =
        if spp <= 0 then
          TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "SamplesPerPixel must be positive")
        else if spp > maxSamplesPerPixel then
          TiffIfd.fail (TiffIfd.ELimitExceeded, NONE,
                        "SamplesPerPixel " ^ Int.toString spp ^ " exceeds limit ("
                        ^ Int.toString maxSamplesPerPixel ^ ")")
        else ()
      val bpsList0 =
        case TiffIfd.findTag (tags, TiffIfd.tagBitsPerSample) of
          NONE => List.tabulate (spp, fn _ => 1)
        | SOME rt => TiffIfd.readUIntList (order, rt, 65535)
      val bpsList =
        case bpsList0 of
          [] => TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "empty BitsPerSample tag")
        | [single] => List.tabulate (spp, fn _ => single)
        | xs =>
            if List.length xs < spp then
              TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                            "BitsPerSample count smaller than SamplesPerPixel")
            else List.take (xs, spp)
      val sfList =
        case TiffIfd.findTag (tags, TiffIfd.tagSampleFormat) of
          NONE => [1]
        | SOME rt => TiffIfd.readUIntList (order, rt, 65535)
      val sf =
        case sfList of
          [] => 1
        | s0 :: rest =>
            if List.exists (fn s => s <> s0) rest then
              TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                            "mixed SampleFormat values across samples are unsupported")
            else s0
      val compCode = optUInt (order, tags, TiffIfd.tagCompression, 1)
      val comp = compressionFromCode compCode
      val planarCode = optUInt (order, tags, TiffIfd.tagPlanarConfig, 1)
      val planar =
        case planarCode of
          1 => false
        | 2 => true
        | _ => TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                             "invalid PlanarConfiguration " ^ Int.toString planarCode)
      val tiled =
        Option.isSome (TiffIfd.findTag (tags, TiffIfd.tagTileWidth))
        orelse Option.isSome (TiffIfd.findTag (tags, TiffIfd.tagTileLength))
      val orientation =
        case TiffIfd.findTag (tags, TiffIfd.tagOrientation) of
          NONE => NONE
        | SOME rt =>
            (case TiffIfd.readUIntOne (order, rt, 65535) of
               SOME n => if n >= 1 andalso n <= 8 then SOME n else NONE
             | NONE => NONE)
    in
      {
        width = w,
        height = h,
        samplesPerPixel = spp,
        bitsPerSample = Vector.fromList bpsList,
        sampleFormat = sf,
        photometric = photo,
        compression = comp,
        planar = planar,
        tiled = tiled,
        orientation = orientation
      }
    end
end
