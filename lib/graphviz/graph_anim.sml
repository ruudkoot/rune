(* Pure layout animation, easing curves, arc-length-resampled edge curve
   morphing, GraphDynamic temporal interpolation, Oklab style blending,
   and dirty-rect computation for DrawRaster.clipRectPx (M19).

   Implements: GRAPH_ANIM *)
structure GraphAnim :> GRAPH_ANIM =
struct
  structure G = Geom2d

  datatype easing =
      EaseLinear
    | EaseInOutQuad
    | EaseInOutCubic
    | EaseOutCubic
    | EaseInOutSine
    | EaseCustom of real -> real

  type morph_options = {
    easing : easing,
    colorSpace : ColorPalette.interp_space,
    edgeSamples : int,
    enterExitScale : real
  }

  val defaultMorph : morph_options = {
    easing = EaseInOutCubic,
    colorSpace = ColorPalette.InterpOklab,
    edgeSamples = 24,
    enterExitScale = 0.25
  }

  fun raiseInvalid (msg : string) : 'a =
    raise GraphError.GraphError {code = GraphError.InvalidArgument, message = msg}

  fun clamp01 (t : real) : real =
    if not (Real.isFinite t) then 0.0
    else if t <= 0.0 then 0.0
    else if t >= 1.0 then 1.0
    else t

  fun evalEasing (e : easing) (t0 : real) : real =
    let val t = clamp01 t0
    in
      case e of
        EaseLinear => t
      | EaseInOutQuad =>
          if t < 0.5 then 2.0 * t * t
          else 1.0 - 2.0 * (1.0 - t) * (1.0 - t)
      | EaseInOutCubic =>
          if t < 0.5 then 4.0 * t * t * t
          else
            let val u = ~2.0 * t + 2.0
            in 1.0 - 0.5 * u * u * u end
      | EaseOutCubic =>
          let val u = 1.0 - t
          in 1.0 - u * u * u end
      | EaseInOutSine =>
          0.5 * (1.0 - Math.cos (Math.pi * t))
      | EaseCustom f =>
          let val y = f t
          in if Real.isFinite y then y else t end
    end

  fun validateMorph (opts : morph_options) : unit =
    if #edgeSamples opts < 2 orelse #edgeSamples opts > 512 then
      raiseInvalid "GraphAnim: edgeSamples must be in [2, 512]"
    else if not (Real.isFinite (#enterExitScale opts))
            orelse #enterExitScale opts < 0.0
            orelse #enterExitScale opts > 1.0 then
      raiseInvalid "GraphAnim: enterExitScale must be finite in [0.0, 1.0]"
    else ()

  fun interpolateColor (space : ColorPalette.interp_space) (t : real) (c0 : Color.t, c1 : Color.t) : Color.t =
    ColorPalette.mix space (clamp01 t) (c0, c1)

  fun lerp (u : real, a : real, b : real) : real =
    a + u * (b - a)

  fun lerpAngleRad (u : real, a0 : real, a1 : real) : real =
    if not (Real.isFinite a0) orelse not (Real.isFinite a1) then 0.0
    else
      let
        val twoPi = 2.0 * Math.pi
        val diff0 = Real.rem (a1 - a0, twoPi)
        val diff =
          if diff0 > Math.pi then diff0 - twoPi
          else if diff0 < ~Math.pi then diff0 + twoPi
          else diff0
      in
        a0 + u * diff
      end

  fun lerpPt (u : real, p0 : G.point, p1 : G.point) : G.point =
    G.pt (lerp (u, #x p0, #x p1), lerp (u, #y p0, #y p1))

  fun lerpBox (u : real, b0 : G.box, b1 : G.box) : G.box = {
    minX = lerp (u, #minX b0, #minX b1),
    minY = lerp (u, #minY b0, #minY b1),
    maxX = lerp (u, #maxX b0, #maxX b1),
    maxY = lerp (u, #maxY b0, #maxY b1)
  }

  fun scaleBoxAround (center : G.point, s : real, b : G.box) : G.box =
    let
      val cx = #x center
      val cy = #y center
    in
      {
        minX = cx + s * (#minX b - cx),
        minY = cy + s * (#minY b - cy),
        maxX = cx + s * (#maxX b - cx),
        maxY = cy + s * (#maxY b - cy)
      }
    end

  (* Flatten segment list into polyline points and resample uniformly by arc length. *)
  fun resamplePath (k : int, segs : G.segment list) : G.point vector =
    case segs of
      [] => Vector.fromList []
    | s0 :: _ =>
        let
          val nSegs = List.length segs
          val subDiv = if nSegs <= 64 then 16 else if nSegs <= 512 then 4 else 1
          fun safePt (p : G.point, fallback : G.point) : G.point =
            if G.isFinitePoint p then p else fallback
          val start0 = safePt (G.segmentStart s0, G.origin)
          fun flattenSegs ([], _, acc) = List.rev acc
            | flattenSegs (seg :: rest, lastPt, acc) =
                if not (G.isFiniteSegment seg) then flattenSegs (rest, lastPt, acc)
                else
                  case seg of
                    G.SegLine (_, b) =>
                      let val p = safePt (b, lastPt)
                      in flattenSegs (rest, p, p :: acc) end
                  | _ =>
                      let
                        fun sampleSub (i, prev, a) =
                          if i > subDiv then (prev, a)
                          else
                            let
                              val t = Real.fromInt i / Real.fromInt subDiv
                              val p = safePt (G.evalSegment (seg, t), prev)
                            in
                              sampleSub (i + 1, p, p :: a)
                            end
                        val (last', acc') = sampleSub (1, lastPt, acc)
                      in
                        flattenSegs (rest, last', acc')
                      end
          val pts = flattenSegs (segs, start0, [start0])
          val arr = Array.fromList pts
          val m = Array.length arr
          val cum = Array.array (m, 0.0)
          fun buildCum (i, tot) =
            if i >= m then tot
            else
              let
                val d = G.dist (Array.sub (arr, i - 1), Array.sub (arr, i))
                val tot' = tot + (if Real.isFinite d andalso d >= 0.0 then d else 0.0)
              in
                Array.update (cum, i, tot');
                buildCum (i + 1, tot')
              end
          val totalLen = buildCum (1, 0.0)
          fun sampleAtTarget (target : real, idx : int) : G.point * int =
            if idx + 1 >= m then (Array.sub (arr, m - 1), idx)
            else if Array.sub (cum, idx + 1) >= target then
              let
                val c0 = Array.sub (cum, idx)
                val c1 = Array.sub (cum, idx + 1)
                val span = c1 - c0
                val alpha = if span <= 1.0e~12 orelse not (Real.isFinite span) then 0.0 else (target - c0) / span
              in
                (lerpPt (alpha, Array.sub (arr, idx), Array.sub (arr, idx + 1)), idx)
              end
            else
              sampleAtTarget (target, idx + 1)
        in
          if not (Real.isFinite totalLen) orelse totalLen <= 1.0e~12 then
            Vector.tabulate (k, fn _ => Array.sub (arr, 0))
          else
            let
              val idxR = ref 0
            in
              Vector.tabulate (k, fn j =>
                if j = 0 then Array.sub (arr, 0)
                else if j = k - 1 then Array.sub (arr, m - 1)
                else
                  let
                    val target = totalLen * (Real.fromInt j / Real.fromInt (k - 1))
                    val (p, nextIdx) = sampleAtTarget (target, !idxR)
                  in
                    idxR := nextIdx;
                    p
                  end)
            end
        end

  fun pointsToSegments (pts : G.point vector) : G.segment list =
    let
      val n = Vector.length pts
      fun loop (i, acc) =
        if i + 1 >= n then List.rev acc
        else
          let
            val p0 = Vector.sub (pts, i)
            val p1 = Vector.sub (pts, i + 1)
          in
            loop (i + 1, G.SegLine (p0, p1) :: acc)
          end
    in
      if n < 2 then [] else loop (0, [])
    end

  fun lerpPointLists (u : real, ps0 : G.point list, ps1 : G.point list) : G.point list =
    case (ps0, ps1) of
      ([], _) => []
    | (_, []) => []
    | _ =>
        let
          val a0 = Array.fromList ps0
          val a1 = Array.fromList ps1
          val n0 = Array.length a0
          val n1 = Array.length a1
          val n = Int.max (n0, n1)
          fun pick (a, len, i) =
            if len = 1 then Array.sub (a, 0)
            else
              let
                val pos = Real.fromInt i * Real.fromInt (len - 1) / Real.fromInt (Int.max (1, n - 1))
                val lo = Int.min (len - 1, Real.floor pos)
                val hi = Int.min (len - 1, lo + 1)
                val f = pos - Real.fromInt lo
              in
                lerpPt (f, Array.sub (a, lo), Array.sub (a, hi))
              end
        in
          List.tabulate (n, fn i => lerpPt (u, pick (a0, n0, i), pick (a1, n1, i)))
        end

  fun ownerKey (o1 : GraphGeom.label_owner) : int * int * string =
    case o1 of
      GraphGeom.LabelNode u => (0, u, "")
    | GraphGeom.LabelEdge e => (1, e, "")
    | GraphGeom.LabelPort (u, p) => (2, u, p)
    | GraphGeom.LabelCluster c => (3, c, "")

  fun cmpOwnerKey ((k1, id1, s1), (k2, id2, s2)) =
    case Int.compare (k1, k2) of
      EQUAL => (case Int.compare (id1, id2) of EQUAL => String.compare (s1, s2) | ord => ord)
    | ord => ord

  fun cmpPortKey ((u1, p1), (u2, p2)) =
    case Int.compare (u1, u2) of EQUAL => String.compare (p1, p2) | ord => ord

  fun mergeSorted (toKey : 'a -> 'k, cmpKey : 'k * 'k -> order,
                   v0 : 'a vector, v1 : 'a vector,
                   onBoth : 'a * 'a -> 'b option,
                   onLeft : 'a -> 'b option,
                   onRight : 'a -> 'b option) : 'b vector =
    let
      fun sortList v =
        ListSort.sort (fn (a, b) => cmpKey (toKey a, toKey b))
          (List.tabulate (Vector.length v, fn i => Vector.sub (v, i)))
      val s0 = sortList v0
      val s1 = sortList v1
      fun push (SOME x, acc) = x :: acc
        | push (NONE, acc) = acc
      fun walk ([], [], acc) = Vector.fromList (List.rev acc)
        | walk (x :: xs, [], acc) = walk (xs, [], push (onLeft x, acc))
        | walk ([], y :: ys, acc) = walk ([], ys, push (onRight y, acc))
        | walk (x :: xs, y :: ys, acc) =
            case cmpKey (toKey x, toKey y) of
              LESS => walk (xs, y :: ys, push (onLeft x, acc))
            | GREATER => walk (x :: xs, ys, push (onRight y, acc))
            | EQUAL => walk (xs, ys, push (onBoth (x, y), acc))
    in
      walk (s0, s1, [])
    end

  fun interpolateLayout (opts : morph_options) (t : real)
                        (l0 : GraphGeom.layout, l1 : GraphGeom.layout) : GraphGeom.layout =
    let
      val () = validateMorph opts
      val () =
        if Real.isFinite t then ()
        else raiseInvalid "GraphAnim.interpolateLayout: t must be finite"
    in
      if t <= 0.0 then l0
      else if t >= 1.0 then l1
      else
        let
          val u = clamp01 (evalEasing (#easing opts) t)
          val k = #edgeSamples opts
          val sMin = #enterExitScale opts
          val exitScale = 1.0 - (1.0 - sMin) * u
          val enterScale = sMin + (1.0 - sMin) * u

          val nodes = mergeSorted (
            fn n : GraphGeom.node_geom => #node n, Int.compare,
            #nodes l0, #nodes l1,
            fn (n0, n1) => SOME {
              node = #node n0,
              box = lerpBox (u, #box n0, #box n1),
              center = lerpPt (u, #center n0, #center n1),
              shape = if u < 0.5 then #shape n0 else #shape n1
            },
            fn n0 => SOME {
              node = #node n0,
              box = scaleBoxAround (#center n0, exitScale, #box n0),
              center = #center n0,
              shape = #shape n0
            },
            fn n1 => SOME {
              node = #node n1,
              box = scaleBoxAround (#center n1, enterScale, #box n1),
              center = #center n1,
              shape = #shape n1
            })

          val nodeCenterMap = Vector.foldl (fn (ng : GraphGeom.node_geom, m) =>
            IntMap.insert (m, #node ng, #center ng)) IntMap.empty nodes

          val ports = mergeSorted (
            fn p : GraphGeom.port_geom => (#node p, #port p), cmpPortKey,
            #ports l0, #ports l1,
            fn (p0, p1) => SOME {
              node = #node p0,
              port = #port p0,
              side = if u < 0.5 then #side p0 else #side p1,
              pos = lerpPt (u, #pos p0, #pos p1)
            },
            fn p0 =>
              let val c = Option.getOpt (IntMap.find (nodeCenterMap, #node p0), #pos p0)
              in SOME {
                node = #node p0, port = #port p0, side = #side p0,
                pos = lerpPt (u, #pos p0, lerpPt (sMin, c, #pos p0))
              } end,
            fn p1 =>
              let val c = Option.getOpt (IntMap.find (nodeCenterMap, #node p1), #pos p1)
              in SOME {
                node = #node p1, port = #port p1, side = #side p1,
                pos = lerpPt (u, lerpPt (sMin, c, #pos p1), #pos p1)
              } end)

          val clusters = mergeSorted (
            fn c : GraphGeom.cluster_geom => #cluster c, Int.compare,
            #clusters l0, #clusters l1,
            fn (c0, c1) => SOME {
              cluster = #cluster c0,
              box = lerpBox (u, #box c0, #box c1),
              labelPos =
                case (#labelPos c0, #labelPos c1) of
                  (SOME a, SOME b) => SOME (lerpPt (u, a, b))
                | (SOME a, NONE) => if u < 0.5 then SOME a else NONE
                | (NONE, SOME b) => if u >= 0.5 then SOME b else NONE
                | (NONE, NONE) => NONE
            },
            fn c0 => SOME {
              cluster = #cluster c0,
              box = scaleBoxAround (G.boxCenter (#box c0), exitScale, #box c0),
              labelPos = #labelPos c0
            },
            fn c1 => SOME {
              cluster = #cluster c1,
              box = scaleBoxAround (G.boxCenter (#box c1), enterScale, #box c1),
              labelPos = #labelPos c1
            })

          fun shrinkEdge (e : GraphGeom.edge_geom, s : real) : GraphGeom.edge_geom =
            case #segments e of
              [] => e
            | _ =>
                let
                  val pts = resamplePath (k, #segments e)
                  val n = Vector.length pts
                  val mid =
                    if n = 0 then G.origin
                    else Vector.sub (pts, n div 2)
                  val pts' = Vector.map (fn p => lerpPt (s, mid, p)) pts
                in
                  {
                    edge = #edge e,
                    segments = pointsToSegments pts',
                    bendPoints = List.map (fn p => lerpPt (s, mid, p)) (#bendPoints e),
                    junctionPoints = List.map (fn p => lerpPt (s, mid, p)) (#junctionPoints e),
                    srcPort = #srcPort e,
                    dstPort = #dstPort e
                  }
                end

          val edges = mergeSorted (
            fn e : GraphGeom.edge_geom => #edge e, Int.compare,
            #edges l0, #edges l1,
            fn (e0, e1) =>
              let
                val segs =
                  case (#segments e0, #segments e1) of
                    ([], []) => []
                  | ([], s1) => s1
                  | (s0, []) => s0
                  | (s0, s1) =>
                      let
                        val p0 = resamplePath (k, s0)
                        val p1 = resamplePath (k, s1)
                        val pm = Vector.tabulate (k, fn i =>
                          lerpPt (u, Vector.sub (p0, i), Vector.sub (p1, i)))
                      in
                        pointsToSegments pm
                      end
              in
                SOME {
                  edge = #edge e0,
                  segments = segs,
                  bendPoints = lerpPointLists (u, #bendPoints e0, #bendPoints e1),
                  junctionPoints = lerpPointLists (u, #junctionPoints e0, #junctionPoints e1),
                  srcPort = if u < 0.5 then #srcPort e0 else #srcPort e1,
                  dstPort = if u < 0.5 then #dstPort e0 else #dstPort e1
                }
              end,
            fn e0 => SOME (shrinkEdge (e0, exitScale)),
            fn e1 => SOME (shrinkEdge (e1, enterScale)))

          val labels = mergeSorted (
            fn l : GraphGeom.label_geom => ownerKey (#owner l), cmpOwnerKey,
            #labels l0, #labels l1,
            fn (lb0, lb1) =>
              let
                val fp =
                  case (#followPath lb0, #followPath lb1) of
                    (SOME s0, SOME s1) =>
                      if List.null s0 orelse List.null s1 then NONE
                      else
                        let
                          val p0 = resamplePath (k, s0)
                          val p1 = resamplePath (k, s1)
                          val pm = Vector.tabulate (k, fn i =>
                            lerpPt (u, Vector.sub (p0, i), Vector.sub (p1, i)))
                        in
                          SOME (pointsToSegments pm)
                        end
                  | _ => if u < 0.5 then #followPath lb0 else #followPath lb1
              in
                SOME {
                  owner = #owner lb0,
                  text = if u < 0.5 then #text lb0 else #text lb1,
                  box = lerpBox (u, #box lb0, #box lb1),
                  anchor = lerpPt (u, #anchor lb0, #anchor lb1),
                  angleRad = lerpAngleRad (u, #angleRad lb0, #angleRad lb1),
                  followPath = fp
                }
              end,
            fn lb0 => SOME {
              owner = #owner lb0,
              text = #text lb0,
              box = scaleBoxAround (#anchor lb0, exitScale, #box lb0),
              anchor = #anchor lb0,
              angleRad = #angleRad lb0,
              followPath = #followPath lb0
            },
            fn lb1 => SOME {
              owner = #owner lb1,
              text = #text lb1,
              box = scaleBoxAround (#anchor lb1, enterScale, #box lb1),
              anchor = #anchor lb1,
              angleRad = #angleRad lb1,
              followPath = #followPath lb1
            })
        in
          GraphGeom.makeLayout {
            nodes = nodes,
            ports = ports,
            clusters = clusters,
            edges = edges,
            labels = labels
          }
        end
    end

  fun eventTime ev =
    case ev of
      GraphDynamic.AddNode {time, ...} => time
    | GraphDynamic.DelNode {time, ...} => time
    | GraphDynamic.AddEdge {time, ...} => time
    | GraphDynamic.DelEdge {time, ...} => time
    | GraphDynamic.SetWeight {time, ...} => time

  fun uniqueSortedTimes (dyn : ('n, 'e) GraphDynamic.t) : real list =
    let
      val evTimes = List.map eventTime (GraphDynamic.events dyn)
      val allTimes =
        case GraphDynamic.timeBounds dyn of
          SOME (t0, t1) => t0 :: t1 :: evTimes
        | NONE => evTimes
      val finite = List.filter Real.isFinite allTimes
      val sorted = ListSort.sort Real.compare finite
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: xs, []) = dedup (xs, [x])
        | dedup (x :: xs, y :: ys) =
            if Real.abs (x - y) <= 1.0e~12 then dedup (xs, y :: ys)
            else dedup (xs, x :: y :: ys)
    in
      dedup (sorted, [])
    end

  fun interpolateDynamic (opts : morph_options) (t : real)
                         (dyn : ('n, 'e) GraphDynamic.t,
                          layoutAt : real -> GraphGeom.layout) : GraphGeom.layout =
    let
      val () = validateMorph opts
      val () =
        if Real.isFinite t then ()
        else raiseInvalid "GraphAnim.interpolateDynamic: t must be finite"
      val ts = uniqueSortedTimes dyn
      fun findBracket [] = layoutAt t
        | findBracket [t0] = layoutAt t0
        | findBracket (t0 :: t1 :: rest) =
            if t <= t0 then layoutAt t0
            else if t <= t1 then
              if Real.abs (t - t0) <= 1.0e~12 then layoutAt t0
              else if Real.abs (t1 - t) <= 1.0e~12 then layoutAt t1
              else
                let
                  val span = t1 - t0
                  val alpha =
                    if Real.isFinite span andalso span > 0.0 andalso Real.isFinite (t - t0) then
                      clamp01 ((t - t0) / span)
                    else
                      let val halfSpan = 0.5 * t1 - 0.5 * t0
                      in
                        if Real.isFinite halfSpan andalso halfSpan > 0.0 then
                          clamp01 ((0.5 * t - 0.5 * t0) / halfSpan)
                        else 0.5
                      end
                in
                  interpolateLayout opts alpha (layoutAt t0, layoutAt t1)
                end
            else
              case rest of
                [] => layoutAt t1
              | _ => findBracket (t1 :: rest)
    in
      findBracket ts
    end

  fun layoutDiff (l0 : GraphGeom.layout, l1 : GraphGeom.layout) : G.bbox =
    GraphGeom.layoutDiff (l0, l1)

  fun dirtyRectPx {dpi : real, padPt : real, widthPt : real, heightPt : real}
                  (l0 : GraphGeom.layout, l1 : GraphGeom.layout) : DrawRaster.rect_px option =
    if not (Real.isFinite dpi) orelse dpi <= 0.0
       orelse not (Real.isFinite padPt) orelse padPt < 0.0
       orelse not (Real.isFinite widthPt) orelse widthPt <= 0.0
       orelse not (Real.isFinite heightPt) orelse heightPt <= 0.0 then
      NONE
    else
      let
        val scalePx = dpi / 72.0
        val maxWf = widthPt * scalePx
        val maxHf = heightPt * scalePx
      in
        if not (Real.isFinite maxWf) orelse not (Real.isFinite maxHf)
           orelse maxWf > 1.0e8 orelse maxHf > 1.0e8 then
          NONE
        else
          case layoutDiff (l0, l1) of
            G.EmptyBox => NONE
          | G.Box b =>
              if not (Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
                      andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)) then
                NONE
              else
                let
                  val x0 = Real.max (0.0, Real.min (widthPt, #minX b - padPt))
                  val y0 = Real.max (0.0, Real.min (heightPt, #minY b - padPt))
                  val x1 = Real.max (0.0, Real.min (widthPt, #maxX b + padPt))
                  val y1 = Real.max (0.0, Real.min (heightPt, #maxY b + padPt))
                  val px0 = Real.floor (x0 * scalePx)
                  val py0 = Real.floor (y0 * scalePx)
                  val px1 = Real.ceil (x1 * scalePx)
                  val py1 = Real.ceil (y1 * scalePx)
                  val maxW = Real.ceil maxWf
                  val maxH = Real.ceil maxHf
                  val rx = Int.max (0, Int.min (maxW, px0))
                  val ry = Int.max (0, Int.min (maxH, py0))
                  val rw = Int.max (0, Int.min (maxW, px1) - rx)
                  val rh = Int.max (0, Int.min (maxH, py1) - ry)
                in
                  if rw <= 0 orelse rh <= 0 then NONE
                  else SOME {x = rx, y = ry, width = rw, height = rh}
                end
      end

  fun renderOneFrame (opts : morph_options, book : FontBook.t, theme : GraphTheme.t,
                      wPt : real, hPt : real,
                      in0 : IntSet.set, in1 : IntSet.set,
                      ein0 : IntSet.set, ein1 : IntSet.set,
                      u : real, lay : GraphGeom.layout) : Draw.scene =
    let
      val margin = 16.0
      val inner = {
        minX = margin,
        minY = margin,
        maxX = Real.max (margin + 10.0, wPt - margin),
        maxY = Real.max (margin + 10.0, hPt - margin)
      }
      val fitted = GraphGeom.fitToBox (inner, {marginPt = 0.0, preserveAspect = true}) lay
      val cSpace = #colorSpace opts
      fun alphaFor (present0 : bool, present1 : bool) : real =
        if present0 andalso present1 then 1.0
        else if present0 then 1.0 - u
        else u
      fun blendBg (a : real, c : Color.t) : Color.t =
        interpolateColor cSpace a (#background (#base theme), c)

      val clusSty : DrawPath.stroke_style = {
        widthPt = #clusterStrokeWidthPt theme,
        cap = DrawPath.CapRound, join = DrawPath.JoinRound,
        dash = #clusterDash theme, dashOffset = 0.0
      }
      val clusterNodes = Vector.foldr (fn (cg : GraphGeom.cluster_geom, acc) =>
        Draw.FillAndStroke {
          contours = DrawPath.roundedRect (#box cg, #clusterCornerRadiusPt theme, #clusterCornerRadiusPt theme),
          rule = Draw.NonZero,
          fill = Draw.Solid (#clusterFill theme),
          style = clusSty,
          stroke = Draw.Solid (#clusterStroke theme)
        } :: acc) [] (#clusters fitted)

      val edgeSty : DrawPath.stroke_style = {
        widthPt = #edgeWidthPt theme,
        cap = DrawPath.CapRound, join = DrawPath.JoinRound,
        dash = #edgeDash theme, dashOffset = 0.0
      }
      val edgeNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        let
          val a = alphaFor (IntSet.member (ein0, #edge eg), IntSet.member (ein1, #edge eg))
          val col = blendBg (a, #edgeStroke theme)
          val segs = #segments eg
          val strokeN =
            if List.null segs then Draw.Empty
            else Draw.Stroke {contours = [segs], style = edgeSty, paint = Draw.Solid col}
          val jns = List.map (fn jp =>
            Draw.Fill {contours = DrawPath.circle (jp, 2.2), rule = Draw.NonZero, paint = Draw.Solid col})
            (#junctionPoints eg)
        in
          strokeN :: (jns @ acc)
        end) [] (#edges fitted)

      val nodeSty : DrawPath.stroke_style = {
        widthPt = #nodeStrokeWidthPt theme,
        cap = DrawPath.CapRound, join = DrawPath.JoinRound,
        dash = [], dashOffset = 0.0
      }
      val nodeNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        let
          val a = alphaFor (IntSet.member (in0, #node ng), IntSet.member (in1, #node ng))
          val fillC = blendBg (a, #nodeFill theme)
          val strokeC = blendBg (a, #nodeStroke theme)
        in
          GraphShape.render {
            shape = #shape ng,
            box = #box ng,
            fill = SOME (Draw.Solid fillC),
            stroke = SOME (Draw.Solid strokeC),
            strokeStyle = nodeSty
          } :: acc
        end) [] (#nodes fitted)

      val portNodes = Vector.foldr (fn (pg : GraphGeom.port_geom, acc) =>
        Draw.FillAndStroke {
          contours = DrawPath.circle (#pos pg, 0.5 * #portSizePt theme),
          rule = Draw.NonZero,
          fill = Draw.Solid (#portFill theme),
          style = {widthPt = 0.6, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
          stroke = Draw.Solid (#portStroke theme)
        } :: acc) [] (#ports fitted)

      val labelNodes = Vector.foldr (fn (lg : GraphGeom.label_geom, acc) =>
        let
          val sz =
            case #owner lg of
              GraphGeom.LabelNode _ => #labelSizePt theme
            | GraphGeom.LabelPort _ => #edgeLabelSizePt theme
            | _ => #edgeLabelSizePt theme
          val col =
            case #owner lg of
              GraphGeom.LabelNode _ => #labelColor theme
            | _ => #edgeLabelColor theme
        in
          GraphLabel.renderLabel {
            book = book,
            typeface = #typeface (#base theme),
            fontSizePt = sz,
            paint = Draw.Solid col,
            haloColor = #labelHaloColor theme,
            haloWidthPt = 1.4,
            label = lg
          } :: acc
        end) [] (#labels fitted)
    in
      {
        widthPt = wPt,
        heightPt = hPt,
        background = SOME (#background (#base theme)),
        root = Draw.Group (clusterNodes @ edgeNodes @ nodeNodes @ portNodes @ labelNodes)
      }
    end

  fun renderMorphFrames {frames, morph, book, theme, sizePt, from, to} : Draw.scene vector =
    let
      val () = validateMorph morph
      val () =
        if frames < 1 orelse frames > 10000 then
          raiseInvalid "GraphAnim.renderMorphFrames: frames must be in [1, 10000]"
        else ()
      val (wPt, hPt) =
        case sizePt of
          SOME (w, h) =>
            if Real.isFinite w andalso w > 0.0 andalso Real.isFinite h andalso h > 0.0 then (w, h)
            else raiseInvalid "GraphAnim.renderMorphFrames: sizePt must be positive and finite"
        | NONE =>
            let
              val fw = if Real.isFinite (#widthPt from) then #widthPt from else 0.0
              val tw = if Real.isFinite (#widthPt to) then #widthPt to else 0.0
              val fh = if Real.isFinite (#heightPt from) then #heightPt from else 0.0
              val th = if Real.isFinite (#heightPt to) then #heightPt to else 0.0
            in
              (Real.max (120.0, Real.max (fw, tw) + 32.0),
               Real.max (90.0, Real.max (fh, th) + 32.0))
            end
      val in0 = Vector.foldl (fn (n : GraphGeom.node_geom, s) => IntSet.add (s, #node n)) IntSet.empty (#nodes from)
      val in1 = Vector.foldl (fn (n : GraphGeom.node_geom, s) => IntSet.add (s, #node n)) IntSet.empty (#nodes to)
      val ein0 = Vector.foldl (fn (e : GraphGeom.edge_geom, s) => IntSet.add (s, #edge e)) IntSet.empty (#edges from)
      val ein1 = Vector.foldl (fn (e : GraphGeom.edge_geom, s) => IntSet.add (s, #edge e)) IntSet.empty (#edges to)
    in
      Vector.tabulate (frames, fn i =>
        let
          val t =
            if frames = 1 then 1.0
            else Real.fromInt i / Real.fromInt (frames - 1)
          val u = clamp01 (evalEasing (#easing morph) t)
          val lay = interpolateLayout morph t (from, to)
        in
          renderOneFrame (morph, book, theme, wPt, hPt, in0, in1, ein0, ein1, u, lay)
        end)
    end

  fun renderMorphFramesWith {frames, morph, render, from, to} : Draw.scene vector =
    let
      val () = validateMorph morph
      val () =
        if frames < 1 orelse frames > 10000 then
          raiseInvalid "GraphAnim.renderMorphFramesWith: frames must be in [1, 10000]"
        else ()
    in
      Vector.tabulate (frames, fn i =>
        let
          val t =
            if frames = 1 then 1.0
            else Real.fromInt i / Real.fromInt (frames - 1)
          val lay = interpolateLayout morph t (from, to)
        in
          render (t, lay)
        end)
    end
end
