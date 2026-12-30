(* libraries: test/unit unicode color *)
(* ICC: multidimensional LUT pipelines -- mft1 (lut8Type), mft2 (lut16Type with
   v2 16-bit PCSLAB 0xFF00/256 scaling), mAB (lutAToBType with v4 16-bit PCSLAB
   0xFFFF/257 scaling and asymmetric grids), mBA (lutBToAType), all 6 simplices
   of Sakamoto tetrahedral 3D interpolation, 16-corner 4D CMYK interpolation,
   and DeviceLink direct transforms. *)
structure IccClutTests =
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

  val idMat3 = [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0]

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

  fun encMft1 (inC, outC, grid, mat, clutBytes : Word8Vector.vector) =
    let
      val idLut8 = Word8Vector.tabulate (256, fn i => w8 i)
      val inLuts = List.tabulate (inC, fn _ => idLut8)
      val outLuts = List.tabulate (outC, fn _ => idLut8)
    in
      Word8Vector.concat (
        [enc4 "mft1", zeros 4,
         Word8Vector.fromList [w8 inC, w8 outC, w8 grid, 0w0]]
        @ List.map encS15Fixed16 mat
        @ inLuts
        @ [clutBytes]
        @ outLuts)
    end

  fun encMft2 (inC, outC, grid, mat, clutU16 : int list) =
    let
      val idLut16 = Word8Vector.concat [be16 0, be16 65535]
      val inLuts = List.tabulate (inC, fn _ => idLut16)
      val outLuts = List.tabulate (outC, fn _ => idLut16)
      val clutBytes = Word8Vector.concat (List.map be16 clutU16)
    in
      Word8Vector.concat (
        [enc4 "mft2", zeros 4,
         Word8Vector.fromList [w8 inC, w8 outC, w8 grid, 0w0]]
        @ List.map encS15Fixed16 mat
        @ [be16 2, be16 2]
        @ inLuts
        @ [clutBytes]
        @ outLuts)
    end

  (* Test all 6 simplices of Sakamoto tetrahedral 3D interpolation on a 2x2x2
     CLUT with distinct non-linear corner values c000..c111. *)
  fun testSakamoto6Simplices () =
    let
      (* 8 corners of unit cube (ix, iy, iz) -> single test channel mapped to X, Y, Z *)
      val c000 = 0.05
      val c001 = 0.17
      val c010 = 0.23
      val c011 = 0.41
      val c100 = 0.31
      val c101 = 0.59
      val c110 = 0.73
      val c111 = 0.95
      val corners = [c000, c001, c010, c011, c100, c101, c110, c111]
      fun u16Of v = Real.round (v * 65535.0)
      val clutU16 = List.concat (List.map (fn v => [u16Of v, u16Of v, u16Of v]) corners)
      (* DeviceLink RGB -> RGB so normalized [0, 1] outputs come straight out *)
      val dl = buildV4 ("link", "RGB ", "RGB ",
                        [("A2B0", encMft2 (3, 3, 2, idMat3, clutU16))])
      val xf = Icc.createDeviceLinkTransform dl
      fun evalAt (fx, fy, fz) =
        let val (o0, _, _) = Icc.applyRgb xf (fx, fy, fz)
        in o0
        end
      (* 6 test points, one strictly inside each of the 6 Sakamoto simplices *)
      val s1 = (0.7, 0.4, 0.2) (* fx >= fy >= fz *)
      val e1 = c000 + 0.7 * (c100 - c000) + 0.4 * (c110 - c100) + 0.2 * (c111 - c110)

      val s2 = (0.7, 0.2, 0.4) (* fx >= fz > fy *)
      val e2 = c000 + 0.7 * (c100 - c000) + 0.4 * (c101 - c100) + 0.2 * (c111 - c101)

      val s3 = (0.4, 0.2, 0.7) (* fz > fx >= fy *)
      val e3 = c000 + 0.7 * (c001 - c000) + 0.4 * (c101 - c001) + 0.2 * (c111 - c101)

      val s4 = (0.2, 0.4, 0.7) (* fz >= fy > fx *)
      val e4 = c000 + 0.7 * (c001 - c000) + 0.4 * (c011 - c001) + 0.2 * (c111 - c011)

      val s5 = (0.2, 0.7, 0.4) (* fy > fz >= fx *)
      val e5 = c000 + 0.7 * (c010 - c000) + 0.4 * (c011 - c010) + 0.2 * (c111 - c011)

      val s6 = (0.4, 0.7, 0.2) (* fy > fx > fz *)
      val e6 = c000 + 0.7 * (c010 - c000) + 0.4 * (c110 - c010) + 0.2 * (c111 - c110)
    in
      check ("simplex 1 (fx >= fy >= fz)", near 1e~4 (evalAt s1, e1));
      check ("simplex 2 (fx >= fz > fy)", near 1e~4 (evalAt s2, e2));
      check ("simplex 3 (fz > fx >= fy)", near 1e~4 (evalAt s3, e3));
      check ("simplex 4 (fz >= fy > fx)", near 1e~4 (evalAt s4, e4));
      check ("simplex 5 (fy > fz >= fx)", near 1e~4 (evalAt s5, e5));
      check ("simplex 6 (fy > fx > fz)", near 1e~4 (evalAt s6, e6));
      check ("diagonal neutral line (0.5, 0.5, 0.5)",
             near 1e~4 (evalAt (0.5, 0.5, 0.5), 0.5 * (c000 + c111)))
    end

  (* Verify v2 mft2 (0xFF00 / 256) vs v4 mAB (0xFFFF / 257) 16-bit PCSLAB scaling! *)
  fun testV2VsV4PcsLabScaling () =
    let
      (* Target PCS Lab: L*=100.0, a*=0.0, b*=0.0 (which maps to D50 XYZ, Y=1.0).
         In v2 mft2: L*=100 -> 0xFF00 (65280), a*=0 -> 0x8000 (32768), b*=0 -> 0x8000 (32768).
         In v4 mAB : L*=100 -> 0xFFFF (65535), a*=0 -> 0x8080 (32896), b*=0 -> 0x8080 (32896). *)
      val mft2Clut = List.concat (List.tabulate (8, fn _ => [0xFF00, 0x8000, 0x8000]))
      val pMft2 = buildV4 ("prtr", "RGB ", "Lab ",
                           [("A2B0", encMft2 (3, 3, 2, idMat3, mft2Clut))])
      val xyzV2 = Icc.toPcsXyz (pMft2, Icc.Perceptual) (Vector.fromList [0.5, 0.5, 0.5])

      (* Build an mAB tag: offB = 32 (3 identity curv tags = 36 bytes), offCLUT = 68 *)
      val idCurv = Word8Vector.concat [enc4 "curv", zeros 4, be32 0]
      val bCurves = Word8Vector.concat [idCurv, idCurv, idCurv]
      val clutHdr = Word8Vector.concat [
        Word8Vector.fromList [0w2, 0w2, 0w2], zeros 13,
        Word8Vector.fromList [0w2, 0w0, 0w0, 0w0]  (* 16-bit precision *)
      ]
      val mabClutData = Word8Vector.concat (
        List.concat (List.tabulate (8, fn _ => [be16 0xFFFF, be16 0x8080, be16 0x8080])))
      val mabTag = Word8Vector.concat [
        enc4 "mAB ", zeros 4,
        Word8Vector.fromList [0w3, 0w3, 0w0, 0w0],
        be32 32,  (* offB *)
        be32 0,   (* offMatrix *)
        be32 0,   (* offM *)
        be32 68,  (* offCLUT *)
        be32 0,   (* offA *)
        bCurves,
        clutHdr,
        mabClutData
      ]
      val pMab = buildV4 ("prtr", "RGB ", "Lab ", [("A2B0", mabTag)])
      val xyzV4 = Icc.toPcsXyz (pMab, Icc.Perceptual) (Vector.fromList [0.5, 0.5, 0.5])
    in
      check ("mft2 v2 PCSLAB 0xFF00/0x8000/0x8000 maps exactly to D50 white",
             near 1e~4 (#x xyzV2, 63190.0 / 65536.0)
             andalso near 1e~4 (#y xyzV2, 1.0)
             andalso near 1e~4 (#z xyzV2, 54061.0 / 65536.0));
      check ("mAB v4 PCSLAB 0xFFFF/0x8080/0x8080 maps exactly to D50 white",
             near 1e~4 (#x xyzV4, 63190.0 / 65536.0)
             andalso near 1e~4 (#y xyzV4, 1.0)
             andalso near 1e~4 (#z xyzV4, 54061.0 / 65536.0))
    end

  (* Test 4D CMYK multilinear CLUT (mft1 + mBA) and full mAB/mBA pipelines
     including M curves, 3x3+3 matrix, asymmetric grids [3, 2, 4], and DeviceLink. *)
  fun test4DCmykAndMabMbaPipelines () =
    let
      (* 4D CMYK -> XYZ mft1: 2x2x2x2 CLUT encoding exact linear subtractive formula
         R = (1-C)*(1-K), G = (1-M)*(1-K), B = (1-Y)*(1-K) stored in u1Fixed15 XYZ! *)
      fun cmykCorner (ic, im, iy, ik) =
        let
          val c = Real.fromInt ic
          val m = Real.fromInt im
          val y = Real.fromInt iy
          val k = Real.fromInt ik
          val r = (1.0 - c) * (1.0 - k)
          val g = (1.0 - m) * (1.0 - k)
          val b = (1.0 - y) * (1.0 - k)
          (* Encode in u1Fixed15 8-bit: v * 32768 / 65535 * 255 *)
          fun toByte v = w8 (Real.round (v * (32768.0 / 65535.0) * 255.0))
        in
          [toByte r, toByte g, toByte b]
        end
      val clut4Bytes = Word8Vector.fromList (
        List.concat (List.tabulate (16, fn idx =>
          let
            val ic = (idx div 8) mod 2
            val im = (idx div 4) mod 2
            val iy = (idx div 2) mod 2
            val ik = idx mod 2
          in
            cmykCorner (ic, im, iy, ik)
          end)))
      val pCmyk = buildV4 ("prtr", "CMYK", "XYZ ",
                           [("A2B0", encMft1 (4, 3, 2, idMat3, clut4Bytes))])
      (* Test interior 4D point (0.2, 0.4, 0.6, 0.25):
         R = 0.8 * 0.75 = 0.60, G = 0.6 * 0.75 = 0.45, B = 0.4 * 0.75 = 0.30 *)
      val xyz4 = Icc.toPcsXyz (pCmyk, Icc.Perceptual) (Vector.fromList [0.2, 0.4, 0.6, 0.25])

      (* Full mAB pipeline with A curves (gamma 2), asymmetric 3x2x4 16-bit CLUT,
         M curves (identity), 3x3+3 matrix (scale 0.5 + offset 0.25), and B curves (identity) *)
      val gam2 = Word8Vector.concat [enc4 "para", zeros 4, be16 0, zeros 2, encS15Fixed16 2.0]
      val idCurv = Word8Vector.concat [enc4 "curv", zeros 4, be32 0]
      val bCurves = Word8Vector.concat [idCurv, idCurv, idCurv]  (* 36 bytes at 32 *)
      val mat34 = Word8Vector.concat (
        List.map encS15Fixed16 [
          0.5, 0.0, 0.0,
          0.0, 0.5, 0.0,
          0.0, 0.0, 0.5,
          0.25, 0.1, 0.0
        ]) (* 48 bytes at 68 *)
      val mCurves = Word8Vector.concat [idCurv, idCurv, idCurv]  (* 36 bytes at 116 *)
      val aCurves = Word8Vector.concat [gam2, gam2, gam2]        (* 48 bytes at 152 *)
      (* Asymmetric grid [3, 2, 4] identity CLUT at offset 200 *)
      val clutHdr = Word8Vector.concat [
        Word8Vector.fromList [0w3, 0w2, 0w4], zeros 13,
        Word8Vector.fromList [0w2, 0w0, 0w0, 0w0]
      ]
      val clutEntries =
        List.concat (List.tabulate (3 * 2 * 4, fn idx =>
          let
            val i0 = idx div 8
            val i1 = (idx div 4) mod 2
            val i2 = idx mod 4
            val u0 = Real.round (Real.fromInt i0 / 2.0 * 65535.0)
            val u1 = Real.round (Real.fromInt i1 * 65535.0)
            val u2 = Real.round (Real.fromInt i2 / 3.0 * 65535.0)
          in
            [be16 u0, be16 u1, be16 u2]
          end))
      val mabFull = Word8Vector.concat (
        [enc4 "mAB ", zeros 4,
         Word8Vector.fromList [0w3, 0w3, 0w0, 0w0],
         be32 32,  (* offB *)
         be32 68,  (* offMatrix *)
         be32 116, (* offM *)
         be32 200, (* offCLUT *)
         be32 152, (* offA *)
         bCurves, mat34, mCurves, aCurves, clutHdr]
        @ clutEntries)
      val pDlFull = buildV4 ("link", "RGB ", "RGB ", [("A2B0", mabFull)])
      val xfFull = Icc.createDeviceLinkTransform pDlFull
      (* Input (0.5, 0.5, 0.5) -> A (sq): (0.25, 0.25, 0.25) -> CLUT (id): (0.25, 0.25, 0.25)
         -> M (id) -> Matrix (0.5*x + bias): (0.375, 0.225, 0.125) -> B (id) *)
      val (fr, fg, fb) = Icc.applyRgb xfFull (0.5, 0.5, 0.5)

      (* mBA tag: PCS XYZ -> Device CMYK (B -> Matrix -> M -> CLUT 2x2x2 -> A) *)
      val mbaClutHdr = Word8Vector.concat [
        Word8Vector.fromList [0w2, 0w2, 0w2], zeros 13,
        Word8Vector.fromList [0w1, 0w0, 0w0, 0w0]  (* 8-bit precision *)
      ]
      (* Maps normalized XYZ (x, y, z) -> CMYK (1-x, 1-y, 1-z, 0) *)
      val mbaClutData = Word8Vector.fromList (
        List.concat (List.tabulate (8, fn idx =>
          let
            val ix = (idx div 4) mod 2
            val iy = (idx div 2) mod 2
            val iz = idx mod 2
          in
            [w8 ((1 - ix) * 255), w8 ((1 - iy) * 255), w8 ((1 - iz) * 255), 0w0]
          end)))
      val a4Curves = Word8Vector.concat [idCurv, idCurv, idCurv, idCurv] (* 48 bytes at 152 *)
      val idMat34 = Word8Vector.concat (
        List.map encS15Fixed16 [
          1.0, 0.0, 0.0,
          0.0, 1.0, 0.0,
          0.0, 0.0, 1.0,
          0.0, 0.0, 0.0
        ])
      val mbaTag = Word8Vector.concat [
        enc4 "mBA ", zeros 4,
        Word8Vector.fromList [0w3, 0w4, 0w0, 0w0],
        be32 32,  (* offB: 3 curves = 36B *)
        be32 68,  (* offMatrix: 48B *)
        be32 116, (* offM: 3 curves = 36B *)
        be32 200, (* offCLUT *)
        be32 152, (* offA: 4 curves = 48B *)
        bCurves, idMat34, mCurves, a4Curves, mbaClutHdr, mbaClutData
      ]
      val pMba = buildV4 ("prtr", "CMYK", "XYZ ", [("B2A0", mbaTag)])
      (* XYZ (1.0, 0.5, 0.0) -> u1Fixed15 (~0.5, ~0.25, 0.0) -> CMYK (~0.5, ~0.75, 1.0, 0.0) *)
      val cmykOut = Icc.fromPcsXyz (pMba, Icc.Perceptual) {x = 1.0, y = 0.5, z = 0.0}
    in
      check ("4D CMYK multilinear CLUT evaluates exact (1-C)*(1-K) etc.",
             near 0.01 (#x xyz4, 0.60)
             andalso near 0.01 (#y xyz4, 0.45)
             andalso near 0.01 (#z xyz4, 0.30));
      check ("full mAB A->asymmetric CLUT->M->Matrix->B pipeline",
             near 1e~3 (fr, 0.375)
             andalso near 1e~3 (fg, 0.225)
             andalso near 1e~3 (fb, 0.125));
      check ("full mBA B->Matrix->M->CLUT(8-bit)->A pipeline for CMYK",
             Vector.length cmykOut = 4
             andalso near 0.01 (Vector.sub (cmykOut, 0), 0.5)
             andalso near 0.01 (Vector.sub (cmykOut, 1), 0.75)
             andalso near 0.01 (Vector.sub (cmykOut, 2), 1.0)
             andalso near 0.01 (Vector.sub (cmykOut, 3), 0.0))
    end

  (* 15-channel grid=1 CLUT must evaluate instantaneously (no 2^15 blowup when delta=0). *)
  fun testGrid1AndHighDimClut () =
    let
      val clut15Bytes = Word8Vector.fromList [0w128, 0w64, 0w192]
      val p15 = buildV4 ("prtr", "FCLR", "XYZ ",
                         [("A2B0", encMft1 (15, 3, 1, idMat3, clut15Bytes))])
      val inp15 = Vector.tabulate (15, fn i => Real.fromInt i / 15.0)
      val xyz15 = Icc.toPcsXyz (p15, Icc.Perceptual) inp15
      val xyzMax = 65535.0 / 32768.0
    in
      check ("15-channel grid=1 mft1 evaluates without 2^15 blowup",
             near 1e~3 (#x xyz15, (128.0 / 255.0) * xyzMax)
             andalso near 1e~3 (#y xyz15, (64.0 / 255.0) * xyzMax)
             andalso near 1e~3 (#z xyz15, (192.0 / 255.0) * xyzMax))
    end

  val tests =
    Test.describe "icc/clut"
      [Test.it "sakamoto-6-simplices" testSakamoto6Simplices,
       Test.it "v2-vs-v4-pcslab-scaling" testV2VsV4PcsLabScaling,
       Test.it "4d-cmyk-and-mab-mba-pipelines" test4DCmykAndMabMbaPipelines,
       Test.it "grid1-and-highdim-clut" testGrid1AndHighDimClut]
end

structure IccClutTestsMain =
  Main (struct val name = "icc/clut" val tests = IccClutTests.tests end)
val () = IccClutTestsMain.main ()
