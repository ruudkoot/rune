(* Geodesic A*, Dijkstra, edge-expanded turn-restricted routing, turn-by-turn
   maneuvers, and OD travel-time matrices (docs/plans/lib/gis.md, M16).

   Implements: GEO_ROUTE *)
structure GeoRoute :> GEO_ROUTE =
struct
  structure G = GeoGeom
  structure E = GisError
  structure GD = Geodesy
  structure GN = GeoNetwork
  structure C = GraphCsr

  datatype cost_mode = TravelTime | Distance
  datatype algorithm = AStar | Dijkstra

  datatype turn_direction =
      Depart
    | Straight
    | SlightRight
    | Right
    | SharpRight
    | UTurn
    | SharpLeft
    | Left
    | SlightLeft
    | Arrive

  type maneuver = {
    direction : turn_direction,
    coord : G.coord,
    instruction : string,
    roadName : string option,
    distanceMeters : real,
    durationSec : real,
    bearingDeg : real
  }

  type turn_penalties = {
    leftTurnSec : real,
    rightTurnSec : real,
    uTurnSec : real,
    straightSec : real
  }

  type route_options = {
    costMode : cost_mode,
    algorithm : algorithm,
    respectTurnRestrictions : bool,
    turnPenalties : turn_penalties option,
    maxSnapDistMeters : real
  }

  type route_result = {
    nodes : GN.node_id list,
    edges : GN.edge_id list,
    cost : real,
    distanceMeters : real,
    durationSec : real,
    geom : G.t,
    maneuvers : maneuver list,
    exploredCount : int
  }

  type od_matrix = {
    origins : int,
    destinations : int,
    costs : real vector
  }

  val defaultTurnPenalties : turn_penalties = {
    leftTurnSec = 10.0,
    rightTurnSec = 5.0,
    uTurnSec = 30.0,
    straightSec = 0.0
  }

  val defaultOptions : route_options = {
    costMode = TravelTime,
    algorithm = AStar,
    respectTurnRestrictions = true,
    turnPenalties = NONE,
    maxSnapDistMeters = 5000.0
  }

  fun validateOptions (opts : route_options) : unit =
    (if not (Real.isFinite (#maxSnapDistMeters opts)) orelse #maxSnapDistMeters opts < 0.0 then
       E.fail (E.InvalidGeometry, "maxSnapDistMeters must be non-negative and finite")
     else ();
     case #turnPenalties opts of
       NONE => ()
     | SOME tp =>
         if not (Real.isFinite (#leftTurnSec tp)) orelse #leftTurnSec tp < 0.0
            orelse not (Real.isFinite (#rightTurnSec tp)) orelse #rightTurnSec tp < 0.0
            orelse not (Real.isFinite (#uTurnSec tp)) orelse #uTurnSec tp < 0.0
            orelse not (Real.isFinite (#straightSec tp)) orelse #straightSec tp < 0.0
         then E.fail (E.InvalidGeometry, "turn penalties must be non-negative and finite")
         else ())

  fun turnDirectionName (d : turn_direction) : string =
    case d of
      Depart => "Depart"
    | Straight => "Straight"
    | SlightRight => "SlightRight"
    | Right => "Right"
    | SharpRight => "SharpRight"
    | UTurn => "UTurn"
    | SharpLeft => "SharpLeft"
    | Left => "Left"
    | SlightLeft => "SlightLeft"
    | Arrive => "Arrive"

  fun haversinePair (a : G.coord, b : G.coord) : real =
    GD.haversine {lat1Deg = #y a, lon1Deg = #x a, lat2Deg = #y b, lon2Deg = #x b}

  fun bearingDeg (a : G.coord, b : G.coord) : real =
    let
      val d2r = Math.pi / 180.0
      val lat1 = #y a * d2r
      val lat2 = #y b * d2r
      val dLon = (#x b - #x a) * d2r
      val y = Math.sin dLon * Math.cos lat2
      val x = Math.cos lat1 * Math.sin lat2 - Math.sin lat1 * Math.cos lat2 * Math.cos dLon
      val deg = Math.atan2 (y, x) * 180.0 / Math.pi
      val norm = if deg < 0.0 then deg + 360.0 else deg
    in
      if norm >= 360.0 then norm - 360.0 else norm
    end

  fun wrapAngle180 (deg : real) : real =
    let
      fun norm x =
        if x > 180.0 then norm (x - 360.0)
        else if x <= ~180.0 then norm (x + 360.0)
        else x
    in
      norm deg
    end

  fun classifyTurn (deltaDeg : real) : turn_direction =
    let val a = Real.abs deltaDeg
    in
      if a <= 20.0 then Straight
      else if a > 165.0 then UTurn
      else if deltaDeg > 0.0 then
        if deltaDeg <= 55.0 then SlightRight
        else if deltaDeg <= 125.0 then Right
        else SharpRight
      else
        if deltaDeg >= ~55.0 then SlightLeft
        else if deltaDeg >= ~125.0 then Left
        else SharpLeft
    end

  fun edgeCoords (net : GN.t, eid : GN.edge_id) : G.coord vector =
    case #geom (GN.edgeGeom (net, eid)) of
      G.LineString cs => cs
    | _ => Vector.fromList []

  fun edgeExitBearing (net : GN.t, eid : GN.edge_id) : real =
    let
      val cs = edgeCoords (net, eid)
      val n = Vector.length cs
    in
      if n < 2 then 0.0
      else bearingDeg (Vector.sub (cs, n - 2), Vector.sub (cs, n - 1))
    end

  fun edgeEntryBearing (net : GN.t, eid : GN.edge_id) : real =
    let
      val cs = edgeCoords (net, eid)
      val n = Vector.length cs
    in
      if n < 2 then 0.0
      else bearingDeg (Vector.sub (cs, 0), Vector.sub (cs, 1))
    end

  fun turnPenaltySec (net : GN.t, opts : route_options, fromE : GN.edge_id, toE : GN.edge_id) : real =
    case (#costMode opts, #turnPenalties opts) of
      (TravelTime, SOME tp) =>
        if GN.edgeReverse (net, fromE) = SOME toE then #uTurnSec tp
        else
          let
            val b1 = edgeExitBearing (net, fromE)
            val b2 = edgeEntryBearing (net, toE)
            val dir = classifyTurn (wrapAngle180 (b2 - b1))
          in
            case dir of
              Straight => #straightSec tp
            | SlightLeft => #leftTurnSec tp * 0.5
            | Left => #leftTurnSec tp
            | SharpLeft => #leftTurnSec tp * 1.2
            | SlightRight => #rightTurnSec tp * 0.5
            | Right => #rightTurnSec tp
            | SharpRight => #rightTurnSec tp * 1.2
            | UTurn => #uTurnSec tp
            | _ => 0.0
          end
    | _ => 0.0

  fun needEdgeExpansion (net : GN.t, opts : route_options) : bool =
    (#respectTurnRestrictions opts andalso not (List.null (GN.turnRestrictions net)))
    orelse isSome (#turnPenalties opts)

  fun edgeWeight (net : GN.t, mode : cost_mode, e : GN.edge_id) : real =
    case mode of
      TravelTime => GN.edgeTravelTimeSec (net, e)
    | Distance => GN.edgeLengthMeters (net, e)

  fun heuristic (net : GN.t, opts : route_options, uCoord : G.coord, dstCoord : G.coord) : real =
    case #algorithm opts of
      Dijkstra => 0.0
    | AStar =>
        let val d = 0.993 * haversinePair (uCoord, dstCoord)
        in
          case #costMode opts of
            Distance => d
          | TravelTime => d / Real.max (1.0e~6, GN.maxSpeedMps net)
        end

  fun sliceCoords (cs : G.coord vector, fStart : real, fEnd : real) : G.coord vector =
    let
      val n = Vector.length cs
    in
      if n = 0 then cs
      else if n = 1 then cs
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
                  let
                    val nextAcc = acc + Array.sub (segLens, i)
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

  fun buildManeuvers (net : GN.t, edgeSlices : (GN.edge_id * real * real) list, startCoord : G.coord, endCoord : G.coord) : maneuver list =
    case edgeSlices of
      [] =>
        [{
           direction = Depart,
           coord = startCoord,
           instruction = "Depart",
           roadName = NONE,
           distanceMeters = 0.0,
           durationSec = 0.0,
           bearingDeg = 0.0
         },
         {
           direction = Arrive,
           coord = endCoord,
           instruction = "Arrive at destination",
           roadName = NONE,
           distanceMeters = 0.0,
           durationSec = 0.0,
           bearingDeg = 0.0
         }]
    | (e0, f0s, f0e) :: _ =>
        let
          val info0 = GN.edgeInfo (net, e0)
          val initBearing = edgeEntryBearing (net, e0)
          fun instrText (dir : turn_direction, nmOpt : string option) : string =
            let
              val prefix =
                case dir of
                  Depart => "Depart"
                | Straight => "Continue straight"
                | SlightRight => "Turn slight right"
                | Right => "Turn right"
                | SharpRight => "Turn sharp right"
                | UTurn => "Make a U-turn"
                | SharpLeft => "Turn sharp left"
                | Left => "Turn left"
                | SlightLeft => "Turn slight left"
                | Arrive => "Arrive"
            in
              case nmOpt of
                SOME nm => prefix ^ " onto " ^ nm
              | NONE => prefix
            end

          val legDist0 = #lengthMeters info0 * Real.max (0.0, f0e - f0s)
          val legDur0 = #travelTimeSec info0 * Real.max (0.0, f0e - f0s)

          fun stepThrough (prevE, [], curDir, curCoord, curName, curBrg, accDist, accDur, accMans) =
                let
                  val mLast : maneuver = {
                    direction = curDir,
                    coord = curCoord,
                    instruction = instrText (curDir, curName),
                    roadName = curName,
                    distanceMeters = accDist,
                    durationSec = accDur,
                    bearingDeg = curBrg
                  }
                  val mArr : maneuver = {
                    direction = Arrive,
                    coord = endCoord,
                    instruction = "Arrive at destination",
                    roadName = NONE,
                    distanceMeters = 0.0,
                    durationSec = 0.0,
                    bearingDeg = curBrg
                  }
                in
                  List.rev (mArr :: mLast :: accMans)
                end
            | stepThrough (prevE, (nextE, fnS, fnE) :: tail,
                           curDir, curCoord, curName, curBrg, accDist, accDur, accMans) =
                let
                  val infoN = GN.edgeInfo (net, nextE)
                  val b1 = edgeExitBearing (net, prevE)
                  val b2 = edgeEntryBearing (net, nextE)
                  val dir =
                    if GN.edgeReverse (net, prevE) = SOME nextE then UTurn
                    else classifyTurn (wrapAngle180 (b2 - b1))
                  val eDist = #lengthMeters infoN * Real.max (0.0, fnE - fnS)
                  val eDur = #travelTimeSec infoN * Real.max (0.0, fnE - fnS)
                  val sameName = (#name infoN = curName)
                in
                  if dir = Straight andalso sameName then
                    stepThrough (nextE, tail, curDir, curCoord, curName, curBrg, accDist + eDist, accDur + eDur, accMans)
                  else
                    let
                      val finishedMan : maneuver = {
                        direction = curDir,
                        coord = curCoord,
                        instruction = instrText (curDir, curName),
                        roadName = curName,
                        distanceMeters = accDist,
                        durationSec = accDur,
                        bearingDeg = curBrg
                      }
                      val turnCoord = GN.nodeCoord (net, #src infoN)
                    in
                      stepThrough (nextE, tail, dir, turnCoord, #name infoN, b2, eDist, eDur, finishedMan :: accMans)
                    end
                end
        in
          stepThrough (e0, tl edgeSlices, Depart, startCoord, #name info0, initBearing, legDist0, legDur0, [])
        end

  fun finalizeFromSlices (net : GN.t,
                          opts : route_options,
                          nodes : GN.node_id list,
                          edgeSlices : (GN.edge_id * real * real) list,
                          totalCost : real,
                          explored : int) : route_result =
    let
      val (distSum, durSum, _, slices) =
        List.foldl (fn ((eid, fs, fe), (dAcc, tAcc, prevOpt, slAcc)) =>
          let
            val info = GN.edgeInfo (net, eid)
            val fracLen = Real.max (0.0, fe - fs)
            val sl = sliceCoords (edgeCoords (net, eid), fs, fe)
            val pen =
              case prevOpt of
                NONE => 0.0
              | SOME pe => turnPenaltySec (net, opts, pe, eid)
          in
            (dAcc + #lengthMeters info * fracLen,
             tAcc + #travelTimeSec info * fracLen + pen,
             SOME eid,
             sl :: slAcc)
          end) (0.0, 0.0, NONE, []) edgeSlices
      val geom = mergeCoordSlices (List.rev slices)
      val cs =
        case #geom geom of
          G.LineString v => v
        | _ => Vector.fromList []
      val startC = if Vector.length cs > 0 then Vector.sub (cs, 0) else G.xy (0.0, 0.0)
      val endC = if Vector.length cs > 0 then Vector.sub (cs, Vector.length cs - 1) else startC
      val edges = List.map #1 edgeSlices
      val maneuvers = buildManeuvers (net, edgeSlices, startC, endC)
    in
      {
        nodes = nodes,
        edges = edges,
        cost = totalCost,
        distanceMeters = distSum,
        durationSec = durSum,
        geom = geom,
        maneuvers = maneuvers,
        exploredCount = explored
      }
    end

  fun routeNodesUnrestricted (net : GN.t, opts : route_options, src : GN.node_id, dst : GN.node_id) : route_result option =
    let
      val nNodes = GN.nodeCount net
      val g = case #costMode opts of TravelTime => GN.graph net | Distance => GN.distanceGraph net
      val dstCoord = GN.nodeCoord (net, dst)
      val seen = Array.array (nNodes, false)
      val explored = ref 0
      fun markExplored u =
        if Array.sub (seen, u) then ()
        else (Array.update (seen, u, true); explored := !explored + 1)
      fun hFn u =
        (markExplored u;
         case #algorithm opts of
           Dijkstra => 0.0
         | AStar => heuristic (net, opts, GN.nodeCoord (net, u), dstCoord))
      val vw = C.fullView g
    in
      case GraphPath.astar (vw, src, dst, hFn) of
        NONE => NONE
      | SOME p =>
          let
            val slices = List.map (fn e => (e, 0.0, 1.0)) (#edges p)
          in
            SOME (finalizeFromSlices (net, opts, #nodes p, slices, #cost p, !explored))
          end
    end

  fun routeNodesEdgeExpanded (net : GN.t, opts : route_options, src : GN.node_id, dst : GN.node_id) : route_result option =
    let
      val nEdges = GN.edgeCount net
      val g = case #costMode opts of TravelTime => GN.graph net | Distance => GN.distanceGraph net
      val dstCoord = GN.nodeCoord (net, dst)
      val dist = Array.array (nEdges, Real.posInf)
      val settled = Array.array (nEdges, false)
      val parentEdge = Array.array (nEdges, ~1)
      val pq = PriorityQueue.new (fn ((f1 : real, e1 : int), (f2 : real, e2 : int)) =>
        case Real.compare (f1, f2) of
          EQUAL => Int.compare (e1, e2)
        | ord => ord)
      val () = C.foldOut (fn (v, e, ()) =>
        let
          val w = C.edgeWeight (g, e)
          val h = heuristic (net, opts, GN.nodeCoord (net, v), dstCoord)
        in
          if w < Array.sub (dist, e) then
            (Array.update (dist, e, w);
             PriorityQueue.push (pq, (w + h, e)))
          else ()
        end) () (g, src)

      val explored = ref 0
      val goalEdge = ref ~1

      fun loop () =
        case PriorityQueue.pop pq of
          NONE => ()
        | SOME (_, eIn) =>
            if Array.sub (settled, eIn) then loop ()
            else
              let
                val () = Array.update (settled, eIn, true)
                val () = explored := !explored + 1
                val u = #dst (GN.edgeInfo (net, eIn))
              in
                if u = dst then goalEdge := eIn
                else
                  let
                    val dIn = Array.sub (dist, eIn)
                  in
                    C.foldOut (fn (v, eOut, ()) =>
                      if Array.sub (settled, eOut) then ()
                      else if #respectTurnRestrictions opts andalso not (GN.isTurnAllowed (net, eIn, u, eOut)) then ()
                      else
                        let
                          val w = C.edgeWeight (g, eOut)
                          val pen = turnPenaltySec (net, opts, eIn, eOut)
                          val alt = dIn + w + pen
                        in
                          if alt < Array.sub (dist, eOut) then
                            (Array.update (dist, eOut, alt);
                             Array.update (parentEdge, eOut, eIn);
                             PriorityQueue.push (pq, (alt + heuristic (net, opts, GN.nodeCoord (net, v), dstCoord), eOut)))
                          else ()
                        end) () (g, u);
                    loop ()
                  end
              end
      val () = loop ()
    in
      if !goalEdge < 0 then NONE
      else
        let
          val ge = !goalEdge
          fun trace (e, nAcc, eAcc) =
            let
              val info = GN.edgeInfo (net, e)
              val pe = Array.sub (parentEdge, e)
            in
              if pe < 0 then (#src info :: #dst info :: nAcc, (e, 0.0, 1.0) :: eAcc)
              else trace (pe, #dst info :: nAcc, (e, 0.0, 1.0) :: eAcc)
            end
          val (nodes, slices) = trace (ge, [], [])
        in
          SOME (finalizeFromSlices (net, opts, nodes, slices, Array.sub (dist, ge), !explored))
        end
    end

  fun routeNodes (net : GN.t) (opts : route_options) (src : GN.node_id, dst : GN.node_id) : route_result option =
    let
      val () = validateOptions opts
      val nNodes = GN.nodeCount net
      val () =
        if src < 0 orelse src >= nNodes orelse dst < 0 orelse dst >= nNodes then
          E.fail (E.InvalidGeometry, "route node id out of range")
        else ()
    in
      if src = dst then
        let
          val c = GN.nodeCoord (net, src)
          val gm = G.withSrid (SOME 4326) (G.lineString (Vector.fromList [c, c]))
        in
          SOME {
            nodes = [src],
            edges = [],
            cost = 0.0,
            distanceMeters = 0.0,
            durationSec = 0.0,
            geom = gm,
            maneuvers = buildManeuvers (net, [], c, c),
            exploredCount = 1
          }
        end
      else if needEdgeExpansion (net, opts) then
        routeNodesEdgeExpanded (net, opts, src, dst)
      else
        routeNodesUnrestricted (net, opts, src, dst)
    end

  fun snapCoord (net : GN.t) (maxDistMeters : real) (coord : G.coord) : GN.snap_result option =
    if not (G.isFiniteCoord coord) orelse not (Real.isFinite maxDistMeters) orelse maxDistMeters < 0.0 then
      E.fail (E.InvalidGeometry, "invalid snap coordinate or maxDistMeters")
    else
      case GN.nearestEdge (net, coord) of
        NONE => NONE
      | SOME sr => if #distMeters sr <= maxDistMeters then SOME sr else NONE

  fun startSnapOptions (net : GN.t, sr : GN.snap_result) : (GN.edge_id * real) list =
    case GN.edgeReverse (net, #edge sr) of
      NONE => [(#edge sr, #fraction sr)]
    | SOME revE => [(#edge sr, #fraction sr), (revE, 1.0 - #fraction sr)]

  fun snapVertexOpt (net : GN.t, sr : GN.snap_result) : GN.node_id option =
    let val info = GN.edgeInfo (net, #edge sr)
    in
      if #fraction sr <= 1.0e~9 then SOME (#src info)
      else if #fraction sr >= 1.0 - 1.0e~9 then SOME (#dst info)
      else NONE
    end

  fun route (net : GN.t) (opts : route_options) (srcCoord : G.coord, dstCoord : G.coord) : route_result option =
    let
      val () = validateOptions opts
      val maxSnap = #maxSnapDistMeters opts
    in
      case (snapCoord net maxSnap srcCoord, snapCoord net maxSnap dstCoord) of
        (SOME sSnap, SOME dSnap) =>
          (case (snapVertexOpt (net, sSnap), snapVertexOpt (net, dSnap)) of
             (SOME uSrc, SOME uDst) => routeNodes net opts (uSrc, uDst)
           | (sVertOpt, dVertOpt) =>
               let
                 val sOpts = startSnapOptions (net, sSnap)
                 val dOpts = startSnapOptions (net, dSnap)
                 val nEdges = GN.edgeCount net
                 val nNodes = GN.nodeCount net
                 val g = case #costMode opts of TravelTime => GN.graph net | Distance => GN.distanceGraph net
                 val dstAnchor =
                   case dVertOpt of
                     SOME uDst => GN.nodeCoord (net, uDst)
                   | NONE => #coord dSnap
                 val goalId = nEdges

                 val targetsAtNode = Array.array (nNodes, [] : (GN.edge_id * real) list)
                 val () =
                   case dVertOpt of
                     SOME _ => ()
                   | NONE =>
                       List.app (fn (de, df) =>
                         let val u = #src (GN.edgeInfo (net, de))
                         in Array.update (targetsAtNode, u, (de, df) :: Array.sub (targetsAtNode, u)) end) dOpts

                 val dist = Array.array (nEdges + 1, Real.posInf)
                 val parentEdge = Array.array (nEdges, ~1)
                 val startFrac = Array.array (nEdges, 0.0)
                 val settled = Array.array (nEdges + 1, false)
                 val goalArrival : (GN.edge_id * GN.edge_id * real) option ref = ref NONE
                 val pq = PriorityQueue.new (fn ((f1 : real, s1 : int), (f2 : real, s2 : int)) =>
                   case Real.compare (f1, f2) of
                     EQUAL => Int.compare (s1, s2)
                   | ord => ord)

                 (* Seed outgoing search edges and direct 1-edge shortcuts. *)
                 val () =
                   case sVertOpt of
                     SOME uSrc =>
                       (C.foldOut (fn (v, eOut, ()) =>
                          let
                            val w = C.edgeWeight (g, eOut)
                            val h = heuristic (net, opts, GN.nodeCoord (net, v), dstAnchor)
                          in
                            if w < Array.sub (dist, eOut) then
                              (Array.update (dist, eOut, w);
                               Array.update (startFrac, eOut, 0.0);
                               PriorityQueue.push (pq, (w + h, eOut)))
                            else ()
                          end) () (g, uSrc);
                        List.app (fn (de, df) =>
                          let val c = df * edgeWeight (net, #costMode opts, de)
                          in
                            if c < Array.sub (dist, goalId) then
                              (Array.update (dist, goalId, c);
                               goalArrival := SOME (~1, de, df);
                               Array.update (startFrac, de, 0.0);
                               PriorityQueue.push (pq, (c, goalId)))
                            else ()
                          end) (Array.sub (targetsAtNode, uSrc)))
                   | NONE =>
                       (List.app (fn (se, sf) =>
                          let
                            val w = (1.0 - sf) * edgeWeight (net, #costMode opts, se)
                            val v = #dst (GN.edgeInfo (net, se))
                            val h = heuristic (net, opts, GN.nodeCoord (net, v), dstAnchor)
                          in
                            if w < Array.sub (dist, se) then
                              (Array.update (dist, se, w);
                               Array.update (startFrac, se, sf);
                               PriorityQueue.push (pq, (w + h, se)))
                            else ()
                          end) sOpts;
                        case dVertOpt of
                          SOME _ => ()
                        | NONE =>
                            List.app (fn (se, sf) =>
                              List.app (fn (de, df) =>
                                if se = de andalso sf <= df then
                                  let val c = (df - sf) * edgeWeight (net, #costMode opts, se)
                                  in
                                    if c < Array.sub (dist, goalId) then
                                      (Array.update (dist, goalId, c);
                                       goalArrival := SOME (~1, se, df);
                                       Array.update (startFrac, se, sf);
                                       PriorityQueue.push (pq, (c, goalId)))
                                    else ()
                                  end
                                else ()) dOpts) sOpts)

                 val explored = ref 0
                 val found = ref false

                 fun loop () =
                   case PriorityQueue.pop pq of
                     NONE => ()
                   | SOME (_, st) =>
                       if Array.sub (settled, st) then loop ()
                       else if st = goalId then found := true
                       else
                         let
                           val () = Array.update (settled, st, true)
                           val () = explored := !explored + 1
                           val eIn = st
                           val dIn = Array.sub (dist, eIn)
                           val u = #dst (GN.edgeInfo (net, eIn))
                           val () =
                             case dVertOpt of
                               SOME uDst =>
                                 if u = uDst andalso dIn < Array.sub (dist, goalId) then
                                   (Array.update (dist, goalId, dIn);
                                    goalArrival := SOME (eIn, ~1, 0.0);
                                    PriorityQueue.push (pq, (dIn, goalId)))
                                 else ()
                             | NONE =>
                                 List.app (fn (de, df) =>
                                   if #respectTurnRestrictions opts andalso not (GN.isTurnAllowed (net, eIn, u, de)) then ()
                                   else
                                     let
                                       val pen = turnPenaltySec (net, opts, eIn, de)
                                       val candCost = dIn + pen + df * edgeWeight (net, #costMode opts, de)
                                     in
                                       if candCost < Array.sub (dist, goalId) then
                                         (Array.update (dist, goalId, candCost);
                                          goalArrival := SOME (eIn, de, df);
                                          PriorityQueue.push (pq, (candCost, goalId)))
                                       else ()
                                     end) (Array.sub (targetsAtNode, u))
                           val () = C.foldOut (fn (v, eOut, ()) =>
                             if Array.sub (settled, eOut) then ()
                             else if #respectTurnRestrictions opts andalso not (GN.isTurnAllowed (net, eIn, u, eOut)) then ()
                             else
                               let
                                 val w = C.edgeWeight (g, eOut)
                                 val pen = turnPenaltySec (net, opts, eIn, eOut)
                                 val alt = dIn + w + pen
                               in
                                 if alt < Array.sub (dist, eOut) then
                                   (Array.update (dist, eOut, alt);
                                    Array.update (parentEdge, eOut, eIn);
                                    PriorityQueue.push (pq, (alt + heuristic (net, opts, GN.nodeCoord (net, v), dstAnchor), eOut)))
                                 else ()
                               end) () (g, u)
                         in
                           loop ()
                         end

                 val () = loop ()
               in
                 if not (!found) then NONE
                 else
                   case !goalArrival of
                     NONE => NONE
                   | SOME (~1, se, df) =>
                       let
                         val sf = Array.sub (startFrac, se)
                         val info = GN.edgeInfo (net, se)
                       in
                         SOME (finalizeFromSlices (net, opts, [#src info, #dst info], [(se, sf, df)],
                                                   Array.sub (dist, goalId), !explored))
                       end
                   | SOME (lastIn, ~1, _) =>
                       let
                         fun trace (e, nAcc, eAcc) =
                           let
                             val info = GN.edgeInfo (net, e)
                             val pe = Array.sub (parentEdge, e)
                           in
                             if pe < 0 then
                               let val sf = Array.sub (startFrac, e)
                               in (#src info :: #dst info :: nAcc, (e, sf, 1.0) :: eAcc) end
                             else
                               trace (pe, #dst info :: nAcc, (e, 0.0, 1.0) :: eAcc)
                           end
                         val (nodes, slices) = trace (lastIn, [], [])
                       in
                         SOME (finalizeFromSlices (net, opts, nodes, slices, Array.sub (dist, goalId), !explored))
                       end
                   | SOME (lastIn, de, df) =>
                       let
                         fun trace (e, nAcc, eAcc) =
                           let
                             val info = GN.edgeInfo (net, e)
                             val pe = Array.sub (parentEdge, e)
                           in
                             if pe < 0 then
                               let val sf = Array.sub (startFrac, e)
                               in (#src info :: #dst info :: nAcc, (e, sf, 1.0) :: eAcc) end
                             else
                               trace (pe, #dst info :: nAcc, (e, 0.0, 1.0) :: eAcc)
                           end
                         val (nodes0, slices0) = trace (lastIn, [], [])
                         val deInfo = GN.edgeInfo (net, de)
                         val nodes = nodes0 @ [#dst deInfo]
                         val slices = slices0 @ [(de, 0.0, df)]
                       in
                         SOME (finalizeFromSlices (net, opts, nodes, slices, Array.sub (dist, goalId), !explored))
                       end
               end)
      | _ => NONE
    end

  fun routeCoords (net : GN.t) (opts : route_options) (waypoints : G.coord vector) : route_result option =
    let
      val () = validateOptions opts
      val () = Vector.app (fn c =>
        if G.isFiniteCoord c then ()
        else E.fail (E.InvalidGeometry, "non-finite waypoint coordinate")) waypoints
      val n = Vector.length waypoints
    in
      if n < 2 then NONE
      else
        let
          fun loop (i, accNodesRev, accEdgesRev, accCost, accDist, accDur, accSlicesRev, accExplored, accMansRev) =
            if i + 1 >= n then
              let
                val geom = mergeCoordSlices (List.rev accSlicesRev)
              in
                SOME {
                  nodes = List.rev accNodesRev,
                  edges = List.rev accEdgesRev,
                  cost = accCost,
                  distanceMeters = accDist,
                  durationSec = accDur,
                  geom = geom,
                  maneuvers = List.rev accMansRev,
                  exploredCount = accExplored
                }
              end
            else
              case route net opts (Vector.sub (waypoints, i), Vector.sub (waypoints, i + 1)) of
                NONE => NONE
              | SOME leg =>
                  let
                    val legCs =
                      case #geom (#geom leg) of
                        G.LineString v => v
                      | _ => Vector.fromList []
                    val nextNodesRev =
                      case (accNodesRev, #nodes leg) of
                        ([], ns) => List.rev ns
                      | (prevLast :: _, h :: t) =>
                          if h = prevLast then List.revAppend (t, accNodesRev)
                          else List.revAppend (h :: t, accNodesRev)
                      | (_, []) => accNodesRev
                    val nextMansRev =
                      case accMansRev of
                        [] => List.rev (#maneuvers leg)
                      | _ :: prevTail => List.revAppend (#maneuvers leg, prevTail)
                  in
                    loop (i + 1, nextNodesRev, List.revAppend (#edges leg, accEdgesRev),
                          accCost + #cost leg, accDist + #distanceMeters leg, accDur + #durationSec leg,
                          legCs :: accSlicesRev, accExplored + #exploredCount leg, nextMansRev)
                  end
        in
          loop (0, [], [], 0.0, 0.0, 0.0, [], 0, [])
        end
    end

  fun odMatrixNodes (net : GN.t) (opts : route_options)
                    (origins : GN.node_id vector, dests : GN.node_id vector) : od_matrix =
    let
      val () = validateOptions opts
      val nNodes = GN.nodeCount net
      val () = Vector.app (fn u =>
        if u < 0 orelse u >= nNodes then E.fail (E.InvalidGeometry, "OD origin node out of range") else ()) origins
      val () = Vector.app (fn u =>
        if u < 0 orelse u >= nNodes then E.fail (E.InvalidGeometry, "OD destination node out of range") else ()) dests
      val no = Vector.length origins
      val nd = Vector.length dests
      val mat = Array.array (no * nd, Real.posInf)
      val g = case #costMode opts of TravelTime => GN.graph net | Distance => GN.distanceGraph net
      val useEdgeExp = needEdgeExpansion (net, opts)
      val nEdges = GN.edgeCount net

      fun runOrigin oi =
        let
          val src = Vector.sub (origins, oi)
        in
          if not useEdgeExp then
            let
              val sssp = GraphPath.dijkstra (C.fullView g, src)
              val distVec = #dist sssp
            in
              Vector.appi (fn (di, d) =>
                Array.update (mat, oi * nd + di, Vector.sub (distVec, d))) dests
            end
          else
            let
              val nodeDist = Array.array (nNodes, Real.posInf)
              val () = Array.update (nodeDist, src, 0.0)
              val eDist = Array.array (nEdges, Real.posInf)
              val eSettled = Array.array (nEdges, false)
              val pq = PriorityQueue.new (fn ((d1 : real, e1 : int), (d2 : real, e2 : int)) =>
                case Real.compare (d1, d2) of EQUAL => Int.compare (e1, e2) | ord => ord)
              val () = C.foldOut (fn (v, e, ()) =>
                let val w = C.edgeWeight (g, e)
                in
                  if w < Array.sub (eDist, e) then
                    (Array.update (eDist, e, w); PriorityQueue.push (pq, (w, e)))
                  else ()
                end) () (g, src)
              fun loop () =
                case PriorityQueue.pop pq of
                  NONE => ()
                | SOME (_, eIn) =>
                    if Array.sub (eSettled, eIn) then loop ()
                    else
                      let
                        val () = Array.update (eSettled, eIn, true)
                        val dIn = Array.sub (eDist, eIn)
                        val u = #dst (GN.edgeInfo (net, eIn))
                        val () = if dIn < Array.sub (nodeDist, u) then Array.update (nodeDist, u, dIn) else ()
                      in
                        C.foldOut (fn (_, eOut, ()) =>
                          if Array.sub (eSettled, eOut) then ()
                          else if #respectTurnRestrictions opts andalso not (GN.isTurnAllowed (net, eIn, u, eOut)) then ()
                          else
                            let
                              val alt = dIn + C.edgeWeight (g, eOut) + turnPenaltySec (net, opts, eIn, eOut)
                            in
                              if alt < Array.sub (eDist, eOut) then
                                (Array.update (eDist, eOut, alt); PriorityQueue.push (pq, (alt, eOut)))
                              else ()
                            end) () (g, u);
                        loop ()
                      end
              val () = loop ()
            in
              Vector.appi (fn (di, d) =>
                Array.update (mat, oi * nd + di, Array.sub (nodeDist, d))) dests
            end
        end
      fun loopOrigins i = if i >= no then () else (runOrigin i; loopOrigins (i + 1))
      val () = loopOrigins 0
    in
      {origins = no, destinations = nd, costs = Array.vector mat}
    end

  fun odMatrix (net : GN.t) (opts : route_options)
               (originCoords : G.coord vector, destCoords : G.coord vector) : od_matrix =
    let
      val () = validateOptions opts
      val no = Vector.length originCoords
      val nd = Vector.length destCoords
      val maxSnap = #maxSnapDistMeters opts
      val mat = Array.array (no * nd, Real.posInf)
      val oSnaps = Vector.map (snapCoord net maxSnap) originCoords
      val dSnaps = Vector.map (snapCoord net maxSnap) destCoords
      val g = case #costMode opts of TravelTime => GN.graph net | Distance => GN.distanceGraph net
      val nEdges = GN.edgeCount net
      val nNodes = GN.nodeCount net

      fun optVert NONE = NONE
        | optVert (SOME sr) = snapVertexOpt (net, sr)
      val oVerts = Vector.map optVert oSnaps
      val dVerts = Vector.map optVert dSnaps

      val dAllOpts = Vector.map (fn opt =>
        case opt of NONE => [] | SOME sr => startSnapOptions (net, sr)) dSnaps

      val vertexTargetsAtNode = Array.array (nNodes, [] : int list)
      val targetsAtNode = Array.array (nNodes, [] : (int * GN.edge_id * real) list)
      val () = Vector.appi (fn (di, dVert) =>
        case dVert of
          SOME uDst => Array.update (vertexTargetsAtNode, uDst, di :: Array.sub (vertexTargetsAtNode, uDst))
        | NONE =>
            List.app (fn (de, df) =>
              let val u = #src (GN.edgeInfo (net, de))
              in Array.update (targetsAtNode, u, (di, de, df) :: Array.sub (targetsAtNode, u)) end)
              (Vector.sub (dAllOpts, di))) dVerts

      fun runOrigin oi =
        case Vector.sub (oSnaps, oi) of
          NONE => ()
        | SOME sSnap =>
            let
              val eDist = Array.array (nEdges, Real.posInf)
              val eSettled = Array.array (nEdges, false)
              val pq = PriorityQueue.new (fn ((d1 : real, e1 : int), (d2 : real, e2 : int)) =>
                case Real.compare (d1, d2) of EQUAL => Int.compare (e1, e2) | ord => ord)
              val () =
                case Vector.sub (oVerts, oi) of
                  SOME uSrc =>
                    (List.app (fn di =>
                       Array.update (mat, oi * nd + di, 0.0)) (Array.sub (vertexTargetsAtNode, uSrc));
                     List.app (fn (di, de, df) =>
                       let
                         val c = df * edgeWeight (net, #costMode opts, de)
                         val idx = oi * nd + di
                       in
                         if c < Array.sub (mat, idx) then Array.update (mat, idx, c) else ()
                       end) (Array.sub (targetsAtNode, uSrc));
                     C.foldOut (fn (_, eOut, ()) =>
                       let val w = C.edgeWeight (g, eOut)
                       in
                         if w < Array.sub (eDist, eOut) then
                           (Array.update (eDist, eOut, w); PriorityQueue.push (pq, (w, eOut)))
                         else ()
                       end) () (g, uSrc))
                | NONE =>
                    let val sOpts = startSnapOptions (net, sSnap)
                    in
                      List.app (fn (se, sf) =>
                        let val w = (1.0 - sf) * edgeWeight (net, #costMode opts, se)
                        in
                          if w < Array.sub (eDist, se) then
                            (Array.update (eDist, se, w); PriorityQueue.push (pq, (w, se)))
                          else ()
                        end) sOpts;
                      (* Direct same-edge shortcuts for interior-snapped destinations. *)
                      Vector.appi (fn (di, dVert) =>
                        case dVert of
                          SOME _ => ()
                        | NONE =>
                            List.app (fn (se, sf) =>
                              List.app (fn (de, df) =>
                                if se = de andalso sf <= df then
                                  let
                                    val c = (df - sf) * edgeWeight (net, #costMode opts, se)
                                    val idx = oi * nd + di
                                  in
                                    if c < Array.sub (mat, idx) then Array.update (mat, idx, c) else ()
                                  end
                                else ()) (Vector.sub (dAllOpts, di))) sOpts) dVerts
                    end

              fun loop () =
                case PriorityQueue.pop pq of
                  NONE => ()
                | SOME (_, eIn) =>
                    if Array.sub (eSettled, eIn) then loop ()
                    else
                      let
                        val () = Array.update (eSettled, eIn, true)
                        val dIn = Array.sub (eDist, eIn)
                        val u = #dst (GN.edgeInfo (net, eIn))
                        val () = List.app (fn di =>
                          let val idx = oi * nd + di
                          in if dIn < Array.sub (mat, idx) then Array.update (mat, idx, dIn) else () end)
                          (Array.sub (vertexTargetsAtNode, u))
                        val () = List.app (fn (di, de, df) =>
                          if #respectTurnRestrictions opts andalso not (GN.isTurnAllowed (net, eIn, u, de)) then ()
                          else
                            let
                              val pen = turnPenaltySec (net, opts, eIn, de)
                              val c = dIn + pen + df * edgeWeight (net, #costMode opts, de)
                              val idx = oi * nd + di
                            in
                              if c < Array.sub (mat, idx) then Array.update (mat, idx, c) else ()
                            end) (Array.sub (targetsAtNode, u))
                        val () = C.foldOut (fn (_, eOut, ()) =>
                          if Array.sub (eSettled, eOut) then ()
                          else if #respectTurnRestrictions opts andalso not (GN.isTurnAllowed (net, eIn, u, eOut)) then ()
                          else
                            let
                              val alt = dIn + C.edgeWeight (g, eOut) + turnPenaltySec (net, opts, eIn, eOut)
                            in
                              if alt < Array.sub (eDist, eOut) then
                                (Array.update (eDist, eOut, alt); PriorityQueue.push (pq, (alt, eOut)))
                              else ()
                            end) () (g, u)
                      in
                        loop ()
                      end
            in
              loop ()
            end
      fun loopO i = if i >= no then () else (runOrigin i; loopO (i + 1))
      val () = loopO 0
    in
      {origins = no, destinations = nd, costs = Array.vector mat}
    end

  fun odCost (m : od_matrix, i : int, j : int) : real =
    if i < 0 orelse i >= #origins m orelse j < 0 orelse j >= #destinations m then
      E.fail (E.InvalidGeometry, "OD matrix index out of bounds")
    else
      Vector.sub (#costs m, i * #destinations m + j)
end
