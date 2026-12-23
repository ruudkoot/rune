(* libraries: test/unit geom2d math/float gis *)
(* Unit tests for GeoTopo metrics, centroids, polylabel, linear referencing,
   hulls, triangulations, and bounding shapes (docs/plans/lib/gis.md, M4). *)
structure GisMetricsTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure T = GeoTopo

  fun approx (a, b, eps) = Real.abs (a - b) <= eps
  fun isGisErr code (E.GisError {code = c, ...}) = c = code
    | isGisErr _ _ = false

  fun wkt s = Wkt.fromString s

  fun testAreaLengthDistance () =
    let
      val sqHole = wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (2 2, 2 5, 5 5, 5 2, 2 2))"
      val ln = wkt "LINESTRING (0 0, 3 4, 6 4)"
      val p1 = wkt "POINT (0 0)"
      val p2 = wkt "POINT (3 4)"
      val sq1 = wkt "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))"
      val sq2 = wkt "POLYGON ((5 0, 7 0, 7 2, 5 2, 5 0))"
      val dH = T.hausdorffDistance (
        wkt "LINESTRING (0 0, 10 0)",
        wkt "LINESTRING (0 0, 5 3, 10 0)")
      val dHDens = T.hausdorffDistanceDensify (
        wkt "LINESTRING (0 0, 10 0)",
        wkt "LINESTRING (0 2, 10 2)",
        0.25)
      val dF = T.frechetDistance (
        wkt "LINESTRING (0 0, 2 0, 4 0)",
        wkt "LINESTRING (0 1, 2 2, 4 1)")
    in
      check ("area and perimeter of holed polygon",
        approx (T.area sqHole, 91.0, 1.0e~12)
        andalso approx (T.perimeter sqHole, 52.0, 1.0e~12)
        andalso approx (T.length sqHole, 52.0, 1.0e~12));
      check ("length of LineString = 8",
        approx (T.length ln, 8.0, 1.0e~12));
      check ("distance and nearestPoints between disjoint polygons",
        approx (T.distance (sq1, sq2), 3.0, 1.0e~12)
        andalso (case T.nearestPoints (sq1, sq2) of
                   SOME (a, b) => approx (#x a, 2.0, 1.0e~12) andalso approx (#x b, 5.0, 1.0e~12)
                 | NONE => false));
      check ("distance between points = 5",
        approx (T.distance (p1, p2), 5.0, 1.0e~12));
      check ("distance on empty is posInf and nearestPoints is NONE",
        not (Real.isFinite (T.distance (sq1, wkt "POLYGON EMPTY")))
        andalso not (isSome (T.nearestPoints (sq1, wkt "POLYGON EMPTY"))));
      check ("hausdorffDistance = 3",
        approx (dH, 3.0, 1.0e~12) andalso approx (dHDens, 2.0, 1.0e~12));
      check ("discrete frechetDistance = 2",
        approx (dF, 2.0, 1.0e~12));
      raises ("hausdorffDistance on empty raises InvalidGeometry",
        isGisErr E.InvalidGeometry, fn () => T.hausdorffDistance (p1, wkt "POINT EMPTY"))
    end

  fun testCentroidPointOnSurfacePolylabel () =
    let
      (* Concave C-shape whose centroid lies outside the polygon! *)
      val cShape = wkt "POLYGON ((0 0, 10 0, 10 2, 2 2, 2 8, 10 8, 10 10, 0 10, 0 0))"
      val utmSq = wkt "POLYGON ((500000 5000000, 500010 5000000, 500010 5000010, 500000 5000010, 500000 5000000))"
      (* Rectangle [0,10]x[0,6] with hole [1,4]x[1,5]: right pocket is 6x6 square centered at unique pole (7.0, 3.0), r=3.0 *)
      val offHole = wkt "POLYGON ((0 0, 10 0, 10 6, 0 6, 0 0), (1 1, 1 5, 4 5, 4 1, 1 1))"
      val cenC = Option.valOf (T.centroid cShape)
      val posC = Option.valOf (T.pointOnSurface cShape)
      val pole = Option.valOf (T.polylabel (0.01, offHole))
      val cenUtm = Option.valOf (T.centroid utmSq)
    in
      check ("centroid of C-shape is outside, pointOnSurface is strictly inside",
        not (T.contains (cShape, G.point cenC))
        andalso T.contains (cShape, G.point posC));
      check ("UTM centroid retains exact precision",
        approx (#x cenUtm, 500005.0, 1.0e~10) andalso approx (#y cenUtm, 5000005.0, 1.0e~10));
      check ("polylabel finds pole of inaccessibility in right pocket ~(7.0, 3.0)",
        T.contains (offHole, G.point pole)
        andalso approx (#x pole, 7.0, 0.05) andalso approx (#y pole, 3.0, 0.05));
      raises ("polylabel rejects non-positive tolerance",
        isGisErr E.InvalidGeometry, fn () => T.polylabel (0.0, offHole))
    end

  fun testLinearReferencing () =
    let
      val lineZM = G.withSrid (SOME 4326) (G.lineString (Vector.fromList [
        G.xyzm (0.0, 0.0, 10.0, 0.0),
        G.xyzm (10.0, 0.0, 20.0, 100.0),
        G.xyzm (10.0, 10.0, 40.0, 200.0)
      ]))
      val pMid = T.lineInterpolatePoint (lineZM, 0.75)
      val loc = T.lineLocatePoint (lineZM, G.withSrid (SOME 4326) (G.point (G.xy (15.0, 5.0))))
      val sub = T.lineSubstring (lineZM, 0.25, 0.75)
    in
      check ("lineInterpolatePoint at 0.75 interpolates X, Y, Z, M and preserves SRID",
        #srid pMid = SOME 4326
        andalso (case #geom pMid of
                   G.Point (SOME c) =>
                     approx (#x c, 10.0, 1.0e~9) andalso approx (#y c, 5.0, 1.0e~9)
                     andalso approx (Option.valOf (#z c), 30.0, 1.0e~9)
                     andalso approx (Option.valOf (#m c), 150.0, 1.0e~9)
                 | _ => false));
      check ("lineLocatePoint projects onto nearest segment at frac 0.75",
        approx (loc, 0.75, 1.0e~9));
      check ("lineSubstring [0.25, 0.75] has length 10 and preserves SRID",
        #srid sub = SOME 4326 andalso approx (T.length sub, 10.0, 1.0e~9))
    end

  fun testHullsMeshesAndBounds () =
    let
      val uPts = wkt "MULTIPOINT ((0 0), (4 0), (4 4), (3 4), (3 1), (1 1), (1 4), (0 4), (2 0), (2 1))"
      val ch = T.convexHull uPts
      val ccTight = T.concaveHull (0.2, uPts)
      val ccFull = T.concaveHull (1.0, uPts)
      val del = T.delaunay (wkt "MULTIPOINT ((0 0), (2 0), (2 2), (0 2))")
      val vor = T.voronoi (SOME {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0},
                           wkt "MULTIPOINT ((2 5), (8 5))")
      (* 45-degree rotated 4x2 rectangle *)
      val rotRectPts = wkt "MULTIPOINT ((0 0), (2 2), (1 3), (-1 1))"
      val mbr = T.minimumRotatedRectangle rotRectPts
      val mbc = T.minimumBoundingCircle (wkt "MULTIPOINT ((0 0), (4 0), (2 2))")
      val mbrInfo = T.minimumBoundingRadius (wkt "MULTIPOINT ((0 0), (4 0), (2 2))")
    in
      check ("convexHull of U-points has area 16",
        approx (T.area ch, 16.0, 1.0e~9));
      check ("concaveHull(0.2) is strictly tighter than convexHull and concaveHull(1.0) matches convexHull",
        T.area ccTight < T.area ch andalso approx (T.area ccFull, T.area ch, 1.0e~9));
      check ("delaunay of square produces 2 triangles",
        G.partCount del = 2 andalso approx (T.area del, 4.0, 1.0e~9));
      check ("voronoi partitions [0,10]^2 into 2 cells of area 50 each",
        G.partCount vor = 2 andalso approx (T.area vor, 100.0, 1.0e~9));
      check ("minimumRotatedRectangle of 45-deg rectangle has area 4",
        approx (T.area mbr, 4.0, 1.0e~9));
      check ("minimumBoundingRadius of (0,0),(4,0),(2,2) is center (2,0), r=2",
        case mbrInfo of
          SOME {center, radius} =>
            approx (#x center, 2.0, 1.0e~9) andalso approx (#y center, 0.0, 1.0e~9)
            andalso approx (radius, 2.0, 1.0e~9)
        | NONE => false);
      check ("minimumBoundingCircle polygon encloses input points",
        T.covers (mbc, wkt "MULTIPOINT ((0 0), (4 0), (2 2))"))
    end

  val tests =
    Test.describe "gis/metrics"
      [Test.it "area-length-distance" testAreaLengthDistance,
       Test.it "centroid-pos-polylabel" testCentroidPointOnSurfacePolylabel,
       Test.it "linear-referencing" testLinearReferencing,
       Test.it "hulls-meshes-and-bounds" testHullsMeshesAndBounds]
end

structure GisMetricsMain = Main (struct val name = "gis/metrics" val tests = GisMetricsTests.tests end)
val () = GisMetricsMain.main ()
