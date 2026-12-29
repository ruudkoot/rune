(* Multi-page TIFF 6.0 and 64-bit BigTIFF image reader, header inspector,
   writer, and tag-preserving modifier over lib/image (docs/plans/lib/pdf.md, M2). *)

(* Implements: TIFF *)
structure Tiff :> TIFF =
struct
  datatype byte_order = datatype TiffIfd.byte_order
  datatype compression = datatype TiffSample.compression
  datatype predictor = datatype TiffSample.predictor
  datatype storage = datatype TiffSample.storage
  datatype band_data = datatype TiffSample.band_data

  type raw_bands = TiffSample.raw_bands

  type raw_tag = TiffIfd.raw_tag
  type page_info = TiffSample.page_info

  type page = {
    image : Image.t,
    info : page_info,
    exif : Exif.t option,
    icc : Icc.profile option,
    dpi : {x : real, y : real} option,
    rawTags : raw_tag list
  }

  type document = {
    byteOrder : byte_order,
    bigTiff : bool,
    pages : page vector
  }

  type limits = {
    maxWidth : int,
    maxHeight : int,
    maxPixels : int,
    maxPages : int,
    maxMetadataBytes : int
  }

  type encode_options = {
    byteOrder : byte_order,
    bigTiff : bool,
    compression : compression,
    predictor : predictor,
    storage : storage,
    jpegQuality : int,
    dpi : {x : real, y : real} option,
    orientation : int option,
    exif : Exif.t option,
    icc : Icc.profile option,
    extraTags : raw_tag list
  }

  type metadata = {
    dpi : {x : real, y : real} option,
    orientation : int option,
    exif : Exif.t option,
    icc : Icc.profile option,
    extraTags : raw_tag list
  }

  datatype error_code =
      InvalidHeader
    | InvalidIfd
    | CyclicIfd
    | MissingRequiredTag
    | UnsupportedCompression
    | UnsupportedLegacyJpeg6
    | UnsupportedPhotometric
    | UnsupportedBitDepth
    | DecompressionFailed
    | LimitExceeded
    | TruncatedData

  exception TiffError of {code : error_code, offset : int option, message : string}

  fun mapErr (k : TiffIfd.err_kind) : error_code =
    case k of
      TiffIfd.EInvalidHeader => InvalidHeader
    | TiffIfd.EInvalidIfd => InvalidIfd
    | TiffIfd.ECyclicIfd => CyclicIfd
    | TiffIfd.EMissingRequiredTag => MissingRequiredTag
    | TiffIfd.EUnsupportedCompression => UnsupportedCompression
    | TiffIfd.EUnsupportedLegacyJpeg6 => UnsupportedLegacyJpeg6
    | TiffIfd.EUnsupportedPhotometric => UnsupportedPhotometric
    | TiffIfd.EUnsupportedBitDepth => UnsupportedBitDepth
    | TiffIfd.EDecompressionFailed => DecompressionFailed
    | TiffIfd.ELimitExceeded => LimitExceeded
    | TiffIfd.ETruncatedData => TruncatedData

  fun wrap (f : unit -> 'a) : 'a =
    f ()
    handle TiffIfd.InternalError (k, off, msg) =>
             raise TiffError {code = mapErr k, offset = off, message = msg}
         | Image.ImageError {message, ...} =>
             raise TiffError {code = InvalidIfd, offset = NONE, message = message}

  (* ---- Defaults ---- *)

  val defaultLimits : limits = {
    maxWidth = 65535,
    maxHeight = 65535,
    maxPixels = 67108864,
    maxPages = 1024,
    maxMetadataBytes = 16777216
  }

  val defaultEncodeOptions : encode_options = {
    byteOrder = LittleEndian,
    bigTiff = false,
    compression = Deflate,
    predictor = PredNone,
    storage = Strips 64,
    jpegQuality = 85,
    dpi = NONE,
    orientation = NONE,
    exif = NONE,
    icc = NONE,
    extraTags = []
  }

  (* ---- Header inspection helpers ---- *)

  val requireUInt = TiffSample.requireUInt
  val optUInt = TiffSample.optUInt
  val inspectPageInfo = TiffSample.inspectPageInfo

  fun inspectHeaders (bytes : Word8Vector.vector) : page_info vector =
    wrap (fn () =>
      let
        val {order, ifds, ...} =
          TiffIfd.parseAllIfds (bytes, #maxPages defaultLimits, #maxMetadataBytes defaultLimits)
      in
        Vector.map (fn ifd => inspectPageInfo (order, #tags ifd)) ifds
      end)

  (* ---- Full page decoding ---- *)

  fun decodeSinglePage {
        order : byte_order,
        bigTiff : bool,
        headerSize : int,
        bytes : Word8Vector.vector,
        ifd : TiffIfd.parsed_ifd,
        lim : limits,
        visitedRef : IntSet.set ref,
        metaBytesRef : int ref
      } : page =
    let
      val tags = #tags ifd
      val info = inspectPageInfo (order, tags)
      val w = #width info
      val h = #height info
      val spp = #samplesPerPixel info
      val bpsVec = #bitsPerSample info
      val sf = #sampleFormat info
      val photo = #photometric info
      val comp = #compression info
      val planar = #planar info
      val tiled = #tiled info

      (* Enforce pre-allocation dimension and pixel bounds BEFORE allocating buffers *)
      val () =
        if #maxWidth lim <= 0 orelse w > #maxWidth lim then
          TiffIfd.fail (TiffIfd.ELimitExceeded, SOME (#offset ifd),
                        "TIFF width " ^ Int.toString w ^ " exceeds maxWidth limit")
        else if #maxHeight lim <= 0 orelse h > #maxHeight lim then
          TiffIfd.fail (TiffIfd.ELimitExceeded, SOME (#offset ifd),
                        "TIFF height " ^ Int.toString h ^ " exceeds maxHeight limit")
        else if #maxPixels lim <= 0 orelse w > #maxPixels lim div h then
          TiffIfd.fail (TiffIfd.ELimitExceeded, SOME (#offset ifd),
                        "TIFF pixel count exceeds maxPixels limit")
        else ()

      val bpc = Vector.sub (bpsVec, 0)
      val () =
        if Vector.exists (fn b => b <> bpc) bpsVec then
          TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, SOME (#offset ifd),
                        "unequal BitsPerSample values across channels are unsupported")
        else ()

      val predCode = optUInt (order, tags, TiffIfd.tagPredictor, 1)
      val pred = TiffSample.predictorFromCode predCode
      val fillOrder = optUInt (order, tags, TiffIfd.tagFillOrder, 1)
      val () =
        if fillOrder <> 1 andalso fillOrder <> 2 then
          TiffIfd.fail (TiffIfd.EInvalidIfd, SOME (#offset ifd),
                        "invalid FillOrder " ^ Int.toString fillOrder)
        else ()
      val t4Options = optUInt (order, tags, TiffIfd.tagT4Options, 0)
      val t6Options = optUInt (order, tags, TiffIfd.tagT6Options, 0)
      val extraSamples =
        case TiffIfd.findTag (tags, TiffIfd.tagExtraSamples) of
          NONE => []
        | SOME rt => TiffIfd.readUIntList (order, rt, 65535)

      val iccOpt =
        case TiffIfd.findTag (tags, TiffIfd.tagIccProfile) of
          NONE => NONE
        | SOME rt =>
            ((SOME (Icc.parse (#bytes rt)))
             handle Icc.IccError _ => NONE)

      (* Use a per-page copy of visitedRef so sub-IFDs detect cycles into any main page
         or within themselves without colliding across pages. *)
      val pageVisited = ref (!visitedRef)
      val exifOpt = TiffIfd.parseExifFromIfd {
        order = order, bigTiff = bigTiff, headerSize = headerSize,
        bytes = bytes, mainTags = tags, visitedRef = pageVisited,
        metaBytesRef = metaBytesRef, maxMetadataBytes = #maxMetadataBytes lim
      }

      val dpiOpt = TiffIfd.readDpi (order, tags)

      val rawTags =
        List.filter (fn (t : raw_tag) =>
          not (TiffIfd.isStructuralTag (#tag t))
          andalso not (TiffIfd.isDedicatedMetadataTag (#tag t))
          andalso #tag t <> TiffIfd.tagJpegTables) tags

      val {layout, colorSpace, alpha, paletteOpt} = TiffSample.resolveDecodeTarget {
        order = order, tags = tags, photometric = photo,
        spp = spp, bpc = bpc, sampleFormat = sf,
        extraSamples = extraSamples, iccOpt = iccOpt
      }

      (* Validate strip/tile geometry and bounds BEFORE allocating pixel buffer *)
      val fileLen = Word8Vector.length bytes

      fun readOffsetTable (tagId : int, name : string) : int vector =
        case TiffIfd.findTag (tags, tagId) of
          NONE => TiffIfd.fail (TiffIfd.EMissingRequiredTag, SOME (#offset ifd),
                                "missing required TIFF tag " ^ name)
        | SOME rt => Vector.fromList (TiffIfd.readUIntList (order, rt, TiffIfd.maxIntVal))

      val (offsVec, cntsVec, chunksPerPlane, rps, tw, th, tilesX) =
        if tiled then
          let
            val tileW = requireUInt (order, tags, TiffIfd.tagTileWidth, "TileWidth")
            val tileH = requireUInt (order, tags, TiffIfd.tagTileLength, "TileLength")
            val () =
              if tileW <= 0 orelse tileH <= 0 then
                TiffIfd.fail (TiffIfd.EInvalidIfd, SOME (#offset ifd),
                              "TileWidth and TileLength must be positive")
              else if tileW > #maxWidth lim orelse tileH > #maxHeight lim
                      orelse tileW > #maxPixels lim div tileH then
                TiffIfd.fail (TiffIfd.ELimitExceeded, SOME (#offset ifd),
                              "TIFF tile dimensions exceed configured limits")
              else ()
            val tx = (w - 1) div tileW + 1
            val ty = (h - 1) div tileH + 1
            val cpp = TiffSample.mulChecked (tx, ty, "tile count overflow")
            val offs = readOffsetTable (TiffIfd.tagTileOffsets, "TileOffsets")
            val cnts = readOffsetTable (TiffIfd.tagTileByteCounts, "TileByteCounts")
          in
            (offs, cnts, cpp, 0, tileW, tileH, tx)
          end
        else
          let
            val rawRps = optUInt (order, tags, TiffIfd.tagRowsPerStrip, h)
            val () =
              if rawRps <= 0 then
                TiffIfd.fail (TiffIfd.EInvalidIfd, SOME (#offset ifd),
                              "RowsPerStrip must be positive")
              else ()
            val effRps = Int.min (rawRps, h)
            val sppStrips = (h - 1) div effRps + 1
            val offs = readOffsetTable (TiffIfd.tagStripOffsets, "StripOffsets")
            val cnts = readOffsetTable (TiffIfd.tagStripByteCounts, "StripByteCounts")
          in
            (offs, cnts, sppStrips, effRps, 0, 0, 1)
          end

      val expectedChunks =
        if planar then TiffSample.mulChecked (chunksPerPlane, spp, "planar chunk count overflow")
        else chunksPerPlane

      val () =
        if Vector.length offsVec < expectedChunks orelse Vector.length cntsVec < expectedChunks then
          TiffIfd.fail (TiffIfd.ETruncatedData, SOME (#offset ifd),
                        "strip/tile offset or byte-count table shorter than expected")
        else ()

      fun checkChunkBounds i =
        if i >= expectedChunks then ()
        else
          let
            val off = Vector.sub (offsVec, i)
            val cnt = Vector.sub (cntsVec, i)
          in
            if cnt < 0 then
              TiffIfd.fail (TiffIfd.EInvalidIfd, SOME (#offset ifd), "negative strip/tile byte count")
            else if cnt > 0 then
              if off < headerSize then
                TiffIfd.fail (TiffIfd.EInvalidIfd, SOME off, "strip/tile offset points inside header")
              else if off > fileLen orelse cnt > fileLen - off then
                TiffIfd.fail (TiffIfd.ETruncatedData, SOME off, "strip/tile data truncated beyond EOF")
              else checkChunkBounds (i + 1)
            else checkChunkBounds (i + 1)
          end
      val () = checkChunkBounds 0

      fun getChunkBytes (idx : int) : Word8Vector.vector =
        let
          val off = Vector.sub (offsVec, idx)
          val cnt = Vector.sub (cntsVec, idx)
        in
          if cnt = 0 then Word8Vector.fromList []
          else TiffIfd.sliceBytes (bytes, off, cnt)
        end

      fun chunkGeom (spatialIdx : int) : {x0 : int, y0 : int, cw : int, ch : int, copyW : int, copyH : int} =
        if tiled then
          let
            val tx = spatialIdx mod tilesX
            val ty = spatialIdx div tilesX
            val x0 = tx * tw
            val y0 = ty * th
          in
            {x0 = x0, y0 = y0, cw = tw, ch = th,
             copyW = Int.min (tw, w - x0), copyH = Int.min (th, h - y0)}
          end
        else
          let
            val y0 = spatialIdx * rps
            val ch = Int.min (rps, h - y0)
          in
            {x0 = 0, y0 = y0, cw = w, ch = ch, copyW = w, copyH = ch}
          end

      (* Allocate destination pixel buffer *)
      val () =
        if IntInf.> (
             IntInf.* (IntInf.fromInt (Image.bytesPerPixel layout),
                       IntInf.* (IntInf.fromInt w, IntInf.fromInt h)),
             IntInf.fromInt Word8Array.maxLen) then
          TiffIfd.fail (TiffIfd.ELimitExceeded, SOME (#offset ifd),
                        "TIFF image buffer size exceeds maximum array length")
        else ()
      val buf = Image.Buffer.create {
        width = w, height = h, layout = layout,
        colorSpace = colorSpace, alpha = alpha
      }
      val () =
        case layout of
          Image.Float32x4 => TiffSample.initFloatBufferAlpha (buf, false)
        | Image.Float64x4 => TiffSample.initFloatBufferAlpha (buf, true)
        | _ => ()

      (* Decode all strips / tiles *)
      val () =
        case comp of
          Jpeg =>
            let
              val () =
                if bpc <> 8 orelse sf <> 1 then
                  TiffIfd.fail (TiffIfd.EUnsupportedBitDepth, SOME (#offset ifd),
                                "JPEG-in-TIFF requires 8-bit unsigned samples")
                else ()
              val tablesOpt = Option.map #bytes (TiffIfd.findTag (tags, TiffIfd.tagJpegTables))
              val nPlanes = if planar then spp else 1
              fun loopPlane p =
                if p >= nPlanes then ()
                else
                  let
                    fun loopS s =
                      if s >= chunksPerPlane then ()
                      else
                        let
                          val {x0, y0, cw, ch, copyW, copyH} = chunkGeom s
                          val cIdx = p * chunksPerPlane + s
                          val isSparse = tiled andalso Vector.sub (cntsVec, cIdx) = 0
                                         andalso Vector.sub (offsVec, cIdx) = 0
                        in
                          if isSparse then
                            loopS (s + 1)
                          else
                            let
                              val jImg = TiffSample.decodeJpegChunk {
                                tablesOpt = tablesOpt,
                                rawChunk = getChunkBytes cIdx,
                                photometric = photo,
                                planar = planar,
                                chunkW = cw,
                                chunkH = ch,
                                maxMetaBytes = #maxMetadataBytes lim
                              }
                            in
                              TiffSample.blitJpegChunk {
                                buf = buf, dstLayout = layout, photometric = photo,
                                planar = planar, planeIdx = p, jImg = jImg,
                                x0 = x0, y0 = y0, copyW = copyW, copyH = copyH
                              };
                              loopS (s + 1)
                            end
                        end
                  in
                    loopS 0;
                    loopPlane (p + 1)
                  end
            in
              loopPlane 0
            end
        | _ =>
            if photo = 6 then
              (* Non-JPEG YCbCr (TIFF 6.0 section 21) *)
              let
                val (sh, sv) =
                  case TiffIfd.findTag (tags, TiffIfd.tagYCbCrSubSampling) of
                    NONE => (2, 2)
                  | SOME rt =>
                      (case TiffIfd.readUIntList (order, rt, 65535) of
                         a :: b :: _ =>
                           if (a = 1 orelse a = 2 orelse a = 4)
                              andalso (b = 1 orelse b = 2 orelse b = 4) then (a, b)
                           else TiffIfd.fail (TiffIfd.EInvalidIfd, SOME (#offset ifd),
                                              "invalid YCbCrSubSampling factors")
                       | _ => (2, 2))
                val (lr, lg, lb) =
                  case TiffIfd.findTag (tags, TiffIfd.tagYCbCrCoefficients) of
                    NONE => (0.299, 0.587, 0.114)
                  | SOME rt =>
                      (case TiffIfd.readRationalList (order, rt) of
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
                if not planar then
                  let
                    fun loopS s =
                      if s >= chunksPerPlane then ()
                      else if tiled andalso Vector.sub (cntsVec, s) = 0
                              andalso Vector.sub (offsVec, s) = 0 then
                        loopS (s + 1)
                      else
                        let
                          val {x0, y0, cw, ch, copyW, copyH} = chunkGeom s
                          val bx = (cw - 1) div sh + 1
                          val by = (ch - 1) div sv + 1
                          val expBytes =
                            TiffSample.mulChecked (
                              TiffSample.mulChecked (bx, by, "YCbCr block count overflow"),
                              sh * sv + 2, "YCbCr strip byte overflow")
                          val (raw, _) = TiffSample.decompressChunk {
                            compression = comp, order = order,
                            predictor = if sh = 1 andalso sv = 1 then pred else PredNone,
                            bpc = 8, chunkW = cw, chunkH = ch, chunkColors = 3,
                            fillOrder = fillOrder, t4Options = t4Options, t6Options = t6Options,
                            expectedBytes = expBytes, rawChunk = getChunkBytes s
                          }
                        in
                          TiffSample.unpackYCbCrChunky {
                            buf = buf, raw = raw, x0 = x0, y0 = y0,
                            chunkW = cw, chunkH = ch, copyW = copyW, copyH = copyH,
                            sh = sh, sv = sv, lr = lr, lg = lg, lb = lb
                          };
                          loopS (s + 1)
                        end
                  in loopS 0 end
                else
                  let
                    fun loopS s =
                      if s >= chunksPerPlane then ()
                      else if tiled
                              andalso Vector.sub (cntsVec, s) = 0
                              andalso Vector.sub (cntsVec, chunksPerPlane + s) = 0
                              andalso Vector.sub (cntsVec, 2 * chunksPerPlane + s) = 0
                              andalso Vector.sub (offsVec, s) = 0
                              andalso Vector.sub (offsVec, chunksPerPlane + s) = 0
                              andalso Vector.sub (offsVec, 2 * chunksPerPlane + s) = 0 then
                        loopS (s + 1)
                      else
                        let
                          val {x0, y0, cw, ch, copyW, copyH} = chunkGeom s
                          val cbw = (cw - 1) div sh + 1
                          val cbh = (ch - 1) div sv + 1
                          val yExp = TiffSample.mulChecked (cw, ch, "Y plane size overflow")
                          val cExp = TiffSample.mulChecked (cbw, cbh, "C plane size overflow")
                          val (yRaw, _) = TiffSample.decompressChunk {
                            compression = comp, order = order, predictor = pred,
                            bpc = 8, chunkW = cw, chunkH = ch, chunkColors = 1,
                            fillOrder = fillOrder, t4Options = t4Options, t6Options = t6Options,
                            expectedBytes = yExp, rawChunk = getChunkBytes s
                          }
                          val (cbRaw, _) = TiffSample.decompressChunk {
                            compression = comp, order = order, predictor = pred,
                            bpc = 8, chunkW = cbw, chunkH = cbh, chunkColors = 1,
                            fillOrder = fillOrder, t4Options = t4Options, t6Options = t6Options,
                            expectedBytes = cExp, rawChunk = getChunkBytes (chunksPerPlane + s)
                          }
                          val (crRaw, _) = TiffSample.decompressChunk {
                            compression = comp, order = order, predictor = pred,
                            bpc = 8, chunkW = cbw, chunkH = cbh, chunkColors = 1,
                            fillOrder = fillOrder, t4Options = t4Options, t6Options = t6Options,
                            expectedBytes = cExp, rawChunk = getChunkBytes (2 * chunksPerPlane + s)
                          }
                        in
                          TiffSample.unpackYCbCrPlanar {
                            buf = buf, yPlane = yRaw, cbPlane = cbRaw, crPlane = crRaw,
                            x0 = x0, y0 = y0, chunkW = cw, copyW = copyW, copyH = copyH,
                            sh = sh, sv = sv, lr = lr, lg = lg, lb = lb
                          };
                          loopS (s + 1)
                        end
                  in loopS 0 end
              end
            else
              let
                val nPlanes = if planar then spp else 1
                val chunkColors = if planar then 1 else spp
                fun loopPlane p =
                  if p >= nPlanes then ()
                  else
                    let
                      fun loopS s =
                        if s >= chunksPerPlane then ()
                        else
                          let
                            val {x0, y0, cw, ch, copyW, copyH} = chunkGeom s
                            val rb = TiffSample.rowBytesChecked (cw, chunkColors, bpc)
                            val expBytes = TiffSample.mulChecked (rb, ch, "chunk byte size overflow")
                            val cIdx = p * chunksPerPlane + s
                            val isSparse = tiled andalso Vector.sub (cntsVec, cIdx) = 0
                                           andalso Vector.sub (offsVec, cIdx) = 0
                          in
                            if isSparse then
                              loopS (s + 1)
                            else
                              let
                                val (raw, sampleOrder) = TiffSample.decompressChunk {
                                  compression = comp, order = order, predictor = pred,
                                  bpc = bpc, chunkW = cw, chunkH = ch, chunkColors = chunkColors,
                                  fillOrder = fillOrder, t4Options = t4Options, t6Options = t6Options,
                                  expectedBytes = expBytes, rawChunk = getChunkBytes cIdx
                                }
                              in
                                TiffSample.unpackGenericChunk {
                                  buf = buf, layout = layout, paletteOpt = paletteOpt,
                                  photometric = photo, spp = spp, bpc = bpc, sampleFormat = sf,
                                  planar = planar, planeIdx = p, sampleOrder = sampleOrder,
                                  raw = raw, x0 = x0, y0 = y0, chunkW = cw,
                                  copyW = copyW, copyH = copyH
                                };
                                loopS (s + 1)
                              end
                          end
                    in
                      loopS 0;
                      loopPlane (p + 1)
                    end
              in
                loopPlane 0
              end
    in
      {
        image = Image.Buffer.snapshot buf,
        info = info,
        exif = exifOpt,
        icc = iccOpt,
        dpi = dpiOpt,
        rawTags = rawTags
      }
    end

  fun decodeDocumentWithLimits (lim : limits) (bytes : Word8Vector.vector) : document =
    wrap (fn () =>
      let
        val {order, bigTiff, headerSize, ifds, visitedRef, metaBytesRef} =
          TiffIfd.parseAllIfds (bytes, #maxPages lim, #maxMetadataBytes lim)
        val pages = Vector.map (fn ifd =>
          decodeSinglePage {
            order = order, bigTiff = bigTiff, headerSize = headerSize,
            bytes = bytes, ifd = ifd, lim = lim,
            visitedRef = visitedRef, metaBytesRef = metaBytesRef
          }) ifds
      in
        {byteOrder = order, bigTiff = bigTiff, pages = pages}
      end)

  fun decodeDocument (bytes : Word8Vector.vector) : document =
    decodeDocumentWithLimits defaultLimits bytes

  fun decodeWithLimits (lim : limits) (bytes : Word8Vector.vector) : Image.t =
    wrap (fn () =>
      let
        val {order, bigTiff, headerSize, ifd, visitedRef, metaBytesRef} =
          TiffIfd.parseFirstIfd (bytes, #maxPages lim, #maxMetadataBytes lim)
        val page = decodeSinglePage {
          order = order, bigTiff = bigTiff, headerSize = headerSize,
          bytes = bytes, ifd = ifd, lim = lim,
          visitedRef = visitedRef, metaBytesRef = metaBytesRef
        }
      in
        #image page
      end)

  fun decode (bytes : Word8Vector.vector) : Image.t =
    decodeWithLimits defaultLimits bytes

  (* ---- O(1) Fast-Path Raw Bilevel CCITT Group 4 Extraction ---- *)

  fun extractRawBilevelG4 (bytes : Word8Vector.vector) : {
        width : int, height : int, blackIs1 : bool, data : Word8Vector.vector
      } option =
    let
      fun tryExtract () =
        let
          val {order, headerSize, ifd, ...} =
            TiffIfd.parseFirstIfd (bytes, 1, #maxMetadataBytes defaultLimits)
          val tags = #tags ifd
          val info = inspectPageInfo (order, tags)
        in
          if #tiled info orelse #planar info
             orelse #compression info <> CcittGroup4
             orelse #samplesPerPixel info <> 1
             orelse #sampleFormat info <> 1
             orelse Vector.sub (#bitsPerSample info, 0) <> 1
             orelse (#photometric info <> 0 andalso #photometric info <> 1) then
            NONE
          else
            let
              val fillOrder = optUInt (order, tags, TiffIfd.tagFillOrder, 1)
              val pred = optUInt (order, tags, TiffIfd.tagPredictor, 1)
              val t6 = optUInt (order, tags, TiffIfd.tagT6Options, 0)
              val rps = optUInt (order, tags, TiffIfd.tagRowsPerStrip, #height info)
            in
              if fillOrder <> 1 orelse pred <> 1
                 orelse ((t6 div 2) mod 2 <> 0)
                 orelse rps < #height info then
                NONE
              else
                case (TiffIfd.findTag (tags, TiffIfd.tagStripOffsets),
                      TiffIfd.findTag (tags, TiffIfd.tagStripByteCounts)) of
                  (SOME offTag, SOME cntTag) =>
                    (case (TiffIfd.readUIntList (order, offTag, TiffIfd.maxIntVal),
                           TiffIfd.readUIntList (order, cntTag, TiffIfd.maxIntVal)) of
                       ([off], [cnt]) =>
                         let val len = Word8Vector.length bytes
                         in
                           if off >= headerSize andalso cnt > 0 andalso off <= len - cnt then
                             SOME {
                               width = #width info,
                               height = #height info,
                               blackIs1 = (#photometric info = 1),
                               data = TiffIfd.sliceBytes (bytes, off, cnt)
                             }
                           else NONE
                         end
                     | _ => NONE)
                | _ => NONE
            end
        end
    in
      tryExtract ()
      handle TiffIfd.InternalError _ => NONE
    end

  (* ---- Encoding ---- *)

  fun buildPageWrite (order : byte_order, bigTiff : bool, opts : encode_options, img : Image.t)
      : TiffIfd.page_write =
    let
      val w = Image.width img
      val h = Image.height img
      val enc = TiffSample.encodePageChunks {
        img = img,
        order = order,
        compression = #compression opts,
        predictor = #predictor opts,
        storage = #storage opts,
        jpegQuality = #jpegQuality opts
      }

      val () =
        case #orientation opts of
          NONE => ()
        | SOME n =>
            if n < 1 orelse n > 8 then
              TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "TIFF orientation must be in 1..8")
            else ()

      val chunkSizes = List.map Word8Vector.length (#chunks enc)

      val autoIccOpt =
        case #icc opts of
          SOME p => SOME p
        | NONE =>
            (case Image.colorSpace img of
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
          val s2 =
            if Option.isSome (#dpi opts) then
              TiffIfd.tagXResolution :: TiffIfd.tagYResolution :: TiffIfd.tagResolutionUnit :: s1
            else s1
        in
          s2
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
            let
              val rx = TiffIfd.realToPositiveRational x
              val ry = TiffIfd.realToPositiveRational y
            in
              [TiffIfd.makeRationalTag (order, TiffIfd.tagXResolution, [rx]),
               TiffIfd.makeRationalTag (order, TiffIfd.tagYResolution, [ry]),
               TiffIfd.makeShortTag (order, TiffIfd.tagResolutionUnit, [2])]
            end

      val oriTags =
        case #orientation opts of
          NONE => []
        | SOME n => [TiffIfd.makeShortTag (order, TiffIfd.tagOrientation, [n])]

      val iccTags =
        case autoIccOpt of
          NONE => []
        | SOME prof => [TiffIfd.makeUndefTag (TiffIfd.tagIccProfile, Icc.toBytes prof)]

      val storageTags =
        if #tiled enc then
          [TiffIfd.makeLongTag (order, TiffIfd.tagTileWidth, [#tileWidth enc]),
           TiffIfd.makeLongTag (order, TiffIfd.tagTileLength, [#tileHeight enc]),
           TiffIfd.makeOffsetTag (order, bigTiff, TiffIfd.tagTileByteCounts, chunkSizes)]
        else
          [TiffIfd.makeLongTag (order, TiffIfd.tagRowsPerStrip, [#rowsPerStrip enc]),
           TiffIfd.makeOffsetTag (order, bigTiff, TiffIfd.tagStripByteCounts, chunkSizes)]

      val coreTags =
        [TiffIfd.makeLongTag (order, TiffIfd.tagImageWidth, [w]),
         TiffIfd.makeLongTag (order, TiffIfd.tagImageLength, [h]),
         TiffIfd.makeShortTag (order, TiffIfd.tagBitsPerSample,
                               List.tabulate (#spp enc, fn _ => #bps enc)),
         TiffIfd.makeShortTag (order, TiffIfd.tagCompression,
                               [TiffSample.compressionToCode (#compression opts)]),
         TiffIfd.makeShortTag (order, TiffIfd.tagPhotometric, [#photometric enc]),
         TiffIfd.makeShortTag (order, TiffIfd.tagSamplesPerPixel, [#spp enc]),
         TiffIfd.makeShortTag (order, TiffIfd.tagPlanarConfig, [1])]
        @ storageTags
        @ (if #effectivePredictor enc <> PredNone then
             [TiffIfd.makeShortTag (order, TiffIfd.tagPredictor,
                                    [TiffSample.predictorToCode (#effectivePredictor enc)])]
           else [])
        @ (if #sampleFormat enc <> 1 then
             [TiffIfd.makeShortTag (order, TiffIfd.tagSampleFormat,
                                    List.tabulate (#spp enc, fn _ => #sampleFormat enc))]
           else [])
        @ (if not (List.null (#extraSamples enc)) then
             [TiffIfd.makeShortTag (order, TiffIfd.tagExtraSamples, #extraSamples enc)]
           else [])
        @ (case #colorMapOpt enc of SOME t => [t] | NONE => [])
        @ (#ycbcrTags enc)
        @ (#faxTags enc)

      (* Filter out any extraTags that collide with structural/sub-IFD pointers,
         then append coreTags last so structural/explicit metadata always wins. *)
      val safeExtraTags =
        List.filter (fn (t : raw_tag) =>
          not (TiffIfd.isStructuralTag (#tag t))
          andalso #tag t <> TiffIfd.tagExifIfd
          andalso #tag t <> TiffIfd.tagGpsIfd
          andalso #tag t <> TiffIfd.tagIccProfile) (#extraTags opts)

      val allTags = safeExtraTags @ exifIfd0Tags @ dpiTags @ oriTags @ iccTags @ coreTags
    in
      {
        tags = allTags,
        chunkOffsetsTag = if #tiled enc then TiffIfd.tagTileOffsets else TiffIfd.tagStripOffsets,
        chunks = #chunks enc,
        exifSub = exifSub,
        interopSub = interopSub,
        gpsSub = gpsSub
      }
    end

  fun encodeDocument (pages : (encode_options * Image.t) list) : Word8Vector.vector =
    wrap (fn () =>
      case pages of
        [] => TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "encodeDocument requires at least one page")
      | (firstOpts, _) :: _ =>
          let
            val order = #byteOrder firstOpts
            val bigTiff = List.exists (fn (o', _) => #bigTiff o') pages
            val writes = List.map (fn (o', img) => buildPageWrite (order, bigTiff, o', img)) pages
          in
            TiffIfd.writeDocument (order, bigTiff, writes)
          end)

  fun encodeWith (opts : encode_options) (img : Image.t) : Word8Vector.vector =
    encodeDocument [(opts, img)]

  fun encode (img : Image.t) : Word8Vector.vector =
    encodeWith defaultEncodeOptions img

  (* ---- File I/O and lossless metadata editing ---- *)

  fun inspectHeadersFile (path : string) : page_info vector =
    wrap (fn () =>
      let
        val src = ByteSource.fromFile path
        val res =
          (let
             val {order, ifds, ...} =
               TiffIfd.parseAllIfdsFromSource (
                 src, #maxPages defaultLimits, #maxMetadataBytes defaultLimits)
           in
             Vector.map (fn ifd => inspectPageInfo (order, #tags ifd)) ifds
           end)
          handle e => (ByteSource.close src handle _ => (); raise e)
        val () = ByteSource.close src handle _ => ()
      in
        res
      end)

  val maxTiffFileCap : IntInf.int = IntInf.fromInt (256 * 1024 * 1024)

  fun maxTiffBytesFor (lim : limits) : IntInf.int =
    let
      val pages = Int.min (16, Int.max (1, #maxPages lim))
      val pxBytes = IntInf.* (IntInf.* (IntInf.fromInt (Int.max (0, #maxPixels lim)), IntInf.fromInt 16), IntInf.fromInt pages)
      val meta = IntInf.fromInt (Int.max (0, #maxMetadataBytes lim))
    in
      IntInf.min (maxTiffFileCap, IntInf.+ (pxBytes, IntInf.+ (meta, IntInf.fromInt 65536)))
    end

  fun readTiffBounded (cap : IntInf.int, path : string) : Word8Vector.vector =
    wrap (fn () =>
      FileIo.readBytesBounded (cap, path)
      handle FileIo.FileTooLarge _ =>
        TiffIfd.fail (TiffIfd.ELimitExceeded, NONE, "TIFF file exceeds bounded size limit: " ^ path))

  fun decodeFileWithLimits (lim : limits) (path : string) : Image.t =
    decodeWithLimits lim (readTiffBounded (maxTiffBytesFor lim, path))

  fun decodeFile (path : string) : Image.t =
    decodeFileWithLimits defaultLimits path

  fun decodeDocumentFileWithLimits (lim : limits) (path : string) : document =
    decodeDocumentWithLimits lim (readTiffBounded (maxTiffBytesFor lim, path))

  fun decodeDocumentFile (path : string) : document =
    decodeDocumentFileWithLimits defaultLimits path

  fun writeFileWith (opts : encode_options) (path : string) (img : Image.t) : unit =
    FileIo.writeBytes (path, encodeWith opts img)

  fun writeFile (path : string) (img : Image.t) : unit =
    writeFileWith defaultEncodeOptions path img

  fun writeAtomicWith (opts : encode_options) (path : string) (img : Image.t) : unit =
    FileIo.writeBytesAtomic (path, encodeWith opts img)

  fun writeAtomic (path : string) (img : Image.t) : unit =
    writeAtomicWith defaultEncodeOptions path img

  fun writeDocumentFile (path : string) (pages : (encode_options * Image.t) list) : unit =
    FileIo.writeBytes (path, encodeDocument pages)

  fun writeDocumentAtomic (path : string) (pages : (encode_options * Image.t) list) : unit =
    FileIo.writeBytesAtomic (path, encodeDocument pages)

  fun updateMetadata (f : metadata -> metadata) (bytes : Word8Vector.vector) : Word8Vector.vector =
    wrap (fn () =>
      let
        val lim = defaultLimits
        val fileLen = Word8Vector.length bytes
        val {order, bigTiff, headerSize, ifds, visitedRef, metaBytesRef} =
          TiffIfd.parseAllIfds (bytes, #maxPages lim, #maxMetadataBytes lim)
        val nPages = Vector.length ifds
        val totalChunkBytes : IntInf.int ref = ref 0
        fun buildOne idx =
          let
            val ifd = Vector.sub (ifds, idx)
            val tags = #tags ifd
            val tiled =
              Option.isSome (TiffIfd.findTag (tags, TiffIfd.tagTileWidth))
              orelse Option.isSome (TiffIfd.findTag (tags, TiffIfd.tagTileLength))
            val offsTag = if tiled then TiffIfd.tagTileOffsets else TiffIfd.tagStripOffsets
            val cntsTag = if tiled then TiffIfd.tagTileByteCounts else TiffIfd.tagStripByteCounts
            fun readList tagId name =
              case TiffIfd.findTag (tags, tagId) of
                NONE => TiffIfd.fail (TiffIfd.EMissingRequiredTag, SOME (#offset ifd),
                                      "missing required TIFF tag " ^ name)
              | SOME rt => TiffIfd.readUIntList (order, rt, TiffIfd.maxIntVal)
            val offs = readList offsTag (if tiled then "TileOffsets" else "StripOffsets")
            val cnts = readList cntsTag (if tiled then "TileByteCounts" else "StripByteCounts")
            val () =
              if List.length offs <> List.length cnts then
                TiffIfd.fail (TiffIfd.EInvalidIfd, SOME (#offset ifd),
                              "strip/tile offsets and byte counts length mismatch")
              else ()
            val chunks = ListPair.map (fn (off, cnt) =>
              if cnt < 0 then
                TiffIfd.fail (TiffIfd.EInvalidIfd, SOME off, "negative TIFF strip/tile byte count")
              else if cnt = 0 then
                if off = 0 orelse (off >= headerSize andalso off <= fileLen) then
                  Word8Vector.fromList []
                else
                  TiffIfd.fail (TiffIfd.EInvalidIfd, SOME off, "TIFF strip/tile offset points inside header")
              else if off < headerSize then
                TiffIfd.fail (TiffIfd.EInvalidIfd, SOME off, "TIFF strip/tile offset points inside header")
              else if off > fileLen orelse cnt > fileLen - off then
                TiffIfd.fail (TiffIfd.ETruncatedData, SOME off, "TIFF strip/tile extends out of bounds")
              else
                let
                  val nextTotal = IntInf.+ (!totalChunkBytes, IntInf.fromInt cnt)
                  val () =
                    if IntInf.> (nextTotal, maxTiffFileCap) then
                      TiffIfd.fail (TiffIfd.ELimitExceeded, SOME off,
                                    "TIFF strip/tile payload sum exceeds bounded size limit")
                    else
                      totalChunkBytes := nextTotal
                in
                  TiffIfd.sliceBytes (bytes, off, cnt)
                end) (offs, cnts)
            val ori =
              case TiffIfd.findTag (tags, TiffIfd.tagOrientation) of
                NONE => NONE
              | SOME rt =>
                  (case TiffIfd.readUIntOne (order, rt, 65535) of
                     SOME n => if n >= 1 andalso n <= 8 then SOME n else NONE
                   | NONE => NONE)
            val icc =
              case TiffIfd.findTag (tags, TiffIfd.tagIccProfile) of
                NONE => NONE
              | SOME rt => ((SOME (Icc.parse (#bytes rt))) handle Icc.IccError _ => NONE)
            val pageVisited = ref (!visitedRef)
            val exif = TiffIfd.parseExifFromIfd {
              order = order, bigTiff = bigTiff, headerSize = headerSize,
              bytes = bytes, mainTags = tags, visitedRef = pageVisited,
              metaBytesRef = metaBytesRef, maxMetadataBytes = #maxMetadataBytes lim
            }
            val dpi = TiffIfd.readDpi (order, tags)
            val extra =
              List.filter (fn (t : raw_tag) =>
                not (TiffIfd.isStructuralTag (#tag t))
                andalso not (TiffIfd.isDedicatedMetadataTag (#tag t))
                andalso #tag t <> TiffIfd.tagJpegTables) tags
            val m0 : metadata = {
              dpi = dpi,
              orientation = ori,
              exif = exif,
              icc = icc,
              extraTags = extra
            }
            val m1 = if idx = 0 then f m0 else m0
            val () =
              case #orientation m1 of
                NONE => ()
              | SOME n =>
                  if n < 1 orelse n > 8 then
                    TiffIfd.fail (TiffIfd.EInvalidIfd, NONE, "TIFF orientation must be in 1..8")
                  else ()
            val structural =
              List.filter (fn (t : raw_tag) =>
                (TiffIfd.isStructuralTag (#tag t) orelse #tag t = TiffIfd.tagJpegTables)
                andalso #tag t <> TiffIfd.tagOrientation
                andalso #tag t <> TiffIfd.tagStripOffsets
                andalso #tag t <> TiffIfd.tagTileOffsets) tags
            val (exifIfd0Tags, exifSub, interopSub, gpsSub) =
              case #exif m1 of
                NONE => ([], NONE, NONE, NONE)
              | SOME ex =>
                  let
                    val skipIfd0 = [
                      TiffIfd.tagImageWidth, TiffIfd.tagImageLength, TiffIfd.tagBitsPerSample,
                      TiffIfd.tagCompression, TiffIfd.tagPhotometric, TiffIfd.tagFillOrder,
                      TiffIfd.tagStripOffsets, TiffIfd.tagOrientation, TiffIfd.tagSamplesPerPixel,
                      TiffIfd.tagRowsPerStrip, TiffIfd.tagStripByteCounts,
                      TiffIfd.tagXResolution, TiffIfd.tagYResolution, TiffIfd.tagPlanarConfig,
                      TiffIfd.tagT4Options, TiffIfd.tagT6Options, TiffIfd.tagResolutionUnit,
                      TiffIfd.tagPredictor, TiffIfd.tagColorMap, TiffIfd.tagTileWidth,
                      TiffIfd.tagTileLength, TiffIfd.tagTileOffsets, TiffIfd.tagTileByteCounts,
                      TiffIfd.tagExtraSamples, TiffIfd.tagSampleFormat, TiffIfd.tagJpegTables,
                      TiffIfd.tagIccProfile, TiffIfd.tagExifIfd, TiffIfd.tagGpsIfd
                    ]
                    val r = TiffIfd.buildExifSubIfds (order, ex, skipIfd0)
                  in
                    (#ifd0Tags r, #exifSub r, #interopSub r, #gpsSub r)
                  end
            val dpiTags =
              case #dpi m1 of
                NONE => []
              | SOME {x, y} =>
                  [TiffIfd.makeRationalTag (order, TiffIfd.tagXResolution, [TiffIfd.realToPositiveRational x]),
                   TiffIfd.makeRationalTag (order, TiffIfd.tagYResolution, [TiffIfd.realToPositiveRational y]),
                   TiffIfd.makeShortTag (order, TiffIfd.tagResolutionUnit, [2])]
            val oriTags =
              case #orientation m1 of
                NONE => []
              | SOME n => [TiffIfd.makeShortTag (order, TiffIfd.tagOrientation, [n])]
            val iccTags =
              case #icc m1 of
                NONE => []
              | SOME prof => [TiffIfd.makeUndefTag (TiffIfd.tagIccProfile, Icc.toBytes prof)]
            val safeExtra =
              List.filter (fn (t : raw_tag) =>
                not (TiffIfd.isStructuralTag (#tag t))
                andalso #tag t <> TiffIfd.tagExifIfd
                andalso #tag t <> TiffIfd.tagGpsIfd
                andalso #tag t <> TiffIfd.tagIccProfile) (#extraTags m1)
          in
            {
              tags = safeExtra @ exifIfd0Tags @ dpiTags @ oriTags @ iccTags @ structural,
              chunkOffsetsTag = offsTag,
              chunks = chunks,
              exifSub = exifSub,
              interopSub = interopSub,
              gpsSub = gpsSub
            }
          end
        val pageWrites = List.tabulate (nPages, buildOne)
      in
        TiffIfd.writeDocument (order, bigTiff, pageWrites)
      end)

  fun updateMetadataFile (f : metadata -> metadata) (path : string) : unit =
    FileIo.writeBytes (path, updateMetadata f (readTiffBounded (maxTiffFileCap, path)))

  fun updateMetadataAtomic (f : metadata -> metadata) (path : string) : unit =
    FileIo.writeBytesAtomic (path, updateMetadata f (readTiffBounded (maxTiffFileCap, path)))
end
