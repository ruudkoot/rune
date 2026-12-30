(* libraries: test/unit gis gis/io json *)
(* Unit tests for TopoJson (v1 parser/serializer, quantization, shared-arc topology builder,
   neighbors, merge, mesh) (docs/plans/lib/gis.md, M9). *)
structure GisTopoJsonTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure GJ = GeoJson
  structure TJ = TopoJson

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun polyRing pts =
    Vector.fromList (List.map G.xy pts)

  fun testSharedArcBuildNeighborsMergeMesh () =
    let
      (* Three squares in a row: [0,1]x[0,1], [1,2]x[0,1], [2,3]x[0,1] *)
      val sq0 = G.polygon {exterior = polyRing [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0), (0.0, 0.0)], holes = Vector.fromList []}
      val sq1 = G.polygon {exterior = polyRing [(1.0, 0.0), (2.0, 0.0), (2.0, 1.0), (1.0, 1.0), (1.0, 0.0)], holes = Vector.fromList []}
      val sq2 = G.polygon {exterior = polyRing [(2.0, 0.0), (3.0, 0.0), (3.0, 1.0), (2.0, 1.0), (2.0, 0.0)], holes = Vector.fromList []}
      val feats = [
        GJ.makeFeature (SOME sq0, [("id", Json.int 0)]),
        GJ.makeFeature (SOME sq1, [("id", Json.int 1)]),
        GJ.makeFeature (SOME sq2, [("id", Json.int 2)])
      ]
      val topo = TJ.fromFeatures "squares" feats
      val encoded = TJ.encode topo
      val decoded = TJ.decode encoded
      val objs =
        case List.find (fn (k, _) => k = "squares") (#objects decoded) of
          SOME (_, root as TJ.GeomObj {geom = TJ.GeometryCollection gs, ...}) => (root, gs)
        | _ => raise Fail "missing GeometryCollection"
      val (rootObj, objList) = objs
      val nbrs = TJ.neighbors (decoded, objList)
      val mergedAll = TJ.merge (decoded, objList)
      val merged01 = TJ.merge (decoded, [List.nth (objList, 0), List.nth (objList, 1)])
      val meshAll = TJ.mesh (decoded, rootObj)
      val meshInt = TJ.meshInterior (decoded, rootObj)
      val meshExt = TJ.meshExterior (decoded, rootObj)
      val gjBack = TJ.toGeoJson (decoded, "squares")
    in
      check ("shared-arc deduplication creates 6 arcs for 3 squares", Vector.length (#arcs topo) = 6);
      check ("quantized transform is present", isSome (#transform topo));
      check ("neighbors match expected adjacency", nbrs = [[1], [0, 2], [1]]);
      check ("merge all 3 squares gives area 3.0", Real.abs (GeoTopo.area mergedAll - 3.0) < 1.0e~3);
      check ("merge all 3 squares has 1 polygon", G.partCount mergedAll = 1);
      check ("merge 2 adjacent squares gives area 2.0", Real.abs (GeoTopo.area merged01 - 2.0) < 1.0e~3);
      check ("meshInterior length = 2.0 (two shared vertical edges)", Real.abs (GeoTopo.length meshInt - 2.0) < 1.0e~3);
      check ("meshExterior length = 8.0 (outer perimeter)", Real.abs (GeoTopo.length meshExt - 8.0) < 1.0e~3);
      check ("meshAll length = 10.0", Real.abs (GeoTopo.length meshAll - 10.0) < 1.0e~3);
      check ("toGeoJson preserves 3 features",
        case gjBack of GJ.FeatureCollectionObject {features, ...} => List.length features = 3 | _ => false)
    end

  fun testUnquantizedAndHolesAndNegativeArcs () =
    let
      val ext = polyRing [(0.0, 0.0), (10.0, 0.0), (10.0, 10.0), (0.0, 10.0), (0.0, 0.0)]
      val hole = polyRing [(2.0, 2.0), (2.0, 4.0), (4.0, 4.0), (4.0, 2.0), (2.0, 2.0)]
      val donut = G.polygon {exterior = ext, holes = Vector.fromList [hole]}
      val line = G.lineString (polyRing [(0.0, 5.0), (5.0, 5.0)])
      val topo = TJ.fromGeoJsonWith TJ.unquantizedBuildOptions [
        ("donut", GJ.GeomObject {geometry = donut, bbox = NONE, foreign = []}),
        ("line", GJ.GeomObject {geometry = line, bbox = NONE, foreign = []})
      ]
      val decoded = TJ.decode (TJ.encode topo)
      val donutBack =
        case TJ.toGeoJson (decoded, "donut") of
          GJ.GeomObject {geometry, ...} => geometry
        | _ => raise Fail "expected GeomObject"
      (* Hand-crafted TopoJSON v1 spec fixture with transform + negative arc index *)
      val specJson =
        "{\"type\":\"Topology\",\"transform\":{\"scale\":[1.0,1.0],\"translate\":[0.0,0.0]}," ^
        "\"objects\":{\"a\":{\"type\":\"LineString\",\"arcs\":[0]},\"b\":{\"type\":\"LineString\",\"arcs\":[-1]}}," ^
        "\"arcs\":[[[0,0],[1,1],[1,0]]]}"
      val tSpec = TJ.decode specJson
      val gB =
        case TJ.toGeoJson (tSpec, "b") of
          GJ.GeomObject {geometry, ...} => geometry
        | _ => raise Fail "expected GeomObject"
    in
      check ("unquantized topology has transform = NONE", not (isSome (#transform topo)));
      check ("donut roundtrip area = 96.0", Real.abs (GeoTopo.area donutBack - 96.0) < 1.0e~9);
      check ("negative arc index -1 reverses arc 0",
        case #geom gB of
          G.LineString cs =>
            Vector.length cs = 3
            andalso Real.abs (#x (Vector.sub (cs, 0)) - 2.0) < 1.0e~12
            andalso Real.abs (#x (Vector.sub (cs, 2))) < 1.0e~12
        | _ => false)
    end

  fun testSecurityAndErrors () =
    let
      val badArcIdx = "{\"type\":\"Topology\",\"objects\":{\"a\":{\"type\":\"LineString\",\"arcs\":[5]}},\"arcs\":[[[0,0],[1,1]]]}"
      val zeroScale = "{\"type\":\"Topology\",\"transform\":{\"scale\":[0,1],\"translate\":[0,0]},\"objects\":{},\"arcs\":[]}"
      val tinyLim : L.limits = {
        maxCoords = 2, maxRings = 4, maxParts = 4, maxNestingDepth = 8,
        maxInputBytes = IntInf.fromInt 4096, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
      }
      val manyArcPts = "{\"type\":\"Topology\",\"objects\":{},\"arcs\":[[[0,0],[1,1],[2,2]]]}"
    in
      raises ("rejects out-of-bounds arc index", isCode E.FormatError, fn () =>
        ignore (TJ.decode badArcIdx));
      raises ("rejects zero transform scale", isCode E.FormatError, fn () =>
        ignore (TJ.decode zeroScale));
      raises ("rejects arc exceeding maxCoords", isCode E.LimitExceeded, fn () =>
        ignore (TJ.decodeWith tinyLim manyArcPts))
    end

  fun testAuditRegressions () =
    let
      (* 1. 3D Z coordinate preserves XYZ dim on decode -> objectToGeoGeom *)
      val zTopo = TJ.decode
        "{\"type\":\"Topology\",\"objects\":{\"l\":{\"type\":\"LineString\",\"arcs\":[0]}},\"arcs\":[[[0,0,10],[1,1,20]]]}"
      val zGeom =
        case TJ.toGeoJson (zTopo, "l") of
          GJ.GeomObject {geometry, ...} => geometry
        | _ => raise Fail "expected GeomObject"

      (* 2. Arc-reference amplification bomb bounded by maxCoords *)
      val ampLim : L.limits = {
        maxCoords = 25, maxRings = 16, maxParts = 16, maxNestingDepth = 8,
        maxInputBytes = IntInf.fromInt 8192, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
      }
      val ampJson =
        "{\"type\":\"Topology\",\"objects\":{\"bomb\":{\"type\":\"LineString\",\"arcs\":[0,0,0,0,0,0]}}," ^
        "\"arcs\":[[[0,0],[1,0],[2,0],[3,0],[4,0]]]}"

      (* 3. Quantized transform overflow rejected *)
      val overflowJson =
        "{\"type\":\"Topology\",\"transform\":{\"scale\":[1e300,1],\"translate\":[0,0]}," ^
        "\"objects\":{},\"arcs\":[[[1e100,0]]]}"

      (* 4. Zero scale on toJson rejected *)
      val badTopo : TJ.topology = {
        transform = SOME {scale = (0.0, 1.0), translate = (0.0, 0.0)},
        arcs = Vector.fromList [],
        objects = [],
        bbox = NONE,
        foreign = []
      }

      (* 5. meshInterior when object A references arc 0 twice and object B also references arc 0 *)
      val dupArcTopo = TJ.decode (
        "{\"type\":\"Topology\",\"objects\":{\"g\":{\"type\":\"GeometryCollection\",\"geometries\":[" ^
        "{\"type\":\"MultiLineString\",\"arcs\":[[0],[0]]}," ^
        "{\"type\":\"LineString\",\"arcs\":[-1]}]}}," ^
        "\"arcs\":[[[0,0],[1,0]]]}")
      val dupRoot =
        case #objects dupArcTopo of
          [(_, r)] => r
        | _ => raise Fail "expected single object"
      val dupInt = TJ.meshInterior (dupArcTopo, dupRoot)
    in
      check ("3D TopoJSON arc preserves XYZ dim", #dim zGeom = G.XYZ);
      raises ("rejects arc-reference amplification bomb", isCode E.LimitExceeded, fn () =>
        ignore (TJ.decodeWith ampLim ampJson));
      raises ("rejects quantized coordinate overflow", isCode E.FormatError, fn () =>
        ignore (TJ.decode overflowJson));
      raises ("rejects zero transform scale on toJson", isCode E.FormatError, fn () =>
        ignore (TJ.toJson badTopo));
      check ("meshInterior detects shared arc even with duplicate self-reference",
        Real.abs (GeoTopo.length dupInt - 1.0) < 1.0e~9)
    end

  val tests =
    Test.describe "gis/io/topojson"
      [Test.it "shared-arc-build-neighbors-merge-mesh" testSharedArcBuildNeighborsMergeMesh,
       Test.it "unquantized-holes-and-negative-arcs" testUnquantizedAndHolesAndNegativeArcs,
       Test.it "security-and-errors" testSecurityAndErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GisTopoJsonMain = Main (struct val name = "gis/io/topojson" val tests = GisTopoJsonTests.tests end)
val () = GisTopoJsonMain.main ()
