(* RFC 7946 GeoJSON and RFC 8142 GeoJSON Text Sequences / NDJSON streaming codec.

   Implements: GEO_JSON *)
structure GeoJson :> GEO_JSON =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure Ov = GeoOverlay

  datatype feature_id =
      StringId of string
    | NumberId of string

  type feature = {
    id : feature_id option,
    geometry : G.t option,
    properties : (string * Json.value) list,
    bbox : G.bbox option,
    foreign : (string * Json.value) list
  }

  type feature_collection = {
    features : feature list,
    bbox : G.bbox option,
    foreign : (string * Json.value) list
  }

  datatype object =
      GeomObject of {
        geometry : G.t,
        bbox : G.bbox option,
        foreign : (string * Json.value) list
      }
    | FeatureObject of feature
    | FeatureCollectionObject of feature_collection

  datatype seq_format = GeoJsonSeq | Ndjson

  type options = {
    limits : L.limits,
    normalizeWinding : bool,
    splitAntimeridian : bool,
    emitBbox : bool,
    precision : int option
  }

  val defaultOptions : options = {
    limits = L.defaults,
    normalizeWinding = false,
    splitAntimeridian = false,
    emitBbox = false,
    precision = NONE
  }

  val strictRfc7946Options : options = {
    limits = L.defaults,
    normalizeWinding = true,
    splitAntimeridian = true,
    emitBbox = false,
    precision = NONE
  }

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failFmtDet (msg, det) = E.failDetail (E.FormatError, msg, det)
  fun failLim msg = E.fail (E.LimitExceeded, msg)

  fun mapJsonError (e : JsonPos.error) =
    case #category e of
      JsonPos.Limit => failLim (JsonPos.formatError e)
    | _ => failFmt (JsonPos.formatError e)

  val maxPlatIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w30), IntInf.fromInt 1)

  fun clampBytesInt (x : IntInf.int) : int =
    if IntInf.<= (x, IntInf.fromInt 0) then 0
    else if IntInf.> (x, maxPlatIntInf) then IntInf.toInt maxPlatIntInf
    else IntInf.toInt x

  fun makeJsonConfig (lim : L.limits) (boundedInput : bool) : JsonConfig.config =
    let
      val _ = L.validate lim
      val maxB = clampBytesInt (#maxInputBytes lim)
      val jlim : JsonConfig.limits = {
        maxDepth = SOME (#maxNestingDepth lim),
        maxStringBytes = SOME maxB,
        maxNumberBytes = SOME 256,
        maxArrayItems = SOME (Int.max (#maxCoords lim, #maxParts lim) + 64),
        maxObjectMembers = SOME (Int.max (#maxParts lim, 4096)),
        maxInputBytes = if boundedInput then SOME maxB else NONE,
        maxPatchCopyNodes = NONE
      }
    in
      JsonConfig.withLimits jlim JsonConfig.rfc8259
    end

  fun makeFeature (geometry, properties) : feature = {
    id = NONE,
    geometry = geometry,
    properties = properties,
    bbox = NONE,
    foreign = []
  }

  fun makeFeatureCollection features : feature_collection = {
    features = features,
    bbox = NONE,
    foreign = []
  }

  fun jsonPropToString (Json.String s) = s
    | jsonPropToString Json.Null = ""
    | jsonPropToString (Json.Bool true) = "true"
    | jsonPropToString (Json.Bool false) = "false"
    | jsonPropToString (Json.Number s) = s
    | jsonPropToString v = Json.encode v

  fun toGeoGeomFeature (f : feature) : G.feature =
    let
      val idOpt =
        case #id f of
          NONE => NONE
        | SOME (StringId s) => SOME s
        | SOME (NumberId s) => SOME s
      val props = List.map (fn (k, v) => (k, jsonPropToString v)) (#properties f)
    in
      {id = idOpt, geometry = #geometry f, props = props}
    end

  fun fromGeoGeomFeature (f : G.feature) : feature = {
    id = Option.map StringId (#id f),
    geometry = #geometry f,
    properties = List.map (fn (k, v) => (k, Json.String v)) (#props f),
    bbox = NONE,
    foreign = []
  }

  (* ---- Number formatting & ring winding helpers ---- *)

  fun fmtCoordReal (precOpt : int option) (x : real) : string =
    if not (Real.isFinite x) then
      E.fail (E.InvalidGeometry, "GeoJSON coordinate must be finite")
    else
      let
        val clean = if Real.abs x < 1.0e~15 then 0.0 else x
        val raw =
          case precOpt of
            SOME p =>
              let
                val p' = Int.max (0, Int.min (15, p))
                val s = Real.fmt (StringCvt.FIX (SOME p')) clean
              in
                if p' = 0 then s
                else
                  let
                    val sz = String.size s
                    fun trimZeros i =
                      if i > 0 andalso String.sub (s, i - 1) = #"0" then trimZeros (i - 1)
                      else if i > 0 andalso String.sub (s, i - 1) = #"." then i - 1
                      else i
                  in
                    String.substring (s, 0, trimZeros sz)
                  end
              end
          | NONE => Real.fmt (StringCvt.GEN (SOME 15)) clean
        val fixed = String.map (fn #"~" => #"-" | c => c) raw
        val noDotZero =
          if String.isSuffix ".0" fixed andalso String.size fixed > 2 then
            String.substring (fixed, 0, String.size fixed - 2)
          else fixed
      in
        if noDotZero = "-0" orelse noDotZero = "-0.0" then "0"
        else noDotZero
      end

  fun realJson (precOpt : int option) (x : real) : Json.value =
    Json.Number (fmtCoordReal precOpt x)

  fun signedArea (ring : G.coord vector) : real =
    let
      val n = Vector.length ring
    in
      if n < 3 then 0.0
      else
        let
          fun loop (i, acc) =
            if i >= n then acc * 0.5
            else
              let
                val j = if i + 1 = n then 0 else i + 1
                val p = Vector.sub (ring, i)
                val q = Vector.sub (ring, j)
              in
                loop (i + 1, acc + (#x p * #y q - #x q * #y p))
              end
        in
          loop (0, 0.0)
        end
    end

  fun closeRing (ring : G.coord vector) : G.coord vector =
    let
      val n = Vector.length ring
    in
      if n = 0 then ring
      else
        let
          val p0 = Vector.sub (ring, 0)
          val pn = Vector.sub (ring, n - 1)
        in
          if G.coordEqual (p0, pn) then ring
          else Vector.tabulate (n + 1, fn i => if i = n then p0 else Vector.sub (ring, i))
        end
    end

  fun revVec v =
    let val n = Vector.length v
    in Vector.tabulate (n, fn i => Vector.sub (v, n - 1 - i)) end

  fun orientRing (ccw : bool) (ring : G.coord vector) : G.coord vector =
    let
      val closed = closeRing ring
      val n = Vector.length closed
    in
      if n < 4 then closed
      else
        let val a = signedArea closed
        in
          if (ccw andalso a < 0.0) orelse (not ccw andalso a > 0.0) then
            revVec closed
          else
            closed
        end
    end

  fun orientPoly ({exterior, holes} : {exterior : G.coord vector, holes : G.coord vector vector}) =
    {exterior = orientRing true exterior, holes = Vector.map (orientRing false) holes}

  fun normalizeWindingGeom (g : G.t) : G.t =
    let
      fun go gm =
        case gm of
          G.Polygon NONE => G.Polygon NONE
        | G.Polygon (SOME p) => G.Polygon (SOME (orientPoly p))
        | G.MultiPolygon ps => G.MultiPolygon (Vector.map orientPoly ps)
        | G.GeometryCollection gs => G.GeometryCollection (Vector.map go gs)
        | other => other
    in
      G.make (#srid g) (#dim g) (go (#geom g))
    end

  fun applyNormOpts (opts : options) (g : G.t) : G.t =
    let
      val g1 = if #splitAntimeridian opts then Ov.cutAntimeridian g else g
      val g2 = if #normalizeWinding opts then normalizeWindingGeom g1 else g1
    in
      g2
    end

  (* ---- Decoding Json.value -> GeoJson.object ---- *)

  fun extractStringMember (key, entries) =
    case List.find (fn (k, _) => k = key) entries of
      SOME (_, Json.String s) => SOME s
    | SOME (_, _) => failFmtDet ("expected string for member", key)
    | NONE => NONE

  fun extractMember (key, entries) =
    case List.find (fn (k, _) => k = key) entries of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun filterForeign (reserved : string list) (entries : (string * Json.value) list) =
    List.filter (fn (k, _) => not (List.exists (fn r => r = k) reserved)) entries

  fun hasDuplicateKey (keys : string list) (entries : (string * Json.value) list) : string option =
    let
      fun loop (_, []) = NONE
        | loop (seen, (k, _) :: rest) =
            if List.exists (fn r => r = k) keys then
              if List.exists (fn s => s = k) seen then SOME k
              else loop (k :: seen, rest)
            else loop (seen, rest)
    in
      loop ([], entries)
    end

  fun checkNoDuplicateKeys (keys : string list) (entries : (string * Json.value) list) : unit =
    case hasDuplicateKey keys entries of
      SOME k => failFmtDet ("duplicate GeoJSON member", k)
    | NONE => ()

  fun isStrictJsonNum (s : string) : bool =
    let
      val n = String.size s
      fun dig i = i < n andalso Char.isDigit (String.sub (s, i))
      fun skipDigits i = if dig i then skipDigits (i + 1) else i
      fun checkExp i =
        if i = n then true
        else if String.sub (s, i) = #"e" orelse String.sub (s, i) = #"E" then
          let
            val i1 =
              if i + 1 < n andalso (String.sub (s, i + 1) = #"+" orelse String.sub (s, i + 1) = #"-")
              then i + 2 else i + 1
          in
            dig i1 andalso skipDigits i1 = n
          end
        else false
      fun checkFrac i =
        if i = n then true
        else if String.sub (s, i) = #"." then
          dig (i + 1) andalso checkExp (skipDigits (i + 1))
        else checkExp i
    in
      if n = 0 then false
      else
        let val i0 = if String.sub (s, 0) = #"-" then 1 else 0 in
          if i0 >= n then false
          else if String.sub (s, i0) = #"0" then checkFrac (i0 + 1)
          else if dig i0 then checkFrac (skipDigits i0)
          else false
        end
    end

  fun parseNumberReal (v : Json.value) : real =
    case v of
      Json.Number s =>
        if not (isStrictJsonNum s) then
          failFmt ("invalid number in GeoJSON: " ^ s)
        else
          let val s1 = String.map (fn #"-" => #"~" | c => c) s in
            case Real.scan Substring.getc (Substring.full s1) of
              SOME (r, rest) =>
                if Substring.isEmpty rest andalso Real.isFinite r then r
                else failFmt ("non-finite number in GeoJSON: " ^ s)
            | NONE => failFmt ("invalid number in GeoJSON: " ^ s)
          end
    | _ => failFmt "expected JSON number in GeoJSON coordinate or bbox"

  fun parseBbox (v : Json.value) : G.bbox =
    case v of
      Json.Array [x0, y0, x1, y1] =>
        let
          val minX = parseNumberReal x0
          val minY = parseNumberReal y0
          val maxX = parseNumberReal x1
          val maxY = parseNumberReal y1
        in
          if minY > maxY then failFmt "GeoJSON bbox minY exceeds maxY"
          else {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
        end
    | Json.Array [x0, y0, z0, x1, y1, z1] =>
        let
          val minX = parseNumberReal x0
          val minY = parseNumberReal y0
          val _ = parseNumberReal z0
          val maxX = parseNumberReal x1
          val maxY = parseNumberReal y1
          val _ = parseNumberReal z1
        in
          if minY > maxY then failFmt "GeoJSON bbox minY exceeds maxY"
          else {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
        end
    | _ => failFmt "GeoJSON bbox must be a 4- or 6-element numeric array"

  fun parseBboxMember entries =
    case extractMember ("bbox", entries) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME v => SOME (parseBbox v)

  type decode_state = {
    coords : int ref,
    rings : int ref,
    parts : int ref
  }

  fun newDecodeState () : decode_state = {
    coords = ref 0,
    rings = ref 0,
    parts = ref 0
  }

  fun parsePosition (lim : L.limits, st : decode_state) (v : Json.value) : G.coord =
    let
      val _ = #coords st := !(#coords st) + 1
      val _ = L.checkCoords (lim, !(#coords st))
    in
      case v of
        Json.Array (xv :: yv :: rest) =>
          let
            val x = parseNumberReal xv
            val y = parseNumberReal yv
          in
            case rest of
              [] => G.xy (x, y)
            | zv :: extra =>
                let
                  val z = parseNumberReal zv
                  val _ = List.app (fn ev => ignore (parseNumberReal ev)) extra
                in
                  G.xyz (x, y, z)
                end
          end
      | _ => failFmt "GeoJSON position must be an array of at least 2 numbers"
    end

  fun parseCoordSeq (lim, st) (v : Json.value) : G.coord vector =
    case v of
      Json.Array vs =>
        let
          val n = List.length vs
          val _ = L.checkCoords (lim, !(#coords st) + n)
        in
          Vector.fromList (List.map (parsePosition (lim, st)) vs)
        end
    | _ => failFmt "expected JSON array of positions"

  fun parseLineCoords (lim, st) (v : Json.value) : G.coord vector =
    let
      val cs = parseCoordSeq (lim, st) v
    in
      if Vector.length cs = 1 then
        failFmt "GeoJSON LineString must have 0 or at least 2 positions"
      else cs
    end

  fun parseLinearRing (lim, st) (v : Json.value) : G.coord vector =
    let
      val _ = #rings st := !(#rings st) + 1
      val _ = L.checkRings (lim, !(#rings st))
      val ring = parseCoordSeq (lim, st) v
      val n = Vector.length ring
    in
      if n < 4 then
        failFmt "GeoJSON LinearRing must contain at least 4 positions"
      else if not (G.coordEqual (Vector.sub (ring, 0), Vector.sub (ring, n - 1))) then
        failFmt "GeoJSON LinearRing must be closed (first and last positions must match)"
      else
        ring
    end

  fun parsePolygonRings (lim, st) (v : Json.value) :
      {exterior : G.coord vector, holes : G.coord vector vector} option =
    case v of
      Json.Array [] => NONE
    | Json.Array (ext :: holes) =>
        let
          val _ = L.checkRings (lim, !(#rings st) + 1 + List.length holes)
          val extRing = parseLinearRing (lim, st) ext
          val holeVec = Vector.fromList (List.map (parseLinearRing (lim, st)) holes)
        in
          SOME {exterior = extRing, holes = holeVec}
        end
    | _ => failFmt "Polygon coordinates must be an array of linear rings"

  fun inferDimFromCoords (cs : G.coord vector) : G.dim =
    let
      val n = Vector.length cs
      fun scan (i, z, m) =
        if i >= n then
          (case (z, m) of
             (false, false) => G.XY
           | (true, false) => G.XYZ
           | (false, true) => G.XYM
           | (true, true) => G.XYZM)
        else
          let val c = Vector.sub (cs, i)
          in scan (i + 1, z orelse isSome (#z c), m orelse isSome (#m c)) end
    in
      scan (0, false, false)
    end

  fun geomPayloadFromJsonRaw (opts : options, depth : int, st : decode_state) (v : Json.value) :
      G.t * G.bbox option * (string * Json.value) list =
    let
      val lim = #limits opts
      val _ = L.checkDepth (lim, depth)
      val entries =
        case v of
          Json.Object es => es
        | _ => failFmt "GeoJSON geometry must be a JSON object"
      val _ = checkNoDuplicateKeys ["type", "coordinates", "geometries", "bbox"] entries
      val typ =
        case extractStringMember ("type", entries) of
          SOME s => s
        | NONE => failFmt "GeoJSON geometry missing \"type\" member"
      val bboxOpt = parseBboxMember entries
      val foreign = filterForeign ["type", "coordinates", "geometries", "bbox"] entries
      fun reqCoords () =
        case extractMember ("coordinates", entries) of
          SOME c => c
        | NONE => failFmtDet ("GeoJSON geometry missing \"coordinates\"", typ)
      fun addParts k =
        (#parts st := !(#parts st) + k;
         L.checkParts (lim, !(#parts st)))
      val payload =
        case typ of
          "Point" =>
            (case reqCoords () of
               Json.Array [] => G.Point NONE
             | cv => G.Point (SOME (parsePosition (lim, st) cv)))
        | "MultiPoint" =>
            G.MultiPoint (parseCoordSeq (lim, st) (reqCoords ()))
        | "LineString" =>
            G.LineString (parseLineCoords (lim, st) (reqCoords ()))
        | "MultiLineString" =>
            (case reqCoords () of
               Json.Array ls =>
                 let
                   val _ = addParts (List.length ls)
                 in
                   G.MultiLineString (Vector.fromList (List.map (parseLineCoords (lim, st)) ls))
                 end
             | _ => failFmt "MultiLineString coordinates must be an array of LineStrings")
        | "Polygon" =>
            G.Polygon (parsePolygonRings (lim, st) (reqCoords ()))
        | "MultiPolygon" =>
            (case reqCoords () of
               Json.Array ps =>
                 let
                   val _ = addParts (List.length ps)
                   val polys =
                     List.mapPartial (parsePolygonRings (lim, st)) ps
                 in
                   G.MultiPolygon (Vector.fromList polys)
                 end
             | _ => failFmt "MultiPolygon coordinates must be an array of Polygons")
        | "GeometryCollection" =>
            (case extractMember ("geometries", entries) of
               SOME (Json.Array gs) =>
                 let
                   val _ = addParts (List.length gs)
                   val subGeoms =
                     List.map (fn subV =>
                       let val (gSub, _, _) = geomPayloadFromJsonRaw (opts, depth + 1, st) subV
                       in #geom gSub end) gs
                 in
                   G.GeometryCollection (Vector.fromList subGeoms)
                 end
             | _ => failFmt "GeometryCollection missing \"geometries\" array")
        | other => failFmtDet ("unsupported GeoJSON geometry type", other)
      val raw = G.make NONE G.XY payload
      val dim = inferDimFromCoords (G.toPoints raw)
    in
      (G.make NONE dim payload, bboxOpt, foreign)
    end

  fun geomPayloadFromJson (opts : options, depth : int, st : decode_state) (v : Json.value) :
      G.t * G.bbox option * (string * Json.value) list =
    let
      val (g, bboxOpt, foreign) = geomPayloadFromJsonRaw (opts, depth, st) v
    in
      (applyNormOpts opts g, bboxOpt, foreign)
    end

  fun featureFromEntries (opts : options, depth : int, st : decode_state) (entries : (string * Json.value) list) : feature =
    let
      val _ = checkNoDuplicateKeys ["type", "geometry", "properties", "id", "bbox"] entries
      val idOpt =
        case extractMember ("id", entries) of
          NONE => NONE
        | SOME Json.Null => NONE
        | SOME (Json.String s) => SOME (StringId s)
        | SOME (Json.Number s) =>
            if isStrictJsonNum s then SOME (NumberId s)
            else failFmt ("invalid numeric GeoJSON Feature \"id\": " ^ s)
        | SOME _ => failFmt "GeoJSON Feature \"id\" must be a string or number"
      val geomOpt =
        case extractMember ("geometry", entries) of
          NONE => failFmt "GeoJSON Feature missing \"geometry\" member"
        | SOME Json.Null => NONE
        | SOME gv => SOME (#1 (geomPayloadFromJson (opts, depth + 1, st) gv))
      val props =
        case extractMember ("properties", entries) of
          NONE => failFmt "GeoJSON Feature missing \"properties\" member"
        | SOME Json.Null => []
        | SOME (Json.Object ps) => ps
        | SOME _ => failFmt "GeoJSON Feature \"properties\" must be an object or null"
      val bboxOpt = parseBboxMember entries
      val foreign = filterForeign ["type", "geometry", "properties", "id", "bbox"] entries
    in
      {id = idOpt, geometry = geomOpt, properties = props, bbox = bboxOpt, foreign = foreign}
    end

  fun objectFromJson (opts : options, st : decode_state) (v : Json.value) : object =
    let
      val lim = #limits opts
      val entries =
        case v of
          Json.Object es => es
        | _ => failFmt "GeoJSON root value must be a JSON object"
      val typ =
        case extractStringMember ("type", entries) of
          SOME s => s
        | NONE => failFmt "GeoJSON object missing \"type\" member"
    in
      case typ of
        "Feature" => FeatureObject (featureFromEntries (opts, 1, st) entries)
      | "FeatureCollection" =>
          let
            val _ = checkNoDuplicateKeys ["type", "features", "bbox"] entries
            val fs =
              case extractMember ("features", entries) of
                SOME (Json.Array items) =>
                  let
                    val _ = #parts st := !(#parts st) + List.length items
                    val _ = L.checkParts (lim, !(#parts st))
                    fun parseItem item =
                      case item of
                        Json.Object fEs =>
                          (case extractStringMember ("type", fEs) of
                             SOME "Feature" => featureFromEntries (opts, 2, st) fEs
                           | SOME t => failFmtDet ("expected \"Feature\" inside FeatureCollection", t)
                           | NONE => failFmt "Feature inside FeatureCollection missing \"type\"")
                      | _ => failFmt "FeatureCollection element must be an object"
                  in
                    List.map parseItem items
                  end
              | _ => failFmt "FeatureCollection missing \"features\" array"
            val bboxOpt = parseBboxMember entries
            val foreign = filterForeign ["type", "features", "bbox"] entries
          in
            FeatureCollectionObject {features = fs, bbox = bboxOpt, foreign = foreign}
          end
      | _ =>
          let val (g, bboxOpt, foreign) = geomPayloadFromJson (opts, 1, st) v
          in GeomObject {geometry = g, bbox = bboxOpt, foreign = foreign} end
    end

  fun fromJson opts v =
    (L.validate (#limits opts);
     objectFromJson (opts, newDecodeState ()) v)

  fun geomFromJson opts v =
    (L.validate (#limits opts);
     #1 (geomPayloadFromJson (opts, 1, newDecodeState ()) v))

  (* ---- Encoding GeoJson.object -> Json.value ---- *)

  fun bboxToJson (opts : options) (b : G.bbox) : Json.value =
    let val n = realJson (#precision opts)
    in Json.Array [n (#minX b), n (#minY b), n (#maxX b), n (#maxY b)] end

  fun coordToJson (opts : options) (c : G.coord) : Json.value =
    let
      val n = realJson (#precision opts)
    in
      case #z c of
        NONE => Json.Array [n (#x c), n (#y c)]
      | SOME z => Json.Array [n (#x c), n (#y c), n z]
    end

  fun coordsToJson opts (cs : G.coord vector) : Json.value =
    Json.Array (Vector.foldr (fn (c, acc) => coordToJson opts c :: acc) [] cs)

  fun ringPairToJson opts ({exterior, holes} : {exterior : G.coord vector, holes : G.coord vector vector}) : Json.value =
    let
      val extJ = coordsToJson opts (closeRing exterior)
      val holesJ = Vector.foldr (fn (h, acc) => coordsToJson opts (closeRing h) :: acc) [] holes
    in
      Json.Array (extJ :: holesJ)
    end

  fun geomToJsonFieldsRaw (opts : options) (srid : int option, dim : G.dim, gm : G.geom) : (string * Json.value) list =
    case gm of
      G.Point NONE =>
        [("type", Json.String "Point"), ("coordinates", Json.Array [])]
    | G.Point (SOME c) =>
        [("type", Json.String "Point"), ("coordinates", coordToJson opts c)]
    | G.LineString cs =>
        [("type", Json.String "LineString"), ("coordinates", coordsToJson opts cs)]
    | G.Polygon NONE =>
        [("type", Json.String "Polygon"), ("coordinates", Json.Array [])]
    | G.Polygon (SOME p) =>
        [("type", Json.String "Polygon"), ("coordinates", ringPairToJson opts p)]
    | G.MultiPoint cs =>
        [("type", Json.String "MultiPoint"), ("coordinates", coordsToJson opts cs)]
    | G.MultiLineString ls =>
        [("type", Json.String "MultiLineString"),
         ("coordinates", Json.Array (Vector.foldr (fn (c, a) => coordsToJson opts c :: a) [] ls))]
    | G.MultiPolygon ps =>
        [("type", Json.String "MultiPolygon"),
         ("coordinates", Json.Array (Vector.foldr (fn (p, a) => ringPairToJson opts p :: a) [] ps))]
    | G.GeometryCollection gs =>
        [("type", Json.String "GeometryCollection"),
         ("geometries", Json.Array (Vector.foldr (fn (sg, a) =>
           Json.Object (geomToJsonFieldsRaw opts (srid, dim, sg)) :: a) [] gs))]

  fun geomToJsonFields (opts : options) (g : G.t) : (string * Json.value) list =
    let
      val g1 = applyNormOpts opts g
    in
      geomToJsonFieldsRaw opts (#srid g1, #dim g1, #geom g1)
    end

  fun mergeForeign (base : (string * Json.value) list, foreign : (string * Json.value) list) =
    let
      val keys = List.map #1 base
      val extra = List.filter (fn (k, _) => not (List.exists (fn b => b = k) keys)) foreign
    in
      base @ extra
    end

  fun geomToJson opts g =
    let
      val fields = geomToJsonFields opts g
      val bboxPart =
        if #emitBbox opts then
          case G.envelope g of
            SOME b => [("bbox", bboxToJson opts b)]
          | NONE => []
        else []
    in
      Json.Object (fields @ bboxPart)
    end

  fun featureToJson (opts : options) (f : feature) : Json.value =
    let
      val idPart =
        case #id f of
          NONE => []
        | SOME (StringId s) => [("id", Json.String s)]
        | SOME (NumberId s) => [("id", Json.Number s)]
      val geomVal =
        case #geometry f of
          NONE => Json.Null
        | SOME g => Json.Object (geomToJsonFields opts g)
      val bboxOpt =
        case #bbox f of
          SOME b => SOME b
        | NONE =>
            if #emitBbox opts then
              (case #geometry f of SOME g => G.envelope g | NONE => NONE)
            else NONE
      val bboxPart =
        case bboxOpt of
          SOME b => [("bbox", bboxToJson opts b)]
        | NONE => []
      val base =
        [("type", Json.String "Feature")]
        @ idPart
        @ [("geometry", geomVal),
           ("properties", Json.Object (#properties f))]
        @ bboxPart
    in
      Json.Object (mergeForeign (base, #foreign f))
    end

  fun collectionBbox (fs : feature list) : G.bbox option =
    List.foldl (fn (f, acc) =>
      let
        val fb =
          case #bbox f of
            SOME b => SOME b
          | NONE => (case #geometry f of SOME g => G.envelope g | NONE => NONE)
      in
        case (acc, fb) of
          (NONE, x) => x
        | (x, NONE) => x
        | (SOME a, SOME b) => SOME (G.bboxUnion (a, b))
      end) NONE fs

  fun toJson (opts : options) (obj : object) : Json.value =
    case obj of
      GeomObject {geometry, bbox, foreign} =>
        let
          val fields = geomToJsonFields opts geometry
          val bboxOpt =
            case bbox of
              SOME b => SOME b
            | NONE => if #emitBbox opts then G.envelope geometry else NONE
          val bboxPart =
            case bboxOpt of
              SOME b => [("bbox", bboxToJson opts b)]
            | NONE => []
        in
          Json.Object (mergeForeign (fields @ bboxPart, foreign))
        end
    | FeatureObject f => featureToJson opts f
    | FeatureCollectionObject {features, bbox, foreign} =>
        let
          val bboxOpt =
            case bbox of
              SOME b => SOME b
            | NONE => if #emitBbox opts then collectionBbox features else NONE
          val bboxPart =
            case bboxOpt of
              SOME b => [("bbox", bboxToJson opts b)]
            | NONE => []
          val base =
            [("type", Json.String "FeatureCollection"),
             ("features", Json.Array (List.map (featureToJson opts) features))]
            @ bboxPart
        in
          Json.Object (mergeForeign (base, foreign))
        end

  (* ---- Whole-document decode / encode ---- *)

  fun decodeWith opts src =
    let
      val _ = L.checkInputBytes (#limits opts, IntInf.fromInt (String.size src))
      val cfg = makeJsonConfig (#limits opts) true
      val v = Json.parseWith cfg src handle JsonPos.JsonError e => mapJsonError e
    in
      fromJson opts v
    end

  fun decode s = decodeWith defaultOptions s

  fun objectToGeom (obj : object) : G.t =
    case obj of
      GeomObject {geometry, ...} => geometry
    | FeatureObject f =>
        (case #geometry f of
           SOME g => g
         | NONE => G.empty G.XY (G.GeometryCollection (Vector.fromList [])))
    | FeatureCollectionObject {features, ...} =>
        let
          val gs = List.mapPartial #geometry features
        in
          case gs of
            [] => G.empty G.XY (G.GeometryCollection (Vector.fromList []))
          | [single] => single
          | g0 :: rest =>
              let
                fun mergeDim (g, (z, m)) = (z orelse G.hasZ (#dim g), m orelse G.hasM (#dim g))
                val (z, m) = List.foldl mergeDim (G.hasZ (#dim g0), G.hasM (#dim g0)) rest
                val d =
                  case (z, m) of
                    (false, false) => G.XY
                  | (true, false) => G.XYZ
                  | (false, true) => G.XYM
                  | (true, true) => G.XYZM
              in
                G.make (#srid g0) d
                  (G.GeometryCollection (Vector.fromList (List.map #geom gs)))
              end
        end

  fun decodeGeomWith opts s = objectToGeom (decodeWith opts s)
  fun decodeGeom s = decodeGeomWith defaultOptions s

  fun objectToFeatures (obj : object) : feature list =
    case obj of
      FeatureCollectionObject {features, ...} => features
    | FeatureObject f => [f]
    | GeomObject {geometry, bbox, foreign} =>
        [{id = NONE, geometry = SOME geometry, properties = [], bbox = bbox, foreign = foreign}]

  fun decodeFeaturesWith opts s = objectToFeatures (decodeWith opts s)
  fun decodeFeatures s = decodeFeaturesWith defaultOptions s

  fun encodeWith opts obj =
    Json.encode (toJson opts obj)
    handle JsonPos.JsonError e => mapJsonError e

  fun encode obj = encodeWith defaultOptions obj

  fun encodePretty indent obj =
    Json.encodeIndented (Int.max (0, indent)) (toJson defaultOptions obj)
    handle JsonPos.JsonError e => mapJsonError e

  fun encodeGeomWith opts g =
    encodeWith opts (GeomObject {geometry = g, bbox = NONE, foreign = []})

  fun encodeGeom g = encodeGeomWith defaultOptions g

  fun encodeFeaturesWith opts fs =
    encodeWith opts (FeatureCollectionObject {features = fs, bbox = NONE, foreign = []})

  fun encodeFeatures fs = encodeFeaturesWith defaultOptions fs

  (* ---- Streaming JsonStream -> Json.value reader ---- *)

  fun sourceChunkRefill (src : ByteSource.source) : unit -> Word8VectorSlice.slice option =
    let
      val total = ByteSource.size src
      val pos = ref (IntInf.fromInt 0)
      val chunkSize = 16384
    in
      fn () =>
        if !pos >= total then NONE
        else
          let
            val rem = total - !pos
            val want = if rem > IntInf.fromInt chunkSize then chunkSize else IntInf.toInt rem
            val bytes = ByteSource.readAt (src, !pos, want)
          in
            if Word8Vector.length bytes = 0 then NONE
            else (pos := !pos + IntInf.fromInt (Word8Vector.length bytes);
                  SOME (Word8VectorSlice.full bytes))
          end
    end

  fun readStreamValue (lim : L.limits, jr : JsonStream.reader, initDepth : int, firstEvOpt : JsonStream.event option) : Json.value option =
    let
      fun nextEv () =
        case JsonStream.next jr of
          NONE => NONE
        | SOME (JsonStream.Comment _, _) => nextEv ()
        | SOME (ev, _) => SOME ev
      fun readArray (depth, acc) =
        case nextEv () of
          NONE => failFmt "unexpected EOF inside GeoJSON array"
        | SOME JsonStream.ArrayEnd => Json.Array (List.rev acc)
        | SOME ev => readArray (depth, buildFromEvent (depth, ev) :: acc)
      and readObject (depth, acc) =
        case nextEv () of
          NONE => failFmt "unexpected EOF inside GeoJSON object"
        | SOME JsonStream.ObjectEnd => Json.Object (List.rev acc)
        | SOME (JsonStream.ObjectKey k) =>
            (case nextEv () of
               NONE => failFmt "unexpected EOF after GeoJSON object key"
             | SOME ev => readObject (depth, (k, buildFromEvent (depth, ev)) :: acc))
        | SOME _ => failFmt "unexpected event inside GeoJSON object"
      and buildFromEvent (depth, ev) =
        let val _ = L.checkDepth (lim, depth) in
          case ev of
            JsonStream.NullVal => Json.Null
          | JsonStream.BoolVal b => Json.Bool b
          | JsonStream.NumberVal s => Json.Number s
          | JsonStream.StringVal s => Json.String s
          | JsonStream.ArrayStart => readArray (depth + 1, [])
          | JsonStream.ObjectStart => readObject (depth + 1, [])
          | JsonStream.Comment _ => failFmt "unexpected comment"
          | _ => failFmt "unexpected delimiter event in GeoJSON stream"
        end
    in
      case firstEvOpt of
        SOME ev => SOME (buildFromEvent (initDepth, ev))
      | NONE =>
          (case nextEv () of
             NONE => NONE
           | SOME ev => SOME (buildFromEvent (initDepth, ev)))
    end
    handle JsonPos.JsonError e => mapJsonError e

  datatype reader_kind =
      SeqReader of JsonStream.reader
    | FcReader of {jr : JsonStream.reader, inFeatures : bool ref, done : bool ref, sawFcType : bool ref}

  datatype stream_reader = StreamReader of {
    opts : options,
    kind : reader_kind,
    closed : bool ref
  }

  fun openStreamReader {format, options = opts} (src : ByteSource.source) : stream_reader =
    let
      val mode =
        case format of
          GeoJsonSeq => JsonStream.Rfc7464Seq
        | Ndjson => JsonStream.Ndjson
      val cfg = makeJsonConfig (#limits opts) false
      val jr = JsonStream.fromChunksMode mode cfg (sourceChunkRefill src)
    in
      StreamReader {opts = opts, kind = SeqReader jr, closed = ref false}
    end

  fun openFeatureCollectionReader (opts : options) (src : ByteSource.source) : stream_reader =
    let
      val cfg = makeJsonConfig (#limits opts) false
      val jr = JsonStream.fromChunksMode JsonStream.SingleValue cfg (sourceChunkRefill src)
    in
      StreamReader {
        opts = opts,
        kind = FcReader {jr = jr, inFeatures = ref false, done = ref false, sawFcType = ref false},
        closed = ref false
      }
    end

  fun closeStreamReader (StreamReader {closed, ...}) = closed := true

  fun nextFeature (StreamReader {opts, kind, closed}) : feature option =
    if !closed then failFmt "GeoJson stream_reader is closed"
    else
      let
        val lim = #limits opts
        fun toFeat v =
          case objectFromJson (opts, newDecodeState ()) v of
            FeatureObject f => f
          | GeomObject {geometry, bbox, foreign} =>
              {id = NONE, geometry = SOME geometry, properties = [], bbox = bbox, foreign = foreign}
          | FeatureCollectionObject _ =>
              failFmt "nested FeatureCollection not allowed in GeoJSON sequence stream"
      in
        case kind of
          SeqReader jr =>
            (case readStreamValue (lim, jr, 1, NONE) of
               NONE => NONE
             | SOME v => SOME (toFeat v))
        | FcReader {jr, inFeatures, done, sawFcType} =>
            let
              fun nextEv () =
                (case JsonStream.next jr of
                   NONE => NONE
                 | SOME (JsonStream.Comment _, _) => nextEv ()
                 | SOME (ev, _) => SOME ev)
                handle JsonPos.JsonError e => mapJsonError e
              fun drainRest () =
                case nextEv () of
                  NONE =>
                    if !sawFcType then NONE
                    else failFmt "GeoJSON object missing \"type\": \"FeatureCollection\""
                | SOME JsonStream.ObjectEnd =>
                    (done := true;
                     case nextEv () of
                       NONE =>
                         if !sawFcType then NONE
                         else failFmt "GeoJSON object missing \"type\": \"FeatureCollection\""
                     | SOME _ => failFmt "trailing content after GeoJSON FeatureCollection")
                | SOME (JsonStream.ObjectKey "type") =>
                    (case readStreamValue (lim, jr, 2, NONE) of
                       SOME (Json.String "FeatureCollection") => (sawFcType := true; drainRest ())
                     | SOME (Json.String t) => failFmtDet ("expected \"FeatureCollection\"", t)
                     | _ => failFmt "GeoJSON \"type\" must be a string")
                | SOME (JsonStream.ObjectKey _) =>
                    (ignore (readStreamValue (lim, jr, 2, NONE)); drainRest ())
                | SOME _ => failFmt "malformed trailing FeatureCollection content"
              fun seekFeatures () =
                case nextEv () of
                  NONE => failFmt "GeoJSON FeatureCollection missing \"features\" array"
                | SOME JsonStream.ObjectEnd => failFmt "GeoJSON FeatureCollection missing \"features\" array"
                | SOME (JsonStream.ObjectKey "type") =>
                    (case readStreamValue (lim, jr, 2, NONE) of
                       SOME (Json.String "FeatureCollection") => (sawFcType := true; seekFeatures ())
                     | SOME (Json.String t) => failFmtDet ("expected \"FeatureCollection\"", t)
                     | _ => failFmt "GeoJSON \"type\" must be a string")
                | SOME (JsonStream.ObjectKey "features") =>
                    (case nextEv () of
                       SOME JsonStream.ArrayStart => (inFeatures := true; readNextFeature ())
                     | _ => failFmt "GeoJSON \"features\" must be an array")
                | SOME (JsonStream.ObjectKey _) =>
                    (ignore (readStreamValue (lim, jr, 2, NONE)); seekFeatures ())
                | SOME _ => failFmt "malformed GeoJSON FeatureCollection"
              and readNextFeature () =
                case nextEv () of
                  NONE => failFmt "unexpected EOF inside FeatureCollection \"features\" array"
                | SOME JsonStream.ArrayEnd => (inFeatures := false; drainRest ())
                | SOME ev =>
                    (case readStreamValue (lim, jr, 3, SOME ev) of
                       NONE => failFmt "unexpected EOF reading Feature"
                     | SOME (Json.Object fEs) =>
                         (case extractStringMember ("type", fEs) of
                            SOME "Feature" => SOME (featureFromEntries (opts, 2, newDecodeState ()) fEs)
                          | SOME t => failFmtDet ("expected \"Feature\" inside FeatureCollection", t)
                          | NONE => failFmt "Feature inside FeatureCollection missing \"type\"")
                     | SOME _ => failFmt "FeatureCollection element must be an object")
            in
              if !done then NONE
              else if !inFeatures then readNextFeature ()
              else
                case nextEv () of
                  SOME JsonStream.ObjectStart => seekFeatures ()
                | _ => failFmt "GeoJSON FeatureCollection must be a JSON object"
            end
      end

  fun foldStreamFeatures spec src f init =
    let
      val r = openStreamReader spec src
      fun loop acc =
        case nextFeature r of
          NONE => (closeStreamReader r; acc)
        | SOME feat => loop (f (feat, acc))
    in
      loop init
      handle ex => (closeStreamReader r; raise ex)
    end

  fun appStreamFeatures spec src f =
    foldStreamFeatures spec src (fn (feat, ()) => f feat) ()

  (* ---- Whole-string RFC 8142 GeoJSONSeq and NDJSON helpers ---- *)

  fun decodeSeqWith opts s =
    let
      val _ = L.checkInputBytes (#limits opts, IntInf.fromInt (String.size s))
      val src = ByteSource.fromBytes (Byte.stringToBytes s)
    in
      List.rev (foldStreamFeatures {format = GeoJsonSeq, options = opts} src (op ::) [])
    end

  fun decodeSeq s = decodeSeqWith defaultOptions s

  fun decodeNdjsonWith opts s =
    let
      val _ = L.checkInputBytes (#limits opts, IntInf.fromInt (String.size s))
      val src = ByteSource.fromBytes (Byte.stringToBytes s)
    in
      List.rev (foldStreamFeatures {format = Ndjson, options = opts} src (op ::) [])
    end

  fun encodeSeqWith opts fs =
    let
      val buf = CharBuf.new 256
      val () = List.app (fn f =>
        (CharBuf.pushChar (buf, #"\030");
         CharBuf.pushString (buf, encodeWith opts (FeatureObject f));
         CharBuf.pushChar (buf, #"\n"))) fs
    in
      CharBuf.toString buf
    end

  fun encodeSeq fs = encodeSeqWith defaultOptions fs

  fun decodeNdjson s = decodeNdjsonWith defaultOptions s

  fun encodeNdjsonWith opts fs =
    let
      val buf = CharBuf.new 256
      val () = List.app (fn f =>
        (CharBuf.pushString (buf, encodeWith opts (FeatureObject f));
         CharBuf.pushChar (buf, #"\n"))) fs
    in
      CharBuf.toString buf
    end

  fun encodeNdjson fs = encodeNdjsonWith defaultOptions fs

  (* ---- Streaming writer ---- *)

  datatype stream_writer = StreamWriter of {
    format : seq_format,
    opts : options,
    sink : ByteSink.sink,
    closed : bool ref
  }

  fun openStreamWriter {format, options} sink =
    StreamWriter {format = format, opts = options, sink = sink, closed = ref false}

  fun writeFeature (StreamWriter {format, opts, sink, closed}, feat) =
    if !closed then failFmt "GeoJson stream_writer is closed"
    else
      let
        val line = encodeWith opts (FeatureObject feat)
      in
        case format of
          GeoJsonSeq =>
            (ByteSink.writeString (sink, "\030");
             ByteSink.writeString (sink, line);
             ByteSink.writeString (sink, "\n"))
        | Ndjson =>
            (ByteSink.writeString (sink, line);
             ByteSink.writeString (sink, "\n"))
      end

  fun closeStreamWriter (StreamWriter {sink, closed, ...}) =
    if !closed then ()
    else (ByteSink.flush sink; closed := true)
end
