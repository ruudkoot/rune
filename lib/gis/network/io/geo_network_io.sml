(* OpenStreetMap and GeoJSON network adapters for `GeoNetwork` and `GeoRoute`.

   Implements: GEO_NETWORK_IO *)
structure GeoNetworkIo :> GEO_NETWORK_IO =
struct
  structure E = GisError
  structure G = GeoGeom
  structure GN = GeoNetwork
  structure GR = GeoRoute

  structure InfMap = OrdMapFn (
  struct
    type ord_key = IntInf.int
    val compare = IntInf.compare
  end)

  fun findTag (k : string) (tags : (string * string) list) : string option =
    case List.find (fn (tk, _) => tk = k) tags of
      SOME (_, v) => SOME v
    | NONE => NONE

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

  fun lowerStr (s : string) : string = String.map Char.toLower s

  fun normTag (k : string) (tags : (string * string) list) : string option =
    Option.map (fn s => lowerStr (trimStr s)) (findTag k tags)

  fun splitSemi (s : string) : string list =
    List.map (fn tok => lowerStr (trimStr tok))
      (String.fields (fn c => c = #";") s)

  fun isBlockedVal (v : string) : bool =
    v = "no" orelse v = "private"

  fun isAllowedVal (v : string) : bool =
    v = "yes" orelse v = "designated" orelse v = "permissive" orelse v = "destination"

  (* Resolve OSM access hierarchy from most-specific to least-specific tag. *)
  fun resolveAccessHierarchy ([] : string option list) : bool option = NONE
    | resolveAccessHierarchy (NONE :: rest) = resolveAccessHierarchy rest
    | resolveAccessHierarchy (SOME v :: rest) =
        if isBlockedVal v then SOME false
        else if isAllowedVal v then SOME true
        else resolveAccessHierarchy rest

  fun wayClassAndAccess (profile : GN.access_mode, tags : (string * string) list) : (string option * bool) =
    let
      val access = normTag "access" tags
      val vehicle = normTag "vehicle" tags
      val hw = normTag "highway" tags
      val ww = normTag "waterway" tags
      val route = normTag "route" tags
      val motorVeh = normTag "motor_vehicle" tags
      val motorcar = normTag "motorcar" tags
      val bicycle = normTag "bicycle" tags
      val foot = normTag "foot" tags
      val boat = normTag "boat" tags
      val cycleway = normTag "cycleway" tags
      fun isIn xs s = List.exists (fn x => x = s) xs
    in
      case profile of
        GN.Drive =>
          (case hw of
             NONE => (NONE, false)
           | SOME h =>
               if isIn ["footway", "cycleway", "path", "steps", "pedestrian",
                        "corridor", "bridleway", "proposed", "construction", "raceway"] h
               then (SOME h, false)
               else
                 let
                   val eff = resolveAccessHierarchy [motorcar, motorVeh, vehicle, access]
                 in
                   case eff of
                     SOME false => (SOME h, false)
                   | _ => (SOME h, true)
                 end)
      | GN.Bike =>
          let
            val eff = resolveAccessHierarchy [bicycle, vehicle, access]
          in
            case hw of
              SOME h =>
                if isIn ["motorway", "motorway_link", "proposed", "construction"] h
                   andalso not (case bicycle of SOME v => isAllowedVal v | NONE => false)
                then (SOME h, false)
                else if eff = SOME false then (SOME h, false)
                else (SOME h, true)
            | NONE =>
                (case cycleway of
                   SOME cw =>
                     if cw = "" orelse cw = "no" orelse cw = "none" orelse eff = SOME false then
                       (NONE, false)
                     else (SOME "cycleway", true)
                 | NONE => (NONE, false))
          end
      | GN.Foot =>
          (case hw of
             SOME h =>
               let
                 val eff = resolveAccessHierarchy [foot, access]
               in
                 if isIn ["motorway", "motorway_link", "proposed", "construction"] h
                    andalso not (case foot of SOME v => isAllowedVal v | NONE => false)
                 then (SOME h, false)
                 else if eff = SOME false then (SOME h, false)
                 else (SOME h, true)
               end
           | NONE => (NONE, false))
      | GN.Boat =>
          let
            val eff = resolveAccessHierarchy [boat, access]
          in
            case ww of
              SOME w =>
                if isIn ["river", "canal", "stream", "fairway", "tidal_channel"] w
                   andalso eff <> SOME false
                then (SOME w, true)
                else (SOME w, false)
            | NONE =>
                if route = SOME "ferry" andalso eff <> SOME false then (SOME "ferry", true)
                else (NONE, false)
          end
      | GN.AllModes =>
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

  fun parseOnewayValue (v : string) : (bool * bool) option =
    if v = "yes" orelse v = "true" orelse v = "1" then SOME (true, false)
    else if v = "-1" orelse v = "reverse" then SOME (false, true)
    else if v = "no" orelse v = "false" orelse v = "0" then SOME (true, true)
    else NONE

  fun wayDirection (profile : GN.access_mode, tags : (string * string) list) : bool * bool =
    let
      val ow = normTag "oneway" tags
      val owFoot = normTag "oneway:foot" tags
      val owBike = normTag "oneway:bicycle" tags
      val hw = normTag "highway" tags
      val junc = normTag "junction" tags
      fun roadFallback () =
        case Option.mapPartial parseOnewayValue ow of
          SOME dir => dir
        | NONE =>
            if junc = SOME "roundabout" orelse hw = SOME "motorway" orelse hw = SOME "motorway_link" then
              (true, false)
            else (true, true)
    in
      case profile of
        GN.Foot =>
          Option.getOpt (Option.mapPartial parseOnewayValue owFoot, (true, true))
      | GN.Bike =>
          (case Option.mapPartial parseOnewayValue owBike of
             SOME dir => dir
           | NONE => roadFallback ())
      | GN.Boat =>
          Option.getOpt (Option.mapPartial parseOnewayValue ow, (true, true))
      | GN.Drive => roadFallback ()
      | GN.AllModes => roadFallback ()
    end

  fun parseRestrictionKind (profile : GN.access_mode, tags : (string * string) list) : GN.restriction_kind option =
    let
      val exceptList =
        case normTag "except" tags of
          SOME ex => splitSemi ex
        | NONE => []
      fun isExempt modes =
        List.exists (fn m => List.exists (fn e => e = m) exceptList) modes
      val rVal =
        case profile of
          GN.Drive =>
            (case normTag "restriction:motorcar" tags of
               SOME v => SOME v
             | NONE =>
                 case normTag "restriction:motor_vehicle" tags of
                   SOME v => SOME v
                 | NONE =>
                     case normTag "restriction:vehicle" tags of
                       SOME v => SOME v
                     | NONE =>
                         if isExempt ["motorcar", "motor_vehicle", "vehicle"] then NONE
                         else normTag "restriction" tags)
        | GN.Bike =>
            (case normTag "restriction:bicycle" tags of
               SOME v => SOME v
             | NONE =>
                 case normTag "restriction:vehicle" tags of
                   SOME v => SOME v
                 | NONE =>
                     if isExempt ["bicycle", "vehicle"] then NONE
                     else normTag "restriction" tags)
        | GN.Foot => normTag "restriction:foot" tags
        | GN.Boat => normTag "restriction:boat" tags
        | GN.AllModes => normTag "restriction" tags
    in
      case rVal of
        SOME "no_left_turn" => SOME GN.NoLeftTurn
      | SOME "no_right_turn" => SOME GN.NoRightTurn
      | SOME "no_u_turn" => SOME GN.NoUTurn
      | SOME "no_straight_on" => SOME GN.NoStraightOn
      | SOME "only_straight_on" => SOME GN.OnlyStraightOn
      | SOME "only_left_turn" => SOME GN.OnlyLeftTurn
      | SOME "only_right_turn" => SOME GN.OnlyRightTurn
      | _ => NONE
    end

  fun isVisibleInfo (infoOpt : Osm.info option) : bool =
    case infoOpt of
      SOME {visible = SOME false, ...} => false
    | _ => true

  (* Split a way's node refs into maximal contiguous runs of valid node IDs,
     collapsing consecutive duplicate node IDs within each run. *)
  fun splitValidRuns (osmNodes : G.coord InfMap.map, refs : IntInf.int vector) : IntInf.int vector list =
    let
      val len = Vector.length refs
      fun flushRun (curRev, runsRev) =
        let val run = List.rev curRev in
          if List.length run >= 2 then Vector.fromList run :: runsRev
          else runsRev
        end
      fun loop (i, curRev, runsRev) =
        if i >= len then List.rev (flushRun (curRev, runsRev))
        else
          let val nid = Vector.sub (refs, i) in
            if InfMap.member (osmNodes, nid) then
              case curRev of
                prev :: _ =>
                  if prev = nid then loop (i + 1, curRev, runsRev)
                  else loop (i + 1, nid :: curRev, runsRev)
              | [] => loop (i + 1, [nid], runsRev)
            else
              loop (i + 1, [], flushRun (curRev, runsRev))
          end
    in
      loop (0, [], [])
    end

  fun fromOsmWith (opts : GN.build_options) (doc : Osm.document) : GN.t =
    let
      val _ = GN.resolveSpeedKmh (opts, [], NONE)
      val osmNodes = List.foldl (fn (n : Osm.node, m) =>
        if not (isVisibleInfo (#info n)) then m
        else if Real.isFinite (#lat n) andalso Real.isFinite (#lon n)
           andalso #lat n >= ~90.0 andalso #lat n <= 90.0
           andalso #lon n >= ~180.0 andalso #lon n <= 180.0
        then InfMap.insert (m, #id n, G.xy (#lon n, #lat n))
        else E.fail (E.InvalidGeometry, "invalid OSM node coordinate")) InfMap.empty (#nodes doc)

      val retainedWays = List.concat (List.map (fn (w : Osm.way) =>
        if not (isVisibleInfo (#info w)) then []
        else
          let
            val (clsOpt, ok) = wayClassAndAccess (#profile opts, #tags w)
          in
            if not ok then []
            else
              List.map (fn run => (w, clsOpt, run)) (splitValidRuns (osmNodes, #refs w))
          end) (#ways doc))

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

      val nodeMapRef : GN.node_id InfMap.map ref = ref InfMap.empty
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

      val segsRef = ref ([] : GN.segment_spec list)
      val () = List.app (fn (w, clsOpt, refs) =>
        let
          val len = Vector.length refs
          val (fwd, rev) = wayDirection (#profile opts, #tags w)
          val spdKmh = GN.resolveSpeedKmh (opts, #tags w, clsOpt)
          val nm = findTag "name" (#tags w)
          fun emitSub (startIdx, endIdx) =
            let
              val srcOsm = Vector.sub (refs, startIdx)
              val dstOsm = Vector.sub (refs, endIdx)
            in
              if srcOsm = dstOsm andalso endIdx = startIdx + 1 then ()
              else
                let
                  val srcId = ensureNode srcOsm
                  val dstId = ensureNode dstOsm
                  val cs = Vector.tabulate (endIdx - startIdx + 1, fn k =>
                    InfMap.lookup (osmNodes, Vector.sub (refs, startIdx + k)))
                in
                  segsRef := {
                    src = srcId, dst = dstId, coords = cs,
                    forward = fwd, reverse = rev, speedKmh = spdKmh,
                    roadClass = clsOpt, name = nm, tags = #tags w,
                    wayId = SOME (#id w)
                  } :: !segsRef
                end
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
        if not (isVisibleInfo (#info rel)) then NONE
        else if normTag "type" (#tags rel) <> SOME "restriction" then NONE
        else
          case parseRestrictionKind (#profile opts, #tags rel) of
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
      GN.fromSegments {
        nodes = DynArray.toVector nodeCoordsDyn,
        segments = List.rev (!segsRef),
        wayRestrictions = rawRestrictions
      }
    end

  fun fromOsm doc = fromOsmWith GN.defaultBuildOptions doc
  fun fromOsmPbfWith opts bytes = fromOsmWith opts (Osm.decodePbf bytes)
  fun fromOsmPbf bytes = fromOsmPbfWith GN.defaultBuildOptions bytes
  fun fromOsmXmlWith opts xml = fromOsmWith opts (Osm.decodeXml xml)
  fun fromOsmXml xml = fromOsmXmlWith GN.defaultBuildOptions xml
  fun fromOsmFileWith opts (fmt, path) = fromOsmWith opts (Osm.readFile fmt path)
  fun fromOsmFile (fmt, path) = fromOsmFileWith GN.defaultBuildOptions (fmt, path)

  fun jsonScalarToString (v : Json.value) : string option =
    case v of
      Json.String s => SOME s
    | Json.Number s => SOME s
    | Json.Bool true => SOME "true"
    | Json.Bool false => SOME "false"
    | _ => NONE

  fun parseStrictFiniteReal (raw : string) : real option =
    let
      val s = trimStr raw
    in
      if String.size s = 0 orelse CharVector.exists (fn c => c = #"~") s then NONE
      else
        case Real.scan Substring.getc (Substring.full s) of
          SOME (v, rest) =>
            if Substring.isEmpty rest andalso Real.isFinite v then SOME v
            else NONE
        | NONE => NONE
    end

  datatype oneway_mode = Bidir | OneWayFwd | OneWayRev

  fun parseOnewayProp (props : (string * Json.value) list) : oneway_mode =
    case List.find (fn (pk, _) => pk = "oneway") props of
      SOME (_, Json.Bool true) => OneWayFwd
    | SOME (_, Json.Bool false) => Bidir
    | SOME (_, Json.Number s) =>
        let val ls = trimStr s in
          if ls = "1" then OneWayFwd
          else if ls = "-1" then OneWayRev
          else Bidir
        end
    | SOME (_, Json.String s) =>
        (case parseOnewayValue (lowerStr (trimStr s)) of
           SOME (true, false) => OneWayFwd
         | SOME (false, true) => OneWayRev
         | _ => Bidir)
    | _ => Bidir

  fun parseAccessProp (props : (string * Json.value) list) : bool =
    case List.find (fn (pk, _) => pk = "access") props of
      SOME (_, Json.Bool b) => b
    | SOME (_, Json.Number s) =>
        let val ls = trimStr s in ls <> "0" end
    | SOME (_, Json.String s) =>
        let val ls = lowerStr (trimStr s) in
          if ls = "no" orelse ls = "false" orelse ls = "0" orelse ls = "private" then false
          else true
        end
    | _ => true

  fun parseSpeedWithUnit (raw : string) : real option =
    let
      val s = lowerStr (trimStr raw)
      fun stripSuffix suf =
        if String.isSuffix suf s then
          SOME (trimStr (String.substring (s, 0, String.size s - String.size suf)))
        else NONE
    in
      if s = "" orelse s = "none" orelse s = "signals" orelse s = "walk"
         orelse s = "variable" orelse s = "implicit" orelse s = "national"
      then NONE
      else
        let
          val (numPart, mult) =
            case stripSuffix "mph" of
              SOME p => (p, 1.609344)
            | NONE =>
                (case stripSuffix "knots" of
                   SOME p => (p, 1.852)
                 | NONE =>
                     (case stripSuffix "kt" of
                        SOME p => (p, 1.852)
                      | NONE =>
                          (case stripSuffix "km/h" of
                             SOME p => (p, 1.0)
                           | NONE =>
                               (case stripSuffix "kmh" of
                                  SOME p => (p, 1.0)
                                | NONE =>
                                    (case stripSuffix "kph" of
                                       SOME p => (p, 1.0)
                                     | NONE => (s, 1.0))))))
        in
          case parseStrictFiniteReal numPart of
            SOME v =>
              if v > 0.0 andalso Real.isFinite (v * mult) then SOME (v * mult)
              else E.fail (E.InvalidGeometry, "invalid maxspeed value")
          | NONE => NONE
        end
    end

  fun parseMaxSpeedProp (props : (string * Json.value) list) : real option =
    case List.find (fn (pk, _) => pk = "maxSpeedKmh") props of
      SOME (_, Json.Number s) =>
        (case parseStrictFiniteReal s of
           SOME v =>
             if v > 0.0 then SOME v
             else E.fail (E.InvalidGeometry, "maxSpeedKmh must be positive and finite")
         | NONE => E.fail (E.InvalidGeometry, "invalid maxSpeedKmh number"))
    | SOME (_, Json.String s) =>
        (case parseStrictFiniteReal s of
           SOME v =>
             if v > 0.0 then SOME v
             else E.fail (E.InvalidGeometry, "maxSpeedKmh must be positive and finite")
         | NONE => E.fail (E.InvalidGeometry, "invalid maxSpeedKmh value"))
    | SOME (_, Json.Null) => NONE
    | SOME _ => E.fail (E.InvalidGeometry, "maxSpeedKmh must be a number or numeric string")
    | NONE =>
        (case List.find (fn (pk, _) => pk = "maxspeed") props of
           SOME (_, Json.Number s) =>
             (case parseStrictFiniteReal s of
                SOME v =>
                  if v > 0.0 then SOME v
                  else E.fail (E.InvalidGeometry, "maxspeed must be positive and finite")
              | NONE => E.fail (E.InvalidGeometry, "invalid maxspeed number"))
         | SOME (_, Json.String s) => parseSpeedWithUnit s
         | _ => NONE)

  fun revCoords (cs : G.coord vector) : G.coord vector =
    let val n = Vector.length cs in
      Vector.tabulate (n, fn i => Vector.sub (cs, n - 1 - i))
    end

  fun reverseGeomLines (g : G.t) : G.t =
    let
      fun revGm (gm : G.geom) : G.geom =
        case gm of
          G.LineString cs => G.LineString (revCoords cs)
        | G.MultiLineString ls => G.MultiLineString (Vector.map revCoords ls)
        | G.GeometryCollection gs => G.GeometryCollection (Vector.map revGm gs)
        | other => other
    in
      G.make (#srid g) (#dim g) (revGm (#geom g))
    end

  fun featureToEdgeAttrs (props : (string * Json.value) list) : GN.edge_attrs * bool =
    let
      val tags = List.mapPartial (fn (k, v) =>
        Option.map (fn sv => (k, sv)) (jsonScalarToString v)) props
      val nm = findTag "name" tags
      val cls =
        case findTag "roadClass" tags of
          SOME c => SOME c
        | NONE =>
            (case findTag "highway" tags of
               SOME h => SOME h
             | NONE => findTag "waterway" tags)
      val owMode = parseOnewayProp props
      val (oneway, revGeom) =
        case owMode of
          Bidir => (false, false)
        | OneWayFwd => (true, false)
        | OneWayRev => (true, true)
      val spd = parseMaxSpeedProp props
      val access = parseAccessProp props
    in
      ({
        name = nm,
        roadClass = cls,
        oneway = oneway,
        maxSpeedKmh = spd,
        access = access,
        tags = tags
      }, revGeom)
    end

  fun fromGeoJsonWith (opts : GN.build_options) (obj : GeoJson.object) : GN.t =
    let
      fun convertFeature (f : GeoJson.feature) : (G.t * GN.edge_attrs) option =
        case #geometry f of
          NONE => NONE
        | SOME g =>
            let
              val (attrs, revGeom) = featureToEdgeAttrs (#properties f)
              val g' = if revGeom then reverseGeomLines g else g
            in
              SOME (g', attrs)
            end
      val items =
        case obj of
          GeoJson.GeomObject {geometry, ...} => [(geometry, GN.defaultEdgeAttrs)]
        | GeoJson.FeatureObject f =>
            (case convertFeature f of SOME x => [x] | NONE => [])
        | GeoJson.FeatureCollectionObject {features, ...} =>
            List.mapPartial convertFeature features
    in
      GN.fromGeomsWith opts items
    end

  fun fromGeoJson obj = fromGeoJsonWith GN.defaultBuildOptions obj

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then "0"
    else if Real.== (x, 0.0) then "0.0"
    else
      let val s = Real.toString x
      in String.map (fn #"~" => #"-" | c => c) s end

  fun fmtInt (n : int) : string =
    String.map (fn #"~" => #"-" | c => c) (Int.toString n)

  fun routeToGeoJson (r : GR.route_result) : GeoJson.object =
    GeoJson.FeatureObject {
      id = NONE,
      geometry = SOME (#geom r),
      properties = [
        ("cost", Json.Number (fmtReal (#cost r))),
        ("distance_m", Json.Number (fmtReal (#distanceMeters r))),
        ("duration_s", Json.Number (fmtReal (#durationSec r))),
        ("explored_count", Json.Number (fmtInt (#exploredCount r)))
      ],
      bbox = NONE,
      foreign = []
    }
end
