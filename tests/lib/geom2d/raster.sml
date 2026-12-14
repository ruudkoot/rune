(* libraries: test/unit *)
(* Geom2d & Geom2dRaster: pointToSegDistSq, windingNumber, flattenContours,
   and analytical signed-trapezoid scanline rasterization (NonZero / EvenOdd /
   clipped regions / concave polygons / curved contours). *)
structure Geom2dRasterTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure R = Geom2dRaster

  fun near (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun sumArray (a : real array) : real =
    Array.foldl (op +) 0.0 a

  fun rectEdges (x0 : real, y0 : real, x1 : real, y1 : real, ccw : bool) : R.edge list =
    if ccw then
      [{x0 = x0, y0 = y0, x1 = x1, y1 = y0},
       {x0 = x1, y0 = y0, x1 = x1, y1 = y1},
       {x0 = x1, y0 = y1, x1 = x0, y1 = y1},
       {x0 = x0, y0 = y1, x1 = x0, y1 = y0}]
    else
      [{x0 = x0, y0 = y0, x1 = x0, y1 = y1},
       {x0 = x0, y0 = y1, x1 = x1, y1 = y1},
       {x0 = x1, y0 = y1, x1 = x1, y1 = y0},
       {x0 = x1, y0 = y0, x1 = x0, y1 = y0}]

  fun polyPtsToEdges (pts : (real * real) list) : R.edge list =
    case pts of
      [] => []
    | first :: _ =>
        let
          fun go [] = []
            | go [(x, y)] = [{x0 = x, y0 = y, x1 = #1 first, y1 = #2 first}]
            | go ((x0, y0) :: (rest as ((x1, y1) :: _))) =
                {x0 = x0, y0 = y0, x1 = x1, y1 = y1} :: go rest
        in
          go pts
        end

  fun distAndWinding () =
    let
      val a = G.pt (0.0, 0.0)
      val b = G.pt (10.0, 0.0)
      val sq = [
        (G.pt (0.0, 0.0), G.pt (4.0, 0.0)),
        (G.pt (4.0, 0.0), G.pt (4.0, 4.0)),
        (G.pt (4.0, 4.0), G.pt (0.0, 4.0)),
        (G.pt (0.0, 4.0), G.pt (0.0, 0.0))
      ]
      val sqRev = List.map (fn (p, q) => (q, p)) sq
      val openTri = [
        [G.SegLine (G.pt (0.0, 0.0), G.pt (6.0, 0.0)),
         G.SegLine (G.pt (6.0, 0.0), G.pt (0.0, 6.0))]
      ]
      val triEdges = G.flattenContours (0.1, openTri)
    in
      check ("midpoint projection distance squared",
             near 1e~12 (G.pointToSegDistSq (G.pt (5.0, 3.0), a, b), 9.0));
      check ("endpoint clamp left",
             near 1e~12 (G.pointToSegDistSq (G.pt (~3.0, 4.0), a, b), 25.0));
      check ("endpoint clamp right",
             near 1e~12 (G.pointToSegDistSq (G.pt (13.0, ~4.0), a, b), 25.0));
      check ("degenerate zero-length segment",
             near 1e~12 (G.pointToSegDistSq (G.pt (3.0, 4.0), a, a), 25.0));
      check ("winding inside CCW square is +1", G.windingNumber (G.pt (2.0, 2.0), sq) = 1);
      check ("winding inside CW square is -1", G.windingNumber (G.pt (2.0, 2.0), sqRev) = ~1);
      check ("winding outside square is 0", G.windingNumber (G.pt (5.0, 2.0), sq) = 0);
      check ("flattenContours auto-closes open triangle",
             List.length triEdges = 3
             andalso G.windingNumber (G.pt (1.0, 1.0), triEdges) = 1
             andalso G.windingNumber (G.pt (5.0, 5.0), triEdges) = 0)
    end

  fun rectanglesAndTriangles () =
    let
      (* Exact axis-aligned subpixel rectangle: area = 3.5 * 2.5 = 8.75 *)
      val rCov = R.rasterizeEdges {
        region = {x0 = 0, y0 = 0, width = 8, height = 8},
        fillRule = R.NonZero,
        edges = rectEdges (1.25, 1.5, 4.75, 4.0, true)
      }
      (* Right triangle (0,0)-(4,0)-(0,4): exact area = 8.0 *)
      val triCov = R.rasterizeEdges {
        region = {x0 = 0, y0 = 0, width = 6, height = 6},
        fillRule = R.NonZero,
        edges = polyPtsToEdges [(0.0, 0.0), (4.0, 0.0), (0.0, 4.0)]
      }
      (* Concave L-shape: 6x6 minus 3x3 top-right corner -> exact area = 27.0 *)
      val lCov = R.rasterizeEdges {
        region = {x0 = 0, y0 = 0, width = 8, height = 8},
        fillRule = R.NonZero,
        edges = polyPtsToEdges [(1.0, 1.0), (7.0, 1.0), (7.0, 4.0), (4.0, 4.0), (4.0, 7.0), (1.0, 7.0)]
      }
    in
      check ("subpixel rect total area equals 8.75", near 1e~9 (sumArray rCov, 8.75));
      check ("subpixel rect interior pixel (2,2) = 1.0", near 1e~9 (Array.sub (rCov, 2 * 8 + 2), 1.0));
      check ("subpixel rect partial corner pixel (1,1) = 0.75 * 0.5",
             near 1e~9 (Array.sub (rCov, 1 * 8 + 1), 0.375));
      check ("triangle total area equals 8.0", near 1e~9 (sumArray triCov, 8.0));
      check ("triangle diagonal pixel (0,3) has coverage 0.5",
             near 1e~9 (Array.sub (triCov, 3 * 6 + 0), 0.5));
      check ("concave L-shape exact area = 27.0", near 1e~9 (sumArray lCov, 27.0));
      check ("concave L-shape cutout pixel (5,5) is empty",
             near 1e~9 (Array.sub (lCov, 5 * 8 + 5), 0.0))
    end

  fun fillRulesAndHoles () =
    let
      val outer = rectEdges (1.0, 1.0, 9.0, 9.0, true)
      val innerSame = rectEdges (3.0, 3.0, 7.0, 7.0, true)
      val innerOpp = rectEdges (3.0, 3.0, 7.0, 7.0, false)
      val reg = {x0 = 0, y0 = 0, width = 10, height = 10}
      val nzSame = R.rasterizeEdges {region = reg, fillRule = R.NonZero, edges = outer @ innerSame}
      val eoSame = R.rasterizeEdges {region = reg, fillRule = R.EvenOdd, edges = outer @ innerSame}
      val nzOpp = R.rasterizeEdges {region = reg, fillRule = R.NonZero, edges = outer @ innerOpp}
    in
      check ("same-winding concentric squares: NonZero fills center (area 64)",
             near 1e~9 (sumArray nzSame, 64.0)
             andalso near 1e~9 (Array.sub (nzSame, 5 * 10 + 5), 1.0));
      check ("same-winding concentric squares: EvenOdd punches hole (area 64-16=48)",
             near 1e~9 (sumArray eoSame, 48.0)
             andalso near 1e~9 (Array.sub (eoSame, 5 * 10 + 5), 0.0));
      check ("opposite-winding concentric squares: NonZero punches hole (area 48)",
             near 1e~9 (sumArray nzOpp, 48.0)
             andalso near 1e~9 (Array.sub (nzOpp, 5 * 10 + 5), 0.0))
    end

  fun clippedRegionsAndContours () =
    let
      (* Large rectangle [-5, 15] x [-5, 15] clipped to sub-region [3, 8) x [2, 6):
         every pixel inside the shifted region must have exact coverage 1.0 via leftCover! *)
      val bigRect = rectEdges (~5.0, ~5.0, 15.0, 15.0, true)
      val clippedFull = R.rasterizeEdges {
        region = {x0 = 3, y0 = 2, width = 5, height = 4},
        fillRule = R.NonZero,
        edges = bigRect
      }
      (* Diagonal edge crossing left boundary of clipped region *)
      val shifted = R.rasterizeEdges {
        region = {x0 = 2, y0 = 2, width = 4, height = 4},
        fillRule = R.NonZero,
        edges = rectEdges (0.0, 0.0, 4.5, 4.5, true)
      }
      (* Curved circle via rasterizeContours (radius 10 at (12, 12), area = pi*100) *)
      val circle = [
        [G.SegArc {from = G.pt (22.0, 12.0), rx = 10.0, ry = 10.0, xAxisRotationDeg = 0.0,
                   largeArc = false, sweep = true, to = G.pt (2.0, 12.0)},
         G.SegArc {from = G.pt (2.0, 12.0), rx = 10.0, ry = 10.0, xAxisRotationDeg = 0.0,
                   largeArc = false, sweep = true, to = G.pt (22.0, 12.0)}]
      ]
      val circCov = R.rasterizeContours {
        region = {x0 = 0, y0 = 0, width = 24, height = 24},
        fillRule = R.NonZero,
        tolerance = 0.002,
        contours = circle
      }
      val raisedNeg =
        (ignore (R.rasterizeEdges {region = {x0 = 0, y0 = 0, width = ~1, height = 4},
                                   fillRule = R.NonZero, edges = []}); false)
        handle Domain => true
      val emptyZero = R.rasterizeEdges {
        region = {x0 = 0, y0 = 0, width = 0, height = 4},
        fillRule = R.NonZero,
        edges = bigRect
      }
    in
      check ("shifted region completely inside larger rect has area 20.0",
             near 1e~9 (sumArray clippedFull, 20.0));
      check ("partially overlapping shifted region [2..6)x[2..6) vs [0..4.5]x[0..4.5] has area 6.25",
             near 1e~9 (sumArray shifted, 6.25));
      check ("rasterizeContours circle area approximates pi*100",
             near 0.2 (sumArray circCov, Math.pi * 100.0));
      check ("negative region dimension raises Domain", raisedNeg);
      check ("zero-width region returns empty array", Array.length emptyZero = 0)
    end

  val tests =
    Test.describe "geom2d/raster"
      [Test.it "dist-and-winding" distAndWinding,
       Test.it "rectangles-and-triangles" rectanglesAndTriangles,
       Test.it "fill-rules-and-holes" fillRulesAndHoles,
       Test.it "clipped-regions-and-contours" clippedRegionsAndContours]
end

structure Geom2dRasterTestsMain =
  Main (struct val name = "geom2d/raster" val tests = Geom2dRasterTests.tests end)
val () = Geom2dRasterTestsMain.main ()
