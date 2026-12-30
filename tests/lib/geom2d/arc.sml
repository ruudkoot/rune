(* libraries: test/unit *)
(* Geom2d: W3C SVG 1.1 Appendix F.6 elliptical arcs (all 4 flag combinations,
   degenerate inputs, Lambda > 1 radius scaling, Maisonobe arcToCubics radial
   accuracy, and arc-length quadrature on circles and ellipses vs Ramanujan). *)
structure Geom2dArcTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt (eps, p1 : Geom2d.point, p2 : Geom2d.point) =
    approx (eps, #x p1, #x p2) andalso approx (eps, #y p1, #y p2)

  fun evalCenter (c : Geom2d.arc_center, theta : real) : Geom2d.point =
    let
      val cphi = Math.cos (#phiRad c)
      val sphi = Math.sin (#phiRad c)
      val rxCos = #rx c * Math.cos theta
      val rySin = #ry c * Math.sin theta
    in
      {x = #cx c + cphi * rxCos - sphi * rySin,
       y = #cy c + sphi * rxCos + cphi * rySin}
    end

  (* Radial distance from point p to the true ellipse described by center c:
     in normalized ellipse coordinates (u, v) = R(-phi)*(p - C) / (rx, ry),
     exact radial offset along the ray from center is |(1 - 1/|(u,v)|) * (p - C)|. *)
  fun ellipseRadialError (c : Geom2d.arc_center, p : Geom2d.point) : real =
    let
      val dx = #x p - #cx c
      val dy = #y p - #cy c
      val cphi = Math.cos (#phiRad c)
      val sphi = Math.sin (#phiRad c)
      val lx = cphi * dx + sphi * dy
      val ly = ~sphi * dx + cphi * dy
      val u = lx / #rx c
      val v = ly / #ry c
      val rho = Math.sqrt (u * u + v * v)
    in
      if rho <= 1.0e~15 then Real.min (#rx c, #ry c)
      else Real.abs (1.0 - 1.0 / rho) * Math.sqrt (dx * dx + dy * dy)
    end

  fun allFourFlagCombos () =
    let
      val from = Geom2d.pt (0.0, 0.0)
      val to = Geom2d.pt (6.0, 2.0)
      val combos = [
        ("fA=0,fS=0", false, false),
        ("fA=0,fS=1", false, true),
        ("fA=1,fS=0", true,  false),
        ("fA=1,fS=1", true,  true)
      ]
    in
      List.app (fn (name, la, sw) =>
        let
          val arc : Geom2d.arc_endpoint = {
            from = from, rx = 5.0, ry = 3.0, xAxisRotationDeg = 25.0,
            largeArc = la, sweep = sw, to = to
          }
        in
          case Geom2d.arcToCenter arc of
            NONE => check (name ^ " is SOME", false)
          | SOME c =>
              let
                val pStart = evalCenter (c, #theta1Rad c)
                val pEnd = evalCenter (c, #theta1Rad c + #deltaThetaRad c)
                val dt = #deltaThetaRad c
                val signOk = if sw then dt > 0.0 else dt < 0.0
                val magOk = if la then Real.abs dt > Math.pi else Real.abs dt < Math.pi
              in
                check (name ^ " start point exact", approxPt (1.0e~11, pStart, from));
                check (name ^ " end point exact", approxPt (1.0e~11, pEnd, to));
                check (name ^ " sweep sign matches", signOk);
                check (name ^ " largeArc magnitude matches", magOk)
              end
        end) combos
    end

  fun degenerateAndLambdaScaling () =
    let
      val p = Geom2d.pt (3.0, 4.0)
      val sameEnd : Geom2d.arc_endpoint = {
        from = p, rx = 5.0, ry = 5.0, xAxisRotationDeg = 0.0,
        largeArc = false, sweep = true, to = p
      }
      val zeroRx : Geom2d.arc_endpoint = {
        from = Geom2d.pt (0.0, 0.0), rx = 0.0, ry = 5.0, xAxisRotationDeg = 30.0,
        largeArc = false, sweep = true, to = Geom2d.pt (10.0, 0.0)
      }
      val zeroRy : Geom2d.arc_endpoint = {
        from = Geom2d.pt (0.0, 0.0), rx = 5.0, ry = 0.0, xAxisRotationDeg = 30.0,
        largeArc = false, sweep = true, to = Geom2d.pt (0.0, 8.0)
      }
      (* Lambda = (5/2)^2 = 6.25 > 1 => sqrt(Lambda) = 2.5 => rx = 5.0, ry = 2.5 *)
      val tooSmall : Geom2d.arc_endpoint = {
        from = Geom2d.pt (0.0, 0.0), rx = 2.0, ry = 1.0, xAxisRotationDeg = 0.0,
        largeArc = false, sweep = true, to = Geom2d.pt (10.0, 0.0)
      }
      (* Negative radii must be treated by absolute value per F.6.6 *)
      val negRadii : Geom2d.arc_endpoint = {
        from = Geom2d.pt (0.0, 0.0), rx = ~2.0, ry = ~1.0, xAxisRotationDeg = 0.0,
        largeArc = false, sweep = true, to = Geom2d.pt (10.0, 0.0)
      }
      (* Rotated Lambda > 1 arc *)
      val rotTooSmall : Geom2d.arc_endpoint = {
        from = Geom2d.pt (~3.0, ~4.0), rx = 1.0, ry = 0.5, xAxisRotationDeg = 42.0,
        largeArc = true, sweep = false, to = Geom2d.pt (7.0, 6.0)
      }
      (* Very shallow tiny-angle arc to exercise acos / atan2 near 0 *)
      val tinyArc : Geom2d.arc_endpoint = {
        from = Geom2d.pt (0.0, 0.0), rx = 10000.0, ry = 10000.0, xAxisRotationDeg = 0.0,
        largeArc = false, sweep = true, to = Geom2d.pt (1.0e~3, 0.0)
      }
    in
      check ("equal endpoints -> NONE", not (isSome (Geom2d.arcToCenter sameEnd)));
      check ("rx = 0 -> NONE", not (isSome (Geom2d.arcToCenter zeroRx)));
      check ("ry = 0 -> NONE", not (isSome (Geom2d.arcToCenter zeroRy)));
      check ("equal endpoints arcToCubics -> []", List.null (Geom2d.arcToCubics sameEnd));
      check ("zero rx arcToCubics -> 1 line cubic",
             case Geom2d.arcToCubics zeroRx of
               [(p0, _, _, p3)] => approxPt (1.0e~12, p0, Geom2d.pt (0.0, 0.0))
                                   andalso approxPt (1.0e~12, p3, Geom2d.pt (10.0, 0.0))
             | _ => false);
      (case Geom2d.arcToCenter tooSmall of
         NONE => check ("Lambda > 1 returns SOME", false)
       | SOME c =>
           (check ("Lambda > 1 scales rx to 5.0", approx (1.0e~12, #rx c, 5.0));
            check ("Lambda > 1 scales ry to 2.5", approx (1.0e~12, #ry c, 2.5));
            check ("Lambda > 1 center at midpoint (5, 0)",
                   approx (1.0e~12, #cx c, 5.0) andalso approx (1.0e~12, #cy c, 0.0));
            check ("Lambda > 1 sweep is +pi", approx (1.0e~12, #deltaThetaRad c, Math.pi))));
      (case Geom2d.arcToCenter negRadii of
         NONE => check ("negative radii returns SOME", false)
       | SOME c =>
           check ("negative radii scaled positively",
                  approx (1.0e~12, #rx c, 5.0) andalso approx (1.0e~12, #ry c, 2.5)));
      (case Geom2d.arcToCenter rotTooSmall of
         NONE => check ("rotated Lambda > 1 returns SOME", false)
       | SOME c =>
           check ("rotated Lambda > 1 endpoints exact",
                  approxPt (1.0e~10, evalCenter (c, #theta1Rad c), #from rotTooSmall)
                  andalso approxPt (1.0e~10, evalCenter (c, #theta1Rad c + #deltaThetaRad c), #to rotTooSmall)));
      (case Geom2d.arcToCenter tinyArc of
         NONE => check ("tiny angle arc returns SOME", false)
       | SOME c =>
           check ("tiny angle arc finite and accurate",
                  Real.isFinite (#deltaThetaRad c)
                  andalso approx (1.0e~9, #deltaThetaRad c, 1.0e~7)))
    end

  fun maisonobeAccuracy () =
    let
      val arcs = [
        ("quarter-circle", {
          from = Geom2d.pt (10.0, 0.0), rx = 10.0, ry = 10.0, xAxisRotationDeg = 0.0,
          largeArc = false, sweep = true, to = Geom2d.pt (0.0, 10.0)
        }, 2),
        ("semicircle-ccw", {
          from = Geom2d.pt (10.0, 0.0), rx = 10.0, ry = 10.0, xAxisRotationDeg = 0.0,
          largeArc = false, sweep = false, to = Geom2d.pt (~10.0, 0.0)
        }, 4),
        ("three-quarter-rotated-ellipse", {
          from = Geom2d.pt (8.0, 2.0), rx = 16.0, ry = 8.0, xAxisRotationDeg = 35.0,
          largeArc = true, sweep = true, to = Geom2d.pt (~3.0, 5.0)
        }, 5),
        ("near-full-ellipse", {
          from = Geom2d.pt (20.0, 0.0), rx = 20.0, ry = 7.0, xAxisRotationDeg = ~20.0,
          largeArc = true, sweep = true, to = Geom2d.pt (19.99, ~0.5)
        }, 8)
      ]
      fun checkArc (name, arc : Geom2d.arc_endpoint, minSegs) =
        case Geom2d.arcToCenter arc of
          NONE => check (name ^ " valid center", false)
        | SOME c =>
            let
              val cubics = Geom2d.arcToCubics arc
              val rMax = Real.max (#rx c, #ry c)
              fun checkCont [] = true
                | checkCont [_] = true
                | checkCont ((_, _, _, p3) :: (rest as (q0, _, _, _) :: _)) =
                    approxPt (1.0e~12, p3, q0) andalso checkCont rest
              val maxErr =
                List.foldl (fn ((p0, p1, p2, p3), m) =>
                  let
                    val seg = Geom2d.SegCubic (p0, p1, p2, p3)
                  in
                    List.foldl (fn (i, m') =>
                      let val p = Geom2d.evalSegment (seg, Real.fromInt i / 40.0)
                      in Real.max (m', ellipseRadialError (c, p)) end)
                      m (List.tabulate (41, fn i => i))
                  end) 0.0 cubics
              val (firstP0, _, _, _) = List.hd cubics
              val (_, _, _, lastP3) = List.last cubics
            in
              check (name ^ " segment count >= expected", List.length cubics >= minSegs);
              check (name ^ " starts at from", approxPt (1.0e~12, firstP0, #from arc));
              check (name ^ " ends at to", approxPt (1.0e~12, lastP3, #to arc));
              check (name ^ " C0 continuity", checkCont cubics);
              check (name ^ " radial error < 1e-5 * r", maxErr < 1.0e~5 * rMax)
            end
    in
      List.app checkArc arcs
    end

  (* Ramanujan second approximation to full ellipse perimeter:
     pi * (a + b) * (1 + 3*h / (10 + sqrt(4 - 3*h))) where h = ((a-b)/(a+b))^2. *)
  fun ramanujanPerimeter (a, b) =
    let
      val h = ((a - b) / (a + b)) * ((a - b) / (a + b))
    in
      Math.pi * (a + b) * (1.0 + (3.0 * h) / (10.0 + Math.sqrt (4.0 - 3.0 * h)))
    end

  fun arcLengthQuadrature () =
    let
      val quarterCircle = Geom2d.SegArc {
        from = Geom2d.pt (5.0, 0.0), rx = 5.0, ry = 5.0, xAxisRotationDeg = 0.0,
        largeArc = false, sweep = true, to = Geom2d.pt (0.0, 5.0)
      }
      val threeQuarterCircle = Geom2d.SegArc {
        from = Geom2d.pt (5.0, 0.0), rx = 5.0, ry = 5.0, xAxisRotationDeg = 0.0,
        largeArc = true, sweep = false, to = Geom2d.pt (0.0, 5.0)
      }
      (* Full ellipse perimeter via two half-ellipses compared against Ramanujan *)
      fun checkEllipse (name, a, b, rotDeg, relTol) =
        let
          val phi = rotDeg * Math.pi / 180.0
          val cphi = Math.cos phi
          val sphi = Math.sin phi
          val p0 = Geom2d.pt (a * cphi, a * sphi)
          val p1 = Geom2d.pt (~(a * cphi), ~(a * sphi))
          val top = Geom2d.SegArc {
            from = p0, rx = a, ry = b, xAxisRotationDeg = rotDeg,
            largeArc = false, sweep = true, to = p1
          }
          val bot = Geom2d.SegArc {
            from = p1, rx = a, ry = b, xAxisRotationDeg = rotDeg,
            largeArc = false, sweep = true, to = p0
          }
          val got = Geom2d.segmentLength top + Geom2d.segmentLength bot
          val expected = ramanujanPerimeter (a, b)
        in
          check (name ^ " vs Ramanujan", Real.abs (got - expected) / expected < relTol)
        end
    in
      check ("quarter circle length", approx (1.0e~12, Geom2d.segmentLength quarterCircle, 2.5 * Math.pi));
      check ("three-quarter circle length", approx (1.0e~12, Geom2d.segmentLength threeQuarterCircle, 7.5 * Math.pi));
      checkEllipse ("ellipse 2:1", 10.0, 5.0, 0.0, 1.0e~6);
      checkEllipse ("ellipse 5:1 rotated 37 deg", 25.0, 5.0, 37.0, 1.0e~5);
      checkEllipse ("ellipse 10:1 eccentric", 100.0, 10.0, ~25.0, 1.0e~4)
    end

  fun extremeScaleAndDegenerateRegressions () =
    let
      val nan = 0.0 / 0.0
      val hugeArc : Geom2d.arc_endpoint = {
        from = Geom2d.pt (1.0e160, 0.0), rx = 1.0e160, ry = 1.0e160,
        xAxisRotationDeg = 0.0, largeArc = false, sweep = true,
        to = Geom2d.pt (0.0, 1.0e160)
      }
      val tinyArc : Geom2d.arc_endpoint = {
        from = Geom2d.pt (1.0e~160, 0.0), rx = 1.0e~160, ry = 1.0e~160,
        xAxisRotationDeg = 0.0, largeArc = false, sweep = true,
        to = Geom2d.pt (0.0, 1.0e~160)
      }
      val tinyChordLarge : Geom2d.arc_endpoint = {
        from = Geom2d.pt (0.0, 0.0), rx = 1.0, ry = 1.0,
        xAxisRotationDeg = 0.0, largeArc = true, sweep = true,
        to = Geom2d.pt (1.0e~300, 0.0)
      }
      val nanArc : Geom2d.arc_endpoint = {
        from = Geom2d.pt (nan, 0.0), rx = 5.0, ry = 5.0,
        xAxisRotationDeg = 0.0, largeArc = false, sweep = true,
        to = Geom2d.pt (1.0, 0.0)
      }
    in
      (case Geom2d.arcToCenter hugeArc of
         NONE => check ("1e160 arc returns SOME", false)
       | SOME c =>
           check ("1e160 arc no overflow & exact pi/2 sweep",
                  approx (1.0e148, #cx c, 0.0) andalso approx (1.0e148, #cy c, 0.0)
                  andalso approx (1.0e148, #rx c, 1.0e160)
                  andalso approx (1.0e~12, #deltaThetaRad c, 0.5 * Math.pi)));
      (case Geom2d.arcToCenter tinyArc of
         NONE => check ("1e-160 arc returns SOME", false)
       | SOME c =>
           check ("1e-160 arc no underflow & exact pi/2 sweep",
                  approx (1.0e~172, #cx c, 0.0) andalso approx (1.0e~172, #cy c, 0.0)
                  andalso approx (1.0e~172, #rx c, 1.0e~160)
                  andalso approx (1.0e~12, #deltaThetaRad c, 0.5 * Math.pi)));
      (case Geom2d.arcToCenter tinyChordLarge of
         NONE => check ("1e-300 chord largeArc returns SOME", false)
       | SOME c =>
           check ("1e-300 chord largeArc finite near-full circle",
                  Real.isFinite (#cx c) andalso Real.isFinite (#cy c)
                  andalso approx (1.0e~12, #deltaThetaRad c, 2.0 * Math.pi)));
      check ("NaN arcToCenter returns NONE", not (isSome (Geom2d.arcToCenter nanArc)));
      check ("NaN arcToCubics returns []", List.null (Geom2d.arcToCubics nanArc))
    end

  val tests =
    Test.describe "geom2d/arc"
      [Test.it "all-4-flag-combinations" allFourFlagCombos,
       Test.it "degenerate-and-lambda-scaling" degenerateAndLambdaScaling,
       Test.it "maisonobe-arc-to-cubics" maisonobeAccuracy,
       Test.it "arc-length-circles-and-ellipses" arcLengthQuadrature,
       Test.it "extreme-scale-and-degenerate-regressions" extremeScaleAndDegenerateRegressions]
end

structure Geom2dArcTestsMain = Main (struct val name = "geom2d/arc" val tests = Geom2dArcTests.tests end)
val () = Geom2dArcTestsMain.main ()
