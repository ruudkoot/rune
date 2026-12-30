(* Edge routing, self-loop, parallel-fan, visibility polyline, funnel spline,
   orthogonal channel/bus, octilinear routing, and Holten/FDEB edge bundling.

   Implements: GRAPH_ROUTE *)
structure GraphRoute :> GRAPH_ROUTE =
struct
  structure G = Geom2d

  datatype mode =
      RouteStraight
    | RouteCurved
    | RouteParallelFan
    | RouteSelfLoop
    | RouteVisibility
    | RouteFunnelSpline
    | RouteOrthoChannel
    | RouteOrthoBus
    | RouteOctilinear

  type curved_options = {
    inAngleDeg : real option,
    outAngleDeg : real option,
    bendLeftDeg : real option,
    bendRightDeg : real option,
    looseness : real
  }

  type self_loop_options = {
    compass : GraphPort.compass option,
    angleDeg : real option,
    radiusPt : real,
    spreadDeg : real
  }

  type options = {
    mode : mode,
    curved : curved_options,
    edgeCurve : Graph.edge_id -> curved_options option,
    selfLoop : self_loop_options,
    edgeSelfLoop : Graph.edge_id -> self_loop_options option,
    fanSpacingPt : real,
    obstaclePaddingPt : real,
    portStubPt : real,
    bendPenaltyPt : real,
    crossingPenaltyPt : real,
    splineTension : real,
    clipEndpoints : bool,
    edgePorts : Graph.edge_id -> (GraphPort.port_id option * GraphPort.port_id option) option,
    limits : GraphVizLimits.limits
  }

  type holten_options = {
    beta : real,
    samples : int,
    clusterCenterOverride : (GraphHierarchy.cluster_id * G.point) list
  }

  type fdeb_options = {
    cycles : int,
    initialSteps : int,
    stepSize : real,
    compatibilityThreshold : real,
    springConstant : real,
    initialSubdivisions : int
  }

  val defaultCurved : curved_options = {
    inAngleDeg = NONE,
    outAngleDeg = NONE,
    bendLeftDeg = SOME 20.0,
    bendRightDeg = NONE,
    looseness = 1.0
  }

  val defaultSelfLoop : self_loop_options = {
    compass = SOME GraphPort.CompassNE,
    angleDeg = NONE,
    radiusPt = 24.0,
    spreadDeg = 42.0
  }

  val defaultOptions : options = {
    mode = RouteFunnelSpline,
    curved = defaultCurved,
    edgeCurve = fn _ => NONE,
    selfLoop = defaultSelfLoop,
    edgeSelfLoop = fn _ => NONE,
    fanSpacingPt = 14.0,
    obstaclePaddingPt = 6.0,
    portStubPt = 10.0,
    bendPenaltyPt = 18.0,
    crossingPenaltyPt = 40.0,
    splineTension = 0.85,
    clipEndpoints = true,
    edgePorts = fn _ => NONE,
    limits = GraphVizLimits.defaultLimits
  }

  fun withMode (m : mode) (opts : options) : options = {
    mode = m,
    curved = #curved opts,
    edgeCurve = #edgeCurve opts,
    selfLoop = #selfLoop opts,
    edgeSelfLoop = #edgeSelfLoop opts,
    fanSpacingPt = #fanSpacingPt opts,
    obstaclePaddingPt = #obstaclePaddingPt opts,
    portStubPt = #portStubPt opts,
    bendPenaltyPt = #bendPenaltyPt opts,
    crossingPenaltyPt = #crossingPenaltyPt opts,
    splineTension = #splineTension opts,
    clipEndpoints = #clipEndpoints opts,
    edgePorts = #edgePorts opts,
    limits = #limits opts
  }

  val defaultHolten : holten_options = {
    beta = 0.85,
    samples = 24,
    clusterCenterOverride = []
  }

  val defaultFdeb : fdeb_options = {
    cycles = 5,
    initialSteps = 32,
    stepSize = 0.04,
    compatibilityThreshold = 0.6,
    springConstant = 0.1,
    initialSubdivisions = 1
  }

  (* ---- Validation and small helpers ---- *)

  fun raiseInvalid (msg : string) : 'a =
    raise GraphError.GraphError {code = GraphError.InvalidArgument, message = msg}

  fun checkFiniteNonNeg (name : string, x : real) : unit =
    if Real.isFinite x andalso x >= 0.0 then ()
    else raiseInvalid ("GraphRoute: invalid " ^ name)

  fun validateOptions (opts : options) : unit =
    (GraphVizLimits.validate (#limits opts);
     checkFiniteNonNeg ("fanSpacingPt", #fanSpacingPt opts);
     checkFiniteNonNeg ("obstaclePaddingPt", #obstaclePaddingPt opts);
     checkFiniteNonNeg ("portStubPt", #portStubPt opts);
     checkFiniteNonNeg ("bendPenaltyPt", #bendPenaltyPt opts);
     checkFiniteNonNeg ("crossingPenaltyPt", #crossingPenaltyPt opts);
     checkFiniteNonNeg ("splineTension", #splineTension opts);
     checkFiniteNonNeg ("looseness", #looseness (#curved opts));
     checkFiniteNonNeg ("radiusPt", #radiusPt (#selfLoop opts));
     checkFiniteNonNeg ("spreadDeg", #spreadDeg (#selfLoop opts)))

  fun safeRealCompare (a : real, b : real) : order =
    if Real.isNan a then (if Real.isNan b then EQUAL else GREATER)
    else if Real.isNan b then LESS
    else Real.compare (a, b)

  fun isFiniteBox (b : G.box) : bool =
    Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
    andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)

  fun degToRad (d : real) : real = d * (Math.pi / 180.0)

  fun normBox (b : G.box) : G.box =
    if not (isFiniteBox b) then {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0}
    else {
      minX = Real.min (#minX b, #maxX b),
      minY = Real.min (#minY b, #maxY b),
      maxX = Real.max (#minX b, #maxX b),
      maxY = Real.max (#minY b, #maxY b)
    }

  fun segBBox (p0 : G.point, p1 : G.point) : G.box = {
    minX = Real.min (#x p0, #x p1),
    minY = Real.min (#y p0, #y p1),
    maxX = Real.max (#x p0, #x p1),
    maxY = Real.max (#y p0, #y p1)
  }

  type box_index = {
    vec : (Graph.node_id * G.box) vector,
    rt : Geom2dSpatial.rtree
  }

  fun buildBoxIndex (nodeBoxes : (Graph.node_id * G.box) list) : box_index =
    let
      val v = Vector.fromList nodeBoxes
      val entries = Vector.fromList (Vector.foldri (fn (i, (_, bx), acc) =>
        if isFiniteBox bx then (i, bx) :: acc else acc) [] v)
    in
      {vec = v, rt = Geom2dSpatial.bulkLoadRtree entries}
    end

  fun ptsClose (a : G.point, b : G.point, eps : real) : bool =
    Real.abs (#x a - #x b) <= eps andalso Real.abs (#y a - #y b) <= eps

  fun dedupPts ([] : G.point list, eps : real) : G.point list = []
    | dedupPts (p :: rest, eps) =
        let
          fun go (prev, [], acc) = List.rev acc
            | go (prev, q :: qs, acc) =
                if ptsClose (prev, q, eps) then go (prev, qs, acc)
                else go (q, qs, q :: acc)
        in
          go (p, rest, [p])
        end

  fun polyToLines (pts : G.point list) : G.segment list =
    let
      val clean = dedupPts (pts, 1.0e~6)
      fun build (a :: (rest as (b :: _)), acc) = build (rest, G.SegLine (a, b) :: acc)
        | build (_, acc) = List.rev acc
    in
      case clean of
        [] => []
      | [p] => if G.isFinitePoint p then [G.SegLine (p, p)] else []
      | _ => build (clean, [])
    end

  fun simplifyCollinear (pts : G.point list) : G.point list =
    let
      val clean = dedupPts (pts, 1.0e~5)
      fun walk (a :: b :: c :: rest, acc) =
            let
              val v1 = G.subPt (b, a)
              val v2 = G.subPt (c, b)
              val n1 = G.norm v1
              val n2 = G.norm v2
            in
              if n1 <= 1.0e~6 orelse n2 <= 1.0e~6 then
                walk (a :: c :: rest, acc)
              else
                let
                  val cr = Real.abs (G.cross (v1, v2)) / (n1 * n2)
                  val dt = G.dot (v1, v2)
                in
                  if cr <= 1.0e~5 andalso dt >= 0.0 then walk (a :: c :: rest, acc)
                  else walk (b :: c :: rest, b :: acc)
                end
            end
        | walk ([a, b], acc) = List.rev (b :: acc)
        | walk ([a], acc) = List.rev acc
        | walk ([], acc) = List.rev acc
    in
      case clean of
        [] => []
      | [a] => [a]
      | a :: rest => walk (a :: rest, [a])
    end

  fun interiorPoints (pts : G.point list) : G.point list =
    case pts of
      _ :: (_ :: _ :: _) => List.take (List.tl pts, List.length pts - 2)
    | _ => []

  fun boxContainsStrict (b0 : G.box, p : G.point, eps : real) : bool =
    let val b = normBox b0
    in
      #x p > #minX b + eps andalso #x p < #maxX b - eps
      andalso #y p > #minY b + eps andalso #y p < #maxY b - eps
    end

  fun segIntersectsBoxInterior (b0 : G.box, p0 : G.point, p1 : G.point) : bool =
    if not (isFiniteBox b0 andalso G.isFinitePoint p0 andalso G.isFinitePoint p1) then false
    else
      let
        val b = normBox b0
        val w = #maxX b - #minX b
        val h = #maxY b - #minY b
      in
        if not (Real.isFinite w andalso Real.isFinite h) orelse w <= 2.0e~4 orelse h <= 2.0e~4 then false
        else
          let
            val inner = G.padBox (~1.0e~4) b
            val dx = #x p1 - #x p0
            val dy = #y p1 - #y p0
            fun clip (p, q, t0, t1) =
              if Real.== (p, 0.0) then if q < 0.0 then NONE else SOME (t0, t1)
              else
                let val r = q / p
                in
                  if p < 0.0 then if r > t1 then NONE else SOME (Real.max (t0, r), t1)
                  else if r < t0 then NONE else SOME (t0, Real.min (t1, r))
                end
          in
            case clip (~dx, #x p0 - #minX inner, 0.0, 1.0) of
              NONE => false
            | SOME (t0, t1) =>
                (case clip (dx, #maxX inner - #x p0, t0, t1) of
                   NONE => false
                 | SOME (t0, t1) =>
                     (case clip (~dy, #y p0 - #minY inner, t0, t1) of
                        NONE => false
                      | SOME (t0, t1) =>
                          (case clip (dy, #maxY inner - #y p0, t0, t1) of
                             NONE => false
                           | SOME (t0, t1) => t1 - t0 > 1.0e~6)))
          end
      end

  fun clearOfBoxes (bIdx : box_index, srcId : Graph.node_id, dstId : Graph.node_id,
                    p0 : G.point, p1 : G.point) : bool =
    if not (G.isFinitePoint p0 andalso G.isFinitePoint p1) then true
    else
      let
        val hits = Geom2dSpatial.queryRtreeBox (#rt bIdx, segBBox (p0, p1))
        val vec = #vec bIdx
      in
        not (List.exists (fn i =>
          let val (nid, bx) = Vector.sub (vec, i)
          in nid <> srcId andalso nid <> dstId andalso segIntersectsBoxInterior (bx, p0, p1) end) hits)
      end

  fun selectCorridorBoxes (bIdx : box_index, srcId : Graph.node_id, dstId : Graph.node_id,
                           sPt : G.point, tPt : G.point, padPt : real) : (Graph.node_id * G.box) list =
    let
      val vec = #vec bIdx
      val nAll = Vector.length vec
    in
      if nAll <= 48 then
        Vector.foldr (fn (item as (nid, _), acc) =>
          if nid = srcId orelse nid = dstId then acc else item :: acc) [] vec
      else if not (G.isFinitePoint sPt andalso G.isFinitePoint tPt) then []
      else
        let
          val d = G.dist (sPt, tPt)
          val margin = Real.max (80.0, 0.5 * (if Real.isFinite d then d else 0.0) + 4.0 * Real.max (4.0, padPt))
          val qBox = G.padBox margin (segBBox (sPt, tPt))
          val hits = Geom2dSpatial.queryRtreeBox (#rt bIdx, qBox)
          val cands = List.mapPartial (fn i =>
            let val (nid, bx) = Vector.sub (vec, i)
            in
              if nid = srcId orelse nid = dstId then NONE
              else
                let val ctr = G.boxCenter bx
                    val dist2 = G.pointToSegDistSq (ctr, sPt, tPt)
                in SOME ((nid, bx), if Real.isFinite dist2 then dist2 else Real.posInf) end
            end) hits
          val sorted = ListSort.sort (fn ((_, d1), (_, d2)) => safeRealCompare (d1, d2)) cands
          fun take48 (_, [], acc) = List.rev acc
            | take48 (0, _, acc) = List.rev acc
            | take48 (k, (item, _) :: rest, acc) = take48 (k - 1, rest, item :: acc)
        in
          take48 (48, sorted, [])
        end
    end

  (* ---- Endpoint clipping and port lookup ---- *)

  fun clipStartSeg (ng : GraphGeom.node_geom, seg : G.segment) : G.segment =
    let
      val c = #center ng
      val sh = #shape ng
      val bx = normBox (#box ng)
      fun clipFrom (dirTarget : G.point) : G.point =
        let val d = G.subPt (dirTarget, c)
        in
          if G.norm d <= 1.0e~9 then c
          else getOpt (GraphShape.clipRay {shape = sh, box = bx, origin = c, dir = d}, c)
        end
    in
      case seg of
        G.SegLine (p0, p1) =>
          let val p0' = clipFrom p1
          in G.SegLine (p0', p1) end
      | G.SegQuad (p0, p1, p2) =>
          let
            val dirPt = if ptsClose (p0, p1, 1.0e~6) then p2 else p1
            val p0' = clipFrom dirPt
          in
            G.SegQuad (p0', p1, p2)
          end
      | G.SegCubic (p0, p1, p2, p3) =>
          let
            val dirPt =
              if not (ptsClose (p0, p1, 1.0e~6)) then p1
              else if not (ptsClose (p0, p2, 1.0e~6)) then p2
              else p3
            val p0' = clipFrom dirPt
          in
            G.SegCubic (p0', p1, p2, p3)
          end
      | G.SegArc _ => seg
    end

  fun clipEndSeg (ng : GraphGeom.node_geom, seg : G.segment) : G.segment =
    let
      val c = #center ng
      val sh = #shape ng
      val bx = normBox (#box ng)
      fun clipFrom (dirTarget : G.point) : G.point =
        let val d = G.subPt (dirTarget, c)
        in
          if G.norm d <= 1.0e~9 then c
          else getOpt (GraphShape.clipRay {shape = sh, box = bx, origin = c, dir = d}, c)
        end
    in
      case seg of
        G.SegLine (p0, p1) =>
          let val p1' = clipFrom p0
          in G.SegLine (p0, p1') end
      | G.SegQuad (p0, p1, p2) =>
          let
            val dirPt = if ptsClose (p2, p1, 1.0e~6) then p0 else p1
            val p2' = clipFrom dirPt
          in
            G.SegQuad (p0, p1, p2')
          end
      | G.SegCubic (p0, p1, p2, p3) =>
          let
            val dirPt =
              if not (ptsClose (p3, p2, 1.0e~6)) then p2
              else if not (ptsClose (p3, p1, 1.0e~6)) then p1
              else p0
            val p3' = clipFrom dirPt
          in
            G.SegCubic (p0, p1, p2, p3')
          end
      | G.SegArc _ => seg
    end

  fun replaceStartPt (seg : G.segment, p0' : G.point) : G.segment =
    case seg of
      G.SegLine (_, p1) => G.SegLine (p0', p1)
    | G.SegQuad (_, p1, p2) => G.SegQuad (p0', p1, p2)
    | G.SegCubic (_, p1, p2, p3) => G.SegCubic (p0', p1, p2, p3)
    | G.SegArc a =>
        G.SegArc {
          from = p0', rx = #rx a, ry = #ry a,
          xAxisRotationDeg = #xAxisRotationDeg a,
          largeArc = #largeArc a, sweep = #sweep a, to = #to a
        }

  fun replaceEndPt (seg : G.segment, p1' : G.point) : G.segment =
    case seg of
      G.SegLine (p0, _) => G.SegLine (p0, p1')
    | G.SegQuad (p0, p1, _) => G.SegQuad (p0, p1, p1')
    | G.SegCubic (p0, p1, p2, _) => G.SegCubic (p0, p1, p2, p1')
    | G.SegArc a =>
        G.SegArc {
          from = #from a, rx = #rx a, ry = #ry a,
          xAxisRotationDeg = #xAxisRotationDeg a,
          largeArc = #largeArc a, sweep = #sweep a, to = p1'
        }

  fun clipEdgeEndpoints {src, dst, srcPort, dstPort, segments} : G.segment list =
    case segments of
      [] => []
    | [s] =>
        let
          val s1 =
            case srcPort of
              SOME p => replaceStartPt (s, p)
            | NONE => clipStartSeg (src, s)
          val s2 =
            case dstPort of
              SOME p => replaceEndPt (s1, p)
            | NONE => clipEndSeg (dst, s1)
        in
          [s2]
        end
    | s :: rest =>
        let
          val s1 =
            case srcPort of
              SOME p => replaceStartPt (s, p)
            | NONE => clipStartSeg (src, s)
          val revRest = List.rev rest
          val last = List.hd revRest
          val last' =
            case dstPort of
              SOME p => replaceEndPt (last, p)
            | NONE => clipEndSeg (dst, last)
        in
          s1 :: List.rev (last' :: List.tl revRest)
        end

  (* ---- Self-loop router ---- *)

  fun routeSelfLoop {edge, node : GraphGeom.node_geom, portPos, portId, slotIndex, slotCount, loopOpts : self_loop_options}
      : GraphGeom.edge_geom =
    let
      val c = if G.isFinitePoint (#center node) then #center node else G.origin
      val bx = normBox (#box node)
      val baseAngle =
        case #angleDeg loopOpts of
          SOME a => if Real.isFinite a then degToRad a else ~(Math.pi / 4.0)
        | NONE =>
            (case #compass loopOpts of
               SOME comp =>
                 let val v = GraphPort.compassDir comp
                 in if G.normSq v > 1.0e~9 then Math.atan2 (#dy v, #dx v) else ~(Math.pi / 4.0) end
             | NONE => ~(Math.pi / 4.0))
      val spreadDeg0 = if Real.isFinite (#spreadDeg loopOpts) then #spreadDeg loopOpts else 42.0
      val spread = degToRad (Real.max (12.0, Real.min (120.0, spreadDeg0)))
      val sCount = Int.max (1, slotCount)
      val sIdx = Int.max (0, slotIndex)
      val fanAngOffset =
        if sCount <= 1 then 0.0
        else (Real.fromInt sIdx - 0.5 * Real.fromInt (sCount - 1)) * (0.65 * spread)
      val theta = baseAngle + fanAngOffset
      val radiusScale = 1.0 + 0.18 * Real.fromInt (sIdx div 2)
      val radBase = if Real.isFinite (#radiusPt loopOpts) andalso #radiusPt loopOpts > 0.0 then #radiusPt loopOpts else 24.0
      val rad = Real.max (12.0, radBase * radiusScale)
      val ang1 = theta - 0.5 * spread
      val ang2 = theta + 0.5 * spread
      val d1 = G.vec (Math.cos ang1, Math.sin ang1)
      val d2 = G.vec (Math.cos ang2, Math.sin ang2)
      val dMid = G.vec (Math.cos theta, Math.sin theta)
      val (p0, p3) =
        case portPos of
          SOME pp => (pp, pp)
        | NONE =>
            let
              val q0 = getOpt (GraphShape.clipRay {shape = #shape node, box = bx, origin = c, dir = d1},
                               G.addVec (c, G.scaleVec (10.0, d1)))
              val q3 = getOpt (GraphShape.clipRay {shape = #shape node, box = bx, origin = c, dir = d2},
                               G.addVec (c, G.scaleVec (10.0, d2)))
            in
              (q0, q3)
            end
      val pMidBase =
        case portPos of
          SOME pp => pp
        | NONE => getOpt (GraphShape.clipRay {shape = #shape node, box = bx, origin = c, dir = dMid}, c)
      val apex = G.addVec (pMidBase, G.scaleVec (rad, dMid))
      val tanMid = G.vec (~(#dy dMid), #dx dMid)
      val lobeW = 0.52 * rad * Math.sin (0.5 * spread + 0.35)
      val c1 = G.addVec (p0, G.scaleVec (0.72 * rad, d1))
      val c2 = G.subVec (apex, G.scaleVec (lobeW, tanMid))
      val c3 = G.addVec (apex, G.scaleVec (lobeW, tanMid))
      val c4 = G.addVec (p3, G.scaleVec (0.72 * rad, d2))
    in
      {
        edge = edge,
        segments = [G.SegCubic (p0, c1, c2, apex), G.SegCubic (apex, c3, c4, p3)],
        bendPoints = [c1, apex, c4],
        junctionPoints = [],
        srcPort = portId,
        dstPort = portId
      }
    end

  (* ---- Curved & Parallel-fan edge helpers ---- *)

  fun routeStraightEdge (eid : Graph.edge_id, src : GraphGeom.node_geom, dst : GraphGeom.node_geom,
                         srcPortId, dstPortId, srcPortPt, dstPortPt, clip : bool) : GraphGeom.edge_geom =
    let
      val p0 = getOpt (srcPortPt, #center src)
      val p1 = getOpt (dstPortPt, #center dst)
      val seg0 = G.SegLine (p0, p1)
      val segs =
        if clip then clipEdgeEndpoints {src = src, dst = dst, srcPort = srcPortPt, dstPort = dstPortPt, segments = [seg0]}
        else [seg0]
    in
      {
        edge = eid,
        segments = segs,
        bendPoints = [],
        junctionPoints = [],
        srcPort = srcPortId,
        dstPort = dstPortId
      }
    end

  fun routeCurvedEdge (eid : Graph.edge_id, src : GraphGeom.node_geom, dst : GraphGeom.node_geom,
                       srcPortId, dstPortId, srcPortPt, dstPortPt, clip : bool,
                       co : curved_options) : GraphGeom.edge_geom =
    let
      val c0 = getOpt (srcPortPt, #center src)
      val c1 = getOpt (dstPortPt, #center dst)
      val chord = G.subPt (c1, c0)
      val chordLen = G.norm chord
    in
      if not (Real.isFinite chordLen) orelse chordLen <= 1.0e~6 then
        routeStraightEdge (eid, src, dst, srcPortId, dstPortId, srcPortPt, dstPortPt, clip)
      else
        let
          val theta = Math.atan2 (#dy chord, #dx chord)
          val bendAngle =
            case #bendLeftDeg co of
              SOME b => if Real.isFinite b then SOME (~(degToRad b)) else NONE
            | NONE =>
                (case #bendRightDeg co of
                   SOME b => if Real.isFinite b then SOME (degToRad b) else NONE
                 | NONE => NONE)
          val outAng =
            case #outAngleDeg co of
              SOME a => if Real.isFinite a then degToRad a else theta
            | NONE =>
                (case bendAngle of
                   SOME ba => theta + ba
                 | NONE => theta)
          val inAng =
            case #inAngleDeg co of
              SOME a => if Real.isFinite a then degToRad a else theta + Math.pi
            | NONE =>
                (case bendAngle of
                   SOME ba => theta + Math.pi - ba
                 | NONE => theta + Math.pi)
          val outDir = G.vec (Math.cos outAng, Math.sin outAng)
          val inDir = G.vec (Math.cos inAng, Math.sin inAng)
          val p0 =
            case srcPortPt of
              SOME pp => pp
            | NONE =>
                if clip then
                  getOpt (GraphShape.clipRay {shape = #shape src, box = normBox (#box src), origin = #center src, dir = outDir}, c0)
                else c0
          val p3 =
            case dstPortPt of
              SOME pp => pp
            | NONE =>
                if clip then
                  getOpt (GraphShape.clipRay {shape = #shape dst, box = normBox (#box dst), origin = #center dst, dir = inDir}, c1)
                else c1
          val span = Real.max (10.0, G.dist (p0, p3))
          val loosen0 = if Real.isFinite (#looseness co) then #looseness co else 1.0
          val loosen = Real.max (0.0, Real.min (10.0, loosen0))
          val hLen = loosen * 0.36 * span
          val p1 = G.addVec (p0, G.scaleVec (hLen, outDir))
          val p2 = G.addVec (p3, G.scaleVec (hLen, inDir))
        in
          {
            edge = eid,
            segments = [G.SegCubic (p0, p1, p2, p3)],
            bendPoints = [p1, p2],
            junctionPoints = [],
            srcPort = srcPortId,
            dstPort = dstPortId
          }
        end
    end

  fun routeFanEdge (eid : Graph.edge_id, src : GraphGeom.node_geom, dst : GraphGeom.node_geom,
                    srcPortId, dstPortId, srcPortPt, dstPortPt, clip : bool,
                    slotIdx : int, slotCount : int, fanSpacingPt : real) : GraphGeom.edge_geom =
    if slotCount <= 1 then
      routeStraightEdge (eid, src, dst, srcPortId, dstPortId, srcPortPt, dstPortPt, clip)
    else
      let
        val offset = (Real.fromInt slotIdx - 0.5 * Real.fromInt (slotCount - 1)) * fanSpacingPt
      in
        if Real.abs offset <= 1.0e~6 then
          routeStraightEdge (eid, src, dst, srcPortId, dstPortId, srcPortPt, dstPortPt, clip)
        else
          let
            val c0 = getOpt (srcPortPt, #center src)
            val c1 = getOpt (dstPortPt, #center dst)
            val (canonA, canonB) =
              if #node src <= #node dst then (#center src, #center dst)
              else (#center dst, #center src)
            val dCanon = G.subPt (canonB, canonA)
            val uCanon =
              if G.norm dCanon > 1.0e~9 then G.normalize dCanon else G.vec (1.0, 0.0)
            val nVec = G.vec (~(#dy uCanon), #dx uCanon)
            val mid0 = G.lerpPt 0.5 (c0, c1)
            val midPeak = G.addVec (mid0, G.scaleVec (offset, nVec))
            val p0 =
              case srcPortPt of
                SOME pp => pp
              | NONE =>
                  if clip then
                    let val d = G.subPt (midPeak, #center src)
                    in
                      if G.norm d > 1.0e~9 then
                        getOpt (GraphShape.clipRay {shape = #shape src, box = normBox (#box src), origin = #center src, dir = d}, c0)
                      else c0
                    end
                  else c0
            val p3 =
              case dstPortPt of
                SOME pp => pp
              | NONE =>
                  if clip then
                    let val d = G.subPt (midPeak, #center dst)
                    in
                      if G.norm d > 1.0e~9 then
                        getOpt (GraphShape.clipRay {shape = #shape dst, box = normBox (#box dst), origin = #center dst, dir = d}, c1)
                      else c1
                    end
                  else c1
            val midChord = G.lerpPt 0.5 (p0, p3)
            val ctrl = G.addVec (midChord, G.scaleVec (2.0 * offset, nVec))
            val (q0, q1, q2, q3) = G.quadToCubic (p0, ctrl, p3)
          in
            {
              edge = eid,
              segments = [G.SegCubic (q0, q1, q2, q3)],
              bendPoints = [G.addVec (midChord, G.scaleVec (offset, nVec))],
              junctionPoints = [],
              srcPort = srcPortId,
              dstPort = dstPortId
            }
          end
      end

  (* ---- Visibility graph & Dijkstra shortest path ---- *)

  fun boxCorners (b0 : G.box) : G.point vector =
    let val b = normBox b0
    in
      Vector.fromList [
        G.pt (#minX b, #minY b),
        G.pt (#maxX b, #minY b),
        G.pt (#maxX b, #maxY b),
        G.pt (#minX b, #maxY b)
      ]
    end

  fun exitPointOutsideBox (ng : GraphGeom.node_geom, portPt : G.point option,
                           portSide : GraphPort.port_side option,
                           toward : G.point, stepPt : real) : G.point =
    let
      val c = #center ng
      val bx = normBox (#box ng)
      val d = G.subPt (toward, c)
      val dir = if G.norm d > 1.0e~9 then G.normalize d else G.vec (1.0, 0.0)
      val pSurf =
        case portPt of
          SOME pp => pp
        | NONE =>
            getOpt (GraphShape.clipRay {shape = #shape ng, box = bx, origin = c, dir = dir}, c)
      val outDir =
        case portSide of
          SOME side =>
            let val n = GraphPort.sideNormal side
            in if G.norm n > 1.0e~9 then n else dir end
        | NONE => dir
    in
      G.addVec (pSurf, G.scaleVec (stepPt, outDir))
    end

  fun dijkstraVisibility (n : int, adj : (int * real) list array, src : int, dst : int) : int list option =
    let
      val dist = Array.array (n, Real.posInf)
      val prev = Array.array (n, ~1)
      val visited = Array.array (n, false)
      val pq = PriorityQueue.new (fn ((d1 : real, i1 : int), (d2 : real, i2 : int)) =>
        case safeRealCompare (d1, d2) of EQUAL => Int.compare (i1, i2) | ord => ord)
      val () = Array.update (dist, src, 0.0)
      val () = PriorityQueue.push (pq, (0.0, src))
      fun loop () =
        case PriorityQueue.pop pq of
          NONE => ()
        | SOME (du, u) =>
            if u = dst then ()
            else if Array.sub (visited, u) then loop ()
            else
              (Array.update (visited, u, true);
               List.app (fn (v, w) =>
                 let val nd = du + w
                 in
                   if nd < Array.sub (dist, v) then
                     (Array.update (dist, v, nd);
                      Array.update (prev, v, u);
                      PriorityQueue.push (pq, (nd, v)))
                   else ()
                 end) (Array.sub (adj, u));
               loop ())
      val () = loop ()
    in
      if not (Real.isFinite (Array.sub (dist, dst))) then NONE
      else
        let
          fun rebuild (u, acc) =
            if u = src then src :: acc
            else if u < 0 then []
            else rebuild (Array.sub (prev, u), u :: acc)
        in
          SOME (rebuild (dst, []))
        end
    end

  fun visibilityShortestPolyline (bIdx : box_index,
                                  srcId : Graph.node_id, dstId : Graph.node_id,
                                  sPt : G.point, tPt : G.point, padPt : real) : G.point list =
    if not (G.isFinitePoint sPt andalso G.isFinitePoint tPt)
       orelse clearOfBoxes (bIdx, srcId, dstId, sPt, tPt) then [sPt, tPt]
    else
      let
        val pad = Real.max (1.5, padPt)
        val localBoxes = selectCorridorBoxes (bIdx, srcId, dstId, sPt, tPt, padPt)
        val obstacles = List.foldr (fn ((_, bx), acc) =>
          let
            val pbx = G.padBox pad (normBox bx)
          in
            (* Avoid enclosing terminals so visibility stays open. *)
            if boxContainsStrict (pbx, sPt, 0.05) orelse boxContainsStrict (pbx, tPt, 0.05) then
              let val rawBx = normBox bx
              in
                if boxContainsStrict (rawBx, sPt, 0.01) orelse boxContainsStrict (rawBx, tPt, 0.01) then acc
                else boxCorners (G.padBox 0.5 rawBx) :: acc
              end
            else boxCorners pbx :: acc
          end) [] localBoxes
      in
        if List.null obstacles then [sPt, tPt]
        else
          let
            val vg = Geom2dMesh.visibilityGraph {
              obstacles = Vector.fromList obstacles,
              terminals = Vector.fromList [sPt, tPt]
            }
            val n = Vector.length (#nodes vg)
            val adj = Array.array (n, [] : (int * real) list)
            val () = Vector.app (fn (u, v, w) =>
              if Real.isFinite w andalso w >= 0.0 then
                (Array.update (adj, u, (v, w) :: Array.sub (adj, u));
                 Array.update (adj, v, (u, w) :: Array.sub (adj, v)))
              else ()) (#edges vg)
          in
            case dijkstraVisibility (n, adj, 0, 1) of
              SOME idxs => List.map (fn i => Vector.sub (#nodes vg, i)) idxs
            | NONE => [sPt, tPt]
          end
      end

  (* ---- Triangulated-channel funnel spline router ---- *)

  fun triPoints (pts : G.point vector, (a, b, c) : int * int * int) : G.point * G.point * G.point =
    (Vector.sub (pts, a), Vector.sub (pts, b), Vector.sub (pts, c))

  fun pointInTriangle (p : G.point, a : G.point, b : G.point, c : G.point) : bool =
    let
      val o1 = Geom2dMesh.orient2d (a, b, p)
      val o2 = Geom2dMesh.orient2d (b, c, p)
      val o3 = Geom2dMesh.orient2d (c, a, p)
      val hasNeg = o1 < ~1.0e~7 orelse o2 < ~1.0e~7 orelse o3 < ~1.0e~7
      val hasPos = o1 > 1.0e~7 orelse o2 > 1.0e~7 orelse o3 > 1.0e~7
    in
      not (hasNeg andalso hasPos)
    end

  fun triCentroid (a : G.point, b : G.point, c : G.point) : G.point =
    G.pt ((#x a + #x b + #x c) / 3.0, (#y a + #y b + #y c) / 3.0)

  fun edgeKey (i : int, j : int) : int * int =
    if i < j then (i, j) else (j, i)

  fun funnelPolyline (bIdx : box_index,
                      srcId : Graph.node_id, dstId : Graph.node_id,
                      sPt : G.point, tPt : G.point, padPt : real) : G.point list =
    if not (G.isFinitePoint sPt andalso G.isFinitePoint tPt)
       orelse clearOfBoxes (bIdx, srcId, dstId, sPt, tPt) then [sPt, tPt]
    else
      let
        val pad = Real.max (1.5, padPt)
        val localBoxes = selectCorridorBoxes (bIdx, srcId, dstId, sPt, tPt, padPt)
        val activeBoxes = List.foldr (fn ((nid, bx), acc) =>
          let val pbx = G.padBox pad (normBox bx)
          in
            if boxContainsStrict (pbx, sPt, 0.05) orelse boxContainsStrict (pbx, tPt, 0.05) then
              let val rbx = normBox bx
              in
                if boxContainsStrict (rbx, sPt, 0.01) orelse boxContainsStrict (rbx, tPt, 0.01) then acc
                else (nid, G.padBox 0.5 rbx) :: acc
              end
            else (nid, pbx) :: acc
          end) [] localBoxes
      in
        if List.null activeBoxes then [sPt, tPt]
        else
          let
            val bb0 = List.foldl (fn ((_, bx), acc) => G.unionBBox (acc, G.Box bx))
                        (G.expandBBox (G.pointBBox sPt, tPt)) activeBoxes
            val frameBox =
              case bb0 of
                G.Box b => G.padBox (24.0 + pad) b
              | G.EmptyBox => {minX = ~50.0, minY = ~50.0, maxX = 50.0, maxY = 50.0}
            val framePts = [
              G.pt (#minX frameBox, #minY frameBox),
              G.pt (#maxX frameBox, #minY frameBox),
              G.pt (#maxX frameBox, #maxY frameBox),
              G.pt (#minX frameBox, #maxY frameBox)
            ]
            val obsPts = List.concat (List.map (fn (_, bx) =>
              let
                val mx = 0.5 * (#minX bx + #maxX bx)
                val my = 0.5 * (#minY bx + #maxY bx)
              in
                [
                  G.pt (#minX bx, #minY bx),
                  G.pt (mx, #minY bx),
                  G.pt (#maxX bx, #minY bx),
                  G.pt (#maxX bx, my),
                  G.pt (#maxX bx, #maxY bx),
                  G.pt (mx, #maxY bx),
                  G.pt (#minX bx, #maxY bx),
                  G.pt (#minX bx, my)
                ]
              end) activeBoxes)
            val allPts = Vector.fromList (sPt :: tPt :: framePts @ obsPts)
            val del = Geom2dMesh.delaunay allPts
            val pts = #points del
            val tris = #triangles del
            val nTri = Vector.length tris
          in
            if nTri = 0 then
              visibilityShortestPolyline (bIdx, srcId, dstId, sPt, tPt, padPt)
            else
              let
                fun segClear (a, b) =
                  not (List.exists (fn (_, bx) => segIntersectsBoxInterior (bx, a, b)) activeBoxes)
                fun ptFree p =
                  not (List.exists (fn (_, bx) => boxContainsStrict (bx, p, 1.0e~4)) activeBoxes)
                val triFree = Array.tabulate (nTri, fn ti =>
                  let
                    val (a, b, c) = triPoints (pts, Vector.sub (tris, ti))
                    val cent = triCentroid (a, b, c)
                  in
                    ptFree cent andalso segClear (a, b) andalso segClear (b, c) andalso segClear (c, a)
                  end)
                val triCenters = Vector.tabulate (nTri, fn ti =>
                  let val (a, b, c) = triPoints (pts, Vector.sub (tris, ti))
                  in triCentroid (a, b, c) end)

                (* Build edge -> triangle list map for dual adjacency. *)
                val edgeMap = ref ([] : ((int * int) * int * (int * int)) list)
                val () = Vector.appi (fn (ti, (i, j, k)) =>
                  if Array.sub (triFree, ti) then
                    (edgeMap := (edgeKey (i, j), ti, (i, j)) :: !edgeMap;
                     edgeMap := (edgeKey (j, k), ti, (j, k)) :: !edgeMap;
                     edgeMap := (edgeKey (k, i), ti, (k, i)) :: !edgeMap)
                  else ()) tris
                val sortedEdges = ListSort.sort (fn ((k1, _, _), (k2, _, _)) =>
                  case Int.compare (#1 k1, #1 k2) of EQUAL => Int.compare (#2 k1, #2 k2) | ord => ord) (!edgeMap)

                val adj = Array.array (nTri, [] : (int * int * int * real) list)
                fun pairEdges [] = ()
                  | pairEdges [_] = ()
                  | pairEdges ((k1, t1, (ea, eb)) :: (rest as ((k2, t2, _) :: _))) =
                      if k1 = k2 andalso t1 <> t2 then
                        let
                          val pa = Vector.sub (pts, ea)
                          val pb = Vector.sub (pts, eb)
                        in
                          if segClear (pa, pb) then
                            let val w = G.dist (Vector.sub (triCenters, t1), Vector.sub (triCenters, t2))
                            in
                              if Real.isFinite w then
                                (Array.update (adj, t1, (t2, ea, eb, w) :: Array.sub (adj, t1));
                                 Array.update (adj, t2, (t1, ea, eb, w) :: Array.sub (adj, t2)))
                              else ()
                            end
                          else ();
                          pairEdges rest
                        end
                      else pairEdges rest
                val () = pairEdges sortedEdges

                fun findBestTri (target : G.point) : int option =
                  let
                    fun loop (i, bestIn, bestAny, bestDist) =
                      if i >= nTri then
                        case bestIn of SOME t => SOME t | NONE => bestAny
                      else if not (Array.sub (triFree, i)) then
                        loop (i + 1, bestIn, bestAny, bestDist)
                      else
                        let
                          val (a, b, c) = triPoints (pts, Vector.sub (tris, i))
                          val inTri = pointInTriangle (target, a, b, c)
                          val d = G.dist (Vector.sub (triCenters, i), target)
                          val bestIn' = if inTri then SOME i else bestIn
                          val (bestAny', bestDist') =
                            if d < bestDist then (SOME i, d) else (bestAny, bestDist)
                        in
                          loop (i + 1, bestIn', bestAny', bestDist')
                        end
                  in
                    loop (0, NONE, NONE, Real.posInf)
                  end
              in
                case (findBestTri sPt, findBestTri tPt) of
                  (SOME tStart, SOME tGoal) =>
                    if tStart = tGoal then
                      if segClear (sPt, tPt) then [sPt, tPt]
                      else visibilityShortestPolyline (bIdx, srcId, dstId, sPt, tPt, padPt)
                    else
                      let
                        val dist = Array.array (nTri, Real.posInf)
                        val prev = Array.array (nTri, (~1, ~1, ~1))
                        val vis = Array.array (nTri, false)
                        val pq = PriorityQueue.new (fn ((d1 : real, i1 : int), (d2 : real, i2 : int)) =>
                          case safeRealCompare (d1, d2) of EQUAL => Int.compare (i1, i2) | ord => ord)
                        val () = Array.update (dist, tStart, 0.0)
                        val () = PriorityQueue.push (pq, (0.0, tStart))
                        fun dijk () =
                          case PriorityQueue.pop pq of
                            NONE => ()
                          | SOME (du, u) =>
                              if u = tGoal then ()
                              else if Array.sub (vis, u) then dijk ()
                              else
                                (Array.update (vis, u, true);
                                 List.app (fn (v, ea, eb, w) =>
                                   let val nd = du + w
                                   in
                                     if nd < Array.sub (dist, v) then
                                       (Array.update (dist, v, nd);
                                        Array.update (prev, v, (u, ea, eb));
                                        PriorityQueue.push (pq, (nd, v)))
                                     else ()
                                   end) (Array.sub (adj, u));
                                 dijk ())
                        val () = dijk ()
                      in
                        if not (Real.isFinite (Array.sub (dist, tGoal))) then
                          visibilityShortestPolyline (bIdx, srcId, dstId, sPt, tPt, padPt)
                        else
                          let
                            fun collectChain (u, steps, acc) =
                              if u = tStart then SOME acc
                              else if u < 0 orelse steps > nTri then NONE
                              else
                                let val (p, ea, eb) = Array.sub (prev, u)
                                in
                                  if p < 0 then NONE
                                  else collectChain (p, steps + 1, (p, u, ea, eb) :: acc)
                                end
                          in
                            case collectChain (tGoal, 0, []) of
                              NONE => visibilityShortestPolyline (bIdx, srcId, dstId, sPt, tPt, padPt)
                            | SOME steps =>
                                let
                                  val portals = List.map (fn (t1, t2, ea, eb) =>
                                    let
                                      val c1 = Vector.sub (triCenters, t1)
                                      val c2 = Vector.sub (triCenters, t2)
                                      val pa = Vector.sub (pts, ea)
                                      val pb = Vector.sub (pts, eb)
                                    in
                                      if Geom2dMesh.orient2d (c1, c2, pa) >= 0.0 then (pa, pb) else (pb, pa)
                                    end) steps
                                  val funVec = Geom2dMesh.funnelShortestPath {
                                    corridor = Vector.fromList portals,
                                    start = sPt,
                                    goal = tPt
                                  }
                                  val funList = List.tabulate (Vector.length funVec, fn i => Vector.sub (funVec, i))
                                  fun allClear (a :: (rest as (b :: _))) =
                                        segClear (a, b) andalso allClear rest
                                    | allClear _ = true
                                in
                                  if List.length funList >= 2 andalso allClear funList then funList
                                  else visibilityShortestPolyline (bIdx, srcId, dstId, sPt, tPt, padPt)
                                end
                          end
                      end
                | _ => visibilityShortestPolyline (bIdx, srcId, dstId, sPt, tPt, padPt)
              end
          end
      end

  fun polylineToSmoothCubics (bIdx : box_index,
                              srcId : Graph.node_id, dstId : Graph.node_id,
                              pts0 : G.point list, tension0 : real) : G.segment list =
    let
      val pts = simplifyCollinear pts0
      val n = List.length pts
      val tension = if Real.isFinite tension0 then Real.max (0.0, Real.min (4.0, tension0)) else 0.85
      val vec = #vec bIdx
      val rt = #rt bIdx
    in
      if n = 0 then []
      else if n <= 2 then polyToLines pts
      else
        let
          val pv = Vector.fromList pts
          fun tangentAt i =
            if i = 0 then G.subPt (Vector.sub (pv, 1), Vector.sub (pv, 0))
            else if i = n - 1 then G.subPt (Vector.sub (pv, n - 1), Vector.sub (pv, n - 2))
            else G.subPt (Vector.sub (pv, i + 1), Vector.sub (pv, i - 1))
          fun safeCubic (p0, p3, t0, t1) =
            let
              val len = G.dist (p0, p3)
              val n0 = G.norm t0
              val n1 = G.norm t1
              val u0 = if Real.isFinite n0 andalso n0 > 1.0e~9 then G.scaleVec (1.0 / n0, t0) else G.zeroVec
              val u1 = if Real.isFinite n1 andalso n1 > 1.0e~9 then G.scaleVec (1.0 / n1, t1) else G.zeroVec
              fun tryScale (s, depth) =
                if depth >= 6 orelse s <= 0.02 then G.SegLine (p0, p3)
                else
                  let
                    val h = s * 0.28 * tension * len
                    val c1 = G.addVec (p0, G.scaleVec (h, u0))
                    val c2 = G.subVec (p3, G.scaleVec (h, u1))
                    val seg = G.SegCubic (p0, c1, c2, p3)
                    val sBox = G.segmentBounds seg
                    val cands = if isFiniteBox sBox then Geom2dSpatial.queryRtreeBox (rt, sBox) else []
                    fun sampleOk k =
                      if k >= 8 then true
                      else
                        let
                          val t = Real.fromInt k / 8.0
                          val sp = G.evalSegment (seg, t)
                          val hit = List.exists (fn idx =>
                            let val (nid, bx) = Vector.sub (vec, idx)
                            in nid <> srcId andalso nid <> dstId andalso boxContainsStrict (bx, sp, 0.0) end) cands
                        in
                          if hit then false else sampleOk (k + 1)
                        end
                  in
                    if sampleOk 1 then seg else tryScale (0.5 * s, depth + 1)
                  end
            in
              if not (Real.isFinite len) orelse len <= 1.0e~6 then G.SegLine (p0, p3)
              else tryScale (1.0, 0)
            end
        in
          List.tabulate (n - 1, fn i =>
            safeCubic (Vector.sub (pv, i), Vector.sub (pv, i + 1), tangentAt i, tangentAt (i + 1)))
        end
    end

  (* ---- Orthogonal Hanan-grid A* router & Bus router ---- *)

  fun dedupSortedReals ([] : real list) : real list = []
    | dedupSortedReals (x :: xs) =
        let
          fun go (prev, [], acc) = List.rev acc
            | go (prev, y :: ys, acc) =
                if Real.abs (y - prev) <= 1.0e~3 then go (prev, ys, acc)
                else go (y, ys, y :: acc)
        in
          go (x, xs, [x])
        end

  fun nearestIndex (arr : real vector, v : real) : int =
    let
      val n = Vector.length arr
      fun loop (i, bestI, bestD) =
        if i >= n then bestI
        else
          let val d = Real.abs (Vector.sub (arr, i) - v)
          in if d < bestD then loop (i + 1, i, d) else loop (i + 1, bestI, bestD) end
    in
      loop (0, 0, Real.posInf)
    end

  fun bestSideForTarget (src : GraphGeom.node_geom, dst : GraphGeom.node_geom) : GraphPort.port_side =
    let
      val d = G.subPt (#center dst, #center src)
    in
      if Real.abs (#dx d) >= Real.abs (#dy d) then
        if #dx d >= 0.0 then GraphPort.PortEast else GraphPort.PortWest
      else
        if #dy d >= 0.0 then GraphPort.PortSouth else GraphPort.PortNorth
    end

  fun sideFromPortOrBox (ng : GraphGeom.node_geom, portPt : G.point option,
                         portSide : GraphPort.port_side option, toward : G.point) : G.point * GraphPort.port_side =
    case (portPt, portSide) of
      (SOME pp, SOME s) =>
        if s <> GraphPort.PortFree then (pp, s)
        else (pp, bestSideForTarget (ng, {node = ~1, box = {minX = #x toward, minY = #y toward, maxX = #x toward, maxY = #y toward}, center = toward, shape = GraphShape.Point}))
    | (SOME pp, NONE) =>
        let
          val bx = normBox (#box ng)
          val dN = Real.abs (#y pp - #minY bx)
          val dS = Real.abs (#y pp - #maxY bx)
          val dW = Real.abs (#x pp - #minX bx)
          val dE = Real.abs (#x pp - #maxX bx)
          val m = Real.min (Real.min (dN, dS), Real.min (dW, dE))
          val s =
            if Real.<= (m, dN + 1.0e~6) andalso dN <= dS andalso dN <= dW andalso dN <= dE then GraphPort.PortNorth
            else if dS <= dW andalso dS <= dE then GraphPort.PortSouth
            else if dW <= dE then GraphPort.PortWest
            else GraphPort.PortEast
        in
          (pp, s)
        end
    | (NONE, _) =>
        let
          val bx = normBox (#box ng)
          val s =
            case portSide of
              SOME ps => if ps <> GraphPort.PortFree then ps else bestSideForTarget (ng, {node = ~1, box = {minX = #x toward, minY = #y toward, maxX = #x toward, maxY = #y toward}, center = toward, shape = GraphShape.Point})
            | NONE => bestSideForTarget (ng, {node = ~1, box = {minX = #x toward, minY = #y toward, maxX = #x toward, maxY = #y toward}, center = toward, shape = GraphShape.Point})
          val comp =
            case s of
              GraphPort.PortNorth => GraphPort.CompassN
            | GraphPort.PortSouth => GraphPort.CompassS
            | GraphPort.PortEast => GraphPort.CompassE
            | GraphPort.PortWest => GraphPort.CompassW
            | GraphPort.PortFree => GraphPort.CompassE
          val pp = GraphPort.resolveCompassShape (#shape ng, bx, comp)
        in
          (pp, s)
        end

  fun routeOrthoAStar (xs : real vector, ys : real vector,
                       hBlocked : bool array, vBlocked : bool array,
                       hCross : int array, vCross : int array,
                       bendPenalty : real, crossPenalty : real,
                       sPt : G.point, tPt : G.point) : G.point list =
    let
      val nx = Vector.length xs
      val ny = Vector.length ys
    in
      if nx < 1 orelse ny < 1 orelse not (G.isFinitePoint sPt andalso G.isFinitePoint tPt) then
        [sPt, G.pt (#x tPt, #y sPt), tPt]
      else
        let
          val sx = nearestIndex (xs, #x sPt)
          val sy = nearestIndex (ys, #y sPt)
          val tx = nearestIndex (xs, #x tPt)
          val ty = nearestIndex (ys, #y tPt)
          val nStates = nx * ny * 4
          val maxExpansions = nStates + 64
          (* dir: 0 = E, 1 = W, 2 = S, 3 = N *)
          fun stateId (ix, iy, dir) = ((iy * nx) + ix) * 4 + dir
          val dist = Array.array (nStates, Real.posInf)
          val prev = Array.array (nStates, ~1)
          val vis = Array.array (nStates, false)
          val pq = PriorityQueue.new (fn ((f1 : real, s1 : int), (f2 : real, s2 : int)) =>
            case safeRealCompare (f1, f2) of EQUAL => Int.compare (s1, s2) | ord => ord)
          val gx = Vector.sub (xs, tx)
          val gy = Vector.sub (ys, ty)
          fun heur (ix, iy) = Real.abs (Vector.sub (xs, ix) - gx) + Real.abs (Vector.sub (ys, iy) - gy)
          val () =
            let
              fun initD d =
                if d >= 4 then ()
                else
                  let val st = stateId (sx, sy, d)
                  in
                    Array.update (dist, st, 0.0);
                    PriorityQueue.push (pq, (heur (sx, sy), st));
                    initD (d + 1)
                  end
            in
              initD 0
            end
          val bestGoalState = ref ~1
          val bestGoalCost = ref Real.posInf
          val expansions = ref 0
          fun astar () =
            if !expansions >= maxExpansions then ()
            else
              case PriorityQueue.pop pq of
                NONE => ()
              | SOME (_, st) =>
                  let
                    val d = st mod 4
                    val cell = st div 4
                    val ix = cell mod nx
                    val iy = cell div nx
                    val gCost = Array.sub (dist, st)
                  in
                    if ix = tx andalso iy = ty then
                      if gCost < !bestGoalCost then (bestGoalCost := gCost; bestGoalState := st) else ()
                    else if Array.sub (vis, st) then astar ()
                    else
                      (Array.update (vis, st, true);
                       expansions := !expansions + 1;
                       let
                         fun tryStep (nx1, ny1, ndir, segLen, blocked, crossCnt) =
                           if nx1 < 0 orelse nx1 >= nx orelse ny1 < 0 orelse ny1 >= ny then ()
                           else
                             let
                               val bendCost = if ndir = d then 0.0 else bendPenalty
                               val blkCost = if blocked then 1.0e5 else 0.0
                               val crsCost = Real.fromInt crossCnt * crossPenalty
                               val ng = gCost + segLen + bendCost + blkCost + crsCost
                               val nst = stateId (nx1, ny1, ndir)
                             in
                               if Real.isFinite ng andalso ng < Array.sub (dist, nst) then
                                 (Array.update (dist, nst, ng);
                                  Array.update (prev, nst, st);
                                  PriorityQueue.push (pq, (ng + heur (nx1, ny1), nst)))
                               else ()
                             end
                         val xCur = Vector.sub (xs, ix)
                         val yCur = Vector.sub (ys, iy)
                       in
                         if ix + 1 < nx then
                           let val ei = iy * (nx - 1) + ix
                           in tryStep (ix + 1, iy, 0, Vector.sub (xs, ix + 1) - xCur,
                                       Array.sub (hBlocked, ei), Array.sub (hCross, ei)) end
                         else ();
                         if ix - 1 >= 0 then
                           let val ei = iy * (nx - 1) + (ix - 1)
                           in tryStep (ix - 1, iy, 1, xCur - Vector.sub (xs, ix - 1),
                                       Array.sub (hBlocked, ei), Array.sub (hCross, ei)) end
                         else ();
                         if iy + 1 < ny then
                           let val ei = iy * nx + ix
                           in tryStep (ix, iy + 1, 2, Vector.sub (ys, iy + 1) - yCur,
                                       Array.sub (vBlocked, ei), Array.sub (vCross, ei)) end
                         else ();
                         if iy - 1 >= 0 then
                           let val ei = (iy - 1) * nx + ix
                           in tryStep (ix, iy - 1, 3, yCur - Vector.sub (ys, iy - 1),
                                       Array.sub (vBlocked, ei), Array.sub (vCross, ei)) end
                         else ()
                       end;
                       astar ())
                  end
          val () = astar ()
        in
          if !bestGoalState < 0 then
            (* Clean fallback L-bend. *)
            [sPt, G.pt (#x tPt, #y sPt), tPt]
          else
            let
              fun trace (st, steps, acc) =
                if st < 0 orelse steps > nStates then acc
                else
                  let
                    val cell = st div 4
                    val ix = cell mod nx
                    val iy = cell div nx
                    val p = Array.sub (prev, st)
                  in
                    if p < 0 then (ix, iy) :: acc
                    else trace (p, steps + 1, (ix, iy) :: acc)
                  end
              val gridPath = trace (!bestGoalState, 0, [])
              fun markCross ((ix0, iy0) :: (rest as ((ix1, iy1) :: _))) =
                    (if iy0 = iy1 andalso ix0 <> ix1 then
                       let val ei = iy0 * (nx - 1) + Int.min (ix0, ix1)
                       in Array.update (hCross, ei, Array.sub (hCross, ei) + 1) end
                     else if ix0 = ix1 andalso iy0 <> iy1 then
                       let val ei = Int.min (iy0, iy1) * nx + ix0
                       in Array.update (vCross, ei, Array.sub (vCross, ei) + 1) end
                     else ();
                     markCross rest)
                | markCross _ = ()
              val () = markCross gridPath
              val pts = List.map (fn (ix, iy) => G.pt (Vector.sub (xs, ix), Vector.sub (ys, iy))) gridPath
            in
              [sPt] @ pts @ [tPt]
            end
        end
    end

  fun capSortedAxis (coords : real list, maxLen : int) : real vector =
    let
      val v = Vector.fromList coords
      val n = Vector.length v
    in
      if n <= maxLen orelse maxLen < 2 then v
      else
        Vector.tabulate (maxLen, fn i =>
          if i = maxLen - 1 then Vector.sub (v, n - 1)
          else
            let val idx = Int.min (n - 1, Real.floor (Real.fromInt i * Real.fromInt (n - 1) / Real.fromInt (maxLen - 1)))
            in Vector.sub (v, idx) end)
    end

  fun buildHananGrid (nodeBoxes : (Graph.node_id * G.box) list, extraPts : G.point list, padPt : real)
      : real vector * real vector * bool array * bool array =
    let
      val pad = Real.max (4.0, padPt)
      val xList = ref (List.mapPartial (fn p => if Real.isFinite (#x p) then SOME (#x p) else NONE) extraPts)
      val yList = ref (List.mapPartial (fn p => if Real.isFinite (#y p) then SOME (#y p) else NONE) extraPts)
      val minX = ref Real.posInf
      val maxX = ref Real.negInf
      val minY = ref Real.posInf
      val maxY = ref Real.negInf
      val () = List.app (fn (_, b0) =>
        if not (isFiniteBox b0) then ()
        else
          let
            val b = normBox b0
            val cx = 0.5 * (#minX b + #maxX b)
            val cy = 0.5 * (#minY b + #maxY b)
            val x0 = #minX b - pad
            val x1 = #maxX b + pad
            val y0 = #minY b - pad
            val y1 = #maxY b + pad
          in
            minX := Real.min (!minX, x0);
            maxX := Real.max (!maxX, x1);
            minY := Real.min (!minY, y0);
            maxY := Real.max (!maxY, y1);
            xList := x0 :: cx :: x1 :: (!xList);
            yList := y0 :: cy :: y1 :: (!yList)
          end) nodeBoxes
      val () = List.app (fn p =>
        if G.isFinitePoint p then
          (minX := Real.min (!minX, #x p);
           maxX := Real.max (!maxX, #x p);
           minY := Real.min (!minY, #y p);
           maxY := Real.max (!maxY, #y p))
        else ()) extraPts
      val () =
        if Real.isFinite (!minX) andalso Real.isFinite (!maxX)
           andalso Real.isFinite (!minY) andalso Real.isFinite (!maxY) then
          (xList := (!minX - 2.0 * pad) :: (!maxX + 2.0 * pad) :: (!xList);
           yList := (!minY - 2.0 * pad) :: (!maxY + 2.0 * pad) :: (!yList))
        else (xList := [0.0, 20.0]; yList := [0.0, 20.0])
      val xs = capSortedAxis (dedupSortedReals (ListSort.sort safeRealCompare (List.filter Real.isFinite (!xList))), 96)
      val ys = capSortedAxis (dedupSortedReals (ListSort.sort safeRealCompare (List.filter Real.isFinite (!yList))), 96)
      val nx = Vector.length xs
      val ny = Vector.length ys
      val hBlocked = Array.array (Int.max (0, (nx - 1) * ny), false)
      val vBlocked = Array.array (Int.max (0, nx * Int.max (0, ny - 1)), false)
      val shrinkVec = Vector.fromList (List.mapPartial (fn (_, bx) =>
        if isFiniteBox bx then SOME (G.padBox (~0.5) (normBox bx)) else NONE) nodeBoxes)
      val shrinkRt = Geom2dSpatial.bulkLoadRtree
        (Vector.tabulate (Vector.length shrinkVec, fn i => (i, Vector.sub (shrinkVec, i))))
      fun segBlocked (p0, p1) =
        let val hits = Geom2dSpatial.queryRtreeBox (shrinkRt, segBBox (p0, p1))
        in List.exists (fn i => segIntersectsBoxInterior (Vector.sub (shrinkVec, i), p0, p1)) hits end
      val () =
        let
          fun fillH iy =
            if iy >= ny then ()
            else
              let
                val y = Vector.sub (ys, iy)
                fun fillX ix =
                  if ix >= nx - 1 then ()
                  else
                    let
                      val p0 = G.pt (Vector.sub (xs, ix), y)
                      val p1 = G.pt (Vector.sub (xs, ix + 1), y)
                    in
                      Array.update (hBlocked, iy * (nx - 1) + ix, segBlocked (p0, p1));
                      fillX (ix + 1)
                    end
              in
                fillX 0; fillH (iy + 1)
              end
          fun fillV iy =
            if iy >= ny - 1 then ()
            else
              let
                val y0 = Vector.sub (ys, iy)
                val y1 = Vector.sub (ys, iy + 1)
                fun fillX ix =
                  if ix >= nx then ()
                  else
                    let
                      val x = Vector.sub (xs, ix)
                    in
                      Array.update (vBlocked, iy * nx + ix, segBlocked (G.pt (x, y0), G.pt (x, y1)));
                      fillX (ix + 1)
                    end
              in
                fillX 0; fillV (iy + 1)
              end
        in
          fillH 0; fillV 0
        end
    in
      (xs, ys, hBlocked, vBlocked)
    end

  fun ensureOrthoDogleg (pts0 : G.point list) : G.point list =
    let
      fun fix [] = []
        | fix [p] = [p]
        | fix (p0 :: (rest as (p1 :: _))) =
            if Real.abs (#x p0 - #x p1) <= 1.0e~4 orelse Real.abs (#y p0 - #y p1) <= 1.0e~4 then
              p0 :: fix rest
            else
              p0 :: G.pt (#x p1, #y p0) :: fix rest
    in
      simplifyCollinear (fix pts0)
    end

  (* ---- Octilinear A* router ---- *)

  fun octiConnect (a : G.point, b : G.point) : G.point list =
    let
      val dx = #x b - #x a
      val dy = #y b - #y a
      val ax = Real.abs dx
      val ay = Real.abs dy
    in
      if ax <= 1.0e~5 orelse ay <= 1.0e~5 orelse Real.abs (ax - ay) <= 1.0e~5 then
        [a, b]
      else if ax >= ay then
        let
          val sx = if dx >= 0.0 then 1.0 else ~1.0
          val mid = G.pt (#x b - sx * ay, #y a)
        in
          [a, mid, b]
        end
      else
        let
          val sy = if dy >= 0.0 then 1.0 else ~1.0
          val mid = G.pt (#x a, #y b - sy * ax)
        in
          [a, mid, b]
        end
    end

  fun routeOctilinearEdge (bIdx : box_index,
                           srcId : Graph.node_id, dstId : Graph.node_id,
                           p0 : G.point, p1 : G.point,
                           padPt : real, bendPenalty : real) : G.point list =
    if not (G.isFinitePoint p0 andalso G.isFinitePoint p1) then [p0, p1]
    else
      let
        val straightOk = clearOfBoxes (bIdx, srcId, dstId, p0, p1)
        val dx0 = #x p1 - #x p0
        val dy0 = #y p1 - #y p0
      in
        if straightOk andalso (Real.abs dx0 <= 1.0e~4 orelse Real.abs dy0 <= 1.0e~4
                             orelse Real.abs (Real.abs dx0 - Real.abs dy0) <= 1.0e~4) then
          [p0, p1]
        else
          let
            val dog = octiConnect (p0, p1)
            fun pathClear (a :: (rest as (b :: _))) =
                  clearOfBoxes (bIdx, srcId, dstId, a, b) andalso pathClear rest
              | pathClear _ = true
          in
            if pathClear dog then dog
            else
              let
                (* Uniform square octilinear grid over expanded scene box. *)
                val localBoxes = selectCorridorBoxes (bIdx, srcId, dstId, p0, p1, padPt)
                val bb0 = List.foldl (fn ((_, bx), acc) =>
                  if isFiniteBox bx then G.unionBBox (acc, G.Box (normBox bx)) else acc)
                            (G.expandBBox (G.pointBBox p0, p1)) localBoxes
                val box =
                  case bb0 of
                    G.Box b => G.padBox (Real.max (24.0, 2.0 * padPt)) b
                  | G.EmptyBox => {minX = ~40.0, minY = ~40.0, maxX = 40.0, maxY = 40.0}
                val spanX = Real.max (20.0, #maxX box - #minX box)
                val spanY = Real.max (20.0, #maxY box - #minY box)
              in
                if not (Real.isFinite spanX andalso Real.isFinite spanY) then dog
                else
                  let
                    val step = Real.max (8.0, Real.max (spanX, spanY) / 48.0)
                    val nx = Int.max (4, Int.min (56, Real.ceil (spanX / step) + 1))
                    val ny = Int.max (4, Int.min (56, Real.ceil (spanY / step) + 1))
                    fun gridPt (ix, iy) =
                      G.pt (#minX box + Real.fromInt ix * step, #minY box + Real.fromInt iy * step)
                    fun nearestGrid (p : G.point) =
                      let
                        val rx = (#x p - #minX box) / step
                        val ry = (#y p - #minY box) / step
                        val ix = if Real.isFinite rx then Int.max (0, Int.min (nx - 1, Real.round rx)) else 0
                        val iy = if Real.isFinite ry then Int.max (0, Int.min (ny - 1, Real.round ry)) else 0
                      in
                        (ix, iy)
                      end
                    val (sx, sy) = nearestGrid p0
                    val (tx, ty) = nearestGrid p1
                    val padHalf = Real.max (1.0, 0.5 * padPt)
                    val vec = #vec bIdx
                    val rt = #rt bIdx
                    fun segFree (a, b) =
                      let
                        val qBox = G.padBox padHalf (segBBox (a, b))
                        val hits = Geom2dSpatial.queryRtreeBox (rt, qBox)
                      in
                        not (List.exists (fn i =>
                          let val (nid, bx) = Vector.sub (vec, i)
                          in
                            nid <> srcId andalso nid <> dstId
                            andalso segIntersectsBoxInterior (G.padBox padHalf bx, a, b)
                          end) hits)
                      end
                    val nStates = nx * ny * 8
                    val maxExpansions = nStates + 64
                    fun stId (ix, iy, dir) = (iy * nx + ix) * 8 + dir
                    val dist = Array.array (nStates, Real.posInf)
                    val prev = Array.array (nStates, ~1)
                    val vis = Array.array (nStates, false)
                    val pq = PriorityQueue.new (fn ((f1 : real, s1 : int), (f2 : real, s2 : int)) =>
                      case safeRealCompare (f1, f2) of EQUAL => Int.compare (s1, s2) | ord => ord)
                    val gx = #x (gridPt (tx, ty))
                    val gy = #y (gridPt (tx, ty))
                    fun octDist (p : G.point) =
                      let
                        val adx = Real.abs (#x p - gx)
                        val ady = Real.abs (#y p - gy)
                        val mn = Real.min (adx, ady)
                        val mx = Real.max (adx, ady)
                      in
                        1.4142135623730951 * mn + (mx - mn)
                      end
                    val () =
                      let
                        fun initD d =
                          if d >= 8 then ()
                          else
                            let val st = stId (sx, sy, d)
                            in
                              Array.update (dist, st, 0.0);
                              PriorityQueue.push (pq, (octDist (gridPt (sx, sy)), st));
                              initD (d + 1)
                            end
                      in
                        initD 0
                      end
                    val dirs = Vector.fromList [
                      (1, 0, 1.0), (1, 1, 1.4142135623730951), (0, 1, 1.0), (~1, 1, 1.4142135623730951),
                      (~1, 0, 1.0), (~1, ~1, 1.4142135623730951), (0, ~1, 1.0), (1, ~1, 1.4142135623730951)
                    ]
                    val bestGoal = ref ~1
                    val bestCost = ref Real.posInf
                    val expansions = ref 0
                    fun astar () =
                      if !expansions >= maxExpansions then ()
                      else
                        case PriorityQueue.pop pq of
                          NONE => ()
                        | SOME (_, st) =>
                            let
                              val d = st mod 8
                              val cell = st div 8
                              val ix = cell mod nx
                              val iy = cell div nx
                              val gCost = Array.sub (dist, st)
                            in
                              if ix = tx andalso iy = ty then
                                if gCost < !bestCost then (bestCost := gCost; bestGoal := st) else ()
                              else if Array.sub (vis, st) then astar ()
                              else
                                (Array.update (vis, st, true);
                                 expansions := !expansions + 1;
                                 let
                                   val pCur = gridPt (ix, iy)
                                   fun tryDir nd =
                                     if nd >= 8 then ()
                                     else
                                       let
                                         val (dx, dy, lenMul) = Vector.sub (dirs, nd)
                                         val nx1 = ix + dx
                                         val ny1 = iy + dy
                                       in
                                         if nx1 >= 0 andalso nx1 < nx andalso ny1 >= 0 andalso ny1 < ny then
                                           let
                                             val pNxt = gridPt (nx1, ny1)
                                             val blk = if segFree (pCur, pNxt) then 0.0 else 1.0e5
                                             val bend = if nd = d then 0.0 else bendPenalty
                                             val ng = gCost + lenMul * step + blk + bend
                                             val nst = stId (nx1, ny1, nd)
                                           in
                                             if Real.isFinite ng andalso ng < Array.sub (dist, nst) then
                                               (Array.update (dist, nst, ng);
                                                Array.update (prev, nst, st);
                                                PriorityQueue.push (pq, (ng + octDist pNxt, nst)))
                                             else ()
                                           end
                                         else ();
                                         tryDir (nd + 1)
                                       end
                                 in
                                   tryDir 0
                                 end;
                                 astar ())
                            end
                    val () = astar ()
                  in
                    if !bestGoal < 0 then dog
                    else
                      let
                        fun trace (st, steps, acc) =
                          if st < 0 orelse steps > nStates then acc
                          else
                            let
                              val cell = st div 8
                              val ix = cell mod nx
                              val iy = cell div nx
                              val p = Array.sub (prev, st)
                              val pt = gridPt (ix, iy)
                            in
                              if p < 0 then pt :: acc else trace (p, steps + 1, pt :: acc)
                            end
                        val gPts = trace (!bestGoal, 0, [])
                      in
                        case gPts of
                          [] => dog
                        | gStart :: gTail =>
                            let
                              val gEnd = List.last gPts
                              val pre = octiConnect (p0, gStart)
                              val post = octiConnect (gEnd, p1)
                              val postTail = case post of _ :: tl => tl | [] => []
                            in
                              simplifyCollinear (pre @ gTail @ postTail)
                            end
                      end
                  end
              end
          end
      end

  (* ---- Shared-trunk orthogonal bus routing ---- *)

  fun routeOrthoBusGroup (xs : real vector, ys : real vector,
                          nodeBoxes : (Graph.node_id * G.box) list,
                          hBlocked : bool array, vBlocked : bool array,
                          hCross : int array, vCross : int array,
                          opts : options,
                          hub : GraphGeom.node_geom,
                          items : {edge : Graph.edge_id, other : GraphGeom.node_geom,
                                   isOut : bool, srcPortId : GraphPort.port_id option,
                                   dstPortId : GraphPort.port_id option,
                                   srcPortPt : G.point option, dstPortPt : G.point option,
                                   srcSide : GraphPort.port_side option,
                                   dstSide : GraphPort.port_side option} list)
      : GraphGeom.edge_geom list =
    let
      val hubCenter = #center hub
      val avgOther =
        let
          val (sx, sy, cnt) = List.foldl (fn (it, (ax, ay, k)) =>
            let val c = #center (#other it)
            in (ax + #x c, ay + #y c, k + 1) end) (0.0, 0.0, 0) items
        in
          G.pt (sx / Real.fromInt (Int.max (1, cnt)), sy / Real.fromInt (Int.max (1, cnt)))
        end
      val dv = G.subPt (avgOther, hubCenter)
      val horizFlow = Real.abs (#dx dv) >= Real.abs (#dy dv)
      val hubBx = normBox (#box hub)
      val stub = Real.max (4.0, #portStubPt opts)
      val (hubSide, hubSign) =
        if horizFlow then
          if #dx dv >= 0.0 then (GraphPort.PortEast, 1.0) else (GraphPort.PortWest, ~1.0)
        else
          if #dy dv >= 0.0 then (GraphPort.PortSouth, 1.0) else (GraphPort.PortNorth, ~1.0)
      val hubAnchor =
        let
          val comp =
            case hubSide of
              GraphPort.PortEast => GraphPort.CompassE
            | GraphPort.PortWest => GraphPort.CompassW
            | GraphPort.PortSouth => GraphPort.CompassS
            | _ => GraphPort.CompassN
        in
          GraphPort.resolveCompassShape (#shape hub, hubBx, comp)
        end
      val nearEdgeCoord =
        List.foldl (fn (it, best) =>
          let
            val obx = normBox (#box (#other it))
            val c =
              if horizFlow then
                if hubSign > 0.0 then #minX obx else #maxX obx
              else
                if hubSign > 0.0 then #minY obx else #maxY obx
          in
            if hubSign > 0.0 then Real.min (best, c) else Real.max (best, c)
          end) (if hubSign > 0.0 then Real.posInf else Real.negInf) items
      val hubEdgeCoord =
        if horizFlow then
          if hubSign > 0.0 then #maxX hubBx else #minX hubBx
        else
          if hubSign > 0.0 then #maxY hubBx else #minY hubBx
      val trunkCoord =
        if horizFlow then
          let val gap = (nearEdgeCoord - hubEdgeCoord) * hubSign
          in
            if Real.isFinite gap andalso gap > 2.0 * stub then
              hubEdgeCoord + 0.5 * (nearEdgeCoord - hubEdgeCoord)
            else hubEdgeCoord + hubSign * stub
          end
        else
          let val gap = (nearEdgeCoord - hubEdgeCoord) * hubSign
          in
            if Real.isFinite gap andalso gap > 2.0 * stub then
              hubEdgeCoord + 0.5 * (nearEdgeCoord - hubEdgeCoord)
            else hubEdgeCoord + hubSign * stub
          end
      val hubTrunkPt =
        if horizFlow then G.pt (trunkCoord, #y hubAnchor)
        else G.pt (#x hubAnchor, trunkCoord)
      val tapPts = List.map (fn it =>
        let
          val other = #other it
          val (otherPtOpt, otherSideOpt) =
            if #isOut it then (#dstPortPt it, #dstSide it)
            else (#srcPortPt it, #srcSide it)
          val (oPt, oSide) = sideFromPortOrBox (other, otherPtOpt, otherSideOpt, hubAnchor)
          val tapPt =
            if horizFlow then G.pt (trunkCoord, #y oPt)
            else G.pt (#x oPt, trunkCoord)
        in
          (it, oPt, tapPt)
        end) items
      (* Junction points: points along the trunk where branches diverge (distinct tap points + hubTrunkPt when >= 2 branches). *)
      val allJns =
        dedupPts (hubTrunkPt :: List.map #3 tapPts, 1.0e~3)
    in
      List.map (fn (it, oPt, tapPt) =>
        let
          val (hPt, _) =
            let
              val (hpOpt, _) =
                if #isOut it then (#srcPortPt it, #srcSide it)
                else (#dstPortPt it, #dstSide it)
            in
              (getOpt (hpOpt, hubAnchor), hubSide)
            end
          val pts =
            if #isOut it then [hPt, hubTrunkPt, tapPt, oPt]
            else [oPt, tapPt, hubTrunkPt, hPt]
          val cleanPts = ensureOrthoDogleg pts
          val segs = polyToLines cleanPts
          val jns = List.filter (fn jp =>
            List.exists (fn s =>
              let val d = G.pointToSegDistSq (jp, G.segmentStart s, G.segmentEnd s)
              in d <= 1.0e~4 end) segs) allJns
        in
          {
            edge = #edge it,
            segments = segs,
            bendPoints = interiorPoints cleanPts,
            junctionPoints = jns,
            srcPort = #srcPortId it,
            dstPort = #dstPortId it
          }
        end) tapPts
    end

  (* ---- Main routing dispatcher ---- *)

  fun routeEdgeList (opts : options) (g : ('n, 'e) Graph.t, lay : GraphGeom.layout)
      : GraphGeom.edge_geom vector =
    let
      val () = validateOptions opts
      val () = GraphVizLimits.checkNodes (#limits opts, Vector.length (#nodes lay))
      val () = GraphVizLimits.checkEdges (#limits opts, Graph.edgeCount g)

      val nodeMap = Vector.foldl (fn (ng : GraphGeom.node_geom, m) =>
        IntMap.insert (m, #node ng, ng)) IntMap.empty (#nodes lay)
      val portMap = Vector.foldl (fn (pg : GraphGeom.port_geom, m) =>
        let
          val inner = getOpt (IntMap.find (m, #node pg), StringMap.empty)
        in
          IntMap.insert (m, #node pg, StringMap.insert (inner, #port pg, pg))
        end) IntMap.empty (#ports lay)
      val existingEdgeMap = Vector.foldl (fn (eg : GraphGeom.edge_geom, m) =>
        IntMap.insert (m, #edge eg, eg)) IntMap.empty (#edges lay)

      fun lookupPort (nid : Graph.node_id, pidOpt : GraphPort.port_id option)
          : (G.point option * GraphPort.port_side option) =
        case pidOpt of
          NONE => (NONE, NONE)
        | SOME pid =>
            (case IntMap.find (portMap, nid) of
               NONE => (NONE, NONE)
             | SOME inner =>
                 (case StringMap.find (inner, pid) of
                    NONE => (NONE, NONE)
                  | SOME pg => (SOME (#pos pg), SOME (#side pg))))

      val nodeBoxes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        (#node ng, normBox (#box ng)) :: acc) [] (#nodes lay)
      val bIdx = buildBoxIndex nodeBoxes

      val allEdges = Graph.edges g
      fun resolveEndpoints (eid, info : {src : Graph.node_id, dst : Graph.node_id, data : 'e, directed : bool}) =
        let
          val (sp0, dp0) =
            case #edgePorts opts eid of
              SOME pair => pair
            | NONE =>
                (case IntMap.find (existingEdgeMap, eid) of
                   SOME eg => (#srcPort eg, #dstPort eg)
                 | NONE => (NONE, NONE))
          val (spPt, spSide) = lookupPort (#src info, sp0)
          val (dpPt, dpSide) = lookupPort (#dst info, dp0)
        in
          (sp0, dp0, spPt, spSide, dpPt, dpSide)
        end

      (* Count self-loops per node and parallel edges per unordered pair. *)
      val selfLoopTotals = ref (IntMap.empty : int IntMap.map)
      val pairTotals = ref ([] : ((int * int) * Graph.edge_id) list)
      val () = List.app (fn (eid, info) =>
        if #src info = #dst info then
          let val c = getOpt (IntMap.find (!selfLoopTotals, #src info), 0)
          in selfLoopTotals := IntMap.insert (!selfLoopTotals, #src info, c + 1) end
        else
          let
            val u = Int.min (#src info, #dst info)
            val v = Int.max (#src info, #dst info)
          in
            pairTotals := ((u, v), eid) :: !pairTotals
          end) allEdges

      val pairCounts =
        let
          val sorted = ListSort.sort (fn (((a1, b1), e1), ((a2, b2), e2)) =>
            case Int.compare (a1, a2) of
              EQUAL => (case Int.compare (b1, b2) of EQUAL => Int.compare (e1, e2) | o2 => o2)
            | o1 => o1) (!pairTotals)
          fun assign ([], _, _, acc) = acc
            | assign (((k, eid) :: rest), prevK, idx, acc) =
                let
                  val i = if SOME k = prevK then idx + 1 else 0
                in
                  assign (rest, SOME k, i, (k, eid, i) :: acc)
                end
          val withIdx = assign (sorted, NONE, 0, [])
          fun countGroup ([], acc) = acc
            | countGroup ((k, eid, i) :: rest, acc) =
                let
                  fun takeRun ([], grp, cnt) = (grp, cnt, [])
                    | takeRun (xs as ((k', e', idx') :: tl), grp, cnt) =
                        if k' = k then takeRun (tl, (e', idx') :: grp, cnt + 1)
                        else (grp, cnt, xs)
                  val (grp, total, rem) = takeRun (rest, [(eid, i)], 1)
                  val acc' = List.foldl (fn ((e, idx), m) => IntMap.insert (m, e, (idx, total))) acc grp
                in
                  countGroup (rem, acc')
                end
        in
          countGroup (withIdx, IntMap.empty)
        end

      val selfSeen = ref (IntMap.empty : int IntMap.map)
      fun nextSelfSlot (u : Graph.node_id) : int * int =
        let
          val idx = getOpt (IntMap.find (!selfSeen, u), 0)
          val tot = getOpt (IntMap.find (!selfLoopTotals, u), 1)
          val () = selfSeen := IntMap.insert (!selfSeen, u, idx + 1)
        in
          (idx, tot)
        end

      (* Prepare Hanan grid once for OrthoChannel / OrthoBus. *)
      val extraPts = Vector.foldr (fn (pg : GraphGeom.port_geom, acc) =>
        let
          val n = GraphPort.sideNormal (#side pg)
          val stubPt = G.addVec (#pos pg, G.scaleVec (#portStubPt opts, n))
        in
          #pos pg :: stubPt :: acc
        end) [] (#ports lay)

      val hananOpt =
        case #mode opts of
          RouteOrthoChannel =>
            let val (xs, ys, hb, vb) = buildHananGrid (nodeBoxes, extraPts, #obstaclePaddingPt opts)
            in SOME (xs, ys, hb, vb, Array.array (Array.length hb, 0), Array.array (Array.length vb, 0)) end
        | RouteOrthoBus =>
            let val (xs, ys, hb, vb) = buildHananGrid (nodeBoxes, extraPts, #obstaclePaddingPt opts)
            in SOME (xs, ys, hb, vb, Array.array (Array.length hb, 0), Array.array (Array.length vb, 0)) end
        | _ => NONE

      fun routeOneNonLoop (eid, info, src : GraphGeom.node_geom, dst : GraphGeom.node_geom,
                           sp0, dp0, spPt, spSide, dpPt, dpSide) : GraphGeom.edge_geom =
        case #mode opts of
          RouteStraight =>
            routeStraightEdge (eid, src, dst, sp0, dp0, spPt, dpPt, #clipEndpoints opts)
        | RouteCurved =>
            let val co = getOpt (#edgeCurve opts eid, #curved opts)
            in routeCurvedEdge (eid, src, dst, sp0, dp0, spPt, dpPt, #clipEndpoints opts, co) end
        | RouteParallelFan =>
            let val (slotIdx, slotTot) = getOpt (IntMap.find (pairCounts, eid), (0, 1))
            in routeFanEdge (eid, src, dst, sp0, dp0, spPt, dpPt, #clipEndpoints opts,
                             slotIdx, slotTot, #fanSpacingPt opts) end
        | RouteSelfLoop =>
            let val (slotIdx, slotTot) = getOpt (IntMap.find (pairCounts, eid), (0, 1))
            in routeFanEdge (eid, src, dst, sp0, dp0, spPt, dpPt, #clipEndpoints opts,
                             slotIdx, slotTot, #fanSpacingPt opts) end
        | RouteVisibility =>
            let
              val sOut = exitPointOutsideBox (src, spPt, spSide, #center dst, 1.5)
              val tOut = exitPointOutsideBox (dst, dpPt, dpSide, #center src, 1.5)
              val pts = simplifyCollinear (visibilityShortestPolyline (
                bIdx, #src info, #dst info, sOut, tOut, #obstaclePaddingPt opts))
              val segs0 = polyToLines pts
              val segs =
                if #clipEndpoints opts then
                  clipEdgeEndpoints {src = src, dst = dst, srcPort = spPt, dstPort = dpPt, segments = segs0}
                else segs0
            in
              {
                edge = eid,
                segments = segs,
                bendPoints = interiorPoints pts,
                junctionPoints = [],
                srcPort = sp0,
                dstPort = dp0
              }
            end
        | RouteFunnelSpline =>
            let
              val sOut = exitPointOutsideBox (src, spPt, spSide, #center dst, 1.5)
              val tOut = exitPointOutsideBox (dst, dpPt, dpSide, #center src, 1.5)
              val pts = simplifyCollinear (funnelPolyline (
                bIdx, #src info, #dst info, sOut, tOut, #obstaclePaddingPt opts))
              val (slotIdx, slotTot) = getOpt (IntMap.find (pairCounts, eid), (0, 1))
            in
              if slotTot > 1 andalso List.length pts = 2 then
                routeFanEdge (eid, src, dst, sp0, dp0, spPt, dpPt, #clipEndpoints opts,
                              slotIdx, slotTot, #fanSpacingPt opts)
              else
                let
                  val segs0 = polylineToSmoothCubics (
                    bIdx, #src info, #dst info, pts, #splineTension opts)
                  val segs =
                    if #clipEndpoints opts then
                      clipEdgeEndpoints {src = src, dst = dst, srcPort = spPt, dstPort = dpPt, segments = segs0}
                    else segs0
                in
                  {
                    edge = eid,
                    segments = segs,
                    bendPoints = interiorPoints pts,
                    junctionPoints = [],
                    srcPort = sp0,
                    dstPort = dp0
                  }
                end
            end
        | RouteOrthoChannel =>
            (case hananOpt of
               SOME (xs, ys, hb, vb, hc, vc) =>
                 let
                   val (p0, s0) = sideFromPortOrBox (src, spPt, spSide, #center dst)
                   val (p1, s1) = sideFromPortOrBox (dst, dpPt, dpSide, #center src)
                   val st0 = G.addVec (p0, G.scaleVec (#portStubPt opts, GraphPort.sideNormal s0))
                   val st1 = G.addVec (p1, G.scaleVec (#portStubPt opts, GraphPort.sideNormal s1))
                   val raw = routeOrthoAStar (xs, ys, hb, vb, hc, vc,
                                              #bendPenaltyPt opts, #crossingPenaltyPt opts, st0, st1)
                   val pts = ensureOrthoDogleg ([p0] @ raw @ [p1])
                   val segs = polyToLines pts
                 in
                   {
                     edge = eid,
                     segments = segs,
                     bendPoints = interiorPoints pts,
                     junctionPoints = [],
                     srcPort = sp0,
                     dstPort = dp0
                   }
                 end
             | NONE => routeStraightEdge (eid, src, dst, sp0, dp0, spPt, dpPt, #clipEndpoints opts))
        | RouteOrthoBus =>
            routeStraightEdge (eid, src, dst, sp0, dp0, spPt, dpPt, #clipEndpoints opts)
        | RouteOctilinear =>
            let
              val p0 =
                case spPt of
                  SOME pp => pp
                | NONE =>
                    let val d = G.subPt (#center dst, #center src)
                    in
                      if G.norm d > 1.0e~9 then
                        getOpt (GraphShape.clipRay {shape = #shape src, box = normBox (#box src), origin = #center src, dir = d}, #center src)
                      else #center src
                    end
              val p1 =
                case dpPt of
                  SOME pp => pp
                | NONE =>
                    let val d = G.subPt (#center src, #center dst)
                    in
                      if G.norm d > 1.0e~9 then
                        getOpt (GraphShape.clipRay {shape = #shape dst, box = normBox (#box dst), origin = #center dst, dir = d}, #center dst)
                      else #center dst
                    end
              val pts = routeOctilinearEdge (bIdx, #src info, #dst info, p0, p1,
                                             #obstaclePaddingPt opts, #bendPenaltyPt opts)
              val segs = polyToLines pts
            in
              {
                edge = eid,
                segments = segs,
                bendPoints = interiorPoints pts,
                junctionPoints = [],
                srcPort = sp0,
                dstPort = dp0
              }
            end

      val routedMap = ref (IntMap.empty : GraphGeom.edge_geom IntMap.map)

      (* Handle RouteOrthoBus grouping when mode = RouteOrthoBus. *)
      val () =
        case (#mode opts, hananOpt) of
          (RouteOrthoBus, SOME (xs, ys, hb, vb, hc, vc)) =>
            let
              val outGroups = ref (IntMap.empty : (Graph.edge_id * {src : Graph.node_id, dst : Graph.node_id, data : 'e, directed : bool}) list IntMap.map)
              val () = List.app (fn (eid, info) =>
                if #src info = #dst info then
                  (case IntMap.find (nodeMap, #src info) of
                     NONE => ()
                   | SOME ng =>
                       let
                         val (sp0, _, spPt, _, _, _) = resolveEndpoints (eid, info)
                         val (slotIdx, slotTot) = nextSelfSlot (#src info)
                         val lo = getOpt (#edgeSelfLoop opts eid, #selfLoop opts)
                         val eg = routeSelfLoop {edge = eid, node = ng, portPos = spPt, portId = sp0,
                                                 slotIndex = slotIdx, slotCount = slotTot, loopOpts = lo}
                       in
                         routedMap := IntMap.insert (!routedMap, eid, eg)
                       end)
                else
                  let val prev = getOpt (IntMap.find (!outGroups, #src info), [])
                  in outGroups := IntMap.insert (!outGroups, #src info, (eid, info) :: prev) end) allEdges
              val () = IntMap.appi (fn (srcId, grp) =>
                if List.length grp >= 2 then
                  (case IntMap.find (nodeMap, srcId) of
                     NONE => ()
                   | SOME hub =>
                       let
                         val items = List.foldr (fn ((eid, info), acc) =>
                           case IntMap.find (nodeMap, #dst info) of
                             NONE => acc
                           | SOME dstNg =>
                               let val (sp0, dp0, spPt, spSide, dpPt, dpSide) = resolveEndpoints (eid, info)
                               in
                                 {
                                   edge = eid, other = dstNg, isOut = true,
                                   srcPortId = sp0, dstPortId = dp0,
                                   srcPortPt = spPt, dstPortPt = dpPt,
                                   srcSide = spSide, dstSide = dpSide
                                 } :: acc
                               end) [] (List.rev grp)
                         val egs =
                           if List.null items then []
                           else routeOrthoBusGroup (xs, ys, nodeBoxes, hb, vb, hc, vc, opts, hub, items)
                       in
                         List.app (fn eg => routedMap := IntMap.insert (!routedMap, #edge eg, eg)) egs
                       end)
                else
                  List.app (fn (eid, info) =>
                    case (IntMap.find (nodeMap, #src info), IntMap.find (nodeMap, #dst info)) of
                      (SOME src, SOME dst) =>
                        let
                          val (sp0, dp0, spPt, spSide, dpPt, dpSide) = resolveEndpoints (eid, info)
                          val (p0, s0) = sideFromPortOrBox (src, spPt, spSide, #center dst)
                          val (p1, s1) = sideFromPortOrBox (dst, dpPt, dpSide, #center src)
                          val st0 = G.addVec (p0, G.scaleVec (#portStubPt opts, GraphPort.sideNormal s0))
                          val st1 = G.addVec (p1, G.scaleVec (#portStubPt opts, GraphPort.sideNormal s1))
                          val raw = routeOrthoAStar (xs, ys, hb, vb, hc, vc,
                                                     #bendPenaltyPt opts, #crossingPenaltyPt opts, st0, st1)
                          val pts = ensureOrthoDogleg ([p0] @ raw @ [p1])
                          val eg : GraphGeom.edge_geom = {
                            edge = eid, segments = polyToLines pts,
                            bendPoints = interiorPoints pts, junctionPoints = [],
                            srcPort = sp0, dstPort = dp0
                          }
                        in
                          routedMap := IntMap.insert (!routedMap, eid, eg)
                        end
                    | _ => ()) grp) (!outGroups)
            in
              ()
            end
        | _ =>
            List.app (fn (eid, info) =>
              if #src info = #dst info then
                (case IntMap.find (nodeMap, #src info) of
                   NONE => ()
                 | SOME ng =>
                     let
                       val (sp0, _, spPt, _, _, _) = resolveEndpoints (eid, info)
                       val (slotIdx, slotTot) = nextSelfSlot (#src info)
                       val lo = getOpt (#edgeSelfLoop opts eid, #selfLoop opts)
                       val eg = routeSelfLoop {edge = eid, node = ng, portPos = spPt, portId = sp0,
                                               slotIndex = slotIdx, slotCount = slotTot, loopOpts = lo}
                     in
                       routedMap := IntMap.insert (!routedMap, eid, eg)
                     end)
              else
                case (IntMap.find (nodeMap, #src info), IntMap.find (nodeMap, #dst info)) of
                  (SOME src, SOME dst) =>
                    let
                      val (sp0, dp0, spPt, spSide, dpPt, dpSide) = resolveEndpoints (eid, info)
                      val eg = routeOneNonLoop (eid, info, src, dst, sp0, dp0, spPt, spSide, dpPt, dpSide)
                    in
                      routedMap := IntMap.insert (!routedMap, eid, eg)
                    end
                | _ => ()) allEdges

      val outList = List.foldr (fn ((eid, _), acc) =>
        case IntMap.find (!routedMap, eid) of
          SOME eg => eg :: acc
        | NONE => acc) [] allEdges
    in
      Vector.fromList outList
    end

  fun routeEdges (opts : options) (g : ('n, 'e) Graph.t, lay : GraphGeom.layout) : GraphGeom.layout =
    let val edges = routeEdgeList opts (g, lay)
    in
      GraphGeom.makeLayout {
        nodes = #nodes lay,
        ports = #ports lay,
        clusters = #clusters lay,
        edges = edges,
        labels = #labels lay
      }
    end

  (* ---- Holten hierarchical edge bundling ---- *)

  fun evalUniformCubicBSpline (ctrl : G.point vector, t0 : real) : G.point =
    let
      val n = Vector.length ctrl
      val t = if Real.isFinite t0 then Real.max (0.0, Real.min (1.0, t0)) else 0.0
    in
      if n = 0 then G.origin
      else if n = 1 then Vector.sub (ctrl, 0)
      else if n = 2 then G.lerpPt t (Vector.sub (ctrl, 0), Vector.sub (ctrl, 1))
      else
        let
          (* Clamped B-spline via endpoint repetition + Cox-de Boor. *)
          fun ctrlAt i =
            if i < 2 then Vector.sub (ctrl, 0)
            else if i >= n + 2 then Vector.sub (ctrl, n - 1)
            else Vector.sub (ctrl, i - 2)
          val nCtrl = n + 4
          val p = 3
          val maxU = Real.fromInt (nCtrl - p)
          val u = Real.max (0.0, Real.min (maxU - 1.0e~12, t * maxU))
          val k = Int.max (p, Int.min (nCtrl - 1, Real.floor u + p))
          val seg = Array.tabulate (p + 1, fn j => ctrlAt (k - p + j))
          fun knot i =
            if i <= p then 0.0
            else if i >= nCtrl then maxU
            else Real.fromInt (i - p)
          fun deboor r =
            if r > p then ()
            else
              let
                fun inner j =
                  if j < r then ()
                  else
                    let
                      val idx = j + k - p
                      val k0 = knot idx
                      val k1 = knot (idx + 1 + p - r)
                      val denom = k1 - k0
                      val alpha = if denom > 1.0e~12 then (u - k0) / denom else 0.0
                      val a = Array.sub (seg, j - 1)
                      val b = Array.sub (seg, j)
                    in
                      Array.update (seg, j, G.lerpPt alpha (a, b));
                      inner (j - 1)
                    end
              in
                inner p;
                deboor (r + 1)
              end
        in
          deboor 1;
          Array.sub (seg, p)
        end
    end

  fun bundleHierarchical (opts : holten_options) (g : ('n, 'e) Graph.t, h : GraphHierarchy.t, lay : GraphGeom.layout)
      : GraphGeom.layout =
    let
      val beta = #beta opts
      val samples = #samples opts
      val () = GraphVizLimits.checkNodes (GraphVizLimits.defaultLimits, Vector.length (#nodes lay))
      val () = GraphVizLimits.checkEdges (GraphVizLimits.defaultLimits, Graph.edgeCount g)
      val () =
        if not (Real.isFinite beta) orelse beta < 0.0 orelse beta > 1.0 then
          raiseInvalid "GraphRoute.bundleHierarchical: beta must be in [0, 1]"
        else if samples < 2 then
          raiseInvalid "GraphRoute.bundleHierarchical: samples must be >= 2"
        else if samples > 4096 then
          raise GraphError.GraphError {
            code = GraphError.LimitExceeded,
            message = "GraphRoute.bundleHierarchical: samples exceeds limit 4096"
          }
        else ()

      val nodeMap = Vector.foldl (fn (ng : GraphGeom.node_geom, m) =>
        IntMap.insert (m, #node ng, ng)) IntMap.empty (#nodes lay)
      val clusterMap0 = Vector.foldl (fn (cg : GraphGeom.cluster_geom, m) =>
        IntMap.insert (m, #cluster cg, G.boxCenter (normBox (#box cg)))) IntMap.empty (#clusters lay)
      val cc = GraphHierarchy.clusterCount h
      val clusterCenters =
        let
          val m1 = List.foldl (fn ((cid, p), m) => IntMap.insert (m, cid, p)) clusterMap0 (#clusterCenterOverride opts)
          fun fill (cid, m) =
            if cid >= cc then m
            else
              case IntMap.find (m, cid) of
                SOME _ => fill (cid + 1, m)
              | NONE =>
                  let
                    val lvs = GraphHierarchy.leaves (h, cid)
                    val (sx, sy, cnt) = List.foldl (fn (u, (ax, ay, k)) =>
                      case IntMap.find (nodeMap, u) of
                        SOME ng => (ax + #x (#center ng), ay + #y (#center ng), k + 1)
                      | NONE => (ax, ay, k)) (0.0, 0.0, 0) lvs
                    val ctr =
                      if cnt > 0 then G.pt (sx / Real.fromInt cnt, sy / Real.fromInt cnt)
                      else G.origin
                  in
                    fill (cid + 1, IntMap.insert (m, cid, ctr))
                  end
        in
          fill (0, m1)
        end

      fun pathUpTo (c : GraphHierarchy.cluster_id, stop : GraphHierarchy.cluster_id, steps : int, acc) =
        let
          val p = getOpt (IntMap.find (clusterCenters, c), G.origin)
        in
          if c = stop orelse steps > cc then List.rev (p :: acc)
          else
            case GraphHierarchy.parent (h, c) of
              NONE => List.rev (p :: acc)
            | SOME par => pathUpTo (par, stop, steps + 1, p :: acc)
        end

      val ncH = GraphHierarchy.nodeCount h
      val edgesOut = List.foldr (fn ((eid, info), acc) =>
        if #src info = #dst info then
          case IntMap.find (nodeMap, #src info) of
            NONE => acc
          | SOME ng => routeSelfLoop {edge = eid, node = ng, portPos = NONE, portId = NONE,
                                      slotIndex = 0, slotCount = 1, loopOpts = defaultSelfLoop} :: acc
        else
          case (IntMap.find (nodeMap, #src info), IntMap.find (nodeMap, #dst info)) of
            (SOME src, SOME dst) =>
              let
                val pStart = #center src
                val pEnd = #center dst
                val ctrlPts =
                  if #src info >= 0 andalso #src info < ncH andalso #dst info >= 0 andalso #dst info < ncH then
                    let
                      val cU = GraphHierarchy.nodeCluster (h, #src info)
                      val cV = GraphHierarchy.nodeCluster (h, #dst info)
                      val lca = GraphHierarchy.lca (h, cU, cV)
                      val up = pathUpTo (cU, lca, 0, [])
                      val down =
                        case List.rev (pathUpTo (cV, lca, 0, [])) of
                          _ :: tl => tl
                        | [] => []
                    in
                      dedupPts ([pStart] @ up @ down @ [pEnd], 1.0e~4)
                    end
                  else [pStart, pEnd]
                val nCtrl = List.length ctrlPts
                fun buildCtrl (_, [], outRev) = Vector.fromList (List.rev outRev)
                  | buildCtrl (i, p :: rest, outRev) =
                      let
                        val t = if nCtrl <= 1 then 0.0 else Real.fromInt i / Real.fromInt (nCtrl - 1)
                        val pLin = G.lerpPt t (pStart, pEnd)
                      in
                        buildCtrl (i + 1, rest, G.lerpPt beta (pLin, p) :: outRev)
                      end
                val ctrlVec = buildCtrl (0, ctrlPts, [])
                val sampled = List.tabulate (samples + 1, fn i =>
                  evalUniformCubicBSpline (ctrlVec, Real.fromInt i / Real.fromInt samples))
                val segs0 = polyToLines sampled
                val segs = clipEdgeEndpoints {src = src, dst = dst, srcPort = NONE, dstPort = NONE, segments = segs0}
                val eg : GraphGeom.edge_geom = {
                  edge = eid,
                  segments = segs,
                  bendPoints = interiorPoints sampled,
                  junctionPoints = [],
                  srcPort = NONE,
                  dstPort = NONE
                }
              in
                eg :: acc
              end
          | _ => acc) [] (Graph.edges g)
    in
      GraphGeom.makeLayout {
        nodes = #nodes lay,
        ports = #ports lay,
        clusters = #clusters lay,
        edges = Vector.fromList edgesOut,
        labels = #labels lay
      }
    end

  (* ---- FDEB force-directed edge bundling ---- *)

  fun bundleForceDirected (opts : fdeb_options) (g : ('n, 'e) Graph.t, lay : GraphGeom.layout)
      : GraphGeom.layout =
    let
      val () = GraphVizLimits.checkNodes (GraphVizLimits.defaultLimits, Vector.length (#nodes lay))
      val () = GraphVizLimits.checkEdges (GraphVizLimits.defaultLimits, Graph.edgeCount g)
      val () =
        if #cycles opts < 0 orelse #initialSteps opts < 0 orelse #initialSubdivisions opts < 1
           orelse not (Real.isFinite (#stepSize opts)) orelse #stepSize opts < 0.0
           orelse not (Real.isFinite (#compatibilityThreshold opts))
           orelse not (Real.isFinite (#springConstant opts)) orelse #springConstant opts < 0.0 then
          raiseInvalid "GraphRoute.bundleForceDirected: invalid options"
        else if #cycles opts > 16 orelse #initialSteps opts > 5000 orelse #initialSubdivisions opts > 256 then
          raise GraphError.GraphError {
            code = GraphError.LimitExceeded,
            message = "GraphRoute.bundleForceDirected: cycles/steps/subdivisions exceeds safe limits"
          }
        else ()
      val nodeMap = Vector.foldl (fn (ng : GraphGeom.node_geom, m) =>
        IntMap.insert (m, #node ng, ng)) IntMap.empty (#nodes lay)
      val allEdges = Graph.edges g
      val nonLoops = List.filter (fn (_, info) =>
        #src info <> #dst info
        andalso Option.isSome (IntMap.find (nodeMap, #src info))
        andalso Option.isSome (IntMap.find (nodeMap, #dst info))) allEdges
      val m = List.length nonLoops
    in
      if m < 2 then
        routeEdges (withMode RouteStraight defaultOptions) (g, lay)
      else
        let
          val ev = Vector.fromList nonLoops
          fun endpoints idx =
            let
              val (_, info) = Vector.sub (ev, idx)
              val s = valOf (IntMap.find (nodeMap, #src info))
              val d = valOf (IntMap.find (nodeMap, #dst info))
            in
              (#center s, #center d, s, d)
            end

          fun edgeCompatibility (i, j) =
            let
              val (p0, p1, _, _) = endpoints i
              val (q0, q1, _, _) = endpoints j
              val vp = G.subPt (p1, p0)
              val vq = G.subPt (q1, q0)
              val lp = G.norm vp
              val lq = G.norm vq
            in
              if not (Real.isFinite lp andalso Real.isFinite lq)
                 orelse lp <= 1.0e~6 orelse lq <= 1.0e~6 then 0.0
              else
                let
                  val ca = Real.abs (G.dot (vp, vq) / (lp * lq))
                  val lAvg = 0.5 * (lp + lq)
                  val cs = 2.0 / (lAvg / Real.min (lp, lq) + Real.max (lp, lq) / lAvg)
                  val mp = G.lerpPt 0.5 (p0, p1)
                  val mq = G.lerpPt 0.5 (q0, q1)
                  val cp = lAvg / (lAvg + G.dist (mp, mq))
                  fun vis (a0, a1, laLen, b0, b1) =
                    let
                      val va = G.subPt (a1, a0)
                      val uVa = G.scaleVec (1.0 / laLen, va)
                      fun proj p =
                        let val t = G.dot (G.subPt (p, a0), uVa)
                        in G.addVec (a0, G.scaleVec (t, uVa)) end
                      val i0 = proj b0
                      val i1 = proj b1
                      val im = G.lerpPt 0.5 (i0, i1)
                      val li = G.dist (i0, i1)
                      val ma = G.lerpPt 0.5 (a0, a1)
                    in
                      if not (Real.isFinite li) orelse li <= 1.0e~6 then 0.0
                      else Real.max (0.0, 1.0 - 2.0 * G.dist (ma, im) / li)
                    end
                  val cv = Real.min (vis (p0, p1, lp, q0, q1), vis (q0, q1, lq, p0, p1))
                  val res = ca * cs * cp * cv
                in
                  if Real.isFinite res then res else 0.0
                end
            end

          (* Precompute compatible pairs (spatial R-tree + neighbor cap for huge graphs). *)
          val compatAdj = Array.array (m, [] : (int * real * bool) list)
          val thresh = #compatibilityThreshold opts
          val () =
            if m <= 512 then
              let
                fun outer i =
                  if i >= m then ()
                  else
                    let
                      val (p0, p1, _, _) = endpoints i
                      val vp = G.subPt (p1, p0)
                      fun inner j =
                        if j >= m then ()
                        else
                          let
                            val c = edgeCompatibility (i, j)
                          in
                            if c >= thresh then
                              let
                                val (q0, q1, _, _) = endpoints j
                                val sameDir = G.dot (vp, G.subPt (q1, q0)) >= 0.0
                              in
                                Array.update (compatAdj, i, (j, c, sameDir) :: Array.sub (compatAdj, i));
                                Array.update (compatAdj, j, (i, c, sameDir) :: Array.sub (compatAdj, j))
                              end
                            else ();
                            inner (j + 1)
                          end
                    in
                      inner (i + 1);
                      outer (i + 1)
                    end
              in
                outer 0
              end
            else
              let
                val edgeEntries = Vector.tabulate (m, fn i =>
                  let val (p0, p1, _, _) = endpoints i
                      val b = if G.isFinitePoint p0 andalso G.isFinitePoint p1 then segBBox (p0, p1)
                              else {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0}
                  in (i, b) end)
                val edgeRt = Geom2dSpatial.bulkLoadRtree edgeEntries
                val degCnt = Array.array (m, 0)
                val maxCompatDeg = 64
                fun outer i =
                  if i >= m then ()
                  else
                    let
                      val (p0, p1, _, _) = endpoints i
                      val vp = G.subPt (p1, p0)
                      val lp = G.norm vp
                      val pad = if Real.isFinite lp then Real.max (10.0, 0.5 * lp) else 10.0
                      val qBox = G.padBox pad (#2 (Vector.sub (edgeEntries, i)))
                      val hits = Geom2dSpatial.queryRtreeBox (edgeRt, qBox)
                    in
                      List.app (fn j =>
                        if j > i andalso Array.sub (degCnt, i) < maxCompatDeg
                           andalso Array.sub (degCnt, j) < maxCompatDeg then
                          let val c = edgeCompatibility (i, j)
                          in
                            if c >= thresh then
                              let
                                val (q0, q1, _, _) = endpoints j
                                val sameDir = G.dot (vp, G.subPt (q1, q0)) >= 0.0
                              in
                                Array.update (compatAdj, i, (j, c, sameDir) :: Array.sub (compatAdj, i));
                                Array.update (compatAdj, j, (i, c, sameDir) :: Array.sub (compatAdj, j));
                                Array.update (degCnt, i, Array.sub (degCnt, i) + 1);
                                Array.update (degCnt, j, Array.sub (degCnt, j) + 1)
                              end
                            else ()
                          end
                        else ()) hits;
                      outer (i + 1)
                    end
              in
                outer 0
              end

          fun initPoly (idx, subCount) =
            let
              val (p0, p1, _, _) = endpoints idx
              val k = subCount + 1
            in
              Array.tabulate (k + 1, fn i => G.lerpPt (Real.fromInt i / Real.fromInt k) (p0, p1))
            end

          val polys = Array.tabulate (m, fn i => initPoly (i, #initialSubdivisions opts))

          fun subdividePoly (arr : G.point array) : G.point array =
            let
              val n = Array.length arr
            in
              if n >= 129 then arr
              else
                let val newN = 2 * n - 1
                in
                  Array.tabulate (newN, fn i =>
                    if i mod 2 = 0 then Array.sub (arr, i div 2)
                    else G.lerpPt 0.5 (Array.sub (arr, i div 2), Array.sub (arr, i div 2 + 1)))
                end
            end

          fun runCycle (cIdx, steps, stepSz) =
            if cIdx >= #cycles opts then ()
            else
              let
                fun stepLoop s =
                  if s >= steps then ()
                  else
                    let
                      val forces = Array.tabulate (m, fn i =>
                        Array.array (Array.length (Array.sub (polys, i)), G.zeroVec))
                      val () =
                        let
                          fun perEdge i =
                            if i >= m then ()
                            else
                              let
                                val pi = Array.sub (polys, i)
                                val k = Array.length pi
                                val fi = Array.sub (forces, i)
                                val edgeLen = G.dist (Array.sub (pi, 0), Array.sub (pi, k - 1))
                                val kp = #springConstant opts * 2.0
                                fun perPt p =
                                  if p >= k - 1 then ()
                                  else
                                    let
                                      val cur = Array.sub (pi, p)
                                      val spring = G.scaleVec (kp,
                                        G.addVecs (G.subPt (Array.sub (pi, p - 1), cur),
                                                   G.subPt (Array.sub (pi, p + 1), cur)))
                                      val elec = List.foldl (fn ((j, comp, sameDir), acc) =>
                                        let
                                          val pj = Array.sub (polys, j)
                                          val qIdx = if sameDir then p else k - 1 - p
                                          val q = Array.sub (pj, Int.max (0, Int.min (Array.length pj - 1, qIdx)))
                                          val dv = G.subPt (q, cur)
                                          val d = G.norm dv
                                        in
                                          if d > 1.0e~4 then
                                            G.addVecs (acc, G.scaleVec (comp * edgeLen / (d * (d + 1.0)), dv))
                                          else acc
                                        end) G.zeroVec (Array.sub (compatAdj, i))
                                    in
                                      Array.update (fi, p, G.addVecs (spring, elec));
                                      perPt (p + 1)
                                    end
                              in
                                perPt 1;
                                perEdge (i + 1)
                              end
                        in
                          perEdge 0
                        end
                      val () =
                        let
                          fun apply i =
                            if i >= m then ()
                            else
                              let
                                val pi = Array.sub (polys, i)
                                val fi = Array.sub (forces, i)
                                val k = Array.length pi
                                fun appPt p =
                                  if p >= k - 1 then ()
                                  else
                                    let
                                      val f = Array.sub (fi, p)
                                      val fnrm = G.norm f
                                      val capped =
                                        if not (Real.isFinite fnrm) then G.zeroVec
                                        else if fnrm * stepSz > 12.0 then G.scaleVec (12.0 / (fnrm * stepSz), f)
                                        else f
                                      val nextPt = G.addVec (Array.sub (pi, p), G.scaleVec (stepSz, capped))
                                    in
                                      if G.isFinitePoint nextPt then Array.update (pi, p, nextPt) else ();
                                      appPt (p + 1)
                                    end
                              in
                                appPt 1;
                                apply (i + 1)
                              end
                        in
                          apply 0
                        end
                    in
                      stepLoop (s + 1)
                    end
                val () = stepLoop 0
              in
                if cIdx + 1 < #cycles opts then
                  let
                    fun subAll i =
                      if i >= m then ()
                      else (Array.update (polys, i, subdividePoly (Array.sub (polys, i))); subAll (i + 1))
                  in
                    subAll 0;
                    runCycle (cIdx + 1, Int.max (4, (steps * 2) div 3), 0.5 * stepSz)
                  end
                else ()
              end

          val () = runCycle (0, #initialSteps opts, #stepSize opts)
          val bundledMap = ref (IntMap.empty : GraphGeom.edge_geom IntMap.map)
          val () =
            let
              fun build i =
                if i >= m then ()
                else
                  let
                    val (eid, _) = Vector.sub (ev, i)
                    val (_, _, src, dst) = endpoints i
                    val arr = Array.sub (polys, i)
                    val pts = List.tabulate (Array.length arr, fn j => Array.sub (arr, j))
                    val segs = clipEdgeEndpoints {
                      src = src, dst = dst, srcPort = NONE, dstPort = NONE,
                      segments = polyToLines pts
                    }
                    val eg : GraphGeom.edge_geom = {
                      edge = eid,
                      segments = segs,
                      bendPoints = interiorPoints pts,
                      junctionPoints = [],
                      srcPort = NONE,
                      dstPort = NONE
                    }
                  in
                    bundledMap := IntMap.insert (!bundledMap, eid, eg);
                    build (i + 1)
                  end
            in
              build 0
            end
          val outEdges = List.foldr (fn ((eid, info), acc) =>
            case IntMap.find (!bundledMap, eid) of
              SOME eg => eg :: acc
            | NONE =>
                if #src info = #dst info then
                  case IntMap.find (nodeMap, #src info) of
                    SOME ng => routeSelfLoop {edge = eid, node = ng, portPos = NONE, portId = NONE,
                                              slotIndex = 0, slotCount = 1, loopOpts = defaultSelfLoop} :: acc
                  | NONE => acc
                else acc) [] allEdges
        in
          GraphGeom.makeLayout {
            nodes = #nodes lay,
            ports = #ports lay,
            clusters = #clusters lay,
            edges = Vector.fromList outEdges,
            labels = #labels lay
          }
        end
    end
end
