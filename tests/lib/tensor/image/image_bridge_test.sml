(* libraries: test/unit image tensor tensor/image *)
(* Black-box acceptance and regression tests for TensorImage:
   Image.t (Hwc/Chw, U8/F32/F64, Bgra8, Indexed8, GrayAlpha8, Float32x4,
   non-contiguous/flipped views, 0x0 rejection, and Gray16 rejection on U8). *)
structure TensorImageBridgeTests =
struct
  structure E = TensorError
  structure T = Tensor
  structure TI = TensorImage

  val check = Expect.that

  fun expectErr (label, codeExpected, f) =
    Expect.raises (label, fn E.TensorError {code, ...} => code = codeExpected | _ => false, f)

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testImageBridges () =
    let
      val rgbBytes = Word8Vector.fromList [
        0w10, 0w20, 0w30,  0w40, 0w50, 0w60,
        0w70, 0w80, 0w90,  0w100, 0w110, 0w120
      ]
      val imgRgb = Image.fromBytes {
        width = 2, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = rgbBytes
      }
      val tHwc = TI.fromImageU8 TI.Hwc imgRgb
      val tChw = TI.fromImageU8 TI.Chw imgRgb
      val imgBackHwc = TI.toImageU8 {order = TI.Hwc, colorSpace = Image.SRgb, alpha = Image.Opaque} tHwc
      val imgBackChw = TI.toImageU8 {order = TI.Chw, colorSpace = Image.SRgb, alpha = Image.Opaque} tChw

      val bgraImg = Image.fromBytes {
        width = 1, height = 1, layout = Image.Bgra8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w30, 0w20, 0w10, 0w200]
      }
      val bgraT = TI.fromImageU8 TI.Hwc bgraImg
      val bgraChw = TI.fromImageU8 TI.Chw bgraImg

      val pal = Word8Vector.fromList [0w1, 0w2, 0w3, 0w255,  0w10, 0w20, 0w30, 0w128]
      val idxImg = Image.fromBytes {
        width = 2, height = 1, layout = Image.Indexed8 pal,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w1, 0w0]
      }
      val idxT = TI.fromImageU8 TI.Hwc idxImg
      val idxChw = TI.fromImageU8 TI.Chw idxImg

      val f32T = TI.fromImageF32 TI.Chw imgRgb
      val f64T = TI.fromImageF64 TI.Hwc imgRgb
      val img16 = Image.fromBytes {
        width = 1, height = 1, layout = Image.Gray16,
        colorSpace = Image.LinearGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w0, 0wx80]
      }
      val f64From16 = TI.fromImageF64 TI.Hwc img16
    in
      check ("Image Rgb8 Hwc/Chw round-trip shapes and bytes",
        T.shape tHwc = [2, 2, 3] andalso T.shape tChw = [3, 2, 2]
        andalso Image.toCompactBytes imgBackHwc = rgbBytes
        andalso Image.toCompactBytes imgBackChw = rgbBytes
        andalso T.get (tChw, [2, 1, 0]) = 0w90);
      check ("Image Bgra8 -> RGBA order in both Hwc and Chw",
        T.shape bgraT = [1, 1, 4]
        andalso T.toList bgraT = [0w10, 0w20, 0w30, 0w200]
        andalso T.shape bgraChw = [4, 1, 1]
        andalso T.toList bgraChw = [0w10, 0w20, 0w30, 0w200]);
      check ("Image Indexed8 expands palette in both Hwc and Chw",
        T.shape idxT = [1, 2, 4]
        andalso T.toList idxT = [0w10, 0w20, 0w30, 0w128, 0w1, 0w2, 0w3, 0w255]
        andalso T.shape idxChw = [4, 1, 2]
        andalso T.get (idxChw, [0, 0, 0]) = 0w10
        andalso T.get (idxChw, [3, 0, 1]) = 0w255);
      check ("fromImageF32 & fromImageF64 normalized",
        T.shape f32T = [3, 2, 2] andalso T.shape f64T = [2, 2, 3]
        andalso approx (1.0e~6, Real32.toLarge (T.get (f32T, [0, 0, 0])), 10.0 / 255.0)
        andalso approx (1.0e~12, T.get (f64T, [1, 1, 2]), 120.0 / 255.0)
        andalso T.shape f64From16 = [1, 1, 1]);
      expectErr ("fromImageU8 rejects 16-bit layout with UnsupportedDtype", E.UnsupportedDtype,
        fn () => TI.fromImageU8 TI.Hwc img16)
    end

  fun testFloatLayoutsNonContigViewsAndErrors () =
    let
      (* GrayAlpha8 2-channel extraction preserves (gray, alpha) in F32 and F64 *)
      val gaImg = Image.fromBytes {
        width = 2, height = 1, layout = Image.GrayAlpha8,
        colorSpace = Image.SGray, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w51, 0w102, 0w204, 0w255]
      }
      val gaF32Chw = TI.fromImageF32 TI.Chw gaImg
      val gaF64Hwc = TI.fromImageF64 TI.Hwc gaImg

      (* Float32x4 direct fast path preserves HDR (>1.0) and NaN/Inf values *)
      val f32Img = Image.tabulate {
        width = 1, height = 2, layout = Image.Float32x4,
        colorSpace = Image.LinearSRgb, alpha = Image.Unassociated
      } (fn (_, y) =>
        if y = 0 then (1.5, ~0.25, 0.0 / 0.0, 1.0)
        else (0.25, 0.5, 0.75, 0.5))
      val f32DirectHwc = TI.fromImageF32 TI.Hwc f32Img
      val f32DirectChw = TI.fromImageF32 TI.Chw f32Img

      (* Non-contiguous flipped HWC and CHW Tensor.u8 views -> toImageU8 *)
      val rgbT = T.fromBytes TensorDtype.u8 {
        shape = [2, 1, 3], order = Tensor.COrder,
        bytes = Word8Vector.fromList [0w1, 0w2, 0w3,  0w4, 0w5, 0w6]
      }
      val flippedHwc = T.flip (rgbT, [0])
      val imgFlipped = TI.toImageU8 {
        order = TI.Hwc, colorSpace = Image.SRgb, alpha = Image.Opaque
      } flippedHwc
      val zeroT = T.zeros TensorDtype.u8 [0, 0, 3]
      val badChT = T.zeros TensorDtype.u8 [5, 2, 2]
    in
      check ("GrayAlpha8 F32/F64 maps (gray, alpha) accurately",
        T.shape gaF32Chw = [2, 1, 2] andalso T.shape gaF64Hwc = [1, 2, 2]
        andalso approx (1.0e~6, Real32.toLarge (T.get (gaF32Chw, [0, 0, 0])), 51.0 / 255.0)
        andalso approx (1.0e~6, Real32.toLarge (T.get (gaF32Chw, [1, 0, 0])), 102.0 / 255.0)
        andalso approx (1.0e~12, T.get (gaF64Hwc, [0, 1, 1]), 1.0));
      check ("Float32x4 direct fast path preserves HDR and NaN in Hwc and Chw",
        T.shape f32DirectHwc = [2, 1, 4] andalso T.shape f32DirectChw = [4, 2, 1]
        andalso approx (1.0e~6, Real32.toLarge (T.get (f32DirectHwc, [0, 0, 0])), 1.5)
        andalso Real32.isNan (T.get (f32DirectHwc, [0, 0, 2]))
        andalso approx (1.0e~6, Real32.toLarge (T.get (f32DirectChw, [2, 1, 0])), 0.75));
      check ("flipped non-contiguous Tensor.u8 converts accurately via toImageU8",
        Image.toCompactBytes imgFlipped = Word8Vector.fromList [0w4, 0w5, 0w6,  0w1, 0w2, 0w3]);
      expectErr ("toImageU8 rejects 0x0 tensor with InvalidShape", E.InvalidShape,
        fn () => TI.toImageU8 {order = TI.Hwc, colorSpace = Image.SRgb, alpha = Image.Opaque} zeroT);
      expectErr ("toImageU8 rejects 5-channel Chw tensor with ShapeMismatch", E.ShapeMismatch,
        fn () => TI.toImageU8 {order = TI.Chw, colorSpace = Image.SRgb, alpha = Image.Opaque} badChT)
    end

  val tests =
    Test.describe "tensor/image/bridge"
      [Test.it "image-bridges" testImageBridges,
       Test.it "float-layouts-views-and-errors" testFloatLayoutsNonContigViewsAndErrors]
end

structure TensorImageBridgeTestsMain =
  Main (struct val name = "tensor/image/bridge" val tests = TensorImageBridgeTests.tests end)
val () = TensorImageBridgeTestsMain.main ()
