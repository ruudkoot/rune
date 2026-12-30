(* libraries: test/unit gis *)
(* Unit tests for bit-exact Uber H3 v4 discrete global grid (docs/plans/lib/gis.md, M8). *)
structure GisH3Tests =
struct
  val check = Expect.that
  fun eq (lbl, got, expected) = Expect.that (lbl, got = expected)
  val raises = Expect.raises
  structure E = GisError
  structure L = GisLimits

  fun approx (a, b, eps) = Real.abs (a - b) <= eps
  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun testBitExactReferenceCells () =
    let
      val np = H3.latLngToCell ({latDeg = 90.0, lonDeg = 0.0}, 0)
      val sj = H3.latLngToCell ({latDeg = 37.3615593, lonDeg = ~122.0553238}, 5)
      val sf = H3.latLngToCell ({latDeg = 37.77667, lonDeg = ~122.41848}, 9)
      val lib = H3.latLngToCell ({latDeg = 40.689167, lonDeg = ~74.044444}, 10)
      val paris = H3.latLngToCell ({latDeg = 48.85708, lonDeg = 2.35299}, 9)
      val pent4 = H3.fromString "8009fffffffffff"
      val sfCenter = H3.cellToLatLng sf
      val sfBack = H3.latLngToCell (sfCenter, 9)
    in
      eq ("North Pole res 0", H3.toString np, "8001fffffffffff");
      check ("North Pole Word64", H3.toWord64 np = 0wx8001fffffffffff);
      eq ("San Jose res 5", H3.toString sj, "85283473fffffff");
      eq ("San Francisco res 9", H3.toString sf, "8928308280fffff");
      eq ("Statue of Liberty res 10", H3.toString lib, "8a2a1072b59ffff");
      eq ("Paris res 9", H3.toString paris, "891fb466257ffff");
      check ("SF center roundtrip", sfBack = sf);
      check ("SF metadata",
        H3.isValidCell sf
        andalso H3.getResolution sf = 9
        andalso not (H3.isPentagon sf)
        andalso H3.isResClassIII sf
        andalso not (H3.isResClassIII np)
        andalso H3.getBaseCellNumber pent4 = 4
        andalso H3.isPentagon pent4);
      raises ("invalid hex rejected", isErr E.InvalidGridCell, fn () => H3.fromString "not-h3");
      raises ("trailing non-hex rejected", isErr E.InvalidGridCell, fn () => H3.fromString "8009fffffffffffz");
      raises ("leading whitespace rejected", isErr E.InvalidGridCell, fn () => H3.fromString " 8009fffffffffff");
      raises ("invalid zero cell rejected", isErr E.InvalidGridCell, fn () => H3.fromWord64 0w0);
      raises ("invalid resolution rejected", isErr E.InvalidGridCell, fn () =>
        H3.latLngToCell ({latDeg = 0.0, lonDeg = 0.0}, 16))
    end

  fun testPentagonsBoundaryAndArea () =
    let
      val pentBaseCells = [4, 14, 24, 38, 49, 58, 63, 72, 83, 97, 107, 117]
      fun mkBaseCellWord bc =
        Word64.orb (0wx8001fffffffffff, Word64.<< (Word64.fromInt bc, 0w45))
      fun checkPent bc =
        let
          val c0 = H3.fromWord64 (mkBaseCellWord bc)
          val c5 = H3.cellToCenterChild (c0, 5)
          val c15 = H3.cellToCenterChild (c0, 15)
          val ll5 = H3.cellToLatLng c5
          val b0 = H3.cellToBoundary c0
          val b5 = H3.cellToBoundary c5
        in
          H3.isValidCell c0
          andalso H3.isPentagon c0
          andalso H3.isPentagon c5
          andalso H3.isPentagon c15
          andalso H3.latLngToCell (ll5, 5) = c5
          andalso Vector.length b0 = 5
          andalso Vector.length b5 = 5
        end
      val sf = H3.fromString "8928308280fffff"
      val bSf = H3.cellToBoundary sf
      val polySf = H3.cellToPolygon sf
      val areaHex9 = H3.cellAreaKm2 sf
      val areaRad = H3.cellAreaRad2 sf
    in
      check ("all 12 pentagons valid across resolutions", List.all checkPent pentBaseCells);
      eq ("hexagon boundary has 6 vertices", Vector.length bSf, 6);
      check ("cellToPolygon builds GeoGeom.Polygon",
        GeoGeom.geomTypeName polySf = "Polygon");
      check ("res 9 area realistic (~0.105 km2)",
        areaHex9 > 0.05 andalso areaHex9 < 0.2 andalso areaRad > 0.0)
    end

  fun testTraversalAndHierarchy () =
    let
      val sf = H3.fromString "8928308280fffff"
      val pent5 = H3.cellToCenterChild (H3.fromString "8009fffffffffff", 5)
      val d0 = H3.gridDisk (sf, 0)
      val d1 = H3.gridDisk (sf, 1)
      val d2 = H3.gridDisk (sf, 2)
      val d3 = H3.gridDisk (sf, 3)
      val pD1 = H3.gridDisk (pent5, 1)
      val pD2 = H3.gridDisk (pent5, 2)
      val pD3 = H3.gridDisk (pent5, 3)
      val r2 = H3.gridRing (sf, 2)
      val pR2 = H3.gridRing (pent5, 2)
      val dists = H3.gridDiskDistances (sf, 2)
      val target = Vector.sub (r2, 3)
      val dist = H3.gridDistance (sf, target)
      val path = H3.gridPath (sf, target)
      fun consecutiveNeighbors v i =
        if i + 1 >= Vector.length v then true
        else H3.areNeighborCells (Vector.sub (v, i), Vector.sub (v, i + 1))
             andalso consecutiveNeighbors v (i + 1)
      val par6 = H3.cellToParent (sf, 6)
      val kids7 = H3.cellToChildren (par6, 7)
      val pKids = H3.cellToChildren (pent5, 6)
      val compacted = H3.compactCells kids7
      val uncompacted = H3.uncompactCells (compacted, 7)
    in
      eq ("hex gridDisk k=0", Vector.length d0, 1);
      eq ("hex gridDisk k=1", Vector.length d1, 7);
      eq ("hex gridDisk k=2", Vector.length d2, 19);
      eq ("hex gridDisk k=3", Vector.length d3, 37);
      eq ("pent gridDisk k=1", Vector.length pD1, 6);
      eq ("pent gridDisk k=2", Vector.length pD2, 16);
      eq ("pent gridDisk k=3", Vector.length pD3, 31);
      eq ("hex gridRing k=2", Vector.length r2, 12);
      eq ("pent gridRing k=2", Vector.length pR2, 10);
      eq ("gridDistance matches ring", dist, 2);
      eq ("gridPath length matches dist+1", Vector.length path, 3);
      check ("gridPath starts/ends and steps neighbors",
        Vector.sub (path, 0) = sf
        andalso Vector.sub (path, 2) = target
        andalso consecutiveNeighbors path 0);
      check ("gridDiskDistances includes k=0..2",
        Vector.length dists = 19
        andalso Vector.exists (fn (c, k) => c = sf andalso k = 0) dists
        andalso Vector.exists (fn (c, k) => c = target andalso k = 2) dists);
      eq ("hex cellToChildren count", Vector.length kids7, 7);
      eq ("pent cellToChildren count", Vector.length pKids, 6);
      eq ("compactCells collapses full children to 1 parent", Vector.length compacted, 1);
      eq ("compactCells result equals parent", Vector.sub (compacted, 0), par6);
      eq ("uncompactCells restores 7 children", Vector.length uncompacted, 7)
    end

  fun testPolygonEdgesAndVertices () =
    let
      val sf = H3.fromString "8928308280fffff"
      val c = H3.cellToLatLng sf
      val d = 0.015
      val rectPoly =
        GeoGeom.withSrid (SOME 4326) (GeoGeom.polygon {
          exterior = Vector.fromList [
            GeoGeom.xy (#lonDeg c - d, #latDeg c - d),
            GeoGeom.xy (#lonDeg c + d, #latDeg c - d),
            GeoGeom.xy (#lonDeg c + d, #latDeg c + d),
            GeoGeom.xy (#lonDeg c - d, #latDeg c + d),
            GeoGeom.xy (#lonDeg c - d, #latDeg c - d)
          ],
          holes = Vector.fromList []
        })
      val filled = H3.polygonToCells (rectPoly, 9)
      val multi = H3.cellsToMultiPolygon filled
      val largeBoxPoly = Wkt.fromString "POLYGON ((-10 -10, 10 -10, 10 10, -10 10, -10 -10))"
      val tinyLimits : L.limits = {
        maxCoords = #maxCoords L.defaults,
        maxRings = #maxRings L.defaults,
        maxParts = #maxParts L.defaults,
        maxNestingDepth = #maxNestingDepth L.defaults,
        maxInputBytes = #maxInputBytes L.defaults,
        maxGridCells = 2,
        maxBufferSegments = #maxBufferSegments L.defaults,
        maxOverlayNodes = #maxOverlayNodes L.defaults
      }
      val edges = H3.originToDirectedEdges sf
      val e0 = Vector.sub (edges, 0)
      val (orig0, dest0) = H3.directedEdgeToCells e0
      val eByPair = H3.cellsToDirectedEdge (orig0, dest0)
      val eBound = H3.directedEdgeToBoundary e0
      val verts = H3.cellToVertexes sf
      val v0 = Vector.sub (verts, 0)
      val vLl = H3.vertexToLatLng v0
      val pent5 = H3.cellToCenterChild (H3.fromString "8009fffffffffff", 5)
      val pentEdges = H3.originToDirectedEdges pent5
      val pentVerts = H3.cellToVertexes pent5
    in
      check ("polygonToCells finds sf center and more",
        Vector.length filled >= 5
        andalso Vector.exists (fn x => x = sf) filled);
      check ("cellsToMultiPolygon returns MultiPolygon",
        GeoGeom.geomTypeName multi = "MultiPolygon");
      raises ("polygonToCellsWith respects maxGridCells", isErr E.LimitExceeded, fn () =>
        H3.polygonToCellsWith tinyLimits (rectPoly, 9));
      raises ("polygonToCells bounds 20x20 deg at res 9 without OOM", isErr E.LimitExceeded, fn () =>
        H3.polygonToCells (largeBoxPoly, 9));
      raises ("polygonToCells bounds 20x20 deg at res 12 without OOM", isErr E.LimitExceeded, fn () =>
        H3.polygonToCells (largeBoxPoly, 12));
      eq ("hex originToDirectedEdges has 6 edges", Vector.length edges, 6);
      eq ("pent originToDirectedEdges has 5 edges", Vector.length pentEdges, 5);
      check ("directedEdge consistency",
        H3.isValidDirectedEdge e0
        andalso orig0 = sf
        andalso H3.getDirectedEdgeOrigin e0 = orig0
        andalso H3.getDirectedEdgeDestination e0 = dest0
        andalso H3.areNeighborCells (orig0, dest0)
        andalso eByPair = e0
        andalso Vector.length eBound >= 2);
      eq ("hex cellToVertexes has 6 vertices", Vector.length verts, 6);
      eq ("pent cellToVertexes has 5 vertices", Vector.length pentVerts, 5);
      check ("vertex validity and coords",
        H3.isValidVertex v0
        andalso H3.cellToVertex (sf, 0) = v0
        andalso approx (#latDeg vLl, #latDeg c, 0.05)
        andalso approx (#lonDeg vLl, #lonDeg c, 0.05));
      raises ("cellsToDirectedEdge rejects non-neighbors", isErr E.InvalidGridCell, fn () =>
        H3.cellsToDirectedEdge (sf, sf))
    end

  fun testLimitsFineResAndAntimeridianRegressions () =
    let
      val np0 = H3.fromString "8001fffffffffff"
      val sf = H3.fromString "8928308280fffff"
      val fullRes0 = H3.gridDisk (np0, 100)
      val sf14 = H3.latLngToCell ({latDeg = 37.77667, lonDeg = ~122.41848}, 14)
      val disk14 = H3.gridDisk (sf14, 1)
      val mp14 = H3.cellsToMultiPolygon disk14
      val antiCell = H3.latLngToCell ({latDeg = 0.0, lonDeg = 180.0}, 5)
      val antiDisk = H3.gridDisk (antiCell, 1)
      val mpAnti = H3.cellsToMultiPolygon antiDisk
    in
      raises ("gridDisk with huge k enforces maxGridCells in O(1)",
        isErr E.LimitExceeded, fn () => H3.gridDisk (sf, 1000000));
      raises ("cellToChildren res 0 -> 15 enforces maxGridCells in O(1)",
        isErr E.LimitExceeded, fn () => H3.cellToChildren (np0, 15));
      raises ("pentagon invalid digit 1 cell index rejected",
        isErr E.InvalidGridCell, fn () => H3.fromWord64 0wx81087ffffffffff);
      eq ("res 0 gridDisk k=100 returns all 122 base cells", Vector.length fullRes0, 122);
      check ("cellsToMultiPolygon succeeds at fine resolution 14 without vertex collapse",
        GeoGeom.geomTypeName mp14 = "MultiPolygon" andalso GeoGeom.partCount mp14 = 1);
      check ("cellsToMultiPolygon succeeds across antimeridian +-180",
        GeoGeom.geomTypeName mpAnti = "MultiPolygon" andalso GeoGeom.partCount mpAnti >= 1)
    end

  val tests =
    Test.describe "gis/h3"
      [Test.it "bit-exact-reference-cells" testBitExactReferenceCells,
       Test.it "pentagons-boundary-and-area" testPentagonsBoundaryAndArea,
       Test.it "traversal-and-hierarchy" testTraversalAndHierarchy,
       Test.it "polygon-edges-and-vertices" testPolygonEdgesAndVertices,
       Test.it "limits-fine-res-and-antimeridian-regressions" testLimitsFineResAndAntimeridianRegressions]
end

structure GisH3Main = Main (struct val name = "gis/h3" val tests = GisH3Tests.tests end)
val () = GisH3Main.main ()
