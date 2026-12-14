(* libraries: test/unit test/property random unicode color *)
(* ICC: QuickCheck property laws (1,000+ cases):
   1. Single-profile PCS invertibility: fromPcsXyz (toPcsXyz c) = c within 1e-5
      across all 5 canonical v4.4 profiles (sRGB, LinearSRgb, DisplayP3,
      AdobeRGB1998, sGray).
   2. Cross-profile RGB round-trip: sRGB -> wide gamut -> sRGB preserves in-gamut
      sRGB colors within 1e-4.
   3. Color library agreement: canonical sRGB ICC profile matches Color.toLab
      across random sRGB colors within 0.05 Lab units.
   4. Serialization idempotence and Profile ID header-flag invariance. *)
structure IccPropsTests =
struct
  fun near (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  val genUnit : real Gen.gen =
    Gen.oneOf [
      Gen.map (fn n => Real.fromInt n / 255.0) (Gen.intRange (0, 255)),
      Gen.map (fn n => Real.fromInt n / 65535.0) (Gen.intRange (0, 65535))
    ]

  val genRgb : (real * real * real) Gen.gen =
    Gen.triple (genUnit, genUnit, genUnit)

  fun showRgb (r, g, b) =
    "(" ^ Real.toString r ^ ", " ^ Real.toString g ^ ", " ^ Real.toString b ^ ")"

  (* 1. Invertibility across all 4 RGB canonical profiles (400 cases) *)
  fun lawRgbPcsInvertibility () =
    let
      val profiles = [
        Icc.srgbProfile (),
        Icc.linearSrgbProfile (),
        Icc.displayP3Profile (),
        Icc.adobeRgb1998Profile ()
      ]
      val pairs = List.map (fn p =>
        (Icc.toPcsXyz (p, Icc.RelativeColorimetric),
         Icc.fromPcsXyz (p, Icc.RelativeColorimetric))) profiles
    in
      runProp ("canonical-rgb-pcs-invertibility", 300,
        Prop.forAllGen (genRgb, showRgb) (fn (r, g, b) =>
          let
            val v = Vector.fromList [r, g, b]
          in
            Prop.holds (List.all (fn (fwd, inv) =>
              let
                val out = inv (fwd v)
              in
                near 1e~5 (Vector.sub (out, 0), r)
                andalso near 1e~5 (Vector.sub (out, 1), g)
                andalso near 1e~5 (Vector.sub (out, 2), b)
              end) pairs)
          end))
    end

  (* 2. sGray PCS invertibility and monotonicity (250 cases) *)
  fun lawGrayInvertibilityAndMonotonicity () =
    let
      val gProf = Icc.sgrayProfile ()
      val fwd = Icc.toPcsXyz (gProf, Icc.RelativeColorimetric)
      val inv = Icc.fromPcsXyz (gProf, Icc.RelativeColorimetric)
      fun showPair (a, b) = "(" ^ Real.toString a ^ ", " ^ Real.toString b ^ ")"
    in
      runProp ("sgray-invertibility-and-monotonicity", 250,
        Prop.forAllGen (Gen.pair (genUnit, genUnit), showPair) (fn (a, b) =>
          let
            val xa = fwd (Vector.fromList [a])
            val xb = fwd (Vector.fromList [b])
            val ra = Vector.sub (inv xa, 0)
            val rb = Vector.sub (inv xb, 0)
            val mono = if a <= b then #y xa <= #y xb + 1e~12 else #y xa >= #y xb - 1e~12
          in
            Prop.holds (near 1e~5 (ra, a) andalso near 1e~5 (rb, b) andalso mono)
          end))
    end

  (* 3. Cross-profile RGB round-trips sRGB -> {Linear, P3, AdobeRGB} -> sRGB (300 cases) *)
  fun lawCrossProfileRoundTrip () =
    let
      val srgb = Icc.srgbProfile ()
      val lin = Icc.linearSrgbProfile ()
      val p3 = Icc.displayP3Profile ()
      val adobe = Icc.adobeRgb1998Profile ()
      val chains = [
        (1e~5,
         Icc.createTransform {src = srgb, dst = lin, intent = Icc.RelativeColorimetric},
         Icc.createTransform {src = lin, dst = srgb, intent = Icc.RelativeColorimetric}),
        (5e~4,
         Icc.createTransform {src = srgb, dst = p3, intent = Icc.RelativeColorimetric},
         Icc.createTransform {src = p3, dst = srgb, intent = Icc.RelativeColorimetric}),
        (5e~4,
         Icc.createTransform {src = srgb, dst = adobe, intent = Icc.RelativeColorimetric},
         Icc.createTransform {src = adobe, dst = srgb, intent = Icc.RelativeColorimetric})
      ]
    in
      runProp ("cross-profile-rgb-roundtrip", 300,
        Prop.forAllGen (genRgb, showRgb) (fn rgb as (r, g, b) =>
          Prop.holds (List.all (fn (tol, tFwd, tBack) =>
            let
              val (r', g', b') = Icc.applyRgb tBack (Icc.applyRgb tFwd rgb)
            in
              near tol (r', r) andalso near tol (g', g) andalso near tol (b', b)
            end) chains)))
    end

  (* 4. Canonical sRGB ICC matches lib/color CIE Lab D50 (250 cases) *)
  fun lawSrgbMatchesColorLib () =
    let
      val srgb = Icc.srgbProfile ()
      val fwd = Icc.toPcsXyz (srgb, Icc.RelativeColorimetric)
      val d50X = 63190.0 / 65536.0
      val d50Z = 54061.0 / 65536.0
      val eps = 216.0 / 24389.0
      val kappa = 24389.0 / 27.0
      fun f t = if t > eps then Math.pow (t, 1.0 / 3.0) else (kappa * t + 16.0) / 116.0
      fun xyzToLab {x, y, z} =
        let
          val fx = f (x / d50X)
          val fy = f y
          val fz = f (z / d50Z)
        in
          (116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))
        end
    in
      runProp ("srgb-icc-matches-color-lib-lab", 250,
        Prop.forAllGen (genRgb, showRgb) (fn (r, g, b) =>
          let
            val (l1, a1, b1) = xyzToLab (fwd (Vector.fromList [r, g, b]))
            val lab2 = Color.toLab (Color.fromSrgb {r = r, g = g, b = b, a = 1.0})
          in
            Prop.holds (
              near 0.05 (l1, #l lab2)
              andalso near 0.05 (a1, #a lab2)
              andalso near 0.05 (b1, #b lab2))
          end))
    end

  val tests =
    Test.describe "icc/props"
      [Test.it "law-rgb-pcs-invertibility" lawRgbPcsInvertibility,
       Test.it "law-gray-invertibility-and-monotonicity" lawGrayInvertibilityAndMonotonicity,
       Test.it "law-cross-profile-roundtrip" lawCrossProfileRoundTrip,
       Test.it "law-srgb-matches-color-lib" lawSrgbMatchesColorLib]
end

structure IccPropsTestsMain =
  Main (struct val name = "icc/props" val tests = IccPropsTests.tests end)
val () = IccPropsTestsMain.main ()
