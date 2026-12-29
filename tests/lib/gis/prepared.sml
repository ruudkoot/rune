(* libraries: test/unit geom2d math/float gis *)
(* Unit tests for GeoPrepared indexed predicates and distance matching GeoTopo (docs/plans/lib/gis.md, M4). *)
structure GisPreparedTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure T = GeoTopo
  structure P = GeoPrepared

  fun approx (a, b, eps) = Real.abs (a - b) <= eps
  fun isGisErr code (E.GisError {code = c, ...}) = c = code
    | isGisErr _ _ = false

  fun wkt s = Wkt.fromString s

  fun testMatchesGeoTopo () =
    let
      val holedPoly = wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (2 2, 2 5, 5 5, 5 2, 2 2), (6 6, 6 8, 8 8, 8 6, 6 6))"
      val multiPoly = wkt "MULTIPOLYGON (((0 0, 3 0, 3 3, 0 3, 0 0)), ((5 5, 8 5, 8 8, 5 8, 5 5)))"
      val lineGeom = wkt "LINESTRING (0 0, 5 5, 10 0)"
      val multiPt = wkt "MULTIPOINT ((1 1), (9 9))"
      val gcGeom = wkt "GEOMETRYCOLLECTION (POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0)), LINESTRING (4 2, 7 2), POINT (10 10))"
      val emptyPoly = wkt "POLYGON EMPTY"

      val targets = [holedPoly, multiPoly, lineGeom, multiPt, gcGeom, emptyPoly]
      val queries = [
        wkt "POINT (1 1)",
        wkt "POINT (3 3)",     (* inside hole 1 of holedPoly *)
        wkt "POINT (7 7)",     (* inside hole 2 of holedPoly *)
        wkt "POINT (0 5)",     (* on exterior boundary *)
        wkt "POINT (2 3)",     (* on hole boundary *)
        wkt "POINT (12 12)",   (* outside *)
        wkt "POINT (5 5)",
        wkt "MULTIPOINT ((1 1), (0 5))",
        wkt "MULTIPOINT ((1 1), (3 3))",
        wkt "LINESTRING (0 0, 1 1)",
        wkt "LINESTRING (0 0, 0 5)",
        wkt "LINESTRING (0 5, 2 5, 2 2)",
        wkt "LINESTRING (1 1, 9 1)",
        wkt "LINESTRING (3 3, 4 4)",
        wkt "LINESTRING (11 0, 12 5)",
        wkt "POLYGON ((0.5 0.5, 1.5 0.5, 1.5 1.5, 0.5 1.5, 0.5 0.5))",
        wkt "POLYGON ((2 2, 5 2, 5 5, 2 5, 2 2))",  (* exact hole 1 *)
        wkt "POLYGON ((1 1, 9 1, 9 9, 1 9, 1 1))",  (* covers holes *)
        wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (2 2, 2 5, 5 5, 5 2, 2 2), (6 6, 6 8, 8 8, 8 6, 6 6))",
        wkt "POLYGON ((-2 -2, 12 -2, 12 12, -2 12, -2 -2))",
        wkt "POLYGON ((12 12, 14 12, 14 14, 12 14, 12 12))",
        wkt "POLYGON EMPTY"
      ]

      fun checkPair (tGeom, qGeom) =
        let
          val prep = P.prepare tGeom
          val okI = P.intersects (prep, qGeom) = T.intersects (tGeom, qGeom)
          val okC = P.contains (prep, qGeom) = T.contains (tGeom, qGeom)
          val okCv = P.covers (prep, qGeom) = T.covers (tGeom, qGeom)
          val okW = P.within (prep, qGeom) = T.within (tGeom, qGeom)
          val okD = P.disjoint (prep, qGeom) = T.disjoint (tGeom, qGeom)
          val dP = P.distance (prep, qGeom)
          val dT = T.distance (tGeom, qGeom)
          val okDist =
            if Real.isFinite dP andalso Real.isFinite dT then approx (dP, dT, 1.0e~10)
            else (not (Real.isFinite dP)) andalso (not (Real.isFinite dT))
          val npP = P.nearestPoints (prep, qGeom)
          val npT = T.nearestPoints (tGeom, qGeom)
          val okNp =
            case (npP, npT) of
              (NONE, NONE) => true
            | (SOME (a1, b1), SOME (a2, b2)) =>
                let
                  val d1 = Math.sqrt ((#x b1 - #x a1) * (#x b1 - #x a1) + (#y b1 - #y a1) * (#y b1 - #y a1))
                  val d2 = Math.sqrt ((#x b2 - #x a2) * (#x b2 - #x a2) + (#y b2 - #y a2) * (#y b2 - #y a2))
                in
                  approx (d1, d2, 1.0e~10)
                end
            | _ => false
        in
          okI andalso okC andalso okCv andalso okW andalso okD andalso okDist andalso okNp
        end

      val allMatch =
        List.all (fn tg => List.all (fn qg => checkPair (tg, qg)) queries) targets
    in
      check ("GeoPrepared matches GeoTopo 100% across all geometries and predicates", allMatch);
      check ("geometry accessor returns original geometry",
        T.equalsExact 1.0e~12 (P.geometry (P.prepare holedPoly), holedPoly))
    end

  fun testLargeStarPolygon () =
    let
      (* 400-vertex star polygon queried 200 times *)
      val nVerts = 400
      val ring = Vector.tabulate (nVerts + 1, fn i =>
        let
          val idx = i mod nVerts
          val ang = 2.0 * Math.pi * Real.fromInt idx / Real.fromInt nVerts
          val r = if idx mod 2 = 0 then 100.0 else 40.0
        in
          G.xy (r * Math.cos ang, r * Math.sin ang)
        end)
      val star = G.polygon {exterior = ring, holes = Vector.fromList []}
      val prep = P.prepare star
      val insideOk = ref true
      val outsideOk = ref true
      fun loop i =
        if i >= 100 then ()
        else
          let
            val ang = 2.0 * Math.pi * Real.fromInt i / 100.0
            val pIn = G.point (G.xy (20.0 * Math.cos ang, 20.0 * Math.sin ang))
            val pOut = G.point (G.xy (110.0 * Math.cos ang, 110.0 * Math.sin ang))
          in
            if not (P.contains (prep, pIn)) then insideOk := false else ();
            if not (P.disjoint (prep, pOut)) then outsideOk := false else ();
            loop (i + 1)
          end
      val () = loop 0
    in
      check ("400-vertex star 200 point queries exact", !insideOk andalso !outsideOk);
      check ("distance from (150, 0) to star is 50",
        approx (P.distance (prep, G.point (G.xy (150.0, 0.0))), 50.0, 1.0e~9))
    end

  fun testSridErrors () =
    let
      val p = P.prepare (G.withSrid (SOME 4326) (wkt "POINT (1 2)"))
      val q = G.withSrid (SOME 3857) (wkt "POINT (1 2)")
      val qWild = G.withSrid NONE (wkt "POINT (1 2)")
    in
      check ("NONE SRID wildcard compatible with prepared SOME 4326",
        P.intersects (p, qWild));
      raises ("intersects raises InvalidCrs on SRID mismatch",
        isGisErr E.InvalidCrs, fn () => P.intersects (p, q));
      raises ("contains raises InvalidCrs on SRID mismatch",
        isGisErr E.InvalidCrs, fn () => P.contains (p, q));
      raises ("distance raises InvalidCrs on SRID mismatch",
        isGisErr E.InvalidCrs, fn () => P.distance (p, q))
    end

  fun testSlantedAndHoleEdgeCases () =
    let
      val t1 = wkt "POLYGON ((0.1 0.2, 7.3 3.1, 2.7 9.4, 0.1 0.2))"
      val edgeLine = wkt "LINESTRING (0.1 0.2, 7.3 3.1)"
      val pt1 = P.prepare t1
      val pHoled = wkt "POLYGON ((0 0, 22 0, 22 22, 0 22, 0 0), (2 2, 2 8, 8 8, 8 2, 2 2))"
      val bSwallow = wkt "POLYGON ((2 2, 20 2, 20 20, 2 20, 2 2))"
      val pPrep = P.prepare pHoled
    in
      check ("prepared slanted polygon covers but does not contain boundary edge",
        P.covers (pt1, edgeLine) andalso not (P.contains (pt1, edgeLine))
        andalso P.covers (pt1, edgeLine) = T.covers (t1, edgeLine)
        andalso P.contains (pt1, edgeLine) = T.contains (t1, edgeLine));
      check ("prepared slanted polygon covers and contains itself",
        P.covers (pt1, t1) andalso P.contains (pt1, t1));
      check ("prepared holed polygon rejects candidate that swallows hole sharing vertex 0 and edge 0->1",
        not (P.covers (pPrep, bSwallow)) andalso not (P.contains (pPrep, bSwallow))
        andalso P.covers (pPrep, bSwallow) = T.covers (pHoled, bSwallow)
        andalso P.contains (pPrep, bSwallow) = T.contains (pHoled, bSwallow))
    end

  val tests =
    Test.describe "gis/prepared"
      [Test.it "matches-geotopo" testMatchesGeoTopo,
       Test.it "large-star-polygon" testLargeStarPolygon,
       Test.it "srid-errors" testSridErrors,
       Test.it "slanted-and-hole-edge-cases" testSlantedAndHoleEdgeCases]
end

structure GisPreparedMain = Main (struct val name = "gis/prepared" val tests = GisPreparedTests.tests end)
val () = GisPreparedMain.main ()
