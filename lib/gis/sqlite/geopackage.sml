(* OGC GeoPackage 1.3/1.4 vector, spatial index, and tile pyramid container
   built over lib/sqlite and lib/gis (docs/plans/lib/gis.md, M12).

   Implements: GEO_PACKAGE *)
structure GeoPackage :> GEO_PACKAGE =
struct
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom

  datatype col_type =
      ColText
    | ColInteger
    | ColReal
    | ColBlob
    | ColBoolean

  type column_def = {
    name : string,
    colType : col_type,
    notNull : bool
  }

  datatype property_value =
      PropNull
    | PropText of string
    | PropInt of Int64.int
    | PropReal of real
    | PropBlob of Word8Vector.vector
    | PropBool of bool

  type srs_entry = {
    srsName : string,
    srsId : int,
    organization : string,
    organizationCoordsysId : int,
    definition : string,
    description : string option,
    definition12063 : string option
  }

  type content_entry = {
    tableName : string,
    dataType : string,
    identifier : string option,
    description : string,
    lastChange : string,
    bounds : GeoGeom.bbox option,
    srsId : int option
  }

  type geometry_column = {
    tableName : string,
    columnName : string,
    geometryTypeName : string,
    srsId : int,
    hasZ : bool,
    hasM : bool
  }

  type feature = {
    fid : Int64.int,
    geometry : GeoGeom.t option,
    properties : (string * property_value) list
  }

  type feature_table_spec = {
    tableName : string,
    fidColumn : string,
    geomColumn : string,
    geometryType : string,
    srsId : int,
    hasZ : bool,
    hasM : bool,
    columns : column_def list,
    spatialIndex : bool
  }

  type tile_matrix_set = {
    tableName : string,
    srsId : int,
    bounds : GeoGeom.bbox
  }

  type tile_matrix = {
    tableName : string,
    zoomLevel : int,
    matrixWidth : int,
    matrixHeight : int,
    tileWidth : int,
    tileHeight : int,
    pixelXSize : real,
    pixelYSize : real
  }

  type t = {
    conn : Sqlite.db,
    lim : GisLimits.limits,
    ownsConn : bool
  }

  val applicationId : int = 0x47504B47
  val legacyAppId10 : int = 0x47503130
  val userVersion14 : int = 10400

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failFmtDet (msg, det) = E.failDetail (E.FormatError, msg, det)

  fun checkIdent (what : string, s : string) : string =
    if s = "" then
      failFmt ("empty SQL identifier for " ^ what)
    else if CharVector.exists (fn c => c = #"\000") s then
      failFmt ("NUL byte in SQL identifier for " ^ what)
    else s

  fun quoteIdent (s : string) : string =
    let
      val buf = CharBuf.new (String.size s + 4)
      val () = CharBuf.pushChar (buf, #"\"")
      val () = CharVector.app (fn c =>
        if c = #"\"" then CharBuf.pushString (buf, "\"\"")
        else CharBuf.pushChar (buf, c)) s
      val () = CharBuf.pushChar (buf, #"\"")
    in
      CharBuf.toString buf
    end

  fun colTypeSql ColText = "TEXT"
    | colTypeSql ColInteger = "INTEGER"
    | colTypeSql ColReal = "DOUBLE"
    | colTypeSql ColBlob = "BLOB"
    | colTypeSql ColBoolean = "BOOLEAN"

  fun propToSqlite (lim : GisLimits.limits, pv : property_value) =
    case pv of
      PropNull => SqliteValue.Null
    | PropText s => SqliteValue.Text s
    | PropInt n => SqliteValue.Int n
    | PropReal r =>
        if Real.isFinite r then SqliteValue.Real r else SqliteValue.Null
    | PropBlob b =>
        (L.checkInputBytes (lim, IntInf.fromInt (Word8Vector.length b));
         SqliteValue.Blob b)
    | PropBool b => SqliteValue.Int (if b then 1 else 0)

  fun sqliteToProp (lim : GisLimits.limits, isBool : bool, v : SqliteValue.value) : property_value =
    case v of
      SqliteValue.Null => PropNull
    | SqliteValue.Int n =>
        if isBool then PropBool (n <> 0) else PropInt n
    | SqliteValue.Real r => PropReal r
    | SqliteValue.Text s => PropText s
    | SqliteValue.Blob b =>
        (L.checkInputBytes (lim, IntInf.fromInt (Word8Vector.length b));
         PropBlob b)

  fun normGeomType s =
    let val u = Ascii.toUpper (Ascii.trim s)
    in
      case u of
        "POINT" => "POINT"
      | "LINESTRING" => "LINESTRING"
      | "POLYGON" => "POLYGON"
      | "MULTIPOINT" => "MULTIPOINT"
      | "MULTILINESTRING" => "MULTILINESTRING"
      | "MULTIPOLYGON" => "MULTIPOLYGON"
      | "GEOMETRYCOLLECTION" => "GEOMETRYCOLLECTION"
      | "GEOMETRY" => "GEOMETRY"
      | _ => failFmtDet ("unsupported GeoPackage geometry type", s)
    end

  (* ---- OGC GeoPackage SQL Scalar Functions ---- *)

  fun isValidBbox (b : GeoGeom.bbox) : bool =
    Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
    andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)
    andalso #minX b <= #maxX b andalso #minY b <= #maxY b

  fun decodeGpkgBlobEnvelope (lim : GisLimits.limits, v : SqliteValue.value) : GeoGeom.bbox option =
    case v of
      SqliteValue.Null => NONE
    | SqliteValue.Blob b =>
        let
          val dec = Wkb.decodeGeoPackageWith {
            limits = lim,
            arcSegments = 16,
            arcTolerance = NONE
          } b
        in
          if #empty dec orelse G.isEmpty (#geom dec) then NONE
          else
            case #envelope dec of
              SOME env =>
                if isValidBbox env then SOME env
                else G.envelope (#geom dec)
            | NONE => G.envelope (#geom dec)
        end
    | _ => E.fail (E.InvalidWkb, "expected GeoPackage binary geometry BLOB")

  fun registerOgcFunctions (lim : GisLimits.limits) (conn : Sqlite.db) : unit =
    let
      val _ = L.validate lim
      fun bboxCoord (sel : GeoGeom.bbox -> real) (args : SqliteValue.value list) =
        case args of
          [v] =>
            (case decodeGpkgBlobEnvelope (lim, v) of
               NONE => SqliteValue.Null
             | SOME env =>
                 let val r = sel env
                 in if Real.isFinite r then SqliteValue.Real r else SqliteValue.Null
                 end)
        | _ => E.fail (E.FormatError, "ST_* bbox function expects 1 argument")

      fun stIsEmpty (args : SqliteValue.value list) =
        case args of
          [SqliteValue.Null] => SqliteValue.Null
        | [SqliteValue.Blob b] =>
            let
              val dec = Wkb.decodeGeoPackageWith {
                limits = lim,
                arcSegments = 16,
                arcTolerance = NONE
              } b
            in
              SqliteValue.Int (if #empty dec orelse G.isEmpty (#geom dec) then 1 else 0)
            end
        | [_] => E.fail (E.InvalidWkb, "ST_IsEmpty expected GeoPackage binary geometry BLOB")
        | _ => E.fail (E.FormatError, "ST_IsEmpty expects 1 argument")
    in
      Sqlite.createScalarFn (conn, {name = "ST_MinX", arity = SOME 1, deterministic = true}, bboxCoord #minX);
      Sqlite.createScalarFn (conn, {name = "ST_MaxX", arity = SOME 1, deterministic = true}, bboxCoord #maxX);
      Sqlite.createScalarFn (conn, {name = "ST_MinY", arity = SOME 1, deterministic = true}, bboxCoord #minY);
      Sqlite.createScalarFn (conn, {name = "ST_MaxY", arity = SOME 1, deterministic = true}, bboxCoord #maxY);
      Sqlite.createScalarFn (conn, {name = "ST_IsEmpty", arity = SOME 1, deterministic = true}, stIsEmpty)
    end

  (* ---- Core Schema Initialization ---- *)

  val coreSchemaSql : string =
    String.concatWith "\n" [
      "CREATE TABLE IF NOT EXISTS gpkg_spatial_ref_sys (",
      "  srs_name TEXT NOT NULL,",
      "  srs_id INTEGER NOT NULL PRIMARY KEY,",
      "  organization TEXT NOT NULL,",
      "  organization_coordsys_id INTEGER NOT NULL,",
      "  definition TEXT NOT NULL,",
      "  description TEXT,",
      "  definition_12_063 TEXT",
      ");",
      "CREATE TABLE IF NOT EXISTS gpkg_contents (",
      "  table_name TEXT NOT NULL PRIMARY KEY,",
      "  data_type TEXT NOT NULL,",
      "  identifier TEXT UNIQUE,",
      "  description TEXT DEFAULT '',",
      "  last_change DATETIME NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),",
      "  min_x DOUBLE,",
      "  min_y DOUBLE,",
      "  max_x DOUBLE,",
      "  max_y DOUBLE,",
      "  srs_id INTEGER,",
      "  CONSTRAINT fk_gc_srs FOREIGN KEY (srs_id) REFERENCES gpkg_spatial_ref_sys(srs_id)",
      ");",
      "CREATE TABLE IF NOT EXISTS gpkg_geometry_columns (",
      "  table_name TEXT NOT NULL,",
      "  column_name TEXT NOT NULL,",
      "  geometry_type_name TEXT NOT NULL,",
      "  srs_id INTEGER NOT NULL,",
      "  z TINYINT NOT NULL,",
      "  m TINYINT NOT NULL,",
      "  CONSTRAINT pk_geom_cols PRIMARY KEY (table_name, column_name),",
      "  CONSTRAINT fk_gc_tn FOREIGN KEY (table_name) REFERENCES gpkg_contents(table_name),",
      "  CONSTRAINT fk_gc_srs FOREIGN KEY (srs_id) REFERENCES gpkg_spatial_ref_sys(srs_id)",
      ");",
      "CREATE TABLE IF NOT EXISTS gpkg_extensions (",
      "  table_name TEXT,",
      "  column_name TEXT,",
      "  extension_name TEXT NOT NULL,",
      "  definition TEXT NOT NULL,",
      "  scope TEXT NOT NULL,",
      "  CONSTRAINT ge_tce UNIQUE (table_name, column_name, extension_name)",
      ");",
      "CREATE TABLE IF NOT EXISTS gpkg_tile_matrix_set (",
      "  table_name TEXT NOT NULL PRIMARY KEY,",
      "  srs_id INTEGER NOT NULL,",
      "  min_x DOUBLE NOT NULL,",
      "  min_y DOUBLE NOT NULL,",
      "  max_x DOUBLE NOT NULL,",
      "  max_y DOUBLE NOT NULL,",
      "  CONSTRAINT fk_gtms_table_name FOREIGN KEY (table_name) REFERENCES gpkg_contents(table_name),",
      "  CONSTRAINT fk_gtms_srs FOREIGN KEY (srs_id) REFERENCES gpkg_spatial_ref_sys(srs_id)",
      ");",
      "CREATE TABLE IF NOT EXISTS gpkg_tile_matrix (",
      "  table_name TEXT NOT NULL,",
      "  zoom_level INTEGER NOT NULL,",
      "  matrix_width INTEGER NOT NULL,",
      "  matrix_height INTEGER NOT NULL,",
      "  tile_width INTEGER NOT NULL,",
      "  tile_height INTEGER NOT NULL,",
      "  pixel_x_size DOUBLE NOT NULL,",
      "  pixel_y_size DOUBLE NOT NULL,",
      "  CONSTRAINT pk_ttm PRIMARY KEY (table_name, zoom_level),",
      "  CONSTRAINT fk_tmm_table_name FOREIGN KEY (table_name) REFERENCES gpkg_contents(table_name)",
      ");"
    ]

  fun upsertSrsRaw (conn : Sqlite.db, s : srs_entry) : unit =
    Sqlite.execParams (conn,
      "INSERT OR REPLACE INTO gpkg_spatial_ref_sys " ^
      "(srs_name, srs_id, organization, organization_coordsys_id, definition, description, definition_12_063) " ^
      "VALUES (?, ?, ?, ?, ?, ?, ?)",
      [SqliteValue.Text (#srsName s),
       SqliteValue.Int (Int64.fromInt (#srsId s)),
       SqliteValue.Text (#organization s),
       SqliteValue.Int (Int64.fromInt (#organizationCoordsysId s)),
       SqliteValue.Text (#definition s),
       case #description s of NONE => SqliteValue.Null | SOME d => SqliteValue.Text d,
       case #definition12063 s of NONE => SqliteValue.Null | SOME d => SqliteValue.Text d])

  fun seedDefaultSrs (conn : Sqlite.db) : unit =
    let
      val wgs = Crs.wgs84
      val merc = Crs.webMercator
    in
      upsertSrsRaw (conn, {
        srsName = "Undefined cartesian SRS",
        srsId = ~1,
        organization = "NONE",
        organizationCoordsysId = ~1,
        definition = "undefined",
        description = SOME "undefined cartesian coordinate reference system",
        definition12063 = SOME "undefined"
      });
      upsertSrsRaw (conn, {
        srsName = "Undefined geographic SRS",
        srsId = 0,
        organization = "NONE",
        organizationCoordsysId = 0,
        definition = "undefined",
        description = SOME "undefined geographic coordinate reference system",
        definition12063 = SOME "undefined"
      });
      upsertSrsRaw (conn, {
        srsName = Crs.name wgs,
        srsId = 4326,
        organization = "EPSG",
        organizationCoordsysId = 4326,
        definition = Crs.toWkt1 wgs,
        description = SOME "WGS 84 geodetic",
        definition12063 = SOME (Crs.toWkt2 wgs)
      });
      upsertSrsRaw (conn, {
        srsName = Crs.name merc,
        srsId = 3857,
        organization = "EPSG",
        organizationCoordsysId = 3857,
        definition = Crs.toWkt1 merc,
        description = SOME "WGS 84 / Pseudo-Mercator",
        definition12063 = SOME (Crs.toWkt2 merc)
      })
    end

  fun initGpkgDb (conn : Sqlite.db) : unit =
    (Sqlite.exec (conn, "PRAGMA application_id = " ^ Int.toString applicationId ^ ";");
     Sqlite.exec (conn, "PRAGMA user_version = " ^ Int.toString userVersion14 ^ ";");
     Sqlite.withTransaction conn SqliteSql.TxImmediate (fn _ =>
       (Sqlite.exec (conn, coreSchemaSql);
        seedDefaultSrs conn));
     Sqlite.exec (conn, "PRAGMA foreign_keys = ON;"))

  fun tableExists (conn : Sqlite.db, name : string) : bool =
    let val cat = Sqlite.schema conn
    in
      Option.isSome (SqliteSchema.findTable (cat, name))
      orelse Option.isSome (SqliteSchema.findView (cat, name))
    end

  fun validateOpenGpkg (conn : Sqlite.db) : unit =
    let
      val appId =
        case Sqlite.queryOne (conn, "PRAGMA application_id", []) of
          SOME r => Sqlite.colInt (r, 0)
        | NONE => 0
      val _ =
        if appId <> 0 andalso appId <> applicationId andalso appId <> legacyAppId10 then
          failFmtDet ("not a GeoPackage database (unexpected application_id)", Int.toString appId)
        else ()
      val _ =
        if not (tableExists (conn, "gpkg_spatial_ref_sys")) orelse
           not (tableExists (conn, "gpkg_contents")) then
          failFmt "missing required GeoPackage tables (gpkg_spatial_ref_sys / gpkg_contents)"
        else ()
    in
      ()
    end

  (* ---- Constructors & Lifecycle ---- *)

  fun createWithLimits (lim : GisLimits.limits) (path : string) : t =
    let
      val _ = L.validate lim
      val _ = OS.FileSys.remove path handle OS.SysErr _ => ()
      val conn = Sqlite.openDb path
    in
      (initGpkgDb conn;
       registerOgcFunctions lim conn;
       {conn = conn, lim = lim, ownsConn = true})
      handle ex => (Sqlite.close conn handle _ => (); raise ex)
    end

  fun create path = createWithLimits L.defaults path

  fun openWithLimits (lim : GisLimits.limits) {path : string, readOnly : bool} : t =
    let
      val _ = L.validate lim
      val opts : Sqlite.open_options = {
        vfs = NONE,
        readOnly = readOnly,
        create = false,
        uri = false,
        cachePages = NONE,
        busyTimeoutMs = NONE
      }
      val conn = Sqlite.openWith (path, opts)
    in
      (validateOpenGpkg conn;
       registerOgcFunctions lim conn;
       if not readOnly then Sqlite.exec (conn, "PRAGMA foreign_keys = ON;") else ();
       {conn = conn, lim = lim, ownsConn = true})
      handle ex => (Sqlite.close conn handle _ => (); raise ex)
    end

  fun openFile path = openWithLimits L.defaults {path = path, readOnly = false}
  fun openFileReadOnly path = openWithLimits L.defaults {path = path, readOnly = true}

  fun openMemory () : t =
    let
      val lim = L.defaults
      val conn = Sqlite.openMemory ()
    in
      (initGpkgDb conn;
       registerOgcFunctions lim conn;
       {conn = conn, lim = lim, ownsConn = true})
      handle ex => (Sqlite.close conn handle _ => (); raise ex)
    end

  fun fromDbWithLimits (lim : GisLimits.limits) (conn : Sqlite.db) : t =
    let
      val _ = L.validate lim
      val appId =
        case Sqlite.queryOne (conn, "PRAGMA application_id", []) of
          SOME r => Sqlite.colInt (r, 0)
        | NONE => 0
      val _ =
        if appId <> 0 andalso appId <> applicationId andalso appId <> legacyAppId10 then
          failFmtDet ("connection has non-GeoPackage application_id", Int.toString appId)
        else ()
    in
      registerOgcFunctions lim conn;
      {conn = conn, lim = lim, ownsConn = false}
    end

  fun fromDb conn = fromDbWithLimits L.defaults conn

  fun db (g : t) = #conn g
  fun limits (g : t) = #lim g

  fun close (g : t) =
    if #ownsConn g then Sqlite.close (#conn g) else ()

  fun withFile path f =
    let
      val g = openFile path
      val res = f g handle ex => (close g handle _ => (); raise ex)
      val () = close g
    in
      res
    end

  fun withMemory f =
    let
      val g = openMemory ()
      val res = f g handle ex => (close g handle _ => (); raise ex)
      val () = close g
    in
      res
    end

  (* ---- SRS & Metadata ---- *)

  fun getSrs (g : t, srsId : int) : srs_entry option =
    case Sqlite.queryOne (#conn g,
      "SELECT srs_name, srs_id, organization, organization_coordsys_id, definition, description, definition_12_063 " ^
      "FROM gpkg_spatial_ref_sys WHERE srs_id = ?",
      [SqliteValue.Int (Int64.fromInt srsId)]) of
      NONE => NONE
    | SOME r =>
        SOME {
          srsName = Sqlite.colText (r, 0),
          srsId = Sqlite.colInt (r, 1),
          organization = Sqlite.colText (r, 2),
          organizationCoordsysId = Sqlite.colInt (r, 3),
          definition = Sqlite.colText (r, 4),
          description = Sqlite.colOpt Sqlite.colText (r, 5),
          definition12063 = Sqlite.colOpt Sqlite.colText (r, 6)
        }

  fun upsertSrs (g : t, s : srs_entry) : unit =
    upsertSrsRaw (#conn g, s)

  fun ensureCrs (g : t, crs : Crs.t) : int =
    let
      val (authName, authCode) =
        case Crs.authority crs of
          SOME {authority, code} => (authority, code)
        | NONE => ("NONE", 990001)
      val srsId =
        if Ascii.eqIgnoreCase (authName, "EPSG") then authCode
        else
          case getSrs (g, authCode) of
            NONE => authCode
          | SOME ex =>
              if Ascii.eqIgnoreCase (#organization ex, authName) andalso #organizationCoordsysId ex = authCode then
                authCode
              else
                let
                  val rowOpt = Sqlite.queryOne (#conn g,
                    "SELECT COALESCE(MAX(srs_id), 990000) FROM gpkg_spatial_ref_sys WHERE srs_id >= 990000", [])
                  val nextId =
                    case rowOpt of
                      SOME r => Int.max (990001, Sqlite.colInt (r, 0) + 1)
                    | NONE => 990001
                in
                  nextId
                end
    in
      case getSrs (g, srsId) of
        SOME _ => srsId
      | NONE =>
          (upsertSrs (g, {
             srsName = Crs.name crs,
             srsId = srsId,
             organization = authName,
             organizationCoordsysId = authCode,
             definition = Crs.toWkt1 crs,
             description = Crs.scope crs,
             definition12063 = SOME (Crs.toWkt2 crs)
           });
           srsId)
    end

  fun decodeContentRow (r : Sqlite.row) : content_entry =
    let
      val minXOpt = Sqlite.colOpt Sqlite.colReal (r, 5)
      val minYOpt = Sqlite.colOpt Sqlite.colReal (r, 6)
      val maxXOpt = Sqlite.colOpt Sqlite.colReal (r, 7)
      val maxYOpt = Sqlite.colOpt Sqlite.colReal (r, 8)
      val bounds =
        case (minXOpt, minYOpt, maxXOpt, maxYOpt) of
          (SOME x0, SOME y0, SOME x1, SOME y1) =>
            if Real.isFinite x0 andalso Real.isFinite y0 andalso Real.isFinite x1 andalso Real.isFinite y1 then
              SOME {minX = x0, minY = y0, maxX = x1, maxY = y1}
            else NONE
        | _ => NONE
    in
      {tableName = Sqlite.colText (r, 0),
       dataType = Sqlite.colText (r, 1),
       identifier = Sqlite.colOpt Sqlite.colText (r, 2),
       description = Option.getOpt (Sqlite.colOpt Sqlite.colText (r, 3), ""),
       lastChange = Sqlite.colText (r, 4),
       bounds = bounds,
       srsId = Sqlite.colOpt Sqlite.colInt (r, 9)}
    end

  fun listContents (g : t) : content_entry list =
    List.map decodeContentRow (Sqlite.query (#conn g,
      "SELECT table_name, data_type, identifier, description, last_change, min_x, min_y, max_x, max_y, srs_id " ^
      "FROM gpkg_contents ORDER BY table_name", []))

  fun getContent (g : t, tableName : string) : content_entry option =
    Option.map decodeContentRow (Sqlite.queryOne (#conn g,
      "SELECT table_name, data_type, identifier, description, last_change, min_x, min_y, max_x, max_y, srs_id " ^
      "FROM gpkg_contents WHERE table_name = ?",
      [SqliteValue.Text tableName]))

  fun listGeometryColumns (g : t) : geometry_column list =
    List.map (fn r => {
      tableName = Sqlite.colText (r, 0),
      columnName = Sqlite.colText (r, 1),
      geometryTypeName = Sqlite.colText (r, 2),
      srsId = Sqlite.colInt (r, 3),
      hasZ = Sqlite.colInt (r, 4) <> 0,
      hasM = Sqlite.colInt (r, 5) <> 0
    }) (Sqlite.query (#conn g,
      "SELECT table_name, column_name, geometry_type_name, srs_id, z, m FROM gpkg_geometry_columns ORDER BY table_name",
      []))

  fun rtreeName (tbl, geomCol) = "rtree_" ^ tbl ^ "_" ^ geomCol

  fun hasSpatialIndex (g : t, tableName : string, geomCol : string) : bool =
    let
      val rName = rtreeName (tableName, geomCol)
    in
      tableExists (#conn g, rName)
    end

  (* ---- Feature Table Creation & Spatial Index ---- *)

  fun createSpatialIndexRaw (conn : Sqlite.db, tableName : string, fidCol : string, geomCol : string) : unit =
    let
      val _ = checkIdent ("tableName", tableName)
      val _ = checkIdent ("fidColumn", fidCol)
      val _ = checkIdent ("geomColumn", geomCol)
      val rName = rtreeName (tableName, geomCol)
      val qt = quoteIdent tableName
      val qf = quoteIdent fidCol
      val qg = quoteIdent geomCol
      val qr = quoteIdent rName
      val trigIns = quoteIdent (rName ^ "_insert")
      val trigUpd1 = quoteIdent (rName ^ "_update1")
      val trigUpd2 = quoteIdent (rName ^ "_update2")
      val trigUpd3 = quoteIdent (rName ^ "_update3")
      val trigUpd4 = quoteIdent (rName ^ "_update4")
      val trigDel = quoteIdent (rName ^ "_delete")
    in
      Sqlite.exec (conn, "CREATE VIRTUAL TABLE IF NOT EXISTS " ^ qr ^ " USING rtree(id, minx, maxx, miny, maxy);");
      Sqlite.execParams (conn,
        "INSERT OR IGNORE INTO gpkg_extensions (table_name, column_name, extension_name, definition, scope) " ^
        "VALUES (?, ?, 'gpkg_rtree_index', 'http://www.geopackage.org/spec140/#extension_rtree', 'write-only')",
        [SqliteValue.Text tableName, SqliteValue.Text geomCol]);
      Sqlite.exec (conn,
        "CREATE TRIGGER IF NOT EXISTS " ^ trigIns ^ " AFTER INSERT ON " ^ qt ^ "\n" ^
        "WHEN (NEW." ^ qg ^ " NOTNULL AND NOT ST_IsEmpty(NEW." ^ qg ^ "))\n" ^
        "BEGIN\n" ^
        "  DELETE FROM " ^ qr ^ " WHERE id = NEW." ^ qf ^ ";\n" ^
        "  INSERT INTO " ^ qr ^ " VALUES (NEW." ^ qf ^ ", ST_MinX(NEW." ^ qg ^ "), ST_MaxX(NEW." ^ qg ^ "), ST_MinY(NEW." ^ qg ^ "), ST_MaxY(NEW." ^ qg ^ "));\n" ^
        "END;");
      Sqlite.exec (conn,
        "CREATE TRIGGER IF NOT EXISTS " ^ trigUpd1 ^ " AFTER UPDATE OF " ^ qg ^ " ON " ^ qt ^ "\n" ^
        "WHEN OLD." ^ qf ^ " = NEW." ^ qf ^ " AND (NEW." ^ qg ^ " NOTNULL AND NOT ST_IsEmpty(NEW." ^ qg ^ "))\n" ^
        "BEGIN\n" ^
        "  DELETE FROM " ^ qr ^ " WHERE id = OLD." ^ qf ^ ";\n" ^
        "  INSERT INTO " ^ qr ^ " VALUES (NEW." ^ qf ^ ", ST_MinX(NEW." ^ qg ^ "), ST_MaxX(NEW." ^ qg ^ "), ST_MinY(NEW." ^ qg ^ "), ST_MaxY(NEW." ^ qg ^ "));\n" ^
        "END;");
      Sqlite.exec (conn,
        "CREATE TRIGGER IF NOT EXISTS " ^ trigUpd2 ^ " AFTER UPDATE OF " ^ qg ^ " ON " ^ qt ^ "\n" ^
        "WHEN OLD." ^ qf ^ " = NEW." ^ qf ^ " AND (NEW." ^ qg ^ " ISNULL OR ST_IsEmpty(NEW." ^ qg ^ "))\n" ^
        "BEGIN\n" ^
        "  DELETE FROM " ^ qr ^ " WHERE id = OLD." ^ qf ^ ";\n" ^
        "END;");
      Sqlite.exec (conn,
        "CREATE TRIGGER IF NOT EXISTS " ^ trigUpd3 ^ " AFTER UPDATE ON " ^ qt ^ "\n" ^
        "WHEN OLD." ^ qf ^ " != NEW." ^ qf ^ " AND (NEW." ^ qg ^ " NOTNULL AND NOT ST_IsEmpty(NEW." ^ qg ^ "))\n" ^
        "BEGIN\n" ^
        "  DELETE FROM " ^ qr ^ " WHERE id = OLD." ^ qf ^ ";\n" ^
        "  INSERT INTO " ^ qr ^ " VALUES (NEW." ^ qf ^ ", ST_MinX(NEW." ^ qg ^ "), ST_MaxX(NEW." ^ qg ^ "), ST_MinY(NEW." ^ qg ^ "), ST_MaxY(NEW." ^ qg ^ "));\n" ^
        "END;");
      Sqlite.exec (conn,
        "CREATE TRIGGER IF NOT EXISTS " ^ trigUpd4 ^ " AFTER UPDATE ON " ^ qt ^ "\n" ^
        "WHEN OLD." ^ qf ^ " != NEW." ^ qf ^ " AND (NEW." ^ qg ^ " ISNULL OR ST_IsEmpty(NEW." ^ qg ^ "))\n" ^
        "BEGIN\n" ^
        "  DELETE FROM " ^ qr ^ " WHERE id = OLD." ^ qf ^ ";\n" ^
        "END;");
      Sqlite.exec (conn,
        "CREATE TRIGGER IF NOT EXISTS " ^ trigDel ^ " AFTER DELETE ON " ^ qt ^ "\n" ^
        "WHEN OLD." ^ qg ^ " NOTNULL\n" ^
        "BEGIN\n" ^
        "  DELETE FROM " ^ qr ^ " WHERE id = OLD." ^ qf ^ ";\n" ^
        "END;");
      (* Backfill existing rows cleanly *)
      Sqlite.exec (conn,
        "DELETE FROM " ^ qr ^ ";\n" ^
        "INSERT INTO " ^ qr ^ " SELECT " ^ qf ^ ", ST_MinX(" ^ qg ^ "), ST_MaxX(" ^ qg ^ "), ST_MinY(" ^ qg ^ "), ST_MaxY(" ^ qg ^ ") " ^
        "FROM " ^ qt ^ " WHERE " ^ qg ^ " NOTNULL AND NOT ST_IsEmpty(" ^ qg ^ ");")
    end

  fun resolveFidCol (conn : Sqlite.db, tableName : string) : string =
    let
      val rows = Sqlite.query (conn, "PRAGMA table_info(" ^ quoteIdent tableName ^ ")", [])
      fun findPk [] = "rowid"
        | findPk (r :: rest) =
            if Sqlite.colInt (r, 5) > 0 then Sqlite.colText (r, 1)
            else findPk rest
    in
      findPk rows
    end

  fun createSpatialIndex (g : t, tableName : string, geomCol : string) : unit =
    let
      val _ = checkIdent ("tableName", tableName)
      val _ = checkIdent ("geomCol", geomCol)
      val _ =
        if not (tableExists (#conn g, tableName)) then
          failFmtDet ("feature table does not exist", tableName)
        else ()
      val infoRows = Sqlite.query (#conn g, "PRAGMA table_info(" ^ quoteIdent tableName ^ ")", [])
      val _ =
        if not (List.exists (fn r => Ascii.eqIgnoreCase (Sqlite.colText (r, 1), geomCol)) infoRows) then
          failFmtDet ("geometry column does not exist on feature table", tableName ^ "." ^ geomCol)
        else ()
      val fidCol = resolveFidCol (#conn g, tableName)
    in
      Sqlite.withTransaction (#conn g) SqliteSql.TxImmediate (fn conn =>
        createSpatialIndexRaw (conn, tableName, fidCol, geomCol))
    end

  fun createFeatureTable (g : t, spec : feature_table_spec) : unit =
    let
      val tbl = checkIdent ("tableName", #tableName spec)
      val fidCol = checkIdent ("fidColumn", #fidColumn spec)
      val geomCol = checkIdent ("geomColumn", #geomColumn spec)
      val gtype = normGeomType (#geometryType spec)
      val _ =
        case getSrs (g, #srsId spec) of
          SOME _ => ()
        | NONE =>
            if #srsId spec > 0 then
              ignore (ensureCrs (g, Crs.fromEpsg (#srsId spec)))
            else failFmtDet ("SRS not found in gpkg_spatial_ref_sys", Int.toString (#srsId spec))
      val extraColsSql =
        List.map (fn (c : column_def) =>
          let
            val cname = checkIdent ("column", #name c)
            val nn = if #notNull c then " NOT NULL" else ""
          in
            quoteIdent cname ^ " " ^ colTypeSql (#colType c) ^ nn
          end) (#columns spec)
      val allColDefs =
        (quoteIdent fidCol ^ " INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL")
        :: (quoteIdent geomCol ^ " " ^ gtype)
        :: extraColsSql
      val ddl =
        "CREATE TABLE " ^ quoteIdent tbl ^ " (\n  " ^
        String.concatWith ",\n  " allColDefs ^ "\n);"
    in
      Sqlite.withTransaction (#conn g) SqliteSql.TxImmediate (fn conn =>
        (Sqlite.exec (conn, ddl);
         Sqlite.execParams (conn,
           "INSERT INTO gpkg_contents (table_name, data_type, identifier, description, srs_id) " ^
           "VALUES (?, 'features', ?, '', ?)",
           [SqliteValue.Text tbl, SqliteValue.Text tbl, SqliteValue.Int (Int64.fromInt (#srsId spec))]);
         Sqlite.execParams (conn,
           "INSERT INTO gpkg_geometry_columns (table_name, column_name, geometry_type_name, srs_id, z, m) " ^
           "VALUES (?, ?, ?, ?, ?, ?)",
           [SqliteValue.Text tbl, SqliteValue.Text geomCol, SqliteValue.Text gtype,
            SqliteValue.Int (Int64.fromInt (#srsId spec)),
            SqliteValue.Int (if #hasZ spec then 1 else 0),
            SqliteValue.Int (if #hasM spec then 1 else 0)]);
         if #spatialIndex spec then
           createSpatialIndexRaw (conn, tbl, fidCol, geomCol)
         else ()))
    end

  (* ---- Feature Table Metadata Lookup & Encoding ---- *)

  type table_meta = {
    tableName : string,
    fidCol : string,
    geomCol : string,
    srsId : int,
    propCols : (string * bool) list
  }

  fun lookupTableMeta (g : t, tableName : string) : table_meta =
    let
      val _ = checkIdent ("tableName", tableName)
      val (geomCol, srsId) =
        case Sqlite.queryOne (#conn g,
          "SELECT column_name, srs_id FROM gpkg_geometry_columns WHERE table_name = ?",
          [SqliteValue.Text tableName]) of
          SOME r => (Sqlite.colText (r, 0), Sqlite.colInt (r, 1))
        | NONE => failFmtDet ("table not registered in gpkg_geometry_columns", tableName)
      val infoRows = Sqlite.query (#conn g, "PRAGMA table_info(" ^ quoteIdent tableName ^ ")", [])
      val _ =
        if List.null infoRows then failFmtDet ("feature table does not exist", tableName) else ()
      val fidCol =
        let
          fun findPk [] = "rowid"
            | findPk (r :: rest) =
                if Sqlite.colInt (r, 5) > 0 then Sqlite.colText (r, 1)
                else findPk rest
        in
          findPk infoRows
        end
      val propCols =
        List.mapPartial (fn r =>
          let
            val cname = Sqlite.colText (r, 1)
            val tname = Ascii.toUpper (Sqlite.colText (r, 2))
          in
            if cname = fidCol orelse cname = geomCol then NONE
            else SOME (cname, String.isSubstring "BOOL" tname)
          end) infoRows
    in
      {tableName = tableName, fidCol = fidCol, geomCol = geomCol, srsId = srsId, propCols = propCols}
    end

  fun encodeGeomForTable (lim : GisLimits.limits, meta : table_meta, geomOpt : GeoGeom.t option)
      : SqliteValue.value * GeoGeom.bbox option =
    case geomOpt of
      NONE => (SqliteValue.Null, NONE)
    | SOME geom =>
        let
          val g' =
            case #srid geom of
              NONE => G.withSrid (SOME (#srsId meta)) geom
            | SOME s =>
                if s = #srsId meta then geom
                else E.failDetail (E.InvalidCrs, "geometry SRID does not match feature table SRS",
                  Int.toString s ^ " <> " ^ Int.toString (#srsId meta))
          val blob = Wkb.encodeGeoPackage {order = Wkb.LittleEndian, includeEnvelope = true} g'
          val _ = L.checkInputBytes (lim, IntInf.fromInt (Word8Vector.length blob))
          val env = G.envelope g'
        in
          (SqliteValue.Blob blob, env)
        end

  fun expandContentBounds (conn : Sqlite.db, tableName : string, envOpt : GeoGeom.bbox option) : unit =
    case envOpt of
      NONE => ()
    | SOME env =>
        if not (isValidBbox env) then ()
        else
          Sqlite.execParams (conn,
            "UPDATE gpkg_contents SET " ^
            "min_x = CASE WHEN min_x IS NULL THEN ? ELSE MIN(min_x, ?) END, " ^
            "min_y = CASE WHEN min_y IS NULL THEN ? ELSE MIN(min_y, ?) END, " ^
            "max_x = CASE WHEN max_x IS NULL THEN ? ELSE MAX(max_x, ?) END, " ^
            "max_y = CASE WHEN max_y IS NULL THEN ? ELSE MAX(max_y, ?) END " ^
            "WHERE table_name = ?",
            [SqliteValue.Real (#minX env), SqliteValue.Real (#minX env),
             SqliteValue.Real (#minY env), SqliteValue.Real (#minY env),
             SqliteValue.Real (#maxX env), SqliteValue.Real (#maxX env),
             SqliteValue.Real (#maxY env), SqliteValue.Real (#maxY env),
             SqliteValue.Text tableName])

  fun insertOneWithMeta (lim : GisLimits.limits, conn : Sqlite.db, meta : table_meta,
                         feat : {geometry : GeoGeom.t option, properties : (string * property_value) list})
      : Int64.int * GeoGeom.bbox option =
    let
      val (gVal, envOpt) = encodeGeomForTable (lim, meta, #geometry feat)
      val colNames =
        #geomCol meta :: List.map #1 (#properties feat)
      val placeholders = List.tabulate (List.length colNames, fn _ => "?")
      val vals =
        gVal :: List.map (fn (_, pv) => propToSqlite (lim, pv)) (#properties feat)
      val sql =
        "INSERT INTO " ^ quoteIdent (#tableName meta) ^ " (" ^
        String.concatWith ", " (List.map (fn c => quoteIdent (checkIdent ("column", c))) colNames) ^
        ") VALUES (" ^ String.concatWith ", " placeholders ^ ") RETURNING " ^ quoteIdent (#fidCol meta)
      val fid =
        case Sqlite.queryOne (conn, sql, vals) of
          SOME r => Sqlite.colInt64 (r, 0)
        | NONE => Sqlite.lastInsertRowid conn
    in
      (fid, envOpt)
    end

  fun insertFeature (g : t, tableName : string, feat) : Int64.int =
    let
      val meta = lookupTableMeta (g, tableName)
    in
      Sqlite.withTransaction (#conn g) SqliteSql.TxImmediate (fn conn =>
        let
          val (fid, envOpt) = insertOneWithMeta (#lim g, conn, meta, feat)
        in
          expandContentBounds (conn, tableName, envOpt);
          fid
        end)
    end

  fun insertFeatures (g : t, tableName : string, feats) : Int64.int list =
    let
      val meta = lookupTableMeta (g, tableName)
    in
      Sqlite.withTransaction (#conn g) SqliteSql.TxImmediate (fn conn =>
        let
          val (fidsRev, aggEnv) =
            List.foldl (fn (feat, (accFids, accEnv)) =>
              let
                val (fid, envOpt) = insertOneWithMeta (#lim g, conn, meta, feat)
                val nextEnv =
                  case (accEnv, envOpt) of
                    (NONE, e) => e
                  | (e, NONE) => e
                  | (SOME a, SOME b) => SOME (G.bboxUnion (a, b))
              in
                (fid :: accFids, nextEnv)
              end) ([], NONE) feats
        in
          expandContentBounds (conn, tableName, aggEnv);
          List.rev fidsRev
        end)
    end

  fun updateFeature (g : t, tableName : string, fid : Int64.int,
                     feat : {geometry : GeoGeom.t option, properties : (string * property_value) list}) : unit =
    let
      val meta = lookupTableMeta (g, tableName)
      val (gVal, envOpt) = encodeGeomForTable (#lim g, meta, #geometry feat)
      val setCols = #geomCol meta :: List.map #1 (#properties feat)
      val setSql =
        String.concatWith ", "
          (List.map (fn c => quoteIdent (checkIdent ("column", c)) ^ " = ?") setCols)
      val vals =
        gVal :: (List.map (fn (_, pv) => propToSqlite (#lim g, pv)) (#properties feat)) @ [SqliteValue.Int fid]
      val sql =
        "UPDATE " ^ quoteIdent tableName ^ " SET " ^ setSql ^
        " WHERE " ^ quoteIdent (#fidCol meta) ^ " = ?"
    in
      Sqlite.withTransaction (#conn g) SqliteSql.TxImmediate (fn conn =>
        (Sqlite.execParams (conn, sql, vals);
         if Sqlite.changes conn = (0 : Int64.int) then
           failFmtDet ("feature fid not found for update", Int64.toString fid)
         else expandContentBounds (conn, tableName, envOpt)))
    end

  fun deleteFeature (g : t, tableName : string, fid : Int64.int) : unit =
    let
      val meta = lookupTableMeta (g, tableName)
      val sql =
        "DELETE FROM " ^ quoteIdent tableName ^
        " WHERE " ^ quoteIdent (#fidCol meta) ^ " = ?"
    in
      Sqlite.execParams (#conn g, sql, [SqliteValue.Int fid])
    end

  (* ---- Feature Decoding & Queries ---- *)

  fun decodeFeatureRow (lim : GisLimits.limits, meta : table_meta, r : Sqlite.row) : feature =
    let
      val fid = Sqlite.colInt64 (r, 0)
      val geomOpt =
        case Sqlite.colValue (r, 1) of
          SqliteValue.Null => NONE
        | SqliteValue.Blob b =>
            let
              val dec = Wkb.decodeGeoPackageWith {
                limits = lim,
                arcSegments = 16,
                arcTolerance = NONE
              } b
            in
              SOME (#geom dec)
            end
        | _ => E.fail (E.InvalidWkb, "non-BLOB value in GeoPackage geometry column")
      fun readProps (_, [], acc) = List.rev acc
        | readProps (i, (cname, isBool) :: rest, acc) =
            readProps (i + 1, rest, (cname, sqliteToProp (lim, isBool, Sqlite.colValue (r, i))) :: acc)
    in
      {fid = fid, geometry = geomOpt, properties = readProps (2, #propCols meta, [])}
    end

  fun selectColsSql (aliasOpt : string option, meta : table_meta) : string =
    let
      val pfx = case aliasOpt of NONE => "" | SOME a => a ^ "."
      val cols = #fidCol meta :: #geomCol meta :: List.map #1 (#propCols meta)
    in
      String.concatWith ", " (List.map (fn c => pfx ^ quoteIdent c) cols)
    end

  fun getFeature (g : t, tableName : string, fid : Int64.int) : feature option =
    let
      val meta = lookupTableMeta (g, tableName)
      val sql =
        "SELECT " ^ selectColsSql (NONE, meta) ^
        " FROM " ^ quoteIdent tableName ^
        " WHERE " ^ quoteIdent (#fidCol meta) ^ " = ?"
    in
      Option.map (fn r => decodeFeatureRow (#lim g, meta, r))
        (Sqlite.queryOne (#conn g, sql, [SqliteValue.Int fid]))
    end

  fun featureCount (g : t, tableName : string) : int =
    let
      val meta = lookupTableMeta (g, tableName)
      val sql = "SELECT COUNT(*) FROM " ^ quoteIdent (#tableName meta)
    in
      case Sqlite.queryOne (#conn g, sql, []) of
        SOME r => Sqlite.colInt (r, 0)
      | NONE => 0
    end

  fun foldFeatures (g : t, tableName : string, f : feature * 'a -> 'a, init : 'a) : 'a =
    let
      val meta = lookupTableMeta (g, tableName)
      val sql =
        "SELECT " ^ selectColsSql (NONE, meta) ^
        " FROM " ^ quoteIdent tableName ^
        " ORDER BY " ^ quoteIdent (#fidCol meta)
    in
      Sqlite.withStmt (#conn g, sql) (fn st =>
        Sqlite.fold (fn (r, acc) => f (decodeFeatureRow (#lim g, meta, r), acc)) init st)
    end

  fun queryAll (g : t, tableName : string) : feature list =
    let
      val (rows, _) =
        foldFeatures (g, tableName, fn (feat, (acc, cnt)) =>
          let val next = cnt + 1
          in
            L.checkParts (#lim g, next);
            (feat :: acc, next)
          end, ([], 0))
    in
      List.rev rows
    end

  fun queryBbox (g : t, tableName : string, bbox : GeoGeom.bbox) : feature list =
    let
      val _ =
        if not (Real.isFinite (#minX bbox) andalso Real.isFinite (#minY bbox)
                andalso Real.isFinite (#maxX bbox) andalso Real.isFinite (#maxY bbox))
        then E.fail (E.InvalidGeometry, "non-finite query bounding box")
        else if #minX bbox > #maxX bbox orelse #minY bbox > #maxY bbox then
          E.fail (E.InvalidGeometry, "inverted query bounding box")
        else ()
      val meta = lookupTableMeta (g, tableName)
      val rName = rtreeName (tableName, #geomCol meta)
      val useRtree = tableExists (#conn g, rName)
      val (sql, params) =
        if useRtree then
          ("SELECT " ^ selectColsSql (SOME "t", meta) ^
           " FROM " ^ quoteIdent tableName ^ " AS t" ^
           " INNER JOIN " ^ quoteIdent rName ^ " AS r ON t." ^ quoteIdent (#fidCol meta) ^ " = r.id" ^
           " WHERE r.maxx >= ? AND r.minx <= ? AND r.maxy >= ? AND r.miny <= ?" ^
           " ORDER BY t." ^ quoteIdent (#fidCol meta),
           [SqliteValue.Real (#minX bbox),
            SqliteValue.Real (#maxX bbox),
            SqliteValue.Real (#minY bbox),
            SqliteValue.Real (#maxY bbox)])
        else
          ("SELECT " ^ selectColsSql (NONE, meta) ^
           " FROM " ^ quoteIdent tableName ^
           " ORDER BY " ^ quoteIdent (#fidCol meta),
           [])
      val st = Sqlite.prepare (#conn g, sql)
      val () = Sqlite.bindAll (st, params)
      val (rows, _) =
        Sqlite.fold (fn (r, (acc, cnt)) =>
          let
            val feat = decodeFeatureRow (#lim g, meta, r)
          in
            case #geometry feat of
              NONE => (acc, cnt)
            | SOME geom =>
                case G.envelope geom of
                  NONE => (acc, cnt)
                | SOME env =>
                    if G.bboxIntersects (env, bbox) then
                      let val next = cnt + 1
                      in
                        L.checkParts (#lim g, next);
                        (feat :: acc, next)
                      end
                    else (acc, cnt)
          end) ([], 0) st
        handle ex => (Sqlite.finalize st handle _ => (); raise ex)
      val () = Sqlite.finalize st
    in
      List.rev rows
    end

  (* ---- Tile Pyramids ---- *)

  fun createTilePyramid (g : t, spec : {
        tableName : string,
        srsId : int,
        bounds : GeoGeom.bbox,
        tileWidth : int,
        tileHeight : int,
        matrices : {zoomLevel : int, matrixWidth : int, matrixHeight : int,
                    pixelXSize : real, pixelYSize : real} list
      }) : unit =
    let
      val tbl = checkIdent ("tileTableName", #tableName spec)
      val _ =
        if #tileWidth spec <= 0 orelse #tileHeight spec <= 0 then
          failFmt "tileWidth and tileHeight must be positive"
        else ()
      val b = #bounds spec
      val _ =
        if not (isValidBbox b) then
          failFmt "tile pyramid bounds must be finite and non-inverted"
        else ()
      val _ =
        List.app (fn m =>
          if #zoomLevel m < 0 orelse #matrixWidth m <= 0 orelse #matrixHeight m <= 0
             orelse not (Real.isFinite (#pixelXSize m)) orelse #pixelXSize m <= 0.0
             orelse not (Real.isFinite (#pixelYSize m)) orelse #pixelYSize m <= 0.0
          then failFmt "invalid GeoPackage tile matrix parameters"
          else ()) (#matrices spec)
      val _ =
        case getSrs (g, #srsId spec) of
          SOME _ => ()
        | NONE =>
            if #srsId spec > 0 then
              ignore (ensureCrs (g, Crs.fromEpsg (#srsId spec)))
            else failFmtDet ("SRS not found in gpkg_spatial_ref_sys", Int.toString (#srsId spec))
      val qt = quoteIdent tbl
      val ddl =
        "CREATE TABLE " ^ qt ^ " (\n" ^
        "  id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,\n" ^
        "  zoom_level INTEGER NOT NULL,\n" ^
        "  tile_column INTEGER NOT NULL,\n" ^
        "  tile_row INTEGER NOT NULL,\n" ^
        "  tile_data BLOB NOT NULL,\n" ^
        "  UNIQUE (zoom_level, tile_column, tile_row)\n" ^
        ");"
    in
      Sqlite.withTransaction (#conn g) SqliteSql.TxImmediate (fn conn =>
        (Sqlite.exec (conn, ddl);
         Sqlite.execParams (conn,
           "INSERT INTO gpkg_contents (table_name, data_type, identifier, description, min_x, min_y, max_x, max_y, srs_id) " ^
           "VALUES (?, 'tiles', ?, '', ?, ?, ?, ?, ?)",
           [SqliteValue.Text tbl, SqliteValue.Text tbl,
            SqliteValue.Real (#minX b), SqliteValue.Real (#minY b),
            SqliteValue.Real (#maxX b), SqliteValue.Real (#maxY b),
            SqliteValue.Int (Int64.fromInt (#srsId spec))]);
         Sqlite.execParams (conn,
           "INSERT INTO gpkg_tile_matrix_set (table_name, srs_id, min_x, min_y, max_x, max_y) " ^
           "VALUES (?, ?, ?, ?, ?, ?)",
           [SqliteValue.Text tbl, SqliteValue.Int (Int64.fromInt (#srsId spec)),
            SqliteValue.Real (#minX b), SqliteValue.Real (#minY b),
            SqliteValue.Real (#maxX b), SqliteValue.Real (#maxY b)]);
         List.app (fn m =>
           Sqlite.execParams (conn,
             "INSERT INTO gpkg_tile_matrix " ^
             "(table_name, zoom_level, matrix_width, matrix_height, tile_width, tile_height, pixel_x_size, pixel_y_size) " ^
             "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
             [SqliteValue.Text tbl,
              SqliteValue.Int (Int64.fromInt (#zoomLevel m)),
              SqliteValue.Int (Int64.fromInt (#matrixWidth m)),
              SqliteValue.Int (Int64.fromInt (#matrixHeight m)),
              SqliteValue.Int (Int64.fromInt (#tileWidth spec)),
              SqliteValue.Int (Int64.fromInt (#tileHeight spec)),
              SqliteValue.Real (#pixelXSize m),
              SqliteValue.Real (#pixelYSize m)])) (#matrices spec)))
    end

  fun getTileMatrixSet (g : t, tableName : string) : tile_matrix_set option =
    Option.map (fn r => {
      tableName = Sqlite.colText (r, 0),
      srsId = Sqlite.colInt (r, 1),
      bounds = {
        minX = Sqlite.colReal (r, 2),
        minY = Sqlite.colReal (r, 3),
        maxX = Sqlite.colReal (r, 4),
        maxY = Sqlite.colReal (r, 5)
      }
    }) (Sqlite.queryOne (#conn g,
      "SELECT table_name, srs_id, min_x, min_y, max_x, max_y FROM gpkg_tile_matrix_set WHERE table_name = ?",
      [SqliteValue.Text tableName]))

  fun listTileMatrices (g : t, tableName : string) : tile_matrix list =
    List.map (fn r => {
      tableName = Sqlite.colText (r, 0),
      zoomLevel = Sqlite.colInt (r, 1),
      matrixWidth = Sqlite.colInt (r, 2),
      matrixHeight = Sqlite.colInt (r, 3),
      tileWidth = Sqlite.colInt (r, 4),
      tileHeight = Sqlite.colInt (r, 5),
      pixelXSize = Sqlite.colReal (r, 6),
      pixelYSize = Sqlite.colReal (r, 7)
    }) (Sqlite.query (#conn g,
      "SELECT table_name, zoom_level, matrix_width, matrix_height, tile_width, tile_height, pixel_x_size, pixel_y_size " ^
      "FROM gpkg_tile_matrix WHERE table_name = ? ORDER BY zoom_level",
      [SqliteValue.Text tableName]))

  fun listZoomLevels (g : t, tableName : string) : int list =
    List.map (fn r => Sqlite.colInt (r, 0))
      (Sqlite.query (#conn g,
        "SELECT zoom_level FROM gpkg_tile_matrix WHERE table_name = ? ORDER BY zoom_level",
        [SqliteValue.Text tableName]))

  fun checkTileCoord {zoom, col, row} =
    if zoom < 0 orelse col < 0 orelse row < 0 then
      E.fail (E.InvalidGridCell, "GeoPackage tile coordinates must be non-negative")
    else ()

  fun putTile (g : t, tableName : string, {zoom, col, row, data}) : unit =
    let
      val tbl = checkIdent ("tileTableName", tableName)
      val _ = checkTileCoord {zoom = zoom, col = col, row = row}
      val _ = L.checkInputBytes (#lim g, IntInf.fromInt (Word8Vector.length data))
    in
      Sqlite.execParams (#conn g,
        "INSERT OR REPLACE INTO " ^ quoteIdent tbl ^
        " (zoom_level, tile_column, tile_row, tile_data) VALUES (?, ?, ?, ?)",
        [SqliteValue.Int (Int64.fromInt zoom),
         SqliteValue.Int (Int64.fromInt col),
         SqliteValue.Int (Int64.fromInt row),
         SqliteValue.Blob data])
    end

  fun getTile (g : t, tableName : string, {zoom, col, row}) : Word8Vector.vector option =
    let
      val tbl = checkIdent ("tileTableName", tableName)
      val _ = checkTileCoord {zoom = zoom, col = col, row = row}
    in
      case Sqlite.queryOne (#conn g,
        "SELECT tile_data FROM " ^ quoteIdent tbl ^
        " WHERE zoom_level = ? AND tile_column = ? AND tile_row = ?",
        [SqliteValue.Int (Int64.fromInt zoom),
         SqliteValue.Int (Int64.fromInt col),
         SqliteValue.Int (Int64.fromInt row)]) of
        NONE => NONE
      | SOME r =>
          let
            val blob = Sqlite.colBlob (r, 0)
            val _ = L.checkInputBytes (#lim g, IntInf.fromInt (Word8Vector.length blob))
          in
            SOME blob
          end
    end

  fun deleteTile (g : t, tableName : string, {zoom, col, row}) : unit =
    let
      val tbl = checkIdent ("tileTableName", tableName)
      val _ = checkTileCoord {zoom = zoom, col = col, row = row}
    in
      Sqlite.execParams (#conn g,
        "DELETE FROM " ^ quoteIdent tbl ^
        " WHERE zoom_level = ? AND tile_column = ? AND tile_row = ?",
        [SqliteValue.Int (Int64.fromInt zoom),
         SqliteValue.Int (Int64.fromInt col),
         SqliteValue.Int (Int64.fromInt row)])
    end
end
