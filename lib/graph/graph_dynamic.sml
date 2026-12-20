(* Temporal evolving graphs over time intervals and event streams.

   Implements: GRAPH_DYNAMIC *)
structure GraphDynamic :> GRAPH_DYNAMIC =
struct
  type node_id = int
  type edge_id = int
  type interval = {tStart : real, tEnd : real}

  datatype ('n, 'e) event =
      AddNode of {time : real, id : node_id, data : 'n}
    | DelNode of {time : real, id : node_id}
    | AddEdge of {time : real, id : edge_id, src : node_id, dst : node_id, data : 'e, directed : bool}
    | DelEdge of {time : real, id : edge_id}
    | SetWeight of {time : real, id : edge_id, data : 'e}

  type 'n node_spell = {
    data : 'n,
    tStart : real,
    tEnd : real,
    endInclusive : bool
  }

  type 'e edge_spell = {
    id : edge_id,
    src : node_id,
    dst : node_id,
    data : 'e,
    directed : bool,
    tStart : real,
    tEnd : real,
    endInclusive : bool
  }

  type ('n, 'e) t = {
    dir : GraphCsr.direction,
    nodeSpells : ('n node_spell list) IntMap.map,
    edgeSpells : ('e edge_spell list) IntMap.map,
    recordedEvents : ('n, 'e) event list,
    intervalSpecs : {
      nodes : {id : node_id, data : 'n, intervals : interval list} list,
      edges : {id : edge_id, src : node_id, dst : node_id, data : 'e, directed : bool, intervals : interval list} list
    }
  }

  fun checkNotNan (x : real, what : string) =
    if Real.isNan x then
      GraphError.fail (GraphError.InvalidArgument, what ^ " must not be NaN")
    else ()

  fun checkFiniteTime (x : real, what : string) =
    if not (Real.isFinite x) then
      GraphError.fail (GraphError.InvalidArgument, what ^ " must be finite")
    else ()

  fun checkDirection (dir : GraphCsr.direction, directed : bool) =
    case dir of
      GraphCsr.Directed =>
        if directed then ()
        else GraphError.fail (GraphError.InvalidArgument, "undirected edge in Directed temporal graph")
    | GraphCsr.Undirected =>
        if not directed then ()
        else GraphError.fail (GraphError.InvalidArgument, "directed edge in Undirected temporal graph")
    | GraphCsr.Mixed => ()

  fun empty (dir : GraphCsr.direction) : ('n, 'e) t =
    {
      dir = dir,
      nodeSpells = IntMap.empty,
      edgeSpells = IntMap.empty,
      recordedEvents = [],
      intervalSpecs = {nodes = [], edges = []}
    }

  fun eventTime (AddNode {time, ...}) = time
    | eventTime (DelNode {time, ...}) = time
    | eventTime (AddEdge {time, ...}) = time
    | eventTime (DelEdge {time, ...}) = time
    | eventTime (SetWeight {time, ...}) = time

  fun validateEvent (dir : GraphCsr.direction, ev : ('n, 'e) event) =
    case ev of
      AddNode {time, id, ...} =>
        (checkFiniteTime (time, "event time");
         if id < 0 then GraphError.fail (GraphError.InvalidNode, "negative node id") else ())
    | DelNode {time, id} =>
        (checkFiniteTime (time, "event time");
         if id < 0 then GraphError.fail (GraphError.InvalidNode, "negative node id") else ())
    | AddEdge {time, id, src, dst, directed, ...} =>
        (checkFiniteTime (time, "event time");
         if id < 0 then GraphError.fail (GraphError.InvalidEdge, "negative edge id")
         else if src < 0 orelse dst < 0 then GraphError.fail (GraphError.InvalidNode, "negative endpoint id")
         else checkDirection (dir, directed))
    | DelEdge {time, id} =>
        (checkFiniteTime (time, "event time");
         if id < 0 then GraphError.fail (GraphError.InvalidEdge, "negative edge id") else ())
    | SetWeight {time, id, ...} =>
        (checkFiniteTime (time, "event time");
         if id < 0 then GraphError.fail (GraphError.InvalidEdge, "negative edge id") else ())

  fun compileAll (dir : GraphCsr.direction,
                  ivSpecs : {
                    nodes : {id : node_id, data : 'n, intervals : interval list} list,
                    edges : {id : edge_id, src : node_id, dst : node_id, data : 'e, directed : bool, intervals : interval list} list
                  },
                  evs : ('n, 'e) event list) : ('n, 'e) t =
    let
      val nMap0 : ('n node_spell list) IntMap.map ref = ref IntMap.empty
      val eMap0 : ('e edge_spell list) IntMap.map ref = ref IntMap.empty
      fun appendNodeSpell (id, sp) =
        let val cur = case IntMap.find (!nMap0, id) of SOME xs => xs | NONE => []
        in nMap0 := IntMap.insert (!nMap0, id, sp :: cur) end
      fun appendEdgeSpell (id, sp) =
        let val cur = case IntMap.find (!eMap0, id) of SOME xs => xs | NONE => []
        in eMap0 := IntMap.insert (!eMap0, id, sp :: cur) end
      val () = List.app (fn {id, data, intervals} =>
        (if id < 0 then GraphError.fail (GraphError.InvalidNode, "negative node id") else ();
         List.app (fn {tStart, tEnd} =>
           (checkNotNan (tStart, "tStart");
            checkNotNan (tEnd, "tEnd");
            if tStart > tEnd then
              GraphError.fail (GraphError.InvalidArgument, "interval tStart > tEnd")
            else
              appendNodeSpell (id, {data = data, tStart = tStart, tEnd = tEnd, endInclusive = true})))
           intervals)) (#nodes ivSpecs)
      val () = List.app (fn {id, src, dst, data, directed, intervals} =>
        (if id < 0 then GraphError.fail (GraphError.InvalidEdge, "negative edge id")
         else if src < 0 orelse dst < 0 then GraphError.fail (GraphError.InvalidNode, "negative endpoint id")
         else checkDirection (dir, directed);
         List.app (fn {tStart, tEnd} =>
           (checkNotNan (tStart, "tStart");
            checkNotNan (tEnd, "tEnd");
            if tStart > tEnd then
              GraphError.fail (GraphError.InvalidArgument, "interval tStart > tEnd")
            else
              appendEdgeSpell (id, {
                id = id, src = src, dst = dst, data = data, directed = directed,
                tStart = tStart, tEnd = tEnd, endInclusive = true
              }))) intervals)) (#edges ivSpecs)
      (* Validate and stably sort events by timestamp. *)
      val indexed = List.tabulate (List.length evs, fn _ => 0)
      val _ = indexed
      fun tagEvents ([], _, acc) = List.rev acc
        | tagEvents (e :: rest, i, acc) =
            (validateEvent (dir, e);
             tagEvents (rest, i + 1, (eventTime e, i, e) :: acc))
      val taggedArr = Array.fromList (tagEvents (evs, 0, []))
      val () = ArraySort.sort (fn ((t1, i1, _), (t2, i2, _)) =>
        case Real.compare (t1, t2) of
          EQUAL => Int.compare (i1, i2)
        | ord => ord) taggedArr
      val sortedEvs = List.tabulate (Array.length taggedArr, fn i => #3 (Array.sub (taggedArr, i)))
      val openNodes : {data : 'n, tStart : real} IntMap.map ref = ref IntMap.empty
      val openEdges : {src : node_id, dst : node_id, data : 'e, directed : bool, tStart : real} IntMap.map ref = ref IntMap.empty
      fun closeNode (id, tEnd) =
        case IntMap.find (!openNodes, id) of
          NONE => ()
        | SOME {data, tStart} =>
            (openNodes := IntMap.remove (!openNodes, id);
             if tStart < tEnd then
               appendNodeSpell (id, {data = data, tStart = tStart, tEnd = tEnd, endInclusive = false})
             else ())
      fun closeEdge (id, tEnd) =
        case IntMap.find (!openEdges, id) of
          NONE => ()
        | SOME {src, dst, data, directed, tStart} =>
            (openEdges := IntMap.remove (!openEdges, id);
             if tStart < tEnd then
               appendEdgeSpell (id, {
                 id = id, src = src, dst = dst, data = data, directed = directed,
                 tStart = tStart, tEnd = tEnd, endInclusive = false
               })
             else ())
      val () = List.app (fn ev =>
        case ev of
          AddNode {time, id, data} =>
            (closeNode (id, time);
             openNodes := IntMap.insert (!openNodes, id, {data = data, tStart = time}))
        | DelNode {time, id} => closeNode (id, time)
        | AddEdge {time, id, src, dst, data, directed} =>
            (closeEdge (id, time);
             openEdges := IntMap.insert (!openEdges, id, {
               src = src, dst = dst, data = data, directed = directed, tStart = time
             }))
        | DelEdge {time, id} => closeEdge (id, time)
        | SetWeight {time, id, data} =>
            (case IntMap.find (!openEdges, id) of
               NONE => ()
             | SOME {src, dst, directed, tStart, ...} =>
                 (closeEdge (id, time);
                  openEdges := IntMap.insert (!openEdges, id, {
                    src = src, dst = dst, data = data, directed = directed, tStart = time
                  })))) sortedEvs
      val () = IntMap.appi (fn (id, {data, tStart}) =>
        appendNodeSpell (id, {data = data, tStart = tStart, tEnd = Real.posInf, endInclusive = true}))
        (!openNodes)
      val () = IntMap.appi (fn (id, {src, dst, data, directed, tStart}) =>
        appendEdgeSpell (id, {
          id = id, src = src, dst = dst, data = data, directed = directed,
          tStart = tStart, tEnd = Real.posInf, endInclusive = true
        })) (!openEdges)
      val nMap = IntMap.map List.rev (!nMap0)
      val eMap = IntMap.map List.rev (!eMap0)
    in
      {
        dir = dir,
        nodeSpells = nMap,
        edgeSpells = eMap,
        recordedEvents = sortedEvs,
        intervalSpecs = ivSpecs
      }
    end

  fun fromIntervals dir spec = compileAll (dir, spec, [])
  fun fromEvents (dir, evs) = compileAll (dir, {nodes = [], edges = []}, evs)
  fun applyEvents (evs, g : ('n, 'e) t) =
    compileAll (#dir g, #intervalSpecs g, #recordedEvents g @ evs)

  fun direction (g : ('n, 'e) t) = #dir g
  fun events (g : ('n, 'e) t) = #recordedEvents g

  fun timeBounds (g : ('n, 'e) t) : (real * real) option =
    let
      val loRef = ref NONE : real option ref
      val hiRef = ref NONE : real option ref
      fun upd t =
        if Real.isFinite t then
          (loRef := (case !loRef of NONE => SOME t | SOME m => SOME (Real.min (m, t)));
           hiRef := (case !hiRef of NONE => SOME t | SOME m => SOME (Real.max (m, t))))
        else ()
      val () = IntMap.app (fn sps =>
        List.app (fn sp => (upd (#tStart sp); upd (#tEnd sp))) sps) (#nodeSpells g)
      val () = IntMap.app (fn sps =>
        List.app (fn sp => (upd (#tStart sp); upd (#tEnd sp))) sps) (#edgeSpells g)
    in
      case (!loRef, !hiRef) of
        (SOME a, SOME b) => SOME (a, b)
      | _ => NONE
    end

  fun activeAt (tStart : real, tEnd : real, endInc : bool, t : real) : bool =
    t >= tStart andalso (if endInc then t <= tEnd else t < tEnd)

  fun overlapsWindow (tStart : real, tEnd : real, endInc : bool, w0 : real, w1 : real) : bool =
    tStart <= w1 andalso (if endInc then tEnd >= w0 else tEnd > w0)

  fun snapshotAt (t : real) (g : ('n, 'e) t) : ('n, 'e) Graph.t =
    let
      val () = checkNotNan (t, "snapshot time")
      val g0 = Graph.empty (#dir g)
      val g1 = IntMap.foldli (fn (id, sps, acc) =>
        let
          val match = List.foldl (fn (sp, found) =>
            if activeAt (#tStart sp, #tEnd sp, #endInclusive sp, t) then SOME (#data sp) else found)
            NONE sps
        in
          case match of
            NONE => acc
          | SOME d => Graph.addNodeWithId (acc, id, d)
        end) g0 (#nodeSpells g)
    in
      IntMap.foldli (fn (_, sps, acc) =>
        let
          val match = List.foldl (fn (sp, found) =>
            if activeAt (#tStart sp, #tEnd sp, #endInclusive sp, t) then SOME sp else found)
            NONE sps
        in
          case match of
            NONE => acc
          | SOME sp =>
              if Graph.hasNode (acc, #src sp) andalso Graph.hasNode (acc, #dst sp) then
                #1 (if #directed sp then
                      Graph.addDirectedEdge (acc, {src = #src sp, dst = #dst sp, data = #data sp})
                    else
                      Graph.addUndirectedEdge (acc, {src = #src sp, dst = #dst sp, data = #data sp}))
              else acc
        end) g1 (#edgeSpells g)
    end

  fun window (w0 : real, w1 : real) (g : ('n, 'e) t) : ('n, 'e) Graph.t =
    let
      val () = checkNotNan (w0, "window start")
      val () = checkNotNan (w1, "window end")
      val () =
        if w0 > w1 then GraphError.fail (GraphError.InvalidArgument, "window start > window end")
        else ()
      val g0 = Graph.empty (#dir g)
      val g1 = IntMap.foldli (fn (id, sps, acc) =>
        let
          val match = List.foldl (fn (sp, found) =>
            if overlapsWindow (#tStart sp, #tEnd sp, #endInclusive sp, w0, w1) then SOME (#data sp) else found)
            NONE sps
        in
          case match of
            NONE => acc
          | SOME d => Graph.addNodeWithId (acc, id, d)
        end) g0 (#nodeSpells g)
      fun endpointSimultaneous (nodeId, es, ee, einc) : bool =
        case IntMap.find (#nodeSpells g, nodeId) of
          NONE => false
        | SOME nsps =>
            List.exists (fn nsp =>
              let
                val a = Real.max (w0, Real.max (es, #tStart nsp))
                val b = Real.min (w1, Real.min (ee, #tEnd nsp))
                val bothInc =
                  (if Real.== (b, ee) then einc else true)
                  andalso (if Real.== (b, #tEnd nsp) then #endInclusive nsp else true)
              in
                a < b orelse (bothInc andalso Real.== (a, b))
              end) nsps
    in
      IntMap.foldli (fn (_, sps, acc) =>
        let
          val match = List.foldl (fn (sp, found) =>
            if overlapsWindow (#tStart sp, #tEnd sp, #endInclusive sp, w0, w1)
               andalso endpointSimultaneous (#src sp, #tStart sp, #tEnd sp, #endInclusive sp)
               andalso endpointSimultaneous (#dst sp, #tStart sp, #tEnd sp, #endInclusive sp)
            then SOME sp
            else found) NONE sps
        in
          case match of
            NONE => acc
          | SOME sp =>
              if Graph.hasNode (acc, #src sp) andalso Graph.hasNode (acc, #dst sp) then
                #1 (if #directed sp then
                      Graph.addDirectedEdge (acc, {src = #src sp, dst = #dst sp, data = #data sp})
                    else
                      Graph.addUndirectedEdge (acc, {src = #src sp, dst = #dst sp, data = #data sp}))
              else acc
        end) g1 (#edgeSpells g)
    end

  fun temporalShortestPath {graph = g : ('n, 'e) t, src, dst, tStart, tEnd, travelTime} =
    let
      val () = checkNotNan (tStart, "tStart")
      val () = checkNotNan (tEnd, "tEnd")
      val () =
        if tStart > tEnd then
          GraphError.fail (GraphError.InvalidArgument, "tStart > tEnd")
        else ()
      val () =
        if not (IntMap.member (#nodeSpells g, src)) then
          GraphError.fail (GraphError.InvalidNode, "missing source node " ^ Int.toString src)
        else if not (IntMap.member (#nodeSpells g, dst)) then
          GraphError.fail (GraphError.InvalidNode, "missing destination node " ^ Int.toString dst)
        else ()
      fun earliestActiveIn (u : node_id, tMin : real) : real option =
        case IntMap.find (#nodeSpells g, u) of
          NONE => NONE
        | SOME sps =>
            List.foldl (fn (sp, best) =>
              if not (overlapsWindow (#tStart sp, #tEnd sp, #endInclusive sp, tMin, tEnd)) then best
              else
                let val tCand = Real.max (tMin, #tStart sp)
                in
                  if activeAt (#tStart sp, #tEnd sp, #endInclusive sp, tCand) andalso tCand <= tEnd then
                    case best of
                      NONE => SOME tCand
                    | SOME b => SOME (Real.min (b, tCand))
                  else best
                end) NONE sps
      fun isNodeActiveAt (u : node_id, t : real) : bool =
        case IntMap.find (#nodeSpells g, u) of
          NONE => false
        | SOME sps => List.exists (fn sp => activeAt (#tStart sp, #tEnd sp, #endInclusive sp, t)) sps
    in
      case earliestActiveIn (src, tStart) of
        NONE => NONE
      | SOME t0 =>
          if src = dst then SOME {arrivalTime = t0, hops = []}
          else
            let
              val adjMap : (node_id * 'e edge_spell) list IntMap.map ref = ref IntMap.empty
              fun addAdj (u, nbr, sp) =
                let val cur = case IntMap.find (!adjMap, u) of SOME xs => xs | NONE => []
                in adjMap := IntMap.insert (!adjMap, u, (nbr, sp) :: cur) end
              val () = IntMap.app (fn sps =>
                List.app (fn sp =>
                  (addAdj (#src sp, #dst sp, sp);
                   if not (#directed sp) andalso #src sp <> #dst sp then
                     addAdj (#dst sp, #src sp, sp)
                   else ())) sps) (#edgeSpells g)
              val pq = PriorityQueue.new (fn ((t1, u1), (t2, u2)) =>
                case Real.compare (t1, t2) of
                  EQUAL => Int.compare (u1, u2)
                | ord => ord)
              val bestArr : real IntMap.map ref = ref (IntMap.singleton (src, t0))
              val predMap : (node_id * edge_id * real * real) IntMap.map ref = ref IntMap.empty
              val () = PriorityQueue.push (pq, (t0, src))
              fun earliestDepart (u : node_id, tReady : real, sp : 'e edge_spell) : real option =
                let
                  val uSpells = case IntMap.find (#nodeSpells g, u) of SOME xs => xs | NONE => []
                  val eStart = #tStart sp
                  val eEnd = #tEnd sp
                  val eInc = #endInclusive sp
                in
                  List.foldl (fn (usp, bestDep) =>
                    let
                      val dep = Real.max (tReady, Real.max (#tStart usp, eStart))
                    in
                      if dep <= tEnd
                         andalso activeAt (#tStart usp, #tEnd usp, #endInclusive usp, dep)
                         andalso activeAt (eStart, eEnd, eInc, dep)
                      then
                        case bestDep of
                          NONE => SOME dep
                        | SOME bd => SOME (Real.min (bd, dep))
                      else bestDep
                    end) NONE uSpells
                end
              fun dijkstra () =
                case PriorityQueue.pop pq of
                  NONE => NONE
                | SOME (tU, u) =>
                    let
                      val knownU = case IntMap.find (!bestArr, u) of SOME x => x | NONE => Real.posInf
                    in
                      if tU > knownU then dijkstra ()
                      else if u = dst then SOME tU
                      else
                        let
                          val nbrs = case IntMap.find (!adjMap, u) of SOME xs => xs | NONE => []
                          val () = List.app (fn (v, sp) =>
                            let
                              val dt = travelTime (#data sp)
                              val () =
                                if not (Real.isFinite dt) orelse dt < 0.0 then
                                  GraphError.fail (GraphError.InvalidArgument, "negative or non-finite travelTime")
                                else ()
                            in
                              case earliestDepart (u, tU, sp) of
                                NONE => ()
                              | SOME dep =>
                                  let val arr = dep + dt
                                  in
                                    if arr <= tEnd andalso isNodeActiveAt (v, arr) then
                                      let
                                        val prevV = case IntMap.find (!bestArr, v) of SOME x => x | NONE => Real.posInf
                                      in
                                        if arr < prevV then
                                          (bestArr := IntMap.insert (!bestArr, v, arr);
                                           predMap := IntMap.insert (!predMap, v, (u, #id sp, dep, arr));
                                           PriorityQueue.push (pq, (arr, v)))
                                        else ()
                                      end
                                    else ()
                                  end
                            end) nbrs
                        in
                          dijkstra ()
                        end
                    end
              fun buildHops (cur, acc) =
                if cur = src then acc
                else
                  case IntMap.find (!predMap, cur) of
                    NONE => acc
                  | SOME (p, eid, dep, arr) => buildHops (p, (cur, eid, dep, arr) :: acc)
            in
              case dijkstra () of
                NONE => NONE
              | SOME arrDst => SOME {arrivalTime = arrDst, hops = buildHops (dst, [])}
            end
    end
end
