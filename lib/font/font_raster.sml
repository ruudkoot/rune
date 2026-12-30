(* Analytical signed-trapezoid glyph rasterizer (ftgrays/zeno model),
   linear-light sRGB compositing, 5-tap Harmony/ClearType LCD FIR filter,
   exact Euclidean SDF generator, and bounded LRU glyph cache. *)

(* Implements: FONT_RASTER *)
structure FontRaster :> FONT_RASTER =
struct
  structure G = Geom2d

  datatype hint_mode = HintNone | HintAutoGrid

  datatype mask_kind =
      GrayscaleAA
    | SubpixelLcdRgb
    | Sdf of {spreadPx : real}

  type glyph_bitmap = {
    leftPx : int,
    topPx : int,
    width : int,
    height : int,
    stride : int,
    kind : mask_kind,
    data : Word8Vector.vector
  }

  val maxRasterDim : int = 2048
  val maxRasterPixels : int = 2097152
  val maxSafeCoord : real = 1.0e8

  fun safeRoundInt (x : real) : int =
    if not (Real.isFinite x) then 0
    else if x >= 1.0e9 then 1000000000
    else if x <= ~1.0e9 then ~1000000000
    else Real.round x

  fun safeFloorInt (x : real) : int =
    if not (Real.isFinite x) then 0
    else if x >= 1.0e9 then 1000000000
    else if x <= ~1.0e9 then ~1000000000
    else Real.floor x

  (* ---- Bounded O(1) LRU Cache (via LruCacheFn + Fnv1a font-table hash) ---- *)

  type cache_key = {
    fh1 : Word32.word,
    fh2 : Word32.word,
    gid : int,
    qSz : int,
    qX : int,
    qY : int,
    hintTag : int,
    kindTag : int,
    kindSpread : int
  }

  structure GlyphKey =
  struct
    type hash_key = cache_key

    fun mix32 (h : Word32.word, w : Word32.word) : Word32.word =
      Word32.* (Word32.xorb (h, w), 0wx01000193)

    fun mixInt (h : Word32.word, n : int) : Word32.word =
      mix32 (h, Word32.fromInt n)

    fun hash (k : cache_key) : Word32.word =
      let
        val h0 = mix32 (0wx811C9DC5, #fh1 k)
        val h1 = mix32 (h0, #fh2 k)
        val h2 = mixInt (h1, #gid k)
        val h3 = mixInt (h2, #qSz k)
        val h4 = mixInt (h3, #qX k)
        val h5 = mixInt (h4, #qY k)
        val h6 = mixInt (h5, #hintTag k)
        val h7 = mixInt (h6, #kindTag k)
      in
        mixInt (h7, #kindSpread k)
      end

    fun same (a : cache_key, b : cache_key) : bool =
      #gid a = #gid b
      andalso #qSz a = #qSz b
      andalso #qX a = #qX b
      andalso #qY a = #qY b
      andalso #hintTag a = #hintTag b
      andalso #kindTag a = #kindTag b
      andalso #kindSpread a = #kindSpread b
      andalso #fh1 a = #fh1 b
      andalso #fh2 a = #fh2 b
  end

  structure GlyphLru = LruCacheFn (GlyphKey)

  type cache = {
    maxEntries : int,
    maxBytes : int,
    lru : glyph_bitmap GlyphLru.cache option,
    hits : int ref,
    misses : int ref
  }

  fun createCache {maxEntries : int, maxBytes : int} : cache =
    let
      val me = Int.max (0, maxEntries)
      val mb = Int.max (0, maxBytes)
      val lruOpt =
        if me <= 0 orelse mb <= 0 then NONE
        else SOME (GlyphLru.new {maxEntries = me, maxWeight = SOME mb})
    in
      {
        maxEntries = me,
        maxBytes = mb,
        lru = lruOpt,
        hits = ref 0,
        misses = ref 0
      }
    end

  fun cacheStats (c : cache) : {entries : int, bytes : int, hits : int, misses : int} =
    case #lru c of
      NONE => {entries = 0, bytes = 0, hits = !(#hits c), misses = !(#misses c)}
    | SOME lru =>
        {
          entries = GlyphLru.size lru,
          bytes = GlyphLru.totalWeight lru,
          hits = !(#hits c),
          misses = !(#misses c)
        }

  fun mixA (h : Word32.word, w : Word32.word) : Word32.word =
    Word32.* (Word32.xorb (h, w), 0wx01000193)

  fun mixB (h : Word32.word, w : Word32.word) : Word32.word =
    Word32.* (Word32.xorb (h, w), 0wx85EBCA6B)

  fun mixPairInt ((h1, h2) : Word32.word * Word32.word, n : int) : Word32.word * Word32.word =
    let val w = Word32.fromInt n
    in (mixA (h1, w), mixB (h2, w + 0wx9E3779B9)) end

  fun mixByte ((h1, h2) : Word32.word * Word32.word, b : Word8.word) : Word32.word * Word32.word =
    let val w = Word32.fromInt (Word8.toInt b)
    in (mixA (h1, w), mixB (h2, w)) end

  (* O(1) bounded hash of font metrics, head checkSumAdjustment/bbox, and outline table samples. *)
  fun sampleTable8 (acc : Word32.word * Word32.word, tagId : int, v : Word8Vector.vector)
      : Word32.word * Word32.word =
    let
      val n = Word8Vector.length v
      val acc1 = mixPairInt (mixPairInt (acc, tagId), n)
    in
      if n <= 0 then acc1
      else if n <= 8 then
        let
          fun lp (i, a) = if i >= n then a else lp (i + 1, mixByte (a, Word8Vector.sub (v, i)))
        in lp (0, acc1) end
      else
        let
          val a0 = mixByte (acc1, Word8Vector.sub (v, 0))
          val a1 = mixByte (a0, Word8Vector.sub (v, n div 8))
          val a2 = mixByte (a1, Word8Vector.sub (v, n div 4))
          val a3 = mixByte (a2, Word8Vector.sub (v, (n * 3) div 8))
          val a4 = mixByte (a3, Word8Vector.sub (v, n div 2))
          val a5 = mixByte (a4, Word8Vector.sub (v, (n * 5) div 8))
          val a6 = mixByte (a5, Word8Vector.sub (v, (n * 3) div 4))
        in
          mixByte (a6, Word8Vector.sub (v, n - 1))
        end
    end

  fun fontHashPair (font : OpenType.font) : Word32.word * Word32.word =
    let
      val m = OpenType.metrics font
      val p0 = (Fnv1a32.init, 0wx9E3779B9 : Word32.word)
      val p1 = mixPairInt (mixPairInt (p0, #numGlyphs m), #unitsPerEm m)
      val p2 = mixPairInt (mixPairInt (p1, #xMin m), #yMin m)
      val p3 = mixPairInt (mixPairInt (p2, #xMax m), #yMax m)
      val p4 = mixPairInt (mixPairInt (p3, #ascender m), #descender m)
      val p5 =
        case OpenType.rawTable (font, "head") of
          NONE => mixPairInt (p4, ~1)
        | SOME v =>
            let
              val n = Word8Vector.length v
              val q0 = mixPairInt (p4, n)
            in
              if n >= 44 then
                let
                  val q1 = mixByte (mixByte (mixByte (mixByte (q0,
                    Word8Vector.sub (v, 8)), Word8Vector.sub (v, 9)),
                    Word8Vector.sub (v, 10)), Word8Vector.sub (v, 11))
                in
                  mixByte (mixByte (mixByte (mixByte (q1,
                    Word8Vector.sub (v, 36)), Word8Vector.sub (v, 37)),
                    Word8Vector.sub (v, 40)), Word8Vector.sub (v, 41))
                end
              else sampleTable8 (q0, 0, v)
            end
    in
      case OpenType.rawTable (font, "glyf") of
        SOME v => sampleTable8 (p5, 1, v)
      | NONE =>
          (case OpenType.rawTable (font, "CFF ") of
             SOME v => sampleTable8 (p5, 2, v)
           | NONE =>
               (case OpenType.rawTable (font, "CFF2") of
                  SOME v => sampleTable8 (p5, 3, v)
                | NONE =>
                    (case OpenType.rawTable (font, "hmtx") of
                       SOME v => sampleTable8 (p5, 4, v)
                     | NONE => mixPairInt (p5, 0))))
    end

  fun clampSpread (spreadPx : real) : real =
    if Real.isNan spreadPx then 0.5
    else if spreadPx <= 0.5 then 0.5
    else if spreadPx >= 64.0 then 64.0
    else spreadPx

  fun makeKey (font : OpenType.font, gid : int, sizePx : real,
               subX : real, subY : real, hint : hint_mode, kind : mask_kind) : cache_key =
    let
      val (fh1, fh2) = fontHashPair font
      val (kTag, kSpread) =
        case kind of
          GrayscaleAA => (0, 0)
        | SubpixelLcdRgb => (1, 0)
        | Sdf {spreadPx} => (2, safeRoundInt (clampSpread spreadPx * 16.0))
    in
      {
        fh1 = fh1,
        fh2 = fh2,
        gid = gid,
        qSz = safeRoundInt (sizePx * 64.0),
        qX = safeRoundInt (subX * 16.0),
        qY = safeRoundInt (subY * 16.0),
        hintTag = (case hint of HintNone => 0 | HintAutoGrid => 1),
        kindTag = kTag,
        kindSpread = kSpread
      }
    end

  fun cacheLookup (c : cache, key : cache_key) : glyph_bitmap option =
    case #lru c of
      NONE => NONE
    | SOME lru =>
        (case GlyphLru.find (lru, key) of
           SOME bm => (#hits c := !(#hits c) + 1; SOME bm)
         | NONE => NONE)

  fun cacheInsert (c : cache, key : cache_key, bm : glyph_bitmap) : unit =
    let
      val sz = Word8Vector.length (#data bm) + 64
      val () = #misses c := !(#misses c) + 1
    in
      case #lru c of
        NONE => ()
      | SOME lru =>
          if sz > #maxBytes c then ()
          else GlyphLru.insertWeighted (lru, key, bm, sz)
    end

  (* ---- Analytical Scanline Rasterization & SDF (via Geom2d / Geom2dRaster) ---- *)

  (* NaN-safe clamp to [0.0, 1.0]. *)
  fun clamp01 (x : real) : real =
    if x > 0.0 then (if x < 1.0 then x else 1.0) else 0.0

  fun toByte (x : real) : Word8.word =
    Word8.fromInt (Int.max (0, Int.min (255, Real.round (clamp01 x * 255.0))))

  fun rasterizeSdf (x0I : int, y0I : int, w : int, h : int, spreadPx : real,
                    edges : (G.point * G.point) list) : Word8Vector.vector =
    let
      val sp = clampSpread spreadPx
      val ox = Real.fromInt x0I
      val oy = Real.fromInt y0I
      val arr = Word8Array.array (w * h, 0w0)
      fun row iy =
        if iy >= h then ()
        else
          let
            val py = oy + Real.fromInt iy + 0.5
            fun col ix =
              if ix >= w then ()
              else
                let
                  val p = G.pt (ox + Real.fromInt ix + 0.5, py)
                  val minSq =
                    List.foldl (fn ((p0, p1), best) =>
                      Real.min (best, G.pointToSegDistSq (p, p0, p1)))
                      (sp * sp * 4.0) edges
                  val d = Math.sqrt minSq
                  val inside = G.windingNumber (p, edges) <> 0
                  val sd = if inside then d else ~d
                  val norm = clamp01 (0.5 + 0.5 * (sd / sp))
                in
                  Word8Array.update (arr, iy * w + ix, toByte norm);
                  col (ix + 1)
                end
          in col 0; row (iy + 1) end
      val () = row 0
    in
      Word8Array.vector arr
    end

  (* ---- Core Glyph Rasterization ---- *)

  fun emptyBitmap (kind : mask_kind) : glyph_bitmap = {
    leftPx = 0, topPx = 0, width = 0, height = 0, stride = 0,
    kind = kind, data = Word8Vector.fromList []
  }

  fun computeRaster (font : OpenType.font, gid : int, sizePx : real,
                     subX : real, subY : real, hint : hint_mode, kind : mask_kind)
      : glyph_bitmap =
    if sizePx <= 0.0 orelse not (Real.isFinite sizePx)
       orelse not (Real.isFinite subX) orelse not (Real.isFinite subY)
       orelse Real.abs subX > maxSafeCoord orelse Real.abs subY > maxSafeCoord
    then emptyBitmap kind
    else
      let
        val m = OpenType.metrics font
        val upm = Real.fromInt (Int.max (1, #unitsPerEm m))
        val scale = sizePx / upm
        val out = OpenTypeOutline.glyphOutline (font, gid)
                  handle OpenType.OpenTypeError _ =>
                    {glyphId = gid, advanceWidth = 0, lsb = 0, bbox = G.EmptyBox, contours = []}
        (* Pre-check outline bbox BEFORE hinting/Bezier flattening to reject
           giant scale bombs (e.g. sizePx = 1e9 on curved glyphs) in O(1). *)
        val preTooBig =
          case #bbox out of
            G.EmptyBox => false
          | G.Box b =>
              let
                val estW = (#maxX b - #minX b) * scale
                val estH = (#maxY b - #minY b) * scale
                val maxCoord = Real.max (Real.abs (#minX b), Real.max (Real.abs (#maxX b),
                                 Real.max (Real.abs (#minY b), Real.abs (#maxY b)))) * scale
              in
                not (Real.isFinite estW) orelse not (Real.isFinite estH)
                orelse not (Real.isFinite maxCoord) orelse maxCoord > maxSafeCoord
                orelse estW > Real.fromInt maxRasterDim + 64.0
                orelse estH > Real.fromInt maxRasterDim + 64.0
                orelse estW * estH > Real.fromInt maxRasterPixels * 2.0
              end
      in
        if List.null (#contours out) orelse preTooBig then emptyBitmap kind
        else
          let
            val scaledUp =
              let val mat = G.scale (scale, scale)
              in List.map (List.map (fn seg => G.transformSegment (mat, seg))) (#contours out) end
            val hintedUp =
              case hint of
                HintNone => scaledUp
              | HintAutoGrid => FontAutohint.hintContoursPx (font, sizePx, scaledUp)
            (* Flip to screen Y-down and add fractional subpixel shift *)
            val toScreenMat = G.mul (G.translate (subX, subY), G.scale (1.0, ~1.0))
            val screenContours =
              List.map (List.map (fn seg => G.transformSegment (toScreenMat, seg))) hintedUp

            val rawEdges = G.flattenContours (0.05, screenContours)
          in
            case rawEdges of
              [] => emptyBitmap kind
            | (ap0, ap1) :: rest =>
                let
                  val (minX, minY, maxX, maxY) =
                    List.foldl (fn ((p0, p1), (lx, ly, hx, hy)) =>
                      (Real.min (lx, Real.min (#x p0, #x p1)),
                       Real.min (ly, Real.min (#y p0, #y p1)),
                       Real.max (hx, Real.max (#x p0, #x p1)),
                       Real.max (hy, Real.max (#y p0, #y p1))))
                      (Real.min (#x ap0, #x ap1), Real.min (#y ap0, #y ap1),
                       Real.max (#x ap0, #x ap1), Real.max (#y ap0, #y ap1)) rest
                  val coordsValid =
                    Real.isFinite minX andalso Real.isFinite minY
                    andalso Real.isFinite maxX andalso Real.isFinite maxY
                    andalso Real.abs minX <= maxSafeCoord andalso Real.abs maxX <= maxSafeCoord
                    andalso Real.abs minY <= maxSafeCoord andalso Real.abs maxY <= maxSafeCoord
                    andalso (maxX - minX) <= Real.fromInt maxRasterDim + 2.0
                    andalso (maxY - minY) <= Real.fromInt maxRasterDim + 2.0
                in
                  if not coordsValid then emptyBitmap kind
                  else
                    let
                      val xMinI = Real.floor minX
                      val xMaxI = Real.ceil maxX
                      val yMinI = Real.floor minY
                      val yMaxI = Real.ceil maxY
                      val rawW = Int.max (1, xMaxI - xMinI)
                      val rawH = Int.max (1, yMaxI - yMinI)
                    in
                      if rawW > maxRasterDim orelse rawH > maxRasterDim
                         orelse rawW * rawH > maxRasterPixels then
                        emptyBitmap kind
                      else
                        case kind of
                          GrayscaleAA =>
                            let
                              val edges =
                                List.map (fn (p0, p1) =>
                                  {x0 = #x p0, y0 = #y p0, x1 = #x p1, y1 = #y p1}) rawEdges
                              val cov = Geom2dRaster.rasterizeEdges {
                                region = {x0 = xMinI, y0 = yMinI, width = rawW, height = rawH},
                                fillRule = Geom2dRaster.NonZero,
                                edges = edges
                              }
                              val data = Word8Vector.tabulate (rawW * rawH, fn i => toByte (Array.sub (cov, i)))
                            in
                              {
                                leftPx = xMinI,
                                topPx = ~yMinI,
                                width = rawW,
                                height = rawH,
                                stride = rawW,
                                kind = GrayscaleAA,
                                data = data
                              }
                            end
                        | SubpixelLcdRgb =>
                            let
                              (* 1-pixel horizontal apron on each side for 5-tap FIR filter *)
                              val wPx = rawW + 2
                            in
                              if wPx > maxRasterDim orelse wPx * rawH > maxRasterPixels then
                                emptyBitmap kind
                              else
                                let
                                  val subW = wPx * 3
                                  val subEdges =
                                    List.map (fn (p0, p1) =>
                                      {x0 = #x p0 * 3.0, y0 = #y p0, x1 = #x p1 * 3.0, y1 = #y p1}) rawEdges
                                  val cov3 = Geom2dRaster.rasterizeEdges {
                                    region = {x0 = (xMinI - 1) * 3, y0 = yMinI, width = subW, height = rawH},
                                    fillRule = Geom2dRaster.NonZero,
                                    edges = subEdges
                                  }
                                  (* 5-tap FreeType Harmony/ClearType energy-conserving FIR [8, 77, 86, 77, 8] / 256 *)
                                  val w0 = 8.0 / 256.0
                                  val w1 = 77.0 / 256.0
                                  val w2 = 86.0 / 256.0
                                  fun sample (rowOff, sx) =
                                    if sx < 0 orelse sx >= subW then 0.0
                                    else Array.sub (cov3, rowOff + sx)
                                  val stride = wPx * 3
                                  val arr = Word8Array.array (stride * rawH, 0w0)
                                  fun filterRow iy =
                                    if iy >= rawH then ()
                                    else
                                      let
                                        val rOff = iy * subW
                                        fun filterSub sx =
                                          if sx >= subW then ()
                                          else
                                            let
                                              val v =
                                                w0 * sample (rOff, sx - 2)
                                                + w1 * sample (rOff, sx - 1)
                                                + w2 * sample (rOff, sx)
                                                + w1 * sample (rOff, sx + 1)
                                                + w0 * sample (rOff, sx + 2)
                                            in
                                              Word8Array.update (arr, iy * stride + sx, toByte v);
                                              filterSub (sx + 1)
                                            end
                                      in filterSub 0; filterRow (iy + 1) end
                                  val () = filterRow 0
                                in
                                  {
                                    leftPx = xMinI - 1,
                                    topPx = ~yMinI,
                                    width = wPx,
                                    height = rawH,
                                    stride = stride,
                                    kind = SubpixelLcdRgb,
                                    data = Word8Array.vector arr
                                  }
                                end
                            end
                        | Sdf {spreadPx} =>
                            let
                              val effSp = clampSpread spreadPx
                              val pad = Int.max (1, Int.min (64, Real.ceil effSp))
                              val wSdf = rawW + 2 * pad
                              val hSdf = rawH + 2 * pad
                            in
                              if wSdf > maxRasterDim orelse hSdf > maxRasterDim
                                 orelse wSdf * hSdf > maxRasterPixels then
                                emptyBitmap kind
                              else
                                let
                                  val data = rasterizeSdf (xMinI - pad, yMinI - pad, wSdf, hSdf, effSp, rawEdges)
                                in
                                  {
                                    leftPx = xMinI - pad,
                                    topPx = ~yMinI + pad,
                                    width = wSdf,
                                    height = hSdf,
                                    stride = wSdf,
                                    kind = Sdf {spreadPx = effSp},
                                    data = data
                                  }
                                end
                            end
                    end
                end
          end
      end

  fun rasterizeGlyph (c : cache) (req : {
    font : OpenType.font,
    glyphId : int,
    sizePx : real,
    subpixelX : real,
    subpixelY : real,
    hint : hint_mode,
    kind : mask_kind
  }) : glyph_bitmap =
    let
      val badSdf =
        case #kind req of
          Sdf {spreadPx} => Real.isNan spreadPx
        | _ => false
    in
      if #sizePx req <= 0.0 orelse not (Real.isFinite (#sizePx req))
         orelse not (Real.isFinite (#subpixelX req)) orelse not (Real.isFinite (#subpixelY req))
         orelse Real.abs (#subpixelX req) > maxSafeCoord
         orelse Real.abs (#subpixelY req) > maxSafeCoord
         orelse badSdf
      then emptyBitmap (#kind req)
      else
        let
          val key = makeKey (#font req, #glyphId req, #sizePx req,
                             #subpixelX req, #subpixelY req, #hint req, #kind req)
        in
          case cacheLookup (c, key) of
            SOME bm => bm
          | NONE =>
              let
                val bm = computeRaster (#font req, #glyphId req, #sizePx req,
                                        #subpixelX req, #subpixelY req, #hint req, #kind req)
                val () = cacheInsert (c, key, bm)
              in bm end
        end
    end

  (* ---- Linear-Light sRGB Compositing Helpers (via ColorSpace LUTs) ---- *)

  fun srgbByteToLin (b : Word8.word) : real =
    ColorSpace.srgb8ToLinear (Word8.toInt b)

  fun linToSrgbByte (v : real) : Word8.word =
    Word8.fromInt (ColorSpace.linearToSrgb8Fast (clamp01 v))

  fun blendPixelGray (buf : Image.Buffer.buffer, isPremul : bool, x : int, y : int,
                      fgR : real, fgG : real, fgB : real, effA : real) : unit =
    if effA <= 1.0e~6 then ()
    else
      let
        val (br, bg, bb, ba) = Image.Buffer.getRgba8 (buf, x, y)
        val bgR = srgbByteToLin br
        val bgG = srgbByteToLin bg
        val bgB = srgbByteToLin bb
        val bgA = Real.fromInt (Word8.toInt ba) / 255.0
        val invA = 1.0 - effA
        val outA = effA + bgA * invA
        val (outR, outG, outB) =
          if isPremul then
            (effA * fgR + bgR * invA,
             effA * fgG + bgG * invA,
             effA * fgB + bgB * invA)
          else if outA > 1.0e~6 then
            let val bgW = bgA * invA
            in ((effA * fgR + bgR * bgW) / outA,
                (effA * fgG + bgG * bgW) / outA,
                (effA * fgB + bgB * bgW) / outA) end
          else (0.0, 0.0, 0.0)
      in
        Image.Buffer.setRgba8 (buf, x, y,
          (linToSrgbByte outR, linToSrgbByte outG, linToSrgbByte outB, toByte outA))
      end

  fun blendPixelLcd (buf : Image.Buffer.buffer, isPremul : bool, x : int, y : int,
                     fgR : real, fgG : real, fgB : real,
                     aR : real, aG : real, aB : real) : unit =
    if aR <= 1.0e~6 andalso aG <= 1.0e~6 andalso aB <= 1.0e~6 then ()
    else
      let
        val (br, bg, bb, ba) = Image.Buffer.getRgba8 (buf, x, y)
        val bgR = srgbByteToLin br
        val bgG = srgbByteToLin bg
        val bgB = srgbByteToLin bb
        val bgA = Real.fromInt (Word8.toInt ba) / 255.0
        fun blendChan (fgC, bgC, aC) =
          if isPremul then aC * fgC + bgC * (1.0 - aC)
          else
            let val oA = aC + bgA * (1.0 - aC)
            in if oA > 1.0e~6 then (aC * fgC + bgC * bgA * (1.0 - aC)) / oA else 0.0 end
        val outR = blendChan (fgR, bgR, aR)
        val outG = blendChan (fgG, bgG, aG)
        val outB = blendChan (fgB, bgB, aB)
        val aMax = Real.max (aR, Real.max (aG, aB))
        val outA = aMax + bgA * (1.0 - aMax)
      in
        Image.Buffer.setRgba8 (buf, x, y,
          (linToSrgbByte outR, linToSrgbByte outG, linToSrgbByte outB, toByte outA))
      end

  fun blitBitmap (buf : Image.Buffer.buffer, isPremul : bool, originX : int, originY : int,
                  fgR : real, fgG : real, fgB : real, fgA : real,
                  bm : glyph_bitmap) : unit =
    let
      val imgW = Image.Buffer.width buf
      val imgH = Image.Buffer.height buf
      val dstX0 = originX + #leftPx bm
      val dstY0 = originY - #topPx bm
      val bmW = #width bm
      val bmH = #height bm
      val stride = #stride bm
      val data = #data bm
      val isLcd = case #kind bm of SubpixelLcdRgb => true | _ => false
      fun row iy =
        if iy >= bmH then ()
        else
          let val dy = dstY0 + iy
          in
            if dy >= 0 andalso dy < imgH then
              let
                fun col ix =
                  if ix >= bmW then ()
                  else
                    let val dx = dstX0 + ix
                    in
                      if dx >= 0 andalso dx < imgW then
                        if isLcd then
                          let
                            val off = iy * stride + ix * 3
                            val aR = Real.fromInt (Word8.toInt (Word8Vector.sub (data, off))) / 255.0 * fgA
                            val aG = Real.fromInt (Word8.toInt (Word8Vector.sub (data, off + 1))) / 255.0 * fgA
                            val aB = Real.fromInt (Word8.toInt (Word8Vector.sub (data, off + 2))) / 255.0 * fgA
                          in blendPixelLcd (buf, isPremul, dx, dy, fgR, fgG, fgB, aR, aG, aB) end
                        else
                          let val a = Real.fromInt (Word8.toInt (Word8Vector.sub (data, iy * stride + ix))) / 255.0 * fgA
                          in blendPixelGray (buf, isPremul, dx, dy, fgR, fgG, fgB, a) end
                      else ();
                      col (ix + 1)
                    end
              in col 0 end
            else ();
            row (iy + 1)
          end
    in
      if bmW > 0 andalso bmH > 0 then row 0 else ()
    end

  (* Analytically blend an axis-aligned rule rectangle (in screen Y-down pixel coords) *)
  fun blendRuleRect (buf : Image.Buffer.buffer, isPremul : bool,
                     x0 : real, y0 : real, x1 : real, y1 : real,
                     fgR : real, fgG : real, fgB : real, fgA : real) : unit =
    if not (Real.isFinite x0 andalso Real.isFinite y0
            andalso Real.isFinite x1 andalso Real.isFinite y1)
       orelse x1 <= x0 orelse y1 <= y0
    then ()
    else
      let
        val imgW = Image.Buffer.width buf
        val imgH = Image.Buffer.height buf
        val fW = Real.fromInt imgW
        val fH = Real.fromInt imgH
      in
        if x1 <= 0.0 orelse y1 <= 0.0 orelse x0 >= fW orelse y0 >= fH then ()
        else
          let
            val cx0 = Real.max (0.0, x0)
            val cx1 = Real.min (fW, x1)
            val cy0 = Real.max (0.0, y0)
            val cy1 = Real.min (fH, y1)
            val ix0 = Int.max (0, Real.floor cx0)
            val ix1 = Int.min (imgW, Real.ceil cx1)
            val iy0 = Int.max (0, Real.floor cy0)
            val iy1 = Int.min (imgH, Real.ceil cy1)
            fun row iy =
              if iy >= iy1 then ()
              else
                let
                  val yCov = Real.max (0.0, Real.min (y1, Real.fromInt (iy + 1)) - Real.max (y0, Real.fromInt iy))
                  fun col ix =
                    if ix >= ix1 then ()
                    else
                      let
                        val xCov = Real.max (0.0, Real.min (x1, Real.fromInt (ix + 1)) - Real.max (x0, Real.fromInt ix))
                      in
                        blendPixelGray (buf, isPremul, ix, iy, fgR, fgG, fgB, xCov * yCov * fgA);
                        col (ix + 1)
                      end
                in col ix0; row (iy + 1) end
          in
            if ix0 < ix1 andalso iy0 < iy1 then row iy0 else ()
          end
      end

  fun quantizeSubpixel (f : real) : int * real =
    let
      val i = safeFloorInt f
      val frac = clamp01 (f - Real.fromInt i)
      val q = Real.fromInt (Real.round (frac * 4.0)) / 4.0
    in
      if q >= 1.0 then (i + 1, 0.0) else (i, q)
    end

  fun glyphInViewport (imgW : int, imgH : int, gx : real, gy : real, szPx : real) : bool =
    Real.isFinite gx andalso Real.isFinite gy andalso Real.isFinite szPx andalso szPx > 0.0
    andalso gx >= ~(Real.fromInt maxRasterDim)
    andalso gx <= Real.fromInt imgW + Real.fromInt maxRasterDim
    andalso gy >= ~(Real.fromInt maxRasterDim)
    andalso gy <= Real.fromInt imgH + Real.fromInt maxRasterDim

  fun compositeParagraph (c : cache) (cfg : {
    dst : Image.t,
    xPx : real,
    yPx : real,
    color : Color.t,
    dpi : real,
    hint : hint_mode,
    lcd : bool
  }) (para : FontLayout.paragraph) : Image.t =
    let
      val buf = Image.Buffer.fromImage (#dst cfg)
    in
      if not (Real.isFinite (#dpi cfg)) orelse #dpi cfg <= 0.0
         orelse not (Real.isFinite (#xPx cfg)) orelse not (Real.isFinite (#yPx cfg))
      then Image.Buffer.snapshot buf
      else
        let
          val isPremul = (Image.alphaMode (#dst cfg) = Image.Premultiplied)
          val imgW = Image.Buffer.width buf
          val imgH = Image.Buffer.height buf
          val lin = Color.toLinearRgb (#color cfg)
          val fgR = #r lin
          val fgG = #g lin
          val fgB = #b lin
          val fgA = clamp01 (#a lin)
          val ptToPx = #dpi cfg / 72.0
          val kind = if #lcd cfg then SubpixelLcdRgb else GrayscaleAA

          fun drawLine (ln : FontLayout.line) : unit =
            let
              val baseScreenY = #yPx cfg + #baselineYPt ln * ptToPx
              fun drawGlyph (g : FontLayout.positioned_glyph) : unit =
                let
                  val gx = #xPx cfg + #xPt g * ptToPx
                  val gy = baseScreenY - #yPt g * ptToPx
                  val szPx = #sizePt g * ptToPx
                in
                  if glyphInViewport (imgW, imgH, gx, gy, szPx) then
                    let
                      val (ix, sx) = quantizeSubpixel gx
                      val (iy, sy) = quantizeSubpixel gy
                      val bm = rasterizeGlyph c {
                        font = #font g,
                        glyphId = #glyphId g,
                        sizePx = szPx,
                        subpixelX = sx,
                        subpixelY = sy,
                        hint = #hint cfg,
                        kind = kind
                      }
                    in
                      blitBitmap (buf, isPremul, ix, iy, fgR, fgG, fgB, fgA, bm)
                    end
                  else ()
                end
              fun drawRule (r : FontLayout.rule_box) : unit =
                let
                  val rx0 = #xPx cfg + #xPt r * ptToPx
                  val rx1 = rx0 + #widthPt r * ptToPx
                  val ry1 = baseScreenY - #yPt r * ptToPx
                  val ry0 = ry1 - #heightPt r * ptToPx
                in
                  blendRuleRect (buf, isPremul, rx0, ry0, rx1, ry1, fgR, fgG, fgB, fgA)
                end
            in
              List.app drawGlyph (#glyphs ln);
              List.app drawRule (#rules ln)
            end

          val () = List.app drawLine (#lines para)
        in
          Image.Buffer.snapshot buf
        end
    end

  fun compositeMathBox (c : cache) (cfg : {
    dst : Image.t,
    xPx : real,
    yPx : real,
    color : Color.t,
    dpi : real
  }) (box : FontMath.math_box) : Image.t =
    let
      val buf = Image.Buffer.fromImage (#dst cfg)
    in
      if not (Real.isFinite (#dpi cfg)) orelse #dpi cfg <= 0.0
         orelse not (Real.isFinite (#xPx cfg)) orelse not (Real.isFinite (#yPx cfg))
      then Image.Buffer.snapshot buf
      else
        let
          val isPremul = (Image.alphaMode (#dst cfg) = Image.Premultiplied)
          val imgW = Image.Buffer.width buf
          val imgH = Image.Buffer.height buf
          val lin = Color.toLinearRgb (#color cfg)
          val fgR = #r lin
          val fgG = #g lin
          val fgB = #b lin
          val fgA = clamp01 (#a lin)
          val ptToPx = #dpi cfg / 72.0

          fun drawPrim (FontMath.MathGlyph g) =
                let
                  val gx = #xPx cfg + #xPt g * ptToPx
                  val gy = #yPx cfg - #yPt g * ptToPx
                  val szPx = #sizePt g * ptToPx
                in
                  if glyphInViewport (imgW, imgH, gx, gy, szPx) then
                    let
                      val (ix, sx) = quantizeSubpixel gx
                      val (iy, sy) = quantizeSubpixel gy
                      val bm = rasterizeGlyph c {
                        font = #font g,
                        glyphId = #glyphId g,
                        sizePx = szPx,
                        subpixelX = sx,
                        subpixelY = sy,
                        hint = HintNone,
                        kind = GrayscaleAA
                      }
                    in
                      blitBitmap (buf, isPremul, ix, iy, fgR, fgG, fgB, fgA, bm)
                    end
                  else ()
                end
            | drawPrim (FontMath.MathRule r) =
                let
                  val rx0 = #xPx cfg + #xPt r * ptToPx
                  val rx1 = rx0 + #widthPt r * ptToPx
                  val ry1 = #yPx cfg - #yPt r * ptToPx
                  val ry0 = ry1 - #heightPt r * ptToPx
                in
                  blendRuleRect (buf, isPremul, rx0, ry0, rx1, ry1, fgR, fgG, fgB, fgA)
                end

          val () = List.app drawPrim (#prims box)
        in
          Image.Buffer.snapshot buf
        end
    end
end
