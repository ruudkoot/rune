(* libraries: test/unit unicode color icc exif image *)
(* JPEG SOF3 Lossless Spatial DPCM (ITU-T T.81 Annex H) tests:
   all 7 predictors (Table H.1 Ss = 1..7), 8-bit Grayscale and 3-component RGB,
   16-bit lossless with SSSS = 16 (+32768 modulo 65536), 12-bit and 4-bit
   precisions, point transform Pt > 0, and DRI/RST0..7 restart context resets. *)
structure JpegLosslessTests =
struct
  val check = Expect.that

  fun seg (m : int, pay : int list) : int list =
    let val l = List.length pay + 2
    in [0xFF, m, l div 256, l mod 256] @ pay end

  (* Canonical 5-bit fixed-length Huffman table covering all 17 categories 0..16!
     len 5: 17 symbols (codes 00000..10000, Kraft = 17/32 < 1). *)
  val huffBits17 = [0, 0, 0, 0, 17, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  val huffVals17 = List.tabulate (17, fn i => i)

  fun intToBits (v : int, n : int) : int list =
    List.tabulate (n, fn i =>
      Word.toInt (Word.andb (Word.>> (Word.fromInt v, Word.fromInt (n - 1 - i)), 0w1)))

  fun encodeDiffBits (diffRaw : int) : int list =
    let
      (* Wrap signed diff into -32768 .. +32767 *)
      val d0 = diffRaw mod 65536
      val d = if d0 >= 32768 then d0 - 65536 else d0
    in
      if d = 0 then intToBits (0, 5)
      else if d = ~32768 then
        (* SSSS = 16: NO additional bits! *)
        intToBits (16, 5)
      else
        let
          val a = if d < 0 then ~d else d
          fun bitLen (x, n) = if x = 0 then n else bitLen (x div 2, n + 1)
          val ssss = bitLen (a, 0)
          val extra = if d > 0 then d else d + Word.toInt (Word.<< (0w1, Word.fromInt ssss)) - 1
        in
          intToBits (ssss, 5) @ intToBits (extra, ssss)
        end
    end

  fun packScanBits (bitList : int list) : int list =
    let
      val rem = List.length bitList mod 8
      val padded = if rem = 0 then bitList else bitList @ List.tabulate (8 - rem, fn _ => 1)
      fun go [] = []
        | go (b7 :: b6 :: b5 :: b4 :: b3 :: b2 :: b1 :: b0 :: rest) =
            let val byte = b7 * 128 + b6 * 64 + b5 * 32 + b4 * 16 + b3 * 8 + b2 * 4 + b1 * 2 + b0
            in if byte = 0xFF then 0xFF :: 0x00 :: go rest else byte :: go rest end
        | go _ = []
    in
      go padded
    end

  fun predict (sel : int, ra : int, rb : int, rc : int) : int =
    case sel of
      1 => ra
    | 2 => rb
    | 3 => rc
    | 4 => ra + rb - rc
    | 5 => ra + Int.div (rb - rc, 2)
    | 6 => rb + Int.div (ra - rc, 2)
    | 7 => Int.div (ra + rb, 2)
    | _ => ra

  (* Encode an arbitrary multi-component SOF3 lossless JPEG (1x1 sampling) *)
  fun buildSof3 (w : int, h : int, precision : int, pt : int, predSel : int,
                 restartInterval : int, compIds : int list,
                 planes : int vector list) : Word8Vector.vector =
    let
      val nComp = List.length compIds
      val initPred = Word.toInt (Word.<< (0w1, Word.fromInt (precision - pt - 1)))
      val ptDiv = Word.toInt (Word.<< (0w1, Word.fromInt pt))
      val shiftedPlanes = List.map (fn p => Vector.map (fn v => v div ptDiv) p) planes
      val planesV = Vector.fromList shiftedPlanes
      val bytesOut : int list ref = ref []
      val curBits : int list ref = ref []
      val mcuCount = ref 0
      val rstIdx = ref 0
      val isFirst = ref true
      val rstStartY = ref 0

      fun flushInterval () = (
        bytesOut := !bytesOut @ packScanBits (!curBits);
        curBits := []
      )

      fun row y =
        if y >= h then ()
        else
          let
            fun col x =
              if x >= w then ()
              else (
                if restartInterval > 0 andalso !mcuCount > 0 andalso (!mcuCount mod restartInterval = 0) then (
                  flushInterval ();
                  bytesOut := !bytesOut @ [0xFF, 0xD0 + (!rstIdx mod 8)];
                  rstIdx := !rstIdx + 1;
                  isFirst := true
                ) else ();
                let
                  val firstNow = !isFirst
                  val () = if firstNow then (isFirst := false; rstStartY := y) else ()
                  fun comp c =
                    if c >= nComp then ()
                    else
                      let
                        val p = Vector.sub (planesV, c)
                        val px =
                          if firstNow then initPred
                          else if y = !rstStartY then Vector.sub (p, y * w + (x - 1))
                          else if x = 0 then Vector.sub (p, (y - 1) * w)
                          else
                            predict (predSel,
                              Vector.sub (p, y * w + (x - 1)),
                              Vector.sub (p, (y - 1) * w + x),
                              Vector.sub (p, (y - 1) * w + (x - 1)))
                        val target = Vector.sub (p, y * w + x)
                        val diff = target - px
                      in
                        curBits := !curBits @ encodeDiffBits diff;
                        comp (c + 1)
                      end
                in
                  comp 0;
                  mcuCount := !mcuCount + 1;
                  col (x + 1)
                end
              )
          in col 0; row (y + 1) end

      val () = row 0
      val () = flushInterval ()

      val sofComps = List.concat (List.map (fn cid => [cid, 0x11, 0]) compIds)
      val sosComps = List.concat (List.map (fn cid => [cid, 0x00]) compIds)
      val driSeg = if restartInterval > 0 then
                     seg (0xDD, [restartInterval div 256, restartInterval mod 256])
                   else []
    in
      Word8Vector.fromList (List.map Word8.fromInt (
        [0xFF, 0xD8]
        @ seg (0xC3, [precision, h div 256, h mod 256, w div 256, w mod 256, nComp] @ sofComps)
        @ driSeg
        @ seg (0xC4, [0x00] @ huffBits17 @ huffVals17)
        @ seg (0xDA, [nComp] @ sosComps @ [predSel, 0, pt])
        @ (!bytesOut)
        @ [0xFF, 0xD9]
      ))
    end

  fun testAll7Predictors8BitExact () =
    let
      val w = 11
      val h = 9
      val rPlane = Vector.tabulate (w * h, fn i => (i * 37 + 19) mod 256)
      val gPlane = Vector.tabulate (w * h, fn i => (i * 73 + 211) mod 256)
      val bPlane = Vector.tabulate (w * h, fn i => ((i div w) * 29 + (i mod w) * 41) mod 256)
      val expectedBytes = Word8Vector.tabulate (w * h * 3, fn i =>
        let
          val pix = i div 3
          val ch = i mod 3
          val p = if ch = 0 then rPlane else if ch = 1 then gPlane else bPlane
        in Word8.fromInt (Vector.sub (p, pix)) end)

      (* Component IDs 82,71,66 ('R','G','B') -> direct RGB without YCbCr loss *)
      val all7Ok = List.all (fn pred =>
        let
          val jpg = buildSof3 (w, h, 8, 0, pred, 0, [82, 71, 66], [rPlane, gPlane, bPlane])
          val doc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions jpg
        in
          #mode (#info doc) = Jpeg.Lossless
          andalso #precision (#info doc) = 8
          andalso Image.layout (#image doc) = Image.Rgb8
          andalso Image.toCompactBytes (#image doc) = expectedBytes
        end) [1, 2, 3, 4, 5, 6, 7]
    in
      check ("SOF3 lossless predictors 1..7 recover 8-bit RGB bit-for-bit", all7Ok)
    end

  fun test16BitAndSsss16Wraparound () =
    let
      (* Deliberately include 32768 jumps triggering SSSS = 16 modulo-65536 rule! *)
      val w = 6
      val h = 4
      val samples = Vector.fromList [
            0, 32768,     0, 65535, 32767, 65535,
        32768,     0, 32768, 32767, 65535, 32767,
        10000, 42768, 12345, 54321, 21553, 60000,
        65535, 32767,     0, 32768, 65534, 32766
      ]
      val jpg = buildSof3 (w, h, 16, 0, 1, 0, [1], [samples])
      val doc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions jpg
      val img = #image doc
      val raw = Image.toCompactBytes img
      fun u16le i =
        Word8.toInt (Word8Vector.sub (raw, i * 2))
        + 256 * Word8.toInt (Word8Vector.sub (raw, i * 2 + 1))
      val exact = List.all (fn i => u16le i = Vector.sub (samples, i))
                    (List.tabulate (w * h, fn i => i))
    in
      check ("SOF3 16-bit layout is Gray16", Image.layout img = Image.Gray16);
      check ("SOF3 16-bit precision reported as 16", #precision (#info doc) = 16);
      check ("SOF3 16-bit with SSSS=16 (+32768 mod 65536) recovers every sample bit-for-bit", exact)
    end

  fun test12Bit4BitPointTransformAndRestarts () =
    let
      (* 12-bit Grayscale -> Gray16 with exact (v12 * 16 + v12 div 256) scaling, plus DRI restarts *)
      val w = 7
      val h = 5
      val s12 = Vector.tabulate (w * h, fn i => (i * 119 + 7) mod 4096)
      val jpg12 = buildSof3 (w, h, 12, 0, 4, 5, [1], [s12])
      val img12 = Jpeg.decode jpg12
      val raw12 = Image.toCompactBytes img12
      fun u16le (v, i) =
        Word8.toInt (Word8Vector.sub (v, i * 2))
        + 256 * Word8.toInt (Word8Vector.sub (v, i * 2 + 1))
      val ok12 = List.all (fn i =>
        let val v12 = Vector.sub (s12, i)
        in u16le (raw12, i) = (v12 * 16 + (v12 div 256)) end) (List.tabulate (w * h, fn i => i))

      (* 8-bit with Point Transform Pt = 2 (quantizes lower 2 bits, shifts << 2 on decode) *)
      val sPt = Vector.tabulate (w * h, fn i => ((i * 13) mod 64) * 4)
      val jpgPt = buildSof3 (w, h, 8, 2, 7, 4, [1], [sPt])
      val imgPt = Jpeg.decode jpgPt
      val rawPt = Image.toCompactBytes imgPt
      val okPt = List.all (fn i =>
        Word8.toInt (Word8Vector.sub (rawPt, i)) = Vector.sub (sPt, i))
        (List.tabulate (w * h, fn i => i))

      (* 4-bit precision (0..15 scaled to 0..255 via v*17) *)
      val s4 = Vector.fromList [0, 1, 5, 8, 12, 15]
      val jpg4 = buildSof3 (3, 2, 4, 0, 1, 0, [1], [s4])
      val img4 = Jpeg.decode jpg4
      val raw4 = Image.toCompactBytes img4
      val ok4 = List.all (fn i =>
        Word8.toInt (Word8Vector.sub (raw4, i)) = Vector.sub (s4, i) * 17) [0, 1, 2, 3, 4, 5]
    in
      check ("SOF3 12-bit + DRI restarts recovers every sample into Gray16",
             Image.layout img12 = Image.Gray16 andalso ok12);
      check ("SOF3 8-bit point transform Pt=2 + DRI restarts exact",
             Image.layout imgPt = Image.Gray8 andalso okPt);
      check ("SOF3 4-bit precision scales 0..15 -> 0..255 cleanly",
             Image.layout img4 = Image.Gray8 andalso ok4)
    end

  val tests =
    Test.describe "jpeg/lossless"
      [Test.it "all-7-predictors-8-bit-exact" testAll7Predictors8BitExact,
       Test.it "16-bit-and-ssss16-wraparound" test16BitAndSsss16Wraparound,
       Test.it "12-bit-4-bit-point-transform-and-restarts" test12Bit4BitPointTransformAndRestarts]
end

structure JpegLosslessMain =
  Main (struct val name = "jpeg/lossless" val tests = JpegLosslessTests.tests end)
val () = JpegLosslessMain.main ()
