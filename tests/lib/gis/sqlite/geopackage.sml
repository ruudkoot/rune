(* libraries: test/unit binary gis sqlite gis/sqlite *)
(* Unit tests for GeoPackage 1.4 (OGC scalar functions ST_MinX/ST_MaxX/ST_MinY/ST_MaxY/ST_IsEmpty,
   SqliteRtree triggers, feature CRUD, tile pyramids, and bomb/corruption resistance)
   (docs/plans/lib/gis.md, M12). *)
structure GisGeoPackageTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun cleanup path =
    List.app (fn suf =>
      OS.FileSys.remove (path ^ suf) handle OS.SysErr _ => ())
      ["", "-journal", "-wal", "-shm"]

  fun freshTmpPath tag =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val p = base ^ "_" ^ tag ^ ".gpkg"
      val () = cleanup p
    in
      p
    end

  fun testHeaderPragmasAndSrs () =
    GeoPackage.withMemory (fn gp =>
      let
        val db = GeoPackage.db gp
        val appId = Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "PRAGMA application_id", [])), 0)
        val userVer = Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "PRAGMA user_version", [])), 0)
        val s4326 = GeoPackage.getSrs (gp, 4326)
        val s3857 = GeoPackage.getSrs (gp, 3857)
        val sNeg1 = GeoPackage.getSrs (gp, ~1)
        val s0 = GeoPackage.getSrs (gp, 0)
        val rdId = GeoPackage.ensureCrs (gp, Crs.fromEpsg 28992)
        val rdIdAgain = GeoPackage.ensureCrs (gp, Crs.fromEpsg 28992)
      in
        check ("application_id is 0x47504B47", appId = 0x47504B47);
        check ("user_version is 10400", userVer = 10400);
        check ("EPSG:4326 seeded", isSome s4326 andalso #organization (Option.valOf s4326) = "EPSG");
        check ("EPSG:3857 seeded", isSome s3857);
        check ("SRS -1 and 0 seeded", isSome sNeg1 andalso isSome s0);
        check ("ensureCrs registers EPSG:28992 idempotently",
          rdId = 28992 andalso rdIdAgain = 28992 andalso isSome (GeoPackage.getSrs (gp, 28992)))
      end)

  fun testOgcScalarFunctions () =
    GeoPackage.withMemory (fn gp =>
      let
        val db = GeoPackage.db gp
        val line = G.withSrid (SOME 4326)
          (G.lineString (Vector.fromList [G.xy (~10.5, 20.25), G.xy (30.75, 45.5)]))
        val blobWithEnv = Wkb.encodeGeoPackage {order = Wkb.LittleEndian, includeEnvelope = true} line
        val blobNoEnv = Wkb.encodeGeoPackage {order = Wkb.LittleEndian, includeEnvelope = false} line
        val emptyBlob = Wkb.encodeGeoPackage {order = Wkb.LittleEndian, includeEnvelope = true}
          (G.withSrid (SOME 4326) (G.empty G.XY (G.Point NONE)))
        val rEnv = Option.valOf (Sqlite.queryOne (db,
          "SELECT ST_MinX(?), ST_MaxX(?), ST_MinY(?), ST_MaxY(?), ST_IsEmpty(?)",
          [SqliteValue.Blob blobWithEnv, SqliteValue.Blob blobWithEnv,
           SqliteValue.Blob blobWithEnv, SqliteValue.Blob blobWithEnv,
           SqliteValue.Blob blobWithEnv]))
        val rNoEnv = Option.valOf (Sqlite.queryOne (db,
          "SELECT ST_MinX(?), ST_MaxX(?), ST_MinY(?), ST_MaxY(?), ST_IsEmpty(?)",
          [SqliteValue.Blob blobNoEnv, SqliteValue.Blob blobNoEnv,
           SqliteValue.Blob blobNoEnv, SqliteValue.Blob blobNoEnv,
           SqliteValue.Blob blobNoEnv]))
        val rEmpty = Option.valOf (Sqlite.queryOne (db,
          "SELECT ST_IsEmpty(?), ST_MinX(?)",
          [SqliteValue.Blob emptyBlob, SqliteValue.Blob emptyBlob]))
        val rNull = Option.valOf (Sqlite.queryOne (db,
          "SELECT ST_IsEmpty(NULL), ST_MinX(NULL)", []))
      in
        check ("ST_* with header envelope",
          Real.== (Sqlite.colReal (rEnv, 0), ~10.5)
          andalso Real.== (Sqlite.colReal (rEnv, 1), 30.75)
          andalso Real.== (Sqlite.colReal (rEnv, 2), 20.25)
          andalso Real.== (Sqlite.colReal (rEnv, 3), 45.5)
          andalso Sqlite.colInt (rEnv, 4) = 0);
        check ("ST_* without header envelope falls back to geometry envelope",
          Real.== (Sqlite.colReal (rNoEnv, 0), ~10.5)
          andalso Real.== (Sqlite.colReal (rNoEnv, 1), 30.75)
          andalso Real.== (Sqlite.colReal (rNoEnv, 2), 20.25)
          andalso Real.== (Sqlite.colReal (rNoEnv, 3), 45.5)
          andalso Sqlite.colInt (rNoEnv, 4) = 0);
        check ("ST_IsEmpty on empty GP blob = 1 and ST_MinX = NULL",
          Sqlite.colInt (rEmpty, 0) = 1 andalso SqliteValue.isNull (Sqlite.colValue (rEmpty, 1)));
        check ("ST_* on NULL returns NULL",
          SqliteValue.isNull (Sqlite.colValue (rNull, 0))
          andalso SqliteValue.isNull (Sqlite.colValue (rNull, 1)))
      end)

  fun testFeatureCrudAndRtreeTriggers () =
    GeoPackage.withMemory (fn gp =>
      let
        val () = GeoPackage.createFeatureTable (gp, {
          tableName = "cities",
          fidColumn = "fid",
          geomColumn = "geom",
          geometryType = "POINT",
          srsId = 4326,
          hasZ = true,
          hasM = false,
          columns = [
            {name = "name", colType = GeoPackage.ColText, notNull = true},
            {name = "pop", colType = GeoPackage.ColInteger, notNull = false},
            {name = "capital", colType = GeoPackage.ColBoolean, notNull = false},
            {name = "score", colType = GeoPackage.ColReal, notNull = false}
          ],
          spatialIndex = true
        })

        val fids = GeoPackage.insertFeatures (gp, "cities", [
          {geometry = SOME (G.point (G.xyz (4.9041, 52.3676, 2.0))),
           properties = [("name", GeoPackage.PropText "Amsterdam"),
                         ("pop", GeoPackage.PropInt 900000),
                         ("capital", GeoPackage.PropBool true),
                         ("score", GeoPackage.PropReal 9.5)]},
          {geometry = SOME (G.point (G.xyz (2.3522, 48.8566, 35.0))),
           properties = [("name", GeoPackage.PropText "Paris"),
                         ("pop", GeoPackage.PropInt 2100000),
                         ("capital", GeoPackage.PropBool true),
                         ("score", GeoPackage.PropReal 9.8)]},
          {geometry = SOME (G.point (G.xyz (~74.0060, 40.7128, 10.0))),
           properties = [("name", GeoPackage.PropText "New York"),
                         ("pop", GeoPackage.PropInt 8500000),
                         ("capital", GeoPackage.PropBool false),
                         ("score", GeoPackage.PropReal 9.2)]},
          {geometry = NONE,
           properties = [("name", GeoPackage.PropText "NullIslandless"),
                         ("pop", GeoPackage.PropNull),
                         ("capital", GeoPackage.PropBool false),
                         ("score", GeoPackage.PropNull)]},
          {geometry = SOME (G.empty G.XYZ (G.Point NONE)),
           properties = [("name", GeoPackage.PropText "EmptyGeom"),
                         ("pop", GeoPackage.PropInt 0),
                         ("capital", GeoPackage.PropBool false),
                         ("score", GeoPackage.PropReal 0.0)]}
        ])

        val db = GeoPackage.db gp
        val rtreeCnt = Sqlite.colInt (Option.valOf (Sqlite.queryOne (db,
          "SELECT COUNT(*) FROM rtree_cities_geom", [])), 0)

        val euHits = GeoPackage.queryBbox (gp, "cities", {minX = 0.0, minY = 45.0, maxX = 10.0, maxY = 55.0})
        val euNames = List.map (fn f =>
          case List.find (fn (k, _) => k = "name") (#properties f) of
            SOME (_, GeoPackage.PropText s) => s
          | _ => "") euHits

        (* Update Paris coordinates into Tokyo via SQL/API to verify trigger update1 *)
        val parisFid = List.nth (fids, 1)
        val () = GeoPackage.updateFeature (gp, "cities", parisFid, {
          geometry = SOME (G.point (G.xyz (139.6917, 35.6895, 40.0))),
          properties = [("name", GeoPackage.PropText "Tokyo"),
                        ("pop", GeoPackage.PropInt 14000000),
                        ("capital", GeoPackage.PropBool true),
                        ("score", GeoPackage.PropReal 9.9)]
        })
        val euAfterUpd = GeoPackage.queryBbox (gp, "cities", {minX = 0.0, minY = 45.0, maxX = 10.0, maxY = 55.0})
        val jpHits = GeoPackage.queryBbox (gp, "cities", {minX = 135.0, minY = 30.0, maxX = 145.0, maxY = 40.0})

        (* Delete New York and verify trigger delete *)
        val nyFid = List.nth (fids, 2)
        val () = GeoPackage.deleteFeature (gp, "cities", nyFid)
        val nyHits = GeoPackage.queryBbox (gp, "cities", {minX = ~80.0, minY = 35.0, maxX = ~70.0, maxY = 45.0})
        val rtreeCntAfterDel = Sqlite.colInt (Option.valOf (Sqlite.queryOne (db,
          "SELECT COUNT(*) FROM rtree_cities_geom", [])), 0)

        (* Verify raw SQL INSERT triggers OGC rtree_cities_geom_insert natively *)
        val berlinBlob = Wkb.encodeGeoPackage {order = Wkb.LittleEndian, includeEnvelope = true}
          (G.withSrid (SOME 4326) (G.point (G.xyz (13.4050, 52.5200, 34.0))))
        val () = Sqlite.execParams (db,
          "INSERT INTO cities (geom, name, pop, capital, score) VALUES (?, 'Berlin', 3600000, 1, 9.1)",
          [SqliteValue.Blob berlinBlob])
        val deHits = GeoPackage.queryBbox (gp, "cities", {minX = 12.0, minY = 51.0, maxX = 15.0, maxY = 54.0})

        val contentOpt = GeoPackage.getContent (gp, "cities")
        val gcols = GeoPackage.listGeometryColumns gp
      in
        check ("hasSpatialIndex is true", GeoPackage.hasSpatialIndex (gp, "cities", "geom"));
        check ("rtree excludes NULL and EMPTY geometries (3 indexed)", rtreeCnt = 3);
        check ("queryBbox EU returns Amsterdam and Paris", euNames = ["Amsterdam", "Paris"]);
        check ("updateFeature moves Paris out of EU and into Japan via R-tree triggers",
          List.length euAfterUpd = 1 andalso List.length jpHits = 1);
        check ("deleteFeature removes New York from R-tree",
          List.null nyHits andalso rtreeCntAfterDel = 2);
        check ("raw SQL INSERT fires rtree trigger and appears in queryBbox",
          List.length deHits = 1);
        check ("featureCount = 5 after 5 inserts - 1 delete + 1 raw insert",
          GeoPackage.featureCount (gp, "cities") = 5);
        check ("gpkg_contents bounds expanded",
          case contentOpt of
            SOME c => #dataType c = "features" andalso isSome (#bounds c)
          | NONE => false);
        check ("gpkg_geometry_columns metadata recorded",
          case gcols of
            [gc] => #tableName gc = "cities" andalso #hasZ gc andalso not (#hasM gc)
          | _ => false)
      end)

  fun testBackfillIndexAndTilePyramidsAndDiskRoundtrip () =
    let
      val path = freshTmpPath "roundtrip"
      val poly1 = G.polygon {
        exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (10.0, 0.0), G.xy (10.0, 10.0), G.xy (0.0, 10.0), G.xy (0.0, 0.0)],
        holes = Vector.fromList []
      }
      val poly2 = G.polygon {
        exterior = Vector.fromList [G.xy (50.0, 50.0), G.xy (60.0, 50.0), G.xy (60.0, 60.0), G.xy (50.0, 60.0), G.xy (50.0, 50.0)],
        holes = Vector.fromList []
      }
      val gp = GeoPackage.create path
      val () = (
        GeoPackage.createFeatureTable (gp, {
          tableName = "zones",
          fidColumn = "fid",
          geomColumn = "geom",
          geometryType = "POLYGON",
          srsId = 4326,
          hasZ = false,
          hasM = false,
          columns = [{name = "code", colType = GeoPackage.ColText, notNull = true}],
          spatialIndex = false
        });
        ignore (GeoPackage.insertFeatures (gp, "zones", [
          {geometry = SOME poly1, properties = [("code", GeoPackage.PropText "Z1")]},
          {geometry = SOME poly2, properties = [("code", GeoPackage.PropText "Z2")]}
        ]));
        (* Query without spatial index first *)
        check ("scan fallback queryBbox works without R-tree",
          List.length (GeoPackage.queryBbox (gp, "zones", {minX = ~1.0, minY = ~1.0, maxX = 5.0, maxY = 5.0})) = 1);
        (* Add spatial index and backfill *)
        GeoPackage.createSpatialIndex (gp, "zones", "geom");
        (* Add tile pyramid *)
        GeoPackage.createTilePyramid (gp, {
          tableName = "basemap",
          srsId = 3857,
          bounds = {minX = ~20037508.34, minY = ~20037508.34, maxX = 20037508.34, maxY = 20037508.34},
          tileWidth = 256,
          tileHeight = 256,
          matrices = [
            {zoomLevel = 0, matrixWidth = 1, matrixHeight = 1, pixelXSize = 156543.03, pixelYSize = 156543.03},
            {zoomLevel = 1, matrixWidth = 2, matrixHeight = 2, pixelXSize = 78271.52, pixelYSize = 78271.52}
          ]
        });
        GeoPackage.putTile (gp, "basemap", {zoom = 0, col = 0, row = 0, data = Byte.stringToBytes "PNG_Z0"});
        GeoPackage.putTile (gp, "basemap", {zoom = 1, col = 1, row = 0, data = Byte.stringToBytes "PNG_Z1"});
        GeoPackage.close gp
      )

      val gpRo = GeoPackage.openFileReadOnly path
      val () = (
        check ("reopened GeoPackage has spatial index on zones",
          GeoPackage.hasSpatialIndex (gpRo, "zones", "geom"));
        check ("reopened R-tree queryBbox returns Z2",
          List.length (GeoPackage.queryBbox (gpRo, "zones", {minX = 55.0, minY = 55.0, maxX = 65.0, maxY = 65.0})) = 1);
        check ("tile matrix zoom levels [0, 1]",
          GeoPackage.listZoomLevels (gpRo, "basemap") = [0, 1]);
        check ("tile matrix set present",
          isSome (GeoPackage.getTileMatrixSet (gpRo, "basemap")));
        check ("getTile roundtrips bytes",
          GeoPackage.getTile (gpRo, "basemap", {zoom = 1, col = 1, row = 0}) = SOME (Byte.stringToBytes "PNG_Z1"));
        check ("getTile missing returns NONE",
          not (isSome (GeoPackage.getTile (gpRo, "basemap", {zoom = 1, col = 0, row = 0}))));
        GeoPackage.close gpRo;
        cleanup path
      )
    in
      ()
    end

  fun testBombAndCorruptionResistance () =
    let
      val badPath = freshTmpPath "not_gpkg"
      val () = Sqlite.withDb badPath (fn db =>
        (Sqlite.exec (db, "PRAGMA application_id = 123456;");
         Sqlite.exec (db, "CREATE TABLE dummy (x INTEGER);")))
      val () = raises ("non-GeoPackage application_id rejected",
        isCode E.FormatError, fn () => GeoPackage.openFile badPath)
      val () = cleanup badPath
    in
      GeoPackage.withMemory (fn gp =>
        let
          val () = GeoPackage.createFeatureTable (gp, {
            tableName = "bad",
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
          (* Insert a truncated/malformed GP blob directly via SQL *)
          val malformedBlob = Word8Vector.fromList [0wx47, 0wx50, 0wx00, 0wx01, 0wxE6, 0wx10, 0wx00, 0wx00, 0wxFF]
          val () = Sqlite.execParams (db, "INSERT INTO bad (geom) VALUES (?)", [SqliteValue.Blob malformedBlob])
          val () = raises ("corrupted GP blob fails cleanly with InvalidWkb",
            isCode E.InvalidWkb, fn () => GeoPackage.queryAll (gp, "bad"))

          (* SRID mismatch rejected *)
          val () = raises ("SRID mismatch rejected with InvalidCrs",
            isCode E.InvalidCrs, fn () =>
              GeoPackage.insertFeature (gp, "bad", {
                geometry = SOME (G.withSrid (SOME 3857) (G.point (G.xy (0.0, 0.0)))),
                properties = []
              }))

          (* Oversized tile under strict limits *)
          val strictGp = GeoPackage.fromDbWithLimits GisLimits.strict db
          val () = GeoPackage.createTilePyramid (strictGp, {
            tableName = "tiles",
            srsId = 4326,
            bounds = {minX = ~180.0, minY = ~90.0, maxX = 180.0, maxY = 90.0},
            tileWidth = 256,
            tileHeight = 256,
            matrices = [{zoomLevel = 0, matrixWidth = 1, matrixHeight = 1, pixelXSize = 1.0, pixelYSize = 1.0}]
          })
          val bigTile = Word8Vector.tabulate (IntInf.toInt (#maxInputBytes GisLimits.strict) + 1, fn _ => 0w0)
          val () = raises ("oversized tile rejected with LimitExceeded",
            isCode E.LimitExceeded, fn () =>
              GeoPackage.putTile (strictGp, "tiles", {zoom = 0, col = 0, row = 0, data = bigTile}))

          (* SQL identifier quoting / injection safety with embedded quotes and SQL metacharacters *)
          val weirdTbl = "weird\"tbl; DROP TABLE gpkg_contents; --"
          val weirdCol = "col\"name"
          val () = GeoPackage.createFeatureTable (gp, {
            tableName = weirdTbl,
            fidColumn = "fid\"id",
            geomColumn = "geom\"col",
            geometryType = "POINT",
            srsId = 4326,
            hasZ = false,
            hasM = false,
            columns = [{name = weirdCol, colType = GeoPackage.ColText, notNull = false}],
            spatialIndex = true
          })
          val wFid = GeoPackage.insertFeature (gp, weirdTbl, {
            geometry = SOME (G.point (G.xy (1.0, 2.0))),
            properties = [(weirdCol, GeoPackage.PropText "safe")]
          })
          val wHits = GeoPackage.queryBbox (gp, weirdTbl, {minX = 0.0, minY = 0.0, maxX = 5.0, maxY = 5.0})
          val () = check ("quoted identifier table survives CRUD + R-tree without injection",
            List.length wHits = 1
            andalso #fid (hd wHits) = wFid
            andalso isSome (GeoPackage.getContent (gp, weirdTbl)))

          (* Empty WKB Point with header emptyFlag = 0 must still report ST_IsEmpty = 1 and ST_MinX = NULL *)
          val emptyNoFlagBlob = Word8Vector.fromList [
            0wx47, 0wx50, 0wx00, 0wx01,       (* GP v0, LE, no envelope, emptyFlag=0 *)
            0wxE6, 0wx10, 0wx00, 0wx00,       (* SRID 4326 *)
            0wx01, 0wx01, 0wx00, 0wx00, 0wx00,(* WKB LE Point *)
            0wx00, 0wx00, 0wx00, 0wx00, 0wx00, 0wx00, 0wxF8, 0wx7F, (* NaN X *)
            0wx00, 0wx00, 0wx00, 0wx00, 0wx00, 0wx00, 0wxF8, 0wx7F  (* NaN Y *)
          ]
          val rEmptyNoFlag = Option.valOf (Sqlite.queryOne (db,
            "SELECT ST_IsEmpty(?), ST_MinX(?)",
            [SqliteValue.Blob emptyNoFlagBlob, SqliteValue.Blob emptyNoFlagBlob]))
          val () = check ("ST_IsEmpty detects empty WKB even when GP header emptyFlag=0",
            Sqlite.colInt (rEmptyNoFlag, 0) = 1
            andalso SqliteValue.isNull (Sqlite.colValue (rEmptyNoFlag, 1)))

          (* Inverted queryBbox, missing geomCol in createSpatialIndex, negative tile coord, tight row limit *)
          val () = raises ("inverted queryBbox raises InvalidGeometry", isCode E.InvalidGeometry, fn () =>
            ignore (GeoPackage.queryBbox (gp, weirdTbl, {minX = 5.0, minY = 0.0, maxX = 1.0, maxY = 5.0})))
          val () = raises ("createSpatialIndex on missing column raises FormatError", isCode E.FormatError, fn () =>
            GeoPackage.createSpatialIndex (gp, "bad", "nonexistent_col"))
          val () = raises ("negative tile coord rejected with InvalidGridCell", isCode E.InvalidGridCell, fn () =>
            GeoPackage.putTile (strictGp, "tiles", {zoom = ~1, col = 0, row = 0, data = Byte.stringToBytes "x"}))
          val () = raises ("createTilePyramid rejects inverted bounds", isCode E.FormatError, fn () =>
            GeoPackage.createTilePyramid (gp, {
              tableName = "bad_tiles",
              srsId = 4326,
              bounds = {minX = 10.0, minY = 0.0, maxX = ~10.0, maxY = 10.0},
              tileWidth = 256,
              tileHeight = 256,
              matrices = []
            }))
          val tinyLim : GisLimits.limits = {
            maxCoords = 100, maxRings = 10, maxParts = 1, maxNestingDepth = 8,
            maxInputBytes = IntInf.fromInt 65536, maxGridCells = 100,
            maxBufferSegments = 100, maxOverlayNodes = 100
          }
          val tinyGp = GeoPackage.fromDbWithLimits tinyLim db
          val _ = GeoPackage.insertFeature (gp, weirdTbl, {
            geometry = SOME (G.point (G.xy (2.0, 3.0))),
            properties = [(weirdCol, GeoPackage.PropText "row2")]
          })
          val () = raises ("queryAll enforces GisLimits maxParts row cap", isCode E.LimitExceeded, fn () =>
            ignore (GeoPackage.queryAll (tinyGp, weirdTbl)))
        in
          ()
        end)
    end

  val tests =
    Test.describe "gis-sqlite-geopackage"
      [Test.it "header-pragmas-and-srs" testHeaderPragmasAndSrs,
       Test.it "ogc-scalar-functions" testOgcScalarFunctions,
       Test.it "feature-crud-and-rtree-triggers" testFeatureCrudAndRtreeTriggers,
       Test.it "backfill-tile-pyramids-and-disk-roundtrip" testBackfillIndexAndTilePyramidsAndDiskRoundtrip,
       Test.it "bomb-and-corruption-resistance" testBombAndCorruptionResistance]
end

structure GisGeoPackageMain = Main (struct val name = "gis-sqlite-geopackage" val tests = GisGeoPackageTests.tests end)
val () = GisGeoPackageMain.main ()
