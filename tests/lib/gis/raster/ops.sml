(* libraries: test/unit binary collections math/float geom2d image tiff io gis gis/raster *)
(* Unit tests for RasterOps: analytical rasterize with holes and allTouched,
   4/8-connected polygonize preserving validity and area, zonalStats,
   point/profile sampling, mapBands/NDVI/NDWI, focal kernels, and IDW fillNoData
   (docs/plans/lib/gis.md, M14). *)
structure GisRasterOpsTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure GT = GeoTopo
  structure GV = GeoValid
  structure GR = GeoRaster
  structure RO = RasterOps

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun testRasterizePointsLinesPolygonsWithHoles () =
    let
      val gt = GR.northUpGeotransform {
        originX = 0.0, originY = 8.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      (* Outer 6x6 square [1,7] x [1,7] with 2x2 hole [3,5] x [3,5] *)
      val polyWithHole = G.polygon {
        exterior = Vector.fromList [
          G.xy (1.0, 1.0), G.xy (7.0, 1.0), G.xy (7.0, 7.0), G.xy (1.0, 7.0), G.xy (1.0, 1.0)
        ],
        holes = Vector.fromList [
          Vector.fromList [
            G.xy (3.0, 3.0), G.xy (5.0, 3.0), G.xy (5.0, 5.0), G.xy (3.0, 5.0), G.xy (3.0, 3.0)
          ]
        ]
      }
      val pt = G.point (G.xy (0.5, 7.5))
      val rPoly = RO.rasterize {
        geoms = [(polyWithHole, 5.0), (pt, 9.0)],
        width = 8, height = 8, geotransform = gt, crs = NONE,
        burnDefault = 0.0, noData = NONE, allTouched = false
      }
      (* Count burned cells with value 5.0: 36 - 4 = 32 *)
      val count5 = ref 0
      val _ =
        let
          fun rLoop r =
            if r >= 8 then ()
            else
              let
                fun cLoop c =
                  if c >= 8 then ()
                  else
                    (if approx (GR.getSample (rPoly, 0, c, r), 5.0, 1.0e~9) then
                       count5 := !count5 + 1
                     else ();
                     cLoop (c + 1))
              in cLoop 0; rLoop (r + 1) end
        in rLoop 0 end

      (* Diagonal line with allTouched = true vs false *)
      val line = G.lineString (Vector.fromList [G.xy (0.2, 7.8), G.xy (3.8, 4.2)])
      val rLineStd = RO.rasterize {
        geoms = [(line, 1.0)], width = 5, height = 5, geotransform = gt,
        crs = NONE, burnDefault = 0.0, noData = NONE, allTouched = false
      }
      val rLineAll = RO.rasterize {
        geoms = [(line, 1.0)], width = 5, height = 5, geotransform = gt,
        crs = NONE, burnDefault = 0.0, noData = NONE, allTouched = true
      }
      fun countOnes r =
        let
          val acc = ref 0
          fun rL y = if y >= 5 then () else (
            let fun cL x = if x >= 5 then () else (
              if Real.== (GR.getSample (r, 0, x, y), 1.0) then acc := !acc + 1 else ();
              cL (x + 1))
            in cL 0 end; rL (y + 1))
        in rL 0; !acc end
    in
      check ("Point burned at (0, 0)",
        Real.== (GR.getSample (rPoly, 0, 0, 0), 9.0));
      check ("Hole interior (4, 4) stays burnDefault 0.0",
        Real.== (GR.getSample (rPoly, 0, 4, 4), 0.0));
      check ("Polygon with hole burns exact 32 cells",
        !count5 = 32);
      check ("allTouched line burns >= Bresenham line",
        countOnes rLineAll >= countOnes rLineStd andalso countOnes rLineStd >= 4)
    end

  fun testPolygonizeTopologyAndArea () =
    let
      val gt = GR.northUpGeotransform {
        originX = 0.0, originY = 5.0, pixelWidth = 2.0, pixelHeightAbs = 2.0
      }
      (* 5x5 grid:
         value 1.0 forms a 5x5 ring with a 3x3 hole of value 2.0, inside which (2,2) is value 1.0!
         Wait: 1.0 has 16 outer pixels + 1 center island = 17 pixels; 2.0 has 8 pixels. *)
      val grid = GR.tabulate {
        width = 5, height = 5, bandCount = 1, bandType = GR.U8,
        geotransform = gt, crs = SOME Crs.wgs84, noData = SOME 0.0
      } (fn (_, x, y) =>
        if x = 2 andalso y = 2 then 1.0
        else if x >= 1 andalso x <= 3 andalso y >= 1 andalso y <= 3 then 2.0
        else 1.0)
      val polys4 = RO.polygonize {raster = grid, band = 0, eightConnected = false, maskNoData = true}
      val areaOf1 = List.foldl (fn ((v, g), s) => if Real.== (v, 1.0) then s + GT.area g else s) 0.0 polys4
      val areaOf2 = List.foldl (fn ((v, g), s) => if Real.== (v, 2.0) then s + GT.area g else s) 0.0 polys4

      (* 8-connected diagonal checkerboard: two diagonal cells of value 3.0 *)
      val diag = GR.tabulate {
        width = 3, height = 3, bandCount = 1, bandType = GR.U8,
        geotransform = GR.identityGeotransform, crs = NONE, noData = SOME 0.0
      } (fn (_, x, y) =>
        if (x = 0 andalso y = 0) orelse (x = 1 andalso y = 1) then 3.0
        else 0.0)
      val polys8 = RO.polygonize {raster = diag, band = 0, eightConnected = true, maskNoData = true}
      val polys4d = RO.polygonize {raster = diag, band = 0, eightConnected = false, maskNoData = true}
      val allValid4 = List.all (fn (_, g) => GV.isValid g) polys4
      val allValid8 = List.all (fn (_, g) => GV.isValid g) polys8
    in
      check ("polygonize 4-connected yields valid OGC polygons", allValid4);
      check ("polygonize 8-connected diagonal pinch yields valid OGC polygons", allValid8);
      check ("pixel area 2x2=4 conserved: region 1 = 17*4 = 68, region 2 = 8*4 = 32",
        approx (areaOf1, 68.0, 1.0e~6) andalso approx (areaOf2, 32.0, 1.0e~6));
      check ("8-connected merges diagonal cells into 1 MultiPolygon of area 2.0",
        List.length polys8 = 1 andalso approx (GT.area (#2 (hd polys8)), 2.0, 1.0e~6));
      check ("4-connected splits diagonal cells into 2 polygons",
        List.length polys4d = 2)
    end

  fun testZonalStatsAndSampling () =
    let
      val gt = GR.northUpGeotransform {
        originX = 0.0, originY = 4.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      (* f(x, y) = 2x + 4y *)
      val r = GR.tabulate {
        width = 4, height = 4, bandCount = 1, bandType = GR.F64,
        geotransform = gt, crs = NONE, noData = SOME ~9999.0
      } (fn (_, x, y) =>
        if x = 3 andalso y = 3 then ~9999.0 else 2.0 * Real.fromInt x + 4.0 * Real.fromInt y)
      val z1 = G.polygon {
        exterior = Vector.fromList [
          G.xy (0.0, 2.0), G.xy (2.0, 2.0), G.xy (2.0, 4.0), G.xy (0.0, 4.0), G.xy (0.0, 2.0)
        ],
        holes = Vector.fromList []
      }
      val zEmpty = G.polygon {
        exterior = Vector.fromList [
          G.xy (10.0, 10.0), G.xy (12.0, 10.0), G.xy (12.0, 12.0), G.xy (10.0, 12.0), G.xy (10.0, 10.0)
        ],
        holes = Vector.fromList []
      }
      (* z1 covers pixels (0,0)=0, (1,0)=2, (0,1)=4, (1,1)=6 *)
      val stats = RO.zonalStats {raster = r, band = 0, zones = [(1, z1), (2, zEmpty)]}
      val st1 = #2 (List.nth (stats, 0))
      val st2 = #2 (List.nth (stats, 1))

      (* Point sampling: center of (0,0) is (0.5, 3.5), center of (1,1) is (1.5, 2.5)
         Midpoint (1.0, 3.0) has exact bilinear value (0+2+4+6)/4 = 3.0 *)
      val pts = Vector.fromList [G.xy (1.0, 3.0), G.xy (3.5, 0.5), G.xy (10.0, 10.0)]
      val sBil = RO.samplePoints {raster = r, band = 0, pts = pts, bilinear = true}
      val line = G.lineString (Vector.fromList [G.xyz (0.5, 3.5, 10.0), G.xyz (2.5, 3.5, 30.0)])
      val prof = RO.sampleProfile {raster = r, band = 0, line = line, stepDist = 1.0, bilinear = true}
    in
      check ("zonalStats count/sum/min/max/mean/median/p25/p75/stdDev",
        #count st1 = 4
        andalso approx (#sum st1, 12.0, 1.0e~9)
        andalso approx (#min st1, 0.0, 1.0e~9)
        andalso approx (#max st1, 6.0, 1.0e~9)
        andalso approx (#mean st1, 3.0, 1.0e~9)
        andalso approx (#median st1, 3.0, 1.0e~9)
        andalso approx (#p25 st1, 1.5, 1.0e~9)
        andalso approx (#p75 st1, 4.5, 1.0e~9)
        andalso approx (#stdDev st1, Math.sqrt 5.0, 1.0e~9));
      check ("empty zone returns count = 0", #count st2 = 0);
      check ("samplePoints bilinear/NoData/OOB",
        (case Vector.sub (sBil, 0) of SOME v => approx (v, 3.0, 1.0e~9) | NONE => false)
        andalso not (Option.isSome (Vector.sub (sBil, 1)))
        andalso not (Option.isSome (Vector.sub (sBil, 2))));
      check ("sampleProfile generates 3 samples with interpolated z",
        Vector.length prof = 3
        andalso approx (#dist (Vector.sub (prof, 1)), 1.0, 1.0e~9)
        andalso (case #z (#coord (Vector.sub (prof, 1))) of SOME z => approx (z, 20.0, 1.0e~9) | NONE => false)
        andalso (case #value (Vector.sub (prof, 1)) of SOME v => approx (v, 2.0, 1.0e~9) | NONE => false))
    end

  fun testMapAlgebraFocalAndFillNoData () =
    let
      val gt = GR.identityGeotransform
      val red = GR.constant {
        width = 4, height = 4, bandCount = 1, bandType = GR.F32,
        geotransform = gt, crs = NONE, noData = SOME ~9999.0, value = 0.2
      }
      val green = GR.constant {
        width = 4, height = 4, bandCount = 1, bandType = GR.F32,
        geotransform = gt, crs = NONE, noData = SOME ~9999.0, value = 0.4
      }
      val nir = GR.tabulate {
        width = 4, height = 4, bandCount = 1, bandType = GR.F32,
        geotransform = gt, crs = NONE, noData = SOME ~9999.0
      } (fn (_, x, y) => if x = 0 andalso y = 0 then ~9999.0 else 0.6)
      val vi = RO.ndvi {red = red, redBand = 0, nir = nir, nirBand = 0}
      val wi = RO.ndwi {green = green, greenBand = 0, nir = nir, nirBand = 0}

      val kBox = Vector.fromList [
        Vector.fromList [1.0, 1.0, 1.0],
        Vector.fromList [1.0, 1.0, 1.0],
        Vector.fromList [1.0, 1.0, 1.0]
      ]
      val ramp5 = GR.tabulate {
        width = 5, height = 5, bandCount = 1, bandType = GR.F64,
        geotransform = gt, crs = NONE, noData = SOME ~9999.0
      } (fn (_, x, y) =>
        if x = 2 andalso y = 2 then ~9999.0
        else 10.0)
      val foc = RO.focalKernel {raster = ramp5, band = 0, kernel = kBox, normalize = true}
      val filled = RO.fillNoData {raster = ramp5, band = 0, maxSearchDist = 2.0, smoothingPasses = 1}
    in
      check ("NDVI = 0.5 and propagates NoData",
        GR.isNoData (vi, 0, 0, 0)
        andalso approx (GR.getSample (vi, 0, 1, 1), 0.5, 1.0e~6));
      check ("NDWI = -0.2 and propagates NoData",
        GR.isNoData (wi, 0, 0, 0)
        andalso approx (GR.getSample (wi, 0, 1, 1), ~0.2, 1.0e~6));
      check ("focalKernel normalized preserves constant 10.0 and center NoData",
        GR.isNoData (foc, 0, 2, 2)
        andalso approx (GR.getSample (foc, 0, 1, 2), 10.0, 1.0e~9));
      check ("fillNoData fills interior hole on constant surface to 10.0",
        not (GR.isNoData (filled, 0, 2, 2))
        andalso approx (GR.getSample (filled, 0, 2, 2), 10.0, 1.0e~9))
    end

  fun testHardeningAndEdgeCases () =
    let
      val gt = GR.northUpGeotransform {
        originX = 0.0, originY = 5.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      (* 1. Rasterize with huge out-of-bounds line, point, and polygon must clip without Overflow/hang *)
      val hugeLine = G.lineString (Vector.fromList [G.xy (~1.0e15, 2.5), G.xy (1.0e15, 2.5)])
      val hugePt = G.point (G.xy (1.0e20, 1.0e20))
      val hugePoly = G.polygon {
        exterior = Vector.fromList [
          G.xy (~1.0e15, ~1.0e15), G.xy (1.0e15, ~1.0e15),
          G.xy (1.0e15, 1.0e15), G.xy (~1.0e15, 1.0e15), G.xy (~1.0e15, ~1.0e15)
        ],
        holes = Vector.fromList []
      }
      val rHugeLine = RO.rasterize {
        geoms = [(hugeLine, 3.0), (hugePt, 9.0)], width = 5, height = 5,
        geotransform = gt, crs = NONE, burnDefault = 0.0, noData = NONE, allTouched = true
      }
      val rHugeLineBres = RO.rasterize {
        geoms = [(hugeLine, 4.0)], width = 5, height = 5,
        geotransform = gt, crs = NONE, burnDefault = 0.0, noData = NONE, allTouched = false
      }
      val rHugePoly = RO.rasterize {
        geoms = [(hugePoly, 7.0)], width = 5, height = 5,
        geotransform = gt, crs = NONE, burnDefault = 0.0, noData = NONE, allTouched = false
      }

      (* 2. 8-connected polygonize with island inside hole touching diagonally *)
      (* 7x7 grid: outer border (value 1) surrounds 5x5 hole (value 0), except center 1x1 island (3,3)=1
         connected diagonally via (2,2)=1 to (1,1)=1 on inner rim!
         Actually make outer border 0/6 = 1 (24 cells), plus (2,2)=1, (3,3)=1, plus (1,1)=1 so
         island (3,3) connects diagonally to outer shell through (2,2)-(1,1)-(0,0).
         Even simpler: 7x7 outer ring (x=0|6|y=0|6) + 2x2 inner island [2..3]x[2..3] touching (1,1) touching (0,0) *)
      val diagIsland = GR.tabulate {
        width = 7, height = 7, bandCount = 1, bandType = GR.U8,
        geotransform = GR.identityGeotransform, crs = NONE, noData = SOME 0.0
      } (fn (_, x, y) =>
        if x = 0 orelse x = 6 orelse y = 0 orelse y = 6 then 1.0
        else if x = 1 andalso y = 1 then 1.0
        else if x >= 2 andalso x <= 4 andalso y >= 2 andalso y <= 4 then 1.0
        else 0.0)
      (* Total value=1 cells: 24 (border) + 1 ((1,1)) + 9 (3x3 block) = 34 *)
      val pDiag = RO.polygonize {raster = diagIsland, band = 0, eightConnected = true, maskNoData = true}
      val areaDiag = List.foldl (fn ((_, g), s) => s + GT.area g) 0.0 pDiag
      val validDiag = List.all (fn (_, g) => GV.isValid g) pDiag

      (* 3. zonalStats with huge enclosing polygon must not Overflow *)
      val zsHuge = RO.zonalStats {raster = rHugePoly, band = 0, zones = [(1, hugePoly)]}

      (* 4. fillNoData with huge maxSearchDist must not Overflow *)
      val holeGrid = GR.tabulate {
        width = 4, height = 4, bandCount = 1, bandType = GR.F64,
        geotransform = gt, crs = NONE, noData = SOME ~9999.0
      } (fn (_, x, y) => if x = 1 andalso y = 1 then ~9999.0 else 12.0)
      val filledHuge = RO.fillNoData {
        raster = holeGrid, band = 0, maxSearchDist = 1.0e20, smoothingPasses = 2
      }

      (* 5. sampleProfile limit guard and focalKernel NaN weight rejection *)
      val longLine = G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (100.0, 0.0)])
      val nanKernel = Vector.fromList [Vector.fromList [0.0 / 0.0]]
    in
      check ("rasterize clips huge out-of-bounds line (allTouched & Bresenham) across row 2",
        Real.== (GR.getSample (rHugeLine, 0, 2, 2), 3.0)
        andalso Real.== (GR.getSample (rHugeLineBres, 0, 2, 2), 4.0)
        andalso Real.== (GR.getSample (rHugeLine, 0, 0, 0), 0.0));
      check ("rasterize clips huge enclosing polygon without Overflow",
        Real.== (GR.getSample (rHugePoly, 0, 0, 0), 7.0)
        andalso Real.== (GR.getSample (rHugePoly, 0, 4, 4), 7.0));
      check ("8-connected polygonize with interior island preserves OGC validity and exact area 34",
        validDiag andalso approx (areaDiag, 34.0, 1.0e~6));
      check ("zonalStats handles huge enclosing polygon without Overflow",
        case zsHuge of [(_, st)] => #count st = 25 andalso approx (#mean st, 7.0, 1.0e~9) | _ => false);
      check ("fillNoData handles huge maxSearchDist 1e20 without Overflow",
        not (GR.isNoData (filledHuge, 0, 1, 1))
        andalso approx (GR.getSample (filledHuge, 0, 1, 1), 12.0, 1.0e~9));
      raises ("sampleProfile rejects excessive sample count with LimitExceeded",
        isErr E.LimitExceeded, fn () =>
          RO.sampleProfile {raster = holeGrid, band = 0, line = longLine, stepDist = 1.0e~7, bilinear = false});
      raises ("focalKernel rejects NaN kernel weight",
        isErr E.InvalidGeometry, fn () =>
          RO.focalKernel {raster = holeGrid, band = 0, kernel = nanKernel, normalize = false})
    end

  val tests =
    Test.describe "gis/raster/ops"
      [Test.it "rasterize-points-lines-polygons-with-holes" testRasterizePointsLinesPolygonsWithHoles,
       Test.it "polygonize-topology-and-area" testPolygonizeTopologyAndArea,
       Test.it "zonal-stats-and-sampling" testZonalStatsAndSampling,
       Test.it "map-algebra-focal-and-fill-nodata" testMapAlgebraFocalAndFillNoData,
       Test.it "hardening-and-edge-cases" testHardeningAndEdgeCases]
end

structure GisRasterOpsTestsMain =
  Main (struct val name = "gis/raster/ops" val tests = GisRasterOpsTests.tests end)
val () = GisRasterOpsTestsMain.main ()
