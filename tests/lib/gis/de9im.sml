(* libraries: test/unit geom2d math/float gis *)
(* Unit tests for GeoTopo DE-9IM matrix and all 11 OGC predicates (docs/plans/lib/gis.md, M4). *)
structure GisDe9imTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure T = GeoTopo

  fun isGisErr code (E.GisError {code = c, ...}) = c = code
    | isGisErr _ _ = false

  fun wkt s = Wkt.fromString s

  fun testMatricesAndPatterns () =
    let
      val p1 = wkt "POINT (1 1)"
      val p2 = wkt "POINT (2 2)"
      val lOpen = wkt "LINESTRING (0 0, 4 0)"
      val lClosed = wkt "LINESTRING (0 0, 2 0, 2 2, 0 2, 0 0)"
      val lCross = wkt "LINESTRING (2 -2, 2 2)"
      val lSub = wkt "LINESTRING (1 0, 3 0)"
      val lOverlap = wkt "LINESTRING (2 0, 6 0)"
      val sq = wkt "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))"
      val sqShift = wkt "POLYGON ((2 0, 6 0, 6 4, 2 4, 2 0))"
      val sqTouchEdge = wkt "POLYGON ((4 0, 8 0, 8 4, 4 4, 4 0))"
      val sqTouchCorner = wkt "POLYGON ((4 4, 6 4, 6 6, 4 6, 4 4))"
      val sqInner = wkt "POLYGON ((1 1, 3 1, 3 3, 1 3, 1 1))"
      val sqHole = wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (2 2, 2 8, 8 8, 8 2, 2 2))"
      val islandInHole = wkt "POLYGON ((4 4, 6 4, 6 6, 4 6, 4 4))"
      val mlMod2 = wkt "MULTILINESTRING ((0 0, 2 0), (2 0, 4 0))"
      val mlTJunc = wkt "MULTILINESTRING ((0 0, 4 0), (2 0, 2 3))"
    in
      check ("Point vs same Point matrix 0FFFFFFF2",
        T.relateToString (T.relate (p1, p1)) = "0FFFFFFF2");
      check ("Point vs disjoint Point matrix FF0FFF0F2",
        T.relateToString (T.relate (p1, p2)) = "FF0FFF0F2");
      check ("Point on open LineString boundary matrix F0FFFF102",
        T.relateToString (T.relate (wkt "POINT (0 0)", lOpen)) = "F0FFFF102");
      check ("Point on open LineString interior matrix 0FFFFF102",
        T.relateToString (T.relate (wkt "POINT (2 0)", lOpen)) = "0FFFFF102");
      check ("Point on closed LineString start is interior (mod-2 empty boundary)",
        T.relateToString (T.relate (wkt "POINT (0 0)", lClosed)) = "0FFFFF1F2");
      check ("Closed LineString has empty boundary vs crossing line",
        T.relateToString (T.relate (lOpen, lCross)) = "0F1FF0102");
      check ("LineString overlapping LineString matrix 1010F0102",
        T.relateToString (T.relate (lOpen, lOverlap)) = "1010F0102");
      check ("LineString containing sub-LineString matrix 101FF0FF2",
        T.relateToString (T.relate (lOpen, lSub)) = "101FF0FF2");
      check ("MultiLineString mod-2 degree-2 vertex is interior",
        T.relateToString (T.relate (wkt "POINT (2 0)", mlMod2)) = "0FFFFF102");
      check ("MultiLineString mod-2 T-junction vertex is boundary",
        T.touches (wkt "POINT (2 0)", mlTJunc) andalso T.coveredBy (wkt "POINT (2 0)", mlTJunc));
      check ("Polygon vs overlapping Polygon matrix 212111212",
        T.relateToString (T.relate (sq, sqShift)) = "212111212");
      check ("Polygon touching Polygon along edge matrix FF2F11212",
        T.relateToString (T.relate (sq, sqTouchEdge)) = "FF2F11212");
      check ("Polygon touching Polygon at corner matrix FF2F01212",
        T.relateToString (T.relate (sq, sqTouchCorner)) = "FF2F01212");
      check ("Polygon containing inner Polygon matrix 212FF1FF2",
        T.relateToString (T.relate (sq, sqInner)) = "212FF1FF2");
      check ("Polygon equals itself matrix 2FFF1FFF2",
        T.relateToString (T.relate (sq, sq)) = "2FFF1FFF2");
      check ("Island inside hole is disjoint from holed polygon",
        T.disjoint (sqHole, islandInHole) andalso not (T.intersects (sqHole, islandInHole)));
      check ("relateMatch wildcards and lowercase",
        T.relateMatch (T.relate (sq, sqInner), "t*****ff*")
        andalso not (T.relateMatch (T.relate (sq, sqInner), "FF*FF****")));
      raises ("relateMatch rejects invalid pattern length",
        isGisErr E.TopologyError, fn () => T.relateMatch (T.relate (p1, p1), "0FF"));
      raises ("relateMatch rejects invalid pattern char",
        isGisErr E.TopologyError, fn () => T.relateMatch (T.relate (p1, p1), "0FFFFFFX2"))
    end

  fun testAll11Predicates () =
    let
      val sq = wkt "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))"
      val sqRev = wkt "POLYGON ((0 0, 0 4, 4 4, 4 0, 0 0))"
      val sqIn = wkt "POLYGON ((1 1, 3 1, 3 3, 1 3, 1 1))"
      val sqTouch = wkt "POLYGON ((4 0, 6 0, 6 4, 4 4, 4 0))"
      val sqOvl = wkt "POLYGON ((2 2, 6 2, 6 6, 2 6, 2 2))"
      val ptIn = wkt "POINT (2 2)"
      val ptBnd = wkt "POINT (0 2)"
      val ptOut = wkt "POINT (5 5)"
      val lnCross = wkt "LINESTRING (-1 2, 5 2)"
      val lnBnd = wkt "LINESTRING (0 0, 0 4)"
      val lnPartBnd = wkt "LINESTRING (0 0, 0 2, 2 2)"
      val emptyP = wkt "POLYGON EMPTY"
      val emptyL = wkt "LINESTRING EMPTY"
    in
      check ("equals on differently oriented identical polygons",
        T.equals (sq, sqRev) andalso not (T.equals (sq, sqIn)));
      check ("equals on EMPTY geometries",
        T.equals (emptyP, emptyL) andalso not (T.equals (emptyP, sq)));
      check ("disjoint and intersects",
        T.disjoint (sq, ptOut) andalso not (T.intersects (sq, ptOut))
        andalso T.disjoint (sq, emptyP) andalso not (T.intersects (sq, emptyP)));
      check ("touches for polygons, lines, and points",
        T.touches (sq, sqTouch) andalso T.touches (sq, ptBnd)
        andalso T.touches (sq, lnBnd) andalso not (T.touches (ptIn, ptIn))
        andalso not (T.touches (sq, sqOvl)));
      check ("crosses for line-line, line-poly, multipoint-line",
        T.crosses (lnCross, sq) andalso T.crosses (sq, lnCross)
        andalso not (T.crosses (lnBnd, sq))
        andalso T.crosses (wkt "MULTIPOINT ((2 2), (10 10))", sq)
        andalso not (T.crosses (ptIn, sq)));
      check ("within vs coveredBy and contains vs covers for boundary point and boundary line",
        T.within (ptIn, sq) andalso T.contains (sq, ptIn)
        andalso not (T.within (ptBnd, sq)) andalso not (T.contains (sq, ptBnd))
        andalso T.coveredBy (ptBnd, sq) andalso T.covers (sq, ptBnd)
        andalso not (T.within (lnBnd, sq)) andalso T.coveredBy (lnBnd, sq)
        andalso T.within (lnPartBnd, sq) andalso T.contains (sq, lnPartBnd));
      check ("overlaps for same dimension only",
        T.overlaps (sq, sqOvl) andalso not (T.overlaps (sq, sqIn))
        andalso not (T.overlaps (sq, sqTouch)) andalso not (T.overlaps (lnCross, sq))
        andalso T.overlaps (wkt "MULTIPOINT ((0 0), (1 1))", wkt "MULTIPOINT ((1 1), (2 2))"));
      check ("equalsExact with SRID wildcard",
        T.equalsExact 1.0e~9 (G.withSrid NONE ptIn, G.withSrid (SOME 4326) ptIn));
      raises ("SRID mismatch raises InvalidCrs on relate",
        isGisErr E.InvalidCrs, fn () =>
          T.relate (G.withSrid (SOME 4326) ptIn, G.withSrid (SOME 3857) ptIn));
      raises ("SRID mismatch raises InvalidCrs on equals",
        isGisErr E.InvalidCrs, fn () =>
          T.equals (G.withSrid (SOME 4326) emptyP, G.withSrid (SOME 3857) emptyP));
      raises ("SRID mismatch raises InvalidCrs on equalsExact",
        isGisErr E.InvalidCrs, fn () =>
          T.equalsExact 1.0e~9 (G.withSrid (SOME 4326) ptIn, G.withSrid (SOME 3857) ptIn))
    end

  fun testGeometryCollection () =
    let
      val gc = wkt "GEOMETRYCOLLECTION (POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0)), POINT (5 5))"
      val l = wkt "LINESTRING (2 1, 6 1)"
    in
      check ("GC intersects point inside its Point component",
        T.intersects (gc, wkt "POINT (5 5)"));
      check ("GC touches line at polygon boundary",
        T.touches (gc, l));
      check ("GC intersects polygon inside it",
        T.contains (gc, wkt "POINT (1 1)"))
    end

  fun testSlantedAndEdgeCases () =
    let
      val t1 = wkt "POLYGON ((0.1 0.2, 7.3 3.1, 2.7 9.4, 0.1 0.2))"
      val t2 = wkt "POLYGON ((0.1 0.2, 7.3 3.1, 4.9 -2.3, 0.1 0.2))"
      val edgeLine = wkt "LINESTRING (0.1 0.2, 7.3 3.1)"
      val sliver = wkt "POLYGON ((0 0, 10000 0, 10000 1, 0 1, 0 0))"
      val chevron = wkt "POLYGON ((0 0, 10 10, 20 0, 20 0.01, 10 10.01, 0 0.01, 0 0))"
      val vertPts = wkt "MULTIPOINT ((3 1), (3 5), (3 2))"
      val mrr = T.minimumRotatedRectangle vertPts
      val hTiny = T.hausdorffDistanceDensify
        (wkt "LINESTRING (0 0, 1 0)", wkt "LINESTRING (0 1, 1 1)", 1.0e~300)
      val nanVal = Real.posInf - Real.posInf
      val nanLine = G.lineString (Vector.fromList [G.xy (nanVal, 0.0), G.xy (1.0, 0.0)])
      val allNanLine = G.lineString (Vector.fromList [G.xy (nanVal, 0.0), G.xy (nanVal, 1.0)])
      val degPoly = wkt "POLYGON ((0 0, 2 0, 1 0, 0 0))"
    in
      check ("slanted decimal polygon equals itself with exact DE-9IM 2FFF1FFF2",
        T.equals (t1, t1) andalso T.relateToString (T.relate (t1, t1)) = "2FFF1FFF2");
      check ("slanted decimal polygons touching along shared edge give FF2F11212",
        T.touches (t1, t2) andalso T.relateToString (T.relate (t1, t2)) = "FF2F11212");
      check ("slanted decimal boundary line is covered but not contained by polygon",
        T.touches (t1, edgeLine) andalso T.covers (t1, edgeLine)
        andalso not (T.contains (t1, edgeLine)));
      check ("hausdorffDistanceDensify handles tiny frac without Overflow",
        Real.isFinite hTiny andalso Real.abs (hTiny - 1.0) <= 1.0e~9);
      check ("polylabel and pointOnSurface succeed on high-aspect sliver",
        (case T.polylabel (0.01, sliver) of
           SOME c => T.contains (sliver, G.point c)
         | NONE => false)
        andalso
        (case T.pointOnSurface sliver of
           SOME c => T.contains (sliver, G.point c)
         | NONE => false));
      check ("pointOnSurface returns strictly interior point on thin concave chevron",
        case T.pointOnSurface chevron of
          SOME c => T.contains (chevron, G.point c)
        | NONE => false);
      check ("minimumRotatedRectangle preserves vertical collinear LineString",
        T.equals (mrr, wkt "LINESTRING (3 1, 3 5)"));
      check ("frechetDistance filters non-finite coords to finite points",
        Real.abs (T.frechetDistance (nanLine, wkt "LINESTRING (0 0, 1 0)") - 1.0) <= 1.0e~9);
      raises ("frechetDistance rejects all-non-finite geometry",
        isGisErr E.InvalidGeometry, fn () =>
          T.frechetDistance (allNanLine, wkt "LINESTRING (0 0, 1 0)"));
      raises ("lineLocatePoint rejects non-finite Point",
        isGisErr E.InvalidGeometry, fn () =>
          T.lineLocatePoint (wkt "LINESTRING (0 0, 2 0)", G.point (G.xy (nanVal, 0.0))));
      check ("zero-area collapsed polygon is treated as empty in intersects",
        not (T.intersects (degPoly, wkt "POINT (1 0)")))
    end

  val tests =
    Test.describe "gis/de9im"
      [Test.it "matrices-and-patterns" testMatricesAndPatterns,
       Test.it "all-11-predicates" testAll11Predicates,
       Test.it "geometry-collection" testGeometryCollection,
       Test.it "slanted-and-edge-cases" testSlantedAndEdgeCases]
end

structure GisDe9imMain = Main (struct val name = "gis/de9im" val tests = GisDe9imTests.tests end)
val () = GisDe9imMain.main ()
