(* libraries: test/unit gis *)
(* Unit tests for Proj world, pseudocylindrical, azimuthal, perspective,
   geostationary, and interrupted projections + Tissot equal-area checks
   (docs/plans/lib/gis.md, M7). *)
structure GisProjWorldTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure D = Geodesy
  structure C = Crs
  structure P = Proj

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  val globalPts = [
    (0.0, 0.0),
    (~122.4194, 37.7749),
    (139.6917, 35.6895),
    (~58.3816, ~34.6037),
    (28.0473, ~26.2041),
    (12.4964, 41.9028),
    (~170.0, 65.0),
    (170.0, ~65.0)
  ]

  fun testAllWorldRoundTrips () =
    let
      val p0 = C.defaultProjParams
      val pWintri : C.proj_params = {
        lat0Deg = 0.0, lon0Deg = 0.0, lat1Deg = 50.467, lat2Deg = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      val pBonne : C.proj_params = {
        lat0Deg = 0.0, lon0Deg = 0.0, lat1Deg = 40.0, lat2Deg = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      val pOrtho : C.proj_params = {
        lat0Deg = 20.0, lon0Deg = 10.0, lat1Deg = 0.0, lat2Deg = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      val pNsper : C.proj_params = {
        lat0Deg = 20.0, lon0Deg = 10.0, lat1Deg = 0.0, lat2Deg = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 20000000.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      val pGeos : C.proj_params = {
        lat0Deg = 0.0, lon0Deg = 0.0, lat1Deg = 0.0, lat2Deg = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 35785831.0, south = false, zone = NONE, noUoff = false, sweep = SOME "y"
      }
      val pGeosX : C.proj_params = {
        lat0Deg = 0.0, lon0Deg = ~75.0, lat1Deg = 0.0, lat2Deg = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 35786023.0, south = false, zone = NONE, noUoff = false, sweep = SOME "x"
      }
      val cases = [
        ("Sinusoidal", D.wgs84, C.Sinusoidal, p0, globalPts),
        ("Equirectangular", D.sphere, C.Equirectangular, p0, globalPts),
        ("EqualEarth", D.wgs84, C.EqualEarth, p0, globalPts),
        ("NaturalEarth", D.sphere, C.NaturalEarth, p0,
          globalPts @ [(~100.0, 75.0), (45.0, 80.0), (~30.0, 85.0), (120.0, 89.5), (0.0, 90.0),
                       (~70.0, ~75.0), (60.0, ~85.0), (0.0, ~90.0)]),
        ("Robinson", D.sphere, C.Robinson, p0, globalPts),
        ("WinkelTripel", D.sphere, C.WinkelTripel, pWintri, globalPts),
        ("Mollweide", D.wgs84, C.Mollweide, p0, globalPts),
        ("EckertIV", D.sphere, C.EckertIV, p0, globalPts),
        ("EckertVI", D.sphere, C.EckertVI, p0, globalPts),
        ("WagnerIV", D.sphere, C.WagnerIV, p0, globalPts),
        ("WagnerVII", D.sphere, C.WagnerVII, p0, globalPts),
        ("Hammer", D.sphere, C.Hammer, p0, globalPts),
        ("Aitoff", D.sphere, C.Aitoff, p0, globalPts),
        ("KavrayskiyVII", D.sphere, C.KavrayskiyVII, p0, globalPts),
        ("Bonne", D.wgs84, C.Bonne, pBonne, [(0.0, 40.0), (20.0, 50.0), (~40.0, ~20.0), (120.0, 30.0)]),
        ("VanDerGrinten", D.sphere, C.VanDerGrinten, p0,
          [(0.0, 0.0), (45.0, 30.0), (~120.0, ~45.0), (0.0, 60.0), (1.0e~8, 45.0), (~1.0e~6, 10.0)]),
        ("Orthographic", D.sphere, C.Orthographic, pOrtho, [(10.0, 20.0), (35.0, 45.0), (~20.0, ~10.0)]),
        ("Gnomonic", D.sphere, C.Gnomonic, pOrtho, [(10.0, 20.0), (25.0, 35.0), (~5.0, 5.0)]),
        ("AzimuthalEquidistant", D.wgs84, C.AzimuthalEquidistant, pOrtho, globalPts),
        ("VerticalPerspective", D.sphere, C.VerticalPerspective, pNsper, [(10.0, 20.0), (35.0, 40.0), (~15.0, ~5.0)]),
        ("Geostationary sweep=y", D.wgs84, C.Geostationary, pGeos, [(0.0, 0.0), (25.0, 30.0), (~30.0, ~20.0)]),
        ("Geostationary sweep=x", D.grs80, C.Geostationary, pGeosX, [(~75.0, 0.0), (~50.0, 35.0), (~100.0, ~25.0)]),
        ("GallPeters", D.wgs84, C.GallPeters, p0, globalPts),
        ("Behrmann", D.wgs84, C.Behrmann, p0, globalPts),
        ("GoodeHomolosine", D.sphere, C.GoodeHomolosine, p0,
          [(~100.0, 35.0), (20.0, 50.0), (~60.0, ~15.0), (25.0, ~20.0), (140.0, ~30.0), (~155.0, ~20.0)])
      ]
    in
      check ("40 projection methods registered", List.length (C.listProjMethods ()) = 40);
      List.app (fn (name, ell, meth, prms, pts) =>
        List.app (fn (lon, lat) =>
          let
            val (x, y) = P.forward (ell, meth, prms) (lon, lat)
            val (lon', lat') = P.inverseProj (ell, meth, prms) (x, y)
          in
            check (name ^ " roundtrip (" ^ Real.toString lon ^ "," ^ Real.toString lat ^ ")",
              approx (lon, lon', 1.0e~9) andalso approx (lat, lat', 1.0e~9))
          end) pts) cases
    end

  fun testEqualAreaTissotAndKnownCoords () =
    let
      fun mkWorldCrs (m, lat1) =
        C.make {
          name = C.projMethodName m,
          kind = C.Projected {
            baseCrs = {name = "Sphere", ellipsoid = D.sphere, primeMeridian = C.greenwich,
                       shift = C.NoShift, gridHint = NONE, epsg = NONE},
            method = m,
            params = {lat0Deg = 0.0, lon0Deg = 0.0, lat1Deg = lat1, lat2Deg = 0.0,
                      k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
                      heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE},
            unit = C.metre,
            axisOrder = C.EastNorth
          },
          authority = NONE, scope = NONE, area = NONE
        }
      val equalAreaMethods = [
        (C.EqualEarth, 0.0),
        (C.Mollweide, 0.0),
        (C.EckertIV, 0.0),
        (C.EckertVI, 0.0),
        (C.WagnerIV, 0.0),
        (C.Hammer, 0.0),
        (C.Sinusoidal, 0.0),
        (C.GallPeters, 45.0),
        (C.Behrmann, 30.0),
        (C.Bonne, 40.0)
      ]
    in
      List.app (fn (m, lat1) =>
        let
          val crs = mkWorldCrs (m, lat1)
          val ti = P.tissotIndicatrix crs (35.0, 42.0)
        in
          check (C.projMethodName m ^ " equal-area areaScale = 1.0",
            approx (#areaScale ti, 1.0, 1.0e~5))
        end) equalAreaMethods;
      let
        (* Equal Earth Savric 2019 check at lon=180, lat=0: max half-width on WGS84 *)
        val (xEq, yEq) = P.forward (D.wgs84, C.EqualEarth, C.defaultProjParams) (180.0, 0.0)
        val (xPole, yPole) = P.forward (D.wgs84, C.EqualEarth, C.defaultProjParams) (0.0, 90.0)
        (* Robinson C1 continuity across 75-deg spline knot *)
        val (_, yRobL) = P.forward (D.sphere, C.Robinson, C.defaultProjParams) (0.0, 75.0 - 1.0e~5)
        val (_, yRob0) = P.forward (D.sphere, C.Robinson, C.defaultProjParams) (0.0, 75.0)
        val (_, yRobR) = P.forward (D.sphere, C.Robinson, C.defaultProjParams) (0.0, 75.0 + 1.0e~5)
        val slopeL = (yRob0 - yRobL) / 1.0e~5
        val slopeR = (yRobR - yRob0) / 1.0e~5
        (* GoodeHomolosine continuity across seam 40d44m11.8s *)
        val phiSeamDeg = 0.7109888814838439 * 180.0 / Math.pi
        val (xSeamLo, ySeamLo) = P.forward (D.sphere, C.GoodeHomolosine, C.defaultProjParams) (~80.0, phiSeamDeg - 1.0e~7)
        val (xSeamHi, ySeamHi) = P.forward (D.sphere, C.GoodeHomolosine, C.defaultProjParams) (~80.0, phiSeamDeg + 1.0e~7)
        (* EckertIV exact polar longitude recovery *)
        val (xE4Pole, yE4Pole) = P.forward (D.sphere, C.EckertIV, C.defaultProjParams) (90.0, 90.0)
        val (loE4Pole, laE4Pole) = P.inverseProj (D.sphere, C.EckertIV, C.defaultProjParams) (xE4Pole, yE4Pole)
      in
        check ("EqualEarth equator/pole geometry",
          xEq > 17000000.0 andalso Real.abs yEq < 1.0e~9
          andalso Real.abs xPole < 1.0e~9 andalso yPole > 8000000.0);
        check ("Robinson natural cubic spline is C1 continuous across 75 deg knot",
          Real.abs (slopeR - slopeL) / Real.abs slopeL < 1.0e~5);
        check ("GoodeHomolosine seam is continuous within 0.05 m",
          Real.abs (xSeamHi - xSeamLo) < 0.05 andalso Real.abs (ySeamHi - ySeamLo) < 0.05);
        check ("EckertIV pole (90, 90) round-trips accurately",
          approx (loE4Pole, 90.0, 1.0e~9) andalso approx (laE4Pole, 90.0, 1.0e~9))
      end
    end

  fun testDomainRejections () =
    let
      val p0 = C.defaultProjParams
      val pGeos : C.proj_params = {
        lat0Deg = 0.0, lon0Deg = 0.0, lat1Deg = 0.0, lat2Deg = 0.0,
        k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
        heightMeters = 35785831.0, south = false, zone = NONE, noUoff = false, sweep = NONE
      }
      (* Goode Homolosine gap in North Atlantic at x corresponding to -40 deg, y corresponding to 70 deg *)
      val r = #a D.sphere
      val goreX = r * (~40.0 * Math.pi / 180.0)
      val (_, y70) = P.forward (D.sphere, C.GoodeHomolosine, p0) (~100.0, 70.0)
    in
      raises ("Orthographic rejects back hemisphere", isErr E.ProjectionDomain, fn () =>
        P.forward (D.sphere, C.Orthographic, p0) (120.0, 0.0));
      raises ("Orthographic inverse rejects outside disk", isErr E.ProjectionDomain, fn () =>
        P.inverseProj (D.sphere, C.Orthographic, p0) (#a D.sphere * 1.5, 0.0));
      raises ("Gnomonic rejects 90 deg from center", isErr E.ProjectionDomain, fn () =>
        P.forward (D.sphere, C.Gnomonic, p0) (90.0, 0.0));
      raises ("VerticalPerspective rejects back hemisphere", isErr E.ProjectionDomain, fn () =>
        P.forward (D.sphere, C.VerticalPerspective, pGeos) (150.0, 0.0));
      raises ("Geostationary rejects back hemisphere", isErr E.ProjectionDomain, fn () =>
        P.forward (D.wgs84, C.Geostationary, pGeos) (150.0, 0.0));
      raises ("Geostationary rejects point just behind ellipsoidal horizon (81.4 deg)", isErr E.ProjectionDomain, fn () =>
        P.forward (D.wgs84, C.Geostationary, pGeos) (81.4, 0.0));
      raises ("Geostationary inverse rejects ray > 90 deg off nadir", isErr E.ProjectionDomain, fn () =>
        P.inverseProj (D.wgs84, C.Geostationary, pGeos) (Math.pi * 35785831.0, 0.0));
      raises ("GoodeHomolosine inverse rejects ocean gore", isErr E.ProjectionDomain, fn () =>
        P.inverseProj (D.sphere, C.GoodeHomolosine, p0) (goreX, y70));
      raises ("Hammer inverse rejects point outside world ellipse (z2 < 0.5)", isErr E.ProjectionDomain, fn () =>
        P.inverseProj (D.sphere, C.Hammer, p0) (#a D.sphere * 3.0, 0.0));
      raises ("EqualEarth inverse rejects |y| slightly past pole", isErr E.ProjectionDomain, fn () =>
        P.inverseProj (D.wgs84, C.EqualEarth, p0) (0.0, D.authalicRadius D.wgs84 * 1.318));
      raises ("NaturalEarth inverse rejects |y| slightly past pole", isErr E.ProjectionDomain, fn () =>
        P.inverseProj (D.sphere, C.NaturalEarth, p0) (0.0, #a D.sphere * 1.425));
      raises ("Equirectangular rejects polar standard parallel lat1=90", isErr E.ProjectionDomain, fn () =>
        P.forward (D.sphere, C.Equirectangular, {
          lat0Deg = 0.0, lon0Deg = 0.0, lat1Deg = 90.0, lat2Deg = 0.0,
          k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0, rectifiedGridAngleDeg = 0.0,
          heightMeters = 0.0, south = false, zone = NONE, noUoff = false, sweep = NONE
        }) (10.0, 20.0))
    end

  val tests =
    Test.describe "gis/proj-world"
      [Test.it "world-roundtrips" testAllWorldRoundTrips,
       Test.it "equal-area-tissot" testEqualAreaTissotAndKnownCoords,
       Test.it "domain-rejections" testDomainRejections]
end

structure GisProjWorldMain = Main (struct val name = "gis/proj-world" val tests = GisProjWorldTests.tests end)
val () = GisProjWorldMain.main ()
