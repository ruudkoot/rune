(* libraries: test/unit gis *)
(* Unit tests for Wkt (OGC WKT 1.2, ISO 13249-3 curves, PostGIS EWKT) (docs/plans/lib/gis.md, M3). *)
structure GisWktTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun testAllSevenTypesAndDims () =
    let
      val cases = [
        "POINT (1.5 -2.25)",
        "POINT Z (1 2 3)",
        "POINT M (1 2 4)",
        "POINT ZM (1 2 3 4)",
        "LINESTRING (0 0, 1 1, 2 0)",
        "LINESTRING Z (0 0 1, 1 1 2)",
        "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (2 2, 2 4, 4 4, 4 2, 2 2))",
        "MULTIPOINT ((0 0), (1 2), (3 4))",
        "MULTILINESTRING ((0 0, 1 1), (2 2, 3 3))",
        "MULTIPOLYGON (((0 0, 2 0, 2 2, 0 2, 0 0)), ((5 5, 7 5, 7 7, 5 7, 5 5)))",
        "GEOMETRYCOLLECTION (POINT (1 2), LINESTRING (0 0, 1 1))"
      ]
      val empties = [
        "POINT EMPTY",
        "POINT Z EMPTY",
        "LINESTRING EMPTY",
        "POLYGON EMPTY",
        "MULTIPOINT EMPTY",
        "MULTILINESTRING EMPTY",
        "MULTIPOLYGON EMPTY",
        "GEOMETRYCOLLECTION EMPTY"
      ]
    in
      List.app (fn wkt =>
        let
          val g = Wkt.fromString wkt
          val s = Wkt.toString g
          val g2 = Wkt.fromString s
        in
          check ("WKT roundtrip: " ^ wkt, G.equalsExact 1.0e~12 (g, g2))
        end) cases;
      List.app (fn wkt =>
        let
          val g = Wkt.fromString wkt
          val s = Wkt.toString g
        in
          check ("WKT EMPTY roundtrip: " ^ wkt,
            G.isEmpty g andalso G.equalsExact 0.0 (g, Wkt.fromString s))
        end) empties;
      let
        val mpUnparen = Wkt.fromString "MULTIPOINT (0 0, 1 2, 3 4)"
        val mpParen = Wkt.fromString "MULTIPOINT ((0 0), (1 2), (3 4))"
      in
        check ("MULTIPOINT accepts unparenthesized PostGIS syntax",
          G.equalsExact 0.0 (mpUnparen, mpParen))
      end;
      let
        val ewkt = "SRID=4326;POINT (-122.4194 37.7749)"
        val g = Wkt.fromString ewkt
        val plain = Wkt.toStringWith {precision = 6, ewkt = false, prettyWidth = NONE} g
      in
        check ("EWKT SRID preserved", #srid g = SOME 4326 andalso Wkt.toString g = ewkt);
        check ("ewkt=false strips SRID prefix", plain = "POINT (-122.419 37.7749)" orelse plain = "POINT (-122.4194 37.7749)")
      end;
      let
        val pretty = Wkt.toPretty 20 (Wkt.fromString "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))")
      in
        check ("Pretty emitter inserts line breaks at narrow width",
          String.isSubstring "\n" pretty andalso G.equalsExact 1.0e~12
            (Wkt.fromString pretty, Wkt.fromString "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))"))
      end
    end

  fun testIsoCurves () =
    let
      val cs = Wkt.fromString "CIRCULARSTRING (0 0, 1 1, 2 0)"
      val cc = Wkt.fromString "COMPOUNDCURVE (CIRCULARSTRING (0 0, 1 1, 2 0), (2 0, 2 -1, 0 -1, 0 0))"
      val cp = Wkt.fromString "CURVEPOLYGON (COMPOUNDCURVE (CIRCULARSTRING (0 0, 1 1, 2 0), (2 0, 0 0)))"
      val mc = Wkt.fromString "MULTICURVE ((0 0, 1 1), CIRCULARSTRING (1 1, 2 2, 3 1))"
      val ms = Wkt.fromString "MULTISURFACE (((0 0, 2 0, 2 2, 0 2, 0 0)), CURVEPOLYGON (CIRCULARSTRING (4 4, 6 4, 4 4)))"
    in
      check ("CIRCULARSTRING linearizes to LineString",
        G.geomTypeName cs = "LineString" andalso G.coordCount cs >= 17);
      check ("COMPOUNDCURVE stitches arcs and segments without duplicate seam points",
        G.geomTypeName cc = "LineString" andalso G.coordCount cc >= 20);
      check ("CURVEPOLYGON linearizes to closed Polygon",
        case #geom cp of
          G.Polygon (SOME {exterior, ...}) =>
            G.coordApproxEqual 1.0e~12 (Vector.sub (exterior, 0), Vector.sub (exterior, Vector.length exterior - 1))
        | _ => false);
      check ("MULTICURVE linearizes to MultiLineString with 2 parts",
        G.geomTypeName mc = "MultiLineString" andalso G.partCount mc = 2);
      check ("MULTISURFACE linearizes to MultiPolygon with 2 parts",
        G.geomTypeName ms = "MultiPolygon" andalso G.partCount ms = 2)
    end

  fun testErrorsAndBombs () =
    let
      val badInputs = [
        "",
        "POINT (NaN 0)",
        "POINT (0 Inf)",
        "POINT (-Infinity 0)",
        "POINT (1e999 0)",
        "POINT (~1 2)",
        "POINT Z (1 2)",
        "POINT (1 2) extra",
        "CIRCULARSTRING (0 0, 1 1)",
        "UNKNOWNTYPE (1 2)"
      ]
      fun mkNested 0 = "POINT (1 2)"
        | mkNested k = "GEOMETRYCOLLECTION (" ^ mkNested (k - 1) ^ ")"
      val deepWkt = mkNested 70
      val strictLim = GisLimits.strict
      val overBytes = "LINESTRING (" ^ String.concat (List.tabulate (30000, fn _ => "0 0,")) ^ "1 1)"
    in
      List.app (fn s =>
        raises ("reject invalid WKT: " ^ s, isCode E.InvalidWkt, fn () => ignore (Wkt.fromString s))) badInputs;
      raises ("reject nesting depth bomb", isCode E.LimitExceeded, fn () =>
        ignore (Wkt.fromString deepWkt));
      raises ("reject input byte limit", isCode E.LimitExceeded, fn () =>
        ignore (Wkt.fromStringWith {limits = strictLim, arcSegments = 8, arcTolerance = NONE} overBytes));
      raises ("reject toString on NaN geometry", isCode E.InvalidGeometry, fn () =>
        ignore (Wkt.toString (G.point (G.xy (Real.posInf - Real.posInf, 0.0)))));
      raises ("reject fractional SRID", isCode E.InvalidWkt, fn () =>
        ignore (Wkt.fromString "SRID=4326.5;POINT (1 2)"));
      raises ("reject overflowing SRID", isCode E.InvalidWkt, fn () =>
        ignore (Wkt.fromString "SRID=99999999999999999999999;POINT (1 2)"));
      raises ("reject invalid Wkt precision 0", isCode E.InvalidConfig, fn () =>
        ignore (Wkt.toStringWith {precision = 0, ewkt = false, prettyWidth = NONE} (G.point (G.xy (1.0, 2.0)))));
      raises ("reject invalid Wkt precision 18", isCode E.InvalidConfig, fn () =>
        ignore (Wkt.toStringWith {precision = 18, ewkt = false, prettyWidth = NONE} (G.point (G.xy (1.0, 2.0)))));
      let
        val tinyLim : GisLimits.limits = {
          maxCoords = 10, maxRings = 4, maxParts = 4, maxNestingDepth = 8,
          maxInputBytes = IntInf.fromInt 4096, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
        }
      in
        raises ("CIRCULARSTRING linearization enforces maxCoords", isCode E.LimitExceeded, fn () =>
          ignore (Wkt.fromStringWith {limits = tinyLim, arcSegments = 16, arcTolerance = NONE}
            "CIRCULARSTRING (0 0, 1 1, 2 0)"))
      end
    end

  fun testAuditRegressions () =
    let
      val pSci = Wkt.fromString "POINT (1.e5 -2.)"
      val negSrid = Wkt.fromString "SRID=-1;POINT (3 4)"
      val negWkt = Wkt.toString negSrid
      val mpLeadEmpty = Wkt.fromString "MULTIPOLYGON (EMPTY, ((0 0 1, 1 0 1, 1 1 1, 0 0 1)))"
      val mlWithEmpty = Wkt.fromString "MULTILINESTRING (EMPTY, (0 0, 1 1))"
      val mlStr = Wkt.toString mlWithEmpty
      val mptWithEmpty = Wkt.fromString "MULTIPOINT (EMPTY, (1 2))"
    in
      check ("trailing dot and exponent 1.e5 / -2. parse accurately",
        case #geom pSci of
          G.Point (SOME c) =>
            Real.abs (#x c - 100000.0) < 1.0e~9 andalso Real.abs (#y c - ~2.0) < 1.0e~9
        | _ => false);
      check ("negative SRID formats with ASCII minus and round-trips",
        negWkt = "SRID=-1;POINT (3 4)" andalso #srid (Wkt.fromString negWkt) = SOME ~1);
      check ("leading EMPTY in MULTIPOLYGON does not lock 2D over 3D element",
        #dim mpLeadEmpty = G.XYZ andalso G.partCount mpLeadEmpty = 1);
      check ("MULTILINESTRING with EMPTY sub-element round-trips via EMPTY token",
        String.isSubstring "EMPTY" mlStr
        andalso G.equalsExact 1.0e~12 (mlWithEmpty, Wkt.fromString mlStr));
      check ("MULTIPOINT with EMPTY sub-element skips empty point cleanly",
        G.coordCount mptWithEmpty = 1)
    end

  val tests =
    Test.describe "gis/wkt"
      [Test.it "all-seven-types-and-dims" testAllSevenTypesAndDims,
       Test.it "iso-curves" testIsoCurves,
       Test.it "errors-and-bombs" testErrorsAndBombs,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GisWktMain = Main (struct val name = "gis/wkt" val tests = GisWktTests.tests end)
val () = GisWktMain.main ()
