(* libraries: test/unit math/float geom2d gis *)
(* Unit tests for Geodesy: ellipsoids, Karney 2013 geodesics, rhumb lines,
   Haversine, Vincenty, and ECEF/ENU/NED reference frames (docs/plans/lib/gis.md, M6). *)
structure GisGeodesyTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure D = Geodesy

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun relApprox (a, b, relEps, absEps) =
    Real.abs (a - b) <= absEps + relEps * Real.max (Real.abs a, Real.abs b)

  fun isGisErr code (E.GisError {code = c, ...}) = c = code
    | isGisErr _ _ = false

  fun angClose (a, b, eps) =
    let
      val d = Real.rem (a - b, 360.0)
      val d1 = if d > 180.0 then d - 360.0 else if d <= ~180.0 then d + 360.0 else d
    in
      Real.abs d1 <= eps
    end

  fun testEllipsoids () =
    let
      val w = D.wgs84
      val rAuthWgs = D.authalicRadius w
      val wgsTotalArea = 4.0 * Math.pi * rAuthWgs * rAuthWgs
      val c = D.customEllipsoid {name = "Test", a = 6378000.0, invF = 300.0}
    in
      check ("WGS84 constants",
        approx (#a w, 6378137.0, 1.0e~12)
        andalso approx (#invF w, 298.257223563, 1.0e~12)
        andalso approx (#a D.grs80, 6378137.0, 1.0e~12)
        andalso approx (#invF D.grs80, 298.257222101, 1.0e~12)
        andalso approx (D.semiMinor w, 6356752.314245179, 1.0e~8)
        andalso approx (D.eccentricitySq w, 0.0066943799901413165, 1.0e~15)
        andalso approx (D.secondEccentricitySq w, 0.006739496742276434, 1.0e~15));
      check ("WGS84 authalic area 510065621724088.5 m^2",
        relApprox (wgsTotalArea, 510065621724088.509, 1.0e~14, 1.0));
      check ("GRS80 and other built-in ellipsoids positive semi-minor",
        D.semiMinor D.grs80 < #a D.grs80
        andalso D.semiMinor D.clarke1866 < #a D.clarke1866
        andalso D.semiMinor D.bessel1841 < #a D.bessel1841
        andalso D.semiMinor D.airy1830 < #a D.airy1830
        andalso D.semiMinor D.intl1924 < #a D.intl1924
        andalso D.semiMinor D.krassowsky1940 < #a D.krassowsky1940
        andalso D.semiMinor D.everest1830 < #a D.everest1830);
      check ("sphere ellipsoid helpers",
        approx (#a D.sphere, 6371008.7714, 1.0e~9)
        andalso Real.== (D.flattening D.sphere, 0.0)
        andalso Real.== (D.semiMinor D.sphere, #a D.sphere)
        andalso Real.== (D.eccentricitySq D.sphere, 0.0)
        andalso Real.== (D.secondEccentricitySq D.sphere, 0.0)
        andalso approx (D.authalicRadius D.sphere, #a D.sphere, 1.0e~9));
      check ("custom ellipsoid flattening",
        approx (D.flattening c, 1.0 / 300.0, 1.0e~15));
      raises ("customEllipsoid rejects non-positive a", isGisErr E.InvalidCrs, fn () =>
        D.customEllipsoid {name = "bad", a = 0.0, invF = 0.0});
      raises ("customEllipsoid rejects invF in (0, 1)", isGisErr E.InvalidCrs, fn () =>
        D.customEllipsoid {name = "bad", a = 6378137.0, invF = 0.5});
      raises ("customEllipsoid rejects NaN", isGisErr E.InvalidCrs, fn () =>
        D.customEllipsoid {name = "bad", a = Real.posInf - Real.posInf, invF = 0.0})
    end

  fun testKarneyGeodesics () =
    let
      (* Coincident *)
      val r0 = D.inverse D.wgs84 {lat1Deg = 37.7749, lon1Deg = ~122.4194, lat2Deg = 37.7749, lon2Deg = ~122.4194}
      (* Short 1 m along equator *)
      val dLon1m = 1.0 / (6378137.0 * Math.pi / 180.0)
      val rShort = D.inverse D.wgs84 {lat1Deg = 0.0, lon1Deg = 0.0, lat2Deg = 0.0, lon2Deg = dLon1m}
      (* Very short ~1 mm at mid-latitude *)
      val rMm = D.inverse D.wgs84 {lat1Deg = 45.0, lon1Deg = 10.0, lat2Deg = 45.00000001, lon2Deg = 10.00000001}
      val dMm = D.direct D.wgs84 {latDeg = 45.0, lonDeg = 10.0, aziDeg = #azi1Deg rMm, sMeters = #sMeters rMm}
      (* Trans-oceanic JFK -> SIN (checked against GeographicLib) *)
      val rJfk = D.inverse D.wgs84 {lat1Deg = 40.64, lon1Deg = ~73.78, lat2Deg = 1.36, lon2Deg = 103.99}
      val dJfk = D.direct D.wgs84 {latDeg = 40.64, lonDeg = ~73.78, aziDeg = #azi1Deg rJfk, sMeters = #sMeters rJfk}
      (* Near-antipodal Wellington -> Salamanca *)
      val rWel = D.inverse D.wgs84 {lat1Deg = ~41.3, lon1Deg = 174.8, lat2Deg = 40.96, lon2Deg = ~5.66}
      val dWel = D.direct D.wgs84 {latDeg = ~41.3, lonDeg = 174.8, aziDeg = #azi1Deg rWel, sMeters = #sMeters rWel}
      (* Near-antipodal (-30, 0) -> (29.999, 179.999) *)
      val rAnti = D.inverse D.wgs84 {lat1Deg = ~30.0, lon1Deg = 0.0, lat2Deg = 29.999, lon2Deg = 179.999}
      val dAnti = D.direct D.wgs84 {latDeg = ~30.0, lonDeg = 0.0, aziDeg = #azi1Deg rAnti, sMeters = #sMeters rAnti}
      (* Equatorial conjugate > 180*(1-f): 179.5 deg leaves equator *)
      val rEqConj = D.inverse D.wgs84 {lat1Deg = 0.0, lon1Deg = 0.0, lat2Deg = 0.0, lon2Deg = 179.5}
      val dEqConj = D.direct D.wgs84 {latDeg = 0.0, lonDeg = 0.0, aziDeg = #azi1Deg rEqConj, sMeters = #sMeters rEqConj}
      (* Exact antipodal on equator: goes over pole *)
      val rEq180 = D.inverse D.wgs84 {lat1Deg = 0.0, lon1Deg = 0.0, lat2Deg = 0.0, lon2Deg = 180.0}
      (* Pole to pole: half meridional circumference 20003931.458625 m *)
      val rPole = D.inverse D.wgs84 {lat1Deg = ~90.0, lon1Deg = 0.0, lat2Deg = 90.0, lon2Deg = 45.0}
      (* Symmetry p1 <-> p2 *)
      val rRev = D.inverse D.wgs84 {lat1Deg = 1.36, lon1Deg = 103.99, lat2Deg = 40.64, lon2Deg = ~73.78}
      (* Antimeridian crossing: lon1 = 179, lon2 = -179 *)
      val rAntiMer = D.inverse D.wgs84 {lat1Deg = 20.0, lon1Deg = 179.0, lat2Deg = 20.0, lon2Deg = ~179.0}
      val rAntiMer2 = D.inverse D.wgs84 {lat1Deg = 20.0, lon1Deg = ~1.0, lat2Deg = 20.0, lon2Deg = 1.0}
    in
      check ("coincident inverse is zero",
        approx (#sMeters r0, 0.0, 1.0e~12)
        andalso approx (#m12 r0, 0.0, 1.0e~12)
        andalso approx (#M12 r0, 1.0, 1.0e~12)
        andalso approx (#M21 r0, 1.0, 1.0e~12));
      check ("short 1 m equatorial geodesic",
        approx (#sMeters rShort, 1.0, 1.0e~10)
        andalso angClose (#azi1Deg rShort, 90.0, 1.0e~10)
        andalso angClose (#azi2Deg rShort, 90.0, 1.0e~10));
      check ("short ~1 mm round-trip",
        approx (#latDeg dMm, 45.00000001, 1.0e~12)
        andalso angClose (#lonDeg dMm, 10.00000001, 1.0e~12));
      check ("JFK->SIN GeographicLib distance & round-trip < 1e-8 m",
        approx (#sMeters rJfk, 15347512.940513, 1.0e~5)
        andalso approx (#latDeg dJfk, 1.36, 1.0e~11)
        andalso angClose (#lonDeg dJfk, 103.99, 1.0e~11)
        andalso angClose (#azi2Deg dJfk, #azi2Deg rJfk, 1.0e~9)
        andalso relApprox (#S12 dJfk, #S12 rJfk, 1.0e~12, 1.0));
      check ("Wellington->Salamanca near-antipodal round-trip < 1e-8 m",
        approx (#sMeters rWel, 19956665.486843, 1.0e~5)
        andalso approx (#latDeg dWel, 40.96, 1.0e~11)
        andalso angClose (#lonDeg dWel, ~5.66, 1.0e~11)
        andalso angClose (#azi2Deg dWel, #azi2Deg rWel, 1.0e~9));
      check ("near-antipodal (-30, 0)->(29.999, 179.999) round-trip",
        approx (#latDeg dAnti, 29.999, 1.0e~10)
        andalso angClose (#lonDeg dAnti, 179.999, 1.0e~10)
        andalso relApprox (#S12 dAnti, #S12 rAnti, 1.0e~12, 1.0));
      check ("equatorial 179.5 deg leaves equator and round-trips",
        Real.abs (#azi1Deg rEqConj - 90.0) > 10.0
        andalso approx (#latDeg dEqConj, 0.0, 1.0e~11)
        andalso angClose (#lonDeg dEqConj, 179.5, 1.0e~11)
        andalso #sMeters rEqConj < #a D.wgs84 * (179.5 * Math.pi / 180.0));
      check ("equatorial 180 deg equals half meridian circumference",
        approx (#sMeters rEq180, 20003931.458625, 1.0e~5));
      check ("pole-to-pole equals half meridian circumference",
        approx (#sMeters rPole, 20003931.458625, 1.0e~5));
      check ("inverse reversal symmetry",
        approx (#sMeters rJfk, #sMeters rRev, 1.0e~8)
        andalso approx (#m12 rJfk, #m12 rRev, 1.0e~8)
        andalso approx (#M12 rJfk, #M21 rRev, 1.0e~12)
        andalso relApprox (#S12 rJfk, ~(#S12 rRev), 1.0e~12, 1.0)
        andalso angClose (#azi1Deg rRev, #azi2Deg rJfk + 180.0, 1.0e~9));
      check ("antimeridian longitudinal invariance",
        approx (#sMeters rAntiMer, #sMeters rAntiMer2, 1.0e~9))
    end

  fun testSamplingAndPolygonArea () =
    let
      val line = D.geodesicLine D.wgs84 {
        lat1Deg = 51.5074, lon1Deg = ~0.1278,
        lat2Deg = 35.6762, lon2Deg = 139.6503,
        nSegments = 10
      }
      val invTotal = D.inverse D.wgs84 {
        lat1Deg = 51.5074, lon1Deg = ~0.1278,
        lat2Deg = 35.6762, lon2Deg = 139.6503
      }
      val pMid = Vector.sub (line, 5)
      val inv1 = D.inverse D.wgs84 {lat1Deg = 51.5074, lon1Deg = ~0.1278, lat2Deg = #y pMid, lon2Deg = #x pMid}
      val inv2 = D.inverse D.wgs84 {lat1Deg = #y pMid, lon1Deg = #x pMid, lat2Deg = 35.6762, lon2Deg = 139.6503}

      (* Whole-ellipsoid WGS84 area = 510065621724088.5 m^2 via polar/equatorial cap checks *)
      val wgsArea = 4.0 * Math.pi * D.authalicRadius D.wgs84 * D.authalicRadius D.wgs84
      (* 1) Northern hemisphere along equator *)
      val hemiNorth = Vector.fromList [G.xy (0.0, 0.0), G.xy (120.0, 0.0), G.xy (~120.0, 0.0), G.xy (0.0, 0.0)]
      val northStats = D.polygonArea D.wgs84 hemiNorth
      (* 2) Partition northern hemisphere into a polar cap (lat=45 64-gon) + equatorial collar *)
      val nCap = 64
      val capRing = Vector.tabulate (nCap + 1, fn i =>
        let val lon = ~180.0 + (360.0 * Real.fromInt (i mod nCap) / Real.fromInt nCap)
        in G.xy (lon, 45.0) end)
      val capStats = D.polygonArea D.wgs84 capRing
      (* Equatorial collar: bottom along equator (east) + top along capRing reversed (west) *)
      (* Or sum 64 geodesic quads between equator and capRing! *)
      val collarArea =
        let
          fun quad i =
            let
              val l1 = ~180.0 + (360.0 * Real.fromInt i / Real.fromInt nCap)
              val l2 = ~180.0 + (360.0 * Real.fromInt ((i + 1) mod nCap) / Real.fromInt nCap)
              val q = Vector.fromList [G.xy (l1, 0.0), G.xy (l2, 0.0), G.xy (l2, 45.0), G.xy (l1, 45.0)]
            in
              #areaSqMeters (D.polygonArea D.wgs84 q)
            end
          fun sumQuads (i, acc) = if i >= nCap then acc else sumQuads (i + 1, acc + quad i)
        in
          sumQuads (0, 0.0)
        end
      val northReconstructed = #areaSqMeters capStats + collarArea
      (* Also check geomPolygonArea with hole & MultiPolygon *)
      val outer = Vector.fromList [G.xy (0.0, 0.0), G.xy (2.0, 0.0), G.xy (2.0, 2.0), G.xy (0.0, 2.0), G.xy (0.0, 0.0)]
      val hole = Vector.fromList [G.xy (0.5, 0.5), G.xy (0.5, 1.5), G.xy (1.5, 1.5), G.xy (1.5, 0.5), G.xy (0.5, 0.5)]
      val polyWithHole = G.polygon {exterior = outer, holes = Vector.fromList [hole]}
      val outerOnly = D.polygonArea D.wgs84 outer
      val holeOnly = D.polygonArea D.wgs84 hole
      val geomStats = D.geomPolygonArea D.wgs84 polyWithHole
      val multiStats = D.geomPolygonArea D.wgs84 (G.multiPolygon (Vector.fromList [
        {exterior = outer, holes = Vector.fromList [hole]},
        {exterior = hole, holes = Vector.fromList []}
      ]))
      (* Pole-crossing triangles: edge (180, 89)->(0, 89) crosses North Pole,
         and (0, -89)->(180, -89) crosses South Pole. Verifies Karney S12 meridian fix! *)
      val nPoleTri = Vector.fromList [G.xy (0.0, 89.0), G.xy (90.0, 89.0), G.xy (180.0, 89.0), G.xy (0.0, 89.0)]
      val sPoleTri = Vector.fromList [G.xy (0.0, ~89.0), G.xy (180.0, ~89.0), G.xy (90.0, ~89.0), G.xy (0.0, ~89.0)]
      val nPole45Tri = Vector.fromList [G.xy (0.0, 45.0), G.xy (90.0, 45.0), G.xy (180.0, 45.0), G.xy (0.0, 45.0)]
      val nPoleStats = D.polygonArea D.sphere nPoleTri
      val sPoleStats = D.polygonArea D.sphere sPoleTri
      val nPole45Stats = D.polygonArea D.sphere nPole45Tri
      val nPoleWgsStats = D.polygonArea D.wgs84 nPoleTri
      (* Also check inverse S12 directly on pole-crossing meridian *)
      val rOverPole = D.inverse D.sphere {lat1Deg = 80.0, lon1Deg = 0.0, lat2Deg = 80.0, lon2Deg = 180.0}
      val dOverPole = D.direct D.sphere {latDeg = 80.0, lonDeg = 0.0, aziDeg = #azi1Deg rOverPole, sMeters = #sMeters rOverPole}
      val wp = D.geodesicWaypoints D.wgs84 {latDeg = 0.0, lonDeg = 0.0, aziDeg = 90.0, sMeters = 1000.0, nSegments = 4}
    in
      check ("geodesicLine count and midpoint bisects distance",
        Vector.length line = 11
        andalso approx (#sMeters inv1, 0.5 * #sMeters invTotal, 1.0e~7)
        andalso approx (#sMeters inv2, 0.5 * #sMeters invTotal, 1.0e~7)
        andalso angClose (#azi1Deg inv1, #azi1Deg invTotal, 1.0e~9));
      check ("geodesicWaypoints length",
        Vector.length wp = 5);
      check ("WGS84 northern hemisphere area matches half ellipsoid",
        relApprox (#areaSqMeters northStats, 0.5 * wgsArea, 1.0e~13, 1.0)
        andalso relApprox (2.0 * #areaSqMeters northStats, 510065621724088.5, 1.0e~13, 1.0));
      check ("WGS84 polar cap + equatorial collar == half ellipsoid, 2x == 510065621724088.5 m^2",
        #areaSqMeters capStats > 0.0
        andalso collarArea > 0.0
        andalso relApprox (2.0 * northReconstructed, 510065621724088.5, 1.0e~12, 1.0));
      check ("pole-crossing triangles have exact spherical/ellipsoidal area (no quarter-Earth S12 bug)",
        relApprox (#areaSqMeters nPoleStats, 12364973492.834129, 1.0e~9, 1.0)
        andalso relApprox (#areaSqMeters sPoleStats, 12364973492.834129, 1.0e~9, 1.0)
        andalso relApprox (#areaSqMeters nPole45Stats, 27587792270502.816406, 1.0e~9, 1.0)
        andalso #areaSqMeters nPoleWgsStats > 1.2e10 andalso #areaSqMeters nPoleWgsStats < 1.3e10);
      check ("pole-crossing meridian inverse and direct S12 agree",
        relApprox (#S12 rOverPole, #S12 dOverPole, 1.0e~10, 1.0));
      check ("geomPolygonArea subtracts hole and sums MultiPolygon",
        relApprox (#areaSqMeters geomStats, #areaSqMeters outerOnly - Real.abs (#areaSqMeters holeOnly), 1.0e~12, 1.0)
        andalso relApprox (#areaSqMeters multiStats, #areaSqMeters outerOnly, 1.0e~12, 1.0));
      check ("geodesicLength of outer ring equals polygonArea perimeter",
        approx (D.geodesicLength D.wgs84 (G.polygon {exterior = outer, holes = Vector.fromList []}),
                #perimeterMeters outerOnly, 1.0e~8))
    end

  fun testRhumbHaversineVincenty () =
    let
      val rInv = D.rhumbInverse D.wgs84 {lat1Deg = 40.0, lon1Deg = ~74.0, lat2Deg = 51.5, lon2Deg = ~0.1}
      val rDir = D.rhumbDirect D.wgs84 {latDeg = 40.0, lonDeg = ~74.0, aziDeg = #aziDeg rInv, sMeters = #sMeters rInv}
      (* Small dphi rhumb check *)
      val rSmall = D.rhumbInverse D.wgs84 {lat1Deg = 35.0, lon1Deg = 10.0, lat2Deg = 35.00001, lon2Deg = 10.00002}
      val rSmallDir = D.rhumbDirect D.wgs84 {latDeg = 35.0, lonDeg = 10.0, aziDeg = #aziDeg rSmall, sMeters = #sMeters rSmall}
      (* Parallel rhumb *)
      val rPar = D.rhumbInverse D.wgs84 {lat1Deg = 45.0, lon1Deg = 0.0, lat2Deg = 45.0, lon2Deg = 10.0}
      val rParDir = D.rhumbDirect D.wgs84 {latDeg = 45.0, lonDeg = 0.0, aziDeg = 90.0, sMeters = #sMeters rPar}
      (* Rhumb area check on sphere: zone between lat=10 and lat=40, dlon = 1 rad *)
      val dlonDeg = 180.0 / Math.pi
      val rZoneTop = D.rhumbInverse D.sphere {lat1Deg = 40.0, lon1Deg = 0.0, lat2Deg = 40.0, lon2Deg = dlonDeg}
      val rZoneBot = D.rhumbInverse D.sphere {lat1Deg = 10.0, lon1Deg = 0.0, lat2Deg = 10.0, lon2Deg = dlonDeg}
      val sphAreaExpected = #a D.sphere * #a D.sphere * (Math.sin (40.0 * Math.pi / 180.0) - Math.sin (10.0 * Math.pi / 180.0))
      (* Haversine vs Karney on sphere *)
      val hv = D.haversine {lat1Deg = 37.7749, lon1Deg = ~122.4194, lat2Deg = 48.8566, lon2Deg = 2.3522}
      val sphKarney = D.inverse D.sphere {lat1Deg = 37.7749, lon1Deg = ~122.4194, lat2Deg = 48.8566, lon2Deg = 2.3522}
      (* Vincenty *)
      val vInv = D.vincentyInverse D.wgs84 {lat1Deg = 37.7749, lon1Deg = ~122.4194, lat2Deg = 48.8566, lon2Deg = 2.3522}
      val kInv = D.inverse D.wgs84 {lat1Deg = 37.7749, lon1Deg = ~122.4194, lat2Deg = 48.8566, lon2Deg = 2.3522}
      val vDir = D.vincentyDirect D.wgs84 {latDeg = 37.7749, lonDeg = ~122.4194, aziDeg = #azi1Deg kInv, sMeters = #sMeters kInv}
      val vAnti = D.vincentyInverse D.wgs84 {lat1Deg = 0.0, lon1Deg = 0.0, lat2Deg = 0.0, lon2Deg = 179.99}
      val vSamePole = D.vincentyInverse D.wgs84 {lat1Deg = 90.0, lon1Deg = 0.0, lat2Deg = 90.0, lon2Deg = 90.0}
      val rTiny = D.rhumbInverse D.wgs84 {lat1Deg = 45.0, lon1Deg = 10.0, lat2Deg = 45.0 + 1.0e~8, lon2Deg = 10.0 + 1.0e~8}
      val rTinyDir = D.rhumbDirect D.wgs84 {latDeg = 45.0, lonDeg = 10.0, aziDeg = #aziDeg rTiny, sMeters = #sMeters rTiny}
    in
      check ("rhumb direct/inverse round-trip",
        approx (#latDeg rDir, 51.5, 1.0e~10)
        andalso angClose (#lonDeg rDir, ~0.1, 1.0e~10)
        andalso relApprox (#S12 rDir, #S12 rInv, 1.0e~12, 1.0));
      check ("rhumb small dphi round-trip",
        approx (#latDeg rSmallDir, 35.00001, 1.0e~11)
        andalso angClose (#lonDeg rSmallDir, 10.00002, 1.0e~11));
      check ("rhumb tiny 1e-8 deg dphi avoids psi2-psi1 cancellation",
        approx (#latDeg rTinyDir, 45.0 + 1.0e~8, 1.0e~12)
        andalso angClose (#lonDeg rTinyDir, 10.0 + 1.0e~8, 1.0e~12));
      check ("rhumb parallel round-trip",
        approx (#latDeg rParDir, 45.0, 1.0e~12)
        andalso angClose (#lonDeg rParDir, 10.0, 1.0e~12)
        andalso angClose (#aziDeg rPar, 90.0, 1.0e~12));
      check ("rhumb S12 zone area on sphere",
        relApprox (#S12 rZoneTop - #S12 rZoneBot, sphAreaExpected, 1.0e~13, 1.0));
      check ("haversine matches Karney on sphere",
        approx (hv, #sMeters sphKarney, 1.0e~7));
      check ("vincentyInverse matches Karney on standard pair",
        case vInv of
          SOME v =>
            approx (#sMeters v, #sMeters kInv, 1.0e~4)
            andalso angClose (#azi1Deg v, #azi1Deg kInv, 1.0e~7)
        | NONE => false);
      check ("vincentyDirect matches Karney",
        approx (#latDeg vDir, 48.8566, 1.0e~8)
        andalso angClose (#lonDeg vDir, 2.3522, 1.0e~8));
      check ("vincentyInverse returns NONE on nearly antipodal equatorial pair",
        not (isSome vAnti));
      check ("vincentyInverse returns 0 distance for coincident poles with different longitudes",
        case vSamePole of
          SOME v => approx (#sMeters v, 0.0, 1.0e~12)
        | NONE => false)
    end

  fun testReferenceFrames () =
    let
      val pts = [
        {latDeg = 0.0, lonDeg = 0.0, altMeters = 0.0},
        {latDeg = 45.123456, lonDeg = ~122.654321, altMeters = 1234.5},
        {latDeg = 89.999, lonDeg = 45.0, altMeters = 50000.0},
        {latDeg = ~90.0, lonDeg = 0.0, altMeters = ~500.0},
        {latDeg = ~33.8688, lonDeg = 151.2093, altMeters = 20200000.0},
        {latDeg = 0.1, lonDeg = 180.0, altMeters = ~6000000.0}
      ]
      fun roundTripOk p =
        let
          val e = D.geodeticToEcef D.wgs84 p
          val g = D.ecefToGeodetic D.wgs84 e
          val e2 = D.geodeticToEcef D.wgs84 g
          val dx = #x e2 - #x e
          val dy = #y e2 - #y e
          val dz = #z e2 - #z e
          val dist = Math.sqrt (dx * dx + dy * dy + dz * dz)
        in
          dist < 1.0e~8
          andalso approx (#latDeg g, #latDeg p, 1.0e~11)
          andalso approx (#altMeters g, #altMeters p, 1.0e~8)
          andalso (Real.abs (#latDeg p) >= 89.999999 orelse angClose (#lonDeg g, #lonDeg p, 1.0e~11))
        end
      val origin = {latDeg = 37.7749, lonDeg = ~122.4194, altMeters = 100.0}
      val enuPt = {east = 1234.5, north = ~678.9, up = 45.6}
      val ecefFromEnu = D.enuToEcef D.wgs84 origin enuPt
      val enuBack = D.ecefToEnu D.wgs84 origin ecefFromEnu
      val nedFromEcef = D.ecefToNed D.wgs84 origin ecefFromEnu
      val ecefFromNed = D.nedToEcef D.wgs84 origin nedFromEcef
      val orgEcef = D.geodeticToEcef D.wgs84 origin
      val normSqEcef =
        let
          val dx = #x ecefFromEnu - #x orgEcef
          val dy = #y ecefFromEnu - #y orgEcef
          val dz = #z ecefFromEnu - #z orgEcef
        in
          dx * dx + dy * dy + dz * dz
        end
      val normSqEnu = #east enuPt * #east enuPt + #north enuPt * #north enuPt + #up enuPt * #up enuPt
    in
      check ("geodetic <-> ECEF round-trip across poles, deep interior, and GPS orbit",
        List.all roundTripOk pts);
      check ("ECEF <-> ENU <-> NED round-trip and isometry",
        approx (#east enuBack, #east enuPt, 1.0e~9)
        andalso approx (#north enuBack, #north enuPt, 1.0e~9)
        andalso approx (#up enuBack, #up enuPt, 1.0e~9)
        andalso approx (#north nedFromEcef, #north enuPt, 1.0e~9)
        andalso approx (#east nedFromEcef, #east enuPt, 1.0e~9)
        andalso approx (#down nedFromEcef, ~(#up enuPt), 1.0e~9)
        andalso approx (#x ecefFromNed, #x ecefFromEnu, 1.0e~9)
        andalso approx (#y ecefFromNed, #y ecefFromEnu, 1.0e~9)
        andalso approx (#z ecefFromNed, #z ecefFromEnu, 1.0e~9)
        andalso approx (Math.sqrt normSqEcef, Math.sqrt normSqEnu, 1.0e~9));
      let
        val gOrigin = D.ecefToGeodetic D.wgs84 {x = 0.0, y = 0.0, z = 0.0}
        val eOriginBack = D.geodeticToEcef D.wgs84 gOrigin
      in
        check ("ECEF origin (0, 0, 0) round-trips back to (0, 0, 0) via pole",
          approx (#altMeters gOrigin, ~(D.semiMinor D.wgs84), 1.0e~9)
          andalso approx (#latDeg gOrigin, 90.0, 1.0e~9)
          andalso approx (#x eOriginBack, 0.0, 1.0e~8)
          andalso approx (#y eOriginBack, 0.0, 1.0e~8)
          andalso approx (#z eOriginBack, 0.0, 1.0e~8))
      end
    end

  fun testErrors () =
    let
      val degenEll = D.customEllipsoid {name = "FlatDisk", a = 6378137.0, invF = 1.0}
    in
      raises ("direct rejects lat > 90", isGisErr E.ProjectionDomain, fn () =>
        D.direct D.wgs84 {latDeg = 90.1, lonDeg = 0.0, aziDeg = 0.0, sMeters = 100.0});
      raises ("inverse rejects NaN", isGisErr E.ProjectionDomain, fn () =>
        D.inverse D.wgs84 {lat1Deg = Real.posInf - Real.posInf, lon1Deg = 0.0, lat2Deg = 0.0, lon2Deg = 0.0});
      raises ("geodesicLine rejects nSegments = 0", isGisErr E.InvalidGeometry, fn () =>
        D.geodesicLine D.wgs84 {lat1Deg = 0.0, lon1Deg = 0.0, lat2Deg = 1.0, lon2Deg = 1.0, nSegments = 0});
      raises ("rhumbDirect rejects path past pole", isGisErr E.ProjectionDomain, fn () =>
        D.rhumbDirect D.wgs84 {latDeg = 89.0, lonDeg = 0.0, aziDeg = 0.0, sMeters = 500000.0});
      raises ("geodeticToEcef rejects degenerate invF = 1.0 ellipsoid", isGisErr E.ProjectionDomain, fn () =>
        D.geodeticToEcef degenEll {latDeg = 90.0, lonDeg = 0.0, altMeters = 0.0})
    end

  val tests =
    Test.describe "gis/geodesy"
      [Test.it "ellipsoids" testEllipsoids,
       Test.it "karney-geodesics" testKarneyGeodesics,
       Test.it "sampling-and-polygon-area" testSamplingAndPolygonArea,
       Test.it "rhumb-haversine-vincenty" testRhumbHaversineVincenty,
       Test.it "reference-frames" testReferenceFrames,
       Test.it "errors" testErrors]
end

structure GisGeodesyMain = Main (struct val name = "gis/geodesy" val tests = GisGeodesyTests.tests end)
val () = GisGeodesyMain.main ()
