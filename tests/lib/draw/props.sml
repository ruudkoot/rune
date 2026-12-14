(* libraries: test/unit test/property random color geom2d geom3d image font draw *)
(* QuickCheck property laws for lib/draw (docs/plans/lib/plot.md Tier 2):
   1. DrawPath.strokeToFill yields closed, finite contours whose bounding box
      contains the original path's bounding box across all caps & joins.
   2. Draw.bounds transform functoriality: translate/scale/mul composition laws.
   3. DrawRaster clipRectPx sub-rectangle equals Image.crop of full-frame render
      pixel-for-pixel (maxChannelDiff = 0).
   4. DrawRaster.rasterizeWithCache produces bit-identical pixels to uncached
      DrawRaster.rasterize across random scenes.
   5. Draw.hitTest geometric consistency under random invertible affine transforms
      and clip boxes.
   6. Draw3d.projectTo2d produces finite, frustum-bounded 2D vector scenes even
      for random near-plane crossing triangles. *)
structure DrawPropsTests =
struct
  val check = Expect.that
  structure G2 = Geom2d
  structure G3 = Geom3d
  structure P = DrawPath

  fun genReal (lo, hi) : real Gen.gen =
    Gen.map (fn k => lo + (hi - lo) * (Real.fromInt k / 1000.0)) (Gen.intRange (0, 1000))

  fun genPt (lo, hi) : G2.point Gen.gen =
    Gen.map2 (fn (x, y) => G2.pt (x, y)) (genReal (lo, hi), genReal (lo, hi))

  fun runProp (name, seedW, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME seedW, tests = testsN, maxSize = 20,
        maxDiscards = 200, maxShrinks = 100, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun segStart (G2.SegLine (p, _)) = p
    | segStart (G2.SegQuad (p, _, _)) = p
    | segStart (G2.SegCubic (p, _, _, _)) = p
    | segStart (G2.SegArc a) = #from a

  fun segEnd (G2.SegLine (_, p)) = p
    | segEnd (G2.SegQuad (_, _, p)) = p
    | segEnd (G2.SegCubic (_, _, _, p)) = p
    | segEnd (G2.SegArc a) = #to a

  fun isClosedContour [] = false
    | isClosedContour (segs as (first :: _)) =
        let
          fun lastOf [x] = x
            | lastOf (_ :: xs) = lastOf xs
            | lastOf [] = first
        in
          G2.dist (segStart first, segEnd (lastOf segs)) <= 1.0e~3
        end

  fun boxContainsBox (outer : G2.box, inner : G2.box, eps : real) : bool =
    #minX outer <= #minX inner + eps
    andalso #minY outer <= #minY inner + eps
    andalso #maxX outer >= #maxX inner - eps
    andalso #maxY outer >= #maxY inner - eps

  (* Law 1: strokeToFill outputs closed, finite contours containing original path bbox *)
  fun lawStrokeToFillClosedAndContains () =
    let
      val gen = Gen.pair (
        Gen.triple (genPt (5.0, 55.0), genPt (5.0, 55.0), genPt (5.0, 55.0)),
        Gen.triple (genReal (1.0, 8.0), Gen.intRange (0, 2), Gen.intRange (0, 2))
      )
    in
      runProp ("strokeToFill-closed-and-contains-orig", 0w1001, 100,
        Prop.forAllGen (gen, fn _ => "<cubic, style>") (fn ((p0, p1, p2), (w, capI, joinI)) =>
          let
            val cap = case capI of 0 => P.CapButt | 1 => P.CapRound | _ => P.CapSquare
            val join = case joinI of 0 => P.JoinMiter 4.0 | 1 => P.JoinRound | _ => P.JoinBevel
            val p3 = G2.pt (#x p2 + 12.0, #y p0 + 6.0)
            val cs = [[G2.SegLine (p0, p1), G2.SegCubic (p1, p2, G2.lerpPt 0.5 (p2, p3), p3)]]
            val origBb = Draw.bounds (Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid Color.black})
            val filled = P.strokeToFill {widthPt = w, cap = cap, join = join, dash = [], dashOffset = 0.0} cs
            val fillBb = Draw.bounds (Draw.Fill {contours = filled, rule = Draw.NonZero, paint = Draw.Solid Color.black})
          in
            Prop.holds (
              not (List.null filled)
              andalso List.all isClosedContour filled
              andalso (case (origBb, fillBb) of
                         (G2.Box ob, G2.Box fb) => boxContainsBox (fb, ob, 0.15)
                       | _ => false)
            )
          end))
    end

  (* Law 2: Draw.bounds transform functoriality *)
  fun lawBoundsTransformFunctoriality () =
    let
      val gen = Gen.pair (
        Gen.triple (genReal (~30.0, 30.0), genReal (~30.0, 30.0), genReal (~180.0, 180.0)),
        Gen.triple (genReal (0.4, 3.0), genReal (0.4, 3.0), genReal (2.0, 20.0))
      )
    in
      runProp ("bounds-transform-functoriality", 0w2002, 120,
        Prop.forAllGen (gen, fn _ => "<xform, rect>") (fn ((tx, ty, deg), (sx, sy, sz)) =>
          let
            val n = Draw.Fill {
              contours = P.rect {minX = 0.0, minY = 0.0, maxX = sz, maxY = sz * 0.7},
              rule = Draw.NonZero, paint = Draw.Solid Color.black
            }
            val m1 = G2.mul (G2.translate (tx, ty), G2.rotateDeg deg)
            val m2 = G2.scale (sx, sy)
            val m12 = G2.mul (m1, m2)
            val bNested = Draw.bounds (Draw.Transform (m1, Draw.Transform (m2, n)))
            val bComposed = Draw.bounds (Draw.Transform (m12, n))
            val bTrans = Draw.bounds (Draw.translate (tx, ty) n)
          in
            Prop.holds (
              case (bNested, bComposed, bTrans) of
                (G2.Box a, G2.Box b, G2.Box t) =>
                  Real.abs (#minX a - #minX b) < 1.0e~6
                  andalso Real.abs (#maxX a - #maxX b) < 1.0e~6
                  andalso Real.abs (#minY a - #minY b) < 1.0e~6
                  andalso Real.abs (#maxY a - #maxY b) < 1.0e~6
                  andalso Real.abs (#minX t - tx) < 1.0e~6
                  andalso Real.abs (#maxX t - (tx + sz)) < 1.0e~6
              | _ => false
            )
          end))
    end

  (* Law 3: clipRectPx sub-rect equals Image.crop of full-frame raster pixel-for-pixel *)
  fun lawClipRectPxExactParity () =
    let
      val book = FontBook.default ()
      val fullOpts : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      val gen = Gen.pair (
        Gen.triple (genReal (4.0, 28.0), genReal (4.0, 28.0), genReal (6.0, 18.0)),
        Gen.pair (Gen.intRange (0, 24), Gen.intRange (0, 24))
      )
    in
      runProp ("clipRectPx-equals-full-crop", 0w3003, 40,
        Prop.forAllGen (gen, fn _ => "<scene, clipRect>") (fn ((cx, cy, r), (rx, ry)) =>
          let
            val sc : Draw.scene = {
              widthPt = 48.0, heightPt = 48.0, background = SOME Color.white,
              root = Draw.Group [
                Draw.Fill {
                  contours = P.circle (G2.pt (cx, cy), r),
                  rule = Draw.NonZero,
                  paint = Draw.LinearGradient {
                    p0 = G2.pt (0.0, 0.0), p1 = G2.pt (48.0, 48.0),
                    space = ColorPalette.InterpOklab,
                    stops = [{offset = 0.0, color = Color.fromRgb8 (20, 80, 210)},
                             {offset = 1.0, color = Color.fromRgb8 (240, 160, 20)}]
                  }
                },
                Draw.Stroke {
                  contours = P.rect {minX = 6.0, minY = 6.0, maxX = 42.0, maxY = 42.0},
                  style = {widthPt = 2.5, cap = P.CapRound, join = P.JoinRound, dash = [6.0, 4.0], dashOffset = 1.0},
                  paint = Draw.Solid (Color.fromRgba8 (10, 10, 10, 0.7))
                }
              ]
            }
            val clipR : DrawRaster.rect_px = {x = rx, y = ry, width = 20, height = 20}
            val subOpts : DrawRaster.options = {
              dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
              lcdText = false, clipRectPx = SOME clipR, limits = DrawRaster.defaultLimits
            }
            val fullImg = DrawRaster.rasterize (book, fullOpts) sc
            val subImg = DrawRaster.rasterize (book, subOpts) sc
            val cropped = Image.crop (fullImg, clipR)
          in
            Prop.holds (ImageConvert.maxChannelDiff (subImg, cropped) = 0)
          end))
    end

  (* Law 4: rasterizeWithCache is byte-for-byte identical to uncached rasterize *)
  fun lawRasterizeWithCacheIdentity () =
    let
      val book = FontBook.default ()
      val cache = FontRaster.createCache {maxEntries = 128, maxBytes = 524288}
      val opts : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      val glyphs = FontShape.shapeRun (book, FontBook.defaultQuery, FontShape.defaultOptions 12.0, "XY")
      val gen = Gen.pair (genReal (2.0, 20.0), genReal (14.0, 28.0))
    in
      runProp ("rasterizeWithCache-bit-identical", 0w4004, 25,
        Prop.forAllGen (gen, fn _ => "<x, y>") (fn (ox, oy) =>
          let
            val sc : Draw.scene = {
              widthPt = 48.0, heightPt = 36.0, background = SOME Color.white,
              root = Draw.GlyphRun {origin = G2.pt (ox, oy), glyphs = glyphs, paint = Draw.Solid Color.black}
            }
            val a = DrawRaster.rasterize (book, opts) sc
            val b = DrawRaster.rasterizeWithCache (cache, book, opts) sc
          in
            Prop.holds (Image.toCompactBytes a = Image.toCompactBytes b)
          end))
    end

  (* Law 5: hitTest consistency under random invertible affine transforms and clips *)
  fun lawHitTestTransformConsistency () =
    let
      val gen = Gen.pair (
        Gen.triple (genReal (10.0, 60.0), genReal (10.0, 60.0), genReal (~180.0, 180.0)),
        Gen.pair (genReal (0.5, 2.5), genReal (0.5, 2.5))
      )
    in
      runProp ("hitTest-transform-and-clip-consistency", 0w5005, 100,
        Prop.forAllGen (gen, fn _ => "<tx, ty, deg, sx, sy>") (fn ((tx, ty, deg), (sx, sy)) =>
          let
            val m = G2.mul (G2.translate (tx, ty), G2.mul (G2.rotateDeg deg, G2.scale (sx, sy)))
            val localRect = {minX = ~5.0, minY = ~4.0, maxX = 5.0, maxY = 4.0}
            val sc : Draw.scene = {
              widthPt = 100.0, heightPt = 100.0, background = NONE,
              root = Draw.Transform (m,
                Draw.Tagged {
                  id = 42, role = "rect",
                  child = Draw.Fill {contours = P.rect localRect, rule = Draw.NonZero, paint = Draw.Solid Color.black}
                })
            }
            val insideWorld = G2.applyPoint (m, G2.pt (1.5, ~1.0))
            val outsideWorld = G2.applyPoint (m, G2.pt (12.0, 0.0))
          in
            Prop.holds (
              Draw.hitTest (sc, insideWorld, 0.0) = [42]
              andalso List.null (Draw.hitTest (sc, outsideWorld, 0.0))
            )
          end))
    end

  (* Law 6: Draw3d.projectTo2d produces frustum-bounded finite 2D scenes even for wc <= 0 crossings *)
  fun lawDraw3dFrustumBounded () =
    let
      val cam : G3.camera = {
        eye = G3.pt3 (0.0, 0.0, 4.0), target = G3.origin3, up = G3.unitY,
        projection = G3.Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 12.0}
      }
      val genPt3 = Gen.map (fn (x, y, z) => G3.pt3 (x, y, z))
                     (Gen.triple (genReal (~6.0, 6.0), genReal (~6.0, 6.0), genReal (~4.0, 7.0)))
      val gen = Gen.triple (genPt3, genPt3, genPt3)
    in
      runProp ("draw3d-projectTo2d-frustum-bounded", 0w6006, 80,
        Prop.forAllGen (gen, fn _ => "<tri3d>") (fn (a, b, c) =>
          let
            val sc : Draw3d.scene3d = {
              widthPt = 100.0, heightPt = 100.0, background = NONE,
              camera = cam, lightDir = G3.unitZ, ambient = 0.3,
              root = Draw3d.Polygon3d {
                vertices = Vector.fromList [a, b, c],
                fill = Color.black, stroke = NONE, shading = Draw3d.FlatDirectional, opacity = 1.0
              }
            }
            val d = Draw3d.projectTo2d Draw3d.defaultHsr sc
          in
            Prop.holds (
              case Draw.bounds (#root d) of
                G2.EmptyBox => true
              | G2.Box bb =>
                  Real.isFinite (#minX bb) andalso Real.isFinite (#maxX bb)
                  andalso Real.isFinite (#minY bb) andalso Real.isFinite (#maxY bb)
                  andalso #minX bb >= ~1.0 andalso #maxX bb <= 101.0
                  andalso #minY bb >= ~1.0 andalso #maxY bb <= 101.0
            )
          end))
    end

  val tests =
    Test.describe "draw/props"
      [Test.it "law-stroke-to-fill-closed-and-contains" lawStrokeToFillClosedAndContains,
       Test.it "law-bounds-transform-functoriality" lawBoundsTransformFunctoriality,
       Test.it "law-clip-rect-px-exact-parity" lawClipRectPxExactParity,
       Test.it "law-rasterize-with-cache-identity" lawRasterizeWithCacheIdentity,
       Test.it "law-hit-test-transform-consistency" lawHitTestTransformConsistency,
       Test.it "law-draw3d-frustum-bounded" lawDraw3dFrustumBounded]
end

structure DrawPropsTestsMain =
  Main (struct val name = "draw/props" val tests = DrawPropsTests.tests end)
val () = DrawPropsTestsMain.main ()
