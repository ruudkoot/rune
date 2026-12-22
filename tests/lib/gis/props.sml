(* libraries: test/unit test/property gis *)
(* QuickCheck property tests for lib/gis M3 core geometry and wire codecs (docs/plans/lib/gis.md, M3). *)
structure GisM3PropsTests =
struct
  val check = Expect.that
  structure G = GeoGeom

  val cfg : Check.config = {
    tests = 40,
    maxSize = 16,
    maxDiscards = 100,
    maxShrinks = 20,
    seed = SOME (0w20261221 : Word64.word),
    exhaustiveBelow = 0,
    smallScope = 10
  }

  fun genReal (lo, hi) : real Gen.gen =
    Gen.map (fn k => lo + (hi - lo) * (Real.fromInt k / 10000.0)) (Gen.intRange (0, 10000))

  val genDim : G.dim Gen.gen =
    Gen.elements (Vector.fromList [G.XY, G.XYZ, G.XYM, G.XYZM])

  fun genCoord (d : G.dim) : G.coord Gen.gen =
    Gen.bind (genReal (~170.0, 170.0)) (fn x =>
    Gen.bind (genReal (~80.0, 80.0)) (fn y =>
    Gen.bind (if G.hasZ d then Gen.map SOME (genReal (~500.0, 8000.0)) else Gen.return NONE) (fn z =>
    Gen.map (fn m => {x = x, y = y, z = z, m = m})
      (if G.hasM d then Gen.map SOME (genReal (0.0, 1000.0)) else Gen.return NONE))))

  fun genRing (d : G.dim) : G.coord vector Gen.gen =
    Gen.bind (genReal (~100.0, 100.0)) (fn cx =>
    Gen.bind (genReal (~60.0, 60.0)) (fn cy =>
    Gen.bind (genReal (1.0, 10.0)) (fn r =>
    Gen.bind (if G.hasZ d then Gen.map SOME (genReal (0.0, 100.0)) else Gen.return NONE) (fn z =>
    Gen.map (fn m =>
      let
        fun mk (dx, dy) = {x = cx + dx * r, y = cy + dy * r, z = z, m = m}
      in
        Vector.fromList [mk (~1.0, ~1.0), mk (1.0, ~1.0), mk (1.0, 1.0), mk (~1.0, 1.0), mk (~1.0, ~1.0)]
      end)
      (if G.hasM d then Gen.map SOME (genReal (0.0, 100.0)) else Gen.return NONE)))))

  fun genGeomForDim (d : G.dim) : G.geom Gen.gen =
    Gen.oneOf [
      Gen.map (fn c => G.Point (SOME c)) (genCoord d),
      Gen.map (fn cs => G.LineString (Vector.fromList cs)) (Gen.listOf (Gen.intRange (2, 6)) (genCoord d)),
      Gen.map (fn ext => G.Polygon (SOME {exterior = ext, holes = Vector.fromList []})) (genRing d),
      Gen.map (fn cs => G.MultiPoint (Vector.fromList cs)) (Gen.listOf (Gen.intRange (1, 5)) (genCoord d)),
      Gen.map (fn ls => G.MultiLineString (Vector.fromList (List.map Vector.fromList ls)))
        (Gen.listOf (Gen.intRange (1, 3)) (Gen.listOf (Gen.intRange (2, 4)) (genCoord d))),
      Gen.map (fn rs => G.MultiPolygon (Vector.fromList (List.map (fn r => {exterior = r, holes = Vector.fromList []}) rs)))
        (Gen.listOf (Gen.intRange (1, 3)) (genRing d))
    ]

  val genGeom : G.t Gen.gen =
    Gen.bind genDim (fn d =>
    Gen.bind (genGeomForDim d) (fn gm =>
    Gen.map (fn sridOpt => {srid = sridOpt, dim = d, geom = gm})
      (Gen.oneOf [Gen.return NONE, Gen.return (SOME 4326), Gen.return (SOME 3857)])))

  val arbGeom : G.t Arb.arb = {
    gen = genGeom,
    co = Co.int o (fn _ => 0),
    show = Wkt.toString,
    eq = SOME (G.equalsExact 1.0e~12)
  }

  val arbCoordList : G.coord vector Arb.arb = {
    gen = Gen.map Vector.fromList (Gen.listOf (Gen.intRange (0, 12)) (genCoord G.XY)),
    co = Co.int o Vector.length,
    show = fn v => Int.toString (Vector.length v) ^ " coords",
    eq = NONE
  }

  fun propWktRoundtrip () =
    check ("WKT/EWKT roundtrip preserves geometry within 1e-9",
      Check.passed (Check.check cfg "wkt-roundtrip" (Prop.forAll arbGeom (fn g =>
        let
          val s = Wkt.toString g
          val g2 = Wkt.fromString s
        in
          Prop.holds (G.equalsExact 1.0e~9 (g, g2))
        end))))

  fun propWkbRoundtrips () =
    check ("WKB ISO, EWKB, and GeoPackage LE/BE roundtrips are lossless",
      Check.passed (Check.check cfg "wkb-roundtrips" (Prop.forAll arbGeom (fn g =>
        let
          val gNoSrid = G.withSrid NONE g
          val isoLe = Wkb.decode (Wkb.encodeIso Wkb.LittleEndian gNoSrid)
          val isoBe = Wkb.decode (Wkb.encodeIso Wkb.BigEndian gNoSrid)
          val ewLe = Wkb.decode (Wkb.encodeEwkb Wkb.LittleEndian g)
          val ewBe = Wkb.decode (Wkb.encodeEwkb Wkb.BigEndian g)
          val gpLe = Wkb.decodeGeoPackage (Wkb.encodeGeoPackage {order = Wkb.LittleEndian, includeEnvelope = true} g)
          val gpBe = Wkb.decodeGeoPackage (Wkb.encodeGeoPackage {order = Wkb.BigEndian, includeEnvelope = true} g)
          val envMatch =
            case (G.envelope g, #envelope gpLe) of
              (NONE, NONE) => true
            | (SOME a, SOME b) =>
                Real.== (#minX a, #minX b) andalso Real.== (#maxX a, #maxX b)
                andalso Real.== (#minY a, #minY b) andalso Real.== (#maxY a, #maxY b)
            | _ => false
        in
          Prop.holds (G.equalsExact 0.0 (gNoSrid, isoLe)
                      andalso G.equalsExact 0.0 (gNoSrid, isoBe)
                      andalso G.equalsExact 0.0 (g, ewLe)
                      andalso G.equalsExact 0.0 (g, ewBe)
                      andalso G.equalsExact 0.0 (g, #geom gpLe)
                      andalso G.equalsExact 0.0 (g, #geom gpBe)
                      andalso envMatch)
        end))))

  fun propPolylineRoundtrip () =
    check ("Polyline5 and Polyline6 roundtrip within quantization error",
      Check.passed (Check.check cfg "polyline-roundtrip" (Prop.forAll arbCoordList (fn cs =>
        let
          val d5 = Polyline.decode (Polyline.encode cs)
          val d6 = Polyline.decode6 (Polyline.encode6 cs)
          fun ok eps dec =
            Vector.length dec = Vector.length cs andalso
            let
              fun loop i =
                if i >= Vector.length cs then true
                else
                  let
                    val a = Vector.sub (cs, i)
                    val b = Vector.sub (dec, i)
                  in
                    Real.abs (#x a - #x b) <= eps andalso Real.abs (#y a - #y b) <= eps
                    andalso loop (i + 1)
                  end
            in
              loop 0
            end
        in
          Prop.holds (ok 1.0e~5 d5 andalso ok 1.0e~6 d6)
        end))))

  fun propNormalizeAndEnvelope () =
    check ("normalize is idempotent and envelope contains all points",
      Check.passed (Check.check cfg "normalize-envelope" (Prop.forAll arbGeom (fn g =>
        let
          val n1 = G.normalize g
          val n2 = G.normalize n1
          val pts = G.toPoints g
          val envOk =
            case G.envelope g of
              NONE => Vector.length pts = 0
            | SOME b => Vector.all (fn c => G.bboxContainsCoord (b, c)) pts
        in
          Prop.holds (G.equalsExact 1.0e~12 (n1, n2) andalso envOk)
        end))))

  val tests =
    Test.describe "gis/props"
      [Test.it "wkt-roundtrip" propWktRoundtrip,
       Test.it "wkb-roundtrips" propWkbRoundtrips,
       Test.it "polyline-roundtrip" propPolylineRoundtrip,
       Test.it "normalize-and-envelope" propNormalizeAndEnvelope]
end

structure GisM3PropsMain = Main (struct val name = "gis/props" val tests = GisM3PropsTests.tests end)
val () = GisM3PropsMain.main ()
