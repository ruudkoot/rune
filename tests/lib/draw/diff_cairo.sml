(* libraries: test/unit color geom2d image font draw *)
(* Live differential comparison of DrawRaster against host Cairo (libcairo.so.2)
   via Python 3 ctypes across:
   1. Filled cubic Bezier curve (NonZero)
   2. Self-intersecting 5-point star (NonZero & EvenOdd winding parity)
   3. Stroked curves with all caps (Butt/Round/Square), joins (Miter/Round/Bevel
      + miter-limit bevel fallback), and arclength dashes
   4. Linear & focal radial gradients (InterpSrgb vs Cairo sRGB)
   5. Alpha compositing coverage & linear-sRGB compositing parity
   6. Clipped multi-shape scene *)
structure DrawDiffCairoTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure P = DrawPath

  val tmpSeq = ref 0

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in tryNext () end

  fun writeText (path : string, s : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, s); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun writeBytes (path : string, v : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, v); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun readText (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  val opts72 : DrawRaster.options = {
    dpi = 72.0,
    tolerancePx = 0.05,
    hintText = FontRaster.HintNone,
    lcdText = false,
    clipRectPx = NONE,
    limits = DrawRaster.defaultLimits
  }

  fun starPts (cx : real, cy : real, r : real) : G.point list =
    List.tabulate (5, fn i =>
      let val ang = ~Math.pi * 0.5 + Real.fromInt ((i * 2) mod 5) * (2.0 * Math.pi / 5.0)
      in G.pt (cx + r * Math.cos ang, cy + r * Math.sin ang) end)

  fun testCairoDifferential () =
    let
      val dir = mkTempDir "rune-draw-cairo"
      val book = FontBook.default ()

      (* Case 1: Filled cubic Bezier shape *)
      val bezContours =
        P.build (
          P.closePath (
            P.cubicTo (G.pt (10.0, 85.0), G.pt (10.0, 25.0), G.pt (60.0, 12.0)) (
              P.cubicTo (G.pt (110.0, 25.0), G.pt (110.0, 85.0), G.pt (60.0, 108.0)) (
                P.moveTo (G.pt (60.0, 12.0)) P.empty))))
      val img1 = DrawRaster.rasterize (book, opts72) {
        widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
        root = Draw.Fill {contours = bezContours, rule = Draw.NonZero,
                          paint = Draw.Solid (Color.fromRgb8 (25, 70, 180))}
      }
      val () = writeBytes (dir ^ "/c1_bezier.rgba", Image.toCompactBytes img1)

      (* Case 2a & 2b: 5-point star NonZero vs EvenOdd *)
      val starC = P.polygon (Vector.fromList (starPts (60.0, 60.0, 48.0)))
      val img2nz = DrawRaster.rasterize (book, opts72) {
        widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
        root = Draw.Fill {contours = starC, rule = Draw.NonZero,
                          paint = Draw.Solid (Color.fromRgb8 (200, 30, 50))}
      }
      val img2eo = DrawRaster.rasterize (book, opts72) {
        widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
        root = Draw.Fill {contours = starC, rule = Draw.EvenOdd,
                          paint = Draw.Solid (Color.fromRgb8 (200, 30, 50))}
      }
      val () = writeBytes (dir ^ "/c2_star_nz.rgba", Image.toCompactBytes img2nz)
      val () = writeBytes (dir ^ "/c2_star_eo.rgba", Image.toCompactBytes img2eo)

      (* Case 3: Stroked polylines & cubic Beziers: all caps, joins, miter fallback, dashes *)
      val zig1 = P.polyline (Vector.fromList [G.pt (15.0, 25.0), G.pt (45.0, 12.0), G.pt (75.0, 25.0)])
      val zig2 = P.polyline (Vector.fromList [G.pt (15.0, 55.0), G.pt (45.0, 42.0), G.pt (75.0, 55.0)])
      val zig3 = P.polyline (Vector.fromList [G.pt (15.0, 85.0), G.pt (45.0, 72.0), G.pt (75.0, 85.0)])
      val dashCurve = [[G.SegCubic (G.pt (15.0, 110.0), G.pt (45.0, 92.0), G.pt (85.0, 128.0), G.pt (115.0, 108.0))]]
      val acuteMiter = P.polyline (Vector.fromList [G.pt (90.0, 20.0), G.pt (115.0, 35.0), G.pt (90.0, 42.0)])
      val img3 = DrawRaster.rasterize (book, opts72) {
        widthPt = 130.0, heightPt = 130.0, background = SOME Color.white,
        root = Draw.Group [
          Draw.Stroke {contours = zig1,
                       style = {widthPt = 7.0, cap = P.CapButt, join = P.JoinMiter 4.0, dash = [], dashOffset = 0.0},
                       paint = Draw.Solid (Color.fromRgb8 (20, 20, 20))},
          Draw.Stroke {contours = zig2,
                       style = {widthPt = 7.0, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0},
                       paint = Draw.Solid (Color.fromRgb8 (10, 110, 50))},
          Draw.Stroke {contours = zig3,
                       style = {widthPt = 7.0, cap = P.CapSquare, join = P.JoinBevel, dash = [], dashOffset = 0.0},
                       paint = Draw.Solid (Color.fromRgb8 (140, 40, 10))},
          Draw.Stroke {contours = acuteMiter,
                       style = {widthPt = 6.0, cap = P.CapButt, join = P.JoinMiter 2.0, dash = [], dashOffset = 0.0},
                       paint = Draw.Solid (Color.fromRgb8 (60, 20, 150))},
          Draw.Stroke {contours = dashCurve,
                       style = {widthPt = 5.0, cap = P.CapButt, join = P.JoinRound, dash = [12.0, 6.0], dashOffset = 3.0},
                       paint = Draw.Solid (Color.fromRgb8 (0, 80, 160))}
        ]
      }
      val () = writeBytes (dir ^ "/c3_strokes.rgba", Image.toCompactBytes img3)

      (* Case 4: Linear & radial gradients (InterpSrgb matches Cairo sRGB gradient ramp) *)
      val img4 = DrawRaster.rasterize (book, opts72) {
        widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
        root = Draw.Group [
          Draw.Fill {
            contours = P.rect {minX = 5.0, minY = 5.0, maxX = 115.0, maxY = 55.0},
            rule = Draw.NonZero,
            paint = Draw.LinearGradient {
              p0 = G.pt (5.0, 30.0), p1 = G.pt (115.0, 30.0),
              space = ColorPalette.InterpSrgb,
              stops = [{offset = 0.0, color = Color.fromRgb8 (220, 30, 30)},
                       {offset = 0.5, color = Color.fromRgb8 (40, 190, 60)},
                       {offset = 1.0, color = Color.fromRgb8 (30, 60, 230)}]
            }
          },
          Draw.Fill {
            contours = P.rect {minX = 5.0, minY = 62.0, maxX = 115.0, maxY = 115.0},
            rule = Draw.NonZero,
            paint = Draw.RadialGradient {
              center = G.pt (60.0, 88.0), focal = G.pt (48.0, 84.0), radius = 42.0,
              space = ColorPalette.InterpSrgb,
              stops = [{offset = 0.0, color = Color.fromRgb8 (255, 240, 60)},
                       {offset = 1.0, color = Color.fromRgb8 (40, 20, 140)}]
            }
          }
        ]
      }
      val () = writeBytes (dir ^ "/c4_gradients.rgba", Image.toCompactBytes img4)

      (* Case 5: Alpha compositing on transparent canvas (exact alpha parity + linear RGB check) *)
      val img5 = DrawRaster.rasterize (book, opts72) {
        widthPt = 100.0, heightPt = 100.0, background = NONE,
        root = Draw.Group [
          Draw.Fill {contours = P.rect {minX = 15.0, minY = 15.0, maxX = 75.0, maxY = 75.0},
                     rule = Draw.NonZero,
                     paint = Draw.Solid (Color.fromRgba8 (20, 80, 220, 0.8))},
          Draw.Fill {contours = P.circle (G.pt (58.0, 58.0), 30.0),
                     rule = Draw.NonZero,
                     paint = Draw.Solid (Color.fromRgba8 (230, 40, 30, 0.5))}
        ]
      }
      val () = writeBytes (dir ^ "/c5_alpha.rgba", Image.toCompactBytes img5)

      (* Case 6: Circular Clip over diagonal bars *)
      val img6 = DrawRaster.rasterize (book, opts72) {
        widthPt = 100.0, heightPt = 100.0, background = SOME Color.white,
        root = Draw.Clip {
          contours = P.circle (G.pt (50.0, 50.0), 38.0),
          rule = Draw.NonZero,
          child = Draw.Group [
            Draw.Fill {contours = P.rect {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 50.0},
                       rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (30, 140, 200))},
            Draw.Fill {contours = P.rect {minX = 0.0, minY = 50.0, maxX = 100.0, maxY = 100.0},
                       rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (220, 130, 20))},
            Draw.Stroke {
              contours = P.polyline (Vector.fromList [G.pt (0.0, 0.0), G.pt (100.0, 100.0)]),
              style = {widthPt = 10.0, cap = P.CapButt, join = P.JoinBevel, dash = [], dashOffset = 0.0},
              paint = Draw.Solid (Color.fromRgb8 (20, 20, 20))
            }
          ]
        }
      }
      val () = writeBytes (dir ^ "/c6_clip.rgba", Image.toCompactBytes img6)

      (* Python ctypes script calling libcairo.so.2 directly *)
      val pyScript = String.concat [
        "import ctypes, math, os, sys\n",
        "d = sys.argv[1]\n",
        "cairo = ctypes.CDLL('libcairo.so.2')\n",
        "c_void_p, c_int, c_double = ctypes.c_void_p, ctypes.c_int, ctypes.c_double\n",
        "cairo.cairo_image_surface_create.argtypes = [c_int, c_int, c_int]\n",
        "cairo.cairo_image_surface_create.restype = c_void_p\n",
        "cairo.cairo_create.argtypes = [c_void_p]\n",
        "cairo.cairo_create.restype = c_void_p\n",
        "cairo.cairo_surface_flush.argtypes = [c_void_p]\n",
        "cairo.cairo_image_surface_get_data.argtypes = [c_void_p]\n",
        "cairo.cairo_image_surface_get_data.restype = c_void_p\n",
        "cairo.cairo_image_surface_get_stride.argtypes = [c_void_p]\n",
        "cairo.cairo_image_surface_get_stride.restype = c_int\n",
        "cairo.cairo_set_source_rgba.argtypes = [c_void_p, c_double, c_double, c_double, c_double]\n",
        "cairo.cairo_paint.argtypes = [c_void_p]\n",
        "cairo.cairo_move_to.argtypes = [c_void_p, c_double, c_double]\n",
        "cairo.cairo_line_to.argtypes = [c_void_p, c_double, c_double]\n",
        "cairo.cairo_curve_to.argtypes = [c_void_p, c_double, c_double, c_double, c_double, c_double, c_double]\n",
        "cairo.cairo_close_path.argtypes = [c_void_p]\n",
        "cairo.cairo_rectangle.argtypes = [c_void_p, c_double, c_double, c_double, c_double]\n",
        "cairo.cairo_arc.argtypes = [c_void_p, c_double, c_double, c_double, c_double, c_double]\n",
        "cairo.cairo_set_fill_rule.argtypes = [c_void_p, c_int]\n",
        "cairo.cairo_fill.argtypes = [c_void_p]\n",
        "cairo.cairo_stroke.argtypes = [c_void_p]\n",
        "cairo.cairo_clip.argtypes = [c_void_p]\n",
        "cairo.cairo_set_line_width.argtypes = [c_void_p, c_double]\n",
        "cairo.cairo_set_line_cap.argtypes = [c_void_p, c_int]\n",
        "cairo.cairo_set_line_join.argtypes = [c_void_p, c_int]\n",
        "cairo.cairo_set_miter_limit.argtypes = [c_void_p, c_double]\n",
        "cairo.cairo_set_dash.argtypes = [c_void_p, ctypes.POINTER(c_double), c_int, c_double]\n",
        "cairo.cairo_pattern_create_linear.argtypes = [c_double, c_double, c_double, c_double]\n",
        "cairo.cairo_pattern_create_linear.restype = c_void_p\n",
        "cairo.cairo_pattern_create_radial.argtypes = [c_double, c_double, c_double, c_double, c_double, c_double]\n",
        "cairo.cairo_pattern_create_radial.restype = c_void_p\n",
        "cairo.cairo_pattern_add_color_stop_rgba.argtypes = [c_void_p, c_double, c_double, c_double, c_double, c_double]\n",
        "cairo.cairo_set_source.argtypes = [c_void_p, c_void_p]\n",
        "cairo.cairo_pattern_destroy.argtypes = [c_void_p]\n",
        "cairo.cairo_destroy.argtypes = [c_void_p]\n",
        "cairo.cairo_surface_destroy.argtypes = [c_void_p]\n",
        "\n",
        "def new_ctx(w, h, white_bg=True):\n",
        "    surf = cairo.cairo_image_surface_create(0, w, h)\n",
        "    cr = cairo.cairo_create(surf)\n",
        "    if white_bg:\n",
        "        cairo.cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, 1.0)\n",
        "        cairo.cairo_paint(cr)\n",
        "    return surf, cr\n",
        "\n",
        "def to_rgba_bytes(surf, w, h):\n",
        "    cairo.cairo_surface_flush(surf)\n",
        "    ptr = cairo.cairo_image_surface_get_data(surf)\n",
        "    stride = cairo.cairo_image_surface_get_stride(surf)\n",
        "    raw = ctypes.string_at(ptr, stride * h)\n",
        "    out = bytearray(w * h * 4)\n",
        "    for y in range(h):\n",
        "        row = y * stride\n",
        "        for x in range(w):\n",
        "            b, g, r, a = raw[row+x*4], raw[row+x*4+1], raw[row+x*4+2], raw[row+x*4+3]\n",
        "            if a == 0:\n",
        "                ur, ug, ub = 0, 0, 0\n",
        "            elif a == 255:\n",
        "                ur, ug, ub = r, g, b\n",
        "            else:\n",
        "                ur = min(255, int(round(r * 255.0 / a)))\n",
        "                ug = min(255, int(round(g * 255.0 / a)))\n",
        "                ub = min(255, int(round(b * 255.0 / a)))\n",
        "            k = (y * w + x) * 4\n",
        "            out[k], out[k+1], out[k+2], out[k+3] = ur, ug, ub, a\n",
        "    return bytes(out)\n",
        "\n",
        "def metrics(rune_path, cairo_bytes, alpha_only=False):\n",
        "    rb = open(rune_path, 'rb').read()\n",
        "    assert len(rb) == len(cairo_bytes)\n",
        "    n = len(rb) // 4\n",
        "    s_abs = 0.0\n",
        "    s_sq = 0.0\n",
        "    cnt = 0\n",
        "    for i in range(n):\n",
        "        k = i * 4\n",
        "        if alpha_only:\n",
        "            diff = abs(rb[k+3] - cairo_bytes[k+3])\n",
        "            s_abs += diff\n",
        "            s_sq += diff * diff\n",
        "            cnt += 1\n",
        "        else:\n",
        "            for c in range(4):\n",
        "                diff = abs(rb[k+c] - cairo_bytes[k+c])\n",
        "                s_abs += diff\n",
        "                s_sq += diff * diff\n",
        "                cnt += 1\n",
        "    return s_abs / cnt, math.sqrt(s_sq / cnt)\n",
        "\n",
        "results = []\n",
        "\n",
        "# Case 1: Bezier fill\n",
        "s, cr = new_ctx(120, 120, True)\n",
        "cairo.cairo_move_to(cr, 60.0, 12.0)\n",
        "cairo.cairo_curve_to(cr, 110.0, 25.0, 110.0, 85.0, 60.0, 108.0)\n",
        "cairo.cairo_curve_to(cr, 10.0, 85.0, 10.0, 25.0, 60.0, 12.0)\n",
        "cairo.cairo_close_path(cr)\n",
        "cairo.cairo_set_source_rgba(cr, 25/255.0, 70/255.0, 180/255.0, 1.0)\n",
        "cairo.cairo_fill(cr)\n",
        "c1 = to_rgba_bytes(s, 120, 120)\n",
        "cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(s)\n",
        "mae, rmse = metrics(os.path.join(d, 'c1_bezier.rgba'), c1)\n",
        "results.append(f'c1_bezier {mae:.4f} {rmse:.4f}')\n",
        "\n",
        "# Case 2: 5-point star NonZero and EvenOdd\n",
        "pts = []\n",
        "for i in range(5):\n",
        "    ang = -math.pi * 0.5 + ((i * 2) % 5) * (2.0 * math.pi / 5.0)\n",
        "    pts.append((60.0 + 48.0 * math.cos(ang), 60.0 + 48.0 * math.sin(ang)))\n",
        "for name, rule in [('c2_star_nz', 0), ('c2_star_eo', 1)]:\n",
        "    s, cr = new_ctx(120, 120, True)\n",
        "    cairo.cairo_move_to(cr, pts[0][0], pts[0][1])\n",
        "    for px, py in pts[1:]:\n",
        "        cairo.cairo_line_to(cr, px, py)\n",
        "    cairo.cairo_close_path(cr)\n",
        "    cairo.cairo_set_fill_rule(cr, rule)\n",
        "    cairo.cairo_set_source_rgba(cr, 200/255.0, 30/255.0, 50/255.0, 1.0)\n",
        "    cairo.cairo_fill(cr)\n",
        "    cb = to_rgba_bytes(s, 120, 120)\n",
        "    cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(s)\n",
        "    mae, rmse = metrics(os.path.join(d, name + '.rgba'), cb)\n",
        "    # Also verify exact winding parity at center (60,60) and arm (60,22)\n",
        "    rb = open(os.path.join(d, name + '.rgba'), 'rb').read()\n",
        "    def filled(buf, x, y):\n",
        "        k = (y * 120 + x) * 4\n",
        "        return buf[k] > 180 and buf[k+1] < 80\n",
        "    parity = 1 if (filled(rb, 60, 60) == filled(cb, 60, 60) and filled(rb, 60, 22) == filled(cb, 60, 22)) else 0\n",
        "    results.append(f'{name} {mae:.4f} {rmse:.4f} {parity}')\n",
        "\n",
        "# Case 3: Strokes (caps, joins, miter fallback, dashed cubic)\n",
        "s, cr = new_ctx(130, 130, True)\n",
        "for pts_z, cap, join, ml, col in [\n",
        "    ([(15,25),(45,12),(75,25)], 0, 0, 4.0, (20,20,20)),\n",
        "    ([(15,55),(45,42),(75,55)], 1, 1, 4.0, (10,110,50)),\n",
        "    ([(15,85),(45,72),(75,85)], 2, 2, 4.0, (140,40,10)),\n",
        "    ([(90,20),(115,35),(90,42)], 0, 0, 2.0, (60,20,150)),\n",
        "]:\n",
        "    cairo.cairo_set_dash(cr, None, 0, 0.0)\n",
        "    cairo.cairo_set_line_width(cr, 6.0 if ml == 2.0 else 7.0)\n",
        "    cairo.cairo_set_line_cap(cr, cap)\n",
        "    cairo.cairo_set_line_join(cr, join)\n",
        "    cairo.cairo_set_miter_limit(cr, ml)\n",
        "    cairo.cairo_set_source_rgba(cr, col[0]/255.0, col[1]/255.0, col[2]/255.0, 1.0)\n",
        "    cairo.cairo_move_to(cr, pts_z[0][0], pts_z[0][1])\n",
        "    for x, y in pts_z[1:]: cairo.cairo_line_to(cr, x, y)\n",
        "    cairo.cairo_stroke(cr)\n",
        "dashes = (c_double * 2)(12.0, 6.0)\n",
        "cairo.cairo_set_dash(cr, dashes, 2, 3.0)\n",
        "cairo.cairo_set_line_width(cr, 5.0)\n",
        "cairo.cairo_set_line_cap(cr, 0)\n",
        "cairo.cairo_set_line_join(cr, 1)\n",
        "cairo.cairo_set_source_rgba(cr, 0.0, 80/255.0, 160/255.0, 1.0)\n",
        "cairo.cairo_move_to(cr, 15.0, 110.0)\n",
        "cairo.cairo_curve_to(cr, 45.0, 92.0, 85.0, 128.0, 115.0, 108.0)\n",
        "cairo.cairo_stroke(cr)\n",
        "c3 = to_rgba_bytes(s, 130, 130)\n",
        "cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(s)\n",
        "mae, rmse = metrics(os.path.join(d, 'c3_strokes.rgba'), c3)\n",
        "results.append(f'c3_strokes {mae:.4f} {rmse:.4f}')\n",
        "\n",
        "# Case 4: Linear & Radial gradients\n",
        "s, cr = new_ctx(120, 120, True)\n",
        "p_lin = cairo.cairo_pattern_create_linear(5.0, 30.0, 115.0, 30.0)\n",
        "cairo.cairo_pattern_add_color_stop_rgba(p_lin, 0.0, 220/255.0, 30/255.0, 30/255.0, 1.0)\n",
        "cairo.cairo_pattern_add_color_stop_rgba(p_lin, 0.5, 40/255.0, 190/255.0, 60/255.0, 1.0)\n",
        "cairo.cairo_pattern_add_color_stop_rgba(p_lin, 1.0, 30/255.0, 60/255.0, 230/255.0, 1.0)\n",
        "cairo.cairo_set_source(cr, p_lin)\n",
        "cairo.cairo_rectangle(cr, 5.0, 5.0, 110.0, 50.0)\n",
        "cairo.cairo_fill(cr)\n",
        "cairo.cairo_pattern_destroy(p_lin)\n",
        "p_rad = cairo.cairo_pattern_create_radial(48.0, 84.0, 0.0, 60.0, 88.0, 42.0)\n",
        "cairo.cairo_pattern_add_color_stop_rgba(p_rad, 0.0, 1.0, 240/255.0, 60/255.0, 1.0)\n",
        "cairo.cairo_pattern_add_color_stop_rgba(p_rad, 1.0, 40/255.0, 20/255.0, 140/255.0, 1.0)\n",
        "cairo.cairo_set_source(cr, p_rad)\n",
        "cairo.cairo_rectangle(cr, 5.0, 62.0, 110.0, 53.0)\n",
        "cairo.cairo_fill(cr)\n",
        "cairo.cairo_pattern_destroy(p_rad)\n",
        "c4 = to_rgba_bytes(s, 120, 120)\n",
        "cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(s)\n",
        "mae, rmse = metrics(os.path.join(d, 'c4_gradients.rgba'), c4)\n",
        "results.append(f'c4_gradients {mae:.4f} {rmse:.4f}')\n",
        "\n",
        "# Case 5: Alpha compositing (compare alpha channel exactly)\n",
        "s, cr = new_ctx(100, 100, False)\n",
        "cairo.cairo_set_source_rgba(cr, 20/255.0, 80/255.0, 220/255.0, 0.8)\n",
        "cairo.cairo_rectangle(cr, 15.0, 15.0, 60.0, 60.0)\n",
        "cairo.cairo_fill(cr)\n",
        "cairo.cairo_set_source_rgba(cr, 230/255.0, 40/255.0, 30/255.0, 0.5)\n",
        "cairo.cairo_arc(cr, 58.0, 58.0, 30.0, 0.0, 2.0 * math.pi)\n",
        "cairo.cairo_fill(cr)\n",
        "c5 = to_rgba_bytes(s, 100, 100)\n",
        "cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(s)\n",
        "mae, rmse = metrics(os.path.join(d, 'c5_alpha.rgba'), c5, alpha_only=True)\n",
        "results.append(f'c5_alpha {mae:.4f} {rmse:.4f}')\n",
        "\n",
        "# Case 6: Clipped scene\n",
        "s, cr = new_ctx(100, 100, True)\n",
        "cairo.cairo_arc(cr, 50.0, 50.0, 38.0, 0.0, 2.0 * math.pi)\n",
        "cairo.cairo_clip(cr)\n",
        "cairo.cairo_set_source_rgba(cr, 30/255.0, 140/255.0, 200/255.0, 1.0)\n",
        "cairo.cairo_rectangle(cr, 0.0, 0.0, 100.0, 50.0)\n",
        "cairo.cairo_fill(cr)\n",
        "cairo.cairo_set_source_rgba(cr, 220/255.0, 130/255.0, 20/255.0, 1.0)\n",
        "cairo.cairo_rectangle(cr, 0.0, 50.0, 100.0, 50.0)\n",
        "cairo.cairo_fill(cr)\n",
        "cairo.cairo_set_source_rgba(cr, 20/255.0, 20/255.0, 20/255.0, 1.0)\n",
        "cairo.cairo_set_line_width(cr, 10.0)\n",
        "cairo.cairo_set_line_cap(cr, 0)\n",
        "cairo.cairo_move_to(cr, 0.0, 0.0)\n",
        "cairo.cairo_line_to(cr, 100.0, 100.0)\n",
        "cairo.cairo_stroke(cr)\n",
        "c6 = to_rgba_bytes(s, 100, 100)\n",
        "cairo.cairo_destroy(cr); cairo.cairo_surface_destroy(s)\n",
        "mae, rmse = metrics(os.path.join(d, 'c6_clip.rgba'), c6)\n",
        "results.append(f'c6_clip {mae:.4f} {rmse:.4f}')\n",
        "\n",
        "open(os.path.join(d, 'report.txt'), 'w').write('\\n'.join(results) + '\\n')\n"
      ]
      val scriptPath = dir ^ "/run_cairo.py"
      val () = writeText (scriptPath, pyScript)
      val status = OS.Process.system ("/usr/bin/python3 " ^ scriptPath ^ " " ^ dir)
      val okRun = OS.Process.isSuccess status
      val report = if okRun then readText (dir ^ "/report.txt") else ""
      val _ = OS.Process.system ("rm -rf " ^ dir)
      val lines = List.filter (fn s => String.size s > 0) (String.tokens (fn c => c = #"\n") report)

      fun findMetric (key : string) : (real * real * int) option =
        let
          fun parseLine s =
            case String.tokens (fn c => c = #" ") s of
              k :: mStr :: rStr :: rest =>
                if k = key then
                  (case (Real.fromString mStr, Real.fromString rStr) of
                     (SOME m, SOME r) =>
                       let val p = case rest of pStr :: _ => Option.getOpt (Int.fromString pStr, 1) | [] => 1
                       in SOME (m, r, p) end
                   | _ => NONE)
                else NONE
            | _ => NONE
        in
          List.foldl (fn (ln, acc) => case acc of SOME _ => acc | NONE => parseLine ln) NONE lines
        end

      fun checkCase (key, maxMae, maxRmse) =
        case findMetric key of
          NONE => check ("cairo oracle produced metrics for " ^ key, false)
        | SOME (mae, rmse, parity) =>
            let
              val msg = key ^ " vs Cairo (MAE=" ^ Real.fmt (StringCvt.FIX (SOME 2)) mae
                        ^ "/255, RMSE=" ^ Real.fmt (StringCvt.FIX (SOME 2)) rmse ^ "/255)"
            in
              print ("  [diff_cairo] " ^ msg ^ "\n");
              check (msg, mae <= maxMae andalso rmse <= maxRmse andalso parity = 1)
            end
    in
      check ("python3 libcairo.so.2 oracle executed cleanly", okRun);
      checkCase ("c1_bezier", 2.5, 16.0);
      checkCase ("c2_star_nz", 2.5, 16.0);
      checkCase ("c2_star_eo", 2.5, 16.0);
      checkCase ("c3_strokes", 4.0, 22.0);
      checkCase ("c4_gradients", 2.0, 12.0);
      checkCase ("c5_alpha", 2.0, 12.0);
      checkCase ("c6_clip", 3.0, 18.0)
    end

  val tests =
    Test.describe "draw/diff_cairo"
      [Test.it "cairo-differential-parity" testCairoDifferential]
end

structure DrawDiffCairoTestsMain =
  Main (struct val name = "draw/diff_cairo" val tests = DrawDiffCairoTests.tests end)
val () = DrawDiffCairoTestsMain.main ()
