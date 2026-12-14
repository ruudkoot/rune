(* libraries: test/unit test/property random unicode color icc *)
(* Image M3-M4 QuickCheck property laws:
   1. Dihedral D4 group laws across all 8 Exif orientations on random rectangular images.
   2. Subimage O(1) view equals compact crop pixel-for-pixel.
   3. 8-bit -> 16-bit -> 8-bit bit-exact identity.
   4. Unassociated -> Premultiplied -> Unassociated preservation (float 1e-6 & 8-bit 1 LSB).
   5. Wide-gamut & perceptual color-space round-trips (DisplayP3, AdobeRGB, ProPhoto,
      Rec2020, CieXyzD50, CieLabD50, Oklab) and lib/color Oklab/Lab parity. *)
structure ImagePropsTests =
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

  val genDim : int Gen.gen = Gen.intRange (1, 12)
  val genByte : int Gen.gen = Gen.intRange (0, 255)
  val genUnit : real Gen.gen =
    Gen.map (fn n => Real.fromInt n / 65535.0) (Gen.intRange (0, 65535))

  fun genQuad (a, b, c, d) =
    Gen.map (fn ((x, y), (z, w)) => (x, y, z, w)) (Gen.pair (Gen.pair (a, b), Gen.pair (c, d)))

  fun makeRandomRgb (w : int, h : int, seed : int) : Image.t =
    let
      val bytes = Word8Vector.tabulate (w * h * 3, fn i =>
        Word8.fromInt (((i * 37 + seed * 101 + 17) mod 256)))
    in
      Image.fromBytes {
        width = w, height = h, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = bytes
      }
    end

  (* 1. Dihedral D4 group laws on random rectangular images *)
  fun lawDihedralGroup () =
    let
      val gen = Gen.triple (genDim, genDim, Gen.intRange (0, 1000))
      fun show (w, h, s) = "(" ^ Int.toString w ^ "x" ^ Int.toString h ^ ", s=" ^ Int.toString s ^ ")"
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
      runProp ("dihedral-d4-group-laws", 150,
        Prop.forAllGen (gen, show) (fn (w, h, s) =>
          let
            val img = makeRandomRgb (w, h, s)
            val b0 = Image.toCompactBytes img
            val r4 = Image.rotate90 (Image.rotate90 (Image.rotate90 (Image.rotate90 img)))
            val fh2 = Image.flipHorizontal (Image.flipHorizontal img)
            val fv2 = Image.flipVertical (Image.flipVertical img)
            val tr2 = Image.transpose (Image.transpose img)
            val allOrisOk = List.all (fn (o1, o2) =>
              let val rt = Image.applyOrientation (o2, Image.applyOrientation (o1, img))
              in Image.width rt = w andalso Image.height rt = h
                 andalso Image.toCompactBytes rt = b0 end) invPairs
          in
            Prop.holds (
              Image.toCompactBytes r4 = b0
              andalso Image.toCompactBytes fh2 = b0
              andalso Image.toCompactBytes fv2 = b0
              andalso Image.toCompactBytes tr2 = b0
              andalso allOrisOk)
          end))
    end

  (* 2. O(1) subimage matches compact crop pixel-for-pixel *)
  fun lawSubimageMatchesCrop () =
    let
      val gen = genQuad (Gen.intRange (2, 16), Gen.intRange (2, 16),
                         Gen.intRange (0, 1000), Gen.intRange (0, 3))
      fun show (w, h, s, _) = Int.toString w ^ "x" ^ Int.toString h ^ ":" ^ Int.toString s
    in
      runProp ("subimage-matches-crop", 150,
        Prop.forAllGen (gen, show) (fn (w, h, s, m) =>
          let
            val img = makeRandomRgb (w, h, s)
            val x = s mod w
            val y = (s div 7) mod h
            val rw = Int.max (1, ((m + 1) * (w - x)) div 4)
            val rh = Int.max (1, ((m + 1) * (h - y)) div 4)
            val r = {x = x, y = y, width = rw, height = rh}
            val sub = Image.subimage (img, r)
            val cr = Image.crop (img, r)
          in
            Prop.holds (
              Image.width sub = rw andalso Image.height sub = rh
              andalso Image.toCompactBytes sub = Image.toCompactBytes cr
              andalso Image.getRgba8 (sub, 0, 0) = Image.getRgba8 (img, x, y)
              andalso Image.getRgba8 (sub, rw - 1, rh - 1) = Image.getRgba8 (img, x + rw - 1, y + rh - 1))
          end))
    end

  (* 3. 8-bit -> 16-bit -> 8-bit bit-exact round-trip *)
  fun law8To16To8BitExact () =
    let
      val gen = genQuad (genByte, genByte, genByte, genByte)
      fun show (r, g, b, a) =
        "(" ^ Int.toString r ^ "," ^ Int.toString g ^ "," ^ Int.toString b ^ "," ^ Int.toString a ^ ")"
    in
      runProp ("8bit-16bit-8bit-exact", 250,
        Prop.forAllGen (gen, show) (fn (r, g, b, a) =>
          let
            val src = Image.fromBytes {
              width = 1, height = 1, layout = Image.Rgba8,
              colorSpace = Image.SRgb, alpha = Image.Unassociated,
              bytes = Word8Vector.fromList [Word8.fromInt r, Word8.fromInt g, Word8.fromInt b, Word8.fromInt a]
            }
            val up = ImageConvert.convert {layout = Image.Rgba16, colorSpace = Image.SRgb} src
            val down = ImageConvert.convert {layout = Image.Rgba8, colorSpace = Image.SRgb} up
          in
            Prop.holds (ImageConvert.maxChannelDiff (src, down) = 0)
          end))
    end

  (* 4. Unassociated -> Premultiplied -> Unassociated preservation *)
  fun lawAlphaPremulRoundTrip () =
    let
      val genFloat = genQuad (genUnit, genUnit, genUnit, Gen.intRange (1, 65535))
      fun showF (r, g, b, ai) =
        "(" ^ Real.toString r ^ "," ^ Real.toString g ^ "," ^ Real.toString b ^ "," ^ Int.toString ai ^ ")"
    in
      runProp ("alpha-premul-roundtrip-float", 200,
        Prop.forAllGen (genFloat, showF) (fn (r, g, b, ai) =>
          let
            val a = Real.fromInt ai / 65535.0
            val img = Image.tabulate {
              width = 1, height = 1, layout = Image.Float64x4,
              colorSpace = Image.SRgb, alpha = Image.Unassociated
            } (fn _ => (r, g, b, a))
            val pm = ImageConvert.convertAlpha Image.Premultiplied img
            val back = ImageConvert.convertAlpha Image.Unassociated pm
            val (r', g', b', a') = Image.getChannelsF64 (back, 0, 0)
          in
            Prop.holds (
              near 1e~6 (r', r) andalso near 1e~6 (g', g)
              andalso near 1e~6 (b', b) andalso near 1e~6 (a', a))
          end));
      let
        val gen8 = genQuad (genByte, genByte, genByte, Gen.intRange (128, 255))
        fun show8 (r, g, b, a) =
          "(" ^ Int.toString r ^ "," ^ Int.toString g ^ "," ^ Int.toString b ^ "," ^ Int.toString a ^ ")"
      in
        runProp ("alpha-premul-roundtrip-8bit", 200,
          Prop.forAllGen (gen8, show8) (fn (r, g, b, a) =>
            let
              val img = Image.fromBytes {
                width = 1, height = 1, layout = Image.Rgba8,
                colorSpace = Image.SRgb, alpha = Image.Unassociated,
                bytes = Word8Vector.fromList [Word8.fromInt r, Word8.fromInt g, Word8.fromInt b, Word8.fromInt a]
              }
              val pm = ImageConvert.convertAlpha Image.Premultiplied img
              val back = ImageConvert.convertAlpha Image.Unassociated pm
            in
              Prop.holds (ImageConvert.maxChannelDiff (img, back) <= 1)
            end))
      end
    end

  (* 5. Wide-gamut & perceptual color-space round-trips + lib/color parity *)
  fun lawColorSpaceRoundTrips () =
    let
      val genRgb = Gen.triple (genUnit, genUnit, genUnit)
      fun showRgb (r, g, b) =
        "(" ^ Real.toString r ^ "," ^ Real.toString g ^ "," ^ Real.toString b ^ ")"
      val spaces = [
        Image.LinearSRgb, Image.DisplayP3, Image.AdobeRgb1998,
        Image.ProPhotoRgb, Image.Rec2020, Image.CieXyzD50,
        Image.CieLabD50, Image.Oklab
      ]
    in
      runProp ("wide-gamut-and-oklab-roundtrip", 150,
        Prop.forAllGen (genRgb, showRgb) (fn (r, g, b) =>
          let
            val img = Image.tabulate {
              width = 1, height = 1, layout = Image.Float64x4,
              colorSpace = Image.SRgb, alpha = Image.Opaque
            } (fn _ => (r, g, b, 1.0))
            val rtOk = List.all (fn cs =>
              let
                val mid = ImageConvert.convert {layout = Image.Float64x4, colorSpace = cs} img
                val back = ImageConvert.convert {layout = Image.Float64x4, colorSpace = Image.SRgb} mid
                val (r', g', b', _) = Image.getChannelsF64 (back, 0, 0)
              in
                near 1e~5 (r', r) andalso near 1e~5 (g', g) andalso near 1e~5 (b', b)
              end) spaces
            val okImg = ImageConvert.convert {layout = Image.Float64x4, colorSpace = Image.Oklab} img
            val (ol, oa, ob, _) = Image.getChannelsF64 (okImg, 0, 0)
            val cOk = Color.toOklab (ImageConvert.toColor (img, 0, 0))
            val okMatch = near 1e~10 (ol, #l cOk) andalso near 1e~10 (oa, #a cOk) andalso near 1e~10 (ob, #b cOk)
          in
            Prop.holds (rtOk andalso okMatch)
          end))
    end

  val tests =
    Test.describe "image/props"
      [Test.it "law-dihedral-group" lawDihedralGroup,
       Test.it "law-subimage-matches-crop" lawSubimageMatchesCrop,
       Test.it "law-8-to-16-to-8-bit-exact" law8To16To8BitExact,
       Test.it "law-alpha-premul-roundtrip" lawAlphaPremulRoundTrip,
       Test.it "law-color-space-roundtrips" lawColorSpaceRoundTrips]
end

structure ImagePropsTestsMain =
  Main (struct val name = "image/props" val tests = ImagePropsTests.tests end)
val () = ImagePropsTestsMain.main ()
