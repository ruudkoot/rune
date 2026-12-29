(* libraries: test/unit unicode color icc exif image *)
(* JPEG marker framing tests: SOI/EOI, arbitrary 0xFF fill bytes, 0xFF 0x00
   entropy byte stuffing, DRI/RST0..RST7 restart intervals across wraparound,
   SOF height=0 + DNL marker, O(1) inspectHeader, and APP0/APP1/APP2/APP14/COM
   plus raw APPn preservation. *)
structure JpegMarkersTests =
struct
  val check = Expect.that

  fun u8 (v, i) = Word8.toInt (Word8Vector.sub (v, i))

  fun makeGradientRgb (w : int, h : int) : Image.t =
    Image.tabulate {
      width = w, height = h, layout = Image.Rgb8,
      colorSpace = Image.SRgb, alpha = Image.Opaque
    } (fn (x, y) =>
      let
        val r = Real.fromInt ((x * 255) div Int.max (1, w - 1)) / 255.0
        val g = Real.fromInt ((y * 255) div Int.max (1, h - 1)) / 255.0
        val b = Real.fromInt (((x + y) * 127) div Int.max (1, w + h - 2)) / 255.0
      in (r, g, b, 1.0) end)

  (* Insert extra 0xFF fill bytes before every marker outside entropy data *)
  fun injectFFFillBytes (bs : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length bs
      fun loop (i, inScan, acc) =
        if i >= n then Word8Vector.fromList (List.rev acc)
        else
          let val b = u8 (bs, i)
          in
            if inScan then
              if b = 0xFF andalso i + 1 < n then
                let val b2 = u8 (bs, i + 1)
                in
                  if b2 = 0x00 then
                    (* Byte-stuffed literal 0xFF *)
                    loop (i + 2, true, 0w0 :: 0wxFF :: acc)
                  else if b2 >= 0xD0 andalso b2 <= 0xD7 then
                    (* Restart marker: inject 2 extra 0xFF fill bytes before RSTm! *)
                    loop (i + 2, true, Word8.fromInt b2 :: 0wxFF :: 0wxFF :: 0wxFF :: acc)
                  else
                    (* Exit entropy scan: inject 3 extra 0xFF fill bytes before marker *)
                    loop (i + 2, false, Word8.fromInt b2 :: 0wxFF :: 0wxFF :: 0wxFF :: 0wxFF :: acc)
                end
              else loop (i + 1, true, Word8.fromInt b :: acc)
            else if b = 0xFF andalso i + 1 < n then
              let val m = u8 (bs, i + 1)
              in
                if m = 0xD8 orelse m = 0xD9 then
                  let
                    val prefix = if i = 0 then [Word8.fromInt m, 0wxFF]
                                 else [Word8.fromInt m, 0wxFF, 0wxFF, 0wxFF]
                  in
                    loop (i + 2, false, prefix @ acc)
                  end
                else if i + 3 < n then
                  let
                    val segLen = u8 (bs, i + 2) * 256 + u8 (bs, i + 3)
                    val segEnd = i + 2 + segLen
                    fun pushSeg (k, a) =
                      if k >= segEnd orelse k >= n then a
                      else pushSeg (k + 1, Word8Vector.sub (bs, k) :: a)
                    val acc2 = pushSeg (i + 2, Word8.fromInt m :: 0wxFF :: 0wxFF :: 0wxFF :: acc)
                  in
                    loop (segEnd, m = 0xDA, acc2)
                  end
                else loop (i + 1, false, Word8.fromInt b :: acc)
              end
            else loop (i + 1, false, Word8.fromInt b :: acc)
          end
    in
      loop (0, false, [])
    end

  fun testFillBytesAndByteStuffing () =
    let
      (* High-contrast pattern at Q=100 reliably produces 0xFF 0x00 stuffed bytes *)
      val img = Image.tabulate {
        width = 32, height = 32, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val v = if ((x * 7 + y * 13) mod 3) = 0 then 1.0 else 0.0
          val w = if ((x + y) mod 2) = 0 then 0.95 else 0.05
        in (v, w, 1.0 - v, 1.0) end)
      val opts : Jpeg.encode_options = {
        quality = 100, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = false, restartInterval = 3, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      }
      val orig = Jpeg.encodeWith opts img
      (* Verify 0xFF 0x00 stuffing actually occurred in the encoded entropy stream *)
      val hasStuffing =
        let
          val n = Word8Vector.length orig
          fun scan i =
            if i + 1 >= n then false
            else if u8 (orig, i) = 0xFF andalso u8 (orig, i + 1) = 0x00 then true
            else scan (i + 1)
        in scan 0 end
      val withFills = injectFFFillBytes orig
      val d1 = Jpeg.decode orig
      val d2 = Jpeg.decode withFills
    in
      check ("encoded high-contrast image exercises 0xFF 0x00 byte stuffing", hasStuffing);
      check ("0xFF fill bytes before markers and RST decode bit-for-bit identically",
             Image.toCompactBytes d1 = Image.toCompactBytes d2);
      check ("high-contrast Q=100 Sub444 PSNR >= 45 dB", ImageConvert.psnr (img, d1) >= 45.0)
    end

  fun testRestartWraparound () =
    let
      (* 48x32 Sub444 = 6x4 = 24 MCUs; restartInterval=2 -> 11 RST markers (RST0..RST7, RST0..RST2) *)
      val img = makeGradientRgb (48, 32)
      val baseOpts : Jpeg.encode_options = {
        quality = 90, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      }
      val rstOpts : Jpeg.encode_options = {
        quality = 90, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = true, restartInterval = 2, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      }
      val progRstOpts : Jpeg.encode_options = {
        quality = 90, subsampling = Jpeg.Sub444, progressive = true,
        optimizeHuffman = true, restartInterval = 2, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      }
      val d0 = Jpeg.decode (Jpeg.encodeWith baseOpts img)
      val d1 = Jpeg.decode (Jpeg.encodeWith rstOpts img)
      val d2 = Jpeg.decode (Jpeg.encodeWith progRstOpts img)
    in
      check ("DRI/RST0..7 wraparound baseline matches no-restart bit-for-bit",
             Image.toCompactBytes d0 = Image.toCompactBytes d1);
      check ("DRI/RST0..7 wraparound progressive matches baseline bit-for-bit",
             Image.toCompactBytes d0 = Image.toCompactBytes d2)
    end

  (* Rewrite a valid SOF0 stream so SOF0 height = 0 and insert DNL (0xFF 0xDC 0x00 0x04 hi lo) before EOI *)
  fun convertToDnl (bs : Word8Vector.vector, realHeight : int) : Word8Vector.vector =
    let
      val n = Word8Vector.length bs
      val arr = Word8Array.tabulate (n, fn i => Word8Vector.sub (bs, i))
      (* Locate SOF0 (0xFF 0xC0) and zero its height field at offset + 5..6 *)
      fun findSof i =
        if i + 8 >= n then ()
        else if u8 (bs, i) = 0xFF andalso u8 (bs, i + 1) = 0xC0 then (
          Word8Array.update (arr, i + 5, 0w0);
          Word8Array.update (arr, i + 6, 0w0)
        ) else if u8 (bs, i) = 0xFF andalso u8 (bs, i + 1) = 0xD8 then
          findSof (i + 2)
        else if u8 (bs, i) = 0xFF andalso i + 3 < n then
          let val segLen = u8 (bs, i + 2) * 256 + u8 (bs, i + 3)
          in findSof (i + 2 + segLen) end
        else findSof (i + 1)
      val () = findSof 0
      val prefix = Word8ArraySlice.vector (Word8ArraySlice.slice (arr, 0, SOME (n - 2)))
      val dnlAndEoi = Word8Vector.fromList [
        0wxFF, 0wxDC, 0w0, 0w4,
        Word8.fromInt (realHeight div 256), Word8.fromInt (realHeight mod 256),
        0wxFF, 0wxD9
      ]
    in
      Word8Vector.concat [prefix, dnlAndEoi]
    end

  fun testDnlMarker () =
    let
      val img = makeGradientRgb (19, 13)
      val opts : Jpeg.encode_options = {
        quality = 92, subsampling = Jpeg.Sub420, progressive = false,
        optimizeHuffman = true, restartInterval = 2, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      }
      val normal = Jpeg.encodeWith opts img
      val dnlStream = convertToDnl (normal, 13)
      val hdr = Jpeg.inspectHeader dnlStream
      val dNormal = Jpeg.decode normal
      val docDnl = Jpeg.decodeDocument Jpeg.defaultDecodeOptions dnlStream
    in
      check ("inspectHeader reports SOF height = 0 before scan", #height hdr = 0);
      check ("DNL decoded document reports resolved height = 13", #height (#info docDnl) = 13);
      check ("DNL decoded image dimensions 19x13",
             Image.width (#image docDnl) = 19 andalso Image.height (#image docDnl) = 13);
      check ("DNL decoded pixels match normal SOF0 bit-for-bit",
             Image.toCompactBytes dNormal = Image.toCompactBytes (#image docDnl))
    end

  fun testInspectHeaderAndMetadata () =
    let
      val img = makeGradientRgb (16, 12)
      val ex = Exif.set (Exif.setOrientation (Exif.empty, 3),
                 {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "RuneCam"})
      val rawXmp = Word8Vector.fromList (List.map (Word8.fromInt o Char.ord)
                     (String.explode "http://ns.adobe.com/xap/1.0/\000<xmp/>"))
      val rawApp5 = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5]
      val meta : Jpeg.metadata = {
        jfif = SOME {versionMajor = 1, versionMinor = 2, units = 1, xDensity = 300, yDensity = 300},
        exif = SOME ex,
        icc = SOME (Icc.srgbProfile ()),
        adobe = NONE,
        comments = ["First comment", "Second comment"],
        rawAppMarkers = [{marker = 0xE1, data = rawXmp}, {marker = 0xE5, data = rawApp5}]
      }
      val opts : Jpeg.encode_options = {
        quality = 88, subsampling = Jpeg.Sub422, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = meta
      }
      val encoded = Jpeg.encodeWith opts img
      val info = Jpeg.inspectHeader encoded
      val doc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions encoded
      val m = #metadata info

      (* Corrupt the entropy scan payload after SOS; inspectHeader must still succeed in O(1)! *)
      val sosTrunc =
        let
          val n = Word8Vector.length encoded
          fun findSos i =
            if i + 3 >= n then n
            else if u8 (encoded, i) = 0xFF andalso u8 (encoded, i + 1) = 0xDA then i + 2
            else if u8 (encoded, i) = 0xFF andalso u8 (encoded, i + 1) = 0xD8 then findSos (i + 2)
            else if u8 (encoded, i) = 0xFF then
              let val segLen = u8 (encoded, i + 2) * 256 + u8 (encoded, i + 3)
              in findSos (i + 2 + segLen) end
            else findSos (i + 1)
          val cut = findSos 0
        in
          Word8VectorSlice.vector (Word8VectorSlice.slice (encoded, 0, SOME cut))
        end
      val infoFast = Jpeg.inspectHeader sosTrunc
    in
      check ("inspectHeader width/height/precision/components",
             #width info = 16 andalso #height info = 12
             andalso #precision info = 8 andalso #components info = 3);
      check ("inspectHeader mode/subsampling",
             #mode info = Jpeg.Baseline andalso #subsampling info = SOME Jpeg.Sub422);
      check ("inspectHeader stops at SOS without touching entropy data",
             #width infoFast = 16 andalso #height infoFast = 12);
      check ("JFIF density round-tripped",
             #jfif m = SOME {versionMajor = 1, versionMinor = 2, units = 1, xDensity = 300, yDensity = 300});
      check ("Exif Make and Orientation round-tripped",
             case #exif m of
               SOME e => Exif.make e = SOME "RuneCam" andalso Exif.orientation e = SOME 3
             | NONE => false);
      check ("ICC profile round-tripped byte-for-byte",
             case #icc m of
               SOME p => Icc.toBytes p = Icc.toBytes (Icc.srgbProfile ())
             | NONE => false);
      check ("COM comments preserved in order",
             #comments m = ["First comment", "Second comment"]);
      check ("raw APPn markers preserved in order",
             #rawAppMarkers m = [{marker = 0xE1, data = rawXmp}, {marker = 0xE5, data = rawApp5}]);
      check ("decodeDocument info matches inspectHeader",
             #width (#info doc) = #width info andalso #comments (#metadata (#info doc)) = #comments m)
    end

  fun testNonInterleavedDnlLinearGrayAndStream () =
    let
      fun seg (m : int, pay : int list) : int list =
        let val l = List.length pay + 2
        in [0xFF, m, l div 256, l mod 256] @ pay end
      fun toVec (xs : int list) : Word8Vector.vector =
        Word8Vector.fromList (List.map Word8.fromInt xs)

      val q8 = List.tabulate (64, fn _ => 8)
      val dcBits = [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
      val dcVals = [0, 4]
      val acBits = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
      val acVals = [0]
      val ent1c = [0x2A, 0x7F]
      val entCb = [0xA9]
      val entCr = [0x95]

      (* 1. Non-interleaved 1-comp (h=2, v=2) 16x8 DNL vs normal SOF0 *)
      val normal1c = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q8)
        @ seg (0xC0, [8, 0, 8, 0, 16, 1, 1, 0x22, 0])
        @ seg (0xC4, [0x00] @ dcBits @ dcVals)
        @ seg (0xC4, [0x10] @ acBits @ acVals)
        @ seg (0xDA, [1, 1, 0x00, 0, 63, 0]) @ ent1c
        @ [0xFF, 0xD9]
      )
      val dnl1c = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q8)
        @ seg (0xC0, [8, 0, 0, 0, 16, 1, 1, 0x22, 0])
        @ seg (0xC4, [0x00] @ dcBits @ dcVals)
        @ seg (0xC4, [0x10] @ acBits @ acVals)
        @ seg (0xDA, [1, 1, 0x00, 0, 63, 0]) @ ent1c
        @ [0xFF, 0xDC, 0x00, 0x04, 0x00, 0x08]
        @ [0xFF, 0xD9]
      )
      val imgNorm1c = Jpeg.decode normal1c
      val imgDnl1c = Jpeg.decode dnl1c
      val bytes1c = Image.toCompactBytes imgDnl1c

      (* 2. Non-interleaved 3-comp (Y 2x2, Cb 1x1, Cr 1x1) 16x8 multi-scan DNL vs normal *)
      val normal3c = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q8)
        @ seg (0xC0, [8, 0, 8, 0, 16, 3, 1, 0x22, 0, 2, 0x11, 0, 3, 0x11, 0])
        @ seg (0xC4, [0x00] @ dcBits @ dcVals)
        @ seg (0xC4, [0x10] @ acBits @ acVals)
        @ seg (0xDA, [1, 1, 0x00, 0, 63, 0]) @ ent1c
        @ seg (0xDA, [1, 2, 0x00, 0, 63, 0]) @ entCb
        @ seg (0xDA, [1, 3, 0x00, 0, 63, 0]) @ entCr
        @ [0xFF, 0xD9]
      )
      val dnl3c = toVec (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q8)
        @ seg (0xC0, [8, 0, 0, 0, 16, 3, 1, 0x22, 0, 2, 0x11, 0, 3, 0x11, 0])
        @ seg (0xC4, [0x00] @ dcBits @ dcVals)
        @ seg (0xC4, [0x10] @ acBits @ acVals)
        @ seg (0xDA, [1, 1, 0x00, 0, 63, 0]) @ ent1c
        @ [0xFF, 0xDC, 0x00, 0x04, 0x00, 0x08]
        @ seg (0xDA, [1, 2, 0x00, 0, 63, 0]) @ entCb
        @ seg (0xDA, [1, 3, 0x00, 0, 63, 0]) @ entCr
        @ [0xFF, 0xD9]
      )
      val imgNorm3c = Jpeg.decode normal3c
      val imgDnl3c = Jpeg.decode dnl3c
      val b3c = Image.toCompactBytes imgDnl3c

      (* 3. LinearGray Gray8 encodes via SGray transfer curve (~55 linear -> ~128 sRGB) *)
      val linGray = Image.fromBytes {
        width = 8, height = 8, layout = Image.Gray8,
        colorSpace = Image.LinearGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (64, fn _ => 0w55)
      }
      val decLinGray = Jpeg.decode (Jpeg.encode linGray)
      val decLinVal = u8 (Image.toCompactBytes decLinGray, 0)

      (* 4. JpegStream.openWriter fixed-buffer multi-MCU-row & unaligned strips + CMYK + Gray ICC *)
      val rgb48 = makeGradientRgb (48, 64)
      val p1 = OS.FileSys.tmpName () ^ ".s1.jpg"
      val () =
        let
          val w = JpegStream.openWriter {
            path = p1, width = 48, height = 64,
            layout = Image.Rgb8, colorSpace = Image.SRgb,
            options = Jpeg.defaultEncodeOptions
          }
        in
          JpegStream.writeRows (w, rgb48);
          JpegStream.closeWriter w
        end
      val decP1 = Jpeg.decodeFile p1

      val rgb25 = makeGradientRgb (25, 32)
      val p2a = OS.FileSys.tmpName () ^ ".s2a.jpg"
      val p2b = OS.FileSys.tmpName () ^ ".s2b.jpg"
      val () =
        let
          val wa = JpegStream.openWriter {
            path = p2a, width = 25, height = 32,
            layout = Image.Rgb8, colorSpace = Image.SRgb,
            options = Jpeg.defaultEncodeOptions
          }
          val () = (JpegStream.writeRows (wa, rgb25); JpegStream.closeWriter wa)
          val wb = JpegStream.openWriter {
            path = p2b, width = 25, height = 32,
            layout = Image.Rgb8, colorSpace = Image.SRgb,
            options = Jpeg.defaultEncodeOptions
          }
          fun feedStrips (y, []) = ()
            | feedStrips (y, sh :: rest) = (
                JpegStream.writeRows (wb, Image.crop (rgb25, {x = 0, y = y, width = 25, height = sh}));
                feedStrips (y + sh, rest)
              )
        in
          feedStrips (0, [3, 5, 11, 13]);
          JpegStream.closeWriter wb
        end
      val decP2a = Jpeg.decodeFile p2a
      val decP2b = Jpeg.decodeFile p2b

      val cmyk32 = Image.fromBytes {
        width = 32, height = 32, layout = Image.Cmyk8,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (32 * 32 * 4, fn i =>
          case i mod 4 of
            0 => 0w40
          | 1 => 0w120
          | 2 => 0w180
          | _ => 0w20)
      }
      val pCmyk = OS.FileSys.tmpName () ^ ".scmyk.jpg"
      val () =
        let
          val w = JpegStream.openWriter {
            path = pCmyk, width = 32, height = 32,
            layout = Image.Cmyk8, colorSpace = Image.DeviceCmyk,
            options = Jpeg.defaultEncodeOptions
          }
        in
          JpegStream.writeRows (w, cmyk32);
          JpegStream.closeWriter w
        end
      val decCmyk = Jpeg.decodeFile pCmyk

      val grayProf = Icc.sgrayProfile ()
      val grayIccCs = Image.IccProfile {profile = grayProf, intent = Icc.RelativeColorimetric}
      val grayIccImg = Image.fromBytes {
        width = 16, height = 16, layout = Image.Gray8,
        colorSpace = grayIccCs, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (256, fn _ => 0w128)
      }
      val pGray = OS.FileSys.tmpName () ^ ".sgray.jpg"
      val () =
        let
          val w = JpegStream.openWriter {
            path = pGray, width = 16, height = 16,
            layout = Image.Gray8, colorSpace = grayIccCs,
            options = Jpeg.defaultEncodeOptions
          }
        in
          JpegStream.writeRows (w, grayIccImg);
          JpegStream.closeWriter w
        end
      val grayInfo = Jpeg.inspectHeaderFile pGray
    in
      check ("non-interleaved 1-comp (2x2) DNL 16x8 matches normal SOF0 bit-for-bit",
             Image.width imgDnl1c = 16 andalso Image.height imgDnl1c = 8
             andalso Image.toCompactBytes imgNorm1c = bytes1c
             andalso u8 (bytes1c, 0) = 128 andalso u8 (bytes1c, 8) = 138);
      check ("non-interleaved 3-comp multi-scan DNL 16x8 matches normal SOF0 bit-for-bit",
             Image.width imgDnl3c = 16 andalso Image.height imgDnl3c = 8
             andalso Image.layout imgDnl3c = Image.Rgb8
             andalso Image.toCompactBytes imgNorm3c = b3c
             andalso Int.abs (u8 (b3c, 0) - 114) <= 2
             andalso Int.abs (u8 (b3c, 1) - 132) <= 2
             andalso Int.abs (u8 (b3c, 2) - 146) <= 2
             andalso Int.abs (u8 (b3c, 24) - 124) <= 2);
      check ("LinearGray Gray8 converts through sRGB transfer curve (~128, not ~55)",
             decLinVal >= 120 andalso decLinVal <= 136);
      check ("JpegStream.openWriter single 64-row strip (4 MCU rows) round-trips cleanly",
             Image.width decP1 = 48 andalso Image.height decP1 = 64
             andalso ImageConvert.psnr (rgb48, decP1) >= 35.0);
      check ("JpegStream.openWriter unaligned strips [3,5,11,13] match single strip bit-for-bit",
             Image.toCompactBytes decP2a = Image.toCompactBytes decP2b);
      check ("JpegStream.openWriter CMYK8 single multi-MCU strip round-trips as Cmyk8",
             Image.width decCmyk = 32 andalso Image.height decCmyk = 32
             andalso Image.layout decCmyk = Image.Cmyk8);
      check ("JpegStream.openWriter preserves Gray ICC profile",
             case #icc (#metadata grayInfo) of
               SOME p => Icc.toBytes p = Icc.toBytes grayProf
             | NONE => false);
      OS.FileSys.remove p1 handle _ => ();
      OS.FileSys.remove p2a handle _ => ();
      OS.FileSys.remove p2b handle _ => ();
      OS.FileSys.remove pCmyk handle _ => ();
      OS.FileSys.remove pGray handle _ => ()
    end

  val tests =
    Test.describe "jpeg/markers"
      [Test.it "fill-bytes-and-byte-stuffing" testFillBytesAndByteStuffing,
       Test.it "restart-wraparound" testRestartWraparound,
       Test.it "dnl-marker" testDnlMarker,
       Test.it "inspect-header-and-metadata" testInspectHeaderAndMetadata,
       Test.it "non-interleaved-dnl-linear-gray-and-stream" testNonInterleavedDnlLinearGrayAndStream]
end

structure JpegMarkersMain =
  Main (struct val name = "jpeg/markers" val tests = JpegMarkersTests.tests end)
val () = JpegMarkersMain.main ()
