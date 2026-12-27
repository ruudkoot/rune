(* libraries: test/unit image tensor tensor/image *)
(* Black-box acceptance tests for TensorImage:
   Image.t (Hwc/Chw, U8/F32/F64, Bgra8, Indexed8, Gray16 rejection on U8). *)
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

      val pal = Word8Vector.fromList [0w1, 0w2, 0w3, 0w255,  0w10, 0w20, 0w30, 0w128]
      val idxImg = Image.fromBytes {
        width = 2, height = 1, layout = Image.Indexed8 pal,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w1, 0w0]
      }
      val idxT = TI.fromImageU8 TI.Hwc idxImg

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
        fn () => TI.fromImageU8 TI.Hwc img16)
    end

  val tests =
    Test.describe "tensor/image/bridge"
      [Test.it "image-bridges" testImageBridges]
end

structure TensorImageBridgeTestsMain =
  Main (struct val name = "tensor/image/bridge" val tests = TensorImageBridgeTests.tests end)
val () = TensorImageBridgeTestsMain.main ()
