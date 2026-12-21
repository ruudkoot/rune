(* Scientific FITS-to-`Image.t` intensity intervals, non-linear astronomical
   stretches, colormap rendering, and Lupton et al. (2004) RGB composites.

   Implements: ASTRO_IMAGE *)
structure AstroImage :> ASTRO_IMAGE =
struct
  datatype interval =
      MinMax
    | Percentile of real
    | AsymmetricPercentile of {lowPct : real, highPct : real}
    | ZScale of {contrast : real, nSamples : int}
    | Manual of {vmin : real, vmax : real}

  datatype stretch =
      Linear
    | Sqrt
    | Squared
    | Log of {a : real}
    | Asinh of {a : real}
    | Sinh of {a : real}
    | Power of {exponent : real}
    | HistEq of {bins : int}

  type render_config = {
    interval : interval,
    stretch : stretch,
    palette : (real * Color.t) list,
    invertPalette : bool,
    nanColor : Color.t,
    flipY : bool
  }

  type lupton_config = {
    minimum : real * real * real,
    stretch : real,
    q : real,
    flipY : bool
  }

  val grayscalePalette : (real * Color.t) list = [
    (0.0, Color.black),
    (1.0, Color.white)
  ]

  val defaultRenderConfig : render_config = {
    interval = ZScale {contrast = 0.25, nSamples = 1000},
    stretch = Asinh {a = 0.1},
    palette = ColorPalette.magma,
    invertPalette = false,
    nanColor = Color.fromRgb8 (32, 32, 36),
    flipY = true
  }

  fun fail (code, ctx, msg) =
    raise AstroError.AstroError {code = code, context = ctx, message = msg}

  fun invalidArg (ctx, msg) = fail (AstroError.InvalidArgument, ctx, msg)
  fun missingErr (ctx, msg) = fail (AstroError.MissingData, ctx, msg)

  fun ensureFinite (ctx, name, x) =
    if Real.isFinite x then x
    else invalidArg (ctx, name ^ " must be finite")

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun asinhReal (x : real) : real =
    if x >= 0.0 then
      Math.ln (x + Math.sqrt (x * x + 1.0))
    else
      ~(Math.ln (~x + Math.sqrt (x * x + 1.0)))

  fun sinhReal (x : real) : real =
    0.5 * (Math.exp x - Math.exp (~x))

  fun require2d (ctx : string, arr : FitsArray.t) : int * int =
    case FitsArray.shape arr of
      [w, h] =>
        if w <= 0 orelse h <= 0 then
          invalidArg (ctx, "2D FitsArray dimensions must be positive")
        else (w, h)
    | _ => invalidArg (ctx, "expected a 2D FitsArray")

  fun sampleUniformGrid (w : int, h : int, nSamples : int, vals : real vector) : real list =
    let
      val total = w * h
    in
      if total <= nSamples then
        let
          fun collect (i, acc) =
            if i >= total then acc
            else
              let val v = Vector.sub (vals, i)
              in if Real.isFinite v then collect (i + 1, v :: acc) else collect (i + 1, acc) end
        in
          collect (0, [])
        end
      else
        let
          val ratio = Math.sqrt (Real.fromInt total / Real.fromInt nSamples)
          val stepX = Int.max (1, Real.floor ratio)
          val stepY = Int.max (1, Real.floor ratio)
          fun loopY (y, cnt, acc) =
            if y >= h orelse cnt >= nSamples then (cnt, acc)
            else
              let
                fun loopX (x, c, a) =
                  if x >= w orelse c >= nSamples then (c, a)
                  else
                    let val v = Vector.sub (vals, y * w + x)
                    in
                      if Real.isFinite v then loopX (x + stepX, c + 1, v :: a)
                      else loopX (x + stepX, c, a)
                    end
                val (cnt', acc') = loopX (0, cnt, acc)
              in
                loopY (y + stepY, cnt', acc')
              end
          val (cnt, acc) = loopY (0, 0, [])
        in
          if cnt > 0 then acc
          else
            let
              val linStep = Int.max (1, total div nSamples)
              fun scan (i, c, a) =
                if i >= total orelse c >= nSamples then a
                else
                  let val v = Vector.sub (vals, i)
                  in
                    if Real.isFinite v then scan (i + linStep, c + 1, v :: a)
                    else scan (i + 1, c, a)
                  end
            in
              scan (0, 0, [])
            end
        end
    end

  fun zscaleInterval (contrast : real, nSamples : int, w : int, h : int, vals : real vector)
      : {vmin : real, vmax : real} =
    let
      val ctx = "AstroImage.computeInterval"
      val rawSamples = sampleUniformGrid (w, h, nSamples, vals)
      val sortedList = ListSort.sort Real.compare rawSamples
      val samples = Vector.fromList sortedList
      val m = Vector.length samples
    in
      if m = 0 then
        missingErr (ctx, "no finite pixels available for ZScale")
      else if m = 1 then
        let val v = Vector.sub (samples, 0)
        in {vmin = v, vmax = v} end
      else
        let
          val zmin = Vector.sub (samples, 0)
          val zmax = Vector.sub (samples, m - 1)
        in
          if Real.== (zmin, zmax) orelse m < 5 then
            {vmin = zmin, vmax = zmax}
          else
            let
              val center = 0.5 * Real.fromInt (m - 1)
              val midpoint =
                if m mod 2 = 1 then Vector.sub (samples, m div 2)
                else 0.5 * (Vector.sub (samples, m div 2 - 1) + Vector.sub (samples, m div 2))
              val minPixels = Int.max (5, m div 2)
              val good = Array.array (m, true)
              val kRej = 2.5
              val maxIters = 5

              fun fitActive () =
                let
                  fun accLoop (i, n, sx, sy, sxx, sxy) =
                    if i >= m then (n, sx, sy, sxx, sxy)
                    else if not (Array.sub (good, i)) then accLoop (i + 1, n, sx, sy, sxx, sxy)
                    else
                      let
                        val x = Real.fromInt i - center
                        val y = Vector.sub (samples, i)
                      in
                        accLoop (i + 1, n + 1, sx + x, sy + y, sxx + x * x, sxy + x * y)
                      end
                  val (n, sx, sy, sxx, sxy) = accLoop (0, 0, 0.0, 0.0, 0.0, 0.0)
                in
                  if n < minPixels then NONE
                  else
                    let
                      val nf = Real.fromInt n
                      val denom = nf * sxx - sx * sx
                    in
                      if denom <= 1.0e~18 then NONE
                      else
                        let
                          val slope = (nf * sxy - sx * sy) / denom
                          val intercept = (sy - slope * sx) / nf
                          fun sumSq (i, s2) =
                            if i >= m then s2
                            else if not (Array.sub (good, i)) then sumSq (i + 1, s2)
                            else
                              let
                                val x = Real.fromInt i - center
                                val r = Vector.sub (samples, i) - (intercept + slope * x)
                              in
                                sumSq (i + 1, s2 + r * r)
                              end
                          val rms = Math.sqrt (sumSq (0, 0.0) / nf)
                        in
                          SOME (slope, intercept, rms)
                        end
                    end
                end

              fun iterate (iter, lastSlopeOpt) =
                if iter >= maxIters then lastSlopeOpt
                else
                  case fitActive () of
                    NONE => lastSlopeOpt
                  | SOME (slope, intercept, rms) =>
                      if rms <= 0.0 then SOME slope
                      else
                        let
                          val thresh = kRej * rms
                          fun reject (i, changed) =
                            if i >= m then changed
                            else if not (Array.sub (good, i)) then reject (i + 1, changed)
                            else
                              let
                                val x = Real.fromInt i - center
                                val r = Real.abs (Vector.sub (samples, i) - (intercept + slope * x))
                              in
                                if r > thresh then (Array.update (good, i, false); reject (i + 1, true))
                                else reject (i + 1, changed)
                              end
                          val changed = reject (0, false)
                        in
                          if not changed then SOME slope
                          else iterate (iter + 1, SOME slope)
                        end
            in
              case iterate (0, NONE) of
                NONE => {vmin = zmin, vmax = zmax}
              | SOME slope =>
                  if not (Real.isFinite slope) orelse slope <= 0.0 then
                    {vmin = zmin, vmax = zmax}
                  else
                    let
                      val scaledSlope = slope / contrast
                      val z1 = Real.max (zmin, midpoint + scaledSlope * (0.0 - center))
                      val z2 = Real.min (zmax, midpoint + scaledSlope * (Real.fromInt (m - 1) - center))
                    in
                      if z1 <= z2 then {vmin = z1, vmax = z2}
                      else {vmin = zmin, vmax = zmax}
                    end
            end
        end
    end

  fun computeInterval (iv : interval, arr : FitsArray.t) : {vmin : real, vmax : real} =
    let
      val ctx = "AstroImage.computeInterval"
      val (w, h) = require2d (ctx, arr)
    in
      case iv of
        Manual {vmin, vmax} =>
          let
            val lo = ensureFinite (ctx, "vmin", vmin)
            val hi = ensureFinite (ctx, "vmax", vmax)
          in
            if lo > hi then invalidArg (ctx, "Manual vmin must be <= vmax")
            else {vmin = lo, vmax = hi}
          end
      | MinMax =>
          let
            val st = FitsArray.computeStats arr
          in
            if #validCount st = 0 then
              missingErr (ctx, "array has no finite pixels")
            else
              {vmin = #minVal st, vmax = #maxVal st}
          end
      | Percentile pct =>
          let
            val p = ensureFinite (ctx, "percentile", pct)
            val () =
              if p <= 0.0 orelse p > 100.0 then
                invalidArg (ctx, "Percentile must be in (0.0, 100.0]")
              else ()
            val loP = 50.0 - 0.5 * p
            val hiP = 50.0 + 0.5 * p
          in
            case FitsArray.percentiles ([loP, hiP], arr) of
              [lo, hi] =>
                if not (Real.isFinite lo) orelse not (Real.isFinite hi) then
                  missingErr (ctx, "array has no finite pixels")
                else {vmin = lo, vmax = hi}
            | _ => missingErr (ctx, "failed to compute percentiles")
          end
      | AsymmetricPercentile {lowPct, highPct} =>
          let
            val loP = ensureFinite (ctx, "lowPct", lowPct)
            val hiP = ensureFinite (ctx, "highPct", highPct)
            val () =
              if loP < 0.0 orelse hiP > 100.0 orelse loP > hiP then
                invalidArg (ctx, "percentiles must satisfy 0 <= lowPct <= highPct <= 100")
              else ()
          in
            case FitsArray.percentiles ([loP, hiP], arr) of
              [lo, hi] =>
                if not (Real.isFinite lo) orelse not (Real.isFinite hi) then
                  missingErr (ctx, "array has no finite pixels")
                else {vmin = lo, vmax = hi}
            | _ => missingErr (ctx, "failed to compute percentiles")
          end
      | ZScale {contrast, nSamples} =>
          let
            val c = ensureFinite (ctx, "contrast", contrast)
            val () =
              if c <= 0.0 then invalidArg (ctx, "ZScale contrast must be positive")
              else if nSamples < 1 then invalidArg (ctx, "ZScale nSamples must be >= 1")
              else ()
            val vals = FitsArray.toPhysicalReals arr
          in
            zscaleInterval (c, nSamples, w, h, vals)
          end
    end

  fun validateStretch (ctx : string, st : stretch) : unit =
    case st of
      Linear => ()
    | Sqrt => ()
    | Squared => ()
    | Log {a} =>
        let val v = ensureFinite (ctx, "Log a", a)
        in if v <= 0.0 then invalidArg (ctx, "Log stretch parameter a must be > 0") else () end
    | Asinh {a} =>
        let val v = ensureFinite (ctx, "Asinh a", a)
        in if v <= 0.0 then invalidArg (ctx, "Asinh stretch parameter a must be > 0") else () end
    | Sinh {a} =>
        let val v = ensureFinite (ctx, "Sinh a", a)
        in if v <= 0.0 then invalidArg (ctx, "Sinh stretch parameter a must be > 0") else () end
    | Power {exponent} =>
        let val v = ensureFinite (ctx, "Power exponent", exponent)
        in if v <= 0.0 then invalidArg (ctx, "Power exponent must be > 0") else () end
    | HistEq {bins} =>
        if bins < 2 then invalidArg (ctx, "HistEq bins must be >= 2") else ()

  fun makeStretchFn (st : stretch, vmin : real, vmax : real, vals : real vector) : real -> real =
    let
      val span = vmax - vmin
      val invSpan = if span > 0.0 then 1.0 / span else 0.0
      fun norm v = if span <= 0.0 then 0.5 else clamp01 ((v - vmin) * invSpan)
    in
      case st of
        Linear => norm
      | Sqrt => (fn v => Math.sqrt (norm v))
      | Squared => (fn v => let val x = norm v in x * x end)
      | Log {a} =>
          let val denom = Math.ln (a + 1.0)
          in fn v => clamp01 (Math.ln (a * norm v + 1.0) / denom) end
      | Asinh {a} =>
          let val denom = asinhReal (1.0 / a)
          in fn v => clamp01 (asinhReal (norm v / a) / denom) end
      | Sinh {a} =>
          if 1.0 / a > 700.0 then
            (* Asymptotic form when sinh(1/a) overflows binary64 *)
            fn v => clamp01 (Math.exp ((norm v - 1.0) / a))
          else
            let val denom = sinhReal (1.0 / a)
            in fn v => clamp01 (sinhReal (norm v / a) / denom) end
      | Power {exponent} =>
          (fn v => clamp01 (Math.pow (norm v, exponent)))
      | HistEq {bins} =>
          let
            val counts = Array.array (bins, 0)
            val nPix = Vector.length vals
            val totalRef = ref 0
            fun fillCounts i =
              if i >= nPix then ()
              else
                let val v = Vector.sub (vals, i)
                in
                  if Real.isFinite v then
                    let
                      val x = norm v
                      val b = Int.min (bins - 1, Int.max (0, Real.floor (x * Real.fromInt bins)))
                    in
                      Array.update (counts, b, Array.sub (counts, b) + 1);
                      totalRef := !totalRef + 1;
                      fillCounts (i + 1)
                    end
                  else fillCounts (i + 1)
                end
            val () = fillCounts 0
            val total = !totalRef
          in
            if total = 0 then (fn _ => 0.0)
            else
              let
                val cdf = Array.array (bins + 1, 0.0)
                val totR = Real.fromInt total
                fun buildCdf (b, acc) =
                  if b >= bins then ()
                  else
                    let val acc' = acc + Array.sub (counts, b)
                    in
                      Array.update (cdf, b + 1, Real.fromInt acc' / totR);
                      buildCdf (b + 1, acc')
                    end
                val () = buildCdf (0, 0)
                val binsR = Real.fromInt bins
              in
                fn v =>
                  let
                    val x = norm v
                    val pos = x * binsR
                    val b = Int.min (bins - 1, Int.max (0, Real.floor pos))
                    val frac = pos - Real.fromInt b
                    val c0 = Array.sub (cdf, b)
                    val c1 = Array.sub (cdf, b + 1)
                  in
                    clamp01 (c0 + frac * (c1 - c0))
                  end
              end
          end
    end

  val lutSize = 1024

  fun buildPaletteLut (palette : (real * Color.t) list, invert : bool) : Word8Vector.vector =
    let
      val stops = if List.null palette then grayscalePalette else palette
      val arr = Word8Array.array ((lutSize + 1) * 3, 0w0)
      fun fill i =
        if i > lutSize then ()
        else
          let
            val t0 = Real.fromInt i / Real.fromInt lutSize
            val t = if invert then 1.0 - t0 else t0
            val col = ColorPalette.ramp ColorPalette.InterpOklab stops t
            val {r, g, b, ...} = Color.toSrgb8 col
            val off = i * 3
          in
            Word8Array.update (arr, off, r);
            Word8Array.update (arr, off + 1, g);
            Word8Array.update (arr, off + 2, b);
            fill (i + 1)
          end
    in
      fill 0;
      Word8Array.vector arr
    end

  fun toImage (cfg : render_config) (arr : FitsArray.t) : Image.t =
    let
      val ctx = "AstroImage.toImage"
      val (w, h) = require2d (ctx, arr)
      val () = validateStretch (ctx, #stretch cfg)
      val vals = FitsArray.toPhysicalReals arr
      val lut = buildPaletteLut (#palette cfg, #invertPalette cfg)
      val {r = nanR, g = nanG, b = nanB, ...} = Color.toSrgb8 (#nanColor cfg)
      val flip = #flipY cfg
      val intervalOpt =
        (case #interval cfg of
           Manual {vmin, vmax} =>
             let
               val lo = ensureFinite (ctx, "vmin", vmin)
               val hi = ensureFinite (ctx, "vmax", vmax)
             in
               if lo > hi then invalidArg (ctx, "Manual vmin must be <= vmax")
               else SOME (lo, hi)
             end
         | MinMax =>
             let val st = FitsArray.computeStats arr
             in if #validCount st = 0 then NONE else SOME (#minVal st, #maxVal st) end
         | Percentile pct =>
             let
               val p = ensureFinite (ctx, "percentile", pct)
               val () =
                 if p <= 0.0 orelse p > 100.0 then
                   invalidArg (ctx, "Percentile must be in (0.0, 100.0]")
                 else ()
               val loP = 50.0 - 0.5 * p
               val hiP = 50.0 + 0.5 * p
             in
               case FitsArray.percentiles ([loP, hiP], arr) of
                 [lo, hi] =>
                   if Real.isFinite lo andalso Real.isFinite hi then SOME (lo, hi) else NONE
               | _ => NONE
             end
         | AsymmetricPercentile {lowPct, highPct} =>
             let
               val loP = ensureFinite (ctx, "lowPct", lowPct)
               val hiP = ensureFinite (ctx, "highPct", highPct)
               val () =
                 if loP < 0.0 orelse hiP > 100.0 orelse loP > hiP then
                   invalidArg (ctx, "percentiles must satisfy 0 <= lowPct <= highPct <= 100")
                 else ()
             in
               case FitsArray.percentiles ([loP, hiP], arr) of
                 [lo, hi] =>
                   if Real.isFinite lo andalso Real.isFinite hi then SOME (lo, hi) else NONE
               | _ => NONE
             end
         | ZScale {contrast, nSamples} =>
             let
               val c = ensureFinite (ctx, "contrast", contrast)
               val () =
                 if c <= 0.0 then invalidArg (ctx, "ZScale contrast must be positive")
                 else if nSamples < 1 then invalidArg (ctx, "ZScale nSamples must be >= 1")
                 else ()
             in
               (let val {vmin, vmax} = zscaleInterval (c, nSamples, w, h, vals)
                in SOME (vmin, vmax) end)
               handle AstroError.AstroError {code = AstroError.MissingData, ...} => NONE
             end)
      val outBytes = Word8Array.array (w * h * 3, 0w0)
      val () =
        case intervalOpt of
          NONE =>
            let
              fun fillNan i =
                if i >= w * h then ()
                else
                  let val off = i * 3
                  in
                    Word8Array.update (outBytes, off, nanR);
                    Word8Array.update (outBytes, off + 1, nanG);
                    Word8Array.update (outBytes, off + 2, nanB);
                    fillNan (i + 1)
                  end
            in
              fillNan 0
            end
        | SOME (vmin, vmax) =>
            let
              val stretchFn = makeStretchFn (#stretch cfg, vmin, vmax, vals)
              val lutMaxR = Real.fromInt lutSize
              fun loopY y =
                if y >= h then ()
                else
                  let
                    val dstY = if flip then h - 1 - y else y
                    val srcRow = y * w
                    val dstRow = dstY * w * 3
                    fun loopX x =
                      if x >= w then ()
                      else
                        let
                          val v = Vector.sub (vals, srcRow + x)
                          val dstOff = dstRow + x * 3
                        in
                          if Real.isFinite v then
                            let
                              val t = stretchFn v
                              val idx = Int.min (lutSize, Int.max (0, Real.round (t * lutMaxR)))
                              val lutOff = idx * 3
                            in
                              Word8Array.update (outBytes, dstOff, Word8Vector.sub (lut, lutOff));
                              Word8Array.update (outBytes, dstOff + 1, Word8Vector.sub (lut, lutOff + 1));
                              Word8Array.update (outBytes, dstOff + 2, Word8Vector.sub (lut, lutOff + 2))
                            end
                          else (
                            Word8Array.update (outBytes, dstOff, nanR);
                            Word8Array.update (outBytes, dstOff + 1, nanG);
                            Word8Array.update (outBytes, dstOff + 2, nanB)
                          );
                          loopX (x + 1)
                        end
                  in
                    loopX 0;
                    loopY (y + 1)
                  end
            in
              loopY 0
            end
    in
      Image.fromBytes {
        width = w,
        height = h,
        layout = Image.Rgb8,
        colorSpace = Image.SRgb,
        alpha = Image.Opaque,
        bytes = Word8Array.vector outBytes
      }
    end

  fun clampByte (x : real) : Word8.word =
    if not (Real.isFinite x) orelse x <= 0.0 then 0w0
    else if x >= 1.0 then 0w255
    else Word8.fromInt (Int.min (255, Int.max (0, Real.round (255.0 * x))))

  fun luptonRgb (cfg : lupton_config) {red : FitsArray.t, green : FitsArray.t, blue : FitsArray.t} : Image.t =
    let
      val ctx = "AstroImage.luptonRgb"
      val (wr, hr) = require2d (ctx, red)
      val (wg, hg) = require2d (ctx, green)
      val (wb, hb) = require2d (ctx, blue)
      val () =
        if wr <> wg orelse wr <> wb orelse hr <> hg orelse hr <> hb then
          invalidArg (ctx, "red, green, and blue arrays must have identical 2D shapes")
        else ()
      val (minR0, minG0, minB0) = #minimum cfg
      val minR = ensureFinite (ctx, "minimum R", minR0)
      val minG = ensureFinite (ctx, "minimum G", minG0)
      val minB = ensureFinite (ctx, "minimum B", minB0)
      val stretchVal = ensureFinite (ctx, "stretch", #stretch cfg)
      val qVal = ensureFinite (ctx, "q", #q cfg)
      val () =
        if stretchVal <= 0.0 then invalidArg (ctx, "Lupton stretch must be > 0")
        else if qVal < 0.0 then invalidArg (ctx, "Lupton Q must be >= 0")
        else ()
      val rs = FitsArray.toPhysicalReals red
      val gs = FitsArray.toPhysicalReals green
      val bs = FitsArray.toPhysicalReals blue
      val flip = #flipY cfg
      val outBytes = Word8Array.array (wr * hr * 3, 0w0)
      fun loopY y =
        if y >= hr then ()
        else
          let
            val dstY = if flip then hr - 1 - y else y
            val srcRow = y * wr
            val dstRow = dstY * wr * 3
            fun loopX x =
              if x >= wr then ()
              else
                let
                  val srcIdx = srcRow + x
                  val rv = Vector.sub (rs, srcIdx)
                  val gv = Vector.sub (gs, srcIdx)
                  val bv = Vector.sub (bs, srcIdx)
                  val dstOff = dstRow + x * 3
                in
                  if Real.isFinite rv andalso Real.isFinite gv andalso Real.isFinite bv then
                    let
                      val r = Real.max (0.0, rv - minR)
                      val g = Real.max (0.0, gv - minG)
                      val b = Real.max (0.0, bv - minB)
                      val intensity = (r + g + b) / 3.0
                    in
                      if intensity <= 0.0 then (
                        Word8Array.update (outBytes, dstOff, 0w0);
                        Word8Array.update (outBytes, dstOff + 1, 0w0);
                        Word8Array.update (outBytes, dstOff + 2, 0w0)
                      ) else
                        let
                          val mult =
                            if qVal <= 1.0e~12 then 1.0 / stretchVal
                            else asinhReal (qVal * intensity / stretchVal) / (qVal * intensity)
                          val r1 = r * mult
                          val g1 = g * mult
                          val b1 = b * mult
                          val mx = Real.max (r1, Real.max (g1, b1))
                          val (rf, gf, bf) =
                            if mx > 1.0 then (r1 / mx, g1 / mx, b1 / mx)
                            else (r1, g1, b1)
                        in
                          Word8Array.update (outBytes, dstOff, clampByte rf);
                          Word8Array.update (outBytes, dstOff + 1, clampByte gf);
                          Word8Array.update (outBytes, dstOff + 2, clampByte bf)
                        end
                    end
                  else (
                    Word8Array.update (outBytes, dstOff, 0w0);
                    Word8Array.update (outBytes, dstOff + 1, 0w0);
                    Word8Array.update (outBytes, dstOff + 2, 0w0)
                  );
                  loopX (x + 1)
                end
          in
            loopX 0;
            loopY (y + 1)
          end
    in
      loopY 0;
      Image.fromBytes {
        width = wr,
        height = hr,
        layout = Image.Rgb8,
        colorSpace = Image.SRgb,
        alpha = Image.Opaque,
        bytes = Word8Array.vector outBytes
      }
    end
end
