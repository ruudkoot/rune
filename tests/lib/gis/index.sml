(* libraries: test/unit geom2d gis *)
(* Unit tests for GeoIndex (planar R-tree, space-filling curves, spherical S2 index)
   (docs/plans/lib/gis.md, M8). *)
structure GisIndexTests =
struct
  val check = Expect.that
  fun eq (lbl, got, expected) = Expect.that (lbl, got = expected)
  val raises = Expect.raises
  structure GI = GeoIndex
  structure GT = GeoTopo
  structure GS = GeoSphere
  structure E = GisError

  fun approx (a, b, eps) = Real.abs (a - b) <= eps
  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun pt (x, y) = GeoGeom.withSrid (SOME 4326) (GeoGeom.point (GeoGeom.xy (x, y)))
  fun boxPoly (x0, y0, x1, y1) =
    GeoGeom.withSrid (SOME 4326) (GeoGeom.polygon {
      exterior = Vector.fromList [
        GeoGeom.xy (x0, y0),
        GeoGeom.xy (x1, y0),
        GeoGeom.xy (x1, y1),
        GeoGeom.xy (x0, y1),
        GeoGeom.xy (x0, y0)
      ],
      holes = Vector.fromList []
    })

  fun testRTreeFilterRefineAndMutate () =
    let
      val diag = Wkt.fromString "LINESTRING (0 0, 10 10)"
      val pIn = pt (1.0, 9.0)
      val pOut = pt (5.0, 5.0)
      val hitPoly = boxPoly (1.5, 8.5, 2.5, 9.5)
      val emptyIdx = GI.empty
      val idx0 = GI.bulkLoad (Vector.fromList [("diag", diag), ("pin", pIn), ("hit", hitPoly)])
      val idx1 = GI.insert (idx0, "pout", pOut)
      val qbox : GeoGeom.bbox = {minX = 0.0, minY = 8.0, maxX = 2.0, maxY = 10.0}
      val boxHits = GI.queryBox (idx1, qbox)
      val boxNames = List.map #1 boxHits
      val geomHits = GI.queryGeom (idx1, boxPoly (0.0, 8.0, 2.0, 10.0))
      val geomNames = List.map #1 geomHits
      val hasDiagInBox = List.exists (fn s => s = "diag") boxNames
      val hasPinInBox = List.exists (fn s => s = "pin") boxNames
      val hasHitInBox = List.exists (fn s => s = "hit") boxNames
      val idxDel = GI.delete (idx1, pOut, fn s => s = "pout")
      val idxDelBox = GI.deleteInBox (idxDel, qbox, fn s => s = "pin")
      val bOpt = GI.bounds idxDelBox
    in
      eq ("empty size", GI.size emptyIdx, 0);
      eq ("bulkLoad + insert size", GI.size idx1, 4);
      check ("queryBox refines out diagonal bbox false positive",
        not hasDiagInBox andalso hasPinInBox andalso hasHitInBox);
      eq ("queryGeom matches queryBox count", List.length geomNames, List.length boxNames);
      eq ("delete removes pout", GI.size idxDel, 3);
      eq ("deleteInBox removes pin", GI.size idxDelBox, 2);
      check ("bounds present on non-empty index", Option.isSome bOpt)
    end

  fun testKnnWithinDistanceAndJoin () =
    let
      val pts = [
        ("a", pt (0.0, 0.0)),
        ("b", pt (3.0, 4.0)),
        ("c", pt (1.0, 1.0)),
        ("d", pt (10.0, 10.0)),
        ("e", pt (2.0, 0.0))
      ]
      val idxA = GI.bulkLoad (Vector.fromList pts)
      val q = pt (0.0, 0.0)
      val knn = GI.nearestK (idxA, q, 3)
      val within = GI.withinDistance (idxA, q, 2.5)
      val polyIdx = GI.bulkLoad (Vector.fromList [
        ("box1", boxPoly (~1.0, ~1.0, 2.5, 2.5)),
        ("box2", boxPoly (2.8, 3.8, 3.2, 4.2)),
        ("diag", Wkt.fromString "LINESTRING (0 5, 10 5)")
      ])
      val joined = GI.spatialJoin (idxA, polyIdx)
      fun hasPair (pa, pb) =
        List.exists (fn ((va, _), (vb, _)) => va = pa andalso vb = pb) joined
    in
      eq ("nearestK returns 3", List.length knn, 3);
      check ("nearestK order a, c, e",
        case knn of
          [(k1, _, d1), (k2, _, d2), (k3, _, d3)] =>
            k1 = "a" andalso approx (d1, 0.0, 1.0e~9)
            andalso k2 = "c" andalso approx (d2, Math.sqrt 2.0, 1.0e~9)
            andalso k3 = "e" andalso approx (d3, 2.0, 1.0e~9)
        | _ => false);
      eq ("withinDistance 2.5 finds a, c, e", List.length within, 3);
      check ("spatialJoin finds exact intersections only",
        hasPair ("a", "box1")
        andalso hasPair ("c", "box1")
        andalso hasPair ("e", "box1")
        andalso hasPair ("b", "box2")
        andalso not (hasPair ("d", "box1"))
        andalso List.all (fn ((_, ga), (_, gb)) => GT.intersects (ga, gb)) joined)
    end

  fun testSpaceFillingCurves () =
    let
      fun checkH (bits, x, y) =
        let
          val code = GI.hilbertEncode bits (x, y)
          val (x', y') = GI.hilbertDecode bits code
        in
          x = x' andalso y = y'
        end
      fun checkM (bits, x, y) =
        let
          val code = GI.mortonEncode bits (x, y)
          val (x', y') = GI.mortonDecode bits code
        in
          x = x' andalso y = y'
        end
      val bbox : GeoGeom.bbox = {minX = ~180.0, minY = ~90.0, maxX = 180.0, maxY = 90.0}
      val hPt1 = GI.hilbertEncodePoint bbox (10.0, 20.0)
      val hPt2 = GI.hilbertEncodePoint bbox (~10.0, ~20.0)
    in
      check ("hilbert roundtrip various bit depths",
        checkH (1, 1, 0)
        andalso checkH (2, 2, 3)
        andalso checkH (8, 137, 211)
        andalso checkH (16, 40123, 12345)
        andalso checkH (30, 536870911, 1000000000));
      check ("hilbertEncode (0,0) = 0, (0,1) = 1, (1,0) = 3 at 1 bit",
        GI.hilbertEncode 1 (0, 0) = 0w0
        andalso GI.hilbertEncode 1 (0, 1) = 0w1
        andalso GI.hilbertEncode 1 (1, 0) = 0w3);
      check ("morton roundtrip various bit depths",
        checkM (1, 1, 1)
        andalso checkM (4, 10, 5)
        andalso checkM (16, 12345, 54321)
        andalso checkM (30, 987654321, 123456789));
      check ("mortonEncode 2 (1, 2) = 0b1001 = 9",
        GI.mortonEncode 2 (1, 2) = 0w9);
      check ("hilbertEncodePoint separates points", hPt1 <> hPt2);
      raises ("hilbert rejects 0 bits", isErr E.InvalidGridCell, fn () => GI.hilbertEncode 0 (0, 0));
      raises ("morton rejects > 30 bits", isErr E.InvalidGridCell, fn () => GI.mortonEncode 31 (0, 0))
    end

  fun mkSphereSquare (lon, lat, d) =
    GS.fromLoops (Vector.fromList [
      GS.loopFromPoints (Vector.fromList [
        GS.fromLonLatDeg (lon - d, lat - d),
        GS.fromLonLatDeg (lon + d, lat - d),
        GS.fromLonLatDeg (lon + d, lat + d),
        GS.fromLonLatDeg (lon - d, lat + d)
      ])
    ])

  fun testSphereIndex () =
    let
      val pParis = mkSphereSquare (2.35, 48.85, 0.2)
      val pLondon = mkSphereSquare (~0.12, 51.50, 0.2)
      val pDateline = GS.fromLoops (Vector.fromList [
        GS.loopFromPoints (Vector.fromList [
          GS.fromLonLatDeg (179.4, ~1.0),
          GS.fromLonLatDeg (~179.4, ~1.0),
          GS.fromLonLatDeg (~179.4, 1.0),
          GS.fromLonLatDeg (179.4, 1.0)
        ])
      ])
      val pTokyo = mkSphereSquare (139.7, 35.7, 0.2)
      val si0 = GI.bulkLoadSphere (Vector.fromList [("paris", pParis), ("london", pLondon), ("fiji", pDateline)])
      val si = GI.insertSphere (si0, "tokyo", pTokyo)
      val capEu = GS.capFromAxisAngle (GS.fromLonLatDeg (1.0, 50.0), 0.1)
      val capHits = List.map #1 (GI.querySphereCap (si, capEu))
      val rectAnti = GS.rectFromDeg {loLon = 179.0, loLat = ~2.0, hiLon = ~179.0, hiLat = 2.0}
      val antiHits = List.map #1 (GI.querySphereRect (si, rectAnti))
      val qPoly = mkSphereSquare (2.35, 48.85, 0.5)
      val polyHits = List.map #1 (GI.querySpherePolygon (si, qPoly))
      val knnS = GI.nearestKSphere (si, GS.fromLonLatDeg (2.35, 48.85), 2)
    in
      eq ("sphereSize", GI.sphereSize si, 4);
      check ("querySphereCap hits Paris and London, not Tokyo/Fiji",
        List.exists (fn s => s = "paris") capHits
        andalso List.exists (fn s => s = "london") capHits
        andalso not (List.exists (fn s => s = "tokyo") capHits)
        andalso not (List.exists (fn s => s = "fiji") capHits));
      check ("querySphereRect crosses antimeridian and finds Fiji",
        antiHits = ["fiji"]);
      check ("querySpherePolygon finds Paris",
        List.exists (fn s => s = "paris") polyHits
        andalso not (List.exists (fn s => s = "tokyo") polyHits));
      eq ("nearestKSphere returns 2", List.length knnS, 2);
      check ("nearestKSphere closest is Paris then London",
        case knnS of
          [(k1, _, d1), (k2, _, _)] => k1 = "paris" andalso d1 <= 1.0e~6 andalso k2 = "london"
        | _ => false)
    end

  fun testDegenerateBoxesAndWideSphereRect () =
    let
      val hitPoly = boxPoly (1.5, 8.5, 2.5, 9.5)
      val idx = GI.bulkLoad (Vector.fromList [("hit", hitPoly)])
      val ptHits = GI.queryBox (idx, {minX = 2.0, minY = 9.0, maxX = 2.0, maxY = 9.0})
      val lineHits = GI.queryBox (idx, {minX = 2.0, minY = 8.0, maxX = 2.0, maxY = 10.0})
      val invDel = GI.deleteInBox (idx, {minX = 5.0, minY = 5.0, maxX = 0.0, maxY = 0.0}, fn _ => true)
      val pParis = mkSphereSquare (2.35, 48.85, 0.2)
      val pTokyo = mkSphereSquare (139.7, 35.7, 0.2)
      val pFiji = GS.fromLoops (Vector.fromList [
        GS.loopFromPoints (Vector.fromList [
          GS.fromLonLatDeg (179.4, ~1.0),
          GS.fromLonLatDeg (~179.4, ~1.0),
          GS.fromLonLatDeg (~179.4, 1.0),
          GS.fromLonLatDeg (179.4, 1.0)
        ])
      ])
      val twoBandPoly = GS.union (mkSphereSquare (0.0, 30.0, 5.0), mkSphereSquare (0.0, ~30.0, 5.0))
      val si = GI.bulkLoadSphere (Vector.fromList [
        ("paris", pParis), ("tokyo", pTokyo), ("fiji", pFiji), ("twoband", twoBandPoly)
      ])
      val wideRect = GS.rectFromDeg {loLon = ~120.0, loLat = 30.0, hiLon = 150.0, hiLat = 55.0}
      val wideHits = List.map #1 (GI.querySphereRect (si, wideRect))
      val eqBand = GS.rectFromDeg {loLon = ~180.0, loLat = ~10.0, hiLon = 180.0, hiLat = 10.0}
      val eqBandHits = List.map #1 (GI.querySphereRect (si, eqBand))
      val meridRect = GS.rectFromDeg {loLon = 2.35, loLat = 45.0, hiLon = 2.35, hiLat = 52.0}
      val meridHits = List.map #1 (GI.querySphereRect (si, meridRect))
      val ptRect = GS.rectFromDeg {loLon = 2.35, loLat = 48.85, hiLon = 2.35, hiLat = 48.85}
      val ptRectHits = List.map #1 (GI.querySphereRect (si, ptRect))
    in
      eq ("queryBox with point bbox finds containing polygon", List.length ptHits, 1);
      eq ("queryBox with zero-width line bbox finds polygon", List.length lineHits, 1);
      eq ("deleteInBox ignores inverted bbox", GI.size invDel, 1);
      check ("querySphereRect handles wide >180 deg rect",
        List.exists (fn s => s = "paris") wideHits
        andalso List.exists (fn s => s = "tokyo") wideHits
        andalso not (List.exists (fn s => s = "fiji") wideHits));
      check ("querySphereRect full-lon band excludes disjoint north/south two-loop polygon",
        List.exists (fn s => s = "fiji") eqBandHits
        andalso not (List.exists (fn s => s = "twoband") eqBandHits));
      check ("querySphereRect handles degenerate meridian and point rects",
        meridHits = ["paris"] andalso ptRectHits = ["paris"])
    end

  val tests =
    Test.describe "gis/index"
      [Test.it "rtree-filter-refine-and-mutate" testRTreeFilterRefineAndMutate,
       Test.it "knn-within-distance-and-join" testKnnWithinDistanceAndJoin,
       Test.it "space-filling-curves" testSpaceFillingCurves,
       Test.it "sphere-index" testSphereIndex,
       Test.it "degenerate-boxes-and-wide-sphere-rect" testDegenerateBoxesAndWideSphereRect]
end

structure GisIndexMain = Main (struct val name = "gis/index" val tests = GisIndexTests.tests end)
val () = GisIndexMain.main ()
