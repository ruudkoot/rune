(* libraries: test/unit geom2d gis *)
(* Unit tests for GeoSphere S^2 points, exact s2Sign with SoS, edge crossings,
   caps, lat-lng rects, and loops (docs/plans/lib/gis.md, M5). *)
structure GisSpherePredicatesTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure S = GeoSphere
  structure E = GisError

  fun approx (a, b, eps) = Real.abs (a - b) <= eps
  fun isInvalid (E.GisError {code = E.InvalidGeometry, ...}) = true
    | isInvalid _ = false

  fun testPointsAndVectors () =
    let
      val np = S.fromLonLatDeg (0.0, 90.0)
      val sp = S.fromLonLatDeg (0.0, ~90.0)
      val p180 = S.fromLonLatDeg (180.0, 15.0)
      val pm180 = S.fromLonLatDeg (~180.0, 15.0)
      val eq0 = S.fromLonLatDeg (0.0, 0.0)
      val eq90 = S.fromLonLatDeg (90.0, 0.0)
      val mid = S.interpolate 0.5 (eq0, eq90)
      val (mlon, mlat) = S.toLonLatDeg mid
      val tinyA = S.fromLonLatDeg (10.0, 20.0)
      val tinyB = S.fromLonLatDeg (10.0 + 1.0e~10, 20.0)
      val nearAnti = S.fromLonLatDeg (180.0 - 1.0e~9, 0.0)
      val normP = S.normalize {x = 3.0, y = 4.0, z = 0.0}
    in
      check ("poles exact unit z",
        S.pointEqual (np, {x = 0.0, y = 0.0, z = 1.0})
        andalso S.pointEqual (sp, {x = 0.0, y = 0.0, z = ~1.0}));
      check ("antimeridian 180 and -180 bit-identical",
        S.pointEqual (p180, pm180));
      check ("toLonLatDeg roundtrip at poles and equator",
        let
          val (lonN, latN) = S.toLonLatDeg np
          val (lonE, latE) = S.toLonLatDeg eq90
        in
          Real.== (latN, 90.0) andalso Real.== (lonN, 0.0)
          andalso approx (lonE, 90.0, 1.0e~12) andalso approx (latE, 0.0, 1.0e~12)
        end);
      check ("fromLonLatRad/toLonLatRad roundtrip",
        let
          val p = S.fromLonLatRad (0.75, ~0.4)
          val (lon, lat) = S.toLonLatRad p
        in
          approx (lon, 0.75, 1.0e~13) andalso approx (lat, ~0.4, 1.0e~13)
        end);
      check ("normalize scales to unit length",
        approx (#x normP, 0.6, 1.0e~14) andalso approx (#y normP, 0.8, 1.0e~14));
      check ("dot and cross",
        Real.== (S.dot (eq0, eq90), 0.0)
        andalso S.pointEqual (S.normalize (S.cross (eq0, eq90)), np));
      check ("angleRad accurate for tiny and near-antipodal arcs",
        approx (S.angleRad (eq0, eq90), 0.5 * Math.pi, 1.0e~14)
        andalso S.angleRad (tinyA, tinyB) > 0.0
        andalso approx (S.angleRad (eq0, nearAnti), Math.pi - 1.0e~9 * Math.pi / 180.0, 1.0e~13));
      check ("interpolate midpoint",
        approx (mlon, 45.0, 1.0e~12) andalso approx (mlat, 0.0, 1.0e~12));
      raises ("normalize zero fails", isInvalid, fn () => ignore (S.normalize {x = 0.0, y = 0.0, z = 0.0}));
      raises ("latitude > 90 fails", isInvalid, fn () => ignore (S.fromLonLatDeg (0.0, 91.0)))
    end

  fun checkAntisymmetry (label, a, b, c) =
    let
      val s1 = S.s2Sign (a, b, c)
      val s2 = S.s2Sign (b, a, c)
      val s3 = S.s2Sign (a, c, b)
      val s4 = S.s2Sign (c, b, a)
      val s5 = S.s2Sign (b, c, a)
      val s6 = S.s2Sign (c, a, b)
    in
      check (label ^ " strictly nonzero", s1 = 1 orelse s1 = ~1);
      check (label ^ " antisymmetric on all 6 perms",
        s2 = ~s1 andalso s3 = ~s1 andalso s4 = ~s1 andalso s5 = s1 andalso s6 = s1)
    end

  fun testS2Sign () =
    let
      val eq0 = S.fromLonLatDeg (0.0, 0.0)
      val eq45 = S.fromLonLatDeg (45.0, 0.0)
      val eq90 = S.fromLonLatDeg (90.0, 0.0)
      val eq180 = S.fromLonLatDeg (180.0, 0.0)
      val np = S.fromLonLatDeg (0.0, 90.0)
      (* Tilted exact great-circle triple *)
      val gA = S.fromLonLatDeg (12.3, 34.5)
      val gB = S.fromLonLatDeg (67.8, ~12.4)
      val gM = S.interpolate 0.5 (gA, gB)
      (* Near-collinear FP-filter stress case *)
      val ncC = S.fromLonLatDeg (45.0, 1.0e~15)
      val ncD = S.fromLonLatDeg (45.0, ~1.0e~15)
    in
      check ("standard positive orientation", S.s2Sign (eq0, eq90, np) = 1);
      check ("duplicate vertices give 0",
        S.s2Sign (eq0, eq0, eq90) = 0
        andalso S.s2Sign (eq0, eq90, eq0) = 0
        andalso S.s2Sign (eq90, eq0, eq0) = 0);
      checkAntisymmetry ("equator collinear", eq0, eq45, eq90);
      checkAntisymmetry ("exact antipodal + equator", eq0, eq180, eq90);
      checkAntisymmetry ("exact antipodal + pole", eq0, eq180, np);
      checkAntisymmetry ("tilted great-circle triple", gA, gM, gB);
      check ("near-collinear exact sign resolves 1e-15 deg offset",
        S.s2Sign (eq0, eq90, ncC) = 1 andalso S.s2Sign (eq0, eq90, ncD) = ~1);
      checkAntisymmetry ("near-collinear antisymmetry", eq0, eq90, ncC)
    end

  fun testEdgeCrossingsAndDistances () =
    let
      val a = S.fromLonLatDeg (~10.0, 0.0)
      val b = S.fromLonLatDeg (10.0, 0.0)
      val c = S.fromLonLatDeg (0.0, ~10.0)
      val d = S.fromLonLatDeg (0.0, 10.0)
      val oppC = S.fromLonLatDeg (180.0, ~10.0)
      val oppD = S.fromLonLatDeg (180.0, 10.0)
      (* Antimeridian crossing *)
      val amA = S.fromLonLatDeg (175.0, ~10.0)
      val amB = S.fromLonLatDeg (~175.0, 10.0)
      val amC = S.fromLonLatDeg (~175.0, ~10.0)
      val amD = S.fromLonLatDeg (175.0, 10.0)
    in
      check ("equator-meridian crossing", S.edgeCross (a, b, c, d));
      check ("opposite-hemisphere great circles do not cross",
        not (S.edgeCross (a, b, oppC, oppD)));
      check ("shared endpoint is not strict edgeCross",
        not (S.edgeCross (a, b, a, d)));
      check ("antimeridian diagonal edges cross", S.edgeCross (amA, amB, amC, amD));
      check ("edgeIntersection at (0, 0)",
        case S.edgeIntersection (a, b, c, d) of
          SOME p => S.pointApproxEqual 1.0e~12 (p, S.fromLonLatDeg (0.0, 0.0))
        | NONE => false);
      check ("edgeIntersection across antimeridian at (180, 0)",
        case S.edgeIntersection (amA, amB, amC, amD) of
          SOME p => S.pointApproxEqual 1.0e~12 (p, S.fromLonLatDeg (180.0, 0.0))
        | NONE => false);
      check ("pointToEdgeDistanceRad perpendicular to equator",
        approx (S.pointToEdgeDistanceRad (S.fromLonLatDeg (0.0, 15.0), (a, b)),
                15.0 * Math.pi / 180.0, 1.0e~12));
      check ("edgeDistanceRad disjoint equatorial arcs = 10 deg",
        approx (S.edgeDistanceRad ((S.fromLonLatDeg (0.0, 0.0), S.fromLonLatDeg (10.0, 0.0)),
                                   (S.fromLonLatDeg (20.0, 0.0), S.fromLonLatDeg (30.0, 0.0))),
                10.0 * Math.pi / 180.0, 1.0e~12));
      check ("edgeDistanceRad crossing is 0",
        Real.== (S.edgeDistanceRad ((a, b), (c, d)), 0.0))
    end

  fun testCapsAndRects () =
    let
      val np = S.fromLonLatDeg (0.0, 90.0)
      val hemi = S.capFromAxisHeight (np, 1.0)
      val cap10 = S.capFromAxisAngle (np, 10.0 * Math.pi / 180.0)
      val capArea = S.capFromAxisArea (np, 2.0 * Math.pi)
      val fijiRect = S.rectFromDeg {loLon = 177.0, loLat = ~20.0, hiLon = ~178.0, hiLat = ~16.0}
      val normRect = S.rectFromDeg {loLon = 179.0, loLat = ~18.0, hiLon = ~179.0, hiLat = ~17.0}
      val disRect = S.rectFromDeg {loLon = ~10.0, loLat = ~20.0, hiLon = 10.0, hiLat = ~16.0}
      val unionR = S.rectUnion (S.rectFromDeg {loLon = 170.0, loLat = 0.0, hiLon = 175.0, hiLat = 5.0},
                                S.rectFromDeg {loLon = ~175.0, loLat = 0.0, hiLon = ~170.0, hiLat = 5.0})
    in
      check ("hemisphere cap area = 2*pi",
        approx (S.capAreaSteradians hemi, 2.0 * Math.pi, 1.0e~12)
        andalso approx (S.capAreaSteradians capArea, 2.0 * Math.pi, 1.0e~12));
      check ("full and empty caps",
        S.capIsEmpty S.emptyCap andalso S.capIsFull S.fullCap
        andalso approx (S.capAreaSteradians S.fullCap, 4.0 * Math.pi, 1.0e~12)
        andalso Real.== (S.capAreaSteradians S.emptyCap, 0.0));
      check ("cap containment and intersection",
        S.capContains (cap10, S.fromLonLatDeg (120.0, 82.0))
        andalso not (S.capContains (cap10, S.fromLonLatDeg (120.0, 79.0)))
        andalso S.capContainsCap (hemi, cap10)
        andalso S.capIntersects (hemi, cap10));
      check ("capGetRectBound polar cap covers full longitude",
        let
          val rb = S.capGetRectBound cap10
          val b = S.rectBoundsDeg rb
        in
          approx (#loLat b, 80.0, 1.0e~9) andalso approx (#hiLat b, 90.0, 1.0e~9)
          andalso approx (#loLon b, ~180.0, 1.0e~9) andalso approx (#hiLon b, 180.0, 1.0e~9)
        end);
      check ("antimeridian rect inverted and containment",
        S.rectIsInverted fijiRect
        andalso S.rectContains (fijiRect, S.fromLonLatDeg (180.0, ~18.0))
        andalso S.rectContains (fijiRect, S.fromLonLatDeg (~179.0, ~18.0))
        andalso not (S.rectContains (fijiRect, S.fromLonLatDeg (0.0, ~18.0)))
        andalso S.rectContainsRect (fijiRect, normRect)
        andalso S.rectIntersects (fijiRect, normRect)
        andalso not (S.rectIntersects (fijiRect, disRect)));
      check ("antimeridian rectCenter on 180",
        let val (lon, lat) = S.toLonLatDeg (S.rectCenter (S.rectFromDeg {loLon = 170.0, loLat = ~10.0, hiLon = ~170.0, hiLat = 10.0}))
        in approx (Real.abs lon, 180.0, 1.0e~11) andalso approx (lat, 0.0, 1.0e~11) end);
      check ("rectUnion across antimeridian chooses shorter span",
        S.rectIsInverted unionR andalso S.rectContains (unionR, S.fromLonLatDeg (180.0, 2.0)));
      check ("rectAreaSteradians exact",
        let
          val r = S.rectFromDeg {loLon = 0.0, loLat = 0.0, hiLon = 90.0, hiLat = 90.0}
        in
          approx (S.rectAreaSteradians r, 0.5 * Math.pi, 1.0e~12)
        end)
    end

  fun testLoops () =
    let
      (* Octant triangle: 1/8 of sphere = pi/2 sr *)
      val octant = S.loopFromPoints (Vector.fromList [
        S.fromLonLatDeg (0.0, 0.0),
        S.fromLonLatDeg (90.0, 0.0),
        S.fromLonLatDeg (0.0, 90.0)
      ])
      val octInv = S.loopInvert octant
      (* Tiny triangle of 1e-6 rad legs: area ~ 0.5 * 1e-12 sr *)
      val eps = 1.0e~6 * 180.0 / Math.pi
      val tinyTri = S.loopFromPoints (Vector.fromList [
        S.fromLonLatDeg (0.0, 0.0),
        S.fromLonLatDeg (eps, 0.0),
        S.fromLonLatDeg (0.0, eps)
      ])
      (* Polar cap 64-gon at 80N *)
      val polar64 =
        S.loopFromPoints (Vector.tabulate (64, fn i =>
          S.fromLonLatDeg (Real.fromInt i * 360.0 / 64.0, 80.0)))
    in
      check ("octant area = pi/2 and complement = 7*pi/2",
        approx (S.loopAreaSteradians octant, 0.5 * Math.pi, 1.0e~12)
        andalso approx (S.loopAreaSteradians octInv, 3.5 * Math.pi, 1.0e~12)
        andalso not (S.loopIsHole octant) andalso S.loopIsHole octInv);
      check ("octant perimeter = 3*pi/2",
        approx (S.loopLengthRadians octant, 1.5 * Math.pi, 1.0e~12));
      check ("octant PIP interior and exterior (including antipode)",
        S.loopContainsPoint (octant, S.fromLonLatDeg (45.0, 45.0))
        andalso not (S.loopContainsPoint (octant, S.fromLonLatDeg (~45.0, 45.0)))
        andalso not (S.loopContainsPoint (octant, S.fromLonLatDeg (~135.0, ~45.0)))
        andalso S.loopContainsPoint (octInv, S.fromLonLatDeg (~135.0, ~45.0)));
      check ("L'Huilier tiny triangle area accurate to 1e-15 sr",
        approx (S.loopAreaSteradians tinyTri, 0.5e~12, 1.0e~15));
      check ("polar cap contains North Pole and excludes South Pole",
        S.loopContainsPoint (polar64, S.fromLonLatDeg (0.0, 90.0))
        andalso not (S.loopContainsPoint (polar64, S.fromLonLatDeg (0.0, ~90.0)))
        andalso S.loopAreaSteradians polar64 > 0.09 andalso S.loopAreaSteradians polar64 < 0.10);
      raises ("< 3 distinct points rejected", isInvalid, fn () =>
        ignore (S.loopFromPoints (Vector.fromList [S.fromLonLatDeg (0.0, 0.0), S.fromLonLatDeg (1.0, 0.0)])))
    end

  fun testWideLoopsCapsAndUnionRegressions () =
    let
      (* Spherical lune with antipodal opposite vertices (0,0) and (180,0): exact area = 2*pi/3 *)
      val lune = S.loopFromPoints (Vector.fromList [
        S.fromLonLatDeg (0.0, 0.0),
        S.fromLonLatDeg (90.0, ~30.0),
        S.fromLonLatDeg (180.0, 0.0),
        S.fromLonLatDeg (90.0, 30.0)
      ])
      (* Non-polar C-shaped equatorial belt spanning 350 deg across the antimeridian *)
      val wideBelt = S.loopFromPoints (Vector.fromList [
        S.fromLonLatDeg (~100.0, ~5.0),
        S.fromLonLatDeg (0.0, ~5.0),
        S.fromLonLatDeg (100.0, ~5.0),
        S.fromLonLatDeg (150.0, ~5.0),
        S.fromLonLatDeg (~110.0, ~5.0),
        S.fromLonLatDeg (~110.0, 5.0),
        S.fromLonLatDeg (150.0, 5.0),
        S.fromLonLatDeg (100.0, 5.0),
        S.fromLonLatDeg (0.0, 5.0),
        S.fromLonLatDeg (~100.0, 5.0)
      ])
      (* Two longitude intervals overlapping at both ends -> full 360 deg circle *)
      val rA = S.rectFromDeg {loLon = ~120.0, loLat = ~10.0, hiLon = 120.0, hiLat = 10.0}
      val rB = S.rectFromDeg {loLon = 90.0, loLat = ~10.0, hiLon = ~90.0, hiLat = 10.0}
      val uFull = S.rectUnion (rA, rB)
      (* Wide rect whose farthest point from rectCenter is on the boundary meridian at interior lat ~ -16 deg *)
      val wideRect = S.rectFromDeg {loLon = ~150.0, loLat = ~70.0, hiLon = 150.0, hiLat = 80.0}
      val wideCap = S.rectGetCapBound wideRect
    in
      check ("lune with antipodal opposite vertices has exact area 2*pi/3",
        approx (S.loopAreaSteradians lune, 2.0 * Math.pi / 3.0, 1.0e~12));
      check ("wide 350-deg non-polar loop rectBound and PIP include antimeridian and exclude gap",
        S.loopContainsPoint (wideBelt, S.fromLonLatDeg (180.0, 0.0))
        andalso S.loopContainsPoint (wideBelt, S.fromLonLatDeg (0.0, 0.0))
        andalso not (S.loopContainsPoint (wideBelt, S.fromLonLatDeg (~105.0, 0.0)))
        andalso not (S.loopContainsPoint (wideBelt, S.fromLonLatDeg (0.0, 90.0))));
      check ("double-ended overlapping rectUnion produces full 360-deg longitude band",
        S.rectContains (uFull, S.fromLonLatDeg (0.0, 0.0))
        andalso S.rectContains (uFull, S.fromLonLatDeg (180.0, 0.0))
        andalso approx (S.rectAreaSteradians uFull,
                        2.0 * Math.pi * (Math.sin (10.0 * Math.pi / 180.0) - Math.sin (~10.0 * Math.pi / 180.0)),
                        1.0e~12));
      check ("rectGetCapBound encloses interior meridian extremum on wide rect",
        S.capContains (wideCap, S.fromLonLatDeg (150.0, ~16.0))
        andalso S.capContains (wideCap, S.fromLonLatDeg (~150.0, ~16.0))
        andalso S.capContains (wideCap, S.fromLonLatDeg (0.0, 80.0))
        andalso S.capContains (wideCap, S.fromLonLatDeg (0.0, ~70.0)))
    end

  val tests =
    Test.describe "gis/sphere-predicates"
      [Test.it "points-and-vectors" testPointsAndVectors,
       Test.it "s2-sign-sos" testS2Sign,
       Test.it "edge-crossings-and-distances" testEdgeCrossingsAndDistances,
       Test.it "caps-and-rects" testCapsAndRects,
       Test.it "loops" testLoops,
       Test.it "wide-loops-caps-and-union-regressions" testWideLoopsCapsAndUnionRegressions]
end

structure GisSpherePredicatesMain =
  Main (struct val name = "gis/sphere-predicates" val tests = GisSpherePredicatesTests.tests end)
val () = GisSpherePredicatesMain.main ()
