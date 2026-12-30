(* Chroma upsampling (separable [3/4, 1/4] FancyTriangle and BoxNearest),
   box-average downsampling with edge-pixel replication, and JFIF BT.601 /
   Adobe RGB / inverted CMYK / inverted YCCK color-space transforms. *)
structure JpegSample =
struct
  datatype color_mode =
      ColorGray
    | ColorYCbCr
    | ColorRgb
    | ColorAdobeYcck
    | ColorAdobeCmyk
    | ColorDirectCmyk

  (* Resolve color interpretation following libjpeg-turbo marker precedence. *)
  fun resolveDecodeColor (nComp : int, compIds : int list,
                          hasJfif : bool, adobeTransform : int option) : color_mode =
    case nComp of
      1 => ColorGray
    | 3 =>
        if hasJfif then ColorYCbCr
        else
          (case adobeTransform of
             SOME 0 => ColorRgb
           | SOME _ => ColorYCbCr
           | NONE =>
               if compIds = [82, 71, 66] then ColorRgb
               else ColorYCbCr)
    | 4 =>
        (case adobeTransform of
           SOME 2 => ColorAdobeYcck
         | SOME 0 => ColorAdobeCmyk
         | _ => ColorDirectCmyk)
    | _ =>
        JpegBits.fail (JpegBits.EUnsupportedImageLayout, NONE,
                       "unsupported JPEG component count: " ^ Int.toString nComp)

  fun safeMulChecked (a : int, b : int, cap : int, msg : string) : int =
    if a < 0 orelse b < 0 then
      JpegBits.fail (JpegBits.ELimitExceeded, NONE, msg)
    else if a > 0 andalso b > cap div a then
      JpegBits.fail (JpegBits.ELimitExceeded, NONE, msg)
    else a * b

  (* Upsample a decoded component plane to full width x height. *)
  fun upsamplePlane (plane : int array, planeStride : int,
                     compW : int, compH : int,
                     hi : int, vi : int, maxH : int, maxV : int,
                     width : int, height : int,
                     fancy : bool) : int array =
    let
      val nPix = safeMulChecked (width, height, Array.maxLen, "upsampled JPEG plane exceeds maximum array length")
      val out = Array.array (nPix, 0)
    in
      if hi = maxH andalso vi = maxV then
        let
          fun row y =
            if y >= height then ()
            else
              let
                val sBase = y * planeStride
                val dBase = y * width
                fun col x =
                  if x >= width then ()
                  else (
                    Array.update (out, dBase + x, Array.sub (plane, sBase + x));
                    col (x + 1)
                  )
              in
                col 0;
                row (y + 1)
              end
        in
          row 0;
          out
        end
      else if fancy andalso 2 * hi = maxH andalso vi = maxV then
        (* 2:1 horizontal fancy [3/4, 1/4] triangle upsampling (4:2:2) *)
        let
          val maxCx = compW - 1
          fun row y =
            if y >= height then ()
            else
              let
                val sBase = y * planeStride
                val dBase = y * width
                fun col x =
                  if x >= width then ()
                  else
                    let
                      val cx = x div 2
                      val cxC = if cx > maxCx then maxCx else cx
                      val near = Array.sub (plane, sBase + cxC)
                      val v =
                        if x mod 2 = 0 then
                          let
                            val farCx = if cxC > 0 then cxC - 1 else 0
                            val far = Array.sub (plane, sBase + farCx)
                          in
                            (3 * near + far + 1) div 4
                          end
                        else
                          let
                            val farCx = if cxC < maxCx then cxC + 1 else maxCx
                            val far = Array.sub (plane, sBase + farCx)
                          in
                            (3 * near + far + 2) div 4
                          end
                    in
                      Array.update (out, dBase + x, v);
                      col (x + 1)
                    end
              in
                col 0;
                row (y + 1)
              end
        in
          row 0;
          out
        end
      else if fancy andalso hi = maxH andalso 2 * vi = maxV then
        (* 2:1 vertical fancy [3/4, 1/4] triangle upsampling (4:4:0) *)
        let
          val maxCy = compH - 1
          fun row y =
            if y >= height then ()
            else
              let
                val cy = y div 2
                val cyC = if cy > maxCy then maxCy else cy
                val isEven = (y mod 2 = 0)
                val farCy =
                  if isEven then (if cyC > 0 then cyC - 1 else 0)
                  else (if cyC < maxCy then cyC + 1 else maxCy)
                val bias = if isEven then 1 else 2
                val sNear = cyC * planeStride
                val sFar = farCy * planeStride
                val dBase = y * width
                fun col x =
                  if x >= width then ()
                  else
                    let
                      val near = Array.sub (plane, sNear + x)
                      val far = Array.sub (plane, sFar + x)
                    in
                      Array.update (out, dBase + x, (3 * near + far + bias) div 4);
                      col (x + 1)
                    end
              in
                col 0;
                row (y + 1)
              end
        in
          row 0;
          out
        end
      else if fancy andalso 2 * hi = maxH andalso 2 * vi = maxV then
        (* 2:1 horizontal and vertical separable [3/4, 1/4] fancy upsampling (4:2:0) *)
        let
          val maxCx = compW - 1
          val maxCy = compH - 1
          val vBuf = Array.array (compW, 0)
          fun row y =
            if y >= height then ()
            else
              let
                val cy = y div 2
                val cyC = if cy > maxCy then maxCy else cy
                val farCy =
                  if y mod 2 = 0 then (if cyC > 0 then cyC - 1 else 0)
                  else (if cyC < maxCy then cyC + 1 else maxCy)
                val sNear = cyC * planeStride
                val sFar = farCy * planeStride
                fun fillV cx =
                  if cx >= compW then ()
                  else (
                    Array.update (vBuf, cx,
                      3 * Array.sub (plane, sNear + cx) + Array.sub (plane, sFar + cx));
                    fillV (cx + 1)
                  )
                val () = fillV 0
                val dBase = y * width
                fun col x =
                  if x >= width then ()
                  else
                    let
                      val cx = x div 2
                      val cxC = if cx > maxCx then maxCx else cx
                      val vNear = Array.sub (vBuf, cxC)
                      val v =
                        if x mod 2 = 0 then
                          let val farCx = if cxC > 0 then cxC - 1 else 0
                          in (3 * vNear + Array.sub (vBuf, farCx) + 8) div 16 end
                        else
                          let val farCx = if cxC < maxCx then cxC + 1 else maxCx
                          in (3 * vNear + Array.sub (vBuf, farCx) + 7) div 16 end
                    in
                      Array.update (out, dBase + x, v);
                      col (x + 1)
                    end
              in
                col 0;
                row (y + 1)
              end
        in
          row 0;
          out
        end
      else
        (* BoxNearest or general arbitrary Hi x Vi sampling *)
        let
          val maxCx = compW - 1
          val maxCy = compH - 1
          fun row y =
            if y >= height then ()
            else
              let
                val cy = Int.min (maxCy, (y * vi) div maxV)
                val sBase = cy * planeStride
                val dBase = y * width
                fun col x =
                  if x >= width then ()
                  else
                    let val cx = Int.min (maxCx, (x * hi) div maxH)
                    in
                      Array.update (out, dBase + x, Array.sub (plane, sBase + cx));
                      col (x + 1)
                    end
              in
                col 0;
                row (y + 1)
              end
        in
          row 0;
          out
        end
    end

  (* ---- JFIF BT.601 YCbCr <-> RGB fixed-point transforms (exact IJG constants) ---- *)

  fun ycbcrToRgb (y : int, cb : int, cr : int, center : int, maxVal : int) : int * int * int =
    let
      val cbd = cb - center
      val crd = cr - center
      val r = JpegBits.clampInt (0, maxVal, y + ((91881 * crd + 32768) div 65536))
      val g = JpegBits.clampInt (0, maxVal, y + ((~22554 * cbd + ~46802 * crd + 32768) div 65536))
      val b = JpegBits.clampInt (0, maxVal, y + ((116130 * cbd + 32768) div 65536))
    in
      (r, g, b)
    end

  fun rgbToYcbcr8 (r : int, g : int, b : int) : int * int * int =
    let
      val y = JpegBits.clampInt (0, 255, (19595 * r + 38470 * g + 7471 * b + 32768) div 65536)
      val cb = JpegBits.clampInt (0, 255, ((~11058 * r + ~21710 * g + 32768 * b + 32768) div 65536) + 128)
      val cr = JpegBits.clampInt (0, 255, ((32768 * r + ~27439 * g + ~5329 * b + 32768) div 65536) + 128)
    in
      (y, cb, cr)
    end

  (* Scale sample from precision P (2..16) to 8-bit (P <= 8) or 16-bit (P > 8). *)
  fun scaleTo8 (precision : int, v : int) : int =
    if precision = 8 then JpegBits.clampInt (0, 255, v)
    else
      let
        val maxIn = JpegBits.pow2 precision - 1
        val vc = JpegBits.clampInt (0, maxIn, v)
      in
        (vc * 255 + (maxIn div 2)) div maxIn
      end

  fun scaleTo16 (precision : int, v : int) : int =
    if precision = 16 then JpegBits.clampInt (0, 65535, v)
    else if precision = 12 then
      let val vc = JpegBits.clampInt (0, 4095, v)
      in vc * 16 + (vc div 256) end
    else
      let
        val maxIn = JpegBits.pow2 precision - 1
        val vc = JpegBits.clampInt (0, maxIn, v)
      in
        (vc * 65535 + (maxIn div 2)) div maxIn
      end

  fun putU16LE (arr : Word8Array.array, off : int, v : int) : unit =
    Binary.setU16LE (arr, off, v)

  (* Assemble full-resolution planes into a validated Image.t. *)
  fun assembleImage (width : int, height : int, precision : int,
                     mode : color_mode, planes : int array vector,
                     iccOpt : Icc.profile option) : Image.t =
    let
      val is16 = precision > 8
      val maxVal = JpegBits.pow2 precision - 1
      val center = JpegBits.pow2 (precision - 1)
      val nPix = safeMulChecked (width, height, Array.maxLen, "JPEG pixel count exceeds maximum array length")
      fun allocBytes (bpp : int) : Word8Array.array =
        let val sz = safeMulChecked (nPix, bpp, Word8Array.maxLen, "decoded JPEG image exceeds maximum byte buffer size")
        in Word8Array.array (sz, 0w0) end

      fun chooseCs (wantSpace : Icc.color_space, fallback : Image.color_space) : Image.color_space =
        case iccOpt of
          SOME p =>
            if Icc.dataSpace p = wantSpace then
              Image.IccProfile {profile = p, intent = Icc.renderingIntent p}
            else fallback
        | NONE => fallback
    in
      case mode of
        ColorGray =>
          let
            val p0 = Vector.sub (planes, 0)
            val cs = chooseCs (Icc.Gray, Image.SGray)
          in
            if is16 then
              let
                val out = allocBytes 2
                fun loop i =
                  if i >= nPix then ()
                  else (
                    putU16LE (out, i * 2, scaleTo16 (precision, Array.sub (p0, i)));
                    loop (i + 1)
                  )
              in
                loop 0;
                Image.fromBytes {
                  width = width, height = height, layout = Image.Gray16,
                  colorSpace = cs, alpha = Image.Opaque,
                  bytes = Word8Array.vector out
                }
              end
            else
              let
                val out = allocBytes 1
                fun loop i =
                  if i >= nPix then ()
                  else (
                    Word8Array.update (out, i, Word8.fromInt (scaleTo8 (precision, Array.sub (p0, i))));
                    loop (i + 1)
                  )
              in
                loop 0;
                Image.fromBytes {
                  width = width, height = height, layout = Image.Gray8,
                  colorSpace = cs, alpha = Image.Opaque,
                  bytes = Word8Array.vector out
                }
              end
          end
      | ColorYCbCr =>
          let
            val p0 = Vector.sub (planes, 0)
            val p1 = Vector.sub (planes, 1)
            val p2 = Vector.sub (planes, 2)
            val cs = chooseCs (Icc.Rgb, Image.SRgb)
          in
            if is16 then
              let
                val out = allocBytes 6
                fun loop i =
                  if i >= nPix then ()
                  else
                    let
                      val (r, g, b) = ycbcrToRgb (Array.sub (p0, i), Array.sub (p1, i),
                                                  Array.sub (p2, i), center, maxVal)
                      val o6 = i * 6
                    in
                      putU16LE (out, o6, scaleTo16 (precision, r));
                      putU16LE (out, o6 + 2, scaleTo16 (precision, g));
                      putU16LE (out, o6 + 4, scaleTo16 (precision, b));
                      loop (i + 1)
                    end
              in
                loop 0;
                Image.fromBytes {
                  width = width, height = height, layout = Image.Rgb16,
                  colorSpace = cs, alpha = Image.Opaque,
                  bytes = Word8Array.vector out
                }
              end
            else
              let
                val out = allocBytes 3
                fun loop i =
                  if i >= nPix then ()
                  else
                    let
                      val (r, g, b) = ycbcrToRgb (Array.sub (p0, i), Array.sub (p1, i),
                                                  Array.sub (p2, i), center, maxVal)
                      val o3 = i * 3
                    in
                      Word8Array.update (out, o3, Word8.fromInt (scaleTo8 (precision, r)));
                      Word8Array.update (out, o3 + 1, Word8.fromInt (scaleTo8 (precision, g)));
                      Word8Array.update (out, o3 + 2, Word8.fromInt (scaleTo8 (precision, b)));
                      loop (i + 1)
                    end
              in
                loop 0;
                Image.fromBytes {
                  width = width, height = height, layout = Image.Rgb8,
                  colorSpace = cs, alpha = Image.Opaque,
                  bytes = Word8Array.vector out
                }
              end
          end
      | ColorRgb =>
          let
            val p0 = Vector.sub (planes, 0)
            val p1 = Vector.sub (planes, 1)
            val p2 = Vector.sub (planes, 2)
            val cs = chooseCs (Icc.Rgb, Image.SRgb)
          in
            if is16 then
              let
                val out = allocBytes 6
                fun loop i =
                  if i >= nPix then ()
                  else
                    let val o6 = i * 6
                    in
                      putU16LE (out, o6, scaleTo16 (precision, Array.sub (p0, i)));
                      putU16LE (out, o6 + 2, scaleTo16 (precision, Array.sub (p1, i)));
                      putU16LE (out, o6 + 4, scaleTo16 (precision, Array.sub (p2, i)));
                      loop (i + 1)
                    end
              in
                loop 0;
                Image.fromBytes {
                  width = width, height = height, layout = Image.Rgb16,
                  colorSpace = cs, alpha = Image.Opaque,
                  bytes = Word8Array.vector out
                }
              end
            else
              let
                val out = allocBytes 3
                fun loop i =
                  if i >= nPix then ()
                  else
                    let val o3 = i * 3
                    in
                      Word8Array.update (out, o3, Word8.fromInt (scaleTo8 (precision, Array.sub (p0, i))));
                      Word8Array.update (out, o3 + 1, Word8.fromInt (scaleTo8 (precision, Array.sub (p1, i))));
                      Word8Array.update (out, o3 + 2, Word8.fromInt (scaleTo8 (precision, Array.sub (p2, i))));
                      loop (i + 1)
                    end
              in
                loop 0;
                Image.fromBytes {
                  width = width, height = height, layout = Image.Rgb8,
                  colorSpace = cs, alpha = Image.Opaque,
                  bytes = Word8Array.vector out
                }
              end
          end
      | ColorAdobeYcck =>
          (* Adobe APP14 transform = 2 (YCCK, Adobe Tech Note #5116 / libjpeg-turbo):
             YCbCr encodes direct ink (C, M, Y) because libjpeg's cmyk_ycck_convert
             cancels Adobe's CMY inversion, while the 4th channel K is stored inverted. *)
          let
            val p0 = Vector.sub (planes, 0)
            val p1 = Vector.sub (planes, 1)
            val p2 = Vector.sub (planes, 2)
            val p3 = Vector.sub (planes, 3)
            val cs = chooseCs (Icc.Cmyk, Image.DeviceCmyk)
          in
            if is16 then
              let
                val out = allocBytes 8
                fun loop i =
                  if i >= nPix then ()
                  else
                    let
                      val (c, m, yv) = ycbcrToRgb (Array.sub (p0, i), Array.sub (p1, i),
                                                   Array.sub (p2, i), center, maxVal)
                      val k = maxVal - JpegBits.clampInt (0, maxVal, Array.sub (p3, i))
                      val o8 = i * 8
                    in
                      putU16LE (out, o8, scaleTo16 (precision, c));
                      putU16LE (out, o8 + 2, scaleTo16 (precision, m));
                      putU16LE (out, o8 + 4, scaleTo16 (precision, yv));
                      putU16LE (out, o8 + 6, scaleTo16 (precision, k));
                      loop (i + 1)
                    end
              in
                loop 0;
                Image.fromBytes {
                  width = width, height = height, layout = Image.Cmyk16,
                  colorSpace = cs, alpha = Image.Opaque,
                  bytes = Word8Array.vector out
                }
              end
            else
              let
                val out = allocBytes 4
                fun loop i =
                  if i >= nPix then ()
                  else
                    let
                      val (c, m, yv) = ycbcrToRgb (Array.sub (p0, i), Array.sub (p1, i),
                                                   Array.sub (p2, i), center, maxVal)
                      val k = maxVal - JpegBits.clampInt (0, maxVal, Array.sub (p3, i))
                      val o4 = i * 4
                    in
                      Word8Array.update (out, o4, Word8.fromInt (scaleTo8 (precision, c)));
                      Word8Array.update (out, o4 + 1, Word8.fromInt (scaleTo8 (precision, m)));
                      Word8Array.update (out, o4 + 2, Word8.fromInt (scaleTo8 (precision, yv)));
                      Word8Array.update (out, o4 + 3, Word8.fromInt (scaleTo8 (precision, k)));
                      loop (i + 1)
                    end
              in
                loop 0;
                Image.fromBytes {
                  width = width, height = height, layout = Image.Cmyk8,
                  colorSpace = cs, alpha = Image.Opaque,
                  bytes = Word8Array.vector out
                }
              end
          end
      | ColorAdobeCmyk =>
          let
            val p0 = Vector.sub (planes, 0)
            val p1 = Vector.sub (planes, 1)
            val p2 = Vector.sub (planes, 2)
            val p3 = Vector.sub (planes, 3)
            val cs = chooseCs (Icc.Cmyk, Image.DeviceCmyk)
          in
            if is16 then
              let
                val out = allocBytes 8
                fun loop i =
                  if i >= nPix then ()
                  else
                    let val o8 = i * 8
                    in
                      putU16LE (out, o8, scaleTo16 (precision, maxVal - JpegBits.clampInt (0, maxVal, Array.sub (p0, i))));
                      putU16LE (out, o8 + 2, scaleTo16 (precision, maxVal - JpegBits.clampInt (0, maxVal, Array.sub (p1, i))));
                      putU16LE (out, o8 + 4, scaleTo16 (precision, maxVal - JpegBits.clampInt (0, maxVal, Array.sub (p2, i))));
                      putU16LE (out, o8 + 6, scaleTo16 (precision, maxVal - JpegBits.clampInt (0, maxVal, Array.sub (p3, i))));
                      loop (i + 1)
                    end
              in
                loop 0;
                Image.fromBytes {
                  width = width, height = height, layout = Image.Cmyk16,
                  colorSpace = cs, alpha = Image.Opaque,
                  bytes = Word8Array.vector out
                }
              end
            else
              let
                val out = allocBytes 4
                fun loop i =
                  if i >= nPix then ()
                  else
                    let val o4 = i * 4
                    in
                      Word8Array.update (out, o4, Word8.fromInt (scaleTo8 (precision, maxVal - JpegBits.clampInt (0, maxVal, Array.sub (p0, i)))));
                      Word8Array.update (out, o4 + 1, Word8.fromInt (scaleTo8 (precision, maxVal - JpegBits.clampInt (0, maxVal, Array.sub (p1, i)))));
                      Word8Array.update (out, o4 + 2, Word8.fromInt (scaleTo8 (precision, maxVal - JpegBits.clampInt (0, maxVal, Array.sub (p2, i)))));
                      Word8Array.update (out, o4 + 3, Word8.fromInt (scaleTo8 (precision, maxVal - JpegBits.clampInt (0, maxVal, Array.sub (p3, i)))));
                      loop (i + 1)
                    end
              in
                loop 0;
                Image.fromBytes {
                  width = width, height = height, layout = Image.Cmyk8,
                  colorSpace = cs, alpha = Image.Opaque,
                  bytes = Word8Array.vector out
                }
              end
          end
      | ColorDirectCmyk =>
          let
            val p0 = Vector.sub (planes, 0)
            val p1 = Vector.sub (planes, 1)
            val p2 = Vector.sub (planes, 2)
            val p3 = Vector.sub (planes, 3)
            val cs = chooseCs (Icc.Cmyk, Image.DeviceCmyk)
          in
            if is16 then
              let
                val out = allocBytes 8
                fun loop i =
                  if i >= nPix then ()
                  else
                    let val o8 = i * 8
                    in
                      putU16LE (out, o8, scaleTo16 (precision, Array.sub (p0, i)));
                      putU16LE (out, o8 + 2, scaleTo16 (precision, Array.sub (p1, i)));
                      putU16LE (out, o8 + 4, scaleTo16 (precision, Array.sub (p2, i)));
                      putU16LE (out, o8 + 6, scaleTo16 (precision, Array.sub (p3, i)));
                      loop (i + 1)
                    end
              in
                loop 0;
                Image.fromBytes {
                  width = width, height = height, layout = Image.Cmyk16,
                  colorSpace = cs, alpha = Image.Opaque,
                  bytes = Word8Array.vector out
                }
              end
            else
              let
                val out = allocBytes 4
                fun loop i =
                  if i >= nPix then ()
                  else
                    let val o4 = i * 4
                    in
                      Word8Array.update (out, o4, Word8.fromInt (scaleTo8 (precision, Array.sub (p0, i))));
                      Word8Array.update (out, o4 + 1, Word8.fromInt (scaleTo8 (precision, Array.sub (p1, i))));
                      Word8Array.update (out, o4 + 2, Word8.fromInt (scaleTo8 (precision, Array.sub (p2, i))));
                      Word8Array.update (out, o4 + 3, Word8.fromInt (scaleTo8 (precision, Array.sub (p3, i))));
                      loop (i + 1)
                    end
              in
                loop 0;
                Image.fromBytes {
                  width = width, height = height, layout = Image.Cmyk8,
                  colorSpace = cs, alpha = Image.Opaque,
                  bytes = Word8Array.vector out
                }
              end
          end
    end

  (* ---- Encoder plane extraction, box-average downsampling, and MCU edge padding ---- *)

  fun downsamplePlane (full : int array, width : int, height : int,
                       hi : int, vi : int, maxH : int, maxV : int,
                       mcuCols : int, mcuRows : int) : int array * int =
    let
      val pw = mcuCols * hi * 8
      val ph = mcuRows * vi * 8
      val dst = Array.array (pw * ph, 128)
      val sx = maxH div hi
      val sy = maxV div vi
      fun at (x, y) =
        let
          val xc = if x >= width then width - 1 else x
          val yc = if y >= height then height - 1 else y
        in
          Array.sub (full, yc * width + xc)
        end
    in
      if sx = 1 andalso sy = 1 then
        let
          fun row cy =
            if cy >= ph then ()
            else
              let
                val dBase = cy * pw
                val yc = if cy >= height then height - 1 else cy
                val sBase = yc * width
                fun col cx =
                  if cx >= pw then ()
                  else
                    let val xc = if cx >= width then width - 1 else cx
                    in
                      Array.update (dst, dBase + cx, Array.sub (full, sBase + xc));
                      col (cx + 1)
                    end
              in
                col 0;
                row (cy + 1)
              end
        in
          row 0;
          (dst, pw)
        end
      else if sx = 2 andalso sy = 1 then
        let
          fun row cy =
            if cy >= ph then ()
            else
              let
                val dBase = cy * pw
                fun col cx =
                  if cx >= pw then ()
                  else
                    let val v = (at (2 * cx, cy) + at (2 * cx + 1, cy) + (cx mod 2)) div 2
                    in
                      Array.update (dst, dBase + cx, v);
                      col (cx + 1)
                    end
              in
                col 0;
                row (cy + 1)
              end
        in
          row 0;
          (dst, pw)
        end
      else if sx = 1 andalso sy = 2 then
        let
          fun row cy =
            if cy >= ph then ()
            else
              let
                val dBase = cy * pw
                val bias = cy mod 2
                fun col cx =
                  if cx >= pw then ()
                  else
                    let val v = (at (cx, 2 * cy) + at (cx, 2 * cy + 1) + bias) div 2
                    in
                      Array.update (dst, dBase + cx, v);
                      col (cx + 1)
                    end
              in
                col 0;
                row (cy + 1)
              end
        in
          row 0;
          (dst, pw)
        end
      else
        (* 2:1 both horizontal and vertical (4:2:0) *)
        let
          fun row cy =
            if cy >= ph then ()
            else
              let
                val dBase = cy * pw
                val y0 = 2 * cy
                val y1 = y0 + 1
                fun col cx =
                  if cx >= pw then ()
                  else
                    let
                      val x0 = 2 * cx
                      val x1 = x0 + 1
                      val sum = at (x0, y0) + at (x1, y0) + at (x0, y1) + at (x1, y1)
                      val v = (sum + 1 + (cx mod 2)) div 4
                    in
                      Array.update (dst, dBase + cx, v);
                      col (cx + 1)
                    end
              in
                col 0;
                row (cy + 1)
              end
        in
          row 0;
          (dst, pw)
        end
    end

  (* Extract full-resolution 8-bit encoder planes from compact Gray8, Rgb8, or Cmyk8 image. *)
  fun extractFullPlanes (img : Image.t, mode : color_mode) : int array vector =
    let
      val w = Image.width img
      val h = Image.height img
      val nPix = w * h
      val {bytes, offset, pitch} = Image.rawBytes img
    in
      case mode of
        ColorGray =>
          let
            val p0 = Array.array (nPix, 0)
            fun row y =
              if y >= h then ()
              else
                let
                  val rBase = offset + y * pitch
                  val dBase = y * w
                  fun col x =
                    if x >= w then ()
                    else (
                      Array.update (p0, dBase + x, JpegBits.u8 (bytes, rBase + x));
                      col (x + 1)
                    )
                in col 0; row (y + 1) end
          in
            row 0;
            Vector.fromList [p0]
          end
      | ColorYCbCr =>
          let
            val py = Array.array (nPix, 0)
            val pcb = Array.array (nPix, 0)
            val pcr = Array.array (nPix, 0)
            fun row y =
              if y >= h then ()
              else
                let
                  val rBase = offset + y * pitch
                  val dBase = y * w
                  fun col x =
                    if x >= w then ()
                    else
                      let
                        val off = rBase + x * 3
                        val r = JpegBits.u8 (bytes, off)
                        val g = JpegBits.u8 (bytes, off + 1)
                        val b = JpegBits.u8 (bytes, off + 2)
                        val (yv, cbv, crv) = rgbToYcbcr8 (r, g, b)
                        val di = dBase + x
                      in
                        Array.update (py, di, yv);
                        Array.update (pcb, di, cbv);
                        Array.update (pcr, di, crv);
                        col (x + 1)
                      end
                in col 0; row (y + 1) end
          in
            row 0;
            Vector.fromList [py, pcb, pcr]
          end
      | ColorAdobeYcck =>
          (* Adobe APP14 transform = 2: YCbCr encodes direct (C, M, Y) and K is inverted (255 - K). *)
          let
            val py = Array.array (nPix, 0)
            val pcb = Array.array (nPix, 0)
            val pcr = Array.array (nPix, 0)
            val pk = Array.array (nPix, 0)
            fun row y =
              if y >= h then ()
              else
                let
                  val rBase = offset + y * pitch
                  val dBase = y * w
                  fun col x =
                    if x >= w then ()
                    else
                      let
                        val off = rBase + x * 4
                        val c = JpegBits.u8 (bytes, off)
                        val m = JpegBits.u8 (bytes, off + 1)
                        val yk = JpegBits.u8 (bytes, off + 2)
                        val k = 255 - JpegBits.u8 (bytes, off + 3)
                        val (yv, cbv, crv) = rgbToYcbcr8 (c, m, yk)
                        val di = dBase + x
                      in
                        Array.update (py, di, yv);
                        Array.update (pcb, di, cbv);
                        Array.update (pcr, di, crv);
                        Array.update (pk, di, k);
                        col (x + 1)
                      end
                in col 0; row (y + 1) end
          in
            row 0;
            Vector.fromList [py, pcb, pcr, pk]
          end
      | ColorAdobeCmyk =>
          let
            val pc = Array.array (nPix, 0)
            val pm = Array.array (nPix, 0)
            val py = Array.array (nPix, 0)
            val pk = Array.array (nPix, 0)
            fun row y =
              if y >= h then ()
              else
                let
                  val rBase = offset + y * pitch
                  val dBase = y * w
                  fun col x =
                    if x >= w then ()
                    else
                      let
                        val off = rBase + x * 4
                        val di = dBase + x
                      in
                        Array.update (pc, di, 255 - JpegBits.u8 (bytes, off));
                        Array.update (pm, di, 255 - JpegBits.u8 (bytes, off + 1));
                        Array.update (py, di, 255 - JpegBits.u8 (bytes, off + 2));
                        Array.update (pk, di, 255 - JpegBits.u8 (bytes, off + 3));
                        col (x + 1)
                      end
                in col 0; row (y + 1) end
          in
            row 0;
            Vector.fromList [pc, pm, py, pk]
          end
      | _ =>
          JpegBits.fail (JpegBits.EUnsupportedImageLayout, NONE,
                         "internal encoder color mode mismatch")
    end
end
