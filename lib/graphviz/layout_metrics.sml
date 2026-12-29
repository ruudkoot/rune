(* Quantitative aesthetic quality evaluator over resolved GraphGeom.layout
   instances: crossings, overlaps, edge length stats, stress, bends, angular
   resolution, area, aspect ratio, and symmetry.

   Implements: LAYOUT_METRICS *)
structure LayoutMetrics :> LAYOUT_METRICS =
struct
  structure G = Geom2d

  type t = {
    crossings : int,
    edgeNodeOverlaps : int,
    nodeOverlapArea : real,
    labelOverlaps : int,
    totalEdgeLength : real,
    meanEdgeLength : real,
    edgeLengthVariance : real,
    edgeLengthCv : real,
    normalizedStress : real,
    bendCount : int,
    minAngularResolutionDeg : real,
    bboxArea : real,
    aspectRatio : real,
    symmetryScore : real
  }

  (* ---- Small geometry helpers ---- *)

  fun isFiniteBox (b : G.box) : bool =
    Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
    andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)

  fun safeRealCompare (a : real, b : real) : order =
    if Real.isNan a then (if Real.isNan b then EQUAL else GREATER)
    else if Real.isNan b then LESS
    else Real.compare (a, b)

  fun normBox (b : G.box) : G.box = {
    minX = Real.min (#minX b, #maxX b),
    minY = Real.min (#minY b, #maxY b),
    maxX = Real.max (#minX b, #maxX b),
    maxY = Real.max (#minY b, #maxY b)
  }

  fun segBox (a : G.point, b : G.point) : G.box = {
    minX = Real.min (#x a, #x b),
    minY = Real.min (#y a, #y b),
    maxX = Real.max (#x a, #x b),
    maxY = Real.max (#y a, #y b)
  }

  fun ptsClose (a : G.point, b : G.point, eps : real) : bool =
    Real.abs (#x a - #x b) <= eps andalso Real.abs (#y a - #y b) <= eps

  fun flattenEdgePolyline (segs : G.segment list) : (G.point * G.point) list =
    let
      fun flattenOne seg =
        if not (G.isFiniteSegment seg) then []
        else
          case seg of
            G.SegLine (a, b) => if ptsClose (a, b, 1.0e~9) then [] else [(a, b)]
          | _ =>
              let
                val pts = G.flattenSegment (0.5, seg)
                fun pairs (p0 :: (rest as (p1 :: _)), acc) =
                      if not (G.isFinitePoint p0 andalso G.isFinitePoint p1)
                         orelse ptsClose (p0, p1, 1.0e~9) then pairs (rest, acc)
                      else pairs (rest, (p0, p1) :: acc)
                  | pairs (_, acc) = List.rev acc
              in
                pairs (pts, [])
              end
    in
      List.concat (List.map flattenOne segs)
    end

  fun onSegment (a : G.point, b : G.point, p : G.point) : bool =
    Real.abs (Geom2dMesh.orient2d (a, b, p)) <= 1.0e~9
    andalso #x p >= Real.min (#x a, #x b) - 1.0e~9
    andalso #x p <= Real.max (#x a, #x b) + 1.0e~9
    andalso #y p >= Real.min (#y a, #y b) - 1.0e~9
    andalso #y p <= Real.max (#y a, #y b) + 1.0e~9

  fun properSegIntersect (a : G.point, b : G.point, c : G.point, d : G.point) : bool =
    if ptsClose (a, c, 1.0e~6) orelse ptsClose (a, d, 1.0e~6)
       orelse ptsClose (b, c, 1.0e~6) orelse ptsClose (b, d, 1.0e~6)
    then false
    else
      let
        val o1 = Geom2dMesh.orient2d (a, b, c)
        val o2 = Geom2dMesh.orient2d (a, b, d)
        val o3 = Geom2dMesh.orient2d (c, d, a)
        val o4 = Geom2dMesh.orient2d (c, d, b)
        val straddle1 = (o1 > 0.0 andalso o2 < 0.0) orelse (o1 < 0.0 andalso o2 > 0.0)
        val straddle2 = (o3 > 0.0 andalso o4 < 0.0) orelse (o3 < 0.0 andalso o4 > 0.0)
      in
        if straddle1 andalso straddle2 then true
        else if (Real.abs o1 <= 1.0e~9 andalso onSegment (a, b, c))
                orelse (Real.abs o2 <= 1.0e~9 andalso onSegment (a, b, d))
                orelse (Real.abs o3 <= 1.0e~9 andalso onSegment (c, d, a))
                orelse (Real.abs o4 <= 1.0e~9 andalso onSegment (c, d, b))
        then true
        else false
      end

  fun crossings (lay : GraphGeom.layout) : int =
    let
      val edges = #edges lay
      val segEntries = ref ([] : {edgeIdx : int, a : G.point, b : G.point, box : G.box} list)
      val () = Vector.appi (fn (eIdx, eg : GraphGeom.edge_geom) =>
        List.app (fn (a, b) =>
          segEntries := {
            edgeIdx = eIdx,
            a = a,
            b = b,
            box = G.padBox 1.0e~6 (segBox (a, b))
          } :: !segEntries) (flattenEdgePolyline (#segments eg))) edges
      val segVec = Vector.fromList (List.rev (!segEntries))
      val nSeg = Vector.length segVec
    in
      if nSeg < 2 then 0
      else
        let
          val rtree = Geom2dSpatial.bulkLoadRtree (Vector.tabulate (nSeg, fn i => (i, #box (Vector.sub (segVec, i)))))
          val count = ref 0
          fun check i =
            if i >= nSeg then ()
            else
              let
                val si = Vector.sub (segVec, i)
                val hits = Geom2dSpatial.queryRtreeBox (rtree, #box si)
                val () = List.app (fn j =>
                  if j > i then
                    let val sj = Vector.sub (segVec, j)
                    in
                      if #edgeIdx si <> #edgeIdx sj
                         andalso properSegIntersect (#a si, #b si, #a sj, #b sj)
                      then count := !count + 1
                      else ()
                    end
                  else ()) hits
              in
                check (i + 1)
              end
          val () = check 0
        in
          !count
        end
    end

  (* Liang-Barsky segment vs axis-aligned box interior overlap check. *)
  fun segIntersectsBoxInterior (b : G.box, p0 : G.point, p1 : G.point) : bool =
    if not (isFiniteBox b andalso G.isFinitePoint p0 andalso G.isFinitePoint p1) then false
    else
      let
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

  fun countEdgeNodeOverlaps (endpointFn : Graph.edge_id * (G.point * G.point) option -> (Graph.node_id * Graph.node_id) option,
                             lay : GraphGeom.layout) : int =
    let
      val nodes = #nodes lay
      val edges = #edges lay
      val nNodes = Vector.length nodes
    in
      if nNodes = 0 orelse Vector.length edges = 0 then 0
      else
        let
          val nodeBoxes = Vector.tabulate (nNodes, fn i => (i, normBox (#box (Vector.sub (nodes, i)))))
          val finiteEntries = Vector.fromList (Vector.foldr (fn (e as (_, b), acc) =>
            if isFiniteBox b then e :: acc else acc) [] nodeBoxes)
          val rtree = Geom2dSpatial.bulkLoadRtree finiteEntries
          val seenNode = Array.array (nNodes, ~1)
          val total = ref 0
          val () = Vector.appi (fn (eIdx, eg : GraphGeom.edge_geom) =>
            let
              val poly = flattenEdgePolyline (#segments eg)
              val endPts =
                case poly of
                  [] => NONE
                | (a, _) :: _ =>
                    let val (_, b) = List.last poly
                    in SOME (a, b) end
              val inc = endpointFn (#edge eg, endPts)
              fun isIncident u =
                case inc of
                  SOME (s, d) => u = s orelse u = d
                | NONE => false
            in
              List.app (fn (a, b) =>
                let
                  val sBox = segBox (a, b)
                  val cands = Geom2dSpatial.queryRtreeBox (rtree, sBox)
                in
                  List.app (fn nIdx =>
                    if Array.sub (seenNode, nIdx) = eIdx then ()
                    else
                      let
                        val ng = Vector.sub (nodes, nIdx)
                      in
                        if isIncident (#node ng) then ()
                        else if segIntersectsBoxInterior (#2 (Vector.sub (nodeBoxes, nIdx)), a, b) then
                          (Array.update (seenNode, nIdx, eIdx);
                           total := !total + 1)
                        else ()
                      end) cands
                end) poly
            end) edges
        in
          !total
        end
    end

  fun edgeNodeOverlaps (g : ('n, 'e) Graph.t, lay : GraphGeom.layout) : int =
    countEdgeNodeOverlaps (fn (eid, _) =>
      Option.map (fn info => (#src info, #dst info)) (Graph.findEdge (g, eid)), lay)

  fun edgeNodeOverlapsGeom (lay : GraphGeom.layout) : int =
    let
      val nodes = #nodes lay
      val entries = Vector.fromList (Vector.foldri (fn (i, ng : GraphGeom.node_geom, acc) =>
        let val b = normBox (#box ng)
        in if isFiniteBox b then (i, G.padBox 1.0 b) :: acc else acc end) [] nodes)
      val rtree = Geom2dSpatial.bulkLoadRtree entries
      fun matchNode pt =
        if not (G.isFinitePoint pt) then NONE
        else
          let val hits = Geom2dSpatial.queryRtreePoint (rtree, pt, 1.0)
          in case hits of i :: _ => SOME (#node (Vector.sub (nodes, i))) | [] => NONE end
    in
      countEdgeNodeOverlaps (fn (_, endPts) =>
        case endPts of
          NONE => NONE
        | SOME (a, b) =>
            (case (matchNode a, matchNode b) of
               (SOME u, SOME v) => SOME (u, v)
             | _ => NONE), lay)
    end

  fun nodeOverlapArea (lay : GraphGeom.layout) : real =
    let
      val nodes = #nodes lay
      val n = Vector.length nodes
    in
      if n < 2 then 0.0
      else
        let
          val boxes = Vector.tabulate (n, fn i => normBox (#box (Vector.sub (nodes, i))))
          val finiteEntries = Vector.fromList (Vector.foldri (fn (i, b, acc) =>
            if isFiniteBox b then (i, b) :: acc else acc) [] boxes)
          val rtree = Geom2dSpatial.bulkLoadRtree finiteEntries
          val areaSum = ref 0.0
          fun loop i =
            if i >= n then ()
            else
              let
                val bi = Vector.sub (boxes, i)
              in
                if isFiniteBox bi then
                  let val hits = Geom2dSpatial.queryRtreeBox (rtree, bi)
                  in
                    List.app (fn j =>
                      if j > i then
                        case G.intersectBox (bi, Vector.sub (boxes, j)) of
                          SOME ov =>
                            let
                              val w = Real.max (0.0, #maxX ov - #minX ov)
                              val h = Real.max (0.0, #maxY ov - #minY ov)
                              val prod = w * h
                            in
                              if Real.isFinite prod then areaSum := !areaSum + prod else ()
                            end
                        | NONE => ()
                      else ()) hits
                  end
                else ();
                loop (i + 1)
              end
          val () = loop 0
        in
          if Real.isFinite (!areaSum) then !areaSum else 0.0
        end
    end

  fun labelOverlaps (lay : GraphGeom.layout) : int =
    let
      val labels = #labels lay
      val n = Vector.length labels
    in
      if n < 2 then 0
      else
        let
          val boxes = Vector.tabulate (n, fn i => normBox (#box (Vector.sub (labels, i))))
          val finiteEntries = Vector.fromList (Vector.foldri (fn (i, b, acc) =>
            if isFiniteBox b then (i, b) :: acc else acc) [] boxes)
          val rtree = Geom2dSpatial.bulkLoadRtree finiteEntries
          val count = ref 0
          fun loop i =
            if i >= n then ()
            else
              let
                val bi = Vector.sub (boxes, i)
              in
                if isFiniteBox bi then
                  let val hits = Geom2dSpatial.queryRtreeBox (rtree, bi)
                  in
                    List.app (fn j =>
                      if j > i then
                        case G.intersectBox (bi, Vector.sub (boxes, j)) of
                          SOME ov =>
                            if (#maxX ov - #minX ov) > 1.0e~6 andalso (#maxY ov - #minY ov) > 1.0e~6 then
                              count := !count + 1
                            else ()
                        | NONE => ()
                      else ()) hits
                  end
                else ();
                loop (i + 1)
              end
          val () = loop 0
        in
          !count
        end
    end

  fun edgeLengthStats (lay : GraphGeom.layout) : {total : real, mean : real, variance : real, cv : real, bends : int} =
    let
      val edges = #edges lay
      val m = Vector.length edges
    in
      if m = 0 then {total = 0.0, mean = 0.0, variance = 0.0, cv = 0.0, bends = 0}
      else
        let
          val lens = Vector.map (fn eg : GraphGeom.edge_geom =>
            List.foldl (fn (seg, acc) =>
              if not (G.isFiniteSegment seg) then acc
              else
                let val l = G.segmentLength seg
                in if Real.isFinite l andalso l >= 0.0 then acc + l else acc end)
              0.0 (#segments eg)) edges
          val bends = Vector.foldl (fn (eg : GraphGeom.edge_geom, acc) =>
            acc + List.length (#bendPoints eg)) 0 edges
          val total = Vector.foldl (fn (l, acc) => if Real.isFinite l then acc + l else acc) 0.0 lens
          val totalSafe = if Real.isFinite total then total else 0.0
          val mean = totalSafe / Real.fromInt m
          val sqDiff = Vector.foldl (fn (l, acc) =>
            let val d = (if Real.isFinite l then l else 0.0) - mean
            in acc + d * d end) 0.0 lens
          val variance =
            if Real.isFinite sqDiff then Real.max (0.0, sqDiff / Real.fromInt m) else 0.0
          val cv =
            if mean > 1.0e~12 andalso Real.isFinite mean then
              let
                val sqRel = Vector.foldl (fn (l, acc) =>
                  let val r = (if Real.isFinite l then l else 0.0) / mean - 1.0
                  in acc + r * r end) 0.0 lens
                val c = Math.sqrt (Real.max (0.0, sqRel / Real.fromInt m))
              in
                if Real.isFinite c then c else 0.0
              end
            else 0.0
        in
          {total = totalSafe, mean = mean, variance = variance, cv = cv, bends = bends}
        end
    end

  fun normalizedStress (g : ('n, 'e) Graph.t, lay : GraphGeom.layout) : real =
    let
      val layNodes = #nodes lay
      val k = Vector.length layNodes
    in
      if k < 2 orelse Graph.nodeCount g < 2 then 0.0
      else
        let
          val {csr, nodeToDense, ...} = Graph.toCsrWithMap (fn _ => 1.0) g
          val uView = GraphCsr.undirectedView (GraphCsr.fullView csr)
          val uCsr = GraphCsr.materialize uView
          val nCsr = GraphCsr.nodeCount uCsr

          val layoutIdxOfCsr = Array.array (nCsr, ~1)
          val () = Vector.appi (fn (li, ng : GraphGeom.node_geom) =>
            if Graph.hasNode (g, #node ng) then
              let val ci = nodeToDense (#node ng)
              in if ci >= 0 andalso ci < nCsr then Array.update (layoutIdxOfCsr, ci, li) else () end
            else ()) layNodes

          (* Iterative BFS from a layout source index. *)
          val distArr = Array.array (nCsr, ~1)
          val queueArr = Array.array (nCsr, 0)
          val touched = Array.array (nCsr, 0)

          fun bfsFrom (srcLayIdx : int, pairsAcc : (real * real) list) : (real * real) list =
            let
              val srcNodeId = #node (Vector.sub (layNodes, srcLayIdx))
            in
              if not (Graph.hasNode (g, srcNodeId)) then pairsAcc
              else
                let
                  val srcCsr = nodeToDense srcNodeId
                  val srcPos = #center (Vector.sub (layNodes, srcLayIdx))
                  val _ = Array.update (distArr, srcCsr, 0)
                  val _ = Array.update (queueArr, 0, srcCsr)
                  val _ = Array.update (touched, 0, srcCsr)
                  val tCount = ref 1
                  fun bfsLoop (head, tail) =
                    if head >= tail then ()
                    else
                      let
                        val u = Array.sub (queueArr, head)
                        val du = Array.sub (distArr, u)
                        val nextTail = GraphCsr.foldOut (fn (v, _, t) =>
                          if Array.sub (distArr, v) < 0 then
                            (Array.update (distArr, v, du + 1);
                             Array.update (queueArr, t, v);
                             Array.update (touched, !tCount, v);
                             tCount := !tCount + 1;
                             t + 1)
                          else t) tail (uCsr, u)
                      in
                        bfsLoop (head + 1, nextTail)
                      end
                  val () = bfsLoop (0, 1)

                  fun collect (ti, acc) =
                    if ti >= !tCount then acc
                    else
                      let
                        val vCsr = Array.sub (touched, ti)
                        val dGraph = Array.sub (distArr, vCsr)
                        val () = Array.update (distArr, vCsr, ~1)
                        val vLayIdx = Array.sub (layoutIdxOfCsr, vCsr)
                        val acc' =
                          if vLayIdx > srcLayIdx andalso dGraph > 0 then
                            let
                              val dstPos = #center (Vector.sub (layNodes, vLayIdx))
                            in
                              if G.isFinitePoint srcPos andalso G.isFinitePoint dstPos then
                                let val pDist = G.dist (srcPos, dstPos)
                                in
                                  if Real.isFinite pDist then (Real.fromInt dGraph, pDist) :: acc
                                  else acc
                                end
                              else acc
                            end
                          else acc
                      in
                        collect (ti + 1, acc')
                      end
                in
                  collect (0, pairsAcc)
                end
            end

          val maxSources = 128
          val srcIndices =
            if k <= maxSources then List.tabulate (k, fn i => i)
            else
              List.tabulate (maxSources, fn i =>
                Int.min (k - 1, Real.floor (Real.fromInt i * Real.fromInt k / Real.fromInt maxSources)))
          val pairs = List.foldl (fn (si, acc) => bfsFrom (si, acc)) [] srcIndices
        in
          case pairs of
            [] => 0.0
          | _ =>
              let
                val maxP = List.foldl (fn ((_, p), mx) => Real.max (mx, p)) 0.0 pairs
                val cnt = Real.fromInt (List.length pairs)
              in
                if maxP <= 1.0e~18 orelse not (Real.isFinite maxP) then 1.0
                else
                  let
                    val (numAlpha, denAlpha) =
                      List.foldl (fn ((d, p), (na, da)) =>
                        let
                          val r = (p / maxP) / d
                        in
                          (na + r, da + r * r)
                        end) (0.0, 0.0) pairs
                  in
                    if denAlpha <= 1.0e~18 orelse not (Real.isFinite denAlpha) then 1.0
                    else
                      let
                        val alpha = numAlpha / denAlpha
                        val err = List.foldl (fn ((d, p), acc) =>
                          let
                            val r = (p / maxP) / d
                            val diff = alpha * r - 1.0
                          in
                            acc + diff * diff
                          end) 0.0 pairs
                        val res = err / cnt
                      in
                        if Real.isFinite res then Real.max (0.0, res) else 1.0
                      end
                  end
              end
        end
    end

  fun normalizeAngleRad (a : real) : real =
    let
      val twoPi = 2.0 * Math.pi
      val r = Real.rem (a, twoPi)
    in
      if r >= Math.pi then r - twoPi
      else if r < ~Math.pi then r + twoPi
      else r
    end

  fun edgeEndDirections (eg : GraphGeom.edge_geom, fallbackStart : G.point option, fallbackEnd : G.point option)
      : (real * real) option =
    let
      fun firstNonZero [] = NONE
        | firstNonZero (s :: ss) =
            if not (G.isFiniteSegment s) then firstNonZero ss
            else
              case G.startAngleRad s of
                SOME a => if Real.isFinite a then SOME (normalizeAngleRad a) else firstNonZero ss
              | NONE => firstNonZero ss
      fun lastNonZero [] = NONE
        | lastNonZero [s] =
            if not (G.isFiniteSegment s) then NONE
            else
              (case G.endAngleRad s of
                 SOME a => if Real.isFinite a then SOME (normalizeAngleRad a) else NONE
               | NONE => NONE)
        | lastNonZero (s :: ss) =
            case lastNonZero ss of
              SOME a => SOME a
            | NONE =>
                if not (G.isFiniteSegment s) then NONE
                else
                  (case G.endAngleRad s of
                     SOME a => if Real.isFinite a then SOME (normalizeAngleRad a) else NONE
                   | NONE => NONE)
      val aStart = firstNonZero (#segments eg)
      val aEnd = lastNonZero (#segments eg)
      fun revAngle a = normalizeAngleRad (a + Math.pi)
    in
      case (aStart, aEnd) of
        (SOME s, SOME e) => SOME (s, revAngle e)
      | _ =>
          (case (fallbackStart, fallbackEnd) of
             (SOME p0, SOME p1) =>
               if not (G.isFinitePoint p0 andalso G.isFinitePoint p1) then NONE
               else
                 let val d = G.subPt (p1, p0)
                 in
                   if not (Real.isFinite (#dx d) andalso Real.isFinite (#dy d))
                      orelse (Real.abs (#dx d) <= 1.0e~12 andalso Real.abs (#dy d) <= 1.0e~12) then NONE
                   else
                     let val a = normalizeAngleRad (Math.atan2 (#dy d, #dx d))
                     in if Real.isFinite a then SOME (a, revAngle a) else NONE end
                 end
           | _ => NONE)
    end

  fun minAngularResolutionDeg (g : ('n, 'e) Graph.t, lay : GraphGeom.layout) : real =
    let
      val layNodes = #nodes lay
      val layEdges = #edges lay
      val nodeMap = Vector.foldl (fn (ng : GraphGeom.node_geom, m) =>
        IntMap.insert (m, #node ng, #center ng)) IntMap.empty layNodes

      fun addAngle (m, u, a) =
        if not (Real.isFinite a) then m
        else
          let
            val prev = getOpt (IntMap.find (m, u), [])
          in
            IntMap.insert (m, u, normalizeAngleRad a :: prev)
          end

      val angleMap = Vector.foldl (fn (eg : GraphGeom.edge_geom, m) =>
        case Graph.findEdge (g, #edge eg) of
          NONE => m
        | SOME info =>
            if #src info = #dst info then m
            else
              let
                val cSrc = IntMap.find (nodeMap, #src info)
                val cDst = IntMap.find (nodeMap, #dst info)
              in
                case edgeEndDirections (eg, cSrc, cDst) of
                  NONE => m
                | SOME (aOut, aIn) => addAngle (addAngle (m, #src info, aOut), #dst info, aIn)
              end) IntMap.empty layEdges

      val twoPi = 2.0 * Math.pi
      val minRad = IntMap.foldl (fn (angs, best) =>
        case angs of
          [] => best
        | [_] => best
        | _ =>
            let
              val sorted = ListSort.sort safeRealCompare angs
              val first = List.hd sorted
              fun minGap (a :: (rest as (b :: _)), cur) = minGap (rest, Real.min (cur, Real.max (0.0, b - a)))
                | minGap ([last], cur) = Real.min (cur, Real.max (0.0, (first + twoPi) - last))
                | minGap ([], cur) = cur
            in
              minGap (sorted, best)
            end) Math.pi angleMap
      val deg = minRad * 180.0 / Math.pi
    in
      if Real.isFinite deg then Real.max (0.0, Real.min (180.0, deg)) else 180.0
    end

  fun symmetryScore (lay : GraphGeom.layout) : real =
    let
      val nodes = #nodes lay
      val pts = Vector.fromList (Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        if G.isFinitePoint (#center ng) then #center ng :: acc else acc) [] nodes)
      val n = Vector.length pts
    in
      if n <= 1 then 1.0
      else
        let
          val (sx, sy) = Vector.foldl (fn (p, (ax, ay)) => (ax + #x p, ay + #y p)) (0.0, 0.0) pts
          val cx = sx / Real.fromInt n
          val cy = sy / Real.fromInt n
          val centeredRaw = Vector.map (fn p => G.pt (#x p - cx, #y p - cy)) pts
          val maxCoord = Vector.foldl (fn (p, m) =>
            Real.max (m, Real.max (Real.abs (#x p), Real.abs (#y p)))) 0.0 centeredRaw
        in
          if not (Real.isFinite maxCoord) orelse maxCoord <= 1.0e~9 then 1.0
          else
            let
              val invScale = 1.0 / maxCoord
              val centered = Vector.map (fn p => G.pt (#x p * invScale, #y p * invScale)) centeredRaw
              val (sxx, syy, sxy, r2Sum) = Vector.foldl (fn (p, (xx, yy, xy, r2)) =>
                let val x = #x p val y = #y p
                in (xx + x * x, yy + y * y, xy + x * y, r2 + x * x + y * y) end) (0.0, 0.0, 0.0, 0.0) centered
              val rmsR = Math.sqrt (r2Sum / Real.fromInt n)
            in
              if not (Real.isFinite rmsR) orelse rmsR <= 1.0e~9 then 1.0
              else
                let
                  val invSqrt2 = 1.0 / Math.sqrt 2.0
                  (* Principal axes of 2x2 covariance matrix. *)
                  val thetaPca = 0.5 * Math.atan2 (2.0 * sxy, sxx - syy)
                  val axes = [
                    (1.0, 0.0),
                    (0.0, 1.0),
                    (invSqrt2, invSqrt2),
                    (invSqrt2, ~invSqrt2),
                    (Math.cos thetaPca, Math.sin thetaPca),
                    (~(Math.sin thetaPca), Math.cos thetaPca)
                  ]
                  val useQuad = n > 64
                  val qt =
                    if useQuad then
                      SOME (Geom2dSpatial.buildQuadtree {quadrupole = false}
                        (Vector.tabulate (n, fn i => {id = i, pos = Vector.sub (centered, i), mass = 1.0})))
                    else NONE

                  fun nearestDist (q : G.point) : real =
                    case qt of
                      SOME tree =>
                        (case Geom2dSpatial.nearestKQuad (tree, q, 1) of
                           (_, d) :: _ => d
                         | [] => rmsR)
                    | NONE =>
                        Vector.foldl (fn (p, best) => Real.min (best, G.dist (q, p))) Real.posInf centered

                  fun scoreTransform (mapPt : G.point -> G.point) : real =
                    let
                      val errSum = Vector.foldl (fn (p, acc) => acc + nearestDist (mapPt p)) 0.0 centered
                      val meanErr = (errSum / Real.fromInt n) / rmsR
                    in
                      if Real.isFinite meanErr then Math.exp (~2.0 * meanErr) else 0.0
                    end

                  val reflBest = List.foldl (fn ((ux, uy), best) =>
                    let
                      (* Reflection across unit axis (ux, uy): p' = 2*(p.u)*u - p *)
                      fun reflect (p : G.point) =
                        let val d = #x p * ux + #y p * uy
                        in G.pt (2.0 * d * ux - #x p, 2.0 * d * uy - #y p) end
                    in
                      Real.max (best, scoreTransform reflect)
                    end) 0.0 axes

                  val invScore = scoreTransform (fn p => G.pt (~(#x p), ~(#y p)))
                  val best = Real.max (reflBest, invScore)
                in
                  if Real.isFinite best then Real.max (0.0, Real.min (1.0, best)) else 1.0
                end
            end
        end
    end

  fun bboxMetrics (lay : GraphGeom.layout) : real * real =
    case GraphGeom.computeBounds lay of
      G.EmptyBox => (0.0, 1.0)
    | G.Box b =>
        if not (isFiniteBox b) then (0.0, 1.0)
        else
          let
            val w = Real.max (0.0, #maxX b - #minX b)
            val h = Real.max (0.0, #maxY b - #minY b)
            val area = w * h
            val areaSafe = if Real.isFinite area then area else 0.0
            val aspect =
              if Real.isFinite w andalso Real.isFinite h andalso h > 1.0e~12 then
                let val a = w / h in if Real.isFinite a then a else 1.0 end
              else 1.0
          in
            (areaSafe, aspect)
          end

  fun evaluateCommon (lay : GraphGeom.layout, enOv : int, stress : real, angRes : real) : t =
    let
      val cr = crossings lay
      val nOv = nodeOverlapArea lay
      val lOv = labelOverlaps lay
      val lenStats = edgeLengthStats lay
      val (area, aspect) = bboxMetrics lay
      val sym = symmetryScore lay
    in
      {
        crossings = cr,
        edgeNodeOverlaps = enOv,
        nodeOverlapArea = nOv,
        labelOverlaps = lOv,
        totalEdgeLength = #total lenStats,
        meanEdgeLength = #mean lenStats,
        edgeLengthVariance = #variance lenStats,
        edgeLengthCv = #cv lenStats,
        normalizedStress = stress,
        bendCount = #bends lenStats,
        minAngularResolutionDeg = angRes,
        bboxArea = area,
        aspectRatio = aspect,
        symmetryScore = sym
      }
    end

  fun evaluate (g : ('n, 'e) Graph.t, lay : GraphGeom.layout) : t =
    evaluateCommon (lay,
                    edgeNodeOverlaps (g, lay),
                    normalizedStress (g, lay),
                    minAngularResolutionDeg (g, lay))

  fun evaluateLayout (lay : GraphGeom.layout) : t =
    evaluateCommon (lay,
                    edgeNodeOverlapsGeom lay,
                    0.0,
                    180.0)
end
