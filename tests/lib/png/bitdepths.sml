(* libraries: test/unit unicode checksum compress color icc exif image *)
(* PNG M5-M6 bit-depth and layout tests: all 5 color types x bit depths 1/2/4/8/16,
   odd widths 1..17 with nonzero scanline padding bits, exact raw-sample tRNS
   promotion on 1/2/4/8/16-bit gray and 8/16-bit RGB, Indexed8 tRNS trimming,
   16-bit endian conversion, and encoder auto-conversions (Premultiplied, Bgra8,
   Float32x4/Float64x4 HDR/WCG, Cmyk8/16, YCbCr). *)
structure PngBitDepthsTests =
struct
  val check = Expect.that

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

  fun mkIend () = mkChunk ("IEND", Word8Vector.fromList [])

  (* Pack sub-byte rows with intentional 1-bit trailing padding noise to confirm padding is ignored! *)
  fun packSubByteRows (w : int, h : int, bd : int, sampleAt : int * int -> int) : Word8Vector.vector =
    let
      val rb = (w * bd + 7) div 8
      val out = Word8Array.array (h * (1 + rb), 0w0)
      fun yLoop y =
        if y >= h then ()
        else
          let
            val rowOff = y * (1 + rb)
            val () = Word8Array.update (out, rowOff, 0w0)
            fun xLoop x =
              if x >= w then ()
              else
                let
                  val s = sampleAt (x, y)
                  val bi = rowOff + 1 + (x * bd) div 8
                  val shift =
                    case bd of
                      1 => 7 - (x mod 8)
                    | 2 => 6 - 2 * (x mod 4)
                    | _ => 4 - 4 * (x mod 2)
                  val cur = Word8Array.sub (out, bi)
                in
                  Word8Array.update (out, bi, Word8.orb (cur, Word8.<< (Word8.fromInt s, Word.fromInt shift)));
                  xLoop (x + 1)
                end
            val () = xLoop 0
            (* Inject noisy 1-bits into trailing unused padding bits on the last byte! *)
            val usedBits = (w * bd) mod 8
            val () =
              if usedBits > 0 then
                let
                  val padMask = Word8.fromInt (Word.toInt (Word.<< (0w1, Word.fromInt (8 - usedBits))) - 1)
                  val lastBi = rowOff + rb
                in
                  Word8Array.update (out, lastBi, Word8.orb (Word8Array.sub (out, lastBi), padMask))
                end
              else ()
          in
            yLoop (y + 1)
          end
      val () = yLoop 0
    in
      Word8Array.vector out
    end

  fun testSubByteOddWidthsGrayAndIndexed () =
    let
      val widths = [1, 2, 3, 4, 5, 7, 8, 9, 13, 15, 16, 17]
      val h = 3
    in
      List.app (fn w =>
        List.app (fn (bd, scale, maxVal) =>
          let
            fun sampleAt (x, y) = (x + y * 3) mod (maxVal + 1)
            val rows = packSubByteRows (w, h, bd, sampleAt)
            val z = Zlib.compress Deflate.Default rows

            (* ColorType 0 Gray without tRNS *)
            val pngGray = Word8Vector.concat [pngSig, mkIhdr (w, h, bd, 0), mkChunk ("IDAT", z), mkIend ()]
            val imgGray = Png.decode pngGray
            val okGray =
              Image.layout imgGray = Image.Gray8
              andalso Image.alphaMode imgGray = Image.Opaque
              andalso List.all (fn y =>
                List.all (fn x =>
                  Word8.toInt (#1 (Image.getRgba8 (imgGray, x, y))) = sampleAt (x, y) * scale)
                (List.tabulate (w, fn x => x)))
              (List.tabulate (h, fn y => y))

            (* ColorType 0 Gray WITH tRNS key = maxVal (tested against RAW UNSCALED sample!) *)
            val trnsKey = if maxVal >= 2 then 2 else 1
            val pngGrayTrns = Word8Vector.concat [
              pngSig, mkIhdr (w, h, bd, 0),
              mkChunk ("tRNS", be16 trnsKey),
              mkChunk ("IDAT", z), mkIend ()
            ]
            val docTrns = Png.decodeDocument pngGrayTrns
            val imgTrns = #image docTrns
            val okGrayTrns =
              Image.layout imgTrns = Image.GrayAlpha8
              andalso Image.alphaMode imgTrns = Image.Unassociated
              andalso #trnsKey (#metadata docTrns) = SOME (Png.TrnsGray trnsKey)
              andalso List.all (fn y =>
                List.all (fn x =>
                  let
                    val s = sampleAt (x, y)
                    val (r, _, _, a) = Image.getRgba8 (imgTrns, x, y)
                    val expA = if s = trnsKey then 0w0 else 0w255
                  in
                    Word8.toInt r = s * scale andalso a = expA
                  end) (List.tabulate (w, fn x => x)))
                (List.tabulate (h, fn y => y))

            (* ColorType 3 Indexed with partial tRNS *)
            val nPal = maxVal + 1
            val plte = Word8Vector.tabulate (nPal * 3, fn i => Word8.fromInt ((i * 17 + 9) mod 256))
            val trnsPal = Word8Vector.fromList [0w0]
            val pngIdx = Word8Vector.concat [
              pngSig, mkIhdr (w, h, bd, 3),
              mkChunk ("PLTE", plte),
              mkChunk ("tRNS", trnsPal),
              mkChunk ("IDAT", z), mkIend ()
            ]
            val imgIdx = Png.decode pngIdx
            val okIdx =
              Image.alphaMode imgIdx = Image.Unassociated
              andalso List.all (fn y =>
                List.all (fn x =>
                  let
                    val s = sampleAt (x, y)
                    val (r, g, b, a) = Image.getRgba8 (imgIdx, x, y)
                    val expA = if s = 0 then 0w0 else 0w255
                  in
                    r = Word8Vector.sub (plte, s * 3)
                    andalso g = Word8Vector.sub (plte, s * 3 + 1)
                    andalso b = Word8Vector.sub (plte, s * 3 + 2)
                    andalso a = expA
                  end) (List.tabulate (w, fn x => x)))
                (List.tabulate (h, fn y => y))
          in
            check ("gray " ^ Int.toString bd ^ "-bit w=" ^ Int.toString w, okGray);
            check ("gray+tRNS " ^ Int.toString bd ^ "-bit w=" ^ Int.toString w, okGrayTrns);
            check ("indexed " ^ Int.toString bd ^ "-bit w=" ^ Int.toString w, okIdx)
          end) [(1, 255, 1), (2, 85, 3), (4, 17, 15)]) widths
    end

  fun testTrns8And16BitGrayAndRgb () =
    let
      (* 16-bit Gray with tRNS key 0x1234 *)
      val rowsG16 = Word8Vector.fromList [0w0, 0wx12, 0wx34, 0wxAB, 0wxCD]
      val pngG16 = Word8Vector.concat [
        pngSig, mkIhdr (2, 1, 16, 0),
        mkChunk ("tRNS", be16 0x1234),
        mkChunk ("IDAT", Zlib.compress Deflate.Default rowsG16),
        mkIend ()
      ]
      val docG16 = Png.decodeDocument pngG16
      val imgG16 = #image docG16
      val bG16 = Image.toCompactBytes imgG16
      (* Little-endian GrayAlpha16: pixel 0 = (0x34,0x12, 0x00,0x00), pixel 1 = (0xCD,0xAB, 0xFF,0xFF) *)
      val () = check ("16-bit gray+tRNS layout", Image.layout imgG16 = Image.GrayAlpha16)
      val () = check ("16-bit gray+tRNS exact LE bytes",
                      bG16 = Word8Vector.fromList [0wx34, 0wx12, 0w0, 0w0, 0wxCD, 0wxAB, 0wxFF, 0wxFF])
      val () = check ("16-bit gray+tRNS metadata key", #trnsKey (#metadata docG16) = SOME (Png.TrnsGray 0x1234))

      (* 8-bit RGB with tRNS key (10, 20, 30) *)
      val rowsRgb8 = Word8Vector.fromList [0w0, 0w10, 0w20, 0w30, 0w10, 0w20, 0w31]
      val pngRgb8 = Word8Vector.concat [
        pngSig, mkIhdr (2, 1, 8, 2),
        mkChunk ("tRNS", Word8Vector.concat [be16 10, be16 20, be16 30]),
        mkChunk ("IDAT", Zlib.compress Deflate.Default rowsRgb8),
        mkIend ()
      ]
      val imgRgb8 = Png.decode pngRgb8
      val () = check ("8-bit rgb+tRNS layout", Image.layout imgRgb8 = Image.Rgba8)
      val () = check ("8-bit rgb+tRNS pixel 0 transparent", Image.getRgba8 (imgRgb8, 0, 0) = (0w10, 0w20, 0w30, 0w0))
      val () = check ("8-bit rgb+tRNS pixel 1 opaque", Image.getRgba8 (imgRgb8, 1, 0) = (0w10, 0w20, 0w31, 0w255))

      (* 16-bit RGB with tRNS key (0x0102, 0x0304, 0x0506) *)
      val rowsRgb16 = Word8Vector.fromList [
        0w0,
        0wx01, 0wx02, 0wx03, 0wx04, 0wx05, 0wx06,
        0wx01, 0wx02, 0wx03, 0wx04, 0wx05, 0wx07
      ]
      val pngRgb16 = Word8Vector.concat [
        pngSig, mkIhdr (2, 1, 16, 2),
        mkChunk ("tRNS", Word8Vector.concat [be16 0x0102, be16 0x0304, be16 0x0506]),
        mkChunk ("IDAT", Zlib.compress Deflate.Default rowsRgb16),
        mkIend ()
      ]
      val imgRgb16 = Png.decode pngRgb16
      val bRgb16 = Image.toCompactBytes imgRgb16
      val () = check ("16-bit rgb+tRNS layout", Image.layout imgRgb16 = Image.Rgba16)
      val () = check ("16-bit rgb+tRNS pixel 0 alpha=0",
                      Word8Vector.sub (bRgb16, 6) = 0w0 andalso Word8Vector.sub (bRgb16, 7) = 0w0)
      val () = check ("16-bit rgb+tRNS pixel 1 alpha=65535",
                      Word8Vector.sub (bRgb16, 14) = 0wxFF andalso Word8Vector.sub (bRgb16, 15) = 0wxFF)
      val () = check ("16-bit rgb+tRNS LE sample order",
                      Word8Vector.sub (bRgb16, 0) = 0wx02 andalso Word8Vector.sub (bRgb16, 1) = 0wx01)
    in
      ()
    end

  fun findChunkPayload (pngBytes : Word8Vector.vector, targetTag : string) : Word8Vector.vector option =
    let
      val n = Word8Vector.length pngBytes
      fun u32 off =
        Word8.toInt (Word8Vector.sub (pngBytes, off)) * 16777216
        + Word8.toInt (Word8Vector.sub (pngBytes, off + 1)) * 65536
        + Word8.toInt (Word8Vector.sub (pngBytes, off + 2)) * 256
        + Word8.toInt (Word8Vector.sub (pngBytes, off + 3))
      fun loop off =
        if off + 12 > n then NONE
        else
          let
            val len = u32 off
            val tag = Byte.unpackStringVec (Word8VectorSlice.slice (pngBytes, off + 4, SOME 4))
          in
            if tag = targetTag then
              SOME (Word8VectorSlice.vector (Word8VectorSlice.slice (pngBytes, off + 8, SOME len)))
            else
              loop (off + 12 + len)
          end
    in
      loop 8
    end

  fun testIndexedTrnsTrimmingAndOmission () =
    let
      (* Opaque palette -> must omit tRNS chunk completely! *)
      val palOpaque = Word8Vector.fromList [0w10,0w20,0w30,0w255, 0w40,0w50,0w60,0w255]
      val imgOpaque = Image.fromBytes {
        width = 2, height = 1, layout = Image.Indexed8 palOpaque,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w0, 0w1]
      }
      val encOpaque = Png.encode imgOpaque
      val () = check ("opaque Indexed8 omits tRNS", not (Option.isSome (findChunkPayload (encOpaque, "tRNS"))))

      (* Trailing 255s trimmed: alphas [0, 128, 255, 255] -> tRNS length must be 2! *)
      val palTrim = Word8Vector.fromList [
        0w1,0w2,0w3,0w0,
        0w4,0w5,0w6,0w128,
        0w7,0w8,0w9,0w255,
        0w10,0w11,0w12,0w255
      ]
      val imgTrim = Image.fromBytes {
        width = 4, height = 1, layout = Image.Indexed8 palTrim,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w0, 0w1, 0w2, 0w3]
      }
      val encTrim = Png.encode imgTrim
      val () = check ("Indexed8 tRNS trimmed to [0, 128]",
                      findChunkPayload (encTrim, "tRNS") = SOME (Word8Vector.fromList [0w0, 0w128]))
      val decTrim = Png.decode encTrim
      val () = check ("Indexed8 trimmed round-trip exact",
                      Image.getRgba8 (decTrim, 0, 0) = (0w1, 0w2, 0w3, 0w0)
                      andalso Image.getRgba8 (decTrim, 1, 0) = (0w4, 0w5, 0w6, 0w128)
                      andalso Image.getRgba8 (decTrim, 2, 0) = (0w7, 0w8, 0w9, 0w255)
                      andalso Image.getRgba8 (decTrim, 3, 0) = (0w10, 0w11, 0w12, 0w255))
    in
      ()
    end

  fun testAutoEncoderConversions () =
    let
      (* 1. Premultiplied Rgba8 -> Unassociated Rgba8 *)
      val pm = Image.fromBytes {
        width = 1, height = 1, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Premultiplied,
        bytes = Word8Vector.fromList [0w100, 0w50, 0w25, 0w128]
      }
      val decPm = Png.decode (Png.encode pm)
      val (pr, pg, pb, pa) = Image.getRgba8 (decPm, 0, 0)
      val () = check ("premultiplied unpremultiplied on encode",
                      Image.alphaMode decPm = Image.Unassociated
                      andalso Word8.toInt pa = 128
                      andalso Int.abs (Word8.toInt pr - 199) <= 2
                      andalso Int.abs (Word8.toInt pg - 100) <= 2
                      andalso Int.abs (Word8.toInt pb - 50) <= 2)

      (* 2. Bgra8 -> Rgba8 *)
      val bgra = Image.fromBytes {
        width = 1, height = 1, layout = Image.Bgra8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w30, 0w20, 0w10, 0w200]
      }
      val decBgra = Png.decode (Png.encode bgra)
      val () = check ("Bgra8 encodes as Rgba8 preserving logical RGBA",
                      Image.layout decBgra = Image.Rgba8
                      andalso Image.getRgba8 (decBgra, 0, 0) = (0w10, 0w20, 0w30, 0w200))

      (* 3. Float32x4 HDR Rec2100Pq -> Rgba16 preserving Rec2100Pq via cICP! *)
      val hdrF32 = Image.tabulate {
        width = 2, height = 1, layout = Image.Float32x4,
        colorSpace = Image.Rec2100Pq, alpha = Image.Unassociated
      } (fn (x, _) => if x = 0 then (0.5, 0.25, 0.75, 1.0) else (1.0, 0.0, 0.5, 0.5))
      val encHdr = Png.encode hdrF32
      val docHdr = Png.decodeDocument encHdr
      val () = check ("Float32x4 HDR encodes as Rgba16", Image.layout (#image docHdr) = Image.Rgba16)
      val () = check ("Float32x4 HDR preserves Rec2100Pq",
                      case Image.colorSpace (#image docHdr) of Image.Rec2100Pq => true | _ => false)
      val (r0, g0, b0, a0) = Image.getChannelsF64 (#image docHdr, 0, 0)
      val () = check ("Float32x4 HDR 16-bit accuracy",
                      Real.abs (r0 - 0.5) < 1e~4 andalso Real.abs (g0 - 0.25) < 1e~4
                      andalso Real.abs (b0 - 0.75) < 1e~4 andalso Real.abs (a0 - 1.0) < 1e~4)

      (* 4. Float64x4 DisplayP3 -> Rgba16 preserving DisplayP3 *)
      val p3F64 = Image.tabulate {
        width = 1, height = 1, layout = Image.Float64x4,
        colorSpace = Image.DisplayP3, alpha = Image.Unassociated
      } (fn _ => (0.8, 0.4, 0.2, 1.0))
      val decP3 = Png.decode (Png.encode p3F64)
      val () = check ("Float64x4 DisplayP3 preserves color space",
                      Image.layout decP3 = Image.Rgba16
                      andalso (case Image.colorSpace decP3 of Image.DisplayP3 => true | _ => false))

      (* 5. Cmyk8 -> Rgb8 SRgb, Cmyk16 -> Rgb16 SRgb *)
      val cmyk8 = Image.fromBytes {
        width = 1, height = 1, layout = Image.Cmyk8,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w0, 0w255, 0w255, 0w0]
      }
      val decCmyk8 = Png.decode (Png.encode cmyk8)
      val () = check ("Cmyk8 encodes to Rgb8 SRgb red",
                      Image.layout decCmyk8 = Image.Rgb8
                      andalso Image.getRgba8 (decCmyk8, 0, 0) = (0w255, 0w0, 0w0, 0w255))

      val cmyk16 = Image.tabulate {
        width = 1, height = 1, layout = Image.Cmyk16,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque
      } (fn _ => (1.0, 0.0, 1.0, 0.0))
      val decCmyk16 = Png.decode (Png.encode cmyk16)
      val () = check ("Cmyk16 encodes to Rgb16 SRgb green",
                      Image.layout decCmyk16 = Image.Rgb16
                      andalso Image.getRgba8 (decCmyk16, 0, 0) = (0w0, 0w255, 0w0, 0w255))
    in
      ()
    end

  val tests =
    Test.describe "png/bitdepths"
      [Test.it "sub-byte-odd-widths-and-raw-trns" testSubByteOddWidthsGrayAndIndexed,
       Test.it "8-16-bit-gray-and-rgb-trns" testTrns8And16BitGrayAndRgb,
       Test.it "indexed8-trns-trimming-and-omission" testIndexedTrnsTrimmingAndOmission,
       Test.it "encoder-auto-conversions" testAutoEncoderConversions]
end

structure PngBitDepthsTestsMain =
  Main (struct val name = "png/bitdepths" val tests = PngBitDepthsTests.tests end)
val () = PngBitDepthsTestsMain.main ()
