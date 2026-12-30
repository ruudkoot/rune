(* libraries: test/unit unicode color *)
(* ICC: tone reproduction curves -- curveType ('curv' count 0 identity, count 1
   u8Fixed8 gamma, count >= 2 LUT with linear interpolation and monotonic
   binary-search inverse with flat plateau handling) and parametricCurveType
   ('para' function types 0..4 forward and exact analytical inverse). *)
structure IccCurvesTests =
struct
  val check = Expect.that

  fun near (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun w8 (n : int) = Word8.fromInt (n mod 256)
  fun be16 (n : int) = Word8Vector.fromList [w8 (n div 256), w8 n]
  fun be32 (n : int) =
    Word8Vector.fromList [w8 (n div 16777216), w8 (n div 65536), w8 (n div 256), w8 n]
  fun enc4 (s : string) =
    Word8Vector.tabulate (4, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))
  fun zeros n = Word8Vector.tabulate (n, fn _ => 0w0)
  fun pad4 v =
    let val r = Word8Vector.length v mod 4
    in if r = 0 then v else Word8Vector.concat [v, zeros (4 - r)]
    end

  fun encS15Fixed16 (x : real) : Word8Vector.vector =
    let
      val f = Real.realFloor x
      val frac = Real.round ((x - f) * 65536.0)
      val (hi0, lo0) =
        if frac >= 65536 then (Real.trunc f + 1, frac - 65536)
        else if frac < 0 then (Real.trunc f - 1, frac + 65536)
        else (Real.trunc f, frac)
      val hiU = if hi0 < 0 then hi0 + 65536 else hi0
    in
      Word8Vector.fromList [w8 (hiU div 256), w8 hiU, w8 (lo0 div 256), w8 lo0]
    end

  fun encPara (ft : int, params : real list) : Word8Vector.vector =
    Word8Vector.concat (
      enc4 "para" :: zeros 4 :: be16 ft :: zeros 2 ::
      List.map encS15Fixed16 params)

  fun encCurvIdentity () =
    Word8Vector.concat [enc4 "curv", zeros 4, be32 0]

  fun encCurvGamma (u8f8 : int) =
    Word8Vector.concat [enc4 "curv", zeros 4, be32 1, be16 u8f8]

  fun encCurvTable (vals : int list) =
    Word8Vector.concat (enc4 "curv" :: zeros 4 :: be32 (List.length vals) ::
                        List.map be16 vals)

  (* Build a minimal v4 Gray->XYZ profile carrying a single kTRC curve tag. *)
  fun makeGrayProfile (trcTag : Word8Vector.vector) : Icc.profile =
    let
      val wtpt = Word8Vector.concat [
        enc4 "XYZ ", zeros 4,
        be32 0x0000F6D6, be32 0x00010000, be32 0x0000D32D
      ]
      val tags = [("wtpt", wtpt), ("kTRC", trcTag)]
      val startOff = 132 + 12 * 2
      val off0 = startOff
      val sz0 = Word8Vector.length wtpt
      val p0 = pad4 wtpt
      val off1 = off0 + Word8Vector.length p0
      val sz1 = Word8Vector.length trcTag
      val p1 = pad4 trcTag
      val totalSz = off1 + Word8Vector.length p1
      val hdr = Word8Vector.concat [
        be32 totalSz, zeros 4,
        Word8Vector.fromList [0w4, 0wx40, 0w0, 0w0],
        enc4 "mntr", enc4 "GRAY", enc4 "XYZ ",
        zeros 12, enc4 "acsp", zeros 24, be32 0,
        be32 0x0000F6D6, be32 0x00010000, be32 0x0000D32D,
        zeros 48
      ]
      val tbl = Word8Vector.concat [
        be32 2,
        enc4 "wtpt", be32 off0, be32 sz0,
        enc4 "kTRC", be32 off1, be32 sz1
      ]
    in
      Icc.parse (Word8Vector.concat [hdr, tbl, p0, p1])
    end

  fun evalGray p x =
    #y (Icc.toPcsXyz (p, Icc.RelativeColorimetric) (Vector.fromList [x]))

  fun invGray p y =
    Vector.sub (Icc.fromPcsXyz (p, Icc.RelativeColorimetric)
                  {x = y * 0.96420288, y = y, z = y * 0.82490540}, 0)

  fun testCurvVariants () =
    let
      val pId = makeGrayProfile (encCurvIdentity ())
      (* Gamma 2.2 = 563/256 = 2.19921875 (0x0233) *)
      val pGam = makeGrayProfile (encCurvGamma 563)
      val gVal = 563.0 / 256.0
      (* 256-entry square curve y = x^2 *)
      val sqEntries = List.tabulate (256, fn i =>
        let val x = Real.fromInt i / 255.0
        in Real.round (x * x * 65535.0)
        end)
      val pTbl = makeGrayProfile (encCurvTable sqEntries)
      (* Table with an interior flat plateau at y = 0.5 across indices 2, 3, 4 (of 0..6) *)
      val pFlat = makeGrayProfile (encCurvTable [0, 16384, 32768, 32768, 32768, 49152, 65535])
    in
      check ("curv count=0 identity forward", near 1e~9 (evalGray pId 0.37, 0.37));
      check ("curv count=0 identity inverse", near 1e~9 (invGray pId 0.37, 0.37));
      check ("curv count=1 gamma forward",
             near 1e~6 (evalGray pGam 0.5, Math.pow (0.5, gVal)));
      check ("curv count=1 gamma round-trip",
             near 1e~6 (invGray pGam (evalGray pGam 0.42), 0.42));
      check ("curv table forward interpolation",
             near 1e~4 (evalGray pTbl 0.5, 0.25));
      check ("curv table binary-search inverse",
             near 1e~3 (invGray pTbl 0.25, 0.5));
      check ("curv table endpoints 0 and 1",
             near 1e~6 (invGray pTbl 0.0, 0.0) andalso near 1e~6 (invGray pTbl 1.0, 1.0));
      check ("curv flat plateau midpoint inverse",
             near 1e~4 (invGray pFlat (32768.0 / 65535.0), 0.5))
    end

  fun testParaAllTypes () =
    let
      (* Type 0: Y = X^2.2 *)
      val p0 = makeGrayProfile (encPara (0, [2.2]))
      (* Type 1: Y = (aX + b)^g for X >= -b/a else 0; a=1.2, b=-0.2, g=2.0 -> threshold X=1/6 *)
      val p1 = makeGrayProfile (encPara (1, [2.0, 1.2, ~0.2]))
      (* Type 2: Y = (aX + b)^g + c for X >= -b/a else c; a=1.0, b=-0.1, c=0.1, g=2.0 *)
      val p2 = makeGrayProfile (encPara (2, [2.0, 1.0, ~0.1, 0.1]))
      (* Type 3: exact IEC 61966-2-1 sRGB *)
      val p3 = makeGrayProfile (encPara (3, [2.4, 1.0 / 1.055, 0.055 / 1.055, 1.0 / 12.92, 0.04045]))
      (* Type 4: full 7-parameter curve (sRGB-like with offset e=0.02, f=0.01) *)
      val p4 = makeGrayProfile (encPara (4, [2.0, 0.9, 0.1, 0.5, 0.2, 0.032, 0.01]))
      val samples = [0.0, 0.02, 0.04045, 0.1, 0.25, 0.5, 0.75, 1.0]
    in
      check ("para type 0 forward at 0.5",
             near 1e~4 (evalGray p0 0.5, Math.pow (0.5, 2.2)));
      check ("para type 0 round-trip",
             List.all (fn x => near 1e~4 (invGray p0 (evalGray p0 x), x)) samples);
      check ("para type 1 below threshold is 0",
             near 1e~6 (evalGray p1 0.1, 0.0));
      check ("para type 1 above threshold forward & inverse",
             let
               val x = 0.6
               val y = evalGray p1 x
               val expY = Math.pow (1.2 * x - 0.2, 2.0)
             in
               near 1e~4 (y, expY) andalso near 1e~4 (invGray p1 y, x)
             end);
      check ("para type 2 below threshold is c",
             near 1e~4 (evalGray p2 0.05, 0.1));
      check ("para type 2 above threshold forward & inverse",
             let
               val x = 0.7
               val y = evalGray p2 x
               val expY = Math.pow (x - 0.1, 2.0) + 0.1
             in
               near 1e~4 (y, expY) andalso near 1e~4 (invGray p2 y, x)
             end);
      check ("para type 3 sRGB linear toe at 0.02",
             near 1e~5 (evalGray p3 0.02, 0.02 / 12.92));
      check ("para type 3 sRGB power segment at 0.5",
             near 1e~4 (evalGray p3 0.5, 0.21404114));
      check ("para type 3 round-trip across all samples",
             List.all (fn x => near 1e~4 (invGray p3 (evalGray p3 x), x)) samples);
      check ("para type 4 below d=0.2 uses c*X+f",
             near 1e~4 (evalGray p4 0.1, 0.5 * 0.1 + 0.01));
      check ("para type 4 above d=0.2 uses (a*X+b)^g+e",
             near 1e~4 (evalGray p4 0.6, Math.pow (0.9 * 0.6 + 0.1, 2.0) + 0.032));
      check ("para type 4 round-trip below and above threshold",
             List.all (fn x => near 1e~4 (invGray p4 (evalGray p4 x), x))
               [0.05, 0.15, 0.25, 0.5, 0.8])
    end

  fun testCurveEdgeCases () =
    let
      (* Descending table y = 1 - x: inverse must map y -> 1 - y cleanly *)
      val descEntries = List.tabulate (17, fn i => Real.round ((1.0 - Real.fromInt i / 16.0) * 65535.0))
      val pDesc = makeGrayProfile (encCurvTable descEntries)
      (* Non-monotonic untrusted table: must NOT raise Subscript on inverse *)
      val nonMono = makeGrayProfile (encCurvTable [6554, 58982, 6554, 32768, 52429])
      val invNonMono = invGray nonMono 0.5
      (* Positive infinity must clamp to 1.0 (white), not 0.0 (black)! *)
      val pId = makeGrayProfile (encCurvIdentity ())
      val yPosInf = evalGray pId Real.posInf
      val yNegInf = evalGray pId Real.negInf
      val yNan = evalGray pId (0.0 / 0.0)
      (* Para0 with negative gamma overflowing Math.pow to posInf clamps to 1.0 *)
      val pNegG = makeGrayProfile (encPara (0, [~1000.0]))
      val yOverflow = evalGray pNegG 0.25
    in
      check ("descending curv table inverse",
             near 1e~4 (invGray pDesc 0.25, 0.75)
             andalso near 1e~4 (invGray pDesc 0.75, 0.25)
             andalso near 1e~6 (invGray pDesc 0.0, 1.0)
             andalso near 1e~6 (invGray pDesc 1.0, 0.0));
      check ("non-monotonic curv table inverse stays in [0, 1]",
             Real.isFinite invNonMono andalso invNonMono >= 0.0 andalso invNonMono <= 1.0);
      check ("IEEE 754 posInf clamps to 1.0, negInf and NaN to 0.0",
             near 1e~9 (yPosInf, 1.0)
             andalso near 1e~9 (yNegInf, 0.0)
             andalso near 1e~9 (yNan, 0.0));
      check ("Para0 overflow to posInf clamps to 1.0",
             near 1e~9 (yOverflow, 1.0))
    end

  val tests =
    Test.describe "icc/curves"
      [Test.it "curv-variants" testCurvVariants,
       Test.it "para-types-0-to-4" testParaAllTypes,
       Test.it "curve-edge-cases" testCurveEdgeCases]
end

structure IccCurvesTestsMain =
  Main (struct val name = "icc/curves" val tests = IccCurvesTests.tests end)
val () = IccCurvesTestsMain.main ()
