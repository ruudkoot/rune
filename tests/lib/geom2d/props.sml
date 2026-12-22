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

  (* Law 7: segmentIntersections (Bentley-Ottmann sweep) matches O(n^2) brute-force oracle 100%,
     including vertical/horizontal, collinear overlaps, and shared vertices on an integer grid. *)
  fun lawSegmentIntersectionsVsOracle () =
    let
      val genGridPt =
        Gen.map2 (fn (ix, iy) => Geom2d.pt (Real.fromInt ix, Real.fromInt iy))
          (Gen.intRange (~4, 4), Gen.intRange (~4, 4))
      val genSegVec =
        Gen.map Vector.fromList (Gen.listOf (Gen.intRange (0, 12)) (Gen.pair (genGridPt, genGridPt)))
      fun showPair (a, b) =
        "nA=" ^ Int.toString (Vector.length a) ^ " nB=" ^ Int.toString (Vector.length b)

      fun bruteOracle (segsA : Geom2dMesh.segment vector, segsB : Geom2dMesh.segment vector) =
        let
          fun sameP (a : Geom2d.point, b : Geom2d.point) = Real.== (#x a, #x b) andalso Real.== (#y a, #y b)
          fun onSeg (p, a, b) =
            if sameP (p, a) orelse sameP (p, b) then true
            else #x p >= Real.min (#x a, #x b) andalso #x p <= Real.max (#x a, #x b)
                 andalso #y p >= Real.min (#y a, #y b) andalso #y p <= Real.max (#y a, #y b)
                 andalso Real.== (Geom2dMesh.orient2d (a, b, p), 0.0)
          fun lexCmp (a : Geom2d.point, b : Geom2d.point) =
            case Real.compare (#x a, #x b) of EQUAL => Real.compare (#y a, #y b) | o1 => o1
          fun pair (ia, (a0, a1), ib, (b0, b1)) =
            if Real.max (#x a0, #x a1) < Real.min (#x b0, #x b1)
               orelse Real.max (#x b0, #x b1) < Real.min (#x a0, #x a1)
               orelse Real.max (#y a0, #y a1) < Real.min (#y b0, #y b1)
               orelse Real.max (#y b0, #y b1) < Real.min (#y a0, #y a1) then []
            else if sameP (a0, a1) andalso sameP (b0, b1) then
              if sameP (a0, b0) then [{point = a0, segA = ia, segB = ib, proper = false}] else []
            else if sameP (a0, a1) then
              if onSeg (a0, b0, b1) then [{point = a0, segA = ia, segB = ib, proper = false}] else []
            else if sameP (b0, b1) then
              if onSeg (b0, a0, a1) then [{point = b0, segA = ia, segB = ib, proper = false}] else []
            else
              let
                val o1 = Geom2dMesh.orient2d (a0, a1, b0)
                val o2 = Geom2dMesh.orient2d (a0, a1, b1)
                val o3 = Geom2dMesh.orient2d (b0, b1, a0)
                val o4 = Geom2dMesh.orient2d (b0, b1, a1)
              in
                if ((o1 > 0.0 andalso o2 < 0.0) orelse (o1 < 0.0 andalso o2 > 0.0))
                   andalso ((o3 > 0.0 andalso o4 < 0.0) orelse (o3 < 0.0 andalso o4 > 0.0)) then
                  let
                    val dxA = #x a1 - #x a0
                    val dyA = #y a1 - #y a0
                    val dxB = #x b1 - #x b0
                    val dyB = #y b1 - #y b0
                    val t = ((#x b0 - #x a0) * dyB - (#y b0 - #y a0) * dxB) / (dxA * dyB - dyA * dxB)
                    val px = Real.max (Real.max (Real.min (#x a0, #x a1), Real.min (#x b0, #x b1)),
                               Real.min (Real.min (Real.max (#x a0, #x a1), Real.max (#x b0, #x b1)), #x a0 + t * dxA))
                    val py = Real.max (Real.max (Real.min (#y a0, #y a1), Real.min (#y b0, #y b1)),
                               Real.min (Real.min (Real.max (#y a0, #y a1), Real.max (#y b0, #y b1)), #y a0 + t * dyA))
                  in
                    [{point = Geom2d.pt (px, py), segA = ia, segB = ib, proper = true}]
                  end
                else if Real.== (o1, 0.0) andalso Real.== (o2, 0.0)
                        andalso Real.== (o3, 0.0) andalso Real.== (o4, 0.0) then
                  let
                    val (al, ar) = if lexCmp (a0, a1) <> GREATER then (a0, a1) else (a1, a0)
                    val (bl, br) = if lexCmp (b0, b1) <> GREATER then (b0, b1) else (b1, b0)
                    val lo = if lexCmp (al, bl) = GREATER then al else bl
                    val hi = if lexCmp (ar, br) = LESS then ar else br
                  in
                    case lexCmp (lo, hi) of
                      GREATER => []
                    | EQUAL => [{point = lo, segA = ia, segB = ib, proper = false}]
                    | LESS => [
                        {point = lo, segA = ia, segB = ib, proper = false},
                        {point = hi, segA = ia, segB = ib, proper = false}
                      ]
                  end
                else
                  let
                    fun addT (cond, p, acc) =
                      if cond andalso not (List.exists (fn q => sameP (p, q)) acc) then p :: acc else acc
                    val pts =
                      addT (Real.== (o4, 0.0) andalso onSeg (a1, b0, b1), a1,
                        addT (Real.== (o3, 0.0) andalso onSeg (a0, b0, b1), a0,
                          addT (Real.== (o2, 0.0) andalso onSeg (b1, a0, a1), b1,
                            addT (Real.== (o1, 0.0) andalso onSeg (b0, a0, a1), b0, []))))
                  in
                    List.map (fn p => {point = p, segA = ia, segB = ib, proper = false}) pts
                  end
              end
          val acc = ref ([] : Geom2dMesh.seg_intersection list)
          val () = Vector.appi (fn (ia, sa) =>
            Vector.appi (fn (ib, sb) =>
              acc := pair (ia, sa, ib, sb) @ !acc) segsB) segsA
          fun cmp (x : Geom2dMesh.seg_intersection, y : Geom2dMesh.seg_intersection) =
            case Int.compare (#segA x, #segA y) of
              EQUAL => (case Int.compare (#segB x, #segB y) of
                          EQUAL => lexCmp (#point x, #point y)
                        | o2 => o2)
            | o1 => o1
          fun sort [] = []
            | sort [x] = [x]
            | sort xs =
                let
                  val n = List.length xs
                  val l = sort (List.take (xs, n div 2))
                  val r = sort (List.drop (xs, n div 2))
                  fun m ([], b) = b | m (a, []) = a
                    | m (a :: as', b :: bs) = if cmp (a, b) = GREATER then b :: m (a :: as', bs) else a :: m (as', b :: bs)
                in
                  m (l, r)
                end
        in
          sort (!acc)
        end
    in
      runProp ("segment-intersections-vs-brute-oracle", 0w707, 250,
        Prop.forAllGen (Gen.pair (genSegVec, genSegVec), showPair) (fn (a, b) =>
          let
            val got = Geom2dMesh.segmentIntersections (a, b)
            val exp = bruteOracle (a, b)
            val ok =
              List.length got = List.length exp
              andalso ListPair.all (fn (x, y) =>
                #segA x = #segA y andalso #segB x = #segB y andalso #proper x = #proper y
                andalso approxPt (1.0e~12, #point x, #point y)) (got, exp)
          in
            Prop.holds ok
          end))
    end

  (* Law 8: Planar polygon booleans satisfy area identities, commutativity, and valid winding. *)
  fun lawPolygonBooleanAlgebra () =
    let
      val genBoxPoly : Geom2dMesh.polygon_with_holes Gen.gen =
        Gen.bind (Gen.intRange (~4, 2)) (fn x =>
        Gen.bind (Gen.intRange (~4, 2)) (fn y =>
        Gen.bind (Gen.intRange (1, 5)) (fn w =>
        Gen.bind (Gen.intRange (1, 5)) (fn h =>
        Gen.map (fn cw =>
          let
            val rx = Real.fromInt x
            val ry = Real.fromInt y
            val rw = Real.fromInt w
            val rh = Real.fromInt h
            val ring = [
              Geom2d.pt (rx, ry), Geom2d.pt (rx + rw, ry),
              Geom2d.pt (rx + rw, ry + rh), Geom2d.pt (rx, ry + rh)
            ]
          in
            {exterior = Vector.fromList (if cw then List.rev ring else ring),
             holes = Vector.fromList []}
          end) Gen.bool))))
      val genPolyList = Gen.listOf (Gen.intRange (1, 3)) genBoxPoly
      fun ringSignedArea (pts : Geom2d.point vector) =
        let val n = Vector.length pts
        in
          if n < 3 then 0.0
          else
            let
              fun loop (i, acc) =
                if i >= n then 0.5 * acc
                else
                  let val a = Vector.sub (pts, i) val b = Vector.sub (pts, (i + 1) mod n)
                  in loop (i + 1, acc + (#x a * #y b - #x b * #y a)) end
            in loop (0, 0.0) end
        end
      fun areaOf ps =
        List.foldl (fn ({exterior, holes}, acc) =>
          acc + Real.abs (ringSignedArea exterior)
          - Vector.foldl (fn (h, ha) => ha + Real.abs (ringSignedArea h)) 0.0 holes) 0.0 ps
      fun validWinding ps =
        List.all (fn {exterior, holes} =>
          Vector.length exterior >= 3 andalso ringSignedArea exterior > 0.0
          andalso Vector.foldl (fn (h, ok) =>
            ok andalso Vector.length h >= 3 andalso ringSignedArea h < 0.0) true holes) ps
      fun show (a, b) = "|A|=" ^ Int.toString (List.length a) ^ " |B|=" ^ Int.toString (List.length b)
    in
      runProp ("polygon-boolean-area-and-winding-laws", 0w808, 120,
        Prop.forAllGen (Gen.pair (genPolyList, genPolyList), show) (fn (a, b) =>
          let
            val ua = Geom2dMesh.polygonUnion (a, [])
            val ub = Geom2dMesh.polygonUnion (b, [])
            val uab = Geom2dMesh.polygonUnion (a, b)
            val uba = Geom2dMesh.polygonUnion (b, a)
            val iab = Geom2dMesh.polygonIntersect (a, b)
            val iba = Geom2dMesh.polygonIntersect (b, a)
            val dab = Geom2dMesh.polygonDiff (a, b)
            val xab = Geom2dMesh.polygonXor (a, b)
            val aA = areaOf ua
            val aB = areaOf ub
            val aU = areaOf uab
            val aI = areaOf iab
            val aD = areaOf dab
            val aX = areaOf xab
            val eps = 1.0e~8
          in
            Prop.holds (
              validWinding uab andalso validWinding iab andalso validWinding dab andalso validWinding xab
              andalso Real.abs ((aU + aI) - (aA + aB)) <= eps
              andalso Real.abs (aD - (aA - aI)) <= eps
              andalso Real.abs (aX - (aU - aI)) <= eps
              andalso Real.abs (aU - areaOf uba) <= eps
              andalso Real.abs (aI - areaOf iba) <= eps)
          end))
    end

  (* Law 9: minBoundingCircle and minOrientedBox strictly enclose all points and preserve OBB optimality. *)
  fun lawBoundingCircleAndObb () =
    let
      val genCloud = Gen.map Vector.fromList (Gen.listOf (Gen.intRange (1, 18)) (genPoint (~10.0, 10.0)))
      fun show pts = "n=" ^ Int.toString (Vector.length pts)
    in
      runProp ("min-bounding-circle-and-obb", 0w909, 150,
        Prop.forAllGen (genCloud, show) (fn pts =>
          let
            val mbcOk =
              case Geom2dMesh.minBoundingCircle pts of
                NONE => false
              | SOME {center, radius} =>
                  Vector.foldl (fn (p, ok) =>
                    ok andalso Geom2d.dist (p, center) <= radius + 1.0e~12) true pts
            val obbOk =
              case Geom2dMesh.minOrientedBox pts of
                NONE => false
              | SOME {corners, width, height, area, ...} =>
                  let
                    val hull = Geom2dMesh.convexHull pts
                    val cOk = Vector.length corners = 4
                    val aOk = Real.abs (area - width * height) <= 1.0e~9
                    (* Compare against brute force over all convex hull edges *)
                    val m = Vector.length hull
                    val minBruteArea =
                      if m < 3 then 0.0
                      else
                        let
                          fun edgeArea i =
                            let
                              val p0 = Vector.sub (hull, i)
                              val p1 = Vector.sub (hull, (i + 1) mod m)
                              val dx = #x p1 - #x p0
                              val dy = #y p1 - #y p0
                              val len = Math.sqrt (dx * dx + dy * dy)
                              val ux = dx / len
                              val uy = dy / len
                              val vx = ~uy
                              val vy = ux
                              fun ext (j, minU, maxU, minV, maxV) =
                                if j >= m then (maxU - minU) * (maxV - minV)
                                else
                                  let
                                    val p = Vector.sub (hull, j)
                                    val pu = #x p * ux + #y p * uy
                                    val pv = #x p * vx + #y p * vy
                                  in
                                    ext (j + 1, Real.min (minU, pu), Real.max (maxU, pu),
                                                Real.min (minV, pv), Real.max (maxV, pv))
                                  end
                            in
                              ext (0, 1.0e30, ~1.0e30, 1.0e30, ~1.0e30)
                            end
                          fun minLoop (i, best) =
                            if i >= m then best else minLoop (i + 1, Real.min (best, edgeArea i))
                        in
                          minLoop (0, 1.0e30)
                        end
                    val allInsideCorners =
                      if m < 3 then true
                      else
                        Vector.foldl (fn (p, ok) =>
                          ok andalso
                          let
                            fun sideLoop i =
                              if i >= 4 then true
                              else
                                let
                                  val a = Vector.sub (corners, i)
                                  val b = Vector.sub (corners, (i + 1) mod 4)
                                in
                                  Geom2dMesh.orient2d (a, b, p) >= ~1.0e~9 andalso sideLoop (i + 1)
                                end
                          in
                            sideLoop 0
                          end) true pts
                  in
                    cOk andalso aOk andalso allInsideCorners andalso Real.abs (area - minBruteArea) <= 1.0e~8
                  end
          in
            Prop.holds (mbcOk andalso obbOk)
          end))
    end

  val tests =
    Test.describe "geom2d/props"
      [Test.it "matrix-inverse-roundtrip" lawMatrixInverse,
       Test.it "matrix-decompose-reconstruct" lawMatrixDecompose,
       Test.it "arc-to-cubics-ellipse-error" lawArcToCubics,
       Test.it "segment-bounds-vs-2000-samples" lawSegmentBounds,
       Test.it "split-segment-trace-and-length" lawSplitArcLength,
       Test.it "transform-segment-pointwise" lawTransformSegment,
       Test.it "segment-intersections-vs-brute-oracle" lawSegmentIntersectionsVsOracle,
       Test.it "polygon-boolean-area-and-winding-laws" lawPolygonBooleanAlgebra,
       Test.it "min-bounding-circle-and-obb" lawBoundingCircleAndObb]
end

structure Geom2dPropsTestsMain = Main (struct val name = "geom2d/props" val tests = Geom2dPropsTests.tests end)
val () = Geom2dPropsTestsMain.main ()
