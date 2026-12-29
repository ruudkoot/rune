(* libraries: test/unit geom2d gis *)
(* Unit tests for GeoSphere S^2 polygons, antimeridian/polar caps,
   GeoGeom conversions, buffers, centroids, and exact spherical booleans
   (docs/plans/lib/gis.md, M5). *)
structure GisSphereBooleansTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure S = GeoSphere
  structure G = GeoGeom
  structure E = GisError

  fun approx (a, b, eps) = Real.abs (a - b) <= eps
  fun isInvalid (E.GisError {code = E.InvalidGeometry, ...}) = true
    | isInvalid _ = false

  fun polyFromLonLats (pts : (real * real) list) : S.s2_polygon =
    let
      val loop = S.loopFromPoints (Vector.fromList (List.map S.fromLonLatDeg pts))
    in
      S.fromLoops (Vector.fromList [loop])
    end

  fun checkBooleanLaws (label, a, b) =
    let
      val u = S.union (a, b)
      val i = S.intersection (a, b)
      val dab = S.difference (a, b)
      val dba = S.difference (b, a)
      val sym = S.symDifference (a, b)
      val aA = S.areaSteradians a
      val aB = S.areaSteradians b
      val aU = S.areaSteradians u
      val aI = S.areaSteradians i
      val aDab = S.areaSteradians dab
      val aDba = S.areaSteradians dba
      val aSym = S.areaSteradians sym
    in
      check (label ^ " area conservation |A u B| + |A n B| = |A| + |B|",
        approx (aU + aI, aA + aB, 1.0e~11));
      check (label ^ " difference identity |A \\ B| + |A n B| = |A|",
        approx (aDab + aI, aA, 1.0e~11));
      check (label ^ " difference identity |B \\ A| + |A n B| = |B|",
        approx (aDba + aI, aB, 1.0e~11));
      check (label ^ " symDiff identity |A ^ B| = |A u B| - |A n B|",
        approx (aSym, aU - aI, 1.0e~11));
      check (label ^ " symDiff = (A\\B) u (B\\A)",
        approx (S.areaSteradians (S.union (dab, dba)), aSym, 1.0e~11))
    end

  fun testBasicBooleansAndHoles () =
    let
      val a = polyFromLonLats [(0.0, 0.0), (10.0, 0.0), (10.0, 10.0), (0.0, 10.0)]
      val b = polyFromLonLats [(5.0, 5.0), (15.0, 5.0), (15.0, 15.0), (5.0, 15.0)]
      val disj = polyFromLonLats [(40.0, 0.0), (50.0, 0.0), (50.0, 10.0), (40.0, 10.0)]
      val inner = polyFromLonLats [(2.0, 2.0), (8.0, 2.0), (8.0, 8.0), (2.0, 8.0)]
      val island = polyFromLonLats [(4.0, 4.0), (6.0, 4.0), (6.0, 6.0), (4.0, 6.0)]
      val donut = S.difference (a, inner)
      val donutIsland = S.union (donut, island)
      (* Adjacent squares sharing meridian edge lon = 10 *)
      val adj = polyFromLonLats [(10.0, 0.0), (20.0, 0.0), (20.0, 10.0), (10.0, 10.0)]
      (* Squares touching at single corner (10, 10) *)
      val corner = polyFromLonLats [(10.0, 10.0), (20.0, 10.0), (20.0, 20.0), (10.0, 20.0)]
    in
      checkBooleanLaws ("overlapping equatorial quads", a, b);
      checkBooleanLaws ("disjoint quads", a, disj);
      checkBooleanLaws ("contained inner quad", a, inner);
      checkBooleanLaws ("shared meridian edge quads", a, adj);
      checkBooleanLaws ("corner-touching quads", a, corner);
      check ("donut has 2 loops (shell + hole) and PIP excludes hole center",
        Vector.length (S.loops donut) = 2
        andalso not (S.containsPoint (donut, S.fromLonLatDeg (5.0, 5.0)))
        andalso S.containsPoint (donut, S.fromLonLatDeg (1.0, 5.0)));
      check ("donut + island restores interior PIP and area",
        S.containsPoint (donutIsland, S.fromLonLatDeg (5.0, 5.0))
        andalso approx (S.areaSteradians donutIsland,
                        S.areaSteradians a - S.areaSteradians inner + S.areaSteradians island,
                        1.0e~11));
      check ("adjacent union merges area cleanly and intersection is empty",
        approx (S.areaSteradians (S.union (a, adj)), S.areaSteradians a + S.areaSteradians adj, 1.0e~11)
        andalso S.polygonIsEmpty (S.intersection (a, adj)));
      check ("self-difference and self-symDiff are empty",
        S.polygonIsEmpty (S.difference (a, a))
        andalso S.polygonIsEmpty (S.symDifference (a, a)));
      check ("A u complement A = full",
        S.polygonIsFull (S.union (a, S.complement a))
        andalso approx (S.areaSteradians (S.complement a),
                        4.0 * Math.pi - S.areaSteradians a, 1.0e~11))
    end

  fun testAntimeridianFijiAndPolarAntarctica () =
    let
      (* Fiji spanning 180 deg meridian *)
      val fiji = polyFromLonLats [(177.0, ~19.0), (~178.0, ~19.0), (~178.0, ~16.0), (177.0, ~16.0)]
      val fijiShift = polyFromLonLats [(179.0, ~20.0), (~179.0, ~20.0), (~179.0, ~15.0), (179.0, ~15.0)]
      val fijiInter = S.intersection (fiji, fijiShift)
      (* Antarctica polar cap via planar GeoGeom with +-180, -90 seam *)
      val antGeom = G.polygon {
        exterior = Vector.fromList [
          G.xy (~180.0, ~90.0), G.xy (180.0, ~90.0), G.xy (180.0, ~70.0),
          G.xy (90.0, ~70.0), G.xy (0.0, ~70.0), G.xy (~90.0, ~70.0),
          G.xy (~180.0, ~70.0), G.xy (~180.0, ~90.0)
        ],
        holes = Vector.fromList []
      }
      val antarctica = S.fromGeoGeom antGeom
      val sector = polyFromLonLats [(~20.0, ~85.0), (40.0, ~85.0), (40.0, ~60.0), (~20.0, ~60.0)]
      (* North Polar cap *)
      val arctic = S.fromLoops (Vector.fromList [
        S.loopFromPoints (Vector.tabulate (16, fn i =>
          S.fromLonLatDeg (Real.fromInt i * 360.0 / 16.0, 75.0)))
      ])
      val arcticSlice = polyFromLonLats [(170.0, 70.0), (~170.0, 70.0), (~170.0, 85.0), (170.0, 85.0)]
    in
      check ("Fiji contains antimeridian point (180, -17.5)",
        S.containsPoint (fiji, S.fromLonLatDeg (180.0, ~17.5))
        andalso S.containsPoint (fijiInter, S.fromLonLatDeg (180.0, ~17.5)));
      checkBooleanLaws ("Fiji antimeridian overlap", fiji, fijiShift);
      check ("Antarctica fromGeoGeom contains South Pole and has realistic area",
        S.containsPoint (antarctica, S.fromLonLatDeg (0.0, ~90.0))
        andalso not (S.containsPoint (antarctica, S.fromLonLatDeg (0.0, 90.0)))
        andalso S.areaSteradians antarctica > 0.24 andalso S.areaSteradians antarctica < 0.26);
      checkBooleanLaws ("Antarctica polar cap vs sector", antarctica, sector);
      check ("Arctic cap contains North Pole",
        S.containsPoint (arctic, S.fromLonLatDeg (0.0, 90.0)));
      checkBooleanLaws ("Arctic polar cap vs antimeridian slice", arctic, arcticSlice);
      check ("areaSqMeters positive and accurate for Earth radius",
        approx (S.areaSqMeters S.earthAuthalicRadius S.fullPolygon,
                4.0 * Math.pi * S.earthAuthalicRadius * S.earthAuthalicRadius, 1.0))
    end

  fun testGeoGeomRoundtripBufferCentroidMetrics () =
    let
      val fijiGeom = G.polygon {
        exterior = Vector.fromList [
          G.xy (177.0, ~19.0), G.xy (~178.0, ~19.0), G.xy (~178.0, ~16.0),
          G.xy (177.0, ~16.0), G.xy (177.0, ~19.0)
        ],
        holes = Vector.fromList []
      }
      val s2Fiji = S.fromGeoGeom fijiGeom
      val backGeom = S.toGeoGeom s2Fiji
      val s2Again = S.fromGeoGeom backGeom
      val small = polyFromLonLats [(0.0, 0.0), (4.0, 0.0), (4.0, 4.0), (0.0, 4.0)]
      val bufPos = S.bufferRad 0.02 small
      val bufNeg = S.bufferRad (~0.01) small
      val dense = S.densify 0.02 small
      val arctic = S.fromLoops (Vector.fromList [
        S.loopFromPoints (Vector.tabulate (12, fn i =>
          S.fromLonLatDeg (Real.fromInt i * 30.0, 80.0)))
      ])
      val a1 = polyFromLonLats [(0.0, 0.0), (2.0, 0.0), (2.0, 2.0), (0.0, 2.0)]
      val a2 = polyFromLonLats [(5.0, 0.0), (7.0, 0.0), (7.0, 2.0), (5.0, 2.0)]
    in
      check ("GeoGeom <-> GeoSphere lossless on antimeridian Fiji",
        approx (S.areaSteradians s2Fiji, S.areaSteradians s2Again, 1.0e~12));
      check ("densify preserves area and increases vertex count",
        approx (S.areaSteradians dense, S.areaSteradians small, 1.0e~12)
        andalso S.loopVertexCount (Vector.sub (S.loops dense, 0)) > 4);
      check ("positive buffer expands area and negative buffer shrinks area",
        S.areaSteradians bufPos > S.areaSteradians small
        andalso S.areaSteradians bufNeg > 0.0
        andalso S.areaSteradians bufNeg < S.areaSteradians small);
      check ("centroid of symmetric North Polar cap is North Pole",
        case S.centroid arctic of
          SOME c => S.pointApproxEqual 1.0e~12 (c, S.fromLonLatDeg (0.0, 90.0))
        | NONE => false);
      check ("centroid of full polygon is NONE",
        not (isSome (S.centroid S.fullPolygon)));
      check ("distanceRad between separated equatorial quads = 3 deg",
        approx (S.distanceRad (a1, a2), S.angleRad (S.fromLonLatDeg (2.0, 2.0), S.fromLonLatDeg (5.0, 2.0)), 1.0e~12));
      check ("lengthRadians positive and finite",
        S.lengthRadians small > 0.0);
      raises ("fromGeoGeom Point raises InvalidGeometry", isInvalid, fn () =>
        ignore (S.fromGeoGeom (G.point (G.xy (0.0, 0.0)))));
      raises ("areaSqMeters negative radius raises InvalidGeometry", isInvalid, fn () =>
        ignore (S.areaSqMeters (~1.0) small))
    end

  fun testLargeBufferAndDensifyLimits () =
    let
      fun isLimit (E.GisError {code = E.LimitExceeded, ...}) = true
        | isLimit _ = false
      val small = polyFromLonLats [(0.0, 0.0), (4.0, 0.0), (4.0, 4.0), (0.0, 4.0)]
      val bufBig = S.bufferRad 2.0 small
    in
      check ("bufferRad r=2.0 > pi/2 expands past hemisphere without inverting to antipode",
        S.areaSteradians bufBig > 2.0 * Math.pi
        andalso S.areaSteradians bufBig < 4.0 * Math.pi
        andalso S.containsPoint (bufBig, S.fromLonLatDeg (2.0, 2.0))
        andalso S.containsPoint (bufBig, S.fromLonLatDeg (100.0, 0.0))
        andalso not (S.containsPoint (bufBig, S.fromLonLatDeg (~178.0, ~2.0))));
      raises ("densify tiny maxEdgeRad raises LimitExceeded without Overflow",
        isLimit, fn () => ignore (S.densify 1.0e~300 small))
    end

  val tests =
    Test.describe "gis/sphere-booleans"
      [Test.it "basic-booleans-and-holes" testBasicBooleansAndHoles,
       Test.it "antimeridian-fiji-and-polar-antarctica" testAntimeridianFijiAndPolarAntarctica,
       Test.it "geogeom-roundtrip-buffer-centroid-metrics" testGeoGeomRoundtripBufferCentroidMetrics,
       Test.it "large-buffer-and-densify-limits" testLargeBufferAndDensifyLimits]
end

structure GisSphereBooleansMain =
  Main (struct val name = "gis/sphere-booleans" val tests = GisSphereBooleansTests.tests end)
val () = GisSphereBooleansMain.main ()
