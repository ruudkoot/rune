(* Pure Standard ML '97 `EXT_meshopt_compression` (meshoptimizer v0/v1) vertex,
   triangle-index, index-sequence, and octahedral/quaternion/exponential filter
   encoder and decoder for bit-exact glTF 2.0 buffer-view compression. *)

(* Implements: MESH_OPT_CODEC *)
structure MeshOptCodec :> MESH_OPT_CODEC =
struct
  datatype mode =
      ModeAttributes
    | ModeTriangles
    | ModeIndices

  datatype filter =
      FilterNone
    | FilterOctahedral
    | FilterQuaternion
    | FilterExponential

  (* ---- Constants and low-level helpers ---- *)

  val kVertexHeader : Word8.word = 0wxA0
  val kIndexHeader : Word8.word = 0wxE0
  val kSequenceHeader : Word8.word = 0wxD0
  val kVertexBlockSize = 256
  val kVertexBlockMaxSize = 8192
  val kByteGroupSize = 16

  fun failComp (code, msg) =
    MeshError.fail (MeshError.Compression, code, msg)

  fun failFmt (code, msg) =
    MeshError.fail (MeshError.Format, code, msg)

  fun checkOutputSize (limits : MeshIoLimits.limits, count : int, byteStride : int) : int =
    let
      val () = MeshIoLimits.validate limits
    in
      if count < 0 orelse byteStride < 1 then
        failFmt ("MESHOPT_BAD_ARGS",
          "invalid count (" ^ Int.toString count ^ ") or byteStride (" ^ Int.toString byteStride ^ ")")
      else
        let
          val total = IntInf.* (IntInf.fromInt count, IntInf.fromInt byteStride)
          val () = MeshIoLimits.checkDecompressedBytes (limits, total)
          val maxLen = IntInf.fromInt Word8Array.maxLen
        in
          if total > maxLen then
            MeshError.fail (MeshError.LimitExceeded, "MESHOPT_ARRAY_MAX",
              "decompressed buffer size exceeds Word8Array.maxLen")
          else
            IntInf.toInt total
        end
    end

  fun checkInputExact (count : int, byteStride : int, bytes : Word8Vector.vector) : int =
    if count < 0 orelse byteStride < 1 then
      failFmt ("MESHOPT_BAD_ARGS",
        "invalid count (" ^ Int.toString count ^ ") or byteStride (" ^ Int.toString byteStride ^ ")")
    else
      let
        val totalInf = IntInf.* (IntInf.fromInt count, IntInf.fromInt byteStride)
        val gotInf = IntInf.fromInt (Word8Vector.length bytes)
      in
        if totalInf <> gotInf then
          failFmt ("MESHOPT_INPUT_LEN",
            "expected " ^ IntInf.toString totalInf ^ " input bytes, got " ^ IntInf.toString gotInf)
        else
          Word8Vector.length bytes
      end

  fun clampInt (x, lo, hi) =
    if x < lo then lo else if x > hi then hi else x

  fun roundReal x = Real.round x

  fun zigzag8 (d : int) : Word8.word =
    let
      (* d is in ~128..127 or 0..255 interpreted as signed 8-bit *)
      val s = if d >= 128 then d - 256 else if d < ~128 then d + 256 else d
      val z = if s >= 0 then s * 2 else (~s) * 2 - 1
    in
      Word8.fromInt (z mod 256)
    end

  fun unzigzag8 (w : Word8.word) : int =
    let
      val v = Word8.toInt w
      val half = v div 2
    in
      if v mod 2 = 0 then half else ~(half + 1)
    end

  fun zigzag32 (d : Int32.int) : Word32.word =
    let
      val w = Binary.int32ToWord32 d
      val shifted = Word32.<< (w, 0w1)
      val signMask =
        if d < 0 then 0wxFFFFFFFF : Word32.word else 0wx0 : Word32.word
    in
      Word32.xorb (shifted, signMask)
    end

  fun unzigzag32 (v : Word32.word) : Int32.int =
    let
      val half = Word32.>> (v, 0w1)
      val odd = Word32.andb (v, 0w1) <> 0w0
      val raw = if odd then Word32.xorb (half, 0wxFFFFFFFF) else half
    in
      Binary.word32ToInt32 raw
    end

  fun readVByte (bytes : Word8Vector.vector, pos : int, limit : int) : Word32.word * int =
    let
      fun loop (p, shift, acc : Word32.word) =
        if p >= limit then
          failComp ("MESHOPT_TRUNCATED_VBYTE", "truncated VByte in meshopt stream")
        else if shift >= 0w35 then
          failComp ("MESHOPT_VBYTE_OVERFLOW", "VByte overflow in meshopt stream")
        else
          let
            val b = Word8.toInt (Word8Vector.sub (bytes, p))
            val low = Word32.fromInt (b mod 128)
            val acc' = Word32.orb (acc, Word32.<< (low, shift))
          in
            if b >= 128 then
              loop (p + 1, Word.+ (shift, 0w7), acc')
            else
              (acc', p + 1)
          end
    in
      loop (pos, 0w0, 0w0)
    end

  fun pushVByte (buf : ByteBuf.t, v : Word32.word) : unit =
    let
      fun loop w =
        let
          val low = Word32.toInt (Word32.andb (w, 0wx7F))
          val rest = Word32.>> (w, 0w7)
        in
          if rest <> 0w0 then
            (ByteBuf.pushIntByte (buf, low + 128); loop rest)
          else
            ByteBuf.pushIntByte (buf, low)
        end
    in
      loop v
    end

  (* ---- Reversible attribute filters ---- *)

  fun unapplyOctahedral (count : int, byteStride : int, src : Word8Vector.vector) : Word8Vector.vector =
    if byteStride <> 4 andalso byteStride <> 8 then
      failFmt ("MESHOPT_OCT_STRIDE", "FilterOctahedral requires byteStride 4 or 8")
    else
      let
        val total = checkInputExact (count, byteStride, src)
        val out = Word8Array.array (total, 0w0)
        fun step i =
          if i >= count then ()
          else
            let
              val off = i * byteStride
            in
              if byteStride = 4 then
                let
                  val x = Real.fromInt (Binary.getI8 (src, off))
                  val y = Real.fromInt (Binary.getI8 (src, off + 1))
                  val one = Real.fromInt (Binary.getI8 (src, off + 2))
                  val w = Word8Vector.sub (src, off + 3)
                  val z0 = one - Real.abs x - Real.abs y
                  val t = if z0 < 0.0 then ~z0 else 0.0
                  val nx = if x >= 0.0 then x - t else x + t
                  val ny = if y >= 0.0 then y - t else y + t
                  val nz = z0
                  val len = Math.sqrt (nx * nx + ny * ny + nz * nz)
                  val scale = if len > 0.0 then 127.0 / len else 0.0
                  val ox = clampInt (roundReal (nx * scale), ~127, 127)
                  val oy = clampInt (roundReal (ny * scale), ~127, 127)
                  val oz = clampInt (roundReal (nz * scale), ~127, 127)
                in
                  Binary.setI8 (out, off, ox);
                  Binary.setI8 (out, off + 1, oy);
                  Binary.setI8 (out, off + 2, oz);
                  Word8Array.update (out, off + 3, w)
                end
              else
                let
                  val x = Real.fromInt (Binary.getI16LE (src, off))
                  val y = Real.fromInt (Binary.getI16LE (src, off + 2))
                  val one = Real.fromInt (Binary.getI16LE (src, off + 4))
                  val w = Binary.getI16LE (src, off + 6)
                  val z0 = one - Real.abs x - Real.abs y
                  val t = if z0 < 0.0 then ~z0 else 0.0
                  val nx = if x >= 0.0 then x - t else x + t
                  val ny = if y >= 0.0 then y - t else y + t
                  val nz = z0
                  val len = Math.sqrt (nx * nx + ny * ny + nz * nz)
                  val scale = if len > 0.0 then 32767.0 / len else 0.0
                  val ox = clampInt (roundReal (nx * scale), ~32767, 32767)
                  val oy = clampInt (roundReal (ny * scale), ~32767, 32767)
                  val oz = clampInt (roundReal (nz * scale), ~32767, 32767)
                in
                  Binary.setI16LE (out, off, ox);
                  Binary.setI16LE (out, off + 2, oy);
                  Binary.setI16LE (out, off + 4, oz);
                  Binary.setI16LE (out, off + 6, w)
                end;
              step (i + 1)
            end
        val () = step 0
      in
        Word8Array.vector out
      end

  fun applyOctahedral (count : int, byteStride : int, src : Word8Vector.vector) : Word8Vector.vector =
    if byteStride <> 4 andalso byteStride <> 8 then
      failFmt ("MESHOPT_OCT_STRIDE", "FilterOctahedral requires byteStride 4 or 8")
    else
      let
        val total = checkInputExact (count, byteStride, src)
        val out = Word8Array.array (total, 0w0)
        val maxVal = if byteStride = 4 then 127 else 32767
        val maxReal = Real.fromInt maxVal
        fun encodeOne (nx, ny, nz) =
          let
            val l1 = Real.abs nx + Real.abs ny + Real.abs nz
          in
            if l1 <= 0.0 then
              (0, 0)
            else
              let
                val ox0 = nx / l1
                val oy0 = ny / l1
                val (ox, oy) =
                  if nz < 0.0 then
                    ( (1.0 - Real.abs oy0) * (if ox0 >= 0.0 then 1.0 else ~1.0),
                      (1.0 - Real.abs ox0) * (if oy0 >= 0.0 then 1.0 else ~1.0) )
                  else
                    (ox0, oy0)
                val qx = clampInt (roundReal (ox * maxReal), ~maxVal, maxVal)
                val qy = clampInt (roundReal (oy * maxReal), ~maxVal, maxVal)
              in
                (qx, qy)
              end
          end
        fun step i =
          if i >= count then ()
          else
            let
              val off = i * byteStride
            in
              if byteStride = 4 then
                let
                  val nx = Real.fromInt (Binary.getI8 (src, off))
                  val ny = Real.fromInt (Binary.getI8 (src, off + 1))
                  val nz = Real.fromInt (Binary.getI8 (src, off + 2))
                  val w = Word8Vector.sub (src, off + 3)
                  val (qx, qy) = encodeOne (nx, ny, nz)
                in
                  Binary.setI8 (out, off, qx);
                  Binary.setI8 (out, off + 1, qy);
                  Binary.setI8 (out, off + 2, maxVal);
                  Word8Array.update (out, off + 3, w)
                end
              else
                let
                  val nx = Real.fromInt (Binary.getI16LE (src, off))
                  val ny = Real.fromInt (Binary.getI16LE (src, off + 2))
                  val nz = Real.fromInt (Binary.getI16LE (src, off + 4))
                  val w = Binary.getI16LE (src, off + 6)
                  val (qx, qy) = encodeOne (nx, ny, nz)
                in
                  Binary.setI16LE (out, off, qx);
                  Binary.setI16LE (out, off + 2, qy);
                  Binary.setI16LE (out, off + 4, maxVal);
                  Binary.setI16LE (out, off + 6, w)
                end;
              step (i + 1)
            end
        val () = step 0
      in
        Word8Array.vector out
      end

  fun unapplyQuaternion (count : int, byteStride : int, src : Word8Vector.vector) : Word8Vector.vector =
    if byteStride <> 8 then
      failFmt ("MESHOPT_QUAT_STRIDE", "FilterQuaternion requires byteStride = 8")
    else
      let
        val total = checkInputExact (count, byteStride, src)
        val out = Word8Array.array (total, 0w0)
        val invSqrt2 = 1.0 / Math.sqrt 2.0
        fun step i =
          if i >= count then ()
          else
            let
              val off = i * 8
              val x = Binary.getI16LE (src, off)
              val y = Binary.getI16LE (src, off + 2)
              val z = Binary.getI16LE (src, off + 4)
              val w = Binary.getI16LE (src, off + 6)
              val uw = Word.fromInt (if w < 0 then w + 65536 else w)
              val maxIdx = Word.toInt (Word.andb (uw, 0w3))
              val sfSigned =
                let val s = Word.toInt (Word.orb (uw, 0w3))
                in if s >= 32768 then s - 65536 else s end
              val sf = if sfSigned = 0 then 32767 else sfSigned
              val scale = invSqrt2 / Real.fromInt sf
              val fx = Real.fromInt x * scale
              val fy = Real.fromInt y * scale
              val fz = Real.fromInt z * scale
              val sq = 1.0 - (fx * fx + fy * fy + fz * fz)
              val fw = if sq > 0.0 then Math.sqrt sq else 0.0
              val c = Array.array (4, 0)
              fun pack r = clampInt (roundReal (r * 32767.0), ~32767, 32767)
              val () = Array.update (c, (maxIdx + 1) mod 4, pack fx)
              val () = Array.update (c, (maxIdx + 2) mod 4, pack fy)
              val () = Array.update (c, (maxIdx + 3) mod 4, pack fz)
              val () = Array.update (c, maxIdx, pack fw)
            in
              Binary.setI16LE (out, off, Array.sub (c, 0));
              Binary.setI16LE (out, off + 2, Array.sub (c, 1));
              Binary.setI16LE (out, off + 4, Array.sub (c, 2));
              Binary.setI16LE (out, off + 6, Array.sub (c, 3));
              step (i + 1)
            end
        val () = step 0
      in
        Word8Array.vector out
      end

  fun applyQuaternion (count : int, byteStride : int, src : Word8Vector.vector) : Word8Vector.vector =
    if byteStride <> 8 then
      failFmt ("MESHOPT_QUAT_STRIDE", "FilterQuaternion requires byteStride = 8")
    else
      let
        val total = checkInputExact (count, byteStride, src)
        val out = Word8Array.array (total, 0w0)
        val sqrt2 = Math.sqrt 2.0
        val sf = 32767
        val scale = sqrt2 * Real.fromInt sf
        fun step i =
          if i >= count then ()
          else
            let
              val off = i * 8
              val c0 = Real.fromInt (Binary.getI16LE (src, off))
              val c1 = Real.fromInt (Binary.getI16LE (src, off + 2))
              val c2 = Real.fromInt (Binary.getI16LE (src, off + 4))
              val c3 = Real.fromInt (Binary.getI16LE (src, off + 6))
              val len = Math.sqrt (c0 * c0 + c1 * c1 + c2 * c2 + c3 * c3)
              val (q0, q1, q2, q3) =
                if len > 0.0 then (c0 / len, c1 / len, c2 / len, c3 / len)
                else (0.0, 0.0, 0.0, 1.0)
              val arr = Vector.fromList [q0, q1, q2, q3]
              fun findMax (k, bestIdx, bestAbs) =
                if k >= 4 then bestIdx
                else
                  let val a = Real.abs (Vector.sub (arr, k))
                  in if a > bestAbs then findMax (k + 1, k, a) else findMax (k + 1, bestIdx, bestAbs) end
              val maxIdx = findMax (1, 0, Real.abs q0)
              val sign = if Vector.sub (arr, maxIdx) < 0.0 then ~1.0 else 1.0
              val x = clampInt (roundReal (Vector.sub (arr, (maxIdx + 1) mod 4) * sign * scale), ~32767, 32767)
              val y = clampInt (roundReal (Vector.sub (arr, (maxIdx + 2) mod 4) * sign * scale), ~32767, 32767)
              val z = clampInt (roundReal (Vector.sub (arr, (maxIdx + 3) mod 4) * sign * scale), ~32767, 32767)
              val w = Word.toInt (Word.orb (Word.andb (Word.fromInt sf, Word.notb 0w3), Word.fromInt maxIdx))
            in
              Binary.setI16LE (out, off, x);
              Binary.setI16LE (out, off + 2, y);
              Binary.setI16LE (out, off + 4, z);
              Binary.setI16LE (out, off + 6, w);
              step (i + 1)
            end
        val () = step 0
      in
        Word8Array.vector out
      end

  fun unapplyExponential (count : int, byteStride : int, src : Word8Vector.vector) : Word8Vector.vector =
    if byteStride < 4 orelse byteStride mod 4 <> 0 then
      failFmt ("MESHOPT_EXP_STRIDE", "FilterExponential requires byteStride divisible by 4")
    else
      let
        val total = checkInputExact (count, byteStride, src)
        val out = Word8Array.array (total, 0w0)
        val nWords = total div 4
        fun step i =
          if i >= nWords then ()
          else
            let
              val off = i * 4
              val v = Binary.getU32LE (src, off)
              val eRaw = Word32.toInt (Word32.>> (v, 0w24))
              val e = if eRaw >= 128 then eRaw - 256 else eRaw
              val mRaw = Word32.toInt (Word32.andb (v, 0wxFFFFFF))
              val m = if mRaw >= 8388608 then mRaw - 16777216 else mRaw
              val r =
                if m = 0 then 0.0
                else Real.fromManExp {man = Real.fromInt m, exp = e}
            in
              BinaryFloat.setF32LE (out, off, r);
              step (i + 1)
            end
        val () = step 0
      in
        Word8Array.vector out
      end

  fun applyExponential (count : int, byteStride : int, src : Word8Vector.vector) : Word8Vector.vector =
    if byteStride < 4 orelse byteStride mod 4 <> 0 then
      failFmt ("MESHOPT_EXP_STRIDE", "FilterExponential requires byteStride divisible by 4")
    else
      let
        val total = checkInputExact (count, byteStride, src)
        val out = Word8Array.array (total, 0w0)
        val nWords = total div 4
        fun encodeFloat (r : real) : Word32.word =
          if not (Real.isFinite r) orelse Real.== (r, 0.0) then 0w0
          else
            let
              val {man, exp} = Real.toManExp r
              (* 23 bits of precision gives signed integer in [-8388607, 8388607] *)
              val scaled = roundReal (man * 8388608.0)
              val (m0, e0) =
                if scaled = 8388608 then (4194304, exp - 22)
                else if scaled = ~8388608 then (~4194304, exp - 22)
                else (scaled, exp - 23)
              val (m1, e1) =
                if e0 < ~128 then
                  let
                    val shift = ~128 - e0
                    val mm = if shift >= 24 then 0 else m0 div (IntInf.toInt (IntInf.<< (1, Word.fromInt shift)))
                  in (mm, ~128) end
                else if e0 > 127 then
                  (if m0 >= 0 then 8388607 else ~8388607, 127)
                else (m0, e0)
              val eByte = Word32.andb (Word32.fromInt (if e1 < 0 then e1 + 256 else e1), 0wxFF)
              val mWord = Word32.andb (Word32.fromInt (if m1 < 0 then m1 + 16777216 else m1), 0wxFFFFFF)
            in
              Word32.orb (Word32.<< (eByte, 0w24), mWord)
            end
        fun step i =
          if i >= nWords then ()
          else
            let
              val off = i * 4
              val r = BinaryFloat.getF32LE (src, off)
            in
              Binary.setU32LE (out, off, encodeFloat r);
              step (i + 1)
            end
        val () = step 0
      in
        Word8Array.vector out
      end

  fun applyFilter {filter, count, byteStride} bytes =
    let
      val _ = checkInputExact (count, byteStride, bytes)
    in
      case filter of
        FilterNone => bytes
      | FilterOctahedral => applyOctahedral (count, byteStride, bytes)
      | FilterQuaternion => applyQuaternion (count, byteStride, bytes)
      | FilterExponential => applyExponential (count, byteStride, bytes)
    end

  fun unapplyFilter {filter, count, byteStride} bytes =
    let
      val _ = checkInputExact (count, byteStride, bytes)
    in
      case filter of
        FilterNone => bytes
      | FilterOctahedral => unapplyOctahedral (count, byteStride, bytes)
      | FilterQuaternion => unapplyQuaternion (count, byteStride, bytes)
      | FilterExponential => unapplyExponential (count, byteStride, bytes)
    end

  (* ---- ModeAttributes (Vertex Buffer Codec v0 / v1) ---- *)

  fun getVertexBlockSize (byteStride : int) : int =
    let
      val raw = kVertexBlockMaxSize div byteStride
      val aligned = raw - (raw mod kByteGroupSize)
    in
      if aligned > kVertexBlockSize then kVertexBlockSize
      else if aligned < kByteGroupSize then kByteGroupSize
      else aligned
    end

  fun decodeBytesColumn (src : Word8Vector.vector, pos : int, dataEnd : int,
                         outCol : Word8Array.array, alignedCount : int) : int =
    let
      val groupCount = alignedCount div kByteGroupSize
      val headerSize = (groupCount + 3) div 4
    in
      if pos + headerSize > dataEnd then
        failComp ("MESHOPT_VTX_HEADER_EOF", "truncated vertex block byte-group header")
      else
        let
          val hdrBase = pos
          fun decodeGroups (g, p) =
            if g >= groupCount then p
            else
              let
                val hb = Word8.toInt (Word8Vector.sub (src, hdrBase + (g div 4)))
                val shift = Word.fromInt ((g mod 4) * 2)
                val bitsLog2 = Word.toInt (Word.andb (Word.>> (Word.fromInt hb, shift), 0w3))
                val outBase = g * kByteGroupSize
              in
                case bitsLog2 of
                  0 =>
                    let
                      fun zero i =
                        if i >= 16 then ()
                        else (Word8Array.update (outCol, outBase + i, 0w0); zero (i + 1))
                    in
                      zero 0;
                      decodeGroups (g + 1, p)
                    end
                | 1 =>
                    if p + 4 > dataEnd then
                      failComp ("MESHOPT_VTX_DATA_EOF", "truncated 2-bit vertex byte group")
                    else
                      let
                        fun unpack2 i =
                          if i >= 4 then ()
                          else
                            let
                              val b = Word8.toInt (Word8Vector.sub (src, p + i))
                              val o4 = outBase + i * 4
                            in
                              Word8Array.update (outCol, o4, Word8.fromInt ((b div 64) mod 4));
                              Word8Array.update (outCol, o4 + 1, Word8.fromInt ((b div 16) mod 4));
                              Word8Array.update (outCol, o4 + 2, Word8.fromInt ((b div 4) mod 4));
                              Word8Array.update (outCol, o4 + 3, Word8.fromInt (b mod 4));
                              unpack2 (i + 1)
                            end
                      in
                        unpack2 0;
                        decodeGroups (g + 1, p + 4)
                      end
                | 2 =>
                    if p + 8 > dataEnd then
                      failComp ("MESHOPT_VTX_DATA_EOF", "truncated 4-bit vertex byte group")
                    else
                      let
                        fun unpack4 i =
                          if i >= 8 then ()
                          else
                            let
                              val b = Word8.toInt (Word8Vector.sub (src, p + i))
                              val o2 = outBase + i * 2
                            in
                              Word8Array.update (outCol, o2, Word8.fromInt ((b div 16) mod 16));
                              Word8Array.update (outCol, o2 + 1, Word8.fromInt (b mod 16));
                              unpack4 (i + 1)
                            end
                      in
                        unpack4 0;
                        decodeGroups (g + 1, p + 8)
                      end
                | _ =>
                    if p + 16 > dataEnd then
                      failComp ("MESHOPT_VTX_DATA_EOF", "truncated 8-bit vertex byte group")
                    else
                      let
                        fun copy8 i =
                          if i >= 16 then ()
                          else
                            (Word8Array.update (outCol, outBase + i, Word8Vector.sub (src, p + i));
                             copy8 (i + 1))
                      in
                        copy8 0;
                        decodeGroups (g + 1, p + 16)
                      end
              end
        in
          decodeGroups (0, pos + headerSize)
        end
    end

  fun encodeBytesColumn (buf : ByteBuf.t, col : Word8Array.array, alignedCount : int) : unit =
    let
      val groupCount = alignedCount div kByteGroupSize
      val headerSize = (groupCount + 3) div 4
      val hdrArr = Word8Array.array (headerSize, 0w0)
      val modes = Array.array (groupCount, 0)
      fun classify g =
        if g >= groupCount then ()
        else
          let
            val base = g * kByteGroupSize
            fun maxInGroup (i, mx) =
              if i >= 16 then mx
              else
                let val v = Word8.toInt (Word8Array.sub (col, base + i))
                in maxInGroup (i + 1, if v > mx then v else mx) end
            val mx = maxInGroup (0, 0)
            val m =
              if mx = 0 then 0
              else if mx < 4 then 1
              else if mx < 16 then 2
              else 3
            val () = Array.update (modes, g, m)
            val hbIdx = g div 4
            val shift = Word.fromInt ((g mod 4) * 2)
            val oldH = Word8.toInt (Word8Array.sub (hdrArr, hbIdx))
            val newH = Word.toInt (Word.orb (Word.fromInt oldH, Word.<< (Word.fromInt m, shift)))
          in
            Word8Array.update (hdrArr, hbIdx, Word8.fromInt newH);
            classify (g + 1)
          end
      val () = classify 0
      fun writeHdr i =
        if i >= headerSize then ()
        else (ByteBuf.pushByte (buf, Word8Array.sub (hdrArr, i)); writeHdr (i + 1))
      val () = writeHdr 0
      fun writeGroup g =
        if g >= groupCount then ()
        else
          let
            val base = g * kByteGroupSize
            val m = Array.sub (modes, g)
          in
            (case m of
               0 => ()
             | 1 =>
                 let
                   fun loop i =
                     if i >= 4 then ()
                     else
                       let
                         val o4 = base + i * 4
                         val b0 = Word8.toInt (Word8Array.sub (col, o4))
                         val b1 = Word8.toInt (Word8Array.sub (col, o4 + 1))
                         val b2 = Word8.toInt (Word8Array.sub (col, o4 + 2))
                         val b3 = Word8.toInt (Word8Array.sub (col, o4 + 3))
                       in
                         ByteBuf.pushIntByte (buf, b0 * 64 + b1 * 16 + b2 * 4 + b3);
                         loop (i + 1)
                       end
                 in
                   loop 0
                 end
             | 2 =>
                 let
                   fun loop i =
                     if i >= 8 then ()
                     else
                       let
                         val o2 = base + i * 2
                         val b0 = Word8.toInt (Word8Array.sub (col, o2))
                         val b1 = Word8.toInt (Word8Array.sub (col, o2 + 1))
                       in
                         ByteBuf.pushIntByte (buf, b0 * 16 + b1);
                         loop (i + 1)
                       end
                 in
                   loop 0
                 end
             | _ =>
                 let
                   fun loop i =
                     if i >= 16 then ()
                     else (ByteBuf.pushByte (buf, Word8Array.sub (col, base + i)); loop (i + 1))
                 in
                   loop 0
                 end);
            writeGroup (g + 1)
          end
    in
      writeGroup 0
    end

  fun decodeVertices (limits : MeshIoLimits.limits, count : int, byteStride : int,
                      bytes : Word8Vector.vector) : Word8Vector.vector =
    if byteStride < 1 orelse byteStride > 256 orelse byteStride mod 4 <> 0 then
      failFmt ("MESHOPT_VTX_STRIDE",
        "vertex byteStride (" ^ Int.toString byteStride ^ ") must be a multiple of 4 in [4, 256]")
    else
      let
        val totalOut = checkOutputSize (limits, count, byteStride)
      in
        if count = 0 then
          if Word8Vector.length bytes = 0 then Word8Vector.fromList []
          else failComp ("MESHOPT_EMPTY_NONEMPTY", "expected empty buffer for 0 vertices")
        else if Word8Vector.length bytes < 1 + byteStride then
          failComp ("MESHOPT_VTX_TRUNCATED", "meshopt vertex buffer shorter than header + tail")
        else
          let
            val header = Word8Vector.sub (bytes, 0)
            val tag = Word8.andb (header, 0wxF0)
            val version = Word8.toInt (Word8.andb (header, 0wx0F))
          in
            if tag <> kVertexHeader then
              failComp ("MESHOPT_VTX_MAGIC", "invalid meshopt vertex buffer header")
            else if version > 1 then
              MeshError.fail (MeshError.Unsupported, "MESHOPT_VTX_VERSION",
                "unsupported meshopt vertex version " ^ Int.toString version)
            else
              let
                val len = Word8Vector.length bytes
                val dataEnd = len - byteStride
                val out = Word8Array.array (totalOut, 0w0)
                val last = Word8Array.tabulate (byteStride, fn k => Word8Vector.sub (bytes, dataEnd + k))
                val blockSize = getVertexBlockSize byteStride
                val alignedMax = blockSize
                val cols = Array.tabulate (byteStride, fn _ => Word8Array.array (alignedMax, 0w0))
                val chanCount = byteStride div 4
                val modes = Array.array (chanCount, 0)
                fun decodeBlocks (vertOff, pos) =
                  if vertOff >= count then
                    if pos <> dataEnd then
                      failComp ("MESHOPT_VTX_TRAILING", "trailing/unconsumed bytes in meshopt vertex stream")
                    else ()
                  else
                    let
                      val n = Int.min (blockSize, count - vertOff)
                      val nAligned = ((n + kByteGroupSize - 1) div kByteGroupSize) * kByteGroupSize
                      val pos1 =
                        if version = 1 then
                          if pos + chanCount > dataEnd then
                            failComp ("MESHOPT_VTX_V1_EOF", "truncated v1 channel mode header")
                          else
                            let
                              fun readModes j =
                                if j >= chanCount then ()
                                else (Array.update (modes, j, Word8.toInt (Word8Vector.sub (bytes, pos + j)));
                                      readModes (j + 1))
                            in
                              readModes 0;
                              pos + chanCount
                            end
                        else
                          let
                            fun zeroModes j =
                              if j >= chanCount then ()
                              else (Array.update (modes, j, 0); zeroModes (j + 1))
                          in
                            zeroModes 0;
                            pos
                          end
                      fun readCols (k, p) =
                        if k >= byteStride then p
                        else
                          let
                            val col = Array.sub (cols, k)
                            val p' = decodeBytesColumn (bytes, p, dataEnd, col, nAligned)
                          in
                            readCols (k + 1, p')
                          end
                      val pos2 = readCols (0, pos1)
                      fun reconstructVerts i =
                        if i >= n then ()
                        else
                          let
                            val outBase = (vertOff + i) * byteStride
                            fun reconstructBytes k =
                              if k >= byteStride then ()
                              else
                                let
                                  val raw = Word8Array.sub (Array.sub (cols, k), i)
                                  val mode = Array.sub (modes, k div 4)
                                  val prev = Word8Array.sub (last, k)
                                  val decoded =
                                    if mode = 1 then
                                      Word8.xorb (raw, prev)
                                    else
                                      let
                                        val d = unzigzag8 raw
                                        val v = (Word8.toInt prev + d) mod 256
                                      in
                                        Word8.fromInt (if v < 0 then v + 256 else v)
                                      end
                                in
                                  Word8Array.update (out, outBase + k, decoded);
                                  Word8Array.update (last, k, decoded);
                                  reconstructBytes (k + 1)
                                end
                          in
                            reconstructBytes 0;
                            reconstructVerts (i + 1)
                          end
                    in
                      reconstructVerts 0;
                      decodeBlocks (vertOff + n, pos2)
                    end
                val () = decodeBlocks (0, 1)
              in
                Word8Array.vector out
              end
          end
      end

  fun encodeVertices (count : int, byteStride : int, version : int,
                      bytes : Word8Vector.vector) : Word8Vector.vector =
    if byteStride < 1 orelse byteStride > 256 orelse byteStride mod 4 <> 0 then
      failFmt ("MESHOPT_VTX_STRIDE",
        "vertex byteStride (" ^ Int.toString byteStride ^ ") must be a multiple of 4 in [4, 256]")
    else if version <> 0 andalso version <> 1 then
      MeshError.fail (MeshError.Unsupported, "MESHOPT_VTX_VERSION",
        "unsupported meshopt vertex version " ^ Int.toString version)
    else
      let
        val _ = checkInputExact (count, byteStride, bytes)
      in
        if count = 0 then Word8Vector.fromList []
        else
          let
            val buf = ByteBuf.new (count * byteStride + 64)
            val () = ByteBuf.pushByte (buf, Word8.orb (kVertexHeader, Word8.fromInt version))
            val first = Word8Array.tabulate (byteStride, fn k => Word8Vector.sub (bytes, k))
            val last = Word8Array.tabulate (byteStride, fn k => Word8Array.sub (first, k))
            val blockSize = getVertexBlockSize byteStride
            val colsDelta = Array.tabulate (byteStride, fn _ => Word8Array.array (blockSize, 0w0))
            val colsXor = Array.tabulate (byteStride, fn _ => Word8Array.array (blockSize, 0w0))
            val chanCount = byteStride div 4
            val modes = Array.array (chanCount, 0)
            fun encodeBlocks vertOff =
              if vertOff >= count then ()
              else
                let
                  val n = Int.min (blockSize, count - vertOff)
                  val nAligned = ((n + kByteGroupSize - 1) div kByteGroupSize) * kByteGroupSize
                  fun clearTail k =
                    if k >= byteStride then ()
                    else
                      let
                        val cd = Array.sub (colsDelta, k)
                        val cx = Array.sub (colsXor, k)
                        fun z i =
                          if i >= nAligned then ()
                          else (Word8Array.update (cd, i, 0w0); Word8Array.update (cx, i, 0w0); z (i + 1))
                      in
                        z n;
                        clearTail (k + 1)
                      end
                  val () = clearTail 0
                  fun fillCols i =
                    if i >= n then ()
                    else
                      let
                        val inBase = (vertOff + i) * byteStride
                        fun fillByte k =
                          if k >= byteStride then ()
                          else
                            let
                              val cur = Word8Vector.sub (bytes, inBase + k)
                              val prev = Word8Array.sub (last, k)
                              val d = Word8.toInt cur - Word8.toInt prev
                              val zz = zigzag8 d
                              val xr = Word8.xorb (cur, prev)
                            in
                              Word8Array.update (Array.sub (colsDelta, k), i, zz);
                              Word8Array.update (Array.sub (colsXor, k), i, xr);
                              Word8Array.update (last, k, cur);
                              fillByte (k + 1)
                            end
                      in
                        fillByte 0;
                        fillCols (i + 1)
                      end
                  val () = fillCols 0
                  fun scoreCol (colArr : Word8Array.array) : int =
                    let
                      val groups = nAligned div kByteGroupSize
                      fun sumG (g, acc) =
                        if g >= groups then acc
                        else
                          let
                            val base = g * kByteGroupSize
                            fun mx (i, m) =
                              if i >= 16 then m
                              else
                                let val v = Word8.toInt (Word8Array.sub (colArr, base + i))
                                in mx (i + 1, if v > m then v else m) end
                            val m = mx (0, 0)
                            val cost = if m = 0 then 0 else if m < 4 then 4 else if m < 16 then 8 else 16
                          in
                            sumG (g + 1, acc + cost)
                          end
                    in
                      sumG (0, 0)
                    end
                  val () =
                    if version = 1 then
                      let
                        fun pickModes j =
                          if j >= chanCount then ()
                          else
                            let
                              val k0 = j * 4
                              val dScore =
                                scoreCol (Array.sub (colsDelta, k0))
                                + scoreCol (Array.sub (colsDelta, k0 + 1))
                                + scoreCol (Array.sub (colsDelta, k0 + 2))
                                + scoreCol (Array.sub (colsDelta, k0 + 3))
                              val xScore =
                                scoreCol (Array.sub (colsXor, k0))
                                + scoreCol (Array.sub (colsXor, k0 + 1))
                                + scoreCol (Array.sub (colsXor, k0 + 2))
                                + scoreCol (Array.sub (colsXor, k0 + 3))
                              val m = if xScore < dScore then 1 else 0
                            in
                              Array.update (modes, j, m);
                              ByteBuf.pushIntByte (buf, m);
                              pickModes (j + 1)
                            end
                      in
                        pickModes 0
                      end
                    else
                      let
                        fun zeroModes j =
                          if j >= chanCount then ()
                          else (Array.update (modes, j, 0); zeroModes (j + 1))
                      in
                        zeroModes 0
                      end
                  fun writeCols k =
                    if k >= byteStride then ()
                    else
                      let
                        val m = Array.sub (modes, k div 4)
                        val col = if m = 1 then Array.sub (colsXor, k) else Array.sub (colsDelta, k)
                      in
                        encodeBytesColumn (buf, col, nAligned);
                        writeCols (k + 1)
                      end
                in
                  writeCols 0;
                  encodeBlocks (vertOff + n)
                end
            val () = encodeBlocks 0
            fun writeTail k =
              if k >= byteStride then ()
              else (ByteBuf.pushByte (buf, Word8Array.sub (first, k)); writeTail (k + 1))
            val () = writeTail 0
          in
            ByteBuf.toVector buf
          end
      end

  (* ---- ModeTriangles (Edge-FIFO + Vertex-FIFO Index Buffer Codec) ---- *)

  fun decodeTriangles (limits : MeshIoLimits.limits, indexCount : int, indexSize : int,
                       bytes : Word8Vector.vector) : Word8Vector.vector =
    if indexSize <> 2 andalso indexSize <> 4 then
      failFmt ("MESHOPT_IDX_SIZE", "indexSize must be 2 or 4")
    else if indexCount mod 3 <> 0 then
      failFmt ("MESHOPT_IDX_MOD3", "ModeTriangles count must be a multiple of 3")
    else
      let
        val totalOut = checkOutputSize (limits, indexCount, indexSize)
      in
        if indexCount = 0 then
          if Word8Vector.length bytes = 0 then Word8Vector.fromList []
          else failComp ("MESHOPT_EMPTY_NONEMPTY", "expected empty buffer for 0 indices")
        else
          let
            val triCount = indexCount div 3
            val len = Word8Vector.length bytes
          in
            if len < 1 + triCount then
              failComp ("MESHOPT_TRI_TRUNCATED", "meshopt index buffer shorter than header + codes")
            else
              let
                val header = Word8Vector.sub (bytes, 0)
                val tag = Word8.andb (header, 0wxF0)
                val version = Word8.toInt (Word8.andb (header, 0wx0F))
              in
                if tag <> kIndexHeader then
                  failComp ("MESHOPT_TRI_MAGIC", "invalid meshopt index buffer header")
                else if version > 1 then
                  MeshError.fail (MeshError.Unsupported, "MESHOPT_TRI_VERSION",
                    "unsupported meshopt index version " ^ Int.toString version)
                else
                  let
                    val out = Word8Array.array (totalOut, 0w0)
                    val edgeA = Array.array (16, 0)
                    val edgeB = Array.array (16, 0)
                    val edgeOff = ref 0
                    val vertFifo = Array.array (16, 0)
                    val vertOff = ref 0
                    val nextVert = ref 0
                    val lastIdx = ref (0 : Int32.int)
                    val dataPos = ref (1 + triCount)

                    fun pushEdge (a, b) =
                      let val i = !edgeOff
                      in
                        Array.update (edgeA, i, a);
                        Array.update (edgeB, i, b);
                        edgeOff := (i + 1) mod 16
                      end

                    fun pushVert v =
                      let val i = !vertOff
                      in
                        Array.update (vertFifo, i, v);
                        vertOff := (i + 1) mod 16
                      end

                    fun decodeIndex () =
                      let
                        val (v, p') = readVByte (bytes, !dataPos, len)
                        val () = dataPos := p'
                        val d = unzigzag32 v
                        val res =
                          Int32.+ (!lastIdx, d)
                          handle Overflow =>
                            failComp ("MESHOPT_IDX_OVERFLOW", "vertex index delta overflow")
                        val () = lastIdx := res
                        val r =
                          Int32.toInt res
                          handle Overflow =>
                            failComp ("MESHOPT_IDX_OVERFLOW", "vertex index out of range")
                      in
                        if r < 0 then
                          failComp ("MESHOPT_NEG_INDEX", "negative decoded vertex index")
                        else
                          r
                      end

                    fun decodeVert code4 =
                      if code4 = 0 then
                        let val v = !nextVert
                        in nextVert := v + 1; pushVert v; v end
                      else if code4 < 15 then
                        let val idx = (!vertOff - code4 + 16) mod 16
                        in Array.sub (vertFifo, idx) end
                      else
                        let val v = decodeIndex ()
                        in pushVert v; v end

                    fun writeOut (slot, v) =
                      let
                        val off = slot * indexSize
                      in
                        if indexSize = 2 then
                          if v < 0 orelse v > 65535 then
                            failComp ("MESHOPT_IDX_RANGE16", "16-bit index overflow")
                          else
                            Binary.setU16LE (out, off, v)
                        else
                          Binary.setU32LE (out, off, Word32.fromInt v)
                      end

                    fun loop t =
                      if t >= triCount then
                        if !dataPos <> len then
                          failComp ("MESHOPT_TRI_TRAILING", "trailing bytes in meshopt index stream")
                        else ()
                      else
                        let
                          val code = Word8.toInt (Word8Vector.sub (bytes, 1 + t))
                          val fec = code div 16
                          val low = code mod 16
                          val (a, b, c) =
                            if fec < 15 then
                              let
                                val ei = (!edgeOff - 1 - fec + 32) mod 16
                                val va = Array.sub (edgeA, ei)
                                val vb = Array.sub (edgeB, ei)
                                val vc = decodeVert low
                              in
                                (va, vb, vc)
                              end
                            else
                              let
                                val p = !dataPos
                                val () =
                                  if p >= len then
                                    failComp ("MESHOPT_TRI_AUX_EOF", "truncated codeaux byte")
                                  else ()
                                val aux = Word8.toInt (Word8Vector.sub (bytes, p))
                                val () = dataPos := p + 1
                                val va = decodeVert low
                                val vb = decodeVert (aux div 16)
                                val vc = decodeVert (aux mod 16)
                              in
                                (va, vb, vc)
                              end
                        in
                          writeOut (t * 3, a);
                          writeOut (t * 3 + 1, b);
                          writeOut (t * 3 + 2, c);
                          pushEdge (c, b);
                          pushEdge (a, c);
                          loop (t + 1)
                        end
                    val () = loop 0
                  in
                    Word8Array.vector out
                  end
              end
          end
      end

  fun encodeTriangles (indexCount : int, indexSize : int, version : int,
                       bytes : Word8Vector.vector) : Word8Vector.vector =
    if indexSize <> 2 andalso indexSize <> 4 then
      failFmt ("MESHOPT_IDX_SIZE", "indexSize must be 2 or 4")
    else if indexCount mod 3 <> 0 then
      failFmt ("MESHOPT_IDX_MOD3", "ModeTriangles count must be a multiple of 3")
    else if version <> 0 andalso version <> 1 then
      MeshError.fail (MeshError.Unsupported, "MESHOPT_TRI_VERSION",
        "unsupported meshopt index version " ^ Int.toString version)
    else
      let
        val _ = checkInputExact (indexCount, indexSize, bytes)
      in
        if indexCount = 0 then Word8Vector.fromList []
        else
          let
            val triCount = indexCount div 3
            val codes = Word8Array.array (triCount, 0w0)
            val dataBuf = ByteBuf.new (indexCount * 2 + 16)
            val edgeA = Array.array (16, ~1)
            val edgeB = Array.array (16, ~1)
            val edgeOff = ref 0
            val vertFifo = Array.array (16, ~1)
            val vertOff = ref 0
            val nextVert = ref 0
            val lastIdx = ref (0 : Int32.int)

            fun readIdx slot =
              let val off = slot * indexSize
              in
                if indexSize = 2 then Binary.getU16LE (bytes, off)
                else Word32.toInt (Binary.getU32LE (bytes, off))
              end

            fun pushEdge (a, b) =
              let val i = !edgeOff
              in
                Array.update (edgeA, i, a);
                Array.update (edgeB, i, b);
                edgeOff := (i + 1) mod 16
              end

            fun pushVert v =
              let val i = !vertOff
              in
                Array.update (vertFifo, i, v);
                vertOff := (i + 1) mod 16
              end

            fun findEdge (a, b) =
              let
                fun search k =
                  if k >= 15 then ~1
                  else
                    let val ei = (!edgeOff - 1 - k + 32) mod 16
                    in
                      if Array.sub (edgeA, ei) = a andalso Array.sub (edgeB, ei) = b then k
                      else search (k + 1)
                    end
              in
                search 0
              end

            fun findVert v =
              let
                fun search k =
                  if k > 14 then ~1
                  else
                    let val vi = (!vertOff - k + 16) mod 16
                    in
                      if Array.sub (vertFifo, vi) = v then k
                      else search (k + 1)
                    end
              in
                search 1
              end

            fun encodeVert v =
              if v = !nextVert then
                (nextVert := v + 1; pushVert v; 0)
              else
                let val k = findVert v
                in
                  if k >= 1 then k
                  else
                    let
                      val d = Int32.- (Int32.fromInt v, !lastIdx)
                      val () = lastIdx := Int32.fromInt v
                      val () = pushVByte (dataBuf, zigzag32 d)
                      val () = pushVert v
                    in
                      15
                    end
                end

            fun loop t =
              if t >= triCount then ()
              else
                let
                  val i0 = readIdx (t * 3)
                  val i1 = readIdx (t * 3 + 1)
                  val i2 = readIdx (t * 3 + 2)
                  val f0 = findEdge (i0, i1)
                  val f1 = findEdge (i1, i2)
                  val f2 = findEdge (i2, i0)
                  val (fec, a, b, c) =
                    if f0 >= 0 then (f0, i0, i1, i2)
                    else if f1 >= 0 then (f1, i1, i2, i0)
                    else if f2 >= 0 then (f2, i2, i0, i1)
                    else (15, i0, i1, i2)
                in
                  if fec < 15 then
                    let
                      val cf = encodeVert c
                    in
                      Word8Array.update (codes, t, Word8.fromInt (fec * 16 + cf))
                    end
                  else
                    let
                      val (ra, rb, rc) =
                        if i0 = !nextVert then (i0, i1, i2)
                        else if i1 = !nextVert then (i1, i2, i0)
                        else if i2 = !nextVert then (i2, i0, i1)
                        else (i0, i1, i2)
                      val fea = encodeVert ra
                      val feb = encodeVert rb
                      val fec2 = encodeVert rc
                    in
                      Word8Array.update (codes, t, Word8.fromInt (15 * 16 + fea));
                      (* Note: codeaux precedes the VByte deltas in the stream; wait - *)
                      (* Wait: in decodeTriangles, codeaux is read BEFORE encodeVert(ra/rb/rc) reads VBytes! *)
                      ()
                    end;
                  loop (t + 1)
                end

            (* Re-implement loop cleanly so codeaux is written BEFORE ra/rb/rc VBytes *)
            val () = ByteBuf.clear dataBuf
            val () = Array.modify (fn _ => ~1) edgeA
            val () = Array.modify (fn _ => ~1) edgeB
            val () = edgeOff := 0
            val () = Array.modify (fn _ => ~1) vertFifo
            val () = vertOff := 0
            val () = nextVert := 0
            val () = lastIdx := 0

            fun encodeVertPlan v =
              if v = !nextVert then
                (nextVert := v + 1; pushVert v; (0, NONE))
              else
                let val k = findVert v
                in
                  if k >= 1 then (k, NONE)
                  else
                    let
                      val d = Int32.- (Int32.fromInt v, !lastIdx)
                      val () = lastIdx := Int32.fromInt v
                      val () = pushVert v
                    in
                      (15, SOME (zigzag32 d))
                    end
                end

            fun pushOptVByte NONE = ()
              | pushOptVByte (SOME w) = pushVByte (dataBuf, w)

            fun encodeLoop t =
              if t >= triCount then ()
              else
                let
                  val i0 = readIdx (t * 3)
                  val i1 = readIdx (t * 3 + 1)
                  val i2 = readIdx (t * 3 + 2)
                  val f0 = findEdge (i0, i1)
                  val f1 = findEdge (i1, i2)
                  val f2 = findEdge (i2, i0)
                  val (fec, a, b, c) =
                    if f0 >= 0 then (f0, i0, i1, i2)
                    else if f1 >= 0 then (f1, i1, i2, i0)
                    else if f2 >= 0 then (f2, i2, i0, i1)
                    else (15, i0, i1, i2)
                  val (outA, outB, outC) =
                    if fec < 15 then
                      let
                        val (cf, dOpt) = encodeVertPlan c
                      in
                        Word8Array.update (codes, t, Word8.fromInt (fec * 16 + cf));
                        pushOptVByte dOpt;
                        (a, b, c)
                      end
                    else
                      let
                        val (ra, rb, rc) =
                          if i0 = !nextVert then (i0, i1, i2)
                          else if i1 = !nextVert then (i1, i2, i0)
                          else if i2 = !nextVert then (i2, i0, i1)
                          else (i0, i1, i2)
                        val (fea, daOpt) = encodeVertPlan ra
                        val (feb, dbOpt) = encodeVertPlan rb
                        val (fec2, dcOpt) = encodeVertPlan rc
                      in
                        Word8Array.update (codes, t, Word8.fromInt (15 * 16 + fea));
                        ByteBuf.pushIntByte (dataBuf, feb * 16 + fec2);
                        pushOptVByte daOpt;
                        pushOptVByte dbOpt;
                        pushOptVByte dcOpt;
                        (ra, rb, rc)
                      end
                in
                  pushEdge (outC, outB);
                  pushEdge (outA, outC);
                  encodeLoop (t + 1)
                end
            val () = encodeLoop 0
            val outBuf = ByteBuf.new (1 + triCount + ByteBuf.length dataBuf)
          in
            ByteBuf.pushByte (outBuf, Word8.orb (kIndexHeader, Word8.fromInt version));
            ByteBuf.pushBytes (outBuf, Word8Array.vector codes);
            ByteBuf.pushBytes (outBuf, ByteBuf.toVector dataBuf);
            ByteBuf.toVector outBuf
          end
      end

  (* ---- ModeIndices (Index Sequence Codec) ---- *)

  fun decodeIndices (limits : MeshIoLimits.limits, count : int, indexSize : int,
                     bytes : Word8Vector.vector) : Word8Vector.vector =
    if indexSize <> 2 andalso indexSize <> 4 then
      failFmt ("MESHOPT_SEQ_SIZE", "indexSize must be 2 or 4")
    else
      let
        val totalOut = checkOutputSize (limits, count, indexSize)
      in
        if count = 0 then
          if Word8Vector.length bytes = 0 then Word8Vector.fromList []
          else failComp ("MESHOPT_EMPTY_NONEMPTY", "expected empty buffer for 0 indices")
        else if Word8Vector.length bytes < 1 then
          failComp ("MESHOPT_SEQ_TRUNCATED", "meshopt index sequence missing header")
        else
          let
            val header = Word8Vector.sub (bytes, 0)
            val tag = Word8.andb (header, 0wxF0)
            val version = Word8.toInt (Word8.andb (header, 0wx0F))
          in
            if tag <> kSequenceHeader then
              failComp ("MESHOPT_SEQ_MAGIC", "invalid meshopt index sequence header")
            else if version > 1 then
              MeshError.fail (MeshError.Unsupported, "MESHOPT_SEQ_VERSION",
                "unsupported meshopt sequence version " ^ Int.toString version)
            else
              let
                val len = Word8Vector.length bytes
                val out = Word8Array.array (totalOut, 0w0)
                fun loop (i, pos, last0 : Int32.int, last1 : Int32.int) =
                  if i >= count then
                    if pos <> len then
                      failComp ("MESHOPT_SEQ_TRAILING", "trailing bytes in meshopt sequence stream")
                    else ()
                  else
                    let
                      val (v, pos') = readVByte (bytes, pos, len)
                      val slot = Word32.toInt (Word32.andb (v, 0w1))
                      val d = unzigzag32 (Word32.>> (v, 0w1))
                      val base = if slot = 0 then last0 else last1
                      val r =
                        Int32.+ (base, d)
                        handle Overflow =>
                          failComp ("MESHOPT_SEQ_OVERFLOW", "sequence index delta overflow")
                      val rInt =
                        Int32.toInt r
                        handle Overflow =>
                          failComp ("MESHOPT_SEQ_OVERFLOW", "sequence index out of range")
                      val off = i * indexSize
                      val () =
                        if rInt < 0 then
                          failComp ("MESHOPT_SEQ_NEG", "negative index in sequence")
                        else if indexSize = 2 then
                          if rInt > 65535 then
                            failComp ("MESHOPT_SEQ_RANGE16", "16-bit sequence index overflow")
                          else
                            Binary.setU16LE (out, off, rInt)
                        else
                          Binary.setU32LE (out, off, Binary.int32ToWord32 r)
                    in
                      loop (i + 1, pos', r, last0)
                    end
                val () = loop (0, 1, 0, 0)
              in
                Word8Array.vector out
              end
          end
      end

  fun encodeIndices (count : int, indexSize : int, version : int,
                     bytes : Word8Vector.vector) : Word8Vector.vector =
    if indexSize <> 2 andalso indexSize <> 4 then
      failFmt ("MESHOPT_SEQ_SIZE", "indexSize must be 2 or 4")
    else if version <> 0 andalso version <> 1 then
      MeshError.fail (MeshError.Unsupported, "MESHOPT_SEQ_VERSION",
        "unsupported meshopt sequence version " ^ Int.toString version)
    else
      let
        val _ = checkInputExact (count, indexSize, bytes)
      in
        if count = 0 then Word8Vector.fromList []
        else
          let
            val buf = ByteBuf.new (count * 2 + 8)
            val () = ByteBuf.pushByte (buf, Word8.orb (kSequenceHeader, Word8.fromInt version))
            fun readIdx i =
              let val off = i * indexSize
              in
                if indexSize = 2 then Int32.fromInt (Binary.getU16LE (bytes, off))
                else Binary.word32ToInt32 (Binary.getU32LE (bytes, off))
              end
            fun abs32 (x : Int32.int) = if x < 0 then Int32.~ x else x
            fun loop (i, last0, last1) =
              if i >= count then ()
              else
                let
                  val r = readIdx i
                  val d0 = Int32.- (r, last0)
                  val d1 = Int32.- (r, last1)
                  val (slot, d) =
                    if abs32 d0 <= abs32 d1 then (0w0 : Word32.word, d0) else (0w1 : Word32.word, d1)
                  val v = Word32.orb (Word32.<< (zigzag32 d, 0w1), slot)
                in
                  pushVByte (buf, v);
                  loop (i + 1, r, last0)
                end
            val () = loop (0, 0, 0)
          in
            ByteBuf.toVector buf
          end
      end

  (* ---- Public entrypoints ---- *)

  fun decodeBuffer {limits, count, byteStride, mode, filter} bytes =
    let
      val raw =
        case mode of
          ModeAttributes => decodeVertices (limits, count, byteStride, bytes)
        | ModeTriangles => decodeTriangles (limits, count, byteStride, bytes)
        | ModeIndices => decodeIndices (limits, count, byteStride, bytes)
    in
      case filter of
        FilterNone => raw
      | _ => unapplyFilter {filter = filter, count = count, byteStride = byteStride} raw
    end

  fun encodeBuffer {count, byteStride, mode, filter, version} bytes =
    let
      val filtered =
        case filter of
          FilterNone => (ignore (checkInputExact (count, byteStride, bytes)); bytes)
        | _ => applyFilter {filter = filter, count = count, byteStride = byteStride} bytes
    in
      case mode of
        ModeAttributes => encodeVertices (count, byteStride, version, filtered)
      | ModeTriangles => encodeTriangles (count, byteStride, version, filtered)
      | ModeIndices => encodeIndices (count, byteStride, version, filtered)
    end

  fun decodeVertexBuffer {limits, count, byteStride} bytes =
    decodeBuffer {
      limits = limits,
      count = count,
      byteStride = byteStride,
      mode = ModeAttributes,
      filter = FilterNone
    } bytes

  fun encodeVertexBuffer {count, byteStride} bytes =
    encodeBuffer {
      count = count,
      byteStride = byteStride,
      mode = ModeAttributes,
      filter = FilterNone,
      version = 0
    } bytes

  fun decodeIndexBuffer {limits, indexCount, indexSize} bytes =
    decodeBuffer {
      limits = limits,
      count = indexCount,
      byteStride = indexSize,
      mode = ModeTriangles,
      filter = FilterNone
    } bytes

  fun encodeIndexBuffer {indexCount, indexSize} bytes =
    encodeBuffer {
      count = indexCount,
      byteStride = indexSize,
      mode = ModeTriangles,
      filter = FilterNone,
      version = 0
    } bytes
end
