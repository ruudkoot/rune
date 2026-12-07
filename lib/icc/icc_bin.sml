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

  fun cbrt (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else if x < 0.0 then ~(Math.pow (~x, 1.0 / 3.0))
    else if x > 0.0 then Math.pow (x, 1.0 / 3.0)
    else 0.0

  (* ---- Big-endian readers ---- *)

  fun u8 (v : Word8Vector.vector, off : int) : int =
    Word8.toInt (Word8Vector.sub (v, off))

  fun u16 (v : Word8Vector.vector, off : int) : int =
    u8 (v, off) * 256 + u8 (v, off + 1)

  fun u32w (v : Word8Vector.vector, off : int) : Word32.word =
    let
      val b0 = Word32.fromInt (u8 (v, off))
      val b1 = Word32.fromInt (u8 (v, off + 1))
      val b2 = Word32.fromInt (u8 (v, off + 2))
      val b3 = Word32.fromInt (u8 (v, off + 3))
    in
      Word32.orb (
        Word32.orb (Word32.<< (b0, 0w24), Word32.<< (b1, 0w16)),
        Word32.orb (Word32.<< (b2, 0w8), b3))
    end

  (* Safe unsigned 32-bit to int conversion (portable to 31-bit SML Int). *)
  fun u32IntOpt (v : Word8Vector.vector, off : int) : int option =
    let
      val w = u32w (v, off)
    in
      if Word32.> (w, 0wx3FFFFFFF) then NONE
      else SOME (Word32.toInt w)
    end

  (* Exact s15Fixed16Number decoded without 31-bit integer overflow. *)
  fun s15Fixed16 (v : Word8Vector.vector, off : int) : real =
    let
      val hi = u16 (v, off)
      val lo = u16 (v, off + 2)
      val sHi = if hi >= 32768 then hi - 65536 else hi
    in
      Real.fromInt sHi + Real.fromInt lo / 65536.0
    end

  fun u16Fixed16 (v : Word8Vector.vector, off : int) : real =
    let
      val hi = u16 (v, off)
      val lo = u16 (v, off + 2)
    in
      Real.fromInt hi + Real.fromInt lo / 65536.0
    end

  fun u8Fixed8 (v : Word8Vector.vector, off : int) : real =
    Real.fromInt (u16 (v, off)) / 256.0

  fun fourCC (v : Word8Vector.vector, off : int) : string =
    CharVector.tabulate (4, fn i => Char.chr (u8 (v, off + i)))

  fun sliceBytes (v : Word8Vector.vector, off : int, len : int) : Word8Vector.vector =
    Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME len))

  (* ---- Big-endian writers ---- *)

  fun w8 (n : int) : Word8.word =
    Word8.fromInt (n mod 256)

  fun be16 (n : int) : Word8Vector.vector =
    Word8Vector.fromList [w8 (n div 256), w8 n]

  fun be32w (w : Word32.word) : Word8Vector.vector =
    let
      fun byteAt sh =
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
    in
      Word8Vector.fromList [byteAt 0w24, byteAt 0w16, byteAt 0w8, byteAt 0w0]
    end

  fun be32 (n : int) : Word8Vector.vector =
    be32w (Word32.fromInt n)

  fun encS15Fixed16 (x : real) : Word8Vector.vector =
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
      Word8Vector.fromList [w8 (hiU div 256), w8 hiU, w8 (lo0 div 256), w8 lo0]
    end

  fun encFourCC (s : string) : Word8Vector.vector =
    Word8Vector.tabulate (4, fn i =>
      if i < String.size s then Word8.fromInt (Char.ord (String.sub (s, i)))
      else 0wx20)

  fun zeros (n : int) : Word8Vector.vector =
    Word8Vector.tabulate (n, fn _ => 0w0)

  fun pad4Vec (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val r = Word8Vector.length v mod 4
    in
      if r = 0 then v
      else Word8Vector.concat [v, zeros (4 - r)]
    end

  (* ---- ICC D50 illuminant, CIE Lab <-> XYZ, and Bradford adaptation ---- *)

  (* Exact ICC.1:2022-05 D50 PCS illuminant:
     X = 0x0000F6D6 / 65536, Y = 0x00010000 / 65536, Z = 0x0000D32D / 65536. *)
  val d50X : real = 63190.0 / 65536.0
  val d50Y : real = 1.0
  val d50Z : real = 54061.0 / 65536.0
  val d50 : xyz = {x = d50X, y = d50Y, z = d50Z}

  val labEps : real = 216.0 / 24389.0    (* (6/29)^3 *)
  val labKappa : real = 24389.0 / 27.0   (* (29/3)^3 *)
  val labDelta : real = 6.0 / 29.0

  fun labFwdF (t : real) : real =
    if t > labEps then cbrt t
    else (labKappa * t + 16.0) / 116.0

  fun labInvF (t : real) : real =
    if t > labDelta then t * t * t
    else (116.0 * t - 16.0) / labKappa

  fun xyzD50ToLab ({x, y, z} : xyz) : real * real * real =
    let
      val fx = labFwdF (finiteOr0 x / d50X)
      val fy = labFwdF (finiteOr0 y / d50Y)
      val fz = labFwdF (finiteOr0 z / d50Z)
    in
      (116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))
    end

  fun labToXyzD50 (l : real, a : real, b : real) : xyz =
    let
      val fy = (finiteOr0 l + 16.0) / 116.0
      val fx = fy + finiteOr0 a / 500.0
      val fz = fy - finiteOr0 b / 200.0
    in
      {x = labInvF fx * d50X, y = labInvF fy * d50Y, z = labInvF fz * d50Z}
    end

  (* 3x3 row-major matrix represented as a 9-element real vector. *)
  fun mat3MulVec (m : real vector, (x, y, z) : real * real * real)
      : real * real * real =
    let
      fun g i = Vector.sub (m, i)
    in
      (g 0 * x + g 1 * y + g 2 * z,
       g 3 * x + g 4 * y + g 5 * z,
       g 6 * x + g 7 * y + g 8 * z)
    end

  fun mat3MulMat (a : real vector, b : real vector) : real vector =
    Vector.tabulate (9, fn idx =>
      let
        val r = idx div 3
        val c = idx mod 3
        val r3 = r * 3
      in
        Vector.sub (a, r3) * Vector.sub (b, c)
        + Vector.sub (a, r3 + 1) * Vector.sub (b, 3 + c)
        + Vector.sub (a, r3 + 2) * Vector.sub (b, 6 + c)
      end)

  fun mat3Invert (m : real vector) : real vector option =
    let
      val a = Vector.sub (m, 0)
      val b = Vector.sub (m, 1)
      val c = Vector.sub (m, 2)
      val d = Vector.sub (m, 3)
      val e = Vector.sub (m, 4)
      val f = Vector.sub (m, 5)
      val g = Vector.sub (m, 6)
      val h = Vector.sub (m, 7)
      val k = Vector.sub (m, 8)
      val c00 = e * k - f * h
      val c01 = ~(d * k - f * g)
      val c02 = d * h - e * g
      val det = a * c00 + b * c01 + c * c02
    in
      if not (Real.isFinite det) orelse Real.abs det < 1e~15 then NONE
      else
        let
          val inv = 1.0 / det
          val c10 = ~(b * k - c * h)
          val c11 = a * k - c * g
          val c12 = ~(a * h - b * g)
          val c20 = b * f - c * e
          val c21 = ~(a * f - c * d)
          val c22 = a * e - b * d
        in
          SOME (Vector.fromList [
            c00 * inv, c10 * inv, c20 * inv,
            c01 * inv, c11 * inv, c21 * inv,
            c02 * inv, c12 * inv, c22 * inv
          ])
        end
    end

  (* ICC.1:2022-05 Annex E.3 Bradford cone response matrix. *)
  val mBradford : real vector = Vector.fromList [
     0.8951,  0.2664, ~0.1614,
    ~0.7502,  1.7135,  0.0367,
     0.0389, ~0.0685,  1.0296
  ]

  val mBradfordInv : real vector =
    case mat3Invert mBradford of
      SOME m => m
    | NONE => mBradford

  fun xyToXyz (x : real, y : real) : real * real * real =
    (x / y, 1.0, (1.0 - x - y) / y)

  fun bradfordMatrix (srcW : real * real * real, dstW : real * real * real)
      : real vector =
    let
      val (sr, sg, sb) = mat3MulVec (mBradford, srcW)
      val (dr, dg, db) = mat3MulVec (mBradford, dstW)
      val diag = Vector.fromList [
        dr / sr, 0.0, 0.0,
        0.0, dg / sg, 0.0,
        0.0, 0.0, db / sb
      ]
    in
      mat3MulMat (mBradfordInv, mat3MulMat (diag, mBradford))
    end

  fun rgbPrimariesToD50 {rx, ry, gx, gy, bx, by, wx, wy} : real vector =
    let
      val (xr, yr, zr) = xyToXyz (rx, ry)
      val (xg, yg, zg) = xyToXyz (gx, gy)
      val (xb, yb, zb) = xyToXyz (bx, by)
      val (xw, yw, zw) = xyToXyz (wx, wy)
      val pMat = Vector.fromList [
        xr, xg, xb,
        yr, yg, yb,
        zr, zg, zb
      ]
      val pInv =
        case mat3Invert pMat of
          SOME m => m
        | NONE => pMat
      val (sr, sg, sb) = mat3MulVec (pInv, (xw, yw, zw))
      val mSrc = Vector.fromList [
        xr * sr, xg * sg, xb * sb,
        yr * sr, yg * sg, yb * sb,
        zr * sr, zg * sg, zb * sb
      ]
      val adapt = bradfordMatrix ((xw, yw, zw), (d50X, d50Y, d50Z))
    in
      mat3MulMat (adapt, mSrc)
    end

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

  (* Encode a single Unicode scalar value into UTF-8 bytes in reverse order. *)
  fun pushUtf8 (cp : int, acc : Word8.word list) : Word8.word list =
    if cp <= 0x7F then
      Word8.fromInt cp :: acc
    else if cp <= 0x7FF then
      let
        val b0 = Word8.fromInt (0xC0 + (cp div 64))
        val b1 = Word8.fromInt (0x80 + (cp mod 64))
      in
        b1 :: b0 :: acc
      end
    else if cp <= 0xFFFF then
      let
        val b0 = Word8.fromInt (0xE0 + (cp div 4096))
        val b1 = Word8.fromInt (0x80 + ((cp div 64) mod 64))
        val b2 = Word8.fromInt (0x80 + (cp mod 64))
      in
        b2 :: b1 :: b0 :: acc
      end
    else
      let
        val b0 = Word8.fromInt (0xF0 + (cp div 262144))
        val b1 = Word8.fromInt (0x80 + ((cp div 4096) mod 64))
        val b2 = Word8.fromInt (0x80 + ((cp div 64) mod 64))
        val b3 = Word8.fromInt (0x80 + (cp mod 64))
      in
        b3 :: b2 :: b1 :: b0 :: acc
      end

  fun decodeUtf16Be (v : Word8Vector.vector, off : int, len : int) : string =
    let
      val units = len div 2
      fun loop (i, acc) =
        if i >= units then Byte.bytesToString (Word8Vector.fromList (List.rev acc))
        else
          let
            val u = u16 (v, off + i * 2)
          in
            if u = 0 then
              Byte.bytesToString (Word8Vector.fromList (List.rev acc))
            else if u >= 0xD800 andalso u <= 0xDBFF andalso i + 1 < units then
              let
                val lo = u16 (v, off + (i + 1) * 2)
              in
                if lo >= 0xDC00 andalso lo <= 0xDFFF then
                  let
                    val cp = 0x10000 + (u - 0xD800) * 1024 + (lo - 0xDC00)
                  in
                    loop (i + 2, pushUtf8 (cp, acc))
                  end
                else
                  loop (i + 1, pushUtf8 (0xFFFD, acc))
              end
            else
              loop (i + 1, pushUtf8 (u, acc))
          end
    in
      loop (0, [])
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
    Word8Vector.concat [
      encFourCC "XYZ ",
      zeros 4,
      encS15Fixed16 x,
      encS15Fixed16 y,
      encS15Fixed16 z
    ]

  fun encodeSf32 (vals : real vector) : Word8Vector.vector =
    let
      val parts = List.tabulate (Vector.length vals, fn i =>
        encS15Fixed16 (Vector.sub (vals, i)))
    in
      Word8Vector.concat (encFourCC "sf32" :: zeros 4 :: parts)
    end

  fun encodeCicp ({primaries, transfer, matrix, fullRange} : cicp_info)
      : Word8Vector.vector =
    Word8Vector.concat [
      encFourCC "cicp",
      zeros 4,
      Word8Vector.fromList [
        w8 primaries,
        w8 transfer,
        w8 matrix,
        if fullRange then 0w1 else 0w0
      ]
    ]

  fun encodeMlucAscii (s : string) : Word8Vector.vector =
    let
      val n = String.size s
      val byteLen = n * 2
      val utf16 = Word8Vector.tabulate (byteLen, fn i =>
        if i mod 2 = 0 then 0w0
        else Word8.fromInt (Char.ord (String.sub (s, i div 2))))
    in
      Word8Vector.concat [
        encFourCC "mluc",
        zeros 4,
        be32 1,
        be32 12,
        encFourCC "enUS",
        be32 byteLen,
        be32 28,
        utf16
      ]
    end

  fun encodePara (funcType : int, params : real list) : Word8Vector.vector =
    Word8Vector.concat (
      encFourCC "para" ::
      zeros 4 ::
      be16 funcType ::
      zeros 2 ::
      List.map encS15Fixed16 params)
end
