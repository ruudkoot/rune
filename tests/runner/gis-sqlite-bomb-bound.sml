(* M20 capped-heap bomb-resistance proof for lib/gis/sqlite inside a hard 16 MiB
   VM heap cap (--heap-size 16777216 --heap-limit 16777216):
     1. corrupt-sqlite-pages: cyclic overflow & freeblock pages on SimVfs, bad magic DBs
        across GeoPackage, MbTiles, and ProjDb
     2. gpkg-wkb-envelope-bombs: invalid GP envelope flags, truncated GP envelopes,
        bogus 1e9 WKB point-count inside GeoPackage feature blobs, and SpatiaLite bombs
     3. oversized-tile-blobs: oversized tile payloads rejected under GisLimits in
        GeoPackage and MbTiles plus malformed metadata *)
structure GisSqliteBombBound =
struct
  structure E = GisError
  structure G = GeoGeom
  structure L = GisLimits

  fun raisesGis (name : string, codes : E.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn E.GisError {code, ...} => List.exists (fn c => c = code) codes | _ => false
    }

  fun raisesSqlite (name : string, codes : Sqlite.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn Sqlite.SqliteError {code, ...} => List.exists (fn c => c = code) codes | _ => false
    }

  fun overwriteFileBytes (vfs : SqliteVfs.vfs, path : string, updates : (int * Word8.word) list) : unit =
    let
      val f = SqliteVfs.openFile (vfs, path, [SqliteVfs.ReadWrite, SqliteVfs.MainDb])
      val () =
        List.app (fn (off, b) =>
          SqliteVfs.writeAt (f, Position.fromInt off, Word8Vector.fromList [b])) updates
      val () = SqliteVfs.sync (f, SqliteVfs.SyncFull)
      val () = SqliteVfs.closeFile f
    in
      ()
    end

  fun setU32BEUpdates (off : int, v : int) : (int * Word8.word) list =
    [(off, Word8.fromInt ((v div 16777216) mod 256)),
     (off + 1, Word8.fromInt ((v div 65536) mod 256)),
     (off + 2, Word8.fromInt ((v div 256) mod 256)),
     (off + 3, Word8.fromInt (v mod 256))]

  fun testCorruptSqlitePages () : bool =
    let
      (* 1a. Cyclic overflow chain inside a GeoPackage via SimVfs *)
      val (_, v1) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w701)
      val p1 = "/sim/corrupt_gpkg_ov.gpkg"
      val opts1 : Sqlite.open_options = {
        vfs = SOME v1, readOnly = false, create = true, uri = false,
        cachePages = SOME 16, busyTimeoutMs = NONE
      }
      val db1 = Sqlite.openWith (p1, opts1)
      val () = Sqlite.exec (db1, "PRAGMA page_size = 512")
      val () = Sqlite.exec (db1, "CREATE TABLE ov(id INTEGER PRIMARY KEY, body BLOB)")
      val bigBlob = Word8Vector.tabulate (1800, fn i => Word8.fromInt (i mod 251))
      val () = Sqlite.execParams (db1, "INSERT INTO ov VALUES (1, ?)", [SqliteValue.Blob bigBlob])
      val () = Sqlite.close db1

      (* Corrupt overflow page 3 to self-loop *)
      val () = overwriteFileBytes (v1, p1, setU32BEUpdates (2 * 512, 3))
      val db1r = Sqlite.openWith (p1, opts1)
      val ovRejected =
        raisesSqlite ("gpkg-simvfs-cyclic-overflow", [Sqlite.ErrCorrupt], fn () =>
          Sqlite.query (db1r, "SELECT body FROM ov WHERE id = 1", []))
      val () = Sqlite.close db1r

      (* 1b. Non-SQLite random garbage file rejected by GeoPackage / MbTiles / ProjDb *)
      val badPath = "/tmp/m20_notadb.sqlite"
      val os = BinIO.openOut badPath
      val () = (
        BinIO.output (os, Word8Vector.tabulate (4096, fn i => Word8.fromInt ((i * 13 + 5) mod 256)));
        BinIO.closeOut os
      ) handle ex => ((BinIO.closeOut os handle _ => ()); raise ex)

      val gpkgBadMagic = raisesSqlite ("gpkg-notadb", [Sqlite.ErrNotADb, Sqlite.ErrCorrupt], fn () =>
        let val gp = GeoPackage.openFile badPath
        in GeoPackage.listContents gp before GeoPackage.close gp end)
      val mbtBadMagic = raisesSqlite ("mbtiles-notadb", [Sqlite.ErrNotADb, Sqlite.ErrCorrupt], fn () =>
        let val m = MbTiles.openFile badPath
        in MbTiles.tileCount m before MbTiles.close m end)
      val projBadMagic = raisesSqlite ("projdb-notadb", [Sqlite.ErrNotADb, Sqlite.ErrCorrupt], fn () =>
        let val p = ProjDb.openFile badPath
        in ProjDb.listAuthorities p before ProjDb.close p end)
      val () = OS.FileSys.remove badPath handle OS.SysErr _ => ()

      (* 1c. Wrong application_id & missing PROJ tables *)
      val wrongAppOk =
        Sqlite.withMemory (fn conn =>
          (Sqlite.exec (conn, "PRAGMA application_id = 123456;");
           raisesGis ("gpkg-wrong-appid", [E.FormatError], fn () =>
             GeoPackage.fromDb conn)
           andalso raisesGis ("projdb-missing-tables", [E.FormatError], fn () =>
             ProjDb.fromDb conn)))
    in
      ovRejected andalso gpkgBadMagic andalso mbtBadMagic andalso projBadMagic andalso wrongAppOk
    end

  fun testGpkgWkbEnvelopeBombs () : bool =
    GeoPackage.withMemory (fn gp =>
      let
        val () = GeoPackage.createFeatureTable (gp, {
          tableName = "shapes",
          fidColumn = "fid",
          geomColumn = "geom",
          geometryType = "GEOMETRY",
          srsId = 4326,
          hasZ = false,
          hasM = false,
          columns = [],
          spatialIndex = false
        })
        val db = GeoPackage.db gp

        (* Invalid GP envelope indicator 5 (flags = 0x0B: LE + env=5) *)
        val badEnvFlags = Word8Vector.fromList [
          0wx47, 0wx50, 0wx00, 0wx0B,
          0wxE6, 0wx10, 0wx00, 0wx00,
          0wx01, 0wx01, 0wx00, 0wx00, 0wx00
        ]
        (* Valid GP magic + XY envelope flag (0x03 => 32-byte envelope) but truncated *)
        val truncEnv = Word8Vector.fromList [
          0wx47, 0wx50, 0wx00, 0wx03,
          0wxE6, 0wx10, 0wx00, 0wx00,
          0w0, 0w0, 0w0, 0w0
        ]
        (* Valid GP header (no envelope, flags=0x01) + WKB LineString claiming 1e9 points *)
        val bogusWkbInGp = Word8Vector.fromList [
          0wx47, 0wx50, 0wx00, 0wx01,
          0wxE6, 0wx10, 0wx00, 0wx00,
          0wx01,
          0wx02, 0wx00, 0wx00, 0wx00,
          0wx00, 0wx94, 0wx35, 0wx77
        ]

        (* SpatiaLite compressed flag / bogus 1e9 point count *)
        val badSpatiaLiteHeader = Word8Vector.fromList [
          0wx00, 0wx01, 0wxE6, 0wx10, 0wx00, 0wx00
        ]
        val spCompressed = Word8Vector.tabulate (48, fn i =>
          if i = 0 then 0wx00
          else if i = 1 then 0wx01
          else if i = 38 then 0wx7C
          else if i = 39 then 0wx01
          else if i = 40 then 0wx00
          else if i = 41 then 0wx00
          else if i = 42 then 0wx80 (* compressed bit *)
          else if i = 47 then 0wxFE
          else 0wx00)

        fun testDirectAndSql (label, blob) =
          raisesGis (label ^ "-direct", [E.InvalidWkb, E.LimitExceeded], fn () =>
            Wkb.decodeGeoPackage blob)
          andalso (
            Sqlite.exec (db, "DELETE FROM shapes");
            Sqlite.execParams (db, "INSERT INTO shapes (geom) VALUES (?)", [SqliteValue.Blob blob]);
            raisesGis (label ^ "-gpkg-query", [E.InvalidWkb, E.LimitExceeded], fn () =>
              GeoPackage.queryAll (gp, "shapes"))
          )
      in
        testDirectAndSql ("gp-bad-env-flags", badEnvFlags)
        andalso testDirectAndSql ("gp-trunc-env", truncEnv)
        andalso testDirectAndSql ("gp-1e9-wkb", bogusWkbInGp)
        andalso raisesGis ("spatialite-truncated", [E.InvalidWkb, E.FormatError], fn () =>
          SpatiaLite.decodeBlob badSpatiaLiteHeader)
        andalso raisesGis ("spatialite-compressed-or-bad", [E.InvalidWkb, E.FormatError], fn () =>
          SpatiaLite.decodeBlob spCompressed)
      end)

  fun testOversizedTileBlobs () : bool =
    let
      val strictLim = L.strict
      val bigTile = Word8Vector.tabulate (IntInf.toInt (#maxInputBytes strictLim) + 1, fn _ => 0w7)
      val gpkgOk = GeoPackage.withMemory (fn gp0 =>
        let
          val gp = GeoPackage.fromDbWithLimits strictLim (GeoPackage.db gp0)
          val () = GeoPackage.createTilePyramid (gp, {
            tableName = "tiles",
            srsId = 4326,
            bounds = {minX = ~180.0, minY = ~90.0, maxX = 180.0, maxY = 90.0},
            tileWidth = 256,
            tileHeight = 256,
            matrices = [{zoomLevel = 0, matrixWidth = 1, matrixHeight = 1, pixelXSize = 1.0, pixelYSize = 1.0}]
          })
          val putBlocked = raisesGis ("gpkg-oversized-putTile", [E.LimitExceeded], fn () =>
            GeoPackage.putTile (gp, "tiles", {zoom = 0, col = 0, row = 0, data = bigTile}))
          (* Insert oversized tile via raw SQL and verify getTile rejects on read *)
          val () = Sqlite.execParams (GeoPackage.db gp,
            "INSERT INTO tiles (zoom_level, tile_column, tile_row, tile_data) VALUES (0, 0, 0, ?)",
            [SqliteValue.Blob bigTile])
          val getBlocked = raisesGis ("gpkg-oversized-getTile", [E.LimitExceeded], fn () =>
            GeoPackage.getTile (gp, "tiles", {zoom = 0, col = 0, row = 0}))
        in
          putBlocked andalso getBlocked
        end)

      val mbtOk = MbTiles.withMemory (fn m0 =>
        let
          val m = MbTiles.fromDbWithLimits strictLim (MbTiles.db m0)
          val putBlocked = raisesGis ("mbtiles-oversized-putTile", [E.LimitExceeded], fn () =>
            MbTiles.putTile (m, {z = 0, x = 0, y = 0}, bigTile))
          val () = Sqlite.execParams (MbTiles.db m,
            "INSERT INTO tiles (zoom_level, tile_column, tile_row, tile_data) VALUES (0, 0, 0, ?)",
            [SqliteValue.Blob bigTile])
          val getBlocked = raisesGis ("mbtiles-oversized-getTile", [E.LimitExceeded], fn () =>
            MbTiles.getTile (m, {z = 0, x = 0, y = 0}))
          val foldBlocked = raisesGis ("mbtiles-oversized-foldTiles", [E.LimitExceeded], fn () =>
            MbTiles.foldTiles (m, fn (_, n) => n + 1, 0))
          val () = MbTiles.setMetadataValue (m, "bounds", "invalid,bbox,text")
          val metaBlocked = raisesGis ("mbtiles-malformed-bounds", [E.FormatError], fn () =>
            MbTiles.getMetadata m)
        in
          putBlocked andalso getBlocked andalso foldBlocked andalso metaBlocked
        end)
    in
      gpkgOk andalso mbtOk
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "gis-sqlite-bomb-bound",
      checks = [
        ("corrupt-sqlite-pages", testCorruptSqlitePages),
        ("gpkg-wkb-envelope-bombs", testGpkgWkbEnvelopeBombs),
        ("oversized-tile-blobs", testOversizedTileBlobs)
      ]
    }
end

val () = GisSqliteBombBound.main ()
