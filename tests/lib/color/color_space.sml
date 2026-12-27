(* libraries: test/unit unicode *)
(* ColorSpace: white-point separation (d50Css vs d50Icc), 3x3 linear algebra,
   Bradford CAT, fast 8-bit/12-bit sRGB LUT round-trips, Lab, Oklab, and CMYK. *)
structure ColorSpaceTests =
struct
  val check = Expect.that

  fun near (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun near3 (eps : real) ((a1, a2, a3) : real * real * real,
                          (b1, b2, b3) : real * real * real) : bool =
    near eps (a1, b1) andalso near eps (a2, b2) andalso near eps (a3, b3)

  fun whitePoints () =
    let
      val (cx, cy, cz) = ColorSpace.d50Css
      val (ix, iy, iz) = ColorSpace.d50Icc
      val (dx, dy, dz) = ColorSpace.d65
    in
      check ("d50Css matches CSS Color 4 exact rational",
             near 1e~15 (cx, 0.3457 / 0.3585)
             andalso Real.== (cy, 1.0)
             andalso near 1e~15 (cz, (1.0 - 0.3457 - 0.3585) / 0.3585));
      check ("d50Icc matches ICC.1:2022-05 exact s15Fixed16",
             Real.== (ix, 63190.0 / 65536.0)
             andalso Real.== (iy, 1.0)
             andalso Real.== (iz, 54061.0 / 65536.0));
      check ("d50Css and d50Icc are strictly distinct",
             Real.abs (cx - ix) > 1e~5 andalso Real.abs (cz - iz) > 1e~5);
      check ("d65 CIE standard illuminant",
             near 1e~12 (dx, 0.95047) andalso Real.== (dy, 1.0) andalso near 1e~12 (dz, 1.08883));
      check ("xyToXyz preserves Y=1",
             near3 1e~12 (ColorSpace.xyToXyz (0.3457, 0.3585), ColorSpace.d50Css))
    end

  fun srgbLuts () =
    let
      fun checkByte b =
        if b > 255 then (true, 0)
        else
          let
            val lin = ColorSpace.srgb8ToLinear b
            val linExact = ColorSpace.srgbToLinear (Real.fromInt b / 255.0)
            val back = ColorSpace.linearToSrgb8Fast lin
            val err = Int.abs (back - b)
            val (okRest, maxErr) = checkByte (b + 1)
          in
            (okRest andalso near 1e~15 (lin, linExact) andalso err = 0,
             Int.max (err, maxErr))
          end
      val (allExact, maxByteErr) = checkByte 0

      (* Dense 10,000-point sweep verifying fast LUT stays within 1 LSB of exact OETF *)
      fun sweepDense i =
        if i > 10000 then true
        else
          let
            val x = Real.fromInt i / 10000.0
            val fast = ColorSpace.linearToSrgb8Fast x
            val exact = Real.floor (ColorSpace.linearToSrgb x * 255.0 + 0.5)
          in
            Int.abs (fast - exact) <= 1 andalso sweepDense (i + 1)
          end

      val nanVal = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val negInf = ~1.0 / 0.0
    in
      check ("all 256 sRGB8 values round-trip with 0 max error",
             allExact andalso maxByteErr = 0);
      check ("dense [0,1] linearToSrgb8Fast matches exact within 1 LSB",
             sweepDense 0);
      check ("srgb8ToLinear clamps out-of-range indices",
             Real.== (ColorSpace.srgb8ToLinear ~5, 0.0)
             andalso Real.== (ColorSpace.srgb8ToLinear 999, 1.0));
      check ("linearToSrgb8Fast handles extremes and non-finite inputs",
             ColorSpace.linearToSrgb8Fast ~0.5 = 0
             andalso ColorSpace.linearToSrgb8Fast 0.0 = 0
             andalso ColorSpace.linearToSrgb8Fast 1.0 = 255
             andalso ColorSpace.linearToSrgb8Fast 1.5 = 255
             andalso ColorSpace.linearToSrgb8Fast nanVal = 0
             andalso ColorSpace.linearToSrgb8Fast posInf = 0
             andalso ColorSpace.linearToSrgb8Fast negInf = 0);
      check ("extended sRGB sign-preserving round-trip",
             near 1e~12 (ColorSpace.linearToSrgb (ColorSpace.srgbToLinear ~0.25), ~0.25)
             andalso near 1e~12 (ColorSpace.linearToSrgb (ColorSpace.srgbToLinear 1.4), 1.4))
    end

  fun matricesAndBradford () =
    let
      val m = ((2.0, 1.0, 0.0), (0.0, 3.0, 1.0), (1.0, 0.0, 4.0))
      val singular = ((1.0, 2.0, 3.0), (2.0, 4.0, 6.0), (0.0, 1.0, 1.0))
      val invOpt = ColorSpace.mat3Invert m
      val prodOk =
        case invOpt of
          NONE => false
        | SOME inv =>
            let
              val ((a00, a01, a02), (a10, a11, a12), (a20, a21, a22)) =
                ColorSpace.mat3MulMat (m, inv)
            in
              near3 1e~12 ((a00, a01, a02), (1.0, 0.0, 0.0))
              andalso near3 1e~12 ((a10, a11, a12), (0.0, 1.0, 0.0))
              andalso near3 1e~12 ((a20, a21, a22), (0.0, 0.0, 1.0))
            end

      val d65Ch = ColorSpace.xyToXyz (0.3127, 0.3290)
      val fwdIcc = ColorSpace.bradfordMatrix (d65Ch, ColorSpace.d50Icc)
      val invIcc = ColorSpace.bradfordMatrix (ColorSpace.d50Icc, d65Ch)
      val adaptedWhite = ColorSpace.mat3MulVec (fwdIcc, d65Ch)
      val sample = (0.4, 0.5, 0.3)
      val roundTripped = ColorSpace.mat3MulVec (invIcc, ColorSpace.mat3MulVec (fwdIcc, sample))

      val mSrgbIcc = ColorSpace.rgbPrimariesToD50 {
        red = (0.64, 0.33), green = (0.30, 0.60), blue = (0.15, 0.06),
        white = (0.3127, 0.3290), d50 = ColorSpace.d50Icc
      }
      val mSrgbCss = ColorSpace.rgbPrimariesToD50 {
        red = (0.64, 0.33), green = (0.30, 0.60), blue = (0.15, 0.06),
        white = (0.3127, 0.3290), d50 = ColorSpace.d50Css
      }
      val whiteIcc = ColorSpace.mat3MulVec (mSrgbIcc, (1.0, 1.0, 1.0))
      val whiteCss = ColorSpace.mat3MulVec (mSrgbCss, (1.0, 1.0, 1.0))
    in
      check ("mat3Invert recovers identity product", prodOk);
      check ("mat3Invert returns NONE on singular matrix",
             not (Option.isSome (ColorSpace.mat3Invert singular)));
      check ("Bradford maps src white to dst white",
             near3 1e~12 (adaptedWhite, ColorSpace.d50Icc));
      check ("Bradford forward/inverse round-trip",
             near3 1e~12 (roundTripped, sample));
      check ("rgbPrimariesToD50 maps (1,1,1) to d50Icc",
             near3 1e~12 (whiteIcc, ColorSpace.d50Icc));
      check ("rgbPrimariesToD50 maps (1,1,1) to d50Css",
             near3 1e~12 (whiteCss, ColorSpace.d50Css))
    end

  fun labOklabCmyk () =
    let
      val labWcss = ColorSpace.xyzToLab ColorSpace.d50Css ColorSpace.d50Css
      val labWicc = ColorSpace.xyzToLab ColorSpace.d50Icc ColorSpace.d50Icc
      val labBlack = ColorSpace.xyzToLab ColorSpace.d50Icc (0.0, 0.0, 0.0)
      val xyzBlack = ColorSpace.labToXyz ColorSpace.d50Icc (0.0, 0.0, 0.0)
      val xyzSample = (0.31, 0.42, 0.19)
      val rtIcc = ColorSpace.labToXyz ColorSpace.d50Icc (ColorSpace.xyzToLab ColorSpace.d50Icc xyzSample)
      val rtCss = ColorSpace.labToXyz ColorSpace.d50Css (ColorSpace.xyzToLab ColorSpace.d50Css xyzSample)
      val okSample = (0.25, 0.60, 0.15)
      val okNeg = (~0.15, 0.70, ~0.05)
      val okRt = ColorSpace.oklabToLinSrgb (ColorSpace.linSrgbToOklab okSample)
      val okNegRt = ColorSpace.oklabToLinSrgb (ColorSpace.linSrgbToOklab okNeg)
      val cmyk = ColorSpace.srgbToDeviceCmyk (0.2, 0.5, 0.8)
      val rgbBack = ColorSpace.deviceCmykToSrgb cmyk
    in
      check ("d50Css white maps to Lab (100, 0, 0)", near3 1e~10 (labWcss, (100.0, 0.0, 0.0)));
      check ("d50Icc white maps to Lab (100, 0, 0)", near3 1e~10 (labWicc, (100.0, 0.0, 0.0)));
      check ("black maps to Lab (0, 0, 0) and back to (0, 0, 0)",
             near3 1e~12 (labBlack, (0.0, 0.0, 0.0))
             andalso near3 1e~12 (xyzBlack, (0.0, 0.0, 0.0)));
      check ("Lab round-trip under d50Icc", near3 1e~10 (rtIcc, xyzSample));
      check ("Lab round-trip under d50Css", near3 1e~10 (rtCss, xyzSample));
      check ("Oklab positive round-trip", near3 1e~9 (okRt, okSample));
      check ("Oklab signed-cbrt negative round-trip", near3 1e~9 (okNegRt, okNeg));
      check ("Device CMYK round-trip", near3 1e~12 (rgbBack, (0.2, 0.5, 0.8)))
    end

  fun numericRobustness () =
    let
      val nanVal = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val smallM = ((1e~6, 0.0, 0.0), (0.0, 1e~6, 0.0), (0.0, 0.0, 1e~6))
      val hugeM = ((1e150, 0.0, 0.0), (0.0, 1e150, 0.0), (0.0, 0.0, 1e150))
      val nanM = ((nanVal, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))
      fun checkDiagInv (m, expected) =
        case ColorSpace.mat3Invert m of
          NONE => false
        | SOME ((a, _, _), (_, e, _), (_, _, k)) =>
            near (Real.abs expected * 1e~12) (a, expected)
            andalso near (Real.abs expected * 1e~12) (e, expected)
            andalso near (Real.abs expected * 1e~12) (k, expected)
      fun allFinite3 (a, b, c) = Real.isFinite a andalso Real.isFinite b andalso Real.isFinite c
      fun allFiniteMat ((a, b, c), (d, e, f), (g, h, k)) =
        allFinite3 (a, b, c) andalso allFinite3 (d, e, f) andalso allFinite3 (g, h, k)
      val (cc, cm, cy, ck) = ColorSpace.srgbToDeviceCmyk (posInf, 0.0, 0.0)
    in
      check ("mat3Invert scales well-conditioned 1e-6*I", checkDiagInv (smallM, 1e6));
      check ("mat3Invert scales well-conditioned 1e150*I without det overflow", checkDiagInv (hugeM, 1e~150));
      check ("mat3Invert returns NONE on NaN matrix", not (Option.isSome (ColorSpace.mat3Invert nanM)));
      check ("xyToXyz handles y=0 and NaN without NaN/inf",
             allFinite3 (ColorSpace.xyToXyz (0.3, 0.0))
             andalso allFinite3 (ColorSpace.xyToXyz (nanVal, 0.3)));
      check ("bradfordMatrix handles zero white point without NaN",
             allFiniteMat (ColorSpace.bradfordMatrix ((0.0, 0.0, 0.0), ColorSpace.d50Css)));
      check ("xyzToLab and labToXyz handle zero/NaN white points without NaN",
             allFinite3 (ColorSpace.xyzToLab (0.0, 0.0, 0.0) (0.5, 0.5, 0.5))
             andalso allFinite3 (ColorSpace.labToXyz (nanVal, 1.0, 1.0) (50.0, 10.0, ~10.0)));
      check ("linSrgbToOklab sanitizes non-finite inputs",
             allFinite3 (ColorSpace.linSrgbToOklab (nanVal, posInf, 0.5)));
      check ("srgbToDeviceCmyk clamps +inf channel to 1.0",
             near 1e~12 (cc, 0.0) andalso near 1e~12 (cm, 1.0)
             andalso near 1e~12 (cy, 1.0) andalso near 1e~12 (ck, 0.0))
    end

  val tests =
    Test.describe "color/color_space"
      [Test.it "white-points" whitePoints,
       Test.it "srgb-luts" srgbLuts,
       Test.it "matrices-and-bradford" matricesAndBradford,
       Test.it "lab-oklab-cmyk" labOklabCmyk,
       Test.it "numeric-robustness" numericRobustness]
end

structure ColorSpaceTestsMain =
  Main (struct val name = "color/color_space" val tests = ColorSpaceTests.tests end)
val () = ColorSpaceTestsMain.main ()
