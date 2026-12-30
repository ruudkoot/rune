(* Read-only query interface over standard PROJ proj.db SQLite catalogs,
   loading EPSG/ESRI/IAU CRSs into Crs.t and Crs.registry
   (docs/plans/lib/gis.md, M12).

   Implements: PROJ_DB *)
structure ProjDb :> PROJ_DB =
struct
  structure E = GisError
  structure L = GisLimits
  structure D = Geodesy

  type authority_summary = {
    authority : string,
    crsCount : int
  }

  type crs_record = {
    authority : string,
    code : int,
    name : string,
    crsType : string,
    deprecated : bool
  }

  type t = {
    conn : Sqlite.db,
    lim : GisLimits.limits,
    ownsConn : bool,
    hasCrsView : bool,
    hasPrimeMeridian : bool,
    hasConversionParam : bool,
    hasConversionInlineParams : bool,
    hasHelmert : bool,
    hasHelmertRates : bool,
    hasHelmertUoms : bool,
    hasHelmertRateUoms : bool,
    hasVerticalCrs : bool,
    hasCompoundCrs : bool
  }

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failFmtDet (msg, det) = E.failDetail (E.FormatError, msg, det)

  fun quoteIdent (s : string) : string =
    let
      val _ =
        if s = "" orelse CharVector.exists (fn c => c = #"\000") s then
          failFmt "invalid SQL identifier"
        else ()
      val buf = CharBuf.new (String.size s + 4)
      val () = CharBuf.pushChar (buf, #"\"")
      val () = CharVector.app (fn c =>
        if c = #"\"" then CharBuf.pushString (buf, "\"\"")
        else CharBuf.pushChar (buf, c)) s
      val () = CharBuf.pushChar (buf, #"\"")
    in
      CharBuf.toString buf
    end

  val pi = Math.pi
  val radToDeg = 180.0 / pi
  val arcsecRad = pi / (180.0 * 3600.0)

  fun tableExists (conn : Sqlite.db, name : string) : bool =
    let val cat = Sqlite.schema conn
    in
      Option.isSome (SqliteSchema.findTable (cat, name))
      orelse Option.isSome (SqliteSchema.findView (cat, name))
    end

  fun tableHasColumn (conn : Sqlite.db, tbl : string, col : string) : bool =
    if not (tableExists (conn, tbl)) then false
    else
      List.exists (fn r => Ascii.eqIgnoreCase (Sqlite.colText (r, 1), col))
        (Sqlite.query (conn, "PRAGMA table_info(" ^ quoteIdent tbl ^ ")", []))

  fun wrapConn (lim : GisLimits.limits, conn : Sqlite.db, ownsConn : bool) : t =
    let
      val _ = L.validate lim
      val required = ["ellipsoid", "geodetic_datum", "geodetic_crs", "projected_crs"]
      val missing = List.filter (fn tb => not (tableExists (conn, tb))) required
      val _ =
        if not (List.null missing) then
          failFmtDet ("missing required PROJ proj.db tables", String.concatWith ", " missing)
        else ()
    in
      {conn = conn,
       lim = lim,
       ownsConn = ownsConn,
       hasCrsView = tableExists (conn, "crs_view"),
       hasPrimeMeridian = tableExists (conn, "prime_meridian"),
       hasConversionParam = tableExists (conn, "conversion_param"),
       hasConversionInlineParams = tableHasColumn (conn, "conversion", "param_1_name"),
       hasHelmert = tableExists (conn, "helmert_transformation"),
       hasHelmertRates = tableHasColumn (conn, "helmert_transformation", "rate_tx"),
       hasHelmertUoms =
         tableHasColumn (conn, "helmert_transformation", "translation_uom_auth_name")
         andalso tableHasColumn (conn, "helmert_transformation", "translation_uom_code")
         andalso tableHasColumn (conn, "helmert_transformation", "rotation_uom_auth_name")
         andalso tableHasColumn (conn, "helmert_transformation", "rotation_uom_code")
         andalso tableHasColumn (conn, "helmert_transformation", "scale_difference_uom_auth_name")
         andalso tableHasColumn (conn, "helmert_transformation", "scale_difference_uom_code"),
       hasHelmertRateUoms =
         tableHasColumn (conn, "helmert_transformation", "rate_translation_uom_auth_name")
         andalso tableHasColumn (conn, "helmert_transformation", "rate_translation_uom_code")
         andalso tableHasColumn (conn, "helmert_transformation", "rate_rotation_uom_auth_name")
         andalso tableHasColumn (conn, "helmert_transformation", "rate_rotation_uom_code")
         andalso tableHasColumn (conn, "helmert_transformation", "rate_scale_difference_uom_auth_name")
         andalso tableHasColumn (conn, "helmert_transformation", "rate_scale_difference_uom_code"),
       hasVerticalCrs = tableExists (conn, "vertical_crs"),
       hasCompoundCrs = tableExists (conn, "compound_crs")}
    end

  fun openWithLimits (lim : GisLimits.limits) (path : string) : t =
    let
      val _ = L.validate lim
      val opts : Sqlite.open_options = {
        vfs = NONE,
        readOnly = true,
        create = false,
        uri = false,
        cachePages = NONE,
        busyTimeoutMs = NONE
      }
      val conn = Sqlite.openWith (path, opts)
    in
      wrapConn (lim, conn, true)
      handle ex => (Sqlite.close conn handle _ => (); raise ex)
    end

  fun openFile path = openWithLimits L.defaults path

  fun fromDbWithLimits (lim : GisLimits.limits) (conn : Sqlite.db) : t =
    wrapConn (lim, conn, false)

  fun fromDb conn = fromDbWithLimits L.defaults conn

  fun db (p : t) = #conn p
  fun limits (p : t) = #lim p
  fun close (p : t) = if #ownsConn p then Sqlite.close (#conn p) else ()

  fun withFile path f =
    let
      val p = openFile path
      val res = f p handle ex => (close p handle _ => (); raise ex)
      val () = close p
    in
      res
    end

  (* ---- Unit of Measure, Ellipsoid, Prime Meridian, Axis ---- *)

  fun loadUnit (p : t, authOpt : string option, codeOpt : int option, defaultUnit : Crs.crs_unit) : Crs.crs_unit =
    case (authOpt, codeOpt) of
      (SOME auth, SOME code) =>
        if not (tableExists (#conn p, "unit_of_measure")) then defaultUnit
        else
          (case Sqlite.queryOne (#conn p,
             "SELECT name, type, conv_factor FROM unit_of_measure WHERE upper(auth_name) = upper(?) AND code = ?",
             [SqliteValue.Text auth, SqliteValue.Int (Int64.fromInt code)]) of
             NONE => defaultUnit
           | SOME r =>
               let
                 val uname = Sqlite.colText (r, 0)
                 val utype = Ascii.toLower (Ascii.trim (Sqlite.colText (r, 1)))
                 val factor = Sqlite.colReal (r, 2)
                 val kind =
                   case utype of
                     "linear" => Crs.Linear
                   | "angular" => Crs.Angular
                   | _ => Crs.Scale
               in
                 if Real.isFinite factor andalso factor > 0.0 then
                   Crs.customUnit {
                     name = uname,
                     kind = kind,
                     toBaseFactor = factor,
                     epsg = if Ascii.eqIgnoreCase (auth, "EPSG") then SOME code else NONE
                   }
                 else defaultUnit
               end)
    | _ => defaultUnit

  fun loadEllipsoid (p : t, auth : string, code : int) : D.ellipsoid =
    case Sqlite.queryOne (#conn p,
      "SELECT name, semi_major_axis, uom_auth_name, uom_code, inv_flattening, semi_minor_axis " ^
      "FROM ellipsoid WHERE upper(auth_name) = upper(?) AND code = ?",
      [SqliteValue.Text auth, SqliteValue.Int (Int64.fromInt code)]) of
      NONE => E.failDetail (E.InvalidCrs, "ellipsoid not found in proj.db", auth ^ ":" ^ Int.toString code)
    | SOME r =>
        let
          val ename = Sqlite.colText (r, 0)
          val aRaw = Sqlite.colReal (r, 1)
          val uAuth = Sqlite.colOpt Sqlite.colText (r, 2)
          val uCode = Sqlite.colOpt Sqlite.colInt (r, 3)
          val u = loadUnit (p, uAuth, uCode, Crs.metre)
          val aMeters = aRaw * (#toBaseFactor u)
          val _ =
            if not (Real.isFinite aMeters) orelse aMeters <= 0.0 then
              E.failDetail (E.InvalidCrs, "invalid ellipsoid semi_major_axis in proj.db", ename)
            else ()
          val invFOpt = Sqlite.colOpt Sqlite.colReal (r, 4)
          val bOpt = Sqlite.colOpt Sqlite.colReal (r, 5)
          val invF =
            case invFOpt of
              SOME f => if Real.isFinite f andalso f > 0.0 then f else 0.0
            | NONE =>
                case bOpt of
                  SOME bRaw =>
                    let
                      val bMeters = bRaw * (#toBaseFactor u)
                      val _ =
                        if not (Real.isFinite bMeters) orelse bMeters <= 0.0 then
                          E.failDetail (E.InvalidCrs, "invalid ellipsoid semi_minor_axis in proj.db", ename)
                        else ()
                      val diff = aMeters - bMeters
                    in
                      if Real.abs diff <= 1.0e~12 * aMeters then 0.0
                      else if diff < 0.0 then
                        E.failDetail (E.InvalidCrs, "ellipsoid semi_minor_axis exceeds semi_major_axis", ename)
                      else aMeters / diff
                    end
                | NONE => 0.0
        in
          D.customEllipsoid {name = ename, a = aMeters, invF = invF}
        end

  fun loadPrimeMeridian (p : t, authOpt : string option, codeOpt : int option) : Crs.prime_meridian =
    case (authOpt, codeOpt) of
      (SOME auth, SOME code) =>
        if not (#hasPrimeMeridian p) then
          if Ascii.eqIgnoreCase (auth, "EPSG") andalso code = 8903 then Crs.paris
          else if Ascii.eqIgnoreCase (auth, "EPSG") andalso code = 8909 then Crs.ferro
          else if Ascii.eqIgnoreCase (auth, "EPSG") andalso code = 8906 then Crs.rome
          else Crs.greenwich
        else
          (case Sqlite.queryOne (#conn p,
             "SELECT name, longitude, uom_auth_name, uom_code FROM prime_meridian " ^
             "WHERE upper(auth_name) = upper(?) AND code = ?",
             [SqliteValue.Text auth, SqliteValue.Int (Int64.fromInt code)]) of
             NONE => Crs.greenwich
           | SOME r =>
               let
                 val nm = Sqlite.colText (r, 0)
                 val lonRaw = Sqlite.colReal (r, 1)
                 val u = loadUnit (p, Sqlite.colOpt Sqlite.colText (r, 2), Sqlite.colOpt Sqlite.colInt (r, 3), Crs.degree)
                 val lonDeg = lonRaw * (#toBaseFactor u) * radToDeg
               in
                 {name = nm,
                  lonDeg = lonDeg,
                  epsg = if Ascii.eqIgnoreCase (auth, "EPSG") then SOME code else NONE}
               end)
    | _ => Crs.greenwich

  fun parseAxisDir s =
    case Ascii.toLower (Ascii.trim s) of
      "east" => Crs.East
    | "west" => Crs.West
    | "north" => Crs.North
    | "south" => Crs.South
    | "up" => Crs.Up
    | "down" => Crs.Down
    | "geocentricx" => Crs.GeocentricX
    | "geocentricy" => Crs.GeocentricY
    | "geocentricz" => Crs.GeocentricZ
    | other => Crs.OtherAxis other

  fun loadAxes (p : t, csAuthOpt : string option, csCodeOpt : int option, fallbackUnit : Crs.crs_unit)
      : Crs.axis_order * Crs.crs_unit * Crs.crs_unit =
    case (csAuthOpt, csCodeOpt) of
      (SOME csAuth, SOME csCode) =>
        if not (tableExists (#conn p, "axis")) then
          (case #kind fallbackUnit of
             Crs.Angular => (Crs.LatLon, fallbackUnit, Crs.metre)
           | _ => (Crs.EastNorth, fallbackUnit, Crs.metre))
        else
          let
            val rows = Sqlite.query (#conn p,
              "SELECT name, abbrev, orientation, uom_auth_name, uom_code " ^
              "FROM axis WHERE upper(coordinate_system_auth_name) = upper(?) AND coordinate_system_code = ? " ^
              "ORDER BY axis_order",
              [SqliteValue.Text csAuth, SqliteValue.Int (Int64.fromInt csCode)])
            val axes : Crs.axis list =
              List.map (fn r =>
                {name = Sqlite.colText (r, 0),
                 abbreviation = Sqlite.colText (r, 1),
                 direction = parseAxisDir (Sqlite.colText (r, 2)),
                 unit = loadUnit (p, Sqlite.colOpt Sqlite.colText (r, 3), Sqlite.colOpt Sqlite.colInt (r, 4), fallbackUnit)})
                rows
          in
            case axes of
              [a1, a2] =>
                let
                  val ord =
                    if #kind (#unit a1) = Crs.Angular then
                      (case (#direction a1, #direction a2) of
                         (Crs.North, Crs.East) => Crs.LatLon
                       | (Crs.East, Crs.North) => Crs.LonLat
                       | _ => Crs.CustomAxes axes)
                    else
                      (case (#direction a1, #direction a2) of
                         (Crs.East, Crs.North) => Crs.EastNorth
                       | (Crs.North, Crs.East) => Crs.NorthEast
                       | _ => Crs.CustomAxes axes)
                in
                  (ord, #unit a1, Crs.metre)
                end
            | [a1, a2, a3] =>
                let
                  val ord =
                    case (#direction a1, #direction a2, #direction a3) of
                      (Crs.GeocentricX, Crs.GeocentricY, Crs.GeocentricZ) => Crs.GeocentricXYZ
                    | (Crs.North, Crs.East, Crs.Up) =>
                        if #kind (#unit a1) = Crs.Angular then Crs.LatLonH else Crs.NorthEastUp
                    | (Crs.East, Crs.North, Crs.Up) =>
                        if #kind (#unit a1) = Crs.Angular then Crs.LonLatH else Crs.EastNorthUp
                    | _ => Crs.CustomAxes axes
                in
                  (ord, #unit a1, #unit a3)
                end
            | _ =>
                if #kind fallbackUnit = Crs.Angular then (Crs.LatLon, fallbackUnit, Crs.metre)
                else (Crs.EastNorth, fallbackUnit, Crs.metre)
          end
    | _ =>
        if #kind fallbackUnit = Crs.Angular then (Crs.LatLon, fallbackUnit, Crs.metre)
        else (Crs.EastNorth, fallbackUnit, Crs.metre)

  (* ---- Helmert Transformation Lookup ---- *)

  fun nonZero r = Real.isFinite r andalso Real.abs r > 1.0e~15

  val defaultArcsecUnit : Crs.crs_unit =
    Crs.customUnit {name = "arc-second", kind = Crs.Angular, toBaseFactor = arcsecRad, epsg = SOME 9104}

  val defaultPpmUnit : Crs.crs_unit =
    Crs.customUnit {name = "parts per million", kind = Crs.Scale, toBaseFactor = 1.0e~6, epsg = SOME 9202}

  val defaultUnityUnit : Crs.crs_unit =
    Crs.customUnit {name = "unity", kind = Crs.Scale, toBaseFactor = 1.0, epsg = SOME 9201}

  fun lookupHelmertShift (p : t, crsAuth : string, crsCode : int) : Crs.datum_shift =
    if not (#hasHelmert p) then Crs.NoShift
    else
      let
        val baseCols = "method_code, method_name, tx, ty, tz, rx, ry, rz, scale_difference"
        val rateCols =
          if #hasHelmertRates p then
            ", rate_tx, rate_ty, rate_tz, rate_rx, rate_ry, rate_rz, rate_scale_difference, epoch"
          else ""
        val uomStart = if #hasHelmertRates p then 17 else 9
        val uomCols =
          if #hasHelmertUoms p then
            ", translation_uom_auth_name, translation_uom_code" ^
            ", rotation_uom_auth_name, rotation_uom_code" ^
            ", scale_difference_uom_auth_name, scale_difference_uom_code"
          else ""
        val rateUomStart = uomStart + (if #hasHelmertUoms p then 6 else 0)
        val rateUomCols =
          if #hasHelmertRates p andalso #hasHelmertRateUoms p then
            ", rate_translation_uom_auth_name, rate_translation_uom_code" ^
            ", rate_rotation_uom_auth_name, rate_rotation_uom_code" ^
            ", rate_scale_difference_uom_auth_name, rate_scale_difference_uom_code"
          else ""
        val colsSql = baseCols ^ rateCols ^ uomCols ^ rateUomCols
        fun queryDir (srcA, srcC, dstA, dstC) =
          Sqlite.queryOne (#conn p,
            "SELECT " ^ colsSql ^ " FROM helmert_transformation " ^
            "WHERE upper(source_crs_auth_name) = upper(?) AND source_crs_code = ? " ^
            "AND upper(target_crs_auth_name) = upper(?) AND target_crs_code = ? " ^
            "AND COALESCE(deprecated, 0) = 0 " ^
            "ORDER BY code LIMIT 1",
            [SqliteValue.Text srcA, SqliteValue.Int (Int64.fromInt srcC),
             SqliteValue.Text dstA, SqliteValue.Int (Int64.fromInt dstC)])
        val (rowOpt, signFlip) =
          case queryDir (crsAuth, crsCode, "EPSG", 4326) of
            SOME r => (SOME r, 1.0)
          | NONE =>
              case queryDir ("EPSG", 4326, crsAuth, crsCode) of
                SOME r => (SOME r, ~1.0)
              | NONE => (NONE, 1.0)
      in
        case rowOpt of
          NONE => Crs.NoShift
        | SOME r =>
            let
              val mCode = Option.getOpt (Sqlite.colOpt Sqlite.colInt (r, 0), 0)
              val mName = Ascii.toLower (Option.getOpt (Sqlite.colOpt Sqlite.colText (r, 1), ""))
              val isCoordFrame =
                mCode = 9607 orelse mCode = 1032 orelse mCode = 1054 orelse mCode = 1057
                orelse String.isSubstring "coordinate frame" mName
              val rotSign = if isCoordFrame then ~signFlip else signFlip
              val (tScale, rScale, sScale) =
                if #hasHelmertUoms p then
                  let
                    val tu = loadUnit (p, Sqlite.colOpt Sqlite.colText (r, uomStart),
                                          Sqlite.colOpt Sqlite.colInt (r, uomStart + 1), Crs.metre)
                    val ru = loadUnit (p, Sqlite.colOpt Sqlite.colText (r, uomStart + 2),
                                          Sqlite.colOpt Sqlite.colInt (r, uomStart + 3), defaultArcsecUnit)
                    val su = loadUnit (p, Sqlite.colOpt Sqlite.colText (r, uomStart + 4),
                                          Sqlite.colOpt Sqlite.colInt (r, uomStart + 5), defaultPpmUnit)
                  in
                    (#toBaseFactor tu, #toBaseFactor ru / arcsecRad, #toBaseFactor su * 1.0e6)
                  end
                else (1.0, 1.0, 1.0)
              val dx = signFlip * tScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 2), 0.0)
              val dy = signFlip * tScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 3), 0.0)
              val dz = signFlip * tScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 4), 0.0)
              val rx = rotSign * rScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 5), 0.0)
              val ry = rotSign * rScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 6), 0.0)
              val rz = rotSign * rScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 7), 0.0)
              val ds = signFlip * sScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 8), 0.0)
            in
              if #hasHelmertRates p then
                let
                  val (rtScale, rrScale, rsScale) =
                    if #hasHelmertRateUoms p then
                      let
                        val tu = loadUnit (p, Sqlite.colOpt Sqlite.colText (r, rateUomStart),
                                              Sqlite.colOpt Sqlite.colInt (r, rateUomStart + 1), Crs.metre)
                        val ru = loadUnit (p, Sqlite.colOpt Sqlite.colText (r, rateUomStart + 2),
                                              Sqlite.colOpt Sqlite.colInt (r, rateUomStart + 3), defaultArcsecUnit)
                        val su = loadUnit (p, Sqlite.colOpt Sqlite.colText (r, rateUomStart + 4),
                                              Sqlite.colOpt Sqlite.colInt (r, rateUomStart + 5), defaultPpmUnit)
                      in
                        (#toBaseFactor tu, #toBaseFactor ru / arcsecRad, #toBaseFactor su * 1.0e6)
                      end
                    else (1.0, 1.0, 1.0)
                  val ddx = signFlip * rtScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 9), 0.0)
                  val ddy = signFlip * rtScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 10), 0.0)
                  val ddz = signFlip * rtScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 11), 0.0)
                  val drx = rotSign * rrScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 12), 0.0)
                  val dry = rotSign * rrScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 13), 0.0)
                  val drz = rotSign * rrScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 14), 0.0)
                  val dds = signFlip * rsScale * Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 15), 0.0)
                  val epoch = Option.getOpt (Sqlite.colOpt Sqlite.colReal (r, 16), 2000.0)
                in
                  if nonZero ddx orelse nonZero ddy orelse nonZero ddz
                     orelse nonZero drx orelse nonZero dry orelse nonZero drz orelse nonZero dds then
                    Crs.Helmert14 {
                      dx = dx, dy = dy, dz = dz, rx = rx, ry = ry, rz = rz, ds = ds,
                      ddx = ddx, ddy = ddy, ddz = ddz, drx = drx, dry = dry, drz = drz, dds = dds,
                      epochYear = epoch
                    }
                  else if nonZero rx orelse nonZero ry orelse nonZero rz orelse nonZero ds then
                    Crs.Helmert7 {dx = dx, dy = dy, dz = dz, rx = rx, ry = ry, rz = rz, ds = ds}
                  else if nonZero dx orelse nonZero dy orelse nonZero dz then
                    Crs.Helmert3 {dx = dx, dy = dy, dz = dz}
                  else Crs.NoShift
                end
              else if nonZero rx orelse nonZero ry orelse nonZero rz orelse nonZero ds then
                Crs.Helmert7 {dx = dx, dy = dy, dz = dz, rx = rx, ry = ry, rz = rz, ds = ds}
              else if nonZero dx orelse nonZero dy orelse nonZero dz then
                Crs.Helmert3 {dx = dx, dy = dy, dz = dz}
              else Crs.NoShift
            end
      end

  fun loadDatum (p : t, auth : string, code : int, shift : Crs.datum_shift) : Crs.datum =
    case Sqlite.queryOne (#conn p,
      "SELECT name, ellipsoid_auth_name, ellipsoid_code, prime_meridian_auth_name, prime_meridian_code " ^
      "FROM geodetic_datum WHERE upper(auth_name) = upper(?) AND code = ?",
      [SqliteValue.Text auth, SqliteValue.Int (Int64.fromInt code)]) of
      NONE => E.failDetail (E.InvalidCrs, "geodetic datum not found in proj.db", auth ^ ":" ^ Int.toString code)
    | SOME r =>
        let
          val dname = Sqlite.colText (r, 0)
          val ellAuth = Sqlite.colText (r, 1)
          val ellCode = Sqlite.colInt (r, 2)
          val ell = loadEllipsoid (p, ellAuth, ellCode)
          val pm = loadPrimeMeridian (p, Sqlite.colOpt Sqlite.colText (r, 3), Sqlite.colOpt Sqlite.colInt (r, 4))
        in
          {name = dname,
           ellipsoid = ell,
           primeMeridian = pm,
           shift = shift,
           gridHint = NONE,
           epsg = if Ascii.eqIgnoreCase (auth, "EPSG") then SOME code else NONE}
        end

  (* ---- Conversion & Projection Method/Parameters ---- *)

  fun normalizeProjMethod (mName : string, convName : string) : Crs.proj_method =
    let
      val lm = Ascii.toLower (Ascii.trim mName)
    in
      if String.isSubstring "popular visualisation pseudo mercator" lm
         orelse String.isSubstring "pseudo-mercator" lm then
        Crs.WebMercator
      else if String.isSubstring "transverse mercator (south" lm then
        Crs.TransverseMercator
      else
        case Crs.projMethodFromName mName of
          SOME m => m
        | NONE =>
            if String.isSubstring "utm" (Ascii.toLower convName) then Crs.TransverseMercator
            else E.failDetail (E.InvalidCrs, "unsupported projection method in proj.db", mName)
    end

  fun loadConversionParams (p : t, convAuth : string, convCode : int)
      : (string * real * string option * int option) list =
    if #hasConversionParam p then
      List.map (fn r =>
        (Sqlite.colText (r, 0),
         Sqlite.colReal (r, 1),
         Sqlite.colOpt Sqlite.colText (r, 2),
         Sqlite.colOpt Sqlite.colInt (r, 3)))
        (Sqlite.query (#conn p,
          "SELECT param_name, param_value, uom_auth_name, uom_code FROM conversion_param " ^
          "WHERE upper(conversion_auth_name) = upper(?) AND conversion_code = ?",
          [SqliteValue.Text convAuth, SqliteValue.Int (Int64.fromInt convCode)]))
    else if #hasConversionInlineParams p then
      let
        val cols =
          List.concat (List.tabulate (7, fn i =>
            let val k = Int.toString (i + 1)
            in ["param_" ^ k ^ "_name", "param_" ^ k ^ "_value",
                "param_" ^ k ^ "_uom_auth_name", "param_" ^ k ^ "_uom_code"]
            end))
        val sql =
          "SELECT " ^ String.concatWith ", " cols ^
          " FROM conversion WHERE upper(auth_name) = upper(?) AND code = ?"
      in
        case Sqlite.queryOne (#conn p, sql,
          [SqliteValue.Text convAuth, SqliteValue.Int (Int64.fromInt convCode)]) of
          NONE => []
        | SOME r =>
            let
              fun collect i acc =
                if i >= 7 then List.rev acc
                else
                  let
                    val base = i * 4
                    val nmOpt = Sqlite.colOpt Sqlite.colText (r, base)
                    val valOpt = Sqlite.colOpt Sqlite.colReal (r, base + 1)
                    val ua = Sqlite.colOpt Sqlite.colText (r, base + 2)
                    val uc = Sqlite.colOpt Sqlite.colInt (r, base + 3)
                  in
                    case (nmOpt, valOpt) of
                      (SOME nm, SOME v) => collect (i + 1) ((nm, v, ua, uc) :: acc)
                    | _ => collect (i + 1) acc
                  end
            in
              collect 0 []
            end
      end
    else []

  fun loadConversion (p : t, convAuth : string, convCode : int) : Crs.proj_method * Crs.proj_params =
    case Sqlite.queryOne (#conn p,
      "SELECT name, method_name FROM conversion WHERE upper(auth_name) = upper(?) AND code = ?",
      [SqliteValue.Text convAuth, SqliteValue.Int (Int64.fromInt convCode)]) of
      NONE => E.failDetail (E.InvalidCrs, "conversion not found in proj.db", convAuth ^ ":" ^ Int.toString convCode)
    | SOME r =>
        let
          val convName = Sqlite.colText (r, 0)
          val mName = Sqlite.colText (r, 1)
          val method = normalizeProjMethod (mName, convName)
          val rawParams = loadConversionParams (p, convAuth, convCode)
          fun toDeg (v, ua, uc) =
            let val u = loadUnit (p, ua, uc, Crs.degree)
            in v * (#toBaseFactor u) * radToDeg end
          fun toMeters (v, ua, uc) =
            let val u = loadUnit (p, ua, uc, Crs.metre)
            in v * (#toBaseFactor u) end
          fun toScale (v, ua, uc) =
            let val u = loadUnit (p, ua, uc, defaultUnityUnit)
            in v * (#toBaseFactor u) end
          fun applyParam ((pname, pval, ua, uc), pr : Crs.proj_params) : Crs.proj_params =
            let
              val _ =
                if Real.isFinite pval then ()
                else E.failDetail (E.InvalidCrs, "non-finite projection parameter in proj.db", pname)
              val k = Ascii.toLower (Ascii.trim pname)
            in
              if k = "latitude of natural origin"
                 orelse k = "latitude of false origin"
                 orelse k = "latitude of projection centre"
                 orelse k = "latitude of origin"
                 orelse k = "latitude of standard parallel" then
                {lat0Deg = toDeg (pval, ua, uc), lon0Deg = #lon0Deg pr,
                 lat1Deg = if k = "latitude of standard parallel" then toDeg (pval, ua, uc) else #lat1Deg pr,
                 lat2Deg = #lat2Deg pr, k0 = #k0 pr, x0 = #x0 pr, y0 = #y0 pr,
                 aziDeg = #aziDeg pr, rectifiedGridAngleDeg = #rectifiedGridAngleDeg pr,
                 heightMeters = #heightMeters pr, south = #south pr, zone = #zone pr,
                 noUoff = #noUoff pr, sweep = #sweep pr}
              else if k = "longitude of natural origin"
                      orelse k = "longitude of false origin"
                      orelse k = "longitude of projection centre"
                      orelse k = "longitude of origin"
                      orelse k = "central meridian" then
                {lat0Deg = #lat0Deg pr, lon0Deg = toDeg (pval, ua, uc),
                 lat1Deg = #lat1Deg pr, lat2Deg = #lat2Deg pr, k0 = #k0 pr,
                 x0 = #x0 pr, y0 = #y0 pr, aziDeg = #aziDeg pr,
                 rectifiedGridAngleDeg = #rectifiedGridAngleDeg pr,
                 heightMeters = #heightMeters pr, south = #south pr, zone = #zone pr,
                 noUoff = #noUoff pr, sweep = #sweep pr}
              else if k = "latitude of 1st standard parallel" then
                {lat0Deg = #lat0Deg pr, lon0Deg = #lon0Deg pr,
                 lat1Deg = toDeg (pval, ua, uc), lat2Deg = #lat2Deg pr, k0 = #k0 pr,
                 x0 = #x0 pr, y0 = #y0 pr, aziDeg = #aziDeg pr,
                 rectifiedGridAngleDeg = #rectifiedGridAngleDeg pr,
                 heightMeters = #heightMeters pr, south = #south pr, zone = #zone pr,
                 noUoff = #noUoff pr, sweep = #sweep pr}
              else if k = "latitude of 2nd standard parallel" then
                {lat0Deg = #lat0Deg pr, lon0Deg = #lon0Deg pr,
                 lat1Deg = #lat1Deg pr, lat2Deg = toDeg (pval, ua, uc), k0 = #k0 pr,
                 x0 = #x0 pr, y0 = #y0 pr, aziDeg = #aziDeg pr,
                 rectifiedGridAngleDeg = #rectifiedGridAngleDeg pr,
                 heightMeters = #heightMeters pr, south = #south pr, zone = #zone pr,
                 noUoff = #noUoff pr, sweep = #sweep pr}
              else if k = "scale factor at natural origin"
                      orelse k = "scale factor on initial line"
                      orelse k = "scale factor at projection centre" then
                {lat0Deg = #lat0Deg pr, lon0Deg = #lon0Deg pr,
                 lat1Deg = #lat1Deg pr, lat2Deg = #lat2Deg pr, k0 = toScale (pval, ua, uc),
                 x0 = #x0 pr, y0 = #y0 pr, aziDeg = #aziDeg pr,
                 rectifiedGridAngleDeg = #rectifiedGridAngleDeg pr,
                 heightMeters = #heightMeters pr, south = #south pr, zone = #zone pr,
                 noUoff = #noUoff pr, sweep = #sweep pr}
              else if k = "false easting"
                      orelse k = "easting at false origin"
                      orelse k = "easting at projection centre" then
                {lat0Deg = #lat0Deg pr, lon0Deg = #lon0Deg pr,
                 lat1Deg = #lat1Deg pr, lat2Deg = #lat2Deg pr, k0 = #k0 pr,
                 x0 = toMeters (pval, ua, uc), y0 = #y0 pr, aziDeg = #aziDeg pr,
                 rectifiedGridAngleDeg = #rectifiedGridAngleDeg pr,
                 heightMeters = #heightMeters pr, south = #south pr, zone = #zone pr,
                 noUoff = #noUoff pr, sweep = #sweep pr}
              else if k = "false northing"
                      orelse k = "northing at false origin"
                      orelse k = "northing at projection centre" then
                {lat0Deg = #lat0Deg pr, lon0Deg = #lon0Deg pr,
                 lat1Deg = #lat1Deg pr, lat2Deg = #lat2Deg pr, k0 = #k0 pr,
                 x0 = #x0 pr, y0 = toMeters (pval, ua, uc), aziDeg = #aziDeg pr,
                 rectifiedGridAngleDeg = #rectifiedGridAngleDeg pr,
                 heightMeters = #heightMeters pr, south = #south pr, zone = #zone pr,
                 noUoff = #noUoff pr, sweep = #sweep pr}
              else if k = "azimuth of initial line"
                      orelse k = "azimuth at projection centre" then
                {lat0Deg = #lat0Deg pr, lon0Deg = #lon0Deg pr,
                 lat1Deg = #lat1Deg pr, lat2Deg = #lat2Deg pr, k0 = #k0 pr,
                 x0 = #x0 pr, y0 = #y0 pr, aziDeg = toDeg (pval, ua, uc),
                 rectifiedGridAngleDeg = #rectifiedGridAngleDeg pr,
                 heightMeters = #heightMeters pr, south = #south pr, zone = #zone pr,
                 noUoff = #noUoff pr, sweep = #sweep pr}
              else if k = "angle from rectified to skew grid" then
                {lat0Deg = #lat0Deg pr, lon0Deg = #lon0Deg pr,
                 lat1Deg = #lat1Deg pr, lat2Deg = #lat2Deg pr, k0 = #k0 pr,
                 x0 = #x0 pr, y0 = #y0 pr, aziDeg = #aziDeg pr,
                 rectifiedGridAngleDeg = toDeg (pval, ua, uc),
                 heightMeters = #heightMeters pr, south = #south pr, zone = #zone pr,
                 noUoff = #noUoff pr, sweep = #sweep pr}
              else pr
            end
          val params = List.foldl applyParam Crs.defaultProjParams rawParams
        in
          (method, params)
        end

  (* ---- Loading Geodetic / Projected / Vertical / Compound CRSs ---- *)

  fun loadGeodeticCrs (p : t, auth : string, code : int) : Crs.t option =
    case Sqlite.queryOne (#conn p,
      "SELECT name, type, datum_auth_name, datum_code, coordinate_system_auth_name, coordinate_system_code " ^
      "FROM geodetic_crs WHERE upper(auth_name) = upper(?) AND code = ?",
      [SqliteValue.Text auth, SqliteValue.Int (Int64.fromInt code)]) of
      NONE => NONE
    | SOME r =>
        let
          val cname = Sqlite.colText (r, 0)
          val gtype = Ascii.toLower (Ascii.trim (Sqlite.colText (r, 1)))
          val dAuth = Sqlite.colText (r, 2)
          val dCode = Sqlite.colInt (r, 3)
          val csAuth = Sqlite.colOpt Sqlite.colText (r, 4)
          val csCode = Sqlite.colOpt Sqlite.colInt (r, 5)
          val shift = lookupHelmertShift (p, auth, code)
          val datum = loadDatum (p, dAuth, dCode, shift)
          val fallbackUnit = if gtype = "geocentric" then Crs.metre else Crs.degree
          val (axOrd, u, zu) = loadAxes (p, csAuth, csCode, fallbackUnit)
          val kind =
            case gtype of
              "geocentric" => Crs.Geocentric {datum = datum, unit = u, axisOrder = axOrd}
            | "geographic 3d" => Crs.Geographic3D {datum = datum, unit = u, zUnit = zu, axisOrder = axOrd}
            | _ => Crs.Geographic2D {datum = datum, unit = u, axisOrder = axOrd}
        in
          SOME (Crs.make {
            name = cname,
            kind = kind,
            authority = SOME {authority = Ascii.toUpper auth, code = code},
            scope = NONE,
            area = NONE
          })
        end

  fun loadProjectedCrs (p : t, auth : string, code : int) : Crs.t option =
    case Sqlite.queryOne (#conn p,
      "SELECT name, geodetic_crs_auth_name, geodetic_crs_code, conversion_auth_name, conversion_code, " ^
      "coordinate_system_auth_name, coordinate_system_code " ^
      "FROM projected_crs WHERE upper(auth_name) = upper(?) AND code = ?",
      [SqliteValue.Text auth, SqliteValue.Int (Int64.fromInt code)]) of
      NONE => NONE
    | SOME r =>
        let
          val cname = Sqlite.colText (r, 0)
          val baseAuth = Sqlite.colText (r, 1)
          val baseCode = Sqlite.colInt (r, 2)
          val convAuth = Sqlite.colText (r, 3)
          val convCode = Sqlite.colInt (r, 4)
          val csAuth = Sqlite.colOpt Sqlite.colText (r, 5)
          val csCode = Sqlite.colOpt Sqlite.colInt (r, 6)
          val baseDatum =
            case loadGeodeticCrs (p, baseAuth, baseCode) of
              SOME baseCrs =>
                (case Crs.datum baseCrs of
                   SOME d => d
                 | NONE => E.fail (E.InvalidCrs, "projected_crs base CRS has no datum"))
            | NONE => E.failDetail (E.InvalidCrs, "base geodetic_crs not found",
                baseAuth ^ ":" ^ Int.toString baseCode)
          val (method, params) = loadConversion (p, convAuth, convCode)
          val (axOrd, u, _) = loadAxes (p, csAuth, csCode, Crs.metre)
        in
          SOME (Crs.make {
            name = cname,
            kind = Crs.Projected {
              baseCrs = baseDatum,
              method = method,
              params = params,
              unit = u,
              axisOrder = axOrd
            },
            authority = SOME {authority = Ascii.toUpper auth, code = code},
            scope = NONE,
            area = NONE
          })
        end

  fun loadVerticalCrs (p : t, auth : string, code : int) : Crs.t option =
    if not (#hasVerticalCrs p) then NONE
    else
      case Sqlite.queryOne (#conn p,
        "SELECT name, datum_auth_name, datum_code, coordinate_system_auth_name, coordinate_system_code " ^
        "FROM vertical_crs WHERE upper(auth_name) = upper(?) AND code = ?",
        [SqliteValue.Text auth, SqliteValue.Int (Int64.fromInt code)]) of
        NONE => NONE
      | SOME r =>
          let
            val cname = Sqlite.colText (r, 0)
            val dAuth = Sqlite.colText (r, 1)
            val dCode = Sqlite.colInt (r, 2)
            val dName =
              if tableExists (#conn p, "vertical_datum") then
                case Sqlite.queryOne (#conn p,
                  "SELECT name FROM vertical_datum WHERE upper(auth_name) = upper(?) AND code = ?",
                  [SqliteValue.Text dAuth, SqliteValue.Int (Int64.fromInt dCode)]) of
                  SOME dr => Sqlite.colText (dr, 0)
                | NONE => dAuth ^ ":" ^ Int.toString dCode
              else dAuth ^ ":" ^ Int.toString dCode
            val (_, u, _) = loadAxes (p, Sqlite.colOpt Sqlite.colText (r, 3), Sqlite.colOpt Sqlite.colInt (r, 4), Crs.metre)
          in
            SOME (Crs.make {
              name = cname,
              kind = Crs.Vertical {
                datumName = dName,
                unit = u,
                axisOrder = Crs.EastNorthUp,
                geoidModel = NONE
              },
              authority = SOME {authority = Ascii.toUpper auth, code = code},
              scope = NONE,
              area = NONE
            })
          end

  fun loadCrsDepth (depth : int, p : t, auth : string, code : int) : Crs.t option =
    if depth > 4 then
      E.fail (E.LimitExceeded, "cyclic CRS reference in proj.db")
    else
      case loadGeodeticCrs (p, auth, code) of
        SOME c => SOME c
      | NONE =>
          (case loadProjectedCrs (p, auth, code) of
             SOME c => SOME c
           | NONE =>
               (case loadVerticalCrs (p, auth, code) of
                  SOME c => SOME c
                | NONE =>
                    if not (#hasCompoundCrs p) then NONE
                    else
                      case Sqlite.queryOne (#conn p,
                        "SELECT name, horiz_crs_auth_name, horiz_crs_code, vertical_crs_auth_name, vertical_crs_code " ^
                        "FROM compound_crs WHERE upper(auth_name) = upper(?) AND code = ?",
                        [SqliteValue.Text auth, SqliteValue.Int (Int64.fromInt code)]) of
                        NONE => NONE
                      | SOME r =>
                          let
                            val cname = Sqlite.colText (r, 0)
                            val hA = Sqlite.colText (r, 1)
                            val hC = Sqlite.colInt (r, 2)
                            val vA = Sqlite.colText (r, 3)
                            val vC = Sqlite.colInt (r, 4)
                          in
                            case (loadCrsDepth (depth + 1, p, hA, hC), loadCrsDepth (depth + 1, p, vA, vC)) of
                              (SOME h, SOME v) =>
                                SOME (Crs.make {
                                  name = cname,
                                  kind = Crs.Compound {horizontal = h, vertical = v},
                                  authority = SOME {authority = Ascii.toUpper auth, code = code},
                                  scope = NONE,
                                  area = NONE
                                })
                            | _ => NONE
                          end))

  fun loadCrs (p : t, auth : string, code : int) : Crs.t option =
    loadCrsDepth (0, p, auth, code)

  fun loadEpsg (p : t, code : int) : Crs.t option =
    loadCrs (p, "EPSG", code)

  (* ---- Catalog Listing & Registry Population ---- *)

  fun decodeRecordRow r : crs_record = {
    authority = Sqlite.colText (r, 0),
    code = Sqlite.colInt (r, 1),
    name = Sqlite.colText (r, 2),
    crsType = Sqlite.colText (r, 3),
    deprecated = Sqlite.colInt (r, 4) <> 0
  }

  fun fallbackUnionSql (p : t) : string =
    let
      val base = [
        "SELECT auth_name, code, name, type, COALESCE(deprecated, 0) AS deprecated FROM geodetic_crs",
        "SELECT auth_name, code, name, 'projected' AS type, COALESCE(deprecated, 0) AS deprecated FROM projected_crs"
      ]
      val withV =
        if #hasVerticalCrs p then
          base @ ["SELECT auth_name, code, name, 'vertical' AS type, COALESCE(deprecated, 0) AS deprecated FROM vertical_crs"]
        else base
      val withC =
        if #hasCompoundCrs p then
          withV @ ["SELECT auth_name, code, name, 'compound' AS type, COALESCE(deprecated, 0) AS deprecated FROM compound_crs"]
        else withV
    in
      String.concatWith " UNION ALL " withC
    end

  fun catalogSourceSql (p : t) : string =
    if #hasCrsView p then
      "SELECT auth_name, code, name, type, COALESCE(deprecated, 0) AS deprecated FROM crs_view"
    else
      fallbackUnionSql p

  fun listAuthorities (p : t) : authority_summary list =
    let
      val sql =
        "SELECT auth_name, COUNT(*) FROM (" ^ catalogSourceSql p ^ ") AS c " ^
        "WHERE deprecated = 0 GROUP BY auth_name ORDER BY auth_name"
    in
      List.map (fn r => {
        authority = Sqlite.colText (r, 0),
        crsCount = Sqlite.colInt (r, 1)
      }) (Sqlite.query (#conn p, sql, []))
    end

  fun listCrs (p : t, {authority, includeDeprecated, limit}) : crs_record list =
    let
      val conds = ref ([] : string list)
      val params = ref ([] : SqliteValue.value list)
      val () =
        case authority of
          NONE => ()
        | SOME a =>
            (conds := "upper(auth_name) = upper(?)" :: !conds;
             params := SqliteValue.Text a :: !params)
      val () =
        if includeDeprecated then ()
        else conds := "deprecated = 0" :: !conds
      val whereSql =
        case List.rev (!conds) of
          [] => ""
        | cs => " WHERE " ^ String.concatWith " AND " cs
      val limitSql =
        case limit of
          NONE => ""
        | SOME n =>
            let
              val _ = L.checkParts (#lim p, n)
            in
              " LIMIT " ^ Int.toString n
            end
      val sql =
        "SELECT auth_name, code, name, type, deprecated FROM (" ^ catalogSourceSql p ^ ") AS c" ^
        whereSql ^ " ORDER BY auth_name, code" ^ limitSql
      val st = Sqlite.prepare (#conn p, sql)
      val () = Sqlite.bindAll (st, List.rev (!params))
      val (rowsRev, _) =
        Sqlite.fold (fn (r, (acc, cnt)) =>
          let
            val next = cnt + 1
            val _ = L.checkParts (#lim p, next)
          in
            (decodeRecordRow r :: acc, next)
          end) ([], 0) st
        handle ex => (Sqlite.finalize st handle _ => (); raise ex)
      val () = Sqlite.finalize st
    in
      List.rev rowsRev
    end

  fun escapeLike (s : string) : string =
    let
      val buf = CharBuf.new (String.size s + 8)
      val () = CharVector.app (fn c =>
        if c = #"%" orelse c = #"_" orelse c = #"\\" then
          (CharBuf.pushChar (buf, #"\\"); CharBuf.pushChar (buf, c))
        else CharBuf.pushChar (buf, c)) s
    in
      CharBuf.toString buf
    end

  fun searchByName (p : t, substr : string) : crs_record list =
    let
      val pat = "%" ^ escapeLike (Ascii.toLower substr) ^ "%"
      val sql =
        "SELECT auth_name, code, name, type, deprecated FROM (" ^ catalogSourceSql p ^ ") AS c " ^
        "WHERE deprecated = 0 AND lower(name) LIKE ? ESCAPE '\\' " ^
        "ORDER BY auth_name, code LIMIT " ^ Int.toString (#maxParts (#lim p))
    in
      List.map decodeRecordRow (Sqlite.query (#conn p, sql, [SqliteValue.Text pat]))
    end

  fun loadAllWithOptions {includeDeprecated, authorities} (p : t, reg : Crs.registry) : Crs.registry =
    let
      val conds = ref ([] : string list)
      val params = ref ([] : SqliteValue.value list)
      val () =
        if includeDeprecated then ()
        else conds := "deprecated = 0" :: !conds
      val () =
        case authorities of
          NONE => ()
        | SOME [] => conds := "1 = 0" :: !conds
        | SOME auths =>
            let
              val _ = L.checkParts (#lim p, List.length auths)
              val qs = String.concatWith ", " (List.map (fn _ => "upper(?)") auths)
            in
              conds := ("upper(auth_name) IN (" ^ qs ^ ")") :: !conds;
              List.app (fn a => params := SqliteValue.Text a :: !params) auths
            end
      val whereSql =
        case List.rev (!conds) of
          [] => ""
        | cs => " WHERE " ^ String.concatWith " AND " cs
      val sql =
        "SELECT auth_name, code FROM (" ^ catalogSourceSql p ^ ") AS c" ^
        whereSql ^ " ORDER BY auth_name, code"
      val st = Sqlite.prepare (#conn p, sql)
      val () = Sqlite.bindAll (st, List.rev (!params))
      val (pairsRev, _) =
        Sqlite.fold (fn (r, (acc, cnt)) =>
          let
            val next = cnt + 1
            val _ = L.checkParts (#lim p, next)
          in
            ((Sqlite.colText (r, 0), Sqlite.colInt (r, 1)) :: acc, next)
          end) ([], 0) st
        handle ex => (Sqlite.finalize st handle _ => (); raise ex)
      val () = Sqlite.finalize st
    in
      List.foldl (fn ((auth, code), accReg) =>
        case loadCrs (p, auth, code) of
          SOME crs => Crs.register (crs, accReg)
        | NONE => accReg) reg (List.rev pairsRev)
    end

  fun loadAllIntoRegistry (p : t, reg : Crs.registry) : Crs.registry =
    loadAllWithOptions {includeDeprecated = false, authorities = NONE} (p, reg)
end
