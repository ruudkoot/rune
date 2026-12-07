(* Deterministic ordered Bayer 4x4 dithering, Floyd-Steinberg error diffusion,
   and Heckbert median-cut RGB(A) palette construction for Indexed8 images. *)
structure ImageQuant =
struct
  val clampInt = ImagePack.clampInt
  val clamp01 = ImagePack.clamp01

  (* Normalized 4x4 Bayer threshold matrix with entries in (-0.5, +0.5) and zero mean. *)
  val bayerTable : real vector =
    Vector.fromList (List.map (fn n => (Real.fromInt n + 0.5) / 16.0 - 0.5) [
       0,  8,  2, 10,
      12,  4, 14,  6,
       3, 11,  1,  9,
      15,  7, 13,  5
    ])

  fun bayerThreshold (x : int, y : int) : real =
    Vector.sub (bayerTable, (y mod 4) * 4 + (x mod 4))

  fun quantizeBayer (v : real, maxLevel : int, x : int, y : int) : int =
    let
      val t = bayerThreshold (x, y)
      val scaled = clamp01 v * Real.fromInt maxLevel + 0.5 + t
    in
      clampInt (0, maxLevel, Real.floor scaled)
    end

  (* ---- Heckbert median-cut palette construction ---- *)

  type bin = {
    r : int,
    g : int,
    b : int,
    cnt : int,
    sr : real,
    sg : real,
    sb : real,
    sa : real
  }

  type box = {
    lo : int,
    hi : int,
    rMin : int, rMax : int,
    gMin : int, gMax : int,
    bMin : int, bMax : int,
    totalCnt : int
  }

  fun makeBox (bins : bin array, lo : int, hi : int) : box =
    let
      val first = Array.sub (bins, lo)
      fun loop (i, rMn, rMx, gMn, gMx, bMn, bMx, tot) =
        if i >= hi then
          {lo = lo, hi = hi,
           rMin = rMn, rMax = rMx,
           gMin = gMn, gMax = gMx,
           bMin = bMn, bMax = bMx,
           totalCnt = tot}
        else
          let
            val e = Array.sub (bins, i)
            val r = #r e
            val g = #g e
            val b = #b e
          in
            loop (i + 1,
                  Int.min (rMn, r), Int.max (rMx, r),
                  Int.min (gMn, g), Int.max (gMx, g),
                  Int.min (bMn, b), Int.max (bMx, b),
                  tot + #cnt e)
          end
    in
      loop (lo + 1, #r first, #r first, #g first, #g first, #b first, #b first, #cnt first)
    end

  fun boxScore (bx : box) : real =
    if #hi bx - #lo bx < 2 then ~1.0
    else
      let
        val dr = #rMax bx - #rMin bx
        val dg = #gMax bx - #gMin bx
        val db = #bMax bx - #bMin bx
        val span = Int.max (dr, Int.max (dg, db))
      in
        if span <= 0 then ~1.0
        else Real.fromInt span * Real.fromInt (#totalCnt bx)
      end

  (* In-place deterministic mergesort on bins[lo .. hi - 1] using auxiliary array. *)
  fun sortBinsSlice (bins : bin array, aux : bin array, lo : int, hi : int,
                     key : bin -> int) : unit =
    let
      fun merge (l, m, r) =
        let
          fun copyBack (i) =
            if i >= r then ()
            else (Array.update (bins, i, Array.sub (aux, i)); copyBack (i + 1))
          fun go (i, j, k) =
            if i >= m then
              if j >= r then copyBack l
              else (Array.update (aux, k, Array.sub (bins, j)); go (i, j + 1, k + 1))
            else if j >= r then
              (Array.update (aux, k, Array.sub (bins, i)); go (i + 1, j, k + 1))
            else
              let
                val a = Array.sub (bins, i)
                val b = Array.sub (bins, j)
              in
                if key a <= key b then
                  (Array.update (aux, k, a); go (i + 1, j, k + 1))
                else
                  (Array.update (aux, k, b); go (i, j + 1, k + 1))
              end
        in
          go (l, m, l)
        end
      fun msort (l, r) =
        if r - l <= 1 then ()
        else
          let
            val m = l + (r - l) div 2
          in
            msort (l, m);
            msort (m, r);
            merge (l, m, r)
          end
    in
      msort (lo, hi)
    end

  fun splitBox (bins : bin array, aux : bin array, bx : box) : box * box =
    let
      val lo = #lo bx
      val hi = #hi bx
      val dr = #rMax bx - #rMin bx
      val dg = #gMax bx - #gMin bx
      val db = #bMax bx - #bMin bx
      val key : bin -> int =
        if dg >= dr andalso dg >= db then (fn e => #g e)
        else if dr >= db then (fn e => #r e)
        else (fn e => #b e)
      val () = sortBinsSlice (bins, aux, lo, hi, key)
      val half = #totalCnt bx div 2
      fun findMid (i, acc) =
        if i >= hi - 1 then i
        else
          let val acc' = acc + #cnt (Array.sub (bins, i))
          in
            if acc' >= half andalso i > lo then i
            else if acc' >= half then i + 1
            else findMid (i + 1, acc')
          end
      val mid = findMid (lo, 0)
    in
      (makeBox (bins, lo, mid), makeBox (bins, mid, hi))
    end

  fun boxAverageRgba (bins : bin array, bx : box) : int * int * int * int =
    let
      fun loop (i, sr, sg, sb, sa, tot) =
        if i >= #hi bx then
          let
            val inv = if tot > 0 then 1.0 / Real.fromInt tot else 0.0
          in
            (clampInt (0, 255, Real.floor (sr * inv + 0.5)),
             clampInt (0, 255, Real.floor (sg * inv + 0.5)),
             clampInt (0, 255, Real.floor (sb * inv + 0.5)),
             clampInt (0, 255, Real.floor (sa * inv + 0.5)))
          end
        else
          let val e = Array.sub (bins, i)
          in loop (i + 1, sr + #sr e, sg + #sg e, sb + #sb e, sa + #sa e, tot + #cnt e) end
    in
      loop (#lo bx, 0.0, 0.0, 0.0, 0.0, 0)
    end

  fun packRgbaKey (r : int, g : int, b : int, a : int) : Word32.word =
    Word32.orb (
      Word32.orb (Word32.<< (Word32.fromInt r, 0w24),
                  Word32.<< (Word32.fromInt g, 0w16)),
      Word32.orb (Word32.<< (Word32.fromInt b, 0w8),
                  Word32.fromInt a))

  fun unpackRgbaKey (k : Word32.word) : int * int * int * int =
    (Word32.toInt (Word32.andb (Word32.>> (k, 0w24), 0wxFF)),
     Word32.toInt (Word32.andb (Word32.>> (k, 0w16), 0wxFF)),
     Word32.toInt (Word32.andb (Word32.>> (k, 0w8), 0wxFF)),
     Word32.toInt (Word32.andb (k, 0wxFF)))

  (* Sort Word32 keys deterministically. *)
  fun sortKeys (xs : Word32.word list) : Word32.word list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            if Word32.<= (x, y) then x :: merge (xs, y :: ys)
            else y :: merge (x :: xs, ys)
      fun msort [] = []
        | msort [x] = [x]
        | msort l =
            let
              val n = List.length l div 2
            in
              merge (msort (List.take (l, n)), msort (List.drop (l, n)))
            end
    in
      msort xs
    end

  fun buildPalette {
        width : int,
        height : int,
        rgbaBytes : Word8Vector.vector,
        maxColors : int
      } : {palette : Word8Vector.vector, hasTransparent : bool, hasSemiAlpha : bool} =
    let
      val nPixels = width * height
      (* Exact-palette open-addressing set (512 slots) for images with <= maxColors unique colors. *)
      val htSize = 512
      val htUsed = Array.array (htSize, false)
      val htKey = Array.array (htSize, 0w0 : Word32.word)
      val uniqueCount = ref 0
      val overflowExact = ref false
      val hasTransparent = ref false
      val hasSemiAlpha = ref false
      val transparentCount = ref 0

      fun insertExact (k : Word32.word) : unit =
        if !overflowExact then ()
        else
          let
            val h0 = Word32.toInt (Word32.andb (Word32.xorb (k, Word32.>> (k, 0w13)), 0w511))
            fun probe slot =
              if not (Array.sub (htUsed, slot)) then
                if !uniqueCount >= maxColors then overflowExact := true
                else (Array.update (htUsed, slot, true);
                      Array.update (htKey, slot, k);
                      uniqueCount := !uniqueCount + 1)
              else if Array.sub (htKey, slot) = k then ()
              else probe ((slot + 1) mod htSize)
          in
            probe h0
          end

      fun scanExact i =
        if i >= nPixels then ()
        else
          let
            val off = i * 4
            val r = Word8.toInt (Word8Vector.sub (rgbaBytes, off))
            val g = Word8.toInt (Word8Vector.sub (rgbaBytes, off + 1))
            val b = Word8.toInt (Word8Vector.sub (rgbaBytes, off + 2))
            val a = Word8.toInt (Word8Vector.sub (rgbaBytes, off + 3))
            val () = if a < 255 then hasSemiAlpha := true else ()
            val () =
              if a < 128 then (hasTransparent := true; transparentCount := !transparentCount + 1)
              else ()
            val () = insertExact (packRgbaKey (r, g, b, a))
          in
            scanExact (i + 1)
          end

      val () = scanExact 0
    in
      if not (!overflowExact) andalso !uniqueCount > 0 then
        let
          fun collect (i, acc) =
            if i >= htSize then acc
            else if Array.sub (htUsed, i) then collect (i + 1, Array.sub (htKey, i) :: acc)
            else collect (i + 1, acc)
          val keys = sortKeys (collect (0, []))
          (* Put a transparent entry first if one exists. *)
          val (transKeys, opaqueKeys) =
            List.partition (fn k => #4 (unpackRgbaKey k) < 128) keys
          val ordered = transKeys @ opaqueKeys
          val m = List.length ordered
          val palArr = Word8Array.array (m * 4, 0w0)
          fun writeEntries (_, []) = ()
            | writeEntries (idx, k :: rest) =
                let
                  val (r, g, b, a) = unpackRgbaKey k
                  val base = idx * 4
                in
                  Word8Array.update (palArr, base, Word8.fromInt r);
                  Word8Array.update (palArr, base + 1, Word8.fromInt g);
                  Word8Array.update (palArr, base + 2, Word8.fromInt b);
                  Word8Array.update (palArr, base + 3, Word8.fromInt a);
                  writeEntries (idx + 1, rest)
                end
          val () = writeEntries (0, ordered)
        in
          {palette = Word8Array.vector palArr,
           hasTransparent = !hasTransparent,
           hasSemiAlpha = !hasSemiAlpha}
        end
      else
        (* 5-5-5 RGB histogram + Heckbert median-cut *)
        let
          val histSize = 32768
          val cntArr = Array.array (histSize, 0)
          val srArr = Array.array (histSize, 0.0)
          val sgArr = Array.array (histSize, 0.0)
          val sbArr = Array.array (histSize, 0.0)
          val saArr = Array.array (histSize, 0.0)
          val useTransparentSlot = !hasTransparent andalso maxColors >= 2

          fun fillHist i =
            if i >= nPixels then ()
            else
              let
                val off = i * 4
                val r = Word8.toInt (Word8Vector.sub (rgbaBytes, off))
                val g = Word8.toInt (Word8Vector.sub (rgbaBytes, off + 1))
                val b = Word8.toInt (Word8Vector.sub (rgbaBytes, off + 2))
                val a = Word8.toInt (Word8Vector.sub (rgbaBytes, off + 3))
              in
                if useTransparentSlot andalso a < 128 then fillHist (i + 1)
                else
                  let
                    val h = ((r div 8) * 32 + (g div 8)) * 32 + (b div 8)
                  in
                    Array.update (cntArr, h, Array.sub (cntArr, h) + 1);
                    Array.update (srArr, h, Array.sub (srArr, h) + Real.fromInt r);
                    Array.update (sgArr, h, Array.sub (sgArr, h) + Real.fromInt g);
                    Array.update (sbArr, h, Array.sub (sbArr, h) + Real.fromInt b);
                    Array.update (saArr, h, Array.sub (saArr, h) + Real.fromInt a);
                    fillHist (i + 1)
                  end
              end

          val () = fillHist 0

          fun collectBins (i, acc) =
            if i >= histSize then List.rev acc
            else
              let val c = Array.sub (cntArr, i)
              in
                if c = 0 then collectBins (i + 1, acc)
                else
                  let
                    val sr = Array.sub (srArr, i)
                    val sg = Array.sub (sgArr, i)
                    val sb = Array.sub (sbArr, i)
                    val sa = Array.sub (saArr, i)
                    val inv = 1.0 / Real.fromInt c
                    val entry : bin = {
                      r = clampInt (0, 255, Real.floor (sr * inv + 0.5)),
                      g = clampInt (0, 255, Real.floor (sg * inv + 0.5)),
                      b = clampInt (0, 255, Real.floor (sb * inv + 0.5)),
                      cnt = c,
                      sr = sr, sg = sg, sb = sb, sa = sa
                    }
                  in
                    collectBins (i + 1, entry :: acc)
                  end
              end

          val binList = collectBins (0, [])
        in
          case binList of
            [] =>
              {palette = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0],
               hasTransparent = true,
               hasSemiAlpha = true}
          | firstBin :: _ =>
              let
                val bins = Array.fromList binList
                val nBins = Array.length bins
                val aux = Array.array (nBins, firstBin)
                val budget = if useTransparentSlot then maxColors - 1 else maxColors

                fun splitLoop (boxes : box list, count : int) : box list =
                  if count >= budget then boxes
                  else
                    let
                      (* Pick splittable box with maximum boxScore. *)
                      fun pickBest ([], bestOpt, _) = bestOpt
                        | pickBest (b :: rest, bestOpt, idx) =
                            let val sc = boxScore b
                            in
                              if sc <= 0.0 then pickBest (rest, bestOpt, idx + 1)
                              else
                                case bestOpt of
                                  NONE => pickBest (rest, SOME (idx, sc, b), idx + 1)
                                | SOME (_, bestSc, _) =>
                                    if sc > bestSc then pickBest (rest, SOME (idx, sc, b), idx + 1)
                                    else pickBest (rest, bestOpt, idx + 1)
                            end
                    in
                      case pickBest (boxes, NONE, 0) of
                        NONE => boxes
                      | SOME (bestIdx, _, bestBox) =>
                          let
                            val (b1, b2) = splitBox (bins, aux, bestBox)
                            fun replaceAt (_, []) = []
                              | replaceAt (0, _ :: rest) = b1 :: b2 :: rest
                              | replaceAt (i, x :: rest) = x :: replaceAt (i - 1, rest)
                          in
                            splitLoop (replaceAt (bestIdx, boxes), count + 1)
                          end
                    end

                val finalBoxes = splitLoop ([makeBox (bins, 0, nBins)], 1)
                val opaqueColors = List.map (fn bx => boxAverageRgba (bins, bx)) finalBoxes
                val allColors =
                  if useTransparentSlot then (0, 0, 0, 0) :: opaqueColors
                  else if !hasTransparent andalso maxColors = 1 andalso !transparentCount * 2 >= nPixels then
                    [(0, 0, 0, 0)]
                  else opaqueColors
                val m = List.length allColors
                val palArr = Word8Array.array (m * 4, 0w0)
                fun writeColors (_, []) = ()
                  | writeColors (idx, (r, g, b, a) :: rest) =
                      let val base = idx * 4
                      in
                        Word8Array.update (palArr, base, Word8.fromInt r);
                        Word8Array.update (palArr, base + 1, Word8.fromInt g);
                        Word8Array.update (palArr, base + 2, Word8.fromInt b);
                        Word8Array.update (palArr, base + 3, Word8.fromInt a);
                        writeColors (idx + 1, rest)
                      end
                val () = writeColors (0, allColors)
              in
                {palette = Word8Array.vector palArr,
                 hasTransparent = !hasTransparent,
                 hasSemiAlpha = !hasSemiAlpha}
              end
        end
    end

  (* Nearest palette entry for opaque/visible RGB (optionally skipping slot 0 if reserved transparent). *)
  fun nearestRgbIndex (pal : Word8Vector.vector, startIdx : int,
                       r : int, g : int, b : int) : int =
    let
      val n = Word8Vector.length pal div 4
      val s = if startIdx < n then startIdx else 0
      fun loop (i, bestIdx, bestDist) =
        if i >= n then bestIdx
        else
          let
            val base = i * 4
            val dr = r - Word8.toInt (Word8Vector.sub (pal, base))
            val dg = g - Word8.toInt (Word8Vector.sub (pal, base + 1))
            val db = b - Word8.toInt (Word8Vector.sub (pal, base + 2))
            val d = dr * dr + dg * dg + db * db
          in
            if d = 0 then i
            else if d < bestDist then loop (i + 1, i, d)
            else loop (i + 1, bestIdx, bestDist)
          end
    in
      loop (s, s, 1000000000)
    end

  (* Map compact Rgba8 pixels to Indexed8 indices using ditherTag:
     0 = RoundNearest, 1 = OrderedBayer4x4, 2 = FloydSteinberg. *)
  fun mapToIndexed8 {
        width : int,
        height : int,
        rgbaBytes : Word8Vector.vector,
        palette : Word8Vector.vector,
        hasTransparent : bool,
        ditherTag : int
      } : Word8Vector.vector =
    let
      val nColors = Word8Vector.length palette div 4
      val transSlot =
        hasTransparent andalso nColors >= 1
        andalso Word8.toInt (Word8Vector.sub (palette, 3)) < 128
      val opaqueStart = if transSlot andalso nColors >= 2 then 1 else 0
      val out = Word8Array.array (width * height, 0w0)
    in
      case ditherTag of
        0 =>
          let
            fun loopY y =
              if y >= height then ()
              else
                let
                  val rowBase = y * width
                  fun loopX x =
                    if x >= width then ()
                    else
                      let
                        val off = (rowBase + x) * 4
                        val r = Word8.toInt (Word8Vector.sub (rgbaBytes, off))
                        val g = Word8.toInt (Word8Vector.sub (rgbaBytes, off + 1))
                        val b = Word8.toInt (Word8Vector.sub (rgbaBytes, off + 2))
                        val a = Word8.toInt (Word8Vector.sub (rgbaBytes, off + 3))
                        val idx =
                          if transSlot andalso a < 128 then 0
                          else if opaqueStart = 0 andalso a < 255 then
                            Word8.toInt (ImagePack.nearestPaletteIndex (palette, r, g, b, a))
                          else
                            nearestRgbIndex (palette, opaqueStart, r, g, b)
                      in
                        Word8Array.update (out, rowBase + x, Word8.fromInt idx);
                        loopX (x + 1)
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            Word8Array.vector out
          end
      | 1 =>
          let
            val effColors = Int.max (1, nColors - opaqueStart)
            val spread =
              Real.max (4.0, Real.min (48.0,
                48.0 / Math.pow (Real.fromInt effColors, 1.0 / 3.0)))
            fun loopY y =
              if y >= height then ()
              else
                let
                  val rowBase = y * width
                  fun loopX x =
                    if x >= width then ()
                    else
                      let
                        val off = (rowBase + x) * 4
                        val r0 = Word8.toInt (Word8Vector.sub (rgbaBytes, off))
                        val g0 = Word8.toInt (Word8Vector.sub (rgbaBytes, off + 1))
                        val b0 = Word8.toInt (Word8Vector.sub (rgbaBytes, off + 2))
                        val a0 = Word8.toInt (Word8Vector.sub (rgbaBytes, off + 3))
                      in
                        if transSlot andalso a0 < 128 then
                          (Word8Array.update (out, rowBase + x, 0w0); loopX (x + 1))
                        else
                          let
                            val delta = bayerThreshold (x, y) * spread
                            val r = clampInt (0, 255, Real.floor (Real.fromInt r0 + delta + 0.5))
                            val g = clampInt (0, 255, Real.floor (Real.fromInt g0 + delta + 0.5))
                            val b = clampInt (0, 255, Real.floor (Real.fromInt b0 + delta + 0.5))
                            val idx = nearestRgbIndex (palette, opaqueStart, r, g, b)
                          in
                            Word8Array.update (out, rowBase + x, Word8.fromInt idx);
                            loopX (x + 1)
                          end
                      end
                in loopX 0; loopY (y + 1) end
            val () = loopY 0
          in
            Word8Array.vector out
          end
      | _ =>
          (* Floyd-Steinberg error diffusion [7/16, 3/16, 5/16, 1/16] *)
          let
            val curErr = Array.array (width * 3, 0.0)
            val nextErr = Array.array (width * 3, 0.0)
            fun clampErr e =
              if e < ~64.0 then ~64.0 else if e > 64.0 then 64.0 else e
            fun addErr (arr, x, dr, dg, db, w) =
              if x < 0 orelse x >= width then ()
              else
                let val base = x * 3
                in
                  Array.update (arr, base, Array.sub (arr, base) + dr * w);
                  Array.update (arr, base + 1, Array.sub (arr, base + 1) + dg * w);
                  Array.update (arr, base + 2, Array.sub (arr, base + 2) + db * w)
                end
            fun clearArr (arr, i) =
              if i >= Array.length arr then ()
              else (Array.update (arr, i, 0.0); clearArr (arr, i + 1))
            fun copyErr i =
              if i >= width * 3 then ()
              else (Array.update (curErr, i, Array.sub (nextErr, i));
                    Array.update (nextErr, i, 0.0);
                    copyErr (i + 1))
            val w7 = 7.0 / 16.0
            val w3 = 3.0 / 16.0
            val w5 = 5.0 / 16.0
            val w1 = 1.0 / 16.0
            fun loopY y =
              if y >= height then ()
              else
                let
                  val rowBase = y * width
                  fun loopX x =
                    if x >= width then ()
                    else
                      let
                        val off = (rowBase + x) * 4
                        val r0 = Real.fromInt (Word8.toInt (Word8Vector.sub (rgbaBytes, off)))
                        val g0 = Real.fromInt (Word8.toInt (Word8Vector.sub (rgbaBytes, off + 1)))
                        val b0 = Real.fromInt (Word8.toInt (Word8Vector.sub (rgbaBytes, off + 2)))
                        val a0 = Word8.toInt (Word8Vector.sub (rgbaBytes, off + 3))
                      in
                        if transSlot andalso a0 < 128 then
                          (Word8Array.update (out, rowBase + x, 0w0); loopX (x + 1))
                        else
                          let
                            val eb = x * 3
                            val tr = Real.max (0.0, Real.min (255.0, r0 + Array.sub (curErr, eb)))
                            val tg = Real.max (0.0, Real.min (255.0, g0 + Array.sub (curErr, eb + 1)))
                            val tb = Real.max (0.0, Real.min (255.0, b0 + Array.sub (curErr, eb + 2)))
                            val ri = clampInt (0, 255, Real.floor (tr + 0.5))
                            val gi = clampInt (0, 255, Real.floor (tg + 0.5))
                            val bi = clampInt (0, 255, Real.floor (tb + 0.5))
                            val idx = nearestRgbIndex (palette, opaqueStart, ri, gi, bi)
                            val pBase = idx * 4
                            val pr = Real.fromInt (Word8.toInt (Word8Vector.sub (palette, pBase)))
                            val pg = Real.fromInt (Word8.toInt (Word8Vector.sub (palette, pBase + 1)))
                            val pb = Real.fromInt (Word8.toInt (Word8Vector.sub (palette, pBase + 2)))
                            val er = clampErr (tr - pr)
                            val eg = clampErr (tg - pg)
                            val ebv = clampErr (tb - pb)
                          in
                            Word8Array.update (out, rowBase + x, Word8.fromInt idx);
                            addErr (curErr, x + 1, er, eg, ebv, w7);
                            addErr (nextErr, x - 1, er, eg, ebv, w3);
                            addErr (nextErr, x, er, eg, ebv, w5);
                            addErr (nextErr, x + 1, er, eg, ebv, w1);
                            loopX (x + 1)
                          end
                      end
                in
                  loopX 0;
                  copyErr 0;
                  loopY (y + 1)
                end
            val () = clearArr (curErr, 0)
            val () = clearArr (nextErr, 0)
            val () = loopY 0
          in
            Word8Array.vector out
          end
    end
end
