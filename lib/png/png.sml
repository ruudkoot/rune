(* W3C PNG Third Edition and APNG reader, header inspector, metadata codec,
   and writer (docs/plans/lib/image.md, M5-M6). *)

(* Implements: PNG *)
structure Png :> PNG =
struct
  datatype filter_strategy = datatype PngChunks.filter_strategy
  datatype dispose_op = datatype PngChunks.dispose_op
  datatype blend_op = datatype PngChunks.blend_op
  datatype background = datatype PngChunks.background
  datatype transparency_key = datatype PngChunks.transparency_key
  datatype error_code = datatype PngChunks.error_code
  exception PngError = PngChunks.PngError

  type cicp = PngChunks.cicp
  type mdcv = PngChunks.mdcv
  type clli = PngChunks.clli
  type text_chunk = PngChunks.text_chunk
  type phys = PngChunks.phys
  type time_stamp = PngChunks.time_stamp
  type sbit = PngChunks.sbit
  type frame_control = PngChunks.frame_control
  type raw_chunk = PngChunks.raw_chunk
  type metadata = PngChunks.metadata
  type animation = PngApng.animation
  type header_info = PngChunks.header_info
  type document = PngApng.document
  type limits = PngChunks.limits
  type encode_options = PngChunks.encode_options

  val defaultLimits = PngChunks.defaultLimits
  val defaultMetadata = PngChunks.defaultMetadata
  val defaultEncodeOptions = PngChunks.defaultEncodeOptions

  (* ---- PNG-3 Color-Space Precedence (PNG-3 section 11.3.2) ---- *)

  val resolveColorSpace = PngAdam7.resolveColorSpace

  (* ---- Decoding ---- *)

  val inspectHeader = PngChunks.inspectHeader

  fun decodeParsedDefault (parsed : PngChunks.parsed_stream) =
    let
      val hdr = #header parsed
      val meta = #metadata parsed
      val (layout, alpha, numPlte) = PngAdam7.decodeLayoutAndAlpha {
        colorType = #colorType hdr,
        bitDepth = #bitDepth hdr,
        plte = #plte parsed,
        trnsPalette = #trnsPalette parsed,
        trnsKey = #trnsKey meta
      }
      val cs = resolveColorSpace (#colorType hdr, layout, meta)
      val zdata = PngChunks.concatSlices (#idatChunks parsed)
      val exact = PngAdam7.expectedUnfilteredBytes (
        #width hdr, #height hdr, #colorType hdr, #bitDepth hdr, #interlaced hdr)
      val inflated = PngChunks.inflateBounded (exact, zdata, NONE)
      val img = PngAdam7.decodeInflated {
        width = #width hdr,
        height = #height hdr,
        colorType = #colorType hdr,
        bitDepth = #bitDepth hdr,
        interlaced = #interlaced hdr,
        layout = layout,
        colorSpace = cs,
        alpha = alpha,
        trnsKey = #trnsKey meta,
        numPlteEntries = numPlte,
        inflated = inflated
      }
    in
      (img, layout, cs, alpha, numPlte)
    end

  fun decodeWithLimits (lim : limits) (bytes : Word8Vector.vector) : Image.t =
    let
      val parsed = PngChunks.parseStream (lim, bytes)
      val (img, _, _, _, _) = decodeParsedDefault parsed
    in
      img
    end

  fun decode (bytes : Word8Vector.vector) : Image.t =
    decodeWithLimits defaultLimits bytes

  fun decodeDocumentWithLimits (lim : limits) (bytes : Word8Vector.vector) : document =
    let
      val parsed = PngChunks.parseStream (lim, bytes)
      val (img, layout, cs, alpha, numPlte) = decodeParsedDefault parsed
      val animOpt = PngApng.decodeAnimation {
        parsed = parsed,
        defaultImg = img,
        layout = layout,
        colorSpace = cs,
        alpha = alpha,
        numPlteEntries = numPlte
      }
    in
      {
        header = #header parsed,
        image = img,
        metadata = #metadata parsed,
        animation = animOpt
      }
    end

  fun decodeDocument (bytes : Word8Vector.vector) : document =
    decodeDocumentWithLimits defaultLimits bytes

  val coalesceAnimation = PngApng.coalesceAnimation

  (* ---- Encoding helpers ---- *)

  val normalizeForPng = PngAdam7.normalizeForPng

  fun buildHeaderAndMetaChunks (
    opts : encode_options,
    img : Image.t,
    ct : int,
    bd : int
  ) : Word8Vector.vector list =
    PngAdam7.buildHeaderAndMetaChunksFromSpec {
      opts = opts,
      width = Image.width img,
      height = Image.height img,
      layout = Image.layout img,
      colorSpace = Image.colorSpace img,
      colorType = ct,
      bitDepth = bd
    }

  fun encodeWith (opts : encode_options) (img : Image.t) : Word8Vector.vector =
    let
      val (normImg, ct, bd) = normalizeForPng img
      val prefix = buildHeaderAndMetaChunks (opts, normImg, ct, bd)
      val filtered = PngAdam7.encodeImageToFiltered {
        img = normImg,
        colorType = ct,
        bitDepth = bd,
        interlace = #interlace opts,
        filter = #filter opts
      }
      val zdata = Zlib.compress (#compression opts) filtered
      val idats = PngChunks.splitIdatChunks zdata
    in
      Word8Vector.concat (prefix @ idats @ [PngChunks.makeIendChunk ()])
    end

  fun encode (img : Image.t) : Word8Vector.vector =
    encodeWith defaultEncodeOptions img

  (* ---- APNG encoding ---- *)

  fun vecEqual (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
    in
      n = Word8Vector.length b andalso
      let
        fun loop i =
          if i >= n then true
          else if Word8Vector.sub (a, i) <> Word8Vector.sub (b, i) then false
          else loop (i + 1)
      in
        loop 0
      end
    end

  fun sameLayout (l1 : Image.pixel_layout, l2 : Image.pixel_layout) : bool =
    case (l1, l2) of
      (Image.Gray8, Image.Gray8) => true
    | (Image.GrayAlpha8, Image.GrayAlpha8) => true
    | (Image.Rgb8, Image.Rgb8) => true
    | (Image.Rgba8, Image.Rgba8) => true
    | (Image.Indexed8 p1, Image.Indexed8 p2) => vecEqual (p1, p2)
    | (Image.Gray16, Image.Gray16) => true
    | (Image.GrayAlpha16, Image.GrayAlpha16) => true
    | (Image.Rgb16, Image.Rgb16) => true
    | (Image.Rgba16, Image.Rgba16) => true
    | _ => false

  fun encodeAnimation (opts : encode_options)
      {numPlays : int,
       trimSubRects : bool,
       frames : {delayNum : int, delayDen : int, image : Image.t} vector}
      : Word8Vector.vector =
    let
      val n = Vector.length frames
      val () =
        if n < 1 then
          PngChunks.fail (PngChunks.InvalidApng, NONE, "encodeAnimation requires at least 1 frame")
        else if numPlays < 0 orelse numPlays > 2147483647 then
          PngChunks.fail (PngChunks.InvalidApng, NONE, "encodeAnimation numPlays out of range")
        else ()
      val firstImg = #image (Vector.sub (frames, 0))
      val w = Image.width firstImg
      val h = Image.height firstImg
      val () =
        Vector.appi (fn (i, f) =>
          let
            val im = #image f
            val dn = #delayNum f
            val dd = #delayDen f
          in
            if Image.width im <> w orelse Image.height im <> h then
              PngChunks.fail (PngChunks.InvalidApng, NONE,
                              "APNG frame " ^ Int.toString i ^ " dimensions do not match frame 0")
            else if dn < 0 orelse dn > 65535 orelse dd < 0 orelse dd > 65535 then
              PngChunks.fail (PngChunks.InvalidApng, NONE,
                              "APNG frame " ^ Int.toString i ^ " delay values must be in 0..65535")
            else ()
          end) frames

      val normPairs = Vector.map (fn f => normalizeForPng (#image f)) frames
      val (img0, ct0, bd0) = Vector.sub (normPairs, 0)
      val lay0 = Image.layout img0
      val allSameLayout =
        Vector.all (fn (im, _, _) => sameLayout (Image.layout im, lay0)) normPairs

      val (commonImages, ct, bd) =
        if allSameLayout then
          let
            val cs0 = Image.colorSpace img0
            val am0 = Image.alphaMode img0
            val intent0 = PngAdam7.intentOf cs0
            val aligned =
              Vector.mapi (fn (i, (im, _, _)) =>
                if i = 0 then im
                else
                  ImageConvert.convertWith {
                    layout = lay0,
                    colorSpace = cs0,
                    alpha = am0,
                    intent = intent0,
                    dither = ImageConvert.RoundNearest
                  } im) normPairs
          in
            (aligned, ct0, bd0)
          end
        else
          let
            val any16 = Vector.exists (fn (_, _, b) => b = 16) normPairs
            val targetLay = if any16 then Image.Rgba16 else Image.Rgba8
            val targetCt = 6
            val targetBd = if any16 then 16 else 8
            val cs0 = Image.colorSpace img0
            val targetCs =
              if Image.isCompatibleColorSpace (targetLay, cs0) then cs0
              else Image.SRgb
            val intent0 = PngAdam7.intentOf targetCs
            val aligned =
              Vector.map (fn (im, _, _) =>
                ImageConvert.convertWith {
                  layout = targetLay,
                  colorSpace = targetCs,
                  alpha = Image.Unassociated,
                  intent = intent0,
                  dither = ImageConvert.RoundNearest
                } im) normPairs
          in
            (aligned, targetCt, targetBd)
          end

      val frame0Img = Vector.sub (commonImages, 0)
      val prefix = buildHeaderAndMetaChunks (opts, frame0Img, ct, bd)
      val actlChunk = PngChunks.makeActlChunk (n, numPlays)
      val f0Spec = Vector.sub (frames, 0)
      val fctl0 = PngChunks.makeFctlChunk {
        seqNum = 0,
        width = w,
        height = h,
        xOffset = 0,
        yOffset = 0,
        delayNum = #delayNum f0Spec,
        delayDen = #delayDen f0Spec,
        dispose = DisposeNone,
        blend = BlendSource
      }
      val filt0 = PngAdam7.encodeImageToFiltered {
        img = frame0Img,
        colorType = ct,
        bitDepth = bd,
        interlace = #interlace opts,
        filter = #filter opts
      }
      val z0 = Zlib.compress (#compression opts) filt0
      val idats = PngChunks.splitIdatChunks z0

      fun buildSubsequent (i : int, seq : int, acc : Word8Vector.vector list)
          : Word8Vector.vector list =
        if i >= n then List.rev acc
        else
          let
            val prevImg = Vector.sub (commonImages, i - 1)
            val curImg = Vector.sub (commonImages, i)
            val fSpec = Vector.sub (frames, i)
            val (r, subImg) =
              if trimSubRects then
                let val rect = PngApng.findDirtyRect (prevImg, curImg)
                in (rect, Image.crop (curImg, rect)) end
              else
                ({x = 0, y = 0, width = w, height = h}, curImg)
            val fctlChunk = PngChunks.makeFctlChunk {
              seqNum = seq,
              width = #width r,
              height = #height r,
              xOffset = #x r,
              yOffset = #y r,
              delayNum = #delayNum fSpec,
              delayDen = #delayDen fSpec,
              dispose = DisposeNone,
              blend = BlendSource
            }
            val filtSub = PngAdam7.encodeImageToFiltered {
              img = subImg,
              colorType = ct,
              bitDepth = bd,
              interlace = #interlace opts,
              filter = #filter opts
            }
            val zSub = Zlib.compress (#compression opts) filtSub
            val (fdats, nextSeq) = PngChunks.splitFdatChunks (seq + 1, zSub)
            val acc' = List.revAppend (fctlChunk :: fdats, acc)
          in
            buildSubsequent (i + 1, nextSeq, acc')
          end

      val restChunks = buildSubsequent (1, 1, [])
    in
      Word8Vector.concat (prefix @ [actlChunk, fctl0] @ idats @ restChunks @ [PngChunks.makeIendChunk ()])
    end

  (* ---- File I/O and lossless metadata editing ---- *)

  fun inspectHeaderFile (path : string) : header_info =
    let
      val src = ByteSource.fromFile path
      val bytes =
        ByteSource.readAt (src, 0, 33)
        handle e => (ByteSource.close src handle _ => (); raise e)
      val () = ByteSource.close src handle _ => ()
    in
      inspectHeader bytes
    end

  val maxPngFileCap : IntInf.int = IntInf.fromInt (128 * 1024 * 1024)
  val maxPngDocCap : IntInf.int = IntInf.fromInt (256 * 1024 * 1024)

  fun maxFileBytesFor (lim : limits, framesMult : int) : IntInf.int =
    let
      val pxBytes = IntInf.* (IntInf.* (IntInf.fromInt (Int.max (0, #maxPixels lim)), IntInf.fromInt 16), IntInf.fromInt framesMult)
      val meta = IntInf.fromInt (Int.max (0, #maxMetadataBytes lim))
      val total = IntInf.+ (pxBytes, IntInf.+ (meta, IntInf.fromInt 65536))
    in
      IntInf.min (if framesMult > 1 then maxPngDocCap else maxPngFileCap, total)
    end

  fun readPngBounded (cap : IntInf.int, path : string) : Word8Vector.vector =
    FileIo.readBytesBounded (cap, path)
    handle FileIo.FileTooLarge _ =>
      PngChunks.fail (PngChunks.LimitExceeded, NONE, "PNG file exceeds bounded size limit: " ^ path)

  fun decodeFileWithLimits (lim : limits) (path : string) : Image.t =
    decodeWithLimits lim (readPngBounded (maxFileBytesFor (lim, 1), path))

  fun decodeFile (path : string) : Image.t =
    decodeFileWithLimits defaultLimits path

  fun decodeDocumentFileWithLimits (lim : limits) (path : string) : document =
    decodeDocumentWithLimits lim (readPngBounded (maxFileBytesFor (lim, Int.min (64, Int.max (1, #maxFrames lim))), path))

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

  fun updateMetadata (f : metadata -> metadata) (bytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val parsed = PngChunks.parseStream (defaultLimits, bytes)
      val hdr = #header parsed
      val ct = #colorType hdr
      val bd = #bitDepth hdr
      val newMeta = f (#metadata parsed)
      val level = Deflate.Default
      fun opt c g = case c of NONE => [] | SOME x => [g x]
      val prePlte =
        opt (#cicp newMeta) PngChunks.makeCicpChunk
        @ opt (#iccp newMeta) (fn x => PngChunks.makeIccpChunk (level, x))
        @ opt (#srgbIntent newMeta) PngChunks.makeSrgbChunk
        @ opt (#chrm newMeta) PngChunks.makeChrmChunk
        @ opt (#gamma newMeta) PngChunks.makeGamaChunk
        @ opt (#mdcv newMeta) PngChunks.makeMdcvChunk
        @ opt (#clli newMeta) PngChunks.makeClliChunk
        @ (case #sbit newMeta of
             NONE => []
           | SOME sb =>
               (case PngChunks.makeSbitChunkOpt (ct, bd, sb) of
                  NONE => []
                | SOME c => [c]))
      val plteCount =
        case #plte parsed of
          NONE => 0
        | SOME pv => Word8Vector.length pv div 3
      val trnsKeyList =
        if ct = 3 then []
        else
          case #trnsKey newMeta of
            NONE => []
          | SOME k =>
              (case PngChunks.makeTrnsKeyChunkOpt (ct, k) of
                 NONE => []
               | SOME c => [c])
      val bkgdList =
        case #background newMeta of
          NONE => []
        | SOME bg =>
            (case PngChunks.makeBkgdChunkOpt (ct, plteCount, bg) of
               NONE => []
             | SOME c => [c])
      val postPlte =
        trnsKeyList
        @ bkgdList
        @ opt (#phys newMeta) PngChunks.makePhysChunk
        @ opt (#time newMeta) PngChunks.makeTimeChunk
        @ opt (#exif newMeta) PngChunks.makeExifChunk
        @ List.map (fn tc => PngChunks.makeTextChunk (level, tc)) (#texts newMeta)
        @ List.map PngChunks.makeRawChunk (#rawChunks newMeta)
      val ihdrSpan = PngChunks.readChunkSpan (bytes, 8)
      fun rawSpanSlice sp =
        Word8VectorSlice.vector (
          Word8VectorSlice.slice (bytes, #chunkOff sp, SOME (#nextOff sp - #chunkOff sp)))
      val ihdrRaw = rawSpanSlice ihdrSpan
      val plteRaw : Word8Vector.vector list ref = ref []
      val palTrnsRaw : Word8Vector.vector list ref = ref []
      val preIdatApng : Word8Vector.vector list ref = ref []
      val idatAndPost : Word8Vector.vector list ref = ref []
      val seenIdat = ref false
      fun collect (off : int) : unit =
        let
          val sp = PngChunks.readChunkSpan (bytes, off)
          val tag = #tag sp
        in
          case tag of
            "IEND" =>
              idatAndPost := rawSpanSlice sp :: !idatAndPost
          | "PLTE" =>
              (plteRaw := [rawSpanSlice sp];
               collect (#nextOff sp))
          | "tRNS" =>
              (if ct = 3 then palTrnsRaw := [rawSpanSlice sp] else ();
               collect (#nextOff sp))
          | "IDAT" =>
              (seenIdat := true;
               idatAndPost := rawSpanSlice sp :: !idatAndPost;
               collect (#nextOff sp))
          | "acTL" =>
              (preIdatApng := rawSpanSlice sp :: !preIdatApng;
               collect (#nextOff sp))
          | "fcTL" =>
              (if !seenIdat then
                 idatAndPost := rawSpanSlice sp :: !idatAndPost
               else
                 preIdatApng := rawSpanSlice sp :: !preIdatApng;
               collect (#nextOff sp))
          | "fdAT" =>
              (idatAndPost := rawSpanSlice sp :: !idatAndPost;
               collect (#nextOff sp))
          | _ =>
              collect (#nextOff sp)
        end
      val () = collect (#nextOff ihdrSpan)
    in
      Word8Vector.concat (
        [PngChunks.pngSignature, ihdrRaw]
        @ prePlte
        @ (!plteRaw)
        @ (!palTrnsRaw)
        @ postPlte
        @ List.rev (!preIdatApng)
        @ List.rev (!idatAndPost))
    end

  fun updateMetadataFile (f : metadata -> metadata) (path : string) : unit =
    let
      val bytes = readPngBounded (maxPngFileCap, path)
      val updated = updateMetadata f bytes
    in
      FileIo.writeBytes (path, updated)
    end

  fun updateMetadataAtomic (f : metadata -> metadata) (path : string) : unit =
    let
      val bytes = readPngBounded (maxPngFileCap, path)
      val updated = updateMetadata f bytes
    in
      FileIo.writeBytesAtomic (path, updated)
    end
end
