(* libraries: test/unit test/property geom2d math/float gis *)
(* QuickCheck property tests for M4 planar topology, GeoPrepared, GeoOverlay,
   GeoBuffer, and GeoValid (docs/plans/lib/gis.md, M4). *)
structure GisM4PropsTests =
struct
  val check = Expect.that
  structure G = GeoGeom
  structure T = GeoTopo
  structure P = GeoPrepared
  structure O = GeoOverlay
  structure B = GeoBuffer
  structure V = GeoValid

  val cfg : Check.config = {
    tests = 30,
    maxSize = 12,
    maxDiscards = 100,
    maxShrinks = 10,
    seed = SOME (0w20261221 : Word64.word),
    exhaustiveBelow = 0,
    smallScope = 10
  }

  fun genGridInt (lo, hi) : real Gen.gen =
    Gen.map Real.fromInt (Gen.intRange (lo, hi))

  val genBoxPoly : G.t Gen.gen =
    Gen.bind (Gen.intRange (~10, 6)) (fn x0 =>
    Gen.bind (Gen.intRange (~10, 6)) (fn y0 =>
    Gen.bind (Gen.intRange (1, 6)) (fn w =>
    Gen.map (fn h =>
      let
        val rx = Real.fromInt x0
        val ry = Real.fromInt y0
        val rw = Real.fromInt w
        val rh = Real.fromInt h
      in
        G.polygon {
          exterior = Vector.fromList [
            G.xy (rx, ry), G.xy (rx + rw, ry), G.xy (rx + rw, ry + rh), G.xy (rx, ry + rh), G.xy (rx, ry)
          ],
          holes = Vector.fromList []
        }
      end) (Gen.intRange (1, 6)))))

  val genSlantedTri : G.t Gen.gen =
    Gen.bind (Gen.intRange (~6, 4)) (fn x0 =>
    Gen.bind (Gen.intRange (~6, 4)) (fn y0 =>
    Gen.bind (Gen.intRange (2, 6)) (fn dx1 =>
    Gen.bind (Gen.intRange (~1, 1)) (fn dy1 =>
    Gen.map (fn dy2 =>
      let
        val rx = Real.fromInt x0 + 0.1
        val ry = Real.fromInt y0 + 0.2
        val p0 = G.xy (rx, ry)
        val p1 = G.xy (rx + Real.fromInt dx1 + 0.2, ry + Real.fromInt dy1 - 0.1)
        val p2 = G.xy (rx + 0.6, ry + Real.fromInt dy2 + 0.2)
      in
        G.polygon {
          exterior = Vector.fromList [p0, p1, p2, p0],
          holes = Vector.fromList []
        }
      end) (Gen.intRange (2, 6))))))

  val genPoly : G.t Gen.gen =
    Gen.oneOf [genBoxPoly, genSlantedTri]

  val genSegLine : G.t Gen.gen =
    Gen.bind (genGridInt (~10, 10)) (fn x0 =>
    Gen.bind (genGridInt (~10, 10)) (fn y0 =>
    Gen.bind (genGridInt (~10, 10)) (fn x1 =>
    Gen.map (fn y1 =>
      G.lineString (Vector.fromList [G.xy (x0, y0), G.xy (x1, y1)]))
      (genGridInt (~10, 10)))))

  val genPt : G.t Gen.gen =
    Gen.bind (genGridInt (~10, 10)) (fn x =>
    Gen.map (fn y => G.point (G.xy (x, y))) (genGridInt (~10, 10)))

  val genAnyGeom : G.t Gen.gen =
    Gen.oneOf [genBoxPoly, genSlantedTri, genSegLine, genPt]

  fun mkArb (g : G.t Gen.gen) : G.t Arb.arb = {
    gen = g,
    co = Co.int o (fn _ => 0),
    show = Wkt.toString,
    eq = SOME (G.equalsExact 1.0e~12)
  }

  val arbBoxPoly = mkArb genPoly
  val arbAnyGeom = mkArb genAnyGeom

  val arbPairAny : (G.t * G.t) Arb.arb = {
    gen = Gen.bind genAnyGeom (fn a => Gen.map (fn b => (a, b)) genAnyGeom),
    co = Co.int o (fn _ => 0),
    show = fn (a, b) => "(" ^ Wkt.toString a ^ ", " ^ Wkt.toString b ^ ")",
    eq = NONE
  }

  val arbPairPoly : (G.t * G.t) Arb.arb = {
    gen = Gen.bind genPoly (fn a => Gen.map (fn b => (a, b)) genPoly),
    co = Co.int o (fn _ => 0),
    show = fn (a, b) => "(" ^ Wkt.toString a ^ ", " ^ Wkt.toString b ^ ")",
    eq = NONE
  }

  fun transposeMatrix (m : T.de9im) : T.de9im = {
    ii = #ii m, ib = #bi m, ie = #ei m,
    bi = #ib m, bb = #bb m, be = #eb m,
    ei = #ie m, eb = #be m, ee = #ee m
  }

  fun propDe9imSymmetryAndPrepared () =
    check ("DE-9IM transpose symmetry and GeoPrepared 100% agreement with GeoTopo",
      Check.passed (Check.check cfg "de9im-prepared" (Prop.forAll arbPairAny (fn (a, b) =>
        let
          val mAB = T.relate (a, b)
          val mBA = T.relate (b, a)
          val symOk = T.relateToString (transposeMatrix mAB) = T.relateToString mBA
          val prep = P.prepare a
          val prepOk =
            P.intersects (prep, b) = T.intersects (a, b)
            andalso P.contains (prep, b) = T.contains (a, b)
            andalso P.covers (prep, b) = T.covers (a, b)
            andalso P.within (prep, b) = T.within (a, b)
            andalso P.disjoint (prep, b) = T.disjoint (a, b)
            andalso Real.abs (P.distance (prep, b) - T.distance (a, b)) <= 1.0e~9
          val predEquiv =
            T.intersects (a, b) = (not (T.disjoint (a, b)))
            andalso T.contains (a, b) = T.within (b, a)
            andalso T.covers (a, b) = T.coveredBy (b, a)
        in
          Prop.holds (symOk andalso prepOk andalso predEquiv)
        end))))

  fun propOverlayAlgebra () =
    check ("Overlay boolean algebra and area conservation laws hold",
      Check.passed (Check.check cfg "overlay-algebra" (Prop.forAll arbPairPoly (fn (a, b) =>
        let
          val u = O.union (a, b)
          val ix = O.intersection (a, b)
          val dAB = O.difference (a, b)
          val x = O.symDifference (a, b)
          val areaLaw = Real.abs ((T.area u + T.area ix) - (T.area a + T.area b)) <= 1.0e~7
          val diffLaw = Real.abs ((T.area dAB + T.area ix) - T.area a) <= 1.0e~7
          val xorLaw = Real.abs ((T.area x + T.area ix) - T.area u) <= 1.0e~7
          val validOut = V.isValid u andalso V.isValid dAB andalso V.isValid x
        in
          Prop.holds (areaLaw andalso diffLaw andalso xorLaw andalso validOut)
        end))))

  fun propBufferMonotonicAndValid () =
    check ("Buffer is monotone in distance, contains input, and yields valid geometry",
      Check.passed (Check.check cfg "buffer-monotonic" (Prop.forAll arbBoxPoly (fn g =>
        let
          val b1 = B.buffer (0.5, g)
          val b2 = B.buffer (1.5, g)
        in
          Prop.holds (V.isValid b1 andalso V.isValid b2
                      andalso T.area b1 < T.area b2
                      andalso T.contains (b1, g)
                      andalso T.contains (b2, b1))
        end))))

  fun propMakeValidAndTopoSimplify () =
    check ("makeValid, simplifyPreserveTopology, and segmentize preserve/restore validity",
      Check.passed (Check.check cfg "valid-simplify" (Prop.forAll arbBoxPoly (fn g =>
        let
          val simp = V.simplifyPreserveTopology (0.5, g)
          val seg = V.segmentize (0.5, g)
          val rep = V.makeValid g
        in
          Prop.holds (V.isValid simp andalso V.isValid seg andalso V.isValid rep
                      andalso Real.abs (T.area seg - T.area g) <= 1.0e~9)
        end))))

  val tests =
    Test.describe "gis/props_topo"
      [Test.it "de9im-symmetry-and-prepared" propDe9imSymmetryAndPrepared,
       Test.it "overlay-algebra" propOverlayAlgebra,
       Test.it "buffer-monotonic-and-valid" propBufferMonotonicAndValid,
       Test.it "makevalid-and-topo-simplify" propMakeValidAndTopoSimplify]
end

structure GisM4PropsMain = Main (struct val name = "gis/props_topo" val tests = GisM4PropsTests.tests end)
val () = GisM4PropsMain.main ()
