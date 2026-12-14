(* libraries: test/unit test/property random *)
(* QuickCheck property tests for lib/geom2d (docs/plans/lib/svg.md, M3):
   1,200+ randomized cases across 6 geometric laws:
   1. Invertible matrix round-trip M * M^-1 = I and M^-1 * M = I.
   2. Matrix decompose reconstructs M within 1e-9 (both det > 0 and det < 0).
   3. Maisonobe arcToCubics points lie on the true ellipse within < 3e-4 * r.
   4. Analytical segmentBounds matches dense 2,000-sample evalSegment sweep
      within 1e-5 and never underestimates any sampled point.
   5. De Casteljau / angular splitSegment preserves trace and total arc length.
   6. Affine transformSegment matches applyPoint pointwise on all segment kinds. *)
structure Geom2dPropsTests =
struct
  val check = Expect.that

  fun fmtR x = Real.fmt (StringCvt.GEN (SOME 6)) x
  fun showPt ({x, y} : Geom2d.point) = "(" ^ fmtR x ^ "," ^ fmtR y ^ ")"
  fun showMat ({a, b, c, d, e, f} : Geom2d.matrix) =
    "mat(" ^ fmtR a ^ "," ^ fmtR b ^ "," ^ fmtR c ^ "," ^ fmtR d ^ "," ^ fmtR e ^ "," ^ fmtR f ^ ")"
  fun showArc (a : Geom2d.arc_endpoint) =
    "arc(" ^ showPt (#from a) ^ "->" ^ showPt (#to a)
    ^ " r=" ^ fmtR (#rx a) ^ "," ^ fmtR (#ry a)
    ^ " rot=" ^ fmtR (#xAxisRotationDeg a)
    ^ " la=" ^ Bool.toString (#largeArc a) ^ " sw=" ^ Bool.toString (#sweep a) ^ ")"
  fun showSeg (Geom2d.SegLine (p0, p1)) = "Line(" ^ showPt p0 ^ "," ^ showPt p1 ^ ")"
    | showSeg (Geom2d.SegQuad (p0, p1, p2)) = "Quad(" ^ showPt p0 ^ "," ^ showPt p1 ^ "," ^ showPt p2 ^ ")"
    | showSeg (Geom2d.SegCubic (p0, p1, p2, p3)) =
        "Cubic(" ^ showPt p0 ^ "," ^ showPt p1 ^ "," ^ showPt p2 ^ "," ^ showPt p3 ^ ")"
    | showSeg (Geom2d.SegArc a) = showArc a

  (* Bounded real in [lo, hi] generated from integer grid for clean shrinking. *)
  fun genReal (lo, hi) : real Gen.gen =
    Gen.map (fn k => lo + (hi - lo) * (Real.fromInt k / 10000.0)) (Gen.intRange (0, 10000))

  fun genNonZeroScale () : real Gen.gen =
    Gen.map2 (fn (neg, mag) => if neg then ~mag else mag)
      (Gen.bool, genReal (0.25, 4.0))

  fun genPoint (lo, hi) : Geom2d.point Gen.gen =
    Gen.map2 (fn (x, y) => Geom2d.pt (x, y)) (genReal (lo, hi), genReal (lo, hi))

  (* Guaranteed well-conditioned invertible affine matrix (including reflections & skews). *)
  val genInvertibleMatrix : Geom2d.matrix Gen.gen =
    Gen.bind (genReal (~20.0, 20.0)) (fn tx =>
    Gen.bind (genReal (~20.0, 20.0)) (fn ty =>
    Gen.bind (genReal (~180.0, 180.0)) (fn deg =>
    Gen.bind (genReal (~55.0, 55.0)) (fn skew =>
    Gen.bind (genNonZeroScale ()) (fn sx =>
    Gen.map (fn sy =>
      Geom2d.mul (Geom2d.translate (tx, ty),
        Geom2d.mul (Geom2d.rotateDeg deg,
          Geom2d.mul (Geom2d.skewXDeg skew, Geom2d.scale (sx, sy)))))
      (genNonZeroScale ()))))))

  (* Well-formed non-degenerate elliptical arc (including Lambda > 1 cases). *)
  val genArc : Geom2d.arc_endpoint Gen.gen =
    Gen.bind (genPoint (~3.0, 3.0)) (fn p0 =>
    Gen.bind (genReal (0.2, 3.0)) (fn dx =>
    Gen.bind (genReal (~3.0, 3.0)) (fn dy =>
    Gen.bind (genReal (0.3, 3.5)) (fn rx =>
    Gen.bind (genReal (0.3, 3.5)) (fn ry =>
    Gen.bind (genReal (~180.0, 180.0)) (fn rot =>
    Gen.map2 (fn (la, sw) => {
      from = p0,
      rx = rx,
      ry = ry,
      xAxisRotationDeg = rot,
      largeArc = la,
      sweep = sw,
      to = Geom2d.pt (#x p0 + dx, #y p0 + dy)
    }) (Gen.bool, Gen.bool)))))))

  (* Bounded segment for tight analytical-vs-sampled bounds & split/transform laws. *)
  val genSegment : Geom2d.segment Gen.gen =
    Gen.oneOf [
      Gen.map2 (fn (p0, p1) => Geom2d.SegLine (p0, p1))
        (genPoint (~4.0, 4.0), genPoint (~4.0, 4.0)),
      Gen.map (fn (p0, p1, p2) => Geom2d.SegQuad (p0, p1, p2))
        (Gen.triple (genPoint (~4.0, 4.0), genPoint (~4.0, 4.0), genPoint (~4.0, 4.0))),
      Gen.bind (genPoint (~4.0, 4.0)) (fn p0 =>
      Gen.bind (genPoint (~4.0, 4.0)) (fn p1 =>
      Gen.map2 (fn (p2, p3) => Geom2d.SegCubic (p0, p1, p2, p3))
        (genPoint (~4.0, 4.0), genPoint (~4.0, 4.0)))),
      Gen.map Geom2d.SegArc genArc
    ]

  fun runProp (name, seedW, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME seedW, tests = testsN, maxSize = 20,
        maxDiscards = 200, maxShrinks = 200, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun approxMat (eps, m1 : Geom2d.matrix, m2 : Geom2d.matrix) =
    Real.abs (#a m1 - #a m2) <= eps andalso Real.abs (#b m1 - #b m2) <= eps
    andalso Real.abs (#c m1 - #c m2) <= eps andalso Real.abs (#d m1 - #d m2) <= eps
    andalso Real.abs (#e m1 - #e m2) <= eps andalso Real.abs (#f m1 - #f m2) <= eps

  fun approxPt (eps, p1 : Geom2d.point, p2 : Geom2d.point) =
    Real.abs (#x p1 - #x p2) <= eps andalso Real.abs (#y p1 - #y p2) <= eps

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

  (* Law 1: M * inv(M) = I, inv(M) * M = I, and inv(M)(M(p)) = p *)
  fun lawMatrixInverse () =
    let
      val g = Gen.pair (genInvertibleMatrix, genPoint (~50.0, 50.0))
      fun show (m, p) = showMat m ^ " p=" ^ showPt p
    in
      runProp ("matrix-inverse-roundtrip", 0w101, 200,
        Prop.forAllGen (g, show) (fn (m, p) =>
          case Geom2d.inverse m of
            NONE => Prop.holds false
          | SOME mInv =>
              let
                val p' = Geom2d.applyPoint (mInv, Geom2d.applyPoint (m, p))
              in
                Prop.holds (approxMat (1.0e~9, Geom2d.mul (m, mInv), Geom2d.identity)
                            andalso approxMat (1.0e~9, Geom2d.mul (mInv, m), Geom2d.identity)
                            andalso approxPt (1.0e~9, p', p))
              end))
    end

  (* Law 2: decompose reconstructs M within 1e-9 (including det < 0 reflections & skews) *)
  fun lawMatrixDecompose () =
    runProp ("matrix-decompose-reconstruct", 0w202, 200,
      Prop.forAllGen (genInvertibleMatrix, showMat) (fn m =>
        case Geom2d.decompose m of
          NONE => Prop.holds false
        | SOME d =>
            let
              val skewDeg = #skewXRad d * (180.0 / Math.pi)
              val rebuilt =
                Geom2d.mul (Geom2d.translate (#tx d, #ty d),
                  Geom2d.mul (Geom2d.rotateRad (#angleRad d),
                    Geom2d.mul (Geom2d.skewXDeg skewDeg,
                                Geom2d.scale (#scaleX d, #scaleY d))))
            in
              Prop.holds (approxMat (1.0e~9, rebuilt, m))
            end))

  (* Law 3: Every point on arcToCubics lies on the true ellipse within < 3e-4 * r *)
  fun lawArcToCubics () =
    runProp ("arc-to-cubics-ellipse-error", 0w303, 200,
      Prop.forAllGen (genArc, showArc) (fn arc =>
        case Geom2d.arcToCenter arc of
          NONE => Prop.holds true
        | SOME c =>
            let
              val cubics = Geom2d.arcToCubics arc
              val rMax = Real.max (#rx c, #ry c)
              val (firstP0, _, _, _) = List.hd cubics
              val (_, _, _, lastP3) = List.last cubics
              fun checkCubic (p0, p1, p2, p3) =
                let val seg = Geom2d.SegCubic (p0, p1, p2, p3)
                in
                  List.all (fn i =>
                    let val p = Geom2d.evalSegment (seg, Real.fromInt i / 16.0)
                    in ellipseRadialError (c, p) < 3.0e~4 * rMax end)
                    (List.tabulate (17, fn i => i))
                end
            in
              Prop.holds (approxPt (1.0e~10, firstP0, #from arc)
                          andalso approxPt (1.0e~10, lastP3, #to arc)
                          andalso List.all checkCubic cubics)
            end))

  (* Law 4: Analytical segmentBounds agrees with dense 2,000-sample sweep within
     1e-5 and never underestimates any sampled point. *)
  fun lawSegmentBounds () =
    runProp ("segment-bounds-vs-2000-samples", 0w404, 200,
      Prop.forAllGen (genSegment, showSeg) (fn seg =>
        let
          val exact = Geom2d.segmentBounds seg
          val n = 2000
          val p0 = Geom2d.evalSegment (seg, 0.0)
          fun sweep (i, minX, minY, maxX, maxY) =
            if i > n then (minX, minY, maxX, maxY)
            else
              let val p = Geom2d.evalSegment (seg, Real.fromInt i / Real.fromInt n)
              in
                sweep (i + 1,
                       Real.min (minX, #x p), Real.min (minY, #y p),
                       Real.max (maxX, #x p), Real.max (maxY, #y p))
              end
          val (sMinX, sMinY, sMaxX, sMaxY) = sweep (1, #x p0, #y p0, #x p0, #y p0)
          val neverUnder =
            #minX exact <= sMinX + 1.0e~11
            andalso #minY exact <= sMinY + 1.0e~11
            andalso #maxX exact >= sMaxX - 1.0e~11
            andalso #maxY exact >= sMaxY - 1.0e~11
          val tight =
            Real.abs (#minX exact - sMinX) <= 1.0e~5
            andalso Real.abs (#minY exact - sMinY) <= 1.0e~5
            andalso Real.abs (#maxX exact - sMaxX) <= 1.0e~5
            andalso Real.abs (#maxY exact - sMaxY) <= 1.0e~5
        in
          Prop.holds (neverUnder andalso tight)
        end))

  (* Law 5: splitSegment preserves trace and total arc length: len(s1) + len(s2) = len(s) *)
  fun lawSplitArcLength () =
    let
      val g = Gen.pair (genSegment, genReal (0.05, 0.95))
      fun show (seg, t) = showSeg seg ^ " t=" ^ fmtR t
    in
      runProp ("split-segment-trace-and-length", 0w505, 200,
        Prop.forAllGen (g, show) (fn (seg, t) =>
          let
            val (s1, s2) = Geom2d.splitSegment (seg, t)
            val lFull = Geom2d.segmentLength seg
            val lSum = Geom2d.segmentLength s1 + Geom2d.segmentLength s2
            val pMid = Geom2d.evalSegment (seg, t)
            val traceOk =
              approxPt (1.0e~8, Geom2d.evalSegment (s1, 0.5), Geom2d.evalSegment (seg, 0.5 * t))
              andalso approxPt (1.0e~8, Geom2d.evalSegment (s2, 0.5), Geom2d.evalSegment (seg, t + 0.5 * (1.0 - t)))
              andalso approxPt (1.0e~8, Geom2d.evalSegment (s1, 1.0), pMid)
              andalso approxPt (1.0e~8, Geom2d.evalSegment (s2, 0.0), pMid)
            val lenOk = Real.abs (lSum - lFull) <= 1.0e~6 * Real.max (1.0, lFull)
          in
            Prop.holds (traceOk andalso lenOk)
          end))
    end

  (* Law 6: transformSegment agrees pointwise with applyPoint across all segment kinds *)
  fun lawTransformSegment () =
    let
      val g = Gen.pair (genInvertibleMatrix, genSegment)
      fun show (m, seg) = showMat m ^ " " ^ showSeg seg
    in
      runProp ("transform-segment-pointwise", 0w606, 200,
        Prop.forAllGen (g, show) (fn (m, seg) =>
          let
            val seg' = Geom2d.transformSegment (m, seg)
            val scaleEst = Real.max (1.0, Real.abs (#a m) + Real.abs (#b m) + Real.abs (#c m) + Real.abs (#d m))
            val eps = 1.0e~7 * scaleEst
            val ok = List.all (fn i =>
              let
                val t = Real.fromInt i / 12.0
                val p1 = Geom2d.evalSegment (seg', t)
                val p2 = Geom2d.applyPoint (m, Geom2d.evalSegment (seg, t))
              in
                approxPt (eps, p1, p2)
              end) (List.tabulate (13, fn i => i))
          in
            Prop.holds ok
          end))
    end

  val tests =
    Test.describe "geom2d/props"
      [Test.it "matrix-inverse-roundtrip" lawMatrixInverse,
       Test.it "matrix-decompose-reconstruct" lawMatrixDecompose,
       Test.it "arc-to-cubics-ellipse-error" lawArcToCubics,
       Test.it "segment-bounds-vs-2000-samples" lawSegmentBounds,
       Test.it "split-segment-trace-and-length" lawSplitArcLength,
       Test.it "transform-segment-pointwise" lawTransformSegment]
end

structure Geom2dPropsTestsMain = Main (struct val name = "geom2d/props" val tests = Geom2dPropsTests.tests end)
val () = Geom2dPropsTestsMain.main ()
