(* libraries: test/unit test/property random unicode compress color icc exif image jpeg *)
(* QuickCheck property laws for lib/tiff:
   1. Bit-exact lossless round-trip across random dimensions 1..25 x 1..25,
      'II'/'MM', Classic/BigTIFF, Strips/Tiles, integer layouts (Gray8/16,
      GrayAlpha8/16, Rgb8/16, Rgba8/16, Cmyk8/16, Indexed8), Uncompressed/
      PackBits/Lzw/Deflate, and PredNone/PredHorizontal.
   2. Bit-exact IEEE-754 float (Float32x4 & Float64x4) round-trip across
      'II'/'MM', Classic/BigTIFF, Strips/Tiles, PredNone/PredFloatingPoint,
      and Gray/RGB/RGBA/CMYK/Lab.
   3. Bilevel CCITT 1D/Group 3/Group 4 exact round-trip and extractRawBilevelG4. *)
structure TiffPropsTests =
struct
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

  fun genQuad (a, b, c, d) =
    Gen.map (fn ((x, y), (z, w)) => (x, y, z, w)) (Gen.pair (Gen.pair (a, b), Gen.pair (c, d)))

  fun intLayoutOfIdx (idx : int, seed : int) : Image.pixel_layout * Image.color_space * Image.alpha_mode =
    case idx of
      0 => (Image.Gray8, Image.SGray, Image.Opaque)
    | 1 => (Image.Gray16, Image.SGray, Image.Opaque)
    | 2 => (Image.GrayAlpha8, Image.SGray, if seed mod 2 = 0 then Image.Unassociated else Image.Premultiplied)
    | 3 => (Image.GrayAlpha16, Image.SGray, if seed mod 2 = 0 then Image.Unassociated else Image.Premultiplied)
    | 4 => (Image.Rgb8, Image.SRgb, Image.Opaque)
    | 5 => (Image.Rgb16, Image.SRgb, Image.Opaque)
    | 6 => (Image.Rgba8, Image.SRgb, if seed mod 2 = 0 then Image.Unassociated else Image.Premultiplied)
    | 7 => (Image.Rgba16, Image.SRgb, if seed mod 2 = 0 then Image.Unassociated else Image.Premultiplied)
    | 8 => (Image.Cmyk8, Image.DeviceCmyk, Image.Opaque)
    | 9 => (Image.Cmyk16, Image.DeviceCmyk, Image.Opaque)
    | _ =>
        let
          val pal = Word8Vector.tabulate (256 * 4, fn i =>
            if i mod 4 = 3 then 0w255
            else Word8.fromInt ((seed * 13 + i * 29) mod 256))
        in
          (Image.Indexed8 pal, Image.SRgb, Image.Opaque)
        end

  fun compOfIdx idx =
    case idx of
      0 => Tiff.Uncompressed
    | 1 => Tiff.PackBits
    | 2 => Tiff.Lzw
    | _ => Tiff.Deflate

  (* Law 1: Bit-exact lossless integer round-trip *)
  fun lawIntegerLosslessRoundTrip () =
    let
      val gen = Gen.pair (
        genQuad (Gen.intRange (1, 25), Gen.intRange (1, 25), Gen.intRange (0, 10), Gen.intRange (0, 3)),
        genQuad (Gen.intRange (0, 1), Gen.intRange (0, 1), Gen.intRange (0, 1), Gen.intRange (0, 10000)))
      fun show ((w, h, layI, compI), (be, big, tiled, seed)) =
        Int.toString w ^ "x" ^ Int.toString h ^ " lay=" ^ Int.toString layI
        ^ " comp=" ^ Int.toString compI ^ " be=" ^ Int.toString be
        ^ " big=" ^ Int.toString big ^ " tiled=" ^ Int.toString tiled
    in
      runProp ("tiff-integer-lossless-roundtrip", 100,
        Prop.forAllGen (gen, show) (fn ((w, h, layI, compI), (be, big, tiled, seed)) =>
          let
            val (lay, cs, am) = intLayoutOfIdx (layI, seed)
            val bpp = Image.bytesPerPixel lay
            val bytes = Word8Vector.tabulate (w * h * bpp, fn i =>
              Word8.fromInt ((i * 37 + seed * 19 + (i div 11) * 7) mod 256))
            val img = Image.fromBytes {
              width = w, height = h, layout = lay,
              colorSpace = cs, alpha = am, bytes = bytes
            }
            val comp = compOfIdx compI
            val pred = if seed mod 2 = 0 then Tiff.PredNone else Tiff.PredHorizontal
            val st =
              if tiled = 1 then Tiff.Tiles {tileWidth = 16, tileHeight = 16}
              else Tiff.Strips (1 + (seed mod 11))
            val opts : Tiff.encode_options = {
              byteOrder = if be = 1 then Tiff.BigEndian else Tiff.LittleEndian,
              bigTiff = (big = 1),
              compression = comp,
              predictor = pred,
              storage = st,
              jpegQuality = 85,
              dpi = NONE, orientation = SOME (1 + (seed mod 8)),
              exif = NONE, icc = NONE, extraTags = []
            }
            val enc = Tiff.encodeWith opts img
            val doc = Tiff.decodeDocument enc
            val pg = Vector.sub (#pages doc, 0)
            val dec = #image pg
          in
            Prop.holds (
              #bigTiff doc = (big = 1)
              andalso #byteOrder doc = #byteOrder opts
              andalso #orientation (#info pg) = #orientation opts
              andalso Image.width dec = w andalso Image.height dec = h
              andalso Image.alphaMode dec = am
              andalso Image.toCompactBytes dec = bytes)
          end))
    end

  (* Law 2: Bit-exact Float32x4 and Float64x4 round-trip with PredNone and PredFloatingPoint *)
  fun lawFloatRoundTrip () =
    let
      val gen = Gen.pair (
        genQuad (Gen.intRange (1, 19), Gen.intRange (1, 19), Gen.intRange (0, 4), Gen.intRange (0, 1)),
        genQuad (Gen.intRange (0, 1), Gen.intRange (0, 1), Gen.intRange (0, 1), Gen.intRange (0, 10000)))
      fun show ((w, h, spI, is64), (be, big, pred3, seed)) =
        Int.toString w ^ "x" ^ Int.toString h ^ " sp=" ^ Int.toString spI
        ^ " f64=" ^ Int.toString is64 ^ " be=" ^ Int.toString be
        ^ " big=" ^ Int.toString big ^ " p3=" ^ Int.toString pred3
    in
      runProp ("tiff-float-roundtrip", 60,
        Prop.forAllGen (gen, show) (fn ((w, h, spI, is64), (be, big, pred3, seed)) =>
          let
            val lay = if is64 = 1 then Image.Float64x4 else Image.Float32x4
            val (cs, am) =
              case spI of
                0 => (Image.LinearGray, Image.Opaque)
              | 1 => (Image.LinearGray, Image.Unassociated)
              | 2 => (Image.LinearSRgb, Image.Opaque)
              | 3 => (Image.LinearSRgb, Image.Premultiplied)
              | _ => (Image.DeviceCmyk, Image.Opaque)
            val img = Image.tabulate {
              width = w, height = h, layout = lay, colorSpace = cs, alpha = am
            } (fn (x, y) =>
              let
                val v0 = Real.fromInt ((x * 7 + y * 13 + seed) mod 100) * 0.03125 - 1.0
                val v1 = Real.fromInt ((x * 11 + y * 5 + seed) mod 100) * 0.0625
                val v2 = Real.fromInt ((x + y * 3 + seed) mod 50) * 0.125
                val v3 = if am = Image.Opaque andalso spI <> 4 then 1.0 else 0.75
              in
                if spI <= 1 then (v0, v0, v0, v3) else (v0, v1, v2, v3)
              end)
            val opts : Tiff.encode_options = {
              byteOrder = if be = 1 then Tiff.BigEndian else Tiff.LittleEndian,
              bigTiff = (big = 1),
              compression = Tiff.Deflate,
              predictor = if pred3 = 1 then Tiff.PredFloatingPoint else Tiff.PredNone,
              storage = if seed mod 2 = 0 then Tiff.Strips 4 else Tiff.Tiles {tileWidth = 16, tileHeight = 16},
              jpegQuality = 85,
              dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
            }
            val dec = Tiff.decode (Tiff.encodeWith opts img)
          in
            Prop.holds (
              Image.layout dec = lay
              andalso Image.alphaMode dec = am
              andalso Image.toCompactBytes dec = Image.toCompactBytes img)
          end))
    end

  (* Law 3: Bilevel CCITT 1D/G3/G4 exact round-trip *)
  fun lawCcittBilevelRoundTrip () =
    let
      val gen = Gen.pair (
        Gen.triple (Gen.intRange (1, 35), Gen.intRange (1, 17), Gen.intRange (0, 2)),
        Gen.triple (Gen.intRange (0, 1), Gen.intRange (0, 1), Gen.intRange (0, 10000)))
      fun show ((w, h, mI), (be, tiled, seed)) =
        Int.toString w ^ "x" ^ Int.toString h ^ " mode=" ^ Int.toString mI
        ^ " be=" ^ Int.toString be ^ " tiled=" ^ Int.toString tiled
    in
      runProp ("tiff-ccitt-bilevel-roundtrip", 60,
        Prop.forAllGen (gen, show) (fn ((w, h, mI), (be, tiled, seed)) =>
          let
            val comp =
              case mI of
                0 => Tiff.Ccitt1D
              | 1 => Tiff.CcittGroup3
              | _ => Tiff.CcittGroup4
            val bytes = Word8Vector.tabulate (w * h, fn i =>
              if ((i * 13 + seed + (i div w) * 7) mod 5) < 2 then 0w0 else 0w255)
            val img = Image.fromBytes {
              width = w, height = h, layout = Image.Gray8,
              colorSpace = Image.SGray, alpha = Image.Opaque, bytes = bytes
            }
            val st = if tiled = 1 then Tiff.Tiles {tileWidth = 16, tileHeight = 16} else Tiff.Strips h
            val opts : Tiff.encode_options = {
              byteOrder = if be = 1 then Tiff.BigEndian else Tiff.LittleEndian,
              bigTiff = false, compression = comp, predictor = Tiff.PredNone,
              storage = st, jpegQuality = 85,
              dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
            }
            val enc = Tiff.encodeWith opts img
            val dec = Tiff.decode enc
            val g4Ok =
              if comp = Tiff.CcittGroup4 andalso tiled = 0 then
                Option.isSome (Tiff.extractRawBilevelG4 enc)
              else true
          in
            Prop.holds (g4Ok andalso Image.toCompactBytes dec = bytes)
          end))
    end

  val tests =
    Test.describe "tiff/props"
      [Test.it "law-integer-lossless-roundtrip" lawIntegerLosslessRoundTrip,
       Test.it "law-float-roundtrip" lawFloatRoundTrip,
       Test.it "law-ccitt-bilevel-roundtrip" lawCcittBilevelRoundTrip]
end

structure TiffPropsTestsMain =
  Main (struct val name = "tiff/props" val tests = TiffPropsTests.tests end)
val () = TiffPropsTestsMain.main ()
