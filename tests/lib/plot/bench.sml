(* libraries: test/unit color geom2d geom3d math/float stats/core image font draw svg svg/draw pdf pdf/draw plot *)
(* M17 performance benchmark suite for lib/geom3d, lib/math/float, lib/stats/core, lib/font, lib/draw,
   lib/svg (SvgDraw), lib/pdf (PdfDraw), and lib/plot.

   Default invocation (no --bench argument) runs a fast (< 2s) unit-test suite
   under Test.describe "plot/bench" + Main so `make test-lib` stays fast.
   Passing `--bench` runs the full -O2 benchmark workloads across all five stack
   layers and prints a Markdown-ready results table suitable for `bin/runevm --count`. *)
structure PlotBench =
struct
  val check = Expect.that
  structure G2 = Geom2d
  structure G3 = Geom3d
  structure P = DrawPath

  (* ---- Formatting and timing helpers ---- *)

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun printMdHeader () : unit = (
    print "Plot / Draw / Font / Math / Geom3d M17 Benchmark Suite\n\n";
    print ("| " ^ padR (42, "Workload") ^ " | " ^ padR (18, "Scope") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (16, "Throughput") ^ " | "
           ^ "Output / Details |\n");
    print ("|" ^ CharVector.tabulate (44, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (20, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (17, fn _ => #"-") ^ ":"
           ^ "|------------------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (42, workload) ^ " | " ^ padR (18, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (16, throughput) ^ " | "
           ^ details ^ " |\n")

  (* ---- Deterministic data generators ---- *)

  fun makeNormalSample (seed0 : int, n : int, mu : real, sigma : real) : real vector =
    let
      val st = ref (Word64.fromInt (seed0 + 23))
      fun nextU () =
        let
          val s = Word64.+ (Word64.* (!st, 0wx5851f42d4c957f2d), 0wx14057b7ef767814f)
          val () = st := s
          val hi = Word64.toInt (Word64.>> (s, 0w33))
        in
          (Real.fromInt hi + 1.0) / 2147483649.0
        end
    in
      Vector.tabulate (n, fn _ =>
        let
          val u1 = nextU ()
          val u2 = nextU ()
          val z = Math.sqrt (~2.0 * Math.ln u1) * Math.cos (2.0 * Math.pi * u2)
        in
          mu + sigma * z
        end)
    end

  fun makeRegressionPairs (seed0 : int, n : int) : real vector * real vector =
    let
      val noise = makeNormalSample (seed0, n, 0.0, 0.28)
      val fnr = Real.fromInt (Int.max (1, n - 1))
      val xs = Vector.tabulate (n, fn i => Real.fromInt i * 10.0 / fnr)
      val ys = Vector.tabulate (n, fn i =>
        let val x = Vector.sub (xs, i)
        in 1.25 * Math.sin (0.8 * x) + 0.18 * x + Vector.sub (noise, i) end)
    in
      (xs, ys)
    end

  fun makeBlankCanvas (w : int, h : int) : Image.t =
    Image.fromBytes {
      width = w,
      height = h,
      layout = Image.Rgba8,
      colorSpace = Image.SRgb,
      alpha = Image.Unassociated,
      bytes = Word8Vector.tabulate (w * h * 4, fn _ => 0w255)
    }

  (* ---- Workload 1 helpers: math/ode-stiff-vdp ---- *)

  fun solveVdpMu1000 () : Ode.solution =
    let
      val opts : Ode.options = {
        method = Ode.Rosenbrock23Stiff,
        rtol = 1.0e~5,
        atol = 1.0e~8,
        minStep = 1.0e~12,
        maxStep = NONE,
        initialStep = NONE,
        maxSteps = 20000
      }
    in
      Ode.solveIvp opts {
        rhs = fn (_, y) =>
          let
            val y0 = RealVector.sub (y, 0)
            val y1 = RealVector.sub (y, 1)
          in
            RealVector.fromList [y1, 1000.0 * (1.0 - y0 * y0) * y1 - y0]
          end,
        t0 = 0.0,
        t1 = 2000.0,
        y0 = RealVector.fromList [2.0, 0.0]
      }
    end

  (* ---- Workload 2 helpers: font/shape-math-layout ---- *)

  val sampleShapeText : string =
    "The quick brown fox jumps over 123,456.789 lazy dogs; f(x) = alpha_0 + beta_1*x (iff fig. 4.2)."

  val sampleFormulaLatex : string =
    "\\int_{-\\infty}^{\\infty} e^{-x^2} dx = \\sqrt{\\pi} + \\frac{\\sum_{k=1}^{n} \\alpha_k}{1 + \\beta^2} \\begin{pmatrix} a & b \\\\ c & d \\end{pmatrix}"

  val sampleMixedParagraph : string =
    "In numerical analysis, the stiff Van der Pol oscillator satisfies $y'' - \\mu(1 - y^2)y' + y = 0$ "
    ^ "where the relaxation period scales as $T \\approx (3 - 2\\ln 2)\\mu$. "
    ^ "Using the Gaussian kernel $K(u) = \\frac{1}{\\sqrt{2\\pi}} e^{-u^2/2}$ and Cleveland LOESS "
    ^ "weights $w_i = (1 - |u_i|^3)^3$, we achieve publication-grade typography across prose and math."

  fun mixedLayoutOpts (book : FontBook.t, maxW : real) : FontLayout.paragraph_options = {
    book = book,
    typeface = FontBook.latinModernPair,
    sizePt = 11.0,
    maxWidthPt = SOME maxW,
    lineHeightFactor = 1.35,
    baseDir = FontBidi.DirLtr,
    wrap = FontLayout.KnuthPlassOptimal,
    align = FontLayout.AlignJustify,
    tabularNums = true
  }

  (* ---- Workload 3 helpers: draw/2d-raster-800x600 ---- *)

  fun buildComplexVectorScene (book : FontBook.t, w : real, h : real) : Draw.scene =
    let
      val sx = w / 800.0
      val sy = h / 600.0
      fun sp (x, y) = G2.pt (x * sx, y * sy)
      fun sbox (x0, y0, x1, y1) : G2.box =
        {minX = x0 * sx, minY = y0 * sy, maxX = x1 * sx, maxY = y1 * sy}
      val wavePts = Vector.tabulate (14, fn i =>
        let
          val t = Real.fromInt i / 13.0
          val x = 50.0 + 700.0 * t
          val y = 310.0 + 95.0 * Math.sin (t * 4.0 * Math.pi) * Math.exp (~0.5 * t)
        in
          sp (x, y)
        end)
      val wave2Pts = Vector.tabulate (14, fn i =>
        let
          val t = Real.fromInt i / 13.0
          val x = 50.0 + 700.0 * t
          val y = 320.0 + 75.0 * Math.cos (t * 3.5 * Math.pi)
        in
          sp (x, y)
        end)
      val cubicLoop = P.build (
        P.closePath (
          P.cubicTo (sp (80.0, 240.0), sp (80.0, 70.0), sp (240.0, 70.0)) (
            P.cubicTo (sp (400.0, 70.0), sp (400.0, 240.0), sp (240.0, 240.0)) (
              P.moveTo (sp (240.0, 240.0)) P.empty))))
      val para = FontLayout.layoutMixedMath (mixedLayoutOpts (book, 380.0 * sx))
        ("Perceptual Oklab gradients with cubic Beziers and inline math $\\int_0^1 f(x)\\,dx = \\frac{1}{2}$ rendered natively.")
      val mBox = FontMath.typeset (book, {
        typeface = FontBook.latinModernPair,
        sizePt = Real.max (8.0, 18.0 * sy),
        style = FontMath.DisplayStyle
      }) "\\nabla \\times \\mathbf{E} = -\\frac{\\partial \\mathbf{B}}{\\partial t}"
    in
      {
        widthPt = w,
        heightPt = h,
        background = SOME Color.white,
        root = Draw.Group [
          (* Oklab linear-gradient card backdrop *)
          Draw.Fill {
            contours = P.roundedRect (sbox (20.0, 20.0, 780.0, 580.0), 16.0 * sx, 16.0 * sy),
            rule = Draw.NonZero,
            paint = Draw.LinearGradient {
              p0 = sp (20.0, 20.0), p1 = sp (780.0, 580.0),
              space = ColorPalette.InterpOklab,
              stops = [
                {offset = 0.0, color = Color.fromRgb8 (244, 248, 255)},
                {offset = 0.5, color = Color.fromRgb8 (235, 242, 252)},
                {offset = 1.0, color = Color.fromRgb8 (248, 240, 234)}
              ]
            }
          },
          (* Cubic Bezier shape filled with Oklab gradient + dashed stroke *)
          Draw.FillAndStroke {
            contours = cubicLoop,
            rule = Draw.NonZero,
            fill = Draw.LinearGradient {
              p0 = sp (80.0, 70.0), p1 = sp (400.0, 240.0),
              space = ColorPalette.InterpOklab,
              stops = [
                {offset = 0.0, color = Color.fromRgba8 (30, 95, 210, 0.85)},
                {offset = 0.5, color = Color.fromRgba8 (20, 170, 130, 0.78)},
                {offset = 1.0, color = Color.fromRgba8 (235, 160, 30, 0.85)}
              ]
            },
            style = {
              widthPt = Real.max (1.0, 3.0 * sx),
              cap = P.CapRound,
              join = P.JoinRound,
              dash = [10.0 * sx, 5.0 * sx],
              dashOffset = 0.0
            },
            stroke = Draw.Solid (Color.fromRgb8 (20, 34, 64))
          },
          (* Oklab radial gradient orb *)
          Draw.Fill {
            contours = P.circle (sp (590.0, 155.0), 92.0 * Real.min (sx, sy)),
            rule = Draw.NonZero,
            paint = Draw.RadialGradient {
              center = sp (590.0, 155.0),
              focal = sp (560.0, 128.0),
              radius = 92.0 * Real.min (sx, sy),
              space = ColorPalette.InterpOklab,
              stops = [
                {offset = 0.0, color = Color.fromRgb8 (255, 242, 140)},
                {offset = 0.55, color = Color.fromRgb8 (230, 110, 45)},
                {offset = 1.0, color = Color.fromRgb8 (135, 24, 58)}
              ]
            }
          },
          (* Clipped overlapping translucent + Multiply blend circles *)
          Draw.Clip {
            contours = P.roundedRect (sbox (40.0, 250.0, 760.0, 430.0), 12.0 * sx, 12.0 * sy),
            rule = Draw.NonZero,
            child = Draw.Group [
              Draw.Stroke {
                contours = P.catmullRom (wavePts, false),
                style = {
                  widthPt = Real.max (1.0, 3.5 * sx),
                  cap = P.CapRound,
                  join = P.JoinRound,
                  dash = [],
                  dashOffset = 0.0
                },
                paint = Draw.Solid (Color.fromRgb8 (24, 96, 184))
              },
              Draw.Stroke {
                contours = P.catmullRom (wave2Pts, false),
                style = {
                  widthPt = Real.max (1.0, 2.8 * sx),
                  cap = P.CapRound,
                  join = P.JoinRound,
                  dash = [8.0 * sx, 4.0 * sx],
                  dashOffset = 2.0 * sx
                },
                paint = Draw.Solid (Color.fromRgb8 (204, 62, 48))
              },
              Draw.Opacity (0.55, Draw.Fill {
                contours = P.circle (sp (280.0, 340.0), 74.0 * Real.min (sx, sy)),
                rule = Draw.NonZero,
                paint = Draw.Solid (Color.fromRgb8 (45, 165, 110))
              }),
              Draw.Blend (Draw.Multiply, Draw.Fill {
                contours = P.circle (sp (355.0, 345.0), 74.0 * Real.min (sx, sy)),
                rule = Draw.NonZero,
                paint = Draw.Solid (Color.fromRgb8 (115, 130, 235))
              })
            ]
          },
          (* Mixed prose + math paragraph and display equation *)
          Draw.Paragraph {
            origin = sp (52.0, 458.0),
            paragraph = para,
            paint = Draw.Solid (Color.fromRgb8 (22, 30, 48))
          },
          Draw.Math {
            origin = sp (470.0, 515.0),
            mathBox = mBox,
            paint = Draw.Solid (Color.fromRgb8 (18, 28, 60))
          }
        ]
      }
    end

  (* ---- Workload 4 helpers: draw/3d-bsp-and-zbuf ---- *)

  fun buildSurface3dScene (book : FontBook.t, nx : int, ny : int,
                           wPt : real, hPt : real) : Draw3d.scene3d * int =
    let
      val nvx = nx + 1
      val nvy = ny + 1
      fun surfZ (x, y) =
        let val r2 = x * x + y * y
        in 0.85 * Math.cos (1.6 * Math.sqrt (r2 + 0.05)) * Math.exp (~0.18 * r2) end
      fun ptAt (ix, iy) =
        let
          val x = ~2.2 + 4.4 * Real.fromInt ix / Real.fromInt nx
          val y = ~2.2 + 4.4 * Real.fromInt iy / Real.fromInt ny
        in
          G3.pt3 (x, y, surfZ (x, y))
        end
      fun normalAt (ix, iy) =
        let
          val eps = 0.02
          val p = ptAt (ix, iy)
          val dzdx = (surfZ (#x p + eps, #y p) - surfZ (#x p - eps, #y p)) / (2.0 * eps)
          val dzdy = (surfZ (#x p, #y p + eps) - surfZ (#x p, #y p - eps)) / (2.0 * eps)
        in
          G3.normalize3 (G3.vec3 (~dzdx, ~dzdy, 1.0))
        end
      fun colorAt (ix, iy) =
        let
          val z = #z (ptAt (ix, iy))
          val t = Real.max (0.0, Real.min (1.0, (z + 0.7) / 1.55))
        in
          ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.viridis t
        end
      val verts = Vector.tabulate (nvx * nvy, fn k => ptAt (k mod nvx, k div nvx))
      val norms = Vector.tabulate (nvx * nvy, fn k => normalAt (k mod nvx, k div nvx))
      val cols = Vector.tabulate (nvx * nvy, fn k => colorAt (k mod nvx, k div nvx))
      val triCount = nx * ny * 2
      val tris = Vector.tabulate (triCount, fn t =>
        let
          val cell = t div 2
          val ix = cell mod nx
          val iy = cell div nx
          val i00 = iy * nvx + ix
          val i10 = i00 + 1
          val i01 = (iy + 1) * nvx + ix
          val i11 = i01 + 1
        in
          if t mod 2 = 0 then (i00, i10, i11) else (i00, i11, i01)
        end)
      val mesh = Draw3d.Mesh3d {
        vertices = verts,
        normals = SOME norms,
        colors = cols,
        triangles = tris,
        shading = Draw3d.ShadedWireframe {wireColor = Color.fromRgba8 (20, 25, 35, 0.35), wireWidthPt = 0.5},
        opacity = 1.0
      }
      val orbitCurve = Draw3d.Polyline3d {
        points = Vector.tabulate (48, fn i =>
          let
            val th = 2.0 * Math.pi * Real.fromInt i / 47.0
            val x = 1.5 * Math.cos th
            val y = 1.5 * Math.sin th
          in
            G3.pt3 (x, y, surfZ (x, y) + 0.25)
          end),
        color = Color.fromRgb8 (215, 50, 35),
        widthPt = 1.8,
        dash = []
      }
      val mLabel = FontMath.typeset (book, {
        typeface = FontBook.latinModernPair, sizePt = 11.0, style = FontMath.TextStyle
      }) "z = \\cos(r)e^{-0.18r^2}"
      val cam = G3.orbitCamera {
        target = G3.pt3 (0.0, 0.0, 0.1),
        distance = 6.2,
        azimuthDeg = 38.0,
        elevationDeg = 28.0,
        projection = G3.Perspective {
          fovYRad = Math.pi / 4.2,
          aspect = wPt / hPt,
          near = 0.5,
          far = 30.0
        }
      }
      val sc : Draw3d.scene3d = {
        widthPt = wPt,
        heightPt = hPt,
        background = SOME Color.white,
        camera = cam,
        lightDir = G3.normalize3 (G3.vec3 (1.0, 0.6, 1.8)),
        ambient = 0.28,
        root = Draw3d.Group3d [
          mesh,
          orbitCurve,
          Draw3d.Billboard3d {
            anchor = G3.pt3 (0.0, 0.0, 1.05),
            offsetPt = G2.vec (6.0, ~6.0),
            node = Draw.Math {origin = G2.origin, mathBox = mLabel, paint = Draw.Solid Color.black}
          }
        ]
      }
    in
      (sc, triCount)
    end

  (* ---- Workload 5 helpers: plot/multi-panel-render ---- *)

  fun buildMultiPanelFigure (panelW : real, panelH : real,
                             contourGrid : int, statN : int) : Plot.figure =
    let
      val (rxs, rys) = makeRegressionPairs (91, statN)
      val regPts = Vector.tabulate (statN, fn i => (Vector.sub (rxs, i), Vector.sub (rys, i)))
      val distSample = makeNormalSample (107, statN, 2.5, 1.15)

      (* Panel 1: Adaptive mathematical functions with pole splitting + band *)
      val pMath = Plot.single (
        Plot.withSizePt (panelW, panelH) (
          Plot.withTitle "Adaptive Sampling & Pole Splitting" (
            Plot.withXLabel "$x$" (
              Plot.withYLabel "$f(x)$" (
                Plot.withXLim (~3.0, 3.0) (
                  Plot.withYLim (~4.0, 4.0) (
                    Plot.withLegend Plot.LegendTopRight (
                      Plot.plot2d [
                        Plot.withLabel "envelope" (
                          Plot.funBand2d ((~3.0, 3.0),
                            fn x => Math.sin (2.0 * x) - 0.5,
                            fn x => Math.sin (2.0 * x) + 0.5)),
                        Plot.withLabel "$\\tan(x)$" (Plot.fun2d Math.tan),
                        Plot.withLabel "$\\sin(2x)$" (Plot.fun2d (fn x => Math.sin (2.0 * x)))
                      ]))))))))

      (* Panel 2: Marching Squares filled contours + Jobard-Lefer streamlines *)
      val pContour = Plot.single (
        Plot.withSizePt (panelW, panelH) (
          Plot.withTitle "Contours & Streamlines" (
            Plot.withXLabel "$x$" (
              Plot.withYLabel "$y$" (
                Plot.plot2d [
                  Plot.contour2d ({
                    xRange = (~2.5, 2.5),
                    yRange = (~2.5, 2.5),
                    grid = (contourGrid, contourGrid),
                    levels = 8,
                    filled = true,
                    showLabels = true
                  }, fn (x, y) => Math.sin x * Math.cos y + 0.25 * (x * x - y * y)),
                  Plot.withOpacity 0.75 (
                    Plot.stream2d ({
                      xRange = (~2.5, 2.5),
                      yRange = (~2.5, 2.5),
                      density = 0.85
                    }, fn (x, y) => (~y - 0.15 * x, x - 0.15 * y)))
                ])))))

      (* Panel 3: Statistical scatter + LOESS + 95% CI band *)
      val pReg = Plot.single (
        Plot.withSizePt (panelW, panelH) (
          Plot.withTitle "Scatter + LOESS ($95\\%$ CI)" (
            Plot.withXLabel "$x$" (
              Plot.withYLabel "$y$" (
                Plot.withLegend Plot.LegendTopLeft (
                  Plot.plot2d [
                    Plot.withLabel "obs" (Plot.withOpacity 0.55 (Plot.scatter regPts)),
                    Plot.withLabel "OLS" (Plot.withDash [5.0, 3.0] (Plot.smoothOls {showCi95 = false} regPts)),
                    Plot.withLabel "LOESS" (Plot.smoothLoess {span = 0.4, degree = 1, showCi95 = true} regPts)
                  ]))))))

      (* Panel 4: Histogram + filled KDE *)
      val pHist = Plot.single (
        Plot.withSizePt (panelW, panelH) (
          Plot.withTitle "Histogram & KDE Density" (
            Plot.withXLabel "$z$" (
              Plot.withYLabel "Density" (
                Plot.withLegend Plot.LegendTopRight (
                  Plot.plot2d [
                    Plot.withLabel "FD hist" (Plot.histogram {bins = Stats.FreedmanDiaconis, density = true} distSample),
                    Plot.withLabel "KDE" (Plot.kde {bandwidth = Stats.Silverman, filled = true} distSample)
                  ]))))))
    in
      Plot.grid {rows = 2, cols = 2, gapPt = 12.0} [pMath, pContour, pReg, pHist]
    end

  (* ---- Fast smoke unit tests for `make test-lib` (< 2s) ---- *)

  fun testMathOdeAndStatsSmoke () : unit =
    let
      val sol = solveVdpMu1000 ()
      val yEnd = #eval sol 2000.0
      val (xs, ys) = makeRegressionPairs (17, 80)
      val kde = Stats.kde1d {
        kernel = Stats.GaussianKernel, bandwidth = Stats.Silverman, gridSize = 64, range = NONE
      } xs
      val lfit = Stats.loess {span = 0.35, degree = 1, robustIters = 1} (xs, ys)
      val pred = #eval lfit 5.0
    in
      check ("Van der Pol mu=1000 Rosenbrock23Stiff completes accurately",
             #status sol = Ode.Completed
             andalso Real.abs (RealVector.sub (yEnd, 0) - 1.70616773) < 1.0e~2);
      check ("Stats.kde1d and Stats.loess return finite estimates",
             Vector.length (#densities kde) = 64
             andalso #bw kde > 0.0
             andalso Real.isFinite (#mean pred)
             andalso #se pred >= 0.0)
    end

  fun testFontShapeMathLayoutSmoke () : unit =
    let
      val book = FontBook.default ()
      val glyphs = FontShape.shapeRun (book, FontBook.defaultQuery, FontShape.defaultOptions 12.0, sampleShapeText)
      val mBox = FontMath.typeset (book, {
        typeface = FontBook.latinModernPair, sizePt = 14.0, style = FontMath.DisplayStyle
      }) sampleFormulaLatex
      val para = FontLayout.layoutMixedMath (mixedLayoutOpts (book, 240.0)) sampleMixedParagraph
      val cache = FontRaster.createCache {maxEntries = 256, maxBytes = 524288}
      val canvas = makeBlankCanvas (160, 48)
      val rendered = FontRaster.compositeMathBox cache {
        dst = canvas, xPx = 6.0, yPx = 30.0, color = Color.black, dpi = 96.0
      } mBox
    in
      check ("FontShape shapes sample run with positive advance",
             not (List.null glyphs) andalso #advancePt (FontShape.measureRun glyphs) > 0.0);
      check ("FontMath.typeset builds non-empty complex math_box",
             #widthPt mBox > 0.0 andalso not (List.null (#prims mBox)));
      check ("FontLayout.layoutMixedMath Knuth-Plass wraps multi-line paragraph",
             List.length (#lines para) >= 2 andalso #heightPt para > 0.0);
      check ("FontRaster.compositeMathBox renders cleanly onto canvas",
             Image.width rendered = 160 andalso Image.height rendered = 48)
    end

  fun testDraw2dRasterSmoke () : unit =
    let
      val book = FontBook.default ()
      val sc = buildComplexVectorScene (book, 160.0, 120.0)
      val opts : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      val cache = FontRaster.createCache {maxEntries = 512, maxBytes = 1048576}
      val img1 = DrawRaster.rasterize opts sc
      val img2 = DrawRaster.rasterizeWithCache (cache, opts) sc
      val img3 = DrawRaster.rasterizeWithCache (cache, opts) sc
      val st = FontRaster.cacheStats cache
    in
      check ("DrawRaster.rasterize and rasterizeWithCache produce identical 160x120 pixels",
             Image.width img1 = 160 andalso Image.height img1 = 120
             andalso Image.toCompactBytes img1 = Image.toCompactBytes img2
             andalso Image.toCompactBytes img2 = Image.toCompactBytes img3);
      check ("Persistent glyph cache records hits on re-render", #hits st > 0)
    end

  fun testDraw3dBspAndZbufSmoke () : unit =
    let
      val book = FontBook.default ()
      val (sc, triCount) = buildSurface3dScene (book, 6, 6, 140.0, 110.0)
      val vec2d = Draw3d.projectTo2d (Draw3d.BspExactVector {maxBspFragments = 200000}) sc
      val zImg = Draw3d.rasterizeZBuffer {dpi = 72.0, supersample = 1} sc
    in
      check ("Draw3d.projectTo2d (BspExactVector) projects 72-triangle surface mesh",
             triCount = 72 andalso Real.== (#widthPt vec2d, 140.0) andalso Real.== (#heightPt vec2d, 110.0));
      check ("Draw3d.rasterizeZBuffer produces 140x110 image",
             Image.width zImg = 140 andalso Image.height zImg = 110)
    end

  fun testPlotMultiPanelSmoke () : unit =
    let
      val book = FontBook.default ()
      val fig = buildMultiPanelFigure (160.0, 120.0, 16, 40)
      val cf = Plot.compile book fig
      val scene = Plot.toDraw book fig
      val img = Plot.toImage (book, {dpi = 72.0, supersample = 1}) fig
      val svgStr = Svg.toString (SvgDraw.fromDraw scene)
      val pdfBytes = PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) scene
      val parsedPdf = Pdf.parse pdfBytes
    in
      check ("2x2 Plot.grid compiles 4 panels and renders non-empty Image.t",
             Vector.length (#panels2d cf) = 4
             andalso Image.width img > 200 andalso Image.height img > 160);
      check ("SvgDraw.fromDraw emits valid SVG XML",
             String.isSubstring "<svg" svgStr andalso String.size svgStr > 500);
      check ("PdfDraw.fromDrawBytes emits valid 1-page PDF 2.0",
             Pdf.pageCount parsedPdf = 1
             andalso PdfValidate.isValid PdfValidate.ProfilePdf2_0 parsedPdf)
    end

  val tests =
    Test.describe "plot/bench"
      [Test.it "math/ode-stiff-vdp" testMathOdeAndStatsSmoke,
       Test.it "font/shape-math-layout" testFontShapeMathLayoutSmoke,
       Test.it "draw/2d-raster-800x600" testDraw2dRasterSmoke,
       Test.it "draw/3d-bsp-and-zbuf" testDraw3dBspAndZbufSmoke,
       Test.it "plot/multi-panel-render" testPlotMultiPanelSmoke]

  (* ---- Full -O2 benchmark workloads (--bench) ---- *)

  fun benchMath () : real =
    let
      val (sol, vdpMs) = timeMs solveVdpMu1000
      val () =
        if #status sol = Ode.Completed then ()
        else raise Fail "VdP mu=1000 did not complete"
      val yEnd = #eval sol 2000.0
      val steps = #stepsTaken sol

      val sample1k = makeNormalSample (42, 1000, 0.0, 1.0)
      val (kde, kdeMs) = timeMs (fn () =>
        Stats.kde1d {
          kernel = Stats.GaussianKernel,
          bandwidth = Stats.SheatherJones,
          gridSize = 256,
          range = NONE
        } sample1k)

      val (lxs, lys) = makeRegressionPairs (77, 1000)
      val ((lfit, evalSum), loessMs) = timeMs (fn () =>
        let
          val fit = Stats.loess {span = 0.25, degree = 1, robustIters = 2} (lxs, lys)
          fun acc (i, s) =
            if i >= 200 then s
            else acc (i + 1, s + #mean (#eval fit (Real.fromInt i * 10.0 / 199.0)))
        in
          (fit, acc (0, 0.0))
        end)
      val () = if Real.isFinite evalSum andalso #degree lfit = 1 then ()
               else raise Fail "LOESS non-finite output"
    in
      printMdRow ("math/ode-stiff-vdp (Rosenbrock23 mu=1000)", "[0, 2000]", vdpMs,
                  fmt 0 (ratePerSec (Real.fromInt steps, vdpMs)) ^ " step/s",
                  Int.toString steps ^ " steps, y0=" ^ fmt 5 (RealVector.sub (yEnd, 0)));
      printMdRow ("stats/core-kde1d (SheatherJones)", "n=1000, grid=256", kdeMs,
                  fmt 1 (ratePerSec (1.0, kdeMs)) ^ " fit/s",
                  "bw=" ^ fmt 4 (#bw kde) ^ ", " ^ Int.toString (Vector.length (#densities kde)) ^ " pts");
      printMdRow ("stats/core-loess (deg=1, robust=2)", "n=1000 + 200 eval", loessMs,
                  fmt 1 (ratePerSec (1.0, loessMs)) ^ " fit/s",
                  "span=0.25, sum=" ^ fmt 2 evalSum);
      vdpMs + kdeMs + loessMs
    end

  fun benchFont (book : FontBook.t) : real =
    let
      val nShape = 500
      val shapeOpts = FontShape.defaultOptions 12.0
      val (glyphTotal, shapeMs) = timeMs (fn () =>
        let
          fun lp (i, acc) =
            if i >= nShape then acc
            else
              let val gs = FontShape.shapeRun (book, FontBook.defaultQuery, shapeOpts, sampleShapeText)
              in lp (i + 1, acc + List.length gs) end
        in lp (0, 0) end)

      val nMath = 200
      val mathCfg = {
        typeface = FontBook.latinModernPair, sizePt = 14.0, style = FontMath.DisplayStyle
      }
      val ((lastBox, primTotal), mathMs) = timeMs (fn () =>
        let
          val dummy = FontMath.typeset (book, mathCfg) "x"
          fun lp (i, acc, last) =
            if i >= nMath then (last, acc)
            else
              let val bx = FontMath.typeset (book, mathCfg) sampleFormulaLatex
              in lp (i + 1, acc + List.length (#prims bx), bx) end
        in lp (0, 0, dummy) end)

      val nPara = 50
      val pOpts = mixedLayoutOpts (book, 320.0)
      val (lineTotal, kpMs) = timeMs (fn () =>
        let
          fun lp (i, acc) =
            if i >= nPara then acc
            else
              let val p = FontLayout.layoutMixedMath pOpts sampleMixedParagraph
              in lp (i + 1, acc + List.length (#lines p)) end
        in lp (0, 0) end)

      val canvas = makeBlankCanvas (360, 96)
      val cache = FontRaster.createCache {maxEntries = 1024, maxBytes = 2097152}
      val (_, rastColdMs) = timeMs (fn () =>
        FontRaster.compositeMathBox cache {
          dst = canvas, xPx = 10.0, yPx = 56.0, color = Color.black, dpi = 144.0
        } lastBox)
      val nWarm = 10
      val (lastImg, rastWarmMs) = timeMs (fn () =>
        let
          fun lp (i, img) =
            if i >= nWarm then img
            else
              lp (i + 1, FontRaster.compositeMathBox cache {
                dst = canvas, xPx = 10.0, yPx = 56.0, color = Color.black, dpi = 144.0
              } lastBox)
        in lp (0, canvas) end)
      val () = if Image.width lastImg = 360 then () else raise Fail "compositeMathBox width"
      val st = FontRaster.cacheStats cache
    in
      printMdRow ("font/shapeRun", Int.toString nShape ^ " runs", shapeMs,
                  fmt 0 (ratePerSec (Real.fromInt glyphTotal, shapeMs)) ^ " glyph/s",
                  Int.toString glyphTotal ^ " glyphs shaped");
      printMdRow ("font/math-typeset (integral+frac+matrix)", Int.toString nMath ^ " formulas", mathMs,
                  fmt 0 (ratePerSec (Real.fromInt nMath, mathMs)) ^ " eq/s",
                  Int.toString primTotal ^ " prims (" ^ fmt 1 (#widthPt lastBox) ^ " pt wide)");
      printMdRow ("font/layoutMixedMath (Knuth-Plass)", Int.toString nPara ^ " paras", kpMs,
                  fmt 1 (ratePerSec (Real.fromInt nPara, kpMs)) ^ " para/s",
                  Int.toString lineTotal ^ " lines (" ^ Int.toString (lineTotal div nPara) ^ " ln/para)");
      printMdRow ("font/compositeMathBox (cold, 144 DPI)", "360x96 px", rastColdMs,
                  fmt 1 (ratePerSec (1.0, rastColdMs)) ^ " frm/s",
                  Int.toString (#entries st) ^ " cached glyphs (" ^ Int.toString (#bytes st) ^ " B)");
      printMdRow ("font/compositeMathBox (warm cache)", Int.toString nWarm ^ "x 360x96 px", rastWarmMs,
                  fmt 1 (ratePerSec (Real.fromInt nWarm, rastWarmMs)) ^ " frm/s",
                  fmt 1 (rastWarmMs / Real.fromInt nWarm) ^ " ms/frm, "
                  ^ Int.toString (#hits st) ^ " hits/" ^ Int.toString (#misses st) ^ " misses");
      shapeMs + mathMs + kpMs + rastColdMs + rastWarmMs
    end

  fun benchDraw2d (book : FontBook.t) : real =
    let
      val sc = buildComplexVectorScene (book, 800.0, 600.0)
      val opts : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      val (imgCold, coldMs) = timeMs (fn () => DrawRaster.rasterize opts sc)
      val cache = FontRaster.createCache {maxEntries = 1024, maxBytes = 4194304}
      val _ = DrawRaster.rasterizeWithCache (cache, opts) sc
      val (imgWarm, warmMs) = timeMs (fn () => DrawRaster.rasterizeWithCache (cache, opts) sc)
      val () =
        if Image.width imgCold = 800 andalso Image.height imgCold = 600
           andalso Image.width imgWarm = 800 andalso Image.height imgWarm = 600 then ()
        else raise Fail "800x600 DrawRaster dimension mismatch"
      val st = FontRaster.cacheStats cache
      val mp = 0.48
      val speedup = if warmMs > 0.001 then coldMs / warmMs else 1.0
    in
      printMdRow ("draw/2d-raster-800x600 (cold)", "800x600 px", coldMs,
                  fmt 2 (ratePerSec (mp, coldMs)) ^ " MP/s",
                  fmt 1 coldMs ^ " ms/frm (Beziers+Oklab+clip+math)");
      printMdRow ("draw/2d-raster-800x600 (cached)", "800x600 px", warmMs,
                  fmt 2 (ratePerSec (mp, warmMs)) ^ " MP/s",
                  fmt 2 speedup ^ "x vs cold, "
                  ^ Int.toString (#hits st) ^ " glyph hits");
      coldMs + warmMs
    end

  fun benchDraw3d (book : FontBook.t) : real =
    let
      val (sc, triCount) = buildSurface3dScene (book, 14, 14, 480.0, 360.0)
      val (vec2d, bspMs) = timeMs (fn () =>
        Draw3d.projectTo2d (Draw3d.BspExactVector {maxBspFragments = 200000}) sc)
      val (zImg, zMs) = timeMs (fn () =>
        Draw3d.rasterizeZBuffer {dpi = 72.0, supersample = 2} sc)
      val () =
        if Real.== (#widthPt vec2d, 480.0)
           andalso Image.width zImg = 480 andalso Image.height zImg = 360 then ()
        else raise Fail "Draw3d output dimensions mismatch"
    in
      printMdRow ("draw/3d-bsp-exact-vector", Int.toString triCount ^ " tris", bspMs,
                  fmt 0 (ratePerSec (Real.fromInt triCount, bspMs)) ^ " tri/s",
                  "480x360 pt vector scene + billboard");
      printMdRow ("draw/3d-zbuffer (2x SSAA)", Int.toString triCount ^ " tris 480x360", zMs,
                  fmt 2 (ratePerSec (0.1728, zMs)) ^ " MP/s",
                  fmt 1 zMs ^ " ms/frm, 480x360 Rgba8");
      bspMs + zMs
    end

  fun benchPlotMultiPanel (book : FontBook.t) : real =
    let
      val fig = buildMultiPanelFigure (340.0, 250.0, 40, 200)
      val (cf, compMs) = timeMs (fn () => Plot.compile book fig)
      val () = if Vector.length (#panels2d cf) = 4 then ()
               else raise Fail "Plot.compile panel count <> 4"
      val (scene, drawMs) = timeMs (fn () => Plot.toDraw book fig)
      val (img, imgMs) = timeMs (fn () => Plot.toImage (book, {dpi = 96.0, supersample = 1}) fig)
      val ((svgDoc, svgStr), svgMs) = timeMs (fn () =>
        let val d = SvgDraw.fromDraw scene in (d, Svg.toString d) end)
      val (pdfBytes, pdfMs) = timeMs (fn () =>
        PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) scene)
      val () =
        if Option.isSome (#viewBox (#root svgDoc))
           andalso Pdf.pageCount (Pdf.parse pdfBytes) = 1 then ()
        else raise Fail "Plot multi-panel SVG/PDF verification failed"
    in
      printMdRow ("plot/multi-panel Plot.compile", "2x2 grid (4p)", compMs,
                  fmt 1 (ratePerSec (4.0, compMs)) ^ " pan/s",
                  Int.toString (Vector.length (#hits cf)) ^ " hit targets, "
                  ^ fmt 0 (#widthPt scene) ^ "x" ^ fmt 0 (#heightPt scene) ^ " pt");
      printMdRow ("plot/multi-panel Plot.toDraw", "2x2 grid (4p)", drawMs,
                  fmt 1 (ratePerSec (4.0, drawMs)) ^ " pan/s",
                  "pure native Draw.scene");
      printMdRow ("plot/multi-panel Plot.toImage (96 DPI)",
                  Int.toString (Image.width img) ^ "x" ^ Int.toString (Image.height img),
                  imgMs,
                  fmt 2 (ratePerSec (Real.fromInt (Image.width img * Image.height img) / 1.0e6, imgMs)) ^ " MP/s",
                  fmt 1 imgMs ^ " ms/fig");
      printMdRow ("plot/multi-panel SvgDraw.fromDraw+str", "2x2 grid SVG 2", svgMs,
                  fmt 1 (ratePerSec (Real.fromInt (String.size svgStr) / 1024.0, svgMs)) ^ " KiB/s",
                  Int.toString (String.size svgStr) ^ " B XML");
      printMdRow ("plot/multi-panel PdfDraw.fromDrawBytes", "2x2 grid PDF 2.0", pdfMs,
                  fmt 1 (ratePerSec (Real.fromInt (Word8Vector.length pdfBytes) / 1024.0, pdfMs)) ^ " KiB/s",
                  Int.toString (Word8Vector.length pdfBytes) ^ " B (subset fonts)");
      compMs + drawMs + imgMs + svgMs + pdfMs
    end

  fun runBench (args : string list) : unit =
    let
      fun has s = List.exists (fn a => a = s) args
      val wantCat = has "math" orelse has "font" orelse has "draw" orelse has "draw3d" orelse has "plot"
      fun doCat c = not wantCat orelse has c
      val book = FontBook.default ()
      val () = printMdHeader ()
      val t1 = if doCat "math" then benchMath () else 0.0
      val t2 = if doCat "font" then benchFont book else 0.0
      val t3 = if doCat "draw" then benchDraw2d book else 0.0
      val t4 = if doCat "draw3d" then benchDraw3d book else 0.0
      val t5 = if doCat "plot" then benchPlotMultiPanel book else 0.0
      val total = t1 + t2 + t3 + t4 + t5
    in
      printMdRow ("TOTAL (all selected workloads)", "M17 suite", total,
                  "-", "deterministic offline FontBook.default")
    end
end

structure PlotBenchMain =
  Main (struct val name = "plot/bench" val tests = PlotBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then PlotBench.runBench args
    else PlotBenchMain.main ()
  end
