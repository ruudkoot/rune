(* Big-endian ICC binary codecs, fixed-point arithmetic, tag metadata decoders,
   and CIE D50 / Lab / Bradford linear algebra helpers. *)
structure IccBin =
struct
  type xyz = {x : real, y : real, z : real}
  type cicp_info = {primaries : int, transfer : int, matrix : int, fullRange : bool}

  (* ---- Numeric helpers ---- *)

  fun finiteOr0 (x : real) : real =
    if Real.isFinite x then x else 0.0

  fun clamp01 (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x <= 0.0 then 0.0
    else if x >= 1.0 then 1.0
    else x

  fun clampRange (lo : real, hi : real, x : real) : real =
    if not (Real.isFinite x) then lo
    else if x <= lo then lo
    else if x >= hi then hi
    else x

  (* ---- Big-endian readers (via lib/binary) ---- *)

  fun u8 (v : Word8Vector.vector, off : int) : int =
    Binary.getU8 (v, off)

  fun u16 (v : Word8Vector.vector, off : int) : int =
    Binary.getU16BE (v, off)

  fun u32w (v : Word8Vector.vector, off : int) : Word32.word =
    Binary.getU32BE (v, off)

  (* Safe unsigned 32-bit to int conversion (portable to 31-bit SML Int). *)
  fun u32IntOpt (v : Word8Vector.vector, off : int) : int option =
    Binary.u32ToInt (Binary.getU32BE (v, off))

  (* Exact s15Fixed16Number decoded without 31-bit integer overflow. *)
  fun s15Fixed16 (v : Word8Vector.vector, off : int) : real =
    Real.fromInt (Binary.getI16BE (v, off))
    + Real.fromInt (Binary.getU16BE (v, off + 2)) / 65536.0

  fun u16Fixed16 (v : Word8Vector.vector, off : int) : real =
    Real.fromInt (Binary.getU16BE (v, off))
    + Real.fromInt (Binary.getU16BE (v, off + 2)) / 65536.0

  fun u8Fixed8 (v : Word8Vector.vector, off : int) : real =
    Real.fromInt (Binary.getU16BE (v, off)) / 256.0

  fun fourCC (v : Word8Vector.vector, off : int) : string =
    CharVector.tabulate (4, fn i => Char.chr (Binary.getU8 (v, off + i)))

  fun sliceBytes (v : Word8Vector.vector, off : int, len : int) : Word8Vector.vector =
    Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME len))

  (* ---- ICC.1:2022-05 section 7.2.18 MD5 Profile ID (via lib/digest) ---- *)

  val zero4 : Word8Vector.vector = Word8Vector.tabulate (4, fn _ => 0w0)
  val zero16 : Word8Vector.vector = Word8Vector.tabulate (16, fn _ => 0w0)

  fun computeProfileId (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
    in
      if n >= 100 then
        let
          val c0 = Md5.updateSlice (Md5.empty, Word8VectorSlice.slice (v, 0, SOME 44))
          val c1 = Md5.updateBytes (c0, zero4)
          val c2 = Md5.updateSlice (c1, Word8VectorSlice.slice (v, 48, SOME 16))
          val c3 = Md5.updateBytes (c2, zero4)
          val c4 = Md5.updateSlice (c3, Word8VectorSlice.slice (v, 68, SOME 16))
          val c5 = Md5.updateBytes (c4, zero16)
          val c6 = Md5.updateSlice (c5, Word8VectorSlice.slice (v, 100, NONE))
        in
          Md5.finishBytes c6
        end
      else
        Md5.digestBytes (Word8Vector.tabulate (n, fn i =>
          if (i >= 44 andalso i < 48)
             orelse (i >= 64 andalso i < 68)
             orelse (i >= 84 andalso i < 100)
          then 0w0
          else Word8Vector.sub (v, i)))
    end

  (* ---- Big-endian writers (via lib/binary) ---- *)

  fun pushFourCC (b : ByteBuf.t, s : string) : unit =
    let
      val n = String.size s
      fun go i =
        if i >= 4 then ()
        else (
          ByteBuf.pushByte (b, if i < n then Byte.charToByte (String.sub (s, i)) else 0wx20);
          go (i + 1)
        )
    in
      go 0
    end

  fun pushS15Fixed16 (b : ByteBuf.t, x : real) : unit =
    let
      val v = clampRange (~32768.0, 32767.99998474121, finiteOr0 x)
      val f = Real.realFloor v
      val frac = Real.round ((v - f) * 65536.0)
      val (hi0, lo0) =
        if frac >= 65536 then (Real.trunc f + 1, frac - 65536)
        else if frac < 0 then (Real.trunc f - 1, frac + 65536)
        else (Real.trunc f, frac)
      val hi1 =
        if hi0 < ~32768 then ~32768
        else if hi0 > 32767 then 32767
        else hi0
      val hiU = if hi1 < 0 then hi1 + 65536 else hi1
    in
      ByteBuf.pushU16BE (b, hiU);
      ByteBuf.pushU16BE (b, lo0)
    end

  fun pad4Vec (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
      val r = n mod 4
    in
      if r = 0 then v
      else
        let val b = ByteBuf.new (n + (4 - r))
        in ByteBuf.pushBytes (b, v); ByteBuf.padAlign (b, 4); ByteBuf.toVector b end
    end

  (* ---- ICC D50 illuminant, CIE Lab <-> XYZ, and 3x3 matrix helpers (via ColorSpace) ---- *)

  val (d50X, d50Y, d50Z) = ColorSpace.d50Icc
  val d50 : xyz = {x = d50X, y = d50Y, z = d50Z}

  fun xyzD50ToLab ({x, y, z} : xyz) : real * real * real =
    ColorSpace.xyzToLab ColorSpace.d50Icc (x, y, z)

  fun labToXyzD50 (lab : real * real * real) : xyz =
    let val (x, y, z) = ColorSpace.labToXyz ColorSpace.d50Icc lab
    in {x = x, y = y, z = z} end

  fun s15Mat3 (v : Word8Vector.vector, off : int) : ColorSpace.mat3 =
    ((s15Fixed16 (v, off),      s15Fixed16 (v, off + 4),  s15Fixed16 (v, off + 8)),
     (s15Fixed16 (v, off + 12), s15Fixed16 (v, off + 16), s15Fixed16 (v, off + 20)),
     (s15Fixed16 (v, off + 24), s15Fixed16 (v, off + 28), s15Fixed16 (v, off + 32)))

  fun mat3ToVec (((m00, m01, m02), (m10, m11, m12), (m20, m21, m22)) : ColorSpace.mat3)
      : real vector =
    Vector.fromList [m00, m01, m02, m10, m11, m12, m20, m21, m22]

  (* ---- Metadata tag decoders ---- *)

  fun decodeXyz (v : Word8Vector.vector, off : int, len : int) : xyz option =
    if len < 20 orelse fourCC (v, off) <> "XYZ " then NONE
    else
      SOME {
        x = s15Fixed16 (v, off + 8),
        y = s15Fixed16 (v, off + 12),
        z = s15Fixed16 (v, off + 16)
      }

  fun decodeSf32 (v : Word8Vector.vector, off : int, len : int) : real vector option =
    if len < 8 orelse fourCC (v, off) <> "sf32" then NONE
    else
      let
        val count = (len - 8) div 4
      in
        SOME (Vector.tabulate (count, fn i => s15Fixed16 (v, off + 8 + i * 4)))
      end

  fun decodeCicp (v : Word8Vector.vector, off : int, len : int) : cicp_info option =
    if len < 12 orelse fourCC (v, off) <> "cicp" then NONE
    else
      SOME {
        primaries = u8 (v, off + 8),
        transfer = u8 (v, off + 9),
        matrix = u8 (v, off + 10),
        fullRange = u8 (v, off + 11) <> 0
      }

  fun decodeUtf16Be (v : Word8Vector.vector, off : int, len : int) : string =
    let
      val units = len div 2
      fun findNul i =
        if i >= units then units
        else if u16 (v, off + i * 2) = 0 then i
        else findNul (i + 1)
      val n = findNul 0
    in
      if n = 0 then ""
      else
        let
          val sub = Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME (n * 2)))
        in
          Encoding.decodeBytesWith (Encoding.Utf16BE, Encoding.Replace, sub)
        end
    end

  fun decodeAsciiZ (v : Word8Vector.vector, off : int, maxLen : int) : string =
    let
      fun findEnd i =
        if i >= maxLen then i
        else if u8 (v, off + i) = 0 then i
        else findEnd (i + 1)
      val n = findEnd 0
    in
      CharVector.tabulate (n, fn i => Char.chr (u8 (v, off + i)))
    end

  fun decodeMluc (v : Word8Vector.vector, off : int, len : int) : string option =
    if len < 16 orelse fourCC (v, off) <> "mluc" then NONE
    else
      case (u32IntOpt (v, off + 8), u32IntOpt (v, off + 12)) of
        (SOME numRecs, SOME recSize) =>
          if numRecs <= 0 orelse recSize < 12 orelse numRecs > (len - 16) div recSize then
            NONE
          else
            let
              fun scoreRec i =
                let
                  val p = off + 16 + i * recSize
                  val l0 = Char.chr (u8 (v, p))
                  val l1 = Char.chr (u8 (v, p + 1))
                  val c0 = Char.chr (u8 (v, p + 2))
                  val c1 = Char.chr (u8 (v, p + 3))
                  val isEn = (l0 = #"e" orelse l0 = #"E")
                             andalso (l1 = #"n" orelse l1 = #"N")
                  val isUs = (c0 = #"U" orelse c0 = #"u")
                             andalso (c1 = #"S" orelse c1 = #"s")
                in
                  if isEn andalso isUs then 2
                  else if isEn then 1
                  else 0
                end
              fun best (i, bestIdx, bestScore) =
                if i >= numRecs then bestIdx
                else
                  let
                    val sc = scoreRec i
                  in
                    if sc > bestScore then best (i + 1, i, sc)
                    else best (i + 1, bestIdx, bestScore)
                  end
              val idx = best (1, 0, scoreRec 0)
              val p = off + 16 + idx * recSize
            in
              case (u32IntOpt (v, p + 4), u32IntOpt (v, p + 8)) of
                (SOME strLen, SOME strOff) =>
                  if strOff < 0 orelse strLen < 0 orelse strOff > len
                     orelse strLen > len - strOff then NONE
                  else SOME (decodeUtf16Be (v, off + strOff, strLen))
              | _ => NONE
            end
      | _ => NONE

  fun decodeTextTag (v : Word8Vector.vector, off : int, len : int) : string option =
    if len < 8 then NONE
    else
      case fourCC (v, off) of
        "mluc" => decodeMluc (v, off, len)
      | "desc" =>
          if len < 12 then NONE
          else
            (case u32IntOpt (v, off + 8) of
               SOME cnt =>
                 let val avail = Int.min (cnt, len - 12)
                 in SOME (decodeAsciiZ (v, off + 12, avail))
                 end
             | NONE => NONE)
      | "text" => SOME (decodeAsciiZ (v, off + 8, len - 8))
      | _ => NONE

  (* ---- Tag encoders for canonical v4.4 builders ---- *)

  fun encodeXyz ({x, y, z} : xyz) : Word8Vector.vector =
    let val b = ByteBuf.new 20
    in
      pushFourCC (b, "XYZ ");
      ByteBuf.pushZeros (b, 4);
      pushS15Fixed16 (b, x);
      pushS15Fixed16 (b, y);
      pushS15Fixed16 (b, z);
      ByteBuf.toVector b
    end

  fun encodeSf32 (vals : real vector) : Word8Vector.vector =
    let val b = ByteBuf.new (8 + Vector.length vals * 4)
    in
      pushFourCC (b, "sf32");
      ByteBuf.pushZeros (b, 4);
      Vector.app (fn v => pushS15Fixed16 (b, v)) vals;
      ByteBuf.toVector b
    end

  fun encodeCicp ({primaries, transfer, matrix, fullRange} : cicp_info)
      : Word8Vector.vector =
    let val b = ByteBuf.new 12
    in
      pushFourCC (b, "cicp");
      ByteBuf.pushZeros (b, 4);
      ByteBuf.pushIntByte (b, primaries);
      ByteBuf.pushIntByte (b, transfer);
      ByteBuf.pushIntByte (b, matrix);
      ByteBuf.pushByte (b, if fullRange then 0w1 else 0w0);
      ByteBuf.toVector b
    end

  fun encodeMlucAscii (s : string) : Word8Vector.vector =
    let
      val n = String.size s
      val byteLen = n * 2
      val b = ByteBuf.new (28 + byteLen)
      fun pushChars i =
        if i >= n then ()
        else (ByteBuf.pushU16BE (b, Char.ord (String.sub (s, i))); pushChars (i + 1))
    in
      pushFourCC (b, "mluc");
      ByteBuf.pushZeros (b, 4);
      ByteBuf.pushU32BE (b, 0w1);
      ByteBuf.pushU32BE (b, 0w12);
      pushFourCC (b, "enUS");
      ByteBuf.pushU32BE (b, Word32.fromInt byteLen);
      ByteBuf.pushU32BE (b, 0w28);
      pushChars 0;
      ByteBuf.toVector b
    end

  fun encodePara (funcType : int, params : real list) : Word8Vector.vector =
    let val b = ByteBuf.new (12 + List.length params * 4)
    in
      pushFourCC (b, "para");
      ByteBuf.pushZeros (b, 4);
      ByteBuf.pushU16BE (b, funcType);
      ByteBuf.pushZeros (b, 2);
      List.app (fn p => pushS15Fixed16 (b, p)) params;
      ByteBuf.toVector b
    end
end
