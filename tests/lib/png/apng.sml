(* libraries: test/unit unicode checksum compress color icc exif image *)
(* APNG M6 tests: defaultIsFirstFrame true/false, DisposeNone/Background/Previous
   x BlendSource/BlendOver matrix in 8-bit and 16-bit, DisposePrevious on frame 0,
   delayDen=0 treated as 100, multi-fdAT split frames, interlaced APNG,
   encodeAnimation with trimSubRects true/false, identical-frame trimming, and
   APNG validation errors. *)
structure PngApngTests =
struct
  val check = Expect.that

  fun near (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun expectError (label : string, expected : Png.error_code, f : unit -> 'a) : unit =
    let
      val got =
        (ignore (f ()); NONE)
        handle Png.PngError {code, ...} => SOME code
    in
      check (label, got = SOME expected)
    end

  val pngSig = Word8Vector.fromList [0wx89, 0wx50, 0wx4E, 0wx47, 0wx0D, 0wx0A, 0wx1A, 0wx0A]

  fun be16 n = Word8Vector.fromList [Word8.fromInt ((n div 256) mod 256), Word8.fromInt (n mod 256)]

  fun be32w w =
    let
      fun b sh = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
    in
      Word8Vector.fromList [b 0w24, b 0w16, b 0w8, b 0w0]
    end

  fun be32 n = be32w (Word32.fromInt n)

  fun mkChunk (tag : string, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val tagB = Byte.stringToBytes tag
      val crc = Crc32.finish (Crc32.update (Crc32.update (Crc32.init, tagB), payload))
    in
      Word8Vector.concat [be32 (Word8Vector.length payload), tagB, payload, be32w crc]
    end

  fun mkIhdr (w, h, bd, ct) =
    mkChunk ("IHDR", Word8Vector.concat [
      be32 w, be32 h,
      Word8Vector.fromList [Word8.fromInt bd, Word8.fromInt ct, 0w0, 0w0, 0w0]
    ])

  fun mkActl (nFrames, nPlays) =
    mkChunk ("acTL", Word8Vector.concat [be32 nFrames, be32 nPlays])

  fun mkFctl {seq, w, h, x, y, dn, dd, disp, blend} =
    mkChunk ("fcTL", Word8Vector.concat [
      be32 seq, be32 w, be32 h, be32 x, be32 y,
      be16 dn, be16 dd,
      Word8Vector.fromList [Word8.fromInt disp, Word8.fromInt blend]
    ])

  fun mkFdat (seq, data) =
    mkChunk ("fdAT", Word8Vector.concat [be32 seq, data])

  fun mkIend () = mkChunk ("IEND", Word8Vector.fromList [])

  fun rgbaRowSolid (w, h, r, g, b, a) =
    let
      val rb = 1 + w * 4
      val arr = Word8Array.array (h * rb, 0w0)
      fun yLoop y =
        if y >= h then ()
        else
          let
            val rowOff = y * rb
            val () = Word8Array.update (arr, rowOff, 0w0)
            fun xLoop x =
              if x >= w then ()
              else
                let val d = rowOff + 1 + x * 4
                in
                  Word8Array.update (arr, d, Word8.fromInt r);
                  Word8Array.update (arr, d + 1, Word8.fromInt g);
                  Word8Array.update (arr, d + 2, Word8.fromInt b);
                  Word8Array.update (arr, d + 3, Word8.fromInt a);
                  xLoop (x + 1)
                end
          in
            xLoop 0; yLoop (y + 1)
          end
      val () = yLoop 0
    in
      Zlib.compress Deflate.Default (Word8Array.vector arr)
    end

  (* Test full DisposeOp x BlendOp state machine on 4x4 RGBA8 canvas:
     Frame 0 (full 4x4): solid (100, 100, 100, 255), DisposeNone, BlendSource, delay 1/10 (100ms)
     Frame 1 (2x2 at 1,1): semi-transparent (200, 0, 0, 128), DisposePrevious, BlendOver, delay 5/0 (50ms!)
     Frame 2 (2x2 at 1,1): solid (0, 200, 0, 255), DisposeBackground, BlendSource, delay 2/25 (80ms)
     Frame 3 (1x1 at 0,0): solid (0, 0, 255, 255), DisposeNone, BlendSource, delay 1/100 (10ms)
       -> Checks that Frame 2's DisposeBackground cleared (1,1)..(2,2) to (0,0,0,0) while
          Frame 1's DisposePrevious had restored (1,1)..(2,2) back to Frame 0's (100,100,100,255) before Frame 2! *)
  fun testDisposeBlendStateMachine8Bit () =
    let
      val z0 = rgbaRowSolid (4, 4, 100, 100, 100, 255)
      val z1 = rgbaRowSolid (2, 2, 200, 0, 0, 128)
      val z2 = rgbaRowSolid (2, 2, 0, 200, 0, 255)
      val z3 = rgbaRowSolid (1, 1, 0, 0, 255, 255)
      (* Split z1 across TWO fdAT chunks to exercise multi-fdAT assembly! *)
      val z1a = Word8VectorSlice.vector (Word8VectorSlice.slice (z1, 0, SOME 4))
      val z1b = Word8VectorSlice.vector (Word8VectorSlice.slice (z1, 4, SOME (Word8Vector.length z1 - 4)))
      val apng = Word8Vector.concat [
        pngSig,
        mkIhdr (4, 4, 8, 6),
        mkActl (4, 2),
        mkFctl {seq = 0, w = 4, h = 4, x = 0, y = 0, dn = 1, dd = 10, disp = 0, blend = 0},
        mkChunk ("IDAT", z0),
        mkFctl {seq = 1, w = 2, h = 2, x = 1, y = 1, dn = 5, dd = 0, disp = 2, blend = 1},
        mkFdat (2, z1a),
        mkFdat (3, z1b),
        mkFctl {seq = 4, w = 2, h = 2, x = 1, y = 1, dn = 2, dd = 25, disp = 1, blend = 0},
        mkFdat (5, z2),
        mkFctl {seq = 6, w = 1, h = 1, x = 0, y = 0, dn = 1, dd = 100, disp = 0, blend = 0},
        mkFdat (7, z3),
        mkIend ()
      ]
      val doc = Png.decodeDocument apng
      val anim = Option.valOf (#animation doc)
      val () = check ("numPlays=2", #numPlays anim = 2)
      val () = check ("defaultIsFirstFrame=true", #defaultIsFirstFrame anim)
      val () = check ("raw frame count=4", Vector.length (#frames anim) = 4)

      val coal = Png.coalesceAnimation doc
      val () = check ("coalesced length=4", Vector.length coal = 4)
      val f0 = Vector.sub (coal, 0)
      val f1 = Vector.sub (coal, 1)
      val f2 = Vector.sub (coal, 2)
      val f3 = Vector.sub (coal, 3)

      val () = check ("f0 delayMs=100.0", near 1e~6 (#delayMs f0, 100.0))
      val () = check ("f1 delayDen=0 -> delayMs=50.0", near 1e~6 (#delayMs f1, 50.0))
      val () = check ("f2 delayMs=80.0", near 1e~6 (#delayMs f2, 80.0))
      val () = check ("f3 delayMs=10.0", near 1e~6 (#delayMs f3, 10.0))

      (* f1 at (1,1): BlendOver (200,0,0,128) over (100,100,100,255):
         r = round((200*128 + 100*127)/255) = round(150.196) = 150
         g = round((0*128 + 100*127)/255) = round(49.804) = 50
         b = 50, a = 255 *)
      val () = check ("f1 BlendOver center exact",
                      Image.getRgba8 (#image f1, 1, 1) = (0w150, 0w50, 0w50, 0w255))
      val () = check ("f1 outside sub-rect untouched",
                      Image.getRgba8 (#image f1, 0, 0) = (0w100, 0w100, 0w100, 0w255))

      (* f2 overwrote (1,1)..(2,2) with green, then DisposeBackground clears (1,1)..(2,2) *)
      val () = check ("f2 center green", Image.getRgba8 (#image f2, 1, 1) = (0w0, 0w200, 0w0, 0w255))
      (* f3 sees (1,1)..(2,2) cleared to transparent black (0,0,0,0), (0,0) blue, (3,3) still gray! *)
      val () = check ("f3 center cleared by DisposeBackground",
                      Image.getRgba8 (#image f3, 1, 1) = (0w0, 0w0, 0w0, 0w0))
      val () = check ("f3 (0,0) blue", Image.getRgba8 (#image f3, 0, 0) = (0w0, 0w0, 0w255, 0w255))
      val () = check ("f3 (3,3) still gray", Image.getRgba8 (#image f3, 3, 3) = (0w100, 0w100, 0w100, 0w255))
    in
      ()
    end

  (* Test defaultIsFirstFrame = false (IDAT is static fallback only!) AND DisposePrevious on frame 0 *)
  fun testStaticFallbackDefaultAndDisposePrevOnFrame0 () =
    let
      val zDefault = rgbaRowSolid (3, 3, 255, 255, 0, 255)  (* yellow static fallback *)
      val zF0 = rgbaRowSolid (2, 2, 255, 0, 0, 255)         (* red at (1,1), DisposePrevious on frame 0 -> Background! *)
      val zF1 = rgbaRowSolid (1, 1, 0, 0, 255, 128)         (* semi-blue at (0,0), BlendOver transparent -> (0,0,255,128) *)
      val apng = Word8Vector.concat [
        pngSig,
        mkIhdr (3, 3, 8, 6),
        mkActl (2, 0),
        mkChunk ("IDAT", zDefault),
        mkFctl {seq = 0, w = 2, h = 2, x = 1, y = 1, dn = 1, dd = 20, disp = 2, blend = 0},
        mkFdat (1, zF0),
        mkFctl {seq = 2, w = 1, h = 1, x = 0, y = 0, dn = 1, dd = 20, disp = 0, blend = 1},
        mkFdat (3, zF1),
        mkIend ()
      ]
      val doc = Png.decodeDocument apng
      val anim = Option.valOf (#animation doc)
      val coal = Png.coalesceAnimation doc
    in
      check ("defaultIsFirstFrame=false", not (#defaultIsFirstFrame anim));
      check ("default image is yellow fallback",
             Image.getRgba8 (#image doc, 0, 0) = (0w255, 0w255, 0w0, 0w255));
      check ("2 animation frames (excluding IDAT)", Vector.length coal = 2);
      (* Frame 0 rendered onto blank transparent canvas, NOT yellow fallback! *)
      check ("frame 0 (0,0) transparent",
             Image.getRgba8 (#image (Vector.sub (coal, 0)), 0, 0) = (0w0, 0w0, 0w0, 0w0));
      check ("frame 0 (1,1) red",
             Image.getRgba8 (#image (Vector.sub (coal, 0)), 1, 1) = (0w255, 0w0, 0w0, 0w255));
      (* DisposePrevious on frame 0 treated as DisposeBackground: frame 1 sees (1,1) cleared! *)
      check ("frame 1 (1,1) cleared after frame 0 DisposePrevious",
             Image.getRgba8 (#image (Vector.sub (coal, 1)), 1, 1) = (0w0, 0w0, 0w0, 0w0));
      check ("frame 1 (0,0) semi-blue over transparent",
             Image.getRgba8 (#image (Vector.sub (coal, 1)), 0, 0) = (0w0, 0w0, 0w255, 0w128))
    end

  fun test16BitApngCoalesceAndEncode () =
    let
      fun mkF16 (r0, g0, b0, a0, r1, g1, b1, a1) =
        Image.tabulate {
          width = 2, height = 2, layout = Image.Rgba16,
          colorSpace = Image.DisplayP3, alpha = Image.Unassociated
        } (fn (x, y) => if x = 1 andalso y = 1 then (r1, g1, b1, a1) else (r0, g0, b0, a0))
      val f0 = mkF16 (0.2, 0.4, 0.6, 1.0, 0.1, 0.2, 0.3, 1.0)
      val f1 = mkF16 (0.2, 0.4, 0.6, 1.0, 0.9, 0.8, 0.7, 0.5)
      val encoded = Png.encodeAnimation Png.defaultEncodeOptions {
        numPlays = 3,
        trimSubRects = true,
        frames = Vector.fromList [
          {delayNum = 1, delayDen = 30, image = f0},
          {delayNum = 2, delayDen = 30, image = f1}
        ]
      }
      val doc = Png.decodeDocument encoded
      val anim = Option.valOf (#animation doc)
      val fc1 = #control (Vector.sub (#frames anim, 1))
      val coal = Png.coalesceAnimation doc
    in
      check ("16-bit APNG trimmed sub-rect is 1x1 at (1,1)",
             #xOffset fc1 = 1 andalso #yOffset fc1 = 1
             andalso #width fc1 = 1 andalso #height fc1 = 1);
      check ("16-bit APNG coalesced preserves Rgba16",
             Image.layout (#image (Vector.sub (coal, 1))) = Image.Rgba16);
      check ("16-bit APNG coalesced preserves DisplayP3",
             case Image.colorSpace (#image (Vector.sub (coal, 1))) of Image.DisplayP3 => true | _ => false);
      check ("16-bit APNG frame 0 bit-exact",
             Image.toCompactBytes (#image (Vector.sub (coal, 0))) = Image.toCompactBytes f0);
      check ("16-bit APNG frame 1 bit-exact",
             Image.toCompactBytes (#image (Vector.sub (coal, 1))) = Image.toCompactBytes f1)
    end

  fun testEncodeAnimationTrimAndIdenticalAndInterlaced () =
    let
      val base = Image.tabulate {
        width = 8, height = 6, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn (x, y) => (Real.fromInt x / 7.0, Real.fromInt y / 5.0, 0.5, 1.0))
      val changed = Image.tabulate {
        width = 8, height = 6, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn (x, y) =>
          if x >= 3 andalso x <= 5 andalso y >= 2 andalso y <= 4 then (1.0, 0.0, 0.0, 0.75)
          else (Real.fromInt x / 7.0, Real.fromInt y / 5.0, 0.5, 1.0))
      (* Frame 2 identical to Frame 1 -> trimmed sub-rect becomes 1x1 at (0,0) *)
      val opts : Png.encode_options = {
        compression = Deflate.Fast, filter = Png.Adaptive,
        interlace = true, metadata = Png.defaultMetadata
      }
      val apng = Png.encodeAnimation opts {
        numPlays = 0,
        trimSubRects = true,
        frames = Vector.fromList [
          {delayNum = 10, delayDen = 100, image = base},
          {delayNum = 20, delayDen = 100, image = changed},
          {delayNum = 30, delayDen = 100, image = changed}
        ]
      }
      val doc = Png.decodeDocument apng
      val anim = Option.valOf (#animation doc)
      val fc1 = #control (Vector.sub (#frames anim, 1))
      val fc2 = #control (Vector.sub (#frames anim, 2))
      val coal = Png.coalesceAnimation doc
    in
      check ("trimmed frame 1 rect exact (3,2,3x3)",
             #xOffset fc1 = 3 andalso #yOffset fc1 = 2
             andalso #width fc1 = 3 andalso #height fc1 = 3);
      check ("identical frame 2 trimmed to 1x1 at (0,0)",
             #xOffset fc2 = 0 andalso #yOffset fc2 = 0
             andalso #width fc2 = 1 andalso #height fc2 = 1);
      check ("interlaced APNG frame 0 exact",
             Image.toCompactBytes (#image (Vector.sub (coal, 0))) = Image.toCompactBytes base);
      check ("interlaced APNG frame 1 exact",
             Image.toCompactBytes (#image (Vector.sub (coal, 1))) = Image.toCompactBytes changed);
      check ("interlaced APNG frame 2 exact",
             Image.toCompactBytes (#image (Vector.sub (coal, 2))) = Image.toCompactBytes changed)
    end

  fun testApngValidationErrors () =
    let
      val z = rgbaRowSolid (2, 2, 10, 20, 30, 255)
      val ihdr = mkIhdr (2, 2, 8, 6)
      val idat = mkChunk ("IDAT", z)
      val iend = mkIend ()

      (* Non-monotonic seqNum *)
      val badSeq = Word8Vector.concat [
        pngSig, ihdr, mkActl (2, 0),
        mkFctl {seq = 0, w = 2, h = 2, x = 0, y = 0, dn = 1, dd = 10, disp = 0, blend = 0},
        idat,
        mkFctl {seq = 2, w = 2, h = 2, x = 0, y = 0, dn = 1, dd = 10, disp = 0, blend = 0},
        mkFdat (3, z), iend
      ]
      val () = expectError ("non-monotonic seqNum rejected", Png.InvalidApng, fn () => Png.decodeDocument badSeq)

      (* Out-of-bounds fcTL (xOffset + width > ihdrWidth) *)
      val oobFctl = Word8Vector.concat [
        pngSig, ihdr, mkActl (2, 0),
        mkFctl {seq = 0, w = 2, h = 2, x = 0, y = 0, dn = 1, dd = 10, disp = 0, blend = 0},
        idat,
        mkFctl {seq = 1, w = 2, h = 2, x = 1, y = 0, dn = 1, dd = 10, disp = 0, blend = 0},
        mkFdat (2, z), iend
      ]
      val () = expectError ("out-of-bounds fcTL rejected", Png.InvalidApng, fn () => Png.decodeDocument oobFctl)

      (* fcTL before IDAT not full canvas *)
      val smallFctl0 = Word8Vector.concat [
        pngSig, ihdr, mkActl (1, 0),
        mkFctl {seq = 0, w = 1, h = 1, x = 0, y = 0, dn = 1, dd = 10, disp = 0, blend = 0},
        idat, iend
      ]
      val () = expectError ("fcTL before IDAT smaller than IHDR rejected",
                            Png.InvalidApng, fn () => Png.decodeDocument smallFctl0)

      (* Missing fdAT after post-IDAT fcTL *)
      val missingFdat = Word8Vector.concat [
        pngSig, ihdr, mkActl (2, 0),
        mkFctl {seq = 0, w = 2, h = 2, x = 0, y = 0, dn = 1, dd = 10, disp = 0, blend = 0},
        idat,
        mkFctl {seq = 1, w = 2, h = 2, x = 0, y = 0, dn = 1, dd = 10, disp = 0, blend = 0},
        iend
      ]
      val () = expectError ("post-IDAT fcTL missing fdAT rejected",
                            Png.InvalidApng, fn () => Png.decodeDocument missingFdat)

      (* acTL numFrames mismatch *)
      val badCount = Word8Vector.concat [
        pngSig, ihdr, mkActl (3, 0),
        mkFctl {seq = 0, w = 2, h = 2, x = 0, y = 0, dn = 1, dd = 10, disp = 0, blend = 0},
        idat, iend
      ]
      val () = expectError ("acTL numFrames mismatch rejected",
                            Png.InvalidApng, fn () => Png.decodeDocument badCount)

      (* encodeAnimation empty frames & mismatched dimensions *)
      val () = expectError ("encodeAnimation empty frames rejected", Png.InvalidApng, fn () =>
        Png.encodeAnimation Png.defaultEncodeOptions {
          numPlays = 0, trimSubRects = false, frames = Vector.fromList []
        })
      val im1 = Image.fromBytes {
        width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb,
        alpha = Image.Opaque, bytes = Word8Vector.fromList [0w0, 0w0, 0w0]
      }
      val im2 = Image.fromBytes {
        width = 2, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb,
        alpha = Image.Opaque, bytes = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w0, 0w0]
      }
      val () = expectError ("encodeAnimation mismatched frame dims rejected", Png.InvalidApng, fn () =>
        Png.encodeAnimation Png.defaultEncodeOptions {
          numPlays = 0, trimSubRects = false,
          frames = Vector.fromList [{delayNum = 1, delayDen = 10, image = im1},
                                    {delayNum = 1, delayDen = 10, image = im2}]
        })
    in
      ()
    end

  val tests =
    Test.describe "png/apng"
      [Test.it "8-bit-dispose-blend-state-machine" testDisposeBlendStateMachine8Bit,
       Test.it "static-fallback-and-dispose-prev-frame0" testStaticFallbackDefaultAndDisposePrevOnFrame0,
       Test.it "16-bit-displayp3-apng-encode-coalesce" test16BitApngCoalesceAndEncode,
       Test.it "interlaced-apng-trim-and-identical-frame" testEncodeAnimationTrimAndIdenticalAndInterlaced,
       Test.it "apng-validation-errors" testApngValidationErrors]
end

structure PngApngTestsMain =
  Main (struct val name = "png/apng" val tests = PngApngTests.tests end)
val () = PngApngTestsMain.main ()
