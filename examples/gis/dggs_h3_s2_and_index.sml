(* Standalone Rune-only example: Uber H3 v4 hexagonal spatial aggregation,
   Google S2 region coverings, Geohash / MGRS / OLC / Slippy tiles, and
   GeoIndex planar R-tree & spherical S2 spatial joins. *)
structure DggsH3S2AndIndexExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("dggs_h3_s2_and_index failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun run () : unit =
    let
      (* 1. Uber H3 v4 hexagonal grid: polyfill, disk, compaction, edge/vertex, aggregation *)
      val sfLon = ~122.4194
      val sfLat = 37.7749
      val sfCell = H3.latLngToCell ({latDeg = sfLat, lonDeg = sfLon}, 7)
      val () = need (H3.isValidCell sfCell andalso H3.getResolution sfCell = 7,
                     "invalid H3 res-7 cell")

      val disk1 = H3.gridDisk (sfCell, 1)
      val ring1 = H3.gridRing (sfCell, 1)
      val () = need (Vector.length disk1 = 7 andalso Vector.length ring1 = 6,
                     "H3 k=1 disk/ring size mismatch")
      val n0 = Vector.sub (ring1, 0)
      val () = need (H3.gridDistance (sfCell, n0) = 1 andalso H3.areNeighborCells (sfCell, n0),
                     "H3 neighbor distance mismatch")
      val dirEdge = H3.cellsToDirectedEdge (sfCell, n0)
      val () = need (H3.isValidDirectedEdge dirEdge, "expected valid directed edge")

      val bayPoly = GeoGeom.polygon {
        exterior = Vector.fromList [
          GeoGeom.xy (~122.48, 37.73),
          GeoGeom.xy (~122.37, 37.73),
          GeoGeom.xy (~122.37, 37.82),
          GeoGeom.xy (~122.48, 37.82),
          GeoGeom.xy (~122.48, 37.73)
        ],
        holes = Vector.fromList []
      }
      val filled = H3.polygonToCells (bayPoly, 7)
      val () = need (Vector.length filled >= 5, "expected >= 5 H3 res-7 cells in SF box")

      val children8 = H3.cellToChildren (sfCell, 8)
      val compacted = H3.compactCells children8
      val () = need (Vector.length compacted = 1 andalso Vector.sub (compacted, 0) = sfCell,
                     "H3 compactCells did not collapse 7 sibling children")
      val uncompacted = H3.uncompactCells (compacted, 8)
      val () = need (Vector.length uncompacted = 7, "H3 uncompactCells mismatch")

      val dissolvedDisk = GeoValid.makeValid (H3.cellsToMultiPolygon disk1)
      val dissolvedFill = H3.cellsToMultiPolygon filled
      val () = need (GeoValid.isValid dissolvedDisk andalso
                     GeoTopo.area dissolvedDisk > 0.0 andalso
                     GeoGeom.geomTypeName dissolvedFill = "MultiPolygon" andalso
                     GeoGeom.partCount dissolvedFill >= 1,
                     "H3 dissolved polygon invalid")

      (* 2. Google S2 cell hierarchy and S2RegionCoverer *)
      val s2Leaf = S2Cell.fromLonLatDeg (sfLon, sfLat)
      val s2L12 = S2Cell.parentAt (12, s2Leaf)
      val () = need (S2Cell.level s2L12 = 12 andalso S2Cell.contains (s2L12, s2Leaf),
                     "S2 parentAt/contains mismatch")
      val baySphere = GeoSphere.fromGeoGeom bayPoly
      val coverOpts : S2Cell.coverer_options = {
        minLevel = 9, maxLevel = 13, levelMod = 1, maxCells = 12
      }
      val s2Cover = S2Cell.coverPolygon coverOpts baySphere
      val () = need (Vector.length s2Cover >= 1 andalso Vector.length s2Cover <= 12,
                     "S2RegionCoverer cell count out of bounds")
      val sfPtS2 = GeoSphere.fromLonLatDeg (sfLon, sfLat)
      val () = need (Vector.exists (fn c => S2Cell.contains (c, s2Leaf)) s2Cover,
                     "S2 covering must contain interior SF leaf cell")
      val s2Cap = GeoSphere.capFromAxisAngle (sfPtS2, 0.005)
      val capCover = S2Cell.coverCap coverOpts s2Cap
      val () = need (Vector.length capCover >= 1, "S2 coverCap returned empty")

      (* 3. Geohash, Slippy Map tiles, Open Location Code (Plus Codes), and MGRS *)
      val gh = Geohash.encode 8 (sfLon, sfLat)
      val ghNeighbors = Geohash.neighbors gh
      val ghDec = Geohash.decode gh
      val () = need (String.size gh = 8 andalso Geohash.isValid (#n ghNeighbors) andalso
                     Real.abs (#latDeg ghDec - sfLat) < 0.001,
                     "Geohash encode/decode/neighbors mismatch")
      val xyz = TileGrid.lonLatToTile 12 (sfLon, sfLat)
      val qk = TileGrid.tileToQuadkey xyz
      val () = need (TileGrid.quadkeyToTile qk = xyz, "TileGrid quadkey round-trip failed")
      val olc = TileGrid.encodeOlc 10 (sfLon, sfLat)
      val olcDec = TileGrid.decodeOlc olc
      val () = need (TileGrid.isFullOlc olc andalso Real.abs (#lonDeg olcDec - sfLon) < 0.001,
                     "OLC round-trip failed")
      val mgrs = TileGrid.encodeMgrs 5 (sfLon, sfLat)
      val mgrsDec = TileGrid.decodeMgrs mgrs
      val () = need (Real.abs (#latDeg mgrsDec - sfLat) < 0.001,
                     "MGRS round-trip failed")

      (* 4. GeoIndex planar R-tree spatial join + kNN + Hilbert/Morton + S2 sphere index *)
      val h3Entries = Vector.map (fn c => (H3.toString c, H3.cellToPolygon c)) filled
      val h3Idx = GeoIndex.bulkLoad h3Entries

      val sensorPts = Vector.fromList [
        ("sensor_civic", GeoGeom.point (GeoGeom.xy (~122.4194, 37.7749))),
        ("sensor_ferry", GeoGeom.point (GeoGeom.xy (~122.3933, 37.7955))),
        ("sensor_twin", GeoGeom.point (GeoGeom.xy (~122.4477, 37.7544))),
        ("sensor_presidio", GeoGeom.point (GeoGeom.xy (~122.4580, 37.7989)))
      ]
      val sensorIdx = GeoIndex.bulkLoad sensorPts
      val joins = GeoIndex.spatialJoin (sensorIdx, h3Idx)
      val () = need (List.length joins >= 4, "expected every sensor to join an H3 hexagon")

      val knn = GeoIndex.nearestK (sensorIdx, GeoGeom.point (GeoGeom.xy (sfLon, sfLat)), 2)
      val () = need (List.length knn = 2 andalso #1 (hd knn) = "sensor_civic",
                     "nearestK top hit should be sensor_civic")

      val hKey = GeoIndex.hilbertEncode 12 (1024, 2047)
      val () = need (GeoIndex.hilbertDecode 12 hKey = (1024, 2047), "Hilbert round-trip failed")
      val mKey = GeoIndex.mortonEncode 12 (1024, 2047)
      val () = need (GeoIndex.mortonDecode 12 mKey = (1024, 2047), "Morton round-trip failed")

      val s2Idx = GeoIndex.bulkLoadSphere (Vector.map (fn c => (S2Cell.toToken c, S2Cell.cellPolygon c)) s2Cover)
      val s2Hits = GeoIndex.querySphereCap (s2Idx, s2Cap)
      val () = need (List.length s2Hits >= 1, "expected sphere_index cap hits")
    in
      print "DGGS (H3 v4, S2, Geohash, MGRS, OLC) & Spatial Index Example\n";
      print ("  H3: sfCell=" ^ H3.toString sfCell ^
             " areaKm2=" ^ fmt2 (H3.cellAreaKm2 sfCell) ^
             " polyfillRes7=" ^ Int.toString (Vector.length filled) ^
             " compactRoundTrip=" ^ Int.toString (Vector.length uncompacted) ^ "\n");
      print ("  S2: tokenL12=" ^ S2Cell.toToken s2L12 ^
             " coverCells=" ^ Int.toString (Vector.length s2Cover) ^
             " sphereHits=" ^ Int.toString (List.length s2Hits) ^ "\n");
      print ("  Grids: geohash=" ^ gh ^ " quadkey=" ^ qk ^
             " olc=" ^ olc ^ " mgrs=" ^ mgrs ^ "\n");
      print ("  GeoIndex: spatialJoins=" ^ Int.toString (List.length joins) ^
             " nearestSensor=" ^ #1 (hd knn) ^ "\n")
    end
end

val () = DggsH3S2AndIndexExample.run ()
