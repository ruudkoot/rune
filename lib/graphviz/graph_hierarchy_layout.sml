(* Space-filling and hierarchical packing layouts: squarified/strip/slice-and-dice
   treemaps (patchwork), radial sunburst, linear icicle, Wang-Collins circle
   packing, osage clustered arrays, and elk.disco component rectangle packing.

   Implements: GRAPH_HIERARCHY_LAYOUT *)
structure GraphHierarchyLayout :> GRAPH_HIERARCHY_LAYOUT =
struct
  structure G = Geom2d

  datatype hierarchy_mode =
      TreemapSquarified
    | TreemapStrip
    | TreemapSliceAndDice
    | PartitionSunburst
    | PartitionIcicle
    | CirclePack
    | OsageCluster
    | DiscoPacking

  datatype icicle_orientation =
      TopDown
    | BottomUp
    | LeftRight
    | RightLeft

  datatype pack_strategy =
      PackSkyline
    | PackGuillotine
    | PackAspectOptimal

  type sector_geom = {
    cluster : GraphHierarchy.cluster_id option,
    node : Graph.node_id option,
    center : G.point,
    innerRadius : real,
    outerRadius : real,
    startAngleRad : real,
    endAngleRad : real,
    depth : int
  }

  type circle_geom = {
    cluster : GraphHierarchy.cluster_id option,
    node : Graph.node_id option,
    center : G.point,
    radius : real,
    depth : int
  }

  type options = {
    mode : hierarchy_mode,
    orientation : icicle_orientation,
    packStrategy : pack_strategy,
    bounds : G.box,
    paddingPt : real,
    gapPt : real,
    innerRadiusPt : real,
    ringWidthPt : real,
    startAngleDeg : real,
    sweepDeg : real,
    targetAspect : real,
    clusterWeight : (GraphHierarchy.cluster_id -> real) option,
    nodeWeight : Graph.node_id -> real,
    defaultNodeSize : G.size,
    nodeSize : Graph.node_id -> G.size,
    limits : GraphVizLimits.limits
  }

  type result = {
    layout : GraphGeom.layout,
    sectors : sector_geom list,
    circles : circle_geom list,
    maxDepth : int
  }

  val defaultBounds : G.box = {minX = 0.0, minY = 0.0, maxX = 400.0, maxY = 300.0}

  val defaultOptions : options = {
    mode = TreemapSquarified,
    orientation = TopDown,
    packStrategy = PackSkyline,
    bounds = defaultBounds,
    paddingPt = 4.0,
    gapPt = 2.0,
    innerRadiusPt = 20.0,
    ringWidthPt = 28.0,
    startAngleDeg = ~90.0,
    sweepDeg = 360.0,
    targetAspect = 4.0 / 3.0,
    clusterWeight = NONE,
    nodeWeight = fn _ => 1.0,
    defaultNodeSize = {width = 24.0, height = 24.0},
    nodeSize = fn _ => {width = 24.0, height = 24.0},
    limits = GraphVizLimits.defaultLimits
  }

  val defaultSunburstOptions : options = {
    mode = PartitionSunburst,
    orientation = TopDown,
    packStrategy = PackSkyline,
    bounds = defaultBounds,
    paddingPt = 2.0,
    gapPt = 2.0,
    innerRadiusPt = 24.0,
    ringWidthPt = 30.0,
    startAngleDeg = ~90.0,
    sweepDeg = 360.0,
    targetAspect = 1.0,
    clusterWeight = NONE,
    nodeWeight = fn _ => 1.0,
    defaultNodeSize = {width = 24.0, height = 24.0},
    nodeSize = fn _ => {width = 24.0, height = 24.0},
    limits = GraphVizLimits.defaultLimits
  }

  val defaultIcicleOptions : options = {
    mode = PartitionIcicle,
    orientation = TopDown,
    packStrategy = PackSkyline,
    bounds = defaultBounds,
    paddingPt = 1.0,
    gapPt = 1.0,
    innerRadiusPt = 20.0,
    ringWidthPt = 28.0,
    startAngleDeg = ~90.0,
    sweepDeg = 360.0,
    targetAspect = 4.0 / 3.0,
    clusterWeight = NONE,
    nodeWeight = fn _ => 1.0,
    defaultNodeSize = {width = 24.0, height = 24.0},
    nodeSize = fn _ => {width = 24.0, height = 24.0},
    limits = GraphVizLimits.defaultLimits
  }

  val defaultCirclePackOptions : options = {
    mode = CirclePack,
    orientation = TopDown,
    packStrategy = PackSkyline,
    bounds = defaultBounds,
    paddingPt = 6.0,
    gapPt = 3.0,
    innerRadiusPt = 20.0,
    ringWidthPt = 28.0,
    startAngleDeg = 0.0,
    sweepDeg = 360.0,
    targetAspect = 1.0,
    clusterWeight = NONE,
    nodeWeight = fn _ => 1.0,
    defaultNodeSize = {width = 24.0, height = 24.0},
    nodeSize = fn _ => {width = 24.0, height = 24.0},
    limits = GraphVizLimits.defaultLimits
  }

  val defaultOsageOptions : options = {
    mode = OsageCluster,
    orientation = TopDown,
    packStrategy = PackSkyline,
    bounds = defaultBounds,
    paddingPt = 10.0,
    gapPt = 8.0,
    innerRadiusPt = 20.0,
    ringWidthPt = 28.0,
    startAngleDeg = 0.0,
    sweepDeg = 360.0,
    targetAspect = 1.25,
    clusterWeight = NONE,
    nodeWeight = fn _ => 1.0,
    defaultNodeSize = {width = 28.0, height = 22.0},
    nodeSize = fn _ => {width = 28.0, height = 22.0},
    limits = GraphVizLimits.defaultLimits
  }

  val defaultDiscoOptions : options = {
    mode = DiscoPacking,
    orientation = TopDown,
    packStrategy = PackAspectOptimal,
    bounds = defaultBounds,
    paddingPt = 8.0,
    gapPt = 12.0,
    innerRadiusPt = 20.0,
    ringWidthPt = 28.0,
    startAngleDeg = 0.0,
    sweepDeg = 360.0,
    targetAspect = 1.25,
    clusterWeight = NONE,
    nodeWeight = fn _ => 1.0,
    defaultNodeSize = {width = 28.0, height = 22.0},
    nodeSize = fn _ => {width = 28.0, height = 22.0},
    limits = GraphVizLimits.defaultLimits
  }

  (* ---- Validation helpers ---- *)

  fun checkNonNeg (nm : string, x : real) : unit =
    if not (Real.isFinite x) orelse x < 0.0 then
      GraphError.fail (GraphError.InvalidArgument, "GraphHierarchyLayout: invalid " ^ nm)
    else ()

  fun checkPos (nm : string, x : real) : unit =
    if not (Real.isFinite x) orelse x <= 0.0 then
      GraphError.fail (GraphError.InvalidArgument, "GraphHierarchyLayout: " ^ nm ^ " must be positive")
    else ()

  fun normalizeBox (b : G.box) : G.box = {
    minX = Real.min (#minX b, #maxX b),
    minY = Real.min (#minY b, #maxY b),
    maxX = Real.max (#minX b, #maxX b),
    maxY = Real.max (#minY b, #maxY b)
  }

  fun validateOptions (opts : options) : unit =
    (checkNonNeg ("paddingPt", #paddingPt opts);
     checkNonNeg ("gapPt", #gapPt opts);
     checkNonNeg ("innerRadiusPt", #innerRadiusPt opts);
     checkPos ("ringWidthPt", #ringWidthPt opts);
     checkPos ("targetAspect", #targetAspect opts);
     if not (Real.isFinite (#minX (#bounds opts)))
        orelse not (Real.isFinite (#minY (#bounds opts)))
        orelse not (Real.isFinite (#maxX (#bounds opts)))
        orelse not (Real.isFinite (#maxY (#bounds opts)))
     then GraphError.fail (GraphError.InvalidArgument, "GraphHierarchyLayout: non-finite bounds")
     else ();
     if not (Real.isFinite (#startAngleDeg opts))
        orelse not (Real.isFinite (#sweepDeg opts))
        orelse Real.abs (#sweepDeg opts) <= 1.0e~6
     then GraphError.fail (GraphError.InvalidArgument, "GraphHierarchyLayout: invalid angle settings")
     else ();
     if not (Real.isFinite (#width (#defaultNodeSize opts)))
        orelse #width (#defaultNodeSize opts) <= 0.0
        orelse not (Real.isFinite (#height (#defaultNodeSize opts)))
        orelse #height (#defaultNodeSize opts) <= 0.0
     then GraphError.fail (GraphError.InvalidArgument, "GraphHierarchyLayout: invalid defaultNodeSize")
     else ())

  fun safeRealCompare (a : real, b : real) : order =
    if Real.isNan a then (if Real.isNan b then EQUAL else GREATER)
    else if Real.isNan b then LESS
    else Real.compare (a, b)

  fun mapi (f : int * 'a -> 'b) (xs : 'a list) : 'b list =
    let
      fun go (_ : int, [] : 'a list, acc : 'b list) : 'b list = List.rev acc
        | go (i : int, y :: ys, acc) = go (i + 1, ys, f (i, y) :: acc)
    in
      go (0, xs, [])
    end

  fun sanitizeWeight (w : real) : real =
    if Real.isFinite w andalso w > 0.0 then w else 0.0

  fun sanitizeSize (opts : options, nid : Graph.node_id) : G.size =
    let
      val s = #nodeSize opts nid
      val dw = #width (#defaultNodeSize opts)
      val dh = #height (#defaultNodeSize opts)
      val w = if Real.isFinite (#width s) andalso #width s > 0.0 then #width s else dw
      val h = if Real.isFinite (#height s) andalso #height s > 0.0 then #height s else dh
    in
      {width = w, height = h}
    end

  fun safeInsetBox (b0 : G.box, pad : real) : G.box =
    let
      val b = normalizeBox b0
      val w = #maxX b - #minX b
      val h = #maxY b - #minY b
      val p = Real.min (pad, 0.35 * Real.min (w, h))
    in
      if p <= 0.0 then b
      else {minX = #minX b + p, minY = #minY b + p, maxX = #maxX b - p, maxY = #maxY b - p}
    end

  (* ---- Standalone Rectangle Packing (elk.disco) ---- *)

  fun packSkyline (gap : real, maxWidth : real, items : (int * real * real) list)
      : (int * G.box) list * G.size =
    let
      val sorted = ListSort.sort (fn ((i1, w1, h1), (i2, w2, h2)) =>
        case safeRealCompare (Real.max (w2, h2), Real.max (w1, h1)) of
          EQUAL => Int.compare (i1, i2)
        | ord => ord) items
      (* Skyline segments: (xStart, width, yTop) sorted ascending by xStart *)
      val segsRef = ref [(0.0, maxWidth, 0.0)]

      fun findSegY (xL, xR, segs) : real =
        List.foldl (fn ((sx, sw, sy), my) =>
          if sx + sw > xL + 1.0e~9 andalso sx < xR - 1.0e~9 then Real.max (my, sy)
          else my) 0.0 segs

      fun insertSkylineSeg (xL, xR, yTop, segs) : (real * real * real) list =
        let
          fun splitSeg (sx, sw, sy) =
            let val sx2 = sx + sw
            in
              if sx2 <= xL + 1.0e~9 orelse sx >= xR - 1.0e~9 then [(sx, sw, sy)]
              else
                let
                  val leftPart = if sx < xL - 1.0e~9 then [(sx, xL - sx, sy)] else []
                  val rightPart = if sx2 > xR + 1.0e~9 then [(xR, sx2 - xR, sy)] else []
                in
                  leftPart @ rightPart
                end
            end
          val chopped = List.concat (List.map splitSeg segs)
          val added = (xL, xR - xL, yTop) :: chopped
          val sortedSegs = ListSort.sort (fn ((a, _, _), (b, _, _)) => safeRealCompare (a, b)) added
          fun merge [] = []
            | merge [s] = [s]
            | merge ((x1, w1, y1) :: (rest as ((x2, w2, y2) :: tl))) =
                if Real.abs (y1 - y2) <= 1.0e~9 andalso Real.abs ((x1 + w1) - x2) <= 1.0e~9 then
                  merge ((x1, (x2 + w2) - x1, y1) :: tl)
                else
                  (x1, w1, y1) :: merge rest
        in
          merge sortedSegs
        end

      fun placeOne ((id, w, h), acc) =
        let
          val pw = w + gap
          val ph = h + gap
          val segs = !segsRef
          fun tryCand ([], bestX, bestY) = (bestX, bestY)
            | tryCand ((sx, _, _) :: rest, bestX, bestY) =
                if sx + pw > maxWidth + 1.0e~9 then tryCand (rest, bestX, bestY)
                else
                  let
                    val y = findSegY (sx, sx + pw, segs)
                  in
                    if y < bestY - 1.0e~9 orelse (Real.abs (y - bestY) <= 1.0e~9 andalso sx < bestX) then
                      tryCand (rest, sx, y)
                    else
                      tryCand (rest, bestX, bestY)
                  end
          val (bx, by) = tryCand (segs, Real.posInf, Real.posInf)
          val (fx, fy) =
            if Real.isFinite bx then (bx, by)
            else
              let
                val maxY = List.foldl (fn ((_, _, sy), my) => Real.max (my, sy)) 0.0 segs
              in
                (0.0, maxY)
              end
          val () = segsRef := insertSkylineSeg (fx, fx + pw, fy + ph, segs)
          val box = {minX = fx, minY = fy, maxX = fx + w, maxY = fy + h}
        in
          (id, box) :: acc
        end

      val placedRev = List.foldl placeOne [] sorted
      val placed = List.rev placedRev
      val (totW, totH) =
        List.foldl (fn ((_, b : G.box), (mw, mh)) =>
          (Real.max (mw, #maxX b), Real.max (mh, #maxY b))) (0.0, 0.0) placed
    in
      (placed, {width = totW, height = totH})
    end

  fun packGuillotine (gap : real, maxWidth : real, items : (int * real * real) list)
      : (int * G.box) list * G.size =
    let
      val maxDim = List.foldl (fn ((_, w, h), m) => Real.max (m, Real.max (w, h))) 1.0 items
      val invMax = if maxDim > 0.0 andalso Real.isFinite maxDim then 1.0 / maxDim else 1.0
      val sorted = ListSort.sort (fn ((i1, w1, h1), (i2, w2, h2)) =>
        case safeRealCompare ((w2 * invMax) * (h2 * invMax), (w1 * invMax) * (h1 * invMax)) of
          EQUAL => Int.compare (i1, i2)
        | ord => ord) items
      val sumH = List.foldl (fn ((_, _, h), s) => s + h + gap) 0.0 items
      val initMaxY =
        if Real.isFinite sumH andalso sumH > 0.0 then
          let val cap = 2.0 * sumH + 1.0
          in if Real.isFinite cap then Real.max (1.0e9, cap) else 1.0e9 end
        else 1.0e9
      val freeRef = ref [{minX = 0.0, minY = 0.0, maxX = maxWidth, maxY = initMaxY}]

      fun findBest (pw, ph, rects) =
        let
          fun scan ([], bestOpt) = bestOpt
            | scan (r :: rest, bestOpt) =
                let
                  val rw = #maxX r - #minX r
                  val rh = #maxY r - #minY r
                in
                  if pw <= rw + 1.0e~9 andalso ph <= rh + 1.0e~9 then
                    let
                      val shortFit = Real.min (rw - pw, rh - ph)
                      val yTop = #minY r
                      val score = (yTop, shortFit, #minX r)
                      val better =
                        case bestOpt of
                          NONE => true
                        | SOME (_, (by, bs, bx)) =>
                            yTop < by - 1.0e~9
                            orelse (Real.abs (yTop - by) <= 1.0e~9
                                    andalso (shortFit < bs - 1.0e~9
                                             orelse (Real.abs (shortFit - bs) <= 1.0e~9 andalso #minX r < bx)))
                    in
                      if better then scan (rest, SOME (r, score))
                      else scan (rest, bestOpt)
                    end
                  else scan (rest, bestOpt)
                end
        in
          scan (rects, NONE)
        end

      fun splitFree (r : G.box, pw : real, ph : real) : G.box list =
        let
          val rw = #maxX r - #minX r
          val rh = #maxY r - #minY r
          val remW = rw - pw
          val remH = rh - ph
        in
          if remW <= 1.0e~9 andalso remH <= 1.0e~9 then []
          else if remW > remH then
            (* Vertical split: right strip full height, bottom strip width pw *)
            (if remW > 1.0e~9 then [{minX = #minX r + pw, minY = #minY r, maxX = #maxX r, maxY = #maxY r}] else [])
            @ (if remH > 1.0e~9 then [{minX = #minX r, minY = #minY r + ph, maxX = #minX r + pw, maxY = #maxY r}] else [])
          else
            (if remH > 1.0e~9 then [{minX = #minX r, minY = #minY r + ph, maxX = #maxX r, maxY = #maxY r}] else [])
            @ (if remW > 1.0e~9 then [{minX = #minX r + pw, minY = #minY r, maxX = #maxX r, maxY = #minY r + ph}] else [])
        end

      fun removeOne (_, []) = []
        | removeOne (x : G.box, r :: rest) =
            if Real.abs (#minX x - #minX r) <= 1.0e~9
               andalso Real.abs (#minY x - #minY r) <= 1.0e~9
               andalso Real.abs (#maxX x - #maxX r) <= 1.0e~9
               andalso Real.abs (#maxY x - #maxY r) <= 1.0e~9
            then rest
            else r :: removeOne (x, rest)

      fun placeOne ((id, w, h), acc) =
        let
          val pw = w + gap
          val ph = h + gap
          val rects = !freeRef
        in
          case findBest (pw, ph, rects) of
            SOME (r, _) =>
              let
                val fx = #minX r
                val fy = #minY r
                val () = freeRef := splitFree (r, pw, ph) @ removeOne (r, rects)
              in
                (id, {minX = fx, minY = fy, maxX = fx + w, maxY = fy + h}) :: acc
              end
          | NONE =>
              (* Expand below current maxY *)
              let
                val maxY = List.foldl (fn ((_, b : G.box), my) => Real.max (my, #maxY b + gap)) 0.0 acc
              in
                (id, {minX = 0.0, minY = maxY, maxX = w, maxY = maxY + h}) :: acc
              end
        end

      val placed = List.rev (List.foldl placeOne [] sorted)
      val (totW, totH) =
        List.foldl (fn ((_, b : G.box), (mw, mh)) =>
          (Real.max (mw, #maxX b), Real.max (mh, #maxY b))) (0.0, 0.0) placed
    in
      (placed, {width = totW, height = totH})
    end

  fun packRects (strategy : pack_strategy) {gapPt, targetAspect} (rects : (int * G.size) list)
      : (int * G.box) list * G.size =
    let
      val () = checkNonNeg ("gapPt", gapPt)
      val () = checkPos ("targetAspect", targetAspect)
    in
      if List.null rects then ([], {width = 0.0, height = 0.0})
      else
        let
          val items = List.map (fn (id, s : G.size) =>
            let
              val () =
                if not (Real.isFinite (#width s)) orelse #width s < 0.0
                   orelse not (Real.isFinite (#height s)) orelse #height s < 0.0
                then GraphError.fail (GraphError.InvalidArgument, "GraphHierarchyLayout: negative or non-finite rect size")
                else ()
            in
              (id, #width s, #height s)
            end) rects
          val maxW = List.foldl (fn ((_, w, _), mx) => Real.max (mx, w + gapPt)) 0.0 items
          val maxDim = List.foldl (fn ((_, w, h), mx) => Real.max (mx, Real.max (w + gapPt, h + gapPt))) 1.0 items
          val invD = if maxDim > 0.0 andalso Real.isFinite maxDim then 1.0 / maxDim else 1.0
          val sumW = List.foldl (fn ((_, w, _), sm) => sm + w + gapPt) 0.0 items
          val scaledArea = List.foldl (fn ((_, w, h), sm) =>
            sm + ((w + gapPt) * invD) * ((h + gapPt) * invD)) 0.0 items
          val idealW0 = Math.sqrt (Real.max (1.0e~12, scaledArea * targetAspect)) * maxDim
          val idealW =
            if Real.isFinite idealW0 then Real.max (maxW, idealW0)
            else Real.max (maxW, 1.0)
          val totArea = scaledArea * maxDim * maxDim
        in
          case strategy of
            PackSkyline => packSkyline (gapPt, idealW, items)
          | PackGuillotine => packGuillotine (gapPt, idealW, items)
          | PackAspectOptimal =>
              let
                val numTrials = 10
                val lo = maxW
                val hi0 = Real.max (maxW, Real.min (sumW, idealW * 2.2))
                val hi = if Real.isFinite hi0 then hi0 else lo
                fun score (sz : G.size) =
                  let
                    val w = Real.max (1.0e~6, #width sz)
                    val h = Real.max (1.0e~6, #height sz)
                    val asp = w / h
                    val aspErr =
                      if Real.isFinite asp andalso asp > 0.0 then Real.abs (Math.ln (asp / targetAspect))
                      else 1.0e6
                    val boxAreaScaled = ((w + gapPt) * invD) * ((h + gapPt) * invD)
                    val waste =
                      if Real.isFinite boxAreaScaled andalso boxAreaScaled > 1.0e~12 then
                        1.0 - (scaledArea / boxAreaScaled)
                      else 1.0
                    val _ = totArea
                  in
                    aspErr + 0.35 * Real.max (0.0, waste)
                  end
                fun search (k, bestRes, bestSc) =
                  if k > numTrials then bestRes
                  else
                    let
                      val frac = Real.fromInt k / Real.fromInt numTrials
                      val span = hi - lo
                      val candW =
                        if Real.isFinite span andalso span > 0.0 then lo + frac * span
                        else lo
                      val res as (_, sz) = packSkyline (gapPt, candW, items)
                      val sc = score sz
                    in
                      if sc < bestSc then search (k + 1, res, sc)
                      else search (k + 1, bestRes, bestSc)
                    end
                val initRes as (_, initSz) = packSkyline (gapPt, idealW, items)
              in
                search (0, initRes, score initSz)
              end
        end
    end

  fun packLayouts (strategy : pack_strategy) cfg (lays : GraphGeom.layout list) : GraphGeom.layout =
    let
      val () = checkNonNeg ("gapPt", #gapPt cfg)
      val () = checkPos ("targetAspect", #targetAspect cfg)
      val nonEmpty =
        List.mapPartial (fn (idx, lay : GraphGeom.layout) =>
          case #bounds lay of
            G.EmptyBox => NONE
          | G.Box b => SOME (idx, lay, b))
          (mapi (fn pair => pair) lays)
    in
      if List.null nonEmpty then GraphGeom.emptyLayout
      else
        let
          val rects = List.map (fn (idx, _, b : G.box) =>
            (idx, {width = Real.max (1.0, #maxX b - #minX b),
                   height = Real.max (1.0, #maxY b - #minY b)})) nonEmpty
          val (placed, _) = packRects strategy cfg rects
          val placedMap = List.foldl (fn ((i, pb), m) => IntMap.insert (m, i, pb)) IntMap.empty placed
          fun shiftOne (idx, lay, b : G.box) =
            let
              val dstB = Option.getOpt (IntMap.find (placedMap, idx), b)
              val dx = #minX dstB - #minX b
              val dy = #minY dstB - #minY b
            in
              GraphGeom.translateLayout (dx, dy) lay
            end
          val shifted = List.map shiftOne nonEmpty
          val allNodes = Vector.concat (List.map #nodes shifted)
          val allPorts = Vector.concat (List.map #ports shifted)
          val allClusters = Vector.concat (List.map #clusters shifted)
          val allEdges = Vector.concat (List.map #edges shifted)
          val allLabels = Vector.concat (List.map #labels shifted)
        in
          GraphGeom.makeLayout {
            nodes = allNodes,
            ports = allPorts,
            clusters = allClusters,
            edges = allEdges,
            labels = allLabels
          }
        end
    end

  (* ---- Unified tree item over GraphHierarchy.t ---- *)

  datatype hier_item =
      ClusterItem of GraphHierarchy.cluster_id
    | LeafNodeItem of Graph.node_id

  fun itemKey (ClusterItem c) = "C:" ^ Int.toString c
    | itemKey (LeafNodeItem u) = "N:" ^ Int.toString u

  datatype tree_node = TN of {
    kind : hier_item,
    depth : int,
    weight : real,
    children : tree_node list
  }

  fun buildHierarchyTree (opts : options, h : GraphHierarchy.t) : tree_node * int =
    let
      val cCount = GraphHierarchy.clusterCount h
      val nCount = GraphHierarchy.nodeCount h
      val isScaleInv =
        case #mode opts of
          TreemapSquarified => true
        | TreemapStrip => true
        | TreemapSliceAndDice => true
        | PartitionSunburst => true
        | PartitionIcicle => true
        | _ => false
      val wScale =
        if not isScaleInv then 1.0
        else
          let
            fun scanN (u, mx) =
              if u >= nCount then mx
              else scanN (u + 1, Real.max (mx, sanitizeWeight (#nodeWeight opts u)))
            val mx1 = scanN (0, 0.0)
            val mx2 =
              case #clusterWeight opts of
                NONE => mx1
              | SOME wf =>
                  let
                    fun scanC (c, mx) =
                      if c >= cCount then mx
                      else scanC (c + 1, Real.max (mx, sanitizeWeight (wf c)))
                  in scanC (0, mx1) end
          in
            if mx2 > 1.0e100 orelse (mx2 > 0.0 andalso mx2 < 1.0e~100) then 1.0 / mx2
            else 1.0
          end
      fun scaledW (w : real) : real = sanitizeWeight w * wScale
      val maxD = ref 0
      val visited = Array.array (cCount, false)

      datatype build_frame =
          EnterCluster of GraphHierarchy.cluster_id * int
        | ExitCluster of GraphHierarchy.cluster_id * int * int * bool

      fun popN (0, stk, acc) = (acc, stk)
        | popN (k, x :: xs, acc) = popN (k - 1, xs, x :: acc)
        | popN (_, [], acc) = (acc, [])

      fun loop ([], res :: _) = res
        | loop ([], []) =
            TN {kind = ClusterItem (GraphHierarchy.root h), depth = 0, weight = 1.0, children = []}
        | loop (EnterCluster (c, d) :: frames, results) =
            if c < 0 orelse c >= cCount then
              GraphError.fail (GraphError.InvalidArgument, "GraphHierarchyLayout: cluster id out of range")
            else if Array.sub (visited, c) then
              GraphError.fail (GraphError.InvalidArgument, "GraphHierarchyLayout: cyclic cluster hierarchy")
            else
              let
                val () = Array.update (visited, c, true)
                val () = if d > !maxD then maxD := d else ()
                val subClusters = GraphHierarchy.children (h, c)
                val hasSub = not (List.null subClusters)
                val subFrames = List.map (fn sc => EnterCluster (sc, d + 1)) subClusters
              in
                loop (subFrames @ (ExitCluster (c, d, List.length subClusters, hasSub) :: frames), results)
              end
        | loop (ExitCluster (c, d, numSub, hasSub) :: frames, results) =
            let
              val (subTrees, results') = popN (numSub, results, [])
              val dNodes = GraphHierarchy.directNodes (h, c)
              val rawNodeW = List.map (fn u => (u, scaledW (#nodeWeight opts u))) dNodes
              val sumNodeW = List.foldl (fn ((_, w), acc) => acc + w) 0.0 rawNodeW
              val nodeTrees =
                if List.null dNodes then []
                else
                  let
                    val dChild = d + 1
                    val () = if dChild > !maxD then maxD := dChild else ()
                    val nDNodes = Real.fromInt (List.length dNodes)
                    val scale =
                      case (#clusterWeight opts, hasSub) of
                        (SOME wf, false) =>
                          let val cw = scaledW (wf c)
                          in if sumNodeW > 0.0 then cw / sumNodeW else 0.0 end
                      | _ => 1.0
                  in
                    List.map (fn (u, w) =>
                      let
                        val wu =
                          if sumNodeW > 0.0 then w * scale
                          else (case (#clusterWeight opts, hasSub) of
                                  (SOME wf, false) => scaledW (wf c) / nDNodes
                                | _ => 1.0 * wScale)
                        val wuSafe = if Real.isFinite wu andalso wu >= 0.0 then wu else 0.0
                      in
                        TN {kind = LeafNodeItem u, depth = dChild, weight = wuSafe, children = []}
                      end) rawNodeW
                  end
              val allCh = subTrees @ nodeTrees
              val sumChW = List.foldl (fn (TN ch, acc) => acc + #weight ch) 0.0 allCh
              val wFinal0 =
                if List.null allCh then
                  case #clusterWeight opts of
                    SOME wf => scaledW (wf c)
                  | NONE => 1.0 * wScale
                else sumChW
              val wFinal = if Real.isFinite wFinal0 andalso wFinal0 >= 0.0 then wFinal0 else 1.0
              val tn = TN {kind = ClusterItem c, depth = d, weight = wFinal, children = allCh}
            in
              loop (frames, tn :: results')
            end
    in
      (loop ([EnterCluster (GraphHierarchy.root h, 0)], []), !maxD)
    end

  (* ---- Treemap subdivision algorithms ---- *)

  fun worstAspectRatio (areas : real list, sideLen : real) : real =
    if sideLen <= 1.0e~9 orelse List.null areas then Real.posInf
    else
      let
        val s = List.foldl op+ 0.0 areas
        val rMax = List.foldl Real.max 0.0 areas
        val rMin = List.foldl Real.min Real.posInf areas
        val thick = s / sideLen
      in
        if not (Real.isFinite thick) orelse thick <= 1.0e~12 orelse rMin <= 1.0e~12 then Real.posInf
        else
          let
            val maxLen = rMax / thick
            val minLen = rMin / thick
            val asp = Real.max (maxLen / thick, thick / minLen)
          in
            if Real.isFinite asp then asp else Real.posInf
          end
      end

  fun meanAspectRatio (areas : real list, stripLen : real) : real =
    if stripLen <= 1.0e~9 orelse List.null areas then Real.posInf
    else
      let
        val s = List.foldl op+ 0.0 areas
        val thick = s / stripLen
      in
        if not (Real.isFinite thick) orelse thick <= 1.0e~12 then Real.posInf
        else
          let
            val (sumAsp, cnt) = List.foldl (fn (a, (acc, k)) =>
              let
                val len = a / thick
                val asp =
                  if len <= 1.0e~12 then Real.posInf
                  else if len > thick then len / thick
                  else thick / len
              in (acc + asp, k + 1) end) (0.0, 0) areas
            val mean = sumAsp / Real.fromInt (Int.max (1, cnt))
          in
            if Real.isFinite mean then mean else Real.posInf
          end
      end

  fun layoutRowInBox (b : G.box, horizRow : bool, rowItems : (tree_node * real) list)
      : (tree_node * G.box) list * G.box =
    let
      val w = Real.max (0.0, #maxX b - #minX b)
      val h = Real.max (0.0, #maxY b - #minY b)
      val rowArea = List.foldl (fn ((_, a), acc) => acc + a) 0.0 rowItems
    in
      if horizRow then
        (* Stack along vertical left strip of width rowArea / h *)
        let
          val stripW = if h > 1.0e~9 then Real.min (w, rowArea / h) else 0.0
          fun place ([], _, acc) = List.rev acc
            | place ((nd, a) :: rest, curY, acc) =
                let
                  val itemH = if stripW > 1.0e~9 then a / stripW else 0.0
                  val nextY = Real.min (#maxY b, curY + itemH)
                  val box = {minX = #minX b, minY = curY, maxX = #minX b + stripW, maxY = nextY}
                in
                  place (rest, nextY, (nd, box) :: acc)
                end
          val rem = {minX = #minX b + stripW, minY = #minY b, maxX = #maxX b, maxY = #maxY b}
        in
          (place (rowItems, #minY b, []), rem)
        end
      else
        (* Stack along horizontal top strip of height rowArea / w *)
        let
          val stripH = if w > 1.0e~9 then Real.min (h, rowArea / w) else 0.0
          fun place ([], _, acc) = List.rev acc
            | place ((nd, a) :: rest, curX, acc) =
                let
                  val itemW = if stripH > 1.0e~9 then a / stripH else 0.0
                  val nextX = Real.min (#maxX b, curX + itemW)
                  val box = {minX = curX, minY = #minY b, maxX = nextX, maxY = #minY b + stripH}
                in
                  place (rest, nextX, (nd, box) :: acc)
                end
          val rem = {minX = #minX b, minY = #minY b + stripH, maxX = #maxX b, maxY = #maxY b}
        in
          (place (rowItems, #minX b, []), rem)
        end
    end

  fun subdivideTreemap (mode : hierarchy_mode, depth : int, rect : G.box, children : tree_node list)
      : (tree_node * G.box) list =
    if List.null children then []
    else
      let
        val b = normalizeBox rect
        val bw = Real.max (0.0, #maxX b - #minX b)
        val bh = Real.max (0.0, #maxY b - #minY b)
        val totalArea0 = bw * bh
        val totalArea = if Real.isFinite totalArea0 then totalArea0 else 0.0
        val maxW = List.foldl (fn (TN ch, mx) => Real.max (mx, #weight ch)) 0.0 children
        val itemAreas =
          if maxW > 0.0 andalso Real.isFinite maxW then
            let
              val sumNorm = List.foldl (fn (TN ch, acc) => acc + (#weight ch / maxW)) 0.0 children
            in
              if sumNorm > 0.0 andalso Real.isFinite sumNorm then
                List.map (fn ch as TN r => (ch, totalArea * ((#weight r / maxW) / sumNorm))) children
              else
                let val uArea = totalArea / Real.fromInt (List.length children)
                in List.map (fn ch => (ch, uArea)) children end
            end
          else
            let val uArea = totalArea / Real.fromInt (List.length children)
            in List.map (fn ch => (ch, uArea)) children end
      in
        case mode of
          TreemapSliceAndDice =>
            let
              val horiz = (depth mod 2 = 0)
              fun step ([], _, acc) = List.rev acc
                | step ((ch, a) :: rest, remBox, acc) =
                    let
                      val rw = Real.max (0.0, #maxX remBox - #minX remBox)
                      val rh = Real.max (0.0, #maxY remBox - #minY remBox)
                    in
                      if horiz then
                        let
                          val sw = if rh > 1.0e~9 then Real.min (rw, a / rh) else 0.0
                          val box = {minX = #minX remBox, minY = #minY remBox, maxX = #minX remBox + sw, maxY = #maxY remBox}
                          val rem' = {minX = #minX remBox + sw, minY = #minY remBox, maxX = #maxX remBox, maxY = #maxY remBox}
                        in
                          step (rest, rem', (ch, box) :: acc)
                        end
                      else
                        let
                          val sh = if rw > 1.0e~9 then Real.min (rh, a / rw) else 0.0
                          val box = {minX = #minX remBox, minY = #minY remBox, maxX = #maxX remBox, maxY = #minY remBox + sh}
                          val rem' = {minX = #minX remBox, minY = #minY remBox + sh, maxX = #maxX remBox, maxY = #maxY remBox}
                        in
                          step (rest, rem', (ch, box) :: acc)
                        end
                    end
            in
              step (itemAreas, b, [])
            end
        | TreemapSquarified =>
            let
              val sorted = ListSort.sort (fn ((_, a1), (_, a2)) => safeRealCompare (a2, a1)) itemAreas
              val (posItems, zeroItems) = List.partition (fn (_, a) => a > 1.0e~12) sorted
              fun squarify ([], [], _, acc) = List.rev acc
                | squarify ([], rowRev, rem, acc) =
                    let
                      val rw = #maxX rem - #minX rem
                      val rh = #maxY rem - #minY rem
                      val (placed, _) = layoutRowInBox (rem, rw >= rh, List.rev rowRev)
                    in
                      List.rev (List.revAppend (placed, acc))
                    end
                | squarify (items as (it :: rest), rowRev, rem, acc) =
                    let
                      val rw = Real.max (0.0, #maxX rem - #minX rem)
                      val rh = Real.max (0.0, #maxY rem - #minY rem)
                      val horiz = rw >= rh
                      val side = if horiz then rh else rw
                    in
                      if List.null rowRev then squarify (rest, [it], rem, acc)
                      else
                        let
                          val curAreas = List.map #2 rowRev
                          val nextAreas = (#2 it) :: curAreas
                          val curW = worstAspectRatio (curAreas, side)
                          val nextW = worstAspectRatio (nextAreas, side)
                        in
                          if nextW <= curW then squarify (rest, it :: rowRev, rem, acc)
                          else
                            let
                              val (placed, rem') = layoutRowInBox (rem, horiz, List.rev rowRev)
                            in
                              squarify (items, [], rem', List.revAppend (placed, acc))
                            end
                        end
                    end
              val zeroPlaced = List.map (fn (ch, _) =>
                (ch, {minX = #maxX b, minY = #maxY b, maxX = #maxX b, maxY = #maxY b})) zeroItems
            in
              squarify (posItems, [], b, []) @ zeroPlaced
            end
        | TreemapStrip =>
            let
              val (posItems, zeroItems) = List.partition (fn (_, a) => a > 1.0e~12) itemAreas
              fun stripLoop ([], [], _, acc) = List.rev acc
                | stripLoop ([], rowRev, rem, acc) =
                    let val (placed, _) = layoutRowInBox (rem, false, List.rev rowRev)
                    in List.rev (List.revAppend (placed, acc)) end
                | stripLoop (items as (it :: rest), rowRev, rem, acc) =
                    let
                      val rw = Real.max (0.0, #maxX rem - #minX rem)
                    in
                      if List.null rowRev then stripLoop (rest, [it], rem, acc)
                      else
                        let
                          val curAreas = List.map #2 rowRev
                          val nextAreas = (#2 it) :: curAreas
                          val curM = meanAspectRatio (curAreas, rw)
                          val nextM = meanAspectRatio (nextAreas, rw)
                        in
                          if nextM <= curM then stripLoop (rest, it :: rowRev, rem, acc)
                          else
                            let val (placed, rem') = layoutRowInBox (rem, false, List.rev rowRev)
                            in stripLoop (items, [], rem', List.revAppend (placed, acc)) end
                        end
                    end
              val zeroPlaced = List.map (fn (ch, _) =>
                (ch, {minX = #maxX b, minY = #maxY b, maxX = #maxX b, maxY = #maxY b})) zeroItems
            in
              stripLoop (posItems, [], b, []) @ zeroPlaced
            end
        | _ => []
      end

  (* ---- Annular wedge contour builder for Sunburst ---- *)

  fun sectorContour (ctr : G.point, r0 : real, r1 : real, a0 : real, a1 : real) : G.segment list list =
    let
      val sweep = a1 - a0
      val absSw = Real.abs sweep
    in
      if absSw >= 2.0 * Math.pi - 1.0e~4 andalso r0 <= 1.0e~6 then
        DrawPath.circle (ctr, r1)
      else
        let
          val isSweep = sweep >= 0.0
          val large = absSw > Math.pi
          fun ptOn (r, a) = G.pt (#x ctr + r * Math.cos a, #y ctr + r * Math.sin a)
          val pOuter0 = ptOn (r1, a0)
          val pOuter1 = ptOn (r1, a1)
          val outerArc =
            if absSw >= 2.0 * Math.pi - 1.0e~4 then
              let val aMid = 0.5 * (a0 + a1)
                  val pMid = ptOn (r1, aMid)
              in
                [G.SegArc {from = pOuter0, rx = r1, ry = r1, xAxisRotationDeg = 0.0, largeArc = false, sweep = isSweep, to = pMid},
                 G.SegArc {from = pMid, rx = r1, ry = r1, xAxisRotationDeg = 0.0, largeArc = false, sweep = isSweep, to = pOuter1}]
              end
            else
              [G.SegArc {from = pOuter0, rx = r1, ry = r1, xAxisRotationDeg = 0.0, largeArc = large, sweep = isSweep, to = pOuter1}]
        in
          if r0 <= 1.0e~6 then
            [outerArc @ [G.SegLine (pOuter1, ctr), G.SegLine (ctr, pOuter0)]]
          else
            let
              val pInner1 = ptOn (r0, a1)
              val pInner0 = ptOn (r0, a0)
              val innerArc =
                if absSw >= 2.0 * Math.pi - 1.0e~4 then
                  let val aMid = 0.5 * (a0 + a1)
                      val pMid = ptOn (r0, aMid)
                  in
                    [G.SegArc {from = pInner1, rx = r0, ry = r0, xAxisRotationDeg = 0.0, largeArc = false, sweep = not isSweep, to = pMid},
                     G.SegArc {from = pMid, rx = r0, ry = r0, xAxisRotationDeg = 0.0, largeArc = false, sweep = not isSweep, to = pInner0}]
                  end
                else
                  [G.SegArc {from = pInner1, rx = r0, ry = r0, xAxisRotationDeg = 0.0, largeArc = large, sweep = not isSweep, to = pInner0}]
            in
              [outerArc @ [G.SegLine (pOuter1, pInner1)] @ innerArc @ [G.SegLine (pInner0, pOuter0)]]
            end
        end
    end

  fun sectorBBox (contours : G.segment list list) : G.box =
    case G.contoursBounds contours of
      G.Box b => b
    | G.EmptyBox => {minX = 0.0, minY = 0.0, maxX = 1.0, maxY = 1.0}

  (* ---- Wang-Collins Front-Chain Circle Packing ---- *)

  fun placeCircleTangent (x1 : real, y1 : real, r1 : real,
                          x2 : real, y2 : real, r2 : real,
                          r : real, gap : real) : real * real =
    let
      val d1 = r1 + r + gap
      val d2 = r2 + r + gap
      val dx = x2 - x1
      val dy = y2 - y1
      val sc = Real.max (Real.max (d1, d2), Real.max (Real.abs dx, Real.abs dy))
    in
      if not (Real.isFinite sc) orelse sc <= 1.0e~12 then (x1 + d1, y1)
      else
        let
          val invSc = 1.0 / sc
          val d1s = d1 * invSc
          val d2s = d2 * invSc
          val dxs = dx * invSc
          val dys = dy * invSc
          val dSq = dxs * dxs + dys * dys
          val d = Math.sqrt dSq
        in
          if d <= 1.0e~9 then (x1 + d1, y1)
          else
            let
              val a = ((d1s - d2s) * (d1s + d2s) + dSq) / (2.0 * d)
              val hSq = Real.max (0.0, (d1s - a) * (d1s + a))
              val h = Math.sqrt hSq
              val ux = dxs / d
              val uy = dys / d
              (* Outside of CCW front-chain edge (c1 -> c2) lies to the right: (+uy, -ux) *)
              val px = x1 + (a * ux + h * uy) * sc
              val py = y1 + (a * uy - h * ux) * sc
            in
              if Real.isFinite px andalso Real.isFinite py then (px, py)
              else (x1 + d1, y1)
            end
        end
    end

  fun packSiblingCircles (gap0 : real, childRadii : (int * real) list)
      : (int * real * real * real) list * real =
    let
      val cleanRadii = List.map (fn (i, r) =>
        (i, if Real.isFinite r andalso r > 1.0e~6 then r else 1.0e~6)) childRadii
      val sorted = ListSort.sort (fn ((i1, r1), (i2, r2)) =>
        case safeRealCompare (r2, r1) of
          EQUAL => Int.compare (i1, i2)
        | ord => ord) cleanRadii
      val k = List.length sorted
    in
      if k = 0 then ([], 0.0)
      else if k = 1 then
        let val (i0, r0) = List.hd sorted
        in ([(i0, 0.0, 0.0, r0)], r0) end
      else if k = 2 then
        let
          val (i0, r0) = List.hd sorted
          val (i1, r1) = List.hd (List.tl sorted)
          val dist = r0 + r1 + gap0
          val x0 = ~0.5 * (dist - r0 + r1)
          val x1 = x0 + dist
          val encR = 0.5 * (r0 + r1 + dist)
        in
          ([(i0, x0, 0.0, r0), (i1, x1, 0.0, r1)], encR)
        end
      else
        let
          val arr = Vector.fromList sorted
          val maxR0 = Vector.foldl (fn ((_, r), m) => Real.max (m, r)) 1.0e~6 arr
          val sc = Real.max (maxR0, if Real.isFinite gap0 andalso gap0 > 0.0 then gap0 else 0.0)
          val invSc = if sc > 0.0 andalso Real.isFinite sc then 1.0 / sc else 1.0
          val gap = gap0 * invSc
          val cx = Array.array (k, 0.0)
          val cy = Array.array (k, 0.0)
          val cr = Array.tabulate (k, fn i => #2 (Vector.sub (arr, i)) * invSc)

          (* Initial 3 mutually tangent circles in CCW chain 0 -> 1 -> 2 -> 0 *)
          val r0 = Array.sub (cr, 0)
          val r1 = Array.sub (cr, 1)
          val r2 = Array.sub (cr, 2)
          val d01 = r0 + r1 + gap
          val () = Array.update (cx, 0, 0.0)
          val () = Array.update (cy, 0, 0.0)
          val () = Array.update (cx, 1, d01)
          val () = Array.update (cy, 1, 0.0)
          (* Place c2 above x-axis (left side of 0 -> 1 = right side of 1 -> 0) *)
          val (x2, y2) = placeCircleTangent (d01, 0.0, r1, 0.0, 0.0, r0, r2, gap)
          val () = Array.update (cx, 2, x2)
          val () = Array.update (cy, 2, y2)

          val nextChain = Array.array (k, 0)
          val prevChain = Array.array (k, 0)
          val inChain = Array.array (k, false)
          val () = (
            Array.update (nextChain, 0, 1); Array.update (prevChain, 1, 0);
            Array.update (nextChain, 1, 2); Array.update (prevChain, 2, 1);
            Array.update (nextChain, 2, 0); Array.update (prevChain, 0, 2);
            Array.update (inChain, 0, true);
            Array.update (inChain, 1, true);
            Array.update (inChain, 2, true)
          )

          fun overlapsAny (x, y, r, count) =
            let
              fun scan j =
                if j >= count then false
                else
                  let
                    val base = r + Array.sub (cr, j) + gap
                    val tol = Real.min (1.0e~12 * base, 1.0e~7 * invSc)
                    val minD = Real.max (0.0, base - tol)
                    val dx = x - Array.sub (cx, j)
                  in
                    if Real.abs dx >= minD then scan (j + 1)
                    else
                      let val dy = y - Array.sub (cy, j)
                      in
                        if Real.abs dy >= minD then scan (j + 1)
                        else if dx * dx + dy * dy < minD * minD then true
                        else scan (j + 1)
                      end
                  end
            in
              scan 0
            end

          fun insertNext i =
            if i >= k then ()
            else
              let
                val ri = Array.sub (cr, i)
                (* Pick chain pair (m, n) closest to origin whose tangent circle avoids overlap *)
                fun bestChainCandidate () =
                  let
                    fun findStart j =
                      if j >= k then 0
                      else if Array.sub (inChain, j) then j
                      else findStart (j + 1)
                    val st = findStart 0
                    fun walkFrom (cur, started, bestOpt, steps) =
                      if (started andalso cur = st) orelse steps > k then bestOpt
                      else
                        let
                          val nxt = Array.sub (nextChain, cur)
                          val (tx, ty) = placeCircleTangent (
                            Array.sub (cx, cur), Array.sub (cy, cur), Array.sub (cr, cur),
                            Array.sub (cx, nxt), Array.sub (cy, nxt), Array.sub (cr, nxt),
                            ri, gap)
                          val dist2 = tx * tx + ty * ty
                          val betterThanBest =
                            case bestOpt of
                              NONE => true
                            | SOME (_, _, _, _, bd) => dist2 < bd
                          val candOpt =
                            if betterThanBest andalso not (overlapsAny (tx, ty, ri, i)) then
                              SOME (cur, nxt, tx, ty, dist2)
                            else bestOpt
                        in
                          walkFrom (nxt, true, candOpt, steps + 1)
                        end
                  in
                    walkFrom (st, false, NONE, 0)
                  end

                val (px, py, cmOpt) =
                  case bestChainCandidate () of
                    SOME (m, n, tx, ty, _) => (tx, ty, SOME (m, n))
                  | NONE =>
                      (* Guaranteed non-overlapping radial push fallback *)
                      let
                        val ang = Real.fromInt i * 2.399963229728653
                        val maxExtent =
                          let
                            fun mx (j, best) =
                              if j >= i then best
                              else mx (j + 1, Real.max (best,
                                Math.sqrt (Array.sub (cx, j) * Array.sub (cx, j)
                                           + Array.sub (cy, j) * Array.sub (cy, j)) + Array.sub (cr, j)))
                          in
                            mx (0, 0.0)
                          end
                        val rPush = maxExtent + ri + gap
                      in
                        (rPush * Math.cos ang, rPush * Math.sin ang, NONE)
                      end
                val () = (
                  Array.update (cx, i, px);
                  Array.update (cy, i, py)
                )
                val () =
                  case cmOpt of
                    SOME (m, n) =>
                      (Array.update (nextChain, m, i);
                       Array.update (prevChain, i, m);
                       Array.update (nextChain, i, n);
                       Array.update (prevChain, n, i);
                       Array.update (inChain, i, true))
                  | NONE => ()
              in
                insertNext (i + 1)
              end
          val () = insertNext 3

          (* Compute tight bounding box center & enclosing disk radius over all packed circles *)
          val (mnX, mnY, mxX, mxY) =
            let
              fun scan (j, a, b, c, d) =
                if j >= k then (a, b, c, d)
                else
                  let val x = Array.sub (cx, j)
                      val y = Array.sub (cy, j)
                      val r = Array.sub (cr, j)
                  in scan (j + 1, Real.min (a, x - r), Real.min (b, y - r),
                                  Real.max (c, x + r), Real.max (d, y + r)) end
            in
              scan (0, Real.posInf, Real.posInf, Real.negInf, Real.negInf)
            end
          val midX = 0.5 * (mnX + mxX)
          val midY = 0.5 * (mnY + mxY)
          fun farthestFrom (ox, oy) =
            let
              fun scan (j, maxD) =
                if j >= k then maxD
                else
                  let
                    val x = Array.sub (cx, j)
                    val y = Array.sub (cy, j)
                    val r = Array.sub (cr, j)
                    val d = Math.sqrt ((x - ox) * (x - ox) + (y - oy) * (y - oy)) + r
                  in
                    scan (j + 1, Real.max (maxD, d))
                  end
            in
              scan (0, 0.0)
            end
          val encR = farthestFrom (midX, midY) * sc
          val placed = List.tabulate (k, fn j =>
            (#1 (Vector.sub (arr, j)),
             (Array.sub (cx, j) - midX) * sc,
             (Array.sub (cy, j) - midY) * sc,
             #2 (Vector.sub (arr, j))))
        in
          (placed, encR)
        end
    end

  (* ---- Layout engines over tree_node ---- *)

  fun runHierarchyTree (opts : options, rootTree : tree_node, maxDepth : int,
                        edges : (Graph.edge_id * Graph.node_id * Graph.node_id) list) : result =
    let
      val nodeAccum = ref ([] : GraphGeom.node_geom list)
      val clusterAccum = ref ([] : GraphGeom.cluster_geom list)
      val sectorAccum = ref ([] : sector_geom list)
      val circleAccum = ref ([] : circle_geom list)

      fun emitNodeBox (u : Graph.node_id, b : G.box, shp : GraphShape.t) =
        nodeAccum := {
          node = u,
          box = b,
          center = G.boxCenter b,
          shape = shp
        } :: !nodeAccum

      fun emitClusterBox (c : GraphHierarchy.cluster_id, b : G.box) =
        clusterAccum := {
          cluster = c,
          box = b,
          labelPos = SOME (G.pt (0.5 * (#minX b + #maxX b), #minY b + 8.0))
        } :: !clusterAccum

      fun runTreemapIter (tmMode : hierarchy_mode) =
        let
          fun loop [] = ()
            | loop ((TN {kind, depth, children, ...}, box) :: rest) =
                let
                  val b = normalizeBox box
                  val inner =
                    if List.null children then b
                    else safeInsetBox (b, #paddingPt opts)
                in
                  (case kind of
                     ClusterItem c => emitClusterBox (c, b)
                   | LeafNodeItem u => emitNodeBox (u, b, GraphShape.Box));
                  if not (List.null children) then
                    let val subs = subdivideTreemap (tmMode, depth, inner, children)
                    in loop (subs @ rest) end
                  else loop rest
                end
        in
          loop [(rootTree, #bounds opts)]
        end

      fun normalizedChildFracs (children : tree_node list) : (tree_node * real) list =
        let
          val maxW = List.foldl (fn (TN ch, mx) => Real.max (mx, #weight ch)) 0.0 children
        in
          if maxW > 0.0 andalso Real.isFinite maxW then
            let
              val sumN = List.foldl (fn (TN ch, acc) => acc + (#weight ch / maxW)) 0.0 children
            in
              if sumN > 0.0 andalso Real.isFinite sumN then
                List.map (fn ch as TN cr => (ch, (#weight cr / maxW) / sumN)) children
              else
                let val u = 1.0 / Real.fromInt (List.length children)
                in List.map (fn ch => (ch, u)) children end
            end
          else
            let val u = 1.0 / Real.fromInt (List.length children)
            in List.map (fn ch => (ch, u)) children end
        end

      val () =
        case #mode opts of
          TreemapSquarified => runTreemapIter TreemapSquarified
        | TreemapStrip => runTreemapIter TreemapStrip
        | TreemapSliceAndDice => runTreemapIter TreemapSliceAndDice
        | PartitionIcicle =>
            let
              val numLevels = Int.max (1, maxDepth + 1)
              val b = normalizeBox (#bounds opts)
              val bw = Real.max (1.0, #maxX b - #minX b)
              val bh = Real.max (1.0, #maxY b - #minY b)
              val horiz =
                case #orientation opts of
                  LeftRight => true
                | RightLeft => true
                | _ => false
              val bandSpan = (if horiz then bw else bh) / Real.fromInt numLevels
              val gap = Real.min (#gapPt opts, 0.25 * bandSpan)

              fun loop [] = ()
                | loop ((TN {kind, depth, children, ...}, span0 : real, span1 : real) :: rest) =
                    let
                      val d0 = Real.fromInt depth * bandSpan + 0.5 * gap
                      val d1 = Real.fromInt (depth + 1) * bandSpan - 0.5 * gap
                      val box =
                        case #orientation opts of
                          TopDown => {minX = #minX b + span0, minY = #minY b + d0, maxX = #minX b + span1, maxY = #minY b + d1}
                        | BottomUp => {minX = #minX b + span0, minY = #maxY b - d1, maxX = #minX b + span1, maxY = #maxY b - d0}
                        | LeftRight => {minX = #minX b + d0, minY = #minY b + span0, maxX = #minX b + d1, maxY = #minY b + span1}
                        | RightLeft => {minX = #maxX b - d1, minY = #minY b + span0, maxX = #maxX b - d0, maxY = #minY b + span1}
                    in
                      (case kind of
                         ClusterItem c => emitClusterBox (c, box)
                       | LeafNodeItem u => emitNodeBox (u, box, GraphShape.Box));
                      if List.null children then loop rest
                      else
                        let
                          val totSpan = span1 - span0
                          val fracs = normalizedChildFracs children
                          fun makeTasks ([], _, acc) = List.rev acc
                            | makeTasks ((ch, frac) :: tl, cur, acc) =
                                let val nxt = cur + totSpan * frac
                                in makeTasks (tl, nxt, (ch, cur, nxt) :: acc) end
                        in
                          loop (makeTasks (fracs, span0, []) @ rest)
                        end
                    end
              val totalOrtho = if horiz then bh else bw
            in
              loop [(rootTree, 0.0, totalOrtho)]
            end
        | PartitionSunburst =>
            let
              val b = normalizeBox (#bounds opts)
              val ctr = G.boxCenter b
              val startRad = #startAngleDeg opts * Math.pi / 180.0
              val sweepRad = #sweepDeg opts * Math.pi / 180.0
              val rInner0 = #innerRadiusPt opts
              val rStep = #ringWidthPt opts

              fun loop [] = ()
                | loop ((TN {kind, depth, children, ...}, a0 : real, a1 : real) :: rest) =
                    let
                      val r0 = rInner0 + Real.fromInt depth * rStep
                      val r1 = r0 + rStep - Real.min (#gapPt opts, 0.3 * rStep)
                      val contours = sectorContour (ctr, r0, r1, a0, a1)
                      val sBox = sectorBBox contours
                      val sec : sector_geom = {
                        cluster = (case kind of ClusterItem c => SOME c | _ => NONE),
                        node = (case kind of LeafNodeItem u => SOME u | _ => NONE),
                        center = ctr,
                        innerRadius = r0,
                        outerRadius = r1,
                        startAngleRad = a0,
                        endAngleRad = a1,
                        depth = depth
                      }
                    in
                      sectorAccum := sec :: !sectorAccum;
                      (case kind of
                         ClusterItem c => emitClusterBox (c, sBox)
                       | LeafNodeItem u => emitNodeBox (u, sBox, GraphShape.CustomContours contours));
                      if List.null children then loop rest
                      else
                        let
                          val span = a1 - a0
                          val fracs = normalizedChildFracs children
                          fun makeTasks ([], _, acc) = List.rev acc
                            | makeTasks ((ch, frac) :: tl, curA, acc) =
                                let val nextA = curA + span * frac
                                in makeTasks (tl, nextA, (ch, curA, nextA) :: acc) end
                        in
                          loop (makeTasks (fracs, a0, []) @ rest)
                        end
                    end
            in
              loop [(rootTree, startRad, startRad + sweepRad)]
            end
        | CirclePack =>
            let
              datatype packed = PNode of {
                kind : hier_item,
                depth : int,
                relX : real,
                relY : real,
                radius : real,
                children : packed list
              }
              datatype pack_frame =
                  EnterPack of tree_node
                | ExitPack of hier_item * int * int
              val gap = #gapPt opts
              val pad = #paddingPt opts
              fun popN (0, stk, acc) = (acc, stk)
                | popN (k, x :: xs, acc) = popN (k - 1, xs, x :: acc)
                | popN (_, [], acc) = (acc, [])
              fun packLoop ([], res :: _) = res
                | packLoop ([], []) =
                    PNode {kind = ClusterItem 0, depth = 0, relX = 0.0, relY = 0.0, radius = 10.0, children = []}
                | packLoop (EnterPack (TN {kind, depth, weight, children}) :: frames, results) =
                    if List.null children then
                      let
                        val wClamped =
                          if Real.isFinite weight then Real.max (0.25, Real.min (1.0e12, weight))
                          else 1.0
                        val r =
                          case kind of
                            LeafNodeItem u =>
                              let val sz = sanitizeSize (opts, u)
                                  val baseR = 0.5 * Real.max (#width sz, #height sz)
                              in Real.max (6.0, baseR * Math.sqrt wClamped) end
                          | ClusterItem _ => Real.max (10.0, 10.0 * Math.sqrt wClamped)
                        val pn = PNode {kind = kind, depth = depth, relX = 0.0, relY = 0.0, radius = r, children = []}
                      in
                        packLoop (frames, pn :: results)
                      end
                    else
                      let val chFrames = List.map EnterPack children
                      in packLoop (chFrames @ (ExitPack (kind, depth, List.length children) :: frames), results) end
                | packLoop (ExitPack (kind, depth, numCh) :: frames, results) =
                    let
                      val (pChildren, results') = popN (numCh, results, [])
                      val indexed = mapi (fn (i, PNode pr) => (i, #radius pr)) pChildren
                      val (placed, encR) = packSiblingCircles (gap, indexed)
                      val pVec = Vector.fromList pChildren
                      val shiftedChildren = List.map (fn (i, x, y, _) =>
                        let val PNode pr = Vector.sub (pVec, i)
                        in PNode {
                          kind = #kind pr, depth = #depth pr,
                          relX = x, relY = y, radius = #radius pr,
                          children = #children pr
                        } end) placed
                      val parentR = encR + pad
                      val pn = PNode {
                        kind = kind, depth = depth, relX = 0.0, relY = 0.0,
                        radius = parentR, children = shiftedChildren
                      }
                    in
                      packLoop (frames, pn :: results')
                    end

              val packedRoot as PNode rr = packLoop ([EnterPack rootTree], [])
              val offX = #radius rr
              val offY = #radius rr
              fun emitLoop [] = ()
                | emitLoop ((PNode p, px : real, py : real) :: rest) =
                    let
                      val cx = px + #relX p
                      val cy = py + #relY p
                      val r = #radius p
                      val box = {minX = cx - r, minY = cy - r, maxX = cx + r, maxY = cy + r}
                      val cg : circle_geom = {
                        cluster = (case #kind p of ClusterItem c => SOME c | _ => NONE),
                        node = (case #kind p of LeafNodeItem u => SOME u | _ => NONE),
                        center = G.pt (cx, cy),
                        radius = r,
                        depth = #depth p
                      }
                    in
                      circleAccum := cg :: !circleAccum;
                      (case #kind p of
                         ClusterItem c => emitClusterBox (c, box)
                       | LeafNodeItem u => emitNodeBox (u, box, GraphShape.Circle));
                      emitLoop (List.map (fn ch => (ch, cx, cy)) (#children p) @ rest)
                    end
            in
              emitLoop [(packedRoot, offX, offY)]
            end
        | OsageCluster =>
            let
              datatype osage_packed = ONode of {
                kind : hier_item,
                relBox : G.box,
                children : osage_packed list
              }
              datatype osage_frame =
                  EnterOsage of tree_node
                | ExitOsage of hier_item * int
              val pad = #paddingPt opts
              val gap = #gapPt opts
              val asp = #targetAspect opts
              fun popN (0, stk, acc) = (acc, stk)
                | popN (k, x :: xs, acc) = popN (k - 1, xs, x :: acc)
                | popN (_, [], acc) = (acc, [])
              fun packLoop ([], res :: _) = res
                | packLoop ([], []) =
                    ONode {kind = ClusterItem 0, relBox = {minX = 0.0, minY = 0.0, maxX = 1.0, maxY = 1.0}, children = []}
                | packLoop (EnterOsage (TN {kind, children, ...}) :: frames, results) =
                    if List.null children then
                      let
                        val sz =
                          case kind of
                            LeafNodeItem u => sanitizeSize (opts, u)
                          | ClusterItem _ => #defaultNodeSize opts
                        val b = {minX = 0.0, minY = 0.0, maxX = #width sz, maxY = #height sz}
                      in
                        packLoop (frames, ONode {kind = kind, relBox = b, children = []} :: results)
                      end
                    else
                      packLoop (List.map EnterOsage children @ (ExitOsage (kind, List.length children) :: frames), results)
                | packLoop (ExitOsage (kind, numCh) :: frames, results) =
                    let
                      val (pChildren, results') = popN (numCh, results, [])
                      val rects = mapi (fn (i, ONode cr) =>
                        let val cb = #relBox cr
                        in (i, {width = #maxX cb - #minX cb, height = #maxY cb - #minY cb}) end) pChildren
                      val (placed, totSz) = packRects PackAspectOptimal {gapPt = gap, targetAspect = asp} rects
                      val cVec = Vector.fromList pChildren
                      val placedChildren = List.map (fn (i, pb) =>
                        let val ONode cr = Vector.sub (cVec, i)
                        in ONode {
                          kind = #kind cr,
                          relBox = {minX = #minX pb + pad, minY = #minY pb + pad,
                                    maxX = #maxX pb + pad, maxY = #maxY pb + pad},
                          children = #children cr
                        } end) placed
                      val pBox = {minX = 0.0, minY = 0.0,
                                  maxX = #width totSz + 2.0 * pad,
                                  maxY = #height totSz + 2.0 * pad}
                    in
                      packLoop (frames, ONode {kind = kind, relBox = pBox, children = placedChildren} :: results')
                    end
              val packedRoot = packLoop ([EnterOsage rootTree], [])
              fun emitLoop [] = ()
                | emitLoop ((ONode p, ox : real, oy : real) :: rest) =
                    let
                      val b = #relBox p
                      val absBox = {minX = ox + #minX b, minY = oy + #minY b,
                                    maxX = ox + #maxX b, maxY = oy + #maxY b}
                    in
                      (case #kind p of
                         ClusterItem c => emitClusterBox (c, absBox)
                       | LeafNodeItem u => emitNodeBox (u, absBox, GraphShape.Box));
                      emitLoop (List.map (fn ch => (ch, #minX absBox, #minY absBox)) (#children p) @ rest)
                    end
            in
              emitLoop [(packedRoot, 0.0, 0.0)]
            end
        | DiscoPacking =>
            (* Handled in layoutWithResult for component packing; on hierarchy pack leaf nodes *)
            let
              val leafNodes =
                let
                  fun collect ([], acc) = List.rev acc
                    | collect (TN {kind = LeafNodeItem u, ...} :: rest, acc) = collect (rest, u :: acc)
                    | collect (TN {children, ...} :: rest, acc) = collect (children @ rest, acc)
                in
                  collect ([rootTree], [])
                end
              val rects = List.map (fn u => (u, sanitizeSize (opts, u))) leafNodes
              val (placed, _) = packRects (#packStrategy opts) {gapPt = #gapPt opts, targetAspect = #targetAspect opts} rects
            in
              List.app (fn (u, b) => emitNodeBox (u, b, GraphShape.Box)) placed
            end

      val sortedNodes = ListSort.sort (fn (a : GraphGeom.node_geom, b : GraphGeom.node_geom) =>
        Int.compare (#node a, #node b)) (!nodeAccum)
      val sortedClusters = ListSort.sort (fn (a : GraphGeom.cluster_geom, b : GraphGeom.cluster_geom) =>
        Int.compare (#cluster a, #cluster b)) (!clusterAccum)
      val nodeVec = Vector.fromList sortedNodes
      val clusterVec = Vector.fromList sortedClusters

      val nodeMap =
        List.foldl (fn (ng : GraphGeom.node_geom, mp) => IntMap.insert (mp, #node ng, ng))
          IntMap.empty sortedNodes

      val edgeGeoms =
        Vector.fromList (List.map (fn (eid, src, dst) =>
          case (IntMap.find (nodeMap, src), IntMap.find (nodeMap, dst)) of
            (SOME sng, SOME dng) =>
              if src = dst then
                let val c = #center sng
                in
                  {edge = eid, segments = [G.SegLine (c, c)], bendPoints = [],
                   junctionPoints = [], srcPort = NONE, dstPort = NONE}
                end
              else
                let
                  val (p0, p1) = GraphShape.clipEdge {
                    srcShape = #shape sng, srcBox = #box sng,
                    dstShape = #shape dng, dstBox = #box dng
                  }
                in
                  {edge = eid, segments = [G.SegLine (p0, p1)], bendPoints = [],
                   junctionPoints = [], srcPort = NONE, dstPort = NONE}
                end
          | _ =>
              {edge = eid, segments = [], bendPoints = [],
               junctionPoints = [], srcPort = NONE, dstPort = NONE}) edges)

      val lay = GraphGeom.makeLayout {
        nodes = nodeVec,
        ports = Vector.fromList [],
        clusters = clusterVec,
        edges = edgeGeoms,
        labels = Vector.fromList []
      }
    in
      {
        layout = lay,
        sectors = List.rev (!sectorAccum),
        circles = List.rev (!circleAccum),
        maxDepth = maxDepth
      }
    end

  fun layoutHierarchyWithResult (opts : options) (h : GraphHierarchy.t) : result =
    let
      val () = validateOptions opts
      val cCount = GraphHierarchy.clusterCount h
      val nCount = GraphHierarchy.nodeCount h
      val () = GraphVizLimits.checkNodes (#limits opts, cCount + nCount)
    in
      if cCount = 0 then
        {layout = GraphGeom.emptyLayout, sectors = [], circles = [], maxDepth = 0}
      else
        let
          val (rootTree, maxD) = buildHierarchyTree (opts, h)
        in
          runHierarchyTree (opts, rootTree, maxD, [])
        end
    end

  fun layoutHierarchy opts h = #layout (layoutHierarchyWithResult opts h)

  fun layoutWithHierarchy (opts : options) (g : ('n, 'e) Graph.t, h : GraphHierarchy.t) : GraphGeom.layout =
    let
      val () = validateOptions opts
      val n = Graph.nodeCount g
      val m = Graph.edgeCount g
      val () = GraphVizLimits.checkNodes (#limits opts, Int.max (n, GraphHierarchy.clusterCount h + GraphHierarchy.nodeCount h))
      val () = GraphVizLimits.checkEdges (#limits opts, m)
    in
      if n = 0 orelse GraphHierarchy.clusterCount h = 0 then GraphGeom.emptyLayout
      else
        let
          val (rootTree, maxD) = buildHierarchyTree (opts, h)
          val edges = List.map (fn (eid, info) => (eid, #src info, #dst info)) (Graph.edges g)
        in
          #layout (runHierarchyTree (opts, rootTree, maxD, edges))
        end
    end

  fun deriveHierarchyFromGraph (g : ('n, 'e) Graph.t) : GraphHierarchy.t * (Graph.node_id -> Graph.node_id) * Graph.node_id vector =
    let
      val {csr, denseToNode, ...} = Graph.toCsrWithMap (fn _ => 1.0) g
      val n = GraphCsr.nodeCount csr
      val uvw = GraphCsr.undirectedView (GraphCsr.fullView csr)
      val wcc = GraphTraverse.wcc uvw
      val numWcc = #count wcc
    in
      if numWcc <= 1 andalso GraphCsr.edgeCount csr > 0 then
        let
          val part = GraphCommunity.louvain GraphCommunity.defaultCommunity uvw
        in
          (#hierarchy part, fn u => Vector.sub (denseToNode, u), denseToNode)
        end
      else if numWcc <= 1 then
        (GraphHierarchy.flat n, fn u => Vector.sub (denseToNode, u), denseToNode)
      else
        let
          val nodeClust = Vector.tabulate (n, fn u => 1 + Vector.sub (#componentOf wcc, u))
          val parents = Vector.tabulate (1 + numWcc, fn c => if c = 0 then NONE else SOME 0)
          val h = GraphHierarchy.fromParentArray {
            clusterCount = 1 + numWcc,
            clusterParents = parents,
            nodeClusters = nodeClust
          }
        in
          (h, fn u => Vector.sub (denseToNode, u), denseToNode)
        end
    end

  fun layoutWithResult (opts : options) (g : ('n, 'e) Graph.t) : result =
    let
      val () = validateOptions opts
      val n = Graph.nodeCount g
      val m = Graph.edgeCount g
      val () = GraphVizLimits.checkNodes (#limits opts, n)
      val () = GraphVizLimits.checkEdges (#limits opts, m)
    in
      if n = 0 then
        {layout = GraphGeom.emptyLayout, sectors = [], circles = [], maxDepth = 0}
      else if #mode opts = DiscoPacking then
        let
          val {csr, nodeToDense, denseToNode} = Graph.toCsrWithMap (fn _ => 1.0) g
          val uvw = GraphCsr.undirectedView (GraphCsr.fullView csr)
          val wcc = GraphTraverse.wcc uvw
          val numComps = #count wcc
          val comps = #components wcc
          val compOf = #componentOf wcc
          val edgeList = Graph.edges g
          val compEdgesArr = Array.array (numComps, [] : (Graph.edge_id * Graph.node_id * Graph.node_id) list)
          val () = List.app (fn (eid, info) =>
            let
              val src = #src info
              val dst = #dst info
              val cs = Vector.sub (compOf, nodeToDense src)
              val cd = Vector.sub (compOf, nodeToDense dst)
            in
              if cs = cd andalso cs >= 0 andalso cs < numComps then
                Array.update (compEdgesArr, cs, (eid, src, dst) :: Array.sub (compEdgesArr, cs))
              else ()
            end) edgeList
          val gap = #gapPt opts
          val pad = #paddingPt opts

          fun layoutOneComp cid =
            let
              val compDense = Vector.sub (comps, cid)
              val k = List.length compDense
              val compEdges = List.rev (Array.sub (compEdgesArr, cid))
              val subRects = List.map (fn u =>
                let val nid = Vector.sub (denseToNode, u)
                in (nid, sanitizeSize (opts, nid)) end) compDense
              val (placed, _) =
                if k = 1 then
                  let val (nid, sz) = List.hd subRects
                  in ([(nid, {minX = 0.0, minY = 0.0, maxX = #width sz, maxY = #height sz})], sz) end
                else
                  (* Arrange component nodes in a small ring or grid inside the component *)
                  let
                    val maxD = List.foldl (fn ((_, s : G.size), mx) =>
                      Real.max (mx, Math.sqrt (#width s * #width s + #height s * #height s))) 0.0 subRects
                    val r = Real.max (maxD, (Real.fromInt k * (maxD + gap)) / (2.0 * Math.pi))
                    val step = 2.0 * Math.pi / Real.fromInt k
                    val items = mapi (fn (i, (nid, sz)) =>
                      let
                        val ang = Real.fromInt i * step
                        val cx = r + maxD * 0.5 + r * Math.cos ang
                        val cy = r + maxD * 0.5 + r * Math.sin ang
                        val b = {minX = cx - 0.5 * #width sz, minY = cy - 0.5 * #height sz,
                                 maxX = cx + 0.5 * #width sz, maxY = cy + 0.5 * #height sz}
                      in
                        (nid, b)
                      end) subRects
                  in
                    (items, {width = 2.0 * r + maxD, height = 2.0 * r + maxD})
                  end
              val nodeGeoms = Vector.fromList (List.map (fn (nid, b) =>
                {node = nid, box = b, center = G.boxCenter b, shape = GraphShape.Box}) placed)
              val nMap = Vector.foldl (fn (ng : GraphGeom.node_geom, mp) =>
                IntMap.insert (mp, #node ng, ng)) IntMap.empty nodeGeoms
              val edgeGeoms = Vector.fromList (List.map (fn (eid, src, dst) =>
                case (IntMap.find (nMap, src), IntMap.find (nMap, dst)) of
                  (SOME sng, SOME dng) =>
                    if src = dst then
                      let val c = #center sng
                      in
                        {edge = eid, segments = [G.SegLine (c, c)], bendPoints = [],
                         junctionPoints = [], srcPort = NONE, dstPort = NONE}
                      end
                    else
                      let val (p0, p1) = GraphShape.clipEdge {
                            srcShape = #shape sng, srcBox = #box sng,
                            dstShape = #shape dng, dstBox = #box dng
                          }
                      in
                        {edge = eid, segments = [G.SegLine (p0, p1)], bendPoints = [],
                         junctionPoints = [], srcPort = NONE, dstPort = NONE}
                      end
                | _ =>
                    {edge = eid, segments = [], bendPoints = [],
                     junctionPoints = [], srcPort = NONE, dstPort = NONE}) compEdges)
            in
              GraphGeom.makeLayout {
                nodes = nodeGeoms, ports = Vector.fromList [],
                clusters = Vector.fromList [], edges = edgeGeoms, labels = Vector.fromList []
              }
            end
          val compLays = List.tabulate (numComps, layoutOneComp)
          val packed = packLayouts (#packStrategy opts) {gapPt = gap + pad, targetAspect = #targetAspect opts} compLays
        in
          {layout = packed, sectors = [], circles = [], maxDepth = 1}
        end
      else
        let
          val (h, _, denseToNode) = deriveHierarchyFromGraph g
          val (rootTree, maxD) = buildHierarchyTree (opts, h)
          (* Iteratively map dense node indices back to original Graph.node_ids in tree *)
          datatype remap_frame =
              EnterRemap of tree_node
            | ExitRemap of hier_item * int * real * int
          fun popN (0, stk, acc) = (acc, stk)
            | popN (k, x :: xs, acc) = popN (k - 1, xs, x :: acc)
            | popN (_, [], acc) = (acc, [])
          fun remapLoop ([], res :: _) = res
            | remapLoop ([], []) = rootTree
            | remapLoop (EnterRemap (TN {kind, depth, weight, children}) :: frames, results) =
                let
                  val kind' =
                    case kind of
                      ClusterItem c => ClusterItem c
                    | LeafNodeItem u => LeafNodeItem (Vector.sub (denseToNode, u))
                in
                  if List.null children then
                    remapLoop (frames, TN {kind = kind', depth = depth, weight = weight, children = []} :: results)
                  else
                    remapLoop (List.map EnterRemap children @ (ExitRemap (kind', depth, weight, List.length children) :: frames), results)
                end
            | remapLoop (ExitRemap (kind', depth, weight, numCh) :: frames, results) =
                let val (ch', results') = popN (numCh, results, [])
                in remapLoop (frames, TN {kind = kind', depth = depth, weight = weight, children = ch'} :: results') end
          val treeMapped = remapLoop ([EnterRemap rootTree], [])
          val edges = List.map (fn (eid, info) => (eid, #src info, #dst info)) (Graph.edges g)
        in
          runHierarchyTree (opts, treeMapped, maxD, edges)
        end
    end

  fun layout opts g = #layout (layoutWithResult opts g)
end
