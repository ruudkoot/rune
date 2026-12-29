(* libraries: test/unit binary gis sqlite gis/sqlite *)
(* Unit tests for SpatiaLite (binary geometry BLOB codec, compressed/bomb rejection,
   geometry_columns introspection, and idx_* SqliteRtree bbox queries)
   (docs/plans/lib/gis.md, M12). *)
structure GisSpatiaLiteTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure BB = ByteBuf

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun testBlobCodecAllTypesAndOrders () =
    let
      val pt = G.withSrid (SOME 4326) (G.point (G.xyz (4.9, 52.37, 1.5)))
      val line = G.withSrid (SOME 4326) (G.lineString (Vector.fromList [G.xym (0.0, 0.0, 1.0), G.xym (3.0, 4.0, 5.0)]))
      val poly = G.withSrid (SOME 4326) (G.polygon {
        exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (10.0, 0.0), G.xy (10.0, 10.0), G.xy (0.0, 10.0), G.xy (0.0, 0.0)],
        holes = Vector.fromList [Vector.fromList [G.xy (2.0, 2.0), G.xy (2.0, 4.0), G.xy (4.0, 4.0), G.xy (4.0, 2.0), G.xy (2.0, 2.0)]]
      })
      val mpt = G.withSrid (SOME 3857) (G.multiPoint (Vector.fromList [G.xy (1.0, 2.0), G.xy (3.0, 4.0)]))
      val mline = G.withSrid (SOME 3857) (G.multiLineString (Vector.fromList [
        Vector.fromList [G.xy (0.0, 0.0), G.xy (2.0, 2.0)],
        Vector.fromList [G.xy (5.0, 5.0), G.xy (6.0, 7.0)]
      ]))
      val mpoly = G.withSrid (SOME 4326) (G.multiPolygon (Vector.fromList [
        {exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (2.0, 0.0), G.xy (2.0, 2.0), G.xy (0.0, 2.0), G.xy (0.0, 0.0)],
         holes = Vector.fromList []},
        {exterior = Vector.fromList [G.xy (10.0, 10.0), G.xy (12.0, 10.0), G.xy (12.0, 12.0), G.xy (10.0, 12.0), G.xy (10.0, 10.0)],
         holes = Vector.fromList []}
      ]))
      val gc = G.withSrid (SOME 4326) (G.geometryCollection (Vector.fromList [
        G.point (G.xy (1.0, 2.0)),
        G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (3.0, 4.0)])
      ]))
      val emptyPt = G.withSrid (SOME 4326) (G.empty G.XY (G.Point NONE))
      val geoms = [pt, line, poly, mpt, mline, mpoly, gc, emptyPt]
    in
      List.app (fn g =>
        let
          val le = SpatiaLite.encodeBlob Binary.LittleEndian g
          val be = SpatiaLite.encodeBlob Binary.BigEndian g
          val dLe = SpatiaLite.decodeBlobWith GisLimits.defaults le
          val dBe = SpatiaLite.decodeBlob be
        in
          check ("SpatiaLite LE framing bytes for " ^ G.geomTypeName g,
            SpatiaLite.isSpatiaLiteBlob le
            andalso not (SpatiaLite.isCompressedBlob le)
            andalso Word8Vector.sub (le, 0) = 0wx00
            andalso Word8Vector.sub (le, 1) = 0wx01
            andalso Word8Vector.sub (le, 38) = 0wx7C
            andalso Word8Vector.sub (le, Word8Vector.length le - 1) = 0wxFE);
          check ("SpatiaLite LE roundtrip " ^ G.geomTypeName g, G.equalsExact 0.0 (g, #geom dLe));
          check ("SpatiaLite BE roundtrip " ^ G.geomTypeName g, G.equalsExact 0.0 (g, dBe))
        end) geoms;
      let
        val decPoly = SpatiaLite.decodeBlobWith GisLimits.defaults (SpatiaLite.encodeBlob Binary.LittleEndian poly)
      in
        check ("SpatiaLite header MBR and SRID preserved",
          #srid decPoly = 4326
          andalso Real.== (#minX (#mbr decPoly), 0.0)
          andalso Real.== (#maxX (#mbr decPoly), 10.0)
          andalso Real.== (#minY (#mbr decPoly), 0.0)
          andalso Real.== (#maxY (#mbr decPoly), 10.0))
      end
    end

  fun testCompressedAndMalformedBlobs () =
    let
      (* Craft a compressed SpatiaLite LineString header (type = 1000002) *)
      val cbuf = BB.new 64
      val _ = (
        BB.pushByte (cbuf, 0wx00);
        BB.pushByte (cbuf, 0wx01);
        BB.pushU32LE (cbuf, 0w4326);
        BB.pushF64LE (cbuf, 0.0); BB.pushF64LE (cbuf, 0.0);
        BB.pushF64LE (cbuf, 1.0); BB.pushF64LE (cbuf, 1.0);
        BB.pushByte (cbuf, 0wx7C);
        BB.pushU32LE (cbuf, Word32.fromInt 1000002);
        BB.pushU32LE (cbuf, 0w0);
        BB.pushByte (cbuf, 0wxFE)
      )
      val cblob = BB.toVector cbuf

      (* Craft a pre-allocation bomb claiming 1,000,000,000 points *)
      val bbuf = BB.new 64
      val _ = (
        BB.pushByte (bbuf, 0wx00);
        BB.pushByte (bbuf, 0wx01);
        BB.pushU32LE (bbuf, 0w4326);
        BB.pushF64LE (bbuf, 0.0); BB.pushF64LE (bbuf, 0.0);
        BB.pushF64LE (bbuf, 1.0); BB.pushF64LE (bbuf, 1.0);
        BB.pushByte (bbuf, 0wx7C);
        BB.pushU32LE (bbuf, 0w2);
        BB.pushU32LE (bbuf, 0wx3B9ACA00);
        BB.pushByte (bbuf, 0wxFE)
      )
      val bblob = BB.toVector bbuf
    in
      check ("compressed SpatiaLite blob detected", SpatiaLite.isCompressedBlob cblob);
      raises ("compressed SpatiaLite blob rejected with FormatError",
        isCode E.FormatError, fn () => ignore (SpatiaLite.decodeBlob cblob));
      raises ("bogus huge count rejected with LimitExceeded",
        isCode E.LimitExceeded, fn () => ignore (SpatiaLite.decodeBlob bblob));
      raises ("bad start byte rejected with InvalidWkb",
        isCode E.InvalidWkb, fn () =>
          ignore (SpatiaLite.decodeBlob (Word8Vector.fromList [0wx01, 0wx01, 0wxFE])));
      raises ("oversized blob rejected under strict limits",
        isCode E.LimitExceeded, fn () =>
          let
            val bigPts = Vector.tabulate (20000, fn i => G.xy (Real.fromInt i, 0.0))
            val blob = SpatiaLite.encodeBlob Binary.LittleEndian (G.lineString bigPts)
          in
            ignore (SpatiaLite.decodeBlobWith GisLimits.strict blob)
          end)
    end

  fun testRtreeAndGeometryColumns () =
    let
      val sp = SpatiaLite.openMemory ()
      val db = SpatiaLite.db sp
      val () = Sqlite.exec (db,
        "CREATE TABLE parcels (id INTEGER PRIMARY KEY, owner TEXT, geom BLOB);")
      val () = SpatiaLite.registerGeometryColumn (sp, {
        tableName = "parcels",
        columnName = "geom",
        geometryType = 3,
        coordDim = G.XY,
        srid = 4326,
        createRtree = true
      })
      val p1 = G.withSrid (SOME 4326) (G.polygon {
        exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (2.0, 0.0), G.xy (2.0, 2.0), G.xy (0.0, 2.0), G.xy (0.0, 0.0)],
        holes = Vector.fromList []
      })
      val p2 = G.withSrid (SOME 4326) (G.polygon {
        exterior = Vector.fromList [G.xy (10.0, 10.0), G.xy (12.0, 10.0), G.xy (12.0, 12.0), G.xy (10.0, 12.0), G.xy (10.0, 10.0)],
        holes = Vector.fromList []
      })
      val () = Sqlite.execParams (db,
        "INSERT INTO parcels (id, owner, geom) VALUES (1, 'Alice', ?), (2, 'Bob', ?)",
        [SqliteValue.Blob (SpatiaLite.encodeBlob Binary.LittleEndian p1),
         SqliteValue.Blob (SpatiaLite.encodeBlob Binary.LittleEndian p2)])
      val () = SpatiaLite.rebuildSpatialIndex (sp, {
        tableName = "parcels",
        pkColumn = "id",
        geomColumn = "geom"
      })
      val hits = SpatiaLite.queryBbox (sp, {
        tableName = "parcels",
        pkColumn = "id",
        geomColumn = "geom",
        bbox = {minX = 9.0, minY = 9.0, maxX = 11.0, maxY = 11.0}
      })
      val all = SpatiaLite.queryAll (sp, {
        tableName = "parcels",
        pkColumn = "id",
        geomColumn = "geom"
      })
      val gcols = SpatiaLite.listGeometryColumns sp
    in
      check ("hasSpatialIndex idx_parcels_geom",
        SpatiaLite.hasSpatialIndex (sp, "parcels", "geom"));
      check ("listGeometryColumns reports parcels",
        case gcols of
          [gc] => #tableName gc = "parcels" andalso #srid gc = 4326 andalso #spatialIndexEnabled gc = 1
        | _ => false);
      check ("queryBbox finds only Bob",
        case hits of
          [r] =>
            #pkid r = 2 andalso
            (case #properties r of
               [("owner", SqliteValue.Text "Bob")] => true
             | _ => false)
        | _ => false);
      check ("queryAll returns both rows", List.length all = 2);

      (* XYM coordDim round-trip through registerGeometryColumn + listGeometryColumns *)
      Sqlite.exec (db, "CREATE TABLE tracks (id INTEGER PRIMARY KEY, geom BLOB);");
      SpatiaLite.registerGeometryColumn (sp, {
        tableName = "tracks",
        columnName = "geom",
        geometryType = 2,
        coordDim = G.XYM,
        srid = 4326,
        createRtree = false
      });
      check ("registerGeometryColumn preserves G.XYM through listGeometryColumns",
        case List.find (fn gc => #tableName gc = "tracks") (SpatiaLite.listGeometryColumns sp) of
          SOME gc => #coordDim gc = G.XYM andalso #geometryType gc = 2002
        | NONE => false);

      (* Quoted identifiers with embedded double quotes survive R-tree + queries *)
      Sqlite.exec (db, "CREATE TABLE \"my\"\"tbl\" (\"pk\"\"id\" INTEGER PRIMARY KEY, \"g\"\"col\" BLOB);");
      Sqlite.execParams (db, "INSERT INTO \"my\"\"tbl\" (\"pk\"\"id\", \"g\"\"col\") VALUES (7, ?)",
        [SqliteValue.Blob (SpatiaLite.encodeBlob Binary.LittleEndian p1)]);
      SpatiaLite.rebuildSpatialIndex (sp, {
        tableName = "my\"tbl", pkColumn = "pk\"id", geomColumn = "g\"col"
      });
      check ("quoted identifier table works in rebuildSpatialIndex + queryBbox",
        List.length (SpatiaLite.queryBbox (sp, {
          tableName = "my\"tbl", pkColumn = "pk\"id", geomColumn = "g\"col",
          bbox = {minX = ~1.0, minY = ~1.0, maxX = 1.0, maxY = 1.0}
        })) = 1);

      (* Inverted bbox rejected & GisLimits maxParts row cap enforced *)
      raises ("inverted queryBbox raises InvalidGeometry", isCode E.InvalidGeometry, fn () =>
        ignore (SpatiaLite.queryBbox (sp, {
          tableName = "parcels", pkColumn = "id", geomColumn = "geom",
          bbox = {minX = 10.0, minY = 0.0, maxX = 5.0, maxY = 10.0}
        })));
      let
        val tinyLim : GisLimits.limits = {
          maxCoords = 100, maxRings = 10, maxParts = 1, maxNestingDepth = 8,
          maxInputBytes = IntInf.fromInt 65536, maxGridCells = 100,
          maxBufferSegments = 100, maxOverlayNodes = 100
        }
        val tinySp = SpatiaLite.fromDbWithLimits tinyLim db
      in
        raises ("queryAll enforces GisLimits maxParts row cap", isCode E.LimitExceeded, fn () =>
          ignore (SpatiaLite.queryAll (tinySp, {
            tableName = "parcels", pkColumn = "id", geomColumn = "geom"
          })))
      end;

      SpatiaLite.close sp
    end

  val tests =
    Test.describe "gis-sqlite-spatialite"
      [Test.it "blob-codec-all-types-and-orders" testBlobCodecAllTypesAndOrders,
       Test.it "compressed-and-malformed-blobs" testCompressedAndMalformedBlobs,
       Test.it "rtree-and-geometry-columns" testRtreeAndGeometryColumns]
end

structure GisSpatiaLiteMain = Main (struct val name = "gis-sqlite-spatialite" val tests = GisSpatiaLiteTests.tests end)
val () = GisSpatiaLiteMain.main ()
