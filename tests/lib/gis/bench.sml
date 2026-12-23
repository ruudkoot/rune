(* libraries: test/unit collections geom2d math/float graph net/addr io gis gis/io gis/sqlite gis/raster gis/geoip gis/network *)
(* M20 scale benchmark suite for lib/gis/*:
   1. 100,000 points GeoIndex R-tree bulk-load + 1,000 box & kNN queries
   2. 100,000 points H3.latLngToCell (res 9) & S2Cell.fromLonLatDeg
   3. 100,000 points Proj.transform (WGS84 -> WebMercator & UTM 32N)
   4. 10,000-vertex polygon GeoOverlay.intersection & GeoPrepared.contains (10k queries)
   5. Streaming GeoJson (NDJSON & GeoJSONSeq), Osm PBF, and FlatGeobuf throughput
   6. O(1) windowed COG GeoTiff.readWindowBbox on a multi-tile COG
   7. 100,000 Mmdb.lookup queries
   8. 10,000-edge GeoNetwork GeoRoute A* + GeoIsochrone + GeoMapMatch HMM Viterbi

   Default invocation (no --bench argument) runs fast (< 2s) smoke assertions
   under Test.describe "gis/bench" + Main so `make test-lib` stays fast.
   Passing `--bench` runs full -O2 scale workloads suitable for `bin/runevm --count`. *)
structure GisBench =
struct
  val check = Expect.that
  structure G = GeoGeom

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun mbPerSec (bytes : int, ms : real) : real =
    if ms > 0.001 then (Real.fromInt bytes / 1048576.0) / (ms / 1000.0) else 0.0

  fun printMdHeader () : unit = (
    print "GIS M20 Scale Benchmark Suite\n\n";
    print ("| " ^ padR (42, "Workload") ^ " | " ^ padR (22, "Scale") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (24, "Throughput") ^ " | "
           ^ "Details |\n");
    print ("|" ^ CharVector.tabulate (44, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (24, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (25, fn _ => #"-") ^ ":"
           ^ "|---------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (42, workload) ^ " | " ^ padR (22, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (24, throughput) ^ " | "
           ^ details ^ " |\n")

  (* ---- Deterministic data generators ---- *)

  fun makePointCoords (n : int) : (real * real) vector =
    Vector.tabulate (n, fn i =>
      let
        val lon = ~10.0 + Real.fromInt ((i * 7919) mod 20000) * 0.001
        val lat = 40.0 + Real.fromInt ((i * 6271) mod 20000) * 0.001
      in
        (lon, lat)
      end)

  (* Closed CCW polygon with `nVerts` total coordinates (`nVerts >= 4`) *)
  fun makeCirclePolygon (cx : real, cy : real, radius : real, nVerts : int) : G.t =
    let
      val sides = Int.max (3, nVerts - 1)
      val ring = Vector.tabulate (sides + 1, fn i =>
        let
          val k = if i = sides then 0 else i
          val ang = 2.0 * Math.pi * Real.fromInt k / Real.fromInt sides
          val r = radius * (1.0 + 0.05 * Math.sin (Real.fromInt (k * 7)))
        in
          G.xy (cx + r * Math.cos ang, cy + r * Math.sin ang)
        end)
    in
      G.polygon {exterior = ring, holes = Vector.fromList []}
    end

  fun makeGridNetwork (rows : int, cols : int) : GeoNetwork.t =
    let
      val step = 0.001
      val attrs = GeoNetwork.defaultEdgeAttrs
      fun mkSeg (c1, r1, c2, r2) =
        (G.lineString (Vector.fromList [
           G.xy (Real.fromInt c1 * step, Real.fromInt r1 * step),
           G.xy (Real.fromInt c2 * step, Real.fromInt r2 * step)
         ]), attrs)
      fun buildH (r, c, acc) =
        if r >= rows then acc
        else if c >= cols - 1 then buildH (r + 1, 0, acc)
        else buildH (r, c + 1, mkSeg (c, r, c + 1, r) :: acc)
      fun buildV (r, c, acc) =
        if r >= rows - 1 then acc
        else if c >= cols then buildV (r + 1, 0, acc)
        else buildV (r, c + 1, mkSeg (c, r, c, r + 1) :: acc)
      val segs = buildH (0, 0, buildV (0, 0, []))
      val opts : GeoNetwork.build_options = {
        profile = GeoNetwork.Drive,
        defaultSpeedKmh = 50.0,
        splitAtIntersections = false,
        maxSpeedClampKmh = 130.0
      }
    in
      GeoNetwork.fromGeomsWith opts segs
    end

  fun makeMmdbDb (nPrefixes : int) : Mmdb.t =
    let
      val entries = List.tabulate (nPrefixes, fn i =>
        let
          val b1 = 10 + (i div 256) mod 200
          val b2 = i mod 256
          val pfxStr = Int.toString b1 ^ "." ^ Int.toString b2 ^ ".0.0/16"
          val pfx = Option.valOf (IpPrefix.fromString pfxStr)
          val v = Mmdb.Map [
            ("city", Mmdb.Utf8String ("City" ^ Int.toString i)),
            ("id", Mmdb.Uint32 (Word32.fromInt i))
          ]
        in
          (pfx, v)
        end)
      val spec : Mmdb.metadata_spec = {
        ipVersion = 4,
        recordSize = SOME 24,
        databaseType = "Bench-City",
        languages = ["en"],
        description = [("en", "GIS M20 benchmark MMDB")],
        buildEpoch = SOME (Word64.fromInt 1700000000)
      }
    in
      Mmdb.build (spec, entries)
    end

  fun makeLookupIps (n : int) : IpAddr.t vector =
    Vector.tabulate (n, fn i =>
      let
        val idx = (i * 17) mod 1024
        val b1 = Word8.fromInt (10 + (idx div 256) mod 200)
        val b2 = Word8.fromInt (idx mod 256)
        val b3 = Word8.fromInt ((i * 31) mod 256)
        val b4 = Word8.fromInt ((i * 13 + 1) mod 255)
      in
        IpAddr.v4 (b1, b2, b3, b4)
      end)

  fun makeMultiTileCog (side : int) : Word8Vector.vector * GeoGeom.bbox =
    let
      val gt = GeoRaster.northUpGeotransform {
        originX = 0.0, originY = Real.fromInt side,
        pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      val r = GeoRaster.tabulate {
        width = side, height = side, bandCount = 1, bandType = GeoRaster.U8,
        geotransform = gt, crs = SOME Crs.wgs84, noData = NONE
      } (fn (_, x, y) => Real.fromInt ((x * 3 + y * 5) mod 251))
      val bytes = GeoTiff.writeCog r
      val box : GeoGeom.bbox = {
        minX = 4.0,
        minY = 4.0,
        maxX = Real.fromInt (side div 4),
        maxY = Real.fromInt (side div 4)
      }
    in
      (bytes, box)
    end

  (* ---- Fast smoke unit test (< 2s) ---- *)

  fun testSmoke () : unit =
    let
      (* 1. GeoIndex *)
      val pts = makePointCoords 200
      val entries = Vector.mapi (fn (i, (x, y)) => (i, G.point (G.xy (x, y)))) pts
      val idx = GeoIndex.bulkLoad entries
      val boxHits = GeoIndex.queryBox (idx, {minX = ~5.0, minY = 45.0, maxX = 5.0, maxY = 55.0})
      val knnHits = GeoIndex.nearestK (idx, G.point (G.xy (0.0, 50.0)), 5)

      (* 2. H3 & S2Cell *)
      val h3c = H3.latLngToCell ({latDeg = 37.7767, lonDeg = ~122.4185}, 9)
      val s2c = S2Cell.fromLonLatDeg (~122.4185, 37.7767)

      (* 3. Proj *)
      val trMerc = Proj.create (Crs.wgs84, Crs.webMercator)
      val trUtm = Proj.create (Crs.wgs84, Crs.utmWgs84 (32, true))
      val cs = Vector.map (fn (x, y) => G.xy (x, y)) pts
      val mercOut = Proj.transform trMerc cs
      val utmOut = Proj.transform trUtm cs

      (* 4. GeoOverlay & GeoPrepared *)
      val pA = makeCirclePolygon (0.0, 0.0, 10.0, 64)
      val pB = makeCirclePolygon (5.0, 0.0, 10.0, 64)
      val pInt = GeoOverlay.intersection (pA, pB)
      val prep = GeoPrepared.prepare pA
      val inHit = GeoPrepared.contains (prep, G.point (G.xy (0.0, 0.0)))

      (* 5. GeoJson / Osm / FlatGeobuf streaming *)
      val gjFeats = List.tabulate (20, fn i =>
        GeoJson.fromGeoGeomFeature {
          id = SOME (Int.toString i),
          geometry = SOME (G.point (G.xy (Real.fromInt i * 0.1, 1.0))),
          props = [("kind", "station")]
        })
      val ndBytes = Byte.stringToBytes (GeoJson.encodeNdjson gjFeats)
      val seqBytes = Byte.stringToBytes (GeoJson.encodeSeq gjFeats)
      val ndCnt = GeoJson.foldStreamFeatures {format = GeoJson.Ndjson, options = GeoJson.defaultOptions}
        (ByteSource.fromBytes ndBytes) (fn (_, c) => c + 1) 0
      val seqCnt = GeoJson.foldStreamFeatures {format = GeoJson.GeoJsonSeq, options = GeoJson.defaultOptions}
        (ByteSource.fromBytes seqBytes) (fn (_, c) => c + 1) 0
      val osmNodes = List.tabulate (20, fn i =>
        {id = IntInf.fromInt (i + 1), lat = 52.0 + Real.fromInt i * 0.001,
         lon = 4.0, tags = [("name", "N")], info = NONE} : Osm.node)
      val pbfBytes = Osm.encodePbf {header = NONE, nodes = osmNodes, ways = [], relations = [], changesets = []}
      val pbfCnt = Osm.foldElements {format = Osm.Pbf, options = Osm.defaultReadOptions}
        (ByteSource.fromBytes pbfBytes) (fn (_, c) => c + 1) 0
      val fgbFeats : FlatGeobuf.feature list = List.tabulate (20, fn i =>
        {geometry = SOME (G.point (G.xy (Real.fromInt i * 0.1, 2.0))),
         properties = [("id", FlatGeobuf.PropInt (Int32.fromInt i))]})
      val fgbBytes = FlatGeobuf.encode FlatGeobuf.defaultWriteOptions fgbFeats
      val fgbRdr = FlatGeobuf.openReader FlatGeobuf.defaultReadOptions (ByteSource.fromBytes fgbBytes)
      val fgbCnt = List.length (FlatGeobuf.readAllFeatures fgbRdr)
      val () = FlatGeobuf.closeReader fgbRdr

      (* 6. COG windowed read *)
      val (cogBytes, cogBox) = makeMultiTileCog 64
      val cogRdr = GeoTiff.openReaderFromSource GeoRaster.defaultLimits (ByteSource.fromBytes cogBytes)
      val cogWin = GeoTiff.readWindowBbox (cogRdr, cogBox)
      val () = GeoTiff.closeReader cogRdr

      (* 7. MMDB lookup *)
      val db = makeMmdbDb 32
      val ips = makeLookupIps 32
      val mmdbHit = Mmdb.lookup (db, Vector.sub (ips, 0))

      (* 8. GeoNetwork + GeoRoute + GeoIsochrone + GeoMapMatch *)
      val net = makeGridNetwork (5, 5)
      val rt = GeoRoute.routeNodes net GeoRoute.defaultOptions (0, GeoNetwork.nodeCount net - 1)
      val iso = GeoIsochrone.isochroneNodes net GeoIsochrone.defaultOptions 0 [60.0]
      val mm = GeoMapMatch.matchCoords net GeoMapMatch.defaultOptions
        (Vector.fromList [G.xy (0.0005, 0.0001), G.xy (0.0015, 0.0001), G.xy (0.0025, 0.0001)])
    in
      check ("GeoIndex 200-pt smoke bulkLoad + queries",
        GeoIndex.size idx = 200 andalso List.length knnHits = 5 andalso List.length boxHits >= 0);
      check ("H3 & S2Cell smoke",
        H3.isValidCell h3c andalso S2Cell.isValid s2c);
      check ("Proj smoke WGS84 -> WebMercator & UTM",
        Vector.length mercOut = 200 andalso Vector.length utmOut = 200);
      check ("GeoOverlay & GeoPrepared smoke",
        GeoTopo.area pInt > 10.0 andalso inHit);
      check ("GeoJson/Osm/FlatGeobuf streaming smoke",
        ndCnt = 20 andalso seqCnt = 20 andalso pbfCnt = 20 andalso fgbCnt = 20);
      check ("COG readWindowBbox smoke",
        GeoRaster.width cogWin > 0 andalso GeoRaster.height cogWin > 0);
      check ("Mmdb lookup smoke",
        isSome mmdbHit);
      check ("GeoNetwork A*/isochrone/map-match smoke",
        GeoNetwork.edgeCount net = 80
        andalso isSome rt
        andalso List.length iso = 1
        andalso List.length (#segments mm) = 1)
    end

  val tests =
    Test.describe "gis/bench"
      [Test.it "scale-smoke" testSmoke]

  (* ---- Full -O2 scale benchmarks (--bench) ---- *)

  fun benchSpatialIndex () : real =
    let
      val nPts = 100000
      val nQueries = 1000
      val pts = makePointCoords nPts
      val entries = Vector.mapi (fn (i, (x, y)) => (i, G.point (G.xy (x, y)))) pts
      val (idx, loadMs) = timeMs (fn () => GeoIndex.bulkLoad entries)
      val boxes = Vector.tabulate (nQueries, fn i =>
        let
          val (x, y) = Vector.sub (pts, (i * 97) mod nPts)
        in
          {minX = x - 0.15, minY = y - 0.15, maxX = x + 0.15, maxY = y + 0.15}
        end)
      val (boxHits, boxMs) = timeMs (fn () =>
        Vector.foldl (fn (b, acc) => acc + List.length (GeoIndex.queryBox (idx, b))) 0 boxes)
      val qPts = Vector.tabulate (nQueries, fn i =>
        let val (x, y) = Vector.sub (pts, (i * 89) mod nPts)
        in G.point (G.xy (x + 0.01, y - 0.01)) end)
      val (knnHits, knnMs) = timeMs (fn () =>
        Vector.foldl (fn (q, acc) => acc + List.length (GeoIndex.nearestK (idx, q, 5))) 0 qPts)
    in
      printMdRow ("GeoIndex.bulkLoad (STR R-tree)", "100,000 points", loadMs,
                  fmt 0 (ratePerSec (Real.fromInt nPts, loadMs)) ^ " pts/s",
                  "size=" ^ Int.toString (GeoIndex.size idx));
      printMdRow ("GeoIndex.queryBox", "1,000 box queries", boxMs,
                  fmt 0 (ratePerSec (Real.fromInt nQueries, boxMs)) ^ " q/s",
                  "total hits=" ^ Int.toString boxHits);
      printMdRow ("GeoIndex.nearestK (k=5)", "1,000 kNN queries", knnMs,
                  fmt 0 (ratePerSec (Real.fromInt nQueries, knnMs)) ^ " q/s",
                  "total hits=" ^ Int.toString knnHits);
      loadMs + boxMs + knnMs
    end

  fun benchDggs () : real =
    let
      val nPts = 100000
      val pts = makePointCoords nPts
      val h3Inputs = Vector.map (fn (lon, lat) => {latDeg = lat, lonDeg = lon}) pts
      val (h3Acc, h3Ms) = timeMs (fn () =>
        Vector.foldl (fn (ll, acc) =>
          Word64.xorb (acc, H3.toWord64 (H3.latLngToCell (ll, 9)))) 0w0 h3Inputs)
      val (s2Acc, s2Ms) = timeMs (fn () =>
        Vector.foldl (fn ((lon, lat), acc) =>
          Word64.xorb (acc, S2Cell.id (S2Cell.fromLonLatDeg (lon, lat)))) 0w0 pts)
    in
      printMdRow ("H3.latLngToCell (res 9)", "100,000 points", h3Ms,
                  fmt 0 (ratePerSec (Real.fromInt nPts, h3Ms)) ^ " cells/s",
                  "xor=0x" ^ Word64.toString h3Acc);
      printMdRow ("S2Cell.fromLonLatDeg (lvl 30)", "100,000 points", s2Ms,
                  fmt 0 (ratePerSec (Real.fromInt nPts, s2Ms)) ^ " cells/s",
                  "xor=0x" ^ Word64.toString s2Acc);
      h3Ms + s2Ms
    end

  fun benchProj () : real =
    let
      val nPts = 100000
      val pts = makePointCoords nPts
      val coords = Vector.map (fn (lon, lat) => G.xy (lon, lat)) pts
      val trMerc = Proj.create (Crs.wgs84, Crs.webMercator)
      val trUtm = Proj.create (Crs.wgs84, Crs.utmWgs84 (32, true))
      val (mercOut, mercMs) = timeMs (fn () => Proj.transform trMerc coords)
      val (utmOut, utmMs) = timeMs (fn () => Proj.transform trUtm coords)
    in
      printMdRow ("Proj.transform (WGS84 -> EPSG:3857)", "100,000 points", mercMs,
                  fmt 0 (ratePerSec (Real.fromInt nPts, mercMs)) ^ " pts/s",
                  "out=" ^ Int.toString (Vector.length mercOut));
      printMdRow ("Proj.transform (WGS84 -> UTM 32N)", "100,000 points", utmMs,
                  fmt 0 (ratePerSec (Real.fromInt nPts, utmMs)) ^ " pts/s",
                  "out=" ^ Int.toString (Vector.length utmOut));
      mercMs + utmMs
    end

  fun benchOverlayAndPrepared () : real =
    let
      val nVerts = 10000
      val nQueries = 10000
      val polyA = makeCirclePolygon (0.0, 0.0, 100.0, nVerts)
      val polyB = makeCirclePolygon (60.0, 0.0, 100.0, nVerts)
      val (interG, interMs) = timeMs (fn () => GeoOverlay.intersection (polyA, polyB))
      val (prep, prepMs) = timeMs (fn () => GeoPrepared.prepare polyA)
      val qPts = Vector.tabulate (nQueries, fn i =>
        let
          val x = ~120.0 + Real.fromInt ((i * 73) mod 240)
          val y = ~120.0 + Real.fromInt ((i * 131) mod 240)
        in
          G.point (G.xy (x, y))
        end)
      val (hits, qryMs) = timeMs (fn () =>
        Vector.foldl (fn (pt, acc) =>
          if GeoPrepared.contains (prep, pt) then acc + 1 else acc) 0 qPts)
    in
      printMdRow ("GeoOverlay.intersection (2x 10k-vtx)", "10,000 vertices", interMs,
                  fmt 0 (ratePerSec (Real.fromInt nVerts, interMs)) ^ " vtx/s",
                  "area=" ^ fmt 1 (GeoTopo.area interG));
      printMdRow ("GeoPrepared.prepare (10k-vtx poly)", "10,000 vertices", prepMs,
                  fmt 0 (ratePerSec (Real.fromInt nVerts, prepMs)) ^ " vtx/s",
                  "indexed");
      printMdRow ("GeoPrepared.contains (10k queries)", "10,000 queries", qryMs,
                  fmt 0 (ratePerSec (Real.fromInt nQueries, qryMs)) ^ " q/s",
                  "inside=" ^ Int.toString hits);
      interMs + prepMs + qryMs
    end

  fun benchIoStreaming () : real =
    let
      val nFeats = 10000
      val gjFeats = List.tabulate (nFeats, fn i =>
        GeoJson.fromGeoGeomFeature {
          id = SOME (Int.toString i),
          geometry = SOME (G.point (G.xy (~10.0 + Real.fromInt (i mod 200) * 0.1,
                                          40.0 + Real.fromInt (i div 200) * 0.1))),
          props = [("kind", "station")]
        })
      val ndBytes = Byte.stringToBytes (GeoJson.encodeNdjson gjFeats)
      val seqBytes = Byte.stringToBytes (GeoJson.encodeSeq gjFeats)
      val (ndCnt, ndMs) = timeMs (fn () =>
        GeoJson.foldStreamFeatures
          {format = GeoJson.Ndjson, options = GeoJson.defaultOptions}
          (ByteSource.fromBytes ndBytes) (fn (_, c) => c + 1) 0)
      val (seqCnt, seqMs) = timeMs (fn () =>
        GeoJson.foldStreamFeatures
          {format = GeoJson.GeoJsonSeq, options = GeoJson.defaultOptions}
          (ByteSource.fromBytes seqBytes) (fn (_, c) => c + 1) 0)

      val osmNodes = List.tabulate (nFeats, fn i =>
        {id = IntInf.fromInt (i * 13 + 1),
         lat = 40.0 + Real.fromInt ((i * 6271) mod 20000) * 0.0005,
         lon = ~10.0 + Real.fromInt ((i * 7919) mod 20000) * 0.0005,
         tags = [("highway", "bus_stop"), ("ref", "STOP-" ^ Int.toString i)],
         info = NONE} : Osm.node)
      val pbfBytes = Osm.encodePbf {
        header = NONE, nodes = osmNodes, ways = [], relations = [], changesets = []
      }
      val (pbfCnt, pbfMs) = timeMs (fn () =>
        Osm.foldElements
          {format = Osm.Pbf, options = Osm.defaultReadOptions}
          (ByteSource.fromBytes pbfBytes) (fn (_, c) => c + 1) 0)

      val fgbFeats : FlatGeobuf.feature list = List.tabulate (nFeats, fn i =>
        {geometry = SOME (G.point (G.xy (~10.0 + Real.fromInt (i mod 200) * 0.1,
                                         40.0 + Real.fromInt (i div 200) * 0.1))),
         properties = [("id", FlatGeobuf.PropInt (Int32.fromInt i)),
                       ("kind", FlatGeobuf.PropString "station")]})
      val fgbBytes = FlatGeobuf.encode FlatGeobuf.defaultWriteOptions fgbFeats
      val (fgbCnt, fgbMs) = timeMs (fn () =>
        let
          val r = FlatGeobuf.openReader FlatGeobuf.defaultReadOptions (ByteSource.fromBytes fgbBytes)
          val fs = FlatGeobuf.readAllFeatures r
          val () = FlatGeobuf.closeReader r
        in
          List.length fs
        end)
    in
      printMdRow ("GeoJson.foldStream (NDJSON)", Int.toString nFeats ^ " features", ndMs,
                  fmt 0 (ratePerSec (Real.fromInt ndCnt, ndMs)) ^ " f/s ("
                  ^ fmt 2 (mbPerSec (Word8Vector.length ndBytes, ndMs)) ^ " MB/s)",
                  "bytes=" ^ Int.toString (Word8Vector.length ndBytes));
      printMdRow ("GeoJson.foldStream (GeoJSONSeq)", Int.toString nFeats ^ " features", seqMs,
                  fmt 0 (ratePerSec (Real.fromInt seqCnt, seqMs)) ^ " f/s ("
                  ^ fmt 2 (mbPerSec (Word8Vector.length seqBytes, seqMs)) ^ " MB/s)",
                  "bytes=" ^ Int.toString (Word8Vector.length seqBytes));
      printMdRow ("Osm.foldElements (PBF)", Int.toString nFeats ^ " nodes", pbfMs,
                  fmt 0 (ratePerSec (Real.fromInt pbfCnt, pbfMs)) ^ " f/s ("
                  ^ fmt 2 (mbPerSec (Word8Vector.length pbfBytes, pbfMs)) ^ " MB/s)",
                  "bytes=" ^ Int.toString (Word8Vector.length pbfBytes));
      printMdRow ("FlatGeobuf.readAllFeatures", Int.toString nFeats ^ " features", fgbMs,
                  fmt 0 (ratePerSec (Real.fromInt fgbCnt, fgbMs)) ^ " f/s ("
                  ^ fmt 2 (mbPerSec (Word8Vector.length fgbBytes, fgbMs)) ^ " MB/s)",
                  "bytes=" ^ Int.toString (Word8Vector.length fgbBytes));
      ndMs + seqMs + pbfMs + fgbMs
    end

  fun benchCogWindowed () : real =
    let
      val (cogBytes, box) = makeMultiTileCog 1024
      val nReads = 200
      val (rdr, openMs) = timeMs (fn () =>
        GeoTiff.openReaderFromSource GeoRaster.defaultLimits (ByteSource.fromBytes cogBytes))
      val (pxSum, winMs) = timeMs (fn () =>
        let
          fun loop (0, acc) = acc
            | loop (k, acc) =
                let
                  val sub = GeoTiff.readWindowBbox (rdr, box)
                in
                  loop (k - 1, acc + GeoRaster.width sub * GeoRaster.height sub)
                end
        in
          loop (nReads, 0)
        end)
      val () = GeoTiff.closeReader rdr
    in
      printMdRow ("GeoTiff.readWindowBbox (1024x1024 COG)", Int.toString nReads ^ " tile windows", winMs,
                  fmt 0 (ratePerSec (Real.fromInt nReads, winMs)) ^ " win/s",
                  "open=" ^ fmt 1 openMs ^ "ms, px=" ^ Int.toString pxSum);
      openMs + winMs
    end

  fun benchMmdb () : real =
    let
      val nLookups = 100000
      val db = makeMmdbDb 1024
      val ips = makeLookupIps nLookups
      val (hits, ms) = timeMs (fn () =>
        Vector.foldl (fn (ip, acc) =>
          case Mmdb.lookup (db, ip) of
            SOME _ => acc + 1
          | NONE => acc) 0 ips)
    in
      printMdRow ("Mmdb.lookup (1024-prefix IPv4 DB)", "100,000 lookups", ms,
                  fmt 0 (ratePerSec (Real.fromInt nLookups, ms)) ^ " q/s",
                  "hits=" ^ Int.toString hits);
      ms
    end

  fun benchNetwork () : real =
    let
      (* 51x51 grid => 5,100 undirected segments => 10,200 directed edges *)
      val (net, buildMs) = timeMs (fn () => makeGridNetwork (51, 51))
      val nEdges = GeoNetwork.edgeCount net
      val nNodes = GeoNetwork.nodeCount net
      val (rtOpt, routeMs) = timeMs (fn () =>
        let
          fun run (0, last) = last
            | run (k, _) =
                let val dst = nNodes - 1 - (k mod 10)
                in run (k - 1, GeoRoute.routeNodes net GeoRoute.defaultOptions (0, dst)) end
        in
          run (10, NONE)
        end)
      val centerNode = 25 * 51 + 25
      val (isoBands, isoMs) = timeMs (fn () =>
        GeoIsochrone.isochroneNodes net GeoIsochrone.defaultOptions centerNode [45.0, 90.0])
      val trace = Vector.tabulate (40, fn i =>
        let
          val x = Real.fromInt i * 0.001 + 0.0002
          val y = 0.025 + (if i mod 2 = 0 then 0.00004 else ~0.00004)
        in
          G.xy (x, y)
        end)
      val (mmRes, mmMs) = timeMs (fn () =>
        GeoMapMatch.matchCoords net GeoMapMatch.defaultOptions trace)
      val rtDist = case rtOpt of SOME r => #distanceMeters r | NONE => 0.0
    in
      printMdRow ("GeoNetwork.fromGeoms (51x51 grid)", Int.toString nEdges ^ " edges", buildMs,
                  fmt 0 (ratePerSec (Real.fromInt nEdges, buildMs)) ^ " edges/s",
                  "nodes=" ^ Int.toString nNodes);
      printMdRow ("GeoRoute.routeNodes (A*, 10 runs)", Int.toString nEdges ^ " edges", routeMs,
                  fmt 1 (ratePerSec (10.0, routeMs)) ^ " routes/s",
                  "dist=" ^ fmt 0 rtDist ^ "m");
      printMdRow ("GeoIsochrone.isochroneNodes (2 bands)", Int.toString nEdges ^ " edges", isoMs,
                  fmt 1 (ratePerSec (2.0, isoMs)) ^ " bands/s",
                  "bands=" ^ Int.toString (List.length isoBands));
      printMdRow ("GeoMapMatch.matchCoords (HMM, 40 pts)", Int.toString nEdges ^ " edges", mmMs,
                  fmt 0 (ratePerSec (40.0, mmMs)) ^ " pts/s",
                  "segs=" ^ Int.toString (List.length (#segments mmRes)));
      buildMs + routeMs + isoMs + mmMs
    end

  fun runBench (_ : string list) : unit =
    let
      val () = printMdHeader ()
      val t1 = benchSpatialIndex ()
      val t2 = benchDggs ()
      val t3 = benchProj ()
      val t4 = benchOverlayAndPrepared ()
      val t5 = benchIoStreaming ()
      val t6 = benchCogWindowed ()
      val t7 = benchMmdb ()
      val t8 = benchNetwork ()
      val total = t1 + t2 + t3 + t4 + t5 + t6 + t7 + t8
    in
      printMdRow ("TOTAL", "GIS M20 suite", total, "-", "all 8 workloads complete")
    end
end

structure GisBenchMain =
  Main (struct val name = "gis/bench" val tests = GisBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then GisBench.runBench args
    else GisBenchMain.main ()
  end
