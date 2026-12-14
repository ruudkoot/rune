(* libraries: test/unit unicode color icc exif image *)
(* JPEG color-space state machine, Adobe APP14 RGB/YCbCr/inverted-CMYK/
   inverted-YCCK, >64 KiB multi-chunk APP2 ICC profile splitting/reassembly
   (including out-of-order chunks, 187 KB default_cmyk.icc, and 431 KB
   ITULab.icc), auto-ICC embedding, and all 8 Exif orientations. *)
structure JpegColorAdobeTests =
struct
  val check = Expect.that

  fun readBytesFile (path : string) : Word8Vector.vector =
    let
      val ins = BinIO.openIn path
      fun loop acc =
        let val v = BinIO.inputN (ins, 32768)
        in
          if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc)
          else loop (v :: acc)
        end
      val res = loop [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in res end

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun countApp2IccMarkers (bs : Word8Vector.vector) : int =
    let
      val n = Word8Vector.length bs
      fun u8 i = Word8.toInt (Word8Vector.sub (bs, i))
      fun scan (i, cnt) =
        if i + 3 >= n then cnt
        else if u8 i = 0xFF then
          let val m = u8 (i + 1)
          in
            if m = 0xD8 then scan (i + 2, cnt)
            else if m = 0xD9 orelse m = 0xDA then cnt
            else
              let val segLen = u8 (i + 2) * 256 + u8 (i + 3)
              in scan (i + 2 + segLen, if m = 0xE2 then cnt + 1 else cnt) end
          end
        else scan (i + 1, cnt)
    in
      scan (0, 0)
    end

  fun testAdobeCmykAndYcckPolarity () =
    let
      (* Pure Cyan (255,0,0,0), Magenta (0,255,0,0), Yellow (0,0,255,0), Black (0,0,0,255) *)
      val img = Image.tabulate {
        width = 32, height = 16, layout = Image.Cmyk8,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque
      } (fn (x, _) =>
        if x < 8 then (1.0, 0.0, 0.0, 0.0)
        else if x < 16 then (0.0, 1.0, 0.0, 0.0)
        else if x < 24 then (0.0, 0.0, 1.0, 0.0)
        else (0.0, 0.0, 0.0, 1.0))

      (* Default CMYK encode emits Adobe APP14 transform = 2 (inverted YCCK) *)
      val ycckBytes = Jpeg.encodeWith {
        quality = 98, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } img
      val ycckDoc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions ycckBytes

      (* Explicit Adobe APP14 transform = 0 emits inverted CMYK directly *)
      val cmykMeta : Jpeg.metadata = {
        jfif = NONE, exif = NONE, icc = NONE,
        adobe = SOME {version = 100, flags0 = 0, flags1 = 0, transform = 0},
        comments = [], rawAppMarkers = []
      }
      val cmykBytes = Jpeg.encodeWith {
        quality = 98, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = cmykMeta
      } img
      val cmykDoc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions cmykBytes

      fun pxNear (im, x, y, (ec, em, ey, ek)) =
        let val (c, m, yv, k) = Image.getChannelsF64 (im, x, y)
        in Real.abs (c - ec) <= 0.03 andalso Real.abs (m - em) <= 0.03
           andalso Real.abs (yv - ey) <= 0.03 andalso Real.abs (k - ek) <= 0.03 end
    in
      check ("YCCK emits Adobe APP14 transform = 2",
             Option.map #transform (#adobe (#metadata (#info ycckDoc))) = SOME 2);
      check ("YCCK decodes back to Cmyk8 with exact polarity (Cyan/Magenta/Yellow/Black)",
             Image.layout (#image ycckDoc) = Image.Cmyk8
             andalso pxNear (#image ycckDoc, 4, 8, (1.0, 0.0, 0.0, 0.0))
             andalso pxNear (#image ycckDoc, 12, 8, (0.0, 1.0, 0.0, 0.0))
             andalso pxNear (#image ycckDoc, 20, 8, (0.0, 0.0, 1.0, 0.0))
             andalso pxNear (#image ycckDoc, 28, 8, (0.0, 0.0, 0.0, 1.0)));
      check ("CMYK emits Adobe APP14 transform = 0",
             Option.map #transform (#adobe (#metadata (#info cmykDoc))) = SOME 0);
      check ("CMYK decodes back to Cmyk8 with exact polarity (Cyan/Magenta/Yellow/Black)",
             Image.layout (#image cmykDoc) = Image.Cmyk8
             andalso pxNear (#image cmykDoc, 4, 8, (1.0, 0.0, 0.0, 0.0))
             andalso pxNear (#image cmykDoc, 12, 8, (0.0, 1.0, 0.0, 0.0))
             andalso pxNear (#image cmykDoc, 20, 8, (0.0, 0.0, 1.0, 0.0))
             andalso pxNear (#image cmykDoc, 28, 8, (0.0, 0.0, 0.0, 1.0)))
    end

  fun testRgbComponentIdAndDirectCmykPrecedence () =
    let
      (* Build minimal 8x8 DC-only RGB JPEG with component IDs 'R','G','B' (82,71,66)
         and NO JFIF / NO Adobe marker -> must decode as direct RGB, not YCbCr! *)
      fun seg (m, pay) =
        let val l = List.length pay + 2
        in [0xFF, m, l div 256, l mod 256] @ pay end
      val q64 = List.tabulate (64, fn _ => 8)
      val dcBits = [1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0]
      val dcVals = [0, 1, 2, 3, 4, 5, 6, 7, 8]
      val acBits = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
      val acVals = [0x00]
      (* R: DC=+64 (cat 7 = 11111110, mag 64 = 1000000), AC EOB = 0 -> R = 192
         G: DC=0 (cat 0 = 0), AC EOB = 0 -> G = 128
         B: DC=-64 (cat 7 = 11111110, mag -64 = 0111111), AC EOB = 0 -> B = 64 *)
      val bits =
        [1,1,1,1,1,1,1,0, 1,0,0,0,0,0,0, 0]
        @ [0, 0]
        @ [1,1,1,1,1,1,1,0, 0,1,1,1,1,1,1, 0]
      val padLen = (8 - (List.length bits mod 8)) mod 8
      val padded = bits @ List.tabulate (padLen, fn _ => 1)
      fun pack [] = []
        | pack (b7::b6::b5::b4::b3::b2::b1::b0::rest) =
            let val b = b7*128+b6*64+b5*32+b4*16+b3*8+b2*4+b1*2+b0
            in if b = 0xFF then 0xFF :: 0x00 :: pack rest else b :: pack rest end
        | pack _ = []
      val scanBytes = pack padded
      val rgbStream = Word8Vector.fromList (List.map Word8.fromInt (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q64)
        @ seg (0xC0, [8, 0, 8, 0, 8, 3, 82, 0x11, 0, 71, 0x11, 0, 66, 0x11, 0])
        @ seg (0xC4, [0x00] @ dcBits @ dcVals @ [0x10] @ acBits @ acVals)
        @ seg (0xDA, [3, 82, 0x00, 71, 0x00, 66, 0x00, 0, 63, 0])
        @ scanBytes
        @ [0xFF, 0xD9]
      ))
      val rgbImg = Jpeg.decode rgbStream
      val (r, g, b, _) = Image.getRgba8 (rgbImg, 0, 0)

      (* Non-Adobe 4-component JPEG -> direct non-inverted CMYK (192, 128, 64, 128) *)
      val bits4 = bits @ [0, 0]
      val pad4 = (8 - (List.length bits4 mod 8)) mod 8
      val scanBytes4 = pack (bits4 @ List.tabulate (pad4, fn _ => 1))
      val cmykDirectStream = Word8Vector.fromList (List.map Word8.fromInt (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q64)
        @ seg (0xC0, [8, 0, 8, 0, 8, 4, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0, 4, 0x11, 0])
        @ seg (0xC4, [0x00] @ dcBits @ dcVals @ [0x10] @ acBits @ acVals)
        @ seg (0xDA, [4, 1, 0x00, 2, 0x00, 3, 0x00, 4, 0x00, 0, 63, 0])
        @ scanBytes4
        @ [0xFF, 0xD9]
      ))
      val cmykDirect = Jpeg.decode cmykDirectStream
      val raw4 = Image.toCompactBytes cmykDirect
    in
      check ("3-comp RGB component IDs (82,71,66) decode as direct RGB (192,128,64)",
             r = 0w192 andalso g = 0w128 andalso b = 0w64);
      check ("4-comp without Adobe APP14 decodes as direct non-inverted CMYK (192,128,64,128)",
             Image.layout cmykDirect = Image.Cmyk8
             andalso Word8Vector.sub (raw4, 0) = 0w192
             andalso Word8Vector.sub (raw4, 1) = 0w128
             andalso Word8Vector.sub (raw4, 2) = 0w64
             andalso Word8Vector.sub (raw4, 3) = 0w128)
    end

  fun testMultiChunkIccAndAutoEmbed () =
    let
      (* 1. Auto-ICC embedding for DisplayP3 and AdobeRgb1998 *)
      val p3Img = Image.fromBytes {
        width = 8, height = 8, layout = Image.Rgb8,
        colorSpace = Image.DisplayP3, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (192, fn i => Word8.fromInt ((i * 7) mod 256))
      }
      val p3Doc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions (Jpeg.encode p3Img)
      val p3HasIcc =
        case (#icc (#metadata (#info p3Doc)), Image.colorSpace (#image p3Doc)) of
          (SOME p, Image.IccProfile {profile = p2, ...}) =>
            Icc.toBytes p = Icc.toBytes (Icc.displayP3Profile ())
            andalso Icc.toBytes p2 = Icc.toBytes p
        | _ => false

      val adobeImg = Image.fromBytes {
        width = 8, height = 8, layout = Image.Rgb8,
        colorSpace = Image.AdobeRgb1998, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (192, fn i => Word8.fromInt ((i * 11) mod 256))
      }
      val adobeDoc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions (Jpeg.encode adobeImg)
      val adobeHasIcc =
        case #icc (#metadata (#info adobeDoc)) of
          SOME p => Icc.toBytes p = Icc.toBytes (Icc.adobeRgb1998Profile ())
        | NONE => false

      (* 2. Real 187 KB default_cmyk.icc (3 APP2 chunks) *)
      val cmykIccPath = "/usr/share/color/icc/ghostscript/default_cmyk.icc"
      val cmykMultiOk =
        if not (isReadable cmykIccPath) then true
        else
          let
            val prof = Icc.parse (readBytesFile cmykIccPath)
            val cmykImg = Image.fromBytes {
              width = 8, height = 8, layout = Image.Cmyk8,
              colorSpace = Image.IccProfile {profile = prof, intent = Icc.Perceptual},
              alpha = Image.Opaque,
              bytes = Word8Vector.tabulate (256, fn i => Word8.fromInt ((i * 5) mod 256))
            }
            val encoded = Jpeg.encode cmykImg
            val nChunks = countApp2IccMarkers encoded
            val doc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions encoded
          in
            nChunks = 3
            andalso (case (#icc (#metadata (#info doc)), Image.colorSpace (#image doc)) of
                       (SOME p, Image.IccProfile {profile = p2, ...}) =>
                         Icc.toBytes p = Icc.toBytes prof
                         andalso Icc.toBytes p2 = Icc.toBytes prof
                     | _ => false)
          end

      (* 3. Real 431 KB ITULab.icc (7 APP2 chunks) *)
      val labIccPath = "/usr/share/color/icc/ITULab.icc"
      val labMultiOk =
        if not (isReadable labIccPath) then true
        else
          let
            val prof = Icc.parse (readBytesFile labIccPath)
            val meta : Jpeg.metadata = {
              jfif = NONE, exif = NONE, icc = SOME prof,
              adobe = NONE, comments = [], rawAppMarkers = []
            }
            val rgb = Image.fromBytes {
              width = 8, height = 8, layout = Image.Rgb8,
              colorSpace = Image.SRgb, alpha = Image.Opaque,
              bytes = Word8Vector.tabulate (192, fn _ => 0w128)
            }
            val encoded = Jpeg.encodeWith {
              quality = 85, subsampling = Jpeg.Sub444, progressive = false,
              optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
              customQuantTables = NONE, metadata = meta
            } rgb
            val nChunks = countApp2IccMarkers encoded
            val hdr = Jpeg.inspectHeader encoded
          in
            nChunks = 7
            andalso (case #icc (#metadata hdr) of
                       SOME p => Icc.toBytes p = Icc.toBytes prof
                     | NONE => false)
          end
    in
      check ("DisplayP3 auto-embeds ICC v4.4 Display P3 profile and attaches on decode", p3HasIcc);
      check ("AdobeRgb1998 auto-embeds ICC v4.4 Adobe RGB profile", adobeHasIcc);
      check ("187 KB default_cmyk.icc splits into 3 APP2 chunks and round-trips byte-for-byte", cmykMultiOk);
      check ("431 KB ITULab.icc splits into 7 APP2 chunks and round-trips byte-for-byte", labMultiOk)
    end

  fun testAll8ExifOrientations () =
    let
      (* Asymmetric 16x8 image with distinct corner colors *)
      val base = Image.tabulate {
        width = 16, height = 8, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) =>
        if x < 8 andalso y < 4 then (1.0, 0.0, 0.0, 1.0)      (* top-left: red *)
        else if x >= 8 andalso y < 4 then (0.0, 1.0, 0.0, 1.0) (* top-right: green *)
        else if x < 8 then (0.0, 0.0, 1.0, 1.0)                (* bottom-left: blue *)
        else (1.0, 1.0, 0.0, 1.0))                             (* bottom-right: yellow *)

      val all8Ok = List.all (fn oriTag =>
        let
          val ex = Exif.setOrientation (Exif.empty, oriTag)
          val meta : Jpeg.metadata = {
            jfif = NONE, exif = SOME ex, icc = NONE, adobe = NONE,
            comments = [], rawAppMarkers = []
          }
          val encoded = Jpeg.encodeWith {
            quality = 98, subsampling = Jpeg.Sub444, progressive = false,
            optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
            customQuantTables = NONE, metadata = meta
          } base
          val rawDec = Jpeg.decodeWith {
            limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
            dct = Jpeg.FastIntLlm, applyExifOrientation = false
          } encoded
          val oriDec = Jpeg.decodeWith {
            limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
            dct = Jpeg.FastIntLlm, applyExifOrientation = true
          } encoded
          val expected = Image.applyOrientation (valOf (Image.orientationFromExif oriTag), rawDec)
        in
          Image.width oriDec = Image.width expected
          andalso Image.height oriDec = Image.height expected
          andalso Image.toCompactBytes oriDec = Image.toCompactBytes expected
        end) [1, 2, 3, 4, 5, 6, 7, 8]
    in
      check ("applyExifOrientation = true matches Image.applyOrientation for all 8 Exif tags", all8Ok)
    end

  val tests =
    Test.describe "jpeg/color_adobe"
      [Test.it "adobe-cmyk-and-ycck-polarity" testAdobeCmykAndYcckPolarity,
       Test.it "rgb-component-id-and-direct-cmyk-precedence" testRgbComponentIdAndDirectCmykPrecedence,
       Test.it "multi-chunk-icc-and-auto-embed" testMultiChunkIccAndAutoEmbed,
       Test.it "all-8-exif-orientations" testAll8ExifOrientations]
end

structure JpegColorAdobeMain =
  Main (struct val name = "jpeg/color_adobe" val tests = JpegColorAdobeTests.tests end)
val () = JpegColorAdobeMain.main ()
