(* libraries: test/unit binary collections math/float geom2d image tiff io gis gis/raster *)
(* Unit tests for RasterDem: Horn and Zevenbergen-Thorne slope/aspect,
   hillshade/hillshadeMulti, TRI/TPI/roughness, Marching Squares contours &
   contourBands, viewshed with curvature/obstruction, and D8 hydrology
   (fillSinks, flowDirection, flowAccumulation, extractStreams, watersheds)
   with basin area conservation (docs/plans/lib/gis.md, M14). *)
structure GisRasterDemHydroTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure GT = GeoTopo
  structure GV = GeoValid
  structure GR = GeoRaster
  structure RD = RasterDem

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun testMorphometryAndHillshade () =
    let
      val gt = GR.northUpGeotransform {
        originX = 0.0, originY = 50.0, pixelWidth = 10.0, pixelHeightAbs = 10.0
      }
      (* Plane sloping DOWN toward South: row 0 is highest, row 4 is lowest.
         dz/dy_north = 10 m per 10 m => 45 deg, aspect = 180 deg (South). *)
      val demSouth = GR.tabulate {
        width = 5, height = 5, bandCount = 1, bandType = GR.F64,
        geotransform = gt, crs = NONE, noData = SOME ~9999.0
      } (fn (_, _, y) => Real.fromInt (4 - y) * 10.0)
      val slHorn = RD.slope {dem = demSouth, band = 0, method = RD.Horn, unit = RD.Degrees, zFactor = 1.0}
      val slZT = RD.slope {dem = demSouth, band = 0, method = RD.ZevenbergenThorne, unit = RD.Percent, zFactor = 1.0}
      val asp = RD.aspect {dem = demSouth, band = 0, method = RD.Horn, zFactor = 1.0}

      val demFlat = GR.constant {
        width = 5, height = 5, bandCount = 1, bandType = GR.F64,
        geotransform = gt, crs = NONE, noData = NONE, value = 100.0
      }
      val aspFlat = RD.aspect {dem = demFlat, band = 0, method = RD.Horn, zFactor = 1.0}
      val hsFlat = RD.hillshade {dem = demFlat, band = 0, azimuthDeg = 315.0, altitudeDeg = 45.0, zFactor = 1.0, scale = 1.0}
      val hsMulti = RD.hillshadeMulti {dem = demFlat, band = 0, altitudeDeg = 45.0, zFactor = 1.0, scale = 1.0}

      (* Spike at center (2,2) = 10.0 surrounded by 0.0 *)
      val spike = GR.tabulate {
        width = 5, height = 5, bandCount = 1, bandType = GR.F64,
        geotransform = gt, crs = NONE, noData = NONE
      } (fn (_, x, y) => if x = 2 andalso y = 2 then 10.0 else 0.0)
      val rTri = RD.tri {dem = spike, band = 0}
      val rTpi = RD.tpi {dem = spike, band = 0}
      val rRough = RD.roughness {dem = spike, band = 0}
    in
      check ("Horn slope = 45 deg on 1:1 plane",
        approx (GR.getSample (slHorn, 0, 2, 2), 45.0, 1.0e~6));
      check ("ZevenbergenThorne slope = 100 percent on 1:1 plane",
        approx (GR.getSample (slZT, 0, 2, 2), 100.0, 1.0e~6));
      check ("aspect = 180 deg for South-facing slope",
        approx (GR.getSample (asp, 0, 2, 2), 180.0, 1.0e~6));
      check ("flat aspect returns -1.0",
        approx (GR.getSample (aspFlat, 0, 2, 2), ~1.0, 1.0e~6));
      check ("flat hillshade = 255 * sin(45 deg)",
        approx (GR.getSample (hsFlat, 0, 2, 2), 255.0 * Math.sin (Math.pi / 4.0), 1.0e~4)
        andalso approx (GR.getSample (hsMulti, 0, 2, 2), 255.0 * Math.sin (Math.pi / 4.0), 1.0e~4));
      check ("TRI on 10m central spike = sqrt(8 * 100)",
        approx (GR.getSample (rTri, 0, 2, 2), Math.sqrt 800.0, 1.0e~6));
      check ("TPI on 10m central spike = 10.0",
        approx (GR.getSample (rTpi, 0, 2, 2), 10.0, 1.0e~6));
      check ("roughness on 10m central spike = 10.0",
        approx (GR.getSample (rRough, 0, 2, 2), 10.0, 1.0e~6))
    end

  fun testContoursAndViewshed () =
    let
      val gt = GR.northUpGeotransform {
        originX = 0.0, originY = 9.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      (* Radial hill centered at (4, 4) with peak = 10.0 *)
      val hill = GR.tabulate {
        width = 9, height = 9, bandCount = 1, bandType = GR.F64,
        geotransform = gt, crs = NONE, noData = NONE
      } (fn (_, x, y) =>
        let
          val dx = Real.fromInt (x - 4)
          val dy = Real.fromInt (y - 4)
        in
          Real.max (0.0, 10.0 - 2.0 * Math.sqrt (dx * dx + dy * dy))
        end)
      val ctrs = RD.contours {dem = hill, band = 0, interval = 3.0, base = 2.0}
      (* Level 5.0 and 8.0 should form closed loops inside the 9x9 grid *)
      fun isClosedRing (cs : G.coord vector) =
        let val n = Vector.length cs in
          n >= 4 andalso G.coordApproxEqual 1.0e~9 (Vector.sub (cs, 0), Vector.sub (cs, n - 1))
        end
      val lvl8Closed =
        case List.find (fn (l, _) => approx (l, 8.0, 1.0e~9)) ctrs of
          SOME (_, g) =>
            (case #geom g of
              G.LineString cs => isClosedRing cs
            | _ => false)
        | NONE => false

      val bands = RD.contourBands {
        dem = hill, band = 0, levels = Vector.fromList [0.0, 5.0, 10.0]
      }
      val totalBandArea = List.foldl (fn (b, s) => s + GT.area (#geom b)) 0.0 bands
      val allBandsValid = List.all (fn b => GV.isValid (#geom b)) bands

      (* Viewshed: observer at (1, 4) height 2m, wall at x=4 height 20m, behind wall x>=5 hidden *)
      val gtV = GR.northUpGeotransform {
        originX = 0.0, originY = 900.0, pixelWidth = 100.0, pixelHeightAbs = 100.0
      }
      val wallDem = GR.tabulate {
        width = 9, height = 9, bandCount = 1, bandType = GR.F64,
        geotransform = gtV, crs = NONE, noData = NONE
      } (fn (_, x, _) => if x = 4 then 20.0 else 0.0)
      val vs = RD.viewshed {
        dem = wallDem, band = 0,
        observerX = 150.0, observerY = 450.0,
        observerHeight = 2.0, targetHeight = 0.0,
        maxRadius = SOME 600.0, earthCurvature = true, refractionCoeff = 0.13
      }
    in
      check ("contours produces level 8.0 as a closed loop", lvl8Closed);
      check ("contourBands are OGC valid and cover full 8x8 quad domain (area = 64.0)",
        allBandsValid andalso approx (totalBandArea, 64.0, 1.0e~5));
      check ("viewshed observer (1,4) and in-front (2,4) visible; behind wall (6,4) hidden",
        Real.== (GR.getSample (vs, 0, 1, 4), 1.0)
        andalso Real.== (GR.getSample (vs, 0, 2, 4), 1.0)
        andalso Real.== (GR.getSample (vs, 0, 6, 4), 0.0));
      check ("viewshed beyond maxRadius is NoData (255)",
        GR.isNoData (vs, 0, 8, 4))
    end

  fun testHydrologyAndAreaConservation () =
    let
      val gt = GR.northUpGeotransform {
        originX = 0.0, originY = 7.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      (* 7x7 terrain draining into South edge with an interior depression at (3,2) = 1.0
         surrounded by rim = 6.0 at [2..4]x[1..3] except spillway at (3,3) = 4.0 *)
      val pittedDem = GR.tabulate {
        width = 7, height = 7, bandCount = 1, bandType = GR.F64,
        geotransform = gt, crs = NONE, noData = NONE
      } (fn (_, x, y) =>
        if x = 3 andalso y = 2 then 1.0
        else if x = 3 andalso y = 3 then 4.0
        else if x >= 2 andalso x <= 4 andalso y >= 1 andalso y <= 3 then 6.0
        else 5.0 - Real.fromInt y)
      val filled = RD.fillSinks {dem = pittedDem, band = 0}
      val fdirPit = RD.flowDirection {dem = filled, band = 0}
      val faccPit = RD.flowAccumulation {flowDir = fdirPit}

      (* Synthetic two-valley terrain draining to two distinct pour points on bottom row (y = 5):
         Columns 0..2 drain towards x=1, y=5; Columns 3..5 drain towards x=4, y=5.
         All 6x6 = 36 pixels drain to one of the two pour points! *)
      val gt6 = GR.northUpGeotransform {
        originX = 0.0, originY = 6.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      val dualDem = GR.tabulate {
        width = 6, height = 6, bandCount = 1, bandType = GR.F64,
        geotransform = gt6, crs = NONE, noData = NONE
      } (fn (_, x, y) =>
        let
          val slopeY = Real.fromInt (5 - y) * 2.0
          val dx =
            if x <= 2 then Real.fromInt (Int.abs (x - 1))
            else Real.fromInt (Int.abs (x - 4))
        in
          slopeY + dx + (if x = 2 then 0.5 else if x = 3 then 0.6 else 0.0)
        end)
      val fdir = RD.flowDirection {dem = dualDem, band = 0}
      val facc = RD.flowAccumulation {flowDir = fdir}
      val streams = RD.extractStreams {flowAccum = facc, flowDir = fdir, threshold = 4.0}
      val pp1 = G.xy (1.5, 0.5)  (* pixel (1, 5) *)
      val pp2 = G.xy (4.5, 0.5)  (* pixel (4, 5) *)
      val ws = RD.watersheds {flowDir = fdir, pourPoints = [(10, pp1), (20, pp2)]}

      val cnt10 = ref 0
      val cnt20 = ref 0
      val _ =
        let
          fun rLoop y = if y >= 6 then () else (
            let fun cLoop x = if x >= 6 then () else (
              let val b = Real.round (GR.getSample (ws, 0, x, y)) in
                if b = 10 then cnt10 := !cnt10 + 1
                else if b = 20 then cnt20 := !cnt20 + 1
                else ()
              end;
              cLoop (x + 1))
            in cLoop 0 end; rLoop (y + 1))
        in rLoop 0 end

      val acc1 = GR.getSample (facc, 0, 1, 5)
      val acc2 = GR.getSample (facc, 0, 4, 5)
    in
      check ("fillSinks raises pit (3,2) to spillway 4.0",
        approx (GR.getSample (filled, 0, 3, 2), 4.0, 1.0e~9));
      check ("flowAccumulation succeeds with no cycles on filled DEM",
        GR.getSample (faccPit, 0, 3, 6) >= 1.0);
      check ("extractStreams produces non-empty stream geometry",
        not (G.isEmpty streams));
      check ("watersheds conserve total area: basin counts equal flowAccum at pour points",
        Real.round acc1 = !cnt10
        andalso Real.round acc2 = !cnt20
        andalso !cnt10 + !cnt20 = 36)
    end

  fun testRotatedDemContoursAndHydroHardening () =
    let
      (* 1. Rotated & flipped-X geotransform exact world gradient via J^{-T}:
         Plane z(x, y) = 3x - 4y + 10 => grad = (3, -4), slope = atan(5), aspect = atan2(-3, 4) *)
      val rotGt : GR.geotransform = {
        originX = 100.0, pixelWidth = 6.0, rotX = 8.0,
        originY = 200.0, rotY = ~8.0, pixelHeight = 6.0
      }
      val rotDem = GR.tabulate {
        width = 5, height = 5, bandCount = 1, bandType = GR.F64,
        geotransform = rotGt, crs = NONE, noData = NONE
      } (fn (_, c, r) =>
        let val (wx, wy) = GR.pixelCenterToWorld rotGt (c, r) in
          3.0 * wx - 4.0 * wy + 10.0
        end)
      val slRotHorn = RD.slope {dem = rotDem, band = 0, method = RD.Horn, unit = RD.Percent, zFactor = 1.0}
      val slRotZT = RD.slope {dem = rotDem, band = 0, method = RD.ZevenbergenThorne, unit = RD.Percent, zFactor = 1.0}
      val aspRot = RD.aspect {dem = rotDem, band = 0, method = RD.Horn, zFactor = 1.0}
      val expectedAsp =
        let val d = Math.atan2 (~3.0, 4.0) * (180.0 / Math.pi) in
          if d < 0.0 then d + 360.0 else d
        end

      val flipXGt : GR.geotransform = {
        originX = 50.0, pixelWidth = ~10.0, rotX = 0.0,
        originY = 50.0, rotY = 0.0, pixelHeight = ~10.0
      }
      val flipDem = GR.tabulate {
        width = 5, height = 5, bandCount = 1, bandType = GR.F64,
        geotransform = flipXGt, crs = NONE, noData = NONE
      } (fn (_, c, r) =>
        let val (wx, _) = GR.pixelCenterToWorld flipXGt (c, r) in wx end)
      (* Rising East (+wx), steepest descent is West = 270 deg *)
      val aspFlip = RD.aspect {dem = flipDem, band = 0, method = RD.Horn, zFactor = 1.0}

      (* 2. contourBands on flat DEMs equal to interior and top thresholds conserve full area *)
      val gt4 = GR.northUpGeotransform {
        originX = 0.0, originY = 4.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      val flatMid = GR.constant {
        width = 4, height = 4, bandCount = 1, bandType = GR.F64,
        geotransform = gt4, crs = NONE, noData = NONE, value = 5.0
      }
      val flatTop = GR.constant {
        width = 4, height = 4, bandCount = 1, bandType = GR.F64,
        geotransform = gt4, crs = NONE, noData = NONE, value = 10.0
      }
      val bandsMid = RD.contourBands {dem = flatMid, band = 0, levels = Vector.fromList [0.0, 5.0, 10.0]}
      val bandsTop = RD.contourBands {dem = flatTop, band = 0, levels = Vector.fromList [0.0, 5.0, 10.0]}
      val areaMid = List.foldl (fn (b, s) => s + GT.area (#geom b)) 0.0 bandsMid
      val areaTop = List.foldl (fn (b, s) => s + GT.area (#geom b)) 0.0 bandsTop

      (* 3. fillSinks replaces NaN NoData cleanly & flowDirection routes 7x7 flat plateau to interior NoData *)
      val ndPlateau = GR.tabulate {
        width = 7, height = 7, bandCount = 1, bandType = GR.F64,
        geotransform = gt4, crs = NONE, noData = SOME (0.0 / 0.0)
      } (fn (_, x, y) =>
        if x = 3 andalso y = 3 then 0.0 / 0.0
        else if x = 0 orelse x = 6 orelse y = 0 orelse y = 6 then 10.0
        else 5.0)
      val filledNd = RD.fillSinks {dem = ndPlateau, band = 0}
      val fdirNd = RD.flowDirection {dem = filledNd, band = 0}
      val faccNd = RD.flowAccumulation {flowDir = fdirNd}

      (* 4. Cyclic flowDir rejected by flowAccumulation & extractStreams; bad D8 codes rejected *)
      val cycDir = GR.tabulate {
        width = 2, height = 1, bandCount = 1, bandType = GR.U8,
        geotransform = gt4, crs = NONE, noData = SOME 255.0
      } (fn (_, x, _) => if x = 0 then 1.0 else 16.0)
      val cycAcc = GR.constant {
        width = 2, height = 1, bandCount = 1, bandType = GR.F64,
        geotransform = gt4, crs = NONE, noData = NONE, value = 10.0
      }
      val fracDir = GR.constant {
        width = 2, height = 2, bandCount = 1, bandType = GR.F64,
        geotransform = gt4, crs = NONE, noData = NONE, value = 1.5
      }
      val hugeDir = GR.constant {
        width = 2, height = 2, bandCount = 1, bandType = GR.F64,
        geotransform = gt4, crs = NONE, noData = NONE, value = 1.0e20
      }

      (* 5. watersheds ignores far-away pour point without Overflow *)
      val wsFar = RD.watersheds {
        flowDir = fdirNd, pourPoints = [(1, G.xy (1.0e20, 1.0e20))]
      }
    in
      check ("rotated DEM Horn & ZT slope = 500% and aspect matches world gradient",
        approx (GR.getSample (slRotHorn, 0, 2, 2), 500.0, 1.0e~6)
        andalso approx (GR.getSample (slRotZT, 0, 2, 2), 500.0, 1.0e~6)
        andalso approx (GR.getSample (aspRot, 0, 2, 2), expectedAsp, 1.0e~6));
      check ("flipped-X DEM aspect is 270 deg (West), not inverted East",
        approx (GR.getSample (aspFlip, 0, 2, 2), 270.0, 1.0e~6));
      check ("contourBands on flat z=5 and z=10 conserve full 3x3=9 quad area",
        approx (areaMid, 9.0, 1.0e~6) andalso approx (areaTop, 9.0, 1.0e~6));
      check ("fillSinks outputs finite NoData and interior NoData drains surrounding flat plateau",
        GR.isNoData (filledNd, 0, 3, 3)
        andalso Real.isFinite (GR.getSample (filledNd, 0, 3, 3))
        andalso GR.getSample (fdirNd, 0, 1, 1) > 0.0
        andalso GR.getSample (faccNd, 0, 2, 2) > 1.0);
      check ("watersheds ignores out-of-bounds 1e20 pour point without Overflow",
        GR.isNoData (wsFar, 0, 0, 0));
      raises ("contours tiny interval raises LimitExceeded without Overflow",
        isErr E.LimitExceeded, fn () =>
          RD.contours {dem = rotDem, band = 0, interval = 1.0e~9, base = 0.0});
      raises ("viewshed far-away observer raises InvalidGeometry without Overflow",
        isErr E.InvalidGeometry, fn () =>
          RD.viewshed {
            dem = flatMid, band = 0, observerX = 1.0e20, observerY = 1.0e20,
            observerHeight = 2.0, targetHeight = 0.0, maxRadius = NONE,
            earthCurvature = false, refractionCoeff = 0.13
          });
      raises ("flowAccumulation rejects cyclic flowDir with TopologyError",
        isErr E.TopologyError, fn () => RD.flowAccumulation {flowDir = cycDir});
      raises ("flowAccumulation rejects fractional D8 code 1.5 with InvalidGeometry",
        isErr E.InvalidGeometry, fn () => RD.flowAccumulation {flowDir = fracDir});
      raises ("flowAccumulation rejects huge D8 code 1e20 without Overflow",
        isErr E.InvalidGeometry, fn () => RD.flowAccumulation {flowDir = hugeDir});
      check ("extractStreams terminates cleanly on 2-cycle (no infinite loop)",
        G.isEmpty (RD.extractStreams {flowAccum = cycAcc, flowDir = cycDir, threshold = 1.0}))
    end

  val tests =
    Test.describe "gis/raster/dem_hydro"
      [Test.it "morphometry-and-hillshade" testMorphometryAndHillshade,
       Test.it "contours-and-viewshed" testContoursAndViewshed,
       Test.it "hydrology-and-area-conservation" testHydrologyAndAreaConservation,
       Test.it "rotated-dem-contours-and-hydro-hardening" testRotatedDemContoursAndHydroHardening]
end

structure GisRasterDemHydroTestsMain =
  Main (struct val name = "gis/raster/dem_hydro" val tests = GisRasterDemHydroTests.tests end)
val () = GisRasterDemHydroTestsMain.main ()
