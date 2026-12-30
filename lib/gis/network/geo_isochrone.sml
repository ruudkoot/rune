(* Travel-time and travel-distance reachability isochrone polygon extraction
   via bounded Dijkstra, edge interpolation, and concave-hull buffering
   (docs/plans/lib/gis.md, M16).

   Implements: GEO_ISOCHRONE *)
structure GeoIsochrone :> GEO_ISOCHRONE =
struct
  structure G = GeoGeom
  structure E = GisError
  structure GD = Geodesy
  structure GN = GeoNetwork
  structure GR = GeoRoute
  structure GT = GeoTopo
  structure GB = GeoBuffer
  structure GO = GeoOverlay
  structure GV = GeoValid
  structure C = GraphCsr

  type options = {
    costMode : GR.cost_mode,
    respectTurnRestrictions : bool,
    concavity : real,
    bufferMeters : real,
    maxSnapDistMeters : real
  }

  val defaultOptions : options = {
    costMode = GR.TravelTime,
    respectTurnRestrictions = true,
    concavity = 0.35,
    bufferMeters = 25.0,
    maxSnapDistMeters = 5000.0
  }

  fun validateOptions (opts : options) : unit =
    if not (Real.isFinite (#concavity opts)) orelse #concavity opts < 0.0 orelse #concavity opts > 1.0 then
      E.fail (E.InvalidGeometry, "concavity must be in [0.0, 1.0]")
    else if not (Real.isFinite (#bufferMeters opts)) orelse #bufferMeters opts <= 0.0 then
      E.fail (E.InvalidGeometry, "bufferMeters must be positive and finite")
    else if not (Real.isFinite (#maxSnapDistMeters opts)) orelse #maxSnapDistMeters opts < 0.0 then
      E.fail (E.InvalidGeometry, "maxSnapDistMeters must be non-negative and finite")
    else ()

  fun validateCutoffs (cutoffs : real list) : real list =
    let
      val () = List.app (fn c =>
        if not (Real.isFinite c) orelse c <= 0.0 then
          E.fail (E.InvalidGeometry, "isochrone cutoff must be positive and finite")
        else ()) cutoffs
      val sorted = ListSort.sort Real.compare cutoffs
      fun dedup [] = []
        | dedup [x] = [x]
        | dedup (x :: y :: rest) =
            if Real.abs (x - y) <= 1.0e~12 then dedup (x :: rest)
            else x :: dedup (y :: rest)
    in
      dedup sorted
    end

  fun haversinePair (a : G.coord, b : G.coord) : real =
    GD.haversine {lat1Deg = #y a, lon1Deg = #x a, lat2Deg = #y b, lon2Deg = #x b}

  fun edgeCoords (net : GN.t, eid : GN.edge_id) : G.coord vector =
    case #geom (GN.edgeGeom (net, eid)) of
      G.LineString cs => cs
    | _ => Vector.fromList []

  fun edgeWeight (net : GN.t, mode : GR.cost_mode, eid : GN.edge_id) : real =
    case mode of
      GR.TravelTime => GN.edgeTravelTimeSec (net, eid)
    | GR.Distance => GN.edgeLengthMeters (net, eid)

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

  fun boundedReachFromSeeds (net : GN.t, opts : options,
                             seeds : (GN.edge_id * real * real) list, (* (edge, startFrac, initCost) *)
                             seedNodes : (GN.node_id * real) list,
                             maxCutoff : real) : real array * real array =
    let
      val nNodes = GN.nodeCount net
      val nEdges = GN.edgeCount net
      val nodeDist = Array.array (nNodes, Real.posInf)
      val edgeStartDist = Array.array (nEdges, Real.posInf)
      val g = case #costMode opts of GR.TravelTime => GN.graph net | GR.Distance => GN.distanceGraph net
      val useRestr = #respectTurnRestrictions opts andalso not (List.null (GN.turnRestrictions net))

      val () = List.app (fn (u, c) =>
        if c <= maxCutoff andalso c < Array.sub (nodeDist, u) then
          Array.update (nodeDist, u, c)
        else ()) seedNodes

      val eDist = Array.array (nEdges, Real.posInf)
      val eSettled = Array.array (nEdges, false)
      val pq = PriorityQueue.new (fn ((d1 : real, e1 : int), (d2 : real, e2 : int)) =>
        case Real.compare (d1, d2) of EQUAL => Int.compare (e1, e2) | ord => ord)

      val () = List.app (fn (se, sf, c0) =>
        let
          val info = GN.edgeInfo (net, se)
          val w = (1.0 - sf) * edgeWeight (net, #costMode opts, se)
          val arrCost = c0 + w
        in
          if sf <= 1.0e~9 andalso c0 <= maxCutoff andalso c0 < Array.sub (nodeDist, #src info) then
            Array.update (nodeDist, #src info, c0)
          else ();
          if sf >= 1.0 - 1.0e~9 andalso c0 <= maxCutoff andalso c0 < Array.sub (nodeDist, #dst info) then
            Array.update (nodeDist, #dst info, c0)
          else ();
          if sf <= 1.0e~9 andalso c0 < Array.sub (edgeStartDist, se) then
            Array.update (edgeStartDist, se, c0)
          else ();
          if arrCost <= maxCutoff andalso arrCost < Array.sub (eDist, se) then
            (Array.update (eDist, se, arrCost); PriorityQueue.push (pq, (arrCost, se)))
          else ()
        end) seeds

      val () = List.app (fn (u, c0) =>
        if c0 <= maxCutoff then
          C.foldOut (fn (_, eOut, ()) =>
            let
              val w = C.edgeWeight (g, eOut)
              val alt = c0 + w
            in
              if c0 < Array.sub (edgeStartDist, eOut) then Array.update (edgeStartDist, eOut, c0) else ();
              if alt <= maxCutoff andalso alt < Array.sub (eDist, eOut) then
                (Array.update (eDist, eOut, alt); PriorityQueue.push (pq, (alt, eOut)))
              else ()
            end) () (g, u)
        else ()) seedNodes

      fun loop () =
        case PriorityQueue.pop pq of
          NONE => ()
        | SOME (dIn, eIn) =>
            if Array.sub (eSettled, eIn) orelse dIn > maxCutoff then loop ()
            else
              let
                val () = Array.update (eSettled, eIn, true)
                val u = #dst (GN.edgeInfo (net, eIn))
                val () = if dIn < Array.sub (nodeDist, u) then Array.update (nodeDist, u, dIn) else ()
              in
                C.foldOut (fn (_, eOut, ()) =>
                  if Array.sub (eSettled, eOut) then ()
                  else if useRestr andalso not (GN.isTurnAllowed (net, eIn, u, eOut)) then ()
                  else
                    let
                      val alt = dIn + C.edgeWeight (g, eOut)
                    in
                      if dIn < Array.sub (edgeStartDist, eOut) then Array.update (edgeStartDist, eOut, dIn) else ();
                      if alt <= maxCutoff andalso alt < Array.sub (eDist, eOut) then
                        (Array.update (eDist, eOut, alt); PriorityQueue.push (pq, (alt, eOut)))
                      else ()
                    end) () (g, u);
                loop ()
              end
      val () = loop ()
    in
      (nodeDist, edgeStartDist)
    end

  fun ensureSinglePolygon (originPt : G.t, gm : G.t) : G.t =
    let
      val fixed = if GV.isValid gm then gm else GV.makeValid gm
      fun extractPolys (g : G.t, acc) =
        case #geom g of
          G.Polygon (SOME p) => G.polygon p :: acc
        | G.MultiPolygon ps => Vector.foldr (fn (p, a) => G.polygon p :: a) acc ps
        | G.GeometryCollection gs => Vector.foldr (fn (sub, a) => extractPolys (G.make (#srid g) G.XY sub, a)) acc gs
        | _ => acc
      val polys = extractPolys (fixed, [])
      val chosen =
        case polys of
          [] => fixed
        | [p] => p
        | p :: rest =>
            (case List.find (fn q => GT.covers (q, originPt)) polys of
               SOME q => q
             | NONE =>
                 List.foldl (fn (q, best) =>
                   if GT.area q > GT.area best then q else best) p rest)
    in
      G.withSrid (SOME 4326) chosen
    end

  fun addSubsampledCoords (cs : G.coord vector, maxStepDeg : real, out : G.coord DynArray.t) : unit =
    let
      val n = Vector.length cs
      fun walk i =
        if i + 1 >= n then
          if n >= 1 then DynArray.push (out, Vector.sub (cs, n - 1)) else ()
        else
          let
            val a = Vector.sub (cs, i)
            val b = Vector.sub (cs, i + 1)
            val dx = #x b - #x a
            val dy = #y b - #y a
            val d = Math.sqrt (dx * dx + dy * dy)
            val steps = Int.min (16, Int.max (1, Real.ceil (d / Real.max (1.0e~7, maxStepDeg))))
            fun emit k =
              if k >= steps then ()
              else
                let val t = Real.fromInt k / Real.fromInt steps
                in
                  DynArray.push (out, G.xy (#x a + t * dx, #y a + t * dy));
                  emit (k + 1)
                end
          in
            emit 0;
            walk (i + 1)
          end
    in
      walk 0
    end

  fun buildBandPolygon (net : GN.t, opts : options,
                        originCoord : G.coord,
                        seedOpt : (GN.snap_result * (GN.edge_id * real) list) option,
                        nodeDist : real array,
                        edgeStartDist : real array,
                        bandIndex : int,
                        cutoff : real) : G.t =
    let
      val nNodes = GN.nodeCount net
      val nEdges = GN.edgeCount net
      val basePadDeg = Real.max (1.0e~5, #bufferMeters opts / 111320.0)
      val padDeg = basePadDeg * (1.0 + 0.05 * Real.fromInt bandIndex)
      val maxStepDeg = Real.max (2.0e~5, padDeg * 1.5)
      val bufParams : GB.params = {
        quadrantSegments = 4,
        cap = GB.CapRound,
        join = GB.JoinRound,
        singleSided = false
      }
      val ptsDyn = DynArray.new (64, originCoord)
      val () = DynArray.push (ptsDyn, originCoord)
      val linesRef = ref ([] : G.coord vector list)

      (* Add all reachable nodes within cutoff. *)
      val () =
        let
          fun loopU u =
            if u >= nNodes then ()
            else
              (if Array.sub (nodeDist, u) <= cutoff then
                 DynArray.push (ptsDyn, GN.nodeCoord (net, u))
               else ();
               loopU (u + 1))
        in loopU 0 end

      (* Add initial partial segments around snapped origin. *)
      val () =
        case seedOpt of
          NONE => ()
        | SOME (_, sOpts) =>
            List.app (fn (se, sf) =>
              let
                val w = edgeWeight (net, #costMode opts, se)
                val df =
                  if w <= 1.0e~12 then 1.0
                  else Real.min (1.0, sf + cutoff / w)
                val sl = sliceCoords (edgeCoords (net, se), sf, df)
              in
                if Vector.length sl >= 2 then
                  (linesRef := sl :: !linesRef; addSubsampledCoords (sl, maxStepDeg, ptsDyn))
                else ()
              end) sOpts

      (* Add reachable edges (full or partially interpolated) using turn-restricted edgeStartDist. *)
      val () =
        let
          fun loopE e =
            if e >= nEdges then ()
            else
              let
                val du = Array.sub (edgeStartDist, e)
              in
                if du <= cutoff then
                  let
                    val w = edgeWeight (net, #costMode opts, e)
                    val frac =
                      if w <= 1.0e~12 orelse du + w <= cutoff then 1.0
                      else Real.max (0.0, Real.min (1.0, (cutoff - du) / w))
                  in
                    if frac > 1.0e~9 then
                      let val sl = sliceCoords (edgeCoords (net, e), 0.0, frac)
                      in
                        if Vector.length sl >= 2 then
                          (linesRef := sl :: !linesRef; addSubsampledCoords (sl, maxStepDeg, ptsDyn))
                        else ()
                      end
                    else ()
                  end
                else ();
                loopE (e + 1)
              end
        in loopE 0 end

      val pts = DynArray.toVector ptsDyn
      val originPt = G.withSrid (SOME 4326) (G.point originCoord)
      val baseGeom =
        if Vector.length pts >= 3 then
          let
            val mp = G.withSrid (SOME 4326) (G.multiPoint pts)
            val hull = GT.concaveHull (#concavity opts, mp)
          in
            case #geom hull of
              G.Polygon (SOME _) => hull
            | _ =>
                (case !linesRef of
                   [] => originPt
                 | ls => G.withSrid (SOME 4326) (G.multiLineString (Vector.fromList ls)))
          end
        else
          case !linesRef of
            [] => originPt
          | ls => G.withSrid (SOME 4326) (G.multiLineString (Vector.fromList ls))

      val buffered = GB.bufferWith (bufParams, padDeg, baseGeom)
    in
      ensureSinglePolygon (originPt, buffered)
    end

  fun buildNestedBands (net : GN.t, opts : options,
                        originCoord : G.coord,
                        seedOpt : (GN.snap_result * (GN.edge_id * real) list) option,
                        nodeDist : real array,
                        edgeStartDist : real array,
                        sortedCutoffs : real list) : (real * G.t) list =
    let
      val basePadDeg = Real.max (1.0e~5, #bufferMeters opts / 111320.0)
      val bufParams : GB.params = {
        quadrantSegments = 4,
        cap = GB.CapRound,
        join = GB.JoinRound,
        singleSided = false
      }
      val originPt = G.withSrid (SOME 4326) (G.point originCoord)
      fun loop ([], _, _, acc) = List.rev acc
        | loop (c :: cs, idx, prevOpt, acc) =
            let
              val rawPoly = buildBandPolygon (net, opts, originCoord, seedOpt, nodeDist, edgeStartDist, idx, c)
              val poly =
                case prevOpt of
                  NONE => rawPoly
                | SOME prevPoly =>
                    let
                      val expandedPrev = GB.bufferWith (bufParams, 0.02 * basePadDeg, prevPoly)
                      val merged = GO.union (rawPoly, expandedPrev)
                    in
                      ensureSinglePolygon (originPt, merged)
                    end
            in
              loop (cs, idx + 1, SOME poly, (c, poly) :: acc)
            end
    in
      loop (sortedCutoffs, 0, NONE, [])
    end

  fun isochroneNodes (net : GN.t) (opts : options) (originNode : GN.node_id) (cutoffs : real list) : (real * G.t) list =
    let
      val () = validateOptions opts
      val nNodes = GN.nodeCount net
      val () =
        if originNode < 0 orelse originNode >= nNodes then
          E.fail (E.InvalidGeometry, "isochrone origin node out of range")
        else ()
      val sortedCutoffs = validateCutoffs cutoffs
    in
      case sortedCutoffs of
        [] => []
      | _ =>
          let
            val maxC = List.last sortedCutoffs
            val originCoord = GN.nodeCoord (net, originNode)
            val (nodeDist, edgeStartDist) =
              boundedReachFromSeeds (net, opts, [], [(originNode, 0.0)], maxC)
          in
            buildNestedBands (net, opts, originCoord, NONE, nodeDist, edgeStartDist, sortedCutoffs)
          end
    end

  fun snapOrigin (net : GN.t, sr : GN.snap_result)
                 : (GN.edge_id * real) list * (GN.edge_id * real * real) list * (GN.node_id * real) list =
    let val info = GN.edgeInfo (net, #edge sr)
    in
      if #fraction sr <= 1.0e~9 then ([], [], [(#src info, 0.0)])
      else if #fraction sr >= 1.0 - 1.0e~9 then ([], [], [(#dst info, 0.0)])
      else
        let
          val sOpts =
            case GN.edgeReverse (net, #edge sr) of
              NONE => [(#edge sr, #fraction sr)]
            | SOME revE => [(#edge sr, #fraction sr), (revE, 1.0 - #fraction sr)]
        in
          (sOpts, List.map (fn (se, sf) => (se, sf, 0.0)) sOpts, [])
        end
    end

  fun isochrone (net : GN.t) (opts : options) (origin : G.coord) (cutoffs : real list) : (real * G.t) list =
    let
      val () = validateOptions opts
      val () =
        if G.isFiniteCoord origin then ()
        else E.fail (E.InvalidGeometry, "non-finite isochrone origin coordinate")
      val sortedCutoffs = validateCutoffs cutoffs
    in
      case sortedCutoffs of
        [] => []
      | _ =>
          (case GR.snapCoord net (#maxSnapDistMeters opts) origin of
             NONE => []
           | SOME sr =>
               let
                 val (sOpts, seeds, seedNodes) = snapOrigin (net, sr)
                 val seedOpt = if List.null sOpts then NONE else SOME (sr, sOpts)
                 val maxC = List.last sortedCutoffs
                 val (nodeDist, edgeStartDist) =
                   boundedReachFromSeeds (net, opts, seeds, seedNodes, maxC)
               in
                 buildNestedBands (net, opts, #coord sr, seedOpt, nodeDist, edgeStartDist, sortedCutoffs)
               end)
    end

  fun reachableNodes (net : GN.t) (opts : options) (origin : G.coord) (cutoff : real) : (GN.node_id * real) list =
    let
      val () = validateOptions opts
      val () =
        if G.isFiniteCoord origin then ()
        else E.fail (E.InvalidGeometry, "non-finite isochrone origin coordinate")
      val () =
        if not (Real.isFinite cutoff) orelse cutoff <= 0.0 then
          E.fail (E.InvalidGeometry, "cutoff must be positive and finite")
        else ()
    in
      case GR.snapCoord net (#maxSnapDistMeters opts) origin of
        NONE => []
      | SOME sr =>
          let
            val (_, seeds, seedNodes) = snapOrigin (net, sr)
            val (nodeDist, _) = boundedReachFromSeeds (net, opts, seeds, seedNodes, cutoff)
            val nNodes = GN.nodeCount net
            fun collect (u, acc) =
              if u >= nNodes then List.rev acc
              else
                let val d = Array.sub (nodeDist, u)
                in
                  if d <= cutoff then collect (u + 1, (u, d) :: acc)
                  else collect (u + 1, acc)
                end
          in
            collect (0, [])
          end
    end
end
