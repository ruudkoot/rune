(* Constant-memory strip-streaming TIFF 6.0 and BigTIFF reader and writer. *)

(* Implements: TIFF_STREAM *)
structure TiffStream :> TIFF_STREAM =
struct
  datatype band_data = datatype Tiff.band_data
  type raw_bands = Tiff.raw_bands

  fun toSampleBand (bd : band_data) : TiffSample.band_data =
    case bd of
      BandU8 v => TiffSample.BandU8 v
    | BandS8 v => TiffSample.BandS8 v
    | BandU16 v => TiffSample.BandU16 v
    | BandS16 v => TiffSample.BandS16 v
    | BandU32 v => TiffSample.BandU32 v
    | BandS32 v => TiffSample.BandS32 v
    | BandF32 v => TiffSample.BandF32 v
    | BandF64 v => TiffSample.BandF64 v

  fun fromSampleBand (bd : TiffSample.band_data) : band_data =
    case bd of
      TiffSample.BandU8 v => BandU8 v
    | TiffSample.BandS8 v => BandS8 v
    | TiffSample.BandU16 v => BandU16 v
    | TiffSample.BandS16 v => BandS16 v
    | TiffSample.BandU32 v => BandU32 v
    | TiffSample.BandS32 v => BandS32 v
    | TiffSample.BandF32 v => BandF32 v
    | TiffSample.BandF64 v => BandF64 v

  fun mapErr (k : TiffIfd.err_kind) : Tiff.error_code =
    case k of
      TiffIfd.EInvalidHeader => Tiff.InvalidHeader
    | TiffIfd.EInvalidIfd => Tiff.InvalidIfd
    | TiffIfd.ECyclicIfd => Tiff.CyclicIfd
    | TiffIfd.EMissingRequiredTag => Tiff.MissingRequiredTag
    | TiffIfd.EUnsupportedCompression => Tiff.UnsupportedCompression
    | TiffIfd.EUnsupportedLegacyJpeg6 => Tiff.UnsupportedLegacyJpeg6
    | TiffIfd.EUnsupportedPhotometric => Tiff.UnsupportedPhotometric
    | TiffIfd.EUnsupportedBitDepth => Tiff.UnsupportedBitDepth
    | TiffIfd.EDecompressionFailed => Tiff.DecompressionFailed
    | TiffIfd.ELimitExceeded => Tiff.LimitExceeded
    | TiffIfd.ETruncatedData => Tiff.TruncatedData

  fun wrap (f : unit -> 'a) : 'a =
    f ()
    handle TiffIfd.InternalError (k, off, msg) =>
             raise Tiff.TiffError {code = mapErr k, offset = off, message = msg}
         | Image.ImageError {message, ...} =>
             raise Tiff.TiffError {code = Tiff.InvalidIfd, offset = NONE, message = message}

  fun toTiffCompression (c : TiffSample.compression) : Tiff.compression =
    case c of
      TiffSample.Uncompressed => Tiff.Uncompressed
    | TiffSample.Ccitt1D => Tiff.Ccitt1D
    | TiffSample.CcittGroup3 => Tiff.CcittGroup3
    | TiffSample.CcittGroup4 => Tiff.CcittGroup4
    | TiffSample.Lzw => Tiff.Lzw
    | TiffSample.Jpeg => Tiff.Jpeg
    | TiffSample.Deflate => Tiff.Deflate
    | TiffSample.PackBits => Tiff.PackBits

  fun toSampleCompression (c : Tiff.compression) : TiffSample.compression =
    case c of
      Tiff.Uncompressed => TiffSample.Uncompressed
    | Tiff.Ccitt1D => TiffSample.Ccitt1D
    | Tiff.CcittGroup3 => TiffSample.CcittGroup3
    | Tiff.CcittGroup4 => TiffSample.CcittGroup4
    | Tiff.Lzw => TiffSample.Lzw
    | Tiff.Jpeg => TiffSample.Jpeg
    | Tiff.Deflate => TiffSample.Deflate
    | Tiff.PackBits => TiffSample.PackBits

  fun toTiffPredictor (p : TiffSample.predictor) : Tiff.predictor =
    case p of
      TiffSample.PredNone => Tiff.PredNone
    | TiffSample.PredHorizontal => Tiff.PredHorizontal
    | TiffSample.PredFloatingPoint => Tiff.PredFloatingPoint

  fun toSamplePredictor (p : Tiff.predictor) : TiffSample.predictor =
    case p of
      Tiff.PredNone => TiffSample.PredNone
    | Tiff.PredHorizontal => TiffSample.PredHorizontal
    | Tiff.PredFloatingPoint => TiffSample.PredFloatingPoint

  fun toTiffPageInfo (i : TiffSample.page_info) : Tiff.page_info = {
    width = #width i,
    height = #height i,
    samplesPerPixel = #samplesPerPixel i,
    bitsPerSample = #bitsPerSample i,
    sampleFormat = #sampleFormat i,
    photometric = #photometric i,
    compression = toTiffCompression (#compression i),
    planar = #planar i,
    tiled = #tiled i,
    orientation = #orientation i
  }

  datatype reader_impl =
      FallbackReader of {
        order : Tiff.byte_order,
        info : Tiff.page_info,
        exif : Exif.t option,
        icc : Icc.profile option,
        dpi : {x : real, y : real} option,
        img : Image.t,
        rps : int,
        numStrips : int,
        curStrip : int ref
      }
    | SeqReader of {
        src : ByteSource.source,
        closed : bool ref,
        order : Tiff.byte_order,
        info : Tiff.page_info,
        exif : Exif.t option,
        icc : Icc.profile option,
        dpi : {x : real, y : real} option,
        layout : Image.pixel_layout,
        colorSpace : Image.color_space,
        alpha : Image.alpha_mode,
        paletteOpt : Word8Vector.vector option,
        pred : Tiff.predictor,
        fillOrder : int,
        t4Options : int,
        t6Options : int,
        jpegTablesOpt : Word8Vector.vector option,
        rps : int,
        numStrips : int,
        offsVec : IntInf.int vector,
        cntsVec : int vector,
        maxMetadataBytes : int,
        curStrip : int ref
      }

  type reader = reader_impl

  fun openReader (lim : Tiff.limits) (path : string) : reader =
    wrap (fn () =>
      let
        val src = ByteSource.fromFile path
      in
        (let
           val {order, bigTiff, headerSize, fileSize, ifds, visited} =
             TiffIfd.parseAllIfdsFromSource (src, #maxPages lim, #maxMetadataBytes lim)
           val ifd = Vector.sub (ifds, 0)
           val tags = #tags ifd
           val info = TiffSample.inspectPageInfo (order, tags)
           val w = #width info
           val h = #height info
           val spp = #samplesPerPixel info
           val bpsVec = #bitsPerSample info
           val bpc = Vector.sub (bpsVec, 0)
           val sf = #sampleFormat info
           val photo = #photometric info
           val comp = #compression info
           val () =
             if #maxWidth lim <= 0 orelse w > #maxWidth lim then
               TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "TIFF width exceeds maxWidth")
             else if #maxHeight lim <= 0 orelse h > #maxHeight lim then
               TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "TIFF height exceeds maxHeight")
             else if #maxPixels lim <= 0 orelse w > #maxPixels lim div h then
               TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "TIFF pixels exceed maxPixels")
             else if Vector.exists (fn b => b <> bpc) bpsVec then
               TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                             "unequal BitsPerSample values across channels")
             else ()
           val iccOpt =
             case TiffIfd.findTag (tags, TiffIfd.tagIccProfile) of
               NONE => NONE
             | SOME rt => ((SOME (Icc.parse (#bytes rt))) handle Icc.IccError _ => NONE)
           val exifOpt = TiffIfd.parseExifFromSource {
             order = order, bigTiff = bigTiff, headerSize = headerSize,
             fileSize = fileSize, src = src, mainTags = tags,
             visited = visited,
             maxMetadataBytes = #maxMetadataBytes lim
           }
           val dpiOpt = TiffIfd.readDpi (order, tags)
         in
           if #tiled info orelse #planar info orelse photo = 6 then
             let
               val () = ByteSource.close src handle _ => ()
               val img0 = Tiff.decodeFileWithLimits lim path
               val rps = Int.min (64, h)
               val numStrips = (h - 1) div rps + 1
             in
               FallbackReader {
                 order = order,
                 info = toTiffPageInfo info,
                 exif = exifOpt,
                 icc = iccOpt,
                 dpi = dpiOpt,
                 img = img0,
                 rps = rps,
                 numStrips = numStrips,
                 curStrip = ref 0
               }
             end
           else
             let
               val predCode = TiffSample.optUInt (order, tags, TiffIfd.tagPredictor, 1)
               val pred = TiffSample.predictorFromCode predCode
               val fillOrder = TiffSample.optUInt (order, tags, TiffIfd.tagFillOrder, 1)
               val () =
                 if fillOrder <> 1 andalso fillOrder <> 2 then
                   TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "invalid FillOrder")
                 else ()
               val t4Options = TiffSample.optUInt (order, tags, TiffIfd.tagT4Options, 0)
               val t6Options = TiffSample.optUInt (order, tags, TiffIfd.tagT6Options, 0)
               val extraSamples =
                 case TiffIfd.findTag (tags, TiffIfd.tagExtraSamples) of
                   NONE => []
                 | SOME rt => TiffIfd.readUIntList (order, rt, 65535)
               val {layout, colorSpace, alpha, paletteOpt} = TiffSample.resolveDecodeTarget {
                 order = order, tags = tags, photometric = photo,
                 spp = spp, bpc = bpc, sampleFormat = sf,
                 extraSamples = extraSamples, iccOpt = iccOpt
               }
               val rawRps = TiffSample.optUInt (order, tags, TiffIfd.tagRowsPerStrip, h)
               val () =
                 if rawRps <= 0 then
                   TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "RowsPerStrip must be positive")
                 else ()
               val rps = Int.min (rawRps, h)
               val numStrips = (h - 1) div rps + 1
               val () =
                 if IntInf.> (
                      IntInf.* (IntInf.fromInt (Image.bytesPerPixel layout),
                                IntInf.* (IntInf.fromInt w, IntInf.fromInt rps)),
                      IntInf.fromInt Word8Array.maxLen) then
                   TiffIfd.fail (TiffIfd.ELimitExceeded, NONE,
                                 "TIFF strip buffer size exceeds maximum array length")
                 else ()
               fun reqTagList tagId name =
                 case TiffIfd.findTag (tags, tagId) of
                   NONE => TiffIfd.fail (TiffIfd.EMissingRequiredTag, NONE,
                                         "missing required TIFF tag " ^ name)
                 | SOME rt => rt
               val offsVec = Vector.fromList (
                 TiffIfd.readUIntInfList (order, reqTagList TiffIfd.tagStripOffsets "StripOffsets"))
               val cntsVec = Vector.fromList (
                 TiffIfd.readUIntList (order, reqTagList TiffIfd.tagStripByteCounts "StripByteCounts",
                                       TiffIfd.maxIntVal))
               val () =
                 if Vector.length offsVec < numStrips orelse Vector.length cntsVec < numStrips then
                   TiffIfd.fail (TiffIfd.ETruncatedData, NONE,
                                 "StripOffsets or StripByteCounts shorter than expected")
                 else ()
               fun checkBounds i =
                 if i >= numStrips then ()
                 else
                   let
                     val off = Vector.sub (offsVec, i)
                     val cnt = Vector.sub (cntsVec, i)
                   in
                     if cnt < 0 then
                       TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "negative strip byte count")
                     else if cnt > 0 then
                       if off < IntInf.fromInt headerSize then
                         TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "strip offset points inside header")
                       else if off > fileSize orelse IntInf.fromInt cnt > fileSize - off then
                         TiffIfd.fail (TiffIfd.ETruncatedData, NONE, "strip data extends beyond EOF")
                       else checkBounds (i + 1)
                     else checkBounds (i + 1)
                   end
               val () = checkBounds 0
               val jpegTablesOpt = Option.map #bytes (TiffIfd.findTag (tags, TiffIfd.tagJpegTables))
             in
               SeqReader {
                 src = src,
                 closed = ref false,
                 order = order,
                 info = toTiffPageInfo info,
                 exif = exifOpt,
                 icc = iccOpt,
                 dpi = dpiOpt,
                 layout = layout,
                 colorSpace = colorSpace,
                 alpha = alpha,
                 paletteOpt = paletteOpt,
                 pred = toTiffPredictor pred,
                 fillOrder = fillOrder,
                 t4Options = t4Options,
                 t6Options = t6Options,
                 jpegTablesOpt = jpegTablesOpt,
                 rps = rps,
                 numStrips = numStrips,
                 offsVec = offsVec,
                 cntsVec = cntsVec,
                 maxMetadataBytes = #maxMetadataBytes lim,
                 curStrip = ref 0
               }
             end
         end)
        handle e => (ByteSource.close src handle _ => (); raise e)
      end)

  fun readerInfo (r : reader) : Tiff.page_info =
    case r of
      FallbackReader s => #info s
    | SeqReader s => #info s

  fun readerHeader (r : reader) : Tiff.page_info = readerInfo r

  fun readerByteOrder (r : reader) : Tiff.byte_order =
    case r of
      FallbackReader s => #order s
    | SeqReader s => #order s

  fun readerExif (r : reader) : Exif.t option =
    case r of
      FallbackReader s => #exif s
    | SeqReader s => #exif s

  fun readerIcc (r : reader) : Icc.profile option =
    case r of
      FallbackReader s => #icc s
    | SeqReader s => #icc s

  fun readerDpi (r : reader) : {x : real, y : real} option =
    case r of
      FallbackReader s => #dpi s
    | SeqReader s => #dpi s

  fun stripsRemaining (r : reader) : int =
    case r of
      FallbackReader s => #numStrips s - !(#curStrip s)
    | SeqReader s => #numStrips s - !(#curStrip s)

  fun closeReader (r : reader) : unit =
    case r of
      FallbackReader _ => ()
    | SeqReader s =>
        if !(#closed s) then ()
        else (#closed s := true; ByteSource.close (#src s) handle _ => ())

  fun readStrip (r : reader) : Image.t option =
    wrap (fn () =>
      case r of
        FallbackReader s =>
          let
            val idx = !(#curStrip s)
          in
            if idx >= #numStrips s then NONE
            else
              let
                val y0 = idx * #rps s
                val h = #height (#info s)
                val ch = Int.min (#rps s, h - y0)
                val w = #width (#info s)
                val strip = Image.crop (#img s, {x = 0, y = y0, width = w, height = ch})
              in
                #curStrip s := idx + 1;
                SOME strip
              end
          end
      | SeqReader s =>
          let
            val idx = !(#curStrip s)
          in
            if idx >= #numStrips s then NONE
            else if !(#closed s) then
              TiffIfd.fail (TiffIfd.ETruncatedData, NONE, "TiffStream reader is closed")
            else
              let
                val info = #info s
                val w = #width info
                val h = #height info
                val y0 = idx * #rps s
                val ch = Int.min (#rps s, h - y0)
                val off = Vector.sub (#offsVec s, idx)
                val cnt = Vector.sub (#cntsVec s, idx)
                val rawChunk =
                  if cnt = 0 then Word8Vector.fromList []
                  else
                    ByteSource.readExact (#src s, off, cnt)
                    handle IO.Io _ =>
                      TiffIfd.fail (TiffIfd.ETruncatedData, NONE, "truncated TIFF strip")
                val buf = Image.Buffer.create {
                  width = w, height = ch,
                  layout = #layout s,
                  colorSpace = #colorSpace s,
                  alpha = #alpha s
                }
                val () =
                  case #layout s of
                    Image.Float32x4 => TiffSample.initFloatBufferAlpha (buf, false)
                  | Image.Float64x4 => TiffSample.initFloatBufferAlpha (buf, true)
                  | _ => ()
                val () =
                  if cnt = 0 andalso off = 0 then ()
                  else
                    case #compression info of
                      Tiff.Jpeg =>
                        let
                          val bpc = Vector.sub (#bitsPerSample info, 0)
                          val () =
                            if bpc <> 8 orelse #sampleFormat info <> 1 then
                              TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                                            "JPEG-in-TIFF requires 8-bit unsigned samples")
                            else ()
                          val jImg = TiffSample.decodeJpegChunk {
                            tablesOpt = #jpegTablesOpt s,
                            rawChunk = rawChunk,
                            photometric = #photometric info,
                            planar = false,
                            chunkW = w,
                            chunkH = ch,
                            maxMetaBytes = #maxMetadataBytes s
                          }
                        in
                          TiffSample.blitJpegChunk {
                            buf = buf, dstLayout = #layout s,
                            photometric = #photometric info,
                            planar = false, planeIdx = 0, jImg = jImg,
                            x0 = 0, y0 = 0, copyW = w, copyH = ch
                          }
                        end
                    | _ =>
                        let
                          val spp = #samplesPerPixel info
                          val bpc = Vector.sub (#bitsPerSample info, 0)
                          val rb = TiffSample.rowBytesChecked (w, spp, bpc)
                          val expBytes = TiffSample.mulChecked (rb, ch, "strip size overflow")
                          val (raw, sampleOrder) = TiffSample.decompressChunk {
                            compression = toSampleCompression (#compression info),
                            order = #order s,
                            predictor = toSamplePredictor (#pred s),
                            bpc = bpc, chunkW = w, chunkH = ch, chunkColors = spp,
                            fillOrder = #fillOrder s,
                            t4Options = #t4Options s, t6Options = #t6Options s,
                            expectedBytes = expBytes, rawChunk = rawChunk
                          }
                        in
                          TiffSample.unpackGenericChunk {
                            buf = buf, layout = #layout s,
                            paletteOpt = #paletteOpt s,
                            photometric = #photometric info,
                            spp = spp, bpc = bpc, sampleFormat = #sampleFormat info,
                            planar = false, planeIdx = 0, sampleOrder = sampleOrder,
                            raw = raw, x0 = 0, y0 = 0, chunkW = w, copyW = w, copyH = ch
                          }
                        end
              in
                #curStrip s := idx + 1;
                SOME (Image.Buffer.snapshot buf)
              end
          end)

  fun foldStrips (lim : Tiff.limits) (path : string)
      (f : Image.t * 'a -> 'a) (init : 'a) : 'a =
    let
      val r = openReader lim path
      fun loop acc =
        case readStrip r of
          NONE => acc
        | SOME strip => loop (f (strip, acc))
      val res = loop init handle e => (closeReader r; raise e)
      val () = closeReader r
    in
      res
    end

  type writer = {
    sink : ByteSink.sink,
    closed : bool ref,
    width : int,
    height : int,
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    alpha : Image.alpha_mode,
    options : Tiff.encode_options,
    rps : int,
    filePos : IntInf.int ref,
    offsRev : IntInf.int list ref,
    cntsRev : int list ref,
    metaShape : {
      photometric : int,
      spp : int,
      bps : int,
      sampleFormat : int,
      extraSamples : int list,
      colorMapOpt : TiffIfd.raw_tag option,
      ycbcrTags : TiffIfd.raw_tag list,
      faxTags : TiffIfd.raw_tag list,
      effectivePredictor : Tiff.predictor
    } option ref,
    rowQueue : Word8Vector.vector list ref,
    queuedRows : int ref,
    rowsWritten : int ref
  }

  fun openWriter {
    path : string,
    width : int,
    height : int,
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    alpha : Image.alpha_mode,
    options : Tiff.encode_options
  } : writer =
    wrap (fn () =>
      let
        val () =
          if width <= 0 orelse height <= 0 then
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "TIFF width and height must be positive")
          else ()
        val rps =
          case #storage options of
            Tiff.Strips n =>
              if n <= 0 then
                TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "RowsPerStrip must be positive")
              else Int.min (n, height)
          | Tiff.Tiles _ =>
              TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                            "TiffStream.openWriter supports Strips storage only")
        val () =
          case #orientation options of
            NONE => ()
          | SOME n =>
              if n < 1 orelse n > 8 then
                TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "TIFF orientation must be in 1..8")
              else ()
        val order = #byteOrder options
        val bigTiff = #bigTiff options
        val hdrSize = if bigTiff then 16 else 8
        val hdr = Word8Array.array (hdrSize, 0w0)
        val () =
          case order of
            Tiff.LittleEndian => (Word8Array.update (hdr, 0, 0wx49); Word8Array.update (hdr, 1, 0wx49))
          | Tiff.BigEndian => (Word8Array.update (hdr, 0, 0wx4D); Word8Array.update (hdr, 1, 0wx4D))
        val () =
          if bigTiff then
            (TiffIfd.writeU16 (order, hdr, 2, 43);
             TiffIfd.writeU16 (order, hdr, 4, 8);
             TiffIfd.writeU16 (order, hdr, 6, 0))
          else
            TiffIfd.writeU16 (order, hdr, 2, 42)
        val sink = ByteSink.toFile path
        val () =
          ByteSink.writeBytes (sink, Word8Array.vector hdr)
          handle e => (ByteSink.close sink handle _ => (); raise e)
      in
        {
          sink = sink,
          closed = ref false,
          width = width,
          height = height,
          layout = layout,
          colorSpace = colorSpace,
          alpha = alpha,
          options = options,
          rps = rps,
          filePos = ref (IntInf.fromInt hdrSize),
          offsRev = ref [],
          cntsRev = ref [],
          metaShape = ref NONE,
          rowQueue = ref [],
          queuedRows = ref 0,
          rowsWritten = ref 0
        }
      end)

  fun writeEncodedStrip (w : writer, stripH : int, stripBytes : Word8Vector.vector) : unit =
    let
      val stripImg = Image.fromBytes {
        width = #width w,
        height = stripH,
        layout = #layout w,
        colorSpace = #colorSpace w,
        alpha = #alpha w,
        bytes = stripBytes
      }
      val opts = #options w
      val enc = TiffSample.encodePageChunks {
        img = stripImg,
        order = #byteOrder opts,
        compression = toSampleCompression (#compression opts),
        predictor = toSamplePredictor (#predictor opts),
        storage = TiffSample.Strips stripH,
        jpegQuality = #jpegQuality opts
      }
      val () =
        case !(#metaShape w) of
          SOME _ => ()
        | NONE =>
            #metaShape w := SOME {
              photometric = #photometric enc,
              spp = #spp enc,
              bps = #bps enc,
              sampleFormat = #sampleFormat enc,
              extraSamples = #extraSamples enc,
              colorMapOpt = #colorMapOpt enc,
              ycbcrTags = #ycbcrTags enc,
              faxTags = #faxTags enc,
              effectivePredictor = toTiffPredictor (#effectivePredictor enc)
            }
      val chunk =
        case #chunks enc of
          [c] => c
        | cs => Word8Vector.concat cs
      val pos0 = !(#filePos w)
      val padBytes = IntInf.toInt (IntInf.mod (pos0, 2))
      val () =
        if padBytes = 1 then
          (ByteSink.writeBytes (#sink w, Word8Vector.fromList [0w0]);
           #filePos w := pos0 + 1)
        else ()
      val stripOff = !(#filePos w)
      val cnt = Word8Vector.length chunk
      val () =
        if not (#bigTiff opts) andalso stripOff + IntInf.fromInt cnt >= TiffIfd.two32Inf then
          TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "Classic TIFF exceeds 4 GiB offset limit")
        else ()
    in
      ByteSink.writeBytes (#sink w, chunk);
      #filePos w := stripOff + IntInf.fromInt cnt;
      #offsRev w := stripOff :: !(#offsRev w);
      #cntsRev w := cnt :: !(#cntsRev w)
    end

  fun drainStrip (w : writer) : unit =
    let
      val target = #rps w
      val combined = Word8Vector.concat (List.rev (!(#rowQueue w)))
      val rowBytes = TiffSample.mulChecked (#width w, Image.bytesPerPixel (#layout w), "strip row byte overflow")
      val stripBytes = TiffSample.mulChecked (target, rowBytes, "strip buffer byte overflow")
      val headVec = Word8VectorSlice.vector (Word8VectorSlice.slice (combined, 0, SOME stripBytes))
      val remLen = Word8Vector.length combined - stripBytes
      val () = writeEncodedStrip (w, target, headVec)
    in
      if remLen > 0 then (
        #rowQueue w := [Word8VectorSlice.vector (Word8VectorSlice.slice (combined, stripBytes, SOME remLen))];
        #queuedRows w := !(#queuedRows w) - target
      ) else (
        #rowQueue w := [];
        #queuedRows w := 0
      )
    end

  fun writeStrip (w : writer, strip : Image.t) : unit =
    wrap (fn () =>
      let
        val () =
          if !(#closed w) then
            TiffIfd.fail (TiffIfd.ETruncatedData, NONE, "TiffStream writer is closed")
          else ()
        val sw = Image.width strip
        val sh = Image.height strip
        val () =
          if sw <> #width w then
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                          "strip width " ^ Int.toString sw ^ " does not match TIFF width "
                          ^ Int.toString (#width w))
          else if !(#rowsWritten w) + sh > #height w then
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                          "strip exceeds declared TIFF height " ^ Int.toString (#height w))
          else ()
        val strip' =
          if Image.layout strip = #layout w andalso Image.alphaMode strip = #alpha w
          then strip
          else
            ImageConvert.convertWith {
              layout = #layout w,
              colorSpace = #colorSpace w,
              alpha = #alpha w,
              intent = Icc.RelativeColorimetric,
              dither = ImageConvert.RoundNearest
            } strip
        val () = #rowQueue w := Image.toCompactBytes strip' :: !(#rowQueue w)
        val () = #queuedRows w := !(#queuedRows w) + sh
        val () = #rowsWritten w := !(#rowsWritten w) + sh
        fun loop () =
          if !(#queuedRows w) >= #rps w then (drainStrip w; loop ())
          else ()
      in
        loop ()
      end)

  fun rowsWritten (w : writer) : int = !(#rowsWritten w)

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else
      (#closed w := true;
       (wrap (fn () =>
          let
            val () =
              if !(#rowsWritten w) <> #height w then
                TiffIfd.fail (TiffIfd.ETruncatedData, NONE,
                              "TiffStream writer closed after " ^ Int.toString (!(#rowsWritten w))
                              ^ " of " ^ Int.toString (#height w) ^ " rows")
              else ()
            val () =
              if !(#queuedRows w) > 0 then
                writeEncodedStrip (w, !(#queuedRows w), Word8Vector.concat (List.rev (!(#rowQueue w))))
              else ()
            val shape = Option.valOf (!(#metaShape w))
            val opts = #options w
            val order = #byteOrder opts
            val bigTiff = #bigTiff opts
            val offs = List.rev (!(#offsRev w))
            val cnts = List.rev (!(#cntsRev w))
            val pos0 = !(#filePos w)
            val () =
              if IntInf.mod (pos0, 2) = 1 then
                (ByteSink.writeBytes (#sink w, Word8Vector.fromList [0w0]);
                 #filePos w := pos0 + 1)
              else ()
            val mainOff = !(#filePos w)
            val autoIccOpt =
              case #icc opts of
                SOME p => SOME p
              | NONE =>
                  (case #colorSpace w of
                     Image.IccProfile {profile, ...} => SOME profile
                   | Image.DisplayP3 => SOME (Icc.displayP3Profile ())
                   | Image.AdobeRgb1998 => SOME (Icc.adobeRgb1998Profile ())
                   | _ => NONE)
            val skipExifIfd0 =
              let
                val base = [
                  TiffIfd.tagImageWidth, TiffIfd.tagImageLength, TiffIfd.tagBitsPerSample,
                  TiffIfd.tagCompression, TiffIfd.tagPhotometric, TiffIfd.tagFillOrder,
                  TiffIfd.tagStripOffsets, TiffIfd.tagSamplesPerPixel, TiffIfd.tagRowsPerStrip,
                  TiffIfd.tagStripByteCounts, TiffIfd.tagPlanarConfig, TiffIfd.tagT4Options,
                  TiffIfd.tagT6Options, TiffIfd.tagPredictor, TiffIfd.tagColorMap,
                  TiffIfd.tagTileWidth, TiffIfd.tagTileLength, TiffIfd.tagTileOffsets,
                  TiffIfd.tagTileByteCounts, TiffIfd.tagExtraSamples, TiffIfd.tagSampleFormat,
                  TiffIfd.tagJpegTables, TiffIfd.tagIccProfile, TiffIfd.tagExifIfd, TiffIfd.tagGpsIfd
                ]
                val s1 =
                  if Option.isSome (#orientation opts) then TiffIfd.tagOrientation :: base else base
              in
                if Option.isSome (#dpi opts) then
                  TiffIfd.tagXResolution :: TiffIfd.tagYResolution :: TiffIfd.tagResolutionUnit :: s1
                else s1
              end
            val (exifIfd0Tags, exifSub, interopSub, gpsSub) =
              case #exif opts of
                NONE => ([], NONE, NONE, NONE)
              | SOME ex =>
                  let val r = TiffIfd.buildExifSubIfds (order, ex, skipExifIfd0)
                  in (#ifd0Tags r, #exifSub r, #interopSub r, #gpsSub r) end
            val dpiTags =
              case #dpi opts of
                NONE => []
              | SOME {x, y} =>
                  [TiffIfd.makeRationalTag (order, TiffIfd.tagXResolution, [TiffIfd.realToPositiveRational x]),
                   TiffIfd.makeRationalTag (order, TiffIfd.tagYResolution, [TiffIfd.realToPositiveRational y]),
                   TiffIfd.makeShortTag (order, TiffIfd.tagResolutionUnit, [2])]
            val oriTags =
              case #orientation opts of
                NONE => []
              | SOME n => [TiffIfd.makeShortTag (order, TiffIfd.tagOrientation, [n])]
            val iccTags =
              case autoIccOpt of
                NONE => []
              | SOME prof => [TiffIfd.makeUndefTag (TiffIfd.tagIccProfile, Icc.toBytes prof)]
            val coreTags =
              [TiffIfd.makeLongTag (order, TiffIfd.tagImageWidth, [#width w]),
               TiffIfd.makeLongTag (order, TiffIfd.tagImageLength, [#height w]),
               TiffIfd.makeShortTag (order, TiffIfd.tagBitsPerSample,
                                     List.tabulate (#spp shape, fn _ => #bps shape)),
               TiffIfd.makeShortTag (order, TiffIfd.tagCompression,
                                     [TiffSample.compressionToCode (toSampleCompression (#compression opts))]),
               TiffIfd.makeShortTag (order, TiffIfd.tagPhotometric, [#photometric shape]),
               TiffIfd.makeShortTag (order, TiffIfd.tagSamplesPerPixel, [#spp shape]),
               TiffIfd.makeShortTag (order, TiffIfd.tagPlanarConfig, [1]),
               TiffIfd.makeLongTag (order, TiffIfd.tagRowsPerStrip, [#rps w]),
               TiffIfd.makeOffsetInfTag (order, bigTiff, TiffIfd.tagStripOffsets, offs),
               TiffIfd.makeOffsetTag (order, bigTiff, TiffIfd.tagStripByteCounts, cnts)]
              @ (if #effectivePredictor shape <> Tiff.PredNone then
                   [TiffIfd.makeShortTag (order, TiffIfd.tagPredictor,
                                          [TiffSample.predictorToCode (toSamplePredictor (#effectivePredictor shape))])]
                 else [])
              @ (if #sampleFormat shape <> 1 then
                   [TiffIfd.makeShortTag (order, TiffIfd.tagSampleFormat,
                                          List.tabulate (#spp shape, fn _ => #sampleFormat shape))]
                 else [])
              @ (if not (List.null (#extraSamples shape)) then
                   [TiffIfd.makeShortTag (order, TiffIfd.tagExtraSamples, #extraSamples shape)]
                 else [])
              @ (case #colorMapOpt shape of SOME t => [t] | NONE => [])
              @ (#ycbcrTags shape)
              @ (#faxTags shape)
            val safeExtra =
              List.filter (fn (t : Tiff.raw_tag) =>
                not (TiffIfd.isStructuralTag (#tag t))
                andalso #tag t <> TiffIfd.tagExifIfd
                andalso #tag t <> TiffIfd.tagGpsIfd
                andalso #tag t <> TiffIfd.tagIccProfile) (#extraTags opts)
            val baseTags = safeExtra @ exifIfd0Tags @ dpiTags @ oriTags @ iccTags @ coreTags
            val hasInterop = Option.isSome interopSub
            val hasExif = Option.isSome exifSub orelse hasInterop
            val hasGps = Option.isSome gpsSub
            val mainStub =
              baseTags
              @ (if hasExif then [TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagExifIfd, 0)] else [])
              @ (if hasGps then [TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagGpsIfd, 0)] else [])
            val mainSize = TiffIfd.ifdBlockSize (bigTiff, TiffIfd.sortAndValidateTags (bigTiff, mainStub))
            val exifOff = mainOff + IntInf.fromInt mainSize
            val exifBase = Option.getOpt (exifSub, [])
            val exifStub =
              if hasExif andalso hasInterop then
                TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagInteropIfd, 0) :: exifBase
              else exifBase
            val exifSize =
              if hasExif then TiffIfd.ifdBlockSize (bigTiff, TiffIfd.sortAndValidateTags (bigTiff, exifStub))
              else 0
            val interopOff = exifOff + IntInf.fromInt exifSize
            val interopTags = Option.getOpt (interopSub, [])
            val interopSize =
              if hasInterop then TiffIfd.ifdBlockSize (bigTiff, TiffIfd.sortAndValidateTags (bigTiff, interopTags))
              else 0
            val gpsOff = interopOff + IntInf.fromInt interopSize
            val gpsTags = Option.getOpt (gpsSub, [])
            val gpsSize =
              if hasGps then TiffIfd.ifdBlockSize (bigTiff, TiffIfd.sortAndValidateTags (bigTiff, gpsTags))
              else 0
            val mainFinal =
              baseTags
              @ (if hasExif then [TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagExifIfd, exifOff)] else [])
              @ (if hasGps then [TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagGpsIfd, gpsOff)] else [])
            val exifFinal =
              if hasExif andalso hasInterop then
                TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagInteropIfd, interopOff) :: exifBase
              else exifBase
            val () =
              if not bigTiff andalso gpsOff + IntInf.fromInt gpsSize >= TiffIfd.two32Inf then
                TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "Classic TIFF exceeds 4 GiB offset limit")
              else ()
            val () = ByteSink.writeBytes (
              #sink w,
              TiffIfd.writeStandaloneIfdBlockInf (order, bigTiff, mainOff, mainFinal, 0))
            val () =
              if hasExif then
                ByteSink.writeBytes (
                  #sink w,
                  TiffIfd.writeStandaloneIfdBlockInf (order, bigTiff, exifOff, exifFinal, 0))
              else ()
            val () =
              if hasInterop then
                ByteSink.writeBytes (
                  #sink w,
                  TiffIfd.writeStandaloneIfdBlockInf (order, bigTiff, interopOff, interopTags, 0))
              else ()
            val () =
              if hasGps then
                ByteSink.writeBytes (
                  #sink w,
                  TiffIfd.writeStandaloneIfdBlockInf (order, bigTiff, gpsOff, gpsTags, 0))
              else ()
            val ptrBytes =
              if bigTiff then
                let val a = Word8Array.array (8, 0w0)
                in TiffIfd.writeU64w (order, a, 0, TiffIfd.infToW64 mainOff); Word8Array.vector a end
              else
                let val a = Word8Array.array (4, 0w0)
                in TiffIfd.writeU32w (order, a, 0, Word32.fromLargeInt mainOff); Word8Array.vector a end
            val () = ByteSink.patchAt (#sink w, if bigTiff then 8 else 4, Word8VectorSlice.full ptrBytes)
          in
            ByteSink.close (#sink w)
          end))
        handle e => (ByteSink.close (#sink w) handle _ => (); raise e))

  (* ---- Random-access multi-IFD tiled reader and writer ---- *)

  type tile_geom = {
    tileWidth : int,
    tileHeight : int,
    tilesX : int,
    tilesY : int
  }

  type tiled_page = {
    info : Tiff.page_info,
    tags : Tiff.raw_tag list,
    rawTags : Tiff.raw_tag list,
    pred : TiffSample.predictor,
    fillOrder : int,
    t4Options : int,
    t6Options : int,
    extraSamples : int list,
    iccOpt : Icc.profile option,
    jpegTablesOpt : Word8Vector.vector option,
    tileGeom : tile_geom option,
    rps : int,
    chunksPerPlane : int,
    offsVec : IntInf.int vector,
    cntsVec : int vector
  }

  type tiled_reader = {
    src : ByteSource.source,
    closed : bool ref,
    order : Tiff.byte_order,
    limits : Tiff.limits,
    pages : tiled_page vector
  }

  fun parseTiledPage (order : Tiff.byte_order, headerSize : int, fileSize : IntInf.int,
                      lim : Tiff.limits, ifd : TiffIfd.parsed_ifd_inf) : tiled_page =
    let
      val tags = #tags ifd
      val sInfo = TiffSample.inspectPageInfo (order, tags)
      val info = toTiffPageInfo sInfo
      val w = #width info
      val h = #height info
      val spp = #samplesPerPixel info
      val bpsVec = #bitsPerSample info
      val bpc = Vector.sub (bpsVec, 0)
      val () =
        if #maxWidth lim <= 0 orelse w > #maxWidth lim then
          TiffIfd.fail (TiffIfd.ELimitExceeded, NONE,
                        "TIFF width " ^ Int.toString w ^ " exceeds maxWidth limit")
        else if #maxHeight lim <= 0 orelse h > #maxHeight lim then
          TiffIfd.fail (TiffIfd.ELimitExceeded, NONE,
                        "TIFF height " ^ Int.toString h ^ " exceeds maxHeight limit")
        else if Vector.exists (fn b => b <> bpc) bpsVec then
          TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                        "unequal BitsPerSample values across channels are unsupported")
        else ()
      val () = TiffSample.validateBandSpec (bpc, #sampleFormat info)
      val pred = TiffSample.predictorFromCode (TiffSample.optUInt (order, tags, TiffIfd.tagPredictor, 1))
      val fillOrder = TiffSample.optUInt (order, tags, TiffIfd.tagFillOrder, 1)
      val () =
        if fillOrder <> 1 andalso fillOrder <> 2 then
          TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "invalid FillOrder " ^ Int.toString fillOrder)
        else ()
      val t4Options = TiffSample.optUInt (order, tags, TiffIfd.tagT4Options, 0)
      val t6Options = TiffSample.optUInt (order, tags, TiffIfd.tagT6Options, 0)
      val extraSamples =
        case TiffIfd.findTag (tags, TiffIfd.tagExtraSamples) of
          NONE => []
        | SOME rt => TiffIfd.readUIntList (order, rt, 65535)
      val iccOpt =
        case TiffIfd.findTag (tags, TiffIfd.tagIccProfile) of
          NONE => NONE
        | SOME rt => ((SOME (Icc.parse (#bytes rt))) handle Icc.IccError _ => NONE)
      val jpegTablesOpt = Option.map #bytes (TiffIfd.findTag (tags, TiffIfd.tagJpegTables))
      val rawTags = List.filter (fn (t : Tiff.raw_tag) => not (TiffIfd.isStructuralTag (#tag t))) tags

      fun readInfTable (tagId, name) =
        case TiffIfd.findTag (tags, tagId) of
          NONE => TiffIfd.fail (TiffIfd.EMissingRequiredTag, NONE,
                                "missing required TIFF tag " ^ name)
        | SOME rt => Vector.fromList (TiffIfd.readUIntInfList (order, rt))

      fun readIntTable (tagId, name) =
        case TiffIfd.findTag (tags, tagId) of
          NONE => TiffIfd.fail (TiffIfd.EMissingRequiredTag, NONE,
                                "missing required TIFF tag " ^ name)
        | SOME rt => Vector.fromList (TiffIfd.readUIntList (order, rt, TiffIfd.maxIntVal))

      val (tgOpt, rps, chunksPerPlane, offsVec, cntsVec) =
        if #tiled info then
          let
            val tw = TiffSample.requireUInt (order, tags, TiffIfd.tagTileWidth, "TileWidth")
            val th = TiffSample.requireUInt (order, tags, TiffIfd.tagTileLength, "TileLength")
            val () =
              if tw <= 0 orelse th <= 0 then
                TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "TileWidth and TileLength must be positive")
              else if tw > #maxWidth lim orelse th > #maxHeight lim
                      orelse #maxPixels lim <= 0 orelse tw > #maxPixels lim div th then
                TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "TIFF tile dimensions exceed limits")
              else ()
            val tx = (w - 1) div tw + 1
            val ty = (h - 1) div th + 1
            val cpp = TiffSample.mulChecked (tx, ty, "tile count overflow")
            val offs = readInfTable (TiffIfd.tagTileOffsets, "TileOffsets")
            val cnts = readIntTable (TiffIfd.tagTileByteCounts, "TileByteCounts")
          in
            (SOME {tileWidth = tw, tileHeight = th, tilesX = tx, tilesY = ty}, 0, cpp, offs, cnts)
          end
        else
          let
            val rawRps = TiffSample.optUInt (order, tags, TiffIfd.tagRowsPerStrip, h)
            val () =
              if rawRps <= 0 then
                TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "RowsPerStrip must be positive")
              else ()
            val effRps = Int.min (rawRps, h)
            val nStrips = (h - 1) div effRps + 1
            val offs = readInfTable (TiffIfd.tagStripOffsets, "StripOffsets")
            val cnts = readIntTable (TiffIfd.tagStripByteCounts, "StripByteCounts")
          in
            (NONE, effRps, nStrips, offs, cnts)
          end

      val expectedChunks =
        if #planar info then TiffSample.mulChecked (chunksPerPlane, spp, "planar chunk count overflow")
        else chunksPerPlane
      val () =
        if Vector.length offsVec < expectedChunks orelse Vector.length cntsVec < expectedChunks then
          TiffIfd.fail (TiffIfd.ETruncatedData, NONE,
                        "strip/tile offset or byte-count table shorter than expected")
        else ()
      fun checkBounds i =
        if i >= expectedChunks then ()
        else
          let
            val off = Vector.sub (offsVec, i)
            val cnt = Vector.sub (cntsVec, i)
          in
            if cnt < 0 then
              TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "negative strip/tile byte count")
            else if cnt > 0 then
              if off < IntInf.fromInt headerSize then
                TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "strip/tile offset points inside header")
              else if off > fileSize orelse IntInf.fromInt cnt > fileSize - off then
                TiffIfd.fail (TiffIfd.ETruncatedData, NONE, "strip/tile data truncated beyond EOF")
              else checkBounds (i + 1)
            else checkBounds (i + 1)
          end
      val () = checkBounds 0
    in
      {
        info = info,
        tags = tags,
        rawTags = rawTags,
        pred = pred,
        fillOrder = fillOrder,
        t4Options = t4Options,
        t6Options = t6Options,
        extraSamples = extraSamples,
        iccOpt = iccOpt,
        jpegTablesOpt = jpegTablesOpt,
        tileGeom = tgOpt,
        rps = rps,
        chunksPerPlane = chunksPerPlane,
        offsVec = offsVec,
        cntsVec = cntsVec
      }
    end

  fun openTiledReaderFromSource (lim : Tiff.limits) (src : ByteSource.source) : tiled_reader =
    wrap (fn () =>
      let
        val {order, headerSize, fileSize, ifds, ...} =
          TiffIfd.parseAllIfdsFromSource (src, #maxPages lim, #maxMetadataBytes lim)
        val pages = Vector.map (fn ifd => parseTiledPage (order, headerSize, fileSize, lim, ifd)) ifds
      in
        {src = src, closed = ref false, order = order, limits = lim, pages = pages}
      end)

  fun openTiledReader (lim : Tiff.limits) (path : string) : tiled_reader =
    wrap (fn () =>
      let
        val src = ByteSource.fromFile path
      in
        openTiledReaderFromSource lim src
        handle e => (ByteSource.close src handle _ => (); raise e)
      end)

  fun getPage (r : tiled_reader, pageIdx : int) : tiled_page =
    if pageIdx < 0 orelse pageIdx >= Vector.length (#pages r) then
      TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                    "TIFF page index " ^ Int.toString pageIdx ^ " out of bounds")
    else
      Vector.sub (#pages r, pageIdx)

  fun tiledPageCount (r : tiled_reader) : int = Vector.length (#pages r)

  fun tiledPageInfo (r : tiled_reader, pageIdx : int) : Tiff.page_info =
    wrap (fn () => #info (getPage (r, pageIdx)))

  fun tiledPageRawTags (r : tiled_reader, pageIdx : int) : Tiff.raw_tag list =
    wrap (fn () => #rawTags (getPage (r, pageIdx)))

  fun tileGeometry (r : tiled_reader, pageIdx : int) : tile_geom option =
    wrap (fn () => #tileGeom (getPage (r, pageIdx)))

  fun closeTiledReader (r : tiled_reader) : unit =
    if !(#closed r) then ()
    else (#closed r := true; ByteSource.close (#src r) handle _ => ())

  fun readChunkFromSource (src : ByteSource.source, off : IntInf.int, cnt : int) : Word8Vector.vector =
    ByteSource.readExact (src, off, cnt)
    handle IO.Io _ => TiffIfd.fail (TiffIfd.ETruncatedData, NONE, "truncated TIFF strip/tile payload")

  fun decodeWindowImage (r : tiled_reader, pageIdx : int, rect : Image.rect) : Image.t =
    let
      val () =
        if !(#closed r) then
          TiffIfd.fail (TiffIfd.ETruncatedData, NONE, "tiled reader is closed")
        else ()
      val pg = getPage (r, pageIdx)
      val info = #info pg
      val pw = #width info
      val ph = #height info
      val spp = #samplesPerPixel info
      val () =
        if spp > 4 then
          TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                        "readTile/readWindow require samplesPerPixel <= 4; use readTileBands/readWindowBands")
        else ()
      val rx = #x rect
      val ry = #y rect
      val rw = #width rect
      val rh = #height rect
      val () =
        if rx < 0 orelse ry < 0 orelse rw <= 0 orelse rh <= 0
           orelse rx > pw - rw orelse ry > ph - rh then
          TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "readWindow rectangle out of bounds")
        else if #maxPixels (#limits r) <= 0 orelse rw > #maxPixels (#limits r) div rh then
          TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "readWindow pixel count exceeds maxPixels limit")
        else ()
      val bpc = Vector.sub (#bitsPerSample info, 0)
      val sf = #sampleFormat info
      val photo = #photometric info
      val comp = toSampleCompression (#compression info)
      val planar = #planar info
      val {layout, colorSpace, alpha, paletteOpt} = TiffSample.resolveDecodeTarget {
        order = #order r, tags = #tags pg, photometric = photo,
        spp = spp, bpc = bpc, sampleFormat = sf,
        extraSamples = #extraSamples pg, iccOpt = #iccOpt pg
      }
      val () =
        if IntInf.> (
             IntInf.* (IntInf.fromInt (Image.bytesPerPixel layout),
                       IntInf.* (IntInf.fromInt rw, IntInf.fromInt rh)),
             IntInf.fromInt Word8Array.maxLen) then
          TiffIfd.fail (TiffIfd.ELimitExceeded, NONE,
                        "readWindow buffer size exceeds maximum array length")
        else ()
      val buf = Image.Buffer.create {
        width = rw, height = rh, layout = layout,
        colorSpace = colorSpace, alpha = alpha
      }
      val () =
        case layout of
          Image.Float32x4 => TiffSample.initFloatBufferAlpha (buf, false)
        | Image.Float64x4 => TiffSample.initFloatBufferAlpha (buf, true)
        | _ => ()

      fun ycbcrParams () =
        let
          val (sh, sv) =
            case TiffIfd.findTag (#tags pg, TiffIfd.tagYCbCrSubSampling) of
              NONE => (2, 2)
            | SOME rt =>
                (case TiffIfd.readUIntList (#order r, rt, 65535) of
                   a :: b :: _ =>
                     if (a = 1 orelse a = 2 orelse a = 4) andalso (b = 1 orelse b = 2 orelse b = 4)
                     then (a, b)
                     else TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "invalid YCbCrSubSampling factors")
                 | _ => (2, 2))
          val (lr, lg, lb) =
            case TiffIfd.findTag (#tags pg, TiffIfd.tagYCbCrCoefficients) of
              NONE => (0.299, 0.587, 0.114)
            | SOME rt =>
                (case TiffIfd.readRationalList (#order r, rt) of
                   (n0, d0) :: (n1, d1) :: (n2, d2) :: _ =>
                     if d0 > 0.0 andalso d1 > 0.0 andalso d2 > 0.0 then
                       let
                         val lr0 = n0 / d0
                         val lg0 = n1 / d1
                         val lb0 = n2 / d2
                       in
                         if Real.isFinite lr0 andalso lr0 >= 0.0 andalso lr0 <= 1.0
                            andalso Real.isFinite lg0 andalso lg0 > 1.0e~6 andalso lg0 <= 1.0
                            andalso Real.isFinite lb0 andalso lb0 >= 0.0 andalso lb0 <= 1.0
                         then (lr0, lg0, lb0)
                         else (0.299, 0.587, 0.114)
                       end
                     else (0.299, 0.587, 0.114)
                 | _ => (0.299, 0.587, 0.114))
        in
          (sh, sv, lr, lg, lb)
        end

      val cpp = #chunksPerPlane pg
      val offsVec = #offsVec pg
      val cntsVec = #cntsVec pg

      fun decodeSpatialChunk (sIdx : int, cw : int, ch : int,
                              srcOffX : int, srcOffY : int,
                              dstOffX : int, dstOffY : int,
                              copyW : int, copyH : int) : unit =
        case comp of
          TiffSample.Jpeg =>
            let
              val () =
                if bpc <> 8 orelse sf <> 1 then
                  TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                                "JPEG-in-TIFF requires 8-bit unsigned samples")
                else ()
              val nPlanes = if planar then spp else 1
              fun loopP p =
                if p >= nPlanes then ()
                else
                  let
                    val cIdx = p * cpp + sIdx
                    val cnt = Vector.sub (cntsVec, cIdx)
                  in
                    if cnt = 0 andalso Vector.sub (offsVec, cIdx) = 0 then
                      loopP (p + 1)
                    else
                      let
                        val rawChunk = readChunkFromSource (#src r, Vector.sub (offsVec, cIdx), cnt)
                        val jImg = TiffSample.decodeJpegChunk {
                          tablesOpt = #jpegTablesOpt pg, rawChunk = rawChunk,
                          photometric = photo, planar = planar,
                          chunkW = cw, chunkH = ch,
                          maxMetaBytes = #maxMetadataBytes (#limits r)
                        }
                      in
                        TiffSample.blitJpegSubChunk {
                          buf = buf, dstLayout = layout, photometric = photo,
                          planar = planar, planeIdx = p, jImg = jImg,
                          srcOffX = srcOffX, srcOffY = srcOffY,
                          dstOffX = dstOffX, dstOffY = dstOffY,
                          copyW = copyW, copyH = copyH
                        };
                        loopP (p + 1)
                      end
                  end
            in
              loopP 0
            end
        | _ =>
            if photo = 6 then
              let
                val (sh, sv, lr, lg, lb) = ycbcrParams ()
              in
                if not planar then
                  let
                    val cnt = Vector.sub (cntsVec, sIdx)
                  in
                    if cnt = 0 andalso Vector.sub (offsVec, sIdx) = 0 then ()
                    else
                      let
                        val bx = (cw - 1) div sh + 1
                        val by = (ch - 1) div sv + 1
                        val expBytes = TiffSample.mulChecked (
                          TiffSample.mulChecked (bx, by, "YCbCr block count overflow"),
                          sh * sv + 2, "YCbCr chunk overflow")
                        val rawChunk = readChunkFromSource (#src r, Vector.sub (offsVec, sIdx), cnt)
                        val (raw, _) = TiffSample.decompressChunk {
                          compression = comp, order = #order r,
                          predictor = if sh = 1 andalso sv = 1 then #pred pg else TiffSample.PredNone,
                          bpc = 8, chunkW = cw, chunkH = ch, chunkColors = 3,
                          fillOrder = #fillOrder pg, t4Options = #t4Options pg, t6Options = #t6Options pg,
                          expectedBytes = expBytes, rawChunk = rawChunk
                        }
                      in
                        TiffSample.unpackYCbCrChunkySub {
                          buf = buf, raw = raw,
                          srcOffX = srcOffX, srcOffY = srcOffY,
                          dstOffX = dstOffX, dstOffY = dstOffY,
                          chunkW = cw, chunkH = ch, copyW = copyW, copyH = copyH,
                          sh = sh, sv = sv, lr = lr, lg = lg, lb = lb
                        }
                      end
                  end
                else
                  let
                    val c0 = Vector.sub (cntsVec, sIdx)
                    val c1 = Vector.sub (cntsVec, cpp + sIdx)
                    val c2 = Vector.sub (cntsVec, 2 * cpp + sIdx)
                  in
                    if c0 = 0 andalso c1 = 0 andalso c2 = 0
                       andalso Vector.sub (offsVec, sIdx) = 0
                       andalso Vector.sub (offsVec, cpp + sIdx) = 0
                       andalso Vector.sub (offsVec, 2 * cpp + sIdx) = 0 then ()
                    else
                      let
                        val cbw = (cw - 1) div sh + 1
                        val cbh = (ch - 1) div sv + 1
                        val yExp = TiffSample.mulChecked (cw, ch, "Y plane size overflow")
                        val cExp = TiffSample.mulChecked (cbw, cbh, "C plane size overflow")
                        val (yRaw, _) = TiffSample.decompressChunk {
                          compression = comp, order = #order r, predictor = #pred pg,
                          bpc = 8, chunkW = cw, chunkH = ch, chunkColors = 1,
                          fillOrder = #fillOrder pg, t4Options = #t4Options pg, t6Options = #t6Options pg,
                          expectedBytes = yExp,
                          rawChunk = readChunkFromSource (#src r, Vector.sub (offsVec, sIdx), c0)
                        }
                        val (cbRaw, _) = TiffSample.decompressChunk {
                          compression = comp, order = #order r, predictor = #pred pg,
                          bpc = 8, chunkW = cbw, chunkH = cbh, chunkColors = 1,
                          fillOrder = #fillOrder pg, t4Options = #t4Options pg, t6Options = #t6Options pg,
                          expectedBytes = cExp,
                          rawChunk = readChunkFromSource (#src r, Vector.sub (offsVec, cpp + sIdx), c1)
                        }
                        val (crRaw, _) = TiffSample.decompressChunk {
                          compression = comp, order = #order r, predictor = #pred pg,
                          bpc = 8, chunkW = cbw, chunkH = cbh, chunkColors = 1,
                          fillOrder = #fillOrder pg, t4Options = #t4Options pg, t6Options = #t6Options pg,
                          expectedBytes = cExp,
                          rawChunk = readChunkFromSource (#src r, Vector.sub (offsVec, 2 * cpp + sIdx), c2)
                        }
                      in
                        TiffSample.unpackYCbCrPlanarSub {
                          buf = buf, yPlane = yRaw, cbPlane = cbRaw, crPlane = crRaw,
                          srcOffX = srcOffX, srcOffY = srcOffY,
                          dstOffX = dstOffX, dstOffY = dstOffY,
                          chunkW = cw, copyW = copyW, copyH = copyH,
                          sh = sh, sv = sv, lr = lr, lg = lg, lb = lb
                        }
                      end
                  end
              end
            else
              let
                val nPlanes = if planar then spp else 1
                val chunkColors = if planar then 1 else spp
                val rb = TiffSample.rowBytesChecked (cw, chunkColors, bpc)
                val expBytes = TiffSample.mulChecked (rb, ch, "chunk byte size overflow")
                fun loopP p =
                  if p >= nPlanes then ()
                  else
                    let
                      val cIdx = p * cpp + sIdx
                      val cnt = Vector.sub (cntsVec, cIdx)
                      val off = Vector.sub (offsVec, cIdx)
                    in
                      if cnt = 0 andalso off = 0 then
                        loopP (p + 1)
                      else
                        let
                          val rawChunk = readChunkFromSource (#src r, off, cnt)
                          val (raw, sampleOrder) = TiffSample.decompressChunk {
                            compression = comp, order = #order r, predictor = #pred pg,
                            bpc = bpc, chunkW = cw, chunkH = ch, chunkColors = chunkColors,
                            fillOrder = #fillOrder pg, t4Options = #t4Options pg, t6Options = #t6Options pg,
                            expectedBytes = expBytes, rawChunk = rawChunk
                          }
                        in
                          TiffSample.unpackGenericSubChunk {
                            buf = buf, layout = layout, paletteOpt = paletteOpt,
                            photometric = photo, spp = spp, bpc = bpc, sampleFormat = sf,
                            planar = planar, planeIdx = p, sampleOrder = sampleOrder,
                            raw = raw, srcOffX = srcOffX, srcOffY = srcOffY,
                            dstOffX = dstOffX, dstOffY = dstOffY,
                            chunkW = cw, copyW = copyW, copyH = copyH
                          };
                          loopP (p + 1)
                        end
                    end
              in
                loopP 0
              end

      val () =
        case #tileGeom pg of
          SOME {tileWidth = tw, tileHeight = th, tilesX, ...} =>
            let
              val tx0 = rx div tw
              val tx1 = (rx + rw - 1) div tw
              val ty0 = ry div th
              val ty1 = (ry + rh - 1) div th
              fun loopY ty =
                if ty > ty1 then ()
                else
                  let
                    val tileY0 = ty * th
                    val iy0 = Int.max (ry, tileY0)
                    val iy1 = Int.min (ry + rh, tileY0 + th)
                    val srcOffY = iy0 - tileY0
                    val dstOffY = iy0 - ry
                    val copyH = iy1 - iy0
                    fun loopX tx =
                      if tx > tx1 then ()
                      else
                        let
                          val tileX0 = tx * tw
                          val ix0 = Int.max (rx, tileX0)
                          val ix1 = Int.min (rx + rw, tileX0 + tw)
                          val srcOffX = ix0 - tileX0
                          val dstOffX = ix0 - rx
                          val copyW = ix1 - ix0
                        in
                          decodeSpatialChunk (ty * tilesX + tx, tw, th,
                                              srcOffX, srcOffY, dstOffX, dstOffY, copyW, copyH);
                          loopX (tx + 1)
                        end
                  in
                    loopX tx0;
                    loopY (ty + 1)
                  end
            in
              loopY ty0
            end
        | NONE =>
            let
              val rps = #rps pg
              val s0 = ry div rps
              val s1 = (ry + rh - 1) div rps
              fun loopS s =
                if s > s1 then ()
                else
                  let
                    val stripY0 = s * rps
                    val ch = Int.min (rps, ph - stripY0)
                    val iy0 = Int.max (ry, stripY0)
                    val iy1 = Int.min (ry + rh, stripY0 + ch)
                    val srcOffY = iy0 - stripY0
                    val dstOffY = iy0 - ry
                    val copyH = iy1 - iy0
                  in
                    decodeSpatialChunk (s, pw, ch, rx, srcOffY, 0, dstOffY, rw, copyH);
                    loopS (s + 1)
                  end
            in
              loopS s0
            end
    in
      Image.Buffer.snapshot buf
    end

  fun decodeWindowBands (r : tiled_reader, pageIdx : int, rect : Image.rect) : raw_bands =
    let
      val () =
        if !(#closed r) then
          TiffIfd.fail (TiffIfd.ETruncatedData, NONE, "tiled reader is closed")
        else ()
      val pg = getPage (r, pageIdx)
      val info = #info pg
      val pw = #width info
      val ph = #height info
      val spp = #samplesPerPixel info
      val rx = #x rect
      val ry = #y rect
      val rw = #width rect
      val rh = #height rect
      val () =
        if rx < 0 orelse ry < 0 orelse rw <= 0 orelse rh <= 0
           orelse rx > pw - rw orelse ry > ph - rh then
          TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "readWindowBands rectangle out of bounds")
        else if #maxPixels (#limits r) <= 0 orelse rw > #maxPixels (#limits r) div rh then
          TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "readWindowBands pixel count exceeds maxPixels limit")
        else if IntInf.> (
                  IntInf.* (IntInf.fromInt spp, IntInf.* (IntInf.fromInt rw, IntInf.fromInt rh)),
                  IntInf.* (IntInf.fromInt 8, IntInf.fromInt (#maxPixels (#limits r)))) then
          TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "readWindowBands band sample count exceeds limit")
        else ()
      val bpc = Vector.sub (#bitsPerSample info, 0)
      val sf = #sampleFormat info
      val photo = #photometric info
      val comp = toSampleCompression (#compression info)
      val planar = #planar info
      val () =
        case comp of
          TiffSample.Jpeg =>
            if bpc <> 8 orelse sf <> 1 then
              TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                            "JPEG-in-TIFF requires 8-bit unsigned samples")
            else ()
        | _ =>
            if photo = 6 then
              if spp < 3 then
                TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                              "YCbCr TIFF requires SamplesPerPixel >= 3")
              else if bpc <> 8 orelse sf <> 1 then
                TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                              "YCbCr TIFF requires 8-bit unsigned samples")
              else ()
            else ()
      val dstBands = TiffSample.allocBandArrays (spp, bpc, sf, rw * rh)

      fun ycbcrParams () =
        let
          val (sh, sv) =
            case TiffIfd.findTag (#tags pg, TiffIfd.tagYCbCrSubSampling) of
              NONE => (2, 2)
            | SOME rt =>
                (case TiffIfd.readUIntList (#order r, rt, 65535) of
                   a :: b :: _ =>
                     if (a = 1 orelse a = 2 orelse a = 4) andalso (b = 1 orelse b = 2 orelse b = 4)
                     then (a, b)
                     else TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "invalid YCbCrSubSampling factors")
                 | _ => (2, 2))
          val (lr, lg, lb) =
            case TiffIfd.findTag (#tags pg, TiffIfd.tagYCbCrCoefficients) of
              NONE => (0.299, 0.587, 0.114)
            | SOME rt =>
                (case TiffIfd.readRationalList (#order r, rt) of
                   (n0, d0) :: (n1, d1) :: (n2, d2) :: _ =>
                     if d0 > 0.0 andalso d1 > 0.0 andalso d2 > 0.0 then
                       let
                         val lr0 = n0 / d0
                         val lg0 = n1 / d1
                         val lb0 = n2 / d2
                       in
                         if Real.isFinite lr0 andalso lr0 >= 0.0 andalso lr0 <= 1.0
                            andalso Real.isFinite lg0 andalso lg0 > 1.0e~6 andalso lg0 <= 1.0
                            andalso Real.isFinite lb0 andalso lb0 >= 0.0 andalso lb0 <= 1.0
                         then (lr0, lg0, lb0)
                         else (0.299, 0.587, 0.114)
                       end
                     else (0.299, 0.587, 0.114)
                 | _ => (0.299, 0.587, 0.114))
        in
          (sh, sv, lr, lg, lb)
        end

      val cpp = #chunksPerPlane pg
      val offsVec = #offsVec pg
      val cntsVec = #cntsVec pg

      fun decodeSpatialChunk (sIdx : int, cw : int, ch : int,
                              srcOffX : int, srcOffY : int,
                              dstOffX : int, dstOffY : int,
                              copyW : int, copyH : int) : unit =
        case comp of
          TiffSample.Jpeg =>
            let
              val nPlanes = if planar then spp else 1
              fun loopP p =
                if p >= nPlanes then ()
                else
                  let
                    val cIdx = p * cpp + sIdx
                    val cnt = Vector.sub (cntsVec, cIdx)
                  in
                    if cnt = 0 andalso Vector.sub (offsVec, cIdx) = 0 then
                      loopP (p + 1)
                    else
                      let
                        val rawChunk = readChunkFromSource (#src r, Vector.sub (offsVec, cIdx), cnt)
                        val jImg = TiffSample.decodeJpegChunk {
                          tablesOpt = #jpegTablesOpt pg, rawChunk = rawChunk,
                          photometric = photo, planar = planar,
                          chunkW = cw, chunkH = ch,
                          maxMetaBytes = #maxMetadataBytes (#limits r)
                        }
                      in
                        TiffSample.blitJpegBandsSubChunk {
                          dstBands = dstBands, dstW = rw, spp = spp,
                          planar = planar, planeIdx = p, jImg = jImg,
                          srcOffX = srcOffX, srcOffY = srcOffY,
                          dstOffX = dstOffX, dstOffY = dstOffY,
                          copyW = copyW, copyH = copyH
                        };
                        loopP (p + 1)
                      end
                  end
            in
              loopP 0
            end
        | _ =>
            if photo = 6 then
              let
                val (sh, sv, lr, lg, lb) = ycbcrParams ()
              in
                if not planar then
                  let val cnt = Vector.sub (cntsVec, sIdx)
                  in
                    if cnt = 0 andalso Vector.sub (offsVec, sIdx) = 0 then ()
                    else
                      let
                        val bx = (cw - 1) div sh + 1
                        val by = (ch - 1) div sv + 1
                        val expBytes = TiffSample.mulChecked (
                          TiffSample.mulChecked (bx, by, "YCbCr block count overflow"),
                          sh * sv + 2, "YCbCr chunk overflow")
                        val rawChunk = readChunkFromSource (#src r, Vector.sub (offsVec, sIdx), cnt)
                        val (raw, _) = TiffSample.decompressChunk {
                          compression = comp, order = #order r,
                          predictor = if sh = 1 andalso sv = 1 then #pred pg else TiffSample.PredNone,
                          bpc = 8, chunkW = cw, chunkH = ch, chunkColors = 3,
                          fillOrder = #fillOrder pg, t4Options = #t4Options pg, t6Options = #t6Options pg,
                          expectedBytes = expBytes, rawChunk = rawChunk
                        }
                      in
                        TiffSample.unpackYCbCrChunkyBandsSub {
                          dstBands = dstBands, dstW = rw, raw = raw,
                          srcOffX = srcOffX, srcOffY = srcOffY,
                          dstOffX = dstOffX, dstOffY = dstOffY,
                          chunkW = cw, copyW = copyW, copyH = copyH,
                          sh = sh, sv = sv, lr = lr, lg = lg, lb = lb
                        }
                      end
                  end
                else
                  let
                    val c0 = Vector.sub (cntsVec, sIdx)
                    val c1 = Vector.sub (cntsVec, cpp + sIdx)
                    val c2 = Vector.sub (cntsVec, 2 * cpp + sIdx)
                  in
                    if c0 = 0 andalso c1 = 0 andalso c2 = 0
                       andalso Vector.sub (offsVec, sIdx) = 0
                       andalso Vector.sub (offsVec, cpp + sIdx) = 0
                       andalso Vector.sub (offsVec, 2 * cpp + sIdx) = 0 then ()
                    else
                      let
                        val cbw = (cw - 1) div sh + 1
                        val cbh = (ch - 1) div sv + 1
                        val yExp = TiffSample.mulChecked (cw, ch, "Y plane size overflow")
                        val cExp = TiffSample.mulChecked (cbw, cbh, "C plane size overflow")
                        val (yRaw, _) = TiffSample.decompressChunk {
                          compression = comp, order = #order r, predictor = #pred pg,
                          bpc = 8, chunkW = cw, chunkH = ch, chunkColors = 1,
                          fillOrder = #fillOrder pg, t4Options = #t4Options pg, t6Options = #t6Options pg,
                          expectedBytes = yExp,
                          rawChunk = readChunkFromSource (#src r, Vector.sub (offsVec, sIdx), c0)
                        }
                        val (cbRaw, _) = TiffSample.decompressChunk {
                          compression = comp, order = #order r, predictor = #pred pg,
                          bpc = 8, chunkW = cbw, chunkH = cbh, chunkColors = 1,
                          fillOrder = #fillOrder pg, t4Options = #t4Options pg, t6Options = #t6Options pg,
                          expectedBytes = cExp,
                          rawChunk = readChunkFromSource (#src r, Vector.sub (offsVec, cpp + sIdx), c1)
                        }
                        val (crRaw, _) = TiffSample.decompressChunk {
                          compression = comp, order = #order r, predictor = #pred pg,
                          bpc = 8, chunkW = cbw, chunkH = cbh, chunkColors = 1,
                          fillOrder = #fillOrder pg, t4Options = #t4Options pg, t6Options = #t6Options pg,
                          expectedBytes = cExp,
                          rawChunk = readChunkFromSource (#src r, Vector.sub (offsVec, 2 * cpp + sIdx), c2)
                        }
                      in
                        TiffSample.unpackYCbCrPlanarBandsSub {
                          dstBands = dstBands, dstW = rw,
                          yPlane = yRaw, cbPlane = cbRaw, crPlane = crRaw,
                          srcOffX = srcOffX, srcOffY = srcOffY,
                          dstOffX = dstOffX, dstOffY = dstOffY,
                          chunkW = cw, copyW = copyW, copyH = copyH,
                          sh = sh, sv = sv, lr = lr, lg = lg, lb = lb
                        }
                      end
                  end
              end
            else
              let
                val nPlanes = if planar then spp else 1
                val chunkColors = if planar then 1 else spp
                val rb = TiffSample.rowBytesChecked (cw, chunkColors, bpc)
                val expBytes = TiffSample.mulChecked (rb, ch, "chunk byte size overflow")
                fun loopP p =
                  if p >= nPlanes then ()
                  else
                    let
                      val cIdx = p * cpp + sIdx
                      val cnt = Vector.sub (cntsVec, cIdx)
                      val off = Vector.sub (offsVec, cIdx)
                    in
                      if cnt = 0 andalso off = 0 then
                        loopP (p + 1)
                      else
                        let
                          val rawChunk = readChunkFromSource (#src r, off, cnt)
                          val (raw, sampleOrder) = TiffSample.decompressChunk {
                            compression = comp, order = #order r, predictor = #pred pg,
                            bpc = bpc, chunkW = cw, chunkH = ch, chunkColors = chunkColors,
                            fillOrder = #fillOrder pg, t4Options = #t4Options pg, t6Options = #t6Options pg,
                            expectedBytes = expBytes, rawChunk = rawChunk
                          }
                        in
                          TiffSample.unpackBandsSubChunk {
                            dstBands = dstBands, dstW = rw, spp = spp, bpc = bpc,
                            sampleFormat = sf, planar = planar, planeIdx = p,
                            sampleOrder = sampleOrder, raw = raw,
                            srcOffX = srcOffX, srcOffY = srcOffY,
                            dstOffX = dstOffX, dstOffY = dstOffY,
                            chunkW = cw, copyW = copyW, copyH = copyH
                          };
                          loopP (p + 1)
                        end
                    end
              in
                loopP 0
              end

      val () =
        case #tileGeom pg of
          SOME {tileWidth = tw, tileHeight = th, tilesX, ...} =>
            let
              val tx0 = rx div tw
              val tx1 = (rx + rw - 1) div tw
              val ty0 = ry div th
              val ty1 = (ry + rh - 1) div th
              fun loopY ty =
                if ty > ty1 then ()
                else
                  let
                    val tileY0 = ty * th
                    val iy0 = Int.max (ry, tileY0)
                    val iy1 = Int.min (ry + rh, tileY0 + th)
                    val srcOffY = iy0 - tileY0
                    val dstOffY = iy0 - ry
                    val copyH = iy1 - iy0
                    fun loopX tx =
                      if tx > tx1 then ()
                      else
                        let
                          val tileX0 = tx * tw
                          val ix0 = Int.max (rx, tileX0)
                          val ix1 = Int.min (rx + rw, tileX0 + tw)
                          val srcOffX = ix0 - tileX0
                          val dstOffX = ix0 - rx
                          val copyW = ix1 - ix0
                        in
                          decodeSpatialChunk (ty * tilesX + tx, tw, th,
                                              srcOffX, srcOffY, dstOffX, dstOffY, copyW, copyH);
                          loopX (tx + 1)
                        end
                  in
                    loopX tx0;
                    loopY (ty + 1)
                  end
            in
              loopY ty0
            end
        | NONE =>
            let
              val rps = #rps pg
              val s0 = ry div rps
              val s1 = (ry + rh - 1) div rps
              fun loopS s =
                if s > s1 then ()
                else
                  let
                    val stripY0 = s * rps
                    val ch = Int.min (rps, ph - stripY0)
                    val iy0 = Int.max (ry, stripY0)
                    val iy1 = Int.min (ry + rh, stripY0 + ch)
                    val srcOffY = iy0 - stripY0
                    val dstOffY = iy0 - ry
                    val copyH = iy1 - iy0
                  in
                    decodeSpatialChunk (s, pw, ch, rx, srcOffY, 0, dstOffY, rw, copyH);
                    loopS (s + 1)
                  end
            in
              loopS s0
            end

      val frozen = Vector.map fromSampleBand (TiffSample.freezeBandArrays dstBands)
    in
      {
        width = rw,
        height = rh,
        samplesPerPixel = spp,
        planar = planar,
        bands = frozen
      }
    end

  fun tileRectFor (r : tiled_reader, pageIdx : int, tx : int, ty : int) : Image.rect =
    let
      val () =
        if !(#closed r) then
          TiffIfd.fail (TiffIfd.ETruncatedData, NONE, "tiled reader is closed")
        else ()
      val pg = getPage (r, pageIdx)
    in
      case #tileGeom pg of
        NONE =>
          TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                        "page " ^ Int.toString pageIdx ^ " is strip-based, not tiled")
      | SOME {tileWidth = tw, tileHeight = th, tilesX, tilesY} =>
          if tx < 0 orelse tx >= tilesX orelse ty < 0 orelse ty >= tilesY then
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "tile coordinates out of bounds")
          else
            let
              val x0 = tx * tw
              val y0 = ty * th
              val w = Int.min (tw, #width (#info pg) - x0)
              val h = Int.min (th, #height (#info pg) - y0)
            in
              {x = x0, y = y0, width = w, height = h}
            end
    end

  fun readTile (r : tiled_reader, pageIdx : int, tx : int, ty : int) : Image.t =
    wrap (fn () => decodeWindowImage (r, pageIdx, tileRectFor (r, pageIdx, tx, ty)))

  fun readTileBands (r : tiled_reader, pageIdx : int, tx : int, ty : int) : raw_bands =
    wrap (fn () => decodeWindowBands (r, pageIdx, tileRectFor (r, pageIdx, tx, ty)))

  fun readWindow (r : tiled_reader, pageIdx : int, rect : Image.rect) : Image.t =
    wrap (fn () => decodeWindowImage (r, pageIdx, rect))

  fun readWindowBands (r : tiled_reader, pageIdx : int, rect : Image.rect) : raw_bands =
    wrap (fn () => decodeWindowBands (r, pageIdx, rect))

  (* ---- Multi-IFD Tiled Writer (including COG IFDs-before-data) ---- *)

  type tiled_write_options = {
    byteOrder : Tiff.byte_order,
    bigTiff : bool,
    compression : Tiff.compression,
    predictor : Tiff.predictor,
    tileWidth : int,
    tileHeight : int,
    photometric : int,
    planar : bool,
    ifdsBeforeData : bool,
    dpi : {x : real, y : real} option,
    orientation : int option,
    exif : Exif.t option,
    icc : Icc.profile option,
    extraTags : Tiff.raw_tag list
  }

  type tiled_writer_page = {
    width : int,
    height : int,
    samplesPerPixel : int,
    bitsPerSample : int,
    sampleFormat : int,
    options : tiled_write_options,
    tileWidth : int,
    tileHeight : int,
    tilesX : int,
    tilesY : int,
    chunksPerPlane : int,
    numChunks : int,
    tileOffs : IntInf.int array,
    tileCnts : IntInf.int array,
    baseTags : Tiff.raw_tag list,
    exifSub : Tiff.raw_tag list option,
    interopSub : Tiff.raw_tag list option,
    gpsSub : Tiff.raw_tag list option,
    tileOffsetsFileOff : IntInf.int ref,
    tileByteCountsFileOff : IntInf.int ref
  }

  type tiled_writer = {
    sink : ByteSink.sink,
    closed : bool ref,
    order : Tiff.byte_order,
    bigTiff : bool,
    ifdsBeforeData : bool,
    filePos : IntInf.int ref,
    pages : tiled_writer_page vector
  }

  fun buildTiledPageSpec (order : Tiff.byte_order, bigTiff : bool, spec : {
        width : int, height : int, samplesPerPixel : int,
        bitsPerSample : int, sampleFormat : int, options : tiled_write_options
      }) : tiled_writer_page =
    let
      val w = #width spec
      val h = #height spec
      val spp = #samplesPerPixel spec
      val bps = #bitsPerSample spec
      val sf = #sampleFormat spec
      val opts = #options spec
      val tw = #tileWidth opts
      val th = #tileHeight opts
      val () =
        if w <= 0 orelse h <= 0 orelse spp <= 0 orelse tw <= 0 orelse th <= 0 then
          TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                        "TIFF dimensions, samplesPerPixel, and tile dimensions must be positive")
        else if spp > TiffSample.maxSamplesPerPixel then
          TiffIfd.fail (TiffIfd.ELimitExceeded, NONE,
                        "TIFF SamplesPerPixel exceeds maximum supported limit")
        else ()
      val () = TiffSample.validateBandSpec (bps, sf)
      val () =
        case #predictor opts of
          Tiff.PredNone => ()
        | Tiff.PredHorizontal =>
            if sf = 3 then
              TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                            "PredHorizontal is only valid for integer samples")
            else ()
        | Tiff.PredFloatingPoint =>
            if sf <> 3 then
              TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, NONE,
                            "PredFloatingPoint requires 32-bit or 64-bit float samples")
            else ()
      val () =
        case #compression opts of
          Tiff.Uncompressed => ()
        | Tiff.PackBits => ()
        | Tiff.Lzw => ()
        | Tiff.Deflate => ()
        | _ =>
            TiffIfd.fail (TiffIfd.EUnsupportedCompression, NONE,
                          "tiled writer supports Uncompressed, PackBits, Lzw, and Deflate")
      val () =
        case #orientation opts of
          NONE => ()
        | SOME n =>
            if n < 1 orelse n > 8 then
              TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "TIFF orientation must be in 1..8")
            else ()
      val tilesX = (w - 1) div tw + 1
      val tilesY = (h - 1) div th + 1
      val cpp = TiffSample.mulChecked (tilesX, tilesY, "tile count overflow")
      val planar = #planar opts
      val numChunks = if planar then TiffSample.mulChecked (cpp, spp, "planar tile count overflow") else cpp
      val () =
        if numChunks > Array.maxLen then
          TiffIfd.fail (TiffIfd.ELimitExceeded, NONE,
                        "TIFF tile chunk count exceeds maximum array length")
        else ()
      val skipExifIfd0 =
        let
          val base = [
            TiffIfd.tagImageWidth, TiffIfd.tagImageLength, TiffIfd.tagBitsPerSample,
            TiffIfd.tagCompression, TiffIfd.tagPhotometric, TiffIfd.tagFillOrder,
            TiffIfd.tagStripOffsets, TiffIfd.tagSamplesPerPixel, TiffIfd.tagRowsPerStrip,
            TiffIfd.tagStripByteCounts, TiffIfd.tagPlanarConfig, TiffIfd.tagT4Options,
            TiffIfd.tagT6Options, TiffIfd.tagPredictor, TiffIfd.tagColorMap,
            TiffIfd.tagTileWidth, TiffIfd.tagTileLength, TiffIfd.tagTileOffsets,
            TiffIfd.tagTileByteCounts, TiffIfd.tagExtraSamples, TiffIfd.tagSampleFormat,
            TiffIfd.tagJpegTables, TiffIfd.tagIccProfile, TiffIfd.tagExifIfd, TiffIfd.tagGpsIfd
          ]
          val s1 = if Option.isSome (#orientation opts) then TiffIfd.tagOrientation :: base else base
        in
          if Option.isSome (#dpi opts) then
            TiffIfd.tagXResolution :: TiffIfd.tagYResolution :: TiffIfd.tagResolutionUnit :: s1
          else s1
        end
      val (exifIfd0Tags, exifSub, interopSub, gpsSub) =
        case #exif opts of
          NONE => ([], NONE, NONE, NONE)
        | SOME ex =>
            let val r = TiffIfd.buildExifSubIfds (order, ex, skipExifIfd0)
            in (#ifd0Tags r, #exifSub r, #interopSub r, #gpsSub r) end
      val dpiTags =
        case #dpi opts of
          NONE => []
        | SOME {x, y} =>
            [TiffIfd.makeRationalTag (order, TiffIfd.tagXResolution, [TiffIfd.realToPositiveRational x]),
             TiffIfd.makeRationalTag (order, TiffIfd.tagYResolution, [TiffIfd.realToPositiveRational y]),
             TiffIfd.makeShortTag (order, TiffIfd.tagResolutionUnit, [2])]
      val oriTags =
        case #orientation opts of
          NONE => []
        | SOME n => [TiffIfd.makeShortTag (order, TiffIfd.tagOrientation, [n])]
      val iccTags =
        case #icc opts of
          NONE => []
        | SOME prof => [TiffIfd.makeUndefTag (TiffIfd.tagIccProfile, Icc.toBytes prof)]
      val extraSampleTags =
        if #photometric opts = 2 andalso spp = 4 then
          [TiffIfd.makeShortTag (order, TiffIfd.tagExtraSamples, [2])]
        else if #photometric opts = 2 andalso spp > 4 then
          [TiffIfd.makeShortTag (order, TiffIfd.tagExtraSamples, 2 :: List.tabulate (spp - 4, fn _ => 0))]
        else []
      val coreTags =
        [TiffIfd.makeLongTag (order, TiffIfd.tagImageWidth, [w]),
         TiffIfd.makeLongTag (order, TiffIfd.tagImageLength, [h]),
         TiffIfd.makeShortTag (order, TiffIfd.tagBitsPerSample, List.tabulate (spp, fn _ => bps)),
         TiffIfd.makeShortTag (order, TiffIfd.tagCompression,
                               [TiffSample.compressionToCode (toSampleCompression (#compression opts))]),
         TiffIfd.makeShortTag (order, TiffIfd.tagPhotometric, [#photometric opts]),
         TiffIfd.makeShortTag (order, TiffIfd.tagSamplesPerPixel, [spp]),
         TiffIfd.makeShortTag (order, TiffIfd.tagPlanarConfig, [if planar then 2 else 1]),
         TiffIfd.makeLongTag (order, TiffIfd.tagTileWidth, [tw]),
         TiffIfd.makeLongTag (order, TiffIfd.tagTileLength, [th])]
        @ (if #predictor opts <> Tiff.PredNone then
             [TiffIfd.makeShortTag (order, TiffIfd.tagPredictor,
                                    [TiffSample.predictorToCode (toSamplePredictor (#predictor opts))])]
           else [])
        @ (if sf <> 1 then
             [TiffIfd.makeShortTag (order, TiffIfd.tagSampleFormat, List.tabulate (spp, fn _ => sf))]
           else [])
        @ extraSampleTags
      val safeExtra =
        List.filter (fn (t : Tiff.raw_tag) =>
          not (TiffIfd.isStructuralTag (#tag t))
          andalso #tag t <> TiffIfd.tagExifIfd
          andalso #tag t <> TiffIfd.tagGpsIfd
          andalso #tag t <> TiffIfd.tagIccProfile) (#extraTags opts)
      val baseTags = safeExtra @ exifIfd0Tags @ dpiTags @ oriTags @ iccTags @ coreTags
      val z = IntInf.fromInt 0
    in
      {
        width = w, height = h, samplesPerPixel = spp, bitsPerSample = bps, sampleFormat = sf,
        options = opts, tileWidth = tw, tileHeight = th, tilesX = tilesX, tilesY = tilesY,
        chunksPerPlane = cpp, numChunks = numChunks,
        tileOffs = Array.array (numChunks, z),
        tileCnts = Array.array (numChunks, z),
        baseTags = baseTags,
        exifSub = exifSub, interopSub = interopSub, gpsSub = gpsSub,
        tileOffsetsFileOff = ref z,
        tileByteCountsFileOff = ref z
      }
    end

  fun emitTiledIfdsAt (sink : ByteSink.sink, order : Tiff.byte_order, bigTiff : bool,
                       startOff : IntInf.int, pages : tiled_writer_page vector) : IntInf.int =
    let
      val nPages = Vector.length pages
      fun layoutOne (idx : int, curOff : IntInf.int) =
        let
          val pg = Vector.sub (pages, idx)
          val rem = IntInf.mod (curOff, 2)
          val mainOff = if rem = 1 then curOff + 1 else curOff
          val offsList = Array.foldr (fn (x, acc) => x :: acc) [] (#tileOffs pg)
          val cntsList = Array.foldr (fn (x, acc) => x :: acc) [] (#tileCnts pg)
          val offTag = TiffIfd.makeOffsetInfTag (order, bigTiff, TiffIfd.tagTileOffsets, offsList)
          val cntTag = TiffIfd.makeOffsetInfTag (order, bigTiff, TiffIfd.tagTileByteCounts, cntsList)
          val hasInterop = Option.isSome (#interopSub pg)
          val hasExif = Option.isSome (#exifSub pg) orelse hasInterop
          val hasGps = Option.isSome (#gpsSub pg)
          val mainStub =
            [offTag, cntTag] @ #baseTags pg
            @ (if hasExif then [TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagExifIfd, 0)] else [])
            @ (if hasGps then [TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagGpsIfd, 0)] else [])
          val mainSorted0 = TiffIfd.sortAndValidateTags (bigTiff, mainStub)
          val mainSize = TiffIfd.ifdBlockSize (bigTiff, mainSorted0)
          val exifOff = mainOff + IntInf.fromInt mainSize
          val exifBase = Option.getOpt (#exifSub pg, [])
          val exifStub =
            if hasExif andalso hasInterop then
              TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagInteropIfd, 0) :: exifBase
            else exifBase
          val exifSize =
            if hasExif then TiffIfd.ifdBlockSize (bigTiff, TiffIfd.sortAndValidateTags (bigTiff, exifStub))
            else 0
          val interopOff = exifOff + IntInf.fromInt exifSize
          val interopTags = Option.getOpt (#interopSub pg, [])
          val interopSize =
            if hasInterop then TiffIfd.ifdBlockSize (bigTiff, TiffIfd.sortAndValidateTags (bigTiff, interopTags))
            else 0
          val gpsOff = interopOff + IntInf.fromInt interopSize
          val gpsTags = Option.getOpt (#gpsSub pg, [])
          val gpsSize =
            if hasGps then TiffIfd.ifdBlockSize (bigTiff, TiffIfd.sortAndValidateTags (bigTiff, gpsTags))
            else 0
          val endOff = gpsOff + IntInf.fromInt gpsSize
          val mainFinal =
            [offTag, cntTag] @ #baseTags pg
            @ (if hasExif then [TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagExifIfd, exifOff)] else [])
            @ (if hasGps then [TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagGpsIfd, gpsOff)] else [])
          val mainSorted = TiffIfd.sortAndValidateTags (bigTiff, mainFinal)
          val exifFinal =
            if hasExif andalso hasInterop then
              TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagInteropIfd, interopOff) :: exifBase
            else exifBase
          val locs = TiffIfd.locateIfdTagPayloads (bigTiff, mainOff, mainSorted)
          val () =
            (case List.find (fn (t, _) => t = TiffIfd.tagTileOffsets) locs of
               SOME (_, pOff) => #tileOffsetsFileOff pg := pOff
             | NONE => ();
             case List.find (fn (t, _) => t = TiffIfd.tagTileByteCounts) locs of
               SOME (_, pOff) => #tileByteCountsFileOff pg := pOff
             | NONE => ())
        in
          (pg, mainOff, mainSorted, hasExif, exifOff, exifFinal,
           hasInterop, interopOff, interopTags, hasGps, gpsOff, gpsTags, endOff)
        end

      fun buildPlans (idx, curOff, acc) =
        if idx >= nPages then (curOff, List.rev acc)
        else
          let val p = layoutOne (idx, curOff)
          in buildPlans (idx + 1, #13 p, p :: acc) end

      val (totalEnd, plans) = buildPlans (0, startOff, [])
      val () =
        if not bigTiff andalso totalEnd >= TiffIfd.w64ToInf (Word64.<< (0w1, 0w32)) then
          TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "Classic TIFF exceeds 4 GiB offset limit")
        else ()

      fun writePlans (_, []) = ()
        | writePlans (curPos, p :: rest) =
            let
              val mainOff = #2 p
              val () =
                if curPos < mainOff then
                  ByteSink.writeBytes (sink, Word8Vector.fromList [0w0])
                else ()
              val nextOff = case rest of [] => IntInf.fromInt 0 | q :: _ => #2 q
              val mainBlk = TiffIfd.writeStandaloneIfdBlockInf (order, bigTiff, mainOff, #3 p, nextOff)
              val () = ByteSink.writeBytes (sink, mainBlk)
              val () =
                if #4 p then
                  ByteSink.writeBytes (
                    sink, TiffIfd.writeStandaloneIfdBlockInf (order, bigTiff, #5 p, #6 p, 0))
                else ()
              val () =
                if #7 p then
                  ByteSink.writeBytes (
                    sink, TiffIfd.writeStandaloneIfdBlockInf (order, bigTiff, #8 p, #9 p, 0))
                else ()
              val () =
                if #10 p then
                  ByteSink.writeBytes (
                    sink, TiffIfd.writeStandaloneIfdBlockInf (order, bigTiff, #11 p, #12 p, 0))
                else ()
            in
              writePlans (#13 p, rest)
            end
    in
      writePlans (startOff, plans);
      totalEnd
    end

  fun openTiledWriterToSink {sink : ByteSink.sink, pages} : tiled_writer =
    wrap (fn () =>
      let
        val () =
          if List.null pages then
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "openTiledWriterToSink requires at least one page")
          else ()
        val firstOpts = #options (List.hd pages)
        val order = #byteOrder firstOpts
        val bigTiff = List.exists (fn p => #bigTiff (#options p)) pages
        val ifdsBeforeData = List.exists (fn p => #ifdsBeforeData (#options p)) pages
        val () =
          if not (ByteSink.isSeekable sink) then
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                          "tiled writer requires a seekable ByteSink")
          else ()
        val pageVec = Vector.fromList (List.map (fn p => buildTiledPageSpec (order, bigTiff, p)) pages)
        val hdrSize = if bigTiff then 16 else 8
        val hdr = Word8Array.array (hdrSize, 0w0)
        val () =
          case order of
            Tiff.LittleEndian => (Word8Array.update (hdr, 0, 0wx49); Word8Array.update (hdr, 1, 0wx49))
          | Tiff.BigEndian => (Word8Array.update (hdr, 0, 0wx4D); Word8Array.update (hdr, 1, 0wx4D))
        val () =
          if bigTiff then
            (TiffIfd.writeU16 (order, hdr, 2, 43);
             TiffIfd.writeU16 (order, hdr, 4, 8);
             TiffIfd.writeU16 (order, hdr, 6, 0);
             if ifdsBeforeData then
               TiffIfd.writeU64w (order, hdr, 8, Word64.fromInt hdrSize)
             else ())
          else
            (TiffIfd.writeU16 (order, hdr, 2, 42);
             if ifdsBeforeData then
               TiffIfd.writeU32w (order, hdr, 4, Word32.fromInt hdrSize)
             else ())
        val () = ByteSink.writeBytes (sink, Word8Array.vector hdr)
        val endPos =
          if ifdsBeforeData then
            emitTiledIfdsAt (sink, order, bigTiff, IntInf.fromInt hdrSize, pageVec)
          else
            IntInf.fromInt hdrSize
      in
        {
          sink = sink,
          closed = ref false,
          order = order,
          bigTiff = bigTiff,
          ifdsBeforeData = ifdsBeforeData,
          filePos = ref endPos,
          pages = pageVec
        }
      end)

  fun openTiledWriter {path : string, pages} : tiled_writer =
    wrap (fn () =>
      let
        val sink = ByteSink.toFile path
      in
        openTiledWriterToSink {sink = sink, pages = pages}
        handle e => (ByteSink.close sink handle _ => (); raise e)
      end)

  fun writeTileBands (w : tiled_writer, pageIdx : int, tx : int, ty : int, rb : raw_bands) : unit =
    wrap (fn () =>
      let
        val () =
          if !(#closed w) then
            TiffIfd.fail (TiffIfd.ETruncatedData, NONE, "tiled writer is closed")
          else ()
        val () =
          if pageIdx < 0 orelse pageIdx >= Vector.length (#pages w) then
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "tiled writer page index out of bounds")
          else ()
        val pg = Vector.sub (#pages w, pageIdx)
        val () =
          if tx < 0 orelse tx >= #tilesX pg orelse ty < 0 orelse ty >= #tilesY pg then
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "tiled writer tile coordinates out of bounds")
          else ()
        val tw = #tileWidth pg
        val th = #tileHeight pg
        val validW = Int.min (tw, #width pg - tx * tw)
        val validH = Int.min (th, #height pg - ty * th)
        val bw = #width rb
        val bh = #height rb
        val () =
          if not ((bw = tw andalso bh = th) orelse (bw = validW andalso bh = validH)) then
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                          "tile dimensions do not match page tileWidth/tileHeight or edge tile")
          else if #samplesPerPixel rb <> #samplesPerPixel pg then
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                          "raw_bands samplesPerPixel does not match page specification")
          else ()
        val opts = #options pg
        val chunks = TiffSample.packAndCompressTile {
          order = #order w,
          compression = toSampleCompression (#compression opts),
          predictor = toSamplePredictor (#predictor opts),
          planar = #planar opts,
          tileW = tw, tileH = th,
          spp = #samplesPerPixel pg, bpc = #bitsPerSample pg, sampleFormat = #sampleFormat pg,
          srcW = bw, srcH = bh,
          bands = Vector.map toSampleBand (#bands rb)
        }
        val spatialIdx = ty * #tilesX pg + tx
        val cpp = #chunksPerPlane pg
        fun writeChunk (pIdx : int, chunk : Word8Vector.vector) : unit =
          let
            val pos0 = !(#filePos w)
            val () =
              if IntInf.mod (pos0, 2) = 1 then
                (ByteSink.writeBytes (#sink w, Word8Vector.fromList [0w0]);
                 #filePos w := pos0 + 1)
              else ()
            val off = !(#filePos w)
            val cnt = Word8Vector.length chunk
            val () =
              if not (#bigTiff w) andalso off + IntInf.fromInt cnt >= TiffIfd.w64ToInf (Word64.<< (0w1, 0w32)) then
                TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "Classic TIFF exceeds 4 GiB offset limit")
              else ()
            val cIdx = pIdx * cpp + spatialIdx
          in
            ByteSink.writeBytes (#sink w, chunk);
            #filePos w := off + IntInf.fromInt cnt;
            Array.update (#tileOffs pg, cIdx, off);
            Array.update (#tileCnts pg, cIdx, IntInf.fromInt cnt)
          end
        fun loopChunks (_, []) = ()
          | loopChunks (pIdx, c :: cs) = (writeChunk (pIdx, c); loopChunks (pIdx + 1, cs))
      in
        loopChunks (0, chunks)
      end)

  fun imageToRawBands (img : Image.t, spp : int, bps : int, sf : int, photometric : int) : raw_bands =
    let
      val w = Image.width img
      val h = Image.height img
      val n = w * h
      val lay0 = Image.layout img
      val workImg =
        case lay0 of
          Image.Bgra8 => ImageConvert.convertWith {
            layout = Image.Rgba8, colorSpace = Image.colorSpace img,
            alpha = Image.alphaMode img, intent = Icc.RelativeColorimetric,
            dither = ImageConvert.RoundNearest
          } img
        | Image.Indexed8 _ => ImageConvert.convertWith {
            layout = Image.Rgba8, colorSpace = Image.SRgb,
            alpha = Image.alphaMode img, intent = Icc.RelativeColorimetric,
            dither = ImageConvert.RoundNearest
          } img
        | _ => img
      val lay = Image.layout workImg
      val {bytes = srcVec, offset = sOff, pitch = sPitch} = Image.rawBytes workImg
      val bpp = Image.bytesPerPixel lay
      val isGray = (photometric = 0 orelse photometric = 1)
      val bands =
        if sf = 3 andalso bps = 32 andalso lay = Image.Float32x4 then
          let
            val chans = if isGray andalso spp = 2 then [0, 3] else List.tabulate (spp, fn i => i)
          in
            Vector.fromList (List.map (fn ch =>
              BandF32 (Vector.tabulate (n, fn i =>
                let
                  val x = i mod w
                  val y = i div w
                  val v = BinaryFloat.getF32LE (srcVec, sOff + y * sPitch + x * 16 + ch * 4)
                in
                  if photometric = 0 andalso ch = 0 then 1.0 - v else v
                end))) chans)
          end
        else if sf = 3 andalso bps = 64 andalso lay = Image.Float64x4 then
          let
            val chans = if isGray andalso spp = 2 then [0, 3] else List.tabulate (spp, fn i => i)
          in
            Vector.fromList (List.map (fn ch =>
              BandF64 (Vector.tabulate (n, fn i =>
                let
                  val x = i mod w
                  val y = i div w
                  val v = BinaryFloat.getF64LE (srcVec, sOff + y * sPitch + x * 32 + ch * 8)
                in
                  if photometric = 0 andalso ch = 0 then 1.0 - v else v
                end))) chans)
          end
        else if sf = 1 andalso bps = 8 andalso (lay = Image.Gray8 orelse lay = Image.GrayAlpha8
                orelse lay = Image.Rgb8 orelse lay = Image.Rgba8 orelse lay = Image.Cmyk8)
                andalso Image.channelCount lay = spp then
          Vector.tabulate (spp, fn ch =>
            BandU8 (Word8Vector.tabulate (n, fn i =>
              let
                val x = i mod w
                val y = i div w
                val v = Word8Vector.sub (srcVec, sOff + y * sPitch + x * bpp + ch)
              in
                if photometric = 0 andalso ch = 0 then Word8.fromInt (255 - Word8.toInt v) else v
              end)))
        else if sf = 1 andalso bps = 16 andalso (lay = Image.Gray16 orelse lay = Image.GrayAlpha16
                orelse lay = Image.Rgb16 orelse lay = Image.Rgba16 orelse lay = Image.Cmyk16)
                andalso Image.channelCount lay = spp then
          Vector.tabulate (spp, fn ch =>
            BandU16 (Vector.tabulate (n, fn i =>
              let
                val x = i mod w
                val y = i div w
                val v = Binary.getU16LE (srcVec, sOff + y * sPitch + x * bpp + ch * 2)
              in
                if photometric = 0 andalso ch = 0 then 65535 - v else v
              end)))
        else
          TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                        "writeTile Image.t layout is incompatible with page sample format/depth/channels")
    in
      {width = w, height = h, samplesPerPixel = spp, planar = false, bands = bands}
    end

  fun writeTile (w : tiled_writer, pageIdx : int, tx : int, ty : int, img : Image.t) : unit =
    wrap (fn () =>
      let
        val () =
          if !(#closed w) then
            TiffIfd.fail (TiffIfd.ETruncatedData, NONE, "tiled writer is closed")
          else ()
        val () =
          if pageIdx < 0 orelse pageIdx >= Vector.length (#pages w) then
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "tiled writer page index out of bounds")
          else ()
        val pg = Vector.sub (#pages w, pageIdx)
        val spp = #samplesPerPixel pg
        val () =
          if spp > 4 then
            TiffIfd.fail (TiffIfd.EInvalidIfd, NONE,
                          "writeTile requires samplesPerPixel <= 4; use writeTileBands")
          else ()
        val rb = imageToRawBands (img, spp, #bitsPerSample pg, #sampleFormat pg, #photometric (#options pg))
      in
        writeTileBands (w, pageIdx, tx, ty, rb)
      end)

  fun closeTiledWriter (w : tiled_writer) : unit =
    if !(#closed w) then ()
    else
      (#closed w := true;
       (wrap (fn () =>
          let
            val order = #order w
            val bigTiff = #bigTiff w
          in
            if #ifdsBeforeData w then
              Vector.app (fn pg =>
                let
                  val offsList = Array.foldr (fn (x, acc) => x :: acc) [] (#tileOffs pg)
                  val cntsList = Array.foldr (fn (x, acc) => x :: acc) [] (#tileCnts pg)
                  val offTag = TiffIfd.makeOffsetInfTag (order, bigTiff, TiffIfd.tagTileOffsets, offsList)
                  val cntTag = TiffIfd.makeOffsetInfTag (order, bigTiff, TiffIfd.tagTileByteCounts, cntsList)
                in
                  ByteSink.patchAt (#sink w, !(#tileOffsetsFileOff pg), Word8VectorSlice.full (#bytes offTag));
                  ByteSink.patchAt (#sink w, !(#tileByteCountsFileOff pg), Word8VectorSlice.full (#bytes cntTag))
                end) (#pages w)
            else
              let
                val pos0 = !(#filePos w)
                val ifdStart = if IntInf.mod (pos0, 2) = 1 then pos0 + 1 else pos0
                val () =
                  if ifdStart > pos0 then
                    ByteSink.writeBytes (#sink w, Word8Vector.fromList [0w0])
                  else ()
                val _ = emitTiledIfdsAt (#sink w, order, bigTiff, ifdStart, #pages w)
                val ptrBytes =
                  if bigTiff then
                    let val a = Word8Array.array (8, 0w0)
                    in TiffIfd.writeU64w (order, a, 0, TiffIfd.infToW64 ifdStart); Word8Array.vector a end
                  else
                    let val a = Word8Array.array (4, 0w0)
                    in TiffIfd.writeU32w (order, a, 0, Word32.fromLargeInt ifdStart); Word8Array.vector a end
              in
                ByteSink.patchAt (#sink w, if bigTiff then 8 else 4, Word8VectorSlice.full ptrBytes)
              end;
            ByteSink.close (#sink w)
          end))
        handle e => (ByteSink.close (#sink w) handle _ => (); raise e))
end
