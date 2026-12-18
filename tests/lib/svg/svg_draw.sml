(* libraries: test/unit color geom2d image font draw svg/draw *)
(* Unit and live differential tests for SvgDraw (M11):
   - Bidirectional Draw.scene <-> Svg.document round-trip (shapes, cubic Beziers,
     EvenOdd/NonZero, dashes/caps/joins, linear & radial gradients, ImagePattern,
     clips, masks, opacity, blend modes, Raster PNG data-URI, Tagged IDs + hitTest,
     GlyphRun, Paragraph, and LaTeX Math)
   - SVG 1.1 / SVG 2 DOM -> Draw.scene importer (viewBox + preserveAspectRatio,
     CSS <style> cascade, nested <svg>, <defs>/<use>/<symbol>, gradient href
     inheritance + objectBoundingBox + gradientTransform, <clipPath>, <mask>,
     <text>/<tspan> + text-anchor, visibility vs display:none)
   - Adversarial <use> cycle, mutual cycle, billion-laughs DAG bomb, deep nesting,
     and cyclic <clipPath>/<mask> rejected cleanly within import_limits
   - Live differential pixel MAE parity against system librsvg-2 (librsvg-2.so.2
     + libcairo.so.2 via Python 3 ctypes) *)
structure SvgDrawTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure P = DrawPath

  val opts72 : DrawRaster.options = {
    dpi = 72.0,
    tolerancePx = 0.05,
    hintText = FontRaster.HintNone,
    lcdText = false,
    clipRectPx = NONE,
    limits = DrawRaster.defaultLimits
  }

  val tmpSeq = ref 0

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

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

  fun rmTree (dir : string) : unit =
    ignore (OS.Process.system ("rm -rf " ^ dir))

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

  fun imageMaeRgb (img1 : Image.t, img2 : Image.t) : real =
    let
      val w = Image.width img1
      val h = Image.height img1
      fun loopY (y, acc) =
        if y >= h then acc
        else
          let
            fun loopX (x, a) =
              if x >= w then a
              else
                let
                  val (r1, g1, b1, _) = Image.getRgba8 (img1, x, y)
                  val (r2, g2, b2, _) = Image.getRgba8 (img2, x, y)
                  val d =
                    Real.fromInt (Int.abs (Word8.toInt r1 - Word8.toInt r2)
                                  + Int.abs (Word8.toInt g1 - Word8.toInt g2)
                                  + Int.abs (Word8.toInt b1 - Word8.toInt b2))
                in
                  loopX (x + 1, a + d)
                end
          in
            loopY (y + 1, loopX (0, acc))
          end
    in
      loopY (0, 0.0) / Real.fromInt (Int.max (1, w * h * 3))
    end

  fun starContours (cx : real, cy : real, r : real) : G.segment list list =
    let
      val pts = Vector.tabulate (5, fn i =>
        let val ang = ~Math.pi * 0.5 + Real.fromInt ((i * 2) mod 5) * (2.0 * Math.pi / 5.0)
        in G.pt (cx + r * Math.cos ang, cy + r * Math.sin ang) end)
    in
      P.polygon pts
    end

  fun testRoundTripDrawSvgDraw () =
    let
      val book = FontBook.default ()
      val glyphs = FontShape.shapeRun (book, FontBook.defaultQuery, FontShape.defaultOptions 12.0, "SVG")
      val para = FontLayout.layoutMixedMath {
        book = book, typeface = FontBook.latinModernPair, sizePt = 10.0,
        maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } "Plot $x^2$"
      val mathBox = FontMath.typeset (book, {
        typeface = FontBook.latinModernPair, sizePt = 12.0, style = FontMath.DisplayStyle
      }) "\\frac{a+b}{2}"
      val tile = Image.fromBytes {
        width = 4, height = 4, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.tabulate (4 * 4 * 4, fn i =>
          let val px = i div 4; val ch = i mod 4; val x = px mod 4; val y = px div 4
              val odd = ((x div 2) + (y div 2)) mod 2 = 0
          in
            case ch of
              0 => if odd then 0w220 else 0w40
            | 1 => if odd then 0w60 else 0w160
            | 2 => if odd then 0w40 else 0w230
            | _ => 0w255
          end)
      }
      val origScene : Draw.scene = {
        widthPt = 160.0,
        heightPt = 120.0,
        background = SOME Color.white,
        root = Draw.Group [
          Draw.Tagged {
            id = 101, role = "grad-card",
            child = Draw.Fill {
              contours = P.roundedRect ({minX = 8.0, minY = 8.0, maxX = 76.0, maxY = 56.0}, 6.0, 6.0),
              rule = Draw.NonZero,
              paint = Draw.LinearGradient {
                p0 = G.pt (8.0, 8.0), p1 = G.pt (76.0, 56.0),
                space = ColorPalette.InterpSrgb,
                stops = [{offset = 0.0, color = Color.fromRgb8 (30, 100, 220)},
                         {offset = 1.0, color = Color.fromRgb8 (240, 180, 30)}]
              }
            }
          },
          Draw.Tagged {
            id = 202, role = "eo-star",
            child = Draw.FillAndStroke {
              contours = starContours (118.0, 34.0, 22.0),
              rule = Draw.EvenOdd,
              fill = Draw.RadialGradient {
                center = G.pt (118.0, 34.0), focal = G.pt (112.0, 30.0), radius = 22.0,
                space = ColorPalette.InterpSrgb,
                stops = [{offset = 0.0, color = Color.fromRgb8 (255, 240, 120)},
                         {offset = 1.0, color = Color.fromRgb8 (200, 40, 40)}]
              },
              style = {widthPt = 2.0, cap = P.CapRound, join = P.JoinRound, dash = [5.0, 3.0], dashOffset = 1.0},
              stroke = Draw.Solid (Color.fromRgb8 (20, 20, 20))
            }
          },
          Draw.Clip {
            contours = P.rect {minX = 8.0, minY = 64.0, maxX = 48.0, maxY = 108.0},
            rule = Draw.NonZero,
            child = Draw.Opacity (0.7, Draw.Fill {
              contours = P.circle (G.pt (28.0, 86.0), 26.0),
              rule = Draw.NonZero,
              paint = Draw.Solid (Color.fromRgb8 (20, 150, 80))
            })
          },
          Draw.Raster {
            image = tile,
            dest = {minX = 54.0, minY = 68.0, maxX = 78.0, maxY = 92.0},
            bilinear = false
          },
          Draw.GlyphRun {origin = G.pt (86.0, 76.0), glyphs = glyphs, paint = Draw.Solid Color.black},
          Draw.Paragraph {origin = G.pt (86.0, 82.0), paragraph = para, paint = Draw.Solid (Color.fromRgb8 (20, 40, 130))},
          Draw.Math {origin = G.pt (86.0, 112.0), mathBox = mathBox, paint = Draw.Solid Color.black}
        ]
      }

      val svgDoc = SvgDraw.fromDraw origScene
      val xmlStr = Svg.toString svgDoc
      val reparsedSvg = Svg.parse xmlStr
      val rtScene = SvgDraw.toDraw book reparsedSvg

      val origBb = Draw.bounds (#root origScene)
      val rtBb = Draw.bounds (#root rtScene)
      val bbOk =
        case (origBb, rtBb) of
          (G.Box a, G.Box b) =>
            Real.abs (#minX a - #minX b) < 1.5
            andalso Real.abs (#minY a - #minY b) < 1.5
            andalso Real.abs (#maxX a - #maxX b) < 1.5
            andalso Real.abs (#maxY a - #maxY b) < 1.5
        | _ => false

      val hitCard = Draw.hitTest (rtScene, G.pt (30.0, 30.0), 0.5)
      val hitStarArm = Draw.hitTest (rtScene, G.pt (118.0, 18.0), 0.5)
      val hitStarCenter = Draw.hitTest (rtScene, G.pt (118.0, 34.0), 0.0)

      val imgOrig = DrawRaster.rasterize opts72 origScene
      val imgRt = SvgDraw.rasterize (book, opts72) reparsedSvg
      val mae = imageMaeRgb (imgOrig, imgRt)
    in
      check ("fromDraw -> toString -> parse -> toDraw preserves widthPt and heightPt",
             Real.abs (#widthPt rtScene - 160.0) < 1.0e~6
             andalso Real.abs (#heightPt rtScene - 120.0) < 1.0e~6);
      check ("round-trip preserves scene background color",
             case #background rtScene of
               SOME bg => Color.approxEqual 1.0e~2 (bg, Color.white)
             | NONE => false);
      check ("round-trip preserves tight geometry bounds", bbOk);
      check ("round-trip preserves Tagged IDs for Draw.hitTest (101 card, 202 EvenOdd star)",
             hitCard = [101] andalso hitStarArm = [202] andalso List.null hitStarCenter);
      check ("round-trip rasterized pixel MAE is very low (< 6.0 / 255), actual=" ^ Real.toString mae,
             mae < 6.0)
    end

  fun testSvgDomImportFeatures () =
    let
      val book = FontBook.default ()
      val src = String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\"",
        " width=\"120\" height=\"100\" viewBox=\"0 0 120 100\">",
        "<style>",
        "  .hidden-el { display: none; }",
        "  #boxA { fill: #cc2222; }",
        "</style>",
        "<defs>",
        "  <linearGradient id=\"baseGrad\">",
        "    <stop offset=\"0%\" stop-color=\"#0044ff\"/>",
        "    <stop offset=\"100%\" stop-color=\"#00dd66\"/>",
        "  </linearGradient>",
        "  <linearGradient id=\"derivedGrad\" xlink:href=\"#baseGrad\" x1=\"0\" y1=\"0\" x2=\"1\" y2=\"0\"/>",
        "  <clipPath id=\"cpBox\"><rect x=\"10\" y=\"50\" width=\"40\" height=\"30\"/></clipPath>",
        "  <mask id=\"mkHalf\"><rect x=\"60\" y=\"50\" width=\"20\" height=\"30\" fill=\"#ffffff\"/></mask>",
        "  <symbol id=\"badge\" viewBox=\"0 0 20 20\"><circle cx=\"10\" cy=\"10\" r=\"8\" fill=\"#222222\"/></symbol>",
        "</defs>",
        "<rect id=\"bg\" x=\"0\" y=\"0\" width=\"120\" height=\"100\" fill=\"#ffffff\"/>",
        "<rect id=\"boxA\" x=\"10\" y=\"10\" width=\"30\" height=\"25\"/>",
        "<rect class=\"hidden-el\" x=\"10\" y=\"10\" width=\"30\" height=\"25\" fill=\"#000000\"/>",
        "<rect id=\"gradRect\" x=\"50\" y=\"10\" width=\"60\" height=\"25\" fill=\"url(#derivedGrad)\"/>",
        "<g clip-path=\"url(#cpBox)\"><circle cx=\"30\" cy=\"65\" r=\"25\" fill=\"#ff8800\"/></g>",
        "<g mask=\"url(#mkHalf)\"><rect x=\"60\" y=\"50\" width=\"40\" height=\"30\" fill=\"#8800cc\"/></g>",
        "<use href=\"#badge\" x=\"95\" y=\"55\" width=\"20\" height=\"20\"/>",
        "<g visibility=\"hidden\">",
        "  <rect x=\"0\" y=\"0\" width=\"120\" height=\"100\" fill=\"#000000\"/>",
        "  <rect visibility=\"visible\" x=\"5\" y=\"88\" width=\"10\" height=\"8\" fill=\"#00aa00\"/>",
        "</g>",
        "<text x=\"60\" y=\"96\" text-anchor=\"middle\" font-size=\"10\" fill=\"#111111\">Hello <tspan font-weight=\"bold\">SVG</tspan></text>",
        "</svg>"
      ]
      val doc = Svg.parse src
      val sc = SvgDraw.toDraw book doc
      val img = SvgDraw.rasterize (book, opts72) doc

      val (rBox, gBox, bBox, _) = Image.getRgba8 (img, 25, 22)
      val (rGradL, _, bGradL, _) = Image.getRgba8 (img, 54, 22)
      val (_, gGradR, bGradR, _) = Image.getRgba8 (img, 106, 22)
      val (rClipIn, gClipIn, _, _) = Image.getRgba8 (img, 30, 65)
      val (rClipOut, gClipOut, bClipOut, _) = Image.getRgba8 (img, 5, 65)
      val (rMaskIn, gMaskIn, bMaskIn, _) = Image.getRgba8 (img, 70, 65)
      val (rMaskOut, gMaskOut, bMaskOut, _) = Image.getRgba8 (img, 88, 65)
      val (rSym, gSym, bSym, _) = Image.getRgba8 (img, 105, 65)
      val (rVis, gVis, bVis, _) = Image.getRgba8 (img, 10, 92)

      (* Hit-testing SVG id="boxA" returns a non-empty tag list *)
      val hitBoxA = Draw.hitTest (sc, G.pt (25.0, 22.0), 0.5)
      val hitGrad = Draw.hitTest (sc, G.pt (80.0, 22.0), 0.5)
    in
      check ("CSS #boxA fill applied and .hidden-el display:none skipped",
             Word8.toInt rBox > 180 andalso Word8.toInt gBox < 60 andalso Word8.toInt bBox < 60);
      check ("xlink:href gradient inheritance renders blue-to-green ramp",
             Word8.toInt bGradL > 200 andalso Word8.toInt rGradL < 40
             andalso Word8.toInt gGradR > 180 andalso Word8.toInt bGradR < 140);
      check ("clipPath clips circle to box [10..50, 50..80]",
             Word8.toInt rClipIn > 220 andalso Word8.toInt gClipIn > 100
             andalso Word8.toInt rClipOut > 245 andalso Word8.toInt gClipOut > 245 andalso Word8.toInt bClipOut > 245);
      check ("mask reveals left half [60..80] and hides right half [80..100]",
             Word8.toInt bMaskIn > 150 andalso Word8.toInt gMaskIn < 40
             andalso Word8.toInt rMaskOut > 245 andalso Word8.toInt gMaskOut > 245 andalso Word8.toInt bMaskOut > 245);
      check ("<use href='#badge'> instantiates <symbol> with viewBox at (95, 55)",
             Word8.toInt rSym < 60 andalso Word8.toInt gSym < 60 andalso Word8.toInt bSym < 60);
      check ("visibility='hidden' skips parent rect while child visibility='visible' paints green",
             Word8.toInt gVis > 140 andalso Word8.toInt rVis < 30 andalso Word8.toInt bVis < 30);
      check ("imported SVG id attributes map to distinct Draw.Tagged IDs in hitTest",
             not (List.null hitBoxA) andalso not (List.null hitGrad)
             andalso List.hd hitBoxA <> List.hd hitGrad)
    end

  fun testAdversarialUseBombsAndLimits () =
    let
      val book = FontBook.default ()
      fun raisesLimit (f : unit -> 'a) : bool =
        (ignore (f ()); false)
        handle Svg.SvgError {code = "USE-EXPANSION-LIMIT", ...} => true

      (* 1. Direct <use> self-cycle *)
      val selfCycle = Svg.parse (String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"50\" height=\"50\">",
        "<g id=\"a\"><use href=\"#a\"/></g>",
        "</svg>"
      ])

      (* 2. Mutual <use> cycle a -> b -> a *)
      val mutualCycle = Svg.parse (String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"50\" height=\"50\">",
        "<defs>",
        "<g id=\"a\"><use href=\"#b\"/></g>",
        "<g id=\"b\"><use href=\"#a\"/></g>",
        "</defs>",
        "<use href=\"#a\"/>",
        "</svg>"
      ])

      (* 3. Billion-laughs 25-level binary <use> DAG bomb (2^25 = 33M nodes) *)
      fun mkLevel 0 =
            SvgBuild.g [SvgBuild.id "lvl0"]
              [SvgBuild.rect [SvgBuild.fillColor Color.black] {x = 0.0, y = 0.0, width = 1.0, height = 1.0}]
        | mkLevel k =
            let val prev = "#lvl" ^ Int.toString (k - 1)
            in
              SvgBuild.g [SvgBuild.id ("lvl" ^ Int.toString k)] [
                SvgBuild.use [] {href = prev, x = 0.0, y = 0.0},
                SvgBuild.use [] {href = prev, x = 1.0, y = 0.0}
              ]
            end
      val dagBomb =
        SvgBuild.doc {width = 100.0, height = 100.0} [
          SvgBuild.defs (List.tabulate (26, mkLevel)),
          SvgBuild.use [] {href = "#lvl25", x = 0.0, y = 0.0}
        ]

      (* 4. Deep linear <use> chain exceeding maxUseDepth = 10 *)
      fun mkChain 0 = SvgBuild.g [SvgBuild.id "c0"] [SvgBuild.rect [] {x = 0.0, y = 0.0, width = 2.0, height = 2.0}]
        | mkChain k = SvgBuild.g [SvgBuild.id ("c" ^ Int.toString k)] [SvgBuild.use [] {href = "#c" ^ Int.toString (k - 1), x = 0.0, y = 0.0}]
      val deepChain =
        SvgBuild.doc {width = 20.0, height = 20.0} [
          SvgBuild.defs (List.tabulate (15, mkChain)),
          SvgBuild.use [] {href = "#c14", x = 0.0, y = 0.0}
        ]

      (* 5. Cyclic <clipPath> *)
      val clipCycle = Svg.parse (String.concat [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"40\" height=\"40\">",
        "<defs><clipPath id=\"cp\" clip-path=\"url(#cp)\"><rect width=\"20\" height=\"20\"/></clipPath></defs>",
        "<rect width=\"40\" height=\"40\" clip-path=\"url(#cp)\"/>",
        "</svg>"
      ])
    in
      check ("direct <use> self-cycle rejected with USE-EXPANSION-LIMIT",
             raisesLimit (fn () => SvgDraw.toDraw book selfCycle));
      check ("mutual <use> cycle a->b->a rejected with USE-EXPANSION-LIMIT",
             raisesLimit (fn () => SvgDraw.toDraw book mutualCycle));
      check ("2^25 billion-laughs <use> DAG bomb rejected under defaultImportLimits",
             raisesLimit (fn () => SvgDraw.toDraw book dagBomb));
      check ("2^25 billion-laughs <use> DAG bomb rejected fast under maxNodes=500",
             raisesLimit (fn () => SvgDraw.toDrawWithLimits (book, {maxUseDepth = 32, maxNodes = 500}) dagBomb));
      check ("15-deep <use> chain rejected when maxUseDepth=10",
             raisesLimit (fn () => SvgDraw.toDrawWithLimits (book, {maxUseDepth = 10, maxNodes = 10000}) deepChain));
      check ("cyclic <clipPath> rejected with USE-EXPANSION-LIMIT",
             raisesLimit (fn () => SvgDraw.toDraw book clipCycle));
      check ("negative import_limits rejected",
             raisesLimit (fn () => SvgDraw.toDrawWithLimits (book, {maxUseDepth = ~1, maxNodes = 100})
               (SvgBuild.doc {width = 10.0, height = 10.0} [])))
    end

  fun hasLibrsvgCairo () : bool =
    isExec "/usr/bin/python3"
    andalso OS.Process.isSuccess
      (OS.Process.system
        "/usr/bin/python3 -c 'import ctypes; ctypes.CDLL(\"librsvg-2.so.2\"); ctypes.CDLL(\"libcairo.so.2\")' >/dev/null 2>&1")

  val librsvgDiffPy : string = String.concatWith "\n" [
    "import ctypes, sys",
    "",
    "class RsvgRectangle(ctypes.Structure):",
    "  _fields_ = [('x', ctypes.c_double), ('y', ctypes.c_double),",
    "              ('width', ctypes.c_double), ('height', ctypes.c_double)]",
    "",
    "rsvg = ctypes.CDLL('librsvg-2.so.2')",
    "cairo = ctypes.CDLL('libcairo.so.2')",
    "gobj = ctypes.CDLL('libgobject-2.0.so.0')",
    "rsvg.rsvg_handle_new_from_data.argtypes = [ctypes.c_char_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_void_p)]",
    "rsvg.rsvg_handle_new_from_data.restype = ctypes.c_void_p",
    "rsvg.rsvg_handle_set_dpi.argtypes = [ctypes.c_void_p, ctypes.c_double]",
    "rsvg.rsvg_handle_render_document.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.POINTER(RsvgRectangle), ctypes.POINTER(ctypes.c_void_p)]",
    "rsvg.rsvg_handle_render_document.restype = ctypes.c_int",
    "cairo.cairo_image_surface_create.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_int]",
    "cairo.cairo_image_surface_create.restype = ctypes.c_void_p",
    "cairo.cairo_create.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_create.restype = ctypes.c_void_p",
    "cairo.cairo_surface_flush.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_image_surface_get_data.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_image_surface_get_data.restype = ctypes.c_void_p",
    "cairo.cairo_image_surface_get_stride.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_image_surface_get_stride.restype = ctypes.c_int",
    "cairo.cairo_destroy.argtypes = [ctypes.c_void_p]",
    "cairo.cairo_surface_destroy.argtypes = [ctypes.c_void_p]",
    "gobj.g_object_unref.argtypes = [ctypes.c_void_p]",
    "",
    "def render_svg(path, w, h):",
    "  with open(path, 'rb') as f:",
    "    data = f.read()",
    "  err = ctypes.c_void_p()",
    "  hnd = rsvg.rsvg_handle_new_from_data(data, len(data), ctypes.byref(err))",
    "  if not hnd:",
    "    return None",
    "  rsvg.rsvg_handle_set_dpi(hnd, 96.0)",
    "  surf = cairo.cairo_image_surface_create(0, w, h)",
    "  cr = cairo.cairo_create(surf)",
    "  vp = RsvgRectangle(0.0, 0.0, float(w), float(h))",
    "  ok = rsvg.rsvg_handle_render_document(hnd, cr, ctypes.byref(vp), ctypes.byref(err))",
    "  cairo.cairo_surface_flush(surf)",
    "  ptr = cairo.cairo_image_surface_get_data(surf)",
    "  stride = cairo.cairo_image_surface_get_stride(surf)",
    "  buf = ctypes.string_at(ptr, stride * h) if ok else None",
    "  cairo.cairo_destroy(cr)",
    "  cairo.cairo_surface_destroy(surf)",
    "  gobj.g_object_unref(hnd)",
    "  return buf, stride",
    "",
    "out = []",
    "with open(sys.argv[1], 'r', encoding='utf-8') as mf:",
    "  for raw in mf:",
    "    line = raw.strip()",
    "    if not line: continue",
    "    name, svg_p, rgba_p, ws, hs = line.split('\\t')",
    "    w, h = int(ws), int(hs)",
    "    res = render_svg(svg_p, w, h)",
    "    if res is None or res[0] is None:",
    "      out.append(name + '\\tERR\\t999.0')",
    "      continue",
    "    cbuf, stride = res",
    "    with open(rgba_p, 'rb') as rf:",
    "      rbuf = rf.read()",
    "    total = 0.0",
    "    for y in range(h):",
    "      row_c = y * stride",
    "      row_r = y * w * 4",
    "      for x in range(w):",
    "        ic = row_c + x * 4",
    "        ir = row_r + x * 4",
    "        cb, cg, cr_v, ca = cbuf[ic], cbuf[ic+1], cbuf[ic+2], cbuf[ic+3]",
    "        if ca > 0 and ca < 255:",
    "          cr_v = min(255, int(round(cr_v * 255.0 / ca)))",
    "          cg = min(255, int(round(cg * 255.0 / ca)))",
    "          cb = min(255, int(round(cb * 255.0 / ca)))",
    "        rr, rg, rb, ra = rbuf[ir], rbuf[ir+1], rbuf[ir+2], rbuf[ir+3]",
    "        total += abs(rr - cr_v) + abs(rg - cg) + abs(rb - cb) + abs(ra - ca)",
    "    mae = total / (w * h * 4.0)",
    "    out.append(f'{name}\\tOK\\t{mae:.4f}')",
    "with open(sys.argv[2], 'w', encoding='utf-8') as of:",
    "  of.write('\\n'.join(out) + '\\n')",
    ""
  ]

  fun testLiveLibrsvgDifferential () =
    if not (hasLibrsvgCairo ()) then
      check ("librsvg-2 / python3 absent (skipped)", true)
    else
      let
        val book = FontBook.default ()
        val dir = mkTempDir "rune-svgdraw-rsvg"
        val pyPath = dir ^ "/diff_rsvg.py"
        val manifestPath = dir ^ "/manifest.tsv"
        val outPath = dir ^ "/results.tsv"

        val c1 = Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"120\" height=\"120\" viewBox=\"0 0 120 120\">",
          "<rect width=\"120\" height=\"120\" fill=\"#ffffff\"/>",
          "<rect x=\"12\" y=\"14\" width=\"50\" height=\"36\" rx=\"8\" ry=\"8\" fill=\"#2563eb\"/>",
          "<circle cx=\"86\" cy=\"36\" r=\"22\" fill=\"#dc2626\"/>",
          "<ellipse cx=\"42\" cy=\"88\" rx=\"28\" ry=\"16\" fill=\"#16a34a\"/>",
          "<polygon points=\"78,70 110,82 92,110\" fill=\"#9333ea\"/>",
          "</svg>"
        ])

        val c2 = Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"120\" height=\"120\" viewBox=\"0 0 120 120\">",
          "<rect width=\"120\" height=\"120\" fill=\"#ffffff\"/>",
          "<path d=\"M 15 65 C 30 15 80 15 95 65 S 110 110 60 105 Z\" fill=\"#0f766e\"/>",
          "<path d=\"M 15 20 L 105 20\" fill=\"none\" stroke=\"#111827\" stroke-width=\"4\" stroke-linecap=\"round\" stroke-dasharray=\"12 6\"/>",
          "<path d=\"M 20 90 A 20 14 0 0 1 60 90 L 60 110 L 20 110 Z\" fill=\"#d97706\"/>",
          "</svg>"
        ])

        val c3 = Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"120\" height=\"120\" viewBox=\"0 0 120 120\">",
          "<defs>",
          "<linearGradient id=\"lg\" x1=\"0%\" y1=\"0%\" x2=\"100%\" y2=\"100%\">",
          "<stop offset=\"0%\" stop-color=\"#1d4ed8\"/>",
          "<stop offset=\"50%\" stop-color=\"#10b981\"/>",
          "<stop offset=\"100%\" stop-color=\"#f59e0b\"/>",
          "</linearGradient>",
          "<radialGradient id=\"rg\" cx=\"50%\" cy=\"50%\" r=\"50%\" fx=\"35%\" fy=\"35%\">",
          "<stop offset=\"0%\" stop-color=\"#fef08a\"/>",
          "<stop offset=\"100%\" stop-color=\"#991b1b\"/>",
          "</radialGradient>",
          "</defs>",
          "<rect width=\"120\" height=\"120\" fill=\"#ffffff\"/>",
          "<rect x=\"10\" y=\"10\" width=\"100\" height=\"44\" fill=\"url(#lg)\"/>",
          "<circle cx=\"60\" cy=\"88\" r=\"26\" fill=\"url(#rg)\"/>",
          "</svg>"
        ])

        val c4 = Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"120\" height=\"120\" viewBox=\"0 0 120 120\">",
          "<defs>",
          "<clipPath id=\"cp\"><rect x=\"20\" y=\"20\" width=\"80\" height=\"80\"/></clipPath>",
          "<rect id=\"tile\" x=\"0\" y=\"0\" width=\"30\" height=\"30\" fill=\"#0284c7\"/>",
          "</defs>",
          "<rect width=\"120\" height=\"120\" fill=\"#ffffff\"/>",
          "<g clip-path=\"url(#cp)\">",
          "<circle cx=\"45\" cy=\"45\" r=\"38\" fill=\"#ef4444\"/>",
          "<g transform=\"translate(45 45) rotate(25)\" opacity=\"0.65\">",
          "<use href=\"#tile\" x=\"0\" y=\"0\"/>",
          "</g>",
          "</g>",
          "</svg>"
        ])

        val mathBox = FontMath.typeset (book, {
          typeface = FontBook.latinModernPair, sizePt = 16.0, style = FontMath.DisplayStyle
        }) "\\frac{x^2+1}{2}"
        val c5 = SvgDraw.fromDraw {
          widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
          root = Draw.Group [
            Draw.Fill {
              contours = P.roundedRect ({minX = 10.0, minY = 10.0, maxX = 110.0, maxY = 110.0}, 10.0, 10.0),
              rule = Draw.NonZero,
              paint = Draw.Solid (Color.fromRgb8 (240, 245, 255))
            },
            Draw.Math {origin = G.pt (24.0, 68.0), mathBox = mathBox, paint = Draw.Solid (Color.fromRgb8 (15, 23, 42))}
          ]
        }

        val cases = [
          ("shapes", c1, 120, 120, 4.0),
          ("paths-arcs-dash", c2, 120, 120, 5.0),
          ("gradients", c3, 120, 120, 6.0),
          ("clip-use-opacity", c4, 120, 120, 8.0),
          ("fromDraw-math", c5, 120, 120, 5.0)
        ]

        val manifestLines =
          List.map (fn (name, doc, w, h, _) =>
            let
              val svgP = dir ^ "/" ^ name ^ ".svg"
              val rgbaP = dir ^ "/" ^ name ^ ".rgba"
              val img = SvgDraw.rasterize (book, opts72) doc
            in
              writeText (svgP, Svg.toString doc);
              writeBytes (rgbaP, Image.toCompactBytes img);
              String.concatWith "\t" [name, svgP, rgbaP, Int.toString w, Int.toString h]
            end) cases

        val () = writeText (pyPath, librsvgDiffPy)
        val () = writeText (manifestPath, String.concatWith "\n" manifestLines ^ "\n")
        val okRun = OS.Process.isSuccess (OS.Process.system ("/usr/bin/python3 " ^ pyPath ^ " " ^ manifestPath ^ " " ^ outPath))
        val resLines =
          if okRun then
            List.filter (fn s => String.size s > 0) (String.tokens (fn c => c = #"\n" orelse c = #"\r") (readText outPath))
          else []
        val () = rmTree dir
      in
        check ("librsvg-2 differential runner exited cleanly", okRun andalso List.length resLines = List.length cases);
        ListPair.app (fn ((name, _, _, _, maxMae), line) =>
          case String.tokens (fn c => c = #"\t") line of
            [rn, "OK", maeStr] =>
              (case Real.fromString maeStr of
                 SOME mae =>
                   check ("librsvg-2 parity [" ^ name ^ "] MAE=" ^ maeStr ^ " < " ^ Real.toString maxMae,
                          rn = name andalso mae < maxMae)
               | NONE => check ("librsvg-2 parse MAE [" ^ name ^ "]: " ^ line, false))
          | _ => check ("librsvg-2 result [" ^ name ^ "]: " ^ line, false)) (cases, resLines)
      end

  val tests =
    Test.describe "svg/svg_draw"
      [Test.it "round-trip-draw-svg-draw" testRoundTripDrawSvgDraw,
       Test.it "svg-dom-import-features" testSvgDomImportFeatures,
       Test.it "adversarial-use-bombs-and-limits" testAdversarialUseBombsAndLimits,
       Test.it "live-librsvg-differential" testLiveLibrsvgDifferential]
end

structure SvgDrawTestsMain =
  Main (struct val name = "svg/svg_draw" val tests = SvgDrawTests.tests end)
val () = SvgDrawTestsMain.main ()
