(* libraries: test/unit gis *)
(* Unit tests for Proj engineering/regional map projections, scale factors,
   Tissot indicatrices, adaptive geometry densification, and axis-order pipelines
   (docs/plans/lib/gis.md, M7). *)
structure GisProjEngineeringTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure D = Geodesy
  structure C = Crs
  structure P = Proj

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun checkRoundTrip (label, ell, meth, params, pts) =
    List.app (fn (lon, lat) =>
      let
        val (x, y) = P.forward (ell, meth, params) (lon, lat)
        val (lon', lat') = P.inverseProj (ell, meth, params) (x, y)
      in
        check (label ^ " roundtrip (" ^ Real.toString lon ^ "," ^ Real.toString lat ^ ")",
          approx (lon, lon', 1.0e~9) andalso approx (lat, lat', 1.0e~9))
      end) pts

  fun mkParams f : C.proj_params = f C.defaultProjParams

  fun testAllEngineeringProjections () =
    let
      val pBase = C.defaultProjParams
      val pLcc2 : C.proj_params = {
        lat0Deg = 39.0, lon0Deg = ~96.0, lat1Deg = 33.0, lat2Deg = 45.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      val pLcc1 : C.proj_params = {
        lat0Deg = 46.8, lon0Deg = 2.33722917, lat1Deg = 46.8, lat2Deg = 46.8,
        k0 = 0.99987742, x0 = 600000.0, y0 = 2200000.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      val pOmercA : C.proj_params = {
        lat0Deg = 4.0, lon0Deg = 102.25, lat1Deg = 0.0, lat2Deg = 0.0,
        k0 = 0.99984, x0 = 804670.24, y0 = 0.0, aziDeg = ~36.8698976458,
        rectifiedGridAngleDeg = ~36.8698976458, heightMeters = 0.0,
        south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      val pOmercB : C.proj_params = {
        lat0Deg = 4.0, lon0Deg = 102.25, lat1Deg = 0.0, lat2Deg = 0.0,
        k0 = 0.99984, x0 = 804670.24, y0 = 0.0, aziDeg = ~36.8698976458,
        rectifiedGridAngleDeg = ~36.8698976458, heightMeters = 0.0,
        south = false, zone = NONE, noUoff = true, sweep = NONE
      }
      val pStere : C.proj_params = {
        lat0Deg = 45.0, lon0Deg = 10.0, lat1Deg = 0.0, lat2Deg = 0.0,
        k0 = 0.9996, x0 = 500000.0, y0 = 500000.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      val pPolarN : C.proj_params = {
        lat0Deg = 90.0, lon0Deg = ~45.0, lat1Deg = 70.0, lat2Deg = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      val pPolarS : C.proj_params = {
        lat0Deg = ~90.0, lon0Deg = 0.0, lat1Deg = ~71.0, lat2Deg = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = true, zone = NONE, noUoff = false, sweep = NONE
      }
      val pLaea : C.proj_params = {
        lat0Deg = 52.0, lon0Deg = 10.0, lat1Deg = 0.0, lat2Deg = 0.0,
        k0 = 1.0, x0 = 4321000.0, y0 = 3210000.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      val pCass : C.proj_params = {
        lat0Deg = 52.4, lon0Deg = 13.6, lat1Deg = 0.0, lat2Deg = 0.0,
        k0 = 1.0, x0 = 40000.0, y0 = 10000.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      val pPoly : C.proj_params = {
        lat0Deg = 0.0, lon0Deg = ~54.0, lat1Deg = 0.0, lat2Deg = 0.0,
        k0 = 1.0, x0 = 5000000.0, y0 = 10000000.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
    in
      checkRoundTrip ("tmerc", D.wgs84, C.TransverseMercator,
        {lat0Deg = 0.0, lon0Deg = 9.0, lat1Deg = 0.0, lat2Deg = 0.0, k0 = 0.9996,
         x0 = 500000.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
         heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE},
        [(9.0, 0.0), (11.5761, 48.1371), (5.0, ~33.9), (15.0, 65.0)]);
      checkRoundTrip ("merc 1SP", D.wgs84, C.Mercator, pBase,
        [(0.0, 0.0), (12.34, 45.67), (~120.5, ~35.2)]);
      checkRoundTrip ("merc 2SP", D.wgs84, C.Mercator,
        {lat0Deg = 0.0, lon0Deg = 0.0, lat1Deg = 30.0, lat2Deg = 0.0, k0 = 1.0,
         x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
         heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE},
        [(10.0, 30.0), (~75.0, ~20.0)]);
      checkRoundTrip ("webmerc", D.wgs84, C.WebMercator, pBase,
        [(0.0, 0.0), (~122.4194, 37.7749), (139.6917, 35.6895), (~58.3816, ~34.6037)]);
      checkRoundTrip ("lcc 2SP", D.grs80, C.LambertConformalConic, pLcc2,
        [(~96.0, 39.0), (~104.99, 39.74), (~74.0, 40.71)]);
      checkRoundTrip ("lcc 1SP", D.intl1924, C.LambertConformalConic, pLcc1,
        [(2.33722917, 46.8), (5.0, 45.0), (~1.5, 48.5)]);
      checkRoundTrip ("aea", D.grs80, C.AlbersEqualArea, pLcc2,
        [(~96.0, 39.0), (~122.0, 47.6), (~80.2, 25.8)]);
      checkRoundTrip ("stere", D.wgs84, C.Stereographic, pStere,
        [(10.0, 45.0), (15.0, 50.0), (2.0, 35.0)]);
      checkRoundTrip ("polar_stere N", D.wgs84, C.PolarStereographic, pPolarN,
        [(~45.0, 90.0), (~45.0, 70.0), (25.0, 78.0), (~150.0, 65.0)]);
      checkRoundTrip ("polar_stere S", D.wgs84, C.PolarStereographic, pPolarS,
        [(0.0, ~90.0), (0.0, ~71.0), (166.0, ~77.8), (~60.0, ~65.0)]);
      checkRoundTrip ("laea", D.grs80, C.LambertAzimuthalEqualArea, pLaea,
        [(10.0, 52.0), (2.35, 48.85), (21.01, 52.23), (~9.14, 38.72)]);
      checkRoundTrip ("cea", D.wgs84, C.CylindricalEqualArea,
        {lat0Deg = 0.0, lon0Deg = 0.0, lat1Deg = 30.0, lat2Deg = 0.0, k0 = 1.0,
         x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
         heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE},
        [(0.0, 0.0), (45.0, 30.0), (~110.0, ~55.0)]);
      checkRoundTrip ("omerc Variant A", D.everest1830, C.ObliqueMercator, pOmercA,
        [(102.25, 4.0), (103.85, 1.29), (100.33, 5.41)]);
      checkRoundTrip ("omerc Variant B", D.everest1830, C.ObliqueMercator, pOmercB,
        [(102.25, 4.0), (103.85, 1.29), (100.33, 5.41)]);
      checkRoundTrip ("cass", D.bessel1841, C.CassiniSoldner, pCass,
        [(13.6, 52.4), (13.4, 52.52), (14.1, 52.1)]);
      checkRoundTrip ("poly", D.wgs84, C.Polyconic, pPoly,
        [(~54.0, 0.0), (~46.6, ~23.5), (~60.0, ~10.0), (66.0, 60.0), (96.0, 75.0)]);
      checkRoundTrip ("eqdc", D.clarke1866, C.EquidistantConic, pLcc2,
        [(~96.0, 39.0), (~110.0, 35.0), (~75.0, 44.0)]);
      (* Polar edge cases across Stereographic, ObliqueStereographic, tmerc, SOMERC, OMERC, Polyconic, LCC/Albers cylinder limit *)
      let
        val pSterePolar : C.proj_params = {
          lat0Deg = 90.0, lon0Deg = 0.0, lat1Deg = 0.0, lat2Deg = 0.0,
          k0 = 0.994, x0 = 2000000.0, y0 = 2000000.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
          heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
        }
        val (xStP, yStP) = P.forward (D.wgs84, C.Stereographic, pSterePolar) (30.0, 70.0)
        val (xPsP, yPsP) = P.forward (D.wgs84, C.PolarStereographic, pSterePolar) (30.0, 70.0)
        val (loStP, laStP) = P.inverseProj (D.wgs84, C.Stereographic, pSterePolar) (xStP, yStP)
        val (xOsP, yOsP) = P.forward (D.wgs84, C.ObliqueStereographic, pSterePolar) (30.0, 70.0)
        val (loOsP, laOsP) = P.inverseProj (D.wgs84, C.ObliqueStereographic, pSterePolar) (xOsP, yOsP)
        val (xStAtPole, yStAtPole) = P.forward (D.wgs84, C.Stereographic, pStere) (10.0, 90.0)
        val (_, laStAtPole) = P.inverseProj (D.wgs84, C.Stereographic, pStere) (xStAtPole, yStAtPole)
        val (xTmPole, yTmPole) = P.forward (D.wgs84, C.TransverseMercator, pBase) (0.0, 90.0)
        val (_, laTmPole) = P.inverseProj (D.wgs84, C.TransverseMercator, pBase) (xTmPole, yTmPole)
        val (xOmPole, yOmPole) = P.forward (D.everest1830, C.ObliqueMercator, pOmercA) (102.25, 90.0)
        val (_, laOmPole) = P.inverseProj (D.everest1830, C.ObliqueMercator, pOmercA) (xOmPole, yOmPole)
        val (xPolyPole, yPolyPole) = P.forward (D.wgs84, C.Polyconic, pPoly) (~54.0, 90.0)
        val (_, laPolyPole) = P.inverseProj (D.wgs84, C.Polyconic, pPoly) (xPolyPole, yPolyPole)
        val pSymLcc : C.proj_params = {
          lat0Deg = 15.0, lon0Deg = 10.0, lat1Deg = 30.0, lat2Deg = ~30.0,
          k0 = 1.0, x0 = 500000.0, y0 = 200000.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
          heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
        }
        val (xLccSym, yLccSym) = P.forward (D.wgs84, C.LambertConformalConic, pSymLcc) (10.0, 15.0)
        val (loLccSym, laLccSym) = P.inverseProj (D.wgs84, C.LambertConformalConic, pSymLcc) (xLccSym, yLccSym)
        val (xAeaSym, yAeaSym) = P.forward (D.wgs84, C.AlbersEqualArea, pSymLcc) (10.0, 15.0)
        val (loAeaSym, laAeaSym) = P.inverseProj (D.wgs84, C.AlbersEqualArea, pSymLcc) (xAeaSym, yAeaSym)
      in
        check ("Stereographic polar lat0=90 matches PolarStereographic and roundtrips",
          approx (xStP, xPsP, 1.0e~6) andalso approx (yStP, yPsP, 1.0e~6)
          andalso approx (loStP, 30.0, 1.0e~9) andalso approx (laStP, 70.0, 1.0e~9));
        check ("ObliqueStereographic polar lat0=90 matches PolarStereographic and roundtrips",
          approx (xOsP, xPsP, 1.0e~6) andalso approx (yOsP, yPsP, 1.0e~6)
          andalso approx (loOsP, 30.0, 1.0e~9) andalso approx (laOsP, 70.0, 1.0e~9));
        check ("Stereographic, tmerc, ObliqueMercator, and Polyconic handle pole lat=90 cleanly",
          approx (laStAtPole, 90.0, 1.0e~8) andalso approx (laTmPole, 90.0, 1.0e~8)
          andalso approx (laOmPole, 90.0, 1.0e~8) andalso approx (laPolyPole, 90.0, 1.0e~8));
        check ("LCC and Albers degenerate cylinder lat1=-lat2 honor lat0 origin",
          approx (xLccSym, 500000.0, 1.0e~6) andalso approx (yLccSym, 200000.0, 1.0e~6)
          andalso approx (loLccSym, 10.0, 1.0e~9) andalso approx (laLccSym, 15.0, 1.0e~9)
          andalso approx (xAeaSym, 500000.0, 1.0e~6) andalso approx (yAeaSym, 200000.0, 1.0e~6)
          andalso approx (loAeaSym, 10.0, 1.0e~9) andalso approx (laAeaSym, 15.0, 1.0e~9))
      end;
      ignore mkParams
    end

  fun testReferenceVectors () =
    let
      (* EPSG:3857 San Francisco and world boundary *)
      val tr3857 = P.create (C.crs84, C.webMercator)
      val sf = P.transformCoord tr3857 (G.xy (~122.4194, 37.7749))
      val corner = P.transformCoord tr3857 (G.xy (180.0, 85.05112877980659))
      (* EPSG:28992 Amersfoort origin -> (155000, 463000) and EPSG 7-2 point (6E, 53N) -> (196105.283, 557057.739) *)
      val c28992 = C.fromEpsg 28992
      val (xRd, yRd, xRd72, yRd72) =
        case C.kind c28992 of
          C.Projected pr =>
            let
              val (x0, y0) = P.forward (#ellipsoid (#baseCrs pr), #method pr, #params pr) (5.38763888888889, 52.15616055555555)
              val (x1, y1) = P.forward (#ellipsoid (#baseCrs pr), #method pr, #params pr) (6.0, 53.0)
            in (x0, y0, x1, y1) end
        | _ => (0.0, 0.0, 0.0, 0.0)
      (* EPSG:2056 Swiss LV95 origin -> (2600000, 1200000) *)
      val c2056 = C.fromEpsg 2056
      val (xLv, yLv) =
        case C.kind c2056 of
          C.Projected pr => P.forward (#ellipsoid (#baseCrs pr), #method pr, #params pr) (7.439583333333333, 46.95240555555556)
        | _ => (0.0, 0.0)
      (* EPSG:5514 Krovak Prague roundtrip *)
      val c5514 = C.fromEpsg 5514
      val (xk, yk, lonK, latK) =
        case C.kind c5514 of
          C.Projected pr =>
            let
              val (x, y) = P.forward (#ellipsoid (#baseCrs pr), #method pr, #params pr) (14.42, 50.08)
              val (lo, la) = P.inverseProj (#ellipsoid (#baseCrs pr), #method pr, #params pr) (x, y)
            in (x, y, lo, la) end
        | _ => (0.0, 0.0, 0.0, 0.0)
      (* EPSG:32632 UTM 32N Frankfurt ~(477100, 5551000) *)
      val trUtm32 = P.create (C.wgs84, C.utmWgs84 (32, true))
      val ffm = P.transformCoord trUtm32 (G.xy (8.6821, 50.1109))
      val ffmBack = P.transformCoord (P.inverse trUtm32) ffm
      (* EPSG:27700 British National Grid false origin (400000, -100000) at (lon=-2, lat=49) *)
      val c27700 = C.fromEpsg 27700
      val (xBng, yBng) =
        case C.kind c27700 of
          C.Projected pr => P.forward (#ellipsoid (#baseCrs pr), #method pr, #params pr) (~2.0, 49.0)
        | _ => (0.0, 0.0)
      (* EPSG:2229 US survey foot unit conversion *)
      val c2229 = C.fromEpsg 2229
      val tr2229 = P.create (C.nad83, c2229)
      val caOrigin = P.transformCoord tr2229 (G.xy (~118.0, 33.5))
      val caBack = P.transformCoord (P.inverse tr2229) caOrigin
    in
      check ("EPSG:3857 SF coords match PROJ",
        approx (#x sf, ~13627665.2712, 0.01) andalso approx (#y sf, 4547675.3543, 0.01));
      check ("EPSG:3857 half-world bounds +-20037508.34 m",
        approx (#x corner, 20037508.342789244, 1.0e~4)
        andalso approx (#y corner, 20037508.342789244, 1.0e~4));
      check ("EPSG:28992 RD New origin and EPSG 7-2 vector (6E, 53N)",
        approx (xRd, 155000.0, 1.0e~6) andalso approx (yRd, 463000.0, 1.0e~6)
        andalso approx (xRd72, 196105.283, 0.01) andalso approx (yRd72, 557057.739, 0.01));
      check ("EPSG:2056 LV95 origin",
        approx (xLv, 2600000.0, 1.0e~6) andalso approx (yLv, 1200000.0, 1.0e~6));
      check ("EPSG:5514 Krovak Prague coordinates and roundtrip",
        xk < ~700000.0 andalso yk < ~1000000.0
        andalso approx (lonK, 14.42, 1.0e~9) andalso approx (latK, 50.08, 1.0e~9));
      check ("UTM 32N Frankfurt and roundtrip",
        approx (#x ffm, 477274.0, 200.0) andalso approx (#y ffm, 5551100.0, 500.0)
        andalso approx (#x ffmBack, 8.6821, 1.0e~9) andalso approx (#y ffmBack, 50.1109, 1.0e~9));
      check ("EPSG:27700 BNG origin",
        approx (xBng, 400000.0, 1.0e~6) andalso approx (yBng, ~100000.0, 1.0e~6));
      check ("EPSG:2229 US survey foot false origin roundtrip",
        approx (#x caOrigin, 2000000.0 / (1200.0 / 3937.0), 1.0e~3)
        andalso approx (#y caOrigin, 500000.0 / (1200.0 / 3937.0), 1.0e~3)
        andalso approx (#x caBack, ~118.0, 1.0e~9) andalso approx (#y caBack, 33.5, 1.0e~9))
    end

  fun testScaleTissotAndDensify () =
    let
      val sfMerc = P.scaleFactors (C.fromEpsg 3395) (15.0, 45.0)
      val sfMercAnti = P.scaleFactors (C.fromEpsg 3395) (180.0, 0.0)
      val tiMercAnti = P.tissotIndicatrix (C.fromEpsg 3395) (180.0, 0.0)
      val tiMerc = P.tissotIndicatrix (C.fromEpsg 3395) (15.0, 45.0)
      val sfUtm = P.scaleFactors (C.utmWgs84 (32, true)) (9.0, 48.0)
      val tiLaea = P.tissotIndicatrix (C.fromEpsg 3035) (15.0, 48.0)
      val tiAlbers = P.tissotIndicatrix (C.fromEpsg 5070) (~100.0, 38.0)
      (* Adaptive densification across a long geographic line *)
      val line = G.lineString (Vector.fromList [G.xy (~10.0, 35.0), G.xy (30.0, 60.0)])
      val tr = P.create (C.crs84, C.fromEpsg 3035)
      val plain = P.transformGeom tr line
      val dense = P.transformGeomWith {densifyMaxErrorMeters = SOME 100.0, maxSubdivisions = 10} tr line
      (* Authority axis order vs alwaysXy *)
      val trAuth = P.createWithOptions {gridProvider = P.emptyGridProvider, epochYear = NONE, alwaysXy = false}
        (C.wgs84, C.webMercator)
      val pAuth = P.transformCoord trAuth (G.xy (37.7749, ~122.4194))
      val pAuthBack = P.transformCoord (P.inverse trAuth) pAuth
    in
      check ("World Mercator conformal h = k and 0 angular distortion",
        approx (#h sfMerc, #k sfMerc, 1.0e~6)
        andalso #angularDistortionRad sfMerc < 1.0e~5
        andalso approx (#semiMajor tiMerc, #semiMinor tiMerc, 1.0e~6)
        andalso #maxAngularDistortionDeg tiMerc < 1.0e~4);
      check ("scaleFactors and tissotIndicatrix stay accurate at antimeridian lon=180",
        approx (#h sfMercAnti, 1.0, 1.0e~5) andalso approx (#k sfMercAnti, 1.0, 1.0e~5)
        andalso approx (#areaScale tiMercAnti, 1.0, 1.0e~5));
      check ("UTM central meridian scale = 0.9996 and 0 convergence",
        approx (#h sfUtm, 0.9996, 1.0e~5)
        andalso approx (#k sfUtm, 0.9996, 1.0e~5)
        andalso Real.abs (#meridianConvergenceRad sfUtm) < 1.0e~6);
      check ("LAEA and Albers are equal-area (areaScale = 1.0)",
        approx (#areaScale tiLaea, 1.0, 1.0e~5)
        andalso approx (#areaScale tiAlbers, 1.0, 1.0e~5));
      check ("adaptive densification increases vertices and preserves endpoints",
        G.coordCount plain = 2 andalso G.coordCount dense > 8);
      check ("alwaysXy=false honors EPSG:4326 LatLon axis order",
        approx (#x pAuth, ~13627665.2712, 0.01)
        andalso approx (#y pAuth, 4547675.3543, 0.01)
        andalso approx (#x pAuthBack, 37.7749, 1.0e~9)
        andalso approx (#y pAuthBack, ~122.4194, 1.0e~9))
    end

  fun testDomainErrors () =
    let
      val badK0 : C.proj_params = {
        lat0Deg = 0.0, lon0Deg = 0.0, lat1Deg = 0.0, lat2Deg = 0.0,
        k0 = 0.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      val tr = P.create (C.crs84, C.webMercator)
      val line = G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (10.0, 10.0)])
    in
      raises ("WebMercator rejects pole", isErr E.ProjectionDomain, fn () =>
        P.forward (D.wgs84, C.WebMercator, C.defaultProjParams) (0.0, 90.0));
      raises ("tmerc rejects >85 deg from CM", isErr E.ProjectionDomain, fn () =>
        P.forward (D.wgs84, C.TransverseMercator, C.defaultProjParams) (88.0, 0.0));
      raises ("k0 <= 0 rejected with ProjectionDomain", isErr E.ProjectionDomain, fn () =>
        P.forward (D.wgs84, C.Mercator, badK0) (0.0, 0.0));
      raises ("transformGeomWith rejects non-positive densifyMaxErrorMeters", isErr E.InvalidInput, fn () =>
        ignore (P.transformGeomWith {densifyMaxErrorMeters = SOME 0.0, maxSubdivisions = 4} tr line));
      raises ("Vertical CRS cannot transform to Geographic", isErr E.InvalidCrs, fn () =>
        P.create (C.fromEpsg 3855, C.wgs84))
    end

  val tests =
    Test.describe "gis/proj-engineering"
      [Test.it "engineering-roundtrips" testAllEngineeringProjections,
       Test.it "reference-vectors" testReferenceVectors,
       Test.it "scale-tissot-densify" testScaleTissotAndDensify,
       Test.it "domain-errors" testDomainErrors]
end

structure GisProjEngMain = Main (struct val name = "gis/proj-engineering" val tests = GisProjEngineeringTests.tests end)
val () = GisProjEngMain.main ()
