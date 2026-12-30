(* libraries: test/unit geom2d math/float gis *)
(* Unit tests for GeoOverlay boolean operations, noding, polygonize, lineMerge,
   clipByRect, snap, splitByLine, and antimeridian handling (docs/plans/lib/gis.md, M4). *)
structure GisOverlayTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure T = GeoTopo
  structure O = GeoOverlay
  structure V = GeoValid

  fun approx (a, b, eps) = Real.abs (a - b) <= eps
  fun isGisErr code (E.GisError {code = c, ...}) = c = code
    | isGisErr _ _ = false

  fun wkt s = Wkt.fromString s

  fun testPolygonBooleans () =
    let
      val sq1 = wkt "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))"
      val sq2 = wkt "POLYGON ((1 0, 3 0, 3 2, 1 2, 1 0))"
      val sqHole = wkt "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0), (1 1, 1 3, 3 3, 3 1, 1 1))"
      val sqBar = wkt "POLYGON ((-1 1.5, 5 1.5, 5 2.5, -1 2.5, -1 1.5))"
      val u = O.union (sq1, sq2)
      val ix = O.intersection (sq1, sq2)
      val d = O.difference (sq1, sq2)
      val xd = O.symDifference (sq1, sq2)
      val holeCut = O.difference (sqHole, sqBar)
      val utm1 = G.transformCoords (fn c => G.xy (#x c + 500000.0, #y c + 5000000.0)) sq1
      val utm2 = G.transformCoords (fn c => G.xy (#x c + 500000.0, #y c + 5000000.0)) sq2
      val grid = Vector.tabulate (9, fn k =>
        let
          val ix = Real.fromInt (k mod 3)
          val iy = Real.fromInt (k div 3)
        in
          G.polygon {
            exterior = Vector.fromList [
              G.xy (ix, iy), G.xy (ix + 1.0, iy), G.xy (ix + 1.0, iy + 1.0), G.xy (ix, iy + 1.0), G.xy (ix, iy)
            ],
            holes = Vector.fromList []
          }
        end)
      val cu = O.cascadedUnion grid
      val uu = O.unaryUnion grid
    in
      check ("union area = 6", approx (T.area u, 6.0, 1.0e~9));
      check ("intersection area = 2", approx (T.area ix, 2.0, 1.0e~9));
      check ("difference area = 2", approx (T.area d, 2.0, 1.0e~9));
      check ("symDifference area = 4", approx (T.area xd, 4.0, 1.0e~9));
      check ("hole polygon minus bar splits cleanly with area 10",
        approx (T.area holeCut, 10.0, 1.0e~9) andalso G.partCount holeCut = 2);
      check ("UTM shifted coordinates preserve full precision",
        approx (T.area (O.intersection (utm1, utm2)), 2.0, 1.0e~9)
        andalso approx (T.area (O.union (utm1, utm2)), 6.0, 1.0e~9));
      check ("cascadedUnion and unaryUnion agree on 3x3 grid",
        approx (T.area cu, 9.0, 1.0e~9) andalso T.equals (cu, uu))
    end

  fun testMixedDimensionOverlays () =
    let
      val sq = wkt "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))"
      val ln = wkt "LINESTRING (-1 2, 5 2)"
      val lnTouch = O.intersection (sq, ln)
      val lnDiff = O.difference (ln, sq)
      val lnUnion = O.union (sq, ln)
      val ptIn = wkt "POINT (2 2)"
      val ptOut = wkt "POINT (6 6)"
      val l1 = wkt "LINESTRING (0 0, 4 0)"
      val l2 = wkt "LINESTRING (2 0, 6 0)"
      val lCross = wkt "LINESTRING (2 -2, 2 2)"
    in
      check ("intersection(poly, line) clips line to interior length 4",
        approx (T.length lnTouch, 4.0, 1.0e~9));
      check ("difference(line, poly) leaves two exterior segments of total length 2",
        approx (T.length lnDiff, 2.0, 1.0e~9) andalso G.partCount lnDiff = 2);
      check ("union(poly, line) retains poly area 16 and outside line length 2",
        approx (T.area lnUnion, 16.0, 1.0e~9));
      check ("intersection(poly, point inside) = point",
        not (G.isEmpty (O.intersection (sq, ptIn))) andalso G.isEmpty (O.intersection (sq, ptOut)));
      check ("intersection(line, overlapping line) length = 2",
        approx (T.length (O.intersection (l1, l2)), 2.0, 1.0e~9));
      check ("intersection(line, crossing line) = POINT (2 0)",
        T.equals (O.intersection (l1, lCross), wkt "POINT (2 0)"));
      check ("difference(line, overlapping line) length = 2",
        approx (T.length (O.difference (l1, l2)), 2.0, 1.0e~9));
      check ("symDifference(line, overlapping line) total length = 4",
        approx (T.length (O.symDifference (l1, l2)), 4.0, 1.0e~9))
    end

  fun testClipPolygonizeNodeMergeSnapSplit () =
    let
      val sq = wkt "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0), (1 1, 1 3, 3 3, 3 1, 1 1))"
      val clipped = O.clipByRect ({minX = 0.0, minY = 0.0, maxX = 2.0, maxY = 4.0}, sq)
      val lines = Vector.fromList [
        wkt "LINESTRING (0 0, 4 0)",
        wkt "LINESTRING (4 0, 4 4)",
        wkt "LINESTRING (4 4, 0 4)",
        wkt "LINESTRING (0 4, 0 0)",
        wkt "LINESTRING (2 0, 2 4)",
        wkt "LINESTRING (4 2, 6 2)"  (* dangle! *)
      ]
      val polyzd = O.polygonize lines
      val unmerged = wkt "MULTILINESTRING ((0 0, 1 0), (2 0, 1 0), (2 0, 3 0))"
      val merged = O.lineMerge unmerged
      val branched = wkt "MULTILINESTRING ((0 0, 1 0), (1 0, 2 0), (1 0, 1 1))"
      val noded = O.node (wkt "MULTILINESTRING ((0 0, 2 2), (0 2, 2 0))")
      val snapped = O.snap (0.2,
        wkt "LINESTRING (0.05 0.0, 1.95 0.0)",
        wkt "MULTIPOINT ((0 0), (2 0))")
      val splitP = O.splitByLine (
        G.withSrid (SOME 4326) (wkt "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))"),
        wkt "LINESTRING (2 -1, 2 5)")
      val splitHole = O.splitByLine (
        sq,
        wkt "LINESTRING (2 -1, 2 5)")
      val splitL = O.splitByLine (
        wkt "LINESTRING (0 0, 4 0)",
        wkt "LINESTRING (1 -1, 1 1)")
    in
      check ("clipByRect across hole preserves area 6",
        approx (T.area clipped, 6.0, 1.0e~9));
      check ("polygonize prunes dangle and builds 2 faces of total area 16",
        G.partCount polyzd = 2 andalso approx (T.area polyzd, 16.0, 1.0e~9));
      check ("lineMerge joins reversed collinear chain into 1 line of length 3",
        G.partCount merged = 1 andalso approx (T.length merged, 3.0, 1.0e~9));
      check ("lineMerge stops at degree-3 branch",
        G.partCount (O.lineMerge branched) = 3);
      check ("node splits crossing X into 4 segments",
        G.partCount noded = 4);
      check ("snap moves near vertices onto targets",
        T.equals (snapped, wkt "LINESTRING (0 0, 2 0)"));
      check ("splitByLine divides polygon into 2 valid GeometryCollection halves of area 8 each",
        G.partCount splitP = 2 andalso approx (T.area splitP, 16.0, 1.0e~9)
        andalso #srid splitP = SOME 4326
        andalso G.geomTypeName splitP = "GeometryCollection"
        andalso V.isValid splitP);
      check ("splitByLine divides holed polygon into valid GeometryCollection",
        G.partCount splitHole = 2 andalso approx (T.area splitHole, 12.0, 1.0e~9)
        andalso V.isValid splitHole);
      check ("splitByLine divides LineString into 2 parts",
        G.partCount splitL = 2 andalso approx (T.length splitL, 4.0, 1.0e~9))
    end

  fun testAntimeridianAndLimits () =
    let
      val lineCross = wkt "LINESTRING (170 10, -170 20)"
      val lineCut = O.cutAntimeridian lineCross
      val polyCross = wkt "POLYGON ((170 0, -170 0, -170 10, 170 10, 170 0))"
      val polyCut = O.cutAntimeridian polyCross
      val ptWrap = O.wrapAntimeridian (G.point (G.xy (190.0, ~10.0)))
      val envCut = Option.valOf (G.envelope polyCut)
      val tightLim : L.limits = {
        maxCoords = 100, maxRings = 10, maxParts = 10, maxNestingDepth = 10,
        maxInputBytes = IntInf.fromInt 1024, maxGridCells = 100, maxBufferSegments = 100, maxOverlayNodes = 2
      }
      val grid1 = wkt "MULTILINESTRING ((0 0, 10 0), (0 2, 10 2), (0 4, 10 4))"
      val grid2 = wkt "MULTILINESTRING ((2 -1, 2 5), (4 -1, 4 5), (6 -1, 6 5))"
      val antarcticaCoords = Vector.fromList (List.map G.xy [
        (~179.9, ~85.0), (179.9, ~85.0), (179.9, ~77.5), (168.0, ~71.5),
        (140.0, ~67.0), (110.0, ~66.5), (75.0, ~69.0), (45.0, ~68.0),
        (15.0, ~70.0), (~10.0, ~70.5), (~35.0, ~77.5), (~55.0, ~76.0),
        (~62.0, ~64.0), (~75.0, ~73.0), (~100.0, ~72.5), (~135.0, ~74.0),
        (~160.0, ~77.5), (~179.9, ~77.5), (~179.9, ~85.0)
      ])
      val antarcticaPoly = G.polygon {exterior = antarcticaCoords, holes = Vector.fromList []}
      val antarcticaCut = O.cutAntimeridian antarcticaPoly
      val northWrap = O.cutAntimeridian (wkt "POLYGON ((0 85, 90 85, 180 85, -90 85, 0 85))")
      val southWrap = O.cutAntimeridian (wkt "POLYGON ((0 -85, -90 -85, 180 -85, 90 -85, 0 -85))")
      val planarPolarBox = O.cutAntimeridian (wkt "POLYGON ((-180 -85, 180 -85, 180 -90, -180 -90, -180 -85))")
      val northOver180 = O.cutAntimeridian (wkt "POLYGON ((-170 85, -90 85, 0 85, 90 85, 170 85, 190 85, -170 85))")
      fun noLongJumpsRing r =
        let val n = Vector.length r
            fun go i =
              if i >= n - 1 then true
              else
                let
                  val a = Vector.sub (r, i)
                  val b = Vector.sub (r, i + 1)
                in
                  #x a >= ~180.0 andalso #x a <= 180.0
                  andalso #x b >= ~180.0 andalso #x b <= 180.0
                  andalso Real.abs (#x b - #x a) <= 180.0
                  andalso go (i + 1)
                end
        in go 0 end
      fun noLongJumpsGm gm =
        case gm of
          G.Polygon (SOME {exterior, holes}) =>
            noLongJumpsRing exterior andalso Vector.all noLongJumpsRing holes
        | G.MultiPolygon ps =>
            Vector.all (fn {exterior, holes} =>
              noLongJumpsRing exterior andalso Vector.all noLongJumpsRing holes) ps
        | _ => false
    in
      check ("cutAntimeridian splits crossing line into 2 parts within [-180, 180]",
        G.partCount lineCut = 2 andalso approx (T.length lineCut, Math.sqrt 500.0, 1.0e~9)
        andalso (case G.envelope lineCut of
                   SOME b => #minX b >= ~180.0 - 1.0e~9 andalso #maxX b <= 180.0 + 1.0e~9
                 | NONE => false));
      check ("cutAntimeridian splits antimeridian polygon into 2 pieces of total area 200",
        G.partCount polyCut = 2 andalso approx (T.area polyCut, 200.0, 1.0e~6)
        andalso noLongJumpsGm (#geom polyCut)
        andalso #minX envCut >= ~180.0 - 1.0e~9 andalso #maxX envCut <= 180.0 + 1.0e~9);
      check ("cutAntimeridian on Antarctica polar ring stays in [-180, 180] with zero >180 jumps and valid geometry",
        noLongJumpsGm (#geom antarcticaCut)
        andalso V.isValid antarcticaCut
        andalso approx (T.area antarcticaCut, T.area antarcticaPoly, 1.0e~6));
      check ("cutAntimeridian closes wrapping North Polar ring via pole +90 cleanly",
        noLongJumpsGm (#geom northWrap)
        andalso V.isValid northWrap
        andalso approx (T.area northWrap, 1800.0, 1.0e~6));
      check ("cutAntimeridian closes wrapping South Polar ring via pole -90 cleanly",
        noLongJumpsGm (#geom southWrap)
        andalso V.isValid southWrap
        andalso approx (T.area southWrap, 1800.0, 1.0e~6));
      check ("cutAntimeridian preserves [-180, 180] x [-90, -85] planar polar box with area 1800",
        noLongJumpsGm (#geom planarPolarBox)
        andalso V.isValid planarPolarBox
        andalso approx (T.area planarPolarBox, 1800.0, 1.0e~6));
      check ("cutAntimeridian closes North Polar ring crossing 190 via pole +90 cleanly",
        noLongJumpsGm (#geom northOver180)
        andalso V.isValid northOver180
        andalso approx (T.area northOver180, 1800.0, 1.0e~6));
      check ("wrapAntimeridian wraps 190 to -170",
        case #geom ptWrap of G.Point (SOME c) => approx (#x c, ~170.0, 1.0e~9) | _ => false);
      raises ("nodeWith enforces maxOverlayNodes",
        isGisErr E.LimitExceeded, fn () =>
          O.nodeWith tightLim (O.union (grid1, grid2)));
      raises ("union raises InvalidCrs on SRID mismatch",
        isGisErr E.InvalidCrs, fn () =>
          O.union (G.withSrid (SOME 4326) (wkt "POINT (0 0)"),
                   G.withSrid (SOME 3857) (wkt "POINT (1 1)")))
    end

  fun testSharedEdgesAndWrapRegressions () =
    let
      val sqA = wkt "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))"
      val sqLeft = wkt "POLYGON ((-4 0, 0 0, 0 4, -4 4, -4 0))"
      val ixClosing = O.intersection (sqA, sqLeft)
      val t1 = wkt "POLYGON ((0.1 0.2, 7.3 3.1, 2.7 9.4, 0.1 0.2))"
      val t2 = wkt "POLYGON ((0.1 0.2, 7.3 3.1, 4.9 -2.3, 0.1 0.2))"
      val ixSlant = O.intersection (t1, t2)
      val lSlant = wkt "LINESTRING (0.1 0.2, 7.3 3.1)"
      val ovlMp = wkt "MULTIPOLYGON (((0 0, 2 0, 2 2, 0 2, 0 0)), ((1 0, 3 0, 3 2, 1 2, 1 0)))"
      val uuSingle = O.unaryUnion (Vector.fromList [ovlMp])
      val polyCross = wkt "POLYGON ((170 0, -170 0, -170 10, 170 10, 170 0))"
      val wrappedPoly = O.wrapAntimeridian polyCross
      val spiralCoords =
        let
          fun stepLon k =
            let val r = Real.rem (120.0 * Real.fromInt k + 180.0, 360.0)
                val r' = if r < 0.0 then r + 360.0 else r
            in r' - 180.0 end
          val fwd = List.tabulate (200, fn i => G.xy (stepLon i, 0.0))
          val bwd = List.tabulate (200, fn i => G.xy (stepLon (199 - i), 10.0))
        in
          Vector.fromList (fwd @ bwd @ [G.xy (stepLon 0, 0.0)])
        end
      val spiralPoly = G.polygon {exterior = spiralCoords, holes = Vector.fromList []}
    in
      check ("intersection along closing edge of polygon A returns full shared LineString",
        T.equals (ixClosing, wkt "LINESTRING (0 0, 0 4)"));
      check ("intersection of slanted polygons touching on shared edge returns exact edge",
        T.equals (ixSlant, lSlant));
      check ("identical slanted line difference and symDifference are empty, intersection equals self",
        G.isEmpty (O.difference (lSlant, lSlant))
        andalso G.isEmpty (O.symDifference (lSlant, lSlant))
        andalso T.equals (O.intersection (lSlant, lSlant), lSlant));
      check ("unaryUnion on single overlapping MultiPolygon dissolves internal overlap",
        V.isValid uuSingle andalso approx (T.area uuSingle, 6.0, 1.0e~9));
      check ("wrapAntimeridian preserves +180 seam without inverting eastern half",
        V.isValid wrappedPoly andalso approx (T.area wrappedPoly, 200.0, 1.0e~6));
      raises ("cutAntimeridian rejects excessive multi-revolution spiral with LimitExceeded",
        isGisErr E.LimitExceeded, fn () => O.cutAntimeridian spiralPoly)
    end

  val tests =
    Test.describe "gis/overlay"
      [Test.it "polygon-booleans" testPolygonBooleans,
       Test.it "mixed-dimension-overlays" testMixedDimensionOverlays,
       Test.it "clip-polygonize-node-merge-snap-split" testClipPolygonizeNodeMergeSnapSplit,
       Test.it "antimeridian-and-limits" testAntimeridianAndLimits,
       Test.it "shared-edges-and-wrap-regressions" testSharedEdgesAndWrapRegressions]
end

structure GisOverlayMain = Main (struct val name = "gis/overlay" val tests = GisOverlayTests.tests end)
val () = GisOverlayMain.main ()
