(* Newson & Krumm (2009) Hidden Markov Model (HMM) Viterbi GPS map-matching
   for noisy GPX traces and coordinate sequences over `GeoNetwork`
   (docs/plans/lib/gis.md, M16).

   Implements: GEO_MAP_MATCH *)
structure GeoMapMatch :> GEO_MAP_MATCH =
struct
  structure G = GeoGeom
  structure E = GisError
  structure GD = Geodesy
  structure GN = GeoNetwork
  structure C = GraphCsr

  type match_options = {
    sigmaZMeters : real,
    betaMeters : real,
    candidateRadiusMeters : real,
    maxCandidates : int,
    breakOnUnreachable : bool,
    respectTurnRestrictions : bool
  }

  type matched_point = {
    obsIndex : int,
    rawCoord : G.coord,
    snappedCoord : G.coord,
    edge : GN.edge_id,
    fraction : real,
    distMeters : real
  }

  type matched_segment = {
    startIndex : int,
    endIndex : int,
    points : matched_point list,
    edges : GN.edge_id list,
    nodes : GN.node_id list,
    geom : G.t,
    distanceMeters : real,
    logProbability : real
  }

  type match_result = {
    segments : matched_segment list,
    unmatchedIndices : int list,
    totalDistanceMeters : real,
    logProbability : real
  }

  val defaultOptions : match_options = {
    sigmaZMeters = 4.07,
    betaMeters = 6.0,
    candidateRadiusMeters = 50.0,
    maxCandidates = 16,
    breakOnUnreachable = true,
    respectTurnRestrictions = true
  }

  fun validateOptions (opts : match_options) : unit =
    if not (Real.isFinite (#sigmaZMeters opts)) orelse #sigmaZMeters opts <= 0.0 then
      E.fail (E.InvalidGeometry, "sigmaZMeters must be positive and finite")
    else if not (Real.isFinite (#betaMeters opts)) orelse #betaMeters opts <= 0.0 then
      E.fail (E.InvalidGeometry, "betaMeters must be positive and finite")
    else if not (Real.isFinite (#candidateRadiusMeters opts)) orelse #candidateRadiusMeters opts < 0.0 then
      E.fail (E.InvalidGeometry, "candidateRadiusMeters must be non-negative and finite")
    else if #maxCandidates opts <= 0 then
      E.fail (E.InvalidGeometry, "maxCandidates must be positive")
    else ()

  fun haversinePair (a : G.coord, b : G.coord) : real =
    GD.haversine {lat1Deg = #y a, lon1Deg = #x a, lat2Deg = #y b, lon2Deg = #x b}

  fun logEmit (sigmaZ : real, distMeters : real) : real =
    let
      val z = distMeters / sigmaZ
      val normConst = 0.5 * Math.ln (2.0 * Math.pi) + Math.ln sigmaZ
    in
      ~normConst - 0.5 * z * z
    end

  fun logTrans (beta : real, dGc : real, dRoute : real) : real =
    let
      val diff = Real.abs (dGc - dRoute)
    in
      ~(Math.ln beta) - diff / beta
    end

  fun edgeCoords (net : GN.t, eid : GN.edge_id) : G.coord vector =
    case #geom (GN.edgeGeom (net, eid)) of
      G.LineString cs => cs
    | _ => Vector.fromList []

  fun sliceCoords (cs : G.coord vector, fStart : real, fEnd : real) : G.coord vector =
    let
      val n = Vector.length cs
    in
      if n <= 1 then cs
      else
        let
          val fs = Real.max (0.0, Real.min (1.0, fStart))
          val fe = Real.max (fs, Real.min (1.0, fEnd))
          val segLens = Array.array (n - 1, 0.0)
          val totalRef = ref 0.0
          val () =
            let
              fun loop i =
                if i + 1 >= n then ()
                else
                  let val l = haversinePair (Vector.sub (cs, i), Vector.sub (cs, i + 1))
                  in Array.update (segLens, i, l); totalRef := !totalRef + l; loop (i + 1) end
            in loop 0 end
          val total = !totalRef
        in
          if total <= 1.0e~12 then Vector.fromList [Vector.sub (cs, 0), Vector.sub (cs, n - 1)]
          else
            let
              val sDist = fs * total
              val eDist = fe * total
              fun interpAt d =
                let
                  fun walk (i, acc) =
                    if i + 1 >= n then Vector.sub (cs, n - 1)
                    else
                      let
                        val sl = Array.sub (segLens, i)
                        val nextAcc = acc + sl
                      in
                        if d <= nextAcc orelse i + 2 >= n then
                          let
                            val t = if sl <= 1.0e~12 then 0.0 else Real.max (0.0, Real.min (1.0, (d - acc) / sl))
                            val a = Vector.sub (cs, i)
                            val b = Vector.sub (cs, i + 1)
                          in
                            G.xy (#x a + t * (#x b - #x a), #y a + t * (#y b - #y a))
                          end
                        else walk (i + 1, nextAcc)
                      end
                in walk (0, 0.0) end
              val pStart = interpAt sDist
              val pEnd = interpAt eDist
              val out = DynArray.new (n, pStart)
              val () = DynArray.push (out, pStart)
              fun addMid (i, acc) =
                if i + 1 >= n then ()
                else
                  let val nextAcc = acc + Array.sub (segLens, i)
                  in
                    if nextAcc > sDist + 1.0e~9 andalso nextAcc < eDist - 1.0e~9 then
                      DynArray.push (out, Vector.sub (cs, i + 1))
                    else ();
                    addMid (i + 1, nextAcc)
                  end
              val () = addMid (0, 0.0)
              val () = DynArray.push (out, pEnd)
            in
              DynArray.toVector out
            end
        end
    end

  fun coordEq (a : G.coord, b : G.coord) : bool =
    Real.abs (#x a - #x b) <= 1.0e~12 andalso Real.abs (#y a - #y b) <= 1.0e~12

  fun mergeCoordSlices (slices : G.coord vector list) : G.t =
    let
      val out = DynArray.new (32, G.xy (0.0, 0.0))
      val () = List.app (fn v =>
        Vector.app (fn c =>
          if DynArray.isEmpty out then DynArray.push (out, c)
          else
            let val last = DynArray.sub (out, DynArray.length out - 1)
            in if coordEq (last, c) then () else DynArray.push (out, c) end) v) slices
      val finalVec =
        if DynArray.length out = 1 then
          let val c = DynArray.sub (out, 0)
          in Vector.fromList [c, c] end
        else DynArray.toVector out
    in
      G.withSrid (SOME 4326) (G.lineString finalVec)
    end

  type step_state = {
    obsIdx : int,
    rawCoord : G.coord,
    cands : GN.snap_result vector,
    scores : real array,
    prevIdx : int array,
    connEdges : GN.edge_id list array
  }

  fun takeUpTo (k : int, xs : 'a list) : 'a list =
    if k <= 0 then []
    else
      case xs of
        [] => []
      | x :: rest => x :: takeUpTo (k - 1, rest)

  fun buildSegment (net : GN.t, chain : (int * step_state) list, logProb : real) : matched_segment =
    let
      val chosen = List.map (fn (ci, st) =>
        (st, ci, Vector.sub (#cands st, ci))) chain
      val pts = List.map (fn (st, _, sr) => {
        obsIndex = #obsIdx st,
        rawCoord = #rawCoord st,
        snappedCoord = #coord sr,
        edge = #edge sr,
        fraction = #fraction sr,
        distMeters = #distMeters sr
      }) chosen

      val fullEdgesDyn = DynArray.new (32, 0)
      fun pushUniqueEdge e =
        if DynArray.isEmpty fullEdgesDyn then DynArray.push (fullEdgesDyn, e)
        else if DynArray.sub (fullEdgesDyn, DynArray.length fullEdgesDyn - 1) = e then ()
        else DynArray.push (fullEdgesDyn, e)

      val slicesRef = ref ([] : G.coord vector list)
      val distSumRef = ref 0.0

      fun walkChain [] = ()
        | walkChain [(_, _, sr)] =
            (pushUniqueEdge (#edge sr);
             slicesRef := Vector.fromList [#coord sr, #coord sr] :: !slicesRef)
        | walkChain ((_, _, sr0) :: rest) =
            let
              fun step (prevSr : GN.snap_result, prevFrac : real, items) =
                case items of
                  [] => ()
                | (st, ci, curSr) :: tail =>
                    let
                      val ePrev = #edge prevSr
                      val eCur = #edge curSr
                      val conn = Array.sub (#connEdges st, ci)
                    in
                      if ePrev = eCur andalso List.null conn then
                        let
                          val fEnd = Real.max (prevFrac, #fraction curSr)
                          val len = GN.edgeLengthMeters (net, ePrev)
                          val sl = sliceCoords (edgeCoords (net, ePrev), prevFrac, fEnd)
                        in
                          pushUniqueEdge ePrev;
                          distSumRef := !distSumRef + (fEnd - prevFrac) * len;
                          slicesRef := sl :: !slicesRef;
                          step (curSr, fEnd, tail)
                        end
                      else if List.null conn andalso
                              #dst (GN.edgeInfo (net, ePrev)) <> #src (GN.edgeInfo (net, eCur)) then
                        (* Disconnected jump bridged when breakOnUnreachable = false. *)
                        let
                          val fCur = #fraction curSr
                        in
                          pushUniqueEdge ePrev;
                          pushUniqueEdge eCur;
                          distSumRef := !distSumRef + haversinePair (#coord prevSr, #coord curSr);
                          slicesRef := Vector.fromList [#coord prevSr, #coord curSr] :: !slicesRef;
                          step (curSr, fCur, tail)
                        end
                      else
                        let
                          val slPrev = sliceCoords (edgeCoords (net, ePrev), prevFrac, 1.0)
                          val lenPrev = GN.edgeLengthMeters (net, ePrev)
                          val () = pushUniqueEdge ePrev
                          val () = distSumRef := !distSumRef + (1.0 - prevFrac) * lenPrev
                          val () = slicesRef := slPrev :: !slicesRef

                          val () = List.app (fn ce =>
                            (pushUniqueEdge ce;
                             distSumRef := !distSumRef + GN.edgeLengthMeters (net, ce);
                             slicesRef := edgeCoords (net, ce) :: !slicesRef)) conn

                          val fCur = #fraction curSr
                          val lenCur = GN.edgeLengthMeters (net, eCur)
                          val slCur = sliceCoords (edgeCoords (net, eCur), 0.0, fCur)
                          val () = pushUniqueEdge eCur
                          val () = distSumRef := !distSumRef + fCur * lenCur
                          val () = slicesRef := slCur :: !slicesRef
                        in
                          step (curSr, fCur, tail)
                        end
                    end
            in
              step (sr0, #fraction sr0, rest)
            end

      val () = walkChain chosen
      val edges = DynArray.toList fullEdgesDyn
      val nodes =
        let
          fun collect ([], _, acc) = List.rev acc
            | collect (e :: es, prevDstOpt, acc) =
                let
                  val info = GN.edgeInfo (net, e)
                  val s = #src info
                  val d = #dst info
                  val acc1 =
                    case prevDstOpt of
                      NONE => s :: acc
                    | SOME pd => if pd = s then acc else s :: acc
                in
                  collect (es, SOME d, d :: acc1)
                end
        in
          collect (edges, NONE, [])
        end
      val geom = mergeCoordSlices (List.rev (!slicesRef))
      val startIdx = #obsIdx (#1 (hd chosen))
      val endIdx = #obsIdx (#1 (List.last chosen))
    in
      {
        startIndex = startIdx,
        endIndex = endIdx,
        points = pts,
        edges = edges,
        nodes = nodes,
        geom = geom,
        distanceMeters = !distSumRef,
        logProbability = logProb
      }
    end

  fun matchCoords (net : GN.t) (opts : match_options) (coords : G.coord vector) : match_result =
    let
      val () = validateOptions opts
      val () = Vector.app (fn c =>
        if G.isFiniteCoord c then ()
        else E.fail (E.InvalidGeometry, "non-finite coordinate in trace")) coords
      val nObs = Vector.length coords
      val nEdges = GN.edgeCount net
      val nNodes = GN.nodeCount net
    in
      if nObs = 0 orelse nEdges = 0 then
        {
          segments = [],
          unmatchedIndices = List.tabulate (nObs, fn i => i),
          totalDistanceMeters = 0.0,
          logProbability = 0.0
        }
      else
        let
          val g = GN.distanceGraph net
          val useRestr = #respectTurnRestrictions opts andalso not (List.null (GN.turnRestrictions net))

          (* Shared Dijkstra workspace reset only on touched edge indices. *)
          val eDist = Array.array (nEdges, Real.posInf)
          val eSettled = Array.array (nEdges, false)
          val eParent = Array.array (nEdges, ~1)
          val touched = DynArray.new (64, 0)

          fun resetWorkspace () =
            (DynArray.app (fn eid =>
              (Array.update (eDist, eid, Real.posInf);
               Array.update (eSettled, eid, false);
               Array.update (eParent, eid, ~1))) touched;
             DynArray.clear touched)

          fun touchEdge (eid, d, p) =
            (if not (Real.isFinite (Array.sub (eDist, eid))) andalso not (Array.sub (eSettled, eid)) then
               DynArray.push (touched, eid)
             else ();
             Array.update (eDist, eid, d);
             Array.update (eParent, eid, p))

          val targetsAtNode = Array.array (nNodes, [] : (int * GN.edge_id * real) list)

          (* One-to-many bounded Dijkstra from previous candidate prevSr to all currCands. *)
          fun routeFromPrev (prevSr : GN.snap_result, dGc : real, currCands : GN.snap_result vector)
                            : (real * GN.edge_id list) option vector =
            let
              val kCurr = Vector.length currCands
              val bestDist = Array.array (kCurr, Real.posInf)
              val bestConn = Array.array (kCurr, [] : GN.edge_id list)
              val bestArrEdge = Array.array (kCurr, ~1)
              val maxDist = Real.max (dGc * 3.5 + 250.0, 400.0)
              val ePrev = #edge prevSr
              val fPrev = #fraction prevSr
              val lenPrev = GN.edgeLengthMeters (net, ePrev)

              val () = Vector.appi (fn (ci, curSr) =>
                let
                  val eCur = #edge curSr
                  val fCur = #fraction curSr
                in
                  if eCur = ePrev then
                    if fPrev <= fCur then
                      Array.update (bestDist, ci, (fCur - fPrev) * lenPrev)
                    else if (fPrev - fCur) * lenPrev <= 25.0 andalso dGc <= 50.0 then
                      Array.update (bestDist, ci, 0.0)
                    else ()
                  else ();
                  let val u = #src (GN.edgeInfo (net, eCur))
                  in Array.update (targetsAtNode, u, (ci, eCur, fCur) :: Array.sub (targetsAtNode, u)) end
                end) currCands

              val pq = PriorityQueue.new (fn ((d1 : real, e1 : int), (d2 : real, e2 : int)) =>
                case Real.compare (d1, d2) of EQUAL => Int.compare (e1, e2) | ord => ord)
              val remPrev = (1.0 - fPrev) * lenPrev
              val () =
                if remPrev <= maxDist then
                  (touchEdge (ePrev, remPrev, ~1);
                   PriorityQueue.push (pq, (remPrev, ePrev)))
                else ()

              fun dijkstraLoop () =
                case PriorityQueue.pop pq of
                  NONE => ()
                | SOME (dIn, eIn) =>
                    if dIn > maxDist then ()
                    else if Array.sub (eSettled, eIn) then dijkstraLoop ()
                    else
                      let
                        val () = Array.update (eSettled, eIn, true)
                        val u = #dst (GN.edgeInfo (net, eIn))
                        val () = List.app (fn (ci, eCur, fCur) =>
                          if useRestr andalso not (GN.isTurnAllowed (net, eIn, u, eCur)) then ()
                          else
                            let
                              val candD = dIn + fCur * GN.edgeLengthMeters (net, eCur)
                            in
                              if candD <= maxDist andalso candD < Array.sub (bestDist, ci) then
                                (Array.update (bestDist, ci, candD);
                                 Array.update (bestArrEdge, ci, eIn))
                              else ()
                            end) (Array.sub (targetsAtNode, u))
                      in
                        C.foldOut (fn (_, eOut, ()) =>
                          if Array.sub (eSettled, eOut) then ()
                          else if useRestr andalso not (GN.isTurnAllowed (net, eIn, u, eOut)) then ()
                          else
                            let val alt = dIn + C.edgeWeight (g, eOut)
                            in
                              if alt <= maxDist andalso alt < Array.sub (eDist, eOut) then
                                (touchEdge (eOut, alt, eIn);
                                 PriorityQueue.push (pq, (alt, eOut)))
                              else ()
                            end) () (g, u);
                        dijkstraLoop ()
                      end
              val () = dijkstraLoop ()

              fun traceConn (e, acc) =
                if e < 0 orelse e = ePrev then acc
                else traceConn (Array.sub (eParent, e), e :: acc)

              val () = Vector.appi (fn (ci, _) =>
                let val ae = Array.sub (bestArrEdge, ci)
                in
                  if ae >= 0 then Array.update (bestConn, ci, traceConn (ae, [])) else ()
                end) currCands

              val () = Vector.app (fn curSr =>
                let val u = #src (GN.edgeInfo (net, #edge curSr))
                in Array.update (targetsAtNode, u, []) end) currCands
              val () = resetWorkspace ()
            in
              Vector.tabulate (kCurr, fn ci =>
                let val d = Array.sub (bestDist, ci)
                in if Real.isFinite d then SOME (d, Array.sub (bestConn, ci)) else NONE end)
            end

          val unmatchedRef = ref ([] : int list)
          val segmentsRef = ref ([] : matched_segment list)

          fun flushActiveChain [] = ()
            | flushActiveChain (statesRev as (lastSt :: _)) =
                let
                  val kLast = Vector.length (#cands lastSt)
                  fun bestLast (i, bestI, bestS) =
                    if i >= kLast then (bestI, bestS)
                    else
                      let val s = Array.sub (#scores lastSt, i)
                      in if s > bestS then bestLast (i + 1, i, s) else bestLast (i + 1, bestI, bestS) end
                  val (bestI, bestS) = bestLast (0, ~1, Real.negInf)
                in
                  if bestI < 0 orelse not (Real.isFinite bestS) then
                    List.app (fn st => unmatchedRef := #obsIdx st :: !unmatchedRef) (List.rev statesRev)
                  else
                    let
                      fun backtrack (_, [], acc) = acc
                        | backtrack (ci, st :: rest, acc) =
                            let val pi = Array.sub (#prevIdx st, ci)
                            in backtrack (pi, rest, (ci, st) :: acc) end
                      val chain = backtrack (bestI, statesRev, [])
                    in
                      segmentsRef := buildSegment (net, chain, bestS) :: !segmentsRef
                    end
                end

          fun initStep (obsIdx : int, rawC : G.coord, cands : GN.snap_result vector) : step_state =
            let
              val k = Vector.length cands
              val scores = Array.tabulate (k, fn i =>
                logEmit (#sigmaZMeters opts, #distMeters (Vector.sub (cands, i))))
              val prevIdx = Array.array (k, ~1)
              val connEdges = Array.array (k, [] : GN.edge_id list)
            in
              {obsIdx = obsIdx, rawCoord = rawC, cands = cands,
               scores = scores, prevIdx = prevIdx, connEdges = connEdges}
            end

          val maxCandCap = Int.min (#maxCandidates opts, 128)

          fun processObs (t : int, activeRev : step_state list) : step_state list =
            if t >= nObs then (flushActiveChain activeRev; [])
            else
              let
                val rawC = Vector.sub (coords, t)
                val rawCands = takeUpTo (maxCandCap,
                  GN.nearestEdges (net, rawC, #candidateRadiusMeters opts))
              in
                if List.null rawCands then
                  (unmatchedRef := t :: !unmatchedRef;
                   if #breakOnUnreachable opts then
                     (flushActiveChain activeRev; processObs (t + 1, []))
                   else
                     processObs (t + 1, activeRev))
                else
                  let
                    val currCands = Vector.fromList rawCands
                  in
                    case activeRev of
                      [] => processObs (t + 1, [initStep (t, rawC, currCands)])
                    | prevSt :: _ =>
                        let
                          val kPrev = Vector.length (#cands prevSt)
                          val kCurr = Vector.length currCands
                          val dGc = haversinePair (#rawCoord prevSt, rawC)
                          val scores = Array.array (kCurr, Real.negInf)
                          val prevIdx = Array.array (kCurr, ~1)
                          val connEdges = Array.array (kCurr, [] : GN.edge_id list)

                          fun tryPrev j =
                            if j >= kPrev then ()
                            else
                              let val pScore = Array.sub (#scores prevSt, j)
                              in
                                if not (Real.isFinite pScore) then tryPrev (j + 1)
                                else
                                  let
                                    val prevSr = Vector.sub (#cands prevSt, j)
                                    val routeRes = routeFromPrev (prevSr, dGc, currCands)
                                    fun relax i =
                                      if i >= kCurr then ()
                                      else
                                        (case Vector.sub (routeRes, i) of
                                           NONE => ()
                                         | SOME (dRoute, conn) =>
                                             let
                                               val curSr = Vector.sub (currCands, i)
                                               val candScore =
                                                 pScore
                                                 + logTrans (#betaMeters opts, dGc, dRoute)
                                                 + logEmit (#sigmaZMeters opts, #distMeters curSr)
                                             in
                                               if candScore > Array.sub (scores, i) then
                                                 (Array.update (scores, i, candScore);
                                                  Array.update (prevIdx, i, j);
                                                  Array.update (connEdges, i, conn))
                                               else ()
                                             end;
                                         relax (i + 1))
                                  in
                                    relax 0;
                                    tryPrev (j + 1)
                                  end
                              end
                          val () = tryPrev 0
                          val anyReachable =
                            let
                              fun chk i =
                                if i >= kCurr then false
                                else if Real.isFinite (Array.sub (scores, i)) then true
                                else chk (i + 1)
                            in chk 0 end
                        in
                          if anyReachable then
                            let
                              val st : step_state = {
                                obsIdx = t, rawCoord = rawC, cands = currCands,
                                scores = scores, prevIdx = prevIdx, connEdges = connEdges
                              }
                            in
                              processObs (t + 1, st :: activeRev)
                            end
                          else if #breakOnUnreachable opts then
                            (flushActiveChain activeRev;
                             processObs (t + 1, [initStep (t, rawC, currCands)]))
                          else
                            (* Bridge disconnected step with heavy penalty from best previous state. *)
                            let
                              fun bestPrev (j, bj, bs) =
                                if j >= kPrev then (bj, bs)
                                else
                                  let val s = Array.sub (#scores prevSt, j)
                                  in if s > bs then bestPrev (j + 1, j, s) else bestPrev (j + 1, bj, bs) end
                              val (bj, bs) = bestPrev (0, 0, Real.negInf)
                              val () = Vector.appi (fn (i, curSr) =>
                                (Array.update (scores, i, bs - 1.0e6 + logEmit (#sigmaZMeters opts, #distMeters curSr));
                                 Array.update (prevIdx, i, bj);
                                 Array.update (connEdges, i, []))) currCands
                              val st : step_state = {
                                obsIdx = t, rawCoord = rawC, cands = currCands,
                                scores = scores, prevIdx = prevIdx, connEdges = connEdges
                              }
                            in
                              processObs (t + 1, st :: activeRev)
                            end
                        end
                  end
              end

          val _ = processObs (0, [])
          val segs = List.rev (!segmentsRef)
          val unmatched = ListSort.sort Int.compare (!unmatchedRef)
          val totalDist = List.foldl (fn (s, acc) => acc + #distanceMeters s) 0.0 segs
          val totalLogP = List.foldl (fn (s, acc) => acc + #logProbability s) 0.0 segs
        in
          {
            segments = segs,
            unmatchedIndices = unmatched,
            totalDistanceMeters = totalDist,
            logProbability = totalLogP
          }
        end
    end
end
