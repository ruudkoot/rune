(* Constant-memory strip-streaming TIFF 6.0 and BigTIFF reader and writer. *)

(* Implements: TIFF_STREAM *)
structure TiffStream :> TIFF_STREAM =
struct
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
        curStrip : int ref
      }

  type reader = reader_impl

  fun openReader (lim : Tiff.limits) (path : string) : reader =
    wrap (fn () =>
      let
        val src = ByteSource.fromFile path
      in
        (let
           val {order, bigTiff, headerSize, fileSize, ifds} =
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
             maxMetadataBytes = #maxMetadataBytes lim
           }
           val dpiOpt = TiffIfd.readDpi (order, tags)
         in
           if #tiled info orelse #planar info orelse photo = 6 then
             let
               val () = ByteSource.close src handle _ => ()
               val doc = Tiff.decodeDocumentFileWithLimits lim path
               val p0 = Vector.sub (#pages doc, 0)
               val rps = Int.min (64, h)
               val numStrips = (h + rps - 1) div rps
             in
               FallbackReader {
                 order = #byteOrder doc,
                 info = #info p0,
                 exif = #exif p0,
                 icc = #icc p0,
                 dpi = #dpi p0,
                 img = #image p0,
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
               val numStrips = (h + rps - 1) div rps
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
                  case #compression info of
                    Tiff.Jpeg =>
                      let
                        val jImg = TiffSample.decodeJpegChunk {
                          tablesOpt = #jpegTablesOpt s,
                          rawChunk = rawChunk,
                          photometric = #photometric info,
                          planar = false,
                          chunkW = w,
                          chunkH = ch,
                          maxMetaBytes = 16777216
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
        if not (#bigTiff opts) andalso stripOff >= TiffIfd.w64ToInf (Word64.<< (0w1, 0w32)) then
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
      val rowBytes = #width w * Image.bytesPerPixel (#layout w)
      val stripBytes = target * rowBytes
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
            val mainFinal =
              baseTags
              @ (if hasExif then [TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagExifIfd, exifOff)] else [])
              @ (if hasGps then [TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagGpsIfd, gpsOff)] else [])
            val exifFinal =
              if hasExif andalso hasInterop then
                TiffIfd.makeIfdPtrInfTag (order, bigTiff, TiffIfd.tagInteropIfd, interopOff) :: exifBase
              else exifBase
            val () =
              if not bigTiff andalso mainOff + IntInf.fromInt mainSize >= TiffIfd.w64ToInf (Word64.<< (0w1, 0w32)) then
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
end
