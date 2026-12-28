(* Analytical signed-trapezoid scanline rasterizer (NonZero and EvenOdd),
   premultiplied linear-sRGB compositing and W3C SVG blend modes, Oklab and
   LinearRGB gradients, image resampling, clip/mask layers, and FontRaster
   text/math compositing (docs/plans/lib/plot.md, M9). *)

structure DrawScanline =
struct
  structure G = Geom2d
  structure K = DrawKurbo

  type limits = {
    maxWidthPx : int,
    maxHeightPx : int,
    maxPixels : int,
    maxDepth : int
  }

  type rect_px = Image.rect

  type options = {
    dpi : real,
    tolerancePx : real,
    hintText : FontRaster.hint_mode,
    lcdText : bool,
    clipRectPx : rect_px option,
    limits : limits
  }

  exception RasterLimitError of string

  val defaultLimits : limits = {
    maxWidthPx = 16384,
    maxHeightPx = 16384,
    maxPixels = 64000000,
    maxDepth = 64
  }

  val defaultOptions : options = {
    dpi = 96.0,
    tolerancePx = 0.05,
    hintText = FontRaster.HintNone,
    lcdText = false,
    clipRectPx = NONE,
    limits = defaultLimits
  }

  (* ---- Color space helpers (via ColorSpace LUTs) ---- *)

  fun clamp01 (x : real) : real =
    if x > 0.0 then (if x < 1.0 then x else 1.0) else 0.0

  fun clampFloor (v : real, lo : int, hi : int) : int =
    if v > Real.fromInt lo then
      if v < Real.fromInt hi then Real.floor v else hi
    else lo

  fun clampCeil (v : real, lo : int, hi : int) : int =
    if v > Real.fromInt lo then
      if v < Real.fromInt hi then Real.ceil v else hi
    else lo

  fun srgbToLinVal (c : real) : real =
    ColorSpace.srgbToLinear (clamp01 c)

  fun toByte (x : real) : Word8.word =
    Word8.fromInt (Int.max (0, Int.min (255, Real.round (clamp01 x * 255.0))))

  fun linToSrgbByte (v : real) : Word8.word =
    Word8.fromInt (ColorSpace.linearToSrgb8Fast (clamp01 v))

  fun colorToPremulLin (c : Color.t) : real * real * real * real =
    let
      val l = Color.toLinearRgb c
      val a = clamp01 (#a l)
    in
      (clamp01 (#r l) * a, clamp01 (#g l) * a, clamp01 (#b l) * a, a)
    end

  (* ---- Premultiplied Linear-sRGB Framebuffer ---- *)

  type canvas = {
    ox : int,
    oy : int,
    w : int,
    h : int,
    data : real array  (* length = 4 * w * h: [r, g, b, a] premultiplied linear sRGB *)
  }

  fun createCanvas (ox : int, oy : int, w : int, h : int) : canvas =
    {ox = ox, oy = oy, w = w, h = h, data = Array.array (4 * w * h, 0.0)}

  fun fillCanvas (cv : canvas, c : Color.t) : unit =
    let
      val (r, g, b, a) = colorToPremulLin c
      val d = #data cv
      val n = #w cv * #h cv
      fun lp i =
        if i >= n then ()
        else
          let val k = i * 4
          in
            Array.update (d, k, r);
            Array.update (d, k + 1, g);
            Array.update (d, k + 2, b);
            Array.update (d, k + 3, a);
            lp (i + 1)
          end
    in
      lp 0
    end

  fun canvasToImage (cv : canvas) : Image.t =
    let
      val w = #w cv
      val h = #h cv
      val d = #data cv
      val n = w * h
      val out = Word8Array.array (4 * n, 0w0)
      fun lp i =
        if i >= n then ()
        else
          let
            val k = i * 4
            val a = clamp01 (Array.sub (d, k + 3))
          in
            if a <= 1.0e~9 then
              (Word8Array.update (out, k, 0w0);
               Word8Array.update (out, k + 1, 0w0);
               Word8Array.update (out, k + 2, 0w0);
               Word8Array.update (out, k + 3, 0w0))
            else
              let
                val invA = 1.0 / a
                val r = Array.sub (d, k) * invA
                val g = Array.sub (d, k + 1) * invA
                val b = Array.sub (d, k + 2) * invA
              in
                Word8Array.update (out, k, linToSrgbByte r);
                Word8Array.update (out, k + 1, linToSrgbByte g);
                Word8Array.update (out, k + 2, linToSrgbByte b);
                Word8Array.update (out, k + 3, toByte a)
              end;
            lp (i + 1)
          end
      val () = lp 0
    in
      Image.fromBytes {
        width = w,
        height = h,
        layout = Image.Rgba8,
        colorSpace = Image.SRgb,
        alpha = Image.Unassociated,
        bytes = Word8Array.vector out
      }
    end

  (* ---- W3C Compositing & Blending in Premultiplied Linear sRGB ---- *)

  fun blendChannel (mode : Draw.blend_mode, cb : real, cs : real) : real =
    case mode of
      Draw.SrcOver => cs
    | Draw.Multiply => cb * cs
    | Draw.Screen => cb + cs - cb * cs
    | Draw.Overlay =>
        if cb <= 0.5 then 2.0 * cb * cs
        else 1.0 - 2.0 * (1.0 - cb) * (1.0 - cs)
    | Draw.Darken => Real.min (cb, cs)
    | Draw.Lighten => Real.max (cb, cs)

  fun compositePixelSrcOver (d : real array, k : int,
                             sr : real, sg : real, sb : real, sa : real) : unit =
    if not (sa > 1.0e~9) then ()
    else if sa >= 1.0 - 1.0e~9 then
      (Array.update (d, k, sr);
       Array.update (d, k + 1, sg);
       Array.update (d, k + 2, sb);
       Array.update (d, k + 3, 1.0))
    else
      let
        val invA = 1.0 - sa
        val dr = Array.sub (d, k)
        val dg = Array.sub (d, k + 1)
        val db = Array.sub (d, k + 2)
        val da = Array.sub (d, k + 3)
      in
        Array.update (d, k, sr + dr * invA);
        Array.update (d, k + 1, sg + dg * invA);
        Array.update (d, k + 2, sb + db * invA);
        Array.update (d, k + 3, sa + da * invA)
      end

  fun compositePixelBlend (mode : Draw.blend_mode, d : real array, k : int,
                           sr : real, sg : real, sb : real, sa : real) : unit =
    if not (sa > 1.0e~9) then ()
    else
      case mode of
        Draw.SrcOver => compositePixelSrcOver (d, k, sr, sg, sb, sa)
      | _ =>
          let
            val saC = clamp01 sa
            val dr = Array.sub (d, k)
            val dg = Array.sub (d, k + 1)
            val db = Array.sub (d, k + 2)
            val da = Array.sub (d, k + 3)
            val daC = clamp01 da
          in
            if daC <= 1.0e~9 then
              (Array.update (d, k, sr);
               Array.update (d, k + 1, sg);
               Array.update (d, k + 2, sb);
               Array.update (d, k + 3, saC))
            else
              let
                val invSa = 1.0 / saC
                val invDa = 1.0 / daC
                val csr = clamp01 (sr * invSa)
                val csg = clamp01 (sg * invSa)
                val csb = clamp01 (sb * invSa)
                val cbr = clamp01 (dr * invDa)
                val cbg = clamp01 (dg * invDa)
                val cbb = clamp01 (db * invDa)
                val br = blendChannel (mode, cbr, csr)
                val bg = blendChannel (mode, cbg, csg)
                val bb = blendChannel (mode, cbb, csb)
                val prod = saC * daC
                val invB = 1.0 - daC
                val invS = 1.0 - saC
                val outR = invB * sr + invS * dr + prod * br
                val outG = invB * sg + invS * dg + prod * bg
                val outB = invB * sb + invS * db + prod * bb
                val outA = saC + daC * invS
              in
                Array.update (d, k, outR);
                Array.update (d, k + 1, outG);
                Array.update (d, k + 2, outB);
                Array.update (d, k + 3, outA)
              end
          end

  (* ---- Analytical Signed-Trapezoid Scanline Rasterizer (via Geom2dRaster) ---- *)

  val isFiniteMat = G.isFiniteMatrix

  (* Flatten contours (in global pixel coordinates) into closed edge segments
     with strict recursion bound and finite validation. *)
  fun flattenContoursToEdges (tol : real, m : G.matrix, contours : G.segment list list)
      : Geom2dRaster.edge list =
    let
      val safeTol = Real.max (0.005, tol)
      val xContours = G.transformContours (m, contours)
      val pairs = G.flattenContours (safeTol, xContours)
    in
      List.map (fn (p0, p1) => {x0 = #x p0, y0 = #y p0, x1 = #x p1, y1 = #y p1}) pairs
    end

  type coverage_region = {
    rx0 : int, (* global pixel x start *)
    ry0 : int, (* global pixel y start *)
    rw : int,
    rh : int,
    cov : real array
  }

  (* Rasterize global-pixel-space edges clipped to global viewport [ox, ox+w) x [oy, oy+h)
     using Geom2dRaster analytical signed-trapezoid coverage. *)
  fun rasterizeEdgesRegion (ox : int, oy : int, w : int, h : int,
                            rule : Draw.fill_rule,
                            edges : Geom2dRaster.edge list)
      : coverage_region option =
    case edges of
      [] => NONE
    | {x0 = ax0, y0 = ay0, x1 = ax1, y1 = ay1} :: rest =>
        let
          val (eMinX, eMinY, eMaxX, eMaxY) =
            List.foldl (fn ({x0, y0, x1, y1}, (lx, ly, hx, hy)) =>
              (Real.min (lx, Real.min (x0, x1)),
               Real.min (ly, Real.min (y0, y1)),
               Real.max (hx, Real.max (x0, x1)),
               Real.max (hy, Real.max (y0, y1))))
              (Real.min (ax0, ax1), Real.min (ay0, ay1),
               Real.max (ax0, ax1), Real.max (ay0, ay1)) rest
          val oxF = Real.fromInt ox
          val oyF = Real.fromInt oy
          val xLimF = Real.fromInt (ox + w)
          val yLimF = Real.fromInt (oy + h)
        in
          if not (Real.isFinite eMinX andalso Real.isFinite eMaxX
                  andalso Real.isFinite eMinY andalso Real.isFinite eMaxY)
             orelse eMaxX <= oxF orelse eMinX >= xLimF
             orelse eMaxY <= oyF orelse eMinY >= yLimF then
            NONE
          else
            let
              val rx0 = clampFloor (eMinX, ox, ox + w)
              val rx1 = clampCeil (eMaxX, ox, ox + w)
              val ry0 = clampFloor (eMinY, oy, oy + h)
              val ry1 = clampCeil (eMaxY, oy, oy + h)
              val rw = rx1 - rx0
              val rh = ry1 - ry0
            in
              if rw <= 0 orelse rh <= 0 then NONE
              else
                let
                  val out = Geom2dRaster.rasterizeEdges {
                    region = {x0 = rx0, y0 = ry0, width = rw, height = rh},
                    fillRule = rule,
                    edges = edges
                  }
                in
                  SOME {rx0 = rx0, ry0 = ry0, rw = rw, rh = rh, cov = out}
                end
            end
        end

  (* ---- Image decoding & resampling (nearest & bilinear in premul linear sRGB) ---- *)

  type decoded_image = {
    w : int,
    h : int,
    pixels : real array (* 4 * w * h premultiplied linear sRGB *)
  }

  fun decodeImagePremulLin (img : Image.t) : decoded_image =
    let
      val w = Image.width img
      val h = Image.height img
    in
      if w <= 0 orelse h <= 0 then
        {w = 0, h = 0, pixels = Array.array (0, 0.0)}
      else if IntInf.> (IntInf.* (IntInf.fromInt 4, IntInf.* (IntInf.fromInt w, IntInf.fromInt h)),
                        IntInf.fromInt Array.maxLen) then
        raise RasterLimitError "Decoded image exceeds maximum array size"
      else
        let
          val n = w * h
          val arr = Array.array (4 * n, 0.0)
          val fastSrgb =
            case (Image.layout img, Image.colorSpace img) of
              (Image.Rgba8, Image.SRgb) => true
            | (Image.Rgb8, Image.SRgb) => true
            | (Image.Bgra8, Image.SRgb) => true
            | (Image.Gray8, Image.SGray) => true
            | (Image.GrayAlpha8, Image.SGray) => true
            | _ => false
          val aMode = Image.alphaMode img

          fun fillRow iy =
            if iy >= h then ()
            else
              let
                fun fillCol ix =
                  if ix >= w then ()
                  else
                    let
                      val k = (iy * w + ix) * 4
                      val (r, g, b, a) =
                        if fastSrgb then
                          let
                            val (rb, gb, bb, ab) = Image.getRgba8 (img, ix, iy)
                            val av =
                              case aMode of
                                Image.Opaque => 1.0
                              | _ => Real.fromInt (Word8.toInt ab) / 255.0
                          in
                            case aMode of
                              Image.Opaque =>
                                (ColorSpace.srgb8ToLinear (Word8.toInt rb),
                                 ColorSpace.srgb8ToLinear (Word8.toInt gb),
                                 ColorSpace.srgb8ToLinear (Word8.toInt bb),
                                 1.0)
                            | Image.Unassociated =>
                                (ColorSpace.srgb8ToLinear (Word8.toInt rb) * av,
                                 ColorSpace.srgb8ToLinear (Word8.toInt gb) * av,
                                 ColorSpace.srgb8ToLinear (Word8.toInt bb) * av,
                                 av)
                            | Image.Premultiplied =>
                                if av <= 1.0e~9 then (0.0, 0.0, 0.0, 0.0)
                                else
                                  let
                                    val sr = srgbToLinVal ((Real.fromInt (Word8.toInt rb) / 255.0) / av)
                                    val sg = srgbToLinVal ((Real.fromInt (Word8.toInt gb) / 255.0) / av)
                                    val sb = srgbToLinVal ((Real.fromInt (Word8.toInt bb) / 255.0) / av)
                                  in
                                    (sr * av, sg * av, sb * av, av)
                                  end
                          end
                        else
                          colorToPremulLin (ImageConvert.toColor (img, ix, iy))
                    in
                      Array.update (arr, k, r);
                      Array.update (arr, k + 1, g);
                      Array.update (arr, k + 2, b);
                      Array.update (arr, k + 3, a);
                      fillCol (ix + 1)
                    end
              in
                fillCol 0;
                fillRow (iy + 1)
              end
          val () = fillRow 0
        in
          {w = w, h = h, pixels = arr}
        end
    end

  fun wrapCoord (x : real, nF : real) : real =
    let
      val r = Real.rem (x, nF)
      val r1 = if r < 0.0 then r + nF else r
    in
      if not (Real.isFinite r1) orelse r1 >= nF orelse r1 <= 0.0 then 0.0
      else r1
    end

  fun clampCoord (x : real, hi : real) : real =
    if x > 0.0 then (if x < hi then x else hi) else 0.0

  fun sampleDecoded (di : decoded_image, wrap : bool, bilinear : bool, u : real, v : real)
      : real * real * real * real =
    let
      val w = #w di
      val h = #h di
    in
      if w <= 0 orelse h <= 0 orelse not (Real.isFinite u) orelse not (Real.isFinite v) then
        (0.0, 0.0, 0.0, 0.0)
      else
        let
          val p = #pixels di
          val wf = Real.fromInt w
          val hf = Real.fromInt h
          fun read (ix, iy) =
            let val k = (iy * w + ix) * 4
            in (Array.sub (p, k), Array.sub (p, k + 1), Array.sub (p, k + 2), Array.sub (p, k + 3)) end
        in
          if not bilinear then
            let
              val ux = if wrap then wrapCoord (u, wf) else clampCoord (u, wf)
              val vy = if wrap then wrapCoord (v, hf) else clampCoord (v, hf)
              val ix = Int.min (w - 1, Real.floor ux)
              val iy = Int.min (h - 1, Real.floor vy)
            in
              read (ix, iy)
            end
          else
            let
              val fx = u - 0.5
              val fy = v - 0.5
              val (x0, x1, tx) =
                if wrap then
                  let
                    val fxw = wrapCoord (fx, wf)
                    val i0 = Int.min (w - 1, Real.floor fxw)
                    val i1 = if i0 + 1 >= w then 0 else i0 + 1
                  in
                    (i0, i1, clamp01 (fxw - Real.fromInt i0))
                  end
                else
                  let
                    val fxc = clampCoord (fx, Real.fromInt (w - 1))
                    val i0 = Int.min (w - 1, Real.floor fxc)
                    val i1 = Int.min (w - 1, i0 + 1)
                  in
                    (i0, i1, clamp01 (fxc - Real.fromInt i0))
                  end
              val (y0, y1, ty) =
                if wrap then
                  let
                    val fyw = wrapCoord (fy, hf)
                    val j0 = Int.min (h - 1, Real.floor fyw)
                    val j1 = if j0 + 1 >= h then 0 else j0 + 1
                  in
                    (j0, j1, clamp01 (fyw - Real.fromInt j0))
                  end
                else
                  let
                    val fyc = clampCoord (fy, Real.fromInt (h - 1))
                    val j0 = Int.min (h - 1, Real.floor fyc)
                    val j1 = Int.min (h - 1, j0 + 1)
                  in
                    (j0, j1, clamp01 (fyc - Real.fromInt j0))
                  end
              val (r00, g00, b00, a00) = read (x0, y0)
              val (r10, g10, b10, a10) = read (x1, y0)
              val (r01, g01, b01, a01) = read (x0, y1)
              val (r11, g11, b11, a11) = read (x1, y1)
              val w00 = (1.0 - tx) * (1.0 - ty)
              val w10 = tx * (1.0 - ty)
              val w01 = (1.0 - tx) * ty
              val w11 = tx * ty
            in
              (w00 * r00 + w10 * r10 + w01 * r01 + w11 * r11,
               w00 * g00 + w10 * g10 + w01 * g01 + w11 * g11,
               w00 * b00 + w10 * b10 + w01 * b01 + w11 * b11,
               w00 * a00 + w10 * a10 + w01 * a01 + w11 * a11)
            end
        end
    end

  (* ---- Paint Shaders (Solid, LinearGradient, RadialGradient, ImagePattern) ---- *)

  fun sortStops (stops : Draw.gradient_stop list) : (real * Color.t) list =
    Draw.sortGradientStops stops

  fun hasSharpStop (pairs : (real * Color.t) list) : bool =
    case pairs of
      (o1, _) :: (rest as ((o2, _) :: _)) =>
        (o2 - o1 < 0.005) orelse hasSharpStop rest
    | _ => false

  fun makeRampSampler (space : ColorPalette.interp_space, stops : Draw.gradient_stop list)
      : real -> real * real * real * real =
    let
      val pairs = sortStops stops
    in
      case pairs of
        [] => (fn _ => (0.0, 0.0, 0.0, 0.0))
      | [(_, c)] =>
          let val rgba = colorToPremulLin c
          in fn _ => rgba end
      | _ =>
          if hasSharpStop pairs then
            (fn t => colorToPremulLin (ColorPalette.ramp space pairs (clamp01 t)))
          else
            let
              val n = 512
              val nf = Real.fromInt (n - 1)
              val lut = Array.array (4 * n, 0.0)
              fun bake i =
                if i >= n then ()
                else
                  let
                    val t = Real.fromInt i / nf
                    val (r, g, b, a) = colorToPremulLin (ColorPalette.ramp space pairs t)
                    val k = i * 4
                  in
                    Array.update (lut, k, r);
                    Array.update (lut, k + 1, g);
                    Array.update (lut, k + 2, b);
                    Array.update (lut, k + 3, a);
                    bake (i + 1)
                  end
              val () = bake 0
            in
              fn t =>
                let
                  val tc = clamp01 t * nf
                  val i0 = Int.min (n - 1, Int.max (0, Real.floor tc))
                  val i1 = Int.min (n - 1, i0 + 1)
                  val f = tc - Real.fromInt i0
                  val k0 = i0 * 4
                  val k1 = i1 * 4
                in
                  (Array.sub (lut, k0) * (1.0 - f) + Array.sub (lut, k1) * f,
                   Array.sub (lut, k0 + 1) * (1.0 - f) + Array.sub (lut, k1 + 1) * f,
                   Array.sub (lut, k0 + 2) * (1.0 - f) + Array.sub (lut, k1 + 2) * f,
                   Array.sub (lut, k0 + 3) * (1.0 - f) + Array.sub (lut, k1 + 3) * f)
                end
            end
    end

  type paint_eval = real * real -> real * real * real * real

  fun compilePaint (ctm : G.matrix, paint : Draw.paint) : paint_eval =
    case paint of
      Draw.Solid c =>
        let val rgba = colorToPremulLin c
        in fn _ => rgba end
    | Draw.LinearGradient {p0, p1, space, stops} =>
        let
          val ramp = makeRampSampler (space, stops)
          val invOpt = G.inverse ctm
        in
          case invOpt of
            NONE => (fn _ => ramp 0.0)
          | SOME invM =>
              if not (K.isFinitePt p0 andalso K.isFinitePt p1) then
                (fn _ => ramp 0.0)
              else
                let
                  val dx = #x p1 - #x p0
                  val dy = #y p1 - #y p0
                  val scale = Real.max (Real.abs dx, Real.abs dy)
                in
                  if not (Real.isFinite scale) orelse scale <= 1.0e~12 then
                    (fn _ => ramp 0.0)
                  else
                    let
                      val dxN = dx / scale
                      val dyN = dy / scale
                      val lenSqN = dxN * dxN + dyN * dyN
                    in
                      fn (gx, gy) =>
                        let
                          val lp = G.applyPoint (invM, G.pt (gx, gy))
                          val t = (((#x lp - #x p0) / scale) * dxN
                                   + ((#y lp - #y p0) / scale) * dyN) / lenSqN
                        in
                          ramp t
                        end
                    end
                end
        end
    | Draw.RadialGradient {center, focal, radius, space, stops} =>
        let
          val ramp = makeRampSampler (space, stops)
          val invOpt = G.inverse ctm
        in
          case invOpt of
            NONE => (fn _ => ramp 1.0)
          | SOME invM =>
              if not (K.isFinitePt center andalso K.isFinitePt focal
                      andalso Real.isFinite radius) orelse radius <= 1.0e~12 then
                (fn _ => ramp 1.0)
              else
                let
                  val cx = #x center
                  val cy = #y center
                  val invR = 1.0 / radius
                  val rawDxN = (#x focal - cx) * invR
                  val rawDyN = (#y focal - cy) * invR
                  val fDistN = G.norm {dx = rawDxN, dy = rawDyN}
                  (* Clamp focal strictly inside circle per SVG 1.1/2 *)
                  val (fx, fy, fxN, fyN) =
                    if not (Real.isFinite fDistN) then
                      (cx, cy, 0.0, 0.0)
                    else if fDistN >= 0.999 andalso fDistN > 1.0e~12 then
                      let
                        val s = 0.999 / fDistN
                        val nx = rawDxN * s
                        val ny = rawDyN * s
                      in
                        (cx + nx * radius, cy + ny * radius, nx, ny)
                      end
                    else (#x focal, #y focal, rawDxN, rawDyN)
                  val dcxN = ~fxN
                  val dcyN = ~fyN
                  val dc2N = dcxN * dcxN + dcyN * dcyN
                  val aCoef = 1.0 - dc2N
                in
                  if dc2N <= 1.0e~18 orelse aCoef <= 1.0e~12 then
                    fn (gx, gy) =>
                      let
                        val lp = G.applyPoint (invM, G.pt (gx, gy))
                        val dxN = (#x lp - cx) * invR
                        val dyN = (#y lp - cy) * invR
                      in
                        ramp (G.norm {dx = dxN, dy = dyN})
                      end
                  else
                    fn (gx, gy) =>
                      let
                        val lp = G.applyPoint (invM, G.pt (gx, gy))
                        val dpxN = (#x lp - fx) * invR
                        val dpyN = (#y lp - fy) * invR
                        val bCoef = dpxN * dcxN + dpyN * dcyN
                        val cCoef = dpxN * dpxN + dpyN * dpyN
                        val disc = Real.max (0.0, bCoef * bCoef + aCoef * cCoef)
                        val t = (~bCoef + Math.sqrt disc) / aCoef
                      in
                        ramp t
                      end
                end
        end
    | Draw.ImagePattern {image, transform, bilinear} =>
        let
          val di = decodeImagePremulLin image
          val fullM = G.mul (ctm, transform)
        in
          case G.inverse fullM of
            NONE => (fn _ => (0.0, 0.0, 0.0, 0.0))
          | SOME invM =>
              fn (gx, gy) =>
                let val lp = G.applyPoint (invM, G.pt (gx, gy))
                in sampleDecoded (di, true, bilinear, #x lp, #y lp) end
        end

  (* ---- Painting Coverage Masks onto Canvas (respecting optional Clip Mask) ---- *)

  fun paintCoverage (cv : canvas, clipOpt : real array option,
                     reg : coverage_region, paint : Draw.paint, ctm : G.matrix) : unit =
    let
      val ox = #ox cv
      val oy = #oy cv
      val w = #w cv
      val d = #data cv
      val rx0 = #rx0 reg
      val ry0 = #ry0 reg
      val rw = #rw reg
      val rh = #rh reg
      val covArr = #cov reg
    in
      case paint of
        Draw.Solid col =>
          let
            val (pr, pg, pb, pa) = colorToPremulLin col
          in
            if pa <= 1.0e~9 then ()
            else
              let
                fun row ly =
                  if ly >= rh then ()
                  else
                    let
                      val cy = ry0 + ly - oy
                      val covRow = ly * rw
                      val cvRow = cy * w
                      fun colLoop lx =
                        if lx >= rw then ()
                        else
                          let
                            val c0 = Array.sub (covArr, covRow + lx)
                          in
                            if c0 > 1.0e~9 then
                              let
                                val cx = rx0 + lx - ox
                                val cIdx = cvRow + cx
                                val c =
                                  case clipOpt of
                                    NONE => c0
                                  | SOME cl => c0 * Array.sub (cl, cIdx)
                              in
                                if c > 1.0e~9 then
                                  compositePixelSrcOver (d, cIdx * 4, pr * c, pg * c, pb * c, pa * c)
                                else ()
                              end
                            else ();
                            colLoop (lx + 1)
                          end
                    in
                      colLoop 0;
                      row (ly + 1)
                    end
              in
                row 0
              end
          end
      | _ =>
          let
            val eval = compilePaint (ctm, paint)
            fun row ly =
              if ly >= rh then ()
              else
                let
                  val gy = ry0 + ly
                  val gyF = Real.fromInt gy + 0.5
                  val cy = gy - oy
                  val covRow = ly * rw
                  val cvRow = cy * w
                  fun colLoop lx =
                    if lx >= rw then ()
                    else
                      let
                        val c0 = Array.sub (covArr, covRow + lx)
                      in
                        if c0 > 1.0e~9 then
                          let
                            val gx = rx0 + lx
                            val cx = gx - ox
                            val cIdx = cvRow + cx
                            val c =
                              case clipOpt of
                                NONE => c0
                              | SOME cl => c0 * Array.sub (cl, cIdx)
                          in
                            if c > 1.0e~9 then
                              let
                                val (pr, pg, pb, pa) = eval (Real.fromInt gx + 0.5, gyF)
                              in
                                compositePixelSrcOver (d, cIdx * 4, pr * c, pg * c, pb * c, pa * c)
                              end
                            else ()
                          end
                        else ();
                        colLoop (lx + 1)
                      end
                in
                  colLoop 0;
                  row (ly + 1)
                end
          in
            row 0
          end
    end

  (* ---- Text and Math Rendering (Fast FontRaster Cache Path + Vector Fallback) ---- *)

  fun quantizeSubpixel (f : real) : int * real =
    let
      val i = Real.floor f
      val frac = f - Real.fromInt i
      val q = Real.fromInt (Real.round (frac * 4.0)) / 4.0
    in
      if q >= 1.0 then (i + 1, 0.0) else (i, q)
    end

  fun isUprightUniformScale (m : G.matrix) : real option =
    if Real.abs (#b m) <= 1.0e~9 andalso Real.abs (#c m) <= 1.0e~9
       andalso #a m > 1.0e~9 andalso #d m > 1.0e~9
       andalso Real.abs (#a m - #d m) <= 1.0e~6 * Real.max (1.0, #a m)
    then SOME (#a m)
    else NONE

  fun blitGlyphBitmap (cv : canvas, clipOpt : real array option,
                       gOriginX : int, gOriginY : int,
                       fgR : real, fgG : real, fgB : real, fgA : real,
                       bm : FontRaster.glyph_bitmap) : unit =
    let
      val ox = #ox cv
      val oy = #oy cv
      val w = #w cv
      val h = #h cv
      val d = #data cv
      val dstX0 = gOriginX + #leftPx bm - ox
      val dstY0 = gOriginY - #topPx bm - oy
      val bmW = #width bm
      val bmH = #height bm
      val stride = #stride bm
      val data = #data bm
      val isLcd = case #kind bm of FontRaster.SubpixelLcdRgb => true | _ => false

      fun row iy =
        if iy >= bmH then ()
        else
          let val cy = dstY0 + iy
          in
            if cy >= 0 andalso cy < h then
              let
                val cvRow = cy * w
                fun col ix =
                  if ix >= bmW then ()
                  else
                    let val cx = dstX0 + ix
                    in
                      if cx >= 0 andalso cx < w then
                        let
                          val cIdx = cvRow + cx
                          val clipFactor =
                            case clipOpt of
                              NONE => 1.0
                            | SOME cl => Array.sub (cl, cIdx)
                        in
                          if clipFactor > 1.0e~9 then
                            if isLcd then
                              let
                                val off = iy * stride + ix * 3
                                val aR = Real.fromInt (Word8.toInt (Word8Vector.sub (data, off))) / 255.0 * fgA * clipFactor
                                val aG = Real.fromInt (Word8.toInt (Word8Vector.sub (data, off + 1))) / 255.0 * fgA * clipFactor
                                val aB = Real.fromInt (Word8.toInt (Word8Vector.sub (data, off + 2))) / 255.0 * fgA * clipFactor
                              in
                                if aR > 1.0e~9 orelse aG > 1.0e~9 orelse aB > 1.0e~9 then
                                  let
                                    val k = cIdx * 4
                                    val dr = Array.sub (d, k)
                                    val dg = Array.sub (d, k + 1)
                                    val db = Array.sub (d, k + 2)
                                    val da = Array.sub (d, k + 3)
                                    val aMax = Real.max (aR, Real.max (aG, aB))
                                  in
                                    Array.update (d, k, aR * fgR + dr * (1.0 - aR));
                                    Array.update (d, k + 1, aG * fgG + dg * (1.0 - aG));
                                    Array.update (d, k + 2, aB * fgB + db * (1.0 - aB));
                                    Array.update (d, k + 3, aMax + da * (1.0 - aMax))
                                  end
                                else ()
                              end
                            else
                              let
                                val cov = Real.fromInt (Word8.toInt (Word8Vector.sub (data, iy * stride + ix))) / 255.0
                                val effA = cov * fgA * clipFactor
                              in
                                if effA > 1.0e~9 then
                                  compositePixelSrcOver (d, cIdx * 4, fgR * effA, fgG * effA, fgB * effA, effA)
                                else ()
                              end
                          else ()
                        end
                      else ();
                      col (ix + 1)
                    end
              in
                col 0
              end
            else ();
            row (iy + 1)
          end
    in
      if bmW > 0 andalso bmH > 0 then row 0 else ()
    end

  fun blendRuleRect (cv : canvas, clipOpt : real array option,
                     gx0 : real, gy0 : real, gx1 : real, gy1 : real,
                     fgR : real, fgG : real, fgB : real, fgA : real) : unit =
    if not (Real.isFinite gx0 andalso Real.isFinite gy0
            andalso Real.isFinite gx1 andalso Real.isFinite gy1) then ()
    else
      let
        val ox = #ox cv
        val oy = #oy cv
        val w = #w cv
        val h = #h cv
        val d = #data cv
        val ix0 = clampFloor (gx0, ox, ox + w)
        val ix1 = clampCeil (gx1, ox, ox + w)
        val iy0 = clampFloor (gy0, oy, oy + h)
        val iy1 = clampCeil (gy1, oy, oy + h)
        fun row gy =
          if gy >= iy1 then ()
          else
            let
              val yCov = Real.max (0.0, Real.min (gy1, Real.fromInt (gy + 1)) - Real.max (gy0, Real.fromInt gy))
              val cy = gy - oy
              val cvRow = cy * w
              fun col gx =
                if gx >= ix1 then ()
                else
                  let
                    val xCov = Real.max (0.0, Real.min (gx1, Real.fromInt (gx + 1)) - Real.max (gx0, Real.fromInt gx))
                    val cx = gx - ox
                    val cIdx = cvRow + cx
                    val clipF =
                      case clipOpt of
                        NONE => 1.0
                      | SOME cl => Array.sub (cl, cIdx)
                    val effA = xCov * yCov * fgA * clipF
                  in
                    if effA > 1.0e~9 then
                      compositePixelSrcOver (d, cIdx * 4, fgR * effA, fgG * effA, fgB * effA, effA)
                    else ();
                    col (gx + 1)
                  end
            in
              col ix0;
              row (gy + 1)
            end
      in
        if ix0 < ix1 andalso iy0 < iy1 then row iy0 else ()
      end

  fun glyphOutlinesLocal (font : OpenType.font, gid : int, sizePt : real,
                          gx : real, gy : real) : G.segment list list =
    let
      val fm = OpenType.metrics font
      val upm = Real.fromInt (Int.max (1, #unitsPerEm fm))
      val s = sizePt / upm
      val out = OpenTypeOutline.glyphOutline (font, gid)
      val mat = G.mul (G.translate (gx, gy), G.scale (s, ~s))
    in
      List.map (List.map (fn seg => G.transformSegment (mat, seg))) (#contours out)
    end
    handle OpenType.OpenTypeError _ => []

  (* ---- Recursive Scene Rendering ---- *)

  fun renderNode (cache : FontRaster.cache, opts : options, depth : int,
                  cv : canvas, clipOpt : real array option,
                  ctm : G.matrix, n : Draw.node) : unit =
    if depth > #maxDepth (#limits opts) then
      raise RasterLimitError ("Scene nesting depth exceeded maxDepth ("
                              ^ Int.toString (#maxDepth (#limits opts)) ^ ")")
    else if not (isFiniteMat ctm) then ()
    else
      let
        val tol = Real.max (0.005, #tolerancePx opts)

        fun fillContours (contours : G.segment list list, rule : Draw.fill_rule, paint : Draw.paint) =
          let
            val edges = flattenContoursToEdges (tol, ctm, contours)
          in
            case rasterizeEdgesRegion (#ox cv, #oy cv, #w cv, #h cv, rule, edges) of
              NONE => ()
            | SOME reg => paintCoverage (cv, clipOpt, reg, paint, ctm)
          end

        fun strokeContours (contours : G.segment list list, style : DrawPath.stroke_style, paint : Draw.paint) =
          if not (Real.isFinite (#widthPt style)) orelse #widthPt style <= 0.0 then ()
          else fillContours (DrawPath.strokeToFill style contours, Draw.NonZero, paint)

        fun drawPositionedGlyphs (items : (OpenType.font * int * real * real * real) list,
                                  rules : (real * real * real * real) list,
                                  paint : Draw.paint,
                                  hint : FontRaster.hint_mode,
                                  lcd : bool) =
          case (isUprightUniformScale ctm, paint) of
            (SOME sc, Draw.Solid col) =>
              let
                val lin = Color.toLinearRgb col
                val fgR = clamp01 (#r lin)
                val fgG = clamp01 (#g lin)
                val fgB = clamp01 (#b lin)
                val fgA = clamp01 (#a lin)
                val kind = if lcd then FontRaster.SubpixelLcdRgb else FontRaster.GrayscaleAA
                val tx = #e ctm
                val ty = #f ctm
                fun doGlyph (font, gid, sizePt, gxPt, gyPt) =
                  let
                    val gx = sc * gxPt + tx
                    val gy = sc * gyPt + ty
                    val sizePx = sizePt * sc
                  in
                    if Real.isFinite sizePt andalso sizePt > 0.0
                       andalso Real.isFinite sizePx andalso sizePx > 0.0
                       andalso Real.isFinite gx andalso Real.isFinite gy
                       andalso Real.abs gx <= 1.0e8 andalso Real.abs gy <= 1.0e8 then
                      let
                        val (ix, sx) = quantizeSubpixel gx
                        val (iy, sy) = quantizeSubpixel gy
                        val bm = FontRaster.rasterizeGlyph cache {
                          font = font,
                          glyphId = gid,
                          sizePx = sizePx,
                          subpixelX = sx,
                          subpixelY = sy,
                          hint = hint,
                          kind = kind
                        }
                      in
                        blitGlyphBitmap (cv, clipOpt, ix, iy, fgR, fgG, fgB, fgA, bm)
                      end
                    else ()
                  end
                fun doRule (rx0Pt, ry0Pt, rx1Pt, ry1Pt) =
                  blendRuleRect (cv, clipOpt,
                                 sc * rx0Pt + tx, sc * ry0Pt + ty,
                                 sc * rx1Pt + tx, sc * ry1Pt + ty,
                                 fgR, fgG, fgB, fgA)
              in
                if fgA > 1.0e~9 then
                  (List.app doGlyph items; List.app doRule rules)
                else ()
              end
          | _ =>
              let
                val glyphContours =
                  List.concat (List.map (fn (font, gid, sz, gx, gy) =>
                    glyphOutlinesLocal (font, gid, sz, gx, gy)) items)
                val ruleContours =
                  List.concat (List.map (fn (x0, y0, x1, y1) =>
                    DrawPath.rect {minX = x0, minY = y0, maxX = x1, maxY = y1}) rules)
              in
                fillContours (glyphContours @ ruleContours, Draw.NonZero, paint)
              end
      in
        case n of
          Draw.Empty => ()
        | Draw.Fill {contours, rule, paint} =>
            fillContours (contours, rule, paint)
        | Draw.Stroke {contours, style, paint} =>
            strokeContours (contours, style, paint)
        | Draw.FillAndStroke {contours, rule, fill, style, stroke} =>
            (fillContours (contours, rule, fill);
             strokeContours (contours, style, stroke))
        | Draw.GlyphRun {origin, glyphs, paint} =>
            if not (K.isFinitePt origin) then ()
            else
              let
                fun collect ([], _, _, acc) = List.rev acc
                  | collect ((g : FontShape.shaped_glyph) :: rest, px, py, acc) =
                      let
                        val item = (#font g, #glyphId g, #sizePt g,
                                    px + #xOffsetPt g, py - #yOffsetPt g)
                      in
                        collect (rest, px + #xAdvancePt g, py - #yAdvancePt g, item :: acc)
                      end
                val items = collect (glyphs, #x origin, #y origin, [])
              in
                drawPositionedGlyphs (items, [], paint, #hintText opts, #lcdText opts)
              end
        | Draw.Paragraph {origin, paragraph, paint} =>
            if not (K.isFinitePt origin) then ()
            else
              let
                val ox = #x origin
                val oy = #y origin
                fun collectLine (ln : FontLayout.line, (gAcc, rAcc)) =
                  let
                    val baseY = oy + #baselineYPt ln
                    val gAcc' =
                      List.foldl (fn (g : FontLayout.positioned_glyph, a) =>
                        (#font g, #glyphId g, #sizePt g, ox + #xPt g, baseY - #yPt g) :: a)
                        gAcc (#glyphs ln)
                    val rAcc' =
                      List.foldl (fn (r : FontLayout.rule_box, a) =>
                        if #widthPt r <= 0.0 orelse #heightPt r <= 0.0 then a
                        else
                          let
                            val x0 = ox + #xPt r
                            val y1 = baseY - #yPt r
                          in
                            (x0, y1 - #heightPt r, x0 + #widthPt r, y1) :: a
                          end) rAcc (#rules ln)
                  in
                    (gAcc', rAcc')
                  end
                val (gRev, rRev) = List.foldl collectLine ([], []) (#lines paragraph)
              in
                drawPositionedGlyphs (List.rev gRev, List.rev rRev, paint,
                                      #hintText opts, #lcdText opts)
              end
        | Draw.Math {origin, mathBox, paint} =>
            if not (K.isFinitePt origin) then ()
            else
              let
                val ox = #x origin
                val oy = #y origin
                fun splitPrim (FontMath.MathGlyph g, (gAcc, rAcc)) =
                      ((#font g, #glyphId g, #sizePt g, ox + #xPt g, oy - #yPt g) :: gAcc, rAcc)
                  | splitPrim (FontMath.MathRule r, (gAcc, rAcc)) =
                      if #widthPt r <= 0.0 orelse #heightPt r <= 0.0 then (gAcc, rAcc)
                      else
                        let
                          val x0 = ox + #xPt r
                          val y1 = oy - #yPt r
                        in
                          (gAcc, (x0, y1 - #heightPt r, x0 + #widthPt r, y1) :: rAcc)
                        end
                val (gRev, rRev) = List.foldl splitPrim ([], []) (#prims mathBox)
              in
                (* Math uses HintNone and GrayscaleAA for exact TeX subpixel alignment *)
                drawPositionedGlyphs (List.rev gRev, List.rev rRev, paint,
                                      FontRaster.HintNone, false)
              end
        | Draw.Raster {image, dest, bilinear} =>
            if not (Real.isFinite (#minX dest) andalso Real.isFinite (#minY dest)
                    andalso Real.isFinite (#maxX dest) andalso Real.isFinite (#maxY dest)) then ()
            else
              let
                val x0 = Real.min (#minX dest, #maxX dest)
                val y0 = Real.min (#minY dest, #maxY dest)
                val x1 = Real.max (#minX dest, #maxX dest)
                val y1 = Real.max (#minY dest, #maxY dest)
                val dw = x1 - x0
                val dh = y1 - y0
              in
                if not (Real.isFinite dw andalso Real.isFinite dh)
                   orelse dw <= 1.0e~12 orelse dh <= 1.0e~12
                   orelse Image.width image <= 0 orelse Image.height image <= 0 then ()
                else
                  case G.inverse ctm of
                    NONE => ()
                  | SOME invM =>
                      let
                        val rectC = DrawPath.rect {minX = x0, minY = y0, maxX = x1, maxY = y1}
                        val edges = flattenContoursToEdges (tol, ctm, rectC)
                      in
                        case rasterizeEdgesRegion (#ox cv, #oy cv, #w cv, #h cv, Draw.NonZero, edges) of
                          NONE => ()
                        | SOME reg =>
                            let
                              val di = decodeImagePremulLin image
                              val imgWf = Real.fromInt (#w di)
                              val imgHf = Real.fromInt (#h di)
                              val ox = #ox cv
                              val oy = #oy cv
                              val w = #w cv
                              val d = #data cv
                              val rx0 = #rx0 reg
                              val ry0 = #ry0 reg
                              val rw = #rw reg
                              val rh = #rh reg
                              val covArr = #cov reg
                              fun row ly =
                                if ly >= rh then ()
                                else
                                  let
                                    val gy = ry0 + ly
                                    val gyF = Real.fromInt gy + 0.5
                                    val cy = gy - oy
                                    val covRow = ly * rw
                                    val cvRow = cy * w
                                    fun col lx =
                                      if lx >= rw then ()
                                      else
                                        let
                                          val c0 = Array.sub (covArr, covRow + lx)
                                        in
                                          if c0 > 1.0e~9 then
                                            let
                                              val gx = rx0 + lx
                                              val cx = gx - ox
                                              val cIdx = cvRow + cx
                                              val c =
                                                case clipOpt of
                                                  NONE => c0
                                                | SOME cl => c0 * Array.sub (cl, cIdx)
                                            in
                                              if c > 1.0e~9 then
                                                let
                                                  val lp = G.applyPoint (invM, G.pt (Real.fromInt gx + 0.5, gyF))
                                                  val u = (#x lp - x0) / dw * imgWf
                                                  val v = (#y lp - y0) / dh * imgHf
                                                  val (pr, pg, pb, pa) =
                                                    sampleDecoded (di, false, bilinear, u, v)
                                                in
                                                  compositePixelSrcOver (d, cIdx * 4, pr * c, pg * c, pb * c, pa * c)
                                                end
                                              else ()
                                            end
                                          else ();
                                          col (lx + 1)
                                        end
                                  in
                                    col 0;
                                    row (ly + 1)
                                  end
                            in
                              row 0
                            end
                      end
              end
        | Draw.Tagged {child, ...} =>
            renderNode (cache, opts, depth + 1, cv, clipOpt, ctm, child)
        | Draw.Group ns =>
            List.app (fn c => renderNode (cache, opts, depth + 1, cv, clipOpt, ctm, c)) ns
        | Draw.Transform (m, child) =>
            if isFiniteMat m then
              renderNode (cache, opts, depth + 1, cv, clipOpt, G.mul (ctm, m), child)
            else ()
        | Draw.Clip {contours, rule, child} =>
            let
              val edges = flattenContoursToEdges (tol, ctm, contours)
            in
              case rasterizeEdgesRegion (#ox cv, #oy cv, #w cv, #h cv, rule, edges) of
                NONE => ()
              | SOME reg =>
                  let
                    val w = #w cv
                    val h = #h cv
                    val ox = #ox cv
                    val oy = #oy cv
                    val nextClip = Array.array (w * h, 0.0)
                    val rx0 = #rx0 reg
                    val ry0 = #ry0 reg
                    val rw = #rw reg
                    val rh = #rh reg
                    val covArr = #cov reg
                    fun fillRow ly =
                      if ly >= rh then ()
                      else
                        let
                          val cy = ry0 + ly - oy
                          val covRow = ly * rw
                          val cvRow = cy * w
                          fun fillCol lx =
                            if lx >= rw then ()
                            else
                              let
                                val c0 = Array.sub (covArr, covRow + lx)
                                val cIdx = cvRow + (rx0 + lx - ox)
                                val combined =
                                  case clipOpt of
                                    NONE => c0
                                  | SOME outer => c0 * Array.sub (outer, cIdx)
                              in
                                Array.update (nextClip, cIdx, combined);
                                fillCol (lx + 1)
                              end
                        in
                          fillCol 0;
                          fillRow (ly + 1)
                        end
                    val () = fillRow 0
                  in
                    renderNode (cache, opts, depth + 1, cv, SOME nextClip, ctm, child)
                  end
            end
        | Draw.Mask {mode, mask, child} =>
            let
              val maskCv = createCanvas (#ox cv, #oy cv, #w cv, #h cv)
              val childCv = createCanvas (#ox cv, #oy cv, #w cv, #h cv)
              val () = renderNode (cache, opts, depth + 1, maskCv, NONE, ctm, mask)
              val () = renderNode (cache, opts, depth + 1, childCv, NONE, ctm, child)
              val n = #w cv * #h cv
              val md = #data maskCv
              val cd = #data childCv
              val dst = #data cv
              val isLum = case mode of Draw.MaskLuminance => true | Draw.MaskAlpha => false
              fun blendIdx i =
                if i >= n then ()
                else
                  let
                    val k = i * 4
                    val mFactor =
                      if isLum then
                        clamp01 (0.2126 * Array.sub (md, k)
                                 + 0.7152 * Array.sub (md, k + 1)
                                 + 0.0722 * Array.sub (md, k + 2))
                      else
                        clamp01 (Array.sub (md, k + 3))
                    val cFactor =
                      case clipOpt of
                        NONE => mFactor
                      | SOME cl => mFactor * Array.sub (cl, i)
                  in
                    if cFactor > 1.0e~9 then
                      compositePixelSrcOver (dst, k,
                        Array.sub (cd, k) * cFactor,
                        Array.sub (cd, k + 1) * cFactor,
                        Array.sub (cd, k + 2) * cFactor,
                        Array.sub (cd, k + 3) * cFactor)
                    else ();
                    blendIdx (i + 1)
                  end
            in
              blendIdx 0
            end
        | Draw.Opacity (alpha, child) =>
            if not (Real.isFinite alpha) orelse alpha <= 1.0e~9 then ()
            else if alpha >= 1.0 - 1.0e~9 then
              renderNode (cache, opts, depth + 1, cv, clipOpt, ctm, child)
            else
              let
                val a = clamp01 alpha
                val tmp = createCanvas (#ox cv, #oy cv, #w cv, #h cv)
                val () = renderNode (cache, opts, depth + 1, tmp, NONE, ctm, child)
                val n = #w cv * #h cv
                val td = #data tmp
                val dst = #data cv
                fun blendIdx i =
                  if i >= n then ()
                  else
                    let
                      val k = i * 4
                      val f =
                        case clipOpt of
                          NONE => a
                        | SOME cl => a * Array.sub (cl, i)
                    in
                      if f > 1.0e~9 then
                        compositePixelSrcOver (dst, k,
                          Array.sub (td, k) * f,
                          Array.sub (td, k + 1) * f,
                          Array.sub (td, k + 2) * f,
                          Array.sub (td, k + 3) * f)
                      else ();
                      blendIdx (i + 1)
                    end
              in
                blendIdx 0
              end
        | Draw.Blend (mode, child) =>
            (case mode of
               Draw.SrcOver =>
                 renderNode (cache, opts, depth + 1, cv, clipOpt, ctm, child)
             | _ =>
                 let
                   val tmp = createCanvas (#ox cv, #oy cv, #w cv, #h cv)
                   val () = renderNode (cache, opts, depth + 1, tmp, NONE, ctm, child)
                   val n = #w cv * #h cv
                   val td = #data tmp
                   val dst = #data cv
                   fun blendIdx i =
                     if i >= n then ()
                     else
                       let
                         val k = i * 4
                         val f =
                           case clipOpt of
                             NONE => 1.0
                           | SOME cl => Array.sub (cl, i)
                       in
                         if f > 1.0e~9 then
                           compositePixelBlend (mode, dst, k,
                             Array.sub (td, k) * f,
                             Array.sub (td, k + 1) * f,
                             Array.sub (td, k + 2) * f,
                             Array.sub (td, k + 3) * f)
                         else ();
                         blendIdx (i + 1)
                       end
                 in
                   blendIdx 0
                 end)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            let
              val dx = if Real.isFinite dxPt then dxPt else 0.0
              val dy = if Real.isFinite dyPt then dyPt else 0.0
              val rPt =
                if Real.isFinite blurRadiusPt then
                  Real.max (0.0, Real.min (32.0, blurRadiusPt))
                else 0.0
              val lin = Color.toLinearRgb color
              val sr = clamp01 (#r lin)
              val sg = clamp01 (#g lin)
              val sb = clamp01 (#b lin)
              val sa = clamp01 (#a lin)
              val det = Real.abs (#a ctm * #d ctm - #b ctm * #c ctm)
              val scalePx = if Real.isFinite det andalso det > 1.0e~18 then Math.sqrt det else 0.0
              val () =
                if sa > 1.0e~9 andalso scalePx > 1.0e~9 then
                  let
                    val w = #w cv
                    val h = #h cv
                    val ox = #ox cv
                    val oy = #oy cv
                    val lim = #limits opts
                    val maxW = Int.min (#maxWidthPx lim, 1000000000)
                    val maxH = Int.min (#maxHeightPx lim, 1000000000)
                    val maxPadW = Int.max (0, maxW - w) div 2
                    val maxPadH = Int.max (0, maxH - h) div 2
                    val maxPad = Int.min (maxPadW, maxPadH)
                    val sigmaPx = rPt * scalePx
                    val padF = 3.0 * sigmaPx
                    val blurPad =
                      if not (Real.isFinite sigmaPx) orelse not (Real.isFinite padF) then
                        raise RasterLimitError "DropShadow offscreen buffer exceeds raster limits"
                      else if sigmaPx <= 0.05 then 0
                      else if padF > Real.fromInt maxPad then
                        raise RasterLimitError "DropShadow offscreen buffer exceeds raster limits"
                      else Real.ceil padF
                    val bufW = w + 2 * blurPad
                    val bufH = h + 2 * blurPad
                    val bufPix = IntInf.* (IntInf.fromInt bufW, IntInf.fromInt bufH)
                    val () =
                      if bufW > #maxWidthPx lim orelse bufH > #maxHeightPx lim
                         orelse IntInf.> (bufPix, IntInf.fromInt (#maxPixels lim))
                         orelse IntInf.> (IntInf.* (IntInf.fromInt 4, bufPix),
                                          IntInf.fromInt Array.maxLen) then
                        raise RasterLimitError "DropShadow offscreen buffer exceeds raster limits"
                      else ()
                    val shadowCv = createCanvas (ox - blurPad, oy - blurPad, bufW, bufH)
                    val shadowCtm = G.mul (ctm, G.translate (dx, dy))
                    val () = renderNode (cache, opts, depth + 1, shadowCv, NONE, shadowCtm, child)
                    val sd = #data shadowCv
                    val dst = #data cv
                  in
                    if blurPad = 0 then
                      let
                        val n = w * h
                        fun lp i =
                          if i >= n then ()
                          else
                            let
                              val k = i * 4
                              val a0 = clamp01 (Array.sub (sd, k + 3))
                              val clipF =
                                case clipOpt of
                                  NONE => 1.0
                                | SOME cl => Array.sub (cl, i)
                              val effA = a0 * sa * clipF
                            in
                              if effA > 1.0e~9 then
                                compositePixelSrcOver (dst, k, sr * effA, sg * effA, sb * effA, effA)
                              else ();
                              lp (i + 1)
                            end
                      in
                        lp 0
                      end
                    else
                      let
                        val kLen = 2 * blurPad + 1
                        val inv2Sig2 = 1.0 / (2.0 * sigmaPx * sigmaPx)
                        val rawKern = Vector.tabulate (kLen, fn m =>
                          let val d = Real.fromInt (m - blurPad)
                          in Math.exp (~(d * d) * inv2Sig2) end)
                        val kSum = Vector.foldl op+ 0.0 rawKern
                        val kern = Vector.map (fn v => v / kSum) rawKern
                        val tmp = Array.array (w * bufH, 0.0)

                        fun horizRow by =
                          if by >= bufH then ()
                          else
                            let
                              val sRow = by * bufW
                              val tRow = by * w
                              fun horizCol cx =
                                if cx >= w then ()
                                else
                                  let
                                    val sStart = sRow + cx
                                    fun sumK (m, acc) =
                                      if m >= kLen then acc
                                      else
                                        sumK (m + 1,
                                          acc + Array.sub (sd, (sStart + m) * 4 + 3)
                                                * Vector.sub (kern, m))
                                  in
                                    Array.update (tmp, tRow + cx, sumK (0, 0.0));
                                    horizCol (cx + 1)
                                  end
                            in
                              horizCol 0;
                              horizRow (by + 1)
                            end

                        fun vertRow cy =
                          if cy >= h then ()
                          else
                            let
                              val cvRow = cy * w
                              fun vertCol cx =
                                if cx >= w then ()
                                else
                                  let
                                    fun sumK (m, acc) =
                                      if m >= kLen then acc
                                      else
                                        sumK (m + 1,
                                          acc + Array.sub (tmp, (cy + m) * w + cx)
                                                * Vector.sub (kern, m))
                                    val blurredA = clamp01 (sumK (0, 0.0))
                                    val cIdx = cvRow + cx
                                    val clipF =
                                      case clipOpt of
                                        NONE => 1.0
                                      | SOME cl => Array.sub (cl, cIdx)
                                    val effA = blurredA * sa * clipF
                                  in
                                    if effA > 1.0e~9 then
                                      compositePixelSrcOver (dst, cIdx * 4,
                                        sr * effA, sg * effA, sb * effA, effA)
                                    else ();
                                    vertCol (cx + 1)
                                  end
                            in
                              vertCol 0;
                              vertRow (cy + 1)
                            end
                      in
                        horizRow 0;
                        vertRow 0
                      end
                  end
                else ()
            in
              renderNode (cache, opts, depth + 1, cv, clipOpt, ctm, child)
            end
      end

  (* ---- Validation & Entry Points ---- *)

  fun validateDimensions (opts : options, widthPt : real, heightPt : real)
      : {ox : int, oy : int, w : int, h : int, fullW : int, fullH : int, ptToPx : real} =
    let
      val lim = #limits opts
      val maxW = #maxWidthPx lim
      val maxH = #maxHeightPx lim
      val maxP = #maxPixels lim
      val maxD = #maxDepth lim
      val dpi = #dpi opts
      val tol = #tolerancePx opts
    in
      if maxW <= 0 orelse maxH <= 0 orelse maxP <= 0 orelse maxD < 0 then
        raise RasterLimitError "Invalid raster limits (dimensions and maxPixels must be positive)"
      else if not (Real.isFinite dpi) orelse dpi <= 0.0 then
        raise RasterLimitError "Invalid DPI (must be positive and finite)"
      else if not (Real.isFinite tol) orelse tol <= 0.0 then
        raise RasterLimitError "Invalid tolerancePx (must be positive and finite)"
      else if not (Real.isFinite widthPt) orelse not (Real.isFinite heightPt)
              orelse widthPt <= 0.0 orelse heightPt <= 0.0 then
        raise RasterLimitError "Invalid scene dimensions (widthPt and heightPt must be positive and finite)"
      else
        let
          val ptToPx = dpi / 72.0
          val wf = widthPt * ptToPx
          val hf = heightPt * ptToPx
          val effMaxW = Int.min (maxW, 1000000000)
          val effMaxH = Int.min (maxH, 1000000000)
          fun exceedsPixelCaps (pw : int, ph : int) : bool =
            let val pix = IntInf.* (IntInf.fromInt pw, IntInf.fromInt ph)
            in
              IntInf.> (pix, IntInf.fromInt maxP)
              orelse IntInf.> (IntInf.* (IntInf.fromInt 4, pix), IntInf.fromInt Array.maxLen)
            end
        in
          if not (Real.isFinite wf) orelse not (Real.isFinite hf) then
            raise RasterLimitError "Scaled canvas dimensions overflowed"
          else if wf > Real.fromInt effMaxW + 1.0e~6 orelse hf > Real.fromInt effMaxH + 1.0e~6 then
            raise RasterLimitError "Canvas dimensions exceed maxWidthPx or maxHeightPx"
          else
            let
              val fullW = Int.max (1, Real.ceil (wf - 1.0e~9))
              val fullH = Int.max (1, Real.ceil (hf - 1.0e~9))
            in
              if fullW > maxW orelse fullH > maxH then
                raise RasterLimitError "Canvas pixel dimensions exceed limit"
              else
                case #clipRectPx opts of
                  NONE =>
                    if exceedsPixelCaps (fullW, fullH) then
                      raise RasterLimitError "Canvas pixel count exceeds maxPixels limit"
                    else
                      {ox = 0, oy = 0, w = fullW, h = fullH,
                       fullW = fullW, fullH = fullH, ptToPx = ptToPx}
                | SOME {x, y, width, height} =>
                    if width <= 0 orelse height <= 0 orelse x < 0 orelse y < 0
                       orelse x > fullW - width orelse y > fullH - height then
                      raise RasterLimitError "clipRectPx is invalid or outside canvas bounds"
                    else if width > maxW orelse height > maxH
                            orelse exceedsPixelCaps (width, height) then
                      raise RasterLimitError "clipRectPx dimensions exceed raster limits"
                    else
                      {ox = x, oy = y, w = width, h = height,
                       fullW = fullW, fullH = fullH, ptToPx = ptToPx}
            end
        end
    end

  fun rasterizeWithCache (cache : FontRaster.cache, opts : options)
                         (sc : Draw.scene) : Image.t =
    let
      val {ox, oy, w, h, ptToPx, ...} =
        validateDimensions (opts, #widthPt sc, #heightPt sc)
      val cv = createCanvas (ox, oy, w, h)
      val () =
        case #background sc of
          NONE => ()
        | SOME bg => fillCanvas (cv, bg)
      val rootCtm = G.scale (ptToPx, ptToPx)
      val () = renderNode (cache, opts, 0, cv, NONE, rootCtm, #root sc)
    in
      canvasToImage cv
    end

  fun rasterize (opts : options) (sc : Draw.scene) : Image.t =
    let
      val cache = FontRaster.createCache {maxEntries = 1024, maxBytes = 4194304}
    in
      rasterizeWithCache (cache, opts) sc
    end

  (* Internal helper for Draw3d Z-buffer to overlay 2D billboards directly onto a
     premultiplied linear-sRGB canvas without resampling the underlying 3D image. *)
  fun overlayNodeOntoCanvas (dpi : real, cv : canvas, node : Draw.node) : unit =
    let
      val cache = FontRaster.createCache {maxEntries = 512, maxBytes = 2097152}
      val opts : options = {
        dpi = dpi,
        tolerancePx = 0.05,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = defaultLimits
      }
      val rootCtm = G.scale (dpi / 72.0, dpi / 72.0)
    in
      renderNode (cache, opts, 0, cv, NONE, rootCtm, node)
    end
end
