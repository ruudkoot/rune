(* APNG animation frame decoding, PNG-3 section 11.3.7 canvas coalescing,
   and dirty-rectangle computation (docs/plans/lib/image.md, M6). *)
structure PngApng =
struct
  type animation = {
    numPlays : int,
    defaultIsFirstFrame : bool,
    frames : {control : PngChunks.frame_control, subImage : Image.t} vector
  }

  type document = {
    header : PngChunks.header_info,
    image : Image.t,
    metadata : PngChunks.metadata,
    animation : animation option
  }

  fun decodeAnimation {
    parsed : PngChunks.parsed_stream,
    defaultImg : Image.t,
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    alpha : Image.alpha_mode,
    numPlteEntries : int
  } : animation option =
    case #actl parsed of
      NONE => NONE
    | SOME {numPlays, ...} =>
        let
          val hdr = #header parsed
          val ct = #colorType hdr
          val bd = #bitDepth hdr
          val interl = #interlaced hdr
          val trnsKey = #trnsKey (#metadata parsed)
          val defaultIsFirst = Option.isSome (#defaultFctl parsed)

          val frame0 =
            case #defaultFctl parsed of
              NONE => []
            | SOME fc0 => [{control = fc0, subImage = defaultImg}]

          fun decodePost {control : PngChunks.frame_control, fdatChunks : Word8VectorSlice.slice list} =
            let
              val zdata = PngChunks.concatSlices fdatChunks
              val fw = #width control
              val fh = #height control
              val exact = PngAdam7.expectedUnfilteredBytes (fw, fh, ct, bd, interl)
              val inflated = PngChunks.inflateBounded (exact, zdata, NONE)
              val subImg = PngAdam7.decodeInflated {
                width = fw,
                height = fh,
                colorType = ct,
                bitDepth = bd,
                interlaced = interl,
                layout = layout,
                colorSpace = colorSpace,
                alpha = alpha,
                trnsKey = trnsKey,
                numPlteEntries = numPlteEntries,
                inflated = inflated
              }
            in
              {control = control, subImage = subImg}
            end

          val postDecoded = List.map decodePost (#postFrames parsed)
          val allFrames = Vector.fromList (frame0 @ postDecoded)
        in
          SOME {
            numPlays = numPlays,
            defaultIsFirstFrame = defaultIsFirst,
            frames = allFrames
          }
        end

  (* ---- Canvas coalescing (PNG-3 section 11.3.7) ---- *)

  fun clampInt (lo : int, hi : int, n : int) : int =
    if n < lo then lo else if n > hi then hi else n

  fun canvasColorSpace (canvasLayout : Image.pixel_layout, srcCs : Image.color_space) : Image.color_space =
    if Image.isCompatibleColorSpace (canvasLayout, srcCs) then srcCs
    else
      case srcCs of
        Image.LinearGray => Image.LinearSRgb
      | _ => Image.SRgb

  fun isDirectGrayToRgbSpace (srcCs : Image.color_space) : bool =
    case srcCs of
      Image.SGray => true
    | Image.LinearGray => true
    | _ => false

  fun toRgba8Bytes (subImg : Image.t, canvasCs : Image.color_space) : Word8Vector.vector =
    let
      val srcCs = Image.colorSpace subImg
      val lay = Image.layout subImg
      val direct =
        Image.isCompatibleColorSpace (Image.Rgba8, srcCs)
        orelse isDirectGrayToRgbSpace srcCs
      fun directCopy () =
        case lay of
          Image.Rgba8 => Image.toCompactBytes subImg
        | _ =>
            let
              val w = Image.width subImg
              val h = Image.height subImg
              val out = Word8Array.array (w * h * 4, 0w0)
              fun yLoop y =
                if y >= h then ()
                else
                  let
                    fun xLoop x =
                      if x >= w then ()
                      else
                        let
                          val (r, g, b, a) = Image.getRgba8 (subImg, x, y)
                          val d = (y * w + x) * 4
                        in
                          Word8Array.update (out, d, r);
                          Word8Array.update (out, d + 1, g);
                          Word8Array.update (out, d + 2, b);
                          Word8Array.update (out, d + 3, a);
                          xLoop (x + 1)
                        end
                  in
                    xLoop 0;
                    yLoop (y + 1)
                  end
              val () = yLoop 0
            in
              Word8Array.vector out
            end
    in
      if not direct then
        let
          val intent =
            case srcCs of
              Image.IccProfile {intent, ...} => intent
            | _ => Icc.RelativeColorimetric
        in
          (Image.toCompactBytes (ImageConvert.convertWith {
            layout = Image.Rgba8,
            colorSpace = canvasCs,
            alpha = Image.Unassociated,
            intent = intent,
            dither = ImageConvert.RoundNearest
          } subImg))
          handle Icc.IccError _ => directCopy ()
        end
      else
        directCopy ()
    end

  fun toRgba16Bytes (subImg : Image.t, canvasCs : Image.color_space) : Word8Vector.vector =
    let
      val srcCs = Image.colorSpace subImg
      val lay = Image.layout subImg
      val direct =
        Image.isCompatibleColorSpace (Image.Rgba16, srcCs)
        orelse isDirectGrayToRgbSpace srcCs
      fun directCopy () =
        case lay of
          Image.Rgba16 => Image.toCompactBytes subImg
        | Image.Rgb16 =>
            let
              val w = Image.width subImg
              val h = Image.height subImg
              val {bytes = src, offset = off, pitch = p} = Image.rawBytes subImg
              val out = Word8Array.array (w * h * 8, 0w255)
              fun yLoop y =
                if y >= h then ()
                else
                  let
                    val rb = off + y * p
                    fun xLoop x =
                      if x >= w then ()
                      else
                        let
                          val s = rb + x * 6
                          val d = (y * w + x) * 8
                        in
                          Word8Array.update (out, d, Word8Vector.sub (src, s));
                          Word8Array.update (out, d + 1, Word8Vector.sub (src, s + 1));
                          Word8Array.update (out, d + 2, Word8Vector.sub (src, s + 2));
                          Word8Array.update (out, d + 3, Word8Vector.sub (src, s + 3));
                          Word8Array.update (out, d + 4, Word8Vector.sub (src, s + 4));
                          Word8Array.update (out, d + 5, Word8Vector.sub (src, s + 5));
                          Word8Array.update (out, d + 6, 0w255);
                          Word8Array.update (out, d + 7, 0w255);
                          xLoop (x + 1)
                        end
                  in
                    xLoop 0;
                    yLoop (y + 1)
                  end
              val () = yLoop 0
            in
              Word8Array.vector out
            end
        | Image.Gray16 =>
            let
              val w = Image.width subImg
              val h = Image.height subImg
              val {bytes = src, offset = off, pitch = p} = Image.rawBytes subImg
              val out = Word8Array.array (w * h * 8, 0w255)
              fun yLoop y =
                if y >= h then ()
                else
                  let
                    val rb = off + y * p
                    fun xLoop x =
                      if x >= w then ()
                      else
                        let
                          val s = rb + x * 2
                          val lo = Word8Vector.sub (src, s)
                          val hi = Word8Vector.sub (src, s + 1)
                          val d = (y * w + x) * 8
                        in
                          Word8Array.update (out, d, lo);
                          Word8Array.update (out, d + 1, hi);
                          Word8Array.update (out, d + 2, lo);
                          Word8Array.update (out, d + 3, hi);
                          Word8Array.update (out, d + 4, lo);
                          Word8Array.update (out, d + 5, hi);
                          Word8Array.update (out, d + 6, 0w255);
                          Word8Array.update (out, d + 7, 0w255);
                          xLoop (x + 1)
                        end
                  in
                    xLoop 0;
                    yLoop (y + 1)
                  end
              val () = yLoop 0
            in
              Word8Array.vector out
            end
        | Image.GrayAlpha16 =>
            let
              val w = Image.width subImg
              val h = Image.height subImg
              val {bytes = src, offset = off, pitch = p} = Image.rawBytes subImg
              val out = Word8Array.array (w * h * 8, 0w0)
              fun yLoop y =
                if y >= h then ()
                else
                  let
                    val rb = off + y * p
                    fun xLoop x =
                      if x >= w then ()
                      else
                        let
                          val s = rb + x * 4
                          val gLo = Word8Vector.sub (src, s)
                          val gHi = Word8Vector.sub (src, s + 1)
                          val aLo = Word8Vector.sub (src, s + 2)
                          val aHi = Word8Vector.sub (src, s + 3)
                          val d = (y * w + x) * 8
                        in
                          Word8Array.update (out, d, gLo);
                          Word8Array.update (out, d + 1, gHi);
                          Word8Array.update (out, d + 2, gLo);
                          Word8Array.update (out, d + 3, gHi);
                          Word8Array.update (out, d + 4, gLo);
                          Word8Array.update (out, d + 5, gHi);
                          Word8Array.update (out, d + 6, aLo);
                          Word8Array.update (out, d + 7, aHi);
                          xLoop (x + 1)
                        end
                  in
                    xLoop 0;
                    yLoop (y + 1)
                  end
              val () = yLoop 0
            in
              Word8Array.vector out
            end
        | _ =>
            let
              val conv = ImageConvert.convertWith {
                layout = Image.Rgba16,
                colorSpace = canvasCs,
                alpha = Image.Unassociated,
                intent = Icc.RelativeColorimetric,
                dither = ImageConvert.RoundNearest
              } subImg
            in
              Image.toCompactBytes conv
            end
    in
      if not direct then
        let
          val intent =
            case srcCs of
              Image.IccProfile {intent, ...} => intent
            | _ => Icc.RelativeColorimetric
        in
          (Image.toCompactBytes (ImageConvert.convertWith {
            layout = Image.Rgba16,
            colorSpace = canvasCs,
            alpha = Image.Unassociated,
            intent = intent,
            dither = ImageConvert.RoundNearest
          } subImg))
          handle Icc.IccError _ => directCopy ()
        end
      else
        directCopy ()
    end

  fun saveRect (canvas : Word8Array.array, cw : int, pixBytes : int,
                xOff : int, yOff : int, fw : int, fh : int) : Word8Array.array =
    let
      val rowBytes = fw * pixBytes
      val saved = Word8Array.array (fh * rowBytes, 0w0)
      val cStride = cw * pixBytes
      fun loop y =
        if y >= fh then saved
        else
          (Word8ArraySlice.copy {
             src = Word8ArraySlice.slice (canvas, (yOff + y) * cStride + xOff * pixBytes, SOME rowBytes),
             dst = saved,
             di = y * rowBytes
           };
           loop (y + 1))
    in
      loop 0
    end

  fun restoreRect (canvas : Word8Array.array, cw : int, pixBytes : int,
                   xOff : int, yOff : int, fw : int, fh : int,
                   saved : Word8Array.array) : unit =
    let
      val rowBytes = fw * pixBytes
      val cStride = cw * pixBytes
      fun loop y =
        if y >= fh then ()
        else
          (Word8ArraySlice.copy {
             src = Word8ArraySlice.slice (saved, y * rowBytes, SOME rowBytes),
             dst = canvas,
             di = (yOff + y) * cStride + xOff * pixBytes
           };
           loop (y + 1))
    in
      loop 0
    end

  fun clearRect (canvas : Word8Array.array, cw : int, pixBytes : int,
                 xOff : int, yOff : int, fw : int, fh : int) : unit =
    let
      val rowBytes = fw * pixBytes
      val cStride = cw * pixBytes
      fun yLoop y =
        if y >= fh then ()
        else
          let
            val base = (yOff + y) * cStride + xOff * pixBytes
            fun bLoop i =
              if i >= rowBytes then ()
              else (Word8Array.update (canvas, base + i, 0w0); bLoop (i + 1))
          in
            bLoop 0;
            yLoop (y + 1)
          end
    in
      yLoop 0
    end

  fun blendRect8 (canvas : Word8Array.array, cw : int,
                  src : Word8Vector.vector,
                  xOff : int, yOff : int, fw : int, fh : int,
                  blend : PngChunks.blend_op) : unit =
    case blend of
      PngChunks.BlendSource =>
        let
          val rowBytes = fw * 4
          val cStride = cw * 4
          fun yLoop y =
            if y >= fh then ()
            else
              (Word8ArraySlice.copyVec {
                 src = Word8VectorSlice.slice (src, y * rowBytes, SOME rowBytes),
                 dst = canvas,
                 di = (yOff + y) * cStride + xOff * 4
               };
               yLoop (y + 1))
        in
          yLoop 0
        end
    | PngChunks.BlendOver =>
        let
          val cStride = cw * 4
          fun yLoop y =
            if y >= fh then ()
            else
              let
                val sRow = y * fw * 4
                val dRow = (yOff + y) * cStride + xOff * 4
                fun xLoop x =
                  if x >= fw then ()
                  else
                    let
                      val s = sRow + x * 4
                      val d = dRow + x * 4
                      val sa = Word8.toInt (Word8Vector.sub (src, s + 3))
                    in
                      if sa = 0 then ()
                      else
                        let
                          val sr = Word8Vector.sub (src, s)
                          val sg = Word8Vector.sub (src, s + 1)
                          val sb = Word8Vector.sub (src, s + 2)
                          val da = Word8.toInt (Word8Array.sub (canvas, d + 3))
                        in
                          if sa = 255 orelse da = 0 then
                            (Word8Array.update (canvas, d, sr);
                             Word8Array.update (canvas, d + 1, sg);
                             Word8Array.update (canvas, d + 2, sb);
                             Word8Array.update (canvas, d + 3, Word8.fromInt sa))
                          else
                            let
                              val dr = Word8.toInt (Word8Array.sub (canvas, d))
                              val dg = Word8.toInt (Word8Array.sub (canvas, d + 1))
                              val db = Word8.toInt (Word8Array.sub (canvas, d + 2))
                              val asR = Real.fromInt sa / 255.0
                              val adR = Real.fromInt da / 255.0
                              val wDst = adR * (1.0 - asR)
                              val ao = asR + wDst
                              fun mix (scW, dc) =
                                let
                                  val v = (Real.fromInt (Word8.toInt scW) * asR + Real.fromInt dc * wDst) / ao
                                in
                                  Word8.fromInt (clampInt (0, 255, Real.floor (v + 0.5)))
                                end
                              val oa = Word8.fromInt (clampInt (0, 255, Real.floor (ao * 255.0 + 0.5)))
                            in
                              Word8Array.update (canvas, d, mix (sr, dr));
                              Word8Array.update (canvas, d + 1, mix (sg, dg));
                              Word8Array.update (canvas, d + 2, mix (sb, db));
                              Word8Array.update (canvas, d + 3, oa)
                            end
                        end;
                      xLoop (x + 1)
                    end
              in
                xLoop 0;
                yLoop (y + 1)
              end
        in
          yLoop 0
        end

  fun u16leVec (v : Word8Vector.vector, off : int) : int =
    Binary.getU16LE (v, off)

  fun u16leArr (a : Word8Array.array, off : int) : int =
    Word8.toInt (Word8Array.sub (a, off)) + Word8.toInt (Word8Array.sub (a, off + 1)) * 256

  fun setU16leArr (a : Word8Array.array, off : int, n : int) : unit =
    Binary.setU16LE (a, off, n)

  fun blendRect16 (canvas : Word8Array.array, cw : int,
                   src : Word8Vector.vector,
                   xOff : int, yOff : int, fw : int, fh : int,
                   blend : PngChunks.blend_op) : unit =
    case blend of
      PngChunks.BlendSource =>
        let
          val rowBytes = fw * 8
          val cStride = cw * 8
          fun yLoop y =
            if y >= fh then ()
            else
              (Word8ArraySlice.copyVec {
                 src = Word8VectorSlice.slice (src, y * rowBytes, SOME rowBytes),
                 dst = canvas,
                 di = (yOff + y) * cStride + xOff * 8
               };
               yLoop (y + 1))
        in
          yLoop 0
        end
    | PngChunks.BlendOver =>
        let
          val cStride = cw * 8
          fun yLoop y =
            if y >= fh then ()
            else
              let
                val sRow = y * fw * 8
                val dRow = (yOff + y) * cStride + xOff * 8
                fun xLoop x =
                  if x >= fw then ()
                  else
                    let
                      val s = sRow + x * 8
                      val d = dRow + x * 8
                      val sa = u16leVec (src, s + 6)
                    in
                      if sa = 0 then ()
                      else
                        let
                          val sr = u16leVec (src, s)
                          val sg = u16leVec (src, s + 2)
                          val sb = u16leVec (src, s + 4)
                          val da = u16leArr (canvas, d + 6)
                        in
                          if sa = 65535 orelse da = 0 then
                            (setU16leArr (canvas, d, sr);
                             setU16leArr (canvas, d + 2, sg);
                             setU16leArr (canvas, d + 4, sb);
                             setU16leArr (canvas, d + 6, sa))
                          else
                            let
                              val dr = u16leArr (canvas, d)
                              val dg = u16leArr (canvas, d + 2)
                              val db = u16leArr (canvas, d + 4)
                              val asR = Real.fromInt sa / 65535.0
                              val adR = Real.fromInt da / 65535.0
                              val wDst = adR * (1.0 - asR)
                              val ao = asR + wDst
                              fun mix (sc, dc) =
                                let
                                  val v = (Real.fromInt sc * asR + Real.fromInt dc * wDst) / ao
                                in
                                  clampInt (0, 65535, Real.floor (v + 0.5))
                                end
                              val oa = clampInt (0, 65535, Real.floor (ao * 65535.0 + 0.5))
                            in
                              setU16leArr (canvas, d, mix (sr, dr));
                              setU16leArr (canvas, d + 2, mix (sg, dg));
                              setU16leArr (canvas, d + 4, mix (sb, db));
                              setU16leArr (canvas, d + 6, oa)
                            end
                        end;
                      xLoop (x + 1)
                    end
              in
                xLoop 0;
                yLoop (y + 1)
              end
        in
          yLoop 0
        end

  fun coalesceAnimation (doc : document) : {delayMs : real, image : Image.t} vector =
    case #animation doc of
      NONE =>
        Vector.fromList [{delayMs = 0.0, image = #image doc}]
    | SOME anim =>
        let
          val cw = #width (#header doc)
          val ch = #height (#header doc)
          val is16 = (#bitDepth (#header doc) = 16)
          val canvasLayout = if is16 then Image.Rgba16 else Image.Rgba8
          val pixBytes = if is16 then 8 else 4
          val canvasCs = canvasColorSpace (canvasLayout, Image.colorSpace (#image doc))
          val canvasRow = PngAdam7.safeMulAdd (0, cw, pixBytes)
          val canvasBytes = PngAdam7.safeMulAdd (0, ch, canvasRow)
          val () =
            if canvasBytes > Word8Array.maxLen then
              PngChunks.fail (PngChunks.LimitExceeded, NONE, "APNG canvas exceeds maximum buffer size")
            else ()
          val canvas = Word8Array.array (canvasBytes, 0w0)
          val frames = #frames anim
          val n = Vector.length frames

          fun step (i : int) : {delayMs : real, image : Image.t} =
            let
              val {control = fc, subImage} = Vector.sub (frames, i)
              val xOff = #xOffset fc
              val yOff = #yOffset fc
              val fw = #width fc
              val fh = #height fc
              val effDispose =
                if i = 0 andalso #dispose fc = PngChunks.DisposePrevious then
                  PngChunks.DisposeBackground
                else #dispose fc
              val savedOpt =
                case effDispose of
                  PngChunks.DisposePrevious =>
                    SOME (saveRect (canvas, cw, pixBytes, xOff, yOff, fw, fh))
                | _ => NONE
              val () =
                if is16 then
                  blendRect16 (canvas, cw, toRgba16Bytes (subImage, canvasCs),
                               xOff, yOff, fw, fh, #blend fc)
                else
                  blendRect8 (canvas, cw, toRgba8Bytes (subImage, canvasCs),
                              xOff, yOff, fw, fh, #blend fc)
              val snap = Image.fromBytes {
                width = cw,
                height = ch,
                layout = canvasLayout,
                colorSpace = canvasCs,
                alpha = Image.Unassociated,
                bytes = Word8Array.vector canvas
              }
              val () =
                case effDispose of
                  PngChunks.DisposeNone => ()
                | PngChunks.DisposeBackground =>
                    clearRect (canvas, cw, pixBytes, xOff, yOff, fw, fh)
                | PngChunks.DisposePrevious =>
                    (case savedOpt of
                       SOME s => restoreRect (canvas, cw, pixBytes, xOff, yOff, fw, fh, s)
                     | NONE => ())
              val den = if #delayDen fc = 0 then 100 else #delayDen fc
              val delayMs = 1000.0 * Real.fromInt (#delayNum fc) / Real.fromInt den
            in
              {delayMs = delayMs, image = snap}
            end
        in
          Vector.tabulate (n, step)
        end

  (* ---- Dirty sub-rectangle finder for trimSubRects ---- *)

  fun findDirtyRect (prevImg : Image.t, curImg : Image.t) : Image.rect =
    let
      val w = Image.width curImg
      val h = Image.height curImg
      val bpp = Image.bytesPerPixel (Image.layout curImg)
      val {bytes = bPrev, offset = oPrev, pitch = pPrev} = Image.rawBytes prevImg
      val {bytes = bCur, offset = oCur, pitch = pCur} = Image.rawBytes curImg

      fun pixelDiffers (iPrev : int, iCur : int) : bool =
        let
          fun loop k =
            if k >= bpp then false
            else if Word8Vector.sub (bPrev, iPrev + k) <> Word8Vector.sub (bCur, iCur + k) then true
            else loop (k + 1)
        in
          loop 0
        end

      val minX = ref w
      val minY = ref h
      val maxX = ref ~1
      val maxY = ref ~1

      fun yLoop y =
        if y >= h then ()
        else
          let
            val rPrev = oPrev + y * pPrev
            val rCur = oCur + y * pCur
            fun xLoop x =
              if x >= w then ()
              else
                (if pixelDiffers (rPrev + x * bpp, rCur + x * bpp) then
                   (if x < !minX then minX := x else ();
                    if x > !maxX then maxX := x else ();
                    if y < !minY then minY := y else ();
                    if y > !maxY then maxY := y else ())
                 else ();
                 xLoop (x + 1))
          in
            xLoop 0;
            yLoop (y + 1)
          end
      val () = yLoop 0
    in
      if !maxX < !minX then
        {x = 0, y = 0, width = 1, height = 1}
      else
        {
          x = !minX,
          y = !minY,
          width = !maxX - !minX + 1,
          height = !maxY - !minY + 1
        }
    end
end
