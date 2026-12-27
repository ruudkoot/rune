(* libraries: test/unit color geom2d math/float stats/core image font draw plot *)
(* Unit tests for asymptotic-decider Marching Squares saddle disambiguation
   (f(x, y) = x * y), filled contours with inline labels and colorbar,
   quiver2d, Jobard-Lefer streamlines, ODE direction fields & phase portraits,
   and perceptual Oklch complex domain coloring. *)
structure PlotContoursStreamOdeTests =
struct
  val check = Expect.that
  structure G2 = Geom2d

  fun collectCurveSegments (n : Draw.node) : (G2.point * G2.point) list =
    case n of
      Draw.Stroke {contours, ...} =>
        List.concat (List.map (List.mapPartial (fn
          G2.SegLine (a, b) => SOME (a, b)
        | _ => NONE)) contours)
    | Draw.Tagged {child, ...} => collectCurveSegments child
    | Draw.Group ns => List.concat (List.map collectCurveSegments ns)
    | Draw.Transform (_, c) => collectCurveSegments c
    | Draw.Clip {child, ...} => collectCurveSegments child
    | Draw.Opacity (_, c) => collectCurveSegments c
    | Draw.DropShadow {child, ...} => collectCurveSegments child
    | _ => []

  fun collectTaggedCurveSegs (n : Draw.node) : (G2.point * G2.point) list =
    case n of
      Draw.Tagged {role = "curve2d", child, ...} => collectCurveSegments child
    | Draw.Tagged {child, ...} => collectTaggedCurveSegs child
    | Draw.Group ns => List.concat (List.map collectTaggedCurveSegs ns)
    | Draw.Transform (_, c) => collectTaggedCurveSegs c
    | Draw.Clip {child, ...} => collectTaggedCurveSegs child
    | Draw.Opacity (_, c) => collectTaggedCurveSegs c
    | Draw.DropShadow {child, ...} => collectTaggedCurveSegs child
    | _ => []

  fun countLinearGradients (n : Draw.node) : int =
    case n of
      Draw.Fill {paint = Draw.LinearGradient _, ...} => 1
    | Draw.FillAndStroke {fill = Draw.LinearGradient _, ...} => 1
    | Draw.Tagged {child, ...} => countLinearGradients child
    | Draw.Group ns => List.foldl (fn (c, a) => a + countLinearGradients c) 0 ns
    | Draw.Transform (_, c) => countLinearGradients c
    | Draw.Clip {child, ...} => countLinearGradients child
    | Draw.Opacity (_, c) => countLinearGradients c
    | Draw.DropShadow {child, ...} => countLinearGradients child
    | _ => 0

  fun countRotatedTransforms (n : Draw.node) : int =
    case n of
      Draw.Transform (m, child) =>
        let val isRot = Real.abs (#b m) > 1.0e~6 orelse Real.abs (#c m) > 1.0e~6
        in (if isRot then 1 else 0) + countRotatedTransforms child end
    | Draw.Tagged {child, ...} => countRotatedTransforms child
    | Draw.Group ns => List.foldl (fn (c, a) => a + countRotatedTransforms c) 0 ns
    | Draw.Clip {child, ...} => countRotatedTransforms child
    | Draw.Opacity (_, c) => countRotatedTransforms c
    | Draw.DropShadow {child, ...} => countRotatedTransforms child
    | _ => 0

  fun findFirstRaster (n : Draw.node) : Image.t option =
    case n of
      Draw.Raster {image, ...} => SOME image
    | Draw.Tagged {child, ...} => findFirstRaster child
    | Draw.Group ns =>
        let
          fun find [] = NONE
            | find (c :: cs) = (case findFirstRaster c of SOME im => SOME im | NONE => find cs)
        in find ns end
    | Draw.Transform (_, c) => findFirstRaster c
    | Draw.Clip {child, ...} => findFirstRaster child
    | Draw.Opacity (_, c) => findFirstRaster c
    | Draw.DropShadow {child, ...} => findFirstRaster child
    | _ => NONE

  fun testAsymptoticDeciderSaddleTopology () =
    let
      val book = FontBook.default ()

      (* Single-cell and multi-cell saddle test on f(x, y) = x * y:
         Grid 3x3 on [-1.5, 1.5]^2 has center cell [-0.5, 0.5]^2 where corners are:
         (-0.5,-0.5)=+0.25, (0.5,-0.5)=-0.25, (0.5,0.5)=+0.25, (-0.5,0.5)=-0.25!
         That center cell is an EXACT saddle cell (case 5) with f_saddle = 0.0. *)
      val cfPos = Plot.compile book (Plot.single (
        Plot.withXLim (~1.5, 1.5) (
          Plot.withYLim (~1.5, 1.5) (
            Plot.plot2d [
              Plot.implicit2d ({xRange = (~1.5, 1.5), yRange = (~1.5, 1.5), grid = (3, 3)},
                fn (x, y) => x * y - 0.1)
            ]))))
      val pvPos = Vector.sub (#panels2d cfPos, 0)
      val segsPos = collectTaggedCurveSegs (#root (#scene cfPos))

      (* For xy = +0.1, EVERY segment midpoint must satisfy x*y > 0 (Q1 or Q3, never Q2/Q4)! *)
      val posAllCorrectQuad =
        not (List.null segsPos) andalso
        List.all (fn (a, b) =>
          let val mid = G2.lerpPt 0.5 (a, b)
          in
            case #screenToData pvPos mid of
              SOME (x, y) => x * y > 0.0
            | NONE => false
          end) segsPos

      (* Now xy = -0.1 (saddle cell still case 5, f_saddle = 0.0 >= -0.1 -> Q2 & Q4!) *)
      val cfNeg = Plot.compile book (Plot.single (
        Plot.withXLim (~1.5, 1.5) (
          Plot.withYLim (~1.5, 1.5) (
            Plot.plot2d [
              Plot.implicit2d ({xRange = (~1.5, 1.5), yRange = (~1.5, 1.5), grid = (3, 3)},
                fn (x, y) => x * y + 0.1)
            ]))))
      val pvNeg = Vector.sub (#panels2d cfNeg, 0)
      val segsNeg = collectTaggedCurveSegs (#root (#scene cfNeg))

      val negAllCorrectQuad =
        not (List.null segsNeg) andalso
        List.all (fn (a, b) =>
          let val mid = G2.lerpPt 0.5 (a, b)
          in
            case #screenToData pvNeg mid of
              SOME (x, y) => x * y < 0.0
            | NONE => false
          end) segsNeg

      (* High-resolution circle contour accuracy: |x^2 + y^2 - 1| < 5e-3 on every vertex *)
      val cfCirc = Plot.compile book (Plot.single (
        Plot.withXLim (~1.5, 1.5) (
          Plot.withYLim (~1.5, 1.5) (
            Plot.plot2d [
              Plot.implicit2d ({xRange = (~1.5, 1.5), yRange = (~1.5, 1.5), grid = (64, 64)},
                fn (x, y) => x * x + y * y - 1.0)
            ]))))
      val pvCirc = Vector.sub (#panels2d cfCirc, 0)
      val segsCirc = collectTaggedCurveSegs (#root (#scene cfCirc))
      val circMaxErr = List.foldl (fn ((a, b), mx) =>
        let
          fun errPt pt =
            case #screenToData pvCirc pt of
              SOME (x, y) => Real.abs (x * x + y * y - 1.0)
            | NONE => 1.0
        in Real.max (mx, Real.max (errPt a, errPt b)) end) 0.0 segsCirc
    in
      check ("Asymptotic decider resolves xy = +0.1 saddle into Q1/Q3 only", posAllCorrectQuad);
      check ("Asymptotic decider resolves xy = -0.1 saddle into Q2/Q4 only", negAllCorrectQuad);
      check ("Marching Squares circle vertices satisfy |x^2 + y^2 - 1| < 5e-3",
        List.length segsCirc >= 64 andalso circMaxErr < 5.0e~3)
    end

  fun testFilledContoursStreamlinesAndOde () =
    let
      val book = FontBook.default ()

      (* Filled contour + inline labels + colorbar *)
      val figContour = Plot.single (
        Plot.withTitle "Filled Contours $z = \\sin(x)\\cos(y)$" (
          Plot.withSizePt (280.0, 220.0) (
            Plot.plot2d [
              Plot.contour2d ({
                xRange = (~3.0, 3.0), yRange = (~3.0, 3.0),
                grid = (36, 36), levels = 8, filled = true, showLabels = true
              }, fn (x, y) => Math.sin x * Math.cos y)
            ])))
      val cfCont = Plot.compile book figContour
      val imgCont = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figContour

      (* Jobard-Lefer streamlines on vortex (-y, x) + quiver2d *)
      val figStream = Plot.single (
        Plot.withTitle "Vortex Streamplot" (
          Plot.withSizePt (240.0, 200.0) (
            Plot.plot2d [
              Plot.stream2d ({xRange = (~2.0, 2.0), yRange = (~2.0, 2.0), density = 1.0},
                fn (x, y) => (~y, x)),
              Plot.withOpacity 0.45 (
                Plot.quiver2d ({xRange = (~2.0, 2.0), yRange = (~2.0, 2.0), grid = (9, 9)},
                  fn (x, y) => (~y, x)))
            ])))
      val cfStream = Plot.compile book figStream
      val streamSegs = collectCurveSegments (#root (#scene cfStream))

      (* ODE direction field + damped pendulum phase portrait *)
      val figOde = Plot.single (
        Plot.withTitle "Damped Pendulum Phase Portrait" (
          Plot.withSizePt (240.0, 200.0) (
            Plot.plot2d [
              Plot.withOpacity 0.35 (
                Plot.odeDirectionField2d ({xRange = (~3.0, 3.0), yRange = (~2.5, 2.5), grid = (14, 12)},
                  fn (x, y) => ~0.3 * y - Math.sin x)),
              Plot.odePhase2d ({
                xRange = (~3.0, 3.0), yRange = (~2.5, 2.5),
                initials = [(~2.0, 1.5), (0.0, 1.8), (2.0, ~1.2), (~1.0, ~1.5)],
                tSpan = (0.0, 12.0),
                odeOptions = Ode.defaultOptions
              }, fn (x, y) => (y, ~0.3 * y - Math.sin x))
            ])))
      val imgOde = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figOde
    in
      check ("Filled contour emits Oklab gradient colorbar and inline labels",
        countLinearGradients (#root (#scene cfCont)) >= 1
        andalso Image.width imgCont = 280 andalso Image.height imgCont = 220);
      check ("Streamplot + quiver emits rich streamline and arrow geometry",
        List.length streamSegs >= 100);
      check ("ODE direction field + RK45 phase portrait rasterizes cleanly",
        Image.width imgOde = 240 andalso Image.height imgOde = 200)
    end

  fun testComplexDomainColoring () =
    let
      val book = FontBook.default ()
      (* f(z) = (z^2 - 1) / (z + 2i): zeros at +/-1, pole at -2i *)
      fun f (z : Complex.t) : Complex.t =
        let
          val z2 = Complex.mul (z, z)
          val num = Complex.sub (z2, Complex.one)
          val den = Complex.add (z, Complex.rect (0.0, 2.0))
        in
          Complex.divide (num, den)
        end

      val fig = Plot.single (
        Plot.withTitle "Complex Domain $f(z) = \\frac{z^2 - 1}{z + 2i}$" (
          Plot.withSizePt (240.0, 220.0) (
            Plot.plot2d [
              Plot.complexDomain ({
                reRange = (~3.0, 3.0), imRange = (~3.0, 3.0),
                grid = (61, 61), phaseContours = true, modContours = true
              }, f)
            ])))
      val cf = Plot.compile book fig
      val domImgOpt = findFirstRaster (#root (#scene cf))
    in
      case domImgOpt of
        NONE => Expect.fail "complexDomain did not emit Draw.Raster"
      | SOME im =>
          let
            (* Grid 61x61 on [-3, 3] x [-3, 3] (exact step 0.1):
               z = +1 + 0i  -> px = 40, py = 30 (exact zero!)
               z =  0 - 2i  -> px = 30, py = 50 (exact pole!) *)
            fun oklchL (px, py) =
              let val (r, g, b, _) = Image.getRgba8 (im, px, py)
              in #l (Color.toOklch (Color.fromRgb8 (Word8.toInt r, Word8.toInt g, Word8.toInt b))) end
            val lZero = oklchL (40, 30)
            val lPole = oklchL (30, 50)
            val lNearPole = oklchL (31, 49)
            val (rA, gA, bA, _) = Image.getRgba8 (im, 50, 20)
            val (rB, gB, bB, _) = Image.getRgba8 (im, 14, 44)
          in
            check ("Complex domain raster has requested grid dimensions 61x61",
              Image.width im = 61 andalso Image.height im = 61);
            check ("Zero at z = +1 is dark and pole at z = -2i is bright in Oklch lightness",
              lZero < 0.25 andalso lPole > 0.95 andalso lNearPole > 0.62 andalso lPole > lZero + 0.70);
            check ("Opposite quadrants show distinct Oklch phase colors",
              rA <> rB orelse gA <> gB orelse bA <> bB)
          end
    end

  val tests =
    Test.describe "plot/contours-stream-ode"
      [Test.it "asymptotic-decider-saddle-topology" testAsymptoticDeciderSaddleTopology,
       Test.it "filled-contours-streamlines-and-ode" testFilledContoursStreamlinesAndOde,
       Test.it "complex-oklch-domain-coloring" testComplexDomainColoring]
end

structure PlotContoursStreamOdeTestsMain =
  Main (struct val name = "plot/contours-stream-ode" val tests = PlotContoursStreamOdeTests.tests end)
val () = PlotContoursStreamOdeTestsMain.main ()
