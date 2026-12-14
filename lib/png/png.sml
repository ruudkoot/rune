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

  fun resolveCicp (isGray : bool, {primaries, transfer, fullRange, ...} : cicp) : Image.color_space =
    if isGray then
      if fullRange andalso transfer = 8 then Image.LinearGray
      else Image.SGray
    else if not fullRange then
      Image.SRgb
    else
      case (primaries, transfer) of
        (1, 13) => Image.SRgb
      | (1, 8) => Image.LinearSRgb
      | (12, 13) => Image.DisplayP3
      | (12, 8) => Image.LinearDisplayP3
      | (1, 1) => Image.Rec709
      | (9, 14) => Image.Rec2020
      | (9, 15) => Image.Rec2020
      | (9, 16) => Image.Rec2100Pq
      | (9, 18) => Image.Rec2100Hlg
      | _ => Image.SRgb

  fun resolveColorSpace (colorType : int, layout : Image.pixel_layout, meta : metadata) : Image.color_space =
    let
      val isGray = (colorType = 0 orelse colorType = 4)
      fun fallbackFromSrgb () =
        case #srgbIntent meta of
          SOME _ => if isGray then Image.SGray else Image.SRgb
        | NONE =>
            if isGray then
              (case #gamma meta of
                 SOME g =>
                   if Real.isFinite g andalso g > 0.0 then Image.GrayGamma (1.0 / g)
                   else Image.SGray
               | NONE => Image.SGray)
            else
              (case (#chrm meta, #gamma meta) of
                 (SOME c, SOME g) =>
                   if Real.isFinite g andalso g > 0.0 then
                     let val cs = Image.CustomRgbChromaticities {chromaticities = c, gamma = 1.0 / g}
                     in if Image.isCompatibleColorSpace (layout, cs) then cs else Image.SRgb end
                   else Image.SRgb
               | _ => Image.SRgb)
    in
      case #cicp meta of
        SOME c => resolveCicp (isGray, c)
      | NONE =>
          (case #iccp meta of
             SOME {profile, ...} =>
               let
                 val ds = Icc.dataSpace profile
                 val matchesFamily =
                   (isGray andalso ds = Icc.Gray)
                   orelse (not isGray andalso ds = Icc.Rgb)
               in
                 if matchesFamily then
                   Image.IccProfile {profile = profile, intent = Icc.renderingIntent profile}
                 else
                   fallbackFromSrgb ()
               end
           | NONE => fallbackFromSrgb ())
    end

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
      val zdata = Word8Vector.concat (#idatChunks parsed)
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

  fun isPngRgbSpace (cs : Image.color_space) : bool =
    case cs of
      Image.SRgb => true
    | Image.LinearSRgb => true
    | Image.DisplayP3 => true
    | Image.LinearDisplayP3 => true
    | Image.AdobeRgb1998 => true
    | Image.ProPhotoRgb => true
    | Image.Rec709 => true
    | Image.Rec2020 => true
    | Image.Rec2100Pq => true
    | Image.Rec2100Hlg => true
    | Image.CustomRgbChromaticities _ => true
    | Image.IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Rgb
    | _ => false

  fun isPngGraySpace (cs : Image.color_space) : bool =
    case cs of
      Image.SGray => true
    | Image.LinearGray => true
    | Image.GrayGamma _ => true
    | Image.IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Gray
    | _ => false

  fun intentOf (cs : Image.color_space) : Icc.rendering_intent =
    case cs of
      Image.IccProfile {intent, ...} => intent
    | _ => Icc.RelativeColorimetric

  fun unpremultiplyIndexed8 (img : Image.t, pal : Word8Vector.vector) : Image.t =
    let
      val n = Word8Vector.length pal div 4
      val newPal = Word8Array.array (n * 4, 0w0)
      fun clamp255 x = if x < 0 then 0 else if x > 255 then 255 else x
      fun unpre (c, a) =
        if a = 0 then 0w0
        else if a = 255 then Word8.fromInt c
        else Word8.fromInt (clamp255 ((c * 255 + a div 2) div a))
      fun loop i =
        if i >= n then ()
        else
          let
            val r = Word8.toInt (Word8Vector.sub (pal, i * 4))
            val g = Word8.toInt (Word8Vector.sub (pal, i * 4 + 1))
            val b = Word8.toInt (Word8Vector.sub (pal, i * 4 + 2))
            val a = Word8.toInt (Word8Vector.sub (pal, i * 4 + 3))
          in
            Word8Array.update (newPal, i * 4, unpre (r, a));
            Word8Array.update (newPal, i * 4 + 1, unpre (g, a));
            Word8Array.update (newPal, i * 4 + 2, unpre (b, a));
            Word8Array.update (newPal, i * 4 + 3, Word8.fromInt a);
            loop (i + 1)
          end
      val () = loop 0
    in
      Image.fromBytes {
        width = Image.width img,
        height = Image.height img,
        layout = Image.Indexed8 (Word8Array.vector newPal),
        colorSpace = Image.colorSpace img,
        alpha = Image.Unassociated,
        bytes = Image.toCompactBytes img
      }
    end

  fun normalizeForPng (img : Image.t) : Image.t * int * int =
    let
      val lay = Image.layout img
      val cs = Image.colorSpace img
      val am = Image.alphaMode img
      val intent = intentOf cs
    in
      case lay of
        Image.Gray8 => (img, 0, 8)
      | Image.Gray16 => (img, 0, 16)
      | Image.GrayAlpha8 =>
          let
            val img' =
              if am = Image.Premultiplied then ImageConvert.convertAlpha Image.Unassociated img
              else img
          in (img', 4, 8) end
      | Image.GrayAlpha16 =>
          let
            val img' =
              if am = Image.Premultiplied then ImageConvert.convertAlpha Image.Unassociated img
              else img
          in (img', 4, 16) end
      | Image.Rgb8 =>
          if isPngRgbSpace cs then (img, 2, 8)
          else
            (ImageConvert.convertWith {
               layout = Image.Rgb8, colorSpace = Image.SRgb,
               alpha = Image.Opaque, intent = intent, dither = ImageConvert.RoundNearest
             } img, 2, 8)
      | Image.Rgb16 =>
          if isPngRgbSpace cs then (img, 2, 16)
          else
            (ImageConvert.convertWith {
               layout = Image.Rgb16, colorSpace = Image.SRgb,
               alpha = Image.Opaque, intent = intent, dither = ImageConvert.RoundNearest
             } img, 2, 16)
      | Image.Rgba8 =>
          if isPngRgbSpace cs andalso am <> Image.Premultiplied then (img, 6, 8)
          else
            let
              val dstCs = if isPngRgbSpace cs then cs else Image.SRgb
              val dstAm = if am = Image.Premultiplied then Image.Unassociated else am
            in
              (ImageConvert.convertWith {
                 layout = Image.Rgba8, colorSpace = dstCs,
                 alpha = dstAm, intent = intent, dither = ImageConvert.RoundNearest
               } img, 6, 8)
            end
      | Image.Rgba16 =>
          if isPngRgbSpace cs andalso am <> Image.Premultiplied then (img, 6, 16)
          else
            let
              val dstCs = if isPngRgbSpace cs then cs else Image.SRgb
              val dstAm = if am = Image.Premultiplied then Image.Unassociated else am
            in
              (ImageConvert.convertWith {
                 layout = Image.Rgba16, colorSpace = dstCs,
                 alpha = dstAm, intent = intent, dither = ImageConvert.RoundNearest
               } img, 6, 16)
            end
      | Image.Bgra8 =>
          let
            val dstCs = if isPngRgbSpace cs then cs else Image.SRgb
            val dstAm = if am = Image.Premultiplied then Image.Unassociated else am
          in
            (ImageConvert.convertWith {
               layout = Image.Rgba8, colorSpace = dstCs,
               alpha = dstAm, intent = intent, dither = ImageConvert.RoundNearest
             } img, 6, 8)
          end
      | Image.Indexed8 pal =>
          let
            val img' =
              if am = Image.Premultiplied then unpremultiplyIndexed8 (img, pal)
              else img
          in (img', 3, 8) end
      | Image.Cmyk8 =>
          (ImageConvert.convertWith {
             layout = Image.Rgb8, colorSpace = Image.SRgb,
             alpha = Image.Opaque, intent = intent, dither = ImageConvert.RoundNearest
           } img, 2, 8)
      | Image.Cmyk16 =>
          (ImageConvert.convertWith {
             layout = Image.Rgb16, colorSpace = Image.SRgb,
             alpha = Image.Opaque, intent = intent, dither = ImageConvert.RoundNearest
           } img, 2, 16)
      | Image.Float32x4 =>
          if isPngRgbSpace cs then
            (ImageConvert.convertWith {
               layout = Image.Rgba16, colorSpace = cs,
               alpha = Image.Unassociated, intent = intent, dither = ImageConvert.RoundNearest
             } img, 6, 16)
          else if isPngGraySpace cs then
            (ImageConvert.convertWith {
               layout = Image.GrayAlpha16, colorSpace = cs,
               alpha = Image.Unassociated, intent = intent, dither = ImageConvert.RoundNearest
             } img, 4, 16)
          else
            (ImageConvert.convertWith {
               layout = Image.Rgba16, colorSpace = Image.SRgb,
               alpha = Image.Unassociated, intent = intent, dither = ImageConvert.RoundNearest
             } img, 6, 16)
      | Image.Float64x4 =>
          if isPngRgbSpace cs then
            (ImageConvert.convertWith {
               layout = Image.Rgba16, colorSpace = cs,
               alpha = Image.Unassociated, intent = intent, dither = ImageConvert.RoundNearest
             } img, 6, 16)
          else if isPngGraySpace cs then
            (ImageConvert.convertWith {
               layout = Image.GrayAlpha16, colorSpace = cs,
               alpha = Image.Unassociated, intent = intent, dither = ImageConvert.RoundNearest
             } img, 4, 16)
          else
            (ImageConvert.convertWith {
               layout = Image.Rgba16, colorSpace = Image.SRgb,
               alpha = Image.Unassociated, intent = intent, dither = ImageConvert.RoundNearest
             } img, 6, 16)
    end

  fun buildPaletteChunks (lay : Image.pixel_layout)
      : Word8Vector.vector option * Word8Vector.vector option * int =
    case lay of
      Image.Indexed8 pal =>
        let
          val entries = Word8Vector.length pal div 4
          val plteArr = Word8Array.array (entries * 3, 0w0)
          val lastNonOpaque = ref ~1
          fun loop i =
            if i >= entries then ()
            else
              let
                val a = Word8Vector.sub (pal, i * 4 + 3)
                val () = if a <> 0w255 then lastNonOpaque := i else ()
              in
                Word8Array.update (plteArr, i * 3, Word8Vector.sub (pal, i * 4));
                Word8Array.update (plteArr, i * 3 + 1, Word8Vector.sub (pal, i * 4 + 1));
                Word8Array.update (plteArr, i * 3 + 2, Word8Vector.sub (pal, i * 4 + 2));
                loop (i + 1)
              end
          val () = loop 0
          val plteChunk = PngChunks.makeChunk ("PLTE", Word8Array.vector plteArr)
          val trnsOpt =
            if !lastNonOpaque < 0 then NONE
            else
              let
                val tLen = !lastNonOpaque + 1
                val tv = Word8Vector.tabulate (tLen, fn i => Word8Vector.sub (pal, i * 4 + 3))
              in
                SOME (PngChunks.makeChunk ("tRNS", tv))
              end
        in
          (SOME plteChunk, trnsOpt, entries)
        end
    | _ => (NONE, NONE, 0)

  fun hasExplicitColorMeta (m : metadata) : bool =
    Option.isSome (#cicp m)
    orelse Option.isSome (#iccp m)
    orelse Option.isSome (#srgbIntent m)
    orelse Option.isSome (#chrm m)
    orelse Option.isSome (#gamma m)

  fun colorSpaceChunks (level : Deflate.level, cs : Image.color_space, meta : metadata)
      : Word8Vector.vector list =
    if hasExplicitColorMeta meta then
      let
        fun opt c f = case c of NONE => [] | SOME x => [f x]
      in
        opt (#cicp meta) PngChunks.makeCicpChunk
        @ opt (#iccp meta) (fn x => PngChunks.makeIccpChunk (level, x))
        @ opt (#srgbIntent meta) PngChunks.makeSrgbChunk
        @ opt (#chrm meta) PngChunks.makeChrmChunk
        @ opt (#gamma meta) PngChunks.makeGamaChunk
      end
    else
      case cs of
        Image.SRgb => [PngChunks.makeSrgbChunk Icc.Perceptual]
      | Image.SGray => [PngChunks.makeSrgbChunk Icc.Perceptual]
      | Image.LinearGray => [PngChunks.makeGamaChunk 1.0]
      | Image.GrayGamma g => [PngChunks.makeGamaChunk (1.0 / g)]
      | Image.LinearSRgb =>
          [PngChunks.makeCicpChunk {primaries = 1, transfer = 8, matrix = 0, fullRange = true}]
      | Image.DisplayP3 =>
          [PngChunks.makeCicpChunk {primaries = 12, transfer = 13, matrix = 0, fullRange = true}]
      | Image.LinearDisplayP3 =>
          [PngChunks.makeCicpChunk {primaries = 12, transfer = 8, matrix = 0, fullRange = true}]
      | Image.AdobeRgb1998 =>
          [PngChunks.makeIccpChunk (level, {
             name = "Adobe RGB (1998)",
             profile = Icc.adobeRgb1998Profile ()
           })]
      | Image.ProPhotoRgb =>
          [PngChunks.makeChrmChunk {
             wx = 0.3457, wy = 0.3585,
             rx = 0.7347, ry = 0.2653,
             gx = 0.1596, gy = 0.8404,
             bx = 0.0366, by = 0.0001
           },
           PngChunks.makeGamaChunk (1.0 / 1.8)]
      | Image.Rec709 =>
          [PngChunks.makeCicpChunk {primaries = 1, transfer = 1, matrix = 0, fullRange = true}]
      | Image.Rec2020 =>
          [PngChunks.makeCicpChunk {primaries = 9, transfer = 14, matrix = 0, fullRange = true}]
      | Image.Rec2100Pq =>
          [PngChunks.makeCicpChunk {primaries = 9, transfer = 16, matrix = 0, fullRange = true}]
      | Image.Rec2100Hlg =>
          [PngChunks.makeCicpChunk {primaries = 9, transfer = 18, matrix = 0, fullRange = true}]
      | Image.CustomRgbChromaticities {chromaticities, gamma} =>
          [PngChunks.makeChrmChunk chromaticities, PngChunks.makeGamaChunk (1.0 / gamma)]
      | Image.IccProfile {profile, ...} =>
          let
            val rawName = Option.getOpt (Icc.description profile, "ICC Profile")
            val name = PngChunks.sanitizeProfileName rawName
          in
            [PngChunks.makeIccpChunk (level, {name = name, profile = profile})]
          end
      | _ => [PngChunks.makeSrgbChunk Icc.Perceptual]

  fun buildHeaderAndMetaChunks (
    opts : encode_options,
    img : Image.t,
    ct : int,
    bd : int
  ) : Word8Vector.vector list =
    let
      val level = #compression opts
      val meta = #metadata opts
      val ihdr = PngChunks.makeIhdrChunk {
        width = Image.width img,
        height = Image.height img,
        bitDepth = bd,
        colorType = ct,
        interlaced = #interlace opts
      }
      val csChunks = colorSpaceChunks (level, Image.colorSpace img, meta)
      fun opt c f = case c of NONE => [] | SOME x => [f x]
      val prePlte =
        csChunks
        @ opt (#mdcv meta) PngChunks.makeMdcvChunk
        @ opt (#clli meta) PngChunks.makeClliChunk
        @ (case #sbit meta of
             NONE => []
           | SOME sb =>
               (case PngChunks.makeSbitChunkOpt (ct, bd, sb) of
                  NONE => []
                | SOME c => [c]))
      val (plteOpt, trnsPalOpt, plteCount) = buildPaletteChunks (Image.layout img)
      val plteList = case plteOpt of NONE => [] | SOME c => [c]
      val trnsList =
        case trnsPalOpt of
          SOME c => [c]
        | NONE =>
            (case #trnsKey meta of
               NONE => []
             | SOME k =>
                 (case PngChunks.makeTrnsKeyChunkOpt (ct, k) of
                    NONE => []
                  | SOME c => [c]))
      val bkgdList =
        case #background meta of
          NONE => []
        | SOME bg =>
            (case PngChunks.makeBkgdChunkOpt (ct, plteCount, bg) of
               NONE => []
             | SOME c => [c])
      val postPlte =
        trnsList
        @ bkgdList
        @ opt (#phys meta) PngChunks.makePhysChunk
        @ opt (#time meta) PngChunks.makeTimeChunk
        @ opt (#exif meta) PngChunks.makeExifChunk
        @ List.map (fn tc => PngChunks.makeTextChunk (level, tc)) (#texts meta)
        @ List.map PngChunks.makeRawChunk (#rawChunks meta)
    in
      [PngChunks.pngSignature, ihdr] @ prePlte @ plteList @ postPlte
    end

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
            val intent0 = intentOf cs0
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
            val intent0 = intentOf targetCs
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
end
