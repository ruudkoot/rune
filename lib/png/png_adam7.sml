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
      val outStride = width * outBpp
      val outArr = Word8Array.array (height * outStride, 0w0)
      val filtBpp = PngFilter.bpp (colorType, bitDepth)
      val maxRb = PngFilter.rowBytes (width, colorType, bitDepth)
      val bufA = Word8Array.array (maxRb, 0w0)
      val bufB = Word8Array.array (maxRb, 0w0)

      fun unpackRow (row : Word8Array.array, pw : int, y : int, x0 : int, dx : int) : unit =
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
      val outArr = Word8Array.array (totalBytes, 0w0)
      val maxRb = PngFilter.rowBytes (w, colorType, bitDepth)
      val bufA = Word8Array.array (maxRb, 0w0)
      val bufB = Word8Array.array (maxRb, 0w0)
      val scratch = PngFilter.makeScratch maxRb
      val filtBpp = PngFilter.bpp (colorType, bitDepth)
      val allowAdaptive = (colorType <> 3 andalso bitDepth >= 8)
      val outOff = ref 0

      fun packRow (cur : Word8Array.array, pw : int, y : int, x0 : int, dx : int) : unit =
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
end
