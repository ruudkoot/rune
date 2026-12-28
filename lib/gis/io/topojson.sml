(* TopoJSON v1 parser, serializer, quantizer, shared-arc topology builder,
   and client topology operations (`neighbors`, `merge`, `mesh`).

   Implements: TOPO_JSON *)
structure TopoJson :> TOPO_JSON =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure GJ = GeoJson

  type transform = {
    scale : real * real,
    translate : real * real
  }

  datatype geom_data =
      NullGeom
    | Point of G.coord
    | MultiPoint of G.coord vector
    | LineString of int list
    | MultiLineString of int list list
    | Polygon of int list list
    | MultiPolygon of int list list list
    | GeometryCollection of geom_obj list

  and geom_obj = GeomObj of {
    id : GJ.feature_id option,
    properties : (string * Json.value) list,
    bbox : G.bbox option,
    foreign : (string * Json.value) list,
    geom : geom_data
  }

  type topology = {
    transform : transform option,
    arcs : G.coord vector vector,
    objects : (string * geom_obj) list,
    bbox : G.bbox option,
    foreign : (string * Json.value) list
  }

  type build_options = {
    quantize : int option,
    limits : L.limits
  }

  val defaultBuildOptions : build_options = {
    quantize = SOME 10000,
    limits = L.defaults
  }

  val unquantizedBuildOptions : build_options = {
    quantize = NONE,
    limits = L.defaults
  }

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failFmtDet (msg, det) = E.failDetail (E.FormatError, msg, det)
  fun failLim msg = E.fail (E.LimitExceeded, msg)

  fun mapJsonError (e : JsonPos.error) =
    case #category e of
      JsonPos.Limit => failLim (JsonPos.formatError e)
    | _ => failFmt (JsonPos.formatError e)

  fun absArc (a : int) : int = if a < 0 then ~1 - a else a

  fun validateArcIndex (numArcs : int) (a : int) : unit =
    let val idx = absArc a in
      if idx < 0 orelse idx >= numArcs then
        failFmtDet ("TopoJSON arc index out of bounds", Int.toString a)
      else ()
    end

  (* ---- JSON decoding ---- *)

  fun extractMember (key, entries) =
    case List.find (fn (k, _) => k = key) entries of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun extractStringMember (key, entries) =
    case extractMember (key, entries) of
      SOME (Json.String s) => SOME s
    | SOME _ => failFmtDet ("expected string for member", key)
    | NONE => NONE

  fun filterForeign reserved entries =
    List.filter (fn (k, _) => not (List.exists (fn r => r = k) reserved)) entries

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

  fun parseReal (v : Json.value) : real =
    case v of
      Json.Number s =>
        if not (isStrictJsonNum s) then failFmt ("invalid number: " ^ s)
        else
          let val s1 = String.map (fn #"-" => #"~" | c => c) s in
            case Real.scan Substring.getc (Substring.full s1) of
              SOME (r, rest) =>
                if Substring.isEmpty rest andalso Real.isFinite r then r
                else failFmt ("non-finite number: " ^ s)
            | NONE => failFmt ("invalid number: " ^ s)
          end
    | _ => failFmt "expected JSON number in TopoJSON"

  fun parseBboxMember entries =
    case extractMember ("bbox", entries) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME (Json.Array [x0, y0, x1, y1]) =>
        let
          val minX = parseReal x0
          val minY = parseReal y0
          val maxX = parseReal x1
          val maxY = parseReal y1
        in
          if minY > maxY then failFmt "TopoJSON bbox minY exceeds maxY"
          else SOME {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
        end
    | SOME (Json.Array [x0, y0, z0, x1, y1, z1]) =>
        let
          val minX = parseReal x0
          val minY = parseReal y0
          val _ = parseReal z0
          val maxX = parseReal x1
          val maxY = parseReal y1
          val _ = parseReal z1
        in
          if minY > maxY then failFmt "TopoJSON bbox minY exceeds maxY"
          else SOME {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
        end
    | SOME _ => failFmt "TopoJSON bbox must be a 4- or 6-element array"

  fun parseTransform entries : transform option =
    case extractMember ("transform", entries) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME (Json.Object tes) =>
        let
          val (sx, sy) =
            case extractMember ("scale", tes) of
              SOME (Json.Array [a, b]) =>
                let val x = parseReal a val y = parseReal b in
                  if Real.== (x, 0.0) orelse Real.== (y, 0.0) then
                    failFmt "TopoJSON transform scale must be non-zero"
                  else (x, y)
                end
            | _ => failFmt "TopoJSON transform \"scale\" must be a 2-element number array"
          val (tx, ty) =
            case extractMember ("translate", tes) of
              SOME (Json.Array [a, b]) => (parseReal a, parseReal b)
            | _ => failFmt "TopoJSON transform \"translate\" must be a 2-element number array"
        in
          SOME {scale = (sx, sy), translate = (tx, ty)}
        end
    | SOME _ => failFmt "TopoJSON \"transform\" must be an object"

  fun parseCoordPlain (lim, coordAcc) (v : Json.value) : G.coord =
    let
      val _ = coordAcc := !coordAcc + 1
      val _ = L.checkCoords (lim, !coordAcc)
    in
      case v of
        Json.Array (xv :: yv :: rest) =>
          let
            val x = parseReal xv
            val y = parseReal yv
          in
            case rest of
              [] => G.xy (x, y)
            | zv :: _ => G.xyz (x, y, parseReal zv)
          end
      | _ => failFmt "TopoJSON coordinate must be an array of >= 2 numbers"
    end

  fun parseArc (lim, coordAcc, trOpt : transform option) (v : Json.value) : G.coord vector =
    case v of
      Json.Array pts =>
        let
          val _ = L.checkCoords (lim, !coordAcc + List.length pts)
        in
          case trOpt of
            NONE => Vector.fromList (List.map (parseCoordPlain (lim, coordAcc)) pts)
          | SOME {scale = (sx, sy), translate = (tx, ty)} =>
              let
                fun step (pv, (ax, ay, acc)) =
                  let
                    val _ = coordAcc := !coordAcc + 1
                    val _ = L.checkCoords (lim, !coordAcc)
                  in
                    case pv of
                      Json.Array (xv :: yv :: rest) =>
                        let
                          val dx = parseReal xv
                          val dy = parseReal yv
                          val ax' = ax + dx
                          val ay' = ay + dy
                          val wx = tx + ax' * sx
                          val wy = ty + ay' * sy
                          val _ =
                            if Real.isFinite ax' andalso Real.isFinite ay'
                               andalso Real.isFinite wx andalso Real.isFinite wy
                            then ()
                            else failFmt "quantized TopoJSON arc coordinate overflowed to non-finite value"
                          val c =
                            case rest of
                              [] => G.xy (wx, wy)
                            | zv :: _ => G.xyz (wx, wy, parseReal zv)
                        in
                          (ax', ay', c :: acc)
                        end
                    | _ => failFmt "quantized TopoJSON arc vertex must be an array of >= 2 numbers"
                  end
                val (_, _, revCs) = List.foldl step (0.0, 0.0, []) pts
              in
                Vector.fromList (List.rev revCs)
              end
        end
    | _ => failFmt "TopoJSON arc must be an array of positions"

  type decode_state = {
    coords : int ref,
    expanded : int ref,
    rings : int ref,
    parts : int ref
  }

  fun parseArcIndex (lim : L.limits, arcs : G.coord vector vector, st : decode_state) (v : Json.value) : int =
    case Json.toInt v of
      SOME i =>
        let
          val numArcs = Vector.length arcs
          val _ = validateArcIndex numArcs i
          val arcLen = Vector.length (Vector.sub (arcs, absArc i))
          val _ = #expanded st := !(#expanded st) + Int.max (1, arcLen)
          val _ = L.checkCoords (lim, !(#expanded st))
        in
          i
        end
    | NONE => failFmt "TopoJSON arc index must be an integer"

  fun parseArcList (lim, arcs, st) (v : Json.value) : int list =
    case v of
      Json.Array xs =>
        let val _ = L.checkCoords (lim, !(#expanded st) + List.length xs) in
          List.map (parseArcIndex (lim, arcs, st)) xs
        end
    | _ => failFmt "expected array of arc indices"

  fun parseArcRingList (lim, arcs, st) (v : Json.value) : int list list =
    case v of
      Json.Array xs =>
        let
          val _ = #rings st := !(#rings st) + List.length xs
          val _ = L.checkRings (lim, !(#rings st))
        in
          List.map (parseArcList (lim, arcs, st)) xs
        end
    | _ => failFmt "expected array of arc index lists"

  fun parseArcListList (lim, arcs, st) (v : Json.value) : int list list =
    case v of
      Json.Array xs =>
        let
          val _ = #parts st := !(#parts st) + List.length xs
          val _ = L.checkParts (lim, !(#parts st))
        in
          List.map (parseArcList (lim, arcs, st)) xs
        end
    | _ => failFmt "expected array of arc index lists"

  fun parseArcListListList (lim, arcs, st) (v : Json.value) : int list list list =
    case v of
      Json.Array xs =>
        let
          val _ = #parts st := !(#parts st) + List.length xs
          val _ = L.checkParts (lim, !(#parts st))
        in
          List.map (parseArcRingList (lim, arcs, st)) xs
        end
    | _ => failFmt "expected array of polygon arc rings"

  fun applyTransformToCoord (NONE : transform option) (c : G.coord) : G.coord = c
    | applyTransformToCoord (SOME {scale = (sx, sy), translate = (tx, ty)}) c =
        let
          val wx = tx + #x c * sx
          val wy = ty + #y c * sy
        in
          if Real.isFinite wx andalso Real.isFinite wy then
            {x = wx, y = wy, z = #z c, m = #m c}
          else
            failFmt "transformed TopoJSON coordinate overflowed to non-finite value"
        end

  fun parseGeomObj (lim, depth, arcs, trOpt, st : decode_state) (v : Json.value) : geom_obj =
    let
      val _ = L.checkDepth (lim, depth)
      val entries =
        case v of
          Json.Object es => es
        | _ => failFmt "TopoJSON geometry object must be a JSON object"
      val typOpt =
        case extractMember ("type", entries) of
          NONE => NONE
        | SOME Json.Null => NONE
        | SOME (Json.String s) => SOME s
        | SOME _ => failFmt "TopoJSON object \"type\" must be a string or null"
      val idOpt =
        case extractMember ("id", entries) of
          NONE => NONE
        | SOME Json.Null => NONE
        | SOME (Json.String s) => SOME (GJ.StringId s)
        | SOME (Json.Number s) =>
            if isStrictJsonNum s then SOME (GJ.NumberId s)
            else failFmt ("invalid numeric TopoJSON object \"id\": " ^ s)
        | SOME _ => failFmt "TopoJSON object \"id\" must be string or number"
      val props =
        case extractMember ("properties", entries) of
          NONE => []
        | SOME Json.Null => []
        | SOME (Json.Object ps) => ps
        | SOME _ => failFmt "TopoJSON \"properties\" must be an object or null"
      val bboxOpt = parseBboxMember entries
      val foreign = filterForeign ["type", "coordinates", "arcs", "geometries", "id", "properties", "bbox"] entries
      val gdata =
        case typOpt of
          NONE => NullGeom
        | SOME "Point" =>
            (case extractMember ("coordinates", entries) of
               NONE => NullGeom
             | SOME cv => Point (applyTransformToCoord trOpt (parseCoordPlain (lim, #coords st) cv)))
        | SOME "MultiPoint" =>
            (case extractMember ("coordinates", entries) of
               SOME (Json.Array cvs) =>
                 let
                   val _ = L.checkCoords (lim, !(#coords st) + List.length cvs)
                 in
                   MultiPoint (Vector.fromList (List.map (fn cv =>
                     applyTransformToCoord trOpt (parseCoordPlain (lim, #coords st) cv)) cvs))
                 end
             | _ => failFmt "TopoJSON MultiPoint missing \"coordinates\" array")
        | SOME "LineString" =>
            (case extractMember ("arcs", entries) of
               SOME av => LineString (parseArcList (lim, arcs, st) av)
             | NONE => failFmt "TopoJSON LineString missing \"arcs\"")
        | SOME "MultiLineString" =>
            (case extractMember ("arcs", entries) of
               SOME av => MultiLineString (parseArcListList (lim, arcs, st) av)
             | NONE => failFmt "TopoJSON MultiLineString missing \"arcs\"")
        | SOME "Polygon" =>
            (case extractMember ("arcs", entries) of
               SOME av => Polygon (parseArcRingList (lim, arcs, st) av)
             | NONE => failFmt "TopoJSON Polygon missing \"arcs\"")
        | SOME "MultiPolygon" =>
            (case extractMember ("arcs", entries) of
               SOME av => MultiPolygon (parseArcListListList (lim, arcs, st) av)
             | NONE => failFmt "TopoJSON MultiPolygon missing \"arcs\"")
        | SOME "GeometryCollection" =>
            (case extractMember ("geometries", entries) of
               SOME (Json.Array gs) =>
                 let
                   val _ = #parts st := !(#parts st) + List.length gs
                   val _ = L.checkParts (lim, !(#parts st))
                 in
                   GeometryCollection (List.map (parseGeomObj (lim, depth + 1, arcs, trOpt, st)) gs)
                 end
             | _ => failFmt "TopoJSON GeometryCollection missing \"geometries\" array")
        | SOME other => failFmtDet ("unsupported TopoJSON object type", other)
    in
      GeomObj {id = idOpt, properties = props, bbox = bboxOpt, foreign = foreign, geom = gdata}
    end

  fun fromJson lim v : topology =
    let
      val _ = L.validate lim
      val entries =
        case v of
          Json.Object es => es
        | _ => failFmt "TopoJSON root must be a JSON object"
      val _ =
        case extractStringMember ("type", entries) of
          SOME "Topology" => ()
        | SOME t => failFmtDet ("expected TopoJSON \"type\": \"Topology\"", t)
        | NONE => failFmt "TopoJSON missing \"type\": \"Topology\""
      val trOpt = parseTransform entries
      val st : decode_state = {coords = ref 0, expanded = ref 0, rings = ref 0, parts = ref 0}
      val arcs =
        case extractMember ("arcs", entries) of
          NONE => Vector.fromList []
        | SOME (Json.Array arcVals) =>
            let
              val _ = #parts st := !(#parts st) + List.length arcVals
              val _ = L.checkParts (lim, !(#parts st))
            in
              Vector.fromList (List.map (parseArc (lim, #coords st, trOpt)) arcVals)
            end
        | SOME _ => failFmt "TopoJSON \"arcs\" must be an array"
      val objs =
        case extractMember ("objects", entries) of
          SOME (Json.Object oes) =>
            let
              val _ = #parts st := !(#parts st) + List.length oes
              val _ = L.checkParts (lim, !(#parts st))
            in
              List.map (fn (k, ov) => (k, parseGeomObj (lim, 1, arcs, trOpt, st) ov)) oes
            end
        | _ => failFmt "TopoJSON missing \"objects\" object"
      val bboxOpt = parseBboxMember entries
      val foreign = filterForeign ["type", "transform", "arcs", "objects", "bbox"] entries
    in
      {transform = trOpt, arcs = arcs, objects = objs, bbox = bboxOpt, foreign = foreign}
    end

  (* ---- JSON encoding ---- *)

  fun fmtReal x =
    if not (Real.isFinite x) then E.fail (E.InvalidGeometry, "non-finite coordinate in TopoJSON")
    else
      let
        val clean = if Real.abs x < 1.0e~15 then 0.0 else x
        val s = String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 15)) clean)
        val s1 =
          if String.isSuffix ".0" s andalso String.size s > 2 then
            String.substring (s, 0, String.size s - 2)
          else s
      in
        if s1 = "-0" orelse s1 = "-0.0" then Json.Number "0"
        else Json.Number s1
      end

  fun realToInfRound (x : real) : IntInf.int =
    if not (Real.isFinite x) then E.fail (E.InvalidGeometry, "non-finite coordinate in TopoJSON")
    else Real.toLargeInt IEEEReal.TO_NEAREST x

  fun encodeCoordPlain (c : G.coord) : Json.value =
    case #z c of
      NONE => Json.Array [fmtReal (#x c), fmtReal (#y c)]
    | SOME z => Json.Array [fmtReal (#x c), fmtReal (#y c), fmtReal z]

  fun encodeCoordWithTransform (NONE : transform option) c = encodeCoordPlain c
    | encodeCoordWithTransform (SOME {scale = (sx, sy), translate = (tx, ty)}) c =
        let
          val qx = realToInfRound ((#x c - tx) / sx)
          val qy = realToInfRound ((#y c - ty) / sy)
        in
          case #z c of
            NONE => Json.Array [Json.intInf qx, Json.intInf qy]
          | SOME z => Json.Array [Json.intInf qx, Json.intInf qy, fmtReal z]
        end

  fun encodeArc (trOpt : transform option) (arc : G.coord vector) : Json.value =
    case trOpt of
      NONE =>
        Json.Array (Vector.foldr (fn (c, a) => encodeCoordPlain c :: a) [] arc)
    | SOME {scale = (sx, sy), translate = (tx, ty)} =>
        let
          val n = Vector.length arc
          fun loop (i, px, py, acc) =
            if i >= n then Json.Array (List.rev acc)
            else
              let
                val c = Vector.sub (arc, i)
                val qx = realToInfRound ((#x c - tx) / sx)
                val qy = realToInfRound ((#y c - ty) / sy)
                val dx = qx - px
                val dy = qy - py
                val jv =
                  case #z c of
                    NONE => Json.Array [Json.intInf dx, Json.intInf dy]
                  | SOME z => Json.Array [Json.intInf dx, Json.intInf dy, fmtReal z]
              in
                loop (i + 1, qx, qy, jv :: acc)
              end
        in
          loop (0, IntInf.fromInt 0, IntInf.fromInt 0, [])
        end

  fun bboxToJson (b : G.bbox) : Json.value =
    Json.Array [fmtReal (#minX b), fmtReal (#minY b), fmtReal (#maxX b), fmtReal (#maxY b)]

  fun mergeForeign (base, foreign) =
    let
      val keys = List.map #1 base
      val extra = List.filter (fn (k, _) => not (List.exists (fn b => b = k) keys)) foreign
    in
      base @ extra
    end

  fun encodeGeomObj (numArcs : int) (trOpt : transform option) (GeomObj obj) : Json.value =
    let
      val idPart =
        case #id obj of
          NONE => []
        | SOME (GJ.StringId s) => [("id", Json.String s)]
        | SOME (GJ.NumberId s) => [("id", Json.Number s)]
      val propPart =
        case #properties obj of
          [] => []
        | ps => [("properties", Json.Object ps)]
      val bboxPart =
        case #bbox obj of
          NONE => []
        | SOME b => [("bbox", bboxToJson b)]
      fun chk a = (validateArcIndex numArcs a; Json.int a)
      fun chkList xs = Json.Array (List.map chk xs)
      fun chkListList xss = Json.Array (List.map chkList xss)
      fun chkListListList xsss = Json.Array (List.map chkListList xsss)
      val payloadFields =
        case #geom obj of
          NullGeom => [("type", Json.Null)]
        | Point c =>
            [("type", Json.String "Point"), ("coordinates", encodeCoordWithTransform trOpt c)]
        | MultiPoint cs =>
            [("type", Json.String "MultiPoint"),
             ("coordinates", Json.Array (Vector.foldr (fn (c, a) => encodeCoordWithTransform trOpt c :: a) [] cs))]
        | LineString arcs =>
            [("type", Json.String "LineString"), ("arcs", chkList arcs)]
        | MultiLineString arcs =>
            [("type", Json.String "MultiLineString"), ("arcs", chkListList arcs)]
        | Polygon rings =>
            [("type", Json.String "Polygon"), ("arcs", chkListList rings)]
        | MultiPolygon polys =>
            [("type", Json.String "MultiPolygon"), ("arcs", chkListListList polys)]
        | GeometryCollection gs =>
            [("type", Json.String "GeometryCollection"),
             ("geometries", Json.Array (List.map (encodeGeomObj numArcs trOpt) gs))]
      val base = payloadFields @ idPart @ propPart @ bboxPart
    in
      Json.Object (mergeForeign (base, #foreign obj))
    end

  fun toJson (topo : topology) : Json.value =
    let
      val trOpt = #transform topo
      val _ =
        case trOpt of
          NONE => ()
        | SOME {scale = (sx, sy), translate = (tx, ty)} =>
            if Real.isFinite sx andalso Real.isFinite sy
               andalso Real.isFinite tx andalso Real.isFinite ty
               andalso not (Real.== (sx, 0.0)) andalso not (Real.== (sy, 0.0))
            then ()
            else failFmt "TopoJSON transform scale must be finite and non-zero"
      val numArcs = Vector.length (#arcs topo)
      val trPart =
        case trOpt of
          NONE => []
        | SOME {scale = (sx, sy), translate = (tx, ty)} =>
            [("transform", Json.Object [
               ("scale", Json.Array [fmtReal sx, fmtReal sy]),
               ("translate", Json.Array [fmtReal tx, fmtReal ty])
             ])]
      val arcsVal =
        Json.Array (Vector.foldr (fn (a, acc) => encodeArc trOpt a :: acc) [] (#arcs topo))
      val objsVal =
        Json.Object (List.map (fn (k, obj) => (k, encodeGeomObj numArcs trOpt obj)) (#objects topo))
      val bboxPart =
        case #bbox topo of
          NONE => []
        | SOME b => [("bbox", bboxToJson b)]
      val base =
        [("type", Json.String "Topology")]
        @ trPart
        @ [("objects", objsVal), ("arcs", arcsVal)]
        @ bboxPart
    in
      Json.Object (mergeForeign (base, #foreign topo))
    end

  fun decodeWith lim s =
    let
      val _ = L.validate lim
      val _ = L.checkInputBytes (lim, IntInf.fromInt (String.size s))
      val maxPlatInt =
        case Int.maxInt of
          SOME m => IntInf.fromInt m
        | NONE => IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w30), IntInf.fromInt 1)
      val maxB =
        IntInf.toInt (IntInf.min (maxPlatInt, IntInf.max (IntInf.fromInt 0, #maxInputBytes lim)))
      val jlim : JsonConfig.limits = {
        maxDepth = SOME (#maxNestingDepth lim),
        maxStringBytes = SOME maxB,
        maxNumberBytes = SOME 256,
        maxArrayItems = SOME (Int.max (#maxCoords lim, #maxParts lim) + 64),
        maxObjectMembers = SOME (Int.max (#maxParts lim, 4096)),
        maxInputBytes = SOME maxB,
        maxPatchCopyNodes = NONE
      }
      val cfg = JsonConfig.withLimits jlim JsonConfig.rfc8259
      val v = Json.parseWith cfg s handle JsonPos.JsonError e => mapJsonError e
    in
      fromJson lim v
    end

  fun decode s = decodeWith L.defaults s

  fun encode topo =
    Json.encode (toJson topo)
    handle JsonPos.JsonError e => mapJsonError e

  fun encodePretty indent topo =
    Json.encodeIndented (Int.max (0, indent)) (toJson topo)
    handle JsonPos.JsonError e => mapJsonError e

  (* ---- Shared-arc topology construction ---- *)

  datatype pt_key =
      QPt of IntInf.int * IntInf.int
    | RPt of real * real

  fun cmpPtKey (QPt (x1, y1), QPt (x2, y2)) =
        (case IntInf.compare (x1, x2) of EQUAL => IntInf.compare (y1, y2) | ord => ord)
    | cmpPtKey (RPt (x1, y1), RPt (x2, y2)) =
        (case Real.compare (x1, x2) of EQUAL => Real.compare (y1, y2) | ord => ord)
    | cmpPtKey (QPt _, RPt _) = LESS
    | cmpPtKey (RPt _, QPt _) = GREATER

  fun samePtKey (a, b) = cmpPtKey (a, b) = EQUAL

  structure PtMap = OrdMapFn (struct type ord_key = pt_key val compare = cmpPtKey end)

  fun cmpPtKeyList ([], []) = EQUAL
    | cmpPtKeyList ([], _ :: _) = LESS
    | cmpPtKeyList (_ :: _, []) = GREATER
    | cmpPtKeyList (x :: xs, y :: ys) =
        case cmpPtKey (x, y) of EQUAL => cmpPtKeyList (xs, ys) | ord => ord

  structure ArcMap = OrdMapFn (struct type ord_key = pt_key list val compare = cmpPtKeyList end)

  fun computeGlobalBbox (objs : (string * GJ.object) list) : G.bbox option =
    let
      fun expandBox (bOpt, NONE) = bOpt
        | expandBox (NONE, SOME b) = SOME b
        | expandBox (SOME a, SOME b) = SOME (G.bboxUnion (a, b))
      fun geomBox (g, acc) = expandBox (acc, G.envelope g)
      fun featBox (f : GJ.feature, acc) =
        case #geometry f of NONE => acc | SOME g => geomBox (g, acc)
      fun objBox ((_, obj), acc) =
        case obj of
          GJ.GeomObject {geometry, ...} => geomBox (geometry, acc)
        | GJ.FeatureObject f => featBox (f, acc)
        | GJ.FeatureCollectionObject {features, ...} => List.foldl featBox acc features
    in
      List.foldl objBox NONE objs
    end

  fun dedupKeys [] = []
    | dedupKeys [x] = [x]
    | dedupKeys (x :: (rest as y :: _)) =
        if samePtKey (x, y) then dedupKeys rest else x :: dedupKeys rest

  fun rotateOpenRing (pts : pt_key list, startIdx : int) : pt_key list =
    let
      val n = List.length pts
      fun takeDrop (0, xs, acc) = (List.rev acc, xs)
        | takeDrop (_, [], acc) = (List.rev acc, [])
        | takeDrop (k, x :: xs, acc) = takeDrop (k - 1, xs, x :: acc)
      val (prefix, suffix) = takeDrop (startIdx mod n, pts, [])
    in
      suffix @ prefix
    end

  fun minKeyIndex (pts : pt_key list) : int =
    case pts of
      [] => 0
    | p0 :: rest =>
        let
          fun loop (_, _, bestI, []) = bestI
            | loop (i, bestK, bestI, p :: ps) =
                if cmpPtKey (p, bestK) = LESS then loop (i + 1, p, i, ps)
                else loop (i + 1, bestK, bestI, ps)
        in
          loop (1, p0, 0, rest)
        end

  fun fromGeoJsonWith (opts : build_options) (namedObjs : (string * GJ.object) list) : topology =
    let
      val lim = #limits opts
      val _ = L.validate lim
      val bboxOpt = computeGlobalBbox namedObjs
      val trOpt : transform option =
        case (#quantize opts, bboxOpt) of
          (NONE, _) => NONE
        | (SOME q, NONE) =>
            if q < 2 then failFmt "TopoJSON quantize grid size must be >= 2"
            else NONE
        | (SOME q, SOME b) =>
            if q < 2 then failFmt "TopoJSON quantize grid size must be >= 2"
            else
              let
                val qf = Real.fromInt (q - 1)
                val dx = #maxX b - #minX b
                val dy = #maxY b - #minY b
                val sx = if dx > 0.0 then dx / qf else 1.0
                val sy = if dy > 0.0 then dy / qf else 1.0
              in
                SOME {scale = (sx, sy), translate = (#minX b, #minY b)}
              end

      fun toKey (c : G.coord) : pt_key =
        if not (G.isFiniteCoord c) then
          E.fail (E.InvalidGeometry, "non-finite coordinate in TopoJSON build")
        else
          case trOpt of
            NONE => RPt (#x c, #y c)
          | SOME {scale = (sx, sy), translate = (tx, ty)} =>
              QPt (realToInfRound ((#x c - tx) / sx), realToInfRound ((#y c - ty) / sy))

      fun keyToCoord (QPt (qx, qy)) : G.coord =
            (case trOpt of
               SOME {scale = (sx, sy), translate = (tx, ty)} =>
                 G.xy (tx + Real.fromLargeInt qx * sx, ty + Real.fromLargeInt qy * sy)
             | NONE => G.xy (Real.fromLargeInt qx, Real.fromLargeInt qy))
        | keyToCoord (RPt (x, y)) : G.coord = G.xy (x, y)

      fun coordVecToKeyList (cs : G.coord vector) : pt_key list =
        Vector.foldr (fn (c, acc) => toKey c :: acc) [] cs

      (* First pass: record junction graph across all lines and rings *)
      val juncMap : {endpoint : bool, nbrs : pt_key list} PtMap.map ref = ref PtMap.empty

      fun markEndpoint k =
        case PtMap.find (!juncMap, k) of
          NONE => juncMap := PtMap.insert (!juncMap, k, {endpoint = true, nbrs = []})
        | SOME {endpoint = _, nbrs} =>
            juncMap := PtMap.insert (!juncMap, k, {endpoint = true, nbrs = nbrs})

      fun addNbr (k, n) =
        if samePtKey (k, n) then ()
        else
          case PtMap.find (!juncMap, k) of
            NONE => juncMap := PtMap.insert (!juncMap, k, {endpoint = false, nbrs = [n]})
          | SOME {endpoint, nbrs} =>
              if List.length nbrs >= 3 orelse List.exists (fn x => samePtKey (x, n)) nbrs then ()
              else juncMap := PtMap.insert (!juncMap, k, {endpoint = endpoint, nbrs = n :: nbrs})

      fun addEdge (a, b) = (addNbr (a, b); addNbr (b, a))

      fun scanLinePts [] = ()
        | scanLinePts [p] = markEndpoint p
        | scanLinePts (pts as p0 :: _) =
            let
              fun loop (a :: (rest as b :: _)) = (addEdge (a, b); loop rest)
                | loop [last] = markEndpoint last
                | loop [] = ()
            in
              markEndpoint p0;
              loop pts
            end

      fun scanRingPts pts =
        case dedupKeys pts of
          [] => ()
        | [p] => markEndpoint p
        | clean =>
            let
              val openPts =
                case (clean, List.rev clean) of
                  (a :: _, b :: _) =>
                    if samePtKey (a, b) andalso List.length clean > 1 then
                      List.take (clean, List.length clean - 1)
                    else clean
                | _ => clean
              fun loop [] = ()
                | loop [_] = ()
                | loop (a :: (rest as b :: _)) = (addEdge (a, b); loop rest)
            in
              case openPts of
                [] => ()
              | [_] => ()
              | first :: _ =>
                  (loop openPts;
                   addEdge (List.last openPts, first))
            end

      fun scanGeomPayload gm =
        case gm of
          G.Point _ => ()
        | G.MultiPoint _ => ()
        | G.LineString cs => scanLinePts (dedupKeys (coordVecToKeyList cs))
        | G.MultiLineString ls =>
            Vector.app (fn cs => scanLinePts (dedupKeys (coordVecToKeyList cs))) ls
        | G.Polygon NONE => ()
        | G.Polygon (SOME {exterior, holes}) =>
            (scanRingPts (coordVecToKeyList exterior);
             Vector.app (fn h => scanRingPts (coordVecToKeyList h)) holes)
        | G.MultiPolygon ps =>
            Vector.app (fn {exterior, holes} =>
              (scanRingPts (coordVecToKeyList exterior);
               Vector.app (fn h => scanRingPts (coordVecToKeyList h)) holes)) ps
        | G.GeometryCollection gs => Vector.app scanGeomPayload gs

      fun scanGeoObj obj =
        case obj of
          GJ.GeomObject {geometry, ...} => scanGeomPayload (#geom geometry)
        | GJ.FeatureObject f =>
            (case #geometry f of SOME g => scanGeomPayload (#geom g) | NONE => ())
        | GJ.FeatureCollectionObject {features, ...} =>
            List.app (fn f =>
              case #geometry f of SOME g => scanGeomPayload (#geom g) | NONE => ()) features

      val () = List.app (fn (_, obj) => scanGeoObj obj) namedObjs

      fun isJunction k =
        case PtMap.find (!juncMap, k) of
          NONE => false
        | SOME {endpoint, nbrs} => endpoint orelse List.length nbrs <> 2

      (* Second pass: split lines/rings at junctions and intern arcs *)
      val arcMap : int ArcMap.map ref = ref ArcMap.empty
      val arcList : G.coord vector DynArray.t = DynArray.new (16, Vector.fromList [])
      val totalArcCoords = ref 0

      fun internArc (pts : pt_key list) : int =
        let
          val revPts = List.rev pts
        in
          case ArcMap.find (!arcMap, pts) of
            SOME idx => idx
          | NONE =>
              (case ArcMap.find (!arcMap, revPts) of
                 SOME idx => ~1 - idx
               | NONE =>
                   let
                     val idx = DynArray.length arcList
                     val nPts = List.length pts
                     val _ = totalArcCoords := !totalArcCoords + nPts
                     val _ = L.checkCoords (lim, !totalArcCoords)
                     val vec = Vector.fromList (List.map keyToCoord pts)
                   in
                     arcMap := ArcMap.insert (!arcMap, pts, idx);
                     DynArray.push (arcList, vec);
                     idx
                   end)
        end

      fun splitSequence (pts : pt_key list) : int list =
        case pts of
          [] => []
        | [_] => []
        | p0 :: rest =>
            let
              fun loop (curArcRev, []) =
                    [internArc (List.rev curArcRev)]
                | loop (curArcRev, [last]) =
                    [internArc (List.rev (last :: curArcRev))]
                | loop (curArcRev, p :: ps) =
                    if isJunction p then
                      let val aIdx = internArc (List.rev (p :: curArcRev))
                      in aIdx :: loop ([p], ps) end
                    else
                      loop (p :: curArcRev, ps)
            in
              loop ([p0], rest)
            end

      fun buildLine (cs : G.coord vector) : int list =
        let
          val raw = coordVecToKeyList cs
          val clean = dedupKeys raw
        in
          case clean of
            [] => []
          | [p] => [internArc [p, p]]
          | _ => splitSequence clean
        end

      fun buildRing (cs : G.coord vector) : int list =
        let
          val clean = dedupKeys (coordVecToKeyList cs)
          val openPts =
            case (clean, List.rev clean) of
              (a :: _, b :: _) =>
                if samePtKey (a, b) andalso List.length clean > 1 then
                  List.take (clean, List.length clean - 1)
                else clean
            | _ => clean
        in
          case openPts of
            [] => []
          | [p] => [internArc [p, p, p, p]]
          | _ =>
              let
                fun findJunc (i, []) = NONE
                  | findJunc (i, p :: ps) =
                      if isJunction p then SOME i else findJunc (i + 1, ps)
              in
                case findJunc (0, openPts) of
                  SOME j =>
                    let
                      val rot = rotateOpenRing (openPts, j)
                      val closed = rot @ [List.hd rot]
                    in
                      splitSequence closed
                    end
                | NONE =>
                    let
                      val m = minKeyIndex openPts
                      val rot = rotateOpenRing (openPts, m)
                      val closed = rot @ [List.hd rot]
                    in
                      [internArc closed]
                    end
              end
        end

      fun convCoord c = keyToCoord (toKey c)

      fun buildGeomData gm : geom_data =
        case gm of
          G.Point NONE => NullGeom
        | G.Point (SOME c) => Point (convCoord c)
        | G.MultiPoint cs => MultiPoint (Vector.map convCoord cs)
        | G.LineString cs => LineString (buildLine cs)
        | G.MultiLineString ls => MultiLineString (Vector.foldr (fn (c, a) => buildLine c :: a) [] ls)
        | G.Polygon NONE => NullGeom
        | G.Polygon (SOME {exterior, holes}) =>
            Polygon (buildRing exterior :: Vector.foldr (fn (h, a) => buildRing h :: a) [] holes)
        | G.MultiPolygon ps =>
            MultiPolygon (Vector.foldr (fn ({exterior, holes}, a) =>
              (buildRing exterior :: Vector.foldr (fn (h, ha) => buildRing h :: ha) [] holes) :: a) [] ps)
        | G.GeometryCollection gs =>
            GeometryCollection (Vector.foldr (fn (sg, a) =>
              GeomObj {id = NONE, properties = [], bbox = NONE, foreign = [], geom = buildGeomData sg} :: a) [] gs)

      fun buildFeature (f : GJ.feature) : geom_obj =
        let
          val gd =
            case #geometry f of
              NONE => NullGeom
            | SOME g => buildGeomData (#geom g)
        in
          GeomObj {
            id = #id f,
            properties = #properties f,
            bbox = #bbox f,
            foreign = #foreign f,
            geom = gd
          }
        end

      fun buildTopObj obj : geom_obj =
        case obj of
          GJ.GeomObject {geometry, bbox, foreign} =>
            GeomObj {
              id = NONE,
              properties = [],
              bbox = bbox,
              foreign = foreign,
              geom = buildGeomData (#geom geometry)
            }
        | GJ.FeatureObject f => buildFeature f
        | GJ.FeatureCollectionObject {features, bbox, foreign} =>
            GeomObj {
              id = NONE,
              properties = [],
              bbox = bbox,
              foreign = foreign,
              geom = GeometryCollection (List.map buildFeature features)
            }

      val builtObjs = List.map (fn (name, obj) => (name, buildTopObj obj)) namedObjs
    in
      {
        transform = trOpt,
        arcs = DynArray.toVector arcList,
        objects = builtObjs,
        bbox = bboxOpt,
        foreign = []
      }
    end

  fun fromGeoJson namedObjs = fromGeoJsonWith defaultBuildOptions namedObjs

  fun fromFeaturesWith opts name feats =
    fromGeoJsonWith opts [(name, GJ.FeatureCollectionObject (GJ.makeFeatureCollection feats))]

  fun fromFeatures name feats = fromFeaturesWith defaultBuildOptions name feats

  (* ---- TopoJSON -> GeoGeom / GeoJson conversion ---- *)

  fun resolveArc (arcs : G.coord vector vector) (a : int) : G.coord vector =
    let
      val nArcs = Vector.length arcs
      val _ = validateArcIndex nArcs a
      val idx = absArc a
      val v = Vector.sub (arcs, idx)
    in
      if a >= 0 then v
      else
        let val len = Vector.length v in
          Vector.tabulate (len, fn i => Vector.sub (v, len - 1 - i))
        end
    end

  fun stitchArcs (arcs : G.coord vector vector) (arcIdxs : int list) : G.coord vector =
    let
      fun appendArc (a, accRev) =
        let
          val pts = resolveArc arcs a
          val n = Vector.length pts
          val startI = if List.null accRev orelse n = 0 then 0 else 1
          fun loop (i, acc) =
            if i >= n then acc
            else loop (i + 1, Vector.sub (pts, i) :: acc)
        in
          loop (startI, accRev)
        end
      val revAll = List.foldl appendArc [] arcIdxs
    in
      Vector.fromList (List.rev revAll)
    end

  fun closeRingCoords (ring : G.coord vector) : G.coord vector =
    let val n = Vector.length ring in
      if n = 0 then ring
      else if G.coordEqual (Vector.sub (ring, 0), Vector.sub (ring, n - 1)) then ring
      else Vector.tabulate (n + 1, fn i => if i = n then Vector.sub (ring, 0) else Vector.sub (ring, i))
    end

  fun ringsToPolyPayload (arcs : G.coord vector vector) (rings : int list list) :
      {exterior : G.coord vector, holes : G.coord vector vector} option =
    case rings of
      [] => NONE
    | ext :: holes =>
        SOME {
          exterior = closeRingCoords (stitchArcs arcs ext),
          holes = Vector.fromList (List.map (fn h => closeRingCoords (stitchArcs arcs h)) holes)
        }

  fun geomDataToPayload (arcs : G.coord vector vector) (gd : geom_data) : G.geom =
    case gd of
      NullGeom => G.GeometryCollection (Vector.fromList [])
    | Point c => G.Point (SOME c)
    | MultiPoint cs => G.MultiPoint cs
    | LineString arcIdxs => G.LineString (stitchArcs arcs arcIdxs)
    | MultiLineString arcLists =>
        G.MultiLineString (Vector.fromList (List.map (stitchArcs arcs) arcLists))
    | Polygon rings => G.Polygon (ringsToPolyPayload arcs rings)
    | MultiPolygon polys =>
        G.MultiPolygon (Vector.fromList (List.mapPartial (ringsToPolyPayload arcs) polys))
    | GeometryCollection gs =>
        G.GeometryCollection (Vector.fromList (List.map (fn GeomObj obj => geomDataToPayload arcs (#geom obj)) gs))

  fun inferDimFromPayload (gm : G.geom) : G.dim =
    let
      val pts = G.toPoints (G.make NONE G.XY gm)
      val n = Vector.length pts
      fun scan (i, z, m) =
        if i >= n then
          (case (z, m) of
             (false, false) => G.XY
           | (true, false) => G.XYZ
           | (false, true) => G.XYM
           | (true, true) => G.XYZM)
        else
          let val c = Vector.sub (pts, i) in
            scan (i + 1, z orelse isSome (#z c), m orelse isSome (#m c))
          end
    in
      scan (0, false, false)
    end

  fun objectToGeoGeom (topo : topology, GeomObj obj : geom_obj) : G.t =
    let val gm = geomDataToPayload (#arcs topo) (#geom obj) in
      G.make NONE (inferDimFromPayload gm) gm
    end

  fun geomObjToGeoJsonFeature (topo : topology) (GeomObj obj : geom_obj) : GJ.feature =
    let
      val geomOpt =
        case #geom obj of
          NullGeom => NONE
        | gd =>
            let val gm = geomDataToPayload (#arcs topo) gd in
              SOME (G.make NONE (inferDimFromPayload gm) gm)
            end
    in
      {
        id = #id obj,
        geometry = geomOpt,
        properties = #properties obj,
        bbox = #bbox obj,
        foreign = #foreign obj
      }
    end

  fun toGeoJson (topo : topology, objectName : string) : GJ.object =
    case List.find (fn (k, _) => k = objectName) (#objects topo) of
      NONE => failFmtDet ("TopoJSON object not found", objectName)
    | SOME (_, gobj as GeomObj {geom, bbox, foreign, id, properties}) =>
        (case geom of
           GeometryCollection gs =>
             GJ.FeatureCollectionObject {
               features = List.map (geomObjToGeoJsonFeature topo) gs,
               bbox = bbox,
               foreign = foreign
             }
         | _ =>
             if isSome id orelse not (List.null properties) then
               GJ.FeatureObject (geomObjToGeoJsonFeature topo gobj)
             else
               GJ.GeomObject {
                 geometry = objectToGeoGeom (topo, gobj),
                 bbox = bbox,
                 foreign = foreign
               })

  (* ---- Client operations: neighbors, merge, mesh ---- *)

  fun collectObjArcs (GeomObj obj, acc) =
    case #geom obj of
      NullGeom => acc
    | Point _ => acc
    | MultiPoint _ => acc
    | LineString xs => List.foldl (fn (a, s) => absArc a :: s) acc xs
    | MultiLineString xss => List.foldl (fn (xs, s) => List.foldl (fn (a, s2) => absArc a :: s2) s xs) acc xss
    | Polygon xss => List.foldl (fn (xs, s) => List.foldl (fn (a, s2) => absArc a :: s2) s xs) acc xss
    | MultiPolygon xsss =>
        List.foldl (fn (xss, s) =>
          List.foldl (fn (xs, s2) => List.foldl (fn (a, s3) => absArc a :: s3) s2 xs) s xss) acc xsss
    | GeometryCollection gs => List.foldl collectObjArcs acc gs

  fun sortUniqueInts (xs : int list) : int list =
    let
      val sorted = ListSort.sort Int.compare xs
      fun dedup [] = []
        | dedup [x] = [x]
        | dedup (x :: (rest as y :: _)) = if x = y then dedup rest else x :: dedup rest
    in
      dedup sorted
    end

  fun neighbors (topo : topology, objs : geom_obj list) : int list list =
    let
      val nArcs = Vector.length (#arcs topo)
      val arcOwners : int list IntMap.map ref = ref IntMap.empty
      val nObjs = List.length objs
      fun addArcOwner (objIdx, a) =
        let val _ = validateArcIndex nArcs a in
          arcOwners := IntMap.insertWith (fn (old, new) => new @ old) (!arcOwners, a, [objIdx])
        end
      val objArcsVec =
        Vector.fromList (List.map (fn obj => sortUniqueInts (collectObjArcs (obj, []))) objs)
      val () = Vector.appi (fn (i, asList) => List.app (fn a => addArcOwner (i, a)) asList) objArcsVec
      fun nbrsFor i =
        let
          val myArcs = Vector.sub (objArcsVec, i)
          val raw =
            List.foldl (fn (a, acc) =>
              case IntMap.find (!arcOwners, a) of
                NONE => acc
              | SOME owners => List.foldl (fn (j, acc2) => if j <> i then j :: acc2 else acc2) acc owners)
              [] myArcs
        in
          sortUniqueInts raw
        end
    in
      List.tabulate (nObjs, nbrsFor)
    end

  fun signedAreaCoords (ring : G.coord vector) : real =
    let val n = Vector.length ring in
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

  fun coordKey (c : G.coord) : pt_key = RPt (#x c, #y c)

  fun merge (topo : topology, objs : geom_obj list) : G.t =
    let
      val arcs = #arcs topo
      val nArcs = Vector.length arcs
      fun extractRings (GeomObj obj, acc) =
        case #geom obj of
          Polygon rings => rings @ acc
        | MultiPolygon polys => List.foldl (fn (r, a) => r @ a) acc polys
        | GeometryCollection gs => List.foldl extractRings acc gs
        | _ => acc
      val allRings = List.foldr extractRings [] objs
      (* Count undirected arc occurrences across all polygon rings *)
      val counts : int IntMap.map ref = ref IntMap.empty
      fun bump a =
        let
          val k = absArc a
          val _ = validateArcIndex nArcs a
        in
          counts := IntMap.insertWith (fn (old, new) => old + new) (!counts, k, 1)
        end
      val () = List.app (List.app bump) allRings
      fun isBoundaryArc a =
        case IntMap.find (!counts, absArc a) of
          SOME 1 => true
        | _ => false
      val boundaryArcs =
        List.foldr (fn (ring, acc) =>
          List.foldr (fn (a, a2) => if isBoundaryArc a then a :: a2 else a2) acc ring) [] allRings

      fun arcEndpoints a =
        let
          val _ = validateArcIndex nArcs a
          val v = Vector.sub (arcs, absArc a)
          val len = Vector.length v
        in
          if len = 0 then failFmt "empty arc in TopoJSON merge"
          else if a >= 0 then
            (coordKey (Vector.sub (v, 0)), coordKey (Vector.sub (v, len - 1)))
          else
            (coordKey (Vector.sub (v, len - 1)), coordKey (Vector.sub (v, 0)))
        end

      (* Stitch directed boundary arcs into closed rings using O(m log m) endpoint adjacency maps *)
      val usedRef : unit IntMap.map ref = ref IntMap.empty
      fun isUsed a = isSome (IntMap.find (!usedRef, absArc a))
      fun markUsed a = usedRef := IntMap.insert (!usedRef, absArc a, ())

      val arcArray = Array.fromList boundaryArcs
      val m = Array.length arcArray
      val byStartRef : int list PtMap.map ref = ref PtMap.empty
      val byEndRef : int list PtMap.map ref = ref PtMap.empty
      fun indexArcs i =
        if i >= m then ()
        else
          let
            val a = Array.sub (arcArray, i)
            val (s, e) = arcEndpoints a
          in
            byStartRef := PtMap.insertWith (fn (old, new) => new @ old) (!byStartRef, s, [a]);
            byEndRef := PtMap.insertWith (fn (old, new) => new @ old) (!byEndRef, e, [a]);
            indexArcs (i + 1)
          end
      val () = indexArcs 0
      val byStart = !byStartRef
      val byEnd = !byEndRef

      fun findNext (targetPt : pt_key) : int option =
        let
          fun pickUnused [] = NONE
            | pickUnused (a :: rest) =
                if isUsed a then pickUnused rest else SOME a
          fun pickUnusedFlip [] = NONE
            | pickUnusedFlip (a :: rest) =
                if isUsed a then pickUnusedFlip rest else SOME (~1 - a)
        in
          case PtMap.find (byStart, targetPt) of
            SOME xs =>
              (case pickUnused xs of
                 SOME a => SOME a
               | NONE =>
                   (case PtMap.find (byEnd, targetPt) of
                      SOME ys => pickUnusedFlip ys
                    | NONE => NONE))
          | NONE =>
              (case PtMap.find (byEnd, targetPt) of
                 SOME ys => pickUnusedFlip ys
               | NONE => NONE)
        end

      fun buildRings (i, accRings) =
        if i >= m then List.rev accRings
        else
          let val a0 = Array.sub (arcArray, i) in
            if isUsed a0 then buildRings (i + 1, accRings)
            else
              let
                val () = markUsed a0
                val (startPt, endPt) = arcEndpoints a0
                fun trace (curEnd, revChain) =
                  if samePtKey (curEnd, startPt) then List.rev revChain
                  else
                    case findNext curEnd of
                      NONE => List.rev revChain
                    | SOME nxt =>
                        let
                          val () = markUsed nxt
                          val (_, nxtEnd) = arcEndpoints nxt
                        in
                          trace (nxtEnd, nxt :: revChain)
                        end
                val chain = trace (endPt, [a0])
                val coords = closeRingCoords (stitchArcs arcs chain)
              in
                buildRings (i + 1, coords :: accRings)
              end
          end

      val stitchedRings = buildRings (0, [])
      (* Classify exterior shells vs holes using signed area and point-in-polygon *)
      fun revCoordVec v =
        let val n = Vector.length v
        in Vector.tabulate (n, fn i => Vector.sub (v, n - 1 - i)) end
      val withAreas = List.map (fn r => (r, signedAreaCoords r)) stitchedRings
      (* If total signed area is negative (all CW input), flip signs by reversing *)
      val sumArea = List.foldl (fn ((_, a), acc) => acc + a) 0.0 withAreas
      val oriented =
        if sumArea < 0.0 then
          List.map (fn (r, a) => (revCoordVec r, ~a)) withAreas
        else withAreas
      val shells = List.mapPartial (fn (r, a) => if a > 0.0 then SOME (r, a) else NONE) oriented
      val holes = List.mapPartial (fn (r, a) => if a < 0.0 then SOME (r, ~a) else NONE) oriented
      val shellPairs =
        List.map (fn (s, a) => (s, a, G.polygon {exterior = s, holes = Vector.fromList []})) shells
      (* Assign each hole to smallest-area strictly larger enclosing shell *)
      val sortedShells =
        ListSort.sort (fn ((_, a1, _), (_, a2, _)) => Real.compare (a1, a2)) shellPairs
      val holeAssign : G.coord vector list IntMap.map ref = ref IntMap.empty
      fun allPtsCovered (polyG, ring : G.coord vector) =
        let
          val n = Vector.length ring
          fun loop i =
            if i >= n then true
            else if GeoTopo.covers (polyG, G.point (Vector.sub (ring, i))) then loop (i + 1)
            else false
        in
          loop 0
        end
      val () = List.app (fn (h, hArea) =>
        if Vector.length h < 1 then ()
        else
          let
            fun findShell (_, []) = ()
              | findShell (idx, (_, extArea, polyG) :: rest) =
                  if hArea < extArea andalso allPtsCovered (polyG, h) then
                    holeAssign := IntMap.insertWith (fn (old, new) => new @ old) (!holeAssign, idx, [h])
                  else findShell (idx + 1, rest)
          in
            findShell (0, sortedShells)
          end) holes
      fun listMapi f xs =
        let
          fun go (_, [], acc) = List.rev acc
            | go (i, y :: ys, acc) = go (i + 1, ys, f (i, y) :: acc)
        in
          go (0, xs, [])
        end
      val polys =
        listMapi (fn (idx, (sh, _, _)) =>
          let val hs = Option.getOpt (IntMap.find (!holeAssign, idx), [])
          in {exterior = sh, holes = Vector.fromList (List.rev hs)} end) sortedShells
    in
      case polys of
        [] => G.empty G.XY (G.MultiPolygon (Vector.fromList []))
      | [p] => G.polygon p
      | ps => G.multiPolygon (Vector.fromList ps)
    end

  fun meshFilter (pred : {same : bool, a : geom_obj, b : geom_obj} -> bool)
                 (topo : topology, root : geom_obj) : G.t =
    let
      val arcs = #arcs topo
      val nArcs = Vector.length arcs
      val refsMap : (int * geom_obj) list IntMap.map ref = ref IntMap.empty
      val nextId = ref 0
      fun recordArc (oid, obj, a) =
        let
          val k = absArc a
          val _ = validateArcIndex nArcs a
        in
          refsMap := IntMap.insertWith (fn (old, new) => new @ old) (!refsMap, k, [(oid, obj)])
        end
      fun walk (obj as GeomObj {geom, ...}) =
        case geom of
          GeometryCollection gs => List.app walk gs
        | _ =>
            let
              val oid = !nextId
              val _ = nextId := oid + 1
              val asList = sortUniqueInts (collectObjArcs (obj, []))
            in
              List.app (fn a => recordArc (oid, obj, a)) asList
            end
      val () = walk root
      val selectedKeys =
        IntMap.foldli (fn (k, occs, acc) =>
          case occs of
            [] => acc
          | [(id1, o1)] =>
              if pred {same = true, a = o1, b = o1} then k :: acc else acc
          | (id1, o1) :: (id2, o2) :: _ =>
              if pred {same = (id1 = id2), a = o1, b = o2} then k :: acc else acc)
          [] (!refsMap)
      val sortedKeys = ListSort.sort Int.compare selectedKeys
      val lines = Vector.fromList (List.map (fn k => Vector.sub (arcs, k)) sortedKeys)
    in
      G.multiLineString lines
    end

  fun mesh (topo, obj) = meshFilter (fn _ => true) (topo, obj)
  fun meshInterior (topo, obj) = meshFilter (fn {same, ...} => not same) (topo, obj)
  fun meshExterior (topo, obj) = meshFilter (fn {same, ...} => same) (topo, obj)
end
