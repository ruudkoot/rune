(* libraries: test/unit binary collections math/float geom2d image tiff gis gis/raster *)
(* Unit tests for GeoRaster: all 8 band types, arbitrary N-band storage,
   6-parameter affine geotransforms, NoData/scale/offset, overviews,
   lossless Image.t bridges, and pre-allocation limits (docs/plans/lib/gis.md, M13). *)
structure GisRasterGeoRasterTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure GR = GeoRaster

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun testAllBandTypesAndNBands () =
    let
      val gt = GR.northUpGeotransform {
        originX = 100.0, originY = 200.0, pixelWidth = 2.5, pixelHeightAbs = 5.0
      }
      val r5 = GR.tabulate {
        width = 4, height = 3, bandCount = 5, bandType = GR.F32,
        geotransform = gt, crs = SOME (Crs.fromEpsg 32631), noData = SOME ~9999.0
      } (fn (b, x, y) =>
        if x = 0 andalso y = 0 then ~9999.0
        else Real.fromInt (b * 100 + y * 10 + x) * 0.25)
      val r5cal = GR.withBandMeta (2, {
        name = SOME "NIR", noData = SOME ~9999.0,
        scale = 0.1, offset = 1.5, unit = SOME "reflectance"
      }) r5
      val rU8 = GR.constant {
        width = 3, height = 2, bandCount = 1, bandType = GR.U8,
        geotransform = gt, crs = NONE, noData = NONE, value = 250.0
      }
      val rS8 = GR.tabulate {
        width = 2, height = 2, bandCount = 1, bandType = GR.S8,
        geotransform = gt, crs = NONE, noData = NONE
      } (fn (_, x, y) => Real.fromInt (~100 + x * 50 + y * 20))
      val rU16 = GR.constant {
        width = 2, height = 2, bandCount = 1, bandType = GR.U16,
        geotransform = gt, crs = NONE, noData = NONE, value = 60000.0
      }
      val rS16 = GR.constant {
        width = 2, height = 2, bandCount = 1, bandType = GR.S16,
        geotransform = gt, crs = NONE, noData = NONE, value = ~12345.0
      }
      val rU32 = GR.constant {
        width = 2, height = 2, bandCount = 1, bandType = GR.U32,
        geotransform = gt, crs = NONE, noData = NONE, value = 3000000000.0
      }
      val rS32 = GR.constant {
        width = 2, height = 2, bandCount = 1, bandType = GR.S32,
        geotransform = gt, crs = NONE, noData = NONE, value = ~1500000000.0
      }
      val rF64 = GR.tabulate {
        width = 2, height = 2, bandCount = 1, bandType = GR.F64,
        geotransform = gt, crs = NONE, noData = SOME (0.0 / 0.0)
      } (fn (_, x, y) => if x = 1 andalso y = 1 then 0.0 / 0.0 else 123456.789012345)
      val rSet = GR.setSample (rU8, 0, 1, 1, 77.0)
      val rMap = GR.mapBand (0, fn (_, _, v) => v + 1.0) rU8
    in
      check ("5-band dimensions and count",
        GR.width r5 = 4 andalso GR.height r5 = 3 andalso GR.bandCount r5 = 5);
      check ("5-band sample values",
        approx (GR.getSample (r5, 4, 3, 2), 105.75, 1.0e~6));
      check ("NoData detected at (0,0)",
        GR.isNoData (r5cal, 2, 0, 0) andalso not (Option.isSome (GR.getScaled (r5cal, 2, 0, 0))));
      check ("Scaled sample matches scale * v + offset",
        case GR.getScaled (r5cal, 2, 2, 1) of
          SOME v => approx (v, 53.0 * 0.1 + 1.5, 1.0e~5)
        | NONE => false);
      check ("U8/S8/U16/S16 exact storage",
        Real.== (GR.getSample (rU8, 0, 1, 0), 250.0)
        andalso Real.== (GR.getSample (rS8, 0, 0, 0), ~100.0)
        andalso Real.== (GR.getSample (rU16, 0, 1, 1), 60000.0)
        andalso Real.== (GR.getSample (rS16, 0, 0, 1), ~12345.0));
      check ("U32/S32/F64 exact storage and NaN NoData",
        approx (GR.getSample (rU32, 0, 0, 0), 3000000000.0, 1.0)
        andalso approx (GR.getSample (rS32, 0, 0, 0), ~1500000000.0, 1.0)
        andalso approx (GR.getSample (rF64, 0, 0, 0), 123456.789012345, 1.0e~12)
        andalso GR.isNoData (rF64, 0, 1, 1));
      check ("setSample and mapBand",
        Real.== (GR.getSample (rSet, 0, 1, 1), 77.0)
        andalso Real.== (GR.getSample (rSet, 0, 0, 0), 250.0)
        andalso Real.== (GR.getSample (rMap, 0, 2, 1), 251.0))
    end

  fun testAffineGeotransformAndBounds () =
    let
      val gt : GR.geotransform = {
        originX = 1000.0,
        pixelWidth = 10.0,
        rotX = 2.0,
        originY = 2000.0,
        rotY = ~1.5,
        pixelHeight = ~10.0
      }
      val (wx, wy) = GR.pixelToWorld gt (3.25, 4.5)
      val (cx, cy) = GR.worldToPixel gt (wx, wy)
      val (pxc, pyc) = GR.pixelCenterToWorld gt (2, 1)
      val (pxc', pyc') = GR.pixelToWorld gt (2.5, 1.5)
      val r = GR.constant {
        width = 10, height = 8, bandCount = 1, bandType = GR.U8,
        geotransform = gt, crs = NONE, noData = NONE, value = 1.0
      }
      val b = GR.bounds r
      val singGt : GR.geotransform = {
        originX = 0.0, pixelWidth = 2.0, rotX = 4.0,
        originY = 0.0, rotY = 1.0, pixelHeight = 2.0
      }
    in
      check ("rotated affine pixelToWorld <-> worldToPixel",
        approx (cx, 3.25, 1.0e~12) andalso approx (cy, 4.5, 1.0e~12));
      check ("pixelCenterToWorld matches (col+0.5, row+0.5)",
        Real.== (pxc, pxc') andalso Real.== (pyc, pyc'));
      check ("rotated bounds encloses all 4 corners",
        approx (#minX b, 1000.0, 1.0e~12)
        andalso approx (#maxX b, 1000.0 + 10.0 * 10.0 + 2.0 * 8.0, 1.0e~12)
        andalso approx (#minY b, 2000.0 - 1.5 * 10.0 - 10.0 * 8.0, 1.0e~12)
        andalso approx (#maxY b, 2000.0, 1.0e~12));
      raises ("singular geotransform raises TopologyError",
        isErr E.TopologyError, fn () => GR.worldToPixel singGt (1.0, 1.0))
    end

  fun testOverviewsAndImageBridges () =
    let
      val gt = GR.northUpGeotransform {
        originX = 0.0, originY = 40.0, pixelWidth = 5.0, pixelHeightAbs = 5.0
      }
      (* 8x8 raster with NoData in one 2x2 block *)
      val r = GR.tabulate {
        width = 8, height = 8, bandCount = 1, bandType = GR.F32,
        geotransform = gt, crs = SOME Crs.wgs84, noData = SOME ~9999.0
      } (fn (_, x, y) =>
        if x < 2 andalso y < 2 then ~9999.0
        else if x = 2 andalso y = 0 then ~9999.0
        else Real.fromInt (x + y))
      val rOv = GR.buildOverviews (r, [2, 4])
      val ovs = GR.overviews rOv
      val ov2 = List.nth (ovs, 0)
      val ov4 = List.nth (ovs, 1)

      (* Lossless Image.t roundtrips across U8, U16, F32, F64 and 1..4 bands *)
      fun checkImgRoundtrip (label, bt, nb, eps) =
        let
          val src = GR.tabulate {
            width = 5, height = 4, bandCount = nb, bandType = bt,
            geotransform = gt, crs = SOME Crs.webMercator, noData = SOME ~1.0
          } (fn (b, x, y) =>
            case bt of
              GR.U8 => Real.fromInt ((b * 40 + y * 11 + x * 7) mod 255)
            | GR.U16 => Real.fromInt ((b * 5000 + y * 1000 + x * 123) mod 65535)
            | GR.S16 => Real.fromInt (b * 100 - y * 200 + x * 30 - 500)
            | GR.F32 => Real.fromInt b * 1.5 + Real.fromInt x * 0.25 - Real.fromInt y * 0.5
            | GR.F64 => Real.fromInt b * 10.125 - Real.fromInt x * 0.0625 + Real.fromInt y * 3.5
            | _ => Real.fromInt (b + x + y))
          val img = GR.toImage src
          val dst = GR.fromImage {
            image = img, geotransform = gt, crs = SOME Crs.webMercator, noData = SOME ~1.0
          }
          val ok =
            GR.width dst = 5 andalso GR.height dst = 4 andalso GR.bandCount dst = nb
            andalso List.all (fn b =>
              List.all (fn y =>
                List.all (fn x =>
                  approx (GR.getSample (src, b, x, y), GR.getSample (dst, b, x, y), eps))
                  [0, 1, 2, 3, 4])
                [0, 1, 2, 3])
              (List.tabulate (nb, fn i => i))
        in
          check (label, ok)
        end

      val r5b = GR.constant {
        width = 2, height = 2, bandCount = 5, bandType = GR.U8,
        geotransform = gt, crs = NONE, noData = NONE, value = 1.0
      }
    in
      check ("buildOverviews count and dimensions",
        List.length ovs = 2
        andalso GR.width ov2 = 4 andalso GR.height ov2 = 4
        andalso GR.width ov4 = 2 andalso GR.height ov4 = 2);
      check ("overview all-NoData 2x2 block stays NoData",
        GR.isNoData (ov2, 0, 0, 0));
      check ("overview partial-NoData 2x2 block averages valid cells (3+3+4)/3",
        approx (GR.getSample (ov2, 0, 1, 0), 10.0 / 3.0, 1.0e~5));
      check ("overview geotransform scaled 2x",
        approx (#pixelWidth (GR.geotransform ov2), 10.0, 1.0e~12)
        andalso approx (#pixelHeight (GR.geotransform ov2), ~10.0, 1.0e~12));
      checkImgRoundtrip ("Image bridge U8 1-band", GR.U8, 1, 0.0);
      checkImgRoundtrip ("Image bridge U8 2-band", GR.U8, 2, 0.0);
      checkImgRoundtrip ("Image bridge U8 3-band", GR.U8, 3, 0.0);
      checkImgRoundtrip ("Image bridge U8 4-band", GR.U8, 4, 0.0);
      checkImgRoundtrip ("Image bridge U16 3-band", GR.U16, 3, 0.0);
      checkImgRoundtrip ("Image bridge S16 2-band", GR.S16, 2, 0.0);
      checkImgRoundtrip ("Image bridge F32 1-band", GR.F32, 1, 1.0e~6);
      checkImgRoundtrip ("Image bridge F32 4-band", GR.F32, 4, 1.0e~6);
      checkImgRoundtrip ("Image bridge F64 2-band", GR.F64, 2, 1.0e~12);
      raises ("toImage rejects > 4 bands", isErr E.InvalidGeometry, fn () => GR.toImage r5b)
    end

  fun testPreAllocationLimits () =
    (raises ("checkDimensions rejects 65535x65535x4 before allocation",
       isErr E.LimitExceeded, fn () =>
         GR.checkDimensions (GR.defaultLimits, 65535, 65535, 4));
     raises ("tabulateWithLimits rejects oversized dimensions",
       isErr E.LimitExceeded, fn () =>
         GR.tabulateWithLimits GR.strictLimits {
           width = 2000, height = 2000, bandCount = 1, bandType = GR.U8,
           geotransform = GR.identityGeotransform, crs = NONE, noData = NONE
         } (fn _ => 0.0));
     raises ("checkDimensions rejects overflow product",
       isErr E.LimitExceeded, fn () =>
         GR.checkDimensions (GR.defaultLimits, 50000, 50000, 10));
     raises ("tabulate rejects 0 width",
       isErr E.InvalidGeometry, fn () =>
         GR.tabulate {
           width = 0, height = 4, bandCount = 1, bandType = GR.U8,
           geotransform = GR.identityGeotransform, crs = NONE, noData = NONE
         } (fn _ => 0.0)))

  fun testHardeningAndEdgeCases () =
    let
      val tinyGt = GR.northUpGeotransform {
        originX = 0.0, originY = 0.0, pixelWidth = 1.0e~20, pixelHeightAbs = 1.0e~20
      }
      val (cTiny, rTiny) = GR.worldToPixel tinyGt (3.0e~20, ~4.0e~20)
      val rU32 = GR.tabulate {
        width = 2, height = 2, bandCount = 1, bandType = GR.U32,
        geotransform = GR.identityGeotransform, crs = NONE, noData = NONE
      } (fn (_, x, y) => if x = 0 andalso y = 0 then 3000000001.0 else 42.0)
      val rU32Set = GR.setSample (rU32, 0, 1, 1, 99.0)
      val bgraImg = Image.fromBytes {
        width = 2, height = 1, layout = Image.Bgra8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w10, 0w20, 0w30, 0w255, 0w40, 0w50, 0w60, 0w128]
      }
      val rBgra = GR.fromImage {
        image = bgraImg, geotransform = GR.identityGeotransform, crs = NONE, noData = NONE
      }
      val rBase = GR.constant {
        width = 2, height = 2, bandCount = 1, bandType = GR.F32,
        geotransform = GR.identityGeotransform, crs = NONE, noData = NONE, value = 1.0
      }
      val nanMeta : GR.band_meta = {
        name = NONE, noData = NONE, scale = 0.0 / 0.0, offset = 0.0, unit = NONE
      }
      val infMeta : GR.band_meta = {
        name = NONE, noData = NONE, scale = 1.0, offset = Real.posInf, unit = NONE
      }
    in
      check ("unrotated worldToPixel handles tiny pixel spacing without det underflow",
        approx (cTiny, 3.0, 1.0e~9) andalso approx (rTiny, 4.0, 1.0e~9));
      check ("setSample preserves untouched U32 pixel and updates target",
        approx (GR.getSample (rU32Set, 0, 0, 0), 3000000001.0, 0.5)
        andalso Real.== (GR.getSample (rU32Set, 0, 1, 1), 99.0));
      check ("fromImage Bgra8 decodes RGBA channel order in single pass",
        GR.bandCount rBgra = 4
        andalso Real.== (GR.getSample (rBgra, 0, 0, 0), 30.0)
        andalso Real.== (GR.getSample (rBgra, 1, 0, 0), 20.0)
        andalso Real.== (GR.getSample (rBgra, 2, 0, 0), 10.0)
        andalso Real.== (GR.getSample (rBgra, 3, 1, 0), 128.0));
      raises ("withBandMeta rejects NaN scale", isErr E.InvalidGeometry,
        fn () => GR.withBandMeta (0, nanMeta) rBase);
      raises ("withBandMeta rejects Inf offset", isErr E.InvalidGeometry,
        fn () => GR.withBandMeta (0, infMeta) rBase)
    end

  val tests =
    Test.describe "gis/raster/geo_raster"
      [Test.it "all-band-types-and-n-bands" testAllBandTypesAndNBands,
       Test.it "affine-geotransform-and-bounds" testAffineGeotransformAndBounds,
       Test.it "overviews-and-image-bridges" testOverviewsAndImageBridges,
       Test.it "pre-allocation-limits" testPreAllocationLimits,
       Test.it "hardening-and-edge-cases" testHardeningAndEdgeCases]
end

structure GisRasterGeoRasterTestsMain =
  Main (struct val name = "gis/raster/geo_raster" val tests = GisRasterGeoRasterTests.tests end)
val () = GisRasterGeoRasterTestsMain.main ()
