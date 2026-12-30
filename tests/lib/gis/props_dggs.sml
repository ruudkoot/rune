(* libraries: test/unit test/property gis *)
(* QuickCheck property tests for Geohash, TileGrid, S2Cell, H3, and GeoIndex
   (docs/plans/lib/gis.md, M8). *)
structure GisDggsPropsTests =
struct
  val check = Expect.that
  structure GH = Geohash
  structure TG = TileGrid
  structure S2 = S2Cell
  structure GI = GeoIndex
  structure GT = GeoTopo

  val cfg : Check.config = {
    seed = NONE,
    tests = 30,
    maxSize = 30,
    maxDiscards = 100,
    maxShrinks = 50,
    exhaustiveBelow = 0,
    smallScope = 5
  }

  (* Avoid exact poles and antimeridian edges where boundary wrap happens *)
  val genLon = Gen.map (fn k => Real.fromInt k * 0.01) (Gen.intRange (~17900, 17900))
  val genLat = Gen.map (fn k => Real.fromInt k * 0.01) (Gen.intRange (~8400, 8400))
  val genLonLat = Gen.pair (genLon, genLat)

  fun showLonLat (lon, lat) =
    "(" ^ Real.toString lon ^ ", " ^ Real.toString lat ^ ")"

  val arbLonLatPrec = {
    gen = Gen.pair (genLonLat, Gen.intRange (1, 10)),
    show = fn (p, prec) => showLonLat p ^ " @" ^ Int.toString prec,
    co = fn _ => (0w0 : Word64.word),
    eq = NONE
  }

  val arbTile = {
    gen = Gen.bind (Gen.intRange (1, 12)) (fn z =>
            let
              val maxXY = Word.toInt (Word.<< (0w1, Word.fromInt z)) - 1
            in
              Gen.map (fn (x, y) => {z = z, x = x, y = y})
                (Gen.pair (Gen.intRange (0, maxXY), Gen.intRange (0, maxXY)))
            end),
    show = fn t =>
      "z=" ^ Int.toString (#z t) ^ ",x=" ^ Int.toString (#x t) ^ ",y=" ^ Int.toString (#y t),
    co = fn _ => (0w0 : Word64.word),
    eq = NONE
  }

  val arbLonLatResS2 = {
    gen = Gen.pair (genLonLat, Gen.intRange (0, 20)),
    show = fn (p, r) => showLonLat p ^ " s2@" ^ Int.toString r,
    co = fn _ => (0w0 : Word64.word),
    eq = NONE
  }

  val arbLonLatResH3 = {
    gen = Gen.pair (genLonLat, Gen.intRange (0, 10)),
    show = fn (p, r) => showLonLat p ^ " h3@" ^ Int.toString r,
    co = fn _ => (0w0 : Word64.word),
    eq = NONE
  }

  val arbCurveCoord = {
    gen = Gen.bind (Gen.intRange (1, 20)) (fn bits =>
            let
              val lim = Word.toInt (Word.<< (0w1, Word.fromInt bits)) - 1
            in
              Gen.map (fn (x, y) => (bits, x, y))
                (Gen.pair (Gen.intRange (0, lim), Gen.intRange (0, lim)))
            end),
    show = fn (b, x, y) =>
      "(" ^ Int.toString b ^ ": " ^ Int.toString x ^ ", " ^ Int.toString y ^ ")",
    co = fn _ => (0w0 : Word64.word),
    eq = NONE
  }

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun propGeohash () =
    check ("Geohash containment, parent prefix, and E/W neighbor inverse hold",
      Check.passed (Check.check cfg "geohash-laws" (Prop.forAll arbLonLatPrec (fn ((lon, lat), prec) =>
        let
          val h = GH.encode prec (lon, lat)
          val b = GH.bounds h
          val contained =
            lon >= #minX b - 1.0e~12 andalso lon <= #maxX b + 1.0e~12
            andalso lat >= #minY b - 1.0e~12 andalso lat <= #maxY b + 1.0e~12
          val parOk =
            if prec > 1 then
              let val p = GH.parent h
              in p = GH.encode (prec - 1) (lon, lat) end
            else true
          val nbrOk =
            GH.neighbor (GH.neighbor (h, GH.W), GH.E) = h
            andalso GH.neighbor (GH.neighbor (h, GH.E), GH.W) = h
        in
          Prop.holds (GH.isValid h andalso contained andalso parOk andalso nbrOk)
        end))))

  fun propTileGrid () =
    check ("TileGrid XYZ/TMS involution, Quadkey roundtrip, and OLC containment hold",
      Check.passed (Check.check cfg "tilegrid-laws" (Prop.forAll arbTile (fn t =>
        let
          val tms = TG.xyzToTms t
          val xyzBack = TG.tmsToXyz tms
          val qk = TG.tileToQuadkey t
          val qkBack = TG.quadkeyToTile qk
          val b = TG.tileToBounds t
          val cov = TG.tilesForBounds (#z t) b
          val covExact = Vector.length cov = 1 andalso Vector.sub (cov, 0) = t
          val midLon = 0.5 * (#minX b + #maxX b)
          val midLat = 0.5 * (#minY b + #maxY b)
          val olc = TG.encodeOlc 10 (midLon, midLat)
          val area = TG.decodeOlc olc
          val bb = #bbox area
          val olcContains =
            midLat >= #minY bb - 1.0e~9 andalso midLat <= #maxY bb + 1.0e~9
            andalso midLon >= #minX bb - 1.0e~9 andalso midLon <= #maxX bb + 1.0e~9
        in
          Prop.holds (xyzBack = t andalso qkBack = t andalso covExact andalso TG.isFullOlc olc andalso olcContains)
        end))))

  fun propS2Cell () =
    check ("S2Cell containment, faceIJ roundtrip, and children area conservation hold",
      Check.passed (Check.check cfg "s2-laws" (Prop.forAll arbLonLatResS2 (fn ((lon, lat), lvl) =>
        let
          val leaf = S2.fromLonLatDeg (lon, lat)
          val cell = S2.parentAt (lvl, leaf)
          val fij = S2.toFaceIJ leaf
          val leafBack = S2.fromFaceIJ (#face fij, #i fij, #j fij)
          val kids = S2.children cell
          val sumArea =
            Vector.foldl (fn (k, acc) => acc + S2.exactAreaSteradians k) 0.0 kids
          val areaOk = approx (sumArea, S2.exactAreaSteradians cell, 1.0e~12)
        in
          Prop.holds (S2.isValid cell
                      andalso S2.contains (cell, leaf)
                      andalso leafBack = leaf
                      andalso areaOk)
        end))))

  fun propH3 () =
    check ("H3 center roundtrip, compact/uncompact, and neighbor symmetry hold",
      Check.passed (Check.check cfg "h3-laws" (Prop.forAll arbLonLatResH3 (fn ((lon, lat), res) =>
        let
          val c = H3.latLngToCell ({latDeg = lat, lonDeg = lon}, res)
          val center = H3.cellToLatLng c
          val cBack = H3.latLngToCell (center, res)
          val kids = H3.cellToChildren (c, res + 1)
          val comp = H3.compactCells kids
          val uncomp = H3.uncompactCells (comp, res + 1)
          val disk1 = H3.gridDisk (c, 1)
          val nbsOk =
            Vector.all (fn nb =>
              nb = c orelse (H3.areNeighborCells (c, nb) andalso H3.areNeighborCells (nb, c))) disk1
        in
          Prop.holds (H3.isValidCell c
                      andalso cBack = c
                      andalso Vector.length comp = 1
                      andalso Vector.sub (comp, 0) = c
                      andalso Vector.length uncomp = Vector.length kids
                      andalso nbsOk)
        end))))

  fun propGeoIndex () =
    check ("Hilbert/Morton bijection and GeoIndex brute-force equivalence hold",
      Check.passed (Check.check cfg "geoindex-laws" (Prop.forAll arbCurveCoord (fn (b, x, y) =>
        let
          val h = GI.hilbertEncode b (x, y)
          val (hx, hy) = GI.hilbertDecode b h
          val m = GI.mortonEncode b (x, y)
          val (mx, my) = GI.mortonDecode b m
          val pts = [
            (0, GeoGeom.point (GeoGeom.xy (0.0, 0.0))),
            (1, GeoGeom.point (GeoGeom.xy (Real.fromInt (x mod 100), Real.fromInt (y mod 100)))),
            (2, GeoGeom.point (GeoGeom.xy (50.0, 50.0))),
            (3, GeoGeom.point (GeoGeom.xy (25.0, 75.0)))
          ]
          val idx = GI.bulkLoad (Vector.fromList pts)
          val qbox : GeoGeom.bbox = {minX = 10.0, minY = 10.0, maxX = 60.0, maxY = 80.0}
          val boxPoly = GeoGeom.polygon {
            exterior = Vector.fromList [
              GeoGeom.xy (10.0, 10.0),
              GeoGeom.xy (60.0, 10.0),
              GeoGeom.xy (60.0, 80.0),
              GeoGeom.xy (10.0, 80.0),
              GeoGeom.xy (10.0, 10.0)
            ],
            holes = Vector.fromList []
          }
          val hits = GI.queryBox (idx, qbox)
          val brute = List.filter (fn (_, g) => GT.intersects (g, boxPoly)) pts
          val knn = GI.nearestK (idx, GeoGeom.point (GeoGeom.xy (20.0, 20.0)), 2)
        in
          Prop.holds (hx = x andalso hy = y
                      andalso mx = x andalso my = y
                      andalso List.length hits = List.length brute
                      andalso List.length knn = 2)
        end))))

  val tests =
    Test.describe "gis/props_dggs"
      [Test.it "geohash-laws" propGeohash,
       Test.it "tilegrid-laws" propTileGrid,
       Test.it "s2-laws" propS2Cell,
       Test.it "h3-laws" propH3,
       Test.it "geoindex-laws" propGeoIndex]
end

structure GisDggsPropsMain = Main (struct val name = "gis/props_dggs" val tests = GisDggsPropsTests.tests end)
val () = GisDggsPropsMain.main ()
