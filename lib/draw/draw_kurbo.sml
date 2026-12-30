(* Parallel Bezier curve offsetting (Kurbo / Tiller-Hanson), arclength
   dashing, and exact caps and joins for stroke-to-fill expansion
   (docs/plans/lib/plot.md, M8). *)

structure DrawKurbo =
struct
  structure G = Geom2d

  datatype line_cap = CapButt | CapRound | CapSquare
  datatype line_join = JoinMiter of real | JoinRound | JoinBevel

  type stroke_style = {
    widthPt : real,
    cap : line_cap,
    join : line_join,
    dash : real list,
    dashOffset : real
  }

  val kappa : real = 4.0 / 3.0 * (Math.sqrt 2.0 - 1.0)
  val maxDashPatternLen : int = 4096
  val maxDashSegments : int = 16384
  val maxOffsetDepth : int = 8
  val offsetTol : real = 0.02

  val isFinitePt = G.isFinitePoint
  val isFiniteSeg = G.isFiniteSegment
  val segStart = G.segmentStart
  val segEnd = G.segmentEnd

  fun reverseSeg (seg : G.segment) : G.segment =
    case seg of
      G.SegLine (p0, p1) => G.SegLine (p1, p0)
    | G.SegQuad (p0, p1, p2) => G.SegQuad (p2, p1, p0)
    | G.SegCubic (p0, p1, p2, p3) => G.SegCubic (p3, p2, p1, p0)
    | G.SegArc a =>
        G.SegArc {
          from = #to a,
          rx = #rx a,
          ry = #ry a,
          xAxisRotationDeg = #xAxisRotationDeg a,
          largeArc = #largeArc a,
          sweep = not (#sweep a),
          to = #from a
        }

  fun reverseSegs (segs : G.segment list) : G.segment list =
    List.rev (List.map reverseSeg segs)

  fun unitVec (v as {dx, dy} : G.vec) : G.vec option =
    let
      val n = G.norm v
    in
      if not (Real.isFinite n) orelse n <= 1.0e~12 then NONE
      else
        let
          val ux = dx / n
          val uy = dy / n
        in
          if Real.isFinite ux andalso Real.isFinite uy then SOME {dx = ux, dy = uy}
          else NONE
        end
    end

  fun leftNormal ({dx, dy} : G.vec) : G.vec = {dx = ~dy, dy = dx}
  fun negVec ({dx, dy} : G.vec) : G.vec = {dx = ~dx, dy = ~dy}

  fun shiftPt (p : G.point, d : real, v : G.vec) : G.point =
    {x = #x p + d * #dx v, y = #y p + d * #dy v}

  fun circleContours (center : G.point, r : real) : G.segment list list =
    if not (isFinitePt center) orelse not (Real.isFinite r) orelse r <= 0.0 then []
    else
      let
        val cx = #x center
        val cy = #y center
        val k = kappa * r
        val p0 = G.pt (cx + r, cy)
        val p1 = G.pt (cx, cy + r)
        val p2 = G.pt (cx - r, cy)
        val p3 = G.pt (cx, cy - r)
      in
        [[G.SegCubic (p0, G.pt (cx + r, cy + k), G.pt (cx + k, cy + r), p1),
          G.SegCubic (p1, G.pt (cx - k, cy + r), G.pt (cx - r, cy + k), p2),
          G.SegCubic (p2, G.pt (cx - r, cy - k), G.pt (cx - k, cy - r), p3),
          G.SegCubic (p3, G.pt (cx + k, cy - r), G.pt (cx + r, cy - k), p0)]]
      end

  fun squareContours (center : G.point, half : real) : G.segment list list =
    if not (isFinitePt center) orelse not (Real.isFinite half) orelse half <= 0.0 then []
    else
      let
        val x0 = #x center - half
        val y0 = #y center - half
        val x1 = #x center + half
        val y1 = #y center + half
        val a = G.pt (x0, y0)
        val b = G.pt (x1, y0)
        val c = G.pt (x1, y1)
        val d = G.pt (x0, y1)
      in
        [[G.SegLine (a, b), G.SegLine (b, c), G.SegLine (c, d), G.SegLine (d, a)]]
      end

  (* ---- Arclength Dashing ---- *)

  fun sanitizeDash (pattern : real list, offset : real)
      : (real vector * real * real) option =
    if List.null pattern orelse List.length pattern > maxDashPatternLen
       orelse not (Real.isFinite offset)
    then NONE
    else
      let
        fun check ([], sum) = SOME sum
          | check (x :: xs, sum) =
              if not (Real.isFinite x) orelse x < 0.0 then NONE
              else check (xs, sum + x)
      in
        case check (pattern, 0.0) of
          NONE => NONE
        | SOME sum =>
            if not (Real.isFinite sum) orelse sum <= 1.0e~4 then NONE
            else
              let
                val isOdd = List.length pattern mod 2 = 1
                val pat = if isOdd then pattern @ pattern else pattern
                val vec = Vector.fromList pat
                val cycle = if isOdd then 2.0 * sum else sum
              in
                if not (Real.isFinite cycle) orelse cycle <= 1.0e~4 then NONE
                else
                  let
                    val r = Real.rem (offset, cycle)
                    val normOff0 = if r < 0.0 then r + cycle else r
                    val normOff =
                      if not (Real.isFinite normOff0) orelse normOff0 >= cycle orelse normOff0 <= 0.0 then
                        0.0
                      else normOff0
                  in
                    SOME (vec, cycle, normOff)
                  end
              end
      end

  (* Find parameter t in [0, 1] such that arc length of left half equals target. *)
  fun findSplitT (seg : G.segment, segLen : real, target : real) : real =
    if target <= 0.0 then 0.0
    else if target >= segLen then 1.0
    else
      case seg of
        G.SegLine _ => target / segLen
      | _ =>
          let
            fun bisect (lo, hi, iter) =
              if iter >= 24 orelse hi - lo <= 1.0e~9 then 0.5 * (lo + hi)
              else
                let
                  val mid = 0.5 * (lo + hi)
                  val (left, _) = G.splitSegment (seg, mid)
                  val lLen = G.segmentLength left
                in
                  if Real.abs (lLen - target) <= 1.0e~5 then mid
                  else if lLen < target then bisect (mid, hi, iter + 1)
                  else bisect (lo, mid, iter + 1)
                end
          in
            bisect (0.0, 1.0, 0)
          end

  fun dashContours (pattern : real list, offset : real)
                   (contours : G.segment list list) : G.segment list list =
    case sanitizeDash (pattern, offset) of
      NONE => contours
    | SOME (patVec, cycleLen, normOff) =>
        let
          val nPat = Vector.length patVec
          val emitted = ref 0

          fun initDashState (off : real) : int * bool * real =
            let
              fun advance (idx, rem, steps) =
                if steps >= nPat then
                  (0, true, Vector.sub (patVec, 0))
                else
                  let
                    val d = Vector.sub (patVec, idx)
                  in
                    if rem < d orelse Real.== (rem, 0.0) then
                      (idx, idx mod 2 = 0, Real.max (0.0, d - rem))
                    else
                      advance ((idx + 1) mod nPat, rem - d, steps + 1)
                  end
            in
              advance (0, off, 0)
            end

          fun dashOneContour (segs : G.segment list) : G.segment list list =
            let
              val validSegs = List.filter isFiniteSeg segs
            in
              if List.null validSegs then []
              else
                let
                  val totalLen =
                    List.foldl (fn (s, acc) => acc + G.segmentLength s) 0.0 validSegs
                in
                  if not (Real.isFinite totalLen) then
                    [validSegs]
                  else if totalLen <= 1.0e~12 then
                    (* Zero-length contour: emit if starting on dash *)
                    let val (_, drawing, _) = initDashState normOff
                    in if drawing then [validSegs] else [] end
                  else if totalLen / cycleLen > Real.fromInt maxDashSegments then
                    (* Guard against tiny-period / huge-length dash DoS *)
                    [validSegs]
                  else
                    let
                      val (idx0, draw0, rem0) = initDashState normOff

                      fun flushCur (curRev, out) =
                        case curRev of
                          [] => out
                        | _ => List.rev curRev :: out

                      fun stepSeg (seg, segLen, idx, drawing, rem, curRev, out) =
                        if !emitted >= maxDashSegments then
                          (idx, drawing, rem, curRev, out)
                        else if not (Real.isFinite segLen) orelse segLen <= 1.0e~10 then
                          (idx, drawing, rem, curRev, out)
                        else if rem <= 1.0e~10 then
                          let
                            (* Zero-length dash emits a dot segment at start point *)
                            val out1 =
                              if drawing then
                                let
                                  val p = segStart seg
                                  val () = emitted := !emitted + 1
                                in
                                  flushCur (G.SegLine (p, p) :: curRev, out)
                                end
                              else flushCur (curRev, out)
                            val nextIdx = (idx + 1) mod nPat
                            val nextDraw = nextIdx mod 2 = 0
                            val nextRem = Vector.sub (patVec, nextIdx)
                          in
                            stepSeg (seg, segLen, nextIdx, nextDraw, nextRem, [], out1)
                          end
                        else if segLen <= rem + 1.0e~9 then
                          let
                            val rem' = Real.max (0.0, rem - segLen)
                            val curRev' =
                              if drawing then
                                (emitted := !emitted + 1; seg :: curRev)
                              else curRev
                          in
                            if rem' <= 1.0e~10 then
                              let
                                val out1 = flushCur (curRev', out)
                                val nextIdx = (idx + 1) mod nPat
                                val nextDraw = nextIdx mod 2 = 0
                                val nextRem = Vector.sub (patVec, nextIdx)
                              in
                                (nextIdx, nextDraw, nextRem, [], out1)
                              end
                            else (idx, drawing, rem', curRev', out)
                          end
                        else
                          let
                            val t = findSplitT (seg, segLen, rem)
                          in
                            if not (Real.isFinite t) orelse t <= 0.0 orelse t >= 1.0 then
                              let
                                val curRev' =
                                  if drawing then
                                    (emitted := !emitted + 1; seg :: curRev)
                                  else curRev
                              in
                                (idx, drawing, Real.max (0.0, rem - segLen), curRev', out)
                              end
                            else
                              let
                                val (leftSeg, rightSeg) = G.splitSegment (seg, t)
                                val rightLen = Real.max (0.0, segLen - rem)
                                val out1 =
                                  if drawing then
                                    (emitted := !emitted + 1;
                                     flushCur (leftSeg :: curRev, out))
                                  else flushCur (curRev, out)
                                val nextIdx = (idx + 1) mod nPat
                                val nextDraw = nextIdx mod 2 = 0
                                val nextRem = Vector.sub (patVec, nextIdx)
                              in
                                if rightLen >= segLen then
                                  (nextIdx, nextDraw, nextRem, [], out1)
                                else
                                  stepSeg (rightSeg, rightLen, nextIdx, nextDraw, nextRem, [], out1)
                              end
                          end

                      fun runAll ([], _, drawing, rem, curRev, out, lastEndOpt) =
                            let
                              val out1 = flushCur (curRev, out)
                              val out2 =
                                case lastEndOpt of
                                  SOME p =>
                                    if drawing andalso rem <= 1.0e~10 andalso !emitted < maxDashSegments then
                                      (emitted := !emitted + 1; [G.SegLine (p, p)] :: out1)
                                    else out1
                                | NONE => out1
                            in
                              List.rev out2
                            end
                        | runAll (s :: rest, idx, drawing, rem, curRev, out, _) =
                            let
                              val sl = G.segmentLength s
                              val (i', d', r', c', o') =
                                stepSeg (s, sl, idx, drawing, rem, curRev, out)
                            in
                              runAll (rest, i', d', r', c', o', SOME (segEnd s))
                            end
                    in
                      runAll (validSegs, idx0, draw0, rem0, [], [], NONE)
                    end
                end
            end
        in
          List.concat (List.map dashOneContour contours)
        end

  (* ---- Cubic Bezier Helpers & Kurbo Parallel Offsetting ---- *)

  fun evalCubic (p0 : G.point, p1 : G.point, p2 : G.point, p3 : G.point, t : real) : G.point =
    let
      val u = 1.0 - t
      val u2 = u * u
      val t2 = t * t
      val b0 = u2 * u
      val b1 = 3.0 * u2 * t
      val b2 = 3.0 * u * t2
      val b3 = t2 * t
    in
      {x = b0 * #x p0 + b1 * #x p1 + b2 * #x p2 + b3 * #x p3,
       y = b0 * #y p0 + b1 * #y p1 + b2 * #y p2 + b3 * #y p3}
    end

  fun deriv1Cubic (p0 : G.point, p1 : G.point, p2 : G.point, p3 : G.point, t : real) : G.vec =
    let
      val u = 1.0 - t
      val a = 3.0 * u * u
      val b = 6.0 * u * t
      val c = 3.0 * t * t
    in
      {dx = a * (#x p1 - #x p0) + b * (#x p2 - #x p1) + c * (#x p3 - #x p2),
       dy = a * (#y p1 - #y p0) + b * (#y p2 - #y p1) + c * (#y p3 - #y p2)}
    end

  fun deriv2Cubic (p0 : G.point, p1 : G.point, p2 : G.point, p3 : G.point, t : real) : G.vec =
    let
      val u = 1.0 - t
      val a = 6.0 * u
      val b = 6.0 * t
    in
      {dx = a * (#x p2 - 2.0 * #x p1 + #x p0) + b * (#x p3 - 2.0 * #x p2 + #x p1),
       dy = a * (#y p2 - 2.0 * #y p1 + #y p0) + b * (#y p3 - 2.0 * #y p2 + #y p1)}
    end

  fun splitCubicHalf (p0 : G.point, p1 : G.point, p2 : G.point, p3 : G.point)
      : (G.point * G.point * G.point * G.point) * (G.point * G.point * G.point * G.point) =
    let
      fun mid (a : G.point, b : G.point) = {x = 0.5 * (#x a + #x b), y = 0.5 * (#y a + #y b)}
      val m01 = mid (p0, p1)
      val m12 = mid (p1, p2)
      val m23 = mid (p2, p3)
      val m012 = mid (m01, m12)
      val m123 = mid (m12, m23)
      val m0123 = mid (m012, m123)
    in
      ((p0, m01, m012, m0123), (m0123, m123, m23, p3))
    end

  fun cubicStartTangent (p0, p1, p2, p3) : G.vec option =
    case unitVec (G.subPt (p1, p0)) of
      SOME v => SOME v
    | NONE =>
        (case unitVec (G.subPt (p2, p0)) of
           SOME v => SOME v
         | NONE => unitVec (G.subPt (p3, p0)))

  fun cubicEndTangent (p0, p1, p2, p3) : G.vec option =
    case unitVec (G.subPt (p3, p2)) of
      SOME v => SOME v
    | NONE =>
        (case unitVec (G.subPt (p3, p1)) of
           SOME v => SOME v
         | NONE => unitVec (G.subPt (p3, p0)))

  fun curvatureAt (p0, p1, p2, p3, t) : real =
    let
      val d1 = deriv1Cubic (p0, p1, p2, p3, t)
      val n = G.norm d1
    in
      if not (Real.isFinite n) orelse n <= 1.0e~9 then 0.0
      else
        let
          val d2 = deriv2Cubic (p0, p1, p2, p3, t)
          val u1 = {dx = #dx d1 / n, dy = #dy d1 / n}
          val u2 = {dx = #dx d2 / n, dy = #dy d2 / n}
          val k = G.cross (u1, u2) / n
        in
          if Real.isFinite k then k else 0.0
        end
    end

  fun cubicControlChordRatio (p0, p1, p2, p3) : real =
    let
      val chord = G.dist (p0, p3)
      val poly = G.dist (p0, p1) + G.dist (p1, p2) + G.dist (p2, p3)
    in
      if chord <= 1.0e~9 then poly else poly / chord
    end

  (* Fit a parallel cubic curve at signed offset d along leftNormal using
     Kurbo Hermite tangent-and-midpoint matching with cusp isolation and
     adaptive de Casteljau subdivision to < offsetTol pt. *)
  fun offsetCubic (d : real, p0 : G.point, p1 : G.point, p2 : G.point, p3 : G.point)
      : G.segment list =
    let
      fun recOffset (a0, a1, a2, a3, depth, accRev) : G.segment list =
        case (cubicStartTangent (a0, a1, a2, a3), cubicEndTangent (a0, a1, a2, a3)) of
          (NONE, _) => accRev
        | (_, NONE) => accRev
        | (SOME t0, SOME t1) =>
            let
              val n0 = leftNormal t0
              val n1 = leftNormal t1
              val q0 = shiftPt (a0, d, n0)
              val q3 = shiftPt (a3, d, n1)
              val chord = G.dist (a0, a3)
              val flatPoly = G.dist (a0, a1) + G.dist (a1, a2) + G.dist (a2, a3)
            in
              if not (isFinitePt q0 andalso isFinitePt q3
                      andalso Real.isFinite chord andalso Real.isFinite flatPoly)
                 orelse flatPoly <= 1.0e~9 then
                accRev
              else if flatPoly - chord <= 1.0e~7 andalso G.dot (t0, t1) > 0.9999 then
                G.SegLine (q0, q3) :: accRev
              else
                let
                  val s05 = 1.0 - d * curvatureAt (a0, a1, a2, a3, 0.05)
                  val s25 = 1.0 - d * curvatureAt (a0, a1, a2, a3, 0.25)
                  val s50 = 1.0 - d * curvatureAt (a0, a1, a2, a3, 0.5)
                  val s75 = 1.0 - d * curvatureAt (a0, a1, a2, a3, 0.75)
                  val s95 = 1.0 - d * curvatureAt (a0, a1, a2, a3, 0.95)
                  val sMin = Real.min (s05, Real.min (s25, Real.min (s50, Real.min (s75, s95))))
                  val sMax = Real.max (s05, Real.max (s25, Real.max (s50, Real.max (s75, s95))))
                  val hasCusp = sMin < 0.05 andalso sMax > ~0.05
                  val largeTurn = G.dot (t0, t1) < 0.75

                  fun subdivide () =
                    let
                      val (l, r) = splitCubicHalf (a0, a1, a2, a3)
                      val acc1 = recOffset (#1 l, #2 l, #3 l, #4 l, depth + 1, accRev)
                    in
                      recOffset (#1 r, #2 r, #3 r, #4 r, depth + 1, acc1)
                    end
                in
                  if depth < maxOffsetDepth andalso (hasCusp orelse largeTurn) then
                    subdivide ()
                  else if s50 <= 0.0 then
                    (* Deep inside an inner cusp where radius of curvature < |d| *)
                    if depth < maxOffsetDepth andalso G.dist (q0, q3) > offsetTol * 2.0 then
                      subdivide ()
                    else
                      G.SegLine (q0, q3) :: accRev
                  else
                    let
                      val pm = evalCubic (a0, a1, a2, a3, 0.5)
                      val tm =
                        case unitVec (deriv1Cubic (a0, a1, a2, a3, 0.5)) of
                          SOME v => v
                        | NONE => t0
                      val qm = shiftPt (pm, d, leftNormal tm)
                      val rx = #x qm - 0.5 * (#x q0 + #x q3)
                      val ry = #y qm - 0.5 * (#y q0 + #y q3)
                      val rVec = {dx = rx, dy = ry}
                      val det = G.cross (t1, t0)
                      val qChord = G.dist (q0, q3)

                      val fitOpt =
                        if not (isFinitePt qm andalso Real.isFinite qChord) then NONE
                        else if Real.abs det > 1.0e~4 then
                          let
                            val alpha = (8.0 / 3.0) * G.cross (rVec, negVec t1) / det
                            val beta = (8.0 / 3.0) * G.cross (t0, rVec) / det
                          in
                            if Real.isFinite alpha andalso Real.isFinite beta
                               andalso alpha >= 0.0 andalso beta >= 0.0
                               andalso alpha <= 2.0 * qChord + 1.0
                               andalso beta <= 2.0 * qChord + 1.0
                            then
                              let
                                val c1 = shiftPt (q0, alpha, t0)
                                val c2 = shiftPt (q3, ~beta, t1)
                              in
                                if isFinitePt c1 andalso isFinitePt c2 then SOME (c1, c2)
                                else NONE
                              end
                            else NONE
                          end
                        else
                          let
                            val arm = qChord / 3.0
                            val c1 = shiftPt (q0, arm, t0)
                            val c2 = shiftPt (q3, ~arm, t1)
                          in
                            if isFinitePt c1 andalso isFinitePt c2 then SOME (c1, c2)
                            else NONE
                          end

                      fun errAt (q1, q2, t) =
                        let
                          val bt = evalCubic (a0, a1, a2, a3, t)
                          val d1 = deriv1Cubic (a0, a1, a2, a3, t)
                          val tv = case unitVec d1 of SOME v => v | NONE => tm
                          val target = shiftPt (bt, d, leftNormal tv)
                          val got = evalCubic (q0, q1, q2, q3, t)
                        in
                          G.dist (got, target)
                        end
                    in
                      case fitOpt of
                        NONE =>
                          if depth < maxOffsetDepth then subdivide ()
                          else G.SegLine (q0, q3) :: accRev
                      | SOME (q1, q2) =>
                          let
                            val e25 = errAt (q1, q2, 0.25)
                            val e50 = errAt (q1, q2, 0.5)
                            val e75 = errAt (q1, q2, 0.75)
                            val eMax = Real.max (e25, Real.max (e50, e75))
                          in
                            if Real.isFinite e25 andalso Real.isFinite e50 andalso Real.isFinite e75
                               andalso (eMax <= offsetTol orelse depth >= maxOffsetDepth) then
                              G.SegCubic (q0, q1, q2, q3) :: accRev
                            else if depth >= maxOffsetDepth then
                              G.SegLine (q0, q3) :: accRev
                            else
                              subdivide ()
                          end
                    end
                end
            end
    in
      List.rev (recOffset (p0, p1, p2, p3, 0, []))
    end

  (* Normalize a segment into a list of non-degenerate SegLine / SegCubic pieces *)
  fun normalizeSeg (seg : G.segment) : G.segment list =
    if not (isFiniteSeg seg) then []
    else
      case seg of
        G.SegLine (p0, p1) =>
          if G.dist (p0, p1) <= 1.0e~9 then [] else [seg]
      | G.SegQuad (p0, p1, p2) =>
          let val (c0, c1, c2, c3) = G.quadToCubic (p0, p1, p2)
          in
            if G.dist (c0, c1) + G.dist (c1, c2) + G.dist (c2, c3) <= 1.0e~9 then []
            else [G.SegCubic (c0, c1, c2, c3)]
          end
      | G.SegCubic (p0, p1, p2, p3) =>
          if G.dist (p0, p1) + G.dist (p1, p2) + G.dist (p2, p3) <= 1.0e~9 then []
          else [seg]
      | G.SegArc a =>
          let
            val cubics = G.arcToCubics a
          in
            List.map (fn (c0, c1, c2, c3) => G.SegCubic (c0, c1, c2, c3)) cubics
          end

  fun segStartTan (seg : G.segment) : G.vec option =
    case seg of
      G.SegLine (p0, p1) => unitVec (G.subPt (p1, p0))
    | G.SegCubic (p0, p1, p2, p3) => cubicStartTangent (p0, p1, p2, p3)
    | _ => unitVec (G.tangentAt (seg, 0.0))

  fun segEndTan (seg : G.segment) : G.vec option =
    case seg of
      G.SegLine (p0, p1) => unitVec (G.subPt (p1, p0))
    | G.SegCubic (p0, p1, p2, p3) => cubicEndTangent (p0, p1, p2, p3)
    | _ => unitVec (G.tangentAt (seg, 1.0))

  fun offsetSeg (d : real, seg : G.segment) : G.segment list =
    case seg of
      G.SegLine (p0, p1) =>
        (case unitVec (G.subPt (p1, p0)) of
           NONE => []
         | SOME t =>
             let val n = leftNormal t
             in [G.SegLine (shiftPt (p0, d, n), shiftPt (p1, d, n))] end)
    | G.SegCubic (p0, p1, p2, p3) => offsetCubic (d, p0, p1, p2, p3)
    | _ => []

  (* ---- Caps and Joins ---- *)

  (* Build a circular arc centered at pivot of radius r (> 0) from unit normal
     nStart to unit normal nEnd sweeping in direction sign (+1 for CCW in math
     where tangent = (-ny, nx), -1 for CW where tangent = (ny, -nx)). *)
  fun roundArc (pivot : G.point, r : real, nStart : G.vec, nEnd : G.vec,
                sweepSign : real, angleRad : real) : G.segment list =
    let
      val pStart = shiftPt (pivot, r, nStart)
      val pEnd = shiftPt (pivot, r, nEnd)
    in
      if angleRad <= 1.0e~6 then
        if G.dist (pStart, pEnd) > 1.0e~9 then [G.SegLine (pStart, pEnd)] else []
      else
        let
          val steps =
            if angleRad > Math.pi * 0.5 + 1.0e~6 then 2 else 1
          val dAng = angleRad / Real.fromInt steps
          val alpha = (4.0 / 3.0) * Math.tan (dAng * 0.25) * r
          val startAng = Math.atan2 (#dy nStart, #dx nStart)

          fun buildArc (i, acc) =
            if i >= steps then List.rev acc
            else
              let
                val a0 = startAng + sweepSign * dAng * Real.fromInt i
                val a1 = startAng + sweepSign * dAng * Real.fromInt (i + 1)
                val u0 = {dx = Math.cos a0, dy = Math.sin a0}
                val u1 = {dx = Math.cos a1, dy = Math.sin a1}
                val q0 = if i = 0 then pStart else shiftPt (pivot, r, u0)
                val q3 = if i = steps - 1 then pEnd else shiftPt (pivot, r, u1)
                val tv0 = {dx = ~(sweepSign * #dy u0), dy = sweepSign * #dx u0}
                val tv1 = {dx = ~(sweepSign * #dy u1), dy = sweepSign * #dx u1}
                val q1 = shiftPt (q0, alpha, tv0)
                val q2 = shiftPt (q3, ~alpha, tv1)
              in
                buildArc (i + 1, G.SegCubic (q0, q1, q2, q3) :: acc)
              end
        in
          buildArc (0, [])
        end
    end

  (* End/start cap connecting pStart = pivot + halfW * nStart to
     pEnd = pivot + halfW * nEnd, extending in outward unit tangent uOut. *)
  fun buildCap (cap : line_cap, pivot : G.point, halfW : real,
                nStart : G.vec, nEnd : G.vec, uOut : G.vec) : G.segment list =
    let
      val pStart = shiftPt (pivot, halfW, nStart)
      val pEnd = shiftPt (pivot, halfW, nEnd)
    in
      case cap of
        CapButt => [G.SegLine (pStart, pEnd)]
      | CapSquare =>
          let
            val q1 = shiftPt (pStart, halfW, uOut)
            val q2 = shiftPt (pEnd, halfW, uOut)
          in
            [G.SegLine (pStart, q1), G.SegLine (q1, q2), G.SegLine (q2, pEnd)]
          end
      | CapRound =>
          let
            val apex = shiftPt (pivot, halfW, uOut)
            val k = kappa * halfW
            val c1 = shiftPt (pStart, k, uOut)
            val c2 = shiftPt (apex, k, nStart)
            val c3 = shiftPt (apex, k, nEnd)
            val c4 = shiftPt (pEnd, k, uOut)
          in
            [G.SegCubic (pStart, c1, c2, apex),
             G.SegCubic (apex, c3, c4, pEnd)]
          end
    end

  (* Join on side `sideSign` (+1.0 for leftNormal side, ~1.0 for rightNormal side)
     between incoming unit tangent t1 and outgoing unit tangent t2 at pivot. *)
  fun buildJoin (join : line_join, pivot : G.point, halfW : real,
                 t1 : G.vec, t2 : G.vec, sideSign : real) : G.segment list =
    let
      val n1 = G.scaleVec (sideSign, leftNormal t1)
      val n2 = G.scaleVec (sideSign, leftNormal t2)
      val pA = shiftPt (pivot, halfW, n1)
      val pB = shiftPt (pivot, halfW, n2)
      val cross = G.cross (t1, t2)
      val dot = Real.max (~1.0, Real.min (1.0, G.dot (t1, t2)))
      (* Side is outer when sideSign * cross < 0:
         cross > 0 turns toward leftNormal (+1), so rightNormal (~1) is outer;
         cross < 0 turns toward rightNormal (~1), so leftNormal (+1) is outer. *)
      val isOuter = sideSign * cross < ~1.0e~9
      val isReversal = dot <= ~1.0 + 1.0e~9
    in
      if G.dist (pA, pB) <= 1.0e~9 then []
      else if isReversal then
        (* 180-degree hair-pin reversal *)
        case join of
          JoinRound => buildCap (CapRound, pivot, halfW, n1, n2, t1)
        | JoinBevel => [G.SegLine (pA, pB)]
        | JoinMiter _ => [G.SegLine (pA, pB)]
      else if not isOuter then
        (* Inner corner: route cleanly through pivot to prevent overlap loops *)
        [G.SegLine (pA, pivot), G.SegLine (pivot, pB)]
      else
        case join of
          JoinBevel => [G.SegLine (pA, pB)]
        | JoinRound =>
            let
              val phi = Math.acos dot
              (* Outer arc sweeps in the same direction as the tangent turn:
                 cross > 0 => sweepSign = +1; cross < 0 => sweepSign = ~1 *)
              val sweepSign = if cross >= 0.0 then 1.0 else ~1.0
            in
              roundArc (pivot, halfW, n1, n2, sweepSign, phi)
            end
        | JoinMiter limit =>
            let
              val denom = 1.0 + dot
            in
              if not (Real.isFinite limit) orelse limit < 1.0 orelse denom <= 1.0e~12 then
                [G.SegLine (pA, pB)]
              else
                let
                  val miterRatioSq = 2.0 / denom
                in
                  if miterRatioSq <= limit * limit + 1.0e~9 then
                    let
                      val scale = halfW / denom
                      val m = {
                        x = #x pivot + scale * (#dx n1 + #dx n2),
                        y = #y pivot + scale * (#dy n1 + #dy n2)
                      }
                    in
                      if isFinitePt m then [G.SegLine (pA, m), G.SegLine (m, pB)]
                      else [G.SegLine (pA, pB)]
                    end
                  else
                    [G.SegLine (pA, pB)]
                end
            end
    end

  (* Ensure adjacent offset segments are watertight if floating point differs slightly *)
  fun stitchSegs (segs : G.segment list) : G.segment list =
    let
      fun loop ([], acc) = List.rev acc
        | loop ([s], acc) = List.rev (s :: acc)
        | loop (s1 :: (rest as (s2 :: _)), acc) =
            let
              val e1 = segEnd s1
              val st2 = segStart s2
            in
              if G.dist (e1, st2) > 1.0e~6 then
                loop (rest, G.SegLine (e1, st2) :: s1 :: acc)
              else
                loop (rest, s1 :: acc)
            end
    in
      loop (segs, [])
    end

  fun closeLoop (segs : G.segment list) : G.segment list =
    let
      fun loop ([], accRev) = accRev
        | loop ([s], accRev) = s :: accRev
        | loop (s1 :: (rest as (s2 :: _)), accRev) =
            let
              val e1 = segEnd s1
              val st2 = segStart s2
            in
              if G.dist (e1, st2) > 1.0e~6 then
                loop (rest, G.SegLine (e1, st2) :: s1 :: accRev)
              else
                loop (rest, s1 :: accRev)
            end
    in
      case segs of
        [] => []
      | first :: _ =>
          (case loop (segs, []) of
             [] => []
           | revStitched as (lastSeg :: _) =>
               let
                 val eLast = segEnd lastSeg
                 val sFirst = segStart first
               in
                 if G.dist (eLast, sFirst) > 1.0e~6 then
                   List.rev (G.SegLine (eLast, sFirst) :: revStitched)
                 else
                   List.rev revStitched
               end)
    end

  type seg_info = {
    seg : G.segment,
    tStart : G.vec,
    tEnd : G.vec,
    leftSegs : G.segment list,
    rightSegs : G.segment list
  }

  fun strokeOneContour (style : stroke_style, halfW : real, rawSegs : G.segment list)
      : G.segment list list =
    let
      val finiteRaw = List.filter isFiniteSeg rawSegs
    in
      case finiteRaw of
        [] => []
      | firstRaw :: _ =>
          let
            val normSegs = List.concat (List.map normalizeSeg finiteRaw)
          in
            case normSegs of
              [] =>
                (* Degenerate zero-length subpath: emit cap shape *)
                let val p = segStart firstRaw
                in
                  case #cap style of
                    CapButt => []
                  | CapSquare => squareContours (p, halfW)
                  | CapRound => circleContours (p, halfW)
                end
            | _ =>
                let
                  fun toInfo (s : G.segment) : seg_info option =
                    case (segStartTan s, segEndTan s) of
                      (SOME ts, SOME te) =>
                        let
                          val ls = offsetSeg (halfW, s)
                          val rs = offsetSeg (~halfW, s)
                        in
                          if List.null ls orelse List.null rs then NONE
                          else SOME {seg = s, tStart = ts, tEnd = te, leftSegs = ls, rightSegs = rs}
                        end
                    | _ => NONE

                  val infos = List.mapPartial toInfo normSegs
                in
                  case infos of
                    [] => []
                  | firstInfo :: _ =>
                      let
                        fun lastOf [x] = x
                          | lastOf (_ :: xs) = lastOf xs
                          | lastOf [] = firstInfo
                        val lastInfo = lastOf infos
                        val startPt = segStart (#seg firstInfo)
                        val endPt = segEnd (#seg lastInfo)
                        val hasMultiple =
                          case infos of _ :: _ :: _ => true | _ => false
                        val isClosed =
                          G.dist (startPt, endPt) <= 1.0e~5
                          andalso (hasMultiple
                                   orelse (case #seg firstInfo of G.SegLine _ => false | _ => true))

                        fun assembleSide (sideSign : real, getSegs : seg_info -> G.segment list)
                            : G.segment list =
                          let
                            fun walk ([], accRev) = List.rev accRev
                              | walk ([cur], accRev) = List.rev (List.revAppend (getSegs cur, accRev))
                              | walk (cur :: (rest as (nxt :: _)), accRev) =
                                  let
                                    val pivot = segEnd (#seg cur)
                                    val j = buildJoin (#join style, pivot, halfW,
                                                       #tEnd cur, #tStart nxt, sideSign)
                                    val acc1 = List.revAppend (getSegs cur, accRev)
                                    val acc2 = List.revAppend (j, acc1)
                                  in
                                    walk (rest, acc2)
                                  end
                          in
                            walk (infos, [])
                          end

                        val leftChain = assembleSide (1.0, #leftSegs)
                        val rightChain = assembleSide (~1.0, #rightSegs)
                      in
                        if isClosed then
                          let
                            val closeJoinL =
                              buildJoin (#join style, startPt, halfW,
                                         #tEnd lastInfo, #tStart firstInfo, 1.0)
                            val closeJoinR =
                              buildJoin (#join style, startPt, halfW,
                                         #tEnd lastInfo, #tStart firstInfo, ~1.0)
                            val outerLoop = closeLoop (leftChain @ closeJoinL)
                            val innerLoop = closeLoop (reverseSegs (rightChain @ closeJoinR))
                          in
                            List.filter (fn c => not (List.null c)) [outerLoop, innerLoop]
                          end
                        else
                          let
                            val nEndL = leftNormal (#tEnd lastInfo)
                            val nEndR = negVec nEndL
                            val endCap =
                              buildCap (#cap style, endPt, halfW, nEndL, nEndR, #tEnd lastInfo)
                            val nStartL = leftNormal (#tStart firstInfo)
                            val nStartR = negVec nStartL
                            val startCap =
                              buildCap (#cap style, startPt, halfW, nStartR, nStartL,
                                        negVec (#tStart firstInfo))
                            val fullLoop =
                              closeLoop (leftChain @ endCap @ reverseSegs rightChain @ startCap)
                          in
                            if List.null fullLoop then [] else [fullLoop]
                          end
                      end
                end
          end
    end

  fun strokeToFill (style : stroke_style) (contours : G.segment list list)
      : G.segment list list =
    let
      val w = #widthPt style
    in
      if not (Real.isFinite w) orelse w <= 0.0 then []
      else
        let
          val halfW = 0.5 * w
          val dashed =
            if List.null (#dash style) then contours
            else dashContours (#dash style, #dashOffset style) contours
        in
          List.concat (List.map (fn c => strokeOneContour (style, halfW, c)) dashed)
        end
    end
end
