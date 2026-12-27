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

  fun parseNumberReal (v : Json.value) : real =
    case v of
      Json.Number s =>
        let
          val s1 = String.map (fn #"-" => #"~" | c => c) s
        in
          case Real.fromString s1 of
            SOME r =>
              if Real.isFinite r then r
              else failFmt ("non-finite number in GeoJSON: " ^ s)
          | NONE => failFmt ("invalid number in GeoJSON: " ^ s)
        end
    | _ => failFmt "expected JSON number in GeoJSON coordinate or bbox"

  fun parseBbox (v : Json.value) : G.bbox =
    case v of
      Json.Array [x0, y0, x1, y1] =>
        {minX = parseNumberReal x0, minY = parseNumberReal y0,
         maxX = parseNumberReal x1, maxY = parseNumberReal y1}
    | Json.Array [x0, y0, _, x1, y1, _] =>
        {minX = parseNumberReal x0, minY = parseNumberReal y0,
         maxX = parseNumberReal x1, maxY = parseNumberReal y1}
    | _ => failFmt "GeoJSON bbox must be a 4- or 6-element numeric array"

  fun parseBboxMember entries =
    case extractMember ("bbox", entries) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME v => SOME (parseBbox v)

  fun parsePosition (lim : L.limits, coordAcc : int ref) (v : Json.value) : G.coord =
    let
      val _ = coordAcc := !coordAcc + 1
      val _ = L.checkCoords (lim, !coordAcc)
    in
      case v of
        Json.Array (xv :: yv :: rest) =>
          let
            val x = parseNumberReal xv
            val y = parseNumberReal yv
          in
            case rest of
              [] => G.xy (x, y)
            | zv :: _ => G.xyz (x, y, parseNumberReal zv)
          end
      | _ => failFmt "GeoJSON position must be an array of at least 2 numbers"
    end

  fun parseCoordSeq (lim, coordAcc) (v : Json.value) : G.coord vector =
    case v of
      Json.Array vs =>
        let
          val n = List.length vs
          val _ = L.checkCoords (lim, !coordAcc + n)
        in
          Vector.fromList (List.map (parsePosition (lim, coordAcc)) vs)
        end
    | _ => failFmt "expected JSON array of positions"

  fun parseLineCoords (lim, coordAcc) (v : Json.value) : G.coord vector =
    parseCoordSeq (lim, coordAcc) v

  fun parsePolygonRings (lim, coordAcc) (v : Json.value) :
      {exterior : G.coord vector, holes : G.coord vector vector} option =
    case v of
      Json.Array [] => NONE
    | Json.Array (ext :: holes) =>
        let
          val _ = L.checkRings (lim, 1 + List.length holes)
          val extRing = parseCoordSeq (lim, coordAcc) ext
          val holeVec = Vector.fromList (List.map (parseCoordSeq (lim, coordAcc)) holes)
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

  fun geomPayloadFromJson (opts : options, depth : int, coordAcc : int ref) (v : Json.value) :
      G.t * G.bbox option * (string * Json.value) list =
    let
      val lim = #limits opts
      val _ = L.checkDepth (lim, depth)
      val entries =
        case v of
          Json.Object es => es
        | _ => failFmt "GeoJSON geometry must be a JSON object"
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
      val payload =
        case typ of
          "Point" =>
            (case reqCoords () of
               Json.Array [] => G.Point NONE
             | cv => G.Point (SOME (parsePosition (lim, coordAcc) cv)))
        | "MultiPoint" =>
            G.MultiPoint (parseCoordSeq (lim, coordAcc) (reqCoords ()))
        | "LineString" =>
            G.LineString (parseLineCoords (lim, coordAcc) (reqCoords ()))
        | "MultiLineString" =>
            (case reqCoords () of
               Json.Array ls =>
                 let
                   val _ = L.checkParts (lim, List.length ls)
                 in
                   G.MultiLineString (Vector.fromList (List.map (parseLineCoords (lim, coordAcc)) ls))
                 end
             | _ => failFmt "MultiLineString coordinates must be an array of LineStrings")
        | "Polygon" =>
            G.Polygon (parsePolygonRings (lim, coordAcc) (reqCoords ()))
        | "MultiPolygon" =>
            (case reqCoords () of
               Json.Array ps =>
                 let
                   val _ = L.checkParts (lim, List.length ps)
                   val polys =
                     List.mapPartial (parsePolygonRings (lim, coordAcc)) ps
                 in
                   G.MultiPolygon (Vector.fromList polys)
                 end
             | _ => failFmt "MultiPolygon coordinates must be an array of Polygons")
        | "GeometryCollection" =>
            (case extractMember ("geometries", entries) of
               SOME (Json.Array gs) =>
                 let
                   val _ = L.checkParts (lim, List.length gs)
                   val subGeoms =
                     List.map (fn subV =>
                       let val (gSub, _, _) = geomPayloadFromJson (opts, depth + 1, coordAcc) subV
                       in #geom gSub end) gs
                 in
                   G.GeometryCollection (Vector.fromList subGeoms)
                 end
             | _ => failFmt "GeometryCollection missing \"geometries\" array")
        | other => failFmtDet ("unsupported GeoJSON geometry type", other)
      val raw = G.make NONE G.XY payload
      val dim = inferDimFromCoords (G.toPoints raw)
      val g = applyNormOpts opts (G.make NONE dim payload)
    in
      (g, bboxOpt, foreign)
    end

  fun featureFromEntries (opts : options, depth : int, coordAcc : int ref) (entries : (string * Json.value) list) : feature =
    let
      val idOpt =
        case extractMember ("id", entries) of
          NONE => NONE
        | SOME Json.Null => NONE
        | SOME (Json.String s) => SOME (StringId s)
        | SOME (Json.Number s) => SOME (NumberId s)
        | SOME _ => failFmt "GeoJSON Feature \"id\" must be a string or number"
      val geomOpt =
        case extractMember ("geometry", entries) of
          NONE => failFmt "GeoJSON Feature missing \"geometry\" member"
        | SOME Json.Null => NONE
        | SOME gv => SOME (#1 (geomPayloadFromJson (opts, depth + 1, coordAcc) gv))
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

  fun objectFromJson (opts : options, coordAcc : int ref) (v : Json.value) : object =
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
        "Feature" => FeatureObject (featureFromEntries (opts, 1, coordAcc) entries)
      | "FeatureCollection" =>
          let
            val fs =
              case extractMember ("features", entries) of
                SOME (Json.Array items) =>
                  let
                    val _ = L.checkParts (lim, List.length items)
                    fun parseItem item =
                      case item of
                        Json.Object fEs =>
                          (case extractStringMember ("type", fEs) of
                             SOME "Feature" => featureFromEntries (opts, 2, coordAcc) fEs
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
          let val (g, bboxOpt, foreign) = geomPayloadFromJson (opts, 1, coordAcc) v
          in GeomObject {geometry = g, bbox = bboxOpt, foreign = foreign} end
    end

  fun fromJson opts v =
    objectFromJson (opts, ref 0) v

  fun geomFromJson opts v =
    #1 (geomPayloadFromJson (opts, 1, ref 0) v)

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

  fun geomToJsonFields (opts : options) (g : G.t) : (string * Json.value) list =
    let
      val g1 = applyNormOpts opts g
    in
      case #geom g1 of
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
             Json.Object (geomToJsonFields opts (G.make (#srid g1) (#dim g1) sg)) :: a) [] gs))]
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
          | g0 :: _ =>
              G.make (#srid g0) (#dim g0)
                (G.GeometryCollection (Vector.fromList (List.map #geom gs)))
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

  fun readStreamValue (lim : L.limits, jr : JsonStream.reader, firstEvOpt : JsonStream.event option) : Json.value option =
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
        SOME ev => SOME (buildFromEvent (1, ev))
      | NONE =>
          (case nextEv () of
             NONE => NONE
           | SOME ev => SOME (buildFromEvent (1, ev)))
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
          case objectFromJson (opts, ref 0) v of
            FeatureObject f => f
          | GeomObject {geometry, bbox, foreign} =>
              {id = NONE, geometry = SOME geometry, properties = [], bbox = bbox, foreign = foreign}
          | FeatureCollectionObject _ =>
              failFmt "nested FeatureCollection not allowed in GeoJSON sequence stream"
      in
        case kind of
          SeqReader jr =>
            (case readStreamValue (lim, jr, NONE) of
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
                     if !sawFcType then NONE
                     else failFmt "GeoJSON object missing \"type\": \"FeatureCollection\"")
                | SOME (JsonStream.ObjectKey "type") =>
                    (case readStreamValue (lim, jr, NONE) of
                       SOME (Json.String "FeatureCollection") => (sawFcType := true; drainRest ())
                     | SOME (Json.String t) => failFmtDet ("expected \"FeatureCollection\"", t)
                     | _ => failFmt "GeoJSON \"type\" must be a string")
                | SOME (JsonStream.ObjectKey _) =>
                    (ignore (readStreamValue (lim, jr, NONE)); drainRest ())
                | SOME _ => failFmt "malformed trailing FeatureCollection content"
              fun seekFeatures () =
                case nextEv () of
                  NONE => failFmt "GeoJSON FeatureCollection missing \"features\" array"
                | SOME JsonStream.ObjectEnd => failFmt "GeoJSON FeatureCollection missing \"features\" array"
                | SOME (JsonStream.ObjectKey "type") =>
                    (case readStreamValue (lim, jr, NONE) of
                       SOME (Json.String "FeatureCollection") => (sawFcType := true; seekFeatures ())
                     | SOME (Json.String t) => failFmtDet ("expected \"FeatureCollection\"", t)
                     | _ => failFmt "GeoJSON \"type\" must be a string")
                | SOME (JsonStream.ObjectKey "features") =>
                    (case nextEv () of
                       SOME JsonStream.ArrayStart => (inFeatures := true; readNextFeature ())
                     | _ => failFmt "GeoJSON \"features\" must be an array")
                | SOME (JsonStream.ObjectKey _) =>
                    (ignore (readStreamValue (lim, jr, NONE)); seekFeatures ())
                | SOME _ => failFmt "malformed GeoJSON FeatureCollection"
              and readNextFeature () =
                case nextEv () of
                  NONE => failFmt "unexpected EOF inside FeatureCollection \"features\" array"
                | SOME JsonStream.ArrayEnd => (inFeatures := false; drainRest ())
                | SOME ev =>
                    (case readStreamValue (lim, jr, SOME ev) of
                       NONE => failFmt "unexpected EOF reading Feature"
                     | SOME (Json.Object fEs) =>
                         (case extractStringMember ("type", fEs) of
                            SOME "Feature" => SOME (featureFromEntries (opts, 2, ref 0) fEs)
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
