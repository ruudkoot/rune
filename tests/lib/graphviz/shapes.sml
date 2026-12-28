(* libraries: test/unit color geom2d geom3d font image draw viz graph graphviz *)
(* Unit tests for GraphShape: complete 58+ shape catalog, detail contours,
   DrawTable integration for record/Mrecord/umlClass, custom DrawPath/Draw.node
   shapes, exact ray-shape boundary clipping, containment, and rasterization. *)
structure GraphShapeTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure S = GraphShape

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testCatalogAndContours () =
    let
      val box = {minX = 10.0, minY = 20.0, maxX = 50.0, maxY = 50.0}
      val sty = DrawPath.defaultStroke
      val fillP = SOME (Draw.Solid (Color.fromRgb8 (230, 240, 250)))
      val strokeP = SOME (Draw.Solid Color.black)
    in
      check ("allNamedShapes has at least 58 shapes and round-trips through fromName/toName",
        List.length S.allNamedShapes >= 58
        andalso List.all (fn (nm, shp) =>
          S.toName shp = nm
          andalso (case S.fromName nm of SOME shp2 => S.toName shp2 = nm | NONE => false))
          S.allNamedShapes);
      check ("standard aliases resolve cleanly",
        (case S.fromName "rect" of SOME s => S.toName s = "box" | NONE => false)
        andalso (case S.fromName "rectangle" of SOME s => S.toName s = "box" | NONE => false)
        andalso (case S.fromName "square" of SOME s => S.toName s = "box" | NONE => false)
        andalso (case S.fromName "oval" of SOME s => S.toName s = "ellipse" | NONE => false)
        andalso (case S.fromName "none" of SOME s => S.toName s = "plaintext" | NONE => false)
        andalso (case S.fromName "polygon" of SOME s => S.toName s = "polygon" | NONE => false)
        andalso not (Option.isSome (S.fromName "no_such_shape")));
      check ("every named shape produces non-empty outerContours and renders validly",
        List.all (fn (nm, shp) =>
          let
            val outer = S.outerContours (shp, box)
            val node = S.render {shape = shp, box = box, fill = fillP, stroke = strokeP, strokeStyle = sty}
            val okBounds =
              if nm = "plaintext" orelse nm = "plain" then
                (case Draw.bounds node of G.EmptyBox => true | _ => false)
              else
                (case Draw.bounds node of
                   G.Box b => (#maxX b - #minX b) > 0.0 andalso (#maxY b - #minY b) > 0.0
                 | G.EmptyBox => false)
          in
            not (List.null outer) andalso okBounds
          end) S.allNamedShapes);
      check ("detailContours non-empty for multi-periphery and compound shapes",
        List.all (fn shp => not (List.null (S.detailContours (shp, box))))
          [S.DoubleCircle, S.DoubleOctagon, S.TripleOctagon, S.MDiamond, S.MSquare,
           S.MCircle, S.Cylinder, S.FlowchartDb, S.Note, S.Tab, S.Folder, S.Box3d,
           S.Component, S.Signature, S.Insulator, S.UmlClass,
           S.Polygon {sides = 6, skew = 0.0, distortion = 0.0, orientationDeg = 0.0, peripheries = 3}])
    end

  fun testRayClippingAndContainment () =
    let
      val cBox = {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 40.0}
      val ctr = G.pt (20.0, 20.0)
      val dHit = S.clipRay {shape = S.Diamond, box = cBox, origin = ctr, dir = G.vec (1.0, 1.0)}
      val cHit = S.clipRay {shape = S.Circle, box = cBox, origin = ctr, dir = G.vec (3.0, 4.0)}
      val eHit = S.clipRay {shape = S.Ellipse, box = {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 20.0},
                            origin = G.pt (20.0, 10.0), dir = G.vec (0.0, ~1.0)}
      val (pSrc, pDst) = S.clipEdge {
        srcShape = S.Circle, srcBox = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0},
        dstShape = S.Diamond, dstBox = {minX = 40.0, minY = 0.0, maxX = 60.0, maxY = 20.0}
      }
      val pSeg = S.clipSegmentToShape {
        shape = S.Plaintext, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0},
        insidePt = G.pt (10.0, 5.0), outsidePt = G.pt (50.0, 5.0)
      }
    in
      check ("diamond diagonal ray hits exact edge |x-20|/20 + |y-20|/20 = 1",
        case dHit of
          SOME p => approx (1.0e~6, Real.abs (#x p - 20.0) / 20.0 + Real.abs (#y p - 20.0) / 20.0, 1.0)
                    andalso approx (1.0e~6, #x p, 30.0) andalso approx (1.0e~6, #y p, 30.0)
        | NONE => false);
      check ("circle ray hits boundary along (3, 4) within Bezier circle accuracy",
        case cHit of
          SOME p => approx (1.0e~2, G.dist (ctr, p), 20.0)
                    andalso approx (1.0e~2, #x p, 32.0) andalso approx (1.0e~2, #y p, 36.0)
        | NONE => false);
      check ("ellipse north ray hits top apex (20, 0)",
        case eHit of
          SOME p => approx (1.0e~6, #x p, 20.0) andalso approx (1.0e~6, #y p, 0.0)
        | NONE => false);
      check ("clipEdge clips both Circle source and Diamond destination accurately",
        approx (1.0e~6, #x pSrc, 20.0) andalso approx (1.0e~6, #y pSrc, 10.0)
        andalso approx (1.0e~6, #x pDst, 40.0) andalso approx (1.0e~6, #y pDst, 10.0));
      check ("plaintext box clips segment cleanly to box boundary",
        approx (1.0e~6, #x pSeg, 20.0) andalso approx (1.0e~6, #y pSeg, 5.0));
      check ("containsPoint distinguishes interior vs corner outside Diamond and Star",
        S.containsPoint (S.Diamond, cBox, G.pt (20.0, 20.0))
        andalso not (S.containsPoint (S.Diamond, cBox, G.pt (2.0, 2.0)))
        andalso S.containsPoint (S.Star, cBox, G.pt (20.0, 20.0))
        andalso not (S.containsPoint (S.Star, cBox, G.pt (2.0, 2.0))))
    end

  fun testTablesAndCustomShapes () =
    let
      val book = FontBook.default ()
      val recRes = S.layoutTableShape {
        shape = S.MRecord, book = book, typeface = FontBook.latinModernPair,
        fontSizePt = 10.0, label = "{Header|<p1>Left|{SubA|SubB}}",
        fill = SOME Color.white, stroke = Color.black, strokeWidthPt = 1.0, textColor = Color.black
      }
      val umlRes = S.layoutTableShape {
        shape = S.UmlClass, book = book, typeface = FontBook.latinModernPair,
        fontSizePt = 10.0, label = "{GraphNode|+ id : int|+ area() : real}",
        fill = SOME Color.white, stroke = Color.black, strokeWidthPt = 1.0, textColor = Color.black
      }
      val cPath = S.customPath (DrawPath.polygon (Vector.fromList [G.pt (0.0, 0.0), G.pt (10.0, 0.0), G.pt (5.0, 10.0)]))
      val scaledBox = {minX = 20.0, minY = 20.0, maxX = 60.0, maxY = 60.0}
      val cNode = S.customNode {
        node = Draw.Fill {contours = DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0},
                          rule = Draw.NonZero, paint = Draw.Solid Color.black},
        contours = DrawPath.rect {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}
      }
      val cHit = S.clipRay {shape = cPath, box = scaledBox, origin = G.pt (40.0, 40.0), dir = G.vec (0.0, 1.0)}
      val renderedCustom = S.render {
        shape = cNode, box = scaledBox, fill = NONE, stroke = NONE, strokeStyle = DrawPath.defaultStroke
      }
      val rasterOpts : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      val img = DrawRaster.rasterize rasterOpts {
        widthPt = 100.0, heightPt = 80.0, background = SOME Color.white,
        root = Draw.Group [
          S.render {
            shape = S.Cylinder, box = {minX = 10.0, minY = 10.0, maxX = 45.0, maxY = 60.0},
            fill = SOME (Draw.Solid (Color.fromRgb8 (230, 240, 255))),
            stroke = SOME (Draw.Solid Color.black),
            strokeStyle = DrawPath.defaultStroke
          },
          Draw.translate (50.0, 10.0) (#node umlRes)
        ]
      }
    in
      check ("MRecord table layout exposes port p1 and positive bounds",
        Option.isSome (List.find (fn (k, _) => k = "p1") (#ports recRes))
        andalso #width (#size recRes) > 20.0 andalso #height (#size recRes) > 20.0);
      check ("UmlClass table layout exposes header and compartment ports",
        Option.isSome (List.find (fn (k, _) => k = "header") (#ports umlRes))
        andalso Option.isSome (List.find (fn (k, _) => k = "compartment1") (#ports umlRes))
        andalso Option.isSome (List.find (fn (k, _) => k = "compartment2") (#ports umlRes)));
      check ("customPath scales to target box and clips downward ray at maxY = 60",
        case cHit of SOME p => approx (1.0e~6, #x p, 40.0) andalso approx (1.0e~6, #y p, 60.0) | NONE => false);
      check ("customNode transforms Draw.node cleanly to target box",
        case Draw.bounds renderedCustom of
          G.Box b => approx (1.0e~6, #minX b, 20.0) andalso approx (1.0e~6, #maxY b, 60.0)
        | G.EmptyBox => false);
      check ("shape + table scene rasterizes to non-empty image",
        Image.width img = 100 andalso Image.height img = 80)
    end

  fun testHardeningAndEdgeCases () =
    let
      val nan = Real.posInf - Real.posInf
      val box = {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 40.0}
      val badBox = {minX = nan, minY = 0.0, maxX = 40.0, maxY = 40.0}

      (* Polygon sides DoS cap + non-finite skew/distortion/orientation sanitization *)
      val hugePoly = S.Polygon {
        sides = 100000000,
        peripheries = 1,
        orientationDeg = nan,
        skew = Real.posInf,
        distortion = nan
      }
      val hugeContours = S.outerContours (hugePoly, box)
      val hugeSegCount =
        List.foldl (fn (c, a) => a + List.length c) 0 hugeContours

      (* Non-finite box/point/dir and huge-coordinate norm safety *)
      val hitBadBox = S.clipRay {shape = S.Box, box = badBox, origin = G.pt (20.0, 20.0), dir = G.vec (1.0, 0.0)}
      val hitBadDir = S.clipRay {shape = S.Ellipse, box = box, origin = G.pt (20.0, 20.0), dir = G.vec (nan, 1.0)}
      val hitHugeDir = S.clipRay {shape = S.Box, box = box, origin = G.pt (20.0, 20.0), dir = G.vec (1.0e250, 0.0)}
      val (ce0, ce1) = S.clipEdge {srcShape = S.Box, srcBox = badBox, dstShape = S.Box, dstBox = box}
      val cs0 = S.clipSegmentToShape {
        shape = S.Circle, box = box, insidePt = G.pt (nan, 0.0), outsidePt = G.pt (100.0, 20.0)
      }

      (* Skewed polygon containment outside rawBox horizontal span *)
      val skewedPoly = S.Polygon {
        sides = 4, peripheries = 1, orientationDeg = 45.0, skew = 0.8, distortion = 0.0
      }
      val skewedHit = S.containsPoint (skewedPoly, box, G.pt (41.0, 8.0))
      val badBoxContains = S.containsPoint (S.Box, badBox, G.pt (20.0, 20.0))

      (* stripOuterBraces on "{a}|{b}" must preserve both port groups without unbalancing braces *)
      val book = FontBook.default ()
      val braceRec = S.layoutTableShape {
        shape = S.Record, book = book, typeface = FontBook.latinModernPair,
        fontSizePt = 10.0, label = "{<pA>A}|{<pB>B}",
        fill = SOME Color.white, stroke = Color.black, strokeWidthPt = 1.0, textColor = Color.black
      }
    in
      check ("huge Polygon sides is capped and non-finite polygon params stay finite",
        hugeSegCount > 0 andalso hugeSegCount <= 4096);
      check ("non-finite clipRay/clipEdge/clipSegmentToShape inputs stay safe and finite",
        (case hitBadBox of NONE => true | SOME _ => false)
        andalso (case hitBadDir of NONE => true | SOME _ => false)
        andalso (case hitHugeDir of SOME p => approx (1.0e~6, #x p, 40.0) andalso approx (1.0e~6, #y p, 20.0) | NONE => false)
        andalso G.isFinitePoint ce0 andalso G.isFinitePoint ce1
        andalso G.isFinitePoint cs0);
      check ("containsPoint handles skewed polygons extending past rawBox and rejects non-finite boxes",
        skewedHit andalso not badBoxContains);
      check ("record label '{<pA>A}|{<pB>B}' preserves both brace groups and ports",
        Option.isSome (List.find (fn (k, _) => k = "pA") (#ports braceRec))
        andalso Option.isSome (List.find (fn (k, _) => k = "pB") (#ports braceRec)))
    end

  val tests =
    Test.describe "graphviz/shapes"
      [Test.it "catalog-and-contours" testCatalogAndContours,
       Test.it "ray-clipping-and-containment" testRayClippingAndContainment,
       Test.it "tables-and-custom-shapes" testTablesAndCustomShapes,
       Test.it "hardening-and-edge-cases" testHardeningAndEdgeCases]
end

structure GraphShapeTestsMain =
  Main (struct val name = "graphviz/shapes" val tests = GraphShapeTests.tests end)
val () = GraphShapeTestsMain.main ()
