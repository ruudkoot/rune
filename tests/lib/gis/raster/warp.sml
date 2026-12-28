(* libraries: test/unit binary collections math/float geom2d image tiff io gis gis/raster *)
(* Unit tests for RasterWarp: resampling kernels, CRS warping, shift grids,
   cropping, polygon masking, mosaicking, and overview pyramids (docs/plans/lib/gis.md, M14). *)
structure GisRasterWarpTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure C = Crs
  structure P = Proj
  structure GR = GeoRaster
  structure RW = RasterWarp

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun testResamplingKernelsAndNoData () =
    let
      val gtSrc = GR.northUpGeotransform {
        originX = 0.0, originY = 8.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      (* Linear ramp z = 2x + 4y + 1 on 8x8 grid *)
      val ramp = GR.tabulate {
        width = 8, height = 8, bandCount = 1, bandType = GR.F64,
        geotransform = gtSrc, crs = SOME C.wgs84, noData = SOME ~9999.0
      } (fn (_, x, y) => 2.0 * Real.fromInt x + 4.0 * Real.fromInt y + 1.0)
      val gtSub = GR.northUpGeotransform {
        originX = 3.25, originY = 4.75, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      fun sampleWith k =
        RW.warpToGrid {
          src = ramp,
          dstGrid = {width = 2, height = 2, geotransform = gtSub, crs = SOME C.wgs84},
          resample = k,
          dstBandType = NONE,
          dstNoData = NONE,
          gridProvider = NONE
        }
      val wNear = sampleWith RW.Nearest
      val wBil = sampleWith RW.Bilinear
      val wBic = sampleWith RW.Bicubic
      val wLan = sampleWith RW.Lanczos3

      (* Pixel (0,0) center of gtSub is at world (3.75, 4.25) -> src pixel (3.75, 3.75) *)
      (* In src pixel coords, pixel (3,3) center is (3.5, 3.5), (4,4) center is (4.5, 4.5).
         Exact value = 2*(3.25) + 4*(3.25) + 1 = 20.5 *)
      val vNear = GR.getSample (wNear, 0, 0, 0)
      val vBil = GR.getSample (wBil, 0, 0, 0)
      val vBic = GR.getSample (wBic, 0, 0, 0)
      val vLan = GR.getSample (wLan, 0, 0, 0)

      (* Test Average, Mode, Min, Max on 2x downsampling *)
      val gt4 = GR.northUpGeotransform {
        originX = 0.0, originY = 4.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      val blockSrc = GR.tabulate {
        width = 4, height = 4, bandCount = 1, bandType = GR.F32,
        geotransform = gt4, crs = NONE, noData = SOME ~9999.0
      } (fn (_, x, y) =>
        if x < 2 andalso y < 2 then
          if x = 0 andalso y = 0 then ~9999.0
          else if x = 1 andalso y = 0 then 10.0
          else 20.0
        else 5.0)
      val gt2 = GR.northUpGeotransform {
        originX = 0.0, originY = 4.0, pixelWidth = 2.0, pixelHeightAbs = 2.0
      }
      fun downWith k =
        RW.warpToGrid {
          src = blockSrc,
          dstGrid = {width = 2, height = 2, geotransform = gt2, crs = NONE},
          resample = k,
          dstBandType = NONE,
          dstNoData = NONE,
          gridProvider = NONE
        }
      val dAvg = downWith RW.Average
      val dMode = downWith RW.Mode
      val dMin = downWith RW.Min
      val dMax = downWith RW.Max

      (* Out-of-bounds destination produces NoData *)
      val gtOob = GR.northUpGeotransform {
        originX = 100.0, originY = 100.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      val wOob = RW.warpToGrid {
        src = ramp,
        dstGrid = {width = 2, height = 2, geotransform = gtOob, crs = SOME C.wgs84},
        resample = RW.Nearest,
        dstBandType = SOME GR.U8,
        dstNoData = SOME 255.0,
        gridProvider = NONE
      }
    in
      check ("Nearest reproduces pixel (3,3) = 19.0",
        approx (vNear, 19.0, 1.0e~9));
      check ("Bilinear reproduces linear ramp exactly (20.5)",
        approx (vBil, 20.5, 1.0e~9));
      check ("Bicubic on linear ramp is accurate (20.5)",
        approx (vBic, 20.5, 1.0e~9));
      check ("Lanczos3 on linear ramp is accurate (within 0.25 of 20.5)",
        approx (vLan, 20.5, 0.25));
      check ("Average ignores NoData in 2x2 block: (10+20+20)/3",
        approx (GR.getSample (dAvg, 0, 0, 0), 50.0 / 3.0, 1.0e~5));
      check ("Mode picks most frequent value 20.0",
        approx (GR.getSample (dMode, 0, 0, 0), 20.0, 1.0e~5));
      check ("Min picks 10.0 ignoring NoData",
        approx (GR.getSample (dMin, 0, 0, 0), 10.0, 1.0e~5));
      check ("Max picks 20.0",
        approx (GR.getSample (dMax, 0, 0, 0), 20.0, 1.0e~5));
      check ("Out-of-bounds pixels receive dstNoData and dstBandType",
        GR.bandType (GR.band (wOob, 0)) = GR.U8
        andalso GR.isNoData (wOob, 0, 0, 0)
        andalso Real.== (GR.getSample (wOob, 0, 1, 1), 255.0))
    end

  fun testWarpToCrsAndRoundtrip () =
    let
      (* 12x12 grid over central France in WGS84 -> UTM31N -> WGS84 *)
      val gt = GR.northUpGeotransform {
        originX = 2.0, originY = 47.0, pixelWidth = 0.05, pixelHeightAbs = 0.05
      }
      val src = GR.tabulate {
        width = 12, height = 12, bandCount = 2, bandType = GR.F64,
        geotransform = gt, crs = SOME C.wgs84, noData = SOME ~9999.0
      } (fn (b, x, y) =>
        Real.fromInt b * 100.0 + Real.fromInt x * 2.0 + Real.fromInt y * 3.0)
      val utm31 = C.utmWgs84 (31, true)
      val inUtm = RW.warpToCrs {
        src = src, dstCrs = utm31, targetRes = NONE,
        resample = RW.Bilinear, dstBandType = NONE, gridProvider = NONE
      }
      val backWgs = RW.warpToGrid {
        src = inUtm,
        dstGrid = {width = 12, height = 12, geotransform = gt, crs = SOME C.wgs84},
        resample = RW.Bilinear,
        dstBandType = NONE,
        dstNoData = NONE,
        gridProvider = NONE
      }
      (* Interior pixel (6, 6) should match original ramp closely *)
      val orig0 = GR.getSample (src, 0, 6, 6)
      val round0 = GR.getSample (backWgs, 0, 6, 6)
      val orig1 = GR.getSample (src, 1, 6, 6)
      val round1 = GR.getSample (backWgs, 1, 6, 6)
      val noCrs = GR.withCrs NONE src
    in
      check ("warpToCrs attaches target CRS",
        case GR.crs inUtm of SOME c => C.isSame (c, utm31) | NONE => false);
      check ("WGS84 -> UTM31N -> WGS84 roundtrip preserves band 0",
        approx (orig0, round0, 0.25));
      check ("WGS84 -> UTM31N -> WGS84 roundtrip preserves band 1",
        approx (orig1, round1, 0.25));
      raises ("warpToCrs requires source CRS",
        isErr E.InvalidCrs, fn () =>
          RW.warpToCrs {
            src = noCrs, dstCrs = utm31, targetRes = NONE,
            resample = RW.Nearest, dstBandType = NONE, gridProvider = NONE
          })
    end

  fun testCropMaskMosaicAndOverviews () =
    let
      val gt = GR.northUpGeotransform {
        originX = 0.0, originY = 10.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      val r = GR.tabulate {
        width = 10, height = 10, bandCount = 1, bandType = GR.F32,
        geotransform = gt, crs = SOME C.wgs84, noData = SOME ~9999.0
      } (fn (_, x, y) => Real.fromInt (y * 10 + x))

      val cropped = RW.crop {src = r, bbox = {minX = 2.0, minY = 3.0, maxX = 6.0, maxY = 8.0}}
      val poly = G.polygon {
        exterior = Vector.fromList [
          G.xy (3.0, 4.0), G.xy (7.0, 4.0), G.xy (7.0, 8.0), G.xy (3.0, 8.0), G.xy (3.0, 4.0)
        ],
        holes = Vector.fromList []
      }
      val masked = RW.maskByGeom {src = r, geom = poly, invert = false, noData = NONE}
      val invMasked = RW.maskByGeom {src = r, geom = poly, invert = true, noData = SOME ~1.0}
      val croppedPoly = RW.cropToGeom {src = r, geom = poly, maskOutside = true}

      (* Mosaic two horizontally adjacent rasters with 1-col overlap *)
      val gtL = GR.northUpGeotransform {originX = 0.0, originY = 4.0, pixelWidth = 1.0, pixelHeightAbs = 1.0}
      val gtR = GR.northUpGeotransform {originX = 3.0, originY = 4.0, pixelWidth = 1.0, pixelHeightAbs = 1.0}
      val rL = GR.constant {
        width = 4, height = 4, bandCount = 1, bandType = GR.F32,
        geotransform = gtL, crs = SOME C.wgs84, noData = SOME ~9999.0, value = 10.0
      }
      val rR = GR.tabulate {
        width = 4, height = 4, bandCount = 1, bandType = GR.F32,
        geotransform = gtR, crs = SOME C.wgs84, noData = SOME ~9999.0
      } (fn (_, x, _) => if x = 0 then ~9999.0 else 20.0)
      val mos = RW.mosaic {rasters = [rL, rR], resample = RW.Nearest, crs = NONE}

      val ovR = RW.buildOverviews {src = r, factors = [2, 5], resample = RW.Average}
      val ovs = GR.overviews ovR
    in
      check ("crop dimensions and origin",
        GR.width cropped = 4 andalso GR.height cropped = 5
        andalso approx (#originX (GR.geotransform cropped), 2.0, 1.0e~9)
        andalso approx (#originY (GR.geotransform cropped), 8.0, 1.0e~9)
        andalso approx (GR.getSample (cropped, 0, 0, 0), 22.0, 1.0e~6));
      check ("maskByGeom keeps interior (col 4, row 3 -> world (4.5, 6.5)) and masks exterior",
        approx (GR.getSample (masked, 0, 4, 3), 34.0, 1.0e~6)
        andalso GR.isNoData (masked, 0, 0, 0));
      check ("maskByGeom invert masks interior and keeps exterior",
        GR.isNoData (invMasked, 0, 4, 3)
        andalso approx (GR.getSample (invMasked, 0, 0, 0), 0.0, 1.0e~6));
      check ("cropToGeom crops to polygon bbox",
        GR.width croppedPoly = 4 andalso GR.height croppedPoly = 4);
      check ("mosaic spans 7x4 and lets rL show through rR NoData at col 3",
        GR.width mos = 7 andalso GR.height mos = 4
        andalso approx (GR.getSample (mos, 0, 0, 0), 10.0, 1.0e~6)
        andalso approx (GR.getSample (mos, 0, 3, 0), 10.0, 1.0e~6)
        andalso approx (GR.getSample (mos, 0, 5, 0), 20.0, 1.0e~6));
      check ("buildOverviews creates 2 overview levels (5x5 and 2x2)",
        List.length ovs = 2
        andalso GR.width (List.nth (ovs, 0)) = 5
        andalso GR.width (List.nth (ovs, 1)) = 2);
      raises ("crop rejects disjoint bbox",
        isErr E.InvalidGeometry, fn () =>
          RW.crop {src = r, bbox = {minX = 20.0, minY = 20.0, maxX = 25.0, maxY = 25.0}});
      raises ("buildOverviews rejects factor < 2",
        isErr E.InvalidGeometry, fn () =>
          RW.buildOverviews {src = r, factors = [1], resample = RW.Nearest})
    end

  fun testHardeningAndEdgeCases () =
    let
      (* 1. Bicubic / Lanczos3 near NoData must not explode via negative-lobe cancellation *)
      val gt6 = GR.northUpGeotransform {
        originX = 0.0, originY = 6.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      val holeSrc = GR.tabulate {
        width = 6, height = 6, bandCount = 1, bandType = GR.F64,
        geotransform = gt6, crs = NONE, noData = SOME ~9999.0
      } (fn (_, x, y) =>
        if x = 3 andalso y = 2 then 10.0
        else if (x = 1 andalso y = 2) orelse (x = 2 andalso y = 1) then 100.0
        else ~9999.0)
      (* Sample at sx=2.6, sy=2.6 => cx=2.1, cy=2.1 => x0=2, y0=2, fx=0.1, fy=0.1!
         Valid pixels are (3,2)=10 in 2x2 core, and outer negative-lobe (1,2)=100 and (2,1)=100 *)
      val gtSample = GR.northUpGeotransform {
        originX = 2.1, originY = 3.9, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      val wBic = RW.warpToGrid {
        src = holeSrc,
        dstGrid = {width = 1, height = 1, geotransform = gtSample, crs = NONE},
        resample = RW.Bicubic, dstBandType = NONE, dstNoData = NONE, gridProvider = NONE
      }
      val wLan = RW.warpToGrid {
        src = holeSrc,
        dstGrid = {width = 1, height = 1, geotransform = gtSample, crs = NONE},
        resample = RW.Lanczos3, dstBandType = NONE, dstNoData = NONE, gridProvider = NONE
      }
      val vBic = GR.getSample (wBic, 0, 0, 0)
      val vLan = GR.getSample (wLan, 0, 0, 0)

      (* Pure NoData 2x2 core with valid outer ring must stay NoData *)
      val ringOnly = GR.tabulate {
        width = 6, height = 6, bandCount = 1, bandType = GR.F64,
        geotransform = gt6, crs = NONE, noData = SOME ~9999.0
      } (fn (_, x, y) =>
        if x >= 2 andalso x <= 3 andalso y >= 2 andalso y <= 3 then ~9999.0
        else 50.0)
      val wHoleBic = RW.warpToGrid {
        src = ringOnly,
        dstGrid = {width = 1, height = 1, geotransform = gtSample, crs = NONE},
        resample = RW.Bicubic, dstBandType = NONE, dstNoData = NONE, gridProvider = NONE
      }

      (* 2. Mode on huge values (> Int.maxInt) must not raise Overflow *)
      val gt4 = GR.northUpGeotransform {
        originX = 0.0, originY = 4.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      val bigVals = GR.tabulate {
        width = 4, height = 4, bandCount = 1, bandType = GR.F64,
        geotransform = gt4, crs = NONE, noData = NONE
      } (fn (_, x, y) => if x = 0 andalso y = 0 then 1.0e18 else 3000000000.0)
      val gt2 = GR.northUpGeotransform {
        originX = 0.0, originY = 4.0, pixelWidth = 2.0, pixelHeightAbs = 2.0
      }
      val wModeBig = RW.warpToGrid {
        src = bigVals,
        dstGrid = {width = 2, height = 2, geotransform = gt2, crs = NONE},
        resample = RW.Mode, dstBandType = NONE, dstNoData = NONE, gridProvider = NONE
      }

      (* 3. Huge crop bbox must clamp cleanly without Overflow *)
      val croppedHuge = RW.crop {
        src = bigVals, bbox = {minX = ~1.0e20, minY = ~1.0e20, maxX = 1.0e20, maxY = 1.0e20}
      }

      (* 4. Mosaic with 90-degree rotated raster (pixelWidth = 0) *)
      val rot90Gt : GR.geotransform = {
        originX = 0.0, pixelWidth = 0.0, rotX = 1.0,
        originY = 4.0, rotY = ~1.0, pixelHeight = 0.0
      }
      val rotR = GR.constant {
        width = 4, height = 4, bandCount = 1, bandType = GR.F32,
        geotransform = rot90Gt, crs = NONE, noData = SOME ~9999.0, value = 7.0
      }
      val mosRot = RW.mosaic {rasters = [rotR], resample = RW.Nearest, crs = NONE}

      (* 5. Non-divisible overview covers full source extent *)
      val gt10 = GR.northUpGeotransform {
        originX = 0.0, originY = 10.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      val r10 = GR.constant {
        width = 10, height = 10, bandCount = 1, bandType = GR.F32,
        geotransform = gt10, crs = NONE, noData = NONE, value = 1.0
      }
      val ov3 = hd (GR.overviews (RW.buildOverviews {src = r10, factors = [3], resample = RW.Average}))
      val b10 = GR.bounds r10
      val bOv3 = GR.bounds ov3

      (* 6. warpToCrs with tiny targetRes must raise LimitExceeded instead of Overflow *)
      val srcWgs = GR.constant {
        width = 4, height = 4, bandCount = 1, bandType = GR.F32,
        geotransform = GR.northUpGeotransform {
          originX = 0.0, originY = 2.0, pixelWidth = 0.5, pixelHeightAbs = 0.5
        },
        crs = SOME C.wgs84, noData = NONE, value = 1.0
      }
    in
      check ("Bicubic and Lanczos3 near NoData stay bounded without negative-lobe blowup",
        vBic >= 10.0 andalso vBic <= 100.0 andalso vLan >= 10.0 andalso vLan <= 100.0);
      check ("Bicubic inside 2x2 NoData hole returns NoData",
        GR.isNoData (wHoleBic, 0, 0, 0));
      check ("Mode handles 3e9 and 1e18 without Overflow",
        approx (GR.getSample (wModeBig, 0, 0, 0), 3000000000.0, 1.0));
      check ("crop clamps huge world bbox to full raster",
        GR.width croppedHuge = 4 andalso GR.height croppedHuge = 4);
      check ("mosaic handles 90-degree rotated raster cleanly",
        GR.width mosRot = 4 andalso GR.height mosRot = 4
        andalso approx (GR.getSample (mosRot, 0, 1, 1), 7.0, 1.0e~6));
      check ("non-divisible overview covers full source bounds",
        approx (#maxX bOv3, #maxX b10, 1.0e~9) andalso approx (#minY bOv3, #minY b10, 1.0e~9));
      raises ("warpToCrs tiny targetRes raises LimitExceeded without Overflow",
        isErr E.LimitExceeded, fn () =>
          RW.warpToCrs {
            src = srcWgs, dstCrs = C.webMercator, targetRes = SOME (1.0e~12, 1.0e~12),
            resample = RW.Nearest, dstBandType = NONE, gridProvider = NONE
          })
    end

  val tests =
    Test.describe "gis/raster/warp"
      [Test.it "resampling-kernels-and-nodata" testResamplingKernelsAndNoData,
       Test.it "warp-to-crs-and-roundtrip" testWarpToCrsAndRoundtrip,
       Test.it "crop-mask-mosaic-and-overviews" testCropMaskMosaicAndOverviews,
       Test.it "hardening-and-edge-cases" testHardeningAndEdgeCases]
end

structure GisRasterWarpTestsMain =
  Main (struct val name = "gis/raster/warp" val tests = GisRasterWarpTests.tests end)
val () = GisRasterWarpTestsMain.main ()
