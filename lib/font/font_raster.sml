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

  (* ---- Bounded LRU Cache ---- *)

  type cache_key = string

  type cache_entry = {
    key : cache_key,
    bitmap : glyph_bitmap,
    bytes : int,
    lastUsed : int
  }

  type cache = {
    maxEntries : int,
    maxBytes : int,
    entries : cache_entry list ref,
    curEntries : int ref,
    curBytes : int ref,
    hits : int ref,
    misses : int ref,
    clock : int ref
  }

  fun createCache {maxEntries : int, maxBytes : int} : cache = {
    maxEntries = Int.max (0, maxEntries),
    maxBytes = Int.max (0, maxBytes),
    entries = ref [],
    curEntries = ref 0,
    curBytes = ref 0,
    hits = ref 0,
    misses = ref 0,
    clock = ref 0
  }

  fun cacheStats (c : cache) : {entries : int, bytes : int, hits : int, misses : int} = {
    entries = !(#curEntries c),
    bytes = !(#curBytes c),
    hits = !(#hits c),
    misses = !(#misses c)
  }

  fun fontKey (font : OpenType.font) : string =
    let
      val fam = case OpenType.familyName font of SOME s => s | NONE => ""
      val sty = case OpenType.styleName font of SOME s => s | NONE => ""
      val ps = case OpenType.postScriptName font of SOME s => s | NONE => ""
      val m = OpenType.metrics font
    in
      fam ^ "|" ^ sty ^ "|" ^ ps ^ "|" ^ Int.toString (#numGlyphs m) ^ "|" ^ Int.toString (#unitsPerEm m)
    end

  fun makeKey (font : OpenType.font, gid : int, sizePx : real,
               subX : real, subY : real, hint : hint_mode, kind : mask_kind) : cache_key =
    let
      val qSz = Real.round (sizePx * 64.0)
      val qX = Real.round (subX * 16.0)
      val qY = Real.round (subY * 16.0)
      val hTag = case hint of HintNone => "N" | HintAutoGrid => "A"
      val kTag =
        case kind of
          GrayscaleAA => "G"
        | SubpixelLcdRgb => "L"
        | Sdf {spreadPx} => "S" ^ Int.toString (Real.round (spreadPx * 16.0))
    in
      fontKey font ^ "#" ^ Int.toString gid ^ "#" ^ Int.toString qSz
      ^ "#" ^ Int.toString qX ^ "#" ^ Int.toString qY ^ "#" ^ hTag ^ "#" ^ kTag
    end

  fun cacheLookup (c : cache, key : cache_key) : glyph_bitmap option =
    let
      fun find ([], _) = NONE
        | find ((e : cache_entry) :: rest, front) =
            if #key e = key then
              let
                val t = !(#clock c) + 1
                val () = #clock c := t
                val upd = {key = #key e, bitmap = #bitmap e, bytes = #bytes e, lastUsed = t}
              in
                #entries c := upd :: (List.revAppend (front, rest));
                #hits c := !(#hits c) + 1;
                SOME (#bitmap e)
              end
            else find (rest, e :: front)
    in
      find (!(#entries c), [])
    end

  fun cacheInsert (c : cache, key : cache_key, bm : glyph_bitmap) : unit =
    let
      val sz = Word8Vector.length (#data bm) + 64
      val () = #misses c := !(#misses c) + 1
    in
      if #maxEntries c <= 0 orelse #maxBytes c <= 0 orelse sz > #maxBytes c then ()
      else
        let
          val t = !(#clock c) + 1
          val () = #clock c := t
          val newEntry : cache_entry = {key = key, bitmap = bm, bytes = sz, lastUsed = t}
          fun evict (es : cache_entry list, cnt : int, bts : int) =
            if cnt <= #maxEntries c andalso bts <= #maxBytes c then (es, cnt, bts)
            else
              case List.rev es of
                [] => ([], 0, 0)
              | victim :: restRev =>
                  evict (List.rev restRev, cnt - 1, bts - #bytes victim)
          val (es', cnt', bts') =
            evict (newEntry :: !(#entries c), !(#curEntries c) + 1, !(#curBytes c) + sz)
        in
          #entries c := es';
          #curEntries c := cnt';
          #curBytes c := bts'
        end
    end

  (* ---- Analytical Signed-Trapezoid Scanline Rasterizer (ftgrays/zeno) ---- *)

  fun clamp01 (x : real) : real =
    if x <= 0.0 then 0.0 else if x >= 1.0 then 1.0 else x

  fun toByte (x : real) : Word8.word =
    Word8.fromInt (Int.max (0, Int.min (255, Real.round (clamp01 x * 255.0))))

  fun flattenContour (tol : real) (segs : G.segment list) : (real * real * real * real) list =
    let
      fun segEdges (seg, acc) =
        let
          val pts = G.flattenSegment (tol, seg)
          fun pairs ([], a) = a
            | pairs ([_], a) = a
            | pairs (p0 :: (rest as (p1 :: _)), a) =
                pairs (rest, (#x p0, #y p0, #x p1, #y p1) :: a)
        in pairs (pts, acc) end
    in
      List.rev (List.foldl segEdges [] segs)
    end

  (* Rasterize closed contours (in bitmap-local Y-down coords [0..w] x [0..h])
     into exact analytical per-pixel coverage array of length w * h in [0, 1]. *)
  fun rasterizeAnalytical (w : int, h : int, edges : (real * real * real * real) list)
      : real array =
    let
      val nPix = w * h
      val cover = Array.array (nPix, 0.0)
      val area = Array.array (nPix, 0.0)
      val leftCover = Array.array (h, 0.0)
      val wf = Real.fromInt w
      val hf = Real.fromInt h

      (* Deposit a single monotonic segment within a single integer scanline row iy *)
      fun depositRowSeg (iy : int, x0 : real, y0 : real, x1 : real, y1 : real) : unit =
        let
          val dy = y1 - y0
        in
          if Real.abs dy < 1.0e~12 then ()
          else
            let
              val rowOff = iy * w
              fun addCell (ix : int, cx0 : real, cx1 : real, cdy : real) =
                if ix < 0 then
                  Array.update (leftCover, iy, Array.sub (leftCover, iy) + cdy)
                else if ix >= w then ()
                else
                  let
                    val fx0 = cx0 - Real.fromInt ix
                    val fx1 = cx1 - Real.fromInt ix
                    val idx = rowOff + ix
                  in
                    Array.update (cover, idx, Array.sub (cover, idx) + cdy);
                    Array.update (area, idx, Array.sub (area, idx) + cdy * 0.5 * (fx0 + fx1))
                  end

              val dx = x1 - x0
            in
              if Real.abs dx < 1.0e~12 then
                let val ix = Real.floor x0
                in addCell (ix, x0, x1, dy) end
              else
                let
                  val goingRight = x1 > x0
                  val xStart = x0
                  val xEnd = x1
                  val stepX = if goingRight then 1 else ~1
                  val firstIx =
                    if goingRight then Real.floor xStart
                    else
                      let val fl = Real.floor xStart
                      in if Real.== (Real.fromInt fl, xStart) then fl - 1 else fl end
                  val lastIx =
                    if goingRight then
                      let val fl = Real.floor xEnd
                      in if Real.== (Real.fromInt fl, xEnd) then fl - 1 else fl end
                    else Real.floor xEnd

                  fun walkCols (ix : int, curX : real, curY : real) =
                    if ix = lastIx then
                      addCell (ix, curX, xEnd, y1 - curY)
                    else
                      let
                        val nextX = Real.fromInt (if goingRight then ix + 1 else ix)
                        val t = (nextX - x0) / dx
                        val nextY = y0 + t * dy
                      in
                        addCell (ix, curX, nextX, nextY - curY);
                        walkCols (ix + stepX, nextX, nextY)
                      end
                in
                  if firstIx = lastIx then addCell (firstIx, xStart, xEnd, dy)
                  else walkCols (firstIx, xStart, y0)
                end
            end
        end

      (* Clip & step an oriented edge across integer scanline rows [0, h-1] *)
      fun rasterEdge (x0 : real, y0 : real, x1 : real, y1 : real) : unit =
        let val dy = y1 - y0
        in
          if Real.abs dy < 1.0e~12 then ()
          else
            let
              val minY = Real.min (y0, y1)
              val maxY = Real.max (y0, y1)
            in
              if maxY <= 0.0 orelse minY >= hf then ()
              else
                let
                  val goingDown = y1 > y0
                  val dx = x1 - x0
                  fun xAtY y = x0 + (y - y0) * dx / dy
                  (* Clip vertically to [0, hf] *)
                  val (cy0, cx0) =
                    if goingDown then
                      if y0 < 0.0 then (0.0, xAtY 0.0) else (y0, x0)
                    else
                      if y0 > hf then (hf, xAtY hf) else (y0, x0)
                  val (cy1, cx1) =
                    if goingDown then
                      if y1 > hf then (hf, xAtY hf) else (y1, x1)
                    else
                      if y1 < 0.0 then (0.0, xAtY 0.0) else (y1, x1)

                  val firstIy =
                    if goingDown then Int.max (0, Int.min (h - 1, Real.floor cy0))
                    else
                      let val fl = Real.floor cy0
                          val raw = if Real.== (Real.fromInt fl, cy0) then fl - 1 else fl
                      in Int.max (0, Int.min (h - 1, raw)) end
                  val lastIy =
                    if goingDown then
                      let val fl = Real.floor cy1
                          val raw = if Real.== (Real.fromInt fl, cy1) then fl - 1 else fl
                      in Int.max (0, Int.min (h - 1, raw)) end
                    else Int.max (0, Int.min (h - 1, Real.floor cy1))
                  val stepY = if goingDown then 1 else ~1

                  fun walkRows (iy : int, curX : real, curY : real) =
                    if iy = lastIy then
                      depositRowSeg (iy, curX, curY, cx1, cy1)
                    else
                      let
                        val nextY = Real.fromInt (if goingDown then iy + 1 else iy)
                        val nextX = xAtY nextY
                      in
                        depositRowSeg (iy, curX, curY, nextX, nextY);
                        walkRows (iy + stepY, nextX, nextY)
                      end
                in
                  if Real.abs (cy1 - cy0) < 1.0e~12 then ()
                  else if firstIy = lastIy then depositRowSeg (firstIy, cx0, cy0, cx1, cy1)
                  else walkRows (firstIy, cx0, cy0)
                end
            end
        end

      val () = List.app rasterEdge edges
      val out = Array.array (nPix, 0.0)
      fun sweepRow iy =
        if iy >= h then ()
        else
          let
            val rowOff = iy * w
            fun sweepCol (ix, pref) =
              if ix >= w then ()
              else
                let
                  val idx = rowOff + ix
                  val pref' = pref + Array.sub (cover, idx)
                  val cov = clamp01 (Real.abs (pref' - Array.sub (area, idx)))
                in
                  Array.update (out, idx, cov);
                  sweepCol (ix + 1, pref')
                end
          in
            sweepCol (0, Array.sub (leftCover, iy));
            sweepRow (iy + 1)
          end
      val () = sweepRow 0
      val _ = wf
    in
      out
    end

  (* ---- Exact Signed Euclidean Distance Field (Sdf) ---- *)

  fun pointToSegDistSq (px : real, py : real, x0 : real, y0 : real, x1 : real, y1 : real) : real =
    let
      val dx = x1 - x0
      val dy = y1 - y0
      val lenSq = dx * dx + dy * dy
    in
      if lenSq < 1.0e~12 then
        let val ex = px - x0; val ey = py - y0 in ex * ex + ey * ey end
      else
        let
          val t = clamp01 (((px - x0) * dx + (py - y0) * dy) / lenSq)
          val cx = x0 + t * dx
          val cy = y0 + t * dy
          val ex = px - cx
          val ey = py - cy
        in ex * ex + ey * ey end
    end

  fun windingAt (px : real, py : real, edges : (real * real * real * real) list) : int =
    let
      fun step ((x0, y0, x1, y1), w) =
        if y0 <= py then
          if y1 > py andalso (x1 - x0) * (py - y0) - (px - x0) * (y1 - y0) > 0.0 then w + 1
          else w
        else
          if y1 <= py andalso (x1 - x0) * (py - y0) - (px - x0) * (y1 - y0) < 0.0 then w - 1
          else w
    in List.foldl step 0 edges end

  fun rasterizeSdf (w : int, h : int, spreadPx : real, edges : (real * real * real * real) list)
      : Word8Vector.vector =
    let
      val sp = Real.max (0.5, spreadPx)
      val arr = Word8Array.array (w * h, 0w0)
      fun row iy =
        if iy >= h then ()
        else
          let
            val py = Real.fromInt iy + 0.5
            fun col ix =
              if ix >= w then ()
              else
                let
                  val px = Real.fromInt ix + 0.5
                  val minSq =
                    List.foldl (fn ((x0, y0, x1, y1), best) =>
                      Real.min (best, pointToSegDistSq (px, py, x0, y0, x1, y1)))
                      (sp * sp * 4.0) edges
                  val d = Math.sqrt minSq
                  val inside = windingAt (px, py, edges) <> 0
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
    if sizePx <= 0.0 orelse not (Real.isFinite sizePx) then emptyBitmap kind
    else
      let
        val m = OpenType.metrics font
        val upm = Real.fromInt (Int.max (1, #unitsPerEm m))
        val scale = sizePx / upm
        val out = OpenTypeOutline.glyphOutline (font, gid)
                  handle OpenType.OpenTypeError _ =>
                    {glyphId = gid, advanceWidth = 0, lsb = 0, bbox = G.EmptyBox, contours = []}
      in
        if List.null (#contours out) then emptyBitmap kind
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

            val rawEdges = List.concat (List.map (flattenContour 0.05) screenContours)
          in
            case rawEdges of
              [] => emptyBitmap kind
            | (ax0, ay0, ax1, ay1) :: rest =>
                let
                  val (minX, minY, maxX, maxY) =
                    List.foldl (fn ((x0, y0, x1, y1), (lx, ly, hx, hy)) =>
                      (Real.min (lx, Real.min (x0, x1)),
                       Real.min (ly, Real.min (y0, y1)),
                       Real.max (hx, Real.max (x0, x1)),
                       Real.max (hy, Real.max (y0, y1))))
                      (Real.min (ax0, ax1), Real.min (ay0, ay1),
                       Real.max (ax0, ax1), Real.max (ay0, ay1)) rest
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
                          val ox = Real.fromInt xMinI
                          val oy = Real.fromInt yMinI
                          val localEdges =
                            List.map (fn (x0, y0, x1, y1) => (x0 - ox, y0 - oy, x1 - ox, y1 - oy)) rawEdges
                          val cov = rasterizeAnalytical (rawW, rawH, localEdges)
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
                          val subW = wPx * 3
                          val ox = Real.fromInt (xMinI - 1)
                          val oy = Real.fromInt yMinI
                          val subEdges =
                            List.map (fn (x0, y0, x1, y1) =>
                              ((x0 - ox) * 3.0, y0 - oy, (x1 - ox) * 3.0, y1 - oy)) rawEdges
                          val cov3 = rasterizeAnalytical (subW, rawH, subEdges)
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
                    | Sdf {spreadPx} =>
                        let
                          val pad = Int.max (1, Int.min (64, Real.ceil (Real.max (0.5, spreadPx))))
                          val wSdf = rawW + 2 * pad
                          val hSdf = rawH + 2 * pad
                        in
                          if wSdf > maxRasterDim orelse hSdf > maxRasterDim
                             orelse wSdf * hSdf > maxRasterPixels then
                            emptyBitmap kind
                          else
                            let
                              val ox = Real.fromInt (xMinI - pad)
                              val oy = Real.fromInt (yMinI - pad)
                              val localEdges =
                                List.map (fn (x0, y0, x1, y1) => (x0 - ox, y0 - oy, x1 - ox, y1 - oy)) rawEdges
                              val data = rasterizeSdf (wSdf, hSdf, spreadPx, localEdges)
                            in
                              {
                                leftPx = xMinI - pad,
                                topPx = ~yMinI + pad,
                                width = wSdf,
                                height = hSdf,
                                stride = wSdf,
                                kind = Sdf {spreadPx = spreadPx},
                                data = data
                              }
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
    if #sizePx req <= 0.0 orelse not (Real.isFinite (#sizePx req))
       orelse not (Real.isFinite (#subpixelX req)) orelse not (Real.isFinite (#subpixelY req))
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

  (* ---- Linear-Light sRGB Compositing Helpers ---- *)

  fun srgbByteToLin (b : Word8.word) : real =
    let val c = Real.fromInt (Word8.toInt b) / 255.0
    in
      if c <= 0.04045 then c / 12.92
      else Math.pow ((c + 0.055) / 1.055, 2.4)
    end

  fun linToSrgbByte (v : real) : Word8.word =
    let
      val c = clamp01 v
      val s =
        if c <= 0.0031308 then c * 12.92
        else 1.055 * Math.pow (c, 1.0 / 2.4) - 0.055
    in toByte s end

  fun blendPixelGray (buf : Image.Buffer.buffer, x : int, y : int,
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
        val outR = effA * fgR + bgR * invA
        val outG = effA * fgG + bgG * invA
        val outB = effA * fgB + bgB * invA
      in
        Image.Buffer.setRgba8 (buf, x, y,
          (linToSrgbByte outR, linToSrgbByte outG, linToSrgbByte outB, toByte outA))
      end

  fun blendPixelLcd (buf : Image.Buffer.buffer, x : int, y : int,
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
        val outR = aR * fgR + bgR * (1.0 - aR)
        val outG = aG * fgG + bgG * (1.0 - aG)
        val outB = aB * fgB + bgB * (1.0 - aB)
        val aMax = Real.max (aR, Real.max (aG, aB))
        val outA = aMax + bgA * (1.0 - aMax)
      in
        Image.Buffer.setRgba8 (buf, x, y,
          (linToSrgbByte outR, linToSrgbByte outG, linToSrgbByte outB, toByte outA))
      end

  fun blitBitmap (buf : Image.Buffer.buffer, originX : int, originY : int,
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
                          in blendPixelLcd (buf, dx, dy, fgR, fgG, fgB, aR, aG, aB) end
                        else
                          let val a = Real.fromInt (Word8.toInt (Word8Vector.sub (data, iy * stride + ix))) / 255.0 * fgA
                          in blendPixelGray (buf, dx, dy, fgR, fgG, fgB, a) end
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
  fun blendRuleRect (buf : Image.Buffer.buffer, x0 : real, y0 : real, x1 : real, y1 : real,
                     fgR : real, fgG : real, fgB : real, fgA : real) : unit =
    let
      val imgW = Image.Buffer.width buf
      val imgH = Image.Buffer.height buf
      val ix0 = Int.max (0, Real.floor x0)
      val ix1 = Int.min (imgW, Real.ceil x1)
      val iy0 = Int.max (0, Real.floor y0)
      val iy1 = Int.min (imgH, Real.ceil y1)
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
                  blendPixelGray (buf, ix, iy, fgR, fgG, fgB, xCov * yCov * fgA);
                  col (ix + 1)
                end
          in col ix0; row (iy + 1) end
    in
      if ix0 < ix1 andalso iy0 < iy1 then row iy0 else ()
    end

  fun quantizeSubpixel (f : real) : int * real =
    let
      val i = Real.floor f
      val frac = f - Real.fromInt i
      val q = Real.fromInt (Real.round (frac * 4.0)) / 4.0
    in
      if q >= 1.0 then (i + 1, 0.0) else (i, q)
    end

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
      val lin = Color.toLinearRgb (#color cfg)
      val fgR = #r lin
      val fgG = #g lin
      val fgB = #b lin
      val fgA = #a lin
      val ptToPx = #dpi cfg / 72.0
      val kind = if #lcd cfg then SubpixelLcdRgb else GrayscaleAA

      fun drawLine (ln : FontLayout.line) : unit =
        let
          val baseScreenY = #yPx cfg + #baselineYPt ln * ptToPx
          fun drawGlyph (g : FontLayout.positioned_glyph) : unit =
            let
              val gx = #xPx cfg + #xPt g * ptToPx
              val gy = baseScreenY - #yPt g * ptToPx
              val (ix, sx) = quantizeSubpixel gx
              val (iy, sy) = quantizeSubpixel gy
              val bm = rasterizeGlyph c {
                font = #font g,
                glyphId = #glyphId g,
                sizePx = #sizePt g * ptToPx,
                subpixelX = sx,
                subpixelY = sy,
                hint = #hint cfg,
                kind = kind
              }
            in
              blitBitmap (buf, ix, iy, fgR, fgG, fgB, fgA, bm)
            end
          fun drawRule (r : FontLayout.rule_box) : unit =
            let
              val rx0 = #xPx cfg + #xPt r * ptToPx
              val rx1 = rx0 + #widthPt r * ptToPx
              val ry1 = baseScreenY - #yPt r * ptToPx
              val ry0 = ry1 - #heightPt r * ptToPx
            in
              blendRuleRect (buf, rx0, ry0, rx1, ry1, fgR, fgG, fgB, fgA)
            end
        in
          List.app drawGlyph (#glyphs ln);
          List.app drawRule (#rules ln)
        end

      val () = List.app drawLine (#lines para)
    in
      Image.Buffer.freeze buf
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
      val lin = Color.toLinearRgb (#color cfg)
      val fgR = #r lin
      val fgG = #g lin
      val fgB = #b lin
      val fgA = #a lin
      val ptToPx = #dpi cfg / 72.0

      fun drawPrim (FontMath.MathGlyph g) =
            let
              val gx = #xPx cfg + #xPt g * ptToPx
              val gy = #yPx cfg - #yPt g * ptToPx
              val (ix, sx) = quantizeSubpixel gx
              val (iy, sy) = quantizeSubpixel gy
              val bm = rasterizeGlyph c {
                font = #font g,
                glyphId = #glyphId g,
                sizePx = #sizePt g * ptToPx,
                subpixelX = sx,
                subpixelY = sy,
                hint = HintNone,
                kind = GrayscaleAA
              }
            in
              blitBitmap (buf, ix, iy, fgR, fgG, fgB, fgA, bm)
            end
        | drawPrim (FontMath.MathRule r) =
            let
              val rx0 = #xPx cfg + #xPt r * ptToPx
              val rx1 = rx0 + #widthPt r * ptToPx
              val ry1 = #yPx cfg - #yPt r * ptToPx
              val ry0 = ry1 - #heightPt r * ptToPx
            in
              blendRuleRect (buf, rx0, ry0, rx1, ry1, fgR, fgG, fgB, fgA)
            end

      val () = List.app drawPrim (#prims box)
    in
      Image.Buffer.freeze buf
    end
end
