(* libraries: test/unit binary json gis sqlite gis/sqlite *)
(* Unit tests for MbTiles 1.3 (metadata, TileJSON, TMS/XYZ row-flipping,
   foldTiles, file persistence, and bomb/corruption resistance)
   (docs/plans/lib/gis.md, M12). *)
structure GisMbTilesTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError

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
      val p = base ^ "_" ^ tag ^ ".mbtiles"
      val () = cleanup p
    in
      p
    end

  fun testMetadataAndTileJson () =
    MbTiles.withMemory (fn m =>
      let
        val db = MbTiles.db m
        val appId = Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "PRAGMA application_id", [])), 0)
        val tj = Json.Object [
          ("vector_layers", Json.Array [
            Json.Object [("id", Json.String "buildings"), ("minzoom", Json.int 10), ("maxzoom", Json.int 14)]
          ])
        ]
        val () = MbTiles.setMetadata (m, {
          name = SOME "World Cities",
          format = SOME MbTiles.FormatPbf,
          bounds = SOME {minX = ~180.0, minY = ~85.0511, maxX = 180.0, maxY = 85.0511},
          center = SOME {lon = ~3.7038, lat = 40.4168, zoom = 6},
          minzoom = SOME 0,
          maxzoom = SOME 14,
          attribution = SOME "OSM Contributors",
          description = SOME "Vector tileset",
          layerType = SOME MbTiles.LayerBaselayer,
          version = SOME "1.3.0",
          tileJson = SOME tj,
          extra = [("generator", "rune-gis")]
        })
        val meta = MbTiles.getMetadata m
        val rawBounds = Option.valOf (MbTiles.getMetadataValue (m, "bounds"))
      in
        check ("application_id is MPBX (0x4D504258)", appId = 0x4D504258);
        check ("bounds serialized with ASCII minus", not (CharVector.exists (fn c => c = #"~") rawBounds));
        check ("metadata name/format/minzoom/maxzoom",
          #name meta = SOME "World Cities"
          andalso #format meta = SOME MbTiles.FormatPbf
          andalso #minzoom meta = SOME 0
          andalso #maxzoom meta = SOME 14
          andalso #layerType meta = SOME MbTiles.LayerBaselayer);
        check ("metadata bounds",
          case #bounds meta of
            SOME b => Real.abs (#minX b + 180.0) < 1.0e~9 andalso Real.abs (#maxY b - 85.0511) < 1.0e~4
          | NONE => false);
        check ("metadata center",
          case #center meta of
            SOME c => Real.abs (#lon c + 3.7038) < 1.0e~4 andalso #zoom c = 6
          | NONE => false);
        check ("TileJSON roundtrip",
          case #tileJson meta of
            SOME j => Json.equal (j, tj)
          | NONE => false);
        check ("extra metadata preserved",
          #extra meta = [("generator", "rune-gis")])
      end)

  fun testTmsXyzRowFlipAndFold () =
    MbTiles.withMemory (fn m =>
      let
        val xyzTile = {z = 2, x = 1, y = 0}
        val expectedTms = {z = 2, x = 1, y = 3}
        val p0 = Byte.stringToBytes "MVT_Z2_X1_XYZ0"
        val p1 = Byte.stringToBytes "PNG_Z0_X0_Y0"
        val () = MbTiles.putTileXyz (m, xyzTile, p0)
        val () = MbTiles.putTile (m, {z = 0, x = 0, y = 0}, p1)
        val gotTms = MbTiles.getTile (m, expectedTms)
        val gotXyz = MbTiles.getTileXyz (m, xyzTile)
        val tmsList = List.rev (MbTiles.foldTiles (m, fn ({tile, ...}, acc) => tile :: acc, []))
        val xyzList = List.rev (MbTiles.foldTilesXyz (m, fn ({tile, ...}, acc) => tile :: acc, []))
      in
        check ("putTileXyz stores at flipped TMS row", gotTms = SOME p0);
        check ("getTileXyz reads flipped TMS row", gotXyz = SOME p0);
        check ("tileCount = 2", MbTiles.tileCount m = 2);
        check ("zoomLevels = [0, 2]", MbTiles.zoomLevels m = [0, 2]);
        check ("foldTiles yields TMS coordinates",
          tmsList = [{z = 0, x = 0, y = 0}, expectedTms]);
        check ("foldTilesXyz yields XYZ coordinates",
          xyzList = [{z = 0, x = 0, y = 0}, xyzTile]);
        MbTiles.deleteTileXyz (m, xyzTile);
        check ("deleteTileXyz removes tile",
          MbTiles.tileCount m = 1 andalso not (isSome (MbTiles.getTile (m, expectedTms))))
      end)

  fun testFilePersistenceAndErrorResistance () =
    let
      val path = freshTmpPath "persist"
      val m = MbTiles.create path
      val () = (
        MbTiles.setMetadata (m, {
          name = SOME "Disk Tiles",
          format = SOME MbTiles.FormatPng,
          bounds = NONE,
          center = NONE,
          minzoom = SOME 0,
          maxzoom = SOME 1,
          attribution = NONE,
          description = NONE,
          layerType = SOME MbTiles.LayerOverlay,
          version = SOME "1.0",
          tileJson = NONE,
          extra = []
        });
        MbTiles.putTileXyz (m, {z = 1, x = 0, y = 1}, Byte.stringToBytes "TILE_1_0_1");
        MbTiles.close m
      )
      val mRo = MbTiles.openFileReadOnly path
      val () = (
        check ("reopened file metadata format = FormatPng",
          #format (MbTiles.getMetadata mRo) = SOME MbTiles.FormatPng);
        check ("reopened file tile present at XYZ (1,0,1) and TMS (1,0,0)",
          MbTiles.getTileXyz (mRo, {z = 1, x = 0, y = 1}) = SOME (Byte.stringToBytes "TILE_1_0_1")
          andalso MbTiles.getTile (mRo, {z = 1, x = 0, y = 0}) = SOME (Byte.stringToBytes "TILE_1_0_1"));
        MbTiles.close mRo;
        cleanup path
      )
    in
      MbTiles.withMemory (fn mem =>
        let
          val strictM = MbTiles.fromDbWithLimits GisLimits.strict (MbTiles.db mem)
          val bigTile = Word8Vector.tabulate (IntInf.toInt (#maxInputBytes GisLimits.strict) + 1, fn _ => 0w1)
        in
          raises ("out-of-range zoom rejected", isCode E.InvalidGridCell, fn () =>
            MbTiles.putTileXyz (mem, {z = 30, x = 0, y = 0}, Byte.stringToBytes "x"));
          raises ("out-of-range tile x rejected", isCode E.InvalidGridCell, fn () =>
            MbTiles.putTile (mem, {z = 1, x = 2, y = 0}, Byte.stringToBytes "x"));
          raises ("oversized tile rejected", isCode E.LimitExceeded, fn () =>
            MbTiles.putTile (strictM, {z = 0, x = 0, y = 0}, bigTile));
          MbTiles.setMetadataValue (mem, "bounds", "bad,bounds");
          raises ("malformed bounds rejected", isCode E.FormatError, fn () =>
            ignore (MbTiles.getMetadata mem));
          MbTiles.setMetadataValue (mem, "bounds", "0abc,0,1,1");
          raises ("trailing garbage in bounds rejected", isCode E.FormatError, fn () =>
            ignore (MbTiles.getMetadata mem));
          MbTiles.setMetadataValue (mem, "bounds", "10,0,-10,10");
          raises ("inverted bounds rejected", isCode E.FormatError, fn () =>
            ignore (MbTiles.getMetadata mem));
          MbTiles.setMetadataValue (mem, "bounds", "0,0,1,1");
          MbTiles.setMetadataValue (mem, "minzoom", "99999999999999999999999999999");
          raises ("overflowing minzoom rejected with FormatError (not Overflow)", isCode E.FormatError, fn () =>
            ignore (MbTiles.getMetadata mem));
          MbTiles.setMetadataValue (mem, "minzoom", "2xyz");
          raises ("trailing garbage in minzoom rejected", isCode E.FormatError, fn () =>
            ignore (MbTiles.getMetadata mem));
          MbTiles.setMetadataValue (mem, "minzoom", "0");
          raises ("setMetadata rejects minzoom > maxzoom", isCode E.FormatError, fn () =>
            MbTiles.setMetadata (mem, {
              name = NONE, format = NONE, bounds = NONE, center = NONE,
              minzoom = SOME 10, maxzoom = SOME 5, attribution = NONE,
              description = NONE, layerType = NONE, version = NONE,
              tileJson = NONE, extra = []
            }));
          (* Huge 64-bit SQLite zoom_level must raise InvalidGridCell instead of Overflow *)
          Sqlite.execParams (MbTiles.db mem,
            "INSERT INTO tiles (zoom_level, tile_column, tile_row, tile_data) VALUES (?, 0, 0, ?)",
            [SqliteValue.Int (Option.valOf Int64.maxInt), SqliteValue.Blob (Byte.stringToBytes "z")]);
          raises ("Int64.maxInt zoom_level in tiles raises InvalidGridCell", isCode E.InvalidGridCell, fn () =>
            ignore (MbTiles.foldTiles (mem, fn (_, n) => n + 1, 0)));
          (* Oversized TileJSON metadata rejected under strict limits *)
          let
            val bigJson = "\"" ^ CharVector.tabulate (IntInf.toInt (#maxInputBytes GisLimits.strict) + 10, fn _ => #"a") ^ "\""
          in
            MbTiles.setMetadataValue (mem, "json", bigJson);
            raises ("oversized TileJSON metadata rejected under strict limits", isCode E.LimitExceeded, fn () =>
              ignore (MbTiles.getMetadata strictM))
          end
        end)
    end

  val tests =
    Test.describe "gis-sqlite-mbtiles"
      [Test.it "metadata-and-tilejson" testMetadataAndTileJson,
       Test.it "tms-xyz-row-flip-and-fold" testTmsXyzRowFlipAndFold,
       Test.it "file-persistence-and-error-resistance" testFilePersistenceAndErrorResistance]
end

structure GisMbTilesMain = Main (struct val name = "gis-sqlite-mbtiles" val tests = GisMbTilesTests.tests end)
val () = GisMbTilesMain.main ()
