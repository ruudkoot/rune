(* MBTiles 1.3 SQLite tile archive reader and writer built over lib/sqlite
   and lib/gis (docs/plans/lib/gis.md, M12).

   Implements: MB_TILES *)
structure MbTiles :> MB_TILES =
struct
  structure E = GisError
  structure L = GisLimits

  datatype tile_format =
      FormatPbf
    | FormatPng
    | FormatJpg
    | FormatWebp
    | FormatOther of string

  datatype layer_type =
      LayerOverlay
    | LayerBaselayer

  type center = {
    lon : real,
    lat : real,
    zoom : int
  }

  type metadata = {
    name : string option,
    format : tile_format option,
    bounds : GeoGeom.bbox option,
    center : center option,
    minzoom : int option,
    maxzoom : int option,
    attribution : string option,
    description : string option,
    layerType : layer_type option,
    version : string option,
    tileJson : Json.value option,
    extra : (string * string) list
  }

  type t = {
    conn : Sqlite.db,
    lim : GisLimits.limits,
    ownsConn : bool
  }

  val applicationId : int = 0x4D504258

  val emptyMetadata : metadata = {
    name = NONE,
    format = NONE,
    bounds = NONE,
    center = NONE,
    minzoom = NONE,
    maxzoom = NONE,
    attribution = NONE,
    description = NONE,
    layerType = NONE,
    version = NONE,
    tileJson = NONE,
    extra = []
  }

  fun failFmt msg = E.fail (E.FormatError, msg)
  fun failFmtDet (msg, det) = E.failDetail (E.FormatError, msg, det)

  fun formatToString FormatPbf = "pbf"
    | formatToString FormatPng = "png"
    | formatToString FormatJpg = "jpg"
    | formatToString FormatWebp = "webp"
    | formatToString (FormatOther s) = s

  fun formatFromString s =
    case Ascii.toLower (Ascii.trim s) of
      "pbf" => FormatPbf
    | "png" => FormatPng
    | "jpg" => FormatJpg
    | "jpeg" => FormatJpg
    | "webp" => FormatWebp
    | _ => FormatOther (Ascii.trim s)

  fun fmtReal r =
    if not (Real.isFinite r) then failFmt "non-finite real in MBTiles metadata"
    else
      let
        val s = Real.fmt (StringCvt.GEN (SOME 12)) r
      in
        String.map (fn #"~" => #"-" | c => c) s
      end

  fun parseRealStrict s =
    let
      val t = Ascii.trim s
    in
      case Real.fromString t of
        SOME r =>
          if Real.isFinite r then r
          else failFmtDet ("non-finite real in MBTiles metadata", t)
      | NONE => failFmtDet ("invalid real in MBTiles metadata", t)
    end

  fun parseIntStrict s =
    let
      val t = Ascii.trim s
    in
      case Int.fromString t of
        SOME i => i
      | NONE => failFmtDet ("invalid integer in MBTiles metadata", t)
    end

  val schemaSql : string =
    String.concatWith "\n" [
      "CREATE TABLE IF NOT EXISTS metadata (",
      "  name TEXT NOT NULL PRIMARY KEY,",
      "  value TEXT",
      ");",
      "CREATE TABLE IF NOT EXISTS tiles (",
      "  zoom_level INTEGER NOT NULL,",
      "  tile_column INTEGER NOT NULL,",
      "  tile_row INTEGER NOT NULL,",
      "  tile_data BLOB NOT NULL",
      ");",
      "CREATE UNIQUE INDEX IF NOT EXISTS tile_index ON tiles (zoom_level, tile_column, tile_row);"
    ]

  fun tableExists (conn : Sqlite.db, name : string) : bool =
    let val cat = Sqlite.schema conn
    in
      Option.isSome (SqliteSchema.findTable (cat, name))
      orelse Option.isSome (SqliteSchema.findView (cat, name))
    end

  fun initMbTilesDb (conn : Sqlite.db) : unit =
    (Sqlite.exec (conn, "PRAGMA application_id = " ^ Int.toString applicationId ^ ";");
     Sqlite.withTransaction conn SqliteSql.TxImmediate (fn c =>
       Sqlite.exec (c, schemaSql)))

  fun validateOpenMbTiles (conn : Sqlite.db) : unit =
    let
      val appId =
        case Sqlite.queryOne (conn, "PRAGMA application_id", []) of
          SOME r => Sqlite.colInt (r, 0)
        | NONE => 0
      val _ =
        if appId <> 0 andalso appId <> applicationId then
          failFmtDet ("not an MBTiles database (unexpected application_id)", Int.toString appId)
        else ()
      val _ =
        if not (tableExists (conn, "metadata")) orelse not (tableExists (conn, "tiles")) then
          failFmt "missing required MBTiles tables (metadata / tiles)"
        else ()
    in
      ()
    end

  fun createWithLimits (lim : GisLimits.limits) (path : string) : t =
    let
      val _ = L.validate lim
      val _ = OS.FileSys.remove path handle OS.SysErr _ => ()
      val conn = Sqlite.openDb path
    in
      (initMbTilesDb conn;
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
      (validateOpenMbTiles conn;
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
      (initMbTilesDb conn;
       {conn = conn, lim = lim, ownsConn = true})
      handle ex => (Sqlite.close conn handle _ => (); raise ex)
    end

  fun fromDbWithLimits (lim : GisLimits.limits) (conn : Sqlite.db) : t =
    (L.validate lim;
     {conn = conn, lim = lim, ownsConn = false})

  fun fromDb conn = fromDbWithLimits L.defaults conn

  fun db (m : t) = #conn m
  fun limits (m : t) = #lim m
  fun close (m : t) = if #ownsConn m then Sqlite.close (#conn m) else ()

  fun withFile path f =
    let
      val m = openFile path
      val res = f m handle ex => (close m handle _ => (); raise ex)
      val () = close m
    in
      res
    end

  fun withMemory f =
    let
      val m = openMemory ()
      val res = f m handle ex => (close m handle _ => (); raise ex)
      val () = close m
    in
      res
    end

  (* ---- Metadata ---- *)

  fun setMetadataValueRaw (conn : Sqlite.db, k : string, v : string) : unit =
    Sqlite.execParams (conn,
      "INSERT OR REPLACE INTO metadata (name, value) VALUES (?, ?)",
      [SqliteValue.Text k, SqliteValue.Text v])

  fun setMetadataValue (m : t, k : string, v : string) : unit =
    setMetadataValueRaw (#conn m, k, v)

  fun getMetadataValue (m : t, k : string) : string option =
    case Sqlite.queryOne (#conn m, "SELECT value FROM metadata WHERE name = ?", [SqliteValue.Text k]) of
      NONE => NONE
    | SOME r => Sqlite.colOpt Sqlite.colText (r, 0)

  fun allMetadata (m : t) : (string * string) list =
    List.mapPartial (fn r =>
      let val k = Sqlite.colText (r, 0)
      in
        case Sqlite.colOpt Sqlite.colText (r, 1) of
          SOME v => SOME (k, v)
        | NONE => NONE
      end) (Sqlite.query (#conn m, "SELECT name, value FROM metadata ORDER BY name", []))

  fun setMetadata (m : t, meta : metadata) : unit =
    Sqlite.withTransaction (#conn m) SqliteSql.TxImmediate (fn conn =>
      (Option.app (fn v => setMetadataValueRaw (conn, "name", v)) (#name meta);
       Option.app (fn f => setMetadataValueRaw (conn, "format", formatToString f)) (#format meta);
       Option.app (fn {minX, minY, maxX, maxY} =>
         setMetadataValueRaw (conn, "bounds",
           String.concatWith "," [fmtReal minX, fmtReal minY, fmtReal maxX, fmtReal maxY])) (#bounds meta);
       Option.app (fn {lon, lat, zoom} =>
         setMetadataValueRaw (conn, "center",
           String.concatWith "," [fmtReal lon, fmtReal lat, Int.toString zoom])) (#center meta);
       Option.app (fn z => setMetadataValueRaw (conn, "minzoom", Int.toString z)) (#minzoom meta);
       Option.app (fn z => setMetadataValueRaw (conn, "maxzoom", Int.toString z)) (#maxzoom meta);
       Option.app (fn v => setMetadataValueRaw (conn, "attribution", v)) (#attribution meta);
       Option.app (fn v => setMetadataValueRaw (conn, "description", v)) (#description meta);
       Option.app (fn lt =>
         setMetadataValueRaw (conn, "type",
           case lt of LayerOverlay => "overlay" | LayerBaselayer => "baselayer")) (#layerType meta);
       Option.app (fn v => setMetadataValueRaw (conn, "version", v)) (#version meta);
       Option.app (fn j => setMetadataValueRaw (conn, "json", Json.encode j)) (#tileJson meta);
       List.app (fn (k, v) => setMetadataValueRaw (conn, k, v)) (#extra meta)))

  fun parseBounds s =
    case String.fields (fn c => c = #",") s of
      [a, b, c, d] =>
        {minX = parseRealStrict a, minY = parseRealStrict b,
         maxX = parseRealStrict c, maxY = parseRealStrict d}
    | _ => failFmtDet ("invalid MBTiles bounds metadata", s)

  fun parseCenter s =
    case String.fields (fn c => c = #",") s of
      [a, b, c] =>
        {lon = parseRealStrict a, lat = parseRealStrict b, zoom = parseIntStrict c}
    | _ => failFmtDet ("invalid MBTiles center metadata", s)

  fun parseLayerType s =
    case Ascii.toLower (Ascii.trim s) of
      "overlay" => LayerOverlay
    | "baselayer" => LayerBaselayer
    | _ => failFmtDet ("invalid MBTiles layer type", s)

  fun parseTileJson s =
    Json.decode s
    handle JsonPos.JsonError err => failFmtDet ("invalid MBTiles TileJSON", #message err)

  fun getMetadata (m : t) : metadata =
    let
      val pairs = allMetadata m
      fun isKnown k =
        List.exists (fn x => x = k)
          ["name", "format", "bounds", "center", "minzoom", "maxzoom",
           "attribution", "description", "type", "version", "json"]
      fun find k =
        case List.find (fn (key, _) => key = k) pairs of
          SOME (_, v) => SOME v
        | NONE => NONE
    in
      {name = find "name",
       format = Option.map formatFromString (find "format"),
       bounds = Option.map parseBounds (find "bounds"),
       center = Option.map parseCenter (find "center"),
       minzoom = Option.map parseIntStrict (find "minzoom"),
       maxzoom = Option.map parseIntStrict (find "maxzoom"),
       attribution = find "attribution",
       description = find "description",
       layerType = Option.map parseLayerType (find "type"),
       version = find "version",
       tileJson = Option.map parseTileJson (find "json"),
       extra = List.filter (fn (k, _) => not (isKnown k)) pairs}
    end

  (* ---- Tiles ---- *)

  fun validateTmsTile (tile : TileGrid.tile) : TileGrid.tile =
    (ignore (TileGrid.tmsToXyz tile); tile)

  fun putTile (m : t, tile : TileGrid.tile, data : Word8Vector.vector) : unit =
    let
      val _ = validateTmsTile tile
      val _ = L.checkInputBytes (#lim m, IntInf.fromInt (Word8Vector.length data))
    in
      Sqlite.withTransaction (#conn m) SqliteSql.TxImmediate (fn conn =>
        (Sqlite.execParams (conn,
           "DELETE FROM tiles WHERE zoom_level = ? AND tile_column = ? AND tile_row = ?",
           [SqliteValue.Int (Int64.fromInt (#z tile)),
            SqliteValue.Int (Int64.fromInt (#x tile)),
            SqliteValue.Int (Int64.fromInt (#y tile))]);
         Sqlite.execParams (conn,
           "INSERT INTO tiles (zoom_level, tile_column, tile_row, tile_data) VALUES (?, ?, ?, ?)",
           [SqliteValue.Int (Int64.fromInt (#z tile)),
            SqliteValue.Int (Int64.fromInt (#x tile)),
            SqliteValue.Int (Int64.fromInt (#y tile)),
            SqliteValue.Blob data])))
    end

  fun getTile (m : t, tile : TileGrid.tile) : Word8Vector.vector option =
    let
      val _ = validateTmsTile tile
    in
      case Sqlite.queryOne (#conn m,
        "SELECT tile_data FROM tiles WHERE zoom_level = ? AND tile_column = ? AND tile_row = ?",
        [SqliteValue.Int (Int64.fromInt (#z tile)),
         SqliteValue.Int (Int64.fromInt (#x tile)),
         SqliteValue.Int (Int64.fromInt (#y tile))]) of
        NONE => NONE
      | SOME r =>
          let
            val blob = Sqlite.colBlob (r, 0)
            val _ = L.checkInputBytes (#lim m, IntInf.fromInt (Word8Vector.length blob))
          in
            SOME blob
          end
    end

  fun putTileXyz (m : t, tile : TileGrid.tile, data : Word8Vector.vector) : unit =
    putTile (m, TileGrid.xyzToTms tile, data)

  fun getTileXyz (m : t, tile : TileGrid.tile) : Word8Vector.vector option =
    getTile (m, TileGrid.xyzToTms tile)

  fun deleteTile (m : t, tile : TileGrid.tile) : unit =
    let
      val _ = validateTmsTile tile
    in
      Sqlite.execParams (#conn m,
        "DELETE FROM tiles WHERE zoom_level = ? AND tile_column = ? AND tile_row = ?",
        [SqliteValue.Int (Int64.fromInt (#z tile)),
         SqliteValue.Int (Int64.fromInt (#x tile)),
         SqliteValue.Int (Int64.fromInt (#y tile))])
    end

  fun deleteTileXyz (m : t, tile : TileGrid.tile) : unit =
    deleteTile (m, TileGrid.xyzToTms tile)

  fun tileCount (m : t) : int =
    case Sqlite.queryOne (#conn m, "SELECT COUNT(*) FROM tiles", []) of
      SOME r => Sqlite.colInt (r, 0)
    | NONE => 0

  fun zoomLevels (m : t) : int list =
    List.map (fn r => Sqlite.colInt (r, 0))
      (Sqlite.query (#conn m, "SELECT DISTINCT zoom_level FROM tiles ORDER BY zoom_level", []))

  fun foldTiles (m : t, f : {tile : TileGrid.tile, data : Word8Vector.vector} * 'a -> 'a, init : 'a) : 'a =
    Sqlite.withStmt (#conn m,
      "SELECT zoom_level, tile_column, tile_row, tile_data FROM tiles ORDER BY zoom_level, tile_column, tile_row")
      (fn st =>
        Sqlite.fold (fn (r, acc) =>
          let
            val tile = validateTmsTile {
              z = Sqlite.colInt (r, 0),
              x = Sqlite.colInt (r, 1),
              y = Sqlite.colInt (r, 2)
            }
            val data = Sqlite.colBlob (r, 3)
            val _ = L.checkInputBytes (#lim m, IntInf.fromInt (Word8Vector.length data))
          in
            f ({tile = tile, data = data}, acc)
          end) init st)

  fun foldTilesXyz (m : t, f : {tile : TileGrid.tile, data : Word8Vector.vector} * 'a -> 'a, init : 'a) : 'a =
    foldTiles (m, fn ({tile, data}, acc) => f ({tile = TileGrid.tmsToXyz tile, data = data}, acc), init)
end
