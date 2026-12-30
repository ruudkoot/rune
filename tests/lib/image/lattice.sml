(* libraries: test/unit unicode color icc *)
(* Image M3 tests: O(1) subimage, crop, all 8 dihedral D4 Exif orientations,
   extractChannel, withAlpha, and stripAlpha. *)
structure ImageLatticeTests =
struct
  val check = Expect.that

  fun expectError (label : string, expected : Image.error_code, f : unit -> 'a) : unit =
    let
      val got =
        (ignore (f ()); NONE)
        handle Image.ImageError {code, ...} => SOME code
    in
      check (label, got = SOME expected)
    end

  fun testSubimageAndCrop () =
    let
      (* 4x4 Gray8 image with pixel (x, y) = y * 10 + x *)
      val img = Image.fromBytes {
        width = 4, height = 4, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (16, fn i => Word8.fromInt ((i div 4) * 10 + (i mod 4)))
      }
      val sub1 = Image.subimage (img, {x = 1, y = 1, width = 3, height = 2})
      val sub2 = Image.subimage (sub1, {x = 1, y = 1, width = 2, height = 1})
      val cropped = Image.crop (img, {x = 2, y = 2, width = 2, height = 1})
    in
      check ("subimage shares backing vector",
             #bytes (Image.rawBytes sub1) = #bytes (Image.rawBytes img));
      check ("subimage keeps pitch", Image.pitch sub1 = 4);
      check ("nested subimage (0,0) = 22", #1 (Image.getRgba8 (sub2, 0, 0)) = 0w22);
      check ("nested subimage (1,0) = 23", #1 (Image.getRgba8 (sub2, 1, 0)) = 0w23);
      check ("crop is compact", Image.isCompact cropped);
      check ("crop equals subimage bytes",
             Image.toCompactBytes cropped = Image.toCompactBytes sub2);
      expectError ("subimage zero width", Image.InvalidDimensions, fn () =>
        Image.subimage (img, {x = 0, y = 0, width = 0, height = 1}));
      expectError ("subimage out of bounds", Image.OutOfBounds, fn () =>
        Image.subimage (img, {x = 3, y = 0, width = 2, height = 1}))
    end

  fun testDihedralD4AndExifOrientations () =
    let
      (* Asymmetric 3x2 image with distinct byte values:
         row 0: 1, 2, 3
         row 1: 4, 5, 6 *)
      val img = Image.fromBytes {
        width = 3, height = 2, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5, 0w6]
      }
      fun bytesOf im =
        List.tabulate (Image.width im * Image.height im, fn i =>
          Word8.toInt (Word8Vector.sub (Image.toCompactBytes im, i)))

      val fh = Image.flipHorizontal img
      val fv = Image.flipVertical img
      val tr = Image.transpose img
      val r90 = Image.rotate90 img
      val r180 = Image.rotate180 img
      val r270 = Image.rotate270 img
      val anti = Image.applyOrientation (Image.RightBottom, img)
    in
      check ("flipHorizontal", bytesOf fh = [3, 2, 1, 6, 5, 4]);
      check ("flipVertical", bytesOf fv = [4, 5, 6, 1, 2, 3]);
      check ("rotate180", bytesOf r180 = [6, 5, 4, 3, 2, 1]);
      check ("transpose dims", Image.width tr = 2 andalso Image.height tr = 3);
      check ("transpose bytes", bytesOf tr = [1, 4, 2, 5, 3, 6]);
      check ("rotate90 dims", Image.width r90 = 2 andalso Image.height r90 = 3);
      check ("rotate90 bytes (CW)", bytesOf r90 = [4, 1, 5, 2, 6, 3]);
      check ("rotate270 dims", Image.width r270 = 2 andalso Image.height r270 = 3);
      check ("rotate270 bytes (CCW)", bytesOf r270 = [3, 6, 2, 5, 1, 4]);
      check ("RightBottom anti-transpose dims", Image.width anti = 2 andalso Image.height anti = 3);
      check ("RightBottom anti-transpose bytes", bytesOf anti = [6, 3, 5, 2, 4, 1]);
      check ("anti-transpose = flipV o rotate90",
             bytesOf anti = bytesOf (Image.flipVertical (Image.rotate90 img)));
      check ("anti-transpose = rotate90 o flipH",
             bytesOf anti = bytesOf (Image.rotate90 (Image.flipHorizontal img)));

      (* All 8 Exif orientation codes round-trip *)
      List.app (fn k =>
        case Image.orientationFromExif k of
          SOME ori => check ("exif " ^ Int.toString k, Image.orientationToExif ori = k)
        | NONE => Expect.fail ("missing exif orientation " ^ Int.toString k))
        [1, 2, 3, 4, 5, 6, 7, 8];
      check ("exif 0 NONE", Image.orientationFromExif 0 = NONE);
      check ("exif 9 NONE", Image.orientationFromExif 9 = NONE);

      (* All 8 dihedral elements produce distinct (width, height, bytes) signatures *)
      let
        val allOris = [
          Image.TopLeft, Image.TopRight, Image.BottomRight, Image.BottomLeft,
          Image.LeftTop, Image.RightTop, Image.RightBottom, Image.LeftBottom
        ]
        val sigs = List.map (fn o1 =>
          let val im = Image.applyOrientation (o1, img)
          in (Image.width im, Image.height im, bytesOf im) end) allOris
        fun allDistinct [] = true
          | allDistinct (x :: xs) =
              not (List.exists (fn y => y = x) xs) andalso allDistinct xs
      in
        check ("all 8 D4 orientations distinct", allDistinct sigs)
      end;

      (* Inverse laws for all 8 orientations *)
      let
        val invPairs = [
          (Image.TopLeft, Image.TopLeft),
          (Image.TopRight, Image.TopRight),
          (Image.BottomRight, Image.BottomRight),
          (Image.BottomLeft, Image.BottomLeft),
          (Image.LeftTop, Image.LeftTop),
          (Image.RightTop, Image.LeftBottom),
          (Image.RightBottom, Image.RightBottom),
          (Image.LeftBottom, Image.RightTop)
        ]
      in
        List.app (fn (o1, o2) =>
          let
            val rt = Image.applyOrientation (o2, Image.applyOrientation (o1, img))
          in
            check ("D4 inverse law",
                   Image.width rt = 3 andalso Image.height rt = 2
                   andalso bytesOf rt = [1, 2, 3, 4, 5, 6])
          end) invPairs
      end
    end

  fun testExtractWithAndStripAlpha () =
    let
      (* Bgra8 logical channels 0=R, 1=G, 2=B, 3=A *)
      val bgra = Image.fromBytes {
        width = 2, height = 1, layout = Image.Bgra8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w30, 0w20, 0w10, 0w200,  0w60, 0w50, 0w40, 0w100]
      }
      val chR = Image.extractChannel (bgra, 0)
      val chG = Image.extractChannel (bgra, 1)
      val chB = Image.extractChannel (bgra, 2)
      val chA = Image.extractChannel (bgra, 3)
      val () = check ("extract Bgra8 R", #1 (Image.getRgba8 (chR, 0, 0)) = 0w10 andalso #1 (Image.getRgba8 (chR, 1, 0)) = 0w40)
      val () = check ("extract Bgra8 G", #1 (Image.getRgba8 (chG, 0, 0)) = 0w20)
      val () = check ("extract Bgra8 B", #1 (Image.getRgba8 (chB, 0, 0)) = 0w30)
      val () = check ("extract Bgra8 A", #1 (Image.getRgba8 (chA, 0, 0)) = 0w200 andalso #1 (Image.getRgba8 (chA, 1, 0)) = 0w100)

      val stripped = Image.stripAlpha bgra
      val () = check ("stripAlpha Bgra8 -> Rgb8 Opaque",
                      Image.layout stripped = Image.Rgb8
                      andalso Image.alphaMode stripped = Image.Opaque
                      andalso Image.getRgba8 (stripped, 0, 0) = (0w10, 0w20, 0w30, 0w255))

      val reattached = Image.withAlpha (stripped, chA)
      val () = check ("withAlpha Rgb8 -> Rgba8",
                      Image.layout reattached = Image.Rgba8
                      andalso Image.alphaMode reattached = Image.Unassociated
                      andalso Image.getRgba8 (reattached, 0, 0) = (0w10, 0w20, 0w30, 0w200)
                      andalso Image.getRgba8 (reattached, 1, 0) = (0w40, 0w50, 0w60, 0w100))

      (* Gray16 -> GrayAlpha16 -> Gray16 *)
      val g16 = Image.tabulate {
        width = 2, height = 1, layout = Image.Gray16,
        colorSpace = Image.LinearGray, alpha = Image.Opaque
      } (fn (x, _) => if x = 0 then (0.25, 0.25, 0.25, 1.0) else (0.75, 0.75, 0.75, 1.0))
      val a8 = Image.fromBytes {
        width = 2, height = 1, layout = Image.Gray8,
        colorSpace = Image.LinearGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w0, 0w255]
      }
      val ga16 = Image.withAlpha (g16, a8)
      val () = check ("withAlpha Gray16 -> GrayAlpha16",
                      Image.layout ga16 = Image.GrayAlpha16
                      andalso #4 (Image.getRgba8 (ga16, 0, 0)) = 0w0
                      andalso #4 (Image.getRgba8 (ga16, 1, 0)) = 0w255)
      val g16Back = Image.stripAlpha ga16
      val () = check ("stripAlpha GrayAlpha16 -> Gray16",
                      Image.layout g16Back = Image.Gray16
                      andalso Image.toCompactBytes g16Back = Image.toCompactBytes g16)

      (* Errors *)
      val cmyk = Image.fromBytes {
        width = 2, height = 1, layout = Image.Cmyk8,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (8, fn _ => 0w0)
      }
      val cmykF32 = Image.tabulate {
        width = 2, height = 1, layout = Image.Float32x4,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque
      } (fn _ => (0.1, 0.2, 0.3, 0.4))
      val cmykF32Stripped = Image.stripAlpha cmykF32
      val (_, _, _, kAfterStrip) = Image.getChannelsF64 (cmykF32Stripped, 0, 0)
    in
      check ("stripAlpha on Float32x4 DeviceCmyk preserves K ink channel",
             Real.abs (kAfterStrip - 0.4) < 1e~5);
      expectError ("extractChannel OOB", Image.OutOfBounds, fn () => Image.extractChannel (bgra, 4));
      expectError ("withAlpha dim mismatch", Image.InvalidDimensions, fn () =>
        Image.withAlpha (stripped, Image.subimage (chA, {x = 0, y = 0, width = 1, height = 1})));
      expectError ("withAlpha non-gray mask", Image.IncompatibleAlphaMode, fn () =>
        Image.withAlpha (stripped, stripped));
      expectError ("withAlpha on CMYK", Image.IncompatibleAlphaMode, fn () =>
        Image.withAlpha (cmyk, chA));
      expectError ("withAlpha on Float32x4 DeviceCmyk", Image.IncompatibleAlphaMode, fn () =>
        Image.withAlpha (cmykF32, chA))
    end

  val tests =
    Test.describe "image/lattice"
      [Test.it "subimage-and-crop" testSubimageAndCrop,
       Test.it "dihedral-d4-and-exif-orientations" testDihedralD4AndExifOrientations,
       Test.it "extract-with-strip-alpha" testExtractWithAndStripAlpha]
end

structure ImageLatticeTestsMain =
  Main (struct val name = "image/lattice" val tests = ImageLatticeTests.tests end)
val () = ImageLatticeTestsMain.main ()
