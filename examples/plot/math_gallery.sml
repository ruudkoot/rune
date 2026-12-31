(* Standalone Rune-only example: Mathematical publication gallery combining
   lib/math/float (Complex, Special, Spline, Ode.Rosenbrock23Stiff) and pure-native
   lib/plot (PlotTheme.publication with FontBook.latinModernPair, VizScale,
   Plot.grid):
     - Panel 0: Adaptive 1D pole splitting (tan x, 1/x) + Special.besselJ0 +
                cubic Spline overlay and scatter knots
     - Panel 1: Filled contours with inline labels + Jobard-Lefer streamlines
                + stiff Van der Pol ODE phase portrait (Ode.Rosenbrock23Stiff)
     - Panel 2: Perceptual Oklch complex domain coloring of (z^2 - 1)/(z + 2i)
     - Panel 3: 3D sombrero surface sin(r)/r with wireframe and floor contours
   Verifies Plot.compile + Plot.hitTestFigure (exact 2D data coordinates and
   3D surface picking), pure-native Plot.toImage -> Png.encode & Tiff.encode,
   and Alternative A1 bridges Plot.toDraw -> SvgDraw.fromDraw (SvgValidate 0
   diagnostics) and PdfDraw.fromDrawBytes (%PDF-2.0, PdfValidate 0 diags). *)
structure PlotMathGalleryExample =
struct
  structure G2 = Geom2d

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("math_gallery failed: " ^ msg)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun hasAsciiPrefix (v : Word8Vector.vector, s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else Word8.toInt (Word8Vector.sub (v, i)) = Char.ord (String.sub (s, i))
             andalso lp (i + 1)
    in
      Word8Vector.length v >= n andalso lp 0
    end

  fun readAllBytes (path : string) : Word8Vector.vector option =
    let
      val ins = BinIO.openIn path
      fun lp acc =
        let val chunk = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length chunk = 0 then Word8Vector.concat (List.rev acc)
          else lp (chunk :: acc)
        end
      val bytes = lp [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      SOME bytes
    end
    handle IO.Io _ => NONE

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  (* Load Latin Modern Roman + Math when available on host; fall back seamlessly. *)
  fun loadPublicationBook () : FontBook.t * bool =
    let
      val paths = [
        "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf",
        "/usr/share/texmf/fonts/opentype/public/lm-math/latinmodern-math.otf"
      ]
      fun addIf (p, b) =
        case readAllBytes p of
          NONE => b
        | SOME bytes =>
            (FontBook.addFontBytes (b, bytes)
             handle OpenType.OpenTypeError _ => b)
      val book = List.foldl addIf (FontBook.default ()) paths
      val hasLm =
        List.exists (fn fi => #family fi = "Latin Modern Math") (FontBook.faces book)
    in
      (book, hasLm)
    end

  fun memberInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  (* Ensure exported SVG 2 has unique element IDs across split 3D/multi-part tags. *)
  fun uniqueSvgTagIds (sc : Draw.scene) : Draw.scene =
    let
      val seen : int list ref = ref []
      val nextFrag = ref 100000
      fun freshId (orig : int) : int =
        if not (memberInt (orig, !seen)) then
          (seen := orig :: !seen; orig)
        else
          let val k = !nextFrag in nextFrag := k + 1; k end
      fun walk (n : Draw.node) : Draw.node =
        case n of
          Draw.Tagged {id, role, child} =>
            Draw.Tagged {id = freshId id, role = role, child = walk child}
        | Draw.Group ns => Draw.Group (List.map walk ns)
        | Draw.Transform (m, c) => Draw.Transform (m, walk c)
        | Draw.Clip {contours, rule, child} =>
            Draw.Clip {contours = contours, rule = rule, child = walk child}
        | Draw.Mask {mode, mask, child} =>
            Draw.Mask {mode = mode, mask = walk mask, child = walk child}
        | Draw.Opacity (a, c) => Draw.Opacity (a, walk c)
        | Draw.Blend (bm, c) => Draw.Blend (bm, walk c)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            Draw.DropShadow {
              dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
              color = color, child = walk child
            }
        | leaf => leaf
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = walk (#root sc)
      }
    end

  fun runExample (outOpt : string option) : unit =
    let
      val (book, hasLm) = loadPublicationBook ()
      val theme = PlotTheme.publication
      val () = need (#mathFamily (#typeface (#base theme)) = "Latin Modern Math",
                     "PlotTheme.publication does not use FontBook.latinModernPair")

      (* Exercise VizScale transforms & Talbot-Lin-Hanrahan tick placement. *)
      val sym = VizScale.Symlog {linThresh = 1.0}
      val () = need (approx (1.0e~10, VizScale.inverse sym (VizScale.forward sym ~12.5), ~12.5),
                     "VizScale.Symlog round-trip failed")
      val logTicks = VizScale.ticks {
        scale = VizScale.Log10, minVal = 0.01, maxVal = 1000.0,
        targetCount = 6, availablePt = 240.0, labelSizePt = 8.5
      }
      val () = need (List.length logTicks >= 4, "VizScale.Log10 produced too few ticks")

      (* ---- Panel 0: Adaptive 1D pole splitting (tan x, 1/x) + Special.besselJ0 + cubic Spline ---- *)
      val knotXs = RealVector.fromList [~3.5, ~2.5, ~1.5, ~0.5, 0.5, 1.5, 2.5, 3.5]
      val knotYs = RealVector.map Special.besselJ0 knotXs
      val splineJ0 = Spline.fit Spline.NotAKnotCubic (knotXs, knotYs)
      val knotPts = Vector.tabulate (RealVector.length knotXs, fn i =>
        (RealVector.sub (knotXs, i), RealVector.sub (knotYs, i)))
      val () = need (approx (1.0e~12, Spline.eval (splineJ0, 0.5), Special.besselJ0 0.5),
                     "NotAKnotCubic spline did not interpolate knot x = 0.5")

      val panel0 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (240.0, 180.0) (
              Plot.withTitle "Poles $\\tan x$, $1/x$ & Spline $J_0(x)$" (
                Plot.withXLabel "$x$" (
                  Plot.withYLabel "$y$" (
                    Plot.withXLim (~4.0, 4.0) (
                      Plot.withYLim (~4.0, 4.0) (
                        Plot.withLegend Plot.LegendTopRight (
                          Plot.plot2d [
                            Plot.withLabel "$\\tan x$" (
                              Plot.withColor (Vector.sub (ColorPalette.okabeIto, 4)) (
                                Plot.fun2dRange ((~4.0, 4.0), fn x => Math.sin x / Math.cos x))),
                            Plot.withLabel "$1/x$" (
                              Plot.withColor (Vector.sub (ColorPalette.okabeIto, 5)) (
                                Plot.withDash [4.0, 2.5] (
                                  Plot.fun2dRange ((~4.0, 4.0), fn x => 1.0 / x)))),
                            Plot.withLabel "Spline $J_0$" (
                              Plot.withColor (Vector.sub (ColorPalette.okabeIto, 2)) (
                                Plot.fun2dRange ((~3.5, 3.5), fn x => Spline.eval (splineJ0, x)))),
                            Plot.withLabel "knots" (
                              Plot.withColor (Vector.sub (ColorPalette.okabeIto, 0)) (
                                Plot.withMarker (Plot.MarkerCircle, 3.5) (
                                  Plot.scatter knotPts)))
                          ])))))))))

      (* ---- Panel 1: Contours + Jobard-Lefer Streamlines + Stiff Van der Pol ODE Phase Portrait ---- *)
      val muVdp = 1.8
      fun vdpField (x : real, y : real) : real * real =
        (y, muVdp * (1.0 - x * x) * y - x)

      val stiffOpts : Ode.options = {
        method = Ode.Rosenbrock23Stiff,
        rtol = 1.0e~4,
        atol = 1.0e~6,
        minStep = 1.0e~9,
        maxStep = SOME 0.25,
        initialStep = SOME 0.05,
        maxSteps = 4000
      }
      val vdpCheck = Ode.solveIvp stiffOpts {
        rhs = fn (_, st) =>
          let val (dx, dy) = vdpField (RealVector.sub (st, 0), RealVector.sub (st, 1))
          in RealVector.fromList [dx, dy] end,
        t0 = 0.0,
        t1 = 8.0,
        y0 = RealVector.fromList [0.5, 0.0]
      }
      val () = need (#status vdpCheck = Ode.Completed andalso #stepsTaken vdpCheck > 10,
                     "Rosenbrock23Stiff Van der Pol ODE solve did not complete")

      val panel1 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (240.0, 180.0) (
              Plot.withTitle "Van der Pol ($\\mu = 1.8$) & Contours" (
                Plot.withXLabel "$x$" (
                  Plot.withYLabel "$\\dot{x}$" (
                    Plot.withXLim (~2.8, 2.8) (
                      Plot.withYLim (~3.6, 3.6) (
                        Plot.plot2d [
                          Plot.contour2d ({
                            xRange = (~2.8, 2.8), yRange = (~3.6, 3.6),
                            grid = (22, 22), levels = 6, filled = true, showLabels = true
                          }, fn (x, y) => 0.5 * (x * x + y * y)),
                          Plot.withColor (Color.fromRgba8 (30, 41, 59, 0.45)) (
                            Plot.stream2d ({
                              xRange = (~2.8, 2.8), yRange = (~3.6, 3.6), density = 0.75
                            }, vdpField)),
                          Plot.withLabel "limit cycle" (
                            Plot.withColor (Vector.sub (ColorPalette.okabeIto, 5)) (
                              Plot.withLineWidth 1.6 (
                                Plot.odePhase2d ({
                                  xRange = (~2.8, 2.8), yRange = (~3.6, 3.6),
                                  initials = [(0.35, 0.0), (2.4, 2.0), (~2.2, ~1.8)],
                                  tSpan = (0.0, 9.0),
                                  odeOptions = stiffOpts
                                }, vdpField))))
                        ]))))))))

      (* ---- Panel 2: Perceptual Oklch Complex Domain Coloring of (z^2 - 1)/(z + 2i) ---- *)
      fun rationalMap (z : Complex.t) : Complex.t =
        let
          val num = Complex.sub (Complex.mul (z, z), Complex.one)
          val den = Complex.add (z, Complex.rect (0.0, 2.0))
        in
          Complex.divide (num, den)
        end
      val () = need (Complex.abs (rationalMap Complex.one) < 1.0e~12,
                     "rationalMap zero at z = 1 failed")

      val panel2 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withSizePt (240.0, 180.0) (
              Plot.withTitle "Domain Coloring $f(z) = \\frac{z^2 - 1}{z + 2i}$" (
                Plot.withXLabel "$\\mathrm{Re}(z)$" (
                  Plot.withYLabel "$\\mathrm{Im}(z)$" (
                    Plot.withAspectEqual true (
                      Plot.plot2d [
                        Plot.complexDomain ({
                          reRange = (~2.6, 2.6), imRange = (~3.0, 2.2),
                          grid = (40, 40), phaseContours = true, modContours = true
                        }, rationalMap)
                      ])))))))

      (* ---- Panel 3: 3D Sombrero Surface sin(r)/r with Floor Contour Projection ---- *)
      fun sombrero (x : real, y : real) : real =
        let val r = Math.sqrt (x * x + y * y)
        in if r < 1.0e~6 then 1.0 else Math.sin r / r end

      val panel3 =
        Plot.single3d (
          Plot.withTheme3d theme (
            Plot.withSizePt3d (240.0, 180.0) (
              Plot.withTitle3d "Surface $z = \\frac{\\sin r}{r}$" (
                Plot.withAxisLabels3d ("$x$", "$y$", "$z$") (
                  Plot.withCamera3d {azimuthDeg = 38.0, elevationDeg = 30.0, distance = 4.2} (
                    Plot.withHsr3d (Draw3d.BspExactVector {maxBspFragments = 40000}) (
                      Plot.plot3d [
                        Plot.withLabel3d "sombrero" (
                          Plot.withColormap3d ColorPalette.viridis (
                            Plot.surface3d ({
                              xRange = (~5.5, 5.5), yRange = (~5.5, 5.5),
                              grid = (12, 12), wireframe = true, floorContours = true
                            }, sombrero)))
                      ])))))))

      (* Compose 2x2 mathematical gallery figure. *)
      val galleryFig = Plot.grid {rows = 2, cols = 2, gapPt = 12.0} [panel0, panel1, panel2, panel3]

      (* 1. Compile and verify Plot.hitTestFigure + inverse screenToData. *)
      val cf = Plot.compile book galleryFig
      val () = need (Vector.length (#panels2d cf) = 3 andalso Vector.length (#panels3d cf) = 1,
                     "expected 3 2D panels and 1 3D panel in compiled gallery")

      val pv0 = Vector.sub (#panels2d cf, 0)
      val targetKnot = Vector.sub (knotPts, 4) (* (0.5, J0(0.5)) *)
      val knotScreen = #dataToScreen pv0 targetKnot
      val knotInv = #screenToData pv0 knotScreen
      val () = need (
        case knotInv of
          SOME (rx, ry) => approx (1.0e~8, rx, #1 targetKnot)
                           andalso approx (1.0e~8, ry, #2 targetKnot)
        | NONE => false,
        "panel 0 screenToData o dataToScreen round-trip failed")

      val hits2d = Plot.hitTestFigure (cf, knotScreen, 3.0)
      val hitKnotOk = List.exists (fn
        Plot.HitPoint2d {panelId = 0, series = "knots", index = 4, x, y} =>
          approx (1.0e~8, x, #1 targetKnot) andalso approx (1.0e~8, y, #2 targetKnot)
      | _ => false) hits2d
      val () = need (hitKnotOk, "hitTestFigure failed to identify knot HitPoint2d on panel 0")

      val pv3 = Vector.sub (#panels3d cf, 0)
      val r3 = #screenRectPt pv3
      val mid3 = G2.pt (0.5 * (#minX r3 + #maxX r3), 0.5 * (#minY r3 + #maxY r3))
      val hits3d = Plot.hitTestFigure (cf, mid3, 4.0)
      val hitSurfOk = List.exists (fn
        Plot.HitSurface3d {series = "sombrero", ...} => true
      | _ => false) hits3d
      val () = need (hitSurfOk, "hitTestFigure failed to pick 3D sombrero surface")

      (* 2. Pure-native raster output: Plot.toImage -> Png.encode & Tiff.encode. *)
      val rasterImg = Plot.toImage (book, {dpi = 72.0, supersample = 1}) galleryFig
      val imgW = Image.width rasterImg
      val imgH = Image.height rasterImg
      val () = need (imgW > 400 andalso imgH > 300, "gallery raster dimensions too small")
      val pngBytes = Png.encode rasterImg
      val pngHdr = Png.inspectHeader pngBytes
      val () = need (#width pngHdr = imgW andalso #height pngHdr = imgH, "PNG header mismatch")
      val tiffBytes = Tiff.encode rasterImg
      val tiffHdrs = Tiff.inspectHeaders tiffBytes
      val () = need (Vector.length tiffHdrs = 1
                     andalso #width (Vector.sub (tiffHdrs, 0)) = imgW
                     andalso #height (Vector.sub (tiffHdrs, 0)) = imgH,
                     "TIFF header mismatch")

      (* 3. Alternative A1 bridges: Plot.toDraw -> SvgDraw.fromDraw & PdfDraw.fromDrawBytes. *)
      val drawScene = Plot.toDraw book galleryFig
      val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds drawScene)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "math_gallery SVG 2 validation failed")
      val svgText = Svg.toString svgDoc

      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Rune Mathematical Plot Gallery",
        author = SOME "Rune Plot Example",
        embedOutlineFallback = false
      }
      val pdfBytes = PdfDraw.fromDrawBytes (book, pdfOpts) drawScene
      val () = need (hasAsciiPrefix (pdfBytes, "%PDF-2.0"), "missing %PDF-2.0 header")
      val pdfDoc = Pdf.parse pdfBytes
      val pdfDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 pdfDoc
      val () = need (Pdf.version pdfDoc = Pdf.Pdf2_0 andalso Pdf.pageCount pdfDoc = 1
                     andalso List.null pdfDiags,
                     "math_gallery PDF 2.0 validation failed")

      (* Write outputs to --out DIR (or a temporary directory cleaned up on exit). *)
      val (pngSz, tiffSz, svgSz, pdfSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pPng = OS.Path.concat (dir, "math_gallery.png")
            val pTiff = OS.Path.concat (dir, "math_gallery.tif")
            val pSvg = OS.Path.concat (dir, "math_gallery.svg")
            val pPdf = OS.Path.concat (dir, "math_gallery.pdf")
            val () = writeBytes (pPng, pngBytes)
            val () = writeBytes (pTiff, tiffBytes)
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPdf, pdfBytes)
            val s1 = Position.toInt (OS.FileSys.fileSize pPng)
            val s2 = Position.toInt (OS.FileSys.fileSize pTiff)
            val s3 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s4 = Position.toInt (OS.FileSys.fileSize pPdf)
            val () = need (s1 = Word8Vector.length pngBytes
                           andalso s2 = Word8Vector.length tiffBytes
                           andalso s3 = String.size svgText
                           andalso s4 = Word8Vector.length pdfBytes,
                           "output artifact size mismatch")
          in (s1, s2, s3, s4) end)
    in
      print "Mathematical Plotting Gallery Example\n";
      print ("  theme: " ^ #name (#base theme) ^
             " latinModernLoaded=" ^ Bool.toString hasLm ^
             " logTicks=" ^ Int.toString (List.length logTicks) ^
             " vdpStiffSteps=" ^ Int.toString (#stepsTaken vdpCheck) ^ "\n");
      print ("  compiled: panels2d=" ^ Int.toString (Vector.length (#panels2d cf)) ^
             " panels3d=" ^ Int.toString (Vector.length (#panels3d cf)) ^
             " scene=" ^ fmt2 (#widthPt drawScene) ^ "x" ^ fmt2 (#heightPt drawScene) ^ "pt" ^
             " hitKnot2d=" ^ Bool.toString hitKnotOk ^
             " hitSurface3d=" ^ Bool.toString hitSurfOk ^ "\n");
      print ("  native-raster: " ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^
             " pngBytes=" ^ Int.toString pngSz ^
             " tiffBytes=" ^ Int.toString tiffSz ^ "\n");
      print ("  a1-vector: svg2Bytes=" ^ Int.toString svgSz ^ "(diags=0)" ^
             " pdf2Bytes=" ^ Int.toString pdfSz ^ "(diags=0)\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (math_gallery.png, math_gallery.tif, math_gallery.svg, math_gallery.pdf)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: math_gallery [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = PlotMathGalleryExample.main ()
