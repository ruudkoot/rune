(* Codec-free O(1) raster header dimension and DPI prober over lib/binary. *)
(* Implements: IMAGE_PROBE *)
structure ImageProbe :> IMAGE_PROBE =
struct
  datatype format = FormatPng | FormatJpeg | FormatTiff

  type info = {
    format : format,
    width : int,
    height : int,
    dpiX : real option,
    dpiY : real option
  }

  (* 31-bit safe conversion of unsigned 32-bit word <= 0x3FFFFFFF *)
  fun u32ToBoundedInt (w : Word32.word) : int option =
    if Word32.> (w, 0wx3FFFFFFF) then NONE
    else SOME (Word32.toInt w)

  (* 31-bit safe conversion of unsigned 32-bit word to real *)
  fun u32ToReal (w : Word32.word) : real =
    let
      val hi = Word32.toInt (Word32.>> (w, 0w16))
      val lo = Word32.toInt (Word32.andb (w, 0wxFFFF))
    in
      Real.fromInt hi * 65536.0 + Real.fromInt lo
    end

  (* ---- PNG (IHDR + optional pHYs before IDAT) ---- *)

  fun isPng (bv : Word8Vector.vector) : bool =
    Word8Vector.length bv >= 33
    andalso Binary.getU8 (bv, 0) = 0x89
    andalso Binary.getU8 (bv, 1) = 0x50
    andalso Binary.getU8 (bv, 2) = 0x4E
    andalso Binary.getU8 (bv, 3) = 0x47
    andalso Binary.getU8 (bv, 4) = 0x0D
    andalso Binary.getU8 (bv, 5) = 0x0A
    andalso Binary.getU8 (bv, 6) = 0x1A
    andalso Binary.getU8 (bv, 7) = 0x0A

  fun chunkTagIs (bv, off, a, b, c, d) : bool =
    Binary.getU8 (bv, off) = a
    andalso Binary.getU8 (bv, off + 1) = b
    andalso Binary.getU8 (bv, off + 2) = c
    andalso Binary.getU8 (bv, off + 3) = d

  fun probePng (bv : Word8Vector.vector) : info option =
    let
      val n = Word8Vector.length bv
    in
      if not (isPng bv) then NONE
      else if not (chunkTagIs (bv, 12, 0x49, 0x48, 0x44, 0x52)) then NONE
      else
        case u32ToBoundedInt (Binary.getU32BE (bv, 8)) of
          NONE => NONE
        | SOME ihdrLen =>
            if ihdrLen < 13 orelse n - 12 < ihdrLen then NONE
            else
              case (u32ToBoundedInt (Binary.getU32BE (bv, 16)),
                    u32ToBoundedInt (Binary.getU32BE (bv, 20))) of
                (SOME w, SOME h) =>
                  if w <= 0 orelse h <= 0 then NONE
                  else
                    let
                      fun scanPhys (chunksLeft, pos) =
                        if chunksLeft <= 0 orelse pos < 0 orelse n - pos < 12 then (NONE, NONE)
                        else
                          case u32ToBoundedInt (Binary.getU32BE (bv, pos)) of
                            NONE => (NONE, NONE)
                          | SOME clen =>
                              if clen < 0 orelse n - pos - 12 < clen then (NONE, NONE)
                              else if chunkTagIs (bv, pos + 4, 0x49, 0x44, 0x41, 0x54)
                                      orelse chunkTagIs (bv, pos + 4, 0x49, 0x45, 0x4E, 0x44) then
                                (NONE, NONE)
                              else if chunkTagIs (bv, pos + 4, 0x70, 0x48, 0x59, 0x73) andalso clen = 9 then
                                let
                                  val unitSpec = Binary.getU8 (bv, pos + 16)
                                in
                                  if unitSpec = 1 then
                                    let
                                      val px = u32ToReal (Binary.getU32BE (bv, pos + 8))
                                      val py = u32ToReal (Binary.getU32BE (bv, pos + 12))
                                      val dx = if px > 0.0 then SOME (px * 0.0254) else NONE
                                      val dy = if py > 0.0 then SOME (py * 0.0254) else NONE
                                    in
                                      (dx, dy)
                                    end
                                  else (NONE, NONE)
                                end
                              else
                                scanPhys (chunksLeft - 1, pos + 12 + clen)
                      val (dx, dy) = scanPhys (256, 8 + 12 + ihdrLen)
                    in
                      SOME {format = FormatPng, width = w, height = h, dpiX = dx, dpiY = dy}
                    end
              | _ => NONE
    end

  (* ---- JPEG (SOFn + optional APP0 JFIF density) ---- *)

  fun isSofMarker (m : int) : bool =
    m >= 0xC0 andalso m <= 0xCF andalso m <> 0xC4 andalso m <> 0xC8 andalso m <> 0xCC

  fun probeJpeg (bv : Word8Vector.vector) : info option =
    let
      val n = Word8Vector.length bv
      fun skipFill (i : int) : int =
        if i >= n then i
        else if Binary.getU8 (bv, i) = 0xFF then skipFill (i + 1)
        else i

      fun scan (segsLeft, pos, dpiOpt : (real option * real option)) : info option =
        if segsLeft <= 0 orelse pos >= n then NONE
        else if Binary.getU8 (bv, pos) <> 0xFF then NONE
        else
          let val mPos = skipFill (pos + 1)
          in
            if mPos >= n then NONE
            else
              let val m = Binary.getU8 (bv, mPos)
              in
                if m = 0xD9 orelse m = 0xDA orelse m = 0x00 then NONE
                else if m = 0x01 orelse m = 0xD8 orelse (m >= 0xD0 andalso m <= 0xD7) then
                  scan (segsLeft - 1, mPos + 1, dpiOpt)
                else if mPos + 2 >= n then NONE
                else
                  let
                    val segLen = Binary.getU16BE (bv, mPos + 1)
                    val dataStart = mPos + 1
                  in
                    if segLen < 2 orelse n - dataStart < segLen then NONE
                    else if isSofMarker m then
                      if segLen < 7 then NONE
                      else
                        let
                          val h = Binary.getU16BE (bv, dataStart + 3)
                          val w = Binary.getU16BE (bv, dataStart + 5)
                          val (dx, dy) = dpiOpt
                        in
                          if w > 0 andalso h > 0 then
                            SOME {format = FormatJpeg, width = w, height = h, dpiX = dx, dpiY = dy}
                          else NONE
                        end
                    else if m = 0xE0 andalso segLen >= 16
                            andalso Binary.getU8 (bv, dataStart + 2) = 0x4A
                            andalso Binary.getU8 (bv, dataStart + 3) = 0x46
                            andalso Binary.getU8 (bv, dataStart + 4) = 0x49
                            andalso Binary.getU8 (bv, dataStart + 5) = 0x46
                            andalso Binary.getU8 (bv, dataStart + 6) = 0x00 then
                      let
                        val units = Binary.getU8 (bv, dataStart + 9)
                        val xden = Binary.getU16BE (bv, dataStart + 10)
                        val yden = Binary.getU16BE (bv, dataStart + 12)
                        val nextDpi =
                          if units = 1 then
                            (if xden > 0 then SOME (Real.fromInt xden) else NONE,
                             if yden > 0 then SOME (Real.fromInt yden) else NONE)
                          else if units = 2 then
                            (if xden > 0 then SOME (Real.fromInt xden * 2.54) else NONE,
                             if yden > 0 then SOME (Real.fromInt yden * 2.54) else NONE)
                          else dpiOpt
                      in
                        scan (segsLeft - 1, dataStart + segLen, nextDpi)
                      end
                    else
                      scan (segsLeft - 1, dataStart + segLen, dpiOpt)
                  end
              end
          end
    in
      if n < 4 orelse Binary.getU8 (bv, 0) <> 0xFF orelse Binary.getU8 (bv, 1) <> 0xD8 then NONE
      else scan (4096, 2, (NONE, NONE))
    end

  (* ---- TIFF (II/MM IFD0 dimensions + XResolution/YResolution/ResolutionUnit) ---- *)

  fun probeTiff (bv : Word8Vector.vector) : info option =
    let
      val n = Word8Vector.length bv
      val ordOpt =
        if n < 8 then NONE
        else
          let
            val b0 = Binary.getU8 (bv, 0)
            val b1 = Binary.getU8 (bv, 1)
          in
            if b0 = 0x49 andalso b1 = 0x49 then SOME Binary.LittleEndian
            else if b0 = 0x4D andalso b1 = 0x4D then SOME Binary.BigEndian
            else NONE
          end
    in
      case ordOpt of
        NONE => NONE
      | SOME ord =>
          if Binary.getU16 ord (bv, 2) <> 42 then NONE
          else
            case u32ToBoundedInt (Binary.getU32 ord (bv, 4)) of
              NONE => NONE
            | SOME ifdOff =>
                if ifdOff < 8 orelse n - ifdOff < 2 then NONE
                else
                  let
                    val count = Binary.getU16 ord (bv, ifdOff)
                  in
                    if count <= 0 orelse count > 1024 orelse n - ifdOff - 2 < count * 12 then NONE
                    else
                      let
                        fun readIntVal (typ, cnt, eOff) =
                          if cnt <> 0wx1 then NONE
                          else if typ = 3 then SOME (Binary.getU16 ord (bv, eOff + 8))
                          else if typ = 4 then u32ToBoundedInt (Binary.getU32 ord (bv, eOff + 8))
                          else if typ = 1 then SOME (Binary.getU8 (bv, eOff + 8))
                          else NONE

                        fun readRationalVal (typ, cnt, eOff) =
                          if cnt <> 0wx1 orelse typ <> 5 then NONE
                          else
                            case u32ToBoundedInt (Binary.getU32 ord (bv, eOff + 8)) of
                              NONE => NONE
                            | SOME vOff =>
                                if vOff < 8 orelse n - vOff < 8 then NONE
                                else
                                  let
                                    val num = u32ToReal (Binary.getU32 ord (bv, vOff))
                                    val den = u32ToReal (Binary.getU32 ord (bv, vOff + 4))
                                  in
                                    if den > 0.0 andalso num > 0.0 then SOME (num / den) else NONE
                                  end

                        fun lp (idx, wOpt, hOpt, rxOpt, ryOpt, unitOpt) =
                          if idx >= count then (wOpt, hOpt, rxOpt, ryOpt, unitOpt)
                          else
                            let
                              val eOff = ifdOff + 2 + idx * 12
                              val tag = Binary.getU16 ord (bv, eOff)
                              val typ = Binary.getU16 ord (bv, eOff + 2)
                              val cnt = Binary.getU32 ord (bv, eOff + 4)
                            in
                              if tag = 256 then
                                lp (idx + 1, readIntVal (typ, cnt, eOff), hOpt, rxOpt, ryOpt, unitOpt)
                              else if tag = 257 then
                                lp (idx + 1, wOpt, readIntVal (typ, cnt, eOff), rxOpt, ryOpt, unitOpt)
                              else if tag = 282 then
                                lp (idx + 1, wOpt, hOpt, readRationalVal (typ, cnt, eOff), ryOpt, unitOpt)
                              else if tag = 283 then
                                lp (idx + 1, wOpt, hOpt, rxOpt, readRationalVal (typ, cnt, eOff), unitOpt)
                              else if tag = 296 then
                                lp (idx + 1, wOpt, hOpt, rxOpt, ryOpt, readIntVal (typ, cnt, eOff))
                              else
                                lp (idx + 1, wOpt, hOpt, rxOpt, ryOpt, unitOpt)
                            end

                        val (wOpt, hOpt, rxOpt, ryOpt, unitOpt) = lp (0, NONE, NONE, NONE, NONE, NONE)
                      in
                        case (wOpt, hOpt) of
                          (SOME w, SOME h) =>
                            if w <= 0 orelse h <= 0 then NONE
                            else
                              let
                                val resUnit = Option.getOpt (unitOpt, 2)
                                fun scaleDpi rOpt =
                                  case (resUnit, rOpt) of
                                    (2, SOME r) => SOME r
                                  | (3, SOME r) => SOME (r * 2.54)
                                  | _ => NONE
                              in
                                SOME {
                                  format = FormatTiff,
                                  width = w,
                                  height = h,
                                  dpiX = scaleDpi rxOpt,
                                  dpiY = scaleDpi ryOpt
                                }
                              end
                        | _ => NONE
                      end
                  end
    end

  fun probe (bv : Word8Vector.vector) : info option =
    let
      val n = Word8Vector.length bv
    in
      if n < 4 then NONE
      else
        let
          val b0 = Binary.getU8 (bv, 0)
          val b1 = Binary.getU8 (bv, 1)
        in
          if b0 = 0x89 andalso b1 = 0x50 then probePng bv
          else if b0 = 0xFF andalso b1 = 0xD8 then probeJpeg bv
          else if (b0 = 0x49 andalso b1 = 0x49) orelse (b0 = 0x4D andalso b1 = 0x4D) then probeTiff bv
          else NONE
        end
    end
end
