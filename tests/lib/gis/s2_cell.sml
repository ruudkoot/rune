(* libraries: test/unit gis *)
(* Unit tests for bit-exact Google S2Cell hierarchy and S2RegionCoverer
   (docs/plans/lib/gis.md, M8). *)
structure GisS2CellTests =
struct
  val check = Expect.that
  fun eq (lbl, got, expected) = Expect.that (lbl, got = expected)
  val raises = Expect.raises
  structure S2 = S2Cell
  structure GS = GeoSphere
  structure E = GisError

  fun approx (a, b, eps) = Real.abs (a - b) <= eps
  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun testFacesTokensAndProjection () =
    let
      val f0 = S2.fromToken "1"
      val f1 = S2.fromToken "3"
      val f2 = S2.fromToken "5"
      val f3 = S2.fromToken "7"
      val f4 = S2.fromToken "9"
      val f5 = S2.fromToken "b"
      val eq0 = S2.fromLonLatDeg (0.0, 0.0)
      val np = S2.fromLonLatDeg (0.0, 90.0)
      val sp = S2.fromLonLatDeg (0.0, ~90.0)
      val sf = S2.fromLonLatDeg (~122.4194, 37.7749)
      val (sfLon, sfLat) = S2.toLonLatDeg sf
      val totalArea =
        S2.exactAreaSteradians f0 + S2.exactAreaSteradians f1 + S2.exactAreaSteradians f2
        + S2.exactAreaSteradians f3 + S2.exactAreaSteradians f4 + S2.exactAreaSteradians f5
    in
      eq ("face indices", S2.face f0, 0);
      eq ("face 5 index", S2.face f5, 5);
      check ("face levels", S2.isFace f0 andalso S2.isFace f3 andalso S2.level f2 = 0);
      eq ("(0,0) level 1 token", S2.toToken (S2.parentAt (1, eq0)), "14");
      eq ("(0,0) level 0 token", S2.toToken (S2.parentAt (0, eq0)), "1");
      eq ("North Pole face 2", S2.face np, 2);
      eq ("South Pole face 5", S2.face sp, 5);
      check ("SF leaf level 30 roundtrip", S2.isLeaf sf andalso approx (sfLon, ~122.4194, 1.0e~7) andalso approx (sfLat, 37.7749, 1.0e~7));
      check ("stToUV/uvToST inverse",
        approx (S2.stToUV (S2.uvToST 0.37), 0.37, 1.0e~14)
        andalso approx (S2.uvToST (S2.stToUV 0.19), 0.19, 1.0e~14));
      check ("6 face areas sum to 4*pi", approx (totalArea, 4.0 * Math.pi, 1.0e~12));
      raises ("invalid token rejected", isErr E.InvalidGridCell, fn () => S2.fromToken "X");
      raises ("invalid id 0 rejected", isErr E.InvalidGridCell, fn () => S2.fromId 0w0)
    end

  fun testHierarchyAndNeighbors () =
    let
      val f0 = S2.fromToken "1"
      val ch = S2.children f0
      val c0 = Vector.sub (ch, 0)
      val c1 = Vector.sub (ch, 1)
      val c2 = Vector.sub (ch, 2)
      val c3 = Vector.sub (ch, 3)
      val leaf00 = S2.fromFaceIJ (0, 0, 0)
      val en = S2.edgeNeighbors c0
      val anCorner = S2.allNeighbors (1, c0)
      val interior = S2.parentAt (3, S2.fromLonLatDeg (15.0, 15.0))
      val anInt = S2.allNeighbors (3, interior)
      val fij = S2.toFaceIJ (S2.fromFaceIJ (4, 12345, 67890))
    in
      eq ("children count", Vector.length ch, 4);
      check ("Hilbert next/prev along children",
        S2.next c0 = c1 andalso S2.next c1 = c2 andalso S2.next c2 = c3
        andalso S2.next c3 = S2.childBeginAt (1, S2.fromToken "3")
        andalso c0 = S2.prev (S2.next c0)
        andalso S2.next (S2.fromToken "b") = f0
        andalso S2.prev f0 = S2.fromToken "b");
      check ("contains and childBegin/childEnd",
        S2.contains (f0, leaf00) andalso S2.childBegin f0 = leaf00);
      eq ("edgeNeighbors always 4", Vector.length en, 4);
      check ("edgeNeighbors wrap across cube faces",
        Vector.all (fn nb => S2.level nb = 1 andalso nb <> c0) en);
      eq ("corner cell has 7 vertex neighbors", Vector.length anCorner, 7);
      eq ("interior cell has 8 vertex neighbors", Vector.length anInt, 8);
      check ("fromFaceIJ/toFaceIJ roundtrip",
        #face fij = 4 andalso #i fij = 12345 andalso #j fij = 67890)
    end

  fun testRegionCoverer () =
    let
      val ax = GS.fromLonLatDeg (10.0, 45.0)
      val cap = GS.capFromAxisAngle (ax, 0.05)
      val capCells = S2.coverCap {minLevel = 2, maxLevel = 12, levelMod = 1, maxCells = 8} cap
      val rect = GS.rectFromDeg {loLon = 178.0, loLat = ~5.0, hiLon = ~178.0, hiLat = 5.0}
      val rectCells = S2.coverRect {minLevel = 1, maxLevel = 10, levelMod = 1, maxCells = 12} rect
      val triPoly = GS.fromLoops (Vector.fromList [
        GS.loopFromPoints (Vector.fromList [
          GS.fromLonLatDeg (0.0, 0.0),
          GS.fromLonLatDeg (5.0, 0.0),
          GS.fromLonLatDeg (2.5, 4.0)
        ])
      ])
      val polyCells = S2.coverPolygon {minLevel = 2, maxLevel = 10, levelMod = 1, maxCells = 16} triPoly
      fun unionPolys cs =
        GS.unionAll (Vector.foldr (fn (c, acc) => S2.cellPolygon c :: acc) [] cs)
      val covPoly = unionPolys polyCells
    in
      check ("cap covering respects maxCells and covers center",
        Vector.length capCells >= 1 andalso Vector.length capCells <= 8
        andalso Vector.exists (fn c => S2.contains (c, S2.fromPoint ax)) capCells);
      check ("antimeridian rect covering covers 179.5E and 179.5W",
        Vector.length rectCells >= 1 andalso Vector.length rectCells <= 12
        andalso Vector.exists (fn c => S2.contains (c, S2.fromLonLatDeg (179.5, 0.0))) rectCells
        andalso Vector.exists (fn c => S2.contains (c, S2.fromLonLatDeg (~179.5, 0.0))) rectCells);
      check ("polygon covering strictly covers interior sample",
        Vector.length polyCells >= 1 andalso Vector.length polyCells <= 16
        andalso GS.containsPoint (covPoly, GS.fromLonLatDeg (2.5, 1.5))
        andalso GS.areaSteradians covPoly >= GS.areaSteradians triPoly - 1.0e~12)
    end

  fun testBudgetAndWideRectRegressions () =
    let
      val f0 = S2.fromToken "1"
      val ax = GS.fromLonLatDeg (10.0, 45.0)
      val cap = GS.capFromAxisAngle (ax, 0.2)
      val mod2Cells = S2.coverCap {minLevel = 0, maxLevel = 12, levelMod = 2, maxCells = 8} cap
      val bandRect = GS.rectFromDeg {loLon = ~180.0, loLat = 10.0, hiLon = 180.0, hiLat = 20.0}
      val bandCells = S2.coverRect {minLevel = 0, maxLevel = 6, levelMod = 1, maxCells = 24} bandRect
      val wideRect = GS.rectFromDeg {loLon = ~120.0, loLat = 10.0, hiLon = 120.0, hiLat = 20.0}
      val wideCells = S2.coverRect {minLevel = 0, maxLevel = 6, levelMod = 1, maxCells = 16} wideRect
      fun coversLonLat (cs, lon, lat) =
        let val leaf = S2.fromLonLatDeg (lon, lat)
        in Vector.exists (fn c => S2.contains (c, leaf)) cs end
    in
      raises ("allNeighbors (30, faceCell) enforces maxGridCells immediately",
        isErr E.LimitExceeded, fn () => S2.allNeighbors (30, f0));
      check ("coverCap with levelMod=2 strictly honors maxCells=8",
        Vector.length mod2Cells >= 1 andalso Vector.length mod2Cells <= 8
        andalso Vector.exists (fn c => S2.contains (c, S2.fromPoint ax)) mod2Cells);
      check ("coverRect covers full-lon latitude band around entire globe",
        Vector.length bandCells <= 24
        andalso coversLonLat (bandCells, 0.0, 15.0)
        andalso coversLonLat (bandCells, 90.0, 15.0)
        andalso coversLonLat (bandCells, 180.0, 15.0)
        andalso coversLonLat (bandCells, ~90.0, 15.0));
      check ("coverRect covers wide 240-deg rect cleanly",
        Vector.length wideCells <= 16
        andalso coversLonLat (wideCells, ~100.0, 15.0)
        andalso coversLonLat (wideCells, 0.0, 15.0)
        andalso coversLonLat (wideCells, 100.0, 15.0))
    end

  val tests =
    Test.describe "gis/s2_cell"
      [Test.it "faces-tokens-and-projection" testFacesTokensAndProjection,
       Test.it "hierarchy-and-neighbors" testHierarchyAndNeighbors,
       Test.it "region-coverer" testRegionCoverer,
       Test.it "budget-and-wide-rect-regressions" testBudgetAndWideRectRegressions]
end

structure GisS2CellMain = Main (struct val name = "gis/s2_cell" val tests = GisS2CellTests.tests end)
val () = GisS2CellMain.main ()
