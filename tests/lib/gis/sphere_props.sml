(* libraries: test/unit test/property geom2d gis *)
(* QuickCheck property tests for GeoSphere S^2 predicates, regions, and spherical
   boolean algebra conservation laws (docs/plans/lib/gis.md, M5). *)
structure GisSpherePropsTests =
struct
  val check = Expect.that
  structure S = GeoSphere

  val cfg : Check.config = {
    tests = 40,
    maxSize = 16,
    maxDiscards = 100,
    maxShrinks = 10,
    seed = SOME (0w2026122105 : Word64.word),
    exhaustiveBelow = 0,
    smallScope = 10
  }

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun genReal (lo, hi) : real Gen.gen =
    Gen.map (fn k => lo + (hi - lo) * (Real.fromInt k / 10000.0)) (Gen.intRange (0, 10000))

  val genPoint : S.s2_point Gen.gen =
    Gen.bind (genReal (~180.0, 180.0)) (fn lon =>
    Gen.map (fn lat => S.fromLonLatDeg (lon, lat)) (genReal (~89.0, 89.0)))

  val arbPoint : S.s2_point Arb.arb = {
    gen = genPoint,
    co = Co.int o (fn _ => 0),
    show = fn p =>
      let val (lon, lat) = S.toLonLatDeg p
      in "(" ^ Real.toString lon ^ ", " ^ Real.toString lat ^ ")" end,
    eq = SOME S.pointEqual
  }

  val arbTriple : (S.s2_point * S.s2_point * S.s2_point) Arb.arb =
    Arb.triple (arbPoint, arbPoint, arbPoint)

  fun mkQuadPoly (lon0, lat0, w, h) : S.s2_polygon =
    let
      val l = S.loopFromPoints (Vector.fromList [
        S.fromLonLatDeg (lon0, lat0),
        S.fromLonLatDeg (lon0 + w, lat0),
        S.fromLonLatDeg (lon0 + w, lat0 + h),
        S.fromLonLatDeg (lon0, lat0 + h)
      ])
    in
      S.fromLoops (Vector.fromList [l])
    end

  val genQuadPoly : S.s2_polygon Gen.gen =
    Gen.bind (genReal (~175.0, 175.0)) (fn lon =>
    Gen.bind (genReal (~70.0, 50.0)) (fn lat =>
    Gen.bind (genReal (2.0, 25.0)) (fn w =>
    Gen.map (fn h => mkQuadPoly (lon, lat, w, h)) (genReal (2.0, 25.0)))))

  val arbPolyPair : (S.s2_polygon * S.s2_polygon) Arb.arb =
    let
      val arbP : S.s2_polygon Arb.arb = {
        gen = genQuadPoly,
        co = Co.int o (fn _ => 0),
        show = fn p => "S2Poly(area=" ^ Real.toString (S.areaSteradians p) ^ ")",
        eq = NONE
      }
    in
      Arb.pair (arbP, arbP)
    end

  fun propS2SignAntisymmetric () =
    check ("s2Sign strictly nonzero for distinct points and antisymmetric",
      Check.passed (Check.check cfg "s2sign-antisymmetric" (Prop.forAll arbTriple (fn (a, b, c) =>
        let
          val distinct =
            not (S.pointEqual (a, b))
            andalso not (S.pointEqual (b, c))
            andalso not (S.pointEqual (c, a))
        in
          if not distinct then Prop.holds (S.s2Sign (a, b, c) = 0)
          else
            let
              val s = S.s2Sign (a, b, c)
            in
              Prop.holds (
                (s = 1 orelse s = ~1)
                andalso S.s2Sign (b, a, c) = ~s
                andalso S.s2Sign (a, c, b) = ~s
                andalso S.s2Sign (c, b, a) = ~s
                andalso S.s2Sign (b, c, a) = s
                andalso S.s2Sign (c, a, b) = s)
            end
        end))))

  fun propS2SignCollinearAndAntipodal () =
    let
      val arbLons : (real * real * real) Arb.arb =
        Arb.triple (
          {gen = genReal (~179.0, 179.0), co = Co.int o (fn _ => 0), show = Real.toString, eq = NONE},
          {gen = genReal (~179.0, 179.0), co = Co.int o (fn _ => 0), show = Real.toString, eq = NONE},
          {gen = genReal (~179.0, 179.0), co = Co.int o (fn _ => 0), show = Real.toString, eq = NONE})
    in
      check ("s2Sign on collinear equator and antipodal triples is strictly nonzero and antisymmetric",
        Check.passed (Check.check cfg "s2sign-collinear" (Prop.forAll arbLons (fn (l1, l2, l3) =>
          let
            val a = S.fromLonLatDeg (l1, 0.0)
            val b = S.fromLonLatDeg (l2, 0.0)
            val c = S.fromLonLatDeg (l3, 0.0)
            val distinct =
              not (S.pointEqual (a, b))
              andalso not (S.pointEqual (b, c))
              andalso not (S.pointEqual (c, a))
            val okCollinear =
              if not distinct then true
              else
                let val s = S.s2Sign (a, b, c)
                in (s = 1 orelse s = ~1) andalso S.s2Sign (b, a, c) = ~s andalso S.s2Sign (b, c, a) = s end
            val antiA = S.fromLonLatDeg (l1, 15.0)
            val antiB = {x = ~(#x antiA), y = ~(#y antiA), z = ~(#z antiA)}
            val okAntipodal =
              if S.pointEqual (c, antiA) orelse S.pointEqual (c, antiB) then true
              else
                let val sa = S.s2Sign (antiA, antiB, c)
                in (sa = 1 orelse sa = ~1) andalso S.s2Sign (antiB, antiA, c) = ~sa end
          in
            Prop.holds (okCollinear andalso okAntipodal)
          end))))
    end

  fun propPointUnitAndRoundtrip () =
    check ("fromLonLatDeg/toLonLatDeg unit norm and angle roundtrip",
      Check.passed (Check.check cfg "point-roundtrip" (Prop.forAll arbPoint (fn p =>
        let
          val len = Math.sqrt (S.dot (p, p))
          val (lon, lat) = S.toLonLatDeg p
          val p2 = S.fromLonLatDeg (lon, lat)
        in
          Prop.holds (approx (len, 1.0, 1.0e~13) andalso S.angleRad (p, p2) < 1.0e~12)
        end))))

  fun propBooleanLaws () =
    check ("spherical boolean area conservation and De Morgan laws within 1e-11 sr",
      Check.passed (Check.check cfg "boolean-laws" (Prop.forAll arbPolyPair (fn (a, b) =>
        let
          val u = S.union (a, b)
          val i = S.intersection (a, b)
          val d = S.difference (a, b)
          val sym = S.symDifference (a, b)
          val aA = S.areaSteradians a
          val aB = S.areaSteradians b
          val aU = S.areaSteradians u
          val aI = S.areaSteradians i
          val aD = S.areaSteradians d
          val aSym = S.areaSteradians sym
          val deMorganL = S.areaSteradians (S.complement (S.union (a, b)))
          val deMorganR = S.areaSteradians (S.intersection (S.complement a, S.complement b))
        in
          Prop.holds (
            approx (aU + aI, aA + aB, 1.0e~11)
            andalso approx (aD + aI, aA, 1.0e~11)
            andalso approx (aSym, aU - aI, 1.0e~11)
            andalso approx (aU, S.areaSteradians (S.union (b, a)), 1.0e~11)
            andalso approx (aI, S.areaSteradians (S.intersection (b, a)), 1.0e~11)
            andalso approx (deMorganL, deMorganR, 1.0e~11))
        end))))

  val tests =
    Test.describe "gis/sphere-props"
      [Test.it "s2sign-antisymmetric" propS2SignAntisymmetric,
       Test.it "s2sign-collinear-and-antipodal" propS2SignCollinearAndAntipodal,
       Test.it "point-unit-and-roundtrip" propPointUnitAndRoundtrip,
       Test.it "boolean-laws" propBooleanLaws]
end

structure GisSpherePropsMain =
  Main (struct val name = "gis/sphere-props" val tests = GisSpherePropsTests.tests end)
val () = GisSpherePropsMain.main ()
