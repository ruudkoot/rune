(* libraries: test/unit unicode checksum compress color icc exif image *)
(* PNG M5-M6 Adam7 7-pass interlacing tests: empty-pass edge dimensions
   (1x1, 2x1, 1x2, 1x3, 3x1, 3x5, 4x4, 5x3, 7x7, 8x8, 9x9, 13x17, 16x16),
   all native layouts, sub-byte 1/2/4-bit Adam7 decode, and strided subimage encode. *)
structure PngAdam7Tests =
struct
  val check = Expect.that

  val pngSig = Word8Vector.fromList [0wx89, 0wx50, 0wx4E, 0wx47, 0wx0D, 0wx0A, 0wx1A, 0wx0A]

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

  fun mkIhdr (w, h, bd, ct, interl) =
    mkChunk ("IHDR", Word8Vector.concat [
      be32 w, be32 h,
      Word8Vector.fromList [Word8.fromInt bd, Word8.fromInt ct, 0w0, 0w0, if interl then 0w1 else 0w0]
    ])

  fun mkIend () = mkChunk ("IEND", Word8Vector.fromList [])

  fun testAdam7EmptyAndOddDimensions () =
    let
      val dims = [
        (1, 1), (2, 1), (1, 2), (1, 3), (3, 1), (2, 2), (3, 5),
        (4, 4), (5, 3), (7, 7), (8, 8), (9, 9), (13, 17), (16, 16)
      ]
      val pal = Word8Vector.fromList [
        0w0,0w0,0w0,0w255, 0w255,0w0,0w0,0w200,
        0w0,0w255,0w0,0w128, 0w0,0w0,0w255,0w255
      ]
      val layouts = [
        ("Gray8", Image.Gray8, Image.SGray, Image.Opaque),
        ("Gray16", Image.Gray16, Image.SGray, Image.Opaque),
        ("GrayAlpha8", Image.GrayAlpha8, Image.SGray, Image.Unassociated),
        ("Rgb8", Image.Rgb8, Image.SRgb, Image.Opaque),
        ("Rgb16", Image.Rgb16, Image.SRgb, Image.Opaque),
        ("Rgba8", Image.Rgba8, Image.SRgb, Image.Unassociated),
        ("Rgba16", Image.Rgba16, Image.SRgb, Image.Unassociated),
        ("Indexed8", Image.Indexed8 pal, Image.SRgb, Image.Unassociated)
      ]
    in
      List.app (fn (w, h) =>
        List.app (fn (lname, lay, cs, am) =>
          let
            val bpp = Image.bytesPerPixel lay
            val bytes = Word8Vector.tabulate (w * h * bpp, fn i =>
              case lay of
                Image.Indexed8 _ => Word8.fromInt ((i * 7 + 3) mod 4)
              | _ => Word8.fromInt ((i * 31 + w * 13 + h * 17) mod 256))
            val img = Image.fromBytes {
              width = w, height = h, layout = lay,
              colorSpace = cs, alpha = am, bytes = bytes
            }
            val opts : Png.encode_options = {
              compression = Deflate.Fast,
              filter = Png.Adaptive,
              interlace = true,
              metadata = Png.defaultMetadata
            }
            val pngBytes = Png.encodeWith opts img
            val hdr = Png.inspectHeader pngBytes
            val decoded = Png.decode pngBytes
          in
            check (lname ^ " " ^ Int.toString w ^ "x" ^ Int.toString h ^ " interlaced flag",
                   #interlaced hdr);
            check (lname ^ " " ^ Int.toString w ^ "x" ^ Int.toString h ^ " bit-exact",
                   Image.toCompactBytes decoded = bytes)
          end) layouts) dims
    end

  (* Manually construct sub-byte (1-bit, 2-bit, 4-bit) Adam7 PNGs on odd dimensions
     to verify empty-pass skipping and per-pass sub-byte scanline padding! *)
  fun testSubByteAdam7Decode () =
    let
      val passX0 = [0, 4, 0, 2, 0, 1, 0]
      val passDx = [8, 8, 4, 4, 2, 2, 1]
      val passY0 = [0, 0, 4, 0, 2, 0, 1]
      val passDy = [8, 8, 8, 4, 4, 2, 2]
      fun pdim (n, s, d) = if n <= s then 0 else (n - s + d - 1) div d

      fun buildSubByteAdam7 (w, h, bd, ct, sampleAt : int * int -> int) =
        let
          fun packPass (x0, dx, y0, dy) =
            let
              val pw = pdim (w, x0, dx)
              val ph = pdim (h, y0, dy)
            in
              if pw = 0 orelse ph = 0 then []
              else
                let
                  val rb = (pw * bd + 7) div 8
                  fun buildRow py =
                    let
                      val y = y0 + py * dy
                      val arr = Word8Array.array (1 + rb, 0w0)
                      (* Use FilterNone (0) for odd rows, FilterSub (1) for even rows *)
                      val ft = if py mod 2 = 0 then 0 else 1
                      val rawRow = Word8Array.array (rb, 0w0)
                      fun pxLoop px =
                        if px >= pw then ()
                        else
                          let
                            val x = x0 + px * dx
                            val s = sampleAt (x, y)
                            val byteIdx = (px * bd) div 8
                            val shift =
                              case bd of
                                1 => 7 - (px mod 8)
                              | 2 => 6 - 2 * (px mod 4)
                              | _ => 4 - 4 * (px mod 2)
                            val cur = Word8Array.sub (rawRow, byteIdx)
                            val shifted = Word8.<< (Word8.fromInt s, Word.fromInt shift)
                          in
                            Word8Array.update (rawRow, byteIdx, Word8.orb (cur, shifted));
                            pxLoop (px + 1)
                          end
                      val () = pxLoop 0
                      val () = Word8Array.update (arr, 0, Word8.fromInt ft)
                      fun fLoop i =
                        if i >= rb then ()
                        else
                          let
                            val cur = Word8Array.sub (rawRow, i)
                            val v =
                              if ft = 0 orelse i = 0 then cur
                              else Word8.- (cur, Word8Array.sub (rawRow, i - 1))
                          in
                            Word8Array.update (arr, 1 + i, v);
                            fLoop (i + 1)
                          end
                      val () = fLoop 0
                    in
                      Word8Array.vector arr
                    end
                in
                  List.tabulate (ph, buildRow)
                end
            end
          val allPassRows =
            List.concat (List.tabulate (7, fn p =>
              packPass (List.nth (passX0, p), List.nth (passDx, p),
                        List.nth (passY0, p), List.nth (passDy, p))))
          val z = Zlib.compress Deflate.Default (Word8Vector.concat allPassRows)
          val plteChunks =
            if ct = 3 then
              let val nPal = Word.toInt (Word.<< (0w1, Word.fromInt bd))
              in [mkChunk ("PLTE", Word8Vector.tabulate (nPal * 3, fn i => Word8.fromInt ((i * 19 + 5) mod 256)))] end
            else []
        in
          Word8Vector.concat (
            [pngSig, mkIhdr (w, h, bd, ct, true)]
            @ plteChunks
            @ [mkChunk ("IDAT", z), mkIend ()])
        end

      val testDims = [(1, 1), (2, 1), (1, 3), (3, 5), (9, 7)]
    in
      List.app (fn (w, h) =>
        List.app (fn (bd, scale, maxVal) =>
          let
            fun sampleAt (x, y) = (x * 3 + y * 5 + 1) mod (maxVal + 1)
            val pngGray = buildSubByteAdam7 (w, h, bd, 0, sampleAt)
            val decGray = Png.decode pngGray
            val okGray =
              List.all (fn y =>
                List.all (fn x =>
                  Word8.toInt (#1 (Image.getRgba8 (decGray, x, y))) = sampleAt (x, y) * scale)
                (List.tabulate (w, fn x => x)))
              (List.tabulate (h, fn y => y))
            val pngIdx = buildSubByteAdam7 (w, h, bd, 3, sampleAt)
            val decIdx = Png.decode pngIdx
            val idxBytes = Image.toCompactBytes decIdx
            val okIdx =
              List.all (fn y =>
                List.all (fn x =>
                  Word8.toInt (Word8Vector.sub (idxBytes, y * w + x)) = sampleAt (x, y))
                (List.tabulate (w, fn x => x)))
              (List.tabulate (h, fn y => y))
          in
            check ("Adam7 " ^ Int.toString bd ^ "-bit gray " ^ Int.toString w ^ "x" ^ Int.toString h, okGray);
            check ("Adam7 " ^ Int.toString bd ^ "-bit indexed " ^ Int.toString w ^ "x" ^ Int.toString h, okIdx)
          end) [(1, 255, 1), (2, 85, 3), (4, 17, 15)]) testDims
    end

  fun testStridedSubimageAdam7Encode () =
    let
      val big = Image.fromBytes {
        width = 12, height = 10, layout = Image.Rgba16,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.tabulate (12 * 10 * 8, fn i => Word8.fromInt ((i * 29 + 7) mod 256))
      }
      val sub = Image.subimage (big, {x = 3, y = 2, width = 7, height = 5})
      val opts : Png.encode_options = {
        compression = Deflate.Fast,
        filter = Png.FilterPaeth,
        interlace = true,
        metadata = Png.defaultMetadata
      }
      val decoded = Png.decode (Png.encodeWith opts sub)
    in
      check ("subimage is non-compact", not (Image.isCompact sub));
      check ("strided subimage Adam7 16-bit round-trip exact",
             Image.toCompactBytes decoded = Image.toCompactBytes sub)
    end

  val tests =
    Test.describe "png/adam7"
      [Test.it "adam7-empty-and-odd-dimensions" testAdam7EmptyAndOddDimensions,
       Test.it "adam7-sub-byte-gray-and-indexed" testSubByteAdam7Decode,
       Test.it "strided-subimage-adam7-encode" testStridedSubimageAdam7Encode]
end

structure PngAdam7TestsMain =
  Main (struct val name = "png/adam7" val tests = PngAdam7Tests.tests end)
val () = PngAdam7TestsMain.main ()
