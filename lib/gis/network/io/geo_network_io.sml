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

  fun lowerStr (s : string) : string = String.map Char.toLower s

  fun wayClassAndAccess (profile : GN.access_mode, tags : (string * string) list) : (string option * bool) =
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
        GN.Drive =>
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
      | GN.Bike =>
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
      | GN.Foot =>
          (case hw of
             SOME h =>
               if isIn ["motorway", "motorway_link", "proposed", "construction"] h
                  andalso foot <> SOME "yes"
               then (SOME h, false)
               else if foot = SOME "no" orelse (blockedAccess andalso foot <> SOME "yes") then
                 (SOME h, false)
               else (SOME h, true)
           | NONE => (NONE, false))
      | GN.Boat =>
          (case ww of
             SOME w =>
               if isIn ["river", "canal", "stream", "fairway", "tidal_channel"] w
                  andalso not blockedAccess
               then (SOME w, true)
               else (SOME w, false)
           | NONE =>
               if route = SOME "ferry" andalso not blockedAccess then (SOME "ferry", true)
               else (NONE, false))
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

  fun wayDirection (profile : GN.access_mode, tags : (string * string) list) : bool * bool =
    let
      val ow = Option.map lowerStr (findTag "oneway" tags)
      val owFoot = Option.map lowerStr (findTag "oneway:foot" tags)
      val hw = Option.map lowerStr (findTag "highway" tags)
      val junc = Option.map lowerStr (findTag "junction" tags)
    in
      case profile of
        GN.Foot =>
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

  fun parseRestrictionKind (tags : (string * string) list) : GN.restriction_kind option =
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
        SOME "no_left_turn" => SOME GN.NoLeftTurn
      | SOME "no_right_turn" => SOME GN.NoRightTurn
      | SOME "no_u_turn" => SOME GN.NoUTurn
      | SOME "no_straight_on" => SOME GN.NoStraightOn
      | SOME "only_straight_on" => SOME GN.OnlyStraightOn
      | SOME "only_left_turn" => SOME GN.OnlyLeftTurn
      | SOME "only_right_turn" => SOME GN.OnlyRightTurn
      | _ => NONE
    end

  fun fromOsmWith (opts : GN.build_options) (doc : Osm.document) : GN.t =
    let
      val _ = GN.resolveSpeedKmh (opts, [], NONE)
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

  fun parseBoolProp (props : (string * Json.value) list, k : string) : bool option =
    case List.find (fn (pk, _) => pk = k) props of
      SOME (_, Json.Bool b) => SOME b
    | SOME (_, Json.String s) =>
        let val ls = lowerStr s in
          if ls = "yes" orelse ls = "true" orelse ls = "1" then SOME true
          else if ls = "no" orelse ls = "false" orelse ls = "0" then SOME false
          else NONE
        end
    | _ => NONE

  fun parseRealProp (props : (string * Json.value) list, k : string) : real option =
    case List.find (fn (pk, _) => pk = k) props of
      SOME (_, Json.Number s) =>
        Real.fromString (String.map (fn #"-" => #"~" | c => c) s)
    | SOME (_, Json.String s) =>
        Real.fromString (String.map (fn #"-" => #"~" | c => c) s)
    | _ => NONE

  fun featureToEdgeAttrs (props : (string * Json.value) list) : GN.edge_attrs =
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
      val oneway = Option.getOpt (parseBoolProp (props, "oneway"), false)
      val spd =
        case parseRealProp (props, "maxSpeedKmh") of
          SOME r => SOME r
        | NONE => parseRealProp (props, "maxspeed")
      val access = Option.getOpt (parseBoolProp (props, "access"), true)
    in
      {
        name = nm,
        roadClass = cls,
        oneway = oneway,
        maxSpeedKmh = spd,
        access = access,
        tags = tags
      }
    end

  fun fromGeoJsonWith (opts : GN.build_options) (obj : GeoJson.object) : GN.t =
    let
      val items =
        case obj of
          GeoJson.GeomObject {geometry, ...} => [(geometry, GN.defaultEdgeAttrs)]
        | GeoJson.FeatureObject f =>
            (case #geometry f of
               SOME g => [(g, featureToEdgeAttrs (#properties f))]
             | NONE => [])
        | GeoJson.FeatureCollectionObject {features, ...} =>
            List.mapPartial (fn f =>
              case #geometry f of
                SOME g => SOME (g, featureToEdgeAttrs (#properties f))
              | NONE => NONE) features
    in
      GN.fromGeomsWith opts items
    end

  fun fromGeoJson obj = fromGeoJsonWith GN.defaultBuildOptions obj

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then "0"
    else
      let val s = Real.toString x
      in String.map (fn #"~" => #"-" | c => c) s end

  fun routeToGeoJson (r : GR.route_result) : GeoJson.object =
    GeoJson.FeatureObject {
      id = NONE,
      geometry = SOME (#geom r),
      properties = [
        ("cost", Json.Number (fmtReal (#cost r))),
        ("distance_m", Json.Number (fmtReal (#distanceMeters r))),
        ("duration_s", Json.Number (fmtReal (#durationSec r))),
        ("explored_count", Json.Number (Int.toString (#exploredCount r)))
      ],
      bbox = NONE,
      foreign = []
    }
end
