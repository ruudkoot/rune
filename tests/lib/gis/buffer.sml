(* libraries: test/unit geom2d math/float gis *)
(* Unit tests for GeoBuffer caps, joins, single-sided, and negative erosion (docs/plans/lib/gis.md, M4). *)
structure GisBufferTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure T = GeoTopo
  structure B = GeoBuffer

  fun approx (a, b, eps) = Real.abs (a - b) <= eps
  fun isGisErr code (E.GisError {code = c, ...}) = c = code
    | isGisErr _ _ = false

  fun wkt s = Wkt.fromString s

  fun testPointAndLineBuffers () =
    let
      val pt = wkt "POINT (10 20)"
      val ptRound = B.buffer (2.0, pt)
      val ptSq = B.bufferWith ({quadrantSegments = 4, cap = B.CapSquare, join = B.JoinBevel, singleSided = false}, 2.0, pt)
      val ln = wkt "LINESTRING (0 0, 4 0)"
      val lnFlat = B.bufferWith ({quadrantSegments = 8, cap = B.CapFlat, join = B.JoinRound, singleSided = false}, 1.0, ln)
      val lnSquare = B.bufferWith ({quadrantSegments = 8, cap = B.CapSquare, join = B.JoinRound, singleSided = false}, 1.0, ln)
      val lnRound = B.bufferWith ({quadrantSegments = 16, cap = B.CapRound, join = B.JoinRound, singleSided = false}, 1.0, ln)
      val lnLeft = B.bufferWith ({quadrantSegments = 8, cap = B.CapFlat, join = B.JoinRound, singleSided = true}, 1.0, ln)
      val lnRight = B.bufferWith ({quadrantSegments = 8, cap = B.CapFlat, join = B.JoinRound, singleSided = true}, ~1.0, ln)
      val corner = wkt "LINESTRING (0 0, 4 0, 4 4)"
      val cMitre = B.bufferWith ({quadrantSegments = 8, cap = B.CapFlat, join = B.JoinMitre 5.0, singleSided = false}, 1.0, corner)
      val cBevel = B.bufferWith ({quadrantSegments = 8, cap = B.CapFlat, join = B.JoinBevel, singleSided = false}, 1.0, corner)
      val loopLn = wkt "LINESTRING (0 0, 4 0, 4 4, 0 4, 0 0)"
      val loopBuf = B.bufferWith ({quadrantSegments = 4, cap = B.CapFlat, join = B.JoinMitre 5.0, singleSided = false}, 0.5, loopLn)
    in
      check ("point CapRound area approaches pi*r^2",
        approx (T.area ptRound, Math.pi * 4.0, 0.2) andalso T.contains (ptRound, pt));
      check ("point CapSquare area = 16",
        approx (T.area ptSq, 16.0, 1.0e~9));
      check ("line CapFlat area = 8",
        approx (T.area lnFlat, 8.0, 1.0e~9));
      check ("line CapSquare area = 12",
        approx (T.area lnSquare, 12.0, 1.0e~9));
      check ("line CapRound area approaches 8 + pi",
        approx (T.area lnRound, 8.0 + Math.pi, 0.05));
      check ("singleSided positive covers y>0 only",
        approx (T.area lnLeft, 4.0, 1.0e~9)
        andalso T.contains (lnLeft, wkt "POINT (2 0.5)")
        andalso T.disjoint (lnLeft, wkt "POINT (2 -0.5)"));
      check ("singleSided negative covers y<0 only",
        approx (T.area lnRight, 4.0, 1.0e~9)
        andalso T.contains (lnRight, wkt "POINT (2 -0.5)")
        andalso T.disjoint (lnRight, wkt "POINT (2 0.5)"));
      check ("JoinMitre area > JoinBevel area at 90-deg corner",
        T.area cMitre > T.area cBevel andalso approx (T.area cMitre - T.area cBevel, 0.5, 1.0e~9));
      check ("closed LineString buffer produces donut with hole",
        G.ringCount loopBuf = 2 andalso approx (T.area loopBuf, 25.0 - 9.0, 1.0e~9))
    end

  fun testPolygonBufferAndErosion () =
    let
      val sq = G.withSrid (SOME 4326) (wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))")
      val sqGrow = B.buffer (1.0, sq)
      val sqErode = B.buffer (~2.0, sq)
      val sqGone = B.buffer (~6.0, sq)
      val sqZero = B.buffer (0.0, sq)
      val sqHole = wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (4 4, 4 6, 6 6, 6 4, 4 4))"
      val sqHoleGrow = B.buffer (1.5, sqHole)
      val sqHoleErode = B.buffer (~1.0, sqHole)
      val dumbbell = wkt "POLYGON ((0 0, 4 0, 4 1.5, 6 1.5, 6 0, 10 0, 10 4, 6 4, 6 2.5, 4 2.5, 4 4, 0 4, 0 0))"
      val splitDumbbell = B.buffer (~0.75, dumbbell)
    in
      check ("polygon positive buffer preserves SRID and expands area",
        #srid sqGrow = SOME 4326
        andalso approx (T.area sqGrow, 140.0 + Math.pi, 0.15)
        andalso T.contains (sqGrow, sq));
      check ("polygon negative erosion shrinks 10x10 by 2 to 6x6 (area 36)",
        approx (T.area sqErode, 36.0, 1.0e~9) andalso T.contains (sq, sqErode));
      check ("over-erosion yields empty polygon",
        G.isEmpty sqGone);
      check ("zero buffer preserves polygon area",
        approx (T.area sqZero, 100.0, 1.0e~9));
      check ("positive buffer of 1.5 closes 2x2 hole cleanly",
        G.ringCount sqHoleGrow = 1);
      check ("negative erosion of holed polygon enlarges hole with JoinRound (area = 52 - pi)",
        approx (T.area sqHoleErode, 52.0 - Math.pi, 0.15));
      check ("negative erosion of holed polygon with JoinMitre (area = 8^2 - 4^2 = 48)",
        approx (T.area (B.bufferWith ({quadrantSegments = 4, cap = B.CapRound, join = B.JoinMitre 5.0, singleSided = false}, ~1.0, sqHole)), 48.0, 1.0e~9));
      check ("negative erosion pinches thin dumbbell neck into 2 parts",
        G.partCount splitDumbbell = 2)
    end

  fun testLimitsAndErrors () =
    let
      val pt = wkt "POINT (0 0)"
      val tightLim : L.limits = {
        maxCoords = 100, maxRings = 10, maxParts = 10, maxNestingDepth = 10,
        maxInputBytes = IntInf.fromInt 1024, maxGridCells = 100, maxBufferSegments = 16, maxOverlayNodes = 100
      }
    in
      raises ("non-finite distance raises InvalidGeometry",
        isGisErr E.InvalidGeometry, fn () => B.buffer (Real.posInf, pt));
      raises ("non-positive quadrantSegments raises InvalidGeometry",
        isGisErr E.InvalidGeometry, fn () =>
          B.bufferWith ({quadrantSegments = 0, cap = B.CapRound, join = B.JoinRound, singleSided = false}, 1.0, pt));
      raises ("excessive quadrantSegments raises LimitExceeded",
        isGisErr E.LimitExceeded, fn () =>
          B.bufferWithLimits tightLim ({quadrantSegments = 10, cap = B.CapRound, join = B.JoinRound, singleSided = false}, 1.0, pt));
      raises ("huge quadrantSegments raises LimitExceeded without Int Overflow",
        isGisErr E.LimitExceeded, fn () =>
          B.bufferWith ({quadrantSegments = 1000000000, cap = B.CapRound, join = B.JoinRound, singleSided = false}, 1.0, pt))
    end

  fun testSingleSidedAndDegenerateRegressions () =
    let
      val ln = wkt "LINESTRING (0 0, 4 0)"
      val ssParams = {quadrantSegments = 8, cap = B.CapFlat, join = B.JoinRound, singleSided = true}
      val ssZero = B.bufferWith (ssParams, 0.0, ln)
      val sqCcw = wkt "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0))"
      val sqCw = wkt "POLYGON ((0 0, 0 4, 4 4, 4 0, 0 0))"
      val bCcw = B.bufferWith (ssParams, 1.0, sqCcw)
      val bCw = B.bufferWith (ssParams, 1.0, sqCw)
      val microStart = G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (1.0e~16, 0.0), G.xy (4.0, 0.0)])
      val microSq = B.bufferWith ({quadrantSegments = 8, cap = B.CapSquare, join = B.JoinRound, singleSided = false}, 1.0, microStart)
    in
      check ("singleSided with zero distance on LineString returns empty polygon",
        G.isEmpty ssZero);
      check ("singleSided on CW vs CCW polygon produces identical normalized result",
        approx (T.area bCcw, T.area bCw, 1.0e~9) andalso T.equals (bCcw, bCw));
      check ("near-zero starting segment preserves CapSquare end cap",
        approx (T.area microSq, 12.0, 1.0e~9))
    end

  val tests =
    Test.describe "gis/buffer"
      [Test.it "point-and-line-buffers" testPointAndLineBuffers,
       Test.it "polygon-buffer-and-erosion" testPolygonBufferAndErosion,
       Test.it "limits-and-errors" testLimitsAndErrors,
       Test.it "single-sided-and-degenerate-regressions" testSingleSidedAndDegenerateRegressions]
end

structure GisBufferMain = Main (struct val name = "gis/buffer" val tests = GisBufferTests.tests end)
val () = GisBufferMain.main ()
