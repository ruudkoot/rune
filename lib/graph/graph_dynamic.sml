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
      fun edgeSimultaneous (srcId, dstId, es, ee, einc) : bool =
        case (IntMap.find (#nodeSpells g, srcId), IntMap.find (#nodeSpells g, dstId)) of
          (SOME ssps, SOME dsps) =>
            List.exists (fn ssp =>
              let
                val a1 = Real.max (w0, Real.max (es, #tStart ssp))
                val b1 = Real.min (w1, Real.min (ee, #tEnd ssp))
                val inc1 =
                  (if Real.== (b1, ee) then einc else true)
                  andalso (if Real.== (b1, #tEnd ssp) then #endInclusive ssp else true)
              in
                (a1 < b1 orelse (inc1 andalso Real.== (a1, b1)))
                andalso List.exists (fn dsp =>
                  let
                    val a = Real.max (a1, #tStart dsp)
                    val b = Real.min (b1, #tEnd dsp)
                    val bothInc =
                      (if Real.== (b, b1) then inc1 else true)
                      andalso (if Real.== (b, #tEnd dsp) then #endInclusive dsp else true)
                  in
                    a < b orelse (bothInc andalso Real.== (a, b))
                  end) dsps
              end) ssps
        | _ => false
    in
      IntMap.foldli (fn (_, sps, acc) =>
        let
          val match = List.foldl (fn (sp, found) =>
            if overlapsWindow (#tStart sp, #tEnd sp, #endInclusive sp, w0, w1)
               andalso edgeSimultaneous (#src sp, #dst sp, #tStart sp, #tEnd sp, #endInclusive sp)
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

      (* Merge overlapping or touching spells per node into sorted disjoint continuous active spells. *)
      fun mergeNodeSpells (sps : 'n node_spell list) : {tStart : real, tEnd : real, endInclusive : bool} vector =
        case sps of
          [] => Vector.fromList []
        | _ =>
            let
              val arr = Array.fromList sps
              val () = ArraySort.sort (fn (a, b) =>
                case Real.compare (#tStart a, #tStart b) of
                  EQUAL => Real.compare (#tEnd a, #tEnd b)
                | ord => ord) arr
              val len = Array.length arr
              val first = Array.sub (arr, 0)
              fun loop (i, curS, curE, curInc, acc) =
                if i >= len then
                  Vector.fromList (List.rev ({tStart = curS, tEnd = curE, endInclusive = curInc} :: acc))
                else
                  let
                    val sp = Array.sub (arr, i)
                    val s = #tStart sp
                    val e = #tEnd sp
                    val inc = #endInclusive sp
                  in
                    if s <= curE then
                      let
                        val (e', inc') =
                          if e > curE then (e, inc)
                          else if e < curE then (curE, curInc)
                          else (curE, curInc orelse inc)
                      in
                        loop (i + 1, curS, e', inc', acc)
                      end
                    else
                      loop (i + 1, s, e, inc,
                        {tStart = curS, tEnd = curE, endInclusive = curInc} :: acc)
                  end
            in
              loop (1, #tStart first, #tEnd first, #endInclusive first, [])
            end

      val totalStatesRef = ref 0
      val nodeStateInfo : (int * {tStart : real, tEnd : real, endInclusive : bool} vector) IntMap.map =
        IntMap.map (fn sps =>
          let
            val mv = mergeNodeSpells sps
            val base = !totalStatesRef
          in
            totalStatesRef := base + Vector.length mv;
            (base, mv)
          end) (#nodeSpells g)
      val totalStates = !totalStatesRef
      val stateNode = Array.array (totalStates, 0)
      val stateSpell = Array.array (totalStates, {tStart = 0.0, tEnd = 0.0, endInclusive = false})
      val () = IntMap.appi (fn (u, (base, mv)) =>
        Vector.appi (fn (idx, sp) =>
          (Array.update (stateNode, base + idx, u);
           Array.update (stateSpell, base + idx, sp))) mv) nodeStateInfo

      val (srcBase, srcSpells) =
        case IntMap.find (nodeStateInfo, src) of
          SOME x => x
        | NONE => (0, Vector.fromList [])
      val srcSeeds =
        let
          val len = Vector.length srcSpells
          fun collect (idx, acc) =
            if idx >= len then List.rev acc
            else
              let
                val sp = Vector.sub (srcSpells, idx)
                val tCand = Real.max (tStart, #tStart sp)
              in
                if tCand <= tEnd andalso activeAt (#tStart sp, #tEnd sp, #endInclusive sp, tCand) then
                  collect (idx + 1, (tCand, srcBase + idx) :: acc)
                else collect (idx + 1, acc)
              end
        in
          collect (0, [])
        end
    in
      case srcSeeds of
        [] => NONE
      | (t0, _) :: _ =>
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
              val pq = PriorityQueue.new (fn ((t1, s1), (t2, s2)) =>
                case Real.compare (t1, t2) of
                  EQUAL => Int.compare (s1, s2)
                | ord => ord)
              val bestArr = Array.array (totalStates, Real.posInf)
              val predArr : (int * edge_id * real * real) option array = Array.array (totalStates, NONE)
              val () = List.app (fn (tSeed, sid) =>
                (Array.update (bestArr, sid, tSeed);
                 PriorityQueue.push (pq, (tSeed, sid)))) srcSeeds
              fun dijkstra () =
                case PriorityQueue.pop pq of
                  NONE => NONE
                | SOME (tU, sidU) =>
                    if tU > Array.sub (bestArr, sidU) then dijkstra ()
                    else
                      let val u = Array.sub (stateNode, sidU)
                      in
                        if u = dst then SOME (tU, sidU)
                        else
                          let
                            val usp = Array.sub (stateSpell, sidU)
                            val nbrs = case IntMap.find (!adjMap, u) of SOME xs => xs | NONE => []
                            val () = List.app (fn (v, sp) =>
                              let
                                val dt = travelTime (#data sp)
                                val () =
                                  if not (Real.isFinite dt) orelse dt < 0.0 then
                                    GraphError.fail (GraphError.InvalidArgument, "negative or non-finite travelTime")
                                  else ()
                                val eStart = #tStart sp
                                val eEnd = #tEnd sp
                                val eInc = #endInclusive sp
                                val minDep = Real.max (tU, Real.max (#tStart usp, eStart))
                              in
                                if minDep <= tEnd
                                   andalso activeAt (#tStart usp, #tEnd usp, #endInclusive usp, minDep)
                                   andalso activeAt (eStart, eEnd, eInc, minDep)
                                then
                                  case IntMap.find (nodeStateInfo, v) of
                                    NONE => ()
                                  | SOME (vBase, vSpells) =>
                                      let
                                        val vLen = Vector.length vSpells
                                        fun tryV idx =
                                          if idx >= vLen then ()
                                          else
                                            let
                                              val vsp = Vector.sub (vSpells, idx)
                                              val vStart = #tStart vsp
                                              val dep0 = Real.max (minDep, vStart - dt)
                                              val dep =
                                                let val arr0 = dep0 + dt
                                                in
                                                  if arr0 < vStart then
                                                    let
                                                      val diff = vStart - arr0
                                                      val d1 = dep0 + diff
                                                    in
                                                      if d1 + dt < vStart then dep0 + 2.0 * diff else d1
                                                    end
                                                  else dep0
                                                end
                                              val arr = dep + dt
                                            in
                                              if dep >= minDep
                                                 andalso arr <= tEnd
                                                 andalso activeAt (#tStart usp, #tEnd usp, #endInclusive usp, dep)
                                                 andalso activeAt (eStart, eEnd, eInc, dep)
                                                 andalso activeAt (vStart, #tEnd vsp, #endInclusive vsp, arr)
                                              then
                                                let val sidV = vBase + idx
                                                in
                                                  if arr < Array.sub (bestArr, sidV) then
                                                    (Array.update (bestArr, sidV, arr);
                                                     Array.update (predArr, sidV, SOME (sidU, #id sp, dep, arr));
                                                     PriorityQueue.push (pq, (arr, sidV)))
                                                  else ()
                                                end
                                              else ();
                                              tryV (idx + 1)
                                            end
                                      in
                                        tryV 0
                                      end
                                else ()
                              end) nbrs
                          in
                            dijkstra ()
                          end
                      end
              fun buildHops (curSid, acc) =
                case Array.sub (predArr, curSid) of
                  NONE => acc
                | SOME (pSid, eid, dep, arr) =>
                    buildHops (pSid, (Array.sub (stateNode, curSid), eid, dep, arr) :: acc)
            in
              case dijkstra () of
                NONE => NONE
              | SOME (arrDst, sidDst) => SOME {arrivalTime = arrDst, hops = buildHops (sidDst, [])}
            end
    end
end
