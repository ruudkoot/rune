(* Adam7 7-pass interlacing, sub-byte MSB-first bit unpacking, 16-bit endian
   conversion, tRNS promotion, and scanline packing/unpacking
   (docs/plans/lib/image.md, M5-M6). *)
structure PngAdam7 =
struct
  val passX0 : int vector = Vector.fromList [0, 4, 0, 2, 0, 1, 0]
  val passDx : int vector = Vector.fromList [8, 8, 4, 4, 2, 2, 1]
  val passY0 : int vector = Vector.fromList [0, 0, 4, 0, 2, 0, 1]
  val passDy : int vector = Vector.fromList [8, 8, 8, 4, 4, 2, 2]

  fun passDim (n : int, start : int, step : int) : int =
    if n <= start then 0
    else (n - start + step - 1) div step

  fun safeMulAdd (acc : int, a : int, b : int) : int =
    let
      val maxI =
        case Int.maxInt of
          SOME m => m
        | NONE => 4611686018427387903
    in
      if a < 0 orelse b < 0 then
        PngChunks.fail (PngChunks.LimitExceeded, NONE, "negative scanline size")
      else if a > 0 andalso b > (maxI - acc) div a then
        PngChunks.fail (PngChunks.LimitExceeded, NONE, "unfiltered image size overflows integer")
      else
        acc + a * b
    end

  fun expectedUnfilteredBytes (
    width : int, height : int, colorType : int, bitDepth : int, interlaced : bool
  ) : int =
    if not interlaced then
      let
        val rb = PngFilter.rowBytes (width, colorType, bitDepth)
      in
        safeMulAdd (0, height, 1 + rb)
      end
    else
      let
        fun loop (p, acc) =
          if p >= 7 then acc
          else
            let
              val pw = passDim (width, Vector.sub (passX0, p), Vector.sub (passDx, p))
              val ph = passDim (height, Vector.sub (passY0, p), Vector.sub (passDy, p))
            in
              if pw = 0 orelse ph = 0 then loop (p + 1, acc)
              else
                let val rb = PngFilter.rowBytes (pw, colorType, bitDepth)
                in loop (p + 1, safeMulAdd (acc, ph, 1 + rb)) end
            end
      in
        loop (0, 0)
      end

  fun buildIndexedPalette (
    plte : Word8Vector.vector,
    trnsPalOpt : Word8Vector.vector option
  ) : Word8Vector.vector * Image.alpha_mode * int =
    let
      val entries = Word8Vector.length plte div 3
      val pal = Word8Array.array (entries * 4, 0w255)
      val hasSemiOrTrans = ref false
      val trnsLen =
        case trnsPalOpt of
          NONE => 0
        | SOME tv => Word8Vector.length tv
      fun loop i =
        if i >= entries then ()
        else
          let
            val r = Word8Vector.sub (plte, i * 3)
            val g = Word8Vector.sub (plte, i * 3 + 1)
            val b = Word8Vector.sub (plte, i * 3 + 2)
            val a =
              case trnsPalOpt of
                NONE => 0w255
              | SOME tv => if i < trnsLen then Word8Vector.sub (tv, i) else 0w255
            val () = if a <> 0w255 then hasSemiOrTrans := true else ()
          in
            Word8Array.update (pal, i * 4, r);
            Word8Array.update (pal, i * 4 + 1, g);
            Word8Array.update (pal, i * 4 + 2, b);
            Word8Array.update (pal, i * 4 + 3, a);
            loop (i + 1)
          end
      val () = loop 0
      val alphaMode =
        if !hasSemiOrTrans then Image.Unassociated else Image.Opaque
    in
      (Word8Array.vector pal, alphaMode, entries)
    end

  fun decodeLayoutAndAlpha {
    colorType : int,
    bitDepth : int,
    plte : Word8Vector.vector option,
    trnsPalette : Word8Vector.vector option,
    trnsKey : PngChunks.transparency_key option
  } : Image.pixel_layout * Image.alpha_mode * int =
    case (colorType, bitDepth) of
      (0, 16) =>
        (case trnsKey of
           SOME (PngChunks.TrnsGray _) => (Image.GrayAlpha16, Image.Unassociated, 0)
         | _ => (Image.Gray16, Image.Opaque, 0))
    | (0, _) =>
        (case trnsKey of
           SOME (PngChunks.TrnsGray _) => (Image.GrayAlpha8, Image.Unassociated, 0)
         | _ => (Image.Gray8, Image.Opaque, 0))
    | (2, 16) =>
        (case trnsKey of
           SOME (PngChunks.TrnsRgb _) => (Image.Rgba16, Image.Unassociated, 0)
         | _ => (Image.Rgb16, Image.Opaque, 0))
    | (2, _) =>
        (case trnsKey of
           SOME (PngChunks.TrnsRgb _) => (Image.Rgba8, Image.Unassociated, 0)
         | _ => (Image.Rgb8, Image.Opaque, 0))
    | (3, _) =>
        (case plte of
           NONE => PngChunks.fail (PngChunks.InvalidPalette, NONE, "indexed PNG missing PLTE")
         | SOME pv =>
             let val (pal, am, entries) = buildIndexedPalette (pv, trnsPalette)
             in (Image.Indexed8 pal, am, entries) end)
    | (4, 16) => (Image.GrayAlpha16, Image.Unassociated, 0)
    | (4, _) => (Image.GrayAlpha8, Image.Unassociated, 0)
    | (6, 16) => (Image.Rgba16, Image.Unassociated, 0)
    | (6, _) => (Image.Rgba8, Image.Unassociated, 0)
    | _ => PngChunks.fail (PngChunks.InvalidHeader, NONE, "unsupported PNG colorType/bitDepth")

  fun extractSubByte (row : Word8Array.array, px : int, bitDepth : int) : int =
    case bitDepth of
      1 =>
        let
          val b = Word8Array.sub (row, px div 8)
          val shift = Word.fromInt (7 - (px mod 8))
        in
          Word8.toInt (Word8.andb (Word8.>> (b, shift), 0w1))
        end
    | 2 =>
        let
          val b = Word8Array.sub (row, px div 4)
          val shift = Word.fromInt (6 - 2 * (px mod 4))
        in
          Word8.toInt (Word8.andb (Word8.>> (b, shift), 0w3))
        end
    | _ =>
        let
          val b = Word8Array.sub (row, px div 2)
          val shift = Word.fromInt (4 - 4 * (px mod 2))
        in
          Word8.toInt (Word8.andb (Word8.>> (b, shift), 0w15))
        end

  fun scaleSubByteGray (raw : int, bitDepth : int) : Word8.word =
    case bitDepth of
      1 => Word8.fromInt (raw * 255)
    | 2 => Word8.fromInt (raw * 85)
    | _ => Word8.fromInt (raw * 17)

  fun unpackRowInto {
    row : Word8Array.array,
    outArr : Word8Array.array,
    outStride : int,
    outBpp : int,
    colorType : int,
    bitDepth : int,
    trnsKey : PngChunks.transparency_key option,
    numPlteEntries : int,
    pw : int,
    y : int,
    x0 : int,
    dx : int
  } : unit =
    let
      val rowBase = y * outStride
      val fastDirect =
        dx = 1 andalso x0 = 0
        andalso bitDepth = 8
        andalso (case trnsKey of NONE => true | SOME _ => false)
        andalso colorType <> 3
    in
      if fastDirect then
        Word8ArraySlice.copy {
          src = Word8ArraySlice.slice (row, 0, SOME (pw * outBpp)),
          dst = outArr,
          di = rowBase
        }
      else
        case (colorType, bitDepth) of
          (0, 16) =>
            (case trnsKey of
               SOME (PngChunks.TrnsGray key) =>
                 let
                   fun loop px =
                     if px >= pw then ()
                     else
                       let
                         val hi = Word8Array.sub (row, px * 2)
                         val lo = Word8Array.sub (row, px * 2 + 1)
                         val v16 = Word8.toInt hi * 256 + Word8.toInt lo
                         val dst = rowBase + (x0 + px * dx) * 4
                         val aByte = if v16 = key then 0w0 else 0w255
                       in
                         Word8Array.update (outArr, dst, lo);
                         Word8Array.update (outArr, dst + 1, hi);
                         Word8Array.update (outArr, dst + 2, aByte);
                         Word8Array.update (outArr, dst + 3, aByte);
                         loop (px + 1)
                       end
                 in loop 0 end
             | _ =>
                 let
                   fun loop px =
                     if px >= pw then ()
                     else
                       let
                         val hi = Word8Array.sub (row, px * 2)
                         val lo = Word8Array.sub (row, px * 2 + 1)
                         val dst = rowBase + (x0 + px * dx) * 2
                       in
                         Word8Array.update (outArr, dst, lo);
                         Word8Array.update (outArr, dst + 1, hi);
                         loop (px + 1)
                       end
                 in loop 0 end)

        | (0, 8) =>
            (case trnsKey of
               SOME (PngChunks.TrnsGray key) =>
                 let
                   fun loop px =
                     if px >= pw then ()
                     else
                       let
                         val g = Word8Array.sub (row, px)
                         val dst = rowBase + (x0 + px * dx) * 2
                       in
                         Word8Array.update (outArr, dst, g);
                         Word8Array.update (outArr, dst + 1,
                           if Word8.toInt g = key then 0w0 else 0w255);
                         loop (px + 1)
                       end
                 in loop 0 end
             | _ =>
                 let
                   fun loop px =
                     if px >= pw then ()
                     else
                       let val dst = rowBase + (x0 + px * dx)
                       in
                         Word8Array.update (outArr, dst, Word8Array.sub (row, px));
                         loop (px + 1)
                       end
                 in loop 0 end)

        | (0, bd) =>
            (case trnsKey of
               SOME (PngChunks.TrnsGray key) =>
                 let
                   fun loop px =
                     if px >= pw then ()
                     else
                       let
                         val raw = extractSubByte (row, px, bd)
                         val v8 = scaleSubByteGray (raw, bd)
                         val dst = rowBase + (x0 + px * dx) * 2
                       in
                         Word8Array.update (outArr, dst, v8);
                         Word8Array.update (outArr, dst + 1, if raw = key then 0w0 else 0w255);
                         loop (px + 1)
                       end
                 in loop 0 end
             | _ =>
                 let
                   fun loop px =
                     if px >= pw then ()
                     else
                       let
                         val raw = extractSubByte (row, px, bd)
                         val v8 = scaleSubByteGray (raw, bd)
                         val dst = rowBase + (x0 + px * dx)
                       in
                         Word8Array.update (outArr, dst, v8);
                         loop (px + 1)
                       end
                 in loop 0 end)

        | (2, 16) =>
            (case trnsKey of
               SOME (PngChunks.TrnsRgb (kr, kg, kb)) =>
                 let
                   fun loop px =
                     if px >= pw then ()
                     else
                       let
                         val s = px * 6
                         val rHi = Word8Array.sub (row, s)
                         val rLo = Word8Array.sub (row, s + 1)
                         val gHi = Word8Array.sub (row, s + 2)
                         val gLo = Word8Array.sub (row, s + 3)
                         val bHi = Word8Array.sub (row, s + 4)
                         val bLo = Word8Array.sub (row, s + 5)
                         val r16 = Word8.toInt rHi * 256 + Word8.toInt rLo
                         val g16 = Word8.toInt gHi * 256 + Word8.toInt gLo
                         val b16 = Word8.toInt bHi * 256 + Word8.toInt bLo
                         val aByte =
                           if r16 = kr andalso g16 = kg andalso b16 = kb then 0w0 else 0w255
                         val dst = rowBase + (x0 + px * dx) * 8
                       in
                         Word8Array.update (outArr, dst, rLo);
                         Word8Array.update (outArr, dst + 1, rHi);
                         Word8Array.update (outArr, dst + 2, gLo);
                         Word8Array.update (outArr, dst + 3, gHi);
                         Word8Array.update (outArr, dst + 4, bLo);
                         Word8Array.update (outArr, dst + 5, bHi);
                         Word8Array.update (outArr, dst + 6, aByte);
                         Word8Array.update (outArr, dst + 7, aByte);
                         loop (px + 1)
                       end
                 in loop 0 end
             | _ =>
                 let
                   fun loop px =
                     if px >= pw then ()
                     else
                       let
                         val s = px * 6
                         val dst = rowBase + (x0 + px * dx) * 6
                       in
                         Word8Array.update (outArr, dst, Word8Array.sub (row, s + 1));
                         Word8Array.update (outArr, dst + 1, Word8Array.sub (row, s));
                         Word8Array.update (outArr, dst + 2, Word8Array.sub (row, s + 3));
                         Word8Array.update (outArr, dst + 3, Word8Array.sub (row, s + 2));
                         Word8Array.update (outArr, dst + 4, Word8Array.sub (row, s + 5));
                         Word8Array.update (outArr, dst + 5, Word8Array.sub (row, s + 4));
                         loop (px + 1)
                       end
                 in loop 0 end)

        | (2, _) =>
            (case trnsKey of
               SOME (PngChunks.TrnsRgb (kr, kg, kb)) =>
                 let
                   fun loop px =
                     if px >= pw then ()
                     else
                       let
                         val s = px * 3
                         val r = Word8Array.sub (row, s)
                         val g = Word8Array.sub (row, s + 1)
                         val b = Word8Array.sub (row, s + 2)
                         val a =
                           if Word8.toInt r = kr andalso Word8.toInt g = kg
                              andalso Word8.toInt b = kb
                           then 0w0 else 0w255
                         val dst = rowBase + (x0 + px * dx) * 4
                       in
                         Word8Array.update (outArr, dst, r);
                         Word8Array.update (outArr, dst + 1, g);
                         Word8Array.update (outArr, dst + 2, b);
                         Word8Array.update (outArr, dst + 3, a);
                         loop (px + 1)
                       end
                 in loop 0 end
             | _ =>
                 let
                   fun loop px =
                     if px >= pw then ()
                     else
                       let
                         val s = px * 3
                         val dst = rowBase + (x0 + px * dx) * 3
                       in
                         Word8Array.update (outArr, dst, Word8Array.sub (row, s));
                         Word8Array.update (outArr, dst + 1, Word8Array.sub (row, s + 1));
                         Word8Array.update (outArr, dst + 2, Word8Array.sub (row, s + 2));
                         loop (px + 1)
                       end
                 in loop 0 end)

        | (3, 8) =>
            let
              fun loop px =
                if px >= pw then ()
                else
                  let
                    val w = Word8Array.sub (row, px)
                    val idx = Word8.toInt w
                    val () =
                      if idx >= numPlteEntries then
                        PngChunks.fail (PngChunks.InvalidPalette, NONE,
                                        "indexed pixel index " ^ Int.toString idx
                                        ^ " exceeds palette size " ^ Int.toString numPlteEntries)
                      else ()
                    val dst = rowBase + (x0 + px * dx)
                  in
                    Word8Array.update (outArr, dst, w);
                    loop (px + 1)
                  end
            in loop 0 end

        | (3, bd) =>
            let
              fun loop px =
                if px >= pw then ()
                else
                  let
                    val idx = extractSubByte (row, px, bd)
                    val () =
                      if idx >= numPlteEntries then
                        PngChunks.fail (PngChunks.InvalidPalette, NONE,
                                        "indexed pixel index " ^ Int.toString idx
                                        ^ " exceeds palette size " ^ Int.toString numPlteEntries)
                      else ()
                    val dst = rowBase + (x0 + px * dx)
                  in
                    Word8Array.update (outArr, dst, Word8.fromInt idx);
                    loop (px + 1)
                  end
            in loop 0 end

        | (4, 16) =>
            let
              fun loop px =
                if px >= pw then ()
                else
                  let
                    val s = px * 4
                    val dst = rowBase + (x0 + px * dx) * 4
                  in
                    Word8Array.update (outArr, dst, Word8Array.sub (row, s + 1));
                    Word8Array.update (outArr, dst + 1, Word8Array.sub (row, s));
                    Word8Array.update (outArr, dst + 2, Word8Array.sub (row, s + 3));
                    Word8Array.update (outArr, dst + 3, Word8Array.sub (row, s + 2));
                    loop (px + 1)
                  end
            in loop 0 end

        | (4, _) =>
            let
              fun loop px =
                if px >= pw then ()
                else
                  let
                    val s = px * 2
                    val dst = rowBase + (x0 + px * dx) * 2
                  in
                    Word8Array.update (outArr, dst, Word8Array.sub (row, s));
                    Word8Array.update (outArr, dst + 1, Word8Array.sub (row, s + 1));
                    loop (px + 1)
                  end
            in loop 0 end

        | (6, 16) =>
            let
              fun loop px =
                if px >= pw then ()
                else
                  let
                    val s = px * 8
                    val dst = rowBase + (x0 + px * dx) * 8
                  in
                    Word8Array.update (outArr, dst, Word8Array.sub (row, s + 1));
                    Word8Array.update (outArr, dst + 1, Word8Array.sub (row, s));
                    Word8Array.update (outArr, dst + 2, Word8Array.sub (row, s + 3));
                    Word8Array.update (outArr, dst + 3, Word8Array.sub (row, s + 2));
                    Word8Array.update (outArr, dst + 4, Word8Array.sub (row, s + 5));
                    Word8Array.update (outArr, dst + 5, Word8Array.sub (row, s + 4));
                    Word8Array.update (outArr, dst + 6, Word8Array.sub (row, s + 7));
                    Word8Array.update (outArr, dst + 7, Word8Array.sub (row, s + 6));
                    loop (px + 1)
                  end
            in loop 0 end

        | (6, _) =>
            let
              fun loop px =
                if px >= pw then ()
                else
                  let
                    val s = px * 4
                    val dst = rowBase + (x0 + px * dx) * 4
                  in
                    Word8Array.update (outArr, dst, Word8Array.sub (row, s));
                    Word8Array.update (outArr, dst + 1, Word8Array.sub (row, s + 1));
                    Word8Array.update (outArr, dst + 2, Word8Array.sub (row, s + 2));
                    Word8Array.update (outArr, dst + 3, Word8Array.sub (row, s + 3));
                    loop (px + 1)
                  end
            in loop 0 end

        | _ =>
            PngChunks.fail (PngChunks.InvalidHeader, NONE, "unsupported PNG colorType/bitDepth")
    end

  fun decodeInflated {
    width : int,
    height : int,
    colorType : int,
    bitDepth : int,
    interlaced : bool,
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    alpha : Image.alpha_mode,
    trnsKey : PngChunks.transparency_key option,
    numPlteEntries : int,
    inflated : Word8Vector.vector
  } : Image.t =
    let
      val expected = expectedUnfilteredBytes (width, height, colorType, bitDepth, interlaced)
      val actual = Word8Vector.length inflated
      val () =
        if actual < expected then
          PngChunks.fail (PngChunks.TruncatedData, NONE,
                          "inflated PNG data truncated: expected "
                          ^ Int.toString expected ^ " bytes, got " ^ Int.toString actual)
        else if actual > expected then
          PngChunks.fail (PngChunks.InvalidZlib, NONE,
                          "inflated PNG data exceeds expected scanline size")
        else ()

      val outBpp = Image.bytesPerPixel layout
      val outStride = safeMulAdd (0, width, outBpp)
      val outBytes = safeMulAdd (0, height, outStride)
      val () =
        if outBytes > Word8Array.maxLen then
          PngChunks.fail (PngChunks.LimitExceeded, NONE, "decoded PNG image exceeds maximum buffer size")
        else ()
      val outArr = Word8Array.array (outBytes, 0w0)
      val filtBpp = PngFilter.bpp (colorType, bitDepth)
      val maxRb = PngFilter.rowBytes (width, colorType, bitDepth)
      val bufA = Word8Array.array (maxRb, 0w0)
      val bufB = Word8Array.array (maxRb, 0w0)

      fun unpackRow (row : Word8Array.array, pw : int, y : int, x0 : int, dx : int) : unit =
        unpackRowInto {
          row = row,
          outArr = outArr,
          outStride = outStride,
          outBpp = outBpp,
          colorType = colorType,
          bitDepth = bitDepth,
          trnsKey = trnsKey,
          numPlteEntries = numPlteEntries,
          pw = pw,
          y = y,
          x0 = x0,
          dx = dx
        }

      val inOff = ref 0

      fun runPass (x0 : int, dx : int, y0 : int, dy : int) : unit =
        let
          val pw = passDim (width, x0, dx)
          val ph = passDim (height, y0, dy)
        in
          if pw = 0 orelse ph = 0 then ()
          else
            let
              val prb = PngFilter.rowBytes (pw, colorType, bitDepth)
              fun rowLoop (py, prev, cur) =
                if py >= ph then ()
                else
                  (PngFilter.unfilterRow {
                     src = inflated,
                     srcOff = !inOff,
                     prev = prev,
                     hasPrev = (py > 0),
                     dst = cur,
                     rowBytes = prb,
                     bpp = filtBpp
                   };
                   inOff := !inOff + 1 + prb;
                   unpackRow (cur, pw, y0 + py * dy, x0, dx);
                   rowLoop (py + 1, cur, prev))
            in
              rowLoop (0, bufA, bufB)
            end
        end

      val () =
        if not interlaced then runPass (0, 1, 0, 1)
        else
          let
            fun passLoop p =
              if p >= 7 then ()
              else
                (runPass (Vector.sub (passX0, p), Vector.sub (passDx, p),
                          Vector.sub (passY0, p), Vector.sub (passDy, p));
                 passLoop (p + 1))
          in
            passLoop 0
          end
    in
      Image.fromBytes {
        width = width,
        height = height,
        layout = layout,
        colorSpace = colorSpace,
        alpha = alpha,
        bytes = Word8Array.vector outArr
      }
    end

  (* ---- Encoder: pack native Image.t into filtered sequential or Adam7 bytes ---- *)

  fun packRowFrom {
    srcBytes : Word8Vector.vector,
    srcOff : int,
    srcPitch : int,
    srcBpp : int,
    bitDepth : int,
    cur : Word8Array.array,
    pw : int,
    y : int,
    x0 : int,
    dx : int
  } : unit =
    let
      val rowBase = srcOff + y * srcPitch
    in
      if bitDepth = 8 then
        if dx = 1 andalso x0 = 0 then
          Word8ArraySlice.copyVec {
            src = Word8VectorSlice.slice (srcBytes, rowBase, SOME (pw * srcBpp)),
            dst = cur,
            di = 0
          }
        else
          let
            fun pxLoop px =
              if px >= pw then ()
              else
                let
                  val s = rowBase + (x0 + px * dx) * srcBpp
                  val d = px * srcBpp
                  fun bLoop k =
                    if k >= srcBpp then ()
                    else
                      (Word8Array.update (cur, d + k, Word8Vector.sub (srcBytes, s + k));
                       bLoop (k + 1))
                in
                  bLoop 0;
                  pxLoop (px + 1)
                end
          in
            pxLoop 0
          end
      else
        (* bitDepth = 16: swap little-endian u16 pairs to big-endian *)
        let
          val chans = srcBpp div 2
          fun pxLoop px =
            if px >= pw then ()
            else
              let
                val s = rowBase + (x0 + px * dx) * srcBpp
                val d = px * srcBpp
                fun cLoop c =
                  if c >= chans then ()
                  else
                    let
                      val lo = Word8Vector.sub (srcBytes, s + c * 2)
                      val hi = Word8Vector.sub (srcBytes, s + c * 2 + 1)
                    in
                      Word8Array.update (cur, d + c * 2, hi);
                      Word8Array.update (cur, d + c * 2 + 1, lo);
                      cLoop (c + 1)
                    end
              in
                cLoop 0;
                pxLoop (px + 1)
              end
        in
          pxLoop 0
        end
    end

  fun encodeImageToFiltered {
    img : Image.t,
    colorType : int,
    bitDepth : int,
    interlace : bool,
    filter : PngChunks.filter_strategy
  } : Word8Vector.vector =
    let
      val w = Image.width img
      val h = Image.height img
      val {bytes = srcBytes, offset = srcOff, pitch = srcPitch} = Image.rawBytes img
      val srcBpp = Image.bytesPerPixel (Image.layout img)
      val totalBytes = expectedUnfilteredBytes (w, h, colorType, bitDepth, interlace)
      val () =
        if totalBytes > Word8Array.maxLen then
          PngChunks.fail (PngChunks.LimitExceeded, NONE, "filtered PNG scanlines exceed maximum buffer size")
        else ()
      val outArr = Word8Array.array (totalBytes, 0w0)
      val maxRb = PngFilter.rowBytes (w, colorType, bitDepth)
      val bufA = Word8Array.array (maxRb, 0w0)
      val bufB = Word8Array.array (maxRb, 0w0)
      val scratch = PngFilter.makeScratch maxRb
      val filtBpp = PngFilter.bpp (colorType, bitDepth)
      val allowAdaptive = (colorType <> 3 andalso bitDepth >= 8)
      val outOff = ref 0

      fun packRow (cur : Word8Array.array, pw : int, y : int, x0 : int, dx : int) : unit =
        packRowFrom {
          srcBytes = srcBytes,
          srcOff = srcOff,
          srcPitch = srcPitch,
          srcBpp = srcBpp,
          bitDepth = bitDepth,
          cur = cur,
          pw = pw,
          y = y,
          x0 = x0,
          dx = dx
        }

      fun runPass (x0 : int, dx : int, y0 : int, dy : int) : unit =
        let
          val pw = passDim (w, x0, dx)
          val ph = passDim (h, y0, dy)
        in
          if pw = 0 orelse ph = 0 then ()
          else
            let
              val prb = PngFilter.rowBytes (pw, colorType, bitDepth)
              fun rowLoop (py, prev, cur) =
                if py >= ph then ()
                else
                  (packRow (cur, pw, y0 + py * dy, x0, dx);
                   PngFilter.filterRow {
                     strategy = filter,
                     allowAdaptive = allowAdaptive,
                     cur = cur,
                     prev = prev,
                     hasPrev = (py > 0),
                     out = outArr,
                     outOff = !outOff,
                     rowBytes = prb,
                     bpp = filtBpp,
                     scratch = scratch
                   };
                   outOff := !outOff + 1 + prb;
                   rowLoop (py + 1, cur, prev))
            in
              rowLoop (0, bufA, bufB)
            end
        end

      val () =
        if not interlace then runPass (0, 1, 0, 1)
        else
          let
            fun passLoop p =
              if p >= 7 then ()
              else
                (runPass (Vector.sub (passX0, p), Vector.sub (passDx, p),
                          Vector.sub (passY0, p), Vector.sub (passDy, p));
                 passLoop (p + 1))
          in
            passLoop 0
          end
    in
      Word8Array.vector outArr
    end

  (* ---- Shared color-space & encoder header helpers ---- *)

  fun resolveCicp (isGray : bool, {primaries, transfer, fullRange, ...} : PngChunks.cicp) : Image.color_space =
    if isGray then
      if fullRange andalso transfer = 8 then Image.LinearGray
      else Image.SGray
    else if not fullRange then
      Image.SRgb
    else
      case (primaries, transfer) of
        (1, 13) => Image.SRgb
      | (1, 8) => Image.LinearSRgb
      | (12, 13) => Image.DisplayP3
      | (12, 8) => Image.LinearDisplayP3
      | (1, 1) => Image.Rec709
      | (9, 14) => Image.Rec2020
      | (9, 15) => Image.Rec2020
      | (9, 16) => Image.Rec2100Pq
      | (9, 18) => Image.Rec2100Hlg
      | _ => Image.SRgb

  fun resolveColorSpace (colorType : int, layout : Image.pixel_layout, meta : PngChunks.metadata)
      : Image.color_space =
    let
      val isGray = (colorType = 0 orelse colorType = 4)
      fun fallbackFromSrgb () =
        case #srgbIntent meta of
          SOME _ => if isGray then Image.SGray else Image.SRgb
        | NONE =>
            if isGray then
              (case #gamma meta of
                 SOME g =>
                   if Real.isFinite g andalso g > 0.0 then Image.GrayGamma (1.0 / g)
                   else Image.SGray
               | NONE => Image.SGray)
            else
              (case (#chrm meta, #gamma meta) of
                 (SOME c, SOME g) =>
                   if Real.isFinite g andalso g > 0.0 then
                     let val cs = Image.CustomRgbChromaticities {chromaticities = c, gamma = 1.0 / g}
                     in if Image.isCompatibleColorSpace (layout, cs) then cs else Image.SRgb end
                   else Image.SRgb
               | _ => Image.SRgb)
    in
      case #cicp meta of
        SOME c => resolveCicp (isGray, c)
      | NONE =>
          (case #iccp meta of
             SOME {profile, ...} =>
               let
                 val ds = Icc.dataSpace profile
                 val matchesFamily =
                   (isGray andalso ds = Icc.Gray)
                   orelse (not isGray andalso ds = Icc.Rgb)
               in
                 if matchesFamily then
                   Image.IccProfile {profile = profile, intent = Icc.renderingIntent profile}
                 else
                   fallbackFromSrgb ()
               end
           | NONE => fallbackFromSrgb ())
    end

  fun isPngRgbSpace (cs : Image.color_space) : bool =
    case cs of
      Image.SRgb => true
    | Image.LinearSRgb => true
    | Image.DisplayP3 => true
    | Image.LinearDisplayP3 => true
    | Image.AdobeRgb1998 => true
    | Image.ProPhotoRgb => true
    | Image.Rec709 => true
    | Image.Rec2020 => true
    | Image.Rec2100Pq => true
    | Image.Rec2100Hlg => true
    | Image.CustomRgbChromaticities _ => true
    | Image.IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Rgb
    | _ => false

  fun isPngGraySpace (cs : Image.color_space) : bool =
    case cs of
      Image.SGray => true
    | Image.LinearGray => true
    | Image.GrayGamma _ => true
    | Image.IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Gray
    | _ => false

  fun isPngColorSpace (cs : Image.color_space) : bool =
    isPngRgbSpace cs orelse isPngGraySpace cs

  fun intentOf (cs : Image.color_space) : Icc.rendering_intent =
    case cs of
      Image.IccProfile {intent, ...} => intent
    | _ => Icc.RelativeColorimetric

  fun unpremultiplyPalette (pal : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length pal div 4
      val newPal = Word8Array.array (n * 4, 0w0)
      fun clamp255 x = if x < 0 then 0 else if x > 255 then 255 else x
      fun unpre (c, a) =
        if a = 0 then 0w0
        else if a = 255 then Word8.fromInt c
        else Word8.fromInt (clamp255 ((c * 255 + a div 2) div a))
      fun loop i =
        if i >= n then ()
        else
          let
            val r = Word8.toInt (Word8Vector.sub (pal, i * 4))
            val g = Word8.toInt (Word8Vector.sub (pal, i * 4 + 1))
            val b = Word8.toInt (Word8Vector.sub (pal, i * 4 + 2))
            val a = Word8.toInt (Word8Vector.sub (pal, i * 4 + 3))
          in
            Word8Array.update (newPal, i * 4, unpre (r, a));
            Word8Array.update (newPal, i * 4 + 1, unpre (g, a));
            Word8Array.update (newPal, i * 4 + 2, unpre (b, a));
            Word8Array.update (newPal, i * 4 + 3, Word8.fromInt a);
            loop (i + 1)
          end
      val () = loop 0
    in
      Word8Array.vector newPal
    end

  fun normalizeSpecForPng {
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    alpha : Image.alpha_mode
  } : {
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    alpha : Image.alpha_mode,
    colorType : int,
    bitDepth : int,
    changed : bool
  } =
    case layout of
      Image.Gray8 =>
        {layout = Image.Gray8, colorSpace = colorSpace, alpha = alpha,
         colorType = 0, bitDepth = 8, changed = false}
    | Image.Gray16 =>
        {layout = Image.Gray16, colorSpace = colorSpace, alpha = alpha,
         colorType = 0, bitDepth = 16, changed = false}
    | Image.GrayAlpha8 =>
        if alpha = Image.Premultiplied then
          {layout = Image.GrayAlpha8, colorSpace = colorSpace, alpha = Image.Unassociated,
           colorType = 4, bitDepth = 8, changed = true}
        else
          {layout = Image.GrayAlpha8, colorSpace = colorSpace, alpha = alpha,
           colorType = 4, bitDepth = 8, changed = false}
    | Image.GrayAlpha16 =>
        if alpha = Image.Premultiplied then
          {layout = Image.GrayAlpha16, colorSpace = colorSpace, alpha = Image.Unassociated,
           colorType = 4, bitDepth = 16, changed = true}
        else
          {layout = Image.GrayAlpha16, colorSpace = colorSpace, alpha = alpha,
           colorType = 4, bitDepth = 16, changed = false}
    | Image.Rgb8 =>
        if isPngRgbSpace colorSpace then
          {layout = Image.Rgb8, colorSpace = colorSpace, alpha = alpha,
           colorType = 2, bitDepth = 8, changed = false}
        else
          {layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque,
           colorType = 2, bitDepth = 8, changed = true}
    | Image.Rgb16 =>
        if isPngRgbSpace colorSpace then
          {layout = Image.Rgb16, colorSpace = colorSpace, alpha = alpha,
           colorType = 2, bitDepth = 16, changed = false}
        else
          {layout = Image.Rgb16, colorSpace = Image.SRgb, alpha = Image.Opaque,
           colorType = 2, bitDepth = 16, changed = true}
    | Image.Rgba8 =>
        if isPngRgbSpace colorSpace andalso alpha <> Image.Premultiplied then
          {layout = Image.Rgba8, colorSpace = colorSpace, alpha = alpha,
           colorType = 6, bitDepth = 8, changed = false}
        else
          {layout = Image.Rgba8,
           colorSpace = if isPngRgbSpace colorSpace then colorSpace else Image.SRgb,
           alpha = if alpha = Image.Premultiplied then Image.Unassociated else alpha,
           colorType = 6, bitDepth = 8, changed = true}
    | Image.Rgba16 =>
        if isPngRgbSpace colorSpace andalso alpha <> Image.Premultiplied then
          {layout = Image.Rgba16, colorSpace = colorSpace, alpha = alpha,
           colorType = 6, bitDepth = 16, changed = false}
        else
          {layout = Image.Rgba16,
           colorSpace = if isPngRgbSpace colorSpace then colorSpace else Image.SRgb,
           alpha = if alpha = Image.Premultiplied then Image.Unassociated else alpha,
           colorType = 6, bitDepth = 16, changed = true}
    | Image.Bgra8 =>
        {layout = Image.Rgba8,
         colorSpace = if isPngRgbSpace colorSpace then colorSpace else Image.SRgb,
         alpha = if alpha = Image.Premultiplied then Image.Unassociated else alpha,
         colorType = 6, bitDepth = 8, changed = true}
    | Image.Indexed8 pal =>
        if alpha = Image.Premultiplied then
          {layout = Image.Indexed8 (unpremultiplyPalette pal),
           colorSpace = colorSpace, alpha = Image.Unassociated,
           colorType = 3, bitDepth = 8, changed = true}
        else
          {layout = Image.Indexed8 pal, colorSpace = colorSpace, alpha = alpha,
           colorType = 3, bitDepth = 8, changed = false}
    | Image.Cmyk8 =>
        {layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque,
         colorType = 2, bitDepth = 8, changed = true}
    | Image.Cmyk16 =>
        {layout = Image.Rgb16, colorSpace = Image.SRgb, alpha = Image.Opaque,
         colorType = 2, bitDepth = 16, changed = true}
    | Image.Float32x4 =>
        if isPngRgbSpace colorSpace then
          {layout = Image.Rgba16, colorSpace = colorSpace, alpha = Image.Unassociated,
           colorType = 6, bitDepth = 16, changed = true}
        else if isPngGraySpace colorSpace then
          {layout = Image.GrayAlpha16, colorSpace = colorSpace, alpha = Image.Unassociated,
           colorType = 4, bitDepth = 16, changed = true}
        else
          {layout = Image.Rgba16, colorSpace = Image.SRgb, alpha = Image.Unassociated,
           colorType = 6, bitDepth = 16, changed = true}
    | Image.Float64x4 =>
        if isPngRgbSpace colorSpace then
          {layout = Image.Rgba16, colorSpace = colorSpace, alpha = Image.Unassociated,
           colorType = 6, bitDepth = 16, changed = true}
        else if isPngGraySpace colorSpace then
          {layout = Image.GrayAlpha16, colorSpace = colorSpace, alpha = Image.Unassociated,
           colorType = 4, bitDepth = 16, changed = true}
        else
          {layout = Image.Rgba16, colorSpace = Image.SRgb, alpha = Image.Unassociated,
           colorType = 6, bitDepth = 16, changed = true}

  fun normalizeForPng (img : Image.t) : Image.t * int * int =
    let
      val cs = Image.colorSpace img
      val spec = normalizeSpecForPng {
        layout = Image.layout img,
        colorSpace = cs,
        alpha = Image.alphaMode img
      }
      val img' =
        if not (#changed spec) then img
        else
          case (Image.layout img, #layout spec) of
            (Image.Indexed8 _, Image.Indexed8 pal') =>
              Image.fromBytes {
                width = Image.width img,
                height = Image.height img,
                layout = Image.Indexed8 pal',
                colorSpace = #colorSpace spec,
                alpha = Image.Unassociated,
                bytes = Image.toCompactBytes img
              }
          | (Image.GrayAlpha8, Image.GrayAlpha8) =>
              ImageConvert.convertAlpha Image.Unassociated img
          | (Image.GrayAlpha16, Image.GrayAlpha16) =>
              ImageConvert.convertAlpha Image.Unassociated img
          | _ =>
              ImageConvert.convertWith {
                layout = #layout spec,
                colorSpace = #colorSpace spec,
                alpha = #alpha spec,
                intent = intentOf cs,
                dither = ImageConvert.RoundNearest
              } img
    in
      (img', #colorType spec, #bitDepth spec)
    end

  fun buildPaletteChunks (lay : Image.pixel_layout)
      : Word8Vector.vector option * Word8Vector.vector option * int =
    case lay of
      Image.Indexed8 pal =>
        let
          val entries = Word8Vector.length pal div 4
          val plteArr = Word8Array.array (entries * 3, 0w0)
          val lastNonOpaque = ref ~1
          fun loop i =
            if i >= entries then ()
            else
              let
                val a = Word8Vector.sub (pal, i * 4 + 3)
                val () = if a <> 0w255 then lastNonOpaque := i else ()
              in
                Word8Array.update (plteArr, i * 3, Word8Vector.sub (pal, i * 4));
                Word8Array.update (plteArr, i * 3 + 1, Word8Vector.sub (pal, i * 4 + 1));
                Word8Array.update (plteArr, i * 3 + 2, Word8Vector.sub (pal, i * 4 + 2));
                loop (i + 1)
              end
          val () = loop 0
          val plteChunk = PngChunks.makeChunk ("PLTE", Word8Array.vector plteArr)
          val trnsOpt =
            if !lastNonOpaque < 0 then NONE
            else
              let
                val tLen = !lastNonOpaque + 1
                val tv = Word8Vector.tabulate (tLen, fn i => Word8Vector.sub (pal, i * 4 + 3))
              in
                SOME (PngChunks.makeChunk ("tRNS", tv))
              end
        in
          (SOME plteChunk, trnsOpt, entries)
        end
    | _ => (NONE, NONE, 0)

  fun hasExplicitColorMeta (m : PngChunks.metadata) : bool =
    Option.isSome (#cicp m)
    orelse Option.isSome (#iccp m)
    orelse Option.isSome (#srgbIntent m)
    orelse Option.isSome (#chrm m)
    orelse Option.isSome (#gamma m)

  fun colorSpaceChunks (level : Deflate.level, cs : Image.color_space, meta : PngChunks.metadata)
      : Word8Vector.vector list =
    if hasExplicitColorMeta meta then
      let
        fun opt c f = case c of NONE => [] | SOME x => [f x]
      in
        opt (#cicp meta) PngChunks.makeCicpChunk
        @ opt (#iccp meta) (fn x => PngChunks.makeIccpChunk (level, x))
        @ opt (#srgbIntent meta) PngChunks.makeSrgbChunk
        @ opt (#chrm meta) PngChunks.makeChrmChunk
        @ opt (#gamma meta) PngChunks.makeGamaChunk
      end
    else
      case cs of
        Image.SRgb => [PngChunks.makeSrgbChunk Icc.Perceptual]
      | Image.SGray => [PngChunks.makeSrgbChunk Icc.Perceptual]
      | Image.LinearGray => [PngChunks.makeGamaChunk 1.0]
      | Image.GrayGamma g => [PngChunks.makeGamaChunk (1.0 / g)]
      | Image.LinearSRgb =>
          [PngChunks.makeCicpChunk {primaries = 1, transfer = 8, matrix = 0, fullRange = true}]
      | Image.DisplayP3 =>
          [PngChunks.makeCicpChunk {primaries = 12, transfer = 13, matrix = 0, fullRange = true}]
      | Image.LinearDisplayP3 =>
          [PngChunks.makeCicpChunk {primaries = 12, transfer = 8, matrix = 0, fullRange = true}]
      | Image.AdobeRgb1998 =>
          [PngChunks.makeIccpChunk (level, {
             name = "Adobe RGB (1998)",
             profile = Icc.adobeRgb1998Profile ()
           })]
      | Image.ProPhotoRgb =>
          [PngChunks.makeChrmChunk {
             wx = 0.3457, wy = 0.3585,
             rx = 0.7347, ry = 0.2653,
             gx = 0.1596, gy = 0.8404,
             bx = 0.0366, by = 0.0001
           },
           PngChunks.makeGamaChunk (1.0 / 1.8)]
      | Image.Rec709 =>
          [PngChunks.makeCicpChunk {primaries = 1, transfer = 1, matrix = 0, fullRange = true}]
      | Image.Rec2020 =>
          [PngChunks.makeCicpChunk {primaries = 9, transfer = 14, matrix = 0, fullRange = true}]
      | Image.Rec2100Pq =>
          [PngChunks.makeCicpChunk {primaries = 9, transfer = 16, matrix = 0, fullRange = true}]
      | Image.Rec2100Hlg =>
          [PngChunks.makeCicpChunk {primaries = 9, transfer = 18, matrix = 0, fullRange = true}]
      | Image.CustomRgbChromaticities {chromaticities, gamma} =>
          [PngChunks.makeChrmChunk chromaticities, PngChunks.makeGamaChunk (1.0 / gamma)]
      | Image.IccProfile {profile, ...} =>
          let
            val rawName = Option.getOpt (Icc.description profile, "ICC Profile")
            val name = PngChunks.sanitizeProfileName rawName
          in
            [PngChunks.makeIccpChunk (level, {name = name, profile = profile})]
          end
      | _ => [PngChunks.makeSrgbChunk Icc.Perceptual]

  fun buildHeaderAndMetaChunksFromSpec {
    opts : PngChunks.encode_options,
    width : int,
    height : int,
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    colorType : int,
    bitDepth : int
  } : Word8Vector.vector list =
    let
      val level = #compression opts
      val meta = #metadata opts
      val ihdr = PngChunks.makeIhdrChunk {
        width = width,
        height = height,
        bitDepth = bitDepth,
        colorType = colorType,
        interlaced = #interlace opts
      }
      val csChunks = colorSpaceChunks (level, colorSpace, meta)
      fun opt c f = case c of NONE => [] | SOME x => [f x]
      val prePlte =
        csChunks
        @ opt (#mdcv meta) PngChunks.makeMdcvChunk
        @ opt (#clli meta) PngChunks.makeClliChunk
        @ (case #sbit meta of
             NONE => []
           | SOME sb =>
               (case PngChunks.makeSbitChunkOpt (colorType, bitDepth, sb) of
                  NONE => []
                | SOME c => [c]))
      val (plteOpt, trnsPalOpt, plteCount) = buildPaletteChunks layout
      val plteList = case plteOpt of NONE => [] | SOME c => [c]
      val trnsList =
        case trnsPalOpt of
          SOME c => [c]
        | NONE =>
            (case #trnsKey meta of
               NONE => []
             | SOME k =>
                 (case PngChunks.makeTrnsKeyChunkOpt (colorType, k) of
                    NONE => []
                  | SOME c => [c]))
      val bkgdList =
        case #background meta of
          NONE => []
        | SOME bg =>
            (case PngChunks.makeBkgdChunkOpt (colorType, plteCount, bg) of
               NONE => []
             | SOME c => [c])
      val postPlte =
        trnsList
        @ bkgdList
        @ opt (#phys meta) PngChunks.makePhysChunk
        @ opt (#time meta) PngChunks.makeTimeChunk
        @ opt (#exif meta) PngChunks.makeExifChunk
        @ List.map (fn tc => PngChunks.makeTextChunk (level, tc)) (#texts meta)
        @ List.map PngChunks.makeRawChunk (#rawChunks meta)
    in
      [PngChunks.pngSignature, ihdr] @ prePlte @ plteList @ postPlte
    end
end
