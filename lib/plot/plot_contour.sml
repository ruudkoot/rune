(* Asymptotic-decider Marching Squares contours, filled isobands, inline
   contour label placement with path knockout, Jobard-Lefer evenly-spaced
   streamlines, ODE phase portrait builder, and perceptual Oklch complex
   domain coloring (docs/plans/lib/plot.md, M12-M13, D8). *)

structure PlotContour =
struct
  structure G2 = Geom2d

  val maxGridDim : int = 512
  val maxFilledGridDim : int = 96
  val maxFilledCellBands : int = 75000
  val nan : real = 0.0 / 0.0

  fun clampGrid (n : int) : int = Int.max (2, Int.min (maxGridDim, n))
  fun clampFilledGrid (n : int) : int = Int.max (2, Int.min (maxFilledGridDim, n))

  fun clampFilledContourGrid (gx0 : int, gy0 : int, nLevels : int) : int * int =
    let
      val gx = clampFilledGrid gx0
      val gy = clampFilledGrid gy0
      val bands = Int.max (1, Int.min (41, Int.max (2, Int.min (40, nLevels)) + 1))
      val prod = gx * gy * bands
    in
      if prod <= maxFilledCellBands then (gx, gy)
      else
        let
          val scale = Math.sqrt (Real.fromInt maxFilledCellBands / Real.fromInt prod)
          val gx' = Int.max (16, Real.floor (Real.fromInt gx * scale))
          val gy' = Int.max (16, Real.floor (Real.fromInt gy * scale))
        in
          (gx', gy')
        end
    end

  fun hasAtLeastTwo (_ :: _ :: _) = true
    | hasAtLeastTwo _ = false

  fun hasAtLeastThree (_ :: _ :: _ :: _) = true
    | hasAtLeastThree _ = false

  fun hypot2 (dx : real, dy : real) : real =
    if not (Real.isFinite dx) orelse not (Real.isFinite dy) then nan
    else
      let
        val ax = Real.abs dx
        val ay = Real.abs dy
        val hi = Real.max (ax, ay)
        val lo = Real.min (ax, ay)
      in
        if Real.== (hi, 0.0) then 0.0
        else
          let val r = lo / hi
          in hi * Math.sqrt (1.0 + r * r) end
      end

  fun lerpSafe (a : real, b : real, t : real) : real =
    let val d = b - a
    in
      if Real.isFinite d then a + t * d
      else (1.0 - t) * a + t * b
    end

  fun midpointSafe (a : real, b : real) : real =
    let val s = a + b
    in if Real.isFinite s then 0.5 * s else 0.5 * a + 0.5 * b end

  fun gridCoord (lo : real, hi : real, n : int, i : int) : real =
    if i <= 0 then lo
    else if i >= n then hi
    else lerpSafe (lo, hi, Real.fromInt i / Real.fromInt n)

  fun safeEval2 (f : real * real -> real) (x : real, y : real) : real =
    let val z = f (x, y) handle _ => nan
    in if Real.isFinite z then z else nan end

  type grid2d = {
    nx : int,
    ny : int,
    x0 : real,
    x1 : real,
    y0 : real,
    y1 : real,
    values : real vector,
    zMin : real,
    zMax : real,
    hasFinite : bool
  }

  fun evalGrid {xRange = (xA, xB), yRange = (yA, yB), grid = (nx0, ny0)}
               (f : real * real -> real) : grid2d =
    let
      val nx = clampGrid nx0
      val ny = clampGrid ny0
      val rangesOk =
        Real.isFinite xA andalso Real.isFinite xB
        andalso Real.isFinite yA andalso Real.isFinite yB
      val (x0, x1) =
        if not rangesOk then (0.0, 1.0)
        else if xA <= xB then (xA, xB)
        else (xB, xA)
      val (y0, y1) =
        if not rangesOk then (0.0, 1.0)
        else if yA <= yB then (yA, yB)
        else (yB, yA)
      val stride = nx + 1
      val total = stride * (ny + 1)
      val arr = Array.array (total, nan)
      val zMinR = ref (1.0 / 0.0)
      val zMaxR = ref (~1.0 / 0.0)
      val foundR = ref false
      fun fillY j =
        if j > ny then ()
        else
          let
            val y = gridCoord (y0, y1, ny, j)
            val rowOff = j * stride
            fun fillX i =
              if i > nx then ()
              else
                let
                  val x = gridCoord (x0, x1, nx, i)
                  val v = safeEval2 f (x, y)
                in
                  Array.update (arr, rowOff + i, v);
                  if Real.isFinite v then (
                    if not (!foundR) then (
                      foundR := true;
                      zMinR := v;
                      zMaxR := v
                    ) else (
                      if v < !zMinR then zMinR := v else ();
                      if v > !zMaxR then zMaxR := v else ()
                    )
                  ) else ();
                  fillX (i + 1)
                end
          in
            fillX 0;
            fillY (j + 1)
          end
      val () = if rangesOk then fillY 0 else ()
    in
      {
        nx = nx,
        ny = ny,
        x0 = x0,
        x1 = x1,
        y0 = y0,
        y1 = y1,
        values = Array.vector arr,
        zMin = if !foundR then !zMinR else 0.0,
        zMax = if !foundR then !zMaxR else 1.0,
        hasFinite = !foundR
      }
    end

  fun gridSub (g : grid2d, i : int, j : int) : real =
    Vector.sub (#values g, j * (#nx g + 1) + i)

  fun interpT (a : real, b : real, level : real) : real =
    if Real.== (a, b) then 0.5
    else
      let
        val d = b - a
        val num = level - a
        val t =
          if Real.isFinite d andalso Real.isFinite num then num / d
          else (0.5 * level - 0.5 * a) / (0.5 * b - 0.5 * a)
      in
        if not (Real.isFinite t) then 0.5
        else if t <= 0.0 then 0.0
        else if t >= 1.0 then 1.0
        else t
      end

  (* Shift- and scale-invariant Nielson-Hamann (1991) bilinear asymptotic decider
     value at saddle point: immune to large-offset cancellation, overflow, and underflow. *)
  fun asymptoticDecider (f00 : real, f10 : real, f11 : real, f01 : real) : real =
    let
      val c = 0.25 * f00 + 0.25 * f10 + 0.25 * f11 + 0.25 * f01
      val d00 = 0.5 * f00 - 0.5 * c
      val d10 = 0.5 * f10 - 0.5 * c
      val d11 = 0.5 * f11 - 0.5 * c
      val d01 = 0.5 * f01 - 0.5 * c
      val s = Real.max (Real.max (Real.abs d00, Real.abs d10),
                        Real.max (Real.abs d11, Real.abs d01))
    in
      if not (Real.isFinite s) orelse Real.== (s, 0.0) then c
      else
        let
          val g00 = d00 / s
          val g10 = d10 / s
          val g11 = d11 / s
          val g01 = d01 / s
          val denom = (g00 + g11) - (g10 + g01)
        in
          if Real.abs denom <= 1.0e~12 then c
          else
            let
              val delta = (g00 * g11 - g10 * g01) / denom
              val res = c + 2.0 * (s * delta)
            in
              if Real.isFinite res then res else c
            end
        end
    end

  (* Exact Marching Squares with Nielson-Hamann saddle disambiguation and sparse O(E_active)
     edge-ID polyline stitching. Returns list of polylines in data coordinates. *)
  fun contourLines (g : grid2d, level : real) : (real * real) list list =
    if not (#hasFinite g) orelse not (Real.isFinite level)
       orelse Real.== (#x0 g, #x1 g) orelse Real.== (#y0 g, #y1 g) then []
    else
      let
        val nx = #nx g
        val ny = #ny g
        val x0 = #x0 g
        val x1 = #x1 g
        val y0 = #y0 g
        val y1 = #y1 g

        (* Unique integer edge IDs:
           Horizontal edges (ix in 0..nx-1, iy in 0..ny): 0 .. nx*(ny+1)-1
           Vertical edges   (ix in 0..nx, iy in 0..ny-1): hCount + iy*(nx+1) + ix *)
        val hCount = nx * (ny + 1)

        fun hEdge (ix, iy) = iy * nx + ix
        fun vEdge (ix, iy) = hCount + iy * (nx + 1) + ix

        val idToIdx : int IntTable.table = IntTable.new 64
        val nodePos : (real * real) DynArray.t = DynArray.new (64, (0.0, 0.0))
        val nodeAdj : int list DynArray.t = DynArray.new (64, [])

        fun getOrAddEdge (eid : int, p : real * real) : int =
          case IntTable.find (idToIdx, eid) of
            SOME idx => idx
          | NONE =>
              let val idx = DynArray.length nodePos
              in
                IntTable.insert (idToIdx, eid, idx);
                DynArray.push (nodePos, p);
                DynArray.push (nodeAdj, []);
                idx
              end

        fun addSeg (eA : int, pA : real * real, eB : int, pB : real * real) =
          if eA = eB then ()
          else
            let
              val ia = getOrAddEdge (eA, pA)
              val ib = getOrAddEdge (eB, pB)
            in
              DynArray.update (nodeAdj, ia, ib :: DynArray.sub (nodeAdj, ia));
              DynArray.update (nodeAdj, ib, ia :: DynArray.sub (nodeAdj, ib))
            end

        fun scanY j =
          if j >= ny then ()
          else
            let
              val cy0 = gridCoord (y0, y1, ny, j)
              val cy1 = gridCoord (y0, y1, ny, j + 1)
              fun scanX i =
                if i >= nx then ()
                else
                  let
                    val f00 = gridSub (g, i, j)
                    val f10 = gridSub (g, i + 1, j)
                    val f11 = gridSub (g, i + 1, j + 1)
                    val f01 = gridSub (g, i, j + 1)
                  in
                    if Real.isFinite f00 andalso Real.isFinite f10
                       andalso Real.isFinite f11 andalso Real.isFinite f01 then
                      let
                        val b0 = if f00 >= level then 1 else 0
                        val b1 = if f10 >= level then 2 else 0
                        val b2 = if f11 >= level then 4 else 0
                        val b3 = if f01 >= level then 8 else 0
                        val mask = b0 + b1 + b2 + b3
                      in
                        if mask = 0 orelse mask = 15 then ()
                        else
                          let
                            val cx0 = gridCoord (x0, x1, nx, i)
                            val cx1 = gridCoord (x0, x1, nx, i + 1)
                            fun e0 () = (hEdge (i, j), (lerpSafe (cx0, cx1, interpT (f00, f10, level)), cy0))
                            fun e1 () = (vEdge (i + 1, j), (cx1, lerpSafe (cy0, cy1, interpT (f10, f11, level))))
                            fun e2 () = (hEdge (i, j + 1), (lerpSafe (cx0, cx1, interpT (f01, f11, level)), cy1))
                            fun e3 () = (vEdge (i, j), (cx0, lerpSafe (cy0, cy1, interpT (f00, f01, level))))
                            fun connect (a, b) =
                              let val (ea, pa) = a ()
                                  val (eb, pb) = b ()
                              in addSeg (ea, pa, eb, pb) end
                          in
                            case mask of
                              1 => connect (e3, e0)
                            | 14 => connect (e3, e0)
                            | 2 => connect (e0, e1)
                            | 13 => connect (e0, e1)
                            | 3 => connect (e3, e1)
                            | 12 => connect (e3, e1)
                            | 4 => connect (e1, e2)
                            | 11 => connect (e1, e2)
                            | 6 => connect (e0, e2)
                            | 9 => connect (e0, e2)
                            | 7 => connect (e3, e2)
                            | 8 => connect (e3, e2)
                            | 5 =>
                                (* 00 and 11 >= level; Nielson-Hamann decider *)
                                if asymptoticDecider (f00, f10, f11, f01) >= level then
                                  (connect (e0, e1); connect (e3, e2))
                                else
                                  (connect (e3, e0); connect (e1, e2))
                            | 10 =>
                                (* 10 and 01 >= level; Nielson-Hamann decider *)
                                if asymptoticDecider (f00, f10, f11, f01) >= level then
                                  (connect (e3, e0); connect (e1, e2))
                                else
                                  (connect (e0, e1); connect (e3, e2))
                            | _ => ()
                          end
                      end
                    else ();
                    scanX (i + 1)
                  end
            in
              scanX 0;
              scanY (j + 1)
            end

        val () = scanY 0
        val nActive = DynArray.length nodePos
      in
        if nActive = 0 then []
        else
          let
            val visited = Array.array (nActive, false)

            fun nextUnvisited (idx : int) : int option =
              let
                fun find [] = NONE
                  | find (nb :: rest) =
                      if not (Array.sub (visited, nb)) then SOME nb else find rest
              in
                find (DynArray.sub (nodeAdj, idx))
              end

            fun walkChain (cur : int, acc : (real * real) list) : (real * real) list * int =
              (Array.update (visited, cur, true);
               case nextUnvisited cur of
                 NONE => (List.rev acc, cur)
               | SOME nxt => walkChain (nxt, DynArray.sub (nodePos, nxt) :: acc))

            fun isDeg1 idx =
              case DynArray.sub (nodeAdj, idx) of
                [_] => true
              | _ => false

            (* First trace open chains starting at degree-1 endpoints in insertion order *)
            fun traceOpen (idx, acc) =
              if idx >= nActive then acc
              else if Array.sub (visited, idx) orelse not (isDeg1 idx) then
                traceOpen (idx + 1, acc)
              else
                let val (pts, _) = walkChain (idx, [DynArray.sub (nodePos, idx)])
                in
                  if hasAtLeastTwo pts then traceOpen (idx + 1, pts :: acc)
                  else traceOpen (idx + 1, acc)
                end

            val openChains = traceOpen (0, [])

            (* Then trace closed loops from remaining unvisited degree-2 nodes *)
            fun traceClosed (idx, acc) =
              if idx >= nActive then acc
              else if Array.sub (visited, idx) then
                traceClosed (idx + 1, acc)
              else
                let
                  val pStart = DynArray.sub (nodePos, idx)
                  val (pts, lastId) = walkChain (idx, [pStart])
                  val isClosed = List.exists (fn nb => nb = idx) (DynArray.sub (nodeAdj, lastId))
                  val pts' = if isClosed andalso hasAtLeastThree pts then pts @ [pStart] else pts
                in
                  if hasAtLeastTwo pts' then traceClosed (idx + 1, pts' :: acc)
                  else traceClosed (idx + 1, acc)
                end
          in
            List.rev (traceClosed (0, openChains))
          end
      end

  (* Clip a polygon of (x, y, val) vertices against half-space `val >= lo` or `val <= hi`. *)
  fun clipPolyScalar (keep : real -> bool, thresh : real,
                      poly : (real * real * real) list) : (real * real * real) list =
    case poly of
      [] => []
    | first :: _ =>
        let
          fun lerpV ((x0, y0, v0), (x1, y1, v1)) =
            let val t = interpT (v0, v1, thresh)
            in (lerpSafe (x0, x1, t), lerpSafe (y0, y1, t), thresh) end
          fun step ([], acc) = List.rev acc
            | step ([a], acc) =
                let
                  val inA = keep (#3 a)
                  val inB = keep (#3 first)
                in
                  if inA andalso inB then List.rev (first :: acc)
                  else if inA andalso not inB then List.rev (lerpV (a, first) :: acc)
                  else if not inA andalso inB then List.rev (first :: lerpV (a, first) :: acc)
                  else List.rev acc
                end
            | step (a :: (rest as (b :: _)), acc) =
                let
                  val inA = keep (#3 a)
                  val inB = keep (#3 b)
                  val acc' =
                    if inA andalso inB then b :: acc
                    else if inA andalso not inB then lerpV (a, b) :: acc
                    else if not inA andalso inB then b :: lerpV (a, b) :: acc
                    else acc
                in
                  step (rest, acc')
                end
        in
          step (poly, [])
        end

  (* Extract watertight filled polygons for band [lo, hi] using horizontal run-length
     merging for interior cells and 4 center-split triangles with asymptotic-decider
     center value on boundary cells. *)
  fun filledBandPolygons (g : grid2d, lo : real, hi : real) : (real * real) list list =
    if not (#hasFinite g) orelse not (Real.isFinite lo) orelse not (Real.isFinite hi)
       orelse lo > hi
       orelse Real.== (#x0 g, #x1 g) orelse Real.== (#y0 g, #y1 g) then []
    else
      let
        val nx = #nx g
        val ny = #ny g
        val x0 = #x0 g
        val x1 = #x1 g
        val y0 = #y0 g
        val y1 = #y1 g
        val accR = ref ([] : (real * real) list list)

        fun clipTri (v0, v1, v2) =
          let
            val p1 = clipPolyScalar (fn v => v >= lo, lo, [v0, v1, v2])
          in
            case p1 of
              [] => ()
            | _ =>
                let val p2 = clipPolyScalar (fn v => v <= hi, hi, p1)
                in
                  if hasAtLeastThree p2 then
                    accR := List.map (fn (x, y, _) => (x, y)) p2 :: !accR
                  else ()
                end
          end

        fun scanY j =
          if j >= ny then ()
          else
            let
              val cy0 = gridCoord (y0, y1, ny, j)
              val cy1 = gridCoord (y0, y1, ny, j + 1)
              val cyc = midpointSafe (cy0, cy1)

              fun flushRun (NONE, _) = ()
                | flushRun (SOME rx0, rx1) =
                    accR := [(rx0, cy0), (rx1, cy0), (rx1, cy1), (rx0, cy1)] :: !accR

              fun scanX (i, runStart) =
                if i >= nx then
                  flushRun (runStart, x1)
                else
                  let
                    val cx0 = gridCoord (x0, x1, nx, i)
                    val f00 = gridSub (g, i, j)
                    val f10 = gridSub (g, i + 1, j)
                    val f11 = gridSub (g, i + 1, j + 1)
                    val f01 = gridSub (g, i, j + 1)
                  in
                    if Real.isFinite f00 andalso Real.isFinite f10
                       andalso Real.isFinite f11 andalso Real.isFinite f01 then
                      let
                        val minC = Real.min (Real.min (f00, f10), Real.min (f11, f01))
                        val maxC = Real.max (Real.max (f00, f10), Real.max (f11, f01))
                      in
                        if minC >= lo andalso maxC <= hi then
                          let
                            val rs' = case runStart of SOME _ => runStart | NONE => SOME cx0
                          in
                            scanX (i + 1, rs')
                          end
                        else (
                          flushRun (runStart, cx0);
                          if not (maxC < lo orelse minC > hi) then
                            let
                              val cx1 = gridCoord (x0, x1, nx, i + 1)
                              val cxc = midpointSafe (cx0, cx1)
                              val fc = asymptoticDecider (f00, f10, f11, f01)
                              val fc' =
                                if Real.isFinite fc andalso fc >= minC andalso fc <= maxC then fc
                                else 0.25 * f00 + 0.25 * f10 + 0.25 * f11 + 0.25 * f01
                              val v00 = (cx0, cy0, f00)
                              val v10 = (cx1, cy0, f10)
                              val v11 = (cx1, cy1, f11)
                              val v01 = (cx0, cy1, f01)
                              val vc = (cxc, cyc, fc')
                            in
                              clipTri (v00, v10, vc);
                              clipTri (v10, v11, vc);
                              clipTri (v11, v01, vc);
                              clipTri (v01, v00, vc)
                            end
                          else ();
                          scanX (i + 1, NONE)
                        )
                      end
                    else (
                      flushRun (runStart, cx0);
                      scanX (i + 1, NONE)
                    )
                  end
            in
              scanX (0, NONE);
              scanY (j + 1)
            end
      in
        scanY 0;
        List.rev (!accR)
      end

  (* Choose interior low-curvature label location on a screen-space polyline and
     split (knock out) the polyline underneath the label box. *)
  type inline_label = {
    xPt : real,
    yPt : real,
    angleDeg : real,
    text : string
  }

  fun placeInlineLabel {
        polylinePt : G2.point list,
        text : string,
        labelWidthPt : real,
        existingLabels : G2.point list
      } : G2.point list list * inline_label option =
    let
      val pts = Vector.fromList polylinePt
      val n = Vector.length pts
    in
      if n < 4 orelse not (Real.isFinite labelWidthPt) orelse labelWidthPt < 0.0 then
        ([polylinePt], NONE)
      else
        let
          val arc = Array.array (n, 0.0)
          fun fillArc i =
            if i >= n then ()
            else (
              Array.update (arc, i, Array.sub (arc, i - 1) + G2.dist (Vector.sub (pts, i - 1), Vector.sub (pts, i)));
              fillArc (i + 1)
            )
          val () = fillArc 1
          val totalLen = Array.sub (arc, n - 1)
          val minNeeded = labelWidthPt + 22.0
        in
          if not (Real.isFinite totalLen) orelse totalLen < minNeeded then ([polylinePt], NONE)
          else
            let
              val sLo = Real.max (0.18 * totalLen, 0.5 * labelWidthPt + 6.0)
              val sHi = Real.min (0.82 * totalLen, totalLen - 0.5 * labelWidthPt - 6.0)
              fun tooClose p =
                List.exists (fn q => G2.dist (p, q) < Real.max (26.0, labelWidthPt * 1.1)) existingLabels
              fun bestIdx (i, bestI, bestCost) =
                if i >= n - 1 then bestI
                else
                  let
                    val s = Array.sub (arc, i)
                  in
                    if s < sLo orelse s > sHi then bestIdx (i + 1, bestI, bestCost)
                    else
                      let
                        val pPrev = Vector.sub (pts, i - 1)
                        val pCur = Vector.sub (pts, i)
                        val pNext = Vector.sub (pts, i + 1)
                      in
                        if tooClose pCur then bestIdx (i + 1, bestI, bestCost)
                        else
                          let
                            val v0 = G2.subPt (pCur, pPrev)
                            val v1 = G2.subPt (pNext, pCur)
                            val n0 = hypot2 (#dx v0, #dy v0)
                            val n1 = hypot2 (#dx v1, #dy v1)
                            val curv =
                              if not (Real.isFinite n0) orelse not (Real.isFinite n1)
                                 orelse n0 < 1.0e~9 orelse n1 < 1.0e~9 then 10.0
                              else
                                1.0 - ((#dx v0 / n0) * (#dx v1 / n1) + (#dy v0 / n0) * (#dy v1 / n1))
                            val centerBias = Real.abs (s / totalLen - 0.5) * 0.2
                            val cost = curv + centerBias
                          in
                            if cost < bestCost then bestIdx (i + 1, SOME i, cost)
                            else bestIdx (i + 1, bestI, bestCost)
                          end
                      end
                  end
            in
              case bestIdx (1, NONE, 1.0e30) of
                NONE => ([polylinePt], NONE)
              | SOME idx =>
                  let
                    val pCenter = Vector.sub (pts, idx)
                    val sCenter = Array.sub (arc, idx)
                    val halfGap = 0.5 * labelWidthPt + 3.5
                    val sCutLo = sCenter - halfGap
                    val sCutHi = sCenter + halfGap
                    val pA = Vector.sub (pts, Int.max (0, idx - 1))
                    val pB = Vector.sub (pts, Int.min (n - 1, idx + 1))
                    val rawDeg = Math.atan2 (#y pB - #y pA, #x pB - #x pA) * (180.0 / Math.pi)
                    val uprightDeg =
                      if not (Real.isFinite rawDeg) then 0.0
                      else if rawDeg > 90.0 then rawDeg - 180.0
                      else if rawDeg < ~90.0 then rawDeg + 180.0
                      else rawDeg

                    fun sampleAtS targetS =
                      let
                        fun find i =
                          if i >= n - 1 then Vector.sub (pts, n - 1)
                          else if Array.sub (arc, i + 1) >= targetS then
                            let
                              val s0 = Array.sub (arc, i)
                              val s1 = Array.sub (arc, i + 1)
                              val t0 = if s1 <= s0 then 0.0 else (targetS - s0) / (s1 - s0)
                              val t = Real.max (0.0, Real.min (1.0, t0))
                            in
                              G2.lerpPt t (Vector.sub (pts, i), Vector.sub (pts, i + 1))
                            end
                          else find (i + 1)
                      in find 0 end

                    fun collectBefore (i, acc) =
                      if i >= n orelse Array.sub (arc, i) >= sCutLo then
                        List.rev (sampleAtS sCutLo :: acc)
                      else collectBefore (i + 1, Vector.sub (pts, i) :: acc)

                    fun collectAfter (i, acc) =
                      if i >= n then List.rev acc
                      else if Array.sub (arc, i) <= sCutHi then collectAfter (i + 1, acc)
                      else collectAfter (i + 1, Vector.sub (pts, i) :: acc)

                    val leftSeg = collectBefore (0, [])
                    val rightSeg = sampleAtS sCutHi :: collectAfter (0, [])
                    val pieces =
                      List.filter hasAtLeastTwo [leftSeg, rightSeg]
                    val lbl : inline_label = {
                      xPt = #x pCenter,
                      yPt = #y pCenter,
                      angleDeg = uprightDeg,
                      text = text
                    }
                  in
                    (pieces, SOME lbl)
                  end
            end
        end
    end

  (* ---- Jobard & Lefer (1997) Evenly-Spaced Streamline Integrator ---- *)

  type streamline = {
    points : (real * real) list,
    arrows : ((real * real) * (real * real)) list
  }

  fun jobardLeferStreamlines {
        xRange = (xA, xB),
        yRange = (yA, yB),
        density : real
      } (vf : real * real -> real * real) : streamline list =
    if not (Real.isFinite xA) orelse not (Real.isFinite xB)
       orelse not (Real.isFinite yA) orelse not (Real.isFinite yB) then []
    else
      let
        val (x0, x1) = if xA <= xB then (xA, xB) else (xB, xA)
        val (y0, y1) = if yA <= yB then (yA, yB) else (yB, yA)
        val xHalf = 0.5 * x1 - 0.5 * x0
        val yHalf = 0.5 * y1 - 0.5 * y0
      in
        if not (Real.isFinite xHalf) orelse xHalf <= 0.0
           orelse not (Real.isFinite yHalf) orelse yHalf <= 0.0 then []
        else
          let
            val dens =
              if not (Real.isFinite density) then 1.0
              else Real.max (0.3, Real.min (4.0, density))
            val dSep = 1.0 / (12.0 * dens)
            val dTest = 0.5 * dSep
            val dTestSq = dTest * dTest
            val ds = 0.25 * dSep
            (* Floor ensures cellSize = 1/gridN >= dSep so 3x3 cell scan is exact for <= dSep *)
            val gridN = Int.max (4, Int.min (96, Real.floor (1.0 / dSep)))
            val occ : (real * real * int) list Array.array = Array.array (gridN * gridN, [])

            val spanScale = Real.max (xHalf, yHalf)
            val sxN = xHalf / spanScale
            val syN = yHalf / spanScale
            fun toData (u, v) = (lerpSafe (x0, x1, u), lerpSafe (y0, y1, v))

            fun cellIdx (u : real, v : real) : int * int =
              let
                val ix = Int.max (0, Int.min (gridN - 1, Real.floor (u * Real.fromInt gridN)))
                val iy = Int.max (0, Int.min (gridN - 1, Real.floor (v * Real.fromInt gridN)))
              in (ix, iy) end

            fun inUnit (u : real, v : real) : bool =
              Real.isFinite u andalso Real.isFinite v
              andalso u >= 0.0 andalso u <= 1.0 andalso v >= 0.0 andalso v <= 1.0

            fun isTooClose (u : real, v : real, curLineId : int, minDistSq : real) : bool =
              let
                val (cx, cy) = cellIdx (u, v)
                fun checkCell (ix, iy) =
                  if ix < 0 orelse ix >= gridN orelse iy < 0 orelse iy >= gridN then false
                  else
                    List.exists (fn (pu, pv, lid) =>
                      lid <> curLineId andalso
                      let val du = u - pu; val dv = v - pv
                      in du * du + dv * dv < minDistSq end) (Array.sub (occ, iy * gridN + ix))
                fun scanDy dy =
                  if dy > 1 then false
                  else
                    let
                      fun scanDx dx =
                        if dx > 1 then false
                        else if checkCell (cx + dx, cy + dy) then true
                        else scanDx (dx + 1)
                    in
                      if scanDx ~1 then true else scanDy (dy + 1)
                    end
              in
                scanDy ~1
              end

            fun insertSample (u : real, v : real, lid : int) =
              let
                val (cx, cy) = cellIdx (u, v)
                val idx = cy * gridN + cx
              in
                Array.update (occ, idx, (u, v, lid) :: Array.sub (occ, idx))
              end

            (* Scale-invariant normalized direction in unit [0, 1]^2 coordinates *)
            fun unitDir (u : real, v : real) : (real * real) option =
              let
                val (x, y) = toData (u, v)
                val (vx, vy) = vf (x, y) handle _ => (nan, nan)
              in
                if not (Real.isFinite vx) orelse not (Real.isFinite vy) then NONE
                else
                  let
                    val maxV = Real.max (Real.abs vx, Real.abs vy)
                  in
                    if not (Real.isFinite maxV) orelse Real.== (maxV, 0.0) then NONE
                    else
                      let
                        val vxN = vx / maxV
                        val vyN = vy / maxV
                        val du = vxN / sxN
                        val dv = vyN / syN
                      in
                        if not (Real.isFinite du) then
                          SOME (Real.copySign (1.0, vxN), 0.0)
                        else if not (Real.isFinite dv) then
                          SOME (0.0, Real.copySign (1.0, vyN))
                        else
                          let
                            val m = Real.max (Real.abs du, Real.abs dv)
                          in
                            if not (Real.isFinite m) orelse Real.== (m, 0.0) then NONE
                            else
                              let
                                val u' = du / m
                                val v' = dv / m
                                val mag = Math.sqrt (u' * u' + v' * v')
                              in
                                SOME (u' / mag, v' / mag)
                              end
                          end
                      end
                  end
              end

            (* RK4 step with critical-point (sink/source/saddle) stall & reversal detection *)
            fun rk4Step (u : real, v : real, h : real) : (real * real) option =
              case unitDir (u, v) of
                NONE => NONE
              | SOME (k1x, k1y) =>
                  (case unitDir (u + 0.5 * h * k1x, v + 0.5 * h * k1y) of
                     NONE => NONE
                   | SOME (k2x, k2y) =>
                       (case unitDir (u + 0.5 * h * k2x, v + 0.5 * h * k2y) of
                          NONE => NONE
                        | SOME (k3x, k3y) =>
                            (case unitDir (u + h * k3x, v + h * k3y) of
                               NONE => NONE
                             | SOME (k4x, k4y) =>
                                 let
                                   val dux = (h / 6.0) * (k1x + 2.0 * k2x + 2.0 * k3x + k4x)
                                   val duy = (h / 6.0) * (k1y + 2.0 * k2y + 2.0 * k3y + k4y)
                                   val stepLen = hypot2 (dux, duy)
                                   val dot14 = k1x * k4x + k1y * k4y
                                   val nu = u + dux
                                   val nv = v + duy
                                 in
                                   if not (Real.isFinite nu) orelse not (Real.isFinite nv)
                                      orelse not (Real.isFinite stepLen)
                                      orelse stepLen < 0.25 * Real.abs h
                                      orelse dot14 < ~0.5 then NONE
                                   else SOME (nu, nv)
                                 end)))

            (* O(1) self-loop & bwd/fwd collision check using per-streamline sparse grid table *)
            fun selfTooClose (localOcc : (real * real * int) list IntTable.table,
                              u : real, v : real, curSeq : int) : bool =
              let
                val (cx, cy) = cellIdx (u, v)
                fun checkCell (ix, iy) =
                  if ix < 0 orelse ix >= gridN orelse iy < 0 orelse iy >= gridN then false
                  else
                    case IntTable.find (localOcc, iy * gridN + ix) of
                      NONE => false
                    | SOME bucket =>
                        List.exists (fn (pu, pv, pseq) =>
                          Int.abs (curSeq - pseq) > 6 andalso
                          let val du = u - pu; val dv = v - pv
                          in du * du + dv * dv < dTestSq end) bucket
                fun scanDy dy =
                  if dy > 1 then false
                  else
                    let
                      fun scanDx dx =
                        if dx > 1 then false
                        else if checkCell (cx + dx, cy + dy) then true
                        else scanDx (dx + 1)
                    in
                      if scanDx ~1 then true else scanDy (dy + 1)
                    end
              in
                scanDy ~1
              end

            fun insertLocal (localOcc : (real * real * int) list IntTable.table,
                             u : real, v : real, seq : int) =
              let
                val (cx, cy) = cellIdx (u, v)
                val key = cy * gridN + cx
                val prev = Option.getOpt (IntTable.find (localOcc, key), [])
              in
                IntTable.insert (localOcc, key, (u, v, seq) :: prev)
              end

            fun traceDir (localOcc : (real * real * int) list IntTable.table,
                          sign : real, seqStep : int,
                          u0 : real, v0 : real, lid : int, maxSteps : int)
                         : (real * real) list =
              let
                fun step (k, u, v, trail) =
                  if k >= maxSteps then trail
                  else
                    case rk4Step (u, v, sign * ds) of
                      NONE => trail
                    | SOME (nu, nv) =>
                        let val seq = (k + 1) * seqStep
                        in
                          if not (inUnit (nu, nv)) then trail
                          else if isTooClose (nu, nv, lid, dTestSq) then trail
                          else if selfTooClose (localOcc, nu, nv, seq) then trail
                          else (
                            insertLocal (localOcc, nu, nv, seq);
                            step (k + 1, nu, nv, (nu, nv) :: trail)
                          )
                        end
              in
                step (0, u0, v0, [])
              end

            val maxLines = 300
            val maxQueuePops = 12000
            val popsR = ref 0
            val lineIdR = ref 0
            val acceptedR = ref ([] : streamline list)

            (* Seed queue: pair of front/back lists for O(1) FIFO *)
            val initSeeds = [
              (0.5, 0.5),
              (0.25, 0.25), (0.75, 0.25), (0.25, 0.75), (0.75, 0.75),
              (0.5, 0.2), (0.5, 0.8), (0.2, 0.5), (0.8, 0.5)
            ]

            fun enqueueSeeds (pts : (real * real) list, backQ : (real * real) list) : (real * real) list =
              let
                fun walk (_, [], acc) = acc
                  | walk (k, (u, v) :: rest, acc) =
                      if k mod 4 <> 0 then walk (k + 1, rest, acc)
                      else
                        case unitDir (u, v) of
                          NONE => walk (k + 1, rest, acc)
                        | SOME (tx, ty) =>
                            let
                              val s1 = (u - ty * dSep, v + tx * dSep)
                              val s2 = (u + ty * dSep, v - tx * dSep)
                              val a1 = if inUnit s1 then s1 :: acc else acc
                              val a2 = if inUnit s2 then s2 :: a1 else a1
                            in
                              walk (k + 1, rest, a2)
                            end
              in
                walk (0, pts, backQ)
              end

            fun runQueue ([], []) = ()
              | runQueue ([], backQ) = runQueue (List.rev backQ, [])
              | runQueue ((su, sv) :: frontQ, backQ) =
                  if !lineIdR >= maxLines orelse !popsR >= maxQueuePops then ()
                  else (
                    popsR := !popsR + 1;
                    if not (inUnit (su, sv)) orelse isTooClose (su, sv, ~1, dSep * dSep * 0.85) then
                      runQueue (frontQ, backQ)
                    else
                      case unitDir (su, sv) of
                        NONE => runQueue (frontQ, backQ)
                      | SOME _ =>
                          let
                            val lid = !lineIdR + 1
                            val localOcc = IntTable.new 32
                            val () = insertLocal (localOcc, su, sv, 0)
                            val bwd = traceDir (localOcc, ~1.0, ~1, su, sv, lid, 250)
                            val fwd = List.rev (traceDir (localOcc, 1.0, 1, su, sv, lid, 250))
                            val full = bwd @ ((su, sv) :: fwd)
                          in
                            if hasAtLeastThree full then
                              let
                                val () = lineIdR := lid
                                val () = List.app (fn (u, v) => insertSample (u, v, lid)) full
                                val dataPts = List.map toData full
                                val vecPts = Vector.fromList dataPts
                                val nPts = Vector.length vecPts
                                val midIdx = nPts div 2
                                val arrows =
                                  if midIdx > 0 andalso midIdx < nPts then
                                    let
                                      val p0 = Vector.sub (vecPts, midIdx - 1)
                                      val p1 = Vector.sub (vecPts, midIdx)
                                    in
                                      [(p1, (#1 p1 - #1 p0, #2 p1 - #2 p0))]
                                    end
                                  else []
                                val () = acceptedR := {points = dataPts, arrows = arrows} :: !acceptedR
                                val backQ' = enqueueSeeds (full, backQ)
                              in
                                runQueue (frontQ, backQ')
                              end
                            else
                              runQueue (frontQ, backQ)
                          end
                  )
          in
            runQueue (initSeeds, []);
            List.rev (!acceptedR)
          end
      end

  (* ---- ODE Phase Portrait Integration ---- *)

  fun odePhaseTrajectories {
        xRange = (x0, x1),
        yRange = (y0, y1),
        initials : (real * real) list,
        tSpan = (t0, t1),
        odeOptions : Ode.options
      } (rhs2 : real * real -> real * real) : streamline list =
    if not (Real.isFinite t0) orelse not (Real.isFinite t1)
       orelse not (Real.isFinite x0) orelse not (Real.isFinite x1)
       orelse not (Real.isFinite y0) orelse not (Real.isFinite y1) then []
    else
      let
        val remStepsR = ref 100000
        val padX = Real.max (1.0, Real.abs (x1 - x0)) * 2.0
        val padY = Real.max (1.0, Real.abs (y1 - y0)) * 2.0
        val loX = Real.min (x0, x1) - padX
        val hiX = Real.max (x0, x1) + padX
        val loY = Real.min (y0, y1) - padY
        val hiY = Real.max (y0, y1) + padY

        fun inLoose (x, y) =
          Real.isFinite x andalso Real.isFinite y
          andalso x >= loX andalso x <= hiX andalso y >= loY andalso y <= hiY

        fun takeUpTo (0, _) = []
          | takeUpTo (_, []) = []
          | takeUpTo (k, x :: xs) = x :: takeUpTo (k - 1, xs)

        fun solveOne (ix0, iy0) : streamline option =
          if !remStepsR <= 0 orelse not (Real.isFinite ix0) orelse not (Real.isFinite iy0) then NONE
          else
            let
              val stepCap = Int.max (1, Int.min (!remStepsR, #maxSteps odeOptions))
              val cappedOpts : Ode.options = {
                method = #method odeOptions,
                rtol = #rtol odeOptions,
                atol = #atol odeOptions,
                minStep = #minStep odeOptions,
                maxStep = #maxStep odeOptions,
                initialStep = #initialStep odeOptions,
                maxSteps = stepCap
              }
              val sol = Ode.solveIvp cappedOpts {
                rhs = fn (_, yv) =>
                  let
                    val x = RealVector.sub (yv, 0)
                    val y = RealVector.sub (yv, 1)
                    val (dx, dy) = rhs2 (x, y) handle _ => (nan, nan)
                  in
                    RealVector.fromList [dx, dy]
                  end,
                t0 = t0,
                t1 = t1,
                y0 = RealVector.fromList [ix0, iy0]
              }
              val () = remStepsR := Int.max (0, !remStepsR - Int.max (1, #stepsTaken sol))
              val ts = #ts sol
              val nt = RealVector.length ts
            in
              if nt < 2 then NONE
              else
                let
                  val tEnd = RealVector.sub (ts, nt - 1)
                  val nSamp = Int.min (240, Int.max (nt, 96))
                  fun sampleI (k, acc) =
                    if k > nSamp then List.rev acc
                    else
                      let
                        val t = lerpSafe (t0, tEnd, Real.fromInt k / Real.fromInt nSamp)
                        val yv = #eval sol t handle _ => RealVector.fromList [nan, nan]
                        val px = RealVector.sub (yv, 0)
                        val py = RealVector.sub (yv, 1)
                      in
                        if inLoose (px, py) then sampleI (k + 1, (px, py) :: acc)
                        else List.rev acc
                      end
                  val pts = sampleI (0, [])
                in
                  if not (hasAtLeastTwo pts) then NONE
                  else
                    let
                      val pv = Vector.fromList pts
                      val len = Vector.length pv
                      val mid = len div 2
                      val p0 = Vector.sub (pv, Int.max (0, mid - 1))
                      val p1 = Vector.sub (pv, mid)
                    in
                      SOME {points = pts, arrows = [(p1, (#1 p1 - #1 p0, #2 p1 - #2 p0))]}
                    end
                end
            end
            handle _ => NONE
      in
        List.mapPartial solveOne (takeUpTo (200, initials))
      end

  (* ---- Perceptual Oklch Complex Domain Coloring ---- *)

  fun isInfReal (x : real) : bool =
    not (Real.isFinite x) andalso not (Real.isNan x)

  fun complexDomainColor (w : Complex.t, phaseContours : bool, modContours : bool) : Color.t =
    (* Per C99 Annex G, (Inf, NaN) and (NaN, Inf) are complex infinities (poles). *)
    if isInfReal (#re w) orelse isInfReal (#im w) then Color.white
    else if Complex.isNan w then Color.fromRgb8 (128, 128, 128)
    else if not (Complex.isFinite w) then Color.white
    else
      let
        val r = Complex.abs w
        val argRad = Complex.arg w
      in
        if not (Real.isFinite r) then Color.white
        else if not (Real.isFinite argRad) then Color.fromRgb8 (128, 128, 128)
        else
          let
            val h0 = argRad * (180.0 / Math.pi)
            val hueDeg = if h0 < 0.0 then h0 + 360.0 else h0
            val lBase =
              if r <= 1.0e~300 then 0.18
              else 0.18 + 0.68 * (2.0 / Math.pi) * Math.atan (Math.pow (r, 0.45))
            val lMod =
              if modContours andalso r > 1.0e~300 then
                let
                  val lg2 = Math.ln r / Math.ln 2.0
                  val frac = lg2 - Real.realFloor lg2
                in
                  lBase * (0.86 + 0.14 * frac)
                end
              else lBase
            val lFinal =
              if phaseContours andalso r > 1.0e~12 then
                let
                  val sector = argRad / (Math.pi / 6.0)
                  val frac = sector - Real.realFloor sector
                in
                  if frac < 0.05 orelse frac > 0.95 then lMod * 0.84 else lMod
                end
              else lMod
            val lClamped = Real.max (0.04, Real.min (0.97, lFinal))
            val dMid = Real.abs (2.0 * lClamped - 1.0)
            val chroma = 0.14 * (1.0 - 0.85 * Math.pow (dMid, 2.5))
          in
            Color.fromOklch {l = lClamped, c = Real.max (0.0, chroma), h = hueDeg, a = 1.0}
          end
      end

  fun renderComplexDomainImage {
        reRange = (re0, re1),
        imRange = (im0, im1),
        grid = (nx0, ny0),
        phaseContours : bool,
        modContours : bool
      } (f : Complex.t -> Complex.t) : Image.t =
    let
      val w = clampGrid nx0
      val h = clampGrid ny0
      val buf = Image.Buffer.create {
        width = w,
        height = h,
        layout = Image.Rgba8,
        colorSpace = Image.SRgb,
        alpha = Image.Unassociated
      }
      val rangesOk =
        Real.isFinite re0 andalso Real.isFinite re1
        andalso Real.isFinite im0 andalso Real.isFinite im1
      val denomX = Real.fromInt (Int.max (1, w - 1))
      val denomY = Real.fromInt (Int.max (1, h - 1))
      fun fillRow py =
        if py >= h then ()
        else
          let
            (* Top pixel py = 0 corresponds to im1, bottom pixel py = h-1 corresponds to im0 *)
            val im = lerpSafe (im1, im0, Real.fromInt py / denomY)
            fun fillCol px =
              if px >= w then ()
              else
                let
                  val re = lerpSafe (re0, re1, Real.fromInt px / denomX)
                  val fv =
                    if rangesOk then
                      (f (Complex.rect (re, im)) handle _ => Complex.rect (nan, nan))
                    else Complex.rect (nan, nan)
                  val c = complexDomainColor (fv, phaseContours, modContours)
                  val s8 = Color.toSrgb8 c
                in
                  Image.Buffer.setRgba8 (buf, px, py, (#r s8, #g s8, #b s8, 0w255));
                  fillCol (px + 1)
                end
          in
            fillCol 0;
            fillRow (py + 1)
          end
    in
      fillRow 0;
      Image.Buffer.snapshot buf
    end
end
