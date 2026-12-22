(* Conflict-free label placement for internal/external node labels (including
   LaTeX math and DrawTable records), port labels, edge midpoint/head/tail/curved
   labels, and greedy/LabelAdjust/annealing overlap elimination.

   Implements: GRAPH_LABEL *)
structure GraphLabel :> GRAPH_LABEL =
struct
  structure G = Geom2d

  datatype node_label_mode =
      NodeLabelInternal
    | NodeLabelExternal of GraphPort.compass option

  datatype edge_label_pos =
      EdgeLabelMidpoint
    | EdgeLabelHead
    | EdgeLabelTail
    | EdgeLabelExternal
    | EdgeLabelCurved

  datatype solver =
      LabelGreedyProfit
    | LabelAdjust
    | LabelAnnealing

  type node_label_spec = {
    text : string,
    mode : node_label_mode
  }

  type edge_label_spec = {
    text : string,
    pos : edge_label_pos
  }

  type options = {
    solver : solver,
    book : FontBook.t,
    typeface : FontBook.typeface_pair,
    nodeFontSizePt : real,
    edgeFontSizePt : real,
    portFontSizePt : real,
    clusterFontSizePt : real,
    paddingPt : real,
    edgeOffsetPt : real,
    portOffsetPt : real,
    maxWidthPt : real option,
    seed : Word64.word,
    maxIterations : int,
    nodeLabel : Graph.node_id -> node_label_spec option,
    edgeLabel : Graph.edge_id -> edge_label_spec option,
    portLabel : Graph.node_id * GraphPort.port_id -> string option,
    clusterLabel : GraphHierarchy.cluster_id -> string option,
    limits : GraphVizLimits.limits
  }

  type result = {
    layout : GraphGeom.layout,
    placedCount : int,
    overlapCount : int,
    movedCount : int
  }

  fun defaultOptions (book : FontBook.t) : options = {
    solver = LabelGreedyProfit,
    book = book,
    typeface = FontBook.latinModernPair,
    nodeFontSizePt = 10.0,
    edgeFontSizePt = 9.0,
    portFontSizePt = 8.0,
    clusterFontSizePt = 10.0,
    paddingPt = 3.0,
    edgeOffsetPt = 6.0,
    portOffsetPt = 4.0,
    maxWidthPt = NONE,
    seed = 0w42,
    maxIterations = 120,
    nodeLabel = fn _ => NONE,
    edgeLabel = fn _ => NONE,
    portLabel = fn _ => NONE,
    clusterLabel = fn _ => NONE,
    limits = GraphVizLimits.defaultLimits
  }

  fun withSolver (s : solver) (opts : options) : options = {
    solver = s,
    book = #book opts,
    typeface = #typeface opts,
    nodeFontSizePt = #nodeFontSizePt opts,
    edgeFontSizePt = #edgeFontSizePt opts,
    portFontSizePt = #portFontSizePt opts,
    clusterFontSizePt = #clusterFontSizePt opts,
    paddingPt = #paddingPt opts,
    edgeOffsetPt = #edgeOffsetPt opts,
    portOffsetPt = #portOffsetPt opts,
    maxWidthPt = #maxWidthPt opts,
    seed = #seed opts,
    maxIterations = #maxIterations opts,
    nodeLabel = #nodeLabel opts,
    edgeLabel = #edgeLabel opts,
    portLabel = #portLabel opts,
    clusterLabel = #clusterLabel opts,
    limits = #limits opts
  }

  fun raiseInvalid (msg : string) : 'a =
    raise GraphError.GraphError {code = GraphError.InvalidArgument, message = msg}

  fun checkPosFinite (name : string, x : real) : unit =
    if Real.isFinite x andalso x > 0.0 then ()
    else raiseInvalid ("GraphLabel: " ^ name ^ " must be finite and positive")

  fun checkNonNegFinite (name : string, x : real) : unit =
    if Real.isFinite x andalso x >= 0.0 then ()
    else raiseInvalid ("GraphLabel: " ^ name ^ " must be finite and non-negative")

  fun validateOptions (opts : options) : unit =
    (GraphVizLimits.validate (#limits opts);
     checkPosFinite ("nodeFontSizePt", #nodeFontSizePt opts);
     checkPosFinite ("edgeFontSizePt", #edgeFontSizePt opts);
     checkPosFinite ("portFontSizePt", #portFontSizePt opts);
     checkPosFinite ("clusterFontSizePt", #clusterFontSizePt opts);
     checkNonNegFinite ("paddingPt", #paddingPt opts);
     checkNonNegFinite ("edgeOffsetPt", #edgeOffsetPt opts);
     checkNonNegFinite ("portOffsetPt", #portOffsetPt opts);
     if #maxIterations opts < 0 then
       raiseInvalid "GraphLabel: maxIterations must be non-negative"
     else ())

  fun normBox (b : G.box) : G.box = {
    minX = Real.min (#minX b, #maxX b),
    minY = Real.min (#minY b, #maxY b),
    maxX = Real.max (#minX b, #maxX b),
    maxY = Real.max (#minY b, #maxY b)
  }

  fun layoutMixedPara ({book, typeface, fontSizePt, maxWidthPt} : {
        book : FontBook.t,
        typeface : FontBook.typeface_pair,
        fontSizePt : real,
        maxWidthPt : real option
      }) (text : string) : FontLayout.paragraph =
    let
      val wrapMode =
        case maxWidthPt of
          SOME _ => FontLayout.GreedyWrap
        | NONE => FontLayout.NoWrap
    in
      FontLayout.layoutMixedMath {
        book = book,
        typeface = typeface,
        sizePt = fontSizePt,
        maxWidthPt = maxWidthPt,
        lineHeightFactor = 1.15,
        baseDir = FontBidi.DirAuto,
        wrap = wrapMode,
        align = FontLayout.AlignCenter,
        tabularNums = true
      } text
    end

  fun measureText cfg (text : string) : G.size =
    if text = "" then {width = 0.0, height = 0.0}
    else
      let val para = layoutMixedPara cfg text
      in {width = Real.max (1.0, #widthPt para), height = Real.max (1.0, #heightPt para)} end

  (* ---- Edge arc sampling ---- *)

  fun sampleEdgeAt (segs : G.segment list, frac : real) : G.point * G.vec =
    let
      val lens = List.map (fn s =>
        if G.isFiniteSegment s then Real.max (0.0, G.segmentLength s) else 0.0) segs
      val tot = List.foldl op+ 0.0 lens
    in
      if tot <= 1.0e~9 orelse List.null segs then
        case segs of
          [] => (G.origin, G.vec (1.0, 0.0))
        | s :: _ => (G.segmentStart s, G.vec (1.0, 0.0))
      else
        let
          val target = Real.max (0.0, Real.min (tot, frac * tot))
          fun walk ([], [], _) = (G.segmentEnd (List.last segs), G.vec (1.0, 0.0))
            | walk (s :: ss, l :: ls, acc) =
                if target <= acc + l + 1.0e~9 orelse List.null ss then
                  let
                    val t = if l > 1.0e~9 then Real.max (0.0, Real.min (1.0, (target - acc) / l)) else 0.5
                    val pt = G.evalSegment (s, t)
                    val tan0 = G.tangentAt (s, t)
                    val tan = if G.norm tan0 > 1.0e~9 then G.normalize tan0 else G.vec (1.0, 0.0)
                  in
                    (pt, tan)
                  end
                else walk (ss, ls, acc + l)
            | walk _ = (G.origin, G.vec (1.0, 0.0))
        in
          walk (segs, lens, 0.0)
        end
    end

  (* ---- Geometry conflict scoring ---- *)

  fun boxOverlapArea (a0 : G.box, b0 : G.box, pad : real) : real =
    let
      val a = normBox a0
      val b = normBox b0
      val ox = Real.max (0.0, Real.min (#maxX a + pad, #maxX b) - Real.max (#minX a - pad, #minX b))
      val oy = Real.max (0.0, Real.min (#maxY a + pad, #maxY b) - Real.max (#minY a - pad, #minY b))
    in
      ox * oy
    end

  fun segIntersectsBox (b0 : G.box, p0 : G.point, p1 : G.point) : bool =
    let
      val b = normBox b0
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
      case clip (~dx, #x p0 - #minX b, 0.0, 1.0) of
        NONE => false
      | SOME (t0, t1) =>
          (case clip (dx, #maxX b - #x p0, t0, t1) of
             NONE => false
           | SOME (t0, t1) =>
               (case clip (~dy, #y p0 - #minY b, t0, t1) of
                  NONE => false
                | SOME (t0, t1) =>
                    (case clip (dy, #maxY b - #y p0, t0, t1) of
                       NONE => false
                     | SOME (t0, t1) => t1 >= t0)))
    end

  fun boxCenteredAt (cx : real, cy : real, sz : G.size) : G.box =
    {
      minX = cx - 0.5 * #width sz,
      minY = cy - 0.5 * #height sz,
      maxX = cx + 0.5 * #width sz,
      maxY = cy + 0.5 * #height sz
    }

  (* ---- Candidate generation ---- *)

  type cand = {
    box : G.box,
    anchor : G.point,
    angleRad : real,
    followPath : G.segment list option,
    prefPenalty : real
  }

  type label_item = {
    owner : GraphGeom.label_owner,
    text : string,
    size : G.size,
    movable : bool,
    primaryAnchor : G.point,
    candidates : cand vector,
    chosenIdx : int ref,
    curBox : G.box ref,
    curAnchor : G.point ref
  }

  fun allCompasses () : GraphPort.compass list = [
    GraphPort.CompassN, GraphPort.CompassS, GraphPort.CompassE, GraphPort.CompassW,
    GraphPort.CompassNE, GraphPort.CompassSE, GraphPort.CompassSW, GraphPort.CompassNW
  ]

  fun orderedCompasses (prefOpt : GraphPort.compass option) : GraphPort.compass list =
    case prefOpt of
      NONE => allCompasses ()
    | SOME c =>
        let val rest = List.filter (fn x => x <> c) (allCompasses ())
        in c :: rest end

  fun externalNodeCandidates (ng : GraphGeom.node_geom, sz : G.size, pad : real,
                              prefOpt : GraphPort.compass option) : cand list =
    let
      val bx = normBox (#box ng)
      val comps = orderedCompasses prefOpt
      val off = Real.max (3.0, pad)
      fun candFor (idx, comp) =
        let
          val (cx, cy) =
            case comp of
              GraphPort.CompassN => (0.5 * (#minX bx + #maxX bx), #minY bx - off - 0.5 * #height sz)
            | GraphPort.CompassS => (0.5 * (#minX bx + #maxX bx), #maxY bx + off + 0.5 * #height sz)
            | GraphPort.CompassE => (#maxX bx + off + 0.5 * #width sz, 0.5 * (#minY bx + #maxY bx))
            | GraphPort.CompassW => (#minX bx - off - 0.5 * #width sz, 0.5 * (#minY bx + #maxY bx))
            | GraphPort.CompassNE => (#maxX bx + off + 0.4 * #width sz, #minY bx - off - 0.4 * #height sz)
            | GraphPort.CompassSE => (#maxX bx + off + 0.4 * #width sz, #maxY bx + off + 0.4 * #height sz)
            | GraphPort.CompassSW => (#minX bx - off - 0.4 * #width sz, #maxY bx + off + 0.4 * #height sz)
            | GraphPort.CompassNW => (#minX bx - off - 0.4 * #width sz, #minY bx - off - 0.4 * #height sz)
            | GraphPort.CompassC => (#x (#center ng), #y (#center ng))
          val p = G.pt (cx, cy)
        in
          {
            box = boxCenteredAt (cx, cy, sz),
            anchor = p,
            angleRad = 0.0,
            followPath = NONE,
            prefPenalty = 2.0 * Real.fromInt idx
          }
        end
    in
      List.tabulate (List.length comps, fn i => candFor (i, List.nth (comps, i)))
    end

  fun portCandidates (pg : GraphGeom.port_geom, sz : G.size, portOff : real) : cand list =
    let
      val pos = #pos pg
      val nrm = GraphPort.sideNormal (#side pg)
      val outDir = if G.norm nrm > 1.0e~9 then nrm else G.vec (0.0, ~1.0)
      val tanDir = G.vec (~(#dy outDir), #dx outDir)
      val distOut = Real.max (3.0, portOff) + 0.5 * (Real.abs (#dx outDir) * #width sz + Real.abs (#dy outDir) * #height sz)
      val distTan = Real.max (3.0, portOff) + 0.5 * (Real.abs (#dx tanDir) * #width sz + Real.abs (#dy tanDir) * #height sz)
      val shifts = [
        (G.scaleVec (distOut, outDir), 0.0),
        (G.addVecs (G.scaleVec (distOut, outDir), G.scaleVec (distTan, tanDir)), 2.5),
        (G.addVecs (G.scaleVec (distOut, outDir), G.scaleVec (~distTan, tanDir)), 2.5),
        (G.scaleVec (~distOut, outDir), 5.0),
        (G.scaleVec (distTan, tanDir), 6.0),
        (G.scaleVec (~distTan, tanDir), 6.0)
      ]
    in
      List.map (fn (v, pen) =>
        let val p = G.addVec (pos, v)
        in
          {
            box = boxCenteredAt (#x p, #y p, sz),
            anchor = p,
            angleRad = 0.0,
            followPath = NONE,
            prefPenalty = pen
          }
        end) shifts
    end

  fun edgeCandidates (eg : GraphGeom.edge_geom, sz : G.size, posMode : edge_label_pos,
                      edgeOff : real) : cand list =
    let
      val segs = #segments eg
      val baseFrac =
        case posMode of
          EdgeLabelMidpoint => 0.5
        | EdgeLabelHead => 0.80
        | EdgeLabelTail => 0.20
        | EdgeLabelExternal => 0.5
        | EdgeLabelCurved => 0.5
      val fracs =
        case posMode of
          EdgeLabelMidpoint => [0.5, 0.42, 0.58, 0.34, 0.66]
        | EdgeLabelHead => [0.80, 0.72, 0.86, 0.64]
        | EdgeLabelTail => [0.20, 0.28, 0.14, 0.36]
        | EdgeLabelExternal => [0.5, 0.38, 0.62]
        | EdgeLabelCurved => [0.5]
      val baseOff =
        case posMode of
          EdgeLabelExternal => Real.max (6.0, 2.0 * edgeOff) + 0.5 * #height sz
        | EdgeLabelCurved => Real.max (3.0, edgeOff) + 0.4 * #height sz
        | _ => Real.max (3.0, edgeOff) + 0.45 * #height sz
      val followOpt =
        case posMode of
          EdgeLabelCurved => if List.null segs then NONE else SOME segs
        | _ => NONE
      val out = ref ([] : cand list)
      val () = List.app (fn f =>
        let
          val (pt, tan) = sampleEdgeAt (segs, f)
          val nLeft = G.vec (#dy tan, ~(#dx tan))
          val fPen = 12.0 * Real.abs (f - baseFrac)
          val mults =
            case posMode of
              EdgeLabelCurved => [1.0, ~1.0]
            | _ => [1.0, ~1.0, 1.8, ~1.8]
        in
          List.app (fn m =>
            let
              val c = G.addVec (pt, G.scaleVec (m * baseOff, nLeft))
              val mPen = 2.0 * (Real.abs m - 1.0)
            in
              out := {
                box = boxCenteredAt (#x c, #y c, sz),
                anchor = c,
                angleRad = 0.0,
                followPath = followOpt,
                prefPenalty = fPen + mPen
              } :: !out
            end) mults
        end) fracs
    in
      List.rev (!out)
    end

  (* ---- Solvers ---- *)

  fun buildNodeRtree (lay : GraphGeom.layout) : G.box vector * Geom2dSpatial.rtree =
    let
      val boxes = Vector.map (fn ng : GraphGeom.node_geom => normBox (#box ng)) (#nodes lay)
      val rt = Geom2dSpatial.bulkLoadRtree (Vector.tabulate (Vector.length boxes, fn i => (i, Vector.sub (boxes, i))))
    in
      (boxes, rt)
    end

  fun flattenEdgeSegs (lay : GraphGeom.layout) : (int * G.point * G.point * G.box) vector =
    let
      val acc = ref ([] : (int * G.point * G.point * G.box) list)
      val () = Vector.appi (fn (ei, eg : GraphGeom.edge_geom) =>
        List.app (fn s =>
          let
            val pts = G.flattenSegment (1.0, s)
            fun walk (a :: (rest as (b :: _))) =
                  let
                    val bx = {
                      minX = Real.min (#x a, #x b), minY = Real.min (#y a, #y b),
                      maxX = Real.max (#x a, #x b), maxY = Real.max (#y a, #y b)
                    }
                  in
                    acc := (ei, a, b, bx) :: !acc;
                    walk rest
                  end
              | walk _ = ()
          in
            walk pts
          end) (#segments eg)) (#edges lay)
    in
      Vector.fromList (List.rev (!acc))
    end

  fun scoreBox (nodeBoxes : G.box vector, nodeRt : Geom2dSpatial.rtree,
                edgeSegs : (int * G.point * G.point * G.box) vector,
                edgeRt : Geom2dSpatial.rtree,
                placedBoxes : (int * G.box) list,
                owner : GraphGeom.label_owner,
                bx : G.box, pad : real, prefPenalty : real) : real =
    let
      val qBox = G.padBox pad (normBox bx)
      val nodeHits = Geom2dSpatial.queryRtreeBox (nodeRt, qBox)
      val nodeOv = List.foldl (fn (ni, s) =>
        s + boxOverlapArea (bx, Vector.sub (nodeBoxes, ni), pad)) 0.0 nodeHits
      val edgeHits = Geom2dSpatial.queryRtreeBox (edgeRt, qBox)
      val edgeCross = List.foldl (fn (si, c) =>
        let
          val (_, a, b, _) = Vector.sub (edgeSegs, si)
          val skip =
            case owner of
              GraphGeom.LabelPort _ => false
            | _ => false
        in
          if not skip andalso segIntersectsBox (G.padBox (0.5 * pad) bx, a, b) then c + 1.0 else c
        end) 0.0 edgeHits
      val lblOv = List.foldl (fn ((_, pb), s) =>
        s + boxOverlapArea (bx, pb, pad)) 0.0 placedBoxes
    in
      120.0 * lblOv + 60.0 * nodeOv + 8.0 * edgeCross + prefPenalty
    end

  fun solveGreedyProfit (items : label_item vector, nodeBoxes, nodeRt, edgeSegs, edgeRt, pad : real) : int =
    let
      val placed = ref ([] : (int * G.box) list)
      val moved = ref 0
      (* Anchor immovable internal labels first. *)
      val () = Vector.appi (fn (i, it : label_item) =>
        if not (#movable it) then placed := (i, !(#curBox it)) :: !placed
        else ()) items
      val () = Vector.appi (fn (i, it : label_item) =>
        if #movable it then
          let
            val nc = Vector.length (#candidates it)
            fun bestCand (ci, bestIdx, bestScore) =
              if ci >= nc then (bestIdx, bestScore)
              else
                let
                  val c = Vector.sub (#candidates it, ci)
                  val sc = scoreBox (nodeBoxes, nodeRt, edgeSegs, edgeRt, !placed,
                                     #owner it, #box c, pad, #prefPenalty c)
                in
                  if sc < bestScore then bestCand (ci + 1, ci, sc)
                  else bestCand (ci + 1, bestIdx, bestScore)
                end
            val (bi, _) = bestCand (0, 0, Real.posInf)
            val chosen = Vector.sub (#candidates it, bi)
          in
            #chosenIdx it := bi;
            #curBox it := #box chosen;
            #curAnchor it := #anchor chosen;
            if bi <> 0 then moved := !moved + 1 else ();
            placed := (i, #box chosen) :: !placed
          end
        else ()) items
    in
      !moved
    end

  fun solveLabelAdjust (items : label_item vector, nodeBoxes : G.box vector, nodeRt : Geom2dSpatial.rtree,
                        pad : real, maxIters : int) : int =
    let
      val n = Vector.length items
      val movedFlags = Array.array (n, false)
      fun loop it =
        if it >= maxIters then ()
        else
          let
            val entries = Vector.tabulate (n, fn i => (i, !(#curBox (Vector.sub (items, i)))))
            val lrt = Geom2dSpatial.bulkLoadRtree entries
            val fx = Array.array (n, 0.0)
            val fy = Array.array (n, 0.0)
            val anyOv = ref false
            fun perItem i =
              if i >= n then ()
              else
                let
                  val itemI = Vector.sub (items, i)
                  val bi = normBox (!(#curBox itemI))
                  val ci = G.boxCenter bi
                  val wi = #maxX bi - #minX bi
                  val hi = #maxY bi - #minY bi
                  val lHits = Geom2dSpatial.queryRtreeBox (lrt, G.padBox pad bi)
                  val () = List.app (fn j =>
                    if j > i then
                      let
                        val itemJ = Vector.sub (items, j)
                      in
                        if #movable itemI orelse #movable itemJ then
                          let
                            val bj = normBox (!(#curBox itemJ))
                            val cj = G.boxCenter bj
                            val reqX = 0.5 * (wi + (#maxX bj - #minX bj)) + pad
                            val reqY = 0.5 * (hi + (#maxY bj - #minY bj)) + pad
                            val dx = #x cj - #x ci
                            val dy = #y cj - #y ci
                            val penX = reqX - Real.abs dx
                            val penY = reqY - Real.abs dy
                          in
                            if penX > 1.0e~5 andalso penY > 1.0e~5 then
                              let
                                val _ = anyOv := true
                                val (px, py) =
                                  if Real.abs dx <= 1.0e~5 andalso Real.abs dy <= 1.0e~5 then
                                    let val ang = 0.9 * Real.fromInt (i + j + 1)
                                    in (0.6 * reqX * Math.cos ang, 0.6 * reqY * Math.sin ang) end
                                  else if penX <= penY then
                                    (if dx >= 0.0 then 0.6 * penX else ~0.6 * penX, 0.0)
                                  else
                                    (0.0, if dy >= 0.0 then 0.6 * penY else ~0.6 * penY)
                              in
                                if #movable itemI andalso #movable itemJ then
                                  (Array.update (fx, i, Array.sub (fx, i) - 0.5 * px);
                                   Array.update (fy, i, Array.sub (fy, i) - 0.5 * py);
                                   Array.update (fx, j, Array.sub (fx, j) + 0.5 * px);
                                   Array.update (fy, j, Array.sub (fy, j) + 0.5 * py))
                                else if #movable itemI then
                                  (Array.update (fx, i, Array.sub (fx, i) - px);
                                   Array.update (fy, i, Array.sub (fy, i) - py))
                                else
                                  (Array.update (fx, j, Array.sub (fx, j) + px);
                                   Array.update (fy, j, Array.sub (fy, j) + py))
                              end
                            else ()
                          end
                        else ()
                      end
                    else ()) lHits
                  val () =
                    if #movable itemI then
                      let
                        val nHits = Geom2dSpatial.queryRtreeBox (nodeRt, G.padBox pad bi)
                      in
                        List.app (fn ni =>
                          let
                            val bn = Vector.sub (nodeBoxes, ni)
                            val cn = G.boxCenter bn
                            val reqX = 0.5 * (wi + (#maxX bn - #minX bn)) + pad
                            val reqY = 0.5 * (hi + (#maxY bn - #minY bn)) + pad
                            val dx = #x ci - #x cn
                            val dy = #y ci - #y cn
                            val penX = reqX - Real.abs dx
                            val penY = reqY - Real.abs dy
                          in
                            if penX > 1.0e~5 andalso penY > 1.0e~5 then
                              let
                                val _ = anyOv := true
                                val (px, py) =
                                  if penX <= penY then
                                    (if dx >= 0.0 then 0.7 * penX else ~0.7 * penX, 0.0)
                                  else
                                    (0.0, if dy >= 0.0 then 0.7 * penY else ~0.7 * penY)
                              in
                                Array.update (fx, i, Array.sub (fx, i) + px);
                                Array.update (fy, i, Array.sub (fy, i) + py)
                              end
                            else ()
                          end) nHits
                      end
                    else ()
                in
                  perItem (i + 1)
                end
            val () = perItem 0
          in
            if not (!anyOv) then ()
            else
              (Vector.appi (fn (i, it : label_item) =>
                 if #movable it then
                   let
                     val dx = Array.sub (fx, i)
                     val dy = Array.sub (fy, i)
                   in
                     if Real.abs dx > 1.0e~6 orelse Real.abs dy > 1.0e~6 then
                       (Array.update (movedFlags, i, true);
                        #curBox it := G.applyBox (G.translate (dx, dy), !(#curBox it));
                        #curAnchor it := G.pt (#x (!(#curAnchor it)) + dx, #y (!(#curAnchor it)) + dy))
                     else ()
                   end
                 else ()) items;
               loop (it + 1))
          end
      val () = if n > 0 then loop 0 else ()
    in
      Array.foldl (fn (b, s) => if b then s + 1 else s) 0 movedFlags
    end

  fun solveAnnealing (items : label_item vector, nodeBoxes, nodeRt, edgeSegs, edgeRt,
                      pad : real, seed : Word64.word, maxIters : int) : int =
    let
      val _ = solveGreedyProfit (items, nodeBoxes, nodeRt, edgeSegs, edgeRt, pad)
      val n = Vector.length items
      val movableIdxs = Vector.fromList (List.filter (fn i => #movable (Vector.sub (items, i)))
                                          (List.tabulate (n, fn i => i)))
      val nm = Vector.length movableIdxs
    in
      if nm = 0 orelse maxIters <= 0 then
        Vector.foldl (fn (it, c) => if !(#chosenIdx it) <> 0 then c + 1 else c) 0 items
      else
        let
          val rngRef = ref (Random.fromSeed seed)
          fun nextInt (lo, hi) =
            let val (v, g') = Random.int (lo, hi) (!rngRef)
            in rngRef := g'; v end
          fun nextReal () =
            let val (v, g') = Random.real (!rngRef)
            in rngRef := g'; v end
          fun totalCost () =
            let
              val placed = ref ([] : (int * G.box) list)
              fun loop (i, acc) =
                if i >= n then acc
                else
                  let
                    val it = Vector.sub (items, i)
                    val bx = !(#curBox it)
                    val pp =
                      if #movable it then
                        #prefPenalty (Vector.sub (#candidates it, !(#chosenIdx it)))
                      else 0.0
                    val c = scoreBox (nodeBoxes, nodeRt, edgeSegs, edgeRt, !placed,
                                      #owner it, bx, pad, pp)
                    val () = placed := (i, bx) :: !placed
                  in
                    loop (i + 1, acc + c)
                  end
            in
              loop (0, 0.0)
            end
          val curCost = ref (totalCost ())
          val bestCost = ref (!curCost)
          val bestBoxes = Array.tabulate (n, fn i => !(#curBox (Vector.sub (items, i))))
          val bestAnchors = Array.tabulate (n, fn i => !(#curAnchor (Vector.sub (items, i))))
          val bestChoices = Array.tabulate (n, fn i => !(#chosenIdx (Vector.sub (items, i))))
          val steps = Int.max (20, maxIters)
          fun anneal s =
            if s >= steps orelse !bestCost <= 1.0e~6 then ()
            else
              let
                val temp = 15.0 * (1.0 - Real.fromInt s / Real.fromInt steps) + 0.1
                val mi = Vector.sub (movableIdxs, nextInt (0, nm - 1))
                val it = Vector.sub (items, mi)
                val nc = Vector.length (#candidates it)
              in
                if nc <= 1 then anneal (s + 1)
                else
                  let
                    val oldIdx = !(#chosenIdx it)
                    val oldBox = !(#curBox it)
                    val oldAnc = !(#curAnchor it)
                    val newIdx = nextInt (0, nc - 1)
                    val cand = Vector.sub (#candidates it, newIdx)
                    val () =
                      (#chosenIdx it := newIdx;
                       #curBox it := #box cand;
                       #curAnchor it := #anchor cand)
                    val newCost = totalCost ()
                    val delta = newCost - !curCost
                    val accept =
                      delta <= 0.0 orelse nextReal () < Math.exp (~delta / temp)
                  in
                    if accept then
                      (curCost := newCost;
                       if newCost < !bestCost then
                         (bestCost := newCost;
                          Array.modifyi (fn (i, _) => !(#curBox (Vector.sub (items, i)))) bestBoxes;
                          Array.modifyi (fn (i, _) => !(#curAnchor (Vector.sub (items, i)))) bestAnchors;
                          Array.modifyi (fn (i, _) => !(#chosenIdx (Vector.sub (items, i)))) bestChoices)
                       else ())
                    else
                      (#chosenIdx it := oldIdx;
                       #curBox it := oldBox;
                       #curAnchor it := oldAnc);
                    anneal (s + 1)
                  end
              end
          val () = anneal 0
          val () = Vector.appi (fn (i, it : label_item) =>
            (#curBox it := Array.sub (bestBoxes, i);
             #curAnchor it := Array.sub (bestAnchors, i);
             #chosenIdx it := Array.sub (bestChoices, i))) items
        in
          Vector.foldl (fn (it, c) => if !(#chosenIdx it) <> 0 then c + 1 else c) 0 items
        end
    end

  (* ---- Public entry points ---- *)

  fun placeLabelsWithResult (opts : options) (g : ('n, 'e) Graph.t, lay : GraphGeom.layout) : result =
    let
      val () = validateOptions opts
      val () = GraphVizLimits.checkNodes (#limits opts, Vector.length (#nodes lay))
      val () = GraphVizLimits.checkEdges (#limits opts, Graph.edgeCount g)

      val itemList = ref ([] : label_item list)
      val nodeMeasureCfg = {
        book = #book opts, typeface = #typeface opts,
        fontSizePt = #nodeFontSizePt opts, maxWidthPt = #maxWidthPt opts
      }
      val edgeMeasureCfg = {
        book = #book opts, typeface = #typeface opts,
        fontSizePt = #edgeFontSizePt opts, maxWidthPt = #maxWidthPt opts
      }
      val portMeasureCfg = {
        book = #book opts, typeface = #typeface opts,
        fontSizePt = #portFontSizePt opts, maxWidthPt = #maxWidthPt opts
      }
      val clusterMeasureCfg = {
        book = #book opts, typeface = #typeface opts,
        fontSizePt = #clusterFontSizePt opts, maxWidthPt = #maxWidthPt opts
      }

      (* Node labels *)
      val () = Vector.app (fn ng : GraphGeom.node_geom =>
        case #nodeLabel opts (#node ng) of
          NONE => ()
        | SOME {text, mode} =>
            let
              val sz =
                case #shape ng of
                  GraphShape.Record =>
                    #size (GraphShape.layoutTableShape {
                      shape = GraphShape.Record, book = #book opts, typeface = #typeface opts,
                      fontSizePt = #nodeFontSizePt opts, label = text,
                      fill = NONE, stroke = Color.black, strokeWidthPt = 1.0, textColor = Color.black
                    })
                | GraphShape.MRecord =>
                    #size (GraphShape.layoutTableShape {
                      shape = GraphShape.MRecord, book = #book opts, typeface = #typeface opts,
                      fontSizePt = #nodeFontSizePt opts, label = text,
                      fill = NONE, stroke = Color.black, strokeWidthPt = 1.0, textColor = Color.black
                    })
                | GraphShape.UmlClass =>
                    #size (GraphShape.layoutTableShape {
                      shape = GraphShape.UmlClass, book = #book opts, typeface = #typeface opts,
                      fontSizePt = #nodeFontSizePt opts, label = text,
                      fill = NONE, stroke = Color.black, strokeWidthPt = 1.0, textColor = Color.black
                    })
                | _ => measureText nodeMeasureCfg text
            in
              case mode of
                NodeLabelInternal =>
                  let
                    val c = #center ng
                    val bx = boxCenteredAt (#x c, #y c, sz)
                    val cand0 : cand = {box = bx, anchor = c, angleRad = 0.0, followPath = NONE, prefPenalty = 0.0}
                  in
                    itemList := {
                      owner = GraphGeom.LabelNode (#node ng),
                      text = text,
                      size = sz,
                      movable = false,
                      primaryAnchor = c,
                      candidates = Vector.fromList [cand0],
                      chosenIdx = ref 0,
                      curBox = ref bx,
                      curAnchor = ref c
                    } :: !itemList
                  end
              | NodeLabelExternal pref =>
                  let
                    val cands = externalNodeCandidates (ng, sz, #paddingPt opts, pref)
                    val c0 = List.hd cands
                  in
                    itemList := {
                      owner = GraphGeom.LabelNode (#node ng),
                      text = text,
                      size = sz,
                      movable = true,
                      primaryAnchor = #anchor c0,
                      candidates = Vector.fromList cands,
                      chosenIdx = ref 0,
                      curBox = ref (#box c0),
                      curAnchor = ref (#anchor c0)
                    } :: !itemList
                  end
            end) (#nodes lay)

      (* Cluster labels *)
      val () = Vector.app (fn cg : GraphGeom.cluster_geom =>
        case #clusterLabel opts (#cluster cg) of
          NONE => ()
        | SOME text =>
            let
              val sz = measureText clusterMeasureCfg text
              val cbx = normBox (#box cg)
              val anc = getOpt (#labelPos cg, G.pt (0.5 * (#minX cbx + #maxX cbx), #minY cbx + 0.5 * #height sz + 4.0))
              val bx = boxCenteredAt (#x anc, #y anc, sz)
              val cand0 : cand = {box = bx, anchor = anc, angleRad = 0.0, followPath = NONE, prefPenalty = 0.0}
            in
              itemList := {
                owner = GraphGeom.LabelCluster (#cluster cg),
                text = text,
                size = sz,
                movable = false,
                primaryAnchor = anc,
                candidates = Vector.fromList [cand0],
                chosenIdx = ref 0,
                curBox = ref bx,
                curAnchor = ref anc
              } :: !itemList
            end) (#clusters lay)

      (* Port labels *)
      val () = Vector.app (fn pg : GraphGeom.port_geom =>
        case #portLabel opts (#node pg, #port pg) of
          NONE => ()
        | SOME text =>
            let
              val sz = measureText portMeasureCfg text
              val cands = portCandidates (pg, sz, #portOffsetPt opts)
              val c0 = List.hd cands
            in
              itemList := {
                owner = GraphGeom.LabelPort (#node pg, #port pg),
                text = text,
                size = sz,
                movable = true,
                primaryAnchor = #anchor c0,
                candidates = Vector.fromList cands,
                chosenIdx = ref 0,
                curBox = ref (#box c0),
                curAnchor = ref (#anchor c0)
              } :: !itemList
            end) (#ports lay)

      (* Edge labels *)
      val () = Vector.app (fn eg : GraphGeom.edge_geom =>
        case #edgeLabel opts (#edge eg) of
          NONE => ()
        | SOME {text, pos} =>
            let
              val sz = measureText edgeMeasureCfg text
              val cands = edgeCandidates (eg, sz, pos, #edgeOffsetPt opts)
              val c0 = List.hd cands
            in
              itemList := {
                owner = GraphGeom.LabelEdge (#edge eg),
                text = text,
                size = sz,
                movable = (case pos of EdgeLabelCurved => false | _ => true),
                primaryAnchor = #anchor c0,
                candidates = Vector.fromList cands,
                chosenIdx = ref 0,
                curBox = ref (#box c0),
                curAnchor = ref (#anchor c0)
              } :: !itemList
            end) (#edges lay)

      val items = Vector.fromList (List.rev (!itemList))
      val (nodeBoxes, nodeRt) = buildNodeRtree lay
      val edgeSegs = flattenEdgeSegs lay
      val edgeRt = Geom2dSpatial.bulkLoadRtree
        (Vector.tabulate (Vector.length edgeSegs, fn i => (i, #4 (Vector.sub (edgeSegs, i)))))

      val moved =
        case #solver opts of
          LabelGreedyProfit =>
            solveGreedyProfit (items, nodeBoxes, nodeRt, edgeSegs, edgeRt, #paddingPt opts)
        | LabelAdjust =>
            solveLabelAdjust (items, nodeBoxes, nodeRt, #paddingPt opts, #maxIterations opts)
        | LabelAnnealing =>
            solveAnnealing (items, nodeBoxes, nodeRt, edgeSegs, edgeRt, #paddingPt opts,
                            #seed opts, #maxIterations opts)

      val labelsOut = Vector.map (fn it : label_item =>
        let val cand = Vector.sub (#candidates it, !(#chosenIdx it))
        in
          {
            owner = #owner it,
            text = #text it,
            box = !(#curBox it),
            anchor = !(#curAnchor it),
            angleRad = #angleRad cand,
            followPath = #followPath cand
          }
        end) items

      val lay' = GraphGeom.makeLayout {
        nodes = #nodes lay,
        ports = #ports lay,
        clusters = #clusters lay,
        edges = #edges lay,
        labels = labelsOut
      }
      val ovCount = LayoutMetrics.labelOverlaps lay'
    in
      {
        layout = lay',
        placedCount = Vector.length labelsOut,
        overlapCount = ovCount,
        movedCount = moved
      }
    end

  fun placeLabels (opts : options) (g : ('n, 'e) Graph.t, lay : GraphGeom.layout) : GraphGeom.layout =
    #layout (placeLabelsWithResult opts (g, lay))

  fun resolveOverlaps (opts : options) (lay : GraphGeom.layout) : GraphGeom.layout =
    let
      val () = validateOptions opts
      val nodeBoxes0 = Vector.map (fn ng : GraphGeom.node_geom => normBox (#box ng)) (#nodes lay)
      val nodeMap = Vector.foldl (fn (ng : GraphGeom.node_geom, m) =>
        IntMap.insert (m, #node ng, ng)) IntMap.empty (#nodes lay)
      val (nodeBoxes, nodeRt) = buildNodeRtree lay
      val edgeSegs = flattenEdgeSegs lay
      val edgeRt = Geom2dSpatial.bulkLoadRtree
        (Vector.tabulate (Vector.length edgeSegs, fn i => (i, #4 (Vector.sub (edgeSegs, i)))))

      val items = Vector.map (fn lg : GraphGeom.label_geom =>
        let
          val bx = normBox (#box lg)
          val sz = G.boxSize bx
          val movable =
            case #owner lg of
              GraphGeom.LabelCluster _ => false
            | GraphGeom.LabelNode u =>
                (case IntMap.find (nodeMap, u) of
                   SOME ng => not (G.containsPoint (normBox (#box ng), #anchor lg))
                 | NONE => true)
            | _ =>
                (case #followPath lg of SOME _ => false | NONE => true)
          val c0 : cand = {
            box = bx, anchor = #anchor lg, angleRad = #angleRad lg,
            followPath = #followPath lg, prefPenalty = 0.0
          }
          val extraCands =
            if not movable then [c0]
            else
              let
                val stepX = Real.max (10.0, #width sz + #paddingPt opts)
                val stepY = Real.max (10.0, #height sz + #paddingPt opts)
                val deltas = [
                  (0.0, ~stepY, 1.5), (0.0, stepY, 1.5),
                  (stepX, 0.0, 2.0), (~stepX, 0.0, 2.0),
                  (stepX, ~stepY, 3.0), (~stepX, stepY, 3.0)
                ]
              in
                c0 :: List.map (fn (dx, dy, pen) => {
                  box = G.applyBox (G.translate (dx, dy), bx),
                  anchor = G.pt (#x (#anchor lg) + dx, #y (#anchor lg) + dy),
                  angleRad = #angleRad lg,
                  followPath = #followPath lg,
                  prefPenalty = pen
                }) deltas
              end
        in
          {
            owner = #owner lg,
            text = #text lg,
            size = sz,
            movable = movable,
            primaryAnchor = #anchor lg,
            candidates = Vector.fromList extraCands,
            chosenIdx = ref 0,
            curBox = ref bx,
            curAnchor = ref (#anchor lg)
          }
        end) (#labels lay)

      val _ =
        case #solver opts of
          LabelGreedyProfit =>
            solveGreedyProfit (items, nodeBoxes, nodeRt, edgeSegs, edgeRt, #paddingPt opts)
        | LabelAdjust =>
            solveLabelAdjust (items, nodeBoxes, nodeRt, #paddingPt opts, #maxIterations opts)
        | LabelAnnealing =>
            solveAnnealing (items, nodeBoxes, nodeRt, edgeSegs, edgeRt, #paddingPt opts,
                            #seed opts, #maxIterations opts)

      val labelsOut = Vector.map (fn it : label_item =>
        let val cand = Vector.sub (#candidates it, !(#chosenIdx it))
        in
          {
            owner = #owner it,
            text = #text it,
            box = !(#curBox it),
            anchor = !(#curAnchor it),
            angleRad = #angleRad cand,
            followPath = #followPath cand
          }
        end) items
    in
      GraphGeom.makeLayout {
        nodes = #nodes lay,
        ports = #ports lay,
        clusters = #clusters lay,
        edges = #edges lay,
        labels = labelsOut
      }
    end

  fun renderLabel {book, typeface, fontSizePt, paint, haloColor, haloWidthPt, label : GraphGeom.label_geom}
      : Draw.node =
    if #text label = "" then Draw.Empty
    else
      let
        val para = layoutMixedPara {
          book = book, typeface = typeface, fontSizePt = fontSizePt, maxWidthPt = NONE
        } (#text label)
        val rawNode =
          case #followPath label of
            SOME segs =>
              if List.null segs then
                let
                  val bx = normBox (#box label)
                  val org = G.pt (0.5 * (#minX bx + #maxX bx) - 0.5 * #widthPt para,
                                  0.5 * (#minY bx + #maxY bx) - 0.5 * #heightPt para)
                in
                  Draw.Paragraph {origin = org, paragraph = para, paint = paint}
                end
              else
                DrawTextPath.placeParagraphAlongPath {
                  path = segs,
                  paragraph = para,
                  paint = paint,
                  align = FontLayout.AlignCenter,
                  normalOffsetPt = 5.0,
                  upright = true
                }
          | NONE =>
              let
                val bx = normBox (#box label)
                val cx = 0.5 * (#minX bx + #maxX bx)
                val cy = 0.5 * (#minY bx + #maxY bx)
                val org = G.pt (cx - 0.5 * #widthPt para, cy - 0.5 * #heightPt para)
                val pNode = Draw.Paragraph {origin = org, paragraph = para, paint = paint}
              in
                if Real.abs (#angleRad label) <= 1.0e~5 then pNode
                else
                  let val deg = #angleRad label * (180.0 / Math.pi)
                  in Draw.Transform (G.rotateAroundDeg (deg, cx, cy), pNode) end
              end
      in
        case haloColor of
          SOME hc => Draw.labelHalo {haloColor = hc, haloWidthPt = haloWidthPt, node = rawNode}
        | NONE => rawNode
      end
end
