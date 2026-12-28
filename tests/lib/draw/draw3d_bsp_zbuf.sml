(* libraries: test/unit color geom2d geom3d image font draw *)
(* Unit tests for Draw3d (M10): Perspective/Orthographic/Isometric projections,
   BspExactVector resolving cyclic 3-triangle Penrose/Escher overlap and
   penetrating orthogonal quads, 3D polyline piercing a polygon, near-plane
   frustum clipping (wc <= 0), Tagged3d -> Draw.Tagged hit-testing preservation,
   shading modes (Unlit, FlatDirectional, HemisphereSmooth, ShadedWireframe),
   Billboard3d math labels, and rasterizeZBuffer agreement with BspExactVector. *)
structure Draw3dBspZbufTests =
struct
  val check = Expect.that
  structure G2 = Geom2d
  structure G3 = Geom3d

  val opts72 : DrawRaster.options = {
    dpi = 72.0,
    tolerancePx = 0.05,
    hintText = FontRaster.HintNone,
    lcdText = false,
    clipRectPx = NONE,
    limits = DrawRaster.defaultLimits
  }

  fun dominantChannel (img : Image.t, x : int, y : int) : string =
    let
      val (r, g, b, _) = Image.getRgba8 (img, x, y)
      val ri = Word8.toInt r; val gi = Word8.toInt g; val bi = Word8.toInt b
    in
      if ri > gi + 60 andalso ri > bi + 60 then "R"
      else if gi > ri + 60 andalso gi > bi + 60 then "G"
      else if bi > ri + 60 andalso bi > gi + 60 then "B"
      else if ri > 230 andalso gi > 230 andalso bi > 230 then "W"
      else "OTHER"
    end

  (* Cyclic 3-triangle overlap (Penrose/Escher cycle):
     Camera looks from +Z toward origin (Orthographic [-2, 2]^2).
     T_red   covers left-bottom & top-left:   high at top-left (-0.7, 0.7, +0.5), low at bottom (0.0, -0.9, -0.5)
     T_green covers top & right:              high at right (0.8, -0.1, +0.5), low at top-left (-0.7, 0.7, -0.5)
     T_blue  covers bottom & right-bottom:    high at bottom (0.0, -0.9, +0.5), low at right (0.8, -0.1, -0.5)
     Thus:
       - Near (-0.35, 0.35): Red > Green
       - Near ( 0.40, 0.00): Green > Blue
       - Near ( 0.00, -0.45): Blue > Red
     No unsplit painter's ordering of the 3 triangles can satisfy all three! *)
  fun testCyclicOverlapBspAndZBuffer () =
    let
      val cam : G3.camera = {
        eye = G3.pt3 (0.0, 0.0, 5.0),
        target = G3.origin3,
        up = G3.unitY,
        projection = G3.Orthographic {left = ~1.5, right = 1.5, bottom = ~1.5, top = 1.5, near = 0.5, far = 20.0}
      }
      val red = Color.fromRgb8 (240, 30, 30)
      val green = Color.fromRgb8 (30, 210, 40)
      val blue = Color.fromRgb8 (30, 70, 240)

      val tRed = Draw3d.Polygon3d {
        vertices = Vector.fromList [
          G3.pt3 (~1.0, 0.9, 0.6),
          G3.pt3 (0.2, 0.7, 0.4),
          G3.pt3 (~0.1, ~1.0, ~0.6)
        ],
        fill = red, stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
      }
      val tGreen = Draw3d.Polygon3d {
        vertices = Vector.fromList [
          G3.pt3 (1.1, 0.2, 0.6),
          G3.pt3 (0.4, ~0.6, 0.4),
          G3.pt3 (~0.9, 0.8, ~0.6)
        ],
        fill = green, stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
      }
      val tBlue = Draw3d.Polygon3d {
        vertices = Vector.fromList [
          G3.pt3 (~0.3, ~1.0, 0.6),
          G3.pt3 (~0.7, ~0.4, 0.4),
          G3.pt3 (1.0, 0.0, ~0.6)
        ],
        fill = blue, stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
      }

      val sc : Draw3d.scene3d = {
        widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
        camera = cam, lightDir = G3.unitZ, ambient = 1.0,
        root = Draw3d.Group3d [tRed, tGreen, tBlue]
      }

      val bspScene = Draw3d.projectTo2d Draw3d.defaultHsr sc
      val bspImg = DrawRaster.rasterize opts72 bspScene
      val zbufImg = Draw3d.rasterizeZBuffer {dpi = 72.0, supersample = 2} sc

      val vp = G3.viewProjMatrix cam
      val vport : G2.box = {minX = 0.0, minY = 0.0, maxX = 120.0, maxY = 120.0}
      fun pxOf (x, y) =
        case G3.projectPoint (vp, vport) (G3.pt3 (x, y, 0.0)) of
          SOME (q, _) => (Real.round (#x q), Real.round (#y q))
        | NONE => (60, 60)

      (* Probe inside each of the three cyclic pairwise overlap zones *)
      val (rgX, rgY) = pxOf (~0.40, 0.55)  (* Red over Green *)
      val (gbX, gbY) = pxOf (0.55, ~0.10)  (* Green over Blue *)
      val (brX, brY) = pxOf (~0.15, ~0.55) (* Blue over Red *)
    in
      check ("BspExactVector resolves cyclic 3-triangle overlap: R>G, G>B, B>R",
             dominantChannel (bspImg, rgX, rgY) = "R"
             andalso dominantChannel (bspImg, gbX, gbY) = "G"
             andalso dominantChannel (bspImg, brX, brY) = "B");
      check ("rasterizeZBuffer agrees with BspExactVector on all 3 cyclic overlaps",
             dominantChannel (zbufImg, rgX, rgY) = "R"
             andalso dominantChannel (zbufImg, gbX, gbY) = "G"
             andalso dominantChannel (zbufImg, brX, brY) = "B")
    end

  (* Two mutually intersecting (penetrating) tilted quads forming an X *)
  fun testPenetratingQuadsAndPiercingLine () =
    let
      val cam : G3.camera = {
        eye = G3.pt3 (0.0, 0.0, 5.0),
        target = G3.origin3,
        up = G3.unitY,
        projection = G3.Perspective {fovYRad = Math.pi / 3.0, aspect = 1.0, near = 0.5, far = 20.0}
      }
      (* Quad A slopes forward on left (x<0 => z>0) and back on right (x>0 => z<0) *)
      val quadA = Draw3d.Polygon3d {
        vertices = Vector.fromList [
          G3.pt3 (~1.0, ~0.8, 0.8), G3.pt3 (1.0, ~0.8, ~0.8),
          G3.pt3 (1.0, 0.8, ~0.8), G3.pt3 (~1.0, 0.8, 0.8)
        ],
        fill = Color.fromRgb8 (230, 40, 40), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
      }
      (* Quad B slopes forward on right (x>0 => z>0) and back on left (x<0 => z<0) *)
      val quadB = Draw3d.Polygon3d {
        vertices = Vector.fromList [
          G3.pt3 (~1.0, ~0.8, ~0.8), G3.pt3 (1.0, ~0.8, 0.8),
          G3.pt3 (1.0, 0.8, 0.8), G3.pt3 (~1.0, 0.8, ~0.8)
        ],
        fill = Color.fromRgb8 (30, 80, 235), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
      }
      val sc : Draw3d.scene3d = {
        widthPt = 100.0, heightPt = 100.0, background = SOME Color.white,
        camera = cam, lightDir = G3.unitZ, ambient = 1.0,
        root = Draw3d.Group3d [quadA, quadB]
      }
      val bspImg = DrawRaster.rasterize opts72 (Draw3d.projectTo2d Draw3d.defaultHsr sc)
      val zbufImg = Draw3d.rasterizeZBuffer {dpi = 72.0, supersample = 2} sc

      (* 3D polyline piercing a flat Z=0 square from (x=-0.5, z=+1) to (x=+0.5, z=-1) *)
      val planeSq = Draw3d.Polygon3d {
        vertices = Vector.fromList [
          G3.pt3 (~1.0, ~1.0, 0.0), G3.pt3 (1.0, ~1.0, 0.0),
          G3.pt3 (1.0, 1.0, 0.0), G3.pt3 (~1.0, 1.0, 0.0)
        ],
        fill = Color.fromRgb8 (230, 40, 40), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
      }
      val pierceLine = Draw3d.Polyline3d {
        points = Vector.fromList [G3.pt3 (~0.6, 0.0, 1.0), G3.pt3 (0.6, 0.0, ~1.0)],
        color = Color.fromRgb8 (20, 220, 40), widthPt = 8.0, dash = []
      }
      val scPierce : Draw3d.scene3d = {
        widthPt = 100.0, heightPt = 100.0, background = SOME Color.white,
        camera = cam, lightDir = G3.unitZ, ambient = 1.0,
        root = Draw3d.Group3d [planeSq, pierceLine]
      }
      val pBspImg = DrawRaster.rasterize opts72 (Draw3d.projectTo2d Draw3d.defaultHsr scPierce)
    in
      check ("BspExactVector splits penetrating X-quads: Red on left (x=35), Blue on right (x=65)",
             dominantChannel (bspImg, 35, 50) = "R" andalso dominantChannel (bspImg, 65, 50) = "B");
      check ("rasterizeZBuffer matches BspExactVector on penetrating X-quads",
             dominantChannel (zbufImg, 35, 50) = "R" andalso dominantChannel (zbufImg, 65, 50) = "B");
      check ("BspExactVector splits piercing 3D line: green visible on front left, occluded on back right",
             dominantChannel (pBspImg, 35, 50) = "G" andalso dominantChannel (pBspImg, 65, 50) = "R")
    end

  fun testFrustumClipTaggedShadingAndBillboards () =
    let
      val book = FontBook.default ()
      val cam : G3.camera = {
        eye = G3.pt3 (0.0, 0.0, 4.0),
        target = G3.origin3,
        up = G3.unitY,
        projection = G3.Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 20.0}
      }
      (* Triangle crossing strictly behind camera eye (z = 6.0 => wc < 0!) into view (z = 0.0) *)
      val crossingTri = Draw3d.Polygon3d {
        vertices = Vector.fromList [
          G3.pt3 (0.0, 0.0, 6.0),
          G3.pt3 (~1.0, ~1.0, 0.0),
          G3.pt3 (1.0, ~1.0, 0.0)
        ],
        fill = Color.fromRgb8 (40, 120, 220), stroke = NONE, shading = Draw3d.Unlit, opacity = 1.0
      }
      val scClip : Draw3d.scene3d = {
        widthPt = 100.0, heightPt = 100.0, background = SOME Color.white,
        camera = cam, lightDir = G3.unitZ, ambient = 0.3, root = crossingTri
      }
      val dClip = Draw3d.projectTo2d Draw3d.defaultHsr scClip
      val clipBoundsOk =
        case Draw.bounds (#root dClip) of
          G2.Box b => #minX b >= ~0.5 andalso #maxX b <= 100.5
                      andalso #minY b >= ~0.5 andalso #maxY b <= 100.5
        | G2.EmptyBox => false
      val zClip = Draw3d.rasterizeZBuffer {dpi = 72.0, supersample = 1} scClip

      (* Tagged3d preservation -> Draw.hitTest returns front tag first *)
      val scTag : Draw3d.scene3d = {
        widthPt = 100.0, heightPt = 100.0, background = SOME Color.white,
        camera = cam, lightDir = G3.unitZ, ambient = 0.3,
        root = Draw3d.Group3d [
          Draw3d.Tagged3d {
            id = 101, role = "back",
            child = Draw3d.Polygon3d {
              vertices = Vector.fromList [
                G3.pt3 (~1.5, ~1.5, ~1.0), G3.pt3 (1.5, ~1.5, ~1.0),
                G3.pt3 (1.5, 1.5, ~1.0), G3.pt3 (~1.5, 1.5, ~1.0)
              ],
              fill = Color.fromRgb8 (200, 50, 50), stroke = NONE, shading = Draw3d.FlatDirectional, opacity = 1.0
            }
          },
          Draw3d.Tagged3d {
            id = 202, role = "front",
            child = Draw3d.Polygon3d {
              vertices = Vector.fromList [
                G3.pt3 (~0.5, ~0.5, 0.5), G3.pt3 (0.5, ~0.5, 0.5),
                G3.pt3 (0.5, 0.5, 0.5), G3.pt3 (~0.5, 0.5, 0.5)
              ],
              fill = Color.fromRgb8 (50, 200, 50), stroke = NONE, shading = Draw3d.FlatDirectional, opacity = 1.0
            }
          }
        ]
      }
      val dTag = Draw3d.projectTo2d Draw3d.defaultHsr scTag
      val hitCenter = Draw.hitTest (dTag, G2.pt (50.0, 50.0), 0.5)
      val hitOuter = Draw.hitTest (dTag, G2.pt (38.0, 50.0), 0.5)

      (* Shading + Mesh3d + ShadedWireframe + Points3d + Arrows3d + Billboard3d *)
      val mBox = FontMath.typeset (book, {
        typeface = FontBook.latinModernPair, sizePt = 12.0, style = FontMath.TextStyle
      }) "z=x^2"
      val isoCam = G3.orbitCamera {
        target = G3.origin3, distance = 6.0, azimuthDeg = 35.0, elevationDeg = 28.0,
        projection = G3.Isometric {scale = 2.5, aspect = 1.0, near = 0.5, far = 30.0}
      }
      val mesh = Draw3d.Mesh3d {
        vertices = Vector.fromList [
          G3.pt3 (~1.0, ~1.0, 0.0), G3.pt3 (1.0, ~1.0, 0.0),
          G3.pt3 (1.0, 1.0, 0.0), G3.pt3 (~1.0, 1.0, 0.0),
          G3.pt3 (0.0, 0.0, 1.2)
        ],
        normals = SOME (Vector.fromList [
          G3.normalize3 (G3.vec3 (~1.0, ~1.0, 1.0)),
          G3.normalize3 (G3.vec3 (1.0, ~1.0, 1.0)),
          G3.normalize3 (G3.vec3 (1.0, 1.0, 1.0)),
          G3.normalize3 (G3.vec3 (~1.0, 1.0, 1.0)),
          G3.unitZ
        ]),
        colors = Vector.fromList [
          Color.fromRgb8 (220, 80, 60), Color.fromRgb8 (60, 180, 90),
          Color.fromRgb8 (60, 100, 220), Color.fromRgb8 (220, 190, 50),
          Color.white
        ],
        triangles = Vector.fromList [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)],
        shading = Draw3d.ShadedWireframe {wireColor = Color.black, wireWidthPt = 1.0},
        opacity = 1.0
      }
      val scFull : Draw3d.scene3d = {
        widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
        camera = isoCam, lightDir = G3.normalize3 (G3.vec3 (1.0, 0.5, 1.5)), ambient = 0.25,
        root = Draw3d.Group3d [
          mesh,
          Draw3d.Arrows3d {
            arrows = Vector.fromList [{origin = G3.pt3 (0.0, 0.0, 1.2), dir = G3.vec3 (0.0, 0.0, 0.8), color = Color.fromRgb8 (180, 0, 0)}],
            widthPt = 1.5, headSizePt = 5.0
          },
          Draw3d.Points3d {points = Vector.fromList [(G3.pt3 (0.0, 0.0, 2.0), Color.black, 2.5)]},
          Draw3d.Billboard3d {
            anchor = G3.pt3 (0.0, 0.0, 2.1), offsetPt = G2.vec (4.0, ~4.0),
            node = Draw.Math {origin = G2.origin, mathBox = mBox, paint = Draw.Solid Color.black}
          }
        ]
      }
      val imgIsoBsp = DrawRaster.rasterize opts72 (Draw3d.projectTo2d Draw3d.defaultHsr scFull)
      val imgIsoZ = Draw3d.rasterizeZBuffer {dpi = 72.0, supersample = 2} scFull
      fun nonWhiteCount img =
        Image.foldPixels (fn (_, _, (r, g, b, _), n) =>
          if r < 0.95 orelse g < 0.95 orelse b < 0.95 then n + 1 else n) 0 img
    in
      check ("near-plane crossing triangle clips cleanly inside [0,100]^2 with zero inverted-W explosion",
             clipBoundsOk andalso nonWhiteCount zClip > 100);
      check ("Tagged3d propagates to Draw.Tagged with front tag 202 before back tag 101",
             hitCenter = [202, 101] andalso hitOuter = [101]);
      check ("Isometric Mesh3d + ShadedWireframe + Arrows3d + Points3d + Billboard3d renders cleanly in BSP and Z-buffer",
             nonWhiteCount imgIsoBsp > 1000 andalso nonWhiteCount imgIsoZ > 1000)
    end

  fun testNonUniformScaleNormalTransform () =
    let
      (* Flat surface in XY plane tilted 45 deg in XZ: normal (1, 0, 1)/sqrt(2).
         Scaling X by 10x flattens the slope in world space, so the true surface
         normal approaches +Z (0.1, 0, 1)/sqrt(1.01) instead of tilting toward +X! *)
      val cam : G3.camera = {
        eye = G3.pt3 (0.0, 0.0, 6.0), target = G3.origin3, up = G3.unitY,
        projection = G3.Orthographic {left = ~2.0, right = 2.0, bottom = ~2.0, top = 2.0, near = 0.5, far = 20.0}
      }
      val nTilt = G3.normalize3 (G3.vec3 (1.0, 0.0, 1.0))
      val mesh = Draw3d.Mesh3d {
        vertices = Vector.fromList [
          G3.pt3 (~0.2, ~1.5, 0.2), G3.pt3 (0.2, ~1.5, ~0.2),
          G3.pt3 (0.2, 1.5, ~0.2), G3.pt3 (~0.2, 1.5, 0.2)
        ],
        normals = SOME (Vector.fromList [nTilt, nTilt, nTilt, nTilt]),
        colors = Vector.fromList [Color.white],
        triangles = Vector.fromList [(0, 1, 2), (0, 2, 3)],
        shading = Draw3d.HemisphereSmooth,
        opacity = 1.0
      }
      (* Light from +Z: cofactor-transformed normal aligns almost directly with +Z (very bright),
         whereas raw M*n would tilt to (10,0,1) nearly perpendicular to +Z (much darker)! *)
      val sc : Draw3d.scene3d = {
        widthPt = 40.0, heightPt = 40.0, background = SOME Color.black,
        camera = cam, lightDir = G3.unitZ, ambient = 0.0,
        root = Draw3d.Transform3d (G3.scale4 (10.0, 1.0, 1.0), mesh)
      }
      val zImg = Draw3d.rasterizeZBuffer {dpi = 72.0, supersample = 1} sc
      val (rPx, _, _, _) = Image.getRgba8 (zImg, 20, 20)
    in
      check ("non-uniform scale4 (10,1,1) uses inverse-transpose normal (bright under +Z light)",
             Word8.toInt rPx > 210)
    end

  val tests =
    Test.describe "draw/draw3d_bsp_zbuf"
      [Test.it "cyclic-overlap-bsp-and-zbuffer" testCyclicOverlapBspAndZBuffer,
       Test.it "penetrating-quads-and-piercing-line" testPenetratingQuadsAndPiercingLine,
       Test.it "frustum-clip-tagged-shading-and-billboards" testFrustumClipTaggedShadingAndBillboards,
       Test.it "non-uniform-scale-normal-transform" testNonUniformScaleNormalTransform]
end

structure Draw3dBspZbufTestsMain =
  Main (struct val name = "draw/draw3d_bsp_zbuf" val tests = Draw3dBspZbufTests.tests end)
val () = Draw3dBspZbufTestsMain.main ()
