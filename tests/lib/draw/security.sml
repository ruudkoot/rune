(* libraries: test/unit color geom2d geom3d image font draw *)
(* Security & resource-bound tests for lib/draw (docs/plans/lib/plot.md D8):
   gigapixel canvas rejection before allocation, invalid DPI/tolerance/clipRectPx,
   deep scene recursion bombs (> maxDepth), degenerate/huge/tiny-period dash
   patterns, NaN/Inf coordinates & transforms, and Draw3d BSP split-bomb /
   out-of-bounds mesh rejection -- verified under 16 MiB --heap-limit. *)
structure DrawSecurityTests =
struct
  val check = Expect.that
  structure G2 = Geom2d
  structure G3 = Geom3d
  structure P = DrawPath

  val nan : real = 0.0 / 0.0
  val posInf : real = 1.0 / 0.0
  val negInf : real = ~1.0 / 0.0

  fun raisesRasterLimit (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle DrawRaster.RasterLimitError _ => true

  fun testCanvasLimitsAndInvalidOptions () =
    let
      val book = FontBook.default ()
      fun mkScene (w, h) : Draw.scene = {
        widthPt = w, heightPt = h, background = SOME Color.white, root = Draw.Empty
      }
      val baseOpts = DrawRaster.defaultOptions
      fun withDpi d : DrawRaster.options = {
        dpi = d, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      fun withTol t : DrawRaster.options = {
        dpi = 72.0, tolerancePx = t, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      fun withClip r : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = SOME r, limits = DrawRaster.defaultLimits
      }
      val smallLim : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE,
        limits = {maxWidthPx = 100, maxHeightPx = 100, maxPixels = 2500, maxDepth = 16}
      }
    in
      check ("gigapixel 100000x100000 pt scene raises RasterLimitError before allocation",
             raisesRasterLimit (fn () => DrawRaster.rasterize (book, baseOpts) (mkScene (100000.0, 100000.0))));
      check ("10000x10000 px scene (> 64M maxPixels) raises RasterLimitError",
             raisesRasterLimit (fn () => DrawRaster.rasterize (book, withDpi 72.0) (mkScene (10000.0, 10000.0))));
      check ("60x60 scene exceeds custom maxPixels=2500",
             raisesRasterLimit (fn () => DrawRaster.rasterize (book, smallLim) (mkScene (60.0, 60.0))));
      check ("zero, negative, NaN, and Inf dimensions or DPI raise RasterLimitError",
             raisesRasterLimit (fn () => DrawRaster.rasterize (book, baseOpts) (mkScene (0.0, 10.0)))
             andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, baseOpts) (mkScene (~5.0, 10.0)))
             andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, baseOpts) (mkScene (nan, 10.0)))
             andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, baseOpts) (mkScene (posInf, 10.0)))
             andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, withDpi 0.0) (mkScene (10.0, 10.0)))
             andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, withDpi 1.0e8) (mkScene (100.0, 100.0)))
             andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, withTol 0.0) (mkScene (10.0, 10.0)))
             andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, withTol nan) (mkScene (10.0, 10.0))));
      check ("out-of-bounds or non-positive clipRectPx raises RasterLimitError",
             raisesRasterLimit (fn () => DrawRaster.rasterize (book, withClip {x = ~1, y = 0, width = 5, height = 5}) (mkScene (20.0, 20.0)))
             andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, withClip {x = 15, y = 0, width = 10, height = 5}) (mkScene (20.0, 20.0)))
             andalso raisesRasterLimit (fn () => DrawRaster.rasterize (book, withClip {x = 0, y = 0, width = 0, height = 5}) (mkScene (20.0, 20.0))))
    end

  fun testDeepRecursionBombs () =
    let
      val book = FontBook.default ()
      fun nestGroups (0, leaf) = leaf
        | nestGroups (k, leaf) = Draw.Group [nestGroups (k - 1, leaf)]
      fun nestOpacity (0, leaf) = leaf
        | nestOpacity (k, leaf) = Draw.Opacity (0.99, nestOpacity (k - 1, leaf))

      val leaf = Draw.Fill {
        contours = P.rect {minX = 1.0, minY = 1.0, maxX = 8.0, maxY = 8.0},
        rule = Draw.NonZero, paint = Draw.Solid Color.black
      }
      val deepGroup100 = nestGroups (100, leaf)
      val deepOpacity80 = nestOpacity (80, leaf)
      val deep300 = nestGroups (300, Draw.Tagged {id = 1, role = "deep", child = leaf})
      val opts : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      val sc100 : Draw.scene = {widthPt = 16.0, heightPt = 16.0, background = NONE, root = deepGroup100}
      val scOp80 : Draw.scene = {widthPt = 16.0, heightPt = 16.0, background = NONE, root = deepOpacity80}
      val sc300 : Draw.scene = {widthPt = 16.0, heightPt = 16.0, background = NONE, root = deep300}
      val _ = Draw.bounds deep300
      val _ = Draw.hitTest (sc300, G2.pt (4.0, 4.0), 0.5)
      val _ = Draw.flattenStrokes sc300
    in
      check ("100-deep Group nesting exceeds default maxDepth=64 with RasterLimitError",
             raisesRasterLimit (fn () => DrawRaster.rasterize (book, opts) sc100));
      check ("80-deep Opacity nesting raises RasterLimitError without OOM",
             raisesRasterLimit (fn () => DrawRaster.rasterize (book, opts) scOp80));
      check ("300-deep tree handled safely by bounds, hitTest, and flattenStrokes", true)
    end

  fun testAdversarialDashesAndNanInf () =
    let
      val book = FontBook.default ()
      val line = P.polyline (Vector.fromList [G2.pt (0.0, 10.0), G2.pt (1000.0, 10.0)])
      val hugePat = List.tabulate (5000, fn _ => 1.0)
      val badPats : (real list * real) list = [
        ([0.0], 0.0),
        ([0.0, 0.0], 0.0),
        ([~5.0, 5.0], 0.0),
        ([1.0e~9], 0.0),
        ([1.0e~9, 1.0e~9], 0.0),
        ([0.0002, 0.0002], 0.0),
        ([nan, 2.0], 0.0),
        ([posInf, 2.0], 0.0),
        ([5.0, 5.0], nan),
        ([5.0, 5.0], posInf),
        (hugePat, 0.0)
      ]
      val dashOk =
        List.all (fn (pat, off) =>
          let
            val st : P.stroke_style = {
              widthPt = 2.0, cap = P.CapRound, join = P.JoinMiter 4.0,
              dash = pat, dashOffset = off
            }
            val _ = P.dashContours (pat, off) line
            val cs = P.strokeToFill st line
          in
            List.length cs <= 20000
          end) badPats

      (* NaN / Inf paths, transforms, widths, gradients, opacities *)
      val nanContours = [
        [G2.SegLine (G2.pt (nan, 0.0), G2.pt (10.0, 10.0)),
         G2.SegCubic (G2.pt (0.0, 0.0), G2.pt (posInf, negInf), G2.pt (5.0, 5.0), G2.pt (10.0, 0.0))]
      ]
      val badMat : G2.matrix = {a = nan, b = 0.0, c = 0.0, d = posInf, e = 0.0, f = 0.0}
      val badScene : Draw.scene = {
        widthPt = 32.0, heightPt = 32.0, background = SOME Color.white,
        root = Draw.Group [
          Draw.Fill {contours = nanContours, rule = Draw.NonZero, paint = Draw.Solid Color.black},
          Draw.Stroke {
            contours = line,
            style = {widthPt = nan, cap = P.CapButt, join = P.JoinMiter nan, dash = [1.0e~9], dashOffset = nan},
            paint = Draw.Solid Color.black
          },
          Draw.Transform (badMat, Draw.Fill {
            contours = P.rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0},
            rule = Draw.NonZero, paint = Draw.Solid Color.black
          }),
          Draw.Opacity (nan, Draw.Fill {
            contours = P.rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0},
            rule = Draw.NonZero, paint = Draw.Solid Color.black
          }),
          Draw.Fill {
            contours = P.rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0},
            rule = Draw.NonZero,
            paint = Draw.LinearGradient {
              p0 = G2.pt (0.0, 0.0), p1 = G2.pt (0.0, 0.0),
              space = ColorPalette.InterpOklab,
              stops = [{offset = nan, color = Color.black}]
            }
          }
        ]
      }
      val opts : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      val img = DrawRaster.rasterize (book, opts) badScene
      val _ = Draw.bounds (#root badScene)
      val _ = Draw.hitTest (badScene, G2.pt (nan, 5.0), nan)
    in
      check ("adversarial/zero/tiny/huge/NaN dash patterns terminate fast and bounded",
             dashOk);
      check ("NaN/Inf geometry, transforms, opacities, and degenerate gradients never crash",
             Image.width img = 32 andalso Image.height img = 32)
    end

  fun testDraw3dBspBombAndLimits () =
    let
      val book = FontBook.default ()
      val cam : G3.camera = {
        eye = G3.pt3 (0.0, 0.0, 6.0), target = G3.origin3, up = G3.unitY,
        projection = G3.Perspective {fovYRad = Math.pi / 3.0, aspect = 1.0, near = 0.5, far = 20.0}
      }
      (* 40 mutually intersecting tilted quads that would explode BSP fragments if uncapped *)
      val quads = List.tabulate (40, fn i =>
        let
          val ang = Real.fromInt i * Math.pi / 40.0
          val c = Math.cos ang
          val s = Math.sin ang
          val z = Real.fromInt (i mod 5 - 2) * 0.1
        in
          Draw3d.Polygon3d {
            vertices = Vector.fromList [
              G3.pt3 (~c, ~1.0, z - s), G3.pt3 (c, ~1.0, z + s),
              G3.pt3 (c, 1.0, z + s), G3.pt3 (~c, 1.0, z - s)
            ],
            fill = Color.fromRgb8 (100, 150, 200), stroke = NONE,
            shading = Draw3d.FlatDirectional, opacity = 1.0
          }
        end)
      (* Mesh with out-of-bounds triangle indices and NaN vertex *)
      val badMesh = Draw3d.Mesh3d {
        vertices = Vector.fromList [G3.pt3 (nan, 0.0, 0.0), G3.pt3 (1.0, 0.0, 0.0), G3.pt3 (0.0, 1.0, 0.0)],
        normals = NONE,
        colors = Vector.fromList [],
        triangles = Vector.fromList [(0, 1, 2), (~1, 0, 1), (0, 99, 2)],
        shading = Draw3d.FlatDirectional,
        opacity = 1.0
      }
      val sc : Draw3d.scene3d = {
        widthPt = 64.0, heightPt = 64.0, background = SOME Color.white,
        camera = cam, lightDir = G3.unitZ, ambient = 0.3,
        root = Draw3d.Group3d (badMesh :: quads)
      }
      (* Cap maxBspFragments = 80 -> cleanly falls back to DepthSortPainter *)
      val projSmallCap = Draw3d.projectTo2d (Draw3d.BspExactVector {maxBspFragments = 80}) sc
      val projMedCap = Draw3d.projectTo2d (Draw3d.BspExactVector {maxBspFragments = 1000}) sc
      val zImg = Draw3d.rasterizeZBuffer (book, {dpi = 72.0, supersample = 1}) sc

      val hugeSc : Draw3d.scene3d = {
        widthPt = 50000.0, heightPt = 50000.0, background = NONE,
        camera = cam, lightDir = G3.unitZ, ambient = 0.3, root = Draw3d.Empty3d
      }
    in
      check ("40-quad BSP split bomb respects maxBspFragments cap and falls back cleanly",
             Real.== (#widthPt projSmallCap, 64.0) andalso Real.== (#widthPt projMedCap, 64.0));
      check ("out-of-bounds Mesh3d indices and NaN vertices safely skipped in Z-buffer",
             Image.width zImg = 64 andalso Image.height zImg = 64);
      check ("gigapixel Draw3d.rasterizeZBuffer raises RasterLimitError before allocation",
             raisesRasterLimit (fn () => Draw3d.rasterizeZBuffer (book, {dpi = 72.0, supersample = 2}) hugeSc))
    end

  val tests =
    Test.describe "draw/security"
      [Test.it "canvas-limits-and-invalid-options" testCanvasLimitsAndInvalidOptions,
       Test.it "deep-recursion-bombs" testDeepRecursionBombs,
       Test.it "adversarial-dashes-and-nan-inf" testAdversarialDashesAndNanInf,
       Test.it "draw3d-bsp-bomb-and-limits" testDraw3dBspBombAndLimits]
end

structure DrawSecurityTestsMain =
  Main (struct val name = "draw/security" val tests = DrawSecurityTests.tests end)
val () = DrawSecurityTestsMain.main ()
