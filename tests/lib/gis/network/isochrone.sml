(* libraries: test/unit graph geom2d gis gis/network *)
(* Unit tests for GeoIsochrone (bounded Dijkstra edge-interpolation, valid
   nested GeoGeom.Polygon bands strictly enclosing reachable nodes)
   (docs/plans/lib/gis.md, M16). *)
structure GisIsochroneTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure GN = GeoNetwork
  structure GR = GeoRoute
  structure GIso = GeoIsochrone
  structure GT = GeoTopo
  structure GV = GeoValid

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun makeGridNetwork (n : int, stepDeg : real, speedKmh : real) : GN.t =
    let
      val maxD = Real.fromInt (n - 1) * stepDeg
      val attrs : GN.edge_attrs = {
        name = NONE, roadClass = SOME "secondary", oneway = false,
        maxSpeedKmh = SOME speedKmh, access = true, tags = []
      }
      val hLines = List.tabulate (n, fn r =>
        let val y = Real.fromInt r * stepDeg
        in (G.lineString (Vector.fromList [G.xy (0.0, y), G.xy (maxD, y)]), attrs) end)
      val vLines = List.tabulate (n, fn c =>
        let val x = Real.fromInt c * stepDeg
        in (G.lineString (Vector.fromList [G.xy (x, 0.0), G.xy (x, maxD)]), attrs) end)
    in
      GN.fromGeoms (hLines @ vLines)
    end

  fun testNestedValidTimeIsochrones () =
    let
      (* 6 x 6 grid at 0.005 deg (~555 m) spacing, 36 km/h (10 m/s) -> ~55.5 s per block *)
      val net = makeGridNetwork (6, 0.005, 36.0)
      val origin = G.xy (0.010, 0.010)
      (* Supply cutoffs out of order to verify ascending normalization *)
      val bands = GIso.isochrone net GIso.defaultOptions origin [180.0, 60.0, 120.0]
    in
      check ("returns 3 bands", length bands = 3);
      case bands of
        [(c1, p1), (c2, p2), (c3, p3)] =>
          let
            val r1 = GIso.reachableNodes net GIso.defaultOptions origin c1
            val r2 = GIso.reachableNodes net GIso.defaultOptions origin c2
            val r3 = GIso.reachableNodes net GIso.defaultOptions origin c3
            fun allStrictlyEnclosed (poly, rnodes) =
              List.all (fn (uid, _) =>
                let val pt = G.withSrid (SOME 4326) (G.point (GN.nodeCoord (net, uid)))
                in GT.contains (poly, pt) end) rnodes
          in
            check ("cutoffs sorted ascending", Real.== (c1, 60.0) andalso Real.== (c2, 120.0) andalso Real.== (c3, 180.0));
            check ("all bands are Polygon",
              G.geomTypeName p1 = "Polygon" andalso G.geomTypeName p2 = "Polygon" andalso G.geomTypeName p3 = "Polygon");
            check ("all bands pass GeoValid.isValid",
              GV.isValid p1 andalso GV.isValid p2 andalso GV.isValid p3);
            check ("reachable node counts strictly increase",
              length r1 >= 4 andalso length r2 > length r1 andalso length r3 > length r2);
            check ("band 1 strictly encloses all reachable nodes <= 60s", allStrictlyEnclosed (p1, r1));
            check ("band 2 strictly encloses all reachable nodes <= 120s", allStrictlyEnclosed (p2, r2));
            check ("band 3 strictly encloses all reachable nodes <= 180s", allStrictlyEnclosed (p3, r3));
            check ("areas strictly increase",
              GT.area p1 < GT.area p2 andalso GT.area p2 < GT.area p3);
            check ("bands are strictly nested (p1 inside p2 inside p3)",
              GT.contains (p2, p1) andalso GT.contains (p3, p2));
            (* Far corner (0.025, 0.025) is ~333s away, so must be outside 60s band *)
            check ("unreachable far corner is outside 60s band",
              not (GT.contains (p1, G.withSrid (SOME 4326) (G.point (G.xy (0.025, 0.025))))))
          end
      | _ => Expect.fail "expected 3 isochrone bands"
    end

  fun testDistanceAndTinyCutoff () =
    let
      val net = makeGridNetwork (4, 0.005, 36.0)
      val distOpts : GIso.options = {
        costMode = GR.Distance,
        respectTurnRestrictions = true,
        concavity = 0.4,
        bufferMeters = 20.0,
        maxSnapDistMeters = 500.0
      }
      val bands = GIso.isochrone net distOpts (G.xy (0.005, 0.005)) [100.0, 700.0]
      val nodeBands = GIso.isochroneNodes net GIso.defaultOptions 0 [10.0, 80.0]
    in
      check ("distance isochrone produces 2 valid polygons",
        length bands = 2
        andalso List.all (fn (_, p) => G.geomTypeName p = "Polygon" andalso GV.isValid p) bands);
      check ("tiny node cutoff (< edge length) produces 2 nested valid polygons",
        case nodeBands of
          [(_, a), (_, b)] =>
            G.geomTypeName a = "Polygon" andalso G.geomTypeName b = "Polygon"
            andalso GV.isValid a andalso GV.isValid b andalso GT.contains (b, a)
        | _ => false);
      raises ("non-positive cutoff raises InvalidGeometry", isCode E.InvalidGeometry, fn () =>
        ignore (GIso.isochrone net GIso.defaultOptions (G.xy (0.0, 0.0)) [0.0]));
      raises ("invalid concavity raises InvalidGeometry", isCode E.InvalidGeometry, fn () =>
        ignore (GIso.isochrone net {
          costMode = GR.TravelTime, respectTurnRestrictions = true,
          concavity = 1.5, bufferMeters = 20.0, maxSnapDistMeters = 500.0
        } (G.xy (0.0, 0.0)) [30.0]))
    end

  fun testOnewaySparseNetwork () =
    let
      (* Regression test: one-way network where nodeCount > edgeCount (2 nodes, 1 edge). *)
      val onewayAttrs : GN.edge_attrs = {
        name = SOME "OneWay", roadClass = SOME "motorway", oneway = true,
        maxSpeedKmh = SOME 72.0, access = true, tags = []
      }
      val l = G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (0.005, 0.0)])
      val net = GN.fromGeoms [(l, onewayAttrs)]
      val bands = GIso.isochroneNodes net GIso.defaultOptions 0 [10.0, 60.0]
      val reachableFromStart = GIso.reachableNodes net GIso.defaultOptions (G.xy (0.0, 0.0)) 60.0
      val reachableFromMid = GIso.reachableNodes net GIso.defaultOptions (G.xy (0.0025, 0.0)) 60.0
    in
      check ("oneway network has nodeCount > edgeCount (2 > 1)",
        GN.nodeCount net = 2 andalso GN.edgeCount net = 1);
      check ("isochroneNodes succeeds on nNodes > nEdges without Subscript",
        length bands = 2
        andalso List.all (fn (_, p) => G.geomTypeName p = "Polygon" andalso GV.isValid p) bands);
      check ("reachableNodes from start reaches both nodes 0 and 1",
        length reachableFromStart = 2);
      check ("reachableNodes from mid-edge reaches only forward node 1",
        case reachableFromMid of [(u, _)] => u = 1 | _ => false)
    end

  fun testTurnRestrictedIsochroneAndOnewayFork () =
    let
      (* T-intersection with OnlyStraightOn from way 10 (0->1) to way 11 (1->2), blocking left turn to way 12 (1->3) *)
      val nodes = Vector.fromList [
        G.xy (0.00, 0.00), (* 0 *)
        G.xy (0.01, 0.00), (* 1 *)
        G.xy (0.02, 0.00), (* 2 *)
        G.xy (0.01, 0.02)  (* 3: north branch blocked by OnlyStraightOn *)
      ]
      fun mkSeg (s, d, wid) : GN.segment_spec = {
        src = s, dst = d,
        coords = Vector.fromList [Vector.sub (nodes, s), Vector.sub (nodes, d)],
        forward = true, reverse = false, speedKmh = 36.0,
        roadClass = SOME "primary", name = NONE, tags = [], wayId = SOME (IntInf.fromInt wid)
      }
      val net = GN.fromSegments {
        nodes = nodes,
        segments = [mkSeg (0, 1, 10), mkSeg (1, 2, 11), mkSeg (1, 3, 12)],
        wayRestrictions = [
          {fromWay = IntInf.fromInt 10, viaNode = 1, toWay = IntInf.fromInt 11, kind = GN.OnlyStraightOn}
        ]
      }
      val optsRestr : GIso.options = {
        costMode = GR.Distance, respectTurnRestrictions = true,
        concavity = 0.4, bufferMeters = 20.0, maxSnapDistMeters = 500.0
      }
      val optsFree : GIso.options = {
        costMode = GR.Distance, respectTurnRestrictions = false,
        concavity = 0.4, bufferMeters = 20.0, maxSnapDistMeters = 500.0
      }
      val bandsRestr = GIso.isochroneNodes net optsRestr 0 [3500.0]
      val bandsFree = GIso.isochroneNodes net optsFree 0 [3500.0]
      val blockedMidPt = G.withSrid (SOME 4326) (G.point (G.xy (0.01, 0.01)))
      val forkReach = GIso.reachableNodes net optsRestr (Vector.sub (nodes, 1)) 3500.0
    in
      check ("turn-restricted isochrone excludes forbidden left-turn branch",
        case bandsRestr of
          [(_, poly)] => GV.isValid poly andalso not (GT.contains (poly, blockedMidPt))
        | _ => false);
      check ("unrestricted isochrone includes left-turn branch",
        case bandsFree of
          [(_, poly)] => GV.isValid poly andalso GT.contains (poly, blockedMidPt)
        | _ => false);
      check ("vertex-snapped origin at fork node 1 reaches both one-way exits 2 and 3",
        List.exists (fn (u, _) => u = 2) forkReach andalso List.exists (fn (u, _) => u = 3) forkReach);
      raises ("NaN cutoff raises InvalidGeometry", isCode E.InvalidGeometry, fn () =>
        ignore (GIso.isochroneNodes net optsRestr 0 [0.0 / 0.0]));
      raises ("NaN origin raises InvalidGeometry even with empty cutoffs", isCode E.InvalidGeometry, fn () =>
        ignore (GIso.isochrone net optsRestr (G.xy (0.0 / 0.0, 0.0)) []))
    end

  val tests =
    Test.describe "gis/network/isochrone"
      [Test.it "nested-valid-time-isochrones" testNestedValidTimeIsochrones,
       Test.it "distance-and-tiny-cutoff" testDistanceAndTinyCutoff,
       Test.it "oneway-sparse-network" testOnewaySparseNetwork,
       Test.it "turn-restricted-isochrone-and-oneway-fork" testTurnRestrictedIsochroneAndOnewayFork]
end

structure GisIsochroneMain = Main (struct val name = "gis/network/isochrone" val tests = GisIsochroneTests.tests end)
val () = GisIsochroneMain.main ()
