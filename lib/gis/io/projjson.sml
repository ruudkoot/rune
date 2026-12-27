(* OGC PROJJSON 0.7 bidirectional codec (`Json.value <-> Crs.t`).

   Implements: PROJ_JSON *)
structure ProjJson :> PROJ_JSON =
struct
  structure E = GisError
  structure L = GisLimits
  structure C = Crs
  structure D = Geodesy

  val schemaUrl = "https://proj.org/schemas/v0.7/projjson.schema.json"
  val degToRad = Math.pi / 180.0

  fun failCrs msg = E.fail (E.InvalidCrs, msg)
  fun failCrsDet (msg, det) = E.failDetail (E.InvalidCrs, msg, det)
  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failLim msg = E.fail (E.LimitExceeded, msg)

  fun mapJsonError (e : JsonPos.error) =
    case #category e of
      JsonPos.Limit => failLim (JsonPos.formatError e)
    | _ => failFmt (JsonPos.formatError e)

  fun normKey s =
    let
      fun keep c =
        if Ascii.isAlphaNum c then SOME (Ascii.toLowerChar c)
        else NONE
    in
      String.implode (List.mapPartial keep (String.explode s))
    end

  fun realClose (a, b) = Real.abs (a - b) <= 1.0e~12

  fun fmtReal x =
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

  fun getMem (k, es) =
    case List.find (fn (x, _) => x = k) es of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun getObj (k, es) =
    case getMem (k, es) of
      SOME (Json.Object xs) => SOME xs
    | SOME _ => failCrsDet ("expected JSON object for PROJJSON member", k)
    | NONE => NONE

  fun getStr (k, es) =
    case getMem (k, es) of
      SOME (Json.String s) => SOME s
    | SOME _ => failCrsDet ("expected string for PROJJSON member", k)
    | NONE => NONE

  fun parseRealVal (v : Json.value) : real =
    case v of
      Json.Number s =>
        let val s1 = String.map (fn #"-" => #"~" | c => c) s in
          case Real.fromString s1 of
            SOME r => if Real.isFinite r then r else failCrs ("non-finite PROJJSON number: " ^ s)
          | NONE => failCrs ("invalid PROJJSON number: " ^ s)
        end
    | _ => failCrs "expected numeric value in PROJJSON"

  fun getNum (k, es) = Option.map parseRealVal (getMem (k, es))

  fun parseId es : C.authority option =
    case getMem ("id", es) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME (Json.Object ies) =>
        (case (getStr ("authority", ies), getMem ("code", ies)) of
           (SOME auth, SOME cv) =>
             (case Json.toInt cv of
                SOME n => SOME {authority = auth, code = n}
              | NONE =>
                  (case cv of
                     Json.String cs => Option.map (fn n => {authority = auth, code = n}) (Int.fromString cs)
                   | _ => NONE))
         | _ => NONE)
    | SOME _ => NONE

  fun parseUnit (v : Json.value, fallback : C.crs_unit) : C.crs_unit =
    case v of
      Json.String s =>
        (case normKey s of
           "metre" => C.metre
         | "meter" => C.metre
         | "m" => C.metre
         | "kilometre" => C.kilometre
         | "kilometer" => C.kilometre
         | "km" => C.kilometre
         | "degree" => C.degree
         | "deg" => C.degree
         | "radian" => C.radian
         | "rad" => C.radian
         | "grad" => C.grad
         | "gon" => C.grad
         | "foot" => C.foot
         | "ussurveyfoot" => C.usSurveyFoot
         | "unity" => C.unity
         | _ => fallback)
    | Json.Object ues =>
        let
          val uname = Option.getOpt (getStr ("name", ues), #name fallback)
          val utype = Option.map normKey (getStr ("type", ues))
          val kind =
            case utype of
              SOME "linearunit" => C.Linear
            | SOME "angularunit" => C.Angular
            | SOME "scaleunit" => C.Scale
            | _ => #kind fallback
          val factor =
            case getNum ("conversion_factor", ues) of
              SOME f => f
            | NONE =>
                let val nk = normKey uname in
                  if nk = "degree" then #toBaseFactor C.degree
                  else if nk = "radian" then 1.0
                  else if nk = "grad" orelse nk = "gon" then #toBaseFactor C.grad
                  else if nk = "kilometre" orelse nk = "kilometer" then 1000.0
                  else if nk = "foot" then 0.3048
                  else if nk = "ussurveyfoot" then 1200.0 / 3937.0
                  else #toBaseFactor fallback
                end
          val epsg = Option.map #code (parseId ues)
        in
          C.customUnit {name = uname, kind = kind, toBaseFactor = factor, epsg = epsg}
        end
    | _ => fallback

  fun parseEllipsoid (es : (string * Json.value) list) : D.ellipsoid =
    case getObj ("ellipsoid", es) of
      NONE => D.wgs84
    | SOME ees =>
        let
          val ename = Option.getOpt (getStr ("name", ees), "Custom")
        in
          case getNum ("radius", ees) of
            SOME r => D.customEllipsoid {name = ename, a = r, invF = 0.0}
          | NONE =>
              let
                val a =
                  case getNum ("semi_major_axis", ees) of
                    SOME x => x
                  | NONE => failCrs "PROJJSON ellipsoid missing semi_major_axis"
              in
                case getNum ("inverse_flattening", ees) of
                  SOME invF => D.customEllipsoid {name = ename, a = a, invF = invF}
                | NONE =>
                    (case getNum ("semi_minor_axis", ees) of
                       SOME b =>
                         if realClose (a, b) then
                           D.customEllipsoid {name = ename, a = a, invF = 0.0}
                         else
                           let val invF = a / (a - b) in
                             D.customEllipsoid {name = ename, a = a, invF = invF}
                           end
                     | NONE => D.customEllipsoid {name = ename, a = a, invF = 0.0})
              end
        end

  fun parsePrimeMeridian (es : (string * Json.value) list) : C.prime_meridian =
    case getObj ("prime_meridian", es) of
      NONE => C.greenwich
    | SOME pes =>
        let
          val pname = Option.getOpt (getStr ("name", pes), "Greenwich")
          val lon = Option.getOpt (getNum ("longitude", pes), 0.0)
          val code = Option.map #code (parseId pes)
        in
          {name = pname, lonDeg = lon, epsg = code}
        end

  fun parseDatum (es : (string * Json.value) list) : C.datum =
    let
      val dOpt =
        case getObj ("datum", es) of
          SOME des => SOME des
        | NONE => getObj ("datum_ensemble", es)
    in
      case dOpt of
        NONE =>
          {name = "WGS 84", ellipsoid = parseEllipsoid es,
           primeMeridian = parsePrimeMeridian es,
           shift = C.NoShift, gridHint = NONE, epsg = NONE}
      | SOME des =>
          let
            val dname = Option.getOpt (getStr ("name", des), "Unknown")
            val ell =
              case getMem ("ellipsoid", des) of
                SOME _ => parseEllipsoid des
              | NONE =>
                  (case getMem ("members", des) of
                     _ => D.wgs84)
            val pm = parsePrimeMeridian des
            val code = Option.map #code (parseId des)
          in
            {name = dname, ellipsoid = ell, primeMeridian = pm,
             shift = C.NoShift, gridHint = NONE, epsg = code}
          end
    end

  fun parseAxisDir (s : string) : C.axis_direction =
    case normKey s of
      "east" => C.East
    | "west" => C.West
    | "north" => C.North
    | "south" => C.South
    | "up" => C.Up
    | "down" => C.Down
    | "geocentricx" => C.GeocentricX
    | "geocentricy" => C.GeocentricY
    | "geocentricz" => C.GeocentricZ
    | _ => C.OtherAxis s

  fun parseAxis (defaultUnit : C.crs_unit) (v : Json.value) : C.axis =
    case v of
      Json.Object aes =>
        let
          val aname = Option.getOpt (getStr ("name", aes), "Axis")
          val abbr = Option.getOpt (getStr ("abbreviation", aes), "")
          val dir = parseAxisDir (Option.getOpt (getStr ("direction", aes), "east"))
          val u =
            case getMem ("unit", aes) of
              SOME uv => parseUnit (uv, defaultUnit)
            | NONE => defaultUnit
        in
          {name = aname, abbreviation = abbr, direction = dir, unit = u}
        end
    | _ => failCrs "PROJJSON axis must be an object"

  fun inferAxisOrder (axes : C.axis list, isGeog : bool, is3D : bool) : C.axis_order =
    case axes of
      [] => if isGeog then (if is3D then C.LatLonH else C.LatLon) else C.EastNorth
    | [a1, a2] =>
        (case (#direction a1, #direction a2) of
           (C.East, C.North) => if isGeog then C.LonLat else C.EastNorth
         | (C.North, C.East) => if isGeog then C.LatLon else C.NorthEast
         | _ => C.CustomAxes axes)
    | [a1, a2, a3] =>
        (case (#direction a1, #direction a2, #direction a3) of
           (C.East, C.North, C.Up) => if isGeog then C.LonLatH else C.EastNorthUp
         | (C.North, C.East, C.Up) => if isGeog then C.LatLonH else C.NorthEastUp
         | (C.GeocentricX, C.GeocentricY, C.GeocentricZ) => C.GeocentricXYZ
         | _ => C.CustomAxes axes)
    | _ => C.CustomAxes axes

  fun parseCoordSys (es : (string * Json.value) list, defaultUnit : C.crs_unit) :
      {subtype : string, axes : C.axis list} =
    case getObj ("coordinate_system", es) of
      NONE => {subtype = "", axes = []}
    | SOME ces =>
        let
          val subtype = normKey (Option.getOpt (getStr ("subtype", ces), ""))
          val axes =
            case getMem ("axis", ces) of
              SOME (Json.Array xs) => List.map (parseAxis defaultUnit) xs
            | _ => []
        in
          {subtype = subtype, axes = axes}
        end

  fun parseArea (es : (string * Json.value) list) : C.area_of_use option =
    let
      val areaName = Option.getOpt (getStr ("area", es), "")
    in
      case getObj ("bbox", es) of
        SOME bes =>
          (case (getNum ("west_longitude", bes), getNum ("south_latitude", bes),
                 getNum ("east_longitude", bes), getNum ("north_latitude", bes)) of
             (SOME w, SOME s, SOME e, SOME n) =>
               SOME {name = areaName, westLonDeg = w, southLatDeg = s, eastLonDeg = e, northLatDeg = n}
           | _ => NONE)
      | NONE => NONE
    end

  fun applyParam (pname : string, v : real, uOpt : C.crs_unit option,
                  linU : C.crs_unit, angU : C.crs_unit, p : C.proj_params) : C.proj_params =
    let
      val k = normKey pname
      fun toDeg () =
        case uOpt of
          SOME u => (v * #toBaseFactor u) / degToRad
        | NONE => (v * #toBaseFactor angU) / degToRad
      fun toMeters () =
        case uOpt of
          SOME u => v * #toBaseFactor u
        | NONE => v * #toBaseFactor linU
    in
      if k = "latitudeoforigin" orelse k = "latitudeofnaturalorigin"
         orelse k = "latitudeofcenter" orelse k = "latitudeofprojectioncenter"
         orelse k = "latitudeoffalseorigin"
      then
        {lat0Deg = toDeg (), lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "centralmeridian" orelse k = "longitudeoforigin"
              orelse k = "longitudeofnaturalorigin" orelse k = "longitudeofcenter"
              orelse k = "longitudeofprojectioncenter" orelse k = "longitudeoffalseorigin"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = toDeg (), lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "standardparallel1" orelse k = "latitudeof1ststandardparallel"
              orelse k = "latitudeofstandardparallel"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = toDeg (), lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "standardparallel2" orelse k = "latitudeof2ndstandardparallel"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = toDeg (),
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "scalefactor" orelse k = "scalefactoratnaturalorigin"
              orelse k = "scalefactoroninitialline" orelse k = "scalefactoratprojectioncenter"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = v, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "falseeasting" orelse k = "eastingatfalseorigin" orelse k = "eastingatprojectioncenter"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = toMeters (), y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "falsenorthing" orelse k = "northingatfalseorigin" orelse k = "northingatprojectioncenter"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = toMeters (), aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "azimuth" orelse k = "azimuthofinitialline"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = toDeg (),
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "rectifiedgridangle" orelse k = "anglefromrectifiedtoskewgrid"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = toDeg (), heightMeters = #heightMeters p,
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else if k = "satelliteheight"
      then
        {lat0Deg = #lat0Deg p, lon0Deg = #lon0Deg p, lat1Deg = #lat1Deg p, lat2Deg = #lat2Deg p,
         k0 = #k0 p, x0 = #x0 p, y0 = #y0 p, aziDeg = #aziDeg p,
         rectifiedGridAngleDeg = #rectifiedGridAngleDeg p, heightMeters = toMeters (),
         south = #south p, zone = #zone p, noUoff = #noUoff p, sweep = #sweep p}
      else p
    end

  fun parseTransformationShift (tes : (string * Json.value) list) : C.datum_shift =
    let
      val mname =
        case getObj ("method", tes) of
          SOME mes => normKey (Option.getOpt (getStr ("name", mes), ""))
        | NONE => ""
      val params =
        case getMem ("parameters", tes) of
          SOME (Json.Array ps) => ps
        | _ => []
      fun findParamStr key =
        List.find (fn Json.Object pes =>
          (case getStr ("name", pes) of SOME s => normKey s = key | NONE => false)
        | _ => false) params
      fun numParam key =
        case findParamStr key of
          SOME (Json.Object pes) => Option.getOpt (getNum ("value", pes), 0.0)
        | _ => 0.0
      fun strParam key =
        case findParamStr key of
          SOME (Json.Object pes) => getStr ("value", pes)
        | _ => NONE
    in
      if String.isSubstring "grid" mname orelse isSome (strParam "latitudeandlongitudedifferencefile") then
        (case strParam "latitudeandlongitudedifferencefile" of
           SOME g => C.GridShift g
         | NONE => C.NoShift)
      else
        let
          val dx = numParam "xaxistranslation" + numParam "xaxis"
          val dy = numParam "yaxistranslation" + numParam "yaxis"
          val dz = numParam "zaxistranslation" + numParam "zaxis"
          val rx = numParam "xaxisrotation"
          val ry = numParam "yaxisrotation"
          val rz = numParam "zaxisrotation"
          val ds = numParam "scaledifference"
          val ddx = numParam "rateofchangeofxaxistranslation"
          val ddy = numParam "rateofchangeofyaxistranslation"
          val ddz = numParam "rateofchangeofzaxistranslation"
          val drx = numParam "rateofchangeofxaxisrotation"
          val dry = numParam "rateofchangeofyaxisrotation"
          val drz = numParam "rateofchangeofzaxisrotation"
          val dds = numParam "rateofchangeofscaledifference"
          val ep = numParam "parameterreferenceepoch"
        in
          if not (realClose (ddx, 0.0)) orelse not (realClose (ddy, 0.0)) orelse not (realClose (ddz, 0.0))
             orelse not (realClose (drx, 0.0)) orelse not (realClose (dry, 0.0)) orelse not (realClose (drz, 0.0))
             orelse not (realClose (dds, 0.0)) orelse not (realClose (ep, 0.0))
          then
            C.Helmert14 {
              dx = dx, dy = dy, dz = dz, rx = rx, ry = ry, rz = rz, ds = ds,
              ddx = ddx, ddy = ddy, ddz = ddz, drx = drx, dry = dry, drz = drz, dds = dds,
              epochYear = ep
            }
          else if not (realClose (rx, 0.0)) orelse not (realClose (ry, 0.0))
                  orelse not (realClose (rz, 0.0)) orelse not (realClose (ds, 0.0))
          then
            C.Helmert7 {dx = dx, dy = dy, dz = dz, rx = rx, ry = ry, rz = rz, ds = ds}
          else if not (realClose (dx, 0.0)) orelse not (realClose (dy, 0.0)) orelse not (realClose (dz, 0.0))
          then
            C.Helmert3 {dx = dx, dy = dy, dz = dz}
          else
            C.NoShift
        end
    end

  fun fromJsonDepth (lim : L.limits, depth : int) (v : Json.value) : C.t =
    let
      val _ = L.checkDepth (lim, depth)
      val es =
        case v of
          Json.Object xs => xs
        | _ => failCrs "PROJJSON CRS must be a JSON object"
      val typ =
        case getStr ("type", es) of
          SOME s => s
        | NONE => failCrs "PROJJSON CRS missing \"type\" member"
      val cname = Option.getOpt (getStr ("name", es), "Unnamed CRS")
      val auth = parseId es
      val scopeStr = getStr ("scope", es)
      val areaVal = parseArea es
    in
      case typ of
        "BoundCRS" =>
          let
            val src =
              case getMem ("source_crs", es) of
                SOME sv => fromJsonDepth (lim, depth + 1) sv
              | NONE => failCrs "PROJJSON BoundCRS missing \"source_crs\""
            val shift =
              case getObj ("transformation", es) of
                SOME tes => parseTransformationShift tes
              | NONE => C.NoShift
            val withSh = C.withShift shift src
          in
            case auth of
              SOME _ => C.withAuthority auth withSh
            | NONE => withSh
          end
      | "GeographicCRS" =>
          let
            val d = parseDatum es
            val cs = parseCoordSys (es, C.degree)
            val axes = #axes cs
            val isCart = #subtype cs = "cartesian" orelse
              (case axes of [a, _, _] => #direction a = C.GeocentricX | _ => false)
          in
            if isCart then
              let
                val u = case axes of a :: _ => #unit a | [] => C.metre
              in
                C.make {
                  name = cname,
                  kind = C.Geocentric {datum = d, unit = u, axisOrder = inferAxisOrder (axes, false, true)},
                  authority = auth, scope = scopeStr, area = areaVal
                }
              end
            else if List.length axes >= 3 then
              let
                val u = case axes of a :: _ => #unit a | [] => C.degree
                val zu = case axes of [_, _, a3] => #unit a3 | _ => C.metre
              in
                C.make {
                  name = cname,
                  kind = C.Geographic3D {datum = d, unit = u, zUnit = zu, axisOrder = inferAxisOrder (axes, true, true)},
                  authority = auth, scope = scopeStr, area = areaVal
                }
              end
            else
              let
                val u = case axes of a :: _ => #unit a | [] => C.degree
              in
                C.make {
                  name = cname,
                  kind = C.Geographic2D {datum = d, unit = u, axisOrder = inferAxisOrder (axes, true, false)},
                  authority = auth, scope = scopeStr, area = areaVal
                }
              end
          end
      | "GeodeticCRS" =>
          let
            val d = parseDatum es
            val cs = parseCoordSys (es, C.degree)
            val axes = #axes cs
            val isCart = #subtype cs = "cartesian" orelse
              (case axes of [a, _, _] => #direction a = C.GeocentricX | _ => false)
          in
            if isCart then
              let
                val u = case axes of a :: _ => #unit a | [] => C.metre
              in
                C.make {
                  name = cname,
                  kind = C.Geocentric {datum = d, unit = u, axisOrder = inferAxisOrder (axes, false, true)},
                  authority = auth, scope = scopeStr, area = areaVal
                }
              end
            else if List.length axes >= 3 then
              let
                val u = case axes of a :: _ => #unit a | [] => C.degree
                val zu = case axes of [_, _, a3] => #unit a3 | _ => C.metre
              in
                C.make {
                  name = cname,
                  kind = C.Geographic3D {datum = d, unit = u, zUnit = zu, axisOrder = inferAxisOrder (axes, true, true)},
                  authority = auth, scope = scopeStr, area = areaVal
                }
              end
            else
              let
                val u = case axes of a :: _ => #unit a | [] => C.degree
              in
                C.make {
                  name = cname,
                  kind = C.Geographic2D {datum = d, unit = u, axisOrder = inferAxisOrder (axes, true, false)},
                  authority = auth, scope = scopeStr, area = areaVal
                }
              end
          end
      | "ProjectedCRS" =>
          let
            val (baseDatum, baseAngU) =
              case getMem ("base_crs", es) of
                SOME (Json.Object bes) =>
                  let
                    val bes' =
                      case getStr ("type", bes) of
                        SOME _ => bes
                      | NONE => ("type", Json.String "GeographicCRS") :: bes
                    val bc = fromJsonDepth (lim, depth + 1) (Json.Object bes')
                  in
                    (Option.getOpt (C.datum bc, C.wgs84Datum), C.unit bc)
                  end
              | SOME _ => failCrs "PROJJSON \"base_crs\" must be an object"
              | NONE => (C.wgs84Datum, C.degree)
            val cs = parseCoordSys (es, C.metre)
            val axes = #axes cs
            val u = case axes of a :: _ => #unit a | [] => C.metre
            val (mname, paramVals) =
              case getObj ("conversion", es) of
                SOME ces =>
                  let
                    val m =
                      case getObj ("method", ces) of
                        SOME mes => Option.getOpt (getStr ("name", mes), "")
                      | NONE => ""
                    val ps =
                      case getMem ("parameters", ces) of
                        SOME (Json.Array xs) => xs
                      | _ => []
                  in
                    (m, ps)
                  end
              | NONE => failCrs "PROJJSON ProjectedCRS missing \"conversion\""
            val meth =
              case C.projMethodFromName mname of
                SOME m => m
              | NONE => failCrsDet ("unsupported PROJJSON projection method", mname)
            fun foldP (pv, acc) =
              case pv of
                Json.Object pes =>
                  let
                    val pname = Option.getOpt (getStr ("name", pes), "")
                    val nk = normKey pname
                  in
                    if nk = "sweep" then
                      (case getStr ("value", pes) of
                         SOME sw =>
                           {lat0Deg = #lat0Deg acc, lon0Deg = #lon0Deg acc,
                            lat1Deg = #lat1Deg acc, lat2Deg = #lat2Deg acc,
                            k0 = #k0 acc, x0 = #x0 acc, y0 = #y0 acc,
                            aziDeg = #aziDeg acc, rectifiedGridAngleDeg = #rectifiedGridAngleDeg acc,
                            heightMeters = #heightMeters acc, south = #south acc,
                            zone = #zone acc, noUoff = #noUoff acc, sweep = SOME sw}
                       | NONE => acc)
                    else
                      let
                        val v = Option.getOpt (getNum ("value", pes), 0.0)
                        val uOpt = Option.map (fn uv => parseUnit (uv, u)) (getMem ("unit", pes))
                      in
                        applyParam (pname, v, uOpt, u, baseAngU, acc)
                      end
                  end
              | _ => acc
            val params0 = List.foldl foldP C.defaultProjParams paramVals
            val nk = normKey mname
            val noUoff =
              nk = "hotineobliquemercatorazimuthcenter"
              orelse nk = "hotineobliquemercatorvariantb"
              orelse #noUoff params0
            val south = #lat0Deg params0 < 0.0 orelse #south params0
            val params = {
              lat0Deg = #lat0Deg params0, lon0Deg = #lon0Deg params0,
              lat1Deg = #lat1Deg params0, lat2Deg = #lat2Deg params0,
              k0 = #k0 params0, x0 = #x0 params0, y0 = #y0 params0,
              aziDeg = #aziDeg params0, rectifiedGridAngleDeg = #rectifiedGridAngleDeg params0,
              heightMeters = #heightMeters params0, south = south,
              zone = #zone params0, noUoff = noUoff, sweep = #sweep params0
            }
          in
            C.make {
              name = cname,
              kind = C.Projected {
                baseCrs = baseDatum,
                method = meth,
                params = params,
                unit = u,
                axisOrder = inferAxisOrder (axes, false, false)
              },
              authority = auth, scope = scopeStr, area = areaVal
            }
          end
      | "VerticalCRS" =>
          let
            val cs = parseCoordSys (es, C.metre)
            val axes = #axes cs
            val u = case axes of a :: _ => #unit a | [] => C.metre
            val dname =
              case getObj ("datum", es) of
                SOME des => Option.getOpt (getStr ("name", des), "Vertical Datum")
              | NONE => "Vertical Datum"
            val gm = getStr ("geoid_model", es)
          in
            C.make {
              name = cname,
              kind = C.Vertical {datumName = dname, unit = u, axisOrder = inferAxisOrder (axes, false, true), geoidModel = gm},
              authority = auth, scope = scopeStr, area = areaVal
            }
          end
      | "EngineeringCRS" =>
          let
            val cs = parseCoordSys (es, C.metre)
            val axes = #axes cs
            val u = case axes of a :: _ => #unit a | [] => C.metre
            val dname =
              case getObj ("datum", es) of
                SOME des => Option.getOpt (getStr ("name", des), "Engineering Datum")
              | NONE => "Engineering Datum"
          in
            C.make {
              name = cname,
              kind = C.Engineering {datumName = dname, unit = u, axisOrder = inferAxisOrder (axes, false, false)},
              authority = auth, scope = scopeStr, area = areaVal
            }
          end
      | "CompoundCRS" =>
          (case getMem ("components", es) of
             SOME (Json.Array (h :: v :: _)) =>
               C.make {
                 name = cname,
                 kind = C.Compound {
                   horizontal = fromJsonDepth (lim, depth + 1) h,
                   vertical = fromJsonDepth (lim, depth + 1) v
                 },
                 authority = auth, scope = scopeStr, area = areaVal
               }
           | _ => failCrs "PROJJSON CompoundCRS requires 2 components")
      | other => failCrsDet ("unsupported PROJJSON CRS type", other)
    end

  fun fromJson lim v =
    let val _ = L.validate lim in
      fromJsonDepth (lim, 1) v
    end

  (* ---- Crs.t -> PROJJSON Json.value ---- *)

  fun unitJson (u : C.crs_unit) : Json.value =
    if #name u = "metre" andalso realClose (#toBaseFactor u, 1.0) then Json.String "metre"
    else if #name u = "degree" andalso realClose (#toBaseFactor u, #toBaseFactor C.degree) then Json.String "degree"
    else if #name u = "unity" andalso realClose (#toBaseFactor u, 1.0) then Json.String "unity"
    else
      let
        val tname =
          case #kind u of
            C.Linear => "LinearUnit"
          | C.Angular => "AngularUnit"
          | C.Scale => "ScaleUnit"
        val idPart =
          case #epsg u of
            SOME c => [("id", Json.Object [("authority", Json.String "EPSG"), ("code", Json.int c)])]
          | NONE => []
      in
        Json.Object (
          [("type", Json.String tname),
           ("name", Json.String (#name u)),
           ("conversion_factor", fmtReal (#toBaseFactor u))] @ idPart)
      end

  fun dirJson (d : C.axis_direction) : string =
    case d of
      C.East => "east"
    | C.West => "west"
    | C.North => "north"
    | C.South => "south"
    | C.Up => "up"
    | C.Down => "down"
    | C.GeocentricX => "geocentricX"
    | C.GeocentricY => "geocentricY"
    | C.GeocentricZ => "geocentricZ"
    | C.OtherAxis s => s

  fun authField (NONE : C.authority option) = []
    | authField (SOME {authority, code}) =
        [("id", Json.Object [("authority", Json.String authority), ("code", Json.int code)])]

  fun optStrField (_, NONE) = []
    | optStrField (k, SOME s) = [(k, Json.String s)]

  fun areaFields (NONE : C.area_of_use option) = []
    | areaFields (SOME a) =
        (if String.size (#name a) > 0 then [("area", Json.String (#name a))] else [])
        @ [("bbox", Json.Object [
             ("south_latitude", fmtReal (#southLatDeg a)),
             ("west_longitude", fmtReal (#westLonDeg a)),
             ("north_latitude", fmtReal (#northLatDeg a)),
             ("east_longitude", fmtReal (#eastLonDeg a))
           ])]

  fun datumJson (d : C.datum) : Json.value =
    let
      val ell = #ellipsoid d
      val ellFields =
        if realClose (#invF ell, 0.0) then
          [("name", Json.String (#name ell)),
           ("radius", fmtReal (#a ell))]
        else
          [("name", Json.String (#name ell)),
           ("semi_major_axis", fmtReal (#a ell)),
           ("inverse_flattening", fmtReal (#invF ell))]
      val pm = #primeMeridian d
      val pmPart =
        if realClose (#lonDeg pm, 0.0) andalso #name pm = "Greenwich" then []
        else
          [("prime_meridian", Json.Object (
              [("name", Json.String (#name pm)),
               ("longitude", fmtReal (#lonDeg pm))]
              @ (case #epsg pm of
                   SOME c => [("id", Json.Object [("authority", Json.String "EPSG"), ("code", Json.int c)])]
                 | NONE => [])))]
      val idPart =
        case #epsg d of
          SOME c => [("id", Json.Object [("authority", Json.String "EPSG"), ("code", Json.int c)])]
        | NONE => []
    in
      Json.Object (
        [("type", Json.String "GeodeticReferenceFrame"),
         ("name", Json.String (#name d)),
         ("ellipsoid", Json.Object ellFields)]
        @ pmPart @ idPart)
    end

  fun csJson (subtype : string, axes : C.axis list) : Json.value =
    Json.Object [
      ("subtype", Json.String subtype),
      ("axis", Json.Array (List.map (fn a =>
        Json.Object [
          ("name", Json.String (#name a)),
          ("abbreviation", Json.String (#abbreviation a)),
          ("direction", Json.String (dirJson (#direction a))),
          ("unit", unitJson (#unit a))
        ]) axes))
    ]

  fun projMethodWktName m (p : C.proj_params) =
    case m of
      C.TransverseMercator => "Transverse Mercator"
    | C.Mercator => "Mercator (variant A)"
    | C.WebMercator => "Popular Visualisation Pseudo Mercator"
    | C.LambertConformalConic => "Lambert Conic Conformal (2SP)"
    | C.AlbersEqualArea => "Albers Equal Area"
    | C.Stereographic => "Stereographic"
    | C.ObliqueStereographic => "Oblique Stereographic"
    | C.PolarStereographic => "Polar Stereographic (variant A)"
    | C.LambertAzimuthalEqualArea => "Lambert Azimuthal Equal Area"
    | C.CylindricalEqualArea => "Cylindrical Equal Area"
    | C.ObliqueMercator =>
        if #noUoff p then "Hotine Oblique Mercator (variant B)"
        else "Hotine Oblique Mercator (variant A)"
    | C.SwissObliqueMercator => "Swiss Oblique Cylindrical"
    | C.CassiniSoldner => "Cassini-Soldner"
    | C.Polyconic => "American Polyconic"
    | C.EquidistantConic => "Equidistant Conic"
    | C.Krovak => "Krovak"
    | C.Sinusoidal => "Sinusoidal"
    | C.Equirectangular => "Equidistant Cylindrical"
    | C.EqualEarth => "Equal Earth"
    | C.NaturalEarth => "Natural Earth"
    | C.Robinson => "Robinson"
    | C.WinkelTripel => "Winkel Tripel"
    | C.Mollweide => "Mollweide"
    | C.EckertIV => "Eckert IV"
    | C.EckertVI => "Eckert VI"
    | C.WagnerIV => "Wagner IV"
    | C.WagnerVII => "Wagner VII"
    | C.Hammer => "Hammer"
    | C.Aitoff => "Aitoff"
    | C.KavrayskiyVII => "Kavrayskiy VII"
    | C.Bonne => "Bonne"
    | C.VanDerGrinten => "VanDerGrinten"
    | C.Orthographic => "Orthographic"
    | C.Gnomonic => "Gnomonic"
    | C.AzimuthalEquidistant => "Azimuthal Equidistant"
    | C.VerticalPerspective => "Vertical Perspective"
    | C.Geostationary => "Geostationary Satellite"
    | C.GallPeters => "Gall Peters"
    | C.Behrmann => "Behrmann"
    | C.GoodeHomolosine => "Goode Homolosine"

  fun paramObj (name : string, v : real, u : C.crs_unit) : Json.value =
    Json.Object [
      ("name", Json.String name),
      ("value", fmtReal v),
      ("unit", unitJson u)
    ]

  fun conversionJson (m : C.proj_method, p : C.proj_params, linU : C.crs_unit) : Json.value =
    let
      val baseParams = [
        paramObj ("Latitude of natural origin", #lat0Deg p, C.degree),
        paramObj ("Longitude of natural origin", #lon0Deg p, C.degree),
        paramObj ("Latitude of 1st standard parallel", #lat1Deg p, C.degree),
        paramObj ("Latitude of 2nd standard parallel", #lat2Deg p, C.degree),
        paramObj ("Scale factor at natural origin", #k0 p, C.unity),
        paramObj ("False easting", #x0 p / #toBaseFactor linU, linU),
        paramObj ("False northing", #y0 p / #toBaseFactor linU, linU)
      ]
      val extraAzi =
        if not (realClose (#aziDeg p, 0.0)) then
          [paramObj ("Azimuth of initial line", #aziDeg p, C.degree)]
        else []
      val extraRect =
        if not (realClose (#rectifiedGridAngleDeg p, 0.0)) then
          [paramObj ("Angle from Rectified to Skew Grid", #rectifiedGridAngleDeg p, C.degree)]
        else []
      val extraH =
        if not (realClose (#heightMeters p, 0.0)) then
          [paramObj ("Satellite height", #heightMeters p, C.metre)]
        else []
      val extraSweep =
        case #sweep p of
          SOME sw => [Json.Object [("name", Json.String "sweep"), ("value", Json.String sw)]]
        | NONE => []
      val mname = projMethodWktName m p
    in
      Json.Object [
        ("name", Json.String mname),
        ("method", Json.Object [("name", Json.String mname)]),
        ("parameters", Json.Array (baseParams @ extraAzi @ extraRect @ extraH @ extraSweep))
      ]
    end

  fun transformationJson (sh : C.datum_shift) : Json.value option =
    case sh of
      C.NoShift => NONE
    | C.Helmert3 {dx, dy, dz} =>
        SOME (Json.Object [
          ("type", Json.String "Transformation"),
          ("name", Json.String "Geocentric translations (geog2D domain)"),
          ("method", Json.Object [("name", Json.String "Geocentric translations (geog2D domain)")]),
          ("parameters", Json.Array [
             paramObj ("X-axis translation", dx, C.metre),
             paramObj ("Y-axis translation", dy, C.metre),
             paramObj ("Z-axis translation", dz, C.metre)
           ])
        ])
    | C.Helmert7 {dx, dy, dz, rx, ry, rz, ds} =>
        SOME (Json.Object [
          ("type", Json.String "Transformation"),
          ("name", Json.String "Position Vector transformation (geog2D domain)"),
          ("method", Json.Object [("name", Json.String "Position Vector transformation (geog2D domain)")]),
          ("parameters", Json.Array [
             paramObj ("X-axis translation", dx, C.metre),
             paramObj ("Y-axis translation", dy, C.metre),
             paramObj ("Z-axis translation", dz, C.metre),
             paramObj ("X-axis rotation", rx, C.degree),
             paramObj ("Y-axis rotation", ry, C.degree),
             paramObj ("Z-axis rotation", rz, C.degree),
             paramObj ("Scale difference", ds, C.unity)
           ])
        ])
    | C.Helmert14 {dx, dy, dz, rx, ry, rz, ds, ddx, ddy, ddz, drx, dry, drz, dds, epochYear} =>
        SOME (Json.Object [
          ("type", Json.String "Transformation"),
          ("name", Json.String "Time-dependent Position Vector tfm (geocentric)"),
          ("method", Json.Object [("name", Json.String "Time-dependent Position Vector tfm (geocentric)")]),
          ("parameters", Json.Array [
             paramObj ("X-axis translation", dx, C.metre),
             paramObj ("Y-axis translation", dy, C.metre),
             paramObj ("Z-axis translation", dz, C.metre),
             paramObj ("X-axis rotation", rx, C.degree),
             paramObj ("Y-axis rotation", ry, C.degree),
             paramObj ("Z-axis rotation", rz, C.degree),
             paramObj ("Scale difference", ds, C.unity),
             paramObj ("Rate of change of X-axis translation", ddx, C.metre),
             paramObj ("Rate of change of Y-axis translation", ddy, C.metre),
             paramObj ("Rate of change of Z-axis translation", ddz, C.metre),
             paramObj ("Rate of change of X-axis rotation", drx, C.degree),
             paramObj ("Rate of change of Y-axis rotation", dry, C.degree),
             paramObj ("Rate of change of Z-axis rotation", drz, C.degree),
             paramObj ("Rate of change of scale difference", dds, C.unity),
             paramObj ("Parameter reference epoch", epochYear, C.unity)
           ])
        ])
    | C.GridShift g =>
        SOME (Json.Object [
          ("type", Json.String "Transformation"),
          ("name", Json.String ("NTv2 grid shift: " ^ g)),
          ("method", Json.Object [("name", Json.String "NTv2")]),
          ("parameters", Json.Array [
             Json.Object [
               ("name", Json.String "Latitude and longitude difference file"),
               ("value", Json.String g)
             ]
           ])
        ])

  fun crsToJsonFields (topLevel : bool, allowBound : bool) (crs : C.t) : Json.value =
    let
      val schemaPart = if topLevel then [("$schema", Json.String schemaUrl)] else []
      val authPart = authField (C.authority crs)
      val metaPart = optStrField ("scope", C.scope crs) @ areaFields (C.area crs) @ authPart
      val core =
        case C.kind crs of
          C.Geographic2D {datum, unit, axisOrder} =>
            Json.Object (
              schemaPart
              @ [("type", Json.String "GeographicCRS"),
                 ("name", Json.String (C.name crs)),
                 ("datum", datumJson datum),
                 ("coordinate_system", csJson ("ellipsoidal", C.axisOrderAxes (axisOrder, unit)))]
              @ metaPart)
        | C.Geographic3D {datum, unit, zUnit, axisOrder} =>
            let
              val axes0 = C.axisOrderAxes (axisOrder, unit)
              val axes =
                case axes0 of
                  [a1, a2, a3] =>
                    [a1, a2, {name = #name a3, abbreviation = #abbreviation a3,
                              direction = #direction a3, unit = zUnit}]
                | _ => axes0
            in
              Json.Object (
                schemaPart
                @ [("type", Json.String "GeographicCRS"),
                   ("name", Json.String (C.name crs)),
                   ("datum", datumJson datum),
                   ("coordinate_system", csJson ("ellipsoidal", axes))]
                @ metaPart)
            end
        | C.Geocentric {datum, unit, axisOrder} =>
            Json.Object (
              schemaPart
              @ [("type", Json.String "GeodeticCRS"),
                 ("name", Json.String (C.name crs)),
                 ("datum", datumJson datum),
                 ("coordinate_system", csJson ("Cartesian", C.axisOrderAxes (axisOrder, unit)))]
              @ metaPart)
        | C.Projected {baseCrs, method, params, unit, axisOrder} =>
            let
              val baseGeog =
                Json.Object [
                  ("type", Json.String "GeographicCRS"),
                  ("name", Json.String (#name baseCrs)),
                  ("datum", datumJson baseCrs)
                ]
            in
              Json.Object (
                schemaPart
                @ [("type", Json.String "ProjectedCRS"),
                   ("name", Json.String (C.name crs)),
                   ("base_crs", baseGeog),
                   ("conversion", conversionJson (method, params, unit)),
                   ("coordinate_system", csJson ("Cartesian", C.axisOrderAxes (axisOrder, unit)))]
                @ metaPart)
            end
        | C.Vertical {datumName, unit, axisOrder, geoidModel} =>
            let
              val axes0 = C.axisOrderAxes (axisOrder, unit)
              val axes =
                case axes0 of
                  [a1] => [a1]
                | _ => [{name = "Gravity-related height", abbreviation = "H", direction = C.Up, unit = unit}]
            in
              Json.Object (
                schemaPart
                @ [("type", Json.String "VerticalCRS"),
                   ("name", Json.String (C.name crs)),
                   ("datum", Json.Object [("type", Json.String "VerticalReferenceFrame"), ("name", Json.String datumName)]),
                   ("coordinate_system", csJson ("vertical", axes))]
                @ optStrField ("geoid_model", geoidModel)
                @ metaPart)
            end
        | C.Engineering {datumName, unit, axisOrder} =>
            Json.Object (
              schemaPart
              @ [("type", Json.String "EngineeringCRS"),
                 ("name", Json.String (C.name crs)),
                 ("datum", Json.Object [("type", Json.String "EngineeringDatum"), ("name", Json.String datumName)]),
                 ("coordinate_system", csJson ("Cartesian", C.axisOrderAxes (axisOrder, unit)))]
              @ metaPart)
        | C.Compound {horizontal, vertical} =>
            Json.Object (
              schemaPart
              @ [("type", Json.String "CompoundCRS"),
                 ("name", Json.String (C.name crs)),
                 ("components", Json.Array [crsToJsonFields (false, true) horizontal, crsToJsonFields (false, true) vertical])]
              @ metaPart)
      val tfmOpt =
        if not allowBound then NONE
        else
          case C.kind crs of
            C.Compound _ => NONE
          | _ =>
              (case C.datum crs of
                 NONE => NONE
               | SOME d => transformationJson (#shift d))
    in
      case tfmOpt of
        NONE => core
      | SOME tfm =>
          let
            val tgtWgs = crsToJsonFields (false, false) (C.withAuthority NONE C.wgs84)
            val cleanSrc = crsToJsonFields (false, false) (C.withShift C.NoShift crs)
          in
            Json.Object (
              schemaPart
              @ [("type", Json.String "BoundCRS"),
                 ("source_crs", cleanSrc),
                 ("target_crs", tgtWgs),
                 ("transformation", tfm)]
              @ authPart)
          end
    end

  fun toJson crs = crsToJsonFields (true, true) crs

  fun fromStringWith lim s =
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
        maxArrayItems = SOME (Int.max (#maxCoords lim, 4096)),
        maxObjectMembers = SOME (Int.max (#maxParts lim, 4096)),
        maxInputBytes = SOME maxB,
        maxPatchCopyNodes = NONE
      }
      val cfg = JsonConfig.withLimits jlim JsonConfig.rfc8259
      val v = Json.parseWith cfg s handle JsonPos.JsonError e => mapJsonError e
    in
      fromJson lim v
    end

  fun fromString s = fromStringWith L.defaults s

  fun toString crs =
    Json.encode (toJson crs)
    handle JsonPos.JsonError e => mapJsonError e

  fun toPretty indent crs =
    Json.encodeIndented (Int.max (0, indent)) (toJson crs)
    handle JsonPos.JsonError e => mapJsonError e
end
