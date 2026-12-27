(* libraries: test/unit *)
(* Geom2d: parametric curves (quadToCubic, evalSegment, degenerate-safe
   tangentAt / startAngleRad / endAngleRad per SVG 2 section 9.5, De Casteljau
   splitSegment, adaptive flattenSegment, and affine transformSegment). *)
structure Geom2dCurvesTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt (eps, p1 : Geom2d.point, p2 : Geom2d.point) =
    approx (eps, #x p1, #x p2) andalso approx (eps, #y p1, #y p2)

  fun approxAngle (eps, a, b) =
    let
      val d = Math.atan2 (Math.sin (a - b), Math.cos (a - b))
    in
      Real.abs d <= eps
    end

  fun quadElevation () =
    let
      val p0 = Geom2d.pt (1.0, ~2.0)
      val p1 = Geom2d.pt (7.0, 11.0)
      val p2 = Geom2d.pt (13.0, 3.0)
      val qSeg = Geom2d.SegQuad (p0, p1, p2)
      val (c0, c1, c2, c3) = Geom2d.quadToCubic (p0, p1, p2)
      val cSeg = Geom2d.SegCubic (c0, c1, c2, c3)
      fun checkT i =
        let val t = Real.fromInt i / 20.0
        in
          approxPt (1.0e~12, Geom2d.evalSegment (qSeg, t), Geom2d.evalSegment (cSeg, t))
        end
    in
      check ("quadToCubic endpoints exact", approxPt (1.0e~12, c0, p0) andalso approxPt (1.0e~12, c3, p2));
      check ("quadToCubic pointwise agreement", List.all checkT (List.tabulate (21, fn i => i)));
      check ("quadToCubic length agreement",
             approx (1.0e~9, Geom2d.segmentLength qSeg, Geom2d.segmentLength cSeg))
    end

  fun tangentsAndSvg2Degenerates () =
    let
      val p0 = Geom2d.pt (0.0, 0.0)
      val p1 = Geom2d.pt (0.0, 10.0)
      val p2 = Geom2d.pt (10.0, 10.0)
      val p3 = Geom2d.pt (10.0, 0.0)
      val cubic = Geom2d.SegCubic (p0, p1, p2, p3)
      (* Central finite difference check on smooth interior *)
      val h = 1.0e~6
      val pm = Geom2d.evalSegment (cubic, 0.37 - h)
      val pp = Geom2d.evalSegment (cubic, 0.37 + h)
      val fd = Geom2d.scaleVec (0.5 / h, Geom2d.subPt (pp, pm))
      val tg = Geom2d.tangentAt (cubic, 0.37)

      (* Coincident control points per SVG 2 section 9.5 *)
      val qStartDeg = Geom2d.SegQuad (p0, p0, Geom2d.pt (3.0, 4.0))
      val qEndDeg = Geom2d.SegQuad (Geom2d.pt (1.0, 1.0), Geom2d.pt (4.0, 5.0), Geom2d.pt (4.0, 5.0))
      val cP0eqP1 = Geom2d.SegCubic (p0, p0, Geom2d.pt (0.0, 5.0), Geom2d.pt (10.0, 0.0))
      val cP0eqP1eqP2 = Geom2d.SegCubic (p0, p0, p0, Geom2d.pt (~3.0, 3.0))
      val cP2eqP3 = Geom2d.SegCubic (p0, Geom2d.pt (5.0, 0.0), Geom2d.pt (5.0, 5.0), Geom2d.pt (5.0, 5.0))
      val cP1eqP2eqP3 = Geom2d.SegCubic (p0, Geom2d.pt (4.0, ~4.0), Geom2d.pt (4.0, ~4.0), Geom2d.pt (4.0, ~4.0))
      val collapsed = [
        Geom2d.SegLine (p0, p0),
        Geom2d.SegQuad (p0, p0, p0),
        Geom2d.SegCubic (p0, p0, p0, p0),
        Geom2d.SegArc {from = p0, rx = 5.0, ry = 5.0, xAxisRotationDeg = 0.0,
                       largeArc = false, sweep = true, to = p0}
      ]
      fun expectAngle (label, got, expected) =
        case got of
          SOME a => check (label, approxAngle (1.0e~12, a, expected))
        | NONE => check (label, false)
    in
      check ("cubic interior tangent matches finite diff",
             approx (1.0e~5, #dx tg, #dx fd) andalso approx (1.0e~5, #dy tg, #dy fd));
      expectAngle ("quad P0=P1 startAngle", Geom2d.startAngleRad qStartDeg, Math.atan2 (4.0, 3.0));
      expectAngle ("quad P1=P2 endAngle", Geom2d.endAngleRad qEndDeg, Math.atan2 (4.0, 3.0));
      expectAngle ("cubic P0=P1 startAngle uses P2-P0", Geom2d.startAngleRad cP0eqP1, Math.pi / 2.0);
      expectAngle ("cubic P0=P1=P2 startAngle uses P3-P0", Geom2d.startAngleRad cP0eqP1eqP2, 3.0 * Math.pi / 4.0);
      expectAngle ("cubic P2=P3 endAngle uses P3-P1", Geom2d.endAngleRad cP2eqP3, Math.pi / 2.0);
      expectAngle ("cubic P1=P2=P3 endAngle uses P3-P0", Geom2d.endAngleRad cP1eqP2eqP3, ~(Math.pi / 4.0));
      check ("collapsed segments yield NONE angles",
             List.all (fn s => not (isSome (Geom2d.startAngleRad s)) andalso not (isSome (Geom2d.endAngleRad s))) collapsed)
    end

  fun splittingSegments () =
    let
      val segs = [
        ("line", Geom2d.SegLine (Geom2d.pt (1.0, 2.0), Geom2d.pt (9.0, ~4.0))),
        ("quad", Geom2d.SegQuad (Geom2d.pt (0.0, 0.0), Geom2d.pt (4.0, 9.0), Geom2d.pt (10.0, 2.0))),
        ("cubic", Geom2d.SegCubic (Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 8.0), Geom2d.pt (7.0, ~5.0), Geom2d.pt (12.0, 3.0))),
        ("arc-large", Geom2d.SegArc {
          from = Geom2d.pt (10.0, 0.0), rx = 6.0, ry = 3.0, xAxisRotationDeg = 30.0,
          largeArc = true, sweep = true, to = Geom2d.pt (0.0, 5.0)
        }),
        ("arc-scaled-lambda", Geom2d.SegArc {
          from = Geom2d.pt (0.0, 0.0), rx = 2.0, ry = 1.0, xAxisRotationDeg = 20.0,
          largeArc = false, sweep = false, to = Geom2d.pt (10.0, 4.0)
        })
      ]
      fun checkOne (name, seg) =
        List.app (fn t =>
          let
            val (s1, s2) = Geom2d.splitSegment (seg, t)
            val lFull = Geom2d.segmentLength seg
            val lSum = Geom2d.segmentLength s1 + Geom2d.segmentLength s2
            val pMid = Geom2d.evalSegment (seg, t)
            val okLeft = List.all (fn i =>
              let val u = Real.fromInt i / 10.0
              in approxPt (1.0e~9, Geom2d.evalSegment (s1, u), Geom2d.evalSegment (seg, t * u)) end)
              (List.tabulate (11, fn i => i))
            val okRight = List.all (fn i =>
              let val u = Real.fromInt i / 10.0
              in approxPt (1.0e~9, Geom2d.evalSegment (s2, u), Geom2d.evalSegment (seg, t + (1.0 - t) * u)) end)
              (List.tabulate (11, fn i => i))
          in
            check (name ^ " split join point",
                   approxPt (1.0e~10, Geom2d.evalSegment (s1, 1.0), pMid)
                   andalso approxPt (1.0e~10, Geom2d.evalSegment (s2, 0.0), pMid));
            check (name ^ " left trace", okLeft);
            check (name ^ " right trace", okRight);
            check (name ^ " length additivity", approx (1.0e~7, lSum, lFull))
          end) [0.25, 0.5, 0.73]
    in
      List.app checkOne segs
    end

  fun distPointToSeg (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point) : real =
    let
      val ab = Geom2d.subPt (b, a)
      val ap = Geom2d.subPt (p, a)
      val lenSq = Geom2d.dot (ab, ab)
    in
      if lenSq <= 1.0e~24 then Geom2d.dist (p, a)
      else
        let
          val t = Real.max (0.0, Real.min (1.0, Geom2d.dot (ap, ab) / lenSq))
          val proj = Geom2d.lerpPt t (a, b)
        in
          Geom2d.dist (p, proj)
        end
    end

  fun maxDistToPolyline (p, pts) =
    let
      fun go ([], best) = best
        | go ([_], best) = best
        | go (a :: (rest as b :: _), best) =
            go (rest, Real.min (best, distPointToSeg (p, a, b)))
    in
      go (pts, 1.0e300)
    end

  fun flatteningSegments () =
    let
      (* S-curve cubic whose midpoint lies directly on the start-end chord *)
      val sCurve = Geom2d.SegCubic (Geom2d.pt (0.0, 0.0), Geom2d.pt (3.0, 6.0), Geom2d.pt (7.0, ~6.0), Geom2d.pt (10.0, 0.0))
      val quad = Geom2d.SegQuad (Geom2d.pt (0.0, 0.0), Geom2d.pt (5.0, 12.0), Geom2d.pt (10.0, 0.0))
      val arc = Geom2d.SegArc {
        from = Geom2d.pt (10.0, 0.0), rx = 10.0, ry = 5.0, xAxisRotationDeg = 25.0,
        largeArc = true, sweep = true, to = Geom2d.pt (0.0, 5.0)
      }
      val tol = 0.02
      fun checkFlat (name, seg) =
        let
          val pts = Geom2d.flattenSegment (tol, seg)
          val firstPt = List.hd pts
          val lastPt = List.last pts
          val maxErr =
            List.foldl (fn (i, m) =>
              let
                val t = Real.fromInt i / 400.0
                val p = Geom2d.evalSegment (seg, t)
              in
                Real.max (m, maxDistToPolyline (p, pts))
              end) 0.0 (List.tabulate (401, fn i => i))
        in
          check (name ^ " starts at eval(0)", approxPt (1.0e~12, firstPt, Geom2d.evalSegment (seg, 0.0)));
          check (name ^ " ends at eval(1)", approxPt (1.0e~12, lastPt, Geom2d.evalSegment (seg, 1.0)));
          check (name ^ " max deviation <= tol", maxErr <= tol + 1.0e~9)
        end
    in
      check ("S-curve actually subdivides (> 2 points)", List.length (Geom2d.flattenSegment (tol, sCurve)) > 4);
      checkFlat ("s-curve", sCurve);
      checkFlat ("quad", quad);
      checkFlat ("arc", arc);
      check ("line yields 2 points", List.length (Geom2d.flattenSegment (0.01, Geom2d.SegLine (Geom2d.pt (0.0, 0.0), Geom2d.pt (5.0, 5.0)))) = 2)
    end

  fun transformingSegments () =
    let
      val mats = [
        ("translate-rotate", Geom2d.mul (Geom2d.translate (10.0, ~5.0), Geom2d.rotateDeg 37.0)),
        ("nonuniform-skew", Geom2d.mul (Geom2d.scale (2.5, 0.6), Geom2d.skewXDeg 30.0)),
        ("reflect-x", Geom2d.mul (Geom2d.translate (3.0, 4.0), Geom2d.scale (1.0, ~2.0))),
        ("reflect-skew-rot",
         Geom2d.mul (Geom2d.rotateDeg ~55.0, Geom2d.mul (Geom2d.skewYDeg 20.0, Geom2d.scale (~1.5, 2.2))))
      ]
      val segs = [
        ("line", Geom2d.SegLine (Geom2d.pt (1.0, 2.0), Geom2d.pt (5.0, ~3.0))),
        ("quad", Geom2d.SegQuad (Geom2d.pt (0.0, 0.0), Geom2d.pt (3.0, 7.0), Geom2d.pt (8.0, 1.0))),
        ("cubic", Geom2d.SegCubic (Geom2d.pt (~1.0, 2.0), Geom2d.pt (2.0, 9.0), Geom2d.pt (6.0, ~4.0), Geom2d.pt (9.0, 3.0))),
        ("arc-small", Geom2d.SegArc {
          from = Geom2d.pt (4.0, 0.0), rx = 4.0, ry = 2.0, xAxisRotationDeg = 25.0,
          largeArc = false, sweep = true, to = Geom2d.pt (0.0, 3.0)
        }),
        ("arc-large-neg-sweep", Geom2d.SegArc {
          from = Geom2d.pt (~2.0, 1.0), rx = 5.0, ry = 3.0, xAxisRotationDeg = ~40.0,
          largeArc = true, sweep = false, to = Geom2d.pt (3.0, ~2.0)
        })
      ]
      (* Verify explicit sweep flip on reflection *)
      val testArc = Geom2d.SegArc {
        from = Geom2d.pt (1.0, 0.0), rx = 2.0, ry = 1.0, xAxisRotationDeg = 15.0,
        largeArc = false, sweep = true, to = Geom2d.pt (0.0, 1.0)
      }
      val reflectedArc = Geom2d.transformSegment (Geom2d.scale (~1.0, 1.0), testArc)
    in
      check ("reflection flips SegArc sweep flag",
             case reflectedArc of Geom2d.SegArc a => #sweep a = false | _ => false);
      List.app (fn (mName, m) =>
        List.app (fn (sName, seg) =>
          let
            val seg' = Geom2d.transformSegment (m, seg)
            val ok = List.all (fn i =>
              let
                val t = Real.fromInt i / 24.0
                val p1 = Geom2d.evalSegment (seg', t)
                val p2 = Geom2d.applyPoint (m, Geom2d.evalSegment (seg, t))
              in
                approxPt (1.0e~9, p1, p2)
              end) (List.tabulate (25, fn i => i))
          in
            check (mName ^ " on " ^ sName, ok)
          end) segs) mats;
      let
        val ln = Geom2d.SegLine (Geom2d.pt (1.0, 2.0), Geom2d.pt (5.0, 6.0))
        val badLn = Geom2d.SegLine (Geom2d.pt (0.0 / 0.0, 0.0), Geom2d.pt (1.0, 1.0))
        val qd = Geom2d.SegQuad (Geom2d.pt (0.0, 0.0), Geom2d.pt (2.0, 4.0), Geom2d.pt (4.0, 0.0))
        val cb = Geom2d.SegCubic (Geom2d.pt (~1.0, 1.0), Geom2d.pt (0.0, 2.0), Geom2d.pt (1.0, 2.0), Geom2d.pt (2.0, 1.0))
        val transformed = Geom2d.transformContours (Geom2d.translate (10.0, ~5.0), [[ln, badLn], [qd]])
        val badMat = {a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = Real.posInf, f = 0.0}
      in
        check ("isFiniteSegment/segmentStart/segmentEnd",
               Geom2d.isFiniteSegment ln andalso not (Geom2d.isFiniteSegment badLn)
               andalso approxPt (0.0, Geom2d.segmentStart ln, Geom2d.pt (1.0, 2.0))
               andalso approxPt (0.0, Geom2d.segmentEnd ln, Geom2d.pt (5.0, 6.0))
               andalso approxPt (0.0, Geom2d.segmentStart qd, Geom2d.pt (0.0, 0.0))
               andalso approxPt (0.0, Geom2d.segmentEnd cb, Geom2d.pt (2.0, 1.0))
               andalso approxPt (0.0, Geom2d.segmentStart testArc, Geom2d.pt (1.0, 0.0))
               andalso approxPt (0.0, Geom2d.segmentEnd testArc, Geom2d.pt (0.0, 1.0)));
        check ("contoursBounds and transformContours",
               (case Geom2d.contoursBounds [] of Geom2d.EmptyBox => true | Geom2d.Box _ => false)
               andalso (case Geom2d.contoursBounds [[badLn]] of Geom2d.EmptyBox => true | Geom2d.Box _ => false)
               andalso List.null (Geom2d.transformContours (badMat, [[ln]]))
               andalso (case Geom2d.contoursBounds transformed of
                          Geom2d.Box b =>
                            approx (1.0e~12, #minX b, 10.0) andalso approx (1.0e~12, #minY b, ~5.0)
                            andalso approx (1.0e~12, #maxX b, 15.0) andalso approx (1.0e~12, #maxY b, 1.0)
                        | Geom2d.EmptyBox => false))
      end
    end

  fun extremeCurveRegressions () =
    let
      val nan = 0.0 / 0.0
      val nanLine = Geom2d.SegLine (Geom2d.pt (nan, 0.0), Geom2d.pt (1.0, 0.0))
      val infLine = Geom2d.SegLine (Geom2d.pt (0.0, 0.0), Geom2d.pt (Real.posInf, 0.0))
      val hugeArc = Geom2d.SegArc {
        from = Geom2d.pt (1.0e30, 0.0), rx = 1.0e30, ry = 1.0e30,
        xAxisRotationDeg = 0.0, largeArc = false, sweep = true,
        to = Geom2d.pt (0.0, 1.0e30)
      }
      val hugeFlat = Geom2d.flattenSegment (0.01, hugeArc)
      val nanCubic = Geom2d.SegCubic (
        Geom2d.pt (0.0, 0.0), Geom2d.pt (nan, 1.0),
        Geom2d.pt (2.0, 1.0), Geom2d.pt (3.0, 0.0)
      )
      val nanFlat = Geom2d.flattenSegment (0.01, nanCubic)
      val qArc = Geom2d.SegArc {
        from = Geom2d.pt (1.0, 0.0), rx = 1.0, ry = 1.0,
        xAxisRotationDeg = 0.0, largeArc = false, sweep = true,
        to = Geom2d.pt (0.0, 1.0)
      }
      val smallM = Geom2d.scale (1.0e~7, 1.0e~7)
      val smallArc = Geom2d.transformSegment (smallM, qArc)
      val unitQuad = Geom2d.SegQuad (Geom2d.pt (0.0, 0.0), Geom2d.pt (0.5, 1.0), Geom2d.pt (1.0, 0.0))
      val tinyQuad = Geom2d.SegQuad (Geom2d.pt (0.0, 0.0), Geom2d.pt (0.5e~12, 1.0e~12), Geom2d.pt (1.0e~12, 0.0))
      val lenUnit = Geom2d.segmentLength unitQuad
      val lenTiny = Geom2d.segmentLength tinyQuad
    in
      check ("startAngleRad/endAngleRad return NONE on NaN/Inf segments",
             not (isSome (Geom2d.startAngleRad nanLine))
             andalso not (isSome (Geom2d.endAngleRad nanLine))
             andalso not (isSome (Geom2d.startAngleRad infLine))
             andalso not (isSome (Geom2d.endAngleRad infLine)));
      check ("flattenSegment on 1e30 arc caps steps without Overflow",
             List.length hugeFlat >= 2
             andalso List.length hugeFlat <= 65537
             andalso approxPt (1.0e18, List.hd hugeFlat, Geom2d.pt (1.0e30, 0.0))
             andalso approxPt (1.0e18, List.last hugeFlat, Geom2d.pt (0.0, 1.0e30)));
      check ("flattenSegment on NaN cubic terminates immediately with 2 points",
             List.length nanFlat = 2);
      check ("transformSegment with scale(1e-7, 1e-7) preserves curved arc",
             (case smallArc of Geom2d.SegArc a => #rx a > 0.0 andalso #ry a > 0.0 | _ => false)
             andalso approxPt (1.0e~16, Geom2d.evalSegment (smallArc, 0.5),
                               Geom2d.applyPoint (smallM, Geom2d.evalSegment (qArc, 0.5))));
      check ("segmentLength on 1e-12 tiny quadratic maintains relative accuracy",
             Real.abs (lenTiny - 1.0e~12 * lenUnit) <= 1.0e~20)
    end

  val tests =
    Test.describe "geom2d/curves"
      [Test.it "quad-to-cubic" quadElevation,
       Test.it "tangents-and-svg2-degenerates" tangentsAndSvg2Degenerates,
       Test.it "split-segment" splittingSegments,
       Test.it "flatten-segment" flatteningSegments,
       Test.it "transform-segment" transformingSegments,
       Test.it "extreme-curve-regressions" extremeCurveRegressions]
end

structure Geom2dCurvesTestsMain = Main (struct val name = "geom2d/curves" val tests = Geom2dCurvesTests.tests end)
val () = Geom2dCurvesTestsMain.main ()
