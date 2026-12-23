(* Topological road and waterway network builder backed by `GraphCsr`,
   `GeoIndex`, and OSM turn-restriction tables (docs/plans/lib/gis.md, M16).

   Implements: GEO_NETWORK *)
structure GeoNetwork :> GEO_NETWORK =
struct
  structure G = GeoGeom
  structure E = GisError
  structure GD = Geodesy
  structure GI = GeoIndex
  structure GM = Geom2dMesh
  structure C = GraphCsr

  type node_id = C.node_id
  type edge_id = C.edge_id

  datatype access_mode = Drive | Bike | Foot | Boat | AllModes

  datatype restriction_kind =
      NoLeftTurn
    | NoRightTurn
    | NoUTurn
    | NoStraightOn
    | OnlyStraightOn
    | OnlyLeftTurn
    | OnlyRightTurn

  type turn_restriction = {
    fromEdge : edge_id,
    viaNode : node_id,
    toEdge : edge_id,
    kind : restriction_kind
  }

  type edge_attrs = {
    name : string option,
    roadClass : string option,
    oneway : bool,
    maxSpeedKmh : real option,
    access : bool,
    tags : (string * string) list
  }

  type edge_info = {
    id : edge_id,
    src : node_id,
    dst : node_id,
    lengthMeters : real,
    travelTimeSec : real,
    maxSpeedKmh : real,
    roadClass : string option,
    name : string option,
    geom : G.t,
    reverseEdge : edge_id option,
    tags : (string * string) list
  }

  type snap_result = {
    edge : edge_id,
    nearestNode : node_id,
    coord : G.coord,
    fraction : real,
    distMeters : real
  }

  type build_options = {
    profile : access_mode,
    defaultSpeedKmh : real,
    splitAtIntersections : bool,
    maxSpeedClampKmh : real
  }

  type t = {
    timeGraph : C.t,
    distGraph : C.t,
    nodes : G.coord vector,
    edges : edge_info vector,
    maxSpeedMps : real,
    restrictions : turn_restriction list,
    restrictionsByFrom : turn_restriction list vector,
    edgeIdx : edge_id GI.t,
    nodeIdx : node_id GI.t
  }

  structure InfMap = OrdMapFn (
  struct
    type ord_key = IntInf.int
    val compare = IntInf.compare
  end)

  structure PtMap = OrdMapFn (
  struct
    type ord_key = IntInf.int * IntInf.int
    fun compare ((x1, y1), (x2, y2)) =
      case IntInf.compare (x1, x2) of
        EQUAL => IntInf.compare (y1, y2)
      | ord => ord
  end)

  val defaultBuildOptions : build_options = {
    profile = Drive,
    defaultSpeedKmh = 50.0,
    splitAtIntersections = true,
    maxSpeedClampKmh = 150.0
  }

  val defaultEdgeAttrs : edge_attrs = {
    name = NONE,
    roadClass = NONE,
    oneway = false,
    maxSpeedKmh = NONE,
    access = true,
    tags = []
  }

  fun validateOptions (opts : build_options) : unit =
    if not (Real.isFinite (#defaultSpeedKmh opts)) orelse #defaultSpeedKmh opts <= 0.0 then
      E.fail (E.InvalidGeometry, "defaultSpeedKmh must be positive and finite")
    else if not (Real.isFinite (#maxSpeedClampKmh opts)) orelse #maxSpeedClampKmh opts <= 0.0 then
      E.fail (E.InvalidGeometry, "maxSpeedClampKmh must be positive and finite")
    else ()

  fun findTag (k : string) (tags : (string * string) list) : string option =
    case List.find (fn (tk, _) => tk = k) tags of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun lowerStr (s : string) : string = String.map Char.toLower s

  fun trimStr (s : string) : string =
    let
      val n = String.size s
      fun left i = if i < n andalso Char.isSpace (String.sub (s, i)) then left (i + 1) else i
      fun right i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then right (i - 1) else i
      val l = left 0
      val r = right n
    in
      if r <= l then "" else String.substring (s, l, r - l)
    end

  fun parseMaxSpeedKmh (opts : build_options, tags : (string * string) list, clsOpt : string option) : real =
    let
      val fallback =
        case clsOpt of
          SOME "motorway" => 110.0
        | SOME "motorway_link" => 60.0
        | SOME "trunk" => 90.0
        | SOME "trunk_link" => 50.0
        | SOME "primary" => 80.0
        | SOME "primary_link" => 45.0
        | SOME "secondary" => 65.0
        | SOME "secondary_link" => 40.0
        | SOME "tertiary" => 50.0
        | SOME "tertiary_link" => 35.0
        | SOME "unclassified" => 40.0
        | SOME "residential" => 30.0
        | SOME "living_street" => 15.0
        | SOME "service" => 20.0
        | SOME "track" => 20.0
        | SOME "cycleway" => 20.0
        | SOME "footway" => 5.0
        | SOME "pedestrian" => 5.0
        | SOME "path" => 5.0
        | SOME "steps" => 3.0
        | SOME "river" => 15.0
        | SOME "canal" => 12.0
        | SOME "stream" => 8.0
        | SOME "fairway" => 20.0
        | SOME "ferry" => 25.0
        | _ => #defaultSpeedKmh opts
      val parsed =
        case findTag "maxspeed" tags of
          NONE => fallback
        | SOME raw =>
            let
              val s = lowerStr (trimStr raw)
              fun leadingReal () =
                let
                  fun scanDigits i =
                    if i < String.size s andalso
                       (Char.isDigit (String.sub (s, i)) orelse String.sub (s, i) = #".")
                    then scanDigits (i + 1)
                    else i
                  val len = scanDigits 0
                in
                  if len = 0 then NONE
                  else Real.fromString (String.substring (s, 0, len))
                end
            in
              case leadingReal () of
                NONE => fallback
              | SOME v =>
                  if not (Real.isFinite v) orelse v <= 0.0 then fallback
                  else if String.isSubstring "mph" s then v * 1.609344
                  else if String.isSubstring "knots" s then v * 1.852
                  else v
            end
    in
      Real.max (1.0, Real.min (#maxSpeedClampKmh opts, parsed))
    end

  fun wayClassAndAccess (profile : access_mode, tags : (string * string) list) : (string option * bool) =
    let
      val access = Option.map lowerStr (findTag "access" tags)
      val hw = Option.map lowerStr (findTag "highway" tags)
      val ww = Option.map lowerStr (findTag "waterway" tags)
      val route = Option.map lowerStr (findTag "route" tags)
      val motorVeh = Option.map lowerStr (findTag "motor_vehicle" tags)
      val motorcar = Option.map lowerStr (findTag "motorcar" tags)
      val bicycle = Option.map lowerStr (findTag "bicycle" tags)
      val foot = Option.map lowerStr (findTag "foot" tags)
      val blockedAccess =
        case access of
          SOME "no" => true
        | SOME "private" => true
        | _ => false
      fun isIn xs s = List.exists (fn x => x = s) xs
    in
      case profile of
        Drive =>
          (case hw of
             NONE => (NONE, false)
           | SOME h =>
               if isIn ["footway", "cycleway", "path", "steps", "pedestrian",
                        "corridor", "bridleway", "proposed", "construction", "raceway"] h
               then (SOME h, false)
               else if blockedAccess andalso motorVeh <> SOME "yes" andalso motorcar <> SOME "yes" then
                 (SOME h, false)
               else if motorVeh = SOME "no" orelse motorcar = SOME "no" then
                 (SOME h, false)
               else (SOME h, true))
      | Bike =>
          (case hw of
             SOME h =>
               if isIn ["motorway", "motorway_link", "proposed", "construction"] h
                  andalso bicycle <> SOME "yes"
               then (SOME h, false)
               else if bicycle = SOME "no" orelse (blockedAccess andalso bicycle <> SOME "yes") then
                 (SOME h, false)
               else (SOME h, true)
           | NONE =>
               if isSome (findTag "cycleway" tags) andalso bicycle <> SOME "no" then
                 (SOME "cycleway", true)
               else (NONE, false))
      | Foot =>
          (case hw of
             SOME h =>
               if isIn ["motorway", "motorway_link", "proposed", "construction"] h
                  andalso foot <> SOME "yes"
               then (SOME h, false)
               else if foot = SOME "no" orelse (blockedAccess andalso foot <> SOME "yes") then
                 (SOME h, false)
               else (SOME h, true)
           | NONE => (NONE, false))
      | Boat =>
          (case ww of
             SOME w =>
               if isIn ["river", "canal", "stream", "fairway", "tidal_channel"] w
                  andalso not blockedAccess
               then (SOME w, true)
               else (SOME w, false)
           | NONE =>
               if route = SOME "ferry" andalso not blockedAccess then (SOME "ferry", true)
               else (NONE, false))
      | AllModes =>
          (case hw of
             SOME h =>
               if isIn ["proposed", "construction"] h orelse access = SOME "no" then (SOME h, false)
               else (SOME h, true)
           | NONE =>
               (case ww of
                  SOME w =>
                    if isIn ["river", "canal", "stream", "fairway", "tidal_channel"] w
                       andalso access <> SOME "no"
                    then (SOME w, true)
                    else (SOME w, false)
                | NONE =>
                    if route = SOME "ferry" andalso access <> SOME "no" then (SOME "ferry", true)
                    else (NONE, false)))
    end

  (* Returns (allowForward, allowReverse) *)
  fun wayDirection (profile : access_mode, tags : (string * string) list) : bool * bool =
    let
      val ow = Option.map lowerStr (findTag "oneway" tags)
      val owFoot = Option.map lowerStr (findTag "oneway:foot" tags)
      val hw = Option.map lowerStr (findTag "highway" tags)
      val junc = Option.map lowerStr (findTag "junction" tags)
    in
      case profile of
        Foot =>
          (case owFoot of
             SOME "yes" => (true, false)
           | SOME "1" => (true, false)
           | SOME "-1" => (false, true)
           | _ => (true, true))
      | _ =>
          (case ow of
             SOME "yes" => (true, false)
           | SOME "true" => (true, false)
           | SOME "1" => (true, false)
           | SOME "-1" => (false, true)
           | SOME "reverse" => (false, true)
           | SOME "no" => (true, true)
           | SOME "false" => (true, true)
           | SOME "0" => (true, true)
           | _ =>
               if junc = SOME "roundabout" orelse hw = SOME "motorway" orelse hw = SOME "motorway_link" then
                 (true, false)
               else (true, true))
    end

  fun haversinePair (a : G.coord, b : G.coord) : real =
    GD.haversine {lat1Deg = #y a, lon1Deg = #x a, lat2Deg = #y b, lon2Deg = #x b}

  fun polylineLength (cs : G.coord vector) : real =
    let
      val n = Vector.length cs
      fun loop (i, acc) =
        if i + 1 >= n then acc
        else loop (i + 1, acc + haversinePair (Vector.sub (cs, i), Vector.sub (cs, i + 1)))
    in
      loop (0, 0.0)
    end

  fun revVector (v : 'a vector) : 'a vector =
    let val n = Vector.length v
    in Vector.tabulate (n, fn i => Vector.sub (v, n - 1 - i)) end

  type raw_segment = {
    src : node_id,
    dst : node_id,
    coords : G.coord vector,
    fwd : bool,
    rev : bool,
    speedKmh : real,
    roadClass : string option,
    name : string option,
    tags : (string * string) list,
    osmWayId : IntInf.int option
  }

  fun assembleNetwork (nodeCoords : G.coord vector,
                       rawSegs : raw_segment list,
                       rawRestrictions : {fromWay : IntInf.int, viaNode : node_id, toWay : IntInf.int, kind : restriction_kind} list) : t =
    let
      val nNodes = Vector.length nodeCoords
      val edgeInfos = DynArray.new (64, {
        id = 0, src = 0, dst = 0, lengthMeters = 0.0, travelTimeSec = 0.0,
        maxSpeedKmh = 50.0, roadClass = NONE, name = NONE,
        geom = G.empty G.XY (G.LineString (Vector.fromList [])),
        reverseEdge = NONE, tags = []
      })
      val csrTimeEdges = DynArray.new (64, {src = 0, dst = 0, weight = 0.0, directed = true})
      val csrDistEdges = DynArray.new (64, {src = 0, dst = 0, weight = 0.0, directed = true})
      val wayEdgeMapRef : edge_id list InfMap.map ref = ref InfMap.empty
      val maxSpdMpsRef = ref 1.0

      fun addWayEdge (NONE, _) = ()
        | addWayEdge (SOME wid, eid) =
            wayEdgeMapRef := InfMap.insertWith (fn (old, nw) => nw @ old) (!wayEdgeMapRef, wid, [eid])

      fun pushEdge (src, dst, cs, lenM, timeS, spdKmh, cls, nm, revOpt, tags, widOpt) =
        let
          val eid = DynArray.length edgeInfos
          val gm = G.withSrid (SOME 4326) (G.lineString cs)
          val info : edge_info = {
            id = eid,
            src = src,
            dst = dst,
            lengthMeters = lenM,
            travelTimeSec = timeS,
            maxSpeedKmh = spdKmh,
            roadClass = cls,
            name = nm,
            geom = gm,
            reverseEdge = revOpt,
            tags = tags
          }
        in
          DynArray.push (edgeInfos, info);
          DynArray.push (csrTimeEdges, {src = src, dst = dst, weight = timeS, directed = true});
          DynArray.push (csrDistEdges, {src = src, dst = dst, weight = lenM, directed = true});
          addWayEdge (widOpt, eid);
          eid
        end

      val () = List.app (fn seg =>
        let
          val cs = #coords seg
          val lenM = Real.max (0.001, polylineLength cs)
          val spdMps = #speedKmh seg / 3.6
          val () = if spdMps > !maxSpdMpsRef then maxSpdMpsRef := spdMps else ()
          val timeS = lenM / spdMps
        in
          case (#fwd seg, #rev seg) of
            (true, true) =>
              let
                val fwdId = DynArray.length edgeInfos
                val revId = fwdId + 1
                val _ = pushEdge (#src seg, #dst seg, cs, lenM, timeS, #speedKmh seg,
                                  #roadClass seg, #name seg, SOME revId, #tags seg, #osmWayId seg)
                val _ = pushEdge (#dst seg, #src seg, revVector cs, lenM, timeS, #speedKmh seg,
                                  #roadClass seg, #name seg, SOME fwdId, #tags seg, #osmWayId seg)
              in () end
          | (true, false) =>
              ignore (pushEdge (#src seg, #dst seg, cs, lenM, timeS, #speedKmh seg,
                                #roadClass seg, #name seg, NONE, #tags seg, #osmWayId seg))
          | (false, true) =>
              ignore (pushEdge (#dst seg, #src seg, revVector cs, lenM, timeS, #speedKmh seg,
                                #roadClass seg, #name seg, NONE, #tags seg, #osmWayId seg))
          | (false, false) => ()
        end) rawSegs

      val edgesVec = DynArray.toVector edgeInfos
      val nEdges = Vector.length edgesVec
      val timeList = DynArray.toList csrTimeEdges
      val distList = DynArray.toList csrDistEdges

      val timeGraph = C.fromEdges {direction = C.Directed, nodeCount = nNodes, edges = timeList}
      val distGraph = C.fromEdges {direction = C.Directed, nodeCount = nNodes, edges = distList}

      val wayEdgeMap = !wayEdgeMapRef
      val resolvedRestsRef = ref ([] : turn_restriction list)
      val () = List.app (fn rr =>
        let
          val fromEs = Option.getOpt (InfMap.find (wayEdgeMap, #fromWay rr), [])
          val toEs = Option.getOpt (InfMap.find (wayEdgeMap, #toWay rr), [])
          val matchingFrom = List.filter (fn eid => #dst (Vector.sub (edgesVec, eid)) = #viaNode rr) fromEs
          val matchingTo = List.filter (fn eid => #src (Vector.sub (edgesVec, eid)) = #viaNode rr) toEs
        in
          List.app (fn fe =>
            List.app (fn te =>
              resolvedRestsRef := {fromEdge = fe, viaNode = #viaNode rr, toEdge = te, kind = #kind rr} :: !resolvedRestsRef
            ) matchingTo
          ) matchingFrom
        end) rawRestrictions
      val rests = List.rev (!resolvedRestsRef)

      val restByFromArr = Array.array (nEdges, [] : turn_restriction list)
      val () = List.app (fn r =>
        let val fe = #fromEdge r
        in Array.update (restByFromArr, fe, r :: Array.sub (restByFromArr, fe)) end) rests

      val edgeEntries = Vector.tabulate (nEdges, fn i => (i, #geom (Vector.sub (edgesVec, i))))
      val nodeEntries = Vector.tabulate (nNodes, fn i => (i, G.withSrid (SOME 4326) (G.point (Vector.sub (nodeCoords, i)))))
      val edgeIdx = GI.bulkLoad edgeEntries
      val nodeIdx = GI.bulkLoad nodeEntries
    in
      {
        timeGraph = timeGraph,
        distGraph = distGraph,
        nodes = nodeCoords,
        edges = edgesVec,
        maxSpeedMps = !maxSpdMpsRef,
        restrictions = rests,
        restrictionsByFrom = Array.vector restByFromArr,
        edgeIdx = edgeIdx,
        nodeIdx = nodeIdx
      }
    end

  fun parseRestrictionKind (tags : (string * string) list) : restriction_kind option =
    let
      val rVal =
        case findTag "restriction:motorcar" tags of
          SOME v => SOME v
        | NONE =>
            case findTag "restriction:motor_vehicle" tags of
              SOME v => SOME v
            | NONE => findTag "restriction" tags
    in
      case Option.map lowerStr rVal of
        SOME "no_left_turn" => SOME NoLeftTurn
      | SOME "no_right_turn" => SOME NoRightTurn
      | SOME "no_u_turn" => SOME NoUTurn
      | SOME "no_straight_on" => SOME NoStraightOn
      | SOME "only_straight_on" => SOME OnlyStraightOn
      | SOME "only_left_turn" => SOME OnlyLeftTurn
      | SOME "only_right_turn" => SOME OnlyRightTurn
      | _ => NONE
    end

  fun fromOsmWith (opts : build_options) (doc : Osm.document) : t =
    let
      val () = validateOptions opts
      val osmNodes = List.foldl (fn (n : Osm.node, m) =>
        if Real.isFinite (#lat n) andalso Real.isFinite (#lon n)
           andalso #lat n >= ~90.0 andalso #lat n <= 90.0
           andalso #lon n >= ~180.0 andalso #lon n <= 180.0
        then InfMap.insert (m, #id n, G.xy (#lon n, #lat n))
        else E.fail (E.InvalidGeometry, "invalid OSM node coordinate")) InfMap.empty (#nodes doc)

      val retainedWays = List.mapPartial (fn (w : Osm.way) =>
        let
          val (clsOpt, ok) = wayClassAndAccess (#profile opts, #tags w)
        in
          if not ok then NONE
          else
            let
              val validRefs = List.filter (fn nid => InfMap.member (osmNodes, nid))
                (Vector.foldr (op ::) [] (#refs w))
            in
              if List.length validRefs < 2 then NONE
              else SOME (w, clsOpt, Vector.fromList validRefs)
            end
        end) (#ways doc)

      (* Count node references; endpoints and degree >= 2 nodes become network nodes. *)
      val countsRef : int InfMap.map ref = ref InfMap.empty
      val isJunctionRef : bool InfMap.map ref = ref InfMap.empty
      fun bump nid =
        let
          val c = Option.getOpt (InfMap.find (!countsRef, nid), 0) + 1
        in
          countsRef := InfMap.insert (!countsRef, nid, c);
          if c >= 2 then isJunctionRef := InfMap.insert (!isJunctionRef, nid, true) else ()
        end
      val () = List.app (fn (_, _, refs) =>
        let
          val len = Vector.length refs
          fun loop i =
            if i >= len then ()
            else
              let val nid = Vector.sub (refs, i)
              in
                bump nid;
                if i = 0 orelse i = len - 1 then
                  isJunctionRef := InfMap.insert (!isJunctionRef, nid, true)
                else ();
                loop (i + 1)
              end
        in
          loop 0
        end) retainedWays

      val nodeMapRef : node_id InfMap.map ref = ref InfMap.empty
      val nodeCoordsDyn = DynArray.new (64, G.xy (0.0, 0.0))
      fun ensureNode nid =
        case InfMap.find (!nodeMapRef, nid) of
          SOME id => id
        | NONE =>
            let
              val id = DynArray.length nodeCoordsDyn
              val coord = InfMap.lookup (osmNodes, nid)
            in
              DynArray.push (nodeCoordsDyn, coord);
              nodeMapRef := InfMap.insert (!nodeMapRef, nid, id);
              id
            end

      val segsRef = ref ([] : raw_segment list)
      val () = List.app (fn (w, clsOpt, refs) =>
        let
          val len = Vector.length refs
          val (fwd, rev) = wayDirection (#profile opts, #tags w)
          val spdKmh = parseMaxSpeedKmh (opts, #tags w, clsOpt)
          val nm = findTag "name" (#tags w)
          fun emitSub (startIdx, endIdx) =
            let
              val srcOsm = Vector.sub (refs, startIdx)
              val dstOsm = Vector.sub (refs, endIdx)
              val srcId = ensureNode srcOsm
              val dstId = ensureNode dstOsm
              val cs = Vector.tabulate (endIdx - startIdx + 1, fn k =>
                InfMap.lookup (osmNodes, Vector.sub (refs, startIdx + k)))
            in
              segsRef := {
                src = srcId, dst = dstId, coords = cs,
                fwd = fwd, rev = rev, speedKmh = spdKmh,
                roadClass = clsOpt, name = nm, tags = #tags w,
                osmWayId = SOME (#id w)
              } :: !segsRef
            end
          fun walk (startIdx, i) =
            if i >= len - 1 then emitSub (startIdx, len - 1)
            else
              let val nid = Vector.sub (refs, i)
              in
                if i > startIdx andalso Option.getOpt (InfMap.find (!isJunctionRef, nid), false) then
                  (emitSub (startIdx, i); walk (i, i + 1))
                else walk (startIdx, i + 1)
              end
        in
          if #splitAtIntersections opts then walk (0, 1)
          else emitSub (0, len - 1)
        end) retainedWays

      val rawRestrictions = List.mapPartial (fn (rel : Osm.relation) =>
        if findTag "type" (#tags rel) <> SOME "restriction" then NONE
        else
          case parseRestrictionKind (#tags rel) of
            NONE => NONE
          | SOME rk =>
              let
                val fromM = List.find (fn m => #memberType m = Osm.WayMember andalso #role m = "from") (#members rel)
                val viaM = List.find (fn m => #memberType m = Osm.NodeMember andalso #role m = "via") (#members rel)
                val toM = List.find (fn m => #memberType m = Osm.WayMember andalso #role m = "to") (#members rel)
              in
                case (fromM, viaM, toM) of
                  (SOME fm, SOME vm, SOME tm) =>
                    (case InfMap.find (!nodeMapRef, #refId vm) of
                       SOME viaNode => SOME {fromWay = #refId fm, viaNode = viaNode, toWay = #refId tm, kind = rk}
                     | NONE => NONE)
                | _ => NONE
              end) (#relations doc)
    in
      assembleNetwork (DynArray.toVector nodeCoordsDyn, List.rev (!segsRef), rawRestrictions)
    end

  fun fromOsm doc = fromOsmWith defaultBuildOptions doc
  fun fromOsmPbfWith opts bytes = fromOsmWith opts (Osm.decodePbf bytes)
  fun fromOsmPbf bytes = fromOsmPbfWith defaultBuildOptions bytes
  fun fromOsmXmlWith opts xml = fromOsmWith opts (Osm.decodeXml xml)
  fun fromOsmXml xml = fromOsmXmlWith defaultBuildOptions xml
  fun fromOsmFileWith opts (fmt, path) = fromOsmWith opts (Osm.readFile fmt path)
  fun fromOsmFile (fmt, path) = fromOsmFileWith defaultBuildOptions (fmt, path)

  (* 31-bit-safe 1e-9 degree coordinate quantization using IntInf. *)
  fun quantize1e9 (x : real) : IntInf.int =
    let
      val whole = Real.floor x
      val rem = x - Real.fromInt whole
      val frac = Real.floor (rem * 1.0e9 + 0.5)
    in
      IntInf.fromInt whole * IntInf.fromInt 1000000000 + IntInf.fromInt frac
    end

  fun coordKey (c : G.coord) : IntInf.int * IntInf.int =
    (quantize1e9 (#x c), quantize1e9 (#y c))

  fun layerOfAttrs (attrs : edge_attrs) : string =
    case findTag "layer" (#tags attrs) of
      SOME l => l
    | NONE =>
        if findTag "bridge" (#tags attrs) = SOME "yes" then "1"
        else if findTag "tunnel" (#tags attrs) = SOME "yes" then "~1"
        else "0"

  fun flattenLines (g : G.t) : G.coord vector list =
    let
      fun go (gm, acc) =
        case gm of
          G.LineString cs => if Vector.length cs >= 2 then cs :: acc else acc
        | G.MultiLineString ls => Vector.foldr (fn (cs, a) => if Vector.length cs >= 2 then cs :: a else a) acc ls
        | G.GeometryCollection gs => Vector.foldr go acc gs
        | _ => acc
    in
      List.rev (go (#geom g, []))
    end

  fun splitLinesAtCrossings (lines : (G.coord vector * edge_attrs * string) list) : (G.coord vector * edge_attrs) list =
    let
      (* Index all individual segments globally. *)
      val segListRef = ref ([] : GM.segment list)
      val segMetaDyn = DynArray.new (64, (0, 0, "0"))  (* (lineIdx, vertIdx, layer) *)
      val lineArr = Array.fromList lines
      val nLines = Array.length lineArr
      val () =
        let
          fun loopLine li =
            if li >= nLines then ()
            else
              let
                val (cs, _, lyr) = Array.sub (lineArr, li)
                val n = Vector.length cs
                fun loopVert vi =
                  if vi + 1 >= n then ()
                  else
                    let
                      val a = G.toGeom2dPoint (Vector.sub (cs, vi))
                      val b = G.toGeom2dPoint (Vector.sub (cs, vi + 1))
                    in
                      segListRef := (a, b) :: !segListRef;
                      DynArray.push (segMetaDyn, (li, vi, lyr));
                      loopVert (vi + 1)
                    end
              in
                loopVert 0;
                loopLine (li + 1)
              end
        in
          loopLine 0
        end
      val allSegs = Vector.fromList (List.rev (!segListRef))
      val nSegs = Vector.length allSegs
    in
      if nSegs < 2 then List.map (fn (cs, attrs, _) => (cs, attrs)) lines
      else
        let
          val isects = GM.segmentIntersections (allSegs, allSegs)
          val segSplits = Array.array (nSegs, [] : (real * G.coord) list)
          fun paramOnSeg (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point) : real =
            let
              val dx = #x b - #x a
              val dy = #y b - #y a
              val len2 = dx * dx + dy * dy
            in
              if len2 <= 1.0e~24 then 0.0
              else ((#x p - #x a) * dx + (#y p - #y a) * dy) / len2
            end
          val () = List.app (fn ix =>
            let
              val sa = #segA ix
              val sb = #segB ix
            in
              if sa < sb then
                let
                  val (_, _, lyrA) = DynArray.sub (segMetaDyn, sa)
                  val (_, _, lyrB) = DynArray.sub (segMetaDyn, sb)
                in
                  if lyrA = lyrB then
                    let
                      val (a1, a2) = Vector.sub (allSegs, sa)
                      val (b1, b2) = Vector.sub (allSegs, sb)
                      val p = #point ix
                      val ptC = G.fromGeom2dPoint p
                      val ta = paramOnSeg (p, a1, a2)
                      val tb = paramOnSeg (p, b1, b2)
                    in
                      if ta > 1.0e~9 andalso ta < 1.0 - 1.0e~9 then
                        Array.update (segSplits, sa, (ta, ptC) :: Array.sub (segSplits, sa))
                      else ();
                      if tb > 1.0e~9 andalso tb < 1.0 - 1.0e~9 then
                        Array.update (segSplits, sb, (tb, ptC) :: Array.sub (segSplits, sb))
                      else ()
                    end
                  else ()
                end
              else ()
            end) isects

          val segCursor = ref 0
        in
          List.tabulate (nLines, fn li =>
            let
              val (cs, attrs, _) = Array.sub (lineArr, li)
              val n = Vector.length cs
              val outPts = DynArray.new (n, Vector.sub (cs, 0))
              fun walkVert vi =
                if vi + 1 >= n then DynArray.push (outPts, Vector.sub (cs, n - 1))
                else
                  let
                    val sid = !segCursor
                    val () = segCursor := sid + 1
                    val splits = ListSort.sort (fn ((t1, _), (t2, _)) => Real.compare (t1, t2))
                                   (Array.sub (segSplits, sid))
                  in
                    DynArray.push (outPts, Vector.sub (cs, vi));
                    List.app (fn (_, c) => DynArray.push (outPts, c)) splits;
                    walkVert (vi + 1)
                  end
            in
              walkVert 0;
              (DynArray.toVector outPts, attrs)
            end)
        end
    end

  fun fromGeomsWith (opts : build_options) (items : (G.t * edge_attrs) list) : t =
    let
      val () = validateOptions opts
      val rawLinesRef = ref ([] : (G.coord vector * edge_attrs * string) list)
      val () = List.app (fn (gm, attrs) =>
        if not (#access attrs) then ()
        else
          let
            val lyr = layerOfAttrs attrs
            val ls = flattenLines gm
          in
            List.app (fn cs =>
              let
                val () = Vector.app (fn c =>
                  if G.isFiniteCoord c then ()
                  else E.fail (E.InvalidGeometry, "non-finite coordinate in LineString")) cs
              in
                rawLinesRef := (cs, attrs, lyr) :: !rawLinesRef
              end) ls
          end) items

      val baseLines = List.rev (!rawLinesRef)
      val lines =
        if #splitAtIntersections opts then splitLinesAtCrossings baseLines
        else List.map (fn (cs, a, _) => (cs, a)) baseLines

      val countsRef : int PtMap.map ref = ref PtMap.empty
      val isJunctionRef : bool PtMap.map ref = ref PtMap.empty
      fun bumpCoord c =
        let
          val k = coordKey c
          val cnt = Option.getOpt (PtMap.find (!countsRef, k), 0) + 1
        in
          countsRef := PtMap.insert (!countsRef, k, cnt);
          if cnt >= 2 then isJunctionRef := PtMap.insert (!isJunctionRef, k, true) else ()
        end

      val () = List.app (fn (cs, _) =>
        let
          val n = Vector.length cs
          fun loop i =
            if i >= n then ()
            else
              let val c = Vector.sub (cs, i)
              in
                bumpCoord c;
                if i = 0 orelse i = n - 1 then
                  isJunctionRef := PtMap.insert (!isJunctionRef, coordKey c, true)
                else ();
                loop (i + 1)
              end
        in
          loop 0
        end) lines

      val nodeMapRef : node_id PtMap.map ref = ref PtMap.empty
      val nodeCoordsDyn = DynArray.new (64, G.xy (0.0, 0.0))
      fun ensurePtNode c =
        let val k = coordKey c
        in
          case PtMap.find (!nodeMapRef, k) of
            SOME id => id
          | NONE =>
              let val id = DynArray.length nodeCoordsDyn
              in
                DynArray.push (nodeCoordsDyn, c);
                nodeMapRef := PtMap.insert (!nodeMapRef, k, id);
                id
              end
        end

      val segsRef = ref ([] : raw_segment list)
      val () = List.app (fn (cs, attrs) =>
        let
          val n = Vector.length cs
          val spd =
            case #maxSpeedKmh attrs of
              SOME s =>
                if not (Real.isFinite s) orelse s <= 0.0 then
                  E.fail (E.InvalidGeometry, "maxSpeedKmh must be positive and finite")
                else Real.max (1.0, Real.min (#maxSpeedClampKmh opts, s))
            | NONE => parseMaxSpeedKmh (opts, #tags attrs, #roadClass attrs)
          fun emitSub (sIdx, eIdx) =
            let
              val srcId = ensurePtNode (Vector.sub (cs, sIdx))
              val dstId = ensurePtNode (Vector.sub (cs, eIdx))
              val subCs = Vector.tabulate (eIdx - sIdx + 1, fn k => Vector.sub (cs, sIdx + k))
            in
              segsRef := {
                src = srcId, dst = dstId, coords = subCs,
                fwd = true, rev = not (#oneway attrs),
                speedKmh = spd, roadClass = #roadClass attrs,
                name = #name attrs, tags = #tags attrs, osmWayId = NONE
              } :: !segsRef
            end
          fun walk (sIdx, i) =
            if i >= n - 1 then emitSub (sIdx, n - 1)
            else
              let val k = coordKey (Vector.sub (cs, i))
              in
                if i > sIdx andalso Option.getOpt (PtMap.find (!isJunctionRef, k), false) then
                  (emitSub (sIdx, i); walk (i, i + 1))
                else walk (sIdx, i + 1)
              end
        in
          if #splitAtIntersections opts then walk (0, 1)
          else emitSub (0, n - 1)
        end) lines
    in
      assembleNetwork (DynArray.toVector nodeCoordsDyn, List.rev (!segsRef), [])
    end

  fun fromGeoms lines = fromGeomsWith defaultBuildOptions lines

  fun addTurnRestrictions (net : t, trs : turn_restriction list) : t =
    let
      val nNodes = Vector.length (#nodes net)
      val nEdges = Vector.length (#edges net)
      val () = List.app (fn r =>
        if #fromEdge r < 0 orelse #fromEdge r >= nEdges
           orelse #toEdge r < 0 orelse #toEdge r >= nEdges
           orelse #viaNode r < 0 orelse #viaNode r >= nNodes
        then E.fail (E.InvalidGeometry, "turn restriction node or edge out of range")
        else ()) trs
      val allRests = #restrictions net @ trs
      val arr = Array.tabulate (nEdges, fn i => Vector.sub (#restrictionsByFrom net, i))
      val () = List.app (fn r =>
        let val fe = #fromEdge r
        in Array.update (arr, fe, r :: Array.sub (arr, fe)) end) trs
    in
      {
        timeGraph = #timeGraph net,
        distGraph = #distGraph net,
        nodes = #nodes net,
        edges = #edges net,
        maxSpeedMps = #maxSpeedMps net,
        restrictions = allRests,
        restrictionsByFrom = Array.vector arr,
        edgeIdx = #edgeIdx net,
        nodeIdx = #nodeIdx net
      }
    end

  fun addTurnRestriction (net : t, tr : turn_restriction) : t =
    addTurnRestrictions (net, [tr])

  fun graph (net : t) = #timeGraph net
  fun distanceGraph (net : t) = #distGraph net
  fun nodeCount (net : t) = Vector.length (#nodes net)
  fun edgeCount (net : t) = Vector.length (#edges net)

  fun nodeCoord (net : t, u : node_id) : G.coord =
    if u < 0 orelse u >= Vector.length (#nodes net) then
      E.fail (E.InvalidGeometry, "node id out of range")
    else Vector.sub (#nodes net, u)

  fun edgeInfo (net : t, e : edge_id) : edge_info =
    if e < 0 orelse e >= Vector.length (#edges net) then
      E.fail (E.InvalidGeometry, "edge id out of range")
    else Vector.sub (#edges net, e)

  fun edgeGeom (net, e) = #geom (edgeInfo (net, e))
  fun edgeLengthMeters (net, e) = #lengthMeters (edgeInfo (net, e))
  fun edgeTravelTimeSec (net, e) = #travelTimeSec (edgeInfo (net, e))
  fun edgeReverse (net, e) = #reverseEdge (edgeInfo (net, e))
  fun maxSpeedMps (net : t) = #maxSpeedMps net
  fun turnRestrictions (net : t) = #restrictions net

  fun restrictionsFrom (net : t, e : edge_id) : turn_restriction list =
    if e < 0 orelse e >= Vector.length (#edges net) then
      E.fail (E.InvalidGeometry, "edge id out of range")
    else Vector.sub (#restrictionsByFrom net, e)

  fun isTurnAllowed (net : t, fromE : edge_id, viaU : node_id, toE : edge_id) : bool =
    let
      val rs = List.filter (fn r => #viaNode r = viaU) (restrictionsFrom (net, fromE))
    in
      if List.null rs then true
      else
        let
          fun isOnly OnlyStraightOn = true
            | isOnly OnlyLeftTurn = true
            | isOnly OnlyRightTurn = true
            | isOnly _ = false
          val onlys = List.filter (fn r => isOnly (#kind r)) rs
          val nos = List.filter (fn r => not (isOnly (#kind r))) rs
          val revOpt = edgeReverse (net, fromE)
          val forbiddenByNo =
            List.exists (fn r =>
              #toEdge r = toE orelse (#kind r = NoUTurn andalso revOpt = SOME toE)) nos
        in
          if forbiddenByNo then false
          else if List.null onlys then true
          else List.exists (fn r => #toEdge r = toE) onlys
        end
    end

  fun edgeIndex (net : t) = #edgeIdx net
  fun nodeIndex (net : t) = #nodeIdx net

  fun projectOnEdge (net : t, eid : edge_id, q : G.coord) : snap_result =
    let
      val info = Vector.sub (#edges net, eid)
      val cs =
        case #geom (#geom info) of
          G.LineString v => v
        | _ => Vector.fromList []
      val n = Vector.length cs
      val cosLat = Real.max (0.01, Math.cos (#y q * Math.pi / 180.0))
      val totalLen = #lengthMeters info
      fun scan (i, cumLen, bestDist, bestCoord, bestCum) =
        if i + 1 >= n then
          let
            val frac = if totalLen <= 1.0e~12 then 0.0 else Real.max (0.0, Real.min (1.0, bestCum / totalLen))
            val nn = if frac < 0.5 then #src info else #dst info
          in
            {edge = eid, nearestNode = nn, coord = bestCoord, fraction = frac, distMeters = bestDist}
          end
        else
          let
            val a = Vector.sub (cs, i)
            val b = Vector.sub (cs, i + 1)
            val ax = (#x a - #x q) * cosLat
            val ay = #y a - #y q
            val bx = (#x b - #x q) * cosLat
            val by = #y b - #y q
            val dx = bx - ax
            val dy = by - ay
            val l2 = dx * dx + dy * dy
            val t =
              if l2 <= 1.0e~24 then 0.0
              else Real.max (0.0, Real.min (1.0, ~ (ax * dx + ay * dy) / l2))
            val px = #x a + t * (#x b - #x a)
            val py = #y a + t * (#y b - #y a)
            val pc = G.xy (px, py)
            val d = haversinePair (q, pc)
            val segLen = haversinePair (a, b)
            val atLen = cumLen + t * segLen
          in
            if d < bestDist then scan (i + 1, cumLen + segLen, d, pc, atLen)
            else scan (i + 1, cumLen + segLen, bestDist, bestCoord, bestCum)
          end
    in
      scan (0, 0.0, Real.posInf, Vector.sub (cs, 0), 0.0)
    end

  fun nearestEdges (net : t, q : G.coord, maxDistMeters : real) : snap_result list =
    if not (G.isFiniteCoord q) orelse not (Real.isFinite maxDistMeters) orelse maxDistMeters < 0.0 then
      E.fail (E.InvalidGeometry, "invalid query coordinate or maxDistMeters")
    else if edgeCount net = 0 then []
    else
      let
        val cosLat = Real.max (0.01, Math.cos (#y q * Math.pi / 180.0))
        val dLat = maxDistMeters / 110574.0 + 1.0e~5
        val dLon = maxDistMeters / (111320.0 * cosLat) + 1.0e~5
        val box : G.bbox = {
          minX = #x q - dLon,
          minY = #y q - dLat,
          maxX = #x q + dLon,
          maxY = #y q + dLat
        }
        val cands = GI.queryBox (#edgeIdx net, box)
        val projected = List.mapPartial (fn (eid, _) =>
          let val sr = projectOnEdge (net, eid, q)
          in if #distMeters sr <= maxDistMeters then SOME sr else NONE end) cands
      in
        ListSort.sort (fn (a, b) =>
          case Real.compare (#distMeters a, #distMeters b) of
            EQUAL => Int.compare (#edge a, #edge b)
          | ord => ord) projected
      end

  fun nearestEdge (net : t, q : G.coord) : snap_result option =
    if not (G.isFiniteCoord q) then
      E.fail (E.InvalidGeometry, "invalid query coordinate")
    else if edgeCount net = 0 then NONE
    else
      let
        fun tryRadii [] =
              let
                val kCands = GI.nearestK (#edgeIdx net, G.withSrid (SOME 4326) (G.point q), 16)
              in
                case kCands of
                  [] => NONE
                | _ =>
                    let
                      val best = List.foldl (fn ((eid, _, _), acc) =>
                        let val sr = projectOnEdge (net, eid, q)
                        in
                          case acc of
                            NONE => SOME sr
                          | SOME prev => if #distMeters sr < #distMeters prev then SOME sr else SOME prev
                        end) NONE kCands
                    in
                      case best of
                        NONE => NONE
                      | SOME b =>
                          (case nearestEdges (net, q, #distMeters b * 1.1 + 100.0) of
                             [] => SOME b
                           | x :: _ => SOME x)
                    end
              end
          | tryRadii (r :: rs) =
              case nearestEdges (net, q, r) of
                x :: _ => SOME x
              | [] => tryRadii rs
      in
        tryRadii [200.0, 2000.0, 25000.0, 250000.0]
      end

  fun nearestNode (net : t, q : G.coord) : {node : node_id, coord : G.coord, distMeters : real} option =
    if not (G.isFiniteCoord q) then
      E.fail (E.InvalidGeometry, "invalid query coordinate")
    else if nodeCount net = 0 then NONE
    else
      let
        val pt = G.withSrid (SOME 4326) (G.point q)
        val kCands = GI.nearestK (#nodeIdx net, pt, 8)
        val bestApprox = List.foldl (fn ((nid, _, _), acc) =>
          let
            val c = Vector.sub (#nodes net, nid)
            val d = haversinePair (q, c)
          in
            case acc of
              NONE => SOME {node = nid, coord = c, distMeters = d}
            | SOME prev => if d < #distMeters prev then SOME {node = nid, coord = c, distMeters = d} else SOME prev
          end) NONE kCands
      in
        case bestApprox of
          NONE => NONE
        | SOME b =>
            let
              val cosLat = Real.max (0.01, Math.cos (#y q * Math.pi / 180.0))
              val dLat = #distMeters b / 110574.0 + 1.0e~5
              val dLon = #distMeters b / (111320.0 * cosLat) + 1.0e~5
              val box : G.bbox = {minX = #x q - dLon, minY = #y q - dLat, maxX = #x q + dLon, maxY = #y q + dLat}
              val boxCands = GI.queryBox (#nodeIdx net, box)
            in
              List.foldl (fn ((nid, _), acc) =>
                let
                  val c = Vector.sub (#nodes net, nid)
                  val d = haversinePair (q, c)
                in
                  case acc of
                    NONE => SOME {node = nid, coord = c, distMeters = d}
                  | SOME prev => if d < #distMeters prev then SOME {node = nid, coord = c, distMeters = d} else SOME prev
                end) (SOME b) boxCands
            end
      end
end
