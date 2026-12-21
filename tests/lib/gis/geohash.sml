(* libraries: test/unit gis *)
(* Unit tests for Geohash (Base32 & 64-bit integer) (docs/plans/lib/gis.md, M8). *)
structure GisGeohashTests =
struct
  val check = Expect.that
  fun eq (lbl, got, expected) = Expect.that (lbl, got = expected)
  val raises = Expect.raises
  structure GH = Geohash
  structure E = GisError
  structure L = GisLimits

  fun approx (a, b, eps) = Real.abs (a - b) <= eps
  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun testBase32Roundtrip () =
    let
      val sf = GH.encode 9 (~122.4194, 37.7749)
      val dSf = GH.decode sf
      val jutland = GH.encode 11 (10.40744, 57.64911)
      val dJut = GH.decode jutland
      val (lonP, latP) = GH.decodePoint "ezs42"
    in
      eq ("SF precision 9", sf, "9q8yyk8yt");
      eq ("Jutland precision 11", jutland, "u4pruydqqvj");
      check ("SF decoded within error box",
        approx (#lonDeg dSf, ~122.4194, #lonErrDeg dSf)
        andalso approx (#latDeg dSf, 37.7749, #latErrDeg dSf));
      check ("Jutland decoded within error box",
        approx (#lonDeg dJut, 10.40744, #lonErrDeg dJut)
        andalso approx (#latDeg dJut, 57.64911, #latErrDeg dJut));
      check ("ezs42 center", approx (lonP, ~5.60302734375, 1.0e~6) andalso approx (latP, 42.60498046875, 1.0e~6));
      check ("isValid checks", GH.isValid "ezs42" andalso not (GH.isValid "") andalso not (GH.isValid "ab!cd"))
    end

  fun testHierarchyAndNeighbors () =
    let
      val nbrs = GH.neighbors "ezs42"
      val ch = GH.children "ezs4"
      val antimeridianW = GH.neighbor ("80000", GH.W)
      val antimeridianE = GH.neighbor (antimeridianW, GH.E)
      val poleN = GH.neighbor ("zzzzz", GH.N)
    in
      eq ("parent", GH.parent "ezs42", "ezs4");
      eq ("north neighbor", #n nbrs, "ezs48");
      eq ("east neighbor", #e nbrs, "ezs43");
      eq ("south neighbor", #s nbrs, "ezs40");
      eq ("west neighbor", #w nbrs, "ezefr");
      eq ("northeast neighbor", #ne nbrs, "ezs49");
      eq ("children count", Vector.length ch, 32);
      check ("all children share parent", Vector.all (fn c => GH.parent c = "ezs4") ch);
      eq ("antimeridian W->E roundtrip", antimeridianE, "80000");
      check ("polar neighbor reflection is valid", GH.isValid poleN)
    end

  fun testInt64AndCover () =
    let
      val w45 = GH.encodeInt 45 (~122.4194, 37.7749)
      val wStr = GH.toWord64 "9q8yyk8yt"
      val w64 = GH.encodeInt 64 (2.3522, 48.8566)
      val (lon64, lat64) = GH.decodeIntPoint 64 w64
      val polyClean = Wkt.fromString "POLYGON ((-1.0 51.0, 0.5 51.0, 0.5 52.0, -1.0 52.0, -1.0 51.0))"
      val cov = GH.coverPolygon (4, polyClean)
      val tinyLimits : L.limits = {
        maxCoords = #maxCoords L.defaults,
        maxRings = #maxRings L.defaults,
        maxParts = #maxParts L.defaults,
        maxNestingDepth = #maxNestingDepth L.defaults,
        maxInputBytes = #maxInputBytes L.defaults,
        maxGridCells = 5,
        maxBufferSegments = #maxBufferSegments L.defaults,
        maxOverlayNodes = #maxOverlayNodes L.defaults
      }
    in
      check ("45-bit int matches 9-char base32 Word64", w45 = wStr);
      eq ("fromWord64 roundtrip", GH.fromWord64 9 wStr, "9q8yyk8yt");
      check ("64-bit int geohash sub-micron precision",
        approx (lon64, 2.3522, 1.0e~6) andalso approx (lat64, 48.8566, 1.0e~6));
      check ("coverPolygon non-empty and covers center",
        Vector.length cov >= 4
        andalso Vector.exists (fn h => h = GH.encode 4 (~0.25, 51.5)) cov);
      raises ("limit exceeded on global cover", isErr E.LimitExceeded, fn () =>
        GH.coverPolygonWith tinyLimits (4, polyClean));
      raises ("invalid precision rejected", isErr E.InvalidGridCell, fn () =>
        GH.encode 0 (0.0, 0.0))
    end

  val tests =
    Test.describe "gis/geohash"
      [Test.it "base32-roundtrip" testBase32Roundtrip,
       Test.it "hierarchy-and-neighbors" testHierarchyAndNeighbors,
       Test.it "int64-and-cover" testInt64AndCover]
end

structure GisGeohashMain = Main (struct val name = "gis/geohash" val tests = GisGeohashTests.tests end)
val () = GisGeohashMain.main ()
