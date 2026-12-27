(* libraries: test/unit color geom2d image font draw viz plot *)
(* Unit tests for adaptive 2D mathematical function sampling, pole/asymptote/
   jump discontinuity splitting (1/x, tan x, sin(1/x), floor x), parametric,
   polar, implicit, inequality layers, LaTeX mixed-math typography, and
   pure native Draw.scene / Image.t rendering across themes. *)
structure PlotSamplersMathTests =
struct
  val check = Expect.that
  structure G2 = Geom2d

  (* Extract all stroke contours inside Tagged {role = "curve2d"} nodes. *)
  fun collectCurveContours (n : Draw.node) : G2.segment list list =
    case n of
      Draw.Tagged {role = "curve2d", child, ...} =>
        let
          fun gather (Draw.Stroke {contours, ...}) = contours
            | gather (Draw.Group ns) = List.concat (List.map gather ns)
            | gather (Draw.Opacity (_, c)) = gather c
            | gather (Draw.Clip {child = c, ...}) = gather c
            | gather (Draw.Transform (_, c)) = gather c
            | gather _ = []
        in gather child end
    | Draw.Tagged {child, ...} => collectCurveContours child
    | Draw.Group ns => List.concat (List.map collectCurveContours ns)
    | Draw.Transform (_, c) => collectCurveContours c
    | Draw.Clip {child, ...} => collectCurveContours child
    | Draw.Mask {child, ...} => collectCurveContours child
    | Draw.Opacity (_, c) => collectCurveContours c
    | Draw.Blend (_, c) => collectCurveContours c
    | Draw.DropShadow {child, ...} => collectCurveContours child
    | _ => []

  fun hasVerticalWall (plotH : real, contours : G2.segment list list) : bool =
    List.exists (fn segs =>
      List.exists (fn
        G2.SegLine (a, b) =>
          let
            val dx = Real.abs (#x b - #x a)
            val dy = Real.abs (#y b - #y a)
          in
            dy > 0.65 * plotH andalso dx < 8.0
          end
      | _ => false) segs) contours

  fun countNonBgPixels (img : Image.t, bg : Color.t) : int =
    let
      val w = Image.width img
      val h = Image.height img
      val bg8 = Color.toSrgb8 bg
      val cnt = ref 0
      fun loopY y =
        if y >= h then ()
        else
          let
            fun loopX x =
              if x >= w then ()
              else
                let val (r, g, b, _) = Image.getRgba8 (img, x, y)
                in
                  if r <> #r bg8 orelse g <> #g bg8 orelse b <> #b bg8 then
                    cnt := !cnt + 1
                  else ();
                  loopX (x + 1)
                end
          in loopX 0; loopY (y + 1) end
    in
      loopY 0;
      !cnt
    end

  fun testPoleAndDiscontinuitySplitting () =
    let
      val book = FontBook.default ()

      (* 1/x on [-2, 2], yLim [-5, 5] *)
      val cfRecip = Plot.compile book (Plot.single (
        Plot.withXLim (~2.0, 2.0) (
          Plot.withYLim (~5.0, 5.0) (
            Plot.plot2d [Plot.fun2d (fn x => 1.0 / x)]))))
      val pvRecip = Vector.sub (#panels2d cfRecip, 0)
      val hRecip = #maxY (#screenRectPt pvRecip) - #minY (#screenRectPt pvRecip)
      val cRecip = collectCurveContours (#root (#scene cfRecip))

      (* tan(x) on [-3, 3], yLim [-5, 5] -- has two poles at +/- pi/2 *)
      val cfTan = Plot.compile book (Plot.single (
        Plot.withXLim (~3.0, 3.0) (
          Plot.withYLim (~5.0, 5.0) (
            Plot.plot2d [Plot.fun2d Math.tan]))))
      val pvTan = Vector.sub (#panels2d cfTan, 0)
      val hTan = #maxY (#screenRectPt pvTan) - #minY (#screenRectPt pvTan)
      val cTan = collectCurveContours (#root (#scene cfTan))

      (* floor(x) on [-2.5, 2.5] -- step discontinuities at integers *)
      val cfFloor = Plot.compile book (Plot.single (
        Plot.withXLim (~2.5, 2.5) (
          Plot.withYLim (~3.5, 3.5) (
            Plot.plot2d [Plot.fun2d (fn x => Real.fromInt (Real.floor x))]))))
      val pvFloor = Vector.sub (#panels2d cfFloor, 0)
      val hFloor = #maxY (#screenRectPt pvFloor) - #minY (#screenRectPt pvFloor)
      val cFloor = collectCurveContours (#root (#scene cfFloor))

      (* sin(1/x) on [-1, 1] -- wild essential singularity at 0 *)
      val cfSinInv = Plot.compile book (Plot.single (
        Plot.withXLim (~1.0, 1.0) (
          Plot.withYLim (~1.2, 1.2) (
            Plot.plot2d [Plot.fun2d (fn x => Math.sin (1.0 / x))]))))
      val cSinInv = collectCurveContours (#root (#scene cfSinInv))
      val totalSegsSinInv = List.foldl (fn (cs, n) => n + List.length cs) 0 cSinInv

      (* Linear ax + b should not trigger runaway subdivision *)
      val cfLin = Plot.compile book (Plot.single (
        Plot.withXLim (0.0, 10.0) (
          Plot.plot2d [Plot.fun2d (fn x => 2.5 * x - 1.0)])))
      val cLin = collectCurveContours (#root (#scene cfLin))
      val totalSegsLin = List.foldl (fn (cs, n) => n + List.length cs) 0 cLin

      (* High-frequency sin(64*pi*x) non-aliasing via jittered seeds *)
      val cfHiFreq = Plot.compile book (Plot.single (
        Plot.withXLim (0.0, 1.0) (
          Plot.withYLim (~1.2, 1.2) (
            Plot.plot2d [Plot.fun2d (fn x => Math.sin (64.0 * Math.pi * x))]))))
      val cHiFreq = collectCurveContours (#root (#scene cfHiFreq))
      val totalSegsHiFreq = List.foldl (fn (cs, n) => n + List.length cs) 0 cHiFreq
    in
      check ("1/x splits into >= 2 branches with zero vertical asymptote walls",
        List.length cRecip >= 2 andalso not (hasVerticalWall (hRecip, cRecip)));
      check ("tan(x) on [-3, 3] splits into >= 3 branches with zero vertical asymptote walls",
        List.length cTan >= 3 andalso not (hasVerticalWall (hTan, cTan)));
      check ("floor(x) on [-2.5, 2.5] splits into >= 5 step segments cleanly",
        List.length cFloor >= 5 andalso not (hasVerticalWall (hFloor, cFloor)));
      check ("sin(1/x) terminates cleanly within sample cap with non-empty contours",
        totalSegsSinInv >= 40 andalso totalSegsSinInv <= 65536);
      check ("linear ax + b uses minimal exact endpoints without runaway subdivision",
        List.length cLin = 1 andalso totalSegsLin <= 2);
      check ("jittered sampler captures high-frequency sin(64*pi*x) oscillations",
        totalSegsHiFreq >= 200)
    end

  fun testParametricPolarImplicitAndMathLabels () =
    let
      val book = FontBook.default ()

      (* Parametric Lissajous + funBand2d *)
      val figParam = Plot.single (
        Plot.withTitle "Lissajous $x = \\sin(3t),\\; y = \\sin(2t)$" (
          Plot.withXLabel "$x(t)$" (
            Plot.withYLabel "$y(t)$" (
              Plot.withAspectEqual true (
                Plot.withSizePt (240.0, 200.0) (
                  Plot.plot2d [
                    Plot.withLabel "$\\gamma(t)$" (
                      Plot.parametric2d ((0.0, 2.0 * Math.pi), fn t => (Math.sin (3.0 * t), Math.sin (2.0 * t)))),
                    Plot.textAnnot {x = 0.0, y = 0.0, text = "$(0,0)$"}
                  ]))))))

      (* Polar 3-petal rose r = cos(3*theta) *)
      val figPolar = Plot.single (
        Plot.withTitle "Polar Rose $r = \\cos(3\\theta)$" (
          Plot.withAspectEqual true (
            Plot.withSizePt (220.0, 200.0) (
              Plot.plot2d [
                Plot.withLabel "$r = \\cos(3\\theta)$" (
                  Plot.polar2d ((0.0, Math.pi), fn th => Math.cos (3.0 * th)))
              ]))))

      (* Implicit unit circle x^2 + y^2 - 1 = 0 + inequality disk *)
      val figImp = Plot.single (
        Plot.withTitle "Unit Disk $x^2 + y^2 \\le 1$" (
          Plot.withAspectEqual true (
            Plot.withSizePt (220.0, 200.0) (
              Plot.plot2d [
                Plot.inequality2d ({xRange = (~1.5, 1.5), yRange = (~1.5, 1.5), grid = (48, 48)},
                  fn (x, y) => x * x + y * y <= 1.0),
                Plot.withLabel "$x^2 + y^2 = 1$" (
                  Plot.implicit2d ({xRange = (~1.5, 1.5), yRange = (~1.5, 1.5), grid = (48, 48)},
                    fn (x, y) => x * x + y * y - 1.0))
              ]))))

      (* FunBand + Log10 + Symlog + themes *)
      val figLog = Plot.single (
        Plot.withTitle "Exponential Growth $y = e^x$" (
          Plot.withSubtitle "Log-10 axis with $\\LaTeX$-style $10^k$ ticks" (
            Plot.withYScale VizScale.Log10 (
              Plot.withTheme PlotTheme.dark (
                Plot.withSizePt (240.0, 180.0) (
                  Plot.plot2d [
                    Plot.withLabel "$e^x$" (Plot.fun2dRange ((0.0, 6.0), Math.exp)),
                    Plot.withLabel "band" (Plot.funBand2d ((0.0, 6.0), fn x => 0.5 * Math.exp x, fn x => 1.5 * Math.exp x))
                  ]))))))

      val cfParam = Plot.compile book figParam
      val cfPolar = Plot.compile book figPolar
      val cfImp = Plot.compile book figImp
      val imgParam = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figParam
      val imgLog = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figLog
    in
      check ("Parametric Lissajous compiles with curve contours and renders non-blank image",
        not (List.null (collectCurveContours (#root (#scene cfParam))))
        andalso Image.width imgParam = 240
        andalso Image.height imgParam = 200
        andalso countNonBgPixels (imgParam, Color.white) > 600);
      check ("Polar rose compiles with finite bounds and curve contours",
        not (List.null (collectCurveContours (#root (#scene cfPolar))))
        andalso case Draw.bounds (#root (#scene cfPolar)) of G2.Box _ => true | G2.EmptyBox => false);
      check ("Implicit circle + inequality disk compiles with closed curve contours",
        not (List.null (collectCurveContours (#root (#scene cfImp)))));
      check ("Dark theme Log10 plot with funBand2d rasterizes cleanly",
        Image.width imgLog = 240 andalso Image.height imgLog = 180
        andalso countNonBgPixels (imgLog, #background (#base PlotTheme.dark)) > 800)
    end

  val tests =
    Test.describe "plot/samplers-math"
      [Test.it "pole-and-discontinuity-splitting" testPoleAndDiscontinuitySplitting,
       Test.it "parametric-polar-implicit-and-math-labels" testParametricPolarImplicitAndMathLabels]
end

structure PlotSamplersMathTestsMain =
  Main (struct val name = "plot/samplers-math" val tests = PlotSamplersMathTests.tests end)
val () = PlotSamplersMathTestsMain.main ()
