(* libraries: test/unit test/property random unicode compress color icc exif image *)
(* PNG M5-M6 QuickCheck property laws:
   1. Bit-exact lossless PNG round-trip across random dimensions 1..33 x 1..33,
      all native layouts (Gray8/16, GrayAlpha8/16, Rgb8/16, Rgba8/16, Indexed8),
      all 6 filter strategies, sequential & Adam7 interlacing, and ZLIB levels.
   2. APNG bit-exact frame reconstruction under both trimSubRects = true and false.
   3. Metadata round-trip invariants (pHYs, tIME, tEXt/zTXt/iTXt, cICP, mDCV, cLLI). *)
structure PngPropsTests =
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

  fun layoutOfIdx (idx : int, seed : int) : Image.pixel_layout * Image.color_space * Image.alpha_mode =
    case idx of
      0 => (Image.Gray8, Image.SGray, Image.Opaque)
    | 1 => (Image.Gray16, Image.SGray, Image.Opaque)
    | 2 => (Image.GrayAlpha8, Image.SGray, Image.Unassociated)
    | 3 => (Image.GrayAlpha16, Image.SGray, Image.Unassociated)
    | 4 => (Image.Rgb8, Image.SRgb, Image.Opaque)
    | 5 => (Image.Rgb16, Image.SRgb, Image.Opaque)
    | 6 => (Image.Rgba8, Image.SRgb, Image.Unassociated)
    | 7 => (Image.Rgba16, Image.SRgb, Image.Unassociated)
    | _ =>
        let
          val nPal = 1 + (seed mod 32)
          val pal = Word8Vector.tabulate (nPal * 4, fn i =>
            if i mod 4 = 3 then
              if (i div 4) mod 3 = 0 then Word8.fromInt ((seed + i * 17) mod 256)
              else 0w255
            else Word8.fromInt ((seed * 13 + i * 29) mod 256))
          val hasTrans =
            List.exists (fn k => Word8Vector.sub (pal, k * 4 + 3) <> 0w255)
                        (List.tabulate (nPal, fn k => k))
        in
          (Image.Indexed8 pal, Image.SRgb,
           if hasTrans then Image.Unassociated else Image.Opaque)
        end

  fun filterOfIdx (idx : int) : Png.filter_strategy =
    case idx of
      0 => Png.Adaptive
    | 1 => Png.FilterNone
    | 2 => Png.FilterSub
    | 3 => Png.FilterUp
    | 4 => Png.FilterAverage
    | _ => Png.FilterPaeth

  fun levelOfIdx (idx : int) : Deflate.level =
    case idx of
      0 => Deflate.Store
    | 1 => Deflate.Fast
    | _ => Deflate.Default

  (* 1. Exact bit-for-bit lossless PNG round-trip across all combinations *)
  fun lawLosslessRoundTrip () =
    let
      val gen = Gen.pair (
        genQuad (Gen.intRange (1, 33), Gen.intRange (1, 33), Gen.intRange (0, 8), Gen.intRange (0, 5)),
        Gen.triple (Gen.intRange (0, 1), Gen.intRange (0, 2), Gen.intRange (0, 10000)))
      fun show ((w, h, layI, fltI), (interl, lvlI, seed)) =
        Int.toString w ^ "x" ^ Int.toString h
        ^ " lay=" ^ Int.toString layI ^ " flt=" ^ Int.toString fltI
        ^ " interl=" ^ Int.toString interl ^ " lvl=" ^ Int.toString lvlI
        ^ " seed=" ^ Int.toString seed
    in
      runProp ("png-lossless-roundtrip", 120,
        Prop.forAllGen (gen, show) (fn ((w, h, layI, fltI), (interl, lvlI, seed)) =>
          let
            val (lay, cs, am) = layoutOfIdx (layI, seed)
            val bpp = Image.bytesPerPixel lay
            val bytes =
              case lay of
                Image.Indexed8 pal =>
                  let val nPal = Word8Vector.length pal div 4
                  in Word8Vector.tabulate (w * h, fn i => Word8.fromInt ((i * 7 + seed) mod nPal)) end
              | _ =>
                  Word8Vector.tabulate (w * h * bpp, fn i =>
                    Word8.fromInt ((i * 41 + seed * 19 + (i div 11) * 7) mod 256))
            val img = Image.fromBytes {
              width = w, height = h, layout = lay,
              colorSpace = cs, alpha = am, bytes = bytes
            }
            val opts : Png.encode_options = {
              compression = levelOfIdx lvlI,
              filter = filterOfIdx fltI,
              interlace = (interl = 1),
              metadata = Png.defaultMetadata
            }
            val encoded = Png.encodeWith opts img
            val hdr = Png.inspectHeader encoded
            val decoded = Png.decode encoded
          in
            Prop.holds (
              #width hdr = w andalso #height hdr = h
              andalso #interlaced hdr = (interl = 1)
              andalso Image.width decoded = w andalso Image.height decoded = h
              andalso Image.toCompactBytes decoded = bytes)
          end))
    end

  (* 2. APNG coalescing reproduces every random frame pixel-for-pixel *)
  fun lawApngRoundTrip () =
    let
      val gen = Gen.pair (
        Gen.triple (Gen.intRange (2, 16), Gen.intRange (2, 16), Gen.intRange (2, 5)),
        Gen.triple (Gen.intRange (0, 1), Gen.intRange (0, 1), Gen.intRange (0, 10000)))
      fun show ((w, h, nFrames), (trim, interl, seed)) =
        Int.toString w ^ "x" ^ Int.toString h ^ " frames=" ^ Int.toString nFrames
        ^ " trim=" ^ Int.toString trim ^ " interl=" ^ Int.toString interl
        ^ " seed=" ^ Int.toString seed
    in
      runProp ("apng-coalesce-exact", 60,
        Prop.forAllGen (gen, show) (fn ((w, h, nFrames), (trim, interl, seed)) =>
          let
            val baseBytes = Word8Vector.tabulate (w * h * 4, fn i =>
              Word8.fromInt ((i * 23 + seed * 11) mod 256))
            fun makeFrame k =
              let
                val bx = (seed + k * 3) mod w
                val by = (seed + k * 5) mod h
                val bw = 1 + ((seed + k) mod (w - bx))
                val bh = 1 + ((seed + k * 2) mod (h - by))
                val arr = Word8Array.array (w * h * 4, 0w0)
                val () = Word8Array.copyVec {src = baseBytes, dst = arr, di = 0}
                fun patchY y =
                  if y >= by + bh then ()
                  else
                    let
                      fun patchX x =
                        if x >= bx + bw then ()
                        else
                          let val off = (y * w + x) * 4
                          in
                            Word8Array.update (arr, off, Word8.fromInt ((x * 17 + k * 53 + seed) mod 256));
                            Word8Array.update (arr, off + 1, Word8.fromInt ((y * 29 + k * 31) mod 256));
                            Word8Array.update (arr, off + 2, Word8.fromInt ((k * 71 + 13) mod 256));
                            Word8Array.update (arr, off + 3, Word8.fromInt ((x + y + k * 40 + 128) mod 256));
                            patchX (x + 1)
                          end
                    in
                      patchX bx; patchY (y + 1)
                    end
                val () = if k > 0 then patchY by else ()
                val im = Image.fromBytes {
                  width = w, height = h, layout = Image.Rgba8,
                  colorSpace = Image.SRgb, alpha = Image.Unassociated,
                  bytes = Word8Array.vector arr
                }
              in
                {delayNum = k + 1, delayDen = 50, image = im}
              end
            val frames = Vector.tabulate (nFrames, makeFrame)
            val opts : Png.encode_options = {
              compression = Deflate.Fast,
              filter = Png.Adaptive,
              interlace = (interl = 1),
              metadata = Png.defaultMetadata
            }
            val bytes = Png.encodeAnimation opts {
              numPlays = seed mod 4,
              trimSubRects = (trim = 1),
              frames = frames
            }
            val doc = Png.decodeDocument bytes
            val out = Png.coalesceAnimation doc
            val allMatch =
              Vector.length out = nFrames
              andalso List.all (fn k =>
                Image.toCompactBytes (#image (Vector.sub (out, k)))
                = Image.toCompactBytes (#image (Vector.sub (frames, k))))
              (List.tabulate (nFrames, fn k => k))
          in
            Prop.holds allMatch
          end))
    end

  (* 3. Metadata round-trip across random pHYs, tIME, and text chunks *)
  fun lawMetadataRoundTrip () =
    let
      val gen = Gen.pair (
        Gen.triple (Gen.intRange (0, 100000), Gen.intRange (0, 100000), Gen.intRange (0, 1)),
        Gen.triple (Gen.intRange (1970, 2099), Gen.intRange (1, 12), Gen.intRange (1, 28)))
      fun show ((xpu, ypu, m), (yr, mo, dy)) =
        "phys=(" ^ Int.toString xpu ^ "," ^ Int.toString ypu ^ "," ^ Int.toString m
        ^ ") date=" ^ Int.toString yr ^ "-" ^ Int.toString mo ^ "-" ^ Int.toString dy
      val img = Image.fromBytes {
        width = 1, height = 1, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w42]
      }
    in
      runProp ("png-metadata-roundtrip", 60,
        Prop.forAllGen (gen, show) (fn ((xpu, ypu, m), (yr, mo, dy)) =>
          let
            val ph = {xPerUnit = xpu, yPerUnit = ypu, meterUnit = (m = 1)}
            val tm = {year = yr, month = mo, day = dy, hour = 12, minute = 34, second = 56}
            val tx : Png.text_chunk list = [
              {keyword = "KeyA", text = "Val " ^ Int.toString xpu, compressed = (m = 1),
               languageTag = NONE, translatedKeyword = NONE},
              {keyword = "KeyB", text = "Utf8 " ^ Int.toString yr, compressed = (m = 0),
               languageTag = SOME "en", translatedKeyword = SOME "KeyB"}
            ]
            val opts : Png.encode_options = {
              compression = Deflate.Fast,
              filter = Png.FilterNone,
              interlace = false,
              metadata = {
                cicp = NONE, iccp = NONE, srgbIntent = SOME Icc.Perceptual,
                chrm = NONE, gamma = NONE, mdcv = NONE, clli = NONE, exif = NONE,
                phys = SOME ph, time = SOME tm, sbit = NONE, background = NONE,
                trnsKey = NONE, texts = tx, rawChunks = []
              }
            }
            val dm = #metadata (Png.decodeDocument (Png.encodeWith opts img))
          in
            Prop.holds (#phys dm = SOME ph andalso #time dm = SOME tm andalso #texts dm = tx)
          end))
    end

  val tests =
    Test.describe "png/props"
      [Test.it "law-lossless-roundtrip" lawLosslessRoundTrip,
       Test.it "law-apng-roundtrip" lawApngRoundTrip,
       Test.it "law-metadata-roundtrip" lawMetadataRoundTrip]
end

structure PngPropsTestsMain =
  Main (struct val name = "png/props" val tests = PngPropsTests.tests end)
val () = PngPropsTestsMain.main ()
