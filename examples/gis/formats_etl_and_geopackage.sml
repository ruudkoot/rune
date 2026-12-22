(* Standalone Rune-only example: Multi-format geospatial ETL across GeoJSON,
   GeoJSONSeq/NDJSON, TopoJSON, PROJJSON, Shapefile (.shp.zip + disk), GPX,
   KML/KMZ, GML 3.2, OSM PBF/XML, MVT v2.1, FlatGeobuf, PMTiles v3, SpatiaLite,
   MBTiles 1.3, and OGC GeoPackage 1.4 with rtree_* spatial queries.
   Supports optional --out DIR and -h/--help. *)
structure FormatsEtlAndGeoPackageExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("formats_etl_and_geopackage failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  fun mkBoxPoly (x0 : real, y0 : real, x1 : real, y1 : real) : GeoGeom.t =
    GeoGeom.withSrid (SOME 4326) (
      GeoGeom.polygon {
        exterior = Vector.fromList [
          GeoGeom.xy (x0, y0), GeoGeom.xy (x1, y0),
          GeoGeom.xy (x1, y1), GeoGeom.xy (x0, y1),
          GeoGeom.xy (x0, y0)
        ],
        holes = Vector.fromList []
      })

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        (* Adjacent district polygons sharing boundary x = 2.0 deg *)
        val polyWest = mkBoxPoly (0.0, 50.0, 2.0, 52.0)
        val polyEast = mkBoxPoly (2.0, 50.0, 4.0, 52.0)
        val polySouth = mkBoxPoly (0.0, 48.0, 2.0, 50.0)

        val gjFeats = [
          {id = SOME (GeoJson.StringId "d1"), geometry = SOME polyWest,
           properties = [("name", Json.String "West"), ("pop", Json.Number "120000")],
           bbox = NONE, foreign = []},
          {id = SOME (GeoJson.StringId "d2"), geometry = SOME polyEast,
           properties = [("name", Json.String "East"), ("pop", Json.Number "95000")],
           bbox = NONE, foreign = []},
          {id = SOME (GeoJson.StringId "d3"), geometry = SOME polySouth,
           properties = [("name", Json.String "South"), ("pop", Json.Number "80000")],
           bbox = NONE, foreign = []}
        ]

        (* 1. GeoJSON + RFC 8142 GeoJSONSeq + NDJSON + PROJJSON *)
        val gjText = GeoJson.encodeFeaturesWith GeoJson.strictRfc7946Options gjFeats
        val gjRound = GeoJson.decodeFeatures gjText
        val seqRound = GeoJson.decodeSeq (GeoJson.encodeSeq gjFeats)
        val ndjsonRound = GeoJson.decodeNdjson (GeoJson.encodeNdjson gjFeats)
        val () = need (List.length gjRound = 3 andalso List.length seqRound = 3 andalso List.length ndjsonRound = 3,
                       "GeoJSON/Seq/Ndjson round-trip count mismatch")

        val pjText = ProjJson.toString (Crs.fromEpsg 32631)
        val pjCrs = ProjJson.fromString pjText
        val () = need (Crs.epsgCode pjCrs = SOME 32631, "PROJJSON EPSG:32631 round-trip failed")

        (* 2. TopoJSON shared-arc topology, neighbors, merge, interior mesh *)
        val topo = TopoJson.fromFeatures "districts" gjFeats
        val topoEnc = TopoJson.encode topo
        val topoDec = TopoJson.decode topoEnc
        val objs =
          case List.find (fn (k, _) => k = "districts") (#objects topoDec) of
            SOME (_, TopoJson.GeomObj {geom = TopoJson.GeometryCollection gs, ...}) => gs
          | _ => raise Fail "missing districts GeometryCollection in TopoJSON"
        val nbrs = TopoJson.neighbors (topoDec, objs)
        val merged = TopoJson.merge (topoDec, objs)
        val () = need (List.length nbrs = 3 andalso GeoTopo.area merged > 11.9,
                       "TopoJSON neighbors/merge mismatch")
        val _ = TopoJson.toGeoJson (topoDec, "districts")

        (* 3. Shapefile (.shp.zip) & Dbf *)
        val shpFeats : Shapefile.feature list = [
          {fid = 1, geometry = SOME polyWest, multiPatch = NONE,
           attributes = [("NAME", Dbf.DbfString "West"), ("POP", Dbf.DbfInt (IntInf.fromInt 120000))]},
          {fid = 2, geometry = SOME polyEast, multiPatch = NONE,
           attributes = [("NAME", Dbf.DbfString "East"), ("POP", Dbf.DbfInt (IntInf.fromInt 95000))]},
          {fid = 3, geometry = SOME polySouth, multiPatch = NONE,
           attributes = [("NAME", Dbf.DbfString "South"), ("POP", Dbf.DbfInt (IntInf.fromInt 80000))]}
        ]
        val shpOpts : Shapefile.write_options = {
          shapeType = SOME Shapefile.PolygonShape,
          crs = SOME Crs.wgs84,
          encoding = #encoding Shapefile.defaultWriteOptions,
          fields = NONE,
          layerName = "districts"
        }
        val shpZipBytes = Shapefile.writeZipBytes shpOpts shpFeats
        val shpDs = Shapefile.readZipBytes shpZipBytes
        val () = need (List.length (#features shpDs) = 3, "Shapefile .shp.zip round-trip mismatch")

        (* 4. GPX 1.1, KML/KMZ, GML 3.2 (GeoGml) *)
        val routeGeom = GeoGeom.withSrid (SOME 4326) (
          GeoGeom.lineString (Vector.fromList [
            GeoGeom.xyz (0.5, 50.5, 110.0),
            GeoGeom.xyz (1.5, 51.0, 145.0),
            GeoGeom.xyz (3.0, 51.2, 95.0)
          ]))
        val gpxDoc = Gpx.fromGeoGeom {creator = "RuneGisETL", name = SOME "SurveyTrack"} routeGeom
        val gpxBack = Gpx.parse (Gpx.toString gpxDoc)
        val () = need (List.length (#tracks gpxBack) = 1, "GPX round-trip mismatch")

        val coreFeats : GeoGeom.feature list = [
          {id = SOME "d1", geometry = SOME polyWest, props = [("name", "West")]},
          {id = SOME "d2", geometry = SOME polyEast, props = [("name", "East")]},
          {id = SOME "d3", geometry = SOME polySouth, props = [("name", "South")]}
        ]
        val kmlDoc = Kml.fromFeatures {name = SOME "Districts"} coreFeats
        val kmzBytes = Kml.toKmzBytes kmlDoc
        val kmlBack = Kml.fromKmzBytes kmzBytes
        val () = need (List.length (Kml.toFeatures kmlBack) = 3, "KMZ round-trip mismatch")

        val gmlStr = GeoGml.toFeatureCollectionString {
          id = SOME "fc1", srid = SOME 4326, bounds = NONE, features = coreFeats
        }
        val gmlBack = GeoGml.parseFeatureCollection gmlStr
        val () = need (List.length (#features gmlBack) = 3, "GML 3.2 round-trip mismatch")

        (* 5. OSM PBF/XML + MVT v2.1 + PMTiles v3 *)
        val osmDoc : Osm.document = {
          header = NONE,
          nodes = [
            {id = IntInf.fromInt 1, lat = 51.0, lon = 1.0, tags = [("name", "N1")], info = NONE},
            {id = IntInf.fromInt 2, lat = 51.0, lon = 3.0, tags = [("name", "N2")], info = NONE}
          ],
          ways = [
            {id = IntInf.fromInt 10, refs = Vector.fromList [IntInf.fromInt 1, IntInf.fromInt 2],
             tags = [("highway", "primary"), ("name", "Corridor")], info = NONE}
          ],
          relations = [],
          changesets = []
        }
        val osmPbfBytes = Osm.encodePbf osmDoc
        val osmBack = Osm.decodePbf osmPbfBytes
        val () = need (List.length (#nodes osmBack) = 2 andalso List.length (#ways osmBack) = 1,
                       "OSM PBF round-trip mismatch")
        val _ = Osm.assembleFeatures osmBack

        val xyzTile : TileGrid.tile = {z = 4, x = 8, y = 5}
        val mvtTile = Mvt.fromFeatures Mvt.defaultEncodeOptions xyzTile [("districts", coreFeats)]
        val mvtBytes = Mvt.encode mvtTile
        val mvtBack = Mvt.decode mvtBytes
        val () = need (List.length (#layers mvtBack) = 1, "MVT v2.1 round-trip mismatch")

        val pmPath = OS.Path.concat (dir, "districts.pmtiles")
        val pmOpts : PmTiles.write_options = {
          internalCompression = PmTiles.Gzip,
          tileCompression = PmTiles.Gzip,
          tileType = PmTiles.Mvt,
          metadataJson = "{\"name\":\"districts\"}",
          clustered = true,
          maxRootDirBytes = 16384,
          minZoom = SOME 4,
          maxZoom = SOME 4,
          bounds = SOME {minX = 0.0, minY = 48.0, maxX = 4.0, maxY = 52.0},
          center = SOME {zoom = 4, lonDeg = 2.0, latDeg = 50.0}
        }
        val () = PmTiles.writeFile pmOpts pmPath [(xyzTile, mvtBytes)]
        val pmReader = PmTiles.openFile PmTiles.defaultReadOptions pmPath
        val pmTileGot = PmTiles.getTile (pmReader, xyzTile)
        val () = PmTiles.closeReader pmReader
        val () = need (pmTileGot = SOME mvtBytes, "PMTiles v3 tile lookup mismatch")

        (* 6. FlatGeobuf (.fgb) Hilbert R-tree spatial query *)
        val fgbPath = OS.Path.concat (dir, "districts.fgb")
        val fgbOpts : FlatGeobuf.write_options = {
          name = SOME "districts",
          geometryType = SOME FlatGeobuf.Polygon,
          indexNodeSize = 2,
          crs = SOME Crs.wgs84,
          title = NONE,
          description = NONE,
          metadata = NONE,
          columns = SOME (Vector.fromList [
            FlatGeobuf.makeColumn ("name", FlatGeobuf.String),
            FlatGeobuf.makeColumn ("pop", FlatGeobuf.Int)
          ])
        }
        val fgbFeats : FlatGeobuf.feature list = [
          {geometry = SOME polyWest, properties = [("name", FlatGeobuf.PropString "West"), ("pop", FlatGeobuf.PropInt 120000)]},
          {geometry = SOME polyEast, properties = [("name", FlatGeobuf.PropString "East"), ("pop", FlatGeobuf.PropInt 95000)]},
          {geometry = SOME polySouth, properties = [("name", FlatGeobuf.PropString "South"), ("pop", FlatGeobuf.PropInt 80000)]}
        ]
        val () = FlatGeobuf.writeFile fgbOpts fgbPath fgbFeats
        val fgbReader = FlatGeobuf.openFile FlatGeobuf.defaultReadOptions fgbPath
        val fgbHits = FlatGeobuf.queryBbox fgbReader {minX = 2.5, minY = 50.5, maxX = 3.5, maxY = 51.5}
        val () = FlatGeobuf.closeReader fgbReader
        val () = need (List.length fgbHits = 1, "FlatGeobuf spatial bbox query expected 1 feature")

        (* 7. OGC GeoPackage 1.4 + rtree_* spatial index + SpatiaLite BLOB + MBTiles 1.3 *)
        val gpkgPath = OS.Path.concat (dir, "etl.gpkg")
        val gpkg = GeoPackage.create gpkgPath
        val () = (
          let
            val () = GeoPackage.createFeatureTable (gpkg, {
              tableName = "districts",
              fidColumn = "fid",
              geomColumn = "geom",
              geometryType = "POLYGON",
              srsId = 4326,
              hasZ = false,
              hasM = false,
              columns = [
                {name = "name", colType = GeoPackage.ColText, notNull = true},
                {name = "pop", colType = GeoPackage.ColInteger, notNull = true}
              ],
              spatialIndex = true
            })
            val fids = GeoPackage.insertFeatures (gpkg, "districts", [
              {geometry = SOME polyWest,
               properties = [("name", GeoPackage.PropText "West"), ("pop", GeoPackage.PropInt 120000)]},
              {geometry = SOME polyEast,
               properties = [("name", GeoPackage.PropText "East"), ("pop", GeoPackage.PropInt 95000)]},
              {geometry = SOME polySouth,
               properties = [("name", GeoPackage.PropText "South"), ("pop", GeoPackage.PropInt 80000)]}
            ])
            val () = need (List.length fids = 3, "GeoPackage insert count mismatch")
            val () = need (GeoPackage.hasSpatialIndex (gpkg, "districts", "geom"),
                           "expected rtree_districts_geom spatial index")
            val gpkgHits = GeoPackage.queryBbox (gpkg, "districts", {minX = 2.5, minY = 50.5, maxX = 3.5, maxY = 51.5})
            val () = need (List.length gpkgHits = 1, "GeoPackage queryBbox expected 1 hit")

            (* Verify rtree virtual table directly via Sqlite *)
            val rtreeRow = Sqlite.queryOne (GeoPackage.db gpkg,
              "SELECT count(*) FROM rtree_districts_geom WHERE maxx >= ? AND minx <= ? AND maxy >= ? AND miny <= ?",
              [SqliteValue.Real 2.5, SqliteValue.Real 3.5, SqliteValue.Real 50.5, SqliteValue.Real 51.5])
            val rtreeCnt = case rtreeRow of SOME r => Sqlite.colInt (r, 0) | NONE => 0
            val () = need (rtreeCnt = 1, "direct rtree_districts_geom count expected 1")

            (* Also store MVT tile pyramid inside GeoPackage *)
            val () = GeoPackage.createTilePyramid (gpkg, {
              tableName = "tiles_mvt",
              srsId = 3857,
              bounds = {minX = 0.0, minY = 6100000.0, maxX = 450000.0, maxY = 6800000.0},
              tileWidth = 256,
              tileHeight = 256,
              matrices = [{zoomLevel = 4, matrixWidth = 16, matrixHeight = 16,
                           pixelXSize = 9783.94, pixelYSize = 9783.94}]
            })
            val () = GeoPackage.putTile (gpkg, "tiles_mvt", {zoom = 4, col = 8, row = 5, data = mvtBytes})
            val gotTile = GeoPackage.getTile (gpkg, "tiles_mvt", {zoom = 4, col = 8, row = 5})
            val () = need (gotTile = SOME mvtBytes, "GeoPackage tile pyramid round-trip mismatch")
          in
            GeoPackage.close gpkg
          end) handle ex => (GeoPackage.close gpkg; raise ex)

        val spBlob = SpatiaLite.encodeBlob Binary.LittleEndian polyWest
        val () = need (SpatiaLite.isSpatiaLiteBlob spBlob andalso
                       GeoGeom.geomTypeName (SpatiaLite.decodeBlob spBlob) = "Polygon",
                       "SpatiaLite blob round-trip mismatch")

        val mbPath = OS.Path.concat (dir, "tiles.mbtiles")
        val mbt = MbTiles.create mbPath
        val () = (
          MbTiles.putTileXyz (mbt, xyzTile, mvtBytes);
          need (MbTiles.getTileXyz (mbt, xyzTile) = SOME mvtBytes, "MBTiles XYZ tile round-trip mismatch");
          MbTiles.close mbt
        ) handle ex => (MbTiles.close mbt; raise ex)
      in
        print "Formats ETL & GeoPackage 1.4 Example\n";
        print ("  JSON/Topo/PROJJSON: geojson=" ^ Int.toString (List.length gjRound) ^
               " topoArcs=" ^ Int.toString (Vector.length (#arcs topoDec)) ^
               " mergedArea=" ^ fmt2 (GeoTopo.area merged) ^
               " projJsonEpsg=" ^ Int.toString (Option.valOf (Crs.epsgCode pjCrs)) ^ "\n");
        print ("  Vector/XML: shpZip=" ^ Int.toString (Word8Vector.length shpZipBytes) ^ "B" ^
               " gpxTracks=" ^ Int.toString (List.length (#tracks gpxBack)) ^
               " kmz=" ^ Int.toString (Word8Vector.length kmzBytes) ^ "B" ^
               " gmlFeats=" ^ Int.toString (List.length (#features gmlBack)) ^ "\n");
        print ("  Cloud/Tiles: osmPbf=" ^ Int.toString (Word8Vector.length osmPbfBytes) ^ "B" ^
               " mvt=" ^ Int.toString (Word8Vector.length mvtBytes) ^ "B" ^
               " fgbBboxHits=" ^ Int.toString (List.length fgbHits) ^
               " pmTilesOk=true\n");
        print ("  SQLite: gpkgRtreeHits=1 spatiaLiteBlob=" ^ Int.toString (Word8Vector.length spBlob) ^ "B" ^
               " mbtilesOk=true\n");
        case outOpt of
          NONE => ()
        | SOME d => print ("  saved: " ^ d ^ " (etl.gpkg, districts.fgb, districts.pmtiles, tiles.mbtiles)\n")
      end)

  fun main () : unit =
    (case parseArgs (CommandLine.arguments ()) of
       Help => print "Usage: formats_etl_and_geopackage [--out DIR]\n"
     | Run outOpt => runExample outOpt)
    handle Sqlite.SqliteError info =>
      raise Fail ("SqliteError: " ^ #message info)
end

val () = FormatsEtlAndGeoPackageExample.main ()
