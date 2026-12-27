(* libraries: test/unit *)
(* Geom2d: exact analytical tight segmentBounds for lines, quadratics, cubics
   (including |a| < 1e-12 linear fallback and cancellation stress), and rotated
   elliptical arcs, verified against exact formulas and 4,000-sample sweeps. *)
structure Geom2dBoundsTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxBox (eps, b1 : Geom2d.box, b2 : Geom2d.box) =
    approx (eps, #minX b1, #minX b2) andalso approx (eps, #minY b1, #minY b2)
    andalso approx (eps, #maxX b1, #maxX b2) andalso approx (eps, #maxY b1, #maxY b2)

  fun sampleBounds (seg, n) : Geom2d.box =
    let
      val p0 = Geom2d.evalSegment (seg, 0.0)
      fun loop (i, minX, minY, maxX, maxY) =
        if i > n then {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
        else
          let val p = Geom2d.evalSegment (seg, Real.fromInt i / Real.fromInt n)
          in
            loop (i + 1,
                  Real.min (minX, #x p), Real.min (minY, #y p),
                  Real.max (maxX, #x p), Real.max (maxY, #y p))
          end
    in
      loop (1, #x p0, #y p0, #x p0, #y p0)
    end

  fun checkAgainstDenseSweep (label, seg, tol) =
    let
      val exact = Geom2d.segmentBounds seg
      val sampled = sampleBounds (seg, 4000)
      val neverUnder =
        #minX exact <= #minX sampled + 1.0e~11
        andalso #minY exact <= #minY sampled + 1.0e~11
        andalso #maxX exact >= #maxX sampled - 1.0e~11
        andalso #maxY exact >= #maxY sampled - 1.0e~11
      val tight =
        Real.abs (#minX exact - #minX sampled) <= tol
        andalso Real.abs (#minY exact - #minY sampled) <= tol
        andalso Real.abs (#maxX exact - #maxX sampled) <= tol
        andalso Real.abs (#maxY exact - #maxY sampled) <= tol
    in
      check (label ^ " never underestimates", neverUnder);
      check (label ^ " tight vs dense sweep", tight)
    end

  fun lineAndQuadBounds () =
    let
      val line = Geom2d.SegLine (Geom2d.pt (5.0, ~2.0), Geom2d.pt (~3.0, 7.0))
      val arch = Geom2d.SegQuad (Geom2d.pt (0.0, 0.0), Geom2d.pt (5.0, 10.0), Geom2d.pt (10.0, 0.0))
      val mono = Geom2d.SegQuad (Geom2d.pt (0.0, 0.0), Geom2d.pt (3.0, 4.0), Geom2d.pt (10.0, 10.0))
      val tilted = Geom2d.SegQuad (Geom2d.pt (1.0, 2.0), Geom2d.pt (~8.0, 9.0), Geom2d.pt (4.0, ~3.0))
    in
      check ("line exact", approxBox (1.0e~12, Geom2d.segmentBounds line, {minX = ~3.0, minY = ~2.0, maxX = 5.0, maxY = 7.0}));
      check ("quad arch exact peak y=5",
             approxBox (1.0e~12, Geom2d.segmentBounds arch, {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 5.0}));
      check ("quad monotonic = endpoints",
             approxBox (1.0e~12, Geom2d.segmentBounds mono, {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}));
      checkAgainstDenseSweep ("quad tilted", tilted, 1.0e~5)
    end

  fun cubicBoundsAndNumericalEdgeCases () =
    let
      (* S-curve with symmetric extrema: x(t) monotonic, y(t) = 3*u^2*t*10 + 3*u*t^2*(-10) = 30*t*(1-t)*(1-2t)
         y'(t) = 30*(1 - 6t + 6t^2) = 0 at t = (3 +- sqrt 3) / 6; max |y| = 10 / (2 * sqrt 3) = 5 / sqrt 3 *)
      val sCurve = Geom2d.SegCubic (Geom2d.pt (0.0, 0.0), Geom2d.pt (3.0, 10.0), Geom2d.pt (7.0, ~10.0), Geom2d.pt (10.0, 0.0))
      val expectedPeak = 5.0 / Math.sqrt 3.0

      (* Exact a = 0 cubic (degree-elevated quadratic): y = (0, 10, 10, 0) => a_y = 0, peak at t=0.5 is 7.5 *)
      val aZero = Geom2d.SegCubic (Geom2d.pt (0.0, 0.0), Geom2d.pt (1.0, 10.0), Geom2d.pt (2.0, 10.0), Geom2d.pt (3.0, 0.0))

      (* Near-linear derivative |a| < 1e-12: perturbation 1e-14 on p3.y *)
      val aTiny = Geom2d.SegCubic (Geom2d.pt (0.0, 0.0), Geom2d.pt (1.0, 10.0), Geom2d.pt (2.0, 10.0), Geom2d.pt (3.0, 1.0e~14))

      (* Cancellation stress: small |a| = 1e-9 while b and c are O(1) *)
      val aSmall = Geom2d.SegCubic (Geom2d.pt (0.0, 0.0), Geom2d.pt (1.0, 10.0), Geom2d.pt (2.0, 10.0), Geom2d.pt (3.0, 1.0e~9))

      (* Loop / cusp cubic with both X and Y extrema inside (0, 1) *)
      val loop = Geom2d.SegCubic (Geom2d.pt (0.0, 0.0), Geom2d.pt (12.0, 10.0), Geom2d.pt (~8.0, 10.0), Geom2d.pt (4.0, 0.0))
    in
      check ("cubic S-curve exact +-5/sqrt(3)",
             approxBox (1.0e~12, Geom2d.segmentBounds sCurve,
                        {minX = 0.0, minY = ~expectedPeak, maxX = 10.0, maxY = expectedPeak}));
      check ("cubic a=0 linear fallback peak y=7.5",
             approxBox (1.0e~12, Geom2d.segmentBounds aZero,
                        {minX = 0.0, minY = 0.0, maxX = 3.0, maxY = 7.5}));
      check ("cubic |a|<1e-12 linear fallback peak y=7.5",
             approxBox (1.0e~10, Geom2d.segmentBounds aTiny,
                        {minX = 0.0, minY = 0.0, maxX = 3.0, maxY = 7.5}));
      check ("cubic |a|=1e-9 stable quadratic peak y=7.5",
             approxBox (1.0e~8, Geom2d.segmentBounds aSmall,
                        {minX = 0.0, minY = 0.0, maxX = 3.0, maxY = 7.5}));
      checkAgainstDenseSweep ("cubic loop", loop, 1.0e~5)
    end

  fun ellipticalArcBounds () =
    let
      (* Axis-aligned semicircle from (5,0) to (-5,0) through (0,5) *)
      val semi = Geom2d.SegArc {
        from = Geom2d.pt (5.0, 0.0), rx = 5.0, ry = 5.0, xAxisRotationDeg = 0.0,
        largeArc = false, sweep = true, to = Geom2d.pt (~5.0, 0.0)
      }
      (* Short arc in first quadrant not crossing any axis extremum *)
      val shortArc = Geom2d.SegArc {
        from = Geom2d.pt (Math.cos 0.3 * 10.0, Math.sin 0.3 * 10.0),
        rx = 10.0, ry = 10.0, xAxisRotationDeg = 0.0,
        largeArc = false, sweep = true,
        to = Geom2d.pt (Math.cos 1.1 * 10.0, Math.sin 1.1 * 10.0)
      }
      (* Rotated 45 deg ellipse: exact full-ellipse half-extents are sqrt((rx^2 + ry^2)/2) *)
      val rx = 10.0
      val ry = 4.0
      val ext45 = Math.sqrt (0.5 * (rx * rx + ry * ry))
      val c45 = Math.cos (Math.pi / 4.0)
      (* Nearly full 359 deg arc on 45-deg rotated ellipse centered at origin *)
      val rotNearFull = Geom2d.SegArc {
        from = Geom2d.pt (rx * c45, rx * c45),
        rx = rx, ry = ry, xAxisRotationDeg = 45.0,
        largeArc = true, sweep = true,
        to = Geom2d.pt (c45 * (rx * Math.cos ~0.02 - ry * Math.sin ~0.02),
                        c45 * (rx * Math.cos ~0.02 + ry * Math.sin ~0.02))
      }
      (* Partial rotated ellipse crossing some extrema but not all *)
      val rotPartial = Geom2d.SegArc {
        from = Geom2d.pt (2.0, ~3.0), rx = 8.0, ry = 3.0, xAxisRotationDeg = 33.0,
        largeArc = false, sweep = true, to = Geom2d.pt (~4.0, 5.0)
      }
      val rotLargeNeg = Geom2d.SegArc {
        from = Geom2d.pt (2.0, ~3.0), rx = 8.0, ry = 3.0, xAxisRotationDeg = ~57.0,
        largeArc = true, sweep = false, to = Geom2d.pt (~4.0, 5.0)
      }
      (* Degenerate zero-radius arc *)
      val degArc = Geom2d.SegArc {
        from = Geom2d.pt (1.0, 5.0), rx = 0.0, ry = 3.0, xAxisRotationDeg = 20.0,
        largeArc = true, sweep = true, to = Geom2d.pt (~2.0, 1.0)
      }
    in
      check ("semicircle exact",
             approxBox (1.0e~12, Geom2d.segmentBounds semi, {minX = ~5.0, minY = 0.0, maxX = 5.0, maxY = 5.0}));
      check ("short quadrant arc equals endpoint box",
             approxBox (1.0e~12, Geom2d.segmentBounds shortArc,
                        {minX = Math.cos 1.1 * 10.0, minY = Math.sin 0.3 * 10.0,
                         maxX = Math.cos 0.3 * 10.0, maxY = Math.sin 1.1 * 10.0}));
      check ("45-deg rotated near-full ellipse exact half-extents",
             approxBox (1.0e~9, Geom2d.segmentBounds rotNearFull,
                        {minX = ~ext45, minY = ~ext45, maxX = ext45, maxY = ext45}));
      check ("degenerate zero-radius arc bounds = endpoints",
             approxBox (1.0e~12, Geom2d.segmentBounds degArc, {minX = ~2.0, minY = 1.0, maxX = 1.0, maxY = 5.0}));
      checkAgainstDenseSweep ("rotated partial arc", rotPartial, 1.0e~4);
      checkAgainstDenseSweep ("rotated large neg-sweep arc", rotLargeNeg, 1.0e~4)
    end

  fun vectorAndBBoxHelpers () =
    let
      val v1 = Geom2d.vec (3.0, 4.0)
      val v2 = Geom2d.vec (1.0, 2.0)
      val p1 = Geom2d.pt (5.0, 6.0)
      val p2 = Geom2d.pt (2.0, 1.0)
      val bb = Geom2d.expandBBox (Geom2d.pointBBox p2, p1)
    in
      check ("zeroVec, subVec, addVecs, subVecs, negVec, normSq, normalize",
             Real.== (Geom2d.norm Geom2d.zeroVec, 0.0)
             andalso approx (1.0e~12, #x (Geom2d.subVec (p1, v2)), 4.0)
             andalso approx (1.0e~12, #dx (Geom2d.addVecs (v1, v2)), 4.0)
             andalso approx (1.0e~12, #dy (Geom2d.subVecs (v1, v2)), 2.0)
             andalso approx (1.0e~12, #dx (Geom2d.negVec v1), ~3.0)
             andalso approx (1.0e~12, Geom2d.normSq v1, 25.0)
             andalso approx (1.0e~12, Geom2d.norm (Geom2d.normalize v1), 1.0));
      check ("emptyBBox, pointBBox, expandBBox",
             (case Geom2d.emptyBBox of Geom2d.EmptyBox => true | Geom2d.Box _ => false)
             andalso (case bb of Geom2d.Box b => approxBox (1.0e~12, b, {minX = 2.0, minY = 1.0, maxX = 5.0, maxY = 6.0})
                               | Geom2d.EmptyBox => false))
    end

  fun shiftedLargeOffsetRegressions () =
    let
      val off = 1.0e12
      val shiftedQuad = Geom2d.SegQuad (
        Geom2d.pt (off, off),
        Geom2d.pt (off + 5.0, off + 10.0),
        Geom2d.pt (off + 10.0, off)
      )
      val shiftedCubic = Geom2d.SegCubic (
        Geom2d.pt (off, off),
        Geom2d.pt (off + 1.0, off + 10.0),
        Geom2d.pt (off + 2.0, off + 10.0),
        Geom2d.pt (off + 3.0, off)
      )
      val bq = Geom2d.segmentBounds shiftedQuad
      val bc = Geom2d.segmentBounds shiftedCubic
    in
      check ("1e12-shifted quad peak y = off + 5.0",
             approx (1.0e~3, #maxY bq - off, 5.0) andalso approx (1.0e~3, #minY bq - off, 0.0));
      check ("1e12-shifted cubic peak y = off + 7.5",
             approx (1.0e~3, #maxY bc - off, 7.5) andalso approx (1.0e~3, #minY bc - off, 0.0))
    end

  val tests =
    Test.describe "geom2d/bounds"
      [Test.it "line-and-quad-bounds" lineAndQuadBounds,
       Test.it "cubic-bounds-and-numerical-edges" cubicBoundsAndNumericalEdgeCases,
       Test.it "elliptical-arc-bounds" ellipticalArcBounds,
       Test.it "vector-and-bbox-helpers" vectorAndBBoxHelpers,
       Test.it "shifted-large-offset-regressions" shiftedLargeOffsetRegressions]
end

structure Geom2dBoundsTestsMain = Main (struct val name = "geom2d/bounds" val tests = Geom2dBoundsTests.tests end)
val () = Geom2dBoundsTestsMain.main ()
