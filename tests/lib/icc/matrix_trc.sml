(* libraries: test/unit unicode color *)
(* ICC: Matrix-TRC RGB, Gray-TRC (XYZ and Lab PCS), cross-profile transforms
   (sRGB, Linear sRGB, Display P3, Adobe RGB 1998, sGray), Color library
   agreement, and AbsoluteColorimetric media white-point scaling. *)
structure IccMatrixTrcTests =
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

  fun encXyz (x, y, z) =
    Word8Vector.concat [enc4 "XYZ ", zeros 4, encS15Fixed16 x, encS15Fixed16 y, encS15Fixed16 z]

  fun buildV4 (devCls, dataSp, pcsSp, tags) =
    let
      val tagCount = List.length tags
      val startOff = 132 + 12 * tagCount
      fun lay ([], cur, ents, datas) = (cur, List.rev ents, List.rev datas)
        | lay ((s, payload) :: rest, cur, ents, datas) =
            let
              val sz = Word8Vector.length payload
              val padded = pad4 payload
            in
              lay (rest, cur + Word8Vector.length padded,
                   (s, cur, sz) :: ents, padded :: datas)
            end
      val (totalSz, ents, datas) = lay (tags, startOff, [], [])
      val hdr = Word8Vector.concat [
        be32 totalSz, zeros 4,
        Word8Vector.fromList [0w4, 0wx40, 0w0, 0w0],
        enc4 devCls, enc4 dataSp, enc4 pcsSp,
        zeros 12, enc4 "acsp", zeros 24, be32 0,
        be32 0x0000F6D6, be32 0x00010000, be32 0x0000D32D,
        zeros 48
      ]
      val tbl = Word8Vector.concat (
        be32 tagCount ::
        List.map (fn (s, off, sz) => Word8Vector.concat [enc4 s, be32 off, be32 sz]) ents)
    in
      Icc.parse (Word8Vector.concat (hdr :: tbl :: datas))
    end

  fun canonicalTransforms () =
    let
      val srgb = Icc.srgbProfile ()
      val lin = Icc.linearSrgbProfile ()
      val p3 = Icc.displayP3Profile ()
      val adobe = Icc.adobeRgb1998Profile ()
      val gray = Icc.sgrayProfile ()

      val wSrgb = Icc.toPcsXyz (srgb, Icc.RelativeColorimetric) (Vector.fromList [1.0, 1.0, 1.0])
      val wP3 = Icc.toPcsXyz (p3, Icc.RelativeColorimetric) (Vector.fromList [1.0, 1.0, 1.0])
      val wAdobe = Icc.toPcsXyz (adobe, Icc.RelativeColorimetric) (Vector.fromList [1.0, 1.0, 1.0])
      val wGray = Icc.toPcsXyz (gray, Icc.RelativeColorimetric) (Vector.fromList [1.0])

      (* sRGB -> Linear sRGB matches lib/color Color.toLinearRgb *)
      val srgbToLin = Icc.createTransform {src = srgb, dst = lin, intent = Icc.RelativeColorimetric}
      val (lr, lg, lb) = Icc.applyRgb srgbToLin (0.2, 0.5, 0.8)
      val cLin = Color.toLinearRgb (Color.fromSrgb {r = 0.2, g = 0.5, b = 0.8, a = 1.0})

      (* sRGB pure red (1, 0, 0) in Display P3 has lower R and non-zero G (~0.9175, 0.2003, 0.1386) *)
      val srgbToP3 = Icc.createTransform {src = srgb, dst = p3, intent = Icc.RelativeColorimetric}
      val p3ToSrgb = Icc.createTransform {src = p3, dst = srgb, intent = Icc.RelativeColorimetric}
      val (p3r, p3g, p3b) = Icc.applyRgb srgbToP3 (1.0, 0.0, 0.0)
      val (rtR, rtG, rtB) = Icc.applyRgb p3ToSrgb (p3r, p3g, p3b)

      (* sRGB -> AdobeRGB1998 -> sRGB round-trip *)
      val srgbToAdobe = Icc.createTransform {src = srgb, dst = adobe, intent = Icc.RelativeColorimetric}
      val adobeToSrgb = Icc.createTransform {src = adobe, dst = srgb, intent = Icc.RelativeColorimetric}
      val (ar, ag, ab) = Icc.applyRgb srgbToAdobe (0.3, 0.7, 0.4)
      val (br, bg, bb) = Icc.applyRgb adobeToSrgb (ar, ag, ab)

      (* sRGB -> sGray luminance check: pure green (0, 1, 0) -> Y ~ 0.7169 -> sGray ~ 0.863 *)
      val srgbToGray = Icc.createTransform {src = srgb, dst = gray, intent = Icc.RelativeColorimetric}
      val gGreen = Vector.sub (Icc.applyTransform srgbToGray (Vector.fromList [0.0, 1.0, 0.0]), 0)
      val gMid = Vector.sub (Icc.applyTransform srgbToGray (Vector.fromList [0.5, 0.5, 0.5]), 0)
    in
      check ("sRGB white maps exactly to ICC D50",
             near 1e~6 (#x wSrgb, 63190.0 / 65536.0)
             andalso near 1e~6 (#y wSrgb, 1.0)
             andalso near 1e~6 (#z wSrgb, 54061.0 / 65536.0));
      check ("Display P3 white maps exactly to ICC D50",
             near 1e~6 (#x wP3, 63190.0 / 65536.0)
             andalso near 1e~6 (#y wP3, 1.0)
             andalso near 1e~6 (#z wP3, 54061.0 / 65536.0));
      check ("AdobeRGB white maps exactly to ICC D50",
             near 1e~6 (#x wAdobe, 63190.0 / 65536.0)
             andalso near 1e~6 (#y wAdobe, 1.0)
             andalso near 1e~6 (#z wAdobe, 54061.0 / 65536.0));
      check ("sGray white maps exactly to ICC D50",
             near 1e~6 (#x wGray, 63190.0 / 65536.0)
             andalso near 1e~6 (#y wGray, 1.0)
             andalso near 1e~6 (#z wGray, 54061.0 / 65536.0));
      check ("sRGB->LinearSRgb matches Color.toLinearRgb",
             near 1e~4 (lr, #r cLin) andalso near 1e~4 (lg, #g cLin) andalso near 1e~4 (lb, #b cLin));
      check ("sRGB red in Display P3 matches known gamut coordinates",
             near 2e~3 (p3r, 0.9175) andalso near 2e~3 (p3g, 0.2003) andalso near 2e~3 (p3b, 0.1386));
      check ("sRGB -> P3 -> sRGB red round-trips",
             near 1e~4 (rtR, 1.0) andalso near 1e~4 (rtG, 0.0) andalso near 1e~4 (rtB, 0.0));
      check ("sRGB -> AdobeRGB -> sRGB round-trips",
             near 1e~4 (br, 0.3) andalso near 1e~4 (bg, 0.7) andalso near 1e~4 (bb, 0.4));
      check ("sRGB neutral 0.5 -> sGray 0.5", near 1e~4 (gMid, 0.5));
      check ("sRGB green -> sGray luminance > 0.85", gGreen > 0.85 andalso gGreen < 0.88)
    end

  fun grayLabAndAbsoluteColorimetric () =
    let
      (* Synthetic GRAY -> Lab profile with identity kTRC (mirrors Gray-CIE_L.icc) *)
      val kId = Word8Vector.concat [enc4 "curv", zeros 4, be32 0]
      val pGrayLab = buildV4 ("mntr", "GRAY", "Lab ",
                              [("wtpt", encXyz (63190.0 / 65536.0, 1.0, 54061.0 / 65536.0)),
                               ("kTRC", kId)])
      (* g = 0.5 -> L* = 50.0 -> Y = ((50+16)/116)^3 = 0.1841865 *)
      val xyz50 = Icc.toPcsXyz (pGrayLab, Icc.RelativeColorimetric) (Vector.fromList [0.5])
      val gBack = Vector.sub (Icc.fromPcsXyz (pGrayLab, Icc.RelativeColorimetric) xyz50, 0)

      (* Synthetic v4 Output-like Gray profile with warm paper white point (0.80, 0.82, 0.65) *)
      val pPaper = buildV4 ("prtr", "GRAY", "XYZ ",
                            [("wtpt", encXyz (0.80, 0.82, 0.65)),
                             ("kTRC", kId)])
      val wRel = Icc.toPcsXyz (pPaper, Icc.RelativeColorimetric) (Vector.fromList [1.0])
      val wAbs = Icc.toPcsXyz (pPaper, Icc.AbsoluteColorimetric) (Vector.fromList [1.0])
      val gAbsBack = Vector.sub (Icc.fromPcsXyz (pPaper, Icc.AbsoluteColorimetric) wAbs, 0)
    in
      check ("GRAY->Lab g=0.5 yields Y=0.184187",
             near 1e~5 (#y xyz50, 0.1841865)
             andalso near 1e~5 (#x xyz50, 0.1841865 * 63190.0 / 65536.0));
      check ("GRAY->Lab round-trip at g=0.5", near 1e~5 (gBack, 0.5));
      check ("RelativeColorimetric maps white to D50",
             near 1e~5 (#x wRel, 63190.0 / 65536.0)
             andalso near 1e~5 (#y wRel, 1.0)
             andalso near 1e~5 (#z wRel, 54061.0 / 65536.0));
      check ("AbsoluteColorimetric scales white to media white point (0.80, 0.82, 0.65)",
             near 1e~4 (#x wAbs, 0.80)
             andalso near 1e~4 (#y wAbs, 0.82)
             andalso near 1e~4 (#z wAbs, 0.65));
      check ("AbsoluteColorimetric inverse round-trips media white to 1.0",
             near 1e~5 (gAbsBack, 1.0))
    end

  val tests =
    Test.describe "icc/matrix_trc"
      [Test.it "canonical-transforms" canonicalTransforms,
       Test.it "gray-lab-and-absolute-colorimetric" grayLabAndAbsoluteColorimetric]
end

structure IccMatrixTrcTestsMain =
  Main (struct val name = "icc/matrix_trc" val tests = IccMatrixTrcTests.tests end)
val () = IccMatrixTrcTestsMain.main ()
