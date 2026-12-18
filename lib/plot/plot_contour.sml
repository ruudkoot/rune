(* Asymptotic-decider Marching Squares contours, filled isobands, inline
   contour label placement with path knockout, Jobard-Lefer evenly-spaced
   streamlines, ODE phase portrait builder, and perceptual Oklch complex
   domain coloring (docs/plans/lib/plot.md, M12-M13, D8). *)

structure PlotContour =
struct
  structure G2 = Geom2d

  val maxGridDim : int = 512
  val nan : real = 0.0 / 0.0

  fun clampGrid (n : int) : int = Int.max (2, Int.min (maxGridDim, n))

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

  fun evalGrid {xRange = (x0, x1), yRange = (y0, y1), grid = (nx0, ny0)}
               (f : real * real -> real) : grid2d =
    let
      val nx = clampGrid nx0
      val ny = clampGrid ny0
      val stride = nx + 1
      val total = stride * (ny + 1)
      val arr = Array.array (total, nan)
      val zMinR = ref (1.0 / 0.0)
      val zMaxR = ref (~1.0 / 0.0)
      val foundR = ref false
      val dx = (x1 - x0) / Real.fromInt nx
      val dy = (y1 - y0) / Real.fromInt ny
      fun fillY j =
        if j > ny then ()
        else
          let
            val y = y0 + Real.fromInt j * dy
            val rowOff = j * stride
            fun fillX i =
              if i > nx then ()
              else
                let
                  val x = x0 + Real.fromInt i * dx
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
      val () =
        if Real.isFinite x0 andalso Real.isFinite x1
           andalso Real.isFinite y0 andalso Real.isFinite y1 then
          fillY 0
        else ()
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
    let val d = b - a
    in
      if Real.abs d <= 1.0e~30 then 0.5
      else
        let val t = (level - a) / d
        in if t <= 0.0 then 0.0 else if t >= 1.0 then 1.0 else t end
    end

  (* Nielson-Hamann (1991) bilinear asymptotic decider value at saddle point. *)
  fun asymptoticDecider (f00 : real, f10 : real, f11 : real, f01 : real) : real =
    let
      val denom = f00 + f11 - f10 - f01
    in
      if Real.abs denom <= 1.0e~24 then
        0.25 * (f00 + f10 + f11 + f01)
      else
        (f00 * f11 - f10 * f01) / denom
    end

  (* Exact Marching Squares with Nielson-Hamann saddle disambiguation and O(E)
     edge-ID polyline stitching. Returns list of polylines in data coordinates. *)
  fun contourLines (g : grid2d, level : real) : (real * real) list list =
    if not (#hasFinite g) orelse not (Real.isFinite level) then []
    else
      let
        val nx = #nx g
        val ny = #ny g
        val x0 = #x0 g
        val y0 = #y0 g
        val dx = (#x1 g - x0) / Real.fromInt nx
        val dy = (#y1 g - y0) / Real.fromInt ny

        (* Unique integer edge IDs:
           Horizontal edges (ix in 0..nx-1, iy in 0..ny): 0 .. nx*(ny+1)-1
           Vertical edges   (ix in 0..nx, iy in 0..ny-1): hCount + iy*(nx+1) + ix *)
        val hCount = nx * (ny + 1)
        val vCount = (nx + 1) * ny
        val nEdges = hCount + vCount

        fun hEdge (ix, iy) = iy * nx + ix
        fun vEdge (ix, iy) = hCount + iy * (nx + 1) + ix

        val edgePos : (real * real) option Array.array = Array.array (nEdges, NONE)
        val adj : int list Array.array = Array.array (nEdges, [])
        val activeEdges = ref ([] : int list)

        fun setEdgePos (eid : int, p : real * real) =
          case Array.sub (edgePos, eid) of
            SOME _ => ()
          | NONE => (
              Array.update (edgePos, eid, SOME p);
              activeEdges := eid :: !activeEdges
            )

        fun addSeg (eA : int, pA : real * real, eB : int, pB : real * real) =
          if eA = eB then ()
          else (
            setEdgePos (eA, pA);
            setEdgePos (eB, pB);
            Array.update (adj, eA, eB :: Array.sub (adj, eA));
            Array.update (adj, eB, eA :: Array.sub (adj, eB))
          )

        fun scanY j =
          if j >= ny then ()
          else
            let
              val cy0 = y0 + Real.fromInt j * dy
              val cy1 = y0 + Real.fromInt (j + 1) * dy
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
                            val cx0 = x0 + Real.fromInt i * dx
                            val cx1 = x0 + Real.fromInt (i + 1) * dx
                            fun e0 () = (hEdge (i, j), (cx0 + interpT (f00, f10, level) * dx, cy0))
                            fun e1 () = (vEdge (i + 1, j), (cx1, cy0 + interpT (f10, f11, level) * dy))
                            fun e2 () = (hEdge (i, j + 1), (cx0 + interpT (f01, f11, level) * dx, cy1))
                            fun e3 () = (vEdge (i, j), (cx0, cy0 + interpT (f00, f01, level) * dy))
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
        val visited = Array.array (nEdges, false)
        val eList = List.rev (!activeEdges)

        fun posOf eid =
          case Array.sub (edgePos, eid) of
            SOME p => p
          | NONE => (0.0, 0.0)

        fun nextUnvisited (eid : int) : int option =
          let
            fun find [] = NONE
              | find (nb :: rest) =
                  if not (Array.sub (visited, nb)) then SOME nb else find rest
          in
            find (Array.sub (adj, eid))
          end

        fun walkChain (cur : int, acc : (real * real) list) : (real * real) list * int =
          (Array.update (visited, cur, true);
           case nextUnvisited cur of
             NONE => (List.rev acc, cur)
           | SOME nxt => walkChain (nxt, posOf nxt :: acc))

        (* First trace open chains starting at degree-1 endpoints *)
        val openChains =
          List.foldl (fn (eid, acc) =>
            if Array.sub (visited, eid) orelse List.length (Array.sub (adj, eid)) <> 1 then acc
            else
              let val (pts, _) = walkChain (eid, [posOf eid])
              in if List.length pts >= 2 then pts :: acc else acc end) [] eList

        (* Then trace closed loops from remaining unvisited degree-2 nodes *)
        val closedChains =
          List.foldl (fn (eid, acc) =>
            if Array.sub (visited, eid) then acc
            else
              let
                val pStart = posOf eid
                val (pts, lastId) = walkChain (eid, [pStart])
                val isClosed = List.exists (fn nb => nb = eid) (Array.sub (adj, lastId))
                val pts' = if isClosed andalso List.length pts >= 3 then pts @ [pStart] else pts
              in
                if List.length pts' >= 2 then pts' :: acc else acc
              end) openChains eList
      in
        List.rev closedChains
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
            in (x0 + t * (x1 - x0), y0 + t * (y1 - y0), thresh) end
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

  (* Extract watertight filled polygons for band [lo, hi] using 4 center-split
     triangles per cell with asymptotic-decider center value. *)
  fun filledBandPolygons (g : grid2d, lo : real, hi : real) : (real * real) list list =
    if not (#hasFinite g) then []
    else
      let
        val nx = #nx g
        val ny = #ny g
        val x0 = #x0 g
        val y0 = #y0 g
        val dx = (#x1 g - x0) / Real.fromInt nx
        val dy = (#y1 g - y0) / Real.fromInt ny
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
                  if List.length p2 >= 3 then
                    accR := List.map (fn (x, y, _) => (x, y)) p2 :: !accR
                  else ()
                end
          end

        fun scanY j =
          if j >= ny then ()
          else
            let
              val cy0 = y0 + Real.fromInt j * dy
              val cy1 = y0 + Real.fromInt (j + 1) * dy
              val cyc = 0.5 * (cy0 + cy1)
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
                        val minC = Real.min (Real.min (f00, f10), Real.min (f11, f01))
                        val maxC = Real.max (Real.max (f00, f10), Real.max (f11, f01))
                      in
                        if maxC < lo orelse minC > hi then ()
                        else
                          let
                            val cx0 = x0 + Real.fromInt i * dx
                            val cx1 = x0 + Real.fromInt (i + 1) * dx
                          in
                            if minC >= lo andalso maxC <= hi then
                              accR := [(cx0, cy0), (cx1, cy0), (cx1, cy1), (cx0, cy1)] :: !accR
                            else
                              let
                                val cxc = 0.5 * (cx0 + cx1)
                                val fc = asymptoticDecider (f00, f10, f11, f01)
                                val fc' =
                                  if Real.isFinite fc andalso fc >= minC andalso fc <= maxC then fc
                                  else 0.25 * (f00 + f10 + f11 + f01)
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
                          end
                      end
                    else ();
                    scanX (i + 1)
                  end
            in
              scanX 0;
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
      if n < 4 then ([polylinePt], NONE)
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
          if totalLen < minNeeded then ([polylinePt], NONE)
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
                            val n0 = G2.norm v0
                            val n1 = G2.norm v1
                            val curv =
                              if n0 < 1.0e~9 orelse n1 < 1.0e~9 then 10.0
                              else 1.0 - G2.dot (v0, v1) / (n0 * n1)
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
                      if rawDeg > 90.0 then rawDeg - 180.0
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
                              val t = if s1 <= s0 then 0.0 else (targetS - s0) / (s1 - s0)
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
                      List.filter (fn seg => List.length seg >= 2) [leftSeg, rightSeg]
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
        xRange = (x0, x1),
        yRange = (y0, y1),
        density : real
      } (vf : real * real -> real * real) : streamline list =
    if not (Real.isFinite x0) orelse not (Real.isFinite x1)
       orelse not (Real.isFinite y0) orelse not (Real.isFinite y1)
       orelse Real.abs (x1 - x0) <= 1.0e~30
       orelse Real.abs (y1 - y0) <= 1.0e~30 then []
    else
      let
        val dens =
          if not (Real.isFinite density) then 1.0
          else Real.max (0.3, Real.min (4.0, density))
        val dSep = 1.0 / (12.0 * dens)
        val dTest = 0.5 * dSep
        val dTestSq = dTest * dTest
        val ds = 0.25 * dSep
        val gridN = Int.max (4, Int.min (96, Real.ceil (1.0 / dSep)))
        val occ : (real * real * int) list Array.array = Array.array (gridN * gridN, [])

        val spanX = x1 - x0
        val spanY = y1 - y0
        fun toData (u, v) = (x0 + u * spanX, y0 + v * spanY)

        fun cellIdx (u : real, v : real) : int * int =
          let
            val ix = Int.max (0, Int.min (gridN - 1, Real.floor (u * Real.fromInt gridN)))
            val iy = Int.max (0, Int.min (gridN - 1, Real.floor (v * Real.fromInt gridN)))
          in (ix, iy) end

        fun inUnit (u : real, v : real) : bool =
          u >= 0.0 andalso u <= 1.0 andalso v >= 0.0 andalso v <= 1.0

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

        (* Normalized direction in unit [0, 1]^2 coordinates *)
        fun unitDir (u : real, v : real) : (real * real) option =
          let
            val (x, y) = toData (u, v)
            val (vx, vy) = vf (x, y) handle _ => (nan, nan)
          in
            if not (Real.isFinite vx) orelse not (Real.isFinite vy) then NONE
            else
              let
                val du = vx / spanX
                val dv = vy / spanY
                val mag = Math.sqrt (du * du + dv * dv)
              in
                if not (Real.isFinite mag) orelse mag < 1.0e~9 then NONE
                else SOME (du / mag, dv / mag)
              end
          end

        fun rk4Step (u : real, v : real, h : real) : (real * real) option =
          case unitDir (u, v) of
            NONE => NONE
          | SOME (k1x, k1y) =>
              (case unitDir (u + 0.5 * h * k1x, v + 0.5 * h * k1y) of
                 NONE => SOME (u + h * k1x, v + h * k1y)
               | SOME (k2x, k2y) =>
                   (case unitDir (u + 0.5 * h * k2x, v + 0.5 * h * k2y) of
                      NONE => SOME (u + h * k2x, v + h * k2y)
                    | SOME (k3x, k3y) =>
                        (case unitDir (u + h * k3x, v + h * k3y) of
                           NONE => SOME (u + h * k3x, v + h * k3y)
                         | SOME (k4x, k4y) =>
                             SOME (u + (h / 6.0) * (k1x + 2.0 * k2x + 2.0 * k3x + k4x),
                                   v + (h / 6.0) * (k1y + 2.0 * k2y + 2.0 * k3y + k4y)))))

        fun selfLoops (u : real, v : real, trail : (real * real) list, skip : int) : bool =
          case trail of
            [] => false
          | (pu, pv) :: rest =>
              if skip > 0 then selfLoops (u, v, rest, skip - 1)
              else
                let val du = u - pu; val dv = v - pv
                in
                  if du * du + dv * dv < dTestSq then true
                  else selfLoops (u, v, rest, 0)
                end

        fun traceDir (sign : real, u0 : real, v0 : real, lid : int, maxSteps : int)
                     : (real * real) list =
          let
            fun step (k, u, v, trail) =
              if k >= maxSteps then trail
              else
                case rk4Step (u, v, sign * ds) of
                  NONE => trail
                | SOME (nu, nv) =>
                    if not (inUnit (nu, nv)) then trail
                    else if isTooClose (nu, nv, lid, dTestSq) then trail
                    else if selfLoops (nu, nv, trail, 6) then trail
                    else step (k + 1, nu, nv, (nu, nv) :: trail)
          in
            step (0, u0, v0, [])
          end

        val maxLines = 300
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
              if !lineIdR >= maxLines then ()
              else if not (inUnit (su, sv)) orelse isTooClose (su, sv, ~1, dSep * dSep * 0.85) then
                runQueue (frontQ, backQ)
              else
                case unitDir (su, sv) of
                  NONE => runQueue (frontQ, backQ)
                | SOME _ =>
                    let
                      val lid = !lineIdR + 1
                      val bwd = traceDir (~1.0, su, sv, lid, 250)
                      val fwd = List.rev (traceDir (1.0, su, sv, lid, 250))
                      val full = bwd @ ((su, sv) :: fwd)
                    in
                      if List.length full >= 3 then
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
      in
        runQueue (initSeeds, []);
        List.rev (!acceptedR)
      end

  (* ---- ODE Phase Portrait Integration ---- *)

  fun odePhaseTrajectories {
        xRange = (x0, x1),
        yRange = (y0, y1),
        initials : (real * real) list,
        tSpan = (t0, t1),
        odeOptions : Ode.options
      } (rhs2 : real * real -> real * real) : streamline list =
    if not (Real.isFinite t0) orelse not (Real.isFinite t1) then []
    else
      let
        val cappedOpts : Ode.options = {
          method = #method odeOptions,
          rtol = #rtol odeOptions,
          atol = #atol odeOptions,
          minStep = #minStep odeOptions,
          maxStep = #maxStep odeOptions,
          initialStep = #initialStep odeOptions,
          maxSteps = Int.max (1, Int.min (100000, #maxSteps odeOptions))
        }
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
          if not (Real.isFinite ix0) orelse not (Real.isFinite iy0) then NONE
          else
            let
              val sol = Ode.solveIvp cappedOpts {
                rhs = fn (_, yv) =>
                  let
                    val x = Vector.sub (yv, 0)
                    val y = Vector.sub (yv, 1)
                    val (dx, dy) = rhs2 (x, y) handle _ => (nan, nan)
                  in
                    Vector.fromList [dx, dy]
                  end,
                t0 = t0,
                t1 = t1,
                y0 = Vector.fromList [ix0, iy0]
              }
              val ts = #ts sol
              val nt = Vector.length ts
            in
              if nt < 2 then NONE
              else
                let
                  val tEnd = Vector.sub (ts, nt - 1)
                  val nSamp = Int.min (240, Int.max (nt, 96))
                  fun sampleI (k, acc) =
                    if k > nSamp then List.rev acc
                    else
                      let
                        val t = t0 + Real.fromInt k * (tEnd - t0) / Real.fromInt nSamp
                        val yv = #eval sol t handle _ => Vector.fromList [nan, nan]
                        val px = Vector.sub (yv, 0)
                        val py = Vector.sub (yv, 1)
                      in
                        if inLoose (px, py) then sampleI (k + 1, (px, py) :: acc)
                        else List.rev acc
                      end
                  val pts = sampleI (0, [])
                in
                  if List.length pts < 2 then NONE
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
        val h0 = argRad * (180.0 / Math.pi)
        val hueDeg = if h0 < 0.0 then h0 + 360.0 else h0
        val lBase =
          if r <= 1.0e~300 then 0.18
          else 0.18 + 0.68 * (2.0 / Math.pi) * Math.atan (Math.pow (r, 0.45))
        val lMod =
          if modContours andalso r > 1.0e~300 then
            let
              val lg2 = Math.ln r / Math.ln 2.0
              val frac = lg2 - Real.fromInt (Real.floor lg2)
            in
              lBase * (0.86 + 0.14 * frac)
            end
          else lBase
        val lFinal =
          if phaseContours andalso r > 1.0e~12 then
            let
              val sector = argRad / (Math.pi / 6.0)
              val frac = sector - Real.fromInt (Real.floor sector)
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
      val denomX = Real.fromInt (Int.max (1, w - 1))
      val denomY = Real.fromInt (Int.max (1, h - 1))
      fun fillRow py =
        if py >= h then ()
        else
          let
            (* Top pixel py = 0 corresponds to im1, bottom pixel py = h-1 corresponds to im0 *)
            val im = im1 - (Real.fromInt py / denomY) * (im1 - im0)
            fun fillCol px =
              if px >= w then ()
              else
                let
                  val re = re0 + (Real.fromInt px / denomX) * (re1 - re0)
                  val z = Complex.rect (re, im)
                  val fv = f z handle _ => Complex.rect (nan, nan)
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
