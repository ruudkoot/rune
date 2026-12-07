(* Packed binary sample codecs (8-bit, little-endian 16-bit, IEEE-754 binary32
   and binary64 at arbitrary byte offsets), exact 8/16-bit scaling, clamping,
   palette nearest-entry search, and strided row blitting. *)
structure ImagePack =
struct
  val maxIntVal : int =
    case Int.maxInt of
      SOME m => m
    | NONE => 1073741823

  (* ---- Numeric clamping and quantization ---- *)

  fun clampInt (lo : int, hi : int, n : int) : int =
    if n < lo then lo else if n > hi then hi else n

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun finiteOr0 (x : real) : real =
    if Real.isFinite x then x else 0.0

  fun f64ToU8Int (x : real) : int =
    let
      val v = clamp01 x
      val n = Real.floor (v * 255.0 + 0.5)
    in
      clampInt (0, 255, n)
    end

  fun f64ToU8 (x : real) : Word8.word =
    Word8.fromInt (f64ToU8Int x)

  fun f64ToU16Int (x : real) : int =
    let
      val v = clamp01 x
      val n = Real.floor (v * 65535.0 + 0.5)
    in
      clampInt (0, 65535, n)
    end

  (* Exact unbiased 8-bit <-> 16-bit scaling:
     u8ToU16 v = v * 257
     u16ToU8 v = (v * 255 + 32895) >> 16
     Agrees with floor(v / 257.0 + 0.5) for all 65,536 values 0..65535. *)
  fun u8ToU16Int (v : int) : int =
    v * 257

  fun u16ToU8Int (v : int) : int =
    Word.toInt (Word.>> (Word.fromInt (v * 255 + 32895), 0w16))

  fun u16ToU8 (v : int) : Word8.word =
    Word8.fromInt (u16ToU8Int v)

  (* ---- Little-endian 16-bit readers and writers ---- *)

  fun u8Vec (v : Word8Vector.vector, off : int) : int =
    Word8.toInt (Word8Vector.sub (v, off))

  fun u8Arr (a : Word8Array.array, off : int) : int =
    Word8.toInt (Word8Array.sub (a, off))

  fun readU16LeVec (v : Word8Vector.vector, off : int) : int =
    u8Vec (v, off) + u8Vec (v, off + 1) * 256

  fun readU16LeArr (a : Word8Array.array, off : int) : int =
    u8Arr (a, off) + u8Arr (a, off + 1) * 256

  fun writeU16LeArr (a : Word8Array.array, off : int, n : int) : unit =
    let
      val c = clampInt (0, 65535, n)
    in
      Word8Array.update (a, off, Word8.fromInt (c mod 256));
      Word8Array.update (a, off + 1, Word8.fromInt (c div 256))
    end

  (* ---- IEEE-754 binary32 little-endian readers and writers ---- *)

  fun readF32LeVec (v : Word8Vector.vector, off : int) : real =
    if off mod 4 = 0 then
      Real32.toLarge (PackReal32Little.subVec (v, off div 4))
    else
      let
        val tmp = Word8Vector.tabulate (4, fn k => Word8Vector.sub (v, off + k))
      in
        Real32.toLarge (PackReal32Little.fromBytes tmp)
      end

  fun readF32LeArr (a : Word8Array.array, off : int) : real =
    if off mod 4 = 0 then
      Real32.toLarge (PackReal32Little.subArr (a, off div 4))
    else
      let
        val tmp = Word8Vector.tabulate (4, fn k => Word8Array.sub (a, off + k))
      in
        Real32.toLarge (PackReal32Little.fromBytes tmp)
      end

  fun writeF32LeArr (a : Word8Array.array, off : int, x : real) : unit =
    let
      val r32 = Real32.fromLarge IEEEReal.TO_NEAREST x
    in
      if off mod 4 = 0 then
        PackReal32Little.update (a, off div 4, r32)
      else
        let
          val b = PackReal32Little.toBytes r32
        in
          Word8Array.update (a, off, Word8Vector.sub (b, 0));
          Word8Array.update (a, off + 1, Word8Vector.sub (b, 1));
          Word8Array.update (a, off + 2, Word8Vector.sub (b, 2));
          Word8Array.update (a, off + 3, Word8Vector.sub (b, 3))
        end
    end

  (* ---- IEEE-754 binary64 little-endian readers and writers ---- *)

  fun readF64LeVec (v : Word8Vector.vector, off : int) : real =
    if off mod 8 = 0 then
      PackReal64Little.subVec (v, off div 8)
    else
      let
        val tmp = Word8Vector.tabulate (8, fn k => Word8Vector.sub (v, off + k))
      in
        PackReal64Little.fromBytes tmp
      end

  fun readF64LeArr (a : Word8Array.array, off : int) : real =
    if off mod 8 = 0 then
      PackReal64Little.subArr (a, off div 8)
    else
      let
        val tmp = Word8Vector.tabulate (8, fn k => Word8Array.sub (a, off + k))
      in
        PackReal64Little.fromBytes tmp
      end

  fun writeF64LeArr (a : Word8Array.array, off : int, x : real) : unit =
    if off mod 8 = 0 then
      PackReal64Little.update (a, off div 8, x)
    else
      let
        val b = PackReal64Little.toBytes x
        fun go k =
          if k >= 8 then ()
          else (Word8Array.update (a, off + k, Word8Vector.sub (b, k)); go (k + 1))
      in
        go 0
      end

  (* ---- Naive device CMYK <-> RGB helpers for getRgba8 / setRgba8 ---- *)

  fun cmyk8ToRgba8 (c : int, m : int, y : int, k : int)
      : Word8.word * Word8.word * Word8.word * Word8.word =
    let
      val nk = 255 - k
      val r = ((255 - c) * nk + 127) div 255
      val g = ((255 - m) * nk + 127) div 255
      val b = ((255 - y) * nk + 127) div 255
    in
      (Word8.fromInt r, Word8.fromInt g, Word8.fromInt b, 0w255)
    end

  fun rgb8ToCmyk8 (r : int, g : int, b : int) : int * int * int * int =
    let
      val mx = Int.max (r, Int.max (g, b))
    in
      if mx = 0 then (0, 0, 0, 255)
      else
        let
          val k = 255 - mx
          val c = ((mx - r) * 255 + (mx div 2)) div mx
          val m = ((mx - g) * 255 + (mx div 2)) div mx
          val y = ((mx - b) * 255 + (mx div 2)) div mx
        in
          (clampInt (0, 255, c), clampInt (0, 255, m), clampInt (0, 255, y), k)
        end
    end

  (* ---- Palette lookup and nearest-color search ---- *)

  fun paletteEntry (pal : Word8Vector.vector, idx : int)
      : Word8.word * Word8.word * Word8.word * Word8.word =
    let
      val base = idx * 4
    in
      if base >= 0 andalso base + 3 < Word8Vector.length pal then
        (Word8Vector.sub (pal, base),
         Word8Vector.sub (pal, base + 1),
         Word8Vector.sub (pal, base + 2),
         Word8Vector.sub (pal, base + 3))
      else
        (0w0, 0w0, 0w0, 0w0)
    end

  fun nearestPaletteIndex (pal : Word8Vector.vector,
                           r : int, g : int, b : int, a : int) : Word8.word =
    let
      val n = Word8Vector.length pal div 4
      fun loop (i, bestIdx, bestDist) =
        if i >= n then Word8.fromInt bestIdx
        else
          let
            val base = i * 4
            val dr = r - Word8.toInt (Word8Vector.sub (pal, base))
            val dg = g - Word8.toInt (Word8Vector.sub (pal, base + 1))
            val db = b - Word8.toInt (Word8Vector.sub (pal, base + 2))
            val da = a - Word8.toInt (Word8Vector.sub (pal, base + 3))
            val d = dr * dr + dg * dg + db * db + da * da
          in
            if d = 0 then Word8.fromInt i
            else if d < bestDist then loop (i + 1, i, d)
            else loop (i + 1, bestIdx, bestDist)
          end
    in
      loop (0, 0, 1000000000)
    end

  (* ---- Byte-block helpers ---- *)

  fun copyPixelBytes (src : Word8Vector.vector, sOff : int,
                      dst : Word8Array.array, dOff : int,
                      bpp : int) : unit =
    case bpp of
      1 => Word8Array.update (dst, dOff, Word8Vector.sub (src, sOff))
    | 2 =>
        (Word8Array.update (dst, dOff, Word8Vector.sub (src, sOff));
         Word8Array.update (dst, dOff + 1, Word8Vector.sub (src, sOff + 1)))
    | 3 =>
        (Word8Array.update (dst, dOff, Word8Vector.sub (src, sOff));
         Word8Array.update (dst, dOff + 1, Word8Vector.sub (src, sOff + 1));
         Word8Array.update (dst, dOff + 2, Word8Vector.sub (src, sOff + 2)))
    | 4 =>
        (Word8Array.update (dst, dOff, Word8Vector.sub (src, sOff));
         Word8Array.update (dst, dOff + 1, Word8Vector.sub (src, sOff + 1));
         Word8Array.update (dst, dOff + 2, Word8Vector.sub (src, sOff + 2));
         Word8Array.update (dst, dOff + 3, Word8Vector.sub (src, sOff + 3)))
    | _ =>
        let
          fun go k =
            if k >= bpp then ()
            else (Word8Array.update (dst, dOff + k, Word8Vector.sub (src, sOff + k));
                  go (k + 1))
        in
          go 0
        end

  fun copyStridedRows {
        src : Word8Vector.vector,
        srcOff : int,
        srcPitch : int,
        dst : Word8Array.array,
        dstOff : int,
        dstPitch : int,
        rowBytes : int,
        height : int
      } : unit =
    let
      fun loop y =
        if y >= height then ()
        else
          let
            val sl = Word8VectorSlice.slice (src, srcOff + y * srcPitch, SOME rowBytes)
          in
            Word8ArraySlice.copyVec {src = sl, dst = dst, di = dstOff + y * dstPitch};
            loop (y + 1)
          end
    in
      loop 0
    end

  fun vecEqual (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val na = Word8Vector.length a
    in
      na = Word8Vector.length b andalso
      let
        fun go i =
          i >= na orelse
          (Word8Vector.sub (a, i) = Word8Vector.sub (b, i) andalso go (i + 1))
      in
        go 0
      end
    end

  (* Overflow-safe check that width > 0, height > 0, and width * bpp fits in int. *)
  fun safeRowBytes (w : int, h : int, bpp : int) : int option =
    if w <= 0 orelse h <= 0 orelse bpp <= 0 then NONE
    else if w > maxIntVal div bpp then NONE
    else SOME (w * bpp)

  (* Overflow-safe check that offset + (height - 1) * pitch + rowBytes <= byteLen. *)
  fun validStridedBounds {
        height : int,
        rowBytes : int,
        offset : int,
        pitch : int,
        byteLen : int
      } : bool =
    if offset < 0 orelse offset > byteLen then false
    else
      let
        val avail = byteLen - offset
      in
        if avail < rowBytes then false
        else if height <= 1 then true
        else (height - 1) <= (avail - rowBytes) div pitch
      end

  (* Overflow-safe check that height * rowBytes fits in int and returns it. *)
  fun safeCompactBytes (height : int, rowBytes : int) : int option =
    if height <= 0 orelse rowBytes <= 0 then NONE
    else if height > maxIntVal div rowBytes then NONE
    else SOME (height * rowBytes)
end
