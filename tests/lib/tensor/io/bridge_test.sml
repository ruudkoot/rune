(* libraries: test/unit image audio relation math/realinf tensor tensor/io *)
(* Black-box acceptance tests for TensorBridge:
   Image.t (Hwc/Chw, U8/F32/F64, Bgra8, Indexed8, Gray16 rejection on U8),
   Audio.t (Interleaved/Planar, fromAudioF64/fromAudioF32/toAudioF64),
   RelCol (zero-copy fromRelColF64/toRelColF64, null/non-real rejections),
   and RealBall/ComplexBall/BallLinAlg round-trips + Ball tensor matmul. *)
structure TensorBridgeTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure T = Tensor
  structure TB = TensorBridge
  structure RB = RealBall
  structure CB = ComplexBall
  structure BL = BallLinAlg

  val check = Expect.that

  fun expectErr (label, codeExpected, f) =
    Expect.raises (label, fn E.TensorError {code, ...} => code = codeExpected | _ => false, f)

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testImageBridges () =
    let
      (* 2x2 Rgb8 image *)
      val rgbBytes = Word8Vector.fromList [
        0w10, 0w20, 0w30,  0w40, 0w50, 0w60,
        0w70, 0w80, 0w90,  0w100, 0w110, 0w120
      ]
      val imgRgb = Image.fromBytes {
        width = 2, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = rgbBytes
      }
      val tHwc = TB.fromImageU8 TB.Hwc imgRgb
      val tChw = TB.fromImageU8 TB.Chw imgRgb
      val imgBackHwc = TB.toImageU8 {order = TB.Hwc, colorSpace = Image.SRgb, alpha = Image.Opaque} tHwc
      val imgBackChw = TB.toImageU8 {order = TB.Chw, colorSpace = Image.SRgb, alpha = Image.Opaque} tChw

      (* Bgra8 -> RGBA logical resolution *)
      val bgraImg = Image.fromBytes {
        width = 1, height = 1, layout = Image.Bgra8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w30, 0w20, 0w10, 0w200]
      }
      val bgraT = TB.fromImageU8 TB.Hwc bgraImg

      (* Indexed8 palette expansion *)
      val pal = Word8Vector.fromList [0w1, 0w2, 0w3, 0w255,  0w10, 0w20, 0w30, 0w128]
      val idxImg = Image.fromBytes {
        width = 2, height = 1, layout = Image.Indexed8 pal,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w1, 0w0]
      }
      val idxT = TB.fromImageU8 TB.Hwc idxImg

      (* Float32 & Float64 image bridges + 16-bit image rejection on fromImageU8 *)
      val f32T = TB.fromImageF32 TB.Chw imgRgb
      val f64T = TB.fromImageF64 TB.Hwc imgRgb
      val img16 = Image.fromBytes {
        width = 1, height = 1, layout = Image.Gray16,
        colorSpace = Image.LinearGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w0, 0wx80]
      }
      val f64From16 = TB.fromImageF64 TB.Hwc img16
    in
      check ("Image Rgb8 Hwc/Chw round-trip shapes and bytes",
        T.shape tHwc = [2, 2, 3] andalso T.shape tChw = [3, 2, 2]
        andalso Image.toCompactBytes imgBackHwc = rgbBytes
        andalso Image.toCompactBytes imgBackChw = rgbBytes
        andalso T.get (tChw, [2, 1, 0]) = 0w90);
      check ("Image Bgra8 -> RGBA order",
        T.shape bgraT = [1, 1, 4]
        andalso T.toList bgraT = [0w10, 0w20, 0w30, 0w200]);
      check ("Image Indexed8 expands palette",
        T.shape idxT = [1, 2, 4]
        andalso T.toList idxT = [0w10, 0w20, 0w30, 0w128, 0w1, 0w2, 0w3, 0w255]);
      check ("fromImageF32 & fromImageF64 normalized",
        T.shape f32T = [3, 2, 2] andalso T.shape f64T = [2, 2, 3]
        andalso approx (1.0e~6, Real32.toLarge (T.get (f32T, [0, 0, 0])), 10.0 / 255.0)
        andalso approx (1.0e~12, T.get (f64T, [1, 1, 2]), 120.0 / 255.0)
        andalso T.shape f64From16 = [1, 1, 1]);
      expectErr ("fromImageU8 rejects 16-bit layout with UnsupportedDtype", E.UnsupportedDtype,
        fn () => TB.fromImageU8 TB.Hwc img16)
    end

  fun testAudioBridges () =
    let
      val aInter = Audio.tabulate {
        frames = 3, sampleRate = 48000, format = Audio.F64,
        layout = Audio.Stereo, packing = Audio.Interleaved
      } (fn (f, c) => if c = 0 then Real.fromInt f * 0.25 else ~0.5 + Real.fromInt f * 0.1)
      val aPlanar = Audio.repack Audio.Planar aInter

      val tInter64 = TB.fromAudioF64 aInter
      val tPlanar64 = TB.fromAudioF64 aPlanar
      val tInter32 = TB.fromAudioF32 aInter
      val aBackInter = TB.toAudioF64 {sampleRate = 48000, layout = Audio.Stereo, packing = Audio.Interleaved} tInter64
      val aBackPlanar = TB.toAudioF64 {sampleRate = 48000, layout = Audio.Stereo, packing = Audio.Planar} tPlanar64
    in
      check ("fromAudioF64 Interleaved [frames, ch] vs Planar [ch, frames]",
        T.shape tInter64 = [3, 2] andalso T.shape tPlanar64 = [2, 3]
        andalso T.shape tInter32 = [3, 2]
        andalso approx (1.0e~14, T.get (tInter64, [2, 0]), 0.5)
        andalso approx (1.0e~14, T.get (tPlanar64, [1, 2]), ~0.3)
        andalso approx (1.0e~6, Real32.toLarge (T.get (tInter32, [2, 1])), ~0.3));
      check ("toAudioF64 Interleaved & Planar round-trip",
        Audio.frameCount aBackInter = 3 andalso Audio.channelCount aBackInter = 2
        andalso approx (1.0e~14, Audio.getSampleF64 (aBackInter, 2, 0), 0.5)
        andalso approx (1.0e~14, Audio.getSampleF64 (aBackPlanar, 2, 1), ~0.3))
    end

  fun testRelColAndBallBridges () =
    let
      val cReal = RelCol.real "x"
      val cInt = RelCol.int "k"
      val rv = RealVector.fromList [1.5, ~2.25, 3.75, 4.0]
      val colData = RelCol.fromRealVector cReal rv
      val tFromCol = TB.fromRelColF64 colData
      val colBack = TB.toRelColF64 (cReal, tFromCol)
      val rvBack = RelCol.toRealVector cReal colBack
      val nullableCol = RelCol.fromOptList cReal [SOME 1.0, NONE, SOME 3.0]
      val intCol = RelCol.fromList cInt [1, 2, 3]

      (* RealBall & ComplexBall & BallLinAlg *)
      val prec = 128
      val rbDt = TB.realBallDtype prec
      val cbDt = TB.complexBallDtype prec
      val rbT = T.fromList rbDt ([2, 2], [RB.fromInt 1, RB.fromInt 2, RB.fromInt 3, RB.fromInt 4])
      val rbMat = TB.toBallMat rbT
      val rbBack = TB.fromBallMat prec rbMat
      val rbProd = Blas.matmul (rbT, rbT)
      val cbT = T.fromList cbDt ([2, 2], [
        CB.fromInt 1, CB.i,
        CB.zero, CB.fromInt 2
      ])
      val cbMat = TB.toComplexBallMat cbT
      val cbBack = TB.fromComplexBallMat prec cbMat
    in
      check ("RelCol zero-copy fromRelColF64 / toRelColF64",
        T.shape tFromCol = [4]
        andalso ListPair.all Real.== (T.toList tFromCol, [1.5, ~2.25, 3.75, 4.0])
        andalso RealVector.length rvBack = 4
        andalso Real.== (RealVector.sub (rvBack, 2), 3.75));
      expectErr ("fromRelColF64 rejects nullable column", E.InvalidFormat,
        fn () => TB.fromRelColF64 nullableCol);
      expectErr ("fromRelColF64 rejects non-real column", E.UnsupportedDtype,
        fn () => TB.fromRelColF64 intCol);
      expectErr ("toRelColF64 rejects 2-D tensor", E.ShapeMismatch,
        fn () => TB.toRelColF64 (cReal, T.zeros D.f64 [2, 2]));
      check ("RealBall & ComplexBall BallLinAlg round-trips + matmul",
        T.shape rbBack = [2, 2]
        andalso RB.overlaps (T.get (rbBack, [1, 1]), RB.fromInt 4)
        andalso RB.overlaps (T.get (rbProd, [0, 0]), RB.fromInt 7)
        andalso RB.overlaps (T.get (rbProd, [1, 1]), RB.fromInt 22)
        andalso BL.realRows rbMat = 2 andalso BL.realCols rbMat = 2
        andalso T.shape cbBack = [2, 2]
        andalso CB.overlaps (T.get (cbBack, [0, 1]), CB.i));
      expectErr ("realBallDtype non-positive prec raises InvalidShape", E.InvalidShape,
        fn () => TB.realBallDtype 0)
    end

  val tests =
    Test.describe "tensor/io/bridge"
      [Test.it "image-bridges" testImageBridges,
       Test.it "audio-bridges" testAudioBridges,
       Test.it "relcol-and-ball-bridges" testRelColAndBallBridges]
end

structure TensorBridgeTestsMain =
  Main (struct val name = "tensor/io/bridge" val tests = TensorBridgeTests.tests end)
val () = TensorBridgeTestsMain.main ()
