(* libraries: test/unit color geom2d geom3d math/float stats/core image font draw plot *)
(* Unit tests for 3D mathematical plotting: surface3d (with wireframe and floor
   contours), parametricSurface3d, complexSurface3d, curve3d, scatter3d,
   quiver3d, odeTrajectory3d (Lorenz attractor), BspExactVector & DepthSortPainter
   projection, 3D hitTestFigure picking, and native Image.t rendering. *)
structure Plot3dTests =
struct
  val check = Expect.that
  structure G2 = Geom2d
  structure G3 = Geom3d

  fun countDistinctColors (img : Image.t) : int =
    let
      val w = Image.width img
      val h = Image.height img
      (* Sample a stride grid and count distinct quantized RGB buckets *)
      val seen = Array.array (512, false)
      val cnt = ref 0
      fun scanY y =
        if y >= h then ()
        else
          let
            fun scanX x =
              if x >= w then ()
              else
                let
                  val (r, g, b, _) = Image.getRgba8 (img, x, y)
                  val bucket = (Word8.toInt r div 32) * 64 + (Word8.toInt g div 32) * 8 + (Word8.toInt b div 32)
                in
                  if not (Array.sub (seen, bucket)) then (
                    Array.update (seen, bucket, true);
                    cnt := !cnt + 1
                  ) else ();
                  scanX (x + 2)
                end
          in scanX 0; scanY (y + 2) end
    in
      scanY 0;
      !cnt
    end

  fun testSurface3dWithFloorContoursAndBsp () =
    let
      val book = FontBook.default ()
      fun sombrero (x, y) =
        let val r = Math.sqrt (x * x + y * y)
        in if r < 1.0e~6 then 1.0 else Math.sin r / r end

      val p3 =
        Plot.withTitle3d "Sombrero $z = \\frac{\\sin r}{r}$" (
          Plot.withAxisLabels3d ("$x$", "$y$", "$z$") (
            Plot.withCamera3d {azimuthDeg = 38.0, elevationDeg = 30.0, distance = 4.2} (
              Plot.withSizePt3d (200.0, 160.0) (
                Plot.plot3d [
                  Plot.withLabel3d "sombrero" (
                    Plot.withColormap3d ColorPalette.viridis (
                      Plot.surface3d ({
                        xRange = (~6.0, 6.0), yRange = (~6.0, 6.0),
                        grid = (14, 14), wireframe = true, floorContours = true
                      }, sombrero)))
                ]))))

      val figBsp = Plot.single3d (Plot.withHsr3d (Draw3d.BspExactVector {maxBspFragments = 40000}) p3)
      val figPaint = Plot.single3d (Plot.withHsr3d Draw3d.DepthSortPainter p3)

      val cfBsp = Plot.compile book figBsp
      val imgBsp = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figBsp
      val imgPaint = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figPaint

      val pv3 = Vector.sub (#panels3d cfBsp, 0)
      val hitCenter = Plot.hitTestFigure (cfBsp, G2.pt (100.0, 88.0), 4.0)
      val hitSurface = List.exists (fn
        Plot.HitSurface3d {series = "sombrero", ...} => true
      | _ => false) hitCenter
    in
      check ("3D surface compiles with valid panel3d_view dataBox",
        Vector.length (#panels3d cfBsp) = 1
        andalso #minX (#dataBox pv3) <= ~5.9 andalso #maxX (#dataBox pv3) >= 5.9
        andalso #maxZ (#dataBox pv3) >= 0.8);
      check ("BspExactVector projection renders multi-colored surface to Image.t",
        Image.width imgBsp = 200 andalso Image.height imgBsp = 160
        andalso countDistinctColors imgBsp >= 8);
      check ("DepthSortPainter projection renders cleanly to Image.t",
        Image.width imgPaint = 200 andalso Image.height imgPaint = 160
        andalso countDistinctColors imgPaint >= 8);
      check ("hitTestFigure picks HitSurface3d on 3D surface center", hitSurface)
    end

  fun testParametricComplexScatterQuiverAndLorenz () =
    let
      val book = FontBook.default ()

      (* Parametric torus *)
      fun torus (u, v) =
        let
          val rMaj = 2.0
          val rMin = 0.7
          val c = rMaj + rMin * Math.cos v
        in
          G3.pt3 (c * Math.cos u, c * Math.sin u, rMin * Math.sin v)
        end

      val figTorus = Plot.single3d (
        Plot.withSizePt3d (180.0, 150.0) (
          Plot.withHsr3d Draw3d.DepthSortPainter (
            Plot.plot3d [
              Plot.withLabel3d "torus" (
                Plot.parametricSurface3d ({
                  uRange = (0.0, 2.0 * Math.pi), vRange = (0.0, 2.0 * Math.pi),
                  grid = (12, 10), wireframe = false
                }, torus))
            ])))

      (* Complex Riemann surface + 3D curve + scatter + quiver *)
      val pts3 = Vector.fromList [
        G3.pt3 (~1.0, ~1.0, 0.2), G3.pt3 (0.0, 0.0, 1.0), G3.pt3 (1.0, 1.0, 0.5)
      ]
      val figComplex = Plot.single3d (
        Plot.withSizePt3d (180.0, 150.0) (
          Plot.withHsr3d Draw3d.DepthSortPainter (
            Plot.plot3d [
              Plot.complexSurface3d ({
                reRange = (~2.0, 2.0), imRange = (~2.0, 2.0),
                grid = (10, 10), maxModulus = 3.0
              }, fn z => Complex.divide (Complex.one, Complex.add (Complex.mul (z, z), Complex.one))),
              Plot.withLabel3d "pts" (Plot.scatter3d pts3),
              Plot.curve3d ((0.0, 4.0 * Math.pi), fn t => G3.pt3 (Math.cos t, Math.sin t, t * 0.2)),
              Plot.quiver3d ({
                box = {minX = ~1.5, maxX = 1.5, minY = ~1.5, maxY = 1.5, minZ = 0.0, maxZ = 2.0},
                grid = (3, 3, 2)
              }, fn p => G3.vec3 (~(#y p), #x p, 0.2))
            ])))

      (* Lorenz attractor 3D ODE trajectory *)
      val figLorenz = Plot.single3d (
        Plot.withTitle3d "Lorenz Attractor" (
          Plot.withSizePt3d (180.0, 150.0) (
            Plot.withHsr3d Draw3d.DepthSortPainter (
              Plot.plot3d [
                Plot.odeTrajectory3d ({
                  initials = [G3.pt3 (1.0, 1.0, 1.0)],
                  tSpan = (0.0, 15.0),
                  odeOptions = Ode.defaultOptions
                }, fn (_, p) =>
                  let val x = #x p; val y = #y p; val z = #z p
                  in G3.vec3 (10.0 * (y - x), x * (28.0 - z) - y, x * y - (8.0 / 3.0) * z) end)
              ]))))

      val cfTorus = Plot.compile book figTorus
      val cfComplex = Plot.compile book figComplex
      val cfLorenz = Plot.compile book figLorenz
      val imgLorenz = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figLorenz
      val pvLorenz = Vector.sub (#panels3d cfLorenz, 0)
    in
      check ("Parametric torus compiles with valid 2D vector bounds",
        case Draw.bounds (#root (#scene cfTorus)) of G2.Box _ => true | G2.EmptyBox => false);
      check ("Complex Riemann surface + scatter3d + curve3d + quiver3d compiles with HitPoint3d tags",
        Vector.exists (fn (_, Plot.HitPoint3d _) => true | _ => false) (#hits cfComplex));
      check ("Lorenz attractor spans characteristic 3D wings (X span > 15, Z span > 20)",
        (#maxX (#dataBox pvLorenz) - #minX (#dataBox pvLorenz)) > 15.0
        andalso (#maxZ (#dataBox pvLorenz) - #minZ (#dataBox pvLorenz)) > 20.0
        andalso countDistinctColors imgLorenz >= 3)
    end

  fun testPlot3dParityModifiers () : unit =
    let
      val book = FontBook.default ()
      val fig = Plot.single3d (
        Plot.withTitle3d "Main 3D" (
          Plot.withSubtitle3d "Sub 3D" (
            Plot.withXLim3d (~2.0, 2.0) (
              Plot.withYLim3d (~3.0, 3.0) (
                Plot.withZLim3d (0.0, 5.0) (
                  Plot.withLegend3d Plot.LegendTopRight (
                    Plot.plot3d [
                      Plot.withLabel3d "helix" (
                        Plot.curve3d ((0.0, 2.0 * Math.pi), fn t => G3.pt3 (Math.cos t, Math.sin t, t * 0.5)))
                    ])))))))
      val cf = Plot.compile book fig
      val pv = Vector.sub (#panels3d cf, 0)
      val db = #dataBox pv
      val sc = Plot.toDraw book fig
      val img = Plot.toImage (book, {dpi = 72.0, supersample = 1}) fig
      fun hasRole wanted =
        let
          fun walk (Draw.Tagged {id = _, role, child}) = role = wanted orelse walk child
            | walk (Draw.Group ns) = List.exists walk ns
            | walk (Draw.Transform (_, n)) = walk n
            | walk (Draw.Opacity (_, n)) = walk n
            | walk (Draw.Blend (_, n)) = walk n
            | walk (Draw.Clip {child, ...}) = walk child
            | walk (Draw.Mask {child, ...}) = walk child
            | walk (Draw.DropShadow {child, ...}) = walk child
            | walk _ = false
        in walk (#root sc) end
    in
      check ("withXLim3d/withYLim3d/withZLim3d override compiled dataBox bounds",
        Real.== (#minX db, ~2.0) andalso Real.== (#maxX db, 2.0)
        andalso Real.== (#minY db, ~3.0) andalso Real.== (#maxY db, 3.0)
        andalso Real.== (#minZ db, 0.0) andalso Real.== (#maxZ db, 5.0));
      check ("withSubtitle3d and withLegend3d render tagged subtitle/legend and valid image",
        hasRole "subtitle" andalso Image.width img > 0 andalso Image.height img > 0)
    end

  fun testPlot3dEdgeCasesDegenerateCameraAndNanHoles () : unit =
    let
      val book = FontBook.default ()
      val nan = 0.0 / 0.0

      (* 1. Extreme camera distance = 1e308, elevationDeg = 90.0, azimuthDeg = 1e308 must not raise Domain *)
      val figExtremeCam = Plot.single3d (
        Plot.withSizePt3d (140.0, 110.0) (
          Plot.withCamera3d {azimuthDeg = 1.0e308, elevationDeg = 90.0, distance = 1.0e308} (
            Plot.withHsr3d Draw3d.DepthSortPainter (
              Plot.plot3d [
                Plot.surface3d ({
                  xRange = (~1.0, 1.0), yRange = (~1.0, 1.0),
                  grid = (6, 6), wireframe = false, floorContours = false
                }, fn (x, y) => x * x - y * y)
              ]))))
      val cfCam = Plot.compile book figExtremeCam
      val imgCam = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figExtremeCam

      (* 2. Surface3d with NaN holes, constant z = 1e20, and tiny z = 1e-15 * sin(x) *)
      val figNanSurf = Plot.single3d (
        Plot.withSizePt3d (140.0, 110.0) (
          Plot.withHsr3d Draw3d.DepthSortPainter (
            Plot.plot3d [
              Plot.surface3d ({
                xRange = (~2.0, 2.0), yRange = (~2.0, 2.0),
                grid = (10, 10), wireframe = true, floorContours = true
              }, fn (x, y) => if x * x + y * y < 0.3 then nan else x * x + y * y)
            ])))
      val cfNanSurf = Plot.compile book figNanSurf

      val cfConstHuge = Plot.compile book (Plot.single3d (
        Plot.withHsr3d Draw3d.DepthSortPainter (
          Plot.plot3d [
            Plot.surface3d ({
              xRange = (~1.0, 1.0), yRange = (~1.0, 1.0),
              grid = (4, 4), wireframe = false, floorContours = false
            }, fn _ => 1.0e20)
          ])))
      val dbConstHuge = #dataBox (Vector.sub (#panels3d cfConstHuge, 0))

      val cfTinyZ = Plot.compile book (Plot.single3d (
        Plot.withHsr3d Draw3d.DepthSortPainter (
          Plot.plot3d [
            Plot.surface3d ({
              xRange = (~3.0, 3.0), yRange = (~3.0, 3.0),
              grid = (8, 8), wireframe = false, floorContours = false
            }, fn (x, _) => 1.0e~15 * Math.sin x)
          ])))
      val dbTinyZ = #dataBox (Vector.sub (#panels3d cfTinyZ, 0))

      (* 3. Inverted and equal explicit 3D limits *)
      val cfInvLim = Plot.compile book (Plot.single3d (
        Plot.withXLim3d (5.0, ~5.0) (
          Plot.withZLim3d (1.0e20, 1.0e20) (
            Plot.withHsr3d Draw3d.DepthSortPainter (
              Plot.plot3d [Plot.scatter3d (Vector.fromList [G3.pt3 (0.0, 0.0, 0.0)])])))))
      val dbInv = #dataBox (Vector.sub (#panels3d cfInvLim, 0))

      (* 4. Complex surface with NaN hole vs pole, plus tiny-scale quiver3d with NaNs *)
      val cfComplexQuiv = Plot.compile book (Plot.single3d (
        Plot.withHsr3d Draw3d.DepthSortPainter (
          Plot.plot3d [
            Plot.complexSurface3d ({
              reRange = (~2.0, 2.0), imRange = (~2.0, 2.0),
              grid = (8, 8), maxModulus = 4.0
            }, fn z =>
              if Complex.abs z < 0.3 then Complex.rect (nan, nan)
              else Complex.divide (Complex.one, Complex.sub (z, Complex.one))),
            Plot.quiver3d ({
              box = {minX = ~1.0, maxX = 1.0, minY = ~1.0, maxY = 1.0, minZ = ~1.0, maxZ = 1.0},
              grid = (3, 3, 3)
            }, fn p =>
              if Real.abs (#x p) < 0.1 then G3.vec3 (nan, 0.0, 0.0)
              else G3.vec3 (~1.0e~15 * #y p, 1.0e~15 * #x p, 1.0e~15 * 0.2))
          ])))
    in
      check ("Extreme 3D camera (distance=1e308, elevation=90, azimuth=1e308) compiles and renders cleanly",
        Vector.length (#panels3d cfCam) = 1
        andalso Image.width imgCam = 140 andalso Image.height imgCam = 110);
      check ("Surface3d with NaN holes compiles cleanly",
        Vector.length (#panels3d cfNanSurf) = 1);
      check ("Constant z = 1e20 surface expands dataBox Z without collapsing to zero span",
        #minZ dbConstHuge < 1.0e20 andalso #maxZ dbConstHuge > 1.0e20);
      check ("Tiny z = 1e-15 * sin(x) surface preserves tiny Z scale",
        #minZ dbTinyZ < 0.0 andalso #maxZ dbTinyZ > 0.0 andalso #maxZ dbTinyZ < 1.0e~13);
      check ("Inverted XLim3d normalizes and equal 1e20 ZLim3d expands cleanly",
        Real.== (#minX dbInv, ~5.0) andalso Real.== (#maxX dbInv, 5.0)
        andalso #minZ dbInv < 1.0e20 andalso #maxZ dbInv > 1.0e20);
      check ("ComplexSurface3d with NaN holes/poles and 1e-15 quiver3d compile cleanly",
        Vector.length (#panels3d cfComplexQuiv) = 1)
    end

  val tests =
    Test.describe "plot/plot3d"
      [Test.it "surface3d-floor-contours-and-bsp" testSurface3dWithFloorContoursAndBsp,
       Test.it "parametric-complex-scatter-quiver-lorenz" testParametricComplexScatterQuiverAndLorenz,
       Test.it "plot3d-parity-modifiers" testPlot3dParityModifiers,
       Test.it "plot3d-edge-cases-camera-degenerate-nan" testPlot3dEdgeCasesDegenerateCameraAndNanHoles]
end

structure Plot3dTestsMain =
  Main (struct val name = "plot/plot3d" val tests = Plot3dTests.tests end)
val () = Plot3dTestsMain.main ()
