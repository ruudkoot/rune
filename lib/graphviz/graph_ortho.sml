(* Orthogonal, planar straight-line, upward planar, visibility, series-parallel,
   and octilinear metro-map graph layout engines.

   Implements: GRAPH_ORTHO *)
structure GraphOrtho :> GRAPH_ORTHO =
struct
  structure G = Geom2d

  structure IntPairMap =
  struct
    type 'a map = 'a IntMap.map IntMap.map
    val empty : 'a map = IntMap.empty
    fun find (m : 'a map, (a : int, b : int)) : 'a option =
      case IntMap.find (m, a) of
        SOME inner => IntMap.find (inner, b)
      | NONE => NONE
    fun insert (m : 'a map, (a : int, b : int), v : 'a) : 'a map =
      let val inner = getOpt (IntMap.find (m, a), IntMap.empty)
      in IntMap.insert (m, a, IntMap.insert (inner, b, v)) end
    fun remove (m : 'a map, (a : int, b : int)) : 'a map =
      case IntMap.find (m, a) of
        NONE => m
      | SOME inner => IntMap.insert (m, a, IntMap.remove (inner, b))
  end

  (* ---- Public types ---- *)

  datatype algorithm =
      OrthoTamassia
    | OrthoKandinsky
    | StraightSchnyder
    | StraightFpp
    | StraightTutte
    | UpwardPlanar
    | VisibilityRep
    | SeriesParallel
    | OctilinearMetro

  datatype compactor =
      CompactFlow
    | CompactVpsc

  type options = {
    algorithm : algorithm,
    compactor : compactor,
    gridStepPt : real,
    nodesepPt : real,
    ranksepPt : real,
    defaultNodeSize : G.size,
    defaultNodeShape : GraphShape.t,
    nodeSize : Graph.node_id -> G.size,
    nodeShape : Graph.node_id -> GraphShape.t,
    initialPos : (Graph.node_id -> G.point) option,
    limits : GraphVizLimits.limits
  }

  type result = {
    layout : GraphGeom.layout,
    crossingDummyNodes : Graph.node_id list,
    crossingPoints : G.point list,
    crossingCount : int,
    bendCount : int,
    componentCount : int,
    usedPlanar : bool
  }

  val defaultOptions : options = {
    algorithm = OrthoTamassia,
    compactor = CompactFlow,
    gridStepPt = 20.0,
    nodesepPt = 24.0,
    ranksepPt = 32.0,
    defaultNodeSize = {width = 28.0, height = 20.0},
    defaultNodeShape = GraphShape.Box,
    nodeSize = fn _ => {width = 28.0, height = 20.0},
    nodeShape = fn _ => GraphShape.Box,
    initialPos = NONE,
    limits = GraphVizLimits.defaultLimits
  }

  fun withAlgorithm (alg : algorithm) (opts : options) : options = {
    algorithm = alg,
    compactor = #compactor opts,
    gridStepPt = #gridStepPt opts,
    nodesepPt = #nodesepPt opts,
    ranksepPt = #ranksepPt opts,
    defaultNodeSize = #defaultNodeSize opts,
    defaultNodeShape = #defaultNodeShape opts,
    nodeSize = #nodeSize opts,
    nodeShape = #nodeShape opts,
    initialPos = #initialPos opts,
    limits = #limits opts
  }

  fun withCompactor (cmp : compactor) (opts : options) : options = {
    algorithm = #algorithm opts,
    compactor = cmp,
    gridStepPt = #gridStepPt opts,
    nodesepPt = #nodesepPt opts,
    ranksepPt = #ranksepPt opts,
    defaultNodeSize = #defaultNodeSize opts,
    defaultNodeShape = #defaultNodeShape opts,
    nodeSize = #nodeSize opts,
    nodeShape = #nodeShape opts,
    initialPos = #initialPos opts,
    limits = #limits opts
  }

  (* ---- Validation and small utilities ---- *)

  fun failArg (msg : string) =
    GraphError.fail (GraphError.InvalidArgument, msg)

  fun validateOptions (opts : options, nNodes : int, nEdges : int) : unit =
    let
      val () = GraphVizLimits.validate (#limits opts)
      val () = GraphVizLimits.checkNodes (#limits opts, nNodes)
      val () = GraphVizLimits.checkEdges (#limits opts, nEdges)
      fun badR x = not (Real.isFinite x)
    in
      if badR (#gridStepPt opts) orelse #gridStepPt opts <= 0.0 then
        failArg "gridStepPt must be finite and positive"
      else if badR (#nodesepPt opts) orelse #nodesepPt opts < 0.0 then
        failArg "nodesepPt must be finite and non-negative"
      else if badR (#ranksepPt opts) orelse #ranksepPt opts < 0.0 then
        failArg "ranksepPt must be finite and non-negative"
      else if badR (#width (#defaultNodeSize opts)) orelse #width (#defaultNodeSize opts) <= 0.0
              orelse badR (#height (#defaultNodeSize opts)) orelse #height (#defaultNodeSize opts) <= 0.0 then
        failArg "defaultNodeSize must have finite positive dimensions"
      else ()
    end

  fun toGraphLimits (lim : GraphVizLimits.limits) : GraphLimits.limits = {
    maxNodes = #maxNodes lim,
    maxEdges = #maxEdges lim,
    maxCrossings = #maxCrossings lim,
    maxIsoStates = #maxIsoStates GraphLimits.defaultLimits,
    exactBudget = #exactBudget GraphLimits.defaultLimits
  }

  fun listAppi (f : int * 'a -> unit) (xs : 'a list) : unit =
    let
      fun go (_, []) = ()
        | go (i, y :: ys) = (f (i, y); go (i + 1, ys))
    in
      go (0, xs)
    end

  fun listMapi (f : int * 'a -> 'b) (xs : 'a list) : 'b list =
    let
      fun go (_, [], acc) = List.rev acc
        | go (i, y :: ys, acc) = go (i + 1, ys, f (i, y) :: acc)
    in
      go (0, xs, [])
    end

  fun safeNodeSize (opts : options, u : Graph.node_id) : G.size =
    let
      val sz = #nodeSize opts u
      val w = if Real.isFinite (#width sz) andalso #width sz > 0.0 then #width sz else #width (#defaultNodeSize opts)
      val h = if Real.isFinite (#height sz) andalso #height sz > 0.0 then #height sz else #height (#defaultNodeSize opts)
    in
      {width = w, height = h}
    end

  fun safeRound (x : real) : int =
    if not (Real.isFinite x) then 0
    else if x >= 1.0e8 then 100000000
    else if x <= ~1.0e8 then ~100000000
    else Real.round x

  fun mod4 (x : int) : int =
    let val r = x mod 4
    in if r < 0 then r + 4 else r end

  fun maxDimVec (defaultSz : G.size, sizes : G.size vector) : real =
    Vector.foldl (fn (sz : G.size, acc) =>
      Real.max (acc, Real.max (#width sz, #height sz)))
      (Real.max (#width defaultSz, #height defaultSz))
      sizes

  fun boxFromCenter (c : G.point, sz : G.size) : G.box = {
    minX = #x c - 0.5 * #width sz,
    minY = #y c - 0.5 * #height sz,
    maxX = #x c + 0.5 * #width sz,
    maxY = #y c + 0.5 * #height sz
  }

  fun ptsClose (a : G.point, b : G.point, eps : real) : bool =
    Real.abs (#x a - #x b) <= eps andalso Real.abs (#y a - #y b) <= eps

  fun segIntersectsBox (b : G.box, p0 : G.point, p1 : G.point) : bool =
    let
      val w = #maxX b - #minX b
      val h = #maxY b - #minY b
    in
      if w <= 2.0e~5 orelse h <= 2.0e~5 then false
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

  fun segsFromPoints (pts : G.point list) : G.segment list =
    let
      fun go (p :: (rest as (q :: _)), acc) =
            if ptsClose (p, q, 1.0e~7) then go (rest, acc)
            else go (rest, G.SegLine (p, q) :: acc)
        | go (_, acc) = List.rev acc
    in
      go (pts, [])
    end

  fun simplifyCollinearPoints (pts : G.point list) : G.point list =
    let
      fun dedup [] = []
        | dedup [p] = [p]
        | dedup (p :: q :: rest) =
            if ptsClose (p, q, 1.0e~7) then dedup (p :: rest)
            else p :: dedup (q :: rest)
      fun collinear (a : G.point, b : G.point, c : G.point) : bool =
        let
          val dx1 = #x b - #x a
          val dy1 = #y b - #y a
          val dx2 = #x c - #x b
          val dy2 = #y c - #y b
          val cross = Real.abs (dx1 * dy2 - dy1 * dx2)
          val dot = dx1 * dx2 + dy1 * dy2
          val scale = Real.max (1.0, (Real.abs dx1 + Real.abs dy1) * (Real.abs dx2 + Real.abs dy2))
        in
          cross <= 1.0e~7 * scale andalso dot >= ~1.0e~9 * scale
        end
      fun prune (a :: b :: c :: rest) =
            if collinear (a, b, c) then prune (a :: c :: rest)
            else a :: prune (b :: c :: rest)
        | prune xs = xs
    in
      prune (dedup pts)
    end

  fun bendsFromPoints (pts : G.point list) : G.point list =
    case pts of
      _ :: mid =>
        (case List.rev mid of
           _ :: innerRev => List.rev innerRev
         | [] => [])
    | [] => []

  fun countEdgeBends (eg : GraphGeom.edge_geom) : int =
    case #bendPoints eg of
      [] =>
        (case #segments eg of
           [] => 0
         | [_] => 0
         | segs => List.length segs - 1)
    | bs => List.length bs

  (* Clip segment endpoints against box/shape boundaries along the segment ray so
     orthogonal and octilinear angles stay exact while avoiding node interiors. *)
  fun clipBoxPointAlongDir (b : G.box, center : G.point, dir : G.vec) : G.point =
    let
      val dx = #dx dir
      val dy = #dy dir
      val hw = 0.5 * (#maxX b - #minX b)
      val hh = 0.5 * (#maxY b - #minY b)
      val tx = if Real.abs dx > 1.0e~12 then hw / Real.abs dx else Real.posInf
      val ty = if Real.abs dy > 1.0e~12 then hh / Real.abs dy else Real.posInf
      val t = Real.min (tx, ty)
    in
      if not (Real.isFinite t) then center
      else G.pt (#x center + t * dx, #y center + t * dy)
    end

  fun clipPolylineToNodes (srcBox : G.box, srcCenter : G.point, srcShape : GraphShape.t,
                           dstBox : G.box, dstCenter : G.point, dstShape : GraphShape.t,
                           pts : G.point list, preserveAxisAngles : bool) : G.point list =
    case pts of
      [] => []
    | [p] => [p]
    | p0 :: p1 :: rest =>
        let
          val clipStart =
            if not (ptsClose (p0, srcCenter, 1.0e~4)) then p0
            else if preserveAxisAngles then
              clipBoxPointAlongDir (srcBox, srcCenter, G.subPt (p1, srcCenter))
            else
              (case GraphShape.clipRay {shape = srcShape, box = srcBox, origin = srcCenter, dir = G.subPt (p1, srcCenter)} of
                 SOME q => q
               | NONE => clipBoxPointAlongDir (srcBox, srcCenter, G.subPt (p1, srcCenter)))
          val revAll = List.rev (clipStart :: p1 :: rest)
          val newRev =
            case revAll of
              qLast :: qPrev :: qRest =>
                let
                  val clipEnd =
                    if not (ptsClose (qLast, dstCenter, 1.0e~4)) then qLast
                    else if preserveAxisAngles then
                      clipBoxPointAlongDir (dstBox, dstCenter, G.subPt (qPrev, dstCenter))
                    else
                      (case GraphShape.clipRay {shape = dstShape, box = dstBox, origin = dstCenter, dir = G.subPt (qPrev, dstCenter)} of
                         SOME q => q
                       | NONE => clipBoxPointAlongDir (dstBox, dstCenter, G.subPt (qPrev, dstCenter)))
                in
                  clipEnd :: qPrev :: qRest
                end
            | _ => revAll
        in
          List.rev newRev
        end

  (* Route self-loops cleanly along the top-right corner of the node box. *)
  fun routeSelfLoop (edgeId : Graph.edge_id, box : G.box, loopIdx : int, step : real) : GraphGeom.edge_geom =
    let
      val off = step * (0.45 + 0.35 * Real.fromInt loopIdx)
      val p0 = G.pt (#maxX box, #minY box + 0.25 * (#maxY box - #minY box))
      val p1 = G.pt (#maxX box + off, #y p0)
      val p2 = G.pt (#x p1, #minY box - off)
      val p3 = G.pt (#maxX box - 0.25 * (#maxX box - #minX box), #y p2)
      val p4 = G.pt (#x p3, #minY box)
      val pts = [p0, p1, p2, p3, p4]
    in
      {
        edge = edgeId,
        segments = segsFromPoints pts,
        bendPoints = [p1, p2, p3],
        junctionPoints = [],
        srcPort = NONE,
        dstPort = NONE
      }
    end

  (* ---- Validators: isStrictlyOrthogonal / isStrictlyOctilinear ---- *)

  fun isStrictlyOrthogonal (lay : GraphGeom.layout) : bool =
    let
      val eps = 1.0e~6
      fun okSeg (G.SegLine (a, b)) =
            let
              val dx = Real.abs (#x b - #x a)
              val dy = Real.abs (#y b - #y a)
              val scale = Real.max (1.0, dx + dy)
            in
              dx <= eps * scale orelse dy <= eps * scale
            end
        | okSeg _ = false
      fun okEdge (eg : GraphGeom.edge_geom) = List.all okSeg (#segments eg)
    in
      Vector.all okEdge (#edges lay)
    end

  fun isStrictlyOctilinear (lay : GraphGeom.layout) : bool =
    let
      val eps = 1.0e~6
      fun okSeg (G.SegLine (a, b)) =
            let
              val dx = Real.abs (#x b - #x a)
              val dy = Real.abs (#y b - #y a)
              val scale = Real.max (1.0, dx + dy)
            in
              dx <= eps * scale orelse dy <= eps * scale
              orelse Real.abs (dx - dy) <= eps * scale
            end
        | okSeg _ = false
      fun okEdge (eg : GraphGeom.edge_geom) = List.all okSeg (#segments eg)
    in
      Vector.all okEdge (#edges lay)
    end

  (* ---- Internal component record and shelf packing ---- *)

  type comp_data = {
    localN : int,
    localToOrigNode : Graph.node_id vector,
    origNodeToLocal : int IntMap.map,
    localSizes : G.size vector,
    localShapes : GraphShape.t vector,
    edges : {localSrc : int, localDst : int, origEdge : Graph.edge_id} list,
    selfLoops : {localU : int, origEdge : Graph.edge_id} list
  }

  type comp_result = {
    nodes : GraphGeom.node_geom list,
    ports : GraphGeom.port_geom list,
    edges : GraphGeom.edge_geom list,
    crossingDummyNodes : Graph.node_id list,
    crossingPoints : G.point list,
    crossingCount : int,
    bendCount : int,
    usedPlanar : bool
  }

  fun translateSeg (dx : real, dy : real, s : G.segment) : G.segment =
    let val m = G.translate (dx, dy)
    in G.transformSegment (m, s) end

  fun translateEdgeGeom (dx : real, dy : real, eg : GraphGeom.edge_geom) : GraphGeom.edge_geom = {
    edge = #edge eg,
    segments = List.map (fn s => translateSeg (dx, dy, s)) (#segments eg),
    bendPoints = List.map (fn p => G.pt (#x p + dx, #y p + dy)) (#bendPoints eg),
    junctionPoints = List.map (fn p => G.pt (#x p + dx, #y p + dy)) (#junctionPoints eg),
    srcPort = #srcPort eg,
    dstPort = #dstPort eg
  }

  fun translateNodeGeom (dx : real, dy : real, ng : GraphGeom.node_geom) : GraphGeom.node_geom = {
    node = #node ng,
    box = {
      minX = #minX (#box ng) + dx,
      minY = #minY (#box ng) + dy,
      maxX = #maxX (#box ng) + dx,
      maxY = #maxY (#box ng) + dy
    },
    center = G.pt (#x (#center ng) + dx, #y (#center ng) + dy),
    shape = #shape ng
  }

  fun translatePortGeom (dx : real, dy : real, pg : GraphGeom.port_geom) : GraphGeom.port_geom = {
    node = #node pg,
    port = #port pg,
    side = #side pg,
    pos = G.pt (#x (#pos pg) + dx, #y (#pos pg) + dy)
  }

  fun compBounds (cr : comp_result) : G.box =
    let
      val bb0 = List.foldl (fn (ng : GraphGeom.node_geom, acc) =>
        G.unionBBox (acc, G.Box (#box ng))) G.EmptyBox (#nodes cr)
      val bb1 = List.foldl (fn (eg : GraphGeom.edge_geom, acc) =>
        G.unionBBox (acc, G.contoursBounds [#segments eg])) bb0 (#edges cr)
    in
      case bb1 of
        G.Box b => b
      | G.EmptyBox => {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0}
    end

  fun packComponents (gap : real, comps : comp_result list) : comp_result =
    case comps of
      [] => {
        nodes = [], ports = [], edges = [],
        crossingDummyNodes = [], crossingPoints = [],
        crossingCount = 0, bendCount = 0, usedPlanar = true
      }
    | [single] =>
        let
          val b = compBounds single
          val dx = ~(#minX b)
          val dy = ~(#minY b)
        in
          {
            nodes = List.map (fn ng => translateNodeGeom (dx, dy, ng)) (#nodes single),
            ports = List.map (fn pg => translatePortGeom (dx, dy, pg)) (#ports single),
            edges = List.map (fn eg => translateEdgeGeom (dx, dy, eg)) (#edges single),
            crossingDummyNodes = #crossingDummyNodes single,
            crossingPoints = List.map (fn p => G.pt (#x p + dx, #y p + dy)) (#crossingPoints single),
            crossingCount = #crossingCount single,
            bendCount = #bendCount single,
            usedPlanar = #usedPlanar single
          }
        end
    | _ =>
        let
          val measured = List.map (fn cr =>
            let
              val b = compBounds cr
              val w = Real.max (1.0, #maxX b - #minX b)
              val h = Real.max (1.0, #maxY b - #minY b)
            in
              (cr, b, w, h)
            end) comps
          val totalArea = List.foldl (fn ((_, _, w, h), acc) => acc + (w + gap) * (h + gap)) 0.0 measured
          val maxCompW = List.foldl (fn ((_, _, w, _), acc) => Real.max (acc, w)) 0.0 measured
          val shelfMaxW = Real.max (maxCompW, 1.35 * Math.sqrt totalArea)

          val curX = ref 0.0
          val curY = ref 0.0
          val rowH = ref 0.0
          val nodesAcc = ref ([] : GraphGeom.node_geom list)
          val portsAcc = ref ([] : GraphGeom.port_geom list)
          val edgesAcc = ref ([] : GraphGeom.edge_geom list)
          val dummiesAcc = ref ([] : Graph.node_id list)
          val cPtsAcc = ref ([] : G.point list)
          val cCount = ref 0
          val bCount = ref 0
          val allPlanar = ref true

          val () = List.app (fn (cr, b, w, h) =>
            let
              val () =
                if !curX > 0.0 andalso !curX + w > shelfMaxW then
                  (curX := 0.0; curY := !curY + !rowH + gap; rowH := 0.0)
                else ()
              val dx = !curX - #minX b
              val dy = !curY - #minY b
            in
              List.app (fn ng => nodesAcc := translateNodeGeom (dx, dy, ng) :: !nodesAcc) (#nodes cr);
              List.app (fn pg => portsAcc := translatePortGeom (dx, dy, pg) :: !portsAcc) (#ports cr);
              List.app (fn eg => edgesAcc := translateEdgeGeom (dx, dy, eg) :: !edgesAcc) (#edges cr);
              List.app (fn d => dummiesAcc := d :: !dummiesAcc) (#crossingDummyNodes cr);
              List.app (fn p => cPtsAcc := G.pt (#x p + dx, #y p + dy) :: !cPtsAcc) (#crossingPoints cr);
              cCount := !cCount + #crossingCount cr;
              bCount := !bCount + #bendCount cr;
              allPlanar := (!allPlanar andalso #usedPlanar cr);
              curX := !curX + w + gap;
              rowH := Real.max (!rowH, h)
            end) measured
        in
          {
            nodes = List.rev (!nodesAcc),
            ports = List.rev (!portsAcc),
            edges = List.rev (!edgesAcc),
            crossingDummyNodes = List.rev (!dummiesAcc),
            crossingPoints = List.rev (!cPtsAcc),
            crossingCount = !cCount,
            bendCount = !bCount,
            usedPlanar = !allPlanar
          }
        end

  (* ---- Compaction solvers: 1D DAG longest-path / Network Simplex / VPSC ---- *)

  (* Given N variables (0..N-1) and directed separation constraints (u, v, minGap, weight)
     meaning coord[v] - coord[u] >= minGap while minimizing sum weight * (coord[v] - coord[u]),
     solve either by GraphFlow.networkSimplex dual potentials or Geom2dMesh.vpscSolve. *)
  fun solve1dCompact (cmp : compactor, nVars : int,
                      constraints : {u : int, v : int, gap : real, weight : real} list,
                      desiredOpt : real vector option) : real vector =
    if nVars <= 0 then Vector.fromList []
    else if null constraints then
      (case desiredOpt of SOME d => d | NONE => Vector.tabulate (nVars, fn _ => 0.0))
    else
      let
        (* Topological longest-path pass for initial feasible positions and fallback *)
        val inDeg = Array.array (nVars, 0)
        val outAdj = Array.array (nVars, ([] : (int * real) list))
        val () = List.app (fn {u, v, gap, ...} =>
          if u <> v andalso u >= 0 andalso u < nVars andalso v >= 0 andalso v < nVars then
            let val g = if Real.isFinite gap then Real.max (0.0, gap) else 0.0
            in
              Array.update (inDeg, v, Array.sub (inDeg, v) + 1);
              Array.update (outAdj, u, (v, g) :: Array.sub (outAdj, u))
            end
          else ()) constraints
        val q = DynArray.new (nVars, 0)
        val () =
          let
            fun init i =
              if i >= nVars then ()
              else (if Array.sub (inDeg, i) = 0 then DynArray.push (q, i) else (); init (i + 1))
          in init 0 end
        val longest = Array.array (nVars, 0.0)
        val topoCnt = ref 0
        val () =
          let
            fun bfs h =
              if h >= DynArray.length q then ()
              else
                let
                  val u = DynArray.sub (q, h)
                  val xu = Array.sub (longest, u)
                in
                  topoCnt := !topoCnt + 1;
                  List.app (fn (v, g) =>
                    (if xu + g > Array.sub (longest, v) then
                       Array.update (longest, v, xu + g)
                     else ();
                     let val d = Array.sub (inDeg, v) - 1
                     in
                       Array.update (inDeg, v, d);
                       if d = 0 then DynArray.push (q, v) else ()
                     end)) (Array.sub (outAdj, u));
                  bfs (h + 1)
                end
          in bfs 0 end

        val isDag = (!topoCnt = nVars)
      in
        if not isDag then
          Array.vector longest
        else
          case cmp of
            CompactVpsc =>
              let
                val desVec =
                  case desiredOpt of
                    SOME d => d
                  | NONE => Array.vector longest
                val vars = Vector.tabulate (nVars, fn i => {desired = Vector.sub (desVec, i), weight = 1.0})
                val seps = List.mapPartial (fn {u, v, gap, ...} =>
                  if u = v orelse u < 0 orelse u >= nVars orelse v < 0 orelse v >= nVars then NONE
                  else SOME {left = u, right = v, gap = if Real.isFinite gap then Real.max (0.0, gap) else 0.0}) constraints
                val xs = Geom2dMesh.vpscSolve {vars = vars, sepConstraints = seps}
              in
                if Vector.all Real.isFinite xs then
                  let
                    val minX = Vector.foldl Real.min Real.posInf xs
                    val shift = if Real.isFinite minX then ~minX else 0.0
                  in
                    Vector.map (fn x => x + shift) xs
                  end
                else Array.vector longest
              end
          | CompactFlow =>
              let
                (* Dual LP via GraphFlow.networkSimplex:
                   constraint x[v] - x[u] >= gap with objective min sum w * (x[v] - x[u]).
                   Arc v -> u with lower = 0, cap = posInf, cost = -gap;
                   supply[v] += w, supply[u] -= w; x[i] = potentials[i]. *)
                val sup = Array.array (nVars, 0.0)
                val arcAcc = DynArray.new (List.length constraints, {src = 0, dst = 0, weight = 1.0, directed = true})
                val capAcc = DynArray.new (List.length constraints, Real.posInf)
                val costAcc = DynArray.new (List.length constraints, 0.0)
                val () = List.app (fn {u, v, gap, weight} =>
                  if u = v orelse u < 0 orelse u >= nVars orelse v < 0 orelse v >= nVars then ()
                  else
                    let
                      val w = if Real.isFinite weight then Real.max (1.0e~4, weight) else 1.0e~4
                      val g = if Real.isFinite gap then Real.max (0.0, gap) else 0.0
                    in
                      Array.update (sup, v, Array.sub (sup, v) + w);
                      Array.update (sup, u, Array.sub (sup, u) - w);
                      DynArray.push (arcAcc, {src = v, dst = u, weight = 1.0, directed = true});
                      DynArray.push (capAcc, Real.posInf);
                      DynArray.push (costAcc, ~g)
                    end) constraints
                val mArcs = DynArray.length arcAcc
              in
                if mArcs = 0 then Array.vector longest
                else
                  let
                    val flowCsr = GraphCsr.fromEdges {
                      direction = GraphCsr.Directed,
                      nodeCount = nVars,
                      edges = DynArray.toList arcAcc
                    }
                    val res = GraphFlow.networkSimplex {
                      graph = GraphCsr.fullView flowCsr,
                      supply = Array.vector sup,
                      lower = NONE,
                      capacity = DynArray.toVector capAcc,
                      cost = DynArray.toVector costAcc
                    }
                  in
                    case #status res of
                      GraphFlow.McfOptimal =>
                        let
                          val pots = #potentials res
                        in
                          if Vector.all Real.isFinite pots then
                            let
                              val minP = Vector.foldl Real.min Real.posInf pots
                              val shift = if Real.isFinite minP then ~minP else 0.0
                            in
                              Vector.map (fn x => x + shift) pots
                            end
                          else Array.vector longest
                        end
                    | _ => Array.vector longest
                  end
              end
      end

  (* ---- Orthogonal Engine: Planarization + Tamassia / Kandinsky + Box Compaction ---- *)

  (* Compute planar orthogonal layout for one connected component. *)
  fun layoutOrthoComp (opts : options, isKandinsky : bool, comp : comp_data) : comp_result =
    let
      val n = #localN comp
      val step = #gridStepPt opts
      val nsep = Real.max (6.0, #nodesepPt opts)
      val portSep = Real.max (6.0, 0.45 * step)
      val toOrig = #localToOrigNode comp
    in
      if n = 0 then
        {nodes = [], ports = [], edges = [], crossingDummyNodes = [],
         crossingPoints = [], crossingCount = 0, bendCount = 0, usedPlanar = true}
      else if n = 1 then
        let
          val sz = Vector.sub (#localSizes comp, 0)
          val shp = Vector.sub (#localShapes comp, 0)
          val box = {minX = 0.0, minY = 0.0, maxX = #width sz, maxY = #height sz}
          val center = G.boxCenter box
          val ng = {node = Vector.sub (toOrig, 0), box = box, center = center, shape = shp}
          val loopEdges = listMapi (fn (idx, lp) =>
            routeSelfLoop (#origEdge lp, box, idx, step)) (#selfLoops comp)
        in
          {
            nodes = [ng], ports = [], edges = loopEdges,
            crossingDummyNodes = [], crossingPoints = [],
            crossingCount = 0,
            bendCount = List.foldl (fn (eg, a) => a + countEdgeBends eg) 0 loopEdges,
            usedPlanar = true
          }
        end
      else
        let
          val origEdges = #edges comp
          val mComp = List.length origEdges
          val origEdgeVec = Vector.fromList origEdges
          val compCsr = GraphCsr.fromEdgesUnweighted {
            direction = GraphCsr.Undirected,
            nodeCount = n,
            edges = List.map (fn e => (#localSrc e, #localDst e)) origEdges
          }
          val gLim = toGraphLimits (#limits opts)
          val pRes = GraphPlanar.planarizeWithLimits gLim (GraphCsr.fullView compCsr)
          val emb0 = #embedding pRes
          val pGraph = #planarGraph pRes
          val nPlanar = GraphEmbed.nodeCount emb0
          val ePlanar = GraphEmbed.edgeCount emb0
          val crossList = #crossings pRes
          val crossCount = List.length crossList
          val usedPlanar = (crossCount = 0)

          val isCrossing = Array.array (nPlanar, false)
          val () = List.app (fn (cn : GraphPlanar.crossing_node) =>
            if #node cn >= 0 andalso #node cn < nPlanar then
              Array.update (isCrossing, #node cn, true)
            else ()) crossList

          val maxDeg =
            let
              fun scan (u, best) =
                if u >= nPlanar then best
                else scan (u + 1, Int.max (best, GraphCsr.outDegree (pGraph, u)))
            in scan (0, 0) end

          val useCage = isKandinsky orelse maxDeg > 4

          (* Pick best outer face: largest face boundary in emb0 *)
          val emb =
            let
              val fCnt = GraphEmbed.faceCount emb0
              fun pickBest (f, bestF, bestLen) =
                if f >= fCnt then bestF
                else
                  let val len = List.length (GraphEmbed.faceBoundary (emb0, f))
                  in if len > bestLen then pickBest (f + 1, f, len) else pickBest (f + 1, bestF, bestLen) end
              val bestF = pickBest (0, GraphEmbed.outerFace emb0, ~1)
            in
              GraphEmbed.withOuterFace (emb0, bestF)
            end

          (* Step 1: Orthogonalization via GraphFlow.networkSimplex (Tamassia or Foesmeier-Kaufmann Kandinsky).
             Produces:
               - alphaArr[d] in {0, 1, 2, 3, 4} (where 0 uses Kandinsky bend-or-end)
               - bendsArr[d] >= 0 (+90deg left turns along d)
               - dartDir[d] in {0=E, 1=N, 2=W, 3=S}. *)
          val dCount = GraphEmbed.dartCount emb
          val workEmb = emb
          val dartMapToWork = Vector.tabulate (dCount, fn d => d)
          val nW = GraphEmbed.nodeCount workEmb
          val dW = GraphEmbed.dartCount workEmb
          val fW = GraphEmbed.faceCount workEmb
          val fOutW = GraphEmbed.outerFace workEmb

          (* Build Tamassia / Foesmeier-Kaufmann Kandinsky min-cost flow network:
             Nodes: 0 .. nW - 1 (vertices), nW .. nW + fW - 1 (faces) *)
          val totalFlowNodes = nW + fW
          val sup = Array.array (totalFlowNodes, 0.0)
          val () =
            let
              fun setVertSup v =
                if v >= nW then ()
                else
                  let
                    val deg = List.length (GraphEmbed.vertexDarts (workEmb, v))
                    val s = if deg = 0 then 0 else 4 - deg
                  in
                    Array.update (sup, v, Real.fromInt s);
                    setVertSup (v + 1)
                  end
              fun setFaceSup f =
                if f >= fW then ()
                else
                  let
                    val fLen = List.length (GraphEmbed.faceBoundary (workEmb, f))
                    val s = if f = fOutW then ~(fLen + 4) else 4 - fLen
                  in
                    Array.update (sup, nW + f, Real.fromInt s);
                    setFaceSup (f + 1)
                  end
            in
              setVertSup 0;
              setFaceSup 0
            end

          val flowEdges = DynArray.new (dW * 3, {src = 0, dst = 0, weight = 1.0, directed = true})
          val flowCaps = DynArray.new (dW * 3, 0.0)
          val flowCosts = DynArray.new (dW * 3, 0.0)
          val cornerArcIdx = Array.array (dW, ~1)
          val bendArcIdx = Array.array (dW, ~1)
          val zeroBendArcIdx = Array.array (dW, ~1)

          val () =
            let
              fun addDarts d =
                if d >= dW then ()
                else
                  let
                    val u = GraphEmbed.origin (workEmb, d)
                    val f = GraphEmbed.face (workEmb, d)
                    val tw = GraphEmbed.twin (workEmb, d)
                    val g = GraphEmbed.face (workEmb, tw)
                  in
                    if not (Array.sub (isCrossing, u)) then
                      let val aIdx = DynArray.length flowEdges
                      in
                        DynArray.push (flowEdges, {src = u, dst = nW + f, weight = 1.0, directed = true});
                        DynArray.push (flowCaps, 3.0);
                        DynArray.push (flowCosts, 0.0);
                        Array.update (cornerArcIdx, d, aIdx)
                      end
                    else ();
                    if f <> g then
                      let val aIdx = DynArray.length flowEdges
                      in
                        DynArray.push (flowEdges, {src = nW + f, dst = nW + g, weight = 1.0, directed = true});
                        DynArray.push (flowCaps, Real.posInf);
                        DynArray.push (flowCosts, 1.0);
                        Array.update (bendArcIdx, d, aIdx)
                      end
                    else ();
                    (* Kandinsky 0-angle bend-or-end arc: g -> u with cap = 1, cost = 1.0001.
                       1 unit of flow sets alpha(d) = 0 and adds +1 bend to twin(d). *)
                    if useCage andalso not (Array.sub (isCrossing, u)) then
                      let val zIdx = DynArray.length flowEdges
                      in
                        DynArray.push (flowEdges, {src = nW + g, dst = u, weight = 1.0, directed = true});
                        DynArray.push (flowCaps, 1.0);
                        DynArray.push (flowCosts, 1.0001);
                        Array.update (zeroBendArcIdx, d, zIdx)
                      end
                    else ();
                    addDarts (d + 1)
                  end
            in
              addDarts 0
            end

          val edgeFlows =
            if DynArray.length flowEdges = 0 then Vector.fromList []
            else
              let
                val fCsr = GraphCsr.fromEdges {
                  direction = GraphCsr.Directed,
                  nodeCount = totalFlowNodes,
                  edges = DynArray.toList flowEdges
                }
                val mcf = GraphFlow.networkSimplex {
                  graph = GraphCsr.fullView fCsr,
                  supply = Array.vector sup,
                  lower = NONE,
                  capacity = DynArray.toVector flowCaps,
                  cost = DynArray.toVector flowCosts
                }
              in
                case #status mcf of
                  GraphFlow.McfOptimal => #edgeFlows mcf
                | _ => Vector.tabulate (DynArray.length flowEdges, fn _ => 0.0)
              end

          (* Extract corner angles alpha[d] in {0..4} and bends[d] *)
          val alphaArr = Array.array (dW, 1)
          val bendsArr = Array.array (dW, 0)
          val () =
            let
              fun ex d =
                if d >= dW then ()
                else
                  let
                    val ca = Array.sub (cornerArcIdx, d)
                    val ba = Array.sub (bendArcIdx, d)
                    val za = Array.sub (zeroBendArcIdx, d)
                    val tw = GraphEmbed.twin (workEmb, d)
                    val extra = if ca >= 0 then safeRound (Vector.sub (edgeFlows, ca)) else 0
                    val zeroUsed =
                      if za >= 0 then Int.min (1, Int.max (0, safeRound (Vector.sub (edgeFlows, za))))
                      else 0
                    val b =
                      if ba >= 0 then Int.min (1024, Int.max (0, safeRound (Vector.sub (edgeFlows, ba))))
                      else 0
                  in
                    Array.update (alphaArr, d, Int.min (4, Int.max (0, 1 + extra - zeroUsed)));
                    Array.update (bendsArr, d, Array.sub (bendsArr, d) + b);
                    if zeroUsed > 0 then
                      Array.update (bendsArr, tw, Array.sub (bendsArr, tw) + zeroUsed)
                    else ();
                    ex (d + 1)
                  end
            in
              ex 0
            end

          (* Propagate orthogonal directions dir[d] in {0=E, 1=N, 2=W, 3=S} across workEmb *)
          val dartDir = Array.array (dW, ~1)
          val () =
            if dW > 0 then
              let
                val bfsQ = DynArray.new (dW, 0)
                val () =
                  let
                    fun seedAll d =
                      if d >= dW then ()
                      else
                        (if Array.sub (dartDir, d) < 0 then
                           (Array.update (dartDir, d, 0);
                            DynArray.push (bfsQ, d);
                            let
                              fun loop i =
                                if i >= DynArray.length bfsQ then ()
                                else
                                  let
                                    val cur = DynArray.sub (bfsQ, i)
                                    val curDir = Array.sub (dartDir, cur)
                                    val tw = GraphEmbed.twin (workEmb, cur)
                                    val nx = GraphEmbed.next (workEmb, cur)
                                    val bL = Array.sub (bendsArr, cur)
                                    val bR = Array.sub (bendsArr, tw)
                                    val arrDir = mod4 (curDir + bL - bR)
                                    val twDir = mod4 (arrDir + 2)
                                    val nxDir = mod4 (arrDir + 2 - Array.sub (alphaArr, nx))
                                  in
                                    if Array.sub (dartDir, tw) < 0 then
                                      (Array.update (dartDir, tw, twDir); DynArray.push (bfsQ, tw))
                                    else ();
                                    if Array.sub (dartDir, nx) < 0 then
                                      (Array.update (dartDir, nx, nxDir); DynArray.push (bfsQ, nx))
                                    else ();
                                    loop (i + 1)
                                  end
                            in loop (DynArray.length bfsQ - 1) end)
                         else ();
                         seedAll (d + 1))
                  in seedAll 0 end
              in () end
            else ()

          (* Step 2: Build the Box-and-Segment orthogonal topology for compaction.
             Every real non-crossing vertex u gets a box [xL, xR] x [yB, yT] with
             sides E, N, W, S carrying its incident darts in exact planar order.
             Every crossing dummy vertex gets a single point (xC, yC).
             Every dart d (from real edge e = 0..ePlanar-1) is subdivided into its
             orthogonal bend segments (each with known direction in {0..3}). *)

          (* Represent orthogonal vertices and segments on an exact track graph.
             Vertical track IDs (X) and Horizontal track IDs (Y) are assigned via union-find
             of collinear aligned segments! *)
          val maxOrthoVerts = n * 4 + nPlanar + dW * 4 + 32
          val ufParentX = DynArray.new (maxOrthoVerts, 0)
          val ufParentY = DynArray.new (maxOrthoVerts, 0)

          fun makeOrthoVert () =
            let val id = DynArray.length ufParentX
            in
              DynArray.push (ufParentX, id);
              DynArray.push (ufParentY, id);
              id
            end

          fun findRoot (arr : int DynArray.t, x : int) : int =
            let
              fun root r =
                let val p = DynArray.sub (arr, r)
                in if p = r then r else root p end
              val r = root x
              fun compress cur =
                if cur = r then ()
                else
                  let val p = DynArray.sub (arr, cur)
                  in DynArray.update (arr, cur, r); compress p end
            in
              compress x; r
            end

          fun unionAxis (arr : int DynArray.t, a : int, b : int) =
            let
              val ra = findRoot (arr, a)
              val rb = findRoot (arr, b)
            in
              if ra <> rb then DynArray.update (arr, rb, ra) else ()
            end

          (* Create node boxes for all non-crossing local vertices u = 0..n-1,
             and point vertices for crossing dummy vertices. *)
          val nodeNW = Array.array (n, 0)
          val nodeSW = Array.array (n, 0)
          val nodeSE = Array.array (n, 0)
          val nodeNE = Array.array (n, 0)
          val crossOrthoVert = Array.array (nPlanar, ~1)

          val () =
            let
              fun initBoxes u =
                if u >= n then ()
                else
                  let
                    val nw = makeOrthoVert ()
                    val sw = makeOrthoVert ()
                    val se = makeOrthoVert ()
                    val ne = makeOrthoVert ()
                  in
                    Array.update (nodeNW, u, nw);
                    Array.update (nodeSW, u, sw);
                    Array.update (nodeSE, u, se);
                    Array.update (nodeNE, u, ne);
                    (* Box wall alignments *)
                    unionAxis (ufParentX, nw, sw); (* Left wall *)
                    unionAxis (ufParentX, ne, se); (* Right wall *)
                    unionAxis (ufParentY, nw, ne); (* Top wall *)
                    unionAxis (ufParentY, sw, se); (* Bottom wall *)
                    initBoxes (u + 1)
                  end
              fun initCross u =
                if u >= nPlanar then ()
                else
                  (if Array.sub (isCrossing, u) then
                     Array.update (crossOrthoVert, u, makeOrthoVert ())
                   else ();
                   initCross (u + 1))
            in
              initBoxes 0;
              initCross 0
            end

          (* For each non-crossing local vertex u, collect its incident darts grouped by side
             (dir = 0: East, 1: North, 2: West, 3: South) in cyclic planar order! *)
          val sideDarts = Array.tabulate (n, fn _ => Array.array (4, ([] : int list)))
          val dartAttachVert = Array.array (2 * ePlanar, 0)
          val () =
            let
              fun gather u =
                if u >= n then ()
                else
                  let
                    val rawDs = GraphEmbed.vertexDarts (emb, u)
                    (* Rotate rawDs so no side wraps across the list boundary *)
                    fun dirOf d = Array.sub (dartDir, Vector.sub (dartMapToWork, d))
                    val ds =
                      case rawDs of
                        [] => []
                      | _ =>
                          let
                            val dVec = Vector.fromList rawDs
                            val k = Vector.length dVec
                            fun findBreak i =
                              if i >= k then ~1
                              else if dirOf (Vector.sub (dVec, i)) <> dirOf (Vector.sub (dVec, (i + k - 1) mod k)) then i
                              else findBreak (i + 1)
                            val bIdx =
                              case findBreak 0 of
                                ~1 =>
                                  let
                                    fun findCornerGap i =
                                      if i >= k then 0
                                      else
                                        let val prevD = Vector.sub (dVec, (i + k - 1) mod k)
                                        in
                                          if Array.sub (alphaArr, Vector.sub (dartMapToWork, prevD)) > 0 then i
                                          else findCornerGap (i + 1)
                                        end
                                  in findCornerGap 0 end
                              | idx => idx
                          in
                            List.tabulate (k, fn i => Vector.sub (dVec, (bIdx + i) mod k))
                          end
                    val () = List.app (fn d =>
                      let
                        val dir = dirOf d
                        val sArr = Array.sub (sideDarts, u)
                      in
                        Array.update (sArr, dir, d :: Array.sub (sArr, dir))
                      end) ds
                    val sArr = Array.sub (sideDarts, u)
                    val eastDs = List.rev (Array.sub (sArr, 0))
                    val northDs = Array.sub (sArr, 1) (* reversed CCW = left-to-right increasing X *)
                    val westDs = Array.sub (sArr, 2)  (* reversed CCW = bottom-to-top increasing Y *)
                    val southDs = List.rev (Array.sub (sArr, 3)) (* CCW = left-to-right increasing X *)
                  in
                    Array.update (sArr, 0, eastDs);
                    Array.update (sArr, 1, northDs);
                    Array.update (sArr, 2, westDs);
                    Array.update (sArr, 3, southDs);
                    gather (u + 1)
                  end
            in
              gather 0
            end

          (* Create port ortho vertices along each side of each box, recording separation constraints *)
          val boxSepList = ref ([] : {axisX : bool, a : int, b : int, gap : real, weight : real} list)
          val () =
            let
              fun buildBoxPorts u =
                if u >= n then ()
                else
                  let
                    val sz = Vector.sub (#localSizes comp, u)
                    val sArr = Array.sub (sideDarts, u)
                    val eastDs = Array.sub (sArr, 0)
                    val northDs = Array.sub (sArr, 1)
                    val westDs = Array.sub (sArr, 2)
                    val southDs = Array.sub (sArr, 3)

                    val nw = Array.sub (nodeNW, u)
                    val sw = Array.sub (nodeSW, u)
                    val se = Array.sub (nodeSE, u)
                    val ne = Array.sub (nodeNE, u)

                    val needW = Real.max (#width sz,
                      Real.fromInt (Int.max (List.length northDs, List.length southDs) + 1) * portSep)
                    val needH = Real.max (#height sz,
                      Real.fromInt (Int.max (List.length eastDs, List.length westDs) + 1) * portSep)

                    val () = boxSepList :=
                      {axisX = true, a = sw, b = se, gap = needW, weight = 0.05} ::
                      {axisX = false, a = sw, b = nw, gap = needH, weight = 0.05} :: !boxSepList

                    fun attachChain (axisX : bool, fixedWall : int, startV : int, endV : int, ds : int list, totalSpan : real) =
                      case ds of
                        [] => ()
                      | _ =>
                          let
                            val k = List.length ds
                            val pVerts = List.map (fn d =>
                              let val pv = makeOrthoVert ()
                              in
                                if axisX then unionAxis (ufParentY, pv, fixedWall)
                                else unionAxis (ufParentX, pv, fixedWall);
                                Array.update (dartAttachVert, d, pv);
                                pv
                              end) ds
                            val edgeMargin = 0.5 * (totalSpan - Real.fromInt (k - 1) * portSep)
                            val endGap = Real.max (4.0, edgeMargin)
                            fun link (prev, []) =
                                  boxSepList := {axisX = axisX, a = prev, b = endV, gap = endGap, weight = 0.01} :: !boxSepList
                              | link (prev, p :: rest) =
                                  let val g = if prev = startV then endGap else portSep
                                  in
                                    boxSepList := {axisX = axisX, a = prev, b = p, gap = g, weight = 0.01} :: !boxSepList;
                                    link (p, rest)
                                  end
                          in
                            link (startV, pVerts)
                          end
                  in
                    attachChain (false, se, se, ne, eastDs, needH);
                    attachChain (true, nw, nw, ne, northDs, needW);
                    attachChain (false, sw, sw, nw, westDs, needH);
                    attachChain (true, sw, sw, se, southDs, needW);
                    buildBoxPorts (u + 1)
                  end
            in
              buildBoxPorts 0
            end

          (* Build bend chains for each planar edge e = 0 .. ePlanar - 1 *)
          type oseg = {u : int, v : int, dir : int, minGap : real, weight : real}
          val orthoSegs = DynArray.new (ePlanar * 3, {u = 0, v = 0, dir = 0, minGap = 0.0, weight = 1.0})
          val planarEdgeOrthoVerts = Array.array (ePlanar, ([] : int list))

          val () =
            let
              fun buildEdge e =
                if e >= ePlanar then ()
                else
                  let
                    val d0 = 2 * e
                    val d1 = 2 * e + 1
                    val u0 = GraphEmbed.origin (emb, d0)
                    val v0 = GraphEmbed.origin (emb, d1)
                    val startOV = if Array.sub (isCrossing, u0) then Array.sub (crossOrthoVert, u0) else Array.sub (dartAttachVert, d0)
                    val endOV = if Array.sub (isCrossing, v0) then Array.sub (crossOrthoVert, v0) else Array.sub (dartAttachVert, d1)
                    val wd0 = Vector.sub (dartMapToWork, d0)
                    val wd1 = Vector.sub (dartMapToWork, d1)
                    val bL = Array.sub (bendsArr, wd0)
                    val bR = Array.sub (bendsArr, wd1)
                    val initDir = Array.sub (dartDir, wd0)

                    (* Build sequence of (turnStep, dirAfter) along d0.
                       When both bR > 0 and bL > 0 (Kandinsky 0-angle arcs at both
                       endpoints), emit the right (-1) turns near u0 followed by
                       the left (+1) turns near v0 so net turn = bL - bR matches dartDir. *)
                    val bendSteps =
                      List.tabulate (bR, fn _ => ~1) @ List.tabulate (bL, fn _ => 1)

                    fun trace (curV, curDir, [], accVs) =
                          let
                            val isHorizontal = (curDir = 0 orelse curDir = 2)
                            val () =
                              if isHorizontal then unionAxis (ufParentY, curV, endOV)
                              else unionAxis (ufParentX, curV, endOV)
                            val seg = {u = curV, v = endOV, dir = curDir, minGap = nsep, weight = 1.0}
                          in
                            DynArray.push (orthoSegs, seg);
                            Array.update (planarEdgeOrthoVerts, e, List.rev (endOV :: accVs))
                          end
                      | trace (curV, curDir, turn :: rest, accVs) =
                          let
                            val bv = makeOrthoVert ()
                            val isHorizontal = (curDir = 0 orelse curDir = 2)
                            val () =
                              if isHorizontal then unionAxis (ufParentY, curV, bv)
                              else unionAxis (ufParentX, curV, bv)
                            val seg = {u = curV, v = bv, dir = curDir, minGap = nsep, weight = 1.0}
                            val nextDir = (curDir + turn + 4) mod 4
                          in
                            DynArray.push (orthoSegs, seg);
                            trace (bv, nextDir, rest, bv :: accVs)
                          end
                  in
                    trace (startOV, initDir, bendSteps, [startOV]);
                    buildEdge (e + 1)
                  end
            in
              buildEdge 0
            end

          (* Build initial X-DAG and Y-DAG from segments and box walls, plus face-based
             non-overlapping separation constraints (Visibility / Rectangularization)! *)
          val nOV = DynArray.length ufParentX

          (* Build track equivalence classes *)
          fun buildTrackDAG (extraSeps : {axisX : bool, a : int, b : int, gap : real, weight : real} list) =
            let
              val xRep = Array.tabulate (nOV, fn v => findRoot (ufParentX, v))
              val yRep = Array.tabulate (nOV, fn v => findRoot (ufParentY, v))
              val xDense = Array.array (nOV, ~1)
              val yDense = Array.array (nOV, ~1)
              val nxTracks = ref 0
              val nyTracks = ref 0
              val () =
                let
                  fun assign v =
                    if v >= nOV then ()
                    else
                      let
                        val rx = Array.sub (xRep, v)
                        val ry = Array.sub (yRep, v)
                      in
                        if Array.sub (xDense, rx) < 0 then
                          (Array.update (xDense, rx, !nxTracks); nxTracks := !nxTracks + 1)
                        else ();
                        if Array.sub (yDense, ry) < 0 then
                          (Array.update (yDense, ry, !nyTracks); nyTracks := !nyTracks + 1)
                        else ();
                        assign (v + 1)
                      end
                in assign 0 end
              fun tx v = Array.sub (xDense, Array.sub (xRep, v))
              fun ty v = Array.sub (yDense, Array.sub (yRep, v))

              val xCons = ref ([] : {u : int, v : int, gap : real, weight : real} list)
              val yCons = ref ([] : {u : int, v : int, gap : real, weight : real} list)

              val () = List.app (fn {axisX, a, b, gap, weight} =>
                if axisX then xCons := {u = tx a, v = tx b, gap = gap, weight = weight} :: !xCons
                else yCons := {u = ty a, v = ty b, gap = gap, weight = weight} :: !yCons)
                (!boxSepList @ extraSeps)

              val () =
                let
                  val nSeg = DynArray.length orthoSegs
                  fun addSeg i =
                    if i >= nSeg then ()
                    else
                      let val s = DynArray.sub (orthoSegs, i)
                      in
                        (case #dir s of
                           0 => xCons := {u = tx (#u s), v = tx (#v s), gap = #minGap s, weight = #weight s} :: !xCons
                         | 2 => xCons := {u = tx (#v s), v = tx (#u s), gap = #minGap s, weight = #weight s} :: !xCons
                         | 1 => yCons := {u = ty (#u s), v = ty (#v s), gap = #minGap s, weight = #weight s} :: !yCons
                         | _ => yCons := {u = ty (#v s), v = ty (#u s), gap = #minGap s, weight = #weight s} :: !yCons);
                        addSeg (i + 1)
                      end
                in addSeg 0 end
            in
              (!nxTracks, !nyTracks, tx, ty, !xCons, !yCons)
            end

          (* Iterative visibility-repair compaction:
             Solve X and Y, then verify that no two non-adjacent node boxes overlap and
             no edge segment enters a non-incident node box interior or crosses another
             segment outside crossing nodes. If any overlap/collision exists, inject the
             exact missing separation constraint (preserving DAG acyclicity) and re-solve! *)
          fun canReach (nNodes : int, adj : int list array, src : int, dst : int) : bool =
            if src = dst then true
            else
              let
                val vis = Array.array (nNodes, false)
                val q = DynArray.new (32, src)
                val () = Array.update (vis, src, true)
                fun bfs h =
                  if h >= DynArray.length q then false
                  else
                    let val u = DynArray.sub (q, h)
                    in
                      if u = dst then true
                      else
                        let
                          fun push [] = bfs (h + 1)
                            | push (w :: ws) =
                                if w = dst then true
                                else if Array.sub (vis, w) then push ws
                                else (Array.update (vis, w, true); DynArray.push (q, w); push ws)
                        in push (Array.sub (adj, u)) end
                    end
              in
                bfs 0
              end

          val extraSeps = ref ([] : {axisX : bool, a : int, b : int, gap : real, weight : real} list)
          val finalXs = ref (Vector.fromList [])
          val finalYs = ref (Vector.fromList [])
          val finalTx = ref (fn (_ : int) => 0)
          val finalTy = ref (fn (_ : int) => 0)

          val maxRepairIter = Int.min (12, #maxIterations (#limits opts))
          val () =
            let
              fun solveIter iter =
                let
                  val (nxT, nyT, tx, ty, xCons, yCons) = buildTrackDAG (!extraSeps)
                  val xs = solve1dCompact (#compactor opts, nxT, xCons, NONE)
                  val ys = solve1dCompact (#compactor opts, nyT, yCons, NONE)
                  val () = (finalXs := xs; finalYs := ys; finalTx := tx; finalTy := ty)
                in
                  if iter >= maxRepairIter then ()
                  else
                    let
                      val xAdj = Array.array (nxT, ([] : int list))
                      val yAdj = Array.array (nyT, ([] : int list))
                      val () = List.app (fn {u, v, ...} =>
                        if u <> v then Array.update (xAdj, u, v :: Array.sub (xAdj, u)) else ()) xCons
                      val () = List.app (fn {u, v, ...} =>
                        if u <> v then Array.update (yAdj, u, v :: Array.sub (yAdj, u)) else ()) yCons

                      fun coordX ov = Vector.sub (xs, tx ov)
                      fun coordY ov = Vector.sub (ys, ty ov)

                      val added = ref false

                      fun tryAddX (aOV : int, bOV : int, gap : real) : bool =
                        let
                          val ta = tx aOV
                          val tb = tx bOV
                        in
                          if ta = tb orelse canReach (nxT, xAdj, tb, ta) then false
                          else
                            (extraSeps := {axisX = true, a = aOV, b = bOV, gap = gap, weight = 0.01} :: !extraSeps;
                             Array.update (xAdj, ta, tb :: Array.sub (xAdj, ta));
                             added := true;
                             true)
                        end

                      fun tryAddY (aOV : int, bOV : int, gap : real) : bool =
                        let
                          val ta = ty aOV
                          val tb = ty bOV
                        in
                          if ta = tb orelse canReach (nyT, yAdj, tb, ta) then false
                          else
                            (extraSeps := {axisX = false, a = aOV, b = bOV, gap = gap, weight = 0.01} :: !extraSeps;
                             Array.update (yAdj, ta, tb :: Array.sub (yAdj, ta));
                             added := true;
                             true)
                        end

                      (* Precompute node boxes; use exact encounter order for small/medium components
                         (n <= 128) to keep greedy DAG repair deterministic/stable, and X-sorted
                         sweep-line pruning for large graphs to avoid quadratic blowup. *)
                      val nodeBoxes = Vector.tabulate (n, fn u =>
                        (coordX (Array.sub (nodeSW, u)),
                         coordX (Array.sub (nodeSE, u)),
                         coordY (Array.sub (nodeSW, u)),
                         coordY (Array.sub (nodeNW, u))))
                      val halfNsep = 0.5 * nsep

                      fun resolveNodePair (u : int, v : int) : unit =
                        let
                          val (uL, uR, uB, uT) = Vector.sub (nodeBoxes, u)
                          val (vL, vR, vB, vT) = Vector.sub (nodeBoxes, v)
                          val ox = Real.min (uR, vR) - Real.max (uL, vL)
                          val oy = Real.min (uT, vT) - Real.max (uB, vB)
                        in
                          if ox > ~halfNsep andalso oy > ~halfNsep then
                            let
                              val uCx = 0.5 * (uL + uR)
                              val vCx = 0.5 * (vL + vR)
                              val uCy = 0.5 * (uB + uT)
                              val vCy = 0.5 * (vB + vT)
                              val ok =
                                if Real.abs (uCx - vCx) >= Real.abs (uCy - vCy) then
                                  if uCx <= vCx then
                                    tryAddX (Array.sub (nodeSE, u), Array.sub (nodeSW, v), nsep)
                                    orelse tryAddX (Array.sub (nodeSE, v), Array.sub (nodeSW, u), nsep)
                                  else
                                    tryAddX (Array.sub (nodeSE, v), Array.sub (nodeSW, u), nsep)
                                    orelse tryAddX (Array.sub (nodeSE, u), Array.sub (nodeSW, v), nsep)
                                else if uCy <= vCy then
                                  tryAddY (Array.sub (nodeNW, u), Array.sub (nodeSW, v), nsep)
                                  orelse tryAddY (Array.sub (nodeNW, v), Array.sub (nodeSW, u), nsep)
                                else
                                  tryAddY (Array.sub (nodeNW, v), Array.sub (nodeSW, u), nsep)
                                  orelse tryAddY (Array.sub (nodeNW, u), Array.sub (nodeSW, v), nsep)
                              val _ = ok
                            in () end
                          else ()
                        end

                      val useNodeSweep = n > 128
                      val maxNodeBoxW =
                        if useNodeSweep then
                          Vector.foldl (fn ((l, r, _, _), a) => Real.max (a, r - l)) 0.0 nodeBoxes
                        else 0.0
                      val nodeXOrd =
                        if useNodeSweep then
                          Vector.fromList (ListSort.sort (fn (a, b) =>
                            let
                              val la = #1 (Vector.sub (nodeBoxes, a))
                              val lb = #1 (Vector.sub (nodeBoxes, b))
                            in
                              case Real.compare (la, lb) of
                                EQUAL => Int.compare (a, b)
                              | ord => ord
                            end) (List.tabulate (n, fn i => i)))
                        else Vector.fromList []

                      (* 1. Check node-node box overlaps *)
                      val () =
                        if not useNodeSweep then
                          let
                            fun chkU u =
                              if u >= n then ()
                              else
                                let
                                  fun chkV v =
                                    if v >= n then ()
                                    else (resolveNodePair (u, v); chkV (v + 1))
                                in
                                  chkV (u + 1);
                                  chkU (u + 1)
                                end
                          in chkU 0 end
                        else
                          let
                            fun chkIdx idx =
                              if idx >= n then ()
                              else
                                let
                                  val u = Vector.sub (nodeXOrd, idx)
                                  val (_, uR, _, _) = Vector.sub (nodeBoxes, u)
                                  val xLimit = uR + halfNsep
                                  fun chkJdx jdx =
                                    if jdx >= n then ()
                                    else
                                      let
                                        val v = Vector.sub (nodeXOrd, jdx)
                                        val (vL, _, _, _) = Vector.sub (nodeBoxes, v)
                                      in
                                        if vL >= xLimit then ()
                                        else (resolveNodePair (u, v); chkJdx (jdx + 1))
                                      end
                                in
                                  chkJdx (idx + 1);
                                  chkIdx (idx + 1)
                                end
                          in chkIdx 0 end

                      (* 2. Check segment vs non-incident node box interior collisions *)
                      val nSeg = DynArray.length orthoSegs
                      val segInfos = Vector.tabulate (nSeg, fn i =>
                        let
                          val s = DynArray.sub (orthoSegs, i)
                          val su = #u s
                          val sv = #v s
                          val x0 = Real.min (coordX su, coordX sv)
                          val x1 = Real.max (coordX su, coordX sv)
                          val y0 = Real.min (coordY su, coordY sv)
                          val y1 = Real.max (coordY su, coordY sv)
                          val isH = (#dir s = 0 orelse #dir s = 2)
                        in
                          (i, s, isH, x0, x1, y0, y1)
                        end)

                      fun resolveSegNode (su : int, isHoriz : bool, sx0 : real, sx1 : real,
                                          sy0 : real, sy1 : real, u : int) : unit =
                        let
                          val (uL, uR, uB, uT) = Vector.sub (nodeBoxes, u)
                          val hitX = sx1 > uL + 1.0e~4 andalso sx0 < uR - 1.0e~4
                          val hitY = sy1 > uB + 1.0e~4 andalso sy0 < uT - 1.0e~4
                        in
                          if hitX andalso hitY then
                            if isHoriz then
                              let
                                val uMidY = 0.5 * (uB + uT)
                                val _ =
                                  if sy0 >= uMidY then
                                    tryAddY (Array.sub (nodeNW, u), su, 0.5 * nsep)
                                    orelse tryAddY (su, Array.sub (nodeSW, u), 0.5 * nsep)
                                  else
                                    tryAddY (su, Array.sub (nodeSW, u), 0.5 * nsep)
                                    orelse tryAddY (Array.sub (nodeNW, u), su, 0.5 * nsep)
                              in () end
                            else
                              let
                                val uMidX = 0.5 * (uL + uR)
                                val _ =
                                  if sx0 >= uMidX then
                                    tryAddX (Array.sub (nodeSE, u), su, 0.5 * nsep)
                                    orelse tryAddX (su, Array.sub (nodeSW, u), 0.5 * nsep)
                                  else
                                    tryAddX (su, Array.sub (nodeSW, u), 0.5 * nsep)
                                    orelse tryAddX (Array.sub (nodeSE, u), su, 0.5 * nsep)
                              in () end
                          else ()
                        end

                      fun lowerBoundNodeX (target : real) : int =
                        let
                          fun bs (lo, hi) =
                            if lo >= hi then lo
                            else
                              let
                                val mid = lo + (hi - lo) div 2
                                val u = Vector.sub (nodeXOrd, mid)
                              in
                                if #1 (Vector.sub (nodeBoxes, u)) < target then bs (mid + 1, hi)
                                else bs (lo, mid)
                              end
                        in bs (0, n) end

                      val () =
                        let
                          fun chkSeg i =
                            if i >= nSeg then ()
                            else
                              let
                                val (_, s, isHoriz, sx0, sx1, sy0, sy1) = Vector.sub (segInfos, i)
                                val su = #u s
                              in
                                if not useNodeSweep then
                                  let
                                    fun chkNode u =
                                      if u >= n then ()
                                      else (resolveSegNode (su, isHoriz, sx0, sx1, sy0, sy1, u); chkNode (u + 1))
                                  in chkNode 0 end
                                else
                                  let
                                    val startIdx = lowerBoundNodeX (sx0 + 1.0e~4 - maxNodeBoxW)
                                    val xStop = sx1 - 1.0e~4
                                    fun chkNodeIdx idx =
                                      if idx >= n then ()
                                      else
                                        let
                                          val u = Vector.sub (nodeXOrd, idx)
                                          val (uL, _, _, _) = Vector.sub (nodeBoxes, u)
                                        in
                                          if uL >= xStop then ()
                                          else (resolveSegNode (su, isHoriz, sx0, sx1, sy0, sy1, u); chkNodeIdx (idx + 1))
                                        end
                                  in chkNodeIdx startIdx end;
                                chkSeg (i + 1)
                              end
                        in chkSeg 0 end

                      (* 3. Check collinear/near-parallel segments and unintended H-vs-V crossings *)
                      val () =
                        let
                          val segMargin = 0.45 * nsep
                          fun resolveSegPair (infoI : int * oseg * bool * real * real * real * real,
                                              infoJ : int * oseg * bool * real * real * real * real) : unit =
                            let
                              val (_, si, iH, iX0, iX1, iY0, iY1) = infoI
                              val (_, sj, jH, jX0, jX1, jY0, jY1) = infoJ
                              val shared =
                                #u si = #u sj orelse #u si = #v sj
                                orelse #v si = #u sj orelse #v si = #v sj
                            in
                              if not shared then
                                if iH = jH then
                                  let
                                    val ovPar =
                                      if iH then Real.min (iX1, jX1) - Real.max (iX0, jX0)
                                      else Real.min (iY1, jY1) - Real.max (iY0, jY0)
                                    val distPerp =
                                      if iH then Real.abs (iY0 - jY0)
                                      else Real.abs (iX0 - jX0)
                                  in
                                    if ovPar > 1.0e~4 andalso distPerp < segMargin then
                                      if iH then
                                        if iY0 <= jY0 then
                                          ignore (tryAddY (#u si, #u sj, 0.5 * nsep) orelse tryAddY (#u sj, #u si, 0.5 * nsep))
                                        else
                                          ignore (tryAddY (#u sj, #u si, 0.5 * nsep) orelse tryAddY (#u si, #u sj, 0.5 * nsep))
                                      else
                                        if iX0 <= jX0 then
                                          ignore (tryAddX (#u si, #u sj, 0.5 * nsep) orelse tryAddX (#u sj, #u si, 0.5 * nsep))
                                        else
                                          ignore (tryAddX (#u sj, #u si, 0.5 * nsep) orelse tryAddX (#u si, #u sj, 0.5 * nsep))
                                    else ()
                                  end
                                else
                                  (* H vs V crossing outside crossing dummy vertices *)
                                  let
                                    val (hS, vS, hx0, hx1, hy, vx, vy0, vy1) =
                                      if iH then (si, sj, iX0, iX1, iY0, jX0, jY0, jY1)
                                      else (sj, si, jX0, jX1, jY0, iX0, iY0, iY1)
                                  in
                                    if hx0 + 1.0e~4 < vx andalso vx < hx1 - 1.0e~4
                                       andalso vy0 + 1.0e~4 < hy andalso hy < vy1 - 1.0e~4
                                    then
                                      let
                                        val (hLeft, hRight) =
                                          if coordX (#u hS) <= coordX (#v hS) then (#u hS, #v hS) else (#v hS, #u hS)
                                        val (vBot, vTop) =
                                          if coordY (#u vS) <= coordY (#v vS) then (#u vS, #v vS) else (#v vS, #u vS)
                                      in
                                        ignore (
                                          (if vx - hx0 <= hx1 - vx then
                                             tryAddX (#u vS, hLeft, 0.5 * nsep)
                                           else tryAddX (hRight, #u vS, 0.5 * nsep))
                                          orelse
                                          (if hy - vy0 <= vy1 - hy then
                                             tryAddY (#u hS, vBot, 0.5 * nsep)
                                           else tryAddY (vTop, #u hS, 0.5 * nsep))
                                          orelse tryAddY (vTop, #u hS, 0.5 * nsep)
                                          orelse tryAddY (#u hS, vBot, 0.5 * nsep)
                                          orelse tryAddX (#u vS, hLeft, 0.5 * nsep)
                                          orelse tryAddX (hRight, #u vS, 0.5 * nsep))
                                      end
                                    else ()
                                  end
                              else ()
                            end
                        in
                          if nSeg <= 256 then
                            let
                              fun chkPair i =
                                if i >= nSeg then ()
                                else
                                  let
                                    val infoI = Vector.sub (segInfos, i)
                                    fun chkJ j =
                                      if j >= nSeg then ()
                                      else (resolveSegPair (infoI, Vector.sub (segInfos, j)); chkJ (j + 1))
                                  in
                                    chkJ (i + 1);
                                    chkPair (i + 1)
                                  end
                            in chkPair 0 end
                          else
                            let
                              val segXOrd = Vector.fromList (ListSort.sort (fn (a, b) =>
                                let
                                  val xa = #4 (Vector.sub (segInfos, a))
                                  val xb = #4 (Vector.sub (segInfos, b))
                                in
                                  case Real.compare (xa, xb) of
                                    EQUAL => Int.compare (a, b)
                                  | ord => ord
                                end) (List.tabulate (nSeg, fn i => i)))
                              fun chkPair idx =
                                if idx >= nSeg then ()
                                else
                                  let
                                    val infoI = Vector.sub (segInfos, Vector.sub (segXOrd, idx))
                                    val xStop = #5 infoI + segMargin
                                    fun chkJ jdx =
                                      if jdx >= nSeg then ()
                                      else
                                        let val infoJ = Vector.sub (segInfos, Vector.sub (segXOrd, jdx))
                                        in
                                          if #4 infoJ >= xStop then ()
                                          else (resolveSegPair (infoI, infoJ); chkJ (jdx + 1))
                                        end
                                  in
                                    chkJ (idx + 1);
                                    chkPair (idx + 1)
                                  end
                            in chkPair 0 end
                        end
                    in
                      if !added then solveIter (iter + 1) else ()
                    end
                end
            in
              solveIter 0
            end

          (* Convert Cartesian (x, y) to top-down 2D screen coordinates (x, maxY - y) *)
          val xs = !finalXs
          val ys = !finalYs
          val tx = !finalTx
          val ty = !finalTy
          val maxYVal = Vector.foldl Real.max 0.0 ys
          fun ptOfOV ov = G.pt (Vector.sub (xs, tx ov), maxYVal - Vector.sub (ys, ty ov))

          val nodeGeoms = List.tabulate (n, fn u =>
            let
              val pSW = ptOfOV (Array.sub (nodeSW, u))
              val pNE = ptOfOV (Array.sub (nodeNE, u))
              val box = {
                minX = Real.min (#x pSW, #x pNE),
                minY = Real.min (#y pSW, #y pNE),
                maxX = Real.max (#x pSW, #x pNE),
                maxY = Real.max (#y pSW, #y pNE)
              }
            in
              {
                node = Vector.sub (toOrig, u),
                box = box,
                center = G.boxCenter box,
                shape = Vector.sub (#localShapes comp, u)
              }
            end)

          val portGeoms =
            let
              val acc = ref ([] : GraphGeom.port_geom list)
              fun addSide (u, side, ds) =
                listAppi (fn (idx, d) =>
                  let val ov = Array.sub (dartAttachVert, d)
                  in
                    acc := {
                      node = Vector.sub (toOrig, u),
                      port = "p" ^ Int.toString d ^ "_" ^ Int.toString idx,
                      side = side,
                      pos = ptOfOV ov
                    } :: !acc
                  end) ds
              fun loop u =
                if u >= n then ()
                else
                  let val sArr = Array.sub (sideDarts, u)
                  in
                    addSide (u, GraphPort.PortEast, Array.sub (sArr, 0));
                    addSide (u, GraphPort.PortNorth, Array.sub (sArr, 1));
                    addSide (u, GraphPort.PortWest, Array.sub (sArr, 2));
                    addSide (u, GraphPort.PortSouth, Array.sub (sArr, 3));
                    loop (u + 1)
                  end
              val () = loop 0
            in
              List.rev (!acc)
            end

          (* Reconstruct original edges across crossing dummy chains *)
          val edgeSegChains = #edgeSegments pRes
          val edgeGeoms = List.tabulate (mComp, fn oe =>
            let
              val origInfo = Vector.sub (origEdgeVec, oe)
              val segIds = Vector.sub (edgeSegChains, oe)
              fun collectPts ([], _, acc) = List.rev acc
                | collectPts (se :: rest, curLocalNode, acc) =
                    let
                      val d0 = 2 * se
                      val uP = GraphEmbed.origin (emb, d0)
                      val vP = GraphEmbed.target (emb, d0)
                      val ovs = Array.sub (planarEdgeOrthoVerts, se)
                      val (orderedOvs, nextNode) =
                        if uP = curLocalNode then (ovs, vP)
                        else (List.rev ovs, uP)
                      val pts = List.map ptOfOV orderedOvs
                      val merged =
                        case acc of
                          [] => List.rev pts
                        | last :: _ =>
                            (case pts of
                               p :: ps => if ptsClose (last, p, 1.0e~6) then List.revAppend (ps, acc)
                                          else List.revAppend (pts, acc)
                             | [] => acc)
                    in
                      collectPts (rest, nextNode, merged)
                    end
              val rawPts = collectPts (segIds, #localSrc origInfo, [])
              val pts = simplifyCollinearPoints rawPts
            in
              {
                edge = #origEdge origInfo,
                segments = segsFromPoints pts,
                bendPoints = bendsFromPoints pts,
                junctionPoints = [],
                srcPort = NONE,
                dstPort = NONE
              }
            end)

          val nodeVec = Vector.fromList nodeGeoms
          val loopEdges = listMapi (fn (idx, lp) =>
            routeSelfLoop (#origEdge lp, #box (Vector.sub (nodeVec, #localU lp)), idx, step))
            (#selfLoops comp)
          val allEdges = edgeGeoms @ loopEdges

          val cDummyIds = List.map (fn (cn : GraphPlanar.crossing_node) => #node cn) crossList
          val cPts = List.map (fn (cn : GraphPlanar.crossing_node) =>
            ptOfOV (Array.sub (crossOrthoVert, #node cn))) crossList
          val bTotal = List.foldl (fn (eg, a) => a + countEdgeBends eg) 0 allEdges
        in
          {
            nodes = nodeGeoms,
            ports = portGeoms,
            edges = allEdges,
            crossingDummyNodes = cDummyIds,
            crossingPoints = cPts,
            crossingCount = crossCount,
            bendCount = bTotal,
            usedPlanar = usedPlanar
          }
        end
    end

  (* ---- Planar Triangulation & Canonical Ordering (for Schnyder & FPP) ---- *)

  (* Extract simple undirected planar embedding and triangulate every face > 3 into a
     maximal planar graph on n >= 3 vertices with outer face (v0, v1, v2). *)
  type triangulated = {
    n : int,
    emb : GraphEmbed.t,
    adj : int list vector,
    outerTri : int * int * int,
    canonOrder : int vector, (* 0 .. n-1 *)
    leftNbr : int vector,    (* w_1 in canonOrder[0..k-1] when inserting canonOrder[k] *)
    rightNbr : int vector,   (* w_p in canonOrder[0..k-1] *)
    coveredNbrs : int list vector (* w_2 .. w_{p-1} *)
  }

  fun buildTriangulated (opts : options, comp : comp_data) : (triangulated * int * Graph.node_id list) option =
    let
      val n = #localN comp
    in
      if n < 3 then NONE
      else
        let
          (* Extract simple edges *)
          val seenPair = ref IntPairMap.empty
          val simpleEdges = ref ([] : (int * int) list)
          val () = List.app (fn {localSrc, localDst, ...} =>
            if localSrc = localDst then ()
            else
              let
                val a = Int.min (localSrc, localDst)
                val b = Int.max (localSrc, localDst)
              in
                case IntPairMap.find (!seenPair, (a, b)) of
                  SOME _ => ()
                | NONE => (seenPair := IntPairMap.insert (!seenPair, (a, b), true);
                           simpleEdges := (a, b) :: !simpleEdges)
              end) (#edges comp)
          val csr0 = GraphCsr.fromEdgesUnweighted {
            direction = GraphCsr.Undirected,
            nodeCount = n,
            edges = List.rev (!simpleEdges)
          }
          val pRes = GraphPlanar.planarizeWithLimits (toGraphLimits (#limits opts)) (GraphCsr.fullView csr0)
          (* Only triangulate original vertices if planar; if planarize added crossing dummies,
             run on maximal planar subgraph of original n vertices for pure straight-line grid *)
          val cCount = List.length (#crossings pRes)
          val cDummies = List.map (fn (cn : GraphPlanar.crossing_node) => #node cn) (#crossings pRes)
          val embBase =
            if cCount = 0 then #embedding pRes
            else #embedding (GraphPlanar.maximalPlanarSubgraph (GraphCsr.fullView csr0))

          (* Build mutable rotation system over n vertices and triangulate! *)
          val adjSet = ref IntPairMap.empty
          val edgeList = DynArray.new (3 * n, (0, 0))
          val dartOrder = Array.array (n, ([] : int list))

          val () =
            let
              val e0 = GraphEmbed.edgeCount embBase
              fun initE i =
                if i >= e0 then ()
                else
                  let
                    val u = GraphEmbed.origin (embBase, 2 * i)
                    val v = GraphEmbed.target (embBase, 2 * i)
                    val a = Int.min (u, v)
                    val b = Int.max (u, v)
                  in
                    adjSet := IntPairMap.insert (!adjSet, (a, b), true);
                    DynArray.push (edgeList, (u, v));
                    initE (i + 1)
                  end
              fun initD u =
                if u >= n then ()
                else (Array.update (dartOrder, u, GraphEmbed.vertexDarts (embBase, u)); initD (u + 1))
            in
              initE 0;
              initD 0
            end

          fun hasEdge (u, v) =
            let val a = Int.min (u, v) val b = Int.max (u, v)
            in Option.isSome (IntPairMap.find (!adjSet, (a, b))) end

          fun insertAfter (xs : int list, anchor : int, newD : int) : int list =
            case xs of
              [] => [newD]
            | y :: ys => if y = anchor then y :: newD :: ys else y :: insertAfter (ys, anchor, newD)

          fun addChord (u : int, du : int, v : int, dv : int) =
            let
              val eIdx = DynArray.length edgeList
              val d0 = 2 * eIdx
              val d1 = 2 * eIdx + 1
              val a = Int.min (u, v)
              val b = Int.max (u, v)
            in
              adjSet := IntPairMap.insert (!adjSet, (a, b), true);
              DynArray.push (edgeList, (u, v));
              Array.update (dartOrder, u, insertAfter (Array.sub (dartOrder, u), du, d0));
              Array.update (dartOrder, v, insertAfter (Array.sub (dartOrder, v), dv, d1))
            end

          (* Connect any isolated vertices or cut-vertex corners and triangulate all faces > 3 *)
          fun triangulateLoop (curEmb : GraphEmbed.t, guard : int) : GraphEmbed.t =
            if guard > 6 * n then curEmb
            else
              let
                val fCnt = GraphEmbed.faceCount curEmb
                fun findLargeFace f =
                  if f >= fCnt then NONE
                  else
                    let val ds = GraphEmbed.faceBoundary (curEmb, f)
                    in if List.length ds > 3 then SOME ds else findLargeFace (f + 1) end
              in
                case findLargeFace 0 of
                  NONE =>
                    (* Check if disconnected components or isolated vertices exist *)
                    let
                      val deg0 = List.tabulate (n, fn u => if null (Array.sub (dartOrder, u)) then SOME u else NONE)
                    in
                      case List.find Option.isSome deg0 of
                        SOME (SOME isoU) =>
                          let
                            val targetU =
                              let fun findNonIso u = if u >= n then 0 else if not (null (Array.sub (dartOrder, u))) then u else findNonIso (u + 1)
                              in findNonIso 0 end
                          in
                            if isoU = targetU then curEmb
                            else
                              let
                                val eIdx = DynArray.length edgeList
                                val d0 = 2 * eIdx
                                val d1 = 2 * eIdx + 1
                                val a = Int.min (isoU, targetU)
                                val b = Int.max (isoU, targetU)
                              in
                                adjSet := IntPairMap.insert (!adjSet, (a, b), true);
                                DynArray.push (edgeList, (isoU, targetU));
                                Array.update (dartOrder, isoU, [d0]);
                                (case Array.sub (dartOrder, targetU) of
                                   [] => Array.update (dartOrder, targetU, [d1])
                                 | dAnchor :: _ => Array.update (dartOrder, targetU, insertAfter (Array.sub (dartOrder, targetU), dAnchor, d1)));
                                triangulateLoop (GraphEmbed.fromRotationSystem {
                                  nodeCount = n,
                                  edgeEndpoints = DynArray.toVector edgeList,
                                  dartOrder = Array.vector dartOrder,
                                  outerFaceDart = NONE
                                }, guard + 1)
                              end
                          end
                      | _ => curEmb
                    end
                | SOME fDarts =>
                    let
                      val dv = Vector.fromList fDarts
                      val k = Vector.length dv
                      fun findDiagonal i =
                        if i >= k then NONE
                        else
                          let
                            val dPrev = Vector.sub (dv, i)
                            val dCurr = Vector.sub (dv, (i + 1) mod k)
                            val dNext = Vector.sub (dv, (i + 2) mod k)
                            val u = GraphEmbed.origin (curEmb, dPrev)
                            val w = GraphEmbed.origin (curEmb, dNext)
                          in
                            if u <> w andalso not (hasEdge (u, w)) then
                              SOME (u, dPrev, w, dNext)
                            else
                              let val _ = dCurr in findDiagonal (i + 1) end
                          end
                      fun findAnyPair (i, j) =
                        if i >= k then NONE
                        else if j >= k then findAnyPair (i + 1, i + 3)
                        else
                          let
                            val di = Vector.sub (dv, i)
                            val dj = Vector.sub (dv, j)
                            val u = GraphEmbed.origin (curEmb, di)
                            val w = GraphEmbed.origin (curEmb, dj)
                          in
                            if u <> w andalso not (hasEdge (u, w)) then
                              SOME (u, di, w, dj)
                            else findAnyPair (i, j + 1)
                          end
                    in
                      case (case findDiagonal 0 of SOME p => SOME p | NONE => findAnyPair (0, 2)) of
                        NONE => curEmb
                      | SOME (u, du, w, dw) =>
                          (addChord (u, du, w, dw);
                           triangulateLoop (GraphEmbed.fromRotationSystem {
                             nodeCount = n,
                             edgeEndpoints = DynArray.toVector edgeList,
                             dartOrder = Array.vector dartOrder,
                             outerFaceDart = NONE
                           }, guard + 1))
                    end
              end

          val initEmb = GraphEmbed.fromRotationSystem {
            nodeCount = n,
            edgeEndpoints = DynArray.toVector edgeList,
            dartOrder = Array.vector dartOrder,
            outerFaceDart = NONE
          }
          val triEmb0 = triangulateLoop (initEmb, 0)
          val outFaceId =
            let
              val fCnt = GraphEmbed.faceCount triEmb0
              fun find3 f =
                if f >= fCnt then GraphEmbed.outerFace triEmb0
                else if List.length (GraphEmbed.faceVertices (triEmb0, f)) = 3 then f
                else find3 (f + 1)
            in find3 0 end
          val triEmb = GraphEmbed.withOuterFace (triEmb0, outFaceId)
          val outVerts = GraphEmbed.faceVertices (triEmb, outFaceId)
        in
          case outVerts of
            [x0, x1, x2] =>
              let
                (* outVerts walks CW around interior: x0 -> x1 -> x2 -> x0.
                   Choose vA = x0, vC = x1, vB = x2 so around vC the CCW interior
                   fan runs from vA (first) to vB (last). *)
                val vA = x0
                val vC = x1
                val vB = x2
                (* Build CCW neighbor list for each vertex from triEmb *)
                val adjVec = Vector.tabulate (n, fn u =>
                  List.map (fn d => GraphEmbed.target (triEmb, d)) (GraphEmbed.vertexDarts (triEmb, u)))

                val peeled = Array.array (n, false)
                val onOuter = Array.array (n, false)
                val () = List.app (fn u => Array.update (onOuter, u, true)) [vA, vB, vC]

                val canonRev = ref ([] : int list)
                val leftArr = Array.array (n, 0)
                val rightArr = Array.array (n, 0)
                val covArr = Array.array (n, ([] : int list))

                fun findChordCount (u : int) : int =
                  let
                    val unp = List.filter (fn w => not (Array.sub (peeled, w))) (Vector.sub (adjVec, u))
                    val outCnt = List.foldl (fn (w, c) => if Array.sub (onOuter, w) then c + 1 else c) 0 unp
                  in
                    outCnt - 2
                  end

                fun peelStep k =
                  if k < 2 then ()
                  else
                    let
                      val cand =
                        if k = n - 1 then SOME vC
                        else
                          let
                            fun pick u =
                              if u >= n then NONE
                              else if u <> vA andalso u <> vB
                                      andalso Array.sub (onOuter, u)
                                      andalso not (Array.sub (peeled, u))
                                      andalso findChordCount u = 0
                              then SOME u
                              else pick (u + 1)
                          in pick 0 end
                    in
                      case cand of
                        NONE => ()
                      | SOME u =>
                          let
                            val nbrs = Vector.sub (adjVec, u)
                            val degU = List.length nbrs
                            val nbrArr = Vector.fromList nbrs
                            fun findStart i =
                              if i >= degU then 0
                              else
                                let
                                  val cur = Vector.sub (nbrArr, i)
                                  val prev = Vector.sub (nbrArr, (i + degU - 1) mod degU)
                                in
                                  if not (Array.sub (peeled, cur)) andalso Array.sub (peeled, prev) then i
                                  else findStart (i + 1)
                                end
                            val orderedUnpeeled =
                              if k = n - 1 then
                                let
                                  fun idxOf i =
                                    if i >= degU then 0
                                    else if Vector.sub (nbrArr, i) = vA then i
                                    else idxOf (i + 1)
                                  val startIdx = idxOf 0
                                  fun collectVC (offset, acc) =
                                    if offset >= degU then List.rev acc
                                    else
                                      let val w = Vector.sub (nbrArr, (startIdx + offset) mod degU)
                                      in
                                        if w = vB then List.rev (w :: acc)
                                        else collectVC (offset + 1, w :: acc)
                                      end
                                in
                                  collectVC (0, [])
                                end
                              else
                                let
                                  val startIdx = findStart 0
                                  fun collect (offset, acc) =
                                    if offset >= degU then List.rev acc
                                    else
                                      let val w = Vector.sub (nbrArr, (startIdx + offset) mod degU)
                                      in
                                        if not (Array.sub (peeled, w)) then collect (offset + 1, w :: acc)
                                        else if null acc then collect (offset + 1, acc)
                                        else List.rev acc
                                      end
                                in
                                  collect (0, [])
                                end
                          in
                            (case orderedUnpeeled of
                               w1 :: mid =>
                                 (case List.rev mid of
                                    wp :: innerRev =>
                                      (Array.update (leftArr, k, w1);
                                       Array.update (rightArr, k, wp);
                                       Array.update (covArr, k, List.rev innerRev))
                                  | [] => ())
                             | [] => ());
                            Array.update (peeled, u, true);
                            Array.update (onOuter, u, false);
                            List.app (fn w => Array.update (onOuter, w, true)) orderedUnpeeled;
                            canonRev := u :: !canonRev;
                            peelStep (k - 1)
                          end
                    end
                val () = peelStep (n - 1)
                val canonVec = Vector.fromList (vA :: vB :: !canonRev)
              in
                if Vector.length canonVec <> n then NONE
                else
                  SOME ({
                    n = n,
                    emb = triEmb,
                    adj = adjVec,
                    outerTri = (vA, vB, vC),
                    canonOrder = canonVec,
                    leftNbr = Array.vector leftArr,
                    rightNbr = Array.vector rightArr,
                    coveredNbrs = Array.vector covArr
                  }, cCount, cDummies)
              end
          | _ => NONE
        end
    end

  (* Shared helper to lay out a component with given local node centers and straight/parallel edges. *)
  fun finishStraightComp (opts : options, comp : comp_data, centers0 : G.point vector,
                          cCount : int, cDummies : Graph.node_id list, usedPlanar : bool) : comp_result =
    let
      val n = #localN comp
      val step = #gridStepPt opts
      val toOrig = #localToOrigNode comp

      (* Uniformly scale centers if any node-node overlap or straight edge-node collision occurs *)
      fun scaleCenters (s : real) : G.point vector =
        Vector.map (fn p => G.pt (s * #x p, s * #y p)) centers0

      fun hasAnyCollision (cs : G.point vector) : bool =
        let
          val boxes = Vector.tabulate (n, fn u =>
            boxFromCenter (Vector.sub (cs, u), Vector.sub (#localSizes comp, u)))
          val maxBoxW = Vector.foldl (fn (b : G.box, a) => Real.max (a, #maxX b - #minX b)) 0.0 boxes
          val xOrd = Vector.fromList (ListSort.sort (fn (a, b) =>
            case Real.compare (#minX (Vector.sub (boxes, a)), #minX (Vector.sub (boxes, b))) of
              EQUAL => Int.compare (a, b)
            | ord => ord) (List.tabulate (n, fn i => i)))
          fun chkBoxOverlap idx =
            if idx >= n then false
            else
              let
                val u = Vector.sub (xOrd, idx)
                val bu = Vector.sub (boxes, u)
                val xStop = #maxX bu - 1.0e~6
                fun chkV jdx =
                  if jdx >= n then false
                  else
                    let
                      val v = Vector.sub (xOrd, jdx)
                      val bv = Vector.sub (boxes, v)
                    in
                      if #minX bv >= xStop then false
                      else
                        (case G.intersectBox (bu, bv) of
                           SOME ov => (#maxX ov - #minX ov > 1.0e~6 andalso #maxY ov - #minY ov > 1.0e~6)
                                      orelse chkV (jdx + 1)
                         | NONE => chkV (jdx + 1))
                    end
              in
                chkV (idx + 1) orelse chkBoxOverlap (idx + 1)
              end
          fun lowerBoundX (target : real) : int =
            let
              fun bs (lo, hi) =
                if lo >= hi then lo
                else
                  let
                    val mid = lo + (hi - lo) div 2
                    val w = Vector.sub (xOrd, mid)
                  in
                    if #minX (Vector.sub (boxes, w)) < target then bs (mid + 1, hi)
                    else bs (lo, mid)
                  end
            in bs (0, n) end
          fun chkEdgeHits [] = false
            | chkEdgeHits ({localSrc, localDst, ...} :: rest) =
                let
                  val p0 = Vector.sub (cs, localSrc)
                  val p1 = Vector.sub (cs, localDst)
                  val ex0 = Real.min (#x p0, #x p1)
                  val ex1 = Real.max (#x p0, #x p1)
                  val startIdx = lowerBoundX (ex0 - maxBoxW)
                  fun chkN idx =
                    if idx >= n then false
                    else
                      let
                        val w = Vector.sub (xOrd, idx)
                        val bw = Vector.sub (boxes, w)
                      in
                        if #minX bw > ex1 then false
                        else if w = localSrc orelse w = localDst then chkN (idx + 1)
                        else segIntersectsBox (bw, p0, p1) orelse chkN (idx + 1)
                      end
                in
                  chkN startIdx orelse chkEdgeHits rest
                end
        in
          chkBoxOverlap 0 orelse chkEdgeHits (#edges comp)
        end

      val centers =
        let
          fun findScale (s, iter) =
            if iter >= 5 then scaleCenters s
            else
              let val cs = scaleCenters s
              in if hasAnyCollision cs then findScale (s * 1.45, iter + 1) else cs end
        in
          if n <= 1 then centers0 else findScale (1.0, 0)
        end

      val nodeVec = Vector.tabulate (n, fn u =>
        let
          val c = Vector.sub (centers, u)
          val sz = Vector.sub (#localSizes comp, u)
          val shp = Vector.sub (#localShapes comp, u)
        in
          {node = Vector.sub (toOrig, u), box = boxFromCenter (c, sz), center = c, shape = shp}
        end)

      (* Separate parallel edges so multi-edges don't overlap identically *)
      val pairCounts = ref IntPairMap.empty
      val pairSeen = ref IntPairMap.empty
      val () = List.app (fn {localSrc, localDst, ...} =>
        let val a = Int.min (localSrc, localDst) val b = Int.max (localSrc, localDst)
            val prev = getOpt (IntPairMap.find (!pairCounts, (a, b)), 0)
        in pairCounts := IntPairMap.insert (!pairCounts, (a, b), prev + 1) end) (#edges comp)

      val edges = List.map (fn {localSrc, localDst, origEdge} =>
        let
          val a = Int.min (localSrc, localDst)
          val b = Int.max (localSrc, localDst)
          val tot = getOpt (IntPairMap.find (!pairCounts, (a, b)), 1)
          val idx = getOpt (IntPairMap.find (!pairSeen, (a, b)), 0)
          val () = pairSeen := IntPairMap.insert (!pairSeen, (a, b), idx + 1)
          val ngU = Vector.sub (nodeVec, localSrc)
          val ngV = Vector.sub (nodeVec, localDst)
          val pts =
            if tot <= 1 then
              clipPolylineToNodes (#box ngU, #center ngU, #shape ngU,
                                   #box ngV, #center ngV, #shape ngV,
                                   [#center ngU, #center ngV], false)
            else
              let
                val dir = G.subPt (#center ngV, #center ngU)
                val uDir = G.normalize dir
                val perp = G.vec (~(#dy uDir), #dx uDir)
                val off = (Real.fromInt idx - 0.5 * Real.fromInt (tot - 1)) * 10.0
                val mid = G.addVec (G.lerpPt 0.5 (#center ngU, #center ngV), G.scaleVec (off, perp))
              in
                clipPolylineToNodes (#box ngU, #center ngU, #shape ngU,
                                     #box ngV, #center ngV, #shape ngV,
                                     [#center ngU, mid, #center ngV], false)
              end
        in
          {
            edge = origEdge,
            segments = segsFromPoints pts,
            bendPoints = bendsFromPoints pts,
            junctionPoints = [],
            srcPort = NONE,
            dstPort = NONE
          }
        end) (#edges comp)

      val loopEdges = listMapi (fn (idx, lp) =>
        routeSelfLoop (#origEdge lp, #box (Vector.sub (nodeVec, #localU lp)), idx, step))
        (#selfLoops comp)
      val allEdges = edges @ loopEdges
    in
      {
        nodes = Vector.foldr op:: [] nodeVec,
        ports = [],
        edges = allEdges,
        crossingDummyNodes = cDummies,
        crossingPoints = [],
        crossingCount = cCount,
        bendCount = List.foldl (fn (eg, a) => a + countEdgeBends eg) 0 allEdges,
        usedPlanar = usedPlanar
      }
    end

  (* ---- 1. Schnyder Wood Straight-Line Grid Drawing ---- *)

  fun layoutSchnyderComp (opts : options, comp : comp_data) : comp_result =
    let
      val n = #localN comp
      val step = Real.max (#gridStepPt opts,
        maxDimVec (#defaultNodeSize opts, #localSizes comp) + #nodesepPt opts)
    in
      if n <= 2 then
        let
          val cs = Vector.tabulate (n, fn i => G.pt (Real.fromInt i * step, 0.0))
        in
          finishStraightComp (opts, comp, cs, 0, [], true)
        end
      else
        case buildTriangulated (opts, comp) of
          NONE =>
            let val cs = Vector.tabulate (n, fn i => G.pt (Real.fromInt i * step, 0.0))
            in finishStraightComp (opts, comp, cs, 0, [], false) end
        | SOME (tri, cCount, cDummies) =>
            let
              val (vA, vB, vC) = #outerTri tri
              val canon = #canonOrder tri
              (* Build 3 trees T1 (root vA), T2 (root vB), T3 (root vC) *)
              val par1 = Array.array (n, ~1)
              val par2 = Array.array (n, ~1)
              val par3 = Array.array (n, ~1)
              val ch1 = Array.array (n, ([] : int list))
              val ch2 = Array.array (n, ([] : int list))
              val ch3 = Array.array (n, ([] : int list))

              val () =
                let
                  fun fill k =
                    if k >= n then ()
                    else
                      let
                        val v = Vector.sub (canon, k)
                        val w1 = Vector.sub (#leftNbr tri, k)
                        val wp = Vector.sub (#rightNbr tri, k)
                        val cov = Vector.sub (#coveredNbrs tri, k)
                      in
                        Array.update (par1, v, w1);
                        Array.update (ch1, w1, v :: Array.sub (ch1, w1));
                        Array.update (par2, v, wp);
                        Array.update (ch2, wp, v :: Array.sub (ch2, wp));
                        List.app (fn w =>
                          (Array.update (par3, w, v);
                           Array.update (ch3, v, w :: Array.sub (ch3, v)))) cov;
                        fill (k + 1)
                      end
                in fill 2 end

              (* Also attach outer triangle boundary edges for region counting:
                 par2[vA]=vB, par3[vA]=vC; par1[vB]=vA, par3[vB]=vC; par1[vC]=vA, par2[vC]=vB?
                 No: vA is root of T1, vB root of T2, vC root of T3;
                 for path prefix sums P_1, P_2, P_3, keep roots at vA, vB, vC!
                 Compute subtree sizes sub_i[u] and depth_i[u] (= |P_i(u)|) *)
              fun computeTreeStats (root : int, ch : int list array) : int array * int array =
                let
                  val sub = Array.array (n, 1)
                  val dep = Array.array (n, 1)
                  (* Iterative postorder *)
                  val stk = DynArray.new (n, (root, 0))
                  val order = DynArray.new (n, root)
                  val () = DynArray.push (stk, (root, 0))
                  val () = Array.update (dep, root, 1)
                  val () =
                    let
                      fun dfs () =
                        if DynArray.length stk = 0 then ()
                        else
                          let val (u, st) = DynArray.sub (stk, DynArray.length stk - 1)
                          in
                            DynArray.pop stk;
                            if st = 0 then
                              (DynArray.push (stk, (u, 1));
                               List.app (fn w =>
                                 (Array.update (dep, w, Array.sub (dep, u) + 1);
                                  DynArray.push (stk, (w, 0)))) (Array.sub (ch, u)))
                            else DynArray.push (order, u);
                            dfs ()
                          end
                    in dfs () end
                  val () =
                    let
                      fun calc i =
                        if i >= DynArray.length order then ()
                        else
                          let
                            val u = DynArray.sub (order, i)
                            val s = List.foldl (fn (w, a) => a + Array.sub (sub, w)) 1 (Array.sub (ch, u))
                          in
                            Array.update (sub, u, s);
                            calc (i + 1)
                          end
                    in calc 0 end
                in
                  (sub, dep)
                end

              (* Note: vB and vC also have parents in T1 via step k=n-1 (vC->vA) and base (vB? Wait:
                 in T1 rooted at vA, vB can be attached to vA only if we treat vA,vB,vC separately).
                 Actually, attach vB->vA and vC->vA? No, vB and vC are excluded from T1 internal nodes
                 Wait: vC IS at k = n - 1, so par1[vC] = w1 = vA and par2[vC] = wp = vB!
                 What about vA and vB? At vA (k=0) and vB (k=1):
                 Only vC has par1[vC] = vA, par2[vC] = vB, par3[vC] = ~1!
                 For path sums of vA, vB: let's set pathSum directly via root tree stats! *)
              val (sub1, dep1) = computeTreeStats (vA, ch1)
              val (sub2, dep2) = computeTreeStats (vB, ch2)
              val (sub3, dep3) = computeTreeStats (vC, ch3)

              (* Compute path prefix sums: pref[i][j][x] = sum_{u in P_j(x)} sub_i[u] *)
              fun computePathSums (rootJ : int, chJ : int list array, subI : int array) : int array =
                let
                  val psum = Array.array (n, 0)
                  val q = DynArray.new (n, rootJ)
                  val () = DynArray.push (q, rootJ)
                  val () = Array.update (psum, rootJ, Array.sub (subI, rootJ))
                  fun bfs h =
                    if h >= DynArray.length q then ()
                    else
                      let
                        val u = DynArray.sub (q, h)
                        val pu = Array.sub (psum, u)
                      in
                        List.app (fn w =>
                          (Array.update (psum, w, pu + Array.sub (subI, w));
                           DynArray.push (q, w))) (Array.sub (chJ, u));
                        bfs (h + 1)
                      end
                  val () = bfs 0
                in psum end

              val p12 = computePathSums (vB, ch2, sub1)
              val p13 = computePathSums (vC, ch3, sub1)
              val p21 = computePathSums (vA, ch1, sub2)
              val p23 = computePathSums (vC, ch3, sub2)

              (* Coordinates (v1(x), v2(x)) on [0, n-2] x [0, n-2] grid *)
              val maxGrid = Real.fromInt (Int.max (1, n - 2))
              val scale = step
              val centers = Vector.tabulate (n, fn x =>
                let
                  val (v1, v2) =
                    if x = vA then (n - 2, 1)
                    else if x = vB then (0, n - 2)
                    else if x = vC then (1, 0)
                    else
                      let
                        val r1 = Array.sub (p12, x) + Array.sub (p13, x) - Array.sub (sub1, x)
                        val r2 = Array.sub (p23, x) + Array.sub (p21, x) - Array.sub (sub2, x)
                      in
                        (r1 - Array.sub (dep3, x), r2 - Array.sub (dep1, x))
                      end
                in
                  G.pt (Real.fromInt v1 * scale, Real.fromInt ((n - 2) - v2) * scale)
                end)
            in
              finishStraightComp (opts, comp, centers, cCount, cDummies, cCount = 0)
            end
    end

  (* ---- 2. Fraysseix-Pach-Pollack (FPP) Canonical Ordering Grid Drawing ---- *)

  fun layoutFppComp (opts : options, comp : comp_data) : comp_result =
    let
      val n = #localN comp
      val step = Real.max (#gridStepPt opts,
        maxDimVec (#defaultNodeSize opts, #localSizes comp) + #nodesepPt opts)
    in
      if n <= 2 then
        let val cs = Vector.tabulate (n, fn i => G.pt (Real.fromInt i * step, 0.0))
        in finishStraightComp (opts, comp, cs, 0, [], true) end
      else
        case buildTriangulated (opts, comp) of
          NONE =>
            let val cs = Vector.tabulate (n, fn i => G.pt (Real.fromInt i * step, 0.0))
            in finishStraightComp (opts, comp, cs, 0, [], false) end
        | SOME (tri, cCount, cDummies) =>
            let
              val canon = #canonOrder tri
              val v1 = Vector.sub (canon, 0)
              val v2 = Vector.sub (canon, 1)
              val xArr = Array.array (n, 0)
              val yArr = Array.array (n, 0)
              (* L[u] = set of vertices shifted along with u *)
              val lSet = Array.array (n, ([] : int list))
              (* Doubly-linked / list representation of outer boundary from v1 to v2 *)
              val () =
                (Array.update (xArr, v1, 0); Array.update (yArr, v1, 0); Array.update (lSet, v1, [v1]);
                 Array.update (xArr, v2, 2); Array.update (yArr, v2, 0); Array.update (lSet, v2, [v2]))

              fun shiftList (vs : int list, dx : int) =
                List.app (fn w =>
                  List.app (fn z => Array.update (xArr, z, Array.sub (xArr, z) + dx)) (Array.sub (lSet, w))) vs

              val contour = ref [v1, v2]

              fun stepK k =
                if k >= n then ()
                else
                  let
                    val vk = Vector.sub (canon, k)
                    val wp = Vector.sub (#leftNbr tri, k)
                    val wq = Vector.sub (#rightNbr tri, k)
                    (* Find wp and wq positions in !contour *)
                    fun splitContour (xs : int list) =
                      let
                        fun takeUntil (_, [], acc) = (List.rev acc, [])
                          | takeUntil (t, z :: zs, acc) =
                              if z = t then (List.rev acc, z :: zs)
                              else takeUntil (t, zs, z :: acc)
                        val (beforeP, fromP) = takeUntil (wp, xs, [])
                        val (mid, fromQ) = takeUntil (wq, fromP, [])
                      in
                        case fromQ of
                          q :: afterQ =>
                            let
                              val covered = case mid of _ :: rest => rest | [] => []
                            in
                              (beforeP, wp, covered, q, afterQ)
                            end
                        | [] =>
                            (* Fallback if wp/wq swapped relative to v1->v2 *)
                            let
                              val (beforeQ, fromQ2) = takeUntil (wq, xs, [])
                              val (mid2, fromP2) = takeUntil (wp, fromQ2, [])
                            in
                              case fromP2 of
                                p :: afterP =>
                                  (beforeQ, wq, (case mid2 of _ :: rest => rest | [] => []), p, afterP)
                              | [] => (xs, wp, [], wq, [])
                            end
                      end
                    val (beforeL, wLeft, covered, wRight, afterR) = splitContour (!contour)
                  in
                    shiftList (covered @ [wRight] @ afterR, 1);
                    shiftList ([wRight] @ afterR, 1);
                    let
                      val xL = Array.sub (xArr, wLeft)
                      val yL = Array.sub (yArr, wLeft)
                      val xR = Array.sub (xArr, wRight)
                      val yR = Array.sub (yArr, wRight)
                      val xNew = (xL + xR + yR - yL) div 2
                      val yNew = (xR - xL + yL + yR) div 2
                    in
                      Array.update (xArr, vk, xNew);
                      Array.update (yArr, vk, yNew);
                      Array.update (lSet, vk, vk :: List.concat (List.map (fn z => Array.sub (lSet, z)) covered));
                      contour := beforeL @ [wLeft, vk, wRight] @ afterR
                    end;
                    stepK (k + 1)
                  end
              val () = stepK 2
              val maxY = Array.foldl Int.max 0 yArr
              val centers = Vector.tabulate (n, fn u =>
                G.pt (0.75 * step * Real.fromInt (Array.sub (xArr, u)),
                      step * Real.fromInt (maxY - Array.sub (yArr, u))))
            in
              finishStraightComp (opts, comp, centers, cCount, cDummies, cCount = 0)
            end
    end

  (* ---- 3. Tutte Barycentric Convex Drawing via lib/sparse ---- *)

  fun layoutTutteComp (opts : options, comp : comp_data) : comp_result =
    let
      val n = #localN comp
      val step = Real.max (#gridStepPt opts,
        maxDimVec (#defaultNodeSize opts, #localSizes comp) + #nodesepPt opts)
    in
      if n <= 2 then
        let val cs = Vector.tabulate (n, fn i => G.pt (Real.fromInt i * step, 0.0))
        in finishStraightComp (opts, comp, cs, 0, [], true) end
      else
        let
          val csr = GraphCsr.fromEdgesUnweighted {
            direction = GraphCsr.Undirected,
            nodeCount = n,
            edges = List.map (fn e => (#localSrc e, #localDst e)) (#edges comp)
          }
          val pRes = GraphPlanar.planarizeWithLimits (toGraphLimits (#limits opts)) (GraphCsr.fullView csr)
          val cCount = List.length (#crossings pRes)
          val cDummies = List.map (fn (cn : GraphPlanar.crossing_node) => #node cn) (#crossings pRes)
          val emb = #embedding pRes
          val nP = GraphEmbed.nodeCount emb

          (* Pick largest simple face (most distinct vertices) as convex outer polygon *)
          val fCnt = GraphEmbed.faceCount emb
          fun uniquePrefix (xs : int list) : int list =
            let
              fun go ([], _, acc) = List.rev acc
                | go (x :: rest, seen, acc) =
                    if IntSet.member (seen, x) then go (rest, seen, acc)
                    else go (rest, IntSet.add (seen, x), x :: acc)
            in
              go (xs, IntSet.empty, [])
            end
          val outerVerts =
            let
              fun pick (f, best) =
                if f >= fCnt then best
                else
                  let
                    val vs = uniquePrefix (GraphEmbed.faceVertices (emb, f))
                    val realVs = List.filter (fn u => u < n) vs
                  in
                    if List.length realVs > List.length best then pick (f + 1, realVs) else pick (f + 1, best)
                  end
              val best = pick (0, [])
            in
              if List.length best >= 3 then best
              else List.tabulate (Int.min (n, 3), fn i => i)
            end

          val kBnd = List.length outerVerts
          val radius = Real.max (step * 1.5, Real.fromInt kBnd * step / (2.0 * Math.pi) + step)
          val fixedX = Array.array (nP, 0.0)
          val fixedY = Array.array (nP, 0.0)
          val isFixed = Array.array (nP, false)
          val () = listAppi (fn (i, u) =>
            let
              val ang = 2.0 * Math.pi * Real.fromInt i / Real.fromInt (Int.max (1, kBnd))
            in
              Array.update (isFixed, u, true);
              Array.update (fixedX, u, radius * Math.cos ang);
              Array.update (fixedY, u, radius * Math.sin ang)
            end) outerVerts

          (* Map free vertices to 0 .. nFree - 1 *)
          val freeMap = Array.array (nP, ~1)
          val freeVerts = DynArray.new (nP, 0)
          val () =
            let
              fun collect u =
                if u >= nP then ()
                else
                  (if not (Array.sub (isFixed, u)) then
                     (Array.update (freeMap, u, DynArray.length freeVerts);
                      DynArray.push (freeVerts, u))
                   else ();
                   collect (u + 1))
            in collect 0 end
          val nFree = DynArray.length freeVerts

          val posX = Array.tabulate (nP, fn u => Array.sub (fixedX, u))
          val posY = Array.tabulate (nP, fn u => Array.sub (fixedY, u))

          val () =
            if nFree > 0 then
              let
                val pGraph = #planarGraph pRes
                val triplets = ref ([] : (int * int * real) list)
                val rhsX = Array.array (nFree, 0.0)
                val rhsY = Array.array (nFree, 0.0)
                fun buildRow i =
                  if i >= nFree then ()
                  else
                    let
                      val u = DynArray.sub (freeVerts, i)
                      val nbrs = GraphEmbed.vertexDarts (emb, u)
                      val deg = List.length nbrs
                    in
                      if deg = 0 then
                        triplets := (i, i, 1.0) :: !triplets
                      else
                        let
                          val dReal = Real.fromInt deg
                          val () = triplets := (i, i, dReal) :: !triplets
                          val sumBx = ref 0.0
                          val sumBy = ref 0.0
                          val () = List.app (fn d =>
                            let val v = GraphEmbed.target (emb, d)
                            in
                              if Array.sub (isFixed, v) then
                                (sumBx := !sumBx + Array.sub (fixedX, v);
                                 sumBy := !sumBy + Array.sub (fixedY, v))
                              else
                                let val j = Array.sub (freeMap, v)
                                in triplets := (i, j, ~1.0) :: !triplets end
                            end) nbrs
                          val _ = pGraph
                        in
                          Array.update (rhsX, i, !sumBx);
                          Array.update (rhsY, i, !sumBy)
                        end;
                      buildRow (i + 1)
                    end
                val () = buildRow 0
                val mat = SparseMat.fromTriplets TensorDtype.f64 {
                  rows = nFree,
                  cols = nFree,
                  entries = !triplets
                }
                val dOpts = SparseKrylov.defaultOptions
                val maxCgIter = Int.min (Int.max (200, 4 * nFree), Int.max (200, #maxIterations (#limits opts)))
                val cgOpts : SparseKrylov.options = {
                  rtol = 1.0e~10, atol = 0.0, maxIter = maxCgIter,
                  restart = #restart dOpts, outerK = #outerK dOpts,
                  s = #s dOpts, ell = #ell dOpts, damp = #damp dOpts,
                  btol = #btol dOpts, conlim = #conlim dOpts,
                  precondSide = #precondSide dOpts, callback = NONE
                }
                val opMat = LinearOp.fromSparse mat
                val precond = SparsePrecond.build SparsePrecond.PrecondJacobi mat
                val solX = Tensor.toVector (#solution (SparseKrylov.cg cgOpts {
                  a = opMat, b = Tensor.fromVector TensorDtype.f64 ([nFree], Array.vector rhsX),
                  x0 = NONE, precond = SOME precond
                }))
                val solY = Tensor.toVector (#solution (SparseKrylov.cg cgOpts {
                  a = opMat, b = Tensor.fromVector TensorDtype.f64 ([nFree], Array.vector rhsY),
                  x0 = NONE, precond = SOME precond
                }))
                fun writeSol i =
                  if i >= nFree then ()
                  else
                    let
                      val u = DynArray.sub (freeVerts, i)
                      val vx = Vector.sub (solX, i)
                      val vy = Vector.sub (solY, i)
                    in
                      Array.update (posX, u, if Real.isFinite vx then vx else 0.0);
                      Array.update (posY, u, if Real.isFinite vy then vy else 0.0);
                      writeSol (i + 1)
                    end
              in
                writeSol 0
              end
            else ()

          val centers = Vector.tabulate (n, fn u => G.pt (Array.sub (posX, u), Array.sub (posY, u)))
        in
          finishStraightComp (opts, comp, centers, cCount, cDummies, cCount = 0)
        end
    end

  (* ---- 4. Upward Planar Drawing for Planar st-DAGs ---- *)

  fun layoutUpwardPlanarComp (opts : options, comp : comp_data,
                              origEdgesDir : {srcD : int, dstD : int} list) : comp_result =
    let
      val n = #localN comp
      val step = #gridStepPt opts
      val nsep = Real.max (8.0, #nodesepPt opts)
      val rsep = Real.max (12.0, #ranksepPt opts)
    in
      if n = 0 then
        {nodes = [], ports = [], edges = [], crossingDummyNodes = [],
         crossingPoints = [], crossingCount = 0, bendCount = 0, usedPlanar = true}
      else
        let
          (* Check DAG and build topological layers (rank[u] = longest path from sources) *)
          val dirCsr = GraphCsr.fromEdges {
            direction = GraphCsr.Directed,
            nodeCount = n,
            edges = List.map (fn {srcD, dstD} => {src = srcD, dst = dstD, weight = 1.0, directed = true}) origEdgesDir
          }
          val topoOrd =
            case GraphTraverse.topoSort (GraphCsr.fullView dirCsr) of
              GraphTraverse.TopoOrder ord => ord
            | GraphTraverse.TopoCycle _ =>
                GraphError.fail (GraphError.NotDag, "UpwardPlanar requires an acyclic directed graph")

          val rankArr = Array.array (n, 0)
          val outAdjDir = Array.array (n, ([] : int list))
          val () = List.app (fn {srcD, dstD} =>
            Array.update (outAdjDir, srcD, dstD :: Array.sub (outAdjDir, srcD))) origEdgesDir
          val () = List.app (fn u =>
            let val ru = Array.sub (rankArr, u)
            in
              List.app (fn v =>
                if ru + 1 > Array.sub (rankArr, v) then Array.update (rankArr, v, ru + 1) else ())
                (Array.sub (outAdjDir, u))
            end) topoOrd
          val maxRank = Array.foldl Int.max 0 rankArr

          (* Planarize undirected skeleton to obtain planar left-to-right face ordering *)
          val undirCsr = GraphCsr.fromEdgesUnweighted {
            direction = GraphCsr.Undirected,
            nodeCount = n,
            edges = List.map (fn e => (#localSrc e, #localDst e)) (#edges comp)
          }
          val pRes = GraphPlanar.planarizeWithLimits (toGraphLimits (#limits opts)) (GraphCsr.fullView undirCsr)
          val cCount = List.length (#crossings pRes)
          val cDummies = List.map (fn (cn : GraphPlanar.crossing_node) => #node cn) (#crossings pRes)
          val emb = #embedding pRes

          (* Assign X-order per rank using planar BFS from source + dual face separation *)
          val rankBuckets = Array.array (maxRank + 1, ([] : int list))
          val xInit = Array.array (n, 0.0)
          val () =
            let
              (* Order nodes within each rank using barycenter + planar rotation order *)
              val () = List.app (fn u =>
                let val r = Array.sub (rankArr, u)
                in Array.update (rankBuckets, r, u :: Array.sub (rankBuckets, r)) end) topoOrd
              fun revBuckets r =
                if r > maxRank then ()
                else (Array.update (rankBuckets, r, List.rev (Array.sub (rankBuckets, r))); revBuckets (r + 1))
              val () = revBuckets 0

              val predAdj = Array.array (n, ([] : int list))
              val () = List.app (fn {srcD, dstD} =>
                Array.update (predAdj, dstD, srcD :: Array.sub (predAdj, dstD))) origEdgesDir

              (* Initial X based on planar embedding order (handles crossing dummies >= n iteratively) *)
              val () =
                let
                  val nEmb = GraphEmbed.nodeCount emb
                  val seen = Array.array (nEmb, false)
                  val bfsOrd = DynArray.new (n, 0)
                  val stk = DynArray.new (nEmb, 0)
                  fun visitFrom start =
                    if start < 0 orelse start >= nEmb orelse Array.sub (seen, start) then ()
                    else
                      let
                        val () = DynArray.push (stk, start)
                        fun dfs () =
                          if DynArray.length stk = 0 then ()
                          else
                            let val u = DynArray.sub (stk, DynArray.length stk - 1)
                            in
                              DynArray.pop stk;
                              if not (Array.sub (seen, u)) then
                                (Array.update (seen, u, true);
                                 if u < n then DynArray.push (bfsOrd, u) else ();
                                 List.app (fn d =>
                                   let val w = GraphEmbed.target (emb, d)
                                   in
                                     if w >= 0 andalso w < nEmb andalso not (Array.sub (seen, w)) then
                                       DynArray.push (stk, w)
                                     else ()
                                   end) (List.rev (GraphEmbed.vertexDarts (emb, u))))
                              else ();
                              dfs ()
                            end
                      in dfs () end
                  val () = List.app visitFrom topoOrd
                  val posInPlanar = Array.array (n, 0)
                  val () =
                    let
                      fun setP i =
                        if i >= DynArray.length bfsOrd then ()
                        else (Array.update (posInPlanar, DynArray.sub (bfsOrd, i), i); setP (i + 1))
                    in setP 0 end
                  fun initR r =
                    if r > maxRank then ()
                    else
                      let
                        val bs = ListSort.sort (fn (a, b) =>
                          Int.compare (Array.sub (posInPlanar, a), Array.sub (posInPlanar, b)))
                          (Array.sub (rankBuckets, r))
                      in
                        Array.update (rankBuckets, r, bs);
                        listAppi (fn (idx, u) =>
                          Array.update (xInit, u, Real.fromInt idx * (step + nsep))) bs;
                        initR (r + 1)
                      end
                in initR 0 end

              (* Barycenter sweeps + VPSC per rank *)
              fun sweep pass =
                if pass >= 6 then ()
                else
                  let
                    fun doRank r =
                      if r > maxRank then ()
                      else
                        let
                          val bs = Array.sub (rankBuckets, r)
                          val scored = List.map (fn u =>
                            let
                              val ps = Array.sub (predAdj, u)
                              val ns = Array.sub (outAdjDir, u)
                              val allNbrs = ps @ ns
                              val avg =
                                if null allNbrs then Array.sub (xInit, u)
                                else
                                  let val sum = List.foldl (fn (w, a) => a + Array.sub (xInit, w)) 0.0 allNbrs
                                  in sum / Real.fromInt (List.length allNbrs) end
                            in (u, avg) end) bs
                          val sorted = ListSort.sort (fn ((_, a), (_, b)) => Real.compare (a, b)) scored
                          val ordered = List.map #1 sorted
                          val k = List.length ordered
                        in
                          Array.update (rankBuckets, r, ordered);
                          if k > 0 then
                            let
                              val vars = Vector.fromList (List.map (fn (_, avg) => {desired = avg, weight = 1.0}) sorted)
                              val ov = Vector.fromList ordered
                              val seps = List.tabulate (Int.max (0, k - 1), fn i =>
                                let
                                  val uL = Vector.sub (ov, i)
                                  val uR = Vector.sub (ov, i + 1)
                                  val wL = #width (Vector.sub (#localSizes comp, uL))
                                  val wR = #width (Vector.sub (#localSizes comp, uR))
                                in
                                  {left = i, right = i + 1, gap = 0.5 * (wL + wR) + nsep}
                                end)
                              val xs = Geom2dMesh.vpscSolve {vars = vars, sepConstraints = seps}
                            in
                              if Vector.all Real.isFinite xs then
                                Vector.appi (fn (i, x) => Array.update (xInit, Vector.sub (ov, i), x)) xs
                              else ()
                            end
                          else ();
                          doRank (r + 1)
                        end
                  in
                    doRank 0;
                    sweep (pass + 1)
                  end
            in
              sweep 0
            end

          (* Compute rank Y coordinates: rank 0 (sources) at BOTTOM (largest screen Y),
             higher ranks going UPWARD (smaller screen Y) so every edge points strictly upward! *)
          val rankHeights = Array.tabulate (maxRank + 1, fn r =>
            List.foldl (fn (u, h) => Real.max (h, #height (Vector.sub (#localSizes comp, u))))
              (#height (#defaultNodeSize opts)) (Array.sub (rankBuckets, r)))
          val rankCenterY = Array.array (maxRank + 1, 0.0)
          val () =
            let
              fun assignY (r, curBottomY) =
                if r < 0 then ()
                else
                  let
                    val rh = Array.sub (rankHeights, r)
                    val cy = curBottomY + 0.5 * rh
                  in
                    Array.update (rankCenterY, r, cy);
                    assignY (r - 1, curBottomY + rh + rsep)
                  end
            in assignY (maxRank, 0.0) end

          (* Route edges cleanly: direct upward segment when no crossing or rank-span = 1;
             for long-span planar edges that cross another edge or node, route along the
             outer corridor on the left/right of intermediate rank nodes so crossings = 0! *)
          val rankMinX = Array.tabulate (maxRank + 1, fn r =>
            List.foldl (fn (u, a) =>
              Real.min (a, Array.sub (xInit, u) - 0.5 * #width (Vector.sub (#localSizes comp, u))))
              Real.posInf (Array.sub (rankBuckets, r)))
          val rankMaxX = Array.tabulate (maxRank + 1, fn r =>
            List.foldl (fn (u, a) =>
              Real.max (a, Array.sub (xInit, u) + 0.5 * #width (Vector.sub (#localSizes comp, u))))
              Real.negInf (Array.sub (rankBuckets, r)))

          val nodeVec = Vector.tabulate (n, fn u =>
            let
              val c = G.pt (Array.sub (xInit, u), Array.sub (rankCenterY, Array.sub (rankArr, u)))
              val sz = Vector.sub (#localSizes comp, u)
              val shp = Vector.sub (#localShapes comp, u)
            in
              {node = Vector.sub (#localToOrigNode comp, u), box = boxFromCenter (c, sz), center = c, shape = shp}
            end)

          val leftCorridorCnt = ref 0
          val rightCorridorCnt = ref 0
          val edges = List.map (fn {localSrc, localDst, origEdge} =>
            let
              val ngU = Vector.sub (nodeVec, localSrc)
              val ngV = Vector.sub (nodeVec, localDst)
              val rU = Array.sub (rankArr, localSrc)
              val rV = Array.sub (rankArr, localDst)
              val (rLo, rHi) = if rU <= rV then (rU, rV) else (rV, rU)
              val spansMulti = (rHi - rLo > 1)
              val directHits =
                if not spansMulti then false
                else
                  let
                    fun chk r =
                      if r >= rHi then false
                      else
                        List.exists (fn w =>
                          w <> localSrc andalso w <> localDst andalso
                          segIntersectsBox (#box (Vector.sub (nodeVec, w)), #center ngU, #center ngV))
                          (Array.sub (rankBuckets, r))
                        orelse chk (r + 1)
                  in chk (rLo + 1) end
              val crossesOther =
                if not spansMulti then false
                else
                  (* Also check if straight chord crosses any short edge between intermediate ranks *)
                  List.exists (fn {localSrc = s2, localDst = d2, ...} =>
                    s2 <> localSrc andalso s2 <> localDst andalso d2 <> localSrc andalso d2 <> localDst
                    andalso
                    let
                      val a = #center ngU val b = #center ngV
                      val c = #center (Vector.sub (nodeVec, s2))
                      val d = #center (Vector.sub (nodeVec, d2))
                      val o1 = Geom2dMesh.orient2d (a, b, c)
                      val o2 = Geom2dMesh.orient2d (a, b, d)
                      val o3 = Geom2dMesh.orient2d (c, d, a)
                      val o4 = Geom2dMesh.orient2d (c, d, b)
                    in
                      ((o1 > 0.0 andalso o2 < 0.0) orelse (o1 < 0.0 andalso o2 > 0.0))
                      andalso ((o3 > 0.0 andalso o4 < 0.0) orelse (o3 < 0.0 andalso o4 > 0.0))
                    end) (#edges comp)
              val rawPts =
                if not (directHits orelse crossesOther) then [#center ngU, #center ngV]
                else
                  let
                    val avgX = 0.5 * (#x (#center ngU) + #x (#center ngV))
                    val minMid = List.foldl (fn (r, a) => Real.min (a, Array.sub (rankMinX, r))) Real.posInf
                      (List.tabulate (rHi - rLo - 1, fn i => rLo + 1 + i))
                    val maxMid = List.foldl (fn (r, a) => Real.max (a, Array.sub (rankMaxX, r))) Real.negInf
                      (List.tabulate (rHi - rLo - 1, fn i => rLo + 1 + i))
                    val useLeft = Real.abs (avgX - minMid) <= Real.abs (maxMid - avgX)
                    val laneX =
                      if useLeft then
                        (leftCorridorCnt := !leftCorridorCnt + 1;
                         minMid - Real.fromInt (!leftCorridorCnt) * (0.65 * nsep))
                      else
                        (rightCorridorCnt := !rightCorridorCnt + 1;
                         maxMid + Real.fromInt (!rightCorridorCnt) * (0.65 * nsep))
                    val y1 = Array.sub (rankCenterY, rLo + 1)
                    val y2 = Array.sub (rankCenterY, rHi - 1)
                    val wps =
                      if rLo + 1 = rHi - 1 then [G.pt (laneX, y1)]
                      else if rU <= rV then [G.pt (laneX, y1), G.pt (laneX, y2)]
                      else [G.pt (laneX, y2), G.pt (laneX, y1)]
                  in
                    [#center ngU] @ wps @ [#center ngV]
                  end
              val pts = simplifyCollinearPoints
                (clipPolylineToNodes (#box ngU, #center ngU, #shape ngU,
                                      #box ngV, #center ngV, #shape ngV, rawPts, false))
            in
              {
                edge = origEdge,
                segments = segsFromPoints pts,
                bendPoints = bendsFromPoints pts,
                junctionPoints = [],
                srcPort = NONE,
                dstPort = NONE
              }
            end) (#edges comp)
          val loopEdges = listMapi (fn (idx, lp) =>
            routeSelfLoop (#origEdge lp, #box (Vector.sub (nodeVec, #localU lp)), idx, step))
            (#selfLoops comp)
          val allEdges = edges @ loopEdges
        in
          {
            nodes = Vector.foldr op:: [] nodeVec,
            ports = [],
            edges = allEdges,
            crossingDummyNodes = cDummies,
            crossingPoints = [],
            crossingCount = cCount,
            bendCount = List.foldl (fn (eg, a) => a + countEdgeBends eg) 0 allEdges,
            usedPlanar = (cCount = 0)
          }
        end
    end

  (* ---- 5. Tamassia-Tollis Visibility Representation ---- *)

  fun layoutVisibilityComp (opts : options, comp : comp_data) : comp_result =
    let
      val n = #localN comp
      val step = #gridStepPt opts
      val nsep = Real.max (10.0, #nodesepPt opts)
      val rsep = Real.max (16.0, #ranksepPt opts)
      val toOrig = #localToOrigNode comp
    in
      if n = 0 then
        {nodes = [], ports = [], edges = [], crossingDummyNodes = [],
         crossingPoints = [], crossingCount = 0, bendCount = 0, usedPlanar = true}
      else if n = 1 then
        let
          val sz = Vector.sub (#localSizes comp, 0)
          val shp = Vector.sub (#localShapes comp, 0)
          val box = {minX = 0.0, minY = 0.0, maxX = #width sz, maxY = #height sz}
          val loopEdges = listMapi (fn (idx, lp) =>
            routeSelfLoop (#origEdge lp, box, idx, step)) (#selfLoops comp)
        in
          {
            nodes = [{node = Vector.sub (toOrig, 0), box = box, center = G.boxCenter box, shape = shp}],
            ports = [], edges = loopEdges,
            crossingDummyNodes = [], crossingPoints = [], crossingCount = 0,
            bendCount = List.foldl (fn (eg, a) => a + countEdgeBends eg) 0 loopEdges,
            usedPlanar = true
          }
        end
      else
        let
          val origEdges = #edges comp
          val mComp = List.length origEdges
          val origEdgeVec = Vector.fromList origEdges
          val csr0 = GraphCsr.fromEdgesUnweighted {
            direction = GraphCsr.Undirected,
            nodeCount = n,
            edges = List.map (fn e => (#localSrc e, #localDst e)) origEdges
          }
          val pRes = GraphPlanar.planarizeWithLimits (toGraphLimits (#limits opts)) (GraphCsr.fullView csr0)
          val emb0 = #embedding pRes
          val cList = #crossings pRes
          val cCount = List.length cList
          val nP = GraphEmbed.nodeCount emb0

          (* Augment emb0 to be biconnected planar so Tarjan st-numbering works on any connected graph *)
          val edgeList = DynArray.new (GraphEmbed.edgeCount emb0 + 2 * nP, (0, 0))
          val dartOrder = Array.tabulate (nP, fn u => GraphEmbed.vertexDarts (emb0, u))
          val seenPair = ref IntPairMap.empty
          val () =
            let
              val e0 = GraphEmbed.edgeCount emb0
              fun load i =
                if i >= e0 then ()
                else
                  let
                    val u = GraphEmbed.origin (emb0, 2 * i)
                    val v = GraphEmbed.target (emb0, 2 * i)
                    val a = Int.min (u, v) val b = Int.max (u, v)
                  in
                    seenPair := IntPairMap.insert (!seenPair, (a, b), true);
                    DynArray.push (edgeList, (u, v));
                    load (i + 1)
                  end
            in load 0 end
          val nRealPlanarEdges = DynArray.length edgeList

          fun insertAfter (xs : int list, anchor : int, newD : int) : int list =
            case xs of
              [] => [newD]
            | y :: ys => if y = anchor then y :: newD :: ys else y :: insertAfter (ys, anchor, newD)

          fun biconnect (curEmb : GraphEmbed.t, guard : int) : GraphEmbed.t =
            if guard > 4 * nP then curEmb
            else
              let
                val curCsr = GraphCsr.fromEdgesUnweighted {
                  direction = GraphCsr.Undirected,
                  nodeCount = nP,
                  edges = DynArray.toList edgeList
                }
                val bc = GraphTraverse.bcTree (GraphCsr.fullView curCsr)
              in
                if null (#articulationPoints bc) andalso Vector.length (#blocks bc) <= 1 then curEmb
                else
                  let
                    val isCut = #isArticulation bc
                    (* Find any face visiting a cut-vertex u with neighbors a <> b across u,
                       or any bridge endpoint, and connect a to b inside that face! *)
                    val dTot = GraphEmbed.dartCount curEmb
                    fun findCorner d =
                      if d >= dTot then NONE
                      else
                        let
                          val nx = GraphEmbed.next (curEmb, d)
                          val u = GraphEmbed.origin (curEmb, nx)
                          val a = GraphEmbed.origin (curEmb, d)
                          val b = GraphEmbed.target (curEmb, nx)
                        in
                          if Vector.sub (isCut, u)
                             andalso a <> b
                             andalso not (Option.isSome (IntPairMap.find (!seenPair, (Int.min (a, b), Int.max (a, b)))))
                          then SOME (a, d, b, GraphEmbed.twin (curEmb, nx))
                          else findCorner (d + 1)
                        end
                  in
                    case findCorner 0 of
                      NONE => curEmb
                    | SOME (a, da, b, db) =>
                        let
                          val eIdx = DynArray.length edgeList
                          val d0 = 2 * eIdx
                          val d1 = 2 * eIdx + 1
                        in
                          seenPair := IntPairMap.insert (!seenPair, (Int.min (a, b), Int.max (a, b)), true);
                          DynArray.push (edgeList, (a, b));
                          Array.update (dartOrder, a, insertAfter (Array.sub (dartOrder, a), da, d0));
                          Array.update (dartOrder, b, insertAfter (Array.sub (dartOrder, b), db, d1));
                          biconnect (GraphEmbed.fromRotationSystem {
                            nodeCount = nP,
                            edgeEndpoints = DynArray.toVector edgeList,
                            dartOrder = Array.vector dartOrder,
                            outerFaceDart = NONE
                          }, guard + 1)
                        end
                  end
              end

          val _ = Array.sub
          val biEmb0 = biconnect (emb0, 0)
          val fOut = GraphEmbed.outerFace biEmb0
          val biEmb = GraphEmbed.withOuterFace (biEmb0, fOut)
          val eBi = GraphEmbed.edgeCount biEmb
          val fBi = GraphEmbed.faceCount biEmb

          (* Pick st-edge (s, t) on outer face *)
          val stDart =
            case GraphEmbed.faceBoundary (biEmb, fOut) of
              d :: _ => d
            | [] => 0
          val sNode = GraphEmbed.origin (biEmb, stDart)
          val tNode = GraphEmbed.target (biEmb, stDart)

          (* Compute bipolar st-numbering on biEmb using Even-Tarjan DFS *)
          val stNum = Array.array (nP, ~1)
          val () =
            let
              val adjBi = Vector.tabulate (nP, fn u =>
                List.map (fn d => GraphEmbed.target (biEmb, d)) (GraphEmbed.vertexDarts (biEmb, u)))
              val pre = Array.array (nP, ~1)
              val low = Array.array (nP, 0)
              val par = Array.array (nP, ~1)
              val preOrder = DynArray.new (nP, 0)
              val timer = ref 0

              fun dfsStart () =
                let
                  val stk = DynArray.new (nP * 2, 0)
                  (* Start at sNode, force first step to tNode *)
                  val () =
                    (Array.update (pre, sNode, 0);
                     Array.update (low, sNode, 0);
                     DynArray.push (preOrder, sNode);
                     Array.update (pre, tNode, 1);
                     Array.update (low, tNode, 0);
                     Array.update (par, tNode, sNode);
                     DynArray.push (preOrder, tNode);
                     timer := 2;
                     DynArray.push (stk, tNode))
                  (* Iterative DFS keeping postorder lowlink update *)
                  val idxArr = Array.array (nP, 0)
                  val nbrVec = Vector.tabulate (nP, fn u => Vector.fromList (Vector.sub (adjBi, u)))
                  fun dfsLoop () =
                    if DynArray.length stk = 0 then ()
                    else
                      let
                        val u = DynArray.sub (stk, DynArray.length stk - 1)
                        val i = Array.sub (idxArr, u)
                        val vs = Vector.sub (nbrVec, u)
                      in
                        if i < Vector.length vs then
                          let val w = Vector.sub (vs, i)
                          in
                            Array.update (idxArr, u, i + 1);
                            if Array.sub (pre, w) < 0 then
                              let val num = !timer
                              in
                                timer := num + 1;
                                Array.update (pre, w, num);
                                Array.update (low, w, num);
                                Array.update (par, w, u);
                                DynArray.push (preOrder, w);
                                DynArray.push (stk, w)
                              end
                            else if w <> Array.sub (par, u) then
                              if Array.sub (pre, w) < Array.sub (low, u) then
                                Array.update (low, u, Array.sub (pre, w))
                              else ()
                            else ();
                            dfsLoop ()
                          end
                        else
                          (DynArray.pop stk;
                           let val p = Array.sub (par, u)
                           in
                             if p >= 0 andalso Array.sub (low, u) < Array.sub (low, p) then
                               Array.update (low, p, Array.sub (low, u))
                             else ()
                           end;
                           dfsLoop ())
                      end
                in
                  dfsLoop ()
                end
              val () = dfsStart ()

              (* Map preorder index back to vertex *)
              val preToV = Array.array (nP, 0)
              val () =
                let
                  fun fill i =
                    if i >= DynArray.length preOrder then ()
                    else
                      let val u = DynArray.sub (preOrder, i)
                      in Array.update (preToV, Array.sub (pre, u), u); fill (i + 1) end
                in fill 0 end

              (* Even-Tarjan doubly linked list over 0..nP-1 *)
              val nextL = Array.array (nP, ~1)
              val prevL = Array.array (nP, ~1)
              val signArr = Array.array (nP, ~1)
              val () =
                (Array.update (nextL, sNode, tNode);
                 Array.update (prevL, tNode, sNode);
                 Array.update (signArr, sNode, ~1);
                 Array.update (signArr, tNode, 1))
              val headL = ref sNode

              fun insertBefore (v, p) =
                let val q = Array.sub (prevL, p)
                in
                  Array.update (prevL, v, q);
                  Array.update (nextL, v, p);
                  Array.update (prevL, p, v);
                  if q >= 0 then Array.update (nextL, q, v) else headL := v
                end

              fun insertAfterL (v, p) =
                let val q = Array.sub (nextL, p)
                in
                  Array.update (nextL, v, q);
                  Array.update (prevL, v, p);
                  Array.update (nextL, p, v);
                  if q >= 0 then Array.update (prevL, q, v) else ()
                end

              val () =
                let
                  fun build i =
                    if i >= DynArray.length preOrder then ()
                    else
                      let
                        val v = DynArray.sub (preOrder, i)
                        val p = Array.sub (par, v)
                        val lw = Array.sub (preToV, Array.sub (low, v))
                      in
                        if p = tNode orelse Array.sub (signArr, lw) < 0 then
                          (insertBefore (v, p); Array.update (signArr, p, 1))
                        else
                          (insertAfterL (v, p); Array.update (signArr, p, ~1));
                        build (i + 1)
                      end
                in build 2 end

              val () =
                let
                  fun assign (cur, idx) =
                    if cur < 0 orelse idx >= nP then idx
                    else if Array.sub (stNum, cur) >= 0 then idx
                    else (Array.update (stNum, cur, idx); assign (Array.sub (nextL, cur), idx + 1))
                  val nextIdx = ref (assign (!headL, 0))
                  fun fillUnvisited u =
                    if u >= nP then ()
                    else
                      (if Array.sub (stNum, u) < 0 then
                         (Array.update (stNum, u, !nextIdx); nextIdx := !nextIdx + 1)
                       else ();
                       fillUnvisited (u + 1))
                in fillUnvisited 0 end
            in () end

          (* Orient every edge in biEmb from lower stNum to higher stNum.
             Split outerFace fOut into sStar (id = fBi) and tStar (id = fBi + 1).
             Note: walking outer face boundary [d0 = stDart (s->t), ...]:
             fOut is on the LEFT of s->t; wait -- on the outer face, the boundary runs CW around
             the interior, so the left-outer face sStar is fOut (= fBi) and right-outer is fBi + 1!
             Wait: to identify leftFace vs rightFace for EVERY upward edge e = (u -> v, stNum[u] < stNum[v]):
             Let d_up be the dart from u to v.
             Its LEFT face is face(d_up) (except if face(d_up) = fOut: then it is sStar if d_up = stDart else tStar!).
             Its RIGHT face is face(twin(d_up)) (if face(twin(d_up)) = fOut: then sStar if d_up = stDart? Wait: stDart goes s->t,
             so sStar is on LEFT of stDart, and ALL OTHER upward edges on the outer face go s->...->t along the RIGHT side of stDart,
             so their RIGHT face (wait: walking s->...->t around the right side has outer face on the RIGHT!) is tStar = fBi + 1!).
             Wait: check! On triangle s=0 -> 1 -> t=2 with edge 0 -> 2 on outer face:
             Outer face boundary CW: 0->2 (stDart), 2->1, 1->0!
             Look at dart 0->1 (upward): its twin 1->0 is on outer face, so RIGHT face of 0->1 is outer face (tStar)!
             Look at dart 1->2 (upward): its twin 2->1 is on outer face, so RIGHT face of 1->2 is outer face (tStar)!
             Look at stDart 0->2 (upward): its LEFT face is outer face (sStar), its RIGHT face is interior face f_in!
             Dual edges leftFace(e) -> rightFace(e):
             - 0->2: sStar -> f_in
             - 0->1: f_in -> tStar
             - 1->2: f_in -> tStar
             EXACT!! *)
          val sStar = fBi
          val tStar = fBi + 1
          val numDual = fBi + 2

          fun mapLeftFace (d_up : int) : int =
            let val f = GraphEmbed.face (biEmb, d_up)
            in if f = fOut then sStar else f end

          fun mapRightFace (d_up : int) : int =
            let val f = GraphEmbed.face (biEmb, GraphEmbed.twin (biEmb, d_up))
            in if f = fOut then (if d_up = stDart then sStar else tStar) else f end

          (* Compute longest path yRank[v] in primal st-DAG *)
          val yRank = Array.array (nP, 0)
          val stOrder = Array.array (nP, 0)
          val () =
            let
              fun inv u =
                if u >= nP then ()
                else (Array.update (stOrder, Array.sub (stNum, u), u); inv (u + 1))
              val () = inv 0
              fun calc i =
                if i >= nP then ()
                else
                  let
                    val u = Array.sub (stOrder, i)
                    val ru = Array.sub (yRank, u)
                  in
                    List.app (fn d =>
                      let val v = GraphEmbed.target (biEmb, d)
                      in
                        if Array.sub (stNum, v) > Array.sub (stNum, u) then
                          if ru + 1 > Array.sub (yRank, v) then Array.update (yRank, v, ru + 1) else ()
                        else ()
                      end) (GraphEmbed.vertexDarts (biEmb, u));
                    calc (i + 1)
                  end
            in calc 0 end

          (* Compute longest path xDual[f] in dual s*-t* DAG *)
          val dualInDeg = Array.array (numDual, 0)
          val dualOutAdj = Array.array (numDual, ([] : int list))
          val edgeLeftFace = Array.array (eBi, 0)
          val () =
            let
              fun scanE e =
                if e >= eBi then ()
                else
                  let
                    val d0 = 2 * e
                    val u0 = GraphEmbed.origin (biEmb, d0)
                    val v0 = GraphEmbed.target (biEmb, d0)
                    val dUp = if Array.sub (stNum, u0) < Array.sub (stNum, v0) then d0 else 2 * e + 1
                    val fL = mapLeftFace dUp
                    val fR = mapRightFace dUp
                  in
                    Array.update (edgeLeftFace, e, fL);
                    if fL <> fR then
                      (Array.update (dualOutAdj, fL, fR :: Array.sub (dualOutAdj, fL));
                       Array.update (dualInDeg, fR, Array.sub (dualInDeg, fR) + 1))
                    else ();
                    scanE (e + 1)
                  end
            in scanE 0 end

          val xDual = Array.array (numDual, 0)
          val () =
            let
              val q = DynArray.new (numDual, 0)
              fun seed f =
                if f >= numDual then ()
                else (if Array.sub (dualInDeg, f) = 0 then DynArray.push (q, f) else (); seed (f + 1))
              val () = seed 0
              fun bfs h =
                if h >= DynArray.length q then ()
                else
                  let
                    val f = DynArray.sub (q, h)
                    val xf = Array.sub (xDual, f)
                  in
                    List.app (fn g =>
                      (if xf + 1 > Array.sub (xDual, g) then Array.update (xDual, g, xf + 1) else ();
                       let val d = Array.sub (dualInDeg, g) - 1
                       in Array.update (dualInDeg, g, d); if d = 0 then DynArray.push (q, g) else () end))
                      (Array.sub (dualOutAdj, f));
                    bfs (h + 1)
                  end
            in bfs 0 end

          (* For each vertex u, find leftFace(u) and rightFace(u):
             In vertexDarts(biEmb, u), the leftFace of u is the face separating incoming
             and outgoing darts on the left (i.e. face(twin(first_in)) or min xDual of incident faces);
             specifically, Tamassia-Tollis sets bar X-range = [min x(e), max x(e)] over real incident edges
             (padded by half nodeWidth), and avoids overlapping another bar at the same yRank! *)
          val maxYRank = Array.foldl Int.max 0 yRank
          val maxNodeW = Vector.foldl (fn (sz : G.size, a) => Real.max (a, #width sz)) (#width (#defaultNodeSize opts)) (#localSizes comp)
          val colStep = Real.max (nsep, maxNodeW + nsep)
          val nodeBarMinX = Array.array (nP, 0.0)
          val nodeBarMaxX = Array.array (nP, 0.0)

          (* Determine raw horizontal span from incident edges of each vertex *)
          val () =
            let
              val minEdgeX = Array.array (nP, Real.posInf)
              val maxEdgeX = Array.array (nP, Real.negInf)
              fun scanE e =
                if e >= nRealPlanarEdges then ()
                else
                  let
                    val u = GraphEmbed.origin (biEmb, 2 * e)
                    val v = GraphEmbed.target (biEmb, 2 * e)
                    val xe = Real.fromInt (Array.sub (xDual, Array.sub (edgeLeftFace, e))) * colStep
                  in
                    if xe < Array.sub (minEdgeX, u) then Array.update (minEdgeX, u, xe) else ();
                    if xe > Array.sub (maxEdgeX, u) then Array.update (maxEdgeX, u, xe) else ();
                    if xe < Array.sub (minEdgeX, v) then Array.update (minEdgeX, v, xe) else ();
                    if xe > Array.sub (maxEdgeX, v) then Array.update (maxEdgeX, v, xe) else ();
                    scanE (e + 1)
                  end
              val () = scanE 0
              fun setBars u =
                if u >= nP then ()
                else
                  let
                    val reqW = if u < n then #width (Vector.sub (#localSizes comp, u)) else 8.0
                    val eMin = Array.sub (minEdgeX, u)
                    val eMax = Array.sub (maxEdgeX, u)
                    val (lo, hi) =
                      if not (Real.isFinite eMin) then (0.0, reqW)
                      else
                        let
                          val span = eMax - eMin + 12.0
                          val mid = 0.5 * (eMin + eMax)
                          val half = 0.5 * Real.max (reqW, span)
                        in
                          (mid - half, mid + half)
                        end
                  in
                    Array.update (nodeBarMinX, u, lo);
                    Array.update (nodeBarMaxX, u, hi);
                    setBars (u + 1)
                  end
            in
              setBars 0
            end

          (* Compute Y level for each yRank (0 at bottom or top; use top=0, bottom=maxYRank) *)
          val rankBarH = Array.tabulate (maxYRank + 1, fn _ => #height (#defaultNodeSize opts))
          val () =
            let
              fun updH u =
                if u >= n then ()
                else
                  let val r = Array.sub (yRank, u)
                      val h = #height (Vector.sub (#localSizes comp, u))
                  in
                    if h > Array.sub (rankBarH, r) then Array.update (rankBarH, r, h) else ();
                    updH (u + 1)
                  end
            in updH 0 end
          val rankCenterY = Array.array (maxYRank + 1, 0.0)
          val () =
            let
              fun calcY (r, curY) =
                if r > maxYRank then ()
                else
                  let val rh = Array.sub (rankBarH, r)
                  in
                    Array.update (rankCenterY, r, curY + 0.5 * rh);
                    calcY (r + 1, curY + rh + rsep)
                  end
            in calcY (0, 0.0) end

          val nodeGeoms = List.tabulate (n, fn u =>
            let
              val r = Array.sub (yRank, u)
              val cy = Array.sub (rankCenterY, r)
              val hh = 0.5 * #height (Vector.sub (#localSizes comp, u))
              val box = {
                minX = Array.sub (nodeBarMinX, u),
                minY = cy - hh,
                maxX = Array.sub (nodeBarMaxX, u),
                maxY = cy + hh
              }
            in
              {
                node = Vector.sub (toOrig, u),
                box = box,
                center = G.boxCenter box,
                shape = Vector.sub (#localShapes comp, u)
              }
            end)
          val nodeVec = Vector.fromList nodeGeoms

          (* Route every original edge as vertical segment(s) through its crossing chain.
             On planar graphs (single segment), emits a single vertical segment; on non-planar
             crossing chains, inserts orthogonal horizontal jogs at crossing dummies when X shifts. *)
          val edgeSegChains = #edgeSegments pRes
          val edgeGeoms = List.tabulate (mComp, fn oe =>
            let
              val origInfo = Vector.sub (origEdgeVec, oe)
              val segIds = Vector.sub (edgeSegChains, oe)
              val (segs, bends) =
                case segIds of
                  [pe] =>
                    let
                      val u = GraphEmbed.origin (biEmb, 2 * pe)
                      val v = GraphEmbed.target (biEmb, 2 * pe)
                      val xe = Real.fromInt (Array.sub (xDual, Array.sub (edgeLeftFace, pe))) * colStep
                      val (uLow, vHigh) =
                        if Array.sub (yRank, u) <= Array.sub (yRank, v) then (u, v) else (v, u)
                      val yTop =
                        if uLow < n then #maxY (#box (Vector.sub (nodeVec, uLow)))
                        else Array.sub (rankCenterY, Array.sub (yRank, uLow))
                      val yBot =
                        if vHigh < n then #minY (#box (Vector.sub (nodeVec, vHigh)))
                        else Array.sub (rankCenterY, Array.sub (yRank, vHigh))
                    in
                      if Real.abs (yBot - yTop) <= 1.0e~7 then ([], [])
                      else ([G.SegLine (G.pt (xe, yTop), G.pt (xe, yBot))], [])
                    end
                | _ =>
                    let
                      fun collect ([], _, acc) = List.rev acc
                        | collect (pe :: rest, curNode, acc) =
                            let
                              val u = GraphEmbed.origin (biEmb, 2 * pe)
                              val v = GraphEmbed.target (biEmb, 2 * pe)
                              val (fromN, toN) = if u = curNode then (u, v) else (v, u)
                              val xe = Real.fromInt (Array.sub (xDual, Array.sub (edgeLeftFace, pe))) * colStep
                              val goingDown = Array.sub (yRank, fromN) <= Array.sub (yRank, toN)
                              val yFrom =
                                if fromN < n then
                                  (if goingDown then #maxY (#box (Vector.sub (nodeVec, fromN)))
                                   else #minY (#box (Vector.sub (nodeVec, fromN))))
                                else Array.sub (rankCenterY, Array.sub (yRank, fromN))
                              val yTo =
                                if toN < n then
                                  (if goingDown then #minY (#box (Vector.sub (nodeVec, toN)))
                                   else #maxY (#box (Vector.sub (nodeVec, toN))))
                                else Array.sub (rankCenterY, Array.sub (yRank, toN))
                              val pFrom = G.pt (xe, yFrom)
                              val pTo = G.pt (xe, yTo)
                              val acc1 =
                                case acc of
                                  [] => [pTo, pFrom]
                                | prev :: _ =>
                                    if ptsClose (prev, pFrom, 1.0e~6) then pTo :: acc
                                    else pTo :: pFrom :: acc
                            in
                              collect (rest, toN, acc1)
                            end
                      val rawPts = collect (segIds, #localSrc origInfo, [])
                      val pts = simplifyCollinearPoints rawPts
                    in
                      (segsFromPoints pts, bendsFromPoints pts)
                    end
            in
              {
                edge = #origEdge origInfo,
                segments = segs,
                bendPoints = bends,
                junctionPoints = [],
                srcPort = NONE,
                dstPort = NONE
              }
            end)

          val loopEdges = listMapi (fn (idx, lp) =>
            routeSelfLoop (#origEdge lp, #box (Vector.sub (nodeVec, #localU lp)), idx, step))
            (#selfLoops comp)
          val allEdges = edgeGeoms @ loopEdges

          val cDummyIds = List.map (fn (cn : GraphPlanar.crossing_node) => #node cn) cList
        in
          {
            nodes = nodeGeoms,
            ports = [],
            edges = allEdges,
            crossingDummyNodes = cDummyIds,
            crossingPoints = [],
            crossingCount = cCount,
            bendCount = List.foldl (fn (eg, a) => a + countEdgeBends eg) 0 allEdges,
            usedPlanar = (cCount = 0)
          }
        end
    end

  (* ---- 6. yFiles Series-Parallel Recursive SP-Tree Layout ---- *)

  fun layoutSeriesParallelComp (opts : options, comp : comp_data) : comp_result =
    let
      val n = #localN comp
      val step = #gridStepPt opts
      val nsep = Real.max (10.0, #nodesepPt opts)
      val rsep = Real.max (14.0, #ranksepPt opts)
      val toOrig = #localToOrigNode comp
      val origEdges = #edges comp
      val mComp = List.length origEdges
      val origEdgeVec = Vector.fromList origEdges

      val csr = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = n,
        edges = List.map (fn e => (#localSrc e, #localDst e)) origEdges
      }
    in
      case GraphStruct.seriesParallel (GraphCsr.fullView csr) of
        GraphStruct.NotSeriesParallel =>
          layoutOrthoComp (opts, true, comp)
      | GraphStruct.SeriesParallel tree =>
          let
            (* Recursive bottom-up SP-tree bounding-box placement:
               returns (width, height, topPoleLocal, botPoleLocal, placedNodes, edgeRoutes) *)
            val posX = Array.array (n, 0.0)
            val posY = Array.array (n, 0.0)
            val placed = Array.array (n, false)

            (* Represent a subdiagram as its local coordinate offset transform *)
            datatype sub_box = Sub of {
              w : real,
              h : real,
              nodes : (int * real * real) list, (* local node, x, y relative to subbox top-left *)
              routes : (int * (real * real) list) list (* comp edge idx, polyline points *)
            }

            fun shiftPts (dx, dy, pts) = List.map (fn (x, y) => (x + dx, y + dy)) pts
            fun shiftSub (dx, dy, Sub s) = Sub {
              w = #w s, h = #h s,
              nodes = List.map (fn (u, x, y) => (u, x + dx, y + dy)) (#nodes s),
              routes = List.map (fn (e, pts) => (e, shiftPts (dx, dy, pts))) (#routes s)
            }

            (* Extract poles (s, t) of an sp_tree *)
            fun polesOf t =
              case t of
                GraphStruct.SpEmpty => (0, 0)
              | GraphStruct.SpVertex u => (u, u)
              | GraphStruct.SpLeaf {src, dst, ...} => (src, dst)
              | GraphStruct.SpSeries {left, right, ...} =>
                  let val (s1, _) = polesOf left val (_, t2) = polesOf right in (s1, t2) end
              | GraphStruct.SpParallel {u, v, ...} => (u, v)
              | GraphStruct.SpPendant {rest, ...} => polesOf rest
              | GraphStruct.SpComponent [] => (0, 0)
              | GraphStruct.SpComponent (c :: _) => polesOf c

            fun szOf u = Vector.sub (#localSizes comp, u)

            fun layoutTree (t : GraphStruct.sp_tree) : sub_box =
              case t of
                GraphStruct.SpEmpty => Sub {w = 0.0, h = 0.0, nodes = [], routes = []}
              | GraphStruct.SpVertex u =>
                  let val sz = szOf u
                  in Sub {w = #width sz, h = #height sz, nodes = [(u, 0.5 * #width sz, 0.5 * #height sz)], routes = []} end
              | GraphStruct.SpLeaf {edge, src, dst} =>
                  let
                    val sSz = szOf src
                    val dSz = szOf dst
                    val w = Real.max (#width sSz, #width dSz)
                    val h = #height sSz + rsep + #height dSz
                    val cx = 0.5 * w
                    val yS = 0.5 * #height sSz
                    val yD = #height sSz + rsep + 0.5 * #height dSz
                  in
                    Sub {
                      w = w, h = h,
                      nodes = [(src, cx, yS), (dst, cx, yD)],
                      routes = [(edge, [(cx, yS), (cx, yD)])]
                    }
                  end
              | GraphStruct.SpSeries {junction, left, right} =>
                  let
                    fun flipSub (Sub s) = Sub {
                      w = #w s, h = #h s,
                      nodes = List.map (fn (u, x, y) => (u, x, #h s - y)) (#nodes s),
                      routes = List.map (fn (e, pts) => (e, List.map (fn (x, y) => (x, #h s - y)) pts)) (#routes s)
                    }
                    val Sub l0 = layoutTree left
                    val Sub r0 = layoutTree right
                    val jSz = szOf junction
                    val l0Jy =
                      case List.find (fn (u, _, _) => u = junction) (#nodes l0) of
                        SOME (_, _, y) => y | NONE => #h l0
                    val r0Jy =
                      case List.find (fn (u, _, _) => u = junction) (#nodes r0) of
                        SOME (_, _, y) => y | NONE => 0.0
                    (* Ensure junction is at bottom of left and top of right *)
                    val Sub l = if l0Jy < 0.5 * (#h l0) then flipSub (Sub l0) else Sub l0
                    val Sub r = if r0Jy > 0.5 * (#h r0) then flipSub (Sub r0) else Sub r0
                    val (jLx, jLy) =
                      case List.find (fn (u, _, _) => u = junction) (#nodes l) of
                        SOME (_, x, y) => (x, y)
                      | NONE => (0.5 * #w l, #h l - 0.5 * #height jSz)
                    val (jRx, jRy) =
                      case List.find (fn (u, _, _) => u = junction) (#nodes r) of
                        SOME (_, x, y) => (x, y)
                      | NONE => (0.5 * #w r, 0.5 * #height jSz)
                    val dxR = jLx - jRx
                    val dyR = jLy - jRy
                    val nodesL = #nodes l
                    val nodesR = List.filter (fn (u, _, _) => u <> junction)
                      (List.map (fn (u, x, y) => (u, x + dxR, y + dyR)) (#nodes r))
                    val routesR = List.map (fn (e, pts) => (e, shiftPts (dxR, dyR, pts))) (#routes r)
                    val allNodes = nodesL @ nodesR
                    val minX = List.foldl (fn ((u, x, _), a) => Real.min (a, x - 0.5 * #width (szOf u))) 0.0 allNodes
                    val maxX = List.foldl (fn ((u, x, _), a) => Real.max (a, x + 0.5 * #width (szOf u))) 0.0 allNodes
                    val minY = List.foldl (fn ((u, _, y), a) => Real.min (a, y - 0.5 * #height (szOf u))) 0.0 allNodes
                    val maxY = List.foldl (fn ((u, _, y), a) => Real.max (a, y + 0.5 * #height (szOf u))) 0.0 allNodes
                    val ox = ~minX
                    val oy = ~minY
                  in
                    Sub {
                      w = maxX - minX,
                      h = maxY - minY,
                      nodes = List.map (fn (u, x, y) => (u, x + ox, y + oy)) allNodes,
                      routes = List.map (fn (e, pts) => (e, shiftPts (ox, oy, pts))) (#routes l @ routesR)
                    }
                  end
              | GraphStruct.SpParallel {u, v, branches} =>
                  let
                    val uSz = szOf u
                    val vSz = szOf v
                    val bSubs0 = List.map layoutTree branches
                    fun flipSub (Sub s) = Sub {
                      w = #w s, h = #h s,
                      nodes = List.map (fn (w, x, y) => (w, x, #h s - y)) (#nodes s),
                      routes = List.map (fn (e, pts) => (e, List.map (fn (x, y) => (x, #h s - y)) pts)) (#routes s)
                    }
                    (* Orient every branch so u is near the top and v is near the bottom *)
                    val bSubs = List.map (fn Sub b =>
                      let
                        val uy = case List.find (fn (w, _, _) => w = u) (#nodes b) of SOME (_, _, y) => y | NONE => 0.0
                        val vy = case List.find (fn (w, _, _) => w = v) (#nodes b) of SOME (_, _, y) => y | NONE => #h b
                      in
                        if uy > vy then flipSub (Sub b) else Sub b
                      end) bSubs0
                    val innerList = List.map (fn Sub b =>
                      let
                        val inn = List.filter (fn (w, _, _) => w <> u andalso w <> v) (#nodes b)
                        val minX =
                          if null inn then 0.0
                          else List.foldl (fn ((w, x, _), a) => Real.min (a, x - 0.5 * #width (szOf w))) Real.posInf inn
                        val maxX =
                          if null inn then 16.0
                          else List.foldl (fn ((w, x, _), a) => Real.max (a, x + 0.5 * #width (szOf w))) Real.negInf inn
                        val bw = Real.max (16.0, maxX - minX)
                        val uPosB = case List.find (fn (w, _, _) => w = u) (#nodes b) of SOME (_, x, y) => SOME (x, y) | NONE => NONE
                        val vPosB = case List.find (fn (w, _, _) => w = v) (#nodes b) of SOME (_, x, y) => SOME (x, y) | NONE => NONE
                      in
                        (Sub b, inn, minX, bw, uPosB, vPosB)
                      end) bSubs
                    val totalInnerW = List.foldl (fn ((_, _, _, bw, _, _), a) => a + bw + nsep) (~nsep) innerList
                    val totalW = Real.max (totalInnerW, Real.max (#width uSz, #width vSz))
                    val maxInnerH = List.foldl (fn ((Sub b, _, _, _, _, _), a) => Real.max (a, #h b)) (#height uSz + rsep + #height vSz) innerList
                    val totalH = Real.max (maxInnerH, #height uSz + rsep + #height vSz)
                    val cx = 0.5 * totalW
                    val yU = 0.5 * #height uSz
                    val yV = totalH - 0.5 * #height vSz
                    val curX = ref (0.5 * (totalW - totalInnerW))
                    val nodesAcc = ref [(u, cx, yU), (v, cx, yV)]
                    val routesAcc = ref ([] : (int * (real * real) list) list)
                    fun ptNear (x1, y1) optP =
                      case optP of
                        SOME (x2, y2) => Real.abs (x1 - x2) <= 1.0e~4 andalso Real.abs (y1 - y2) <= 1.0e~4
                      | NONE => false
                    val () = List.app (fn (Sub b, inn, minX, bw, uPosB, vPosB) =>
                      let
                        val dx = !curX - minX
                        val dy = 0.5 * (totalH - #h b)
                        val bMidX = !curX + 0.5 * bw
                      in
                        List.app (fn (w, x, y) => nodesAcc := (w, x + dx, y + dy) :: !nodesAcc) inn;
                        List.app (fn (e, pts) =>
                          let
                            val isDirectUV =
                              case pts of
                                [p0, p1] =>
                                  (ptNear p0 uPosB andalso ptNear p1 vPosB)
                                  orelse (ptNear p0 vPosB andalso ptNear p1 uPosB)
                              | _ => false
                            val fixedPts =
                              if isDirectUV then
                                [(cx, yU),
                                 (bMidX, yU + 0.4 * (yV - yU)),
                                 (bMidX, yU + 0.6 * (yV - yU)),
                                 (cx, yV)]
                              else
                                List.map (fn (x, y) =>
                                  if ptNear (x, y) uPosB then (cx, yU)
                                  else if ptNear (x, y) vPosB then (cx, yV)
                                  else (x + dx, y + dy)) pts
                          in
                            routesAcc := (e, fixedPts) :: !routesAcc
                          end) (#routes b);
                        curX := !curX + bw + nsep
                      end) innerList
                  in
                    Sub {w = totalW, h = totalH, nodes = !nodesAcc, routes = !routesAcc}
                  end
              | GraphStruct.SpPendant {leaf = _, attach, edge, rest} =>
                  let
                    fun flipSub (Sub s) = Sub {
                      w = #w s, h = #h s,
                      nodes = List.map (fn (w, x, y) => (w, x, #h s - y)) (#nodes s),
                      routes = List.map (fn (e, pts) => (e, List.map (fn (x, y) => (x, #h s - y)) pts)) (#routes s)
                    }
                    fun flipSubH (Sub s) = Sub {
                      w = #w s, h = #h s,
                      nodes = List.map (fn (w, x, y) => (w, #w s - x, y)) (#nodes s),
                      routes = List.map (fn (e, pts) => (e, List.map (fn (x, y) => (#w s - x, y)) pts)) (#routes s)
                    }
                    val Sub r = layoutTree rest
                    val Sub eSub0 = layoutTree edge
                    val (axR, ayR) =
                      case List.find (fn (w, _, _) => w = attach) (#nodes r) of
                        SOME (_, x, y) => (x, y)
                      | NONE => (0.5 * #w r, 0.5 * #h r)
                    val placeTop = ayR <= 0.35 * (#h r)
                    val placeBot = (not placeTop) andalso ayR >= 0.65 * (#h r)
                    val placeLeft = (not placeTop) andalso (not placeBot) andalso axR < 0.5 * (#w r)
                    val (axE0, ayE0) =
                      case List.find (fn (w, _, _) => w = attach) (#nodes eSub0) of
                        SOME (_, x, y) => (x, y)
                      | NONE => (0.5 * #w eSub0, 0.5 * #height (szOf attach))
                    (* Orient eSub so attach faces toward rest on the attachment side *)
                    val Sub eSub =
                      if placeTop andalso ayE0 < 0.5 * (#h eSub0) then flipSub (Sub eSub0)
                      else if placeBot andalso ayE0 > 0.5 * (#h eSub0) then flipSub (Sub eSub0)
                      else if placeLeft andalso axE0 < 0.5 * (#w eSub0) then flipSubH (Sub eSub0)
                      else if (not placeTop) andalso (not placeBot) andalso (not placeLeft)
                              andalso axE0 > 0.5 * (#w eSub0) then flipSubH (Sub eSub0)
                      else Sub eSub0
                    val (axE, ayE) =
                      case List.find (fn (w, _, _) => w = attach) (#nodes eSub) of
                        SOME (_, x, y) => (x, y)
                      | NONE => (0.5 * #w eSub, 0.5 * #height (szOf attach))
                    val (dxE, dyE) =
                      if placeTop then (axR - axE, ~(rsep + #h eSub))
                      else if placeBot then (axR - axE, #h r + rsep)
                      else if placeLeft then (~(#w eSub + nsep), ayR - ayE)
                      else (#w r + nsep, ayR - ayE)
                    val nodesE = List.filter (fn (w, _, _) => w <> attach)
                      (List.map (fn (w, x, y) => (w, x + dxE, y + dyE)) (#nodes eSub))
                    fun remapAttach (x, y) =
                      if Real.abs (x - axE) <= 1.0e~4 andalso Real.abs (y - ayE) <= 1.0e~4 then (axR, ayR)
                      else (x + dxE, y + dyE)
                    val routesE = List.map (fn (eid, pts) =>
                      (eid, List.map remapAttach pts)) (#routes eSub)
                    val allNodes = #nodes r @ nodesE
                    val minX = List.foldl (fn ((u, x, _), a) => Real.min (a, x - 0.5 * #width (szOf u))) 0.0 allNodes
                    val maxX = List.foldl (fn ((u, x, _), a) => Real.max (a, x + 0.5 * #width (szOf u))) 0.0 allNodes
                    val minY = List.foldl (fn ((u, _, y), a) => Real.min (a, y - 0.5 * #height (szOf u))) 0.0 allNodes
                    val maxY = List.foldl (fn ((u, _, y), a) => Real.max (a, y + 0.5 * #height (szOf u))) 0.0 allNodes
                    val ox = ~minX
                    val oy = ~minY
                    val _ = shiftSub
                  in
                    Sub {
                      w = maxX - minX,
                      h = maxY - minY,
                      nodes = List.map (fn (u, x, y) => (u, x + ox, y + oy)) allNodes,
                      routes = List.map (fn (eid, pts) => (eid, shiftPts (ox, oy, pts))) (#routes r @ routesE)
                    }
                  end
              | GraphStruct.SpComponent cs =>
                  let
                    val subs = List.map layoutTree cs
                    val curX = ref 0.0
                    val maxH = ref 0.0
                    val ns = ref []
                    val rs = ref []
                    val () = List.app (fn Sub s =>
                      let val dx = !curX
                      in
                        List.app (fn (u, x, y) => ns := (u, x + dx, y) :: !ns) (#nodes s);
                        List.app (fn (e, pts) => rs := (e, shiftPts (dx, 0.0, pts)) :: !rs) (#routes s);
                        curX := !curX + #w s + nsep;
                        maxH := Real.max (!maxH, #h s)
                      end) subs
                  in
                    Sub {w = Real.max (0.0, !curX - nsep), h = !maxH, nodes = !ns, routes = !rs}
                  end

            val Sub placedSub = layoutTree tree
            val () = List.app (fn (u, x, y) =>
              if u >= 0 andalso u < n andalso not (Array.sub (placed, u)) then
                (Array.update (posX, u, x); Array.update (posY, u, y); Array.update (placed, u, true))
              else ()) (#nodes placedSub)

            val nodeGeoms = List.tabulate (n, fn u =>
              let
                val c = G.pt (Array.sub (posX, u), Array.sub (posY, u))
                val sz = szOf u
              in
                {node = Vector.sub (toOrig, u), box = boxFromCenter (c, sz), center = c,
                 shape = Vector.sub (#localShapes comp, u)}
              end)
            val nodeVec = Vector.fromList nodeGeoms

            val routeMap = Array.array (mComp, NONE : (real * real) list option)
            val () = List.app (fn (eIdx, pts) =>
              if eIdx >= 0 andalso eIdx < mComp then Array.update (routeMap, eIdx, SOME pts) else ()) (#routes placedSub)

            val edges = List.tabulate (mComp, fn eIdx =>
              let
                val {localSrc, localDst, origEdge} = Vector.sub (origEdgeVec, eIdx)
                val ngU = Vector.sub (nodeVec, localSrc)
                val ngV = Vector.sub (nodeVec, localDst)
                val rawPts =
                  case Array.sub (routeMap, eIdx) of
                    SOME ps =>
                      let
                        val gPts = List.map G.pt ps
                        val oriented =
                          case gPts of
                            p0 :: _ =>
                              if G.dist (p0, #center ngU) <= G.dist (p0, #center ngV) then gPts
                              else List.rev gPts
                          | [] => [#center ngU, #center ngV]
                      in
                        oriented
                      end
                  | NONE => [#center ngU, #center ngV]
                val pts = simplifyCollinearPoints
                  (clipPolylineToNodes (#box ngU, #center ngU, #shape ngU,
                                        #box ngV, #center ngV, #shape ngV, rawPts, false))
              in
                {
                  edge = origEdge,
                  segments = segsFromPoints pts,
                  bendPoints = bendsFromPoints pts,
                  junctionPoints = [],
                  srcPort = NONE,
                  dstPort = NONE
                }
              end)

            val loopEdges = listMapi (fn (idx, lp) =>
              routeSelfLoop (#origEdge lp, #box (Vector.sub (nodeVec, #localU lp)), idx, step))
              (#selfLoops comp)
            val allEdges = edges @ loopEdges
          in
            {
              nodes = nodeGeoms,
              ports = [],
              edges = allEdges,
              crossingDummyNodes = [],
              crossingPoints = [],
              crossingCount = 0,
              bendCount = List.foldl (fn (eg, a) => a + countEdgeBends eg) 0 allEdges,
              usedPlanar = true
            }
          end
    end

  (* ---- 7. Octilinear Metro-Map Layout (45-degree multiples) ---- *)

  fun layoutMetroComp (opts : options, comp : comp_data) : comp_result =
    let
      val n = #localN comp
      val step = Real.max (#gridStepPt opts,
        maxDimVec (#defaultNodeSize opts, #localSizes comp) + #nodesepPt opts)
      val toOrig = #localToOrigNode comp
      val origEdges = #edges comp
      val mComp = List.length origEdges
    in
      if n = 0 then
        {nodes = [], ports = [], edges = [], crossingDummyNodes = [],
         crossingPoints = [], crossingCount = 0, bendCount = 0, usedPlanar = true}
      else
        let
          (* Step 1: Obtain initial continuous positions from initialPos or Tutte/FPP/Ortho *)
          val initCenters : G.point vector =
            case #initialPos opts of
              SOME f => Vector.tabulate (n, fn u =>
                let
                  val p = f (Vector.sub (toOrig, u))
                  val px = if Real.isFinite (#x p) then #x p else 0.0
                  val py = if Real.isFinite (#y p) then #y p else 0.0
                in G.pt (px, py) end)
            | NONE =>
                let
                  val seedComp = layoutTutteComp (opts, comp)
                  val posMap = Array.array (n, G.origin)
                  val origToLoc = #origNodeToLocal comp
                  val () = List.app (fn (ng : GraphGeom.node_geom) =>
                    case IntMap.find (origToLoc, #node ng) of
                      SOME u => Array.update (posMap, u, #center ng)
                    | NONE => ()) (#nodes seedComp)
                in
                  Array.vector posMap
                end

          (* Step 2: Snap onto an integer grid of pitch `step` with zero node collisions *)
          val gx = Array.array (n, 0)
          val gy = Array.array (n, 0)
          val occ = ref IntPairMap.empty

          fun occupySpiral (ix0 : int, iy0 : int) : int * int =
            let
              fun checkRing (r : int) : int * int =
                if r = 0 then
                  (case IntPairMap.find (!occ, (ix0, iy0)) of
                     NONE => (ix0, iy0)
                   | SOME _ => checkRing 1)
                else
                  let
                    fun scanDx dx =
                      if dx > r then NONE
                      else
                        let
                          val onSide = (Int.abs dx = r)
                          fun scanDy dy =
                            if dy > r then NONE
                            else
                              let
                                val cx = ix0 + dx
                                val cy = iy0 + dy
                                val nextDy = if onSide then dy + 1 else if dy < r then r else r + 1
                              in
                                case IntPairMap.find (!occ, (cx, cy)) of
                                  NONE => SOME (cx, cy)
                                | SOME _ => scanDy nextDy
                              end
                        in
                          case scanDy (~r) of
                            SOME p => SOME p
                          | NONE => scanDx (dx + 1)
                        end
                  in
                    case scanDx (~r) of
                      SOME p => p
                    | NONE => checkRing (r + 1)
                  end
            in
              checkRing 0
            end

          val () =
            let
              fun snap u =
                if u >= n then ()
                else
                  let
                    val p = Vector.sub (initCenters, u)
                    val ix0 = safeRound (#x p / step)
                    val iy0 = safeRound (#y p / step)
                    val (ix, iy) = occupySpiral (ix0, iy0)
                  in
                    Array.update (gx, u, ix);
                    Array.update (gy, u, iy);
                    occ := IntPairMap.insert (!occ, (ix, iy), u);
                    snap (u + 1)
                  end
            in snap 0 end

          (* Build neighbor list for local octilinear alignment optimization *)
          val adj = Array.array (n, ([] : int list))
          val () = List.app (fn {localSrc, localDst, ...} =>
            (Array.update (adj, localSrc, localDst :: Array.sub (adj, localSrc));
             Array.update (adj, localDst, localSrc :: Array.sub (adj, localDst)))) origEdges

          (* Score a grid position (x, y) for vertex u: penalize non-octilinear edges & length *)
          fun nodeScore (u : int, x : int, y : int) : real =
            List.foldl (fn (v, acc) =>
              let
                val dx = Int.abs (x - Array.sub (gx, v))
                val dy = Int.abs (y - Array.sub (gy, v))
                val isOct = (dx = 0 orelse dy = 0 orelse dx = dy)
                val bendPen = if isOct then 0.0 else 10.0
                val len = Real.fromInt (dx + dy)
              in
                acc + bendPen + 0.5 * len
              end) 0.0 (Array.sub (adj, u))

          val () =
            let
              val shifts = [(~1, 0), (1, 0), (0, ~1), (0, 1), (~1, ~1), (~1, 1), (1, ~1), (1, 1)]
              val maxRefinePasses = Int.min (4, #maxIterations (#limits opts))
              fun refine pass =
                if pass >= maxRefinePasses then ()
                else
                  let
                    val changed = ref false
                    fun tryU u =
                      if u >= n then ()
                      else
                        let
                          val ux = Array.sub (gx, u)
                          val uy = Array.sub (gy, u)
                          val baseScore = nodeScore (u, ux, uy)
                          val best = ref (ux, uy, baseScore)
                          val () = List.app (fn (dx, dy) =>
                            let
                              val nx = ux + dx
                              val ny = uy + dy
                            in
                              case IntPairMap.find (!occ, (nx, ny)) of
                                SOME _ => ()
                              | NONE =>
                                  let val sc = nodeScore (u, nx, ny)
                                  in if sc + 1.0e~6 < #3 (!best) then best := (nx, ny, sc) else () end
                            end) shifts
                          val (bx, by, _) = !best
                        in
                          if bx <> ux orelse by <> uy then
                            (occ := IntPairMap.remove (!occ, (ux, uy));
                             occ := IntPairMap.insert (!occ, (bx, by), u);
                             Array.update (gx, u, bx);
                             Array.update (gy, u, by);
                             changed := true)
                          else ();
                          tryU (u + 1)
                        end
                  in
                    tryU 0;
                    if !changed then refine (pass + 1) else ()
                  end
            in refine 0 end

          val centers = Vector.tabulate (n, fn u =>
            G.pt (Real.fromInt (Array.sub (gx, u)) * step, Real.fromInt (Array.sub (gy, u)) * step))
          val nodeGeoms = List.tabulate (n, fn u =>
            let
              val c = Vector.sub (centers, u)
              val sz = Vector.sub (#localSizes comp, u)
            in
              {
                node = Vector.sub (toOrig, u),
                box = boxFromCenter (c, sz),
                center = c,
                shape = Vector.sub (#localShapes comp, u)
              }
            end)
          val nodeVec = Vector.fromList nodeGeoms
          val maxMetroBoxW = Vector.foldl (fn (ng : GraphGeom.node_geom, a) =>
            Real.max (a, #maxX (#box ng) - #minX (#box ng))) 0.0 nodeVec
          val metroXOrd = Vector.fromList (ListSort.sort (fn (a, b) =>
            case Real.compare (#minX (#box (Vector.sub (nodeVec, a))),
                               #minX (#box (Vector.sub (nodeVec, b)))) of
              EQUAL => Int.compare (a, b)
            | ord => ord) (List.tabulate (n, fn i => i)))
          fun lowerBoundMetroX (target : real) : int =
            let
              fun bs (lo, hi) =
                if lo >= hi then lo
                else
                  let
                    val mid = lo + (hi - lo) div 2
                    val w = Vector.sub (metroXOrd, mid)
                  in
                    if #minX (#box (Vector.sub (nodeVec, w))) < target then bs (mid + 1, hi)
                    else bs (lo, mid)
                  end
            in bs (0, n) end

          (* Check if segment (a, b) avoids all node boxes other than localSrc / localDst *)
          fun hitsOtherNode (uSrc : int, uDst : int, a : G.point, b : G.point) : bool =
            let
              val ex0 = Real.min (#x a, #x b)
              val ex1 = Real.max (#x a, #x b)
              val startIdx = lowerBoundMetroX (ex0 - maxMetroBoxW)
              fun chk idx =
                if idx >= n then false
                else
                  let
                    val i = Vector.sub (metroXOrd, idx)
                    val bi = #box (Vector.sub (nodeVec, i))
                  in
                    if #minX bi > ex1 then false
                    else if i = uSrc orelse i = uDst then chk (idx + 1)
                    else segIntersectsBox (bi, a, b) orelse chk (idx + 1)
                  end
            in chk startIdx end

          (* Route every edge as exact 0-bend or 1-bend (or 2-bend obstacle-avoiding) octilinear path *)
          val pairCounts = ref IntPairMap.empty
          val pairSeen = ref IntPairMap.empty
          val () = List.app (fn {localSrc, localDst, ...} =>
            let val a = Int.min (localSrc, localDst) val b = Int.max (localSrc, localDst)
                val prev = getOpt (IntPairMap.find (!pairCounts, (a, b)), 0)
            in pairCounts := IntPairMap.insert (!pairCounts, (a, b), prev + 1) end) origEdges

          fun routeOctilinear (u : int, v : int, origEdge : Graph.edge_id) : GraphGeom.edge_geom =
            let
              val aKey = Int.min (u, v)
              val bKey = Int.max (u, v)
              val tot = getOpt (IntPairMap.find (!pairCounts, (aKey, bKey)), 1)
              val pIdx = getOpt (IntPairMap.find (!pairSeen, (aKey, bKey)), 0)
              val () = pairSeen := IntPairMap.insert (!pairSeen, (aKey, bKey), pIdx + 1)

              val ngU = Vector.sub (nodeVec, u)
              val ngV = Vector.sub (nodeVec, v)
              val cU = #center ngU
              val cV = #center ngV
              val dx = #x cV - #x cU
              val dy = #y cV - #y cU
              val adx = Real.abs dx
              val ady = Real.abs dy
              val sgnX = if dx >= 0.0 then 1.0 else ~1.0
              val sgnY = if dy >= 0.0 then 1.0 else ~1.0

              val directOct =
                adx <= 1.0e~6 orelse ady <= 1.0e~6 orelse Real.abs (adx - ady) <= 1.0e~6

              fun okPoly [] = true
                | okPoly [_] = true
                | okPoly (p :: q :: rest) =
                    not (hitsOtherNode (u, v, p, q)) andalso okPoly (q :: rest)

              fun doglegDetour (off : real) : G.point list =
                let
                  val ux = #x cU val uy = #y cU
                  val vx = #x cV val vy = #y cV
                  val ao = Real.abs off
                in
                  if ady <= 1.0e~6 andalso adx > 2.0 * ao then
                    (* Horizontal blocked: 45deg up/down to y+off, horizontal, 45deg back *)
                    [cU, G.pt (ux + sgnX * ao, uy + off), G.pt (vx - sgnX * ao, uy + off), cV]
                  else if adx <= 1.0e~6 andalso ady > 2.0 * ao then
                    (* Vertical blocked: 45deg left/right to x+off, vertical, 45deg back *)
                    [cU, G.pt (ux + off, uy + sgnY * ao), G.pt (ux + off, vy - sgnY * ao), cV]
                  else
                    (* Diagonal or general: try axis+diag or diag+axis with offset *)
                    let
                      val (p1, p2) =
                        if adx >= ady then
                          (G.pt (ux + sgnX * ao, uy + off),
                           G.pt (vx - sgnX * ao, uy + off))
                        else
                          (G.pt (ux + off, uy + sgnY * ao),
                           G.pt (ux + off, vy - sgnY * ao))
                      val ddx = vx - #x p2
                      val ddy = vy - #y p2
                    in
                      if Real.abs ddx <= 1.0e~6 orelse Real.abs ddy <= 1.0e~6
                         orelse Real.abs (Real.abs ddx - Real.abs ddy) <= 1.0e~6
                      then [cU, p1, p2, cV]
                      else
                        let
                          val m = Real.min (Real.abs ddx, Real.abs ddy)
                          val sx = if ddx >= 0.0 then 1.0 else ~1.0
                          val sy = if ddy >= 0.0 then 1.0 else ~1.0
                          val p3 = G.pt (#x p2 + sx * m, #y p2 + sy * m)
                        in
                          [cU, p1, p2, p3, cV]
                        end
                    end
                end

              val rawPts =
                if tot = 1 andalso directOct andalso not (hitsOtherNode (u, v, cU, cV)) then
                  [cU, cV]
                else if tot = 1 then
                  let
                    val (b1, b2) =
                      if adx >= ady then
                        (G.pt (#x cV - sgnX * ady, #y cU),
                         G.pt (#x cU + sgnX * ady, #y cV))
                      else
                        (G.pt (#x cU, #y cV - sgnY * adx),
                         G.pt (#x cV, #y cU + sgnY * adx))
                  in
                    if okPoly [cU, b1, cV] then [cU, b1, cV]
                    else if okPoly [cU, b2, cV] then [cU, b2, cV]
                    else
                      let
                        val cands = [0.45 * step, ~0.45 * step, 0.75 * step, ~0.75 * step, 1.1 * step, ~1.1 * step]
                        fun pickDet [] = [cU, b1, cV]
                          | pickDet (d :: ds) =
                              let val pts = doglegDetour d
                              in if okPoly pts then pts else pickDet ds end
                      in
                        pickDet cands
                      end
                  end
                else
                  let
                    val off = (Real.fromInt pIdx - 0.5 * Real.fromInt (tot - 1)) * (0.28 * step)
                  in
                    doglegDetour off
                  end

              val clipped = simplifyCollinearPoints
                (clipPolylineToNodes (#box ngU, #center ngU, #shape ngU,
                                      #box ngV, #center ngV, #shape ngV, rawPts, true))
            in
              {
                edge = origEdge,
                segments = segsFromPoints clipped,
                bendPoints = bendsFromPoints clipped,
                junctionPoints = [],
                srcPort = NONE,
                dstPort = NONE
              }
            end

          val edges = List.map (fn {localSrc, localDst, origEdge} =>
            routeOctilinear (localSrc, localDst, origEdge)) origEdges
          val loopEdges = listMapi (fn (idx, lp) =>
            routeSelfLoop (#origEdge lp, #box (Vector.sub (nodeVec, #localU lp)), idx, step))
            (#selfLoops comp)
          val allEdges = edges @ loopEdges
        in
          {
            nodes = nodeGeoms,
            ports = [],
            edges = allEdges,
            crossingDummyNodes = [],
            crossingPoints = [],
            crossingCount = 0,
            bendCount = List.foldl (fn (eg, a) => a + countEdgeBends eg) 0 allEdges,
            usedPlanar = true
          }
        end
    end

  (* ---- Public entry points ---- *)

  fun layoutWithResult (opts : options) (g : ('n, 'e) Graph.t) : result =
    let
      val nTotal = Graph.nodeCount g
      val mTotal = Graph.edgeCount g
      val () = validateOptions (opts, nTotal, mTotal)
    in
      if nTotal = 0 then
        (case #algorithm opts of
           UpwardPlanar =>
             (case Graph.direction g of
                Graph.Directed => ()
              | _ => failArg "UpwardPlanar requires a Directed graph")
         | _ => ();
         {
           layout = GraphGeom.emptyLayout,
           crossingDummyNodes = [],
           crossingPoints = [],
           crossingCount = 0,
           bendCount = 0,
           componentCount = 0,
           usedPlanar = true
         })
      else
        let
          val {csr, nodeToDense, denseToNode} = Graph.toCsrWithMap (fn _ => 1.0) g
          val edgeListG = Graph.edges g
          val edgeArr = Vector.fromList edgeListG

          val () =
            case #algorithm opts of
              UpwardPlanar =>
                if Graph.direction g = Graph.Undirected then
                  failArg "UpwardPlanar requires a Directed graph"
                else
                  (case GraphTraverse.topoSort (GraphCsr.fullView csr) of
                     GraphTraverse.TopoOrder _ => ()
                   | GraphTraverse.TopoCycle _ =>
                       GraphError.fail (GraphError.NotDag, "UpwardPlanar requires an acyclic directed graph"))
            | _ => ()

          val wcc = GraphTraverse.wcc (GraphCsr.undirectedView (GraphCsr.fullView csr))
          val compCount = #count wcc
          val compVec = #components wcc
          val compOf = #componentOf wcc

          (* Partition edges by component *)
          val compEdgesArr = Array.array (compCount, ([] : {localSrc : int, localDst : int, origEdge : Graph.edge_id} list))
          val compLoopsArr = Array.array (compCount, ([] : {localU : int, origEdge : Graph.edge_id} list))
          val compDirEdgesArr = Array.array (compCount, ([] : {srcD : int, dstD : int} list))

          val compMapArr = Array.tabulate (compCount, fn c =>
            let
              val nodes = Vector.sub (compVec, c)
              val locToOrig = Vector.fromList (List.map (fn d => Vector.sub (denseToNode, d)) nodes)
              val origMap = ref IntMap.empty
              val () = Vector.appi (fn (li, oid) => origMap := IntMap.insert (!origMap, oid, li)) locToOrig
            in
              (nodes, locToOrig, !origMap)
            end)

          val () = Vector.app (fn (eid, info) =>
            let
              val ds = nodeToDense (#src info)
              val dd = nodeToDense (#dst info)
              val c = Vector.sub (compOf, ds)
              val (_, _, origMap) = Array.sub (compMapArr, c)
              val ls = valOf (IntMap.find (origMap, #src info))
              val ld = valOf (IntMap.find (origMap, #dst info))
            in
              if ls = ld then
                Array.update (compLoopsArr, c, {localU = ls, origEdge = eid} :: Array.sub (compLoopsArr, c))
              else
                (Array.update (compEdgesArr, c, {localSrc = ls, localDst = ld, origEdge = eid} :: Array.sub (compEdgesArr, c));
                 Array.update (compDirEdgesArr, c, {srcD = ls, dstD = ld} :: Array.sub (compDirEdgesArr, c)))
            end) edgeArr

          val compResults = List.tabulate (compCount, fn c =>
            let
              val (_, locToOrig, origMap) = Array.sub (compMapArr, c)
              val ln = Vector.length locToOrig
              val cData : comp_data = {
                localN = ln,
                localToOrigNode = locToOrig,
                origNodeToLocal = origMap,
                localSizes = Vector.tabulate (ln, fn i => safeNodeSize (opts, Vector.sub (locToOrig, i))),
                localShapes = Vector.tabulate (ln, fn i => #nodeShape opts (Vector.sub (locToOrig, i))),
                edges = List.rev (Array.sub (compEdgesArr, c)),
                selfLoops = List.rev (Array.sub (compLoopsArr, c))
              }
              val dirEs = List.rev (Array.sub (compDirEdgesArr, c))
            in
              case #algorithm opts of
                OrthoTamassia => layoutOrthoComp (opts, false, cData)
              | OrthoKandinsky => layoutOrthoComp (opts, true, cData)
              | StraightSchnyder => layoutSchnyderComp (opts, cData)
              | StraightFpp => layoutFppComp (opts, cData)
              | StraightTutte => layoutTutteComp (opts, cData)
              | UpwardPlanar => layoutUpwardPlanarComp (opts, cData, dirEs)
              | VisibilityRep => layoutVisibilityComp (opts, cData)
              | SeriesParallel => layoutSeriesParallelComp (opts, cData)
              | OctilinearMetro => layoutMetroComp (opts, cData)
            end)

          val packed = packComponents (Real.max (12.0, #nodesepPt opts), compResults)
          val sortedNodes = ListSort.sort (fn (a : GraphGeom.node_geom, b : GraphGeom.node_geom) =>
            Int.compare (#node a, #node b)) (#nodes packed)
          val sortedEdges = ListSort.sort (fn (a : GraphGeom.edge_geom, b : GraphGeom.edge_geom) =>
            Int.compare (#edge a, #edge b)) (#edges packed)
          val lay = GraphGeom.makeLayout {
            nodes = Vector.fromList sortedNodes,
            ports = Vector.fromList (#ports packed),
            clusters = Vector.fromList [],
            edges = Vector.fromList sortedEdges,
            labels = Vector.fromList []
          }
        in
          {
            layout = lay,
            crossingDummyNodes = #crossingDummyNodes packed,
            crossingPoints = #crossingPoints packed,
            crossingCount = #crossingCount packed,
            bendCount = #bendCount packed,
            componentCount = compCount,
            usedPlanar = #usedPlanar packed
          }
        end
    end

  fun layout (opts : options) (g : ('n, 'e) Graph.t) : GraphGeom.layout =
    #layout (layoutWithResult opts g)
end
