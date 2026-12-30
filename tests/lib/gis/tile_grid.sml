(* libraries: test/unit gis *)
(* Unit tests for TileGrid: Slippy XYZ/TMS/Quadkey, OLC Plus Codes, and MGRS
   (docs/plans/lib/gis.md, M8). *)
structure GisTileGridTests =
struct
  val check = Expect.that
  fun eq (lbl, got, expected) = Expect.that (lbl, got = expected)
  val raises = Expect.raises
  structure TG = TileGrid
  structure E = GisError

  fun approx (a, b, eps) = Real.abs (a - b) <= eps
  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun testSlippyTmsQuadkey () =
    let
      val t0 = TG.lonLatToTile 0 (0.0, 0.0)
      val tLon = TG.lonLatToTile 10 (~122.4194, 37.7749)
      val tms = TG.xyzToTms tLon
      val qk = TG.tileToQuadkey {z = 3, x = 3, y = 5}
      val b = TG.tileToBounds tLon
      val poly = TG.tileToPolygon tLon
      val cov = TG.tilesForBounds 2 {minX = ~10.0, minY = ~10.0, maxX = 10.0, maxY = 10.0}
    in
      check ("z=0 tile is (0,0,0)", t0 = {z = 0, x = 0, y = 0});
      check ("TMS roundtrip", TG.tmsToXyz tms = tLon andalso #y tms = 1023 - #y tLon);
      eq ("quadkey known vector", qk, "213");
      check ("quadkey roundtrip", TG.quadkeyToTile qk = {z = 3, x = 3, y = 5});
      check ("bounds enclose point",
        #minX b <= ~122.4194 andalso ~122.4194 <= #maxX b
        andalso #minY b <= 37.7749 andalso 37.7749 <= #maxY b);
      check ("tileToPolygon SRID 4326", #srid poly = SOME 4326 andalso GeoGeom.geomTypeName poly = "Polygon");
      eq ("tilesForBounds count at z=2", Vector.length cov, 4);
      raises ("invalid quadkey char", isErr E.InvalidGridCell, fn () => TG.quadkeyToTile "014")
    end

  fun testOpenLocationCode () =
    let
      val zurich = TG.encodeOlc 10 (8.536111, 47.365590)
      val area = TG.decodeOlc zurich
      val short = TG.shortenOlc ("8FVC9G8F+6X", (8.54, 47.37))
      val recov = TG.recoverNearestOlc (short, (8.54, 47.37))
      val padded = TG.encodeOlc 4 (8.536111, 47.365590)
      val ext11 = TG.encodeOlc 11 (8.536111, 47.365590)
      val area11 = TG.decodeOlc ext11
    in
      eq ("Zurich OLC 10", zurich, "8FVC9G8P+6C");
      check ("Zurich OLC decode", approx (#lonDeg area, 8.536111, 0.0002) andalso approx (#latDeg area, 47.365590, 0.0002));
      eq ("shortenOlc", short, "9G8F+6X");
      eq ("recoverNearestOlc", recov, "8FVC9G8F+6X");
      eq ("padded OLC len 4", padded, "8FVC0000+");
      check ("isFull/isShort/isValid",
        TG.isFullOlc padded andalso TG.isShortOlc short andalso TG.isValidOlc ext11
        andalso not (TG.isValidOlc "8FVC9G8+6X"));
      check ("11-digit refined OLC roundtrip",
        approx (#lonDeg area11, 8.536111, 0.00005) andalso approx (#latDeg area11, 47.365590, 0.00005))
    end

  fun testMgrsUtmUpsExceptions () =
    let
      val eq0 = TG.encodeMgrs 5 (0.0, 0.0)
      val cm31 = TG.fromUtm 5 {zone = 31, isNorth = true, easting = 500000.0, northing = 0.0}
      val d0 = TG.decodeMgrs eq0
      val u31 = TG.toUtm cm31
      (* Norway 32V exception: Bergen at 5.32E, 60.39N normally zone 31, shifted to 32V *)
      val bergen = TG.encodeMgrs 5 (5.3221, 60.3913)
      val dBergen = TG.decodeMgrs bergen
      (* Svalbard 31X, 33X, 35X, 37X exceptions at 78N *)
      val sv31 = TG.encodeMgrs 4 (4.0, 78.0)
      val sv33 = TG.encodeMgrs 4 (15.5, 78.2)
      val sv35 = TG.encodeMgrs 4 (27.0, 78.0)
      val sv37 = TG.encodeMgrs 4 (38.0, 78.0)
      (* UPS North (lat >= 84) Y/Z and South (lat < -80) A/B *)
      val npW = TG.encodeMgrs 5 (~45.0, 86.0)
      val npE = TG.encodeMgrs 5 (45.0, 86.0)
      val spW = TG.encodeMgrs 5 (~45.0, ~85.0)
      val spE = TG.encodeMgrs 5 (45.0, ~85.0)
      val dNpE = TG.decodeMgrs npE
      val dSpW = TG.decodeMgrs spW
      val uNp = TG.toUtm npE
    in
      eq ("equator prime meridian MGRS", eq0, "31NAA6602100000");
      eq ("fromUtm zone 31 CM", cm31, "31NEA0000000000");
      check ("decodeMgrs equator", approx (#lonDeg d0, 0.0, 1.0e~4) andalso approx (#latDeg d0, 0.0, 1.0e~4));
      check ("toUtm roundtrip", #zone u31 = 31 andalso #isNorth u31 andalso approx (#easting u31, 500000.0, 1.0));
      check ("Norway 32V exception", String.isPrefix "32V" bergen andalso approx (#lonDeg dBergen, 5.3221, 1.0e~4));
      check ("Svalbard 31X/33X/35X/37X exceptions",
        String.isPrefix "31X" sv31 andalso String.isPrefix "33X" sv33
        andalso String.isPrefix "35X" sv35 andalso String.isPrefix "37X" sv37);
      check ("UPS zones Y/Z and A/B",
        String.isPrefix "Y" npW andalso String.isPrefix "Z" npE
        andalso String.isPrefix "A" spW andalso String.isPrefix "B" spE);
      check ("UPS roundtrip North",
        approx (#lonDeg dNpE, 45.0, 1.0e~4) andalso approx (#latDeg dNpE, 86.0, 1.0e~4)
        andalso #zone uNp = 0 andalso #isNorth uNp);
      check ("UPS roundtrip South",
        approx (#lonDeg dSpW, ~45.0, 1.0e~4) andalso approx (#latDeg dSpW, ~85.0, 1.0e~4))
    end

  fun testBoundaryAndValidationRegressions () =
    let
      val tEq = {z = 2, x = 2, y = 1}
      val covEq = TG.tilesForBounds 2 (TG.tileToBounds tEq)
      val tHi = {z = 10, x = 512, y = 300}
      val covHi = TG.tilesForBounds 10 (TG.tileToBounds tHi)
      val t29 = TG.lonLatToTile 29 (0.0, 0.0)
      val b29 = TG.tileToBounds t29
      val edgeMgrs = TG.fromUtm 5 {zone = 31, isNorth = true, easting = 499999.9, northing = 0.0}
    in
      check ("tilesForBounds excludes exact south boundary y=0.0",
        Vector.length covEq = 1 andalso Vector.sub (covEq, 0) = tEq);
      check ("tilesForBounds roundtrips single tile without north/south 1-ULP drift",
        Vector.length covHi = 1 andalso Vector.sub (covHi, 0) = tHi);
      check ("zoom 29 succeeds without 31-bit overflow",
        #z t29 = 29 andalso #minX b29 <= 0.0 andalso 0.0 <= #maxX b29);
      raises ("zoom 30 rejected", isErr E.InvalidGridCell, fn () => TG.lonLatToTile 30 (0.0, 0.0));
      check ("OLC rejects odd-aligned padding and padded codes with suffix",
        not (TG.isValidOlc "8FV00000+")
        andalso not (TG.isFullOlc "8FV00000+")
        andalso not (TG.isValidOlc "8FVC0000+6X")
        andalso not (TG.isFullOlc "8FVC0000+6X"));
      raises ("decodeOlc odd-aligned padding raises InvalidGridCell not Subscript",
        isErr E.InvalidGridCell, fn () => TG.decodeOlc "8FV00000+");
      raises ("decodeOlc padded suffix raises InvalidGridCell",
        isErr E.InvalidGridCell, fn () => TG.decodeOlc "8FVC0000+6X");
      eq ("MGRS 100km boundary consistency for 499999.9m", edgeMgrs, "31NDA9999900000");
      raises ("fromUtm huge easting raises InvalidGridCell not Overflow",
        isErr E.InvalidGridCell, fn () =>
          TG.fromUtm 5 {zone = 31, isNorth = true, easting = 1.0e20, northing = 5000000.0})
    end

  val tests =
    Test.describe "gis/tile_grid"
      [Test.it "slippy-tms-quadkey" testSlippyTmsQuadkey,
       Test.it "open-location-code" testOpenLocationCode,
       Test.it "mgrs-utm-ups-exceptions" testMgrsUtmUpsExceptions,
       Test.it "boundary-and-validation-regressions" testBoundaryAndValidationRegressions]
end

structure GisTileGridMain = Main (struct val name = "gis/tile_grid" val tests = GisTileGridTests.tests end)
val () = GisTileGridMain.main ()
